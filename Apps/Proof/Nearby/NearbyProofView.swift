// PROOF ONLY — Apps/Proof never ships. The nearby proof's controls (plan §10.5 N-1): design, Design A's suite
// policy, rejoin and selection probe, the injected fault, the frame size, the reconnection trigger the owner is about
// to cause, start and stop, the session code to compare on both screens, and the event log; then "Finish cell".

import SwiftUI

struct NearbyProofView: View {
    @Environment(ProofModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Configuration") {
                Picker("Design", selection: $model.nearbyConfiguration.design) {
                    ForEach(ProofDesign.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .disabled(model.state.active != nil)
                if model.nearbyConfiguration.design == .a {
                    Picker("Suites", selection: $model.nearbyConfiguration.suitePolicy) {
                        ForEach(DesignAPSKSuites.Policy.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Rejoin without discovery secret", isOn: $model.nearbyConfiguration.rejoin)
                    Toggle("Probe listener PSK selection block", isOn: $model.nearbyConfiguration.probeSelectionBlock)
                }
                Picker("Fault", selection: $model.nearbyConfiguration.fault) {
                    ForEach(ProofFaultInjection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }

                Text("Harness role · \(model.context.role.rawValue)")
                if !model.activeProbe {
                    Toggle("Peer injecting fault", isOn: $model.peerFault)
                    if model.nearbyConfiguration.design == .b {
                        Toggle("Trial listener", isOn: $model.trialListener)
                        Toggle("Cleanup diagnostic", isOn: $model.cleanupDiagnostic).disabled(model.state.active != nil)
                    }
                    Text(
                        "For a refusal, select Fault only on its actor. On the other device use Peer injecting fault, or Trial listener for B identity."
                    ).font(.caption)
                }
                Stepper(
                    "Frame payload \(model.nearbyConfiguration.framePayloadBytes / 1024) KiB",
                    value: $model.nearbyConfiguration.framePayloadBytes, in: 1024...1_040_384, step: 64 * 1024)
            }.disabled(model.busy || model.awaitingDrain)
            Section("Paired interval") {
                Text("\(model.context.devices) · \(model.context.condition) · \(model.context.harnessNonce)")
                if let active = model.state.active {
                    Text("Round \(active.round) · \(active.mode) \(active.direction) · \(active.role)")
                }
                Picker("Actual condition", selection: $model.actual) {
                    ForEach(ProofRoundCondition.Actual.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Text("Choose before starting and again before closing. If it changed, choose other or unknown.").font(
                    .caption)
                if model.nearbyRunning {
                    if !model.activeCleanup {
                        Button(model.activeProbe ? "Close round" : "Stop") { model.stopNearby() }
                    }
                } else if !model.activeCleanup && model.state.reconnect == nil {
                    Text("Next round \(model.nextRound) · \(model.nextMode) \(model.nextDirection)")
                    Button(model.activeProbe && model.nextRound > 1 ? "Repeat round" : "Start (foreground only)") {
                        model.startNearby()
                    }
                    .disabled(model.busy || !model.canRepeat || model.awaitingDrain)
                }
                if model.awaitingDrain { Text("Waiting for pending events. Re-export after any late evidence.") }
                Text("Session code: \(model.sessionCode ?? "none yet")").font(.title3.monospaced())
                Text("Local network: \(model.localNetworkState?.rawValue ?? "not observed")").font(.caption)
            }
            if model.activeCleanup {
                cleanup
            } else {
                if model.canArm || model.state.reconnect != nil { exercise }
                Section("Local observations") {
                    if !model.activeProbe {
                        Picker("Shared timing code", selection: $model.timingSelection) {
                            Text("Unselected").tag("")
                            ForEach(model.state.healthyCodes, id: \.self) { Text($0).tag($0) }
                        }
                    }
                    ForEach(model.roundHistory, id: \.self) { Text($0).font(.caption.monospaced()) }
                    if model.activeProbe {
                        Text(
                            "Compare closed rounds on both displays. Stop at three joint candidates per direction per device, six rounds, or stall. Final counts come from report."
                        )
                    }
                    Button("Finish cell: write the result record") { model.finishCell() }
                        .disabled(
                            model.nearbyRunning || model.awaitingDrain || model.state.active == nil
                                || model.state.reconnect != nil)
                    Button("Abandon context · fresh nonce required") { model.abandon() }.disabled(model.busy)
                }
            }
            Section("Connections") {
                ForEach(Array(model.terminalHistory.enumerated()), id: \.offset) { _, report in
                    Text(summary(report)).font(.caption.monospaced())
                }
            }
            Section("Events") {
                ForEach(model.nearbyEvents.reversed()) { event in
                    Text("\(event.monotonicNanoseconds / 1_000_000) ms  \(event.text)").font(.caption.monospaced())
                }
            }
        }
    }

    private func summary(_ report: ProofSessionReport) -> String {
        let frames = report.timing?.frames ?? report.echo?.framesEchoed
        let clocks = report.timing?.clockSamples.count ?? report.echo?.clockReplies
        let budget =
            report.timing?.fullBudgetFrameRoundTripNanoseconds.value != nil || report.echo?.budgetEchoed == true
        return
            "\(report.role) · \(report.appliedFault ?? "?") · \(report.peerLabel ?? "unknown peer") · \(report.sessionCode ?? "no code") · \(report.tlsVersion ?? "TLS unknown") \(report.cipherSuite ?? "")\n\(report.closedByDeduplication ? "discarded":report.refusal ?? report.ending ?? "ended") · frames \(frames.map(String.init) ?? "?") · full budget \(budget) · clocks \(clocks.map(String.init) ?? "?")"
    }
    private var exercise: some View {
        @Bindable var model = model
        return Section("Exercise") {
            if let pending = model.state.reconnect {
                Text(
                    "\(pending.trigger) · \(pending.actor) · baseline \(pending.baselineCode) · \(pending.phase.rawValue)"
                )
                Text("New process \(pending.baselineLaunch != ProofReconnectExercise.launchID ? "yes":"no")")
                if pending.phase == .armed {
                    Button("Confirm observed action") { model.confirmInterruption() }
                } else if pending.phase == .confirmed {
                    Button("Resume") { model.resumeExercise() }
                }
                Button("Abort") { model.abortExercise() }
            } else {
                Picker("Trigger", selection: $model.reconnectTrigger) {
                    ForEach(ProofReconnectTrigger.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Actor", selection: $model.reconnectActor) {
                    Text("Choose actor").tag("")
                    ForEach(model.context.devices.components(separatedBy: ","), id: \.self) { Text($0).tag($0) }
                }
                Button("Arm") { model.armReconnect() }
            }
        }
    }
    private var cleanup: some View {
        @Bindable var model = model
        return Section("Cleanup diagnostic") {
            if let saved = model.state.cleanup {
                Text(
                    "\(model.actor ? "Actor":"Witness") · \(saved.stage.rawValue) · \(saved.baselineCode ?? "pending") · enrolled pin \(saved.enrolledPin.prefix(10))"
                )
                if model.canCloseBaseline { Button("Close baseline") { model.closeBaseline() } }
                if model.canPrepare {
                    Toggle("Witness shows Saved and the matching code", isOn: $model.witnessSaved)
                    Button("Prepare interruption") { model.prepareInterruption() }.disabled(!model.witnessSaved)
                }
                if !model.actor && saved.baselineCode != nil { Text("Saved · Wait for the actor to recover.") }
                if saved.stage == .armed { Text("Trial key and certificate saved — force-quit now") }
                Text(model.recoverySummary)
                if !model.nearbyRunning && saved.baselineCode != nil && saved.stage != .armed {
                    Button("Confirm intentional force-quit and return") { model.confirmInterruption() }
                    Button("Resume") { model.resumeExercise() }
                }
                if saved.stage != .armed { Button("Finish exercise") { model.finishCleanup() } }
                Button("Abort and retain diagnostics") { model.abortExercise() }
            }
        }
    }
}
