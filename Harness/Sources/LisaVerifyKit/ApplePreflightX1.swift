// X1 checks the signed product before testing and the installed app independently afterwards.
import Foundation

public enum ApplePreflightX1 {
    public struct Signature {
        let verified: Bool
        let authority: String
        let signed, profile: Data
        let localDevice: String?
        public init(verified: Bool, authority: String, signed: Data, profile: Data, localDevice: String? = nil) {
            self.verified = verified
            self.authority = authority
            self.signed = signed
            self.profile = profile
            self.localDevice = localDevice
        }
    }

    public static func judge(
        _ run: VerifyRun, target: X1LaunchTarget, build: X1Event, app: URL, device: String?,
        signature: Signature, now: Date = Date()
    ) -> [String: String] {
        var reasons: [String] = []
        var facts = ["buildAction": build["buildAction"], "acceptedFingerprint": build["fingerprint"]]
        func check(_ good: Bool, _ reason: String) {
            if !good { reasons.append(reason) }
        }
        do {
            guard let x = run.x1 else { throw VerifyError.store("missing setup") }
            let (info, identity) = try VerifyTestRunFile.metadata(app, target: target)
            check(
                info["CFBundleIdentifier"] as? String == x.bundleID, "CFBundleIdentifier isn't the configured bundle ID"
            )
            let platform = info["DTPlatformName"] as? String
            check(
                platform == target.platform && identity["platform"] as? String == target.platform,
                platform == "iphonesimulator" ? "Simulator product" : "wrong platform")
            check(
                identity["buildAction"] as? String == build["buildAction"] && app.path == build["app"],
                "wrong build action or path")
            check(
                info["LisaProofCommit"] as? String == run.commit && identity["commit"] as? String == run.commit,
                "wrong commit")
            check(
                ["shortVersion": "CFBundleShortVersionString", "bundleVersion": "CFBundleVersion"].allSatisfy {
                    !build[$0.key].isEmpty && info[$0.value] as? String == build[$0.key]
                }, "version metadata missing or changed")
            let digest = try VerifyBundleFingerprint.compute(app)
            facts["fingerprint"] = digest
            facts["fingerprintMatchesAttachment"] = String(digest == build["fingerprint"])
            facts["strictVerify"] = String(signature.verified)
            check(digest == build["fingerprint"], "product fingerprint changed")
            check(signature.verified, "codesign --verify --strict failed")
            let lines = signature.authority.components(separatedBy: .newlines)
            check(
                lines.first(where: { $0.hasPrefix("Authority=") })?.hasPrefix("Authority=Apple Development:") == true,
                "missing Apple Development authority")
            check(
                lines.filter { $0.hasPrefix("TeamIdentifier=") } == ["TeamIdentifier=" + x.team],
                "signing TeamIdentifier mismatch")
            facts["developmentAuthority"] = String(
                lines.first(where: { $0.hasPrefix("Authority=") })?.hasPrefix("Authority=Apple Development:") == true)
            facts["signingTeamMatches"] = String(
                lines.filter { $0.hasPrefix("TeamIdentifier=") } == ["TeamIdentifier=" + x.team])
            let mac = target == .mac
            let appKey = mac ? "com.apple.application-identifier" : "application-identifier"
            let debugKey = mac ? "com.apple.security.get-task-allow" : "get-task-allow"
            let signed = try VerifyAppleEvidence.plist(signature.signed)
            let identifier = signed[appKey] as? String ?? ""
            let prefix = String(identifier.prefix { $0 != "." })
            facts["appIDPrefixIsTeam"] = String(prefix == x.team)
            facts["appDebugGrant"] = (signed[debugKey] as? Bool).map(String.init)
            check(
                !prefix.isEmpty && !prefix.contains("*") && identifier == prefix + "." + x.bundleID,
                "signed application identifier")
            check(signed[debugKey] as? Bool == true, "the signed app doesn't claim get-task-allow")
            if let team = signed["com.apple.developer.team-identifier"] {
                facts["teamEntitlement"] = team as? String == x.team ? "matches" : "differs"
                check(team as? String == x.team, "signed team entitlement mismatch")
            } else {
                facts["teamEntitlement"] = "absent"
            }
            let profile = try VerifyAppleEvidence.plist(signature.profile)
            check((profile["TeamIdentifier"] as? [String])?.contains(x.team) == true, "profile TeamIdentifier")
            check((profile["ExpirationDate"] as? Date).map { $0 > now } == true, "profile ExpirationDate")
            check(
                (profile["ApplicationIdentifierPrefix"] as? [String])?.contains(prefix) == true,
                "profile ApplicationIdentifierPrefix")
            let entitlements = profile["Entitlements"] as? [String: Any]
            check(entitlements != nil, "profile Entitlements")
            let grant = entitlements?[appKey] as? String ?? ""
            let wildcard =
                grant.hasPrefix(prefix + ".") && grant.hasSuffix(".*") && grant.dropLast().allSatisfy { $0 != "*" }
                && !grant.contains("..") && identifier.hasPrefix(grant.dropLast())
            check(grant == identifier && !grant.isEmpty || wildcard, "profile application identifier")
            facts["profileTeamMatches"] = String((profile["TeamIdentifier"] as? [String])?.contains(x.team) == true)
            facts["appIDAuthorizedBy"] =
                wildcard ? "wildcard" : grant == identifier && !identifier.isEmpty ? "exact" : "unauthorized"
            facts["profileDebugGrant"] = (entitlements?[debugKey] as? Bool).map(String.init)
            let devices = profile["ProvisionedDevices"] as? [String]
            facts["deviceListedExplicitly"] =
                device.flatMap { id in devices.map { String($0.contains(id)) } } ?? "unavailable"
            if mac {
                check(device == nil, "omit the device identifier for My Mac")
                facts["macListed"] =
                    signature.localDevice.flatMap { id in devices.map { $0.contains(id) ? "yes" : "no" } } ?? "unknown"
                facts["thisMacListed"] = facts["macListed"]
            } else {
                check(entitlements?[debugKey] as? Bool == true, "the profile doesn't grant debugging")
                check(
                    device.map { devices?.contains($0) == true } == true,
                    "profile ProvisionedDevices missing or unlisted device")
                check(
                    device.map(VerifyAppleEvidence.deviceHash) == build["deviceSHA256"],
                    "conflicting destination evidence")
            }
            check(build["destination"] == "proven", "unproven destination")
        } catch { reasons.append("unreadable product, signature or profile") }
        facts["status"] = reasons.isEmpty ? "ready" : "stops"
        facts["reason"] = reasons.isEmpty ? "ready" : reasons.joined(separator: ", ")
        return facts
    }

    @discardableResult
    public static func preflight(
        _ run: VerifyRun, store: VerifyRunStore, target: X1LaunchTarget, app: URL, device: String?,
        sign: (URL, X1LaunchTarget) -> Signature
    ) throws -> X1Event {
        try target.validate(device)
        let key = target.rawValue
        let build = try VerifyAppleEvidence.accepted(store.events(run), device: key, ready: false)
        guard build["app"] == app.path else { throw VerifyError.invalidInput("expected accepted app path") }
        let facts = judge(run, target: target, build: build, app: app, device: device, signature: sign(app, target))
        let event = X1Event("preflight", device: key, facts)
        try store.append(event, to: run)
        if event["status"] == "ready" { _ = try X1InstallationQualification.issue(run, store: store, device: key) }
        return event
    }

    /// A checked devicectl JSON result. Preserve only comparisons, never app inventory or user identifiers.
    public static func comparison(_ json: Data?, bundle: String, device: String, build: X1Event) -> [String: String] {
        var facts = ["shortVersion": "unavailable", "bundleVersion": "unavailable"]
        func result(_ status: String, _ reason: String) -> [String: String] {
            facts["status"] = status
            facts["reason"] = reason
            return facts
        }
        guard let json, let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
            let info = root["info"] as? [String: Any], info["outcome"] as? String == "success",
            let payload = root["result"] as? [String: Any], let apps = payload["apps"] as? [[String: Any]],
            apps.allSatisfy({ ($0["bundleIdentifier"] as? String)?.isEmpty == false })
        else { return result("waiting", "installed application query unavailable") }
        facts["schema"] = "devicectl result.apps"
        facts["target"] = "explicit query"
        if let args = info["arguments"] as? [String], let index = args.firstIndex(of: "--device") {
            guard args.indices.contains(index + 1) else { return result("waiting", "unreadable destination") }
            if args[index + 1] != device { return result("mismatch", "contrary query destination") }
        }
        if let udid = payload["udid"] as? String, udid != device {
            return result("mismatch", "wrong physical destination")
        }
        if let id = payload["bundleIdentifier"] as? String, id != bundle {
            return result("mismatch", "contrary application identifier")
        }
        let matches = apps.filter { $0["bundleIdentifier"] as? String == bundle }
        facts["uniqueMatch"] = String(matches.count == 1)
        guard let match = matches.first else { return result("missing", "installed application absent") }
        guard matches.count == 1 else { return result("waiting", "ambiguous installed application") }
        facts["bundleIdentifier"] = "matches"
        var compared = false
        var malformed = false
        var mismatch = false
        // A-15: these CoreDevice version mappings still require verification on the signing Mac.
        for (field, key) in [("version", "shortVersion"), ("bundleVersion", "bundleVersion")] {
            guard let raw = match[field] else { continue }
            guard let value = raw as? String, !value.isEmpty, !build[key].isEmpty else {
                malformed = true
                continue
            }
            compared = true
            facts[key] = value == build[key] ? "matches" : "differs"
            mismatch = mismatch || value != build[key]
        }
        if mismatch { return result("mismatch", "installed version differs") }
        guard compared && !malformed else { return result("waiting", "installed versions unavailable") }
        return result("match", "installed match")
    }

    public static func installed(
        _ run: VerifyRun, store: VerifyRunStore, target: X1LaunchTarget, app: URL, device: String?,
        query: (String) -> Data?
    ) throws -> X1Event {
        let key = target.rawValue
        let events = try store.events(run)
        let build = try VerifyAppleEvidence.accepted(events, device: key)
        let q = try X1InstallationQualification(run, store: store, device: key)
        guard target != .mac, let device, let x = run.x1, let token = q.current, q.integrity, !q.disputed,
            VerifyAppleEvidence.pending(events, device: key, action: "test") == nil,
            app.path == build["app"], VerifyAppleEvidence.deviceHash(device) == build["deviceSHA256"]
        else {
            throw VerifyError.invalidInput(
                "check installation issuance, app, pending action and destination before querying")
        }
        var facts = [
            "token": token, "buildAction": build["buildAction"], "fingerprint": build["fingerprint"],
            "status": "waiting", "reason": "query pending", "deviceSHA256": build["deviceSHA256"],
        ]
        facts["intent"] =
            events.last(where: {
                $0.device == key && $0.kind == "checkpoint" && $0["action"] == "test" && $0["token"] == token
            })?.id
        facts["basis"] = facts["intent"] == nil ? "explicit installation confirmed" : "ended test intent"
        try store.append(X1Event("installed", device: key, facts), to: run)
        guard (try? VerifyBundleFingerprint.compute(app)) == build["fingerprint"] else {
            try store.append(
                X1Event("preflight", device: key, ["status": "stops", "reason": "product fingerprint changed"]), to: run
            )
            throw VerifyError.invalidInput("product fingerprint changed")
        }
        facts.merge(comparison(query(device), bundle: x.bundleID, device: device, build: build)) { _, new in new }
        let observation = X1Event("installed", device: key, facts)
        try store.append(observation, to: run)
        return observation
    }
}
