// Nearby exchange values (R2 plan §3.3 custody): an inventory of what a member holds, an offer of the exact signed
// bytes a peer lacks, and the result of taking custody. A transport (M6) frames and authenticates them; the
// receiving engine verifies every operation, writer link and receipt again, even from a trusted peer.

import Foundation
import LisaReplicaStore
import LisaSyncProtocol

/// What a member holds and wants.
public struct PeerInventory: Hashable, Sendable {
    /// Received writer ranges: what the member already holds.
    public let ranges: [WriterRange]
    /// Operations the member's work waits for and that it does not hold; a peer offers these first.
    public let wanted: [OperationID]
    /// The member's own operations still without a Core decision, whose receipts a peer may relay.
    public let undecided: [OperationID]

    public init(ranges: [WriterRange], wanted: [OperationID], undecided: [OperationID]) {
        self.ranges = ranges
        self.wanted = wanted
        self.undecided = undecided
    }
}

/// Exact signed bytes offered to a peer: writer links ahead of operations, operations dependency-first, and Core
/// receipts.
public struct PeerOffer: Hashable, Sendable {
    public let links: [Data]
    public let operations: [Data]
    public let receipts: [Data]

    public init(links: [Data], operations: [Data], receipts: [Data]) {
        self.links = links
        self.operations = operations
        self.receipts = receipts
    }

    public var isEmpty: Bool { links.isEmpty && operations.isEmpty && receipts.isEmpty }

    /// The offer's size once each item is base64url-encoded with a little framing, as a nearby frame carries it.
    public var encodedBytes: Int { (links + operations + receipts).reduce(0) { $0 + PeerOffer.encodedSize(of: $1) } }

    static func encodedSize(of item: Data) -> Int { (item.count + 2) / 3 * 4 + 4 }
}

/// The result of taking an offer.
public struct PeerAcceptance: Hashable, Sendable {
    /// Operations durably held here after the offer, to acknowledge to the sender. Custody is never a decision.
    public let custody: [OperationID]
    /// Items refused: failed verification, an unauthorized origin, identity reuse or another dataset.
    public let refused: Int
    /// Decisions newly recorded from relayed receipts.
    public let decisions: Int
    /// Intake stopped before the end of the offer (throttled, or the storage reserve was reached); nothing after
    /// that point was taken, and it can be offered again.
    public let stoppedEarly: Bool

    public init(custody: [OperationID], refused: Int, decisions: Int, stoppedEarly: Bool) {
        self.custody = custody
        self.refused = refused
        self.decisions = decisions
        self.stoppedEarly = stoppedEarly
    }
}
