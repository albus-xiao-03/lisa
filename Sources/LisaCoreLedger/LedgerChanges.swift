// Canonical batches, snapshots and history expiry (R2 plan §3.2, §3.3 "Proof" and "Snapshot"). A batch or page is
// signed by Core's current key and verified at its cut (R2-DEC-11): Core serves a cut only while its current key
// covers it, so a staged cut from before a rotation is abandoned and started again. Expired incremental history
// keeps each item's latest record, so any cut from the compaction horizon on stays complete.

import Foundation
import LisaSQLite
import LisaSyncProtocol

extension CoreLedger {
    /// The next change batch of `scope` after `after` in `epoch`, with at most `maximumRecords` records and within
    /// the batch byte bound. An earlier epoch, a cursor outside the current epoch or an expired cursor needs a
    /// snapshot.
    public func changes(
        scope: String, epoch: RecoveryEpoch, after: LogPosition, maximumRecords: Int, requester: InstallationID,
        nowMilliseconds now: Int64
    ) throws -> LedgerChangesReply {
        guard scope == settings.scope else { throw CoreLedgerError.invalidRequest("unknown scope") }
        return try storage.ledgerRead { session, _ in
            let identity = try identity(session)
            _ = try requireMember(session, requester)
            guard epoch == identity.epoch, after.value >= identity.epochStart,
                after.value >= identity.compactedThrough, after.value <= identity.position
            else { return .snapshotRequired }
            let rows = try session.query(
                "SELECT position, record FROM ledger_changes WHERE position > ? AND position <= ? ORDER BY position LIMIT ?",
                [.integer(after.value), .integer(identity.position), .integer(Int64(recordLimit(maximumRecords) + 1))])
            return .batch(
                try signedBatch(
                    session, identity: identity, after: after.value, cut: identity.position,
                    rows: rows, maximumRecords: maximumRecords, nowMilliseconds: now))
        }
    }

    /// A page of a consistent snapshot of `scope`: each item's latest record at or before the cut. A nil `cut`
    /// starts a new cut at the head. A cut Core can no longer serve completely, or sign under its current key, is
    /// unavailable.
    public func snapshot(
        scope: String, cut requested: LogPosition?, after: LogPosition, maximumRecords: Int,
        requester: InstallationID, nowMilliseconds now: Int64
    ) throws -> LedgerSnapshotReply {
        guard scope == settings.scope else { throw CoreLedgerError.invalidRequest("unknown scope") }
        return try storage.ledgerRead { session, _ in
            let identity = try identity(session)
            _ = try requireMember(session, requester)
            let cut = requested?.value ?? identity.position
            guard
                let keyStart = try session.query(
                    "SELECT from_position FROM ledger_signing_keys WHERE until_position IS NULL"
                ).first?[0].integer
            else { throw CoreLedgerError.corrupt("no current signing key") }
            guard cut <= identity.position, cut >= identity.epochStart, cut >= identity.compactedThrough,
                cut >= keyStart, after.value <= cut
            else { return .cutUnavailable }
            let rows = try session.query(
                """
                SELECT c.position, c.record FROM ledger_changes c
                WHERE c.kind IN ('entity', 'tombstone') AND c.position > ? AND c.position <= ?
                  AND NOT EXISTS (
                      SELECT 1 FROM ledger_changes d
                      WHERE d.entity_type = c.entity_type AND d.entity_id = c.entity_id
                        AND d.kind IN ('entity', 'tombstone') AND d.position > c.position AND d.position <= ?)
                ORDER BY c.position LIMIT ?
                """,
                [
                    .integer(after.value), .integer(cut), .integer(cut),
                    .integer(Int64(recordLimit(maximumRecords) + 1)),
                ])
            return .page(
                try signedBatch(
                    session, identity: identity, after: after.value, cut: cut, rows: rows,
                    maximumRecords: maximumRecords, nowMilliseconds: now))
        }
    }

    private func recordLimit(_ requested: Int) -> Int { min(max(requested, 1), limits.maximumBatchOperations) }

    /// The bytes of change records one batch may carry: the batch bound less room for the signed header and the
    /// framing. No single record is larger, since Core refuses any change whose item state would not fit.
    var recordBudget: Int { limits.maximumBatchBytes - 8 * 1024 }

    /// Signs a batch over the leading rows that fit the record and byte bounds. When rows remain, the batch ends at
    /// the last included record; otherwise it covers everything through the cut.
    private func signedBatch(
        _ session: SQLiteSession, identity: LedgerIdentity, after: Int64, cut: Int64, rows: [[SQLiteValue]],
        maximumRecords: Int, nowMilliseconds now: Int64
    ) throws -> Data {
        let limit = recordLimit(maximumRecords)
        let budget = recordBudget
        var records = [CanonicalValue]()
        var through = cut
        var used = 0
        for (index, row) in rows.enumerated() {
            guard row[0].integer != nil, let bytes = row[1].blob else { throw CoreLedgerError.corrupt("change row") }
            if index >= limit || (!records.isEmpty && used + bytes.count + 1 > budget) {
                through = rows[index - 1][0].integer ?? cut
                break
            }
            records.append(try CanonicalJSON.decode(bytes, limits: Self.stateJSONLimits))
            used += bytes.count + 1
        }
        let header = try ChangeBatchHeader(
            dataset: identity.dataset, epoch: identity.epoch, scope: settings.scope, after: LogPosition(after),
            through: LogPosition(through), cut: LogPosition(cut), count: Int64(records.count),
            recordsDigest: ChangeBatch.digest(ofRecords: records), issuedMilliseconds: now,
            signerKeyID: signerKeyID(session))
        return try ChangeBatch(header: sign(header, session), records: records).canonicalBytes
    }

    /// Expires incremental history older than the retention period: decision records and every record an item's
    /// later record (also expired) supersedes. Each item's latest record stays, so cuts from the horizon on remain
    /// complete; cursors before it recover from a snapshot. Returns the records removed. While a restore holds the
    /// ledger, its history is evidence for the review and nothing expires: it throws ``CoreLedgerError/recoveryHeld``.
    @discardableResult
    public func compact(nowMilliseconds now: Int64) throws -> Int {
        try storage.ledgerWrite { session, _ in
            try requireNotHeld(session)
            let identity = try identity(session)
            guard
                let horizon = try session.query(
                    "SELECT MAX(position) FROM ledger_changes WHERE committed_ms < ?",
                    [.integer(now - settings.retentionMilliseconds)]
                ).first?[0].integer, horizon > identity.compactedThrough
            else { return 0 }
            try session.query(
                "DELETE FROM ledger_changes WHERE position <= ? AND kind IN ('decision', 'removal')",
                [.integer(horizon)])
            var removed = session.changes
            try session.query(
                """
                DELETE FROM ledger_changes WHERE position <= ? AND kind IN ('entity', 'tombstone')
                  AND EXISTS (
                      SELECT 1 FROM ledger_changes d
                      WHERE d.entity_type = ledger_changes.entity_type AND d.entity_id = ledger_changes.entity_id
                        AND d.kind IN ('entity', 'tombstone') AND d.position > ledger_changes.position
                        AND d.position <= ?)
                """, [.integer(horizon), .integer(horizon)])
            removed += session.changes
            try session.query(
                "UPDATE ledger_identity SET compacted_through = ? WHERE singleton = 1", [.integer(horizon)])
            return removed
        }
    }
}
