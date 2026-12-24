// Replay identity: one operation ID and one dot per dataset, each bound to the first body digest (R2 plan §3.2).

import Foundation
import LisaSyncProtocol

/// The first recorded identity of an operation.
public struct RecordedIdentity: Hashable, Sendable {
    public let operationID: OperationID
    public let dot: Dot
    public let digest: Digest256

    public init(operationID: OperationID, dot: Dot, digest: Digest256) {
        self.operationID = operationID
        self.dot = dot
        self.digest = digest
    }

    public init(_ operation: OperationBody) {
        self.init(operationID: operation.operationID, dot: operation.dot, digest: operation.digest)
    }
}

/// How an incoming operation relates to recorded identities.
public enum ReplayClassification: Hashable, Sendable {
    /// Neither the ID nor the dot is recorded.
    case new
    /// The same ID, dot and digest: an identical resubmission that inherits the first decision.
    case duplicate
}

/// Classifies an incoming operation against the record found by its ID and the record found by its dot. A changed
/// digest under a recorded ID or a dot used by another ID is refused; the first record is never overwritten, and the
/// caller records a redacted security event.
public enum ReplayIdentity {
    public static func classify(
        _ incoming: RecordedIdentity, recordedByID: RecordedIdentity?, recordedByDot: RecordedIdentity?
    ) throws -> ReplayClassification {
        if let recordedByID {
            guard recordedByID.digest.matches(incoming.digest) else {
                throw ProtocolError(
                    .identityConflict, at: "operation.operation_id", "the ID is recorded with different content")
            }
            guard recordedByID.dot == incoming.dot else {
                throw ProtocolError(.identityConflict, at: "operation.dot", "the ID is recorded with another dot")
            }
        }
        if let recordedByDot, recordedByDot.operationID != incoming.operationID {
            throw ProtocolError(.identityConflict, at: "operation.dot", "the dot is recorded for another operation")
        }
        if let recordedByDot, !recordedByDot.digest.matches(incoming.digest) {
            throw ProtocolError(.identityConflict, at: "operation.dot", "the dot is recorded with different content")
        }
        return recordedByID == nil && recordedByDot == nil ? .new : .duplicate
    }
}
