// The §3.4 lookup for an unseen delete and Core's signed proof of its final non-application (R2 plan §3.4, §5.1).

import Foundation
import LisaCrypto

/// The verified roster revocation a lookup or proof refers to.
public struct RevocationReference: Hashable, Sendable {
    public let rosterVersion: Int64
    public let rosterDigest: Digest256

    public init(rosterVersion: Int64, rosterDigest: Digest256) {
        self.rosterVersion = rosterVersion
        self.rosterDigest = rosterDigest
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["roster_digest", "roster_version"])
        rosterVersion = try reader.integer("roster_version", in: 1...CanonicalValue.maximumIntegerMagnitude)
        rosterDigest = try reader.digest("roster_digest")
    }

    var canonical: CanonicalValue {
        .object(["roster_digest": .digest(rosterDigest), "roster_version": .integer(rosterVersion)])
    }
}

/// The metadata-only lookup a holding replica sends for one held delete. It never carries the delete, its signature
/// or held content. Core derives the requester from the authenticated session.
public struct FinalNonApplicationLookup: CanonicalMessage, Hashable {
    public static let messageName = "final_non_application_lookup"

    public let challenge: Data
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let headConfirmation: Int64
    public let revocation: RevocationReference
    public let originKeyID: KeyID
    public let dot: Dot
    public let operationID: OperationID
    public let bodyDigest: Digest256

    public init(
        challenge: Data, dataset: DatasetID, epoch: RecoveryEpoch, headConfirmation: Int64,
        revocation: RevocationReference, originKeyID: KeyID, dot: Dot, operationID: OperationID, bodyDigest: Digest256
    ) throws {
        guard challenge.count == 32 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).challenge", "a challenge is 32 random bytes")
        }
        self.challenge = Data(challenge)
        self.dataset = dataset
        self.epoch = epoch
        self.headConfirmation = headConfirmation
        self.revocation = revocation
        self.originKeyID = originKeyID
        self.dot = dot
        self.operationID = operationID
        self.bodyDigest = bodyDigest
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "body_digest", "challenge", "dataset", "epoch", "head_confirmation", "incarnation", "operation_id",
                "origin", "origin_key_id", "revocation", "sequence",
            ])
        try self.init(
            challenge: reader.bytes("challenge", count: 32), dataset: reader.id("dataset", as: DatasetID.self),
            epoch: reader.id("epoch", as: RecoveryEpoch.self),
            headConfirmation: reader.integer("head_confirmation", in: 0...CanonicalValue.maximumIntegerMagnitude),
            revocation: RevocationReference(
                canonical: reader.object("revocation"), at: "\(Self.messageName).revocation"),
            originKeyID: reader.keyID("origin_key_id"),
            dot: Dot(
                origin: reader.id("origin", as: InstallationID.self),
                incarnation: reader.id("incarnation", as: IncarnationID.self),
                sequence: reader.integer("sequence", in: 1...CanonicalValue.maximumIntegerMagnitude)),
            operationID: reader.id("operation_id", as: OperationID.self), bodyDigest: reader.digest("body_digest"))
    }

    public var canonical: CanonicalValue {
        .object([
            "body_digest": .digest(bodyDigest), "challenge": .bytes(challenge), "dataset": .id(dataset),
            "epoch": .id(epoch), "head_confirmation": .integer(headConfirmation), "incarnation": .id(dot.incarnation),
            "operation_id": .id(operationID), "origin": .id(dot.origin), "origin_key_id": .keyID(originKeyID),
            "revocation": revocation.canonical, "sequence": .integer(dot.sequence),
        ])
    }
}

/// Core's signed assertion that, at one committed cut at or after the origin's effective revocation, the named delete
/// was never applied and can never take effect. It is a read-only lookup result, distinct from a receipt.
public struct FinalNonApplicationProofBody: SignedBody, Hashable {
    public static let messageName = "final_non_application"
    public static let purpose = SigningPurpose.finalNonApplication

    /// The authenticated requester and its fresh challenge.
    public let requester: InstallationID
    public let challenge: Data
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    /// The confirmed lineage: the recovery head confirmation the cut belongs to.
    public let headConfirmation: Int64
    /// The committed cut the assertion covers.
    public let coveredPosition: LogPosition
    public let revocation: RevocationReference
    /// Where the origin's revocation took effect; the covered cut is at or after it.
    public let effectivePosition: LogPosition
    public let originKeyID: KeyID
    public let dot: Dot
    public let operationID: OperationID
    /// The canonical body digest, which commits to the delete verb and the exact item.
    public let bodyDigest: Digest256
    public let issuedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        requester: InstallationID, challenge: Data, dataset: DatasetID, epoch: RecoveryEpoch, headConfirmation: Int64,
        coveredPosition: LogPosition, revocation: RevocationReference, effectivePosition: LogPosition,
        originKeyID: KeyID, dot: Dot, operationID: OperationID, bodyDigest: Digest256, issuedMilliseconds: Int64,
        signerKeyID: KeyID
    ) throws {
        guard challenge.count == 32 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).challenge", "a challenge is 32 random bytes")
        }
        guard coveredPosition >= effectivePosition else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.messageName).covered_position", "the cut precedes the effective revocation")
        }
        guard requester != dot.origin else {
            throw ProtocolError(.bindingMismatch, at: "\(Self.messageName).requester", "the origin cannot request it")
        }
        self.requester = requester
        self.challenge = Data(challenge)
        self.dataset = dataset
        self.epoch = epoch
        self.headConfirmation = headConfirmation
        self.coveredPosition = coveredPosition
        self.revocation = revocation
        self.effectivePosition = effectivePosition
        self.originKeyID = originKeyID
        self.dot = dot
        self.operationID = operationID
        self.bodyDigest = bodyDigest
        self.issuedMilliseconds = issuedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "body_digest", "challenge", "covered_position", "dataset", "effective_position", "epoch",
                "head_confirmation", "incarnation", "issued_ms", "key_id", "operation_id", "origin", "origin_key_id",
                "requester", "revocation", "sequence",
            ])
        try self.init(
            requester: reader.id("requester", as: InstallationID.self), challenge: reader.bytes("challenge", count: 32),
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            headConfirmation: reader.integer("head_confirmation", in: 0...CanonicalValue.maximumIntegerMagnitude),
            coveredPosition: reader.position("covered_position"),
            revocation: RevocationReference(
                canonical: reader.object("revocation"), at: "\(Self.messageName).revocation"),
            effectivePosition: reader.position("effective_position"), originKeyID: reader.keyID("origin_key_id"),
            dot: Dot(
                origin: reader.id("origin", as: InstallationID.self),
                incarnation: reader.id("incarnation", as: IncarnationID.self),
                sequence: reader.integer("sequence", in: 1...CanonicalValue.maximumIntegerMagnitude)),
            operationID: reader.id("operation_id", as: OperationID.self), bodyDigest: reader.digest("body_digest"),
            issuedMilliseconds: reader.instant("issued_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "body_digest": .digest(bodyDigest), "challenge": .bytes(challenge),
            "covered_position": .position(coveredPosition), "dataset": .id(dataset),
            "effective_position": .position(effectivePosition), "epoch": .id(epoch),
            "head_confirmation": .integer(headConfirmation), "incarnation": .id(dot.incarnation),
            "issued_ms": .integer(issuedMilliseconds), "key_id": .keyID(signerKeyID), "operation_id": .id(operationID),
            "origin": .id(dot.origin), "origin_key_id": .keyID(originKeyID), "requester": .id(requester),
            "revocation": revocation.canonical, "sequence": .integer(dot.sequence),
        ])
    }
}

public typealias SignedFinalNonApplicationProof = SignedMessage<FinalNonApplicationProofBody>
