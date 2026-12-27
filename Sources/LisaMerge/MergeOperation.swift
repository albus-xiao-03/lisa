// An accepted operation as the reducers see it, and what each verb writes (R2 plan §3.4). The reducers never read
// the audit time, the signer or the arrival order: only identities, digests, observed versions and payloads.

import Foundation
import LisaSyncProtocol

/// A verified, catalog-valid operation reduced into entity state.
public struct MergeOperation: Hashable, Sendable {
    public let id: OperationID
    /// The replay identity: the digest of the canonical operation body.
    public let digest: Digest256
    public let type: OperationType
    public let entity: EntityReference
    public let payload: [String: CanonicalValue]
    /// For each field, the versions the writer observed.
    public let observed: [String: [OperationID]]

    /// Reads an operation whose body has been verified. The body's own initializers already validated the payload
    /// against operation schema 1.
    public init(_ body: OperationBody) {
        id = body.operationID
        digest = body.digest
        type = body.type
        entity = body.entityID
        if case .object(let fields) = body.payload {
            payload = fields
        } else {
            payload = [:]
        }
        observed = Dictionary(uniqueKeysWithValues: body.observed.map { ($0.field, $0.versions) })
    }

    /// Reads a legacy child with the resolution its decision binds (R2 plan §5.2): the effective operation, which
    /// carries the child's identity and digest, the child's payload with the resolution's added, and the versions the
    /// resolution observed.
    ///
    /// - Throws: a ``ProtocolError`` when the child and the resolution do not make a valid payload of the child's type
    ///   under operation schema 1.
    public init(legacyChild child: LegacyChildBody, resolution: LegacyResolution) throws {
        guard case .object(let fields) = try child.effectivePayload(with: resolution) else {
            throw ProtocolError(.wrongType, at: "legacy_child.payload", "expected an object")
        }
        id = child.operationID
        digest = child.digest
        type = child.type
        entity = child.entityID
        payload = fields
        observed = Dictionary(uniqueKeysWithValues: resolution.observed.map { ($0.field, $0.versions) })
    }

    /// The versions this operation observed for `field`.
    func observedVersions(of field: String) -> [OperationID] { observed[field] ?? [] }

    func string(_ key: String) -> String? {
        guard case .string(let text)? = payload[key] else { return nil }
        return text
    }

    func integer(_ key: String) -> Int64? {
        guard case .integer(let number)? = payload[key] else { return nil }
        return number
    }

    func object(_ key: String) -> [String: CanonicalValue]? {
        guard case .object(let fields)? = payload[key] else { return nil }
        return fields
    }

    func operations(_ key: String) -> [OperationID]? {
        guard case .array(let elements)? = payload[key] else { return nil }
        var result = [OperationID]()
        for element in elements {
            guard case .string(let text) = element, let id = try? OperationID(text: text) else { return nil }
            result.append(id)
        }
        return result
    }
}

/// What a verb writes into register fields: a value, or an explicit clear.
extension MergeOperation {
    var fieldWrites: [String: FieldValue] {
        switch (type.entity, type.verb) {
        case (.task, .create), (.idea, .create), (.capture, .create):
            var writes = [String: FieldValue]()
            for (key, value) in payload where key != "tags" {
                writes[key] = .set(value)
            }
            return writes
        case (.task, .update), (.idea, .update):
            var writes = [String: FieldValue]()
            for (key, value) in payload {
                if let cleared = MergeSchema.clearMarkers[key] {
                    writes[cleared] = .cleared
                } else {
                    writes[key] = .set(value)
                }
            }
            return writes
        case (.task, .setStatus):
            return payload["status"].map { ["status": .set($0)] } ?? [:]
        case (.idea, .setLifecycle):
            return payload["lifecycle"].map { ["lifecycle": .set($0)] } ?? [:]
        case (.preference, .set):
            return payload["value"].map { ["value": .set($0)] } ?? [:]
        case (.proposal, .accept), (.proposal, .dismiss):
            guard let digest = payload["digest"], let revision = payload["revision"] else { return [:] }
            return [
                "decision": .set(
                    .object(["digest": digest, "revision": revision, "verb": .string(type.verb.rawValue)]))
            ]
        default:
            return [:]
        }
    }

    /// The tags an idea creation or tag addition adds.
    var addedTags: [String] {
        switch (type.entity, type.verb) {
        case (.idea, .addTag):
            return string("tag").map { [$0] } ?? []
        case (.idea, .create):
            guard case .array(let elements)? = payload["tags"] else { return [] }
            return elements.compactMap { element in
                guard case .string(let tag) = element else { return nil }
                return tag
            }
        default:
            return []
        }
    }
}

/// The register a planning action belongs to: one work item's placement on one planning date, for one occurrence and
/// one split part. A generated block identifier alone never identifies the work (plan §3.2).
public struct PlanKey: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let date: String
    public let occurrence: String?
    /// The first block of the part's lineage; absent for unsplit work.
    public let part: EntityReference?

    public init(date: String, occurrence: String?, part: EntityReference?) {
        self.date = date
        self.occurrence = occurrence
        self.part = part
    }

    public var description: String { [date, occurrence ?? "-", part?.rawValue ?? "-"].joined(separator: "/") }

    public static func < (lhs: PlanKey, rhs: PlanKey) -> Bool {
        if lhs.date != rhs.date { return lhs.date.utf8.lexicographicallyPrecedes(rhs.date.utf8) }
        if lhs.occurrence != rhs.occurrence {
            return (lhs.occurrence ?? "").utf8.lexicographicallyPrecedes((rhs.occurrence ?? "").utf8)
        }
        return (lhs.part?.rawValue ?? "").utf8.lexicographicallyPrecedes((rhs.part?.rawValue ?? "").utf8)
    }
}

/// The facts of a planning action the reducers use.
struct PlanningFacts {
    let work: EntityKey
    let blockID: EntityReference
    let key: PlanKey
    /// The intent value: the verb and the interval it places the work in (the change for a move).
    let intent: CanonicalValue
    /// The reviewed intent candidates, by operation and digest.
    let reviewed: [OperationID: Digest256]

    init?(_ operation: MergeOperation) {
        guard operation.type.entity == .planBlock,
            let work = operation.object("work"), case .string(let workType)? = work["entity_type"],
            let entityType = SyncEntityType(rawValue: workType), case .string(let workID)? = work["entity_id"],
            let workReference = try? EntityReference(workID),
            let plan = operation.object("plan"), case .string(let block)? = plan["block_id"],
            let blockID = try? EntityReference(block),
            let date = operation.string("planning_date"),
            let original = operation.object("original"), let observed = operation.object("observed"),
            case .array(let candidates)? = observed["candidates"]
        else { return nil }
        var part: EntityReference?
        if case .object(let segment)? = operation.payload["segment"] {
            guard case .array(let lineage)? = segment["lineage"], case .string(let root)? = lineage.first,
                let reference = try? EntityReference(root)
            else { return nil }
            part = reference
        }
        let interval = operation.type.verb == .adjust ? operation.object("change") : original
        guard let interval, case .integer(let start)? = interval["start_ms"],
            case .integer(let end)? = interval["end_ms"]
        else { return nil }
        var reviewed = [OperationID: Digest256]()
        for candidate in candidates {
            guard case .object(let fields) = candidate, case .string(let idText)? = fields["id"],
                case .string(let digestText)? = fields["digest"], let id = try? OperationID(text: idText),
                let digest = try? Digest256(text: digestText), reviewed[id] == nil
            else { return nil }
            reviewed[id] = digest
        }
        self.work = EntityKey(entityType, workReference)
        self.blockID = blockID
        key = PlanKey(date: date, occurrence: operation.string("occurrence"), part: part)
        intent = .object([
            "end_ms": .integer(end), "start_ms": .integer(start), "verb": .string(operation.type.verb.rawValue),
        ])
        self.reviewed = reviewed
    }
}

/// Where an operation's effect belongs.
public enum MergeRouting {
    /// The entity whose state an operation changes. Planning actions belong to the work they place. A resolution
    /// belongs to the entity of the candidates it names, which only the reducer's references establish: `nil`.
    public static func target(of operation: MergeOperation) -> EntityKey? {
        switch operation.type.entity {
        case .conflict:
            return nil
        case .planBlock:
            return PlanningFacts(operation)?.work
        default:
            return EntityKey(operation.type.entity, operation.entity)
        }
    }

    /// The planning register a planning action writes: its work's placement on one date, for one occurrence and one
    /// split part. `nil` for any other operation.
    public static func planKey(of operation: MergeOperation) -> PlanKey? { PlanningFacts(operation)?.key }

    /// The operations a resolution names; the replica routes it to their entity once one of them is known.
    public static func resolutionCandidates(of operation: MergeOperation) -> [OperationID] {
        guard operation.type == OperationType(.conflict, .resolve),
            case .array(let elements)? = operation.payload["candidates"]
        else { return [] }
        return elements.compactMap { element in
            guard case .object(let fields) = element, case .string(let text)? = fields["operation"] else { return nil }
            return try? OperationID(text: text)
        }
    }

    /// Every operation an operation names in its payload or observed versions, so a replica can wait for them.
    public static func references(of operation: MergeOperation) -> Set<OperationID> {
        var result = Set(operation.observed.values.joined())
        switch (operation.type.entity, operation.type.verb) {
        case (.task, .reopen):
            result.formUnion(operation.operations("terminal") ?? [])
        case (.idea, .removeTag):
            result.formUnion(operation.operations("adds") ?? [])
        case (.conflict, .resolve):
            result.formUnion(resolutionCandidates(of: operation))
        case (.planBlock, _):
            if let facts = PlanningFacts(operation) { result.formUnion(facts.reviewed.keys) }
        default:
            break
        }
        result.remove(operation.id)
        return result
    }
}
