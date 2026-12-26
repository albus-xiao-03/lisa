// Closing the outbox's open deliveries when the owner settles a Lisa Core restore (R2 plan §8 item 5; R2-DEC-29,
// R2-DEC-30). A restored Core cannot tell what a copy that the restore replaced sent after the backup was taken. When
// the owner settles the restore's deliveries as `cancel_open`, every delivery still open is closed, so that nothing the
// restored Core holds open is sent: one whose last attempt may have submitted it becomes outcome unknown and is never
// resent, as an interrupted submission does (D-26), and every other one is cancelled. Under either settlement, a
// delivery that Core's evidence journal witnessed being submitted after the restored backup was taken, and that the
// restored Core holds open, becomes outcome unknown first (R2-DEC-32): a copy the restore replaced may have sent it.
// Each change is audited as the local owner's.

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

/// What the owner's settlement of a Lisa Core restore did to the deliveries Core's evidence journal witnessed being
/// submitted after the restored backup was taken.
public struct DeliveryWitnessClosure: Hashable, Sendable {
    /// Witnessed deliveries that were pending or in progress, now outcome unknown.
    public var outcomeUnknown: Int
    /// Witnessed deliveries already closed, which stay as they are.
    public var closed: Int
    /// Witnessed deliveries the database does not hold: they were created after the backup was taken.
    public var absent: Int

    public init(outcomeUnknown: Int = 0, closed: Int = 0, absent: Int = 0) {
        self.outcomeUnknown = outcomeUnknown
        self.closed = closed
        self.absent = absent
    }
}

extension DeliveryOutbox {
    /// Settles as outcome unknown, in the caller's transaction, every delivery named in `deliveries` that is pending or
    /// in progress, with `reason`: Core's evidence journal witnessed an attempt of each being submitted after the
    /// restored backup was taken, so a copy the restore replaced may have sent it, and it is never resent. The attempt
    /// that a delivery in progress holds open is finished with the reason, and its lease is cleared. Each change is
    /// audited. A delivery already closed stays as it is, and one the database does not hold is counted.
    @discardableResult
    public static func closeWitnessedForRecovery(
        _ deliveries: Set<String>, reason: String, at now: Date, in tx: any RecordWriting
    ) throws -> DeliveryWitnessClosure {
        var closure = DeliveryWitnessClosure()
        for id in deliveries.sorted() {
            guard var delivery = try tx.get(Delivery.self, id: DeliveryID(id)) else {
                closure.absent += 1
                continue
            }
            guard !delivery.state.isFinal else {
                closure.closed += 1
                continue
            }
            if delivery.state == .inProgress, var attempt = delivery.attempts.popLast() {
                attempt.finishedAt = now
                attempt.result = reason
                delivery.attempts.append(attempt)
            }
            delivery.state = .outcomeUnknown
            delivery.stateReason = reason
            delivery.leaseExpiresAt = nil
            delivery.updatedAt = now
            let saved = try tx.update(delivery)
            try tx.insert(
                AuditEvent(
                    action: "delivery.\(saved.channel.rawValue)", actor: .localOwner, at: now,
                    affected: [saved.id.rawValue, saved.payloadKey], outcome: .failed,
                    detail: "state=\(saved.state.rawValue) mode=\(saved.mode.rawValue) reason=\(reason)"))
            closure.outcomeUnknown += 1
        }
        return closure
    }
}
