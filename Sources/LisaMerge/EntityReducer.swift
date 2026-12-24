// The entity reducer (R2 plan §3.4): a pure function of a base state and a set of accepted operations. Inputs are
// processed as a set, in identifier order, so arrival order, wall-clock time and signer never decide a result.

import Foundation
import LisaSyncProtocol

/// What a replica knows about an operation outside the reduced set, from its lifetime identity index.
public struct ReferencedOperation: Hashable, Sendable {
    public let digest: Digest256
    public let type: OperationType
    /// The entity the operation belongs to, when known.
    public let target: EntityKey?
    /// The operation itself, when the replica still holds its bytes. A resolution that picks a candidate needs the
    /// candidate's value, which only the operation carries.
    public let operation: MergeOperation?

    public init(digest: Digest256, type: OperationType, target: EntityKey?) {
        self.digest = digest
        self.type = type
        self.target = target
        operation = nil
    }

    public init(_ operation: MergeOperation, target: EntityKey?) {
        digest = operation.digest
        type = operation.type
        self.target = target
        self.operation = operation
    }
}

/// Looks up operations outside the reduced set.
public protocol OperationDirectory: Sendable {
    func reference(to operation: OperationID) -> ReferencedOperation?
}

/// A directory held in memory.
public struct OperationIndex: OperationDirectory {
    public let entries: [OperationID: ReferencedOperation]

    public init(_ entries: [OperationID: ReferencedOperation] = [:]) {
        self.entries = entries
    }

    public func reference(to operation: OperationID) -> ReferencedOperation? { entries[operation] }
}

/// Why an operation took no effect.
public enum MergeRefusal: Hashable, Sendable, CustomStringConvertible {
    /// The operation belongs to another entity.
    case wrongEntity
    /// The identifier is used by another operation with different content.
    case identityConflict
    /// A referenced operation's digest differs from the one named.
    case digestMismatch(OperationID)
    /// A referenced operation is not of the kind the reference requires.
    case referenceMismatch(OperationID)
    /// A referenced operation is itself refused.
    case referenceRefused(OperationID)
    /// The payload binds an identifier other than the operation's own, or its reviewed set disagrees with what it
    /// observed.
    case bindingMismatch
    /// The field cannot be resolved this way.
    case notResolvable(String)
    /// The references form a cycle.
    case cycle
    /// The verb does not apply to the entity.
    case unsupported

    public var description: String {
        switch self {
        case .wrongEntity: "the operation belongs to another entity"
        case .identityConflict: "the identifier is reused with different content"
        case .digestMismatch(let id): "operation \(id) has a different digest"
        case .referenceMismatch(let id): "operation \(id) is not of the referenced kind"
        case .referenceRefused(let id): "referenced operation \(id) was refused"
        case .bindingMismatch: "the payload binding does not match"
        case .notResolvable(let field): "field \(field) cannot be resolved this way"
        case .cycle: "the references form a cycle"
        case .unsupported: "the verb does not apply to this entity"
        }
    }
}

/// The result of one reduction.
public struct Reduction: Hashable, Sendable {
    public let state: EntityState
    /// Operations that took effect in this reduction.
    public let applied: [OperationID]
    /// Operations the base already records.
    public let alreadyRecorded: [OperationID]
    /// Operations waiting for referenced operations or their values, with what each waits for.
    public let waiting: [OperationID: [OperationID]]
    /// Operations that took no effect, with the reason.
    public let refused: [OperationID: MergeRefusal]
}

/// Reduces operations into entity state.
public enum EntityReducer {
    /// Reduces `operations` onto `base` for `key`. Operations of other entities are refused, operations the base
    /// already records are skipped, and the result depends only on the inputs as sets.
    public static func reduce(
        _ key: EntityKey, base: EntityState? = nil, operations: [MergeOperation],
        directory: any OperationDirectory = OperationIndex()
    ) -> Reduction {
        var reducer = Reducer(key: key, base: base ?? EntityState(key: key), directory: directory)
        return reducer.run(operations)
    }
}

private enum Status: Equatable {
    case valid
    case waiting(Set<OperationID>)
    case refused(MergeRefusal)
}

/// What the base records about an operation.
private enum BaseRole: Hashable {
    case creation
    case deletion
    case reopen
    case terminal(SyncVerb)
    case candidate(String)
    case note
    case plan(PlanKey)
    case tagAddition
    case tagRemoval
    case occurrenceAction
}

private struct Reducer {
    let key: EntityKey
    let base: EntityState
    let directory: any OperationDirectory
    var baseFacts: [OperationID: (digest: Digest256, roles: Set<BaseRole>)] = [:]
    var inputs: [OperationID: MergeOperation] = [:]
    var memo: [OperationID: Status] = [:]
    var inProgress: Set<OperationID> = []

    init(key: EntityKey, base: EntityState, directory: any OperationDirectory) {
        precondition(base.key == key, "the base belongs to another entity")
        self.key = key
        self.base = base
        self.directory = directory
        func record(_ id: OperationID, _ digest: Digest256, _ role: BaseRole) {
            baseFacts[id, default: (digest, [])].roles.insert(role)
        }
        for reference in base.creations { record(reference.operation, reference.digest, .creation) }
        for reference in base.deletions { record(reference.operation, reference.digest, .deletion) }
        for reference in base.reopens { record(reference.operation, reference.digest, .reopen) }
        for terminal in base.terminals { record(terminal.operation, terminal.digest, .terminal(terminal.verb)) }
        for (field, register) in base.fields {
            for candidate in register.candidates { record(candidate.operation, candidate.digest, .candidate(field)) }
        }
        for register in base.notes.values {
            for candidate in register.candidates { record(candidate.operation, candidate.digest, .note) }
        }
        for (plan, register) in base.plans {
            for candidate in register.candidates { record(candidate.operation, candidate.digest, .plan(plan)) }
        }
        for (addition, digest) in base.tagAdditions { record(addition.operation, digest, .tagAddition) }
        for removal in base.tagRemovals { record(removal.operation, removal.digest, .tagRemoval) }
        for actions in base.occurrences.values {
            for (operation, digest) in actions.digests { record(operation, digest, .occurrenceAction) }
        }
    }

    mutating func run(_ operations: [MergeOperation]) -> Reduction {
        var refused = [OperationID: MergeRefusal]()
        var alreadyRecorded = [OperationID]()
        var byID = [OperationID: [MergeOperation]]()
        for operation in operations { byID[operation.id, default: []].append(operation) }
        for (id, copies) in byID {
            guard Set(copies.map(\.digest.bytes)).count == 1 else {
                refused[id] = .identityConflict
                continue
            }
            if let fact = baseFacts[id] {
                if fact.digest.matches(copies[0].digest) {
                    alreadyRecorded.append(id)
                } else {
                    refused[id] = .identityConflict
                }
                continue
            }
            inputs[id] = copies[0]
        }

        var valid = [MergeOperation]()
        var waiting = [OperationID: [OperationID]]()
        for id in inputs.keys.sorted() {
            switch evaluate(id) {
            case .valid: valid.append(inputs[id]!)
            case .waiting(let missing): waiting[id] = missing.sorted()
            case .refused(let reason): refused[id] = reason
            }
        }
        return Reduction(
            state: build(valid), applied: valid.map(\.id), alreadyRecorded: alreadyRecorded.sorted(), waiting: waiting,
            refused: refused)
    }

    // MARK: Validity

    mutating func evaluate(_ id: OperationID) -> Status {
        if let known = memo[id] { return known }
        guard let operation = inputs[id] else { return .refused(.referenceMismatch(id)) }
        guard !inProgress.contains(id) else { return .refused(.cycle) }
        inProgress.insert(id)
        let status = check(operation)
        inProgress.remove(id)
        memo[id] = status
        return status
    }

    mutating func check(_ operation: MergeOperation) -> Status {
        if operation.type.entity != .conflict {
            guard MergeRouting.target(of: operation) == key else { return .refused(.wrongEntity) }
        }
        switch (operation.type.entity, operation.type.verb) {
        case (.task, .create), (.idea, .create), (.capture, .create), (.task, .update), (.idea, .update),
            (.task, .setStatus), (.idea, .setLifecycle), (.task, .complete), (.task, .cancel), (.task, .delete),
            (.idea, .delete), (.capture, .delete), (.task, .addNote), (.idea, .addNote), (.idea, .addTag),
            (.preference, .set), (.proposal, .accept), (.proposal, .dismiss), (.reminder, .acknowledge),
            (.reminder, .dismiss), (.reminder, .snooze):
            return .valid
        case (.task, .reopen):
            return checkReopen(operation)
        case (.idea, .removeTag):
            return checkTagRemoval(operation)
        case (.planBlock, _):
            return checkPlanning(operation)
        case (.conflict, .resolve):
            return checkResolution(operation)
        default:
            return .refused(.unsupported)
        }
    }

    /// A reopen names completions and cancellations of this task; a deletion is never reopened.
    mutating func checkReopen(_ operation: MergeOperation) -> Status {
        guard let named = operation.operations("terminal") else { return .refused(.bindingMismatch) }
        var missing = Set<OperationID>()
        for terminal in named {
            if let input = inputs[terminal] {
                guard input.type == OperationType(.task, .complete) || input.type == OperationType(.task, .cancel),
                    MergeRouting.target(of: input) == key
                else { return .refused(.referenceMismatch(terminal)) }
            } else if let fact = baseFacts[terminal] {
                guard fact.roles.contains(.terminal(.complete)) || fact.roles.contains(.terminal(.cancel)) else {
                    return .refused(.referenceMismatch(terminal))
                }
            } else if let reference = directory.reference(to: terminal) {
                guard
                    reference.type == OperationType(.task, .complete)
                        || reference.type == OperationType(.task, .cancel),
                    reference.target == key
                else { return .refused(.referenceMismatch(terminal)) }
            } else {
                missing.insert(terminal)
            }
        }
        return missing.isEmpty ? .valid : .waiting(missing)
    }

    /// A tag removal names additions of this idea: tag additions or the idea's creation.
    mutating func checkTagRemoval(_ operation: MergeOperation) -> Status {
        guard let named = operation.operations("adds") else { return .refused(.bindingMismatch) }
        let additions: Set<OperationType> = [OperationType(.idea, .addTag), OperationType(.idea, .create)]
        var missing = Set<OperationID>()
        for addition in named {
            if let input = inputs[addition] {
                guard additions.contains(input.type), MergeRouting.target(of: input) == key else {
                    return .refused(.referenceMismatch(addition))
                }
            } else if let fact = baseFacts[addition] {
                guard fact.roles.contains(.tagAddition) || fact.roles.contains(.creation) else {
                    return .refused(.referenceMismatch(addition))
                }
            } else if let reference = directory.reference(to: addition) {
                guard additions.contains(reference.type), reference.target == key else {
                    return .refused(.referenceMismatch(addition))
                }
            } else {
                missing.insert(addition)
            }
        }
        return missing.isEmpty ? .valid : .waiting(missing)
    }

    /// A planning action binds its block, and the intent candidates it reviewed must be exactly the intent versions it
    /// observed, each of the same work and register with the named digest.
    mutating func checkPlanning(_ operation: MergeOperation) -> Status {
        guard let facts = PlanningFacts(operation), facts.blockID == operation.entity,
            Set(facts.reviewed.keys) == Set(operation.observedVersions(of: MergeSchema.intentField))
        else { return .refused(.bindingMismatch) }
        var missing = Set<OperationID>()
        for (candidate, digest) in facts.reviewed {
            if let input = inputs[candidate] {
                guard input.digest.matches(digest) else { return .refused(.digestMismatch(candidate)) }
                guard let other = PlanningFacts(input), other.work == key, other.key == facts.key else {
                    return .refused(.referenceMismatch(candidate))
                }
                switch evaluate(candidate) {
                case .valid: break
                case .waiting(let more): missing.formUnion(more)
                case .refused: return .refused(.referenceRefused(candidate))
                }
            } else if let fact = baseFacts[candidate] {
                guard fact.digest.matches(digest) else { return .refused(.digestMismatch(candidate)) }
                guard fact.roles.contains(.plan(facts.key)) else { return .refused(.referenceMismatch(candidate)) }
            } else if let reference = directory.reference(to: candidate) {
                guard reference.digest.matches(digest) else { return .refused(.digestMismatch(candidate)) }
                guard reference.type.entity == .planBlock, reference.target == key else {
                    return .refused(.referenceMismatch(candidate))
                }
            } else {
                missing.insert(candidate)
            }
        }
        return missing.isEmpty ? .valid : .waiting(missing)
    }

    /// A resolution names its conflict and every reviewed candidate with its digest. It waits for the complete set,
    /// and for the value of the candidate it picks.
    mutating func checkResolution(_ operation: MergeOperation) -> Status {
        guard let field = operation.string("field") else { return .refused(.bindingMismatch) }
        guard MergeSchema.resolvableFields[key.type]?.contains(field) == true else {
            return .refused(.notResolvable(field))
        }
        guard operation.entity == ConflictIdentity.reference(for: key, field: field),
            let named = resolutionCandidates(operation)
        else { return .refused(.bindingMismatch) }
        var missing = Set<OperationID>()
        for (candidate, digest) in named {
            switch checkCandidate(candidate, digest: digest, field: field) {
            case .valid: break
            case .waiting(let more): missing.formUnion(more)
            case .refused(let reason): return .refused(reason)
            }
        }
        if let chosenText = operation.string("chosen") {
            guard let chosen = try? OperationID(text: chosenText), named[chosen] != nil else {
                return .refused(.bindingMismatch)
            }
            if missing.isEmpty, value(of: chosen, field: field, depth: 0) == nil { missing.insert(chosen) }
        } else if let text = operation.string("value") {
            guard let bounds = MergeSchema.textFields[key.type]?[field], text.utf8.count <= bounds.maximumBytes,
                bounds.allowEmpty || !text.isEmpty
            else { return .refused(.notResolvable(field)) }
        } else {
            return .refused(.bindingMismatch)
        }
        return missing.isEmpty ? .valid : .waiting(missing)
    }

    mutating func checkCandidate(_ candidate: OperationID, digest: Digest256, field: String) -> Status {
        if let input = inputs[candidate] {
            guard input.digest.matches(digest) else { return .refused(.digestMismatch(candidate)) }
            guard sets(input, field: field) else { return .refused(.referenceMismatch(candidate)) }
            switch evaluate(candidate) {
            case .valid: return .valid
            case .waiting(let more): return .waiting(more)
            case .refused: return .refused(.referenceRefused(candidate))
            }
        }
        if let fact = baseFacts[candidate] {
            guard fact.digest.matches(digest) else { return .refused(.digestMismatch(candidate)) }
            if fact.roles.contains(.candidate(field)) { return .valid }
        }
        if let reference = directory.reference(to: candidate) {
            guard reference.digest.matches(digest) else { return .refused(.digestMismatch(candidate)) }
            guard reference.target == key || reference.type.entity == .conflict else {
                return .refused(.referenceMismatch(candidate))
            }
            if let operation = reference.operation, !sets(operation, field: field) {
                return .refused(.referenceMismatch(candidate))
            }
            return .valid
        }
        // A base fact in another role is a known operation that no longer holds this field.
        if baseFacts[candidate] != nil { return .valid }
        return .waiting([candidate])
    }

    /// Whether an operation writes `field` of this entity.
    func sets(_ operation: MergeOperation, field: String) -> Bool {
        if operation.type == OperationType(.conflict, .resolve) {
            return operation.string("field") == field
                && operation.entity == ConflictIdentity.reference(for: key, field: field)
        }
        return MergeRouting.target(of: operation) == key && operation.fieldWrites[field] != nil
    }

    func resolutionCandidates(_ operation: MergeOperation) -> [OperationID: Digest256]? {
        guard case .array(let elements)? = operation.payload["candidates"] else { return nil }
        var result = [OperationID: Digest256]()
        for element in elements {
            guard case .object(let fields) = element, case .string(let idText)? = fields["operation"],
                case .string(let digestText)? = fields["digest"], let id = try? OperationID(text: idText),
                let digest = try? Digest256(text: digestText), result[id] == nil
            else { return nil }
            result[id] = digest
        }
        return result.isEmpty ? nil : result
    }

    /// The value an operation gave `field`, following resolutions to the value they chose.
    func value(of operation: OperationID, field: String, depth: Int) -> FieldValue? {
        guard depth < 16 else { return nil }
        let source: MergeOperation?
        if let input = inputs[operation] {
            source = input
        } else if let candidate = base.fields[field]?.candidates.first(where: { $0.operation == operation }) {
            return candidate.value
        } else {
            source = directory.reference(to: operation)?.operation
        }
        guard let source else { return nil }
        if source.type == OperationType(.conflict, .resolve) {
            if let text = source.string("value") { return .set(.string(text)) }
            guard let chosenText = source.string("chosen"), let chosen = try? OperationID(text: chosenText) else {
                return nil
            }
            return value(of: chosen, field: field, depth: depth + 1)
        }
        return source.fieldWrites[field]
    }

    // MARK: State

    func build(_ valid: [MergeOperation]) -> EntityState {
        var state = base
        var setters = base.fields.mapValues(\.candidates)
        var superseded = [String: Set<OperationID>]()
        var noteSetters = base.notes.mapValues(\.candidates)
        var planSetters = base.plans.mapValues(\.candidates)
        var planSuperseded = [PlanKey: Set<OperationID>]()
        var reopened = Set<OperationID>()
        for operation in valid {
            let reference = OperationReference(operation: operation.id, digest: operation.digest)
            for (field, value) in operation.fieldWrites {
                setters[field, default: []].append(
                    Candidate(operation: operation.id, digest: operation.digest, value: value))
                superseded[field, default: []].formUnion(operation.observedVersions(of: field))
            }
            switch (operation.type.entity, operation.type.verb) {
            case (_, .create):
                state.creations.append(reference)
                for tag in operation.addedTags {
                    state.tagAdditions[TagAddition(operation: operation.id, tag: tag)] = operation.digest
                }
            case (.idea, .addTag):
                for tag in operation.addedTags {
                    state.tagAdditions[TagAddition(operation: operation.id, tag: tag)] = operation.digest
                }
            case (.idea, .removeTag):
                state.tagRemovals.append(
                    TagRemoval(
                        operation: operation.id, digest: operation.digest, tag: operation.string("tag") ?? "",
                        additions: operation.operations("adds") ?? []))
            case (_, .addNote):
                if let note = operation.string("note_id").flatMap({ try? EntityReference($0) }),
                    let text = operation.string("text")
                {
                    noteSetters[note, default: []].append(
                        Candidate(operation: operation.id, digest: operation.digest, value: .set(.string(text))))
                }
            case (.task, .complete), (.task, .cancel):
                state.terminals.append(
                    TerminalAction(
                        operation: operation.id, digest: operation.digest, verb: operation.type.verb, reversed: false))
            case (.task, .reopen):
                state.reopens.append(reference)
                reopened.formUnion(operation.operations("terminal") ?? [])
            case (_, .delete):
                state.deletions.append(reference)
            case (.reminder, _):
                guard let occurrence = operation.string("occurrence") else { break }
                let current = state.occurrences[occurrence]
                var closures = current?.closures ?? [:]
                var snoozes = current?.snoozes ?? [:]
                var digests = current?.digests ?? [:]
                if operation.type.verb == .snooze {
                    guard let until = operation.integer("until_ms") else { break }
                    snoozes[operation.id] = until
                } else {
                    closures[operation.id] = operation.type.verb
                }
                digests[operation.id] = operation.digest
                state.occurrences[occurrence] = OccurrenceActions(
                    closures: closures, snoozes: snoozes, digests: digests)
            case (.planBlock, _):
                guard let facts = PlanningFacts(operation) else { break }
                planSetters[facts.key, default: []].append(
                    Candidate(operation: operation.id, digest: operation.digest, value: .set(facts.intent)))
                planSuperseded[facts.key, default: []].formUnion(facts.reviewed.keys)
            case (.conflict, .resolve):
                guard let field = operation.string("field"), let named = resolutionCandidates(operation) else { break }
                let value: FieldValue?
                if let text = operation.string("value") {
                    value = .set(.string(text))
                } else {
                    value = operation.string("chosen").flatMap { try? OperationID(text: $0) }.flatMap {
                        self.value(of: $0, field: field, depth: 0)
                    }
                }
                guard let value else { break }
                setters[field, default: []].append(
                    Candidate(operation: operation.id, digest: operation.digest, value: value))
                superseded[field, default: []].formUnion(named.keys)
                superseded[field, default: []].formUnion(operation.observedVersions(of: field))
            default:
                break
            }
        }
        state.fields = [:]
        for (field, candidates) in setters where !candidates.isEmpty {
            state.fields[field] = FieldRegister(
                candidates: Self.maximal(candidates, superseded: superseded[field] ?? []))
        }
        state.notes = noteSetters.mapValues { FieldRegister(candidates: Self.unique($0)) }
        state.plans = Dictionary(
            uniqueKeysWithValues: planSetters.map { plan, candidates in
                (plan, FieldRegister(candidates: Self.maximal(candidates, superseded: planSuperseded[plan] ?? [])))
            })
        state.terminals = state.terminals.map { terminal in
            TerminalAction(
                operation: terminal.operation, digest: terminal.digest, verb: terminal.verb,
                reversed: terminal.reversed || reopened.contains(terminal.operation))
        }.sorted()
        state.creations.sort()
        state.deletions.sort()
        state.reopens.sort()
        state.tagRemovals.sort()
        return state
    }

    /// The candidates no other candidate observed. If every candidate is superseded the references form a cycle,
    /// and all of them stay visible as a conflict.
    static func maximal(_ candidates: [Candidate], superseded: Set<OperationID>) -> [Candidate] {
        let all = unique(candidates)
        let remaining = all.filter { !superseded.contains($0.operation) }
        return remaining.isEmpty ? all : remaining
    }

    static func unique(_ candidates: [Candidate]) -> [Candidate] {
        var seen = Set<OperationID>()
        return candidates.filter { seen.insert($0.operation).inserted }
    }
}
