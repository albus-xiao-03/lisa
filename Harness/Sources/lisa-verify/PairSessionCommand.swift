import ArgumentParser
import Foundation
import LisaVerifyCases
import LisaVerifyKit

struct PairSessionCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "pair-session", abstract: "Start a paired-device session of a case.")

    @Argument(help: "A paired case, for example OV-NEAR-MI-01.") var caseID: String
    @Option(help: "mac,iphone | mac,ipad | iphone,ipad") var devices: String?
    @Option(help: "shared-wifi | no-internet | no-access-point") var condition: String?
    @Option var design: String?
    @Option(name: .customLong("run"), help: "Add the session to this run instead of starting a new one.")
    var existingRun: String?
    @OptionGroup var storeOptions: StoreOptions

    func run() throws {
        let verifyCase = try VerifyCatalogue.find(try VerifyCaseID(caseID))
        guard verifyCase.paired else { throw VerifyError.invalidInput("\(verifyCase.id) is not a paired case") }
        if verifyCase.session == "X1" {
            guard let existingRun, let design, ["A", "B"].contains(design),
                !verifyCase.diagnosticProbe || design == "A",
                let expected = verifyCase.pairing
            else {
                throw VerifyError.invalidInput(
                    "X1 needs --run <run-id> from the start script (§9.1) and --design A|B (A only for probes)")
            }
            try HarnessInfo.withX1(existingRun, home: storeOptions.home) { store, run in
                guard run.selection.contains(verifyCase.id) else { throw VerifyError.invalidInput("case outside run") }
                var bindings = [String: String]()
                for d in expected.devices.components(separatedBy: ",") {
                    let q = try X1InstallationQualification(run, store: store, device: d)
                    guard q.verdict == "PASS", let current = q.current else {
                        throw VerifyError.store("qualify \(d) before issuance")
                    }
                    bindings[d] = current
                }
                let session = try VerifyPairSession(
                    runID: run.id, caseID: verifyCase.id, devices: devices ?? expected.devices,
                    condition: condition ?? expected.condition, design: design, pairing: expected,
                    installations: bindings)
                try PairSessionLog.append(session, store: store)
                print(
                    "Run \(run.id)  \(caseID)  \(design)  \(session.devices)  \(session.condition)  nonce \(session.nonce)"
                )
                for (d, role) in session.roles {
                    print("\(role.rawValue)  \(X1LaunchTarget(rawValue:d)?.mapping ?? d)")
                }
                if verifyCase.diagnosticProbe { print(verifyCase.manualSteps.joined(separator: "\n")) }
            }
            return
        }
        guard let devices, let condition, design == nil else {
            throw VerifyError.invalidInput("provide --devices and --condition")
        }
        let store = storeOptions.store
        let runRecord: VerifyRun
        if let existingRun {
            runRecord = try store.load(try VerifyRunID(existingRun))
            guard !runRecord.isX1 else { throw VerifyError.invalidInput("X1 only accepts X1 cases") }
        } else {
            runRecord = VerifyRun(
                id: VerifyRunID.generate(), mode: .device, createdAt: VerifyClock.wallClock(),
                commit: HarnessInfo.commit(), harnessVersion: HarnessInfo.version, selection: [verifyCase.id])
            try store.create(runRecord)
        }
        let session = try VerifyPairSession(
            runID: runRecord.id, caseID: verifyCase.id, devices: devices, condition: condition)
        try PairSessionLog.append(session, store: store)
        print("Run \(runRecord.id)   case \(verifyCase.id)   condition \(condition)")
        print("Session nonce (enter it on both devices): \(session.nonce)")
        for (device, role) in session.roles {
            print(
                "  \(device): role \(role.rawValue), correlated case \(verifyCase.id.correlated(role)); scheme LisaProof, "
                    + "test plan X1, destination \(VerifyPairSession.destination(for: device))")
        }
        print("Steps: lisa-verify guide \(verifyCase.id)")
    }
}

/// The run's `pair-sessions.jsonl`, append-only.
enum PairSessionLog {
    static func append(_ session: VerifyPairSession, store: VerifyRunStore) throws {
        let file = store.directory(of: session.runID).appendingPathComponent("pair-sessions.jsonl")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var line = try encoder.encode(session)
        line.append(UInt8(ascii: "\n"))
        try VerifyRunStore.write(line, to: file, append: true)
    }
}
