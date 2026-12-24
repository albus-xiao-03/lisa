// Verification of Core-signed statements against verified trust: receipts, dependency waits, change batches,
// notification assignments, the TLS anchor bundle and final non-application proofs (R2 plan §3.3, §3.4, §4.2, §8).

import Foundation
import LisaCrypto
import LisaSyncProtocol

/// Verifies statements Core signs. Each check binds the statement to what the caller already holds, so a valid
/// signature on another operation, scope, device or epoch is refused.
public enum CoreStatementVerification {
    /// A receipt for `operation`: same dataset, a recognized epoch, the exact operation ID and body digest, and
    /// Core's key at the receipt's position.
    public static func receipt(_ receipt: SignedReceipt, for operation: OperationBody, trust: VerifiedTrust) throws
        -> ReceiptBody
    {
        let body = receipt.body
        guard body.dataset == trust.dataset else {
            throw ProtocolError(.datasetMismatch, at: "receipt.dataset", "the receipt is for another dataset")
        }
        guard trust.recognizes(epoch: body.epoch) else {
            throw ProtocolError(.epochMismatch, at: "receipt.epoch", "the receipt's epoch is not in this lineage")
        }
        guard body.operationID == operation.operationID, body.operationDigest.matches(operation.digest) else {
            throw ProtocolError(.bindingMismatch, at: "receipt", "the receipt is for another operation or content")
        }
        try receipt.verify(with: trust.coreKey(body.signerKeyID, at: body.position))
        return body
    }

    /// A non-final wait for missing dependencies, from Core's current key in the current epoch.
    public static func dependencyWait(
        _ wait: SignedDependencyWait, for operation: OperationBody, trust: VerifiedTrust
    ) throws -> DependencyWaitBody {
        let body = wait.body
        guard body.dataset == trust.dataset else {
            throw ProtocolError(.datasetMismatch, at: "dependency_wait.dataset", "another dataset")
        }
        guard body.epoch == trust.epoch else {
            throw ProtocolError(.epochMismatch, at: "dependency_wait.epoch", "not the current epoch")
        }
        guard body.operationID == operation.operationID, body.operationDigest.matches(operation.digest) else {
            throw ProtocolError(.bindingMismatch, at: "dependency_wait", "the wait is for another operation or content")
        }
        try wait.verify(with: trust.currentCoreKey(body.signerKeyID))
        return body
    }

    /// A change batch that continues `cursor` exactly for `scope` in the current epoch, signed by Core's key at the
    /// batch's cut (R2-DEC-11): Core signs every batch and page with its current key and serves a cut only while that
    /// key covers it. The batch's own decoding already checked its record count, order and digest.
    public static func batch(
        _ batch: ChangeBatch, scope: String, after cursor: LogPosition, trust: VerifiedTrust
    ) throws -> ChangeBatchHeader {
        let header = batch.header.body
        guard header.dataset == trust.dataset else {
            throw ProtocolError(.datasetMismatch, at: "batch.dataset", "the batch is for another dataset")
        }
        guard header.epoch == trust.epoch else {
            throw ProtocolError(.epochMismatch, at: "batch.epoch", "the batch is from another epoch")
        }
        guard header.scope == scope else {
            throw ProtocolError(.bindingMismatch, at: "batch.scope", "the batch is for another scope")
        }
        guard header.after == cursor else {
            throw ProtocolError(.bindingMismatch, at: "batch.after", "the batch does not continue the cursor")
        }
        try batch.header.verify(with: trust.coreKey(header.signerKeyID, at: header.cut))
        return header
    }

    /// A notification assignment for `device`, current epoch, unexpired, from Core's current key.
    public static func assignment(
        _ assignment: SignedAssignment, device: MemberDeviceID, trust: VerifiedTrust, nowMilliseconds now: Int64
    ) throws -> AssignmentBody {
        let body = assignment.body
        guard body.dataset == trust.dataset else {
            throw ProtocolError(.datasetMismatch, at: "assignment.dataset", "another dataset")
        }
        guard body.epoch == trust.epoch else {
            throw ProtocolError(.epochMismatch, at: "assignment.epoch", "an assignment from another epoch")
        }
        guard body.device == device else {
            throw ProtocolError(.bindingMismatch, at: "assignment.device", "the assignment is for another device")
        }
        guard now < body.expiresMilliseconds else {
            throw ProtocolError(.expired, at: "assignment.expires_ms", "the assignment has expired")
        }
        try assignment.verify(with: trust.currentCoreKey(body.signerKeyID))
        return body
    }

    /// The `ca`-mode anchor bundle, verified before any roster exists with the Core key carried in owner text. The
    /// bundle must be for the invitation's origin and CA digest, pin the invitation's leaf and be current.
    public static func tlsAnchors(
        _ bundle: SignedTLSAnchorBundle, invitation: PairInvitation, nowMilliseconds now: Int64,
        policy: TrustPolicy = .standard
    ) throws -> TLSAnchorBundleBody {
        let body = bundle.body
        guard invitation.mode == .ca, let caDigest = invitation.caDigest else {
            throw ProtocolError(.bindingMismatch, at: "tls_anchors", "the invitation is in pin mode")
        }
        guard body.origin == invitation.origin, Digests.constantTimeEquals(body.caDigest, caDigest) else {
            throw ProtocolError(.bindingMismatch, at: "tls_anchors", "the bundle is for another origin or CA")
        }
        guard body.leafPins.contains(where: { Digests.constantTimeEquals($0, invitation.leafPin) }) else {
            throw ProtocolError(.bindingMismatch, at: "tls_anchors.leaf_pins", "the bundle omits the invitation's pin")
        }
        guard now < body.expiresMilliseconds else {
            throw ProtocolError(.expired, at: "tls_anchors.expires_ms", "the bundle has expired")
        }
        guard body.issuedMilliseconds <= now + policy.futureSkewMilliseconds else {
            throw ProtocolError(.notYetValid, at: "tls_anchors.issued_ms", "the bundle is from the future")
        }
        try bundle.verify(with: invitation.coreKey)
        return body
    }

    /// A final non-application proof for the held delete `held`, answering the outstanding `lookup` this replica
    /// sent as `requester`. Every binding is checked against local evidence, never against echoed fields alone: the
    /// held delete's identity and digest, the challenge, the current epoch and confirmation, a verified roster
    /// version and the locally verified revocation of the delete's origin at the stated effective position.
    public static func finalNonApplication(
        _ proof: SignedFinalNonApplicationProof, lookup: FinalNonApplicationLookup, requester: InstallationID,
        held: OperationBody, trust: VerifiedTrust
    ) throws -> FinalNonApplicationProofBody {
        guard held.type.verb == .delete else {
            throw ProtocolError(.invalidValue, at: "final_non_application", "only a held delete can be released")
        }
        guard lookup.dataset == held.dataset, lookup.dot == held.dot, lookup.operationID == held.operationID,
            lookup.bodyDigest.matches(held.digest), lookup.originKeyID == held.signerKeyID
        else { throw ProtocolError(.bindingMismatch, at: "final_non_application", "the lookup is not for the hold") }
        let body = proof.body
        guard body.requester == requester, Digests.constantTimeEquals(body.challenge, lookup.challenge) else {
            throw ProtocolError(.replayed, at: "final_non_application", "the proof answers another request")
        }
        guard body.dataset == lookup.dataset, body.dataset == trust.dataset else {
            throw ProtocolError(.datasetMismatch, at: "final_non_application.dataset", "another dataset")
        }
        guard body.epoch == lookup.epoch, body.epoch == trust.epoch,
            body.headConfirmation == lookup.headConfirmation, body.headConfirmation == trust.body.headConfirmation
        else {
            throw ProtocolError(.epochMismatch, at: "final_non_application.epoch", "not the current confirmed lineage")
        }
        guard body.dot == lookup.dot, body.operationID == lookup.operationID,
            body.bodyDigest.matches(lookup.bodyDigest),
            body.originKeyID == lookup.originKeyID, body.revocation == lookup.revocation
        else { throw ProtocolError(.bindingMismatch, at: "final_non_application", "the proof is for another lookup") }
        guard let verified = trust.verifiedDigests[body.revocation.rosterVersion],
            verified.matches(body.revocation.rosterDigest)
        else {
            throw ProtocolError(.bindingMismatch, at: "final_non_application.revocation", "not a verified roster")
        }
        guard trust.revocations.effectivePosition(of: held.dot.origin) == body.effectivePosition else {
            throw ProtocolError(
                .bindingMismatch, at: "final_non_application.effective_position", "not the verified revocation")
        }
        if let origin = trust.body.member(held.dot.origin),
            !origin.signingKeys.contains(where: { $0.keyID == held.signerKeyID })
        {
            throw ProtocolError(.unknownKey, at: "final_non_application.origin_key_id", "not the origin's key")
        }
        try proof.verify(with: trust.coreKey(body.signerKeyID, at: body.coveredPosition))
        return body
    }
}

extension VerifiedTrust {
    /// Core's current (open-ended) signing key, which must be the key `keyID` names.
    public func currentCoreKey(_ keyID: KeyID) throws -> P256PublicKey {
        guard let current = core.signingKeys.last, current.until == nil, current.keyID == keyID else {
            throw ProtocolError(.unknownKey, at: "key_id", "not Core's current signing key")
        }
        return current.key
    }
}
