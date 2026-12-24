// P-256 ECDSA signatures with SHA-256: fixed-width r || s, canonical low-s, strict range checks (R2 plan §3.2).

import Crypto
import Foundation

/// Why a signature encoding was refused.
public enum P256SignatureError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The signature is not exactly 64 bytes (32-byte big-endian r, then 32-byte big-endian s).
    case invalidLength(Int)
    /// r or s is zero, or not below the group order.
    case outOfRange
    /// s is above half the group order. Lisa accepts only the low-s form of each signature.
    case highS

    public var description: String {
        switch self {
        case .invalidLength(let count): "a P-256 signature must be 64 bytes (r || s), not \(count)"
        case .outOfRange: "a signature component is zero or not below the P-256 group order"
        case .highS: "the signature is not in canonical low-s form"
        }
    }
}

/// A P-256 ECDSA signature as 64 bytes: r then s, each a 32-byte big-endian integer, with s in the low half.
///
/// ECDSA signatures are malleable: (r, s) and (r, n − s) both verify. Lisa removes that ambiguity by accepting only
/// 1 ≤ r < n and 1 ≤ s ≤ ⌊n / 2⌋, and by normalizing every signature it produces.
public struct P256Signature: Hashable, Sendable {
    /// The P-256 group order n.
    static let order: [UInt8] = [
        0xFF, 0xFF, 0xFF, 0xFF, 0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xBC, 0xE6,
        0xFA, 0xAD, 0xA7, 0x17, 0x9E, 0x84, 0xF3, 0xB9, 0xCA, 0xC2, 0xFC, 0x63, 0x25, 0x51,
    ]

    /// ⌊n / 2⌋, the largest accepted s.
    static let halfOrder: [UInt8] = [
        0x7F, 0xFF, 0xFF, 0xFF, 0x80, 0x00, 0x00, 0x00, 0x7F, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xDE, 0x73,
        0x7D, 0x56, 0xD3, 0x8B, 0xCF, 0x42, 0x79, 0xDC, 0xE5, 0x61, 0x7E, 0x31, 0x92, 0xA8,
    ]

    /// The 64 signature bytes, r || s.
    public let rawRepresentation: Data

    /// Accepts only a canonical low-s signature.
    public init(rawRepresentation: Data) throws {
        let bytes = [UInt8](rawRepresentation)
        guard bytes.count == 64 else { throw P256SignatureError.invalidLength(bytes.count) }
        let r = Array(bytes[0..<32])
        let s = Array(bytes[32..<64])
        guard !Self.isZero(r), !Self.isZero(s), Self.compare(r, Self.order) < 0, Self.compare(s, Self.order) < 0
        else { throw P256SignatureError.outOfRange }
        guard Self.compare(s, Self.halfOrder) <= 0 else { throw P256SignatureError.highS }
        self.rawRepresentation = Data(bytes)
    }

    /// The low-s form of a signature produced by a signer, which may return either form.
    public static func normalizing(rawRepresentation: Data) throws -> P256Signature {
        let bytes = [UInt8](rawRepresentation)
        guard bytes.count == 64 else { throw P256SignatureError.invalidLength(bytes.count) }
        var s = Array(bytes[32..<64])
        if compare(s, order) < 0, compare(s, halfOrder) > 0 {
            s = subtract(order, s)
        }
        return try P256Signature(rawRepresentation: Data(bytes[0..<32] + s))
    }

    /// Compares two equal-length big-endian unsigned integers.
    static func compare(_ lhs: [UInt8], _ rhs: [UInt8]) -> Int {
        for (left, right) in zip(lhs, rhs) where left != right {
            return left < right ? -1 : 1
        }
        return 0
    }

    static func isZero(_ value: [UInt8]) -> Bool {
        value.allSatisfy { $0 == 0 }
    }

    /// `lhs − rhs` for equal-length big-endian unsigned integers with `lhs ≥ rhs`.
    static func subtract(_ lhs: [UInt8], _ rhs: [UInt8]) -> [UInt8] {
        var result = [UInt8](repeating: 0, count: lhs.count)
        var borrow = 0
        for index in stride(from: lhs.count - 1, through: 0, by: -1) {
            var difference = Int(lhs[index]) - Int(rhs[index]) - borrow
            borrow = difference < 0 ? 1 : 0
            if difference < 0 { difference += 256 }
            result[index] = UInt8(difference)
        }
        return result
    }
}

/// Verification of P-256 ECDSA signatures over SHA-256 of a message.
public enum P256Verification {
    /// Whether `signature` is a valid signature of `message` by `key`. The signature type already guarantees the
    /// canonical low-s form.
    public static func isValid(_ signature: P256Signature, of message: Data, by key: P256PublicKey) -> Bool {
        guard let parsed = try? P256.Signing.ECDSASignature(rawRepresentation: signature.rawRepresentation) else {
            return false
        }
        return key.signingKey.isValidSignature(parsed, for: message)
    }
}

/// A P-256 signing key that Lisa can use without seeing its private bytes. Implementations include protected
/// platform keys and Core's software key.
public protocol P256SigningKeyHandle: Sendable {
    /// The public key that verifies this handle's signatures.
    var publicKey: P256PublicKey { get }

    /// Signs SHA-256 of `message` and returns the canonical low-s signature. A protected key may be unavailable
    /// (for example while the device is locked); then this throws.
    func sign(_ message: Data) async throws -> P256Signature
}

/// A P-256 signing key held in process memory. Lisa Core uses it for its application signing key, loaded from a
/// protected secret file. The private bytes are never described or logged.
public struct SoftwareP256SigningKey: P256SigningKeyHandle, CustomStringConvertible {
    private let key: P256.Signing.PrivateKey

    /// A new random key from the platform generator.
    public init() {
        key = P256.Signing.PrivateKey()
    }

    /// A key from its 32-byte raw scalar.
    public init(rawRepresentation: Data) throws {
        do {
            key = try P256.Signing.PrivateKey(rawRepresentation: rawRepresentation)
        } catch {
            throw P256KeyError.invalidPrivateKey
        }
    }

    /// A key from PEM (PKCS#8 or SEC 1).
    public init(pemRepresentation: String) throws {
        do {
            key = try P256.Signing.PrivateKey(pemRepresentation: pemRepresentation)
        } catch {
            throw P256KeyError.invalidPrivateKey
        }
    }

    public var publicKey: P256PublicKey { P256PublicKey(validatedKey: key.publicKey) }

    /// Signs synchronously. Core signs inside its writer only through prepared immutable bytes.
    public func signNow(_ message: Data) throws -> P256Signature {
        try P256Signature.normalizing(rawRepresentation: key.signature(for: message).rawRepresentation)
    }

    public func sign(_ message: Data) async throws -> P256Signature {
        try signNow(message)
    }

    /// The private key in PEM form, for writing to a protected secret file only.
    public var pemRepresentation: String { key.pemRepresentation }

    public var description: String { "software P-256 signing key \(publicKey.fingerprintHex)" }
}
