import Foundation

/// D-78 amendment 3. A copy is part of the build intent, never another smoke action.
/// Source IDs refer to immutable rows in this run's apple-evidence journal.
struct X1ResultCopy: Codable {
    typealias Issue = X1ResultInventory.Issue
    typealias Reader = X1BundleAttribution.Reader

    let runID, invocation, commit: String
    let source, buildID, discoveryID, smokeID, testID, actionID: String
    let original, originalVersion, path, version: String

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
    private func evidence(_ run: VerifyRun, events: [X1Event], device: String, folderID: String, read: Reader) throws {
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

    private func stable() throws {
        var unreadable = false
        for (name, expected) in [(original, originalVersion), (path, version)] {
            do {
                guard try X1ResultInventory.version(URL(fileURLWithPath: name)) == expected else { throw Issue.changed }
            } catch Issue.unreadable { unreadable = true }
        }
        if unreadable { throw Issue.unreadable }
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
                originalVersion: row["version"], path: path, version: version)
            try copy.evidence(run, events: events, device: device, folderID: values["folderID"] ?? "", read: read)
            copies.append(copy)
        }
        if !copies.isEmpty {
            values["copies"] = String(decoding: try VerifyRunStore.encoder().encode(copies), as: UTF8.self)
            values["classification"] = "verified pre-existing copies of recorded app-build actions"
        }
        for copy in copies { try copy.stable() }
        guard try X1ResultInventory.collect(folder, preparing: true) == before,
            try VerifyAppleEvidence.folderID(folder) == values["folderID"]
        else { throw Issue.changed }
    }

    static func blocker(_ events: [X1Event]) -> X1Event? {
        let changes = events.filter { $0.kind == "copy-integrity" }
        if let broken = changes.first(where: { $0["state"] == "invalid" }) { return broken }
        var checked = Set<String>()
        return changes.reversed().first {
            checked.insert($0["checkpoint"] + ":" + $0["index"]).inserted && $0["state"] != "verified"
        }
    }

    static func blocked(_ events: [X1Event]) -> Bool { blocker(events) != nil }

    /// Record transitions only. A read outage can recover, a proven break cannot.
    static func audit(
        _ run: VerifyRun, store: VerifyRunStore, read: Reader = { _ in .init() }, filesystemOnly: Bool = false
    ) throws {
        let events = try store.events(run)
        for intent in events where intent.kind == "checkpoint" && !intent["copies"].isEmpty {
            for (index, copy) in try recorded([intent]).enumerated() {
                let prior = events.last {
                    $0.kind == "copy-integrity" && $0["checkpoint"] == intent.id && $0["index"] == String(index)
                }
                if prior?["state"] == "invalid" { continue }
                var issue: Issue?
                if !filesystemOnly {
                    do {
                        try copy.evidence(
                            run, events: events, device: intent.device, folderID: intent["folderID"], read: read)
                    } catch { issue = error as? Issue ?? .unreadable }
                }
                // A short-lived tool outage must not mask a changed or missing tree.
                if issue == nil || issue == .unreadable {
                    do { try copy.stable() } catch { issue = error as? Issue ?? .unreadable }
                }
                if filesystemOnly && issue == nil { continue }
                let state = issue == nil ? "verified" : issue == .unreadable ? "unavailable" : "invalid"
                if (prior?["state"] ?? "verified") == state { continue }
                try store.append(
                    X1Event(
                        "copy-integrity", device: intent.device,
                        [
                            "checkpoint": intent.id, "index": String(index), "state": state,
                            "reason": issue?.rawValue ?? "verified",
                        ]), to: run)
            }
        }
    }
}
