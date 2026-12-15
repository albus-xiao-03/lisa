// PROOF ONLY — Frozen callback contexts and synchronous, connection-local claims.
import Foundation

struct ProofObservationRecorder: Sendable {
    struct Token: Sendable {
        let origin: ProofEvidenceOrigin
        let configuration: ProofNearbyConfiguration
        let connectionID, networkRole: String
        let appliedFault: ProofFaultInjection
        let expectedPeer: String?
        fileprivate let claim = Claim()
        var readyLatchedAt: UInt64? { claim.read().0 }
        var peerFrameAt: UInt64? { claim.read().1 }
        func ready(at: UInt64) -> Bool { claim.ready(at) }
        func frame(at: UInt64) -> Bool { claim.frame(at) }
        func end(owned: Bool) -> Bool { claim.end(owned) }
    }

    fileprivate final class Claim: @unchecked Sendable {
        private let lock = NSLock()
        private var latch, hello: UInt64?
        private var ended = false
        func read() -> (UInt64?, UInt64?) { lock.withLock { (latch, hello) } }
        func ready(_ time: UInt64) -> Bool {
            lock.withLock {
                guard !ended, latch == nil else { return false }
                latch = time
                return true
            }
        }
        func frame(_ time: UInt64) -> Bool {
            lock.withLock {
                guard !ended, hello == nil, let latch, time >= latch else { return false }
                hello = time
                return true
            }
        }
        func end(_ owned: Bool) -> Bool {
            lock.withLock {
                guard !ended, owned == (latch != nil) else { return false }
                ended = true
                return true
            }
        }
    }

    static func begin(origin: ProofEvidenceOrigin, configuration: ProofNearbyConfiguration) -> Token {
        Token(
            origin: origin, configuration: configuration, connectionID: "", networkRole: "", appliedFault: .none,
            expectedPeer: nil)
    }
    static func beginConnection(origin: ProofEvidenceOrigin, id: String, dialed: Bool, expectedPeer: String?) -> Token {
        let config = origin.configuration
        return Token(
            origin: origin, configuration: config, connectionID: id, networkRole: dialed ? "initiator" : "responder",
            appliedFault: ProofConnectionFault.applied(config.fault, dialed: dialed), expectedPeer: expectedPeer)
    }
    static func deliver<Entry>(
        _ token: Token, make: (ProofEvidenceOrigin, ProofNearbyConfiguration) -> [Entry],
        sink: (String, Entry) throws -> Void
    ) rethrows {
        for entry in make(token.origin, token.configuration) { try sink(token.origin.runID, entry) }
    }

    struct ListenerEvent: Codable, Sendable {
        let generation, eventID, action, classification: String
        let order, candidates, callbacks: Int
        let connectionID, pin: String?
        let accepted: Bool?
        let at: UInt64
    }

    /// One object per listener. Both adapter closures retain the originating object, also after cancellation.
    final class Listener: @unchecked Sendable {
        let origin: ProofEvidenceOrigin
        let generation = UUID().uuidString
        private let lock = NSLock()
        private var seen: Set<String> = []
        private var order = 0, candidates = 0, callbacks = 0
        private var active: String?
        private var started = false, retired = false, invalid = false
        private var leaf: String?
        private let sink: @Sendable (ProofEvidenceOrigin, ListenerEvent) -> Void

        init(origin: ProofEvidenceOrigin, sink: @escaping @Sendable (ProofEvidenceOrigin, ListenerEvent) -> Void) {
            self.origin = origin
            self.sink = sink
            _ = emit("create")
        }

        @discardableResult
        func emit(
            _ action: String, connection: String? = nil, pin: String? = nil, accepted: Bool? = nil,
            eventID: String = UUID().uuidString, at: UInt64 = ProofMonotonicClock.nowNanoseconds()
        ) -> String {
            lock.withLock {
                guard seen.insert(eventID).inserted else { return "duplicate" }
                var classification = "unbound"
                var bound: String?
                if retired {
                    classification = "stale"
                } else {
                    switch action {
                    case "create": classification = "created"
                    case "arrival":
                        candidates += 1
                        if candidates == 1, let connection {
                            active = connection
                            bound = connection
                            classification = "admitted"
                        } else {
                            invalid = true
                            classification = "competing"
                        }
                    case "start":
                        if let active, active == connection, !started {
                            started = true
                            bound = active
                            classification = "started"
                        } else {
                            invalid = true
                        }
                    case "trust":
                        callbacks += 1
                        if accepted != false || pin?.isEmpty != false || (leaf != nil && leaf != pin) || active == nil
                            || !started
                        {
                            invalid = true
                        }
                        if invalid {
                            classification = "ambiguous"
                        } else if origin.design == "B", origin.mode == "refusal", origin.configuration.fault == .none,
                            origin.direction != origin.device, candidates == 1
                        {
                            bound = active
                            classification = "bound"
                            leaf = pin
                        }
                    case "end":
                        if let connection, active == connection {
                            bound = connection
                            active = nil
                            classification = "ended"
                        }
                    case "retire", "cancel", "replace":
                        retired = true
                        active = nil
                        classification = invalid ? "ambiguous" : "retired"
                    default: invalid = true
                    }
                }
                order += 1
                sink(
                    origin,
                    ListenerEvent(
                        generation: generation, eventID: eventID, action: action, classification: classification,
                        order: order, candidates: candidates, callbacks: callbacks, connectionID: bound, pin: pin,
                        accepted: accepted, at: at))
                return classification
            }
        }
    }
}
