// Core's signed decisions and canonical batches (R2 plan §3.3 steps 3–4).

import Foundation
import LisaCrypto

/// A final decision outcome. "Waiting for dependencies" is not an outcome: it is reported separately and is never
/// committed.
public enum DecisionOutcome: String, Hashable, Sendable, CaseIterable {
    case accepted
    case acceptedWithConflict = "accepted_with_conflict"
    case rejected
}

/// Why an operation was rejected, as a stable code and a safe remedy.
public struct RejectionReason: Hashable, Sendable {
    public let code: String
    public let remedy: String

    public init(code: String, remedy: String) throws {
        guard CanonicalJSON.isValidKey(code) else {
            throw ProtocolError(.invalidValue, at: "receipt.reason", "a reason code is a lower-case ASCII key")
        }
        guard !remedy.isEmpty, remedy.utf8.count <= 512 else {
            throw ProtocolError(.invalidValue, at: "receipt.remedy", "a remedy is 1–512 bytes")
        }
        self.code = code
        self.remedy = remedy
    }
}

/// Core's signed receipt for a committed decision. It binds dataset, recovery epoch, operation identity and digest,
/// outcome and the canonical position of the decision.
public struct ReceiptBody: SignedBody, Hashable {
    public static let messageName = "receipt"
    public static let purpose = SigningPurpose.receipt

    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let operationID: OperationID
    public let operationDigest: Digest256
    public let outcome: DecisionOutcome
    public let position: LogPosition
    /// Conflict records created by an `accepted_with_conflict` decision.
    public let conflicts: [EntityReference]
    /// Present exactly when the outcome is `rejected`.
    public let rejection: RejectionReason?
    public let issuedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, operationID: OperationID, operationDigest: Digest256,
        outcome: DecisionOutcome, position: LogPosition, conflicts: [EntityReference] = [],
        rejection: RejectionReason? = nil, issuedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard (outcome == .rejected) == (rejection != nil) else {
            throw ProtocolError(.invalidValue, at: "receipt.reason", "a reason is present exactly for rejections")
        }
        guard (outcome == .acceptedWithConflict) == !conflicts.isEmpty, conflicts.count <= 64 else {
            throw ProtocolError(.invalidValue, at: "receipt.conflicts", "conflicts are listed exactly for conflicts")
        }
        let sorted = conflicts.sorted()
        guard Set(sorted).count == sorted.count else {
            throw ProtocolError(.invalidValue, at: "receipt.conflicts", "a conflict is listed twice")
        }
        self.dataset = dataset
        self.epoch = epoch
        self.operationID = operationID
        self.operationDigest = operationDigest
        self.outcome = outcome
        self.position = position
        self.conflicts = sorted
        self.rejection = rejection
        self.issuedMilliseconds = issuedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "dataset", "epoch", "issued_ms", "key_id", "operation_digest", "operation_id", "outcome", "position",
            ],
            optional: ["conflicts", "reason", "remedy"])
        var rejection: RejectionReason?
        if reader.has("reason") || reader.has("remedy") {
            rejection = try RejectionReason(
                code: reader.string("reason", maximumBytes: 64), remedy: reader.string("remedy", maximumBytes: 512))
        }
        var conflicts = [EntityReference]()
        if reader.has("conflicts") {
            for element in try reader.array("conflicts", maximumCount: 64, allowEmpty: false) {
                guard case .string(let text) = element else {
                    throw ProtocolError(.wrongType, at: "receipt.conflicts", "expected identifiers")
                }
                conflicts.append(try EntityReference(text))
            }
        }
        guard zip(conflicts, conflicts.dropFirst()).allSatisfy({ $0 < $1 }) else {
            throw ProtocolError(.invalidValue, at: "receipt.conflicts", "sorted without repeats")
        }
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            operationID: reader.id("operation_id", as: OperationID.self),
            operationDigest: reader.digest("operation_digest"),
            outcome: reader.enumeration("outcome", as: DecisionOutcome.self), position: reader.position("position"),
            conflicts: conflicts, rejection: rejection, issuedMilliseconds: reader.instant("issued_ms"),
            signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        if !conflicts.isEmpty { builder.set("conflicts", .strings(conflicts.map(\.rawValue))) }
        builder.set("dataset", .id(dataset))
        builder.set("epoch", .id(epoch))
        builder.set("issued_ms", .integer(issuedMilliseconds))
        builder.set("key_id", .keyID(signerKeyID))
        builder.set("operation_digest", .digest(operationDigest))
        builder.set("operation_id", .id(operationID))
        builder.set("outcome", .string(outcome.rawValue))
        builder.set("position", .position(position))
        builder.setIfPresent("reason", rejection.map { .string($0.code) })
        builder.setIfPresent("remedy", rejection.map { .string($0.remedy) })
        return builder.object
    }
}

public typealias SignedReceipt = SignedMessage<ReceiptBody>

/// Core's signed, non-final report that an operation waits for missing dependencies. It is never a commit.
public struct DependencyWaitBody: SignedBody, Hashable {
    public static let messageName = "dependency_wait"
    public static let purpose = SigningPurpose.dependencyWait

    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let operationID: OperationID
    public let operationDigest: Digest256
    public let missing: [OperationID]
    public let observedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, operationID: OperationID, operationDigest: Digest256,
        missing: [OperationID], observedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        let sorted = missing.sorted()
        guard !sorted.isEmpty, sorted.count <= 64, Set(sorted).count == sorted.count else {
            throw ProtocolError(.invalidValue, at: "dependency_wait.missing", "1–64 distinct operations")
        }
        self.dataset = dataset
        self.epoch = epoch
        self.operationID = operationID
        self.operationDigest = operationDigest
        self.missing = sorted
        self.observedMilliseconds = observedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: ["dataset", "epoch", "key_id", "missing", "observed_ms", "operation_digest", "operation_id"])
        let missing = try reader.array("missing", maximumCount: 64, allowEmpty: false).map { element in
            guard case .string(let text) = element else {
                throw ProtocolError(.wrongType, at: "dependency_wait.missing", "expected operation ids")
            }
            return try OperationID(text: text)
        }
        guard zip(missing, missing.dropFirst()).allSatisfy({ $0 < $1 }) else {
            throw ProtocolError(.invalidValue, at: "dependency_wait.missing", "sorted without repeats")
        }
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            operationID: reader.id("operation_id", as: OperationID.self),
            operationDigest: reader.digest("operation_digest"), missing: missing,
            observedMilliseconds: reader.instant("observed_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "dataset": .id(dataset), "epoch": .id(epoch), "key_id": .keyID(signerKeyID),
            "missing": .array(missing.map { .id($0) }), "observed_ms": .integer(observedMilliseconds),
            "operation_digest": .digest(operationDigest), "operation_id": .id(operationID),
        ])
    }
}

public typealias SignedDependencyWait = SignedMessage<DependencyWaitBody>

/// The signed header of a canonical change batch: a contiguous position range of one projection scope at one cut,
/// bound to the digest of its records. Gaps inside the range are authenticated as empty for that scope.
public struct ChangeBatchHeader: SignedBody, Hashable {
    public static let messageName = "batch"
    public static let purpose = SigningPurpose.batch

    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let scope: String
    /// The range is (after, through]: it starts just after `after`.
    public let after: LogPosition
    public let through: LogPosition
    public let cut: LogPosition
    public let count: Int64
    public let recordsDigest: Digest256
    public let issuedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, scope: String, after: LogPosition, through: LogPosition,
        cut: LogPosition, count: Int64, recordsDigest: Digest256, issuedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard CanonicalJSON.isValidKey(scope) else {
            throw ProtocolError(.invalidValue, at: "batch.scope", "a scope is a lower-case ASCII name")
        }
        guard after <= through, through <= cut, count >= 0, count <= through.value - after.value else {
            throw ProtocolError(.invalidValue, at: "batch", "the range must be ordered and within the cut")
        }
        self.dataset = dataset
        self.epoch = epoch
        self.scope = scope
        self.after = after
        self.through = through
        self.cut = cut
        self.count = count
        self.recordsDigest = recordsDigest
        self.issuedMilliseconds = issuedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "after", "count", "cut", "dataset", "epoch", "issued_ms", "key_id", "records_digest", "scope",
                "through",
            ])
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            scope: reader.string("scope", maximumBytes: 64), after: reader.position("after"),
            through: reader.position("through"), cut: reader.position("cut"),
            count: reader.integer("count", in: 0...CanonicalValue.maximumIntegerMagnitude),
            recordsDigest: reader.digest("records_digest"), issuedMilliseconds: reader.instant("issued_ms"),
            signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "after": .position(after), "count": .integer(count), "cut": .position(cut), "dataset": .id(dataset),
            "epoch": .id(epoch), "issued_ms": .integer(issuedMilliseconds), "key_id": .keyID(signerKeyID),
            "records_digest": .digest(recordsDigest), "scope": .string(scope), "through": .position(through),
        ])
    }
}

/// A canonical change batch: the signed header and the records it covers. Each record is an object whose `position`
/// lies inside the header's range, strictly increasing.
public struct ChangeBatch: CanonicalMessage {
    public static let messageName = "change_batch"

    public let header: SignedMessage<ChangeBatchHeader>
    public let records: [CanonicalValue]

    public init(header: SignedMessage<ChangeBatchHeader>, records: [CanonicalValue]) throws {
        self.header = header
        self.records = records
        try checkRecords()
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["header", "records"])
        header = try SignedMessage(canonical: reader.object("header"))
        records = try reader.array("records", maximumCount: ProtocolLimits.standard.maximumBatchOperations)
        try checkRecords()
    }

    /// The digest the header must carry for `records`.
    public static func digest(ofRecords records: [CanonicalValue]) -> Digest256 {
        Digest256.of(CanonicalJSON.encode(.array(records)), purpose: .batchRecords)
    }

    private func checkRecords() throws {
        let body = header.body
        guard Int64(records.count) == body.count else {
            throw ProtocolError(.bindingMismatch, at: "change_batch.records", "the count does not match the header")
        }
        guard Self.digest(ofRecords: records).matches(body.recordsDigest) else {
            throw ProtocolError(.digestMismatch, at: "change_batch.records", "the records do not match the header")
        }
        var previous = body.after
        for (index, record) in records.enumerated() {
            guard case .object(let fields) = record, case .integer(let number) = fields["position"],
                let position = try? LogPosition(number), position > previous, position <= body.through
            else {
                throw ProtocolError(
                    .invalidValue, at: "change_batch.records[\(index)]", "positions must increase inside the range")
            }
            previous = position
        }
    }

    public var canonical: CanonicalValue { .object(["header": header.canonical, "records": .array(records)]) }
}
