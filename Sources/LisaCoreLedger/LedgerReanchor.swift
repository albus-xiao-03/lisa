// Re-anchoring Core after the loss of its signing key (R2 plan §6 "Lost signer"; R2-DEC-37). Once the private part of
// Core's current key is lost, nothing can sign a continuity statement for a successor (§4.5), and no copy of the
// dataset can extend the signed history any more. The owner re-anchors the database in place: a run that holds it at
// its own head as a restore holds a restored database (LedgerRestore.swift), with a fresh epoch reserved, the three
// coverage scopes held, admission closed, every member credential retired and the devices' evidence quarantined through
// the recovery routes. The run's review releases it once the owner confirmed the inventory of the dataset's other
// copies, which may name none, and settled each by its fence or by an attestation: a copy that holds only the lost key
// cannot extend the history. The last release closes the lost key's validity at a newly reserved position, opens the
// new key there without a continuity statement, confirms the run's epoch with a roster and a head the new key signs,
// and signs the proof that each device's `lisa-reanchor:2:` text names (LisaSyncProtocol, Reanchor.swift). From then on
// Core's trust is the current lineage: its keys from the newest re-anchor's on, and the continuity statements after it.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaStore
import LisaSyncProtocol
import LisaTrust

/// The record of a re-anchor run: the lost key, the new key and, once the run's release confirmed its epoch, where the
/// new key starts and the proof devices verify.
public struct CoreReanchor: Hashable, Sendable {
    /// The run, which holds the ledger as a restore does and which devices name in the recovery routes.
    public let run: RestoreID
    /// Core's current signing key when the run began, whose private part was lost.
    public let lostKeyID: KeyID
    /// The key that replaces it.
    public let newKey: P256PublicKey
    /// When the run held the ledger, in milliseconds since 1970.
    public let heldMilliseconds: Int64
    /// Where the lost key's validity ends and the new key's begins; nil until the release confirms the run.
    public let effectivePosition: Int64?
    /// The exact canonical bytes of the proof (``ReanchorProof``), which every text names by its length and SHA-256;
    /// nil until the release confirms the run.
    public let proof: Data?
    /// When the release confirmed the run, or nil.
    public let confirmedMilliseconds: Int64?

    public var newKeyID: KeyID { KeyID(newKey) }
    /// Whether the release confirmed the run, so that the proof exists.
    public var isConfirmed: Bool { proof != nil }
}

extension CoreLedger {
    // MARK: Holding a re-anchor

    /// Reads what the evidence journal witnessed after this ledger's own last entry, before a re-anchor holds anything,
    /// as a restore reads it after its backup's prefix (``CoreRestore/readWitness(of:journal:nowMilliseconds:)``): the
    /// prefix is the entry the ledger recorded publishing last, the journal is verified from the ledger's signing-key
    /// history, and every event of the entries after the prefix is read. A ledger that keeps no journal gives
    /// ``CoreRestoreWitnessMode/noJournal``, and the owner's choice to re-anchor without reading it
    /// ``CoreRestoreWitnessMode/unwitnessed``. Nothing is written.
    ///
    /// - Throws: ``CoreJournalError`` when the journal cannot be read or does not verify, when the directory holds
    ///   another journal, or when it lacks the ledger's last entry.
    public static func readReanchorWitness(
        storage: LisaStorage, journal choice: CoreRestoreJournalChoice, nowMilliseconds now: Int64
    ) throws -> CoreRestoreWitnessReading {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        let (dataset, keys, record) = try storage.ledgerRead { session, _ in
            (
                try ledger.identity(session).dataset, try ledger.keyHistory(session).map(\.key),
                try ledger.journalRecord(session)
            )
        }
        guard let record else {
            return CoreRestoreWitnessReading(
                mode: .noJournal, prefix: nil, head: nil, readMilliseconds: nil, events: [])
        }
        let prefix: CoreBackupJournal
        do {
            prefix = try CoreBackupJournal(
                journal: record.journal, sequence: record.sequence, digest: record.digest,
                cutPosition: record.cut?.position)
        } catch {
            throw CoreLedgerError.corrupt("the journal record: \(error)")
        }
        switch choice {
        case .unwitnessed:
            return CoreRestoreWitnessReading(
                mode: .unwitnessed, prefix: prefix, head: nil, readMilliseconds: nil, events: [])
        case .read(let directory):
            let tail = try readWitnessedTail(
                directory, dataset: dataset, keys: keys, journal: record.journal, after: record.sequence,
                digest: record.digest, named: "the entry this ledger recorded publishing last")
            return CoreRestoreWitnessReading(
                mode: .journal, prefix: prefix, head: tail.head, readMilliseconds: now, events: tail.events)
        }
    }

    /// Holds the ledger of `storage` for the re-anchor `run` after the private part of Core's current signing key,
    /// `lostKeyID`, was lost, so that `newKey` replaces it once the run's review releases it (R2 plan §6). It runs
    /// while no host runs. In one transaction it records the run as a restore of the ledger's own head, with
    /// `reservedEpoch`, a fresh epoch that no epoch or restore of the ledger names, the lost key as the cut's signer,
    /// the new key as the run's anchor and the digest of the run's record (``reanchorRecordDigest``) in place of a
    /// backup manifest's; records the re-anchor; holds the identity, content and submission coverage, each verified
    /// through the head; closes the ledger for review as a restore does
    /// (``closeForReview(_:restore:nowMilliseconds:)``); records a security event naming the run's record; and records
    /// `witness`, what the run read of the evidence journal after the ledger's last entry
    /// (``readReanchorWitness(storage:journal:nowMilliseconds:)``). Holding the same run again with the same keys and
    /// epoch changes nothing and returns the hold, so that an interrupted re-anchor can resume. It holds no signing key
    /// and signs nothing.
    ///
    /// - Throws: ``CoreLedgerError/recoveryHeld`` while a restore or another re-anchor holds the ledger;
    ///   ``CoreLedgerError/fenced(_:)`` when a fence keeps this copy from writing; and
    ///   ``CoreLedgerError/invalidRequest(_:)`` when a device's evidence after a release contained Core, when
    ///   `lostKeyID` is not Core's current key, when `newKey` is a key of the history already or the history holds
    ///   the most keys a roster carries, when `reservedEpoch` is known to the ledger, when the journal record is not
    ///   the prefix `witness` names, or when `run` holds another re-anchor or epoch.
    @discardableResult
    public static func holdReanchor(
        storage: LisaStorage, run: RestoreID, reservedEpoch: RecoveryEpoch, lostKeyID: KeyID, newKey: P256PublicKey,
        witness: CoreRestoreWitnessReading, nowMilliseconds now: Int64
    ) throws -> CoreRecoveryHold {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerWrite { session, _ -> CoreRecoveryHold in
            if let held = try ledger.hold(session, run) {
                guard let reanchor = try ledger.reanchor(session, run), reanchor.lostKeyID == lostKeyID,
                    reanchor.newKey == newKey, held.reservedEpoch == reservedEpoch
                else {
                    throw CoreLedgerError.invalidRequest(
                        "run \(run.text) already holds another restore, re-anchor or epoch")
                }
                return held
            }
            try requireNotFenced(session)
            try ledger.requireNotHeld(session)
            guard try !ledger.isContained(session) else {
                throw CoreLedgerError.invalidRequest(
                    "a device's evidence after a release shows history the ledger lacks: the owner settles that "
                        + "before Core is re-anchored")
            }
            let current = try ledger.currentKeyID(session)
            guard lostKeyID == current else {
                throw CoreLedgerError.invalidRequest(
                    "key \(lostKeyID.hex) is not Core's current signing key, \(current.hex): only the current key is "
                        + "re-anchored")
            }
            let history = try ledger.keyHistory(session)
            guard !history.contains(where: { $0.key == newKey || $0.keyID == KeyID(newKey) }) else {
                throw CoreLedgerError.invalidRequest("the new signing key is one of Core's keys already")
            }
            guard history.count < CoreJournal.maximumKeys else {
                throw CoreLedgerError.invalidRequest(
                    "Core's signing-key history holds \(history.count) keys, the most a roster carries")
            }
            guard
                try session.query(
                    "SELECT 1 FROM ledger_epochs WHERE epoch = ? UNION ALL SELECT 1 FROM ledger_restores "
                        + "WHERE reserved_epoch = ?", [.blob(reservedEpoch.bytes), .blob(reservedEpoch.bytes)]
                ).isEmpty
            else { throw CoreLedgerError.invalidRequest("the reserved epoch is already known to the ledger") }
            let identity = try ledger.identity(session)
            let roster = try ledger.currentRoster(session).body
            let record = reanchorRecordDigest(
                dataset: identity.dataset, run: run, epoch: identity.epoch, confirmation: identity.headConfirmation,
                position: identity.position, rosterVersion: roster.version, rosterDigest: roster.digest,
                lostKeyID: lostKeyID, newKey: newKey, reservedEpoch: reservedEpoch)
            try session.query(
                """
                INSERT INTO ledger_restores (restore_id, manifest_digest, source_epoch, source_confirmation,
                    source_position, source_roster_version, source_roster_digest, source_created_ms, signer_key_id,
                    anchor_key_id, reserved_epoch, restored_ms)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .blob(run.bytes), .blob(record.bytes), .blob(identity.epoch.bytes),
                    .integer(identity.headConfirmation), .integer(identity.position), .integer(roster.version),
                    .blob(roster.digest.bytes), .integer(now), .text(lostKeyID.hex), .text(KeyID(newKey).hex),
                    .blob(reservedEpoch.bytes), .integer(now),
                ])
            try session.query(
                """
                INSERT INTO ledger_reanchors (restore_id, lost_key_id, new_key, new_key_id, held_ms)
                VALUES (?, ?, ?, ?, ?)
                """,
                [
                    .blob(run.bytes), .text(lostKeyID.hex), .blob(newKey.spkiDER), .text(KeyID(newKey).hex),
                    .integer(now),
                ])
            for scope in CoreCoverageScope.allCases {
                try session.query(
                    "INSERT INTO ledger_coverage (restore_id, scope, verified_through) VALUES (?, ?, ?)",
                    [.blob(run.bytes), .text(scope.rawValue), .integer(identity.position)])
            }
            try session.query(
                "UPDATE ledger_identity SET installed_restore = ? WHERE singleton = 1", [.blob(run.bytes)])
            try ledger.closeForReview(session, restore: run, nowMilliseconds: now)
            try ledger.securityEvent(session, kind: "reanchor_held", recorded: record, nowMilliseconds: now)
            try ledger.recordWitness(
                session, restore: run, reading: witness, reanchor: true, nowMilliseconds: now)
            guard let held = try ledger.hold(session, run) else { throw CoreLedgerError.corrupt("restore row") }
            return held
        }
    }

    /// The digest that a re-anchor run records in place of a backup manifest's: SHA-256 under its own purpose over
    /// the canonical object that names the dataset, the run, the cut it holds (epoch, confirmation, position and
    /// roster), the lost key, the new key and the reserved epoch.
    public static func reanchorRecordDigest(
        dataset: DatasetID, run: RestoreID, epoch: RecoveryEpoch, confirmation: Int64, position: Int64,
        rosterVersion: Int64, rosterDigest: Digest256, lostKeyID: KeyID, newKey: P256PublicKey,
        reservedEpoch: RecoveryEpoch
    ) -> Digest256 {
        Digest256.of(
            CanonicalJSON.encode(
                .object([
                    "confirmation": .integer(confirmation), "dataset": .id(dataset), "epoch": .id(epoch),
                    "format": .string("lisa-reanchor-run-1"), "lost_key_id": .keyID(lostKeyID),
                    "new_key": .key(newKey), "position": .integer(position), "reserved_epoch": .id(reservedEpoch),
                    "roster_digest": .digest(rosterDigest), "roster_version": .integer(rosterVersion),
                    "run": .id(run),
                ])), purpose: reanchorRecordPurpose)
    }

    static let reanchorRecordPurpose = SigningPurpose(fixed: "lisa-reanchor-run-v1")

    /// Carries the re-anchor runs that the restored database, read through `live`, records into the staged tail's,
    /// written through `session`, keeping what the tail already records: a run that holds the restored database stays
    /// a re-anchor run once the tail of a copy that still held the lost key is installed in its place, and its last
    /// release opens its new key there.
    static func carryReanchors(from live: SQLiteSession, into session: SQLiteSession) throws {
        for row in try live.query(
            """
            SELECT restore_id, lost_key_id, new_key, new_key_id, held_ms, effective_position, proof, confirmed_ms
            FROM ledger_reanchors ORDER BY rowid
            """)
        {
            try session.query(
                """
                INSERT INTO ledger_reanchors (restore_id, lost_key_id, new_key, new_key_id, held_ms,
                    effective_position, proof, confirmed_ms)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT (restore_id) DO NOTHING
                """, row)
        }
    }

    // MARK: Reading re-anchors

    /// Every re-anchor the ledger records, newest first.
    public func reanchors() throws -> [CoreReanchor] {
        try storage.ledgerRead { session, _ in
            try session.query("SELECT restore_id FROM ledger_reanchors ORDER BY rowid DESC").map { row in
                guard let bytes = row[0].blob, let reanchor = try reanchor(session, RestoreID(bytes: bytes)) else {
                    throw CoreLedgerError.corrupt("re-anchor row")
                }
                return reanchor
            }
        }
    }

    /// The re-anchor that `run` records, or nil when the run is a restore or unknown.
    func reanchor(_ session: SQLiteSession, _ run: RestoreID) throws -> CoreReanchor? {
        guard
            let row = try session.query(
                """
                SELECT lost_key_id, new_key, held_ms, effective_position, proof, confirmed_ms FROM ledger_reanchors
                WHERE restore_id = ?
                """, [.blob(run.bytes)]
            ).first
        else { return nil }
        guard let lost = row[0].text, let key = row[1].blob, let held = row[2].integer else {
            throw CoreLedgerError.corrupt("re-anchor row")
        }
        return CoreReanchor(
            run: run, lostKeyID: try KeyID(hex: lost), newKey: try P256PublicKey(spkiDER: key),
            heldMilliseconds: held, effectivePosition: row[3].integer, proof: row[4].blob,
            confirmedMilliseconds: row[5].integer)
    }

    /// The new key of the re-anchor whose run still holds the ledger, or nil when none does. A host opens the held
    /// ledger with that key, since the lost key is gone and nothing is signed while the run holds the ledger.
    static func heldReanchorKeyID(_ session: SQLiteSession) throws -> KeyID? {
        try session.query("SELECT new_key_id FROM ledger_reanchors WHERE proof IS NULL").first?[0].text.map {
            try KeyID(hex: $0)
        }
    }

    // MARK: Confirming a re-anchor

    /// Opens the new key of `reanchor` in the transaction of its run's last release, before the run's epoch is
    /// confirmed: at a newly reserved position, the lost key's validity ends and the new key's begins, with no
    /// continuity statement, since the lost key cannot sign one. Returns the position.
    ///
    /// - Throws: ``CoreLedgerError/signerUnavailable`` when the release does not hold the new key's private part.
    func openReanchoredKey(_ session: SQLiteSession, _ reanchor: CoreReanchor) throws -> Int64 {
        guard try currentKeyID(session) == reanchor.lostKeyID else {
            throw CoreLedgerError.corrupt("the re-anchor's lost key is not Core's current key")
        }
        guard keys.withLock({ $0[reanchor.newKeyID] }) != nil else { throw CoreLedgerError.signerUnavailable }
        let position = try nextPosition(session)
        try session.query(
            "UPDATE ledger_signing_keys SET until_position = ? WHERE until_position IS NULL", [.integer(position)])
        try session.query(
            """
            INSERT INTO ledger_signing_keys (ordinal, key_id, public_key, from_position)
            VALUES ((SELECT MAX(ordinal) + 1 FROM ledger_signing_keys), ?, ?, ?)
            """, [.text(reanchor.newKeyID.hex), .blob(reanchor.newKey.spkiDER), .integer(position)])
        trustCache.withLock { $0 = nil }
        return position
    }

    /// Signs and stores the proof of `reanchor` in the transaction of its run's last release, once the run's epoch is
    /// confirmed with a roster and a head the new key signed: the lost key's end at `position`, `prior`'s epoch and
    /// the digests of the last rosters the lost key signed, at most ``ReanchorBody/maximumPriorRosters``, and Core's
    /// trust now, with the newest continuity statements of the old lineage, `statements`, for a device behind a
    /// rotation. Core verifies the proof from `prior`, the trust it held before the re-anchor, through the evaluator
    /// devices use, before anything is stored: a proof that Core itself could not verify is never served.
    @discardableResult
    func signReanchorProof(
        _ session: SQLiteSession, _ reanchor: CoreReanchor, position: Int64, prior: VerifiedTrust,
        statements: [SignerContinuity], nowMilliseconds now: Int64
    ) throws -> Data {
        let identity = try identity(session)
        let roster = try currentRoster(session)
        guard let head = try currentHead(session) else { throw CoreLedgerError.corrupt("the confirmation's head") }
        // Roster versions run from 1 without gaps, so the newest rows up to the prior roster are one per version.
        let rows = Array(
            try session.query(
                "SELECT version, digest FROM ledger_rosters WHERE version <= ? ORDER BY version DESC LIMIT ?",
                [.integer(prior.version), .integer(Int64(ReanchorBody.maximumPriorRosters))]
            ).reversed())
        guard let first = rows.first?[0].integer else {
            throw CoreLedgerError.corrupt("the rosters the lost key signed")
        }
        var digests = [Digest256]()
        for (index, row) in rows.enumerated() {
            guard row[0].integer == first + Int64(index), let digest = row[1].blob else {
                throw CoreLedgerError.corrupt("the rosters the lost key signed")
            }
            digests.append(try Digest256(bytes: digest))
        }
        guard first + Int64(digests.count) - 1 == prior.version, digests.last == prior.digest else {
            throw CoreLedgerError.corrupt("the rosters the lost key signed")
        }
        do {
            let body = try ReanchorBody(
                dataset: identity.dataset, epoch: identity.epoch, confirmation: identity.headConfirmation,
                lostKeyID: reanchor.lostKeyID, effectivePosition: LogPosition(position), priorEpoch: prior.epoch,
                priorRostersFrom: first, priorRosters: digests, rosterVersion: roster.body.version,
                rosterDigest: roster.body.digest, headDigest: ReanchorProof.confirmationDigest(head),
                issuedMilliseconds: now, signerKeyID: reanchor.newKeyID)
            let proof = try ReanchorProof(
                reanchor: sign(body, session),
                trust: TrustUpdate(
                    roster: roster, continuity: Array(statements.suffix(TrustUpdate.maximumContinuity)),
                    recoveryHead: head))
            let bytes = proof.canonicalBytes
            let device = MemberDeviceID.random()
            guard
                case .install(let installed) = try TrustEvaluator.reanchor(
                    statement: ReanchorStatement(device: device, proof: proof), proofBytes: bytes, device: device,
                    against: prior, limits: limits),
                installed.version == roster.body.version
            else { throw CoreLedgerError.corrupt("the re-anchor proof does not install Core's roster") }
            try session.query(
                """
                UPDATE ledger_reanchors SET effective_position = ?, proof = ?, confirmed_ms = ?
                WHERE restore_id = ? AND proof IS NULL
                """, [.integer(position), .blob(bytes), .integer(now), .blob(reanchor.run.bytes)])
            try securityEvent(
                session, kind: "reanchor_confirmed", recorded: Digest256(bytes: Digests.sha256(bytes)),
                nowMilliseconds: now)
            return bytes
        } catch let error as ProtocolError {
            throw CoreLedgerError.corrupt("the re-anchor proof does not verify from Core's own trust: \(error)")
        }
    }

    // MARK: The current lineage

    /// The newest confirmed re-anchor's new key and the position it starts at, or nil when Core was never re-anchored:
    /// the current lineage starts there.
    func lineageStart(_ session: SQLiteSession) throws -> (keyID: KeyID, position: Int64)? {
        guard
            let row = try session.query(
                """
                SELECT new_key_id, effective_position FROM ledger_reanchors WHERE effective_position IS NOT NULL
                ORDER BY effective_position DESC LIMIT 1
                """
            ).first
        else { return nil }
        guard let text = row[0].text, let position = row[1].integer else {
            throw CoreLedgerError.corrupt("re-anchor row")
        }
        return (try KeyID(hex: text), position)
    }

    /// The signing keys of the current lineage: the whole history, or its keys from the newest re-anchor's on.
    func lineageKeys(_ session: SQLiteSession) throws -> [KeyValidity] {
        let history = try keyHistory(session)
        guard let start = try lineageStart(session) else { return history }
        return Array(history.drop { $0.keyID != start.keyID })
    }

    /// The continuity statements of the current lineage, in order: all of them, or those after the newest re-anchor.
    func lineageContinuity(_ session: SQLiteSession) throws -> [SignerContinuity] {
        let statements = try continuity(session)
        guard let start = try lineageStart(session) else { return statements }
        return statements.filter { $0.body.effectivePosition.value > start.position }
    }

    // MARK: Texts and the proof

    /// The newest confirmed re-anchor's proof, the exact bytes every text names, or nil when Core was never
    /// re-anchored. Core serves it to its members' devices through the recovery routes.
    public func reanchorProof() throws -> Data? {
        try storage.ledgerRead { session, _ in try Self.newestReanchorProof(session) }
    }

    static func newestReanchorProof(_ session: SQLiteSession) throws -> Data? {
        try session.query(
            "SELECT proof FROM ledger_reanchors WHERE proof IS NOT NULL ORDER BY effective_position DESC LIMIT 1"
        ).first?[0].blob
    }

    /// The proof of Core's newest re-anchor, as the recovery route serves it to a device: the exact bytes every
    /// `lisa-reanchor:2:` text names by its length and SHA-256 (``reanchorProof()``). The connection's TLS client leaf
    /// `spkiDigest` must be one that Core's current roster binds, unexpired, to the active installation `request`
    /// names, as for a recovery challenge. The leaf is judged first, so that a caller it does not authenticate learns
    /// nothing of Core's state. Nothing is written.
    ///
    /// - Throws: ``CoreLedgerError/unauthenticated(_:)`` or ``CoreLedgerError/revoked`` when the leaf does not
    ///   authenticate an active installation; ``CoreLedgerError/recoveryHeld`` while a restore or a re-anchor run holds
    ///   the ledger, since a run's proof exists only once its release confirms it; and
    ///   ``CoreLedgerError/invalidRequest(_:)`` when Core was never re-anchored.
    public func servedReanchorProof(
        _ request: ReanchorProofRequest, transportLeaf spkiDigest: Data, nowMilliseconds now: Int64
    ) throws -> Data {
        try storage.ledgerRead { session, _ -> Data in
            _ = try recoveryMember(session, request.installation, transportLeaf: spkiDigest, nowMilliseconds: now)
            try requireNotHeld(session)
            guard let proof = try Self.newestReanchorProof(session) else {
                throw CoreLedgerError.invalidRequest("Core was never re-anchored: there is no proof to serve")
            }
            return proof
        }
    }

    /// The `lisa-reanchor:2:` text for `device`, an active member of Core's current roster, naming the proof of the
    /// newest confirmed re-anchor (R2 plan §6). The owner gives each device its own text, out of band; a text grants
    /// nothing at Core, where the device still needs the owner's reauthorization and a new credential.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when Core was never re-anchored, when its newest re-anchor is
    ///   not confirmed yet, or when `device` is not an active member of the current roster.
    public static func reanchorText(storage: LisaStorage, device: MemberDeviceID) throws -> String {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerRead { session, _ in
            guard
                let newest = try session.query("SELECT restore_id FROM ledger_reanchors ORDER BY rowid DESC LIMIT 1")
                    .first?[0].blob
            else { throw CoreLedgerError.invalidRequest("Core was never re-anchored") }
            guard let reanchor = try ledger.reanchor(session, RestoreID(bytes: newest)), let bytes = reanchor.proof
            else {
                throw CoreLedgerError.invalidRequest(
                    "the re-anchor is not confirmed yet: its review releases it, and the release signs the proof")
            }
            guard
                try ledger.currentRoster(session).body.members.contains(where: {
                    $0.device == device && $0.status == .active
                })
            else {
                throw CoreLedgerError.invalidRequest(
                    "device \(device.text) is not an active member of Core's roster: only members are re-anchored")
            }
            do {
                let proof = try ReanchorProof(canonicalBytes: bytes, limits: ledger.limits.controlJSON)
                return try ReanchorStatement(device: device, proof: proof).ownerText
            } catch let error as ProtocolError {
                throw CoreLedgerError.corrupt("the stored re-anchor proof: \(error)")
            }
        }
    }
}
