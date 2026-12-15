// PROOF ONLY — Apps/Proof never ships. The run context the owner copies from `lisa-verify pair-session`, the owner's
// local-network prompt observation, the E-2 check, the written records, and the export of `results.jsonl` and
// `evidence.jsonl` for `lisa-verify import-diagnostics` (plan §10.8).

import SwiftUI

struct ResultsView: View {
    @Environment(ProofModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {

            Section {
                TextField("Run ID (run-…)", text: $model.context.runID)
                    .accessibilityIdentifier(ProofAccessibilityID.runIDField)
                TextField("Case ID (OV-…)", text: $model.context.caseID)
                Picker("Role", selection: $model.context.role) {
                    ForEach(ProofHarnessRole.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                TextField("Devices (mac,iphone …)", text: $model.context.devices)
                TextField("Condition (shared-wifi …)", text: $model.context.condition)
                TextField("Session nonce shown by the harness", text: $model.context.harnessNonce)
                    .accessibilityIdentifier(ProofAccessibilityID.harnessNonceField)
                Text(
                    "Use the nonce field for the FETCH attempt or cleanup ID too. For cleanup enter the actor first and choose sender on the actor."
                ).font(.caption)
            } header: {
                Text("From lisa-verify pair-session").accessibilityIdentifier(ProofAccessibilityID.runContextHeader)
            }.disabled(model.locked)
            Section("This build") {
                Text(
                    "Action \(prefix(model.build.action)) · commit \(prefix(model.build.commit)) · fingerprint \(prefix(model.build.fingerprint))"
                )
                .accessibilityIdentifier(ProofAccessibilityID.buildIdentityText)
                .accessibilityLabel(Text(model.build.display))
                Text(model.installationSummary)
                TextField("Installation token", text: $model.installationToken)
                Toggle("Verified replacement issuance and unchanged enrollment", isOn: $model.acknowledgeReplacement)
                Button("Run the portable-module check and write its record") { model.runE2() }
                if let result = model.results.last(where: {
                    $0.caseID == E2ModuleSmokeCheck.caseID(platform: ProofDeviceFacts.platform)
                        && $0.runID == model.context.runID
                }) {
                    Text("E-2 · \(result.status.rawValue) · \(result.cause)")
                }
            }.disabled(model.editingLocked)
            permission
            Section("Records (\(model.results.count))") {
                ForEach(Array(model.results.enumerated()), id: \.offset) { _, record in
                    Text("\(record.caseID) \(record.design ?? "") \(record.status.rawValue): \(record.cause)")
                        .font(.caption)
                }
                ForEach(model.exportURLs(), id: \.self) { url in
                    ShareLink(item: url) {
                        Label("Export \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
    }

    private func prefix(_ value: String?) -> String { String(value?.prefix(12) ?? "unavailable") }

    private var permission: some View {
        @Bindable var model = model
        return Section("Permission") {
            TextField("Permission attempt ID", text: $model.permissionID).disabled(model.locked)
            if let exercise = model.state.permission {
                Text(
                    "\(exercise.check) · \(model.state.blocked ? "unavailable":model.localNetworkState?.rawValue ?? "pending")"
                )
                Button("Check") { model.checkPermission() }.disabled(model.state.blocked || exercise.checkStarted)
                if exercise.check == "prompt" {
                    Picker("Prompt", selection: $model.context.permissionPrompt) {
                        Text("Unknown").tag("")
                        Text("Shown").tag("shown")
                        Text("Not shown · existing Settings").tag("not-shown")
                    }
                } else {
                    Picker("Unavailable displayed", selection: $model.deniedDisplay) {
                        Text("Unknown").tag("")
                        Text("Yes").tag("yes")
                        Text("No").tag("no")
                    }
                    Text(
                        "Retry interval \(exercise.tickObserved ? "observed":"pending") · retries \(exercise.retries.map(String.init) ?? "unknown")"
                    )
                }
                Picker("Choice or Settings", selection: $model.context.permissionChoice) {
                    Text("Unknown").tag("")
                    Text("Allowed").tag("allowed")
                    Text("Denied").tag("denied")
                }
                Button("Record observation") { model.recordPromptObservation() }
                Text("Saved choice \(exercise.choice ?? "unknown") · local \(exercise.status.rawValue)").font(.caption)
                Button("Finish exercise") { model.finishPermission() }
            } else {
                Button("Arm Prompt") { model.armPermission("prompt") }.disabled(model.editingLocked)
                Button("Arm Denial") { model.armPermission("denial") }.disabled(model.editingLocked)
            }
            if model.state.blocked {
                Button("Restored in Settings · confirm and check once") { model.checkPermission(restoring: true) }
            }
        }
    }
}
