// Causal dependencies (R2 plan §3.2): an operation takes effect only once everything it depends on or names is
// present here and in good standing, decided by Core, or recorded by the installed canonical base. Missing
// dependencies wait in a bounded queue; release and blocking run in bounded passes with a durable continuation.
// A rejected, revoked or reviewed operation blocks its descendants with a reviewable reason; Core decides them.

import Foundation
import LisaMerge
import LisaSQLite
import LisaSyncProtocol

extension ReplicaStore {
    static let revokedDependency = "revoked_dependency"
    static let rejectedDependency = "rejected_dependency"
    static let reviewedDependency = "dependency_needs_review"
    static let dependencyDigestMismatch = "dependency_digest_mismatch"
    static let dependencyCycle = "dependency_cycle"
    static let itemDeleted = "item_deleted"

    /// Whether a named operation can support the operations that name it.
    enum DependencyState: Equatable {
        case satisfied
        /// It was rejected, revoked or needs review: dependents need review too.
        case blocked(String)
        /// It is known with a different digest than the one named.
        case digestMismatch
        case missing
    }

    /// Every operation `body` depends on or names, with the digest it names when it names one.
    static func namedDependencies(_ body: OperationBody, _ merge: MergeOperation) -> [OperationID: Digest256?] {
        var named = [OperationID: Digest256?]()
        for dependency in body.dependencies { named[dependency.operation] = dependency.digest }
        for reference in MergeRouting.references(of: merge) where named[reference] == nil {
            named[reference] = .some(nil)
        }
        return named
    }

    /// The standing of `operation` for its dependents. Core's decision comes first, then the installed base of the
    /// dependent's entity, then the copy held here.
    func dependencyState(
        _ session: SQLiteSession, _ operation: OperationID, digest: Digest256?, base: [OperationID: Digest256]
    ) throws -> DependencyState {
        if let decided = try session.query(
            "SELECT digest, outcome FROM decisions WHERE operation_id = ?", [.blob(operation.bytes)]
        ).first {
            if let digest, decided[0].blob != digest.bytes { return .digestMismatch }
            return decided[1].text == DecisionOutcome.rejected.rawValue ? .blocked(Self.rejectedDependency) : .satisfied
        }
        if let recorded = base[operation] {
            if let digest, recorded != digest { return .digestMismatch }
            return .satisfied
        }
        guard
            let held = try session.query(
                "SELECT digest, ready, revoked, review FROM operations WHERE operation_id = ?", [.blob(operation.bytes)]
            ).first
        else { return .missing }
        if let digest, held[0].blob != digest.bytes { return .digestMismatch }
        if held[2].integer == 1 { return .blocked(Self.revokedDependency) }
        if held[3].text != nil { return .blocked(Self.reviewedDependency) }
        return held[1].integer == 1 ? .satisfied : .missing
    }

    /// The operations the installed canonical base of `key` records, with their digests.
    func baseRecords(_ session: SQLiteSession, key: EntityKey, generation: Int64) throws -> [OperationID: Digest256] {
        guard
            let bytes = try session.query(
                "SELECT state FROM canonical_entities WHERE generation = ? AND entity_type = ? AND entity_id = ?",
                [.integer(generation), .text(key.type.rawValue), .text(key.id.rawValue)]
            ).first?.first?.blob
        else { return [:] }
        return try decodeState(bytes).recordedOperations
    }

    /// What an operation waits for, or why it needs review instead.
    func missingDependencies(
        _ session: SQLiteSession, operation: OperationID, named: [OperationID: Digest256?], target: EntityKey?,
        installed: Installed
    ) throws -> (missing: Set<OperationID>, review: String?) {
        let base = try target.map { try baseRecords(session, key: $0, generation: installed.generation) } ?? [:]
        var missing = Set<OperationID>()
        for (dependency, digest) in named.sorted(by: { $0.key < $1.key }) {
            switch try dependencyState(session, dependency, digest: digest, base: base) {
            case .satisfied: continue
            case .digestMismatch: return ([], Self.dependencyDigestMismatch)
            case .blocked(let reason): return ([], reason)
            case .missing: missing.insert(dependency)
            }
        }
        // A dependency that (transitively) waits for this operation forms a cycle that never resolves.
        if try waitsTransitively(session, from: missing, on: operation) { return ([], Self.dependencyCycle) }
        return (missing, nil)
    }

    /// Bounded search: whether any of `start` waits, directly or through other waiting operations, on `target`.
    func waitsTransitively(_ session: SQLiteSession, from start: Set<OperationID>, on target: OperationID) throws
        -> Bool
    {
        var frontier = Array(start)
        var seen = start
        var visited = 0
        while let next = frontier.popLast(), visited < 4096 {
            visited += 1
            for row in try session.query(
                "SELECT missing FROM dependency_waits WHERE operation_id = ?", [.blob(next.bytes)])
            {
                guard let bytes = row[0].blob, let missing = try? OperationID(bytes: bytes) else { continue }
                if missing == target { return true }
                if seen.insert(missing).inserted { frontier.append(missing) }
            }
        }
        return false
    }

    /// After an operation's standing changed: release its waiters when it can support them, or block its
    /// descendants when it cannot.
    func settle(_ session: SQLiteSession, _ operation: OperationID, installed: Installed) throws {
        switch try dependencyState(session, operation, digest: nil, base: [:]) {
        case .satisfied: try releaseWaiters(session, of: operation)
        case .blocked(let reason): try blockDescendants(session, of: [operation], reason: reason, installed: installed)
        case .digestMismatch, .missing: break
        }
    }

    // MARK: Release

    /// Releases a few operations that waited for `operation` at once, so the common case of one late dependency
    /// settles in the same transaction; the rest continue in bounded passes from the release queue, keeping the
    /// receiving or deciding transaction short for interactive writes.
    func releaseWaiters(_ session: SQLiteSession, of operation: OperationID) throws {
        let (_, more) = try releaseBatch(session, of: operation, budget: min(limits.releaseBatch, Self.inlineRelease))
        if more { try enqueueRelease(session, operation) }
    }

    /// Waiters released inside the transaction that satisfied them.
    static let inlineRelease = 16

    func enqueueRelease(_ session: SQLiteSession, _ operation: OperationID) throws {
        let order =
            try session.query("SELECT COALESCE(MAX(queued_order), 0) + 1 FROM release_queue").first?.first?.integer
            ?? 1
        _ = try session.query(
            "INSERT OR IGNORE INTO release_queue (operation_id, queued_order) VALUES (?, ?)",
            [.blob(operation.bytes), .integer(order)])
    }

    /// Settles up to `budget` waiters of `operation`. Each loses that wait; a waiter that named another digest, or
    /// whose dependency is blocked, needs review; a waiter with nothing left missing becomes ready. Returns how many
    /// were handled and whether more remain.
    func releaseBatch(_ session: SQLiteSession, of operation: OperationID, budget: Int) throws -> (Int, Bool) {
        let installed = try Self.installed(session)
        let standing = try dependencyState(session, operation, digest: nil, base: [:])
        guard standing != .missing, standing != .digestMismatch else { return (0, false) }
        let actual =
            try session.query("SELECT digest FROM decisions WHERE operation_id = ?", [.blob(operation.bytes)]).first?
            .first?.blob
            ?? session.query("SELECT digest FROM operations WHERE operation_id = ?", [.blob(operation.bytes)]).first?
            .first?.blob
        let waiters = try session.query(
            "SELECT operation_id FROM dependency_waits WHERE missing = ? LIMIT ?",
            [.blob(operation.bytes), .integer(Int64(budget + 1))])
        var changed = [OperationID]()
        var blocked = [(OperationID, String)]()
        for row in waiters.prefix(budget) {
            guard let bytes = row[0].blob else { continue }
            let waiter = try OperationID(bytes: bytes)
            _ = try session.query(
                "DELETE FROM dependency_waits WHERE operation_id = ? AND missing = ?",
                [.blob(bytes), .blob(operation.bytes)])
            let expected = try session.query(
                "SELECT digest FROM causal_edges WHERE operation_id = ? AND dependency = ?",
                [.blob(bytes), .blob(operation.bytes)]
            ).first?.first?.blob
            var reason: String?
            if let expected, expected != actual {
                reason = Self.dependencyDigestMismatch
            } else if case .blocked(let why) = standing {
                reason = why
            }
            if let reason, try markReview(session, waiter, reason: reason) { blocked.append((waiter, reason)) }
            if try session.query("SELECT 1 FROM dependency_waits WHERE operation_id = ? LIMIT 1", [.blob(bytes)])
                .isEmpty
            {
                _ = try session.query("UPDATE operations SET ready = 1 WHERE operation_id = ?", [.blob(bytes)])
                changed.append(waiter)
            }
        }
        try reproject(session, targetsOf: changed + blocked.map(\.0), installed: installed)
        // Operations that became ready release their own waiters in a later bounded pass.
        for ready in changed where try dependencyState(session, ready, digest: nil, base: [:]) == .satisfied {
            if try !session.query("SELECT 1 FROM dependency_waits WHERE missing = ? LIMIT 1", [.blob(ready.bytes)])
                .isEmpty
            {
                try enqueueRelease(session, ready)
            }
        }
        for (waiter, reason) in blocked { try enqueueBlocked(session, waiter, reason: reason) }
        return (min(waiters.count, budget), waiters.count > budget)
    }

    /// Sets a review reason on an undecided operation in good standing. Returns whether it changed.
    func markReview(_ session: SQLiteSession, _ operation: OperationID, reason: String) throws -> Bool {
        _ = try session.query(
            """
            UPDATE operations SET review = ? WHERE operation_id = ? AND review IS NULL
              AND NOT EXISTS (SELECT 1 FROM decisions d WHERE d.operation_id = operations.operation_id)
            """, [.text(reason), .blob(operation.bytes)])
        return session.changes == 1
    }

    // MARK: Blocking

    /// Blocks the undecided descendants of `roots` with `reason`: they leave the view, keep their bytes for review
    /// and wait for Core's decisions. Bounded; the rest continues from the blocked queue.
    func blockDescendants(_ session: SQLiteSession, of roots: [OperationID], reason: String, installed: Installed)
        throws
    {
        var frontier = roots
        var changed = [OperationID]()
        var visited = 0
        let budget = limits.releaseBatch
        while let next = frontier.popLast() {
            guard visited < budget else {
                for pending in [next] + frontier { try enqueueBlocked(session, pending, reason: reason) }
                break
            }
            visited += 1
            for row in try session.query(
                "SELECT operation_id FROM causal_edges WHERE dependency = ?", [.blob(next.bytes)])
            {
                guard let bytes = row[0].blob else { continue }
                let dependent = try OperationID(bytes: bytes)
                guard try markReview(session, dependent, reason: reason) else { continue }
                _ = try session.query(
                    "DELETE FROM dependency_waits WHERE operation_id = ? AND missing = ?",
                    [.blob(bytes), .blob(next.bytes)])
                if try session.query("SELECT 1 FROM dependency_waits WHERE operation_id = ? LIMIT 1", [.blob(bytes)])
                    .isEmpty
                {
                    _ = try session.query("UPDATE operations SET ready = 1 WHERE operation_id = ?", [.blob(bytes)])
                }
                changed.append(dependent)
                frontier.append(dependent)
            }
        }
        try reproject(session, targetsOf: changed, installed: installed)
    }

    func enqueueBlocked(_ session: SQLiteSession, _ operation: OperationID, reason: String) throws {
        let order =
            try session.query("SELECT COALESCE(MAX(queued_order), 0) + 1 FROM blocked_queue").first?.first?.integer
            ?? 1
        _ = try session.query(
            "INSERT OR IGNORE INTO blocked_queue (operation_id, reason, queued_order) VALUES (?, ?, ?)",
            [.blob(operation.bytes), .text(reason), .integer(order)])
    }

    /// Continues releasing waiting dependents and blocking descendants in one bounded pass. Returns whether work
    /// remains; callers yield between passes so interactive saves are not starved by a large fan-out.
    public func releaseDependents() throws -> Bool {
        try write { session in
            let installed = try Self.installed(session)
            var budget = limits.releaseBatch
            while budget > 0,
                let row = try session.query("SELECT operation_id FROM release_queue ORDER BY queued_order LIMIT 1")
                    .first, let bytes = row[0].blob
            {
                let (handled, more) = try releaseBatch(session, of: try OperationID(bytes: bytes), budget: budget)
                budget -= max(handled, 1)
                if !more { _ = try session.query("DELETE FROM release_queue WHERE operation_id = ?", [.blob(bytes)]) }
            }
            while budget > 0,
                let row = try session.query(
                    "SELECT operation_id, reason FROM blocked_queue ORDER BY queued_order LIMIT 1"
                ).first, let bytes = row[0].blob, let reason = row[1].text
            {
                _ = try session.query("DELETE FROM blocked_queue WHERE operation_id = ?", [.blob(bytes)])
                try blockDescendants(session, of: [try OperationID(bytes: bytes)], reason: reason, installed: installed)
                budget -= 1
            }
            return try !session.query("SELECT 1 FROM release_queue LIMIT 1").isEmpty
                || !session.query("SELECT 1 FROM blocked_queue LIMIT 1").isEmpty
        }
    }

    // MARK: Waits the base accounts for

    /// Releases waits on operations that the installed base of the waiter's entity now records: verified canonical
    /// state proves that history even when its origin cannot supply it (plan §3.2). With `keys`, only waiters of
    /// those entities are checked.
    func releaseAccountedWaits(_ session: SQLiteSession, keys: Set<EntityKey>?, installed: Installed) throws {
        var rows = [[SQLiteValue]]()
        let select = """
            SELECT w.operation_id, w.missing, o.target_type, o.target_id FROM dependency_waits w
            JOIN operations o ON o.operation_id = w.operation_id
            """
        if let keys {
            for key in keys.sorted() {
                rows += try session.query(
                    select + " WHERE o.target_type = ? AND o.target_id = ?",
                    [.text(key.type.rawValue), .text(key.id.rawValue)])
            }
        } else {
            rows = try session.query(
                select + " WHERE o.target_type IS NOT NULL LIMIT ?", [.integer(Int64(limits.maximumWaiting))])
        }
        var bases = [EntityKey: [OperationID: Digest256]]()
        var changed = [OperationID]()
        for row in rows {
            guard let waiterBytes = row[0].blob, let missingBytes = row[1].blob,
                let key = Self.key(type: 2, id: 3)(row), let missing = try? OperationID(bytes: missingBytes)
            else { continue }
            if bases[key] == nil { bases[key] = try baseRecords(session, key: key, generation: installed.generation) }
            guard let recorded = bases[key]?[missing] else { continue }
            let waiter = try OperationID(bytes: waiterBytes)
            _ = try session.query(
                "DELETE FROM dependency_waits WHERE operation_id = ? AND missing = ?", [.blob(waiterBytes), row[1]])
            let expected = try session.query(
                "SELECT digest FROM causal_edges WHERE operation_id = ? AND dependency = ?",
                [.blob(waiterBytes), row[1]]
            ).first?.first?.blob
            if let expected, expected != recorded.bytes,
                try markReview(session, waiter, reason: Self.dependencyDigestMismatch)
            {
                try enqueueBlocked(session, waiter, reason: Self.dependencyDigestMismatch)
            }
            if try session.query(
                "SELECT 1 FROM dependency_waits WHERE operation_id = ? LIMIT 1", [.blob(waiterBytes)]
            ).isEmpty {
                _ = try session.query("UPDATE operations SET ready = 1 WHERE operation_id = ?", [.blob(waiterBytes)])
                changed.append(waiter)
            }
        }
        try reproject(session, targetsOf: changed, installed: installed)
        for operation in changed where try dependencyState(session, operation, digest: nil, base: [:]) == .satisfied {
            try enqueueRelease(session, operation)
        }
    }
}
