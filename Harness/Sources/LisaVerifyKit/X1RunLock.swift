import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Hold a non-recursive lock through the entire operation, including nested kit calls.
public final class X1RunLock {
    private let descriptor: Int32
    public init(store: VerifyRunStore, id: VerifyRunID) throws {
        let locks = store.home.resolvingSymlinksInPath().appendingPathComponent("locks")
        try FileManager.default.createDirectory(
            at: locks, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let fd = open(locks.appendingPathComponent(id.text).path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw VerifyError.store("cannot lock owner run") }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw VerifyError.store("run busy")
        }
        descriptor = fd
    }
    deinit { close(descriptor) }
}
