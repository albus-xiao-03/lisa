// PROOF ONLY — Apps/Proof never ships. The proof app's four areas, under a permanent proof-only banner.

import SwiftUI

struct ProofRootView: View {
    @Environment(ProofModel.self) private var model

    @State private var help = false

    var body: some View {
        VStack(spacing: 0) {
            Text("PROOF ONLY — synthetic identities, never a production app")
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(6)
                .background(.orange)
            Button("Cleanup instructions") { help = true }.font(.caption)
                .alert("Discard proof data", isPresented: $help) {
                    Button("Close", role: .cancel) {}
                } message: {
                    Text(
                        "Use lisa-verify cleanup --all on the Mac first. After confirming abandonment, quit this app and run the LisaProofCleanup scheme in Xcode. No enrollment is required."
                    )
                }
            if !model.message.isEmpty {
                Text(model.message).font(.caption).padding(4)
            }
            TabView {
                RosterView().tabItem { Label("Roster", systemImage: "person.3") }
                NearbyProofView().tabItem { Label("Nearby", systemImage: "antenna.radiowaves.left.and.right") }
                FetchProbeView().tabItem { Label("Fetch", systemImage: "globe") }
                ResultsView().tabItem { Label("Results", systemImage: "list.bullet.clipboard") }
            }
        }
    }
}
