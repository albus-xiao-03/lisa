// PROOF ONLY. The cleanup scene owns no verification model or navigation destination.
import SwiftUI

struct ProofCleanupView: View {
    let cleanup: ProofCleanupWorker
    @State private var busy = false
    @State private var inventory: ProofCleanup.Inventory?
    @State private var response = ""
    @State private var outcome: [String] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("LisaProof cleanup").font(.headline)
                Text(
                    "First abandon verification on the Mac with lisa-verify cleanup --all --apply. Stop all other proof installations. This permanently discards proof keys, enrollment, results, installation eligibility and session continuity."
                )
                Button("Inspect this installation") {
                    busy = true
                    Task {
                        inventory = await cleanup.inspect()
                        busy = false
                    }
                    response = ""
                    outcome = []
                }
                if let plan = inventory {
                    ForEach(plan.report.indices, id: \.self) { Text(plan.report[$0]) }
                    if !plan.empty && plan.problems.isEmpty {
                        Text("On Mac use cleanup --all --authorize-device \(plan.challenge)")
                        Text("Enter the Mac response below.")
                        TextField("DISCARD …", text: $response).textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                        Button("Discard proof data", role: .destructive) {
                            inventory = nil
                            let answer = response
                            busy = true
                            Task {
                                do { outcome = try await cleanup.apply(plan, answer: answer) } catch {
                                    outcome = [
                                        ((error as? CleanupFailure) ?? .changed).rawValue, "Stop and inspect again.",
                                    ]
                                }
                                busy = false
                            }
                            response = ""
                        }.disabled(response != CleanupConsent.response(plan.challenge))
                        Button("Cancel") {
                            inventory = nil
                            response = ""
                            outcome = ["CANCELLED"]
                        }
                    }
                }
                ForEach(outcome.indices, id: \.self) { Text(outcome[$0]) }
                Text(
                    "Verify again after relaunching LisaProofCleanup. Other containers, signing groups and external copies require separate review."
                )
                if busy { ProgressView("Inspecting protected storage") }
            }.padding().disabled(busy)
        }
    }
}
