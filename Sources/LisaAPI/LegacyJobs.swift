// Core's guarded jobs for two frozen v1 changes of paired devices (R2 plan §5.2: brief regeneration and captured page
// retrieval are guarded Core jobs with replay identity and send uncertainty). Neither writes a record that replicates:
// briefs, news items, evidence, raw pages and audit records are Core's own, so each request is a parent without
// children, run through R1's rules at Core with the device as principal. A regeneration composes the next version of
// the day's one brief from the template, so it sends nothing, and records its answer, which names the brief, in the
// same transaction. A retrieval records its attempt before the page is read, reads it outside any transaction under
// the page service's claim, and keeps the page with its recorded answer in one transaction. A request whose attempt
// was interrupted may already have asked the site: it is answered as a conflict and never read again, and asking
// again, under a new request ID, is the new attempt.

import Foundation
import LisaAPIContract
import LisaAgenda
import LisaApplication
import LisaCoreLedger
import LisaDomain
import LisaLogging
import LisaPorts
import LisaTime

extension LegacyFamily {
    // MARK: Brief regeneration

    /// R1's regeneration of the day's brief: a date that is not a local date is `400`, and a body that does not decode
    /// is ignored, as R1 ignores it. One step composes the next version of the day's brief in the conversion's
    /// transaction, with Core's effective owner settings, and answers with it, so its answer is recorded there too.
    static func brief(_ request: LegacyRequest) throws -> LegacyPlan {
        let date = try briefDate(request)
        return LegacyPlan(steps: [
            { run in
                let owner = try run.ownerSettings()
                let day = date ?? ZoneRules.localDate(for: run.now, in: owner.zone.timeZone)
                let brief: Brief
                do {
                    brief = try BriefService.compose(day, owner: owner, now: run.now, in: run.records)
                } catch {
                    throw LegacyBriefFailure(date: day, zone: owner.zone, error: error)
                }
                return Self.briefAnswer(brief)
            }
        ])
    }

    /// The day a regeneration names, or nil when its body names none or does not decode.
    static func briefDate(_ request: LegacyRequest) throws -> LocalDate? {
        guard let text = (try? decode(RegenerateBriefRequest.self, request))?.date else { return nil }
        guard APIDates.isLocalDate(text), let date = LocalDate(iso: text) else {
            throw APIFailure.invalid("date must look like 2026-11-16", field: "date")
        }
        return date
    }

    /// A regeneration's answer: the brief it composed. A brief shows emails, events and news, whose deletions at Core
    /// clear no recorded answer, so only the brief's identifier is recorded, and a retry renders the brief again.
    static func briefAnswer(_ brief: Brief) -> LegacyAnswer {
        LegacyAnswer(
            status: 200, body: LegacyAnswer.encoded(DTOMapping.brief(brief)), recorded: Data(brief.id.rawValue.utf8))
    }

    /// A regeneration's `200` again: the brief it composed, as Core holds it now, whatever the owner's zone and day
    /// are now; `404` once Core holds it no longer.
    static func briefReplay(_ recorded: Data?, _ records: any RecordReading) throws -> LegacyAnswer {
        guard let recorded, let id = String(data: recorded, encoding: .utf8), !id.isEmpty else {
            throw CoreLedgerError.corrupt("a brief regeneration's recorded answer")
        }
        guard let brief = try records.get(Brief.self, id: BriefID(id)) else { return .deleted("brief") }
        return briefAnswer(brief)
    }

    // MARK: Captured page retrieval

    /// A retrieval's answer from its outcome. Its recorded body is the outcome's facts alone: the item's title and
    /// address come from the page, and the owner may delete the item.
    static func retrievalAnswer(_ outcome: CapturedPageOutcome) -> LegacyAnswer {
        LegacyAnswer(
            status: 200, body: LegacyAnswer.encoded(DTOMapping.captureRetrieval(outcome)),
            recorded: LegacyAnswer.encoded(
                LegacyRetrievalFacts(
                    keptCharacters: outcome.keptCharacters, textTruncated: outcome.textTruncated,
                    failureClass: outcome.failure?.errorClass.rawValue, failureSummary: outcome.failure?.summary)))
    }

    /// A retrieval's `200` again: its recorded outcome over the capture and its news item as Core holds them now, or
    /// their deletion.
    static func retrievalReplay(_ id: String, facts: Data?, _ records: any RecordReading) throws -> LegacyAnswer {
        guard let facts, let recorded = try? APIJSON.decoder().decode(LegacyRetrievalFacts.self, from: facts) else {
            throw CoreLedgerError.corrupt("a captured page retrieval's recorded answer")
        }
        var failure: ConnectorError?
        if let name = recorded.failureClass {
            guard let errorClass = SourceErrorClass(rawValue: name) else {
                throw CoreLedgerError.corrupt("a captured page retrieval's recorded failure class")
            }
            failure = ConnectorError(errorClass, recorded.failureSummary ?? "")
        }
        guard let capture = try records.get(Capture.self, id: CaptureID(id)) else { return .deleted("capture") }
        guard let newsID = capture.resultingNewsID, let item = try records.get(NewsItem.self, id: newsID) else {
            return .deleted("news item")
        }
        return retrievalAnswer(
            CapturedPageOutcome(
                capture: capture, item: item, failure: failure, keptCharacters: recorded.keptCharacters,
                textTruncated: recorded.textTruncated))
    }
}

/// What a captured page retrieval's recorded answer keeps.
struct LegacyRetrievalFacts: Codable, Hashable, Sendable {
    var keptCharacters: Int
    var textTruncated: Bool
    var failureClass: String?
    var failureSummary: String?
}

/// A brief's composition failed in its conversion: the transaction keeps nothing, and the failure is recorded on the
/// day's brief after it, as R1 records it.
struct LegacyBriefFailure: Error {
    let date: LocalDate
    let zone: TimeZoneID
    let error: any Error
}

extension LegacyConverter {
    /// What the first transaction of a retrieval did.
    enum RetrievalStart {
        /// Another attempt recorded the request meanwhile.
        case recorded
        /// A refusal, recorded with the request.
        case answered(LegacyAnswer)
        /// The attempt is recorded; the page is to be read.
        case reading(Capture, NewsItem)
    }

    /// The answer to a retrieval whose attempt was interrupted.
    static let interrupted =
        "Lisa Core did not finish reading this page, and the site may already have been asked for it; "
        + "ask again to read it"

    /// Reads the page behind captured link `id` for a paired v1 device: R1's checks in R1's order, then the attempt
    /// recorded before the page is read, the page read outside any transaction under the page service's claim, which
    /// the owner's reads share, and the page kept with the recorded answer in one transaction. A lasting failure is
    /// the recorded answer; a temporary one withdraws the attempt, so that a retry reads again, as R1 never records
    /// its `503`. Returns nil when another attempt recorded the request meanwhile.
    func retrieve(_ request: LegacyRequest, capture id: String) async throws -> APIResponse? {
        let refusal = request.family.plan(request).refusal
        var claimed: NewsID?
        defer { if let claimed { pages?.release(claimed) } }
        let start: RetrievalStart = try ledger.legacyWrite(
            request.key, actor: .legacyDevice(request.device.rawValue), nowMilliseconds: milliseconds()
        ) { context in
            guard try context.parent() == nil else { return .recorded }
            try context.begin(fingerprint: request.fingerprint, route: request.family.discriminator)
            if let refusal { return .answered(try Self.close(context, refusal)) }
            guard let pages else { throw CapturedPageError.unavailable("this host cannot read captured links") }
            let capture: Capture
            do {
                capture = try context.records.require(Capture.self, id: CaptureID(id))
            } catch let error as StoreError {
                guard case .notFound = error else { throw error }
                return .answered(try Self.close(context, .error(ErrorMapping.body(for: error))))
            }
            let newsID: NewsID
            do {
                try CapturedPageService.checkRetrievable(capture)
                guard let resulting = capture.resultingNewsID else { throw CapturedPageError.itemMissing }
                newsID = resulting
            } catch let error as CapturedPageError {
                return .answered(try Self.close(context, .error(ErrorMapping.capturedPage(error))))
            }
            guard pages.claim(newsID) else { throw CapturedPageError.inProgress }
            claimed = newsID
            do {
                return .reading(capture, try CapturedPageService.unread(newsID, in: context.records))
            } catch let error as CapturedPageError {
                return .answered(try Self.close(context, .error(ErrorMapping.capturedPage(error))))
            }
        }
        switch start {
        case .recorded:
            return nil
        case .answered(let answer):
            return Self.response(answer, replayed: false)
        case .reading(let capture, let item):
            guard let pages else { throw LegacyConverterError.incomplete }
            let page: CapturedPage
            do throws(ConnectorError) {
                page = try await pages.read(capture)
            } catch {
                return try failed(request, error, pages: pages, capture: capture, item: item)
            }
            return try keep(request, page, pages: pages, capture: capture)
        }
    }

    /// Records a page that could not be read, with R1's audit by the device. The item is not touched and nothing from
    /// the page is kept.
    func failed(
        _ request: LegacyRequest, _ error: ConnectorError, pages: CapturedPageService, capture: Capture, item: NewsItem
    ) throws -> APIResponse {
        // R1's instant: a site's wait is counted from it. The ledger's milliseconds are floored from it and can be
        // one short, which would add a second to the wait.
        let at = clock.now()
        let now = Int64((at.timeIntervalSince1970 * 1000).rounded(.down))
        let answer: LegacyAnswer? = try ledger.legacyWrite(
            request.key, actor: .legacyDevice(request.device.rawValue), nowMilliseconds: now
        ) { context in
            try Self.attempting(context)
            try context.records.insert(
                CapturedPageService.failureEvent(
                    error, capture: capture.id, item: item.id, by: request.principal, at: at))
            guard !error.errorClass.isRetryable else {
                try context.abandon()
                return nil
            }
            return try Self.close(
                context,
                LegacyFamily.retrievalAnswer(
                    CapturedPageOutcome(
                        capture: capture, item: item, failure: error, keptCharacters: 0, textTruncated: false)))
        }
        pages.noteFailure(error, capture: capture.id)
        guard let answer else {
            throw CapturedPageError.temporarilyUnavailable(
                error, retryAfterSeconds: CapturedPageService.retrySeconds(error, now: at))
        }
        return Self.response(answer, replayed: false)
    }

    /// Keeps a page that was read: the raw page first, then the item, its evidence and R1's audit by the device with
    /// the recorded answer in one transaction. When the transaction fails, or R1's check of the item refuses the page
    /// now, the raw page is removed again.
    func keep(_ request: LegacyRequest, _ page: CapturedPage, pages: CapturedPageService, capture: Capture) throws
        -> APIResponse
    {
        let text = CapturedPageService.keptText(page.text)
        let ref = try pages.keepRaw(page)
        let at = clock.now()
        let now = Int64((at.timeIntervalSince1970 * 1000).rounded(.down))
        let end: (answer: LegacyAnswer, kept: Bool, replaced: String?)
        do {
            end = try ledger.legacyWrite(
                request.key, actor: .legacyDevice(request.device.rawValue), nowMilliseconds: now
            ) { context in
                try Self.attempting(context)
                let saved: (item: NewsItem, replacedContent: String?)
                do {
                    saved = try CapturedPageService.record(
                        page, text: text.value, content: ref, capture: capture.id, by: request.principal, now: at,
                        in: context.records)
                } catch let error as CapturedPageError {
                    return (try Self.close(context, .error(ErrorMapping.capturedPage(error))), false, nil)
                } catch let error as StoreError {
                    guard case .notFound = error else { throw error }
                    return (try Self.close(context, .error(ErrorMapping.body(for: error))), false, nil)
                }
                let answer = try Self.close(
                    context,
                    LegacyFamily.retrievalAnswer(
                        CapturedPageOutcome(
                            capture: capture, item: saved.item, failure: nil, keptCharacters: text.value?.count ?? 0,
                            textTruncated: page.textTruncated || text.cut)))
                return (answer, true, saved.replacedContent)
            }
        } catch {
            pages.discard(ref)
            throw error
        }
        guard end.kept else {
            pages.discard(ref)
            return Self.response(end.answer, replayed: false)
        }
        pages.settle(page, ref: ref, replaced: end.replaced, capture: capture.id, characters: text.value?.count ?? 0)
        return Self.response(end.answer, replayed: false)
    }

    /// Answers a retrieval whose attempt Core recorded and never answered: Core stopped, or could not keep what it
    /// read, between them, so the site may have been asked already, and the page is never read again for this request.
    /// The conflict is recorded and answered as the earlier attempt's outcome. Returns nil when the request was
    /// answered meanwhile.
    func uncertain(_ request: LegacyRequest) throws -> APIResponse? {
        let answer = LegacyAnswer.error(APIErrorBody(code: .conflict, message: Self.interrupted))
        let recorded: Bool = try ledger.legacyWrite(
            request.key, actor: .legacyDevice(request.device.rawValue), nowMilliseconds: milliseconds()
        ) { context in
            guard let parent = try context.parent(), parent.state == .converting else { return false }
            _ = try Self.close(context, answer)
            return true
        }
        return recorded ? Self.response(answer, replayed: true) : nil
    }

    /// Records a request's answer: every child (none for these jobs) is decided.
    static func close(_ context: LegacyWriteContext, _ answer: LegacyAnswer) throws -> LegacyAnswer {
        try context.finish()
        try context.answer(status: answer.status, body: answer.stored, showing: answer.showing)
        return answer
    }

    /// Checks that the request's attempt is recorded and unanswered, as the attempt that is reading its page left it.
    static func attempting(_ context: LegacyWriteContext) throws {
        guard let parent = try context.parent(), parent.state == .converting, parent.children == 0 else {
            throw LegacyConverterError.incomplete
        }
    }

    /// Records a regeneration's failure on the day's brief, as R1 does: its last good content is kept. A failure to
    /// record it is logged.
    func recordFailure(_ failure: LegacyBriefFailure) {
        let reason = (failure.error as? StoreError)?.description ?? "the brief could not be generated"
        do {
            try store.write { records in
                try BriefService.recordFailure(
                    failure.date, zone: failure.zone, reason: reason, now: clock.now(), in: records)
            }
        } catch {
            logger.error("a brief's failure could not be recorded", ["error": .private(String(describing: error))])
        }
        logger.warning("brief generation failed; the previous version is kept", ["date": .public(failure.date.iso)])
    }
}
