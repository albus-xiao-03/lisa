// Run directories, result rows and the single-writer run lock (R2 plan §10 and §13 "Evidence and completion
// states"). Every record is appended durably before the harness reports it.

import Foundation
import LisaCrypto

#if canImport(Glibc)
    import Glibc
#elseif canImport(Darwin)
    import Darwin
#endif

/// One evidence file and its digest.
public struct EvidenceReference: Codable, Hashable, Sendable {
    /// A path relative to the run directory.
    public var location: String
    public var sha256: String

    public init(location: String, sha256: String) {
        self.location = location
        self.sha256 = sha256
    }
}

/// One result row per case and environment (plan §13).
public struct ResultRow: Codable, Hashable, Sendable {
    public var run: String
    public var caseID: String
    public var requirements: [String]
    public var scenarios: [String]
    public var revision: String
    public var command: String
    public var inputDigest: String
    public var executor: Executor
    public var prerequisites: [String]
    public var date: String
    public var build: String
    public var os: String
    public var mode: ExecutionMode
    public var expected: String
    public var observed: String
    public var status: ResultStatus
    public var level: EvidenceLevel
    public var evidence: [EvidenceReference]
    public var blocker: String?
    public var retest: String
    /// Injected faults, if any. Rows with faults are evidence only for the fault cases that name them.
    public var faults: [String]

    public init(
        run: String, caseID: String, requirements: [String], scenarios: [String], revision: String, command: String,
        inputDigest: String, executor: Executor, prerequisites: [String], date: String, build: String, os: String,
        mode: ExecutionMode, expected: String, observed: String, status: ResultStatus, level: EvidenceLevel,
        evidence: [EvidenceReference], blocker: String?, retest: String, faults: [String]
    ) {
        self.run = run
        self.caseID = caseID
        self.requirements = requirements
        self.scenarios = scenarios
        self.revision = revision
        self.command = command
        self.inputDigest = inputDigest
        self.executor = executor
        self.prerequisites = prerequisites
        self.date = date
        self.build = build
        self.os = os
        self.mode = mode
        self.expected = expected
        self.observed = observed
        self.status = status
        self.level = level
        self.evidence = evidence
        self.blocker = blocker
        self.retest = retest
        self.faults = faults
    }
}

/// What a run is: its selection, the exact case list and its digest, and the consent that governs live actions.
public struct RunManifest: Codable, Hashable, Sendable {
    public var runID: String
    public var created: String
    public var selection: Selection
    public var caseIDs: [String]
    /// The digest of the selected case list; consent and every ledger entry name it.
    public var listDigest: String
    public var catalogueDigest: String
    public var revision: String
    public var executor: Executor
    public var command: String

    public init(
        runID: String, created: String, selection: Selection, caseIDs: [String], listDigest: String,
        catalogueDigest: String, revision: String, executor: Executor, command: String
    ) {
        self.runID = runID
        self.created = created
        self.selection = selection
        self.caseIDs = caseIDs
        self.listDigest = listDigest
        self.catalogueDigest = catalogueDigest
        self.revision = revision
        self.executor = executor
        self.command = command
    }

    public var mode: ExecutionMode { selection.mode }
}

/// The state directory: `runs/<run-id>/` with `manifest.json`, `results.jsonl`, `ledger.jsonl`, `lock` and per-case
/// scratch directories under `cases/`.
public struct RunStore: Sendable {
    public let stateDirectory: URL

    public init(stateDirectory: URL) {
        self.stateDirectory = stateDirectory.standardizedFileURL
    }

    public var runsDirectory: URL { stateDirectory.appendingPathComponent("runs", isDirectory: true) }

    /// A fresh opaque run identifier: UTC time and 64 random bits.
    public static func newRunID(now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        let random = (0..<8).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        return "r-\(formatter.string(from: now).lowercased())-\(random)"
    }

    /// Lower-case letters, digits and hyphens: never a path.
    public static func isRunID(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        return (3...64).contains(bytes.count) && bytes.first != UInt8(ascii: "-")
            && bytes.allSatisfy { ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == UInt8(ascii: "-") }
    }

    public func create(_ manifest: RunManifest) throws -> RunHandle {
        guard Self.isRunID(manifest.runID) else { throw HarnessError(.usage, "run identifiers are a-z, 0-9 and -") }
        let directory = runsDirectory.appendingPathComponent(manifest.runID, isDirectory: true)
        let manager = FileManager.default
        guard !manager.fileExists(atPath: directory.path) else {
            throw HarnessError(.storage, "run \(manifest.runID) already exists; use resume")
        }
        try DurableFile.createDirectory(directory)
        try DurableFile.write(
            StableJSON.encode(manifest, pretty: true), to: directory.appendingPathComponent("manifest.json"))
        return RunHandle(directory: directory, manifest: manifest)
    }

    public func open(_ runID: String) throws -> RunHandle {
        guard Self.isRunID(runID) else { throw HarnessError(.usage, "run identifiers are a-z, 0-9 and -") }
        let directory = runsDirectory.appendingPathComponent(runID, isDirectory: true)
        let url = directory.appendingPathComponent("manifest.json")
        guard let data = FileManager.default.contents(atPath: url.path) else {
            throw HarnessError(.unknownRun, "there is no run \(runID) in \(stateDirectory.path)")
        }
        return RunHandle(
            directory: directory, manifest: try StableJSON.decode(RunManifest.self, from: data, at: url.path))
    }

    public func runIDs() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: runsDirectory.path)) ?? []
        return names.filter(Self.isRunID).sorted()
    }
}

/// One run's directory.
public struct RunHandle: Sendable {
    public let directory: URL
    public let manifest: RunManifest

    public var resultsFile: URL { directory.appendingPathComponent("results.jsonl") }
    public var ledger: ActionLedger { ActionLedger(file: directory.appendingPathComponent("ledger.jsonl")) }
    public var lockFile: URL { directory.appendingPathComponent("lock") }

    /// A per-case scratch directory inside the run.
    public func scratch(for caseID: String) throws -> URL {
        let url = directory.appendingPathComponent("cases", isDirectory: true).appendingPathComponent(
            caseID, isDirectory: true)
        try DurableFile.createDirectory(url)
        return url
    }

    public func append(_ row: ResultRow) throws {
        try DurableFile.appendLine(StableJSON.encode(row), to: resultsFile)
    }

    /// Every recorded row, oldest first.
    public func results() throws -> [ResultRow] {
        try DurableFile.lines(of: resultsFile).enumerated().map {
            try StableJSON.decode(ResultRow.self, from: $1, at: "\(resultsFile.path):\($0 + 1)")
        }
    }

    /// The latest row of each case.
    public func latestResults() throws -> [String: ResultRow] {
        var latest = [String: ResultRow]()
        for row in try results() { latest[row.caseID] = row }
        return latest
    }

    public func lock() throws -> RunLock { try RunLock(file: lockFile, runID: manifest.runID) }
}

/// An exclusive advisory lock held for the life of one harness process working on a run. The operating system
/// releases it when the process exits, so a crash never leaves a stale lock; a second launch is refused.
public final class RunLock: @unchecked Sendable {
    private var descriptor: Int32

    public init(file: URL, runID: String) throws {
        let fd = open(file.path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw HarnessError(.storage, "cannot open the lock of run \(runID)") }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            _ = close(fd)
            throw HarnessError(.alreadyRunning, "another lisa-verify process is working on run \(runID)")
        }
        descriptor = fd
    }

    public func release() {
        guard descriptor >= 0 else { return }
        _ = flock(descriptor, LOCK_UN)
        _ = close(descriptor)
        descriptor = -1
    }

    deinit { release() }
}

/// Durable writes: appends and replacements reach stable storage before the call returns.
public enum DurableFile {
    public static func createDirectory(_ url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            throw HarnessError(.storage, "cannot create \(url.path)")
        }
    }

    /// Writes `data` to a new sibling file, flushes it and renames it over `url`.
    public static func write(_ data: Data, to url: URL) throws {
        let staging = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).staging")
        guard FileManager.default.createFile(atPath: staging.path, contents: nil) else {
            throw HarnessError(.storage, "cannot write \(url.path)")
        }
        do {
            let handle = try FileHandle(forWritingTo: staging)
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
        } catch {
            throw HarnessError(.storage, "cannot write \(url.path)")
        }
        // rename(2) replaces the target atomically.
        guard rename(staging.path, url.path) == 0 else { throw HarnessError(.storage, "cannot replace \(url.path)") }
    }

    /// Appends one line and flushes it to stable storage.
    public static func appendLine(_ data: Data, to url: URL) throws {
        guard !data.contains(0x0A) else { throw HarnessError(.storage, "a record cannot contain a line break") }
        if !FileManager.default.fileExists(atPath: url.path) {
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
                throw HarnessError(.storage, "cannot create \(url.path)")
            }
        }
        do {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data + Data([0x0A]))
            try handle.synchronize()
        } catch {
            throw HarnessError(.storage, "cannot append to \(url.path)")
        }
    }

    /// The complete lines of a file; a torn final line from an interrupted append is ignored.
    public static func lines(of url: URL) throws -> [Data] {
        guard let data = FileManager.default.contents(atPath: url.path) else { return [] }
        var lines = data.split(separator: 0x0A, omittingEmptySubsequences: true).map { Data($0) }
        if data.last != 0x0A, !lines.isEmpty { lines.removeLast() }
        return lines
    }

    public static func sha256(of url: URL) -> String? {
        FileManager.default.contents(atPath: url.path).map(Digests.sha256Hex)
    }
}

/// Times in results: UTC, ISO 8601 with milliseconds.
public enum HarnessClock {
    public static func timestamp(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: date)
    }
}
