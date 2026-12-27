// The sync engine (R2 plan §3.1, §3.3): one reconciler per installation over its replica, verified trust and the
// signing port. It saves local changes (prepare, sign outside the store lock, commit), refreshes trust and applies
// revocations, reconciles with Core in the plan's order and exchanges custody with nearby members. It never records
// a decision, installs a batch or takes custody of anything it has not verified.

import Foundation
import LisaCrypto
import LisaMerge
import LisaReplicaStore
import LisaSyncProtocol
import LisaTime
import LisaTrust

/// The reconciler of one installation. Reads go to ``store`` directly; changes, exchange and reconciliation go
/// through the engine, which serializes them with the store's own transactions and yields during bounded work.
public actor SyncEngine {
    /// The replica. Its reads are safe from any task.
    public nonisolated let store: ReplicaStore
    /// The projection scope this replica installs.
    public nonisolated let scope: String
    /// The writer incarnation of this launch.
    public nonisolated let writer: WriterState
    public nonisolated let limits: SyncEngineLimits
    private let signer: any P256SigningKeyHandle
    private let clock: any WallClock
    private let trustPolicy: TrustPolicy
    /// The verified trust the engine acts under. Callers persist the updates it installs.
    public private(set) var trust: VerifiedTrust
    private var linkRecorded = false
    private var reconciling = false
    /// Local saves take turns: each prepares, signs and commits before the next prepares, so saves of one engine
    /// never make each other stale. Other writers and trust changes still can; a stale save prepares again.
    private var saving = false
    private var waitingSaves = [CheckedContinuation<Void, Never>]()

    /// Starts the engine for a launch: re-applies every verified revocation (idempotent) and allocates this launch's
    /// writer incarnation. The writer's link is signed before its first operation.
    public init(
        store: ReplicaStore, signer: any P256SigningKeyHandle, trust: VerifiedTrust, clock: any WallClock,
        scope: String = "all", limits: SyncEngineLimits = SyncEngineLimits(), trustPolicy: TrustPolicy = .standard
    ) throws {
        guard trust.dataset == store.dataset else { throw SyncEngineError.notAuthorized("trust for another dataset") }
        for origin in trust.revocations.entries.keys.sorted() {
            try store.applyRevocation(origin: origin)
        }
        self.store = store
        self.signer = signer
        self.trust = trust
        self.clock = clock
        self.scope = scope
        self.limits = limits
        self.trustPolicy = trustPolicy
        writer = try store.startWriter(startedMilliseconds: clock.now().millisecondsSince1970)
    }

    var nowMilliseconds: Int64 { clock.now().millisecondsSince1970 }

    // MARK: Authority

    /// The installation's current roster key, which must be the engine's signer.
    func signingKey() throws -> KeyValidity {
        let member = try ownMembership()
        guard let key = member.currentSigningKey, key.key == signer.publicKey else {
            throw SyncEngineError.signingKeyMismatch
        }
        return key
    }

    /// This installation's active membership; any other standing stops sync.
    func ownMembership() throws -> RosterMember {
        do {
            return try trust.activeMember(store.installation)
        } catch let error as ProtocolError {
            throw SyncEngineError.notAuthorized(error.description)
        }
    }

    /// A peer must be another active member, under trust that is still fresh enough to open a data session.
    func requirePeer(_ peer: InstallationID) throws {
        _ = try ownMembership()
        guard peer != store.installation else { throw SyncEngineError.unknownPeer }
        do {
            try trust.requireFresh(nowMilliseconds: nowMilliseconds, policy: trustPolicy)
            _ = try trust.activeMember(peer)
        } catch let error as ProtocolError where error.code == .staleTrust {
            throw SyncEngineError.notAuthorized(error.description)
        } catch is ProtocolError {
            throw SyncEngineError.unknownPeer
        }
    }

    /// Offers a canonical trust update from Core or a peer. A newer verified version is installed, and every
    /// origin it newly revokes stops taking effect at once: its undecided work leaves the view, its descendants are
    /// blocked for review and its deletes stay held. Returns how many origins were newly revoked, or nil when the
    /// update carries the version already held.
    @discardableResult
    public func updateTrust(_ bytes: Data) throws -> Int? {
        let next: VerifiedTrust
        do {
            let update = try TrustUpdate(canonicalBytes: bytes, limits: store.protocolLimits.controlJSON)
            switch try TrustEvaluator.evaluate(update, against: trust, policy: trustPolicy) {
            case .current: return nil
            case .install(let verified): next = verified
            }
        } catch let error as ProtocolError {
            throw SyncEngineError.verificationFailed("trust: \(error)")
        }
        return try install(next)
    }

    /// Re-anchors trust after the loss of Core's signing key (R2 plan §6 "Lost signer"): `statement` is the owner's
    /// `lisa-reanchor:2:` text for this installation's device and `proof` the exact bytes of the proof it names. Only
    /// an active member re-anchors. The re-anchor is verified against the held trust by
    /// ``TrustEvaluator/reanchor(statement:proofBytes:device:against:limits:policy:)`` and installed as
    /// ``updateTrust(_:)`` installs: at once and entirely, with pending local work kept and every origin the new
    /// roster newly revokes stopped. Returns how many origins were newly revoked, or nil when the held trust already
    /// holds the text's key. A refusal changes nothing. Callers persist the trust.
    @discardableResult
    public func reanchorTrust(_ statement: ReanchorStatement, proof: Data) throws -> Int? {
        let member = try ownMembership()
        let next: VerifiedTrust
        do {
            switch try TrustEvaluator.reanchor(
                statement: statement, proofBytes: proof, device: member.device, against: trust,
                limits: store.protocolLimits, policy: trustPolicy)
            {
            case .current: return nil
            case .install(let verified): next = verified
            }
        } catch let error as ProtocolError {
            throw SyncEngineError.verificationFailed("re-anchor: \(error)")
        }
        return try install(next)
    }

    /// Installs verified trust in place of the held trust and stops every origin it newly revokes; returns how many.
    private func install(_ next: VerifiedTrust) throws -> Int {
        let revoked = next.revocations.entries.keys.filter { !trust.revocations.isRevoked($0) }.sorted()
        trust = next
        for origin in revoked {
            try store.applyRevocation(origin: origin)
        }
        return revoked.count
    }

    // MARK: Local save

    /// Saves one local change: prepares against the current view, signs outside the store lock and commits
    /// atomically. Only a returned `.saved` means "Saved on this device". When the commit finds the preparation
    /// stale, the engine prepares and signs again with the same operation ID and the same reviewed context.
    public func save(_ intent: LocalIntent) async throws -> LocalSaveResult {
        await takeSaveTurn()
        defer { passSaveTurn() }
        let key = try signingKey()
        try await recordWriterLinkIfNeeded(key: key)
        let operationID = OperationID.random()
        let target = intent.target ?? EntityKey(intent.type.entity, intent.entity)
        var context: (observed: [ObservedField], dependencies: [DependencyReference])?
        var reason = "no attempt"
        for _ in 0..<max(limits.preparationAttempts, 1) {
            let preparation = try store.prepare(writer: writer.incarnation, entity: target)
            if let installed = preparation.epoch, installed != trust.epoch { throw SyncEngineError.recoveryPending }
            let reviewed = try context ?? Self.context(of: intent, view: preparation.view)
            context = reviewed
            let now = nowMilliseconds
            let head = RecoveryHeadReference(epoch: trust.epoch, confirmation: trust.body.headConfirmation)
            let body = try OperationBody(
                dataset: store.dataset,
                dot: Dot(origin: store.installation, incarnation: writer.incarnation, sequence: preparation.sequence),
                operationID: operationID, type: intent.type, entityID: intent.entity, payload: intent.payload,
                dependencies: reviewed.dependencies, observed: reviewed.observed,
                policyVersion: trust.body.policyVersion, auditMilliseconds: now, signerKeyID: key.keyID,
                recoveryHead: head, limits: store.protocolLimits)
            let signed = try await SignedMessage.sign(body, with: signer)
            // Trust may have changed while signing: recheck authority, policy and lineage before the commit.
            guard try signingKey() == key, body.policyVersion == trust.body.policyVersion,
                head == RecoveryHeadReference(epoch: trust.epoch, confirmation: trust.body.headConfirmation)
            else {
                reason = "trust changed while signing"
                continue
            }
            do {
                return try store.commitLocal(
                    signed, writer: writer.incarnation, command: intent.command, consumingDraft: intent.draft,
                    savedMilliseconds: now)
            } catch ReplicaError.stale(let detail) {
                reason = detail
            }
        }
        throw SyncEngineError.contention(reason)
    }

    /// Waits, in arrival order, until no other save of this engine is between preparation and commit.
    private func takeSaveTurn() async {
        guard saving else {
            saving = true
            return
        }
        await withCheckedContinuation { waitingSaves.append($0) }
    }

    /// Hands the turn to the next waiting save, if any.
    private func passSaveTurn() {
        if waitingSaves.isEmpty {
            saving = false
        } else {
            waitingSaves.removeFirst().resume()
        }
    }

    /// The reviewed context of an intent: observed field versions and the causal dependencies they imply, plus the
    /// item's creations and the intent's own dependencies.
    static func context(of intent: LocalIntent, view: EntityView?) throws -> (
        observed: [ObservedField], dependencies: [DependencyReference]
    ) {
        var dependencies = Set(intent.dependencies)
        for creation in view?.state.creations ?? [] {
            dependencies.insert(DependencyReference(operation: creation.operation, digest: creation.digest))
        }
        var observed = [ObservedField]()
        switch intent.observed {
        case .current(let fields):
            for field in Set(fields).sorted() {
                let candidates = view?.state.fields[field]?.candidates ?? []
                guard !candidates.isEmpty else { continue }
                observed.append(try ObservedField(field: field, versions: candidates.map(\.operation)))
                for candidate in candidates {
                    dependencies.insert(DependencyReference(operation: candidate.operation, digest: candidate.digest))
                }
            }
        case .reviewed(let fields):
            for field in fields where !field.versions.isEmpty {
                observed.append(try ObservedField(field: field.field, versions: field.versions.map(\.operation)))
                dependencies.formUnion(field.versions)
            }
        }
        return (observed, dependencies.sorted { $0.operation < $1.operation })
    }

    /// Signs and stores this launch's writer link before its first operation, so the link always travels ahead.
    private func recordWriterLinkIfNeeded(key: KeyValidity) async throws {
        guard !linkRecorded else { return }
        if try store.writerLink(writer.incarnation) != nil {
            linkRecorded = true
            return
        }
        let body = try WriterLink(
            dataset: store.dataset, installation: store.installation, incarnation: writer.incarnation,
            predecessor: writer.predecessor, predecessorLastSequence: writer.predecessorLastSequence,
            startedMilliseconds: writer.startedMilliseconds, signerKeyID: key.keyID)
        let link = try await SignedMessage.sign(body, with: signer)
        // A concurrent save may have stored the link while this one was signing.
        guard !linkRecorded, try store.writerLink(writer.incarnation) == nil else {
            linkRecorded = true
            return
        }
        try store.recordWriterLink(link)
        linkRecorded = true
    }

    // MARK: Bounded work

    /// Runs bounded release passes for dependents of newly decided, revoked or received operations, yielding
    /// between passes so interactive saves interleave. Returns whether work remains.
    @discardableResult
    public func settle() async throws -> Bool {
        for _ in 0..<max(limits.settlePasses, 1) {
            guard try store.releaseDependents() else { return false }
            await Task.yield()
        }
        return true
    }

    // MARK: Verification helpers

    /// Decodes an operation held here.
    func heldBody(_ bytes: Data) throws -> OperationBody {
        try SignedOperation(canonicalBytes: bytes, limits: store.protocolLimits.operationJSON).body
    }

    /// Verifies a receipt for an operation held here and records its decision. Returns whether it was new.
    func recordReceipt(_ bytes: Data, for body: OperationBody) throws -> Bool {
        let receipt: ReceiptBody
        do {
            receipt = try CoreStatementVerification.receipt(
                SignedReceipt(canonicalBytes: bytes, limits: store.protocolLimits.controlJSON), for: body,
                trust: trust)
        } catch let error as ProtocolError {
            throw SyncEngineError.verificationFailed("receipt for \(body.operationID): \(error)")
        }
        try requireAfterFloor(epoch: receipt.epoch, position: receipt.position, for: body.operationID)
        return try store.recordDecision(
            VerifiedDecision(
                operation: body.operationID, digest: body.digest, dot: body.dot, epoch: receipt.epoch,
                position: receipt.position, outcome: receipt.outcome, conflicts: receipt.conflicts, receipt: bytes))
    }

    /// Refuses a statement about a local operation that does not follow the position installed when it was saved
    /// (R2-DEC-09): Core decided the operation after that, so an earlier statement can only come from a key that was
    /// valid then, such as a retired one. Epochs order by the verified lineage, oldest first; a floor outside it is
    /// settled only by a statement of the current epoch.
    func requireAfterFloor(epoch: RecoveryEpoch, position: LogPosition, for operation: OperationID) throws {
        guard let floor = try store.statementFloor(of: operation) else { return }
        let lineage = (trust.recoveryHead?.body.ancestors ?? []) + [trust.epoch]
        let follows: Bool
        if epoch == floor.epoch {
            follows = position.value > floor.position
        } else if let statement = lineage.firstIndex(of: epoch), let saved = lineage.firstIndex(of: floor.epoch) {
            follows = statement > saved
        } else {
            follows = epoch == trust.epoch
        }
        guard follows else {
            throw SyncEngineError.verificationFailed(
                "statement for \(operation) at \(position.value) precedes the position installed when it was saved")
        }
    }

    /// Verifies a change batch or snapshot page that must continue `after` in the current epoch and scope.
    func verifiedPage(_ bytes: Data, after: Int64) throws -> VerifiedPage {
        do {
            let batch = try ChangeBatch(canonicalBytes: bytes, limits: store.protocolLimits.batchJSON)
            let header = try CoreStatementVerification.batch(
                batch, scope: scope, after: LogPosition(after), trust: trust)
            // The batch is of the current epoch, so its lineage is the verified recovery head's ancestors.
            return VerifiedPage(
                epoch: header.epoch, scope: header.scope, after: header.after, through: header.through,
                cut: header.cut, headerDigest: batch.header.exactDigest(purpose: .batch),
                records: try batch.decodedRecords(), lineage: trust.recoveryHead?.body.ancestors ?? [])
        } catch let error as ProtocolError {
            throw SyncEngineError.verificationFailed("batch after \(after): \(error)")
        }
    }

    func beginReconciling() throws {
        guard !reconciling else { throw SyncEngineError.busy }
        reconciling = true
    }

    func endReconciling() { reconciling = false }
}
