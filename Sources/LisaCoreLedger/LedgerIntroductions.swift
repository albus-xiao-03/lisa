// Introduction redemption at Core (R2 plan §4.3, §4.4, §5.1): a candidate's request that carries its presenter's
// signed introduction, the pairing transcript and both confirmations. Core consumes it at once when the presenter
// holds the owner's current delegation, and otherwise records it as waiting for the owner's separate approval. An
// attempt is namespaced by its presenter and pairing session. The identical request recovers its state; the owner
// approves or rejects an exact pending request; revoking the presenter invalidates its open introductions; the
// presenter may withdraw an introduction before or after it arrives; and the candidate's status and cancellation
// queries are proof-bound to the request Core holds.
//
// Core keeps a pending request's exact bytes: public keys, the transcript, signatures, a credential verifier and
// digests, which every recheck at the owner's decision needs, and no bearer secret. Nothing here parses X.509: as for
// first bootstrap, the candidate's TLS connection proved possession of its leaf's key, and Core binds that key and
// the exact certificate digest the request names.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaSyncProtocol
import LisaTrust

/// The roster capability by which owner administration delegates introduction to a member (R2 plan §4.3).
public enum IntroductionDelegation {
    /// A member that holds it, under the dataset's current policy version, may introduce a device that Core admits
    /// without separate owner approval.
    public static let capability = "introduce"
}

/// One introduction attempt as owner administration lists it.
public struct LedgerIntroduction: Hashable, Sendable {
    public let presenter: InstallationID
    public let session: PairingSessionID
    /// The attempt's state at the time of reading: an attempt still open or waiting past its deadline reads
    /// `expired`.
    public let state: EnrollmentState
    /// The candidate's intended name and class; nil for an introduction its presenter withdrew before it arrived.
    public let name: String?
    public let deviceClass: DeviceClass?
    public let createdMilliseconds: Int64
    /// The introduction's own expiry, after which Core never consumes it; for an introduction its presenter withdrew
    /// before it arrived, the time of the withdrawal.
    public let deadlineMilliseconds: Int64
    /// Failed submissions so far.
    public let failures: Int
    /// The digest of the request that passed every check, which a decision names.
    public let requestDigest: Digest256?
    /// While the attempt waits for the owner: the exact request and what the owner reviews.
    public let pending: LedgerPendingIntroduction?
    /// Whether Core consumed the introduction at once under its presenter's delegation, without separate approval.
    public let delegated: Bool
    /// For a consumed introduction, the installation and device it enrolled, and when.
    public let installation: InstallationID?
    public let device: MemberDeviceID?
    public let consumedMilliseconds: Int64?
    /// When the attempt reached its final state.
    public let closedMilliseconds: Int64?
}

/// What the owner reviews before deciding on a pending introduction. A decision names the pending version and the
/// request's digest.
public struct LedgerPendingIntroduction: Hashable, Sendable {
    public let pendingVersion: Int64
    /// The candidate's exact request. Its proof holds the introduction, the transcript and both confirmations.
    public let request: EnrollmentRequestBody
    /// The eight-digit code both pairing screens showed, derived from the transcript.
    public let comparisonCode: String
    /// The end of the validity of the TLS client certificate that the candidate's connection presented.
    public let leafNotAfterMilliseconds: Int64
}

/// The parts of an introduction proof.
struct IntroductionProof {
    let introduction: SignedIntroduction
    let transcript: PairingTranscript
    let display: PairingConfirmation
    let scanner: PairingConfirmation

    init?(_ proof: EnrollmentProof) {
        guard case .introduction(let introduction, let transcript, let display, let scanner) = proof else {
            return nil
        }
        self.introduction = introduction
        self.transcript = transcript
        self.display = display
        self.scanner = scanner
    }
}

/// One introduction attempt's stored row.
struct IntroductionRow {
    enum Stored: String {
        case open, pending, consumed, rejected, cancelled, expired, invalidated
    }

    var presenter: InstallationID
    var session: PairingSessionID
    var state: Stored
    var failures: Int
    var deadlineMilliseconds: Int64
    var delegated: Bool
    var createdMilliseconds: Int64
    var closedMilliseconds: Int64?
    var name: String?
    var deviceClass: DeviceClass?
    var requestDigest: Data?
    var candidateKey: P256PublicKey?
    var request: Data?
    var pending: Data?
    var leafNotAfterMilliseconds: Int64?
    var installation: InstallationID?
    var device: MemberDeviceID?
    var result: Data?
    var consumedMilliseconds: Int64?
}

extension CoreLedger {
    /// Core never rewrites a pending record, so every pending introduction has this version.
    static let introductionPendingVersion: Int64 = 1

    // MARK: Admission

    /// Admits a candidate's exact signed request whose proof is an introduction, sent over a TLS connection whose
    /// client certificate is `leaf`. The request's own signature has been verified.
    ///
    /// The identical request recovers the attempt's state, after the deadline too: the pending answer, the result
    /// until its retention ends, or the refusal that closed the attempt. Any other request must carry an authentic
    /// introduction: ``MemberAuthorization/introduction(_:display:scanner:transcript:trust:nowMilliseconds:)`` holds
    /// against Core's current trust, and the presenter confirmed it no later than Core's clock allows. A request that
    /// fails this creates nothing. Then every binding of the request to the transcript, to Core and to the TLS leaf
    /// must hold; each failure counts against the attempt, which the fifth invalidates. When the introduction names
    /// the current delegation policy and its presenter holds ``IntroductionDelegation/capability``, one transaction
    /// consumes it as for first bootstrap. Otherwise Core records the attempt, with the exact request, as waiting for
    /// the owner, and answers with its signed pending response. Different bytes for an attempt that holds a request
    /// conflict.
    func enrollIntroduction(_ request: SignedEnrollmentRequest, leaf: EnrollmentLeaf, nowMilliseconds now: Int64)
        throws -> EnrollmentAnswer
    {
        guard let proof = IntroductionProof(request.body.proof) else {
            throw ProtocolError(.unsupportedFeature, at: "enrollment_request.proof", "not an introduction")
        }
        let body = request.body
        let introduction = proof.introduction.body
        let digest = request.requestDigest
        try expireEnrollments(nowMilliseconds: now)
        let outcome = try storage.ledgerWrite { session, _ -> Result<EnrollmentAnswer, ProtocolError> in
            try expireEnrollments(session, nowMilliseconds: now)
            let existing = try introductionRow(session, presenter: introduction.presenter, introduction.session)
            if let existing, let stored = existing.requestDigest, Digests.constantTimeEquals(stored, digest.bytes) {
                return try recoveredIntroduction(existing)
            }
            let presenter: RosterMember
            do {
                presenter = try authenticIntroduction(session, proof, nowMilliseconds: now)
            } catch let error as ProtocolError {
                try securityEvent(session, kind: "introduction_refused", recorded: digest, nowMilliseconds: now)
                return .failure(error)
            }
            if let existing {
                if let refusal = introductionRefusal(existing.state) { return .failure(refusal) }
            } else {
                try requireIntroductionQuota(session, presenter: introduction.presenter, nowMilliseconds: now)
            }
            let identity = try identity(session)
            if let failure = try introductionFailure(
                session, request, proof, presenter: presenter, leaf: leaf, identity: identity, nowMilliseconds: now)
            {
                try recordIntroductionFailure(session, existing, introduction, digest: digest, nowMilliseconds: now)
                return .failure(failure)
            }
            guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
            let deadline = min(
                existing?.deadlineMilliseconds ?? introduction.expiresMilliseconds, introduction.expiresMilliseconds)
            if introduction.delegationPolicy == identity.policyVersion,
                presenter.capabilities.contains(IntroductionDelegation.capability)
            {
                let (device, result) = try admitCandidate(
                    session, request, name: body.name, deviceClass: body.deviceClass,
                    leafNotAfterMilliseconds: leaf.notAfterMilliseconds, identity: identity, nowMilliseconds: now)
                try storeIntroduction(
                    session, existing: existing, introduction, request, state: .consumed, deadline: deadline,
                    delegated: true, pending: nil, leafNotAfterMilliseconds: nil,
                    consumed: (device: device, result: result), nowMilliseconds: now)
                return .success(.result(result))
            }
            try requireUnused(session, body, members: currentRoster(session).body.members, identity: identity)
            let pending = try sign(
                EnrollmentPendingBody(
                    requestDigest: digest, attempt: body.attempt, dataset: identity.dataset, epoch: identity.epoch,
                    pendingVersion: Self.introductionPendingVersion, deadlineMilliseconds: deadline,
                    issuedMilliseconds: now, signerKeyID: signerKeyID(session)), session
            ).canonicalBytes
            try storeIntroduction(
                session, existing: existing, introduction, request, state: .pending, deadline: deadline,
                delegated: false, pending: pending, leafNotAfterMilliseconds: leaf.notAfterMilliseconds,
                consumed: nil, nowMilliseconds: now)
            return .success(.pending(pending))
        }
        return try outcome.get()
    }

    /// What the identical request recovers from an attempt that holds it.
    func recoveredIntroduction(_ row: IntroductionRow) throws -> Result<EnrollmentAnswer, ProtocolError> {
        switch row.state {
        case .pending:
            guard let pending = row.pending else { throw CoreLedgerError.corrupt("introduction row") }
            return .success(.pending(pending))
        case .consumed:
            guard let result = row.result else {
                return .failure(
                    ProtocolError(.enrollmentResponsePurged, "Core no longer holds this enrollment's result"))
            }
            return .success(.result(result))
        case .open, .rejected, .cancelled, .expired, .invalidated:
            guard let refusal = introductionRefusal(row.state) else {
                throw CoreLedgerError.corrupt("introduction row")
            }
            return .failure(refusal)
        }
    }

    /// The presenter of an authentic introduction: ``MemberAuthorization/introduction(_:display:scanner:transcript:
    /// trust:nowMilliseconds:)`` holds against Core's current trust, and the presenter confirmed it no later than
    /// Core's clock allows, so that no introduction lives past Core's clock by more than its lifetime and the skew.
    /// The candidate's name must also keep to one line, so that Core never records a name that would break the
    /// owner's listings.
    func authenticIntroduction(_ session: SQLiteSession, _ proof: IntroductionProof, nowMilliseconds now: Int64) throws
        -> RosterMember
    {
        let trust = try currentTrust(session)
        let introduction = try MemberAuthorization.introduction(
            proof.introduction, display: proof.display, scanner: proof.scanner, transcript: proof.transcript,
            trust: trust, nowMilliseconds: now)
        guard introduction.confirmedMilliseconds <= now + TrustPolicy.standard.futureSkewMilliseconds else {
            throw ProtocolError(
                .invalidValue, at: "introduction.confirmed_ms", "the introduction was confirmed after Core's time")
        }
        guard Self.keepsToOneLine(introduction.candidateName) else {
            throw ProtocolError(
                .invalidValue, at: "introduction.candidate_name",
                "a device name has no control characters or line breaks")
        }
        return try trust.activeMember(introduction.presenter)
    }

    /// Whether `name` holds no control character and no line or paragraph separator (Unicode categories Cc, Zl and
    /// Zp): the rule the owner's invitations already follow, so that every listing shows a device's name on one line.
    static func keepsToOneLine(_ name: String) -> Bool {
        let breaking: Set<Unicode.GeneralCategory> = [.control, .lineSeparator, .paragraphSeparator]
        return !name.unicodeScalars.contains { breaking.contains($0.properties.generalCategory) }
    }

    /// The first failed binding of an authentic introduction's request, or nil when every binding holds: the
    /// presenter's transport key in the transcript is one of its bound TLS leaves; the request's attempt, dataset,
    /// issuer, trust mode and pin agree with the transcript and with Core; the request names the transcript's
    /// candidate; and the connection's TLS leaf is the one the request names.
    func introductionFailure(
        _ session: SQLiteSession, _ request: SignedEnrollmentRequest, _ proof: IntroductionProof,
        presenter: RosterMember, leaf: EnrollmentLeaf, identity: LedgerIdentity, nowMilliseconds now: Int64
    ) throws -> ProtocolError? {
        let body = request.body
        let transcript = proof.transcript
        let candidate = transcript.candidate
        let location = "enrollment_request"
        let presenterLeaf = Digests.sha256(transcript.presenterParty.transportKey.spkiDER)
        guard
            presenter.transportLeaves.contains(where: {
                $0.spkiDigest == presenterLeaf && $0.notAfterMilliseconds > now
            })
        else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).proof.transcript",
                "the presenter's transport key in the transcript is not one of its TLS leaves")
        }
        guard body.attempt == transcript.session.bytes else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).attempt", "the request's attempt is not the pairing session")
        }
        guard body.dataset == identity.dataset else {
            return ProtocolError(.datasetMismatch, at: "\(location).dataset", "the request is for another dataset")
        }
        guard body.issuer == KeyID(transcript.core.coreKey),
            try keyHistory(session).contains(where: { $0.keyID == body.issuer })
        else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).issuer", "the request names another Core key than the transcript")
        }
        guard transcript.core.origin == identity.origin else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).proof.transcript", "the transcript names another Core origin")
        }
        guard body.mode == .pin, body.caDigest == nil, transcript.core.mode == .pin, transcript.core.caDigest == nil,
            transcript.core.leafPins.contains(body.leafPin), identity.tlsPins.contains(body.leafPin)
        else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).leaf_pin",
                "the request names another trust mode or TLS pin than the transcript and Core")
        }
        guard body.name.utf8.elementsEqual(candidate.name.utf8), body.deviceClass == candidate.deviceClass,
            body.signingKey == candidate.signingKey, body.transportKey == candidate.transportKey,
            body.exportKey == candidate.exportKey
        else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).name", "the request names another device than the transcript")
        }
        return leafFailure(leaf, body, nowMilliseconds: now)
    }

    /// Counts a failed submission of an authentic introduction against its attempt, which the first one creates,
    /// and invalidates the attempt at the limit.
    func recordIntroductionFailure(
        _ session: SQLiteSession, _ existing: IntroductionRow?, _ introduction: IntroductionBody, digest: Digest256,
        nowMilliseconds now: Int64
    ) throws {
        if existing == nil {
            try session.query(
                """
                INSERT INTO ledger_introductions (presenter, session, state, failures, deadline_ms, delegated,
                    created_ms, name, class)
                VALUES (?, ?, 'open', 0, ?, 0, ?, ?, ?)
                """,
                [
                    .blob(introduction.presenter.bytes), .blob(introduction.session.bytes),
                    .integer(introduction.expiresMilliseconds), .integer(now), .text(introduction.candidateName),
                    .text(introduction.candidateClass.rawValue),
                ])
        }
        try session.query(
            """
            UPDATE ledger_introductions SET failures = failures + 1, deadline_ms = MIN(deadline_ms, ?)
            WHERE presenter = ? AND session = ?
            """,
            [
                .integer(introduction.expiresMilliseconds), .blob(introduction.presenter.bytes),
                .blob(introduction.session.bytes),
            ])
        if (existing?.failures ?? 0) + 1 >= settings.maximumEnrollmentFailures {
            try closeIntroduction(
                session, presenter: introduction.presenter, introduction.session, as: .invalidated,
                nowMilliseconds: now)
        }
        try securityEvent(
            session, kind: "introduction_attempt_failed", principal: introduction.presenter, recorded: digest,
            nowMilliseconds: now)
    }

    /// Refuses a new attempt when its presenter's attempts created within an introduction's lifetime reach
    /// ``CoreLedgerSettings/maximumIntroductionsPerPresenter``.
    func requireIntroductionQuota(_ session: SQLiteSession, presenter: InstallationID, nowMilliseconds now: Int64)
        throws
    {
        let recent =
            try session.query(
                "SELECT COUNT(*) FROM ledger_introductions WHERE presenter = ? AND created_ms > ?",
                [.blob(presenter.bytes), .integer(now - IntroductionBody.maximumLifetimeMilliseconds)]
            ).first?[0].integer ?? 0
        guard recent < Int64(settings.maximumIntroductionsPerPresenter) else {
            throw ProtocolError(
                .throttled, at: "introduction.presenter", "too many recent introductions from this presenter")
        }
    }

    /// Stores an attempt that holds its request: waiting for the owner, or consumed.
    func storeIntroduction(
        _ session: SQLiteSession, existing: IntroductionRow?, _ introduction: IntroductionBody,
        _ request: SignedEnrollmentRequest, state: IntroductionRow.Stored, deadline: Int64, delegated: Bool,
        pending: Data?, leafNotAfterMilliseconds: Int64?, consumed: (device: MemberDeviceID, result: Data)?,
        nowMilliseconds now: Int64
    ) throws {
        let body = request.body
        if existing == nil {
            try session.query(
                """
                INSERT INTO ledger_introductions (presenter, session, state, failures, deadline_ms, delegated,
                    created_ms)
                VALUES (?, ?, 'open', 0, ?, 0, ?)
                """,
                [
                    .blob(introduction.presenter.bytes), .blob(introduction.session.bytes), .integer(deadline),
                    .integer(now),
                ])
        }
        let closed: SQLiteValue = consumed == nil ? .null : .integer(now)
        try session.query(
            """
            UPDATE ledger_introductions SET state = ?, deadline_ms = ?, delegated = ?, closed_ms = ?, name = ?,
                class = ?, request_digest = ?, candidate_key = ?, request = ?, pending = ?, leaf_not_after_ms = ?,
                installation = ?, device = ?, incarnation = ?, result = ?, consumed_ms = ?
            WHERE presenter = ? AND session = ?
            """,
            [
                .text(state.rawValue), .integer(deadline), .integer(delegated ? 1 : 0), closed, .text(body.name),
                .text(body.deviceClass.rawValue), .blob(request.requestDigest.bytes), .blob(body.signingKey.spkiDER),
                consumed == nil ? .blob(request.canonicalBytes) : .null, pending.map { .blob($0) } ?? .null,
                leafNotAfterMilliseconds.map { .integer($0) } ?? .null,
                consumed == nil ? .null : .blob(body.installation.bytes),
                consumed.map { .blob($0.device.bytes) } ?? .null,
                consumed == nil ? .null : .blob(body.incarnation.bytes), consumed.map { .blob($0.result) } ?? .null,
                closed, .blob(introduction.presenter.bytes), .blob(introduction.session.bytes),
            ])
    }

    // MARK: Owner decisions

    /// One introduction attempt with its state at `now`, or nil when Core holds none for `presenter` and `pairing`.
    /// Owner administration only.
    public func introduction(presenter: InstallationID, session pairing: PairingSessionID, nowMilliseconds now: Int64)
        throws -> LedgerIntroduction?
    {
        try storage.ledgerRead { session, _ in
            try introductionRow(session, presenter: presenter, pairing).map {
                try introductionView($0, nowMilliseconds: now)
            }
        }
    }

    /// Every introduction attempt, newest first. Owner administration only.
    public func introductions(nowMilliseconds now: Int64) throws -> [LedgerIntroduction] {
        try storage.ledgerRead { session, _ in
            try session.query(
                "SELECT presenter, session FROM ledger_introductions ORDER BY created_ms DESC, presenter, session"
            ).map { row in
                guard let presenter = row[0].blob, let pairing = row[1].blob,
                    let stored = try introductionRow(
                        session, presenter: InstallationID(bytes: presenter), PairingSessionID(bytes: pairing))
                else { throw CoreLedgerError.corrupt("introduction row") }
                return try introductionView(stored, nowMilliseconds: now)
            }
        }
    }

    /// Approves the exact request of an introduction that waits for the owner, and consumes it. Owner
    /// administration only.
    ///
    /// The decision names the attempt, its pending version and its request's digest; an attempt that is not waiting,
    /// or that holds another version or request, refuses it as a conflict. Every check of the admission runs again
    /// against the state now, in the transaction that consumes: the introduction's authenticity with the presenter's
    /// eligibility, the current epoch and roster, every binding, the TLS leaf and the uniqueness of the candidate's
    /// installation and keys. A check that can no longer pass closes the attempt as invalidated, recorded before the
    /// refusal. A full roster or closed admission refuses the approval and leaves the attempt waiting.
    public func approveIntroduction(
        presenter: InstallationID, session pairing: PairingSessionID, pendingVersion: Int64,
        requestDigest: Digest256, nowMilliseconds now: Int64
    ) throws -> LedgerIntroduction {
        try expireEnrollments(nowMilliseconds: now)
        let outcome = try storage.ledgerWrite { session, _ -> Result<LedgerIntroduction, ProtocolError> in
            try expireEnrollments(session, nowMilliseconds: now)
            let row = try pendingIntroduction(
                session, presenter: presenter, pairing, pendingVersion: pendingVersion, requestDigest: requestDigest)
            let (request, proof, leaf) = try pendingEvidence(row)
            let identity = try identity(session)
            var failure: ProtocolError?
            do {
                let member = try authenticIntroduction(session, proof, nowMilliseconds: now)
                failure = try introductionFailure(
                    session, request, proof, presenter: member, leaf: leaf, identity: identity, nowMilliseconds: now)
                if failure == nil {
                    try requireUnused(
                        session, request.body, members: currentRoster(session).body.members, identity: identity)
                }
            } catch let error as ProtocolError {
                failure = error
            }
            if let failure {
                try closeIntroduction(session, presenter: presenter, pairing, as: .invalidated, nowMilliseconds: now)
                try securityEvent(
                    session, kind: "introduction_approval_refused", principal: presenter, recorded: requestDigest,
                    nowMilliseconds: now)
                return .failure(failure)
            }
            guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
            let (device, result) = try admitCandidate(
                session, request, name: request.body.name, deviceClass: request.body.deviceClass,
                leafNotAfterMilliseconds: leaf.notAfterMilliseconds, identity: identity, nowMilliseconds: now)
            try storeIntroduction(
                session, existing: row, proof.introduction.body, request, state: .consumed,
                deadline: row.deadlineMilliseconds, delegated: false, pending: nil, leafNotAfterMilliseconds: nil,
                consumed: (device: device, result: result), nowMilliseconds: now)
            return .success(try introductionView(session, presenter: presenter, pairing, nowMilliseconds: now))
        }
        return try outcome.get()
    }

    /// Rejects the exact request of an introduction that waits for the owner. The decision names the attempt, its
    /// pending version and its request's digest, as for an approval. Owner administration only.
    public func rejectIntroduction(
        presenter: InstallationID, session pairing: PairingSessionID, pendingVersion: Int64,
        requestDigest: Digest256, nowMilliseconds now: Int64
    ) throws -> LedgerIntroduction {
        try expireEnrollments(nowMilliseconds: now)
        return try storage.ledgerWrite { session, _ in
            try expireEnrollments(session, nowMilliseconds: now)
            _ = try pendingIntroduction(
                session, presenter: presenter, pairing, pendingVersion: pendingVersion, requestDigest: requestDigest)
            try closeIntroduction(session, presenter: presenter, pairing, as: .rejected, nowMilliseconds: now)
            return try introductionView(session, presenter: presenter, pairing, nowMilliseconds: now)
        }
    }

    /// The attempt a decision names, which must wait for the owner with the named version and request.
    func pendingIntroduction(
        _ session: SQLiteSession, presenter: InstallationID, _ pairing: PairingSessionID, pendingVersion: Int64,
        requestDigest: Digest256
    ) throws -> IntroductionRow {
        guard let row = try introductionRow(session, presenter: presenter, pairing) else {
            throw CoreLedgerError.invalidRequest("Core holds no such introduction")
        }
        guard row.state == .pending else {
            throw ProtocolError(
                .conflict, "the introduction no longer waits for the owner: it is \(row.state.rawValue)")
        }
        guard pendingVersion == Self.introductionPendingVersion, let stored = row.requestDigest,
            Digests.constantTimeEquals(stored, requestDigest.bytes)
        else {
            throw ProtocolError(.conflict, "the decision names another pending version or request")
        }
        return row
    }

    /// A pending attempt's stored request, its proof and the TLS leaf its connection presented.
    func pendingEvidence(_ row: IntroductionRow) throws -> (SignedEnrollmentRequest, IntroductionProof, EnrollmentLeaf)
    {
        do {
            guard let bytes = row.request, let notAfter = row.leafNotAfterMilliseconds else {
                throw CoreLedgerError.corrupt("introduction row")
            }
            let request = try SignedEnrollmentRequest(canonicalBytes: bytes, limits: limits.controlJSON)
            try request.verify(with: request.body.signingKey)
            guard let proof = IntroductionProof(request.body.proof) else {
                throw CoreLedgerError.corrupt("introduction row")
            }
            let leaf = EnrollmentLeaf(
                subjectPublicKeyInfo: request.body.transportKey.spkiDER,
                certificateDigest: request.body.certificateDigest, notAfterMilliseconds: notAfter)
            return (request, proof, leaf)
        } catch let error as ProtocolError {
            throw CoreLedgerError.corrupt("introduction row: \(error.description)")
        }
    }

    // MARK: Delegation

    /// Grants or withdraws an active member's delegation to introduce devices, and says whether anything changed.
    /// Each change advances the dataset's policy version and publishes a roster, so that an introduction signed under
    /// an earlier policy waits for the owner. Only owner administration delegates: no member can grant it, to itself
    /// or to another. Withdrawing it from a member that does not hold it changes nothing.
    @discardableResult
    public func setIntroductionDelegation(
        _ installation: InstallationID, delegated: Bool, nowMilliseconds now: Int64
    ) throws -> Bool {
        try storage.ledgerWrite { session, _ in
            var members = try currentRoster(session).body.members
            guard let index = members.firstIndex(where: { $0.installation == installation }) else {
                throw CoreLedgerError.invalidRequest("the installation is not enrolled")
            }
            let member = members[index]
            guard member.capabilities.contains(IntroductionDelegation.capability) != delegated else { return false }
            guard member.status == .active else {
                throw CoreLedgerError.invalidRequest("only an active member may introduce devices")
            }
            var capabilities = Set(member.capabilities)
            if delegated {
                capabilities.insert(IntroductionDelegation.capability)
            } else {
                capabilities.remove(IntroductionDelegation.capability)
            }
            members[index] = try RosterMember(
                installation: member.installation, device: member.device, deviceClass: member.deviceClass,
                name: member.name, status: member.status, revokedAt: member.revokedAt,
                signingKeys: member.signingKeys, transportLeaves: member.transportLeaves,
                exportKey: member.exportKey, capabilities: capabilities.sorted())
            try session.query("UPDATE ledger_identity SET policy_version = policy_version + 1 WHERE singleton = 1")
            try publishRoster(session, members: members, nowMilliseconds: now)
            return true
        }
    }

    // MARK: The presenter's withdrawal

    /// Withdraws an introduction that `presenter`, an active member, signed for `pairing`, and returns the attempt's
    /// state afterwards, as a candidate's status query reads it. An attempt that is open or waiting for the owner is
    /// cancelled; when Core holds none yet, it records the attempt as cancelled, so that the introduction is refused if
    /// it arrives later. A consumed attempt stays committed: the device is enrolled, and only a revocation removes it.
    public func withdrawIntroduction(
        _ pairing: PairingSessionID, by presenter: InstallationID, nowMilliseconds now: Int64
    ) throws -> EnrollmentStatusDocument {
        try expireEnrollments(nowMilliseconds: now)
        return try storage.ledgerWrite { session, _ in
            try expireEnrollments(session, nowMilliseconds: now)
            _ = try requireMember(session, presenter)
            if let row = try introductionRow(session, presenter: presenter, pairing) {
                if row.state == .open || row.state == .pending {
                    try closeIntroduction(session, presenter: presenter, pairing, as: .cancelled, nowMilliseconds: now)
                }
            } else {
                try requireIntroductionQuota(session, presenter: presenter, nowMilliseconds: now)
                try session.query(
                    """
                    INSERT INTO ledger_introductions (presenter, session, state, failures, deadline_ms, delegated,
                        created_ms, closed_ms)
                    VALUES (?, ?, 'cancelled', 0, ?, 0, ?, ?)
                    """, [.blob(presenter.bytes), .blob(pairing.bytes), .integer(now), .integer(now), .integer(now)])
            }
            return try introductionStatus(
                introductionView(session, presenter: presenter, pairing, nowMilliseconds: now), nowMilliseconds: now)
        }
    }

    // MARK: The candidate's status and cancellation

    /// Whether Core holds a request for an introduction whose pairing session is `attempt`, so that the candidate
    /// may query it.
    func holdsIntroductionRequest(_ session: SQLiteSession, attempt: Data) throws -> Bool {
        try !session.query(
            "SELECT 1 FROM ledger_introductions WHERE session = ? AND request_digest IS NOT NULL LIMIT 1",
            [.blob(attempt)]
        ).isEmpty
    }

    /// Answers a candidate's status or cancellation query for an introduction attempt, in the caller's transaction,
    /// once its query challenge is spent. The query must name the digest of the request Core holds and verify with
    /// that request's signing key. A cancellation cancels an attempt that waits for the owner; a consumed one stays
    /// committed.
    func introductionQuery(_ session: SQLiteSession, _ query: SignedEnrollmentQuery, nowMilliseconds now: Int64) throws
        -> Result<EnrollmentStatusDocument, ProtocolError>
    {
        let body = query.body
        let rows = try session.query(
            "SELECT presenter FROM ledger_introductions WHERE session = ? AND request_digest IS NOT NULL",
            [.blob(body.attempt)]
        ).map { row -> IntroductionRow in
            guard let presenter = row[0].blob,
                let stored = try introductionRow(
                    session, presenter: InstallationID(bytes: presenter), PairingSessionID(bytes: body.attempt))
            else { throw CoreLedgerError.corrupt("introduction row") }
            return stored
        }
        guard
            let row = rows.first(where: {
                $0.requestDigest.map { Digests.constantTimeEquals($0, body.requestDigest.bytes) } ?? false
            }), let key = row.candidateKey
        else {
            return .failure(
                ProtocolError(
                    .bindingMismatch, at: "enrollment_query.request_digest",
                    "Core holds another request for this introduction"))
        }
        do {
            try query.verify(with: key)
        } catch let error as ProtocolError {
            return .failure(error)
        }
        if body.query == .cancel, row.state == .pending {
            try closeIntroduction(session, presenter: row.presenter, row.session, as: .cancelled, nowMilliseconds: now)
        }
        return .success(
            try introductionStatus(
                introductionView(session, presenter: row.presenter, row.session, nowMilliseconds: now),
                nowMilliseconds: now))
    }

    /// An attempt's state as an `enrollment_status`: waiting for the owner until the deadline, committed until the
    /// result's purge, and without a deadline in every other state.
    func introductionStatus(_ view: LedgerIntroduction, nowMilliseconds now: Int64) throws -> EnrollmentStatusDocument {
        let deadline: Int64? =
            switch view.state {
            case .waitingForOwnerApproval: view.deadlineMilliseconds
            case .committed: (view.consumedMilliseconds ?? now) + settings.enrollmentResultRetentionMilliseconds
            default: nil
            }
        return try EnrollmentStatusDocument(state: view.state, deadlineMilliseconds: deadline)
    }

    // MARK: Rows

    func introductionRow(_ session: SQLiteSession, presenter: InstallationID, _ pairing: PairingSessionID) throws
        -> IntroductionRow?
    {
        guard
            let row = try session.query(
                """
                SELECT state, failures, deadline_ms, delegated, created_ms, closed_ms, name, class, request_digest,
                    candidate_key, request, pending, leaf_not_after_ms, installation, device, result, consumed_ms
                FROM ledger_introductions WHERE presenter = ? AND session = ?
                """, [.blob(presenter.bytes), .blob(pairing.bytes)]
            ).first
        else { return nil }
        guard let stateName = row[0].text, let state = IntroductionRow.Stored(rawValue: stateName),
            let failures = row[1].integer, let deadline = row[2].integer, let delegated = row[3].integer,
            let created = row[4].integer
        else { throw CoreLedgerError.corrupt("introduction row") }
        let deviceClass = try row[7].text.map { name -> DeviceClass in
            guard let value = DeviceClass(rawValue: name) else { throw CoreLedgerError.corrupt("introduction row") }
            return value
        }
        return IntroductionRow(
            presenter: presenter, session: pairing, state: state, failures: Int(failures),
            deadlineMilliseconds: deadline, delegated: delegated == 1, createdMilliseconds: created,
            closedMilliseconds: row[5].integer, name: row[6].text, deviceClass: deviceClass, requestDigest: row[8].blob,
            candidateKey: try row[9].blob.map { try P256PublicKey(spkiDER: $0) }, request: row[10].blob,
            pending: row[11].blob, leafNotAfterMilliseconds: row[12].integer,
            installation: try row[13].blob.map { try InstallationID(bytes: $0) },
            device: try row[14].blob.map { try MemberDeviceID(bytes: $0) }, result: row[15].blob,
            consumedMilliseconds: row[16].integer)
    }

    func introductionView(
        _ session: SQLiteSession, presenter: InstallationID, _ pairing: PairingSessionID, nowMilliseconds now: Int64
    ) throws -> LedgerIntroduction {
        guard let row = try introductionRow(session, presenter: presenter, pairing) else {
            throw CoreLedgerError.corrupt("introduction row")
        }
        return try introductionView(row, nowMilliseconds: now)
    }

    func introductionView(_ row: IntroductionRow, nowMilliseconds now: Int64) throws -> LedgerIntroduction {
        let state: EnrollmentState =
            switch row.state {
            case .open: now < row.deadlineMilliseconds ? .open : .expired
            case .pending: now < row.deadlineMilliseconds ? .waitingForOwnerApproval : .expired
            case .consumed: row.result == nil ? .purged : .committed
            case .rejected: .rejected
            case .cancelled: .cancelled
            case .expired: .expired
            case .invalidated: .invalidated
            }
        var pending: LedgerPendingIntroduction?
        if state == .waitingForOwnerApproval {
            let (request, proof, leaf) = try pendingEvidence(row)
            pending = LedgerPendingIntroduction(
                pendingVersion: Self.introductionPendingVersion, request: request.body,
                comparisonCode: proof.transcript.comparisonCode, leafNotAfterMilliseconds: leaf.notAfterMilliseconds)
        }
        return LedgerIntroduction(
            presenter: row.presenter, session: row.session, state: state, name: row.name,
            deviceClass: row.deviceClass, createdMilliseconds: row.createdMilliseconds,
            deadlineMilliseconds: row.deadlineMilliseconds, failures: row.failures,
            requestDigest: try row.requestDigest.map { try Digest256(bytes: $0) }, pending: pending,
            delegated: row.delegated, installation: row.installation, device: row.device,
            consumedMilliseconds: row.consumedMilliseconds, closedMilliseconds: row.closedMilliseconds)
    }

    /// The refusal of a request for an attempt in `state`, or nil while the attempt is open.
    func introductionRefusal(_ state: IntroductionRow.Stored) -> ProtocolError? {
        switch state {
        case .open: nil
        case .pending, .consumed: ProtocolError(.conflict, "the introduction was already used by another request")
        case .rejected: ProtocolError(.forbidden, "the owner rejected the introduction")
        case .cancelled: ProtocolError(.forbidden, "the introduction was cancelled")
        case .expired: ProtocolError(.expired, "the introduction has expired")
        case .invalidated: ProtocolError(.forbidden, "the introduction can no longer be consumed")
        }
    }

    /// Closes an attempt that is open or waiting for the owner: its stored request, pending answer and leaf go.
    func closeIntroduction(
        _ session: SQLiteSession, presenter: InstallationID, _ pairing: PairingSessionID,
        as state: IntroductionRow.Stored, nowMilliseconds now: Int64
    ) throws {
        try session.query(
            """
            UPDATE ledger_introductions SET state = ?, closed_ms = ?, request = NULL, pending = NULL,
                leaf_not_after_ms = NULL
            WHERE presenter = ? AND session = ? AND state IN ('open', 'pending')
            """, [.text(state.rawValue), .integer(now), .blob(presenter.bytes), .blob(pairing.bytes)])
    }

    /// Applies time to introduction attempts within `session`: those still open or waiting past their deadline
    /// expire, and results are purged ``CoreLedgerSettings/enrollmentResultRetentionMilliseconds`` after consumption.
    func expireIntroductions(_ session: SQLiteSession, nowMilliseconds now: Int64) throws {
        try session.query(
            """
            UPDATE ledger_introductions SET state = 'expired', closed_ms = ?, request = NULL, pending = NULL,
                leaf_not_after_ms = NULL
            WHERE state IN ('open', 'pending') AND deadline_ms <= ?
            """, [.integer(now), .integer(now)])
        try session.query(
            "UPDATE ledger_introductions SET result = NULL WHERE result IS NOT NULL AND consumed_ms <= ?",
            [.integer(now - settings.enrollmentResultRetentionMilliseconds)])
    }
}
