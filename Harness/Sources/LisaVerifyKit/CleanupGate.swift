import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// A stable directory is the lock object. No lock file is created by discovery.
public final class CleanupGate {
    static let prefix = ".lisa-x1-discard-"
    let root: CleanupNode
    private let lease: CleanupLease
    static var user: String { FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path }

    public convenience init(comprehensive: Bool) throws {
        do { try self.init(user: Self.user, exclusive: comprehensive) } catch {
            throw VerifyError.store("BLOCKED · busy, unsafe home or interrupted cleanup. See CLEANUP.md")
        }
    }

    init(user: String, exclusive: Bool) throws {
        guard let root = try CleanupNode.find(user), root.directory else { throw CleanupNode.Issue.unsafe }
        self.root = root
        lease = try CleanupLease(root, exclusive: exclusive)
        if !exclusive, !(try markers()).isEmpty { throw CleanupNode.Issue.busy }
    }

    func markers() throws -> [String] {
        try root.names().filter { $0.hasPrefix(Self.prefix) }
    }

    func abandon(_ name: String) throws {
        let fd = try root.descriptor()
        defer { close(fd) }
        guard try markers().isEmpty, mkdirat(fd, name, 0o700) == 0, fsync(fd) == 0,
            try markers() == [name]
        else { throw CleanupNode.Issue.changed }
    }

    // Pin even those destinations that will disappear from fresh discovery after uninstallation.
    func remember(_ devices: Set<String>, in name: String) throws {
        guard let dir = try CleanupNode.find(root.path + "/" + name) else { throw CleanupNode.Issue.changed }
        let fd = try dir.descriptor()
        defer { close(fd) }
        let existing = try dir.names()
        for device in devices where !existing.contains(device) {
            guard mkdirat(fd, device, 0o700) == 0 else { throw CleanupNode.Issue.changed }
        }
        guard fsync(fd) == 0 else { throw CleanupNode.Issue.unavailable }
    }

    // Keep metadata until last. Old clients no longer have a run.json that can be used for sign-off.
    static func disable(_ metadata: CleanupNode) throws {
        guard metadata.name == "run.json",
            let run = try CleanupNode.find(URL(fileURLWithPath: metadata.path).deletingLastPathComponent().path),
            try CleanupNode.find(metadata.path) == metadata
        else { throw CleanupNode.Issue.changed }
        let fd = try run.descriptor()
        defer { close(fd) }
        let dest = ".discarded-" + UUID().uuidString
        #if canImport(Darwin)
            guard renameatx_np(fd, metadata.name, fd, dest, UInt32(RENAME_EXCL)) == 0 else {
                throw CleanupNode.Issue.changed
            }
        #else
            guard renameat(fd, metadata.name, fd, dest) == 0 else { throw CleanupNode.Issue.changed }
        #endif
        guard fsync(fd) == 0, try CleanupNode.find(run.path + "/" + dest)?.id == metadata.id else {
            throw CleanupNode.Issue.changed
        }
    }
}
