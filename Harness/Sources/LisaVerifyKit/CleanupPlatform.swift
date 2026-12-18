import Foundation
import LisaCrypto

/// Platform data stays private. Discovery doesn't boot, install, erase or contact a device app.
protocol CleanupPlatform {
    func git(_ args: [String], in root: String) throws -> String
    func reachability() -> [String: String]
    func archivedTests(_ path: String) throws -> Data?
}

extension CleanupPlatform {
    func archivedTests(_ path: String) throws -> Data? { nil }
}

struct CleanupTools: CleanupPlatform {
    private func run(_ tool: String, _ args: [String], _ root: String) throws -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/" + tool)
        p.arguments = args
        p.currentDirectoryURL = URL(fileURLWithPath: root)
        p.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") }
        let pipe = Pipe()
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        try p.run()
        let bytes = try pipe.fileHandleForReading.readToEnd() ?? Data()
        p.waitUntilExit()
        guard p.terminationStatus == 0, let output = String(data: bytes, encoding: .utf8) else {
            throw CleanupNode.Issue.unavailable
        }
        return output
    }

    func archivedTests(_ path: String) throws -> Data? {
        Data(try run("xcrun", ["xcresulttool", "get", "test-results", "tests", "--path", path], "/").utf8)
    }

    func git(_ args: [String], in root: String) throws -> String {
        try run(
            "git", ["--no-optional-locks", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"] + args, root)
    }

    func reachability() -> [String: String] {
        var result = ["mac": "local"]
        #if os(macOS)
            if let names = try? run("ps", ["-U", String(geteuid()), "-o", "comm="], "/") {
                for line in names.split(separator: "\n") {
                    let name = line.split(separator: "/").last
                    if [
                        "LisaProof", "xcodebuild", "Xcode", "LisaOwnerUITests-iOS-Runner",
                        "LisaOwnerUITests-macOS-Runner",
                    ].contains(String(name ?? "")) {
                        result["writer"] = "active proof or build process"
                    }
                }
            } else {
                result["writer"] = "UNAVAILABLE · cannot check writers"
            }
        #endif
        guard let text = try? run("xcrun", ["xcdevice", "list", "--timeout", "4"], "/"),
            let devices = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [[String: Any]]
        else {
            result["discovery"] = "UNAVAILABLE · check Xcode Devices and Simulators"
            return result
        }
        for device in devices {
            guard let id = device["identifier"] as? String, let model = device["modelCode"] as? String,
                let sim = device["simulator"] as? Bool
            else { continue }
            let family = model.hasPrefix("iPad") ? "ipad" : "iphone"
            guard family == "ipad" || model.hasPrefix("iPhone") else { continue }
            let alias = (sim ? "sim" : family) + "-" + Digests.sha256Hex(id).prefix(10)
            result[alias] = device["available"] as? Bool == true ? "listed" : "UNAVAILABLE"
            if sim {
                for bundle in ["org.example.lisa.proof", "dev.albusxiao.lisa.proof"] {
                    if (try? run("xcrun", ["simctl", "get_app_container", id, bundle], "/")) != nil {
                        result[alias] = "installed proof"
                    }
                }
            }
        }
        return result
    }
}
