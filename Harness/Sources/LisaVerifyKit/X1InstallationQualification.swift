import Foundation

/// One immutable issuance order. The latest slot stays current even when it has no usable evidence.
public struct X1InstallationQualification: Sendable {
    public static let platforms = ["mac": "macOS", "iphone": "iOS", "ipad": "iPadOS"]
    public static let cases = ["mac": "OV-APPLE-X1-01", "iphone": "OV-APPLE-X1-02", "ipad": "OV-APPLE-X1-03"]
    public let verdict, reason: String
    public let sequence: Int
    public let current, marker, peerID: String?
    public let build: X1Event?
    public let integrity, disputed, releasable: Bool
    public let qualifiedIDs: [String: String]
    public let qualified: [String: String]
    public static func token(_ events: [X1Event], device: String) -> String? {
        events.last { $0.kind == "install" && $0.device == device }?["token"]
    }
    public static func issue(_ run: VerifyRun, store: VerifyRunStore, device: String, replace: Bool = false) throws
        -> String
    {
        let events = try store.events(run)
        let q = try Self(run, store: store, device: device)
        guard Self.platforms[device] != nil, q.integrity, let build = q.build,
            events.last(where: { $0.device == device && $0.kind == "preflight" })?["status"] == "ready"
        else { throw VerifyError.store("installation needs an accepted, ready build and intact journal") }
        if !replace, let t = q.current { return t }
        let token = UUID().uuidString
        try store.append(
            X1Event(
                "install", device: device,
                [
                    "token": token, "sequence": String(q.sequence + 1),
                    "commit": run.commit, "run": run.id.text, "buildAction": build["buildAction"],
                    "fingerprint": build["fingerprint"],
                ]), to: run)
        return token
    }
    public init(_ run: VerifyRun, store: VerifyRunStore, device: String) throws {
        try X1ResultCopy.audit(run, store: store, filesystemOnly: true)
        try self.init(run, store: store, device: device, events: store.events(run))
    }

    init(_ run: VerifyRun, store: VerifyRunStore, device: String, events: [X1Event]) throws {
        let all = events.filter { $0.device == device }
        let builds = all.filter { $0.kind == "build" }
        let accepted = builds.filter { $0["status"] == "accepted" }
        let product = accepted.first
        build = product
        var fail = builds.contains {
            $0["status"] == "failed" && ["x1-cli", "log-paths"].contains($0["attribution"])
                && $0["destination"] == "proven" && $0["class"] == "compile-link"
        }
        var seen: [Int: X1Event] = [:]
        var tokens = Set<String>()
        var intact = true
        for e in all where e.kind == "install" {
            guard let n = Int(e["sequence"]), n > 0 else {
                intact = false
                continue
            }
            if let old = seen[n], old == e { continue }
            guard n == seen.count + 1, !e["token"].isEmpty, tokens.insert(e["token"]).inserted,
                e["run"] == run.id.text, e["commit"] == run.commit, e["buildAction"] == product?["buildAction"],
                e["fingerprint"] == product?["fingerprint"]
            else {
                intact = false
                continue
            }
            seen[n] = e
        }
        integrity = intact
        sequence = seen.count
        let latest = seen[seen.count]?["token"]
        current = latest
        let records = try store.results(of: run.id).filter {
            $0.runID == run.id.text && $0.caseID == Self.cases[device] && $0.platform == Self.platforms[device]
        }
        var conflict = accepted.count > 1
        var identities = [String: String]()
        var valid = [String: String]()
        var latestMarker: String?
        var identity: String?
        var mayRelease = false
        for key in tokens {
            let reads = all.filter { $0.kind == "installed" && $0["token"] == key }
            let contrary =
                reads.contains { $0["status"] == "mismatch" }
                || reads.drop(while: { $0["status"] != "match" }).contains { $0["status"] == "missing" }
            let canRead = device == "mac" || reads.last?["status"] == "match"
            let checks = records.filter { $0.installationToken == key }
            let markers = Set(checks.compactMap(\.installationMarker).filter { !$0.isEmpty })
            let peers = Set(checks.compactMap(\.deviceID).filter { !$0.isEmpty })
            var mismatch = contrary || markers.count > 1 || peers.count > 1
            var pass = false
            for r in checks {
                guard let product, let action = r.buildAction, let fingerprint = r.productFingerprint else { continue }
                guard r.commit == run.commit, action == product["buildAction"], fingerprint == product["fingerprint"]
                else {
                    mismatch = true
                    continue
                }
                if device == "mac" {
                    guard let path = r.launchedPath, let id = r.bundleIdentifier, let short = r.shortVersion,
                        let version = r.bundleVersion
                    else { continue }
                    guard path == product["app"], id == run.x1?.bundleID, short == product["shortVersion"],
                        version == product["bundleVersion"]
                    else {
                        mismatch = true
                        continue
                    }
                }
                guard let m = r.installationMarker, !m.isEmpty else { continue }
                if r.status == .fail { fail = true }
                if r.status == .pass { pass = true }
            }
            if !mismatch, canRead, pass, let m = markers.first, let peer = peers.first {
                valid[key] = m
                identities[key] = peer
            }
            if key == latest {
                conflict = conflict || mismatch
                latestMarker = markers.first
                identity = peers.first
                mayRelease = canRead && !mismatch
            }
        }
        let ready = all.last(where: { $0.kind == "preflight" })?["status"] == "ready"
        marker = latestMarker
        peerID = identity
        qualifiedIDs = identities
        qualified = valid
        disputed = conflict
        let copiesBlocked = X1ResultCopy.blocked(all)
        releasable = !copiesBlocked && intact && mayRelease && ready && !conflict
        if fail {
            verdict = "FAIL"
            reason = "attributed compile, link or self-check failure"
        } else if !intact || conflict {
            verdict = "evidence mismatch"
            reason = intact ? "disputed installation or product" : "broken installation journal"
        } else if copiesBlocked {
            verdict = "waiting"
            reason = "historical result integrity unresolved"
        } else if ready, let latest, valid[latest] != nil {
            verdict = "PASS"
            reason = "current installation qualified"
        } else {
            verdict = "waiting"
            if product == nil {
                reason = builds.last?["reason"] ?? "build required"
            } else if !ready {
                reason = "strict preflight required"
            } else if !mayRelease {
                reason = "installed comparison required"
            } else {
                reason = "self-check required"
            }
        }
    }
}
