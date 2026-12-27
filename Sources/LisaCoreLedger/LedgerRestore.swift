// Restores held for review (R2 plan §6, R2-DEC-27). A Core database that a restore installs from a verified backup
// comes back held: in the transaction that holds it, Core records the restore with the backup's cut and a fresh
// recovery epoch reserved at once, holds three coverage scopes until a review records why each may be released, closes
// admission, retires every member credential the backup carried, and invalidates the bootstrap grants and the
// introductions the backup left open. While a restore holds the ledger, nothing is published and no position is
// reserved: every path that signs a roster or a recovery head, or takes a position, refuses with
// ``CoreLedgerError/recoveryHeld``, and no member authenticates. The same transaction records what the evidence journal
// witnessed after the backup's cut (LedgerWitness.swift).

import Foundation
import LisaCrypto
import LisaSQLite
import LisaStore
import LisaSyncProtocol

/// Names one restore of a Core backup, from the restore's intent to the review that releases it. Its kind,
/// ``RestoreKind``, is the protocol's, since devices name a recovery run by it.
public typealias RestoreID = SyncID<RestoreKind>

extension CoreBackupManifestBody {
    /// The digest a restore records of the manifest it verified: SHA-256 over the domain-separated canonical body, so
    /// that it names what the manifest states, whichever signature carries it.
    public var digest: Digest256 { Digest256.of(canonicalBytes, purpose: Self.digestPurpose) }

    static let digestPurpose = SigningPurpose(fixed: "lisa-core-backup-manifest-digest-v1")
}

/// The cut of a verified Core backup that a restore installs, and the keys that vouched for it.
public struct CoreRestoreSource: Hashable, Sendable {
    /// The digest of the verified manifest (``CoreBackupManifestBody/digest``).
    public let manifestDigest: Digest256
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let headConfirmation: Int64
    /// Core's change-log head at the cut.
    public let position: Int64
    public let rosterVersion: Int64
    public let rosterDigest: Digest256
    /// When the backup was taken, in milliseconds since 1970.
    public let createdMilliseconds: Int64
    /// Core's current signing key at the cut: the key that signed the manifest.
    public let signerKeyID: KeyID
    /// The Core signing key, held apart from the backup, that vouched for it.
    public let anchorKeyID: KeyID

    /// The cut that `verification` established.
    public init(_ verification: CoreBackupVerification) {
        let body = verification.body
        self.init(
            manifestDigest: body.digest, dataset: body.dataset, epoch: body.epoch,
            headConfirmation: body.headConfirmation, position: body.position, rosterVersion: body.rosterVersion,
            rosterDigest: body.rosterDigest, createdMilliseconds: body.createdMilliseconds,
            signerKeyID: body.signerKeyID, anchorKeyID: verification.anchor)
    }

    init(
        manifestDigest: Digest256, dataset: DatasetID, epoch: RecoveryEpoch, headConfirmation: Int64, position: Int64,
        rosterVersion: Int64, rosterDigest: Digest256, createdMilliseconds: Int64, signerKeyID: KeyID,
        anchorKeyID: KeyID
    ) {
        self.manifestDigest = manifestDigest
        self.dataset = dataset
        self.epoch = epoch
        self.headConfirmation = headConfirmation
        self.position = position
        self.rosterVersion = rosterVersion
        self.rosterDigest = rosterDigest
        self.createdMilliseconds = createdMilliseconds
        self.signerKeyID = signerKeyID
        self.anchorKeyID = anchorKeyID
    }
}

/// What a restore holds until a review releases it (R2 plan §6): the identities, the content and the submissions that
/// devices may hold beyond the restored cut.
public enum CoreCoverageScope: String, CaseIterable, Hashable, Sendable {
    case identity, content, submission
}

/// One scope's coverage under a restore.
public struct CoreCoverage: Hashable, Sendable {
    public let scope: CoreCoverageScope
    /// The last position verified for the scope: the restored cut's head until a review extends it.
    public let verifiedThrough: Int64
    /// When a review released the scope, or nil while the scope is held.
    public let releasedMilliseconds: Int64?
    /// Why the review released the scope, or nil while the scope is held.
    public let basis: String?

    /// Whether the scope is still held.
    public var isHeld: Bool { releasedMilliseconds == nil }
}

/// A restore that holds the ledger: the cut it installed, the fresh epoch it reserved and its coverage.
public struct CoreRecoveryHold: Hashable, Sendable {
    public let restore: RestoreID
    public let source: CoreRestoreSource
    /// The fresh recovery epoch reserved at the restore. Nothing is published in it, or in any epoch, until a review
    /// confirms it.
    public let reservedEpoch: RecoveryEpoch
    /// When the restore held the ledger, in milliseconds since 1970.
    public let restoredMilliseconds: Int64
    /// The coverage of every scope, in ``CoreCoverageScope`` order.
    public let coverage: [CoreCoverage]
    /// Whether the hold is a re-anchor run's (LedgerReanchor.swift), which holds the ledger at its own head as a
    /// restore holds a restored one, rather than a restore's.
    public let isReanchorRun: Bool

    /// The scopes still held, in ``CoreCoverageScope`` order.
    public var heldScopes: [CoreCoverageScope] { coverage.filter(\.isHeld).map(\.scope) }
}

extension CoreLedger {
    // MARK: Holding a restore

    /// Holds the ledger of `storage`, a database that a restore has just installed from the backup `source`
    /// describes, for review (R2 plan §6). In one transaction it records the restore with the backup's cut and
    /// `reservedEpoch`, a fresh epoch that no epoch or restore of the ledger names, as the restore that installed the
    /// database; holds the identity, content and submission coverage, each verified through the cut's head; closes
    /// the ledger for review (``closeForReview(_:restore:nowMilliseconds:)``); records a security event naming the
    /// manifest's digest; and records `witness`, what the restore read of the backup's evidence journal
    /// (``CoreRestore/readWitness(of:journal:nowMilliseconds:)``), whose prefix the ledger's journal record must be.
    /// The record stays at the prefix while a restore holds the ledger; the last release adopts the journal the restore
    /// read, or begins a new one when the owner restored without it. Without `witness`, no witness is recorded, as by a
    /// restore before R2-DEC-32: the review then checks nothing against the journal, and Core starts with that journal
    /// only if nothing follows the prefix.
    ///
    /// The ledger must hold exactly the cut: the source's dataset, epoch, confirmed head, position and current roster,
    /// with the backup's signer as Core's current signing key. Holding the same restore again with the same source and
    /// epoch changes nothing and returns the hold, so that an interrupted restore can resume. It holds no signing key
    /// and signs nothing; `storage` must be migrated to the newest schema.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when the ledger does not hold the cut, when `reservedEpoch` is
    ///   already known to the ledger, when `restore` already holds another cut or epoch, or when the ledger's journal
    ///   record is not the prefix `witness` names.
    @discardableResult
    public static func holdRestored(
        storage: LisaStorage, restore: RestoreID, reservedEpoch: RecoveryEpoch, source: CoreRestoreSource,
        witness: CoreRestoreWitnessReading? = nil, nowMilliseconds now: Int64
    ) throws -> CoreRecoveryHold {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerWrite { session, _ -> CoreRecoveryHold in
            if let held = try ledger.hold(session, restore) {
                guard held.source == source, held.reservedEpoch == reservedEpoch else {
                    throw CoreLedgerError.invalidRequest("restore \(restore.text) already holds another cut or epoch")
                }
                return held
            }
            try ledger.requireCut(session, source)
            guard
                try session.query(
                    "SELECT 1 FROM ledger_epochs WHERE epoch = ? UNION ALL SELECT 1 FROM ledger_restores "
                        + "WHERE reserved_epoch = ?", [.blob(reservedEpoch.bytes), .blob(reservedEpoch.bytes)]
                ).isEmpty
            else { throw CoreLedgerError.invalidRequest("the reserved epoch is already known to the ledger") }
            try session.query(
                """
                INSERT INTO ledger_restores (restore_id, manifest_digest, source_epoch, source_confirmation,
                    source_position, source_roster_version, source_roster_digest, source_created_ms, signer_key_id,
                    anchor_key_id, reserved_epoch, restored_ms)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .blob(restore.bytes), .blob(source.manifestDigest.bytes), .blob(source.epoch.bytes),
                    .integer(source.headConfirmation), .integer(source.position), .integer(source.rosterVersion),
                    .blob(source.rosterDigest.bytes), .integer(source.createdMilliseconds),
                    .text(source.signerKeyID.hex), .text(source.anchorKeyID.hex), .blob(reservedEpoch.bytes),
                    .integer(now),
                ])
            for scope in CoreCoverageScope.allCases {
                try session.query(
                    "INSERT INTO ledger_coverage (restore_id, scope, verified_through) VALUES (?, ?, ?)",
                    [.blob(restore.bytes), .text(scope.rawValue), .integer(source.position)])
            }
            try session.query(
                "UPDATE ledger_identity SET installed_restore = ? WHERE singleton = 1", [.blob(restore.bytes)])
            try ledger.closeForReview(session, restore: restore, nowMilliseconds: now)
            try ledger.securityEvent(
                session, kind: "backup_restored", recorded: source.manifestDigest, nowMilliseconds: now)
            if let witness {
                try ledger.recordWitness(session, restore: restore, reading: witness, nowMilliseconds: now)
            }
            guard let held = try ledger.hold(session, restore) else { throw CoreLedgerError.corrupt("restore row") }
            return held
        }
    }

    /// Closes the ledger for the review of `restore`, in the caller's transaction: closes admission and marks
    /// coverage incomplete; retires every member credential; closes open invitations and the introductions that are
    /// open or wait for the owner as invalidated, dropping their token hashes, bootstrap challenges, requests and
    /// pending answers; drops every stored enrollment result, which would answer a retry as enrolled with a credential
    /// the review retired; and consumes every fence the database records, naming `restore`: the fences kept the copy
    /// they were recorded in from writing, and this database is no longer that copy but the one under review. Devices'
    /// recovery challenges go too: each review issues its own. A restore closes the database it installs, and an
    /// imported tail is closed again before it is installed.
    func closeForReview(_ session: SQLiteSession, restore: RestoreID, nowMilliseconds now: Int64) throws {
        try session.query("UPDATE ledger_identity SET coverage_complete = 0, admission_open = 0 WHERE singleton = 1")
        try session.query(
            "UPDATE ledger_member_credentials SET retired_ms = ? WHERE retired_ms IS NULL", [.integer(now)])
        try session.query(
            """
            DELETE FROM ledger_enrollment_challenges WHERE purpose = 'bootstrap' AND enrollment_id IN (
                SELECT enrollment_id FROM ledger_enrollments WHERE state = 'open')
            """)
        try session.query(
            """
            UPDATE ledger_enrollments SET state = 'invalidated', closed_ms = ?, token_hash = NULL
            WHERE state = 'open'
            """, [.integer(now)])
        try session.query(
            """
            UPDATE ledger_introductions SET state = 'invalidated', closed_ms = ?, request = NULL, pending = NULL,
                leaf_not_after_ms = NULL
            WHERE state IN ('open', 'pending')
            """, [.integer(now)])
        try session.query("UPDATE ledger_enrollments SET result = NULL WHERE result IS NOT NULL")
        try session.query("UPDATE ledger_introductions SET result = NULL WHERE result IS NOT NULL")
        try session.query(
            "UPDATE ledger_fences SET consumed_ms = ?, consumed_by = ? WHERE consumed_ms IS NULL",
            [.integer(now), .blob(restore.bytes)])
        try session.query("DELETE FROM ledger_recovery_challenges")
    }

    /// The newest restore that still holds the ledger, or nil when no restore does. The newest is the one the database
    /// recorded last, whatever the clocks of the machines that ran the restores read.
    public func recoveryHold() throws -> CoreRecoveryHold? {
        try storage.ledgerRead { session, _ in try recoveryHold(session) }
    }

    /// Whether a restore holds the ledger: until a review releases every scope it holds, Core publishes nothing,
    /// reserves no position and serves devices only to take their evidence.
    public func isHeld() throws -> Bool {
        try storage.ledgerRead { session, _ in try isHeld(session) }
    }

    func isHeld(_ session: SQLiteSession) throws -> Bool {
        try session.query("SELECT EXISTS (SELECT 1 FROM ledger_coverage WHERE released_ms IS NULL)").first?.first?
            .integer == 1
    }

    /// Refuses while a restore holds the ledger. Every path that reserves a position or signs a roster or a recovery
    /// head checks it in its own transaction.
    func requireNotHeld(_ session: SQLiteSession) throws {
        if try isHeld(session) { throw CoreLedgerError.recoveryHeld }
    }

    func recoveryHold(_ session: SQLiteSession) throws -> CoreRecoveryHold? {
        guard
            let bytes = try session.query(
                """
                SELECT restore_id FROM ledger_restores
                WHERE EXISTS (
                    SELECT 1 FROM ledger_coverage
                    WHERE ledger_coverage.restore_id = ledger_restores.restore_id AND released_ms IS NULL)
                ORDER BY rowid DESC LIMIT 1
                """
            ).first?[0].blob
        else { return nil }
        return try hold(session, RestoreID(bytes: bytes))
    }

    /// The restore `restore` with its coverage, or nil when the ledger records no such restore.
    func hold(_ session: SQLiteSession, _ restore: RestoreID) throws -> CoreRecoveryHold? {
        guard
            let row = try session.query(
                """
                SELECT manifest_digest, source_epoch, source_confirmation, source_position, source_roster_version,
                    source_roster_digest, source_created_ms, signer_key_id, anchor_key_id, reserved_epoch, restored_ms,
                    EXISTS (SELECT 1 FROM ledger_reanchors AS run WHERE run.restore_id = ledger_restores.restore_id)
                FROM ledger_restores WHERE restore_id = ?
                """, [.blob(restore.bytes)]
            ).first
        else { return nil }
        guard let manifest = row[0].blob, let epoch = row[1].blob, let confirmation = row[2].integer,
            let position = row[3].integer, let version = row[4].integer, let rosterDigest = row[5].blob,
            let created = row[6].integer, let signer = row[7].text, let anchor = row[8].text,
            let reserved = row[9].blob, let restored = row[10].integer
        else { throw CoreLedgerError.corrupt("restore row") }
        let rows = try session.query(
            "SELECT scope, verified_through, released_ms, basis FROM ledger_coverage WHERE restore_id = ?",
            [.blob(restore.bytes)])
        var coverage = [CoreCoverage]()
        for scope in CoreCoverageScope.allCases {
            guard let row = rows.first(where: { $0[0].text == scope.rawValue }), let through = row[1].integer else {
                throw CoreLedgerError.corrupt("coverage of a restore")
            }
            coverage.append(
                CoreCoverage(
                    scope: scope, verifiedThrough: through, releasedMilliseconds: row[2].integer, basis: row[3].text))
        }
        return CoreRecoveryHold(
            restore: restore,
            source: CoreRestoreSource(
                manifestDigest: try Digest256(bytes: manifest), dataset: try identity(session).dataset,
                epoch: try RecoveryEpoch(bytes: epoch), headConfirmation: confirmation, position: position,
                rosterVersion: version, rosterDigest: try Digest256(bytes: rosterDigest), createdMilliseconds: created,
                signerKeyID: try KeyID(hex: signer), anchorKeyID: try KeyID(hex: anchor)),
            reservedEpoch: try RecoveryEpoch(bytes: reserved), restoredMilliseconds: restored, coverage: coverage,
            isReanchorRun: row[11].integer == 1)
    }

    /// Refuses unless the ledger holds exactly the cut `source` describes, with the backup's signer as Core's current
    /// signing key.
    func requireCut(_ session: SQLiteSession, _ source: CoreRestoreSource) throws {
        let identity = try identity(session)
        let roster = try currentRoster(session).body
        let signer = try currentKeyID(session)
        let differences: [(Bool, String)] = [
            (identity.dataset == source.dataset, "dataset"), (identity.epoch == source.epoch, "epoch"),
            (identity.headConfirmation == source.headConfirmation, "confirmed head"),
            (identity.position == source.position, "position"),
            (identity.rosterVersion == source.rosterVersion, "roster version"),
            (roster.digest == source.rosterDigest, "roster"),
            (signer == source.signerKeyID, "current signing key"),
        ]
        if let difference = differences.first(where: { !$0.0 }) {
            throw CoreLedgerError.invalidRequest(
                "the database does not hold the backup's cut: its \(difference.1) differs")
        }
    }
}
