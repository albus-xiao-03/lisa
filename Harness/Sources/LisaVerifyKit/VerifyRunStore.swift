// The resumable run store (plan §10.8): `~/LisaVerify/runs/<run-id>/` with `run.json`, the ledger `actions.sqlite`,
// `results.jsonl` and `evidence/`. Results stay on the owner's machine and never enter the repository.

import Foundation
import LisaCrypto

/// The harness's local store. Run directories are created owner-only; `run.json` is replaced atomically and
/// `results.jsonl` is append-only.
public struct VerifyRunStore: Sendable {
    /// The harness home, `~/LisaVerify` unless `LISA_VERIFY_HOME` names another directory.
    public let home: URL

    public let synthetic: Bool

    public init(synthetic home: URL) {
        self.synthetic = true
        self.home = home
    }

    public init(home: URL) {
        self.synthetic = false
        self.home = home
    }

    public static func defaultHome(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let override = environment["LISA_VERIFY_HOME"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("LisaVerify", isDirectory: true)
    }

    public var runsDirectory: URL { home.appendingPathComponent("runs", isDirectory: true) }

    public func directory(of run: VerifyRunID) -> URL {
        runsDirectory.appendingPathComponent(run.text, isDirectory: true)
    }

    public func ledgerPath(of run: VerifyRunID) -> String {
        directory(of: run).appendingPathComponent("actions.sqlite").path
    }

    public func evidenceDirectory(of run: VerifyRunID) -> URL {
        directory(of: run).appendingPathComponent("evidence", isDirectory: true)
    }

    /// Creates a new run's directory and `run.json`; refuses an existing run.
    public func create(_ run: VerifyRun) throws(VerifyError) {
        let directory = directory(of: run.id)
        guard !FileManager.default.fileExists(atPath: directory.path) else {
            throw .store("run \(run.id) already exists")
        }
        do {
            try FileManager.default.createDirectory(
                at: evidenceDirectory(of: run.id), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        } catch {
            throw .store("can't create \(directory.path): \(error)")
        }
        var stored = run
        if synthetic { stored.synthetic = true }
        try save(stored)
    }

    public func load(_ id: VerifyRunID) throws(VerifyError) -> VerifyRun {
        let file = directory(of: id).appendingPathComponent("run.json")
        guard let data = FileManager.default.contents(atPath: file.path) else { throw .runNotFound(id.text) }
        do {
            let run = try JSONDecoder().decode(VerifyRun.self, from: data)
            guard run.id == id, (run.synthetic == true) == synthetic else {
                throw VerifyError.store("run identity or store mismatch")
            }
            return run
        } catch {
            throw .store("run.json of \(id) is unreadable: \(error)")
        }
    }

    /// Replaces `run.json` atomically.
    public func save(_ run: VerifyRun) throws(VerifyError) {
        let file = directory(of: run.id).appendingPathComponent("run.json")
        do {
            try Self.encoder().encode(run).write(to: file, options: .atomic)
        } catch {
            throw .store("can't write \(file.path): \(error)")
        }
    }

    /// Appends one result line and flushes it to storage before returning.
    public func append(_ record: VerifyResultRecord, to run: VerifyRunID) throws(VerifyError) {
        let file = directory(of: run).appendingPathComponent("results.jsonl")
        do {
            var line = try Self.encoder().encode(record)
            line.append(UInt8(ascii: "\n"))
            if !FileManager.default.fileExists(atPath: file.path) {
                guard
                    FileManager.default.createFile(
                        atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
                else { throw VerifyError.store("can't create \(file.path)") }
            }
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
            try handle.synchronize()
        } catch let error as VerifyError {
            throw error
        } catch {
            throw .store("can't append to \(file.path): \(error)")
        }
    }

    /// Every result line of a run, in order.
    public func results(of run: VerifyRunID) throws(VerifyError) -> [VerifyResultRecord] {
        let file = directory(of: run).appendingPathComponent("results.jsonl")
        let data = FileManager.default.contents(atPath: file.path) ?? Data()
        var records: [VerifyResultRecord] = []
        for (index, line) in data.split(separator: UInt8(ascii: "\n")).enumerated() where !line.isEmpty {
            do {
                records.append(try JSONDecoder().decode(VerifyResultRecord.self, from: Data(line)))
            } catch {
                throw .store("results.jsonl line \(index + 1) of \(run) is unreadable: \(error)")
            }
        }
        do {
            let imports = try importedData(run, source: "results")
            for line in imports.values {
                records.append(try JSONDecoder().decode(VerifyResultRecord.self, from: line))
            }
        } catch { throw .store("invalid imported results: \(error)") }
        if !records.contains(where: { $0.eventID != nil }) { return records }
        return records.sorted { ($0.eventID ?? "") < ($1.eventID ?? "") }
    }

    /// The runs in the store, oldest first.
    public func runs() -> [VerifyRunID] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: runsDirectory.path)) ?? []
        return names.compactMap { try? VerifyRunID($0) }.sorted()
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}

/// Append-only facts. Sensitive fields never leave the local ledger.
public struct X1Event: Codable, Equatable, Sendable {
    public let id, at, kind, device: String
    public let values: [String: String]
    public init(_ kind: String, device: String = "", _ values: [String: String] = [:]) {
        self.id = UUID().uuidString
        self.at = Date().ISO8601Format(.iso8601(timeZone: .gmt, includingFractionalSeconds: true))
        self.kind = kind
        self.device = device
        self.values = values
    }
    public subscript(_ key: String) -> String { values[key] ?? "" }
}

extension VerifyRunStore {
    public static func write(_ data: Data, to url: URL, append: Bool = false) throws {
        let fd = open(url.path, O_WRONLY | O_CREAT | O_NOFOLLOW | (append ? O_APPEND : O_EXCL), 0o600)
        guard fd >= 0 else { throw VerifyError.store("cannot open \(url.lastPathComponent) exclusively or for append") }
        let h = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try h.write(contentsOf: data)
        try h.synchronize()
        try h.close()
    }

    public static func lines<T: Decodable>(_ type: T.Type, _ url: URL) throws -> [T] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        guard data.isEmpty || data.last == 10 else { throw VerifyError.store("incomplete \(url.lastPathComponent)") }
        return try data.split(separator: 10).map { try JSONDecoder().decode(type, from: Data($0)) }
    }

    /// Each completed import is an immutable file. Uncommitted partial batches are never consulted.
    public func importedData(_ id: VerifyRunID, source: String) throws -> [String: Data] {
        let dir = directory(of: id)
        let entries = try Self.lines(X1Event.self, dir.appendingPathComponent("apple-evidence.jsonl"))
        var rows = [String: Data]()
        for event in entries where event.kind == "import" && event["source"] == source {
            let file = event["file"]
            guard !file.contains("/"), file.hasSuffix(".jsonl") else { throw VerifyError.store("invalid import path") }
            let data = try Data(contentsOf: evidenceDirectory(of: id).appendingPathComponent(file))
            guard Digests.sha256Hex(data) == event["digest"] else { throw VerifyError.store("changed import") }
            for line in data.split(separator: 10) {
                guard let obj = try JSONSerialization.jsonObject(with: line) as? [String: Any],
                    let key = obj["eventID"] as? String
                else { throw VerifyError.store("invalid import") }
                let record = try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
                if let old = rows[key], old != record { throw VerifyError.store("conflicting event") }
                rows[key] = record
            }
        }
        return rows
    }
    public func events(_ run: VerifyRun) throws -> [X1Event] {
        // A cached run cannot supply installation or publication credit once its metadata is decommissioned.
        _ = try load(run.id)
        var result = try ["apple-evidence", "attempts"].flatMap {
            try Self.lines(X1Event.self, directory(of: run.id).appendingPathComponent($0 + ".jsonl"))
        }
        let local = directory(of: run.id).appendingPathComponent("local-sensitive.json")
        if FileManager.default.fileExists(atPath: local.path) {
            result += try Self.lines(X1Event.self, local)
        }
        return result
    }

    public func append(_ event: X1Event, to run: VerifyRun) throws {
        let name =
            switch event.kind {
            case "install", "attempt": "attempts"
            case "publication", "reservation", "invalidated": "local-sensitive"
            default: "apple-evidence"
            }
        let suffix = name == "local-sensitive" ? ".json" : ".jsonl"
        var data = try Self.encoder().encode(event)
        data.append(10)
        try Self.write(data, to: directory(of: run.id).appendingPathComponent(name + suffix), append: true)
    }
}
