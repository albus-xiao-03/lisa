// Devices' decided changes in Core's domain records (R2 plan §3.3 step 3, §3.4): inside the deciding transaction,
// the fields a device's operation changed are written into Core's task, idea, capture and preference records, and a
// committed deletion removes the record. Core's private fields (confirmation, provenance, evidence, processing state)
// stay as they were. Planning, reminder and event-proposal actions reach Core's plans, reminders and proposals
// (AgendaProjection.swift). The follow-up work each change leaves is returned for durable storage with the decision.

import Foundation
import LisaCoreLedger
import LisaDomain
import LisaMerge
import LisaOwnerData
import LisaPorts
import LisaSyncProtocol
import LisaTime

/// Projects devices' committed effects into Core's domain records.
public struct DomainProjection: CoreDomainEffects {
    /// The owner settings of the host's configuration, before any preference: the same base
    /// `EffectiveSettings` overlays.
    let configured: OwnerSettings

    public init(configured: OwnerSettings) {
        self.configured = configured
    }

    public func admits(_ effect: LedgerEffect, origin: InstallationID, records: any RecordReading) -> Bool {
        admits(effect, actor: .member(origin), records: records)
    }

    /// Refuses what Core cannot use: a preference value outside the device-writable keys or the values the owner
    /// settings accept, a channel choice that turns on a channel the host has off, and an agenda action whose work,
    /// reminder occurrence or reviewed proposal Core does not hold (`admitsAgenda`). Every other effect is admitted.
    /// The same rules hold for a member's change and a legacy device's.
    public func admits(_ effect: LedgerEffect, actor: LedgerActor, records: any RecordReading) -> Bool {
        guard case .entity(let key, _, let state, _, let operation) = effect else { return true }
        guard key.type == .preference else { return admitsAgenda(key, operation, records: records) }
        guard ProjectionAllowlist.deviceMayWrite(preferenceKey: key.id.rawValue) else { return false }
        guard let candidate = state.fields["value"]?.candidates.first(where: { $0.operation == operation.id }) else {
            return true
        }
        guard case .set(let wire) = candidate.value, let value = WireValues.preferenceValue(wire) else { return false }
        let preferenceKey = PreferenceKey(key.id.rawValue)
        var chosen = OwnerSettings(zone: .utc)
        chosen.notifications.enabled = false
        chosen.reminders.emailReminders = false
        guard (try? PreferenceMapping.apply(preferenceKey, value, to: &chosen)) != nil else { return false }
        guard preferenceKey == .reminderChannels else { return true }
        // A channel choice can only narrow delivery (R2 plan §3.3, "Authority by field"): it cannot turn on
        // notifications the host's configuration turns off, or email that Core's administration turns off.
        if chosen.notifications.enabled, !configured.notifications.enabled { return false }
        if chosen.reminders.emailReminders, !emailEnabled(records) { return false }
        return true
    }

    /// Whether email delivery is on at Core: the configured switch, overlaid with the owner's effective preference.
    /// An unreadable preference counts as off.
    func emailEnabled(_ records: any RecordReading) -> Bool {
        var effective = configured
        do {
            if let preference = try records.first(
                Preference.self, RecordQuery.all.filter("key", equals: PreferenceKey.emailEnabled.rawValue)),
                preference.isEffective
            {
                try PreferenceMapping.apply(.emailEnabled, preference.value, to: &effective)
            }
        } catch {
            return false
        }
        return effective.delivery.emailEnabled
    }

    public func apply(
        _ effect: LedgerEffect, origin: InstallationID, records: any RecordWriting, nowMilliseconds: Int64
    ) throws -> [Data] {
        try apply(effect, actor: .member(origin), records: records, nowMilliseconds: nowMilliseconds)
    }

    public func apply(
        _ effect: LedgerEffect, actor: LedgerActor, records: any RecordWriting, nowMilliseconds: Int64
    ) throws -> [Data] {
        let now = WireValues.date(nowMilliseconds)
        let principal = Self.principal(actor)
        let changes: [DomainChange]
        switch effect {
        case .entity(let key, _, let state, let previous, let operation):
            let fields = FieldChanges(state: state, previous: previous)
            if operation.type.entity == .planBlock {
                // A planning action belongs to the work it places; it changes Core's plan, not the work's fields.
                changes = try planning(operation, state, previous, principal, records, now)
            } else {
                switch key.type {
                case .task: changes = try task(key, state, fields, records, now)
                case .idea: changes = try idea(key, state, fields, records, now)
                case .capture: changes = try capture(key, state, principal, records, now)
                case .preference: changes = try preference(key, state, fields, records, now)
                case .reminder: changes = try reminder(key, state, operation, principal, records, now)
                case .proposal: changes = try proposal(key, state, fields, principal, records, now)
                case .planBlock, .conflict: changes = []
                }
            }
        case .tombstone(let key, _):
            changes = try delete(key, by: principal, records, now)
        }
        return try changes.map(CoreFollowUps.encode)
    }

    /// The principal Core's audit records name for whoever made a change: a member installation by its origin, a
    /// legacy device by the identifier v1 gave it.
    static func principal(_ actor: LedgerActor) -> Principal {
        switch actor {
        case .member(let origin): .pairedDevice(DeviceID(origin.text))
        case .legacyDevice(let device): .pairedDevice(DeviceID(device))
        }
    }

    // MARK: Tasks

    func task(
        _ key: EntityKey, _ state: EntityState, _ fields: FieldChanges, _ records: any RecordWriting, _ now: Date
    ) throws -> [DomainChange] {
        guard state.exists else { return [] }
        let id = TaskID(key.id.rawValue)
        let status = Self.status(of: state, keeping: nil)
        guard var task = try records.get(LisaTask.self, id: id) else {
            var task = LisaTask(
                id: id, title: fields.text("title", keeping: nil) ?? "Untitled",
                notes: fields.text("notes", keeping: nil) ?? "",
                priority: fields.value("priority", keeping: nil).flatMap(WireValues.priority) ?? .normal,
                deadline: fields.value("deadline", keeping: nil).flatMap(WireValues.deadline),
                estimatedMinutes: fields.integer("estimated_minutes", keeping: nil),
                splittable: fields.boolean("splittable", keeping: nil) ?? false, confirmation: .confirmed,
                origin: .manual, now: now)
            task.status = status
            task.completedAt = status == .completed ? now : nil
            try records.insert(task)
            return [.taskCreated(id)] + (status == .completed ? [.taskCompleted(id)] : [])
                + (status == .cancelled ? [.taskCancelled(id)] : [])
        }
        var changed = false
        var material = false
        if fields.touched("title"), let title = fields.display("title", current: task.title), title != task.title {
            task.title = title
            task.ownerCorrected.insert(.title)
            changed = true
            material = true
        }
        if fields.touched("notes"), let notes = fields.text("notes", keeping: .string(task.notes)), notes != task.notes
        {
            task.notes = notes
            changed = true
        }
        if fields.touched("priority"),
            let priority = fields.value("priority", keeping: .string(task.priority.rawValue)).flatMap(
                WireValues.priority), priority != task.priority
        {
            task.priority = priority
            task.ownerCorrected.insert(.priority)
            changed = true
            material = true
        }
        if fields.touched("splittable"),
            let splittable = fields.boolean("splittable", keeping: .boolean(task.splittable)),
            splittable != task.splittable
        {
            task.splittable = splittable
            changed = true
        }
        if fields.touched("deadline") {
            let current = task.deadline.flatMap { try? WireValues.deadline($0) }
            let deadline = fields.value("deadline", keeping: current).flatMap(WireValues.deadline)
            if deadline != task.deadline {
                task.deadline = deadline
                task.unresolvedDeadlineText = nil
                task.ownerCorrected.insert(.deadline)
                changed = true
                material = true
            }
        }
        if fields.touched("estimated_minutes") {
            let minutes = fields.integer(
                "estimated_minutes", keeping: task.estimatedMinutes.map { .integer(Int64($0)) })
            if minutes != task.estimatedMinutes {
                task.estimatedMinutes = minutes
                task.ownerCorrected.insert(.duration)
                changed = true
            }
        }
        var changes = [DomainChange]()
        let next = Self.status(of: state, keeping: task.status)
        if next != task.status {
            task.status = next
            task.completedAt = next == .completed ? now : nil
            if task.origin == .extracted { task.ownerCorrected.insert(.status) }
            changed = true
            material = true
            switch next {
            case .completed: changes.append(.taskCompleted(id))
            case .cancelled: changes.append(.taskCancelled(id))
            case .open, .inProgress, .blocked: break
            }
        }
        guard changed else { return [] }
        if material { task.changeSequence += 1 }
        task.updatedAt = now
        try records.update(task)
        return [.taskChanged(id, material: material)] + changes
    }

    /// A task's lifecycle from its canonical state: any effective completion means completed, otherwise any
    /// effective cancellation means cancelled, otherwise the status register (open when unset). A conflicted
    /// register keeps `current` when it is a candidate.
    static func status(of state: EntityState, keeping current: TaskStatus?) -> TaskStatus {
        let terminals = state.effectiveTerminals
        if terminals.contains(where: { $0.verb == .complete }) { return .completed }
        if terminals.contains(where: { $0.verb == .cancel }) { return .cancelled }
        let keep = current.flatMap(WireValues.status).map { FieldValue.set(.string($0)) }
        guard let value = FieldChanges.resolve(state.fields["status"], keeping: keep), case .set(let wire) = value
        else { return .open }
        return WireValues.taskStatus(wire) ?? .open
    }

    // MARK: Ideas

    func idea(
        _ key: EntityKey, _ state: EntityState, _ fields: FieldChanges, _ records: any RecordWriting, _ now: Date
    ) throws -> [DomainChange] {
        guard state.exists else { return [] }
        let id = IdeaID(key.id.rawValue)
        guard var idea = try records.get(Idea.self, id: id) else {
            let original = fields.text("original_text", keeping: nil) ?? ""
            let captureID = fields.text("capture_id", keeping: nil).map(CaptureID.init)
            var idea = Idea(
                id: id, originalCapture: original, captureID: captureID,
                summary: fields.text("summary", keeping: nil),
                tags: state.tags.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) },
                priority: fields.value("priority", keeping: nil).flatMap(WireValues.priority) ?? .normal,
                estimatedMinutes: fields.integer("estimated_minutes", keeping: nil), now: now)
            idea.notes = fields.text("notes", keeping: nil) ?? ""
            idea.deadline = fields.value("deadline", keeping: nil).flatMap(WireValues.deadline)
            idea.lifecycle = fields.value("lifecycle", keeping: nil).flatMap(WireValues.ideaLifecycle) ?? .inbox
            try records.insert(idea)
            // Link the capture the idea came from, when Core already holds it.
            if let captureID, var capture = try records.get(Capture.self, id: captureID), capture.resultingIdeaID == nil
            {
                capture.resultingIdeaID = id
                capture.updatedAt = now
                try records.update(capture)
            }
            return [.ideaChanged(id)]
        }
        var changed = false
        if fields.touched("summary"), let summary = fields.display("summary", current: idea.summary),
            summary != idea.summary
        {
            idea.summary = summary
            changed = true
        }
        if fields.touched("notes"), let notes = fields.text("notes", keeping: .string(idea.notes)), notes != idea.notes
        {
            idea.notes = notes
            changed = true
        }
        if fields.touched("priority"),
            let priority = fields.value("priority", keeping: .string(idea.priority.rawValue)).flatMap(
                WireValues.priority), priority != idea.priority
        {
            idea.priority = priority
            changed = true
        }
        if fields.touched("deadline") {
            let current = idea.deadline.flatMap { try? WireValues.deadline($0) }
            let deadline = fields.value("deadline", keeping: current).flatMap(WireValues.deadline)
            if deadline != idea.deadline {
                idea.deadline = deadline
                changed = true
            }
        }
        if fields.touched("estimated_minutes") {
            let minutes = fields.integer(
                "estimated_minutes", keeping: idea.estimatedMinutes.map { .integer(Int64($0)) })
            if minutes != idea.estimatedMinutes {
                idea.estimatedMinutes = minutes
                changed = true
            }
        }
        if fields.touched("lifecycle"),
            let lifecycle = fields.value("lifecycle", keeping: .string(WireValues.lifecycle(idea.lifecycle))).flatMap(
                WireValues.ideaLifecycle), lifecycle != idea.lifecycle
        {
            idea.lifecycle = lifecycle
            if lifecycle != .availableForPlanning {
                idea.unschedulableReason = nil
                idea.unschedulableCount = 0
            }
            changed = true
        }
        let tags = state.tags
        if tags != Set(idea.tags) {
            idea.tags = tags.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
            changed = true
        }
        guard changed else { return [] }
        idea.updatedAt = now
        try records.update(idea)
        return [.ideaChanged(id)]
    }

    // MARK: Captures

    /// A device's capture becomes Core's record once: an original never changes. Shared items also become the news
    /// item R1 makes for them; an idea capture's idea is the device's own `idea.create`.
    func capture(
        _ key: EntityKey, _ state: EntityState, _ principal: Principal, _ records: any RecordWriting, _ now: Date
    ) throws -> [DomainChange] {
        let id = CaptureID(key.id.rawValue)
        guard state.exists, try records.get(Capture.self, id: id) == nil else { return [] }
        let fields = FieldChanges(state: state, previous: nil)
        guard let kind = fields.value("kind", keeping: nil).flatMap(WireValues.captureKind),
            let channel = fields.value("source", keeping: nil).flatMap(WireValues.captureChannel)
        else { return [] }
        var capture = Capture(
            id: id, kind: kind, text: fields.text("text", keeping: nil), url: fields.text("url", keeping: nil),
            channel: channel, principal: principal, requestID: nil, now: now)
        if let captured = fields.value("captured_ms", keeping: nil), case .integer(let milliseconds) = captured {
            capture.capturedAt = WireValues.date(milliseconds)
        }
        switch kind {
        case .idea:
            break
        case .text, .link, .sharedAppleNews:
            capture.resultingNewsID =
                try CaptureService.sharedNews(
                    for: capture, title: fields.text("title", keeping: nil), now: now, in: records
                ).id
        }
        capture.processing = .processed
        try records.insert(capture)
        return []
    }

    // MARK: Preferences

    func preference(
        _ key: EntityKey, _ state: EntityState, _ fields: FieldChanges, _ records: any RecordWriting, _ now: Date
    ) throws -> [DomainChange] {
        guard fields.touched("value") else { return [] }
        let preferenceKey = PreferenceKey(key.id.rawValue)
        let existing = try records.first(
            Preference.self, RecordQuery.all.filter("key", equals: preferenceKey.rawValue))
        let current = existing.flatMap { try? WireValues.preference($0.value, key: preferenceKey) }
        guard let wire = fields.value("value", keeping: current), let value = WireValues.preferenceValue(wire) else {
            return []
        }
        if var existing {
            guard existing.value != value || existing.origin != .explicit || !existing.confirmed else { return [] }
            existing.value = value
            existing.origin = .explicit
            existing.confirmed = true
            existing.updatedAt = now
            try records.update(existing)
        } else {
            try records.insert(Preference(key: preferenceKey, value: value, origin: .explicit, now: now))
        }
        return [.preferenceChanged(preferenceKey)]
    }

    // MARK: Deletion

    /// A committed deletion removes Core's record of the item, removes it from stored briefs and plans and is
    /// audited. Each item is deleted by its own operation: a device deleting a capture and its idea sends both
    /// deletions.
    func delete(_ key: EntityKey, by principal: Principal, _ records: any RecordWriting, _ now: Date) throws
        -> [DomainChange]
    {
        let label: String
        let changes: [DomainChange]
        // The item's title, which stored plans quote in their notes.
        let titles: Set<String>
        switch key.type {
        case .task:
            let id = TaskID(key.id.rawValue)
            guard let task = try records.get(LisaTask.self, id: id) else { return [] }
            try records.delete(LisaTask.self, id: id)
            label = "tasks"
            titles = [task.title]
            changes = [.taskCancelled(id)]
        case .idea:
            let id = IdeaID(key.id.rawValue)
            guard let idea = try records.get(Idea.self, id: id) else { return [] }
            try records.delete(Idea.self, id: id)
            label = "ideas"
            titles = [idea.summary]
            changes = [.ideaChanged(id)]
        case .capture:
            let id = CaptureID(key.id.rawValue)
            guard try records.get(Capture.self, id: id) != nil else { return [] }
            try records.delete(Capture.self, id: id)
            label = "captures"
            titles = []
            changes = []
        case .preference, .planBlock, .reminder, .proposal, .conflict:
            return []
        }
        _ = try DeletionService.markBriefsStale(referencing: [key.id.rawValue], at: now, in: records)
        try DeletionService.removeFromPlans(citing: [key.id.rawValue], titles: titles, at: now, in: records)
        try records.insert(
            AuditEvent(
                action: "data.deleted", actor: principal, at: now, affected: ["\(label):\(key.id.rawValue)"],
                outcome: .succeeded, detail: "1 record(s)"))
        return changes
    }
}

/// The register fields of a new state, against the state before.
struct FieldChanges {
    let state: EntityState
    let previous: EntityState?

    /// Whether the operation changed the field's register.
    func touched(_ field: String) -> Bool { previous?.fields[field] != state.fields[field] }

    /// The value Core's record takes for a field: the agreed value, or for a conflict the value the record holds
    /// (`keeping`) when it is a candidate, else the first candidate in display order. The choice carries no
    /// authority: the conflict stays in the canonical state until the owner resolves it. Nil when cleared or unset.
    /// A record value that cannot travel is never a candidate, so callers pass nil for it rather than fail: the
    /// projection must succeed for every state the reducer produces (R2-DEC-11).
    func value(_ field: String, keeping current: CanonicalValue?) -> CanonicalValue? {
        guard case .set(let value)? = Self.resolve(state.fields[field], keeping: current.map(FieldValue.set)) else {
            return nil
        }
        return value
    }

    static func resolve(_ register: FieldRegister?, keeping current: FieldValue?) -> FieldValue? {
        guard let register else { return nil }
        if let agreed = register.value { return agreed }
        if let current, register.values.contains(current) { return current }
        return register.values.first
    }

    func text(_ field: String, keeping current: CanonicalValue?) -> String? {
        guard case .string(let text)? = value(field, keeping: current) else { return nil }
        return text
    }

    /// A display field (a title or summary). Its register holds the leading characters Core sent, so the value that
    /// renders Core's `current` text keeps the whole text.
    func display(_ field: String, current: String) -> String? {
        let rendered = WireValues.display(current, maximumBytes: WireValues.titleBytes)
        guard let text = text(field, keeping: .string(rendered)) else { return nil }
        return text == rendered ? current : text
    }

    func integer(_ field: String, keeping current: CanonicalValue?) -> Int? {
        guard case .integer(let number)? = value(field, keeping: current) else { return nil }
        return Int(exactly: number)
    }

    func boolean(_ field: String, keeping current: CanonicalValue?) -> Bool? {
        guard case .boolean(let flag)? = value(field, keeping: current) else { return nil }
        return flag
    }
}
