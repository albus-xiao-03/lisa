// The device side of recovery after a restore of Core (R2 plan §6, §10 F-03, R2-DEC-33, R2-DEC-34): a device whose
// credential a restore retired reaches Core through the recovery routes. It learns from a challenge whether the
// restore holds Core or was released; it reports its evidence once per run, the exact report stored before it is sent
// and only ever sent again byte for byte; once Core is released, it verifies Core's trust through its engine before
// anything else, and only then registers a new credential, stored before the request is sent and kept for every
// request of the run, and switches to it after Core confirms. After Core's signing key was lost and a re-anchor run
// replaced it (R2 plan §6, R2-DEC-36, R2-DEC-37), the owner gives the device a `lisa-reanchor:2:` text: once the run is
// released, the pass fetches the proof the text names and installs it through the engine, which verifies it against
// the trust the device holds, before it offers Core's current trust. The platform supplies the protected store, the
// transport, the engine and the signing key. Nothing here logs, and the new credential never leaves the device: Core
// receives its SHA-256 verifier.

import Foundation
import LisaAPIContract
import LisaCrypto
import LisaReplicaStore
import LisaSyncEngine
import LisaSyncProtocol
import LisaTime
import LisaTrust

/// Why a recovery is not finished yet.
public enum RecoveryWait: Hashable, Sendable {
    /// Core could not be reached, or its answer could not be used.
    case unreachable(String)
    /// Core asked for a later retry: it is busy, or the device holds too many unused challenges.
    case coreBusy(retryAfterSeconds: Int?)
}

/// Where a device's recovery stands after a pass.
public enum RecoveryProgress: Hashable, Sendable {
    /// No restore installed this Core: there is nothing to recover.
    case notRestored
    /// A restore holds Core for review, and Core recorded this device's evidence for it. The device keeps its pending
    /// work and asks again later.
    case held(run: SyncID<RestoreKind>)
    /// Core was released and its trust verified, but the owner has not reauthorized this installation for the run.
    case awaitingOwner(run: SyncID<RestoreKind>)
    /// The credential is replaced, and the membership holds the new one.
    case recovered(EnrolledMembership)
    /// Core, or the trust this device verified, revokes this installation: its device must enroll again.
    case revoked
    /// Not finished; ask again later.
    case waiting(RecoveryWait)
    /// Core refused for another reason, which the code and its detail give: for example, the installation is not in
    /// the restored roster, or a device's evidence after the release contained Core and no credential is replaced
    /// until the owner settles it.
    case refused(ProtocolErrorCode, String)
}

/// One pass of a recovery: where it stands, and the trust it verified.
public struct RecoveryPass: Hashable, Sendable {
    public let progress: RecoveryProgress
    /// The exact trust update the engine acts under once the pass verified Core's trust after the release, whether
    /// the pass installed it or the engine held it already. The caller persists it, as it persists every update the
    /// engine installs, and gives it as `lastTrust` from then on. Nil when the pass did not reach Core's trust.
    public let trust: Data?
    /// The exact proof of Core's re-anchor that the pass installed through the owner's text, or nil. The caller keeps
    /// it with the text: a trust that a re-anchor installed is verified from the text and this proof, never from the
    /// key that the device's enrollment named.
    public let reanchorProof: Data?

    public init(_ progress: RecoveryProgress, trust: Data? = nil, reanchorProof: Data? = nil) {
        self.progress = progress
        self.trust = trust
        self.reanchorProof = reanchorProof
    }
}

/// Why a pass stopped without an answer for the device.
public enum DeviceRecoveryError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The device holds no membership.
    case notEnrolled
    /// Another call on this recovery is running.
    case busy
    /// The protected store holds records that do not belong together.
    case inconsistentRecords
    /// The engine, the trust or the signing key given is not this membership's.
    case mismatch(String)
    /// Core's trust after the release did not verify, so no credential was requested: an inherited credential is not
    /// refreshed on uncertain authority.
    case untrusted(String)
    /// Core's answer does not belong to this device's recovery.
    case invalidAnswer(String)

    public var description: String {
        switch self {
        case .notEnrolled: "this device holds no membership"
        case .busy: "another recovery call is running"
        case .inconsistentRecords: "the stored recovery records do not belong together"
        case .mismatch(let reason): "the recovery's inputs do not belong to this membership: \(reason)"
        case .untrusted(let reason): "Core's trust could not be verified, so no credential was requested: \(reason)"
        case .invalidAnswer(let reason): "Core's answer does not belong to this recovery: \(reason)"
        }
    }
}

/// One device's recovery after restores and re-anchors of Core, over its protected store. Calls take turns; a call made
/// while another runs is refused with ``DeviceRecoveryError/busy``. Every step that must survive a crash is stored
/// before the step that depends on it, so a new instance over the same store continues where the last one stopped.
public actor DeviceRecovery {
    let vault: any RecoveryVault
    let clock: any WallClock
    let limits: ProtocolLimits
    private var running = false

    public init(vault: any RecoveryVault, clock: any WallClock, limits: ProtocolLimits = .standard) {
        self.vault = vault
        self.clock = clock
        self.limits = limits
    }

    var nowMilliseconds: Int64 { clock.now().millisecondsSince1970 }

    // MARK: Records

    /// The stored membership, if any.
    public func membership() throws -> EnrolledMembership? {
        try vault.membership().map { try EnrolledMembership(canonicalBytes: $0, limits: enrollmentRecordLimits) }
    }

    /// The stored recovery record, if any.
    public func record() throws -> DeviceRecoveryRecord? {
        try vault.recovery().map { try DeviceRecoveryRecord(canonicalBytes: $0, limits: recoveryRecordLimits) }
    }

    // MARK: Recovering

    /// One pass of the recovery: asks Core where its recovery stands, reports this device's evidence once per run,
    /// and once Core is released, re-anchors the engine's trust with the owner's text when one is given, verifies
    /// Core's trust and replaces the credential a restore or a re-anchor run retired.
    ///
    /// - Parameters:
    ///   - engine: This membership's engine. Core's trust after the release is offered to it and installed only if it
    ///     verifies against the trust the engine holds; the pass returns the update for the caller to persist.
    ///   - signer: This installation's current roster signing key, which signs the evidence and the request.
    ///   - lastTrust: The exact trust update the engine acts under: the one the device verified last. A new evidence
    ///     report carries it.
    ///   - transport: A transport to Core's origin that presents this device's client certificate and accepts only a
    ///     server key the roster pins: the transport of the device's `HTTPCoreLink`.
    ///   - reanchor: The owner's `lisa-reanchor:2:` text for this device, as the platform read it, once Core's signing
    ///     key was lost and a re-anchor run replaced it (R2 plan §6). It must name this membership's dataset and
    ///     device. Once the run is released, after the evidence, the pass fetches the proof the text names unless the
    ///     engine trusts the text's key already, and the engine installs it only if it verifies against the trust the
    ///     engine holds; Core's current trust is offered after that. A refused proof installs nothing.
    public func recover(
        engine: SyncEngine, signer: any P256SigningKeyHandle, lastTrust: Data, transport: any APITransport,
        reanchor: ReanchorStatement? = nil
    ) async throws -> RecoveryPass {
        guard !running else { throw DeviceRecoveryError.busy }
        running = true
        defer { running = false }
        guard let membership = try membership() else { throw DeviceRecoveryError.notEnrolled }
        guard engine.store.dataset == membership.dataset, engine.store.installation == membership.installation else {
            throw DeviceRecoveryError.mismatch("the engine is another installation's")
        }
        if let reanchor, reanchor.dataset != membership.dataset || reanchor.device != membership.device {
            throw DeviceRecoveryError.mismatch("the re-anchor text is for another dataset or device")
        }
        let stored = try record()
        if let stored, stored.dataset != membership.dataset || stored.installation != membership.installation {
            throw DeviceRecoveryError.inconsistentRecords
        }
        guard try await isActive(engine: engine, installation: membership.installation, signer: signer) else {
            return RecoveryPass(.revoked)
        }
        let link = HTTPRecoveryLink(transport: transport, limits: limits)
        let challenge: RecoveryChallenge
        do {
            challenge = try await link.challenge(.evidence, installation: membership.installation)
        } catch CoreLinkError.refused(let document, _) where document.code == .invalidValue {
            return RecoveryPass(.notRestored)
        } catch {
            return RecoveryPass(try progress(after: error, run: nil))
        }
        try check(challenge, purpose: .evidence, membership)
        var current: DeviceRecoveryRecord
        if let stored, stored.run == challenge.run {
            current = stored
        } else {
            current = try DeviceRecoveryRecord.started(
                dataset: membership.dataset, installation: membership.installation, run: challenge.run,
                epoch: challenge.epoch, nowMilliseconds: nowMilliseconds)
        }
        guard current.epoch == challenge.epoch else {
            throw DeviceRecoveryError.invalidAnswer("Core names another epoch for the run")
        }
        if current.recorded == nil,
            let stop = try await report(
                &current, challenge: challenge, membership, engine: engine, signer: signer, lastTrust: lastTrust,
                link: link)
        {
            return RecoveryPass(stop)
        }
        guard challenge.state == .released else { return RecoveryPass(.held(run: challenge.run)) }
        guard let offered = challenge.trust else {
            throw DeviceRecoveryError.invalidAnswer("a released run's challenge carries Core's trust")
        }
        var proof: Data?
        if let reanchor {
            switch try await reanchorTrust(reanchor, membership, engine: engine, link: link, run: challenge.run) {
            case .stopped(let stop): return RecoveryPass(stop)
            case .installed(let bytes): proof = bytes
            case .trusted: break
            }
        }
        let trust = try await install(offered, epoch: challenge.epoch, engine: engine)
        guard try await isActive(engine: engine, installation: membership.installation, signer: signer) else {
            return RecoveryPass(.revoked, trust: trust, reanchorProof: proof)
        }
        return RecoveryPass(
            try await replace(&current, membership, signer: signer, link: link), trust: trust, reanchorProof: proof)
    }

    // MARK: Steps

    /// Whether the trust the engine acts under keeps this installation active. An active installation's current key
    /// must be `signer`'s.
    func isActive(engine: SyncEngine, installation: InstallationID, signer: any P256SigningKeyHandle) async throws
        -> Bool
    {
        let trust = await engine.trust
        guard let member = try? trust.activeMember(installation) else { return false }
        guard member.currentSigningKey?.key == signer.publicKey else {
            throw DeviceRecoveryError.mismatch("the signing key is not the installation's current roster key")
        }
        return true
    }

    /// A challenge must be for this device's dataset and installation, and for `purpose`.
    func check(_ challenge: RecoveryChallenge, purpose: RecoveryChallengePurpose, _ membership: EnrolledMembership)
        throws
    {
        guard challenge.dataset == membership.dataset, challenge.installation == membership.installation,
            challenge.purpose == purpose
        else { throw DeviceRecoveryError.invalidAnswer("the challenge is for another device or purpose") }
    }

    /// Reports the evidence for the run: the stored report, sent again byte for byte, or a new one over `challenge`,
    /// stored before it is sent. A stored report whose challenge Core no longer takes is replaced once by a new one.
    /// Returns nil once Core recorded it, or else where the pass stops.
    func report(
        _ record: inout DeviceRecoveryRecord, challenge: RecoveryChallenge, _ membership: EnrolledMembership,
        engine: SyncEngine, signer: any P256SigningKeyHandle, lastTrust: Data, link: HTTPRecoveryLink
    ) async throws -> RecoveryProgress? {
        var fresh = record.evidence == nil
        if fresh {
            try await storeEvidence(
                &record, over: challenge, membership, engine: engine, signer: signer, lastTrust: lastTrust)
        }
        while true {
            guard let bytes = record.evidence else { throw DeviceRecoveryError.inconsistentRecords }
            let answer: RecoveryEvidenceAnswer
            do {
                answer = try await link.report(bytes)
            } catch CoreLinkError.refused(let document, _)
                where !fresh && [.expired, .replayed, .bindingMismatch].contains(document.code)
            {
                fresh = true
                try await storeEvidence(
                    &record, over: challenge, membership, engine: engine, signer: signer, lastTrust: lastTrust)
                continue
            } catch {
                return try progress(after: error, run: record.run)
            }
            let digest = try SignedRecoveryEvidence(canonicalBytes: bytes, limits: limits.controlJSON).evidenceDigest
            guard answer.run == record.run, answer.evidence == digest else {
                throw DeviceRecoveryError.invalidAnswer("Core recorded another report")
            }
            record = try record.recording(digest, nowMilliseconds: nowMilliseconds)
            try store(record)
            return nil
        }
    }

    /// Builds a new evidence report over `challenge` and stores it in the record before anything sends it.
    func storeEvidence(
        _ record: inout DeviceRecoveryRecord, over challenge: RecoveryChallenge, _ membership: EnrolledMembership,
        engine: SyncEngine, signer: any P256SigningKeyHandle, lastTrust: Data
    ) async throws {
        let bytes = try await evidence(
            over: challenge, membership, engine: engine, signer: signer, lastTrust: lastTrust)
        record = try record.storing(evidence: bytes, nowMilliseconds: nowMilliseconds)
        try store(record)
    }

    /// A new signed evidence report over `challenge`: the trust the engine acts under, the newest receipts the replica
    /// holds and the operations it sent to Core without a decision. While the report exceeds Core's control bound, the
    /// oldest receipts, then the oldest operations, are left out.
    func evidence(
        over challenge: RecoveryChallenge, _ membership: EnrolledMembership, engine: SyncEngine,
        signer: any P256SigningKeyHandle, lastTrust: Data
    ) async throws -> Data {
        let trust = try await requireCurrent(lastTrust, engine: engine)
        var receipts = try engine.store.newestReceipts(limit: RecoveryEvidenceBody.maximumReceipts).map {
            try SignedReceipt(canonicalBytes: $0, limits: limits.controlJSON)
        }
        var pending = try engine.store.possiblySubmitted(limit: RecoveryEvidenceBody.maximumPending)
        while true {
            let body = try RecoveryEvidenceBody(
                dataset: membership.dataset, installation: membership.installation, run: challenge.run,
                epoch: challenge.epoch, challenge: challenge.nonce, trust: trust,
                receipts: receipts.sorted { $0.body.operationID < $1.body.operationID }, pending: pending.sorted(),
                reportedMilliseconds: nowMilliseconds, signerKeyID: KeyID(signer.publicKey))
            let bytes = try await SignedMessage.sign(body, with: signer).canonicalBytes
            if bytes.count <= limits.controlJSON.maximumBytes { return bytes }
            if !receipts.isEmpty {
                receipts.removeLast(max(1, receipts.count / 8))
            } else if !pending.isEmpty {
                pending.removeLast(max(1, pending.count / 8))
            } else {
                throw DeviceRecoveryError.mismatch("the last trust leaves no room for a report within Core's bound")
            }
        }
    }

    /// The trust update the engine acts under, decoded. Anything else is not what this device verified last.
    func requireCurrent(_ bytes: Data, engine: SyncEngine) async throws -> TrustUpdate {
        let update: TrustUpdate
        do {
            update = try TrustUpdate(canonicalBytes: bytes, limits: limits.controlJSON)
        } catch {
            throw DeviceRecoveryError.mismatch("the last trust is not a trust update")
        }
        let held = await engine.trust
        guard update.roster.body.dataset == held.dataset, update.roster.body.version == held.version,
            update.roster.body.digest == held.digest
        else { throw DeviceRecoveryError.mismatch("the last trust is not the trust the engine acts under") }
        return update
    }

    /// What the re-anchor step of a pass did.
    enum ReanchorStep {
        /// The engine trusted the text's key already: nothing was fetched.
        case trusted
        /// The engine verified and installed the proof, whose exact bytes these are.
        case installed(Data)
        /// The proof could not be fetched, and the pass stops here with nothing installed.
        case stopped(RecoveryProgress)
    }

    /// Re-anchors the engine's trust with the owner's text `statement`: unless the engine trusts the text's key
    /// already, fetches the proof of Core's newest re-anchor, which the engine installs only if it is the proof the
    /// text names and verifies against the trust the engine holds (`SyncEngine.reanchorTrust`).
    func reanchorTrust(
        _ statement: ReanchorStatement, _ membership: EnrolledMembership, engine: SyncEngine, link: HTTPRecoveryLink,
        run: SyncID<RestoreKind>
    ) async throws -> ReanchorStep {
        if await engine.trust.core.signingKeys.contains(where: { $0.key == statement.coreKey }) { return .trusted }
        let proof: Data
        do {
            proof = try await link.reanchorProof(installation: membership.installation)
        } catch {
            return .stopped(try progress(after: error, run: run))
        }
        do {
            _ = try await engine.reanchorTrust(statement, proof: proof)
        } catch SyncEngineError.verificationFailed(let reason) {
            throw DeviceRecoveryError.untrusted(reason)
        }
        return .installed(proof)
    }

    /// Offers Core's trust after the release to the engine, which installs it only if it verifies against the trust
    /// this device holds; an update the engine holds already verifies as current. The trust the engine then acts
    /// under must be the run's epoch. Returns the update's exact bytes.
    func install(_ offered: TrustUpdate, epoch: RecoveryEpoch, engine: SyncEngine) async throws -> Data {
        let bytes = offered.canonicalBytes
        do {
            try await engine.updateTrust(bytes)
        } catch SyncEngineError.verificationFailed(let reason) {
            throw DeviceRecoveryError.untrusted(reason)
        }
        guard await engine.trust.epoch == epoch else {
            throw DeviceRecoveryError.untrusted("the verified trust is not the run's epoch")
        }
        return bytes
    }

    /// Registers the run's new credential: stored before the first request, the same for every request of the run,
    /// and switched to only after Core confirms.
    func replace(
        _ record: inout DeviceRecoveryRecord, _ membership: EnrolledMembership, signer: any P256SigningKeyHandle,
        link: HTTPRecoveryLink
    ) async throws -> RecoveryProgress {
        if record.replacedMilliseconds != nil { return .recovered(membership) }
        if record.credential == nil {
            record = try record.storing(credential: RandomTokens.bytes(32), nowMilliseconds: nowMilliseconds)
            try store(record)
        }
        guard let credential = record.credential else { throw DeviceRecoveryError.inconsistentRecords }
        let challenge: RecoveryChallenge
        do {
            challenge = try await link.challenge(.credential, installation: membership.installation)
        } catch {
            return try progress(after: error, run: record.run)
        }
        try check(challenge, purpose: .credential, membership)
        guard challenge.run == record.run, challenge.epoch == record.epoch, challenge.state == .released else {
            throw DeviceRecoveryError.invalidAnswer("the credential's challenge is for another run")
        }
        let body = try RecoveryCredentialBody(
            dataset: membership.dataset, installation: membership.installation, run: record.run, epoch: record.epoch,
            challenge: challenge.nonce, credentialVerifier: Digests.sha256(credential),
            requestedMilliseconds: nowMilliseconds, signerKeyID: KeyID(signer.publicKey))
        let answer: RecoveryCredentialAnswer
        do {
            answer = try await link.replace(try await SignedMessage.sign(body, with: signer).canonicalBytes)
        } catch {
            return try progress(after: error, run: record.run)
        }
        guard answer.installation == membership.installation, answer.run == record.run, answer.epoch == record.epoch
        else { throw DeviceRecoveryError.invalidAnswer("Core replaced another installation's or run's credential") }
        let updated = try membership.replacingCredential(credential)
        try vault.storeMembership(updated.canonicalBytes)
        record = try record.replaced(at: answer.replacedMilliseconds, nowMilliseconds: nowMilliseconds)
        try store(record)
        return .recovered(updated)
    }

    /// Where a pass stops after a request failed: Core's refusal, a transport failure or an unusable answer. Any other
    /// error is thrown.
    func progress(after error: any Error, run: SyncID<RestoreKind>?) throws -> RecoveryProgress {
        switch error {
        case CoreLinkError.refused(let document, let delay):
            switch document.code {
            case .revoked: return .revoked
            case .forbidden: return run.map { .awaitingOwner(run: $0) } ?? .refused(document.code, document.detail)
            case .temporarilyUnavailable, .throttled: return .waiting(.coreBusy(retryAfterSeconds: delay))
            default: return .refused(document.code, document.detail)
            }
        case let error as CoreLinkError:
            return .waiting(.unreachable(error.description))
        case let error as APITransportError:
            return .waiting(.unreachable(error.description))
        default:
            throw error
        }
    }

    func store(_ record: DeviceRecoveryRecord) throws {
        try vault.storeRecovery(record.canonicalBytes)
    }
}
