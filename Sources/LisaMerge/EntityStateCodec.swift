// The canonical encoding of entity state. Snapshot and change records carry it as the canonical base of an entity,
// and replicas store it, so decoding checks every bound, field name, value type and order before use.

import Foundation
import LisaSyncProtocol

/// Bounds on decoded entity state.
public struct MergeLimits: Hashable, Sendable {
    public var maximumCandidates: Int
    public var maximumNotes: Int
    public var maximumTagEntries: Int
    public var maximumTerminals: Int
    public var maximumOccurrences: Int
    public var maximumOccurrenceActions: Int
    public var maximumPlans: Int
    public var maximumCreations: Int
    public var maximumDeletions: Int

    public init(
        maximumCandidates: Int = 64, maximumNotes: Int = 1024, maximumTagEntries: Int = 1024,
        maximumTerminals: Int = 256, maximumOccurrences: Int = 1024, maximumOccurrenceActions: Int = 64,
        maximumPlans: Int = 1024, maximumCreations: Int = 8, maximumDeletions: Int = 64
    ) {
        self.maximumCandidates = maximumCandidates
        self.maximumNotes = maximumNotes
        self.maximumTagEntries = maximumTagEntries
        self.maximumTerminals = maximumTerminals
        self.maximumOccurrences = maximumOccurrences
        self.maximumOccurrenceActions = maximumOccurrenceActions
        self.maximumPlans = maximumPlans
        self.maximumCreations = maximumCreations
        self.maximumDeletions = maximumDeletions
    }

    /// The bounds for records received from Core.
    public static let records = MergeLimits()
}

extension EntityState {
    /// The canonical form, with every array in identifier order so one state has exactly one encoding.
    public var canonical: CanonicalValue {
        .object([
            "creations": .array(creations.sorted().map(Self.encode)),
            "deletions": .array(deletions.sorted().map(Self.encode)),
            "entity_id": .string(key.id.rawValue),
            "entity_type": .string(key.type.rawValue),
            "fields": .array(
                fields.keys.sorted(by: Self.precedes).map { field in
                    .object(["candidates": Self.encode(fields[field]!), "field": .string(field)])
                }),
            "notes": .array(
                notes.keys.sorted().map { note in
                    .object(["candidates": Self.encode(notes[note]!), "note_id": .string(note.rawValue)])
                }),
            "occurrences": .array(
                occurrences.keys.sorted(by: Self.precedes).map { occurrence in
                    let actions = occurrences[occurrence]!
                    let entries: [CanonicalValue] = actions.digests.keys.sorted().map { operation in
                        var builder = FieldBuilder()
                        builder.set("digest", .digest(actions.digests[operation]!))
                        builder.set("operation", .id(operation))
                        if let until = actions.snoozes[operation] {
                            builder.set("until_ms", .integer(until))
                            builder.set("verb", .string(SyncVerb.snooze.rawValue))
                        } else {
                            builder.set("verb", .string(actions.closures[operation]!.rawValue))
                        }
                        return builder.object
                    }
                    return .object(["actions": .array(entries), "occurrence": .string(occurrence)])
                }),
            "plans": .array(
                plans.keys.sorted().map { plan in
                    var builder = FieldBuilder()
                    builder.set("candidates", Self.encode(plans[plan]!))
                    builder.set("date", .string(plan.date))
                    builder.setIfPresent("occurrence", plan.occurrence.map { .string($0) })
                    builder.setIfPresent("part", plan.part.map { .string($0.rawValue) })
                    return builder.object
                }),
            "reopens": .array(reopens.sorted().map(Self.encode)),
            "tag_additions": .array(
                tagAdditions.keys.sorted().map { addition in
                    .object([
                        "digest": .digest(tagAdditions[addition]!), "operation": .id(addition.operation),
                        "tag": .string(addition.tag),
                    ])
                }),
            "tag_removals": .array(
                tagRemovals.sorted().map { removal in
                    .object([
                        "additions": .array(removal.additions.map { .id($0) }), "digest": .digest(removal.digest),
                        "operation": .id(removal.operation), "tag": .string(removal.tag),
                    ])
                }),
            "terminals": .array(
                terminals.sorted().map { terminal in
                    .object([
                        "digest": .digest(terminal.digest), "operation": .id(terminal.operation),
                        "reversed": .boolean(terminal.reversed), "verb": .string(terminal.verb.rawValue),
                    ])
                }),
        ])
    }

    /// Decodes a state, refusing unknown fields, values a device operation could not have written, entries that do
    /// not belong to the entity type, repeated or unordered entries, and anything beyond `limits`.
    public init(canonical value: CanonicalValue, limits: MergeLimits = .records) throws {
        let path = "entity_state"
        let reader = try FieldReader(
            value, at: path,
            required: [
                "creations", "deletions", "entity_id", "entity_type", "fields", "notes", "occurrences", "plans",
                "reopens", "tag_additions", "tag_removals", "terminals",
            ])
        let type = try reader.enumeration("entity_type", as: SyncEntityType.self)
        guard type != .conflict, type != .planBlock else {
            throw ProtocolError(.invalidValue, at: "\(path).entity_type", "this type has no entity state of its own")
        }
        self.init(key: EntityKey(type, try reader.entity("entity_id")))

        creations = try Self.references(reader, "creations", maximum: limits.maximumCreations)
        deletions = try Self.references(reader, "deletions", maximum: limits.maximumDeletions)
        reopens = try Self.references(reader, "reopens", maximum: limits.maximumTerminals)
        guard creations.isEmpty || MergeSchema.createdTypes.contains(type) else {
            throw ProtocolError(.invalidValue, at: "\(path).creations", "this type is not created")
        }
        guard deletions.isEmpty || MergeSchema.createdTypes.contains(type) else {
            throw ProtocolError(.invalidValue, at: "\(path).deletions", "this type is not deleted")
        }
        guard reopens.isEmpty || type == .task else {
            throw ProtocolError(.invalidValue, at: "\(path).reopens", "only tasks reopen")
        }

        let allowedFields = MergeSchema.registerFields(of: type)
        var previousField: String?
        for (index, element) in try reader.array("fields", maximumCount: allowedFields.count).enumerated() {
            let location = "\(path).fields[\(index)]"
            let entry = try FieldReader(element, at: location, required: ["candidates", "field"])
            let field = try entry.string("field", maximumBytes: 64)
            guard allowedFields.contains(field), let fieldType = MergeSchema.fieldType(of: type, field: field) else {
                throw ProtocolError(.invalidValue, at: location, "\(type.rawValue) has no field \(field)")
            }
            guard previousField.map({ Self.precedes($0, field) }) ?? true else {
                throw ProtocolError(.invalidValue, at: location, "fields must be sorted without repeats")
            }
            previousField = field
            let clearable = MergeSchema.clearMarkers.values.contains(field)
            fields[field] = try Self.register(
                entry, at: location, limits: limits,
                validate: { value, at in try Self.validate(value, as: fieldType, clearable: clearable, at: at) })
        }

        var previousNote: EntityReference?
        for (index, element) in try reader.array("notes", maximumCount: limits.maximumNotes).enumerated() {
            let location = "\(path).notes[\(index)]"
            guard type == .task || type == .idea else {
                throw ProtocolError(.invalidValue, at: location, "only tasks and ideas have notes")
            }
            let entry = try FieldReader(element, at: location, required: ["candidates", "note_id"])
            let note = try entry.entity("note_id")
            guard previousNote.map({ $0 < note }) ?? true else {
                throw ProtocolError(.invalidValue, at: location, "notes must be sorted without repeats")
            }
            previousNote = note
            notes[note] = try Self.register(
                entry, at: location, limits: limits,
                validate: { value, at in try Self.validate(value, as: MergeSchema.noteType, clearable: false, at: at) })
        }

        var previousOccurrence: String?
        let occurrenceElements = try reader.array("occurrences", maximumCount: limits.maximumOccurrences)
        for (index, element) in occurrenceElements.enumerated() {
            let location = "\(path).occurrences[\(index)]"
            guard type == .reminder else {
                throw ProtocolError(.invalidValue, at: location, "only reminders have occurrences")
            }
            let entry = try FieldReader(element, at: location, required: ["actions", "occurrence"])
            let occurrence = try entry.string("occurrence", maximumBytes: 128)
            guard previousOccurrence.map({ Self.precedes($0, occurrence) }) ?? true else {
                throw ProtocolError(.invalidValue, at: location, "occurrences must be sorted without repeats")
            }
            previousOccurrence = occurrence
            occurrences[occurrence] = try Self.occurrenceActions(entry, at: location, limits: limits)
        }

        var previousPlan: PlanKey?
        for (index, element) in try reader.array("plans", maximumCount: limits.maximumPlans).enumerated() {
            let location = "\(path).plans[\(index)]"
            guard type == .task || type == .idea else {
                throw ProtocolError(.invalidValue, at: location, "only tasks and ideas are planned")
            }
            let entry = try FieldReader(
                element, at: location, required: ["candidates", "date"], optional: ["occurrence", "part"])
            let date = try entry.string("date", maximumBytes: 10)
            try Self.validate(.set(.string(date)), as: .localDate, clearable: false, at: "\(location).date")
            let occurrence = try entry.optionalString("occurrence", maximumBytes: 128)
            let part = try entry.has("part") ? entry.entity("part") : nil
            let plan = PlanKey(date: date, occurrence: occurrence, part: part)
            guard previousPlan.map({ $0 < plan }) ?? true else {
                throw ProtocolError(.invalidValue, at: location, "plans must be sorted without repeats")
            }
            previousPlan = plan
            plans[plan] = try Self.register(
                entry, at: location, limits: limits,
                validate: { value, at in
                    try Self.validate(value, as: MergeSchema.intentType, clearable: false, at: at)
                })
        }

        let additionElements = try reader.array("tag_additions", maximumCount: limits.maximumTagEntries)
        var previousAddition: TagAddition?
        for (index, element) in additionElements.enumerated() {
            let location = "\(path).tag_additions[\(index)]"
            guard type == .idea else { throw ProtocolError(.invalidValue, at: location, "only ideas have tags") }
            let entry = try FieldReader(element, at: location, required: ["digest", "operation", "tag"])
            let tag = try entry.string("tag", maximumBytes: 64)
            let addition = TagAddition(operation: try entry.id("operation", as: OperationID.self), tag: tag)
            guard previousAddition.map({ $0 < addition }) ?? true else {
                throw ProtocolError(.invalidValue, at: location, "tag additions must be sorted without repeats")
            }
            previousAddition = addition
            tagAdditions[addition] = try entry.digest("digest")
        }

        let removalElements = try reader.array("tag_removals", maximumCount: limits.maximumTagEntries)
        for (index, element) in removalElements.enumerated() {
            let location = "\(path).tag_removals[\(index)]"
            guard type == .idea else { throw ProtocolError(.invalidValue, at: location, "only ideas have tags") }
            let entry = try FieldReader(element, at: location, required: ["additions", "digest", "operation", "tag"])
            let additions = try Self.sortedIDs(entry, "additions", maximum: 64, at: location)
            let removal = TagRemoval(
                operation: try entry.id("operation", as: OperationID.self), digest: try entry.digest("digest"),
                tag: try entry.string("tag", maximumBytes: 64), additions: additions)
            guard !additions.isEmpty, tagRemovals.last.map({ $0 < removal }) ?? true else {
                throw ProtocolError(.invalidValue, at: location, "removals must be sorted, each naming additions")
            }
            tagRemovals.append(removal)
        }

        for (index, element) in try reader.array("terminals", maximumCount: limits.maximumTerminals).enumerated() {
            let location = "\(path).terminals[\(index)]"
            guard type == .task else { throw ProtocolError(.invalidValue, at: location, "only tasks terminate") }
            let entry = try FieldReader(element, at: location, required: ["digest", "operation", "reversed", "verb"])
            let verb = try entry.enumeration("verb", as: SyncVerb.self)
            guard verb == .complete || verb == .cancel else {
                throw ProtocolError(.invalidValue, at: location, "a terminal action completes or cancels")
            }
            let terminal = TerminalAction(
                operation: try entry.id("operation", as: OperationID.self), digest: try entry.digest("digest"),
                verb: verb, reversed: try entry.boolean("reversed"))
            guard terminals.last.map({ $0 < terminal }) ?? true else {
                throw ProtocolError(.invalidValue, at: location, "terminal actions must be sorted without repeats")
            }
            terminals.append(terminal)
        }
    }

    static func precedes(_ lhs: String, _ rhs: String) -> Bool { lhs.utf8.lexicographicallyPrecedes(rhs.utf8) }

    private static func encode(_ reference: OperationReference) -> CanonicalValue {
        .object(["digest": .digest(reference.digest), "operation": .id(reference.operation)])
    }

    private static func encode(_ register: FieldRegister) -> CanonicalValue {
        .array(
            register.candidates.map { candidate in
                var builder = FieldBuilder()
                builder.set("digest", .digest(candidate.digest))
                builder.set("operation", .id(candidate.operation))
                switch candidate.value {
                case .set(let value): builder.set("value", value)
                case .cleared: builder.set("cleared", .boolean(true))
                }
                return builder.object
            })
    }

    private static func references(_ reader: FieldReader, _ key: String, maximum: Int) throws -> [OperationReference] {
        var result = [OperationReference]()
        for (index, element) in try reader.array(key, maximumCount: maximum).enumerated() {
            let location = "\(reader.path).\(key)[\(index)]"
            let entry = try FieldReader(element, at: location, required: ["digest", "operation"])
            let reference = OperationReference(
                operation: try entry.id("operation", as: OperationID.self), digest: try entry.digest("digest"))
            guard result.last.map({ $0 < reference }) ?? true else {
                throw ProtocolError(.invalidValue, at: location, "entries must be sorted without repeats")
            }
            result.append(reference)
        }
        return result
    }

    private static func register(
        _ entry: FieldReader, at location: String, limits: MergeLimits,
        validate: (FieldValue, String) throws -> Void
    ) throws -> FieldRegister {
        var candidates = [Candidate]()
        let elements = try entry.array("candidates", maximumCount: limits.maximumCandidates, allowEmpty: false)
        for (index, element) in elements.enumerated() {
            let at = "\(location).candidates[\(index)]"
            let fields = try FieldReader(
                element, at: at, required: ["digest", "operation"], optional: ["cleared", "value"])
            let value: FieldValue
            switch (fields.has("value"), fields.has("cleared")) {
            case (true, false): value = .set(try fields.value("value"))
            case (false, true):
                guard try fields.boolean("cleared") else {
                    throw ProtocolError(.invalidValue, at: "\(at).cleared", "a clear marker is true")
                }
                value = .cleared
            default:
                throw ProtocolError(.invalidValue, at: at, "a candidate has a value or a clear marker")
            }
            try validate(value, at)
            let candidate = Candidate(
                operation: try fields.id("operation", as: OperationID.self), digest: try fields.digest("digest"),
                value: value)
            guard candidates.last.map({ $0 < candidate }) ?? true else {
                throw ProtocolError(.invalidValue, at: at, "candidates must be sorted without repeats")
            }
            candidates.append(candidate)
        }
        return FieldRegister(candidates: candidates)
    }

    private static func occurrenceActions(_ entry: FieldReader, at location: String, limits: MergeLimits) throws
        -> OccurrenceActions
    {
        var closures = [OperationID: SyncVerb]()
        var snoozes = [OperationID: Int64]()
        var digests = [OperationID: Digest256]()
        var previous: OperationID?
        let elements = try entry.array("actions", maximumCount: limits.maximumOccurrenceActions, allowEmpty: false)
        for (index, element) in elements.enumerated() {
            let at = "\(location).actions[\(index)]"
            let fields = try FieldReader(
                element, at: at, required: ["digest", "operation", "verb"], optional: ["until_ms"])
            let operation = try fields.id("operation", as: OperationID.self)
            guard previous.map({ $0 < operation }) ?? true else {
                throw ProtocolError(.invalidValue, at: at, "actions must be sorted without repeats")
            }
            previous = operation
            digests[operation] = try fields.digest("digest")
            switch try fields.enumeration("verb", as: SyncVerb.self) {
            case .snooze:
                snoozes[operation] = try fields.instant("until_ms")
            case let verb where verb == .acknowledge || verb == .dismiss:
                guard !fields.has("until_ms") else {
                    throw ProtocolError(.unknownField, at: "\(at).until_ms", "only a snooze has an instant")
                }
                closures[operation] = verb
            default:
                throw ProtocolError(.invalidValue, at: "\(at).verb", "not a reminder action")
            }
        }
        return OccurrenceActions(closures: closures, snoozes: snoozes, digests: digests)
    }

    private static func sortedIDs(_ reader: FieldReader, _ key: String, maximum: Int, at location: String) throws
        -> [OperationID]
    {
        var result = [OperationID]()
        for element in try reader.array(key, maximumCount: maximum) {
            guard case .string(let text) = element else {
                throw ProtocolError(.wrongType, at: "\(location).\(key)", "expected an operation id")
            }
            let id = try OperationID(text: text)
            guard result.last.map({ $0 < id }) ?? true else {
                throw ProtocolError(
                    .invalidValue, at: "\(location).\(key)", "identifiers must be sorted without repeats")
            }
            result.append(id)
        }
        return result
    }

    private static func validate(_ value: FieldValue, as type: PayloadFieldType, clearable: Bool, at location: String)
        throws
    {
        switch value {
        case .cleared:
            guard clearable else { throw ProtocolError(.invalidValue, at: location, "this field cannot be cleared") }
        case .set(let value):
            try PayloadSchema(required: ["value": type]).validate(.object(["value": value]), at: location)
        }
    }
}
