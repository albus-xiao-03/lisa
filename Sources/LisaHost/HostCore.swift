// Core mode in the host (R2 plan §3.3, §5.1; R2-DEC-12, R2-DEC-15): the dataset's Core ledger, opened once per process
// with the host's projection; Core's member API, served only on the TLS listener for devices, which asks every
// connection for a client certificate; and the consumer that applies devices' decided changes to Core's agenda. A
// Core dataset starts only in a new data directory, and an R1 host never opens one. A ledger that a restore holds for
// review opens in evidence-only mode (R2 plan §6, R2-DEC-28): nothing is published, no follow-up is applied, and the
// v1 API answers only its health check until the review releases the hold and the host starts again. A copy that the
// review of a restore made elsewhere fenced never opens again (R2-DEC-30): its tail belongs in the restored copy. With
// its directory configured, Core's evidence journal is checked before Core serves and kept while it runs (R2-DEC-31,
// HostCoreJournal.swift).

import Foundation
import LisaAPI
import LisaAPIContract
import LisaAPIServer
import LisaApplication
import LisaCoreAPI
import LisaCoreDomain
import LisaCoreLedger
import LisaCrypto
import LisaDomain
import LisaLogging
import LisaPorts
import LisaSecrets
import LisaStore
import LisaTime
import Synchronization

/// Core mode's ledger, member API and follow-up consumer.
public final class HostCore: Sendable {
    /// What Core mode opens before the host's services exist: the services write through the ledger.
    struct Opening {
        let settings: CoreHostSettings
        let ledger: CoreLedger
        /// The TLS identity of the listener for devices, which asks every connection for a client certificate.
        let identity: APIServerTLS
        /// The restore that held the ledger for review when it opened, or nil.
        let hold: CoreRecoveryHold?
        /// The keeper of Core's evidence journal, when Core keeps one and is not held.
        let journal: CoreJournalKeeper?
        /// The state of a held ledger's journal, checked without writing, or nil.
        let journalState: CoreJournalDTO?
    }

    /// The dataset's Core ledger, opened once for this process.
    public let ledger: CoreLedger
    /// The restore that held the ledger for review when the host opened, or nil. A held host stays in evidence-only
    /// mode until it stops, even once a review releases the hold.
    public let hold: CoreRecoveryHold?
    /// The keeper of Core's evidence journal, or nil when Core keeps none or is held for review.
    let journal: CoreJournalKeeper?
    let identity: APIServerTLS
    let api: CoreDeviceAPI
    /// The owner's administration of Core, served on the owner listener and in process.
    let administration: CoreAdminAPI
    let followUps: CoreFollowUpConsumer
    /// Core's records, where R1's router keeps the owner's v1 answers for replay.
    let records: any RecordStore
    let clock: any WallClock
    let logger: Logger
    /// The time between compactions of Core's incremental history.
    let compactionInterval: TimeInterval
    private let lastCompaction = Mutex<Date?>(nil)
    /// How far this process's cleanup after deletions got: the deletion through which the owner's v1 answers were
    /// rewritten, and the head through which Core's write-ahead log was truncated. Both start unset, so the first cycle
    /// after a start does both.
    private let cleaned = Mutex<(answers: Int64?, log: Int64?)>((nil, nil))

    init(
        opening: Opening, application: LisaApplication, compactionInterval: TimeInterval, clock: any WallClock,
        logger: Logger
    ) throws(HostError) {
        ledger = opening.ledger
        identity = opening.identity
        hold = opening.hold
        journal = opening.journal
        do {
            api = try CoreDeviceAPI(
                ledger: opening.ledger,
                // v1 is open to paired v1 devices: Core's converter takes their changes (R2 plan §5.2).
                settings: CoreDeviceAPISettings(
                    legacy: "open", certificateClockSkewSeconds: opening.settings.certificateClockSkewSeconds),
                logger: logger, clock: { Self.milliseconds(clock.now()) })
        } catch {
            throw .coreUnavailable("Core's member API cannot be built: \(error)")
        }
        let followUps = CoreFollowUpConsumer(ledger: opening.ledger, application: application, logger: logger)
        self.followUps = followUps
        records = application.services.store
        let journal = opening.journal
        let journalState = opening.journalState
        administration = CoreAdminAPI(
            ledger: opening.ledger, logger: logger, clock: { Self.milliseconds(clock.now()) },
            released: { await Self.applyReleased(followUps) }, journal: { journal?.status() ?? journalState })
        self.compactionInterval = compactionInterval
        self.clock = clock
        self.logger = logger
    }

    // MARK: Opening

    /// Opens Core's ledger in `storage` with the host's projection, creating the dataset when the data directory is
    /// new, opens its evidence journal when one is configured, and publishes a roster when the origin, the TLS pins or
    /// the export key changed. A ledger that a restore holds for review publishes nothing: a changed descriptor waits
    /// for the review.
    static func open(
        _ settings: CoreHostSettings, api: APIServerSettings, configured: OwnerSettings, storage: LisaStorage,
        dataDirectory: URL, secrets: any SecretStore, clock: any WallClock, logger: Logger
    ) throws(HostError) -> Opening {
        guard case .native(let chainReference, let keyReference) = api.protection else {
            throw .coreUnavailable("Core mode needs native TLS on the listener for devices (api.tls.mode native)")
        }
        let identity: APIServerTLS
        do {
            let chain = try secrets.secret(for: chainReference).revealed
            let key = try secrets.secret(for: keyReference).revealed
            identity = try APIServerTLS(
                certificateChainPEM: Array(chain.utf8), privateKeyPEM: Array(key.utf8), clientCertificates: .requested)
        } catch {
            throw .coreUnavailable("the TLS certificate or key cannot be used: \(error)")
        }
        let signingPEM: String
        let exportPEM: String
        do {
            signingPEM = try secrets.secret(for: settings.signingKey).revealed
            exportPEM = try secrets.secret(for: settings.exportKey).revealed
        } catch {
            throw .coreUnavailable("Core's keys cannot be read: \(error)")
        }
        let signingKey: SoftwareP256SigningKey
        let exportKey: SoftwareP256AgreementKey
        do {
            signingKey = try SoftwareP256SigningKey(pemRepresentation: signingPEM)
        } catch {
            throw .coreUnavailable("Core's signing key is not an unencrypted P-256 private key in PEM")
        }
        do {
            exportKey = try SoftwareP256AgreementKey(pemRepresentation: exportPEM)
        } catch {
            throw .coreUnavailable("Core's export key is not an unencrypted P-256 private key in PEM")
        }
        let current = Digests.sha256(Data(identity.serverKeySubjectPublicKeyInfo))
        let pins = [current] + settings.nextTLSKeyPins.filter { $0 != current }
        let now = milliseconds(clock.now())
        let effects = DomainProjection(configured: configured)
        do {
            let ledger: CoreLedger
            if try CoreLedger.exists(in: storage) {
                ledger = try CoreLedger.open(
                    storage: storage, signingKeys: [signingKey], effects: effects, nowMilliseconds: now)
            } else {
                let held = try storage.maintenance.recordCounts().values.reduce(0, +)
                guard held == 0 else {
                    throw HostError.coreUnavailable(
                        "Core mode starts only in a new data directory, and this one holds \(held) record(s) of an "
                            + "earlier Lisa. Converting them is the cutover, which this version does not do (R2 plan "
                            + "§5.3): configure an empty data directory for Core")
                }
                ledger = try CoreLedger.create(
                    storage: storage, signingKey: signingKey,
                    descriptor: CoreLedgerDescriptor(
                        origin: settings.origin, tlsPins: pins, exportKey: exportKey.publicKey),
                    effects: effects, nowMilliseconds: now)
                logger.notice("Core dataset created", ["dataset": .public(try ledger.status().dataset.text)])
            }
            let hold = try ledger.recoveryHold()
            // The journal is checked before Core publishes anything: one that does not end where the ledger recorded
            // may mean that another copy of the dataset runs.
            let journal = try openJournal(
                settings, ledger: ledger, storage: storage, dataDirectory: dataDirectory, held: hold != nil,
                clock: clock, logger: logger)
            if let hold {
                logger.notice(
                    "Core is held for review after a restore",
                    [
                        "restore": .public(hold.restore.text),
                        "held": .public(hold.heldScopes.map(\.rawValue).joined(separator: ",")),
                    ])
                return Opening(
                    settings: settings, ledger: ledger, identity: identity, hold: hold, journal: journal.keeper,
                    journalState: journal.state)
            }
            if try ledger.updateDescriptor(
                origin: settings.origin, tlsPins: pins, exportKey: exportKey.publicKey, nowMilliseconds: now)
            {
                logger.notice("Core published a roster with its current origin, TLS pins and export key", [:])
            }
            return Opening(
                settings: settings, ledger: ledger, identity: identity, hold: nil, journal: journal.keeper,
                journalState: journal.state)
        } catch let error as HostError {
            throw error
        } catch CoreLedgerError.signerUnavailable {
            throw .coreUnavailable(
                "the configured signing key is not the key Core signs with, which `lisa core status` names: configure "
                    + "that key. A signing key whose private part is lost for good is replaced only by re-anchoring "
                    + "Core (R2 plan §6): configure a new key, then run `lisa core reanchor --lost-key <key ID>`")
        } catch CoreLedgerError.fenced(let detail) {
            throw .coreUnavailable(LisaHost.fencedGuidance(detail))
        } catch {
            throw .coreUnavailable("the Core ledger cannot be opened: \(error)")
        }
    }

    /// Refuses to let an R1 host open a Core dataset: it would change records around the ledger, and members would
    /// never learn of those changes.
    static func refuseCoreDataset(in storage: LisaStorage) throws(HostError) {
        let exists: Bool
        do {
            exists = try CoreLedger.exists(in: storage)
        } catch {
            throw .storeUnavailable(String(describing: error))
        }
        guard !exists else {
            throw .coreUnavailable(
                "this data directory holds a Lisa Core dataset, which only Core mode opens: enable the core section "
                    + "of the configuration")
        }
    }

    // MARK: Serving

    /// The largest request body under `/v2`: the bound the server puts on those requests.
    var maximumRequestBytes: Int { api.maximumRequestBytes }

    /// Answers a request under `/v2`. Members are served only on the TLS listener for devices, which asks every
    /// connection for a client certificate. A submission that Core answered may have left decided changes, so the
    /// follow-up consumer is woken.
    func handle(_ request: APIRequest, peer: APIPeer) -> APIResponse {
        guard peer.listener == .devices else { return api.refuseOffMemberListener(request) }
        let response = api.handle(request, clientLeaf: peer.clientLeaf)
        if response.status == 200, CoreDeviceAPI.submits(request) { followUps.signal() }
        return response
    }

    /// Drains follow-ups whenever a submission wakes the consumer, and appends to Core's evidence journal whenever the
    /// ledger commits, until the task is cancelled. A held Core applies no follow-up: they wait for the review.
    func run() async {
        await withTaskGroup(of: Void.self) { group in
            if let journal { group.addTask { await journal.run() } }
            if hold == nil {
                let followUps = followUps
                group.addTask { await followUps.run() }
            }
        }
    }

    /// Stops Core's part of the host: its evidence journal records what the ledger committed and the cut it ends at,
    /// as at a clean stop, and appends nothing afterwards.
    func close() {
        journal?.close()
    }

    // MARK: Held for review

    /// Why a held host does no work, for its runtime, its health and its notes.
    static func heldNote(_ hold: CoreRecoveryHold) -> String {
        "Lisa Core is held for review after restore \(hold.restore.text): sources, deliveries, reminders, maintenance "
            + "and Core's follow-ups wait until the review releases "
            + hold.heldScopes.map(\.rawValue).joined(separator: ", ") + " and the host starts again"
    }

    /// Whether a held host refuses a v1 request: every one but the health check, since even the v1 reads of a
    /// rundown or a brief may compute and store one.
    static func closedWhileHeld(_ request: APIRequest) -> Bool {
        APIRoute.match(method: request.method, path: request.path) != .health
    }

    /// The answer to a v1 request that a held host refuses.
    static let heldLegacy: APIResponse = {
        let body = APIErrorBody(
            code: .unavailable,
            message: "Lisa Core is held for review after a restore: until the review releases it and the host starts "
                + "again, the v1 API answers only its health check; `lisa core status` shows the hold")
        return APIResponse(
            status: 503,
            headers: ["Content-Type": "application/json", APIVersioning.versionHeader: APIVersioning.version],
            body: (try? APIJSON.encoder().encode(body)) ?? Data())
    }()

    /// Why a held host refuses a command that would change its records directly.
    static let heldGuidance =
        "Lisa Core is held for review after a restore, and changes nothing until the review releases it; "
        + "`lisa core status` shows the hold"

    // MARK: Administration

    /// Answers the owner's administration request (R2 plan §5.1). The caller has authenticated the local owner.
    public func administer(_ request: APIRequest) async -> APIResponse {
        await administration.handle(request)
    }

    /// The dataset this host's Core serves.
    public var dataset: String {
        get throws { try ledger.status().dataset.text }
    }

    /// Applies, once and before the owner's revocation is answered, the decisions it released: the waiting operations
    /// it rejected. The drain runs on the consumer's actor, so it never overlaps the running consumer. Returns why the
    /// agenda could not take them in, or nil; whatever stays pending is applied by a later drain.
    static func applyReleased(_ followUps: CoreFollowUpConsumer) async -> String? {
        switch await followUps.drain() {
        case .done:
            return nil
        case .more:
            followUps.signal()
            return nil
        case .failed(let problem):
            return problem
        }
    }

    // MARK: Runtime cycle

    /// Core's part of every runtime cycle: pending follow-ups, compaction of expired history when it is due, the
    /// enrollment deadlines, what Core's evidence journal has yet to record, then the cleanup after deletions. Returns
    /// the problems to report, or nil.
    func cycle() async -> String? {
        var problems: [String] = []
        switch await followUps.drain() {
        case .done:
            break
        case .more:
            followUps.signal()
        case .failed(let problem):
            problems.append(problem)
        }
        if let problem = compactIfDue() { problems.append(problem) }
        if let problem = expireEnrollments() { problems.append(problem) }
        if let problem = journal?.catchUp() { problems.append(problem) }
        if let problem = cleanUpAfterDeletions() { problems.append(problem) }
        return problems.isEmpty ? nil : problems.joined(separator: "; ")
    }

    /// Raw cleanup after Core's deletions (R2 plan §3.4, R2-DEC-45). After each newer deletion, the owner's v1 answers
    /// that show a deleted item are rewritten to the deleted answer; after every cycle in which the ledger changed,
    /// Core's write-ahead log is truncated, so neither it nor the database file keeps what deletions freed. A reader
    /// that keeps the log from being truncated is reported, and the next cycle tries again. Nothing of an item is
    /// logged.
    func cleanUpAfterDeletions() -> String? {
        do {
            let marks = try ledger.cleanupMarks()
            let done = cleaned.withLock { $0 }
            if let deletion = marks.deletion, done.answers.map({ $0 < deletion }) ?? true {
                let rewritten = try OwnerReplays.rewrite(in: records, ledger: ledger, now: clock.now())
                if rewritten > 0 {
                    logger.notice(
                        "Core rewrote the owner's recorded answers that showed deleted items",
                        ["records": .count(rewritten)])
                }
                cleaned.withLock { $0.answers = deletion }
            }
            guard done.log.map({ $0 < marks.head }) ?? true else { return nil }
            let truncation = try ledger.truncateLog()
            guard !truncation.blocked else {
                logger.warning("a reader kept Core's write-ahead log from being truncated", [:])
                return "a reader keeps Core's write-ahead log from being truncated, so it may still hold what "
                    + "deletions freed; the next cycle tries again"
            }
            cleaned.withLock { $0.log = marks.head }
            return nil
        } catch {
            logger.warning("Core's cleanup after deletions could not run", ["error": .public(Self.kind(error))])
            return "Core's cleanup after deletions could not run; the next cycle tries again"
        }
    }

    /// Persists what time has decided about enrollment (R2-DEC-19): an expired invitation loses its token hash and
    /// challenges, and a signed result past its retention is purged. Every enrollment request does this first too;
    /// the cycle makes it hold while no request arrives. When nothing is due, its short transaction changes no row.
    func expireEnrollments() -> String? {
        do {
            try ledger.expireEnrollments(nowMilliseconds: Self.milliseconds(clock.now()))
            return nil
        } catch {
            logger.warning("Core's enrollment deadlines could not be applied", ["error": .public(Self.kind(error))])
            return "Core's enrollment deadlines could not be applied; the next cycle tries again"
        }
    }

    /// Expires incremental history older than its retention once per compaction interval.
    func compactIfDue() -> String? {
        let now = clock.now()
        let due = lastCompaction.withLock { last in
            if let last, now.timeIntervalSince(last) < compactionInterval { return false }
            last = now
            return true
        }
        guard due else { return nil }
        do {
            let removed = try ledger.compact(nowMilliseconds: Self.milliseconds(now))
            if removed > 0 { logger.notice("Core compacted its history", ["records": .count(removed)]) }
            return nil
        } catch {
            lastCompaction.withLock { $0 = nil }
            logger.warning("Core's history could not be compacted", ["error": .public(Self.kind(error))])
            return "Core's history could not be compacted; the next cycle tries again"
        }
    }

    static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded(.down)) }

    /// The kind of an error, safe to log.
    static func kind(_ error: any Error) -> String { String(describing: type(of: error)) }
}

/// Applies devices' decided changes to Core's agenda as R1 applies its own: notifications, reminders and the plan
/// follow them (R2-DEC-12, R2-DEC-13). One drain runs at a time. A drain is safe to repeat: a crash before a batch is
/// completed applies it again.
actor CoreFollowUpConsumer {
    /// How a drain ended.
    enum Outcome: Hashable, Sendable {
        /// Nothing is pending.
        case done
        /// The drain stopped at its bound with follow-ups still pending.
        case more
        /// A batch could not be read or applied; it stays pending.
        case failed(String)
    }

    let ledger: CoreLedger
    let application: LisaApplication
    let logger: Logger
    /// Follow-ups read per batch.
    let batchSize: Int
    /// Batches per drain, so one drain cannot hold the consumer indefinitely.
    let maximumBatches: Int
    /// Wakes the running consumer, when one runs.
    private nonisolated let wake = Mutex<AsyncStream<Void>.Continuation?>(nil)

    init(
        ledger: CoreLedger, application: LisaApplication, logger: Logger, batchSize: Int = 256,
        maximumBatches: Int = 16
    ) {
        self.ledger = ledger
        self.application = application
        self.logger = logger
        self.batchSize = batchSize
        self.maximumBatches = maximumBatches
    }

    /// Asks the running consumer to drain soon. It never blocks, and wakes during a drain coalesce into one more.
    nonisolated func signal() {
        wake.withLock { _ = $0?.yield() }
    }

    /// Propagates pending follow-ups, batch by batch, and completes each batch once it is applied.
    func drain() -> Outcome {
        for _ in 0..<maximumBatches {
            let batch: CoreFollowUps.Batch
            do {
                batch = try CoreFollowUps.pending(in: ledger, limit: batchSize)
            } catch {
                logger.warning("Core's follow-ups could not be read", ["error": .public(HostCore.kind(error))])
                return .failed("devices' decided changes could not be read for the agenda; the next cycle tries again")
            }
            guard let through = batch.through else { return .done }
            if batch.unreadable > 0 {
                logger.warning("Core dropped follow-ups that no longer decode", ["count": .count(batch.unreadable)])
            }
            do {
                try application.propagate(batch.changes)
                try ledger.completeFollowUps(through: through)
            } catch {
                logger.warning(
                    "devices' decided changes could not be applied to the agenda",
                    ["error": .private(String(describing: error))])
                return .failed(
                    "devices' decided changes could not be applied to the agenda; the next cycle tries again")
            }
        }
        return .more
    }

    /// Drains once, then whenever woken, until the task is cancelled.
    func run() async {
        let (wakes, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        wake.withLock { $0 = continuation }
        continuation.yield()
        for await _ in wakes {
            if drain() == .more { continuation.yield() }
        }
        wake.withLock { $0 = nil }
    }
}
