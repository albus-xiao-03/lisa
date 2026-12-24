// Core's own domain writes as semantic operations (R2 plan §3.3 step 3): a change to a task, idea, capture or synced
// preference record becomes the schema-1 operations that make the same change canonical, decided in the same
// transaction. Only what changed travels: an untouched field keeps its candidates, so a conflict stays visible until
// someone actually changes that field.

import Foundation
import LisaCoreLedger
import LisaDomain
import LisaMerge
import LisaPorts
import LisaSyncProtocol

/// Maps changes of Core's domain records to Core's own operations.
enum CoreRecordRouter {
    /// Whether records of `type` replicate, so their changes must go through the ledger.
    static func routes<E: StoredEntity>(_ type: E.Type) -> Bool {
        type == LisaTask.self || type == Idea.self || type == Capture.self || type == Preference.self
    }

    /// Decides the operations that turn `old` into `new`; either is nil for an insert or a delete.
    static func route<E: StoredEntity>(old: E?, new: E?, in context: CoreWriteContext) throws {
        switch E.self {
        case is LisaTask.Type: try task(old as? LisaTask, new as? LisaTask, context)
        case is Idea.Type: try idea(old as? Idea, new as? Idea, context)
        case is Capture.Type: try capture(old as? Capture, new as? Capture, context)
        case is Preference.Type: try preference(old as? Preference, new as? Preference, context)
        default: return
        }
    }

    // MARK: Tasks

    static func task(_ old: LisaTask?, _ new: LisaTask?, _ context: CoreWriteContext) throws {
        guard let rawID = (new?.id ?? old?.id)?.rawValue else { return }
        let id = try reference(rawID, field: "task")
        let key = EntityKey(.task, id)
        guard let new else {
            try requireCanonical(key, context)
            try context.decide(CoreIntent(type: OperationType(.task, .delete), entity: id))
            return
        }
        guard let old else {
            try requireAbsent(key, context)
            var payload: [String: CanonicalValue] = [
                "title": .string(try title(new.title, field: "title")), "priority": .string(new.priority.rawValue),
                "splittable": .boolean(new.splittable),
            ]
            if let deadline = new.deadline { payload["deadline"] = try WireValues.deadline(deadline) }
            if let minutes = new.estimatedMinutes { payload["estimated_minutes"] = try self.minutes(minutes) }
            if !new.notes.isEmpty { payload["notes"] = try notes(new.notes) }
            try context.decide(CoreIntent(type: OperationType(.task, .create), entity: id, payload: .object(payload)))
            if new.status != .open { try status(new.status, key, context) }
            return
        }
        try requireCanonical(key, context)
        var payload = [String: CanonicalValue]()
        if WireValues.display(old.title, maximumBytes: WireValues.titleBytes)
            != WireValues.display(new.title, maximumBytes: WireValues.titleBytes)
        {
            payload["title"] = .string(try title(new.title, field: "title"))
        }
        if old.notes != new.notes { payload["notes"] = try notes(new.notes) }
        if old.priority != new.priority { payload["priority"] = .string(new.priority.rawValue) }
        if old.splittable != new.splittable { payload["splittable"] = .boolean(new.splittable) }
        if old.deadline != new.deadline {
            if let deadline = new.deadline {
                payload["deadline"] = try WireValues.deadline(deadline)
            } else {
                payload["clear_deadline"] = .boolean(true)
            }
        }
        if old.estimatedMinutes != new.estimatedMinutes {
            if let minutes = new.estimatedMinutes {
                payload["estimated_minutes"] = try self.minutes(minutes)
            } else {
                payload["clear_estimate"] = .boolean(true)
            }
        }
        try update(.task, id, payload, context)
        if old.status != new.status { try status(new.status, key, context) }
    }

    /// Brings the canonical lifecycle to `target`: terminals for completion and cancellation, an explicit reopen of
    /// every effective terminal to leave them, and the status register for the active states.
    static func status(_ target: TaskStatus, _ key: EntityKey, _ context: CoreWriteContext) throws {
        guard let state = try context.state(of: key) else { throw CoreLedgerError.corrupt("\(key) has no state") }
        let effective = state.effectiveTerminals
        let completions = effective.filter { $0.verb == .complete }
        let cancellations = effective.filter { $0.verb == .cancel }
        func reopen() throws {
            let named = effective.map(\.operation).sorted()
            try context.decide(
                CoreIntent(
                    type: OperationType(.task, .reopen), entity: key.id,
                    payload: .object(["terminal": .array(named.map { .id($0) })]), references: named))
        }
        // The projection reads any effective completion as completed, otherwise any cancellation as cancelled.
        switch target {
        case .completed:
            guard completions.isEmpty else { return }
            if !effective.isEmpty { try reopen() }
            try context.decide(CoreIntent(type: OperationType(.task, .complete), entity: key.id))
        case .cancelled:
            guard cancellations.isEmpty || !completions.isEmpty else { return }
            if !effective.isEmpty { try reopen() }
            try context.decide(CoreIntent(type: OperationType(.task, .cancel), entity: key.id))
        case .open, .inProgress, .blocked:
            if !effective.isEmpty { try reopen() }
            guard let wire = WireValues.status(target) else { return }
            let register = state.fields["status"]
            let unchanged =
                register.map { !$0.isConflicted && $0.value == .set(.string(wire)) } ?? (target == .open)
            guard !unchanged else { return }
            try context.decide(
                CoreIntent(
                    type: OperationType(.task, .setStatus), entity: key.id,
                    payload: .object(["status": .string(wire)]), observing: ["status"]))
        }
    }

    // MARK: Ideas

    static func idea(_ old: Idea?, _ new: Idea?, _ context: CoreWriteContext) throws {
        guard let rawID = (new?.id ?? old?.id)?.rawValue else { return }
        let id = try reference(rawID, field: "idea")
        let key = EntityKey(.idea, id)
        guard let new else {
            try requireCanonical(key, context)
            try context.decide(CoreIntent(type: OperationType(.idea, .delete), entity: id))
            return
        }
        guard let old else {
            try requireAbsent(key, context)
            guard !new.originalCapture.isEmpty else {
                throw DomainError.invalidValue(field: "originalCapture", reason: "is empty")
            }
            var payload: [String: CanonicalValue] = [
                "original_text": .string(
                    try WireValues.whole(
                        new.originalCapture, field: "originalCapture", maximumBytes: WireValues.originalTextBytes)),
                "summary": .string(try title(new.summary, field: "summary")),
                "priority": .string(new.priority.rawValue),
            ]
            if let capture = new.captureID {
                payload["capture_id"] = .string(try reference(capture.rawValue, field: "captureID").rawValue)
            }
            if let deadline = new.deadline { payload["deadline"] = try WireValues.deadline(deadline) }
            if let minutes = new.estimatedMinutes { payload["estimated_minutes"] = try self.minutes(minutes) }
            if !new.notes.isEmpty { payload["notes"] = try notes(new.notes) }
            let tags = try self.tags(new.tags)
            if !tags.isEmpty { payload["tags"] = .strings(tags) }
            try context.decide(CoreIntent(type: OperationType(.idea, .create), entity: id, payload: .object(payload)))
            if new.lifecycle != .inbox { try lifecycle(new.lifecycle, key, context) }
            return
        }
        try requireCanonical(key, context)
        var payload = [String: CanonicalValue]()
        if WireValues.display(old.summary, maximumBytes: WireValues.titleBytes)
            != WireValues.display(new.summary, maximumBytes: WireValues.titleBytes)
        {
            payload["summary"] = .string(try title(new.summary, field: "summary"))
        }
        if old.notes != new.notes { payload["notes"] = try notes(new.notes) }
        if old.priority != new.priority { payload["priority"] = .string(new.priority.rawValue) }
        if old.deadline != new.deadline {
            if let deadline = new.deadline {
                payload["deadline"] = try WireValues.deadline(deadline)
            } else {
                payload["clear_deadline"] = .boolean(true)
            }
        }
        if old.estimatedMinutes != new.estimatedMinutes {
            if let minutes = new.estimatedMinutes {
                payload["estimated_minutes"] = try self.minutes(minutes)
            } else {
                payload["clear_estimate"] = .boolean(true)
            }
        }
        try update(.idea, id, payload, context)
        if old.lifecycle != new.lifecycle { try lifecycle(new.lifecycle, key, context) }
        if old.tags != new.tags { try retag(Set(try tags(new.tags)), key, context) }
    }

    static func lifecycle(_ target: IdeaLifecycle, _ key: EntityKey, _ context: CoreWriteContext) throws {
        let wire = WireValues.lifecycle(target)
        let register = try context.state(of: key)?.fields["lifecycle"]
        let unchanged =
            register.map { !$0.isConflicted && $0.value == .set(.string(wire)) } ?? (target == .inbox)
        guard !unchanged else { return }
        try context.decide(
            CoreIntent(
                type: OperationType(.idea, .setLifecycle), entity: key.id,
                payload: .object(["lifecycle": .string(wire)]), observing: ["lifecycle"]))
    }

    /// Adds the tags the canonical state lacks and removes, by the additions Core observes, the tags it should not
    /// have. Additions Core has not seen cannot exist: Core holds every decided operation.
    static func retag(_ target: Set<String>, _ key: EntityKey, _ context: CoreWriteContext) throws {
        guard let state = try context.state(of: key) else { throw CoreLedgerError.corrupt("\(key) has no state") }
        let current = state.tags
        for tag in target.subtracting(current).sorted() {
            try context.decide(
                CoreIntent(type: OperationType(.idea, .addTag), entity: key.id, payload: .object(["tag": .string(tag)]))
            )
        }
        var removed = [TagAddition: Bool]()
        for removal in state.tagRemovals {
            for addition in removal.additions { removed[TagAddition(operation: addition, tag: removal.tag)] = true }
        }
        for tag in current.subtracting(target).sorted() {
            let additions = state.tagAdditions.keys.filter { $0.tag == tag && removed[$0] == nil }.map(\.operation)
                .sorted()
            // A removal names at most 64 additions; more take several removals.
            for start in stride(from: 0, to: additions.count, by: 64) {
                let chunk = Array(additions[start..<min(start + 64, additions.count)])
                try context.decide(
                    CoreIntent(
                        type: OperationType(.idea, .removeTag), entity: key.id,
                        payload: .object(["adds": .array(chunk.map { .id($0) }), "tag": .string(tag)]),
                        references: chunk))
            }
        }
    }

    // MARK: Captures

    static func capture(_ old: Capture?, _ new: Capture?, _ context: CoreWriteContext) throws {
        guard let rawID = (new?.id ?? old?.id)?.rawValue else { return }
        let id = try reference(rawID, field: "capture")
        let key = EntityKey(.capture, id)
        guard let new else {
            try requireCanonical(key, context)
            try context.decide(CoreIntent(type: OperationType(.capture, .delete), entity: id))
            return
        }
        guard let old else {
            try requireAbsent(key, context)
            try context.decide(
                CoreIntent(type: OperationType(.capture, .create), entity: id, payload: try capturePayload(new)))
            return
        }
        try requireCanonical(key, context)
        // An original capture never changes once saved; Core's own processing fields stay at Core.
        guard try capturePayload(old) == capturePayload(new) else {
            throw DomainError.invalidValue(field: "capture", reason: "a synced capture cannot change after it is saved")
        }
    }

    static func capturePayload(_ capture: Capture) throws -> CanonicalValue {
        var payload: [String: CanonicalValue] = [
            "captured_ms": try WireValues.instant(capture.capturedAt, field: "capturedAt"),
            "kind": .string(WireValues.kind(capture.kind)), "source": .string(WireValues.source(capture.channel)),
        ]
        if let text = capture.text {
            payload["text"] = .string(
                try WireValues.whole(text, field: "text", maximumBytes: WireValues.captureTextBytes))
        }
        if let url = capture.url {
            payload["url"] = .string(try WireValues.whole(url, field: "url", maximumBytes: WireValues.urlBytes))
        }
        guard payload["text"] != nil || payload["url"] != nil else {
            throw DomainError.invalidValue(field: "text", reason: "is empty")
        }
        return .object(payload)
    }

    // MARK: Preferences

    static func preference(_ old: Preference?, _ new: Preference?, _ context: CoreWriteContext) throws {
        guard let key = (new?.key ?? old?.key), ProjectionAllowlist.deviceMayWrite(preferenceKey: key.rawValue) else {
            return
        }
        // Only an effective value replicates: an inferred value is a proposal until the owner confirms it.
        let before = old.flatMap { $0.isEffective ? $0.value : nil }
        let after = new.flatMap { $0.isEffective ? $0.value : nil }
        guard before != after else { return }
        let id = try reference(key.rawValue, field: "key")
        guard let after else {
            // The owner deleted the value: paired devices drop it too, and the key can be set again.
            try context.removePreference(id)
            return
        }
        try context.decide(
            CoreIntent(
                type: OperationType(.preference, .set), entity: id,
                payload: .object([
                    "key": .string(key.rawValue), "value": try WireValues.preference(after, key: key),
                ]), observing: ["value"]))
    }

    // MARK: Helpers

    static func update(
        _ type: SyncEntityType, _ id: EntityReference, _ payload: [String: CanonicalValue], _ context: CoreWriteContext
    ) throws {
        guard !payload.isEmpty else { return }
        let observing = payload.keys.map { key in
            switch key {
            case "clear_deadline": "deadline"
            case "clear_estimate": "estimated_minutes"
            default: key
            }
        }
        try context.decide(
            CoreIntent(
                type: OperationType(type, .update), entity: id, payload: .object(payload), observing: observing))
    }

    /// A record about to change must have a canonical entity: Core starts from fresh datasets, so every record it
    /// holds was routed when it was created.
    static func requireCanonical(_ key: EntityKey, _ context: CoreWriteContext) throws {
        if try context.isDeleted(key) {
            throw CoreLedgerError.corrupt("\(key) is deleted but its record remained")
        }
        guard try context.state(of: key) != nil else {
            throw CoreLedgerError.corrupt("\(key) has no canonical state; records must be created through the ledger")
        }
    }

    /// A new record must not reuse the identity of a canonical or deleted entity.
    static func requireAbsent(_ key: EntityKey, _ context: CoreWriteContext) throws {
        if try context.isDeleted(key) {
            throw DomainError.invalidValue(field: "id", reason: "belongs to a deleted item")
        }
        guard try context.state(of: key) == nil else {
            throw CoreLedgerError.corrupt("\(key) already has a canonical state without a record")
        }
    }

    static func reference(_ raw: String, field: String) throws -> EntityReference {
        do {
            return try EntityReference(raw)
        } catch {
            throw DomainError.invalidValue(field: field, reason: "is not an identifier paired devices can use")
        }
    }

    static func title(_ text: String, field: String) throws -> String {
        let rendered = WireValues.display(text, maximumBytes: WireValues.titleBytes)
        guard !rendered.isEmpty else { throw DomainError.invalidValue(field: field, reason: "is empty") }
        return rendered
    }

    static func notes(_ text: String) throws -> CanonicalValue {
        .string(try WireValues.whole(text, field: "notes", maximumBytes: WireValues.notesBytes))
    }

    static func minutes(_ minutes: Int) throws -> CanonicalValue {
        guard WireValues.minutes.contains(minutes) else {
            throw DomainError.invalidValue(
                field: "estimatedMinutes", reason: "must be between 1 and \(WireValues.minutes.upperBound) to sync")
        }
        return .integer(Int64(minutes))
    }

    static func tags(_ tags: [String]) throws -> [String] {
        let unique = Array(Set(tags)).sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        guard unique.count <= WireValues.maximumTags else {
            throw DomainError.invalidValue(field: "tags", reason: "at most \(WireValues.maximumTags) tags sync")
        }
        for tag in unique where tag.isEmpty || tag.utf8.count > WireValues.tagBytes {
            throw DomainError.invalidValue(
                field: "tags", reason: "a synced tag has 1 to \(WireValues.tagBytes) bytes")
        }
        return unique
    }
}
