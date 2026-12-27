// The effective view of an entity (R2 plan §3.3 step 5, §3.4): the installed canonical base plus residual work,
// reduced by LisaMerge. Residual work is every undecided operation that is ready, not revoked and not under review,
// and every operation Core accepted that the base does not yet account for. Holds and tombstones hide an item from
// reads and the index, and a tombstoned item's view keeps no content.

import Foundation
import LisaMerge
import LisaSQLite
import LisaSyncProtocol

extension ReplicaStore {
    /// Bounds for entity state this replica wrote itself.
    static let storageMergeLimits = MergeLimits(
        maximumCandidates: 1 << 16, maximumNotes: 1 << 16, maximumTagEntries: 1 << 16, maximumTerminals: 1 << 16,
        maximumOccurrences: 1 << 16, maximumOccurrenceActions: 1 << 16, maximumPlans: 1 << 16,
        maximumCreations: 1 << 16, maximumDeletions: 1 << 16)

    /// JSON bounds for state this replica wrote itself.
    static let storageJSON = CanonicalJSONLimits(
        maximumBytes: 64 << 20, maximumDepth: 32, maximumArrayElements: 1 << 20, maximumObjectFields: 256)

    /// Projects `key` for the installed generation; while a snapshot stages, the change is logged so the publication
    /// catches the staged generation up.
    func project(_ session: SQLiteSession, key: EntityKey, installed: Installed) throws {
        try project(session, key: key, generation: installed.generation, epoch: installed.epoch, followUp: true)
        if try Self.isStaging(session) {
            _ = try session.query(
                "INSERT INTO overlay_log (entity_type, entity_id) VALUES (?, ?)",
                [.text(key.type.rawValue), .text(key.id.rawValue)])
        }
    }

    /// Projects the entities that `operations` belong to.
    func reproject(_ session: SQLiteSession, targetsOf operations: [OperationID], installed: Installed) throws {
        var keys = Set<EntityKey>()
        for operation in operations {
            if let row = try session.query(
                "SELECT target_type, target_id FROM operations WHERE operation_id = ?", [.blob(operation.bytes)]
            ).first, let key = Self.key(type: 0, id: 1)(row) {
                keys.insert(key)
            }
        }
        for key in keys.sorted() { try project(session, key: key, installed: installed) }
    }

    /// Recomputes one entity's view in `generation`, its conflicts, its search row and, for the installed
    /// generation, the follow-up work its change invalidates.
    func project(
        _ session: SQLiteSession, key: EntityKey, generation: Int64, epoch: RecoveryEpoch?, followUp: Bool,
        rerouted: Bool = false
    ) throws {
        let keyValues: [SQLiteValue] = [.text(key.type.rawValue), .text(key.id.rawValue)]
        // A committed deletion leaves no content in the view (plan §3.4 "Committed deletion"): a tombstoned item's
        // view is empty and hidden, so no read returns what was deleted. Nothing is reduced for it again; its stale
        // edits were set aside for review when the tombstone installed or when they arrived.
        if try Self.isTombstoned(session, key) {
            try storeView(
                session, key: key, generation: generation, state: EntityState(key: key), pending: 0, basePosition: nil,
                baseRevision: nil, followUp: followUp)
            return
        }
        let baseRow = try session.query(
            "SELECT position, revision, state FROM canonical_entities WHERE generation = ? AND entity_type = ? AND entity_id = ?",
            [.integer(generation)] + keyValues
        ).first
        let base = try baseRow.flatMap { row in try row[2].blob.map { try decodeState($0) } }
        let basePosition = baseRow?[0].integer
        // An accepted operation is accounted for once the base's position for the entity reaches its decision in
        // the same epoch: Core records every accepted operation's entity at a later position. A decision from an
        // ancestor of the generation's epoch is accounted for by its baseline; one from any other earlier epoch stays
        // residual evidence.
        let rows = try session.query(
            """
            SELECT o.signed FROM operations o LEFT JOIN decisions d ON d.operation_id = o.operation_id
            WHERE o.target_type = ? AND o.target_id = ? AND o.retired_ms IS NULL
              AND ((d.operation_id IS NULL AND o.ready = 1 AND o.revoked = 0 AND o.review IS NULL)
                   OR (d.operation_id IS NOT NULL AND d.outcome != 'rejected'
                       AND NOT EXISTS (SELECT 1 FROM epoch_lineage l WHERE l.epoch = ? AND l.prior = d.epoch)
                       AND (? IS NULL OR d.epoch IS NOT ? OR d.position > ?)))
            ORDER BY o.operation_id
            """,
            keyValues + [
                epoch.map { .blob($0.bytes) } ?? .null, basePosition.map { .integer($0) } ?? .null,
                epoch.map { .blob($0.bytes) } ?? .null, basePosition.map { .integer($0) } ?? .null,
            ])
        let operations = try rows.compactMap { row in try row[0].blob.map { try decodeOperation($0) } }
        let ids = Set(operations.map(\.id))
        var entries = [OperationID: ReferencedOperation]()
        for reference in Set(operations.flatMap { MergeRouting.references(of: $0) }).subtracting(ids) {
            guard
                let row = try session.query(
                    "SELECT signed, target_type, target_id FROM operations WHERE operation_id = ? AND retired_ms IS NULL",
                    [.blob(reference.bytes)]
                ).first, let bytes = row[0].blob
            else { continue }
            entries[reference] = ReferencedOperation(try decodeOperation(bytes), target: Self.key(type: 1, id: 2)(row))
        }
        let reduction = EntityReducer.reduce(
            key, base: base ?? EntityState(key: key), operations: operations, directory: OperationIndex(entries))
        // A refused operation needs review; its descendants are blocked in a later bounded pass.
        for (operation, reason) in reduction.refused.sorted(by: { $0.key < $1.key })
        where try markReview(session, operation, reason: "merge: \(reason)") {
            try enqueueBlocked(session, operation, reason: Self.reviewedDependency)
        }
        let state = reduction.state
        // A resolution names its conflict, not its item: remember where each conflict lives, and route resolutions
        // that waited for it.
        var routed = false
        for conflict in state.conflicts {
            _ = try session.query(
                """
                INSERT OR IGNORE INTO conflict_routes (reference, entity_type, entity_id, field) VALUES (?, ?, ?, ?)
                """, [.text(conflict.reference.rawValue)] + keyValues + [.text(conflict.field)])
            _ = try session.query(
                """
                UPDATE operations SET target_type = ?, target_id = ?
                WHERE target_type IS NULL AND entity_type = 'conflict' AND entity_id = ?
                """, keyValues + [.text(conflict.reference.rawValue)])
            routed = routed || session.changes > 0
        }
        if routed && !rerouted {
            // A newly routed resolution may wait for candidates the installed base already records.
            if followUp { try releaseAccountedWaits(session, keys: [key], installed: Self.installed(session)) }
            try project(
                session, key: key, generation: generation, epoch: epoch, followUp: followUp, rerouted: true)
            return
        }
        try storeView(
            session, key: key, generation: generation, state: reduction.state, pending: reduction.applied.count,
            basePosition: basePosition, baseRevision: baseRow?[1].integer, followUp: followUp)
    }

    /// Stores one entity's view in `generation` with its conflicts and search row and, for the installed generation,
    /// queues the follow-up work its change invalidates. Holds and tombstones hide the item.
    func storeView(
        _ session: SQLiteSession, key: EntityKey, generation: Int64, state: EntityState, pending: Int,
        basePosition: Int64?, baseRevision: Int64?, followUp: Bool
    ) throws {
        let keyValues: [SQLiteValue] = [.text(key.type.rawValue), .text(key.id.rawValue)]
        let held = try !session.query(
            "SELECT 1 FROM holds WHERE entity_type = ? AND entity_id = ? LIMIT 1", keyValues
        ).isEmpty
        let tombstoned = try Self.isTombstoned(session, key)
        let visible = state.exists && !state.isDeleted && !held && !tombstoned
        let previous = try session.query(
            "SELECT state, visible FROM projections WHERE generation = ? AND entity_type = ? AND entity_id = ?",
            [.integer(generation)] + keyValues
        ).first
        _ = try session.query(
            """
            INSERT INTO projections (generation, entity_type, entity_id, state, visible, held, tombstoned, pending,
                base_position, base_revision)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT (generation, entity_type, entity_id) DO UPDATE SET state = excluded.state,
                visible = excluded.visible, held = excluded.held, tombstoned = excluded.tombstoned,
                pending = excluded.pending, base_position = excluded.base_position,
                base_revision = excluded.base_revision
            """,
            [.integer(generation)] + keyValues + [
                .blob(CanonicalJSON.encode(state.canonical)), .integer(visible ? 1 : 0), .integer(held ? 1 : 0),
                .integer(tombstoned ? 1 : 0), .integer(Int64(pending)),
                basePosition.map { .integer($0) } ?? .null, baseRevision.map { .integer($0) } ?? .null,
            ])
        _ = try session.query(
            "DELETE FROM conflicts WHERE generation = ? AND entity_type = ? AND entity_id = ?",
            [.integer(generation)] + keyValues)
        if visible {
            for conflict in state.conflicts {
                _ = try session.query(
                    "INSERT INTO conflicts (generation, reference, entity_type, entity_id, field) VALUES (?, ?, ?, ?, ?)",
                    [.integer(generation), .text(conflict.reference.rawValue)] + keyValues + [.text(conflict.field)])
            }
        }
        try index(session, key: key, generation: generation, text: visible ? Self.searchText(state) : "")
        guard followUp else { return }
        let wasVisible = previous?[1].integer == 1
        var kinds: Invalidation =
            wasVisible != visible
            ? .all
            : state.invalidations(
                comparedWith: try previous?[0].blob.map { try decodeState($0) })
        if !visible && !wasVisible { kinds = [] }
        if !kinds.isEmpty {
            _ = try session.query(
                "INSERT INTO follow_up (entity_type, entity_id, kinds) VALUES (?, ?, ?)",
                keyValues + [.integer(Int64(kinds.rawValue))])
        }
    }

    /// Replaces the search row of an entity; an empty text removes it.
    func index(_ session: SQLiteSession, key: EntityKey, generation: Int64, text: String) throws {
        let keyValues: [SQLiteValue] = [.integer(generation), .text(key.type.rawValue), .text(key.id.rawValue)]
        if let row = try session.query(
            "SELECT row FROM search_rows WHERE generation = ? AND entity_type = ? AND entity_id = ?", keyValues
        ).first?.first?.integer {
            _ = try session.query("DELETE FROM search_index WHERE rowid = ?", [.integer(row)])
            _ = try session.query(
                "DELETE FROM search_rows WHERE generation = ? AND entity_type = ? AND entity_id = ?", keyValues)
        }
        guard !text.isEmpty else { return }
        _ = try session.query(
            "INSERT INTO search_index (body, generation, entity_type, entity_id) VALUES (?, ?, ?, ?)",
            [.text(text)] + keyValues)
        let row = try session.query("SELECT last_insert_rowid()").first?.first?.integer ?? 0
        _ = try session.query(
            "INSERT INTO search_rows (generation, entity_type, entity_id, row) VALUES (?, ?, ?, ?)",
            keyValues + [.integer(row)])
    }

    /// The searchable text of a state: every text candidate, appended note and tag.
    static func searchText(_ state: EntityState) -> String {
        var parts = [String]()
        for field in state.fields.keys.sorted() {
            for value in state.fields[field]?.values ?? [] {
                if case .set(.string(let text)) = value, !text.isEmpty { parts.append(text) }
            }
        }
        for note in state.notes.keys.sorted() {
            for value in state.notes[note]?.values ?? [] {
                if case .set(.string(let text)) = value { parts.append(text) }
            }
        }
        parts.append(contentsOf: state.tags.sorted())
        return parts.joined(separator: "\n")
    }

    func decodeState(_ bytes: Data) throws -> EntityState {
        try EntityState(
            canonical: CanonicalJSON.decode(bytes, limits: Self.storageJSON), limits: Self.storageMergeLimits)
    }

    func decodeOperation(_ bytes: Data) throws -> MergeOperation {
        MergeOperation(try SignedOperation(canonicalBytes: bytes, limits: protocolLimits.operationJSON).body)
    }

    /// The view of one entity in a generation.
    static func view(_ session: SQLiteSession, generation: Int64, key: EntityKey) throws -> EntityView? {
        guard
            let row = try session.query(
                """
                SELECT state, visible, held, tombstoned, pending, base_position, base_revision FROM projections
                WHERE generation = ? AND entity_type = ? AND entity_id = ?
                """, [.integer(generation), .text(key.type.rawValue), .text(key.id.rawValue)]
            ).first, let bytes = row[0].blob
        else { return nil }
        let state = try EntityState(
            canonical: CanonicalJSON.decode(bytes, limits: storageJSON), limits: storageMergeLimits)
        return EntityView(
            key: key, state: state, visible: row[1].integer == 1, held: row[2].integer == 1,
            tombstoned: row[3].integer == 1, pendingOperations: Int(row[4].integer ?? 0),
            basePosition: row[5].integer, baseRevision: row[6].integer)
    }
}
