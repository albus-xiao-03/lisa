// A device's requests to Core's `/v2` recovery routes after a restore of Core (R2 plan §6, §10 F-03, R2-DEC-33,
// R2-DEC-34): a one-use challenge, the exact signed evidence report and the exact signed request that replaces the
// credential the restore retired; and, after a re-anchor of Core's lost signing key, the proof the owner's text names.
// The transport provides TLS: it presents the device's client certificate, which Core's current roster binds to the
// installation, and accepts only a server key the roster pins, on every connection. No request carries a credential:
// the restore retired it. The link checks each answer's status, type, size and shape as `HTTPCoreLink` does; it neither
// signs nor verifies, and `DeviceRecovery` checks what the answers say.

import Foundation
import LisaAPIContract
import LisaSyncProtocol

/// A device's port to Core's recovery routes. Refusals are `CoreLinkError.refused`, unusable answers
/// `CoreLinkError.invalidAnswer`, and transport failures the transport's own errors.
public struct HTTPRecoveryLink: Sendable {
    let transport: any APITransport
    let limits: ProtocolLimits

    /// - Parameters:
    ///   - transport: A transport to Core's origin that presents this device's client certificate and accepts only a
    ///     server key the roster pins: the transport the device's `HTTPCoreLink` uses.
    ///   - limits: The bounds every answer is decoded within.
    public init(transport: any APITransport, limits: ProtocolLimits = .standard) {
        self.transport = transport
        self.limits = limits
    }

    /// Asks Core for a recovery challenge for `installation` and `purpose`. Returns Core's answer, decoded. It is not
    /// signed: the device's engine verifies the trust it carries once the run is released.
    public func challenge(_ purpose: RecoveryChallengePurpose, installation: InstallationID) async throws
        -> RecoveryChallenge
    {
        let asked = RecoveryChallengeRequest(installation: installation, purpose: purpose)
        return try decode(RecoveryChallenge.self, try await send("/v2/recovery/challenges", asked.canonicalBytes))
    }

    /// Sends the exact bytes of a signed evidence report. Returns Core's answer: the run, the digest of the report Core
    /// recorded and where the run stands.
    public func report(_ evidence: Data) async throws -> RecoveryEvidenceAnswer {
        try decode(RecoveryEvidenceAnswer.self, try await send("/v2/recovery/evidence", evidence))
    }

    /// Sends the exact bytes of a signed request for a new credential. Returns Core's answer once it replaced the
    /// retired credential, or for a request with the same verifier after that.
    public func replace(_ request: Data) async throws -> RecoveryCredentialAnswer {
        try decode(RecoveryCredentialAnswer.self, try await send("/v2/recovery/credential", request))
    }

    /// Asks Core for the proof of its newest re-anchor, for `installation`. Returns the answer's exact bytes, which the
    /// owner's `lisa-reanchor:2:` text names by their length and SHA-256. Nothing of them is decoded here: the device's
    /// engine checks them against the text before it reads them.
    public func reanchorProof(installation: InstallationID) async throws -> Data {
        let asked = ReanchorProofRequest(installation: installation)
        let response = try await send("/v2/recovery/reanchor", asked.canonicalBytes)
        guard HTTPCoreLink.isJSON(response) else { throw CoreLinkError.invalidAnswer("not a JSON answer") }
        guard response.body.count <= limits.controlJSON.maximumBytes else {
            throw CoreLinkError.invalidAnswer("the re-anchor proof exceeds its bound")
        }
        return response.body
    }

    // MARK: Requests and answers

    /// Posts one canonical document and returns the answer when its status is 200; any other answer is a refusal or
    /// an invalid answer.
    func send(_ path: String, _ body: Data) async throws -> APIResponse {
        let response = try await transport.send(
            APIRequest(
                method: .post, path: path,
                headers: ["Accept": "application/json", "Content-Type": "application/json"], body: body))
        guard response.status == 200 else { throw refusal(response) }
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
