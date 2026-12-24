// The recomputation a device's decision leaves for Core's application (R2 plan §3.3 step 3): plans, reminders and
// briefs react to the same domain changes R1's services report, recorded durably with the decision itself so a crash
// between the decision and the recomputation loses nothing.

import Foundation
import LisaCoreLedger
import LisaDomain

/// Durable follow-ups in the ledger, as R1 domain changes.
public enum CoreFollowUps {
    public static func encode(_ change: DomainChange) throws -> Data {
        try DomainJSON.encoder().encode(change)
    }

    public static func decode(_ payload: Data) throws -> DomainChange {
        try DomainJSON.decoder().decode(DomainChange.self, from: payload)
    }

    /// Pending follow-ups, oldest first.
    public struct Batch: Hashable, Sendable {
        /// The changes to propagate, in recorded order and without repeats.
        public let changes: [DomainChange]
        /// The last follow-up the batch covers: complete through it once the changes are propagated.
        public let through: Int64?
        /// Payloads that no longer decode; completing the batch drops them.
        public let unreadable: Int
    }

    /// Reads up to `limit` pending follow-ups. Propagate the changes, then call
    /// ``CoreLedger/completeFollowUps(through:)`` with `through`. Propagation must be safe to repeat: a crash before
    /// the completion repeats it.
    public static func pending(in ledger: CoreLedger, limit: Int = 256) throws -> Batch {
        var changes = [DomainChange]()
        var unreadable = 0
        let followUps = try ledger.pendingFollowUps(limit: limit)
        for followUp in followUps {
            guard let change = try? decode(followUp.payload) else {
                unreadable += 1
                continue
            }
            if !changes.contains(change) { changes.append(change) }
        }
        return Batch(changes: changes, through: followUps.last?.id, unreadable: unreadable)
    }
}
