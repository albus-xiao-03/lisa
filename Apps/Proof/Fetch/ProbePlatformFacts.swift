// PROOF ONLY — X1 FETCH-09. Observe scoped APIs and two constraints on
// one public target. No HTTP on either control. SDK search is separate.
import Darwin
import Foundation
import LisaHTTP
import Network

struct ProbePlatformFactsReport: Codable, Sendable {
    var interface = ""
    var pathKind: ProbePathKind = .unsatisfied
    var addrInfo: ProbeResolution?
    var queryRecord: ProbeNAT64Evidence?
    var requiredInterfaceOnRequestInterface: ProbeDialRecord?
    var requiredInterfaceOnLoopback: ProbeDialRecord?
    var facts = E1Proof.Facts()
}

enum ProbePlatformFacts {
    static func validName(_ name: String) -> Bool {
        guard let url = URL(string: "https://" + name), IPLiteral.parse(name) == nil,
            case .success(let checked) = ProbeDestinationPolicy.checkURL(url),
            checked.host.lowercased() == name.lowercased()
        else { return false }
        return true
    }

    static func run(name: String, port: UInt16 = 443) async -> ProbePlatformFactsReport {
        var report = ProbePlatformFactsReport()
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)
        report.facts.runtimeSymbol = dlsym(defaultHandle, "nw_nat64_copy_prefixes_async") != nil
        guard validName(name), let request = await ProbeRequestInterface.current() else { return report }
        defer { request.watch.stop() }
        report.interface = request.name
        report.pathKind = request.pathKind
        report.facts.index = request.index
        report.facts.path = request.pathKind.fact
        let (resolution, scope) = await ProbeAddressResolver.measuredA(host: name, interfaceIndex: request.index)
        report.addrInfo = resolution
        let discovery = await ProbeNAT64Discovery.discover(interfaceIndex: request.index)
        report.queryRecord = discovery
        report.facts.discovery = discovery.scope
        report.facts.wellKnown = discovery.prefixes.contains(.wellKnown)
        var hop = E1Proof.Hop(shape: .name, index: request.index, resolution: scope)
        hop.at = ProofMonotonicClock.nowNanoseconds()
        hop.decision = hop.authorize(in: report.facts, at: hop.at, target: nil)
        if hop.decision == .permit, request.watch.changedAt == nil,
            case .answers(let answers) = resolution,
            case .dial(let targets) = ProbeDestinationPolicy.dialTargets(
                forIPv4: answers.map(\.bytes), path: request.pathKind, prefixes: discovery.prefixes),
            let target = targets.first, let endpoint = ProbeDialer.endpoint(target, port)
        {
            let boundary = ProbeDialer.Boundary(report.facts, hop, request, target)
            let (connection, dial) = await ProbeDialer.connect(
                to: target, port: port, serverName: name, interface: request.interface, boundary: boundary)
            report.requiredInterfaceOnRequestInterface = dial
            if let connection {
                let checked = boundary.recheck(
                    connection,
                    check: {
                        ProbeDialer.pathCheck(connection, endpoint, request.interface)
                    }, write: nil)
                connection.cancel()
                if checked {
                    hop.outcome = .control
                    await negative(target, name, port, request, hop, &report)
                }
            }
            hop.dial = boundary.dial
            hop.decision = boundary.decision
            report.requiredInterfaceOnRequestInterface?.measurement = boundary.dial
        }
        report.facts.changedAt = request.watch.changedAt
        report.facts.hops.append(hop)
        return report
    }

    private static func negative(
        _ target: ProbeDialTarget, _ name: String, _ port: UInt16, _ request: ProbeRequestInterface,
        _ hop: E1Proof.Hop, _ report: inout ProbePlatformFactsReport
    ) async {
        guard let loopback = await ProbeRequestInterface.current(requiredType: .loopback) else { return }
        defer { loopback.watch.stop() }
        guard loopback.index != request.index, request.watch.changedAt == nil,
            hop.authorize(in: report.facts, at: ProofMonotonicClock.nowNanoseconds(), target: nil) == .permit
        else { return }
        let (_, dial) = await ProbeDialer.connect(
            to: target, port: port, serverName: name, interface: loopback.interface,
            timeoutSeconds: 3, loopbackControl: request.watch)
        report.requiredInterfaceOnLoopback = dial
        report.facts.incompatibleConstraint = loopback.watch.changedAt == nil
        report.facts.loopback = E1Proof.Connection(rawValue: dial.outcome)
    }
}
