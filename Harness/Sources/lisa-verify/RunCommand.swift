// `lisa-verify run` (plan §10.8 "Commands"): a fixture run executes the fixture cases here and now, with the
// controlled servers, and records a result per case; a device run is created for the owner's session and lists each
// case's guide. Live cases join the catalogue with LS-1 to LS-3 (M7, M8).

import ArgumentParser
import Foundation
import LisaVerifyCases
import LisaVerifyKit

struct RunCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "run", abstract: "Start a run.")

    @Option(name: .customLong("case"), help: "A case to run (repeatable).") var cases: [String] = []
    @Option(help: "Only this area.") var area: String?
    @Option(help: "Only this session.") var session: String?
    @Option(help: "fixture | device | live") var mode: String = "fixture"
    @Option(name: .customLong("try")) var tryFolder: String?
    @Option(name: .customLong("run-id-file")) var runIDFile: String?
    @Flag var dryRun = false
    @OptionGroup var storeOptions: StoreOptions

    func run() async throws {
        guard let mode = VerifyMode(rawValue: mode) else {
            throw VerifyError.invalidInput("--mode: fixture, device or live")
        }
        var selection = VerifyCatalogue.all.filter { $0.modes.contains(mode) }
        if !cases.isEmpty {
            let wanted = Set(try cases.map { try VerifyCaseID($0) })
            selection = selection.filter { wanted.contains($0.id) }
            guard selection.count == wanted.count else {
                throw VerifyError.invalidInput("some --case values aren't \(mode.rawValue) cases in the catalogue")
            }
        }
        if let area { selection = selection.filter { $0.area == area.uppercased() } }
        if let session { selection = selection.filter { $0.session == session.uppercased() } }
        guard !selection.isEmpty else { throw VerifyError.invalidInput("no \(mode.rawValue) case selected") }
        let store = storeOptions.store
        var run = VerifyRun(
            id: VerifyRunID.generate(), mode: mode, createdAt: VerifyClock.wallClock(), commit: HarnessInfo.commit(),
            harnessVersion: HarnessInfo.version, selection: selection.map(\.id))
        if selection.contains(where: { $0.session == "X1" }) {
            let initial = try HarnessInfo.headCommit()
            if let override = ProcessInfo.processInfo.environment["LISA_VERIFY_COMMIT"], override != initial {
                throw VerifyError.invalidInput("LISA_VERIFY_COMMIT differs from HEAD")
            }
            guard
                try X1TestPlanWatch.git(["status", "--porcelain"], in: FileManager.default.currentDirectoryPath).isEmpty
            else {
                throw VerifyError.invalidInput("dirty checkout. Start X1 with x1-start-try.sh")
            }
            guard let tryFolder, mode == .device else {
                throw VerifyError.invalidInput("X1 runs start with x1-start-try.sh (§9.1)")
            }
            guard ProcessInfo.processInfo.environment["LISA_VERIFY_APPLE_TOOLS"] == nil else {
                throw VerifyError.invalidInput("synthetic setup refused")
            }
            let setup = try X1RunSetup.prepare(tryFolder, store: store)
            run.x1 = setup
            guard try HarnessInfo.headCommit() == initial,
                try X1RunSetup.ledger(URL(fileURLWithPath: setup.folder)).contains(where: {
                    $0["invocation"] == setup.invocation && $0["step"] == "start" && $0["commit"] == initial
                })
            else { throw VerifyError.store("checkout changed during setup") }
            run.commit = initial
            if dryRun {
                print("X1 setup inputs verified")
                return
            }
            let lock = try X1RunLock(store: store, id: run.id)
            defer { withExtendedLifetime(lock) {} }
            for id in run.selection { run.caseStates[id.text] = .waitingForOwner }
            try X1RunSetup.claim(run, store: store, idFile: runIDFile)
            print("Run \(run.id) — X1 setup in progress")
            return
        }
        guard tryFolder == nil, runIDFile == nil else { throw VerifyError.invalidInput("try options require X1") }
        if dryRun { return }
        try store.create(run)
        print("Run \(run.id) (\(mode.rawValue)), \(selection.count) case(s)")
        guard mode == .fixture else {
            for verifyCase in selection {
                run.caseStates[verifyCase.id.text] = .waitingForOwner
                print("  \(verifyCase.id) — lisa-verify guide \(verifyCase.id)")
            }
            try store.save(run)
            return
        }
        var failed = 0
        for verifyCase in selection {
            let record = try await FixtureCaseRunner.execute(
                verifyCase, run: &run, store: store, home: store.home.path, attempt: 0)
            if record.status != .pass { failed += 1 }
        }
        print("Report: lisa-verify report \(run.id)")
        if failed > 0 { throw ExitCode(1) }
    }
}
