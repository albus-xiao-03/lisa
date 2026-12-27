// Legacy children (R2 plan §5.2, O-4): the schema-1 changes Core's converter derives from one frozen v1 request, its
// parent, and Core's signed decision on each. A legacy child replaces §3.2's random identity and current context
// with a versioned deterministic body that nobody signs. Its identity comes from the parent, the route and the
// child's ordinal, never from path, clock or present state: a synthetic legacy origin per dataset, an incarnation
// per parent and the ordinal as sequence. So converting the same request again, after a restore lost the first
// conversion, gives the same bytes under the same identity. What the present state determines (the versions a child
// supersedes, the terminals a reopen names, the additions a tag removal names, the time a capture is saved) is the
// child's resolution, which Core's separate signed decision binds together with the child's digest, the head the
// decision takes, the decision time and Core's current key.

import Foundation
import LisaCrypto

/// A frozen v1 request's key at Core: its caller's scope (the owner or a legacy device) and its request ID.
public struct LegacyParentKey: Hashable, Sendable {
    public let scope: String
    public let requestID: String

    /// - Throws: a ``ProtocolError`` unless the scope is 1–256 printable ASCII bytes and the request ID is what v1
    ///   accepts: 8–128 ASCII letters, digits, `.`, `_`, `:` or `-`.
    public init(scope: String, requestID: String) throws {
        let scopeBytes = Array(scope.utf8)
        guard (1...256).contains(scopeBytes.count), scopeBytes.allSatisfy({ $0 >= 0x21 && $0 <= 0x7E }) else {
            throw ProtocolError(.invalidValue, at: "legacy.scope", "a scope is 1–256 printable ASCII bytes")
        }
        let requestBytes = Array(requestID.utf8)
        guard (8...128).contains(requestBytes.count), requestBytes.allSatisfy(Self.isRequestIDByte) else {
            throw ProtocolError(
                .invalidValue, at: "legacy.request_id", "a request ID is 8–128 ASCII letters, digits or . _ : -")
        }
        self.scope = scope
        self.requestID = requestID
    }

    /// The digest that names the parent within `dataset`. Every child names its parent by it, never by its scope.
    public func digest(dataset: DatasetID) -> Digest256 {
        LegacyDerivation.digest(.legacyParent, [dataset.bytes, Data(scope.utf8), Data(requestID.utf8)])
    }

    private static func isRequestIDByte(_ byte: UInt8) -> Bool {
        (byte >= 0x30 && byte <= 0x39) || (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A)
            || byte == 0x2E || byte == 0x5F || byte == 0x3A || byte == 0x2D
    }
}

/// The derivations of legacy identities: SHA-256 under each derivation's own purpose label over its parts, each part
/// preceded by its length as an unsigned 64-bit big-endian integer, so no two lists of parts give the same input.
/// Identifiers are the digest's first 16 bytes.
public enum LegacyDerivation {
    /// The dataset's synthetic legacy origin: one per dataset, never a roster member, so no device can submit work
    /// under it.
    public static func origin(dataset: DatasetID) -> InstallationID {
        identifier(digest(.legacyOrigin, [dataset.bytes]))
    }

    /// The writer incarnation of one parent's children.
    public static func incarnation(parent: Digest256) -> IncarnationID {
        identifier(digest(.legacyIncarnation, [parent.bytes]))
    }

    /// The operation identity of the child with `ordinal` (from 1) of `route` in `parent`.
    public static func operation(parent: Digest256, route: String, ordinal: Int64) -> OperationID {
        identifier(digest(.legacyOperation, [parent.bytes, Data(route.utf8), bigEndian(UInt64(bitPattern: ordinal))]))
    }

    /// The identity of the item that the child with `ordinal` of `route` in `parent` creates: a lower-case UUID of
    /// RFC 9562's version 8, R1's form, so frozen v1 clients read it as any other identifier.
    public static func entity(parent: Digest256, route: String, ordinal: Int64) -> EntityReference {
        let hash = digest(.legacyEntity, [parent.bytes, Data(route.utf8), bigEndian(UInt64(bitPattern: ordinal))])
        var bytes = Array(hash.bytes.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x80
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let digits = Array("0123456789abcdef".utf8)
        var text = [UInt8]()
        for (index, byte) in bytes.enumerated() {
            if [4, 6, 8, 10].contains(index) { text.append(0x2D) }
            text.append(digits[Int(byte >> 4)])
            text.append(digits[Int(byte & 0x0F)])
        }
        // 36 lower-case hexadecimal digits and hyphens: always a valid entity reference.
        return try! EntityReference(String(decoding: text, as: UTF8.self))
    }

    static func digest(_ purpose: SigningPurpose, _ parts: [Data]) -> Digest256 {
        var body = Data()
        for part in parts {
            body.append(bigEndian(UInt64(part.count)))
            body.append(part)
        }
        return Digest256.of(body, purpose: purpose)
    }

    private static func identifier<Kind>(_ digest: Digest256) -> SyncID<Kind> {
        try! SyncID(bytes: Data(digest.bytes.prefix(16)))
    }

    private static func bigEndian(_ number: UInt64) -> Data {
        Data((0..<8).reversed().map { UInt8(truncatingIfNeeded: number >> ($0 * 8)) })
    }
}

/// The deterministic body of one legacy child. Only what the request determines is in it; nobody signs it, and its
/// digest is its replay identity.
public struct LegacyChildBody: CanonicalMessage, Hashable {
    public static let messageName = "legacy_child"
    /// The version of the converter's body format.
    public static let converterVersion: Int64 = 1
    /// The fixed audit time of every legacy child: 0, for an unknown time, since the body carries no clock.
    public static let auditSentinel: Int64 = 0
    /// The frozen policy version legacy children are written under.
    public static let frozenPolicy: Int64 = 1

    public let dataset: DatasetID
    /// The digest of the parent's key (``LegacyParentKey/digest(dataset:)``).
    public let parent: Digest256
    /// The frozen route's discriminator: a lower-case ASCII key.
    public let route: String
    /// The dataset's legacy origin, the parent's incarnation and the child's ordinal.
    public let dot: Dot
    public let operationID: OperationID
    public let type: OperationType
    public let entityID: EntityReference
    /// What the request determines; the resolution adds what the present state determines.
    public let payload: CanonicalValue
    public let payloadDigest: Digest256
    /// The previous child of the same parent; absent exactly for the first. The parent's changes form one chain.
    public let predecessor: DependencyReference?
    /// The revision of the record that the request expected, when it named one.
    public let precondition: Int64?

    /// Builds the body of the child with `ordinal` (from 1) of `route` in `parent`, deriving its identity.
    ///
    /// - Throws: a ``ProtocolError`` for a route that is not a lower-case ASCII key, an ordinal below 1, a
    ///   predecessor present for the first child or absent for a later one, a type outside the catalog or a conflict
    ///   resolution (a v1 request never sees a conflict), or a payload that is not an object within its byte limit.
    public init(
        dataset: DatasetID, parent: Digest256, route: String, ordinal: Int64, type: OperationType,
        entityID: EntityReference, payload: CanonicalValue, predecessor: DependencyReference?, precondition: Int64?,
        limits: ProtocolLimits = .standard, catalog: OperationCatalog = .schema1
    ) throws {
        guard CanonicalJSON.isValidKey(route) else {
            throw ProtocolError(.invalidValue, at: "legacy_child.route", "a route is a lower-case ASCII key")
        }
        guard ordinal >= 1, (ordinal == 1) == (predecessor == nil) else {
            throw ProtocolError(
                .invalidValue, at: "legacy_child.predecessor", "every child but the first names its predecessor")
        }
        guard catalog.contains(type), type.entity != .conflict else {
            throw ProtocolError(.invalidValue, at: "legacy_child.verb", "\(type) is not a legacy child's change")
        }
        guard case .object = payload else {
            throw ProtocolError(.wrongType, at: "legacy_child.payload", "expected an object")
        }
        guard CanonicalJSON.encode(payload).count <= limits.maximumOperationPayloadBytes else {
            throw ProtocolError(.limitExceeded, at: "legacy_child.payload", "the payload exceeds its byte limit")
        }
        if let precondition, !(0...CanonicalValue.maximumIntegerMagnitude).contains(precondition) {
            throw ProtocolError(.invalidValue, at: "legacy_child.precondition", "a revision is a non-negative integer")
        }
        self.dataset = dataset
        self.parent = parent
        self.route = route
        dot = try Dot(
            origin: LegacyDerivation.origin(dataset: dataset),
            incarnation: LegacyDerivation.incarnation(parent: parent), sequence: ordinal)
        operationID = LegacyDerivation.operation(parent: parent, route: route, ordinal: ordinal)
        self.type = type
        self.entityID = entityID
        self.payload = payload
        payloadDigest = OperationBody.digest(ofPayload: payload)
        self.predecessor = predecessor
        self.precondition = precondition
    }

    public init(canonical value: CanonicalValue) throws {
        try self.init(canonical: value, limits: .standard, catalog: .schema1)
    }

    /// Decodes a body and checks that its identity is the one its parent, route and ordinal derive.
    public init(canonical value: CanonicalValue, limits: ProtocolLimits, catalog: OperationCatalog) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "audit_ms", "converter", "dataset", "entity_id", "entity_type", "incarnation", "operation_id", "origin",
                "parent", "payload", "payload_digest", "policy", "protocol", "route", "schema", "sequence", "verb",
            ],
            optional: ["precondition", "predecessor"])
        guard try reader.integer("protocol", in: 0...1000) == ProtocolVersions.protocolVersion else {
            throw ProtocolError(.unsupportedProtocol, at: "legacy_child.protocol", "this build speaks protocol 2")
        }
        guard try reader.integer("schema", in: 0...1000) == catalog.schema else {
            throw ProtocolError(.unsupportedSchema, at: "legacy_child.schema", "unknown operation schema")
        }
        guard try reader.integer("converter", in: 0...1000) == Self.converterVersion else {
            throw ProtocolError(.unsupportedSchema, at: "legacy_child.converter", "unknown converter version")
        }
        guard try reader.integer("policy", in: 0...CanonicalValue.maximumIntegerMagnitude) == Self.frozenPolicy,
            try reader.instant("audit_ms") == Self.auditSentinel
        else {
            throw ProtocolError(.invalidValue, at: "legacy_child", "a legacy child has the frozen policy and no time")
        }
        var predecessor: DependencyReference?
        if reader.has("predecessor") {
            predecessor = try DependencyReference(
                canonical: reader.object("predecessor"), at: "legacy_child.predecessor")
        }
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), parent: reader.digest("parent"),
            route: reader.string("route", maximumBytes: 64),
            ordinal: reader.integer("sequence", in: 1...CanonicalValue.maximumIntegerMagnitude),
            type: OperationType(
                reader.enumeration("entity_type", as: SyncEntityType.self),
                reader.enumeration("verb", as: SyncVerb.self)),
            entityID: reader.entity("entity_id"), payload: reader.object("payload"), predecessor: predecessor,
            precondition: reader.optionalInteger("precondition", in: 0...CanonicalValue.maximumIntegerMagnitude),
            limits: limits, catalog: catalog)
        guard try reader.id("origin", as: InstallationID.self) == dot.origin,
            try reader.id("incarnation", as: IncarnationID.self) == dot.incarnation,
            try reader.id("operation_id", as: OperationID.self) == operationID
        else {
            throw ProtocolError(
                .bindingMismatch, at: "legacy_child", "the identity is not the one its parent, route and ordinal give")
        }
        guard try reader.digest("payload_digest").matches(payloadDigest) else {
            throw ProtocolError(.digestMismatch, at: "legacy_child.payload_digest", "does not match the payload")
        }
    }

    /// The child's replay identity.
    public var digest: Digest256 { Digest256.of(canonicalBytes, purpose: .legacyChild) }

    /// The payload members a resolution may carry, by type: only what the present state or the decision time
    /// determines. Nothing the owner wrote is among them, so a decision that outlives a deleted item holds none of
    /// its content.
    ///
    /// A v1 agenda action names only its record and what to do: the reminder's occurrence and a snooze's end, a
    /// proposal's review digest and every reviewed fact of a planning action (Core's plan, block, work and register)
    /// are Core's at the decision. The request determines a planning action's verb and a move's `change`, and a
    /// proposal decision's `revision`.
    public static let resolvableMembers: [OperationType: Set<String>] = {
        var members: [OperationType: Set<String>] = [
            OperationType(.task, .reopen): ["terminal"],
            OperationType(.idea, .removeTag): ["adds"],
            OperationType(.capture, .create): ["captured_ms"],
            OperationType(.reminder, .acknowledge): ["occurrence"],
            OperationType(.reminder, .dismiss): ["occurrence"],
            OperationType(.reminder, .snooze): ["occurrence", "until_ms"],
            OperationType(.proposal, .accept): ["digest"],
            OperationType(.proposal, .dismiss): ["digest"],
        ]
        for verb in [SyncVerb.accept, .adjust, .complete, .deferBlock, .lock, .reject] {
            members[OperationType(.planBlock, verb)] = [
                "inputs", "observed", "original", "plan", "planning_date", "segment", "work", "zone",
            ]
        }
        return members
    }()

    /// The payload the child's decision makes effective: the child's members and its resolution's, which never share
    /// a key. It must be a valid payload of the child's type, and a preference names its own key, as for any
    /// operation.
    ///
    /// - Throws: a ``ProtocolError`` when the resolution carries a member its type does not resolve or one the child
    ///   sets, or when the two together are not a valid payload.
    public func effectivePayload(
        with resolution: LegacyResolution, limits: ProtocolLimits = .standard, catalog: OperationCatalog = .schema1
    ) throws -> CanonicalValue {
        guard case .object(var fields) = payload, case .object(let resolved) = resolution.payload else {
            throw ProtocolError(.wrongType, at: "legacy_child.payload", "expected objects")
        }
        let resolvable = Self.resolvableMembers[type] ?? []
        for (key, value) in resolved {
            guard resolvable.contains(key) else {
                throw ProtocolError(
                    .bindingMismatch, at: "legacy_decision.resolution", "the resolution carries a member it cannot")
            }
            guard fields.updateValue(value, forKey: key) == nil else {
                throw ProtocolError(
                    .bindingMismatch, at: "legacy_decision.resolution", "the child already sets a member it resolves")
            }
        }
        let effective = CanonicalValue.object(fields)
        guard CanonicalJSON.encode(effective).count <= limits.maximumOperationPayloadBytes else {
            throw ProtocolError(.limitExceeded, at: "legacy_child.payload", "the payload exceeds its byte limit")
        }
        try catalog.validate(effective, for: type)
        if type.entity == .preference, fields["key"] != .string(entityID.rawValue) {
            throw ProtocolError(.bindingMismatch, at: "legacy_child.entity_id", "a preference is identified by its key")
        }
        return effective
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("audit_ms", .integer(Self.auditSentinel))
        builder.set("converter", .integer(Self.converterVersion))
        builder.set("dataset", .id(dataset))
        builder.set("entity_id", .string(entityID.rawValue))
        builder.set("entity_type", .string(type.entity.rawValue))
        builder.set("incarnation", .id(dot.incarnation))
        builder.set("operation_id", .id(operationID))
        builder.set("origin", .id(dot.origin))
        builder.set("parent", .digest(parent))
        builder.set("payload", payload)
        builder.set("payload_digest", .digest(payloadDigest))
        builder.set("policy", .integer(Self.frozenPolicy))
        builder.setIfPresent("precondition", precondition.map { .integer($0) })
        builder.setIfPresent("predecessor", predecessor?.canonical)
        builder.set("protocol", .integer(ProtocolVersions.protocolVersion))
        builder.set("route", .string(route))
        builder.set("schema", .integer(ProtocolVersions.operationSchema))
        builder.set("sequence", .integer(dot.sequence))
        builder.set("verb", .string(type.verb.rawValue))
        return builder.object
    }
}

/// What the present state determined for one legacy child, which Core's decision binds: the versions of each field
/// the child supersedes, and the payload members that depend on state or time.
public struct LegacyResolution: Hashable, Sendable {
    public let observed: [ObservedField]
    /// An object whose members the child's own payload does not set.
    public let payload: CanonicalValue

    public init(observed: [ObservedField] = [], payload: CanonicalValue = .object([:])) throws {
        guard case .object = payload else {
            throw ProtocolError(.wrongType, at: "resolution.payload", "expected an object")
        }
        let sorted = observed.sorted { CanonicalJSON.precedes($0.field, $1.field) }
        guard sorted.count <= 64, Set(sorted.map(\.field)).count == sorted.count else {
            throw ProtocolError(.invalidValue, at: "resolution.observed", "at most 64 fields, each listed once")
        }
        self.observed = sorted
        self.payload = payload
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["observed", "payload"])
        let observed = try reader.array("observed", maximumCount: 64)
            .enumerated().map { try ObservedField(canonical: $1, at: "\(path).observed[\($0)]") }
        guard zip(observed, observed.dropFirst()).allSatisfy({ CanonicalJSON.precedes($0.field, $1.field) }) else {
            throw ProtocolError(.invalidValue, at: "\(path).observed", "sorted by field, without repeats")
        }
        try self.init(observed: observed, payload: reader.object("payload"))
    }

    var canonical: CanonicalValue { .object(["observed": .array(observed.map(\.canonical)), "payload": payload]) }
}

/// Core's signed decision on a legacy child. It binds the dataset, the recovery epoch, the child's identity and
/// digest, the outcome, the position the decision takes, the child's resolution, the decision time and Core's
/// current key.
public struct LegacyDecisionBody: SignedBody, Hashable {
    public static let messageName = "legacy_decision"
    public static let purpose = SigningPurpose.legacyDecision

    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let operationID: OperationID
    public let childDigest: Digest256
    public let outcome: DecisionOutcome
    public let position: LogPosition
    /// Conflict records created by an `accepted_with_conflict` decision.
    public let conflicts: [EntityReference]
    /// Present exactly when the outcome is `rejected`.
    public let rejection: RejectionReason?
    public let resolution: LegacyResolution
    public let issuedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, operationID: OperationID, childDigest: Digest256,
        outcome: DecisionOutcome, position: LogPosition, conflicts: [EntityReference] = [],
        rejection: RejectionReason? = nil, resolution: LegacyResolution, issuedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard (outcome == .rejected) == (rejection != nil) else {
            throw ProtocolError(
                .invalidValue, at: "legacy_decision.reason", "a reason is present exactly for rejections")
        }
        guard (outcome == .acceptedWithConflict) == !conflicts.isEmpty, conflicts.count <= 64 else {
            throw ProtocolError(
                .invalidValue, at: "legacy_decision.conflicts", "conflicts are listed exactly for conflicts")
        }
        let sorted = conflicts.sorted()
        guard Set(sorted).count == sorted.count else {
            throw ProtocolError(.invalidValue, at: "legacy_decision.conflicts", "a conflict is listed twice")
        }
        self.dataset = dataset
        self.epoch = epoch
        self.operationID = operationID
        self.childDigest = childDigest
        self.outcome = outcome
        self.position = position
        self.conflicts = sorted
        self.rejection = rejection
        self.resolution = resolution
        self.issuedMilliseconds = issuedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "child_digest", "dataset", "epoch", "issued_ms", "key_id", "operation_id", "outcome", "position",
                "resolution",
            ],
            optional: ["conflicts", "reason", "remedy"])
        var rejection: RejectionReason?
        if reader.has("reason") || reader.has("remedy") {
            rejection = try RejectionReason(
                code: reader.string("reason", maximumBytes: 64), remedy: reader.string("remedy", maximumBytes: 512))
        }
        var conflicts = [EntityReference]()
        if reader.has("conflicts") {
            for element in try reader.array("conflicts", maximumCount: 64, allowEmpty: false) {
                guard case .string(let text) = element else {
                    throw ProtocolError(.wrongType, at: "legacy_decision.conflicts", "expected identifiers")
                }
                conflicts.append(try EntityReference(text))
            }
        }
        guard zip(conflicts, conflicts.dropFirst()).allSatisfy({ $0 < $1 }) else {
            throw ProtocolError(.invalidValue, at: "legacy_decision.conflicts", "sorted without repeats")
        }
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            operationID: reader.id("operation_id", as: OperationID.self), childDigest: reader.digest("child_digest"),
            outcome: reader.enumeration("outcome", as: DecisionOutcome.self), position: reader.position("position"),
            conflicts: conflicts, rejection: rejection,
            resolution: LegacyResolution(canonical: reader.object("resolution"), at: "legacy_decision.resolution"),
            issuedMilliseconds: reader.instant("issued_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("child_digest", .digest(childDigest))
        if !conflicts.isEmpty { builder.set("conflicts", .strings(conflicts.map(\.rawValue))) }
        builder.set("dataset", .id(dataset))
        builder.set("epoch", .id(epoch))
        builder.set("issued_ms", .integer(issuedMilliseconds))
        builder.set("key_id", .keyID(signerKeyID))
        builder.set("operation_id", .id(operationID))
        builder.set("outcome", .string(outcome.rawValue))
        builder.set("position", .position(position))
        builder.setIfPresent("reason", rejection.map { .string($0.code) })
        builder.setIfPresent("remedy", rejection.map { .string($0.remedy) })
        builder.set("resolution", resolution.canonical)
        return builder.object
    }
}

public typealias SignedLegacyDecision = SignedMessage<LegacyDecisionBody>
