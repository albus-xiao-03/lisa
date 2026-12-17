// `lisa-verify preflight apple` (plan §10.8 "Commands"): on the owner's Mac, the Xcode version and SDKs, the number of
// valid signing identities (never their names or keys), the connected devices, and for each signed app named with
// `--app` its entitlements, embedded profile and derived identifiers, read from the signed product itself — with the
// reasons a case would stop. Provider stages join with their cases (M7).

import ArgumentParser
import Foundation
import LisaVerifyKit

struct PreflightCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "preflight", abstract: "Check the Apple tools and signed products before a session.")

    @Argument(help: "apple, or all") var target: String = "apple"
    @Option(name: .customLong("app"), help: "A built, signed .app to read (repeatable).") var apps: [String] = []
    @Option(help: "The Core's APNs environment a push case needs (development or production).") var pushEnvironment:
        String?
    @Option(help: "The Core's APNs topic.") var topic: String?
    @Option(help: "The UDID of the iPhone or iPad the case runs on.") var device: String?

    @Option(name: .customLong("run")) var runID: String?
    @Option(name: .customLong("case")) var caseID: String?
    @Flag(help: "Confirm installation ended and read the installed app on the accepted mobile destination.")
    var installed = false
    @OptionGroup var storeOptions: StoreOptions

    static func signature(_ app: URL, _ target: X1LaunchTarget) -> ApplePreflightX1.Signature {
        let profile = app.appendingPathComponent(
            target == .mac ? "Contents/embedded.provisionprofile" : "embedded.mobileprovision")
        let verified = AppleToolRunner.run(["codesign", "--verify", "--strict", app.path])
        let detail = AppleToolRunner.run(["codesign", "-dvv", app.path], errors: true)
        let entitlements = AppleToolRunner.run(["codesign", "-d", "--entitlements", "-", "--xml", app.path])
        let decoded = AppleToolRunner.run(["security", "cms", "-D", "-i", profile.path])
        var localDevice: String?
        if target == .mac {
            let result = AppleToolRunner.run(["system_profiler", "SPHardwareDataType", "-json"])
            if result.status == 0, let object = try? JSONSerialization.jsonObject(with: result.data) as? [String: Any],
                let hardware = object["SPHardwareDataType"] as? [[String: Any]]
            {
                localDevice =
                    hardware.first?["provisioning_UDID"] as? String ?? hardware.first?["provisioning_udid"] as? String
            }
        }
        return ApplePreflightX1.Signature(
            verified: verified.status == 0, authority: detail.status == 0 ? detail.text : "",
            signed: entitlements.status == 0 ? entitlements.data : Data(),
            profile: decoded.status == 0 ? decoded.data : Data(), localDevice: localDevice)
    }

    func strict(
        _ run: VerifyRun, store: VerifyRunStore, sign: (URL, X1LaunchTarget) -> ApplePreflightX1.Signature,
        query: (String) -> Data?
    ) throws {
        guard target == "apple", let caseID, apps.count == 1, let path = apps.first,
            pushEnvironment == nil, topic == nil
        else { throw VerifyError.invalidInput("strict preflight needs apple, one --app, --run and --case") }
        let subject = try X1LaunchTarget(caseID: caseID)
        print(subject.mapping)
        let app = URL(fileURLWithPath: path)
        let event: X1Event
        if installed {
            event = try ApplePreflightX1.installed(
                run, store: store, target: subject, app: app, device: device, query: query)
        } else {
            event = try ApplePreflightX1.preflight(
                run, store: store, target: subject, app: app, device: device, sign: sign)
        }
        guard event["status"] == (installed ? "match" : "ready") else {
            throw VerifyError.invalidInput("\(event["status"]): \(event["reason"])")
        }
        let q = try X1InstallationQualification(run, store: store, device: subject.rawValue)
        print(
            "Action \(event["buildAction"].prefix(12)) · commit \(run.commit.prefix(12)) · fingerprint \(event["fingerprint"].prefix(12))"
        )
        print("\(event["reason"]). Installation \(q.sequence) · \(q.reason)")
        if let message = try X1BundleAttribution.copyMessage(store.events(run), device: subject.rawValue) {
            print(message)
        }
        if q.releasable, let token = q.current { print("Installation token \(token)") }
    }

    func run() throws {
        if runID != nil || caseID != nil || installed {
            guard let runID else { throw VerifyError.invalidInput("--run required") }
            try HarnessInfo.withX1(runID, home: storeOptions.home) { store, run in
                try strict(run, store: store, sign: Self.signature, query: AppleToolRunner.installed)
            }
            return
        }

        guard ["apple", "all"].contains(target.lowercased()) else {
            throw VerifyError.invalidInput(
                "no provider cases in this build yet; `preflight apple` checks the Apple side")
        }
        if let folder = ProcessInfo.processInfo.environment["LISA_VERIFY_APPLE_TOOLS"] {
            print("Synthetic Apple tool replay. No device or live evidence.")
            try generic(tool: AppleToolRunner.replay(folder))
            return
        }
        #if os(macOS)
            try generic(tool: Self.tool)
        #else
            print(
                "Apple preflight: NOT_RUN_ENVIRONMENT (this host isn't a Mac with Xcode; the owner runs it on the Mac "
                    + "that signs the builds)")
        #endif
    }

    func generic(tool: ([String]) -> String) throws {
        print("Xcode: \(tool(["xcodebuild", "-version"]).split(separator: "\n").first ?? "not found")")
        for sdk in ["macosx", "iphoneos"] {
            print(
                "SDK \(sdk): \(tool(["xcrun", "--sdk", sdk, "--show-sdk-version"]).trimmingCharacters(in: .whitespacesAndNewlines))"
            )
        }
        let identities = tool(["security", "find-identity", "-v", "-p", "codesigning"])
        let count = identities.split(separator: "\n").filter { $0.contains(")") && $0.contains("\"") }.count
        print("Valid code-signing identities: \(count) (names and keys are not shown)")
        print("Connected devices:\n\(tool(["xcrun", "devicectl", "list", "devices"]))")
        for app in apps { try report(app, tool: tool) }
    }

    func report(_ path: String, tool: ([String]) -> String) throws {
        let app = URL(fileURLWithPath: path)
        let macInfo = app.appendingPathComponent("Contents/Info.plist")
        let platform: ApplePlatform = FileManager.default.fileExists(atPath: macInfo.path) ? .macOS : .iOS
        let info = platform == .macOS ? macInfo : app.appendingPathComponent("Info.plist")
        let profileFile =
            platform == .macOS
            ? app.appendingPathComponent("Contents/embedded.provisionprofile")
            : app.appendingPathComponent("embedded.mobileprovision")
        guard let infoData = FileManager.default.contents(atPath: info.path) else {
            throw VerifyError.invalidInput("no Info.plist in \(path)")
        }
        let entitlements = Data(tool(["codesign", "-d", "--entitlements", "-", "--xml", path]).utf8)
        let profile =
            FileManager.default.fileExists(atPath: profileFile.path)
            ? Data(tool(["security", "cms", "-D", "-i", profileFile.path]).utf8) : nil
        let product = try AppleSignedProduct.parse(
            platform: platform, infoPlist: infoData, entitlementsPlist: entitlements, profilePlist: profile)
        print("\(app.lastPathComponent) (\(platform.rawValue)): bundle \(product.bundleIdentifier)")
        print(
            "  APNs \(platform.apsEntitlementKey): \(product.apsEnvironment ?? "absent"); topic \(product.apnsTopic)"
        )
        print("  keychain access groups: \(product.keychainAccessGroups.count); app sandbox: \(product.appSandbox)")
        if let profile = product.profile {
            print(
                "  profile: \(profile.kind), team \(profile.teamIdentifier ?? "?"), expires "
                    + "\(profile.expiration.map(VerifyClock.wallClock) ?? "?"), devices "
                    + "\(profile.provisionedDevices?.count ?? 0)")
        }
        print(
            "  Keychain services: \(product.keychainServices.clientIdentity), \(product.keychainServices.secretPrefix)<service>"
        )
        if platform == .macOS {
            print("  R1 client directory: \(product.r1ClientDirectory(home: NSHomeDirectory()))")
        }
        let push = pushEnvironment.map { ApplePushRequirement(environment: $0, topic: topic ?? product.apnsTopic) }
        let reasons = ApplePreflight.refusals(product, push: push, deviceUDID: device)
        print(reasons.isEmpty ? "  ready" : "  stops: " + reasons.joined(separator: "; "))
    }

    #if os(macOS)
        static func tool(_ arguments: [String]) -> String {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
            } catch {
                return ""
            }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
        }
    #endif
}
