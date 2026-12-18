import Foundation
import LisaCrypto

struct CleanupScope {
    let home, tries, base, repo: String
    let exports, destinations: [String]
    var shared: [String] = []
    var devicesFirst = false
    var resuming = false
    var marker: String {
        let fields =
            [home, tries, base, repo] + exports.sorted() + [""] + destinations.sorted() + [""] + shared.sorted()
        return CleanupGate.prefix + Digests.sha256Hex(fields.joined(separator: "\0"))
    }

    func inventory(tools: any CleanupPlatform) throws -> CleanupInventory {
        var result = CleanupInventory()
        for path in [home, tries, base, repo] + exports + shared {
            guard !path.split(separator: "/").contains(".git"), !path.hasPrefix(repo + "/.tmp/") else {
                throw CleanupNode.Issue.unsafe
            }
            _ = try CleanupNode.find(path)
        }
        for path in exports {
            guard path != CleanupGate.user,
                ![home, tries, base, repo].contains(where: { $0 == path || $0.hasPrefix(path + "/") }),
                !path.hasPrefix(repo + "/"), !path.hasPrefix(tries + "/"), !path.hasPrefix(home + "/runs/")
            else {
                throw CleanupNode.Issue.unsafe
            }
        }
        for device in destinations {
            guard device.wholeMatch(of: /(sim|mac|iphone|ipad)-[0-9]{1,5}/) != nil else {
                throw CleanupNode.Issue.unsafe
            }
            result.devices.insert(device)
        }
        result.reachability = tools.reachability()
        for (key, value) in result.reachability where value == "installed proof" { result.devices.insert(key) }
        do { try result.inspectStore(self) } catch { result.problems.insert("run store or lock") }
        let storeEntries = result.entries
        result.entries = []
        do { try result.workspaces(self, tools: tools) } catch { result.problems.insert("unverified try provenance") }
        for path in [repo + "/OwnerTests-Results"] + exports {
            do {
                if let root = try CleanupNode.find(path) { try result.exports(root, scope: self, tools: tools) }
            } catch { result.problems.insert("unavailable or unsafe exports") }
        }
        for path in shared {
            do {
                if let root = try CleanupNode.find(path) { try result.sharedProducts(root, scope: self) }
            } catch { result.problems.insert("shared product or project attribution") }
        }
        result.entries += storeEntries
        let paths = result.entries.map(\.path)
        if Set(paths).count != paths.count { result.problems.insert("overlapping selections") }
        return result
    }
}

/// Two explicit phases let each sandbox clear its own protected resources while the host retains deployment support.
public enum OwnerCleanup {
    public static func run(
        home: String?, destinations: [String], exports: [String], cleared: [String], apply: Bool, challenge: String?,
        shared: [String], devicesFirst: Bool
    )
        throws -> Bool
    {
        let env = ProcessInfo.processInfo.environment
        let user = CleanupGate.user
        let scope = CleanupScope(
            home: home ?? env["LISA_VERIFY_HOME"] ?? user + "/LisaVerify",
            tries: env["LISA_X1_TRY_ROOT"] ?? user + "/LisaVerify/x1a3",
            base: env["LISA_X1_WORKTREE_ROOT"] ?? user, repo: FileManager.default.currentDirectoryPath,
            exports: exports, destinations: destinations, shared: shared, devicesFirst: devicesFirst)
        do {
            return try perform(
                scope, gate: CleanupGate(comprehensive: true), tools: CleanupTools(),
                cleared: Set(cleared), apply: apply, challenge: challenge, say: { print($0) },
                confirm: { answer in
                    print(
                        "Stop all proof, build and verification processes. Permanently lose evidence, results, identities, enrollment, installation qualifications and session continuity. Abandon all outstanding checkpoints."
                    )
                    print("After stopping writers, type \(answer)")
                    fflush(nil)
                    return readLine()
                })
        } catch {
            throw VerifyError.store(
                "BLOCKED or INTERRUPTED · check locks, permissions and inventory. Repeat cleanup --all with the same roots. See CLEANUP.md"
            )
        }
    }

    static func perform(
        _ selection: CleanupScope, gate: CleanupGate, tools: any CleanupPlatform, cleared: Set<String>,
        apply: Bool, challenge: String? = nil, say: (String) -> Void, confirm: (String) throws -> String?
    ) throws -> Bool {
        var scope = selection
        let markers = try gate.markers()
        guard markers.isEmpty || markers == [scope.marker] else {
            say("INTERRUPTED · restore the same checkout, roots, exports and declared destinations")
            return false
        }
        scope.resuming = !markers.isEmpty
        let path = gate.root.path + "/" + scope.marker
        let marker = try CleanupNode.find(path)
        if scope.resuming {
            guard let marker, marker.directory else { throw CleanupNode.Issue.unsafe }
            say("INTERRUPTED or pending · evidence abandoned")
        }
        var plan = try scope.inventory(tools: tools)
        let detected = plan
        var remembered = [CleanupNode]()
        if let marker {
            for alias in try marker.names() {
                guard alias.wholeMatch(of: /(mac|ipad|iphone|sim)(-[a-f0-9]{1,10})?/) != nil,
                    let entry = try CleanupNode.find(path + "/" + alias), try entry.names().isEmpty
                else { throw CleanupNode.Issue.unsafe }
                remembered.append(entry)
                plan.devices.insert(alias)
            }
        }
        say(
            "Host · \(plan.runs.count) runs · \(plan.trees.count) Git registrations · \(plan.ledgers.count) try ledgers · \(plan.locks.count) locks · \(plan.pending) outstanding checkpoints"
        )
        for key in plan.categories.keys.sorted() { say("\(key) · \(plan.categories[key]!)") }
        for device in plan.reachability.keys.sorted() { say("\(device) · \(plan.reachability[device]!)") }
        for d in plan.devices.sorted() {
            say("\(d) · " + (cleared.contains(d) ? "owner-reported only" : "OWNER ACTION REQUIRED · LisaProofCleanup"))
        }
        say(
            "Review historical groups, other containers, simulators, shared products, external copies, backups and OS logs separately. No device credit."
        )
        if plan.empty { say("Host selections · ALREADY ABSENT") }
        for issue in plan.problems.sorted() { say("BLOCKED · \(issue)") }
        for issue in plan.residuals.sorted() { say("UNVERIFIED · \(issue)") }
        let locks = try plan.locks.map { try CleanupLease($0) }
        defer { withExtendedLifetime(locks) {} }
        if let challenge {
            guard challenge.wholeMatch(of: /[A-F0-9]{8}/) != nil, !apply, plan.active.isEmpty,
                !remembered.isEmpty
            else {
                say("BLOCKED · complete host abandonment first")
                return false
            }
            say("For this device inspection only · " + CleanupConsent.response(challenge))
            return true
        }
        if plan.reachability["writer"] != nil {
            say("BLOCKED · quit Xcode and stop proof processes before host cleanup")
            return false
        }
        if !apply {
            say("Preview only · nothing removed")
            return plan.problems.isEmpty && plan.residuals.isEmpty
        }
        guard plan.problems.isEmpty || (scope.devicesFirst && cleared.isEmpty) else {
            say("BLOCKED · ownership review required. No changes made. See CLEANUP.md")
            return false
        }
        let finish = scope.resuming && plan.active.isEmpty && Set(remembered.map(\.name)) == plan.devices
        if finish && (cleared != plan.devices || !plan.problems.isEmpty || scope.devicesFirst) {
            say("BLOCKED · resolve inventory and report each cleared destination with --cleared")
            return false
        }
        guard finish || cleared.isEmpty else {
            say("BLOCKED · confirm host abandonment first")
            return false
        }
        if scope.devicesFirst {
            say("Protected cleanup only · leave unresolved host resources under the abandonment lock")
        }
        let answer = (scope.devicesFirst ? "STOPPED ABANDON " : "STOPPED DISCARD ") + UUID().uuidString.prefix(8)
        guard try confirm(String(answer)) == answer else {
            say("CANCELLED")
            return false
        }
        guard try gate.markers() == markers, try CleanupNode.find(path) == marker,
            try scope.inventory(tools: tools) == detected
        else { throw CleanupNode.Issue.changed }
        if !finish {
            if !scope.resuming { try gate.abandon(scope.marker) }
            try gate.remember(plan.devices, in: scope.marker)
            for file in plan.active { try CleanupGate.disable(file) }
            say(
                "Evidence abandoned · OWNER ACTION REQUIRED · clear protected data on every destination before host removal"
            )
            return false
        }
        // Delete selected deployments first, provenance last. A crash leaves the gate closed.
        for tree in plan.trees { try tree.remove(repo: scope.repo, tools: tools) }
        for file in plan.entries { try file.remove() }
        for file in plan.locks + plan.ledgers { try file.remove() }
        let after = try scope.inventory(tools: tools)
        guard after.empty, after.devices.isSubset(of: cleared), let marker else {
            say("STILL PRESENT · inspect and resume")
            return false
        }
        for alias in remembered { try alias.remove() }
        try marker.remove()
        guard try gate.markers().isEmpty else { throw CleanupNode.Issue.changed }
        for key in plan.categories.keys.sorted() { say(key + " · REMOVED AND VERIFIED") }
        say(
            "Selected host resources verified absent. Devices owner-reported only. External and system resources UNVERIFIED."
        )
        return plan.residuals.isEmpty && after.residuals.isEmpty
    }
}
