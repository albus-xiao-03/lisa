import Foundation

/// Private result versions keep the directory identity separate from the digest of the whole tree.
enum X1ResultInventory {
    enum Issue: String, Error {
        case product = "existing application product"
        case testRun = "existing test-run file"
        case unsafe = "unsafe evidence location"
        case changed = "changed, missing or replaced result"
        case unreadable = "unreadable or incomplete result"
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

    static func version(_ url: URL) throws -> String {
        guard try directory(url) else { throw Issue.changed }
        let id = try VerifyAppleEvidence.folderID(url)
        var manifest = Data()
        func walk(_ dir: URL) throws {
            for child in try children(dir) {
                guard let item = try info(child) else { throw Issue.changed }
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
        guard try VerifyAppleEvidence.folderID(url) == id else { throw Issue.changed }
        return id + "|" + VerifyAppleEvidence.digest(manifest)
    }

    /// Scan direct and per-project roots, even after product resolution narrows the build location.
    static func collect(_ folder: URL, preparing: Bool, tolerate: (String, Issue) throws -> Void = { _, e in throw e })
        throws -> [String: String]
    {
        var result = [String: String]()
        func inspect(_ path: URL, products: Bool = false, external: Bool = false) throws {
            guard try present(path) else { return }
            for url in try children(path) {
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
                + children(dd).filter { child in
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
