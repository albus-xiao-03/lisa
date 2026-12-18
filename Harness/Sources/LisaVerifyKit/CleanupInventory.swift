import Foundation
import LisaCrypto

/// A short-lived selection, never deserialized as authority. Keep proofs of ownership until their children are gone.
struct CleanupInventory: Equatable {
    var entries = [CleanupNode]()
    var metadata = [CleanupNode]()
    var locks = [CleanupNode]()
    var ledgers = [CleanupNode]()
    var trees = [CleanupWorktree]()
    var runs = [String: VerifyRun]()
    var bindings = [String: String]()
    var categories = [String: Int]()
    var problems = Set<String>()
    var residuals = Set<String>()
    var pending = 0
    var devices: Set<String> = ["mac", "iphone", "ipad"]
    var reachability = [String: String]()
    var active: [CleanupNode] { metadata.filter { $0.name == "run.json" } }
    var empty: Bool { entries.isEmpty && locks.isEmpty && ledgers.isEmpty && trees.isEmpty && problems.isEmpty }

    mutating func add(_ node: CleanupNode, _ category: String) {
        categories[category, default: 0] += 1
        entries.append(node)
    }

    mutating func inspectStore(_ scope: CleanupScope) throws {
        let store = scope.home
        if let root = try CleanupNode.find(store + "/runs") {
            for name in try root.names() {
                do {
                    let id = try VerifyRunID(name)
                    guard let dir = try CleanupNode.find(root.path + "/" + name) else {
                        throw CleanupNode.Issue.changed
                    }
                    let names = try dir.names()
                    if names.isEmpty && scope.resuming {
                        add(dir, "empty run")
                        continue
                    }
                    let meta = names.filter {
                        $0 == "run.json"
                            || ($0.hasPrefix(".discarded-") && UUID(uuidString: String($0.dropFirst(11))) != nil
                                && scope.resuming)
                    }
                    guard meta.count == 1, let file = try CleanupNode.find(dir.path + "/" + meta[0]) else {
                        throw CleanupNode.Issue.unsafe
                    }
                    let run = try JSONDecoder().decode(VerifyRun.self, from: file.data())
                    guard run.id == id, run.harnessVersion.hasPrefix("lisa-verify "), run.synthetic != true,
                        run.x1 == nil || run.x1?.home == store
                    else { throw CleanupNode.Issue.unsafe }
                    runs[name] = run
                    metadata.append(file)
                    try inspectRun(dir, run: run, meta: file)
                } catch { problems.insert("run metadata or unexpected run member") }
            }
        }
        if let root = try CleanupNode.find(store + "/locks") {
            for name in try root.names() {
                guard (try? VerifyRunID(name)) != nil,
                    let item = try CleanupNode.find(root.path + "/" + name),
                    !item.directory, item.version[0] == 0
                else {
                    problems.insert("unrecognized lock")
                    continue
                }
                locks.append(item)
            }
        }
        for device in ["mac", "iphone", "ipad"] {
            if let file = try CleanupNode.find(store + "/x1-build-" + device + ".log") {
                let text = try file.text()
                if text.contains("LisaProof") && (text.contains("xcodebuild") || text.contains("LISA_PROOF_")) {
                    add(file, "legacy proof build log")
                } else {
                    problems.insert("unattributed historical log")
                }
            }
        }
    }

    private mutating func inspectRun(_ dir: CleanupNode, run: VerifyRun, meta: CleanupNode) throws {
        for name in try dir.names() where name != meta.name {
            guard let file = try CleanupNode.find(dir.path + "/" + name) else { throw CleanupNode.Issue.changed }
            if name == "evidence" {
                for child in try file.names() {
                    guard let member = try CleanupNode.find(file.path + "/" + child), !member.directory else {
                        throw CleanupNode.Issue.unsafe
                    }
                    if !child.hasSuffix(".jsonl") || UUID(uuidString: String(child.dropLast(6))) == nil {
                        guard try child.hasPrefix(Digests.sha256Hex(member.data()).prefix(16) + "-")
                        else { throw CleanupNode.Issue.unsafe }
                    }
                    add(member, "imported evidence")
                }
            } else {
                guard !file.directory,
                    [
                        "actions.sqlite", "actions.sqlite-wal", "actions.sqlite-shm", "actions.sqlite-journal",
                        "results.jsonl", "summary.md", "pair-sessions.jsonl", "apple-evidence.jsonl", "attempts.jsonl",
                        "local-sensitive.json",
                    ].contains(name)
                else { throw CleanupNode.Issue.unsafe }
                if name == "apple-evidence.jsonl" {
                    let events = try file.data().split(separator: 10).compactMap {
                        try? JSONDecoder().decode(X1Event.self, from: Data($0))
                    }
                    for d in ["mac", "iphone", "ipad"] {
                        for action in ["build", "test"]
                        where VerifyAppleEvidence.pending(events, device: d, action: action) != nil {
                            pending += 1
                        }
                        for event in events where event.device == d {
                            if let folder = run.x1?.folder, !event["folderID"].isEmpty {
                                let key = folder + "/" + d
                                if let prior = bindings[key], prior != event["folderID"] {
                                    problems.insert("destination dispute")
                                }
                                bindings[key] = event["folderID"]
                            }
                            if d != "mac", event["deviceSHA256"].wholeMatch(of: /[a-f0-9]{64}/) != nil {
                                devices.insert(d + "-" + event["deviceSHA256"].prefix(10))
                            }
                        }
                    }
                }
            }
            add(file, "run files and ledgers")
        }
        add(meta, "run metadata")
        add(dir, run.mode.rawValue + " runs")
    }

    static func exported(_ file: CleanupNode) throws -> Bool {
        if !file.directory && file.name.hasSuffix(".jsonl") {
            let data = try file.data()
            guard data.last == 10 else { return false }
            let lines = data.dropLast().split(separator: 10, omittingEmptySubsequences: false)
            return !lines.isEmpty
                && lines.allSatisfy { line in
                    guard let row = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                        let run = row["runID"] as? String, (try? VerifyRunID(run)) != nil, row["eventID"] is String,
                        row["caseID"] is String, row["status"] is String
                    else { return false }
                    if let origin = row["origin"] as? [String: Any] {
                        return origin["runID"] as? String == run && origin["caseID"] is String
                            && origin["installationMarker"] is String && origin["productFingerprint"] is String
                            && row["check"] is String && row["details"] is [String: String]
                    }
                    guard let record = try? JSONDecoder().decode(VerifyResultRecord.self, from: Data(line)) else {
                        return false
                    }
                    return record.harnessVersion.hasSuffix("; harness test plan X1") && record.buildAction != nil
                        && record.installationToken != nil && record.productFingerprint != nil
                }
        }
        guard !file.directory, file.name.hasSuffix(".json"),
            let obj = try? JSONSerialization.jsonObject(with: file.data()) as? [String: Any],
            obj["format"] as? String == "lisa-verify-redacted-export",
            let version = obj["version"] as? Int, version == 1 || (version == 2 && obj["x1"] is [String: Any]),
            let id = obj["run"] as? String, (try? VerifyRunID(id)) != nil,
            VerifyMode(rawValue: obj["mode"] as? String ?? "") != nil,
            (obj["harnessVersion"] as? String)?.hasPrefix("lisa-verify ") == true,
            obj["commit"] is String, obj["results"] is [Any], obj["actions"] is [Any]
        else { return false }
        return true
    }

    mutating func exports(_ root: CleanupNode, scope: CleanupScope, tools: any CleanupPlatform, depth: Int = 0) throws {
        if root.directory && !root.name.hasSuffix(".xcresult") {
            guard depth < 8 else { throw CleanupNode.Issue.unsafe }
            for name in try root.names() {
                if name.hasPrefix(".") {
                    residuals.insert("hidden export entries preserved")
                    continue
                }
                guard let entry = try CleanupNode.find(root.path + "/" + name) else { throw CleanupNode.Issue.changed }
                try exports(entry, scope: scope, tools: tools, depth: depth + 1)
            }
        } else if try root.directory || Self.exported(root) || CleanupArchive.buildLog(root) {
            if root.path.hasPrefix(scope.repo + "/") {
                let relative = String(root.path.dropFirst(scope.repo.count + 1))
                guard relative.hasPrefix("OwnerTests-Results/"),
                    try tools.git(["ls-files", "--", relative], in: scope.repo).isEmpty
                else {
                    problems.insert("tracked export")
                    return
                }
            }
            if root.directory {
                do {
                    for file in try CleanupArchive.bundle(root, tools: tools) {
                        add(file, "archived proof test entries")
                    }
                } catch { residuals.insert("unverified historical test bundle preserved") }
            } else {
                add(root, "proof exports and build reports")
            }
        } else {
            residuals.insert("unverified external export preserved")
        }
    }
}
