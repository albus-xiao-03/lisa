// The bounded signed continuity proof that a `lisa-reanchor:2:` owner text names (R2 plan §6 "Lost signer"). Once
// Core's signing key is lost, no continuity statement can carry the old key's signature over a successor (§4.5), so
// the owner vouches for the new key through the text, and the proof, signed with the new key, ties it to the history
// the lost key signed: where that key's validity ends, the epoch it last signed in, the digests of the last rosters it
// signed, and Core's trust at the re-anchor, the first roster and the head of the confirmation that the new key signed.
// The text names the proof by its length and SHA-256 and the head by its exact digest. A device checks all of it
// against the trust it holds before it installs anything (LisaTrust, TrustReanchor.swift).

import Foundation
import LisaCrypto

/// Core's statement, signed with its new key, that the history its lost key signed ends and the new key's begins.
public struct ReanchorBody: SignedBody, Hashable {
    public static let messageName = "reanchor"
    public static let purpose = SigningPurpose.reanchor
    /// The most digests of the old history's rosters a proof names: as many as a device keeps of its own (LisaTrust's
    /// standard policy retains 1024).
    public static let maximumPriorRosters = 1024

    public let dataset: DatasetID
    /// The epoch the re-anchor confirmed, and the confirmation of its head.
    public let epoch: RecoveryEpoch
    public let confirmation: Int64
    /// The key whose private part was lost: Core's current key when the old history ended.
    public let lostKeyID: KeyID
    /// The position where the lost key's validity ends and the new key's begins.
    public let effectivePosition: LogPosition
    /// The epoch the old history ended in.
    public let priorEpoch: RecoveryEpoch
    /// The version of the first roster ``priorRosters`` names.
    public let priorRostersFrom: Int64
    /// The digests of the old history's last rosters, one per version from ``priorRostersFrom``, oldest first; the
    /// last is the old history's last roster.
    public let priorRosters: [Digest256]
    /// The first roster the new key signed, in ``epoch``.
    public let rosterVersion: Int64
    public let rosterDigest: Digest256
    /// The exact digest of the confirmation's signed head (``ReanchorProof/confirmationDigest(_:)``).
    public let headDigest: Digest256
    public let issuedMilliseconds: Int64
    /// The new key.
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, confirmation: Int64, lostKeyID: KeyID, effectivePosition: LogPosition,
        priorEpoch: RecoveryEpoch, priorRostersFrom: Int64, priorRosters: [Digest256], rosterVersion: Int64,
        rosterDigest: Digest256, headDigest: Digest256, issuedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard confirmation >= 1 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).confirmation", "confirmations start at 1")
        }
        guard signerKeyID != lostKeyID else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.messageName).key_id", "the new key must differ from the lost key")
        }
        guard priorEpoch != epoch else {
            throw ProtocolError(
                .epochMismatch, at: "\(Self.messageName).prior_epoch", "a re-anchor starts a new epoch")
        }
        guard (1...Self.maximumPriorRosters).contains(priorRosters.count), priorRostersFrom >= 1 else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.messageName).prior_rosters", "1–\(Self.maximumPriorRosters) rosters from 1")
        }
        let (last, overflow) = priorRostersFrom.addingReportingOverflow(Int64(priorRosters.count - 1))
        guard !overflow, last <= CanonicalValue.maximumIntegerMagnitude, rosterVersion > last else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.messageName).roster_version",
                "the new key's first roster follows the old history's last")
        }
        self.dataset = dataset
        self.epoch = epoch
        self.confirmation = confirmation
        self.lostKeyID = lostKeyID
        self.effectivePosition = effectivePosition
        self.priorEpoch = priorEpoch
        self.priorRostersFrom = priorRostersFrom
        self.priorRosters = priorRosters
        self.rosterVersion = rosterVersion
        self.rosterDigest = rosterDigest
        self.headDigest = headDigest
        self.issuedMilliseconds = issuedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "confirmation", "dataset", "effective_position", "epoch", "head_digest", "issued_ms", "key_id",
                "lost_key_id", "prior_epoch", "prior_rosters", "prior_rosters_from", "roster_digest", "roster_version",
            ])
        let rosters = try reader.array("prior_rosters", maximumCount: Self.maximumPriorRosters, allowEmpty: false)
            .map { element -> Digest256 in
                guard case .string(let text) = element else {
                    throw ProtocolError(.wrongType, at: "\(Self.messageName).prior_rosters", "expected digests")
                }
                return try Digest256(text: text)
            }
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            confirmation: reader.integer("confirmation", in: 1...CanonicalValue.maximumIntegerMagnitude),
            lostKeyID: reader.keyID("lost_key_id"), effectivePosition: reader.position("effective_position"),
            priorEpoch: reader.id("prior_epoch", as: RecoveryEpoch.self),
            priorRostersFrom: reader.integer("prior_rosters_from", in: 1...CanonicalValue.maximumIntegerMagnitude),
            priorRosters: rosters,
            rosterVersion: reader.integer("roster_version", in: 1...CanonicalValue.maximumIntegerMagnitude),
            rosterDigest: reader.digest("roster_digest"), headDigest: reader.digest("head_digest"),
            issuedMilliseconds: reader.instant("issued_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "confirmation": .integer(confirmation), "dataset": .id(dataset),
            "effective_position": .position(effectivePosition), "epoch": .id(epoch), "head_digest": .digest(headDigest),
            "issued_ms": .integer(issuedMilliseconds), "key_id": .keyID(signerKeyID), "lost_key_id": .keyID(lostKeyID),
            "prior_epoch": .id(priorEpoch), "prior_rosters": .array(priorRosters.map { .digest($0) }),
            "prior_rosters_from": .integer(priorRostersFrom), "roster_digest": .digest(rosterDigest),
            "roster_version": .integer(rosterVersion),
        ])
    }

    /// The version of the old history's last roster.
    public var priorRosterVersion: Int64 { priorRostersFrom + Int64(priorRosters.count) - 1 }

    /// The digest of the old history's roster `version`, when the proof names it.
    public func priorRoster(_ version: Int64) -> Digest256? {
        guard version >= priorRostersFrom, version <= priorRosterVersion else { return nil }
        return priorRosters[Int(version - priorRostersFrom)]
    }
}

public typealias SignedReanchor = SignedMessage<ReanchorBody>

/// The bounded signed continuity proof that a `lisa-reanchor:2:` text names by its length and SHA-256: Core's
/// re-anchor statement and its trust at the re-anchor.
public struct ReanchorProof: CanonicalMessage, Hashable {
    public static let messageName = "reanchor_proof"

    public let reanchor: SignedReanchor
    /// The first roster the new key signed and the head of the confirmation, with the continuity statements of the
    /// old history (the most recent eight) that a device behind a rotation needs to reach the lost key.
    public let trust: TrustUpdate

    public init(reanchor: SignedReanchor, trust: TrustUpdate) throws {
        let body = reanchor.body
        let roster = trust.roster.body
        guard let head = trust.recoveryHead else {
            throw ProtocolError(
                .missingField, at: "\(Self.messageName).trust.recovery_head",
                "the proof carries the confirmation's head")
        }
        guard roster.dataset == body.dataset else {
            throw ProtocolError(.datasetMismatch, at: "\(Self.messageName).trust", "the trust is for another dataset")
        }
        guard roster.epoch == body.epoch, roster.headConfirmation == body.confirmation,
            head.body.confirmation == body.confirmation
        else {
            throw ProtocolError(.epochMismatch, at: "\(Self.messageName).trust", "the trust is not the confirmation's")
        }
        guard roster.version == body.rosterVersion, roster.digest == body.rosterDigest,
            roster.signerKeyID == body.signerKeyID, Self.confirmationDigest(head) == body.headDigest
        else {
            throw ProtocolError(
                .bindingMismatch, at: "\(Self.messageName).trust", "the trust is not the roster and head it names")
        }
        self.reanchor = reanchor
        self.trust = trust
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["reanchor", "trust"])
        try self.init(
            reanchor: SignedReanchor(canonical: reader.object("reanchor")),
            trust: TrustUpdate(canonical: reader.object("trust")))
    }

    public var canonical: CanonicalValue {
        .object(["reanchor": reanchor.canonical, "trust": trust.canonical])
    }

    /// The exact digest of a confirmation's signed head, signature included, which a `lisa-reanchor:2:` text carries
    /// as its confirmation digest.
    public static func confirmationDigest(_ head: SignedRecoveryHead) -> Digest256 {
        head.exactDigest(purpose: .reanchorConfirmation)
    }
}

extension ReanchorStatement {
    /// The `lisa-reanchor:2:` text for `device` that names `proof`: the new key that signed it, the confirmation, its
    /// head's exact digest, and the proof's length and SHA-256.
    public init(device: MemberDeviceID, proof: ReanchorProof) throws {
        let body = proof.reanchor.body
        guard let validity = proof.trust.roster.body.core.signingKeys.last, validity.keyID == body.signerKeyID else {
            throw ProtocolError(
                .unknownKey, at: "\(ReanchorProof.messageName).reanchor", "the new key is not Core's current key")
        }
        let bytes = proof.canonicalBytes
        try self.init(
            device: device, dataset: body.dataset, epoch: body.epoch, coreKey: validity.key,
            confirmedSequence: body.confirmation, confirmationDigest: body.headDigest.bytes,
            proofLength: Int64(bytes.count), proofDigest: Digests.sha256(bytes))
    }
}
