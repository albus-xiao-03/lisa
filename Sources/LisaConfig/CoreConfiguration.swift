// The `core` section: Core mode (R2 plan §3.3, §5.1). The host keeps its dataset's Core ledger and serves members over
// `/v2` on its native TLS listener for devices. It is off by default and starts only in a new data directory.

import Foundation
import LisaSecrets

/// Core mode. When it is enabled, the host is the dataset's Lisa Core: every change to a record that replicates is
/// decided in the Core ledger, and enrolled devices reach Core's member API over TLS with a client certificate and
/// their credential. Core's keys are references to protected secrets, never values.
public struct CoreConfiguration: Hashable, Sendable {
    /// Whether the host runs as Lisa Core.
    public let enabled: Bool
    /// The HTTPS origin devices reach Core at, such as `https://lisa.vpn.example:8443`, published in every roster.
    public let origin: String?
    /// Core's P-256 signing key, an unencrypted PEM private key.
    public let signingKeySecret: SecretReference?
    /// Core's P-256 export key (key agreement), an unencrypted PEM private key. Rosters publish its public key.
    public let exportKeySecret: SecretReference?
    /// SHA-256 digests of the subject public key info of TLS keys the host will switch to, in base64. Rosters publish
    /// them beside the current key's, so devices accept the next certificate once it is installed (R2 plan §4.5).
    public let nextTLSKeyPins: [String]
    /// How far the start of a client certificate's validity may lie ahead of Core's clock, in seconds.
    public let certificateClockSkewSeconds: Int
    /// The directory of Core's evidence journal (R2 plan §6), an absolute path outside the data directory and on
    /// another volume, or nil: Core then keeps no journal.
    public let journalDirectory: String?
    /// Whether the owner accepts a journal directory on the data directory's own volume, which a loss of that volume
    /// takes with the data.
    public let journalOnDataVolume: Bool

    /// The pins of other TLS keys a roster may carry beside the current key's.
    public static let maximumNextTLSKeyPins = 3

    /// Off.
    public static let defaultValue = CoreConfiguration(
        enabled: false, origin: nil, signingKeySecret: nil, exportKeySecret: nil, nextTLSKeyPins: [],
        certificateClockSkewSeconds: 300, journalDirectory: nil, journalOnDataVolume: false)

    static func decode(_ section: ConfigSection?) -> CoreConfiguration {
        let defaults = defaultValue
        guard let section else { return defaults }
        defer { section.finish() }
        return CoreConfiguration(
            enabled: section.bool("enabled", default: defaults.enabled),
            origin: section.validated("origin", maxLength: 256, Self.origin),
            signingKeySecret: section.secret("signingKeySecret"),
            exportKeySecret: section.secret("exportKeySecret"),
            nextTLSKeyPins: pins(section.list("nextTLSKeyPins", maxCount: maximumNextTLSKeyPins)),
            certificateClockSkewSeconds: section.integer(
                "certificateClockSkewSeconds", default: defaults.certificateClockSkewSeconds, in: 0...3600),
            journalDirectory: section.validated("journalDirectory", maxLength: 1024) {
                FilePathRules.absolutePath($0, homeDirectory: section.context.homeDirectory)
            },
            journalOnDataVolume: section.bool("journalOnDataVolume", default: defaults.journalOnDataVolume))
    }

    /// Distinct pins, each the base64 of 32 bytes. An invalid or repeated pin is reported and none is kept.
    static func pins(_ elements: [ConfigValue]?) -> [String] {
        guard let elements else { return [] }
        var pins: [String] = []
        var valid = true
        for element in elements {
            guard let pin = element.validated(maxLength: 44, Self.pin) else {
                valid = false
                continue
            }
            guard !pins.contains(pin) else {
                element.report("repeats an earlier pin", fix: "list each pin once")
                valid = false
                continue
            }
            pins.append(pin)
        }
        return valid ? pins : []
    }

    /// The base64 SHA-256 digest of a key's DER subject public key info, as curl's `--pinnedpubkey` takes it.
    static func pin(_ text: String) -> Result<String, ValueRefusal> {
        guard text.utf8.count == 44, let digest = Data(base64Encoded: text), digest.count == 32 else {
            return .failure(
                ValueRefusal(
                    "must be the base64 SHA-256 digest of a public key's DER subject public key info",
                    fix: "openssl x509 -in next.pem -pubkey -noout | openssl pkey -pubin -outform der | "
                        + "openssl dgst -sha256 -binary | openssl base64"))
        }
        return .success(text)
    }

    /// An origin of exactly `https://host[:port]`: a lower-case DNS name, an IPv4 address or a bracketed IPv6
    /// address, and a port from 1 to 65535 without leading zeros. Core checks the exact form again when it publishes
    /// the origin in a roster.
    static func origin(_ text: String) -> Result<String, ValueRefusal> {
        let refusal = ValueRefusal(
            "must be an https origin with only a host and an optional port, such as https://lisa.vpn.example:8443",
            fix: "write the address devices use to reach this host, without a path")
        let scheme = "https://"
        guard text.hasPrefix(scheme) else { return .failure(refusal) }
        var rest = Substring(text.dropFirst(scheme.count))
        let host: Substring
        if rest.hasPrefix("[") {
            guard let close = rest.firstIndex(of: "]") else { return .failure(refusal) }
            host = rest[rest.index(after: rest.startIndex)..<close]
            guard IPAddress(String(host)) != nil, host.contains(":") else { return .failure(refusal) }
            rest = rest[rest.index(after: close)...]
        } else {
            host = rest.prefix { $0 != ":" }
            let isAddress = IPAddress(String(host)) != nil && !host.contains(":")
            let isName =
                NetworkAddressRules.isDNSName(String(host)) && !host.hasSuffix(".") && host == host.lowercased()
            guard isAddress || isName else { return .failure(refusal) }
            rest = rest.dropFirst(host.count)
        }
        guard !rest.isEmpty else { return .success(text) }
        let digits = rest.dropFirst()
        guard rest.first == ":", (1...5).contains(digits.count), digits.first != "0",
            digits.allSatisfy({ $0.isASCII && $0.isNumber }), let port = Int(digits), (1...65_535).contains(port)
        else { return .failure(refusal) }
        return .success(text)
    }
}
