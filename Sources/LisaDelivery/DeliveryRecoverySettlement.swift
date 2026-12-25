// Closing the outbox's open deliveries when the owner settles a Lisa Core restore (R2 plan §8 item 5; R2-DEC-29,
// R2-DEC-30). A restored Core cannot tell what a copy that the restore replaced sent after the backup was taken. When
// the owner settles the restore's deliveries as `cancel_open`, every delivery still open is closed, so that nothing the
// restored Core holds open is sent: one whose last attempt may have submitted it becomes outcome unknown and is never
// resent, as an interrupted submission does (D-26), and every other one is cancelled. Each change is audited as the
// local owner's.

import Foundation
import LisaDomain
import LisaPorts

/// What the owner's settlement of a Lisa Core restore did to the outbox.
public struct DeliveryRecoveryClosure: Hashable, Sendable {
    /// Deliveries cancelled: pending ones, and those in progress whose last attempt had not begun to submit.
    public var cancelled: Int
    /// Deliveries in progress whose last attempt was submitting, now outcome unknown.
    public var outcomeUnknown: Int

    public init(cancelled: Int = 0, outcomeUnknown: Int = 0) {
        self.cancelled = cancelled
        self.outcomeUnknown = outcomeUnknown
    }
}

extension DeliveryOutbox {
    /// Closes every pending or in-progress delivery in the caller's transaction, as the owner's `cancel_open`
    /// settlement of a Lisa Core restore does, with `reason`. A delivery in progress whose last attempt was submitting
    /// becomes outcome unknown and is never resent; every other one is cancelled. The attempt that a delivery in
    /// progress holds open is finished with the reason, and its lease is cleared. Each change is audited.
    @discardableResult
    public static func closeOpenForRecovery(reason: String, at now: Date, in tx: any RecordWriting) throws
        -> DeliveryRecoveryClosure
    {
        let open = try tx.find(
            Delivery.self,
            RecordQuery.all.filter(
                "state", in: [.text(DeliveryState.pending.rawValue), .text(DeliveryState.inProgress.rawValue)]))
        var closure = DeliveryRecoveryClosure()
        for delivery in open {
            var delivery = delivery
            let submitting = delivery.state == .inProgress && delivery.attempts.last?.phase == .submitting
            if delivery.state == .inProgress, var attempt = delivery.attempts.popLast() {
                attempt.finishedAt = now
                attempt.result = reason
                delivery.attempts.append(attempt)
            }
            delivery.state = submitting ? .outcomeUnknown : .cancelled
            delivery.stateReason = reason
            delivery.leaseExpiresAt = nil
            delivery.updatedAt = now
            let saved = try tx.update(delivery)
            try tx.insert(
                AuditEvent(
                    action: "delivery.\(saved.channel.rawValue)", actor: .localOwner, at: now,
                    affected: [saved.id.rawValue, saved.payloadKey], outcome: submitting ? .failed : .skipped,
                    detail: "state=\(saved.state.rawValue) mode=\(saved.mode.rawValue) reason=\(reason)"))
            if submitting {
                closure.outcomeUnknown += 1
            } else {
                closure.cancelled += 1
            }
        }
        return closure
    }
}
