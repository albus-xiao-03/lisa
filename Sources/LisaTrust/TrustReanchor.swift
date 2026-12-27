// Re-anchoring a device's trust after the loss of Core's signing key (R2 plan §6 "Lost signer"). The owner's
// `lisa-reanchor:2:` text vouches for Core's new key where no continuity statement can, and the proof it names ties the
// new key to the history the device holds. Every check runs against the held trust before anything is installed: the
// text and the proof, the device's prior state, the re-anchor's roster and head, and Core's origin, TLS pins and export
// key, which a re-anchor never changes.

import Foundation
import LisaCrypto
import LisaSyncProtocol

extension TrustEvaluator {
    /// Verifies the re-anchor that `statement`, the owner's text for `device`, and `proofBytes`, the proof it names,
    /// describe, against `current`, the trust the device holds, and returns the trust to install in its place.
    ///
    /// The text must be for `device` and the held dataset, and the proof's bytes must have the length and SHA-256 the
    /// text names. The proof must be signed by the text's key and name its epoch, confirmation and exact head. The
    /// device's prior state must lie inside the history the proof closes: its roster no newer than the old history's
    /// last, every verified roster digest the proof also names equal to it, the lost key one it trusts or reaches
    /// through the old history's continuity statements, and its epoch continued or superseded by the confirmation's
    /// head. The re-anchor's roster must keep the held key history, close the lost key where the proof says and
    /// append the text's key from there, and introduce no other key without continuity; it must keep every member and
    /// revocation as ``evaluate(_:against:policy:)`` requires. The origin, the TLS pins and the export key must be the
    /// held ones: a re-anchor grants no membership and changes no pin, and a new TLS key needs independent trusted TLS
    /// recovery. A device that already trusts the text's key gets ``TrustUpdateDecision/current``.
    public static func reanchor(
        statement: ReanchorStatement, proofBytes: Data, device: MemberDeviceID, against current: VerifiedTrust,
        limits: ProtocolLimits = .standard, policy: TrustPolicy = .standard
    ) throws -> TrustUpdateDecision {
        let held = current.body
        guard statement.dataset == held.dataset else {
            throw ProtocolError(.datasetMismatch, at: "lisa-reanchor.dataset", "the text is for another dataset")
        }
        guard statement.device == device else {
            throw ProtocolError(.bindingMismatch, at: "lisa-reanchor.device", "the text is for another device")
        }
        if held.core.signingKeys.contains(where: { $0.key == statement.coreKey }) { return .current }
        guard statement.matchesProof(proofBytes) else {
            throw ProtocolError(
                .digestMismatch, at: ReanchorProof.messageName, "the proof's length or SHA-256 is not the text's")
        }
        let proof = try ReanchorProof(canonicalBytes: proofBytes, limits: limits.controlJSON)
        let body = proof.reanchor.body
        try proof.reanchor.verify(with: statement.coreKey)
        guard body.dataset == held.dataset else {
            throw ProtocolError(.datasetMismatch, at: "reanchor.dataset", "the proof is for another dataset")
        }
        guard body.epoch == statement.epoch, body.confirmation == statement.confirmedSequence,
            Digests.constantTimeEquals(body.headDigest.bytes, statement.confirmationDigest)
        else {
            throw ProtocolError(.bindingMismatch, at: "reanchor", "the proof is not for the text's confirmation")
        }
        try requirePriorState(current, within: body)

        let update = proof.trust
        let roster = update.roster.body
        guard roster.epoch != held.epoch else {
            throw ProtocolError(.epochMismatch, at: "roster.epoch", "a re-anchor starts a new epoch")
        }
        guard roster.policyVersion >= held.policyVersion else {
            throw ProtocolError(.rollback, at: "roster.policy", "the policy version went backwards")
        }
        let history = roster.core.signingKeys
        try requireExtension(of: held.core.signingKeys, by: history, at: "roster.core.signing_keys")
        guard history.count >= 2, let opened = history.last, opened.key == statement.coreKey, opened.until == nil,
            opened.from == body.effectivePosition, history[history.count - 2].keyID == body.lostKeyID,
            history[history.count - 2].until == body.effectivePosition
        else {
            throw ProtocolError(
                .bindingMismatch, at: "roster.core.signing_keys",
                "the roster does not close the lost key and open the text's key where the proof says")
        }
        var known = [KeyID: P256PublicKey]()
        for validity in held.core.signingKeys {
            known[validity.keyID] = validity.key
        }
        var trusted = try extendKeys(known, with: update.continuity, dataset: held.dataset, in: roster)
        guard trusted[body.lostKeyID] != nil else {
            throw ProtocolError(.unknownKey, at: "reanchor.lost_key_id", "the lost key is not one this device trusts")
        }
        try requireContinuity(for: history.dropLast(), trusted: trusted)
        trusted[opened.keyID] = opened.key
        try verifySignature(update.roster, trusted: trusted, newEpoch: true)
        // A proof always carries the confirmation's head and binds its exact digest to the body's, which is the text's.
        guard
            let head = try verifyHead(
                update.recoveryHead, for: update.roster, trusted: trusted, verifiedDigests: current.verifiedDigests)
        else { throw ProtocolError(.epochMismatch, at: "recovery_head", "a re-anchor needs its confirmation's head") }
        guard head.body.ancestors.contains(held.epoch) || head.body.superseded.contains(held.epoch) else {
            throw ProtocolError(.epochMismatch, at: "recovery_head", "the re-anchor does not continue this lineage")
        }
        try requireLineage(of: update.continuity, epochs: [roster.epoch, held.epoch], head: head)
        guard roster.core.origin == held.core.origin, roster.core.tlsPins == held.core.tlsPins else {
            throw ProtocolError(
                .bindingMismatch, at: "roster.core",
                "a re-anchor changes neither Core's origin nor its TLS pins: a new TLS key needs independent trusted "
                    + "TLS recovery")
        }
        guard roster.core.exportKey == held.core.exportKey else {
            throw ProtocolError(.bindingMismatch, at: "roster.core.export_key", "a re-anchor keeps Core's export key")
        }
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
        var digests = current.verifiedDigests
        digests[roster.version] = roster.digest
        while digests.count > max(policy.retainedRosterDigests, 1), let oldest = digests.keys.min() {
            digests[oldest] = nil
        }
        return .install(
            VerifiedTrust(roster: update.roster, revocations: revocations, recoveryHead: head, verifiedDigests: digests)
        )
    }

    /// The device's prior state must lie inside the history the proof closes: its roster no newer than the old
    /// history's last, and named by the proof, with the digest the device verified, as must every other roster the
    /// device verified that the proof names. A roster the device verified and the re-anchored history lacks is a fork
    /// signed with the old key.
    static func requirePriorState(_ current: VerifiedTrust, within body: ReanchorBody) throws {
        guard current.version <= body.priorRosterVersion else {
            throw ProtocolError(
                .divergentVersion, at: "reanchor.prior_rosters",
                "this device verified roster version \(current.version), which the re-anchored history does not hold")
        }
        guard body.priorRoster(current.version) != nil else {
            throw ProtocolError(
                .staleTrust, at: "reanchor.prior_rosters",
                "this device's trust is older than the rosters the proof names: enroll the device again")
        }
        for (version, digest) in current.verifiedDigests {
            guard let named = body.priorRoster(version) else { continue }
            guard named.matches(digest) else {
                throw ProtocolError(
                    .divergentVersion, at: "reanchor.prior_rosters",
                    "this device verified another roster version \(version) than the re-anchored history holds")
            }
        }
    }
}
