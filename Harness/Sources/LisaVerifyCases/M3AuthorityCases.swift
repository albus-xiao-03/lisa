// M3 authority case (R2 plan §3.3, §5.1, §9 M3, §10 L04–L06, L14, L16, L28): Core decides each operation once.
// Two enrolled members keep production replicas on real files and reach Lisa Core through the production engine and
// member link; the case also forwards their exact envelopes as a relay would, and signs altered ones as an attacker
// with a member's key would. Core is the real host in Core mode, in process (CoreBench.swift).

import Foundation
import LisaAPIContract
import LisaCoreLink
import LisaCrypto
import LisaHost
import LisaMerge
import LisaReplicaStore
import LisaSyncEngine
import LisaSyncProtocol
import LisaTime
import LisaTrust
import LisaVerifyKit

/// A member's replica: the production store on a real file in the case's directory, the sync engine over it, and the
/// member's link to Core.
struct BenchReplica: Sendable {
    let member: BenchMember
    let store: ReplicaStore
    let engine: SyncEngine
    let link: HTTPCoreLink

    init(_ member: BenchMember, name: String, in directory: URL, clock: ManualWallClock, transports: BenchTransports)
        throws
    {
        self.member = member
        store = try ReplicaStore(
            path: directory.appendingPathComponent("\(name).sqlite").path, dataset: member.membership.dataset,
            installation: member.installation)
        engine = try SyncEngine(
            store: store, signer: member.candidate.signer, trust: try member.membership.verifiedTrust(), clock: clock)
        link = try member.link(transports)
    }

    /// Saves a change to task `id` through the engine, as the owner's edit on this device.
    func save(
        _ verb: SyncVerb, _ id: String, _ payload: [String: CanonicalValue] = [:], observing fields: [String] = []
    ) async throws -> OperationID {
        let intent = LocalIntent(
            OperationType(.task, verb), entity: try benchReference(id), payload: .object(payload),
            observed: .current(fields: fields))
        switch try await engine.save(intent) {
        case .saved(let operation, _): return operation
        case .duplicateCommand(let operation): return operation
        }
    }

    func reconcile() async throws -> ReconcileReport { try await engine.reconcile(with: link) }

    func summary(_ operation: OperationID) throws -> StatusSummary? { try store.status(of: operation)?.summary }

    func titles(_ id: String) throws -> [String] {
        benchValues(try store.entity(EntityKey(.task, try benchReference(id))))
    }

    /// The operation's exact signed bytes and its writer's link, as a relay forwards them.
    func envelope(_ operation: OperationID) throws -> (link: Data, operation: Data) {
        guard let bytes = try store.signedOperation(operation) else { throw BenchFailure("no envelope") }
        let body = try SignedOperation(canonicalBytes: bytes, limits: store.protocolLimits.operationJSON).body
        guard let link = try store.writerLink(body.dot.incarnation) else { throw BenchFailure("no writer link") }
        return (link, bytes)
    }
}

/// `operation`'s body again with other content under the same identity, or under another dataset and identity.
func altered(
    _ bytes: Data, payload: [String: CanonicalValue], dataset: DatasetID? = nil, operationID: OperationID? = nil
) throws -> OperationBody {
    let body = try SignedOperation(canonicalBytes: bytes, limits: ProtocolLimits.standard.operationJSON).body
    return try OperationBody(
        dataset: dataset ?? body.dataset, dot: body.dot, operationID: operationID ?? body.operationID, type: body.type,
        entityID: body.entityID, payload: .object(payload), dependencies: body.dependencies, observed: body.observed,
        policyVersion: body.policyVersion, auditMilliseconds: body.auditMilliseconds, signerKeyID: body.signerKeyID,
        recoveryHead: body.recoveryHead)
}

func deferredReason(_ reply: LisaSyncEngine.SubmissionReply?) -> String? {
    if case .deferred(let reason) = reply { return reason }
    return nil
}

/// A reply's kind, for a failure's description.
func replyKind(_ reply: LisaSyncEngine.SubmissionReply) -> String {
    switch reply {
    case .receipt: "receipt"
    case .waiting: "waiting"
    case .unknown: "unknown"
    case .deferred(let reason): "deferred \(reason)"
    }
}

func receiptBody(_ reply: LisaSyncEngine.SubmissionReply?) -> ReceiptBody? {
    guard case .receipt(let bytes) = reply else { return nil }
    return try? SignedReceipt(canonicalBytes: bytes, limits: ProtocolLimits.standard.controlJSON).body
}

struct AuthorityCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-AUTHORITY", "Core decides once: loss, replay, order, authority and restart", session: "M3-CORE",
        scenarios: ["L04", "L05", "L06", "L14", "L16", "L28"],
        requirements: ["SYNC-01", "SYNC-02", "SYNC-03", "TRUST-03", "API-03"],
        procedure: """
            Opens a synthetic Lisa Core in process and enrolls two members, each with a replica on a real file and \
            the production engine. Saves and reconciles; loses Core's reply to a submission and reconciles again; \
            relays a decided operation through the other member; reuses an operation ID with other content; sends an \
            operation before its dependency; sends a batch with a forged signature beside a genuine operation, and an \
            operation for another dataset; revokes a member and relays its genuine work; offers a member older trust; \
            restarts Core. Expects one decision per operation across loss and relay, other content under a recorded \
            identity deferred, a dependency wait that resolves without loss, forged and foreign work never decided, \
            the revoked origin's work rejected and its credential refused, the rollback refused, and every decision \
            and position kept across the restart.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "authority") { checks in
            let clock = benchClock()
            let core = try CoreBench(in: context.scratch, name: "core", clock: clock)
            let host = try core.open()
            defer { host.close() }
            let transports = BenchTransports(core: core)
            transports.attach(try core.deviceAPI(host))
            let mac = try BenchReplica(
                try await CoreBench.enroll(host, name: "Authority Mac", clock: clock, transports: transports),
                name: "mac", in: context.scratch, clock: clock, transports: transports)
            let phone = try BenchReplica(
                try await CoreBench.enroll(
                    host, name: "Authority iPhone", deviceClass: .iphone, clock: clock, transports: transports),
                name: "iphone", in: context.scratch, clock: clock, transports: transports)

            // A save, Core's decision and the other member's catch-up.
            let created = try await mac.save(.create, "t1", benchTask("Plan"))
            let first = try await mac.reconcile()
            let createdStatus = try mac.summary(created)
            checks.expect(
                first.submitted == 1 && first.decided == 1 && createdStatus == .committed,
                "SYNC-03 Core decides a member's saved operation and the device records the decision")
            _ = try await phone.reconcile()
            checks.expect(try phone.titles("t1") == ["Plan"], "SYNC-02 the other member installs Core's decision")

            // L14: Core's reply is lost after it decided; the device recovers the decision, and Core decides once.
            let renamed = try await mac.save(.update, "t1", ["title": .string("Plan the trip")], observing: ["title"])
            let decidedBefore = try await CoreBench.status(host).decidedOperations
            transports.loseReplies(to: "/v2/operations")
            let lost = try? await mac.reconcile()
            let afterLoss = try mac.summary(renamed)
            var status = try await CoreBench.status(host)
            checks.expect(
                lost == nil && afterLoss != .committed && status.decidedOperations == decidedBefore + 1,
                "L14 Core decided the operation whose reply was lost, and the device does not yet know it")
            _ = try await mac.reconcile()
            let recovered = try mac.summary(renamed)
            status = try await CoreBench.status(host)
            checks.expect(
                recovered == .committed && status.decidedOperations == decidedBefore + 1,
                "L14 the next reconciliation recovers the decision, and Core decided the operation once")

            // L04: the same operation relayed by another member returns the recorded decision and changes nothing.
            let relayed = try mac.envelope(renamed)
            let relayReplies = try await phone.link.submit(links: [relayed.link], operations: [relayed.operation])
            // The receipt Core recorded, looked up by identity and digest as the engine does.
            let digest = try SignedOperation(
                canonicalBytes: relayed.operation, limits: ProtocolLimits.standard.operationJSON
            ).body.digest
            var recorded: Data?
            if case .receipt(let bytes) = try await mac.link.lookup(operation: renamed, digest: digest) {
                recorded = bytes
            }
            var relayedReceipt: Data?
            if case .receipt(let bytes) = relayReplies.first { relayedReceipt = bytes }
            status = try await CoreBench.status(host)
            let relayHeld =
                relayedReceipt != nil && relayedReceipt == recorded
                && receiptBody(relayReplies.first)?.operationID == renamed
                && status.decidedOperations == decidedBefore + 1
            checks.expect(
                relayHeld,
                relayHeld
                    ? "L04 a relayed duplicate returns the recorded receipt and changes nothing"
                    : "L04 a relayed duplicate returns the recorded receipt and changes nothing (reply "
                        + "\(relayReplies.map(replyKind)), recorded \(recorded != nil), same bytes "
                        + "\(relayedReceipt == recorded), decided \(status.decidedOperations - decidedBefore))")

            // L05: other content under a recorded operation ID is deferred, never decided.
            let reused = try await SignedMessage.sign(
                try altered(relayed.operation, payload: ["title": .string("Other content")]),
                with: mac.member.candidate.signer)
            let reuseReplies = try await mac.link.submit(
                links: [relayed.link], operations: [reused.canonicalBytes])
            _ = try await phone.reconcile()
            status = try await CoreBench.status(host)
            let seenByPhone = try phone.titles("t1")
            checks.expect(
                deferredReason(reuseReplies.first) == "identity_conflict"
                    && status.decidedOperations == decidedBefore + 1 && seenByPhone == ["Plan the trip"],
                "L05 other content under a recorded operation ID is deferred as an identity conflict")

            // L06: an operation sent before its dependency waits at Core and is decided once the dependency arrives.
            let draft = try await phone.save(.create, "t5", benchTask("Draft"))
            let final = try await phone.save(.update, "t5", ["title": .string("Final")], observing: ["title"])
            let early = try phone.envelope(final)
            let earlyReplies = try await phone.link.submit(links: [early.link], operations: [early.operation])
            var waitingReply = false
            if case .waiting = earlyReplies.first { waitingReply = true }
            status = try await CoreBench.status(host)
            checks.expect(
                waitingReply && status.waitingOperations == 1,
                "L06 an operation sent before its dependency waits at Core, undecided")
            _ = try await phone.reconcile()
            _ = try await mac.reconcile()
            let draftStatus = try phone.summary(draft)
            let finalStatus = try phone.summary(final)
            let seenByMac = try mac.titles("t5")
            status = try await CoreBench.status(host)
            checks.expect(
                draftStatus == .committed && finalStatus == .committed && status.waitingOperations == 0
                    && seenByMac == ["Final"],
                "L06 once the dependency arrives both are decided and the other member sees the later edit")

            // L16 and API-03: a forged signature beside a genuine operation in one batch.
            let forgedTarget = try await phone.save(.create, "t2", benchTask("Forged"))
            let genuine = try await phone.save(.create, "t3", benchTask("Genuine"))
            let target = try phone.envelope(forgedTarget)
            let original = try SignedOperation(
                canonicalBytes: target.operation, limits: ProtocolLimits.standard.operationJSON)
            var signature = original.signature.rawRepresentation
            signature[signature.startIndex + 7] ^= 0x5A
            let forged = SignedOperation(
                body: original.body, signature: try P256Signature(rawRepresentation: signature))
            let decidedBeforeBatch = try await CoreBench.status(host).decidedOperations
            let batch = try await phone.link.submit(
                links: [target.link], operations: [forged.canonicalBytes, try phone.envelope(genuine).operation])
            status = try await CoreBench.status(host)
            checks.expect(
                batch.count == 2 && deferredReason(batch[0]) == "unauthorized"
                    && receiptBody(batch[1])?.outcome == .accepted
                    && status.decidedOperations == decidedBeforeBatch + 1,
                "L16 a forged signature is deferred as unauthorized while the genuine operation beside it is decided")

            // L16: an operation for another dataset is not decided.
            let foreign = try await SignedMessage.sign(
                try altered(
                    target.operation, payload: benchTask("Foreign"), dataset: .random(), operationID: .random()),
                with: phone.member.candidate.signer)
            var foreignRefused = false
            do {
                let replies = try await phone.link.submit(links: [target.link], operations: [foreign.canonicalBytes])
                foreignRefused = deferredReason(replies.first) != nil
            } catch {
                foreignRefused = true
            }
            status = try await CoreBench.status(host)
            checks.expect(
                foreignRefused && status.decidedOperations == decidedBeforeBatch + 1,
                "L16 an operation for another dataset is never decided")
            _ = try await phone.reconcile()

            // L16: a revoked origin. Its credential stops; its genuine work relayed afterwards is rejected.
            let olderTrust = try await mac.link.trust()
            let late = try await phone.save(.create, "t4", benchTask("After revocation"))
            let lateEnvelope = try phone.envelope(late)
            let revoked = try await CoreBench.owner(
                host, .post, CoreAdministrationRoutes.revocation(of: phone.member.installation.text))
            let stopped = (try? await phone.link.capabilities()) == nil
            let relayOfRevoked = try await mac.link.submit(
                links: [lateEnvelope.link], operations: [lateEnvelope.operation])
            let rejection = receiptBody(relayOfRevoked.first)
            checks.expect(
                revoked.status == 200 && stopped,
                "L16 the owner revokes a member and its credential is refused at once")
            checks.expect(
                rejection?.outcome == .rejected && rejection?.rejection?.code == "revoked_origin",
                "L16 the revoked origin's genuine work relayed after the revocation is rejected as revoked_origin")
            let learned = try await mac.reconcile()
            checks.expect(
                learned.trustInstalled && learned.revokedOrigins == 1,
                "TRUST-03 the other member installs the revocation from Core's trust")
            var rolledBack = false
            do {
                _ = try await mac.engine.updateTrust(olderTrust)
            } catch {
                rolledBack = true
            }
            checks.expect(rolledBack, "L16 older trust offered after the revocation is refused as a rollback")

            // L28 (Core's ledger portion): a restart keeps every decision and position.
            status = try await CoreBench.status(host)
            host.close()
            transports.attach(nil)
            let reopened = try core.open()
            defer { reopened.close() }
            transports.attach(try core.deviceAPI(reopened))
            let restarted = try await CoreBench.status(reopened)
            let after = try await mac.reconcile()
            checks.expect(
                restarted.decidedOperations == status.decidedOperations && restarted.position == status.position
                    && restarted.rosterVersion == status.rosterVersion && restarted.revokedDevices == 1,
                "L28 a Core restart keeps every decision, position and revocation")
            let keptView = try mac.titles("t1")
            checks.expect(
                after.submitted == 0 && after.decided == 0 && keptView == ["Plan the trip"],
                "L28 after the restart the device continues with no new decision and its view unchanged")
        }
        return checks.outcome(
            expected:
                "one decision per operation across loss, relay and restart; altered, forged, foreign and revoked work "
                + "never decided as genuine; rollback refused", context: context)
    }
}
