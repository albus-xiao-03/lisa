import ArgumentParser
import Foundation
import LisaVerifyKit

struct ReadXcresultCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "read-xcresult", abstract: "Ingest new X1 smoke results or reconcile one ended window action.")
    @Argument var runID: String
    @Argument var caseID: String
    @Option var xcresult: String?
    @Flag var noBundle = false
    @Option var observed: String?
    @Option var reconcileWindowTest: String?
    @OptionGroup var storeOptions: StoreOptions

    func validate() throws {
        let forms = [xcresult != nil, noBundle, reconcileWindowTest != nil].filter { $0 }
        guard forms.count <= 1, (observed != nil) == (noBundle || reconcileWindowTest != nil) else {
            throw ValidationError("use --xcresult alone, or --no-bundle or --reconcile-window-test with --observed")
        }
    }

    static func attachments(_ root: URL) -> [String: String]? {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("manifest.json")),
            let groups = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return nil }
        var output = [String: String]()
        for group in groups {
            guard let items = group["attachments"] as? [[String: Any]] else { return nil }
            for item in items {
                guard let file = item["exportedFileName"] as? String, !file.contains("/"), !file.hasPrefix("."),
                    let label = (item["suggestedHumanReadableName"] ?? item["name"]) as? String
                else { return nil }
                guard
                    let name = VerifyXcresultSummary.names.first(where: {
                        label == $0 || label.hasPrefix($0 + ".") || label.hasPrefix($0 + "_")
                    })
                else { continue }
                let path = root.appendingPathComponent(file)
                guard output[name] == nil, let bytes = try? VerifyAppleEvidence.stableBytes(path),
                    let text = String(data: bytes, encoding: .utf8)
                else { return nil }
                // Keep the launched app's payload exact, including any unexpected padding.
                output[name] =
                    name == "lisa-proof-app-build" ? text : text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return output
    }

    static func read(_ bundle: URL) -> VerifyXcresultSummary {
        func get(_ kind: String) -> Data? {
            let result = AppleToolRunner.run([
                "xcrun", "xcresulttool", "get", "test-results", kind, "--path", bundle.path,
            ])
            return result.status == 0 ? result.data : nil
        }
        var result = VerifyXcresultSummary(summary: get("summary"), tests: get("tests"))
        if let data = try? Data(contentsOf: bundle.appendingPathComponent("Info.plist")),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let identity = plist["rootId"] as? [String: Any]
        {
            result.actionID = identity["hash"] as? String
        }
        #if os(macOS)
            let fm = FileManager.default
            let directory = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do {
                try fm.createDirectory(
                    at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                defer { try? fm.removeItem(at: directory) }
                let root = directory.appendingPathComponent("attachments")
                let export = AppleToolRunner.run([
                    "xcrun", "xcresulttool", "export", "attachments", "--path", bundle.path, "--output-path", root.path,
                ])
                if export.status == 0 { result.attachments = attachments(root) }
            } catch { return result }
        #endif
        return result
    }

    static func scan(_ run: VerifyRun, store: VerifyRunStore) throws {
        try X1BundleAttribution.scan(run, store: store, read: read)
    }

    func ingest(_ run: VerifyRun, store: VerifyRunStore, reader: X1BundleAttribution.Reader) throws {
        let target = try X1LaunchTarget(caseID: caseID)
        let request: X1BundleAttribution.Request
        if let xcresult {
            request = .one(URL(fileURLWithPath: xcresult).path)
        } else if let id = reconcileWindowTest, let observed {
            request = .reconcile(id, observed)
        } else if noBundle, let observed {
            request = .absent(observed)
        } else {
            request = .all
        }
        let rows = try X1BundleAttribution.ingest(run, store: store, target: target, request: request, read: reader)
        if rows.isEmpty {
            print("nothing to record")
            return
        }
        for record in rows { print("\(record["outcome"]) · \(record["reason"]) \(record["referenceTime"])") }
        let qualified = try X1InstallationQualification(run, store: store, device: target.rawValue).verdict == "PASS"
        print(
            X1BundleAttribution.summary(events: try store.events(run), device: target.rawValue, qualified: qualified)
                .verdict)
        if reconcileWindowTest == nil
            && rows.contains(where: {
                $0["outcome"] != "passed" || $0["checkpoint"].isEmpty || $0["association"] == "contrary"
            })
        {
            throw ExitCode.failure
        }
    }

    func run() throws {
        try HarnessInfo.withX1(runID, home: storeOptions.home) { store, run in
            try ingest(run, store: store, reader: Self.read)
        }
    }
}
