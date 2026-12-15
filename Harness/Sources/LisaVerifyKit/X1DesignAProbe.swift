import Foundation

typealias X1Object = [String: Any]
extension Dictionary where Key == String, Value == Any {
    func text(_ key: String) -> String { self[key] as? String ?? "" }
    func object(_ key: String) -> X1Object { self[key] as? X1Object ?? [:] }
    func number(_ key: String) -> Int { self[key] as? Int ?? -1 }
    func yes(_ key: String) -> Bool { self[key] as? Bool == true }
}

/// An observation retains the captured origin even when another round has already begun.
struct X1Observation {
    let data: X1Object
    var id: String { data.text("eventID") }
    var origin: X1Object { data.object("origin") }
    var device: String {
        X1InstallationQualification.platforms.first { $0.value == origin.text("platform") }?.key ?? ""
    }
    var config: X1Object { origin.object("configuration") }
    var details: X1Object { data.object("details") }
    var session: X1Object { data.object("session") }
    var attempt: String { origin.text("attempt") }
    var check: String { data.text("check") }
    var round: Int { origin.number("round") }
    var role: String { origin.text("role") }
    var mode: String { origin.text("mode") }
    var kind: String { details.text("kind") }
    var connection: String { details.text("connectionID") }
    var networkRole: String { details.text("networkRole") }
    var fault: String { details.text("appliedFault") }
    var timestamp: UInt64 { (data["monotonicNanoseconds"] as? NSNumber)?.uint64Value ?? 0 }
    var pin: String { details.text("trialPin") }
    var code: String { session.text("sessionCode") }
    var isTerminal: Bool {
        check == "session" && kind == "terminal" && !connection.isEmpty && session.text("connectionID") == connection
    }
    var healthy: Bool {
        guard isTerminal, session.yes("authenticated"), !session.yes("closedByDeduplication"),
            !code.isEmpty, session.text("ending") == "completed", fault == "none", config.text("fault") == "none",
            session.number("tlsVersionRaw") == ((origin.text("design") == "A") ? 771 : 772),
            session.number("cipherSuiteRaw") > 0
        else { return false }
        let timing = session.object("timing")
        let echo = session.object("echo")
        if role == "sender" {
            return timing.number("frames") == 100 && (timing["clockSamples"] as? [Any])?.count == 20
                && timing["fullBudgetFrameRoundTripNanoseconds"] != nil
        }
        return echo.number("framesEchoed") == 100 && echo.number("clockReplies") == 20 && echo.yes("budgetEchoed")
            && echo.text("endedBy") == "done"
    }
    func sameInterval(_ e: Self) -> Bool {
        round >= 0 && round == e.round && attempt == e.attempt && mode == e.mode
            && origin.text("direction") == e.origin.text("direction")
            && origin.text("condition") == e.origin.text("condition")
            && origin.text("devices") == e.origin.text("devices")
    }
    func confirmed(_ rows: [Self], joint: Bool = true) -> Bool {
        let devices = origin.text("devices").components(separatedBy: ",")
        guard devices.count == 2, devices.contains(device) else { return false }
        for d in joint ? devices : [device] {
            let interval = rows.filter { $0.device == d && sameInterval($0) && $0.check == "round-condition" }
            guard interval.contains(where: { $0.kind == "open" && !$0.data.object("roundCondition").isEmpty }),
                interval.contains(where: {
                    $0.kind == "close" && $0.data.object("roundCondition").text("closing") == origin.text("condition")
                })
            else { return false }
            let facts = interval.map { $0.data.object("roundCondition") }.filter { !$0.isEmpty }
            let expected = origin.text("condition")
            guard facts.contains(where: { $0.text("closing") == expected }),
                facts.allSatisfy({
                    $0.text("opening") == expected && ($0["closing"] == nil || $0.text("closing") == expected)
                        && ($0["transitions"] as? [String]) == []
                })
            else { return false }
        }
        return true
    }
}

/// This diagnostic can trigger a real-cell check. It cannot decide any part of a real cell.
enum X1DesignAProbe {
    static let forward: Set<Int> = [0xCCAC, 0xD001, 0xD002, 0xC037, 0xC038, 0xC035, 0xC036]
    static let plain: Set<Int> = [0xA8, 0xA9, 0xCCAB, 0x8C, 0x8D]
    static func evaluate(_ controls: [String: (String, [X1Observation], Set<String>)]) -> X1Object {
        var details = [X1Object]()
        var trigger = false
        var waiting = false
        var complete = true
        var baseline = [String: Set<Int>]()
        for n in 1...3 {
            let id = "OV-NEAR-PROBE-A-0\(n)"
            guard let (nonce, rows, finishes) = controls[id] else {
                waiting = true
                continue
            }
            for device in ["mac", "iphone"] {
                if !finishes.contains(device) { waiting = true }
                let diagnostic = n == 2 && device == "mac"
                let policy = diagnostic ? "diagnostic-plain-psk" : "forward-secret-only"
                let fault = n == 1 ? "unenrolled-identity" : "none"
                let local = rows.filter { $0.device == device && $0.mode == "probe" }
                for role in ["initiator", "responder"] {
                    var counted = Set<String>()
                    var candidates = Set<String>()
                    var statuses = Set<Int>()
                    var exclusions = [String: Int]()
                    var latches = [X1Object]()
                    let grouped = Dictionary(
                        grouping: local.filter {
                            $0.networkRole == role && !$0.connection.isEmpty && $0.check == "session"
                        }, by: \.connection)
                    for key in grouped.keys.sorted() {
                        guard let group = grouped[key], let e = group.first else { continue }
                        let expected = role == "initiator" ? fault : "none"
                        let suiteEvents = local.filter {
                            $0.check == "installed-suites" && $0.networkRole == role && e.sameInterval($0)
                        }
                        let offered = diagnostic ? plain : forward
                        guard (1...6).contains(e.round),
                            group.allSatisfy({
                                $0.config.text("fault") == fault && $0.config.text("suitePolicy") == policy
                                    && $0.fault == expected && $0.sameInterval(e)
                            }),
                            !suiteEvents.isEmpty,
                            suiteEvents.allSatisfy({ event in
                                let installed = event.details.text("installed").split(separator: ",").compactMap {
                                    Int($0)
                                }
                                return !installed.isEmpty && Set(installed).isSubset(of: offered)
                            }), e.confirmed(rows, joint: false)
                        else {
                            exclusions["configuration, suites or local condition", default: 0] += 1
                            continue
                        }
                        let ready = group.contains { $0.session["readyLatchedAt"] != nil }
                        let joint = e.confirmed(rows)
                        if ready && joint && n == 1 {
                            trigger = true
                            latches.append([
                                "connectionID": key, "peerFrame": group.contains { $0.session["peerFrameAt"] != nil },
                            ])
                        }
                        let ends = group.filter(\.isTerminal)
                        guard ends.count == 1, let end = ends.first else {
                            exclusions["missing or disputed terminal", default: 0] += 1
                            continue
                        }
                        let s = end.session
                        if n == 3 {
                            if !s.yes("authenticated") || !ready || !forward.contains(s.number("cipherSuiteRaw")) {
                                complete = false
                                exclusions["unhealthy", default: 0] += 1
                                continue
                            }
                        } else if ready || s.text("failureLayer") != "tls" || !(s["tlsStatus"] is Int) {
                            exclusions["no pre-ready TLS failure", default: 0] += 1
                            continue
                        }
                        candidates.insert(key)
                        guard joint else {
                            exclusions["peer condition", default: 0] += 1
                            continue
                        }
                        counted.insert(key)
                        if let status = s["tlsStatus"] as? Int { statuses.insert(status) }
                    }
                    let endpoint = device + role
                    if n == 1 { baseline[endpoint] = statuses }
                    if n == 2 && !(baseline[endpoint] ?? []).isDisjoint(with: statuses) { complete = false }
                    if counted.count < 3 { complete = false }
                    let raw = grouped.values.filter { $0.contains(where: \.isTerminal) }.count
                    details.append([
                        "case": id, "nonce": nonce, "device": device, "direction": role, "raw": raw,
                        "provisional": candidates.count, "paired": counted.count, "connections": counted.sorted(),
                        "statuses": statuses.sorted(), "latches": latches, "excluded": exclusions,
                    ])
                }
            }
        }
        let outcome =
            trigger
            ? "tls-completed-unenrolled"
            : waiting ? "waiting" : complete ? "diagnostic-pattern-observed" : "inconclusive"
        return ["outcome": outcome, "scope": "mac-iphone shared-wifi", "counts": details, "diagnosticOnly": true]
    }
}
