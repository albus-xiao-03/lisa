import Foundation

/// Only Git can remove a registration. Never force, prune, select a branch or use a ledger path as an argument.
struct CleanupWorktree: Equatable {
    let path, sha: String
    let registration: CleanupNode
    let checkout: CleanupNode?
    let ignored: [CleanupNode]

    static func inspect(_ path: String, sha: String, repo: String, tools: any CleanupPlatform) throws -> Self? {
        func git(_ args: [String], _ root: String? = nil) throws -> String {
            try tools.git(args, in: root ?? repo)
        }
        let entries = try git(["worktree", "list", "--porcelain", "-z"]).components(separatedBy: "\0\0")
        let here = entries.filter { $0.hasPrefix("worktree " + path + "\0") }
        let checkout = try CleanupNode.find(path)
        if here.isEmpty && checkout == nil { return nil }
        guard entries.first?.hasPrefix("worktree " + repo + "\0") == true, here.count == 1,
            here[0].hasPrefix("worktree " + path + "\0HEAD " + sha + "\0detached"),
            !here[0].contains("\0locked"), !repo.hasPrefix(path + "/"), repo != path,
            try git(["rev-parse", "--absolute-git-dir"]) == repo + "/.git\n",
            try git(["merge-base", "--is-ancestor", sha, "HEAD"]).isEmpty,
            let admin = try CleanupNode.find(repo + "/.git/worktrees")
        else { throw CleanupNode.Issue.unsafe }
        var matches = [CleanupNode]()
        for name in try admin.names() {
            if let file = try CleanupNode.find(admin.path + "/" + name + "/gitdir"),
                try file.text() == path + "/.git\n"
            {
                matches.append(file)
            }
        }
        guard matches.count == 1 else { throw CleanupNode.Issue.unsafe }
        let registration = matches[0]
        let metadata = String(registration.path.dropLast("/gitdir".count))
        guard try CleanupNode.find(metadata + "/HEAD")?.text() == sha + "\n",
            try CleanupNode.find(metadata + "/locked") == nil,
            try CleanupNode.find(metadata + "/index.lock") == nil
        else { throw CleanupNode.Issue.unsafe }
        for file in ["index.lock", "MERGE_HEAD", "CHERRY_PICK_HEAD", "rebase-apply", "rebase-merge", "config.worktree"]
        {
            guard try CleanupNode.find(metadata + "/" + file) == nil else { throw CleanupNode.Issue.unsafe }
        }
        guard let adminEntry = try CleanupNode.find(metadata),
            try adminEntry.names().allSatisfy({
                ["HEAD", "ORIG_HEAD", "gitdir", "commondir", "index", "logs", "refs"].contains($0)
            })
        else { throw CleanupNode.Issue.unsafe }
        if let refs = try CleanupNode.find(metadata + "/refs"), try !refs.names().isEmpty {
            throw CleanupNode.Issue.unsafe
        }
        if let original = try CleanupNode.find(metadata + "/ORIG_HEAD"), try original.text() != sha + "\n" {
            throw CleanupNode.Issue.unsafe
        }
        if let log = try CleanupNode.find(metadata + "/logs/HEAD") {
            let zero = String(repeating: "0", count: 40)
            for line in try log.text().split(separator: "\n") {
                guard line.hasPrefix(zero + " " + sha + " ") || line.hasPrefix(sha + " " + sha + " ") else {
                    throw CleanupNode.Issue.unsafe
                }
            }
        }
        var ignored = [CleanupNode]()
        if checkout != nil {
            guard try CleanupNode.find(path + "/.git")?.text() == "gitdir: " + metadata + "\n",
                try git(["rev-parse", "--show-toplevel"], path) == path + "\n",
                try git(["rev-parse", "HEAD"], path) == sha + "\n"
            else { throw CleanupNode.Issue.unsafe }
            let tracked = try git(["ls-files", "-v", "-z"], path)
            guard tracked.split(separator: "\0").allSatisfy({ $0.hasPrefix("H ") }),
                try git(["diff", "--no-ext-diff", "--no-textconv", "--exit-code", "HEAD", "--"], path).isEmpty
            else { throw CleanupNode.Issue.unsafe }
            let status = try git(
                [
                    "status", "--porcelain=v1", "-z", "--ignored", "--untracked-files=all",
                    "--ignore-submodules=none",
                ], path)
            for row in status.split(separator: "\0") {
                let file = String(row.dropFirst(3)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                guard row.hasPrefix("!! "), let entry = try CleanupNode.find(path + "/" + file, links: true)
                else { throw CleanupNode.Issue.unsafe }
                switch file {
                case "Apps/Config/ProofCommit.local.xcconfig":
                    guard try entry.text() == "LISA_PROOF_COMMIT = \(sha)\n" else { throw CleanupNode.Issue.unsafe }
                case "Apps/Config/Signing.local.xcconfig":
                    guard try entry.data() == CleanupNode.find(repo + "/" + file)?.data() else {
                        throw CleanupNode.Issue.unsafe
                    }
                case let f where f.hasPrefix("Apps/Lisa.xcodeproj/"):
                    guard !entry.link,
                        [
                            "project.pbxproj", "contents.xcworkspacedata", "Package.resolved",
                            "xcschememanagement.plist", "UserInterfaceState.xcuserstate",
                            "WorkspaceSettings.xcsettings",
                            "IDEWorkspaceChecks.plist",
                        ].contains(entry.name) || entry.name.hasSuffix(".xcscheme")
                    else { throw CleanupNode.Issue.unsafe }
                case let f where f.hasPrefix(".build/"):
                    let parts = f.split(separator: "/")
                    guard parts.count >= 2,
                        [
                            "CACHEDIR.TAG", "manifest.pif", "artifacts", "checkouts", "repositories", "plugins",
                            "workspace-state.json",
                            "build.db", "debug", "release", "debug.yaml", "release.yaml", "out", "buildParameters.json",
                            "arm64-apple-macosx", "x86_64-apple-macosx",
                        ].contains(String(parts[1]))
                    else { throw CleanupNode.Issue.unsafe }
                    if parts[1] == "out" {
                        guard parts.count >= 4,
                            [
                                "CompilationCache.noindex", "PCH", "SDKExplicitPrecompiledModules", "v5",
                                "Intermediates.noindex", "ModuleCache.noindex", "Products", "XCBuildData", "index",
                                "build.db",
                                "SDKStatCaches.noindex", "Build", "Index.noindex", "SourcePackages",
                            ].contains(String(parts[2]))
                        else { throw CleanupNode.Issue.unsafe }
                    }
                    if ["debug", "release"].contains(parts[1]) && !entry.link { throw CleanupNode.Issue.unsafe }
                    if ["arm64-apple-macosx", "x86_64-apple-macosx"].contains(parts[1]) {
                        guard parts.count >= 4, ["debug", "release"].contains(parts[2]) else {
                            throw CleanupNode.Issue.unsafe
                        }
                    }
                    if parts[1] != "checkouts" {
                        let ext = URL(fileURLWithPath: file).pathExtension.lowercased()
                        guard
                            !["md", "rtf", "pdf", "pages", "numbers", "key", "p12", "pem", "docx", "jpg", "png", "zip"]
                                .contains(ext),
                            ext != "txt"
                                || ["idea.txt", "target-graph.txt", "prior-build-descriptions.txt"].contains(entry.name)
                                || entry.name.hasPrefix("swift-version-")
                                || entry.name.hasSuffix("FileList.txt")
                        else { throw CleanupNode.Issue.unsafe }
                    }
                    if parts[1] == "checkouts" {
                        guard parts.count == 3, !entry.link, entry.directory,
                            try git(["status", "--porcelain=v1", "--ignored"], entry.path).isEmpty,
                            try git(["rev-parse", "--abbrev-ref", "HEAD"], entry.path) == "HEAD\n",
                            let state = try CleanupNode.find(path + "/Package.resolved"),
                            let resolved = try JSONSerialization.jsonObject(with: state.data()) as? [String: Any],
                            let pins = resolved["pins"] as? [[String: Any]]
                        else { throw CleanupNode.Issue.unsafe }
                        let head = try git(["rev-parse", "HEAD"], entry.path)
                        guard
                            pins.contains(where: {
                                $0["identity"] as? String == entry.name.lowercased()
                                    && ($0["state"] as? [String: String])?["revision"] == String(head.dropLast())
                            })
                        else { throw CleanupNode.Issue.unsafe }
                    }
                default: throw CleanupNode.Issue.unsafe
                }
                ignored.append(entry)
            }
        }
        return Self(path: path, sha: sha, registration: registration, checkout: checkout, ignored: ignored)
    }

    func remove(repo: String, tools: any CleanupPlatform) throws {
        guard try Self.inspect(path, sha: sha, repo: repo, tools: tools) == self else {
            throw CleanupNode.Issue.changed
        }
        _ = try tools.git(["worktree", "remove", "--", path], in: repo)
        guard try CleanupNode.find(path) == nil, try CleanupNode.find(registration.path) == nil,
            try Self.inspect(path, sha: sha, repo: repo, tools: tools) == nil
        else { throw CleanupNode.Issue.changed }
    }
}
