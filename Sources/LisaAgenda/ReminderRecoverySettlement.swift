// Suppressing the reminders already due when the owner settles a Lisa Core restore (R2 plan §8 item 5; R2-DEC-29,
// R2-DEC-30). A copy that the restore replaced may have fired a reminder that the restored Core still holds as
// scheduled. When the owner settles the restore's deliveries and reminders as `cancel_open`, every reminder due at the
// settlement that has not fired, scheduled or snoozed, is suppressed with the settlement's reason, so that it does not
// fire after the restore; a reminder not yet due stays scheduled. Each suppression is audited as the local owner's.

import Foundation
import LisaDomain
import LisaPorts

extension ReminderService {
    /// Suppresses, in the caller's transaction, every reminder due at `now` that has not fired, as the owner's
    /// `cancel_open` settlement of a Lisa Core restore does, with `reason`, and returns how many it suppressed.
    @discardableResult
    public static func suppressDueForRecovery(reason: String, at now: Date, in tx: any RecordWriting) throws -> Int {
        let due = try tx.find(
            Reminder.self,
            RecordQuery.all.filter("state", in: [.text("scheduled"), .text("snoozed")]).filter(
                "due_at", .lessOrEqual, .instant(now))
        ).filter { $0.isDue(at: now) }
        for reminder in due {
            var reminder = reminder
            reminder.state = .suppressed(reason: reason)
            reminder.updatedAt = now
            try tx.update(reminder)
            try tx.insert(
                AuditEvent(
                    action: "reminder.recovery-settled", actor: .localOwner, at: now, affected: [reminder.id.rawValue],
                    outcome: .skipped, detail: reason))
        }
        return due.count
    }
}
