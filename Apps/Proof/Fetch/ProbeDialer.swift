// PROOF ONLY — X1 E-1. Connect by checked IP, require the selected
// interface, use system trust for the URL host, and revalidate on send.
import Foundation
import Network
import Security

struct ProbeDialRecord: Codable, Sendable {
    let target: String
    let requiredInterface: String
    let outcome: String
    let remoteEndpointMatched: Bool?
    let interfaceMatched: Bool?
    let pathInterfaces: [String]
    let tlsVersion: String?
    let elapsedNanoseconds: UInt64
    var measurement: E1Proof.Dial?
}

enum ProbeDialer {
    // All phase transitions and the check immediately enclosing write use
    // the same immutable request prefix. There is no second reader or dial.
    final class Boundary: @unchecked Sendable {
        let facts: E1Proof.Facts
        let hop: E1Proof.Hop
        let watch: ProbeRequestInterface.Watch
        let family: E1Proof.Family
        private let lock = NSLock()
        private var measurement: E1Proof.Dial?
        private var reason: E1Proof.Decision = .unavailable
        var dial: E1Proof.Dial? { lock.withLock { measurement } }
        var decision: E1Proof.Decision { lock.withLock { reason } }
        init(_ facts: E1Proof.Facts, _ hop: E1Proof.Hop, _ request: ProbeRequestInterface, _ target: ProbeDialTarget) {
            self.facts = facts
            self.hop = hop
            watch = request.watch
            if target.address.count == 4 && ProbeDestinationPolicy.permitsPublic(target.address) {
                family = .ipv4
            } else if target.address.count == 16 && target.embeddedIPv4 != nil {
                family = .synthesized
            } else {
                family = .prohibited
            }
        }
        func start(_ connection: NWConnection, index: UInt32, on queue: DispatchQueue) -> Bool {
            watch.perform(on: connection) {
                lock.withLock {
                    let now = ProofMonotonicClock.nowNanoseconds()
                    reason = hop.authorize(in: facts, at: now, target: family)
                    guard measurement == nil, index == hop.index, reason == .permit else { return false }
                    measurement = .init(at: now, required: index, family: family)
                    connection.start(queue: queue)
                    return true
                }
            }
        }
        func connected(_ state: E1Proof.Connection, check: E1Proof.PathCheck?) {
            lock.withLock {
                guard measurement != nil else { return }
                measurement?.state = state
                measurement?.ready = check
                reason = check?.decision ?? .unavailable
                if let measurement, measurement.state == .ready {
                    self.measurement?.checkedAt = ProofMonotonicClock.nowNanoseconds()
                }
            }
        }
        func recheck(_ connection: NWConnection, check: () -> E1Proof.PathCheck, write: (() -> Void)?) -> Bool {
            watch.perform(on: connection) {
                lock.withLock {
                    guard var dial = measurement, !dial.wrote else { return false }
                    dial.beforeWrite = check()
                    dial.checkedAt = ProofMonotonicClock.nowNanoseconds()
                    reason = hop.authorizeWrite(in: facts, dial: dial)
                    measurement = dial
                    guard reason == .permit else { return false }
                    if let write {
                        measurement?.wrote = true
                        write()
                    }
                    return true
                }
            }
        }
    }

    static func connect(
        to target: ProbeDialTarget, port: UInt16, serverName: String, interface: NWInterface,
        timeoutSeconds: Double = 10, boundary: Boundary? = nil,
        loopbackControl: ProbeRequestInterface.Watch? = nil
    ) async -> (NWConnection?, ProbeDialRecord) {
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        sec_protocol_options_set_tls_server_name(tls.securityProtocolOptions, serverName)
        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        parameters.requiredInterface = interface
        parameters.preferNoProxies = true
        let start = ProofMonotonicClock.nowNanoseconds()
        func record(_ state: E1Proof.Connection, _ connection: NWConnection? = nil, _ check: E1Proof.PathCheck? = nil)
            -> ProbeDialRecord
        {
            ProbeDialRecord(
                target: target.text, requiredInterface: interface.name, outcome: state.rawValue,
                remoteEndpointMatched: check?.endpoint, interfaceMatched: check?.interface,
                pathInterfaces: connection?.currentPath?.availableInterfaces.map(\.name) ?? [],
                tlsVersion: connection.flatMap(version),
                elapsedNanoseconds: ProofMonotonicClock.nowNanoseconds() - start,
                measurement: boundary?.dial)
        }
        guard let endpoint = endpoint(target, port) else { return (nil, record(.unavailable)) }
        let connection = NWConnection(to: endpoint, using: parameters)
        let outcome: E1Proof.Connection = await withCheckedContinuation { continuation in
            let once = ProbeOnce()
            let queue = DispatchQueue(label: "org.example.lisa.proof.dial")
            connection.stateUpdateHandler = { [weak connection] state in
                let result: E1Proof.Connection
                switch state {
                case .ready: result = .ready
                case .failed, .waiting:
                    result = connection?.currentPath?.status == .unsatisfied ? .unsatisfied : .failed
                case .cancelled: result = .cancelled
                default: return
                }
                if once.claim() { continuation.resume(returning: result) }
            }
            queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                if once.claim() { continuation.resume(returning: .timeout) }
            }
            let started: Bool
            if let boundary {
                started = boundary.start(connection, index: UInt32(interface.index), on: queue)
            } else if let loopbackControl, interface.type == .loopback {
                started = loopbackControl.perform(on: connection) {
                    connection.start(queue: queue)
                    return true
                }
            } else {
                started = false
            }
            if !started && once.claim() { continuation.resume(returning: .unavailable) }
        }
        let check = outcome == .ready ? pathCheck(connection, endpoint, interface) : nil
        boundary?.connected(outcome, check: check)
        let measurement = record(outcome, connection, check)
        guard let boundary, check?.decision == .permit else {
            connection.cancel()
            return (nil, measurement)
        }
        connection.pathUpdateHandler = { [weak connection] _ in
            guard let connection else { return }
            if pathCheck(connection, endpoint, interface).decision != .permit { boundary.watch.invalidate() }
        }
        return (connection, measurement)
    }

    static func endpoint(_ target: ProbeDialTarget, _ port: UInt16) -> NWEndpoint? {
        let host: NWEndpoint.Host? =
            target.address.count == 4
            ? IPv4Address(Data(target.address)).map { .ipv4($0) } : IPv6Address(Data(target.address)).map { .ipv6($0) }
        guard let host, let nwPort = NWEndpoint.Port(rawValue: port) else { return nil }
        return .hostPort(host: host, port: nwPort)
    }

    static func pathCheck(_ connection: NWConnection, _ endpoint: NWEndpoint, _ interface: NWInterface)
        -> E1Proof.PathCheck
    {
        let path = connection.currentPath
        var use: Bool?
        if let path, path.status == .satisfied {
            let candidates = path.availableInterfaces.filter { $0.type == interface.type }
            if !path.usesInterfaceType(interface.type) {
                use = false
            } else if candidates.count == 1 {
                use = candidates[0].index == interface.index
            }
        }
        return .init(
            endpoint: path?.remoteEndpoint.map { sameEndpoint($0, endpoint) }, interface: use,
            trustedHostTLS: version(connection).map { $0 == "TLS 1.2" || $0 == "TLS 1.3" }, noProxy: true)
    }

    private static func version(_ connection: NWConnection) -> String? {
        guard let metadata = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata
        else { return nil }
        return ProofCipherSuiteNames.version(
            sec_protocol_metadata_get_negotiated_tls_protocol_version(metadata.securityProtocolMetadata).rawValue)
    }

    static func sameEndpoint(_ reported: NWEndpoint?, _ chosen: NWEndpoint) -> Bool {
        guard case .hostPort(let reportedHost, let reportedPort)? = reported,
            case .hostPort(let chosenHost, let chosenPort) = chosen, reportedPort == chosenPort
        else { return false }
        switch (reportedHost, chosenHost) {
        case (.ipv4(let a), .ipv4(let b)): return a.rawValue == b.rawValue
        case (.ipv6(let a), .ipv6(let b)): return a.rawValue == b.rawValue
        default: return false
        }
    }
}
