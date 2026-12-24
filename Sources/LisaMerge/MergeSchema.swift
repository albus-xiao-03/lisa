// What each entity type keeps, which verbs change which fields, and where an operation's effect belongs
// (R2 plan §3.4). Field names match the operation payloads of schema 1 and the projection allowlist.

import Foundation
import LisaSyncProtocol

/// Identifies one owner-data entity.
public struct EntityKey: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let type: SyncEntityType
    public let id: EntityReference

    public init(_ type: SyncEntityType, _ id: EntityReference) {
        self.type = type
        self.id = id
    }

    public var description: String { "\(type.rawValue)/\(id.rawValue)" }

    public static func < (lhs: EntityKey, rhs: EntityKey) -> Bool {
        if lhs.type != rhs.type { return lhs.type.rawValue.utf8.lexicographicallyPrecedes(rhs.type.rawValue.utf8) }
        return lhs.id < rhs.id
    }
}

/// The per-type merge vocabulary.
public enum MergeSchema {
    /// Fields that only `create` sets. An immutable original never changes after capture.
    public static let immutableFields: [SyncEntityType: Set<String>] = [
        .task: ["capture_id", "restored_from"],
        .idea: ["capture_id", "original_text", "restored_from"],
        .capture: ["captured_ms", "kind", "source", "text", "title", "url"],
    ]

    /// Fields that operations change after creation. A `conflict.resolve` may name exactly these.
    public static let resolvableFields: [SyncEntityType: Set<String>] = [
        .task: ["deadline", "estimated_minutes", "notes", "priority", "splittable", "status", "title"],
        .idea: ["deadline", "estimated_minutes", "lifecycle", "notes", "priority", "summary"],
        .preference: ["value"],
        .proposal: ["decision"],
    ]

    /// Fields a resolution may set to newly typed owner text, with the field's bounds.
    public static let textFields: [SyncEntityType: [String: (maximumBytes: Int, allowEmpty: Bool)]] = [
        .task: ["notes": (16_384, true), "title": (512, false)],
        .idea: ["notes": (16_384, true), "summary": (512, false)],
    ]

    /// Entity types that exist only after a `create`.
    public static let createdTypes: Set<SyncEntityType> = [.task, .idea, .capture]

    /// Clear markers of `update` and the field each one clears.
    static let clearMarkers: [String: String] = ["clear_deadline": "deadline", "clear_estimate": "estimated_minutes"]

    /// The observed-versions field that planning actions use for their intent register.
    public static let intentField = "intent"

    /// Every register field an entity type keeps.
    public static func registerFields(of type: SyncEntityType) -> Set<String> {
        immutableFields[type, default: []].union(resolvableFields[type, default: []])
    }

    /// The payload type of a register field, used to validate values that arrive in records rather than operations.
    static func fieldType(of type: SyncEntityType, field: String) -> PayloadFieldType? {
        let catalog = OperationCatalog.schema1
        func lookup(_ verb: SyncVerb) -> PayloadFieldType? {
            guard let schema = catalog.entries[OperationType(type, verb)] else { return nil }
            return schema.required[field] ?? schema.optional[field]
        }
        switch (type, field) {
        case (.task, "status"): return lookup(.setStatus)
        case (.idea, "lifecycle"): return lookup(.setLifecycle)
        case (.preference, "value"): return lookup(.set)
        case (.proposal, "decision"):
            return .record(
                PayloadSchema(required: [
                    "digest": .digest, "revision": .integer(0...CanonicalValue.maximumIntegerMagnitude),
                    "verb": .choice(["accept", "dismiss"]),
                ]))
        default: return lookup(.create) ?? lookup(.update)
        }
    }

    /// The value type of one planning intent candidate.
    static let intentType = PayloadFieldType.record(
        PayloadSchema(
            required: [
                "end_ms": .instant, "start_ms": .instant,
                "verb": .choice(["accept", "adjust", "complete", "defer", "lock", "reject"]),
            ],
            constraints: [.ordered(start: "start_ms", end: "end_ms")]))

    /// The text type of an appended note.
    static let noteType = PayloadFieldType.text(maximumBytes: 16_384, allowEmpty: false)

    /// The text type of an idea tag.
    static let tagType = PayloadFieldType.text(maximumBytes: 64, allowEmpty: false)
}

/// The deterministic identifier of the conflict record for one field of one entity. Every replica and Core derive the
/// same reference, so a resolution names its conflict without coordination.
public enum ConflictIdentity {
    public static func reference(for entity: EntityKey, field: String) -> EntityReference {
        let body = CanonicalJSON.encode(
            .object([
                "entity_id": .string(entity.id.rawValue), "entity_type": .string(entity.type.rawValue),
                "field": .string(field),
            ]))
        // A digest is 43 base64url characters: always a valid entity reference.
        return try! EntityReference(Digest256.of(body, purpose: .conflictIdentity).text)
    }
}
