// lisa-verify: the owner verification harness command (R2 plan §10). Arguments are parsed here by hand; the
// swift-argument-parser dependency is approved for the `lisa` command only.

import Foundation
import LisaVerifyCases
import LisaVerifyKit

@main
struct LisaVerify {
    static let usage = """
        lisa-verify — the Lisa owner verification harness

        Commands:
          quickstart                         Print the first steps.
          list [--session S | --case ID] [--mode fixture|live] [--json]
                                             List cases.
          guide [--session S | --case ID]    Print procedures, prerequisites and retest destinations.
          preflight [--mode fixture|live]    Check the environment and fixtures; changes and sends nothing.
          fixtures generate --out DIR [--seed N]
                                             Write a seeded synthetic dataset with Swift-signed messages.
          run [--session S | --case ID] [--mode fixture] [--run-id ID] [--executor owner|agent] [--revision R]
                                             Create a run and execute its cases.
          resume --run ID                    Finish a run's unexecuted cases; reconcile interrupted actions.
          runs                               List runs in the state directory.
          authorize-retry --run ID --attempt ID --accept-duplicate-risk
                                             Allow one new attempt after an uncertain action.
          report --run ID [--json]           Print a run report.
          export --run ID --out FILE         Write the redacted export (allowlisted fields only).
          cleanup --run ID [--confirm]       Show, or with --confirm remove, one run's local files.

        Common options:
          --state DIR     State directory (default: $LISA_VERIFY_STATE, else ~/.lisa-verify).
          --fixtures DIR  Fixtures directory (default: $LISA_VERIFY_FIXTURES, else ./Harness/Fixtures).

        Fixture mode is the default and uses only synthetic inputs and controlled targets.
        """

    static func main() async {
        let arguments = Array(CommandLine.arguments.dropFirst())
        do {
            exit(try await dispatch(arguments))
        } catch let error as HarnessError {
            printError("lisa-verify: \(error.message)")
            exit(error.kind == .usage || error.kind == .selection ? 2 : 1)
        } catch {
            printError("lisa-verify: \(error)")
            exit(1)
        }
    }

    static func dispatch(_ arguments: [String]) async throws -> Int32 {
        guard let command = arguments.first else {
            print(usage)
            return 2
        }
        let rest = Array(arguments.dropFirst())
        switch command {
        case "quickstart": return try quickstart(Options(rest))
        case "list": return try list(Options(rest, flags: ["json"], values: ["session", "case", "mode"]))
        case "guide": return try guide(Options(rest, values: ["session", "case"]))
        case "preflight": return try preflight(Options(rest, values: ["mode", "state", "fixtures"]))
        case "fixtures":
            guard rest.first == "generate" else { throw HarnessError(.usage, "use: fixtures generate --out DIR") }
            return try await generateFixtures(Options(Array(rest.dropFirst()), values: ["out", "seed"]))
        case "run":
            return try await run(
                Options(
                    rest,
                    values: ["session", "case", "mode", "run-id", "executor", "revision", "state", "fixtures"]))
        case "resume": return try await resume(Options(rest, values: ["run", "state", "fixtures"]))
        case "runs": return try runs(Options(rest, values: ["state"]))
        case "authorize-retry":
            return try authorizeRetry(
                Options(rest, flags: ["accept-duplicate-risk"], values: ["run", "attempt", "state"]))
        case "report": return try report(Options(rest, flags: ["json"], values: ["run", "state"]))
        case "export": return try export(Options(rest, values: ["run", "out", "state"]))
        case "cleanup": return try cleanup(Options(rest, flags: ["confirm"], values: ["run", "state"]))
        case "help", "--help", "-h":
            print(usage)
            return 0
        default:
            throw HarnessError(.usage, "unknown command \(command); run lisa-verify help")
        }
    }

    // MARK: Commands

    static func quickstart(_ options: Options) throws -> Int32 {
        print(
            """
            1. From the repository root, check the environment (nothing is changed or sent):
                 swift run lisa-verify preflight
            2. See what can run:
                 swift run lisa-verify list
            3. Run every fixture case and record the source revision:
                 swift run lisa-verify run --revision "$(git rev-parse HEAD)"
            4. Read the report, then write the redacted export to share:
                 swift run lisa-verify report --run <run-id>
                 swift run lisa-verify export --run <run-id> --out lisa-verify-<run-id>.json
            5. Remove a run's local files when you no longer need them:
                 swift run lisa-verify cleanup --run <run-id>            (shows what would be removed)
                 swift run lisa-verify cleanup --run <run-id> --confirm

            Results live in ~/.lisa-verify unless --state or LISA_VERIFY_STATE names another directory.
            Harness/README.md explains cases, statuses, evidence levels and recovery from interruptions.
            """)
        return 0
    }

    static func catalogue() throws -> CaseCatalogue { try CaseCatalogue(HarnessSuite.cases.map(\.descriptor)) }

    static func selection(_ options: Options) throws -> Selection {
        let mode = try options.value("mode").map(parseMode) ?? .fixture
        return Selection(session: options.value("session"), caseID: options.value("case"), mode: mode)
    }

    static func list(_ options: Options) throws -> Int32 {
        let cases = try catalogue().select(try selection(options))
        if options.flag("json") {
            print(String(decoding: StableJSON.encode(cases, pretty: true), as: UTF8.self))
            return 0
        }
        for item in cases {
            let needs = item.prerequisites.isEmpty ? "" : " (needs \(item.prerequisites.joined(separator: ", ")))"
            print("\(item.id)  [\(item.session)] \(item.title)\(needs)")
        }
        print("\(cases.count) cases.")
        return 0
    }

    static func guide(_ options: Options) throws -> Int32 {
        for item in try catalogue().select(try selection(options)) {
            print(
                """
                \(item.id) — \(item.title)
                  Session \(item.session); milestone \(item.milestone); executor \(item.executor.rawValue); \
                modes \(item.modes.map(\.rawValue).joined(separator: ", ")); level \(item.level.rawValue).
                  Scenarios: \(item.scenarios.joined(separator: ", ")). Requirements: \
                \(item.requirements.joined(separator: ", ")).
                  Prerequisites: \(item.prerequisites.isEmpty ? "none" : item.prerequisites.joined(separator: ", ")).
                  Effects: \(item.effects.joined(separator: ", ")).
                  Procedure: \(item.procedure)
                  Retest: \(item.retest)

                """)
        }
        return 0
    }

    static func preflight(_ options: Options) throws -> Int32 {
        let mode = try options.value("mode").map(parseMode) ?? .fixture
        let checks = Preflight.run(stateDirectory: stateDirectory(options), fixtures: fixtures(options), mode: mode)
        for check in checks {
            print(
                "\(check.status.rawValue.padding(toLength: 20, withPad: " ", startingAt: 0)) \(check.name): \(check.detail)"
            )
        }
        return checks.contains { $0.status == .fail } ? 1 : 0
    }

    static func generateFixtures(_ options: Options) async throws -> Int32 {
        guard let out = options.value("out") else { throw HarnessError(.usage, "fixtures generate needs --out DIR") }
        guard let seed = UInt64(options.value("seed") ?? "24") else { throw HarnessError(.usage, "--seed is a number") }
        let directory = URL(fileURLWithPath: out)
        let file = directory.appendingPathComponent("seeded-fixtures.json")
        guard !FileManager.default.fileExists(atPath: file.path) else {
            throw HarnessError(.usage, "\(file.path) exists; choose another --out directory")
        }
        try DurableFile.createDirectory(directory)
        try DurableFile.write(try await HarnessSuite.seededFixtures(seed: seed), to: file)
        print("Wrote \(file.path) (seed \(seed); synthetic data only).")
        return 0
    }

    static func run(_ options: Options) async throws -> Int32 {
        let store = RunStore(stateDirectory: stateDirectory(options))
        let executor = try CaseExecutor(cases: HarnessSuite.cases)
        let runID = options.value("run-id") ?? RunStore.newRunID()
        let who = try options.value("executor").map(parseExecutor) ?? .owner
        let revision = options.value("revision") ?? ProcessInfo.processInfo.environment["LISA_VERIFY_REVISION"]
        let handle = try executor.createRun(
            in: store, selection: try selection(options), runID: runID, revision: revision ?? "unrecorded",
            executor: who, command: commandLine())
        print("Run \(runID): \(handle.manifest.caseIDs.count) cases in \(handle.manifest.mode.rawValue) mode.")
        return try await execute(handle, with: executor, options: options)
    }

    static func resume(_ options: Options) async throws -> Int32 {
        let handle = try openRun(options)
        let executor = try CaseExecutor(cases: HarnessSuite.cases)
        let interrupted = try handle.ledger.interrupted()
        if !interrupted.isEmpty {
            print("Interrupted actions: \(interrupted.map(\.attempt).joined(separator: ", ")).")
            print("Each is reconciled by observation when its case runs again; nothing is resent blindly.")
        }
        return try await execute(handle, with: executor, options: options)
    }

    static func execute(_ handle: RunHandle, with executor: CaseExecutor, options: Options) async throws -> Int32 {
        let report = try await executor.execute(handle, fixtures: fixtures(options), command: commandLine()) { row in
            print(
                "\(row.status.rawValue.padding(toLength: 20, withPad: " ", startingAt: 0)) \(row.caseID): \(row.observed)"
            )
        }
        print(summary(report))
        return report.counts[ResultStatus.fail.rawValue, default: 0] > 0 ? 1 : 0
    }

    static func runs(_ options: Options) throws -> Int32 {
        let store = RunStore(stateDirectory: stateDirectory(options))
        for runID in store.runIDs() {
            let handle = try store.open(runID)
            let report = RunReport(manifest: handle.manifest, latest: try handle.latestResults())
            print("\(runID)  \(handle.manifest.created)  \(summary(report))")
        }
        return 0
    }

    static func authorizeRetry(_ options: Options) throws -> Int32 {
        let handle = try openRun(options)
        guard let attempt = options.value("attempt") else {
            throw HarnessError(.usage, "authorize-retry needs --attempt")
        }
        let lock = try handle.lock()
        defer { lock.release() }
        try handle.ledger.authorizeRetry(
            run: handle.manifest, attempt: attempt, acceptDuplicateRisk: options.flag("accept-duplicate-risk"))
        print("Recorded: one new attempt may follow \(attempt). It is used by the next resume, once.")
        return 0
    }

    static func report(_ options: Options) throws -> Int32 {
        let handle = try openRun(options)
        let report = RunReport(manifest: handle.manifest, latest: try handle.latestResults())
        if options.flag("json") {
            print(String(decoding: StableJSON.encode(report, pretty: true), as: UTF8.self))
        } else {
            print(report.markdown, terminator: "")
        }
        return 0
    }

    static func export(_ options: Options) throws -> Int32 {
        let handle = try openRun(options)
        guard let out = options.value("out") else { throw HarnessError(.usage, "export needs --out FILE") }
        let file = URL(fileURLWithPath: out)
        guard !FileManager.default.fileExists(atPath: file.path) else {
            throw HarnessError(.usage, "\(file.path) exists; exports never overwrite a file")
        }
        let report = RunReport(manifest: handle.manifest, latest: try handle.latestResults())
        let data = try RedactedExport.export(report.rows, scanner: CanaryScanner())
        try DurableFile.write(data, to: file)
        print("Wrote \(report.rows.count) redacted rows to \(file.path).")
        return 0
    }

    static func cleanup(_ options: Options) throws -> Int32 {
        let store = RunStore(stateDirectory: stateDirectory(options))
        let handle = try openRun(options)
        let plan = try ScopedCleanup.plan(for: handle, store: store)
        guard options.flag("confirm") else {
            print("Would remove \(plan.removals.count) entries and \(plan.runDirectory.path):")
            for path in plan.removals { print("  \(path)") }
            print("Nothing was removed. Add --confirm to remove them. Remote grants and targets are not touched.")
            return 0
        }
        try ScopedCleanup.execute(plan, run: handle)
        print("Removed run \(handle.manifest.runID) (\(plan.removals.count) entries). Remote state was not touched.")
        return 0
    }

    // MARK: Helpers

    static func summary(_ report: RunReport) -> String {
        let counts = ResultStatus.allCases.compactMap { status -> String? in
            let count = report.counts[status.rawValue, default: 0]
            return count > 0 ? "\(count) \(status.rawValue)" : nil
        }
        let pending = report.missing.isEmpty ? "" : "; \(report.missing.count) not yet run"
        return "Run \(report.run): " + (counts.isEmpty ? "no results" : counts.joined(separator: ", ")) + pending + "."
    }

    static func openRun(_ options: Options) throws -> RunHandle {
        guard let runID = options.value("run") else { throw HarnessError(.usage, "name the run with --run ID") }
        return try RunStore(stateDirectory: stateDirectory(options)).open(runID)
    }

    static func stateDirectory(_ options: Options) -> URL {
        if let state = options.value("state") ?? ProcessInfo.processInfo.environment["LISA_VERIFY_STATE"] {
            return URL(fileURLWithPath: state, isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent(".lisa-verify")
    }

    static func fixtures(_ options: Options) -> URL {
        let path =
            options.value("fixtures") ?? ProcessInfo.processInfo.environment["LISA_VERIFY_FIXTURES"]
            ?? "Harness/Fixtures"
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    static func parseMode(_ text: String) throws -> ExecutionMode {
        guard let mode = ExecutionMode(rawValue: text) else { throw HarnessError(.usage, "--mode is fixture or live") }
        return mode
    }

    static func parseExecutor(_ text: String) throws -> Executor {
        guard let executor = Executor(rawValue: text) else {
            throw HarnessError(.usage, "--executor is owner or agent")
        }
        return executor
    }

    static func commandLine() -> String {
        (["lisa-verify"] + CommandLine.arguments.dropFirst()).joined(separator: " ")
    }

    static func printError(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}

/// Parsed `--name value` options and `--flag` switches. Anything else is a usage error.
struct Options {
    private var values = [String: String]()
    private var flags = Set<String>()

    init(_ arguments: [String], flags allowedFlags: Set<String> = [], values allowedValues: Set<String> = []) throws {
        let common: Set<String> = ["state", "fixtures"]
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            guard argument.hasPrefix("--"), argument.count > 2 else {
                throw HarnessError(.usage, "unexpected argument \"\(argument)\"")
            }
            let name = String(argument.dropFirst(2))
            if allowedFlags.contains(name) {
                flags.insert(name)
                index += 1
            } else if allowedValues.contains(name) || common.contains(name) {
                guard index + 1 < arguments.count, !arguments[index + 1].hasPrefix("--") else {
                    throw HarnessError(.usage, "--\(name) needs a value")
                }
                guard values[name] == nil else { throw HarnessError(.usage, "--\(name) is given twice") }
                values[name] = arguments[index + 1]
                index += 2
            } else {
                throw HarnessError(.usage, "unknown option --\(name)")
            }
        }
    }

    func value(_ name: String) -> String? { values[name] }
    func flag(_ name: String) -> Bool { flags.contains(name) }
}
