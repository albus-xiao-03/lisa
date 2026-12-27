// The children Core's converter derives from frozen v1 changes (R2 plan §5.2, O-4): the schema-1 operations Core's
// own writes make for the same change (CoreRecordRouter), with the same fields, bounds and display texts, built from
// what a request sets rather than from a change of records. A child's body holds only what the request determines;
// what the present state determines (a reopen's terminals, a tag removal's additions) and the decision time (a
// capture's time) go to its decision's resolution.

import Foundation
import LisaCoreLedger
import LisaDomain
import LisaMerge
import LisaSyncProtocol
import LisaTime

/// Builders of legacy children from R1's domain values. Content over schema 1's bounds is refused with
/// `DomainError.invalidValue`, as on the owner's path.
public enum LegacyChildren {
    // MARK: Tasks

    /// `task.create` for a manual task. The operation carries the title's display text; Core's record keeps the whole
    /// title.
    public static func createTask(
        _ entity: EntityReference, title: String, notes: String, priority: TaskPriority, deadline: Deadline?,
        estimatedMinutes: Int?, splittable: Bool
    ) throws -> LegacyChild {
        var payload: [String: CanonicalValue] = [
            "title": .string(try CoreRecordRouter.title(title, field: "title")),
            "priority": .string(priority.rawValue), "splittable": .boolean(splittable),
        ]
        if let deadline { payload["deadline"] = try WireValues.deadline(deadline) }
        if let estimatedMinutes { payload["estimated_minutes"] = try CoreRecordRouter.minutes(estimatedMinutes) }
        if !notes.isEmpty { payload["notes"] = try CoreRecordRouter.notes(notes) }
        return LegacyChild(type: OperationType(.task, .create), entity: entity, payload: .object(payload))
    }

    /// `task.update` with every field a correction sets, observing each; nil when it sets none that schema 1 carries
    /// (a confirmation alone stays at Core). `clearDeadline` wins over a deadline, as in R1.
    public static func updateTask(
        _ entity: EntityReference, title: String?, notes: String?, priority: TaskPriority?, deadline: Deadline?,
        clearDeadline: Bool, estimatedMinutes: Int?, precondition: Int64
    ) throws -> LegacyChild? {
        var payload = [String: CanonicalValue]()
        if let title { payload["title"] = .string(try CoreRecordRouter.title(title, field: "title")) }
        if let notes { payload["notes"] = try CoreRecordRouter.notes(notes) }
        if let priority { payload["priority"] = .string(priority.rawValue) }
        if clearDeadline {
            payload["clear_deadline"] = .boolean(true)
        } else if let deadline {
            payload["deadline"] = try WireValues.deadline(deadline)
        }
        if let estimatedMinutes { payload["estimated_minutes"] = try CoreRecordRouter.minutes(estimatedMinutes) }
        return update(.task, entity, payload, precondition: precondition)
    }

    /// The children that bring a task's canonical lifecycle to `target`, as Core's own writes do: a terminal for
    /// completion and cancellation, a reopen of every effective terminal to leave them (naming them in the decision's
    /// resolution), and the status register for the active states. Empty when the state already has the target.
    public static func taskStatus(_ target: TaskStatus, of state: EntityState, precondition: Int64?) -> [LegacyChild] {
        let entity = state.key.id
        let effective = state.effectiveTerminals
        let completions = effective.filter { $0.verb == .complete }
        let cancellations = effective.filter { $0.verb == .cancel }
        var children = [LegacyChild]()
        if !effective.isEmpty {
            let named = effective.map(\.operation).sorted()
            children.append(
                LegacyChild(
                    type: OperationType(.task, .reopen), entity: entity,
                    resolved: .object(["terminal": .array(named.map { .id($0) })]), precondition: precondition))
        }
        // The projection reads any effective completion as completed, otherwise any cancellation as cancelled.
        switch target {
        case .completed:
            guard completions.isEmpty else { return [] }
            children.append(
                LegacyChild(type: OperationType(.task, .complete), entity: entity, precondition: precondition))
        case .cancelled:
            guard cancellations.isEmpty || !completions.isEmpty else { return [] }
            children.append(
                LegacyChild(type: OperationType(.task, .cancel), entity: entity, precondition: precondition))
        case .open, .inProgress, .blocked:
            guard let wire = WireValues.status(target) else { return children }
            let register = state.fields["status"]
            let unchanged = register.map { !$0.isConflicted && $0.value == .set(.string(wire)) } ?? (target == .open)
            guard !unchanged else { return children }
            children.append(
                LegacyChild(
                    type: OperationType(.task, .setStatus), entity: entity, payload: .object(["status": .string(wire)]),
                    observing: ["status"], precondition: precondition))
        }
        return children
    }

    // MARK: Ideas

    /// `idea.update` with every field an edit sets, observing each; nil when it sets none (tags are separate
    /// children). The summary travels as its display text.
    public static func updateIdea(
        _ entity: EntityReference, summary: String?, notes: String?, priority: TaskPriority?, estimatedMinutes: Int?,
        deadline: Deadline?, clearDeadline: Bool, precondition: Int64
    ) throws -> LegacyChild? {
        var payload = [String: CanonicalValue]()
        if let summary { payload["summary"] = .string(try CoreRecordRouter.title(summary, field: "summary")) }
        if let notes { payload["notes"] = try CoreRecordRouter.notes(notes) }
        if let priority { payload["priority"] = .string(priority.rawValue) }
        if let estimatedMinutes { payload["estimated_minutes"] = try CoreRecordRouter.minutes(estimatedMinutes) }
        if clearDeadline {
            payload["clear_deadline"] = .boolean(true)
        } else if let deadline {
            payload["deadline"] = try WireValues.deadline(deadline)
        }
        return update(.idea, entity, payload, precondition: precondition)
    }

    /// The tag children that bring an idea's canonical tags to `target`: an `add_tag` per tag the state lacks and,
    /// per tag it should not have, `remove_tag`s naming in the decision's resolution every addition not yet removed,
    /// 64 per removal. More than 32 tags, or a tag over 64 bytes, is refused.
    public static func ideaTags(_ target: [String], of state: EntityState, precondition: Int64) throws
        -> [LegacyChild]
    {
        let wanted = Set(try CoreRecordRouter.tags(target))
        let entity = state.key.id
        let current = state.tags
        var children = [LegacyChild]()
        for tag in wanted.subtracting(current).sorted() {
            children.append(
                LegacyChild(
                    type: OperationType(.idea, .addTag), entity: entity, payload: .object(["tag": .string(tag)]),
                    precondition: precondition))
        }
        var removed = Set<TagAddition>()
        for removal in state.tagRemovals {
            for addition in removal.additions { removed.insert(TagAddition(operation: addition, tag: removal.tag)) }
        }
        for tag in current.subtracting(wanted).sorted() {
            let additions = state.tagAdditions.keys.filter { $0.tag == tag && !removed.contains($0) }.map(\.operation)
                .sorted()
            for start in stride(from: 0, to: additions.count, by: 64) {
                let chunk = additions[start..<min(start + 64, additions.count)]
                children.append(
                    LegacyChild(
                        type: OperationType(.idea, .removeTag), entity: entity, payload: .object(["tag": .string(tag)]),
                        resolved: .object(["adds": .array(chunk.map { .id($0) })]), precondition: precondition))
            }
        }
        return children
    }

    /// `set_lifecycle` observing the lifecycle, or nil when the state already agrees on `target`.
    public static func ideaLifecycle(_ target: IdeaLifecycle, of state: EntityState, precondition: Int64)
        -> LegacyChild?
    {
        let wire = WireValues.lifecycle(target)
        let register = state.fields["lifecycle"]
        let unchanged = register.map { !$0.isConflicted && $0.value == .set(.string(wire)) } ?? (target == .inbox)
        guard !unchanged else { return nil }
        return LegacyChild(
            type: OperationType(.idea, .setLifecycle), entity: state.key.id,
            payload: .object(["lifecycle": .string(wire)]), observing: ["lifecycle"], precondition: precondition)
    }

    // MARK: Captures

    /// `capture.create` with the kind, channel, text and address as the request gives them and a shared item's title
    /// as its display text (an empty title is left out). The capture's time is the decision's: `captured_ms` is in the
    /// resolution.
    public static func capture(
        _ entity: EntityReference, kind: CaptureKind, channel: CaptureChannel, text: String?, url: String?,
        title: String?, capturedMilliseconds: Int64
    ) throws -> LegacyChild {
        var payload: [String: CanonicalValue] = [
            "kind": .string(WireValues.kind(kind)), "source": .string(WireValues.source(channel)),
        ]
        if let text {
            payload["text"] = .string(
                try WireValues.whole(text, field: "text", maximumBytes: WireValues.captureTextBytes))
        }
        if let url {
            payload["url"] = .string(try WireValues.whole(url, field: "url", maximumBytes: WireValues.urlBytes))
        }
        guard payload["text"] != nil || payload["url"] != nil else {
            throw DomainError.invalidValue(field: "text", reason: "is empty")
        }
        if let title {
            let shown = WireValues.display(title, maximumBytes: WireValues.titleBytes)
            if !shown.isEmpty { payload["title"] = .string(shown) }
        }
        return LegacyChild(
            type: OperationType(.capture, .create), entity: entity, payload: .object(payload),
            resolved: .object(["captured_ms": .integer(capturedMilliseconds)]))
    }

    /// `idea.create` for an idea capture: R1 keeps the captured words as the idea's original and, until it is edited,
    /// as its summary (here the display text), linked to the capture.
    public static func captureIdea(_ entity: EntityReference, capture: EntityReference, originalText: String) throws
        -> LegacyChild
    {
        guard !originalText.isEmpty else { throw DomainError.invalidValue(field: "text", reason: "is empty") }
        return LegacyChild(
            type: OperationType(.idea, .create), entity: entity,
            payload: .object([
                "original_text": .string(
                    try WireValues.whole(originalText, field: "text", maximumBytes: WireValues.originalTextBytes)),
                "summary": .string(try CoreRecordRouter.title(originalText, field: "text")),
                "priority": .string(TaskPriority.normal.rawValue), "capture_id": .string(capture.rawValue),
            ]))
    }

    // MARK: Preferences

    /// `preference.set` of a device-writable key, observing its value. Whether the key may be set and the value is
    /// valid is the caller's check (R1's rules) and Core's admission (`DomainProjection.admits`).
    public static func setPreference(_ key: PreferenceKey, _ value: PreferenceValue, precondition: Int64?) throws
        -> LegacyChild
    {
        LegacyChild(
            type: OperationType(.preference, .set), entity: try CoreRecordRouter.reference(key.rawValue, field: "key"),
            payload: .object(["key": .string(key.rawValue), "value": try WireValues.preference(value, key: key)]),
            observing: ["value"], precondition: precondition)
    }

    // MARK: Agenda

    /// The canonical key of the work a plan block holds; nil for a calendar event, or for an identifier devices cannot
    /// use.
    public static func work(of subject: PlanSubject) -> EntityKey? {
        switch subject {
        case .task(let id): (try? EntityReference(id.rawValue)).map { EntityKey(.task, $0) }
        case .idea(let id): (try? EntityReference(id.rawValue)).map { EntityKey(.idea, $0) }
        case .occurrence: nil
        }
    }

    /// The planning action of a v1 action on `block` of Core's `plan`, for the work whose canonical state is `work`
    /// and whose record has `revision`. The request determines the verb and a move's new placement (`change`, for
    /// `adjust`); every reviewed fact is Core's as it is now, so it is in the decision's resolution:
    /// - `plan` and `inputs` name the plan at its revision, made by Core (`lisa-legacy-plan-review-v1`), and the
    ///   suggestion fingerprint of the work's agreed planning facts;
    /// - `observed` lists the candidates of the work's register for the block, which the decision observes as
    ///   `intent`, and the block's state;
    /// - `segment` makes the block its own part, so an action on one block of a work never releases another.
    ///
    /// Nil when schema 1 cannot carry the action: a block that holds no work, or an identifier devices cannot use.
    public static func planning(
        _ verb: SyncVerb, change: TimeRange? = nil, block: PlanBlock, of plan: Plan, work: EntityState, revision: Int64
    ) -> LegacyChild? {
        guard let key = Self.work(of: block.subject), key == work.key,
            let planID = try? EntityReference(plan.id.rawValue), let blockID = try? EntityReference(block.blockID),
            let facts = DomainProjection.suggestionFacts(block.subject, on: plan.localDate, work)
        else { return nil }
        let review = AgendaDigests.legacyPlanReview(plan: planID, revision: plan.revision.value)
        let register = work.plans[PlanKey(date: plan.localDate.iso, occurrence: nil, part: blockID)]
        // A register with more than one candidate is refused as conflicted; the bound keeps the payload valid for it.
        let candidates = (register?.candidates ?? []).prefix(32).map { candidate -> CanonicalValue in
            .object(["digest": .digest(candidate.digest), "id": .id(candidate.operation)])
        }
        let minutes = Int64((block.range.end.timeIntervalSince(block.range.start) / 60).rounded(.up))
        let resolved: [String: CanonicalValue] = [
            "inputs": .object([
                "checkpoint": .integer(plan.revision.value), "suggestion_fingerprint": .digest(facts.digest),
                "versions_digest": .digest(review),
            ]),
            "observed": .object(["candidates": .array(candidates), "state": .string(block.state.rawValue)]),
            "original": interval(block.range),
            "plan": .object([
                "block_id": .string(blockID.rawValue), "plan_id": .string(planID.rawValue), "producer": .string("core"),
                "proposal_digest": .digest(review), "revision": .integer(plan.revision.value),
            ]),
            "planning_date": .string(plan.localDate.iso),
            "segment": .object([
                "lineage": .array([.string(blockID.rawValue)]), "portion_minutes": .integer(min(max(minutes, 1), 1440)),
            ]),
            "work": .object([
                "entity_id": .string(key.id.rawValue), "entity_type": .string(key.type.rawValue),
                "revision": .integer(revision),
            ]),
            "zone": .string(plan.zone.identifier),
        ]
        return LegacyChild(
            type: OperationType(.planBlock, verb), entity: blockID,
            payload: .object(change.map { ["change": interval($0)] } ?? [:]), resolved: .object(resolved),
            observing: [MergeSchema.intentField], precondition: plan.revision.value)
    }

    /// The action of a v1 action on Core's `reminder`: `acknowledge`, `dismiss` or `snooze`. Its occurrence and a
    /// snooze's end (`until`: the decision time and the owner's snooze minutes) are Core's at the decision, so they
    /// are in the resolution. Nil when schema 1 cannot carry it: an identifier devices cannot use, or an occurrence
    /// key over 128 bytes.
    public static func reminder(_ verb: SyncVerb, _ reminder: Reminder, until: Date? = nil, precondition: Int64?)
        -> LegacyChild?
    {
        let occurrence = reminder.occurrenceKey
        guard let entity = try? EntityReference(reminder.id.rawValue), !occurrence.isEmpty,
            occurrence.utf8.count <= 128
        else { return nil }
        var resolved: [String: CanonicalValue] = ["occurrence": .string(occurrence)]
        if let until { resolved["until_ms"] = .integer(until.millisecondsSince1970) }
        return LegacyChild(
            type: OperationType(.reminder, verb), entity: entity, resolved: .object(resolved),
            precondition: precondition)
    }

    /// The decision of a v1 review of Core's event `proposal`: `accept` or `dismiss` at the revision the request
    /// expected, observing the proposal's decision. The review digest is Core's (`lisa-proposal-review-v1`), in the
    /// resolution. Nil for an identifier devices cannot use.
    public static func proposal(_ verb: SyncVerb, _ proposal: EventProposal, revision: Int64) -> LegacyChild? {
        guard let entity = try? EntityReference(proposal.id.rawValue) else { return nil }
        return LegacyChild(
            type: OperationType(.proposal, verb), entity: entity, payload: .object(["revision": .integer(revision)]),
            resolved: .object(["digest": .digest(DomainProjection.reviewDigest(entity, proposal))]),
            observing: ["decision"], precondition: revision)
    }

    // MARK: Helpers

    /// An interval `{start_ms, end_ms}`.
    static func interval(_ range: TimeRange) -> CanonicalValue {
        .object([
            "end_ms": .integer(range.end.millisecondsSince1970),
            "start_ms": .integer(range.start.millisecondsSince1970),
        ])
    }

    static func update(
        _ type: SyncEntityType, _ entity: EntityReference, _ payload: [String: CanonicalValue], precondition: Int64
    ) -> LegacyChild? {
        guard !payload.isEmpty else { return nil }
        let observing = payload.keys.sorted().map { key in
            switch key {
            case "clear_deadline": "deadline"
            case "clear_estimate": "estimated_minutes"
            default: key
            }
        }
        return LegacyChild(
            type: OperationType(type, .update), entity: entity, payload: .object(payload), observing: observing,
            precondition: precondition)
    }
}
