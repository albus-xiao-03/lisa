// Core's raw cleanup after committed deletions (R2 plan §3.4, R2-DEC-10, R2-DEC-45). The transactions that delete an
// item, remove a preference's values or decide late work on a deleted item already clear that content from the
// ledger's tables, and `secure_delete` zeroes what they free once the pages reach the database file; but until a
// checkpoint copies the write-ahead log into the database and truncates it, the file can keep earlier images of those
// pages and the log the content's own frames. The host truncates the log after every cycle in which the ledger
// changed. It waits only briefly for readers: a reader can delay the truncation, not cancel it, and the host tries
// again on its next cycle. Backups taken before a deletion and other copies outside this database are beyond it.

import Foundation
import LisaSQLite
import LisaSyncProtocol

/// Where Core's raw cleanup starts from, read in one transaction.
public struct CoreCleanupMarks: Hashable, Sendable {
    /// The ledger's head: the position of its newest change.
    public let head: Int64
    /// The position of the newest deletion Core holds, or nil when it holds none.
    public let deletion: Int64?
}

/// What a truncating checkpoint of Core's write-ahead log did.
public struct CoreLogTruncation: Hashable, Sendable {
    /// Whether readers or writers on other connections kept it from completing; the log then still holds frames.
    public let blocked: Bool
    /// The frames in the log when it ran.
    public let logFrames: Int
    /// Of those, the frames copied into the database.
    public let checkpointedFrames: Int
}

extension CoreLedger {
    /// The ledger's head and its newest deletion. A read: it works while a restore holds the ledger.
    public func cleanupMarks() throws -> CoreCleanupMarks {
        try storage.ledgerRead { session, _ in
            CoreCleanupMarks(
                head: try identity(session).position,
                deletion: try session.query(
                    "SELECT MAX(position) FROM ledger_entities WHERE tombstone_operation IS NOT NULL"
                ).first?.first?.integer)
        }
    }

    /// Which of `identifiers` name an item, of any type, whose committed deletion Core holds. A read.
    public func deletedItems(among identifiers: Set<String>) throws -> Set<String> {
        guard !identifiers.isEmpty else { return [] }
        let sorted = identifiers.sorted()
        return try storage.ledgerRead { session, _ in
            var deleted = Set<String>()
            for start in stride(from: 0, to: sorted.count, by: 256) {
                let chunk = sorted[start..<min(start + 256, sorted.count)]
                let marks = Array(repeating: "?", count: chunk.count).joined(separator: ", ")
                for type in SyncEntityType.allCases {
                    for row in try session.query(
                        """
                        SELECT entity_id FROM ledger_entities
                        WHERE entity_type = ? AND entity_id IN (\(marks)) AND tombstone_operation IS NOT NULL
                        """, [.text(type.rawValue)] + chunk.map { .text($0) })
                    {
                        if let id = row[0].text { deleted.insert(id) }
                    }
                }
            }
            return deleted
        }
    }

    /// Runs a truncating checkpoint of Core's write-ahead log that waits at most `waitMilliseconds` for readers and
    /// writers on other connections. A blocked checkpoint changes nothing that a later one cannot finish.
    public func truncateLog(waitMilliseconds: Int = 100) throws -> CoreLogTruncation {
        let checkpoint = try storage.ledgerMaintenance { try $0.truncateLog(waitMilliseconds: waitMilliseconds) }
        return CoreLogTruncation(
            blocked: checkpoint.blocked, logFrames: checkpoint.logFrames,
            checkpointedFrames: checkpoint.checkpointedFrames)
    }
}
