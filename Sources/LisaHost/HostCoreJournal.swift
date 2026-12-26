// Core's evidence journal in the host (R2 plan §6, R2-DEC-31). With `core.journalDirectory` configured, Core checks
// where the journal lies and that it ends exactly where the ledger recorded, before it serves: a directory inside the
// data directory or around it, one that another user owns or may write, one on the data directory's volume unless the
// owner accepted that, and a journal that ends anywhere else keep Core from starting. While the host runs, the keeper
// appends what the ledger committed in every runtime cycle and at a clean stop and, while the host serves its API,
// after every commit; and it witnesses every live delivery attempt before it is submitted. An append that fails is
// reported and tried again, and a delivery it cannot witness waits. An entry that this ledger did not publish, under
// the sequence the keeper appends, means that another copy of the dataset writes the journal, or that this database
// was rewound while Core ran: admission closes, the keeper appends and witnesses nothing more, and Core reports it. A
// ledger held for review after a restore writes nothing to its journal, since how the journal continues is the
// review's to settle: Core checks the journal without writing, against what the review read of it, and reports why it
// would not start with it.

import Foundation
import LisaAPIContract
import LisaCoreLedger
import LisaCrypto
import LisaLogging
import LisaPorts
import LisaSecrets
import LisaStore
import LisaSyncProtocol
import LisaTime
import Synchronization

#if canImport(Glibc)
    import Glibc
#elseif canImport(Darwin)
    import Darwin
#endif

/// Where Core's evidence journal lies, as Core found it when it started.
struct CoreJournalPlacement: Hashable, Sendable {
    /// The directory as configured.
    let directory: URL
    /// Its device and inode when Core started. An append refuses the directory once they changed, as when its volume
    /// was unmounted and the mount point remains in its place.
    let device: UInt64
    let inode: UInt64
    /// Whether it lies on another volume than the data directory.
    let separateVolume: Bool

    /// Checks that `directory` can hold Core's evidence journal for the data directory `dataDirectory`: neither lies
    /// inside the other; it is a directory that the user Lisa runs as owns and no other user may write; and it lies on
    /// another volume than the data directory, unless the owner accepted the data directory's volume.
    static func check(_ directory: URL, dataDirectory: URL, onDataVolumeAccepted: Bool) throws(HostError)
        -> CoreJournalPlacement
    {
        let path = directory.path
        guard !LisaHost.isInside(directory, dataDirectory), !LisaHost.isInside(dataDirectory, directory) else {
            throw .coreUnavailable(
                "core.journalDirectory (\(path)) and the data directory must not lie inside each other: the evidence "
                    + "journal is kept apart from the database it witnesses (R2 plan §6)")
        }
        var info = stat()
        guard stat(path, &info) == 0 else {
            let code = errno
            if code == ENOENT {
                throw .coreUnavailable(
                    "core.journalDirectory (\(path)) does not exist: create it on another volume than the data "
                        + "directory, owned by the user Lisa runs as and writable by no other user")
            }
            throw .coreUnavailable("core.journalDirectory (\(path)) cannot be examined: \(reason(code))")
        }
        guard (info.st_mode & S_IFMT) == S_IFDIR else {
            throw .coreUnavailable("core.journalDirectory (\(path)) is not a directory")
        }
        guard info.st_uid == geteuid(), (info.st_mode & 0o022) == 0 else {
            throw .coreUnavailable(
                "core.journalDirectory (\(path)) must be owned by the user Lisa runs as and writable by no other user "
                    + "(chmod go-w)")
        }
        var data = stat()
        guard stat(dataDirectory.path, &data) == 0 else {
            throw .coreUnavailable("the data directory \(dataDirectory.path) cannot be examined: \(reason(errno))")
        }
        let separateVolume = info.st_dev != data.st_dev
        if let problem = volumeProblem(
            separateVolume: separateVolume, onDataVolumeAccepted: onDataVolumeAccepted, directory: path)
        {
            throw .coreUnavailable(problem)
        }
        return CoreJournalPlacement(
            directory: directory, device: UInt64(truncatingIfNeeded: info.st_dev),
            inode: UInt64(truncatingIfNeeded: info.st_ino), separateVolume: separateVolume)
    }

    /// Why a journal directory on the volume that `separateVolume` describes cannot be used, or nil when it can.
    static func volumeProblem(separateVolume: Bool, onDataVolumeAccepted: Bool, directory: String) -> String? {
        guard !separateVolume, !onDataVolumeAccepted else { return nil }
        return "core.journalDirectory (\(directory)) lies on the data directory's volume: the evidence journal belongs "
            + "on another volume, so that losing or rewinding the data volume does not take it along (R2 plan §6). "
            + "Configure a directory on another volume, or set core.journalOnDataVolume to true to accept this one"
    }

    /// Why the directory is no longer the one Core started with, or nil when it still is.
    func changed() -> String? {
        var info = stat()
        guard stat(directory.path, &info) == 0 else {
            return "the evidence journal's directory \(directory.path) cannot be examined: \(Self.reason(errno))"
        }
        guard UInt64(truncatingIfNeeded: info.st_dev) == device, UInt64(truncatingIfNeeded: info.st_ino) == inode
        else {
            return "\(directory.path) is no longer the evidence journal's directory that Core started with: its "
                + "volume may have been unmounted or replaced"
        }
        return nil
    }

    static func reason(_ code: Int32) -> String { String(cString: strerror(code)) }
}

/// Keeps Core's evidence journal while the host runs: appends what the ledger committed, witnesses live delivery
/// attempts, and stops at an entry that this ledger did not publish. Appends run one at a time.
final class CoreJournalKeeper: SubmissionWitness, Sendable {
    let ledger: CoreLedger
    let storage: LisaStorage
    let placement: CoreJournalPlacement
    let directory: CoreJournalDirectory
    let clock: any WallClock
    let logger: Logger
    /// Held for each append, from reading the ledger's record to recording the entries published.
    private let appending = Mutex(())
    private let state = Mutex(State())
    /// Wakes the running appender, when one runs.
    private let wake = Mutex<AsyncStream<Void>.Continuation?>(nil)

    private struct State {
        /// Why the last append failed, or nil.
        var problem: String?
        /// The sequence of an entry that this ledger did not publish, once one was found.
        var foreign: Int64?
        /// Whether the keeper stopped.
        var closed = false
        /// The ledger's record after the last append.
        var record: CoreJournalRecord?
    }

    private init(
        ledger: CoreLedger, storage: LisaStorage, placement: CoreJournalPlacement, clock: any WallClock, logger: Logger
    ) {
        self.ledger = ledger
        self.storage = storage
        self.placement = placement
        directory = CoreJournalDirectory(placement.directory)
        self.clock = clock
        self.logger = logger
    }

    // MARK: Opening

    /// Checks the journal's directory, then the journal in it against the ledger's record, and appends what the
    /// ledger committed since its last entry there: a ledger that keeps no journal yet begins one in the directory,
    /// which must hold no entry. From then on, every commit of the ledger signals the keeper, which appends when its
    /// run loop (``run()``) runs, as it does while the host serves its API.
    static func open(
        ledger: CoreLedger, storage: LisaStorage, directory: URL, dataDirectory: URL, onDataVolumeAccepted: Bool,
        clock: any WallClock, logger: Logger
    ) throws(HostError) -> CoreJournalKeeper {
        let placement = try CoreJournalPlacement.check(
            directory, dataDirectory: dataDirectory, onDataVolumeAccepted: onDataVolumeAccepted)
        let keeper = CoreJournalKeeper(
            ledger: ledger, storage: storage, placement: placement, clock: clock, logger: logger)
        let opening: CoreJournalOpening
        do {
            opening = try ledger.openJournal(keeper.directory, nowMilliseconds: HostCore.milliseconds(clock.now()))
        } catch let error as CoreJournalError {
            throw .coreUnavailable(Self.openingGuidance(error, directory: directory))
        } catch {
            throw .coreUnavailable("Core's evidence journal cannot be checked: \(error)")
        }
        if case .started(let record) = opening {
            logger.notice(
                "Core began an evidence journal",
                ["journal": .public(record.journal.text), "directory": .private(directory.path)])
        }
        do {
            try keeper.append(extra: [], final: false)
        } catch {
            throw .coreUnavailable(Self.problem(error))
        }
        storage.observeLedgerCommits { [weak keeper] in keeper?.signal() }
        return keeper
    }

    /// What the owner can do about a journal that does not end where the ledger recorded.
    static func openingGuidance(_ error: CoreJournalError, directory: URL) -> String {
        switch error {
        case .mismatch, .broken, .entry:
            "\(error). Core does not start with this journal: find out which copy of the dataset wrote it. To keep "
                + "this database, configure an empty directory as core.journalDirectory and run `lisa core journal "
                + "start --replacing`; the journal in \(directory.path) stays evidence"
        case .directory, .taken, .write:
            "\(error)"
        }
    }

    /// What the owner can do about such a journal while a restore holds Core for review: a held Core writes nothing
    /// to its journal, its review reads the journal, and a new journal begins only once the review releases it.
    static func heldGuidance(_ error: CoreJournalError, directory: URL) -> String {
        switch error {
        case .mismatch, .broken, .entry:
            "\(error). A restore holds this Core for review, and a held Core writes nothing to its evidence journal: "
                + "`lisa core recovery` shows what the review still needs, and a new journal begins only once the "
                + "review releases the restore; the journal in \(directory.path) stays evidence"
        case .directory, .taken, .write:
            "\(error)"
        }
    }

    // MARK: Appending

    /// Appends what the ledger committed since the last entry, then `extra`; with `final`, also the cut alone when it
    /// moved. Records why it failed, as the journal's problem, and rethrows.
    ///
    /// - Throws: ``HostError/refused(_:)`` once the keeper stopped, or found an entry this ledger did not publish;
    ///   ``CoreJournalError`` when the directory changed, or the append failed.
    @discardableResult
    private func append(extra: [CoreJournalEvent], final: Bool) throws -> CoreJournalAppend {
        try appending.withLock { _ throws -> CoreJournalAppend in
            let (closed, foreign) = state.withLock { ($0.closed, $0.foreign) }
            if let foreign { throw HostError.refused(Self.foreignProblem(foreign)) }
            guard !closed else { throw HostError.refused("Core's evidence journal is closed") }
            if let problem = placement.changed() {
                report(problem)
                throw CoreJournalError.directory(problem)
            }
            let now = HostCore.milliseconds(clock.now())
            do {
                let append = try ledger.appendJournal(
                    to: directory, extra: extra, final: final, nowMilliseconds: now)
                let recovered = state.withLock { state in
                    let failed = state.problem != nil
                    state.problem = nil
                    state.record = append.record
                    return failed
                }
                if recovered {
                    logger.notice(
                        "Core's evidence journal is appended to again",
                        ["sequence": .public("\(append.record.sequence)")])
                }
                return append
            } catch CoreJournalError.taken(let sequence) {
                contain(sequence: sequence, nowMilliseconds: now)
                throw HostError.refused(Self.foreignProblem(sequence))
            } catch {
                report(String(describing: error))
                throw error
            }
        }
    }

    /// Records `problem` as the journal's, and logs it when it is new.
    private func report(_ problem: String) {
        let new = state.withLock { state in
            let new = state.problem != problem
            state.problem = problem
            return new
        }
        if new {
            logger.warning("Core's evidence journal cannot be appended to", ["problem": .private(problem)])
        }
    }

    /// Appends what the ledger committed since the last entry. Returns why it could not, or nil.
    func catchUp() -> String? {
        do {
            try append(extra: [], final: false)
            return nil
        } catch {
            return Self.problem(error)
        }
    }

    /// Records `submission` in the journal before it is made, as a live delivery attempt needs (``SubmissionWitness``).
    func witness(_ submission: WitnessedSubmission) async throws {
        let event: CoreJournalEvent
        do {
            event = .submission(
                try CoreJournalSubmission(
                    delivery: EntityReference(submission.delivery),
                    payloadDigest: CoreJournal.payloadDigest(submission.payloadKey), channel: submission.channel,
                    attempt: Int64(submission.attempt)))
        } catch {
            throw HostError.refused("the delivery attempt cannot be witnessed: \(error)")
        }
        try append(extra: [event], final: false)
    }

    // MARK: Containment

    /// Closes admission because the journal holds entry `sequence`, which this ledger did not publish, and stops the
    /// keeper: nothing is appended or witnessed afterwards, so no live delivery is submitted.
    private func contain(sequence: Int64, nowMilliseconds now: Int64) {
        state.withLock {
            $0.foreign = sequence
            $0.problem = Self.foreignProblem(sequence)
        }
        let observed = try? directory.entry(sequence).body.digest
        do {
            try ledger.containForeignJournalEntry(sequence: sequence, observed: observed, nowMilliseconds: now)
            logger.error(
                "Core's evidence journal holds an entry this ledger did not publish: admission is closed",
                ["sequence": .public("\(sequence)")])
        } catch {
            logger.error(
                "Core's evidence journal holds an entry this ledger did not publish, and admission could not be closed",
                ["sequence": .public("\(sequence)"), "error": .public(HostCore.kind(error))])
        }
    }

    static func foreignProblem(_ sequence: Int64) -> String {
        "Core's evidence journal holds entry \(sequence), which this ledger did not publish: another copy of this "
            + "dataset writes the journal, or this database was rewound while Core ran. Admission is closed, and "
            + "Core appends nothing more and submits no live delivery until the owner finds out which copy wrote it"
    }

    /// A problem's text for the runtime's report.
    static func problem(_ error: any Error) -> String {
        switch error {
        case let error as HostError: error.description
        case let error as CoreJournalError: error.description
        default: "Core's evidence journal cannot be appended to: \(error)"
        }
    }

    // MARK: Running

    /// Asks the running appender to append soon. It never blocks, and wakes during an append coalesce into one more.
    func signal() {
        wake.withLock { _ = $0?.yield() }
    }

    /// Appends once, then whenever woken, until the task is cancelled.
    func run() async {
        let (wakes, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        wake.withLock { $0 = continuation }
        continuation.yield()
        for await _ in wakes {
            _ = catchUp()
        }
        wake.withLock { $0 = nil }
    }

    /// Appends what the ledger committed, and the cut it ends at, as at a clean stop, then stops: the ledger's commits
    /// no longer wake the keeper, and nothing is appended or witnessed afterwards. Closing twice does nothing more.
    func close() {
        storage.observeLedgerCommits(nil)
        let already = state.withLock { $0.closed }
        guard !already else { return }
        let outcome: Result<CoreJournalAppend, any Error> = Result { try append(extra: [], final: true) }
        appending.withLock { _ in state.withLock { $0.closed = true } }
        switch outcome {
        case .success(let append):
            logger.notice(
                "Core's evidence journal closed",
                ["sequence": .public("\(append.record.sequence)"), "entries": .count(append.entries)])
        case .failure(let error):
            logger.warning(
                "Core's evidence journal could not record the clean stop", ["problem": .private(Self.problem(error))])
        }
    }

    // MARK: Status

    /// The journal's state, for Core's status.
    func status() -> CoreJournalDTO {
        let (problem, cached) = state.withLock { ($0.problem, $0.record) }
        let record = (try? ledger.journalRecord()) ?? cached
        return Self.status(
            directory: placement.directory, separateVolume: placement.separateVolume, record: record, problem: problem)
    }

    /// The status of a journal in `directory`, or of none, as the ledger's `record` describes it.
    static func status(directory: URL?, separateVolume: Bool?, record: CoreJournalRecord?, problem: String?)
        -> CoreJournalDTO
    {
        CoreJournalDTO(
            directory: directory?.path, separateVolume: separateVolume, journal: record?.journal.text,
            sequence: record?.sequence ?? 0, cutPosition: record?.cut?.position,
            recordedAt: record.map { Date(timeIntervalSince1970: TimeInterval($0.recordedMilliseconds) / 1000) },
            replaces: record?.replaces?.journal.text, problem: problem)
    }
}

extension HostCore {
    /// Opens Core's evidence journal for `ledger` when `settings` configure its directory; a ledger that keeps a journal
    /// needs that directory configured. A ledger held for review writes nothing to its journal, since how the journal
    /// continues is the review's to settle: its journal is checked as Core checks it when it starts, without writing,
    /// and the state is returned without a keeper.
    static func openJournal(
        _ settings: CoreHostSettings, ledger: CoreLedger, storage: LisaStorage, dataDirectory: URL, held: Bool,
        clock: any WallClock, logger: Logger
    ) throws(HostError) -> (keeper: CoreJournalKeeper?, state: CoreJournalDTO?) {
        let record: CoreJournalRecord?
        do {
            record = try ledger.journalRecord()
        } catch {
            throw .coreUnavailable("Core's record of its evidence journal cannot be read: \(error)")
        }
        if held {
            let state = checkJournal(
                settings.journalDirectory, onDataVolumeAccepted: settings.journalOnDataVolume,
                dataDirectory: dataDirectory, record: record, held: true, inspect: ledger.inspectJournal)
            if let problem = state?.problem {
                logger.warning(
                    "Core is held for review, and would not start with its evidence journal",
                    ["problem": .private(problem)])
            }
            return (nil, state)
        }
        guard let directory = settings.journalDirectory else {
            guard record == nil else { throw .coreUnavailable(unconfiguredJournal) }
            return (nil, nil)
        }
        let keeper = try CoreJournalKeeper.open(
            ledger: ledger, storage: storage, directory: directory, dataDirectory: dataDirectory,
            onDataVolumeAccepted: settings.journalOnDataVolume, clock: clock, logger: logger)
        return (keeper, nil)
    }

    /// Why Core does not start when its ledger keeps a journal and no directory is configured.
    static let unconfiguredJournal =
        "this Core keeps an evidence journal, and core.journalDirectory is not configured: configure the directory "
        + "that holds it, or, when that journal is lost, an empty directory, then run `lisa core journal start "
        + "--replacing`"

    /// The state of the journal configured in `directory` for a ledger whose record is `record`, as Core would find it
    /// when it starts, checked without writing by `inspect`; nil when no directory is configured and the ledger keeps
    /// no journal. A problem is reported with what the owner can do, which differs while a restore holds the ledger
    /// (`held`).
    static func checkJournal(
        _ directory: URL?, onDataVolumeAccepted: Bool, dataDirectory: URL, record: CoreJournalRecord?, held: Bool,
        inspect: (CoreJournalDirectory) throws -> Void
    ) -> CoreJournalDTO? {
        guard let directory else {
            guard record != nil else { return nil }
            return CoreJournalKeeper.status(
                directory: nil, separateVolume: nil, record: record, problem: unconfiguredJournal)
        }
        let placement: CoreJournalPlacement
        do throws(HostError) {
            placement = try CoreJournalPlacement.check(
                directory, dataDirectory: dataDirectory, onDataVolumeAccepted: onDataVolumeAccepted)
        } catch {
            return CoreJournalKeeper.status(
                directory: directory, separateVolume: nil, record: record, problem: reason(error))
        }
        var problem: String?
        do {
            try inspect(CoreJournalDirectory(directory))
        } catch let error as CoreJournalError {
            problem =
                held
                ? CoreJournalKeeper.heldGuidance(error, directory: directory)
                : CoreJournalKeeper.openingGuidance(error, directory: directory)
        } catch {
            problem = "Core's evidence journal cannot be checked: \(error)"
        }
        return CoreJournalKeeper.status(
            directory: directory, separateVolume: placement.separateVolume, record: record, problem: problem)
    }

    /// Why Core could not be opened, without the words that say so.
    static func reason(_ error: HostError) -> String {
        if case .coreUnavailable(let reason) = error { return reason }
        return error.description
    }
}

/// What an owner's step, while no host runs, appended to Core's evidence journal.
public struct CoreJournalStepSummary: Codable, Hashable, Sendable {
    /// The journal the ledger keeps, or nil when it keeps none.
    public var journal: String?
    /// The last entry the ledger published there after the step, 0 before its first.
    public var sequence: Int64
    /// How many entries the step appended.
    public var entries: Int
    /// Why nothing was appended, or nil. The step stands either way: a host appends what is missing when it starts
    /// with this journal.
    public var problem: String?
}

extension LisaHost {
    /// Appends to Core's evidence journal what an owner's step committed to the ledger in `storage`, opened for
    /// writing while no host runs, as a host would at its next start: the journal is checked first, and the entries
    /// are signed with `signingKey`, Core's current key. Returns nil when the ledger keeps no journal and none is
    /// configured, or keeps none yet: the host begins it. What could not be appended is reported, never thrown.
    static func appendJournalOffline(
        _ settings: HostSettings, storage: LisaStorage, signingKey: SoftwareP256SigningKey, now: Date
    ) -> CoreJournalStepSummary? {
        func recorded() -> CoreJournalRecord? { (try? CoreLedgerInspection(storage: storage).journalRecord()) ?? nil }
        func refused(_ problem: String) -> CoreJournalStepSummary {
            let record = recorded()
            return CoreJournalStepSummary(
                journal: record?.journal.text, sequence: record?.sequence ?? 0, entries: 0, problem: problem)
        }
        guard let core = settings.core else { return nil }
        guard let directory = core.journalDirectory else {
            return recorded() == nil ? nil : refused(HostCore.unconfiguredJournal)
        }
        do throws(HostError) {
            _ = try CoreJournalPlacement.check(
                directory, dataDirectory: settings.dataDirectory, onDataVolumeAccepted: core.journalOnDataVolume)
        } catch {
            return refused(HostCore.reason(error))
        }
        do {
            guard
                let append = try CoreLedger.appendJournal(
                    storage: storage, directory: CoreJournalDirectory(directory), signingKeys: [signingKey],
                    nowMilliseconds: milliseconds(now))
            else { return nil }
            return CoreJournalStepSummary(
                journal: append.record.journal.text, sequence: append.record.sequence, entries: append.entries,
                problem: nil)
        } catch let error as CoreJournalError {
            return refused(CoreJournalKeeper.openingGuidance(error, directory: directory))
        } catch {
            return refused("Core's evidence journal cannot be appended to: \(error)")
        }
    }
}

/// The evidence journal in the configured directory, verified, as the owner's command reports it.
public struct CoreJournalCheckSummary: Codable, Hashable, Sendable {
    /// The configured directory.
    public var directory: String
    public var dataset: String
    /// The journal it holds, or nil when it holds no entry.
    public var journal: String?
    /// The last entry, its digest and when it was appended, in milliseconds since 1970; 0 and nil without entries.
    public var sequence: Int64
    public var digest: String?
    public var appendedAt: Int64?
    /// The change-log position of the last entry's cut: the journal holds every fact Core committed through it.
    public var cutPosition: Int64?
    /// The journal that the first entry says this one replaced, and the last entry this ledger had written there.
    public var replaces: String?
    public var replacesSequence: Int64?
    /// How many writer incarnations appended entries, and the keys that signed them, as key IDs.
    public var writers: Int
    public var signers: [String]
    /// How many events of each kind the entries hold.
    public var events: [String: Int]
    /// The journal and the last entry the ledger recorded publishing there, or nil when it keeps no journal.
    public var recordedJournal: String?
    public var recordedSequence: Int64?
    /// Why Core would not start with this journal, or nil.
    public var problem: String?
}

/// A new evidence journal that the owner began in place of the one Core kept.
public struct CoreJournalStartSummary: Codable, Hashable, Sendable {
    public var directory: String
    /// The new journal, and the entries it holds now: its first, with Core's signing-key history.
    public var journal: String
    public var sequence: Int64
    /// The journal it replaces, and the last entry this ledger recorded publishing there, which the first entry names.
    public var replaces: String
    public var replacesSequence: Int64
}

extension LisaHost {
    /// Verifies every entry of the evidence journal in the configured directory for the Core dataset of `settings`,
    /// from the keys of Core's signing-key history (``CoreJournal/verify(_:dataset:keys:)``), and compares the journal
    /// with the ledger's record of it, as Core would at its start. It holds the data directory's lock and reads the
    /// database through a connection that cannot write; nothing is written.
    ///
    /// - Throws: ``CoreJournalError`` when an entry cannot be read or the journal does not verify.
    public static func verifyCoreJournal(settings: HostSettings, now: Date = Date()) throws -> CoreJournalCheckSummary {
        guard let core = settings.core else {
            throw HostError.coreUnavailable("Core mode is off in the configuration (core.enabled)")
        }
        guard let directory = core.journalDirectory else {
            throw HostError.refused("core.journalDirectory is not configured: there is no evidence journal to verify")
        }
        return try readReview(settings, now: now) { storage in
            let ledger = try CoreLedgerInspection(storage: storage)
            let status = try ledger.overview().status
            let verification = try ledger.verifyJournal(CoreJournalDirectory(directory))
            let record = try ledger.journalRecord()
            let state = HostCore.checkJournal(
                directory, onDataVolumeAccepted: core.journalOnDataVolume, dataDirectory: settings.dataDirectory,
                record: record, held: status.recovery != nil, inspect: ledger.inspectJournal)
            return CoreJournalCheckSummary(
                directory: directory.path, dataset: status.dataset.text, journal: verification?.journal.text,
                sequence: verification?.sequence ?? 0, digest: verification?.digest.text,
                appendedAt: verification?.recordedMilliseconds, cutPosition: verification?.cut.position,
                replaces: verification?.replaces?.journal.text, replacesSequence: verification?.replaces?.sequence,
                writers: verification?.writers.count ?? 0, signers: verification?.signers.map(\.hex) ?? [],
                events: verification?.events ?? [:], recordedJournal: record?.journal.text,
                recordedSequence: record?.sequence, problem: state?.problem)
        }
    }

    /// Begins a new evidence journal in the configured directory, which must hold no entry, in place of the journal
    /// the Core dataset of `settings` keeps: when that journal was lost, or holds entries this ledger did not write
    /// (``CoreLedger/replaceJournal(storage:directory:signingKeys:settings:nowMilliseconds:)``). Its first entry names
    /// the old journal and is signed with Core's signing key from `secrets`. The old journal is neither read nor
    /// changed. No host may run: this holds the data directory's lock.
    public static func startCoreJournal(settings: HostSettings, secrets: any SecretStore, now: Date = Date()) throws
        -> CoreJournalStartSummary
    {
        guard let core = settings.core else {
            throw HostError.coreUnavailable("Core mode is off in the configuration (core.enabled)")
        }
        guard let directory = core.journalDirectory else {
            throw HostError.refused(
                "core.journalDirectory is not configured: configure an empty directory on another volume for the new "
                    + "journal")
        }
        do throws(HostError) {
            _ = try CoreJournalPlacement.check(
                directory, dataDirectory: settings.dataDirectory, onDataVolumeAccepted: core.journalOnDataVolume)
        } catch {
            throw HostError.refused(HostCore.reason(error))
        }
        let signingKey = try coreSigningKey(settings, secrets: secrets)
        let append = try changeReview(settings, mode: "core-journal", now: now) { storage in
            try CoreLedger.replaceJournal(
                storage: storage, directory: CoreJournalDirectory(directory), signingKeys: [signingKey],
                nowMilliseconds: milliseconds(now))
        }
        guard let replaces = append.record.replaces else {
            throw HostError.coreUnavailable("the new journal's record names no journal it replaced")
        }
        return CoreJournalStartSummary(
            directory: directory.path, journal: append.record.journal.text, sequence: append.record.sequence,
            replaces: replaces.journal.text, replacesSequence: replaces.sequence)
    }
}
