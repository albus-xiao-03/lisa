// The decision (R2 plan §3.3 steps 3–4, §3.4): in one transaction, the decision record, the domain effect, conflicts,
// the change-log positions, the entity's canonical state and the signed receipt. A committed deletion leaves only
// minimal metadata at Core: the item's state, its earlier change records and the signed bytes of its decided
// operations are retired in the same transaction.

import Foundation
import LisaMerge
import LisaPorts
import LisaSQLite
import LisaSyncProtocol

/// A committed change to canonical state, projected into Core's domain records inside the deciding transaction.
public enum LedgerEffect: Hashable, Sendable {
    /// The entity's merged state after an accepted operation, with its state before (nil for a new entity) and the
    /// operation itself, whose payload carries facts the state does not keep, such as a planning action's reviewed
    /// placement.
    case entity(key: EntityKey, revision: Int64, state: EntityState, previous: EntityState?, operation: MergeOperation)
    /// The entity was deleted by a committed decision.
    case tombstone(key: EntityKey, deletion: OperationID)
}

/// Projects the committed effects of devices' operations into Core's domain records. It runs inside the deciding
/// transaction: a thrown error rolls the decision back, so the ledger and the domain records never disagree. Core's
/// own operations are never projected: the domain write that produced them is their projection.
public protocol CoreDomainEffects: Sendable {
    /// Whether Core can take the effect into its domain records. A refused effect is rejected with `invalid_value`
    /// before anything is applied.
    func admits(_ effect: LedgerEffect, origin: InstallationID, records: any RecordReading) -> Bool

    /// Applies an admitted effect of a device's operation and returns the follow-up work it leaves, as opaque
    /// payloads Core stores in the same transaction (see ``CoreLedger/pendingFollowUps(limit:)``).
    func apply(_ effect: LedgerEffect, origin: InstallationID, records: any RecordWriting, nowMilliseconds: Int64)
        throws -> [Data]
}

/// No domain projection: the ledger alone.
public struct NoDomainEffects: CoreDomainEffects {
    public init() {}

    public func admits(_ effect: LedgerEffect, origin: InstallationID, records: any RecordReading) -> Bool { true }

    public func apply(
        _ effect: LedgerEffect, origin: InstallationID, records: any RecordWriting, nowMilliseconds: Int64
    )
        throws -> [Data]
    { [] }
}

/// What deciding one operation produced.
struct LedgerDecisionResult {
    let receipt: Data
    let outcome: DecisionOutcome
    let rejection: LedgerRejection?
    /// Whether the operation changed canonical state.
    let applied: Bool
}

/// One entity's row in the ledger.
struct LedgerEntity {
    let revision: Int64
    let state: EntityState?
    let tombstoned: Bool
}

extension CoreLedger {
    /// Decides `operation`, which is reserved, with `rejection` or on its merits, and returns the signed receipt.
    func decide(
        _ session: SQLiteSession, _ records: any RecordWriting, _ operation: SignedOperation,
        rejection initial: LedgerRejection?, nowMilliseconds now: Int64
    ) throws -> Data {
        try decision(session, records, operation, rejection: initial, projecting: true, nowMilliseconds: now).receipt
    }

    /// Decides a reserved operation. With `projecting` off the effect changes canonical state only: Core's own
    /// operations come from a domain write that is already their projection.
    func decision(
        _ session: SQLiteSession, _ records: any RecordWriting, _ operation: SignedOperation,
        rejection initial: LedgerRejection?, projecting: Bool, nowMilliseconds now: Int64
    ) throws -> LedgerDecisionResult {
        let identity = try identity(session)
        let body = operation.body
        var rejection = initial
        var conflicts = [EntityReference]()
        var effect: LedgerEffect?
        var revision: Int64 = 0
        let merge = MergeOperation(body)
        let target = try route(session, merge)
        if rejection == nil {
            if let target {
                let entity = try entityRow(session, target)
                revision = (entity?.revision ?? 0) + 1
                if entity?.tombstoned == true {
                    // Deletion defeats stale and concurrent work: the operation joins the history without effect.
                } else if body.type.verb == .delete {
                    effect = .tombstone(key: target, deletion: body.operationID)
                } else {
                    let reduction = EntityReducer.reduce(
                        target, base: entity?.state, operations: [merge],
                        directory: OperationIndex(try directory(session, for: merge)))
                    if reduction.refused[merge.id] != nil {
                        rejection = .mergeRefused
                    } else if reduction.waiting[merge.id] != nil {
                        rejection = .unresolvedReference
                    } else if reduction.applied.contains(merge.id) {
                        if try !fitsOneBatch(target, revision: revision, state: reduction.state) {
                            rejection = .stateTooLarge
                        } else {
                            conflicts = reduction.state.conflicts
                                .filter { summary in summary.candidates.contains { $0.operation == merge.id } }
                                .map(\.reference)
                            effect = .entity(
                                key: target, revision: revision, state: reduction.state, previous: entity?.state,
                                operation: merge)
                        }
                    }
                }
            } else {
                rejection = .unknownTarget
            }
        }
        if projecting, let proposed = effect, !effects.admits(proposed, origin: body.dot.origin, records: records) {
            rejection = .invalidValue
            effect = nil
        }
        let outcome: DecisionOutcome =
            rejection != nil ? .rejected : conflicts.isEmpty ? .accepted : .acceptedWithConflict
        if outcome == .rejected { conflicts = [] }
        let position = try nextPosition(session)
        try appendChange(
            session, epoch: identity.epoch, position: position,
            content: .decision(
                operation: body.operationID, digest: body.digest, dot: body.dot, outcome: outcome,
                conflicts: conflicts),
            nowMilliseconds: now)
        let receipt = try sign(
            ReceiptBody(
                dataset: identity.dataset, epoch: identity.epoch, operationID: body.operationID,
                operationDigest: body.digest, outcome: outcome, position: LogPosition(position), conflicts: conflicts,
                rejection: rejection?.reason, issuedMilliseconds: now, signerKeyID: signerKeyID(session)),
            session
        ).canonicalBytes
        try session.query(
            """
            UPDATE ledger_operations SET state = 'decided', outcome = ?, reason = ?, epoch = ?, position = ?,
                receipt = ?, decided_ms = ?, target_type = ?, target_id = ?
            WHERE operation_id = ?
            """,
            [
                .text(outcome.rawValue), rejection.map { .text($0.rawValue) } ?? .null, .blob(identity.epoch.bytes),
                .integer(position), .blob(receipt), .integer(now), target.map { .text($0.type.rawValue) } ?? .null,
                target.map { .text($0.id.rawValue) } ?? .null, .blob(body.operationID.bytes),
            ])
        // A decided operation waits for nothing: a rejection can come before its waits were rechecked.
        try session.query("DELETE FROM ledger_waits WHERE operation_id = ?", [.blob(body.operationID.bytes)])
        if outcome != .rejected, let effect {
            try apply(
                effect, session, records, epoch: identity.epoch, revision: revision,
                origin: projecting ? body.dot.origin : nil, nowMilliseconds: now)
        }
        if let target, try isTombstoned(session, target) {
            // Work decided on a deleted item keeps no content at Core either, whatever its outcome (R2-DEC-10).
            try session.query(
                "UPDATE ledger_operations SET envelope = NULL WHERE operation_id = ?", [.blob(body.operationID.bytes)])
        }
        try releaseDependents(session, of: body.operationID, rejected: outcome == .rejected)
        return LedgerDecisionResult(
            receipt: receipt, outcome: outcome, rejection: rejection, applied: outcome != .rejected && effect != nil)
    }

    /// Whether the item's change record with `state` fits one batch on its own, at any position, so every device can
    /// always receive it (L32). Core refuses a change that would make it larger.
    func fitsOneBatch(_ key: EntityKey, revision: Int64, state: EntityState) throws -> Bool {
        let record = try ChangeRecord(
            position: LogPosition(CanonicalValue.maximumIntegerMagnitude),
            content: .entity(type: key.type, id: key.id, revision: revision, state: state.canonical))
        return record.canonicalBytes.count + 1 <= recordBudget
    }

    /// Whether a committed deletion removed the item.
    func isTombstoned(_ session: SQLiteSession, _ key: EntityKey) throws -> Bool {
        try !session.query(
            """
            SELECT 1 FROM ledger_entities
            WHERE entity_type = ? AND entity_id = ? AND tombstone_operation IS NOT NULL
            """, [.text(key.type.rawValue), .text(key.id.rawValue)]
        ).isEmpty
    }

    /// Writes an effect: its change record at the next position, the entity's row and, for a device's operation
    /// (`origin` set), the domain projection and the follow-ups it leaves.
    private func apply(
        _ effect: LedgerEffect, _ session: SQLiteSession, _ records: any RecordWriting, epoch: RecoveryEpoch,
        revision: Int64, origin: InstallationID?, nowMilliseconds now: Int64
    ) throws {
        let position = try nextPosition(session)
        switch effect {
        case .entity(let key, let revision, let state, _, _):
            let canonical = state.canonical
            try appendChange(
                session, epoch: epoch, position: position,
                content: .entity(type: key.type, id: key.id, revision: revision, state: canonical),
                nowMilliseconds: now)
            try session.query(
                """
                INSERT INTO ledger_entities (entity_type, entity_id, revision, state, position) VALUES (?, ?, ?, ?, ?)
                ON CONFLICT (entity_type, entity_id) DO UPDATE SET revision = excluded.revision,
                    state = excluded.state, position = excluded.position
                """,
                [
                    .text(key.type.rawValue), .text(key.id.rawValue), .integer(revision),
                    .blob(CanonicalJSON.encode(canonical)), .integer(position),
                ])
        case .tombstone(let key, let deletion):
            guard let digest = try recorded(session, id: deletion)?.identity.digest else {
                throw CoreLedgerError.corrupt("the deletion is not recorded")
            }
            try appendChange(
                session, epoch: epoch, position: position,
                content: .tombstone(type: key.type, id: key.id, deletion: deletion, deletionDigest: digest),
                nowMilliseconds: now)
            let keyValues: [SQLiteValue] = [.text(key.type.rawValue), .text(key.id.rawValue)]
            try session.query(
                """
                INSERT INTO ledger_entities (entity_type, entity_id, revision, state, tombstone_operation,
                    tombstone_digest, position) VALUES (?, ?, ?, NULL, ?, ?, ?)
                ON CONFLICT (entity_type, entity_id) DO UPDATE SET revision = excluded.revision, state = NULL,
                    tombstone_operation = excluded.tombstone_operation,
                    tombstone_digest = excluded.tombstone_digest, position = excluded.position
                """,
                keyValues + [.integer(revision), .blob(deletion.bytes), .blob(digest.bytes), .integer(position)])
            // Earlier states of the item leave the change log; replicas catching up meet the tombstone instead.
            try session.query(
                "DELETE FROM ledger_changes WHERE entity_type = ? AND entity_id = ? AND kind = 'entity' AND position < ?",
                keyValues + [.integer(position)])
            // Decided operations on the item keep their identity, digest and decision, not their signed content.
            try session.query(
                """
                UPDATE ledger_operations SET envelope = NULL
                WHERE target_type = ? AND target_id = ? AND state = 'decided'
                """, keyValues)
        }
        guard let origin else { return }
        for payload in try effects.apply(effect, origin: origin, records: records, nowMilliseconds: now) {
            try session.query(
                "INSERT INTO ledger_followups (payload, created_ms) VALUES (?, ?)", [.blob(payload), .integer(now)])
        }
    }

    func appendChange(
        _ session: SQLiteSession, epoch: RecoveryEpoch, position: Int64, content: ChangeRecord.Content,
        nowMilliseconds now: Int64
    ) throws {
        let record = try ChangeRecord(position: LogPosition(position), content: content)
        let kind: String
        var entity: EntityKey?
        switch content {
        case .entity(let type, let id, _, _):
            kind = "entity"
            entity = EntityKey(type, id)
        case .tombstone(let type, let id, _, _):
            kind = "tombstone"
            entity = EntityKey(type, id)
        case .removal(let type, let id):
            kind = "removal"
            entity = EntityKey(type, id)
        case .decision:
            kind = "decision"
        }
        try session.query(
            """
            INSERT INTO ledger_changes (position, epoch, kind, entity_type, entity_id, record, committed_ms)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            """,
            [
                .integer(position), .blob(epoch.bytes), .text(kind), entity.map { .text($0.type.rawValue) } ?? .null,
                entity.map { .text($0.id.rawValue) } ?? .null, .blob(record.canonicalBytes), .integer(now),
            ])
    }

    /// The entity an operation changes: its own target, or for a resolution the entity of a candidate it names.
    func route(_ session: SQLiteSession, _ merge: MergeOperation) throws -> EntityKey? {
        if let target = MergeRouting.target(of: merge) { return target }
        for candidate in MergeRouting.resolutionCandidates(of: merge) {
            if let row = try session.query(
                "SELECT target_type, target_id FROM ledger_operations WHERE operation_id = ? AND target_type IS NOT NULL",
                [.blob(candidate.bytes)]
            ).first, let type = row[0].text.flatMap(SyncEntityType.init(rawValue:)), let id = row[1].text {
                return EntityKey(type, try EntityReference(id))
            }
        }
        return nil
    }

    func entityRow(_ session: SQLiteSession, _ key: EntityKey) throws -> LedgerEntity? {
        guard
            let row = try session.query(
                "SELECT revision, state, tombstone_operation FROM ledger_entities WHERE entity_type = ? AND entity_id = ?",
                [.text(key.type.rawValue), .text(key.id.rawValue)]
            ).first
        else { return nil }
        let state = try row[1].blob.map {
            try EntityState(canonical: CanonicalJSON.decode($0, limits: Self.stateJSONLimits))
        }
        return LedgerEntity(revision: row[0].integer ?? 0, state: state, tombstoned: row[2].blob != nil)
    }

    /// What the reducer needs about the operations `merge` references: the operation itself while Core still holds
    /// its bytes, otherwise its identity and type.
    func directory(_ session: SQLiteSession, for merge: MergeOperation) throws -> [OperationID: ReferencedOperation] {
        var entries = [OperationID: ReferencedOperation]()
        for reference in MergeRouting.references(of: merge) {
            guard
                let row = try session.query(
                    """
                    SELECT digest, entity_type, verb, target_type, target_id, envelope FROM ledger_operations
                    WHERE operation_id = ? AND (outcome IS NULL OR outcome != 'rejected')
                    """, [.blob(reference.bytes)]
                ).first, let digest = row[0].blob,
                let entity = row[1].text.flatMap(SyncEntityType.init(rawValue:)),
                let verb = row[2].text.flatMap(SyncVerb.init(rawValue:))
            else { continue }
            var target: EntityKey?
            if let type = row[3].text.flatMap(SyncEntityType.init(rawValue:)), let id = row[4].text {
                target = EntityKey(type, try EntityReference(id))
            }
            if let envelope = row[5].blob {
                let operation = try SignedOperation(canonicalBytes: envelope, limits: limits.operationJSON)
                entries[reference] = ReferencedOperation(MergeOperation(operation.body), target: target)
            } else {
                entries[reference] = ReferencedOperation(
                    digest: try Digest256(bytes: digest), type: OperationType(entity, verb), target: target)
            }
        }
        return entries
    }

    /// Bounds for decoding stored entity states: Core wrote them, but a damaged file must not exhaust memory.
    static let stateJSONLimits = CanonicalJSONLimits(
        maximumBytes: 16 * 1024 * 1024, maximumDepth: 32, maximumStringBytes: 1024 * 1024,
        maximumArrayElements: 100_000, maximumObjectFields: 100_000)
}
