// Reads of the installed view and the replica's bookkeeping (R2 plan §3.3). Each read runs in one read transaction
// and sees the installed generation only: a staged snapshot stays invisible until it is published. Held, deleted and
// revoked content never leaves through submission or nearby exchange (§3.4 "Provisional deletion").

import Foundation
import LisaMerge
import LisaSQLite
import LisaSyncProtocol

extension ReplicaStore {
    // MARK: Installed view

    /// The installed generation, epoch, position and scope.
    public func position() throws -> InstalledPosition {
        try read { session in
            let installed = try Self.installed(session)
            return InstalledPosition(
                generation: installed.generation, epoch: installed.epoch, cursor: installed.cursor,
                scope: try Self.meta(session, "scope")?.text)
        }
    }

    /// The view of one entity, visible or not. Ordinary reads show only visible views.
    public func entity(_ key: EntityKey) throws -> EntityView? {
        try read { session in try Self.view(session, generation: Self.installed(session).generation, key: key) }
    }

    /// Visible entities of one type in identifier order, one page at a time.
    public func visibleEntities(of type: SyncEntityType, after: EntityReference? = nil, limit: Int = 256) throws
        -> [EntityView]
    {
        try read { session in
            let generation = try Self.installed(session).generation
            return try session.query(
                """
                SELECT entity_id FROM projections
                WHERE generation = ? AND entity_type = ? AND visible = 1 AND entity_id > ?
                ORDER BY entity_id LIMIT ?
                """,
                [
                    .integer(generation), .text(type.rawValue), .text(after?.rawValue ?? ""),
                    .integer(Int64(max(limit, 0))),
                ]
            ).compactMap { row in
                guard let text = row[0].text, let id = try? EntityReference(text) else { return nil }
                return try Self.view(session, generation: generation, key: EntityKey(type, id))
            }
        }
    }

    /// Full-text search over visible items. Every whitespace-separated term must occur; search syntax in the
    /// input is matched literally.
    public func search(_ text: String, limit: Int = 50) throws -> [EntityKey] {
        let query = Self.searchQuery(text)
        guard !query.isEmpty, limit > 0 else { return [] }
        return try read { session in
            try session.query(
                """
                SELECT entity_type, entity_id FROM search_index
                WHERE search_index MATCH ? AND generation = ? ORDER BY rank LIMIT ?
                """, [.text(query), .integer(Self.installed(session).generation), .integer(Int64(limit))]
            ).compactMap(Self.key(type: 0, id: 1))
        }
    }

    /// Quotes each term as an FTS5 string, doubling embedded quotes, so the input cannot use query syntax. Terms
    /// without letters or digits carry no tokens and are dropped.
    static func searchQuery(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).filter { $0.contains { $0.isLetter || $0.isNumber } }.prefix(32)
            .map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: " ")
    }

    /// Unresolved conflicts of visible items, with their complete candidate sets for review.
    public func conflicts(limit: Int = 256) throws -> [ConflictSummary] {
        try read { session in
            let generation = try Self.installed(session).generation
            var result = [ConflictSummary]()
            for row in try session.query(
                """
                SELECT DISTINCT entity_type, entity_id FROM conflicts WHERE generation = ?
                ORDER BY entity_type, entity_id LIMIT ?
                """, [.integer(generation), .integer(Int64(max(limit, 0)))])
            {
                guard let key = Self.key(type: 0, id: 1)(row),
                    let view = try Self.view(session, generation: generation, key: key), view.visible
                else { continue }
                result += view.state.conflicts
            }
            return result
        }
    }

    /// Every suppression hold, with any verified disposition still waiting for coverage.
    public func holds() throws -> [DeleteHold] {
        try read { session in
            try session.query(
                """
                SELECT h.entity_type, h.entity_id, h.deletion, h.deletion_digest, h.state, d.kind FROM holds h
                LEFT JOIN dispositions d ON d.deletion = h.deletion ORDER BY h.created_ms, h.deletion
                """
            ).compactMap { row in
                guard let key = Self.key(type: 0, id: 1)(row), let deletion = row[2].blob, let digest = row[3].blob,
                    let state = row[4].text
                else { return nil }
                return DeleteHold(
                    entity: key, deletion: try OperationID(bytes: deletion),
                    deletionDigest: try Digest256(bytes: digest),
                    state: state, disposition: row[5].text)
            }
        }
    }

    /// Whether a committed deletion's tombstone covers the item.
    public func isTombstoned(_ key: EntityKey) throws -> Bool {
        try read { session in try Self.isTombstoned(session, key) }
    }

    // MARK: Operations

    /// The status of an operation held here.
    public func status(of operation: OperationID) throws -> OperationStatus? {
        try read { session in try Self.status(session, operation) }
    }

    /// Statuses of local operations, oldest first; with `undecidedOnly`, only those without a Core decision.
    public func localStatuses(undecidedOnly: Bool = true, limit: Int = 256) throws -> [OperationStatus] {
        try read { session in
            try session.query(
                """
                SELECT o.operation_id FROM operations o
                WHERE o.source = 'local'
                  AND (? = 0 OR NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = o.operation_id))
                ORDER BY o.local_order LIMIT ?
                """, [.integer(undecidedOnly ? 1 : 0), .integer(Int64(max(limit, 0)))]
            ).compactMap { row in try row[0].blob.flatMap { try Self.status(session, OperationID(bytes: $0)) } }
        }
    }

    static func status(_ session: SQLiteSession, _ operation: OperationID) throws -> OperationStatus? {
        guard
            let row = try session.query(
                """
                SELECT o.source, o.progress, o.ready, o.revoked, o.review, d.outcome FROM operations o
                LEFT JOIN decisions d ON d.operation_id = o.operation_id WHERE o.operation_id = ?
                """, [.blob(operation.bytes)]
            ).first, let source = row[0].text.flatMap(OperationSource.init(rawValue:)),
            let progress = row[1].text.flatMap(CustodyProgress.init(rawValue:))
        else { return nil }
        return OperationStatus(
            operation: operation, source: source, progress: progress,
            decision: row[5].text.flatMap(DecisionOutcome.init(rawValue:)), ready: row[2].integer == 1,
            revoked: row[3].integer == 1, review: row[4].text)
    }

    /// The exact signed bytes of an operation held here; nil once a committed deletion of its item retired them.
    public func signedOperation(_ operation: OperationID) throws -> Data? {
        try read { session in
            try session.query(
                "SELECT signed FROM operations WHERE operation_id = ? AND retired_ms IS NULL", [.blob(operation.bytes)]
            ).first?.first?.blob
        }
    }

    /// The condition an operation `o` must meet to leave this device: its envelope is held, its origin is not
    /// revoked, it belongs to a known item, and it carries no content of a held or deleted item. A delete itself may
    /// travel.
    static let mayTravel = """
        o.retired_ms IS NULL AND o.revoked = 0 AND o.target_type IS NOT NULL
        AND (o.review IS NULL OR o.review != 'item_deleted')
        AND (o.verb = 'delete' OR NOT EXISTS (
            SELECT 1 FROM holds h WHERE h.entity_type = o.target_type AND h.entity_id = o.target_id))
        AND (o.verb = 'delete' OR NOT EXISTS (
            SELECT 1 FROM tombstones t WHERE t.entity_type = o.target_type AND t.entity_id = o.target_id))
        """

    /// The condition an operation `o` must meet to go to Core: it may travel, or it is an undecided prerequisite
    /// of an undecided held delete. Core can decide a delete only after its creation and observed versions, so
    /// those go to Core even though the item is held; Core is the dataset's authority, nothing is published, and
    /// relay to peers stays closed (§3.4: process authorized prerequisites without publishing held content).
    static let maySubmit = """
        (\(mayTravel) OR (o.retired_ms IS NULL AND o.revoked = 0 AND o.target_type IS NOT NULL AND o.operation_id IN (
            WITH RECURSIVE prerequisites(id) AS (
                SELECT e.dependency FROM holds h JOIN causal_edges e ON e.operation_id = h.deletion
                WHERE NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = h.deletion)
                UNION
                SELECT e.dependency FROM causal_edges e JOIN prerequisites p ON e.operation_id = p.id
                WHERE NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = p.id)
            )
            SELECT id FROM prerequisites)))
        """

    /// Undecided operations to submit to Core, dependency-first: ready and allowed to go to Core. Received
    /// operations are included for relay only when asked for. Check again with `maySubmit(_:)` right before
    /// sending.
    public func pendingSubmissions(includeReceived: Bool = false, limit: Int = 100) throws -> [StoredOperation] {
        try read { session in
            let rows = try session.query(
                """
                SELECT o.operation_id, o.digest, o.origin, o.incarnation, o.sequence, o.signed FROM operations o
                WHERE o.ready = 1 AND (? = 1 OR o.source = 'local')
                  AND NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = o.operation_id)
                  AND \(Self.maySubmit)
                ORDER BY o.local_order LIMIT ?
                """, [.integer(includeReceived ? 1 : 0), .integer(Int64(max(limit, 0)))])
            return try Self.dependencyFirst(session, rows.compactMap(Self.storedOperation))
        }
    }

    /// Operations held here that a peer lacks according to its received ranges, dependency-first, for nearby
    /// exchange. Bounded.
    public func operations(missingFrom peer: [WriterRange], limit: Int = 100) throws -> [StoredOperation] {
        try read { session in
            var covered = [Data: [WriterRange]]()
            for range in peer { covered[range.origin.bytes + range.incarnation.bytes, default: []].append(range) }
            var result = [StoredOperation]()
            for local in try session.query(
                "SELECT origin, incarnation, first, last FROM received_ranges ORDER BY origin, incarnation, first"
            ).compactMap(Self.writerRange) {
                guard result.count < limit else { break }
                let theirs = (covered[local.origin.bytes + local.incarnation.bytes] ?? []).sorted {
                    $0.first < $1.first
                }
                for (first, last) in Self.uncovered(local.first...local.last, by: theirs) {
                    guard result.count < limit else { break }
                    result += try session.query(
                        """
                        SELECT o.operation_id, o.digest, o.origin, o.incarnation, o.sequence, o.signed FROM operations o
                        WHERE o.origin = ? AND o.incarnation = ? AND o.sequence BETWEEN ? AND ? AND \(Self.mayTravel)
                        ORDER BY o.sequence LIMIT ?
                        """,
                        [
                            .blob(local.origin.bytes), .blob(local.incarnation.bytes), .integer(first), .integer(last),
                            .integer(Int64(limit - result.count)),
                        ]
                    ).compactMap(Self.storedOperation)
                }
            }
            return try Self.dependencyFirst(session, result)
        }
    }

    /// The given operations held here that may travel, dependency-first, for a peer that asked for them. Bounded.
    public func operations(_ identifiers: [OperationID], limit: Int = 100) throws -> [StoredOperation] {
        try read { session in
            var result = [StoredOperation]()
            for operation in identifiers.prefix(max(limit, 0)) {
                result += try session.query(
                    """
                    SELECT o.operation_id, o.digest, o.origin, o.incarnation, o.sequence, o.signed FROM operations o
                    WHERE o.operation_id = ? AND \(Self.mayTravel)
                    """, [.blob(operation.bytes)]
                ).compactMap(Self.storedOperation)
            }
            return try Self.dependencyFirst(session, result)
        }
    }

    /// The exact signed Core receipts held for the given operations, for relay. Decisions learned from change
    /// records carry no receipt and are not listed.
    public func receipts(for operations: [OperationID]) throws -> [Data] {
        try read { session in
            try operations.compactMap { operation in
                try session.query(
                    "SELECT receipt FROM decisions WHERE operation_id = ? AND receipt IS NOT NULL",
                    [.blob(operation.bytes)]
                ).first?.first?.blob
            }
        }
    }

    /// The exact Core receipts of the newest decisions held here, by position, newest first, at most `limit`: what a
    /// device reports of Core's decisions after a restore of Core. Decisions learned from change records carry no
    /// receipt and are not listed.
    public func newestReceipts(limit: Int) throws -> [Data] {
        try read { session in
            try session.query(
                """
                SELECT receipt FROM decisions WHERE receipt IS NOT NULL
                ORDER BY position DESC, operation_id LIMIT ?
                """, [.integer(Int64(max(limit, 0)))]
            ).compactMap { $0[0].blob }
        }
    }

    /// Operations held here that were sent to Core and have no decision here, newest first, at most `limit`: what a
    /// device may have submitted without holding a receipt, which it reports after a restore of Core.
    public func possiblySubmitted(limit: Int) throws -> [OperationID] {
        try read { session in
            try session.query(
                """
                SELECT o.operation_id FROM operations o
                WHERE o.progress IN ('submitted', 'waiting')
                  AND NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = o.operation_id)
                ORDER BY o.local_order DESC LIMIT ?
                """, [.integer(Int64(max(limit, 0)))]
            ).compactMap { row in try row[0].blob.map { try OperationID(bytes: $0) } }
        }
    }

    /// Rechecks, right before sending to a peer, that an operation may still leave this device.
    public func mayTravel(_ operation: OperationID) throws -> Bool {
        try read { session in
            try !session.query(
                "SELECT 1 FROM operations o WHERE o.operation_id = ? AND \(Self.mayTravel)", [.blob(operation.bytes)]
            ).isEmpty
        }
    }

    /// Rechecks, right before submitting, that an operation may still go to Core.
    public func maySubmit(_ operation: OperationID) throws -> Bool {
        try read { session in
            try !session.query(
                "SELECT 1 FROM operations o WHERE o.operation_id = ? AND \(Self.maySubmit)", [.blob(operation.bytes)]
            ).isEmpty
        }
    }

    /// The parts of `range` that none of `covering` (sorted by first) contains.
    static func uncovered(_ range: ClosedRange<Int64>, by covering: [WriterRange]) -> [(Int64, Int64)] {
        var result = [(Int64, Int64)]()
        var next = range.lowerBound
        for cover in covering where cover.last >= next && cover.first <= range.upperBound {
            if cover.first > next { result.append((next, cover.first - 1)) }
            next = max(next, cover.last + 1)
            if next > range.upperBound { return result }
        }
        if next <= range.upperBound { result.append((next, range.upperBound)) }
        return result
    }

    static func storedOperation(_ row: [SQLiteValue]) -> StoredOperation? {
        guard let id = row[0].blob.flatMap({ try? OperationID(bytes: $0) }),
            let digest = row[1].blob.flatMap({ try? Digest256(bytes: $0) }),
            let origin = row[2].blob.flatMap({ try? InstallationID(bytes: $0) }),
            let incarnation = row[3].blob.flatMap({ try? IncarnationID(bytes: $0) }), let sequence = row[4].integer,
            let dot = try? Dot(origin: origin, incarnation: incarnation, sequence: sequence), let bytes = row[5].blob
        else { return nil }
        return StoredOperation(id: id, digest: digest, dot: dot, bytes: bytes)
    }

    /// Orders operations so that each follows the ones it depends on within the set; otherwise keeps their order.
    static func dependencyFirst(_ session: SQLiteSession, _ operations: [StoredOperation]) throws -> [StoredOperation] {
        let members = Set(operations.map(\.id))
        var pending = [OperationID: Set<OperationID>]()
        var dependents = [OperationID: [OperationID]]()
        for operation in operations {
            let edges = try session.query(
                "SELECT dependency FROM causal_edges WHERE operation_id = ?", [.blob(operation.id.bytes)]
            ).compactMap { row in row[0].blob.flatMap { try? OperationID(bytes: $0) } }.filter(members.contains)
            pending[operation.id] = Set(edges)
            for edge in edges { dependents[edge, default: []].append(operation.id) }
        }
        var emitted = Set<OperationID>()
        var result = [StoredOperation]()
        let byID = Dictionary(operations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        while result.count < operations.count {
            // The first operation in the original order whose dependencies were all emitted; a cycle, which the
            // store never admits as ready, would fall back to the original order.
            let next =
                operations.first { !emitted.contains($0.id) && (pending[$0.id] ?? []).isEmpty }
                ?? operations.first { !emitted.contains($0.id) }
            guard let next, let operation = byID[next.id] else { break }
            emitted.insert(operation.id)
            result.append(operation)
            for dependent in dependents[operation.id] ?? [] { pending[dependent]?.remove(operation.id) }
        }
        return result
    }

    // MARK: Events and follow-up work

    /// Redacted security events after `sequence`, oldest first.
    public func identityEvents(after sequence: Int64 = 0, limit: Int = 256) throws -> [IdentityEvent] {
        try read { session in
            try session.query(
                """
                SELECT sequence, kind, operation_id, origin, incarnation, dot_sequence, recorded_digest,
                    observed_digest, observed_ms
                FROM identity_events WHERE sequence > ? ORDER BY sequence LIMIT ?
                """, [.integer(sequence), .integer(Int64(max(limit, 0)))]
            ).map { row in
                let origin = row[3].blob.flatMap { try? InstallationID(bytes: $0) }
                let incarnation = row[4].blob.flatMap { try? IncarnationID(bytes: $0) }
                var dot: Dot?
                if let origin, let incarnation, let number = row[5].integer {
                    dot = try? Dot(origin: origin, incarnation: incarnation, sequence: number)
                }
                return IdentityEvent(
                    sequence: row[0].integer ?? 0, kind: row[1].text ?? "",
                    operation: row[2].blob.flatMap { try? OperationID(bytes: $0) }, dot: dot,
                    recordedDigest: row[6].blob.flatMap { try? Digest256(bytes: $0) },
                    observedDigest: row[7].blob.flatMap { try? Digest256(bytes: $0) },
                    observedMilliseconds: row[8].integer)
            }
        }
    }

    /// Durable recomputation intents after `sequence`, oldest first.
    public func followUps(after sequence: Int64 = 0, limit: Int = 256) throws -> [FollowUp] {
        try read { session in
            try session.query(
                "SELECT sequence, entity_type, entity_id, kinds FROM follow_up WHERE sequence > ? ORDER BY sequence LIMIT ?",
                [.integer(sequence), .integer(Int64(max(limit, 0)))]
            ).map { row in
                FollowUp(
                    sequence: row[0].integer ?? 0, entity: Self.key(type: 1, id: 2)(row),
                    kinds: Invalidation(rawValue: Int(row[3].integer ?? 0)))
            }
        }
    }

    /// Removes recomputation intents through `sequence` once their work is durably done.
    public func completeFollowUps(through sequence: Int64) throws {
        try write { session in
            _ = try session.query("DELETE FROM follow_up WHERE sequence <= ?", [.integer(sequence)])
        }
    }

    // MARK: Storage

    /// Current storage use, for monitoring pressure and WAL growth.
    public func storageReport() throws -> StorageReport {
        let pages = try read { session in
            (
                try session.query("PRAGMA page_size").first?.first?.integer ?? 0,
                try session.query("PRAGMA page_count").first?.first?.integer ?? 0,
                try session.query("PRAGMA freelist_count").first?.first?.integer ?? 0
            )
        }
        let wal = (try? FileManager.default.attributesOfItem(atPath: path + "-wal")[.size] as? NSNumber)?.intValue ?? 0
        return StorageReport(
            pageSize: Int(pages.0), pageCount: Int(pages.1), freePages: Int(pages.2),
            maximumPages: capacity.maximumPages, walBytes: wal)
    }

    /// Checkpoints the WAL into the database; with `truncate`, also truncates the WAL file. Returns whether a
    /// reader blocked completion, and the frames in the log and checkpointed.
    @discardableResult
    public func checkpoint(truncate: Bool = true) throws -> (busy: Bool, logFrames: Int, checkpointedFrames: Int) {
        try database.perform { session in
            let row = try session.query("PRAGMA wal_checkpoint(\(truncate ? "TRUNCATE" : "PASSIVE"))").first
            return (row?[0].integer == 1, Int(row?[1].integer ?? 0), Int(row?[2].integer ?? 0))
        }
    }
}
