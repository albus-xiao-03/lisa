// The replica store (R2 plan §3.1, §3.3): one serialized SQLite writer per installation, short synchronous
// transactions without network I/O or suspension. Callers verify signatures, authority and Core statements before
// they reach the store; the store enforces identity, ordering, durability, holds and generations.

import Foundation
import LisaMerge
import LisaSQLite
import LisaSyncProtocol
import LisaTrust
import Synchronization

/// The durable replica of one installation.
public final class ReplicaStore: Sendable {
    let database: SQLiteDatabase
    public let path: String
    public let dataset: DatasetID
    public let installation: InstallationID
    public let capacity: ReplicaCapacity
    public let limits: ReplicaLimits
    public let protocolLimits: ProtocolLimits
    /// Writers started by this instance. A writer belongs to one launch: after a reopen or restore its counter is
    /// never resumed, so only writers started here may commit (L18).
    private let activeWriters = Mutex<Set<IncarnationID>>([])

    /// Opens or creates the replica at `path`. An existing replica of another dataset or installation is refused:
    /// former work is isolated, never reused.
    public init(
        path: String, dataset: DatasetID, installation: InstallationID, capacity: ReplicaCapacity = ReplicaCapacity(),
        limits: ReplicaLimits = ReplicaLimits(), protocolLimits: ProtocolLimits = .standard
    ) throws {
        database = try SQLiteDatabase(path: path)
        self.path = path
        self.dataset = dataset
        self.installation = installation
        self.capacity = capacity
        self.limits = limits
        self.protocolLimits = protocolLimits
        let created = try database.perform { session in
            let created = try ReplicaSchema.prepare(session)
            if let maximumPages = capacity.maximumPages {
                _ = try session.query("PRAGMA max_page_count = \(maximumPages)")
            }
            return created
        }
        try write { session in
            if created {
                try Self.setMeta(session, "dataset", .blob(dataset.bytes))
                try Self.setMeta(session, "installation", .blob(installation.bytes))
                try Self.setMeta(session, "generation", .integer(1))
                try Self.setMeta(session, "cursor", .integer(0))
            } else {
                guard try Self.meta(session, "dataset")?.blob == dataset.bytes,
                    try Self.meta(session, "installation")?.blob == installation.bytes
                else { throw ReplicaError.identityMismatch }
            }
        }
    }

    // MARK: Transactions

    /// A write transaction. SQLite's "database or disk is full" becomes `insufficientStorage`; the transaction rolls
    /// back, so a refused write never reports success.
    func write<T>(_ body: (SQLiteSession) throws -> T) throws -> T {
        do {
            return try database.writeTransaction(body)
        } catch let error as SQLiteError where error.code == 13 || error.extendedCode & 0xFF == 13 {
            throw ReplicaError.insufficientStorage
        }
    }

    func read<T>(_ body: (SQLiteSession) throws -> T) throws -> T {
        try database.readTransaction(body)
    }

    static func meta(_ session: SQLiteSession, _ key: String) throws -> SQLiteValue? {
        try session.query("SELECT value FROM meta WHERE key = ?", [.text(key)]).first?.first
    }

    static func setMeta(_ session: SQLiteSession, _ key: String, _ value: SQLiteValue) throws {
        _ = try session.query(
            "INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
            [.text(key), value])
    }

    /// The installed generation, epoch and position.
    struct Installed {
        let generation: Int64
        let epoch: RecoveryEpoch?
        let cursor: Int64
    }

    static func installed(_ session: SQLiteSession) throws -> Installed {
        let generation = try meta(session, "generation")?.integer ?? 1
        let epoch = try meta(session, "epoch")?.blob.flatMap { try? RecoveryEpoch(bytes: $0) }
        let cursor = try meta(session, "cursor")?.integer ?? 0
        return Installed(generation: generation, epoch: epoch, cursor: cursor)
    }

    /// Whether a snapshot is staging; provisional changes are then logged for the publication to catch up.
    static func isStaging(_ session: SQLiteSession) throws -> Bool {
        try !session.query("SELECT 1 FROM staging LIMIT 1").isEmpty
    }

    /// Refuses bulk writes that would eat into the reserve kept for local saves and pending work.
    func requireReserve(_ session: SQLiteSession) throws {
        guard let maximum = capacity.maximumPages else { return }
        let pages = try session.query("PRAGMA page_count").first?.first?.integer ?? 0
        let free = try session.query("PRAGMA freelist_count").first?.first?.integer ?? 0
        guard Int(pages - free) + capacity.reservePages < maximum else { throw ReplicaError.insufficientStorage }
    }

    // MARK: Writers

    /// Allocates a fresh writer incarnation for this launch under the database write lock, linked to the
    /// installation's latest writer that committed an operation and its last durable sequence. Launches that wrote
    /// nothing leave no trace in the history, so every predecessor's link was signed ahead of its first operation. A
    /// restored or reopened database never resumes an earlier writer's counter (L18).
    public func startWriter(startedMilliseconds: Int64) throws -> WriterState {
        let state = try write { session in
            let previous = try session.query(
                """
                SELECT incarnation, last_sequence FROM writers WHERE last_sequence > 0
                ORDER BY started_ms DESC, rowid DESC LIMIT 1
                """
            ).first
            let predecessor = try previous?[0].blob.map { try IncarnationID(bytes: $0) }
            let predecessorLast = previous?[1].integer
            var incarnation = IncarnationID.random()
            while try !session.query("SELECT 1 FROM writers WHERE incarnation = ?", [.blob(incarnation.bytes)]).isEmpty
            {
                incarnation = IncarnationID.random()
            }
            _ = try session.query(
                """
                INSERT INTO writers (incarnation, predecessor, predecessor_last_sequence, started_ms)
                VALUES (?, ?, ?, ?)
                """,
                [
                    .blob(incarnation.bytes), predecessor.map { .blob($0.bytes) } ?? .null,
                    predecessorLast.map { .integer($0) } ?? .null, .integer(startedMilliseconds),
                ])
            return WriterState(
                incarnation: incarnation, predecessor: predecessor, predecessorLastSequence: predecessorLast,
                startedMilliseconds: startedMilliseconds, nextSequence: 1)
        }
        activeWriters.withLock { _ = $0.insert(state.incarnation) }
        return state
    }

    func requireActive(_ writer: IncarnationID) throws {
        guard activeWriters.withLock({ $0.contains(writer) }) else { throw ReplicaError.noActiveWriter }
    }

    /// Stores the signed link of a writer, sent ahead of its first operation.
    public func recordWriterLink(_ link: SignedMessage<WriterLink>) throws {
        try write { session in
            _ = try session.query(
                "UPDATE writers SET link = ? WHERE incarnation = ? AND link IS NULL",
                [.blob(link.canonicalBytes), .blob(link.body.incarnation.bytes)])
            guard session.changes == 1 else { throw ReplicaError.refused("unknown writer or link already stored") }
        }
    }

    /// The signed link of a local writer.
    public func writerLink(_ incarnation: IncarnationID) throws -> Data? {
        try read { session in
            try session.query("SELECT link FROM writers WHERE incarnation = ?", [.blob(incarnation.bytes)]).first?
                .first?.blob
        }
    }

    // MARK: Local save

    /// A versioned read for a local operation: the writer's next sequence and the entity's current view. Prepare,
    /// sign outside the lock, then commit; the commit revalidates and refuses stale bytes.
    public func prepare(writer: IncarnationID, entity: EntityKey?) throws -> Preparation {
        try requireActive(writer)
        return try read { session in
            guard
                let last = try session.query(
                    "SELECT last_sequence FROM writers WHERE incarnation = ?", [.blob(writer.bytes)]
                ).first?.first?.integer
            else { throw ReplicaError.noActiveWriter }
            let installed = try Self.installed(session)
            let view = try entity.flatMap { try Self.view(session, generation: installed.generation, key: $0) }
            return Preparation(
                writer: writer, sequence: last + 1, view: view, generation: installed.generation,
                epoch: installed.epoch)
        }
    }

    /// Commits a signed local operation atomically with the writer's sequence, its command identity, the view, the
    /// index, any suppression hold and the follow-up queue. Only a successful return means "Saved on this device".
    public func commitLocal(
        _ operation: SignedOperation, writer: IncarnationID, command: String? = nil,
        consumingDraft draft: String? = nil,
        savedMilliseconds: Int64
    ) throws -> LocalSaveResult {
        let body = operation.body
        let merge = MergeOperation(body)
        try requireActive(writer)
        return try write { session in
            if let command,
                let existing = try session.query(
                    "SELECT operation_id FROM commands WHERE command_id = ?", [.text(command)]
                )
                .first?.first?.blob
            {
                return .duplicateCommand(try OperationID(bytes: existing))
            }
            guard body.dataset == dataset, body.dot.origin == installation, body.dot.incarnation == writer else {
                throw ReplicaError.refused("the operation is not this writer's")
            }
            guard
                let last = try session.query(
                    "SELECT last_sequence FROM writers WHERE incarnation = ?", [.blob(writer.bytes)]
                ).first?.first?.integer
            else { throw ReplicaError.noActiveWriter }
            guard body.dot.sequence == last + 1 else { throw ReplicaError.stale("sequence \(last + 1) is next") }
            let installed = try Self.installed(session)
            if let epoch = installed.epoch, body.recoveryHead.epoch != epoch {
                throw ReplicaError.stale("the recovery epoch changed")
            }
            if let target = try route(session, merge) {
                let view = try Self.view(session, generation: installed.generation, key: target)
                if body.type.verb == .create {
                    guard view?.state.exists != true, try !Self.isTombstoned(session, target) else {
                        throw ReplicaError.refused("the item already exists")
                    }
                } else if MergeSchema.createdTypes.contains(target.type) {
                    // Deleted, held or tombstoned items are hidden: they cannot be changed.
                    guard let view, view.visible else { throw ReplicaError.refused("the item is not available") }
                }
            }
            let outcome = try insertOperation(
                session, operation, source: .local, receivedMilliseconds: savedMilliseconds, installed: installed)
            switch outcome {
            case .stored: break
            case .duplicate, .identityConflict: throw ReplicaError.identityConflict(body.operationID)
            }
            if let epoch = installed.epoch {
                _ = try session.query(
                    "INSERT INTO statement_floors (operation_id, epoch, position) VALUES (?, ?, ?)",
                    [.blob(body.operationID.bytes), .blob(epoch.bytes), .integer(installed.cursor)])
            }
            _ = try session.query(
                "UPDATE writers SET last_sequence = ? WHERE incarnation = ?",
                [.integer(body.dot.sequence), .blob(writer.bytes)])
            if let command {
                _ = try session.query(
                    "INSERT INTO commands (command_id, operation_id) VALUES (?, ?)",
                    [.text(command), .blob(body.operationID.bytes)])
            }
            if let draft { _ = try session.query("DELETE FROM drafts WHERE draft_id = ?", [.text(draft)]) }
            let target = try session.query(
                "SELECT target_type, target_id FROM operations WHERE operation_id = ?", [.blob(body.operationID.bytes)]
            ).first.flatMap(Self.key(type: 0, id: 1))
            let view = try target.flatMap { try Self.view(session, generation: installed.generation, key: $0) }
            return .saved(body.operationID, view)
        }
    }

    /// Saves an unsigned device draft: never applied as authorized state and never sent.
    public func saveDraft(id: String, kind: String, content: Data, createdMilliseconds: Int64) throws {
        guard !content.isEmpty else { throw ReplicaError.refused("an empty draft") }
        try write { session in
            _ = try session.query(
                """
                INSERT INTO drafts (draft_id, kind, content, created_ms) VALUES (?, ?, ?, ?)
                ON CONFLICT (draft_id) DO UPDATE SET kind = excluded.kind, content = excluded.content
                """, [.text(id), .text(kind), .blob(content), .integer(createdMilliseconds)])
        }
    }

    /// Unsigned drafts, oldest first.
    public func drafts() throws -> [(id: String, kind: String, content: Data)] {
        try read { session in
            try session.query("SELECT draft_id, kind, content FROM drafts ORDER BY created_ms, draft_id").map { row in
                (row[0].text ?? "", row[1].text ?? "", row[2].blob ?? Data())
            }
        }
    }

    // MARK: Received custody

    /// Takes durable custody of an operation whose signature and origin authority the caller verified. Identity reuse
    /// with different content is refused and recorded; the first record is never overwritten.
    public func receive(_ operation: SignedOperation, source: OperationSource, receivedMilliseconds: Int64) throws
        -> ReceiveOutcome
    {
        guard source != .local else { throw ReplicaError.refused("local operations are committed, not received") }
        guard operation.body.dataset == dataset else { throw ReplicaError.refused("another dataset") }
        return try write { session in
            try requireReserve(session)
            return try insertOperation(
                session, operation, source: source, receivedMilliseconds: receivedMilliseconds,
                installed: Self.installed(session))
        }
    }

    /// Records that a nearby member acknowledged durable custody of local operations. Custody never implies a Core
    /// decision.
    public func markShared(_ operations: [OperationID]) throws {
        try setProgress(operations, to: .shared)
    }

    /// Records that operations were sent to Core.
    public func markSubmitted(_ operations: [OperationID]) throws {
        try setProgress(operations, to: .submitted)
    }

    /// The installed position when this replica saved `operation`, if it is a local operation saved after an
    /// installation. A statement about the operation must come after it (R2-DEC-09).
    public func statementFloor(of operation: OperationID) throws -> StatementFloor? {
        try read { session in
            guard
                let row = try session.query(
                    "SELECT epoch, position FROM statement_floors WHERE operation_id = ?", [.blob(operation.bytes)]
                ).first, let epoch = row[0].blob, let position = row[1].integer
            else { return nil }
            return StatementFloor(epoch: try RecoveryEpoch(bytes: epoch), position: position)
        }
    }

    private func setProgress(_ operations: [OperationID], to progress: CustodyProgress) throws {
        try write { session in
            for operation in operations {
                guard
                    let current = try session.query(
                        "SELECT progress FROM operations WHERE operation_id = ?", [.blob(operation.bytes)]
                    ).first?.first?.text.flatMap(CustodyProgress.init(rawValue:)), current < progress
                else { continue }
                _ = try session.query(
                    "UPDATE operations SET progress = ? WHERE operation_id = ?",
                    [.text(progress.rawValue), .blob(operation.bytes)])
            }
        }
    }

    // MARK: Decisions

    /// Records a verified Core decision. A decision is bound to the held operation's digest and dot; a mismatch is a
    /// security event and changes nothing. Rejected effects leave the view at once; a rejected delete's hold is
    /// released only once installed coverage reaches the decision.
    @discardableResult
    public func recordDecision(_ decision: VerifiedDecision) throws -> Bool {
        try write { session in
            let installed = try Self.installed(session)
            let recorded = try recordDecision(session, decision, observedMilliseconds: nil)
            if recorded { try reproject(session, targetsOf: [decision.operation], installed: installed) }
            return recorded
        }
    }

    /// Records Core's nonfinal report that an operation waits for dependencies. It is never a commit.
    public func recordCoreWaiting(_ operation: OperationID, missing: [OperationID], observedMilliseconds: Int64) throws
    {
        try write { session in
            _ = try session.query(
                """
                INSERT INTO core_waits (operation_id, missing, observed_ms) VALUES (?, ?, ?)
                ON CONFLICT (operation_id) DO UPDATE SET missing = excluded.missing, observed_ms = excluded.observed_ms
                """,
                [.blob(operation.bytes), .blob(Data(missing.flatMap(\.bytes))), .integer(observedMilliseconds)])
            _ = try session.query(
                "UPDATE operations SET progress = 'waiting' WHERE operation_id = ? AND progress != 'waiting'",
                [.blob(operation.bytes)])
        }
    }

    /// Inserts a decision unless one is already recorded. Returns whether it was new.
    func recordDecision(_ session: SQLiteSession, _ decision: VerifiedDecision, observedMilliseconds: Int64?) throws
        -> Bool
    {
        let held = try session.query(
            "SELECT digest, origin, incarnation, sequence, verb, target_type, target_id FROM operations WHERE operation_id = ?",
            [.blob(decision.operation.bytes)]
        ).first
        if let held {
            let sameDot =
                held[1].blob == decision.dot.origin.bytes && held[2].blob == decision.dot.incarnation.bytes
                && held[3].integer == decision.dot.sequence
            guard held[0].blob == decision.digest.bytes, sameDot else {
                try recordEvent(
                    session, kind: "decision_mismatch", operation: decision.operation, dot: decision.dot,
                    recorded: held[0].blob, observed: decision.digest.bytes)
                return false
            }
        }
        if let existing = try session.query(
            "SELECT digest FROM decisions WHERE operation_id = ?", [.blob(decision.operation.bytes)]
        ).first {
            if existing[0].blob != decision.digest.bytes {
                try recordEvent(
                    session, kind: "decision_conflict", operation: decision.operation, dot: decision.dot,
                    recorded: existing[0].blob, observed: decision.digest.bytes)
            }
            return false
        }
        if let other = try session.query(
            "SELECT operation_id FROM decisions WHERE origin = ? AND incarnation = ? AND sequence = ?",
            [.blob(decision.dot.origin.bytes), .blob(decision.dot.incarnation.bytes), .integer(decision.dot.sequence)]
        ).first, other[0].blob != decision.operation.bytes {
            try recordEvent(
                session, kind: "decision_dot_conflict", operation: decision.operation, dot: decision.dot,
                recorded: nil, observed: decision.digest.bytes)
            return false
        }
        _ = try session.query(
            """
            INSERT INTO decisions (operation_id, digest, origin, incarnation, sequence, epoch, position, outcome,
                conflicts, receipt)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            [
                .blob(decision.operation.bytes), .blob(decision.digest.bytes), .blob(decision.dot.origin.bytes),
                .blob(decision.dot.incarnation.bytes), .integer(decision.dot.sequence), .blob(decision.epoch.bytes),
                .integer(decision.position.value), .text(decision.outcome.rawValue),
                decision.conflicts.isEmpty
                    ? .null : .blob(CanonicalJSON.encode(.array(decision.conflicts.map { .string($0.rawValue) }))),
                decision.receipt.map { .blob($0) } ?? .null,
            ])
        if decision.outcome == .rejected, held?[4].text == SyncVerb.delete.rawValue {
            _ = try session.query(
                """
                INSERT INTO dispositions (deletion, kind, epoch, required_position, evidence)
                VALUES (?, 'rejected', ?, ?, ?) ON CONFLICT (deletion) DO NOTHING
                """,
                [
                    .blob(decision.operation.bytes), .blob(decision.epoch.bytes), .integer(decision.position.value),
                    .blob(decision.receipt ?? decision.digest.bytes),
                ])
        }
        // A newly decided operation releases dependents that waited for it, or blocks them when it was rejected.
        try settle(session, decision.operation, installed: Self.installed(session))
        return true
    }

    // MARK: Revocation

    /// Applies a verified revocation of an origin installation: its undecided operations stop taking effect at once,
    /// their descendants are blocked for review, and everything stays inspectable. Prior commits and every delete's
    /// privacy hold survive (L17).
    @discardableResult
    public func applyRevocation(origin: InstallationID) throws -> Int {
        try write { session in
            let installed = try Self.installed(session)
            let affected = try session.query(
                """
                SELECT o.operation_id FROM operations o
                WHERE o.origin = ? AND o.revoked = 0
                  AND NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = o.operation_id)
                """, [.blob(origin.bytes)]
            ).compactMap { try $0[0].blob.map { try OperationID(bytes: $0) } }
            _ = try session.query(
                """
                UPDATE operations SET revoked = 1
                WHERE origin = ? AND revoked = 0
                  AND NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = operations.operation_id)
                """, [.blob(origin.bytes)])
            try reproject(session, targetsOf: affected, installed: installed)
            try blockDescendants(session, of: affected, reason: Self.revokedDependency, installed: installed)
            return affected.count
        }
    }

    /// Marks the holds of deletes whose outcome stays uncertain as needing review. They keep suppressing the item.
    public func markHoldsNeedReview(deletions: [OperationID]) throws {
        try write { session in
            for deletion in deletions {
                _ = try session.query(
                    "UPDATE holds SET state = 'needs_review' WHERE deletion = ?", [.blob(deletion.bytes)])
            }
        }
    }

    /// Records a verified final non-application proof for a held delete. The hold is released once installed
    /// coverage reaches the proof's covered position in its epoch; the proof itself never advances the cursor.
    public func recordFinalNonApplication(
        deletion: OperationID, epoch: RecoveryEpoch, coveredPosition: LogPosition, proof: Data
    ) throws {
        try write { session in
            guard try !session.query("SELECT 1 FROM holds WHERE deletion = ?", [.blob(deletion.bytes)]).isEmpty else {
                throw ReplicaError.refused("no hold for this deletion")
            }
            _ = try session.query(
                """
                INSERT INTO dispositions (deletion, kind, epoch, required_position, evidence)
                VALUES (?, 'final_non_application', ?, ?, ?) ON CONFLICT (deletion) DO NOTHING
                """,
                [.blob(deletion.bytes), .blob(epoch.bytes), .integer(coveredPosition.value), .blob(proof)])
            let installed = try Self.installed(session)
            _ = try session.query("UPDATE operations SET revoked = 1 WHERE operation_id = ?", [.blob(deletion.bytes)])
            try blockDescendants(session, of: [deletion], reason: Self.revokedDependency, installed: installed)
            try releaseDispositions(session, installed: installed)
        }
    }

    // MARK: Insertion

    /// Inserts an operation after the replay identity check, records its causal edges and what it waits for, its
    /// writer range and, for a delete, a hold; then projects its entity and settles its dependents.
    func insertOperation(
        _ session: SQLiteSession, _ operation: SignedOperation, source: OperationSource, receivedMilliseconds: Int64,
        installed: Installed
    ) throws -> ReceiveOutcome {
        let body = operation.body
        let incoming = RecordedIdentity(body)
        let byID = try recordedIdentity(session, "WHERE operation_id = ?", [.blob(body.operationID.bytes)])
        let byDot = try recordedIdentity(
            session, "WHERE origin = ? AND incarnation = ? AND sequence = ?",
            [.blob(body.dot.origin.bytes), .blob(body.dot.incarnation.bytes), .integer(body.dot.sequence)])
        do {
            if try ReplayIdentity.classify(incoming, recordedByID: byID, recordedByDot: byDot) == .duplicate,
                try !session.query(
                    "SELECT 1 FROM operations WHERE operation_id = ?", [.blob(body.operationID.bytes)]
                ).isEmpty
            {
                return .duplicate
            }
        } catch {
            try recordEvent(
                session, kind: "identity_conflict", operation: body.operationID, dot: body.dot,
                recorded: (byID ?? byDot)?.digest.bytes, observed: body.digest.bytes, at: receivedMilliseconds)
            return .identityConflict
        }
        let merge = MergeOperation(body)
        let target = try route(session, merge)
        let named = Self.namedDependencies(body, merge)
        var waits = try missingDependencies(
            session, operation: body.operationID, named: named, target: target, installed: installed)
        // A stale edit of a committed deletion is kept for inspection, never applied or sent (no resurrection). Work
        // received from elsewhere for it keeps no content: only its identity is stored, already retired, so a copy
        // delivered again stays a duplicate (R2-DEC-45). Its origin keeps the owner's recoverable edit.
        var retired = false
        if body.type.verb != .delete, let target, try Self.isTombstoned(session, target) {
            if waits.review == nil { waits.review = Self.itemDeleted }
            retired = source != .local
        }
        if !waits.missing.isEmpty, source != .local {
            let waiting =
                try session.query("SELECT COUNT(*) FROM operations WHERE ready = 0").first?.first?.integer ?? 0
            guard waiting < Int64(limits.maximumWaiting) else { throw ReplicaError.throttled }
        }
        let order =
            try session.query("SELECT COALESCE(MAX(local_order), 0) + 1 FROM operations").first?.first?.integer ?? 1
        _ = try session.query(
            """
            INSERT INTO operations (operation_id, digest, origin, incarnation, sequence, entity_type, entity_id, verb,
                target_type, target_id, signed, source, progress, ready, review, received_ms, local_order,
                retired_ms)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'saved', ?, ?, ?, ?, ?)
            """,
            [
                .blob(body.operationID.bytes), .blob(body.digest.bytes), .blob(body.dot.origin.bytes),
                .blob(body.dot.incarnation.bytes), .integer(body.dot.sequence), .text(body.type.entity.rawValue),
                .text(body.entityID.rawValue), .text(body.type.verb.rawValue),
                target.map { .text($0.type.rawValue) } ?? .null, target.map { .text($0.id.rawValue) } ?? .null,
                .blob(retired ? Data() : operation.canonicalBytes), .text(source.rawValue),
                .integer(waits.missing.isEmpty ? 1 : 0), waits.review.map { .text($0) } ?? .null,
                .integer(receivedMilliseconds), .integer(order), retired ? .integer(receivedMilliseconds) : .null,
            ])
        for (dependency, digest) in named {
            _ = try session.query(
                "INSERT OR IGNORE INTO causal_edges (operation_id, dependency, digest) VALUES (?, ?, ?)",
                [.blob(body.operationID.bytes), .blob(dependency.bytes), digest.map { .blob($0.bytes) } ?? .null])
        }
        for missing in waits.missing.sorted() {
            _ = try session.query(
                "INSERT OR IGNORE INTO dependency_waits (operation_id, missing) VALUES (?, ?)",
                [.blob(body.operationID.bytes), .blob(missing.bytes)])
        }
        try recordRange(session, dot: body.dot)
        // A committed tombstone already suppresses the item for good, so a later delete of it needs no hold.
        if body.type.verb == .delete, let target, try !Self.isTombstoned(session, target) {
            _ = try session.query(
                """
                INSERT OR IGNORE INTO holds (entity_type, entity_id, deletion, deletion_digest, state, created_ms)
                VALUES (?, ?, ?, ?, 'held', ?)
                """,
                [
                    .text(target.type.rawValue), .text(target.id.rawValue), .blob(body.operationID.bytes),
                    .blob(body.digest.bytes), .integer(receivedMilliseconds),
                ])
        }
        // Resolutions that waited for a route may now find one through this operation.
        try routePending(session, via: body.operationID, target: target)
        if let target { try project(session, key: target, installed: installed) }
        try settle(session, body.operationID, installed: installed)
        return .stored(ready: waits.missing.isEmpty)
    }

    func recordedIdentity(_ session: SQLiteSession, _ condition: String, _ parameters: [SQLiteValue]) throws
        -> RecordedIdentity?
    {
        for table in ["operations", "decisions"] {
            if let row = try session.query(
                "SELECT operation_id, origin, incarnation, sequence, digest FROM \(table) \(condition)", parameters
            ).first {
                return try RecordedIdentity(
                    operationID: OperationID(bytes: row[0].blob ?? Data()),
                    dot: Dot(
                        origin: InstallationID(bytes: row[1].blob ?? Data()),
                        incarnation: IncarnationID(bytes: row[2].blob ?? Data()), sequence: row[3].integer ?? 0),
                    digest: Digest256(bytes: row[4].blob ?? Data()))
            }
        }
        return nil
    }

    /// The entity an operation belongs to. A resolution is routed through the conflict it names, or through the
    /// first of its candidates this replica holds.
    func route(_ session: SQLiteSession, _ operation: MergeOperation) throws -> EntityKey? {
        if let target = MergeRouting.target(of: operation) { return target }
        if operation.type.entity == .conflict,
            let row = try session.query(
                "SELECT entity_type, entity_id FROM conflict_routes WHERE reference = ?",
                [.text(operation.entity.rawValue)]
            ).first, let key = Self.key(type: 0, id: 1)(row)
        {
            return key
        }
        for candidate in MergeRouting.resolutionCandidates(of: operation) {
            if let row = try session.query(
                "SELECT target_type, target_id FROM operations WHERE operation_id = ? AND target_type IS NOT NULL",
                [.blob(candidate.bytes)]
            ).first, let key = Self.key(type: 0, id: 1)(row) {
                return key
            }
        }
        return nil
    }

    /// Routes waiting resolutions that name `operation` once it is known.
    func routePending(_ session: SQLiteSession, via operation: OperationID, target: EntityKey?) throws {
        guard let target else { return }
        let pending = try session.query(
            """
            SELECT o.operation_id FROM operations o
            JOIN causal_edges e ON e.operation_id = o.operation_id
            WHERE e.dependency = ? AND o.target_type IS NULL
            """, [.blob(operation.bytes)])
        for row in pending {
            guard let id = row[0].blob else { continue }
            _ = try session.query(
                "UPDATE operations SET target_type = ?, target_id = ? WHERE operation_id = ?",
                [.text(target.type.rawValue), .text(target.id.rawValue), .blob(id)])
        }
    }

    /// Records a received writer position, merging adjacent ranges.
    func recordRange(_ session: SQLiteSession, dot: Dot) throws {
        let origin = SQLiteValue.blob(dot.origin.bytes)
        let incarnation = SQLiteValue.blob(dot.incarnation.bytes)
        var first = dot.sequence
        var last = dot.sequence
        if let below = try session.query(
            "SELECT first, last FROM received_ranges WHERE origin = ? AND incarnation = ? AND last >= ? - 1 AND first <= ?",
            [origin, incarnation, .integer(dot.sequence), .integer(dot.sequence)]
        ).first {
            first = min(first, below[0].integer ?? first)
            last = max(last, below[1].integer ?? last)
        }
        if let above = try session.query(
            "SELECT first, last FROM received_ranges WHERE origin = ? AND incarnation = ? AND first = ?",
            [origin, incarnation, .integer(last + 1)]
        ).first {
            last = max(last, above[1].integer ?? last)
        }
        _ = try session.query(
            "DELETE FROM received_ranges WHERE origin = ? AND incarnation = ? AND first >= ? AND first <= ?",
            [origin, incarnation, .integer(first), .integer(last)])
        _ = try session.query(
            "INSERT INTO received_ranges (origin, incarnation, first, last) VALUES (?, ?, ?, ?)",
            [origin, incarnation, .integer(first), .integer(last)])
        // Requests for holes this range now (partly) fills are done; what remains is requested afresh.
        _ = try session.query(
            "DELETE FROM gap_requests WHERE origin = ? AND incarnation = ? AND first <= ? AND last >= ?",
            [origin, incarnation, .integer(last), .integer(first)])
    }

    /// Records a redacted security event: identities and digests only, never content.
    func recordEvent(
        _ session: SQLiteSession, kind: String, operation: OperationID?, dot: Dot?, recorded: Data?, observed: Data?,
        at milliseconds: Int64? = nil, origin: InstallationID? = nil, incarnation: IncarnationID? = nil
    ) throws {
        _ = try session.query(
            """
            INSERT INTO identity_events (kind, operation_id, origin, incarnation, dot_sequence, recorded_digest,
                observed_digest, observed_ms)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            [
                .text(kind), operation.map { .blob($0.bytes) } ?? .null,
                (dot?.origin ?? origin).map { .blob($0.bytes) } ?? .null,
                (dot?.incarnation ?? incarnation).map { .blob($0.bytes) } ?? .null,
                dot.map { .integer($0.sequence) } ?? .null,
                recorded.map { .blob($0) } ?? .null, observed.map { .blob($0) } ?? .null,
                milliseconds.map { .integer($0) } ?? .null,
            ])
    }

    static func isTombstoned(_ session: SQLiteSession, _ key: EntityKey) throws -> Bool {
        try !session.query(
            "SELECT 1 FROM tombstones WHERE entity_type = ? AND entity_id = ?",
            [.text(key.type.rawValue), .text(key.id.rawValue)]
        ).isEmpty
    }

    /// Reads an entity key from two text columns of a row.
    static func key(type: Int, id: Int) -> ([SQLiteValue]) -> EntityKey? {
        { row in
            guard let typeText = row[type].text, let entityType = SyncEntityType(rawValue: typeText),
                let idText = row[id].text, let reference = try? EntityReference(idText)
            else { return nil }
            return EntityKey(entityType, reference)
        }
    }
}
