// Synthetic X.509 certificates for the M3 cases (R2 plan §4.1, §5.1): self-signed P-256 certificates that a small
// DER builder assembles and signs, so that Core's TLS identity and devices' transport certificates exist without a
// certificate authority, an `openssl` process or any file outside the case's directory. They are test material: the
// production issuer is P-08's, and a device's certificate is its platform's.

import Foundation
import LisaAPIContract
import LisaCrypto

/// DER encoding of the few ASN.1 types a certificate needs (X.690).
enum DER {
    static func length(_ count: Int) -> [UInt8] {
        guard count >= 0x80 else { return [UInt8(count)] }
        var bytes = [UInt8]()
        var value = count
        while value > 0 {
            bytes.insert(UInt8(value & 0xFF), at: 0)
            value >>= 8
        }
        return [0x80 | UInt8(bytes.count)] + bytes
    }

    static func element(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] { [tag] + length(content.count) + content }

    static func sequence(_ items: [UInt8]...) -> [UInt8] { element(0x30, items.flatMap { $0 }) }

    static func set(_ items: [UInt8]...) -> [UInt8] { element(0x31, items.flatMap { $0 }) }

    /// A non-negative INTEGER from big-endian magnitude bytes.
    static func integer(magnitude bytes: [UInt8]) -> [UInt8] {
        var trimmed = Array(bytes.drop { $0 == 0 })
        if trimmed.isEmpty { trimmed = [0] }
        if trimmed[0] & 0x80 != 0 { trimmed.insert(0, at: 0) }
        return element(0x02, trimmed)
    }

    static func objectIdentifier(_ arcs: [UInt64]) -> [UInt8] {
        var content = [UInt8(arcs[0] * 40 + arcs[1])]
        for arc in arcs.dropFirst(2) {
            var chunk = [UInt8(arc & 0x7F)]
            var value = arc >> 7
            while value > 0 {
                chunk.insert(UInt8(0x80 | (value & 0x7F)), at: 0)
                value >>= 7
            }
            content += chunk
        }
        return element(0x06, content)
    }

    static func utf8String(_ text: String) -> [UInt8] { element(0x0C, Array(text.utf8)) }

    static func bitString(_ bytes: [UInt8]) -> [UInt8] { element(0x03, [0] + bytes) }

    static func octetString(_ bytes: [UInt8]) -> [UInt8] { element(0x04, bytes) }

    /// A context-specific constructed tag, `[number] EXPLICIT`.
    static func explicit(_ number: UInt8, _ content: [UInt8]) -> [UInt8] { element(0xA0 | number, content) }

    /// UTCTime through 2049 and GeneralizedTime from 2050 (RFC 5280 §4.1.2.5), in seconds since 1970.
    static func time(_ seconds: Int64) -> [UInt8] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.calendar = Calendar(identifier: .gregorian)
        let date = Date(timeIntervalSince1970: TimeInterval(seconds))
        formatter.dateFormat = "yyyy"
        let year = Int(formatter.string(from: date)) ?? 0
        if (1950...2049).contains(year) {
            formatter.dateFormat = "yyMMddHHmmss'Z'"
            return element(0x17, Array(formatter.string(from: date).utf8))
        }
        formatter.dateFormat = "yyyyMMddHHmmss'Z'"
        return element(0x18, Array(formatter.string(from: date).utf8))
    }
}

/// A self-signed P-256 certificate: its DER and what a TLS server reports of it to a request handler.
struct SyntheticCertificate: Sendable {
    let der: Data
    let subjectPublicKeyInfo: Data
    /// Seconds since 1970.
    let notValidBefore: Int64
    let notValidAfter: Int64

    static let ecdsaWithSHA256: [UInt64] = [1, 2, 840, 10045, 4, 3, 2]

    /// Builds and signs an X.509 v3 certificate for `key`, with a common name, an optional DNS name and
    /// `basicConstraints` saying it is no certificate authority.
    init(
        key: SoftwareP256SigningKey, commonName: String, dnsName: String? = nil, notValidBefore: Int64,
        notValidAfter: Int64
    ) throws {
        let algorithm = DER.sequence(DER.objectIdentifier(Self.ecdsaWithSHA256))
        let name = DER.sequence(
            DER.set(DER.sequence(DER.objectIdentifier([2, 5, 4, 3]), DER.utf8String(commonName))))
        var serial = (0..<16).map { _ in UInt8.random(in: 0...255) }
        serial[0] &= 0x7F
        serial[0] |= 0x01
        var extensions = [
            DER.sequence(DER.objectIdentifier([2, 5, 29, 19]), DER.octetString(DER.sequence()))
        ]
        if let dnsName {
            let alternativeNames = DER.sequence(DER.element(0x82, Array(dnsName.utf8)))
            extensions.append(DER.sequence(DER.objectIdentifier([2, 5, 29, 17]), DER.octetString(alternativeNames)))
        }
        let spki = Array(key.publicKey.spkiDER)
        let tbs = DER.sequence(
            DER.explicit(0, DER.integer(magnitude: [2])), DER.integer(magnitude: serial), algorithm, name,
            DER.sequence(DER.time(notValidBefore), DER.time(notValidAfter)), name, spki,
            DER.explicit(3, DER.element(0x30, extensions.flatMap { $0 })))
        let raw = Array(try key.signNow(Data(tbs)).rawRepresentation)
        let signature = DER.sequence(
            DER.integer(magnitude: Array(raw[0..<32])), DER.integer(magnitude: Array(raw[32..<64])))
        der = Data(DER.sequence(tbs, algorithm, DER.bitString(signature)))
        subjectPublicKeyInfo = key.publicKey.spkiDER
        self.notValidBefore = notValidBefore
        self.notValidAfter = notValidAfter
    }

    /// The certificate in PEM.
    var pem: String {
        let encoded = der.base64EncodedString()
        var lines = [String]()
        var index = encoded.startIndex
        while index < encoded.endIndex {
            let end = encoded.index(index, offsetBy: 64, limitedBy: encoded.endIndex) ?? encoded.endIndex
            lines.append(String(encoded[index..<end]))
            index = end
        }
        return "-----BEGIN CERTIFICATE-----\n" + lines.joined(separator: "\n") + "\n-----END CERTIFICATE-----\n"
    }

    /// What the TLS server hands Core's request handler for a connection that presented this certificate.
    var leaf: APIClientLeaf {
        APIClientLeaf(
            subjectPublicKeyInfo: Array(subjectPublicKeyInfo), notValidBefore: notValidBefore,
            notValidAfter: notValidAfter, certificateDER: Array(der))
    }
}
