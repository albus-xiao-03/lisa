// The signed operation: one owner intent with its writer position, causal context and typed payload
// (R2 plan §3.2, §3.3).

import Foundation
import LisaCrypto

/// A causal dependency on another operation, bound to its body digest.
public struct DependencyReference: Hashable, Sendable {
    public let operation: OperationID
    public let digest: Digest256

    public init(operation: OperationID, digest: Digest256) {
        self.operation = operation
        self.digest = digest
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["digest", "operation"])
        operation = try reader.id("operation", as: OperationID.self)
        digest = try reader.digest("digest")
    }

    var canonical: CanonicalValue { .object(["digest": .digest(digest), "operation": .id(operation)]) }
}

/// The versions of one field that the writer observed: the maximal operations that last set it. An operation
/// supersedes only what it observed.
public struct ObservedField: Hashable, Sendable {
    public let field: String
    public let versions: [OperationID]

    public init(field: String, versions: [OperationID]) throws {
        guard CanonicalJSON.isValidKey(field) else {
            throw ProtocolError(.invalidValue, at: "observed.field", "a field name is a lower-case ASCII key")
        }
        let sorted = versions.sorted()
        guard Set(sorted).count == sorted.count, sorted.count <= 64 else {
            throw ProtocolError(.invalidValue, at: "observed.versions", "at most 64 distinct versions")
        }
        self.field = field
        self.versions = sorted
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["field", "versions"])
        let field = try reader.string("field", maximumBytes: 64)
        let elements = try reader.array("versions", maximumCount: 64)
        var versions = [OperationID]()
        for (index, element) in elements.enumerated() {
            guard case .string(let text) = element else {
                throw ProtocolError(.wrongType, at: "\(path).versions[\(index)]", "expected an operation id")
            }
            let version = try OperationID(text: text)
            if let last = versions.last, !(last < version) {
                throw ProtocolError(.invalidValue, at: "\(path).versions", "versions must be sorted without repeats")
            }
            versions.append(version)
        }
        try self.init(field: field, versions: versions)
    }

    var canonical: CanonicalValue {
        .object(["field": .string(field), "versions": .array(versions.map { .id($0) })])
    }
}

/// The recovery head a writer observed, bound as context.
public struct RecoveryHeadReference: Hashable, Sendable {
    public let epoch: RecoveryEpoch
    /// The head's confirmation sequence; 0 before any recovery.
    public let confirmation: Int64

    public init(epoch: RecoveryEpoch, confirmation: Int64) {
        self.epoch = epoch
        self.confirmation = confirmation
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["confirmation", "epoch"])
        epoch = try reader.id("epoch", as: RecoveryEpoch.self)
        confirmation = try reader.integer("confirmation", in: 0...CanonicalValue.maximumIntegerMagnitude)
    }

    var canonical: CanonicalValue { .object(["confirmation": .integer(confirmation), "epoch": .id(epoch)]) }
}

/// The signed body of an operation.
public struct OperationBody: SignedBody, Hashable {
    public static let messageName = "operation"
    public static let purpose = SigningPurpose.operation

    public let dataset: DatasetID
    public let dot: Dot
    public let operationID: OperationID
    public let type: OperationType
    public let entityID: EntityReference
    public let payload: CanonicalValue
    public let payloadDigest: Digest256
    public let dependencies: [DependencyReference]
    public let observed: [ObservedField]
    public let policyVersion: Int64
    /// UTC milliseconds, for audit only; never an ordering authority.
    public let auditMilliseconds: Int64
    public let signerKeyID: KeyID
    public let recoveryHead: RecoveryHeadReference

    /// Builds a body, computing the payload digest and validating everything a receiver will check.
    public init(
        dataset: DatasetID, dot: Dot, operationID: OperationID, type: OperationType, entityID: EntityReference,
        payload: CanonicalValue, dependencies: [DependencyReference], observed: [ObservedField], policyVersion: Int64,
        auditMilliseconds: Int64, signerKeyID: KeyID, recoveryHead: RecoveryHeadReference,
        limits: ProtocolLimits = .standard, catalog: OperationCatalog = .schema1
    ) throws {
        self.dataset = dataset
        self.dot = dot
        self.operationID = operationID
        self.type = type
        self.entityID = entityID
        self.payload = payload
        payloadDigest = Self.digest(ofPayload: payload)
        self.dependencies = dependencies.sorted { $0.operation < $1.operation }
        self.observed = observed.sorted { CanonicalJSON.precedes($0.field, $1.field) }
        self.policyVersion = policyVersion
        self.auditMilliseconds = auditMilliseconds
        self.signerKeyID = signerKeyID
        self.recoveryHead = recoveryHead
        try validate(limits: limits, catalog: catalog)
    }

    public init(canonical value: CanonicalValue) throws {
        try self.init(canonical: value, limits: .standard, catalog: .schema1)
    }

    public init(canonical value: CanonicalValue, limits: ProtocolLimits, catalog: OperationCatalog) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "audit_ms", "dataset", "dependencies", "entity_id", "entity_type", "incarnation", "key_id", "observed",
                "operation_id", "origin", "payload", "payload_digest", "policy", "protocol", "recovery_head", "schema",
                "sequence", "verb",
            ])
        guard try reader.integer("protocol", in: 0...1000) == ProtocolVersions.protocolVersion else {
            throw ProtocolError(.unsupportedProtocol, at: "operation.protocol", "this build speaks protocol 2")
        }
        guard try reader.integer("schema", in: 0...1000) == catalog.schema else {
            throw ProtocolError(.unsupportedSchema, at: "operation.schema", "unknown operation schema")
        }
        dataset = try reader.id("dataset", as: DatasetID.self)
        dot = try Dot(
            origin: reader.id("origin", as: InstallationID.self),
            incarnation: reader.id("incarnation", as: IncarnationID.self),
            sequence: reader.integer("sequence", in: 1...CanonicalValue.maximumIntegerMagnitude))
        operationID = try reader.id("operation_id", as: OperationID.self)
        type = try OperationType(
            reader.enumeration("entity_type", as: SyncEntityType.self), reader.enumeration("verb", as: SyncVerb.self))
        entityID = try reader.entity("entity_id")
        payload = try reader.object("payload")
        payloadDigest = try reader.digest("payload_digest")
        dependencies = try reader.array("dependencies", maximumCount: limits.maximumImmediateDependencies)
            .enumerated().map { try DependencyReference(canonical: $1, at: "operation.dependencies[\($0)]") }
        observed = try reader.array("observed", maximumCount: 64)
            .enumerated().map { try ObservedField(canonical: $1, at: "operation.observed[\($0)]") }
        policyVersion = try reader.integer("policy", in: 0...CanonicalValue.maximumIntegerMagnitude)
        auditMilliseconds = try reader.instant("audit_ms")
        signerKeyID = try reader.keyID("key_id")
        recoveryHead = try RecoveryHeadReference(
            canonical: reader.object("recovery_head"), at: "operation.recovery_head")
        // Arrays must already be in canonical order: a reordered array would be a different signed body.
        guard zip(dependencies, dependencies.dropFirst()).allSatisfy({ $0.operation < $1.operation }) else {
            throw ProtocolError(.invalidValue, at: "operation.dependencies", "sorted by operation, without repeats")
        }
        guard zip(observed, observed.dropFirst()).allSatisfy({ CanonicalJSON.precedes($0.field, $1.field) }) else {
            throw ProtocolError(.invalidValue, at: "operation.observed", "sorted by field, without repeats")
        }
        guard Self.digest(ofPayload: payload).matches(payloadDigest) else {
            throw ProtocolError(.digestMismatch, at: "operation.payload_digest", "does not match the payload")
        }
        try validate(limits: limits, catalog: catalog)
    }

    private func validate(limits: ProtocolLimits, catalog: OperationCatalog) throws {
        guard CanonicalJSON.encode(payload).count <= limits.maximumOperationPayloadBytes else {
            throw ProtocolError(.limitExceeded, at: "operation.payload", "the payload exceeds its byte limit")
        }
        guard dependencies.count <= limits.maximumImmediateDependencies else {
            throw ProtocolError(.limitExceeded, at: "operation.dependencies", "too many immediate dependencies")
        }
        guard Set(dependencies.map(\.operation)).count == dependencies.count,
            !dependencies.contains(where: { $0.operation == operationID })
        else {
            throw ProtocolError(.invalidValue, at: "operation.dependencies", "repeated or self dependency")
        }
        guard Set(observed.map(\.field)).count == observed.count else {
            throw ProtocolError(.invalidValue, at: "operation.observed", "a field is listed twice")
        }
        try catalog.validate(payload, for: type)
        if type.entity == .preference {
            guard case .object(let fields) = payload, fields["key"] == .string(entityID.rawValue) else {
                throw ProtocolError(
                    .bindingMismatch, at: "operation.entity_id", "a preference is identified by its key")
            }
        }
    }

    /// The payload digest: SHA-256 over the canonical payload, domain-separated.
    public static func digest(ofPayload payload: CanonicalValue) -> Digest256 {
        Digest256.of(CanonicalJSON.encode(payload), purpose: .payload)
    }

    /// The replay identity of this operation, independent of its randomized signature bytes.
    public var digest: Digest256 { Digest256.of(canonicalBytes, purpose: .operationBody) }

    public var canonical: CanonicalValue {
        .object([
            "audit_ms": .integer(auditMilliseconds),
            "dataset": .id(dataset),
            "dependencies": .array(dependencies.map(\.canonical)),
            "entity_id": .string(entityID.rawValue),
            "entity_type": .string(type.entity.rawValue),
            "incarnation": .id(dot.incarnation),
            "key_id": .keyID(signerKeyID),
            "observed": .array(observed.map(\.canonical)),
            "operation_id": .id(operationID),
            "origin": .id(dot.origin),
            "payload": payload,
            "payload_digest": .digest(payloadDigest),
            "policy": .integer(policyVersion),
            "protocol": .integer(ProtocolVersions.protocolVersion),
            "recovery_head": recoveryHead.canonical,
            "schema": .integer(ProtocolVersions.operationSchema),
            "sequence": .integer(dot.sequence),
            "verb": .string(type.verb.rawValue),
        ])
    }
}

/// An operation as transmitted and stored: the original signed bytes are never re-signed.
public typealias SignedOperation = SignedMessage<OperationBody>

/// A new writer incarnation's signed link to its predecessor, sent ahead of its first operation and signed with the
/// installation signing key the roster authorizes.
public struct WriterLink: SignedBody, Hashable {
    public static let messageName = "writer_link"
    public static let purpose = SigningPurpose.writerLink

    public let dataset: DatasetID
    public let installation: InstallationID
    public let incarnation: IncarnationID
    /// The installation's latest earlier writer that committed an operation, and its last durable sequence; absent
    /// when no earlier writer did. A writer that committed nothing is never named, since its link was never signed.
    public let predecessor: IncarnationID?
    public let predecessorLastSequence: Int64?
    public let startedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, installation: InstallationID, incarnation: IncarnationID, predecessor: IncarnationID?,
        predecessorLastSequence: Int64?, startedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard (predecessor == nil) == (predecessorLastSequence == nil), predecessor != incarnation else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "a predecessor needs its last sequence")
        }
        self.dataset = dataset
        self.installation = installation
        self.incarnation = incarnation
        self.predecessor = predecessor
        self.predecessorLastSequence = predecessorLastSequence
        self.startedMilliseconds = startedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: ["dataset", "incarnation", "installation", "key_id", "started_ms"],
            optional: ["predecessor", "predecessor_last_sequence"])
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self),
            installation: reader.id("installation", as: InstallationID.self),
            incarnation: reader.id("incarnation", as: IncarnationID.self),
            predecessor: reader.optionalID("predecessor", as: IncarnationID.self),
            predecessorLastSequence: reader.optionalInteger(
                "predecessor_last_sequence", in: 0...CanonicalValue.maximumIntegerMagnitude),
            startedMilliseconds: reader.instant("started_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("dataset", .id(dataset))
        builder.set("incarnation", .id(incarnation))
        builder.set("installation", .id(installation))
        builder.set("key_id", .keyID(signerKeyID))
        builder.setIfPresent("predecessor", predecessor.map { .id($0) })
        builder.setIfPresent("predecessor_last_sequence", predecessorLastSequence.map { .integer($0) })
        builder.set("started_ms", .integer(startedMilliseconds))
        return builder.object
    }
}
