import Foundation

/// A recorded invocation owns a single run. Environment activation is a separate operation.
public enum X1RunSetup {
    public static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
    public static func directory(_ path: String) throws -> URL {
        let url = URL(fileURLWithPath: path, isDirectory: true)
        guard path.hasPrefix("/"), !path.contains(where: \.isNewline),
            url.standardizedFileURL.resolvingSymlinksInPath().path == path,
            try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
        else { throw VerifyError.invalidInput("unverified directory or path alias") }
        return url
    }

    public static func line(_ dir: URL, _ name: String) throws -> String {
        let url = dir.appendingPathComponent(name)
        let attrs = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey])
        guard attrs.isRegularFile == true, attrs.isSymbolicLink != true else {
            throw VerifyError.store("invalid \(name)")
        }
        var text = try String(contentsOf: url, encoding: .utf8)
        guard text.last == "\n" else { throw VerifyError.store("incomplete \(name)") }
        text.removeLast()
        guard !text.isEmpty, !text.contains(where: \.isNewline) else { throw VerifyError.store("invalid \(name)") }
        return text
    }

    public static func ledger(_ folder: URL) throws -> [[String: String]] {
        try VerifyRunStore.lines(
            [String: String].self, folder.deletingLastPathComponent().appendingPathComponent("tries.jsonl"))
    }

    public static func claimed(_ folder: URL) throws -> String {
        let claim = try directory(folder.appendingPathComponent("run.claim").path)
        return try line(claim, "id")
    }

    public static func prepare(_ folder: String, store: VerifyRunStore) throws -> VerifyRun.X1 {
        let dir = try directory(folder)
        let invocation = try line(dir, "invocation")
        if let id = try? claimed(dir) { throw VerifyError.store("try already claimed: " + id) }
        let entries = try ledger(dir).filter { $0["invocation"] == invocation }
        guard entries.count == 1, let start = entries.first, start["step"] == "start", let n = start["try"],
            dir.lastPathComponent == "try-" + n, let sha = start["commit"]
        else { throw VerifyError.invalidInput("try already claimed, ended or unregistered") }
        let work = try directory(line(dir, "worktree"))
        let home = try directory(line(dir, "harness-home"))
        guard home.path == store.home.path, work.path == FileManager.default.currentDirectoryPath,
            work.lastPathComponent == "worktree",
            work.deletingLastPathComponent().lastPathComponent == "lisa-x1a3-try" + n
        else {
            throw VerifyError.invalidInput("try invocation does not match this checkout or home")
        }
        let blobs = try X1TestPlanWatch.expectations(work.path, commit: sha)
        let lines = try String(contentsOf: work.appendingPathComponent("Apps/project.yml"), encoding: .utf8)
        guard let target = lines.components(separatedBy: "\n  LisaProof:\n").dropFirst().first else {
            throw VerifyError.store("missing LisaProof target")
        }
        let bundle =
            target.components(separatedBy: "PRODUCT_BUNDLE_IDENTIFIER:").dropFirst().first?.split(separator: "\n")
            .first?.trimmingCharacters(in: .whitespaces) ?? ""
        var team = ""
        for file in ["Signing.xcconfig", "Signing.local.xcconfig"] {
            let url = work.appendingPathComponent("Apps/Config/" + file)
            if !FileManager.default.fileExists(atPath: url.path) { continue }
            for row in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
                let fields = row.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                if fields.count == 2, fields[0].trimmingCharacters(in: .whitespaces) == "DEVELOPMENT_TEAM" {
                    team = fields[1].components(separatedBy: "//")[0].trimmingCharacters(in: .whitespaces)
                }
            }
        }
        guard !bundle.isEmpty, !team.isEmpty, !team.contains("$") else {
            throw VerifyError.store("missing bundle ID or signing team")
        }
        return try VerifyRun.X1(
            invocation: invocation, folder: folder, worktree: work.path, home: home.path, cli: line(dir, "cli"),
            team: team, bundleID: bundle, blobs: blobs)
    }

    public static func claim(_ run: VerifyRun, store: VerifyRunStore, idFile: String?) throws {
        guard let x = run.x1 else { throw VerifyError.store("missing try") }
        let dir = try directory(x.folder)
        let claim = dir.appendingPathComponent("run.claim")
        let output = dir.appendingPathComponent("run-id")
        guard idFile == nil || idFile == output.path else {
            throw VerifyError.invalidInput("run-id-file must belong to this try")
        }
        guard mkdir(claim.path, 0o700) == 0 else {
            throw VerifyError.store("try already claimed: " + ((try? claimed(dir)) ?? "pending"))
        }
        let data = Data((run.id.text + "\n").utf8)
        try VerifyRunStore.write(data, to: claim.appendingPathComponent("id"))
        try store.create(run)
        let row = ["invocation": x.invocation, "step": "run", "run": run.id.text]
        try VerifyRunStore.write(
            try JSONEncoder().encode(row) + Data([10]),
            to: dir.deletingLastPathComponent().appendingPathComponent("tries.jsonl"), append: true)
        if idFile != nil { try VerifyRunStore.write(data, to: output) }
        try VerifyRunStore.write(
            Data("LISA_PROOF_COMMIT = \(run.commit)\n".utf8),
            to: URL(fileURLWithPath: x.worktree).appendingPathComponent(X1TestPlanWatch.setting))
        guard try X1TestPlanWatch.sample(run, store: store) else { throw VerifyError.store("setup sample failed") }
    }

    public static func facts(_ run: VerifyRun, store: VerifyRunStore, folder: String? = nil) -> [String: Bool] {
        let x = run.x1
        let path = folder ?? x?.folder ?? ""
        let dir = try? directory(path)
        let invocation = dir.flatMap { try? line($0, "invocation") }
        let entries = dir.flatMap { try? ledger($0) }?.filter { $0["invocation"] == invocation } ?? []
        let starts = entries.filter { $0["step"] == "start" }
        let correct =
            starts.count == 1 && starts.first?["commit"] == run.commit
            && dir?.lastPathComponent == "try-" + (starts.first?["try"] ?? "")
        func has(_ step: String) -> Bool { entries.filter { $0["step"] == step }.map { $0["run"] } == [run.id.text] }
        let linked =
            x?.commitSource == "head" && x != nil && x?.folder == path && x?.home == store.home.path
            && x?.invocation == invocation && (try? store.load(run.id))?.x1 == x
        let claim = dir.flatMap { try? claimed($0) } == run.id.text
        return ["link": linked, "claim": claim, "start": correct, "run": has("run"), "ready": has("ready")]
    }

    public static func setupComplete(_ run: VerifyRun, store: VerifyRunStore) -> Bool {
        facts(run, store: store).values.allSatisfy { $0 }
    }

    public static func bind(_ run: VerifyRun, store: VerifyRunStore, folder: String? = nil, activation: Bool = false)
        throws
    {
        guard let x = run.x1, setupComplete(run, store: store) else { throw VerifyError.store("setup didn't finish") }
        let dir = try directory(x.folder)
        guard folder == nil || folder == x.folder, try line(dir, "worktree") == x.worktree,
            try line(dir, "harness-home") == x.home, try line(dir, "cli") == x.cli,
            try directory(x.home).path == store.home.path,
            try directory(x.worktree).path == x.worktree,
            activation || FileManager.default.currentDirectoryPath == x.worktree
        else { throw VerifyError.store("run, checkout, home or try binding mismatch") }
        // Retain the exact failed observation even if the checkout moves back before a second read.
        let binding = (
            root: try? X1TestPlanWatch.git(["rev-parse", "--show-toplevel"], in: x.worktree),
            head: try? X1TestPlanWatch.git(["rev-parse", "HEAD"], in: x.worktree)
        )
        guard binding.head == run.commit, binding.root == x.worktree else {
            try X1TestPlanWatch.sample(run, store: store, binding: binding)
            throw VerifyError.store("checkout binding disqualified. Preserve this try and start another")
        }
    }

    public static func deviceFolder(_ run: VerifyRun, device: String) throws -> URL {
        guard let x = run.x1, X1InstallationQualification.platforms[device] != nil else {
            throw VerifyError.store("invalid X1 device")
        }
        return try directory(x.folder + "/" + device)
    }

    public static func activate(_ run: VerifyRun, store: VerifyRunStore, folder: String) throws -> String {
        try bind(run, store: store, folder: folder, activation: true)
        guard let x = run.x1 else { throw VerifyError.store("missing metadata") }
        let dir = try directory(folder)
        let text =
            "cd \(quote(x.worktree)) || return 1\nRUN=\(quote(run.id.text))\nTRY=\(quote(folder))\nexport LISA_VERIFY_HOME=\(quote(x.home))\n"
        let bytes = Data(text.utf8)
        let env = dir.appendingPathComponent("env.sh")
        func verify(_ url: URL) throws {
            guard try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]).isRegularFile == true,
                url.resolvingSymlinksInPath().path == url.path, try Data(contentsOf: url) == bytes
            else { throw VerifyError.store("activation file differs from recorded try") }
        }
        for url in [dir.appendingPathComponent("env.sh.pending"), env] {
            var st = stat()
            if lstat(url.path, &st) == 0 {
                try verify(url)
            } else if errno != ENOENT {
                throw VerifyError.store("cannot inspect activation file")
            }
        }
        if !FileManager.default.fileExists(atPath: env.path) { try VerifyRunStore.write(bytes, to: env) }
        try verify(env)
        return env.path
    }
}
