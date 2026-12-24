// Which derived work a change of entity state invalidates (R2 plan §3.1: "effective values, conflicts, invalidations
// and work intents out"). Replicas queue recomputation of plans, briefs and schedules from this, durably, in the same
// transaction that publishes the change.

import Foundation
import LisaSyncProtocol

/// Kinds of derived work that must be recomputed.
public struct Invalidation: OptionSet, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// Displayed content and the search index.
    public static let content = Invalidation(rawValue: 1 << 0)
    /// Plans and planning intents.
    public static let planning = Invalidation(rawValue: 1 << 1)
    /// Reminder schedules and deliveries.
    public static let reminders = Invalidation(rawValue: 1 << 2)
    /// Briefs.
    public static let briefs = Invalidation(rawValue: 1 << 3)
    /// The conflict review list.
    public static let conflicts = Invalidation(rawValue: 1 << 4)

    public static let all: Invalidation = [.content, .planning, .reminders, .briefs, .conflicts]

    /// Fields whose change moves work in plans and reminders, not only its text.
    static let schedulingFields: Set<String> = [
        "deadline", "decision", "estimated_minutes", "lifecycle", "priority", "splittable", "status", "value",
    ]
}

extension EntityState {
    /// What changed between `previous` and this state.
    public func invalidations(comparedWith previous: EntityState?) -> Invalidation {
        guard let previous else { return exists ? .all : [] }
        if previous.isDeleted != isDeleted || previous.exists != exists { return .all }
        var result: Invalidation = []
        for field in Set(previous.fields.keys).union(fields.keys) where previous.fields[field] != fields[field] {
            result.insert([.content, .briefs])
            if Invalidation.schedulingFields.contains(field) { result.insert([.planning, .reminders]) }
        }
        if previous.notes != notes || previous.tags != tags { result.insert([.content, .briefs]) }
        if previous.effectiveTerminals != effectiveTerminals || previous.plans != plans {
            result.insert([.content, .planning, .reminders, .briefs])
        }
        if previous.occurrences != occurrences { result.insert(.reminders) }
        if previous.conflicts != conflicts { result.insert(.conflicts) }
        return result
    }
}
