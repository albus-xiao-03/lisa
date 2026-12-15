// PROOF ONLY — Apps/Proof never ships. Runs one design's nearby proof on this device (plan §8.7, §10.5 N-1): a
// listener under a random Bonjour name, a browser, outgoing and incoming connections with peer-to-peer Wi-Fi, the
// session pipeline on each, deduplication by device ID, per-endpoint backoff, Design A's 15-minute window rotation
// and rejoin trials (at most 9 services × 9 candidates), local-network states, and reconnection after the owner's
// kill or Wi-Fi toggle. Everything runs in the foreground (plan §8.7 Background). Network objects run on the main
// queue, so their handlers are main-actor isolated.

import Foundation
import LisaCrypto
import LisaSyncProtocol
import LisaTrust
import Network

@MainActor
final class ProofNearbyController {
    struct Event: Identifiable, Sendable {
        let id = UUID()
        let monotonicNanoseconds: UInt64
        let text: String
    }

    struct ReconnectObservation: Sendable {
        let trigger: ProofReconnectTrigger
        let peerDeviceID: String
        let downNanoseconds: UInt64
        let authenticatedNanoseconds: UInt64
    }

    enum Failure: Error, Equatable {
        case noDesignBIdentity
    }

    private(set) var events: [Event] = []
    private(set) var lastSessionCode: String?
    var onReport: ((ProofSessionReport) -> Void)?
    var onLocalNetwork: ((ProofLocalNetworkState, String) -> Void)?
    var onDeduplication: ((String) -> Void)?
    var onReconnect: ((ReconnectObservation) -> Void)?
    var onChange: (() -> Void)?

    private let keys: ProofDeviceKeys
    private let roster: ProofRoster
    private let identity: ProofIdentityProvisioner.Provisioned?
    /// Design B's throwaway identity, which no roster lists; presented only under the unenrolled-identity fault.
    private let unenrolledIdentity: ProofIdentityProvisioner.Provisioned?

    typealias Token = ProofObservationRecorder.Token
    typealias Generation = ProofObservationRecorder.Listener
    typealias Lifecycle = ProofObservationRecorder.ListenerEvent
    var onIdentityRefused: (@Sendable (ProofEvidenceOrigin, Lifecycle) -> Void)?
    var onFragment: (@Sendable (ProofSessionReport, String) -> Void)?
    var onSuites: (@Sendable (String, [UInt16], [UInt16]) -> Void)?
    var onPair: (([String: String]) -> Void)?
    var onNetworkStart: (() -> Void)?
    var onMeasurement: ((String, String) -> Void)?
    var onWiFi: ((Bool) -> Void)?
    var allowed = true
    private(set) var running = false
    private var generation: Generation?
    private var origin: ProofEvidenceOrigin?
    private var oneDial = false
    private var dialedTrial = false
    private var trialListener = false
    private var codes: [UUID: String] = [:]
    private var channels: [UUID: NWConnectionFrameChannel] = [:]
    private var cancellation: [UUID: () -> Void] = [:]
    private var rotated: Set<UUID> = []
    private var rotationCandidates: Set<UUID> = []
    private var incoming: Set<UUID> = []
    var pending: Int { channels.count }
    private var canStart: Bool { allowed && running }

    private var configuration = ProofNearbyConfiguration()
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var pathMonitor: NWPathMonitor?
    private var ownServiceName = ""
    private var ticker: Task<Void, Never>?
    private var listenerWindow: UInt64 = 0
    private var deduplicator = ProofConnectionDeduplicator()
    private var backoff = ProofEndpointBackoff()
    private var dialing: Set<String> = []
    private var completedServices: Set<String> = []
    private var servicePeer: [String: String] = [:]
    private var rejoinCandidates: [String: [ProofRosterEntry]] = [:]

    init(
        keys: ProofDeviceKeys, roster: ProofRoster, identity: ProofIdentityProvisioner.Provisioned?,
        unenrolledIdentity: ProofIdentityProvisioner.Provisioned? = nil
    ) {
        self.keys = keys
        self.roster = roster
        self.identity = identity
        self.unenrolledIdentity = unenrolledIdentity
    }

    func start(
        _ configuration: ProofNearbyConfiguration, origin: ProofEvidenceOrigin? = nil, trialListener: Bool = false
    ) throws {
        guard !running, allowed, origin != nil else { throw ProofChannelError.closedByPeer }
        running = true
        self.origin = origin
        self.trialListener = trialListener
        oneDial = configuration.design == .b && configuration.fault == .unenrolledIdentity
        self.configuration = configuration
        ownServiceName = ProofServiceName.random()
        if !oneDial { try startListener() }
        if !trialListener { startBrowser() }
        startPathMonitor()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                self?.tick()
            }
        }
        log("started design \(configuration.design.rawValue) as \(ownServiceName)")
    }

    func stop() {
        running = false
        generation?.emit("retire")
        ticker?.cancel()
        listener?.cancel()
        browser?.cancel()
        pathMonitor?.cancel()
        for cancel in Array(cancellation.values) { cancel() }
        dialing.removeAll()
        listener = nil
        browser = nil
        pathMonitor = nil
    }

    /// The owner's "reconnect now": forget completed sessions so the browser's peers are dialed again.
    func allowReconnect() {
        completedServices.removeAll()
        tick()
    }

    // MARK: Listener

    private var currentWindow: UInt64 {
        NearbyPairKeys.window(atUnixSeconds: Int64(Date().timeIntervalSince1970))
    }

    private var dialRoster: ProofRoster {
        guard configuration.rejoin,
            let stale = try? ProofRoster(
                setup: roster.setup.withoutDiscoverySecret(), ownDeviceID: roster.ownDeviceID, entries: roster.entries)
        else { return roster }
        return stale
    }

    private func startListener() throws {
        let parameters: NWParameters
        var service: NWListener.Service
        switch configuration.design {
        case .a:
            listenerWindow = currentWindow
            let entries = try DesignAPSKTable.listenerEntries(keys: keys, roster: dialRoster, window: listenerWindow)
            // Written @Sendable and assigned in an `if`: as a branch of `? :` the closure isn't inferred @Sendable from
            // the declared type, and with `[weak self]` Swift 6.4 then fails to produce a diagnostic (X1, attempt 1).
            let probe: (@Sendable (Int?) -> Void)?
            if configuration.probeSelectionBlock {
                probe = { @Sendable [weak self] (hintBytes: Int?) -> Void in
                    let hint = hintBytes.map { String($0) } ?? "none"
                    Task { @MainActor [weak self] in
                        self?.log("PSK selection block called on the listener; hint bytes: \(hint)")
                    }
                }
            } else {
                probe = nil
            }
            parameters = DesignAParameters.make(
                entries: entries, policy: configuration.suitePolicy,
                suiteObservation: { [onSuites] requested, installed in onSuites?("responder", requested, installed) },
                selectionProbe: probe)
            service = NWListener.Service(name: ownServiceName, type: DesignADiscovery.serviceType)
            if let secret = dialRoster.setup.discoverySecret {
                let tag = NearbyPairKeys.discoveryTag(secret: secret, window: listenerWindow, device: keys.deviceID)
                service = NWListener.Service(
                    name: ownServiceName, type: DesignADiscovery.serviceType, domain: nil,
                    txtRecord: DesignADiscovery.txtRecord(tag: tag))
            }
            log("listener: \(entries.count) PSK entries for window \(listenerWindow)")
        case .b:
            guard let identity else { throw Failure.noDesignBIdentity }
            if trialListener, let origin, let onIdentityRefused {
                generation = Generation(origin: origin, sink: onIdentityRefused)
            }
            parameters = DesignBParameters.make(
                identity: identity.identity, roster: roster,
                verification: { [generation] pin, accepted, at in
                    generation?.emit("trust", pin: pin, accepted: accepted, at: at)
                })
            service = NWListener.Service(name: ownServiceName, type: DesignBParameters.serviceType)
        }
        let listener = try NWListener(using: parameters)
        listener.service = service
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            MainActor.assumeIsolated {
                if let self, self.listener === listener, self.canStart { self.listenerChanged(state) }
            }
        }
        listener.newConnectionHandler = { [weak self, weak listener, generation] connection in
            let id = UUID()
            if let generation, generation.emit("arrival", connection: id.uuidString) != "admitted" {
                connection.cancel()
                return
            }
            MainActor.assumeIsolated {
                guard let self, self.listener === listener, self.canStart else {
                    connection.cancel()
                    return
                }
                self.start(connection, role: .responder, serviceName: nil, pskKind: nil, sessionKeys: self.keys, id: id)
            }
        }
        onNetworkStart?()
        listener.start(queue: .main)
        self.listener = listener
    }

    private func listenerChanged(_ state: NWListener.State) {
        log("listener: \(state)")
        if case .ready = state, !rotationCandidates.isEmpty {
            rotated.formUnion(rotationCandidates.intersection(incoming))
            rotationCandidates.removeAll()
            for id in rotated { onMeasurement?("listener-replaced", id.uuidString) }
        }
        if let classified = ProofLocalNetworkObserver.classify(state) {
            onLocalNetwork?(classified, "listener \(state)")
        }
    }

    /// Design A rotates the tag and the PSK entries every window by replacing the listener; established
    /// connections are separate objects and stay up (an assumption X1 observes; docs/DECISIONS.md D-54).
    private func rotateListenerIfNeeded() {
        guard configuration.design == .a, currentWindow != listenerWindow else { return }
        rotationCandidates = incoming
        listener?.cancel()
        ownServiceName = ProofServiceName.random()
        do {
            try startListener()
        } catch {
            log("listener rotation failed: \(error)")
        }
    }

    private func accept(_ connection: NWConnection) {
        start(connection, role: .responder, serviceName: nil, pskKind: nil, sessionKeys: keys)
    }

    // MARK: Browser

    private func startBrowser() {
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        let type = configuration.design == .a ? DesignADiscovery.serviceType : DesignBParameters.serviceType
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: type, domain: nil), using: parameters)
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                guard self?.canStart == true else { return }
                self?.log("browser: \(state)")
                if let classified = ProofLocalNetworkObserver.classify(state) {
                    self?.onLocalNetwork?(classified, "browser \(state)")
                }
            }
        }
        browser.browseResultsChangedHandler = { [weak self] _, changes in
            MainActor.assumeIsolated { self?.browseChanged(changes) }
        }
        onNetworkStart?()
        browser.start(queue: .main)
        self.browser = browser
    }

    private func browseChanged(_ changes: Set<NWBrowser.Result.Change>) {
        guard canStart else { return }
        for change in changes {
            if case .removed(let result) = change, let name = Self.serviceName(result) {
                completedServices.remove(name)
                rejoinCandidates[name] = nil
                log("service lost: \(name)")
            }
        }
        tick()
    }

    private func tick() {
        guard canStart, !trialListener, !dialedTrial else { return }
        if oneDial {
            let candidates = browser?.browseResults.filter { Self.serviceName($0) != nil } ?? []
            guard candidates.count == 1, let result = candidates.first, let name = Self.serviceName(result) else {
                onMeasurement?("no-single-candidate", String(candidates.count))
                return
            }
            dialedTrial = true
            onMeasurement?("trial-candidates", "1")
            dial(result, serviceName: name)
            return
        }
        rotateListenerIfNeeded()
        guard let results = browser?.browseResults else { return }
        for result in results {
            guard let name = Self.serviceName(result), name != ownServiceName, !dialing.contains(name),
                !completedServices.contains(name), backoff.mayAttempt(name)
            else { continue }
            dial(result, serviceName: name)
        }
    }

    private func dial(_ result: NWBrowser.Result, serviceName: String) {
        let sessionKeys: ProofDeviceKeys =
            switch configuration.fault {
            case .unenrolledIdentity: ProofDeviceKeys.unenrolled()
            case .unenrolledOperationKey: keys.withUnenrolledOperationKey()
            default: keys
            }
        switch configuration.design {
        case .a:
            let window = currentWindow
            let peer: ProofRosterEntry?
            if configuration.rejoin {
                var queue = rejoinCandidates[serviceName] ?? dialRoster.activePeers
                peer = queue.isEmpty ? nil : queue.removeFirst()
                rejoinCandidates[serviceName] = queue
            } else {
                peer = DesignADiscovery.peer(for: result, roster: dialRoster, window: window)
            }
            guard let peer else { return }
            do {
                let entry = try DesignAPSKTable.initiatorEntry(
                    keys: sessionKeys, peer: peer, roster: dialRoster, window: window, rejoin: configuration.rejoin)
                let parameters = DesignAParameters.make(
                    entries: [entry], policy: configuration.suitePolicy,
                    suiteObservation: { [onSuites] requested, installed in onSuites?("initiator", requested, installed)
                    })
                servicePeer[serviceName] = peer.deviceID.hex
                start(
                    NWConnection(to: result.endpoint, using: parameters), role: .initiator, serviceName: serviceName,
                    pskKind: entry.kind, sessionKeys: sessionKeys, expected: peer.deviceID.hex,
                    pskIdentity: entry.identity)
            } catch {
                log("design A dial to \(serviceName) failed before connecting: \(error)")
            }
        case .b:
            let presented = configuration.fault == .unenrolledIdentity ? unenrolledIdentity : identity
            guard let presented else {
                log(
                    "design B dial to \(serviceName) skipped: no \(configuration.fault == .unenrolledIdentity ? "unenrolled" : "enrolled") identity"
                )
                return
            }
            let parameters = DesignBParameters.make(
                identity: presented.identity, roster: roster,
                observe: { [weak self] hex in
                    Task { @MainActor [weak self] in
                        self?.log("verify block: \(hex.map { "pinned peer \($0)" } ?? "no roster pin; refused")")
                    }
                })
            start(
                NWConnection(to: result.endpoint, using: parameters), role: .initiator, serviceName: serviceName,
                pskKind: nil, sessionKeys: sessionKeys)
        }
    }

    // MARK: Connections and sessions

    private func start(
        _ connection: NWConnection, role: NearbyRole, serviceName: String?, pskKind: DesignAPSKEntry.Kind?,
        sessionKeys: ProofDeviceKeys, id: UUID = UUID(), expected: String? = nil, pskIdentity: [UInt8]? = nil
    ) {
        guard canStart, let origin else {
            connection.cancel()
            return
        }
        let token = ProofObservationRecorder.beginConnection(
            origin: origin, id: id.uuidString, dialed: role == .initiator, expectedPeer: expected)
        let channel = NWConnectionFrameChannel(connection: connection)
        channels[id] = channel
        if let serviceName { dialing.insert(serviceName) }
        var draft = ProofSessionReport(
            design: origin.design, role: role.rawValue, harnessRole: origin.role,
            fault: configuration.fault.rawValue, startedAtNanoseconds: ProofMonotonicClock.nowNanoseconds())
        draft.networkRole = token.networkRole
        draft.appliedFault = token.appliedFault.rawValue
        draft.connectionID = id.uuidString
        draft.pskIdentityKind = pskKind?.rawValue
        if configuration.design == .a { draft.suitePolicy = configuration.suitePolicy.rawValue }
        if token.appliedFault == .unenrolledIdentity {
            if configuration.design == .a, let pskIdentity {
                draft.presentedIdentityDigest = LowercaseHexText.encode(Array(Digests.sha256(Data(pskIdentity))))
            } else {
                draft.trialPin = unenrolledIdentity?.spkiSHA256.hex
                draft.trialID = unenrolledIdentity?.steps["trialID"]
            }
        }
        let initial = draft
        if role == .responder {
            incoming.insert(id)
            generation?.emit("start", connection: id.uuidString)
        }
        cancellation[id] = { [weak self] in
            self?.terminate(id, serviceName, initial, token, channel, error: nil)
        }
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            MainActor.assumeIsolated {
                guard let self, let connection, self.channels[id] != nil else { return }
                switch state {
                case .ready:
                    if role == .responder { self.generation?.emit("end", connection: id.uuidString) }
                    self.runSession(
                        id, connection, role: role, serviceName: serviceName, sessionKeys: sessionKeys,
                        token: token, initial: initial, channel: channel)
                case .waiting(let error):
                    self.log("connection \(role.rawValue) waiting: \(error)")
                    if let denied = ProofLocalNetworkObserver.classify(connection.currentPath) {
                        self.onLocalNetwork?(denied, "connection path")
                    }
                case .failed(let error): self.terminate(id, serviceName, initial, token, channel, error: error)
                case .cancelled: self.terminate(id, serviceName, initial, token, channel, error: nil)
                default: break
                }
            }
        }
        onNetworkStart?()
        connection.start(queue: .main)
    }

    private func terminate(
        _ id: UUID, _ service: String?, _ initial: ProofSessionReport, _ token: Token,
        _ channel: NWConnectionFrameChannel, error: NWError?
    ) {
        if token.end(owned: false) {
            if incoming.contains(id) { generation?.emit("end", connection: id.uuidString) }
            var report = initial
            let code: Int32?
            if case .tls(let status)? = error { code = status } else { code = nil }
            let ending = ProofSessionEnding(tlsStatus: code)
            report.failureLayer = ending.failureLayer
            report.tlsStatus = ending.tlsStatus
            report.refusal = error == nil ? "cancelled" : ending.failureLayer
            report.endedAtNanoseconds = ProofMonotonicClock.nowNanoseconds()
            finished(id, report, serviceName: service)
        }
        channel.close()
    }

    private func runSession(
        _ id: UUID, _ connection: NWConnection, role: NearbyRole, serviceName: String?,
        sessionKeys: ProofDeviceKeys, token: Token, initial: ProofSessionReport, channel: NWConnectionFrameChannel
    ) {
        let realSecret = roster.setup.discoverySecret
        let runner = ProofSessionRunner(
            configuration: configuration, roster: roster, keys: sessionKeys,
            handoverSecret: configuration.rejoin ? nil : realSecret, expectedSecret: realSecret)
        let fragment = onFragment
        let roster = self.roster
        let opener = sessionKeys.deviceID
        let stamp: @Sendable (ProofSessionReport) -> ProofSessionReport = { report in
            var value = report
            value.readyLatchedAt = token.readyLatchedAt
            value.peerFrameAt = token.peerFrameAt
            return value
        }
        ProofReadyPath.enter(
            token, channel: channel,
            record: { _, kind in
                fragment?(stamp(initial), kind)
            },
            extract: { () throws -> (ProofSessionReport, ProofTLSSessionFacts, Identifier128?) in
                var report = stamp(initial)
                report.interfaces = connection.currentPath?.availableInterfaces.map(\.name) ?? []
                if let facts = ProofTLSSessionFacts.negotiated(from: connection) {
                    report.tlsVersionRaw = facts.version
                    report.cipherSuiteRaw = facts.suite
                    if token.origin.design == "A" {
                        report.forwardSecret = DesignAPSKSuites.isForwardSecret(facts.suite)
                    }
                }
                var peer: Identifier128?
                if token.origin.design == "B", let cert = ProofPeerKeyPin.leaf(of: connection),
                    let pin = ProofPeerKeyPin.spkiSHA256(of: cert)
                {
                    peer = roster.activePeer(forTLSKey: pin)?.deviceID
                    report.unrosteredLeaf = !roster.entries.contains { $0.card.tlsKeySHA256 == pin }
                }
                fragment?(report, "negotiated")
                return (report, try ProofTLSSessionFacts.read(from: connection), peer)
            },
            run: { facts, observe in
                await runner.run(
                    report: facts.0, channel: channel, role: role, tls: facts.1, leafPeer: facts.2,
                    fault: token.appliedFault, observe: observe,
                    admit: { outcome in
                        await self.admit(
                            id, peer: outcome.peer.deviceID,
                            openedBy: role == .initiator ? opener : outcome.peer.deviceID, code: outcome.sessionCode)
                    }, stillLive: { await self.isLive(id) })
            },
            failure: { error in
                var report = initial
                report.refusal = String(describing: error)
                report.endedAtNanoseconds = ProofMonotonicClock.nowNanoseconds()
                return report
            },
            finish: { report in
                Task { @MainActor in self.finished(id, stamp(report), serviceName: serviceName) }
            })
    }

    private func admit(_ id: UUID, peer: Identifier128, openedBy: Identifier128, code: String) -> Bool {
        guard canStart else { return false }
        codes[id] = code
        let session = ProofConnectionDeduplicator.Session(id: id, peer: peer, openedBy: openedBy)
        guard let loser = deduplicator.admit(session) else { return true }
        let survivor = deduplicator.live[peer]
        let text =
            "deduplication: peer \(peer.hex) kept the session opened by \(survivor?.openedBy.hex ?? "?"), "
            + "closed the one opened by \(loser.openedBy.hex)"
        log(text)
        onDeduplication?(text)
        if let survivor, let keep = codes[survivor.id], let drop = codes[loser.id], survivor.openedBy != loser.openedBy
        {
            onPair?([
                "peerDeviceID": peer.hex, "survivor": keep, "loser": drop, "openedBy": survivor.openedBy.hex,
                "otherOpener": loser.openedBy.hex, "connectionID": survivor.id.uuidString,
                "closedConnectionID": loser.id.uuidString,
            ])
        }
        if loser.id != id { channels[loser.id]?.close() }
        return loser.id != id
    }

    private func isLive(_ id: UUID) -> Bool {
        deduplicator.live.values.contains { $0.id == id }
    }

    private func finished(_ id: UUID, _ report: ProofSessionReport, serviceName: String?) {
        channels[id] = nil
        cancellation[id] = nil
        codes[id] = nil
        incoming.remove(id)
        if rotated.remove(id) != nil, report.authenticated,
            report.ending == ProofSessionEnding.Exchange.completed.rawValue
        {
            onMeasurement?("continued-after-replacement", id.uuidString)
        }
        if let session = deduplicator.live.values.first(where: { $0.id == id }) { deduplicator.remove(session) }
        if let serviceName {
            dialing.remove(serviceName)
            if report.authenticated {
                completedServices.insert(serviceName)
                backoff.recordSuccess(serviceName)
            } else if configuration.rejoin, !(rejoinCandidates[serviceName] ?? []).isEmpty {
                // Try the next candidate pair key on the same service.
            } else {
                backoff.recordFailure(serviceName)
            }
        }

        if let code = report.sessionCode, !report.closedByDeduplication { lastSessionCode = code }
        log("\(report.role) · \(report.appliedFault ?? "?") · \(report.refusal ?? report.ending ?? "ended")")
        onReport?(report)
        onChange?()
    }

    // MARK: Path

    private func startPathMonitor() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            MainActor.assumeIsolated { self?.pathChanged(path) }
        }
        monitor.start(queue: .main)
        pathMonitor = monitor
    }

    private func pathChanged(_ path: NWPath) {
        guard canStart else { return }
        log("path: \(path.status) via \(path.availableInterfaces.map(\.name).joined(separator: ","))")
        onWiFi?(path.usesInterfaceType(.wifi))
        if let denied = ProofLocalNetworkObserver.classify(path) { onLocalNetwork?(denied, "path") }
    }

    // MARK: Helpers

    private static func serviceName(_ result: NWBrowser.Result) -> String? {
        if case .service(let name, _, _, _) = result.endpoint { return name }
        return nil
    }

    private func log(_ text: String) {
        events.append(Event(monotonicNanoseconds: ProofMonotonicClock.nowNanoseconds(), text: text))
        if events.count > 500 { events.removeFirst(events.count - 500) }
        onChange?()
    }
}
