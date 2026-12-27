// The Core ledger (R2 plan §3.1, §3.3, §3.4): Core's authoritative record of every operation identity, decision and
// signed receipt, its canonical entity states and change log, its signed rosters, signer history and recovery heads.
// It lives in the Core database beside the domain records, so a decision and its domain effect commit in one short
// synchronous transaction. Core signs with a software key loaded from a protected secret file, synchronously inside
// that transaction, so no suspension ever happens while the database is locked.

import Foundation
import LisaCrypto
import LisaMerge
import LisaPorts
import LisaSQLite
import LisaStore
import LisaSyncProtocol
import LisaTrust
import Synchronization

/// Settings of a Core ledger. Values that appear in signed rosters are fixed at genesis and changed only by
/// ``CoreLedger/updateDescriptor(origin:tlsPins:exportKey:nowMilliseconds:)``.
public struct CoreLedgerSettings: Hashable, Sendable {
    public var limits: ProtocolLimits
    /// How long incremental history stays available; older cursors recover from a snapshot.
    public var retentionMilliseconds: Int64
    /// Operations that may wait for dependencies at once before new submissions are throttled.
    public var maximumWaiting: Int
    /// Dependents a deciding transaction releases itself; the rest wait for bounded release passes.
    public var releasePerTransaction: Int
    /// The projection scope Core serves.
    public var scope: String
    /// How long an owner invitation stays open (plan §4.2: ten minutes).
    public var invitationLifetimeMilliseconds: Int64
    /// How long Core keeps the signed result of a consumed enrollment for an identical retry (plan §4.4: seven days).
    public var enrollmentResultRetentionMilliseconds: Int64
    /// How long a challenge for a status or cancellation query stays usable.
    public var queryChallengeLifetimeMilliseconds: Int64
    /// The latest a candidate's TLS leaf may expire, measured from Core's clock at enrollment: the plan's proposed
    /// 180-day leaf lifetime and one day for device clocks that run ahead.
    public var maximumLeafLifetimeMilliseconds: Int64
    /// Failed attempts after which an invitation or an introduction is invalidated (plan §4.4: five).
    public var maximumEnrollmentFailures: Int
    /// Introduction attempts Core records for one presenter within an introduction's ten-minute lifetime; more are
    /// refused until earlier ones age (plan §4.4: rate-limit).
    public var maximumIntroductionsPerPresenter: Int
    /// How long a device's recovery challenge stays usable after a restore.
    public var recoveryChallengeLifetimeMilliseconds: Int64

    public init(
        limits: ProtocolLimits = .standard, retentionMilliseconds: Int64? = nil, maximumWaiting: Int = 10_000,
        releasePerTransaction: Int = 16, scope: String = "all", invitationLifetimeMilliseconds: Int64 = 600_000,
        enrollmentResultRetentionMilliseconds: Int64 = 7 * 86_400_000,
        queryChallengeLifetimeMilliseconds: Int64 = 120_000, maximumLeafLifetimeMilliseconds: Int64 = 181 * 86_400_000,
        maximumEnrollmentFailures: Int = 5, maximumIntroductionsPerPresenter: Int = 8,
        recoveryChallengeLifetimeMilliseconds: Int64 = 120_000
    ) {
        self.limits = limits
        self.retentionMilliseconds = retentionMilliseconds ?? Int64(limits.incrementalHistoryDays) * 86_400_000
        self.maximumWaiting = maximumWaiting
        self.releasePerTransaction = releasePerTransaction
        self.scope = scope
        self.invitationLifetimeMilliseconds = invitationLifetimeMilliseconds
        self.enrollmentResultRetentionMilliseconds = enrollmentResultRetentionMilliseconds
        self.queryChallengeLifetimeMilliseconds = queryChallengeLifetimeMilliseconds
        self.maximumLeafLifetimeMilliseconds = maximumLeafLifetimeMilliseconds
        self.maximumEnrollmentFailures = maximumEnrollmentFailures
        self.maximumIntroductionsPerPresenter = maximumIntroductionsPerPresenter
        self.recoveryChallengeLifetimeMilliseconds = recoveryChallengeLifetimeMilliseconds
    }
}

/// How devices reach Core, as published in every roster.
public struct CoreLedgerDescriptor: Hashable, Sendable {
    public var origin: String
    public var tlsPins: [Data]
    public var exportKey: P256PublicKey
    public var rosterMaximumAgeSeconds: Int64
    public var policyVersion: Int64

    public init(
        origin: String, tlsPins: [Data], exportKey: P256PublicKey, rosterMaximumAgeSeconds: Int64 = 30 * 86_400,
        policyVersion: Int64 = 1
    ) {
        self.origin = origin
        self.tlsPins = tlsPins
        self.exportKey = exportKey
        self.rosterMaximumAgeSeconds = rosterMaximumAgeSeconds
        self.policyVersion = policyVersion
    }
}

/// Why the ledger refused a request. Each case maps to a typed API failure.
public enum CoreLedgerError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The database holds no ledger yet.
    case notInitialized
    /// The database already holds a ledger.
    case alreadyInitialized
    /// The private key of Core's current signing key was not supplied: Core cannot sign and admits nothing.
    case signerUnavailable
    /// The requester is not an active member of the dataset.
    case forbidden(String)
    /// The request carries no credential, or one Core cannot match to an installation and its bound transport leaf.
    case unauthenticated(String)
    /// The credential belongs to an installation the roster has revoked.
    case revoked
    /// Ordinary admission is closed, for example in evidence-only mode after a restore.
    case admissionClosed
    /// The request names a recovery epoch other than Core's current one.
    case epochMismatch
    /// The request exceeds a configured bound.
    case limitExceeded(String)
    /// The request is malformed or names something Core does not hold.
    case invalidRequest(String)
    /// Stored ledger state failed a consistency check.
    case corrupt(String)
    /// Core refused one of its own changes, for the stated reason code; nothing of the change was kept.
    case coreWriteRefused(String)
    /// A restore holds the ledger for review: until the review releases it, Core publishes nothing, reserves no
    /// position and serves devices only to take their evidence (LedgerDeviceRecovery.swift).
    case recoveryHeld
    /// This copy of the dataset is fenced for the review of a restore made elsewhere: it never writes again, and its
    /// tail belongs in the restored copy. The detail names the restore and the position of the fence.
    case fenced(String)

    public var description: String {
        switch self {
        case .notInitialized: "the Core ledger is not initialized"
        case .alreadyInitialized: "the Core ledger is already initialized"
        case .signerUnavailable: "Core's current signing key is unavailable"
        case .forbidden(let detail): "forbidden: \(detail)"
        case .unauthenticated(let detail): "not authenticated: \(detail)"
        case .revoked: "the installation is revoked"
        case .admissionClosed: "ordinary admission is closed"
        case .epochMismatch: "the request names another recovery epoch"
        case .limitExceeded(let detail): "limit exceeded: \(detail)"
        case .invalidRequest(let detail): "invalid request: \(detail)"
        case .corrupt(let detail): "the ledger is inconsistent: \(detail)"
        case .coreWriteRefused(let code): "Core refused its own change (\(code))"
        case .recoveryHeld: "Core is held for review after a restore"
        case .fenced(let detail): "this copy of the Core dataset is fenced: \(detail)"
        }
    }
}

/// Core's answer for one submitted or looked-up operation.
public enum LedgerReply: Hashable, Sendable {
    /// Canonical bytes of the signed receipt: the only proof of a decision.
    case receipt(Data)
    /// Canonical bytes of a signed, non-final dependency wait.
    case waiting(Data)
    /// Core holds no decision for the operation (a lookup answer).
    case unknown
    /// Core took nothing and decided nothing, for the stated reason code.
    case deferred(String)
}

/// Core's answer to an incremental change request.
public enum LedgerChangesReply: Hashable, Sendable {
    case batch(Data)
    case snapshotRequired
}

/// Core's answer to a snapshot page request.
public enum LedgerSnapshotReply: Hashable, Sendable {
    case page(Data)
    case cutUnavailable
}

/// Core's answer to a final non-application lookup.
public enum LedgerProofReply: Hashable, Sendable {
    case proof(Data)
    case decided(Data)
    case unavailable(String)
}

/// A summary of the ledger for health and diagnostics. It holds no owner content.
public struct LedgerStatus: Hashable, Sendable {
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let headConfirmation: Int64
    public let position: Int64
    public let epochStart: Int64
    public let compactedThrough: Int64
    public let rosterVersion: Int64
    public let signerKeyID: KeyID
    /// The HTTPS origin devices reach Core at, as the roster publishes it.
    public let origin: String
    /// The SHA-256 digests of the TLS keys devices may pin, as the roster publishes them.
    public let tlsPins: [Data]
    public let activeMembers: Int
    public let revokedMembers: Int
    public let decided: Int
    public let waiting: Int
    public let securityEvents: Int
    public let admissionOpen: Bool
    public let coverageComplete: Bool
    /// The newest restore that holds the ledger for review, the one the database recorded last, or nil when none
    /// does.
    public let recovery: CoreRecoveryHold?
    /// Whether a device's evidence after a release contained Core: admission stays closed and coverage incomplete
    /// until the owner settles it.
    public let contained: Bool
}

/// What the owner's administration reads of a ledger, from one consistent snapshot: the summary, every member of the
/// current roster, active and revoked, each installation's latest replication report, and when each installation with
/// a device credential enrolled and was first seen.
public struct LedgerOverview: Hashable, Sendable {
    public let status: LedgerStatus
    public let members: [RosterMember]
    public let checkpoints: [LedgerCheckpoint]
    public let sightings: [LedgerSighting]
}

/// The Core ledger over a Core database. All methods are synchronous and run short transactions; call them from a
/// task that may block briefly.
public final class CoreLedger: Sendable {
    let storage: LisaStorage
    let settings: CoreLedgerSettings
    let effects: any CoreDomainEffects
    /// The private keys Core may sign with, by key ID. Inside a transaction Core signs only with the key its
    /// stored history names as current, so a rotation takes effect exactly when it commits.
    let keys: Mutex<[KeyID: SoftwareP256SigningKey]>
    /// The verified trust Core derived from its own current roster, keyed by roster version.
    let trustCache = Mutex<(version: Int64, trust: VerifiedTrust)?>(nil)

    private init(
        storage: LisaStorage, settings: CoreLedgerSettings, signer: SoftwareP256SigningKey,
        effects: any CoreDomainEffects
    ) {
        self.storage = storage
        self.settings = settings
        keys = Mutex([KeyID(signer.publicKey): signer])
        self.effects = effects
    }

    /// A ledger for reading only: it holds no signing key, so it cannot sign anything, and it starts no writer.
    init(readingFrom storage: LisaStorage, settings: CoreLedgerSettings) {
        self.storage = storage
        self.settings = settings
        keys = Mutex([:])
        effects = NoDomainEffects()
    }

    /// A ledger for one offline step of a review while no host runs: it signs with `signingKeys`, as an open ledger
    /// does, but starts no writer incarnation, since nothing of Core's own is written.
    init(reviewing storage: LisaStorage, signingKeys: [SoftwareP256SigningKey], settings: CoreLedgerSettings) {
        self.storage = storage
        self.settings = settings
        var keys = [KeyID: SoftwareP256SigningKey]()
        for key in signingKeys { keys[KeyID(key.publicKey)] = key }
        self.keys = Mutex(keys)
        effects = NoDomainEffects()
    }

    /// Creates a new dataset's ledger in an empty Core database: the genesis epoch, Core's first signing key valid
    /// from position 0 and roster version 1 without members.
    public static func create(
        storage: LisaStorage, dataset: DatasetID = .random(), signingKey: SoftwareP256SigningKey,
        descriptor: CoreLedgerDescriptor, settings: CoreLedgerSettings = CoreLedgerSettings(),
        effects: any CoreDomainEffects = NoDomainEffects(), nowMilliseconds now: Int64
    ) throws -> CoreLedger {
        let ledger = CoreLedger(storage: storage, settings: settings, signer: signingKey, effects: effects)
        try storage.ledgerWrite { session, _ in
            guard try session.query("SELECT 1 FROM ledger_identity").isEmpty else {
                throw CoreLedgerError.alreadyInitialized
            }
            let epoch = RecoveryEpoch.random()
            try session.query(
                """
                INSERT INTO ledger_identity (singleton, dataset, epoch, head_confirmation, position, epoch_start,
                    compacted_through, roster_version, policy_version, origin, tls_pins, export_key, roster_max_age_s,
                    coverage_complete, admission_open, created_ms)
                VALUES (1, ?, ?, 0, 0, 0, 0, 0, ?, ?, ?, ?, ?, 1, 1, ?)
                """,
                [
                    .blob(dataset.bytes), .blob(epoch.bytes), .integer(descriptor.policyVersion),
                    .text(descriptor.origin), .blob(Data(descriptor.tlsPins.joined())),
                    .blob(descriptor.exportKey.spkiDER), .integer(descriptor.rosterMaximumAgeSeconds), .integer(now),
                ])
            try session.query(
                """
                INSERT INTO ledger_epochs (epoch, ordinal, confirmation, start_position, superseded, started_ms)
                VALUES (?, 0, 0, 0, 0, ?)
                """, [.blob(epoch.bytes), .integer(now)])
            try session.query(
                "INSERT INTO ledger_signing_keys (ordinal, key_id, public_key, from_position) VALUES (0, ?, ?, 0)",
                [.text(KeyID(signingKey.publicKey).hex), .blob(signingKey.publicKey.spkiDER)])
            // Validate the descriptor once by building it, before the first roster depends on it.
            _ = try ledger.descriptor(session, identity: ledger.identity(session))
            try ledger.publishRoster(session, members: [], nowMilliseconds: now)
            try ledger.startCoreWriter(session, nowMilliseconds: now)
        }
        return ledger
    }

    /// Opens an existing ledger. One of `signingKeys` must be the private key of Core's current signing key;
    /// otherwise the ledger refuses to open, since it could not sign anything it decides. While a re-anchor run holds
    /// the ledger, the run's new key stands in for the lost one: nothing is signed until the run's release opens it
    /// (LedgerReanchor.swift). A copy fenced for the review of a restore made elsewhere never opens. Opening starts a
    /// new writer incarnation for Core's own changes; open a ledger once per process.
    ///
    /// - Throws: ``CoreLedgerError/fenced(_:)`` when the database records a fence that no restore consumed.
    public static func open(
        storage: LisaStorage, signingKeys: [SoftwareP256SigningKey],
        settings: CoreLedgerSettings = CoreLedgerSettings(),
        effects: any CoreDomainEffects = NoDomainEffects(),
        nowMilliseconds now: Int64 = Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
    ) throws -> CoreLedger {
        let (current, reanchoring) = try storage.ledgerRead { session, _ -> (KeyID, KeyID?) in
            guard
                let row = try session.query(
                    "SELECT key_id FROM ledger_signing_keys WHERE until_position IS NULL ORDER BY ordinal DESC LIMIT 1"
                ).first, let text = row[0].text
            else { throw CoreLedgerError.notInitialized }
            try requireNotFenced(session)
            return (try KeyID(hex: text), try heldReanchorKeyID(session))
        }
        guard
            let key = signingKeys.first(where: { KeyID($0.publicKey) == current })
                ?? signingKeys.first(where: { KeyID($0.publicKey) == reanchoring })
        else { throw CoreLedgerError.signerUnavailable }
        let ledger = CoreLedger(storage: storage, settings: settings, signer: key, effects: effects)
        try storage.ledgerWrite { session, _ in try ledger.startCoreWriter(session, nowMilliseconds: now) }
        return ledger
    }

    /// Whether the database already holds a ledger.
    public static func exists(in storage: LisaStorage) throws -> Bool {
        try storage.ledgerRead { session, _ in !(try session.query("SELECT 1 FROM ledger_identity").isEmpty) }
    }

    /// The protocol limits this ledger enforces.
    public var limits: ProtocolLimits { settings.limits }

    /// The projection scope this ledger serves.
    public var scope: String { settings.scope }

    // MARK: Status

    public func status() throws -> LedgerStatus {
        try storage.ledgerRead { session, _ in try status(session, roster: currentRoster(session).body) }
    }

    /// The summary, the current roster's members, the replication reports and the sightings, read in one transaction.
    public func overview() throws -> LedgerOverview {
        try storage.ledgerRead { session, _ in
            let roster = try currentRoster(session).body
            return LedgerOverview(
                status: try status(session, roster: roster), members: roster.members,
                checkpoints: try checkpoints(session), sightings: try sightings(session))
        }
    }

    func status(_ session: SQLiteSession, roster: RosterBody) throws -> LedgerStatus {
        let identity = try identity(session)
        func count(_ sql: String) throws -> Int { Int(try session.query(sql).first?.first?.integer ?? 0) }
        return LedgerStatus(
            dataset: identity.dataset, epoch: identity.epoch, headConfirmation: identity.headConfirmation,
            position: identity.position, epochStart: identity.epochStart,
            compactedThrough: identity.compactedThrough, rosterVersion: identity.rosterVersion,
            signerKeyID: roster.signerKeyID, origin: identity.origin, tlsPins: identity.tlsPins,
            activeMembers: roster.members.filter { $0.status == .active }.count,
            revokedMembers: roster.members.filter { $0.status == .revoked }.count,
            decided: try count("SELECT COUNT(*) FROM ledger_operations WHERE state = 'decided'"),
            waiting: try count("SELECT COUNT(*) FROM ledger_operations WHERE state != 'decided'"),
            securityEvents: try count("SELECT COUNT(*) FROM ledger_security_events"),
            admissionOpen: identity.admissionOpen, coverageComplete: identity.coverageComplete,
            recovery: try recoveryHold(session), contained: try isContained(session))
    }
}

// MARK: - Identity row

/// The ledger's singleton identity row.
struct LedgerIdentity {
    var dataset: DatasetID
    var epoch: RecoveryEpoch
    var headConfirmation: Int64
    var position: Int64
    var epochStart: Int64
    var compactedThrough: Int64
    var rosterVersion: Int64
    var policyVersion: Int64
    var origin: String
    var tlsPins: [Data]
    var exportKey: P256PublicKey
    var rosterMaximumAgeSeconds: Int64
    var coverageComplete: Bool
    var admissionOpen: Bool
}

extension CoreLedger {
    func identity(_ session: SQLiteSession) throws -> LedgerIdentity {
        guard
            let row = try session.query(
                """
                SELECT dataset, epoch, head_confirmation, position, epoch_start, compacted_through, roster_version,
                    policy_version, origin, tls_pins, export_key, roster_max_age_s, coverage_complete, admission_open
                FROM ledger_identity WHERE singleton = 1
                """
            ).first
        else { throw CoreLedgerError.notInitialized }
        guard let dataset = row[0].blob, let epoch = row[1].blob, let origin = row[8].text, let pins = row[9].blob,
            let exportKey = row[10].blob, pins.count % 32 == 0
        else { throw CoreLedgerError.corrupt("identity row") }
        return LedgerIdentity(
            dataset: try DatasetID(bytes: dataset), epoch: try RecoveryEpoch(bytes: epoch),
            headConfirmation: row[2].integer ?? 0, position: row[3].integer ?? 0, epochStart: row[4].integer ?? 0,
            compactedThrough: row[5].integer ?? 0, rosterVersion: row[6].integer ?? 0,
            policyVersion: row[7].integer ?? 0, origin: origin,
            tlsPins: stride(from: 0, to: pins.count, by: 32).map {
                Data(pins[pins.startIndex + $0..<pins.startIndex + $0 + 32])
            },
            exportKey: try P256PublicKey(spkiDER: exportKey), rosterMaximumAgeSeconds: row[11].integer ?? 0,
            coverageComplete: row[12].integer == 1, admissionOpen: row[13].integer == 1)
    }

    /// Reserves the next change-log position and makes it the head. While a restore holds the ledger, or a fence keeps
    /// this copy from writing, no position is reserved.
    func nextPosition(_ session: SQLiteSession) throws -> Int64 {
        try requireNotHeld(session)
        try Self.requireNotFenced(session)
        try session.query("UPDATE ledger_identity SET position = position + 1 WHERE singleton = 1")
        guard let position = try session.query("SELECT position FROM ledger_identity").first?.first?.integer else {
            throw CoreLedgerError.corrupt("position")
        }
        return position
    }

    /// The key ID of the signing key the stored history names as current.
    func currentKeyID(_ session: SQLiteSession) throws -> KeyID {
        guard
            let text = try session.query(
                "SELECT key_id FROM ledger_signing_keys WHERE until_position IS NULL ORDER BY ordinal DESC LIMIT 1"
            ).first?[0].text
        else { throw CoreLedgerError.corrupt("no current signing key") }
        return try KeyID(hex: text)
    }

    /// The private key of the signing key the stored history names as current.
    func currentKey(_ session: SQLiteSession) throws -> SoftwareP256SigningKey {
        let keyID = try currentKeyID(session)
        guard let key = keys.withLock({ $0[keyID] }) else { throw CoreLedgerError.signerUnavailable }
        return key
    }

    func signerKeyID(_ session: SQLiteSession) throws -> KeyID { KeyID(try currentKey(session).publicKey) }

    /// Signs a body with Core's current key, which must be the key the body names.
    func sign<Body: SignedBody>(_ body: Body, _ session: SQLiteSession) throws -> SignedMessage<Body> {
        let key = try currentKey(session)
        guard KeyID(key.publicKey) == body.signerKeyID else {
            throw CoreLedgerError.corrupt("the body names another signing key")
        }
        let message = DomainSeparation.message(purpose: Body.purpose, body: body.canonicalBytes)
        return SignedMessage(body: body, signature: try key.signNow(message))
    }

    /// Records a redacted security event: kinds, identifiers and digests only, never content.
    func securityEvent(
        _ session: SQLiteSession, kind: String, principal: InstallationID? = nil, operation: OperationID? = nil,
        recorded: Digest256? = nil, observed: Digest256? = nil, nowMilliseconds now: Int64
    ) throws {
        try session.query(
            """
            INSERT INTO ledger_security_events (at_ms, kind, principal, operation_id, recorded_digest, observed_digest)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            [
                .integer(now), .text(kind), principal.map { .blob($0.bytes) } ?? .null,
                operation.map { .blob($0.bytes) } ?? .null, recorded.map { .blob($0.bytes) } ?? .null,
                observed.map { .blob($0.bytes) } ?? .null,
            ])
        // Keep the event log bounded: the newest 10,000 events stay.
        try session.query(
            "DELETE FROM ledger_security_events WHERE id <= (SELECT MAX(id) - 10000 FROM ledger_security_events)")
    }
}
