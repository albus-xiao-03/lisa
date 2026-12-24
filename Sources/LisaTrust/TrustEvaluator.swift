// Roster installation rules: anchor, signer continuity, monotone versions, revocation union and epoch lineage
// (R2 plan §4.5, §6).

import Foundation
import LisaCrypto
import LisaSyncProtocol

/// The result of offering a trust update to verified trust.
public enum TrustUpdateDecision: Hashable, Sendable {
    /// A newer verified version to install atomically.
    case install(VerifiedTrust)
    /// The update carries the version already held.
    case current
}

/// Verifies Core-signed trust. Every refusal is a typed ``ProtocolError`` and leaves the caller's trust unchanged.
///
/// A roster is signed by the trusted Core key whose validity covers the roster's position. Within the held epoch
/// positions only move forward, so a key retired before the held position can no longer sign. A new epoch may rewind
/// positions, so its rosters must also be signed by the history's open (current) key: a retired key never signs a
/// new epoch. A recovery head is signed by its roster's signer, except that a head already verified and held is kept
/// when it is forwarded again unchanged with a newer roster.
public enum TrustEvaluator {
    /// Establishes first trust from an anchor the owner supplied directly: the Core signing key in owner text, or the
    /// Core descriptor confirmed on a pairing transcript. The roster must be for `dataset` and signed by the anchor
    /// or by a key that `update`'s continuity statements chain from it.
    public static func establish(anchor: P256PublicKey, dataset: DatasetID, update: TrustUpdate) throws -> VerifiedTrust
    {
        let roster = update.roster.body
        guard roster.dataset == dataset else {
            throw ProtocolError(.datasetMismatch, at: "roster.dataset", "the roster is for another dataset")
        }
        let history = roster.core.signingKeys
        guard let anchorIndex = history.firstIndex(where: { $0.key == anchor }) else {
            throw ProtocolError(.unknownKey, at: "roster.core", "the roster does not continue the anchored Core key")
        }
        let trusted = try extendKeys([KeyID(anchor): anchor], with: update.continuity, dataset: dataset, in: roster)
        try requireContinuity(for: history[(anchorIndex + 1)...], trusted: trusted)
        try verifySignature(update.roster, trusted: trusted, newEpoch: false)
        let head = try verifyHead(update.recoveryHead, for: update.roster, trusted: trusted, verifiedDigests: [:])
        if roster.headConfirmation > 0, head == nil {
            throw ProtocolError(.epochMismatch, at: "recovery_head", "the roster's confirmed recovery head is missing")
        }
        try requireLineage(of: update.continuity, epochs: [roster.epoch], head: head)
        let revocations = try RevocationLedger().merging(roster)
        return VerifiedTrust(
            roster: update.roster, revocations: revocations, recoveryHead: head,
            verifiedDigests: [roster.version: roster.digest])
    }

    /// Offers `update` to `current`. A lower version is a rollback; an equal version with other bytes diverges; a
    /// higher version must be signed under the rules above by a key `current` holds or reaches through signer
    /// continuity, keep every earlier key and member, never undo a revocation and either stay in the epoch or carry a
    /// verified recovery head that continues or supersedes it.
    public static func evaluate(
        _ update: TrustUpdate, against current: VerifiedTrust, policy: TrustPolicy = .standard
    ) throws -> TrustUpdateDecision {
        let roster = update.roster.body
        let held = current.body
        guard roster.dataset == held.dataset else {
            throw ProtocolError(.datasetMismatch, at: "roster.dataset", "the roster is for another dataset")
        }
        if roster.version < held.version {
            throw ProtocolError(.rollback, at: "roster.version", "version \(roster.version) is older than held")
        }
        if roster.version == held.version {
            guard Digests.constantTimeEquals(roster.digest.bytes, held.digest.bytes) else {
                throw ProtocolError(.divergentVersion, at: "roster.version", "a different roster with the same version")
            }
            return .current
        }
        guard roster.policyVersion >= held.policyVersion else {
            throw ProtocolError(.rollback, at: "roster.policy", "the policy version went backwards")
        }
        try requireExtension(of: held.core.signingKeys, by: roster.core.signingKeys, at: "roster.core.signing_keys")
        var known = [KeyID: P256PublicKey]()
        for validity in held.core.signingKeys {
            known[validity.keyID] = validity.key
        }
        let trusted = try extendKeys(known, with: update.continuity, dataset: held.dataset, in: roster)
        try requireContinuity(for: roster.core.signingKeys[...], trusted: trusted)
        let sameEpoch = roster.epoch == held.epoch
        try verifySignature(update.roster, trusted: trusted, newEpoch: !sameEpoch)
        for member in held.members {
            guard let successor = roster.member(member.installation) else {
                if member.status == .revoked { continue }
                throw ProtocolError(.bindingMismatch, at: "roster.members", "a member disappeared without revocation")
            }
            guard successor.device == member.device else {
                throw ProtocolError(.identityConflict, at: "roster.members", "an installation changed device identity")
            }
            try requireExtension(of: member.signingKeys, by: successor.signingKeys, at: "roster.members.signing_keys")
        }
        let revocations = try current.revocations.merging(roster)
        let head: SignedRecoveryHead?
        if sameEpoch {
            guard roster.position >= held.position, roster.headConfirmation >= held.headConfirmation else {
                throw ProtocolError(.rollback, at: "roster.position", "the roster moves backwards within the epoch")
            }
            if roster.headConfirmation == held.headConfirmation {
                head = try sameConfirmationHead(
                    update.recoveryHead, for: update.roster, current: current, trusted: trusted)
            } else if let offered = try verifyHead(
                update.recoveryHead, for: update.roster, trusted: trusted, verifiedDigests: current.verifiedDigests)
            {
                head = offered
            } else {
                throw ProtocolError(.epochMismatch, at: "recovery_head", "a new confirmation needs its signed head")
            }
        } else {
            guard
                let offered = try verifyHead(
                    update.recoveryHead, for: update.roster, trusted: trusted,
                    verifiedDigests: current.verifiedDigests)
            else {
                throw ProtocolError(.epochMismatch, at: "recovery_head", "a new epoch needs its signed recovery head")
            }
            guard offered.body.ancestors.contains(held.epoch) || offered.body.superseded.contains(held.epoch) else {
                throw ProtocolError(.epochMismatch, at: "recovery_head", "the new epoch does not continue this lineage")
            }
            head = offered
        }
        try requireLineage(of: update.continuity, epochs: [roster.epoch, held.epoch], head: head)
        var digests = current.verifiedDigests
        digests[roster.version] = roster.digest
        while digests.count > max(policy.retainedRosterDigests, 1), let oldest = digests.keys.min() {
            digests[oldest] = nil
        }
        return .install(
            VerifiedTrust(roster: update.roster, revocations: revocations, recoveryHead: head, verifiedDigests: digests)
        )
    }

    /// Like ``evaluate(_:against:policy:)``, for an update received after greetings: the update must be exactly the
    /// roster version and digest the sender advertised.
    public static func evaluate(
        _ update: TrustUpdate, advertised: TrustSummary, against current: VerifiedTrust,
        policy: TrustPolicy = .standard
    ) throws -> TrustUpdateDecision {
        let roster = update.roster.body
        guard roster.version == advertised.rosterVersion, roster.digest == advertised.rosterDigest,
            roster.epoch == advertised.epoch
        else { throw ProtocolError(.bindingMismatch, at: "trust_update", "the update is not the advertised roster") }
        return try evaluate(update, against: current, policy: policy)
    }

    // MARK: - Rules shared by establishment and updates

    /// Adds each continuity statement's new key, in order, after verifying that a trusted key and the new key both
    /// signed it and that the roster's Core history records the rotation at the stated position.
    static func extendKeys(
        _ start: [KeyID: P256PublicKey], with continuity: [SignerContinuity], dataset: DatasetID, in roster: RosterBody
    ) throws -> [KeyID: P256PublicKey] {
        var trusted = start
        for statement in continuity {
            let body = statement.body
            guard body.dataset == dataset else {
                throw ProtocolError(.datasetMismatch, at: "signer_continuity", "the statement is for another dataset")
            }
            guard let oldKey = trusted[body.oldKeyID] else {
                throw ProtocolError(.unknownKey, at: "signer_continuity", "the statement starts from an untrusted key")
            }
            try statement.verify(oldKey: oldKey)
            let history = roster.core.signingKeys
            guard history.contains(where: { $0.key == body.newKey && $0.from == body.effectivePosition }),
                history.contains(where: { $0.keyID == body.oldKeyID && $0.until == body.effectivePosition })
            else {
                throw ProtocolError(
                    .bindingMismatch, at: "signer_continuity", "the roster does not record this rotation's positions")
            }
            trusted[KeyID(body.newKey)] = body.newKey
        }
        return trusted
    }

    /// Every listed Core key from the trust anchor on must be trusted directly or introduced by verified continuity;
    /// a key that only the roster lists is not trusted.
    static func requireContinuity(for history: ArraySlice<KeyValidity>, trusted: [KeyID: P256PublicKey]) throws {
        for validity in history where trusted[validity.keyID] != validity.key {
            throw ProtocolError(.unknownKey, at: "roster.core.signing_keys", "a Core key was added without continuity")
        }
    }

    /// The roster's signer must be trusted and must be Core's key at the roster's position. A roster of a new epoch
    /// must also be signed by the history's open key, because the new epoch's positions are not ordered after the
    /// held ones; Core therefore starts a new epoch at or after its current key's first position.
    static func verifySignature(_ roster: SignedRoster, trusted: [KeyID: P256PublicKey], newEpoch: Bool) throws {
        let body = roster.body
        guard let key = trusted[body.signerKeyID] else {
            throw ProtocolError(.unknownKey, at: "roster.key_id", "an unverifiable signer change")
        }
        guard let validity = body.core.signingKey(at: body.position), validity.keyID == body.signerKeyID,
            validity.key == key
        else { throw ProtocolError(.unknownKey, at: "roster.key_id", "the signer was not current at the roster") }
        if newEpoch, validity.until != nil {
            throw ProtocolError(.unknownKey, at: "roster.key_id", "a new epoch must be signed by Core's current key")
        }
        try roster.verify(with: key)
    }

    /// Verifies a recovery head bound to `roster` and signed by the roster's own signer, which the caller has
    /// already verified.
    static func verifyHead(
        _ head: SignedRecoveryHead?, for roster: SignedRoster, trusted: [KeyID: P256PublicKey],
        verifiedDigests: [Int64: Digest256]
    ) throws -> SignedRecoveryHead? {
        guard let head else { return nil }
        try requireBinding(head.body, to: roster.body, verifiedDigests: verifiedDigests)
        guard head.body.signerKeyID == roster.body.signerKeyID, let key = trusted[head.body.signerKeyID] else {
            throw ProtocolError(
                .unknownKey, at: "recovery_head.key_id", "the head is not signed by the roster's signer")
        }
        try head.verify(with: key)
        return head
    }

    /// A head must be for the roster's dataset, epoch and confirmation and name this roster or an earlier version;
    /// an earlier version this replica verified must have the digest it verified.
    static func requireBinding(
        _ body: RecoveryHeadBody, to roster: RosterBody, verifiedDigests: [Int64: Digest256]
    ) throws {
        guard body.dataset == roster.dataset else {
            throw ProtocolError(.datasetMismatch, at: "recovery_head.dataset", "the head is for another dataset")
        }
        guard body.epoch == roster.epoch, body.confirmation == roster.headConfirmation else {
            throw ProtocolError(.epochMismatch, at: "recovery_head", "the head is not the roster's confirmed head")
        }
        let named = body.rosterVersion == roster.version ? roster.digest : verifiedDigests[body.rosterVersion]
        guard body.rosterVersion <= roster.version, named.map({ $0 == body.rosterDigest }) ?? true else {
            throw ProtocolError(.bindingMismatch, at: "recovery_head.roster", "the head names another roster")
        }
    }

    /// The head of an update that keeps the held epoch and confirmation. Without an offered head, or with the held
    /// head's exact bytes, the held head stays. Another head must be signed by the new roster's signer, as Core
    /// re-issues it after rotating its key, and must repeat the held head's lineage and replay manifest.
    static func sameConfirmationHead(
        _ offered: SignedRecoveryHead?, for roster: SignedRoster, current: VerifiedTrust,
        trusted: [KeyID: P256PublicKey]
    ) throws -> SignedRecoveryHead? {
        guard let offered else { return current.recoveryHead }
        if let held = current.recoveryHead, offered.canonicalBytes == held.canonicalBytes {
            try requireBinding(held.body, to: roster.body, verifiedDigests: current.verifiedDigests)
            return held
        }
        let verified = try verifyHead(
            offered, for: roster, trusted: trusted, verifiedDigests: current.verifiedDigests)
        if let held = current.recoveryHead?.body, let body = verified?.body {
            guard body.ancestors == held.ancestors, body.superseded == held.superseded,
                body.replayManifestDigest == held.replayManifestDigest, body.rosterVersion >= held.rosterVersion
            else {
                throw ProtocolError(
                    .divergentVersion, at: "recovery_head", "a different recovery head for the same confirmation")
            }
        }
        return verified
    }

    /// Each continuity statement must be from an epoch of the installed lineage: the given epochs or one the
    /// recovery head continues or supersedes.
    static func requireLineage(
        of continuity: [SignerContinuity], epochs: Set<RecoveryEpoch>, head: SignedRecoveryHead?
    ) throws {
        var lineage = epochs
        if let head {
            lineage.formUnion(head.body.ancestors)
            lineage.formUnion(head.body.superseded)
        }
        for statement in continuity where !lineage.contains(statement.body.epoch) {
            throw ProtocolError(.epochMismatch, at: "signer_continuity.epoch", "the rotation is not from this lineage")
        }
    }

    /// A later key history must repeat every earlier key with the same start; an open validity may close once.
    static func requireExtension(of earlier: [KeyValidity], by later: [KeyValidity], at path: String) throws {
        guard later.count >= earlier.count else {
            throw ProtocolError(.rollback, at: path, "a key history lost entries")
        }
        for (old, new) in zip(earlier, later) {
            guard old.key == new.key, old.from == new.from else {
                throw ProtocolError(.rollback, at: path, "a key history was rewritten")
            }
            if let until = old.until, new.until != until {
                throw ProtocolError(.rollback, at: path, "a closed key validity changed")
            }
        }
    }
}
