import Foundation

/// D-78 amendments 3 and 5. A copy is part of the build intent, never another smoke action.
/// Source IDs refer to immutable rows in this run's apple-evidence journal.
struct X1ResultCopy: Codable {
    typealias Issue = X1ResultInventory.Issue
    typealias Reader = X1BundleAttribution.Reader

    let runID, invocation, commit: String
    let source, buildID, discoveryID, smokeID, testID, actionID: String
    let original, originalVersion, path, version: String

    // Optional only for decoding historical admissions. Unpinned copies cannot retire.
    let originalPin, copyPin: X1ResultInventory.Pin?

    static func recorded(_ events: [X1Event]) throws -> [Self] {
        try events.filter { $0.kind == "checkpoint" && !$0["copies"].isEmpty }.flatMap {
            try JSONDecoder().decode([Self].self, from: Data($0["copies"].utf8))
        }
    }

    private static func location(_ run: VerifyRun, device: String, folderID: String, path: String, cli: Bool)
        throws -> URL
    {
        guard let folder = try? X1RunSetup.deviceFolder(run, device: device),
            (try? VerifyAppleEvidence.folderID(folder)) == folderID,
            path.hasPrefix(folder.path + "/"), path.hasSuffix(".xcresult")
        else { throw Issue.unsafe }
        let parts = path.dropFirst(folder.path.count + 1).components(separatedBy: "/")
        guard !parts.contains(where: { ["", ".", ".."].contains($0) }),
            (parts.first == "dd" && [4, 5].contains(parts.count) && parts.dropLast().suffix(2) == ["Logs", "Test"])
                || (cli && parts.count == 2 && parts.first == "results")
        else { throw Issue.unsafe }
        return URL(fileURLWithPath: path)
    }

    /// Check the entire chain, including contradictions learned after admission.
    private func evidence(
        _ run: VerifyRun, events: [X1Event], device: String, folderID: String, absent: Bool = false, read: Reader
    ) throws {
        guard let x = run.x1, runID == run.id.text, commit == run.commit, invocation == x.invocation,
            source != device, let target = X1LaunchTarget(rawValue: source),
            let build = try? VerifyAppleEvidence.accepted(events, device: source, ready: false), build.id == buildID,
            build["dd"] == x.folder + "/" + source + "/dd",
            let b = events.firstIndex(where: { $0.id == buildID }),
            let t = events.firstIndex(where: { $0.id == testID }),
            let d = events.firstIndex(where: { $0.id == discoveryID }),
            let s = events.firstIndex(where: { $0.id == smokeID }), b < t, t < d, d < s,
            let reservation = events[..<b].first(where: { $0.id == build["checkpoint"] }),
            reservation.device == source, reservation["folderID"] == build["folderID"],
            (reservation.kind == "checkpoint" && reservation["action"] == "build")
                || (reservation.kind == "receipt" && reservation["state"] == "finalized"),
            events[b..<t].last(where: { $0.device == source && $0.kind == "preflight" })?["status"] == "ready"
        else { throw Issue.conflict }
        let test = events[t]
        let discovery = events[d]
        let smoke = events[s]
        guard test.kind == "checkpoint", test.device == source, test["action"] == "test", test["state"] == "open",
            test["folderID"] == build["folderID"], test["buildAction"] == build["buildAction"],
            test["path"].isEmpty || test["path"] == original,
            discovery.kind == "discovery", smoke.kind == "smoke", smoke["checkpoint"] == testID,
            smoke["buildAction"] == build["buildAction"], smoke["path"] == original,
            smoke["actionID"] == actionID, discovery["actionID"] == actionID,
            discovery["path"] == original, discovery["digest"] == smoke["digest"],
            discovery["version"] == originalVersion, smoke["version"] == originalVersion,
            smoke["outcome"] == "passed", discovery["outcome"] == "passed",
            smoke["discovery"] == discoveryID, !actionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            smoke["startedAt"] >= test.at, originalVersion != version,
            originalVersion.hasSuffix("|" + smoke["digest"]), version.hasSuffix("|" + smoke["digest"])
        else { throw Issue.conflict }
        for row in events where row.kind == "smoke" || row.kind == "discovery" {
            guard row["path"] == original || row["actionID"] == actionID || row["checkpoint"] == testID else {
                continue
            }
            // An S8 discovery-only mirror at the source is not a competing smoke owner.
            if row.kind == "discovery", row.device == source, row["path"] != original,
                row["digest"] == smoke["digest"], row["outcome"] == "passed", row["replaced"] != "true"
            {
                continue
            }
            guard row.device == source, row["exitStatus"].isEmpty || row["exitStatus"] == "0", row["path"] == original,
                row["version"] == originalVersion,
                row["actionID"].isEmpty || row["actionID"] == actionID,
                row["association"] != "contrary", row["replaced"] != "true", row["mismatches"].isEmpty,
                row.kind != "smoke" || row["checkpoint"] == testID,
                row["outcome"] == "passed" || (row["outcome"] == "unresolved-tooling" && row["tooling"] == "true")
            else { throw Issue.conflict }
        }
        let src = try Self.location(run, device: source, folderID: build["folderID"], path: original, cli: true)
        let dst = try Self.location(run, device: device, folderID: folderID, path: path, cli: false)
        var incomplete = false
        for (url, expected) in [(src, originalVersion), (dst, version)] {
            if absent && url == dst { continue }
            guard try X1ResultInventory.version(url) == expected else { throw Issue.changed }
            let facts = read(url).evaluate(target, build: build, commit: commit)
            if let observed = facts["actionID"], !observed.isEmpty, observed != actionID { throw Issue.conflict }
            if facts["outcome"] == "unresolved-tooling" {
                incomplete = true
                continue
            }
            guard facts["outcome"] == "passed", facts["readability"] == "readable",
                facts["attribution"] == "app-build", facts["actionID"] == actionID,
                facts.allSatisfy({ discovery[$0.key] == $0.value && smoke[$0.key] == $0.value })
            else { throw Issue.conflict }
        }
        if incomplete { throw Issue.unreadable }
    }

    /// Probe both physical trees even if one is temporarily inaccessible.
    private func inspect(_ root: String, retired: Bool) throws -> X1ResultInventory.Observation {
        var outage = false
        do {
            _ = try X1ResultInventory.observe(
                original, root: root, expected: originalVersion,
                pin: originalPin, original: true)
        } catch Issue.unreadable { outage = true }
        let current = try X1ResultInventory.observe(
            path, root: root, expected: version,
            pin: copyPin, original: false, retired: retired)
        if outage { throw Issue.unreadable }
        return current
    }

    static func admit(
        _ run: VerifyRun, events: [X1Event], device: String, folder: URL, values: inout [String: String],
        read: Reader
    ) throws {
        let before = try X1ResultInventory.collect(folder, preparing: true)
        var copies = [Self]()
        for path in before.keys.sorted() {
            guard let version = before[path], let digest = version.split(separator: "|").last else {
                throw Issue.unknown
            }
            let owners = events.filter { $0.kind == "smoke" && $0["digest"] == digest && $0["outcome"] == "passed" }
            guard let row = owners.last else { throw Issue.unknown }
            guard owners.allSatisfy({ $0["path"] == row["path"] && $0["checkpoint"] == row["checkpoint"] }),
                let x = run.x1, let build = try? VerifyAppleEvidence.accepted(events, device: row.device),
                let latest = events.last(where: { $0.kind == "discovery" && $0["path"] == row["path"] }),
                !copies.contains(where: { $0.version == version })
            else { throw Issue.conflict }
            guard latest["version"] == row["version"] else { throw Issue.changed }
            guard latest.id == row["discovery"] else { throw Issue.conflict }
            let copy = Self(
                runID: run.id.text, invocation: x.invocation, commit: run.commit,
                source: row.device, buildID: build.id, discoveryID: row["discovery"], smokeID: row.id,
                testID: row["checkpoint"], actionID: row["actionID"], original: row["path"],
                originalVersion: row["version"], path: path, version: version,
                originalPin: try X1ResultInventory.observe(
                    row["path"], root: x.folder, expected: row["version"],
                    pin: nil, original: true
                ).pin,
                copyPin: try X1ResultInventory.observe(
                    path, root: x.folder, expected: version,
                    pin: nil, original: false
                ).pin)
            try copy.evidence(run, events: events, device: device, folderID: values["folderID"] ?? "", read: read)
            copies.append(copy)
        }
        if !copies.isEmpty {
            values["copies"] = String(decoding: try VerifyRunStore.encoder().encode(copies), as: UTF8.self)
            values["classification"] = "verified pre-existing copies of recorded app-build actions"
        }
        for copy in copies {
            guard try copy.inspect(folder.deletingLastPathComponent().path, retired: false).absence == nil
            else { throw Issue.changed }
        }
        guard try X1ResultInventory.collect(folder, preparing: true) == before,
            try VerifyAppleEvidence.folderID(folder) == values["folderID"]
        else { throw Issue.changed }
    }

    static func blocker(_ events: [X1Event]) -> X1Event? {
        let changes = events.filter { $0.kind == "copy-integrity" }
        if let broken = changes.first(where: { $0["state"] == "invalid" }) { return broken }
        var checked = Set<String>()
        return changes.reversed().first {
            checked.insert($0["checkpoint"] + ":" + $0["index"]).inserted
                && !["verified", "retired"].contains($0["state"])
        }
    }

    static func blocked(_ events: [X1Event]) -> Bool { blocker(events) != nil }

    /// A transient outage cannot release a reserved location or supersede a permanent violation.
    struct Status {
        let intent: X1Event
        let index: String
        let copy: X1ResultCopy
        let retired: Bool
        let state, reason: String

        init(_ intent: X1Event, _ index: Int, _ copy: X1ResultCopy, _ events: [X1Event]) {
            self.intent = intent
            self.index = String(index)
            self.copy = copy
            let history = events.filter {
                $0.kind == "copy-integrity" && $0["checkpoint"] == intent.id && $0["index"] == String(index)
            }
            retired = history.contains { $0["state"] == "retired" }
            let latest = history.first { $0["state"] == "invalid" } ?? history.last
            state = latest?["state"] ?? "verified"
            if state == "retired" {
                reason = "copy absent, original and attribution verified"
            } else if state == "verified" {
                reason = "verified"
            } else {
                reason = Issue(rawValue: latest?["reason"] ?? "")?.rawValue ?? "integrity unresolved"
            }
        }

        private func validate(_ events: [X1Event]) throws {
            let device = intent.device
            let ids = [intent.id, copy.buildID, copy.testID, copy.discoveryID, copy.smokeID]
            guard X1LaunchTarget(rawValue: device) != nil, intent["source"] == "window",
                intent["action"] == "build", intent["state"] == "open",
                ids.allSatisfy({ id in !id.isEmpty && events.filter { $0.id == id }.count == 1 }),
                let position = events.firstIndex(where: { $0.id == intent.id }),
                events[..<position].contains(where: { $0.id == copy.smokeID }),
                events[..<position].last(where: { $0.kind == "prepared" && $0.device == device })?["folderID"]
                    == intent["folderID"],
                events.filter({ $0.device == device && $0.kind == "checkpoint" && $0["action"] == "build" }).count == 1,
                try recorded([intent]).filter({ $0.path == copy.path }).count == 1,
                !events.contains(where: { ($0.kind == "smoke" || $0.kind == "discovery") && $0["path"] == copy.path })
            else { throw Issue.conflict }
        }

        func verify(
            _ run: VerifyRun, store: VerifyRunStore, events: [X1Event], read: Reader,
            filesystemOnly: Bool
        ) throws -> String {
            guard let root = run.x1?.folder else { throw Issue.conflict }
            let before = try copy.inspect(root, retired: retired)
            let absent = before.absence != nil
            if filesystemOnly {
                if absent && !retired { throw Issue.pending }
                return state  // A filesystem observation alone cannot lift a hold.
            }
            try validate(events)
            var outage = false
            do {
                try copy.evidence(
                    run, events: events, device: intent.device, folderID: intent["folderID"],
                    absent: absent, read: read)
                if absent && state != "retired" {
                    guard copy.originalPin != nil, copy.copyPin != nil,
                        !events.contains(where: { $0.kind == "sample" && $0["valid"] != "true" })
                    else { throw Issue.conflict }
                    try X1RunSetup.bind(run, store: store)
                    guard try X1TestPlanWatch.sample(run, store: store) else { throw Issue.conflict }
                }
            } catch let issue as Issue where issue != .unreadable {
                throw issue
            } catch {
                outage = true
            }
            // Never let a tool outage hide a concurrent physical violation.
            let after = try copy.inspect(root, retired: retired)
            guard absent == (after.absence != nil) else { throw Issue.unstable }
            guard before == after else { throw Issue.unreadable }
            if outage { throw Issue.unreadable }
            return absent ? "retired" : "verified"
        }
    }

    static func statuses(_ events: [X1Event]) throws -> [Status] {
        try events.filter { $0.kind == "checkpoint" && !$0["copies"].isEmpty }.flatMap { intent in
            try recorded([intent]).enumerated().map { Status(intent, $0.offset, $0.element, events) }
        }
    }

    static func audit(
        _ run: VerifyRun, store: VerifyRunStore, read: Reader = { _ in .init() }, filesystemOnly: Bool = false
    ) throws {
        let events = try store.events(run)
        for item in try statuses(events) where item.state != "invalid" {
            var reason = "verified"
            let state: String
            do {
                state = try item.verify(run, store: store, events: events, read: read, filesystemOnly: filesystemOnly)
                if state == "retired" { reason = "copy absent, original and attribution verified" }
            } catch {
                let issue = error as? Issue ?? .unreadable
                reason = issue.rawValue
                state = issue == .unreadable || issue == .pending ? "unavailable" : "invalid"
            }
            if state == item.state { continue }
            let device = item.intent.device
            let phase =
                VerifyAppleEvidence.pending(events, device: device, action: "test") == nil
                ? "no outstanding test" : "test pending"
            try store.append(
                X1Event(
                    "copy-integrity", device: device,
                    [
                        "checkpoint": item.intent.id, "index": item.index, "state": state,
                        "reason": reason, "phase": phase, "audit": filesystemOnly ? "filesystem" : "full",
                    ]), to: run)
        }
    }
}
