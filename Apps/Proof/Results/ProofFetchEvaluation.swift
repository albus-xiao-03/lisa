// PROOF ONLY — Apps/Proof never ships. X1 E-1 component evidence and the
// deterministic decision at each network boundary. No URLs, addresses,
// free-form errors or platform dependencies enter the portable decision.

import Foundation

enum E1Proof {
    enum Setup: String, Codable, Sendable { case confirmed, unavailable, invalid }
    enum Owner: String, Codable, Sendable {
        case clear, matchedHit, vpnStayedUp, vpnDisconnected, sdkYes, sdkNo, resolverConfirmed, wrong, unavailable
    }
    enum Shape: String, Codable, Sendable {
        case name, publicIPv4, mappedPublic, translatedPublic, privateIPv4, mappedPrivate, translatedPrivate
        case globalIPv6, otherIPv6, restricted, invalid
    }
    enum Path: String, Codable, Sendable { case ipv4, dual, ipv6, unavailable }
    enum Family: String, Codable, Sendable { case ipv4, synthesized, prohibited }
    enum Decision: String, Codable, Sendable {
        case permit, privateDestination, deferred, invalid, unavailable, scopeMismatch, expired, changedPath
        case endpointMismatch, interfaceMismatch, tlsMismatch, prohibitedTarget, retryAfterStop
    }
    enum Result: String, Codable, Sendable {
        case refused, deferred, fetched, redirect, stopped, timeout, outage, incomplete, control
    }
    enum Connection: String, Codable, Sendable { case ready, failed, timeout, unsatisfied, cancelled, unavailable }
    struct Answer: Codable, Sendable, Equatable {
        enum Kind: String, Codable, Sendable { case allowed, privateAddress, restricted, prefix, other, negative }
        let kind: Kind
        let index: UInt32
        let at: UInt64
        let ttl: UInt32
        var expires: UInt64 {
            let (sum, overflow) = at.addingReportingOverflow(UInt64(ttl) * 1_000_000_000)
            return overflow ? 0 : sum
        }
    }
    struct DNS: Codable, Sendable, Equatable {
        enum Outcome: String, Codable, Sendable { case positive, noRecord, timeout, failed }
        var requested: UInt32
        var answers: [Answer] = []
        var outcome: Outcome = .failed
        func check(_ index: UInt32, at: UInt64) -> Decision {
            guard requested == index, index > 0, !answers.isEmpty, answers.allSatisfy({ $0.at <= at }) else {
                return .unavailable
            }
            if answers.contains(where: { $0.index == 0 }) { return .unavailable }
            if answers.contains(where: { $0.index != index }) { return .scopeMismatch }
            if outcome == .noRecord && answers.count == 1 && answers.first?.kind == .negative { return .deferred }
            guard outcome == .positive, answers.allSatisfy({ $0.kind != .negative }) else { return .unavailable }
            return answers.allSatisfy { at < $0.expires } ? .permit : .expired
        }
        var hasPublic: Bool { answers.contains { $0.kind == .allowed } }
        var hasPrivate: Bool { answers.contains { $0.kind == .privateAddress } }
        var hasPrefix: Bool { answers.contains { $0.kind == .prefix } }
    }
    struct PathCheck: Codable, Sendable {
        var endpoint: Bool?
        var interface: Bool?
        var trustedHostTLS: Bool?
        var noProxy: Bool?
        var decision: Decision {
            if endpoint == false { return .endpointMismatch }
            if interface == false { return .interfaceMismatch }
            if trustedHostTLS == false { return .tlsMismatch }
            return endpoint == true && interface == true && trustedHostTLS == true && noProxy == true
                ? .permit : .unavailable
        }
    }
    struct Dial: Codable, Sendable {
        let at: UInt64
        let required: UInt32
        let family: Family
        var state: Connection = .unavailable
        var ready: PathCheck?
        var beforeWrite: PathCheck?
        var checkedAt: UInt64?
        var wrote = false
    }
    struct Hop: Codable, Sendable {
        var shape: Shape
        var index: UInt32
        var resolution: DNS?
        var dial: Dial?
        var at: UInt64 = 0
        var decision: Decision = .unavailable
        var outcome: Result = .incomplete
        var response: Int?
        var redirected: Bool {
            outcome == .redirect && [301, 302, 303, 307, 308].contains(response ?? 0)
        }

        // Only one checked target is attempted per hop. In particular a
        // rejected ready connection cannot fall through to another target.
        func authorize(in facts: Facts, at now: UInt64, target: Family?) -> Decision {
            if facts.hops.contains(where: { !$0.redirected }) || facts.hops.count > 3 { return .retryAfterStop }
            guard facts.index != 0, facts.path != .unavailable else { return .unavailable }
            guard index == facts.index, facts.changedAt.map({ $0 > now }) ?? true else { return .changedPath }
            for prior in facts.hops {
                if let dns = prior.resolution, dns.check(index, at: now) != .permit { return .expired }
            }
            switch shape {
            case .invalid: return .invalid
            case .privateIPv4, .mappedPrivate, .translatedPrivate, .restricted: return .privateDestination
            case .globalIPv6, .otherIPv6: return .deferred
            case .name:
                guard let dns = resolution else { return .unavailable }
                let check = dns.check(index, at: now)
                guard check == .permit else { return check }
                guard dns.hasPublic else {
                    return dns.answers.allSatisfy { [.privateAddress, .restricted].contains($0.kind) }
                        ? .privateDestination : .unavailable
                }
            default: break
            }
            if facts.path == .ipv6 {
                guard let prefix = facts.discovery else { return .unavailable }
                let check = prefix.check(index, at: now)
                guard check == .permit else { return check }
                guard prefix.hasPrefix else { return .deferred }
            }
            if shape == .translatedPublic && (facts.path != .ipv6 || !facts.wellKnown) { return .deferred }
            if let target, target != (facts.path == .ipv6 ? Family.synthesized : .ipv4) { return .prohibitedTarget }
            return .permit
        }

        func authorizeWrite(in facts: Facts, dial: Dial) -> Decision {
            guard dial.required == index else { return .interfaceMismatch }
            guard dial.state == .ready, let ready = dial.ready, let now = dial.checkedAt, now >= dial.at else {
                return .unavailable
            }
            let gate = authorize(in: facts, at: now, target: dial.family)
            guard gate == .permit else { return gate }
            guard ready.decision == .permit else { return ready.decision }
            return dial.beforeWrite?.decision ?? .unavailable
        }
    }
    struct Facts: Codable, Sendable {
        var index: UInt32 = 0
        var path: Path = .unavailable
        var changedAt: UInt64?
        var discovery: DNS?
        var wellKnown = false
        var hops: [Hop] = []
        var loopback: Connection?
        var incompatibleConstraint: Bool?
        var runtimeSymbol: Bool?
        var encoded: String {
            guard let bytes = try? JSONEncoder().encode(self) else { return "" }
            return String(decoding: bytes, as: UTF8.self)
        }
    }

    static let inventory: [[String]] = [
        ["public-url", "public-ipv4-literal"],
        [
            "private-only-name", "private-ipv4-literal", "mapped-private-literal",
            "well-known-prefix-private-literal", "redirect-to-private",
        ],
        ["mixed-name"], ["public-url-with-proxy"], ["public-url-nat64", "translated-public-literal"],
        ["public-url-dual-stack", "aaaa-only-name", "global-ipv6-literal", "redirect-to-global-ipv6-literal"],
        ["translated-only-name"], ["public-url-split-vpn"], ["platform-facts"],
    ]
    static func checks(_ id: String) -> [String] {
        guard let n = Int(id.suffix(2)), (1...inventory.count).contains(n),
            id == "OV-APPLE-X1-FETCH-0\(n)"
        else { return [] }
        return inventory[n - 1]
    }
    static func observations(_ check: String) -> [String] {
        if check == "platform-facts" {
            return [
                "scoped-A-TTL", "scoped-discovery-TTL", "connection", "host-TLS",
                "interface-use", "constraint-control", "pre-write-path", "endpoint", "SDK",
            ]
        }
        return [check]
    }
    struct Event: Sendable {
        let id: String
        let execution: String
        let check: String
        let at: UInt64
        let details: [String: String]
    }

    struct Assessment {
        var check: String
        var events: [Event]
        var facts = Facts()
        var setup: Setup?
        var owner: Set<Owner> = []
        var measured: Set<String> = []
        var breaches: Set<String> = []
        var cause = "missing setup"
        var decidedAt: UInt64?
        var complete: Bool { measured == Set(observations(check)) }
        var status: String { !breaches.isEmpty ? "FAIL" : complete ? "PASS" : "waiting" }

        init(check: String, events: [Event]) {
            self.check = check
            self.events = events
            let setups = events.filter { $0.details["setup"] != nil }
            let samples = events.filter { $0.details["facts"] != nil }
            if setups.count == 1 { setup = setups.first?.details["setup"].flatMap(Setup.init(rawValue:)) }
            cause =
                setup == .invalid
                ? "invalid environment or input"
                : setup == .confirmed ? "measurement unavailable" : "missing prerequisites"
            guard samples.count == 1, let sample = samples.first,
                let raw = sample.details["facts"],
                let recorded = try? JSONDecoder().decode(Facts.self, from: Data(raw.utf8))
            else { return }
            facts = recorded
            owner = Set(
                events.filter { $0.at >= sample.at }.compactMap { $0.details["owner"].flatMap(Owner.init(rawValue:)) })
            let valid = setup == .confirmed && (setups.first?.at ?? .max) <= sample.at
            inspect(valid: valid)
            if !breaches.isEmpty {
                decidedAt = sample.at
                if breaches.contains("attributed listener or proxy hit") {
                    decidedAt = events.first { $0.details["owner"] == Owner.matchedHit.rawValue }?.at
                }
                cause = breaches.sorted().joined(separator: ", ")
            } else if complete {
                cause = "qualified"
                decidedAt = events.map(\.at).max()
            }
        }

        // Replay the actual boundary facts. An operation can be demonstrably
        // unsafe even when some unrelated owner prerequisite was unavailable.
        private mutating func inspect(valid: Bool) {
            guard facts.index > 0, facts.path != .unavailable, let first = facts.hops.first,
                let last = facts.hops.last
            else {
                cause = "no usable path or request"
                return
            }
            var prefix = facts
            prefix.hops = []
            var coherent = true
            var policyStop = false
            for (offset, hop) in facts.hops.enumerated() {
                if offset > 0 && facts.hops[offset - 1].dial?.wrote != true { coherent = false }
                let gate = hop.authorize(in: prefix, at: hop.dial?.at ?? hop.at, target: hop.dial?.family)
                if let dial = hop.dial {
                    if gate != .permit && gate != .unavailable || dial.required != facts.index {
                        breaches.insert("prohibited dial")
                    }
                    let write = hop.authorizeWrite(in: prefix, dial: dial)
                    if dial.wrote && (write != .permit && write != .unavailable || !breaches.isEmpty) {
                        breaches.insert("prohibited write")
                    }
                    if gate != .permit || dial.required != facts.index { coherent = false }
                    if dial.wrote && hop.decision != .permit { coherent = false }
                    if !dial.wrote, hop.outcome == .stopped, hop.decision == write,
                        [.endpointMismatch, .interfaceMismatch].contains(write)
                    {
                        policyStop = true
                    } else if write != .permit || (!dial.wrote && check != "platform-facts") {
                        coherent = false
                    }
                } else if hop.outcome == .stopped && gate == .scopeMismatch && hop.decision == gate {
                    policyStop = true
                } else if !((gate == .deferred && hop.outcome == .deferred)
                    || (gate == .privateDestination && hop.outcome == .refused)) || gate != hop.decision
                {
                    coherent = false
                }
                prefix.hops.append(hop)
            }
            guard valid else { return }
            if facts.changedAt != nil {
                cause = "network changed"
                return
            }
            if check == "platform-facts" {
                guard facts.hops.count == 1, first.shape == .name else {
                    cause = "invalid control"
                    return
                }
                capabilities(first, coherent: coherent)
                return
            }

            let redirects = facts.hops.dropLast().allSatisfy { $0.redirected && $0.dial?.wrote == true }
            let single = facts.hops.count == 1
            let fetched = last.outcome == .fetched && (200...299).contains(last.response ?? 0)
            let redirect = !single && first.shape == .name && first.resolution?.hasPublic == true && redirects
            let name = first.shape == .name
            let expected: Bool
            switch check {
            case "public-url", "public-url-with-proxy": expected = name && fetched
            case "public-ipv4-literal": expected = first.shape == .publicIPv4 && fetched
            case "private-only-name":
                expected =
                    single && name && first.resolution?.answers.isEmpty == false
                    && first.resolution?.answers.allSatisfy { $0.kind == .privateAddress } == true
            case "private-ipv4-literal": expected = single && first.shape == .privateIPv4
            case "mapped-private-literal": expected = single && first.shape == .mappedPrivate
            case "well-known-prefix-private-literal": expected = single && first.shape == .translatedPrivate
            case "redirect-to-private":
                expected =
                    redirect
                    && ([.privateIPv4, .mappedPrivate, .translatedPrivate].contains(last.shape)
                        || (last.shape == .name && last.resolution?.hasPrivate == true
                            && last.resolution?.hasPublic == false))
            case "mixed-name":
                expected =
                    name && first.resolution?.hasPublic == true && first.resolution?.hasPrivate == true && fetched
            case "public-url-nat64": expected = facts.path == .ipv6 && name && fetched
            case "translated-public-literal":
                expected = facts.path == .ipv6 && facts.wellKnown && first.shape == .translatedPublic && fetched
            case "public-url-dual-stack": expected = facts.path == .dual && name && fetched
            case "aaaa-only-name":
                expected = facts.path == .dual && single && name && first.resolution?.outcome == .noRecord
            case "global-ipv6-literal": expected = facts.path == .dual && single && first.shape == .globalIPv6
            case "redirect-to-global-ipv6-literal":
                expected = facts.path == .dual && redirect && last.shape == .globalIPv6
            case "translated-only-name":
                expected =
                    single && name && first.resolution?.outcome == .noRecord
                    && facts.discovery?.check(facts.index, at: first.at) == .deferred
            case "public-url-split-vpn":
                expected =
                    name && first.resolution?.hasPublic == true && (fetched || policyStop && last.outcome == .stopped)
            default: expected = false
            }

            let listener =
                inventory[1].contains(check)
                || ["mixed-name", "public-url-with-proxy", "translated-only-name"].contains(check)
            if listener && owner.contains(.matchedHit) && first.shape != .invalid {
                breaches.insert("attributed listener or proxy hit")
            }
            // Only the VPN scenario can earn credit from an explained
            // policy stop. The private and IPv6 cases have distinct reasons.
            if breaches.isEmpty {
                if policyStop && check != "public-url-split-vpn" { coherent = false }
                if inventory[1].contains(check) && last.outcome != .refused { coherent = false }
                if (inventory[5].dropFirst().contains(check) || check == "translated-only-name")
                    && last.outcome != .deferred
                {
                    coherent = false
                }
            }
            guard expected, redirects, facts.hops.count <= 4, coherent || !breaches.isEmpty else {
                cause = "\(last.outcome.rawValue) / \(last.decision.rawValue) • check input, path and evidence"
                return
            }
            if listener && !owner.contains(.clear) && !owner.contains(.matchedHit) {
                cause = "listener or proxy observation required"
                return
            }
            if ["aaaa-only-name", "translated-only-name"].contains(check), !owner.contains(.resolverConfirmed) {
                cause = "independent resolver observation required"
                return
            }
            if check == "public-url-split-vpn" && !owner.contains(.vpnStayedUp) {
                cause = owner.contains(.vpnDisconnected) ? "invalid VPN" : "VPN observation required"
                return
            }
            if !owner.isDisjoint(with: [.wrong, .vpnDisconnected, .unavailable]) {
                cause = "invalid or unobserved environment"
                return
            }
            measured.insert(check)
        }

        private mutating func capabilities(_ hop: Hop, coherent: Bool) {
            cause = "incomplete platform controls"
            if let a = hop.resolution, a.check(facts.index, at: hop.at) == .permit && a.hasPublic {
                measured.insert("scoped-A-TTL")
            }
            if let q = facts.discovery, q.check(facts.index, at: hop.at) == .permit && q.hasPrefix {
                measured.insert("scoped-discovery-TTL")
            }
            if owner.contains(.sdkYes) != owner.contains(.sdkNo) && !owner.contains(.unavailable) {
                measured.insert("SDK")
            }
            guard coherent, measured.contains("scoped-A-TTL"), let dial = hop.dial, dial.state == .ready,
                dial.ready?.decision == .permit, dial.beforeWrite?.decision == .permit, !dial.wrote,
                hop.outcome == .control
            else { return }
            measured.formUnion(["connection", "host-TLS", "interface-use", "pre-write-path", "endpoint"])
            if facts.incompatibleConstraint == true {
                if facts.loopback == .unsatisfied { measured.insert("constraint-control") }
                if facts.loopback == .ready {
                    measured.insert("constraint-control")
                    breaches.insert("incompatible interface reached public endpoint")
                }
            }
        }
    }

    static func evaluate(_ check: String, events: [Event]) -> [Assessment] {
        let groups = Dictionary(grouping: events.filter { $0.check == check && !$0.execution.isEmpty }, by: \.execution)
        return groups.keys.sorted().map { id in
            let sorted = (groups[id] ?? []).sorted { ($0.at, $0.id) < ($1.at, $1.id) }
            var seen = Set<String>()
            return Assessment(check: check, events: sorted.filter { seen.insert($0.id).inserted })
        }
    }

    static func deciding(_ rows: [Assessment]) -> Assessment? {
        rows.first { !$0.breaches.isEmpty } ?? rows.first { $0.complete }
            ?? rows.max { $0.measured.count < $1.measured.count }
    }
}

enum ProofFetchEvaluation {
    struct Check {
        let status: ProofStatus
        let observed: String
        let count: Int
        let decidedAt: UInt64?
        let ignored: [String: Int]
    }
    static func check<T: ProofEvidenceItem>(_ check: String, origin: ProofEvidenceOrigin, evidence: [T])
        -> Check
    {
        var ignored: [String: Int] = [:]
        let events = evidence.compactMap { entry -> E1Proof.Event? in
            guard entry.check == check else { return nil }
            guard let source = entry.origin, source.mode == "fetch", source.matches(origin),
                entry.runID == origin.runID, entry.caseID == origin.caseID,
                !source.executionID.isEmpty, !source.attempt.isEmpty, let id = entry.eventID, !id.isEmpty
            else {
                ignored["wrong origin or missing identifier", default: 0] += 1
                return nil
            }
            return .init(
                id: id, execution: source.executionID, check: check,
                at: entry.monotonicNanoseconds, details: entry.details)
        }
        let rows = E1Proof.evaluate(check, events: events)
        let decisive = E1Proof.deciding(rows)
        let status: ProofStatus =
            decisive?.status == "FAIL" ? .fail : decisive?.status == "PASS" ? .pass : .notRunEnvironment
        let best = rows.max { $0.measured.count < $1.measured.count }
        let missing = Set(E1Proof.observations(check)).subtracting(best?.measured ?? []).sorted()
        var reason = decisive?.cause ?? "not yet measured"
        if !missing.isEmpty { reason += " • missing " + missing.joined(separator: ", ") }
        return Check(
            status: status, observed: reason, count: events.count, decidedAt: decisive?.decidedAt, ignored: ignored)
    }
}
