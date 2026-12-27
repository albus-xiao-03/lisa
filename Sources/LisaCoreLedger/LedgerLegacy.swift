// Core's conversion of frozen v1 requests (R2 plan §5.2, O-4): one converter for live v1 and authorized imports, so
// no v1 request bypasses admission. A request is a parent, keyed by its caller's scope and request ID and recorded
// with its frozen fingerprint; a different request under the same key is refused. Its changes are legacy children:
// deterministic bodies under the dataset's legacy origin, each decided by the code that decides members' work, with
// a signed legacy decision that binds its resolution, and projected for the legacy device as actor. The parent's
// progress, each child's decision and its effect commit together, children in order, each naming its predecessor.
// v1's answer is recorded with the parent, with the items it shows: a committed deletion of one of them clears the
// answer's body and keeps its status, so a retry is still answered without converting the request again.

import Foundation
import LisaMerge
import LisaPorts
import LisaSQLite
import LisaSyncProtocol

/// How far Core got with one frozen v1 request.
public enum LegacyParentState: Hashable, Sendable {
    /// Some children are decided; the conversion continues in a later transaction.
    case converting
    /// Every child is decided; v1's answer is not yet recorded.
    case converted
    /// Every child is decided and v1's answer is recorded: its status, and its body unless a committed deletion of
    /// an item it shows cleared it.
    case answered(status: Int, body: Data?)
}

/// A frozen v1 request as Core recorded it.
public struct LegacyParentRecord: Hashable, Sendable {
    public let key: LegacyParentKey
    /// The digest that names the request within the dataset; its children name it.
    public let digest: Digest256
    /// The request's frozen fingerprint.
    public let fingerprint: String
    /// The frozen route's discriminator.
    public let route: String
    public let state: LegacyParentState
    /// How many of its children are decided.
    public let children: Int64
}

/// One change the converter derives from a frozen v1 request.
public struct LegacyChild: Hashable, Sendable {
    public let type: OperationType
    public let entity: EntityReference
    /// What the request determines: the child's own payload.
    public let payload: CanonicalValue
    /// What the present state or the decision time determines, which Core's decision binds (see
    /// ``LegacyChildBody/resolvableMembers``).
    public let resolved: CanonicalValue
    /// Fields whose current versions the child supersedes. It observes every current version of each, and is
    /// refused when one of them is conflicted, since a v1 client never sees a conflict. A planning action observes
    /// `intent`: the register of its work for its date, occurrence and part.
    public let observing: [String]
    /// The revision of the record that the request expected, when it named one.
    public let precondition: Int64?

    public init(
        type: OperationType, entity: EntityReference, payload: CanonicalValue = .object([:]),
        resolved: CanonicalValue = .object([:]), observing: [String] = [], precondition: Int64? = nil
    ) {
        self.type = type
        self.entity = entity
        self.payload = payload
        self.resolved = resolved
        self.observing = observing
        self.precondition = precondition
    }
}

/// Core's decision on one legacy child.
public struct LegacyChildDecision: Hashable, Sendable {
    public let operation: OperationID
    public let digest: Digest256
    public let dot: Dot
    public let outcome: DecisionOutcome
}

/// One write transaction for one frozen v1 request. It is valid only inside the
/// ``CoreLedger/legacyWrite(_:actor:nowMilliseconds:_:)`` body that received it; when that body throws, nothing it
/// did is kept. A refused child ends the transaction: every later call throws the refusal again, and so does
/// `legacyWrite` when the body returns, so a refusal the body catches cannot keep part of a child.
public struct LegacyWriteContext {
    let ledger: CoreLedger
    let session: SQLiteSession
    let progress: LegacyWriteProgress
    public let key: LegacyParentKey
    /// The digest that names the request within the dataset.
    public let digest: Digest256
    /// Whose request it is: its children's effects are projected for this actor.
    public let actor: LedgerActor
    /// The transaction's domain records.
    public let records: any RecordWriting
    public let nowMilliseconds: Int64

    /// The entity's canonical state, or nil when Core holds none. A deleted entity has no state (see `isDeleted`).
    public func state(of key: EntityKey) throws -> EntityState? {
        try step { try ledger.entityRow(session, key)?.state }
    }

    /// Whether a committed deletion removed the entity.
    public func isDeleted(_ key: EntityKey) throws -> Bool {
        try step { try ledger.isTombstoned(session, key) }
    }

    /// The request as Core recorded it, or nil before its conversion began.
    public func parent() throws -> LegacyParentRecord? {
        try step { try ledger.legacyParentRow(session, digest).map { $0.record(key) } }
    }

    /// Records the request's fingerprint and route: its conversion begins.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` for a recorded request, a fingerprint that is not 64
    ///   lower-case hexadecimal digits or a route that is not a lower-case ASCII key.
    public func begin(fingerprint: String, route: String) throws {
        try step {
            try ledger.beginLegacy(
                session, key, digest: digest, fingerprint: fingerprint, route: route, nowMilliseconds: nowMilliseconds)
        }
    }

    /// Decides the request's next child and projects its effect. Throws ``CoreLedgerError/coreWriteRefused(_:)``
    /// when the child would be rejected, would take no effect or would conflict, or sets a conflicted field
    /// (`conflicted`). Any failure ends the transaction, which then keeps nothing: to keep the children before a
    /// refused one, convert them again in a new transaction, where they take the same identities and bytes.
    @discardableResult
    public func decide(_ child: LegacyChild) throws -> LegacyChildDecision {
        try step {
            do {
                return try ledger.decideLegacy(
                    session, records, digest, child, actor: actor, nowMilliseconds: nowMilliseconds)
            } catch {
                progress.failure = error
                throw error
            }
        }
    }

    /// Records the follow-up work a change leaves that the converter writes to Core's records itself, because schema 1
    /// cannot carry it (a task's confirmation): durably with the transaction, as the projection's follow-ups are (see
    /// ``CoreLedger/pendingFollowUps(limit:)``).
    public func followUp(_ payload: Data) throws {
        try step {
            _ = try session.query(
                "INSERT INTO ledger_followups (payload, created_ms) VALUES (?, ?)",
                [.blob(payload), .integer(nowMilliseconds)])
        }
    }

    /// Records that every child of the request is decided.
    public func finish() throws {
        try step { try ledger.finishLegacy(session, digest, nowMilliseconds: nowMilliseconds) }
    }

    /// Withdraws the request's record: an attempt that decided no child and will not finish, so that a retry converts
    /// the request again.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` for a request that is converted or answered, or that decided a
    ///   child.
    public func abandon() throws {
        try step { try ledger.abandonLegacy(session, digest) }
    }

    /// Records v1's answer to a converted request, with the items its body shows. A body that shows a deleted item
    /// is not kept: only its status is.
    public func answer(status: Int, body: Data, showing: [EntityKey]) throws {
        try step {
            try ledger.answerLegacy(
                session, digest, status: status, body: body, showing: showing, nowMilliseconds: nowMilliseconds)
        }
    }

    /// Runs one call, unless a child's decision already failed in this transaction.
    private func step<T>(_ body: () throws -> T) throws -> T {
        if let failure = progress.failure { throw failure }
        return try body()
    }
}

/// The first failure of a child's decision in one legacy write transaction. A failed decision may have written part
/// of the child, so the transaction must not commit.
final class LegacyWriteProgress {
    var failure: (any Error)?
}

/// A parent's row.
struct LegacyParentRow {
    let scope: String
    let requestID: String
    let fingerprint: String
    let route: String
    let state: LegacyParentState
    let children: Int64
    /// The last decided child, which the next names as its predecessor.
    let last: DependencyReference?
    let digest: Digest256

    func record(_ key: LegacyParentKey) -> LegacyParentRecord {
        LegacyParentRecord(
            key: key, digest: digest, fingerprint: fingerprint, route: route, state: state, children: children)
    }
}

extension CoreLedger {
    /// Runs `body` in one short write transaction for the frozen v1 request `key` of `actor`, over the domain
    /// records and the ledger.
    ///
    /// - Throws: ``CoreLedgerError/recoveryHeld`` while a restore holds the ledger and
    ///   ``CoreLedgerError/admissionClosed`` while admission is closed, before `body` runs; otherwise what `body`
    ///   throws, or the failure of a child's decision that `body` caught: the transaction then keeps nothing.
    @discardableResult
    public func legacyWrite<T>(
        _ key: LegacyParentKey, actor: LedgerActor, nowMilliseconds now: Int64, _ body: (LegacyWriteContext) throws -> T
    ) throws -> T {
        try storage.ledgerWrite { session, records in
            try requireNotHeld(session)
            let identity = try identity(session)
            guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
            let context = LegacyWriteContext(
                ledger: self, session: session, progress: LegacyWriteProgress(), key: key,
                digest: key.digest(dataset: identity.dataset), actor: actor, records: records, nowMilliseconds: now)
            let result = try body(context)
            if let failure = context.progress.failure { throw failure }
            return result
        }
    }

    /// The frozen v1 request `key` as Core recorded it, or nil. A read: it works while admission is closed.
    public func legacyParent(_ key: LegacyParentKey) throws -> LegacyParentRecord? {
        try storage.ledgerRead { session, _ in
            try legacyParentRow(session, key.digest(dataset: identity(session).dataset)).map { $0.record(key) }
        }
    }

    /// The dataset's legacy origin: the origin of every legacy child, never a roster member.
    public func legacyOrigin() throws -> InstallationID {
        try storage.ledgerRead { session, _ in LegacyDerivation.origin(dataset: try identity(session).dataset) }
    }

    // MARK: Parents

    func legacyParentRow(_ session: SQLiteSession, _ digest: Digest256) throws -> LegacyParentRow? {
        guard
            let row = try session.query(
                """
                SELECT scope, request_id, fingerprint, route, state, children, last_operation, last_digest, status,
                    response
                FROM ledger_legacy_parents WHERE parent = ?
                """, [.blob(digest.bytes)]
            ).first
        else { return nil }
        guard let scope = row[0].text, let requestID = row[1].text, let fingerprint = row[2].text,
            let route = row[3].text, let stateText = row[4].text, let children = row[5].integer
        else { throw CoreLedgerError.corrupt("a legacy request's row") }
        let state: LegacyParentState
        switch (stateText, row[8].integer) {
        case ("converting", nil): state = .converting
        case ("converted", nil): state = .converted
        case ("answered", let status?): state = .answered(status: Int(status), body: row[9].blob)
        default: throw CoreLedgerError.corrupt("a legacy request's state")
        }
        var last: DependencyReference?
        if let operation = row[6].blob, let digest = row[7].blob {
            last = DependencyReference(
                operation: try OperationID(bytes: operation), digest: try Digest256(bytes: digest))
        }
        return LegacyParentRow(
            scope: scope, requestID: requestID, fingerprint: fingerprint, route: route, state: state,
            children: children, last: last, digest: digest)
    }

    func beginLegacy(
        _ session: SQLiteSession, _ key: LegacyParentKey, digest: Digest256, fingerprint: String, route: String,
        nowMilliseconds now: Int64
    ) throws {
        let hex = Array(fingerprint.utf8)
        guard hex.count == 64, hex.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }) else {
            throw CoreLedgerError.invalidRequest("a request fingerprint is 64 lower-case hexadecimal digits")
        }
        guard CanonicalJSON.isValidKey(route) else {
            throw CoreLedgerError.invalidRequest("a route is a lower-case ASCII key")
        }
        guard try legacyParentRow(session, digest) == nil else {
            throw CoreLedgerError.invalidRequest("the request is already recorded")
        }
        try session.query(
            """
            INSERT INTO ledger_legacy_parents (parent, scope, request_id, fingerprint, route, state, children,
                created_ms, updated_ms)
            VALUES (?, ?, ?, ?, ?, 'converting', 0, ?, ?)
            """,
            [
                .blob(digest.bytes), .text(key.scope), .text(key.requestID), .text(fingerprint), .text(route),
                .integer(now), .integer(now),
            ])
    }

    func finishLegacy(_ session: SQLiteSession, _ digest: Digest256, nowMilliseconds now: Int64) throws {
        guard let parent = try legacyParentRow(session, digest), parent.state == .converting else {
            throw CoreLedgerError.invalidRequest("the request is not being converted")
        }
        try session.query(
            "UPDATE ledger_legacy_parents SET state = 'converted', updated_ms = ? WHERE parent = ?",
            [.integer(now), .blob(digest.bytes)])
    }

    func abandonLegacy(_ session: SQLiteSession, _ digest: Digest256) throws {
        guard let parent = try legacyParentRow(session, digest), parent.state == .converting, parent.children == 0
        else { throw CoreLedgerError.invalidRequest("only a request being converted without children is withdrawn") }
        try session.query("DELETE FROM ledger_legacy_parents WHERE parent = ?", [.blob(digest.bytes)])
    }

    func answerLegacy(
        _ session: SQLiteSession, _ digest: Digest256, status: Int, body: Data, showing: [EntityKey],
        nowMilliseconds now: Int64
    ) throws {
        guard let parent = try legacyParentRow(session, digest), parent.state == .converted else {
            throw CoreLedgerError.invalidRequest("the request is not converted, or already answered")
        }
        guard (100...599).contains(status) else { throw CoreLedgerError.invalidRequest("an HTTP status is 100–599") }
        let shown = Set(showing)
        var deleted = false
        for key in shown {
            if try isTombstoned(session, key) { deleted = true }
        }
        try session.query(
            """
            UPDATE ledger_legacy_parents SET state = 'answered', status = ?, response = ?, updated_ms = ?
            WHERE parent = ?
            """, [.integer(Int64(status)), deleted ? .null : .blob(body), .integer(now), .blob(digest.bytes)])
        guard !deleted else { return }
        for key in shown.sorted(by: { ($0.type.rawValue, $0.id) < ($1.type.rawValue, $1.id) }) {
            try session.query(
                "INSERT INTO ledger_legacy_replies (parent, entity_type, entity_id) VALUES (?, ?, ?)",
                [.blob(digest.bytes), .text(key.type.rawValue), .text(key.id.rawValue)])
        }
    }

    /// Clears the bodies of the stored v1 answers that show `key`, after a committed deletion of the item or the
    /// owner's removal of its synced value. Their status stays, so a retry is still answered without converting the
    /// request again, from what Core then holds (plan §5.2, "After invalidation").
    func clearLegacyAnswers(_ session: SQLiteSession, showing key: EntityKey) throws {
        let keyValues: [SQLiteValue] = [.text(key.type.rawValue), .text(key.id.rawValue)]
        try session.query(
            """
            UPDATE ledger_legacy_parents SET response = NULL
            WHERE parent IN (SELECT parent FROM ledger_legacy_replies WHERE entity_type = ? AND entity_id = ?)
            """, keyValues)
        try session.query(
            """
            DELETE FROM ledger_legacy_replies
            WHERE parent IN (SELECT parent FROM ledger_legacy_replies WHERE entity_type = ? AND entity_id = ?)
            """, keyValues)
    }

    // MARK: Children

    /// Builds, reserves and decides a parent's next child inside the caller's transaction, and records the parent's
    /// progress with the decision.
    func decideLegacy(
        _ session: SQLiteSession, _ records: any RecordWriting, _ digest: Digest256, _ child: LegacyChild,
        actor: LedgerActor, nowMilliseconds now: Int64
    ) throws -> LegacyChildDecision {
        let identity = try identity(session)
        guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
        try requireNotHeld(session)
        guard let parent = try legacyParentRow(session, digest), parent.state == .converting else {
            throw CoreLedgerError.invalidRequest("the request is not being converted")
        }
        var observed = [ObservedField]()
        if child.type.entity != .planBlock {
            let state = try entityRow(session, EntityKey(child.type.entity, child.entity))?.state
            observed = try Self.observedVersions(child.observing) { state?.fields[$0] }
        }
        let body: LegacyChildBody
        let resolution: LegacyResolution
        let merge: MergeOperation
        do {
            body = try LegacyChildBody(
                dataset: identity.dataset, parent: digest, route: parent.route, ordinal: parent.children + 1,
                type: child.type, entityID: child.entity, payload: child.payload, predecessor: parent.last,
                precondition: child.precondition, limits: limits)
            if child.type.entity == .planBlock {
                // A planning action belongs to its work, and only its payload with the resolution names the register
                // it writes there.
                let view = try MergeOperation(legacyChild: body, resolution: LegacyResolution(payload: child.resolved))
                if let target = MergeRouting.target(of: view), let key = MergeRouting.planKey(of: view) {
                    let work = try entityRow(session, target)?.state
                    observed = try Self.observedVersions(child.observing) {
                        $0 == MergeSchema.intentField ? work?.plans[key] : nil
                    }
                }
            }
            resolution = try LegacyResolution(observed: observed, payload: child.resolved)
            merge = try MergeOperation(legacyChild: body, resolution: resolution)
        } catch let error as ProtocolError {
            throw CoreLedgerError.coreWriteRefused("invalid_operation: \(error)")
        }
        let bytes = body.canonicalBytes
        guard bytes.count <= limits.maximumOperationBytes else { throw CoreLedgerError.coreWriteRefused("oversized") }
        if try recorded(session, dot: body.dot) != nil {
            // A child is decided only with its parent's progress, so a recorded dot past that progress is damage.
            throw CoreLedgerError.corrupt("a legacy child is recorded beyond its request's progress")
        }
        // A member's operation can hold the derived identity only if it was made to squat on it.
        guard try recorded(session, id: body.operationID) == nil else {
            throw CoreLedgerError.coreWriteRefused("identity_conflict")
        }
        let target = MergeRouting.target(of: merge)
        try session.query(
            """
            INSERT INTO ledger_operations (operation_id, digest, origin, incarnation, sequence, signer_key_id,
                entity_type, entity_id, verb, target_type, target_id, envelope, state, received_ms)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'waiting', ?)
            """,
            [
                .blob(body.operationID.bytes), .blob(body.digest.bytes), .blob(body.dot.origin.bytes),
                .blob(body.dot.incarnation.bytes), .integer(body.dot.sequence), .text(try signerKeyID(session).hex),
                .text(body.type.entity.rawValue), .text(body.entityID.rawValue), .text(body.type.verb.rawValue),
                target.map { .text($0.type.rawValue) } ?? .null, target.map { .text($0.id.rawValue) } ?? .null,
                .blob(bytes), .integer(now),
            ])
        let result = try decision(
            session, records,
            DecisionSubject(
                operationID: body.operationID, digest: body.digest, dot: body.dot, merge: merge, actor: actor,
                resolution: resolution),
            rejection: nil, nowMilliseconds: now)
        if let rejection = result.rejection { throw CoreLedgerError.coreWriteRefused(rejection.rawValue) }
        guard result.applied else { throw CoreLedgerError.coreWriteRefused("item_deleted") }
        guard result.outcome == .accepted else { throw CoreLedgerError.coreWriteRefused("conflicted") }
        try session.query(
            """
            UPDATE ledger_legacy_parents SET children = ?, last_operation = ?, last_digest = ?, updated_ms = ?
            WHERE parent = ?
            """,
            [
                .integer(body.dot.sequence), .blob(body.operationID.bytes), .blob(body.digest.bytes), .integer(now),
                .blob(digest.bytes),
            ])
        return LegacyChildDecision(
            operation: body.operationID, digest: body.digest, dot: body.dot, outcome: result.outcome)
    }

    /// Every current version of each observed register, by field. A register with more than one is refused as
    /// conflicted (`conflicted`), since a v1 client never sees a conflict.
    static func observedVersions(_ fields: [String], in register: (String) -> FieldRegister?) throws
        -> [ObservedField]
    {
        var observed = [ObservedField]()
        for field in Set(fields).sorted() {
            let candidates = register(field)?.candidates ?? []
            guard candidates.count <= 1 else { throw CoreLedgerError.coreWriteRefused("conflicted") }
            guard !candidates.isEmpty else { continue }
            observed.append(try ObservedField(field: field, versions: candidates.map(\.operation)))
        }
        return observed
    }

    /// The effective operation of a decided legacy child, from its stored body and its decision.
    func legacyMerge(envelope: Data, decision: Data) throws -> MergeOperation {
        let child = try LegacyChildBody(canonicalBytes: envelope, limits: limits.operationJSON)
        let decided = try SignedLegacyDecision(canonicalBytes: decision, limits: limits.controlJSON).body
        guard decided.operationID == child.operationID, decided.childDigest.matches(child.digest) else {
            throw CoreLedgerError.corrupt("a legacy decision names another child")
        }
        return try MergeOperation(legacyChild: child, resolution: decided.resolution)
    }
}
