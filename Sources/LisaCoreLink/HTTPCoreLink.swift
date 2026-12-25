// A device's link to Core over Core's `/v2` member API (R2 plan §3.3, §5.1, R2-DEC-15): the engine's `CoreLink` port
// as authenticated requests through an `APITransport`, and a member's withdrawal of an introduction it signed (§4.4,
// R2-DEC-25). The transport provides TLS: it presents this device's client certificate and accepts only a server key
// the roster pins. The link adds the bearer credential, encodes the transport documents and checks each answer's
// status, type, size and shape. The engine then verifies the signed statements an answer carries; the link never
// interprets or alters them.

import Foundation
import LisaAPIContract
import LisaReplicaStore
import LisaSyncEngine
import LisaSyncProtocol

/// Why a request to Core gave no usable answer. Transport failures are thrown as the transport's own errors.
public enum CoreLinkError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The device credential is not 256 bits.
    case invalidCredential
    /// Core refused the request. The document's `retry` says what the device may do next, and
    /// `retryAfterSeconds` is the delay Core asked for, when it gave one.
    case refused(TransportErrorDocument, retryAfterSeconds: Int?)
    /// The answer is not one this request can have: an unexpected status or content type, an oversized or
    /// undecodable document, or a reply count that does not match the request.
    case invalidAnswer(String)

    public var description: String {
        switch self {
        case .invalidCredential: "the device credential is not 256 bits"
        case .refused(let document, _): "Core refused the request: \(document.code.rawValue) (\(document.detail))"
        case .invalidAnswer(let reason): "Core's answer is not usable: \(reason)"
        }
    }
}

/// The engine's port to Core over its `/v2` member API, for one enrolled device.
public struct HTTPCoreLink: CoreLink {
    let transport: any APITransport
    let authorization: String
    let limits: ProtocolLimits

    /// - Parameters:
    ///   - transport: A transport to Core's origin that presents this device's client certificate and accepts only a
    ///     server key the roster pins. Every request carries the credential.
    ///   - credential: The device's 256-bit credential.
    ///   - limits: The bounds every answer is decoded within.
    public init(transport: any APITransport, credential: Data, limits: ProtocolLimits = .standard) throws {
        guard credential.count == 32 else { throw CoreLinkError.invalidCredential }
        self.transport = transport
        authorization = "Bearer " + CanonicalBase64URL.encode(credential)
        self.limits = limits
    }

    // MARK: The engine's port

    public func trust() async throws -> Data { try await trust(since: nil) }

    public func submit(links: [Data], operations: [Data]) async throws -> [SubmissionReply] {
        let request = SubmissionRequest(links: links, operations: operations)
        let replies = try decode(
            SubmissionResponse.self, try await send(.post, "/v2/operations", body: request.canonicalBytes)
        ).replies
        guard replies.count == operations.count else {
            throw CoreLinkError.invalidAnswer("\(replies.count) replies to \(operations.count) operations")
        }
        return replies.map(SubmissionReply.init)
    }

    public func lookup(operation: OperationID, digest: Digest256) async throws -> SubmissionReply {
        let request = LookupRequest.decision(operation: operation, digest: digest)
        return SubmissionReply(
            try decode(StatementReply.self, try await send(.post, "/v2/receipts/lookup", body: request.canonicalBytes)))
    }

    public func changes(scope: String, epoch: RecoveryEpoch, after: LogPosition, maximumRecords: Int) async throws
        -> ChangesReply
    {
        let query = ["scope": scope, "epoch": epoch.text, "after": "\(after.value)", "limit": limit(maximumRecords)]
        switch try decode(ChangesAnswer.self, try await send(.get, "/v2/changes", query: query)) {
        case .batch(let bytes): return .batch(bytes)
        case .snapshotRequired: return .snapshotRequired
        }
    }

    public func snapshot(scope: String, cut: LogPosition?, after: LogPosition, maximumRecords: Int) async throws
        -> SnapshotReply
    {
        var query = ["scope": scope, "after": "\(after.value)", "limit": limit(maximumRecords)]
        if let cut { query["cut"] = "\(cut.value)" }
        switch try decode(SnapshotAnswer.self, try await send(.get, "/v2/snapshot/chunks", query: query)) {
        case .page(let bytes): return .page(bytes)
        case .cutUnavailable: return .cutUnavailable
        }
    }

    public func finalNonApplication(_ lookup: Data) async throws -> FinalNonApplicationReply {
        let request = LookupRequest.finalNonApplication(lookup)
        let response = try await send(.post, "/v2/receipts/lookup", body: request.canonicalBytes)
        switch try decode(FinalNonApplicationAnswer.self, response) {
        case .proof(let bytes): return .proof(bytes)
        case .decided(let bytes): return .decided(bytes)
        case .unavailable(let reason): return .unavailable(reason)
        }
    }

    // MARK: Beyond the engine's port

    /// Core's current trust as a canonical `trust_update`. With `anchor`, a Core key the device holds, it carries the
    /// continuity from that key.
    public func trust(since anchor: KeyID?) async throws -> Data {
        let response = try await send(.get, "/v2/trust", query: anchor.map { ["since": $0.hex] } ?? [:])
        try requireJSON(response)
        guard response.body.count <= limits.controlJSON.maximumBytes else {
            throw CoreLinkError.invalidAnswer("the trust update exceeds its bound")
        }
        return response.body
    }

    /// What Core offers: protocol, schema and features, its head and epoch, limits and readiness.
    public func capabilities() async throws -> CapabilitiesDocument {
        try decode(CapabilitiesDocument.self, try await send(.get, "/v2/capabilities"), limits: limits.controlJSON)
    }

    /// Core's readiness and this device's own last checkpoint report.
    public func health() async throws -> HealthDocument {
        try decode(HealthDocument.self, try await send(.get, "/v2/health"), limits: limits.controlJSON)
    }

    /// Reports the position through which this device durably installed Core's history, as its replica records it.
    /// Before anything is installed it reports nothing and returns false.
    @discardableResult
    public func reportCheckpoint(_ installed: InstalledPosition) async throws -> Bool {
        guard let epoch = installed.epoch, let scope = installed.scope else { return false }
        let report = try CheckpointReport(scope: scope, epoch: epoch, position: LogPosition(installed.cursor))
        _ = try await send(.post, "/v2/checkpoints", body: report.canonicalBytes, expecting: 204)
        return true
    }

    /// Withdraws the introduction this device signed for the pairing `session`, and returns the attempt's state
    /// afterwards. An attempt that is open or waits for the owner is cancelled; one Core does not hold yet is recorded
    /// as cancelled, so that Core refuses the introduction if it arrives later. A consumed attempt stays committed: the
    /// device is enrolled, and only the owner's revocation removes it.
    public func withdrawIntroduction(_ session: PairingSessionID) async throws -> EnrollmentStatusDocument {
        let withdrawal = IntroductionWithdrawal(session: session)
        let response = try await send(.post, "/v2/introductions/withdraw", body: withdrawal.canonicalBytes)
        return try decode(EnrollmentStatusDocument.self, response, limits: limits.controlJSON)
    }

    // MARK: Requests and answers

    /// Sends one request and returns its answer when it has the expected status; any other answer is a refusal or
    /// an invalid answer.
    func send(
        _ method: HTTPMethod, _ path: String, query: [String: String] = [:], body: Data? = nil,
        expecting status: Int = 200
    ) async throws -> APIResponse {
        var headers = ["Authorization": authorization, "Accept": "application/json"]
        if body != nil { headers["Content-Type"] = "application/json" }
        let response = try await transport.send(
            APIRequest(method: method, path: path, query: query, headers: headers, body: body))
        guard response.status == status else { throw refusal(response) }
        return response
    }

    /// The refusal an unexpected answer carries: a typed error document whose code matches the status, or else an
    /// invalid answer.
    func refusal(_ response: APIResponse) -> CoreLinkError {
        guard Self.isJSON(response),
            let document = try? TransportErrorDocument(canonicalBytes: response.body, limits: limits.controlJSON),
            document.code.httpStatus == response.status
        else { return .invalidAnswer("status \(response.status) without a matching error document") }
        return .refused(document, retryAfterSeconds: response.header("Retry-After").flatMap(Self.seconds))
    }

    func decode<Message: CanonicalMessage>(
        _ type: Message.Type, _ response: APIResponse, limits decoding: CanonicalJSONLimits? = nil
    ) throws -> Message {
        try requireJSON(response)
        do {
            return try Message(canonicalBytes: response.body, limits: decoding ?? limits.transportJSON)
        } catch {
            throw CoreLinkError.invalidAnswer("not a valid \(Message.messageName) document")
        }
    }

    func requireJSON(_ response: APIResponse) throws {
        guard Self.isJSON(response) else { throw CoreLinkError.invalidAnswer("not a JSON answer") }
    }

    /// The records one page may ask for: 1 to Core's batch bound, which Core refuses to exceed.
    func limit(_ maximumRecords: Int) -> String { "\(min(max(maximumRecords, 1), limits.maximumBatchOperations))" }

    static func isJSON(_ response: APIResponse) -> Bool {
        guard let type = response.header("Content-Type"), let media = type.split(separator: ";").first else {
            return false
        }
        return media.trimmingCharacters(in: .whitespaces).lowercased() == "application/json"
    }

    /// A `Retry-After` delay given in whole seconds, up to a day.
    static func seconds(_ text: String) -> Int? {
        let digits = Array(text.utf8)
        guard !digits.isEmpty, digits.count <= 5, digits.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
            let value = Int(text), value <= 86_400
        else { return nil }
        return value
    }
}

extension SubmissionReply {
    init(_ reply: StatementReply) {
        switch reply {
        case .receipt(let bytes): self = .receipt(bytes)
        case .waiting(let bytes): self = .waiting(bytes)
        case .unknown: self = .unknown
        case .deferred(let reason): self = .deferred(reason)
        }
    }
}
