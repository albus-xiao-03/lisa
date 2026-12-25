// P-256 key agreement and key confirmation for export-key possession proofs (R2 plan §4.3). Handles derive keys
// without exposing private bytes, so protected platform keys can implement them.

import Crypto
import Foundation

/// A P-256 key-agreement key that Lisa can use without seeing its private bytes. Devices implement it with protected
/// platform keys; one-attempt pairing challenge keys and Core use ``SoftwareP256AgreementKey``.
public protocol P256AgreementKeyHandle: Sendable {
    /// The public key a peer agrees with.
    var publicKey: P256PublicKey { get }

    /// ECDH with `peer`, then HKDF-SHA256 over the shared secret with `salt` and `info`, giving `byteCount` bytes.
    /// A protected key may be unavailable (for example while the device is locked); then this throws.
    func deriveKey(with peer: P256PublicKey, salt: Data, info: Data, byteCount: Int) async throws -> Data
}

/// A P-256 key-agreement key held in process memory. The private bytes are never described or logged.
public struct SoftwareP256AgreementKey: P256AgreementKeyHandle, CustomStringConvertible {
    private let key: P256.KeyAgreement.PrivateKey

    /// A new random key from the platform generator.
    public init() {
        key = P256.KeyAgreement.PrivateKey()
    }

    /// A key from its 32-byte raw scalar.
    public init(rawRepresentation: Data) throws {
        do {
            key = try P256.KeyAgreement.PrivateKey(rawRepresentation: rawRepresentation)
        } catch {
            throw P256KeyError.invalidPrivateKey
        }
    }

    /// A key from PEM (PKCS#8 or SEC 1), such as Core's export key read from a protected secret file.
    public init(pemRepresentation: String) throws {
        do {
            key = try P256.KeyAgreement.PrivateKey(pemRepresentation: pemRepresentation)
        } catch {
            throw P256KeyError.invalidPrivateKey
        }
    }

    public var publicKey: P256PublicKey { P256PublicKey(validatedAgreementKey: key.publicKey) }

    /// Derives synchronously.
    public func deriveKeyNow(with peer: P256PublicKey, salt: Data, info: Data, byteCount: Int) throws -> Data {
        let secret = try key.sharedSecretFromKeyAgreement(with: peer.agreementKey)
        let derived = secret.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: salt, sharedInfo: info, outputByteCount: byteCount)
        return derived.withUnsafeBytes { Data($0) }
    }

    public func deriveKey(with peer: P256PublicKey, salt: Data, info: Data, byteCount: Int) async throws -> Data {
        try deriveKeyNow(with: peer, salt: salt, info: info, byteCount: byteCount)
    }

    public var description: String { "software P-256 agreement key \(publicKey.fingerprintHex)" }
}

/// HMAC-SHA256 key confirmation.
public enum KeyConfirmation {
    /// The 32-byte HMAC-SHA256 of `message` under `key`.
    public static func code(key: Data, message: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: message, using: SymmetricKey(data: key)))
    }

    /// Compares a presented code in time that does not depend on where it differs.
    public static func matches(_ presented: Data, key: Data, message: Data) -> Bool {
        Digests.constantTimeEquals(code(key: key, message: message), presented)
    }
}
