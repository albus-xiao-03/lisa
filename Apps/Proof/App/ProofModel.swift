// PROOF ONLY — Apps/Proof never ships. The proof app's state: this device's proof identity, the proof roster the
// owner builds, Design B's identity, the run context from `lisa-verify pair-session`, the nearby controller, the
// fetch probe runs and the E-2 check, with every observation appended to the run's evidence file as it happens.

import Foundation
import LisaCrypto
import LisaSyncProtocol
import LisaTrust
import Network
import Observation

@MainActor
@Observable
final class ProofModel {
    static let labelKey = "proof.label"
    static let pinKey = "proof.designB.pin"

    var keys: ProofDeviceKeys?
    var setup: ProofSetupText?
    var peerCards: [ProofDeviceCard] = []
    var inactive: Set<String> = []
    var label = UserDefaults.standard.string(forKey: ProofModel.labelKey) ?? "" {
        didSet { UserDefaults.standard.set(label, forKey: Self.labelKey) }
    }
    var designBPin: Digest256?
    var designBSteps: [String: String] = [:]
    var identity: ProofIdentityProvisioner.Provisioned?
    var context = ProofRunContext.load() {
        didSet { context.save() }
    }
    var nearbyConfiguration = ProofNearbyConfiguration()
    var nearbyRunning = false
    var nearbyEvents: [ProofNearbyController.Event] = []
    var sessionCode: String?
    var localNetworkState: ProofLocalNetworkState?
    var message = ""
    var fetchInputs: [String: String] = [:]
    var fetchSummaries: [String: String] = [:]
    var ownerObservations: [String: ProofStatus] = [:]
    var results: [ProofResultRecord] = []

    struct Recovery: Codable {
        var marker = UUID().uuidString
        var binding: ProofEvidenceOrigin?
        var passed = false
        var enrolledDeviceID: String?
        var certificate: String?
        var active: ProofEvidenceOrigin?
        var interval: ProofRoundCondition?
        var roundCounts: [String: Int] = [:]
        var closedAttempts: Set<String> = []
        var healthyCodes: [String] = []
        var reconnect: ProofReconnectExercise?
        var permission: ProofPermissionExercise?
        var permissionOrigin: ProofEvidenceOrigin?
        var blocked = false
        var cleanup: ProofTrialRecovery?
        var usedPins: Set<String> = []
        var selection: String?
        var stalled: Set<String> = []
    }

    let build = ProofBuildIdentity.launched
    var state = Recovery()
    var installationToken = ""
    var acknowledgeReplacement = false
    var integrityError = false
    var permissionID = ""
    var fetchRunning = false
    var locked: Bool { fetchRunning || state.active != nil || state.permissionOrigin != nil }
    var editingLocked: Bool { locked || integrityError }
    var busy: Bool {
        fetchRunning || nearbyRunning || state.interval?.closing == nil && state.interval != nil
            || state.reconnect != nil || state.permissionOrigin != nil || state.cleanup?.diagnostic == true
            || integrityError
    }
    var activeProbe: Bool { context.caseID.hasPrefix("OV-NEAR-PROBE-A-") }
    var activeCleanup: Bool { state.active?.mode == "cleanup-b" }
    var actor = false
    var trialListener = false
    var cleanupDiagnostic = false
    var peerFault = false
    var witnessSaved = false
    var actual = ProofRoundCondition.Actual.unknown
    var reconnectActor = ""
    var reconnectTrigger = ProofReconnectTrigger.none
    var timingSelection = "" {
        didSet {
            guard let active = state.active, state.healthyCodes.contains(timingSelection), active.mode != "probe" else {
                return
            }
            state.selection = timingSelection
            try? persist()
        }
    }
    var deniedDisplay = ""
    var recoverySummary = ""
    var roundHistory: [String] = []
    var terminalHistory: [ProofSessionReport] = []
    var permissionBrowser: NWBrowser?
    var permissionPath: NWPathMonitor?
    var wifiMonitor: NWPathMonitor?
    private var checkID = UUID()
    private var monitoring = false
    private var restartAttempts = 0
    private var stalledTask: Task<Void, Never>?
    private var draining: [ProofNearbyController] = []
    private var controller: ProofNearbyController?
    private var startedAt = (wall: ProofEvidenceMapping.wallClock(), monotonic: ProofMonotonicClock.nowNanoseconds())
    private let rosterStore = ProofRosterStore()

    init() {
        do {
            let saved = try ProofResultStore.load(Recovery.self)
            if let saved { state = saved }
            setup = try rosterStore.setup()
            peerCards = rosterStore.peerCards()
            inactive = rosterStore.inactiveDeviceIDs()
            designBPin = UserDefaults.standard.string(forKey: Self.pinKey).flatMap { try? Digest256(hex: $0) }
            if let active = state.active {
                context = ProofRunContext(
                    runID: active.runID, caseID: active.caseID, role: active.configuration.harnessRole,
                    devices: active.devices, condition: active.condition, harnessNonce: active.attempt)
                nearbyConfiguration = active.configuration
                cleanupDiagnostic = active.mode == "cleanup-b"
                actor = active.direction == active.device
                timingSelection = state.selection ?? ""
            }
            installationToken = state.binding?.installationToken ?? ""
            if let journal = state.cleanup, [.reserved, .armed, .recovering].contains(journal.stage) {
                try sweep(abort: false)
            }
            guard try !ProofIdentityProvisioner().remaining() else { throw ProofTrialRecovery.Failure.foreign }
            // Diagnostic recovery must record any proven enrollment loss before startup stops.
            let recovering = state.cleanup?.diagnostic == true && state.cleanup?.stage == .recovered
            if !recovering {
                if let pin = designBPin {
                    let verified = try ProofIdentityProvisioner.enrolled(
                        expectedPin: pin.hex, certificate: state.certificate)
                    identity = verified.0
                    state.certificate = verified.1
                } else if try SecureEnclaveTLSKey.find(.enrolled) != nil {
                    throw ProofTrialRecovery.Failure.foreign
                }
            }
            let fresh =
                state.cleanup == nil && state.enrolledDeviceID == nil && setup == nil && designBPin == nil
                && peerCards.isEmpty
            keys = try ProofDeviceKeys.loadOrCreate(allowCreation: fresh)
            if let previous = state.enrolledDeviceID, keys?.deviceID.hex != previous {
                throw ProofTrialRecovery.Failure.foreign
            }
            state.enrolledDeviceID = keys?.deviceID.hex
            if recovering, let journal = state.cleanup {
                try verifyRecovery(journal)
            }
            if let active = state.active, let open = state.interval, open.closing == nil {
                state.interval?.transitions.append("unexpected-relaunch")
                closeRound(active, as: .unknown)
                message = "Round interrupted. Finish the saved evidence or use a fresh round."
            }
            if let active = state.active { refreshRoundHistory(active) }
            if let p = state.permissionOrigin {
                permissionID = p.attempt
                if state.permission?.blocked == true {
                    monitorRetries()
                    message = "Denial retained. Check the observed interval before restoring."
                }
            }
            try persist()
        } catch {
            integrityError = true
            message = "Recovery or enrollment could not be verified. Stop and export diagnostics. \(error)"
        }
        for probeCase in ProbeCase.all {
            for subcase in probeCase.subcases { fetchInputs[probeCase.id + "/" + subcase.id] = subcase.suggestion }
        }
        refreshResults()
    }

    func persist() throws {
        do { try ProofResultStore.save(state) } catch {
            integrityError = true
            message = "Could not save recovery. Stop and preserve diagnostics."
            throw error
        }
    }

    var installationSummary: String {
        if integrityError { return "Stop — unresolved recovery or evidence error" }
        guard let binding = state.binding else { return "Awaiting token and E-2" }
        if binding.runID != context.runID || binding.installationToken != installationToken
            || binding.buildAction != build.action || binding.productFingerprint != build.fingerprint
        {
            return "Changed binding. Check the current issuance and enrollment before replacing."
        }
        return "Installation \(state.marker.prefix(8)) · \(state.passed ? "self-check recorded" : "pending")"
    }

    func origin(mode: String, round: Int = 0, direction: String = "", caseID: String? = nil, attempt: String? = nil)
        -> ProofEvidenceOrigin?
    {
        guard context.hasValidRunID, let keys, let action = build.action, !action.isEmpty,
            let fingerprint = build.fingerprint,
            let commit = build.commit, commit == ProofDeviceFacts.commit, !installationToken.isEmpty, !integrityError
        else { return nil }
        let nonce = attempt ?? context.harnessNonce
        guard !nonce.isEmpty else { return nil }
        var snapshot = nearbyConfiguration
        snapshot.harnessRole = context.role
        let value = ProofEvidenceOrigin(
            runID: context.runID, commit: commit, buildAction: action, productFingerprint: fingerprint,
            deviceID: keys.deviceID.hex, installationToken: installationToken, installationMarker: state.marker,
            platform: ProofDeviceFacts.platform, caseID: caseID ?? context.caseID, attempt: nonce,
            design: snapshot.design.rawValue, role: context.role.rawValue, devices: context.devices,
            condition: context.condition,
            mode: mode, direction: direction, executionID: UUID().uuidString, round: round, configuration: snapshot)
        if mode != "e2" && (!state.passed || state.binding?.sameInstallation(value) != true) { return nil }
        return value
    }

    private var rosterDigest: String? {
        guard let roster else { return nil }
        let entries = roster.entries.sorted { $0.deviceID.hex < $1.deviceID.hex }
        guard let cards = try? entries.map({ try $0.card.text() }) else { return nil }
        return Digests.sha256Hex(roster.head.hex + roster.epoch.hex + cards.joined(separator: "\n"))
    }

    private func verifyRecovery(_ journal: ProofTrialRecovery) throws {
        var saved = journal
        do {
            let checked = try ProofIdentityProvisioner.enrolled(
                expectedPin: journal.enrolledPin, certificate: journal.enrolledCertificate)
            identity = checked.0
            state.certificate = checked.1
            saved.enrolledIdentityPreserved = checked.1 == journal.enrolledCertificate
            saved.enrolledPinUnchanged = designBPin?.hex == journal.enrolledPin
            if saved.enrolledPinUnchanged != true || rosterDigest != journal.rosterDigest {
                saved.defect = "changed-enrollment"
            }
        } catch ProofIdentityProvisioner.Failure.step(let reason, _)
            where ["missing-enrollment", "changed-enrollment"].contains(reason)
        {
            saved.enrolledIdentityPreserved = false
            saved.defect = reason
        }
        state.cleanup = saved
        try persist()
        saveCleanup("recovery")
        recoverySummary =
            "Key found \(shown(saved.trialKeyFound)), removed \(shown(saved.trialKeyRemoved)) · certificate found \(shown(saved.trialCertificateFound)), removed \(shown(saved.trialCertificateRemoved)) · remaining \(shown(saved.trialMaterialRemaining)) · enrollment \(shown(saved.enrolledIdentityPreserved)), pin unchanged \(shown(saved.enrolledPinUnchanged))"
        guard saved.defect == nil else { throw ProofTrialRecovery.Failure.unsafe }
    }

    private func shown(_ value: Bool?) -> String { value.map { String($0) } ?? "unknown" }

    private func sweep(abort: Bool) throws {
        guard var journal = state.cleanup else { return }
        do {
            try ProofIdentityProvisioner.removeTrial(&journal, abort: abort) { change in
                self.state.cleanup = change
                try self.persist()
            }
        } catch {
            saveCleanup("recovery-incomplete")
            throw error
        }
        state.cleanup = journal
        saveCleanup("swept")
        if !journal.diagnostic { state.cleanup = nil }
        try persist()
    }

    private func saveCleanup(_ kind: String) {
        guard let source = state.active, let journal = state.cleanup else { return }
        var entry = ProofEvidenceMapping.entry(
            source, check: "cleanup-b", text: journal.stage.rawValue, details: ["kind": kind])
        entry.cleanup = journal
        record(entry, origin: source)
    }
    // MARK: Proof roster

    var ownCard: ProofDeviceCard? {
        guard let keys, !label.isEmpty else { return nil }
        return try? ProofDeviceCard(
            deviceID: keys.deviceID, label: label, operationKey: keys.operationSigner.verifier,
            agreementKey: keys.agreementKey.publicKey, tlsKeySHA256: designBPin)
    }

    var roster: ProofRoster? {
        guard let setup, let own = ownCard else { return nil }
        let cards = [own] + peerCards.filter { $0.deviceID != own.deviceID }
        return try? ProofRoster(
            setup: setup, ownDeviceID: own.deviceID,
            entries: cards.map { ProofRosterEntry(card: $0, active: !inactive.contains($0.deviceID.hex)) })
    }

    func generateSetup() {
        perform("setup") {
            let generated = ProofSetupText.generate()
            try rosterStore.saveSetup(generated)
            setup = generated
        }
    }

    func enterSetup(_ text: String) {
        perform("setup") {
            let entered = try ProofSetupText(text: text)
            try rosterStore.saveSetup(entered)
            setup = entered
        }
    }

    func addPeerCard(_ text: String) {
        perform("peer card") {
            try rosterStore.addPeerCard(try ProofDeviceCard(text: text))
            peerCards = rosterStore.peerCards()
        }
    }

    // Key-path bindings for the views (`$model[fetchInput: key]`): they need no `Binding(get:set:)` closures, so they
    // compile whether or not the SDK declares those closures @Sendable.

    /// Whether the peer with this device ID (hex) is active in the proof roster.
    subscript(activeDeviceIDHex hex: String) -> Bool {
        get { !inactive.contains(hex) }
        set {
            rosterStore.setActive(newValue, deviceIDHex: hex)
            inactive = rosterStore.inactiveDeviceIDs()
        }
    }

    /// The owner's input for a fetch-probe subcase (`<case>/<subcase>`).
    subscript(fetchInput key: String) -> String {
        get { fetchInputs[key] ?? "" }
        set { fetchInputs[key] = newValue }
    }

    /// The owner's observation for a fetch case, `not run` until one is chosen.
    subscript(ownerObservation caseID: String) -> ProofStatus {
        get { ownerObservations[caseID] ?? .notRunEnvironment }
        set { ownerObservations[caseID] = newValue }
    }

    // MARK: Disposable and enrolled credentials

    func provisionDesignB() {
        guard !editingLocked else { return }
        do {
            let provisioned: ProofIdentityProvisioner.Provisioned
            if let pin = designBPin {
                provisioned = try ProofIdentityProvisioner.enrolled(
                    expectedPin: pin.hex, certificate: state.certificate
                ).0
            } else {
                guard try SecureEnclaveTLSKey.find(.enrolled) == nil else { throw ProofTrialRecovery.Failure.foreign }
                provisioned = try ProofIdentityProvisioner.provision()
            }
            let checked = try ProofIdentityProvisioner.enrolled(
                expectedPin: provisioned.spkiSHA256.hex, certificate: state.certificate)
            designBPin = provisioned.spkiSHA256
            identity = checked.0
            state.certificate = checked.1
            designBSteps = provisioned.steps
            UserDefaults.standard.set(provisioned.spkiSHA256.hex, forKey: Self.pinKey)
            try persist()
            message = "Enrolled identity ready. Share updated cards."
        } catch ProofIdentityProvisioner.Failure.step(let step, let details) {
            designBSteps = details
            message = "Design B unavailable at \(step). Stop and preserve diagnostics."
        } catch { message = "Enrollment could not be verified. Do not replace it." }
    }

    private func newJournal(diagnostic: Bool) throws -> ProofTrialRecovery {
        guard let rosterDigest, let pin = designBPin, let certificate = state.certificate, identity != nil,
            try !ProofIdentityProvisioner().remaining()
        else { throw ProofTrialRecovery.Failure.unsafe }
        _ = try ProofIdentityProvisioner.enrolled(expectedPin: pin.hex, certificate: certificate)
        return ProofTrialRecovery(
            id: UUID().uuidString, launch: ProofReconnectExercise.launchID,
            enrolledPin: pin.hex, enrolledCertificate: certificate, rosterDigest: rosterDigest, diagnostic: diagnostic)
    }

    private func makeTrial(_ journal: ProofTrialRecovery) throws -> ProofIdentityProvisioner.Provisioned {
        var trial = journal
        try trial.prepare(
            actor: true, durableClose: state.interval?.qualifies("shared-wifi") == true, witnessSaved: witnessSaved)
        state.cleanup = trial
        try persist()
        let credential = try ProofIdentityProvisioner.provisionTrial(trial.id) { kind, value in
            if kind == .key { trial.keyComparison = value } else { trial.certificateComparison = value }
            state.cleanup = trial
            try persist()
        }
        guard state.usedPins.insert(credential.spkiSHA256.hex).inserted, credential.spkiSHA256 != designBPin else {
            state.cleanup?.defect = "reused-pin"
            try persist()
            saveCleanup("defect")
            throw ProofTrialRecovery.Failure.unsafe
        }
        try trial.arm()
        state.cleanup = trial
        try persist()
        saveCleanup("checkpoint")
        return credential
    }

    // MARK: Nearby rounds

    var nextRound: Int { (state.roundCounts[context.harnessNonce] ?? 0) + 1 }
    var nextMode: String {
        if cleanupDiagnostic { return "cleanup-b" }
        if activeProbe { return "probe" }
        if trialListener || peerFault || nearbyConfiguration.fault != .none { return "refusal" }
        return "healthy"
    }
    var endpoint: String {
        switch ProofDeviceFacts.platform {
        case "macOS": "mac"
        case "iOS": "iphone"
        default: "ipad"
        }
    }
    var nextDirection: String {
        if cleanupDiagnostic { return context.devices.components(separatedBy: ",").first ?? "" }
        guard nextMode == "refusal" else { return "" }
        return trialListener || peerFault
            ? context.devices.components(separatedBy: ",").first { $0 != endpoint } ?? "" : endpoint
    }
    var canRepeat: Bool {
        !state.closedAttempts.contains(context.harnessNonce) && !state.stalled.contains(context.harnessNonce)
            && (!activeProbe || nextRound <= 6)
    }
    var awaitingDrain: Bool { draining.contains { $0.pending > 0 } }
    private var healthy: ProofSessionReport? { terminalHistory.last(where: ProofSessionEvidence.healthy) }
    var canArm: Bool { nearbyRunning && healthy != nil && state.active?.mode == "healthy" && state.reconnect == nil }
    var canCloseBaseline: Bool { activeCleanup && nearbyRunning && healthy != nil && state.cleanup?.stage == .waiting }
    var canPrepare: Bool {
        activeCleanup && actor && !nearbyRunning && state.cleanup?.stage == .waiting
            && state.cleanup?.baselineCode != nil && state.interval?.qualifies("shared-wifi") == true && !awaitingDrain
    }

    func startNearby() {
        guard !busy, !awaitingDrain, canRepeat, !state.blocked, let roster, !roster.activePeers.isEmpty,
            let source = origin(
                mode: nextMode, round: nextRound, direction: nextDirection,
                caseID: cleanupDiagnostic ? "cleanup-b" : context.caseID), source.endpointMatches
        else {
            message =
                "Check E-2, permission, roster, roles and nonce. Wait for pending events or request a fresh attempt."
            return
        }
        if let prior = state.active, !prior.matches(source) {
            message = "Finish or abandon the saved context first."
            return
        }
        let config = source.configuration
        guard cleanupDiagnostic || (context.hasValidCaseID && context.caseID.hasPrefix("OV-NEAR-")),
            config.design != .b || identity != nil,
            activeProbe || config.design != .a || config.suitePolicy == .forwardSecretOnly,
            !trialListener || config.design == .b,
            !(trialListener || peerFault) || config.fault == .none,
            !cleanupDiagnostic
                || (source.condition == "shared-wifi" && config.design == .b && config.fault == .none && !trialListener
                    && !peerFault)
        else {
            message = "Check case, suite, fault and identity against the printed instructions."
            return
        }
        if activeProbe {
            let expected: ProofFaultInjection = context.caseID.hasSuffix("01") ? .unenrolledIdentity : .none
            let policy: DesignAPSKSuites.Policy =
                context.caseID.hasSuffix("02") && endpoint == "mac" ? .diagnosticPlainPSK : .forwardSecretOnly
            guard config.design == .a, config.fault == expected, config.suitePolicy == policy, !config.rejoin,
                !config.probeSelectionBlock,
                source.devices == "mac,iphone", source.condition == "shared-wifi"
            else {
                message = "Use the printed probe setup."
                return
            }
        }
        actor = source.direction == source.device
        if cleanupDiagnostic {
            do { state.cleanup = try newJournal(diagnostic: true) } catch {
                message = "Check the enrolled identity and previous trial material."
                return
            }
        }
        if state.active == nil { startedAt = (ProofEvidenceMapping.wallClock(), ProofMonotonicClock.nowNanoseconds()) }
        open(source)
    }

    private func open(_ source: ProofEvidenceOrigin, gap: String? = nil) {
        guard !state.blocked, let keys, let roster else {
            message = "Blocked. Restore permission and check the roster."
            return
        }
        terminalHistory = []
        sessionCode = nil
        state.active = source
        state.roundCounts[source.attempt] = source.round
        nearbyConfiguration = source.configuration
        state.interval = ProofRoundCondition(opening: actual, gap: gap)
        actual = .unknown
        do {
            try persist()
            condition(source, "open")
            guard !integrityError else { return }
            let trial: ProofIdentityProvisioner.Provisioned?
            if source.design == "B", source.configuration.fault == .unenrolledIdentity {
                trial = try makeTrial(newJournal(diagnostic: false))
            } else {
                trial = nil
            }
            let c = ProofNearbyController(keys: keys, roster: roster, identity: identity, unenrolledIdentity: trial)
            controller = c
            wire(c, source: source)
            nearbyRunning = true
            try c.start(source.configuration, origin: source, trialListener: trialListener)
            message = "Round \(source.round) running — closing observation required."
            if source.mode == "probe" { watchStall(source) }
        } catch {
            closeRound(source, as: .unknown)
            message = "Round could not start. Check recovery and retain the evidence. \(error)"
        }
    }

    private func watchStall(_ source: ProofEvidenceOrigin) {
        stalledTask?.cancel()
        stalledTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            guard let self, self.state.active == source, self.nearbyRunning else { return }
            self.state.stalled.insert(source.attempt)
            self.closeRound(source, as: .unknown)
            self.message = "Stalled for 60 seconds. Finish the incomplete probe."
        }
    }

    private func wire(_ c: ProofNearbyController, source: ProofEvidenceOrigin) {
        let write: @Sendable ([ProofEvidenceEntry]) -> Void = { [weak self] entries in
            do {
                let token = ProofObservationRecorder.begin(origin: source, configuration: source.configuration)
                try ProofObservationRecorder.deliver(
                    token, make: { _, _ in entries },
                    sink: { run, entry in try ProofResultStore(runID: run).append(entry) })
            } catch {
                Task { @MainActor [weak self] in self?.writeFailed() }
            }
        }
        c.onFragment = { report, kind in write(ProofEvidenceMapping.entries(for: report, origin: source, kind: kind)) }
        c.onIdentityRefused = { origin, event in write([ProofEvidenceMapping.listener(event, origin: origin)]) }
        c.onSuites = { role, requested, installed in
            write([
                ProofEvidenceMapping.entry(
                    source, check: "installed-suites", text: "installed \(installed.count) of \(requested.count)",
                    details: [
                        "kind": "suites", "networkRole": role,
                        "installed": installed.map(String.init).joined(separator: ","),
                        "requested": requested.map(String.init).joined(separator: ","),
                    ])
            ])
        }
        c.onReport = { [weak self] report in
            write(ProofEvidenceMapping.entries(for: report, origin: source, kind: "terminal"))
            guard let self else { return }
            draining.removeAll { $0.pending == 0 }
            guard state.active == source else { return }
            terminalHistory.append(report)
            if source.mode == "probe", nearbyRunning { watchStall(source) }
            if let code = report.sessionCode, ProofSessionEvidence.healthy(report) {
                sessionCode = code
                if source.mode == "healthy", !state.healthyCodes.contains(code) { state.healthyCodes.append(code) }
            }
            if state.cleanup?.diagnostic == false, report.trialID == state.cleanup?.id { cleanOrdinary() }
            refreshRoundHistory(source)
        }
        c.onPair = { details in
            var info = details
            info["kind"] = "dedup"
            let valid = (details["openedBy"] ?? "~") < (details["otherOpener"] ?? "")
            write([
                ProofEvidenceMapping.entry(
                    source, check: ProofCellCheck.deduplication.rawValue, text: "opposite openers",
                    status: valid ? .pass : .fail, details: info)
            ])
        }
        c.onNetworkStart = { [weak self] in self?.observeStart() }
        c.onMeasurement = { check, value in
            write([
                ProofEvidenceMapping.entry(
                    source, check: check, text: value, details: ["kind": "measurement", "value": value])
            ])
        }
        c.onLocalNetwork = { [weak self, weak c] status, _ in
            guard let self, state.active == source, nearbyRunning else { return }
            localNetworkState = status
            if status == .deniedPath || status == .deniedPolicy {
                state.blocked = true
                c?.allowed = false
                c?.stop()
                try? persist()
                message = "Local network unavailable. Stop this round and restore permission in Results."
            }
        }
        c.onChange = { [weak self, weak c] in
            guard let self, let c, state.active == source else { return }
            nearbyEvents = c.events
        }
    }

    private func cleanOrdinary() {
        guard state.cleanup?.diagnostic == false else { return }
        do { try sweep(abort: false) } catch {
            integrityError = true
            message = "Trial cleanup unresolved. Preserve diagnostics."
        }
    }

    private func pauseTransport() {
        stalledTask?.cancel()
        nearbyRunning = false
        if let c = controller {
            c.stop()
            if c.pending > 0 { draining.append(c) }
        }
        controller = nil
        cleanOrdinary()
    }

    private func condition(_ source: ProofEvidenceOrigin, _ kind: String) {
        var entry = ProofEvidenceMapping.entry(source, check: "round-condition", text: kind, details: ["kind": kind])
        entry.roundCondition = state.interval
        record(entry, origin: source)
    }
    private func closeRound(_ source: ProofEvidenceOrigin, as value: ProofRoundCondition.Actual) {
        guard state.active == source, state.interval?.closing == nil else { return }
        pauseTransport()
        state.interval?.close(value)
        condition(source, "close")
        try? persist()
        actual = .unknown
        refreshRoundHistory(source)
    }

    /// Legacy UI action. A manual retry never supplies interruption evidence.
    func reconnectNow() {
        guard nearbyRunning, !state.blocked, state.reconnect == nil, state.active?.mode == "healthy" else { return }
        controller?.allowReconnect()
    }

    func stopNearby() {
        guard let source = state.active, !activeCleanup else { return }
        closeRound(source, as: actual)
        if var exercise = state.reconnect {
            if let success = healthy, let code = success.sessionCode, let id = success.connectionID,
                let peer = success.peerDeviceID
            {
                exercise.complete(code: code, connection: id, peer: peer)
            }
            if exercise.phase != .completed { exercise.abort() }
            state.reconnect = exercise
            saveReconnect(source)
            state.reconnect = nil
            wifiMonitor?.cancel()
            try? persist()
        }
        peerFault = false
        trialListener = false
        message = "Round closed. Check local counts and compare with your peer."
    }

    private func refreshRoundHistory(_ source: ProofEvidenceOrigin) {
        guard let store = store(quiet: true) else { return }
        let entries = store.evidence().filter { $0.origin?.matches(source) == true }
        roundHistory = Set(entries.compactMap { $0.origin?.round }).sorted().map { round in
            let events = entries.filter { $0.origin?.round == round }
            let interval = events.last(where: { $0.roundCondition != nil })?.roundCondition
            let closed = interval?.qualifies(source.condition) == true
            let direction = events.first?.origin?.direction ?? ""
            var summary =
                "#\(round) \(events.first?.origin?.mode ?? "") \(direction) · \(interval?.opening.rawValue ?? "?") → \(interval?.closing?.rawValue ?? "open")"
            for role in ["initiator", "responder"] {
                let matching = events.filter { $0.details["kind"] == "terminal" && $0.session?.networkRole == role }
                let raw = Set(matching.compactMap { $0.session?.connectionID })
                let suites = events.filter { $0.check == "installed-suites" && $0.details["networkRole"] == role }
                let policy = Set(DesignAPSKSuites.offered(source.configuration.suitePolicy))
                let offered =
                    !suites.isEmpty
                    && suites.allSatisfy { row in
                        let values = Set(
                            (row.details["installed"] ?? "").split(separator: ",").compactMap { UInt16($0) })
                        return !values.isEmpty && values.isSubset(of: policy)
                    }
                if suites.contains(where: { $0.details["installed"] != $0.details["requested"] }) {
                    summary += " · skipped suite (S-3)"
                }
                let good = matching.compactMap { entry -> String? in
                    guard closed, let report = entry.session else { return nil }
                    if source.mode == "probe" {
                        guard offered else { return nil }
                        if source.caseID.hasSuffix("03") { return report.authenticated ? report.connectionID : nil }
                        return report.readyLatchedAt == nil && report.failureLayer == "tls" && report.tlsStatus != nil
                            ? report.connectionID : nil
                    }
                    return ProofSessionEvidence.healthy(report) ? report.connectionID : nil
                }
                let count = Set(good).count
                summary +=
                    "\n\(role == "initiator" ? "out":"in") \(raw.count) terminal, \(count) provisional local \(source.mode=="probe" ? "candidates":"healthy")"
                if count < raw.count {
                    summary +=
                        closed
                        ? (source.mode == "probe" && !offered ? " · suites missing" : " · terminal criteria unmet")
                        : " · condition open or contradicted"
                }
            }
            if events.contains(where: { $0.session?.readyLatchedAt != nil }) { summary += " · ready observed" }
            return summary
        }
    }

    // MARK: Separate interruption exercises

    func armReconnect() {
        guard canArm, let source = state.active, let report = healthy, let code = report.sessionCode,
            let peer = report.peerDeviceID, let id = report.connectionID,
            let exercise = ProofReconnectExercise(
                origin: source, actor: reconnectActor, trigger: reconnectTrigger,
                code: code, connection: id, peer: peer)
        else {
            message = "Choose actor and trigger after a completed healthy session."
            return
        }
        closeRound(source, as: actual)
        guard state.interval?.qualifies(source.condition) == true, !integrityError else {
            message = "Baseline unknown. Start another healthy round."
            return
        }
        state.reconnect = exercise
        if exercise.trigger == "wifi-toggle", exercise.actor == source.device {
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                MainActor.assumeIsolated {
                    guard let self, self.state.active == source else { return }
                    self.state.reconnect?.observeWiFi(path.usesInterfaceType(.wifi))
                    try? self.persist()
                }
            }
            monitor.start(queue: .main)
            wifiMonitor = monitor
        }
        saveReconnect(source)
        if !integrityError {
            message = "Saved \(exercise.trigger) · \(exercise.actor) · \(code) — compare before the action."
        }
    }
    private func saveReconnect(_ source: ProofEvidenceOrigin) {
        guard let exercise = state.reconnect else { return }
        let check: ProofCellCheck = exercise.trigger == "kill" ? .reconnectAfterKill : .reconnectAfterWiFiToggle
        var entry = ProofEvidenceMapping.entry(
            source, check: check.rawValue,
            text: exercise.phase == .completed ? "awaiting corroboration" : exercise.phase.rawValue,
            details: ["kind": "reconnect"])
        entry.reconnect = exercise
        record(entry, origin: source)
        try? persist()
    }
    func confirmInterruption() {
        guard let source = state.active else { return }
        if activeCleanup {
            if !actor {
                state.cleanup?.interruptionObserved = true
            } else if state.cleanup?.interruptionObserved != true || state.cleanup?.stage != .recovered {
                message = "No recovered checkpoint in a different process."
                return
            }
            state.cleanup?.ownerConfirmed = true
            state.cleanup?.stage = .recovered
            state.cleanup?.recoveryLaunch = ProofReconnectExercise.launchID
            saveCleanup("confirmed-gap")
            try? persist()
        } else {
            state.reconnect?.confirm(true, device: source.device)
            saveReconnect(source)
        }
    }
    func resumeExercise() {
        guard !awaitingDrain, !state.blocked, !nearbyRunning, let baseline = state.active,
            actual.rawValue == baseline.condition,
            let successor = origin(
                mode: activeCleanup ? "cleanup-b" : "reconnect",
                round: nextRound, direction: activeCleanup ? baseline.direction : state.reconnect?.actor ?? "",
                caseID: baseline.caseID),
            successor.matches(baseline), state.interval?.qualifies(baseline.condition) == true,
            successor.configuration.fault == .none
        else {
            message = "Wait for pending events and verify the original condition. Otherwise Abort."
            return
        }
        if activeCleanup {
            guard let journal = state.cleanup, journal.interruptionObserved == true, journal.ownerConfirmed == true,
                journal.stage == .recovered,
                journal.defect == nil, journal.baselineCode != nil, journal.rosterDigest == rosterDigest,
                !actor
                    || (journal.enrolledIdentityPreserved == true && journal.enrolledPinUnchanged == true
                        && journal.trialMaterialRemaining == false && journal.recoveryLaunch != journal.launch)
            else {
                message = "Unconfirmed recovery. Preserve evidence and Finish incomplete."
                return
            }
            open(successor, gap: "cleanup-b")
        } else {
            guard state.reconnect?.phase == .confirmed else {
                message = "Confirm the actual interruption first."
                return
            }
            state.reconnect?.resume()
            saveReconnect(baseline)
            open(successor, gap: state.reconnect?.trigger)
        }
    }
    func abortExercise() {
        guard let source = state.active else { return }
        if activeCleanup {
            finishCleanup(abort: true)
            return
        }
        state.reconnect?.abort()
        saveReconnect(source)
        state.reconnect = nil
        closeRound(source, as: .unknown)
        wifiMonitor?.cancel()
        try? persist()
    }
    func closeBaseline() {
        guard canCloseBaseline, let source = state.active, let code = healthy?.sessionCode else { return }
        closeRound(source, as: actual)
        guard state.interval?.qualifies(source.condition) == true, !integrityError else {
            message = "Baseline incomplete. Finish and request a fresh diagnostic."
            return
        }
        state.cleanup?.baselineCode = code
        saveCleanup("closed-baseline")
        try? persist()
        if !integrityError {
            message = "Saved · \(source.attempt) · \(code). Compare both displays. Witness stays in Wait."
        }
    }
    func prepareInterruption() {
        guard canPrepare, witnessSaved, let journal = state.cleanup else {
            message = "Verify both Saved displays first."
            return
        }
        do {
            _ = try makeTrial(journal)
            if !integrityError { message = "Trial key and certificate saved — force-quit now" }
        } catch {
            message = "Preparation interrupted. Preserve diagnostics and Abort."
        }
    }
    func finishCleanup(abort: Bool = false) {
        guard activeCleanup, let source = state.active else { return }
        if let stage = state.cleanup?.stage, [.armed, .reserved, .recovering].contains(stage) {
            guard abort else {
                message = "Force-quit at checkpoint or explicitly Abort."
                return
            }
            do { try sweep(abort: true) } catch {
                message = "Unresolved cleanup. Stop and preserve diagnostics."
                return
            }
        }
        closeRound(source, as: actual)
        guard !awaitingDrain else {
            message = "Waiting for final events. Finish again."
            return
        }
        if !abort, source.round > 1, let code = healthy?.sessionCode, code != state.cleanup?.baselineCode {
            state.cleanup?.successorCode = code
            state.cleanup?.enrolledUsableAfter = true
        }
        state.cleanup?.stage = abort ? .aborted : .closed
        saveCleanup("finish")
        state.cleanup = nil
        cleanupDiagnostic = false
        witnessSaved = false
        endContext(source)
    }
    func finishCell() {
        guard !activeCleanup, let source = state.active, !nearbyRunning, !awaitingDrain, state.reconnect == nil,
            source.caseID == context.caseID, source.attempt == context.harnessNonce, source.runID == context.runID,
            let store = store()
        else {
            message = "Stop, reconcile pending events and restore the saved context."
            return
        }
        let evidence = store.evidence()
        let selected = state.healthyCodes.contains(timingSelection) ? timingSelection : nil
        let result = ProofCellAggregator.nearbyRecord(
            origin: source, timedSessionCode: selected, evidence: evidence, startedAt: startedAt)
        let inputs = evidence.filter { item in
            guard let origin = item.origin else { return false }
            return origin.matches(source) || (origin.mode == "permission" && origin.sameInstallation(source))
        }
        finish(result, origin: source, evidence: inputs)
        if !integrityError { endContext(source) }
    }
    func abandon() {
        guard !activeCleanup, !nearbyRunning, !awaitingDrain, state.reconnect == nil, let source = state.active else {
            return
        }
        endContext(source)
        message = "Abandoned. Preserve existing evidence and use a fresh issuance."
    }
    private func endContext(_ source: ProofEvidenceOrigin) {
        state.closedAttempts.insert(source.attempt)
        state.active = nil
        state.interval = nil
        state.healthyCodes = []
        state.selection = nil
        timingSelection = ""
        try? persist()
    }

    // MARK: Permission, independent of any session or trial

    func armPermission(_ check: String) {
        guard !editingLocked, !permissionID.isEmpty, !state.closedAttempts.contains(permissionID),
            let source = origin(mode: "permission", caseID: ProofCellCheck.deviceLevelCaseKey, attempt: permissionID)
        else {
            message = "Enter a fresh issued permission attempt after E-2."
            return
        }
        state.permission = ProofPermissionExercise(check: check)
        state.permissionOrigin = source
        context.permissionPrompt = ""
        context.permissionChoice = ""
        deniedDisplay = ""
        localNetworkState = nil
        savePermission("armed")
    }

    private func savePermission(_ kind: String) {
        guard let source = state.permissionOrigin, let p = state.permission else { return }
        let check: ProofCellCheck = p.check == "prompt" ? .permissionPrompt : .permissionDenial
        var entry = ProofEvidenceMapping.entry(
            source, check: check.rawValue, text: kind,
            status: kind == "finish" ? p.status : .notRunEnvironment, details: ["kind": kind])
        entry.permission = p
        record(entry, origin: source)
        try? persist()
    }
    func checkPermission(restoring: Bool = false) {
        guard !integrityError, !nearbyRunning else { return }
        if !restoring {
            guard !state.blocked, state.permission?.start(restoring: false) == true else {
                message = "Already checked or denied. Restore access before another check."
                return
            }
        } else {
            guard state.blocked else { return }
            if state.permission?.blocked == true, state.permission?.start(restoring: true) != true { return }
        }
        stopPermission()
        let generation = checkID
        savePermission(restoring ? "restoration" : "check")
        let browser = NWBrowser(
            for: .bonjourWithTXTRecord(type: DesignBParameters.serviceType, domain: nil), using: NWParameters())
        browser.stateUpdateHandler = { [weak self] value in
            MainActor.assumeIsolated {
                if let state = ProofLocalNetworkObserver.classify(value) {
                    self?.permissionCallback(state, generation: generation, restoring: restoring)
                }
            }
        }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            MainActor.assumeIsolated {
                if let state = ProofLocalNetworkObserver.classify(path) {
                    self?.permissionCallback(state, generation: generation, restoring: restoring)
                }
            }
        }
        permissionBrowser = browser
        permissionPath = monitor
        monitor.start(queue: .main)
        if !restoring { observeStart() }
        browser.start(queue: .main)
    }
    private func stopPermission() {
        checkID = UUID()
        permissionBrowser?.cancel()
        permissionPath?.cancel()
        permissionBrowser = nil
        permissionPath = nil
    }
    private func permissionCallback(_ value: ProofLocalNetworkState, generation: UUID, restoring: Bool) {
        guard checkID == generation else { return }
        localNetworkState = value
        state.permission?.observe(value.rawValue, restoring: restoring)
        if value == .deniedPolicy || value == .deniedPath {
            state.blocked = true
            stopPermission()
            message = "Local network unavailable. No retries until restored."
            monitorRetries()
        } else if restoring && value == .ready {
            state.blocked = false
            stopPermission()
            message = "Local network ready after restoration."
        }
        savePermission("callback")
        try? persist()
    }
    private func observeStart() {
        guard state.blocked, state.permission?.check == "denial" else { return }
        restartAttempts += 1
        if !monitoring {
            state.permission?.retryInterval(attempts: 1)
            savePermission("prohibited-retry")
        }
    }
    private func monitorRetries() {
        guard !monitoring, state.permission?.check == "denial", let source = state.permissionOrigin else { return }
        monitoring = true
        restartAttempts = 0
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self else { return }
            self.monitoring = false
            guard self.state.permissionOrigin == source, self.state.blocked else { return }
            self.state.permission?.retryInterval(attempts: self.restartAttempts)
            self.savePermission("retry-interval")
        }
    }
    func recordPromptObservation() {
        guard state.permissionOrigin != nil else { return }
        if !context.permissionPrompt.isEmpty { state.permission?.prompt = context.permissionPrompt }
        if !context.permissionChoice.isEmpty { state.permission?.choice = context.permissionChoice }
        if !deniedDisplay.isEmpty { state.permission?.unavailableVisible = deniedDisplay == "yes" }
        savePermission("owner")
        context.permissionPrompt = ""
        context.permissionChoice = ""
        deniedDisplay = ""
        message = "Owner observation recorded. Missing counterparts stay open."
    }
    func finishPermission() {
        guard let source = state.permissionOrigin else { return }
        stopPermission()
        state.permission?.finished = true
        savePermission("finish")
        message = "Permission \(state.permission?.status.rawValue ?? "unavailable"). Export both files."
        state.closedAttempts.insert(source.attempt)
        state.permission = nil
        state.permissionOrigin = nil
        permissionID = ""
        try? persist()
    }
    // Each press has its own immutable execution ID. Delayed completions stay
    // in that run. A listener observation belongs to this execution only.
    var fetchExecutions: [String: ProofEvidenceOrigin] = [:]

    func beginFetch(_ probe: ProbeCase, _ item: ProbeSubcase, setup: E1Proof.Setup) {
        let key = probe.id + "/" + item.id
        guard !locked, !fetchRunning, let ticket = origin(mode: "fetch"), ticket.caseID == probe.id else {
            message = "Enter this FETCH case and its attempt in Results after E-2."
            return
        }
        let text = (fetchInputs[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let platform = item.id == "platform-facts"
        let url = URL(string: platform ? "https://" + text : text)
        let valid = !text.isEmpty && url != nil && (!platform || ProbePlatformFacts.validName(text))
        let state = setup == .confirmed && !valid ? E1Proof.Setup.invalid : setup
        fetchExecutions[key] = nil
        ownerObservations[probe.id] = nil
        saveFetch(probe.id, item.id, ticket, ["setup": state.rawValue])
        guard state == .confirmed, let url else {
            fetchSummaries[key] = "Open — setup \(state.rawValue). Check input and prerequisites."
            return
        }
        fetchRunning = true
        fetchSummaries[key] = "Running \(ticket.executionID.prefix(8))"
        Task { [self] in
            defer { fetchRunning = false }
            if platform {
                let report = await ProbePlatformFacts.run(name: text)
                saveFetch(probe.id, item.id, ticket, ["facts": report.facts.encoded], report: report)
            } else {
                let trace = await ProbeFetchRunner.fetch(url, subcase: item.id)
                saveFetch(probe.id, item.id, ticket, ["facts": trace.facts.encoded], trace: trace)
            }
            fetchExecutions[key] = ticket
            refreshFetch(probe.id, item.id, ticket)
        }
    }

    func observeFetch(_ probe: ProbeCase, _ item: ProbeSubcase, answer: E1Proof.Owner) {
        let key = probe.id + "/" + item.id
        guard !fetchRunning, let ticket = fetchExecutions[key],
            let current = origin(mode: "fetch"), current.matches(ticket)
        else {
            message = "Restore this execution's run, case and attempt before recording observations."
            return
        }
        saveFetch(probe.id, item.id, ticket, ["owner": answer.rawValue])
        refreshFetch(probe.id, item.id, ticket)
    }

    private func saveFetch(
        _ id: String, _ check: String, _ ticket: ProofEvidenceOrigin, _ details: [String: String],
        trace: ProbeFetchTrace? = nil, report: ProbePlatformFactsReport? = nil
    ) {
        var entry = ProofEvidenceEntry(
            runID: ticket.runID, caseID: id, design: nil, check: check, status: .notRunEnvironment,
            observed: "E-1 component", monotonicNanoseconds: ProofMonotonicClock.nowNanoseconds(),
            wallClock: ProofEvidenceMapping.wallClock())
        entry.details = details
        entry.fetch = trace
        entry.platform = report
        record(entry, origin: ticket)
    }

    private func refreshFetch(_ id: String, _ item: String, _ ticket: ProofEvidenceOrigin) {
        guard let store = try? ProofResultStore(runID: ticket.runID) else { return }
        let entries = store.evidence().filter { $0.origin?.executionID == ticket.executionID }
        let check = ProofFetchEvaluation.check(item, origin: ticket, evidence: entries)
        fetchSummaries[id + "/" + item] =
            "\(ticket.executionID.prefix(8)) • \(check.status.rawValue) — \(check.observed)"
    }

    func finishFetchCase(_ probe: ProbeCase) {
        guard !locked, !fetchRunning, let ticket = origin(mode: "fetch"), ticket.caseID == probe.id,
            let store = store()
        else {
            message = "Wait for completion and check the case and attempt in Results."
            return
        }
        let entries = store.evidence().filter { $0.origin?.matches(ticket) == true && $0.origin?.mode == "fetch" }
        let result = ProofFetchCaseEvaluator.record(
            for: probe, evidence: entries, origin: ticket, context: context, startedAt: startedAt)
        finish(result, origin: ticket, evidence: entries)
    }

    // Compatibility for the earlier view. It cannot supply setup evidence.
    func runFetch(_ probe: ProbeCase, _ item: ProbeSubcase) async {
        beginFetch(probe, item, setup: .unavailable)
    }
    func runE2() {

        guard !editingLocked, store() != nil,
            let source = origin(
                mode: "e2",
                caseID: E2ModuleSmokeCheck.caseID(platform: ProofDeviceFacts.platform), attempt: installationToken)
        else {
            message = "E-2 unavailable. Enter the run ID and current installation token and check This build."
            return
        }
        if let old = state.binding, old.runID == source.runID, !old.sameInstallation(source) {
            guard acknowledgeReplacement, old.installationToken != source.installationToken,
                old.buildAction == source.buildAction, old.productFingerprint == source.productFingerprint,
                old.deviceID == source.deviceID
            else {
                message =
                    "Binding conflict. Reconcile enrollment and use a newly issued installation token for the same accepted product."
                return
            }
        }
        state.binding = source
        state.passed = false
        do { try persist() } catch { return }
        acknowledgeReplacement = false

        let checks = E2ModuleSmokeCheck.run()
        let passed = checks.values.allSatisfy { $0 }
        let record = ProofCellAggregator.record(
            caseID: E2ModuleSmokeCheck.caseID(platform: ProofDeviceFacts.platform), context: context,
            configuration: ["scheme": "LisaProof"],
            providerInterface: "Apple SDK build of LisaTrust, LisaSyncProtocol, LisaCrypto (swift-crypto), LisaHTTP",
            assumptions: [
                "the build-log digest and destination are attached by the harness from the owner's Xcode build"
            ],
            requiredEvidence: ["Xcode version", "scheme", "destination", "build-log digest"],
            expected: "the portable modules build, link and run on this platform",
            observed: checks.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "; "),
            status: passed ? .pass : .fail,
            cause: passed ? "built, launched and exercised on this device" : "a module check failed at run time",
            design: nil, pairSession: nil,
            checks: checks.sorted { $0.key < $1.key }.map {
                ProofResultRecord.Check(
                    id: $0.key, status: $0.value ? .pass : .fail, observed: String($0.value), evidenceEntries: 0)
            }, startedAt: (ProofEvidenceMapping.wallClock(), ProofMonotonicClock.nowNanoseconds()))

        finish(record, origin: source, evidence: [])
        state.passed = passed && !integrityError
        try? persist()
    }

    func exportURLs() -> [URL] {
        guard context.hasValidRunID, let store = try? ProofResultStore(runID: context.runID) else { return [] }
        return [ProofResultStore.resultsFile, ProofResultStore.evidenceFile].map { store.url(of: $0) }.filter {
            FileManager.default.fileExists(atPath: $0.path)
        }
    }
    private func writeFailed() {
        integrityError = true
        message = "Evidence write failed. Stop and preserve the original files for diagnostics."
    }
    private func refreshResults() { results = store(quiet: true)?.results() ?? [] }
    private func store(quiet: Bool = false) -> ProofResultStore? {
        guard context.hasValidRunID else {
            if !quiet { message = "Enter the run ID from lisa-verify first." }
            return nil
        }
        do {
            let store = try ProofResultStore(runID: context.runID)
            try store.validate()
            return store
        } catch {
            writeFailed()
            return nil
        }
    }
    private func record(_ entry: ProofEvidenceEntry, origin: ProofEvidenceOrigin) {
        do {
            let token = ProofObservationRecorder.begin(origin: origin, configuration: origin.configuration)
            try ProofObservationRecorder.deliver(
                token,
                make: { source, _ in
                    var value = entry
                    value.origin = source
                    if value.eventID == nil { value.eventID = UUID().uuidString }
                    return [value]
                }, sink: { run, value in try ProofResultStore(runID: run).append(value) })
        } catch { writeFailed() }
    }
    private func finish(_ input: ProofResultRecord, origin: ProofEvidenceOrigin, evidence: [ProofEvidenceEntry]) {
        guard let store = store(), origin.runID == context.runID, !integrityError else { return }
        var result = input
        result.buildAction = origin.buildAction
        result.productFingerprint = origin.productFingerprint
        result.attempt = origin.attempt
        result.eventID = UUID().uuidString
        result.installationMarker = origin.installationMarker
        result.installationToken = origin.installationToken
        result.deviceID = origin.deviceID
        result.evidenceIDs = evidence.compactMap(\.eventID)
        if origin.mode == "e2" {
            result.launchedPath = build.launchedPath
            result.bundleIdentifier = build.bundleIdentifier
            result.shortVersion = build.shortVersion
            result.bundleVersion = build.bundleVersion
        }
        do {
            let token = ProofObservationRecorder.begin(origin: origin, configuration: origin.configuration)
            try ProofObservationRecorder.deliver(
                token, make: { _, _ in [result] }, sink: { _, item in try store.append(item) })
            refreshResults()
            message =
                "Recorded \(result.caseID) · \(result.status.rawValue). Import the files and check the harness report."
        } catch { writeFailed() }
    }
    private func evidence(caseID: String, check: String, status: ProofStatus, observed: String) -> ProofEvidenceEntry {
        ProofEvidenceEntry(
            runID: context.runID, caseID: caseID, design: nil, check: check, status: status, observed: observed,
            monotonicNanoseconds: ProofMonotonicClock.nowNanoseconds(), wallClock: ProofEvidenceMapping.wallClock())
    }

    private func perform(_ what: String, _ body: () throws -> Void) {
        do {
            try body()
        } catch {
            message = "\(what): \(error)"
        }
    }
}
