// Reconciliation with Core in the plan's order (R2 plan §3.3 step 5): refresh verified trust, revocation, policy
// and epoch; stop on lost authority; recover the baseline; send eligible operations dependency-first; collect
// verified decisions; settle held deletes whose origin lost authority; rebuild and release in bounded passes; then
// raw cleanup after committed deletions (§3.4). Every step is durable on its own, so a failure or interruption
// resumes on the next call.

import Foundation
import LisaCrypto
import LisaReplicaStore
import LisaSyncProtocol
import LisaTrust

extension SyncEngine {
    /// Reconciles with Core once. Throws on lost authority, failed verification or a transport failure; what was
    /// already installed or recorded stays, and pending work is never discarded.
    public func reconcile(with core: some CoreLink) async throws -> ReconcileReport {
        try beginReconciling()
        defer { endReconciling() }
        var report = ReconcileReport()
        _ = try ownMembership()
        if let revoked = try updateTrust(try await core.trust()) {
            report.trustInstalled = true
            report.revokedOrigins = revoked
        }
        _ = try ownMembership()
        try await catchUp(core, report: &report)
        try await submitPending(core, report: &report)
        try await catchUp(core, report: &report)
        if try await settleHolds(core, report: &report) { try await catchUp(core, report: &report) }
        if try await settle() { report.remainingWork = true }
        _ = try store.retireGenerations()
        if try await cleanUp(report: &report) { report.remainingWork = true }
        report.installedThrough = try store.position().cursor
        return report
    }

    // MARK: Raw cleanup

    /// Runs raw cleanup after committed deletions (R2 plan §3.4, R2-DEC-45) in bounded passes, yielding between
    /// them, and once no envelope or base of a deleted item remains, its storage step: the index `optimize` when due
    /// and the truncating checkpoint, which readers may keep due. Returns whether cleanup passes remain.
    func cleanUp(report: inout ReconcileReport) async throws -> Bool {
        for _ in 0..<max(limits.cleanupPasses, 1) {
            let pass = try store.cleanUpDeletions(
                maximumOperations: limits.cleanupBatch, nowMilliseconds: nowMilliseconds)
            report.retired += pass.retired
            report.recoverable += pass.kept
            if !pass.remaining {
                let step = try store.maintainStorage(
                    nowMilliseconds: nowMilliseconds, waitMilliseconds: limits.checkpointWaitMilliseconds)
                report.checkpointBlocked = step.due && !step.truncated
                return false
            }
            await Task.yield()
        }
        return true
    }

    // MARK: Baseline

    /// Installs verified change batches from the installed position, or recovers from a snapshot when the epoch
    /// differs, nothing is installed yet, a snapshot is staging or Core can no longer continue the cursor.
    func catchUp(_ core: some CoreLink, report: inout ReconcileReport) async throws {
        var budget = max(limits.catchUpPages, 1)
        while budget > 0 {
            let position = try store.position()
            if let staging = try store.stagingStatus(), staging.epoch != trust.epoch {
                try store.abandonStaging()
                continue
            }
            if try store.stagingStatus() != nil || position.epoch != trust.epoch {
                guard try await recoverSnapshot(core, report: &report, budget: &budget) else { break }
                continue
            }
            let reply = try await core.changes(
                scope: scope, epoch: trust.epoch, after: LogPosition(position.cursor),
                maximumRecords: pageRecords)
            budget -= 1
            switch reply {
            case .snapshotRequired:
                guard try await recoverSnapshot(core, report: &report, budget: &budget) else { break }
            case .batch(let bytes):
                let page = try verifiedPage(bytes, after: position.cursor)
                _ = try store.applyBatch(page)
                report.pages += 1
                if page.through == page.cut { return }
                await Task.yield()
            }
        }
        report.remainingWork = true
    }

    /// Stages, projects and publishes a snapshot within the page budget. Returns true once a snapshot was
    /// published, false when the budget ran out with staging kept for the next call. An unusable staged cut is
    /// abandoned once and started again; the installed view stays untouched until publication.
    func recoverSnapshot(_ core: some CoreLink, report: inout ReconcileReport, budget: inout Int) async throws
        -> Bool
    {
        var restarted = false
        while true {
            if let staging = try store.stagingStatus(), staging.complete {
                while try store.projectStaging() > 0 { await Task.yield() }
                switch try store.publishStaged() {
                case .published(let cut):
                    report.snapshotPublished = cut
                    return true
                case .needsProjection, .incomplete:
                    await Task.yield()
                    continue
                }
            }
            guard budget > 0 else { return false }
            let staging = try store.stagingStatus()
            let after = staging?.nextAfter ?? 0
            let reply = try await core.snapshot(
                scope: scope, cut: try staging.map { try LogPosition($0.cut) }, after: LogPosition(after),
                maximumRecords: pageRecords)
            budget -= 1
            switch reply {
            case .cutUnavailable:
                guard staging != nil, !restarted else {
                    throw SyncEngineError.protocolViolation("Core offered no snapshot cut")
                }
                try store.abandonStaging()
                restarted = true
            case .page(let bytes):
                let page = try verifiedPage(bytes, after: after)
                do {
                    _ = try store.stagePage(page, startedMilliseconds: nowMilliseconds)
                    report.pages += 1
                } catch ReplicaError.invalidStaging(let detail) {
                    guard !restarted else { throw SyncEngineError.protocolViolation("snapshot: \(detail)") }
                    try store.abandonStaging()
                    restarted = true
                } catch ReplicaError.rewind {
                    throw SyncEngineError.protocolViolation("the snapshot cut precedes the installed position")
                }
            }
            await Task.yield()
        }
    }

    // MARK: Submission

    /// Records requested per batch or page: the engine's bound, within the batch decoding bound.
    var pageRecords: Int { min(max(limits.batchRecords, 1), store.protocolLimits.maximumBatchOperations) }

    /// Sends eligible undecided operations dependency-first with their writer links, in bounded batches, and
    /// records each verified answer. An operation is marked submitted before the request leaves, so a lost answer
    /// shows as "waiting to sync" and is recovered by resubmission or lookup.
    func submitPending(_ core: some CoreLink, report: inout ReconcileReport) async throws {
        let protocolLimits = store.protocolLimits
        var sent = Set<OperationID>()
        for _ in 0..<max(limits.submissionRounds, 1) {
            let candidates = try store.pendingSubmissions(
                includeReceived: limits.relay, limit: sent.count + protocolLimits.maximumBatchOperations
            ).filter { !sent.contains($0.id) }
            guard !candidates.isEmpty else { return }
            var batch = [StoredOperation]()
            for operation in candidates where batch.count < protocolLimits.maximumBatchOperations {
                // Recheck right before sending: a hold, tombstone or revocation may have arrived meanwhile.
                guard try store.maySubmit(operation.id) else { continue }
                batch.append(operation)
            }
            var links = try store.writerLinks(for: Set(batch.map(\.dot.incarnation)))
            while !batch.isEmpty, Self.encodedSize(batch.map(\.bytes) + links) > protocolLimits.maximumBatchBytes {
                batch.removeLast()
                links = try store.writerLinks(for: Set(batch.map(\.dot.incarnation)))
            }
            guard !batch.isEmpty else { return }
            try store.markSubmitted(batch.map(\.id))
            sent.formUnion(batch.map(\.id))
            let replies = try await core.submit(links: links, operations: batch.map(\.bytes))
            guard replies.count == batch.count else {
                throw SyncEngineError.protocolViolation("\(replies.count) answers for \(batch.count) operations")
            }
            report.submitted += batch.count
            for (operation, reply) in zip(batch, replies) {
                try record(reply, for: operation, report: &report)
            }
            await Task.yield()
        }
        report.remainingWork = true
    }

    /// Records one verified answer for an operation held here.
    func record(_ reply: SubmissionReply, for operation: StoredOperation, report: inout ReconcileReport) throws {
        let body = try heldBody(operation.bytes)
        switch reply {
        case .receipt(let bytes):
            if try recordReceipt(bytes, for: body) { report.decided += 1 }
        case .waiting(let bytes):
            let wait: DependencyWaitBody
            do {
                wait = try CoreStatementVerification.dependencyWait(
                    SignedDependencyWait(canonicalBytes: bytes, limits: store.protocolLimits.controlJSON), for: body,
                    trust: trust)
            } catch let error as ProtocolError {
                throw SyncEngineError.verificationFailed("dependency wait for \(body.operationID): \(error)")
            }
            try store.recordCoreWaiting(
                body.operationID, missing: wait.missing, observedMilliseconds: wait.observedMilliseconds)
            report.waiting += 1
        case .deferred, .unknown:
            report.deferred += 1
        }
    }

    /// The size of items once base64url-encoded with a little framing each, as a request body carries them.
    static func encodedSize(_ items: [Data]) -> Int {
        items.reduce(0) { $0 + PeerOffer.encodedSize(of: $1) }
    }

    // MARK: Held deletes

    /// Settles holds of undecided deletes whose origin lost authority (§3.4): looks the decision up by identity and
    /// digest, never resubmitting the delete; without one, requests a final non-application proof bound to a fresh
    /// challenge and verifies every binding against the held delete. A proof or rejection releases the hold only
    /// once installed coverage reaches it. Anything uncertain keeps the item suppressed and marks it for review.
    /// Returns whether a decision or disposition was recorded, so coverage should be caught up.
    func settleHolds(_ core: some CoreLink, report: inout ReconcileReport) async throws -> Bool {
        var lookups = 0
        var recorded = false
        for hold in try store.holds() where hold.disposition == nil {
            guard let status = try store.status(of: hold.deletion), status.decision == nil,
                let bytes = try store.signedOperation(hold.deletion)
            else { continue }
            let body = try heldBody(bytes)
            guard body.type.verb == .delete, trust.revocations.isRevoked(body.dot.origin) else { continue }
            guard lookups < max(limits.dispositionLookups, 1) else {
                report.remainingWork = true
                return recorded
            }
            lookups += 1
            if case .receipt(let receipt) = try await core.lookup(operation: body.operationID, digest: body.digest) {
                if try recordReceipt(receipt, for: body) { report.decided += 1 }
                recorded = true
                continue
            }
            let lookup = try FinalNonApplicationLookup(
                challenge: RandomTokens.bytes(32), dataset: trust.dataset, epoch: trust.epoch,
                headConfirmation: trust.body.headConfirmation,
                revocation: RevocationReference(rosterVersion: trust.version, rosterDigest: trust.digest),
                originKeyID: body.signerKeyID, dot: body.dot, operationID: body.operationID, bodyDigest: body.digest)
            switch try await core.finalNonApplication(lookup.canonicalBytes) {
            case .proof(let proofBytes):
                let proof: FinalNonApplicationProofBody
                do {
                    proof = try CoreStatementVerification.finalNonApplication(
                        SignedFinalNonApplicationProof(
                            canonicalBytes: proofBytes, limits: store.protocolLimits.controlJSON),
                        lookup: lookup, requester: store.installation, held: body, trust: trust)
                } catch let error as ProtocolError {
                    throw SyncEngineError.verificationFailed("final non-application for \(body.operationID): \(error)")
                }
                try store.recordFinalNonApplication(
                    deletion: body.operationID, epoch: proof.epoch, coveredPosition: proof.coveredPosition,
                    proof: proofBytes)
                report.dispositions += 1
                recorded = true
            case .decided(let receipt):
                if try recordReceipt(receipt, for: body) { report.decided += 1 }
                recorded = true
            case .unavailable:
                try store.markHoldsNeedReview(deletions: [body.operationID])
                report.holdsNeedingReview += 1
            }
        }
        return recorded
    }
}
