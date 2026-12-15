import ArgumentParser
import Foundation
import LisaVerifyKit

struct AssumptionCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "assumption", abstract: "Record an owner observation or an irreversible test-plan repair.")
    @Argument var runID: String
    @Argument var name: String
    @Option var status: String
    @Option var observed: String?
    @OptionGroup var storeOptions: StoreOptions
    func run() throws {
        let note = (observed ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let repair = name == "test-plans"
        guard
            repair
                ? status == "repaired"
                : ["S-1", "S-2", "S-3", "S-4", "S-5"].contains(name) && ["held", "not-held"].contains(status),
            note.count <= 500, status == "held" || !note.isEmpty
        else {
            throw VerifyError.invalidInput(
                "use held, not-held or test-plans --status repaired. Supply --observed (1–500 characters) unless held")
        }
        try HarnessInfo.withX1(runID, home: storeOptions.home) { store, run in
            try store.append(
                X1Event(repair ? "repair" : "assumption", ["name": name, "status": status, "observed": note]), to: run)
            print("Recorded \(name) \(status)")
        }
    }
}
