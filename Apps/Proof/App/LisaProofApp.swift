// PROOF ONLY — Apps/Proof is the X1 proof app (plan §10.6, §10.8 scheme `LisaProof`). It never ships, is linked by
// no product, and its roster, keys and certificates are synthetic and local.

import SwiftUI

@main
struct LisaProofApp: App {
    private let lease: CleanupLease?
    @State private var launch: ProofLaunch<ProofModel, ProofCleanupWorker>

    init() {
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
        let held = try? CleanupNode.find(home).map { try CleanupLease($0) }
        lease = held
        _launch = State(
            initialValue: ProofLaunch<ProofModel, ProofCleanupWorker>(
                arguments: CommandLine.arguments, exclusive: held != nil, normal: { ProofModel() },
                discard: {
                    guard let id = Bundle.main.bundleIdentifier,
                        ["org.example.lisa.proof", "dev.albusxiao.lisa.proof"].contains(id)
                    else { return nil }
                    return ProofCleanupWorker(home: home, domain: id)
                }))
    }

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .cleanup(let cleanup):
                ProofCleanupView(cleanup: cleanup)
            case .verification(let model):
                ProofRootView().environment(model)
            case .blocked:
                Text("BLOCKED · Check the proof sandbox or close the other LisaProof process.")
            }
        }
    }
}
