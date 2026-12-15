import Crypto
import Foundation

/// Check the recorded root against immutable Git object names, independently of caller overrides.
public enum X1TestPlanWatch {
    public static let files = [
        "TestPlans/X1-macOS.xctestplan", "TestPlans/X1-iOS.xctestplan", "Shared/ProofSmokeUITests.swift",
    ].map { "Apps/OwnerVerification/" + $0 }
    public static let setting = "Apps/Config/ProofCommit.local.xcconfig"
    public static func git(_ args: [String], in root: String) throws -> String {
        let command = Process()
        let pipe = Pipe()
        command.currentDirectoryURL = URL(fileURLWithPath: root)
        command.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        command.arguments = ["git"] + args
        command.standardOutput = pipe
        command.standardError = FileHandle.nullDevice
        try command.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        command.waitUntilExit()
        guard command.terminationStatus == 0, let result = String(data: data, encoding: .utf8) else {
            throw VerifyError.store("Git observation unavailable")
        }
        return result.trimmingCharacters(in: .newlines)
    }

    public static func blob(_ path: String, root: String) throws -> String {
        let data = try Data(contentsOf: URL(fileURLWithPath: root).appendingPathComponent(path))
        // Git object identity, never used for product integrity or authentication.
        return Insecure.SHA1.hash(data: Data("blob \(data.count)\0".utf8) + data).map { String(format: "%02x", $0) }
            .joined()
    }

    public static func expectations(_ root: String, commit: String) throws -> [String: String] {
        guard commit.count == 40, commit.allSatisfy(\.isHexDigit),
            try git(["rev-parse", "--show-toplevel"], in: root) == root,
            try git(["rev-parse", "HEAD"], in: root) == commit, try git(["status", "--porcelain"], in: root).isEmpty,
            ProcessInfo.processInfo.environment["LISA_VERIFY_COMMIT"].map({ $0 == commit }) ?? true
        else { throw VerifyError.store("X1 needs a clean checkout at the requested commit") }
        var values = [String: String]()
        for file in files {
            let value = try git(["rev-parse", commit + ":" + file], in: root)
            guard try blob(file, root: root) == value else {
                throw VerifyError.store("unexpected plan or smoke source")
            }
            values[file] = value
        }
        return values
    }

    @discardableResult public static func sample(
        _ run: VerifyRun, store: VerifyRunStore, binding: (root: String?, head: String?)? = nil
    ) throws -> Bool {
        guard let x = run.x1 else { return false }
        let root = x.worktree
        var facts = [String: String]()
        func compare(_ key: String, _ observed: String?, _ expected: String) {
            facts[key] = observed == nil ? "unavailable" : observed == expected ? "matches" : "differs"
        }
        let observed =
            binding ?? (
                root: try? git(["rev-parse", "--show-toplevel"], in: root),
                head: try? git(["rev-parse", "HEAD"], in: root)
            )
        compare("root", observed.root, root)
        compare("head", observed.head, run.commit)
        compare("clean", try? git(["status", "--porcelain"], in: root), "")
        compare(
            "setting", try? String(contentsOfFile: root + "/" + setting, encoding: .utf8),
            "LISA_PROOF_COMMIT = \(run.commit)\n")
        for file in files { compare(file, try? blob(file, root: root), x.blobs[file] ?? "") }
        compare("override", ProcessInfo.processInfo.environment["LISA_VERIFY_COMMIT"] ?? run.commit, run.commit)
        let ok = facts.values.allSatisfy { $0 == "matches" }
        facts["valid"] = String(ok)
        let earlier = try store.events(run).filter { $0.kind == "sample" }
        try store.append(X1Event("sample", facts), to: run)
        return ok && earlier.allSatisfy { $0["valid"] == "true" }
    }
}
