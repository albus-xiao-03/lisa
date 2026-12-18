// `lisa-verify cleanup <run-id>` (plan §10.8 "Owner resources, cleanup and revocation"): lists what the run created
// and removes what the harness itself holds — the run's own directory in the store, nothing else. Provider-side items
// are the owner's to remove in the provider's UI (CLEANUP.md); the verification Core's container and volume join this
// command at M3, behind the stopped-target check.

import ArgumentParser
import Foundation
import LisaVerifyKit

struct CleanupCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "cleanup", abstract: "Remove one local run or preview comprehensive proof cleanup.")

    @Argument(help: "The run ID.") var runID: String?
    @Flag(help: "Preview owner-test decommissioning.") var all = false
    @Flag(help: "Request interactive abandonment or resume. Requires --all.") var apply = false
    @Option(help: "Historical alias such as sim-1 or iphone-2. Repeat for each additional device.") var destination:
        [String] = []
    @Option(help: "Local cleanup and uninstall reported by owner. Repeat for each alias.") var cleared: [String] = []
    @Option(help: "Additional dedicated absolute export path. Repeat as needed.") var exports: [String] = []
    @Flag(help: "Remove without asking (otherwise type the run ID to confirm).") var yes = false
    @Option(help: "Respond to a LisaProofCleanup challenge after host abandonment.") var authorizeDevice: String?
    @Flag(help: "Abandon verification for device cleanup only. Retain blocked host resources.") var devicesFirst = false
    @Option(help: "Explicit shared Xcode project DerivedData root. Only identified proof products are selected.")
    var derivedData: [String] = []
    @OptionGroup var storeOptions: StoreOptions

    func run() throws {
        if all {
            guard runID == nil, !yes, !devicesFirst || (apply && cleared.isEmpty), cleared.isEmpty || apply else {
                throw ValidationError("Use --all separately. --yes only applies to one run.")
            }
            guard
                try OwnerCleanup.run(
                    home: storeOptions.home, destinations: destination, exports: exports,
                    cleared: cleared, apply: apply, challenge: authorizeDevice, shared: derivedData,
                    devicesFirst: devicesFirst)
            else { throw ExitCode.failure }
            return
        }
        guard let runID, !devicesFirst, derivedData.isEmpty, authorizeDevice == nil, !apply, destination.isEmpty,
            cleared.isEmpty, exports.isEmpty
        else {
            throw ValidationError("Specify one run ID or use --all.")
        }
        let store = storeOptions.store
        let run = try VerifyRunID(runID)
        let lock = try X1RunLock(store: store, id: run)
        defer { withExtendedLifetime(lock) {} }
        _ = try store.load(run)
        let items = store.items(of: run)
        print(
            "Run \(run) created \(items.count) local item\(items.count == 1 ? "" : "s") under \(store.directory(of: run).path):"
        )
        for item in items { print("  \(item)") }
        if !yes {
            print("Type the run ID to remove them:")
            guard readLine(strippingNewline: true) == run.text else {
                print("Nothing removed.")
                return
            }
        }
        try store.remove(run)
        print(
            "Removed \(store.directory(of: run).path). Provider-side items, if any, are listed in Harness/docs/CLEANUP.md."
        )
    }
}
