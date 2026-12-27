// The evidence journal at a restore (R2 plan §6, §8 item 5; R2-DEC-32). A restore of a backup whose ledger kept an
// evidence journal reads that journal before it holds anything: verified from the backup's signing-key history, it must
// be the backup's journal and hold the backup's prefix, the entry the backup's ledger recorded publishing last. What
// the journal holds after the prefix, the witnessed tail, is what the dataset's writers committed and submitted after
// the cut: identifiers and digests, never content. The hold records it with the restore. The journal restricts and
// never releases: every ledger fact it witnessed must be in the history the review installs before a release, and a
// delivery it witnessed being submitted is settled as outcome unknown, never sent again blindly. The settlement and the
// release read the journal again: the settlement records what copies wrote until their fences, and an entry after the
// head it read means that a copy the inventory does not fence wrote it, which a release refuses. While a restore holds
// the ledger, the ledger's record of its journal stays at the backup's prefix, so that a backup of the held ledger
// never names the witnessed tail as its own; the last release makes the restored ledger the journal's writer at its
// head. When the owner restores without reading the journal, the last release begins a new one in its place, which
// names that journal with the last entry the installed history published there.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaStore
import LisaSyncProtocol

/// How a restore learned what its backup lacks after its cut.
public enum CoreRestoreWitnessMode: String, CaseIterable, Hashable, Sendable {
    /// The restore read the evidence journal its backup names, and recorded what it holds after the backup's prefix.
    case journal
    /// The owner restored without reading the journal its backup names: nothing witnessed the backup's tail, and the
    /// last release begins a new journal in its place, which names that one as replaced.
    case unwitnessed
    /// The backup's ledger kept no evidence journal: nothing witnessed its tail.
    case noJournal = "none"
}

/// Whether a restore reads the evidence journal its backup names.
public enum CoreRestoreJournalChoice: Hashable, Sendable {
    /// Read and verify the journal in the directory.
    case read(CoreJournalDirectory)
    /// Restore without it, at the owner's explicit choice.
    case unwitnessed
}

/// The journal's last entry when a witness read it.
public struct CoreWitnessHead: Hashable, Sendable {
    /// The entry's sequence: 0 when the journal held no entry.
    public let sequence: Int64
    /// The entry's digest, cut, when it was appended and the writer incarnation that appended it; nil when the
    /// sequence is 0.
    public let digest: Digest256?
    public let cut: CoreJournalCut?
    public let recordedMilliseconds: Int64?
    public let incarnation: IncarnationID?

    init(
        sequence: Int64, digest: Digest256?, cut: CoreJournalCut?, recordedMilliseconds: Int64?,
        incarnation: IncarnationID?
    ) {
        self.sequence = sequence
        self.digest = digest
        self.cut = cut
        self.recordedMilliseconds = recordedMilliseconds
        self.incarnation = incarnation
    }

    /// The last entry `body`.
    init(_ body: CoreJournalEntryBody) {
        self.init(
            sequence: body.sequence, digest: body.digest, cut: body.cut,
            recordedMilliseconds: body.recordedMilliseconds, incarnation: body.incarnation)
    }

    /// A journal that holds no entry.
    static let empty = CoreWitnessHead(
        sequence: 0, digest: nil, cut: nil, recordedMilliseconds: nil, incarnation: nil)
}

/// One event of the journal after a backup's prefix.
public struct CoreWitnessedEvent: Hashable, Sendable {
    /// The entry that holds the event, and the event's place among its events, from 0.
    public let sequence: Int64
    public let item: Int
    public let event: CoreJournalEvent
}

/// What a restore read of the evidence journal its backup names, before it holds the restored ledger
/// (``CoreRestore/readWitness(of:journal:nowMilliseconds:)``).
public struct CoreRestoreWitnessReading: Hashable, Sendable {
    public let mode: CoreRestoreWitnessMode
    /// The backup's journal and prefix, as its manifest names them; nil when its ledger kept no journal.
    public let prefix: CoreBackupJournal?
    /// The journal's last entry when the restore read it, and when it did; nil unless the restore read it.
    public let head: CoreWitnessHead?
    public let readMilliseconds: Int64?
    /// Every event of the entries after the prefix, in the journal's order.
    public let events: [CoreWitnessedEvent]
}

/// A ledger fact that the journal witnessed after a backup's cut, which the history under review does not hold.
public struct CoreUnheldFact: Hashable, Sendable {
    /// The entry that holds the fact's event.
    public let sequence: Int64
    public let event: CoreJournalEvent

    /// The fact, as the owner reads it.
    public var description: String {
        switch event {
        case .roster(let version, _, _, _): "roster version \(version)"
        case .revocation(let installation, let position, let version):
            "the revocation of installation \(installation.text) at position \(position) in roster version \(version)"
        case .signer(let statement):
            "Core signing key \(KeyID(statement.body.newKey).hex) from position "
                + "\(statement.body.effectivePosition.value)"
        case .head(let ordinal, _, _): "recovery head \(ordinal)"
        case .epoch(let ordinal, let epoch, _, _): "epoch \(epoch.text) (ordinal \(ordinal))"
        case .deletion(let type, let entity, _, _, _): "the deletion of \(type.rawValue) \(entity.rawValue)"
        case .fence(let restore, let copy, let position):
            "the fence of copy \(copy.text) for restore \(restore.text) at position \(position)"
        case .restore(let restore, _, _, _, _): "restore \(restore.text)"
        case .reanchor(_, let lost, let key, let position):
            "the re-anchor of Core signing key \(lost.hex) to \(KeyID(key).hex) from position \(position)"
        case .start, .writer, .submission: event.kind
        }
    }

    /// The facts of the event's kind, as one names several.
    static func plural(_ kind: String) -> String {
        switch kind {
        case "roster": "roster versions"
        case "revocation": "revocations"
        case "signer": "signing keys"
        case "head": "recovery heads"
        case "epoch": "epochs"
        case "deletion": "deletions"
        case "fence": "fences"
        case "restore": "restores"
        case "reanchor": "re-anchors"
        default: "\(kind) events"
        }
    }
}

/// What the evidence journal witnessed of a restore's backup, as the restore and its review recorded it.
public struct CoreRestoreWitness: Hashable, Sendable {
    public let mode: CoreRestoreWitnessMode
    /// The backup's journal and the last entry its ledger recorded publishing there; nil when its ledger kept none.
    public let journal: JournalID?
    public let prefixSequence: Int64?
    public let prefixDigest: Digest256?
    /// The journal's last entry when the review last read it, and when it did; nil unless the restore read the journal.
    public let head: CoreWitnessHead?
    public let readMilliseconds: Int64?
    /// When the restore recorded the witness, in milliseconds since 1970.
    public let recordedMilliseconds: Int64
    /// How many events of each kind the entries after the prefix hold.
    public let events: [String: Int]
    /// The delivery attempts witnessed after the prefix, in the journal's order.
    public let submissions: [CoreJournalSubmission]
    /// The witnessed ledger facts that the history does not hold, in the journal's order; empty once the restore is
    /// released.
    public let unheld: [CoreUnheldFact]
    /// Whether a re-anchor run recorded the witness (LedgerReanchor.swift): its prefix is then the entry the ledger
    /// recorded publishing last, not a backup's. It defaults to false, so that a witness built without it is a
    /// restore's.
    public internal(set) var isReanchorRun = false

    /// The distinct deliveries whose attempts were witnessed.
    public var witnessedDeliveries: Set<String> { Set(submissions.map(\.delivery.rawValue)) }

    /// What the unheld facts keep from a release: one reason for each kind of fact, in the journal's order, each
    /// saying what the journal's entries came after: the backup's cut, or the ledger's last entry for a re-anchor run.
    public var outstanding: [String] {
        unheldReasons(after: isReanchorRun ? "the ledger's last entry" : "the backup's cut")
    }

    /// What the unheld facts keep from a release, saying what the journal's entries came `after`: the backup's cut for
    /// a restore, the ledger's last entry for a re-anchor run (LedgerReanchor.swift).
    func unheldReasons(after cut: String) -> [String] {
        var kinds = [String]()
        var facts = [String: [CoreUnheldFact]]()
        for fact in unheld {
            if facts[fact.event.kind] == nil { kinds.append(fact.event.kind) }
            facts[fact.event.kind, default: []].append(fact)
        }
        return kinds.compactMap { kind in
            guard let all = facts[kind], let first = all.first else { return nil }
            if all.count == 1 {
                return "the history does not hold \(first.description), which the evidence journal witnessed in entry "
                    + "\(first.sequence) after \(cut)"
            }
            return "the history does not hold \(all.count) \(CoreUnheldFact.plural(kind)) that the evidence journal "
                + "witnessed after \(cut), the first \(first.description) in entry \(first.sequence)"
        }
    }
}

extension CoreRestore {
    /// Reads what the evidence journal witnessed of the backup that `verification` verified, before a restore holds
    /// anything (R2-DEC-32). A backup whose ledger kept no journal gives ``CoreRestoreWitnessMode/noJournal``, and the
    /// owner's choice to restore without the journal gives ``CoreRestoreWitnessMode/unwitnessed``. Otherwise the
    /// journal in the chosen directory is verified from the backup's signing-key history, whose continuity statements
    /// in the journal introduce later keys; it must be the backup's journal and hold the backup's prefix, the entry its
    /// ledger recorded publishing last, with that entry's digest, and every event of the entries after it is read.
    /// Nothing is written.
    ///
    /// - Throws: ``CoreJournalError`` when the journal cannot be read or does not verify, when the directory holds
    ///   another journal, or when it lacks the backup's prefix.
    public static func readWitness(
        of verification: CoreBackupVerification, journal choice: CoreRestoreJournalChoice, nowMilliseconds now: Int64
    ) throws -> CoreRestoreWitnessReading {
        let body = verification.body
        guard let prefix = body.journal else {
            return CoreRestoreWitnessReading(
                mode: .noJournal, prefix: nil, head: nil, readMilliseconds: nil, events: [])
        }
        switch choice {
        case .unwitnessed:
            return CoreRestoreWitnessReading(
                mode: .unwitnessed, prefix: prefix, head: nil, readMilliseconds: nil, events: [])
        case .read(let directory):
            let tail = try CoreLedger.readWitnessedTail(
                directory, dataset: body.dataset, keys: body.signingKeys.map(\.key), journal: prefix.journal,
                after: prefix.sequence, digest: prefix.digest, named: "the backup's prefix")
            return CoreRestoreWitnessReading(
                mode: .journal, prefix: prefix, head: tail.head, readMilliseconds: now, events: tail.events)
        }
    }

    /// The review of `restore` in the database at `database`, read through a connection that cannot write, or nil when
    /// its ledger names no such restore. The database must have the newest schema.
    public static func recoveryReview(in database: URL, restore: RestoreID) throws -> CoreRecoveryReview? {
        try CoreLedgerInspection(storage: try LisaStorage.openForReading(path: database.path))
            .recoveryReview(restore: restore)
    }
}

/// What a witness read of a journal: its last entry, the events of the entries after an anchor, and the digests of the
/// entries asked for.
struct CoreWitnessedTail {
    let head: CoreWitnessHead
    let events: [CoreWitnessedEvent]
    let digests: [Int64: Digest256]
}

extension CoreLedger {
    // MARK: Reading the journal

    /// Verifies every entry of the journal in `directory` (``CoreJournal/verify(_:dataset:keys:visiting:)``) and reads
    /// the events of the entries after `anchor`, the entry named `name`: the journal must be `journal` and hold the
    /// anchor with `digest`. The digests of the entries in `wanted` that it holds are returned with its last entry.
    static func readWitnessedTail(
        _ directory: CoreJournalDirectory, dataset: DatasetID, keys: [P256PublicKey], journal: JournalID,
        after anchor: Int64, digest: Digest256?, named name: String, holding wanted: Set<Int64> = []
    ) throws -> CoreWitnessedTail {
        let wanted = anchor > 0 ? wanted.union([anchor]) : wanted
        var events = [CoreWitnessedEvent]()
        var digests = [Int64: Digest256]()
        var last: CoreJournalEntryBody?
        _ = try CoreJournal.verify(directory, dataset: dataset, keys: keys) { body in
            guard body.journal == journal else {
                throw CoreJournalError.mismatch(
                    "\(directory.url.path) holds journal \(body.journal.text), not journal \(journal.text)")
            }
            if wanted.contains(body.sequence) { digests[body.sequence] = body.digest }
            if body.sequence > anchor {
                for (item, event) in body.events.enumerated() {
                    events.append(CoreWitnessedEvent(sequence: body.sequence, item: item, event: event))
                }
            }
            last = body
        }
        guard let last else {
            guard anchor == 0 else {
                throw CoreJournalError.mismatch(
                    "\(directory.url.path) holds no journal entry, and \(name) is entry \(anchor) of journal "
                        + "\(journal.text)")
            }
            return CoreWitnessedTail(head: .empty, events: [], digests: [:])
        }
        guard last.sequence >= anchor else {
            throw CoreJournalError.mismatch(
                "journal \(journal.text) in \(directory.url.path) ends at entry \(last.sequence), before entry "
                    + "\(anchor), \(name): entries were lost")
        }
        guard anchor == 0 || digests[anchor] == digest else {
            throw CoreJournalError.mismatch(
                "entry \(anchor) of journal \(journal.text) in \(directory.url.path) is not \(name): another copy of "
                    + "the journal's directory, or another writer, holds it")
        }
        return CoreWitnessedTail(head: CoreWitnessHead(last), events: events, digests: digests)
    }

    // MARK: Recording

    /// Records `reading` as the witness of `restore` in the hold's transaction, after checking that the ledger's
    /// journal record is the backup's prefix the reading names. The record stays as it is while a restore holds the
    /// ledger: the last release adopts the journal the restore read (``adoptWitnessedJournal(_:nowMilliseconds:)``)
    /// or, when the owner restored without reading it, begins a new one in its place
    /// (``replaceUnwitnessedJournal(_:nowMilliseconds:)``). A re-anchor run's reading names the ledger's own record
    /// as its prefix (``readReanchorWitness(storage:journal:nowMilliseconds:)``), which must not have moved since.
    func recordWitness(
        _ session: SQLiteSession, restore: RestoreID, reading: CoreRestoreWitnessReading, reanchor: Bool = false,
        nowMilliseconds now: Int64
    ) throws {
        let record = try journalRecord(session)
        let mismatch = CoreLedgerError.invalidRequest(
            reanchor
                ? "the ledger's record of its evidence journal changed after the witness was read: read it again"
                : "the database's record of its evidence journal is not the prefix the backup's manifest names")
        if let prefix = reading.prefix {
            guard reading.mode != .noJournal, let record, record.journal == prefix.journal,
                record.sequence == prefix.sequence, record.digest == prefix.digest
            else { throw mismatch }
        } else {
            guard reading.mode == .noJournal, record == nil else { throw mismatch }
        }
        let head = reading.mode == .journal ? reading.head : nil
        guard (reading.mode == .journal) == (head != nil), (head == nil) == (reading.readMilliseconds == nil),
            reading.mode == .journal || reading.events.isEmpty,
            reading.events.allSatisfy({ event in
                event.sequence > (reading.prefix?.sequence ?? 0) && event.sequence <= (head?.sequence ?? 0)
            })
        else { throw CoreLedgerError.invalidRequest("the witness of the restore is not whole") }
        var values: [SQLiteValue] = [.blob(restore.bytes), .text(reading.mode.rawValue)]
        if let prefix = reading.prefix {
            values += [.blob(prefix.journal.bytes), .integer(prefix.sequence)]
            values.append(prefix.digest.map { SQLiteValue.blob($0.bytes) } ?? .null)
        } else {
            values += [.null, .null, .null]
        }
        values += Self.headColumns(head)
        values += [reading.readMilliseconds.map { SQLiteValue.integer($0) } ?? .null, .integer(now)]
        try session.query(
            """
            INSERT INTO ledger_restore_witnesses (restore_id, mode, journal, prefix_sequence, prefix_digest,
                head_sequence, head_digest, head_cut, head_recorded_ms, head_incarnation, read_ms, recorded_ms)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, values)
        try insertWitnessedEvents(session, restore: restore, reading.events)
        if reading.mode == .journal {
            try securityEvent(session, kind: "journal_witnessed", recorded: head?.digest, nowMilliseconds: now)
        }
    }

    /// The witness columns of `head`: sequence, digest, cut, time and writer.
    static func headColumns(_ head: CoreWitnessHead?) -> [SQLiteValue] {
        guard let head else { return [.null, .null, .null, .null, .null] }
        let digest = head.digest.map { SQLiteValue.blob($0.bytes) } ?? .null
        let cut = head.cut.map { SQLiteValue.blob($0.canonicalBytes) } ?? .null
        let recorded = head.recordedMilliseconds.map { SQLiteValue.integer($0) } ?? .null
        let incarnation = head.incarnation.map { SQLiteValue.blob($0.bytes) } ?? .null
        return [.integer(head.sequence), digest, cut, recorded, incarnation]
    }

    private func insertWitnessedEvents(_ session: SQLiteSession, restore: RestoreID, _ events: [CoreWitnessedEvent])
        throws
    {
        for witnessed in events {
            try session.query(
                "INSERT INTO ledger_witnessed_events (restore_id, sequence, item, kind, event) VALUES (?, ?, ?, ?, ?)",
                [
                    .blob(restore.bytes), .integer(witnessed.sequence), .integer(Int64(witnessed.item)),
                    .text(witnessed.event.kind), .blob(CanonicalJSON.encode(witnessed.event.canonical)),
                ])
        }
    }

    // MARK: Reading the witness

    /// The witness of `restore`, or nil when its restore recorded none, as one before R2-DEC-32 did. The facts the
    /// history does not hold are checked only when `checkingHistory`.
    func witness(_ session: SQLiteSession, _ restore: RestoreID, checkingHistory: Bool) throws -> CoreRestoreWitness? {
        guard
            let row = try session.query(
                """
                SELECT mode, journal, prefix_sequence, prefix_digest, head_sequence, head_digest, head_cut,
                    head_recorded_ms, head_incarnation, read_ms, recorded_ms,
                    EXISTS (
                        SELECT 1 FROM ledger_reanchors AS run
                        WHERE run.restore_id = ledger_restore_witnesses.restore_id)
                FROM ledger_restore_witnesses WHERE restore_id = ?
                """, [.blob(restore.bytes)]
            ).first
        else { return nil }
        func corrupt(_ detail: String = "") -> CoreLedgerError {
            CoreLedgerError.corrupt("the witness of a restore\(detail.isEmpty ? "" : ": \(detail)")")
        }
        guard let modeText = row[0].text, let mode = CoreRestoreWitnessMode(rawValue: modeText),
            let recorded = row[10].integer
        else { throw corrupt() }
        var head: CoreWitnessHead?
        do {
            if let sequence = row[4].integer {
                head = CoreWitnessHead(
                    sequence: sequence, digest: try row[5].blob.map { try Digest256(bytes: $0) },
                    cut: try row[6].blob.map { try CoreJournalCut(recorded: $0) }, recordedMilliseconds: row[7].integer,
                    incarnation: try row[8].blob.map { try IncarnationID(bytes: $0) })
            }
            var counts = [String: Int]()
            var submissions = [CoreJournalSubmission]()
            var facts = [CoreUnheldFact]()
            for event in try session.query(
                "SELECT sequence, kind, event FROM ledger_witnessed_events WHERE restore_id = ? ORDER BY sequence, item",
                [.blob(restore.bytes)])
            {
                guard let sequence = event[0].integer, let kind = event[1].text, let bytes = event[2].blob else {
                    throw corrupt()
                }
                let decoded = try CoreJournalEvent(
                    canonical: CanonicalJSON.decode(bytes, limits: CoreJournal.entryLimits), at: "witnessed_event")
                guard decoded.kind == kind else { throw corrupt("an event's kind") }
                counts[kind, default: 0] += 1
                if case .submission(let submission) = decoded { submissions.append(submission) }
                facts.append(CoreUnheldFact(sequence: sequence, event: decoded))
            }
            var unheld = [CoreUnheldFact]()
            if checkingHistory {
                var rosters = [Int64: RosterBody?]()
                for fact in facts {
                    if try !holds(session, fact.event, rosters: &rosters) { unheld.append(fact) }
                }
            }
            return CoreRestoreWitness(
                mode: mode, journal: try row[1].blob.map { try JournalID(bytes: $0) }, prefixSequence: row[2].integer,
                prefixDigest: try row[3].blob.map { try Digest256(bytes: $0) }, head: head,
                readMilliseconds: row[9].integer, recordedMilliseconds: recorded, events: counts,
                submissions: submissions, unheld: unheld, isReanchorRun: row[11].integer == 1)
        } catch let error as CoreLedgerError {
            throw error
        } catch {
            throw corrupt("\(error)")
        }
    }

    /// Whether the history holds the ledger fact `event` records. Writer and start events and submissions are not
    /// ledger facts, and every history holds them. `rosters` keeps the rosters read so far, by version, nil for a
    /// version the history lacks.
    func holds(_ session: SQLiteSession, _ event: CoreJournalEvent, rosters: inout [Int64: RosterBody?]) throws
        -> Bool
    {
        func exists(_ sql: String, _ values: [SQLiteValue]) throws -> Bool { try !session.query(sql, values).isEmpty }
        switch event {
        case .start, .writer, .submission:
            return true
        case .roster(let version, let epoch, let position, let digest):
            return try exists(
                "SELECT 1 FROM ledger_rosters WHERE version = ? AND epoch = ? AND position = ? AND digest = ?",
                [.integer(version), .blob(epoch.bytes), .integer(position), .blob(digest.bytes)])
        case .revocation(let installation, let position, let version):
            let roster: RosterBody?
            if let read = rosters[version] {
                roster = read
            } else {
                roster = try session.query(
                    "SELECT roster FROM ledger_rosters WHERE version = ?", [.integer(version)]
                ).first?[0].blob.map { try SignedRoster(canonicalBytes: $0, limits: limits.controlJSON).body }
                rosters[version] = .some(roster)
            }
            guard let member = roster?.member(installation) else { return false }
            return member.status == .revoked && member.revokedAt?.value == position
        case .signer(let statement):
            return try exists(
                "SELECT 1 FROM ledger_signing_keys WHERE key_id = ? AND from_position = ?",
                [.text(KeyID(statement.body.newKey).hex), .integer(statement.body.effectivePosition.value)])
        case .head(let ordinal, let confirmation, let digest):
            guard
                let row = try session.query(
                    "SELECT confirmation, head FROM ledger_heads WHERE ordinal = ?", [.integer(ordinal)]
                ).first, let head = row[1].blob
            else { return false }
            return row[0].integer == confirmation && CoreJournal.headDigest(head) == digest
        case .epoch(let ordinal, let epoch, let confirmation, let start):
            return try exists(
                "SELECT 1 FROM ledger_epochs WHERE ordinal = ? AND epoch = ? AND confirmation = ? AND start_position = ?",
                [.integer(ordinal), .blob(epoch.bytes), .integer(confirmation), .integer(start)])
        case .deletion(let type, let entity, let operation, let digest, _):
            return try exists(
                """
                SELECT 1 FROM ledger_entities
                WHERE entity_type = ? AND entity_id = ? AND tombstone_operation = ? AND tombstone_digest = ?
                """, [.text(type.rawValue), .text(entity.rawValue), .blob(operation.bytes), .blob(digest.bytes)])
        case .fence(let restore, let copy, let position):
            return try exists(
                """
                SELECT 1 FROM ledger_fences WHERE restore_id = ? AND copy_id = ? AND position = ?
                UNION ALL
                SELECT 1 FROM ledger_restore_copies
                WHERE restore_id = ? AND copy_id = ? AND state = 'fenced' AND tail_position = ?
                """,
                [
                    .blob(restore.bytes), .blob(copy.bytes), .integer(position), .blob(restore.bytes),
                    .blob(copy.bytes), .integer(position),
                ])
        case .reanchor(let run, let lost, let key, let position):
            return try exists(
                """
                SELECT 1 FROM ledger_reanchors
                WHERE restore_id = ? AND lost_key_id = ? AND new_key = ? AND effective_position = ?
                """, [.blob(run.bytes), .text(lost.hex), .blob(key.spkiDER), .integer(position)])
        case .restore(let restore, let manifest, let sourceEpoch, let sourcePosition, let reserved):
            return try exists(
                """
                SELECT 1 FROM ledger_restores
                WHERE restore_id = ? AND manifest_digest = ? AND source_epoch = ? AND source_position = ?
                    AND reserved_epoch = ?
                """,
                [
                    .blob(restore.bytes), .blob(manifest.bytes), .blob(sourceEpoch.bytes), .integer(sourcePosition),
                    .blob(reserved.bytes),
                ])
        }
    }

    // MARK: Reading the journal again

    /// Reads the evidence journal in `directory` again for the review of `restore`, or of the newest restore that holds
    /// the ledger when `restore` is nil, as the settlement of its deliveries does first (R2-DEC-32): verified from this
    /// ledger's signing-key history, the journal must be the one the restore read and still hold the head the review
    /// read last, with its digest. The events of the entries after that head, which copies wrote until their fences,
    /// are recorded, and the head moves to the journal's last entry. While a settlement stands, every copy is fenced:
    /// an entry after the head was written by a copy that the inventory does not fence, and nothing is recorded. A
    /// restore that did not read the journal has nothing to read again, and its review is returned.
    ///
    /// - Throws: ``CoreJournalError`` when the journal cannot be read, does not verify or lacks that head;
    ///   ``CoreLedgerError/invalidRequest(_:)`` when no such restore holds the ledger, or when entries follow the head
    ///   while a settlement stands.
    @discardableResult
    public static func refreshWitness(
        storage: LisaStorage, restore: RestoreID? = nil, directory: CoreJournalDirectory, nowMilliseconds now: Int64
    ) throws -> CoreRecoveryReview {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        let (review, dataset, keys) = try storage.ledgerRead {
            session, _ -> (CoreRecoveryReview, DatasetID, [P256PublicKey]) in
            try requireNotFenced(session)
            return (
                try ledger.heldReview(session, restore), try ledger.identity(session).dataset,
                try ledger.keyHistory(session).map(\.key)
            )
        }
        guard let witness = review.witness, witness.mode == .journal, let journal = witness.journal,
            let head = witness.head
        else { return review }
        let tail = try readWitnessedTail(
            directory, dataset: dataset, keys: keys, journal: journal, after: head.sequence, digest: head.digest,
            named: "the entry the review read last")
        let restore = review.hold.restore
        if tail.head.sequence > head.sequence, review.deliverySettlement != nil {
            throw Self.entriesAfterWitness(tail.head.sequence - head.sequence, head: head.sequence, review: review)
        }
        return try storage.ledgerWrite { session, _ in
            try requireNotFenced(session)
            let current = try ledger.heldReview(session, restore)
            guard current.witness?.head == head else {
                throw CoreLedgerError.invalidRequest(
                    "the witness of \(current.runName) changed while the journal was read: read it again")
            }
            try ledger.insertWitnessedEvents(session, restore: restore, tail.events)
            try session.query(
                """
                UPDATE ledger_restore_witnesses SET head_sequence = ?, head_digest = ?, head_cut = ?,
                    head_recorded_ms = ?, head_incarnation = ?, read_ms = ?
                WHERE restore_id = ?
                """, Self.headColumns(tail.head) + [.integer(now), .blob(restore.bytes)])
            if tail.head.sequence > head.sequence {
                try ledger.securityEvent(
                    session, kind: "journal_witnessed", recorded: tail.head.digest, nowMilliseconds: now)
            }
            guard let after = try ledger.review(session, restore) else { throw CoreLedgerError.corrupt("restore row") }
            return after
        }
    }

    /// The journal holds `count` entries after entry `head`, the last that `review` read.
    static func entriesAfterWitness(_ count: Int64, head: Int64, review: CoreRecoveryReview) -> CoreLedgerError {
        .invalidRequest(
            "the evidence journal holds \(count) entr\(count == 1 ? "y" : "ies") after entry \(head), the last the "
                + "review of \(review.runName) read once every copy in its inventory was "
                + (review.reanchor == nil ? "fenced" : "settled") + ": a copy of the dataset that the inventory does "
                + "not name wrote \(count == 1 ? "it" : "them"). Add that copy to the inventory, which withdraws the "
                + "confirmation and the settlement, fence it and import its tail")
    }

    /// Reads the evidence journal in `directory` again before the release of `restore`, or of the newest restore that
    /// holds the ledger when `restore` is nil, when that restore read the journal: it must still be the journal the
    /// review read and end at the head the review read last, and hold the entry this ledger's journal record names,
    /// when the record keeps that journal, with its digest. Returns the restore and its witness's head.
    ///
    /// - Throws: ``CoreLedgerError/fenced(_:)`` for a fenced copy, before anything of a review is read, as every other
    ///   step of the review refuses it; ``CoreLedgerError/invalidRequest(_:)`` when `directory` is nil but needed, or
    ///   when the journal holds entries after the head; ``CoreJournalError`` when it cannot be read, does not verify,
    ///   lacks that head or holds another entry than the record names.
    func checkWitnessForRelease(_ restore: RestoreID?, directory: CoreJournalDirectory?) throws
        -> (restore: RestoreID, head: CoreWitnessHead?)
    {
        let (review, dataset, keys, record) = try storage.ledgerRead {
            session, _ -> (CoreRecoveryReview, DatasetID, [P256PublicKey], CoreJournalRecord?) in
            try Self.requireNotFenced(session)
            return (
                try heldReview(session, restore), try identity(session).dataset, try keyHistory(session).map(\.key),
                try journalRecord(session)
            )
        }
        let held = review.hold.restore
        guard let witness = review.witness, witness.mode == .journal, let journal = witness.journal,
            let head = witness.head
        else { return (held, review.witness?.head) }
        guard let directory else {
            throw CoreLedgerError.invalidRequest(
                "\(review.runName) read the evidence journal \(journal.text), and its release reads it again: "
                    + "configure the directory that holds it")
        }
        var wanted = Set<Int64>()
        if let record, record.journal == journal, record.sequence > 0, record.sequence <= head.sequence {
            wanted.insert(record.sequence)
        }
        let tail = try Self.readWitnessedTail(
            directory, dataset: dataset, keys: keys, journal: journal, after: head.sequence, digest: head.digest,
            named: "the entry the review read last", holding: wanted)
        guard tail.head.sequence == head.sequence else {
            throw Self.entriesAfterWitness(tail.head.sequence - head.sequence, head: head.sequence, review: review)
        }
        if let record, wanted.contains(record.sequence), tail.digests[record.sequence] != record.digest {
            throw CoreJournalError.mismatch(
                "entry \(record.sequence) of journal \(journal.text) is not the entry this ledger's record names: the "
                    + "history under review published another entry there")
        }
        return (held, head)
    }

    // MARK: Adopting the journal

    /// Makes this ledger the writer of the journal that the restore which installed the database read, at the head its
    /// review read last, in the transaction of the last release (R2-DEC-32): when that restore read the journal, and
    /// the ledger's record keeps that journal and ends before the head, as when the history the review installed
    /// published nothing after the backup's prefix. The record moves to the head, with its digest and writer; keeps the
    /// cut through which the journal holds this ledger's own facts, or, when the ledger had published nothing there, a
    /// cut that holds nothing, so that its next append journals every fact its tables hold; and notes the adoption, so
    /// that its next entry begins with a writer event. Returns the record, or nil when nothing was adopted.
    func adoptWitnessedJournal(_ session: SQLiteSession, nowMilliseconds now: Int64) throws -> CoreJournalRecord? {
        guard let installed = try installedRestore(session),
            let witness = try witness(session, installed, checkingHistory: false), witness.mode == .journal,
            let head = witness.head, head.sequence > 0, let digest = head.digest, let incarnation = head.incarnation,
            let record = try journalRecord(session), record.journal == witness.journal,
            record.sequence < head.sequence
        else { return nil }
        let cut = try record.cut ?? emptyJournalCut(session)
        try session.query(
            """
            UPDATE ledger_journal SET sequence = ?, digest = ?, cut = ?, incarnation = ?, pending_sequence = NULL,
                pending_digest = NULL, recorded_ms = ?, adopted_ms = ?
            WHERE singleton = 1
            """,
            [
                .integer(head.sequence), .blob(digest.bytes), .blob(cut.canonicalBytes), .blob(incarnation.bytes),
                .integer(now), .integer(now),
            ])
        try securityEvent(session, kind: "journal_adopted", recorded: digest, nowMilliseconds: now)
        return try journalRecord(session)
    }

    /// Begins a new journal in place of the one this ledger's record keeps, in the transaction of the last release
    /// (R2-DEC-32), when the owner restored the database without reading the journal its backup names: nothing
    /// verified what that journal holds after the backup's cut, so the restored ledger never continues it. The new
    /// journal names it with the last entry the installed history published there, which an installed tail may have
    /// moved past the backup's prefix (``beginReplacingJournal(_:_:nowMilliseconds:)``); Core begins it in a directory
    /// that holds no entry. Returns the new record, or nil when nothing was replaced.
    func replaceUnwitnessedJournal(_ session: SQLiteSession, nowMilliseconds now: Int64) throws -> CoreJournalRecord? {
        guard let installed = try installedRestore(session),
            let witness = try witness(session, installed, checkingHistory: false), witness.mode == .unwitnessed,
            let record = try journalRecord(session)
        else { return nil }
        try beginReplacingJournal(session, record, nowMilliseconds: now)
        return try journalRecord(session)
    }

    /// The cut of a ledger before its first fact: at position 0, with the genesis roster, signing key and epoch, and
    /// no recovery head, fence or restore.
    func emptyJournalCut(_ session: SQLiteSession) throws -> CoreJournalCut {
        guard
            let bytes = try session.query("SELECT epoch FROM ledger_epochs WHERE ordinal = 0").first?[0].blob
        else { throw CoreLedgerError.corrupt("the genesis epoch") }
        do {
            return try CoreJournalCut(
                epoch: RecoveryEpoch(bytes: bytes), position: 0, rosterVersion: 1, keys: 1, epochs: 1, heads: 0,
                fences: 0, restores: 0)
        } catch let error as ProtocolError {
            throw CoreLedgerError.corrupt("the genesis epoch: \(error)")
        }
    }

    // MARK: The held journal

    /// The restore that installed the database, when the owner made it without reading the journal its backup names
    /// and a restore still holds the ledger, or nil: the last release begins a new journal in place of the one the
    /// record keeps (``replaceUnwitnessedJournal(_:nowMilliseconds:)``), in a directory that holds no entry.
    func pendingUnwitnessedReplacement(_ session: SQLiteSession) throws -> RestoreID? {
        guard try isHeld(session), let installed = try installedRestore(session),
            try witness(session, installed, checkingHistory: false)?.mode == .unwitnessed
        else { return nil }
        return installed
    }

    /// The witness of a restore that holds the ledger and read the journal that `record` keeps, at or after the
    /// record's entry, or nil: the newest such restore's.
    func heldJournalWitness(_ session: SQLiteSession, _ record: CoreJournalRecord) throws
        -> (restore: RestoreID, head: CoreWitnessHead)?
    {
        for row in try session.query(
            """
            SELECT restore_id FROM ledger_restores
            WHERE EXISTS (
                SELECT 1 FROM ledger_coverage
                WHERE ledger_coverage.restore_id = ledger_restores.restore_id AND released_ms IS NULL)
            ORDER BY rowid DESC
            """)
        {
            guard let bytes = row[0].blob else { throw CoreLedgerError.corrupt("restore row") }
            let restore = try RestoreID(bytes: bytes)
            if let witness = try witness(session, restore, checkingHistory: false), witness.mode == .journal,
                witness.journal == record.journal, let head = witness.head, head.sequence >= record.sequence
            {
                return (restore, head)
            }
        }
        return nil
    }

    // MARK: Carrying the witness

    /// Carries the witnesses that the restored database, read through `live`, records into the staged tail's, written
    /// through `session`: the restored database's witness of a restore replaces the tail's.
    static func carryWitnesses(from live: SQLiteSession, into session: SQLiteSession) throws {
        let columns = """
            restore_id, mode, journal, prefix_sequence, prefix_digest, head_sequence, head_digest, head_cut,
            head_recorded_ms, head_incarnation, read_ms, recorded_ms
            """
        for row in try live.query("SELECT \(columns) FROM ledger_restore_witnesses ORDER BY rowid") {
            try session.query("DELETE FROM ledger_witnessed_events WHERE restore_id = ?", [row[0]])
            try session.query("DELETE FROM ledger_restore_witnesses WHERE restore_id = ?", [row[0]])
            try session.query(
                "INSERT INTO ledger_restore_witnesses (\(columns)) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)", row)
            for event in try live.query(
                "SELECT restore_id, sequence, item, kind, event FROM ledger_witnessed_events WHERE restore_id = ?",
                [row[0]])
            {
                try session.query(
                    "INSERT INTO ledger_witnessed_events (restore_id, sequence, item, kind, event) VALUES (?, ?, ?, ?, ?)",
                    event)
            }
        }
    }
}
