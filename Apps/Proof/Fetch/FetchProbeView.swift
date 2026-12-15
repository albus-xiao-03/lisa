// PROOF ONLY — X1 E-1. Explicit setup and observations for one execution.
// Incomplete cases can be recorded and exported without inventing outcomes.
import SwiftUI

struct FetchProbeView: View {
    @Environment(ProofModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Text(
                "Enter the case and attempt in Results. Use controlled endpoints only. Never repeat a prohibited operation."
            )
            ForEach(ProbeCase.all) { probeCase in
                Section("\(probeCase.id): \(probeCase.title)") {
                    Text(probeCase.setup).font(.caption)
                    ForEach(probeCase.subcases) { subcase in
                        let key = probeCase.id + "/" + subcase.id
                        Text(subcase.id)
                        Text(subcase.setupRequirement).font(.caption)
                        TextField(subcase.label, text: $model[fetchInput: key]).disabled(model.locked)
                        Button("Confirm setup and Run \(subcase.id)") {
                            model.beginFetch(probeCase, subcase, setup: .confirmed)
                        }.disabled(model.locked)
                        Button("Missing prerequisite") { model.beginFetch(probeCase, subcase, setup: .unavailable) }
                            .disabled(model.locked)
                        Button("Invalid setup") { model.beginFetch(probeCase, subcase, setup: .invalid) }
                            .disabled(model.locked)
                        if let summary = model.fetchSummaries[key] { Text(summary).font(.caption.monospaced()) }
                        if model.fetchExecutions[key] != nil {
                            observations(probeCase, subcase).disabled(model.fetchRunning)
                        }
                    }
                    Button("Finish case: write the result record") { model.finishFetchCase(probeCase) }
                        .disabled(model.locked)
                    if let record = latest(probeCase.id) {
                        Text("Last Finish • " + record.observedResult).font(.caption)
                    }
                }
            }
        }
    }

    private func latest(_ id: String) -> ProofResultRecord? {
        model.results.last { record in
            record.caseID == id && record.runID == model.context.runID && record.attempt == model.context.harnessNonce
                && record.installationToken == model.installationToken
        }
    }

    @ViewBuilder
    private func observations(_ probe: ProbeCase, _ item: ProbeSubcase) -> some View {
        if let observation = probe.ownerObservation { Text(observation).font(.caption) }
        if item.requiresListener {
            Button("Listener or proxy clear") { model.observeFetch(probe, item, answer: .clear) }
            Button("Confirmed hit from this execution") { model.observeFetch(probe, item, answer: .matchedHit) }
        }
        if item.id == "translated-only-name" || item.id == "aaaa-only-name" {
            Text(
                "Confirm at the controlled resolver. For 07 require independently synthesized AAAA only and no synthesis for ipv4only.arpa."
            )
            Button("Resolver confirmed AAAA only, no A") { model.observeFetch(probe, item, answer: .resolverConfirmed) }
            Button("Wrong resolver conditions") { model.observeFetch(probe, item, answer: .wrong) }
        }
        if item.id == "platform-facts" {
            Button("SDK search — declared") { model.observeFetch(probe, item, answer: .sdkYes) }
            Button("SDK search — absent") { model.observeFetch(probe, item, answer: .sdkNo) }
        }
        if item.id == "public-url-split-vpn" {
            Button("Split tunnel active throughout") { model.observeFetch(probe, item, answer: .vpnStayedUp) }
            Button("VPN disconnected or wrong mode") { model.observeFetch(probe, item, answer: .vpnDisconnected) }
        }
        Button("Observation unavailable") { model.observeFetch(probe, item, answer: .unavailable) }
    }
}
