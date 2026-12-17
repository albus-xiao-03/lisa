import Foundation
import LisaCrypto

// `report <run-id>` (plan §10.8 "Results"): the owner-readable `summary.md` — per session and area, what passed,
// failed or waits, with causes and next steps. A paired case's device results are joined under the case and the
// session nonce.

/// Renders a run's summary.
public enum VerifyReport {
    public static func summary(run: VerifyRun, results: [VerifyResultRecord], cases: [VerifyCase]) -> String {
        var lines = [
            "# Lisa owner verification — \(run.id)", "",
            "Mode \(run.mode.rawValue); commit \(run.commit); harness \(run.harnessVersion); created \(run.createdAt).",
            "",
        ]
        let bySession = Dictionary(grouping: cases) { $0.session ?? "fixture" }
        for session in bySession.keys.sorted() {
            lines.append("## \(session)")
            lines.append("")
            lines.append("| Case | Title | Device results | Status | Cause |")
            lines.append("|---|---|---|---|---|")
            for verifyCase in bySession[session]!.sorted(by: { $0.id < $1.id }) {
                let mine = results.filter {
                    (try? VerifyCaseID.parseCorrelated($0.caseID))?.0 == verifyCase.id
                }
                let status = combinedStatus(mine, paired: verifyCase.paired)
                let devices =
                    mine.isEmpty
                    ? "—"
                    : mine.map { record in
                        let nonce = record.pairSession.map { " nonce \($0.harnessNonce)" } ?? ""
                        let design = record.design.map { " design \($0)" } ?? ""
                        return "\(record.caseID) \(record.platform)\(design)\(nonce): \(record.status.rawValue)"
                    }.joined(separator: "<br>")
                let cause =
                    mine.isEmpty
                    ? "waiting: \(verifyCase.executor.rawValue) has not run it"
                    : mine.filter { $0.status != .pass }.map(\.cause).joined(separator: "; ")
                lines.append(
                    "| \(verifyCase.id) | \(escape(verifyCase.title)) | \(escape(devices)) | \(status) | "
                        + "\(escape(cause.isEmpty ? "—" : cause)) |")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// PASS only if every result passed and, for a paired case, both roles reported under one nonce per design.
    static func combinedStatus(_ results: [VerifyResultRecord], paired: Bool) -> String {
        guard !results.isEmpty else { return "waiting" }
        if let failing = results.first(where: { $0.status != .pass }) { return failing.status.rawValue }
        guard paired else { return VerifyStatus.pass.rawValue }
        let byDesign = Dictionary(grouping: results) { $0.design ?? "" }
        for (_, records) in byDesign {
            let joined = Dictionary(grouping: records) { $0.pairSession?.harnessNonce ?? "" }
            let complete = joined.contains { nonce, group in
                !nonce.isEmpty && Set(group.compactMap { $0.pairSession?.role }) == ["sender", "receiver"]
            }
            if !complete { return "waiting (one device's result)" }
        }
        return VerifyStatus.pass.rawValue
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
    }
}

extension VerifyReport {
    public static let scopes = ["mac", "iphone", "ipad", "run"]
    public static func member(_ scope: String) -> String { "return-\(scope).json" }

    /// An immutable generation. Bookkeeping about publication and identical successive observations
    /// are outside the input, while a newly discovered adverse fact changes it permanently.
    public static func generation(_ run: VerifyRun, store: VerifyRunStore) throws -> String {
        var parts = [String]()
        func include<T: Encodable>(_ value: T) throws {
            parts.append(Digests.sha256Hex(try VerifyRunStore.encoder().encode(value)))
        }
        for id in store.runs().sorted() {
            guard let other = try? store.load(id) else {
                try include(id.text + " unavailable")
                continue
            }
            guard other.isX1, other.commit == run.commit else { continue }
            do {
                try include(other)
                try include(X1RunSetup.facts(other, store: store))
                var sample: [String: String]?
                for e in try store.events(other) {
                    if ["publication", "invalidated", "reservation"].contains(e.kind) { continue }
                    if e.kind == "sample" {
                        if e.values == sample { continue }
                        sample = e.values
                    }
                    try include(e)
                }
                let dir = store.directory(of: id)
                for name in ["pair-sessions.jsonl", "results.jsonl"] {
                    let file = dir.appendingPathComponent(name)
                    if FileManager.default.fileExists(atPath: file.path) {
                        try include(VerifyAppleEvidence.stableBytes(file))
                    }
                }
                for name in ["results", "evidence"] {
                    let content = try store.importedData(id, source: name)
                    try include(content)
                }
            } catch {
                guard id != run.id else { throw error }
                try include("unavailable")
            }
        }
        if let x = run.x1 { try include(X1RunSetup.ledger(URL(fileURLWithPath: x.folder))) }
        return Digests.sha256Hex(Data(parts.joined(separator: "\n").utf8))
    }

    /// Bind identical content to the exact filesystem objects observed through no-follow opens.
    public static func inspect(_ dir: URL, expected: [String: String]? = nil, reader: (Int32) throws -> Data = readFile)
        throws -> [String: String]
    {
        let parent = dir.deletingLastPathComponent()
        let root = try X1RunSetup.directory(parent.path)
        let parentID = try VerifyAppleEvidence.folderID(root)
        let pfd = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard pfd >= 0 else { throw VerifyError.store("unavailable publication parent") }
        defer { close(pfd) }
        let fd = openat(pfd, dir.lastPathComponent, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw VerifyError.store("missing or redirected return directory") }
        defer { close(fd) }
        func identity(_ descriptor: Int32, _ kind: mode_t) throws -> String {
            var st = stat()
            guard fstat(descriptor, &st) == 0, st.st_mode & S_IFMT == kind else {
                throw VerifyError.store("unexpected member type")
            }
            return "\(st.st_dev):\(st.st_ino)"
        }
        let directoryID = try identity(fd, S_IFDIR)
        let names = Set(scopes.map(member))
        func checkDirectory() throws {
            guard try VerifyAppleEvidence.folderID(dir) == directoryID,
                try VerifyAppleEvidence.folderID(parent) == parentID,
                try identity(pfd, S_IFDIR) == parentID,
                Set(try FileManager.default.contentsOfDirectory(atPath: dir.path)) == names
            else { throw VerifyError.store("unexpected return membership or directory identity") }
        }
        try checkDirectory()
        var facts = ["directory": directoryID, "parent": parentID]
        for name in names {
            let file = openat(fd, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
            guard file >= 0 else { throw VerifyError.store("missing or linked return") }
            defer { close(file) }
            let key = try identity(file, S_IFREG)
            let bytes = try reader(file)
            var now = stat()
            guard try identity(file, S_IFREG) == key, fstatat(fd, name, &now, AT_SYMLINK_NOFOLLOW) == 0,
                "\(now.st_dev):\(now.st_ino)" == key, now.st_size == bytes.count
            else { throw VerifyError.store("return changed during inspection") }
            facts[name] = key
            facts["hash." + name] = Digests.sha256Hex(bytes)
        }
        try checkDirectory()
        guard expected == nil || expected == facts else {
            throw VerifyError.store("published return identity or content changed")
        }
        return facts
    }
    public static func readFile(_ fd: Int32) throws -> Data {
        try FileHandle(fileDescriptor: fd, closeOnDealloc: false).readToEnd() ?? Data()
    }
    public static func revalidate(_ run: VerifyRun, store: VerifyRunStore) throws -> String {
        try X1ResultCopy.audit(run, store: store, filesystemOnly: true)
        let events = try store.events(run)
        guard let last = events.last(where: { $0.kind == "reservation" || $0.kind == "publication" }) else {
            return "No confirmed return set"
        }
        guard last.kind == "publication" else { return "Unconfirmed publication. Keep it and use a fresh directory." }
        guard !events.contains(where: { $0.kind == "invalidated" && $0["set"] == last["set"] }) else {
            return "Superseded. Publish a fresh set."
        }
        do {
            let expected = try JSONDecoder().decode([String: String].self, from: Data(last["descriptor"].utf8))
            let folder = URL(fileURLWithPath: last["destination"])
            guard folder.deletingLastPathComponent().path == run.x1?.folder,
                try generation(run, store: store) == last["generation"],
                X1RunSetup.setupComplete(run, store: store)
            else { throw VerifyError.store("inputs changed") }
            _ = try inspect(folder, expected: expected)
            return "A-33 confirmed locally. Current set \(last["set"]) at \(folder.path). Share only its four files."
        } catch {
            try store.append(X1Event("invalidated", ["set": last["set"]]), to: run)
            return "Superseded (\(error)). Preserve the original and publish a fresh set."
        }
    }

    public static func x1(_ run: VerifyRun, store: VerifyRunStore, cases: [VerifyCase]) throws -> String {
        // Only the current run is locked. Sibling projections below read immutable history.
        try X1ResultCopy.audit(run, store: store, filesystemOnly: true)
        let credit = try VerifyX1Credit(run: run, store: store, cases: cases)
        let summary = credit.evaluate()
        let n1 = summary.object("n1")
        var lines = [
            "# X1 \(run.id) · \(run.commit)",
            X1RunSetup.setupComplete(run, store: store) ? "Setup complete" : "Setup didn't finish. Diagnostics only.",
        ]
        let events = credit.journal
        if events.contains(where: { $0.kind == "sample" && $0["valid"] != "true" || $0.kind == "repair" }) {
            lines.append("Checkout or test plan disqualified. Preserve this try and start another.")
        }
        for d in credit.devices {
            guard let q = credit.qualifications[d] else { continue }
            let facts = summary.object("devices").object(d)
            lines.append(
                "## \(d) · E-2 \(facts.object("e2").text("verdict")) · installation \(q.sequence) · \(q.reason) · smoke \(facts.object("smoke").text("verdict"))"
            )
            if let message = try X1BundleAttribution.copyMessage(events, device: d) { lines.append(message) }
            let trials = n1.object("trials").object(d)
            lines.append(
                "B trials · \(trials.number("distinctPins")) distinct confirmed · A-27 \(trials.yes("qualified") ? "qualified":trials.yes("defect") ? "defect":"incomplete")"
            )
            if q.releasable, let token = q.current { lines.append("Installation token \(token)") }
            if q.sequence > 1 {
                lines.append(
                    "Only current installation evidence is eligible. Repeat dependent checks for this installation.")
            }
            for kind in ["build", "test"] {
                if let intent = X1BundleAttribution.pending(events, device: d, action: kind) {
                    lines.append("Outstanding \(kind) checkpoint \(intent.id)")
                }
            }
            for a in credit.attempts where a.device == d && credit.current(a) {
                if credit.attempts.last(where: { $0.device == d && $0["scope"] == a["scope"] }) == a {
                    lines.append("\(a["scope"]) attempt \(a["token"])")
                }
            }
        }
        for id in store.runs() where id != run.id {
            guard let previous = try? store.load(id) else {
                lines.append("Unavailable history for \(id). Reconcile earlier findings.")
                continue
            }
            guard previous.isX1, previous.commit == run.commit else { continue }
            guard let history = try? VerifyX1Credit(run: previous, store: store, cases: cases).evaluate() else {
                lines.append("Unavailable evidence for \(id)")
                continue
            }
            lines.append("Other try \(id). Review independently. No later try closes its release findings.")
            for (key, row) in history.object("e1").object("cases") {
                for (platform, item) in (row as? X1Object ?? [:]).object("platforms")
                where (item as? X1Object)?.text("effectiveStatus") == "FAIL" {
                    lines.append("Earlier FAIL \(key) \(platform)")
                }
            }
        }
        let probe = n1.object("probeA")
        lines.append("## Design A controls · \(probe.text("outcome")) · diagnostic only")
        lines.append("OV-NEAR-PROBE-A-01, OV-NEAR-PROBE-A-02, OV-NEAR-PROBE-A-03. See SETUP-APPLE.md §9.3.")
        for detail in probe["counts"] as? [X1Object] ?? [] {
            lines.append(
                "\(detail.text("case")) \(detail.text("device")) \(detail.text("direction")) · \(detail.number("paired"))/3 paired · \(detail.number("provisional")) local"
            )
        }
        for design in ["A", "B"] {
            let facts = n1.object("designs").object(design)
            let cells = facts.object("cells")
            lines.append("## Design \(design) · \(facts.text("decision"))")
            for key in cells.keys.sorted() {
                let c = cells.object(key)
                lines.append("\(key) \(c.text("verdict")) \(c.text("nonce"))")
                for role in ["sender", "receiver"] {
                    let checks = c.object("roles").object(role).object("checks")
                    let issues = checks.keys.sorted().filter { checks.text($0) != "PASS" }.map {
                        $0 + " " + checks.text($0)
                    }
                    if !issues.isEmpty { lines.append("  \(role) · " + issues.joined(separator: ", ")) }
                }
            }
        }
        lines.append("Selection \(n1.object("selection").text("outcome")). Owner decision pending.")
        let fetch = summary.object("e1").object("cases")
        for key in fetch.keys.sorted() {
            let platforms = fetch.object(key).object("platforms")
            for os in platforms.keys.sorted() {
                let p = platforms.object(os)
                if let missing = p["missingObservations"] as? [String], !missing.isEmpty {
                    lines.append("\(key) \(os) missing " + missing.joined(separator: ", "))
                }
                lines.append(
                    "\(key) \(os) · latest \(p.text("latestStatus")) · effective \(p.text("effectiveStatus")) · \(p.text("cause"))"
                )
            }
        }
        for name in ["assumptions", "sheetAssumptions"] {
            let rows = summary.object(name)
            for key in rows.keys.sorted() {
                let row = rows.object(key)
                lines.append(key + " " + row.text("status"))
                if name == "sheetAssumptions" {
                    lines.append(
                        "  Derived " + row.text("derived") + (row.yes("conflict") ? " · conflicting observations" : ""))
                    for note in row["manual"] as? [X1Object] ?? [] {
                        lines.append("  Owner " + note.text("status") + " " + note.text("observed"))
                    }
                }
            }
        }
        lines.append("## Coverage · " + (summary.object("coverage").yes("complete") ? "complete" : "open"))
        lines += summary.object("coverage")["open"] as? [String] ?? []
        lines.append(try revalidate(run, store: store))
        return lines.joined(separator: "\n") + "\n"
    }
}
