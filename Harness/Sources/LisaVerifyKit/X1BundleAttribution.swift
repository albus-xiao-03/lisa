import Foundation

/// Immutable action intents, bundle versions and incident chronology. All mutations are made under the run lock.
public enum X1BundleAttribution {
    public typealias Reader = (URL) -> VerifyXcresultSummary

    public static func pending(_ events: [X1Event], device: String, action: String) -> X1Event? {
        VerifyAppleEvidence.pending(events, device: device, action: action)
    }

    private static func inventory(_ build: X1Event, monitored: [String] = []) throws -> [String: String] {
        let app = URL(fileURLWithPath: build["app"])
        let root = app.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let dd = URL(fileURLWithPath: build["dd"])
        let folder = dd.deletingLastPathComponent()
        guard root.path == dd.path || root.deletingLastPathComponent().path == dd.path,
            try VerifyAppleEvidence.folderID(folder) == build["folderID"]
        else { throw VerifyError.store("changed device binding") }
        var unavailable = [String]()
        var versions = try X1ResultInventory.collect(folder, preparing: false) { path, issue in
            let affected = monitored.filter { $0 == path || $0.hasPrefix(path + "/") }
            guard !affected.isEmpty else { throw issue }
            if issue == .unreadable { unavailable += affected }
        }
        // Never turn a transient inability to inspect the source into a permanent disappearance.
        for path in unavailable { versions[path] = "unavailable" }
        return versions
    }

    public static func auditCopies(_ run: VerifyRun, store: VerifyRunStore, read: Reader) throws {
        try X1ResultCopy.audit(run, store: store, read: read)
    }

    public static func copyMessage(_ events: [X1Event], device: String) throws -> String? {
        let here = events.filter { $0.device == device }
        let items = try X1ResultCopy.statuses(here)
        let copies = items.map(\.copy)
        guard !copies.isEmpty else { return nil }
        let sources = Set(copies.map(\.source)).sorted().joined(separator: ", ")
        let noun = copies.count == 1 ? "copy" : "copies"
        if items.contains(where: { $0.state != "verified" }) {
            let detail = items.map { "\($0.copy.source) \($0.state) (\($0.reason))" }.joined(separator: ", ")
            let advice =
                items.contains(where: { $0.state == "invalid" })
                ? "Permanent block. Preserve diagnostics and start a fresh try."
                : X1ResultCopy.blocked(here) ? "Stop. Restore access and run report." : "Copy integrity clear."
            return
                "\(device) · \(copies.count) historical \(noun) · \(detail). No additional action or credit. \(advice)"
        }
        return
            "Verified \(copies.count) pre-existing result \(noun) from \(sources). No \(device) action or verification credit attributed to \(copies.count == 1 ? "this copy" : "these copies")."
    }

    @discardableResult
    public static func checkpoint(
        _ run: VerifyRun, store: VerifyRunStore, device: String, action: String,
        cli: [String: String] = [:], read: Reader = { _ in .init() }
    ) throws -> String {
        try X1RunSetup.bind(run, store: store)
        guard let target = X1LaunchTarget(rawValue: device), ["build", "test"].contains(action) else {
            throw VerifyError.invalidInput("invalid action")
        }
        let folder = try X1RunSetup.deviceFolder(run, device: device)
        try auditCopies(run, store: store, read: read)
        let events = try store.events(run)
        func requireIntegrity(_ history: [X1Event]) throws {
            if let failure = X1ResultCopy.blocker(history) {
                let explanation = try copyMessage(history, device: failure.device) ?? "Preserve diagnostics."
                throw VerifyError.store("result integrity unresolved. No checkpoint issued. " + explanation)
            }
        }
        try requireIntegrity(events)
        guard pending(events, device: device, action: action) == nil else {
            throw VerifyError.store("another action is pending")
        }
        guard cli["copies"] == nil, cli.isEmpty || action == "test" else { throw VerifyError.store("invalid intent") }
        var values = cli
        values["action"] = action
        values["state"] = "open"
        values["source"] = cli.isEmpty ? "window" : "x1-cli"
        values["folderID"] = try VerifyAppleEvidence.folderID(folder)
        if action == "build" {
            try VerifyAppleEvidence.requireUnused(events, target: target)
            guard let prepared = events.last(where: { $0.device == device && $0.kind == "prepared" }),
                prepared["folderID"] == values["folderID"]
            else { throw VerifyError.store("prepare this window device first") }
            guard !events.contains(where: { $0.device == device && ["receipt", "checkpoint"].contains($0.kind) })
            else { throw VerifyError.store("existing action or reservation") }
            do {
                try X1ResultCopy.admit(run, events: events, device: device, folder: folder, values: &values, read: read)
            } catch let issue as X1ResultInventory.Issue {
                throw VerifyError.store(
                    issue.rawValue + ". No checkpoint issued. Preserve diagnostics and start a fresh try")
            }
        } else {
            let build = try VerifyAppleEvidence.accepted(events, device: device)
            let before = try inventory(build)
            values["before"] = String(decoding: try JSONEncoder().encode(before), as: UTF8.self)
            values["buildAction"] = build["buildAction"]
            let prior = X1InstallationQualification.token(events, device: device)
            let rotate =
                target != .mac
                && events.contains { $0.device == device && $0.kind == "installed" && $0["token"] == prior }
            values["token"] = try X1InstallationQualification.issue(run, store: store, device: device, replace: rotate)
        }
        try X1ResultCopy.audit(run, store: store, filesystemOnly: true)
        try requireIntegrity(store.events(run))
        let item = X1Event("checkpoint", device: device, values)
        try store.append(item, to: run)
        return item.id
    }

    private static func content(_ version: String) -> String {
        String(version.split(separator: "|").last ?? "")
    }

    private static func discover(
        _ run: VerifyRun, store: VerifyRunStore, target: X1LaunchTarget,
        build: X1Event, read: Reader
    ) throws -> [String: String] {
        let device = target.rawValue
        let events = try store.events(run)
        let here = events.filter { $0.device == device }
        let monitored =
            X1ResultCopy.blocked(events) ? try X1ResultCopy.recorded(events).flatMap { [$0.path, $0.original] } : []
        let copies = try X1ResultCopy.statuses(here)
        let old = here.filter { $0.kind == "discovery" }
        let current = try inventory(build, monitored: monitored)
        for path in Set(old.map { $0["path"] }).union(current.keys).sorted() {
            let prior = old.last(where: { $0["path"] == path })
            let inaccessible = current[path] == "unavailable"
            let version = inaccessible ? prior?["version"] ?? "unavailable" : current[path] ?? "absent"
            // Preserve the before-test inventory, but never evaluate an admitted version as a local action.
            let historical = copies.first { $0.copy.path == path }
            if let historical, inaccessible || (!historical.retired && historical.copy.version == version) {
                continue
            }
            let key = content(version)
            var facts = [String: String]()
            if inaccessible {
                facts = ["outcome": "unresolved-tooling", "reason": "unreadable result", "tooling": "true"]
            } else if version == "absent" {
                facts = ["outcome": "unresolved-tooling", "reason": "artifact disappeared", "tooling": "false"]
            } else {
                facts = read(URL(fileURLWithPath: path)).evaluate(target, build: build, commit: run.commit)
            }
            facts["version"] = version
            facts["digest"] = key
            facts["path"] = path
            // Read any real reappearance, including an apparent restoration of the old inode.
            if historical?.retired == true { facts["replaced"] = "true" }
            if let prior,
                version == "absent"
                    || prior["version"].split(separator: "|").first != version.split(separator: "|").first
            {
                facts["replaced"] = "true"
            }
            let state = VerifyAppleEvidence.digest(try VerifyRunStore.encoder().encode(facts))
            if prior?["state"] == state { continue }
            facts["state"] = state
            facts["firstFoundAt"] = prior?["firstFoundAt"] ?? VerifyClock.wallClock()
            try store.append(X1Event("discovery", device: device, facts), to: run)
        }
        guard try inventory(build, monitored: monitored) == current else {
            throw VerifyError.store("result changed during scan")
        }
        return current
    }

    public static func scan(_ run: VerifyRun, store: VerifyRunStore, read: Reader) throws {
        try X1ResultCopy.audit(run, store: store, filesystemOnly: true)
        for t in X1LaunchTarget.allCases {
            guard let build = try? VerifyAppleEvidence.accepted(store.events(run), device: t.rawValue, ready: false)
            else { continue }
            do {
                _ = try discover(run, store: store, target: t, build: build, read: read)
            } catch {
                // Only a lost bound device folder can prevent its whole inventory being read.
                try auditCopies(run, store: store, read: read)
                let events = try store.events(run)
                guard X1ResultCopy.blocked(events),
                    try X1ResultCopy.recorded(events).contains(where: {
                        $0.source == t.rawValue || $0.path.hasPrefix(build["dd"] + "/")
                    }),
                    (try? VerifyAppleEvidence.folderID(URL(fileURLWithPath: build["dd"]).deletingLastPathComponent()))
                        != build["folderID"]
                else { throw error }
            }
        }
        try auditCopies(run, store: store, read: read)
    }

    private static func unread(_ events: [X1Event]) -> [X1Event] {
        let versions = Dictionary(grouping: events.filter { $0.kind == "discovery" }, by: { $0["path"] })
        let records = events.filter { $0.kind == "smoke" }
        // A known adverse observation survives even if the artifact changes again
        // after discovery but before the owner invokes ingestion.
        let relevant = versions.values.flatMap { history in
            history.filter { row in
                row.id == history.last?.id || row["replaced"] == "true"
                    || ["failed", "crashed", "mismatch"].contains(row["outcome"])
            }
        }
        return relevant.filter { d in
            if records.contains(where: { $0["discovery"] == d.id }) { return false }
            return d["replaced"] == "true" || d["actionID"].isEmpty
                || !records.contains {
                    $0["actionID"] == d["actionID"] && $0["digest"] == d["digest"] && $0["path"] != d["path"]
                        && $0["outcome"] == d["outcome"]
                }
        }.sorted { ($0["startedAt"], $0["path"]) < ($1["startedAt"], $1["path"]) }
    }

    public enum Request {
        case all
        case one(String)
        case absent(String)
        case reconcile(String, String)
        case cli(X1Event, String, Int?)
    }

    public static func ingest(
        _ run: VerifyRun, store: VerifyRunStore, target: X1LaunchTarget,
        request: Request, read: Reader
    ) throws -> [X1Event] {
        let device = target.rawValue
        try auditCopies(run, store: store, read: read)
        let all = try store.events(run)
        let build = try VerifyAppleEvidence.accepted(all, device: device)
        if case .one(let path) = request {
            if try X1ResultCopy.recorded(all.filter { $0.device == device }).contains(where: { $0.path == path }) {
                throw VerifyError.invalidInput("already inventoried historical copy. No checkpoint consumed")
            }
            guard try inventory(build)[path] != nil else { throw VerifyError.invalidInput("unrelated bundle") }
        }
        let inventoryNow = try discover(run, store: store, target: target, build: build, read: read)
        try X1ResultCopy.audit(run, store: store, filesystemOnly: true)
        let events = try store.events(run).filter { $0.device == device }
        let pending = pending(events, device: device, action: "test")
        let before =
            try pending.map { try JSONDecoder().decode([String: String].self, from: Data($0["before"].utf8)) } ?? [:]
        let added = Set(inventoryNow.keys).subtracting(before.keys)
        let copies = try X1ResultCopy.statuses(events)
        let stable =
            !X1ResultCopy.blocked(events) && !copies.contains { added.contains($0.copy.path) }
            && before.allSatisfy { path, version in
                if let current = inventoryNow[path] { return current == version }
                return copies.contains {
                    $0.state == "retired" && $0.copy.path == path && $0.copy.version == version
                }
            }
        let records = events.filter { $0.kind == "smoke" }
        let intents = events.filter { $0.kind == "checkpoint" && $0["action"] == "test" }
        let window = pending?["source"] == "window" ? pending : nil
        var candidates = unread(events)
        var output = [X1Event]()
        let now = VerifyClock.wallClock()
        func emit(_ facts: [String: String]) throws {
            var copy = facts
            copy["buildAction"] = build["buildAction"]
            let item = X1Event("smoke", device: device, copy)
            try store.append(item, to: run)
            output.append(item)
        }
        func association(_ path: String) -> X1Event? {
            intents.first { intent in
                intent["path"] == path
                    || records.contains(where: { item in item["path"] == path && item["checkpoint"] == intent.id })
            }
        }
        func confirm(_ field: String, _ note: String, _ intent: X1Event, _ facts: [String: String]) throws {
            guard (1...500).contains(note.trimmingCharacters(in: .whitespacesAndNewlines).count), note.count <= 500
            else {
                throw VerifyError.invalidInput("provide a short redacted termination observation")
            }
            var row = facts
            row["checkpoint"] = intent.id
            row["referenceKind"] = field
            row["referenceTime"] = now
            row[field] = now
            row["observed"] = note
            try emit(row)
        }
        switch request {
        case .absent(let note):
            guard let window, stable, added.isEmpty, candidates.isEmpty else {
                throw VerifyError.store("absence requires a pending window test and no output")
            }
            try confirm(
                "reportedAt", note, window,
                [
                    "outcome": "unresolved-tooling", "reason": "no bundle", "tooling": "true",
                    "attribution": "owner-observed", "plan": "unavailable",
                ])
            return output
        case .reconcile(let id, let note):
            guard let window, window.id == id, stable, added.count == 1, let path = added.first,
                association(path) == nil,
                let incident = records.last(where: { $0["path"] == path }), incident["outcome"] == "unresolved-tooling",
                incident["version"] == inventoryNow[path], incident["tooling"] == "true",
                incident["mismatches"].isEmpty,
                incident["startedAt"].isEmpty || incident["startedAt"] >= window.at,
                !records.contains(where: {
                    $0["attribution"] == "owner-observed"
                        || $0["actionID"] == incident["actionID"] && !$0["actionID"].isEmpty && $0["path"] != path
                }),
                candidates.isEmpty
            else { throw VerifyError.store("cannot safely reconcile this output. Keep diagnostics and start fresh") }
            var facts = incident.values
            facts["incident"] = incident.id
            facts["reason"] = "test reconciled, later pass required unless original fully adjudicated"
            try confirm("recoveryAt", note, window, facts)
            return output
        case .one(let path):
            candidates = candidates.filter { $0["path"] == path }
            guard !candidates.isEmpty else { throw VerifyError.invalidInput("already recorded") }
        case .cli(let intent, let time, let exit):
            guard intent.id == pending?.id, intent["source"] == "x1-cli" else {
                throw VerifyError.store("unrelated test intent")
            }
            let path = intent["path"]
            let discovered = candidates.first(where: { $0["path"] == path })
            var facts =
                discovered?.values ?? [
                    "outcome": "unresolved-tooling", "reason": "no readable result", "tooling": "true",
                    "plan": "unavailable",
                ]
            facts["path"] = path
            facts["discovery"] = discovered?.id
            facts["checkpoint"] = intent.id
            facts["command"] = intent["command"]
            facts["exitStatus"] = exit.map(String.init)
            facts["bundleState"] = discovered == nil ? "absent" : facts["tooling"] == "true" ? "unreadable" : "present"
            if facts["outcome"] == "unresolved-tooling" {
                let field = exit == nil ? "recoveryAt" : "invocationEndedAt"
                facts[field] = time
                facts["referenceKind"] = field
                facts["referenceTime"] = time
                facts["attribution"] = "x1-cli"
            }
            try emit(facts)
            return output
        case .all: break
        }

        // Keep a lone new pass discoverable until the original can be verified. Never defer adverse evidence.
        if window != nil, X1ResultCopy.blocker(events)?["state"] == "unavailable",
            candidates.count == 1, let candidate = candidates.first, candidate["outcome"] == "passed",
            added.count == 1, added.contains(candidate["path"]), association(candidate["path"]) == nil
        {
            throw VerifyError.store(
                "historical evidence unavailable. Checkpoint remains open. Restore access, run report and repeat ingestion only"
            )
        }
        for d in candidates {
            var facts = d.values
            let path = d["path"]
            let previous = records.filter { $0["path"] == path }
            let known = association(path)
            let reliable = !d["startedAt"].isEmpty && !d["actionID"].isEmpty
            let unique = !records.contains { $0["actionID"] == d["actionID"] && $0["path"] != path }
            var matched = known
            if let window, known == nil, stable, added.count == 1, added.contains(path), reliable,
                unique, d["startedAt"] >= window.at, d["replaced"] != "true"
            {
                matched = window
            }
            if let known, known.id == pending?.id && known["source"] == "x1-cli" {
                throw VerifyError.store("pending CLI test needs explicit --tests-only recovery")
            }
            if let matched {
                facts["checkpoint"] = matched.id
                if (!d["startedAt"].isEmpty && d["startedAt"] < matched.at) || d["replaced"] == "true"
                    || (!d["actionID"].isEmpty
                        && previous.contains(where: { !$0["actionID"].isEmpty && $0["actionID"] != d["actionID"] }))
                {
                    facts["association"] = "contrary"
                }
                if let prior = previous.last(where: { !$0["referenceTime"].isEmpty }) {
                    facts["referenceKind"] = prior["referenceKind"]
                    facts["referenceTime"] = prior["referenceTime"]
                    facts["incident"] = prior.id
                } else if reliable && d["outcome"] == "unresolved-tooling" {
                    facts["referenceKind"] = "startedAt"
                    facts["referenceTime"] = d["startedAt"]
                }
            }
            facts["discovery"] = d.id
            try emit(facts)
        }
        return output
    }

    public static func summary(events: [X1Event], device: String, qualified: Bool) -> (
        verdict: String, unread: Int, resolvedBy: [String: String], open: Bool
    ) {
        let here = events.filter { $0.device == device }
        let rows = here.filter { $0.kind == "smoke" }
        let count = Set(unread(here).map { $0["path"] }).count
        let valid = rows.filter {
            $0["outcome"] == "passed" && $0["attribution"] == "app-build" && $0["plan"] == "matches"
                && !$0["actionID"].isEmpty && !$0["startedAt"].isEmpty && $0["association"] != "contrary"
        }
        .sorted { ($0["startedAt"], $0["actionID"]) < ($1["startedAt"], $1["actionID"]) }
        var links = [String: String]()
        var open = pending(here, device: device, action: "test") != nil || X1ResultCopy.blocked(here)
        // A previously ended launch cannot resolve a later intent, even after a clock jump.
        let intents = here.filter { $0.kind == "checkpoint" && $0["action"] == "test" }.map(\.id)
        func ordered(_ earlier: X1Event, _ later: X1Event) -> Bool {
            guard let i = intents.firstIndex(of: earlier["checkpoint"]),
                let j = intents.firstIndex(of: later["checkpoint"])
            else { return intents.isEmpty }
            return i < j
        }
        for (index, row) in rows.enumerated() {
            let related = rows.filter { candidate in
                guard candidate["buildAction"] == row["buildAction"] else { return false }
                if !row["checkpoint"].isEmpty { return candidate["checkpoint"] == row["checkpoint"] }
                return row.id == candidate.id || (!row["path"].isEmpty && candidate["path"] == row["path"])
            }
            if !related.contains(where: { !$0["checkpoint"].isEmpty }) || row["association"] == "contrary"
                || row["replaced"] == "true"
            {
                open = true
            }
            guard row["outcome"] == "unresolved-tooling" else { continue }
            if rows.dropFirst(index + 1).contains(where: { successor in
                related.contains(where: { $0.id == successor.id }) && successor["outcome"] == "passed"
                    && !successor["checkpoint"].isEmpty && successor["association"] != "contrary"
                    && (row["actionID"].isEmpty || row["actionID"] == successor["actionID"])
            }) {
                continue
            }
            let bound = related.last(where: { !$0["referenceTime"].isEmpty }) ?? row
            guard row["tooling"] == "true",
                ["recoveryAt", "reportedAt", "invocationEndedAt", "startedAt"].contains(bound["referenceKind"]),
                !bound["referenceTime"].isEmpty,
                let later = valid.first(where: {
                    $0["buildAction"] == row["buildAction"] && $0["startedAt"] > bound["referenceTime"]
                        && $0["actionID"] != row["actionID"] && ordered(bound, $0)
                        && ($0["checkpoint"].isEmpty || $0["checkpoint"] != bound["checkpoint"])
                })
            else {
                open = true
                continue
            }
            links[row.id] = later.id
        }
        let verdict: String
        if rows.contains(where: { ["crashed", "failed"].contains($0["outcome"]) }) {
            verdict = "FAIL"
        } else if rows.contains(where: { $0["outcome"] == "mismatch" || !$0["mismatches"].isEmpty }) {
            verdict = "evidence mismatch"
        } else if count > 0 {
            verdict = "unread test action"
        } else if open {
            verdict = "tooling failure, unresolved"
        } else if valid.isEmpty {
            verdict = "waiting"
        } else {
            verdict = qualified ? "PASS" : "pending qualification"
        }
        return (verdict, count, links, open)
    }
}
