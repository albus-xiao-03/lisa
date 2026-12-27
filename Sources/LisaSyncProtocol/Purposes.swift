// Purpose labels for every signed or hashed R2 object (R2 plan §3.2). Each label is unique to one object kind and
// version, so a signature or digest made for one purpose never verifies for another.

import LisaCrypto

extension SigningPurpose {
    /// Origin signature over an operation body.
    public static let operation = SigningPurpose(fixed: "lisa-operation-v1")
    /// Replay identity: the digest of the canonical operation body, independent of signature bytes.
    public static let operationBody = SigningPurpose(fixed: "lisa-operation-body-v1")
    /// The digest of an operation's canonical payload.
    public static let payload = SigningPurpose(fixed: "lisa-payload-v1")
    /// A writer incarnation's link to its predecessor, signed with the installation key.
    public static let writerLink = SigningPurpose(fixed: "lisa-writer-link-v1")
    /// Core's final decision receipt.
    public static let receipt = SigningPurpose(fixed: "lisa-receipt-v1")
    /// Core's non-final report that an operation waits for dependencies.
    public static let dependencyWait = SigningPurpose(fixed: "lisa-dependency-wait-v1")
    /// A canonical change batch header.
    public static let batch = SigningPurpose(fixed: "lisa-batch-v1")
    /// The digest of a batch's records.
    public static let batchRecords = SigningPurpose(fixed: "lisa-batch-records-v1")
    /// The §3.4 proof that an unseen delete was finally not applied.
    public static let finalNonApplication = SigningPurpose(fixed: "lisa-final-non-application-v1")
    /// A signed roster.
    public static let roster = SigningPurpose(fixed: "lisa-roster-v1")
    /// The digest that names one roster version.
    public static let rosterDigest = SigningPurpose(fixed: "lisa-roster-digest-v1")
    /// Core signer rotation, signed by the old and the new key.
    public static let signerContinuity = SigningPurpose(fixed: "lisa-signer-continuity-v1")
    /// Nearby greetings, one purpose per role.
    public static let greetingInitiator = SigningPurpose(fixed: "lisa-greeting-initiator-v1")
    public static let greetingResponder = SigningPurpose(fixed: "lisa-greeting-responder-v1")
    /// Enrollment request, result, pending consent, and the proof-bound status or cancellation query.
    public static let enrollmentRequest = SigningPurpose(fixed: "lisa-enrollment-request-v1")
    public static let enrollmentResult = SigningPurpose(fixed: "lisa-enrollment-result-v1")
    public static let enrollmentPending = SigningPurpose(fixed: "lisa-enrollment-pending-v1")
    public static let enrollmentQuery = SigningPurpose(fixed: "lisa-enrollment-query-v1")
    /// The digest of an exact signed enrollment request, bound into the result.
    public static let enrollmentRequestDigest = SigningPurpose(fixed: "lisa-enrollment-request-digest-v1")
    /// Core's token-free challenge for first bootstrap.
    public static let bootstrapChallenge = SigningPurpose(fixed: "lisa-bootstrap-challenge-v1")
    /// A presenter's signed introduction of a candidate.
    public static let introduction = SigningPurpose(fixed: "lisa-introduction-v1")
    /// Pairing commitments, transcript, role-specific confirmations and the comparison code.
    public static let pairingCommitment = SigningPurpose(fixed: "lisa-pairing-commitment-v1")
    public static let pairingTranscript = SigningPurpose(fixed: "lisa-pairing-transcript-v1")
    public static let pairingConfirmation = SigningPurpose(fixed: "lisa-pairing-confirmation-v1")
    public static let pairingComparison = SigningPurpose(fixed: "lisa-pairing-comparison-v1")
    /// The manual pairing value's fingerprint commitment and checksum.
    public static let manualRendezvous = SigningPurpose(fixed: "lisa-manual-rendezvous-v1")
    /// The rotating hash that identifies a pairing listener without publishing the session.
    public static let pairingListener = SigningPurpose(fixed: "lisa-pairing-listener-v1")
    /// HKDF info label for export-key possession proofs in pairing confirmations.
    public static let exportPossession = SigningPurpose(fixed: "lisa-export-possession-v1")
    /// A notification assignment.
    public static let assignment = SigningPurpose(fixed: "lisa-assignment-v1")
    /// A signed recovery head after restore.
    public static let recoveryHead = SigningPurpose(fixed: "lisa-recovery-head-v1")
    /// A device's evidence for a restored Core and its new credential, each signed over a recovery challenge, and the
    /// digests that name the exact signed documents.
    public static let recoveryEvidence = SigningPurpose(fixed: "lisa-recovery-evidence-v1")
    public static let recoveryEvidenceDigest = SigningPurpose(fixed: "lisa-recovery-evidence-digest-v1")
    public static let recoveryCredential = SigningPurpose(fixed: "lisa-recovery-credential-v1")
    public static let recoveryCredentialDigest = SigningPurpose(fixed: "lisa-recovery-credential-digest-v1")
    /// Core's re-anchor statement after the loss of its signing key, signed with its new key, and the exact digest of
    /// the re-anchor's confirmation head that the owner's `lisa-reanchor:2:` text carries.
    public static let reanchor = SigningPurpose(fixed: "lisa-reanchor-v1")
    public static let reanchorConfirmation = SigningPurpose(fixed: "lisa-reanchor-confirmation-v1")
    /// The signed TLS anchor bundle served without a bearer.
    public static let tlsAnchors = SigningPurpose(fixed: "lisa-tls-anchors-v1")
    /// The digest that names the conflict record of one entity field (`conflict.resolve` targets it).
    public static let conflictIdentity = SigningPurpose(fixed: "lisa-conflict-id-v1")
    /// The planning facts of a suggestion the owner reviewed (a planning action's observed suggestion fingerprint).
    public static let planningSuggestion = SigningPurpose(fixed: "lisa-planning-suggestion-v1")
    /// The content of an event proposal the owner reviewed (a proposal action's `digest`).
    public static let proposalReview = SigningPurpose(fixed: "lisa-proposal-review-v1")
    /// The plan a v1 device acted on: Core's stored plan at the revision its request named (a legacy planning child's
    /// `plan.proposal_digest` and `inputs.versions_digest`).
    public static let legacyPlanReview = SigningPurpose(fixed: "lisa-legacy-plan-review-v1")
    /// The digest that names a frozen v1 request at Core: its dataset, its caller's scope and its request ID.
    public static let legacyParent = SigningPurpose(fixed: "lisa-legacy-parent-v1")
    /// The derivation of a dataset's synthetic legacy origin, which no roster ever names.
    public static let legacyOrigin = SigningPurpose(fixed: "lisa-legacy-origin-v1")
    /// The derivation of the writer incarnation of one v1 request's children.
    public static let legacyIncarnation = SigningPurpose(fixed: "lisa-legacy-incarnation-v1")
    /// The derivation of a legacy child's operation identity from its parent, route and ordinal.
    public static let legacyOperation = SigningPurpose(fixed: "lisa-legacy-operation-v1")
    /// The derivation of the identity of an item a legacy child creates.
    public static let legacyEntity = SigningPurpose(fixed: "lisa-legacy-entity-v1")
    /// A legacy child's replay identity: the digest of its deterministic body, which nobody signs.
    public static let legacyChild = SigningPurpose(fixed: "lisa-legacy-child-v1")
    /// Core's signed decision on a legacy child, which binds the child's digest and its resolution.
    public static let legacyDecision = SigningPurpose(fixed: "lisa-legacy-decision-v1")
}
