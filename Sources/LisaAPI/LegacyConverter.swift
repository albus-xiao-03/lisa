// Core's converter of frozen v1 changes from legacy devices (R2 plan §5.2, O-4). While Lisa Core is in charge, a change
// a paired v1 app makes never reaches R1's services: it becomes a parent, keyed by the device's scope and request ID
// with R1's fingerprint, whose children Core's ledger decides with the device as actor and projects into Core's
// records. R1's validation and answers are kept: a retry replays the recorded answer, another request under the same
// ID is `422`, and what only an updated app may do is `426`.
//
// A request converts in one transaction, in the steps R1's own transactions took for it. A step decides its children
// and writes what schema 1 cannot carry, or stops the request with a definite answer before deciding anything. A child
// Core refuses ends the transaction; the request is then converted again with the steps before it, which take the same
// identities and bytes, and the refusal's answer is recorded with them. After a conversion Core's follow-up work runs,
// then v1's answer is rendered from Core's records and recorded with the items it shows (a second transaction). A
// brief's regeneration and a captured page's retrieval are Core's guarded jobs (LegacyJobs.swift).

import Foundation
import LisaAPIContract
import LisaApplication
import LisaCoreLedger
import LisaDevices
import LisaDomain
import LisaLogging
import LisaMerge
import LisaOwnerData
import LisaPorts
import LisaSyncProtocol
import LisaTime

/// Converts legacy devices' v1 changes through Lisa Core's ledger. The host builds one in Core mode and gives it to the
/// router.
public final class LegacyConverter: Sendable {
    let ledger: CoreLedger
    let store: any RecordStore
    let clock: any WallClock
    let logger: Logger
    let configured: OwnerSettings
    let pages: CapturedPageService?
    let pushPolicy: PushRegistrationPolicy
    let followUps: @Sendable () async -> Void

    /// - Parameters:
    ///   - store: Core's records, read to render answers again.
    ///   - configured: the host's configured owner settings; Core's effective settings overlay its preferences on
    ///     them, as R1's did.
    ///   - pages: the host's reader of captured links, which the owner's reads share; without it a captured page's
    ///     retrieval is `503`, as R1 answers on a host that cannot read links.
    ///   - pushPolicy: the app identifiers and APNs environments a paired device may register a push token for, as
    ///     R1's application holds them; by default none.
    ///   - followUps: applies Core's pending follow-up work (replanning, reminders); v1 answers with the record as
    ///     stored after it, so it runs before an answer is rendered.
    public init(
        ledger: CoreLedger, store: any RecordStore, clock: any WallClock, logger: Logger, configured: OwnerSettings,
        pages: CapturedPageService? = nil,
        pushPolicy: PushRegistrationPolicy = PushRegistrationPolicy(allowedTopics: [], allowedEnvironments: []),
        followUps: @escaping @Sendable () async -> Void
    ) {
        self.ledger = ledger
        self.store = store
        self.clock = clock
        self.logger = logger
        self.configured = configured
        self.pages = pages
        self.pushPolicy = pushPolicy
        self.followUps = followUps
    }

    /// Answers one frozen request: its recorded answer, or the answer of its conversion now.
    func respond(_ request: LegacyRequest) async throws -> APIResponse {
        do {
            for _ in 0..<2 {
                if let parent = try ledger.legacyParent(request.key) {
                    guard parent.fingerprint == request.fingerprint else {
                        throw APIFailure(
                            body: APIErrorBody(
                                code: .requestIDReused,
                                message: "this request ID was already used for a different request"))
                    }
                    switch parent.state {
                    case .answered(let status, let body):
                        return try replay(request, parent: parent, status: status, body: body)
                    case .converted:
                        // An earlier attempt converted it and stopped before its answer: answer it, without converting.
                        return try await answer(request, replayed: true)
                    case .converting:
                        // Only a retrieval leaves its attempt recorded while it reads the page.
                        guard case .retrieval = request.family else { throw LegacyConverterError.incomplete }
                        if let response = try uncertain(request) { return response }
                        continue
                    }
                }
                if case .retrieval(let id) = request.family {
                    if let response = try await retrieve(request, capture: id) { return response }
                    continue
                }
                let outcome: Outcome
                do {
                    outcome = try convert(request)
                } catch let failure as LegacyBriefFailure {
                    recordFailure(failure)
                    throw failure.error
                }
                switch outcome {
                case .answered(let answer): return Self.response(answer, replayed: false)
                case .converted: return try await answer(request, replayed: false)
                case .recorded: continue
                }
            }
            throw LegacyConverterError.incomplete
        } catch CoreLedgerError.admissionClosed, CoreLedgerError.recoveryHeld, CoreLedgerError.signerUnavailable {
            throw Self.closed
        }
    }

    /// v1's answer while Lisa Core takes no changes: `503`, to try again in 5 seconds.
    static let closed = APIFailure(
        body: APIErrorBody(
            code: .unavailable, message: "Lisa Core accepts no changes right now; try again later",
            retryAfterSeconds: 5))

    /// Refuses a legacy device's pairing while Lisa Core's admission is closed, before the pairing code is spent: no v1
    /// request bypasses R2 admission (R2 plan §5.2). A pairing writes only Core's own records, which closed admission
    /// does not refuse by itself.
    func requireAdmission() throws {
        guard try ledger.status().admissionOpen else { throw Self.closed }
    }

    // MARK: Conversion

    enum Outcome {
        /// The request's answer was recorded with its conversion: a refusal, or an answer that needs no follow-up.
        case answered(LegacyAnswer)
        /// Every step is done; the answer comes once the follow-ups are applied.
        case converted
        /// Another attempt recorded the request meanwhile.
        case recorded
    }

    /// Converts the request in one transaction, again with fewer steps when Core refuses a child.
    func convert(_ request: LegacyRequest) throws -> Outcome {
        let plan = request.family.plan(request)
        var limit = plan.steps.count
        var forced: LegacyAnswer?
        while true {
            var failing: Int?
            do {
                return try ledger.legacyWrite(
                    request.key, actor: .legacyDevice(request.device.rawValue), nowMilliseconds: milliseconds()
                ) { context in
                    guard try context.parent() == nil else { return .recorded }
                    try context.begin(fingerprint: request.fingerprint, route: request.family.discriminator)
                    var run = LegacyRun(
                        context: context, request: request, configured: configured, pushPolicy: pushPolicy)
                    var stop = plan.refusal
                    for (index, step) in plan.steps.enumerated() where stop == nil {
                        guard index < limit else {
                            stop = forced
                            break
                        }
                        failing = index
                        stop = try step(&run)
                        failing = nil
                    }
                    try context.finish()
                    guard let stop else { return .converted }
                    try context.answer(status: stop.status, body: stop.stored, showing: stop.showing)
                    return .answered(stop)
                }
            } catch CoreLedgerError.coreWriteRefused(let code) {
                guard let index = failing, let refusal = request.family.refusal(code) else {
                    logger.error(
                        "Core refused a legacy change it cannot answer",
                        ["route": .public(request.family.discriminator), "code": .public(code)])
                    throw LegacyConverterError.refused
                }
                limit = index
                forced = refusal
            }
        }
    }

    /// Applies the follow-ups, then renders v1's answer from Core's records and records it.
    func answer(_ request: LegacyRequest, replayed: Bool) async throws -> APIResponse {
        await followUps()
        let rendered: LegacyAnswer? = try ledger.legacyWrite(
            request.key, actor: .legacyDevice(request.device.rawValue), nowMilliseconds: milliseconds()
        ) { context in
            guard let parent = try context.parent() else { throw LegacyConverterError.incomplete }
            switch parent.state {
            case .answered:
                return nil
            case .converting:
                throw LegacyConverterError.incomplete
            case .converted:
                let answer = try request.family.render(context.records, request: request, parent: context.digest)
                try context.answer(status: answer.status, body: answer.stored, showing: answer.showing)
                return answer
            }
        }
        if let rendered { return Self.response(rendered, replayed: replayed) }
        // Another attempt answered it meanwhile.
        guard let parent = try ledger.legacyParent(request.key), case .answered(let status, let body) = parent.state
        else { throw LegacyConverterError.incomplete }
        return try replay(request, parent: parent, status: status, body: body)
    }

    /// The recorded answer again, marked as a replay. A preferences answer, and one whose body a deletion cleared, is
    /// rendered from what Core holds now.
    func replay(_ request: LegacyRequest, parent: LegacyParentRecord, status: Int, body: Data?) throws -> APIResponse {
        if let body, !request.family.rendersReplay(status: status) {
            return Self.response(LegacyAnswer(status: status, body: body), replayed: true)
        }
        let answer = try store.read { records in
            try request.family.replay(status: status, body: body, records, request: request, parent: parent.digest)
        }
        return Self.response(answer, replayed: true)
    }

    func milliseconds() -> Int64 { Int64((clock.now().timeIntervalSince1970 * 1000).rounded(.down)) }

    static func response(_ answer: LegacyAnswer, replayed: Bool) -> APIResponse {
        var response = APIResponse(
            status: answer.status, headers: APIRouter.headers(contentType: "application/json"), body: answer.body)
        if replayed { response.headers["Lisa-Replayed"] = "true" }
        return response
    }
}

/// Failures of a conversion that no v1 answer represents: answered `500`, recorded nowhere.
enum LegacyConverterError: Error {
    /// The request's conversion is not where this converter leaves its requests.
    case incomplete
    /// Core refused a child for a reason that is not the request's: an integrity failure.
    case refused
}

/// One frozen v1 request as the converter takes it.
struct LegacyRequest: Sendable {
    let family: LegacyFamily
    let key: LegacyParentKey
    let fingerprint: String
    let device: DeviceID
    let requestID: String
    let body: Data?

    var principal: Principal { .pairedDevice(device) }
}

/// v1's answer to a frozen request as Core records it.
struct LegacyAnswer: Sendable {
    let status: Int
    let body: Data
    /// The items it shows: a committed deletion of one clears the recorded body.
    var showing: [EntityKey] = []
    /// Whether the body is recorded for replay; a preferences answer is rendered again instead.
    var keepsBody = true
    /// What is recorded in place of the body, when that differs: a captured page retrieval's outcome, without the
    /// item's content.
    var recorded: Data?

    /// The body to record.
    var stored: Data { recorded ?? (keepsBody ? body : Data()) }

    /// A v1 error. Its text comes from a template: it never echoes what the caller sent.
    static func error(_ body: APIErrorBody) -> LegacyAnswer {
        LegacyAnswer(status: body.code.httpStatus, body: encoded(body))
    }

    /// A change only an updated app may make: `426` with v1's `forbidden` and the machine reason `upgrade_required`.
    static func upgrade(_ message: String) -> LegacyAnswer {
        LegacyAnswer(
            status: 426,
            body: encoded(APIErrorBody(code: .forbidden, message: message, lisaCode: APIErrorBody.upgradeRequired)))
    }

    /// The answer when the item a request changed is gone.
    static func deleted(_ noun: String) -> LegacyAnswer {
        error(APIErrorBody(code: .notFound, message: "the \(noun) was deleted"))
    }

    static func encoded<T: Encodable>(_ value: T) -> Data {
        (try? APIJSON.encoder().encode(value)) ?? Data()
    }
}

/// One conversion transaction: the parent's write context, the request and the children decided so far.
struct LegacyRun {
    let context: LegacyWriteContext
    let request: LegacyRequest
    let configured: OwnerSettings
    /// What the host accepts for push registrations.
    let pushPolicy: PushRegistrationPolicy
    let now: Date
    private(set) var decided: Int64 = 0

    init(
        context: LegacyWriteContext, request: LegacyRequest, configured: OwnerSettings,
        pushPolicy: PushRegistrationPolicy
    ) {
        self.context = context
        self.request = request
        self.configured = configured
        self.pushPolicy = pushPolicy
        self.now = Date(timeIntervalSince1970: Double(context.nowMilliseconds) / 1000)
    }

    var records: any RecordWriting { context.records }

    /// The owner settings Core acts with: the configured ones overlaid with the effective preferences it holds now.
    func ownerSettings() throws -> OwnerSettings {
        EffectiveSettings.overlay(try records.find(Preference.self, RecordQuery.all.sorted(by: "key")), on: configured)
            .settings
    }

    /// The identity of the item the `offset`-th next child creates (0 for the next one).
    func createdEntity(_ offset: Int64 = 0) -> EntityReference {
        LegacyDerivation.entity(
            parent: context.digest, route: request.family.discriminator, ordinal: decided + 1 + offset)
    }

    /// Decides children in order.
    mutating func decide(_ children: [LegacyChild]) throws {
        for child in children {
            try context.decide(child)
            decided += 1
        }
    }

    /// R1's audit record of the change, by the device.
    func audit(_ action: String, _ affected: String, _ detail: String) throws {
        try records.insert(
            AuditEvent(
                action: action, actor: request.principal, at: now, affected: [affected], outcome: .succeeded,
                detail: detail))
    }
}

extension APIRouter {
    /// A paired device's change while Lisa Core is in charge: converted by Core, never applied by R1's services. Every
    /// route that comes here has a family; one without would answer `426`, recorded nowhere.
    func legacyChange(
        _ route: APIRoute, _ request: APIRequest, _ caller: Caller, device: DeviceID, converter: LegacyConverter
    ) async throws -> APIResponse {
        let requestID = try Self.requestID(request)
        guard let family = LegacyFamily(route) else {
            return LegacyConverter.response(
                .upgrade("this change needs an updated Lisa app while Lisa Core manages this data"), replayed: false)
        }
        let scope = caller.scope
        let key = try LegacyParentKey(scope: scope, requestID: requestID)
        let scopedKey = "\(scope):\(requestID)"
        let claimed = inFlight.withLock { $0.insert(scopedKey).inserted }
        guard claimed else {
            throw APIFailure(
                body: APIErrorBody(
                    code: .unavailable, message: "the same request is still being processed", retryAfterSeconds: 1))
        }
        defer { _ = inFlight.withLock { $0.remove(scopedKey) } }
        return try await converter.respond(
            LegacyRequest(
                family: family, key: key, fingerprint: Self.fingerprint(request), device: device,
                requestID: requestID, body: request.body))
    }
}
