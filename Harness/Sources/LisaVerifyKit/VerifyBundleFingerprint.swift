// X1 · D-78.2. Keep this portable between the proof app and the verification host.
// F4 exercises both implementations against independent byte-level fixtures.
import Foundation
import LisaCrypto

public enum VerifyBundleFingerprint {
    public enum Failure: Error {
        case unreadableBundle
        case invalidPath
        case missingPayload
    }

    private static func isMachO(_ data: Data) -> Bool {
        guard data.count >= 4 else { return false }
        switch data.prefix(4).reduce(UInt32(0), { ($0 << 8) | UInt32($1) }) {
        case 0xFEED_FACE, 0xFEED_FACF, 0xCEFA_EDFE, 0xCFFA_EDFE, 0xCAFE_BABE, 0xCAFE_BABF, 0xBEBA_FECA, 0xBFBA_FECA:
            return true
        default: return false
        }
    }

    public static func compute(_ app: URL) throws -> String {
        let root = app.resolvingSymlinksInPath().standardizedFileURL
        let mac = FileManager.default.fileExists(atPath: root.appendingPathComponent("Contents/Info.plist").path)
        let info = mac ? "Contents/Info.plist" : "Info.plist"
        let identity = (mac ? "Contents/Resources/" : "") + "LisaProofBuildIdentity.plist"
        let profile = mac ? "Contents/embedded.provisionprofile" : "embedded.mobileprovision"
        let main = mac ? "Contents/MacOS/LisaProof" : "LisaProof"
        let required = Set([info, identity, profile, main])
        var digests: [String: String] = [:]
        func visit(_ folder: URL, prefix: String) throws {
            for url in try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey])
            {
                let name = url.lastPathComponent
                let path = prefix + name
                guard !name.contains("/"), name.rangeOfCharacter(from: .controlCharacters) == nil else {
                    throw Failure.invalidPath
                }
                let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey])
                if values.isSymbolicLink == true {
                    // Frameworks may expose aliases to the actual files in Versions/A.
                    let resolved = url.resolvingSymlinksInPath().standardizedFileURL
                    guard resolved.path.hasPrefix(root.path + "/"), !required.contains(path),
                        FileManager.default.fileExists(atPath: resolved.path)
                    else { throw Failure.invalidPath }
                    continue
                }
                if name == "_CodeSignature" { continue }
                if values.isDirectory == true {
                    try visit(url, prefix: path + "/")
                } else {
                    guard values.isRegularFile == true else { throw Failure.unreadableBundle }
                    let bytes = try Data(contentsOf: url, options: [.mappedIfSafe])
                    let binary = isMachO(bytes)
                    if path == main && !binary { throw Failure.missingPayload }
                    if binary || required.contains(path) {
                        guard !bytes.isEmpty, digests[path] == nil else { throw Failure.invalidPath }
                        digests[path] = Digests.sha256Hex(bytes)
                    }
                }
            }
        }
        try visit(root, prefix: "")
        guard required.isSubset(of: digests.keys) else { throw Failure.missingPayload }
        let manifest = digests.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
            .map { "\($0)\t\(digests[$0]!)\n" }.joined()
        return Digests.sha256Hex(manifest)
    }
}
