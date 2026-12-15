import ArgumentParser
import LisaVerifyKit

struct AttemptCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "attempt", abstract: "Issue a FETCH, permission, cleanup-b or replacement installation attempt.")
    @Argument var runID: String
    @Argument var scope: String
    @Option var device: String
    @Option var check: String?
    @Option var peer: String?
    @OptionGroup var storeOptions: StoreOptions

    func run() throws {
        try HarnessInfo.withX1(runID, home: storeOptions.home) { store, run in
            guard X1LaunchTarget(rawValue: device) != nil,
                scope == "permission" ? ["prompt", "denial"].contains(check ?? "") : check == nil,
                scope == "cleanup-b" ? peer != nil && peer != device : peer == nil,
                scope == "install" || scope == "permission" || scope == "cleanup-b"
                    || scope.hasPrefix("OV-APPLE-X1-FETCH-")
            else { throw VerifyError.invalidInput("invalid device, scope, --check or --peer") }
            if scope == "install" {
                _ = try X1InstallationQualification.issue(run, store: store, device: device, replace: true)
                let q = try X1InstallationQualification(run, store: store, device: device)
                print(
                    "Replacement \(q.sequence) pending. Redo E-2, permissions, FETCH, pairs and diagnostics involving \(device)."
                )
                if q.releasable, let token = q.current {
                    print("Installation token \(token)")
                } else {
                    print("Reconcile the installed product with preflight first.")
                }
                return
            }
            let name = check.map { scope + "." + $0 } ?? scope
            let id = try VerifyAttempt.issue(run, store: store, scope: name, device: device, peer: peer)
            print("\(device) \(name) · enter in Results\(peer.map{" on both devices (witness \($0))"} ?? ""): \(id)")
        }
    }
}
