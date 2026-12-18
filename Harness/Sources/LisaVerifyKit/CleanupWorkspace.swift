import Foundation

extension CleanupInventory {
    mutating func workspaces(_ scope: CleanupScope, tools: any CleanupPlatform) throws {
        let ledger = try CleanupNode.find(scope.tries + "/tries.jsonl")
        let rows =
            try ledger?.data().split(separator: 10).map {
                try JSONDecoder().decode([String: String].self, from: Data($0))
            } ?? []
        let starts = rows.filter { $0["step"] == "start" }
        for row in rows {
            guard let id = row["invocation"], id.wholeMatch(of: /[a-f0-9]{32}/) != nil,
                starts.filter({ $0["invocation"] == id }).count == 1,
                let step = row["step"], !step.isEmpty
            else { throw CleanupNode.Issue.unsafe }
            if step == "start" {
                guard row["try"]?.wholeMatch(of: /[1-9][0-9]*/) != nil,
                    row["commit"]?.wholeMatch(of: /[a-f0-9]{40}/) != nil
                else { throw CleanupNode.Issue.unsafe }
            }
        }
        if let ledger {
            guard !starts.isEmpty else { throw CleanupNode.Issue.unsafe }
            ledgers.append(ledger)
        }
        let folders = try CleanupNode.find(scope.tries)?.names() ?? []
        let parents = try CleanupNode.find(scope.base)?.names() ?? []
        var numbers = Set(starts.compactMap { $0["try"] })
        for name in folders where name.hasPrefix("try-") { numbers.insert(String(name.dropFirst(4))) }
        for name in parents where name.hasPrefix("lisa-x1a3-try") {
            numbers.insert(String(name.dropFirst("lisa-x1a3-try".count)))
        }
        for n in numbers.sorted() {
            do {
                guard n.wholeMatch(of: /[1-9][0-9]*/) != nil else { throw CleanupNode.Issue.unsafe }
                let path = scope.tries + "/try-" + n
                let folder = try CleanupNode.find(path)
                let invocation = try CleanupNode.find(path + "/invocation")
                let candidates = starts.filter { $0["try"] == n }
                let start: [String: String]?
                if let invocation {
                    let line = try invocation.text()
                    start = candidates.first { ($0["invocation"] ?? "") + "\n" == line }
                } else {
                    guard try folder?.names().isEmpty != false else { throw CleanupNode.Issue.unsafe }
                    start = candidates.count == 1 ? candidates.first : nil
                }
                let parent = scope.base + "/lisa-x1a3-try" + n
                let work = parent + "/worktree"
                guard let start, let sha = start["commit"] else {
                    if folder == nil, try CleanupNode.find(parent) == nil, !candidates.isEmpty { continue }
                    throw CleanupNode.Issue.unsafe
                }
                for (name, expected) in [("worktree", work), ("harness-home", scope.home)] {
                    if let file = try CleanupNode.find(path + "/" + name), try file.text() != expected + "\n" {
                        throw CleanupNode.Issue.unsafe
                    }
                }
                let associated = rows.filter { $0["invocation"] == start["invocation"] }
                var ids = Set(associated.compactMap { $0["run"] })
                for name in ["run-id", "run.claim/id"] {
                    if let file = try CleanupNode.find(path + "/" + name) {
                        ids.insert(try file.text().trimmingCharacters(in: .newlines))
                    }
                }
                guard ids.count <= 1 else { throw CleanupNode.Issue.unsafe }
                if let id = ids.first {
                    _ = try VerifyRunID(id)
                    if let run = runs[id] {
                        guard run.x1?.invocation == start["invocation"], run.x1?.worktree == work,
                            run.x1?.folder == path, run.commit == sha
                        else { throw CleanupNode.Issue.unsafe }
                    }
                }
                if let tree = try CleanupWorktree.inspect(work, sha: sha, repo: scope.repo, tools: tools) {
                    guard invocation != nil || associated.contains(where: { $0["step"] == "ready" }) else {
                        throw CleanupNode.Issue.unsafe
                    }
                    trees.append(tree)
                }
                if let container = try CleanupNode.find(parent) {
                    guard try container.names().allSatisfy({ $0 == "worktree" }) else { throw CleanupNode.Issue.unsafe }
                    add(container, "worktree parents")
                }
                if let folder {
                    for name in try folder.names().sorted(by: { priority($0) < priority($1) })
                    where name != "invocation" {
                        guard let node = try CleanupNode.find(path + "/" + name) else {
                            throw CleanupNode.Issue.changed
                        }
                        try workspaceEntry(node, work: work)
                    }
                    if let invocation { add(invocation, "try claims") }
                    add(folder, "try folders")
                }
            } catch {
                let label = n.wholeMatch(of: /[1-9][0-9]{0,7}/) != nil ? "try " + n : "unknown try"
                problems.insert(label + " · verify start record, folder, artifacts and Git ownership, changes or lock")
            }
        }
    }

    private func priority(_ name: String) -> Int {
        if ["mac", "iphone", "ipad"].contains(name) { return 0 }
        if ["run.claim", "run-id", "worktree", "harness-home"].contains(name) { return 2 }
        return 1
    }

    private mutating func workspaceEntry(_ node: CleanupNode, work: String) throws {
        if !node.directory {
            if try Self.exported(node) {
                add(node, "diagnostics")
                return
            }
            guard
                [
                    "worktree", "harness-home", "cli", "worktree.log", "checkout.log", "signing.log", "run.log",
                    "generate.log", "record-generation.log", "activation.log", "env.sh.pending", "env.sh", "FAILED",
                    "run-id",
                ]
                .contains(node.name)
            else { throw CleanupNode.Issue.unsafe }
        } else if node.name == "run.claim" {
            guard try node.names().allSatisfy({ $0 == "id" }) else { throw CleanupNode.Issue.unsafe }
            if let file = try CleanupNode.find(node.path + "/id") { add(file, "run claims") }
        } else if ["mac", "iphone", "ipad"].contains(node.name) {
            let recorded = bindings[node.path]
            if let recorded, recorded != "\(node.id.device):\(node.id.inode)" { throw CleanupNode.Issue.unsafe }
            for name in try node.names() {
                guard let entry = try CleanupNode.find(node.path + "/" + name) else { throw CleanupNode.Issue.changed }
                if name == "dd" {
                    try derived(entry, work: work, bound: recorded != nil)
                } else if name == "results" {
                    for file in try entry.names() {
                        guard file.wholeMatch(of: /test-[0-9]+\.(txt|xcresult)/) != nil,
                            let result = try CleanupNode.find(entry.path + "/" + file),
                            result.directory == file.hasSuffix(".xcresult")
                        else { throw CleanupNode.Issue.unsafe }
                        try buildTree(result)
                    }
                    add(entry, "CLI tests")
                } else {
                    guard !entry.directory, name.wholeMatch(of: /build\.txt|paths\.sh|FAILED(-[0-9]+)?/) != nil else {
                        throw CleanupNode.Issue.unsafe
                    }
                    add(entry, "build logs and activation")
                }
            }
        } else if node.name.hasPrefix(".control-"), UUID(uuidString: String(node.name.dropFirst(9))) != nil {
            try controls(node)
        } else {
            guard node.name.wholeMatch(of: /returns(-[0-9]+)?|\.staging-[A-F0-9-]{36}/) != nil else {
                throw CleanupNode.Issue.unsafe
            }
            for name in try node.names() {
                guard let file = try CleanupNode.find(node.path + "/" + name), try Self.exported(file) else {
                    throw CleanupNode.Issue.unsafe
                }
                add(file, "publications")
            }
        }
        add(node, "execution workspace")
    }

    private mutating func controls(_ root: CleanupNode) throws {
        for name in try root.names() {
            guard let entry = try CleanupNode.find(root.path + "/" + name, links: true) else {
                throw CleanupNode.Issue.changed
            }
            if ["alias", "dangling"].contains(name) {
                guard entry.link,
                    try FileManager.default.destinationOfSymbolicLink(atPath: entry.path) == root.path
                        + (name == "alias" ? "/target" : "/absent")
                else { throw CleanupNode.Issue.unsafe }
            } else {
                guard name.wholeMatch(of: /target|empty|populated|source-(empty|populated|alias|dangling)/) != nil
                else { throw CleanupNode.Issue.unsafe }
                for item in try entry.names() {
                    guard ["incoming", "keep", "existing"].contains(item),
                        let child = try CleanupNode.find(entry.path + "/" + item),
                        UUID(uuidString: try child.text()) != nil
                    else { throw CleanupNode.Issue.unsafe }
                    add(child, "publication sentinels")
                }
            }
            add(entry, "publication controls")
        }
    }

    // The device folder identity or an exact Xcode workspace binding is essential. Never adopt shared DerivedData.
    private mutating func derived(_ root: CleanupNode, work: String, bound: Bool) throws {
        let names = try root.names()
        var dedicated = bound
        if let info = try CleanupNode.find(root.path + "/info.plist") {
            guard
                let data = try PropertyListSerialization.propertyList(from: info.data(), format: nil) as? [String: Any],
                let workspace = data["WorkspacePath"] as? String,
                [work + "/Apps/Lisa.xcodeproj", work + "/Apps/Lisa.xcodeproj/project.xcworkspace"].contains(workspace)
            else { throw CleanupNode.Issue.unsafe }
            dedicated = true
        }
        for name in names.sorted(by: { $0 != "info.plist" && $1 == "info.plist" }) {
            guard let entry = try CleanupNode.find(root.path + "/" + name) else { throw CleanupNode.Issue.changed }
            if name.wholeMatch(of: /Lisa-[a-z]{28}/) != nil {
                try derived(entry, work: work, bound: bound)
            } else {
                guard dedicated,
                    [
                        "Build", "Index.noindex", "Logs", "ModuleCache.noindex", "SDKStatCaches.noindex",
                        "SourcePackages", "TextIndex", "SymbolCache.noindex", "info.plist", "BuildCache.noindex",
                        "CompilationCache.noindex", "Index", "Cache.noindex", "Localization", "Preview", "Previews",
                        "SourcePackages.noindex", "XCBuildData", "XcodeCaches", "XCTestDevices",
                    ].contains(name)
                else {
                    throw CleanupNode.Issue.unsafe
                }
                try buildTree(entry)
            }
        }
        add(root, "dedicated DerivedData")
    }

    // Explicit shared locations never confer ownership over siblings, shared caches, logs or parent directories.
    mutating func sharedProducts(_ root: CleanupNode, scope: CleanupScope) throws {
        guard let info = try CleanupNode.find(root.path + "/info.plist"),
            let value = try PropertyListSerialization.propertyList(from: info.data(), format: nil) as? [String: Any],
            let project = value["WorkspacePath"] as? String,
            [scope.repo + "/Apps/Lisa.xcodeproj", scope.repo + "/Apps/Lisa.xcodeproj/project.xcworkspace"].contains(
                project)
        else { throw CleanupNode.Issue.unsafe }
        guard let products = try CleanupNode.find(root.path + "/Build/Products") else { return }
        for name in try products.names()
        where name.wholeMatch(of: /(Debug|Release)(-iphoneos|-iphonesimulator)?/) != nil {
            for product in ["LisaProof", "LisaOwnerUITests-iOS-Runner", "LisaOwnerUITests-macOS-Runner"] {
                let path = products.path + "/" + name + "/" + product + ".app"
                guard let entry = try CleanupNode.find(path) else { continue }
                let contents = name.contains("-") ? path : path + "/Contents"
                guard let plist = try CleanupNode.find(contents + "/Info.plist"),
                    let data = try PropertyListSerialization.propertyList(from: plist.data(), format: nil)
                        as? [String: Any],
                    data["CFBundleExecutable"] as? String == product, data["CFBundlePackageType"] as? String == "APPL"
                else { throw CleanupNode.Issue.unsafe }
                try buildTree(entry)
                categories["proof products in shared DerivedData", default: 0] += 1
            }
        }
    }

    private mutating func buildTree(_ node: CleanupNode) throws {
        if node.directory {
            if node.name.hasSuffix(".app") {
                guard
                    ["LisaProof.app", "LisaOwnerUITests-iOS-Runner.app", "LisaOwnerUITests-macOS-Runner.app"]
                        .contains(node.name)
                else { throw CleanupNode.Issue.unsafe }
                for name in ["/Info.plist", "/Contents/Info.plist"] {
                    if let plist = try CleanupNode.find(node.path + name) {
                        guard
                            let data = try PropertyListSerialization.propertyList(from: plist.data(), format: nil)
                                as? [String: Any], let id = data["CFBundleIdentifier"] as? String,
                            id.wholeMatch(
                                of:
                                    /(org\.example|dev\.albusxiao)\.lisa\.(proof|owner-ui-tests\.(ios|macos)(\.xctrunner)?)/
                            ) != nil
                        else { throw CleanupNode.Issue.unsafe }
                    }
                }
            }
            for name in try node.names().sorted(by: { $0 != "Info.plist" && $1 == "Info.plist" }) {
                guard let child = try CleanupNode.find(node.path + "/" + name, links: true) else {
                    throw CleanupNode.Issue.changed
                }
                if child.link {
                    let target = try FileManager.default.destinationOfSymbolicLink(atPath: child.path)
                    guard !target.hasPrefix("/"), !target.split(separator: "/").contains("..") else {
                        throw CleanupNode.Issue.unsafe
                    }
                }
                try buildTree(child)
            }
        }
        add(node, "Xcode build and test entries")
    }
}
