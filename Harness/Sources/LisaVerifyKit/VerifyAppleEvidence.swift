// X1: private, append-only evidence under the caller's run lock.
import Foundation
import LisaCrypto

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

public enum VerifyAppleEvidence {
    public static func deviceHash(_ id: String) -> String { Digests.sha256Hex(id) }
    public static func digest(_ data: Data) -> String { Digests.sha256Hex(data) }

    public static func accepted(_ events: [X1Event], device: String, ready: Bool = true) throws -> X1Event {
        let here = events.filter { $0.device == device }
        let builds = here.filter { $0.kind == "build" && $0["status"] == "accepted" }
        guard builds.count == 1, let build = builds.first else {
            throw VerifyError.invalidInput("accepted build required")
        }
        if ready && here.last(where: { $0.kind == "preflight" })?["status"] != "ready" {
            throw VerifyError.invalidInput("ready strict preflight required")
        }
        return build
    }

    public static func pending(_ events: [X1Event], device: String, action: String) -> X1Event? {
        guard
            let item = events.last(where: { $0.device == device && $0.kind == "checkpoint" && $0["action"] == action }),
            item["state"] == "open"
        else { return nil }
        let terminal = action == "test" ? "smoke" : "build"
        if events.contains(where: { $0.kind == terminal && $0.device == device && $0["checkpoint"] == item.id }) {
            return nil
        }
        return item
    }

    public static func requireUnused(_ events: [X1Event], target: X1LaunchTarget) throws {
        let here = events.filter { $0.device == target.rawValue }
        if here.last(where: { $0.kind == "receipt" })?["state"] == "opened" {
            throw VerifyError.invalidInput("its x1-cli build never finished. Start the next try")
        }
        guard !here.contains(where: { $0.kind == "build" || $0.kind == "attachment" }) else {
            throw VerifyError.invalidInput("a rebuild needs a new try")
        }
    }

    static func plist(_ data: Data) throws -> [String: Any] {
        guard let result = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw VerifyError.invalidInput("unreadable property list")
        }
        return result
    }

    public static func existing(_ url: URL, directory: Bool) throws -> URL {
        let flags: Int32 = directory ? O_DIRECTORY : O_NONBLOCK
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | flags)
        guard fd >= 0 else { throw VerifyError.store("missing or redirected " + url.lastPathComponent) }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == (directory ? S_IFDIR : S_IFREG),
            url.path.rangeOfCharacter(from: .controlCharacters) == nil,
            url.resolvingSymlinksInPath().standardizedFileURL.path == url.path
        else {
            throw VerifyError.store("invalid evidence location")
        }
        return url
    }

    public static func stableBytes(_ url: URL) throws -> Data {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw VerifyError.invalidInput("missing evidence") }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var before = stat()
        var after = stat()
        guard fstat(fd, &before) == 0, before.st_mode & S_IFMT == S_IFREG else {
            throw VerifyError.invalidInput("expected regular input")
        }
        let bytes = try handle.readToEnd() ?? Data()
        guard lstat(url.path, &after) == 0, before.st_dev == after.st_dev, before.st_ino == after.st_ino,
            before.st_size == bytes.count, after.st_size == before.st_size,
            try Data(contentsOf: url) == bytes
        else { throw VerifyError.invalidInput("unstable evidence") }
        return bytes
    }

    public static func folderID(_ url: URL) throws -> String {
        _ = try existing(url, directory: true)
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw VerifyError.store("missing folder") }
        return "\(info.st_dev):\(info.st_ino)"
    }

    public static func script(_ app: String) -> Data {
        Data(("APP=" + X1RunSetup.quote(app) + "\n").utf8)
    }

    // CX44. The log is deliberately not an argument. Bind both the descriptor and its name.
    public static func writeScript(
        _ run: VerifyRun, store: VerifyRunStore, device: String, folderID expected: String, app: String
    ) throws -> URL {
        try X1RunSetup.bind(run, store: store)
        let folder = try X1RunSetup.deviceFolder(run, device: device)
        let fd = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw VerifyError.store("missing device directory") }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, "\(info.st_dev):\(info.st_ino)" == expected, try folderID(folder) == expected,
            app.hasPrefix(folder.path + "/"), app.rangeOfCharacter(from: .controlCharacters) == nil
        else {
            throw VerifyError.store("device directory changed")
        }
        let file = openat(fd, "paths.sh", O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard file >= 0 else { throw VerifyError.store("cannot create paths.sh exclusively") }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        let data = script(app)
        try handle.write(contentsOf: data)
        try handle.synchronize()
        let path = folder.appendingPathComponent("paths.sh")
        var created = stat()
        var current = stat()
        try X1RunSetup.bind(run, store: store)
        guard try folderID(folder) == expected, fstat(file, &created) == 0, lstat(path.path, &current) == 0,
            created.st_dev == current.st_dev, created.st_ino == current.st_ino, created.st_nlink == 1,
            try stableBytes(path) == data
        else { throw VerifyError.store("paths.sh binding lost") }
        try handle.close()
        return path
    }
}
