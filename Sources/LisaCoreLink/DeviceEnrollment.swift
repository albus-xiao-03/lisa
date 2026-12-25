// The device side of enrollment (R2 plan §4.2, §4.3, §4.4, §10 S-04/05), by an owner invitation or by an introduction
// (R2-DEC-25): checks before any byte is sent; for an invitation, a token-free challenge signed by the Core key the
// owner text names; one exact signed request stored before it is sent and only ever sent again byte for byte; for an
// introduction, Core's signed answer that the request waits for the owner's approval; verification of Core's result
// and of first trust anchored on the owner text's or the transcript's Core key; publication of one completion marker;
// and proof-bound status and cancellation. The platform supplies the protected store, the transports and the keys.
// Nothing here logs, and no secret leaves the device except in the request to Core's pinned origin.

import Foundation
import LisaAPIContract
import LisaCrypto
import LisaSyncProtocol
import LisaTime
import LisaTrust

/// Why an attempt is not finished yet. ``DeviceEnrollment/resume(identity:)`` continues it.
public enum EnrollmentWait: Hashable, Sendable {
    /// Core could not be reached, or the connection failed after the request may have been delivered.
    case unreachable(String)
    /// Core asked for a later retry: it is busy, admission is closed, or the attempt is throttled.
    case coreBusy(retryAfterSeconds: Int?)
    /// Core's clock is before the start of the device's certificate. The device's clock may be wrong.
    case certificateNotYetValid
    /// Core refused the request while the invitation stays open, for example because no device slot is free. Once the
    /// owner acts at Core, the same request may succeed.
    case refusedWhileOpen(ProtocolErrorCode)
    /// The outcome is not known yet: an answer or Core's trust could not be verified, or Core's answers disagree.
    /// Nothing was installed.
    case outcomeUnknown(String)
    /// The cancellation has not reached Core yet. Nothing but the cancellation is sent.
    case cancellationPending
    /// Core holds the introduction's request, and it waits for the owner's approval at Core until the deadline. The
    /// identical request, sent again by ``DeviceEnrollment/resume(identity:)``, recovers the owner's decision. Nothing
    /// was installed.
    case ownerApproval(untilMilliseconds: Int64)
}

/// Where an attempt stands after a call.
public enum EnrollmentProgress: Hashable, Sendable {
    /// Paired: the membership is published. Show **Paired** only now, and the first sync separately.
    case paired(EnrolledMembership)
    /// Not finished; continue with ``DeviceEnrollment/resume(identity:)``.
    case waiting(EnrollmentWait)
    /// Ended without membership; the attempt keeps no secret.
    case closed(EnrollmentClosure)
}

/// Why a call changed nothing.
public enum DeviceEnrollmentError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The device is already enrolled.
    case alreadyEnrolled
    /// An attempt is open; resume or cancel it first.
    case attemptInProgress
    /// There is no attempt to continue.
    case noAttempt
    /// The owner text, the invitation, the introduction or the identity was refused before any request was sent.
    case refusedBeforeSending(ProtocolError)
    /// Core's challenge could not be verified, so no request carrying the token was prepared.
    case invalidChallenge(String)
    /// The identity is not the one the attempt was prepared with.
    case identityMismatch
    /// Another call on this enrollment is running.
    case busy
    /// The protected store holds records that do not belong together.
    case inconsistentRecords

    public var description: String {
        switch self {
        case .alreadyEnrolled: "this device is already enrolled"
        case .attemptInProgress: "an enrollment attempt is open; resume or cancel it first"
        case .noAttempt: "there is no enrollment attempt"
        case .refusedBeforeSending(let error): "refused before anything was sent: \(error)"
        case .invalidChallenge(let reason): "Core's challenge could not be verified: \(reason)"
        case .identityMismatch: "the identity is not the one the attempt was prepared with"
        case .busy: "another enrollment call is running"
        case .inconsistentRecords: "the stored enrollment records do not belong together"
        }
    }
}

/// One device's enrollment with Core over its protected store. Calls take turns; a call made while another runs is
/// refused with ``DeviceEnrollmentError/busy``. Every step that must survive a crash is stored before the step that
/// depends on it, so a new instance over the same store continues where the last one stopped.
public actor DeviceEnrollment {
    let vault: any EnrollmentVault
    let transports: any CoreTransportFactory
    let clock: any WallClock
    let limits: ProtocolLimits
    private var running = false

    public init(
        vault: any EnrollmentVault, transports: any CoreTransportFactory, clock: any WallClock,
        limits: ProtocolLimits = .standard
    ) {
        self.vault = vault
        self.transports = transports
        self.clock = clock
        self.limits = limits
    }

    var nowMilliseconds: Int64 { clock.now().millisecondsSince1970 }

    // MARK: Records

    /// The stored attempt, if any.
    public func attempt() throws -> EnrollmentAttempt? {
        try vault.attempt().map { try EnrollmentAttempt(canonicalBytes: $0, limits: enrollmentRecordLimits) }
    }

    /// The published membership, if any.
    public func membership() throws -> EnrolledMembership? {
        try vault.membership().map { try EnrolledMembership(canonicalBytes: $0, limits: enrollmentRecordLimits) }
    }

    // MARK: Enrolling

    /// Enrolls with owner text that the owner supplied directly. The text is checked before anything is sent.
    public func enroll(ownerText text: String, identity: CandidateIdentity) async throws -> EnrollmentProgress {
        let invitation: PairInvitation
        do {
            invitation = try PairInvitation(ownerText: text, limits: limits)
        } catch let error as ProtocolError {
            throw DeviceEnrollmentError.refusedBeforeSending(error)
        }
        return try await enroll(invitation, identity: identity)
    }

    /// Starts the device's one attempt for `invitation`.
    ///
    /// Before any request: the invitation must be unexpired by the device's clock, for this device's class and in
    /// `pin` mode. Then Core's token-free challenge must be signed by the key the owner text names and bound to the
    /// invitation. Any failure so far is thrown, nothing is stored, and no token byte was sent. The request is then
    /// prepared with a new installation, incarnation and credential, signed once and stored, marked as possibly
    /// submitted, and sent.
    public func enroll(_ invitation: PairInvitation, identity: CandidateIdentity) async throws -> EnrollmentProgress {
        try begin()
        defer { running = false }
        guard try membership() == nil else { throw DeviceEnrollmentError.alreadyEnrolled }
        if let existing = try attempt(), existing.phase != .closed {
            throw DeviceEnrollmentError.attemptInProgress
        }
        let now = nowMilliseconds
        guard now < invitation.expiresMilliseconds else {
            throw DeviceEnrollmentError.refusedBeforeSending(
                ProtocolError(.expired, at: "lisa-pair.expires_ms", "the invitation has expired"))
        }
        guard invitation.intendedClass == identity.deviceClass else {
            throw DeviceEnrollmentError.refusedBeforeSending(
                ProtocolError(
                    .bindingMismatch, at: "lisa-pair.class",
                    "the invitation is for a \(invitation.intendedClass.rawValue)"))
        }
        guard invitation.mode == .pin else {
            throw DeviceEnrollmentError.refusedBeforeSending(
                ProtocolError(
                    .unsupportedFeature, at: "lisa-pair.mode",
                    "this device cannot use an owner CA yet; ask for a pinned invitation"))
        }
        let link = try link(
            to: try CoreEndpoint(origin: invitation.origin, pins: [invitation.leafPin]), identity: identity)
        let challenge = try await link.challenge(.bootstrap, attempt: invitation.enrollmentID)
        guard challenge.body.signerKeyID == KeyID(invitation.coreKey),
            (try? challenge.verify(with: invitation.coreKey)) != nil
        else {
            throw DeviceEnrollmentError.invalidChallenge("it is not signed by the Core key the owner text names")
        }
        guard challenge.body.enrollmentID == invitation.enrollmentID, challenge.body.dataset == invitation.dataset
        else {
            throw DeviceEnrollmentError.invalidChallenge("it is for another invitation")
        }
        let credential = RandomTokens.bytes(32)
        let body = try EnrollmentRequestBody(
            attempt: invitation.enrollmentID.bytes, dataset: invitation.dataset, issuer: KeyID(invitation.coreKey),
            mode: .pin, leafPin: invitation.leafPin, caDigest: nil, installation: .random(), incarnation: .random(),
            name: invitation.intendedName, deviceClass: invitation.intendedClass, signingKey: identity.signer.publicKey,
            transportKey: identity.transportKey, certificateDigest: Digests.sha256(identity.certificate),
            exportKey: identity.exportKey, credentialVerifier: Digests.sha256(credential),
            proof: .bootstrap(token: invitation.token, challenge: challenge.body.challenge),
            requestedMilliseconds: nowMilliseconds)
        let request = try await SignedMessage.sign(body, with: identity.signer)
        let attempt = try EnrollmentAttempt(
            phase: .prepared, kind: .bootstrap, enrollmentID: invitation.enrollmentID, dataset: invitation.dataset,
            origin: invitation.origin, leafPin: invitation.leafPin, coreKey: invitation.coreKey,
            invitationExpiresMilliseconds: invitation.expiresMilliseconds, installation: body.installation,
            name: invitation.intendedName, deviceClass: invitation.intendedClass, signingKey: body.signingKey,
            transportKey: body.transportKey, exportKey: body.exportKey, references: identity.references,
            requestDigest: request.requestDigest, request: request.canonicalBytes, credential: credential, result: nil,
            closure: nil, updatedMilliseconds: nowMilliseconds)
        try store(attempt)
        return try await submit(attempt, identity: identity, link: link)
    }

    /// Starts the device's one attempt with an introduction from a pairing both devices approved.
    ///
    /// Before any request: the introduction must be unexpired by the device's clock, the identity must be the
    /// transcript's candidate, the candidate's name must keep to one line, and the transcript must name Core in `pin`
    /// mode. Any failure is thrown and nothing is stored. The request is then prepared with a new installation,
    /// incarnation and credential, the transcript's Core key as its issuer and its first pin, signed once and stored,
    /// marked as possibly submitted, and sent. No challenge comes first: the introduction is the proof. Core answers
    /// with its result when the presenter holds the delegation, or else that the request waits for the owner's
    /// approval, and the identical request recovers the owner's decision.
    public func enroll(_ introduction: ConfirmedIntroduction, identity: CandidateIdentity) async throws
        -> EnrollmentProgress
    {
        try begin()
        defer { running = false }
        guard try membership() == nil else { throw DeviceEnrollmentError.alreadyEnrolled }
        if let existing = try attempt(), existing.phase != .closed {
            throw DeviceEnrollmentError.attemptInProgress
        }
        let transcript = introduction.transcript
        let expires = introduction.introduction.body.expiresMilliseconds
        let candidate = transcript.candidate
        guard nowMilliseconds < expires else {
            throw DeviceEnrollmentError.refusedBeforeSending(
                ProtocolError(.expired, at: "introduction.expires_ms", "the introduction has expired"))
        }
        guard identity.signer.publicKey == candidate.signingKey, identity.transportKey == candidate.transportKey,
            identity.exportKey == candidate.exportKey, identity.deviceClass == candidate.deviceClass
        else {
            throw DeviceEnrollmentError.refusedBeforeSending(
                ProtocolError(
                    .bindingMismatch, at: "pairing_transcript.candidate",
                    "the identity is not the candidate the transcript names"))
        }
        if let problem = CoreInvitationRequestDTO.nameProblem(candidate.name) {
            throw DeviceEnrollmentError.refusedBeforeSending(
                ProtocolError(.invalidValue, at: "pairing_transcript.candidate.name", problem))
        }
        let core = transcript.core
        guard core.mode == .pin, let pin = core.leafPins.first else {
            throw DeviceEnrollmentError.refusedBeforeSending(
                ProtocolError(
                    .unsupportedFeature, at: "pairing_transcript.core.mode",
                    "this device cannot use an owner CA yet; pair with a presenter whose Core is pinned"))
        }
        let link = try link(to: try CoreEndpoint(origin: core.origin, pins: [pin]), identity: identity)
        let credential = RandomTokens.bytes(32)
        let body = try EnrollmentRequestBody(
            attempt: transcript.session.bytes, dataset: transcript.dataset, issuer: KeyID(core.coreKey), mode: .pin,
            leafPin: pin, caDigest: nil, installation: .random(), incarnation: .random(), name: candidate.name,
            deviceClass: candidate.deviceClass, signingKey: identity.signer.publicKey,
            transportKey: identity.transportKey, certificateDigest: Digests.sha256(identity.certificate),
            exportKey: identity.exportKey, credentialVerifier: Digests.sha256(credential),
            proof: .introduction(
                introduction.introduction, transcript: transcript,
                displayConfirmation: introduction.displayConfirmation,
                scannerConfirmation: introduction.scannerConfirmation),
            requestedMilliseconds: nowMilliseconds)
        let request = try await SignedMessage.sign(body, with: identity.signer)
        let attempt = try EnrollmentAttempt(
            phase: .prepared, kind: .introduction, enrollmentID: try EnrollmentID(bytes: transcript.session.bytes),
            dataset: transcript.dataset, origin: core.origin, leafPin: pin, coreKey: core.coreKey,
            invitationExpiresMilliseconds: expires, installation: body.installation, name: candidate.name,
            deviceClass: candidate.deviceClass, signingKey: body.signingKey, transportKey: body.transportKey,
            exportKey: body.exportKey, references: identity.references, requestDigest: request.requestDigest,
            request: request.canonicalBytes, credential: credential, result: nil, closure: nil,
            updatedMilliseconds: nowMilliseconds)
        try store(attempt)
        return try await submit(attempt, identity: identity, link: link)
    }

    /// Continues the stored attempt after an interruption, a restart or a wait.
    ///
    /// A published membership finishes its cleanup. An attempt never sent is sent until the invitation or the
    /// introduction expires; one possibly sent is sent again byte for byte until the recovery deadline, a day after
    /// that expiry, and is then closed as unresolved without its secrets. While an introduction waits for the owner,
    /// each identical request recovers Core's state, and the owner's decision once it is made. A staged result
    /// completes pairing. A pending cancellation is only sent again.
    public func resume(identity: CandidateIdentity) async throws -> EnrollmentProgress {
        try begin()
        defer { running = false }
        if let membership = try membership() {
            if let attempt = try attempt() {
                guard attempt.requestDigest == membership.requestDigest else {
                    throw DeviceEnrollmentError.inconsistentRecords
                }
                try vault.removeAttempt()
            }
            return .paired(membership)
        }
        guard let attempt = try attempt() else { throw DeviceEnrollmentError.noAttempt }
        if let closure = attempt.closure { return .closed(closure) }
        try requireIdentity(identity, of: attempt)
        let now = nowMilliseconds
        let link = try link(to: attempt.endpoint, identity: identity)
        switch attempt.phase {
        case .prepared:
            // Never sent, so Core cannot hold it, and after the invitation's expiry Core cannot admit it.
            if now >= attempt.invitationExpiresMilliseconds { return try close(attempt, .expired) }
            return try await submit(attempt, identity: identity, link: link)
        case .submitted:
            if now >= attempt.recoveryDeadlineMilliseconds { return try close(attempt, .unresolved) }
            return try await submit(attempt, identity: identity, link: link)
        case .committed:
            guard let bytes = attempt.result else { throw DeviceEnrollmentError.inconsistentRecords }
            return try await complete(attempt, resultBytes: bytes, link: link)
        case .cancelling:
            if now >= attempt.recoveryDeadlineMilliseconds { return try close(attempt, .unresolved) }
            return try await sendCancellation(attempt, identity: identity, link: link)
        case .closed:
            throw DeviceEnrollmentError.inconsistentRecords
        }
    }

    /// Cancels the stored attempt. One never sent is discarded on the device. One possibly sent stops being sent: the
    /// cancellation is stored, then sent with a signed proof, and repeated by ``resume(identity:)`` until Core
    /// answers. When Core had already admitted the request, or its result is staged here, the attempt closes without
    /// using the membership, and the owner revokes the installation. Core cancels an introduction that waits for the
    /// owner; while it holds no request for an introduction, one sent earlier may still arrive, so the cancellation
    /// stays pending until the introduction can no longer be admitted.
    public func cancel(identity: CandidateIdentity) async throws -> EnrollmentProgress {
        try begin()
        defer { running = false }
        guard try membership() == nil else { throw DeviceEnrollmentError.alreadyEnrolled }
        guard var attempt = try attempt() else { throw DeviceEnrollmentError.noAttempt }
        if let closure = attempt.closure { return .closed(closure) }
        try requireIdentity(identity, of: attempt)
        switch attempt.phase {
        case .prepared:
            return try close(attempt, .cancelled)
        case .committed:
            return try close(attempt, .committedBeforeCancellation)
        case .submitted, .cancelling:
            if attempt.phase == .submitted {
                attempt = try attempt.moved(to: .cancelling, nowMilliseconds: nowMilliseconds)
                try store(attempt)
            }
            return try await sendCancellation(
                attempt, identity: identity, link: link(to: attempt.endpoint, identity: identity))
        case .closed:
            throw DeviceEnrollmentError.inconsistentRecords
        }
    }

    /// Core's state of the stored attempt, asked with a signed query over a fresh challenge. Nothing changes on the
    /// device. Core answers for an introduction only once it holds the request.
    public func status(identity: CandidateIdentity) async throws -> EnrollmentStatusDocument {
        try begin()
        defer { running = false }
        guard let attempt = try attempt() else { throw DeviceEnrollmentError.noAttempt }
        try requireIdentity(identity, of: attempt)
        return try await query(
            .status, attempt, identity: identity, link: link(to: attempt.endpoint, identity: identity))
    }

    // MARK: Steps

    func begin() throws {
        guard !running else { throw DeviceEnrollmentError.busy }
        running = true
    }

    func link(to endpoint: CoreEndpoint, identity: CandidateIdentity) throws -> HTTPEnrollmentLink {
        HTTPEnrollmentLink(
            transport: try transports.transport(to: endpoint, presenting: identity.references), limits: limits)
    }

    func store(_ attempt: EnrollmentAttempt) throws {
        try vault.storeAttempt(attempt.canonicalBytes)
    }

    /// Closes the attempt without its secrets.
    func close(_ attempt: EnrollmentAttempt, _ closure: EnrollmentClosure) throws -> EnrollmentProgress {
        try store(try attempt.closed(closure, nowMilliseconds: nowMilliseconds))
        return .closed(closure)
    }

    /// The identity must hold the keys and certificate the attempt was prepared with.
    func requireIdentity(_ identity: CandidateIdentity, of attempt: EnrollmentAttempt) throws {
        guard identity.signer.publicKey == attempt.signingKey, identity.transportKey == attempt.transportKey,
            identity.exportKey == attempt.exportKey, identity.references == attempt.references
        else { throw DeviceEnrollmentError.identityMismatch }
        if let bytes = attempt.request {
            let request = try SignedEnrollmentRequest(canonicalBytes: bytes, limits: limits.controlJSON)
            guard Digests.sha256(identity.certificate) == request.body.certificateDigest else {
                throw DeviceEnrollmentError.identityMismatch
            }
        }
    }

    /// Sends the stored request: an attempt never sent is first marked possibly submitted, then its exact bytes go
    /// out.
    func submit(_ attempt: EnrollmentAttempt, identity: CandidateIdentity, link: HTTPEnrollmentLink) async throws
        -> EnrollmentProgress
    {
        var attempt = attempt
        if attempt.phase == .prepared {
            attempt = try attempt.moved(to: .submitted, nowMilliseconds: nowMilliseconds)
            try store(attempt)
        }
        guard let request = attempt.request else { throw DeviceEnrollmentError.inconsistentRecords }
        let answer: EnrollmentAnswer
        do {
            answer = try await link.enroll(request)
        } catch let error as APITransportError {
            return .waiting(.unreachable(error.description))
        } catch CoreLinkError.refused(let document, let delay) {
            return try await refused(document, retryAfterSeconds: delay, attempt, identity: identity, link: link)
        } catch let error as CoreLinkError {
            return .waiting(.outcomeUnknown(error.description))
        }
        switch answer {
        case .result(let bytes): return try await accept(bytes, attempt, link: link)
        case .pending(let bytes): return try awaitingOwner(bytes, attempt)
        }
    }

    /// What a refusal of the stored request means for the attempt.
    func refused(
        _ document: TransportErrorDocument, retryAfterSeconds delay: Int?, _ attempt: EnrollmentAttempt,
        identity: CandidateIdentity, link: HTTPEnrollmentLink
    ) async throws -> EnrollmentProgress {
        switch document.code {
        case .notYetValid:
            return .waiting(.certificateNotYetValid)
        case .conflict:
            return try close(attempt, .usedByAnotherRequest)
        case .enrollmentResponsePurged:
            return try close(attempt, .purged)
        case .forbidden, .expired:
            // Core takes no request for the invitation or the introduction any more, or refused this one while it
            // lasts: the attempt's state tells which.
            let state: EnrollmentStatusDocument
            do {
                state = try await query(.status, attempt, identity: identity, link: link)
            } catch let error as APITransportError {
                return .waiting(.unreachable(error.description))
            } catch CoreLinkError.refused(let refusal, let delay) where refusal.retry == .later {
                return .waiting(.coreBusy(retryAfterSeconds: delay))
            } catch CoreLinkError.refused(let refusal, _) where refusal.code == .bindingMismatch {
                return try close(attempt, .usedByAnotherRequest)
            } catch CoreLinkError.refused(let refusal, _)
                where refusal.code == .forbidden && attempt.kind == .introduction
            {
                return try unheld(document.code, attempt)
            } catch let error as CoreLinkError {
                return .waiting(.outcomeUnknown(error.description))
            }
            switch state.state {
            case .cancelled: return try close(attempt, .cancelled)
            case .expired: return try close(attempt, .expired)
            case .invalidated: return try close(attempt, .invalidated)
            case .purged: return try close(attempt, .purged)
            case .open:
                // An expired certificate or challenge in the request can never succeed; a refusal while the
                // invitation stays open, such as a full roster, waits for the owner.
                if document.code == .expired { return try close(attempt, .refused(.expired)) }
                return .waiting(.refusedWhileOpen(document.code))
            case .committed:
                return .waiting(.outcomeUnknown("Core reports the request admitted; the same request recovers it"))
            case .rejected where attempt.kind == .introduction:
                return try close(attempt, .rejected)
            case .waitingForOwnerApproval where attempt.kind == .introduction:
                return .waiting(
                    .outcomeUnknown("Core reports the request waiting for the owner; the same request asks again"))
            case .waitingForOwnerApproval, .rejected:
                return .waiting(.outcomeUnknown("Core reports a state that only an introduction has"))
            }
        default:
            if document.retry == .later { return .waiting(.coreBusy(retryAfterSeconds: delay)) }
            return try close(attempt, .refused(document.code))
        }
    }

    /// Core refused an introduction's request and holds no request for it, so it answers no status for it. An
    /// introduction Core found expired, or a certificate it found expired, can never be admitted with these bytes. A
    /// forbidden one may yet be: Core refuses an introduction it cannot admit now, as when the delegated admission
    /// finds the roster full, but also one withdrawn or invalidated before this request arrived, which it cannot tell
    /// this device. So that attempt waits until the introduction can no longer be admitted, and then ends as expired.
    func unheld(_ code: ProtocolErrorCode, _ attempt: EnrollmentAttempt) throws -> EnrollmentProgress {
        if code == .expired {
            return try close(
                attempt, nowMilliseconds >= attempt.invitationExpiresMilliseconds ? .expired : .refused(.expired))
        }
        if pastAdmission(attempt) { return try close(attempt, .expired) }
        return .waiting(.refusedWhileOpen(code))
    }

    /// Whether the attempt's invitation or introduction expired, by the device's clock, more than the allowed clock
    /// skew ago, so that Core admits no request for it that it does not hold yet.
    func pastAdmission(_ attempt: EnrollmentAttempt) -> Bool {
        let (ended, overflow) = attempt.invitationExpiresMilliseconds.addingReportingOverflow(
            TrustPolicy.standard.futureSkewMilliseconds)
        return !overflow && nowMilliseconds >= ended
    }

    /// Checks Core's answer that the introduction waits for the owner's approval: it must answer exactly the stored
    /// request, for the attempt's dataset and the introduction's epoch, with a deadline no later than the
    /// introduction's expiry, and verify when the saved issuer signed it; after a rotation of Core's key the pinned
    /// TLS connection authenticates it. The answer grants nothing, and nothing is stored: the identical request asks
    /// again. Core never answers a first-bootstrap request so.
    func awaitingOwner(_ answer: Data, _ attempt: EnrollmentAttempt) throws -> EnrollmentProgress {
        guard attempt.kind == .introduction else {
            return .waiting(
                .outcomeUnknown(
                    CoreLinkError.invalidAnswer("a first-bootstrap request does not wait for the owner").description))
        }
        guard let bytes = attempt.request,
            case .introduction(let introduction, _, _, _) = try SignedEnrollmentRequest(
                canonicalBytes: bytes, limits: limits.controlJSON
            ).body.proof
        else { throw DeviceEnrollmentError.inconsistentRecords }
        guard let pending = try? SignedEnrollmentPending(canonicalBytes: answer, limits: limits.controlJSON) else {
            return .waiting(.outcomeUnknown("the answer is not a valid \(EnrollmentPendingBody.messageName)"))
        }
        let body = pending.body
        guard body.requestDigest.matches(attempt.requestDigest), body.attempt == attempt.enrollmentID.bytes,
            body.dataset == attempt.dataset, body.epoch == introduction.body.epoch,
            body.deadlineMilliseconds <= attempt.invitationExpiresMilliseconds
        else { return .waiting(.outcomeUnknown("the pending answer answers another request")) }
        if body.signerKeyID == KeyID(attempt.coreKey), (try? pending.verify(with: attempt.coreKey)) == nil {
            return .waiting(.outcomeUnknown("the pending answer's signature does not verify"))
        }
        return .waiting(.ownerApproval(untilMilliseconds: body.deadlineMilliseconds))
    }

    /// Checks Core's result against the stored request. A result signed by the saved issuer is verified and staged
    /// at once; one signed by a later Core key is verified with the key the verified roster continues to.
    func accept(_ answer: Data, _ attempt: EnrollmentAttempt, link: HTTPEnrollmentLink) async throws
        -> EnrollmentProgress
    {
        guard let bytes = attempt.request else { throw DeviceEnrollmentError.inconsistentRecords }
        let request = try SignedEnrollmentRequest(canonicalBytes: bytes, limits: limits.controlJSON)
        guard answer.count <= EnrollmentAttempt.maximumMessageBytes,
            let result = try? SignedEnrollmentResult(canonicalBytes: answer, limits: limits.controlJSON)
        else {
            return .waiting(.outcomeUnknown("the answer is not a valid \(EnrollmentResultBody.messageName)"))
        }
        guard result.body.binds(request), result.body.dataset == attempt.dataset else {
            return .waiting(.outcomeUnknown("the result answers another request"))
        }
        var attempt = attempt
        if result.body.signerKeyID == KeyID(attempt.coreKey) {
            guard (try? result.verify(with: attempt.coreKey)) != nil else {
                return .waiting(.outcomeUnknown("the result's signature does not verify"))
            }
            attempt = try attempt.moved(to: .committed, result: answer, nowMilliseconds: nowMilliseconds)
            try store(attempt)
        }
        return try await complete(attempt, resultBytes: answer, link: link)
    }

    /// Fetches trust as the new member, verifies it from the owner text's key and the result against it, publishes
    /// the membership and then removes the attempt.
    func complete(_ attempt: EnrollmentAttempt, resultBytes: Data, link: HTTPEnrollmentLink) async throws
        -> EnrollmentProgress
    {
        guard let credential = attempt.credential, let requestBytes = attempt.request else {
            throw DeviceEnrollmentError.inconsistentRecords
        }
        let request = try SignedEnrollmentRequest(canonicalBytes: requestBytes, limits: limits.controlJSON)
        let result = try SignedEnrollmentResult(canonicalBytes: resultBytes, limits: limits.controlJSON)
        let member = try HTTPCoreLink(transport: link.transport, credential: credential, limits: limits)
        let trustBytes: Data
        do {
            trustBytes = try await member.trust(since: KeyID(attempt.coreKey))
        } catch let error as APITransportError {
            return .waiting(.unreachable(error.description))
        } catch CoreLinkError.refused(let document, let delay) {
            if document.code == .revoked { return try close(attempt, .revoked) }
            if document.retry == .later { return .waiting(.coreBusy(retryAfterSeconds: delay)) }
            return try unconfirmed(attempt, "Core refused trust: \(document.code.rawValue)")
        } catch let error as CoreLinkError {
            return try unconfirmed(attempt, error.description)
        }
        do {
            let trust = try TrustEvaluator.establish(
                anchor: attempt.coreKey, dataset: attempt.dataset,
                update: TrustUpdate(canonicalBytes: trustBytes, limits: limits.controlJSON))
            try Self.verify(result, against: trust, request: request.body, attempt: attempt)
        } catch let error as ProtocolError {
            return try unconfirmed(attempt, "trust: \(error)")
        }
        let membership = try EnrolledMembership(
            dataset: attempt.dataset, installation: attempt.installation, device: result.body.device,
            name: attempt.name, deviceClass: attempt.deviceClass, coreKey: attempt.coreKey, credential: credential,
            signingKey: attempt.signingKey, transportKey: attempt.transportKey, exportKey: attempt.exportKey,
            references: attempt.references, requestDigest: attempt.requestDigest, result: resultBytes,
            trust: trustBytes, pairedMilliseconds: nowMilliseconds)
        try vault.storeMembership(membership.canonicalBytes)
        try vault.removeAttempt()
        return .paired(membership)
    }

    /// The outcome stays unknown. A staged result that Core's trust does not confirm is dropped, so that the identical
    /// request recovers the result Core stored; nothing was installed.
    func unconfirmed(_ attempt: EnrollmentAttempt, _ reason: String) throws -> EnrollmentProgress {
        if attempt.phase == .committed {
            try store(try attempt.moved(to: .submitted, nowMilliseconds: nowMilliseconds))
        }
        return .waiting(.outcomeUnknown(reason))
    }

    /// The result agrees with verified trust: signed by one of Core's verified keys, in an epoch the trust
    /// recognizes, for an active member holding exactly the request's identity, in a roster no older than the
    /// result's (the same roster when the versions match), from the Core the invitation named.
    static func verify(
        _ result: SignedEnrollmentResult, against trust: VerifiedTrust, request: EnrollmentRequestBody,
        attempt: EnrollmentAttempt
    ) throws {
        let body = result.body
        guard let signer = trust.core.signingKeys.first(where: { $0.keyID == body.signerKeyID }) else {
            throw ProtocolError(.unknownKey, at: "enrollment_result.key_id", "not one of Core's verified keys")
        }
        try result.verify(with: signer.key)
        guard trust.recognizes(epoch: body.epoch) else {
            throw ProtocolError(.epochMismatch, at: "enrollment_result.epoch", "the result is from another epoch")
        }
        guard trust.version >= body.rosterVersion else {
            throw ProtocolError(.rollback, at: "roster.version", "the roster is older than the result")
        }
        let member = try trust.activeMember(body.installation)
        let leaf = Digests.sha256(request.transportKey.spkiDER)
        guard member.device == body.device, member.name.utf8.elementsEqual(request.name.utf8),
            member.deviceClass == request.deviceClass, member.currentSigningKey?.key == request.signingKey,
            member.transportLeaves.contains(where: { $0.spkiDigest == leaf }), member.exportKey == request.exportKey
        else { throw ProtocolError(.bindingMismatch, at: "roster.members", "the roster does not hold this identity") }
        if trust.version == body.rosterVersion {
            guard trust.digest == body.rosterDigest, member.capabilities == body.capabilities else {
                throw ProtocolError(.divergentVersion, at: "roster", "the result names another roster")
            }
        }
        guard trust.core.origin == attempt.origin, trust.core.tlsPins.contains(attempt.leafPin) else {
            throw ProtocolError(.bindingMismatch, at: "roster.core", "Core's descriptor does not match the invitation")
        }
    }

    /// Sends the stored cancellation and closes the attempt by Core's answer. Until Core answers, the cancellation
    /// stays pending.
    func sendCancellation(_ attempt: EnrollmentAttempt, identity: CandidateIdentity, link: HTTPEnrollmentLink)
        async throws -> EnrollmentProgress
    {
        let state: EnrollmentStatusDocument
        do {
            state = try await query(.cancel, attempt, identity: identity, link: link)
        } catch CoreLinkError.refused(let refusal, _) where refusal.code == .bindingMismatch {
            return try close(attempt, .usedByAnotherRequest)
        } catch CoreLinkError.refused(let refusal, _)
            where refusal.code == .forbidden && attempt.kind == .introduction
        {
            // Core holds no request for the introduction, so there is none to cancel there yet. One sent earlier may
            // still arrive until the introduction can no longer be admitted; after that the attempt ends cancelled.
            if pastAdmission(attempt) { return try close(attempt, .cancelled) }
            return .waiting(.cancellationPending)
        } catch is APITransportError {
            return .waiting(.cancellationPending)
        } catch is CoreLinkError {
            return .waiting(.cancellationPending)
        }
        switch state.state {
        case .cancelled: return try close(attempt, .cancelled)
        case .committed: return try close(attempt, .committedBeforeCancellation)
        case .expired: return try close(attempt, .expired)
        case .invalidated: return try close(attempt, .invalidated)
        case .purged: return try close(attempt, .purged)
        case .rejected where attempt.kind == .introduction: return try close(attempt, .rejected)
        case .open: return .waiting(.cancellationPending)
        // Core cancels an introduction that waits for the owner, and only an introduction waits or is rejected: the
        // cancellation stays pending until Core gives an answer that the attempt can have.
        case .waitingForOwnerApproval, .rejected: return .waiting(.cancellationPending)
        }
    }

    /// A status or cancellation query whose `binding_mismatch` is confirmed. Core gives that answer when another
    /// request consumed the invitation, and also when it no longer knows the query's challenge: one delivered more than
    /// two challenge lifetimes after its challenge, as after the device was suspended in between, meets it. So the
    /// answer reaches the caller only when a second query over a fresh challenge repeats it.
    func query(
        _ kind: EnrollmentQuery, _ attempt: EnrollmentAttempt, identity: CandidateIdentity, link: HTTPEnrollmentLink
    ) async throws -> EnrollmentStatusDocument {
        do {
            return try await signedQuery(kind, attempt, identity: identity, link: link)
        } catch CoreLinkError.refused(let refusal, _) where refusal.code == .bindingMismatch {
            return try await signedQuery(kind, attempt, identity: identity, link: link)
        }
    }

    /// One signed status or cancellation query over a fresh query challenge. The challenge must be bound to the
    /// attempt, and its signature is verified when the saved issuer made it; after a rotation of Core's key the pinned
    /// TLS connection, which also carries the unsigned answer, authenticates it.
    func signedQuery(
        _ kind: EnrollmentQuery, _ attempt: EnrollmentAttempt, identity: CandidateIdentity, link: HTTPEnrollmentLink
    ) async throws -> EnrollmentStatusDocument {
        let signer = identity.signer
        let challenge = try await link.challenge(.query, attempt: attempt.enrollmentID)
        guard challenge.body.enrollmentID == attempt.enrollmentID, challenge.body.dataset == attempt.dataset else {
            throw CoreLinkError.invalidAnswer("the challenge is for another attempt")
        }
        if challenge.body.signerKeyID == KeyID(attempt.coreKey), (try? challenge.verify(with: attempt.coreKey)) == nil {
            throw CoreLinkError.invalidAnswer("the challenge's signature does not verify")
        }
        let signed = try await SignedMessage.sign(
            EnrollmentQueryBody(
                query: kind, attempt: attempt.enrollmentID.bytes, requestDigest: attempt.requestDigest,
                challenge: challenge.body.nonce, signerKeyID: KeyID(signer.publicKey)), with: signer)
        switch kind {
        case .status: return try await link.status(signed.canonicalBytes)
        case .cancel: return try await link.cancel(signed.canonicalBytes)
        }
    }
}
