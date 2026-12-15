// PROOF ONLY — Apps/Proof never ships. The run's files on this device, in the app's Documents folder under
// `LisaProof/<run-id>/`: `evidence.jsonl` and `results.jsonl`, both append-only (a line is never rewritten). The owner
// exports them from the Results tab or the Files app and imports them with `lisa-verify import-diagnostics`
// (plan §10.8). They hold synthetic identifiers, public keys' hashes and timings only, never a secret.

import Foundation

struct ProofResultStore: Sendable {
    static let evidenceFile = "evidence.jsonl"
    static let resultsFile = "results.jsonl"

    let directory: URL

    enum Failure: Error, Equatable {
        case invalidRunID, damagedFile, failedWrite
    }

    init(runID: String) throws {
        guard runID.range(of: #"^[A-Za-z0-9-]{1,64}$"#, options: .regularExpression) != nil else {
            throw Failure.invalidRunID
        }
        let documents = try FileManager.default.url(
            for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        directory = documents.appendingPathComponent("LisaProof", isDirectory: true)
            .appendingPathComponent(runID, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func append(_ entry: ProofEvidenceEntry) throws {
        try appendLine(try Self.encoder.encode(entry), to: Self.evidenceFile)
    }

    func append(_ record: ProofResultRecord) throws {
        try appendLine(try Self.encoder.encode(record), to: Self.resultsFile)
    }

    private static let lock = NSLock()

    private static func stateURL() throws -> URL {
        let directory = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return directory.appendingPathComponent("LisaProof-Recovery.json")
    }
    static func load<State: Decodable>(_ type: State.Type) throws -> State? {
        try lock.withLock {
            do { return try JSONDecoder().decode(type, from: Data(contentsOf: stateURL())) } catch CocoaError
                .fileReadNoSuchFile
            { return nil }
        }
    }
    static func save<State: Encodable>(_ value: State) throws {
        try lock.withLock {
            let target = try stateURL()
            #if os(iOS)
                try encoder.encode(value).write(
                    to: target, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
                try encoder.encode(value).write(to: target, options: .atomic)
            #endif
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
            let handle = try FileHandle(forWritingTo: target)
            defer { try? handle.close() }
            try handle.synchronize()
        }
    }

    func evidence() -> [ProofEvidenceEntry] { (try? read(Self.evidenceFile)) ?? [] }
    func results() -> [ProofResultRecord] { (try? read(Self.resultsFile)) ?? [] }
    func validate() throws {
        let _: [ProofResultRecord] = try read(Self.resultsFile)
        let _: [ProofEvidenceEntry] = try read(Self.evidenceFile)
    }
    private func read<T: Decodable>(_ file: String) throws -> [T] {
        try Self.lock.withLock {
            let bytes: Data
            do { bytes = try Data(contentsOf: url(of: file)) } catch CocoaError.fileReadNoSuchFile { return [] }
            guard bytes.isEmpty || bytes.last == 10 else { throw Failure.damagedFile }
            return try bytes.split(separator: 10).map { try JSONDecoder().decode(T.self, from: Data($0)) }
        }
    }
    func url(of file: String) -> URL {
        directory.appendingPathComponent(file)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    private func appendLine(_ data: Data, to file: String) throws {
        try Self.lock.withLock {
            let target = url(of: file)
            if !FileManager.default.fileExists(atPath: target.path),
                !FileManager.default.createFile(
                    atPath: target.path, contents: nil, attributes: [.posixPermissions: 0o600])
            {
                throw Failure.failedWrite
            }
            let handle = try FileHandle(forUpdating: target)
            defer { try? handle.close() }
            let count = try handle.seekToEnd()
            if count > 0 {
                try handle.seek(toOffset: count - 1)
                guard try handle.read(upToCount: 1) == Data([10]) else { throw Failure.damagedFile }
            }
            try handle.write(contentsOf: data + Data([10]))
            try handle.synchronize()
        }
    }
}
