import Foundation

/// A-7. Inputs from checked xcresulttool operations are optional independently.
/// A missing tool output is never an empty manifest or proof of a crash.
public struct VerifyXcresultSummary {
    public var summary: Data?
    public var tests: Data?
    public var attachments: [String: String]?
    public var actionID: String?
    public init(summary: Data? = nil, tests: Data? = nil, attachments: [String: String]? = nil, actionID: String? = nil)
    {
        self.summary = summary
        self.tests = tests
        self.attachments = attachments
        self.actionID = actionID
    }
    public static let methods = Set([
        "ProofSmokeUITests/testProofLaunchesWithBannerAreasAndRunContext",
        "ProofSmokeUITests/testPlanExpandsLisaProofSettings",
    ])
    public static let names = ["lisa-proof-app-build", "lisa-proof-commit", "lisa-proof-expansion-target"]

    public func evaluate(_ target: X1LaunchTarget, build: X1Event, commit: String) -> [String: String] {
        typealias Object = [String: Any]
        let summaryJSON = summary.flatMap { try? JSONSerialization.jsonObject(with: $0) as? Object }
        let summary = summaryJSON ?? [:]
        let tree = tests.flatMap { try? JSONSerialization.jsonObject(with: $0) as? Object }
        var facts = [
            "attribution": "location", "buildAction": build["buildAction"], "fingerprint": build["fingerprint"],
        ]
        var contradictions = [String]()
        var missing = [String]()
        func require(_ key: String, _ match: Bool?) {
            if let match {
                facts[key] = match ? "matches" : "differs"
                if !match { contradictions.append(key) }
            } else {
                facts[key] = "unavailable"
                missing.append(key)
            }
        }
        if let start = (summary["startTime"] as? NSNumber)?.doubleValue, start > 0 && start < 4_102_444_800 {
            facts["startedAt"] = VerifyClock.wallClock(Date(timeIntervalSince1970: start))
        }
        facts["actionID"] = actionID ?? summary["actionID"] as? String
        let result = summary["result"] as? String
        let failures = summary["testFailures"] as? [Object] ?? []
        let errors = failures.compactMap { $0["failureText"] as? String }.joined(separator: " ").lowercased()
        if let system = summary["systemFailures"] as? [Object] { facts["systemFailures"] = String(system.count) }
        let crashed =
            result == "Crashed" || summary["runnerCrashed"] as? Bool == true || errors.contains("runner exited")
            || errors.contains("runner crashed")
        var failed =
            result == "Failed" || !failures.isEmpty || (summary["failedTests"] as? Int ?? 0) > 0
            || (summary["systemFailures"] as? [Object])?.isEmpty == false
        let complete = result == "Passed" && !crashed && !failed
        let configurations = summary["devicesAndConfigurations"] as? [Object] ?? []
        if configurations.count > 1 { require("multipleDestinations", false) }
        let selected = configurations.first
        let targetInfo = selected?["device"] as? Object
        let config = selected?["testPlanConfiguration"] as? Object
        require("configuration", (config?["configurationName"] as? String).map { $0 == "X1" })
        let platform = targetInfo?["platform"] as? String
        require("platform", platform.map { $0 == target.os || (target == .ipad && $0 == "iOS") })
        if target != .mac {
            require("deviceFamily", (targetInfo?["modelName"] as? String).map { $0.hasPrefix(target.family) })
            require(
                "destination",
                (targetInfo?["deviceId"] as? String).map { VerifyAppleEvidence.deviceHash($0) == build["deviceSHA256"] }
            )
        }
        var plans = Set<String>()
        var targets = Set<String>()
        var names = Set<String>()
        var passed = Set<String>()
        var allTests = 0
        if let planName = summary["testPlanName"] as? String { plans.insert(planName) }
        func visit(_ nodes: [Object]) {
            for node in nodes {
                let type = (node["nodeType"] as? String ?? "").lowercased()
                if let name = node["name"] as? String {
                    if type == "test plan" { plans.insert(name) }
                    if type.contains("test bundle") || type == "test target" { targets.insert(name) }
                }
                if type == "test case" {
                    allTests += 1
                    let state = node["result"] as? String
                    if state == "Failed" { failed = true }
                    if var id = node["nodeIdentifier"] as? String {
                        if id.hasSuffix("()") { id.removeLast(2) }
                        if id.hasPrefix(target.runner + "/") { id.removeFirst(target.runner.count + 1) }
                        names.insert(id)
                        if state == "Passed" { passed.insert(id) }
                    }
                }
                if let children = node["children"] as? [Object] { visit(children) }
            }
        }
        let nodes = tree?["testNodes"] as? [Object]
        if let nodes { visit(nodes) }
        require("planName", plans.isEmpty ? nil : plans == [target.plan])
        require("runner", targets.isEmpty ? nil : targets == [target.runner])
        let contrary =
            !names.isSubset(of: Self.methods)
            || (complete && nodes != nil && allTests == names.count && names != Self.methods)
        facts["tests"] = names.intersection(Self.methods).sorted().joined(separator: ",")
        require("selection", contrary ? false : names == Self.methods && passed == names ? true : nil)
        if complete, let count = summary["totalTestCount"] as? Int, count != Self.methods.count {
            require("testCount", false)
        }
        facts["plan"] = contradictions.isEmpty ? (missing.isEmpty ? "matches" : "unavailable") : "differs"
        let expected = [build["buildAction"] + " " + commit + " " + build["fingerprint"], commit, "LisaProof"]
        for (key, value) in zip(Self.names, expected) {
            require(key, attachments?[key].map { $0 == value })
        }
        if attachments?["lisa-proof-app-build"] != nil { facts["attribution"] = "app-build" }
        let absent = complete && attachments != nil && Self.names.contains(where: { attachments?[$0] == nil })
        let incomplete = summaryJSON == nil || nodes == nil || attachments == nil
        facts["tooling"] = String(incomplete)
        facts["readability"] = incomplete ? "partial" : "readable"
        facts["attachments"] =
            attachments == nil
            ? "unavailable"
            : absent ? "missing" : Self.names.allSatisfy { facts[$0] == "matches" } ? "matches" : "differs"
        facts["mismatches"] = contradictions.joined(separator: ", ")
        facts["missing"] = missing.joined(separator: ", ")
        if crashed {
            facts["outcome"] = "crashed"
            facts["reason"] = "runner crashed"
        } else if failed || absent {
            facts["outcome"] = "failed"
            facts["reason"] = absent ? "attachments missing on a passing run" : "test or system failure"
        } else if !contradictions.isEmpty {
            facts["outcome"] = "mismatch"
            facts["reason"] = "evidence mismatch: " + contradictions.joined(separator: ", ")
        } else if complete && missing.isEmpty && facts["startedAt"] != nil && facts["actionID"]?.isEmpty == false {
            facts["outcome"] = "passed"
            facts["reason"] = "accepted, pending qualification"
        } else {
            facts["outcome"] = "unresolved-tooling"
            facts["reason"] = incomplete ? "unreadable result" : "incomplete required evidence"
        }
        return facts
    }
}
