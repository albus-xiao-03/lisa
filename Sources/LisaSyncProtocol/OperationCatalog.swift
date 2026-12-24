// The versioned operation catalog for operation schema 1: entity types, semantic verbs and their payload schemas,
// including proposal-bound planning actions (R2 plan §3.2, §3.3, §3.4).

import Foundation

/// An owner-data entity type that operations may change.
public enum SyncEntityType: String, Hashable, Sendable, CaseIterable, Codable {
    case task
    case idea
    case capture
    case preference
    case planBlock = "plan_block"
    case reminder
    case proposal
    case conflict
}

/// A semantic verb.
public enum SyncVerb: String, Hashable, Sendable, CaseIterable, Codable {
    case create
    case update
    case setStatus = "set_status"
    case setLifecycle = "set_lifecycle"
    case complete
    case cancel
    case reopen
    case delete
    case addNote = "add_note"
    case addTag = "add_tag"
    case removeTag = "remove_tag"
    case set
    case accept
    case adjust
    case lock
    case reject
    case deferBlock = "defer"
    case acknowledge
    case dismiss
    case snooze
    case resolve
}

/// One (entity type, verb) pair of the catalog.
public struct OperationType: Hashable, Sendable, CustomStringConvertible {
    public let entity: SyncEntityType
    public let verb: SyncVerb

    public init(_ entity: SyncEntityType, _ verb: SyncVerb) {
        self.entity = entity
        self.verb = verb
    }

    public var description: String { "\(entity.rawValue).\(verb.rawValue)" }
}

/// The operation catalog of one schema version.
public struct OperationCatalog: Sendable {
    public let schema: Int64
    public let entries: [OperationType: PayloadSchema]

    /// Validates a payload for `type`, refusing types this schema does not define.
    public func validate(_ payload: CanonicalValue, for type: OperationType) throws {
        guard let schema = entries[type] else {
            throw ProtocolError(.invalidValue, at: "verb", "\(type) is not part of operation schema \(self.schema)")
        }
        try schema.validate(payload, at: "payload")
    }

    public func contains(_ type: OperationType) -> Bool { entries[type] != nil }

    /// Verbs that end or remove an entity; concurrent edits never resurrect what they remove.
    public static let terminalVerbs: Set<SyncVerb> = [.complete, .cancel, .delete]

    /// Operation schema 1.
    public static let schema1 = OperationCatalog(schema: 1, entries: Schema1.entries)
}

private enum Schema1 {
    static let title = PayloadFieldType.text(maximumBytes: 512, allowEmpty: false)
    static let notes = PayloadFieldType.text(maximumBytes: 16_384, allowEmpty: true)
    static let noteText = PayloadFieldType.text(maximumBytes: 16_384, allowEmpty: false)
    static let priority = PayloadFieldType.choice(["low", "normal", "high", "urgent"])
    static let minutes = PayloadFieldType.integer(1...10_080)
    static let tag = PayloadFieldType.text(maximumBytes: 64, allowEmpty: false)
    static let occurrence = PayloadFieldType.text(maximumBytes: 128, allowEmpty: false)
    static let revision = PayloadFieldType.integer(0...CanonicalValue.maximumIntegerMagnitude)
    static let operations = PayloadFieldType.list(.operation, maximumItems: 64, allowEmpty: false)

    static let interval = PayloadSchema(
        required: ["end_ms": .instant, "start_ms": .instant], constraints: [.ordered(start: "start_ms", end: "end_ms")])

    /// The reviewed facts every planning action signs (plan §3.2, "Planning actions").
    static func planning(extraRequired: [String: PayloadFieldType] = [:]) -> PayloadSchema {
        var required: [String: PayloadFieldType] = [
            "work": .record(
                PayloadSchema(
                    required: ["entity_id": .entity, "entity_type": .choice(["idea", "task"]), "revision": revision])),
            "plan": .record(
                PayloadSchema(
                    required: [
                        "block_id": .entity, "plan_id": .entity, "producer": .choice(["core", "device"]),
                        "proposal_digest": .digest, "revision": revision,
                    ])),
            "inputs": .record(
                PayloadSchema(
                    required: ["checkpoint": revision, "suggestion_fingerprint": .digest, "versions_digest": .digest])),
            "observed": .record(
                PayloadSchema(
                    required: [
                        "candidates": .list(
                            .record(PayloadSchema(required: ["digest": .digest, "id": .entity])), maximumItems: 32,
                            allowEmpty: true),
                        "state": .choice(["accepted", "completed", "deferred", "locked", "proposed", "rejected"]),
                    ])),
            "original": .record(interval),
            "planning_date": .localDate,
            "zone": .zone,
        ]
        required.merge(extraRequired) { _, new in new }
        return PayloadSchema(
            required: required,
            optional: [
                "occurrence": occurrence,
                "segment": .record(
                    PayloadSchema(
                        required: [
                            "lineage": .list(.entity, maximumItems: 32, allowEmpty: false),
                            "portion_minutes": .integer(1...1440),
                        ])),
            ])
    }

    static let entries: [OperationType: PayloadSchema] = [
        // Tasks.
        OperationType(.task, .create): PayloadSchema(
            required: ["priority": priority, "splittable": .boolean, "title": title],
            optional: [
                "capture_id": .entity, "deadline": .deadline, "estimated_minutes": minutes, "notes": notes,
                "restored_from": .entity,
            ]),
        OperationType(.task, .update): PayloadSchema(
            optional: [
                "clear_deadline": .marker, "clear_estimate": .marker, "deadline": .deadline,
                "estimated_minutes": minutes, "notes": notes, "priority": priority, "splittable": .boolean,
                "title": title,
            ],
            constraints: [
                .atLeastOne([
                    "clear_deadline", "clear_estimate", "deadline", "estimated_minutes", "notes", "priority",
                    "splittable", "title",
                ]),
                .excludes(field: "clear_deadline", excluded: "deadline"),
                .excludes(field: "clear_estimate", excluded: "estimated_minutes"),
            ]),
        OperationType(.task, .setStatus): PayloadSchema(required: [
            "status": .choice(["blocked", "in_progress", "open"])
        ]),
        OperationType(.task, .complete): .empty,
        OperationType(.task, .cancel): .empty,
        // An explicit reopen names the terminal operations it saw; an unseen terminal stays effective.
        OperationType(.task, .reopen): PayloadSchema(required: ["terminal": operations]),
        OperationType(.task, .delete): .empty,
        OperationType(.task, .addNote): PayloadSchema(required: ["note_id": .entity, "text": noteText]),
        // Ideas.
        OperationType(.idea, .create): PayloadSchema(
            required: ["original_text": .text(maximumBytes: 49_152, allowEmpty: false), "summary": title],
            optional: [
                "capture_id": .entity, "deadline": .deadline, "estimated_minutes": minutes, "notes": notes,
                "priority": priority, "restored_from": .entity,
                "tags": .list(tag, maximumItems: 32, allowEmpty: true),
            ]),
        OperationType(.idea, .update): PayloadSchema(
            optional: [
                "clear_deadline": .marker, "clear_estimate": .marker, "deadline": .deadline,
                "estimated_minutes": minutes, "notes": notes, "priority": priority, "summary": title,
            ],
            constraints: [
                .atLeastOne([
                    "clear_deadline", "clear_estimate", "deadline", "estimated_minutes", "notes", "priority", "summary",
                ]),
                .excludes(field: "clear_deadline", excluded: "deadline"),
                .excludes(field: "clear_estimate", excluded: "estimated_minutes"),
            ]),
        OperationType(.idea, .setLifecycle): PayloadSchema(
            required: [
                "lifecycle": .choice(["archived", "available_for_planning", "explored", "inbox", "scheduled"])
            ]),
        // A tag add is identified by its operation; a removal names only the adds it observed.
        OperationType(.idea, .addTag): PayloadSchema(required: ["tag": tag]),
        OperationType(.idea, .removeTag): PayloadSchema(required: ["adds": operations, "tag": tag]),
        OperationType(.idea, .addNote): PayloadSchema(required: ["note_id": .entity, "text": noteText]),
        OperationType(.idea, .delete): .empty,
        // Captures keep the original input immutable.
        OperationType(.capture, .create): PayloadSchema(
            required: [
                "captured_ms": .instant,
                "kind": .choice(["idea", "link", "shared_apple_news", "text"]),
                "source": .choice(["api", "command_line", "demonstration", "local_import", "native_app", "siri"]),
            ],
            optional: [
                "text": .text(maximumBytes: 49_152, allowEmpty: false), "title": title,
                "url": .text(maximumBytes: 2048, allowEmpty: false),
            ],
            constraints: [.atLeastOne(["text", "url"])]),
        OperationType(.capture, .delete): .empty,
        // Preferences: the entity identifier is the key; the key must be device-writable (ProjectionAllowlist).
        OperationType(.preference, .set): PayloadSchema(
            required: ["key": .choice(ProjectionAllowlist.deviceWritablePreferenceKeys), "value": .preferenceValue]),
        // Planning actions bind every reviewed fact; a move carries both new endpoints.
        OperationType(.planBlock, .accept): planning(),
        OperationType(.planBlock, .adjust): planning(extraRequired: ["change": .record(interval)]),
        OperationType(.planBlock, .lock): planning(),
        OperationType(.planBlock, .reject): planning(),
        OperationType(.planBlock, .deferBlock): planning(),
        OperationType(.planBlock, .complete): planning(),
        // Reminder actions name the occurrence; acknowledgement never completes a task by itself.
        OperationType(.reminder, .acknowledge): PayloadSchema(required: ["occurrence": occurrence]),
        OperationType(.reminder, .dismiss): PayloadSchema(required: ["occurrence": occurrence]),
        OperationType(.reminder, .snooze): PayloadSchema(required: ["occurrence": occurrence, "until_ms": .instant]),
        // Event proposals bind the reviewed revision and digest.
        OperationType(.proposal, .accept): PayloadSchema(required: ["digest": .digest, "revision": revision]),
        OperationType(.proposal, .dismiss): PayloadSchema(required: ["digest": .digest, "revision": revision]),
        // Resolution names every reviewed candidate; the owner picks one or supplies a new value.
        OperationType(.conflict, .resolve): PayloadSchema(
            required: [
                "candidates": .list(
                    .record(PayloadSchema(required: ["digest": .digest, "operation": .operation])), maximumItems: 64,
                    allowEmpty: false),
                "field": .text(maximumBytes: 64, allowEmpty: false),
            ],
            optional: ["chosen": .operation, "value": .text(maximumBytes: 16_384, allowEmpty: true)],
            constraints: [.exactlyOne(["chosen", "value"])]),
    ]
}
