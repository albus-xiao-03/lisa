// The frozen v1 route families Core converts (R2 plan §5.2): tasks, ideas, captures and preferences. Each keeps R1's
// validation, its order of checks and its answers; the children are LisaCoreDomain's `LegacyChildren`, and what
// schema 1 cannot carry (a task's confirmation, a whole title or summary, a capture's request key, R1's audit records)
// is written to Core's records in the same step.

import Foundation
import LisaAPIContract
import LisaCoreDomain
import LisaCoreLedger
import LisaDomain
import LisaMerge
import LisaOwnerData
import LisaPorts
import LisaSyncProtocol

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

    init?(_ route: APIRoute) {
        switch route {
        case .createTask: self = .createTask
        case .updateTask(let id): self = .updateTask(id)
        case .updateIdea(let id): self = .updateIdea(id)
        case .capture: self = .capture
        case .updatePreferences: self = .preferences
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
        }
    }

    var noun: String {
        switch self {
        case .createTask, .updateTask: "task"
        case .updateIdea: "idea"
        case .capture: "capture"
        case .preferences: "preference"
        }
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

    // MARK: Answers

    /// v1's answer to a converted request, from Core's records after the follow-ups.
    func render(_ records: any RecordReading, parent: Digest256) throws -> LegacyAnswer {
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
        }
    }

    /// Whether a recorded answer with `status` is rendered again rather than replayed: a preferences answer shows
    /// values (consequential ones among them) that no deletion tracks, so its body is never recorded.
    func rendersReplay(status: Int) -> Bool {
        self == .preferences && (200..<300).contains(status)
    }

    /// The answer to a retry whose recorded body is not kept: the current list for preferences, the current capture
    /// while it exists (R1's earlier one when its deduplication answered, `200`), otherwise the item's deletion. Never
    /// an empty success.
    func replay(status: Int, _ records: any RecordReading, request: LegacyRequest, parent: Digest256) throws
        -> LegacyAnswer
    {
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
        case .createTask, .updateTask, .updateIdea, .preferences:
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
            return .upgrade("Lisa Core cannot take this change from this app; an updated Lisa app is needed")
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
