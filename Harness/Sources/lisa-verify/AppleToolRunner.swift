// X1 owner-only process boundary. No tool output goes through command diagnostics.
import Foundation

enum AppleToolRunner {
    struct Output {
        let status: Int
        let data: Data
        var text: String { String(decoding: data, as: UTF8.self) }
    }

    /// Read-only generic preflight fixture. This adapter cannot feed a signing, installation or smoke record.
    static func replay(_ folder: String) throws -> ([String]) -> String {
        struct Response: Decodable {
            var arguments: [String]
            var stdout: String
        }
        let url = URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent("responses.json")
        let rows = try JSONDecoder().decode([Response].self, from: Data(contentsOf: url))
        return { arguments in
            let matches = rows.filter { $0.arguments == arguments }
            return matches.count == 1 ? matches[0].stdout : ""
        }
    }

    static func run(_ args: [String], log: FileHandle? = nil, errors: Bool = false) -> Output {
        #if os(macOS)
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = args
            if let log {
                process.standardOutput = log
                process.standardError = log
            } else if errors {
                process.standardOutput = FileHandle.nullDevice
                process.standardError = pipe
            } else {
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice
            }
            do {
                try process.run()
                let bytes = log == nil ? pipe.fileHandleForReading.readDataToEndOfFile() : Data()
                process.waitUntilExit()
                return Output(status: Int(process.terminationStatus), data: bytes)
            } catch { return Output(status: -1, data: Data()) }
        #else
            return Output(status: -1, data: Data())
        #endif
    }

    static func plans() -> String {
        let result = run(["xcodebuild", "-project", "Apps/Lisa.xcodeproj", "-scheme", "LisaProof", "-showTestPlans"])
        guard result.status == 0 else { return "unavailable" }
        return result.text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0 == "X1-macOS" || $0 == "X1-iOS" }.joined(separator: ",")
    }

    // devicectl writes JSON to a file. Keep the inventory transient and private.
    static func installed(_ id: String) -> Data? {
        #if os(macOS)
            let fm = FileManager.default
            let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do {
                try fm.createDirectory(
                    at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                defer { try? fm.removeItem(at: dir) }
                let file = dir.appendingPathComponent("apps.json")
                let query = run([
                    "xcrun", "devicectl", "device", "info", "apps", "--device", id, "--json-output", file.path,
                ])
                guard query.status == 0 else { return nil }
                return try Data(contentsOf: file)
            } catch { return nil }
        #else
            return nil
        #endif
    }
}
