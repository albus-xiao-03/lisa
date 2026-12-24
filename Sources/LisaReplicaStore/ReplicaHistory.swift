// Writer history (R2 plan §3.2, §3.3): explicit received ranges and holes, persisted gap requests with bounded
// retries, and the verified links of other installations' writers. A high sequence alone proves nothing about the
// sequences before it; a writer link names its predecessor's last sequence, so a missing tail shows as a hole too.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaSyncProtocol

extension ReplicaStore {
    /// Stores the link of another installation's writer, whose signature and installation authority the caller
    /// verified. A different link for a known writer is divergent reuse: the first link is kept and a redacted
    /// event is recorded.
    @discardableResult
    public func recordPeerWriterLink(_ link: SignedMessage<WriterLink>, receivedMilliseconds: Int64) throws
        -> ReceiveOutcome
    {
        let body = link.body
        guard body.dataset == dataset else { throw ReplicaError.refused("another dataset") }
        guard body.installation != installation else { throw ReplicaError.refused("this installation's own writer") }
        return try write { session in
            let key: [SQLiteValue] = [.blob(body.installation.bytes), .blob(body.incarnation.bytes)]
            if let existing = try session.query(
                "SELECT link FROM writer_links WHERE origin = ? AND incarnation = ?", key
            ).first?.first?.blob {
                guard existing != link.canonicalBytes else { return .duplicate }
                try recordEvent(
                    session, kind: "writer_link_conflict", operation: nil, dot: nil,
                    recorded: Digests.sha256(existing), observed: Digests.sha256(link.canonicalBytes),
                    at: receivedMilliseconds, origin: body.installation, incarnation: body.incarnation)
                return .identityConflict
            }
            _ = try session.query(
                """
                INSERT INTO writer_links (origin, incarnation, predecessor, predecessor_last_sequence, link)
                VALUES (?, ?, ?, ?, ?)
                """,
                key + [
                    body.predecessor.map { .blob($0.bytes) } ?? .null,
                    body.predecessorLastSequence.map { .integer($0) } ?? .null, .blob(link.canonicalBytes),
                ])
            return .stored(ready: true)
        }
    }

    /// The signed links of the given writers that this replica holds, its own and other installations', so they
    /// travel ahead of the writers' operations.
    public func writerLinks(for incarnations: Set<IncarnationID>) throws -> [Data] {
        try read { session in
            var links = [Data]()
            for incarnation in incarnations.sorted() {
                if let own = try session.query(
                    "SELECT link FROM writers WHERE incarnation = ? AND link IS NOT NULL", [.blob(incarnation.bytes)]
                ).first?.first?.blob {
                    links.append(own)
                } else if let other = try session.query(
                    "SELECT link FROM writer_links WHERE incarnation = ?", [.blob(incarnation.bytes)]
                ).first?.first?.blob {
                    links.append(other)
                }
            }
            return links
        }
    }

    /// The received ranges of every writer, for nearby exchange inventories. Bounded.
    public func receivedRanges(limit: Int = 4096) throws -> [WriterRange] {
        try read { session in
            try session.query(
                "SELECT origin, incarnation, first, last FROM received_ranges ORDER BY origin, incarnation, first LIMIT ?",
                [.integer(Int64(max(limit, 0)))]
            ).compactMap(Self.writerRange)
        }
    }

    /// Holes in received writer histories: sequences before a received one, or up to a verified link's
    /// predecessor tail, that this replica never received. Bounded.
    public func writerHoles(limit: Int = 256) throws -> [WriterRange] {
        try read { session in try Self.holes(session, limit: limit) }
    }

    static func holes(_ session: SQLiteSession, limit: Int) throws -> [WriterRange] {
        var holes = [WriterRange]()
        var current: (origin: Data, incarnation: Data)?
        var expected: Int64 = 1
        for row in try session.query(
            "SELECT origin, incarnation, first, last FROM received_ranges ORDER BY origin, incarnation, first")
        {
            guard holes.count < limit, let range = writerRange(row) else { break }
            if current?.origin != range.origin.bytes || current?.incarnation != range.incarnation.bytes {
                current = (range.origin.bytes, range.incarnation.bytes)
                expected = 1
            }
            if range.first > expected {
                holes.append(
                    WriterRange(
                        origin: range.origin, incarnation: range.incarnation, first: expected, last: range.first - 1))
            }
            expected = max(expected, range.last + 1)
        }
        for row in try session.query(
            """
            SELECT l.origin, l.predecessor, l.predecessor_last_sequence,
                (SELECT MAX(r.last) FROM received_ranges r WHERE r.origin = l.origin AND r.incarnation = l.predecessor)
            FROM writer_links l WHERE l.predecessor IS NOT NULL ORDER BY l.origin, l.predecessor
            """)
        {
            guard holes.count < limit else { break }
            let known = row[3].integer ?? 0
            guard let origin = row[0].blob, let predecessor = row[1].blob, let tail = row[2].integer, tail > known
            else { continue }
            holes.append(
                WriterRange(
                    origin: try InstallationID(bytes: origin), incarnation: try IncarnationID(bytes: predecessor),
                    first: known + 1, last: tail))
        }
        return holes
    }

    static func writerRange(_ row: [SQLiteValue]) -> WriterRange? {
        guard let originBytes = row[0].blob, let incarnationBytes = row[1].blob, let first = row[2].integer,
            let last = row[3].integer, let origin = try? InstallationID(bytes: originBytes),
            let incarnation = try? IncarnationID(bytes: incarnationBytes)
        else { return nil }
        return WriterRange(origin: origin, incarnation: incarnation, first: first, last: last)
    }

    /// Every current hole with the state of its request. A hole whose retries are used up must be recovered from
    /// verified Core decisions or a snapshot, or reviewed; it never silently disappears.
    public func gapRequests(limit: Int = 64) throws -> [GapRequest] {
        try read { session in
            try Self.holes(session, limit: limit).map { hole in
                let row = try session.query(
                    "SELECT attempts, next_attempt_ms FROM gap_requests WHERE origin = ? AND incarnation = ? AND first = ?",
                    [.blob(hole.origin.bytes), .blob(hole.incarnation.bytes), .integer(hole.first)]
                ).first
                let attempts = Int(row?[0].integer ?? 0)
                return GapRequest(
                    gap: hole, attempts: attempts, nextAttemptMilliseconds: row?[1].integer,
                    exhausted: attempts >= limits.gapAttempts)
            }
        }
    }

    /// Records one request for a hole and when the next may be sent. The caller chooses the delay (exponential,
    /// with jitter and any server delay).
    @discardableResult
    public func recordGapAttempt(_ gap: WriterRange, nextAttemptMilliseconds: Int64) throws -> GapRequest {
        try write { session in
            let key: [SQLiteValue] = [.blob(gap.origin.bytes), .blob(gap.incarnation.bytes), .integer(gap.first)]
            _ = try session.query(
                """
                INSERT INTO gap_requests (origin, incarnation, first, last, attempts, next_attempt_ms)
                VALUES (?, ?, ?, ?, 1, ?)
                ON CONFLICT (origin, incarnation, first) DO UPDATE SET last = excluded.last,
                    attempts = gap_requests.attempts + 1, next_attempt_ms = excluded.next_attempt_ms
                """, key + [.integer(gap.last), .integer(nextAttemptMilliseconds)])
            let attempts = Int(
                try session.query(
                    "SELECT attempts FROM gap_requests WHERE origin = ? AND incarnation = ? AND first = ?", key
                ).first?.first?.integer ?? 1)
            return GapRequest(
                gap: gap, attempts: attempts, nextAttemptMilliseconds: nextAttemptMilliseconds,
                exhausted: attempts >= limits.gapAttempts)
        }
    }

    /// Operations that operations here wait for and that this replica neither holds nor knows a decision for:
    /// what to request from peers or look up at Core. Bounded.
    public func missingOperations(limit: Int = 256) throws -> [OperationID] {
        try read { session in
            try session.query(
                """
                SELECT DISTINCT w.missing FROM dependency_waits w
                WHERE NOT EXISTS (SELECT 1 FROM operations o WHERE o.operation_id = w.missing)
                  AND NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = w.missing)
                ORDER BY w.missing LIMIT ?
                """, [.integer(Int64(max(limit, 0)))]
            ).compactMap { row in row[0].blob.flatMap { try? OperationID(bytes: $0) } }
        }
    }
}
