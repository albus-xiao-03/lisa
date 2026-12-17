import Foundation

/// Private result versions keep the directory identity separate from the digest of the whole tree.
enum X1ResultInventory {
    enum Issue: String, Error {
        case product = "existing application product"
        case testRun = "existing test-run file"
        case unsafe = "unsafe evidence location"
        case changed = "changed, missing or replaced result"
        case unreadable = "unreadable or incomplete result"
        case missingParent = "missing evidence parent"
        case replacedParent = "replaced evidence parent"
        case missingOriginal = "authoritative original missing"
        case changedOriginal = "authoritative original changed"
        case replacedOriginal = "authoritative original replaced"
        case changedCopy = "historical copy changed"
        case partial = "historical copy partially deleted"
        case replacedCopy = "historical copy replaced"
        case type = "result object type changed"
        case reused = "retired location reused"
        case unstable = "inconsistent result observation"
        case pending = "retirement pending original verification"
        case unknown = "unattributed historical result"
        case conflict = "conflicting source attribution"
    }

    private static func info(_ url: URL) throws -> stat? {
        var item = stat()
        if lstat(url.path, &item) != 0 {
            if errno == ENOENT { return nil }
            if errno == ENOTDIR || errno == ELOOP { throw Issue.unsafe }
            throw Issue.unreadable
        }
        guard item.st_mode & S_IFMT != S_IFLNK else { throw Issue.unsafe }
        return item
    }

    private static func directory(_ url: URL) throws -> Bool {
        guard let item = try info(url) else { return false }
        guard item.st_mode & S_IFMT == S_IFDIR,
            url.path.rangeOfCharacter(from: .controlCharacters) == nil,
            url.resolvingSymlinksInPath().standardizedFileURL.path == url.path
        else { throw Issue.unsafe }
        guard (try? VerifyAppleEvidence.existing(url, directory: true)) != nil else { throw Issue.unreadable }
        return true
    }

    private static func children(_ url: URL) throws -> [URL] {
        guard let list = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        else { throw Issue.unreadable }
        return list.sorted { $0.lastPathComponent.utf8.lexicographicallyPrecedes($1.lastPathComponent.utf8) }
    }

    /// Private admission pins. The action digest deliberately excludes filesystem identities.
    struct Pin: Codable, Equatable {
        let parents: [String]
        let members: Int
    }

    struct Observation: Equatable {
        let pin: Pin
        // Only a proven absent leaf has a stamp. Do not journal volatile directory times.
        let absence: String?
    }

    /// Start at / so even a redirected ancestor of the registered try cannot be followed.
    /// Only ENOENT at the final component can be evidence of a missing bundle.
    static func observe(
        _ path: String, root: String, expected: String, pin: Pin?, original: Bool, retired: Bool = false
    ) throws -> Observation {
        let parts = path.components(separatedBy: "/").dropFirst()
        guard root.hasPrefix("/"), path.utf8.starts(with: (root + "/").utf8),
            let leaf = parts.last, !parts.contains(where: { ["", ".", ".."].contains($0) }),
            path.rangeOfCharacter(from: .controlCharacters) == nil
        else { throw Issue.unsafe }
        let start = root.components(separatedBy: "/").count - 2
        let flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
        var fd = open("/", flags)
        guard fd >= 0 else { throw Issue.unreadable }
        defer { close(fd) }
        var parents = [String]()
        var parent = stat()
        func identity(_ info: stat) -> String { "\(info.st_dev):\(info.st_ino)" }
        for (i, component) in parts.dropLast().enumerated() {
            let next = openat(fd, component, flags)
            if next < 0 {
                if errno == ENOENT { throw Issue.missingParent }
                if errno == ENOTDIR || errno == ELOOP { throw Issue.unsafe }
                throw Issue.unreadable
            }
            close(fd)
            fd = next
            if i < start { continue }
            let previous = parent.st_dev
            guard fstat(fd, &parent) == 0 else { throw Issue.unreadable }
            if i > start && previous != parent.st_dev { throw Issue.unsafe }
            parents.append(identity(parent))
        }
        if let pin, pin.parents != parents { throw Issue.replacedParent }
        func entry() throws -> stat? {
            var item = stat()
            if fstatat(fd, leaf, &item, AT_SYMLINK_NOFOLLOW) == 0 {
                if retired { throw Issue.reused }
                guard item.st_mode & S_IFMT != S_IFLNK, item.st_dev == parent.st_dev else { throw Issue.unsafe }
                guard item.st_mode & S_IFMT == S_IFDIR else { throw Issue.type }
                guard expected.hasPrefix(identity(item) + "|") else {
                    throw original ? Issue.replacedOriginal : Issue.replacedCopy
                }
                return item
            }
            guard errno == ENOENT else { throw Issue.unreadable }
            return nil
        }
        let url = URL(fileURLWithPath: path)
        guard try entry() != nil else {
            if original { throw Issue.missingOriginal }
            guard let pin else { throw Issue.changed }
            func stamp(_ info: stat) -> String {
                #if canImport(Darwin)
                    let (m, c) = (info.st_mtimespec, info.st_ctimespec)
                #else
                    let (m, c) = (info.st_mtim, info.st_ctim)
                #endif
                return "\(m.tv_sec):\(m.tv_nsec):\(c.tv_sec):\(c.tv_nsec)"
            }
            let dir = url.deletingLastPathComponent()
            let list = try children(dir)
            var after = stat()
            guard fstat(fd, &after) == 0 else { throw Issue.unreadable }
            guard try entry() == nil, !list.contains(where: { $0.lastPathComponent == leaf }) else {
                throw retired ? Issue.reused : Issue.unstable
            }
            guard try VerifyAppleEvidence.folderID(dir) == identity(parent) else { throw Issue.replacedParent }
            // A sibling write requires a stable retry. It does not prove reuse of this slot.
            guard stamp(parent) == stamp(after) else { throw Issue.unreadable }
            return Observation(pin: pin, absence: stamp(after))
        }
        var members = 0
        let actual = try version(url) { members = $0 }
        guard try entry() != nil else { throw Issue.unstable }
        if actual != expected {
            if original { throw Issue.changedOriginal }
            if let pin, members < pin.members { throw Issue.partial }
            throw Issue.changedCopy
        }
        return Observation(pin: Pin(parents: parents, members: members), absence: nil)
    }

    static func version(_ url: URL, count: (Int) -> Void = { _ in }) throws -> String {
        guard try directory(url) else { throw Issue.changed }
        let id = try VerifyAppleEvidence.folderID(url)
        var manifest = Data()
        var members = 0
        func walk(_ dir: URL) throws {
            for child in try children(dir) {
                guard let item = try info(child) else { throw Issue.changed }
                members += 1
                let name = child.lastPathComponent
                guard name.rangeOfCharacter(from: .controlCharacters) == nil else { throw Issue.unsafe }
                manifest.append(contentsOf: name.utf8)
                manifest.append(0)
                switch item.st_mode & S_IFMT {
                case S_IFDIR:
                    guard try directory(child) else { throw Issue.changed }
                    manifest.append(1)
                    try walk(child)
                case S_IFREG:
                    guard item.st_nlink == 1 else { throw Issue.unsafe }
                    guard let bytes = try? VerifyAppleEvidence.stableBytes(child) else { throw Issue.unreadable }
                    manifest.append(2)
                    manifest.append(contentsOf: VerifyAppleEvidence.digest(bytes).utf8)
                default: throw Issue.unsafe
                }
                guard let after = try info(child), item.st_dev == after.st_dev, item.st_ino == after.st_ino,
                    item.st_nlink == after.st_nlink
                else { throw Issue.changed }
            }
            manifest.append(0)
        }
        try walk(url)
        count(members)
        guard try VerifyAppleEvidence.folderID(url) == id else { throw Issue.changed }
        return id + "|" + VerifyAppleEvidence.digest(manifest)
    }

    /// Scan direct and per-project roots, even after product resolution narrows the build location.
    static func collect(_ folder: URL, preparing: Bool, tolerate: (String, Issue) throws -> Void = { _, e in throw e })
        throws -> [String: String]
    {
        var result = [String: String]()
        func listed(_ url: URL) throws -> [URL] {
            do { return try children(url) } catch let issue as Issue {
                try tolerate(url.path, issue)
                return []
            }
        }
        func inspect(_ path: URL, products: Bool = false, external: Bool = false) throws {
            guard try present(path) else { return }
            for url in try listed(path) {
                if preparing {
                    if url.pathExtension == "xctestrun" { throw Issue.testRun }
                    if url.lastPathComponent == "LisaProof.app" { throw Issue.product }
                    if url.pathExtension != "xcresult", let item = try info(url), item.st_mode & S_IFMT == S_IFDIR,
                        try info(url.appendingPathComponent("LisaProof.app")) != nil
                    {
                        throw Issue.product
                    }
                }
                guard url.pathExtension == "xcresult" else { continue }
                guard !products && !(preparing && external), result[url.path] == nil else { throw Issue.unsafe }
                do { result[url.path] = try version(url) } catch let issue as Issue { try tolerate(url.path, issue) }
            }
        }
        let dd = folder.appendingPathComponent("dd")
        func present(_ url: URL) throws -> Bool {
            do { return try directory(url) } catch let issue as Issue {
                try tolerate(url.path, issue)
                return false
            }
        }
        if try present(dd) {
            let roots =
                try [dd]
                + listed(dd).filter { child in
                    do { return try info(child).map { $0.st_mode & S_IFMT == S_IFDIR } == true } catch let issue
                        as Issue
                    {
                        try tolerate(child.path, issue)
                        return false
                    }
                }
            for root in roots {
                if preparing, try directory(root.appendingPathComponent("Build")) {
                    try inspect(root.appendingPathComponent("Build/Products"), products: true)
                }
                if try present(root.appendingPathComponent("Logs")) {
                    try inspect(root.appendingPathComponent("Logs/Test"))
                }
            }
        }
        try inspect(folder.appendingPathComponent("results"), external: true)
        return result
    }
}
