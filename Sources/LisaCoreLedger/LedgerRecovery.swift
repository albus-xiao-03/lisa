// Recovery epochs (R2 plan §6, R2-DEC-09): a new epoch starts at a newly reserved position, after every statement
// of the current key, so its first roster and recovery head are signed by the open key. The head names every earlier
// epoch, as an ancestor whose decisions the new baseline accounts for or as superseded, and the replay manifest the
// epoch's admission follows. Identities, decisions, tombstones and revocations carry over unchanged.

import Foundation
import LisaSQLite
import LisaSyncProtocol

extension CoreLedger {
    /// Starts a new recovery epoch. With `supersedingCurrent` the current epoch is recorded as superseded rather
    /// than continued: devices then treat its decisions as evidence to look up again, not as part of the baseline.
    @discardableResult
    public func beginEpoch(
        supersedingCurrent superseding: Bool, replayManifestDigest: Digest256, nowMilliseconds now: Int64
    ) throws -> RecoveryEpoch {
        let epoch = RecoveryEpoch.random()
        try storage.ledgerWrite { session, _ in
            try startEpoch(
                session, epoch, supersedingCurrent: superseding, replayManifestDigest: replayManifestDigest,
                nowMilliseconds: now)
        }
        trustCache.withLock { $0 = nil }
        return epoch
    }

    /// Starts `epoch`, which no epoch of the ledger names, in the caller's transaction: at a newly reserved position,
    /// with the next head confirmation, the current roster republished in it and a recovery head that names every
    /// earlier epoch as an ancestor or as superseded. The caller clears the trust cache once the transaction commits.
    func startEpoch(
        _ session: SQLiteSession, _ epoch: RecoveryEpoch, supersedingCurrent superseding: Bool,
        replayManifestDigest: Digest256, nowMilliseconds now: Int64
    ) throws {
        let identity = try identity(session)
        let start = try nextPosition(session)
        let confirmation = identity.headConfirmation + 1
        try session.query(
            "UPDATE ledger_epochs SET superseded = ? WHERE epoch = ?",
            [.integer(superseding ? 1 : 0), .blob(identity.epoch.bytes)])
        try session.query(
            """
            INSERT INTO ledger_epochs (epoch, ordinal, confirmation, start_position, superseded, started_ms)
            VALUES (?, (SELECT MAX(ordinal) + 1 FROM ledger_epochs), ?, ?, 0, ?)
            """, [.blob(epoch.bytes), .integer(confirmation), .integer(start), .integer(now)])
        try session.query(
            "UPDATE ledger_identity SET epoch = ?, head_confirmation = ?, epoch_start = ? WHERE singleton = 1",
            [.blob(epoch.bytes), .integer(confirmation), .integer(start)])
        var ancestors = [RecoveryEpoch]()
        var superseded = [RecoveryEpoch]()
        for row in try session.query(
            "SELECT epoch, superseded FROM ledger_epochs WHERE epoch != ? ORDER BY ordinal", [.blob(epoch.bytes)])
        {
            guard let bytes = row[0].blob else { throw CoreLedgerError.corrupt("epoch row") }
            if row[1].integer == 1 {
                superseded.append(try RecoveryEpoch(bytes: bytes))
            } else {
                ancestors.append(try RecoveryEpoch(bytes: bytes))
            }
        }
        let roster = try publishRoster(session, members: currentRoster(session).body.members, nowMilliseconds: now)
        try storeHead(
            session,
            RecoveryHeadBody(
                dataset: identity.dataset, epoch: epoch, confirmation: confirmation,
                ancestors: Array(ancestors.suffix(64)), superseded: Array(superseded.sorted().suffix(64)),
                rosterVersion: roster.body.version, rosterDigest: roster.body.digest,
                replayManifestDigest: replayManifestDigest, issuedMilliseconds: now,
                signerKeyID: signerKeyID(session)))
    }
}
