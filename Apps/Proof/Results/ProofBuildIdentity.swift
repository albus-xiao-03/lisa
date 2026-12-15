// PROOF ONLY — Read this launch independently from the signed build-action receipt.
import Foundation

struct ProofBuildIdentity: Sendable {
    static let launched = ProofBuildIdentity(bundle: .main)
    let fields: [String: String]
    let fingerprint: String?
    let bundleIdentifier: String?
    let shortVersion: String?
    let bundleVersion: String?
    let launchedPath: String?

    init(bundle: Bundle) {
        if let url = bundle.url(forResource: "LisaProofBuildIdentity", withExtension: "plist"),
            let data = try? Data(contentsOf: url),
            let values = try? PropertyListDecoder().decode([String: String].self, from: data)
        {
            fields = values
        } else {
            fields = [:]
        }
        fingerprint = try? ProofBundleFingerprint.compute(bundle.bundleURL)
        bundleIdentifier = bundle.bundleIdentifier
        shortVersion = bundle.infoDictionary?["CFBundleShortVersionString"] as? String
        bundleVersion = bundle.infoDictionary?["CFBundleVersion"] as? String
        #if os(macOS)
            launchedPath = bundle.bundleURL.resolvingSymlinksInPath().standardizedFileURL.path
        #else
            launchedPath = nil
        #endif
    }
    var action: String? { fields["buildAction"] }
    var commit: String? { fields["commit"] }
    var display: String { [action, commit, fingerprint].map { $0 ?? "unavailable" }.joined(separator: " ") }
}
