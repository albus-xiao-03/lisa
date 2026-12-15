import ArgumentParser
import Foundation
import LisaVerifyKit

struct X1StatusCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "x1-status", abstract: "Inspect X1 setup or recover a verified activation file.")
    @Option(name: .customLong("try")) var folder: String
    @Flag var envPath = false
    func run() throws {
        let dir = try X1RunSetup.directory(folder)
        let invocation = try X1RunSetup.line(dir, "invocation")
        let events = try X1RunSetup.ledger(dir).filter { $0["invocation"] == invocation }
        let state = events.last?["step"] ?? "unknown"
        let status = events.last?["status"] == nil ? state : "failed at " + state
        guard let home = try? X1RunSetup.directory(X1RunSetup.line(dir, "harness-home")),
            let recorded = events.first(where: { $0["step"] == "run" })?["run"] ?? (try? X1RunSetup.claimed(dir)),
            let id = try? VerifyRunID(recorded)
        else {
            let stage =
                FileManager.default.fileExists(atPath: dir.appendingPathComponent("run.claim").path)
                ? "claim without ID" : "partial try"
            throw VerifyError.store(
                "\(status). \(stage). No identified run. Preserve the folder for the next try's ledger.")
        }
        let store = VerifyRunStore(home: home)
        let lock = try X1RunLock(store: store, id: id)
        defer { withExtendedLifetime(lock) {} }
        guard let run = try? store.load(id) else {
            throw VerifyError.store("\(status). No readable run metadata. Use the next try.")
        }
        do {
            let path = try X1RunSetup.activate(run, store: store, folder: folder)
            if !envPath {
                print(
                    "Complete. Worktree \(run.x1?.worktree ?? ""), RUN \(id), TRY \(folder), LISA_VERIFY_HOME \(home.path)\nSource only this validated file:"
                )
            }
            print(path)
        } catch {
            if envPath { throw error }
            let missing = X1RunSetup.facts(run, store: store, folder: folder).filter { !$0.value }.keys.sorted().joined(
                separator: ", ")
            print(
                "Activation refused (\(status)): \(error). Missing: \(missing). Do not source. Use a trusted matching checkout for diagnostics."
            )
            let quote = X1RunSetup.quote
            var output = folder + "/return-run.json"
            var n = 1
            while FileManager.default.fileExists(atPath: output) {
                output = folder + "/return-run-\(n).json"
                n += 1
            }
            let cli = run.x1?.cli ?? "swift run lisa-verify"
            let prefix = cli == "swift run lisa-verify" ? cli : quote(cli)
            let root = run.x1 == nil ? " --try-root " + quote(dir.deletingLastPathComponent().path) : ""
            print("\(prefix) export \(quote(id.text)) --home \(quote(home.path)) --redacted \(quote(output))" + root)
        }
    }
}
