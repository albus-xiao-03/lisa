import ArgumentParser
import Foundation
import LisaVerifyKit

struct X1CLICommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "x1-cli",
        abstract: "Build once, attach, preflight, smoke test and record one physical X1 destination.")
    @Argument var runID: String
    @Argument(help: "mac, iphone or ipad") var device: String
    @Option(name: .customLong("try")) var folder: String
    @Option var udid: String?
    @Flag var testsOnly = false
    @OptionGroup var storeOptions: StoreOptions

    private struct Tools: X1Tools {
        func build(_ command: [String], log: FileHandle) throws -> Int { AppleToolRunner.run(command, log: log).status }
        func test(_ command: [String], log: FileHandle) throws -> Int { AppleToolRunner.run(command, log: log).status }
        func read(_ path: URL) -> VerifyXcresultSummary { ReadXcresultCommand.read(path) }
        func signature(_ app: URL, _ target: X1LaunchTarget) -> ApplePreflightX1.Signature {
            PreflightCommand.signature(app, target)
        }
        func plans() -> String { AppleToolRunner.plans() }
        func confirmEnded() -> Bool {
            print(
                "Previous CLI test still pending. Only after verifying the exact action has ended, type ENDED to reconcile and retry."
            )
            return readLine() == "ENDED"
        }
        func report(_ message: String) { print(message) }
    }

    func execute(_ run: VerifyRun, store: VerifyRunStore, tools: any X1Tools) throws {
        guard let target = X1LaunchTarget(rawValue: device) else {
            throw ValidationError("expected mac, iphone or ipad")
        }
        try X1CLIPipeline.execute(
            run, store: store, target: target, folder: folder, device: udid, testsOnly: testsOnly, tools: tools)
    }

    func run() throws {
        try HarnessInfo.withX1(runID, home: storeOptions.home) { store, run in
            #if os(macOS)
                try execute(run, store: store, tools: Tools())
            #else
                try X1RunSetup.bind(run, store: store, folder: folder)
                throw VerifyError.invalidInput("X1 requires the owner's Mac with Xcode")
            #endif
        }
    }
}
