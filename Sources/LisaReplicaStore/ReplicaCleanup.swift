// Raw cleanup after a committed deletion (R2 plan §3.4, R2-DEC-10, R2-DEC-45). Logical suppression comes first and
// stays: a verified tombstone hides the item at once and for good. Raw cleanup then retires, in bounded passes, the
// signed envelopes of work on the item, keeping apart the owner's edits that the deletion left without effect; drops
// any base of the item left in a generation; lets the search index drop the item's terms (FTS5 `secure-delete` at
// the deletion, or an `optimize` where the library lacks it); and takes the freed pages out of the write-ahead log
// with a truncating checkpoint, which a reader can delay but not cancel. Copies outside this replica, such as backups
// taken before the deletion, other devices, exports and what the file system keeps of freed storage, are beyond it.

import Foundation
import LisaMerge
import LisaSQLite
import LisaSyncProtocol

/// One bounded cleanup pass.
public struct CleanupPass: Hashable, Sendable {
    /// Envelopes of work on deleted items retired in the pass.
    public let retired: Int
    /// Of those, the owner's edits kept apart as recoverable.
    public let kept: Int
    /// Bases of deleted items removed from generations.
    public let bases: Int
    /// Whether work remains for another pass.
    public let remaining: Bool
}

/// How a deleted row's terms leave the search index.
public enum SearchPurge: String, Hashable, Sendable {
    /// FTS5 `secure-delete`: at the deletion itself.
    case secureDelete = "secure_delete"
    /// The library lacks `secure-delete`: an `optimize` after deletions.
    case optimize
}

/// One step of raw cleanup's storage maintenance.
public struct StorageMaintenance: Hashable, Sendable {
    /// Whether anything was due: a truncating checkpoint or an index `optimize`.
    public let due: Bool
    /// Whether an index `optimize` ran.
    public let optimized: Bool
    /// Whether the truncating checkpoint completed, so the write-ahead log no longer holds the freed pages.
    public let truncated: Bool
    /// While readers keep the due checkpoint from completing, when they first did; nil otherwise.
    public let blockedSinceMilliseconds: Int64?
    /// How many steps readers have blocked since then.
    public let blockedAttempts: Int
}

/// Where raw cleanup stands on this replica.
public struct RawCleanupStatus: Hashable, Sendable {
    /// Envelopes of work on deleted items still held.
    public let pendingOperations: Int
    /// Bases of deleted items still in a generation.
    public let pendingBases: Int
    /// Whether a truncating checkpoint is due.
    public let checkpointDue: Bool
    /// Whether an index `optimize` is due.
    public let optimizeDue: Bool
    /// While readers keep the due checkpoint from completing, when they first did; nil otherwise.
    public let blockedSinceMilliseconds: Int64?
    /// How many steps readers have blocked since then.
    public let blockedAttempts: Int
    /// How deleted terms leave the search index.
    public let searchPurge: SearchPurge
    /// The owner's recoverable edits kept.
    public let recoverableEdits: Int
}

/// Where an item's deletion stands on this replica.
public enum DeletionState: String, Hashable, Sendable {
    /// A verified delete holds the item: hidden, and the deletion may still be undone.
    case held
    /// The deletion is committed: the item is hidden for good, and some of its content may still be in this
    /// replica's files.
    case suppressed
    /// The deletion is committed and raw cleanup is done: no envelope, base, view, index row or log page of the item
    /// remains in this replica's files, apart from recoverable edits the owner keeps. Copies outside the replica are
    /// not covered.
    case cleaned
}

/// An edit of the owner's that a committed deletion left without effect, kept apart until the owner discards it.
public struct RecoverableEdit: Hashable, Sendable {
    public let operation: OperationID
    /// The entity the edit changed.
    public let entity: EntityKey
    /// What the edit did.
    public let type: OperationType
    /// The fields it set, as signed.
    public let payload: CanonicalValue
    /// The committed delete that left it without effect.
    public let deletion: OperationID
    /// When it was saved on this device.
    public let savedMilliseconds: Int64
    /// When it was set aside.
    public let keptMilliseconds: Int64
}

extension ReplicaStore {
    static let checkpointDueKey = "checkpoint_due"
    static let blockedSinceKey = "checkpoint_blocked_ms"
    static let blockedAttemptsKey = "checkpoint_attempts"

    /// Work on deleted items whose envelope is still held: anything but a delete, aimed at a tombstoned item.
    static let unretiredWork = """
        FROM operations o JOIN tombstones t ON t.entity_type = o.target_type AND t.entity_id = o.target_id
        WHERE o.retired_ms IS NULL AND o.verb != 'delete'
        """

    /// Bases of deleted items in any generation.
    static let deletedBases = """
        FROM canonical_entities c JOIN tombstones t ON t.entity_type = c.entity_type AND t.entity_id = c.entity_id
        """

    /// Marks raw cleanup's last steps as due once content left the database: a truncating checkpoint, and an index
    /// `optimize` when rows left the search index while FTS5 `secure-delete` is off.
    static func markContentRemoved(_ session: SQLiteSession, searchRows: Bool) throws {
        try setMeta(session, checkpointDueKey, .integer(1))
        if searchRows, try meta(session, ReplicaSchema.secureDeleteKey)?.integer != 1 {
            try setMeta(session, ReplicaSchema.optimizeDueKey, .integer(1))
        }
    }

    static func deleteMeta(_ session: SQLiteSession, _ key: String) throws {
        _ = try session.query("DELETE FROM meta WHERE key = ?", [.text(key)])
    }

    // MARK: Retirement

    /// Retires, in one transaction, up to `maximumOperations` held envelopes of work on items whose deletion
    /// committed here, and removes up to as many bases such items still have in a generation. Each envelope is
    /// retired in the transaction that keeps it as a recoverable edit when it is one: the owner's local work, other
    /// than a delete, that Core never decided, rejected, or decided only after the deletion took the item. Work
    /// received from elsewhere is not kept; work that took effect went with the item. A retired operation keeps its
    /// identity and decision, so its dependents, replay identity and receipts are unchanged.
    public func cleanUpDeletions(maximumOperations: Int = 256, nowMilliseconds now: Int64) throws -> CleanupPass {
        let limit = Int64(max(maximumOperations, 1))
        return try write { session in
            var retired = 0
            var kept = 0
            for row in try session.query(
                """
                SELECT o.operation_id, o.source, o.review,
                    (SELECT d.outcome FROM decisions d WHERE d.operation_id = o.operation_id), o.signed, t.deletion
                \(Self.unretiredWork)
                ORDER BY o.target_type, o.target_id, o.local_order LIMIT ?
                """, [.integer(limit)])
            {
                guard let operation = row[0].blob, let deletion = row[5].blob else { continue }
                let local = row[1].text == OperationSource.local.rawValue
                let outcome = row[3].text
                let withoutEffect =
                    outcome == nil || outcome == DecisionOutcome.rejected.rawValue || row[2].text == Self.itemDeleted
                if local, withoutEffect, let bytes = row[4].blob, !bytes.isEmpty {
                    let body = try SignedOperation(canonicalBytes: bytes, limits: protocolLimits.operationJSON).body
                    _ = try session.query(
                        """
                        INSERT OR IGNORE INTO recoverable_edits (operation_id, entity_type, entity_id, verb, payload,
                            deletion, saved_ms, kept_ms)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        [
                            .blob(operation), .text(body.type.entity.rawValue), .text(body.entityID.rawValue),
                            .text(body.type.verb.rawValue), .blob(CanonicalJSON.encode(body.payload)),
                            .blob(deletion), .integer(body.auditMilliseconds), .integer(now),
                        ])
                    kept += session.changes
                }
                _ = try session.query(
                    "UPDATE operations SET signed = X'', retired_ms = ? WHERE operation_id = ?",
                    [.integer(now), .blob(operation)])
                retired += 1
            }
            _ = try session.query(
                "DELETE FROM canonical_entities WHERE rowid IN (SELECT c.rowid \(Self.deletedBases) LIMIT ?)",
                [.integer(limit)])
            let bases = session.changes
            if retired > 0 || bases > 0 { try Self.markContentRemoved(session, searchRows: false) }
            let remaining =
                try !session.query("SELECT 1 \(Self.unretiredWork) LIMIT 1").isEmpty
                || !session.query("SELECT 1 \(Self.deletedBases) LIMIT 1").isEmpty
            return CleanupPass(retired: retired, kept: kept, bases: bases, remaining: remaining)
        }
    }

    // MARK: Storage

    /// Runs raw cleanup's last steps when they are due: the index `optimize` when FTS5 `secure-delete` is off, then a
    /// truncating checkpoint that waits at most `waitMilliseconds` for readers. Readers that keep the checkpoint from
    /// completing leave it due: the step records when they first did and how often, and a later step tries again.
    public func maintainStorage(nowMilliseconds now: Int64, waitMilliseconds: Int = 100) throws -> StorageMaintenance {
        let (due, optimized) = try write { session -> (Bool, Bool) in
            let optimize = try Self.meta(session, ReplicaSchema.optimizeDueKey) != nil
            if optimize {
                try session.execute("INSERT INTO search_index(search_index) VALUES('optimize')")
                try Self.deleteMeta(session, ReplicaSchema.optimizeDueKey)
                try Self.setMeta(session, Self.checkpointDueKey, .integer(1))
            }
            return (try Self.meta(session, Self.checkpointDueKey) != nil, optimize)
        }
        guard due else {
            return StorageMaintenance(
                due: false, optimized: false, truncated: false, blockedSinceMilliseconds: nil, blockedAttempts: 0)
        }
        guard try truncateLog(waitMilliseconds: waitMilliseconds) else {
            return try write { session in
                let since = try Self.meta(session, Self.blockedSinceKey)?.integer ?? now
                let attempts = (try Self.meta(session, Self.blockedAttemptsKey)?.integer ?? 0) + 1
                try Self.setMeta(session, Self.blockedSinceKey, .integer(since))
                try Self.setMeta(session, Self.blockedAttemptsKey, .integer(attempts))
                return StorageMaintenance(
                    due: true, optimized: optimized, truncated: false, blockedSinceMilliseconds: since,
                    blockedAttempts: Int(attempts))
            }
        }
        try write { session in
            for key in [Self.checkpointDueKey, Self.blockedSinceKey, Self.blockedAttemptsKey] {
                try Self.deleteMeta(session, key)
            }
        }
        // Clearing the marks wrote the only pages logged since; truncate them too unless a reader is in the way.
        _ = try truncateLog(waitMilliseconds: 0)
        return StorageMaintenance(
            due: true, optimized: optimized, truncated: true, blockedSinceMilliseconds: nil, blockedAttempts: 0)
    }

    /// A truncating checkpoint that waits at most `waitMilliseconds` for readers and writers on other connections,
    /// instead of the connection's usual busy timeout. Returns whether it completed.
    func truncateLog(waitMilliseconds: Int) throws -> Bool {
        try !database.perform { try $0.truncateLog(waitMilliseconds: waitMilliseconds) }.blocked
    }

    // MARK: Status

    /// Where raw cleanup stands.
    public func rawCleanupStatus() throws -> RawCleanupStatus {
        try read { session in
            func count(_ sql: String) throws -> Int { Int(try session.query(sql).first?.first?.integer ?? 0) }
            return RawCleanupStatus(
                pendingOperations: try count("SELECT COUNT(*) \(Self.unretiredWork)"),
                pendingBases: try count("SELECT COUNT(*) \(Self.deletedBases)"),
                checkpointDue: try Self.meta(session, Self.checkpointDueKey) != nil,
                optimizeDue: try Self.meta(session, ReplicaSchema.optimizeDueKey) != nil,
                blockedSinceMilliseconds: try Self.meta(session, Self.blockedSinceKey)?.integer,
                blockedAttempts: Int(try Self.meta(session, Self.blockedAttemptsKey)?.integer ?? 0),
                searchPurge: try Self.meta(session, ReplicaSchema.secureDeleteKey)?.integer == 1
                    ? .secureDelete : .optimize,
                recoverableEdits: try count("SELECT COUNT(*) FROM recoverable_edits"))
        }
    }

    /// Where the deletion of `key` stands on this replica, or nil when the item is neither held nor deleted.
    public func deletionState(of key: EntityKey) throws -> DeletionState? {
        try read { session in
            let values: [SQLiteValue] = [.text(key.type.rawValue), .text(key.id.rawValue)]
            guard try Self.isTombstoned(session, key) else {
                let held = try !session.query(
                    "SELECT 1 FROM holds WHERE entity_type = ? AND entity_id = ? LIMIT 1", values
                ).isEmpty
                return held ? .held : nil
            }
            let remains = try !session.query(
                """
                SELECT 1 FROM operations
                WHERE target_type = ? AND target_id = ? AND retired_ms IS NULL AND verb != 'delete'
                UNION ALL SELECT 1 FROM canonical_entities WHERE entity_type = ? AND entity_id = ?
                UNION ALL SELECT 1 FROM projections WHERE entity_type = ? AND entity_id = ? AND tombstoned = 0
                UNION ALL SELECT 1 FROM search_rows WHERE entity_type = ? AND entity_id = ?
                LIMIT 1
                """, values + values + values + values
            ).isEmpty
            let due =
                try Self.meta(session, Self.checkpointDueKey) != nil
                || Self.meta(session, ReplicaSchema.optimizeDueKey) != nil
            return remains || due ? .suppressed : .cleaned
        }
    }

    // MARK: Recoverable edits

    /// The owner's recoverable edits, oldest set aside first, at most `limit`.
    public func recoverableEdits(limit: Int = 256) throws -> [RecoverableEdit] {
        try read { session in
            try session.query(
                """
                SELECT operation_id, entity_type, entity_id, verb, payload, deletion, saved_ms, kept_ms
                FROM recoverable_edits ORDER BY kept_ms, operation_id LIMIT ?
                """, [.integer(Int64(max(limit, 0)))]
            ).map { row in
                guard let type = row[1].text.flatMap(SyncEntityType.init(rawValue:)),
                    let verb = row[3].text.flatMap(SyncVerb.init(rawValue:)), let id = row[2].text,
                    let payload = row[4].blob, let saved = row[6].integer, let kept = row[7].integer
                else { throw ReplicaError.invalidRecord("a recoverable edit cannot be read") }
                return RecoverableEdit(
                    operation: try OperationID(bytes: row[0].blob ?? Data()),
                    entity: EntityKey(type, try EntityReference(id)), type: OperationType(type, verb),
                    payload: try CanonicalJSON.decode(payload, limits: protocolLimits.operationJSON),
                    deletion: try OperationID(bytes: row[5].blob ?? Data()), savedMilliseconds: saved,
                    keptMilliseconds: kept)
            }
        }
    }

    /// Discards a recoverable edit at the owner's request; its content then leaves the files as cleanup's does.
    /// Returns whether it was kept.
    @discardableResult
    public func discardRecoverableEdit(_ operation: OperationID) throws -> Bool {
        try write { session in
            _ = try session.query("DELETE FROM recoverable_edits WHERE operation_id = ?", [.blob(operation.bytes)])
            guard session.changes > 0 else { return false }
            try Self.markContentRemoved(session, searchRows: false)
            return true
        }
    }
}
