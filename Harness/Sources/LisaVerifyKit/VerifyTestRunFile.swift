import Foundation

/// Resolve a single Build/Products, then compare plan data independently of product identity.
public enum VerifyTestRunFile {
    public static func resolve(_ target: X1LaunchTarget, dd: URL, log: [String: String], commit: String) throws
        -> [String: String]
    {
        let fm = FileManager.default
        let roots = [dd] + (try fm.contentsOfDirectory(at: dd, includingPropertiesForKeys: nil))
        let products = roots.map {
            $0.appendingPathComponent("Build/Products/" + target.configuration + "/LisaProof.app")
        }
        .filter { fm.fileExists(atPath: $0.path) }
        guard products.count == 1, let candidate = products.first else {
            throw VerifyError.invalidInput("expected exactly one matching product in DerivedData")
        }
        let app = try VerifyAppleEvidence.existing(candidate, directory: true)
        guard log["codeSign"] == app.path || (log["codeSign"] == nil && log["attribution"] == "x1-cli") else {
            throw VerifyError.invalidInput("CodeSign path disagrees with product")
        }
        let parent = app.deletingLastPathComponent().deletingLastPathComponent()
        let files = try fm.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("LisaProof_\(target.plan)_") && $0.pathExtension == "xctestrun" }
        guard files.count == 1, let file = files.first,
            file.lastPathComponent.hasPrefix("LisaProof_\(target.plan)_\(target.platform)")
        else {
            throw VerifyError.invalidInput(
                "expected one matching xctestrun, found \(files.count): "
                    + files.map(\.lastPathComponent).sorted().joined(separator: ", "))
        }
        _ = try VerifyAppleEvidence.existing(file, directory: false)
        let data = try VerifyAppleEvidence.stableBytes(file)
        let plan = try VerifyAppleEvidence.plist(data)
        var values = [
            "plan": "unavailable", "planName": target.plan, "app": app.path, "testRun": file.path,
            "testRunDigest": VerifyAppleEvidence.digest(data),
        ]
        guard (plan["__xctestrun_metadata__"] as? [String: Any])?["FormatVersion"] as? Int == 2,
            let configurations = plan["TestConfigurations"] as? [[String: Any]], configurations.count == 1,
            let configuration = configurations.first, configuration["IsEnabled"] as? Bool != false,
            let targets = configuration["TestTargets"] as? [[String: Any]]
        else { return values }
        let names = targets.compactMap { $0["BlueprintName"] as? String }
        guard names.count == targets.count else { return values }
        guard names == [target.runner], let runner = targets.first,
            runner["IsUITestBundle"] as? Bool != false, runner["IsEnabled"] as? Bool != false
        else {
            values["targets"] = "differs"
            values["plan"] = "differs"
            return values
        }
        guard runner["IsUITestBundle"] as? Bool == true else { return values }
        values["targets"] = "matches"
        values["runner"] = target.runner
        if let path = runner["UITargetAppPath"] as? String, path.hasPrefix("__TESTROOT__/") || path.hasPrefix("/") {
            let expanded = path.replacingOccurrences(of: "__TESTROOT__", with: parent.path)
            values["testedApp"] =
                URL(fileURLWithPath: expanded).resolvingSymlinksInPath().standardizedFileURL.path == app.path
                ? "matches" : "differs"
        } else {
            values["testedApp"] = "unavailable"
        }
        if let arguments = runner["CommandLineArguments"] {
            values["arguments"] = (arguments as? [String]).map { $0.isEmpty ? "matches" : "differs" } ?? "unavailable"
        } else {
            values["arguments"] = "matches"
        }
        let env = runner["EnvironmentVariables"] as? [String: Any]
        for (key, literal, expanded) in [
            ("LISA_PROOF_COMMIT", "$(LISA_PROOF_COMMIT)", commit),
            ("LISA_PROOF_EXPANSION_TARGET", "$(PRODUCT_NAME)", "LisaProof"),
        ] {
            if let value = env?[key] as? String {
                values[key] = value == literal ? "expanded at run time" : value == expanded ? "matches" : "differs"
            } else {
                values[key] = "unavailable"
            }
        }
        values["expansionTarget"] = values["LISA_PROOF_EXPANSION_TARGET"]
        let comparisons = ["arguments", "testedApp", "LISA_PROOF_COMMIT", "LISA_PROOF_EXPANSION_TARGET"].map {
            values[$0]
        }
        if comparisons.contains("differs") {
            values["plan"] = "differs"
            return values
        }
        guard !comparisons.contains("unavailable") else { return values }
        values["plan"] = "matches"
        values["configuration"] = target.configuration
        let (info, identity) = try metadata(app, target: target)
        guard info["LisaProofCommit"] as? String == commit, identity["commit"] as? String == commit,
            ["buildAction", "platform", "sdk", "model"].allSatisfy({ identity[$0] as? String == log[$0] }),
            identity["deviceSHA256"] as? String == log["identityDeviceSHA256"]
        else {
            throw VerifyError.invalidInput("product identity differs from build evidence")
        }
        values["shortVersion"] = info["CFBundleShortVersionString"] as? String
        values["bundleVersion"] = info["CFBundleVersion"] as? String
        values["fingerprint"] = try VerifyBundleFingerprint.compute(app)
        return values
    }

    static func metadata(_ app: URL, target: X1LaunchTarget) throws -> ([String: Any], [String: Any]) {
        let info = app.appendingPathComponent(target == .mac ? "Contents/Info.plist" : "Info.plist")
        let identity = app.appendingPathComponent(
            (target == .mac ? "Contents/Resources/" : "") + "LisaProofBuildIdentity.plist")
        return (
            try VerifyAppleEvidence.plist(Data(contentsOf: info)),
            try VerifyAppleEvidence.plist(Data(contentsOf: identity))
        )
    }
}

extension VerifyAppleEvidence {
    /// Both hand attachment and the in-process CLI issue a durable reservation before reading the log.
    public static func attach(
        _ run: VerifyRun, store: VerifyRunStore, target: X1LaunchTarget, device: String?, log: URL, dd: URL,
        exit: Int?, cliReceipt: String? = nil, read: X1BundleAttribution.Reader = { _ in .init() },
        plans: () -> String = { "" }
    ) throws -> X1Event {
        try X1RunSetup.bind(run, store: store)
        try target.validate(device)
        let key = target.rawValue
        let events = try store.events(run)
        try requireUnused(events, target: target)
        let folder = try X1RunSetup.deviceFolder(run, device: key)
        let binding = try folderID(folder)
        let intent: String
        if let cliReceipt {
            guard let receipt = events.last(where: { $0.device == key && $0.kind == "receipt" }),
                receipt.id == cliReceipt, receipt["state"] == "finalized", receipt["folderID"] == binding,
                receipt["logPath"] == log.path, receipt["dd"] == dd.path
            else {
                throw VerifyError.invalidInput("missing CLI build reservation")
            }
            intent = cliReceipt
        } else {
            guard let checkpoint = pending(events, device: key, action: "build"), checkpoint["folderID"] == binding,
                !events.contains(where: { $0.device == key && $0.kind == "receipt" })
            else {
                throw VerifyError.invalidInput("unused matching hand-build checkpoint required")
            }
            intent = checkpoint.id
        }
        try store.append(X1Event("attachment", device: key, ["checkpoint": intent]), to: run)
        var facts: [String: String] = [:]
        do {
            try X1ResultCopy.audit(run, store: store, read: read)
            let input = try existing(log, directory: false)
            let data = try stableBytes(input)
            guard dd.path == folder.appendingPathComponent("dd").path else {
                throw VerifyError.invalidInput("foreign DerivedData")
            }
            if FileManager.default.fileExists(atPath: dd.path) { _ = try existing(dd, directory: true) }
            facts = VerifyBuildLog.evaluate(
                data, path: input.path, dd: dd.path, run: run, target: target, device: device, exit: exit,
                events: events)
            if target == .mac { facts["showTestPlans"] = plans() }
            if facts["status"] == "candidate" {
                guard try !X1ResultCopy.blocked(store.events(run).filter { $0.device == key }) else {
                    throw VerifyError.store("result copy integrity unresolved. Preserve diagnostics")
                }
                _ = try existing(dd, directory: true)
                facts["plan"] = "unavailable"
                let product = try VerifyTestRunFile.resolve(target, dd: dd, log: facts, commit: run.commit)
                facts.merge(product) { _, new in new }
                guard facts["plan"] == "matches" else {
                    throw VerifyError.invalidInput(
                        facts["plan"] == "differs" ? "test plan differs" : "test plan evidence unavailable")
                }
                guard let app = facts["app"] else { throw VerifyError.invalidInput("missing app") }
                let script = try writeScript(run, store: store, device: key, folderID: binding, app: app)
                facts["script"] = script.path
                facts["status"] = "accepted"
                facts["reason"] =
                    facts["identityOccurrences"] == "1"
                    ? "accepted. Strict preflight required"
                    : "accepted repeated identical window build identity. Strict preflight required"
            }
        } catch {
            facts["status"] = "refused"
            let reason = (error as? VerifyError)?.description ?? "unreadable or invalid attachment"
            facts["reason"] =
                reason.hasPrefix("expected one matching xctestrun") ? "expected exactly one matching xctestrun" : reason
            facts["localReason"] = reason
        }
        facts["folderID"] = binding
        facts["checkpoint"] = intent
        let event = X1Event("build", device: key, facts)
        try store.append(event, to: run)
        return event
    }
}
