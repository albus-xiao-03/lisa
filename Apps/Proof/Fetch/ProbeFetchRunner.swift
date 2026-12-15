// PROOF ONLY — One selected path, up to three redirects. DNS and
// current-path checks repeat for each target. No automatic fallback.
import Foundation
import LisaCrypto
import LisaHTTP
import Network

enum ProbeFetchRunner {
    static let maximumRedirects = 3

    static func fetch(_ initial: URL, subcase: String? = nil) async -> ProbeFetchTrace {
        guard let request = await ProbeRequestInterface.current() else {
            var trace = ProbeFetchTrace(
                interface: "none", interfaceIndex: 0, pathKind: .unsatisfied, availableInterfaces: [])
            trace.finalOutcome = "failed-closed"
            return trace
        }
        defer { request.watch.stop() }
        var trace = ProbeFetchTrace(
            interface: request.name, interfaceIndex: request.index, pathKind: request.pathKind,
            availableInterfaces: request.availableNames)
        trace.facts.index = request.index
        trace.facts.path = request.pathKind.fact
        if request.pathKind == .ipv6Only || subcase == "translated-only-name" {
            let discovery = await ProbeNAT64Discovery.discover(interfaceIndex: request.index)
            trace.nat64 = discovery
            trace.facts.discovery = discovery.scope
            trace.facts.wellKnown = discovery.prefixes.contains(.wellKnown)
        }
        var url = initial
        for position in 0...maximumRedirects {
            var hop = ProbeHop(
                origin: URLPolicy.origin(of: url), urlSHA256: Digests.sha256Hex(Data(url.absoluteString.utf8)))
            var fact = E1Proof.Hop(shape: .invalid, index: request.index)
            let response = await measure(url, request, trace, &hop, &fact)
            trace.facts.changedAt = request.watch.changedAt
            var redirect: URL?
            if let response {
                fact.response = response.status
                if HTTPRedirects.followedStatuses.contains(response.status) {
                    if let location = response.location, !location.isEmpty {
                        redirect = URL(string: location, relativeTo: url)?.absoluteURL
                    }
                    fact.outcome = redirect == nil ? .incomplete : .redirect
                } else {
                    fact.outcome = (200...299).contains(response.status) ? .fetched : .outage
                }
            }
            // Location can contain a query. Never retain it in evidence.
            hop.response = response
            hop.response?.location = nil
            hop.decision = fact.decision.rawValue
            hop.outcome = fact.outcome.rawValue
            trace.hops.append(hop)
            trace.facts.hops.append(fact)
            trace.evidenceExpired = fact.decision == .expired
            guard let redirect, trace.facts.changedAt == nil else {
                trace.finalOutcome = fact.outcome.rawValue
                return trace
            }
            if position == maximumRedirects { break }
            url = redirect
        }
        trace.finalOutcome = "redirect-limit"
        return trace
    }

    private static func measure(
        _ url: URL, _ request: ProbeRequestInterface, _ trace: ProbeFetchTrace,
        _ hop: inout ProbeHop, _ fact: inout E1Proof.Hop
    ) async -> ProbeHTTPResponse? {
        guard case .success(let checked) = ProbeDestinationPolicy.checkURL(url) else {
            hop.check1 = "invalid URL"
            fact.decision = .invalid
            return nil
        }
        guard request.watch.changedAt == nil else {
            fact.decision = .changedPath
            return nil
        }
        let prefixes = trace.nat64?.prefixes ?? []
        fact.shape = shape(checked.host, prefixes)
        var decision = ProbeDestinationPolicy.decideHost(checked.host, path: request.pathKind, prefixes: prefixes)
        if case .resolveA(let host) = decision {
            let (resolution, dns) = await ProbeAddressResolver.measuredA(host: host, interfaceIndex: request.index)
            hop.resolution = resolution
            fact.resolution = dns
            switch resolution {
            case .answers(let answers):
                hop.minimumTTL = answers.map(\.ttl).min()
                decision = ProbeDestinationPolicy.dialTargets(
                    forIPv4: answers.map(\.bytes), path: request.pathKind, prefixes: prefixes)
            case .noSuchRecord: decision = .deferToCore(ProbeDestinationPolicy.deferMessage)
            case .failed: fact.outcome = .outage
            case .timedOut: fact.outcome = .timeout
            }
        }
        fact.at = ProofMonotonicClock.nowNanoseconds()
        fact.decision = fact.authorize(in: trace.facts, at: fact.at, target: nil)
        guard request.watch.changedAt == nil else {
            fact.decision = .changedPath
            return nil
        }
        switch (fact.decision, decision) {
        case (.privateDestination, .refuse):
            fact.outcome = .refused
            return nil
        case (.deferred, .deferToCore):
            fact.outcome = .deferred
            return nil
        case (.permit, .dial): break
        default:
            if fact.outcome == .incomplete { fact.outcome = .stopped }
            return nil
        }
        guard case .dial(let targets) = decision, let target = targets.first,
            let endpoint = ProbeDialer.endpoint(target, checked.port)
        else { return nil }
        let boundary = ProbeDialer.Boundary(trace.facts, fact, request, target)
        let (connection, original) = await ProbeDialer.connect(
            to: target, port: checked.port, serverName: checked.host, interface: request.interface, boundary: boundary)
        defer {
            var record = original
            record.measurement = boundary.dial
            fact.dial = record.measurement
            fact.decision = boundary.decision
            if fact.dial != nil { hop.dials.append(record) }
            connection?.cancel()
        }
        guard let connection else {
            switch boundary.dial?.state {
            case .timeout: fact.outcome = .timeout
            case .unsatisfied, .failed: fact.outcome = .outage
            default: fact.outcome = .stopped
            }
            return nil
        }
        do {
            return try await ProbeHTTP1Exchange.get(
                on: connection, host: checked.host, port: checked.port,
                pathAndQuery: checked.pathAndQuery,
                authorization: .init(boundary: boundary, endpoint: endpoint, interface: request.interface))
        } catch ProbeHTTP1Exchange.Failure.stopped {
            fact.outcome = .stopped
        } catch {
            fact.outcome = .outage
        }
        return nil
    }

    private static func shape(_ host: String, _ prefixes: [ProbeNAT64Prefix]) -> E1Proof.Shape {
        guard let ip = IPLiteral.parse(host) else { return .name }
        let bytes = ip.bytes
        func classify(_ v4: [UInt8], _ positive: E1Proof.Shape, _ negative: E1Proof.Shape) -> E1Proof.Shape {
            if ProbeDestinationPolicy.permitsPublic(v4) { return positive }
            return NetworkAddress(bytes: v4)?.addressClass == .privateNetwork ? negative : .restricted
        }
        if !ip.isIPv6 { return classify(bytes, .publicIPv4, .privateIPv4) }
        if bytes.prefix(10).allSatisfy({ $0 == 0 }), bytes[10] == 255, bytes[11] == 255 {
            return classify(Array(bytes.suffix(4)), .mappedPublic, .mappedPrivate)
        }
        if let embedded = ProbeNAT64Prefix.wellKnown.embeddedIPv4(bytes) {
            return classify(embedded, .translatedPublic, .translatedPrivate)
        }
        if prefixes.contains(where: { $0.contains(bytes) }) { return .otherIPv6 }
        return ip.addressClass == .publicInternet ? .globalIPv6 : .otherIPv6
    }
}
