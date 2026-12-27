// The review that releases a restore's hold (R2 plan §6, §8 item 5; R2-DEC-29). The restored Core keeps the owner's
// inventory of every other copy of the dataset that could start, each with a fresh challenge. The copy is fenced in
// its own ledger, so that it never writes again, and its tail, a signed Core backup of the fenced database, comes back
// with a statement that answers the challenge. A tail whose history holds the restored history is installed in its
// place, with the review's records carried over and the review's closures applied again; a tail that the restored
// history already holds settles its copy as it stands; any other tail competes with the restored history and is
// refused. An owner's attestation that a copy is stopped is recorded and settles nothing. The owner confirms the
// inventory complete and settles the deliveries and reminders that a restore holds apart from its coverage; a release
// then records why each held scope may be released and, once no restore holds the ledger, confirms the epoch that the
// restore which installed the database reserved. Admission stays closed until the owner opens it. When the restore read
// Core's evidence journal, a release also needs the history to hold every fact the journal witnessed after the cut,
// and the journal to end where the review read it last (LedgerWitness.swift), and it always needs the history to hold
// every fact Core verified in the devices' evidence for the restore that installed the database
// (LedgerDeviceRecovery.swift).

import Foundation
import LisaCrypto
import LisaPorts
import LisaSQLite
import LisaStore
import LisaSyncProtocol
import LisaTrust

/// Where one copy in a restore's inventory stands.
public enum CoreCopyState: String, CaseIterable, Hashable, Sendable {
    /// Neither fenced nor attested.
    case open
    /// The owner attested that the copy is stopped and cannot start. This is recorded and settles nothing: an
    /// attestation cannot prove that the copy's history is complete.
    case attested
    /// The copy's fence statement and tail were imported: the copy is settled.
    case fenced

    var rank: Int {
        switch self {
        case .open: 0
        case .attested: 1
        case .fenced: 2
        }
    }
}

/// How a fenced copy's tail relates to the restored history.
public enum CoreTailRelation: String, Hashable, Sendable {
    /// The tail holds the whole restored history, and possibly more: it is installed in the restored history's place.
    case extends
    /// The restored history holds the whole tail and more: the copy is settled as it stands, and nothing is installed.
    case prefix
}

/// One copy of the dataset in a restore's inventory.
public struct CoreRestoreCopy: Hashable, Sendable {
    public let copy: CopyID
    public let restore: RestoreID
    /// The owner's name for the copy.
    public let name: String
    /// The challenge the copy's fence statement must answer.
    public let challenge: Data
    public let addedMilliseconds: Int64
    public let state: CoreCopyState
    /// What the owner attested of the copy, and when; nil unless the owner attested it.
    public let attestation: String?
    public let attestedMilliseconds: Int64?
    /// The digest of the imported fence statement (``CoreFenceStatementBody/digest``), the tail's head, its relation
    /// to the restored history and when the import settled the copy; nil until a tail settles it.
    public let statementDigest: Digest256?
    public let tailPosition: Int64?
    public let tailRelation: CoreTailRelation?
    public let settledMilliseconds: Int64?
}

/// How the owner settled the deliveries and reminders a restore holds (R2 plan §8 item 5). They are not decided
/// through the ledger, so no tail shows what a copy the restore replaced sent or fired; the owner settles them for
/// each restore after the last tail is imported.
public enum CoreDeliverySettlement: String, CaseIterable, Hashable, Sendable {
    /// Every delivery still pending or in progress is cancelled and every reminder already due is suppressed, with a
    /// recovery reason, so that nothing whose time came before the settlement is sent.
    case cancelOpen = "cancel_open"
    /// The owner states that no copy the restore replaced could have sent them: they stay as they are, under the
    /// application's own rules after an interruption.
    case resumeOpen = "resume_open"
}

/// A restore's review: its hold and coverage, its inventory and the owner's settlements.
public struct CoreRecoveryReview: Hashable, Sendable {
    public let hold: CoreRecoveryHold
    /// When the owner confirmed the inventory complete; nil until then, and again after a copy is added.
    public let inventoryConfirmedMilliseconds: Int64?
    /// How and when the owner settled the restore's deliveries and reminders; nil until then, and again after a copy
    /// is added or a tail is installed.
    public let deliverySettlement: CoreDeliverySettlement?
    public let deliverySettledMilliseconds: Int64?
    /// The inventory, in the order the copies were added.
    public let copies: [CoreRestoreCopy]
    /// What the evidence journal witnessed of the restore's backup, or nil when the restore recorded no witness, as
    /// one before R2-DEC-32 did.
    public let witness: CoreRestoreWitness?
    /// The devices' evidence reports for the restore, in the order they arrived, with what each fact says of the
    /// history now. Devices report for the restore that installed the database.
    public let deviceEvidence: [CoreDeviceEvidence]
    /// The re-anchor that the run records, or nil when the run is a restore (LedgerReanchor.swift). A re-anchor run's
    /// inventory may name no copy, and the owner's attestation settles a copy: a copy that holds only the lost key
    /// cannot extend the signed history.
    public let reanchor: CoreReanchor?

    /// Whether a release recorded why every scope of the restore may be released.
    public var isReleased: Bool { hold.heldScopes.isEmpty }

    /// The run as the owner's messages name it: `restore <ID>`, or `re-anchor run <ID>` for a re-anchor run.
    public var runName: String { (reanchor == nil ? "restore " : "re-anchor run ") + hold.restore.text }

    /// What keeps a release from taking effect, in the order a release checks it; empty when the restore is released
    /// or when the review can release it.
    public var outstanding: [String] {
        guard !isReleased else { return [] }
        var reasons = [String]()
        if copies.isEmpty, reanchor == nil { reasons.append("the inventory names no copy of the dataset") }
        if inventoryConfirmedMilliseconds == nil {
            reasons.append("the owner has not confirmed the inventory complete")
        }
        for copy in copies {
            switch copy.state {
            case .open where reanchor == nil: reasons.append("copy \"\(copy.name)\" is not fenced")
            case .open: reasons.append("copy \"\(copy.name)\" is neither fenced nor attested stopped")
            case .attested where reanchor == nil:
                reasons.append("copy \"\(copy.name)\" is attested only, and an attestation settles nothing")
            case .attested, .fenced: break
            }
        }
        if deliverySettlement == nil {
            reasons.append(
                "the owner has not settled the deliveries and reminders the "
                    + (reanchor == nil ? "restore" : "re-anchor run") + " holds")
        }
        if let witness { reasons += witness.outstanding }
        reasons += CoreDeviceEvidence.outstanding(deviceEvidence)
        return reasons
    }
}

/// A fence recorded in a copy's own ledger, as the copy's statement signs it.
public struct CoreCopyFence: Hashable, Sendable {
    public let request: CoreFenceRequest
    /// The copy's epoch, change-log head and roster version at the fence: its final position.
    public let epoch: RecoveryEpoch
    public let position: Int64
    public let rosterVersion: Int64
    public let fencedMilliseconds: Int64
    /// The copy's current signing key, which signs its tail and its statement.
    public let signerKeyID: KeyID
    /// Whether this call recorded the fence: false when the copy was fenced for the same request before.
    public let isNew: Bool
}

/// A fence recorded in this database's ledger.
public struct CoreLedgerFence: Hashable, Sendable {
    public let restore: RestoreID
    public let copy: CopyID
    public let position: Int64
    public let fencedMilliseconds: Int64
    /// When a restore consumed the fence, and which: a restore consumes the fences of the database it installs, and an
    /// imported tail's fences are consumed when it is installed. Nil while the fence keeps the copy from writing.
    public let consumedMilliseconds: Int64?
    public let consumedBy: RestoreID?
}

/// The epoch a release confirmed once no restore held the ledger.
public struct CoreEpochConfirmation: Hashable, Sendable {
    public let epoch: RecoveryEpoch
    public let confirmation: Int64
    /// The position the epoch starts at.
    public let startPosition: Int64
}

/// What a release recorded.
public struct CoreRecoveryRelease: Hashable, Sendable {
    /// The review after the release.
    public let review: CoreRecoveryReview
    /// Why the release released the scopes it released, as each scope records it.
    public let basis: String
    /// The epoch confirmed with the release, or nil while another restore still holds the ledger.
    public let confirmation: CoreEpochConfirmation?
    /// The ledger's journal record once the release made it the writer of the journal its restore read, at the head
    /// the review read last; nil when it did not.
    public let adoptedJournal: CoreJournalRecord?
    /// The ledger's journal record once the release began a new journal in place of the one its restore did not read,
    /// by the owner's choice; nil when it did not.
    public let replacedJournal: CoreJournalRecord?
    /// The re-anchor the release confirmed, with its proof, when the confirmation re-anchored Core; nil otherwise.
    public let reanchor: CoreReanchor?
}

extension CoreLedger {
    /// The most copies one restore's inventory names.
    public static let maximumCopies = 16
    /// The longest attestation, in bytes.
    public static let maximumAttestationBytes = 1024

    // MARK: Reading the review

    /// Every restore the ledger records, with its review, newest first: the one the database recorded last comes
    /// first, whatever the clocks of the machines that ran the restores read.
    public func recoveryReviews() throws -> [CoreRecoveryReview] {
        try storage.ledgerRead { session, _ in try reviews(session) }
    }

    /// The review of `restore`, or nil when the ledger records no such restore.
    public func recoveryReview(restore: RestoreID) throws -> CoreRecoveryReview? {
        try storage.ledgerRead { session, _ in try review(session, restore) }
    }

    /// The fences recorded in this database's ledger, oldest first.
    public func fences() throws -> [CoreLedgerFence] {
        try storage.ledgerRead { session, _ in
            try session.query(
                """
                SELECT restore_id, copy_id, position, fenced_ms, consumed_ms, consumed_by FROM ledger_fences
                ORDER BY ordinal
                """
            ).map { row in
                guard let restore = row[0].blob, let copy = row[1].blob, let position = row[2].integer,
                    let fenced = row[3].integer
                else { throw CoreLedgerError.corrupt("fence row") }
                return CoreLedgerFence(
                    restore: try RestoreID(bytes: restore), copy: try CopyID(bytes: copy), position: position,
                    fencedMilliseconds: fenced, consumedMilliseconds: row[4].integer,
                    consumedBy: try row[5].blob.map { try RestoreID(bytes: $0) })
            }
        }
    }

    func reviews(_ session: SQLiteSession) throws -> [CoreRecoveryReview] {
        try session.query("SELECT restore_id FROM ledger_restores ORDER BY rowid DESC").map { row in
            guard let bytes = row[0].blob, let review = try review(session, RestoreID(bytes: bytes)) else {
                throw CoreLedgerError.corrupt("restore row")
            }
            return review
        }
    }

    func review(_ session: SQLiteSession, _ restore: RestoreID) throws -> CoreRecoveryReview? {
        guard let hold = try hold(session, restore) else { return nil }
        guard
            let row = try session.query(
                """
                SELECT inventory_confirmed_ms, delivery_settlement, delivery_settled_ms FROM ledger_restores
                WHERE restore_id = ?
                """, [.blob(restore.bytes)]
            ).first
        else { throw CoreLedgerError.corrupt("restore row") }
        var settlement: CoreDeliverySettlement?
        switch (row[1].text, row[2].integer) {
        case (nil, nil): settlement = nil
        case (let text?, _?):
            guard let value = CoreDeliverySettlement(rawValue: text) else {
                throw CoreLedgerError.corrupt("the delivery settlement of a restore")
            }
            settlement = value
        default: throw CoreLedgerError.corrupt("the delivery settlement of a restore")
        }
        let copies = try session.query(
            """
            SELECT copy_id, name, challenge, added_ms, state, attestation, attested_ms, statement_digest,
                tail_position, tail_relation, settled_ms
            FROM ledger_restore_copies WHERE restore_id = ? ORDER BY added_ms, rowid
            """, [.blob(restore.bytes)]
        ).map { row -> CoreRestoreCopy in
            guard let copy = row[0].blob, let name = row[1].text, let challenge = row[2].blob,
                let added = row[3].integer, let state = row[4].text.flatMap(CoreCopyState.init(rawValue:))
            else { throw CoreLedgerError.corrupt("copy row") }
            var relation: CoreTailRelation?
            if let text = row[9].text {
                guard let value = CoreTailRelation(rawValue: text) else { throw CoreLedgerError.corrupt("copy row") }
                relation = value
            }
            return CoreRestoreCopy(
                copy: try CopyID(bytes: copy), restore: restore, name: name, challenge: challenge,
                addedMilliseconds: added, state: state, attestation: row[5].text, attestedMilliseconds: row[6].integer,
                statementDigest: try row[7].blob.map { try Digest256(bytes: $0) }, tailPosition: row[8].integer,
                tailRelation: relation, settledMilliseconds: row[10].integer)
        }
        return CoreRecoveryReview(
            hold: hold, inventoryConfirmedMilliseconds: row[0].integer, deliverySettlement: settlement,
            deliverySettledMilliseconds: row[2].integer, copies: copies,
            witness: try witness(session, restore, checkingHistory: !hold.heldScopes.isEmpty),
            deviceEvidence: try deviceEvidence(session, run: restore), reanchor: try reanchor(session, restore))
    }

    /// The review of `restore`, or of the newest restore that holds the ledger when `restore` is nil, which must still
    /// hold the ledger.
    func heldReview(_ session: SQLiteSession, _ restore: RestoreID?) throws -> CoreRecoveryReview {
        guard let restore = try restore ?? recoveryHold(session)?.restore else {
            throw CoreLedgerError.invalidRequest("no restore holds the ledger")
        }
        guard let review = try review(session, restore) else {
            throw CoreLedgerError.invalidRequest("the ledger records no restore \(restore.text)")
        }
        guard !review.isReleased else {
            throw CoreLedgerError.invalidRequest("\(review.runName) is released: its review is closed")
        }
        return review
    }

    /// The copy `copy` and the review of the restore whose inventory names it, which must still hold the ledger.
    func heldCopy(_ session: SQLiteSession, _ copy: CopyID) throws
        -> (review: CoreRecoveryReview, copy: CoreRestoreCopy)
    {
        guard
            let bytes = try session.query(
                "SELECT restore_id FROM ledger_restore_copies WHERE copy_id = ?", [.blob(copy.bytes)]
            ).first?[0].blob
        else { throw CoreLedgerError.invalidRequest("no restore's inventory names copy \(copy.text)") }
        let review = try heldReview(session, RestoreID(bytes: bytes))
        guard let entry = review.copies.first(where: { $0.copy == copy }) else { throw CoreLedgerError.corrupt("copy") }
        return (review, entry)
    }

    /// The restore that installed this database, or nil when no restore did.
    func installedRestore(_ session: SQLiteSession) throws -> RestoreID? {
        try session.query("SELECT installed_restore FROM ledger_identity WHERE singleton = 1").first?[0].blob.map {
            try RestoreID(bytes: $0)
        }
    }

    /// Refuses when the database records a fence that no restore consumed: the copy never writes again.
    static func requireNotFenced(_ session: SQLiteSession) throws {
        guard
            let row = try session.query(
                "SELECT restore_id, position FROM ledger_fences WHERE consumed_ms IS NULL ORDER BY ordinal LIMIT 1"
            ).first
        else { return }
        guard let restore = row[0].blob, let position = row[1].integer else {
            throw CoreLedgerError.corrupt("fence row")
        }
        throw CoreLedgerError.fenced(
            "it was fenced at position \(position) for the review of restore \(try RestoreID(bytes: restore).text), "
                + "so it never writes again; its tail belongs in the restored copy")
    }

    // MARK: The inventory

    /// Adds a copy of the dataset named `name` to the inventory of `restore`, or of the newest restore that holds the
    /// ledger when `restore` is nil, and returns the request that fences it, with a fresh challenge. Adding a copy
    /// withdraws the owner's confirmation of the inventory and settlement of the deliveries: both are given again
    /// with the copy in view.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when the name is not 1–64 bytes on one line or names a copy
    ///   already, when no such restore holds the ledger, and ``CoreLedgerError/limitExceeded(_:)`` when the
    ///   inventory is full.
    @discardableResult
    public static func addCopy(
        storage: LisaStorage, name: String, restore: RestoreID? = nil, nowMilliseconds now: Int64
    ) throws -> CoreFenceRequest {
        guard CoreFenceRequest.isName(name) else {
            throw CoreLedgerError.invalidRequest(
                "a copy's name is 1–64 bytes without control characters or line breaks")
        }
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerWrite { session, _ in
            try requireNotFenced(session)
            let review = try ledger.heldReview(session, restore)
            guard review.copies.count < maximumCopies else {
                throw CoreLedgerError.limitExceeded("a restore's inventory names at most \(maximumCopies) copies")
            }
            guard !review.copies.contains(where: { $0.name == name }) else {
                throw CoreLedgerError.invalidRequest("the inventory already names a copy \"\(name)\"")
            }
            let copy = CopyID.random()
            let challenge = RandomTokens.bytes(32)
            try session.query(
                """
                INSERT INTO ledger_restore_copies (copy_id, restore_id, name, challenge, added_ms, state)
                VALUES (?, ?, ?, ?, ?, 'open')
                """,
                [.blob(copy.bytes), .blob(review.hold.restore.bytes), .text(name), .blob(challenge), .integer(now)])
            try session.query(
                """
                UPDATE ledger_restores SET inventory_confirmed_ms = NULL, delivery_settled_ms = NULL,
                    delivery_settlement = NULL
                WHERE restore_id = ?
                """, [.blob(review.hold.restore.bytes)])
            return try ledger.fenceRequest(session, review.hold, copy: copy, name: name, challenge: challenge)
        }
    }

    /// The request that fences `copy`, drawn again, for example when its text was lost: the same request, since
    /// nothing it names changes while the copy is in the inventory, the first signing key of the history included.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when no held restore's inventory names the copy or it is
    ///   settled already.
    public static func fenceRequest(storage: LisaStorage, copy: CopyID) throws -> CoreFenceRequest {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerRead { session, _ in
            let (review, entry) = try ledger.heldCopy(session, copy)
            guard entry.state != .fenced else {
                throw CoreLedgerError.invalidRequest("copy \"\(entry.name)\" is settled by its fence already")
            }
            return try ledger.fenceRequest(
                session, review.hold, copy: copy, name: entry.name, challenge: entry.challenge)
        }
    }

    func fenceRequest(
        _ session: SQLiteSession, _ hold: CoreRecoveryHold, copy: CopyID, name: String, challenge: Data
    ) throws -> CoreFenceRequest {
        try CoreFenceRequest(
            dataset: hold.source.dataset, restore: hold.restore, copy: copy, name: name, challenge: challenge,
            sourceEpoch: hold.source.epoch, sourcePosition: hold.source.position,
            manifestDigest: hold.source.manifestDigest, anchorKeyID: firstKeyID(session))
    }

    /// The first signing key of this ledger's current lineage, which every copy of that lineage holds: the history's
    /// first key, or the newest re-anchor's key once Core was re-anchored, since no key before it vouches for it.
    func firstKeyID(_ session: SQLiteSession) throws -> KeyID {
        guard let first = try lineageKeys(session).first else { throw CoreLedgerError.corrupt("no signing key") }
        return first.keyID
    }

    /// Records the owner's attestation that `copy` is stopped and cannot start, for a copy that cannot be fenced. It
    /// replaces an earlier attestation and settles nothing: a release needs every copy fenced.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when the attestation is not 1–1024 bytes on one line, or
    ///   when no held restore's inventory names the copy or it is settled already.
    @discardableResult
    public static func attestCopy(
        storage: LisaStorage, copy: CopyID, attestation: String, nowMilliseconds now: Int64
    ) throws -> CoreRestoreCopy {
        guard (1...maximumAttestationBytes).contains(attestation.utf8.count), keepsToOneLine(attestation) else {
            throw CoreLedgerError.invalidRequest(
                "an attestation is 1–\(maximumAttestationBytes) bytes without control characters or line breaks")
        }
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerWrite { session, _ in
            try requireNotFenced(session)
            let (review, entry) = try ledger.heldCopy(session, copy)
            guard entry.state != .fenced else {
                throw CoreLedgerError.invalidRequest("copy \"\(entry.name)\" is settled by its fence already")
            }
            try session.query(
                """
                UPDATE ledger_restore_copies SET state = 'attested', attestation = ?, attested_ms = ?
                WHERE copy_id = ?
                """, [.text(attestation), .integer(now), .blob(copy.bytes)])
            guard let after = try ledger.review(session, review.hold.restore)?.copies.first(where: { $0.copy == copy })
            else { throw CoreLedgerError.corrupt("copy") }
            return after
        }
    }

    /// Records the owner's confirmation that the inventory of `restore`, or of the newest restore that holds the
    /// ledger when `restore` is nil, names every copy of the dataset that could start. Confirming it again keeps the
    /// first confirmation. A re-anchor run's inventory may be confirmed empty: the database it holds is the history.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when no such restore holds the ledger, or when a restore's
    ///   inventory is empty.
    @discardableResult
    public static func confirmInventory(
        storage: LisaStorage, restore: RestoreID? = nil, nowMilliseconds now: Int64
    ) throws -> CoreRecoveryReview {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerWrite { session, _ in
            try requireNotFenced(session)
            let review = try ledger.heldReview(session, restore)
            guard !review.copies.isEmpty || review.reanchor != nil else {
                throw CoreLedgerError.invalidRequest(
                    "the inventory names no copy: add every copy of the dataset that could start, then confirm it")
            }
            try session.query(
                """
                UPDATE ledger_restores SET inventory_confirmed_ms = ?
                WHERE restore_id = ? AND inventory_confirmed_ms IS NULL
                """, [.integer(now), .blob(review.hold.restore.bytes)])
            guard let after = try ledger.review(session, review.hold.restore) else {
                throw CoreLedgerError.corrupt("restore row")
            }
            return after
        }
    }

    /// Records how the owner settled the deliveries and reminders that `restore`, or the newest restore that holds the
    /// ledger when `restore` is nil, holds, and runs `apply` in the same transaction, so that what the settlement
    /// does to the deliveries and reminders and its record commit together. Settling again replaces the settlement.
    /// When the restore read Core's evidence journal, the caller reads it again first
    /// (``refreshWitness(storage:restore:directory:nowMilliseconds:)``) and, under either settlement, settles every
    /// delivery the witness names as submitted and the database holds open as outcome unknown in `apply`.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when no such restore holds the ledger; whatever `apply`
    ///   throws, in which case nothing is recorded.
    @discardableResult
    public static func settleDeliveries(
        storage: LisaStorage, restore: RestoreID? = nil, settlement: CoreDeliverySettlement,
        nowMilliseconds now: Int64, applying apply: (any RecordWriting) throws -> Void = { _ in }
    ) throws -> CoreRecoveryReview {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerWrite { session, records in
            try requireNotFenced(session)
            let review = try ledger.heldReview(session, restore)
            try apply(records)
            try session.query(
                "UPDATE ledger_restores SET delivery_settlement = ?, delivery_settled_ms = ? WHERE restore_id = ?",
                [.text(settlement.rawValue), .integer(now), .blob(review.hold.restore.bytes)])
            guard let after = try ledger.review(session, review.hold.restore) else {
                throw CoreLedgerError.corrupt("restore row")
            }
            return after
        }
    }

    // MARK: The fence of a copy

    /// Records the fence that `request` asks for in the ledger of `storage`, a copy of the dataset other than the one
    /// under review, while no host runs it (R2 plan §6). From then on no host opens the copy as a writer
    /// (``CoreLedgerError/fenced(_:)``), so its final position is its current head; the caller then writes the tail,
    /// a Core backup signed with `signingKey`, and the statement (``CoreFenceStatementBody/init(fence:tailDigest:)``).
    /// Fencing the copy again for the same request changes nothing and returns the fence, so that an interrupted fence
    /// can write its tail again. A copy fenced for another restore may be fenced again.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when the request is for another dataset, when this is the copy
    ///   the request's restore installed, when the copy's ledger does not hold the key the request names, or when the
    ///   copy was fenced for the same copy entry with another challenge; ``CoreLedgerError/signerUnavailable`` when
    ///   `signingKey` is not the copy's current signing key.
    public static func fence(
        storage: LisaStorage, request: CoreFenceRequest, signingKey: SoftwareP256SigningKey, nowMilliseconds now: Int64
    ) throws -> CoreCopyFence {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerWrite { session, _ in
            let identity = try ledger.identity(session)
            guard identity.dataset == request.dataset else {
                throw CoreLedgerError.invalidRequest(
                    "the request is for dataset \(request.dataset.text); this copy holds dataset "
                        + identity.dataset.text)
            }
            guard try ledger.installedRestore(session) != request.restore else {
                throw CoreLedgerError.invalidRequest(
                    "this is the copy that restore \(request.restore.text) installed: it is the copy under review, "
                        + "not one to fence")
            }
            guard try ledger.keyHistory(session).contains(where: { $0.keyID == request.anchorKeyID }) else {
                throw CoreLedgerError.invalidRequest(
                    "the request names Core signing key \(request.anchorKeyID.hex), which this copy's ledger does not "
                        + "hold: the copy does not share the restored history")
            }
            let signer = try ledger.currentKeyID(session)
            guard KeyID(signingKey.publicKey) == signer else { throw CoreLedgerError.signerUnavailable }
            if let row = try session.query(
                "SELECT challenge, position, fenced_ms FROM ledger_fences WHERE restore_id = ? AND copy_id = ?",
                [.blob(request.restore.bytes), .blob(request.copy.bytes)]
            ).first {
                guard let challenge = row[0].blob, let position = row[1].integer, let fenced = row[2].integer else {
                    throw CoreLedgerError.corrupt("fence row")
                }
                guard Digests.constantTimeEquals(challenge, request.challenge) else {
                    throw CoreLedgerError.invalidRequest(
                        "this copy was fenced for copy \(request.copy.text) of restore \(request.restore.text) with "
                            + "another challenge: the request is not the one the inventory holds")
                }
                guard position == identity.position else {
                    throw CoreLedgerError.corrupt("the copy's head moved after its fence")
                }
                return CoreCopyFence(
                    request: request, epoch: identity.epoch, position: position,
                    rosterVersion: identity.rosterVersion, fencedMilliseconds: fenced, signerKeyID: signer,
                    isNew: false)
            }
            try session.query(
                """
                INSERT INTO ledger_fences (restore_id, copy_id, challenge, position, fenced_ms)
                VALUES (?, ?, ?, ?, ?)
                """,
                [
                    .blob(request.restore.bytes), .blob(request.copy.bytes), .blob(request.challenge),
                    .integer(identity.position), .integer(now),
                ])
            try ledger.securityEvent(session, kind: "copy_fenced", nowMilliseconds: now)
            return CoreCopyFence(
                request: request, epoch: identity.epoch, position: identity.position,
                rosterVersion: identity.rosterVersion, fencedMilliseconds: now, signerKeyID: signer, isNew: true)
        }
    }

    // MARK: Tails

    /// The copy in this ledger's inventory that `statement` answers, with its review, after checking that the
    /// statement can settle it: its restore holds the ledger, the copy is not settled, and the statement names this
    /// ledger's dataset, the copy's challenge, the restore's cut and the first signing key of the history as its
    /// anchor.
    func statementTarget(_ session: SQLiteSession, _ statement: CoreFenceStatementBody) throws
        -> (review: CoreRecoveryReview, copy: CoreRestoreCopy)
    {
        let dataset = try identity(session).dataset
        guard statement.dataset == dataset else {
            throw CoreLedgerError.invalidRequest(
                "the statement is for dataset \(statement.dataset.text); this ledger holds dataset \(dataset.text)")
        }
        let (review, copy) = try heldCopy(session, statement.copy)
        guard review.hold.restore == statement.restore else {
            throw CoreLedgerError.invalidRequest(
                "copy \"\(copy.name)\" is in the inventory of restore \(review.hold.restore.text), not of "
                    + statement.restore.text)
        }
        guard copy.state != .fenced else {
            throw CoreLedgerError.invalidRequest("copy \"\(copy.name)\" is settled by its fence already")
        }
        guard Digests.constantTimeEquals(copy.challenge, statement.challenge) else {
            throw CoreLedgerError.invalidRequest("the statement does not answer the challenge of copy \"\(copy.name)\"")
        }
        let source = review.hold.source
        guard statement.sourceEpoch == source.epoch, statement.sourcePosition == source.position,
            statement.manifestDigest == source.manifestDigest
        else {
            throw CoreLedgerError.invalidRequest(
                "the statement names another cut than restore \(review.hold.restore.text) installed")
        }
        let first = try firstKeyID(session)
        guard statement.anchorKeyID == first else {
            throw CoreLedgerError.invalidRequest(
                "the statement's tail is anchored to Core signing key \(statement.anchorKeyID.hex), not to the first "
                    + "signing key of the restored history, \(first.hex)")
        }
        return (review, copy)
    }

    /// Refuses unless the database of a tail, read through `session`, records the fence that `statement` names, not
    /// consumed, at its head: the tail was written after the fence, and the copy wrote nothing between them.
    static func requireTailFence(_ session: SQLiteSession, _ statement: CoreFenceStatementBody) throws {
        guard try session.userVersion() >= 12 else {
            throw CoreLedgerError.invalidRequest("the tail's schema predates fences: no fence wrote it")
        }
        let fence = try session.query(
            """
            SELECT challenge, position FROM ledger_fences
            WHERE restore_id = ? AND copy_id = ? AND consumed_ms IS NULL
            """, [.blob(statement.restore.bytes), .blob(statement.copy.bytes)]
        ).first
        guard let fence, let challenge = fence[0].blob, Digests.constantTimeEquals(challenge, statement.challenge),
            fence[1].integer == statement.position
        else { throw CoreLedgerError.invalidRequest("the tail does not record the fence its statement names") }
        guard
            try session.query("SELECT position FROM ledger_identity WHERE singleton = 1").first?[0].integer
                == statement.position
        else { throw CoreLedgerError.invalidRequest("the tail's head is not the position its copy was fenced at") }
    }

    /// How the history of a tail, read through `tail`, relates to the restored history read through `live`, or nil
    /// when neither holds the other: the two compete.
    static func tailRelation(tail: SQLiteSession, live: SQLiteSession) throws -> CoreTailRelation? {
        if try holds(tail, live) { return .extends }
        if try holds(live, tail) { return .prefix }
        return nil
    }

    /// What a comparison of histories reads of one ledger: everything a later copy of the same history keeps as it
    /// was, besides the decisions and rosters that ``CoreBackup`` digests.
    private struct ComparedHistory {
        struct Key: Equatable {
            var ordinal: Int64
            var keyID: String
            var publicKey: Data
            var from: Int64
        }

        struct Epoch: Equatable {
            var ordinal: Int64
            var epoch: Data
            var confirmation: Int64
            var start: Int64
        }

        var dataset: Data
        var position: Int64
        var rosterVersion: Int64
        var keys: [(key: Key, until: Int64?)]
        var epochs: [Epoch]

        init(_ session: SQLiteSession) throws {
            guard
                let identity = try session.query(
                    "SELECT dataset, position, roster_version FROM ledger_identity WHERE singleton = 1"
                ).first, let dataset = identity[0].blob, let position = identity[1].integer,
                let version = identity[2].integer
            else { throw CoreLedgerError.notInitialized }
            self.dataset = dataset
            self.position = position
            rosterVersion = version
            keys = try session.query(
                "SELECT ordinal, key_id, public_key, from_position, until_position FROM ledger_signing_keys "
                    + "ORDER BY ordinal"
            ).map { row -> (key: Key, until: Int64?) in
                guard let ordinal = row[0].integer, let keyID = row[1].text, let publicKey = row[2].blob,
                    let from = row[3].integer
                else { throw CoreLedgerError.corrupt("signing key row") }
                let key = Key(ordinal: ordinal, keyID: keyID, publicKey: publicKey, from: from)
                return (key: key, until: row[4].integer)
            }
            epochs = try session.query(
                "SELECT ordinal, epoch, confirmation, start_position FROM ledger_epochs ORDER BY ordinal"
            ).map { row -> Epoch in
                guard let ordinal = row[0].integer, let epoch = row[1].blob, let confirmation = row[2].integer,
                    let start = row[3].integer
                else { throw CoreLedgerError.corrupt("epoch row") }
                return Epoch(ordinal: ordinal, epoch: epoch, confirmation: confirmation, start: start)
            }
        }
    }

    /// Whether the history read through `outer` holds the whole history read through `inner`: the same dataset; a
    /// head and a roster version at least as far; the inner epochs and signing keys as the outer history's first
    /// ones, each inner key closed where the inner history closed it and the inner current key not closed before the
    /// inner head; and the outer decisions through the inner head and rosters through the inner roster version
    /// identical to all of the inner history's.
    private static func holds(_ outer: SQLiteSession, _ inner: SQLiteSession) throws -> Bool {
        let wide = try ComparedHistory(outer)
        let narrow = try ComparedHistory(inner)
        guard wide.dataset == narrow.dataset, wide.position >= narrow.position,
            wide.rosterVersion >= narrow.rosterVersion, wide.epochs.count >= narrow.epochs.count,
            Array(wide.epochs.prefix(narrow.epochs.count)) == narrow.epochs, wide.keys.count >= narrow.keys.count
        else { return false }
        for (index, key) in narrow.keys.enumerated() {
            let other = wide.keys[index]
            guard other.key == key.key else { return false }
            if let until = key.until {
                guard other.until == until else { return false }
            } else if let until = other.until, until <= narrow.position {
                return false
            }
        }
        let decisions =
            try CoreBackup.decisions(outer, throughPosition: narrow.position)
            == CoreBackup.decisions(inner, throughPosition: nil)
        guard decisions else { return false }
        return try CoreBackup.rosters(outer, throughVersion: narrow.rosterVersion)
            == CoreBackup.rosters(inner, throughVersion: nil)
    }

    /// Holds `staged`, a copy of the tail that `verification` verified as extending the restored history, which no
    /// other connection has open, for review in place of the restored database `live`. In one transaction of the staged
    /// database it checks the statement against the restored ledger, the fence and the relation again; carries the
    /// restored database's review records over: its restores and re-anchor runs, coverage, inventories and fences,
    /// where a released scope stays released, the later of two verified positions stands, the more settled of two copy
    /// entries stands (the restored database's, where the owner reviews, when both are as settled), a consumed fence
    /// stays consumed, and an inventory both record keeps a confirmation only of the copies it now names; and the
    /// security events of its own history, from the earliest event of a restore it records that the tail does not, or
    /// of the restore that installed it when the tail records them all. It then records the restore that installed the
    /// restored database as the staged database's; closes the staged ledger for review
    /// (``closeForReview(_:restore:nowMilliseconds:)``), which consumes the tail's fences; extends the held scopes of
    /// the statement's restore to the tail's head; withdraws every held restore's delivery settlement, since the
    /// deliveries and reminders are now the tail's; settles the copy; and records a security event naming the statement
    /// and the tail. Holding the same tail again returns its review, so that an interrupted import can resume. `staged`
    /// must be migrated to the newest schema.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when the statement no longer settles a copy of the restored
    ///   ledger or the staged database is not its tail, and ``CoreLedgerError/fenced(_:)`` when `live` is fenced.
    @discardableResult
    public static func holdTail(
        staged: LisaStorage, live: LisaStorage, verification: CoreTailVerification, nowMilliseconds now: Int64
    ) throws -> CoreRecoveryReview {
        guard verification.relation == .extends else {
            throw CoreLedgerError.invalidRequest("the restored history holds the tail: it settles without an install")
        }
        let statement = verification.statement
        let digest = verification.statementDigest
        let tailLedger = CoreLedger(readingFrom: staged, settings: CoreLedgerSettings())
        let liveLedger = CoreLedger(readingFrom: live, settings: CoreLedgerSettings())
        return try staged.ledgerWrite { session, _ -> CoreRecoveryReview in
            if let held = try tailLedger.review(session, statement.restore),
                held.copies.contains(where: { $0.copy == statement.copy && $0.statementDigest == digest })
            {
                return held
            }
            return try live.ledgerRead { liveSession, _ -> CoreRecoveryReview in
                try requireNotFenced(liveSession)
                _ = try liveLedger.statementTarget(liveSession, statement)
                try requireTailFence(session, statement)
                guard try tailRelation(tail: session, live: liveSession) == .extends else {
                    throw CoreLedgerError.invalidRequest("the staged tail does not extend the restored history")
                }
                guard let installed = try liveLedger.installedRestore(liveSession) else {
                    throw CoreLedgerError.corrupt("no restore installed the restored database")
                }
                let first = try firstOwnEvent(live: liveSession, staged: session, installed: installed)
                try carryReview(from: liveSession, into: session)
                try carryEvents(from: liveSession, startingAt: first, into: session)
                try session.query(
                    "UPDATE ledger_identity SET installed_restore = ? WHERE singleton = 1", [.blob(installed.bytes)])
                try tailLedger.closeForReview(session, restore: statement.restore, nowMilliseconds: now)
                try session.query(
                    """
                    UPDATE ledger_coverage SET verified_through = MAX(verified_through, ?)
                    WHERE restore_id = ? AND released_ms IS NULL
                    """, [.integer(statement.position), .blob(statement.restore.bytes)])
                try session.query(
                    """
                    UPDATE ledger_restores SET delivery_settled_ms = NULL, delivery_settlement = NULL
                    WHERE EXISTS (
                        SELECT 1 FROM ledger_coverage
                        WHERE ledger_coverage.restore_id = ledger_restores.restore_id AND released_ms IS NULL)
                    """)
                try settle(session, statement, digest: digest, relation: .extends, nowMilliseconds: now)
                try tailLedger.securityEvent(
                    session, kind: "recovery_tail_installed", recorded: digest,
                    observed: verification.tail.body.digest, nowMilliseconds: now)
                guard let review = try tailLedger.review(session, statement.restore) else {
                    throw CoreLedgerError.corrupt("restore row")
                }
                return review
            }
        }
    }

    /// Settles, in the restored database `live`, the copy whose tail `verification` verified as a strict prefix of
    /// the restored history, after checking the statement, the fence and the relation again against the tail read
    /// through `tail`; nothing is installed, and the restore's coverage stays as it was. Settling it again returns the
    /// review.
    static func settlePrefixTail(
        storage live: LisaStorage, tail: SQLiteSession, verification: CoreTailVerification, nowMilliseconds now: Int64
    ) throws -> CoreRecoveryReview {
        let statement = verification.statement
        let digest = verification.statementDigest
        let ledger = CoreLedger(readingFrom: live, settings: CoreLedgerSettings())
        return try live.ledgerWrite { session, _ in
            try requireNotFenced(session)
            if let held = try ledger.review(session, statement.restore),
                held.copies.contains(where: { $0.copy == statement.copy && $0.statementDigest == digest })
            {
                return held
            }
            _ = try ledger.statementTarget(session, statement)
            try requireTailFence(tail, statement)
            guard try tailRelation(tail: tail, live: session) == .prefix else {
                throw CoreLedgerError.invalidRequest("the tail is not a prefix of the restored history")
            }
            try settle(session, statement, digest: digest, relation: .prefix, nowMilliseconds: now)
            try ledger.securityEvent(
                session, kind: "recovery_tail_settled", recorded: digest, observed: verification.tail.body.digest,
                nowMilliseconds: now)
            guard let review = try ledger.review(session, statement.restore) else {
                throw CoreLedgerError.corrupt("restore row")
            }
            return review
        }
    }

    /// Records in the restored database `live` that a fenced copy's tail competes with the restored history.
    static func recordTailFork(
        storage live: LisaStorage, statementDigest: Digest256, tailDigest: Digest256, nowMilliseconds now: Int64
    ) throws {
        let ledger = CoreLedger(readingFrom: live, settings: CoreLedgerSettings())
        try live.ledgerWrite { session, _ in
            try ledger.securityEvent(
                session, kind: "recovery_tail_forked", recorded: statementDigest, observed: tailDigest,
                nowMilliseconds: now)
        }
    }

    private static func settle(
        _ session: SQLiteSession, _ statement: CoreFenceStatementBody, digest: Digest256, relation: CoreTailRelation,
        nowMilliseconds now: Int64
    ) throws {
        try session.query(
            """
            UPDATE ledger_restore_copies SET state = 'fenced', statement_digest = ?, tail_position = ?,
                tail_relation = ?, settled_ms = ?
            WHERE copy_id = ? AND restore_id = ?
            """,
            [
                .blob(digest.bytes), .integer(statement.position), .text(relation.rawValue), .integer(now),
                .blob(statement.copy.bytes), .blob(statement.restore.bytes),
            ])
        guard session.changes == 1 else { throw CoreLedgerError.corrupt("the settled copy is missing") }
    }

    /// Carries the review records of the restored database, read through `live`, into the staged tail's, written
    /// through `session`, the witnesses of its restores included.
    private static func carryReview(from live: SQLiteSession, into session: SQLiteSession) throws {
        func copies(_ session: SQLiteSession) throws -> [Data: Set<Data>] {
            var copies = [Data: Set<Data>]()
            for row in try session.query("SELECT restore_id, copy_id FROM ledger_restore_copies") {
                guard let restore = row[0].blob, let copy = row[1].blob else { throw CoreLedgerError.corrupt("copy") }
                copies[restore, default: []].insert(copy)
            }
            return copies
        }
        let stagedCopies = try copies(session)
        let liveCopies = try copies(live)
        let restoreColumns = """
            restore_id, manifest_digest, source_epoch, source_confirmation, source_position, source_roster_version,
            source_roster_digest, source_created_ms, signer_key_id, anchor_key_id, reserved_epoch, restored_ms,
            inventory_confirmed_ms, delivery_settled_ms, delivery_settlement
            """
        var shared = [(restore: Data, confirmed: SQLiteValue)]()
        for row in try live.query("SELECT \(restoreColumns) FROM ledger_restores ORDER BY rowid") {
            guard let restore = row[0].blob else { throw CoreLedgerError.corrupt("restore row") }
            if let known = try session.query(
                "SELECT manifest_digest, reserved_epoch FROM ledger_restores WHERE restore_id = ?", [.blob(restore)]
            ).first {
                guard known[0].blob == row[1].blob, known[1].blob == row[10].blob else {
                    throw CoreLedgerError.corrupt("the tail and the restored database record one restore differently")
                }
                shared.append((restore, row[12]))
            } else {
                try session.query(
                    "INSERT INTO ledger_restores (\(restoreColumns)) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    row)
            }
        }
        for row in try live.query(
            "SELECT restore_id, scope, verified_through, released_ms, basis FROM ledger_coverage")
        {
            guard let through = row[2].integer else { throw CoreLedgerError.corrupt("coverage row") }
            if let known = try session.query(
                "SELECT verified_through, released_ms FROM ledger_coverage WHERE restore_id = ? AND scope = ?",
                [row[0], row[1]]
            ).first {
                try session.query(
                    "UPDATE ledger_coverage SET verified_through = ? WHERE restore_id = ? AND scope = ?",
                    [.integer(max(through, known[0].integer ?? 0)), row[0], row[1]])
                if known[1].integer == nil, row[3].integer != nil {
                    try session.query(
                        "UPDATE ledger_coverage SET released_ms = ?, basis = ? WHERE restore_id = ? AND scope = ?",
                        [row[3], row[4], row[0], row[1]])
                }
            } else {
                try session.query(
                    """
                    INSERT INTO ledger_coverage (restore_id, scope, verified_through, released_ms, basis)
                    VALUES (?, ?, ?, ?, ?)
                    """, row)
            }
        }
        let copyColumns = """
            copy_id, restore_id, name, challenge, added_ms, state, attestation, attested_ms, statement_digest,
            tail_position, tail_relation, settled_ms
            """
        for row in try live.query("SELECT \(copyColumns) FROM ledger_restore_copies ORDER BY rowid") {
            guard let state = row[5].text.flatMap(CoreCopyState.init(rawValue:)) else {
                throw CoreLedgerError.corrupt("copy row")
            }
            if let known = try session.query(
                "SELECT state FROM ledger_restore_copies WHERE copy_id = ?", [row[0]]
            ).first {
                guard let knownState = known[0].text.flatMap(CoreCopyState.init(rawValue:)) else {
                    throw CoreLedgerError.corrupt("copy row")
                }
                if state.rank >= knownState.rank {
                    try session.query(
                        """
                        UPDATE ledger_restore_copies SET state = ?, attestation = ?, attested_ms = ?,
                            statement_digest = ?, tail_position = ?, tail_relation = ?, settled_ms = ?
                        WHERE copy_id = ?
                        """, Array(row[5...11]) + [row[0]])
                }
            } else {
                try session.query(
                    "INSERT INTO ledger_restore_copies (\(copyColumns)) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    row)
            }
        }
        // An inventory both sides record keeps a confirmation only of exactly the copies it now names.
        let merged = try copies(session)
        for (restore, confirmed) in shared where merged[restore] != stagedCopies[restore] {
            try session.query(
                "UPDATE ledger_restores SET inventory_confirmed_ms = ? WHERE restore_id = ?",
                [merged[restore] == liveCopies[restore] ? confirmed : .null, .blob(restore)])
        }
        try carryWitnesses(from: live, into: session)
        try carryDeviceEvidence(from: live, into: session)
        try carryReanchors(from: live, into: session)
        for row in try live.query(
            """
            SELECT restore_id, copy_id, challenge, position, fenced_ms, consumed_ms, consumed_by FROM ledger_fences
            ORDER BY ordinal
            """)
        {
            if let known = try session.query(
                "SELECT consumed_ms FROM ledger_fences WHERE restore_id = ? AND copy_id = ?", [row[0], row[1]]
            ).first {
                if known[0].integer == nil, row[5].integer != nil {
                    try session.query(
                        "UPDATE ledger_fences SET consumed_ms = ?, consumed_by = ? WHERE restore_id = ? AND copy_id = ?",
                        [row[5], row[6], row[0], row[1]])
                }
            } else {
                try session.query(
                    """
                    INSERT INTO ledger_fences (restore_id, copy_id, challenge, position, fenced_ms, consumed_ms,
                        consumed_by)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """, row)
            }
        }
    }

    /// Where the events of the restored database's own history begin in its log, read through `live`: at the earliest
    /// event, in the log's own order, of a restore it records that the staged tail, read through `staged`, does not,
    /// since the two histories share every event before it; or, when the tail records every one of its restores, at
    /// the event of `installed`, the restore that installed it, so that no event is lost, though the tail may hold
    /// some of them already. The log's order is the order the events were recorded in, whatever the clocks of the
    /// machines that restored the copies read. When the log no longer holds one of those events, every event it holds
    /// came after it, and all are carried.
    private static func firstOwnEvent(live: SQLiteSession, staged: SQLiteSession, installed: RestoreID) throws -> Int64
    {
        var digests = [Data]()
        for row in try live.query("SELECT restore_id, manifest_digest FROM ledger_restores") {
            guard let restore = row[0].blob, let digest = row[1].blob else {
                throw CoreLedgerError.corrupt("restore row")
            }
            if try staged.query("SELECT 1 FROM ledger_restores WHERE restore_id = ?", [.blob(restore)]).isEmpty {
                digests.append(digest)
            }
        }
        if digests.isEmpty {
            guard
                let digest = try live.query(
                    "SELECT manifest_digest FROM ledger_restores WHERE restore_id = ?", [.blob(installed.bytes)]
                ).first?[0].blob
            else { throw CoreLedgerError.corrupt("restore row") }
            digests = [digest]
        }
        var first = Int64.max
        for digest in digests {
            guard
                let id = try live.query(
                    "SELECT MIN(id) FROM ledger_security_events WHERE kind = 'backup_restored' AND recorded_digest = ?",
                    [.blob(digest)]
                ).first?[0].integer
            else { return 0 }
            first = min(first, id)
        }
        return first
    }

    /// Carries the restored database's security events from the one with `first` on, in order, into the staged tail's,
    /// and keeps the staged log bounded.
    private static func carryEvents(from live: SQLiteSession, startingAt first: Int64, into session: SQLiteSession)
        throws
    {
        for row in try live.query(
            """
            SELECT at_ms, kind, principal, operation_id, recorded_digest, observed_digest FROM ledger_security_events
            WHERE id >= ? ORDER BY id
            """, [.integer(first)])
        {
            try session.query(
                """
                INSERT INTO ledger_security_events (at_ms, kind, principal, operation_id, recorded_digest,
                    observed_digest)
                VALUES (?, ?, ?, ?, ?, ?)
                """, row)
        }
        try session.query(
            "DELETE FROM ledger_security_events WHERE id <= (SELECT MAX(id) - 10000 FROM ledger_security_events)")
    }

    // MARK: Release

    /// Releases every scope that `restore`, or the newest restore that holds the ledger when `restore` is nil, still
    /// holds, recording the basis; and once no restore holds the ledger, confirms in the same transaction the epoch
    /// that the restore which installed the database reserved (``confirmReservedEpoch(_:nowMilliseconds:)``), which
    /// signs with `signingKeys`. A release needs a complete chain (R2 plan §6, m3e-design decision 3): the owner
    /// confirmed the inventory, it names at least one copy, every copy is fenced and its tail imported, and the
    /// owner settled the restore's deliveries and reminders. When the restore read Core's evidence journal, the
    /// release reads the journal in `journal` again first, which must end at the head the review read last, and needs
    /// the history to hold every ledger fact the journal witnessed after the cut (R2-DEC-32). Every release also needs
    /// the history to hold every fact Core verified in the devices' evidence for the restore that installed the
    /// database, whichever restore it releases, since that restore's epoch is the one confirmed. The last release makes
    /// the ledger the writer of the journal that the restore which installed the database read, at the head its review
    /// read last (``adoptWitnessedJournal(_:nowMilliseconds:)``), or, when the owner made that restore without
    /// reading the journal, begins a new one in its place (``replaceUnwitnessedJournal(_:nowMilliseconds:)``).
    /// Admission stays closed. It runs while no host runs and starts no writer; the host serves again with the release
    /// once it starts.
    ///
    /// A re-anchor run (LedgerReanchor.swift) is released when every copy its confirmed inventory names, if any, is
    /// fenced or attested stopped, under the same settlements, witness and device evidence; its confirmation first
    /// opens the run's new key, which `signingKeys` must hold, where the lost key ends, and signs the proof devices
    /// verify once the epoch is confirmed.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` naming what is outstanding, when no such restore holds the
    ///   ledger, when the journal is needed and `journal` is nil, or when it holds entries after the head the review
    ///   read; ``CoreJournalError`` when the journal cannot be read again, does not verify or lacks that head;
    ///   ``CoreLedgerError/signerUnavailable`` when the confirmation needs a key `signingKeys` does not hold, in which
    ///   case nothing is released.
    @discardableResult
    public static func releaseRestore(
        storage: LisaStorage, restore: RestoreID? = nil, signingKeys: [SoftwareP256SigningKey],
        settings: CoreLedgerSettings = CoreLedgerSettings(), journal: CoreJournalDirectory? = nil,
        nowMilliseconds now: Int64
    ) throws -> CoreRecoveryRelease {
        let ledger = CoreLedger(reviewing: storage, signingKeys: signingKeys, settings: settings)
        let checked = try ledger.checkWitnessForRelease(restore, directory: journal)
        return try storage.ledgerWrite { session, _ -> CoreRecoveryRelease in
            try requireNotFenced(session)
            let review = try ledger.heldReview(session, checked.restore)
            guard review.witness?.head == checked.head else {
                throw CoreLedgerError.invalidRequest(
                    "the witness of \(review.runName) changed while the journal was read: release again")
            }
            var outstanding = review.outstanding
            let installed = try ledger.installedRestore(session)
            if let installed, installed != review.hold.restore {
                outstanding += CoreDeviceEvidence.outstanding(try ledger.deviceEvidence(session, run: installed))
            }
            guard outstanding.isEmpty, let settlement = review.deliverySettlement else {
                throw CoreLedgerError.invalidRequest(
                    "\(review.runName) cannot be released yet: " + outstanding.joined(separator: "; "))
            }
            let position = try ledger.identity(session).position
            var basis: String
            if let reanchor = review.reanchor {
                let fenced = review.copies.filter { $0.state == .fenced }.count
                basis =
                    "re-anchor of Core signing key \(reanchor.lostKeyID.hex), lost, to \(reanchor.newKeyID.hex): "
                    + (review.copies.isEmpty
                        ? "the confirmed inventory names no other copy"
                        : "all \(review.copies.count) copies of the confirmed inventory settled, \(fenced) fenced and "
                            + "\(review.copies.count - fenced) attested stopped")
                    + ", the history held through position \(position); deliveries settled as " + settlement.rawValue
            } else {
                basis =
                    "complete fenced chain: all \(review.copies.count) copies of the confirmed inventory fenced and "
                    + "their tails imported, the history holding them through position \(position); deliveries settled "
                    + "as " + settlement.rawValue
            }
            switch review.witness?.mode {
            case .journal?:
                basis +=
                    "; the history holding every fact the evidence journal witnessed after "
                    + (review.reanchor == nil ? "the cut" : "the ledger's last entry") + ", through entry "
                    + "\(review.witness?.head?.sequence ?? 0)"
            case .unwitnessed?:
                basis +=
                    "; " + (review.reanchor == nil ? "restored" : "re-anchored")
                    + " without reading the evidence journal, by the owner's choice"
            case .noJournal?, nil: break
            }
            if let installed {
                let devices = Set(try ledger.deviceEvidence(session, run: installed).map(\.installation)).count
                if devices > 0 {
                    basis +=
                        "; the history holding every verified fact of the evidence \(devices) "
                        + (devices == 1 ? "device" : "devices") + " reported"
                }
            }
            try session.query(
                "UPDATE ledger_coverage SET released_ms = ?, basis = ? WHERE restore_id = ? AND released_ms IS NULL",
                [.integer(now), .text(basis), .blob(review.hold.restore.bytes)])
            try ledger.securityEvent(
                session, kind: "recovery_released", recorded: review.hold.source.manifestDigest, nowMilliseconds: now)
            var confirmation: CoreEpochConfirmation?
            var adopted: CoreJournalRecord?
            var replaced: CoreJournalRecord?
            var reanchored: CoreReanchor?
            if try !ledger.isHeld(session) {
                confirmation = try ledger.confirmReservedEpoch(session, nowMilliseconds: now)
                adopted = try ledger.adoptWitnessedJournal(session, nowMilliseconds: now)
                replaced = try ledger.replaceUnwitnessedJournal(session, nowMilliseconds: now)
                if let installed { reanchored = try ledger.reanchor(session, installed) }
            }
            guard let after = try ledger.review(session, review.hold.restore) else {
                throw CoreLedgerError.corrupt("restore row")
            }
            return CoreRecoveryRelease(
                review: after, basis: basis, confirmation: confirmation, adoptedJournal: adopted,
                replacedJournal: replaced, reanchor: reanchored)
        }
    }

    /// Confirms, in the caller's transaction and once no restore holds the ledger, the epoch that the restore which
    /// installed the database reserved: coverage becomes complete, and the epoch starts at a newly reserved position
    /// with every earlier epoch an ancestor whose history the review accounted for, the current roster republished
    /// in it and a recovery head signed with Core's current key that names the empty replay manifest. Nothing
    /// remains to replay: every copy's tail is in the history. When a re-anchor run installed the database, its new key
    /// opens first, where the lost key ends (``openReanchoredKey(_:_:)``), so that the new key signs the epoch's roster
    /// and head, and the proof is signed and checked once they are stored
    /// (``signReanchorProof(_:_:position:prior:statements:nowMilliseconds:)``).
    func confirmReservedEpoch(_ session: SQLiteSession, nowMilliseconds now: Int64) throws -> CoreEpochConfirmation {
        guard let installed = try installedRestore(session),
            let bytes = try session.query(
                "SELECT reserved_epoch FROM ledger_restores WHERE restore_id = ?", [.blob(installed.bytes)]
            ).first?[0].blob
        else { throw CoreLedgerError.corrupt("no restore installed the database") }
        let epoch = try RecoveryEpoch(bytes: bytes)
        guard try session.query("SELECT 1 FROM ledger_epochs WHERE epoch = ?", [.blob(epoch.bytes)]).isEmpty else {
            throw CoreLedgerError.corrupt("the reserved epoch is confirmed already")
        }
        var reanchored: (reanchor: CoreReanchor, position: Int64, prior: VerifiedTrust, statements: [SignerContinuity])?
        if let reanchor = try reanchor(session, installed) {
            let prior = try currentTrust(session)
            let statements = try lineageContinuity(session)
            let position = try openReanchoredKey(session, reanchor)
            reanchored = (reanchor, position, prior, statements)
        }
        try session.query("UPDATE ledger_identity SET coverage_complete = 1 WHERE singleton = 1")
        try startEpoch(
            session, epoch, supersedingCurrent: false,
            replayManifestDigest: Self.emptyReplayManifestDigest(dataset: identity(session).dataset, epoch: epoch),
            nowMilliseconds: now)
        if let reanchored {
            try signReanchorProof(
                session, reanchored.reanchor, position: reanchored.position, prior: reanchored.prior,
                statements: reanchored.statements, nowMilliseconds: now)
        }
        let identity = try identity(session)
        try securityEvent(session, kind: "recovery_epoch_confirmed", nowMilliseconds: now)
        return CoreEpochConfirmation(
            epoch: epoch, confirmation: identity.headConfirmation, startPosition: identity.epochStart)
    }

    /// The digest of the replay manifest a confirmation names when a complete fenced chain accounts for the whole
    /// history: the manifest of the dataset and the confirmed epoch without entries, nothing to replay, as the
    /// canonical object `{"dataset", "entries": [], "epoch", "format": "lisa-replay-manifest-1"}` under its own
    /// purpose. A manifest with entries keeps this form.
    public static func emptyReplayManifestDigest(dataset: DatasetID, epoch: RecoveryEpoch) -> Digest256 {
        Digest256.of(
            CanonicalJSON.encode(
                .object([
                    "dataset": .id(dataset), "entries": .array([]), "epoch": .id(epoch),
                    "format": .string("lisa-replay-manifest-1"),
                ])), purpose: replayManifestPurpose)
    }

    static let replayManifestPurpose = SigningPurpose(fixed: "lisa-replay-manifest-v1")

    // MARK: Admission

    /// Opens or closes ordinary admission as the owner decides (R2-DEC-21) and says whether it changed. Admission
    /// opens only once no restore holds the ledger, no device's evidence after a release contained Core, and coverage
    /// is complete; it closes at any time.
    ///
    /// - Throws: ``CoreLedgerError/recoveryHeld`` when opening while a restore holds the ledger, and
    ///   ``CoreLedgerError/invalidRequest(_:)`` when opening while Core is contained or coverage is incomplete.
    @discardableResult
    public static func setAdmission(storage: LisaStorage, open: Bool, nowMilliseconds now: Int64) throws -> Bool {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerWrite { session, _ in
            try requireNotFenced(session)
            let identity = try ledger.identity(session)
            if open {
                try ledger.requireNotHeld(session)
                guard try !ledger.isContained(session) else {
                    throw CoreLedgerError.invalidRequest(
                        "a device's evidence after the release shows history the ledger lacks: admission stays closed "
                            + "until the owner settles it")
                }
                guard identity.coverageComplete else {
                    throw CoreLedgerError.invalidRequest("coverage is incomplete: admission stays closed")
                }
            }
            guard identity.admissionOpen != open else { return false }
            try session.query(
                "UPDATE ledger_identity SET admission_open = ? WHERE singleton = 1", [.integer(open ? 1 : 0)])
            try ledger.securityEvent(
                session, kind: open ? "admission_opened" : "admission_closed", nowMilliseconds: now)
            return true
        }
    }
}
