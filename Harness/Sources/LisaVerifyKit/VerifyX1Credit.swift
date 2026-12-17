// X1 evaluation reads immutable component facts. A device's aggregate result never grants a paired PASS.
import Foundation

public struct VerifyX1Credit {
    let run: VerifyRun
    let journal: [X1Event]
    let results: [VerifyResultRecord]
    let sessions: [VerifyPairSession]
    let qualifications: [String: X1InstallationQualification]
    let observations: [X1Observation]
    let catalogue: [VerifyCase]
    let attempts: [X1Event]
    let blocked: Bool
    let devices = ["mac", "iphone", "ipad"]
    let checks = [
        "peer-identification", "unenrolled-identity-refused", "unenrolled-operation-key-refused",
        "oversize-header-refused", "exporter-bound-hello", "wrong-binding-refused", "reconnect-after-kill",
        "reconnect-after-wifi-toggle", "deduplication", "100-frames-timed", "tls-version-and-suite-recorded",
        "local-network-prompt-recorded", "local-network-denial-recorded",
    ]
    let identity = "unenrolled-identity-refused"
    let oversize = "oversize-header-refused"
    let forward = "forward-secret-ecdhe-psk-suite"

    public init(run: VerifyRun, store: VerifyRunStore, cases: [VerifyCase]) throws {
        self.run = run
        catalogue = cases.filter { $0.session == "X1" }
        let events = try store.events(run)
        journal = events
        let issued = events.filter { $0.kind == "attempt" }
        attempts = issued
        let pairs = try VerifyRunStore.lines(
            VerifyPairSession.self, store.directory(of: run.id).appendingPathComponent("pair-sessions.jsonl"))
        sessions = pairs
        let invalid = issued.enumerated().contains {
            $0.element["sequence"] != String($0.offset + 1) || $0.element["run"] != run.id.text
        }
        blocked =
            invalid || Set(issued.map { $0["token"] }).count != issued.count
            || Set(pairs.map(\.nonce)).count != pairs.count || events.contains { $0.kind == "conflict" }
        var q = [String: X1InstallationQualification]()
        for d in devices { q[d] = try X1InstallationQualification(run, store: store, device: d, events: events) }
        qualifications = q
        results = try store.results(of: run.id)
        let data = try store.importedData(run.id, source: "evidence")
        observations = try data.keys.sorted().map { key in
            guard let bytes = data[key], let row = try JSONSerialization.jsonObject(with: bytes) as? X1Object else {
                throw VerifyError.store("unreadable evidence")
            }
            return X1Observation(data: row)
        }
    }
    func qualified(_ e: X1Observation, _ token: String?, current: Bool) -> Bool {
        let o = e.origin
        guard let token, let q = qualifications[e.device], let product = q.build,
            o.text("runID") == run.id.text, o.text("commit") == run.commit,
            token == o.text("installationToken"), q.qualified[token] == o.text("installationMarker"),
            q.qualifiedIDs[token] == o.text("deviceID"), o.text("buildAction") == product["buildAction"],
            o.text("productFingerprint") == product["fingerprint"]
        else { return false }
        return !current || (!blocked && q.verdict == "PASS" && token == q.current)
    }
    func matches(_ r: VerifyResultRecord, _ device: String, _ token: String?) -> Bool {
        guard let q = qualifications[device], let token, let product = q.build else { return false }
        return r.runID == run.id.text && r.commit == run.commit
            && r.platform == X1InstallationQualification.platforms[device]
            && r.installationToken == token && q.qualified[token] != nil && q.qualified[token] == r.installationMarker
            && q.qualifiedIDs[token] == r.deviceID && product["buildAction"] == r.buildAction
            && product["fingerprint"] == r.productFingerprint
    }
    func current(_ a: X1Event) -> Bool {
        guard let q = qualifications[a.device], q.verdict == "PASS", a["installation"] == q.current, !blocked else {
            return false
        }
        if a["peer"].isEmpty { return true }
        guard let other = qualifications[a["peer"]] else { return false }
        return other.verdict == "PASS" && other.current == a["peer.installation"]
    }
    func entries(_ a: X1Event) -> [X1Observation] {
        observations.filter { e in
            guard e.attempt == a["token"] else { return false }
            if e.device == a.device { return qualified(e, a["installation"], current: false) }
            return !a["peer"].isEmpty && e.device == a["peer"] && qualified(e, a["peer.installation"], current: false)
        }
    }
    func permission(_ d: String, _ check: String) -> X1Object {
        var history = [X1Object]()
        let issued = attempts.filter { $0.device == d && $0["scope"] == "permission." + check }
        for a in issued {
            var status = "waiting"
            let rows = entries(a).filter {
                $0.mode == "permission" && $0.data.text("caseID") == "device-local-network"
                    && $0.data.object("permission").text("check") == check
            }
            var facts = X1Object()
            for e in rows.sorted(by: { $0.timestamp < $1.timestamp }) {
                let p = e.data.object("permission")
                guard p.yes("checkStarted"), ["allowed", "denied"].contains(p.text("choice")) else { continue }
                facts = p.filter {
                    [
                        "unavailableVisible", "restored", "readyAfterRestore", "retries", "tickObserved",
                        "checkStarted", "finished",
                    ].contains($0.key) && $0.value is NSNumber
                }
                facts["choice"] = p.text("choice")
                let finished = e.kind == "finish" && p.yes("finished")
                if check == "prompt" {
                    guard ["shown", "not-shown"].contains(p.text("prompt")),
                        p["denial"] == nil || p.text("choice") == "denied"
                    else { continue }
                    facts["prompt"] = p.text("prompt")
                    if finished { status = "PASS" }
                } else {
                    guard p.text("choice") == "denied",
                        ["denied-dns-policy-65570", "denied-path-localNetworkDenied"].contains(p.text("denial")),
                        let shown = p["unavailableVisible"] as? Bool
                    else { continue }
                    facts["denial"] = p.text("denial")
                    if !shown || p.number("retries") > 0 {
                        status = "FAIL"
                        break
                    }
                    if finished && p.yes("restored") && p.yes("readyAfterRestore") && p.yes("tickObserved")
                        && p.number("retries") == 0
                    {
                        status = "PASS"
                    }
                }
            }
            history.append([
                "attempt": a["token"], "status": status, "facts": facts, "current": a == issued.last && current(a),
            ])
        }
        let active = history.last ?? [:]
        return ["status": active.yes("current") ? active.text("status") : "waiting", "history": history]
    }

    func fetchCases(_ open: inout [String]) -> X1Object {
        var cases = X1Object()
        for n in 1...9 {
            let id = "OV-APPLE-X1-FETCH-0\(n)"
            var platforms = X1Object()
            var states = [String]()
            for d in devices {
                let issued = attempts.filter { $0["scope"] == id && $0.device == d }
                let active = issued.last.flatMap { current($0) ? $0["token"] : nil }
                let events = issued.flatMap { entries($0) }.map(\.data)
                let finishes = results.filter { r in
                    r.caseID == id && issued.contains { $0["token"] == r.attempt && matches(r, d, $0["installation"]) }
                }
                let platform = Self.fetch(id, device: d, attempt: active, events: events, results: finishes)
                if !["PASS", "FAIL"].contains(platform.text("latestStatus")) {
                    open.append("\(id) \(d) current decision waiting")
                }
                if !platform.yes("measurementComplete") {
                    for missing in platform["missingObservations"] as? [String] ?? ["measurement"] {
                        open.append("\(id) \(d) missing \(missing)")
                    }
                }
                platforms[X1InstallationQualification.platforms[d] ?? d] = platform
                states.append(platform.text("effectiveStatus"))
            }
            let status = states.contains("FAIL") ? "FAIL" : states.allSatisfy { $0 == "PASS" } ? "PASS" : "waiting"
            cases[id] = [
                "platforms": platforms, "status": status,
                "cause": status == "FAIL"
                    ? "outstanding platform violation"
                    : status == "PASS" ? "all platforms" : "measurement or Finish outstanding",
            ]
        }
        return ["cases": cases, "releaseHistory": "reconcile separately against prior project findings"]
    }

    struct Pair {
        let issuance: VerifyPairSession
        let rows: [X1Observation]
        let finishes: [VerifyResultRecord]
        let current: Bool
        var endpoints: [String] { issuance.devices.components(separatedBy: ",") }
        var supported: [X1Observation] {
            let ids = Set(finishes.flatMap { $0.evidenceIDs ?? [] })
            return rows.filter { ids.contains($0.id) }
        }
    }

    func pair(_ issue: VerifyPairSession, _ item: VerifyCase) -> Pair? {
        guard let p = item.pairing, issue.devices == p.devices, issue.condition == p.condition, issue.runID == run.id,
            let design = issue.design, ["A", "B"].contains(design), !item.diagnosticProbe || design == "A",
            let bindings = issue.installations
        else { return nil }
        var rows = [X1Observation]()
        var finishes = [VerifyResultRecord]()
        var active = !blocked
        for (d, role) in issue.roles {
            let token = bindings[d]
            if qualifications[d]?.verdict != "PASS" || qualifications[d]?.current != token { active = false }
            let id = item.id.text + "@" + role.rawValue
            let valid = observations.filter { e in
                let o = e.origin
                let c = e.config
                guard e.attempt == issue.nonce, e.device == d, e.data.text("caseID") == id,
                    o.text("caseID") == item.id.text,
                    e.role == role.rawValue, c.text("harnessRole") == e.role, design == o.text("design"),
                    design == e.data.text("design"), design == c.text("design"),
                    o.text("devices") == issue.devices, o.text("condition") == issue.condition,
                    qualified(e, token, current: false)
                else { return false }
                if item.diagnosticProbe { return e.mode == "probe" }
                return ["healthy", "refusal", "reconnect"].contains(e.mode)
                    && (design == "B" || c.text("suitePolicy") == "forward-secret-only")
            }
            rows += valid
            let ids = Set(valid.map(\.id)).union(
                observations.filter {
                    $0.mode == "permission" && $0.device == d && qualified($0, token, current: false)
                }.map(\.id))
            finishes += results.filter { r in
                guard r.caseID == id, r.design == design, r.attempt == issue.nonce, matches(r, d, token),
                    let ps = r.pairSession, ps.role == role.rawValue, ps.baseCaseID == item.id.text,
                    ps.harnessNonce == issue.nonce,
                    ps.devices == issue.devices, ps.condition == issue.condition,
                    r.configuration.fields["harnessRole"] == role.rawValue,
                    let refs = r.evidenceIDs, !refs.isEmpty, Set(refs).isSubset(of: ids)
                else { return false }
                return true
            }
        }
        return Pair(issuance: issue, rows: rows, finishes: finishes, current: active)
    }

    func jointSessions(_ rows: [X1Observation]) -> [String: [X1Observation]] {
        var shared = [String: [X1Observation]]()
        for (code, pair) in Dictionary(grouping: rows.filter(\.healthy), by: \.code) {
            guard pair.count == 2, let a = pair.first, let b = pair.last, a.device != b.device, a.role != b.role,
                a.sameInterval(b), a.confirmed(rows), a.origin.text("deviceID") != b.origin.text("deviceID"),
                a.session.text("peerDeviceID") == b.origin.text("deviceID"),
                b.session.text("peerDeviceID") == a.origin.text("deviceID")
            else { continue }
            shared[code] = pair
        }
        return shared
    }

    func reconnected(_ rows: [X1Observation], shared: [String: [X1Observation]], trigger: String) -> [X1Object] {
        let completed = rows.filter {
            $0.mode == "reconnect" && $0.data.object("reconnect").text("trigger") == trigger
                && $0.data.object("reconnect").text("phase") == "completed"
        }
        var outcomes = [X1Object]()
        for (code, group) in Dictionary(grouping: completed, by: { $0.data.object("reconnect").text("baselineCode") })
            .sorted(by: { $0.key < $1.key })
        {
            guard let before = shared[code], before.allSatisfy({ $0.mode == "healthy" }), let e = group.first else {
                continue
            }
            let actor = e.data.object("reconnect").text("actor")
            let new = e.data.object("reconnect").text("successorCode")
            guard let after = shared[new], new != code, group.contains(where: { $0.device == actor }) else { continue }
            let ok = before.allSatisfy { b in
                guard let a = after.first(where: { $0.device == b.device }), a.mode == "reconnect",
                    b.connection != a.connection,
                    a.round > b.round, a.origin.text("direction") == actor,
                    rows.contains(where: {
                        $0.device == a.device && $0.sameInterval(a)
                            && $0.data.object("roundCondition").text("gap") == trigger
                    })
                else { return false }
                let chain = rows.filter {
                    $0.device == b.device && $0.data.object("reconnect").text("baselineCode") == code
                }.sorted { $0.timestamp < $1.timestamp }
                var phases = [String]()
                for link in chain {
                    let x = link.data.object("reconnect")
                    guard x.text("actor") == actor, x.text("trigger") == trigger,
                        x.text("baselineConnection") == b.connection,
                        x.text("peerDeviceID") == a.session.text("peerDeviceID"), x.number("baselineRound") == b.round
                    else { return false }
                    if phases.last != x.text("phase") { phases.append(x.text("phase")) }
                }
                guard phases == ["armed", "confirmed", "resumed", "completed"], let last = chain.last else {
                    return false
                }
                let rec = last.data.object("reconnect")
                let changed = rec.text("baselineLaunch") != rec.text("newLaunch")
                return rec.yes("actionConfirmed") && !rec.text("newLaunch").isEmpty
                    && changed == (trigger == "kill" && actor == b.device)
                    && rec.text("successorConnection") == a.connection && rec.text("successorCode") == new
            }
            if ok {
                outcomes.append([
                    "actor": actor, "trigger": trigger, "baseline": code, "successor": new, "paired": true,
                ])
            }
        }
        return outcomes
    }

    /// A verify block has no per-connection handle. Replay its originating listener's entire admission history.
    func boundRefusal(_ observed: X1Observation, rows: [X1Observation], pin: String) -> Bool {
        let callback = observed.data.object("listener")
        let generation = callback.text("generation")
        guard !generation.isEmpty, !observed.connection.isEmpty, callback.text("classification") == "bound",
            callback.text("pin") == pin, callback["accepted"] as? Bool == false,
            callback.text("connectionID") == observed.connection,
            observed.networkRole == "responder", observed.fault == "none"
        else { return false }
        let facts = rows.filter { $0.device == observed.device && $0.sameInterval(observed) }
        let history = facts.map { $0.data.object("listener") }.filter {
            $0.text("generation") == generation && $0.text("classification") != "stale"
        }.sorted { $0.number("order") < $1.number("order") }
        guard history.first?.text("action") == "create", history.last?.text("classification") == "retired",
            history.filter({ $0.text("action") == "arrival" }).count == 1,
            history.filter({ $0.text("action") == "start" }).count == 1
        else { return false }
        for (index, v) in history.enumerated() {
            if v.number("order") != index + 1 || v.number("candidates") > 1
                || ["unbound", "ambiguous", "competing"].contains(v.text("classification"))
            {
                return false
            }
            if v.text("action") == "trust"
                && (v.text("pin") != pin || v.text("classification") != "bound"
                    || v.text("connectionID") != observed.connection)
            {
                return false
            }
        }
        return !facts.contains { $0.connection == observed.connection && $0.session["readyLatchedAt"] != nil }
    }
    func uniqueTrial(_ e: X1Observation, issued: [Pair]) -> Bool {
        let trial = e.details.text("trialID")
        guard !trial.isEmpty, !e.pin.isEmpty, e.networkRole == "initiator", e.isTerminal,
            e.fault == "unenrolled-identity"
        else { return false }
        for pair in issued where pair.issuance.design == "B" {
            for other in pair.rows where other.fault == "unenrolled-identity" && other.networkRole == "initiator" {
                if other.pin == e.pin || other.details.text("trialID") == trial
                    || (other.device == e.device && e.sameInterval(other))
                {
                    guard other.device == e.device, other.sameInterval(e), other.connection == e.connection,
                        other.details.text("trialID") == trial, other.pin == e.pin
                    else { return false }
                }
            }
        }
        return true
    }
    func decisive(_ rows: [X1Observation], design: String) -> [(X1Observation, String)] {
        var failures = [(X1Observation, String)]()
        for e in rows where e.check == "session" && !e.connection.isEmpty {
            let s = e.session
            guard s.text("connectionID") == e.connection, e.networkRole == s.text("networkRole"),
                s.text("appliedFault") == e.fault
            else { continue }
            if design == "A", s.number("cipherSuiteRaw") > 0,
                !X1DesignAProbe.forward.contains(s.number("cipherSuiteRaw"))
            {
                failures.append((e, forward))
            }
            guard e.mode == "refusal" else { continue }
            if e.fault == "none" {
                if design == "B", e.networkRole == "responder", s["readyLatchedAt"] != nil, s.yes("unrosteredLeaf") {
                    failures.append((e, identity))
                }
                continue
            }
            guard e.fault == e.config.text("fault"), e.origin.text("direction") == e.device else { continue }
            if e.fault == "unenrolled-identity", design == "A", e.networkRole == "initiator",
                s["readyLatchedAt"] != nil, s["peerFrameAt"] != nil
            {
                failures.append((e, identity))
            }
            if e.fault == "oversize-frame-header", s.yes("frameAfterHeader"), !e.code.isEmpty,
                ["sent-header", "ended-after-sending"].contains(s.text("ending"))
            {
                failures.append((e, oversize))
            }
            if s.yes("authenticated"), s.text("verdictOutcome") == "peer-verdict-positive" {
                if e.fault == "wrong-exporter-binding" { failures.append((e, "wrong-binding-refused")) }
                if e.fault == "unenrolled-operation-key", e.networkRole == "initiator" {
                    failures.append((e, "unenrolled-operation-key-refused"))
                }
            }
        }
        return failures
    }
    func evaluateCell(
        _ item: VerifyCase, design: String, pairs: [Pair], all: [Pair], permissions: [String: X1Object],
        pins: inout [String: Set<String>]
    ) -> X1Object {
        let id = item.id.text
        let failures = pairs.flatMap { decisive($0.rows, design: design) }
        let history = failures.map { e, check in
            ["cell": id, "role": e.role, "device": e.device, "check": check, "nonce": e.attempt]
        }
        var cell: X1Object = [
            "verdict": history.isEmpty ? "not run" : "FAIL", "complete": false, "failures": history,
            "devices": item.pairing?.devices ?? "",
        ]
        guard let p = pairs.last, p.current else { return cell }
        let rows = p.supported
        let shared = jointSessions(rows)
        let timed = shared.filter { code, parts in
            parts.allSatisfy { e in
                e.mode == "healthy"
                    && p.finishes.contains {
                        $0.pairSession?.role == e.role && $0.pairSession?.timedSessionCode == code
                            && $0.pairSession?.sessionCodes.contains(code) == true
                    }
            }
        }
        var reconnect = [X1Object]()
        for trigger in ["kill", "wifi-toggle"] { reconnect += reconnected(rows, shared: shared, trigger: trigger) }
        cell["reconnections"] = reconnect
        cell["nonce"] = p.issuance.nonce
        cell["supersededNonces"] = pairs.dropLast().map { $0.issuance.nonce }
        cell["timedSessions"] = timed.keys.sorted()
        var roles = X1Object()
        var full = true
        var exercised = false
        var states = [String]()
        for d in p.endpoints {
            let local = p.rows.filter { $0.device == d }
            let here = rows.filter { $0.device == d && $0.confirmed(rows) }
            let peer = rows.filter { $0.device != d && $0.confirmed(rows) }
            let role = d == p.endpoints.first ? "sender" : "receiver"
            var checks = Dictionary(
                uniqueKeysWithValues: (self.checks + (design == "A" ? [forward] : [])).map { ($0, "waiting") })
            var attemptedIdentity = false
            if !local.isEmpty {
                exercised = true
                for check in ["prompt", "denial"] {
                    checks["local-network-" + check + "-recorded"] =
                        permissions[d]?.object(check).text("status") ?? "waiting"
                }
            }
            if !timed.isEmpty {
                for key in [
                    "peer-identification", "exporter-bound-hello", "100-frames-timed", "tls-version-and-suite-recorded",
                ] { checks[key] = "PASS" }
                if design == "A" { checks[forward] = "PASS" }
            }
            for e in local where e.isTerminal && e.confirmed(p.rows) {
                if e.session.yes("authenticated"), e.session.number("tlsVersionRaw") > 0,
                    e.session.number("tlsVersionRaw") != (design == "A" ? 771 : 772)
                {
                    checks["tls-version-and-suite-recorded"] = "FAIL"
                }
                if e.mode == "healthy", e.session.text("ending") == "completed" {
                    let n =
                        role == "sender"
                        ? e.session.object("timing").number("frames") : e.session.object("echo").number("framesEchoed")
                    if n >= 0 && n < 100 { checks["100-frames-timed"] = "FAIL" }
                }
            }
            for e in here where e.kind == "dedup" {
                let f = e.details
                guard !f.text("connectionID").isEmpty, !f.text("closedConnectionID").isEmpty,
                    f.text("connectionID") != f.text("closedConnectionID"),
                    f.text("peerDeviceID") == qualifications[p.endpoints.first(where: { $0 != d }) ?? ""]?.peerID,
                    Set([f.text("openedBy"), f.text("otherOpener")])
                        == Set([e.origin.text("deviceID"), f.text("peerDeviceID")]),
                    !f.text("survivor").isEmpty, !f.text("loser").isEmpty, f.text("survivor") != f.text("loser")
                else { continue }
                if f.text("openedBy") > f.text("otherOpener") {
                    checks["deduplication"] = "FAIL"
                    continue
                }
                guard checks["deduplication"] != "FAIL",
                    peer.contains(where: { x in
                        x.kind == "dedup" && x.sameInterval(e) && x.details.text("survivor") == f.text("survivor")
                            && x.details.text("loser") == f.text("loser")
                    })
                else { continue }
                checks["deduplication"] = "PASS"
            }
            for r in reconnect { checks["reconnect-after-" + r.text("trigger")] = "PASS" }
            for e in here where e.mode == "refusal" && !e.connection.isEmpty {
                let s = e.session
                if e.isTerminal, e.fault == e.config.text("fault"), e.origin.text("direction") == d {
                    if s.text("verdictOutcome") == "peer-verdict-negative" {
                        if e.fault == "wrong-exporter-binding" { checks["wrong-binding-refused"] = "PASS" }
                        if e.fault == "unenrolled-operation-key" && e.networkRole == "initiator" {
                            checks["unenrolled-operation-key-refused"] = "PASS"
                        }
                    }
                    if e.fault == "unenrolled-identity", e.networkRole == "initiator" {
                        attemptedIdentity = true
                        if design == "A" { checks[identity] = "inconclusive" }
                    }
                }
                if design == "B", e.check == identity, e.kind == "observed" {
                    for dial in peer
                    where dial.sameInterval(e) && dial.origin.text("direction") == dial.device
                        && dial.config.text("fault") == "unenrolled-identity"
                    {
                        if uniqueTrial(dial, issued: all), boundRefusal(e, rows: rows, pin: dial.pin) {
                            pins[dial.device, default: []].insert(dial.pin)
                            checks[identity] = "PASS"
                        }
                    }
                }
                if e.check == oversize, e.kind == "observed", e.details.text("ending") == "refused-header",
                    e.fault == "none", !e.details.text("key").isEmpty,
                    peer.contains(where: { x in
                        x.sameInterval(e) && x.check == oversize && x.kind == "injected"
                            && x.fault == "oversize-frame-header" && x.config.text("fault") == x.fault
                            && x.origin.text("direction") == x.device && x.details.text("key") == e.details.text("key")
                            && ["sent-header", "ended-after-sending"].contains(x.details.text("ending"))
                    })
                {
                    checks[oversize] = "PASS"
                }
            }
            for (e, key) in failures where e.device == d { checks[key] = "FAIL" }
            let pass = checks.values.allSatisfy { $0 == "PASS" }
            let state =
                checks.values.contains("FAIL")
                ? "FAIL" : pass ? "PASS" : checks.values.contains("inconclusive") ? "inconclusive" : "waiting"
            states.append(state)
            let done = checks.allSatisfy { key, value in
                value == "PASS" || value == "FAIL" || (key == identity && design == "A" && attemptedIdentity)
            }
            let finished = p.finishes.contains { $0.pairSession?.role == role }
            full = full && done && finished && !here.isEmpty
            var corroboration = X1Object()
            for key in [identity, oversize] {
                let confirmed = checks[key] == "PASS"
                corroboration[key] =
                    [
                        "corroborated": confirmed,
                        "evidenceKind": confirmed
                            ? (key == identity ? "bound-leaf-refusal" : "paired-header") : "uncorroborated",
                    ] as X1Object
            }
            roles[role] = [
                "device": d, "corroboration": corroboration, "checks": checks, "verdict": state, "finished": finished,
                "observations": local.count, "admissible": here.count,
            ]
        }
        let verdict =
            states.contains("FAIL") || !failures.isEmpty
            ? "FAIL"
            : !exercised
                ? "not run"
                : states.allSatisfy { $0 == "PASS" }
                    ? "PASS" : states.contains("inconclusive") ? "inconclusive" : "waiting"
        cell["verdict"] = verdict
        cell["complete"] = full
        cell["roles"] = roles
        return cell
    }

    func cleanup(_ d: String, pins: Set<String>) -> X1Object {
        let issued = attempts.filter { $0.device == d && $0["scope"] == "cleanup-b" }
        var history = [X1Object]()
        var defect = false
        let required = [
            "ownerConfirmed", "trialKeyFound", "trialCertificateFound", "trialKeyRemoved", "trialCertificateRemoved",
            "enrolledIdentityPreserved", "enrolledPinUnchanged", "enrolledUsableAfter", "interruptionObserved",
            "witnessAcknowledged",
        ]
        for a in issued {
            let witness = a["peer"]
            let rows = entries(a).filter { e in
                e.mode == "cleanup-b" && e.origin.text("direction") == d && e.origin.text("caseID") == "cleanup-b"
                    && e.origin.text("design") == "B" && e.origin.text("condition") == "shared-wifi"
                    && e.origin.text("devices") == d + "," + witness
                    && e.role == (e.device == d ? "sender" : "receiver")
            }
            let joint = jointSessions(rows)
            let actor = rows.filter { $0.device == d && $0.data.object("cleanup").yes("diagnostic") }
            let failed = actor.contains { e in
                let c = e.data.object("cleanup")
                return !c.text("defect").isEmpty || c.yes("trialMaterialRemaining")
                    || c["enrolledIdentityPreserved"] as? Bool == false || c["enrolledPinUnchanged"] as? Bool == false
            }
            defect = defect || failed
            let last = actor.first { $0.kind == "finish" }?.data.object("cleanup") ?? [:]
            let changed = !last.text("recoveryLaunch").isEmpty && last.text("launch") != last.text("recoveryLaunch")
            let before = last.text("baselineCode")
            let after = last.text("successorCode")
            let paired = [d, witness].allSatisfy { endpoint in
                let local = rows.filter { $0.device == endpoint }
                return local.contains {
                    $0.kind == "closed-baseline" && $0.data.object("cleanup").text("baselineCode") == before
                }
                    && local.contains {
                        $0.kind == "confirmed-gap" && $0.data.object("cleanup").yes("interruptionObserved")
                            && $0.data.object("cleanup").yes("ownerConfirmed")
                    }
                    && local.contains {
                        $0.kind == "close" && $0.data.object("roundCondition").text("gap") == "cleanup-b"
                    }
                    && local.contains {
                        $0.kind == "finish" && $0.data.object("cleanup").text("successorCode") == after
                            && $0.data.object("cleanup").text("stage") == "closed"
                    }
            }
            let checkpoint = actor.contains {
                $0.kind == "checkpoint" && $0.data.object("cleanup").text("id") == last.text("id")
                    && $0.data.object("cleanup").text("stage") == "armed"
            }
            let pass =
                paired && changed && checkpoint && before != after && joint[before] != nil && joint[after] != nil
                && required.allSatisfy { last.yes($0) } && last["trialMaterialRemaining"] as? Bool == false
            var detail: X1Object = [
                "attempt": a["token"], "actor": d, "witness": witness, "current": a == issued.last && current(a),
                "processChanged": changed, "paired": paired, "checkpoint": checkpoint, "defect": failed,
                "complete": pass,
            ]
            for key in required + ["trialMaterialRemaining"] { detail[key] = last[key] as? Bool }
            history.append(detail)
        }
        let latest = history.last ?? [:]
        let ok = !defect && pins.count >= 2 && latest.yes("current") && latest.yes("complete")
        return ["actor": d, "distinctPins": pins.count, "cleanup": history, "defect": defect, "qualified": ok]
    }

    func nearby(_ open: inout [String], permissions: [String: X1Object]) -> X1Object {
        let cases = catalogue.filter { $0.paired && !$0.diagnosticProbe }
        var all = [Pair]()
        var controls = [String: (String, [X1Observation], Set<String>)]()
        for item in catalogue where item.paired {
            let here = sessions.filter { $0.caseID == item.id }.compactMap { pair($0, item) }
            if item.diagnosticProbe {
                if let p = here.last, p.current {
                    let endpoints = p.endpoints.filter { d in
                        p.finishes.contains { $0.platform == X1InstallationQualification.platforms[d] }
                    }
                    controls[item.id.text] = (p.issuance.nonce, p.rows, Set(endpoints))
                }
            } else {
                all += here
            }
        }
        var designs = X1Object()
        var pins = [String: Set<String>]()
        var trials = X1Object()
        for design in ["A", "B"] {
            var cells = X1Object()
            var missing = [String]()
            var notRun = [String]()
            var standing = false
            var failures = [[String: String]]()
            for item in cases {
                let pairs = all.filter { $0.issuance.caseID == item.id && $0.issuance.design == design }
                let cell = evaluateCell(
                    item, design: design, pairs: pairs, all: all, permissions: permissions, pins: &pins)
                cells[item.id.text] = cell
                failures += cell["failures"] as? [[String: String]] ?? []
                if cell.text("verdict") == "FAIL" { standing = true }
                if cell.text("verdict") == "not run" { notRun.append(item.id.text) }
                if !cell.yes("complete") {
                    missing.append(item.id.text)
                    open.append("\(design) \(item.id.text) \(cell.text("verdict")) incomplete exercises")
                }
            }
            var cleanupOK = true
            if design == "B" {
                for d in devices {
                    let value = cleanup(d, pins: pins[d] ?? [])
                    trials[d] = value
                    if !value.yes("qualified") {
                        cleanupOK = false
                        open.append("A-27 \(d) " + (value.yes("defect") ? "defect" : "incomplete"))
                    }
                }
            }
            let complete = cases.count == 9 && missing.isEmpty
            let eligible =
                design == "B" && complete && cleanupOK
                && cells.values.allSatisfy { ($0 as? X1Object)?.text("verdict") == "PASS" }
            let decision = standing || !failures.isEmpty ? "failed" : eligible ? "eligible" : "undecided"
            if decision == "undecided" { open.append("Design \(design) undecided") }
            var record: X1Object = [
                "cells": cells, "notRun": notRun, "incomplete": missing, "sweepComplete": complete,
                "eligible": eligible, "decision": decision, "decisiveFailures": failures,
            ]
            record["decisiveFailure"] = failures.first
            designs[design] = record
        }
        let a = designs.object("A")
        let b = designs.object("B")
        let decided = a.text("decision") == "failed" && b.text("decision") != "undecided"
        let concluded = decided && a.yes("sweepComplete") && b.yes("sweepComplete")
        var selection: X1Object = [
            "concluded": concluded, "ownerDecision": "pending",
            "outcome": !concluded ? "open" : b.yes("eligible") ? "one eligible" : "both failed: redesign to the owner",
        ]
        if concluded && b.yes("eligible") { selection["candidate"] = "B" }
        return [
            "designs": designs, "selection": selection, "probeA": X1DesignAProbe.evaluate(controls), "trials": trials,
        ]
    }

    func facts(_ event: X1Event, keys: [String]) -> X1Object {
        var output: X1Object = ["at": event.at]
        for key in keys { output[key] = event.values[key] ?? "unavailable" }
        return output
    }
    func deviceFacts(_ d: String, permissions: X1Object, open: inout [String]) -> X1Object {
        guard let q = qualifications[d] else {
            open.append("E-2 \(d) missing")
            return [:]
        }
        let here = journal.filter { $0.device == d }
        let qualified = q.verdict == "PASS" && !blocked
        let verdict = blocked && q.verdict != "FAIL" ? "evidence mismatch" : q.verdict
        if !["PASS", "FAIL"].contains(verdict) { open.append("E-2 \(d) " + verdict) }
        let state = q.disputed ? "disputed" : qualified ? "qualified" : q.current == nil ? "not issued" : "pending"
        let installs = here.filter { $0.kind == "install" }
        let observations = here.filter { $0.kind == "installed" }.map { entry -> X1Object in
            var row = facts(
                entry,
                keys: [
                    "status", "basis", "shortVersion", "bundleVersion", "bundleIdentifier", "reason", "uniqueMatch",
                    "target", "schema",
                ])
            row["sequence"] = installs.first(where: { $0["token"] == entry["token"] })?["sequence"]
            row["current"] = entry["token"] == q.current
            return row
        }
        let checks = results.filter {
            $0.caseID == X1InstallationQualification.cases[d] && $0.platform == X1InstallationQualification.platforms[d]
        }
        let comparisons = checks.map { r -> X1Object in
            func compare(_ value: String?, _ expected: String?) -> String {
                guard let value, let expected, !value.isEmpty, !expected.isEmpty else { return "unavailable" }
                return value == expected ? "matches" : "differs"
            }
            var row: X1Object = [
                "status": r.status.rawValue, "current": r.installationToken == q.current && q.current != nil,
                "fingerprintComparison": compare(r.productFingerprint, q.build?["fingerprint"]),
                "action": compare(r.buildAction, q.build?["buildAction"]),
            ]
            if d == "mac" {
                row["path"] = compare(r.launchedPath, q.build?["app"])
                row["bundleIdentifier"] = compare(r.bundleIdentifier, run.x1?.bundleID)
                row["shortVersion"] = compare(r.shortVersion, q.build?["shortVersion"])
                row["bundleVersion"] = compare(r.bundleVersion, q.build?["bundleVersion"])
            }
            return row
        }
        let e2: X1Object = [
            "verdict": verdict, "cause": q.reason, "sequence": q.sequence, "journalIntegrity": q.integrity,
            "state": state, "qualifiedBuild": qualified,
            "installations": observations, "source": d == "mac" ? "launched" : "installed", "selfChecks": comparisons,
            "invalidatedScopes": q.sequence > 1 ? ["permissions", "nearby", "reconnections", "cleanup", "fetch"] : [],
        ]
        let builds = here.filter { $0.kind == "build" }.map { build -> X1Object in
            let destinationKeys = [
                "identityPresent", "digestPresent", "modelPresent", "invocationPresent", "invocationDestinationPresent",
                "identityComparison", "invocationComparison",
            ]
            var row = facts(
                build,
                keys: ["attribution", "status", "class", "destination", "outcome", "plan", "exitStatus"]
                    + destinationKeys)
            row["destinationEvidence"] = facts(build, keys: destinationKeys)
            if build["destination"] == "proven" { row["destinationSource"] = build["destinationSource"] }
            if build["attribution"] == "x1-cli" { row["receipt"] = "matched" }
            if build["reason"] == "tampered or inconsistent receipt" {
                row["receipt"] = "refused: changed after its receipt"
            }
            row["reason"] = build["reason"]
            if build["outcome"] == "failed" {
                let locations = build["errors"].split(separator: "\n").map(String.init).filter {
                    !$0.contains("..")
                        && $0.range(
                            of: #"^(Apps|Sources|Harness|Tests)/[a-zA-Z0-9_/.-]+:[0-9]+$"#, options: .regularExpression)
                            != nil
                }
                row["failure"] =
                    [
                        "class": build["failureClass"].isEmpty ? build["class"] : build["failureClass"],
                        "firstErrors": locations, "errorCount": build["errorCount"],
                        "exitStatus": build.values["exitStatus"] ?? "unavailable", "finalStatus": "failed",
                    ] as X1Object
            }
            let preflights = here.filter { $0.kind == "preflight" }.map {
                facts(
                    $0,
                    keys: [
                        "status", "reason", "macListed", "thisMacListed", "teamEntitlement", "deviceListedExplicitly",
                        "signingTeamMatches", "profileTeamMatches", "appIDPrefixIsTeam", "appIDAuthorizedBy",
                        "appDebugGrant", "profileDebugGrant", "fingerprintMatchesAttachment", "strictVerify",
                        "developmentAuthority",
                    ])
            }
            return [
                "buildAction": build["buildAction"], "fingerprint": build["fingerprint"],
                "qualified": qualified && q.build == build, "build": row, "preflight": preflights,
                "xctestrun": facts(
                    build,
                    keys: [
                        "plan", "configuration", "runner", "expansionTarget", "arguments", "testedApp", "targets",
                        "LISA_PROOF_COMMIT", "LISA_PROOF_EXPANSION_TARGET",
                    ]),
                "selfCheck": comparisons,
            ]
        }
        let summary = X1BundleAttribution.summary(events: here, device: d, qualified: qualified)
        let smoke = here.filter { $0.kind == "smoke" }
        let unresolved = smoke.contains {
            $0["outcome"] == "mismatch" || !$0["mismatches"].isEmpty || $0["association"] == "contrary"
                || $0["replaced"] == "true"
        }
        if !["PASS", "FAIL"].contains(summary.verdict) || summary.unread > 0 || summary.open || unresolved {
            open.append("Smoke \(d) " + summary.verdict)
        }
        for action in ["build", "test"] where X1BundleAttribution.pending(here, device: d, action: action) != nil {
            open.append("\(d) outstanding \(action) checkpoint")
        }
        func orderingTime(_ e: X1Event) -> String {
            if !e["startedAt"].isEmpty { return e["startedAt"] }
            return e["referenceTime"].isEmpty ? e.at : e["referenceTime"]
        }
        let ordered = smoke.sorted { (orderingTime($0), $0.at, $0.id) < (orderingTime($1), $1.at, $1.id) }
        let actions = ordered.enumerated().map { index, action -> X1Object in
            var row = facts(
                action,
                keys: [
                    "outcome", "reason", "attribution", "association", "plan", "mismatches", "startedAt",
                    "referenceKind", "referenceTime", "firstFoundAt", "recoveryAt", "reportedAt", "invocationEndedAt",
                    "readability", "tooling", "replaced", "runner", "systemFailures", "missing",
                ])
            row["index"] = index
            row["bundle"] = action.id
            row["checkpointMatched"] = !action["checkpoint"].isEmpty && action["association"] != "contrary"
            row["observed"] = action.values["observed"]
            row["planEvidence"] = facts(action, keys: ["planName", "configuration", "runner", "selection"])
            row["device"] = facts(action, keys: ["platform", "deviceFamily", "destination"])
            row["tests"] = action["tests"].split(separator: ",").map(String.init)
            var attachments: X1Object = [
                "state": action.values["attachments"] ?? "unavailable",
                "appBuild": action.values["lisa-proof-app-build"] ?? "unavailable",
                "expansionTarget": action.values["lisa-proof-expansion-target"] ?? "unavailable",
            ]
            if action["attachments"] == "matches" { attachments["present"] = true }
            if action["attachments"] == "missing" { attachments["present"] = false }
            if ["matches", "differs"].contains(action["lisa-proof-commit"]) {
                attachments["commitMatches"] = action["lisa-proof-commit"] == "matches"
            }
            attachments["appBuildQualified"] = qualified && action["lisa-proof-app-build"] == "matches"
            row["attachments"] = attachments
            if action["referenceTime"].isEmpty && !action["startedAt"].isEmpty && !action["actionID"].isEmpty
                && action["outcome"] != "unresolved-tooling"
            {
                row["referenceKind"] = "startedAt"
                row["referenceTime"] = action["startedAt"]
            }
            if let id = summary.resolvedBy[action.id], let next = ordered.firstIndex(where: { $0.id == id }) {
                row["resolvedBy"] = ["index": next, "startedAt": ordered[next]["startedAt"]] as X1Object
            }
            return row
        }
        let copies = (try? X1ResultCopy.statuses(here)) ?? []
        var counts = ["total": copies.count]
        for state in ["verified", "retired", "unavailable", "invalid"] {
            counts[state] = copies.filter { $0.state == state }.count
        }
        let integrity = X1ResultCopy.blocker(here)
        let uncredited = results.filter { r in
            r.platform == X1InstallationQualification.platforms[d] && !matches(r, d, q.current)
        }.map { record -> [String: String] in
            let reason: String
            if record.commit != run.commit
                || (q.build != nil
                    && (q.build?["buildAction"] != record.buildAction
                        || q.build?["fingerprint"] != record.productFingerprint))
            {
                reason = "not this run's build"
            } else if !qualified {
                reason = "build not qualified"
            } else {
                reason = "not the current qualified installation"
            }
            return ["case": record.caseID, "reason": reason]
        }
        return [
            "e2": e2, "builds": builds, "permission": permissions, "uncreditedRecords": uncredited,
            "smoke": [
                "verdict": summary.verdict, "unreadBundles": summary.unread, "runs": actions,
                "historicalCopies": copies.map {
                    ["source": $0.copy.source, "bundle": $0.copy.smokeID, "state": $0.state, "reason": $0.reason]
                },
                "copyCounts": counts,
                "copyIntegrity": copies.isEmpty
                    ? "none" : integrity?["state"] ?? (counts["retired"] == 0 ? "verified" : "retired"),
                "copyReason": copies.first { $0.state == integrity?["state"] }?.reason ?? "",
            ] as X1Object,
        ]
    }

    func assumptions(_ devices: X1Object, _ n1: X1Object, fetch: X1Object) -> (X1Object, X1Object) {
        var judgments = X1Object()
        var sheet = X1Object()
        func put(_ number: Int, _ condition: Bool, _ field: String) {
            judgments["A-\(number)"] = ["status": condition ? "held" : "not reached", "evidence": field]
        }
        for n in 1...33 { put(n, false, "unavailable") }
        let builds = journal.filter { $0.kind == "build" && $0["status"] == "accepted" }
        let window = builds.filter { $0["attribution"] == "log-paths" }
        let tested = self.devices.allSatisfy { devices.object($0).object("smoke").text("verdict") == "PASS" }
        let all = self.devices.allSatisfy { devices.object($0).object("e2").text("verdict") == "PASS" }
        for n in [1, 15] { put(n, all, "devices.e2") }
        for n in [6, 7, 9, 10, 11, 16, 20] { put(n, tested, "devices.smoke") }
        for n in [4, 8] { put(n, builds.count == 3, "devices.builds") }
        for n in [3, 14, 25] { put(n, !window.isEmpty, "devices.builds.build.attribution") }
        put(
            2, builds.contains { $0["digestPresent"] == "true" && $0["modelPresent"] == "true" }, "devices.builds.build"
        )
        put(5, builds.contains { $0["invocationDestinationPresent"] == "true" }, "devices.builds.build")
        put(12, ["iphone", "ipad"].allSatisfy { qualifications[$0]?.verdict == "PASS" }, "devices.e2")
        put(13, journal.contains { $0["macListed"] == "true" }, "devices.builds.preflight")
        put(
            18, journal.contains { $0.kind == "build" && $0["status"] == "failed" && $0["attribution"] == "log-paths" },
            "devices.builds")
        for n in [17, 21] { put(n, journal.contains { $0.kind == "generation" }, "checkout.generation") }
        put(
            19,
            journal.contains {
                $0.kind == "preflight" && $0["status"] == "ready" && $0["appIDPrefixIsTeam"] == "false"
            }, "devices.builds.preflight")
        put(23, journal.contains { $0["teamEntitlement"] == "present" }, "devices.builds.preflight")
        let cleanup = n1.object("trials")
        for n in [24, 27] { put(n, self.devices.allSatisfy { cleanup.object($0).yes("qualified") }, "n1.trials") }
        put(29, n1.object("probeA").text("outcome") == "diagnostic-pattern-observed", "n1.probeA")
        put(30, n1.object("designs").object("B").yes("eligible"), "n1.designs.B.cells")
        put(
            31,
            self.devices.allSatisfy {
                devices.object($0).object("permission").object("denial").text("status") == "PASS"
            }, "devices.permission")
        put(32, fetch.object("cases").values.allSatisfy { ($0 as? X1Object)?.text("status") == "PASS" }, "e1.cases")
        let admitted = observations.filter { qualified($0, $0.origin.text("installationToken"), current: true) }
        put(
            28,
            admitted.contains {
                $0.origin.text("design") == "A" && $0.session["readyLatchedAt"] != nil
                    && $0.session["peerFrameAt"] != nil
            }, "n1.connections")
        let suites = admitted.filter {
            $0.check == "installed-suites" && $0.details["installed"] != nil
                && $0.details.text("requested").split(separator: ",").contains { value in
                    Int(value).map { X1DesignAProbe.forward.union(X1DesignAProbe.plain).contains($0) } ?? false
                }
        }
        for n in 1...5 {
            let key = "S-\(n)"
            let manual = journal.filter { $0.kind == "assumption" && $0["name"] == key }.map {
                facts($0, keys: ["observed", "status"])
            }
            var derived = "not reached"
            if n == 2
                && admitted.contains(where: { $0.origin.text("design") == "A" && $0.session.yes("authenticated") })
            {
                derived = "held"
            }
            if n == 3 && !suites.isEmpty {
                derived =
                    suites.allSatisfy { $0.details.text("installed") == $0.details.text("requested") }
                    ? "held" : "not held"
            }
            if n >= 4 && Set(builds.map(\.device)).count == 3 { derived = "held" }
            let held = derived == "held" || manual.contains { $0.text("status") == "held" }
            let failed = derived == "not held" || manual.contains { $0.text("status") == "not-held" }
            sheet[key] =
                [
                    "status": failed ? "not held" : held ? "held" : "not reached", "conflict": held && failed,
                    "manual": manual, "derived": derived,
                ] as X1Object
        }
        return (judgments, sheet)
    }

    public func evaluate() -> [String: Any] {
        var open = [String]()
        var deviceRows = X1Object()
        var permissions = [String: X1Object]()
        if blocked { open.append("conflicting evidence or invalid issuance journal") }
        for device in devices {
            let p: X1Object = ["prompt": permission(device, "prompt"), "denial": permission(device, "denial")]
            permissions[device] = p
            deviceRows[device] = deviceFacts(device, permissions: p, open: &open)
        }
        let fetch = fetchCases(&open)
        let n1 = nearby(&open, permissions: permissions)
        let (tools, sheet) = assumptions(deviceRows, n1, fetch: fetch)
        return [
            "devices": deviceRows, "n1": n1, "e1": fetch, "assumptions": tools, "sheetAssumptions": sheet,
            "coverage": ["complete": open.isEmpty, "open": open.sorted()] as X1Object,
        ]
    }
}
private enum E1Proof {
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

extension VerifyX1Credit {
    /// All arguments have passed run, issuer, product and historical E-2 attribution.
    /// Only the caller's current qualified issuance can supply positive credit.
    static func fetch(
        _ id: String, device: String, attempt: String?, events: [[String: Any]], results: [VerifyResultRecord]
    ) -> [String: Any] {
        let expected = E1Proof.checks(id)
        let required = Set(expected.flatMap(E1Proof.observations))
        let platform = ["mac": "macOS", "ipad": "iPadOS", "iphone": "iOS"][device] ?? device
        var attempts: [String: [E1Proof.Event]] = [:]
        for entry in events {
            guard let o = entry["origin"] as? [String: Any], o["mode"] as? String == "fetch",
                o["caseID"] as? String == id, entry["caseID"] as? String == id,
                o["platform"] as? String == platform,
                let token = o["attempt"] as? String, !token.isEmpty,
                let execution = o["executionID"] as? String, !execution.isEmpty,
                let event = entry["eventID"] as? String, !event.isEmpty,
                let check = entry["check"] as? String, expected.contains(check),
                let at = entry["monotonicNanoseconds"] as? NSNumber,
                let details = entry["details"] as? [String: String]
            else { continue }
            attempts[token, default: []].append(
                .init(
                    id: event, execution: execution, check: check,
                    at: at.uint64Value, details: details))
        }
        let finishes = results.filter { $0.caseID == id && $0.platform == platform }
        var tokens = Set(attempts.keys).union(finishes.compactMap(\.attempt))
        if let attempt { tokens.insert(attempt) }
        var history = [[String: Any]]()
        var violations = [[String: String]]()
        var current = "waiting"
        var completed = Set<String>()
        var blocked: [String: String] = [:]
        var latestRows = [[String: Any]]()
        for token in tokens.sorted() {
            let rows = attempts[token] ?? []
            let available = Set(rows.map(\.id))
            let references = finishes.filter { $0.attempt == token }.compactMap(\.evidenceIDs)
                .map { Set($0) }.filter { !$0.isEmpty && $0.isSubset(of: available) }
            var summaries = [[String: Any]]()
            var covered = Set<String>()
            var open: [String: String] = [:]
            var failed = false
            var passed = Set<String>()
            for check in expected {
                let trials = E1Proof.evaluate(check, events: rows)
                for (ordinal, trial) in trials.enumerated() {
                    let linked = references.contains { Set(trial.events.map(\.id)).isSubset(of: $0) }
                    summaries.append(fetchExecution(trial, ordinal: ordinal + 1, finished: linked))
                    if linked && trial.status == "PASS" { passed.insert(check) }
                    for rule in trial.breaches.sorted() {
                        failed = true
                        violations.append([
                            "rule": rule, "subcase": check, "attempt": token,
                            "attribution": "issued, qualified product", "evidence": "measured operation",
                        ])
                    }
                }
                // One coherent execution per subcase, including all independent
                // platform control observations. Never splice two partial runs.
                if let best = trials.max(by: { $0.measured.count < $1.measured.count }) {
                    covered.formUnion(best.measured)
                    if !best.complete {
                        open[check] = best.cause
                    } else if !failed && !passed.contains(check) {
                        open[check] = "matching Finish required"
                    }
                } else {
                    open[check] = "unmeasured"
                }
            }
            let status = failed ? "FAIL" : !expected.isEmpty && passed == Set(expected) ? "PASS" : "waiting"
            history.append([
                "attempt": token, "status": status, "current": token == attempt,
                "subcases": summaries, "blocked": open, "completedObservations": covered.sorted(),
            ])
            if token == attempt {
                current = status
                completed = covered
                blocked = open
                latestRows = summaries
            }
        }
        if attempt == nil { blocked["attempt"] = "current installation and issued attempt required" }
        let status = violations.isEmpty ? current : "FAIL"
        var result: [String: Any] = [
            "status": status, "effectiveStatus": status, "latestStatus": current,
            "requiredObservations": required.sorted(), "completedObservations": completed.sorted(),
            "missingObservations": required.subtracting(completed).sorted(), "blocked": blocked,
            "measurementComplete": !required.isEmpty && required == completed,
            "violations": violations, "platformBlocked": !violations.isEmpty, "history": history,
            "outstandingReview": !violations.isEmpty, "subcases": latestRows,
            "cause": !violations.isEmpty
                ? "unresolved E-1 violation"
                : current == "PASS" ? "qualified" : Set(blocked.values).sorted().joined(separator: ", "),
        ]
        result["attempt"] = attempt
        return result
    }

    /// Project a closed vocabulary. Never serialize input dictionaries, paths,
    /// resolver addresses, free-form messages, raw execution IDs or precise times.
    private static func fetchExecution(_ row: E1Proof.Assessment, ordinal: Int, finished: Bool) -> [String: Any] {
        let facts = row.facts
        var data: [String: Any] = [
            "check": row.check, "execution": ordinal, "status": row.status, "cause": row.cause,
            "finished": finished, "setup": row.setup?.rawValue ?? "missing",
            "owner": row.owner.map(\.rawValue).sorted(), "path": facts.path.rawValue,
            "interfaceSelected": facts.index > 0, "changed": facts.changedAt != nil,
            "controlsMeasured": row.measured.sorted(),
        ]
        data["hops"] = facts.hops.map { hop -> [String: Any] in
            let dial = hop.dial
            let at = dial?.checkedAt ?? hop.at
            var projection: [String: Any] = [
                "input": hop.shape.rawValue, "scope": hop.index == facts.index && hop.index > 0,
                "dial": dial != nil, "write": dial?.wrote == true, "redirect": hop.redirected,
                "outcome": hop.outcome.rawValue, "decision": hop.decision.rawValue,
            ]
            projection["family"] = dial?.family.rawValue
            projection["connection"] = dial?.state.rawValue
            projection["interface"] = (dial?.beforeWrite ?? dial?.ready)?.interface
            projection["endpoint"] = (dial?.beforeWrite ?? dial?.ready)?.endpoint
            projection["tls"] = (dial?.beforeWrite ?? dial?.ready)?.trustedHostTLS
            projection["noProxy"] = (dial?.beforeWrite ?? dial?.ready)?.noProxy
            for (key, dns) in [("A", hop.resolution), ("discovery", facts.discovery)] {
                guard let dns else { continue }
                projection[key] =
                    [
                        "result": dns.outcome.rawValue, "decision": dns.check(facts.index, at: at).rawValue,
                        "requestedMatches": dns.requested == facts.index,
                        "answers": dns.answers.map { answer -> [String: Any] in
                            [
                                "kind": answer.kind.rawValue, "scope": answer.index == facts.index, "ttl": answer.ttl,
                                "fresh": at >= answer.at && at < answer.expires,
                            ]
                        },
                    ] as [String: Any]
            }
            return projection
        }
        data["loopback"] = facts.loopback?.rawValue
        data["constraint"] = facts.incompatibleConstraint
        data["runtimeSymbol"] = facts.runtimeSymbol
        return data
    }
}
