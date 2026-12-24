// Authorization of member-signed material: operations, writer links and pairing introductions (R2 plan §3.2, §3.3,
// §4.3, §4.4).

import Foundation
import LisaCrypto
import LisaSyncProtocol

/// Verifies what members sign. Revocation applies whatever time the material claims.
public enum MemberAuthorization {
    /// An operation's origin must be an active, unrevoked member of the dataset whose key history includes the
    /// signing key, and the signature must verify. Returns the origin member.
    public static func operation(_ operation: SignedOperation, trust: VerifiedTrust) throws -> RosterMember {
        let body = operation.body
        guard body.dataset == trust.dataset else {
            throw ProtocolError(.datasetMismatch, at: "operation.dataset", "the operation is for another dataset")
        }
        let origin = try trust.activeMember(body.dot.origin)
        guard let validity = origin.signingKeys.first(where: { $0.keyID == body.signerKeyID }) else {
            throw ProtocolError(.unknownKey, at: "operation.key_id", "not a signing key of the origin")
        }
        try operation.verify(with: validity.key)
        return origin
    }

    /// A writer link, sent ahead of a new writer's first operation, signed with the installation's current key.
    public static func writerLink(_ link: SignedMessage<WriterLink>, trust: VerifiedTrust) throws -> RosterMember {
        let body = link.body
        guard body.dataset == trust.dataset else {
            throw ProtocolError(.datasetMismatch, at: "writer_link.dataset", "the link is for another dataset")
        }
        let member = try trust.activeMember(body.installation)
        guard let key = member.currentSigningKey, key.keyID == body.signerKeyID else {
            throw ProtocolError(.unknownKey, at: "writer_link.key_id", "not the installation's current signing key")
        }
        try link.verify(with: key.key)
        return member
    }

    /// A pairing introduction with both confirmations: the presenter is an active member signing with its current
    /// key in the current epoch, both parties approved this exact transcript, the introduction names the transcript's
    /// candidate and it has not expired. An introduction from an earlier epoch is never newly consumed.
    public static func introduction(
        _ introduction: SignedIntroduction, display: PairingConfirmation, scanner: PairingConfirmation,
        transcript: PairingTranscript, trust: VerifiedTrust, nowMilliseconds now: Int64
    ) throws -> IntroductionBody {
        let body = introduction.body
        guard body.dataset == trust.dataset, transcript.dataset == trust.dataset else {
            throw ProtocolError(.datasetMismatch, at: "introduction.dataset", "the introduction is for another dataset")
        }
        guard body.epoch == trust.epoch, transcript.presenterEpoch == trust.epoch else {
            throw ProtocolError(.epochMismatch, at: "introduction.epoch", "the introduction is from another epoch")
        }
        guard display.role == .display, scanner.role == .scanner else {
            throw ProtocolError(.bindingMismatch, at: "introduction", "each role must confirm once")
        }
        try display.verify(against: transcript)
        try scanner.verify(against: transcript)
        let candidate = transcript.candidate
        guard body.session == transcript.session, body.transcriptDigest.matches(transcript.digest),
            body.candidateSigningKey == candidate.signingKey, body.candidateTransportKey == candidate.transportKey,
            body.candidateExportKey == candidate.exportKey, body.candidateName.utf8.elementsEqual(candidate.name.utf8),
            body.candidateClass == candidate.deviceClass
        else { throw ProtocolError(.bindingMismatch, at: "introduction", "the introduction does not match") }
        let presenter = try trust.activeMember(body.presenter)
        guard let key = presenter.currentSigningKey, key.keyID == body.signerKeyID,
            key.key == transcript.presenterParty.signingKey
        else { throw ProtocolError(.unknownKey, at: "introduction.key_id", "not the presenter's current key") }
        guard now < body.expiresMilliseconds else {
            throw ProtocolError(.expired, at: "introduction.expires_ms", "the introduction has expired")
        }
        try introduction.verify(with: key.key)
        return body
    }
}
