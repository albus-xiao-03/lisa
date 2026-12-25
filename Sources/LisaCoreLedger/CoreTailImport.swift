// Importing a fenced copy's tail into the restored Core under review (R2 plan §6: "Admit a late authenticated tail only
// through the same fencing, lineage and quarantine checks"). The statement names the tail beside it; the tail verifies
// as a Core backup from the first signing key of the restored history, which every copy of that history holds, and the
// statement verifies with the key that signed the tail. The tail must record the fence the statement names at its
// head, and its history, signing keys included, must hold the restored history or be held by it; a tail that competes
// is refused and recorded.
// A tail that extends the restored history is copied, held and installed in its place by the host, which keeps the
// import's progress, so these steps can be repeated after an interruption; a tail the restored history holds settles
// its copy where it stands.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaStore
import LisaSyncProtocol

/// A fenced copy's tail that verified against the restored ledger.
public struct CoreTailVerification: Hashable, Sendable {
    /// The statement, verified with the key that signed the tail, and its digest.
    public let statement: CoreFenceStatementBody
    public let statementDigest: Digest256
    /// The tail's backup, verified from the first signing key of the restored history.
    public let tail: CoreBackupVerification
    /// The tail's manifest file; its database lies beside it.
    public let manifest: URL
    /// How the tail relates to the restored history.
    public let relation: CoreTailRelation

    /// The tail's database file, beside its manifest.
    public var database: URL {
        manifest.deletingLastPathComponent().appendingPathComponent(tail.body.fileName)
    }
}

/// The steps of a tail's import that touch a database.
public enum CoreTailImport {
    /// Verifies the fence statement at `statement` and the tail beside it for the review that `live`, the restored
    /// database, holds: the statement must settle a copy of that review (``CoreLedger`` checks the dataset, the
    /// restore, the copy's challenge, the cut and that the statement's anchor is the first signing key of the restored
    /// history); the tail must verify from that key as a Core backup; the statement must verify with the tail's signer
    /// and describe the tail; the tail must record the statement's fence at its head; and its history, signing keys
    /// included, must hold the restored history or be held by it. A tail that competes with the restored history is
    /// recorded in `live` as a security event and refused; nothing else is written.
    ///
    /// - Throws: ``CoreBackupError`` when the statement or the tail cannot be read or does not verify, and
    ///   ``CoreLedgerError/invalidRequest(_:)`` when the statement settles no copy of the review, the tail does not
    ///   record its fence, or the histories compete.
    public static func verify(
        statement url: URL, live: LisaStorage, nowMilliseconds now: Int64, limits: ProtocolLimits = .standard
    ) throws -> CoreTailVerification {
        let (signed, manifest) = try CoreFence.readStatement(at: url)
        let statement = signed.body
        let reviewing = CoreLedger(readingFrom: live, settings: CoreLedgerSettings())
        try live.ledgerRead { session, _ in
            try CoreLedger.requireNotFenced(session)
            _ = try reviewing.statementTarget(session, statement)
        }
        let tail = try CoreBackup.verify(manifest: manifest, anchor: statement.anchorKeyID, limits: limits)
        guard let signer = tail.body.signingKeys.last, signer.keyID == statement.signerKeyID,
            tail.body.signerKeyID == statement.signerKeyID
        else { throw CoreBackupError.mismatch("the fence statement is not signed by the key that signed the tail") }
        do {
            try signed.verify(with: signer.key)
        } catch {
            throw CoreBackupError.mismatch(
                "the fence statement's signature does not verify with the key that signed the tail")
        }
        guard statement.tailDigest == tail.body.digest, statement.dataset == tail.body.dataset,
            statement.epoch == tail.body.epoch, statement.position == tail.body.position,
            statement.rosterVersion == tail.body.rosterVersion
        else { throw CoreBackupError.mismatch("the fence statement does not describe the tail beside it") }
        let database = manifest.deletingLastPathComponent().appendingPathComponent(tail.body.fileName)
        let relation = try CoreBackup.withDatabase(at: database, readOnly: true) { tailSession in
            try CoreLedger.requireTailFence(tailSession, statement)
            return try live.ledgerRead { session, _ in try CoreLedger.tailRelation(tail: tailSession, live: session) }
        }
        guard let relation else {
            try CoreLedger.recordTailFork(
                storage: live, statementDigest: statement.digest, tailDigest: tail.body.digest, nowMilliseconds: now)
            throw CoreLedgerError.invalidRequest(
                "the tail of copy \(statement.copy.text) competes with the restored history: neither holds the "
                    + "other. Nothing was imported, and the restore keeps holding the ledger")
        }
        return CoreTailVerification(
            statement: statement, statementDigest: statement.digest, tail: tail, manifest: manifest,
            relation: relation)
    }

    /// Holds the database at `database`, a copy of the tail that `verification` verified as extending the restored
    /// history, which no connection has open, in place of the restored database `live`, as
    /// ``CoreLedger/holdTail(staged:live:verification:nowMilliseconds:)`` describes. The copy is migrated to the newest
    /// schema first. When its only connection closes, SQLite checkpoints the write-ahead log into the file and removes
    /// the log and its shared memory; they must be gone, so that the file alone holds the review and can be renamed
    /// into place. Holding the same copy again returns its review.
    ///
    /// - Throws: what ``CoreLedger/holdTail(staged:live:verification:nowMilliseconds:)`` throws, a store error when
    ///   the copy cannot be opened or migrated, and ``CoreBackupError/file(_:)`` when its log stays after it closes.
    public static func hold(
        database: URL, verification: CoreTailVerification, live: LisaStorage, now: Date
    ) throws -> CoreRecoveryReview {
        let review = try openAndHold(database, verification, live, now)
        for suffix in ["-wal", "-shm"] where FileManager.default.fileExists(atPath: database.path + suffix) {
            throw CoreBackupError.file(
                "\(database.path)\(suffix) stayed after the staged tail closed: its log was not checkpointed")
        }
        return review
    }

    /// Opens `database`, holds the tail in it and returns the review; the connection closes when this returns.
    private static func openAndHold(
        _ database: URL, _ verification: CoreTailVerification, _ live: LisaStorage, _ now: Date
    ) throws -> CoreRecoveryReview {
        let staged = try LisaStorage.open(path: database.path, now: now)
        return try CoreLedger.holdTail(
            staged: staged, live: live, verification: verification,
            nowMilliseconds: Int64((now.timeIntervalSince1970 * 1000).rounded(.down)))
    }

    /// Settles the copy whose tail `verification` verified as a strict prefix of the restored history, in the restored
    /// database `live`: the tail's bytes are checked against its manifest again and the statement, the fence and the
    /// relation are checked again in the same transaction. Nothing is installed. Settling it again returns the review.
    ///
    /// - Throws: ``CoreBackupError/file(_:)`` when the tail changed after it was verified, and
    ///   ``CoreLedgerError/invalidRequest(_:)`` when the copy is no longer the statement's to settle or the tail is
    ///   not a prefix.
    public static func settle(verification: CoreTailVerification, live: LisaStorage, nowMilliseconds now: Int64)
        throws -> CoreRecoveryReview
    {
        guard verification.relation == .prefix else {
            throw CoreLedgerError.invalidRequest("the tail extends the restored history: it is installed, not settled")
        }
        let file = try CoreBackup.fileDigest(verification.database)
        guard file.bytes == verification.tail.body.fileBytes, file.digest == verification.tail.body.fileDigest else {
            throw CoreBackupError.file("the tail's database changed after it was verified")
        }
        return try CoreBackup.withDatabase(at: verification.database, readOnly: true) { tail in
            try CoreLedger.settlePrefixTail(storage: live, tail: tail, verification: verification, nowMilliseconds: now)
        }
    }
}
