// The `/v2` transport documents between members and Core (R2 plan §5.1). They carry signed statements as their exact
// canonical bytes, in unpadded base64url. The documents are canonical JSON like every R2 message, but unsigned: their
// authority is the authenticated connection's, and every statement they carry is verified on its own.

import Foundation

extension ProtocolLimits {
    /// Decoding bounds for a transport document: room for a full batch of statements in base64url, with its framing.
    public var transportJSON: CanonicalJSONLimits {
        let encoded = (maximumBatchBytes + 2) / 3 * 4
        return CanonicalJSONLimits(
            maximumBytes: encoded + 16_384, maximumDepth: 4, maximumArrayElements: max(maximumBatchOperations, 1),
            maximumObjectFields: 16)
    }
}

/// Signed statements in a transport document.
enum TransportStatements {
    /// The most statements one document may list. The decoding limits and Core's batch bounds are tighter.
    static let maximumCount = 4096
    /// The most bytes one statement may have. The decoding limits are tighter; this bound only keeps the field
    /// reader's arithmetic finite.
    static let maximumBytes = 64 * 1024 * 1024

    static func encode(_ statements: [Data]) -> CanonicalValue { .array(statements.map { .bytes($0) }) }

    static func decode(_ reader: FieldReader, _ key: String, at message: String) throws -> [Data] {
        try reader.array(key, maximumCount: maximumCount).enumerated().map { index, element in
            guard case .string(let text) = element else {
                throw ProtocolError(.wrongType, at: "\(message).\(key)[\(index)]", "a statement is base64url text")
            }
            do {
                return try CanonicalBase64URL.decode(text)
            } catch {
                throw ProtocolError(.malformedBase64, at: "\(message).\(key)[\(index)]", "unpadded base64url")
            }
        }
    }

    /// The `kind` of a tagged document, with the fields every kind may use.
    static func kind(_ value: CanonicalValue, at message: String, optional: Set<String>) throws -> (String, FieldReader)
    {
        let reader = try FieldReader(value, at: message, required: ["kind"], optional: optional)
        return (try reader.string("kind", maximumBytes: 64), reader)
    }

    /// Requires that a tagged document has exactly `fields` besides `kind`. The fields are checked in sorted order, so
    /// a document that both lacks a field and carries a foreign one is always refused with the same code.
    static func exactly(_ fields: Set<String>, _ reader: FieldReader, among optional: Set<String>, at message: String)
        throws
    {
        for field in optional.sorted() where reader.has(field) != fields.contains(field) {
            throw ProtocolError(
                fields.contains(field) ? .missingField : .unknownField, at: "\(message).\(field)",
                "not a field of this kind")
        }
    }

    /// A machine reason: 1–64 bytes of lower-case ASCII letters, digits and underscores, starting with a letter.
    static func code(_ reader: FieldReader, _ key: String, at message: String) throws -> String {
        let text = try reader.string(key, maximumBytes: 64)
        guard CanonicalJSON.isValidKey(text) else {
            throw ProtocolError(.invalidValue, at: "\(message).\(key)", "a reason code is lower-case ASCII")
        }
        return text
    }
}

/// `POST /v2/operations`: writer links, then signed operations, each as exact canonical bytes.
public struct SubmissionRequest: CanonicalMessage, Hashable {
    public static let messageName = "submission"

    public let links: [Data]
    public let operations: [Data]

    public init(links: [Data], operations: [Data]) {
        self.links = links
        self.operations = operations
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["links", "operations"])
        links = try TransportStatements.decode(reader, "links", at: Self.messageName)
        operations = try TransportStatements.decode(reader, "operations", at: Self.messageName)
    }

    public var canonical: CanonicalValue {
        .object([
            "links": TransportStatements.encode(links), "operations": TransportStatements.encode(operations),
        ])
    }
}

/// Core's answer for one operation, in a submission or a decision lookup.
public enum StatementReply: CanonicalMessage, Hashable {
    /// A signed receipt: the only proof of a decision.
    case receipt(Data)
    /// A signed, non-final dependency wait.
    case waiting(Data)
    /// Core holds no decision for the operation (a lookup answer).
    case unknown
    /// Core took nothing and decided nothing, for the stated reason code.
    case deferred(String)

    public static let messageName = "statement_reply"
    static let fields: Set<String> = ["reason", "statement"]

    public init(canonical value: CanonicalValue) throws {
        let (kind, reader) = try TransportStatements.kind(value, at: Self.messageName, optional: Self.fields)
        func exactly(_ fields: Set<String>) throws {
            try TransportStatements.exactly(fields, reader, among: Self.fields, at: Self.messageName)
        }
        switch kind {
        case "receipt", "waiting":
            try exactly(["statement"])
            let bytes = try reader.bytes("statement", maximumCount: TransportStatements.maximumBytes)
            self = kind == "receipt" ? .receipt(bytes) : .waiting(bytes)
        case "unknown":
            try exactly([])
            self = .unknown
        case "deferred":
            try exactly(["reason"])
            self = .deferred(try TransportStatements.code(reader, "reason", at: Self.messageName))
        default:
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).kind", "unknown reply kind")
        }
    }

    public var canonical: CanonicalValue {
        switch self {
        case .receipt(let bytes): .object(["kind": .string("receipt"), "statement": .bytes(bytes)])
        case .waiting(let bytes): .object(["kind": .string("waiting"), "statement": .bytes(bytes)])
        case .unknown: .object(["kind": .string("unknown")])
        case .deferred(let reason): .object(["kind": .string("deferred"), "reason": .string(reason)])
        }
    }
}

/// The answer to `POST /v2/operations`: one reply per submitted operation, in order.
public struct SubmissionResponse: CanonicalMessage, Hashable {
    public static let messageName = "submission_response"

    public let replies: [StatementReply]

    public init(replies: [StatementReply]) {
        self.replies = replies
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["replies"])
        replies = try reader.array("replies", maximumCount: TransportStatements.maximumCount).map {
            try StatementReply(canonical: $0)
        }
    }

    public var canonical: CanonicalValue { .object(["replies": .array(replies.map(\.canonical))]) }
}

/// `POST /v2/receipts/lookup`: a decision by operation identity and digest, or a final non-application proof.
public enum LookupRequest: CanonicalMessage, Hashable {
    /// The decision for an operation, recovered without its content.
    case decision(operation: OperationID, digest: Digest256)
    /// A §3.4 proof request, as the canonical bytes of a `final_non_application_lookup`.
    case finalNonApplication(Data)

    public static let messageName = "lookup"
    static let fields: Set<String> = ["digest", "lookup", "operation"]

    public init(canonical value: CanonicalValue) throws {
        let (kind, reader) = try TransportStatements.kind(value, at: Self.messageName, optional: Self.fields)
        switch kind {
        case "decision":
            try TransportStatements.exactly(["digest", "operation"], reader, among: Self.fields, at: Self.messageName)
            self = .decision(
                operation: try reader.id("operation", as: OperationID.self), digest: try reader.digest("digest"))
        case "final_non_application":
            try TransportStatements.exactly(["lookup"], reader, among: Self.fields, at: Self.messageName)
            self = .finalNonApplication(try reader.bytes("lookup", maximumCount: TransportStatements.maximumBytes))
        default:
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).kind", "unknown lookup kind")
        }
    }

    public var canonical: CanonicalValue {
        switch self {
        case .decision(let operation, let digest):
            .object(["digest": .digest(digest), "kind": .string("decision"), "operation": .id(operation)])
        case .finalNonApplication(let bytes):
            .object(["kind": .string("final_non_application"), "lookup": .bytes(bytes)])
        }
    }
}

/// The answer to a final non-application lookup.
public enum FinalNonApplicationAnswer: CanonicalMessage, Hashable {
    /// A signed `final_non_application` proof.
    case proof(Data)
    /// A signed receipt for the held delete instead: Core decided it.
    case decided(Data)
    /// Neither can be given now, for the stated reason. The requester's hold stays.
    case unavailable(String)

    public static let messageName = "final_non_application_answer"
    static let fields: Set<String> = ["reason", "statement"]

    public init(canonical value: CanonicalValue) throws {
        let (kind, reader) = try TransportStatements.kind(value, at: Self.messageName, optional: Self.fields)
        func exactly(_ fields: Set<String>) throws {
            try TransportStatements.exactly(fields, reader, among: Self.fields, at: Self.messageName)
        }
        switch kind {
        case "proof", "decided":
            try exactly(["statement"])
            let bytes = try reader.bytes("statement", maximumCount: TransportStatements.maximumBytes)
            self = kind == "proof" ? .proof(bytes) : .decided(bytes)
        case "unavailable":
            try exactly(["reason"])
            self = .unavailable(try reader.string("reason", maximumBytes: 256))
        default:
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).kind", "unknown answer kind")
        }
    }

    public var canonical: CanonicalValue {
        switch self {
        case .proof(let bytes): .object(["kind": .string("proof"), "statement": .bytes(bytes)])
        case .decided(let bytes): .object(["kind": .string("decided"), "statement": .bytes(bytes)])
        case .unavailable(let reason): .object(["kind": .string("unavailable"), "reason": .string(reason)])
        }
    }
}

/// The answer to `GET /v2/changes`.
public enum ChangesAnswer: CanonicalMessage, Hashable {
    /// A signed change batch.
    case batch(Data)
    /// The cursor or epoch can no longer be continued: recover from a snapshot.
    case snapshotRequired

    public static let messageName = "changes_answer"

    public init(canonical value: CanonicalValue) throws {
        let (kind, reader) = try TransportStatements.kind(value, at: Self.messageName, optional: ["batch"])
        switch kind {
        case "batch":
            try TransportStatements.exactly(["batch"], reader, among: ["batch"], at: Self.messageName)
            self = .batch(try reader.bytes("batch", maximumCount: TransportStatements.maximumBytes))
        case "snapshot_required":
            try TransportStatements.exactly([], reader, among: ["batch"], at: Self.messageName)
            self = .snapshotRequired
        default:
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).kind", "unknown answer kind")
        }
    }

    public var canonical: CanonicalValue {
        switch self {
        case .batch(let bytes): .object(["batch": .bytes(bytes), "kind": .string("batch")])
        case .snapshotRequired: .object(["kind": .string("snapshot_required")])
        }
    }
}

/// The answer to `GET /v2/snapshot/chunks`.
public enum SnapshotAnswer: CanonicalMessage, Hashable {
    /// A signed snapshot page, in the change-batch form.
    case page(Data)
    /// The requested cut is no longer served: start again from a new cut.
    case cutUnavailable

    public static let messageName = "snapshot_answer"

    public init(canonical value: CanonicalValue) throws {
        let (kind, reader) = try TransportStatements.kind(value, at: Self.messageName, optional: ["page"])
        switch kind {
        case "page":
            try TransportStatements.exactly(["page"], reader, among: ["page"], at: Self.messageName)
            self = .page(try reader.bytes("page", maximumCount: TransportStatements.maximumBytes))
        case "cut_unavailable":
            try TransportStatements.exactly([], reader, among: ["page"], at: Self.messageName)
            self = .cutUnavailable
        default:
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).kind", "unknown answer kind")
        }
    }

    public var canonical: CanonicalValue {
        switch self {
        case .page(let bytes): .object(["kind": .string("page"), "page": .bytes(bytes)])
        case .cutUnavailable: .object(["kind": .string("cut_unavailable")])
        }
    }
}

/// `POST /v2/checkpoints`: the position through which the reporting installation durably installed `scope` in
/// `epoch`.
public struct CheckpointReport: CanonicalMessage, Hashable {
    public static let messageName = "checkpoint_report"

    public let scope: String
    public let epoch: RecoveryEpoch
    public let position: LogPosition

    public init(scope: String, epoch: RecoveryEpoch, position: LogPosition) throws {
        guard !scope.isEmpty, scope.utf8.count <= 64 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).scope", "1–64 bytes")
        }
        self.scope = scope
        self.epoch = epoch
        self.position = position
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["epoch", "position", "scope"])
        try self.init(
            scope: try reader.string("scope", maximumBytes: 64), epoch: try reader.id("epoch", as: RecoveryEpoch.self),
            position: try reader.position("position"))
    }

    public var canonical: CanonicalValue {
        .object(["epoch": .id(epoch), "position": .position(position), "scope": .string(scope)])
    }
}

/// `GET /v2/health`: Core's redacted readiness, and the requester's own last checkpoint report, so it can tell its
/// lag. It names no other installation and holds no owner content.
public struct HealthDocument: CanonicalMessage, Hashable {
    public static let messageName = "health"

    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let headPosition: LogPosition
    /// Capability readiness by name, each `ready`, `degraded` or `unavailable`.
    public let readiness: [String: String]
    /// The requester's last report, when it made one.
    public let checkpoint: (epoch: RecoveryEpoch, position: LogPosition)?

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, headPosition: LogPosition, readiness: [String: String],
        checkpoint: (epoch: RecoveryEpoch, position: LogPosition)?
    ) throws {
        guard
            readiness.allSatisfy({
                CanonicalJSON.isValidKey($0.key) && ["degraded", "ready", "unavailable"].contains($0.value)
            })
        else { throw ProtocolError(.invalidValue, at: "\(Self.messageName).readiness", "unknown readiness state") }
        self.dataset = dataset
        self.epoch = epoch
        self.headPosition = headPosition
        self.readiness = readiness
        self.checkpoint = checkpoint
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName, required: ["dataset", "epoch", "head_position", "readiness"],
            optional: ["checkpoint"])
        guard case .object(let states) = try reader.object("readiness") else {
            throw ProtocolError(.wrongType, at: "\(Self.messageName).readiness", "an object")
        }
        var readiness = [String: String]()
        for (name, state) in states {
            guard case .string(let text) = state else {
                throw ProtocolError(.wrongType, at: "\(Self.messageName).readiness.\(name)", "a string")
            }
            readiness[name] = text
        }
        var checkpoint: (RecoveryEpoch, LogPosition)?
        if reader.has("checkpoint") {
            let report = try FieldReader(
                try reader.object("checkpoint"), at: "\(Self.messageName).checkpoint", required: ["epoch", "position"])
            checkpoint = (try report.id("epoch", as: RecoveryEpoch.self), try report.position("position"))
        }
        try self.init(
            dataset: try reader.id("dataset", as: DatasetID.self),
            epoch: try reader.id("epoch", as: RecoveryEpoch.self),
            headPosition: try reader.position("head_position"), readiness: readiness, checkpoint: checkpoint)
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("dataset", .id(dataset))
        builder.set("epoch", .id(epoch))
        builder.set("head_position", .position(headPosition))
        builder.set("readiness", .object(readiness.mapValues { .string($0) }))
        if let checkpoint {
            builder.set(
                "checkpoint", .object(["epoch": .id(checkpoint.epoch), "position": .position(checkpoint.position)]))
        }
        return builder.object
    }

    public static func == (lhs: HealthDocument, rhs: HealthDocument) -> Bool { lhs.canonical == rhs.canonical }

    public func hash(into hasher: inout Hasher) { hasher.combine(canonical) }
}

/// What a caller may do after a refusal.
public enum RetryDirection: String, Hashable, Sendable, CaseIterable {
    /// Repeating the same request cannot succeed: it is malformed, too large or not supported.
    case never
    /// Retry the same request later, after the `Retry-After` interval when one is given.
    case later
    /// Refresh trust and capabilities first, then continue from what they say (for example from a snapshot).
    case afterRefresh = "after_refresh"
    /// The credential or client certificate was not accepted: check enrollment or renew the certificate first.
    case afterReauthentication = "after_reauthentication"
    /// The caller is not permitted, or no longer a member: stop until the owner acts.
    case stop

    /// The direction for a refusal with `code`.
    public static func `for`(_ code: ProtocolErrorCode) -> RetryDirection {
        switch code.httpStatus {
        case 401: .afterReauthentication
        case 403: .stop
        case 409: .afterRefresh
        case 429, 503, 507: .later
        default: .never
        }
    }
}

/// Every refusal on `/v2`: a stable code, a safe explanation and what the caller may do next.
public struct TransportErrorDocument: CanonicalMessage, Hashable {
    public static let messageName = "error"

    public let code: ProtocolErrorCode
    public let detail: String
    public let retry: RetryDirection

    public init(code: ProtocolErrorCode, detail: String, retry: RetryDirection? = nil) {
        self.code = code
        // Details are short, safe explanations; anything longer is cut at a character boundary.
        var text = detail
        while text.utf8.count > 512 { text.removeLast() }
        self.detail = text
        self.retry = retry ?? .for(code)
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["code", "detail", "retry"])
        self.init(
            code: try reader.enumeration("code", as: ProtocolErrorCode.self),
            detail: try reader.string("detail", maximumBytes: 512, allowEmpty: true),
            retry: try reader.enumeration("retry", as: RetryDirection.self))
    }

    public var canonical: CanonicalValue {
        .object(["code": .string(code.rawValue), "detail": .string(detail), "retry": .string(retry.rawValue)])
    }
}
