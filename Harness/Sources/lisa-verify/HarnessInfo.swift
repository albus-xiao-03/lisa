// What every result names about the harness itself: its version, the commit it was built from and the platform.

import ArgumentParser
import Foundation
import LisaVerifyKit

enum HarnessInfo {
    static let version = "lisa-verify 2 (R2 M1, D-78, D-79)"

    /// The checkout's commit: `LISA_VERIFY_COMMIT`, else `git rev-parse HEAD` in the current directory, else "unknown".
    static func commit() -> String {
        if let value = ProcessInfo.processInfo.environment["LISA_VERIFY_COMMIT"], !value.isEmpty { return value }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "rev-parse", "HEAD"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return "unknown"
        }
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return process.terminationStatus == 0 && !text.isEmpty ? text : "unknown"
    }

    static func headCommit() throws -> String {
        try X1TestPlanWatch.git(["rev-parse", "HEAD"], in: FileManager.default.currentDirectoryPath)
    }

    static func withX1(_ id: String, home: String?, _ body: (VerifyRunStore, VerifyRun) throws -> Void) throws {
        let store = VerifyRunStore(home: home.map { URL(fileURLWithPath: $0) } ?? VerifyRunStore.defaultHome())
        let key = try VerifyRunID(id)
        let lock = try X1RunLock(store: store, id: key)
        defer { withExtendedLifetime(lock) {} }
        let run = try store.load(key)
        try guardX1(store, run)
        try body(store, run)
    }

    static func guardX1(_ store: VerifyRunStore, _ run: VerifyRun) throws {
        guard run.isX1, X1RunSetup.setupComplete(run, store: store) else {
            throw VerifyError.store("setup didn't finish")
        }
        guard ProcessInfo.processInfo.environment["LISA_VERIFY_APPLE_TOOLS"] == nil else {
            throw VerifyError.store("synthetic inputs refused")
        }
        let clean = try X1TestPlanWatch.sample(run, store: store)
        try X1RunSetup.bind(run, store: store)
        try X1BundleAttribution.auditCopies(run, store: store, read: ReadXcresultCommand.read)
        guard clean else {
            throw VerifyError.store("checkout evidence invalid. Preserve diagnostics and start a new try")
        }
    }

    static var platform: String {
        #if os(macOS)
            "macOS"
        #elseif os(Linux)
            "Linux"
        #else
            "other"
        #endif
    }
}

/// The `--home` option shared by commands that use the run store.
struct StoreOptions: ParsableArguments {
    @Option(help: "The harness home (default: $LISA_VERIFY_HOME or ~/LisaVerify).")
    var home: String?

    var store: VerifyRunStore {
        VerifyRunStore(home: home.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? VerifyRunStore.defaultHome())
    }
}
