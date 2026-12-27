// Installing canonical state (R2 plan §3.3 "Snapshot", §3.4 "Release and rebuild"). Incremental batches continue
// the installed position. A snapshot stages an invisible generation page by page, is projected in bounded passes,
// then switches view, index and position in one transaction; the previous view stays usable until then and after
// any interruption. Decisions and tombstones are monotonic facts and apply as soon as their page is verified.

import Foundation
import LisaMerge
import LisaSQLite
import LisaSyncProtocol

/// The result of installing an incremental batch.
public enum BatchOutcome: Hashable, Sendable {
    case installed(through: Int64)
    /// Already installed.
    case duplicate
}

/// The result of staging a snapshot page.
public enum StagingOutcome: Hashable, Sendable {
    case staged(nextAfter: Int64, complete: Bool)
    /// The same page was already staged.
    case duplicate
}

/// The result of an attempt to publish a staged snapshot.
public enum PublishOutcome: Hashable, Sendable {
    case published(cut: Int64)
    /// Pages are still missing.
    case incomplete
    /// Bounded projection passes must run first.
    case needsProjection(remaining: Int)
}

/// The state of a staged snapshot.
public struct StagingStatus: Hashable, Sendable {
    public let generation: Int64
    public let epoch: RecoveryEpoch
    public let cut: Int64
    public let nextAfter: Int64
    public let pages: Int
    public var complete: Bool { nextAfter == cut }
}

extension ReplicaStore {
    /// Every record of a page lies within the page's range, and the range within its cut. An empty range carries
    /// no records.
    static func validate(_ page: VerifiedPage) throws {
        guard page.after <= page.through, page.through <= page.cut else {
            throw ReplicaError.invalidRecord("the page range is reversed or beyond its cut")
        }
        for record in page.records where record.position <= page.after || record.position > page.through {
            throw ReplicaError.invalidRecord("record at \(record.position) outside the page range")
        }
    }

    // MARK: Incremental batches

    /// Installs a verified incremental batch that continues the installed position in the installed epoch.
    public func applyBatch(_ page: VerifiedPage) throws -> BatchOutcome {
        try Self.validate(page)
        return try write { session in
            try requireReserve(session)
            let installed = try Self.installed(session)
            if let epoch = installed.epoch {
                guard page.epoch == epoch else { throw ReplicaError.epochMismatch }
                if page.through.value <= installed.cursor { return .duplicate }
            } else {
                // The first batch installs the epoch, even an authenticated empty one at position 0.
                guard page.after.value == 0 else { throw ReplicaError.outOfOrder(expectedAfter: 0) }
                try Self.setMeta(session, "epoch", .blob(page.epoch.bytes))
            }
            guard page.after.value == installed.cursor else {
                throw ReplicaError.outOfOrder(expectedAfter: installed.cursor)
            }
            let now = Installed(generation: installed.generation, epoch: page.epoch, cursor: page.through.value)
            var touched = Set<EntityKey>()
            var decided = [OperationID]()
            for record in page.records {
                try apply(
                    session, record, generation: installed.generation, epoch: page.epoch, staged: false,
                    touched: &touched, decided: &decided)
            }
            try Self.setMeta(session, "cursor", .integer(page.through.value))
            try Self.setMeta(session, "scope", .text(page.scope))
            for key in touched.sorted() { try project(session, key: key, installed: now) }
            try reproject(session, targetsOf: decided, installed: now)
            try releaseAccountedWaits(session, keys: touched, installed: now)
            try releaseDispositions(session, installed: now)
            return .installed(through: page.through.value)
        }
    }

    /// Applies one record. Entity states go to `generation`; tombstones and decisions are lifetime facts.
    func apply(
        _ session: SQLiteSession, _ record: ChangeRecord, generation: Int64, epoch: RecoveryEpoch, staged: Bool,
        touched: inout Set<EntityKey>, decided: inout [OperationID]
    ) throws {
        switch record.content {
        case .entity(let type, let id, let revision, let value):
            let key = EntityKey(type, id)
            let state: EntityState
            do {
                state = try EntityState(canonical: value, limits: limits.merge)
            } catch {
                throw ReplicaError.invalidRecord("entity state at \(record.position): \(error)")
            }
            guard state.key == key else { throw ReplicaError.invalidRecord("the state names another entity") }
            // A committed deletion is a lifetime fact: a state of the item, such as a snapshot page cut before the
            // deletion that stages while the tombstone installs, is never kept (R2-DEC-45).
            guard try !Self.isTombstoned(session, key) else { return }
            _ = try session.query(
                """
                INSERT INTO canonical_entities (generation, entity_type, entity_id, position, revision, state)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT (generation, entity_type, entity_id) DO UPDATE SET position = excluded.position,
                    revision = excluded.revision, state = excluded.state
                WHERE excluded.position > canonical_entities.position
                """,
                [
                    .integer(generation), .text(type.rawValue), .text(id.rawValue), .integer(record.position.value),
                    .integer(revision), .blob(CanonicalJSON.encode(state.canonical)),
                ])
            if !staged { touched.insert(key) }
        case .tombstone(let type, let id, let deletion, let digest):
            let key = EntityKey(type, id)
            _ = try session.query(
                """
                INSERT INTO tombstones (entity_type, entity_id, deletion, deletion_digest, position, epoch)
                VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (entity_type, entity_id) DO NOTHING
                """,
                [
                    .text(type.rawValue), .text(id.rawValue), .blob(deletion.bytes), .blob(digest.bytes),
                    .integer(record.position.value), .blob(epoch.bytes),
                ])
            // The durable tombstone is installed first; only then is temporary protection dropped. Undecided edits
            // of the item are kept for inspection but never take effect or travel.
            _ = try session.query(
                "DELETE FROM holds WHERE entity_type = ? AND entity_id = ?", [.text(type.rawValue), .text(id.rawValue)])
            _ = try session.query(
                """
                UPDATE operations SET review = ?
                WHERE target_type = ? AND target_id = ? AND review IS NULL AND verb != 'delete'
                  AND NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = operations.operation_id)
                """, [.text(Self.itemDeleted), .text(type.rawValue), .text(id.rawValue)])
            // Its base goes from every generation, a staging one included, and raw cleanup becomes due: the item's
            // envelopes, its index terms and the pages the deletion freed (R2-DEC-45).
            _ = try session.query(
                "DELETE FROM canonical_entities WHERE entity_type = ? AND entity_id = ?",
                [.text(type.rawValue), .text(id.rawValue)])
            try Self.markContentRemoved(session, searchRows: true)
            touched.insert(key)
        case .removal(let type, let id):
            // Leaving the window is not a deletion: the base row goes, nothing is tombstoned.
            if !staged {
                _ = try session.query(
                    "DELETE FROM canonical_entities WHERE generation = ? AND entity_type = ? AND entity_id = ?",
                    [.integer(generation), .text(type.rawValue), .text(id.rawValue)])
                touched.insert(EntityKey(type, id))
            }
        case .decision(let operation, let digest, let dot, let outcome, let conflicts):
            let decision = VerifiedDecision(
                operation: operation, digest: digest, dot: dot, epoch: epoch, position: record.position,
                outcome: outcome, conflicts: conflicts, receipt: nil)
            if try recordDecision(session, decision, observedMilliseconds: nil) { decided.append(operation) }
        }
    }

    // MARK: Snapshot staging

    /// Stages one verified snapshot page. Pages of one cut arrive contiguously from position 0; a page of another
    /// cut while one is staging is refused, a repeated page is ignored and a different page for a staged range
    /// invalidates the staging.
    public func stagePage(_ page: VerifiedPage, startedMilliseconds: Int64) throws -> StagingOutcome {
        try Self.validate(page)
        return try write { session in
            try requireReserve(session)
            let installed = try Self.installed(session)
            if let epoch = installed.epoch, page.epoch == epoch, page.cut.value < installed.cursor {
                throw ReplicaError.rewind
            }
            var status = try Self.staging(session)
            if status == nil {
                guard page.after.value == 0 else { throw ReplicaError.outOfOrder(expectedAfter: 0) }
                // Only the ancestors the verified recovery head names are accounted for by this baseline; an epoch
                // that the replica merely held before, such as a superseded one, is not.
                for prior in page.lineage {
                    _ = try session.query(
                        "INSERT OR IGNORE INTO epoch_lineage (epoch, prior) VALUES (?, ?)",
                        [.blob(page.epoch.bytes), .blob(prior.bytes)])
                }
                let counter = max(try Self.meta(session, "generation_counter")?.integer ?? 1, installed.generation)
                let generation = counter + 1
                try Self.setMeta(session, "generation_counter", .integer(generation))
                let mark =
                    try session.query("SELECT COALESCE(MAX(sequence), 0) FROM overlay_log").first?.first?
                    .integer ?? 0
                _ = try session.query(
                    """
                    INSERT INTO staging (generation, epoch, scope, cut, next_after, pages, overlay_mark, started_ms)
                    VALUES (?, ?, ?, ?, 0, 0, ?, ?)
                    """,
                    [
                        .integer(generation), .blob(page.epoch.bytes), .text(page.scope), .integer(page.cut.value),
                        .integer(mark), .integer(startedMilliseconds),
                    ])
                status = try Self.staging(session)
            }
            guard let status else { throw ReplicaError.invalidStaging("staging could not start") }
            guard status.epoch == page.epoch, status.cut == page.cut.value,
                try Self.meta(session, "staging_scope")?.text ?? page.scope == page.scope
            else { throw ReplicaError.invalidStaging("another cut is staging") }
            try Self.setMeta(session, "staging_scope", .text(page.scope))
            if page.through.value <= status.nextAfter, status.pages > 0 {
                let recorded = try session.query(
                    "SELECT header_digest FROM staging_pages WHERE generation = ? AND after = ?",
                    [.integer(status.generation), .integer(page.after.value)]
                ).first?.first?.blob
                guard recorded == page.headerDigest.bytes else {
                    throw ReplicaError.invalidStaging("a different page for a staged range")
                }
                return .duplicate
            }
            guard page.after.value == status.nextAfter else {
                throw ReplicaError.outOfOrder(expectedAfter: status.nextAfter)
            }
            var touched = Set<EntityKey>()
            var decided = [OperationID]()
            for record in page.records {
                try apply(
                    session, record, generation: status.generation, epoch: page.epoch, staged: true,
                    touched: &touched, decided: &decided)
            }
            // Tombstones and decisions change the current view at once.
            for key in touched.sorted() { try project(session, key: key, installed: installed) }
            try reproject(session, targetsOf: decided, installed: installed)
            _ = try session.query(
                "INSERT INTO staging_pages (generation, after, through, header_digest) VALUES (?, ?, ?, ?)",
                [
                    .integer(status.generation), .integer(page.after.value), .integer(page.through.value),
                    .blob(page.headerDigest.bytes),
                ])
            _ = try session.query(
                "UPDATE staging SET next_after = ?, pages = pages + 1 WHERE generation = ?",
                [.integer(page.through.value), .integer(status.generation)])
            let complete = page.through.value == status.cut
            if complete {
                // Every entity the replica knows is projected again for the new generation, so items absent from
                // the snapshot leave the view and pending work stays.
                _ = try session.query(
                    """
                    INSERT OR IGNORE INTO staging_work (generation, entity_type, entity_id)
                    SELECT ?, entity_type, entity_id FROM canonical_entities WHERE generation = ?
                    UNION SELECT ?, target_type, target_id FROM operations WHERE target_type IS NOT NULL
                    UNION SELECT ?, entity_type, entity_id FROM holds
                    UNION SELECT ?, entity_type, entity_id FROM projections WHERE generation = ?
                    """,
                    [
                        .integer(status.generation), .integer(status.generation), .integer(status.generation),
                        .integer(status.generation), .integer(status.generation), .integer(installed.generation),
                    ])
            }
            return .staged(nextAfter: page.through.value, complete: complete)
        }
    }

    /// Projects one bounded batch of the complete staged generation, including entities changed by provisional
    /// work since staging began. Returns how much remains.
    public func projectStaging() throws -> Int {
        try write { session in
            guard let status = try Self.staging(session), status.complete else { return 0 }
            var budget = limits.stagingBatch
            let work = try session.query(
                "SELECT entity_type, entity_id FROM staging_work WHERE generation = ? AND done = 0 LIMIT ?",
                [.integer(status.generation), .integer(Int64(budget))])
            for row in work {
                guard let key = Self.key(type: 0, id: 1)(row) else { continue }
                try project(session, key: key, generation: status.generation, epoch: status.epoch, followUp: false)
                _ = try session.query(
                    "UPDATE staging_work SET done = 1 WHERE generation = ? AND entity_type = ? AND entity_id = ?",
                    [.integer(status.generation), .text(key.type.rawValue), .text(key.id.rawValue)])
                budget -= 1
            }
            if budget > 0 { try catchUpOverlay(session, status: status, maximum: budget) }
            return try remainingStagingWork(session, status: status)
        }
    }

    /// Publishes the staged generation: catches up the remaining overlay changes, then switches view, index,
    /// position and epoch together and releases holds whose dispositions the new coverage reaches.
    public func publishStaged() throws -> PublishOutcome {
        try write { session in
            guard let status = try Self.staging(session) else { return .incomplete }
            guard status.complete else { return .incomplete }
            let pending =
                try session.query(
                    "SELECT COUNT(*) FROM staging_work WHERE generation = ? AND done = 0", [.integer(status.generation)]
                ).first?.first?.integer ?? 0
            guard pending == 0 else { return .needsProjection(remaining: Int(pending)) }
            let overlay = try overlayBacklog(session, status: status)
            guard overlay <= limits.publishCatchUp else { return .needsProjection(remaining: overlay) }
            try catchUpOverlay(session, status: status, maximum: limits.publishCatchUp)
            let installed = try Self.installed(session)
            if let epoch = installed.epoch, epoch == status.epoch, status.cut < installed.cursor {
                throw ReplicaError.rewind
            }
            _ = try session.query(
                "INSERT OR IGNORE INTO retired_generations (generation) VALUES (?)", [.integer(installed.generation)])
            try Self.setMeta(session, "generation", .integer(status.generation))
            try Self.setMeta(session, "cursor", .integer(status.cut))
            try Self.setMeta(session, "epoch", .blob(status.epoch.bytes))
            if let scope = try Self.meta(session, "staging_scope") { try Self.setMeta(session, "scope", scope) }
            try clearStaging(session, generation: status.generation)
            let now = Installed(generation: status.generation, epoch: status.epoch, cursor: status.cut)
            try releaseAccountedWaits(session, keys: nil, installed: now)
            try releaseDispositions(session, installed: now)
            _ = try session.query(
                "INSERT INTO follow_up (entity_type, entity_id, kinds) VALUES ('*', '*', ?)",
                [.integer(Int64(Invalidation.all.rawValue))])
            return .published(cut: status.cut)
        }
    }

    /// Abandons the staged generation. The installed view is untouched.
    public func abandonStaging() throws {
        try write { session in
            guard let status = try Self.staging(session) else { return }
            _ = try session.query(
                "INSERT OR IGNORE INTO retired_generations (generation) VALUES (?)", [.integer(status.generation)])
            try clearStaging(session, generation: status.generation)
        }
    }

    /// The staged snapshot, if any.
    public func stagingStatus() throws -> StagingStatus? {
        try read { session in try Self.staging(session) }
    }

    static func staging(_ session: SQLiteSession) throws -> StagingStatus? {
        guard
            let row = try session.query(
                "SELECT generation, epoch, cut, next_after, pages FROM staging ORDER BY generation DESC LIMIT 1"
            ).first, let epochBytes = row[1].blob
        else { return nil }
        return StagingStatus(
            generation: row[0].integer ?? 0, epoch: try RecoveryEpoch(bytes: epochBytes), cut: row[2].integer ?? 0,
            nextAfter: row[3].integer ?? 0, pages: Int(row[4].integer ?? 0))
    }

    func clearStaging(_ session: SQLiteSession, generation: Int64) throws {
        _ = try session.query("DELETE FROM staging WHERE generation = ?", [.integer(generation)])
        _ = try session.query("DELETE FROM staging_pages WHERE generation = ?", [.integer(generation)])
        _ = try session.query("DELETE FROM staging_work WHERE generation = ?", [.integer(generation)])
        _ = try session.query("DELETE FROM overlay_log")
        _ = try session.query("DELETE FROM meta WHERE key = 'staging_scope'")
    }

    func overlayBacklog(_ session: SQLiteSession, status: StagingStatus) throws -> Int {
        let mark =
            try session.query("SELECT overlay_mark FROM staging WHERE generation = ?", [.integer(status.generation)])
            .first?.first?.integer ?? 0
        return Int(
            try session.query("SELECT COUNT(*) FROM overlay_log WHERE sequence > ?", [.integer(mark)]).first?.first?
                .integer ?? 0)
    }

    func catchUpOverlay(_ session: SQLiteSession, status: StagingStatus, maximum: Int) throws {
        let mark =
            try session.query("SELECT overlay_mark FROM staging WHERE generation = ?", [.integer(status.generation)])
            .first?.first?.integer ?? 0
        let rows = try session.query(
            "SELECT sequence, entity_type, entity_id FROM overlay_log WHERE sequence > ? ORDER BY sequence LIMIT ?",
            [.integer(mark), .integer(Int64(maximum))])
        var done = Set<EntityKey>()
        var last = mark
        for row in rows {
            last = row[0].integer ?? last
            guard let key = Self.key(type: 1, id: 2)(row), done.insert(key).inserted else { continue }
            try project(session, key: key, generation: status.generation, epoch: status.epoch, followUp: false)
        }
        _ = try session.query(
            "UPDATE staging SET overlay_mark = ? WHERE generation = ?", [.integer(last), .integer(status.generation)])
    }

    func remainingStagingWork(_ session: SQLiteSession, status: StagingStatus) throws -> Int {
        let pending =
            try session.query(
                "SELECT COUNT(*) FROM staging_work WHERE generation = ? AND done = 0", [.integer(status.generation)]
            ).first?.first?.integer ?? 0
        return Int(pending) + (try overlayBacklog(session, status: status))
    }

    // MARK: Dispositions

    /// Releases the holds of deletes whose verified rejection or final non-application proof is now covered by the
    /// installed position in the same epoch, and rebuilds those items from the base plus eligible work.
    func releaseDispositions(_ session: SQLiteSession, installed: Installed) throws {
        guard let epoch = installed.epoch else { return }
        let due = try session.query(
            "SELECT deletion FROM dispositions WHERE installed = 0 AND epoch = ? AND required_position <= ?",
            [.blob(epoch.bytes), .integer(installed.cursor)])
        for row in due {
            guard let deletion = row[0].blob else { continue }
            let keys = try session.query(
                "SELECT entity_type, entity_id FROM holds WHERE deletion = ?", [.blob(deletion)]
            ).compactMap(Self.key(type: 0, id: 1))
            _ = try session.query("DELETE FROM holds WHERE deletion = ?", [.blob(deletion)])
            _ = try session.query("UPDATE dispositions SET installed = 1 WHERE deletion = ?", [.blob(deletion)])
            for key in keys { try project(session, key: key, installed: installed) }
        }
    }

    // MARK: Retirement

    /// Deletes rows of retired generations in one bounded step. Returns whether more remain.
    public func retireGenerations(maximumRows: Int = 512) throws -> Bool {
        try write { session in
            guard
                let generation = try session.query(
                    "SELECT generation FROM retired_generations ORDER BY generation LIMIT 1"
                ).first?.first?.integer
            else { return false }
            let limit = SQLiteValue.integer(Int64(maximumRows))
            var removed = 0
            for row in try session.query(
                "SELECT rowid, row FROM search_rows WHERE generation = ? LIMIT ?", [.integer(generation), limit])
            {
                _ = try session.query("DELETE FROM search_index WHERE rowid = ?", [row[1]])
                _ = try session.query("DELETE FROM search_rows WHERE rowid = ?", [row[0]])
                removed += 1
            }
            let searchRows = removed > 0
            for table in ["conflicts", "projections", "canonical_entities"] {
                _ = try session.query(
                    "DELETE FROM \(table) WHERE rowid IN (SELECT rowid FROM \(table) WHERE generation = ? LIMIT ?)",
                    [.integer(generation), limit])
                removed += session.changes
            }
            // A retired generation can hold a deleted item's earlier view and terms (R2-DEC-45).
            if removed > 0 { try Self.markContentRemoved(session, searchRows: searchRows) }
            if removed == 0 {
                _ = try session.query("DELETE FROM retired_generations WHERE generation = ?", [.integer(generation)])
            }
            return try !session.query("SELECT 1 FROM retired_generations LIMIT 1").isEmpty
        }
    }
}
