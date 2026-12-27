// Truncating checkpoints of the write-ahead log with a bounded wait (R2 plan §3.4, R2-DEC-45). After a deletion the log
// can still hold earlier images of the pages it freed, until a checkpoint copies the log into the database and
// truncates it. Readers and writers on other connections can keep such a checkpoint from completing; the caller waits
// for them only briefly instead of the connection's busy timeout, and tries again later.

import Foundation

/// What a write-ahead-log checkpoint did.
public struct SQLiteLogCheckpoint: Hashable, Sendable {
    /// Whether readers or writers on other connections kept it from completing; the log then still holds frames.
    public let blocked: Bool
    /// The frames in the log when it ran, as SQLite reports them; -1 when the database does not use a write-ahead log.
    public let logFrames: Int
    /// Of those, the frames copied into the database; -1 when the database does not use a write-ahead log.
    public let checkpointedFrames: Int
}

extension SQLiteSession {
    /// Runs a truncating checkpoint of the write-ahead log that waits at most `waitMilliseconds` for readers and
    /// writers on other connections, instead of the connection's busy timeout, which it then restores. Run it outside
    /// any transaction.
    public func truncateLog(waitMilliseconds: Int) throws -> SQLiteLogCheckpoint {
        let previous = try query("PRAGMA busy_timeout").first?.first?.integer ?? 5_000
        try execute("PRAGMA busy_timeout = \(max(waitMilliseconds, 0))")
        defer { try? execute("PRAGMA busy_timeout = \(previous)") }
        let row = try query("PRAGMA wal_checkpoint(TRUNCATE)").first
        return SQLiteLogCheckpoint(
            blocked: row?[0].integer != 0, logFrames: Int(row?[1].integer ?? -1),
            checkpointedFrames: Int(row?[2].integer ?? -1))
    }
}
