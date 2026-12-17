import Foundation
import LisaCrypto

#if canImport(Darwin)
    import Darwin
#endif

/// A set is ready to share only after the same-volume publication receipt has been revalidated.
public enum X1Closeout {
    public typealias Publish = (URL, URL) throws -> Void
    public static func exclusiveRename(_ source: URL, _ destination: URL) throws {
        #if os(macOS)
            guard renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        #else
            throw VerifyError.store("exclusive Mac publication unavailable on this platform")
        #endif
    }
    private static func fresh(_ dir: URL) throws {
        guard mkdir(dir.path, 0o700) == 0 else { throw VerifyError.store("fresh private directory required") }
    }
    static func controls(_ parent: URL, publish: Publish) throws {
        let root = parent.appendingPathComponent(".control-" + UUID().uuidString)
        try fresh(root)
        let target = root.appendingPathComponent("target")
        try fresh(target)
        let sentinel = Data(UUID().uuidString.utf8)
        try VerifyRunStore.write(sentinel, to: target.appendingPathComponent("keep"))
        for name in ["empty", "populated", "alias", "dangling"] {
            let src = root.appendingPathComponent("source-" + name)
            let dest = root.appendingPathComponent(name)
            try fresh(src)
            try VerifyRunStore.write(sentinel, to: src.appendingPathComponent("incoming"))
            if name == "alias" || name == "dangling" {
                try FileManager.default.createSymbolicLink(
                    at: dest, withDestinationURL: name == "alias" ? target : root.appendingPathComponent("absent"))
            } else {
                try fresh(dest)
                if name == "populated" {
                    try VerifyRunStore.write(sentinel, to: dest.appendingPathComponent("existing"))
                }
            }
            func state() throws -> [String] {
                var result = [String]()
                for url in [target, src, dest] {
                    var st = stat()
                    guard lstat(url.path, &st) == 0 else { throw VerifyError.store("missing collision sentinel") }
                    result.append("\(st.st_dev):\(st.st_ino):\(st.st_mode)")
                    if st.st_mode & S_IFMT == S_IFLNK {
                        result.append(try FileManager.default.destinationOfSymbolicLink(atPath: url.path))
                    } else {
                        for entry in try FileManager.default.contentsOfDirectory(atPath: url.path).sorted() {
                            let data = try VerifyAppleEvidence.stableBytes(url.appendingPathComponent(entry))
                            result.append(entry + Digests.sha256Hex(data))
                        }
                    }
                }
                return result
            }
            let initial = try state()
            do {
                try publish(src, dest)
                throw VerifyError.store("filesystem allowed replacement")
            } catch let error as POSIXError where error.code == .EEXIST {}
            guard try state() == initial else { throw VerifyError.store("collision changed a sentinel") }
        }
    }

    public static func validate(_ dir: URL, bytes: [String: Data], snapshot: VerifyX1Return, set: String) throws
        -> [String: String]
    {
        let descriptor = try VerifyReport.inspect(dir)
        let common = try JSONSerialization.data(withJSONObject: snapshot.common, options: .sortedKeys)
        guard bytes.count == 4 else { throw VerifyError.store("incomplete projections") }
        for d in VerifyReport.scopes {
            let name = VerifyReport.member(d)
            guard let data = bytes[name], descriptor["hash." + name] == Digests.sha256Hex(data),
                let doc = try JSONSerialization.jsonObject(with: data) as? X1Object, doc.number("version") == 2,
                doc.text("commit") == snapshot.credit.run.commit, doc.text("run") == snapshot.credit.run.id.text,
                doc.object("x1").text("scope") == ((d == "run") ? "run" : "device:" + d)
            else { throw VerifyError.store("set member mismatch") }
            let closeout = doc.object("x1").object("closeout")
            guard closeout.text("setID") == set, closeout.text("kind") == "set",
                try JSONSerialization.data(withJSONObject: closeout.object("common"), options: .sortedKeys) == common
            else { throw VerifyError.store("inconsistent set") }
        }
        return descriptor
    }
    /// Call under the exclusive run lock. Only the CLI supplies real Apple effects.
    public static func create(
        _ run: VerifyRun, store: VerifyRunStore, cases: [VerifyCase], destination: String,
        canaries: [String], scan: () throws -> Void, afterWrite: (Int) throws -> Void = { _ in },
        publish: Publish = exclusiveRename
    ) throws -> String {
        guard let x = run.x1 else { throw VerifyError.store("owner setup required") }
        guard X1RunSetup.setupComplete(run, store: store),
            ProcessInfo.processInfo.environment["LISA_VERIFY_APPLE_TOOLS"] == nil
        else { throw VerifyError.store("complete setup required") }
        guard try X1TestPlanWatch.sample(run, store: store) else {
            throw VerifyError.store("checkout disqualified. Use diagnostics")
        }
        try X1RunSetup.bind(run, store: store)
        let parent = try X1RunSetup.directory(x.folder)
        let identity = try VerifyAppleEvidence.folderID(parent)
        let path = URL(fileURLWithPath: destination)
        var st = stat()
        guard destination == parent.path + "/" + path.lastPathComponent,
            ![".", "..", ""].contains(path.lastPathComponent), !destination.contains(where: \.isNewline),
            lstat(path.path, &st) != 0, errno == ENOENT
        else { throw VerifyError.store("choose a fresh direct child of this try") }
        func check() throws {
            guard try X1TestPlanWatch.sample(run, store: store) else {
                throw VerifyError.store("checkout disqualified. Use diagnostics")
            }
            try scan()
            guard try !X1ResultCopy.blocked(store.events(run)) else {
                throw VerifyError.store("result copy integrity unresolved. Use diagnostics")
            }
            try X1RunSetup.bind(run, store: store)
            guard try VerifyAppleEvidence.folderID(parent) == identity else { throw VerifyError.store("try changed") }
        }
        try check()
        let events = try store.events(run)
        guard events.contains(where: { $0.kind == "generation" }),
            !events.contains(where: {
                $0.kind == "repair" || $0.kind == "conflict"
                    || ($0.kind == "reservation" && $0["destination"] == destination)
            })
        else {
            throw VerifyError.store(
                "incomplete, repaired, disputed or reserved. Use a fresh eligible destination or diagnostics")
        }
        for scope in X1LaunchTarget.allCases {
            let here = events.filter { $0.device == scope.rawValue }
            guard X1BundleAttribution.pending(here, device: scope.rawValue, action: "build") == nil,
                X1BundleAttribution.pending(here, device: scope.rawValue, action: "test") == nil,
                here.last(where: { $0.kind == "receipt" })?["state"] != "opened",
                try X1InstallationQualification(run, store: store, device: scope.rawValue).integrity
            else { throw VerifyError.store("outstanding action or broken journal. Use diagnostics") }
        }
        let set = UUID().uuidString
        try store.append(
            X1Event("reservation", ["set": set, "destination": destination, "declaration": "not-repaired"]), to: run)
        try controls(parent, publish: publish)
        let captured = try VerifyReport.generation(run, store: store)
        let snapshot = try VerifyX1Return(run, store: store, cases: cases)
        guard captured == snapshot.generation else { throw VerifyError.store("changed during capture") }
        let stage = parent.appendingPathComponent(".staging-" + set)
        try fresh(stage)
        var bytes = [String: Data]()
        for d in VerifyReport.scopes {
            let name = VerifyReport.member(d)
            let data = try VerifyRedactedExport.make(
                snapshot, device: d == "run" ? nil : d, set: set, canaries: canaries)
            try VerifyRunStore.write(data, to: stage.appendingPathComponent(name))
            bytes[name] = data
            try afterWrite(bytes.count)
        }
        let descriptor = try validate(stage, bytes: bytes, snapshot: snapshot, set: set)
        // Check projections against this frozen evaluation before trusting hashes on later reads.
        for d in VerifyReport.scopes {
            let expected = try VerifyRedactedExport.make(
                snapshot, device: d == "run" ? nil : d, set: set, canaries: canaries)
            guard bytes[VerifyReport.member(d)] == expected else {
                throw VerifyError.store("unexpected scope projection")
            }
        }
        func unchanged() throws {
            try check()
            guard try VerifyReport.generation(run, store: store) == captured else {
                throw VerifyError.store("evidence changed during publication")
            }
        }
        try unchanged()
        try publish(stage, path)
        try unchanged()
        _ = try VerifyReport.inspect(path, expected: descriptor)
        let text = String(decoding: try JSONEncoder().encode(descriptor), as: UTF8.self)
        try store.append(
            X1Event(
                "publication",
                [
                    "set": set, "generation": captured, "destination": destination, "descriptor": text,
                    "declaration": "not-repaired",
                ]), to: run)
        return set
    }
}
