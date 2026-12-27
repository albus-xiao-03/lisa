// Core's trust publication (R2 plan §4.5, §6): signed rosters, member admission and revocation with effective
// positions, signer rotation with continuity signed by both keys, and recovery heads re-issued under the current key
// (R2-DEC-09). A revocation or rotation reserves its own change-log position, so every earlier statement lies before
// it and every later decision after it.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaSyncProtocol
import LisaTrust

/// A device Core admits to the roster.
public struct LedgerMember: Hashable, Sendable {
    public var installation: InstallationID
    public var device: MemberDeviceID
    public var deviceClass: DeviceClass
    public var name: String
    public var signingKey: P256PublicKey
    public var transportLeaves: [TransportLeafBinding]
    public var exportKey: P256PublicKey?
    public var capabilities: [String]
    /// The SHA-256 verifier of the installation's 256-bit device credential. Without one the installation cannot
    /// authenticate on Core's device listener.
    public var credentialVerifier: Data?

    public init(
        installation: InstallationID, device: MemberDeviceID, deviceClass: DeviceClass, name: String,
        signingKey: P256PublicKey, transportLeaves: [TransportLeafBinding] = [], exportKey: P256PublicKey? = nil,
        capabilities: [String] = [], credentialVerifier: Data? = nil
    ) {
        self.installation = installation
        self.device = device
        self.deviceClass = deviceClass
        self.name = name
        self.signingKey = signingKey
        self.transportLeaves = transportLeaves
        self.exportKey = exportKey
        self.capabilities = capabilities
        self.credentialVerifier = credentialVerifier
    }
}

/// What a revocation did.
public struct LedgerRevocation: Hashable, Sendable {
    /// The position from which the installation is revoked.
    public let position: LogPosition
    /// Whether this revocation revoked the installation; false when it was already revoked, and nothing changed.
    public let revoked: Bool
}

extension CoreLedger {
    // MARK: Reading trust

    /// Core's current trust as a canonical `trust_update`: the current roster, the continuity statements a holder of
    /// `anchor` needs to reach the current signer (the most recent eight when `anchor` is nil) and the current
    /// recovery head. Once Core was re-anchored, only its current lineage is served: the statements after the newest
    /// re-anchor, and an anchor from before it is refused, since its holder re-anchors with the owner's text.
    public func trustUpdate(since anchor: KeyID? = nil) throws -> Data {
        try storage.ledgerRead { session, _ in try currentTrustUpdate(session, since: anchor).canonicalBytes }
    }

    /// The signed roster of `version`, for checking a revocation reference.
    public func roster(version: Int64) throws -> Data? {
        try storage.ledgerRead { session, _ in
            try session.query("SELECT roster FROM ledger_rosters WHERE version = ?", [.integer(version)]).first?[0]
                .blob
        }
    }

    func currentRoster(_ session: SQLiteSession) throws -> SignedRoster {
        guard
            let bytes = try session.query("SELECT roster FROM ledger_rosters ORDER BY version DESC LIMIT 1").first?[0]
                .blob
        else { throw CoreLedgerError.corrupt("no roster") }
        return try SignedRoster(canonicalBytes: bytes, limits: limits.controlJSON)
    }

    func keyHistory(_ session: SQLiteSession) throws -> [KeyValidity] {
        try session.query(
            "SELECT public_key, from_position, until_position FROM ledger_signing_keys ORDER BY ordinal"
        ).map { row in
            guard let der = row[0].blob, let from = row[1].integer else { throw CoreLedgerError.corrupt("key row") }
            return try KeyValidity(
                key: P256PublicKey(spkiDER: der), from: LogPosition(from), until: row[2].integer.map(LogPosition.init))
        }
    }

    func continuity(_ session: SQLiteSession) throws -> [SignerContinuity] {
        try session.query("SELECT statement FROM ledger_continuity ORDER BY ordinal").map { row in
            guard let bytes = row[0].blob else { throw CoreLedgerError.corrupt("continuity row") }
            return try SignerContinuity(canonicalBytes: bytes, limits: limits.controlJSON)
        }
    }

    /// The latest recovery head issued for the current confirmation; it must exist once a confirmation is above 0.
    func currentHead(_ session: SQLiteSession) throws -> SignedRecoveryHead? {
        let identity = try identity(session)
        guard identity.headConfirmation > 0 else { return nil }
        guard let head = try latestHead(session, confirmation: identity.headConfirmation) else {
            throw CoreLedgerError.corrupt("the confirmed recovery head is missing")
        }
        return head
    }

    func latestHead(_ session: SQLiteSession, confirmation: Int64) throws -> SignedRecoveryHead? {
        try session.query(
            "SELECT head FROM ledger_heads WHERE confirmation = ? ORDER BY ordinal DESC LIMIT 1",
            [.integer(confirmation)]
        ).first?[0].blob.map { try SignedRecoveryHead(canonicalBytes: $0, limits: limits.controlJSON) }
    }

    func currentTrustUpdate(_ session: SQLiteSession, since anchor: KeyID?) throws -> TrustUpdate {
        let statements = try lineageContinuity(session)
        let included: [SignerContinuity]
        if let anchor {
            guard try lineageKeys(session).contains(where: { $0.keyID == anchor }) else {
                guard try keyHistory(session).contains(where: { $0.keyID == anchor }) else {
                    throw CoreLedgerError.invalidRequest("the anchor is not one of Core's signing keys")
                }
                throw CoreLedgerError.invalidRequest(
                    "the anchor is a Core signing key from before Core was re-anchored: the device re-anchors with the "
                        + "owner's lisa-reanchor:2: text")
            }
            let start = statements.firstIndex { $0.body.oldKeyID == anchor } ?? statements.count
            included = Array(statements[start...])
        } else {
            included = Array(statements.suffix(TrustUpdate.maximumContinuity))
        }
        guard included.count <= TrustUpdate.maximumContinuity else {
            throw CoreLedgerError.limitExceeded("the anchor needs more continuity statements than one update carries")
        }
        return try TrustUpdate(roster: currentRoster(session), continuity: included, recoveryHead: currentHead(session))
    }

    /// Verified trust derived from Core's own current roster, through the same evaluator devices use. A roster Core
    /// could not verify itself is never relied on.
    func currentTrust(_ session: SQLiteSession) throws -> VerifiedTrust {
        let identity = try identity(session)
        if let cached = trustCache.withLock({ $0 }), cached.version == identity.rosterVersion { return cached.trust }
        let update = try currentTrustUpdate(session, since: nil)
        let anchor =
            try update.continuity.first.map { statement -> P256PublicKey in
                guard let validity = try keyHistory(session).first(where: { $0.keyID == statement.body.oldKeyID })
                else {
                    throw CoreLedgerError.corrupt("a continuity statement starts from an unknown key")
                }
                return validity.key
            } ?? update.roster.body.core.signingKeys.last?.key
        guard let anchor else { throw CoreLedgerError.corrupt("no signing key") }
        let trust = try TrustEvaluator.establish(anchor: anchor, dataset: identity.dataset, update: update)
        trustCache.withLock { $0 = (identity.rosterVersion, trust) }
        return trust
    }

    func descriptor(_ session: SQLiteSession, identity: LedgerIdentity) throws -> CoreDescriptor {
        try CoreDescriptor(
            origin: identity.origin, signingKeys: keyHistory(session), tlsPins: identity.tlsPins,
            exportKey: identity.exportKey)
    }

    // MARK: Publishing

    /// Signs and stores the next roster version at the current head with `members`, and re-issues the recovery head
    /// under the current key when the held head was signed by an earlier key. While a restore holds the ledger, or a
    /// fence keeps this copy from writing, nothing is published.
    @discardableResult
    func publishRoster(_ session: SQLiteSession, members: [RosterMember], nowMilliseconds now: Int64) throws
        -> SignedRoster
    {
        try requireNotHeld(session)
        try Self.requireNotFenced(session)
        let keyID = try signerKeyID(session)
        let identity = try identity(session)
        let version = identity.rosterVersion + 1
        let body = try RosterBody(
            dataset: identity.dataset, epoch: identity.epoch, headConfirmation: identity.headConfirmation,
            version: version, position: LogPosition(identity.position), issuedMilliseconds: now,
            maximumAgeSeconds: identity.rosterMaximumAgeSeconds, policyVersion: identity.policyVersion,
            capabilities: [], core: descriptor(session, identity: identity),
            members: members.sorted { $0.installation < $1.installation }, signerKeyID: keyID, limits: limits)
        let roster = try sign(body, session)
        try session.query(
            "INSERT INTO ledger_rosters (version, epoch, position, digest, roster, issued_ms) VALUES (?, ?, ?, ?, ?, ?)",
            [
                .integer(version), .blob(identity.epoch.bytes), .integer(identity.position),
                .blob(body.digest.bytes), .blob(roster.canonicalBytes), .integer(now),
            ])
        try session.query("UPDATE ledger_identity SET roster_version = ? WHERE singleton = 1", [.integer(version)])
        if identity.headConfirmation > 0,
            let head = try latestHead(session, confirmation: identity.headConfirmation), head.body.signerKeyID != keyID
        {
            let held = head.body
            try storeHead(
                session,
                RecoveryHeadBody(
                    dataset: held.dataset, epoch: held.epoch, confirmation: held.confirmation,
                    ancestors: held.ancestors, superseded: held.superseded, rosterVersion: version,
                    rosterDigest: body.digest, replayManifestDigest: held.replayManifestDigest,
                    issuedMilliseconds: now, signerKeyID: keyID))
        }
        trustCache.withLock { $0 = nil }
        return roster
    }

    /// Signs and stores a recovery head. While a restore holds the ledger, or a fence keeps this copy from writing,
    /// nothing is published.
    func storeHead(_ session: SQLiteSession, _ body: RecoveryHeadBody) throws {
        try requireNotHeld(session)
        try Self.requireNotFenced(session)
        let head = try sign(body, session)
        try session.query(
            "INSERT INTO ledger_heads (confirmation, head) VALUES (?, ?)",
            [.integer(body.confirmation), .blob(head.canonicalBytes)])
    }

    // MARK: Administration

    /// Admits a device to the roster with its signing key valid from the current head, and stores the verifier of
    /// its device credential when it has one. Owner administration only.
    @discardableResult
    public func admit(_ member: LedgerMember, nowMilliseconds now: Int64) throws -> Data {
        try storage.ledgerWrite { session, _ in
            let identity = try identity(session)
            var members = try currentRoster(session).body.members
            guard !members.contains(where: { $0.installation == member.installation || $0.device == member.device })
            else { throw CoreLedgerError.invalidRequest("the installation or device is already enrolled") }
            if let verifier = member.credentialVerifier {
                try storeCredentialVerifier(session, verifier, for: member.installation, nowMilliseconds: now)
            }
            members.append(
                try RosterMember(
                    installation: member.installation, device: member.device, deviceClass: member.deviceClass,
                    name: member.name, status: .active, revokedAt: nil,
                    signingKeys: [
                        KeyValidity(key: member.signingKey, from: LogPosition(identity.position), until: nil)
                    ],
                    transportLeaves: member.transportLeaves, exportKey: member.exportKey,
                    capabilities: member.capabilities.sorted()))
            do {
                return try publishRoster(session, members: members, nowMilliseconds: now).canonicalBytes
            } catch let error as ProtocolError where error.code == .limitExceeded {
                throw CoreLedgerError.limitExceeded("the roster has no free device slot")
            }
        }
    }

    /// Revokes an installation. The revocation takes effect at a newly reserved position: decisions before it stand,
    /// and from it on no operation signed under the installation's authority is applied, in any writer incarnation.
    /// Its undecided work is queued for re-evaluation, which rejects it even if its dependencies never arrive, and the
    /// introductions it presented that are open or wait for the owner are invalidated in the same transaction.
    @discardableResult
    public func revoke(_ installation: InstallationID, nowMilliseconds now: Int64) throws -> LogPosition {
        try revocation(of: installation, nowMilliseconds: now).position
    }

    /// Revokes an installation as `revoke(_:nowMilliseconds:)` does, and says whether this call revoked it. The answer
    /// comes from the write transaction itself, so of two revocations that run at once only one says it revoked.
    public func revocation(of installation: InstallationID, nowMilliseconds now: Int64) throws -> LedgerRevocation {
        let outcome = try storage.ledgerWrite { session, _ -> (position: Int64, revoked: Bool) in
            var members = try currentRoster(session).body.members
            guard let index = members.firstIndex(where: { $0.installation == installation }) else {
                throw CoreLedgerError.invalidRequest("the installation is not enrolled")
            }
            let member = members[index]
            if let revokedAt = member.revokedAt { return (revokedAt.value, false) }
            let position = try nextPosition(session)
            members[index] = try RosterMember(
                installation: member.installation, device: member.device, deviceClass: member.deviceClass,
                name: member.name, status: .revoked, revokedAt: LogPosition(position),
                signingKeys: member.signingKeys, transportLeaves: [], exportKey: nil, capabilities: [])
            try publishRoster(session, members: members, nowMilliseconds: now)
            try session.query(
                "UPDATE ledger_operations SET state = 'ready' WHERE origin = ? AND state = 'waiting'",
                [.blob(installation.bytes)])
            try session.query(
                """
                UPDATE ledger_introductions SET state = 'invalidated', closed_ms = ?, request = NULL, pending = NULL,
                    leaf_not_after_ms = NULL
                WHERE presenter = ? AND state IN ('open', 'pending')
                """, [.integer(now), .blob(installation.bytes)])
            return (position, true)
        }
        _ = try releasePending(nowMilliseconds: now)
        return LedgerRevocation(position: try LogPosition(outcome.position), revoked: outcome.revoked)
    }

    /// Rotates Core's signing key. The rotation reserves a position: the old key signed everything before it and
    /// the new key signs from it on. Both keys sign the continuity statement; the new roster and the re-issued
    /// recovery head are signed by the new key. The caller keeps the new private key in protected storage before
    /// calling and supplies it at every later open.
    public func rotateSigner(to newKey: SoftwareP256SigningKey, nowMilliseconds now: Int64) throws {
        try storage.ledgerWrite { session, _ in
            let identity = try identity(session)
            let old = try currentKey(session)
            guard KeyID(newKey.publicKey) != KeyID(old.publicKey),
                try !keyHistory(session).contains(where: { $0.key == newKey.publicKey })
            else { throw CoreLedgerError.invalidRequest("the new signing key was used before") }
            let position = try nextPosition(session)
            let body = try SignerContinuityBody(
                dataset: identity.dataset, epoch: identity.epoch, oldKeyID: KeyID(old.publicKey),
                newKey: newKey.publicKey, effectivePosition: LogPosition(position), issuedMilliseconds: now)
            let bytes = body.canonicalBytes
            let statement = SignerContinuity(
                body: body,
                oldSignature: try old.signNow(DomainSeparation.message(purpose: .signerContinuity, body: bytes)),
                newSignature: try newKey.signNow(DomainSeparation.message(purpose: .signerContinuity, body: bytes)))
            try statement.verify(oldKey: old.publicKey)
            try session.query(
                "UPDATE ledger_signing_keys SET until_position = ? WHERE until_position IS NULL",
                [.integer(position)])
            try session.query(
                """
                INSERT INTO ledger_signing_keys (ordinal, key_id, public_key, from_position)
                VALUES ((SELECT MAX(ordinal) + 1 FROM ledger_signing_keys), ?, ?, ?)
                """,
                [.text(KeyID(newKey.publicKey).hex), .blob(newKey.publicKey.spkiDER), .integer(position)])
            try session.query(
                """
                INSERT INTO ledger_continuity (ordinal, statement)
                VALUES ((SELECT COALESCE(MAX(ordinal), -1) + 1 FROM ledger_continuity), ?)
                """, [.blob(statement.canonicalBytes)])
            // The stored history now names the new key as current, so the roster and head below are signed by it.
            keys.withLock { $0[KeyID(newKey.publicKey)] = newKey }
            try publishRoster(session, members: currentRoster(session).body.members, nowMilliseconds: now)
        }
        trustCache.withLock { $0 = nil }
    }

    /// Changes how devices reach Core (origin, TLS pins, export key) and publishes a new roster. When all three are
    /// already current, nothing changes and no roster is published. Returns whether a roster was published.
    @discardableResult
    public func updateDescriptor(
        origin: String, tlsPins: [Data], exportKey: P256PublicKey, nowMilliseconds now: Int64
    ) throws -> Bool {
        try storage.ledgerWrite { session, _ in
            let identity = try identity(session)
            guard identity.origin != origin || identity.tlsPins != tlsPins || identity.exportKey != exportKey else {
                return false
            }
            _ = try CoreDescriptor(
                origin: origin, signingKeys: keyHistory(session), tlsPins: tlsPins, exportKey: exportKey)
            try session.query(
                "UPDATE ledger_identity SET origin = ?, tls_pins = ?, export_key = ? WHERE singleton = 1",
                [.text(origin), .blob(Data(tlsPins.joined())), .blob(exportKey.spkiDER)])
            try publishRoster(session, members: currentRoster(session).body.members, nowMilliseconds: now)
            return true
        }
    }

    /// The requester must be an active, unrevoked member.
    func requireMember(_ session: SQLiteSession, _ requester: InstallationID) throws -> VerifiedTrust {
        let trust = try currentTrust(session)
        do {
            _ = try trust.activeMember(requester)
        } catch {
            throw CoreLedgerError.forbidden("the requester is not an active member")
        }
        return trust
    }
}
