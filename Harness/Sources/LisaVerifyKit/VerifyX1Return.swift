import Foundation
import LisaCrypto

/// One immutable evaluation. Each projection owns a fresh alias namespace.
public struct VerifyX1Return {
    let credit: VerifyX1Credit
    let value: X1Object
    let ledger: [X1Object]
    let unavailableHistory: Bool
    let others: [X1Object]
    let setup: [String: Bool]
    public let generation: String
    public let common: [String: Any]

    public init(_ run: VerifyRun, store: VerifyRunStore, cases: [VerifyCase], tryRoot: String? = nil) throws {
        guard run.isX1 else { throw VerifyError.store("requires an owner X1 run") }
        // Only the current run is locked. Sibling projections below read immutable history.
        try X1ResultCopy.audit(run, store: store, filesystemOnly: true)
        let credit = try VerifyX1Credit(run: run, store: store, cases: cases)
        self.credit = credit
        let folder = run.x1.map { URL(fileURLWithPath: $0.folder) }
        var source = folder
        if let tryRoot {
            let root = try X1RunSetup.directory(tryRoot)
            guard folder == nil || folder?.deletingLastPathComponent().path == root.path else {
                throw VerifyError.store("wrong try root")
            }
            if folder == nil {
                let ledger = try X1RunSetup.ledger(root.appendingPathComponent("try"))
                let ids = Set(
                    ledger.filter { $0["step"] == "run" && $0["run"] == run.id.text }.compactMap { $0["invocation"] })
                guard ids.count == 1,
                    let start = ledger.first(where: { $0["step"] == "start" && ids.contains($0["invocation"] ?? "") }),
                    let n = Int(start["try"] ?? ""), n > 0
                else { throw VerifyError.store("unverified try root") }
                source = root.appendingPathComponent("try-" + String(n))
            }
        }
        setup = X1RunSetup.facts(run, store: store, folder: source?.path)
        let rows = source.flatMap { try? X1RunSetup.ledger($0) } ?? []
        let byID = Dictionary(grouping: rows) { $0["invocation"] ?? "" }
        var seen = Set<String>()
        ledger = rows.compactMap { event -> X1Object? in
            guard let id = event["invocation"], seen.insert(id).inserted, let events = byID[id], let last = events.last
            else { return nil }
            let start = events.first { $0["step"] == "start" }
            let number = Int(event["try"] ?? "") ?? 0
            var row: X1Object = [
                "try": number, "invocation": id, "commit": start?["commit"] ?? "unavailable",
                "ready": events.contains { $0["step"] == "ready" }, "step": last["step"] ?? "unavailable",
            ]
            row["status"] = last["status"]
            row["unfinished"] = last["status"] == nil && last["step"] != "ready"
            var state = "partial try"
            if let dir = source?.deletingLastPathComponent().appendingPathComponent("try-" + String(number)),
                (try? X1RunSetup.line(dir, "invocation")) == id
            {
                let claimed = try? X1RunSetup.claimed(dir)
                if FileManager.default.fileExists(atPath: dir.appendingPathComponent("run.claim").path) {
                    state = "claim without ID"
                }
                if let text = events.first(where: { $0["step"] == "run" })?["run"] ?? claimed {
                    state = "no readable run"
                    if let rid = try? VerifyRunID(text), let loaded = try? store.load(rid) {
                        row["run"] = text
                        let missing = X1RunSetup.facts(loaded, store: store, folder: dir.path).filter { !$0.value }.keys
                            .sorted()
                        state = missing.isEmpty ? "complete" : "missing " + missing.joined(separator: ", ")
                    }
                }
            } else if last["status"] != nil {
                state = "refused"
            }
            row["state"] = state
            return row
        }
        var inaccessible = false
        var siblings = [X1Object]()
        for id in store.runs() where id != run.id {
            guard let other = try? store.load(id) else {
                inaccessible = true
                continue
            }
            guard other.commit == run.commit, other.isX1 else { continue }
            do {
                let events = try store.events(other)
                let evaluation = try VerifyX1Credit(run: other, store: store, cases: cases).evaluate()
                let deviceMap = evaluation.object("devices")
                var flags = X1Object()
                var uncredited = 0
                for d in ["mac", "iphone", "ipad"] {
                    let facts = deviceMap.object(d)
                    let status = events.last(where: { $0.kind == "build" && $0.device == d })?["status"] ?? "none"
                    flags[d] = [
                        "build": status, "e2": facts.object("e2").text("verdict"),
                        "smoke": facts.object("smoke").text("verdict"),
                    ]
                    uncredited += (facts["uncreditedRecords"] as? [X1Object])?.count ?? 0
                }
                var eligibility = [String: Bool]()
                for design in ["A", "B"] {
                    eligibility[design] = evaluation.object("n1").object("designs").object(design).yes("eligible")
                }
                var platforms = [String: [String: String]]()
                for (key, item) in evaluation.object("e1").object("cases") {
                    guard let item = item as? X1Object else { continue }
                    platforms[key] = item.object("platforms").mapValues {
                        ($0 as? X1Object)?.text("effectiveStatus") ?? "unavailable"
                    }
                }
                siblings.append([
                    "run": id.text, "createdAt": other.createdAt,
                    "complete": evaluation.object("coverage").yes("complete"),
                    "devices": flags, "uncreditedRecords": uncredited, "eligibility": eligibility, "fetch": platforms,
                    "builds": events.filter { $0.kind == "build" }.map {
                        [
                            "device": $0.device, "class": $0["class"], "attribution": $0["attribution"],
                            "status": $0["status"],
                        ]
                    },
                ])
            } catch {
                inaccessible = true
                siblings.append(["run": id.text, "unavailable": true])
            }
        }
        unavailableHistory = inaccessible
        others = siblings
        generation = try VerifyReport.generation(run, store: store)
        let evaluated = credit.evaluate()
        value = evaluated
        let n1 = evaluated.object("n1")
        var decisions = [String: String]()
        for design in ["A", "B"] { decisions[design] = n1.object("designs").object(design).text("decision") }
        var platforms = X1Object()
        for (key, detail) in evaluated.object("e1").object("cases") {
            guard let row = detail as? X1Object else { continue }
            platforms[key] = row.object("platforms").mapValues { raw -> X1Object in
                (raw as? X1Object ?? [:]).filter {
                    [
                        "status", "effectiveStatus", "latestStatus", "measurementComplete", "platformBlocked",
                        "missingObservations",
                    ].contains($0.key)
                }
            }
        }
        var previousBlocks = Set<String>()
        for sibling in siblings {
            for (name, raw) in sibling.object("fetch") {
                guard let statuses = raw as? [String: String] else { continue }
                for (platform, status) in statuses where status == "FAIL" {
                    previousBlocks.insert(name + " " + platform)
                }
            }
        }
        common = [
            "otherTriesRequireReview": previousBlocks.sorted(), "historyUnavailable": inaccessible,
            "decisions": decisions, "selection": n1.object("selection"), "probe": n1.object("probeA").text("outcome"),
            "coverage": evaluated.object("coverage"), "platforms": platforms,
        ]
    }

    private func register(_ mapper: VerifyRedactor) -> [String: String] {
        var tokens = [String: String]()
        func suppress(_ s: String) {
            guard !s.isEmpty else { return }
            tokens[s] = "<private>"
            if s.count >= 8, s.count % 2 == 0, s.allSatisfy(\.isHexDigit) {
                let bytes = stride(from: 0, to: s.count, by: 2).compactMap {
                    UInt8(s.dropFirst($0).prefix(2), radix: 16)
                }
                tokens[Data(bytes).base64EncodedString()] = "<private>"
                tokens["sha256:" + s] = "<private>"
            }
            if s.count >= 6 {
                tokens[Data(s.utf8).base64EncodedString()] = "<private>"
                tokens[Data(s.utf8).map { String(format: "%02x", $0) }.joined()] = "<private>"
            }
        }
        if let x = credit.run.x1 {
            for text in [x.team, x.bundleID, x.home, x.worktree, x.folder, x.invocation] { suppress(text) }
        }
        for e in credit.journal {
            suppress(e.id)
            for (k, v) in e.values
            where [
                "token", "marker", "installation", "deviceSHA256", "buildAction", "app", "logPath", "checkpoint",
                "fingerprint", "udid",
            ].contains(k) { suppress(v) }
        }
        for e in credit.observations {
            suppress(e.id)
            for obj in [
                e.origin, e.details, e.session, e.data.object("listener"), e.data.object("cleanup"),
                e.data.object("reconnect"),
            ] {
                for (key, v) in obj {
                    let privateTerms = [
                        "pin", "certificate", "digest", "connection", "peerlabel", "attemptcode", "key", "generation",
                        "token", "marker", "deviceid", "launch", "eventid", "executionid", "trialid",
                    ]
                    if let s = v as? String, privateTerms.contains(where: { key.lowercased().contains($0) }) {
                        suppress(s)
                    }
                }
            }
            if !e.code.isEmpty { tokens[e.code] = mapper.alias("session", e.code) }
            if !e.connection.isEmpty { tokens[e.connection] = mapper.alias("conn", e.connection) }
        }
        for r in credit.results {
            for code in r.pairSession?.sessionCodes ?? [] where !code.isEmpty {
                tokens[code] = mapper.alias("session", code)
            }
            for v in [
                r.installationToken, r.installationMarker, r.deviceID, r.launchedPath, r.bundleIdentifier, r.eventID,
                r.buildAction, r.productFingerprint,
            ].compactMap({ $0 }) { suppress(v) }
        }
        for a in credit.attempts { tokens[a["token"]] = mapper.alias("attempt", a["token"]) }
        for pair in credit.sessions { tokens[pair.nonce] = mapper.alias("nonce", pair.nonce) }
        return tokens
    }

    func projection(_ device: String?, set: String?, mapper: VerifyRedactor) -> X1Object {
        let run = credit.run
        let platform = device.flatMap { X1InstallationQualification.platforms[$0] }
        let tokens = register(mapper)
        let events = credit.journal
        let unavailable = "unavailable"
        let scope = device.map { "device:" + $0 } ?? "run"
        var x1 = value
        var closeout: X1Object = [
            "kind": set == nil ? "diagnostic" : "set", "version": set ?? mapper.alias("generation", generation),
            "declarationCurrent": set != nil, "publicationMethod": set == nil ? "none" : "exclusive directory rename",
            "common": common,
        ]
        closeout["setID"] = set
        x1["closeout"] = closeout
        x1["scope"] = scope
        if device == nil {
            x1["notes"] = events.filter { $0.kind == "note" }.map {
                ["case": $0["case"], "observed": $0["observed"], "status": $0["status"]]
            }
        }
        x1["publication"] = [
            "collisionControl": set == nil ? "not reached" : "held", "localConfirmation": "not reached",
        ]
        let complete = setup.values.allSatisfy { $0 }
        let missing = setup.filter { !$0.value }.keys.sorted()
        let failure = ledger.last { $0.text("invocation") == run.x1?.invocation && $0["status"] != nil }
        x1["setup"] =
            [
                "complete": complete, "missing": missing, "facts": setup,
                "state": complete ? "complete" : "missing " + missing.joined(separator: ", "),
                "registration": setup["start"] == true ? "registered" : "unverified",
                "ledgerRunEntry": setup["run"] == true ? "present" : "missing",
                "failedStep": failure?.text("step") ?? unavailable,
            ] as X1Object
        let samples = events.filter { $0.kind == "sample" }
        let watch = samples.map { event -> X1Object in
            var row: X1Object = [
                "at": event.at, "headMatchesRun": event["head"], "rootMatches": event["root"], "clean": event["clean"],
                "settingMatches": event["setting"], "changed": event["valid"] != "true",
            ]
            for file in X1TestPlanWatch.files { row[URL(fileURLWithPath: file).lastPathComponent] = event[file] }
            return row
        }
        let generated = events.first { $0.kind == "generation" }
        var checkout: X1Object = [
            "commitSource": run.x1 == nil ? unavailable : "head", "testPlanWatch": watch,
            "everDisqualified": samples.contains { $0["valid"] != "true" },
            "cleanAtRunCreation": samples.first?["clean"] ?? unavailable,
            "initialHeadMatchesRun": samples.first?["head"] ?? unavailable,
            "headAtExport": samples.last?["head"] ?? unavailable,
            "cleanAtExport": samples.last?["clean"] ?? unavailable, "rootMatches": samples.last?["root"] ?? unavailable,
            "observationsComplete": !samples.isEmpty
                && samples.allSatisfy { !$0.values.values.contains("unavailable") },
        ]
        if let generated {
            checkout["generation"] = [
                "at": generated.at, "clean": generated["clean"],
                "planHashesMatchRun": generated["clean"] == "true" ? "matches" : unavailable,
                "xcodegenVersion": mapper.protected(generated["version"], register: tokens),
            ]
        } else {
            checkout["generation"] = unavailable
        }
        x1["checkout"] = checkout
        let repaired = events.contains { $0.kind == "repair" }
        let history = events.filter { ["repair", "reservation", "publication"].contains($0.kind) }.map { e in
            [
                "at": e.at, "declaration": e.kind == "repair" ? "repaired" : "not-repaired", "source": e.kind,
                "observed": e["observed"],
            ]
        }
        x1["testPlans"] =
            [
                "repairDisposition": repaired ? "repaired" : set == nil ? unavailable : "not-repaired",
                "artifactLimitation": "Artifact comparisons do not establish all plan options between samples.",
                "everRepaired": repaired, "history": history,
            ] as X1Object
        x1["historyUnavailable"] = unavailableHistory
        x1["tryLedger"] = ledger.map { row -> X1Object in
            var copy = row
            if let v = copy["commit"] as? String, v != run.commit && v != unavailable {
                copy["commit"] = mapper.alias("commit", v)
            }
            return copy
        }
        x1["otherTries"] = others.map { item -> X1Object in
            var copy = item
            if let device {
                copy["builds"] = (copy["builds"] as? [[String: String]])?.filter { $0["device"] == device }
                copy["devices"] = item.object("devices").filter { $0.key == device }
                copy["uncreditedRecords"] = nil
                copy["fetch"] = nil
            }
            return copy
        }
        var n1 = value.object("n1")
        let intervals = Dictionary(grouping: credit.observations) { $0.attempt }
        let observations = credit.observations.filter { device == nil || $0.device == device }
        let allowed = Set(
            credit.sessions.filter { device == nil || $0.devices.components(separatedBy: ",").contains(device ?? "") }
                .map(\.nonce))
        n1["conditions"] = observations.filter { $0.check == "round-condition" }.map { e -> X1Object in
            let rc = e.data.object("roundCondition")
            let options = VerifyPairSession.conditions + ["unknown", "other"]
            var row: X1Object = [
                "device": e.device, "attempt": e.attempt, "round": e.round,
                "confirmed": e.confirmed(intervals[e.attempt] ?? []),
                "transitions": (rc["transitions"] as? [String])?.count ?? 0,
            ]
            for key in ["opening", "closing"] { row[key] = options.contains(rc.text(key)) ? rc.text(key) : unavailable }
            row["expected"] = options.contains(e.origin.text("condition")) ? e.origin.text("condition") : unavailable
            row["gap"] = ["kill", "wifi-toggle", "cleanup-b"].contains(rc.text("gap")) ? rc.text("gap") : unavailable
            return row
        }
        n1["connections"] = observations.filter { $0.check == "session" || $0.data["listener"] != nil }.map {
            e -> X1Object in
            var row: X1Object = [
                "device": e.device, "nonce": e.attempt, "connectionID": e.connection,
                "ready": e.session["readyLatchedAt"] != nil, "peerFrame": e.session["peerFrameAt"] != nil,
                "authenticated": e.session.yes("authenticated"),
            ]
            row["tlsStatus"] = e.session["tlsStatus"] as? Int
            row["suite"] = e.session["cipherSuiteRaw"] as? Int
            row["sessionCode"] = e.code
            let l = e.data.object("listener")
            if !l.isEmpty {
                row["listenerGeneration"] = l.text("generation")
                row["candidates"] = l.number("candidates")
                row["callbacks"] = l.number("callbacks")
                if [
                    "bound", "unbound", "stale", "ambiguous", "retired", "started", "competing", "admitted", "created",
                    "ended",
                ].contains(l.text("classification")) {
                    row["binding"] = l.text("classification")
                }
            }
            return row
        }
        if let device, let platform {
            x1["devices"] = value.object("devices").filter { $0.key == device }
            n1["trials"] = n1.object("trials").filter { $0.key == device }
            var probe = n1.object("probeA")
            probe["counts"] = (probe["counts"] as? [X1Object])?.filter { $0.text("device") == device }
            n1["probeA"] = probe
            var designs = n1.object("designs")
            for design in ["A", "B"] {
                var facts = designs.object(design)
                var cells = facts.object("cells")
                for key in cells.keys {
                    var cell = cells.object(key)
                    if !cell.text("devices").components(separatedBy: ",").contains(device) {
                        cells.removeValue(forKey: key)
                        continue
                    }
                    cell["roles"] = cell.object("roles").filter { ($0.value as? X1Object)?.text("device") == device }
                    cell["failures"] = (cell["failures"] as? [[String: String]])?.filter { $0["device"] == device }
                    cells[key] = cell
                }
                facts["cells"] = cells
                designs[design] = facts
            }
            n1["designs"] = designs
            var e1 = x1.object("e1")
            var cases = e1.object("cases")
            for key in cases.keys {
                var item = cases.object(key)
                item["platforms"] = item.object("platforms").filter { $0.key == platform }
                cases[key] = item
            }
            e1["cases"] = cases
            x1["e1"] = e1
        }
        x1["n1"] = n1
        let aliases = [
            "run": "run", "supersededNonces": "nonce", "trialID": "trial", "exerciseID": "exercise",
            "executionID": "execution", "nonce": "nonce", "harnessNonce": "nonce", "attempt": "attempt",
            "baseline": "session", "successor": "session", "sessionCode": "session", "timedSessions": "session",
            "timedSessionCode": "session", "sessionCodes": "session", "deviceID": "device", "peerDeviceIDs": "device",
            "connectionID": "conn", "connections": "conn", "invocation": "invocation", "bundle": "bundle",
            "resolvedBy": "bundle", "buildAction": "action", "fingerprint": "product",
            "listenerGeneration": "generation",
        ]
        var cache = [String: String]()
        func cleanText(_ value: String) -> String {
            if value.isEmpty { return "" }
            if let v = cache[value] { return v }
            let result = mapper.protected(value, register: tokens)
            cache[value] = result
            return result
        }
        func scrub(_ value: Any, _ name: String) -> Any {
            if let dict = value as? X1Object {
                var result = X1Object()
                for key in dict.keys.sorted() {
                    if let child = dict[key] { result[key] = scrub(child, key) }
                }
                if let text = dict["observed"] as? String {
                    let clean = cleanText(text)
                    result["observed"] = String(clean.prefix(280))
                    result["truncated"] = clean.count > 280
                }
                return result
            }
            if let list = value as? [Any] { return list.map { scrub($0, name) } }
            guard let s = value as? String, !s.isEmpty else { return value }
            if name == "attempt" && s == "current installation and issued attempt required" { return s }
            if let kind = aliases[name], s != unavailable {
                if kind == "nonce" && !allowed.contains(s) { return "out of scope" }
                return mapper.alias(kind == "attempt" && allowed.contains(s) ? "nonce" : kind, s)
            }
            if ["reason", "observed"].contains(name) { return String(cleanText(s).prefix(280)) }
            return value
        }
        let results = credit.results.filter { platform == nil || $0.platform == platform }.map { r -> X1Object in
            var item: X1Object = [
                "runID": run.id.text, "caseID": r.caseID, "commit": r.commit == run.commit ? run.commit : "different",
                "platform": X1InstallationQualification.platforms.values.contains(r.platform)
                    ? r.platform : unavailable, "status": r.status.rawValue, "executor": r.executor.rawValue,
                "requiredResultLevel": r.requiredResultLevel.rawValue,
            ]
            if let design = r.design, ["A", "B"].contains(design) { item["design"] = design }
            item["harnessVersion"] = run.harnessVersion
            item["providerInterface"] = unavailable
            item["configuration"] =
                ["digest": mapper.digest(r.configuration.digest), "fields": [String: String]()] as X1Object
            item["assumptions"] = [String]()
            item["requiredEvidence"] = r.requiredEvidence.map(cleanText)
            for (key, value) in [
                "deviceModel": r.deviceModel, "osVersion": r.osVersion, "xcodeVersion": r.xcodeVersion,
                "expectedResult": r.expectedResult, "observedResult": r.observedResult, "cause": r.cause,
            ] {
                item[key] = value.isEmpty ? unavailable : String(cleanText(value).prefix(280))
            }
            item["resultLevel"] = r.resultLevel?.rawValue
            item["times"] =
                [
                    "wallClockStart": cleanText(r.times.wallClockStart),
                    "wallClockEnd": cleanText(r.times.wallClockEnd),
                    "monotonicStartNanoseconds": r.times.monotonicStartNanoseconds,
                    "monotonicEndNanoseconds": r.times.monotonicEndNanoseconds,
                ] as X1Object
            item["actions"] = [String]()
            item["evidenceFiles"] = r.evidenceFiles.map { mapper.alias("evidence", $0) }
            item["attempt"] = r.attempt
            item["deviceID"] = r.deviceID
            if let p = r.pairSession {
                var pair: X1Object = ["harnessNonce": p.harnessNonce, "sessionCodes": p.sessionCodes]
                pair["baseCaseID"] = String(r.caseID.prefix(while: { $0 != "@" }))
                pair["deviceID"] = p.deviceID
                pair["peerDeviceIDs"] = p.peerDeviceIDs
                pair["timedSessionCode"] = p.timedSessionCode
                pair["role"] = VerifyPairRole(rawValue: p.role)?.rawValue
                pair["condition"] = VerifyPairSession.conditions.contains(p.condition) ? p.condition : unavailable
                pair["devices"] = VerifyPairSession.deviceChoices.contains(p.devices) ? p.devices : unavailable
                item["pairSession"] = pair
            }
            item["checks"] = r.checks.map { c -> X1Object in
                var check: X1Object = [
                    "id": cleanText(c.id), "status": c.status.rawValue, "evidenceEntries": c.evidenceEntries,
                    "observed": c.observed,
                ]
                if let decision = c.decidedBy {
                    check["decidedBy"] = ["at": decision.at, "status": cleanText(decision.status)] as X1Object
                }
                if let ignored = c.ignored {
                    var counts = [String: Int]()
                    for (key, count) in ignored { counts[cleanText(key), default: 0] += count }
                    check["ignored"] = counts
                }
                return check
            }
            return item
        }
        return [
            "format": "lisa-verify-redacted-export", "version": 2, "run": run.id.text, "mode": run.mode.rawValue,
            "commit": run.commit, "harnessVersion": run.harnessVersion, "results": scrub(results, "results"),
            "actions": [], "x1": scrub(x1, "x1"),
        ]
    }
}
