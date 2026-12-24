// The records inside canonical change batches and snapshot pages (R2 plan §3.3 "Proof" and "Snapshot"). Each record
// describes the change at one canonical position of one projection scope: an entity's merged state, a committed
// deletion, a removal from the scope's window, or a decision on an operation.

import Foundation

/// One record of a change batch or snapshot page.
public struct ChangeRecord: CanonicalMessage, Hashable {
    public static let messageName = "change_record"

    /// What changed at a position.
    public enum Content: Hashable, Sendable {
        /// The canonical merged state of an entity after this change. `state` is the entity state in its canonical
        /// encoding (`LisaMerge.EntityState`), decoded and bounded by the replica before use.
        case entity(type: SyncEntityType, id: EntityReference, revision: Int64, state: CanonicalValue)
        /// A committed deletion: the item is gone and never comes back through a stale or replayed edit.
        case tombstone(type: SyncEntityType, id: EntityReference, deletion: OperationID, deletionDigest: Digest256)
        /// The item left this scope's window. Never a deletion.
        case removal(type: SyncEntityType, id: EntityReference)
        /// Core's decision on an operation, with its dot so replicas can track decided writer ranges.
        case decision(
            operation: OperationID, digest: Digest256, dot: Dot, outcome: DecisionOutcome, conflicts: [EntityReference])
    }

    public let position: LogPosition
    public let content: Content

    public init(position: LogPosition, content: Content) throws {
        if case .decision(_, _, _, let outcome, let conflicts) = content {
            guard conflicts.count <= 64, Set(conflicts).count == conflicts.count,
                conflicts.isEmpty || outcome == .acceptedWithConflict
            else {
                throw ProtocolError(
                    .invalidValue, at: "change_record.conflicts",
                    "only an accepted_with_conflict decision names conflicts")
            }
        }
        if case .entity(let type, _, let revision, let state) = content {
            guard type != .conflict, type != .planBlock, revision >= 0 else {
                throw ProtocolError(.invalidValue, at: "change_record", "not a replicated entity state")
            }
            guard case .object = state else {
                throw ProtocolError(.wrongType, at: "change_record.state", "expected an object")
            }
        }
        self.position = position
        self.content = content
    }

    public init(canonical value: CanonicalValue) throws {
        let path = Self.messageName
        let probe = try FieldReader(
            value, at: path, required: ["kind", "position"],
            optional: [
                "conflicts", "deletion", "deletion_digest", "digest", "entity_id", "entity_type", "incarnation",
                "operation_id", "origin", "outcome", "revision", "sequence", "state",
            ])
        let kind = try probe.string("kind", maximumBytes: 16)
        let content: Content
        switch kind {
        case "entity":
            let reader = try FieldReader(
                value, at: path, required: ["entity_id", "entity_type", "kind", "position", "revision", "state"])
            content = .entity(
                type: try reader.enumeration("entity_type", as: SyncEntityType.self),
                id: try reader.entity("entity_id"),
                revision: try reader.integer("revision", in: 0...CanonicalValue.maximumIntegerMagnitude),
                state: try reader.object("state"))
        case "tombstone":
            let reader = try FieldReader(
                value, at: path,
                required: ["deletion", "deletion_digest", "entity_id", "entity_type", "kind", "position"])
            content = .tombstone(
                type: try reader.enumeration("entity_type", as: SyncEntityType.self),
                id: try reader.entity("entity_id"),
                deletion: try reader.id("deletion", as: OperationID.self),
                deletionDigest: try reader.digest("deletion_digest"))
        case "removal":
            let reader = try FieldReader(value, at: path, required: ["entity_id", "entity_type", "kind", "position"])
            content = .removal(
                type: try reader.enumeration("entity_type", as: SyncEntityType.self), id: try reader.entity("entity_id")
            )
        case "decision":
            let reader = try FieldReader(
                value, at: path,
                required: [
                    "digest", "incarnation", "kind", "operation_id", "origin", "outcome", "position", "sequence",
                ],
                optional: ["conflicts"])
            var conflicts = [EntityReference]()
            if reader.has("conflicts") {
                for (index, element) in try reader.array("conflicts", maximumCount: 64, allowEmpty: false).enumerated()
                {
                    guard case .string(let text) = element else {
                        throw ProtocolError(.wrongType, at: "\(path).conflicts[\(index)]", "expected an entity id")
                    }
                    conflicts.append(try EntityReference(text))
                }
            }
            content = .decision(
                operation: try reader.id("operation_id", as: OperationID.self), digest: try reader.digest("digest"),
                dot: try Dot(
                    origin: reader.id("origin", as: InstallationID.self),
                    incarnation: reader.id("incarnation", as: IncarnationID.self),
                    sequence: reader.integer("sequence", in: 1...CanonicalValue.maximumIntegerMagnitude)),
                outcome: try reader.enumeration("outcome", as: DecisionOutcome.self), conflicts: conflicts)
        default:
            throw ProtocolError(.invalidValue, at: "\(path).kind", "unknown record kind")
        }
        try self.init(position: probe.position("position"), content: content)
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("position", .position(position))
        switch content {
        case .entity(let type, let id, let revision, let state):
            builder.set("kind", .string("entity"))
            builder.set("entity_type", .string(type.rawValue))
            builder.set("entity_id", .string(id.rawValue))
            builder.set("revision", .integer(revision))
            builder.set("state", state)
        case .tombstone(let type, let id, let deletion, let deletionDigest):
            builder.set("kind", .string("tombstone"))
            builder.set("entity_type", .string(type.rawValue))
            builder.set("entity_id", .string(id.rawValue))
            builder.set("deletion", .id(deletion))
            builder.set("deletion_digest", .digest(deletionDigest))
        case .removal(let type, let id):
            builder.set("kind", .string("removal"))
            builder.set("entity_type", .string(type.rawValue))
            builder.set("entity_id", .string(id.rawValue))
        case .decision(let operation, let digest, let dot, let outcome, let conflicts):
            builder.set("kind", .string("decision"))
            builder.set("operation_id", .id(operation))
            builder.set("digest", .digest(digest))
            builder.set("origin", .id(dot.origin))
            builder.set("incarnation", .id(dot.incarnation))
            builder.set("sequence", .integer(dot.sequence))
            builder.set("outcome", .string(outcome.rawValue))
            if !conflicts.isEmpty { builder.set("conflicts", .array(conflicts.map { .string($0.rawValue) })) }
        }
        return builder.object
    }
}

extension ChangeBatch {
    /// The batch's records, decoded. The batch itself has already checked their count, digest and positions.
    public func decodedRecords() throws -> [ChangeRecord] {
        try records.enumerated().map { index, record in
            do {
                return try ChangeRecord(canonical: record)
            } catch let error as ProtocolError {
                throw ProtocolError(error.code, at: "change_batch.records[\(index)]", error.detail)
            }
        }
    }
}
