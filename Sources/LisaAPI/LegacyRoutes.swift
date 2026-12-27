// The frozen v1 route families Core converts (R2 plan §5.2): tasks, ideas, captures, preferences, the agenda actions
// on plan blocks, reminders, notifications and event proposals, notification receipts, the device's own registration
// (its push token, notification status and preferences, and its removal at its own request), and the guarded jobs: a
// brief's regeneration and a captured page's retrieval (LegacyJobs.swift). Each keeps R1's validation, its order of
// checks and its answers; the children are LisaCoreDomain's `LegacyChildren`, and what schema 1 cannot carry (a task's
// confirmation, a whole title or summary, a capture's request key, a completed reminder, a confirmed match, a device's
// receipts and registration, R1's audit records) is written to Core's records in the same step.

import Foundation
import LisaAPIContract
import LisaAgenda
import LisaCoreDomain
import LisaCoreLedger
import LisaDelivery
import LisaDevices
import LisaDomain
import LisaMerge
import LisaOwnerData
import LisaPlanning
import LisaPorts
import LisaSyncProtocol
import LisaTime

/// A step of a conversion: what one of R1's own transactions did for the request. It returns the request's answer when
/// it stops the request before deciding anything.
typealias LegacyStep = (inout LegacyRun) throws -> LegacyAnswer?

/// A frozen request's conversion: an answer found before any step (a malformed or invalid request), or its steps.
struct LegacyPlan {
    var refusal: LegacyAnswer?
    var steps: [LegacyStep] = []

    static func refused(_ answer: LegacyAnswer) -> LegacyPlan { LegacyPlan(refusal: answer) }
}

/// A frozen v1 route whose changes Core converts.
enum LegacyFamily: Hashable, Sendable {
    case createTask
    case updateTask(String)
    case updateIdea(String)
    case capture
    case preferences
    case planBlock(plan: String, block: String)
    case reminder(String)
    case notification(String)
    case proposal(String)
    case receipts
    case brief
    case retrieval(String)
    case pushRegistration
    case notificationStatus
    case devicePreferences
    case removeDevice(String)

    init?(_ route: APIRoute) {
        switch route {
        case .createTask: self = .createTask
        case .updateTask(let id): self = .updateTask(id)
        case .updateIdea(let id): self = .updateIdea(id)
        case .capture: self = .capture
        case .updatePreferences: self = .preferences
        case .planBlockAction(let plan, let block): self = .planBlock(plan: plan, block: block)
        case .reminderAction(let id): self = .reminder(id)
        case .notificationAction(let id): self = .notification(id)
        case .proposalAction(let id): self = .proposal(id)
        case .notificationReceipts: self = .receipts
        case .regenerateBrief: self = .brief
        case .retrieveCapture(let id): self = .retrieval(id)
        case .pushRegistration: self = .pushRegistration
        case .notificationStatus: self = .notificationStatus
        case .updateDeviceNotificationPreferences: self = .devicePreferences
        case .removeDevice(let id): self = .removeDevice(id)
        default: return nil
        }
    }

    /// The route's discriminator in its children's bodies and identities.
    var discriminator: String {
        switch self {
        case .createTask: "v1_task_create"
        case .updateTask: "v1_task_update"
        case .updateIdea: "v1_idea_update"
        case .capture: "v1_capture"
        case .preferences: "v1_preferences"
        case .planBlock: "v1_plan_block"
        case .reminder: "v1_reminder"
        case .notification: "v1_notification"
        case .proposal: "v1_proposal"
        case .receipts: "v1_notification_receipts"
        case .brief: "v1_brief_regenerate"
        case .retrieval: "v1_capture_retrieve"
        case .pushRegistration: "v1_push_registration"
        case .notificationStatus: "v1_notification_status"
        case .devicePreferences: "v1_device_preferences"
        case .removeDevice: "v1_device_remove"
        }
    }

    var noun: String {
        switch self {
        case .createTask, .updateTask: "task"
        case .updateIdea: "idea"
        case .capture: "capture"
        case .preferences: "preference"
        case .planBlock: "plan"
        case .reminder: "reminder"
        case .notification, .receipts: "notification"
        case .proposal: "event proposal"
        case .brief: "brief"
        case .retrieval: "capture"
        case .pushRegistration, .notificationStatus, .devicePreferences, .removeDevice: "device"
        }
    }

    /// The answer to a change schema 1 cannot carry.
    static var unsupported: LegacyAnswer {
        .upgrade("Lisa Core cannot take this change from this app; an updated Lisa app is needed")
    }

    // MARK: Plans

    func plan(_ request: LegacyRequest) -> LegacyPlan {
        if let body = request.body, body.count > APIVersioning.maxRequestBytes {
            return .refused(
                .error(
                    APIErrorBody(
                        code: .payloadTooLarge,
                        message: "the request body exceeds \(APIVersioning.maxRequestBytes) bytes")))
        }
        do {
            switch self {
            case .createTask: return try Self.createTask(try Self.decode(TaskCreateRequest.self, request))
            case .updateTask(let id): return Self.updateTask(id, try Self.decode(TaskPatchRequest.self, request))
            case .updateIdea(let id): return Self.updateIdea(id, try Self.decode(IdeaPatchRequest.self, request))
            case .capture: return try Self.capture(try Self.decode(CaptureRequestDTO.self, request), request)
            case .preferences: return try Self.preferences(try Self.decode(PreferencesPatchRequest.self, request))
            case .planBlock(let plan, let block):
                return try Self.planBlock(PlanID(plan), block, try Self.decode(PlanBlockActionRequest.self, request))
            case .reminder(let id):
                return try Self.reminder(ReminderID(id), try Self.decode(ReminderActionRequest.self, request))
            case .notification(let id):
                return try Self.notification(
                    NotificationID(id), try Self.decode(NotificationActionRequest.self, request))
            case .proposal(let id):
                return try Self.proposal(ProposalID(id), try Self.decode(ProposalActionRequest.self, request))
            case .receipts: return try Self.receipts(try Self.decode(NotificationReceiptsRequest.self, request))
            case .brief: return try Self.brief(request)
            // Its checks, its reading and its answer are `LegacyConverter.retrieve`'s, which takes this refusal.
            case .retrieval: return LegacyPlan()
            case .pushRegistration:
                return try Self.pushRegistration(try Self.decode(PushRegistrationRequest.self, request))
            case .notificationStatus:
                return try Self.notificationStatus(try Self.decode(NotificationStatusRequest.self, request))
            case .devicePreferences:
                return Self.devicePreferences(try Self.decode(DeviceNotificationPreferencesPatch.self, request))
            case .removeDevice(let id): return Self.removeDevice(DeviceID(id), request)
            }
        } catch {
            return .refused(.error(ErrorMapping.body(for: error)))
        }
    }

    static func decode<T: Decodable>(_ type: T.Type, _ request: LegacyRequest) throws -> T {
        guard let body = request.body, !body.isEmpty else {
            throw APIFailure.invalid("a JSON request body is required")
        }
        do {
            return try APIJSON.decoder().decode(type, from: body)
        } catch {
            throw APIFailure.invalid("the request body does not match the documented schema for this route")
        }
    }

    // MARK: Tasks

    static func createTask(_ body: TaskCreateRequest) throws -> LegacyPlan {
        let deadline = try APIRouter.deadline(body.deadline, field: "deadline")
        let title = try TaskService.validTitle(body.title)
        try TaskService.validateMinutes(body.estimatedMinutes)
        let notes = body.notes ?? ""
        let priority = body.priority.flatMap { TaskPriority(rawValue: $0.rawValue) } ?? .normal
        let splittable = body.splittable ?? false
        return LegacyPlan(steps: [
            { run in
                let entity = run.createdEntity()
                let child: LegacyChild
                do {
                    child = try LegacyChildren.createTask(
                        entity, title: title, notes: notes, priority: priority, deadline: deadline,
                        estimatedMinutes: body.estimatedMinutes, splittable: splittable)
                } catch let error as DomainError {
                    return .error(ErrorMapping.body(for: error))
                }
                try run.decide([child])
                let id = TaskID(entity.rawValue)
                var task = try run.records.require(LisaTask.self, id: id)
                // The operation carries the title's display text; Core keeps the whole title, as R1 did.
                if task.title != title {
                    task.title = title
                    task = try run.records.update(task)
                }
                try run.audit(
                    "task.created", id.rawValue, "status=\(task.status.rawValue) revision=\(task.revision)")
                return nil
            }
        ])
    }

    static func updateTask(_ id: String, _ body: TaskPatchRequest) -> LegacyPlan {
        let taskID = TaskID(id)
        let correction: LegacyStep = { run in
            guard let current = try run.records.get(LisaTask.self, id: taskID) else {
                return .error(APIFailure.notFound("the task").body)
            }
            guard current.revision.value == body.expectedRevision else {
                return .error(
                    APIFailure.conflict("the task changed since it was read", currentRevision: current.revision.value)
                        .body)
            }
            let key = try LegacyFamily.canonicalKey(.task, id)
            let change: TaskCorrection
            let child: LegacyChild?
            do {
                change = TaskCorrection(
                    title: body.title, notes: body.notes,
                    priority: body.priority.flatMap { TaskPriority(rawValue: $0.rawValue) },
                    deadline: try APIRouter.deadline(body.deadline, field: "deadline"),
                    clearDeadline: body.clearDeadline ?? false, estimatedMinutes: body.estimatedMinutes,
                    confirmation: body.confirmation.flatMap { Confirmation(rawValue: $0.rawValue) })
                guard change != TaskCorrection() else { return nil }
                try TaskService.validateMinutes(change.estimatedMinutes)
                child = try LegacyChildren.updateTask(
                    key.id, title: try change.title.map(TaskService.validTitle), notes: change.notes,
                    priority: change.priority, deadline: change.deadline, clearDeadline: change.clearDeadline,
                    estimatedMinutes: change.estimatedMinutes, precondition: body.expectedRevision)
            } catch {
                return .error(ErrorMapping.body(for: error))
            }
            try run.decide(child.map { [$0] } ?? [])
            var task = try run.records.require(LisaTask.self, id: taskID)
            // Schema 1 does not carry a confirmation: it stays at Core, with R1's mark and follow-up.
            if let confirmation = change.confirmation, confirmation != task.confirmation {
                task.confirmation = confirmation
                task.ownerCorrected.insert(.confirmation)
                task.changeSequence += 1
                task.updatedAt = run.now
                task = try run.records.update(task)
                try run.context.followUp(try CoreFollowUps.encode(.taskChanged(taskID, material: true)))
            }
            try run.audit(
                "task.corrected", taskID.rawValue, "status=\(task.status.rawValue) revision=\(task.revision)")
            return nil
        }
        let transition: LegacyStep = { run in
            guard let status = body.status.flatMap({ TaskStatus(rawValue: $0.rawValue) }) else { return nil }
            let task = try run.records.require(LisaTask.self, id: taskID)
            guard status != task.status else { return nil }
            // R1's lifecycle rule first: a refused transition keeps the committed correction.
            var probe = task
            do {
                try probe.transition(to: status, at: run.now)
            } catch {
                return .error(ErrorMapping.body(for: error))
            }
            let key = try LegacyFamily.canonicalKey(.task, id)
            guard let state = try run.context.state(of: key) else {
                throw CoreLedgerError.corrupt("\(key) has no canonical state")
            }
            try run.decide(LegacyChildren.taskStatus(status, of: state, precondition: body.expectedRevision))
            let saved = try run.records.require(LisaTask.self, id: taskID)
            try run.audit(
                "task.\(status.rawValue)", taskID.rawValue,
                "status=\(saved.status.rawValue) revision=\(saved.revision)")
            return nil
        }
        return LegacyPlan(steps: [correction, transition])
    }

    // MARK: Ideas

    static func updateIdea(_ id: String, _ body: IdeaPatchRequest) -> LegacyPlan {
        let ideaID = IdeaID(id)
        let edit: LegacyStep = { run in
            guard let current = try run.records.get(Idea.self, id: ideaID) else {
                return .error(APIFailure.notFound("the idea").body)
            }
            guard current.revision.value == body.expectedRevision else {
                return .error(
                    APIFailure.conflict("the idea changed since it was read", currentRevision: current.revision.value)
                        .body)
            }
            let key = try LegacyFamily.canonicalKey(.idea, id)
            guard let state = try run.context.state(of: key) else {
                throw CoreLedgerError.corrupt("\(key) has no canonical state")
            }
            let summary: String?
            var children = [LegacyChild]()
            do {
                let change = IdeaEdit(
                    summary: body.summary, tags: body.tags, notes: body.notes,
                    priority: body.priority.flatMap { TaskPriority(rawValue: $0.rawValue) },
                    estimatedMinutes: body.estimatedMinutes,
                    deadline: try APIRouter.deadline(body.deadline, field: "deadline"),
                    clearDeadline: body.clearDeadline ?? false)
                guard change != IdeaEdit() else { return nil }
                try TaskService.validateMinutes(change.estimatedMinutes)
                summary = change.summary.flatMap(IdeaService.summary)
                if let update = try LegacyChildren.updateIdea(
                    key.id, summary: summary, notes: change.notes, priority: change.priority,
                    estimatedMinutes: change.estimatedMinutes, deadline: change.deadline,
                    clearDeadline: change.clearDeadline, precondition: body.expectedRevision)
                {
                    children.append(update)
                }
                if let tags = change.tags {
                    children += try LegacyChildren.ideaTags(
                        IdeaService.tags(tags), of: state, precondition: body.expectedRevision)
                }
            } catch {
                return .error(ErrorMapping.body(for: error))
            }
            try run.decide(children)
            var idea = try run.records.require(Idea.self, id: ideaID)
            // The operation carries the summary's display text; Core keeps R1's whole summary.
            if let summary, idea.summary != summary {
                idea.summary = summary
                idea = try run.records.update(idea)
            }
            try run.audit("idea.edited", ideaID.rawValue, "lifecycle=\(idea.lifecycle.rawValue)")
            return nil
        }
        let move: LegacyStep = { run in
            guard let lifecycle = body.lifecycle.flatMap({ IdeaLifecycle(rawValue: $0.rawValue) }) else { return nil }
            let idea = try run.records.require(Idea.self, id: ideaID)
            guard lifecycle != idea.lifecycle else { return nil }
            var probe = idea
            do {
                try probe.transition(to: lifecycle, at: run.now)
            } catch {
                return .error(ErrorMapping.body(for: error))
            }
            let key = try LegacyFamily.canonicalKey(.idea, id)
            guard let state = try run.context.state(of: key) else {
                throw CoreLedgerError.corrupt("\(key) has no canonical state")
            }
            let child = LegacyChildren.ideaLifecycle(lifecycle, of: state, precondition: body.expectedRevision)
            try run.decide(child.map { [$0] } ?? [])
            try run.audit("idea.\(lifecycle.rawValue)", ideaID.rawValue, "")
            return nil
        }
        return LegacyPlan(steps: [edit, move])
    }

    // MARK: Captures

    static func capture(_ body: CaptureRequestDTO, _ request: LegacyRequest) throws -> LegacyPlan {
        guard let kind = CaptureKind(rawValue: body.kind.rawValue),
            let channel = CaptureChannel(rawValue: body.channel.rawValue)
        else { throw APIFailure.invalid("unknown capture kind or channel") }
        let (text, url) = try CaptureService.inputs(
            CaptureRequest(
                kind: kind, text: body.text, url: body.url, title: body.title, channel: channel,
                requestID: request.requestID))
        let title = body.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        return LegacyPlan(steps: [
            { run in
                // R1's own deduplication: the caller's request key names an earlier capture.
                if let existing = try LegacyFamily.deduplicated(request, run.records) {
                    return try LegacyFamily.shown(existing, status: 200, created: false)
                }
                let captureEntity = run.createdEntity()
                let original = text ?? url ?? ""
                var children: [LegacyChild]
                do {
                    children = [
                        try LegacyChildren.capture(
                            captureEntity, kind: kind, channel: channel, text: text, url: url, title: title,
                            capturedMilliseconds: run.context.nowMilliseconds)
                    ]
                    if kind == .idea {
                        children.append(
                            try LegacyChildren.captureIdea(
                                run.createdEntity(1), capture: captureEntity, originalText: original))
                    }
                } catch let error as DomainError {
                    return .error(ErrorMapping.body(for: error))
                }
                let ideaEntity = kind == .idea ? run.createdEntity(1) : nil
                try run.decide(children)
                let captureID = CaptureID(captureEntity.rawValue)
                var capture = try run.records.require(Capture.self, id: captureID)
                // R1's request key stays with the capture, so a later identical request finds it.
                capture.requestID = request.requestID
                try run.records.update(capture)
                if let ideaEntity {
                    var idea = try run.records.require(Idea.self, id: IdeaID(ideaEntity.rawValue))
                    // R1 keeps the captured words whole as the new idea's summary.
                    if idea.summary != original {
                        idea.summary = original
                        try run.records.update(idea)
                    }
                }
                try run.audit(
                    "capture.saved", captureID.rawValue, "kind=\(kind.rawValue) channel=\(channel.rawValue)")
                return nil
            }
        ])
    }

    /// The earlier capture R1's deduplication finds under the request's key: the caller and its request ID.
    static func deduplicated(_ request: LegacyRequest, _ records: any RecordReading) throws -> Capture? {
        try records.first(
            Capture.self,
            RecordQuery.all.filter(
                "request_id", equals: Capture.requestKey(principal: request.principal, requestID: request.requestID)))
    }

    /// A capture's answer and the items it shows.
    static func shown(_ capture: Capture, status: Int, created: Bool) throws -> LegacyAnswer {
        var showing = [EntityKey(.capture, try EntityReference(capture.id.rawValue))]
        if let idea = capture.resultingIdeaID, let reference = try? EntityReference(idea.rawValue) {
            showing.append(EntityKey(.idea, reference))
        }
        return LegacyAnswer(
            status: status, body: LegacyAnswer.encoded(DTOMapping.capture(capture, created: created)),
            showing: showing)
    }

    // MARK: Preferences

    static func preferences(_ body: PreferencesPatchRequest) throws -> LegacyPlan {
        guard !body.changes.isEmpty, body.changes.count <= 50 else {
            throw APIFailure.invalid("send between 1 and 50 changes", field: "changes")
        }
        return LegacyPlan(
            steps: body.changes.map { change -> LegacyStep in { run in try LegacyFamily.preference(change, &run) } })
    }

    /// One change: R1's checks in R1's order, then `preference.set`.
    static func preference(_ change: PreferenceChange, _ run: inout LegacyRun) throws -> LegacyAnswer? {
        let key = PreferenceKey(change.key)
        let known = key.isConsequential || ProjectionAllowlist.deviceMayWrite(preferenceKey: key.rawValue)
        guard let wire = change.value else {
            // Removing a synced value and confirming an inferred one are owner administration at Core in R2.
            return .error(
                APIErrorBody(
                    code: .forbidden,
                    message: change.confirm == true
                        ? "an inferred preference can be confirmed only by the owner on the host"
                        : "a preference can be deleted only by the owner on the host"))
        }
        if key.isConsequential {
            return .error(
                APIErrorBody(code: .forbidden, message: "\(key.rawValue) can only be changed by the owner on the host"))
        }
        let value = DTOMapping.preferenceValue(wire)
        do {
            try PreferenceService.validate(key, value)
        } catch {
            return .error(
                known
                    ? APIErrorBody(
                        code: .invalidRequest, message: "\(key.rawValue) has a value this preference does not accept",
                        field: key.rawValue)
                    : APIErrorBody(code: .invalidRequest, message: "the preference key is not supported", field: "key"))
        }
        guard ProjectionAllowlist.deviceMayWrite(preferenceKey: key.rawValue) else {
            return .error(
                APIErrorBody(code: .forbidden, message: "\(key.rawValue) can only be changed by the owner on the host"))
        }
        let child: LegacyChild
        do {
            child = try LegacyChildren.setPreference(key, value, precondition: change.expectedRevision)
        } catch {
            return .error(
                APIErrorBody(
                    code: .invalidRequest, message: "\(key.rawValue) is too long to sync to paired devices",
                    field: key.rawValue))
        }
        if let expected = change.expectedRevision,
            let existing = try run.records.first(
                Preference.self, RecordQuery.all.filter("key", equals: key.rawValue)),
            existing.revision.value != expected
        {
            return .error(
                APIErrorBody(
                    code: .conflict, message: "the item changed since it was read; reload it and try again",
                    currentRevision: existing.revision.value))
        }
        try run.decide([child])
        try run.audit("preference.set", key.rawValue, "ordinary")
        return nil
    }

    // MARK: Plan blocks

    /// R1's body rules first: a new placement is given only to move a block, and a move needs both ends.
    static func planBlock(_ planID: PlanID, _ blockID: String, _ body: PlanBlockActionRequest) throws -> LegacyPlan {
        var placement: (start: Date, end: Date)?
        let verb: SyncVerb
        switch body.action {
        case .move:
            guard let start = body.start else {
                throw APIFailure.invalid("start is required to move a block", field: "start")
            }
            guard let end = body.end else { throw APIFailure.invalid("end is required to move a block", field: "end") }
            placement = (start, end)
            verb = .adjust
        case .accept, .lock, .reject, .complete, .defer:
            if body.start != nil || body.end != nil {
                throw APIFailure.invalid(
                    "start and end are given only to move a block", field: body.start != nil ? "start" : "end")
            }
            verb =
                switch body.action {
                case .accept: .accept
                case .lock: .lock
                case .reject: .reject
                case .complete: .complete
                default: .deferBlock
                }
        }
        return LegacyPlan(steps: [
            { run in
                try LegacyFamily.blockAction(
                    verb, planID, blockID, placement: placement, expected: body.expectedRevision, &run)
            }
        ])
    }

    /// One block action: R1's checks in R1's order (with a move's rules over Core's plan and calendar and the owner's
    /// effective settings), then the work's planning action. Core's projection changes the plan and audits it.
    static func blockAction(
        _ verb: SyncVerb, _ planID: PlanID, _ blockID: String, placement: (start: Date, end: Date)?, expected: Int64,
        _ run: inout LegacyRun
    ) throws -> LegacyAnswer? {
        guard let plan = try run.records.get(Plan.self, id: planID) else {
            return .error(
                ErrorMapping.body(for: StoreError.notFound(collection: Plan.collectionName, id: planID.rawValue)))
        }
        guard plan.revision.value == expected else {
            return .error(
                ErrorMapping.body(
                    for: StoreError.conflict(
                        collection: Plan.collectionName, id: planID.rawValue, expected: Revision(expected),
                        actual: plan.revision)))
        }
        guard let block = plan.blocks.first(where: { $0.blockID == blockID }) else {
            return .error(ErrorMapping.body(for: StoreError.notFound(collection: "plan blocks", id: blockID)))
        }
        guard block.kind != .fixedEvent else {
            return .error(
                ErrorMapping.body(
                    for: DomainError.notPermitted("calendar events are changed in the calendar, not in the plan")))
        }
        var change: TimeRange?
        if let placement {
            let owner = try run.ownerSettings()
            let zone = plan.zone.timeZone
            do {
                guard plan.zone == owner.zone else {
                    throw PlanBlockMoveRefusal.otherTimeZone(zone: plan.zone.identifier)
                }
                guard plan.localDate >= ZoneRules.localDate(for: run.now, in: owner.zone.timeZone) else {
                    throw PlanBlockMoveRefusal.dayHasPassed(date: plan.localDate.iso)
                }
                let calendar = try PlanService.calendar(on: plan.localDate, zone: zone, now: run.now, in: run.records)
                change = try PlanBlockMove.moved(
                    block, start: placement.start, end: placement.end, among: plan.blocks, calendar: calendar.0,
                    on: plan.localDate, in: zone
                ).range
            } catch let refusal as PlanBlockMoveRefusal {
                return .error(ErrorMapping.body(for: refusal))
            }
        }
        // Core acts on work it holds: a block of deleted work is gone for v1.
        guard let key = LegacyChildren.work(of: block.subject) else { return Self.unsupported }
        let revision: Revision?
        switch block.subject {
        case .task(let id): revision = try run.records.get(LisaTask.self, id: id)?.revision
        case .idea(let id): revision = try run.records.get(Idea.self, id: id)?.revision
        case .occurrence: revision = nil
        }
        guard let revision else { return .deleted(key.type.rawValue) }
        guard let state = try run.context.state(of: key) else {
            throw CoreLedgerError.corrupt("\(key) has no canonical state")
        }
        guard
            let child = LegacyChildren.planning(
                verb, change: change, block: block, of: plan, work: state, revision: revision.value)
        else { return Self.unsupported }
        try run.decide([child])
        return nil
    }

    // MARK: Reminders and notifications

    static func reminder(_ id: ReminderID, _ body: ReminderActionRequest) throws -> LegacyPlan {
        guard let action = ReminderAction(rawValue: body.action.rawValue) else {
            throw APIFailure.invalid("unknown action")
        }
        return LegacyPlan(steps: [
            reminderAction(id, action, expected: body.expectedRevision), reminderTask(id, action),
        ])
    }

    /// R1's reminder action: its checks, then the occurrence's canonical action, whose projection records it at Core.
    /// Schema 1 closes a completed reminder's occurrence as acknowledged; the reminder keeps R1's completed state.
    static func reminderAction(_ id: ReminderID, _ action: ReminderAction, expected: Int64?) -> LegacyStep {
        { run in
            guard let reminder = try run.records.get(Reminder.self, id: id) else {
                return .error(
                    ErrorMapping.body(for: StoreError.notFound(collection: Reminder.collectionName, id: id.rawValue)))
            }
            if let expected, reminder.revision.value != expected {
                return .error(
                    ErrorMapping.body(
                        for: StoreError.conflict(
                            collection: Reminder.collectionName, id: id.rawValue, expected: Revision(expected),
                            actual: reminder.revision)))
            }
            guard !reminder.state.isTerminal else {
                return .error(
                    ErrorMapping.body(
                        for: DomainError.invalidTransition(
                            entity: "reminder", from: reminder.state.name, to: action.rawValue)))
            }
            let child: LegacyChild?
            switch action {
            case .acknowledge, .complete:
                child = LegacyChildren.reminder(.acknowledge, reminder, precondition: expected)
            case .dismiss:
                child = LegacyChildren.reminder(.dismiss, reminder, precondition: expected)
            case .snooze:
                let minutes = max(1, try run.ownerSettings().reminders.snoozeMinutes)
                child = LegacyChildren.reminder(
                    .snooze, reminder, until: run.now.addingTimeInterval(TimeInterval(minutes * 60)),
                    precondition: expected)
            }
            guard let child else { return LegacyFamily.unsupported }
            try run.decide([child])
            if action == .complete {
                var completed = try run.records.require(Reminder.self, id: id)
                completed.state = .completed(at: run.now)
                completed.updatedAt = run.now
                completed = try run.records.update(completed)
                try run.audit("reminder.complete", id.rawValue, "state=\(completed.state.name)")
            }
            return nil
        }
    }

    /// R1 completes a task reminder's task with the reminder while the task is active, by R1's transition rule; a
    /// refusal keeps the reminder's action.
    static func reminderTask(_ id: ReminderID, _ action: ReminderAction) -> LegacyStep {
        { run in
            guard action == .complete, case .task(let taskID)? = try run.records.get(Reminder.self, id: id)?.subject
            else { return nil }
            guard let task = try run.records.get(LisaTask.self, id: taskID) else {
                return .error(
                    ErrorMapping.body(
                        for: StoreError.notFound(collection: LisaTask.collectionName, id: taskID.rawValue)))
            }
            guard task.status.isActive else { return nil }
            var probe = task
            do {
                try probe.transition(to: .completed, at: run.now)
            } catch {
                return .error(ErrorMapping.body(for: error))
            }
            let key = try LegacyFamily.canonicalKey(.task, taskID.rawValue)
            guard let state = try run.context.state(of: key) else {
                throw CoreLedgerError.corrupt("\(key) has no canonical state")
            }
            try run.decide(LegacyChildren.taskStatus(.completed, of: state, precondition: nil))
            let saved = try run.records.require(LisaTask.self, id: taskID)
            try run.audit(
                "task.completed", taskID.rawValue, "status=\(saved.status.rawValue) revision=\(saved.revision)")
            return nil
        }
    }

    /// An action chosen on a delivered notification: the device's receipt first, kept when the action is refused,
    /// then a reminder's action as above, or R1's acknowledgement of another notification at Core.
    static func notification(_ id: NotificationID, _ body: NotificationActionRequest) throws -> LegacyPlan {
        guard let action = ReminderAction(rawValue: body.action.rawValue) else {
            throw APIFailure.invalid("unknown action")
        }
        let receipt: LegacyStep = { run in
            guard try run.records.get(NotificationIntent.self, id: id) != nil else {
                return .error(APIFailure.notFound("the notification").body)
            }
            try DeliveryOutbox.recordReceipt(
                notificationID: id, deviceID: run.request.device, at: run.now, in: run.records)
            return nil
        }
        let act: LegacyStep = { run in
            let intent = try run.records.require(NotificationIntent.self, id: id)
            if case .reminder(let reminder) = intent.subject {
                return try LegacyFamily.reminderAction(reminder, action, expected: nil)(&run)
            }
            guard action == .acknowledge || action == .dismiss else {
                return .error(
                    ErrorMapping.body(
                        for: DomainError.notPermitted("this notification supports only opening and acknowledging")))
            }
            try NotificationService.resolve(
                subjectKeys: [intent.subject.key], reason: "acknowledged", at: run.now, in: run.records)
            try run.audit("notification.acknowledged", id.rawValue, intent.category.rawValue)
            return nil
        }
        let task: LegacyStep = { run in
            guard case .reminder(let reminder) = try run.records.require(NotificationIntent.self, id: id).subject else {
                return nil
            }
            return try LegacyFamily.reminderTask(reminder, action)(&run)
        }
        return LegacyPlan(steps: [receipt, act, task])
    }

    /// The notifications a device reports as presented: device-local receipts, all in one transaction, so a retry
    /// never finds part of the batch recorded.
    static func receipts(_ body: NotificationReceiptsRequest) throws -> LegacyPlan {
        guard body.notificationIDs.count <= NotificationReceiptsRequest.maxNotificationIDs else {
            throw APIFailure.invalid(
                "at most \(NotificationReceiptsRequest.maxNotificationIDs) notification IDs per request",
                field: "notificationIDs")
        }
        return LegacyPlan(steps: [
            { run in
                for id in body.notificationIDs {
                    try DeliveryOutbox.recordReceipt(
                        notificationID: NotificationID(id), deviceID: run.request.device, at: run.now, in: run.records)
                }
                return nil
            }
        ])
    }

    // MARK: Event proposals

    /// R1's review of an event proposal. Schema 1 has no correction of one: it needs an updated app. A confirmed
    /// match is an acceptance in schema 1; the proposal keeps R1's match with the occurrence at Core.
    static func proposal(_ id: ProposalID, _ body: ProposalActionRequest) throws -> LegacyPlan {
        let action: ProposalAction
        switch body.action {
        case .confirmMatch:
            guard let occurrence = body.occurrenceID, !occurrence.isEmpty else {
                throw APIFailure.invalid("confirmMatch needs occurrenceID", field: "occurrenceID")
            }
            action = .confirmMatch(OccurrenceID(occurrence))
        case .dismiss:
            action = .dismiss
        case .correct:
            return .refused(.upgrade("this change needs an updated Lisa app while Lisa Core manages this data"))
        case .reportAdded:
            action = .reportAdded
        }
        return LegacyPlan(steps: [
            { run in
                guard let proposal = try run.records.get(EventProposal.self, id: id) else {
                    return .error(
                        ErrorMapping.body(
                            for: StoreError.notFound(collection: EventProposal.collectionName, id: id.rawValue)))
                }
                guard proposal.revision.value == body.expectedRevision else {
                    return .error(
                        ErrorMapping.body(
                            for: StoreError.conflict(
                                collection: EventProposal.collectionName, id: id.rawValue,
                                expected: Revision(body.expectedRevision), actual: proposal.revision)))
                }
                var matched: OccurrenceID?
                if case .confirmMatch(let occurrence) = action {
                    guard try run.records.get(CalendarOccurrence.self, id: occurrence) != nil else {
                        return .error(
                            ErrorMapping.body(
                                for: StoreError.notFound(
                                    collection: CalendarOccurrence.collectionName, id: occurrence.rawValue)))
                    }
                    matched = occurrence
                }
                // R1's transition rules first.
                var probe = proposal
                do {
                    try probe.apply(action, at: run.now)
                } catch {
                    return .error(ErrorMapping.body(for: error))
                }
                guard
                    let child = LegacyChildren.proposal(
                        action == .dismiss ? .dismiss : .accept, proposal, revision: body.expectedRevision)
                else { return LegacyFamily.unsupported }
                try run.decide([child])
                if let matched {
                    var reviewed = try run.records.require(EventProposal.self, id: id)
                    if reviewed.matchState != .matched(matched) {
                        reviewed.matchState = .matched(matched)
                        reviewed.updatedAt = run.now
                        reviewed.changeSequence += 1
                        reviewed = try run.records.update(reviewed)
                        try run.audit("proposal.reviewed", id.rawValue, "state=\(reviewed.matchState.name)")
                    }
                }
                return nil
            }
        ])
    }

    // MARK: The device's own registration

    /// A refusal of a change to the device's own registration: answered and recorded as R1 records it (`400`, `403`,
    /// `404`, `409`), in R1's words, except that the app identifier the app sent is not repeated. Any other failure,
    /// such as the device removed meanwhile (`401`), ends the transaction and is recorded nowhere, as in R1.
    static func deviceRefusal(_ error: any Error) throws -> LegacyAnswer {
        let body = ErrorMapping.body(for: error)
        guard APIRouter.isRecordable(body.code.httpStatus) else { throw error }
        switch error as? DeviceError {
        case .topicNotAllowed?:
            return .error(
                APIErrorBody(code: .forbidden, message: "the app identifier is not configured for notifications"))
        case .topicNotForApp?:
            return .error(
                APIErrorBody(code: .forbidden, message: "the app identifier is not the identifier of the paired app"))
        default:
            return .error(body)
        }
    }

    /// R1's push registration: the environment's name, then the token's form, the topic and the environment the host
    /// accepts, then the registration: present, not removed, and of the app the topic names.
    static func pushRegistration(_ body: PushRegistrationRequest) throws -> LegacyPlan {
        guard let environment = APNsEnvironment(rawValue: body.environment.rawValue) else {
            throw APIFailure.invalid("unknown environment", field: "environment")
        }
        return LegacyPlan(steps: [
            { run in
                do {
                    let token = try DeviceService.pushToken(
                        body.token, environment: environment, topic: body.topic, policy: run.pushPolicy)
                    _ = try DeviceService.registerPushToken(
                        deviceID: run.request.device, token: token, environment: environment, topic: body.topic,
                        now: run.now, in: run.records)
                } catch {
                    return try Self.deviceRefusal(error)
                }
                return nil
            }
        ])
    }

    /// R1's report of the device's notification permission: the authorization's name and at most 20 settings, then
    /// the registration.
    static func notificationStatus(_ body: NotificationStatusRequest) throws -> LegacyPlan {
        guard let authorization = NotificationAuthorization(rawValue: body.authorization.rawValue) else {
            throw APIFailure.invalid("unknown authorization", field: "authorization")
        }
        guard body.settings.count <= 20 else { throw APIFailure.invalid("at most 20 settings", field: "settings") }
        return LegacyPlan(steps: [
            { run in
                do {
                    _ = try DeviceService.reportNotificationStatus(
                        deviceID: run.request.device, authorization: authorization, settings: body.settings,
                        now: run.now, in: run.records)
                } catch {
                    return try Self.deviceRefusal(error)
                }
                return nil
            }
        ])
    }

    /// R1's change of the device's notification preferences: the registration, the categories' names, then the
    /// revision the app read. An unknown category is refused without its name: Core's answers never repeat what the
    /// app sent, where R1's named it.
    static func devicePreferences(_ body: DeviceNotificationPreferencesPatch) -> LegacyPlan {
        LegacyPlan(steps: [
            { run in
                do {
                    guard let device = try run.records.get(DeviceRegistration.self, id: run.request.device) else {
                        throw APIFailure.notFound("the device")
                    }
                    var preferences = device.preferences
                    if let enabled = body.enabled { preferences.enabled = enabled }
                    if let names = body.categories {
                        preferences.categories = Set(
                            try names.map { name in
                                guard let category = NotificationCategory(rawValue: name) else {
                                    throw APIFailure.invalid("unknown notification category", field: "categories")
                                }
                                return category
                            })
                    }
                    if let showTitles = body.showTitles { preferences.showTitles = showTitles }
                    if let allow = body.allowTimeSensitive { preferences.allowTimeSensitive = allow }
                    _ = try DeviceService.updatePreferences(
                        deviceID: run.request.device, preferences: preferences,
                        expectedRevision: Revision(body.expectedRevision), now: run.now, in: run.records)
                } catch {
                    return try Self.deviceRefusal(error)
                }
                return nil
            }
        ])
    }

    /// R1's removal of a device, which a paired device may ask only for itself (`403` for another, before anything is
    /// read). It is revoked and its pending deliveries are cancelled together; its credential stops at once.
    static func removeDevice(_ id: DeviceID, _ request: LegacyRequest) -> LegacyPlan {
        guard id == request.device else {
            return .refused(
                .error(ErrorMapping.body(for: DomainError.notPermitted("only the owner can remove another device"))))
        }
        return LegacyPlan(steps: [
            { run in
                do {
                    _ = try DeviceService.revoke(
                        deviceID: id, by: run.request.principal, now: run.now, in: run.records)
                } catch {
                    return try Self.deviceRefusal(error)
                }
                _ = try DeliveryOutbox.cancelPending(
                    recipient: .device(id), reason: "the device was removed", at: run.now, in: run.records)
                return nil
            }
        ])
    }

    // MARK: Answers

    /// v1's answer to a converted request, from Core's records after the follow-ups. An agenda answer shows calendar
    /// events and event proposals, whose deletion at Core clears no recorded answer, so it is not recorded: a retry
    /// renders it again.
    func render(_ records: any RecordReading, request: LegacyRequest, parent: Digest256) throws -> LegacyAnswer {
        switch self {
        case .createTask:
            let entity = LegacyDerivation.entity(parent: parent, route: discriminator, ordinal: 1)
            return try task(TaskID(entity.rawValue), status: 201, records)
        case .updateTask(let id):
            return try task(TaskID(id), status: 200, records)
        case .updateIdea(let id):
            guard let idea = try records.get(Idea.self, id: IdeaID(id)) else { return .deleted(noun) }
            return LegacyAnswer(
                status: 200, body: LegacyAnswer.encoded(DTOMapping.idea(idea)),
                showing: [EntityKey(.idea, try EntityReference(id))])
        case .capture:
            let entity = LegacyDerivation.entity(parent: parent, route: discriminator, ordinal: 1)
            guard let capture = try records.get(Capture.self, id: CaptureID(entity.rawValue)) else {
                return .deleted(noun)
            }
            return try Self.shown(capture, status: 201, created: true)
        case .preferences:
            return try preferenceList(status: 200, records)
        case .planBlock(let plan, _):
            guard let stored = try records.get(Plan.self, id: PlanID(plan)) else { return .deleted(noun) }
            return LegacyAnswer(status: 200, body: LegacyAnswer.encoded(DTOMapping.rundown(stored)), keepsBody: false)
        case .reminder(let id):
            guard let reminder = try records.get(Reminder.self, id: ReminderID(id)) else { return .deleted(noun) }
            return LegacyAnswer(
                status: 200, body: LegacyAnswer.encoded(DTOMapping.reminder(reminder)), keepsBody: false)
        case .notification(let id):
            let body = try Self.decode(NotificationActionRequest.self, request)
            var reminder: ReminderDTO?
            if case .reminder(let reminderID)? = try records.get(NotificationIntent.self, id: NotificationID(id))?
                .subject
            {
                reminder = try records.get(Reminder.self, id: reminderID).map(DTOMapping.reminder)
            }
            return LegacyAnswer(
                status: 200,
                body: LegacyAnswer.encoded(
                    NotificationActionResult(notificationID: id, action: body.action, reminder: reminder)),
                keepsBody: false)
        case .proposal(let id):
            guard let proposal = try records.get(EventProposal.self, id: ProposalID(id)) else { return .deleted(noun) }
            return LegacyAnswer(
                status: 200, body: LegacyAnswer.encoded(DTOMapping.proposal(proposal)), keepsBody: false)
        case .receipts:
            return LegacyAnswer(status: 204, body: Data())
        case .pushRegistration, .notificationStatus, .removeDevice:
            guard let device = try records.get(DeviceRegistration.self, id: request.device) else {
                return .deleted(noun)
            }
            return LegacyAnswer(
                status: 200, body: LegacyAnswer.encoded(DTOMapping.device(device, current: request.device)))
        case .devicePreferences:
            guard let device = try records.get(DeviceRegistration.self, id: request.device) else {
                return .deleted(noun)
            }
            return LegacyAnswer(status: 200, body: LegacyAnswer.encoded(DTOMapping.devicePreferences(device)))
        case .brief, .retrieval:
            // A job records its answer with its last transaction and is never left converted.
            throw LegacyConverterError.incomplete
        }
    }

    /// Whether a recorded answer with `status` is rendered again rather than replayed: a preferences answer shows
    /// values (consequential ones among them) that no deletion tracks, and an agenda answer calendar events and event
    /// proposals, so their successes are never recorded; a batch of receipts always answers `204` without a body; a
    /// brief's regeneration and a captured page's retrieval record their successes without what they show.
    func rendersReplay(status: Int) -> Bool {
        switch self {
        case .preferences, .planBlock, .reminder, .notification, .proposal, .receipts: (200..<300).contains(status)
        case .brief, .retrieval: status == 200
        case .createTask, .updateTask, .updateIdea, .capture: false
        case .pushRegistration, .notificationStatus, .devicePreferences, .removeDevice: false
        }
    }

    /// The answer to a retry whose recorded body is not kept: the current list for preferences, the current plan,
    /// reminder or event proposal for an agenda action, `204` again for receipts, the brief a regeneration composed as
    /// it is now, a retrieval's recorded outcome over the capture's item as it is now, the current capture while it
    /// exists (R1's earlier one when its deduplication answered, `200`), otherwise the item's deletion. Never an empty
    /// success where v1 answered with a body.
    func replay(
        status: Int, body: Data?, _ records: any RecordReading, request: LegacyRequest, parent: Digest256
    ) throws -> LegacyAnswer {
        switch self {
        case .preferences where (200..<300).contains(status):
            return try preferenceList(status: status, records)
        case .capture where status == 200:
            guard let capture = try Self.deduplicated(request, records) else { return .deleted(noun) }
            return try Self.shown(capture, status: status, created: false)
        case .capture:
            let entity = LegacyDerivation.entity(parent: parent, route: discriminator, ordinal: 1)
            guard let capture = try records.get(Capture.self, id: CaptureID(entity.rawValue)) else {
                return .deleted(noun)
            }
            return try Self.shown(capture, status: status, created: true)
        case .planBlock, .reminder, .notification, .proposal, .receipts:
            // Their refusals keep their bodies, which hold only R1's texts.
            return try render(records, request: request, parent: parent)
        case .brief where status == 200:
            return try Self.briefReplay(body, records)
        case .retrieval(let id) where status == 200:
            return try Self.retrievalReplay(id, facts: body, records)
        case .pushRegistration, .notificationStatus, .devicePreferences, .removeDevice:
            // Their bodies are kept, and no deletion clears them: a success without one shows the registration now.
            guard (200..<300).contains(status) else { throw LegacyConverterError.incomplete }
            return try render(records, request: request, parent: parent)
        case .createTask, .updateTask, .updateIdea, .preferences, .brief, .retrieval:
            return .deleted(noun)
        }
    }

    func task(_ id: TaskID, status: Int, _ records: any RecordReading) throws -> LegacyAnswer {
        guard let task = try records.get(LisaTask.self, id: id) else { return .deleted(noun) }
        return LegacyAnswer(
            status: status, body: LegacyAnswer.encoded(DTOMapping.task(task)),
            showing: [EntityKey(.task, try EntityReference(id.rawValue))])
    }

    func preferenceList(status: Int, _ records: any RecordReading) throws -> LegacyAnswer {
        let preferences = try records.find(Preference.self, RecordQuery.all.sorted(by: "key"))
        return LegacyAnswer(
            status: status, body: LegacyAnswer.encoded(preferences.map(DTOMapping.preference)), keepsBody: false)
    }

    // MARK: Refusals

    /// The answer to a child Core refused, by its code; nil for an integrity failure, which is answered `500` and
    /// recorded nowhere.
    func refusal(_ code: String) -> LegacyAnswer? {
        switch code {
        case "item_deleted":
            return .deleted(noun)
        case "invalid_value" where self == .preferences:
            return .error(
                APIErrorBody(
                    code: .forbidden, message: "this value would turn on a delivery channel the host has turned off"))
        case "conflicted":
            return .upgrade("this item has conflicting changes; an updated Lisa app is needed to resolve them")
        case "identity_conflict", "oversized":
            return nil
        default:
            if code.hasPrefix("invalid_operation") { return nil }
            return Self.unsupported
        }
    }

    /// The canonical key of a record the request changes.
    static func canonicalKey(_ type: SyncEntityType, _ id: String) throws -> EntityKey {
        guard let reference = try? EntityReference(id) else {
            throw CoreLedgerError.corrupt("a \(type.rawValue) record has an identifier devices cannot use")
        }
        return EntityKey(type, reference)
    }
}
