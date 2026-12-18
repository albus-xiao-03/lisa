// Shared by LisaProof and the owner harness only. Paths in recovery files are never deletion inputs.
import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

struct CleanupNode: Equatable {
    enum Issue: Error { case unsafe, changed, unavailable, busy }
    struct Identity: Equatable {
        let device: UInt64
        let inode: UInt64
        init(_ s: stat) {
            device = UInt64(truncatingIfNeeded: s.st_dev)
            inode = UInt64(s.st_ino)
        }
    }
    let path: String
    let parents: [Identity]
    let id: Identity
    let directory: Bool
    let link: Bool
    let version: [Int64]
    var name: String { String(path.split(separator: "/").last!) }
    static let flags = O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_DIRECTORY

    // Resolve each component beneath a held descriptor. ENOENT alone can establish absence.
    private static func inspect<T>(_ path: String, links: Bool, _ body: (Int32, CleanupNode) throws -> T) throws -> T? {
        var parts = path.split(separator: "/").map(String.init)
        guard path == "/" + parts.joined(separator: "/"), !path.utf8.contains(0),
            !parts.contains("."), !parts.contains(".."), let name = parts.popLast()
        else { throw Issue.unsafe }
        #if LISA_PROOF_CONTAINER
            // The sandbox grants its own container, not directory listings above it.
            let anchor = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
            guard path == anchor || path.hasPrefix(anchor + "/") else { throw Issue.unsafe }
            parts = Array(parts.dropFirst(anchor.split(separator: "/").count))
            let leaf = path == anchor ? "." : name
        #else
            let anchor = "/"
            let leaf = name
        #endif
        var fd = open(anchor, flags)
        guard fd >= 0 else { throw Issue.unavailable }
        defer { close(fd) }
        var parents = [Identity]()
        var st = stat()
        #if LISA_PROOF_CONTAINER
            guard fstat(fd, &st) == 0, st.st_uid == geteuid() else { throw Issue.unsafe }
            parents.append(Identity(st))
        #endif
        for part in parts {
            let next = openat(fd, part, flags)
            if next < 0 && errno == ENOENT { return nil }
            guard next >= 0 else { throw Issue.unsafe }
            close(fd)
            fd = next
            guard fstat(fd, &st) == 0 else { throw Issue.unavailable }
            parents.append(Identity(st))
        }
        if fstatat(fd, leaf, &st, AT_SYMLINK_NOFOLLOW) != 0 {
            if errno == ENOENT { return nil }
            throw Issue.unavailable
        }
        let kind = st.st_mode & S_IFMT
        let identity = Identity(st)
        guard st.st_uid == geteuid(), parents.last?.device == identity.device,
            kind == S_IFDIR || (st.st_nlink == 1 && (kind == S_IFREG || (links && kind == S_IFLNK)))
        else { throw Issue.unsafe }
        #if canImport(Darwin)
            let changed = st.st_ctimespec
        #else
            let changed = st.st_ctim
        #endif
        let node = CleanupNode(
            path: path, parents: parents, id: identity, directory: kind == S_IFDIR,
            link: kind == S_IFLNK,
            version: [
                Int64(st.st_size), Int64(changed.tv_sec),
                Int64(changed.tv_nsec), Int64(st.st_mode),
            ])
        return try body(fd, node)
    }

    static func find(_ path: String, links: Bool = false) throws -> Self? {
        try inspect(path, links: links) { _, node in node }
    }

    func check(_ node: Self) throws {
        guard node == self || (directory && node.directory && node.parents == parents && node.id == id)
        else { throw Issue.changed }
    }

    func descriptor() throws -> Int32 {
        guard !link,
            let fd = try Self.inspect(
                path, links: false,
                { parent, current -> Int32 in
                    try check(current)
                    #if LISA_PROOF_CONTAINER
                        let leaf = current.parents.last == current.id ? "." : name
                    #else
                        let leaf = name
                    #endif
                    let fd = openat(
                        parent, leaf, directory ? Self.flags : O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
                    guard fd >= 0 else { throw Issue.unavailable }
                    var st = stat()
                    guard fstat(fd, &st) == 0, Identity(st) == id else {
                        close(fd)
                        throw Issue.changed
                    }
                    return fd
                })
        else { throw Issue.changed }
        return fd
    }

    func names() throws -> [String] {
        guard directory else { throw Issue.unsafe }
        let fd = try descriptor()
        guard let dir = fdopendir(fd) else {
            close(fd)
            throw Issue.unavailable
        }
        defer { closedir(dir) }
        var names = [String]()
        while true {
            errno = 0
            guard let entry = readdir(dir) else {
                guard errno == 0, Set(names).count == names.count else { throw Issue.unavailable }
                return names.sorted()
            }
            let name = withUnsafeBytes(of: &entry.pointee.d_name) { bytes in
                String(validating: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
            }
            guard let name else { throw Issue.unsafe }
            if name != "." && name != ".." { names.append(name) }
        }
    }

    func data() throws -> Data {
        guard !directory, version[0] <= 128 * 1024 * 1024 else { throw Issue.unsafe }
        let file = FileHandle(fileDescriptor: try descriptor(), closeOnDealloc: true)
        defer { try? file.close() }
        let data = try file.readToEnd() ?? Data()
        guard data.count == version[0], try Self.find(path) == self else { throw Issue.changed }
        return data
    }

    func text() throws -> String { String(decoding: try data(), as: UTF8.self) }

    func remove() throws {
        guard parents.last != id else { throw Issue.unsafe }
        let removed = try Self.inspect(path, links: link) { parent, current in
            try check(current)
            guard try Self.find(path, links: link) == current,
                unlinkat(parent, name, directory ? AT_REMOVEDIR : 0) == 0
            else { throw Issue.changed }
            var st = stat()
            guard fstatat(parent, name, &st, AT_SYMLINK_NOFOLLOW) != 0, errno == ENOENT else { throw Issue.changed }
            return true
        }
        guard removed == true else { throw Issue.changed }
    }
}

/// Never unlink the object providing exclusion during its lifetime.
final class CleanupLease {
    private let fd: Int32
    init(_ node: CleanupNode, exclusive: Bool = true) throws {
        let descriptor = try node.descriptor()
        guard flock(descriptor, (exclusive ? LOCK_EX : LOCK_SH) | LOCK_NB) == 0 else {
            close(descriptor)
            throw CleanupNode.Issue.busy
        }
        fd = descriptor
    }
    deinit { close(fd) }
}
