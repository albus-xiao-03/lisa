// Reading a Core ledger for the owner's administration (R2 plan §5.1): the same overview, invitations and
// introductions from the host's open ledger and, while no host runs, from a database that the owner's command opened
// for reading only. Inspection holds no signing key and starts no writer, so it can neither sign nor change anything.

import LisaStore

/// What the owner's administration reads of a ledger.
public protocol CoreLedgerReading: Sendable {
    /// The summary, the current roster's members, the replication reports and the sightings, from one consistent
    /// snapshot.
    func overview() throws -> LedgerOverview

    /// Every invitation, newest first, with its state at `now`. Reading never closes an invitation: one past its
    /// expiry reads `expired` whether or not a sweep has recorded it.
    func invitations(nowMilliseconds now: Int64) throws -> [LedgerInvitation]

    /// Every introduction attempt, newest first, with its state at `now`. Reading never closes an attempt: one open or
    /// waiting past its deadline reads `expired` whether or not a sweep has recorded it.
    func introductions(nowMilliseconds now: Int64) throws -> [LedgerIntroduction]
}

extension CoreLedger: CoreLedgerReading {}

/// A Core ledger read without opening it: no key, no writer incarnation, no roster publication. Give it storage
/// opened with `LisaStorage.openForReading(path:)`, under the data directory's lock, so that no write can happen at
/// all.
public struct CoreLedgerInspection: CoreLedgerReading {
    private let ledger: CoreLedger

    /// - Throws: `CoreLedgerError.notInitialized` when the database holds no ledger.
    public init(storage: LisaStorage, settings: CoreLedgerSettings = CoreLedgerSettings()) throws {
        guard try CoreLedger.exists(in: storage) else { throw CoreLedgerError.notInitialized }
        ledger = CoreLedger(readingFrom: storage, settings: settings)
    }

    public func overview() throws -> LedgerOverview {
        try ledger.overview()
    }

    public func invitations(nowMilliseconds now: Int64) throws -> [LedgerInvitation] {
        try ledger.invitations(nowMilliseconds: now)
    }

    public func introductions(nowMilliseconds now: Int64) throws -> [LedgerIntroduction] {
        try ledger.introductions(nowMilliseconds: now)
    }

    /// The record of `restore` with its coverage, whether or not a review released it, or nil when the ledger names no
    /// such restore.
    public func recoveryHold(restore: RestoreID) throws -> CoreRecoveryHold? {
        try ledger.recoveryHold(restore: restore)
    }

    /// Every restore the ledger records, with its review, newest first: the one the database recorded last comes
    /// first, whatever the clocks of the machines that ran the restores read.
    public func recoveryReviews() throws -> [CoreRecoveryReview] {
        try ledger.recoveryReviews()
    }

    /// The review of `restore`, or nil when the ledger records no such restore.
    public func recoveryReview(restore: RestoreID) throws -> CoreRecoveryReview? {
        try ledger.recoveryReview(restore: restore)
    }

    /// Every re-anchor the ledger records, newest first (LedgerReanchor.swift).
    public func reanchors() throws -> [CoreReanchor] {
        try ledger.reanchors()
    }

    /// The fences recorded in this database's ledger, oldest first: an unconsumed one keeps the copy from writing.
    public func fences() throws -> [CoreLedgerFence] {
        try ledger.fences()
    }

    /// The devices' evidence reports for `restore`, or for the restore that installed the database when `restore` is
    /// nil, in the order they arrived, with what each fact says of the history now.
    public func deviceEvidence(run restore: RestoreID? = nil) throws -> [CoreDeviceEvidence] {
        try ledger.deviceEvidence(run: restore)
    }

    /// The identity review of the restore that installed the database, or nil when no restore did.
    public func identityReview() throws -> CoreIdentityReview? {
        try ledger.identityReview()
    }

    /// The ledger's record of its evidence journal, or nil when it keeps none.
    public func journalRecord() throws -> CoreJournalRecord? {
        try ledger.journalRecord()
    }

    /// Verifies every entry of the journal in `directory` for this ledger's dataset, from the keys of its signing-key
    /// history. Returns nil when the directory holds no entry. Nothing is written.
    public func verifyJournal(_ directory: CoreJournalDirectory) throws -> CoreJournalVerification? {
        try ledger.verifyJournal(directory)
    }

    /// Checks, without writing, that the journal in `directory` ends where this ledger recorded, as Core checks it when
    /// it starts. Throws why Core would not start with it.
    public func inspectJournal(_ directory: CoreJournalDirectory) throws {
        try ledger.inspectJournal(directory)
    }
}
