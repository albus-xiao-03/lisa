// The `/v2` enrollment documents between a candidate and Core (R2 plan §4.2, §4.4, §5.1): a token-free request for a
// challenge, Core's signed challenge, Core's answer to an enrollment request and the state of an attempt. A candidate
// is not a member, so these documents grant nothing by themselves; the signed request, result and query they carry
// or answer are verified on their own. A presenter, an authenticated member, withdraws an introduction it signed with
// one more document (§4.3, §4.4), whose answer is the attempt's state.

import Foundation

/// What a candidate needs a challenge for.
public enum EnrollmentChallengePurpose: String, Hashable, Sendable, CaseIterable {
    /// A first-bootstrap request: the challenge's identifier goes into the request's proof.
    case bootstrap
    /// A status or cancellation query: the challenge's nonce goes into the signed query.
    case query
}

/// `POST /v2/challenges`: a request for one challenge bound to one attempt. It carries no token.
public struct EnrollmentChallengeRequest: CanonicalMessage, Hashable {
    public static let messageName = "challenge_request"

    public let purpose: EnrollmentChallengePurpose
    /// The enrollment ID for first bootstrap, or for a query the attempt the query is about: the enrollment ID, or the
    /// pairing session of an introduction.
    public let attempt: EnrollmentID

    public init(purpose: EnrollmentChallengePurpose, attempt: EnrollmentID) {
        self.purpose = purpose
        self.attempt = attempt
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["attempt", "purpose"])
        self.init(
            purpose: try reader.enumeration("purpose", as: EnrollmentChallengePurpose.self),
            attempt: try reader.id("attempt", as: EnrollmentID.self))
    }

    public var canonical: CanonicalValue {
        .object(["attempt": .id(attempt), "purpose": .string(purpose.rawValue)])
    }
}

/// Core's answer to a challenge request: the exact bytes of the signed `bootstrap_challenge`.
public struct EnrollmentChallengeAnswer: CanonicalMessage, Hashable {
    public static let messageName = "challenge_answer"

    public let challenge: Data

    public init(challenge: Data) {
        self.challenge = Data(challenge)
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["challenge"])
        self.init(challenge: try reader.bytes("challenge", maximumCount: 4096))
    }

    public var canonical: CanonicalValue { .object(["challenge": .bytes(challenge)]) }
}

/// Core's answer to `POST /v2/enrollment`.
public enum EnrollmentAnswer: CanonicalMessage, Hashable {
    /// The exact bytes of Core's signed `enrollment_result`.
    case result(Data)
    /// The exact bytes of Core's signed `enrollment_pending`: an introduction waits for the owner's separate approval.
    /// It grants nothing.
    case pending(Data)

    public static let messageName = "enrollment_answer"
    static let fields: Set<String> = ["pending", "result"]

    public init(canonical value: CanonicalValue) throws {
        let (kind, reader) = try TransportStatements.kind(value, at: Self.messageName, optional: Self.fields)
        switch kind {
        case "result":
            try TransportStatements.exactly(["result"], reader, among: Self.fields, at: Self.messageName)
            self = .result(try reader.bytes("result", maximumCount: 65_536))
        case "pending":
            try TransportStatements.exactly(["pending"], reader, among: Self.fields, at: Self.messageName)
            self = .pending(try reader.bytes("pending", maximumCount: 4096))
        default:
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).kind", "unknown answer kind")
        }
    }

    public var canonical: CanonicalValue {
        switch self {
        case .result(let bytes): .object(["kind": .string("result"), "result": .bytes(bytes)])
        case .pending(let bytes): .object(["kind": .string("pending"), "pending": .bytes(bytes)])
        }
    }
}

/// The state of one enrollment attempt, as Core reports it to the candidate.
public enum EnrollmentState: String, Hashable, Sendable, CaseIterable {
    /// Core consumed no request for the attempt, and the invitation can still be used until the deadline.
    case open
    /// An introduction waits for the owner's separate approval until the deadline, the introduction's own expiry. The
    /// identical request recovers the outcome.
    case waitingForOwnerApproval = "waiting_for_owner_approval"
    /// Core consumed the request. The identical request recovers the signed result until the deadline.
    case committed
    /// Core consumed the request, and the signed result's retention has ended.
    case purged
    /// The owner, the candidate or the introduction's presenter cancelled the attempt before Core consumed a request.
    case cancelled
    /// The invitation or the introduction expired before Core consumed a request.
    case expired
    /// Too many failed attempts invalidated the invitation, or the introduction can no longer be consumed: its
    /// presenter was revoked, or a check failed at the owner's approval.
    case invalidated
    /// The owner rejected the introduction.
    case rejected
}

/// The answer to `POST /v2/enrollment/status` and `POST /v2/enrollment/cancel`: the attempt's state and nothing else.
public struct EnrollmentStatusDocument: CanonicalMessage, Hashable {
    public static let messageName = "enrollment_status"

    public let state: EnrollmentState
    /// Until when the identical request may be sent: the invitation's expiry while `open`, the introduction's expiry
    /// while `waiting_for_owner_approval`, the end of the result's retention while `committed`. Absent in every other
    /// state.
    public let deadlineMilliseconds: Int64?

    public init(state: EnrollmentState, deadlineMilliseconds: Int64?) throws {
        let dated: Set<EnrollmentState> = [.open, .waitingForOwnerApproval, .committed]
        guard (deadlineMilliseconds != nil) == dated.contains(state) else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.messageName).deadline_ms",
                "a deadline exactly while open, waiting for the owner or committed")
        }
        self.state = state
        self.deadlineMilliseconds = deadlineMilliseconds
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["state"], optional: ["deadline_ms"])
        try self.init(
            state: try reader.enumeration("state", as: EnrollmentState.self),
            deadlineMilliseconds: reader.has("deadline_ms") ? try reader.instant("deadline_ms") : nil)
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.setIfPresent("deadline_ms", deadlineMilliseconds.map { .integer($0) })
        builder.set("state", .string(state.rawValue))
        return builder.object
    }
}

/// `POST /v2/introductions/withdraw`: a member withdraws the introduction it signed for one pairing session. The
/// member route authenticates the presenter, and the withdrawal only ever removes access, so the document carries no
/// signature of its own. Core answers with an `enrollment_status`.
public struct IntroductionWithdrawal: CanonicalMessage, Hashable {
    public static let messageName = "introduction_withdrawal"

    /// The pairing session the introduction names: the introduction's identity.
    public let session: PairingSessionID

    public init(session: PairingSessionID) {
        self.session = session
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["session"])
        self.init(session: try reader.id("session", as: PairingSessionID.self))
    }

    public var canonical: CanonicalValue { .object(["session": .id(session)]) }
}
