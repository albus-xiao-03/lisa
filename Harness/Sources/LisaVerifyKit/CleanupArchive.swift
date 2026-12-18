import Foundation

/// Historical Report navigator exports have no live run binding. Require proof product or test identities too.
enum CleanupArchive {
    static func buildLog(_ file: CleanupNode) throws -> Bool {
        guard !file.directory, file.name.hasPrefix("Build LisaProof_"), file.name.hasSuffix(".txt") else {
            return false
        }
        let text = try file.text()
        return text.contains("Build target LisaProof of project Lisa")
            || (text.contains("LisaProof.app")
                && (text.contains("Lisa.xcodeproj") || text.contains("LISA_PROOF_BUILD_IDENTITY")))
    }

    static func tests(_ data: Data) throws -> Bool {
        typealias Object = [String: Any]
        guard let json = try JSONSerialization.jsonObject(with: data) as? Object,
            let roots = json["testNodes"] as? [Object]
        else { return false }
        var plans = Set<String>()
        var runners = Set<String>()
        var methods = Set<String>()
        func walk(_ nodes: [Object]) {
            for node in nodes {
                let type = (node["nodeType"] as? String ?? "").lowercased()
                let name = node["name"] as? String ?? ""
                if type == "test plan" { plans.insert(name) }
                if type.contains("test bundle") || type == "test target" { runners.insert(name) }
                if type == "test case" {
                    var id = node["nodeIdentifier"] as? String ?? ""
                    if id.hasSuffix("()") { id.removeLast(2) }
                    if let runner = runners.first, id.hasPrefix(runner + "/") { id.removeFirst(runner.count + 1) }
                    methods.insert(id)
                }
                if let children = node["children"] as? [Object] { walk(children) }
            }
        }
        walk(roots)
        return plans.count == 1 && plans.isSubset(of: ["X1", "X1-macOS", "X1-iOS"]) && runners.count == 1
            && runners.isSubset(of: ["LisaOwnerUITests-macOS", "LisaOwnerUITests-iOS"]) && !methods.isEmpty
            && methods.isSubset(of: VerifyXcresultSummary.methods)
    }

    static func bundle(_ root: CleanupNode, tools: any CleanupPlatform) throws -> [CleanupNode] {
        guard root.name.hasPrefix("Test-LisaProof-") else { throw CleanupNode.Issue.unsafe }
        var nodes = [CleanupNode]()
        for name in try root.names() {
            guard let entry = try CleanupNode.find(root.path + "/" + name) else { throw CleanupNode.Issue.changed }
            if name == "Data" {
                for member in try entry.names() {
                    guard member.hasPrefix("data.") || member.hasPrefix("refs."),
                        let leaf = try CleanupNode.find(entry.path + "/" + member), !leaf.directory
                    else { throw CleanupNode.Issue.unsafe }
                    nodes.append(leaf)
                }
            } else {
                guard !entry.directory,
                    ["Info.plist", "database.sqlite3", "database.sqlite3-wal", "database.sqlite3-shm"]
                        .contains(name)
                else { throw CleanupNode.Issue.unsafe }
            }
            nodes.append(entry)
        }
        guard let data = try tools.archivedTests(root.path), try tests(data) else { throw CleanupNode.Issue.unsafe }
        return nodes + [root]
    }
}
