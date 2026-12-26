// Member authentication and replication acknowledgements for Core's device listener (R2 plan §4.1, §5.1). A device
// request authenticates with two independent proofs: the 256-bit device credential, which Core keeps only as its
// SHA-256 verifier, and the TLS client leaf the connection proved possession of, whose SPKI digest the current roster
// binds to the same active installation. Loopback, a VPN address or a reverse proxy confers nothing. Core records when
// each installation first authenticated, so that the owner can review one that enrolled but was never seen (§4.2).

import Foundation
import LisaCrypto
import LisaSQLite
import LisaSyncProtocol

/// The latest installed position an installation reported for a scope.
public struct LedgerCheckpoint: Hashable, Sendable {
    public let installation: InstallationID
    public let scope: String
    public let epoch: RecoveryEpoch
    public let position: LogPosition
    public let reportedMilliseconds: Int64
}

/// When an installation with a device credential enrolled, and when Core first authenticated it.
public struct LedgerSighting: Hashable, Sendable {
    public let installation: InstallationID
    /// When Core registered the installation's device credential: at its enrollment.
    public let enrolledMilliseconds: Int64
    /// When Core first authenticated the installation on its device listener, or nil when it never has.
    public let firstSeenMilliseconds: Int64?
}

extension CoreLedger {
    // MARK: Authentication

    /// The installation a device request authenticates as: the owner of `credential`, provided the current roster
    /// lists it as active and binds `spkiDigest`, the SHA-256 of the SPKI of the TLS client leaf the connection
    /// presented, as one of its unexpired transport leaves.
    ///
    /// Throws ``CoreLedgerError/unauthenticated(_:)`` for a malformed or unknown credential, for one a restore retired,
    /// whether or not the device has replaced it since, and for a leaf the roster does not bind to that installation
    /// now, ``CoreLedgerError/revoked`` for an installation the roster revokes or an authentic roster a device reported
    /// shows revoked, and ``CoreLedgerError/recoveryHeld`` while a restore holds the ledger, before any credential is
    /// looked up.
    ///
    /// The first time an installation authenticates, a short write records when, once: the owner reviews an
    /// installation that enrolled but was never seen since. Every later authentication only reads.
    public func authenticate(credential: Data, transportLeaf spkiDigest: Data, nowMilliseconds now: Int64) throws
        -> InstallationID
    {
        guard credential.count == 32 else {
            throw CoreLedgerError.unauthenticated("a device credential is 32 bytes")
        }
        guard spkiDigest.count == 32 else {
            throw CoreLedgerError.unauthenticated("the connection presented no usable client certificate")
        }
        // The verifier is SHA-256 of a uniformly random 256-bit secret, so looking it up by value reveals nothing
        // about other credentials.
        let verifier = Digests.sha256(credential)
        let (installation, seen) = try storage.ledgerRead { session, _ -> (InstallationID, Bool) in
            try requireNotHeld(session)
            guard
                let row = try session.query(
                    "SELECT installation, first_seen_ms, retired_ms FROM ledger_member_credentials WHERE verifier = ?",
                    [.blob(verifier)]
                ).first, let bytes = row[0].blob
            else {
                if try !session.query(
                    "SELECT 1 FROM ledger_retired_credentials WHERE verifier = ?", [.blob(verifier)]
                ).isEmpty {
                    throw CoreLedgerError.unauthenticated("a restore of Core retired this device credential")
                }
                throw CoreLedgerError.unauthenticated("unknown device credential")
            }
            guard row[2].integer == nil else {
                throw CoreLedgerError.unauthenticated("a restore of Core retired this device credential")
            }
            let installation = try InstallationID(bytes: bytes)
            guard
                let member = try currentRoster(session).body.members.first(where: {
                    $0.installation == installation
                })
            else { throw CoreLedgerError.unauthenticated("unknown device credential") }
            guard member.status == .active, try !evidenceRevoked(session, installation) else {
                throw CoreLedgerError.revoked
            }
            let bound = member.transportLeaves.filter { Digests.constantTimeEquals($0.spkiDigest, spkiDigest) }
            guard !bound.isEmpty else {
                throw CoreLedgerError.unauthenticated("the client certificate is not bound to this installation")
            }
            guard bound.contains(where: { $0.notAfterMilliseconds > now }) else {
                throw CoreLedgerError.unauthenticated("the client certificate's binding has expired; renew it")
            }
            return (installation, row[1].integer != nil)
        }
        if !seen {
            try storage.ledgerWrite { session, _ in
                try session.query(
                    "UPDATE ledger_member_credentials SET first_seen_ms = ? WHERE installation = ? "
                        + "AND first_seen_ms IS NULL", [.integer(now), .blob(installation.bytes)])
            }
        }
        return installation
    }

    /// Stores the credential verifier of a newly admitted installation. A verifier is unique to one installation.
    func storeCredentialVerifier(
        _ session: SQLiteSession, _ verifier: Data, for installation: InstallationID, nowMilliseconds now: Int64
    ) throws {
        guard verifier.count == 32 else {
            throw CoreLedgerError.invalidRequest("a credential verifier is a 32-byte SHA-256 digest")
        }
        guard
            try session.query(
                """
                SELECT 1 FROM ledger_member_credentials WHERE verifier = ? OR installation = ?
                UNION ALL SELECT 1 FROM ledger_retired_credentials WHERE verifier = ?
                """, [.blob(verifier), .blob(installation.bytes), .blob(verifier)]
            ).isEmpty
        else { throw CoreLedgerError.invalidRequest("the credential verifier or installation is already registered") }
        try session.query(
            "INSERT INTO ledger_member_credentials (installation, verifier, issued_ms) VALUES (?, ?, ?)",
            [.blob(installation.bytes), .blob(verifier), .integer(now)])
    }

    // MARK: Replication acknowledgements

    /// Records that `requester` durably installed `scope` through `position` of `epoch`. The report replaces the
    /// installation's previous one, also when it is lower, since a device restored from its own backup really is
    /// behind. Core never derives a report from a request for changes.
    public func recordCheckpoint(
        scope: String, epoch: RecoveryEpoch, position: LogPosition, requester: InstallationID,
        nowMilliseconds now: Int64
    ) throws {
        guard scope == settings.scope else { throw CoreLedgerError.invalidRequest("unknown scope") }
        try storage.ledgerWrite { session, _ in
            let identity = try identity(session)
            _ = try requireMember(session, requester)
            guard epoch == identity.epoch else { throw CoreLedgerError.epochMismatch }
            guard position.value >= identity.epochStart, position.value <= identity.position else {
                throw CoreLedgerError.invalidRequest("the position is outside the current epoch's history")
            }
            try session.query(
                """
                INSERT INTO ledger_checkpoints (installation, scope, epoch, position, reported_ms)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT (installation, scope) DO UPDATE SET
                    epoch = excluded.epoch, position = excluded.position, reported_ms = excluded.reported_ms
                """,
                [
                    .blob(requester.bytes), .text(scope), .blob(epoch.bytes), .integer(position.value),
                    .integer(now),
                ])
        }
    }

    /// Every installation's latest report, by installation.
    public func checkpoints() throws -> [LedgerCheckpoint] {
        try storage.ledgerRead { session, _ in try checkpoints(session) }
    }

    /// When each installation with a device credential enrolled and first authenticated, by installation.
    func sightings(_ session: SQLiteSession) throws -> [LedgerSighting] {
        try session.query(
            "SELECT installation, issued_ms, first_seen_ms FROM ledger_member_credentials ORDER BY installation"
        ).map { row in
            guard let installation = row[0].blob, let issued = row[1].integer else {
                throw CoreLedgerError.corrupt("member credential row")
            }
            return LedgerSighting(
                installation: try InstallationID(bytes: installation), enrolledMilliseconds: issued,
                firstSeenMilliseconds: row[2].integer)
        }
    }

    func checkpoints(_ session: SQLiteSession) throws -> [LedgerCheckpoint] {
        try session.query(
            "SELECT installation, scope, epoch, position, reported_ms FROM ledger_checkpoints "
                + "ORDER BY installation, scope"
        ).map { row in
            guard let installation = row[0].blob, let scope = row[1].text, let epoch = row[2].blob,
                let position = row[3].integer, let reported = row[4].integer
            else { throw CoreLedgerError.corrupt("checkpoint row") }
            return LedgerCheckpoint(
                installation: try InstallationID(bytes: installation), scope: scope,
                epoch: try RecoveryEpoch(bytes: epoch), position: try LogPosition(position),
                reportedMilliseconds: reported)
        }
    }
}
