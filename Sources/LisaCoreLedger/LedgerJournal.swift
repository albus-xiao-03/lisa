// Core's evidence journal in the ledger (R2 plan §6). The ledger records which journal it keeps and the last entry it
// published there, derives what it committed since that entry's cut from tables it only appends to, and appends it.
// An append records the entry it is about to publish as pending, publishes it, then records it as the last: after a
// crash, a pending entry the journal holds with that digest is adopted, one it does not hold is forgotten, and any
// other entry under that sequence is another writer's. When Core starts, the journal must end exactly at the entry the
// ledger recorded last: entries after it were written by another copy of the dataset, or before this database was
// rewound, and a journal that ends before it lost entries. The facts are derived again from the ledger's own tables,
// so a pass that stops halfway repeats some of them in the next, and an outage of the journal's volume loses no fact
// the ledger keeps. Submissions are the one fact the ledger does not keep: they are appended as they are witnessed.
// A ledger that a restore holds writes nothing to its journal; the review reads it instead (LedgerWitness.swift), and
// the last release may make the ledger the writer of entries it did not publish, which its next entry announces.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaStore
import LisaSyncProtocol

/// The ledger's record of its evidence journal.
public struct CoreJournalRecord: Hashable, Sendable {
    public let journal: JournalID
    /// The last entry this ledger published there, or 0 before its first.
    public let sequence: Int64
    /// That entry's digest, absent exactly when the sequence is 0.
    public let digest: Digest256?
    /// That entry's cut: the journal's last verified cut.
    public let cut: CoreJournalCut?
    /// The writer incarnation that appended that entry.
    public let incarnation: IncarnationID?
    /// The digest of the entry after it, which the ledger began to publish and has not recorded since.
    public let pendingDigest: Digest256?
    /// The journal this one replaced, when the owner started this one in its place.
    public let replaces: CoreJournalReference?
    /// When the record last changed, in milliseconds since 1970.
    public let recordedMilliseconds: Int64
    /// When the ledger adopted the last entry, which another writer published, as the last release of a restore that
    /// read the journal does; nil once the ledger publishes an entry itself. Its next entry begins with a writer event.
    public let adoptedMilliseconds: Int64?
}

/// How the ledger found its journal when Core started.
public enum CoreJournalOpening: Hashable, Sendable {
    /// The ledger kept no journal, and began one in the directory, which held no entry. Its first entry is published
    /// by the first append.
    case started(CoreJournalRecord)
    /// The journal ends at the entry the ledger recorded last.
    case continued(CoreJournalRecord)

    public var record: CoreJournalRecord {
        switch self {
        case .started(let record), .continued(let record): record
        }
    }
}

/// What one append published.
public struct CoreJournalAppend: Hashable, Sendable {
    /// The entries it published.
    public let entries: Int
    /// The ledger's record afterwards.
    public let record: CoreJournalRecord
}

extension CoreLedger {
    // MARK: The record

    /// The ledger's record of its evidence journal, or nil when it keeps none.
    public func journalRecord() throws -> CoreJournalRecord? {
        try storage.ledgerRead { session, _ in try journalRecord(session) }
    }

    func journalRecord(_ session: SQLiteSession) throws -> CoreJournalRecord? {
        guard
            let row = try session.query(
                """
                SELECT journal, sequence, digest, cut, incarnation, pending_digest, replaced_journal, replaced_sequence,
                    replaced_digest, recorded_ms, adopted_ms
                FROM ledger_journal WHERE singleton = 1
                """
            ).first
        else { return nil }
        do {
            guard let journal = row[0].blob, let sequence = row[1].integer, let recorded = row[9].integer else {
                throw CoreLedgerError.corrupt("journal record")
            }
            let replaces = try row[6].blob.map { replaced in
                try CoreJournalReference(
                    journal: JournalID(bytes: replaced), sequence: row[7].integer ?? -1,
                    digest: row[8].blob.map { try Digest256(bytes: $0) })
            }
            return CoreJournalRecord(
                journal: try JournalID(bytes: journal), sequence: sequence,
                digest: try row[2].blob.map { try Digest256(bytes: $0) },
                cut: try row[3].blob.map { try CoreJournalCut(recorded: $0) },
                incarnation: try row[4].blob.map { try IncarnationID(bytes: $0) },
                pendingDigest: try row[5].blob.map { try Digest256(bytes: $0) }, replaces: replaces,
                recordedMilliseconds: recorded, adoptedMilliseconds: row[10].integer)
        } catch let error as CoreLedgerError {
            throw error
        } catch {
            throw CoreLedgerError.corrupt("journal record: \(error)")
        }
    }

    // MARK: Cuts and facts

    /// The ledger's cut now.
    func journalCut(_ session: SQLiteSession) throws -> CoreJournalCut {
        let identity = try identity(session)
        func number(_ sql: String) throws -> Int64 { try session.query(sql).first?.first?.integer ?? 0 }
        do {
            return try CoreJournalCut(
                epoch: identity.epoch, position: identity.position, rosterVersion: identity.rosterVersion,
                keys: number("SELECT COUNT(*) FROM ledger_signing_keys"),
                epochs: number("SELECT COUNT(*) FROM ledger_epochs"),
                heads: number("SELECT COALESCE(MAX(ordinal), 0) FROM ledger_heads"),
                fences: number("SELECT COALESCE(MAX(ordinal), 0) FROM ledger_fences"),
                restores: number("SELECT COUNT(*) FROM ledger_restores"))
        } catch let error as ProtocolError {
            throw CoreLedgerError.corrupt("the ledger's cut: \(error)")
        }
    }

    /// The facts the ledger committed after `cut` and through `current`, read from its own tables: new signing keys with
    /// the statements that introduced them, or the re-anchors that opened them, epochs, roster versions with the
    /// revocations each made, recovery heads, tombstones, fences and restores, in that order. Signer events come first,
    /// so the first entry of a pass holds the statement of a key that signs it.
    func journalEvents(_ session: SQLiteSession, since cut: CoreJournalCut, through current: CoreJournalCut) throws
        -> [CoreJournalEvent]
    {
        func corrupt(_ what: String) -> CoreLedgerError { CoreLedgerError.corrupt("\(what) row") }
        var events = [CoreJournalEvent]()
        let keys = try session.query(
            "SELECT ordinal, key_id FROM ledger_signing_keys WHERE ordinal >= ? ORDER BY ordinal", [.integer(cut.keys)])
        if !keys.isEmpty {
            // Every key after the first came with the continuity statement that introduced it, or with the re-anchor
            // that opened it after the key before it was lost.
            let statements = try continuity(session)
            for row in keys {
                guard let ordinal = row[0].integer, ordinal >= 1, let text = row[1].text else {
                    throw corrupt("signing key")
                }
                let keyID = try KeyID(hex: text)
                if let statement = statements.first(where: { KeyID($0.body.newKey) == keyID }) {
                    events.append(.signer(statement))
                } else if let reanchor = try session.query(
                    """
                    SELECT restore_id, lost_key_id, new_key, effective_position FROM ledger_reanchors
                    WHERE new_key_id = ? AND effective_position IS NOT NULL
                    """, [.text(keyID.hex)]
                ).first, let run = reanchor[0].blob, let lost = reanchor[1].text, let key = reanchor[2].blob,
                    let position = reanchor[3].integer
                {
                    events.append(
                        .reanchor(
                            run: try RestoreID(bytes: run), lostKeyID: try KeyID(hex: lost),
                            newKey: try P256PublicKey(spkiDER: key), effectivePosition: position))
                } else {
                    throw corrupt("signing key")
                }
            }
        }
        for row in try session.query(
            "SELECT ordinal, epoch, confirmation, start_position FROM ledger_epochs WHERE ordinal >= ? ORDER BY ordinal",
            [.integer(cut.epochs)])
        {
            guard let ordinal = row[0].integer, let epoch = row[1].blob, let confirmation = row[2].integer,
                let start = row[3].integer
            else { throw corrupt("epoch") }
            events.append(
                .epoch(
                    ordinal: ordinal, epoch: try RecoveryEpoch(bytes: epoch), confirmation: confirmation,
                    startPosition: start))
        }
        let rosters = try session.query(
            "SELECT version, epoch, position, digest, roster FROM ledger_rosters WHERE version > ? ORDER BY version",
            [.integer(cut.rosterVersion)])
        if !rosters.isEmpty {
            guard
                let bytes = try session.query(
                    "SELECT roster FROM ledger_rosters WHERE version = ?", [.integer(cut.rosterVersion)]
                ).first?[0].blob
            else { throw corrupt("roster") }
            var earlier = try SignedRoster(canonicalBytes: bytes, limits: limits.controlJSON).body
            for row in rosters {
                guard let version = row[0].integer, let epoch = row[1].blob, let position = row[2].integer,
                    let digest = row[3].blob, let bytes = row[4].blob
                else { throw corrupt("roster") }
                let roster = try SignedRoster(canonicalBytes: bytes, limits: limits.controlJSON).body
                events.append(
                    .roster(
                        version: version, epoch: try RecoveryEpoch(bytes: epoch), position: position,
                        digest: try Digest256(bytes: digest)))
                for member in roster.members where member.status == .revoked {
                    guard earlier.member(member.installation)?.status != .revoked, let revokedAt = member.revokedAt
                    else { continue }
                    events.append(
                        .revocation(
                            installation: member.installation, position: revokedAt.value, rosterVersion: version))
                }
                earlier = roster
            }
        }
        for row in try session.query(
            "SELECT ordinal, confirmation, head FROM ledger_heads WHERE ordinal > ? ORDER BY ordinal",
            [.integer(cut.heads)])
        {
            guard let ordinal = row[0].integer, let confirmation = row[1].integer, let head = row[2].blob else {
                throw corrupt("recovery head")
            }
            events.append(.head(ordinal: ordinal, confirmation: confirmation, digest: CoreJournal.headDigest(head)))
        }
        for row in try session.query(
            """
            SELECT entity_type, entity_id, tombstone_operation, tombstone_digest, position FROM ledger_entities
            WHERE tombstone_operation IS NOT NULL AND position > ? AND position <= ? ORDER BY position
            """, [.integer(cut.position), .integer(current.position)])
        {
            guard let typeText = row[0].text, let type = SyncEntityType(rawValue: typeText), let id = row[1].text,
                let operation = row[2].blob, let digest = row[3].blob, let position = row[4].integer
            else { throw corrupt("tombstone") }
            events.append(
                .deletion(
                    type: type, entity: try EntityReference(id), operation: try OperationID(bytes: operation),
                    digest: try Digest256(bytes: digest), position: position))
        }
        for row in try session.query(
            "SELECT ordinal, restore_id, copy_id, position FROM ledger_fences WHERE ordinal > ? ORDER BY ordinal",
            [.integer(cut.fences)])
        {
            guard row[0].integer != nil, let restore = row[1].blob, let copy = row[2].blob,
                let position = row[3].integer
            else { throw corrupt("fence") }
            events.append(
                .fence(restore: try RestoreID(bytes: restore), copy: try CopyID(bytes: copy), position: position))
        }
        for row in try session.query(
            """
            SELECT restore_id, manifest_digest, source_epoch, source_position, reserved_epoch FROM ledger_restores
            ORDER BY rowid LIMIT -1 OFFSET ?
            """, [.integer(cut.restores)])
        {
            guard let restore = row[0].blob, let manifest = row[1].blob, let sourceEpoch = row[2].blob,
                let sourcePosition = row[3].integer, let reserved = row[4].blob
            else { throw corrupt("restore") }
            events.append(
                .restore(
                    restore: try RestoreID(bytes: restore), manifestDigest: try Digest256(bytes: manifest),
                    sourceEpoch: try RecoveryEpoch(bytes: sourceEpoch), sourcePosition: sourcePosition,
                    reservedEpoch: try RecoveryEpoch(bytes: reserved)))
        }
        return events
    }

    // MARK: Opening

    /// Checks the journal in `directory` against the ledger's record of it, as Core does when it starts. An entry the
    /// ledger began to publish is settled first. When the ledger keeps no journal and the directory holds no entry, a
    /// new journal begins there; its first entry, with Core's signing-key history, is published by the first append.
    ///
    /// - Throws: ``CoreJournalError/mismatch(_:)`` when the directory holds entries of a journal the ledger does not
    ///   record; when it lacks the last entry the ledger recorded, or holds another entry under its sequence; or when
    ///   it holds entries after it, which another copy of the dataset wrote, or this copy before its database was
    ///   rewound. Core does not start on any of these.
    public func openJournal(_ directory: CoreJournalDirectory, nowMilliseconds now: Int64) throws -> CoreJournalOpening
    {
        let last = try directory.lastSequence()
        guard try journalRecord() != nil else {
            guard last == 0 else { throw Self.unrecordedEntries(last, in: directory) }
            return .started(
                try storage.ledgerWrite { session, _ -> CoreJournalRecord in
                    if try journalRecord(session) == nil {
                        try session.query(
                            "INSERT INTO ledger_journal (singleton, journal, sequence, recorded_ms) VALUES (1, ?, 0, ?)",
                            [.blob(JournalID.random().bytes), .integer(now)])
                        try securityEvent(session, kind: "journal_started", nowMilliseconds: now)
                    }
                    guard let record = try journalRecord(session) else {
                        throw CoreLedgerError.corrupt("journal record")
                    }
                    return record
                })
        }
        do {
            try settlePendingJournalEntry(in: directory, nowMilliseconds: now)
        } catch CoreJournalError.taken(let sequence) {
            throw Self.unpublishedPending(sequence)
        }
        guard let record = try journalRecord() else { throw CoreLedgerError.corrupt("journal record") }
        try requireJournalEnds(at: record, last: last, in: directory)
        return .continued(record)
    }

    /// Checks, without writing, that the journal in `directory` ends where this ledger recorded, as Core checks it
    /// when it starts (``openJournal(_:nowMilliseconds:)``): an entry the ledger began to publish counts as published
    /// when the journal holds it. A ledger that keeps no journal needs a directory that holds no entry. While a
    /// restore holds the ledger (R2-DEC-32), a journal its review read must end where the review read it last, and when
    /// the restore that installed the database did not read its journal, the directory must hold no entry: the last
    /// release begins a new journal there.
    ///
    /// - Throws: ``CoreJournalError/mismatch(_:)`` for every journal Core would not start with.
    public func inspectJournal(_ directory: CoreJournalDirectory) throws {
        let last = try directory.lastSequence()
        guard var record = try journalRecord() else {
            guard last == 0 else { throw Self.unrecordedEntries(last, in: directory) }
            return
        }
        if let pending = record.pendingDigest, try directory.containsEntry(record.sequence + 1) {
            let entry = try directory.entry(record.sequence + 1)
            guard entry.body.journal == record.journal, entry.body.digest == pending else {
                throw Self.unpublishedPending(record.sequence + 1)
            }
            record = CoreJournalRecord(
                journal: record.journal, sequence: entry.body.sequence, digest: pending, cut: entry.body.cut,
                incarnation: entry.body.incarnation, pendingDigest: nil, replaces: record.replaces,
                recordedMilliseconds: record.recordedMilliseconds, adoptedMilliseconds: nil)
        }
        if let restore = try storage.ledgerRead({ session, _ in try pendingUnwitnessedReplacement(session) }) {
            guard last == 0 else {
                throw CoreJournalError.mismatch(
                    "\(directory.url.path) holds \(last) journal entr\(last == 1 ? "y" : "ies"), and restore "
                        + "\(restore.text) did not read the journal its backup names: once the review releases it, "
                        + "Core begins a new journal in a directory that holds no entry")
            }
            return
        }
        let current = record
        if let witnessed = try storage.ledgerRead({ session, _ in try heldJournalWitness(session, current) }) {
            try requireJournalEnds(at: record, witnessed: witnessed, last: last, in: directory)
            return
        }
        try requireJournalEnds(at: record, last: last, in: directory)
    }

    /// Refuses unless the journal in `directory`, whose last entry is `last`, holds the entry `record` names and ends
    /// exactly at `witnessed`, the head that the review of a restore holding this ledger read last: the entries
    /// between them are the restore's witnessed tail, and an entry after it was written after the review read the
    /// journal.
    func requireJournalEnds(
        at record: CoreJournalRecord, witnessed: (restore: RestoreID, head: CoreWitnessHead), last: Int64,
        in directory: CoreJournalDirectory
    ) throws {
        let (restore, head) = witnessed
        for (sequence, digest, whose) in [
            (record.sequence, record.digest, "the last this ledger published there"),
            (head.sequence, head.digest, "the last the review of restore \(restore.text) read"),
        ] where sequence > 0 {
            guard last >= sequence else {
                throw CoreJournalError.mismatch(
                    "the journal in \(directory.url.path) ends at entry \(last), before entry \(sequence) of journal "
                        + "\(record.journal.text), \(whose): entries were lost, or the directory holds another journal")
            }
            guard try directory.entry(sequence).body.digest == digest else {
                throw CoreJournalError.mismatch(
                    "entry \(sequence) in \(directory.url.path) is not entry \(sequence) of journal "
                        + "\(record.journal.text), \(whose): the directory holds another journal, or another copy of "
                        + "this dataset wrote it")
            }
        }
        guard last == head.sequence else {
            let after = last - head.sequence
            throw CoreJournalError.mismatch(
                "the journal holds \(after) entr\(after == 1 ? "y" : "ies") after entry \(head.sequence), the last "
                    + "the review of restore \(restore.text) read: a copy of this dataset wrote "
                    + "\(after == 1 ? "it" : "them") after the review read the journal, and the review settles it "
                    + "with that copy in its inventory")
        }
    }

    /// The journal in `directory` holds `last` entries, and this ledger keeps no journal.
    static func unrecordedEntries(_ last: Int64, in directory: CoreJournalDirectory) -> CoreJournalError {
        .mismatch(
            "\(directory.url.path) holds \(last) journal entr\(last == 1 ? "y" : "ies"), and this ledger keeps no "
                + "journal: they belong to another journal or another copy of this dataset")
    }

    /// The journal holds another entry under `sequence` than the one this ledger began to publish there.
    static func unpublishedPending(_ sequence: Int64) -> CoreJournalError {
        .mismatch("entry \(sequence) is not the entry this ledger began to publish: another writer published it")
    }

    /// Refuses unless the journal in `directory`, whose last entry is `last`, ends exactly at the entry `record` names.
    func requireJournalEnds(at record: CoreJournalRecord, last: Int64, in directory: CoreJournalDirectory) throws {
        guard record.sequence > 0 else {
            guard last == 0 else {
                throw CoreJournalError.mismatch(
                    "\(directory.url.path) holds \(last) journal entr\(last == 1 ? "y" : "ies"), and this ledger has "
                        + "published none to journal \(record.journal.text): they belong to another journal or "
                        + "another copy of this dataset")
            }
            return
        }
        guard last >= record.sequence else {
            throw CoreJournalError.mismatch(
                "the journal in \(directory.url.path) ends at entry \(last), and this ledger published entry "
                    + "\(record.sequence) of journal \(record.journal.text): entries were lost, or the directory "
                    + "holds another journal")
        }
        let entry = try directory.entry(record.sequence)
        guard entry.body.journal == record.journal, entry.body.digest == record.digest else {
            throw CoreJournalError.mismatch(
                "entry \(record.sequence) in \(directory.url.path) is not the entry this ledger published there: the "
                    + "directory holds another journal, or another copy of this dataset wrote it")
        }
        guard last == record.sequence else {
            let after = last - record.sequence
            throw CoreJournalError.mismatch(
                "the journal holds \(after) entr\(after == 1 ? "y" : "ies") after entry \(record.sequence), the last "
                    + "this ledger published: another copy of this dataset wrote \(after == 1 ? "it" : "them"), or "
                    + "this database was restored or rewound to an earlier state")
        }
    }

    // MARK: Appending

    /// One entry a pass publishes: its events and the cut it carries.
    private struct PlannedJournalEntry {
        let events: [CoreJournalEvent]
        let cut: CoreJournalCut
    }

    /// What a pass read from the ledger: the record it extends, the writer and key of its entries, and the entries.
    private struct JournalPass {
        let record: CoreJournalRecord
        let dataset: DatasetID
        let origin: InstallationID
        let incarnation: IncarnationID
        let signer: KeyID
        let entries: [PlannedJournalEntry]
    }

    /// The most passes one append makes when Core's signing key changes between reading the ledger and signing.
    private static let maximumJournalPasses = 4

    /// Appends to the journal in `directory` every fact the ledger committed since the cut of the last entry it
    /// published there, then `extra`. Entries hold at most 128 events and 64 KiB; when one pass needs several, all but
    /// the last carry the earlier cut and the last carries the ledger's cut now, so that facts of a pass that stops
    /// halfway are derived again. A journal not begun yet begins with Core's signing-key history. With `final`, an
    /// entry is appended even without events when the ledger's cut moved, as at a clean stop. An entry the ledger
    /// began to publish is settled first. The journal must already be checked (``openJournal(_:nowMilliseconds:)``).
    ///
    /// - Throws: ``CoreJournalError/taken(sequence:)`` when the journal holds an entry this ledger did not publish
    ///   under the sequence it appends; ``CoreJournalError/write(_:)`` when an entry cannot be published; and
    ///   ``CoreJournalError/mismatch(_:)`` when the ledger keeps no journal, or the directory lacks the last entry the
    ///   ledger published there, as when it is the mount point of a volume that is not mounted.
    @discardableResult
    public func appendJournal(
        to directory: CoreJournalDirectory, extra: [CoreJournalEvent] = [], final: Bool = false,
        nowMilliseconds now: Int64
    ) throws -> CoreJournalAppend {
        try settlePendingJournalEntry(in: directory, nowMilliseconds: now)
        if let record = try journalRecord(), record.sequence > 0, try !directory.containsEntry(record.sequence) {
            throw CoreJournalError.mismatch(
                "\(directory.url.path) lacks entry \(record.sequence), the last this ledger published to journal "
                    + "\(record.journal.text): it is not the journal's directory, or the journal's volume is not "
                    + "mounted there")
        }
        var published = 0
        var finished = false
        for _ in 0..<Self.maximumJournalPasses {
            guard
                let pass = try storage.ledgerRead({ session, _ in
                    try planJournalPass(session, extra: extra, final: final)
                })
            else {
                finished = true
                break
            }
            let outcome = try publish(pass, to: directory, nowMilliseconds: now)
            published += outcome.entries
            if outcome.finished {
                finished = true
                break
            }
        }
        guard finished else {
            throw CoreJournalError.write("Core's signing key or its journal record kept changing during the append")
        }
        guard let record = try journalRecord() else { throw CoreLedgerError.corrupt("journal record") }
        return CoreJournalAppend(entries: published, record: record)
    }

    /// Plans one pass, or returns nil when there is nothing to append.
    private func planJournalPass(_ session: SQLiteSession, extra: [CoreJournalEvent], final: Bool) throws
        -> JournalPass?
    {
        guard let record = try journalRecord(session) else {
            throw CoreJournalError.mismatch("this ledger keeps no evidence journal")
        }
        guard record.pendingDigest == nil else { throw CoreLedgerError.corrupt("an unsettled journal entry") }
        let identity = try identity(session)
        let writer = try coreWriter(session)
        let current = try journalCut(session)
        var events = [CoreJournalEvent]()
        if record.sequence == 0 {
            do {
                events.append(
                    .start(
                        try CoreJournalStart(
                            keys: lineageKeys(session), continuity: lineageContinuity(session),
                            replaces: record.replaces)))
            } catch let error as ProtocolError {
                throw CoreJournalError.write("Core's signing-key history cannot begin a journal: \(error)")
            }
        }
        if record.sequence == 0 || record.incarnation != writer.incarnation || record.adoptedMilliseconds != nil {
            guard
                let row = try session.query(
                    "SELECT predecessor, predecessor_last_sequence FROM ledger_core_writer WHERE singleton = 1"
                ).first
            else { throw CoreLedgerError.corrupt("Core's writer row") }
            events.append(
                .writer(
                    origin: writer.origin, incarnation: writer.incarnation,
                    predecessor: try row[0].blob.map { try IncarnationID(bytes: $0) },
                    predecessorLastSequence: row[0].blob == nil ? nil : row[1].integer))
        }
        if record.sequence > 0, let since = record.cut {
            events += try journalEvents(session, since: since, through: current)
        }
        events += extra
        if events.isEmpty, !final || record.cut == current { return nil }
        let chunks = try Self.journalChunks(events)
        let earlier = record.cut ?? current
        return JournalPass(
            record: record, dataset: identity.dataset, origin: writer.origin, incarnation: writer.incarnation,
            signer: try currentKeyID(session),
            entries: chunks.enumerated().map { index, events in
                PlannedJournalEntry(events: events, cut: index == chunks.count - 1 ? current : earlier)
            })
    }

    /// Splits `events` into entries of at most 128 events and 56 KiB of them, leaving room for the rest of the entry.
    /// No events make one entry without any.
    static func journalChunks(_ events: [CoreJournalEvent]) throws -> [[CoreJournalEvent]] {
        let budget = CoreJournal.maximumEntryBytes - 8 * 1024
        var chunks = [[CoreJournalEvent]]()
        var chunk = [CoreJournalEvent]()
        var bytes = 0
        for event in events {
            let size = CanonicalJSON.encode(event.canonical).count + 1
            guard size <= budget else {
                throw CoreJournalError.write("a \(event.kind) event is larger than a journal entry can hold")
            }
            if chunk.count == CoreJournalEntryBody.maximumEvents || bytes + size > budget {
                chunks.append(chunk)
                chunk = []
                bytes = 0
            }
            chunk.append(event)
            bytes += size
        }
        chunks.append(chunk)
        return chunks
    }

    /// Publishes the entries of `pass` one by one: each is recorded as pending and signed in one transaction, only
    /// while the record still ends where the pass began and Core still signs with the pass's key, then published,
    /// then recorded as the last. Returns how many it published and whether it published them all.
    private func publish(_ pass: JournalPass, to directory: CoreJournalDirectory, nowMilliseconds now: Int64) throws
        -> (entries: Int, finished: Bool)
    {
        var sequence = pass.record.sequence
        var previous = pass.record.digest
        var published = 0
        for planned in pass.entries {
            let body: CoreJournalEntryBody
            do {
                body = try CoreJournalEntryBody(
                    journal: pass.record.journal, dataset: pass.dataset, sequence: sequence + 1, previous: previous,
                    origin: pass.origin, incarnation: pass.incarnation, recordedMilliseconds: now, cut: planned.cut,
                    events: planned.events, signerKeyID: pass.signer)
            } catch let error as ProtocolError {
                throw CoreJournalError.write("the entry cannot be built: \(error)")
            }
            let expected = (sequence: sequence, digest: previous)
            let signed = try storage.ledgerWrite { session, _ -> SignedCoreJournalEntry? in
                guard let record = try journalRecord(session), record.journal == pass.record.journal,
                    record.sequence == expected.sequence, record.digest == expected.digest,
                    record.pendingDigest == nil, try currentKeyID(session) == pass.signer
                else { return nil }
                let entry = try sign(body, session)
                try session.query(
                    "UPDATE ledger_journal SET pending_sequence = ?, pending_digest = ?, recorded_ms = ? WHERE singleton = 1",
                    [.integer(body.sequence), .blob(body.digest.bytes), .integer(now)])
                return entry
            }
            guard let signed else { return (published, false) }
            try directory.publish(signed)
            try recordPublishedJournalEntry(body, nowMilliseconds: now)
            sequence = body.sequence
            previous = body.digest
            published += 1
        }
        return (published, true)
    }

    /// Records `body`, which the journal holds, as the last entry this ledger published.
    private func recordPublishedJournalEntry(_ body: CoreJournalEntryBody, nowMilliseconds now: Int64) throws {
        try storage.ledgerWrite { session, _ in
            guard let record = try journalRecord(session), record.journal == body.journal,
                record.sequence == body.sequence - 1, record.pendingDigest == body.digest
            else { throw CoreLedgerError.corrupt("the journal record changed while an entry was published") }
            try session.query(
                """
                UPDATE ledger_journal SET sequence = ?, digest = ?, cut = ?, incarnation = ?, pending_sequence = NULL,
                    pending_digest = NULL, recorded_ms = ?, adopted_ms = NULL
                WHERE singleton = 1
                """,
                [
                    .integer(body.sequence), .blob(body.digest.bytes), .blob(body.cut.canonicalBytes),
                    .blob(body.incarnation.bytes), .integer(now),
                ])
        }
    }

    /// Settles an entry the ledger began to publish and did not record as published: adopted, once the directory is
    /// synced, when the journal holds it with the digest the ledger recorded; forgotten when the journal holds no
    /// entry under its sequence.
    ///
    /// - Throws: ``CoreJournalError/taken(sequence:)`` when the journal holds another entry under that sequence.
    func settlePendingJournalEntry(in directory: CoreJournalDirectory, nowMilliseconds now: Int64) throws {
        guard let record = try journalRecord(), let pending = record.pendingDigest else { return }
        let sequence = record.sequence + 1
        guard try directory.containsEntry(sequence) else {
            try storage.ledgerWrite { session, _ in
                try session.query(
                    """
                    UPDATE ledger_journal SET pending_sequence = NULL, pending_digest = NULL, recorded_ms = ?
                    WHERE singleton = 1 AND pending_digest = ?
                    """, [.integer(now), .blob(pending.bytes)])
            }
            return
        }
        let entry = try directory.entry(sequence)
        guard entry.body.journal == record.journal, entry.body.digest == pending else {
            throw CoreJournalError.taken(sequence: sequence)
        }
        try directory.synchronize()
        try recordPublishedJournalEntry(entry.body, nowMilliseconds: now)
    }

    // MARK: Containment

    /// Closes admission because the journal holds an entry under `sequence` that this ledger did not publish, and
    /// records the security event, in one transaction: another copy of the dataset is writing, or this database was
    /// rewound while Core ran. Admission opens again only by the owner's decision.
    public func containForeignJournalEntry(sequence: Int64, observed: Digest256?, nowMilliseconds now: Int64) throws {
        try storage.ledgerWrite { session, _ in
            try session.query("UPDATE ledger_identity SET admission_open = 0 WHERE singleton = 1")
            try securityEvent(session, kind: "journal_foreign_entry", observed: observed, nowMilliseconds: now)
        }
    }

    // MARK: While no host runs

    /// Appends to the journal in `directory` what the ledger in `storage` committed since its last entry there, as a
    /// host would, after an owner's command changed the ledger while no host runs. It signs with the current key among
    /// `signingKeys`. The journal is checked first, as at a host's start. Returns nil when the ledger keeps no journal.
    public static func appendJournal(
        storage: LisaStorage, directory: CoreJournalDirectory, signingKeys: [SoftwareP256SigningKey],
        settings: CoreLedgerSettings = CoreLedgerSettings(), nowMilliseconds now: Int64
    ) throws -> CoreJournalAppend? {
        let ledger = CoreLedger(reviewing: storage, signingKeys: signingKeys, settings: settings)
        guard try ledger.journalRecord() != nil else { return nil }
        _ = try ledger.openJournal(directory, nowMilliseconds: now)
        return try ledger.appendJournal(to: directory, nowMilliseconds: now)
    }

    /// Begins a new journal in `directory`, which must hold no entry, in place of the one the ledger in `storage` keeps,
    /// while no host runs: when that journal was lost, or holds entries this ledger did not write. The old journal is
    /// not read or changed, and stays evidence. The new journal's first entry names it, with the last entry this ledger
    /// recorded publishing there, and is published at once with the current key among `signingKeys`. Neither a copy
    /// fenced for the review of a restore made elsewhere nor a ledger that a restore holds for review does this: a
    /// held ledger writes nothing to its journal until the review releases it.
    public static func replaceJournal(
        storage: LisaStorage, directory: CoreJournalDirectory, signingKeys: [SoftwareP256SigningKey],
        settings: CoreLedgerSettings = CoreLedgerSettings(), nowMilliseconds now: Int64
    ) throws -> CoreJournalAppend {
        let held = try directory.lastSequence()
        guard held == 0 else {
            throw CoreJournalError.directory(
                "\(directory.url.path) holds \(held) journal entr\(held == 1 ? "y" : "ies"): a new journal begins in a "
                    + "directory that holds none")
        }
        let ledger = CoreLedger(reviewing: storage, signingKeys: signingKeys, settings: settings)
        try storage.ledgerWrite { session, _ in
            try requireNotFenced(session)
            guard try ledger.recoveryHold(session) == nil else {
                throw CoreLedgerError.invalidRequest(
                    "a restore holds this Core for review, and a held ledger writes nothing to its evidence journal: "
                        + "start a new journal once the review releases it")
            }
            guard let record = try ledger.journalRecord(session) else {
                throw CoreLedgerError.invalidRequest(
                    "this Core keeps no evidence journal yet: the host begins one in the configured directory when it "
                        + "starts")
            }
            // A new journal is signed by the current key: one the owner cannot supply is refused before anything
            // changes.
            _ = try ledger.currentKey(session)
            try ledger.beginReplacingJournal(session, record, nowMilliseconds: now)
        }
        return try ledger.appendJournal(to: directory, nowMilliseconds: now)
    }

    /// Records, in the caller's transaction, a new journal at sequence 0 in place of the one `record` names, which it
    /// names as replaced with the last entry this ledger recorded publishing there, and records the security event.
    /// A journal that never began, which itself replaced one, holds no entry to name: the new journal names the one it
    /// replaced. Core begins the new journal in a directory that holds no entry: its first entry names the old one.
    func beginReplacingJournal(_ session: SQLiteSession, _ record: CoreJournalRecord, nowMilliseconds now: Int64)
        throws
    {
        var replaced: [SQLiteValue] = [
            .blob(record.journal.bytes), .integer(record.sequence), record.digest.map { .blob($0.bytes) } ?? .null,
        ]
        if record.sequence == 0, let earlier = record.replaces {
            replaced = [
                .blob(earlier.journal.bytes), .integer(earlier.sequence),
                earlier.digest.map { .blob($0.bytes) } ?? .null,
            ]
        }
        try session.query(
            """
            UPDATE ledger_journal SET journal = ?, sequence = 0, digest = NULL, cut = NULL, incarnation = NULL,
                pending_sequence = NULL, pending_digest = NULL, replaced_journal = ?, replaced_sequence = ?,
                replaced_digest = ?, recorded_ms = ?, adopted_ms = NULL
            WHERE singleton = 1
            """,
            [.blob(JournalID.random().bytes)] + replaced + [.integer(now)])
        try securityEvent(session, kind: "journal_replaced", nowMilliseconds: now)
    }

    // MARK: Verifying

    /// Verifies every entry of the journal in `directory` (``CoreJournal/verify(_:dataset:keys:)``) for this ledger's
    /// dataset, from the keys of its signing-key history. Returns nil when the directory holds no entry.
    public func verifyJournal(_ directory: CoreJournalDirectory) throws -> CoreJournalVerification? {
        let (dataset, keys) = try storage.ledgerRead { session, _ in
            (try identity(session).dataset, try keyHistory(session).map(\.key))
        }
        return try CoreJournal.verify(directory, dataset: dataset, keys: keys)
    }
}
