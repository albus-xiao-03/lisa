import ArgumentParser
import Foundation
import LisaVerifyKit

struct AttachBuildCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "attach-build", abstract: "Attach the one X1 Build For Testing log for this device.")
    @Argument var runID: String
    @Argument var caseID: String
    @Option var log: String
    @Option var derivedData: String
    @Option var exitStatus: Int?
    @Option var device: String?
    @OptionGroup var storeOptions: StoreOptions

    func run() throws {
        try HarnessInfo.withX1(runID, home: storeOptions.home) { store, run in
            try attach(run, store: store, plans: AppleToolRunner.plans)
        }
    }

    func attach(
        _ run: VerifyRun, store: VerifyRunStore, read: X1BundleAttribution.Reader = ReadXcresultCommand.read,
        plans: () -> String
    ) throws {
        let target = try X1LaunchTarget(caseID: caseID)
        let result = try VerifyAppleEvidence.attach(
            run, store: store, target: target, device: device,
            log: URL(fileURLWithPath: log), dd: URL(fileURLWithPath: derivedData), exit: exitStatus, read: read,
            plans: plans)
        print(
            "Build checkpoint consumed. \(result["attribution"]), destination \(result["destination"]), \(result["class"])."
        )
        if let count = result.values["identityOccurrences"], count != "1" {
            print("Build identity records \(count), distinct \(result["distinctIdentities"]).")
            if result["status"] == "accepted" { print(result["reason"]) }
        }
        guard result["status"] == "accepted" else {
            throw VerifyError.invalidInput(result.values["localReason"] ?? result["reason"])
        }
        print(result["script"])
    }
}
