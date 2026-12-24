// Nearby exchange (R2 plan §3.3 custody): inventories, offers of exact signed bytes a peer lacks, verified intake
// and custody acknowledgement. The sender and every origin are verified independently before bytes persist; custody
// is acknowledged only once durable and never stands for a decision. Held or deleted content never leaves.

import Foundation
import LisaReplicaStore
import LisaSyncProtocol
import LisaTrust

extension SyncEngine {
    /// What this replica holds and wants, for a peer session. Holes due for another request count an attempt with
    /// exponential backoff and jitter; a hole whose attempts are used up must come from Core or be reviewed.
    public func inventory() throws -> PeerInventory {
        _ = try ownMembership()
        let now = nowMilliseconds
        for request in try store.gapRequests() where request.isDue(atMilliseconds: now) {
            try store.recordGapAttempt(request.gap, nextAttemptMilliseconds: now + backoff(attempts: request.attempts))
        }
        return PeerInventory(
            ranges: try store.receivedRanges(), wanted: try store.missingOperations(),
            undecided: try store.localStatuses(undecidedOnly: true).map(\.operation))
    }

    /// The delay before the next request for a hole: doubling from the base, capped, with up to half of it added as
    /// jitter.
    func backoff(attempts: Int) -> Int64 {
        let base = max(limits.gapBackoffMilliseconds, 1)
        let doubled = base << Int64(min(max(attempts, 0), 20))
        let delay = min(doubled, max(limits.maximumGapBackoffMilliseconds, base))
        return delay + Int64.random(in: 0...(delay / 2))
    }

    /// What to send a peer: the operations it asked for, then those its ranges lack, dependency-first and only if
    /// they may still leave this device; the writer links they need, ahead of them; and the Core receipts held for
    /// them and for the peer's own undecided operations. Bounded by the batch count and the nearby frame size.
    public func offer(for inventory: PeerInventory, to peer: InstallationID) throws -> PeerOffer {
        try requirePeer(peer)
        let protocolLimits = store.protocolLimits
        let maximum = protocolLimits.maximumBatchOperations
        var chosen = [StoredOperation]()
        var seen = Set<OperationID>()
        for operation in try store.operations(Array(inventory.wanted.prefix(maximum)), limit: maximum)
            + store.operations(missingFrom: inventory.ranges, limit: maximum)
        where chosen.count < maximum && seen.insert(operation.id).inserted {
            chosen.append(operation)
        }
        let decided = chosen.map(\.id) + inventory.undecided.prefix(maximum)
        var offer = PeerOffer(
            links: try store.writerLinks(for: Set(chosen.map(\.dot.incarnation))),
            operations: chosen.map(\.bytes), receipts: try store.receipts(for: decided))
        while !offer.isEmpty, offer.encodedBytes > protocolLimits.maximumNearbyFrameBytes {
            if !chosen.isEmpty {
                chosen.removeLast()
                offer = PeerOffer(
                    links: try store.writerLinks(for: Set(chosen.map(\.dot.incarnation))),
                    operations: chosen.map(\.bytes), receipts: offer.receipts)
            } else {
                offer = PeerOffer(links: offer.links, operations: [], receipts: Array(offer.receipts.dropLast()))
            }
        }
        return offer
    }

    /// Takes an offer from a peer: verifies each writer link and operation against verified trust before storing
    /// it, then relayed receipts against the operations held here. Intake stops early, keeping what it took, when
    /// the store throttles waiting work or reaches its reserve. Releases dependents in bounded passes afterwards.
    public func accept(_ offer: PeerOffer, from peer: InstallationID) async throws -> PeerAcceptance {
        try requirePeer(peer)
        let protocolLimits = store.protocolLimits
        guard offer.operations.count <= protocolLimits.maximumBatchOperations,
            offer.links.count <= protocolLimits.maximumBatchOperations,
            offer.receipts.count <= 2 * protocolLimits.maximumBatchOperations,
            offer.encodedBytes <= protocolLimits.maximumNearbyFrameBytes
        else { throw SyncEngineError.limitExceeded("the offer exceeds the nearby batch bounds") }
        let now = nowMilliseconds
        var refused = 0
        for bytes in offer.links {
            do {
                let link = try SignedMessage<WriterLink>(canonicalBytes: bytes, limits: protocolLimits.controlJSON)
                guard link.body.installation != store.installation else { continue }
                _ = try MemberAuthorization.writerLink(link, trust: trust)
                if try store.recordPeerWriterLink(link, receivedMilliseconds: now) == .identityConflict { refused += 1 }
            } catch is ProtocolError {
                refused += 1
            } catch ReplicaError.refused {
                refused += 1
            }
        }
        var custody = [OperationID]()
        var stoppedEarly = false
        intake: for (index, bytes) in offer.operations.enumerated() {
            if index > 0, index % max(limits.intakeYieldInterval, 1) == 0 { await Task.yield() }
            let operation: SignedOperation
            do {
                operation = try SignedOperation(canonicalBytes: bytes, limits: protocolLimits.operationJSON)
                _ = try MemberAuthorization.operation(operation, trust: trust)
            } catch is ProtocolError {
                refused += 1
                continue
            }
            do {
                switch try store.receive(operation, source: .peer, receivedMilliseconds: now) {
                case .stored, .duplicate: custody.append(operation.body.operationID)
                case .identityConflict: refused += 1
                }
            } catch ReplicaError.throttled, ReplicaError.insufficientStorage {
                stoppedEarly = true
                break intake
            } catch ReplicaError.refused {
                refused += 1
            }
        }
        var decisions = 0
        for bytes in offer.receipts {
            do {
                if try recordRelayedReceipt(bytes) { decisions += 1 }
            } catch is SyncEngineError {
                refused += 1
            } catch is ProtocolError {
                refused += 1
            }
        }
        try await settle()
        return PeerAcceptance(custody: custody, refused: refused, decisions: decisions, stoppedEarly: stoppedEarly)
    }

    /// Verifies a relayed receipt against the operation it names, if held here, and records the decision.
    func recordRelayedReceipt(_ bytes: Data) throws -> Bool {
        let receipt = try SignedReceipt(canonicalBytes: bytes, limits: store.protocolLimits.controlJSON)
        guard let held = try store.signedOperation(receipt.body.operationID) else { return false }
        return try recordReceipt(bytes, for: heldBody(held))
    }

    /// Records a peer's acknowledgement of durable custody: this installation's own operations among them show as
    /// shared with a nearby device. Custody never implies a decision.
    public func acknowledge(_ custody: [OperationID], from peer: InstallationID) throws {
        try requirePeer(peer)
        let own = try custody.prefix(store.protocolLimits.maximumBatchOperations).filter {
            try store.status(of: $0)?.source == .local
        }
        try store.markShared(own)
    }
}
