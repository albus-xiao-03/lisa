// Reports, redacted export, preflight and scoped cleanup (R2 plan §10). Exports contain only allowlisted fields
// and are refused when any secret pattern or registered canary appears.

import Foundation
import LisaCrypto

/// Finds secret material in text that is about to leave the run directory.
public struct CanaryScanner: Sendable {
    /// Rule name and the fragment it looks for. Names, never matched values, are reported.
    public static let patterns: [(name: String, fragment: String)] = [
        ("pem-block", "-----BEGIN"),
        ("private-key", "PRIVATE KEY"),
        ("bearer-token", "Bearer "),
        ("authorization-header", "Authorization:"),
        ("owner-invitation", "lisa-pair:"),
        ("owner-reanchor", "lisa-reanchor:"),
        ("refresh-token", "refresh_token"),
        ("client-secret", "client_secret"),
        ("password-field", "password="),
        ("planted-canary", "LISA-CANARY-"),
    ]

    /// Exact values registered by the run, such as synthetic tokens it created.
    public let registered: [String]
    public let homeDirectory: String?

    public init(registered: [String] = [], homeDirectory: String? = NSHomeDirectory()) {
        self.registered = registered.filter { !$0.isEmpty }
        self.homeDirectory = homeDirectory.flatMap { $0.count > 1 ? $0 : nil }
    }

    /// The names of the rules `text` violates.
    public func violations(in text: String) -> [String] {
        var found = Self.patterns.filter { text.contains($0.fragment) }.map(\.name)
        if registered.contains(where: { text.contains($0) }) { found.append("registered-canary") }
        if let homeDirectory, text.contains(homeDirectory) { found.append("local-path") }
        return found
    }
}

/// The redacted export: allowlisted fields only, refused on any scanner hit.
public enum RedactedExport {
    /// The exported fields of a result row. Commands and evidence locations stay local.
    public struct Row: Codable, Hashable, Sendable {
        public var run: String
        public var caseID: String
        public var requirements: [String]
        public var scenarios: [String]
        public var revision: String
        public var executor: Executor
        public var date: String
        public var build: String
        public var os: String
        public var mode: ExecutionMode
        public var expected: String
        public var observed: String
        public var status: ResultStatus
        public var level: EvidenceLevel
        public var evidenceDigests: [String]
        public var blocker: String?
        public var retest: String
        public var faults: [String]

        init(_ row: ResultRow) {
            run = row.run
            caseID = row.caseID
            requirements = row.requirements
            scenarios = row.scenarios
            revision = row.revision
            executor = row.executor
            date = row.date
            build = row.build
            os = row.os
            mode = row.mode
            expected = row.expected
            observed = row.observed
            status = row.status
            level = row.level
            evidenceDigests = row.evidence.map(\.sha256)
            blocker = row.blocker
            retest = row.retest
            faults = row.faults
        }
    }

    public static func export(_ rows: [ResultRow], scanner: CanaryScanner) throws -> Data {
        let data = StableJSON.encode(rows.map(Row.init), pretty: true)
        let violations = scanner.violations(in: String(decoding: data, as: UTF8.self))
        guard violations.isEmpty else {
            throw HarnessError(
                .redactionRefused,
                "the export would contain secret material (\(Set(violations).sorted().joined(separator: ", "))); "
                    + "nothing was written")
        }
        return data
    }
}

/// A run report from the latest row of each selected case.
public struct RunReport: Codable, Hashable, Sendable {
    public var run: String
    public var mode: ExecutionMode
    public var listDigest: String
    public var selected: Int
    public var counts: [String: Int]
    /// Selected cases with no row yet.
    public var missing: [String]
    public var rows: [ResultRow]

    public init(manifest: RunManifest, latest: [String: ResultRow]) {
        run = manifest.runID
        mode = manifest.mode
        listDigest = manifest.listDigest
        selected = manifest.caseIDs.count
        rows = manifest.caseIDs.compactMap { latest[$0] }
        missing = manifest.caseIDs.filter { latest[$0] == nil }
        var counts = [String: Int]()
        for status in ResultStatus.allCases { counts[status.rawValue] = rows.filter { $0.status == status }.count }
        self.counts = counts
    }

    public var isComplete: Bool { missing.isEmpty }

    public var markdown: String {
        var lines = [
            "# lisa-verify run \(run)", "",
            "Mode: \(mode.rawValue). Selected cases: \(selected). Case list digest: `\(listDigest)`.", "",
            "| Status | Cases |", "|---|---|",
        ]
        lines += ResultStatus.allCases.map { "| \($0.rawValue) | \(counts[$0.rawValue] ?? 0) |" }
        if !missing.isEmpty { lines += ["", "Not yet run: \(missing.joined(separator: ", "))."] }
        lines += [
            "", "| Case | Status | Level | Requirements | Observed | Blocker | Retest |",
            "|---|---|---|---|---|---|---|",
        ]
        for row in rows {
            let cells = [
                row.caseID, row.status.rawValue, row.level.rawValue, row.requirements.joined(separator: ", "),
                row.observed, row.blocker ?? "", row.retest,
            ].map { $0.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ") }
            lines.append("| " + cells.joined(separator: " | ") + " |")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// One preflight finding.
public struct PreflightCheck: Codable, Hashable, Sendable {
    public var name: String
    public var status: ResultStatus
    public var detail: String

    public init(name: String, status: ResultStatus, detail: String) {
        self.name = name
        self.status = status
        self.detail = detail
    }
}

/// Facts about the executing environment recorded in every row.
public struct EnvironmentFacts: Codable, Hashable, Sendable {
    public var os: String
    public var build: String

    public static func current() -> EnvironmentFacts {
        #if os(Linux)
            let system = "Linux"
        #elseif os(macOS)
            let system = "macOS"
        #else
            let system = "other"
        #endif
        #if arch(x86_64)
            let arch = "x86_64"
        #elseif arch(arm64)
            let arch = "arm64"
        #else
            let arch = "other"
        #endif
        #if compiler(>=6.4)
            let compiler = "Swift 6.4 or later"
        #elseif compiler(>=6.2)
            let compiler = "Swift 6.2–6.3"
        #else
            let compiler = "Swift before 6.2"
        #endif
        #if DEBUG
            let configuration = "debug"
        #else
            let configuration = "release"
        #endif
        return EnvironmentFacts(
            os: "\(system) \(ProcessInfo.processInfo.operatingSystemVersionString) \(arch)",
            build: "lisa-verify \(configuration), \(compiler)")
    }

    /// The first executable named `tool` on PATH.
    public static func which(_ tool: String) -> URL? {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        for directory in path.split(separator: ":") where !directory.isEmpty {
            let candidate = URL(fileURLWithPath: String(directory)).appendingPathComponent(tool)
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        return nil
    }
}

public enum Preflight {
    /// Checks that change nothing outside the state directory and send nothing anywhere.
    public static func run(stateDirectory: URL, fixtures: URL, mode: ExecutionMode) -> [PreflightCheck] {
        var checks = [PreflightCheck]()
        let facts = EnvironmentFacts.current()
        checks.append(PreflightCheck(name: "platform", status: .pass, detail: "\(facts.os); \(facts.build)"))

        // Preflight writes nothing: it inspects the state directory, or the directory that would hold it.
        let manager = FileManager.default
        var isDirectory: ObjCBool = false
        if manager.fileExists(atPath: stateDirectory.path, isDirectory: &isDirectory) {
            let usable = isDirectory.boolValue && manager.isWritableFile(atPath: stateDirectory.path)
            checks.append(
                PreflightCheck(
                    name: "state-directory", status: usable ? .pass : .fail,
                    detail: usable
                        ? "\(stateDirectory.path) is writable" : "\(stateDirectory.path) is not a writable directory"))
        } else {
            var parent = stateDirectory.deletingLastPathComponent()
            while !manager.fileExists(atPath: parent.path), parent.path != "/" {
                parent = parent.deletingLastPathComponent()
            }
            let usable = manager.isWritableFile(atPath: parent.path)
            checks.append(
                PreflightCheck(
                    name: "state-directory", status: usable ? .pass : .fail,
                    detail: usable ? "\(stateDirectory.path) will be created" : "\(parent.path) is not writable"))
        }

        switch FixtureManifest.verify(directory: fixtures) {
        case .success(let count):
            checks.append(
                PreflightCheck(name: "fixtures", status: .pass, detail: "\(count) files match MANIFEST.sha256"))
        case .failure(let error):
            checks.append(PreflightCheck(name: "fixtures", status: .fail, detail: error.message))
        }

        if let openssl = EnvironmentFacts.which("openssl") {
            checks.append(
                PreflightCheck(
                    name: "openssl", status: .pass, detail: "\(openssl.path) for the independent cross-check"))
        } else {
            checks.append(
                PreflightCheck(
                    name: "openssl", status: .notRunEnvironment,
                    detail: "absent: the independent OpenSSL cross-check case will be NOT_RUN_ENVIRONMENT"))
        }

        switch mode {
        case .fixture:
            checks.append(
                PreflightCheck(
                    name: "egress", status: .pass,
                    detail: "fixture mode: synthetic inputs and controlled targets only; no network connection"))
        case .live:
            checks.append(
                PreflightCheck(
                    name: "live-targets", status: .notRunEnvironment,
                    detail: "no owner-selected disposable target is configured; this release has no live case"))
        }
        return checks
    }
}

/// `MANIFEST.sha256` files list fixture digests in `sha256sum` format.
public enum FixtureManifest {
    public static func verify(directory: URL) -> Result<Int, HarnessError> {
        let manager = FileManager.default
        var manifests = [URL]()
        if let walker = manager.enumerator(at: directory, includingPropertiesForKeys: nil) {
            for case let url as URL in walker where url.lastPathComponent == "MANIFEST.sha256" { manifests.append(url) }
        }
        guard !manifests.isEmpty else {
            return .failure(HarnessError(.fixtures, "no MANIFEST.sha256 under \(directory.path)"))
        }
        var count = 0
        for manifest in manifests.sorted(by: { $0.path < $1.path }) {
            let text = String(decoding: manager.contents(atPath: manifest.path) ?? Data(), as: UTF8.self)
            for line in text.split(separator: "\n") {
                let parts = line.split(separator: " ", maxSplits: 1)
                guard parts.count == 2 else {
                    return .failure(HarnessError(.fixtures, "\(manifest.path) has a malformed line"))
                }
                let name = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: " *"))
                guard !name.contains("/"), !name.hasPrefix(".") else {
                    return .failure(HarnessError(.fixtures, "\(manifest.path) names a file outside its directory"))
                }
                let file = manifest.deletingLastPathComponent().appendingPathComponent(name)
                guard DurableFile.sha256(of: file) == String(parts[0]) else {
                    return .failure(HarnessError(.fixtures, "\(name) does not match \(manifest.path)"))
                }
                count += 1
            }
        }
        return .success(count)
    }
}

/// Removes only what one run created inside its own run directory. Remote grants and targets are separate.
public struct CleanupPlan: Hashable, Sendable {
    public var runDirectory: URL
    /// Paths relative to the run directory, deepest first.
    public var removals: [String]
}

public enum ScopedCleanup {
    public static func plan(for run: RunHandle, store: RunStore) throws -> CleanupPlan {
        let directory = run.directory.standardizedFileURL.resolvingSymlinksInPath()
        let runs = store.runsDirectory.standardizedFileURL.resolvingSymlinksInPath()
        guard directory.deletingLastPathComponent().path == runs.path else {
            throw HarnessError(.cleanupRefused, "\(run.directory.path) is not a run directory of this state directory")
        }
        let lock = try run.lock()
        defer { lock.release() }
        let unresolved = try run.ledger.interrupted() + run.ledger.uncertain()
        guard unresolved.isEmpty else {
            throw HarnessError(
                .cleanupRefused,
                "run \(run.manifest.runID) has interrupted or uncertain actions; resolve them before cleanup")
        }
        var removals = [String]()
        let manager = FileManager.default
        guard let walker = manager.enumerator(at: directory, includingPropertiesForKeys: [.isSymbolicLinkKey]) else {
            throw HarnessError(.cleanupRefused, "cannot list \(directory.path)")
        }
        for case let url as URL in walker {
            let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
            guard values?.isSymbolicLink != true else {
                throw HarnessError(.cleanupRefused, "\(url.path) is a symbolic link; nothing will be removed")
            }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(directory.path + "/") else {
                throw HarnessError(.cleanupRefused, "\(path) is outside the run directory")
            }
            removals.append(String(path.dropFirst(directory.path.count + 1)))
        }
        removals.sort { lhs, rhs in
            let (left, right) = (lhs.split(separator: "/").count, rhs.split(separator: "/").count)
            return left != right ? left > right : lhs > rhs
        }
        return CleanupPlan(runDirectory: directory, removals: removals)
    }

    /// Removes the planned files deepest first, then the run directory, holding the run lock and checking again
    /// that no action is interrupted or uncertain.
    public static func execute(_ plan: CleanupPlan, run: RunHandle) throws {
        let lock = try run.lock()
        defer { lock.release() }
        guard try run.ledger.interrupted().isEmpty, try run.ledger.uncertain().isEmpty else {
            throw HarnessError(.cleanupRefused, "an action became interrupted or uncertain; nothing was removed")
        }
        for relative in plan.removals where relative != "lock" {
            try FileManager.default.removeItem(at: plan.runDirectory.appendingPathComponent(relative))
        }
        try FileManager.default.removeItem(at: plan.runDirectory)
    }
}
