// A candidate's requests to Core's `/v2` enrollment routes (R2 plan §4.2, §4.4, §5.1, R2-DEC-20, R2-DEC-25): a
// token-free challenge, the exact signed enrollment request, and proof-bound status and cancellation of its own
// attempt. The transport provides TLS: it presents the candidate's new client certificate and accepts only the server
// key that the invitation or the introduction's transcript pins, on every connection. No request carries a
// credential. The link checks each answer's status, type, size and shape as `HTTPCoreLink` does; it neither signs nor
// verifies, and `DeviceEnrollment` verifies what Core signs.

import Foundation
import LisaAPIContract
import LisaSyncProtocol

/// A candidate's port to Core's enrollment routes. Refusals are `CoreLinkError.refused`, unusable answers
/// `CoreLinkError.invalidAnswer`, and transport failures the transport's own errors.
public struct HTTPEnrollmentLink: Sendable {
    let transport: any APITransport
    let limits: ProtocolLimits

    /// - Parameters:
    ///   - transport: A transport to the invitation's origin that presents the candidate's client certificate and
    ///     accepts only the server key the invitation pins.
    ///   - limits: The bounds every answer is decoded within.
    public init(transport: any APITransport, limits: ProtocolLimits = .standard) {
        self.transport = transport
        self.limits = limits
    }

    /// Asks Core for a challenge bound to `attempt`. The request carries no token. Returns Core's signed challenge,
    /// decoded but not verified.
    public func challenge(_ purpose: EnrollmentChallengePurpose, attempt: EnrollmentID) async throws
        -> SignedMessage<BootstrapChallengeBody>
    {
        let asked = EnrollmentChallengeRequest(purpose: purpose, attempt: attempt)
        let answer = try decode(EnrollmentChallengeAnswer.self, try await send("/v2/challenges", asked.canonicalBytes))
        do {
            return try SignedMessage<BootstrapChallengeBody>(
                canonicalBytes: answer.challenge, limits: limits.controlJSON)
        } catch {
            throw CoreLinkError.invalidAnswer("not a valid \(BootstrapChallengeBody.messageName)")
        }
    }

    /// Sends the exact bytes of a signed enrollment request. Returns Core's answer, unverified: a signed result under
    /// status 200, or under status 202 the signed pending answer of an introduction that waits for the owner. Either
    /// under the other status is an invalid answer.
    public func enroll(_ request: Data) async throws -> EnrollmentAnswer {
        let response = try await send("/v2/enrollment", request, accepting: [200, 202])
        let answer = try decode(EnrollmentAnswer.self, response)
        switch (answer, response.status) {
        case (.result, 200), (.pending, 202):
            return answer
        case (.result, _):
            throw CoreLinkError.invalidAnswer("a result under status \(response.status)")
        case (.pending, _):
            throw CoreLinkError.invalidAnswer("a pending answer under status \(response.status)")
        }
    }

    /// Sends a signed status query and returns the attempt's state.
    public func status(_ query: Data) async throws -> EnrollmentStatusDocument {
        try decode(EnrollmentStatusDocument.self, try await send("/v2/enrollment/status", query))
    }

    /// Sends a signed cancellation and returns the attempt's state after it.
    public func cancel(_ query: Data) async throws -> EnrollmentStatusDocument {
        try decode(EnrollmentStatusDocument.self, try await send("/v2/enrollment/cancel", query))
    }

    // MARK: Requests and answers

    /// Posts one canonical document and returns the answer when its status is one of `statuses`; any other answer is
    /// a refusal or an invalid answer.
    func send(_ path: String, _ body: Data, accepting statuses: Set<Int> = [200]) async throws -> APIResponse {
        let response = try await transport.send(
            APIRequest(
                method: .post, path: path,
                headers: ["Accept": "application/json", "Content-Type": "application/json"], body: body))
        guard statuses.contains(response.status) else { throw refusal(response) }
        return response
    }

    /// The refusal an unexpected answer carries: a typed error document whose code matches the status, or else an
    /// invalid answer.
    func refusal(_ response: APIResponse) -> CoreLinkError {
        guard HTTPCoreLink.isJSON(response),
            let document = try? TransportErrorDocument(canonicalBytes: response.body, limits: limits.controlJSON),
            document.code.httpStatus == response.status
        else { return .invalidAnswer("status \(response.status) without a matching error document") }
        return .refused(document, retryAfterSeconds: response.header("Retry-After").flatMap(HTTPCoreLink.seconds))
    }

    func decode<Message: CanonicalMessage>(_ type: Message.Type, _ response: APIResponse) throws -> Message {
        guard HTTPCoreLink.isJSON(response) else { throw CoreLinkError.invalidAnswer("not a JSON answer") }
        do {
            return try Message(canonicalBytes: response.body, limits: limits.controlJSON)
        } catch {
            throw CoreLinkError.invalidAnswer("not a valid \(Message.messageName) document")
        }
    }
}
