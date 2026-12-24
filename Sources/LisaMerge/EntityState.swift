// The merged state of one entity: per-field causal candidates, appended notes, tag additions and observed removals,
// terminal actions, deletions, reminder occurrence actions and planning intents (R2 plan §3.4). The same structure is
// the reducers' output and the canonical base a snapshot record carries, so it has a bounded canonical encoding.

import Foundation
import LisaSyncProtocol

/// A value an operation gave a field: a canonical value, or an explicit clear.
public enum FieldValue: Hashable, Sendable {
    case set(CanonicalValue)
    case cleared
}

/// An operation identity with its replay digest.
public struct OperationReference: Hashable, Comparable, Sendable {
    public let operation: OperationID
    public let digest: Digest256

    public init(operation: OperationID, digest: Digest256) {
        self.operation = operation
        self.digest = digest
    }

    public static func < (lhs: OperationReference, rhs: OperationReference) -> Bool { lhs.operation < rhs.operation }
}

/// One maximal causal candidate of a field: the operation that set it and the value it set.
public struct Candidate: Hashable, Comparable, Sendable {
    public let operation: OperationID
    public let digest: Digest256
    public let value: FieldValue

    public init(operation: OperationID, digest: Digest256, value: FieldValue) {
        self.operation = operation
        self.digest = digest
        self.value = value
    }

    public static func < (lhs: Candidate, rhs: Candidate) -> Bool { lhs.operation < rhs.operation }
}

/// The maximal causal candidates of one field, in operation identifier order. Equivalent values collapse with their
/// provenance; more than one distinct value is a conflict that stays visible until resolved.
public struct FieldRegister: Hashable, Sendable {
    public let candidates: [Candidate]

    public init(candidates: [Candidate]) {
        self.candidates = candidates.sorted()
    }

    /// Distinct values, in the order of each value's first candidate. Display order only: it carries no authority.
    public var values: [FieldValue] {
        var seen = [FieldValue]()
        for candidate in candidates where !seen.contains(candidate.value) {
            seen.append(candidate.value)
        }
        return seen
    }

    public var isConflicted: Bool { values.count > 1 }

    /// The effective value when the candidates agree.
    public var value: FieldValue? {
        let distinct = values
        return distinct.count == 1 ? distinct[0] : nil
    }

    /// The operations that hold `value`.
    public func provenance(of value: FieldValue) -> [OperationID] {
        candidates.filter { $0.value == value }.map(\.operation)
    }
}

/// One addition of a tag, identified by the operation that added it.
public struct TagAddition: Hashable, Comparable, Sendable {
    public let operation: OperationID
    public let tag: String

    public init(operation: OperationID, tag: String) {
        self.operation = operation
        self.tag = tag
    }

    public static func < (lhs: TagAddition, rhs: TagAddition) -> Bool {
        if lhs.operation != rhs.operation { return lhs.operation < rhs.operation }
        return lhs.tag.utf8.lexicographicallyPrecedes(rhs.tag.utf8)
    }
}

/// A tag removal: it removes only the additions of its tag that its writer observed.
public struct TagRemoval: Hashable, Comparable, Sendable {
    public let operation: OperationID
    public let digest: Digest256
    public let tag: String
    public let additions: [OperationID]

    public init(operation: OperationID, digest: Digest256, tag: String, additions: [OperationID]) {
        self.operation = operation
        self.digest = digest
        self.tag = tag
        self.additions = Array(Set(additions)).sorted()
    }

    public static func < (lhs: TagRemoval, rhs: TagRemoval) -> Bool { lhs.operation < rhs.operation }
}

/// A completion or cancellation, and whether an explicit reopen that named it reversed it.
public struct TerminalAction: Hashable, Comparable, Sendable {
    public let operation: OperationID
    public let digest: Digest256
    public let verb: SyncVerb
    public let reversed: Bool

    public init(operation: OperationID, digest: Digest256, verb: SyncVerb, reversed: Bool) {
        self.operation = operation
        self.digest = digest
        self.verb = verb
        self.reversed = reversed
    }

    public static func < (lhs: TerminalAction, rhs: TerminalAction) -> Bool { lhs.operation < rhs.operation }
}

/// The owner's actions on one reminder occurrence.
public struct OccurrenceActions: Hashable, Sendable {
    /// Acknowledgements and dismissals, each by operation.
    public let closures: [OperationID: SyncVerb]
    /// Snoozes, each with its requested instant.
    public let snoozes: [OperationID: Int64]
    /// Digests of every action above.
    public let digests: [OperationID: Digest256]

    public init(closures: [OperationID: SyncVerb], snoozes: [OperationID: Int64], digests: [OperationID: Digest256]) {
        self.closures = closures
        self.snoozes = snoozes
        self.digests = digests
    }

    /// The occurrence's effective outcome. Acknowledgement or dismissal defeats every snooze. Of several snoozes the
    /// latest instant the policy permits applies; `latestPermittedMilliseconds` is that policy bound.
    public func outcome(latestPermittedMilliseconds: Int64?) -> OccurrenceOutcome {
        if !closures.isEmpty {
            let verbs = Set(closures.values)
            return .closed(acknowledged: verbs.contains(.acknowledge), dismissed: verbs.contains(.dismiss))
        }
        let permitted = snoozes.values.filter { until in latestPermittedMilliseconds.map { until <= $0 } ?? true }
        guard let latest = permitted.max() else { return .open }
        return .snoozed(untilMilliseconds: latest)
    }
}

/// The effective state of a reminder occurrence.
public enum OccurrenceOutcome: Hashable, Sendable {
    case open
    case closed(acknowledged: Bool, dismissed: Bool)
    case snoozed(untilMilliseconds: Int64)
}

/// The merged state of one entity.
public struct EntityState: Hashable, Sendable {
    public let key: EntityKey
    /// Create operations. More than one is an anomaly that stays visible as candidates of the created fields.
    public internal(set) var creations: [OperationReference]
    public internal(set) var fields: [String: FieldRegister]
    /// Notes appended by unique note identifier.
    public internal(set) var notes: [EntityReference: FieldRegister]
    /// Tag additions, each with the digest of the operation that added it.
    public internal(set) var tagAdditions: [TagAddition: Digest256]
    public internal(set) var tagRemovals: [TagRemoval]
    public internal(set) var terminals: [TerminalAction]
    /// Explicit reopens; their effect is the `reversed` flag of the terminal actions they named.
    public internal(set) var reopens: [OperationReference]
    public internal(set) var deletions: [OperationReference]
    public internal(set) var occurrences: [String: OccurrenceActions]
    public internal(set) var plans: [PlanKey: FieldRegister]

    public init(key: EntityKey) {
        self.key = key
        creations = []
        fields = [:]
        notes = [:]
        tagAdditions = [:]
        tagRemovals = []
        terminals = []
        reopens = []
        deletions = []
        occurrences = [:]
        plans = [:]
    }

    /// Whether the entity exists: created, or, for types without a creation verb, changed at least once.
    public var exists: Bool {
        if MergeSchema.createdTypes.contains(key.type) { return !creations.isEmpty }
        return !fields.isEmpty || !occurrences.isEmpty || !plans.isEmpty || !deletions.isEmpty
    }

    /// Deletion defeats every stale or concurrent edit; the edits stay inspectable in the registers.
    public var isDeleted: Bool { !deletions.isEmpty }

    /// Completions and cancellations still in effect: concurrent terminal actions all persist.
    public var effectiveTerminals: [TerminalAction] { terminals.filter { !$0.reversed } }

    /// Tags currently present: additions the writer of a removal did not observe survive it.
    public var tags: Set<String> {
        var removed = Set<TagAddition>()
        for removal in tagRemovals {
            for addition in removal.additions { removed.insert(TagAddition(operation: addition, tag: removal.tag)) }
        }
        return Set(tagAdditions.keys.filter { !removed.contains($0) }.map(\.tag))
    }

    /// Fields whose candidates disagree, each with its conflict record identifier.
    public var conflicts: [ConflictSummary] {
        fields.keys.sorted(by: { $0.utf8.lexicographicallyPrecedes($1.utf8) }).compactMap { field in
            guard let register = fields[field], register.isConflicted,
                MergeSchema.resolvableFields[key.type]?.contains(field) == true
            else { return nil }
            return ConflictSummary(
                reference: ConflictIdentity.reference(for: key, field: field), entity: key, field: field,
                candidates: register.candidates)
        }
    }

    /// Planning registers with more than one distinct intent: they wait for an explicit owner action.
    public var disputedPlans: [PlanKey] { plans.filter { $0.value.isConflicted }.keys.sorted() }

    /// The operations recorded in this state, with their digests. A superseded operation is no longer recorded, so
    /// this never proves that an operation is absent from the state's history.
    /// Every operation this state records as a present fact, with its digest.
    public var recordedOperations: [OperationID: Digest256] {
        var result = [OperationID: Digest256]()
        for reference in creations + deletions + reopens { result[reference.operation] = reference.digest }
        for terminal in terminals { result[terminal.operation] = terminal.digest }
        for register in Array(fields.values) + Array(notes.values) + Array(plans.values) {
            for candidate in register.candidates { result[candidate.operation] = candidate.digest }
        }
        for (addition, digest) in tagAdditions { result[addition.operation] = digest }
        for removal in tagRemovals { result[removal.operation] = removal.digest }
        for actions in occurrences.values { result.merge(actions.digests) { first, _ in first } }
        return result
    }
}

/// An unresolved field conflict, as replicated in `conflict` records.
public struct ConflictSummary: Hashable, Sendable {
    public let reference: EntityReference
    public let entity: EntityKey
    public let field: String
    public let candidates: [Candidate]
}
