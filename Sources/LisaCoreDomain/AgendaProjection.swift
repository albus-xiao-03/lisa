// Devices' decided agenda actions in Core's plans, reminders and event proposals (R2 plan §7 "From proposal to owner
// intent", §3.4 "Reminder actions", §3.3 step 3). In the deciding transaction a device's planning action holds,
// moves, releases or rejects its work's placement in Core's stored plan by R1's PlanService and PlanBlockMove rules,
// a reminder action gives Core's reminder the occurrence's canonical outcome, and an event-proposal decision reviews
// Core's proposal. Calendar events are never changed: a planning action always names a task or an idea.

import Foundation
import LisaAgenda
import LisaCoreLedger
import LisaDomain
import LisaMerge
import LisaOwnerData
import LisaPlanning
import LisaPorts
import LisaSyncProtocol
import LisaTime

/// The reviewed facts of a device's planning action, read from its payload.
struct PlanningAction {
    let verb: SyncVerb
    let subject: PlanSubject
    let key: PlanKey
    /// The block the device acted on, as its own plan named it.
    let blockID: String
    /// The placement the owner saw.
    let original: TimeRange
    /// The placement the action intends: the change for a move, the original placement otherwise.
    let intended: TimeRange
    let date: LocalDate
    let zone: TimeZoneID
    let suggestionFingerprint: Digest256?

    init?(_ operation: MergeOperation) {
        let payload = operation.payload
        guard operation.type.entity == .planBlock, let key = MergeRouting.planKey(of: operation),
            let work = MergeRouting.target(of: operation),
            case .object(let plan)? = payload["plan"], case .string(let block)? = plan["block_id"],
            let original = Self.range(payload["original"]),
            case .string(let dateText)? = payload["planning_date"], let date = LocalDate(iso: dateText),
            case .string(let zoneText)? = payload["zone"], let zone = TimeZoneID(zoneText)
        else { return nil }
        switch work.type {
        case .task: subject = .task(TaskID(work.id.rawValue))
        case .idea: subject = .idea(IdeaID(work.id.rawValue))
        default: return nil
        }
        if operation.type.verb == .adjust {
            guard let change = Self.range(payload["change"]) else { return nil }
            intended = change
        } else {
            intended = original
        }
        if case .object(let inputs)? = payload["inputs"], case .string(let text)? = inputs["suggestion_fingerprint"] {
            suggestionFingerprint = try? Digest256(text: text)
        } else {
            suggestionFingerprint = nil
        }
        verb = operation.type.verb
        self.key = key
        blockID = block
        self.original = original
        self.date = date
        self.zone = zone
    }

    /// An interval `{start_ms, end_ms}` with a positive duration.
    static func range(_ value: CanonicalValue?) -> TimeRange? {
        guard case .object(let fields)? = value, case .integer(let start)? = fields["start_ms"],
            case .integer(let end)? = fields["end_ms"], end > start
        else { return nil }
        return TimeRange(
            uncheckedStart: Date(millisecondsSince1970: start), end: Date(millisecondsSince1970: end))
    }
}

/// One planning register value: the verb and the placement it gives the work.
struct PlanningIntent: Hashable {
    let verb: SyncVerb
    let range: TimeRange

    init?(_ value: FieldValue) {
        guard case .set(.object(let fields)) = value, case .string(let text)? = fields["verb"],
            let verb = SyncVerb(rawValue: text), let range = PlanningAction.range(.object(fields))
        else { return nil }
        self.verb = verb
        self.range = range
    }

    /// Whether the intent holds its placement in the plan.
    var holds: Bool { [.accept, .lock, .adjust, .complete].contains(verb) }
}

extension DomainProjection {
    // MARK: Admission

    /// Whether Core can take a device's agenda action: the work, reminder occurrence or proposal it names exists at
    /// Core, a placement lies on its planning date, a move keeps to whole minutes, and a proposal decision reviewed
    /// Core's current content. Infeasible placements are admitted: they stay the owner's intent, outside the
    /// executable schedule, until the owner changes them (plan §7).
    func admitsAgenda(_ key: EntityKey, _ operation: MergeOperation, records: any RecordReading) -> Bool {
        switch operation.type.entity {
        case .planBlock: admitsPlanning(operation, records: records)
        case .reminder: admitsReminder(key, operation, records: records)
        case .proposal: admitsProposal(key, operation, records: records)
        default: true
        }
    }

    func admitsPlanning(_ operation: MergeOperation, records: any RecordReading) -> Bool {
        guard let action = PlanningAction(operation) else { return false }
        let exists: Bool
        switch action.subject {
        case .task(let id): exists = (try? records.get(LisaTask.self, id: id)) != nil
        case .idea(let id): exists = (try? records.get(Idea.self, id: id)) != nil
        case .occurrence: exists = false
        }
        guard exists else { return false }
        let day = ZoneRules.dayRange(action.date, in: action.zone.timeZone)
        guard action.intended.start >= day.start, action.intended.end <= day.end else { return false }
        if action.verb == .adjust {
            guard action.intended.start.millisecondsSince1970 % 60_000 == 0,
                action.intended.end.millisecondsSince1970 % 60_000 == 0
            else { return false }
        }
        return true
    }

    func admitsReminder(_ key: EntityKey, _ operation: MergeOperation, records: any RecordReading) -> Bool {
        guard case .string(let occurrence)? = operation.payload["occurrence"],
            let reminder = try? records.get(Reminder.self, id: ReminderID(key.id.rawValue))
        else { return false }
        return reminder.occurrenceKey == occurrence
    }

    func admitsProposal(_ key: EntityKey, _ operation: MergeOperation, records: any RecordReading) -> Bool {
        guard case .string(let text)? = operation.payload["digest"], let digest = try? Digest256(text: text),
            case .integer(let revision)? = operation.payload["revision"],
            let proposal = try? records.get(EventProposal.self, id: ProposalID(key.id.rawValue))
        else { return false }
        // The owner reviewed this content, at a revision Core issued. A dismissal is final in R1: accepting a
        // dismissed proposal takes an explicit resolution.
        guard revision <= proposal.revision.value, digest.matches(Self.reviewDigest(key.id, proposal)) else {
            return false
        }
        if operation.type.verb == .accept, proposal.matchState == .dismissed { return false }
        return true
    }

    /// The digest a device returns with its decision on `proposal`: the reviewed title and timing.
    public static func reviewDigest(_ id: EntityReference, _ proposal: EventProposal) -> Digest256 {
        let timing: CanonicalValue
        switch proposal.timing {
        case .timed(let start, let end, let zone):
            var fields: [String: CanonicalValue] = [
                "kind": .string("timed"), "start_ms": .integer(start.millisecondsSince1970),
            ]
            if let end { fields["end_ms"] = .integer(end.millisecondsSince1970) }
            if let zone { fields["zone"] = .string(zone.identifier) }
            timing = .object(fields)
        case .dateOnly(let date):
            timing = .object(["date": .string(date.iso), "kind": .string("date")])
        case .unknown:
            timing = .object(["kind": .string("unknown")])
        }
        return AgendaDigests.proposalReview(proposal: id, title: proposal.title, timing: timing)
    }

    /// The owner settings Core plans with: the host's configuration overlaid with the effective preferences.
    func ownerSettings(_ records: any RecordReading) throws -> OwnerSettings {
        EffectiveSettings.overlay(
            try records.find(Preference.self, RecordQuery.all.sorted(by: "key")), on: configured
        ).settings
    }

    // MARK: Planning

    /// A device's decided planning action on its work.
    ///
    /// The work's register for the action's date, occurrence and part gives the owner's effective intent. An agreed
    /// intent is applied to Core's plan for the planning date and zone, computing it first when it is a current plan
    /// (today or later in the owner's zone) that Core has not made yet:
    /// - The action binds the block of its work at the placement the owner saw, preferring the block identifier the
    ///   device named. An identifier alone never binds: a reused identifier on other work or at another time is not
    ///   the block the owner acted on.
    /// - Accept, lock and complete give that block its state. Without one, a current plan holds the work at the
    ///   reviewed placement when it is free (completion is history and needs no free time); otherwise the intent
    ///   waits with a note. A new suggestion is never promoted.
    /// - A move follows R1's PlanBlockMove rules on a current plan and locks the block at its new time.
    /// - Rejection marks the block and is remembered when the owner saw the work's current planning facts; defer
    ///   releases the block.
    /// - An earlier held placement of the same register that the action replaced is released.
    ///
    /// A disputed register (concurrent intents) holds no time: its accepted and locked blocks become suggestions, so
    /// they leave the executable schedule with their reminders, and the plan notes the dispute. Acceptance or a move
    /// schedules an idea available for planning and completion marks it explored; completing a block never
    /// completes a task. A current plan is then planned again around the blocks it holds.
    func planning(
        _ operation: MergeOperation, _ state: EntityState, _ previous: EntityState?, _ principal: Principal,
        _ records: any RecordWriting, _ now: Date
    ) throws -> [DomainChange] {
        guard let action = PlanningAction(operation), let register = state.plans[action.key] else { return [] }
        let owner = try ownerSettings(records)
        let disputed = register.isConflicted
        let effective = register.value.flatMap(PlanningIntent.init)
        var changes = [DomainChange]()
        if !disputed, let effective, case .idea(let id) = action.subject, var idea = try records.get(Idea.self, id: id)
        {
            let next: IdeaLifecycle? =
                switch effective.verb {
                case .accept, .adjust: idea.lifecycle == .availableForPlanning ? .scheduled : nil
                case .complete:
                    idea.lifecycle == .availableForPlanning || idea.lifecycle == .scheduled ? .explored : nil
                default: nil
                }
            if let next, (try? idea.transition(to: next, at: now)) != nil {
                try records.update(idea)
                changes.append(.ideaChanged(id))
            }
        }
        let today = ZoneRules.localDate(for: now, in: owner.zone.timeZone)
        let current = action.zone == owner.zone && action.date >= today
        var found = try records.first(
            Plan.self, RecordQuery.all.filter("natural_key", equals: Plan.key(date: action.date, zone: action.zone)))
        if found == nil, current {
            found = try PlanService.compute(for: action.date, owner: owner, now: now, in: records)
        }
        let audit = Self.auditAction(disputed ? nil : effective?.verb ?? action.verb)
        guard let stored = found else {
            try records.insert(
                AuditEvent(
                    action: audit, actor: principal, at: now, affected: [action.blockID],
                    outcome: .skipped, detail: "no plan for \(action.date.iso) in \(action.zone.identifier)"))
            return changes
        }
        var reconciliation = PlanReconciliation(
            plan: stored, action: action, title: try Self.title(action.subject, records), current: current)
        if disputed {
            reconciliation.dispute(register.candidates.compactMap { PlanningIntent($0.value)?.range })
        } else if let effective {
            switch effective.verb {
            case .accept, .lock, .complete:
                reconciliation.hold(
                    effective, plannable: try Self.isPlannable(action.subject, records),
                    calendar: try PlanService.calendar(
                        on: stored.localDate, zone: stored.zone.timeZone, now: now, in: records
                    ).0)
            case .adjust:
                reconciliation.move(
                    effective, earlier: previous?.plans[action.key]?.value.flatMap(PlanningIntent.init),
                    plannable: try Self.isPlannable(action.subject, records),
                    calendar: try PlanService.calendar(
                        on: stored.localDate, zone: stored.zone.timeZone, now: now, in: records
                    ).0)
            case .reject:
                // R1 remembers a rejection against the work's planning facts. It is remembered only when the owner
                // saw the facts Core holds now; otherwise the changed suggestion may return.
                let saw = Self.suggestion(action, state).map { current in
                    action.suggestionFingerprint?.matches(current) == true
                }
                reconciliation.reject(
                    remembering: saw == true
                        ? try PlanService.fingerprint(action.subject, date: stored.localDate, owner: owner, in: records)
                        : nil)
            case .deferBlock:
                reconciliation.deferBlock()
            default:
                break
            }
            if let earlier = previous?.plans[action.key]?.value.flatMap(PlanningIntent.init) {
                reconciliation.release(earlier, replacedBy: effective)
            }
        }
        var plan = reconciliation.plan
        for blockID in reconciliation.released.sorted() {
            try ReminderService.cancelAll(
                subjectKey: ReminderSubject.planBlock(planID: plan.id, blockID: blockID).key,
                reason: "the plan block changed on another device", at: now, in: records)
        }
        let changed =
            plan.blocks != stored.blocks || plan.rejectedSuggestions != stored.rejectedSuggestions
            || !reconciliation.notes.isEmpty
        if changed {
            if current {
                plan = try PlanService.replan(
                    plan, from: stored, notes: reconciliation.notes, owner: owner, now: now, in: records)
            } else {
                for note in reconciliation.notes where !plan.warnings.contains(note) { plan.warnings.append(note) }
                plan.updatedAt = now
                plan = try records.update(plan)
            }
            changes.append(.planChanged(plan.id))
        }
        try records.insert(
            AuditEvent(
                action: audit, actor: principal, at: now, affected: [plan.id.rawValue, action.blockID],
                outcome: reconciliation.applied ? .succeeded : .skipped,
                detail: reconciliation.notes.isEmpty
                    ? (reconciliation.applied ? "applied" : "no block of the work at the reviewed time")
                    : "\(reconciliation.notes.count) note(s)"))
        return changes
    }

    /// R1's audit names for block actions; a disputed placement has its own.
    static func auditAction(_ verb: SyncVerb?) -> String {
        switch verb {
        case .adjust: "plan.block-move"
        case .deferBlock: "plan.block-defer"
        case .some(let verb): "plan.block-\(verb.rawValue)"
        case nil: "plan.block-disputed"
        }
    }

    /// The observed suggestion fingerprint of the work's current planning facts, or `nil` when a fact is in conflict:
    /// the owner cannot have seen one value of it.
    static func suggestion(_ action: PlanningAction, _ state: EntityState) -> Digest256? {
        guard let facts = suggestionFacts(action.subject, on: action.date, state), !facts.conflicted else { return nil }
        return facts.digest
    }

    /// The suggestion fingerprint of the work's agreed planning facts on `date`, leaving out a fact in conflict, and
    /// whether one is; `nil` for a calendar event.
    static func suggestionFacts(_ subject: PlanSubject, on date: LocalDate, _ state: EntityState) -> (
        digest: Digest256, conflicted: Bool
    )? {
        var conflicted = false
        func agreed(_ field: String) -> CanonicalValue? {
            guard let register = state.fields[field] else { return nil }
            if register.isConflicted {
                conflicted = true
                return nil
            }
            if case .set(let wire)? = register.value { return wire }
            return nil
        }
        let work: (type: SyncEntityType, id: String)
        switch subject {
        case .task(let task): work = (.task, task.rawValue)
        case .idea(let idea): work = (.idea, idea.rawValue)
        case .occurrence: return nil
        }
        guard let reference = try? EntityReference(work.id) else { return nil }
        let digest = AgendaDigests.planningSuggestion(
            workType: work.type, workID: reference, estimatedMinutes: agreed("estimated_minutes"),
            deadline: agreed("deadline"), priority: agreed("priority"), planningDate: date.iso)
        return (digest, conflicted)
    }

    static func title(_ subject: PlanSubject, _ records: any RecordReading) throws -> String {
        switch subject {
        case .task(let id): try records.get(LisaTask.self, id: id)?.title ?? "A task"
        case .idea(let id): try records.get(Idea.self, id: id)?.summary ?? "An idea"
        case .occurrence: "A calendar event"
        }
    }

    /// Whether R1 would plan the work: an open or started confirmed task, or an idea available for planning or
    /// scheduled.
    static func isPlannable(_ subject: PlanSubject, _ records: any RecordReading) throws -> Bool {
        switch subject {
        case .task(let id):
            guard let task = try records.get(LisaTask.self, id: id) else { return false }
            return (task.status == .open || task.status == .inProgress) && task.isConfirmedCommitment
        case .idea(let id):
            guard let idea = try records.get(Idea.self, id: id) else { return false }
            return idea.lifecycle == .availableForPlanning || idea.lifecycle == .scheduled
        case .occurrence:
            return false
        }
    }

    // MARK: Reminders

    /// A device's decided reminder action: Core's reminder takes the occurrence's canonical outcome. Acknowledgement
    /// or dismissal closes it (acknowledged when any device acknowledged), the latest snooze defers it, and a
    /// finished reminder stays as it is. A snooze whose instant an earlier firing or a later snooze already covers
    /// changes nothing. Acknowledgement never completes the task.
    func reminder(
        _ key: EntityKey, _ state: EntityState, _ operation: MergeOperation, _ principal: Principal,
        _ records: any RecordWriting, _ now: Date
    ) throws -> [DomainChange] {
        guard operation.type.entity == .reminder, case .string(let occurrence)? = operation.payload["occurrence"],
            let actions = state.occurrences[occurrence],
            let reminder = try records.get(Reminder.self, id: ReminderID(key.id.rawValue)),
            reminder.occurrenceKey == occurrence
        else { return [] }
        let target: ReminderState
        switch actions.outcome(latestPermittedMilliseconds: nil) {
        case .open:
            return []
        case .closed(let acknowledged, _):
            target = acknowledged ? .acknowledged(at: now) : .dismissed(at: now)
        case .snoozed(let milliseconds):
            let until = WireValues.date(milliseconds)
            if case .snoozed(let current) = reminder.state, current >= until { return [] }
            if case .delivered(let at) = reminder.state, at >= until { return [] }
            target = .snoozed(until: until)
        }
        try ReminderService.record(target, on: reminder, by: principal, at: now, in: records)
        return []
    }

    // MARK: Event proposals

    /// A device's decided review of an event proposal. Acceptance means the owner has the event in a calendar
    /// (R1's "reported added"); dismissal dismisses it. For concurrent different decisions Core keeps the one its
    /// record reflects when it is a candidate, otherwise the first in display order; the conflict stays until the
    /// owner resolves it. Lisa never writes to a calendar.
    func proposal(
        _ key: EntityKey, _ state: EntityState, _ fields: FieldChanges, _ principal: Principal,
        _ records: any RecordWriting, _ now: Date
    ) throws -> [DomainChange] {
        let id = ProposalID(key.id.rawValue)
        guard fields.touched("decision"), let register = state.fields["decision"],
            let proposal = try records.get(EventProposal.self, id: id)
        else { return [] }
        var verbs = [SyncVerb]()
        for value in register.values {
            guard case .set(.object(let decision)) = value, case .string(let text)? = decision["verb"],
                let verb = SyncVerb(rawValue: text), !verbs.contains(verb)
            else { continue }
            verbs.append(verb)
        }
        let reflected: SyncVerb? =
            switch proposal.matchState {
            case .dismissed: .dismiss
            case .matched, .ownerReportsAdded: .accept
            case .needsClarification, .notFound, .possibleMatch: nil
            }
        let chosen: SyncVerb
        if verbs.count == 1 {
            chosen = verbs[0]
        } else if let reflected, verbs.contains(reflected) {
            chosen = reflected
        } else if let first = verbs.first {
            chosen = first
        } else {
            return []
        }
        var updated = proposal
        switch chosen {
        case .accept:
            switch proposal.matchState {
            case .matched, .ownerReportsAdded: return []
            case .needsClarification, .notFound, .possibleMatch, .dismissed:
                updated.matchState = .ownerReportsAdded(at: now)
            }
        case .dismiss:
            guard proposal.matchState != .dismissed else { return [] }
            updated.matchState = .dismissed
        default:
            return []
        }
        updated.updatedAt = now
        updated.changeSequence += 1
        let saved = try records.update(updated)
        try records.insert(
            AuditEvent(
                action: "proposal.reviewed", actor: principal, at: now, affected: [id.rawValue],
                outcome: .succeeded, detail: "state=\(saved.matchState.name)"))
        return [.proposalChanged(id)]
    }
}

/// The changes one planning action makes to a stored plan, before it is planned again.
struct PlanReconciliation {
    private(set) var plan: Plan
    let action: PlanningAction
    let title: String
    /// Whether the plan is current: today or later, in the owner's time zone. Only current plans gain blocks or
    /// moves.
    let current: Bool
    /// Blocks that no longer hold their time where they did; their reminders are cancelled.
    private(set) var released = Set<String>()
    private(set) var notes = [String]()
    /// Whether the intent took effect in the plan.
    private(set) var applied = false

    init(plan: Plan, action: PlanningAction, title: String, current: Bool) {
        self.plan = plan
        self.action = action
        self.title = title
        self.current = current
    }

    /// The block the owner acted on: the work's block at the placement the owner saw, preferring the identifier
    /// the device named. A block identifier alone never binds.
    var target: Int? {
        let blocks = plan.blocks
        return blocks.firstIndex { isWork($0) && $0.range == action.original && $0.blockID == action.blockID }
            ?? blocks.firstIndex { isWork($0) && $0.range == action.original }
    }

    func isWork(_ block: PlanBlock) -> Bool { block.kind != .fixedEvent && block.subject == action.subject }

    /// `range` as local times of day in the plan's zone, such as `10:00–11:00`.
    func local(_ range: TimeRange) -> String {
        let zone = plan.zone.timeZone
        let start = ZoneRules.local(for: range.start, in: zone).time.iso
        let end = ZoneRules.local(for: range.end, in: zone).time.iso
        return "\(start)–\(end)"
    }

    /// The note for an intent that did not take effect, such as `"Write" was accepted at 10:00–11:00 on another
    /// device, but it can no longer be planned`.
    func unapplied(_ done: String, _ range: TimeRange, but reason: String) -> String {
        "\"\(title)\" was \(done) \(local(range)) on another device, but \(reason)"
    }

    /// Concurrent intents: the work's accepted and locked blocks at any candidate placement stop holding time.
    mutating func dispute(_ candidates: [TimeRange]) {
        let placements = Set(candidates + [action.original])
        for index in plan.blocks.indices
        where isWork(plan.blocks[index]) && placements.contains(plan.blocks[index].range)
            && (plan.blocks[index].state == .accepted || plan.blocks[index].state == .locked)
        {
            plan.blocks[index].state = .proposed
            released.insert(plan.blocks[index].blockID)
        }
        notes.append("Your devices chose different times for \"\(title)\"; choose one to keep it in the plan")
        applied = true
    }

    /// Accept, lock or complete at the intended placement.
    mutating func hold(_ intent: PlanningIntent, plannable: Bool, calendar: [CalendarBlock]) {
        let state: PlanBlockState =
            switch intent.verb {
            case .lock: .locked
            case .complete: .completed
            default: .accepted
            }
        if let index = target ?? plan.blocks.firstIndex(where: { isWork($0) && $0.range == intent.range }) {
            plan.blocks[index].state = state
            applied = true
            return
        }
        guard current else { return }
        let verb = intent.verb == .complete ? "completed" : intent.verb == .lock ? "locked" : "accepted"
        if intent.verb != .complete {
            guard plannable else {
                notes.append(unapplied("\(verb) at", intent.range, but: "it can no longer be planned"))
                return
            }
            if let event = calendar.first(where: { $0.blocksTime && $0.range.overlaps(intent.range) }) {
                notes.append(
                    unapplied("\(verb) at", intent.range, but: "\"\(event.title)\" is now on the calendar then"))
                return
            }
            if let other = plan.blocks.first(where: {
                $0.kind != .fixedEvent && PlanBlockMove.holdsTime($0.state) && $0.range.overlaps(intent.range)
            }) {
                notes.append(unapplied("\(verb) at", intent.range, but: "\"\(other.title)\" holds that time"))
                return
            }
        }
        plan.blocks.append(
            PlanBlock(
                blockID: newBlockID(), kind: action.subject.isIdea ? .idea : .task, subject: action.subject,
                title: title, range: intent.range, state: state, provisional: false,
                explanation: "You \(verb) this time on another device"))
        applied = true
    }

    /// Move the block the owner moved, by R1's PlanBlockMove rules, on a current plan.
    mutating func move(_ intent: PlanningIntent, earlier: PlanningIntent?, plannable: Bool, calendar: [CalendarBlock]) {
        guard current else { return }
        let source =
            target
            ?? earlier.flatMap { earlier in plan.blocks.firstIndex { isWork($0) && $0.range == earlier.range } }
        if source == nil, !plannable {
            notes.append(unapplied("moved to", intent.range, but: "it can no longer be planned"))
            return
        }
        let block =
            source.map { plan.blocks[$0] }
            ?? PlanBlock(
                blockID: newBlockID(), kind: action.subject.isIdea ? .idea : .task, subject: action.subject,
                title: title, range: action.original, state: .proposed, provisional: false, explanation: "")
        do {
            let moved = try PlanBlockMove.moved(
                block, start: intent.range.start, end: intent.range.end, among: plan.blocks, calendar: calendar,
                on: plan.localDate, in: plan.zone.timeZone)
            if let source {
                if plan.blocks[source].range != moved.range { released.insert(moved.blockID) }
                plan.blocks[source] = moved
            } else {
                plan.blocks.append(moved)
            }
            applied = true
        } catch {
            notes.append(unapplied("moved to", intent.range, but: error.message))
        }
    }

    /// Reject the block; `fingerprint` is the rejection R1 remembers, when the owner saw the current facts.
    mutating func reject(remembering fingerprint: String?) {
        if let fingerprint {
            let rejection = RejectedSuggestion(subjectKey: action.subject.key, inputFingerprint: fingerprint)
            if !plan.rejectedSuggestions.contains(rejection) { plan.rejectedSuggestions.append(rejection) }
            applied = true
        }
        if let index = target {
            if PlanBlockMove.holdsTime(plan.blocks[index].state) { released.insert(plan.blocks[index].blockID) }
            plan.blocks[index].state = .rejected
            applied = true
        }
    }

    /// Defer releases the block's slot.
    mutating func deferBlock() {
        guard let index = target else { return }
        if PlanBlockMove.holdsTime(plan.blocks[index].state) { released.insert(plan.blocks[index].blockID) }
        plan.blocks[index].state = .deferred
        applied = true
    }

    /// The register's earlier held placement, replaced by `intent`, stops holding time. Completed work stays.
    mutating func release(_ earlier: PlanningIntent, replacedBy intent: PlanningIntent) {
        guard earlier.holds, earlier.verb != .complete, !(intent.holds && intent.range == earlier.range) else { return }
        let state: PlanBlockState =
            switch intent.verb {
            case .reject: .rejected
            case .deferBlock: .deferred
            default: .proposed
            }
        for index in plan.blocks.indices
        where isWork(plan.blocks[index]) && plan.blocks[index].range == earlier.range
            && (plan.blocks[index].state == .accepted || plan.blocks[index].state == .locked)
        {
            plan.blocks[index].state = state
            released.insert(plan.blocks[index].blockID)
        }
    }

    /// A block identifier of Core's own form for the work, unused in the plan.
    func newBlockID() -> String {
        let used = Set(plan.blocks.map(\.blockID))
        var index = 0
        while used.contains("\(action.subject.key)#\(index)") { index += 1 }
        return "\(action.subject.key)#\(index)"
    }
}

extension PlanSubject {
    var isIdea: Bool {
        if case .idea = self { return true }
        return false
    }
}
