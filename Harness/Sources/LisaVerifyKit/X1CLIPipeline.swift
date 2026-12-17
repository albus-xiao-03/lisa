import Foundation

/// The Apple effect boundary. Tests drive this same sequence with synthetic storage.
public protocol X1Tools {
    func build(_ command: [String], log: FileHandle) throws -> Int
    func test(_ command: [String], log: FileHandle) throws -> Int
    func read(_ path: URL) -> VerifyXcresultSummary
    func signature(_ app: URL, _ target: X1LaunchTarget) -> ApplePreflightX1.Signature
    func plans() -> String
    func confirmEnded() -> Bool
    func report(_ message: String)
}

public enum X1CLIPipeline {
    private static func log(_ url: URL) throws -> FileHandle {
        let fd = open(url.path, O_CREAT | O_EXCL | O_NOFOLLOW | O_WRONLY, 0o600)
        guard fd >= 0 else { throw VerifyError.store("cannot exclusively create CLI log") }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    private static func occupied(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 || errno != ENOENT
    }

    /// The caller holds the run lock. No requested path can select an output folder.
    public static func execute(
        _ run: VerifyRun, store: VerifyRunStore, target: X1LaunchTarget, folder: String,
        device: String?, testsOnly: Bool, tools: any X1Tools
    ) throws {
        try target.validate(device)
        try X1RunSetup.bind(run, store: store, folder: folder)
        guard let x = run.x1 else { throw VerifyError.store("setup required") }
        tools.report(target.mapping)
        let key = target.rawValue
        let fm = FileManager.default
        let dir = URL(fileURLWithPath: x.folder).appendingPathComponent(key)
        let events = try store.events(run)
        let destination = device.map { "id=" + $0 } ?? "platform=macOS"
        let deviceHash = device.map(VerifyAppleEvidence.deviceHash) ?? ""
        let results = dir.appendingPathComponent("results")
        func check() throws {
            guard try X1TestPlanWatch.sample(run, store: store) else {
                throw VerifyError.store("checkout no longer matches. Use a new try")
            }
            try X1RunSetup.bind(run, store: store, folder: folder)
        }
        try check()
        if testsOnly {
            let build = try VerifyAppleEvidence.accepted(events, device: key)
            guard build["deviceSHA256"] == deviceHash, try VerifyAppleEvidence.folderID(dir) == build["folderID"],
                build["app"].hasPrefix(dir.path + "/dd/"), build["testRun"].hasPrefix(dir.path + "/dd/")
            else {
                throw VerifyError.invalidInput("conflicting test destination")
            }
            _ = try VerifyAppleEvidence.existing(URL(fileURLWithPath: build["app"]), directory: true)
            _ = try VerifyAppleEvidence.existing(URL(fileURLWithPath: build["testRun"]), directory: false)
            if occupied(results) { _ = try VerifyAppleEvidence.existing(results, directory: true) }
            if let intent = VerifyAppleEvidence.pending(events, device: key, action: "test") {
                guard intent["source"] == "x1-cli", intent["path"].hasPrefix(results.path + "/"),
                    URL(fileURLWithPath: intent["path"]).deletingLastPathComponent().path == results.path,
                    tools.confirmEnded()
                else { throw VerifyError.store("pending action. Verify termination and reconcile first") }
                try check()
                _ = try X1BundleAttribution.ingest(
                    run, store: store, target: target, request: .cli(intent, VerifyClock.wallClock(), nil),
                    read: tools.read)
            }
        } else {
            try VerifyAppleEvidence.requireUnused(events, target: target)
            guard !occupied(dir),
                !events.contains(where: { $0.device == key && ["receipt", "checkpoint", "prepared"].contains($0.kind) })
            else {
                throw VerifyError.store("existing device or action. Start a new try")
            }
            try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        }
        let binding = try VerifyAppleEvidence.folderID(dir)
        var stage = "build"
        var status = -1
        do {
            if !testsOnly {
                let dd = dir.appendingPathComponent("dd")
                let path = dir.appendingPathComponent("build.txt")
                let args = [
                    "xcodebuild", "build-for-testing", "-project", "Apps/Lisa.xcodeproj", "-scheme", "LisaProof",
                    "-testPlan", target.plan, "-configuration", "Debug", "-destination", destination,
                    "-derivedDataPath", dd.path,
                ]
                let stream = try log(path)
                var facts = [
                    "run": run.id.text, "case": target.caseID, "destination": destination, "deviceSHA256": deviceHash,
                    "logPath": path.path, "dd": dd.path, "state": "opened", "folderID": binding,
                    "command": args.map(X1RunSetup.quote).joined(separator: " "),
                ]
                let opening = X1Event("receipt", device: key, facts)
                try store.append(opening, to: run)
                try check()
                status = try tools.build(args, log: stream)
                let unchanged = try X1TestPlanWatch.sample(run, store: store)
                try stream.synchronize()
                try stream.close()
                guard try VerifyAppleEvidence.folderID(dir) == binding else {
                    throw VerifyError.store("lost device binding")
                }
                facts["state"] = "finalized"
                facts["opened"] = opening.id
                facts["exitStatus"] = String(status)
                facts["logSHA256"] = VerifyAppleEvidence.digest(try VerifyAppleEvidence.stableBytes(path))
                let receipt = X1Event("receipt", device: key, facts)
                try store.append(receipt, to: run)
                guard unchanged else { throw VerifyError.store("checkout changed during build") }
                stage = status == 0 ? "attachment" : "build"
                try check()
                let build = try VerifyAppleEvidence.attach(
                    run, store: store, target: target, device: device, log: path, dd: dd,
                    exit: status, cliReceipt: receipt.id, read: tools.read, plans: tools.plans)
                guard build["status"] == "accepted" else { throw VerifyError.invalidInput(build["reason"]) }
                tools.report(build["script"])
                stage = "preflight"
                try check()
                let event = try ApplePreflightX1.preflight(
                    run, store: store, target: target, app: URL(fileURLWithPath: build["app"]),
                    device: device, sign: tools.signature)
                guard event["status"] == "ready" else { throw VerifyError.invalidInput(event["reason"]) }
            }
            stage = "test"
            try check()
            let history = try store.events(run)
            let build = try VerifyAppleEvidence.accepted(history, device: key)
            let q = try X1InstallationQualification(run, store: store, device: key)
            let app = URL(fileURLWithPath: build["app"])
            let testRun = URL(fileURLWithPath: build["testRun"])
            guard try VerifyAppleEvidence.folderID(dir) == binding,
                try VerifyBundleFingerprint.compute(app) == build["fingerprint"],
                try VerifyAppleEvidence.digest(VerifyAppleEvidence.stableBytes(testRun)) == build["testRunDigest"]
            else {
                throw VerifyError.store("changed product or test-run file")
            }
            tools.report(
                "Preflight ready. Action \(build["buildAction"].prefix(12)) · commit \(run.commit.prefix(12)) · fingerprint \(build["fingerprint"].prefix(12))"
            )
            if q.releasable, target == .mac, let token = q.current { tools.report("Installation token " + token) }
            if testsOnly {
                let script = dir.appendingPathComponent("paths.sh")
                if (try? VerifyAppleEvidence.stableBytes(script)) == VerifyAppleEvidence.script(app.path) {
                    tools.report(script.path)
                } else {
                    tools.report("paths.sh unavailable or changed. Do not source it.")
                }
            }
            if !occupied(results) { try fm.createDirectory(at: results, withIntermediateDirectories: false) }
            _ = try VerifyAppleEvidence.existing(results, directory: true)
            var index = 1
            func result(_ suffix: String) -> URL { results.appendingPathComponent("test-\(index)." + suffix) }
            while occupied(result("txt")) || occupied(result("xcresult"))
                || history.contains(where: { $0["path"] == result("xcresult").path })
            { index += 1 }
            let bundle = result("xcresult")
            let logPath = result("txt")
            let args = [
                "xcodebuild", "test-without-building", "-xctestrun", testRun.path, "-destination", destination,
                "-resultBundlePath", bundle.path,
            ]
            let intentID = try X1BundleAttribution.checkpoint(
                run, store: store, device: key, action: "test",
                cli: [
                    "path": bundle.path, "logPath": logPath.path,
                    "command": args.map(X1RunSetup.quote).joined(separator: " "),
                ], read: tools.read)
            guard let intent = try store.events(run).first(where: { $0.id == intentID }) else {
                throw VerifyError.store("lost test intent")
            }
            let stream = try log(logPath)
            try check()
            status = try tools.test(args, log: stream)
            let end = VerifyClock.wallClock()
            try stream.synchronize()
            try stream.close()
            stage = "result"
            try check()
            let rows = try X1BundleAttribution.ingest(
                run, store: store, target: target, request: .cli(intent, end, status), read: tools.read)
            for item in rows { tools.report("\(item["outcome"]) · \(item["reason"])") }
            guard status == 0, rows.count == 1, rows.first?["outcome"] == "passed" else {
                throw VerifyError.invalidInput("test ended. Inspect report before any retry")
            }
            try check()
        } catch {
            try store.append(X1Event("cli-failure", device: key, ["stage": stage, "status": String(status)]), to: run)
            if (try? X1RunSetup.bind(run, store: store, folder: folder)) != nil,
                (try? VerifyAppleEvidence.folderID(dir)) == binding
            {
                var marker = dir.appendingPathComponent("FAILED")
                var index = 1
                while occupied(marker) {
                    index += 1
                    marker = dir.appendingPathComponent("FAILED-\(index)")
                }
                try VerifyRunStore.write(Data("\(stage) \(status)\n".utf8), to: marker)
            }
            throw error
        }
    }
}
