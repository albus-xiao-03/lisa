// Devices' recovery after a restore (R2 plan §6, §10 F-03). A restore retires every device credential, so a device
// reaches the restored Core only through the recovery routes, which authenticate it by the TLS client leaf that Core's
// current roster binds to it and by its current roster signing key over a one-use challenge bound to the purpose, the
// dataset, the installation, the recovery run (the restore that installed the database) and the run's reserved epoch.
//
// While the run is held, a device reports what it holds: its verified trust, the receipts Core gave it and the
// operations it may have submitted without one. The report is quarantined: Core keeps its exact bytes and the facts it
// verified from its own key history, and changes nothing else, except that a revocation an authentic roster shows
// takes effect at once. A release needs the history to hold every verified fact of the run's reports; an authentic
// fact the history lacks waits for a tail that holds it, and a fork never holds. A report after the release that shows
// history the ledger lacks or contradicts contains Core in the same transaction: admission closes and coverage becomes
// incomplete until the owner settles it. Once the run is released, the owner reauthorizes each returning installation,
// and an installation that reported its evidence replaces the credential the restore retired: the replaced verifier
// stays recorded as retired.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaStore
import LisaSyncProtocol

/// What one fact of a device's evidence says of the history, as the ledger stands when it is read.
public enum CoreDeviceFactState: String, CaseIterable, Hashable, Sendable {
    /// The history holds the fact exactly.
    case held
    /// The history lacks it: the device holds what Core published or decided after the restored cut.
    case beyond
    /// The history holds something else in its place: a fork.
    case conflict
    /// Core could not verify the fact from its key history: it is recorded and blocks nothing.
    case unverified
}

/// The kind of a Core-signed fact a device reports.
public enum CoreDeviceFactKind: String, CaseIterable, Hashable, Sendable {
    /// The roster the device verified last.
    case roster
    /// A receipt for one of the device's operations.
    case receipt
}

/// One Core-signed fact of a device's evidence.
public struct CoreDeviceFact: Hashable, Sendable {
    public let kind: CoreDeviceFactKind
    /// Whether Core verified the fact's signature from its key history, or from keys the report's continuity
    /// statements introduce from it.
    public let verified: Bool
    /// A roster's version and digest; nil for a receipt.
    public let rosterVersion: Int64?
    public let rosterDigest: Digest256?
    /// The operation a receipt decides; nil for a roster.
    public let operation: OperationID?
    /// What the fact says of the history: ``CoreDeviceFactState/unverified`` exactly when it is not verified.
    public let state: CoreDeviceFactState

    /// Whether the fact keeps a release from taking effect, or contains Core after one: a verified fact the history
    /// does not hold.
    public var blocks: Bool { state == .beyond || state == .conflict }

    /// The fact, as the owner reads it.
    public var description: String {
        switch kind {
        case .roster: "roster version \(rosterVersion ?? 0)"
        case .receipt: "the decision of operation \(operation?.text ?? "")"
        }
    }
}

/// One device's evidence report for a recovery run, as Core recorded it.
public struct CoreDeviceEvidence: Hashable, Sendable {
    /// The digest of the exact signed report (``SignedMessage/evidenceDigest``).
    public let digest: Digest256
    public let run: RestoreID
    public let installation: InstallationID
    public let receivedMilliseconds: Int64
    /// Whether the report arrived once no restore held the ledger, after the run's release.
    public let afterRelease: Bool
    /// Whether the report contained Core.
    public let contained: Bool
    /// The roster first, then the receipts in the report's order.
    public let facts: [CoreDeviceFact]
    /// The operations the device may have submitted without a receipt, and how many of them the history decided.
    public let pending: [OperationID]
    public let pendingDecided: Int

    /// The facts that keep a release from taking effect.
    public var blocking: [CoreDeviceFact] { facts.filter(\.blocks) }

    /// What the reports' blocking facts keep from a release: one reason for each installation and kind of fact, in
    /// the order the reports arrived.
    static func outstanding(_ reports: [CoreDeviceEvidence]) -> [String] {
        var installations = [InstallationID]()
        var facts = [InstallationID: [CoreDeviceFact]]()
        for report in reports {
            for fact in report.blocking {
                if facts[report.installation] == nil { installations.append(report.installation) }
                if !(facts[report.installation]?.contains(fact) ?? false) {
                    facts[report.installation, default: []].append(fact)
                }
            }
        }
        var reasons = [String]()
        for installation in installations {
            let all = facts[installation] ?? []
            let device = "installation \(installation.text)"
            for kind in CoreDeviceFactKind.allCases {
                for state in [CoreDeviceFactState.beyond, .conflict] {
                    let matching = all.filter { $0.kind == kind && $0.state == state }
                    guard let first = matching.first else { continue }
                    reasons.append(reason(device, kind, state, first, count: matching.count))
                }
            }
        }
        return reasons
    }

    private static func reason(
        _ device: String, _ kind: CoreDeviceFactKind, _ state: CoreDeviceFactState, _ first: CoreDeviceFact,
        count: Int
    ) -> String {
        switch (kind, state, count) {
        case (.roster, .beyond, _):
            "the history does not hold \(first.description), which \(device) reported holding"
        case (.roster, _, _):
            "\(device) reported \(first.description) with another digest than the history's: a fork that only the "
                + "owner can settle"
        case (.receipt, .beyond, 1):
            "the history does not hold \(first.description), whose receipt \(device) reported"
        case (.receipt, .beyond, _):
            "the history does not hold \(count) decisions whose receipts \(device) reported, the first "
                + first.description
        case (.receipt, _, 1):
            "\(device) reported a receipt for \(first.description) that differs from the history's: a fork that only "
                + "the owner can settle"
        case (.receipt, _, _):
            "\(device) reported \(count) receipts that differ from the history's decisions, the first for "
                + "\(first.description): a fork that only the owner can settle"
        }
    }
}

/// One installation of the current roster in the identity review of the latest recovery run.
public struct CoreIdentityReviewEntry: Hashable, Sendable {
    public let installation: InstallationID
    public let name: String
    public let status: MemberStatus
    /// Whether the installation has a device credential that a restore retired and no replacement has taken the place
    /// of: it authenticates only on the recovery routes.
    public let credentialRetired: Bool
    /// How many evidence reports the installation sent for the run.
    public let evidenceReports: Int
    /// When the owner reauthorized the installation for the run; nil until then.
    public let reauthorizedMilliseconds: Int64?
    /// When the installation replaced its credential for the run; nil until then.
    public let replacedMilliseconds: Int64?
    /// Whether an authentic roster a device reported shows the installation revoked.
    public let revokedByEvidence: Bool
}

/// The identity review of the latest recovery run: the restore that installed the database.
public struct CoreIdentityReview: Hashable, Sendable {
    public let run: RestoreID
    public let state: RecoveryRunState
    /// Whether a report after the release contained Core.
    public let contained: Bool
    /// Every installation of the current roster, in the roster's order.
    public let entries: [CoreIdentityReviewEntry]
}

/// The owner's reauthorization of an installation for a recovery run.
public struct CoreReauthorization: Hashable, Sendable {
    public let installation: InstallationID
    public let run: RestoreID
    public let reauthorizedMilliseconds: Int64
    /// Whether this call recorded it: false when the owner had reauthorized the installation for the run before.
    public let isNew: Bool
}

/// A Core signing key's validity, as the ledger's key history and a report's continuity statements show it.
private struct RecoveryKey {
    var key: P256PublicKey
    var from: Int64
    var until: Int64?

    func covers(_ position: Int64) -> Bool { position >= from && (until.map { position < $0 } ?? true) }
}

extension CoreLedger {
    /// The most evidence reports one installation may send for one recovery run.
    public static let maximumEvidenceReports = 4
    /// The most unused live recovery challenges one installation may hold for one purpose.
    static let maximumRecoveryChallenges = 4

    // MARK: Challenges

    /// A one-use challenge for the installation `request` names, whose TLS client leaf `spkiDigest` (the SHA-256 of
    /// its SPKI) the current roster must bind to it, unexpired. The challenge is bound to the purpose, the recovery
    /// run (the restore that installed the database) and the run's reserved epoch, and lives
    /// ``CoreLedgerSettings/recoveryChallengeLifetimeMilliseconds``. Once the run is released, the answer carries
    /// Core's current trust update. At most four unused live challenges per installation and purpose exist at a time.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when no restore installed the database;
    ///   ``CoreLedgerError/unauthenticated(_:)`` or ``CoreLedgerError/revoked`` when the leaf does not authenticate an
    ///   active installation; ``CoreLedgerError/recoveryHeld`` for a `credential` challenge while a restore holds the
    ///   ledger; a `throttled` ``ProtocolError`` beyond four unused challenges.
    public func recoveryChallenge(
        _ request: RecoveryChallengeRequest, transportLeaf spkiDigest: Data, nowMilliseconds now: Int64
    ) throws -> RecoveryChallenge {
        try storage.ledgerWrite { session, _ -> RecoveryChallenge in
            try expireRecoveryChallenges(session, nowMilliseconds: now)
            let (run, epoch) = try recoveryRun(session)
            _ = try recoveryMember(session, request.installation, transportLeaf: spkiDigest, nowMilliseconds: now)
            let held = try isHeld(session)
            if held, request.purpose == .credential { throw CoreLedgerError.recoveryHeld }
            let live =
                try session.query(
                    """
                    SELECT COUNT(*) FROM ledger_recovery_challenges
                    WHERE installation = ? AND purpose = ? AND used_digest IS NULL AND expires_ms > ?
                    """, [.blob(request.installation.bytes), .text(request.purpose.rawValue), .integer(now)]
                ).first?[0].integer ?? 0
            guard live < Self.maximumRecoveryChallenges else {
                throw ProtocolError(.throttled, at: "installation", "too many unused recovery challenges")
            }
            let nonce = RandomTokens.bytes(32)
            let expires = now + settings.recoveryChallengeLifetimeMilliseconds
            try session.query(
                """
                INSERT INTO ledger_recovery_challenges (nonce, installation, purpose, restore_id, epoch, issued_ms,
                    expires_ms)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .blob(nonce), .blob(request.installation.bytes), .text(request.purpose.rawValue),
                    .blob(run.bytes), .blob(epoch.bytes), .integer(now), .integer(expires),
                ])
            return try RecoveryChallenge(
                purpose: request.purpose, dataset: identity(session).dataset, installation: request.installation,
                run: run, epoch: epoch, state: held ? .held : .released, nonce: nonce, expiresMilliseconds: expires,
                trust: held ? nil : currentTrustUpdate(session, since: nil))
        }
    }

    // MARK: Evidence

    /// Records a device's evidence report, `bytes` being the exact canonical signed `recovery_evidence`, from the
    /// connection whose TLS client leaf `spkiDigest` names. The leaf must authenticate the installation the report
    /// names, as for a challenge; its current roster signing key must have signed the report over an unused, live
    /// `evidence` challenge Core issued to it for the run and the run's reserved epoch, which the report spends. Core
    /// keeps the exact bytes, the facts it verified and the revocations an authentic roster shows, and changes nothing
    /// else, unless no restore holds the ledger any more: then a report with a verified fact the history does not hold
    /// contains Core in the same transaction (``isContained``). An identical report again answers from the record.
    ///
    /// - Throws: a ``ProtocolError`` for a malformed report or an unusable challenge;
    ///   ``CoreLedgerError/unauthenticated(_:)`` or ``CoreLedgerError/revoked`` as for a challenge, and also when the
    ///   signature does not verify; ``CoreLedgerError/invalidRequest(_:)`` when the report names another dataset, run
    ///   or epoch; ``CoreLedgerError/limitExceeded(_:)`` beyond ``maximumEvidenceReports``.
    public func recordEvidence(_ bytes: Data, transportLeaf spkiDigest: Data, nowMilliseconds now: Int64) throws
        -> RecoveryEvidenceAnswer
    {
        let report = try SignedRecoveryEvidence(canonicalBytes: bytes, limits: limits.controlJSON)
        let digest = report.evidenceDigest
        let body = report.body
        return try storage.ledgerWrite { session, _ -> RecoveryEvidenceAnswer in
            try expireRecoveryChallenges(session, nowMilliseconds: now)
            let (run, epoch) = try recoveryRun(session)
            let member = try recoveryMember(session, body.installation, transportLeaf: spkiDigest, nowMilliseconds: now)
            try verifyRecoverySignature(member) { try report.verify(with: $0) }
            try requireRecoveryBinding(
                session, dataset: body.dataset, run: body.run, epoch: body.epoch, expected: (run, epoch))
            let state: RecoveryRunState = try isHeld(session) ? .held : .released
            if let received = try session.query(
                "SELECT received_ms FROM ledger_device_evidence WHERE digest = ?", [.blob(digest.bytes)]
            ).first?[0].integer {
                return RecoveryEvidenceAnswer(run: run, evidence: digest, state: state, recordedMilliseconds: received)
            }
            let reports =
                try session.query(
                    "SELECT COUNT(*) FROM ledger_device_evidence WHERE restore_id = ? AND installation = ?",
                    [.blob(run.bytes), .blob(body.installation.bytes)]
                ).first?[0].integer ?? 0
            guard reports < Self.maximumEvidenceReports else {
                throw CoreLedgerError.limitExceeded(
                    "installation \(body.installation.text) reported its evidence for this restore "
                        + "\(Self.maximumEvidenceReports) times already")
            }
            try spendRecoveryChallenge(
                session, body.challenge, purpose: .evidence, installation: body.installation, run: run, epoch: epoch,
                digest: digest, nowMilliseconds: now)
            try session.query(
                """
                INSERT INTO ledger_device_evidence (digest, restore_id, installation, evidence, received_ms,
                    after_release)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                [
                    .blob(digest.bytes), .blob(run.bytes), .blob(body.installation.bytes), .blob(bytes), .integer(now),
                    .integer(state == .released ? 1 : 0),
                ])
            try recordFacts(session, of: body, digest: digest, nowMilliseconds: now)
            try securityEvent(
                session, kind: "device_evidence_recorded", principal: body.installation, recorded: digest,
                nowMilliseconds: now)
            if state == .released, let recorded = try evidence(session, digest), !recorded.blocking.isEmpty {
                try session.query(
                    "UPDATE ledger_identity SET coverage_complete = 0, admission_open = 0 WHERE singleton = 1")
                try session.query(
                    """
                    INSERT INTO ledger_containments (evidence, restore_id, installation, contained_ms)
                    VALUES (?, ?, ?, ?)
                    """, [.blob(digest.bytes), .blob(run.bytes), .blob(body.installation.bytes), .integer(now)])
                try securityEvent(
                    session, kind: "recovery_contained", principal: body.installation, recorded: digest,
                    nowMilliseconds: now)
            }
            return RecoveryEvidenceAnswer(run: run, evidence: digest, state: state, recordedMilliseconds: now)
        }
    }

    /// The evidence reports of `run`, or of the restore that installed the database when `run` is nil, in the order
    /// they arrived, with what each fact says of the history now. Empty when no restore installed the database.
    public func deviceEvidence(run: RestoreID? = nil) throws -> [CoreDeviceEvidence] {
        try storage.ledgerRead { session, _ in
            guard let run = try run ?? installedRestore(session) else { return [] }
            return try deviceEvidence(session, run: run)
        }
    }

    /// Whether a report after a release contained Core: admission stays closed and coverage incomplete, and no
    /// credential is replaced, until the owner settles it.
    public func isContained() throws -> Bool {
        try storage.ledgerRead { session, _ in try isContained(session) }
    }

    // MARK: Identity review

    /// The identity review of the restore that installed the database, or nil when no restore did: every installation
    /// of the current roster with its credential, its reports, the owner's reauthorization and its replacement.
    public func identityReview() throws -> CoreIdentityReview? {
        try storage.ledgerRead { session, _ -> CoreIdentityReview? in
            guard let run = try installedRestore(session) else { return nil }
            var entries = [CoreIdentityReviewEntry]()
            for member in try currentRoster(session).body.members {
                let installation = SQLiteValue.blob(member.installation.bytes)
                func time(_ sql: String) throws -> Int64? {
                    try session.query(sql, [installation, .blob(run.bytes)]).first?[0].integer
                }
                let retired =
                    try session.query(
                        "SELECT retired_ms FROM ledger_member_credentials WHERE installation = ?", [installation]
                    ).first?[0].integer != nil
                entries.append(
                    CoreIdentityReviewEntry(
                        installation: member.installation, name: member.name, status: member.status,
                        credentialRetired: retired,
                        evidenceReports: Int(
                            try time(
                                "SELECT COUNT(*) FROM ledger_device_evidence WHERE installation = ? AND restore_id = ?")
                                ?? 0),
                        reauthorizedMilliseconds: try time(
                            "SELECT reauthorized_ms FROM ledger_reauthorizations WHERE installation = ? "
                                + "AND restore_id = ?"),
                        replacedMilliseconds: try time(
                            "SELECT replaced_ms FROM ledger_credential_replacements WHERE installation = ? "
                                + "AND restore_id = ?"),
                        revokedByEvidence: try evidenceRevoked(session, member.installation)))
            }
            return CoreIdentityReview(
                run: run, state: try isHeld(session) ? .held : .released, contained: try isContained(session),
                entries: entries)
        }
    }

    /// Records the owner's reauthorization of `installation` for the restore that installed the database, as the
    /// identity review after a release (R2 plan §6): it grants only the right to replace the device credential the
    /// restore retired, once the installation has reported its evidence. Offline, under the data directory's lock,
    /// while no host runs. Reauthorizing again changes nothing and returns the record.
    ///
    /// - Throws: ``CoreLedgerError/recoveryHeld`` while a restore holds the ledger; ``CoreLedgerError/revoked`` for an
    ///   installation the roster or an authentic reported roster revokes; ``CoreLedgerError/invalidRequest(_:)`` when
    ///   no restore installed the database, or the installation is not in the current roster or holds no credential
    ///   that a restore retired; ``CoreLedgerError/fenced(_:)`` for a fenced copy.
    @discardableResult
    public static func reauthorize(storage: LisaStorage, installation: InstallationID, nowMilliseconds now: Int64)
        throws -> CoreReauthorization
    {
        let ledger = CoreLedger(readingFrom: storage, settings: CoreLedgerSettings())
        return try storage.ledgerWrite { session, _ -> CoreReauthorization in
            try requireNotFenced(session)
            try ledger.requireNotHeld(session)
            let (run, _) = try ledger.recoveryRun(session)
            if let at = try session.query(
                "SELECT reauthorized_ms FROM ledger_reauthorizations WHERE installation = ? AND restore_id = ?",
                [.blob(installation.bytes), .blob(run.bytes)]
            ).first?[0].integer {
                return CoreReauthorization(
                    installation: installation, run: run, reauthorizedMilliseconds: at, isNew: false)
            }
            guard let member = try ledger.currentRoster(session).body.member(installation) else {
                throw CoreLedgerError.invalidRequest("installation \(installation.text) is not in Core's roster")
            }
            guard member.status == .active, try !ledger.evidenceRevoked(session, installation) else {
                throw CoreLedgerError.revoked
            }
            guard
                let credential = try session.query(
                    "SELECT retired_ms FROM ledger_member_credentials WHERE installation = ?",
                    [.blob(installation.bytes)]
                ).first
            else {
                throw CoreLedgerError.invalidRequest(
                    "installation \(installation.text) holds no device credential to replace")
            }
            guard credential[0].integer != nil else {
                throw CoreLedgerError.invalidRequest(
                    "installation \(installation.text) holds a device credential no restore retired")
            }
            try session.query(
                "INSERT INTO ledger_reauthorizations (installation, restore_id, reauthorized_ms) VALUES (?, ?, ?)",
                [.blob(installation.bytes), .blob(run.bytes), .integer(now)])
            try ledger.securityEvent(
                session, kind: "identity_reauthorized", principal: installation, nowMilliseconds: now)
            return CoreReauthorization(installation: installation, run: run, reauthorizedMilliseconds: now, isNew: true)
        }
    }

    // MARK: Credential replacement

    /// Replaces the device credential that a restore retired with the new verifier in `bytes`, the exact canonical
    /// signed `recovery_credential`, from the connection whose TLS client leaf `spkiDigest` names. The leaf must
    /// authenticate the installation the request names, and its current roster signing key must have signed the
    /// request over an unused, live `credential` challenge for the run and its reserved epoch. Core replaces a
    /// credential only once no restore holds the ledger and Core is not contained, for an installation that the owner
    /// reauthorized for the run, that reported its evidence for the run and whose credential a restore retired; the
    /// replaced verifier stays recorded as retired. A request with the same verifier again answers the same.
    ///
    /// - Throws: ``CoreLedgerError/recoveryHeld`` while a restore holds the ledger; a ``ProtocolError`` for a
    ///   malformed request or an unusable challenge; ``CoreLedgerError/unauthenticated(_:)`` or
    ///   ``CoreLedgerError/revoked`` as for a challenge, and also when the signature does not verify;
    ///   ``CoreLedgerError/forbidden(_:)`` without the owner's reauthorization or the installation's evidence;
    ///   ``CoreLedgerError/invalidRequest(_:)`` while Core is contained, for another dataset, run or epoch, for a
    ///   credential no restore retired, or for a verifier already registered.
    public func replaceCredential(_ bytes: Data, transportLeaf spkiDigest: Data, nowMilliseconds now: Int64) throws
        -> RecoveryCredentialAnswer
    {
        let request = try SignedRecoveryCredential(canonicalBytes: bytes, limits: limits.controlJSON)
        let body = request.body
        let digest = request.exactDigest(purpose: .recoveryCredentialDigest)
        return try storage.ledgerWrite { session, _ -> RecoveryCredentialAnswer in
            try expireRecoveryChallenges(session, nowMilliseconds: now)
            let (run, epoch) = try recoveryRun(session)
            try requireNotHeld(session)
            let member = try recoveryMember(session, body.installation, transportLeaf: spkiDigest, nowMilliseconds: now)
            try verifyRecoverySignature(member) { try request.verify(with: $0) }
            try requireRecoveryBinding(
                session, dataset: body.dataset, run: body.run, epoch: body.epoch, expected: (run, epoch))
            let installation = SQLiteValue.blob(body.installation.bytes)
            if let replaced = try session.query(
                "SELECT verifier, replaced_ms FROM ledger_credential_replacements WHERE installation = ? "
                    + "AND restore_id = ?", [installation, .blob(run.bytes)]
            ).first {
                guard let verifier = replaced[0].blob, let at = replaced[1].integer else {
                    throw CoreLedgerError.corrupt("a credential replacement")
                }
                guard Digests.constantTimeEquals(verifier, body.credentialVerifier) else {
                    throw CoreLedgerError.invalidRequest(
                        "installation \(body.installation.text) already replaced its credential for this restore")
                }
                return RecoveryCredentialAnswer(
                    installation: body.installation, run: run, epoch: epoch, replacedMilliseconds: at)
            }
            guard try !isContained(session) else {
                throw CoreLedgerError.invalidRequest(
                    "a device's evidence after the release shows history the ledger lacks: Core is contained, and no "
                        + "credential is replaced until the owner settles it")
            }
            guard
                try !session.query(
                    "SELECT 1 FROM ledger_reauthorizations WHERE installation = ? AND restore_id = ?",
                    [installation, .blob(run.bytes)]
                ).isEmpty
            else {
                throw CoreLedgerError.forbidden(
                    "the owner has not reauthorized installation \(body.installation.text) after the restore")
            }
            guard
                try !session.query(
                    "SELECT 1 FROM ledger_device_evidence WHERE installation = ? AND restore_id = ?",
                    [installation, .blob(run.bytes)]
                ).isEmpty
            else {
                throw CoreLedgerError.forbidden(
                    "installation \(body.installation.text) has not reported its evidence for the restore")
            }
            guard
                let credential = try session.query(
                    "SELECT verifier, retired_ms FROM ledger_member_credentials WHERE installation = ?",
                    [installation]
                ).first, let old = credential[0].blob
            else {
                throw CoreLedgerError.invalidRequest(
                    "installation \(body.installation.text) holds no device credential to replace")
            }
            guard let retired = credential[1].integer else {
                throw CoreLedgerError.invalidRequest(
                    "installation \(body.installation.text) holds a device credential no restore retired")
            }
            guard
                try session.query(
                    """
                    SELECT 1 FROM ledger_member_credentials WHERE verifier = ?
                    UNION ALL SELECT 1 FROM ledger_retired_credentials WHERE verifier = ?
                    """, [.blob(body.credentialVerifier), .blob(body.credentialVerifier)]
                ).isEmpty
            else { throw CoreLedgerError.invalidRequest("the new credential's verifier is already registered") }
            try spendRecoveryChallenge(
                session, body.challenge, purpose: .credential, installation: body.installation, run: run,
                epoch: epoch, digest: digest, nowMilliseconds: now)
            try session.query(
                """
                INSERT INTO ledger_retired_credentials (verifier, installation, retired_ms, replaced_ms)
                VALUES (?, ?, ?, ?)
                """, [.blob(old), installation, .integer(retired), .integer(now)])
            try session.query(
                "UPDATE ledger_member_credentials SET verifier = ?, retired_ms = NULL WHERE installation = ?",
                [.blob(body.credentialVerifier), installation])
            try session.query(
                """
                INSERT INTO ledger_credential_replacements (installation, restore_id, verifier, replaced_ms)
                VALUES (?, ?, ?, ?)
                """, [installation, .blob(run.bytes), .blob(body.credentialVerifier), .integer(now)])
            try securityEvent(
                session, kind: "credential_replaced", principal: body.installation, nowMilliseconds: now)
            return RecoveryCredentialAnswer(
                installation: body.installation, run: run, epoch: epoch, replacedMilliseconds: now)
        }
    }

    // MARK: Checks

    /// The recovery run, the restore that installed the database, and the epoch it reserved.
    func recoveryRun(_ session: SQLiteSession) throws -> (run: RestoreID, epoch: RecoveryEpoch) {
        guard let run = try installedRestore(session) else {
            throw CoreLedgerError.invalidRequest("no restore installed this Core: there is no recovery")
        }
        guard
            let bytes = try session.query(
                "SELECT reserved_epoch FROM ledger_restores WHERE restore_id = ?", [.blob(run.bytes)]
            ).first?[0].blob
        else { throw CoreLedgerError.corrupt("the restore that installed the database is missing") }
        return (run, try RecoveryEpoch(bytes: bytes))
    }

    /// The active member of the current roster that `installation` names, provided the connection's TLS client leaf
    /// `spkiDigest` is one of its unexpired transport leaves and no authentic reported roster revokes it.
    func recoveryMember(
        _ session: SQLiteSession, _ installation: InstallationID, transportLeaf spkiDigest: Data,
        nowMilliseconds now: Int64
    ) throws -> RosterMember {
        guard spkiDigest.count == 32 else {
            throw CoreLedgerError.unauthenticated("the connection presented no usable client certificate")
        }
        guard let member = try currentRoster(session).body.member(installation) else {
            throw CoreLedgerError.unauthenticated("the installation is not in Core's roster")
        }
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
        return member
    }

    /// Verifies a recovery request's signature with `member`'s current roster signing key.
    func verifyRecoverySignature(_ member: RosterMember, _ verify: (P256PublicKey) throws -> Void) throws {
        guard let key = member.currentSigningKey else {
            throw CoreLedgerError.unauthenticated("the installation has no current signing key")
        }
        do {
            try verify(key.key)
        } catch {
            throw CoreLedgerError.unauthenticated("the request is not signed by the installation's current key")
        }
    }

    /// Refuses a recovery request that names another dataset, run or epoch than the run Core recovers.
    func requireRecoveryBinding(
        _ session: SQLiteSession, dataset: DatasetID, run: RestoreID, epoch: RecoveryEpoch,
        expected: (run: RestoreID, epoch: RecoveryEpoch)
    ) throws {
        guard dataset == (try identity(session).dataset) else {
            throw CoreLedgerError.invalidRequest("the request names another dataset")
        }
        guard run == expected.run, epoch == expected.epoch else {
            throw CoreLedgerError.invalidRequest(
                "the request names another restore or epoch than restore \(expected.run.text)")
        }
    }

    /// Spends the unused, live recovery challenge `nonce` that Core issued to `installation` for `purpose`, `run` and
    /// `epoch`, binding it to `digest`, the request that spends it.
    func spendRecoveryChallenge(
        _ session: SQLiteSession, _ nonce: Data, purpose: RecoveryChallengePurpose, installation: InstallationID,
        run: RestoreID, epoch: RecoveryEpoch, digest: Digest256, nowMilliseconds now: Int64
    ) throws {
        guard
            let row = try session.query(
                """
                SELECT installation, purpose, restore_id, epoch, used_digest, expires_ms FROM ledger_recovery_challenges
                WHERE nonce = ?
                """, [.blob(nonce)]
            ).first, row[0].blob == installation.bytes, row[1].text == purpose.rawValue, row[2].blob == run.bytes,
            row[3].blob == epoch.bytes
        else {
            throw ProtocolError(.bindingMismatch, at: "challenge", "Core issued no such challenge for this request")
        }
        guard row[4].blob == nil else {
            throw ProtocolError(.replayed, at: "challenge", "the challenge was already used")
        }
        guard let expires = row[5].integer, now < expires else {
            throw ProtocolError(.expired, at: "challenge", "the challenge has expired")
        }
        try session.query(
            "UPDATE ledger_recovery_challenges SET used_digest = ? WHERE nonce = ?",
            [.blob(digest.bytes), .blob(nonce)])
    }

    /// Forgets recovery challenges one further lifetime after they expired, so that a late request learns that its
    /// challenge expired rather than meeting an unknown one.
    func expireRecoveryChallenges(_ session: SQLiteSession, nowMilliseconds now: Int64) throws {
        try session.query(
            "DELETE FROM ledger_recovery_challenges WHERE expires_ms <= ?",
            [.integer(now - settings.recoveryChallengeLifetimeMilliseconds)])
    }

    /// Whether an authentic roster a device reported shows `installation` revoked.
    func evidenceRevoked(_ session: SQLiteSession, _ installation: InstallationID) throws -> Bool {
        try !session.query(
            "SELECT 1 FROM ledger_evidence_revocations WHERE installation = ? LIMIT 1", [.blob(installation.bytes)]
        ).isEmpty
    }

    func isContained(_ session: SQLiteSession) throws -> Bool {
        try !session.query("SELECT 1 FROM ledger_containments LIMIT 1").isEmpty
    }

    // MARK: Facts

    /// Records the facts of `body`, the report `digest` names: its roster and its receipts, each with whether Core
    /// verified it, and its pending operations; and the revocations an authentic roster shows that the current roster
    /// does not.
    private func recordFacts(
        _ session: SQLiteSession, of body: RecoveryEvidenceBody, digest: Digest256, nowMilliseconds now: Int64
    ) throws {
        let dataset = try identity(session).dataset
        let keys = try recoveryKeys(session, continuity: body.trust.continuity, dataset: dataset)
        let roster = body.trust.roster
        let authentic = Self.isAuthentic(roster, keys: keys, dataset: dataset)
        var item: Int64 = 0
        try session.query(
            """
            INSERT INTO ledger_device_facts (evidence, item, kind, verified, version, digest)
            VALUES (?, ?, 'roster', ?, ?, ?)
            """,
            [
                .blob(digest.bytes), .integer(item), .integer(authentic ? 1 : 0), .integer(roster.body.version),
                .blob(roster.body.digest.bytes),
            ])
        if authentic {
            let current = try currentRoster(session).body
            for member in roster.body.members where member.status == .revoked {
                guard let at = member.revokedAt, current.member(member.installation)?.status != .revoked else {
                    continue
                }
                try session.query(
                    """
                    INSERT INTO ledger_evidence_revocations (installation, evidence, position, roster_version,
                        recorded_ms)
                    VALUES (?, ?, ?, ?, ?)
                    """,
                    [
                        .blob(member.installation.bytes), .blob(digest.bytes), .integer(at.value),
                        .integer(roster.body.version), .integer(now),
                    ])
            }
        }
        for receipt in body.receipts {
            item += 1
            let signed = receipt.body
            let verified =
                signed.dataset == dataset
                && keys[signed.signerKeyID].map { key in
                    key.covers(signed.position.value) && (try? receipt.verify(with: key.key)) != nil
                } ?? false
            try session.query(
                """
                INSERT INTO ledger_device_facts (evidence, item, kind, verified, operation_id, statement)
                VALUES (?, ?, 'receipt', ?, ?, ?)
                """,
                [
                    .blob(digest.bytes), .integer(item), .integer(verified ? 1 : 0), .blob(signed.operationID.bytes),
                    .blob(receipt.canonicalBytes),
                ])
        }
        for operation in body.pending {
            item += 1
            try session.query(
                """
                INSERT INTO ledger_device_facts (evidence, item, kind, verified, operation_id)
                VALUES (?, ?, 'pending', 0, ?)
                """, [.blob(digest.bytes), .integer(item), .blob(operation.bytes)])
        }
    }

    /// Core's signing keys with their validity: those of the ledger's key history, and those that `continuity`
    /// introduces in order from a key already known, both signatures verified; a rotation a statement records ends the
    /// old key's validity at its position when the history left it open.
    private func recoveryKeys(_ session: SQLiteSession, continuity: [SignerContinuity], dataset: DatasetID) throws
        -> [KeyID: RecoveryKey]
    {
        var keys = [KeyID: RecoveryKey]()
        for validity in try keyHistory(session) {
            keys[validity.keyID] = RecoveryKey(
                key: validity.key, from: validity.from.value, until: validity.until?.value)
        }
        for statement in continuity {
            let body = statement.body
            guard body.dataset == dataset, var old = keys[body.oldKeyID],
                (try? statement.verify(oldKey: old.key)) != nil
            else { continue }
            let position = body.effectivePosition.value
            if old.until == nil, position > old.from {
                old.until = position
                keys[body.oldKeyID] = old
            }
            if keys[KeyID(body.newKey)] == nil {
                keys[KeyID(body.newKey)] = RecoveryKey(key: body.newKey, from: position, until: nil)
            }
        }
        return keys
    }

    /// Whether `roster` is Core's: for `dataset`, signed by one of `keys` valid at its position, which its own history
    /// names as Core's key there.
    private static func isAuthentic(_ roster: SignedRoster, keys: [KeyID: RecoveryKey], dataset: DatasetID) -> Bool {
        let body = roster.body
        guard body.dataset == dataset, let key = keys[body.signerKeyID], key.covers(body.position.value),
            body.core.signingKey(at: body.position)?.keyID == body.signerKeyID
        else { return false }
        return (try? roster.verify(with: key.key)) != nil
    }

    // MARK: Reading the evidence

    func deviceEvidence(_ session: SQLiteSession, run: RestoreID) throws -> [CoreDeviceEvidence] {
        try session.query(
            "SELECT digest FROM ledger_device_evidence WHERE restore_id = ? ORDER BY received_ms, rowid",
            [.blob(run.bytes)]
        ).map { row in
            guard let bytes = row[0].blob, let report = try evidence(session, Digest256(bytes: bytes)) else {
                throw CoreLedgerError.corrupt("an evidence report")
            }
            return report
        }
    }

    /// The report `digest` names, with what each fact says of the history now, or nil when Core recorded none.
    func evidence(_ session: SQLiteSession, _ digest: Digest256) throws -> CoreDeviceEvidence? {
        guard
            let row = try session.query(
                """
                SELECT restore_id, installation, received_ms, after_release,
                    EXISTS (SELECT 1 FROM ledger_containments WHERE evidence = ledger_device_evidence.digest)
                FROM ledger_device_evidence WHERE digest = ?
                """, [.blob(digest.bytes)]
            ).first
        else { return nil }
        guard let run = row[0].blob, let installation = row[1].blob, let received = row[2].integer else {
            throw CoreLedgerError.corrupt("an evidence report")
        }
        var facts = [CoreDeviceFact]()
        var pending = [OperationID]()
        var decided = 0
        for fact in try session.query(
            """
            SELECT kind, verified, version, digest, operation_id, statement FROM ledger_device_facts
            WHERE evidence = ? ORDER BY item
            """, [.blob(digest.bytes)])
        {
            let verified = fact[1].integer == 1
            switch fact[0].text {
            case "roster":
                guard let version = fact[2].integer, let bytes = fact[3].blob else {
                    throw CoreLedgerError.corrupt("a reported roster")
                }
                let rosterDigest = try Digest256(bytes: bytes)
                var state = CoreDeviceFactState.unverified
                if verified {
                    switch try session.query(
                        "SELECT digest FROM ledger_rosters WHERE version = ?", [.integer(version)]
                    ).first?[0].blob {
                    case nil: state = .beyond
                    case let held?: state = held == rosterDigest.bytes ? .held : .conflict
                    }
                }
                facts.append(
                    CoreDeviceFact(
                        kind: .roster, verified: verified, rosterVersion: version, rosterDigest: rosterDigest,
                        operation: nil, state: state))
            case "receipt":
                guard let operation = fact[4].blob, let statement = fact[5].blob else {
                    throw CoreLedgerError.corrupt("a reported receipt")
                }
                var state = CoreDeviceFactState.unverified
                if verified {
                    state = try receiptState(session, operation: operation, statement: statement)
                }
                facts.append(
                    CoreDeviceFact(
                        kind: .receipt, verified: verified, rosterVersion: nil, rosterDigest: nil,
                        operation: try OperationID(bytes: operation), state: state))
            case "pending":
                guard let operation = fact[4].blob else { throw CoreLedgerError.corrupt("a reported operation") }
                pending.append(try OperationID(bytes: operation))
                if try !session.query(
                    "SELECT 1 FROM ledger_operations WHERE operation_id = ? AND state = 'decided'", [.blob(operation)]
                ).isEmpty {
                    decided += 1
                }
            default:
                throw CoreLedgerError.corrupt("a reported fact's kind")
            }
        }
        return CoreDeviceEvidence(
            digest: digest, run: try RestoreID(bytes: run), installation: try InstallationID(bytes: installation),
            receivedMilliseconds: received, afterRelease: row[3].integer == 1, contained: row[4].integer == 1,
            facts: facts, pending: pending, pendingDecided: decided)
    }

    /// What a verified receipt, the exact signed bytes `statement`, says of the history's decision of `operation`. A
    /// legacy child's decision is no receipt, so no receipt agrees with it.
    private func receiptState(_ session: SQLiteSession, operation: Data, statement: Data) throws
        -> CoreDeviceFactState
    {
        guard
            let row = try session.query(
                "SELECT receipt, origin FROM ledger_operations WHERE operation_id = ? AND state = 'decided'",
                [.blob(operation)]
            ).first, let stored = row[0].blob
        else { return .beyond }
        if row[1].blob == LegacyDerivation.origin(dataset: try identity(session).dataset).bytes { return .conflict }
        let reported = try SignedReceipt(canonicalBytes: statement, limits: limits.controlJSON).body
        let decided = try SignedReceipt(canonicalBytes: stored, limits: limits.controlJSON).body
        return reported == decided ? .held : .conflict
    }

    // MARK: Carrying the evidence

    /// Carries the evidence reports, their facts and the revocations they showed from the restored database, read
    /// through `live`, into the staged tail's, written through `session`, keeping what the tail already records.
    static func carryDeviceEvidence(from live: SQLiteSession, into session: SQLiteSession) throws {
        for row in try live.query(
            """
            SELECT digest, restore_id, installation, evidence, received_ms, after_release FROM ledger_device_evidence
            ORDER BY rowid
            """)
        {
            try session.query(
                """
                INSERT INTO ledger_device_evidence (digest, restore_id, installation, evidence, received_ms,
                    after_release)
                VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (digest) DO NOTHING
                """, row)
        }
        for row in try live.query(
            "SELECT evidence, item, kind, verified, version, digest, operation_id, statement FROM ledger_device_facts")
        {
            try session.query(
                """
                INSERT INTO ledger_device_facts (evidence, item, kind, verified, version, digest, operation_id,
                    statement)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT (evidence, item) DO NOTHING
                """, row)
        }
        for row in try live.query(
            "SELECT installation, evidence, position, roster_version, recorded_ms FROM ledger_evidence_revocations")
        {
            try session.query(
                """
                INSERT INTO ledger_evidence_revocations (installation, evidence, position, roster_version,
                    recorded_ms)
                VALUES (?, ?, ?, ?, ?) ON CONFLICT (installation, evidence) DO NOTHING
                """, row)
        }
    }
}
