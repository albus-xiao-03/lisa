import ArgumentParser
import Foundation
import LisaVerifyKit

struct RecordGenerationCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "record-generation", abstract: "Record X1 project generation.")
    @Argument var runID: String
    @OptionGroup var storeOptions: StoreOptions
    func run() throws {
        let store = storeOptions.store
        let id = try VerifyRunID(runID)
        let lock = try X1RunLock(store: store, id: id)
        defer { withExtendedLifetime(lock) {} }
        let run = try store.load(id)
        let facts = X1RunSetup.facts(run, store: store)
        guard facts["ready"] == false, facts.filter({ $0.key != "ready" }).values.allSatisfy({ $0 }),
            let x = run.x1, x.worktree == FileManager.default.currentDirectoryPath,
            try !store.events(run).contains(where: { $0.kind == "generation" })
        else { throw VerifyError.store("unregistered, repeated or dirty generation") }
        guard try X1TestPlanWatch.sample(run, store: store) else {
            try store.append(X1Event("generation", ["clean": "false", "status": "invalid sample"]), to: run)
            throw VerifyError.store("dirty generation")
        }
        let tool = Process()
        let pipe = Pipe()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        tool.arguments = ["xcodegen", "--version"]
        tool.standardOutput = pipe
        try tool.run()
        let version = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        tool.waitUntilExit()
        guard tool.terminationStatus == 0, !version.isEmpty else {
            throw VerifyError.store("XcodeGen version unavailable")
        }
        try store.append(X1Event("generation", ["version": version, "clean": "true", "status": ""]), to: run)
    }
}
