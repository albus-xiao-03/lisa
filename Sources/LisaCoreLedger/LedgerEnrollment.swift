// First-bootstrap enrollment (R2 plan §4.2, §4.4): the owner's single-use invitations, Core's token-free challenges,
// admission of a candidate's exact signed request with membership publication in the same transaction, identical
// retry of a consumed request, retention and purge of results, and proof-bound status and cancellation. Requests that
// carry an introduction instead of a token go to LedgerIntroductions.swift.
//
// Core keeps the domain-separated hash of an invitation's token only while the invitation is open, never the token.
// Every check of a request's proof runs before Core draws a device identity, and a failed check counts against the
// invitation. Nothing here parses X.509: the candidate's TLS connection proved possession of its leaf's key, and Core
// binds that key and the exact certificate digest the request names (plan P-08 covers certificate policy).

import Foundation
import LisaCrypto
import LisaSQLite
import LisaSyncProtocol

/// The TLS client certificate that a candidate's connection presented with its enrollment request. The handshake
/// proved that the candidate holds the certificate's private key.
public struct EnrollmentLeaf: Hashable, Sendable {
    /// The certificate's SubjectPublicKeyInfo, DER.
    public let subjectPublicKeyInfo: Data
    /// SHA-256 of the certificate's DER.
    public let certificateDigest: Data
    /// The end of the certificate's validity, in milliseconds since 1970.
    public let notAfterMilliseconds: Int64

    public init(subjectPublicKeyInfo: Data, certificateDigest: Data, notAfterMilliseconds: Int64) {
        self.subjectPublicKeyInfo = Data(subjectPublicKeyInfo)
        self.certificateDigest = Data(certificateDigest)
        self.notAfterMilliseconds = notAfterMilliseconds
    }
}

/// One owner invitation as owner administration lists it. It holds neither the token nor its hash.
public struct LedgerInvitation: Hashable, Sendable {
    public let enrollment: EnrollmentID
    public let name: String
    public let deviceClass: DeviceClass
    /// The invitation's state at the time of reading: an open invitation past its expiry reads `expired`.
    public let state: EnrollmentState
    public let createdMilliseconds: Int64
    public let expiresMilliseconds: Int64
    /// Failed attempts so far.
    public let failures: Int
    /// For a consumed invitation, the installation and device it enrolled, and when.
    public let installation: InstallationID?
    public let device: MemberDeviceID?
    public let consumedMilliseconds: Int64?
}

/// The owner's cancellation of an invitation.
public struct LedgerInvitationCancellation: Hashable, Sendable {
    /// The invitation as it stands after the request.
    public let invitation: LedgerInvitation
    /// Whether this request closed the invitation; false when it was no longer open, so that nothing changed.
    public let cancelled: Bool
}

/// One invitation's stored row.
struct EnrollmentRow {
    enum Stored: String {
        case open, consumed, cancelled, invalidated, expired
    }

    var enrollment: EnrollmentID
    var name: String
    var deviceClass: DeviceClass
    var issuer: KeyID
    var mode: TrustMode
    var leafPin: Data
    var createdMilliseconds: Int64
    var expiresMilliseconds: Int64
    var tokenHash: Data?
    var failures: Int
    var state: Stored
    var requestDigest: Data?
    var candidateKey: P256PublicKey?
    var installation: InstallationID?
    var device: MemberDeviceID?
    var result: Data?
    var consumedMilliseconds: Int64?
}

extension CoreLedger {
    // MARK: Owner invitations

    /// Creates a single-use invitation for one device and returns it with its token. Show its owner text once: Core
    /// keeps only the token's hash, so nothing can show it again. Owner administration only.
    ///
    /// The invitation names Core's origin, its current TLS pin, Core's current signing key and the dataset, and
    /// expires after ``CoreLedgerSettings/invitationLifetimeMilliseconds``. It is refused while admission is closed,
    /// and while ``ProtocolLimits/maximumDevices`` invitations are open.
    public func createInvitation(name: String, deviceClass: DeviceClass, nowMilliseconds now: Int64) throws
        -> PairInvitation
    {
        guard !name.isEmpty, name.utf8.count <= 64 else {
            throw CoreLedgerError.invalidRequest("a device name is 1–64 bytes")
        }
        let enrollment = EnrollmentID.random()
        let token = RandomTokens.bytes(32)
        try expireEnrollments(nowMilliseconds: now)
        return try storage.ledgerWrite { session, _ in
            try expireEnrollments(session, nowMilliseconds: now)
            let identity = try identity(session)
            guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
            let rows = try session.query("SELECT COUNT(*) FROM ledger_enrollments WHERE state = 'open'")
            let open = rows.first?[0].integer ?? 0
            guard open < Int64(limits.maximumDevices) else {
                throw CoreLedgerError.limitExceeded(
                    "at most \(limits.maximumDevices) invitations may be open at once; cancel one or let it expire")
            }
            guard let pin = identity.tlsPins.first else { throw CoreLedgerError.corrupt("no TLS pin") }
            guard let signer = try keyHistory(session).last, signer.until == nil else {
                throw CoreLedgerError.corrupt("no current signing key")
            }
            let invitation: PairInvitation
            do {
                invitation = try PairInvitation(
                    origin: identity.origin, mode: .pin, leafPin: pin, caDigest: nil, dataset: identity.dataset,
                    enrollmentID: enrollment, intendedName: name, intendedClass: deviceClass,
                    expiresMilliseconds: now + settings.invitationLifetimeMilliseconds, token: token,
                    coreKey: signer.key)
            } catch let error as ProtocolError {
                throw CoreLedgerError.invalidRequest(error.description)
            }
            try session.query(
                """
                INSERT INTO ledger_enrollments (enrollment_id, name, class, issuer_key_id, mode, leaf_pin, created_ms,
                    expires_ms, token_hash, failures, state)
                VALUES (?, ?, ?, ?, 'pin', ?, ?, ?, ?, 0, 'open')
                """,
                [
                    .blob(enrollment.bytes), .text(name), .text(deviceClass.rawValue), .text(signer.keyID.hex),
                    .blob(pin), .integer(now), .integer(invitation.expiresMilliseconds), .blob(invitation.tokenHash),
                ])
            return invitation
        }
    }

    /// Every invitation, newest first. Owner administration only.
    public func invitations(nowMilliseconds now: Int64) throws -> [LedgerInvitation] {
        try storage.ledgerRead { session, _ in
            try session.query(
                "SELECT enrollment_id FROM ledger_enrollments ORDER BY created_ms DESC, enrollment_id"
            ).map { row in
                guard let bytes = row[0].blob, let stored = try enrollmentRow(session, EnrollmentID(bytes: bytes))
                else { throw CoreLedgerError.corrupt("enrollment row") }
                return invitation(stored, nowMilliseconds: now)
            }
        }
    }

    /// Cancels an open invitation, and returns the invitation as it stands afterwards. An invitation that is no
    /// longer open stays as it is: a consumed one enrolled its device, which only a revocation removes. Owner
    /// administration only.
    public func cancelInvitation(_ enrollment: EnrollmentID, nowMilliseconds now: Int64) throws -> LedgerInvitation {
        guard let cancellation = try invitationCancellation(enrollment, nowMilliseconds: now) else {
            throw CoreLedgerError.invalidRequest("Core holds no such invitation")
        }
        return cancellation.invitation
    }

    /// Cancels an open invitation as ``cancelInvitation(_:nowMilliseconds:)`` does, and says whether this request
    /// closed it: the write transaction decides, so of concurrent cancellations exactly one closes the invitation.
    /// Returns nil when Core holds no such invitation. Owner administration only.
    public func invitationCancellation(_ enrollment: EnrollmentID, nowMilliseconds now: Int64) throws
        -> LedgerInvitationCancellation?
    {
        try expireEnrollments(nowMilliseconds: now)
        return try storage.ledgerWrite { session, _ -> LedgerInvitationCancellation? in
            try expireEnrollments(session, nowMilliseconds: now)
            guard let row = try enrollmentRow(session, enrollment) else { return nil }
            let open = row.state == .open
            if open { try close(session, enrollment, as: .cancelled, nowMilliseconds: now) }
            guard let after = try enrollmentRow(session, enrollment) else {
                throw CoreLedgerError.corrupt("enrollment row")
            }
            return LedgerInvitationCancellation(invitation: invitation(after, nowMilliseconds: now), cancelled: open)
        }
    }

    // MARK: Challenges

    /// Core's token-free challenge for one attempt: a signed `bootstrap_challenge` with a fresh identifier and nonce.
    ///
    /// A `bootstrap` challenge is issued only for an open invitation while admission is open, and lives until the
    /// invitation expires: the candidate sends its one request again byte for byte within that window. A `query`
    /// challenge lives ``CoreLedgerSettings/queryChallengeLifetimeMilliseconds``. Each is used once, and at most four
    /// unused ones per attempt and purpose may be live at a time.
    ///
    /// An introduction's attempt is its pairing session. Core issues only `query` challenges for it, and only once it
    /// holds a request for the introduction.
    public func enrollmentChallenge(
        for attempt: EnrollmentID, purpose: EnrollmentChallengePurpose, nowMilliseconds now: Int64
    ) throws -> Data {
        try expireEnrollments(nowMilliseconds: now)
        return try storage.ledgerWrite { session, _ in
            try expireEnrollments(session, nowMilliseconds: now)
            let identity = try identity(session)
            let expires: Int64
            if let row = try enrollmentRow(session, attempt) {
                switch purpose {
                case .bootstrap:
                    try requireOpen(row)
                    guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
                    expires = row.expiresMilliseconds
                case .query:
                    expires = now + settings.queryChallengeLifetimeMilliseconds
                }
            } else if purpose == .query, try holdsIntroductionRequest(session, attempt: attempt.bytes) {
                expires = now + settings.queryChallengeLifetimeMilliseconds
            } else {
                throw ProtocolError(.forbidden, at: "attempt", "Core issued no such invitation")
            }
            let live =
                try session.query(
                    """
                    SELECT COUNT(*) FROM ledger_enrollment_challenges
                    WHERE enrollment_id = ? AND purpose = ? AND used_digest IS NULL AND expires_ms > ?
                    """, [.blob(attempt.bytes), .text(purpose.rawValue), .integer(now)]
                ).first?[0].integer ?? 0
            guard live < 4 else {
                throw ProtocolError(.throttled, at: "attempt", "too many unused challenges for this attempt")
            }
            let challenge = ChallengeID.random()
            let nonce = RandomTokens.bytes(32)
            let signed = try sign(
                BootstrapChallengeBody(
                    challenge: challenge, enrollmentID: attempt, dataset: identity.dataset, nonce: nonce,
                    expiresMilliseconds: expires, signerKeyID: signerKeyID(session)), session)
            try session.query(
                """
                INSERT INTO ledger_enrollment_challenges (challenge, enrollment_id, purpose, nonce, issued_ms,
                    expires_ms)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                [
                    .blob(challenge.bytes), .blob(attempt.bytes), .text(purpose.rawValue), .blob(nonce), .integer(now),
                    .integer(expires),
                ])
            return signed.canonicalBytes
        }
    }

    // MARK: Admission

    /// Admits a candidate's exact signed first-bootstrap request, sent over a TLS connection whose client certificate
    /// is `leaf`, and answers with Core's signed result.
    ///
    /// The request must carry the invitation's token and an unused bootstrap challenge, repeat every binding of the
    /// invitation, and name as its transport key and certificate the leaf its connection presented. Each failed check
    /// counts against the invitation, which the fifth failure invalidates. When every check passes, one transaction
    /// draws the device identity, publishes the roster with the new member and its credential verifier, signs the
    /// result and stores it with the request's digest before the answer leaves. Sending the identical request again
    /// returns the stored result, after the invitation's expiry or a rotation of Core's key too, until the result's
    /// retention ends; different bytes for a consumed invitation conflict.
    ///
    /// A request whose proof is an introduction is admitted as
    /// ``enrollIntroduction(_:leaf:nowMilliseconds:)`` describes, and may be answered as pending.
    public func enroll(_ requestBytes: Data, leaf: EnrollmentLeaf, nowMilliseconds now: Int64) throws
        -> EnrollmentAnswer
    {
        let request = try SignedEnrollmentRequest(canonicalBytes: requestBytes, limits: limits.controlJSON)
        let body = request.body
        try request.verify(with: body.signingKey)
        guard case .bootstrap(let token, let challenge) = body.proof else {
            return try enrollIntroduction(request, leaf: leaf, nowMilliseconds: now)
        }
        let enrollment = try EnrollmentID(bytes: body.attempt)
        let digest = request.requestDigest
        try expireEnrollments(nowMilliseconds: now)
        let outcome = try storage.ledgerWrite { session, _ -> Result<EnrollmentAnswer, ProtocolError> in
            try expireEnrollments(session, nowMilliseconds: now)
            let identity = try identity(session)
            guard let row = try enrollmentRow(session, enrollment) else {
                throw ProtocolError(.forbidden, at: "enrollment_request.attempt", "Core issued no such invitation")
            }
            if row.state == .consumed {
                guard let stored = row.requestDigest, Digests.constantTimeEquals(stored, digest.bytes) else {
                    throw ProtocolError(.conflict, "the invitation was already used by another request")
                }
                guard let result = row.result else {
                    throw ProtocolError(.enrollmentResponsePurged, "Core no longer holds this enrollment's result")
                }
                return .success(.result(result))
            }
            try requireOpen(row)
            if let failure = try proofFailure(
                session, row, request, token: token, challenge: challenge, leaf: leaf, identity: identity,
                nowMilliseconds: now)
            {
                try recordFailure(session, row, challenge: challenge, digest: digest, nowMilliseconds: now)
                return .failure(failure)
            }
            guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
            let (device, result) = try admitCandidate(
                session, request, name: row.name, deviceClass: row.deviceClass,
                leafNotAfterMilliseconds: leaf.notAfterMilliseconds, identity: identity, nowMilliseconds: now)
            try session.query(
                """
                UPDATE ledger_enrollments SET state = 'consumed', closed_ms = ?, token_hash = NULL, request_digest = ?,
                    candidate_key = ?, installation = ?, device = ?, incarnation = ?, result = ?, consumed_ms = ?
                WHERE enrollment_id = ?
                """,
                [
                    .integer(now), .blob(digest.bytes), .blob(body.signingKey.spkiDER), .blob(body.installation.bytes),
                    .blob(device.bytes), .blob(body.incarnation.bytes), .blob(result), .integer(now),
                    .blob(enrollment.bytes),
                ])
            try session.query(
                "DELETE FROM ledger_enrollment_challenges WHERE enrollment_id = ? AND purpose = 'bootstrap'",
                [.blob(enrollment.bytes)])
            return .success(.result(result))
        }
        return try outcome.get()
    }

    /// Adds the candidate of a request whose proof Core has checked to the roster, in the caller's transaction: draws
    /// its device identity only now, binds its signing key from the current head, its TLS leaf and its export key,
    /// stores its credential verifier, publishes the roster, and signs the result over the request's digest. A full
    /// roster and an identity already in use refuse it, uncounted.
    func admitCandidate(
        _ session: SQLiteSession, _ request: SignedEnrollmentRequest, name: String, deviceClass: DeviceClass,
        leafNotAfterMilliseconds: Int64, identity: LedgerIdentity, nowMilliseconds now: Int64
    ) throws -> (device: MemberDeviceID, result: Data) {
        let body = request.body
        var members = try currentRoster(session).body.members
        guard members.filter({ $0.status == .active }).count < limits.maximumDevices else {
            throw ProtocolError(
                .forbidden, "the dataset has no free device slot; the owner must revoke a device first")
        }
        try requireUnused(session, body, members: members, identity: identity)
        let device = MemberDeviceID.random()
        members.append(
            try RosterMember(
                installation: body.installation, device: device, deviceClass: deviceClass, name: name,
                status: .active, revokedAt: nil,
                signingKeys: [KeyValidity(key: body.signingKey, from: LogPosition(identity.position), until: nil)],
                transportLeaves: [
                    TransportLeafBinding(
                        spkiDigest: Digests.sha256(body.transportKey.spkiDER),
                        notAfterMilliseconds: leafNotAfterMilliseconds)
                ],
                exportKey: body.exportKey, capabilities: []))
        try storeCredentialVerifier(session, body.credentialVerifier, for: body.installation, nowMilliseconds: now)
        let roster = try publishRoster(session, members: members, nowMilliseconds: now)
        let result = try sign(
            EnrollmentResultBody(
                requestDigest: request.requestDigest, attempt: body.attempt, dataset: identity.dataset,
                epoch: identity.epoch, installation: body.installation, device: device,
                signingKeyID: KeyID(body.signingKey), transportKeyID: KeyID(body.transportKey),
                exportKeyID: KeyID(body.exportKey), certificateDigest: body.certificateDigest,
                rosterVersion: roster.body.version, rosterDigest: roster.body.digest, capabilities: [],
                issuedMilliseconds: now, signerKeyID: signerKeyID(session)), session
        ).canonicalBytes
        return (device, result)
    }

    // MARK: Status and cancellation

    /// Answers a candidate's signed status or cancellation query for its attempt.
    ///
    /// The query must carry an unused, live query challenge that Core issued for the attempt; using it spends it. For a
    /// consumed invitation the query must name the consumed request's digest and verify with that request's signing
    /// key, and a cancellation changes nothing: the device is enrolled, and only a revocation removes it. Before
    /// consumption Core holds no candidate key to verify: status reports the invitation's state, and a cancellation
    /// cancels the open invitation, which only ever removes access.
    ///
    /// For an introduction, whose attempt is its pairing session, the query must name the digest of the request Core
    /// holds and verify with that request's signing key; a cancellation cancels an attempt that waits for the owner.
    public func enrollmentQuery(_ queryBytes: Data, nowMilliseconds now: Int64) throws -> EnrollmentStatusDocument {
        let query = try SignedEnrollmentQuery(canonicalBytes: queryBytes, limits: limits.controlJSON)
        let body = query.body
        let enrollment = try EnrollmentID(bytes: body.attempt)
        try expireEnrollments(nowMilliseconds: now)
        let outcome = try storage.ledgerWrite { session, _ -> Result<EnrollmentStatusDocument, ProtocolError> in
            try expireEnrollments(session, nowMilliseconds: now)
            guard let row = try enrollmentRow(session, enrollment) else {
                guard try holdsIntroductionRequest(session, attempt: body.attempt) else {
                    throw ProtocolError(.forbidden, at: "enrollment_query.attempt", "Core issued no such invitation")
                }
                try spendQueryChallenge(session, body, nowMilliseconds: now)
                return try introductionQuery(session, query, nowMilliseconds: now)
            }
            try spendQueryChallenge(session, body, nowMilliseconds: now)
            if row.state == .consumed {
                guard let stored = row.requestDigest, Digests.constantTimeEquals(stored, body.requestDigest.bytes),
                    let key = row.candidateKey
                else {
                    return .failure(
                        ProtocolError(
                            .bindingMismatch, at: "enrollment_query.request_digest",
                            "the invitation was used by another request"))
                }
                do {
                    try query.verify(with: key)
                } catch let error as ProtocolError {
                    return .failure(error)
                }
            } else if body.query == .cancel, row.state == .open {
                try close(session, enrollment, as: .cancelled, nowMilliseconds: now)
            }
            guard let after = try enrollmentRow(session, enrollment) else {
                throw CoreLedgerError.corrupt("enrollment row")
            }
            let state = invitation(after, nowMilliseconds: now).state
            let deadline: Int64? =
                switch state {
                case .open: after.expiresMilliseconds
                case .committed: (after.consumedMilliseconds ?? now) + settings.enrollmentResultRetentionMilliseconds
                default: nil
                }
            return .success(try EnrollmentStatusDocument(state: state, deadlineMilliseconds: deadline))
        }
        return try outcome.get()
    }

    // MARK: Checks

    /// Spends the unused, live query challenge that Core issued for the query's attempt, whatever the answer will be,
    /// so that a refused proof cannot be tried again with it. A challenge that is unknown, issued for another attempt
    /// or purpose, used or expired refuses the query.
    func spendQueryChallenge(_ session: SQLiteSession, _ body: EnrollmentQueryBody, nowMilliseconds now: Int64) throws {
        guard
            let challenge = try session.query(
                """
                SELECT enrollment_id, purpose, used_digest, expires_ms FROM ledger_enrollment_challenges
                WHERE nonce = ?
                """, [.blob(body.challenge)]
            ).first, challenge[0].blob == body.attempt, challenge[1].text == "query"
        else {
            throw ProtocolError(
                .bindingMismatch, at: "enrollment_query.challenge", "the challenge was not issued for this query")
        }
        guard challenge[2].blob == nil else {
            throw ProtocolError(.replayed, at: "enrollment_query.challenge", "the challenge was already used")
        }
        guard let expires = challenge[3].integer, now < expires else {
            throw ProtocolError(.expired, at: "enrollment_query.challenge", "the challenge has expired")
        }
        try session.query(
            "UPDATE ledger_enrollment_challenges SET used_digest = ? WHERE nonce = ?",
            [.blob(body.requestDigest.bytes), .blob(body.challenge)])
    }

    /// Refuses a request for an invitation that is not open.
    func requireOpen(_ row: EnrollmentRow) throws {
        switch row.state {
        case .open: return
        case .consumed: throw ProtocolError(.conflict, "the invitation was already used")
        case .cancelled: throw ProtocolError(.forbidden, "the invitation was cancelled")
        case .invalidated:
            throw ProtocolError(.forbidden, "the invitation was invalidated after too many failed attempts")
        case .expired: throw ProtocolError(.expired, "the invitation has expired")
        }
    }

    /// The first failed proof check of a request for an open invitation, or nil when the proof holds: the token, the
    /// challenge, every binding of the invitation and the TLS leaf.
    func proofFailure(
        _ session: SQLiteSession, _ row: EnrollmentRow, _ request: SignedEnrollmentRequest, token: Data,
        challenge: ChallengeID, leaf: EnrollmentLeaf, identity: LedgerIdentity, nowMilliseconds now: Int64
    ) throws -> ProtocolError? {
        let body = request.body
        let location = "enrollment_request"
        guard let stored = row.tokenHash, EnrollmentTokenHash.matches(token: token, storedHash: stored) else {
            return ProtocolError(.unauthenticated, at: "\(location).proof.token", "the token does not match")
        }
        guard
            let issued = try session.query(
                "SELECT enrollment_id, purpose, used_digest, expires_ms FROM ledger_enrollment_challenges "
                    + "WHERE challenge = ?", [.blob(challenge.bytes)]
            ).first, issued[0].blob == row.enrollment.bytes, issued[1].text == "bootstrap"
        else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).proof.challenge", "the challenge was not issued for this invitation")
        }
        let digest = request.requestDigest
        if let used = issued[2].blob {
            guard Digests.constantTimeEquals(used, digest.bytes) else {
                return ProtocolError(.replayed, at: "\(location).proof.challenge", "the challenge was already used")
            }
        } else if (issued[3].integer ?? 0) <= now {
            return ProtocolError(.expired, at: "\(location).proof.challenge", "the challenge has expired")
        }
        guard body.dataset == identity.dataset else {
            return ProtocolError(.datasetMismatch, at: "\(location).dataset", "the request is for another dataset")
        }
        guard body.issuer == row.issuer, try keyHistory(session).contains(where: { $0.keyID == body.issuer }) else {
            return ProtocolError(.bindingMismatch, at: "\(location).issuer", "the request names another Core key")
        }
        guard body.mode == row.mode, Digests.constantTimeEquals(body.leafPin, row.leafPin), body.caDigest == nil
        else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).leaf_pin", "the request names another trust mode or TLS pin")
        }
        guard body.name.utf8.elementsEqual(row.name.utf8), body.deviceClass == row.deviceClass else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).name", "the request names another device than the invitation")
        }
        return leafFailure(leaf, body, nowMilliseconds: now)
    }

    /// The first failed check of the TLS client certificate a request's connection presented, or nil when it holds:
    /// the certificate holds the request's transport key, is the certificate the request names, has not expired and
    /// expires within ``CoreLedgerSettings/maximumLeafLifetimeMilliseconds``.
    func leafFailure(_ leaf: EnrollmentLeaf, _ body: EnrollmentRequestBody, nowMilliseconds now: Int64)
        -> ProtocolError?
    {
        let location = "enrollment_request"
        guard leaf.subjectPublicKeyInfo == body.transportKey.spkiDER else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).transport_key",
                "the connection's client certificate does not hold the request's transport key")
        }
        guard Digests.constantTimeEquals(leaf.certificateDigest, body.certificateDigest) else {
            return ProtocolError(
                .bindingMismatch, at: "\(location).certificate_sha256",
                "the connection's client certificate is not the certificate the request names")
        }
        guard leaf.notAfterMilliseconds > now else {
            return ProtocolError(.expired, at: "\(location).certificate", "the client certificate has expired")
        }
        guard leaf.notAfterMilliseconds - now <= settings.maximumLeafLifetimeMilliseconds else {
            return ProtocolError(
                .invalidValue, at: "\(location).certificate",
                "the client certificate stays valid for longer than Core binds a device certificate")
        }
        return nil
    }

    /// Counts a failed attempt against an open invitation, binding its challenge to the failed request so that no
    /// other request can use it, and invalidates the invitation at the limit.
    func recordFailure(
        _ session: SQLiteSession, _ row: EnrollmentRow, challenge: ChallengeID, digest: Digest256,
        nowMilliseconds now: Int64
    ) throws {
        try session.query(
            """
            UPDATE ledger_enrollment_challenges SET used_digest = ?
            WHERE challenge = ? AND enrollment_id = ? AND purpose = 'bootstrap' AND used_digest IS NULL
            """, [.blob(digest.bytes), .blob(challenge.bytes), .blob(row.enrollment.bytes)])
        try session.query(
            "UPDATE ledger_enrollments SET failures = failures + 1 WHERE enrollment_id = ?",
            [.blob(row.enrollment.bytes)])
        if row.failures + 1 >= settings.maximumEnrollmentFailures {
            try close(session, row.enrollment, as: .invalidated, nowMilliseconds: now)
        }
        try securityEvent(session, kind: "enrollment_attempt_failed", recorded: digest, nowMilliseconds: now)
    }

    /// Refuses a request whose installation, keys or credential verifier are already in use: by a member, active or
    /// revoked, or by Core itself.
    func requireUnused(
        _ session: SQLiteSession, _ body: EnrollmentRequestBody, members: [RosterMember], identity: LedgerIdentity
    ) throws {
        guard !members.contains(where: { $0.installation == body.installation }),
            try session.query(
                "SELECT 1 FROM ledger_member_credentials WHERE installation = ? OR verifier = ?",
                [.blob(body.installation.bytes), .blob(body.credentialVerifier)]
            ).isEmpty
        else {
            throw ProtocolError(
                .identityConflict, at: "enrollment_request.installation",
                "the installation or its credential is already registered")
        }
        var used = Set(try keyHistory(session).map(\.keyID))
        used.insert(KeyID(identity.exportKey))
        var leaves = Set<Data>()
        for member in members {
            used.formUnion(member.signingKeys.map(\.keyID))
            if let key = member.exportKey { used.insert(KeyID(key)) }
            leaves.formUnion(member.transportLeaves.map(\.spkiDigest))
        }
        let keys = [body.signingKey, body.transportKey, body.exportKey]
        guard !keys.contains(where: { used.contains(KeyID($0)) || leaves.contains(Digests.sha256($0.spkiDER)) })
        else {
            throw ProtocolError(.identityConflict, at: "enrollment_request", "a key of the request is already in use")
        }
    }

    // MARK: Rows

    func enrollmentRow(_ session: SQLiteSession, _ enrollment: EnrollmentID) throws -> EnrollmentRow? {
        guard
            let row = try session.query(
                """
                SELECT name, class, issuer_key_id, mode, leaf_pin, created_ms, expires_ms, token_hash, failures, state,
                    request_digest, candidate_key, installation, device, result, consumed_ms
                FROM ledger_enrollments WHERE enrollment_id = ?
                """, [.blob(enrollment.bytes)]
            ).first
        else { return nil }
        guard let name = row[0].text, let className = row[1].text, let deviceClass = DeviceClass(rawValue: className),
            let issuer = row[2].text, let modeName = row[3].text, let mode = TrustMode(rawValue: modeName),
            let pin = row[4].blob, let created = row[5].integer, let expires = row[6].integer,
            let failures = row[8].integer, let stateName = row[9].text,
            let state = EnrollmentRow.Stored(rawValue: stateName)
        else { throw CoreLedgerError.corrupt("enrollment row") }
        return EnrollmentRow(
            enrollment: enrollment, name: name, deviceClass: deviceClass, issuer: try KeyID(hex: issuer), mode: mode,
            leafPin: pin, createdMilliseconds: created, expiresMilliseconds: expires, tokenHash: row[7].blob,
            failures: Int(failures), state: state, requestDigest: row[10].blob,
            candidateKey: try row[11].blob.map { try P256PublicKey(spkiDER: $0) },
            installation: try row[12].blob.map { try InstallationID(bytes: $0) },
            device: try row[13].blob.map { try MemberDeviceID(bytes: $0) }, result: row[14].blob,
            consumedMilliseconds: row[15].integer)
    }

    func invitation(_ row: EnrollmentRow, nowMilliseconds now: Int64) -> LedgerInvitation {
        let state: EnrollmentState =
            switch row.state {
            case .open: now < row.expiresMilliseconds ? .open : .expired
            case .consumed: row.result == nil ? .purged : .committed
            case .cancelled: .cancelled
            case .invalidated: .invalidated
            case .expired: .expired
            }
        return LedgerInvitation(
            enrollment: row.enrollment, name: row.name, deviceClass: row.deviceClass, state: state,
            createdMilliseconds: row.createdMilliseconds, expiresMilliseconds: row.expiresMilliseconds,
            failures: row.failures, installation: row.installation, device: row.device,
            consumedMilliseconds: row.consumedMilliseconds)
    }

    /// Closes an open invitation: its token hash and challenges go.
    func close(
        _ session: SQLiteSession, _ enrollment: EnrollmentID, as state: EnrollmentRow.Stored, nowMilliseconds now: Int64
    ) throws {
        try session.query(
            "UPDATE ledger_enrollments SET state = ?, closed_ms = ?, token_hash = NULL WHERE enrollment_id = ? "
                + "AND state = 'open'", [.text(state.rawValue), .integer(now), .blob(enrollment.bytes)])
        try session.query(
            "DELETE FROM ledger_enrollment_challenges WHERE enrollment_id = ? AND purpose = 'bootstrap'",
            [.blob(enrollment.bytes)])
    }

    /// Persists what time has decided, in a transaction of its own: open invitations past their expiry close as
    /// expired and lose their token hash and challenges, introductions still open or waiting for the owner past
    /// their deadline expire and lose their stored request, results are purged
    /// ``CoreLedgerSettings/enrollmentResultRetentionMilliseconds`` after consumption, and a query challenge is
    /// forgotten one further lifetime after it expires, so that a late query learns `expired` rather than meeting an
    /// unknown nonce.
    ///
    /// Each enrollment operation runs it before its own transaction, so that a refusal there cannot undo it. A host
    /// should run it periodically too, so that retention holds while no request arrives.
    public func expireEnrollments(nowMilliseconds now: Int64) throws {
        try storage.ledgerWrite { session, _ in try expireEnrollments(session, nowMilliseconds: now) }
    }

    /// Applies ``expireEnrollments(nowMilliseconds:)`` within `session`. Each operation runs it in its own transaction
    /// as well, so that it decides on the state at `now` whatever ran in between.
    func expireEnrollments(_ session: SQLiteSession, nowMilliseconds now: Int64) throws {
        try session.query(
            """
            DELETE FROM ledger_enrollment_challenges WHERE purpose = 'bootstrap' AND enrollment_id IN (
                SELECT enrollment_id FROM ledger_enrollments WHERE state = 'open' AND expires_ms <= ?)
            """, [.integer(now)])
        try session.query(
            """
            UPDATE ledger_enrollments SET state = 'expired', closed_ms = ?, token_hash = NULL
            WHERE state = 'open' AND expires_ms <= ?
            """, [.integer(now), .integer(now)])
        try session.query(
            "UPDATE ledger_enrollments SET result = NULL WHERE result IS NOT NULL AND consumed_ms <= ?",
            [.integer(now - settings.enrollmentResultRetentionMilliseconds)])
        try expireIntroductions(session, nowMilliseconds: now)
        try session.query(
            "DELETE FROM ledger_enrollment_challenges WHERE purpose = 'query' AND expires_ms <= ?",
            [.integer(now - settings.queryChallengeLifetimeMilliseconds)])
    }
}
