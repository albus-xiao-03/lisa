// Admission (R2 plan §3.2, §3.3 steps 3–4): authenticate the requester, record writer links, check identity before
// reserving anything, verify the origin's authority (and recheck it whenever work is evaluated again), bound old
// writer incarnations by their successors' links, wait for causal dependencies with a signed non-final report,
// detect cycles and release dependents in bounded passes.

import Foundation
import LisaCrypto
import LisaMerge
import LisaPorts
import LisaSQLite
import LisaSyncProtocol
import LisaTrust

/// Why Core rejected an operation, as a stable code with a safe remedy.
enum LedgerRejection: String {
    case revokedOrigin = "revoked_origin"
    case writerFork = "writer_fork"
    case unknownLineage = "unknown_lineage"
    case futurePolicy = "unknown_policy"
    case dependencyDigestMismatch = "dependency_digest_mismatch"
    case rejectedDependency = "rejected_dependency"
    case dependencyCycle = "dependency_cycle"
    case unknownTarget = "unknown_target"
    case mergeRefused = "merge_refused"
    case unresolvedReference = "unresolved_reference"
    case stateTooLarge = "state_too_large"
    case invalidValue = "invalid_value"

    var reason: RejectionReason {
        let remedy =
            switch self {
            case .revokedOrigin: "The device that made this change is no longer paired. Review it and save it again."
            case .writerFork: "This change continues a history its device had already closed. Review it."
            case .unknownLineage: "This change was made against another copy of the data. Review it."
            case .futurePolicy: "This change needs a newer policy than Lisa Core has. Review it."
            case .dependencyDigestMismatch, .rejectedDependency:
                "A change this one builds on was not accepted. Review it and save it again."
            case .dependencyCycle: "This change and another depend on each other. Review both."
            case .unknownTarget: "The item this change refers to is unknown. Review it."
            case .mergeRefused, .unresolvedReference: "This change cannot be applied as written. Review it."
            case .stateTooLarge: "This change would make the item too large to sync. Shorten it or split the item."
            case .invalidValue: "Lisa Core cannot use a value in this change. Review it."
            }
        // Both values are fixed in source and valid; a failure here is a programming error.
        return try! RejectionReason(code: rawValue, remedy: remedy)
    }
}

/// How an operation's signature relates to the roster.
enum OriginAuthority {
    case authorized
    /// Genuinely signed under a revoked installation's key history.
    case revoked
    /// Not verifiable as any member's work: forged, unknown key or not a member.
    case unverifiable
}

/// A recorded operation's identity and state.
struct RecordedOperation {
    let identity: RecordedIdentity
    let decided: Bool
    let outcome: DecisionOutcome?
    let receipt: Data?
    let envelope: Data?
}

extension CoreLedger {
    // MARK: Submission

    /// Submits writer links, then operations in order, for an authenticated requester: an active member submitting
    /// its own work or relaying another member's original signed bytes. Returns one reply per operation. Throws
    /// when the requester is not an active member, admission is closed or the batch exceeds its bounds.
    public func submit(
        links: [Data], operations: [Data], from requester: InstallationID, nowMilliseconds now: Int64
    ) throws -> [LedgerReply] {
        guard operations.count <= limits.maximumBatchOperations, links.count <= limits.maximumBatchOperations else {
            throw CoreLedgerError.limitExceeded("at most \(limits.maximumBatchOperations) operations and links")
        }
        guard (links + operations).reduce(0, { $0 + $1.count }) <= limits.maximumBatchBytes else {
            throw CoreLedgerError.limitExceeded("at most \(limits.maximumBatchBytes) bytes per batch")
        }
        try storage.ledgerRead { session, _ in
            guard try identity(session).admissionOpen else { throw CoreLedgerError.admissionClosed }
            _ = try requireMember(session, requester)
        }
        for link in links { try recordLink(link, requester: requester, nowMilliseconds: now) }
        var replies = [LedgerReply]()
        for bytes in operations {
            replies.append(try admit(bytes, requester: requester, nowMilliseconds: now))
        }
        _ = try releasePending(nowMilliseconds: now)
        return replies
    }

    /// Stores a writer link signed with its installation's current key. Links are kept per installation, so no
    /// member can claim another installation's incarnation. A different link for a known writer is divergent reuse:
    /// the first link stays and a redacted security event is recorded.
    func recordLink(_ bytes: Data, requester: InstallationID, nowMilliseconds now: Int64) throws {
        guard let link = try? SignedMessage<WriterLink>(canonicalBytes: bytes, limits: limits.controlJSON) else {
            return
        }
        try storage.ledgerWrite { session, _ in
            let body = link.body
            let observed = try Digest256(bytes: Digests.sha256(bytes))
            if let existing = try session.query(
                "SELECT link FROM ledger_writer_links WHERE origin = ? AND incarnation = ?",
                [.blob(body.installation.bytes), .blob(body.incarnation.bytes)]
            ).first?[0].blob {
                if existing != bytes {
                    try securityEvent(
                        session, kind: "writer_link_conflict", principal: requester,
                        recorded: try Digest256(bytes: Digests.sha256(existing)), observed: observed,
                        nowMilliseconds: now)
                }
                return
            }
            do {
                _ = try MemberAuthorization.writerLink(link, trust: currentTrust(session))
            } catch {
                try securityEvent(
                    session, kind: "writer_link_refused", principal: requester, observed: observed,
                    nowMilliseconds: now)
                return
            }
            if let predecessor = body.predecessor, let last = body.predecessorLastSequence,
                try !session.query(
                    """
                    SELECT 1 FROM ledger_operations
                    WHERE origin = ? AND incarnation = ? AND sequence > ? AND outcome IN ('accepted', 'accepted_with_conflict')
                    """, [.blob(body.installation.bytes), .blob(predecessor.bytes), .integer(last)]
                ).isEmpty
            {
                // The link closes a history Core already applied beyond: keep the link and report the fork.
                try securityEvent(
                    session, kind: "writer_fork", principal: requester, observed: observed, nowMilliseconds: now)
            }
            try session.query(
                """
                INSERT INTO ledger_writer_links (incarnation, origin, predecessor, predecessor_last_sequence, link,
                    received_ms) VALUES (?, ?, ?, ?, ?, ?)
                """,
                [
                    .blob(body.incarnation.bytes), .blob(body.installation.bytes),
                    body.predecessor.map { .blob($0.bytes) } ?? .null,
                    body.predecessorLastSequence.map { .integer($0) } ?? .null, .blob(bytes), .integer(now),
                ])
        }
    }

    /// Admits one operation in its own transaction.
    func admit(_ bytes: Data, requester: InstallationID, nowMilliseconds now: Int64) throws -> LedgerReply {
        guard bytes.count <= limits.maximumOperationBytes else { return .deferred("oversized") }
        let operation: SignedOperation
        do {
            operation = try SignedOperation(canonicalBytes: bytes, limits: limits.operationJSON)
        } catch {
            return .deferred("malformed")
        }
        return try storage.ledgerWrite { session, records in
            let identity = try identity(session)
            guard identity.admissionOpen else { throw CoreLedgerError.admissionClosed }
            let body = operation.body
            guard body.dataset == identity.dataset else { return .deferred("wrong_dataset") }
            let byID = try recorded(session, id: body.operationID)
            let byDot = try recorded(session, dot: body.dot)
            do {
                if try ReplayIdentity.classify(
                    RecordedIdentity(body), recordedByID: byID?.identity, recordedByDot: byDot?.identity) == .duplicate
                {
                    return try evaluateRecorded(session, records, body.operationID, nowMilliseconds: now)
                }
            } catch {
                try securityEvent(
                    session, kind: "identity_conflict", principal: requester, operation: body.operationID,
                    recorded: (byID ?? byDot)?.identity.digest, observed: body.digest, nowMilliseconds: now)
                return .deferred("identity_conflict")
            }
            let trust = try currentTrust(session)
            switch authority(of: operation, trust: trust) {
            case .unverifiable:
                // A forged or unauthorized operation reserves nothing, so it cannot poison a legitimate identity.
                try securityEvent(
                    session, kind: "unauthorized_operation", principal: requester, operation: body.operationID,
                    observed: body.digest, nowMilliseconds: now)
                return .deferred("unauthorized")
            case .revoked:
                try reserve(session, operation, bytes: bytes, nowMilliseconds: now)
                return .receipt(
                    try decide(session, records, operation, rejection: .revokedOrigin, nowMilliseconds: now))
            case .authorized:
                break
            }
            guard try hasWriterLink(session, body.dot) else { return .deferred("missing_writer_link") }
            guard try undecidedCount(session) < settings.maximumWaiting else { return .deferred("throttled") }
            try reserve(session, operation, bytes: bytes, nowMilliseconds: now)
            let reply = try evaluate(session, records, operation, trust: trust, nowMilliseconds: now)
            _ = try releaseReady(session, records, limit: settings.releasePerTransaction, nowMilliseconds: now)
            return reply
        }
    }

    // MARK: Evaluation

    /// Whether the operation is a member's genuine work, revoked work or neither. Revocation applies whatever time
    /// the operation claims.
    func authority(of operation: SignedOperation, trust: VerifiedTrust) -> OriginAuthority {
        do {
            _ = try MemberAuthorization.operation(operation, trust: trust)
            return .authorized
        } catch let error as ProtocolError where error.code == .revoked {
            let body = operation.body
            guard let member = trust.body.member(body.dot.origin),
                let validity = member.signingKeys.first(where: { $0.keyID == body.signerKeyID }),
                (try? operation.verify(with: validity.key)) != nil
            else { return .unverifiable }
            return .revoked
        } catch {
            return .unverifiable
        }
    }

    /// Decides a reserved operation whose dependencies are all decided, or keeps it waiting with a signed wait.
    /// Authority is checked again here, so work released after a revocation is rejected.
    func evaluate(
        _ session: SQLiteSession, _ records: any RecordWriting, _ operation: SignedOperation, trust: VerifiedTrust,
        nowMilliseconds now: Int64
    ) throws -> LedgerReply {
        let body = operation.body
        let identity = try identity(session)
        func reject(_ rejection: LedgerRejection) throws -> LedgerReply {
            .receipt(try decide(session, records, operation, rejection: rejection, nowMilliseconds: now))
        }
        switch authority(of: operation, trust: trust) {
        case .authorized: break
        case .revoked, .unverifiable: return try reject(.revokedOrigin)
        }
        if let bound = try session.query(
            "SELECT MIN(predecessor_last_sequence) FROM ledger_writer_links WHERE origin = ? AND predecessor = ?",
            [.blob(body.dot.origin.bytes), .blob(body.dot.incarnation.bytes)]
        ).first?[0].integer, body.dot.sequence > bound {
            return try reject(.writerFork)
        }
        guard
            try !session.query("SELECT 1 FROM ledger_epochs WHERE epoch = ?", [.blob(body.recoveryHead.epoch.bytes)])
                .isEmpty
        else { return try reject(.unknownLineage) }
        guard body.policyVersion <= identity.policyVersion else { return try reject(.futurePolicy) }
        var required = [OperationID: Digest256?]()
        for dependency in body.dependencies { required[dependency.operation] = dependency.digest }
        for reference in MergeRouting.references(of: MergeOperation(body)) where required[reference] == nil {
            required.updateValue(nil, forKey: reference)
        }
        var missing = [(operation: OperationID, digest: Digest256?)]()
        for (dependency, digest) in required.sorted(by: { $0.key < $1.key }) {
            guard let recorded = try recorded(session, id: dependency) else {
                missing.append((dependency, digest))
                continue
            }
            if let digest, !recorded.identity.digest.matches(digest) { return try reject(.dependencyDigestMismatch) }
            guard recorded.decided else {
                missing.append((dependency, digest))
                continue
            }
            if recorded.outcome == .rejected { return try reject(.rejectedDependency) }
        }
        try session.query("DELETE FROM ledger_waits WHERE operation_id = ?", [.blob(body.operationID.bytes)])
        guard missing.isEmpty else {
            if try formsCycle(session, body.operationID, through: missing.map(\.operation)) {
                return try reject(.dependencyCycle)
            }
            for edge in missing {
                try session.query(
                    "INSERT INTO ledger_waits (operation_id, dependency, digest) VALUES (?, ?, ?)",
                    [
                        .blob(body.operationID.bytes), .blob(edge.operation.bytes),
                        edge.digest.map { .blob($0.bytes) } ?? .null,
                    ])
            }
            try session.query(
                "UPDATE ledger_operations SET state = 'waiting' WHERE operation_id = ?", [.blob(body.operationID.bytes)]
            )
            let wait = try DependencyWaitBody(
                dataset: identity.dataset, epoch: identity.epoch, operationID: body.operationID,
                operationDigest: body.digest, missing: missing.prefix(64).map(\.operation), observedMilliseconds: now,
                signerKeyID: signerKeyID(session))
            return .waiting(try sign(wait, session).canonicalBytes)
        }
        return .receipt(try decide(session, records, operation, rejection: nil, nowMilliseconds: now))
    }

    /// Answers an identical resubmission: the stored receipt once decided, otherwise a fresh evaluation.
    func evaluateRecorded(
        _ session: SQLiteSession, _ records: any RecordWriting, _ id: OperationID, nowMilliseconds now: Int64
    ) throws -> LedgerReply {
        guard let recorded = try recorded(session, id: id) else { return .unknown }
        if recorded.decided, let receipt = recorded.receipt { return .receipt(receipt) }
        guard let envelope = recorded.envelope else {
            throw CoreLedgerError.corrupt("an undecided operation lost its bytes")
        }
        let operation = try SignedOperation(canonicalBytes: envelope, limits: limits.operationJSON)
        return try evaluate(session, records, operation, trust: currentTrust(session), nowMilliseconds: now)
    }

    /// Whether waiting on `dependencies` would close a cycle back to `operation`, following recorded waits within a
    /// bounded search.
    func formsCycle(_ session: SQLiteSession, _ operation: OperationID, through dependencies: [OperationID]) throws
        -> Bool
    {
        var frontier = dependencies
        var seen = Set<OperationID>()
        while let next = frontier.popLast(), seen.count < 1024 {
            if next == operation { return true }
            guard seen.insert(next).inserted else { continue }
            for row in try session.query(
                "SELECT dependency FROM ledger_waits WHERE operation_id = ?", [.blob(next.bytes)])
            {
                if let bytes = row[0].blob { frontier.append(try OperationID(bytes: bytes)) }
            }
        }
        return false
    }

    // MARK: Release

    /// Evaluates released operations in bounded transactions until none is ready. Returns how many were evaluated.
    @discardableResult
    public func releasePending(nowMilliseconds now: Int64, maximumPasses: Int = 1_000) throws -> Int {
        var total = 0
        for _ in 0..<maximumPasses {
            let count = try storage.ledgerWrite { session, records in
                try releaseReady(session, records, limit: settings.releasePerTransaction, nowMilliseconds: now)
            }
            total += count
            if count == 0 { break }
        }
        return total
    }

    /// Evaluates at most `limit` ready operations, oldest first.
    func releaseReady(
        _ session: SQLiteSession, _ records: any RecordWriting, limit: Int, nowMilliseconds now: Int64
    ) throws -> Int {
        let rows = try session.query(
            "SELECT envelope FROM ledger_operations WHERE state = 'ready' ORDER BY received_ms, operation_id LIMIT ?",
            [.integer(Int64(max(limit, 0)))])
        guard !rows.isEmpty else { return 0 }
        let trust = try currentTrust(session)
        for row in rows {
            guard let envelope = row[0].blob else { throw CoreLedgerError.corrupt("a ready operation lost its bytes") }
            let operation = try SignedOperation(canonicalBytes: envelope, limits: limits.operationJSON)
            _ = try evaluate(session, records, operation, trust: trust, nowMilliseconds: now)
        }
        return rows.count
    }

    /// Marks the dependents of a decided operation ready: all of them after a rejection, those with nothing else
    /// missing after an acceptance.
    func releaseDependents(_ session: SQLiteSession, of operation: OperationID, rejected: Bool) throws {
        let dependents = try session.query(
            "SELECT operation_id FROM ledger_waits WHERE dependency = ?", [.blob(operation.bytes)]
        ).compactMap { $0[0].blob }
        guard !dependents.isEmpty else { return }
        try session.query("DELETE FROM ledger_waits WHERE dependency = ?", [.blob(operation.bytes)])
        for dependent in dependents {
            try session.query(
                """
                UPDATE ledger_operations SET state = 'ready'
                WHERE operation_id = ? AND state = 'waiting'
                  AND (? = 1 OR NOT EXISTS (SELECT 1 FROM ledger_waits w WHERE w.operation_id = ?))
                """, [.blob(dependent), .integer(rejected ? 1 : 0), .blob(dependent)])
        }
    }

    // MARK: Records

    func reserve(_ session: SQLiteSession, _ operation: SignedOperation, bytes: Data, nowMilliseconds now: Int64)
        throws
    {
        let body = operation.body
        let target = MergeRouting.target(of: MergeOperation(body))
        try session.query(
            """
            INSERT INTO ledger_operations (operation_id, digest, origin, incarnation, sequence, signer_key_id,
                entity_type, entity_id, verb, target_type, target_id, envelope, state, received_ms)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'waiting', ?)
            """,
            [
                .blob(body.operationID.bytes), .blob(body.digest.bytes), .blob(body.dot.origin.bytes),
                .blob(body.dot.incarnation.bytes), .integer(body.dot.sequence), .text(body.signerKeyID.hex),
                .text(body.type.entity.rawValue), .text(body.entityID.rawValue), .text(body.type.verb.rawValue),
                target.map { .text($0.type.rawValue) } ?? .null, target.map { .text($0.id.rawValue) } ?? .null,
                .blob(bytes), .integer(now),
            ])
    }

    func recorded(_ session: SQLiteSession, id: OperationID) throws -> RecordedOperation? {
        try recordedRow(
            session, where: "operation_id = ?", [.blob(id.bytes)])
    }

    func recorded(_ session: SQLiteSession, dot: Dot) throws -> RecordedOperation? {
        try recordedRow(
            session, where: "origin = ? AND incarnation = ? AND sequence = ?",
            [.blob(dot.origin.bytes), .blob(dot.incarnation.bytes), .integer(dot.sequence)])
    }

    private func recordedRow(_ session: SQLiteSession, where clause: String, _ values: [SQLiteValue]) throws
        -> RecordedOperation?
    {
        guard
            let row = try session.query(
                """
                SELECT operation_id, digest, origin, incarnation, sequence, state, outcome, receipt, envelope
                FROM ledger_operations WHERE \(clause)
                """, values
            ).first
        else { return nil }
        guard let id = row[0].blob, let digest = row[1].blob, let origin = row[2].blob, let incarnation = row[3].blob,
            let sequence = row[4].integer, let state = row[5].text
        else { throw CoreLedgerError.corrupt("operation row") }
        return RecordedOperation(
            identity: RecordedIdentity(
                operationID: try OperationID(bytes: id),
                dot: try Dot(
                    origin: InstallationID(bytes: origin), incarnation: IncarnationID(bytes: incarnation),
                    sequence: sequence),
                digest: try Digest256(bytes: digest)),
            decided: state == "decided", outcome: row[6].text.flatMap(DecisionOutcome.init(rawValue:)),
            receipt: row[7].blob, envelope: row[8].blob)
    }

    /// Whether the dot's installation recorded a writer link for the dot's incarnation.
    func hasWriterLink(_ session: SQLiteSession, _ dot: Dot) throws -> Bool {
        try !session.query(
            "SELECT 1 FROM ledger_writer_links WHERE origin = ? AND incarnation = ?",
            [.blob(dot.origin.bytes), .blob(dot.incarnation.bytes)]
        ).isEmpty
    }

    func undecidedCount(_ session: SQLiteSession) throws -> Int {
        Int(try session.query("SELECT COUNT(*) FROM ledger_operations WHERE state != 'decided'").first?[0].integer ?? 0)
    }
}
