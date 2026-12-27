// Core's own changes (R2 plan §3.3 step 3): every canonical change Core makes itself, whether through the owner CLI,
// v1, extraction, review, imports, retention, planning or scheduling, is a signed semantic operation under Core's own
// writer, decided in the same transaction as the domain write that caused it. Core's origin is never a roster member,
// so no device can submit work under it. Every start of Core is a new writer incarnation, so no dot is reused, even
// after a restore. The one canonical change without an operation is the owner removing a synced preference, which
// schema 1 cannot express: it travels as the preference's empty state.

import Foundation
import LisaCrypto
import LisaMerge
import LisaPorts
import LisaSQLite
import LisaSyncProtocol

/// One change Core makes itself, as a semantic operation of schema 1.
public struct CoreIntent: Hashable, Sendable {
    public let type: OperationType
    public let entity: EntityReference
    public let payload: CanonicalValue
    /// Fields whose current candidates the change supersedes. Core writes against everything current, so it observes
    /// every candidate of these fields.
    public let observing: [String]
    /// Operations the payload names, such as the terminals a reopen reverses or the additions a tag removal removes.
    public let references: [OperationID]

    public init(
        type: OperationType, entity: EntityReference, payload: CanonicalValue = .object([:]),
        observing: [String] = [], references: [OperationID] = []
    ) {
        self.type = type
        self.entity = entity
        self.payload = payload
        self.observing = observing
        self.references = references
    }
}

/// Core's decision on one of its own changes.
public struct CoreDecision: Hashable, Sendable {
    public let operation: OperationID
    public let digest: Digest256
    public let dot: Dot
    public let outcome: DecisionOutcome
}

/// Follow-up work a device's decision left for the application, in the order it was recorded.
public struct LedgerFollowUp: Hashable, Sendable {
    public let id: Int64
    public let payload: Data
    public let createdMilliseconds: Int64
}

/// One write transaction in which domain records change together with Core's decisions on its own changes. It is
/// valid only inside the ``CoreLedger/coreWrite(nowMilliseconds:_:)`` body that received it.
public struct CoreWriteContext {
    let ledger: CoreLedger
    let session: SQLiteSession
    /// The transaction's domain records. Writing here changes no canonical state: decide an intent for that.
    public let records: any RecordWriting
    public let nowMilliseconds: Int64

    /// The entity's canonical state, or nil when Core holds none. A deleted entity has no state (see `isDeleted`).
    public func state(of key: EntityKey) throws -> EntityState? {
        try ledger.entityRow(session, key)?.state
    }

    /// Whether a committed deletion removed the entity.
    public func isDeleted(_ key: EntityKey) throws -> Bool {
        try ledger.isTombstoned(session, key)
    }

    /// Writes and decides one of Core's own changes. Throws ``CoreLedgerError/coreWriteRefused(_:)`` when the change
    /// would be rejected or would take no effect, and ``CoreLedgerError/admissionClosed`` while admission is closed;
    /// the caller's transaction then rolls back, domain write included.
    @discardableResult
    public func decide(_ intent: CoreIntent) throws -> CoreDecision {
        try ledger.decideCore(session, records, intent, nowMilliseconds: nowMilliseconds)
    }

    /// Takes a synced preference's value out of the canonical state because the owner removed it at Core (R1 lets
    /// the owner delete preferences). Schema 1 has no verb that clears a preference, and a cleared preference is not
    /// a deleted item: its key can be set again. Paired devices receive the preference's empty state and drop the
    /// value. Its earlier states leave the change log, and the operations that set it keep only their identity,
    /// digest and decision (R2-SYNC-07). Returns false when the preference has no canonical value.
    @discardableResult
    public func removePreference(_ id: EntityReference) throws -> Bool {
        try ledger.removePreference(session, id, nowMilliseconds: nowMilliseconds)
    }
}

extension CoreLedger {
    /// Runs `body` in one short write transaction over the domain records and the ledger. Domain writes that change
    /// canonical state must be paired with a decided ``CoreIntent`` in the same body.
    @discardableResult
    public func coreWrite<T>(nowMilliseconds now: Int64, _ body: (CoreWriteContext) throws -> T) throws -> T {
        try storage.ledgerWrite { session, records in
            try body(CoreWriteContext(ledger: self, session: session, records: records, nowMilliseconds: now))
        }
    }

    /// Core's own writer origin. It is fixed for the dataset and never appears in a roster.
    public func coreOrigin() throws -> InstallationID {
        try storage.ledgerRead { session, _ in try coreWriter(session).origin }
    }

    // MARK: Follow-ups

    /// The oldest follow-ups not yet completed.
    public func pendingFollowUps(limit: Int = 256) throws -> [LedgerFollowUp] {
        try storage.ledgerRead { session, _ in
            try session.query(
                "SELECT id, payload, created_ms FROM ledger_followups ORDER BY id LIMIT ?",
                [.integer(Int64(max(limit, 0)))]
            ).map { row in
                guard let id = row[0].integer, let payload = row[1].blob, let created = row[2].integer else {
                    throw CoreLedgerError.corrupt("follow-up row")
                }
                return LedgerFollowUp(id: id, payload: payload, createdMilliseconds: created)
            }
        }
    }

    /// Marks every follow-up up to and including `id` done. Work is done at least once: a crash before this call
    /// leaves the follow-ups pending, so the work they describe must be safe to repeat.
    public func completeFollowUps(through id: Int64) throws {
        try storage.ledgerWrite { session, _ in
            try session.query("DELETE FROM ledger_followups WHERE id <= ?", [.integer(id)])
        }
    }

    // MARK: Writer

    /// Core's writer: its fixed origin, the current incarnation and the last sequence it used.
    func coreWriter(_ session: SQLiteSession) throws -> (
        origin: InstallationID, incarnation: IncarnationID, sequence: Int64
    ) {
        guard
            let row = try session.query(
                "SELECT origin, incarnation, sequence FROM ledger_core_writer WHERE singleton = 1"
            ).first
        else { throw CoreLedgerError.corrupt("Core's writer is not started") }
        guard let origin = row[0].blob, let incarnation = row[1].blob, let sequence = row[2].integer else {
            throw CoreLedgerError.corrupt("Core's writer row")
        }
        return (try InstallationID(bytes: origin), try IncarnationID(bytes: incarnation), sequence)
    }

    /// Starts a new writer incarnation, recording its predecessor and the last sequence that predecessor used. The
    /// first start also fixes Core's origin.
    func startCoreWriter(_ session: SQLiteSession, nowMilliseconds now: Int64) throws {
        let incarnation = IncarnationID.random()
        if let row = try session.query("SELECT incarnation, sequence FROM ledger_core_writer WHERE singleton = 1").first
        {
            guard let predecessor = row[0].blob, let last = row[1].integer else {
                throw CoreLedgerError.corrupt("Core's writer row")
            }
            try session.query(
                """
                UPDATE ledger_core_writer SET incarnation = ?, sequence = 0, predecessor = ?,
                    predecessor_last_sequence = ?, started_ms = ?
                WHERE singleton = 1
                """, [.blob(incarnation.bytes), .blob(predecessor), .integer(last), .integer(now)])
        } else {
            try session.query(
                """
                INSERT INTO ledger_core_writer (singleton, origin, incarnation, sequence, started_ms)
                VALUES (1, ?, ?, 0, ?)
                """, [.blob(InstallationID.random().bytes), .blob(incarnation.bytes), .integer(now)])
        }
    }

    // MARK: Deciding Core's own changes

    /// Builds, signs, reserves and decides one of Core's own changes inside the caller's transaction.
    func decideCore(
        _ session: SQLiteSession, _ records: any RecordWriting, _ intent: CoreIntent, nowMilliseconds now: Int64
    ) throws -> CoreDecision {
        let identity = try identity(session)
        guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
        guard intent.type.entity != .conflict, intent.type.entity != .planBlock else {
            throw CoreLedgerError.invalidRequest("Core writes \(intent.type.entity.rawValue) changes another way")
        }
        let writer = try coreWriter(session)
        let key = EntityKey(intent.type.entity, intent.entity)
        let state = try entityRow(session, key)?.state
        // Core decides its own change at once, against everything current, so its dependencies are all decided
        // already: they are informational and keep to the immediate-edge bound, creations first.
        var creations = [OperationID: Digest256]()
        for creation in state?.creations ?? [] { creations[creation.operation] = creation.digest }
        var named = [OperationID: Digest256]()
        for reference in intent.references {
            guard let recorded = try recorded(session, id: reference) else {
                throw CoreLedgerError.invalidRequest("a referenced operation is unknown")
            }
            named[reference] = recorded.identity.digest
        }
        var observed = [ObservedField]()
        var versions = [OperationID: Digest256]()
        for field in Set(intent.observing).sorted() {
            let candidates = state?.fields[field]?.candidates ?? []
            guard !candidates.isEmpty else { continue }
            observed.append(try ObservedField(field: field, versions: candidates.map(\.operation)))
            for candidate in candidates { versions[candidate.operation] = candidate.digest }
        }
        var dependencies = [DependencyReference]()
        for group in [creations, named, versions] {
            for (operation, digest) in group.sorted(by: { $0.key < $1.key })
            where !dependencies.contains(where: { $0.operation == operation }) {
                guard dependencies.count < limits.maximumImmediateDependencies else { break }
                dependencies.append(DependencyReference(operation: operation, digest: digest))
            }
        }
        let sequence = writer.sequence + 1
        let body: OperationBody
        do {
            body = try OperationBody(
                dataset: identity.dataset,
                dot: Dot(origin: writer.origin, incarnation: writer.incarnation, sequence: sequence),
                operationID: .random(), type: intent.type, entityID: intent.entity, payload: intent.payload,
                dependencies: dependencies, observed: observed, policyVersion: identity.policyVersion,
                auditMilliseconds: now, signerKeyID: try signerKeyID(session),
                recoveryHead: RecoveryHeadReference(epoch: identity.epoch, confirmation: identity.headConfirmation),
                limits: limits)
        } catch let error as ProtocolError {
            throw CoreLedgerError.coreWriteRefused("invalid_operation: \(error)")
        }
        let operation = try sign(body, session)
        let bytes = operation.canonicalBytes
        guard bytes.count <= limits.maximumOperationBytes else { throw CoreLedgerError.coreWriteRefused("oversized") }
        try session.query("UPDATE ledger_core_writer SET sequence = ? WHERE singleton = 1", [.integer(sequence)])
        try reserve(session, operation, bytes: bytes, nowMilliseconds: now)
        let result = try decision(session, records, operation, rejection: nil, projecting: false, nowMilliseconds: now)
        if let rejection = result.rejection { throw CoreLedgerError.coreWriteRefused(rejection.rawValue) }
        guard result.applied else { throw CoreLedgerError.coreWriteRefused("item_deleted") }
        return CoreDecision(
            operation: body.operationID, digest: body.digest, dot: body.dot, outcome: result.outcome)
    }

    // MARK: Removing a preference

    /// Clears a preference's canonical value at the next position. The preference's state becomes empty and travels
    /// as an ordinary entity record, not as a removal (which means leaving a scope's window): a replica's base for
    /// the preference then reaches past every earlier decision on it, so none of them is shown again.
    func removePreference(_ session: SQLiteSession, _ id: EntityReference, nowMilliseconds now: Int64) throws -> Bool {
        let identity = try identity(session)
        guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
        let key = EntityKey(.preference, id)
        guard let entity = try entityRow(session, key), entity.state?.exists == true else { return false }
        let revision = entity.revision + 1
        let empty = EntityState(key: key).canonical
        let position = try nextPosition(session)
        try appendChange(
            session, epoch: identity.epoch, position: position,
            content: .entity(type: .preference, id: id, revision: revision, state: empty), nowMilliseconds: now)
        let keyValues: [SQLiteValue] = [.text(key.type.rawValue), .text(key.id.rawValue)]
        try session.query(
            "UPDATE ledger_entities SET revision = ?, state = ?, position = ? WHERE entity_type = ? AND entity_id = ?",
            [.integer(revision), .blob(CanonicalJSON.encode(empty)), .integer(position)] + keyValues)
        // As for a deletion, the removed values leave the change log and the operations that set them keep no content.
        try session.query(
            "DELETE FROM ledger_changes WHERE entity_type = ? AND entity_id = ? AND kind = 'entity' AND position < ?",
            keyValues + [.integer(position)])
        try session.query(
            """
            UPDATE ledger_operations SET envelope = NULL
            WHERE target_type = ? AND target_id = ? AND state = 'decided'
            """, keyValues)
        try clearLegacyAnswers(session, showing: key)
        return true
    }
}
