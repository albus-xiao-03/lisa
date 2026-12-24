// A signed message: a canonical body and a low-s P-256 signature over the body's domain-separated bytes.

import Foundation
import LisaCrypto

/// A body that is signed for one purpose by the key it names.
public protocol SignedBody: CanonicalMessage {
    static var purpose: SigningPurpose { get }
    /// The key that signs this body. Including it in the body binds the signer.
    var signerKeyID: KeyID { get }
}

/// `{"body": {…}, "sig": "<64 bytes of base64url>"}`.
public struct SignedMessage<Body: SignedBody>: CanonicalMessage {
    public static var messageName: String { Body.messageName }

    public let body: Body
    public let signature: P256Signature

    public init(body: Body, signature: P256Signature) {
        self.body = body
        self.signature = signature
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Body.messageName, required: ["body", "sig"])
        body = try Body(canonical: reader.object("body"))
        let raw = try reader.bytes("sig", count: 64)
        do {
            signature = try P256Signature(rawRepresentation: raw)
        } catch {
            throw ProtocolError(.invalidSignature, at: "\(Body.messageName).sig", "\(error)")
        }
    }

    public var canonical: CanonicalValue {
        .object(["body": body.canonical, "sig": .bytes(signature.rawRepresentation)])
    }

    /// The bytes the signature covers, before domain separation.
    public var bodyBytes: Data { body.canonicalBytes }

    /// Signs `body` with `key`, which must be the key the body names.
    public static func sign(_ body: Body, with key: some P256SigningKeyHandle) async throws -> SignedMessage {
        guard KeyID(key.publicKey) == body.signerKeyID else {
            throw ProtocolError(.bindingMismatch, at: Body.messageName, "the signing key is not the key the body names")
        }
        let signature = try await DomainSeparation.sign(purpose: Body.purpose, body: body.canonicalBytes, with: key)
        return SignedMessage(body: body, signature: signature)
    }

    /// Verifies the signature with `key`, which must be the key the body names. Whether that key is authorized for
    /// this message is a trust decision made by the caller.
    public func verify(with key: P256PublicKey) throws {
        guard KeyID(key) == body.signerKeyID else {
            throw ProtocolError(.unknownKey, at: Body.messageName, "the body names a different signing key")
        }
        guard DomainSeparation.verify(signature, purpose: Body.purpose, body: bodyBytes, key: key) else {
            throw ProtocolError(.invalidSignature, at: Body.messageName, "the signature does not verify")
        }
    }

    /// SHA-256 of the whole signed message, signature included, under `purpose`. Used where the exact signed bytes
    /// must be bound, such as an enrollment request.
    public func exactDigest(purpose: SigningPurpose) -> Digest256 {
        Digest256.of(canonicalBytes, purpose: purpose)
    }
}

extension SignedMessage: Equatable where Body: Equatable {}

extension SignedMessage: Hashable where Body: Hashable {}
