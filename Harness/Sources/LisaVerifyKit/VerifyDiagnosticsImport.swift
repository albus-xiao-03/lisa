// `import-diagnostics <run-id> <file>` (plan §10.8 "Commands"): a device's exported `results.jsonl` or
// `evidence.jsonl` (the X1 proof app's, or the production Diagnostics export later) joins the run. Result lines must
// belong to the run and name a known case; an evidence file is kept under `evidence/` by its digest and never
// overwrites another.

import Foundation
import LisaCrypto

/// Imports a device's exported file into a run.
public enum VerifyDiagnosticsImport {
    public struct Outcome: Sendable, Equatable {
        public var resultsAdded = 0
        public var resultsAlreadyPresent = 0
        public var evidenceFile: String?
    }

    /// - Parameter knownCase: whether a (base) case ID is in the catalogue.
    public static func importFile(
        _ file: URL, into run: VerifyRunID, store: VerifyRunStore, knownCase: (VerifyCaseID) -> Bool
    ) throws(VerifyError) -> Outcome {
        guard let data = FileManager.default.contents(atPath: file.path) else {
            throw .invalidInput("can't read \(file.path)")
        }
        let metadata = try store.load(run)
        if metadata.isX1 {
            do { return try importX1(data, into: metadata, store: store, knownCase: knownCase) } catch {
                throw .invalidInput("X1 import rejected: \(error)")
            }
        }
        let lines = data.split(separator: UInt8(ascii: "\n")).filter { !$0.isEmpty }
        let records = lines.compactMap { try? JSONDecoder().decode(VerifyResultRecord.self, from: Data($0)) }
        var outcome = Outcome()
        if !lines.isEmpty, records.count == lines.count {
            let existing = try store.results(of: run)
            for record in records {
                guard record.runID == run.text else {
                    throw .invalidInput("\(file.lastPathComponent) has a result of run \(record.runID), not \(run)")
                }
                let (caseID, _) = try VerifyCaseID.parseCorrelated(record.caseID)
                guard knownCase(caseID) else { throw .unknownCase(caseID.text) }
            }
            for record in records {
                if existing.contains(record) {
                    outcome.resultsAlreadyPresent += 1
                } else {
                    try store.append(record, to: run)
                    outcome.resultsAdded += 1
                }
            }
            return outcome
        }
        let digest = Digests.sha256Hex(data)
        let name = "\(digest.prefix(16))-\(file.lastPathComponent)"
        let target = store.evidenceDirectory(of: run).appendingPathComponent(name)
        if !FileManager.default.fileExists(atPath: target.path) {
            guard
                FileManager.default.createFile(
                    atPath: target.path, contents: data, attributes: [.posixPermissions: 0o600])
            else { throw .store("can't write \(target.path)") }
        }
        outcome.evidenceFile = name
        return outcome
    }

    private static func importX1(
        _ data: Data, into run: VerifyRun, store: VerifyRunStore, knownCase: (VerifyCaseID) -> Bool
    ) throws -> Outcome {
        guard X1RunSetup.setupComplete(run, store: store), data.last == 10 else {
            throw VerifyError.invalidInput("incomplete setup or truncated file")
        }
        var source: String?
        var batch = [String: Data]()
        var conflict = false
        var count = 0
        for line in data.dropLast().split(separator: 10, omittingEmptySubsequences: false) {
            count += 1
            guard !line.isEmpty, let obj = try JSONSerialization.jsonObject(with: line) as? [String: Any],
                obj["runID"] as? String == run.id.text,
                let event = obj["eventID"] as? String, !event.isEmpty, let name = obj["caseID"] as? String,
                let status = obj["status"] as? String, VerifyStatus(rawValue: status) != nil
            else { throw VerifyError.invalidInput("wrong run or invalid event") }
            let special = ["device-local-network", "cleanup-b"].contains(name)
            if !special {
                let (id, role) = try VerifyCaseID.parseCorrelated(name)
                guard knownCase(id), run.selection.contains(id), (role != nil) == id.text.hasPrefix("OV-NEAR-") else {
                    throw VerifyError.invalidInput("unexpected X1 scope")
                }
            }
            let kind: String
            if let origin = obj["origin"] as? [String: Any] {
                kind = "evidence"
                guard origin["runID"] as? String == run.id.text, let base = origin["caseID"] as? String,
                    name == base || name == base + "@" + (origin["role"] as? String ?? ""),
                    obj["check"] is String, obj["monotonicNanoseconds"] is NSNumber, obj["wallClock"] is String,
                    obj["checks"] == nil, obj["details"] is [String: String], origin["configuration"] is [String: Any],
                    [
                        "attempt", "mode", "deviceID", "platform", "commit", "installationToken", "installationMarker",
                        "buildAction", "productFingerprint", "executionID",
                    ].allSatisfy({ origin[$0] is String })
                else { throw VerifyError.invalidInput("invalid evidence origin or shape") }
            } else {
                kind = "results"
                let record = try JSONDecoder().decode(VerifyResultRecord.self, from: Data(line))
                guard !special, record.buildAction != nil, record.productFingerprint != nil,
                    record.installationToken != nil,
                    record.installationMarker != nil, record.deviceID != nil, obj["check"] == nil
                else { throw VerifyError.invalidInput("incomplete result origin") }
            }
            guard source == nil || source == kind else { throw VerifyError.invalidInput("mixed file") }
            source = kind
            let canonical = try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
            if let previous = batch[event], previous != canonical { conflict = true }
            batch[event] = canonical
        }
        guard let source else { throw VerifyError.invalidInput("empty file") }
        let existing = try store.importedData(run.id, source: source)
        var added = 0
        for (key, value) in batch {
            if let old = existing[key] { if old != value { conflict = true } } else { added += 1 }
        }
        var outcome = Outcome()
        outcome.resultsAlreadyPresent = count - added
        if added == 0 && !conflict { return outcome }
        let digest = Digests.sha256Hex(data)
        let file = UUID().uuidString + ".jsonl"
        try VerifyRunStore.write(data, to: store.evidenceDirectory(of: run.id).appendingPathComponent(file))
        try store.append(
            X1Event(conflict ? "conflict" : "import", ["source": source, "file": file, "digest": digest]), to: run)
        if conflict {
            throw VerifyError.invalidInput("conflicting event IDs. File quarantined. Positive credit blocked")
        }
        if source == "results" { outcome.resultsAdded = added } else { outcome.evidenceFile = file }
        return outcome
    }
}
