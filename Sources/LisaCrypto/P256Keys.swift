// P-256 public keys in their single accepted encoding, and SHA-256 fingerprints (R2 plan §3.2, §4.2).

import Crypto
import Foundation

/// Why a P-256 public key encoding was refused.
public enum P256KeyError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The DER is not exactly 91 bytes long.
    case invalidLength(Int)
    /// The DER is not a SubjectPublicKeyInfo for id-ecPublicKey on the named curve secp256r1 with an uncompressed
    /// point, in its unique canonical encoding.
    case notNamedP256Uncompressed
    /// The point is not on the curve.
    case invalidPoint
    /// A private key representation could not be used.
    case invalidPrivateKey

    public var description: String {
        switch self {
        case .invalidLength(let count): "a P-256 public key must be 91 bytes of DER, not \(count)"
        case .notNamedP256Uncompressed:
            "the key is not a canonical DER SubjectPublicKeyInfo for named secp256r1 with an uncompressed point"
        case .invalidPoint: "the public key point is not on the P-256 curve"
        case .invalidPrivateKey: "the private key is not a valid P-256 key"
        }
    }
}

/// A P-256 public key held as its exact DER SubjectPublicKeyInfo bytes.
///
/// Only one encoding is accepted: the 91-byte DER for `id-ecPublicKey` with the named curve `secp256r1` and an
/// uncompressed point. Explicit curve parameters, compressed points, other curves, extra or missing bytes and points
/// off the curve are refused, so equal keys always have equal bytes and equal fingerprints.
public struct P256PublicKey: Hashable, Sendable, CustomStringConvertible {
    /// The canonical DER prefix: SEQUENCE { SEQUENCE { id-ecPublicKey, secp256r1 }, BIT STRING (0 unused bits) },
    /// followed by the uncompressed point marker 0x04.
    public static let spkiPrefix = Data([
        0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01, 0x06, 0x08, 0x2A, 0x86, 0x48,
        0xCE, 0x3D, 0x03, 0x01, 0x07, 0x03, 0x42, 0x00, 0x04,
    ])

    /// The length of the only accepted encoding.
    public static let spkiLength = 91

    /// The exact DER SubjectPublicKeyInfo bytes.
    public let spkiDER: Data

    /// Validates `spkiDER` and keeps the bytes unchanged.
    public init(spkiDER: Data) throws {
        guard spkiDER.count == Self.spkiLength else { throw P256KeyError.invalidLength(spkiDER.count) }
        let bytes = Data(spkiDER)
        guard bytes.prefix(Self.spkiPrefix.count) == Self.spkiPrefix else {
            throw P256KeyError.notNamedP256Uncompressed
        }
        // The x9.63 form is the marker byte and both coordinates; swift-crypto refuses points off the curve.
        guard (try? P256.Signing.PublicKey(x963Representation: bytes.suffix(65))) != nil else {
            throw P256KeyError.invalidPoint
        }
        self.spkiDER = bytes
    }

    init(validatedKey key: P256.Signing.PublicKey) {
        spkiDER = Self.spkiPrefix + key.x963Representation.dropFirst()
    }

    init(validatedAgreementKey key: P256.KeyAgreement.PublicKey) {
        spkiDER = Self.spkiPrefix + key.x963Representation.dropFirst()
    }

    /// The SHA-256 digest of the DER bytes.
    public var fingerprint: Data { Digests.sha256(spkiDER) }

    /// The full lower-case hexadecimal SHA-256 fingerprint of the DER bytes. Lisa uses it as the key identifier.
    public var fingerprintHex: String { Digests.sha256Hex(spkiDER) }

    /// The swift-crypto verification key.
    var signingKey: P256.Signing.PublicKey {
        // Validated at construction, so this cannot fail.
        try! P256.Signing.PublicKey(x963Representation: spkiDER.suffix(65))
    }

    /// The same point as a swift-crypto key-agreement key.
    var agreementKey: P256.KeyAgreement.PublicKey {
        // Validated at construction, so this cannot fail.
        try! P256.KeyAgreement.PublicKey(x963Representation: spkiDER.suffix(65))
    }

    public var description: String { "P-256 key \(fingerprintHex)" }
}
