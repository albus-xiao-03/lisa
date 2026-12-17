// `lisa-verify report <run-id>` (plan §10.8): writes and prints the run's `summary.md`.

import ArgumentParser
import Foundation
import LisaVerifyCases
import LisaVerifyKit

struct ReportCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "report", abstract: "Write the run's summary.md.")

    @Argument(help: "The run ID.") var runID: String
    @Option var prepareWindow: String?
    @Option(name: .customLong("try")) var folder: String?
    @Option var beforeBuild: String?
    @Option var beforeTest: String?
    @OptionGroup var storeOptions: StoreOptions

    func run() throws {
        let store = storeOptions.store
        let run = try store.load(try VerifyRunID(runID))
        let actions = [prepareWindow, beforeBuild, beforeTest].compactMap { $0 }
        guard actions.count <= 1, (folder == nil) == (prepareWindow == nil), actions.isEmpty || run.isX1 else {
            throw VerifyError.invalidInput("choose one X1 window action. Only preparation requires --try")
        }
        if run.isX1 {
            let lock = try X1RunLock(store: store, id: run.id)
            defer { withExtendedLifetime(lock) {} }
            if let device = actions.first {
                guard X1LaunchTarget(rawValue: device) != nil else { throw VerifyError.invalidInput("unknown device") }
                guard folder == nil || folder == run.x1?.folder else { throw VerifyError.store("wrong try") }
                try HarnessInfo.guardX1(store, run)
                if let folder {
                    let path = folder + "/" + device
                    guard mkdir(path, 0o700) == 0 else {
                        throw VerifyError.store("use a new try. Device folder already exists or unavailable")
                    }
                    let destination = try X1RunSetup.deviceFolder(run, device: device)
                    try store.append(
                        X1Event(
                            "prepared", device: device, ["folderID": try VerifyAppleEvidence.folderID(destination)]),
                        to: run)
                    print("Set Custom DerivedData to \(path)/dd")
                    return
                }
                try ReadXcresultCommand.scan(run, store: store)
                let action = beforeTest == nil ? "build" : "test"
                let id = try X1BundleAttribution.checkpoint(
                    run, store: store, device: device, action: action, read: ReadXcresultCommand.read)
                if action == "build",
                    let message = try X1BundleAttribution.copyMessage(store.events(run), device: device)
                {
                    print(message)
                }
                print("Pending \(device) \(action) checkpoint \(id)")
                return
            }
            _ = try X1TestPlanWatch.sample(run, store: store)
            try ReadXcresultCommand.scan(run, store: store)
            let summary = try VerifyReport.x1(run, store: store, cases: VerifyCatalogue.all)
            try Data(summary.utf8).write(
                to: store.directory(of: run.id).appendingPathComponent("summary.md"), options: .atomic)
            print(summary)
            return
        }
        let results = try store.results(of: run.id)
        let selected = Set(run.selection)
        let named = Set(results.compactMap { try? VerifyCaseID.parseCorrelated($0.caseID).0 })
        let cases = VerifyCatalogue.all.filter { selected.contains($0.id) || named.contains($0.id) }
        let summary = VerifyReport.summary(run: run, results: results, cases: cases)
        let file = store.directory(of: run.id).appendingPathComponent("summary.md")
        try Data(summary.utf8).write(to: file, options: .atomic)
        print(summary)
        print("Written: \(file.path)")
    }
}
