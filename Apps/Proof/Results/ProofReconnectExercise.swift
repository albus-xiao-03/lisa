// PROOF ONLY — One completed exchange, a durable arm, explicit owner evidence and a second exchange.
import Foundation

struct ProofReconnectExercise: Sendable, Codable {
    static let launchID = UUID().uuidString
    enum Phase: String, Codable, Sendable { case armed, confirmed, resumed, completed, aborted }
    let actor, trigger, baselineCode, baselineConnection, peerDeviceID, baselineLaunch: String
    let baselineRound: Int
    private(set) var phase = Phase.armed
    private(set) var actionConfirmed: Bool?
    private(set) var newLaunch: String?
    private(set) var successorCode, successorConnection: String?
    private(set) var wifiTransitions: [Bool] = []

    init?(
        origin: ProofEvidenceOrigin, actor: String, trigger: ProofReconnectTrigger, code: String,
        connection: String, peer: String, launch: String = launchID
    ) {
        guard origin.mode == "healthy", origin.configuration.fault == .none, trigger != .none,
            origin.devices.components(separatedBy: ",").contains(actor),
            !peer.isEmpty, !code.isEmpty, !connection.isEmpty
        else { return nil }
        self.actor = actor
        self.trigger = trigger.rawValue
        baselineCode = code
        baselineConnection = connection
        peerDeviceID = peer
        baselineLaunch = launch
        baselineRound = origin.round
    }

    mutating func observeWiFi(_ available: Bool) {
        guard phase == .armed, trigger == "wifi-toggle", wifiTransitions.last != available else { return }
        wifiTransitions.append(available)
    }
    mutating func confirm(_ observed: Bool, device: String, launch: String = launchID) {
        guard phase == .armed else { return }
        newLaunch = launch
        actionConfirmed = observed
        let processMatches = actor == device && trigger == "kill" ? launch != baselineLaunch : launch == baselineLaunch
        phase = observed && processMatches ? .confirmed : .aborted
    }
    mutating func resume() {
        guard phase == .confirmed else { return }
        phase = .resumed
    }
    mutating func complete(code: String, connection: String, peer: String) {
        guard phase == .resumed else { return }
        guard !code.isEmpty, !connection.isEmpty, code != baselineCode, connection != baselineConnection,
            peer == peerDeviceID
        else {
            phase = .aborted
            return
        }
        successorCode = code
        successorConnection = connection
        phase = .completed
    }
    mutating func abort() { if phase != .completed { phase = .aborted } }
}
