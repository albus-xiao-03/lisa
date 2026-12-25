// The two devices' sides of an introduction (R2 plan §4.3, §4.4, R2-DEC-25). After both devices approved the exact
// pairing transcript, the enrolled presenter checks the transcript against its own verified trust and the candidate's
// possession proof, and signs a short-lived introduction of exactly that candidate. The candidate keeps the transcript,
// both confirmations and the introduction, checks that they belong together, and submits them to Core through
// `DeviceEnrollment`. Until Core consumes the introduction, the presenter may withdraw it at Core with
// `HTTPCoreLink.withdrawIntroduction(_:)`. The pairing channel that carries these between the devices is the
// platform's. Nothing here logs.

import Foundation
import LisaAPIContract
import LisaCrypto
import LisaSyncProtocol
import LisaTrust

/// What a candidate holds once both devices approved the pairing: the transcript, both parties' confirmations of it and
/// the presenter's signed introduction. The parts are checked against one another when this is made; whether the
/// presenter may introduce a device is Core's decision.
public struct ConfirmedIntroduction: Hashable, Sendable {
    public let transcript: PairingTranscript
    public let displayConfirmation: PairingConfirmation
    public let scannerConfirmation: PairingConfirmation
    public let introduction: SignedIntroduction

    /// Refuses parts that do not belong together: each confirmation must be its role's and verify against the
    /// transcript, and the introduction must name the transcript's session, dataset, presenter epoch, digest and
    /// candidate, and verify with the presenter's signing key in the transcript.
    public init(
        transcript: PairingTranscript, displayConfirmation: PairingConfirmation,
        scannerConfirmation: PairingConfirmation, introduction: SignedIntroduction
    ) throws {
        guard displayConfirmation.role == .display, scannerConfirmation.role == .scanner else {
            throw ProtocolError(.bindingMismatch, at: "introduction", "each role must confirm once")
        }
        try displayConfirmation.verify(against: transcript)
        try scannerConfirmation.verify(against: transcript)
        let body = introduction.body
        let candidate = transcript.candidate
        guard body.session == transcript.session, body.dataset == transcript.dataset,
            body.epoch == transcript.presenterEpoch, body.transcriptDigest.matches(transcript.digest),
            body.candidateSigningKey == candidate.signingKey, body.candidateTransportKey == candidate.transportKey,
            body.candidateExportKey == candidate.exportKey, body.candidateName.utf8.elementsEqual(candidate.name.utf8),
            body.candidateClass == candidate.deviceClass
        else {
            throw ProtocolError(.bindingMismatch, at: "introduction", "the introduction does not match the transcript")
        }
        try introduction.verify(with: transcript.presenterParty.signingKey)
        self.transcript = transcript
        self.displayConfirmation = displayConfirmation
        self.scannerConfirmation = scannerConfirmation
        self.introduction = introduction
    }
}

/// An enrolled member's side of an introduction: it signs the introduction of a candidate whose pairing it approved.
public struct IntroductionPresenter: Sendable {
    public let installation: InstallationID
    public let dataset: DatasetID
    let signer: any P256SigningKeyHandle

    /// - Parameters:
    ///   - installation: This device's installation as a member.
    ///   - dataset: The dataset it is a member of.
    ///   - signer: This device's current operation-signing key.
    public init(installation: InstallationID, dataset: DatasetID, signer: any P256SigningKeyHandle) {
        self.installation = installation
        self.dataset = dataset
        self.signer = signer
    }

    /// The presenter of the device that `membership` enrolled, signing with `signer`, its current operation-signing
    /// key.
    public init(membership: EnrolledMembership, signer: any P256SigningKeyHandle) {
        self.init(installation: membership.installation, dataset: membership.dataset, signer: signer)
    }

    /// Signs the introduction of `transcript`'s candidate, confirmed at `now` and valid for `lifetime`.
    ///
    /// Refuses before signing unless: this device's trust is fresh and is for the transcript's dataset and epoch; the
    /// trust holds this device as an active member whose current key is `signer`, and whose export key and a live TLS
    /// leaf are the presenter's keys in the transcript; the transcript names Core exactly as the trust does, with Core's
    /// current signing key, in `pin` mode; the pairing session is still live; the candidate's confirmation is its
    /// role's and proves possession of its export key against `challengeKey`, this device's challenge key; and the
    /// candidate's name keeps to one line. When this device holds the delegation, the introduction names the trust's
    /// delegation policy, so that Core may admit the candidate at once if the policy is still current; otherwise the
    /// owner decides at Core.
    public func introduce(
        _ transcript: PairingTranscript, candidateConfirmation: PairingConfirmation,
        challengeKey: some P256AgreementKeyHandle, trust: VerifiedTrust, nowMilliseconds now: Int64,
        lifetimeMilliseconds lifetime: Int64 = IntroductionBody.maximumLifetimeMilliseconds
    ) async throws -> SignedIntroduction {
        try trust.requireFresh(nowMilliseconds: now)
        guard trust.dataset == dataset, transcript.dataset == dataset else {
            throw ProtocolError(
                .datasetMismatch, at: "pairing_transcript.dataset", "the pairing is for another dataset")
        }
        guard transcript.presenterEpoch == trust.epoch else {
            throw ProtocolError(.epochMismatch, at: "pairing_transcript.epoch", "the pairing is from another epoch")
        }
        let member = try trust.activeMember(installation)
        let presenter = transcript.presenterParty
        guard let key = member.currentSigningKey, key.key == signer.publicKey, presenter.signingKey == signer.publicKey
        else { throw ProtocolError(.unknownKey, at: "introduction.key_id", "not this device's current signing key") }
        let leaf = Digests.sha256(presenter.transportKey.spkiDER)
        guard member.transportLeaves.contains(where: { $0.spkiDigest == leaf && $0.notAfterMilliseconds > now }),
            member.exportKey == presenter.exportKey
        else {
            throw ProtocolError(
                .bindingMismatch, at: "pairing_transcript", "the transcript does not name this device's keys")
        }
        let core = transcript.core
        guard let current = trust.core.signingKeys.last, current.until == nil, core.coreKey == current.key,
            core.origin == trust.core.origin, core.mode == .pin, core.caDigest == nil,
            core.leafPins == trust.core.tlsPins
        else {
            throw ProtocolError(
                .bindingMismatch, at: "pairing_transcript.core", "the transcript names Core otherwise than the trust")
        }
        guard now < transcript.expiresMilliseconds else {
            throw ProtocolError(.expired, at: "pairing_transcript.expires_ms", "the pairing session has expired")
        }
        let (expires, overflow) = now.addingReportingOverflow(lifetime)
        guard lifetime > 0, lifetime <= IntroductionBody.maximumLifetimeMilliseconds, !overflow else {
            throw ProtocolError(
                .invalidValue, at: "introduction.expires_ms", "an introduction lives at most ten minutes")
        }
        guard candidateConfirmation.role != transcript.presenter else {
            throw ProtocolError(.bindingMismatch, at: "pairing_confirmation", "not the candidate's confirmation")
        }
        try await candidateConfirmation.verifyExportPossession(against: transcript, challengeKey: challengeKey)
        if let problem = CoreInvitationRequestDTO.nameProblem(transcript.candidate.name) {
            throw ProtocolError(.invalidValue, at: "pairing_transcript.candidate.name", problem)
        }
        let delegated = member.capabilities.contains(CoreDelegationDTO.capability)
        let body = try IntroductionBody(
            session: transcript.session, dataset: dataset, epoch: trust.epoch, presenter: installation,
            transcript: transcript, confirmedMilliseconds: now, expiresMilliseconds: expires,
            delegationPolicy: delegated ? trust.body.policyVersion : nil, signerKeyID: KeyID(signer.publicKey))
        return try await SignedMessage.sign(body, with: signer)
    }
}
