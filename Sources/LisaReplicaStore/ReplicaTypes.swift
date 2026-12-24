// Values the replica store accepts and returns. Statuses keep local save, nearby custody, submission, waiting and
// Core outcomes apart; only a verified Core statement ever sets a decision (R2 plan §3.3, SYNC-04, L15).

import Foundation
import LisaMerge
import LisaSyncProtocol

/// Why the replica refused a request.
public enum ReplicaError: Error, Hashable, Sendable, CustomStringConvertible {
    case unsupportedSchema(Int)
    /// The database belongs to another dataset or installation: isolate it and recover instead of reusing it.
    case identityMismatch
    /// No writer incarnation is active in this process.
    case noActiveWriter
    /// The preparation no longer matches the replica: prepare again (same intent) and sign the new bytes.
    case stale(String)
    /// The operation reuses an identity with different content; a redacted security event was recorded.
    case identityConflict(OperationID)
    /// The operation cannot be saved here.
    case refused(String)
    /// The store is full or below its reserve: nothing was written.
    case insufficientStorage
    /// Too many received operations already wait for dependencies: retry after they are released or recovered.
    case throttled
    /// A page or batch does not continue the installed or staged position.
    case outOfOrder(expectedAfter: Int64)
    /// A batch or snapshot would move the installed position backward within an epoch.
    case rewind
    /// The statement belongs to another recovery epoch than the installed one.
    case epochMismatch
    /// A record is malformed or inconsistent with its batch.
    case invalidRecord(String)
    /// The staged generation is no longer valid.
    case invalidStaging(String)

    public var description: String {
        switch self {
        case .unsupportedSchema(let version): "replica schema \(version) is not supported"
        case .identityMismatch: "the replica belongs to another dataset or installation"
        case .noActiveWriter: "no writer incarnation is active"
        case .stale(let detail): "the preparation is stale: \(detail)"
        case .identityConflict(let id): "operation \(id) reuses an identity with different content"
        case .refused(let detail): "refused: \(detail)"
        case .insufficientStorage: "not enough storage; nothing was saved"
        case .throttled: "too many operations wait for dependencies; nothing was stored"
        case .outOfOrder(let expected): "out of order: expected a page after position \(expected)"
        case .rewind: "the installed position cannot move backward"
        case .epochMismatch: "the recovery epoch differs"
        case .invalidRecord(let detail): "invalid record: \(detail)"
        case .invalidStaging(let detail): "invalid staging: \(detail)"
        }
    }
}

/// Where an operation came from.
public enum OperationSource: String, Hashable, Sendable {
    /// Signed on this installation.
    case local
    /// Received from a nearby member.
    case peer
    /// Received from Core.
    case core
}

/// How far an operation has travelled. Custody and submission never imply a Core decision.
public enum CustodyProgress: String, Hashable, Sendable, Comparable {
    /// Durable on this device (a local save, or a verified copy held here).
    case saved
    /// A nearby member acknowledged durable custody of this local operation.
    case shared
    /// Sent to Core without a decision yet.
    case submitted
    /// Core reported that the operation waits for dependencies; this is never a commit.
    case waiting

    private var rank: Int {
        switch self {
        case .saved: 0
        case .shared: 1
        case .submitted: 2
        case .waiting: 3
        }
    }

    public static func < (lhs: CustodyProgress, rhs: CustodyProgress) -> Bool { lhs.rank < rhs.rank }
}

/// The everyday status of an operation.
public enum StatusSummary: String, Hashable, Sendable {
    case savedOnThisDevice = "saved_on_this_device"
    case sharedWithNearbyDevice = "shared_with_nearby_device"
    case waitingToSync = "waiting_to_sync"
    case waitingForDependencies = "waiting_for_dependencies"
    case committed
    case committedWithConflict = "committed_with_conflict"
    case rejected
    case needsReview = "needs_review"
}

/// An operation's status in this replica.
public struct OperationStatus: Hashable, Sendable {
    public let operation: OperationID
    public let source: OperationSource
    public let progress: CustodyProgress
    /// Set only from a verified Core receipt or change record.
    public let decision: DecisionOutcome?
    /// Whether everything the operation depends on is present here.
    public let ready: Bool
    /// Whether its origin's authority was revoked before a decision.
    public let revoked: Bool
    /// Why it needs review, if it does.
    public let review: String?

    public var summary: StatusSummary {
        if let decision {
            switch decision {
            case .accepted: return .committed
            case .acceptedWithConflict: return .committedWithConflict
            case .rejected: return .rejected
            }
        }
        if revoked || review != nil { return .needsReview }
        switch progress {
        case .waiting: return .waitingForDependencies
        case .submitted: return .waitingToSync
        case .shared: return .sharedWithNearbyDevice
        case .saved: return ready ? .savedOnThisDevice : .waitingForDependencies
        }
    }
}

/// The effective view of one entity: canonical base plus residual provisional work.
public struct EntityView: Hashable, Sendable {
    public let key: EntityKey
    public let state: EntityState
    /// Shown in ordinary reads and the index: it exists, and no deletion, hold or tombstone hides it.
    public let visible: Bool
    public let held: Bool
    public let tombstoned: Bool
    /// Residual provisional operations included in the view.
    public let pendingOperations: Int
    public let basePosition: Int64?
    public let baseRevision: Int64?
}

/// The installed epoch and position when a local operation was saved. Core decides the operation after it.
public struct StatementFloor: Hashable, Sendable {
    public let epoch: RecoveryEpoch
    public let position: Int64

    public init(epoch: RecoveryEpoch, position: Int64) {
        self.epoch = epoch
        self.position = position
    }
}

/// The local writer of this launch.
public struct WriterState: Hashable, Sendable {
    public let incarnation: IncarnationID
    public let predecessor: IncarnationID?
    public let predecessorLastSequence: Int64?
    public let startedMilliseconds: Int64
    /// The sequence the next local operation must carry.
    public let nextSequence: Int64
}

/// A versioned read for preparing a local operation outside the writer lock.
public struct Preparation: Hashable, Sendable {
    public let writer: IncarnationID
    public let sequence: Int64
    public let view: EntityView?
    /// The installed generation and epoch the read came from.
    public let generation: Int64
    public let epoch: RecoveryEpoch?
}

/// The result of a local save.
public enum LocalSaveResult: Hashable, Sendable {
    /// Durably committed: "Saved on this device".
    case saved(OperationID, EntityView?)
    /// The command was already saved as this operation; nothing new was written.
    case duplicateCommand(OperationID)
}

/// The result of receiving a verified operation.
public enum ReceiveOutcome: Hashable, Sendable {
    /// Durable custody here. `ready` is false while dependencies are missing.
    case stored(ready: Bool)
    /// An identical copy is already held.
    case duplicate
    /// Refused: the identity is recorded with different content. A redacted security event was recorded.
    case identityConflict
}

/// A change batch or snapshot page whose header signature, signer authority, dataset and records digest the caller
/// has verified.
public struct VerifiedPage: Hashable, Sendable {
    public let epoch: RecoveryEpoch
    public let scope: String
    public let after: LogPosition
    public let through: LogPosition
    public let cut: LogPosition
    /// The digest of the exact signed header, to tell a repeated page from a different one.
    public let headerDigest: Digest256
    public let records: [ChangeRecord]
    /// The earlier epochs that the verified recovery head of `epoch` continues (its ancestors). A baseline of `epoch`
    /// accounts for their decisions. Decisions of any other earlier epoch, such as one the head supersedes, stay
    /// overlay evidence until a decision of `epoch` accounts for them.
    public let lineage: [RecoveryEpoch]

    public init(
        epoch: RecoveryEpoch, scope: String, after: LogPosition, through: LogPosition, cut: LogPosition,
        headerDigest: Digest256, records: [ChangeRecord], lineage: [RecoveryEpoch] = []
    ) {
        self.epoch = epoch
        self.scope = scope
        self.after = after
        self.through = through
        self.cut = cut
        self.headerDigest = headerDigest
        self.records = records
        self.lineage = lineage.filter { $0 != epoch }
    }
}

/// A Core decision whose signature, signer authority and binding to the held operation the caller has verified.
public struct VerifiedDecision: Hashable, Sendable {
    public let operation: OperationID
    public let digest: Digest256
    public let dot: Dot
    public let epoch: RecoveryEpoch
    public let position: LogPosition
    public let outcome: DecisionOutcome
    public let conflicts: [EntityReference]
    /// The exact signed receipt, when the decision came from one.
    public let receipt: Data?

    public init(
        operation: OperationID, digest: Digest256, dot: Dot, epoch: RecoveryEpoch, position: LogPosition,
        outcome: DecisionOutcome, conflicts: [EntityReference], receipt: Data?
    ) {
        self.operation = operation
        self.digest = digest
        self.dot = dot
        self.epoch = epoch
        self.position = position
        self.outcome = outcome
        self.conflicts = conflicts
        self.receipt = receipt
    }
}

/// A suppression hold on an item.
public struct DeleteHold: Hashable, Sendable {
    public let entity: EntityKey
    public let deletion: OperationID
    public let deletionDigest: Digest256
    /// `held`, or `needs_review` when the outcome is uncertain after revocation.
    public let state: String
    /// A verified disposition (`rejected` or `final_non_application`) that waits for installed coverage to reach it;
    /// absent while the outcome is unknown.
    public let disposition: String?
}

/// Storage bounds: SQLite's page limit and a reserve kept for local saves and pending work.
public struct ReplicaCapacity: Hashable, Sendable {
    /// The database size limit in pages, if any.
    public var maximumPages: Int?
    /// Pages kept free for essential writes: downloads, staging and received bulk stop before they eat into it.
    public var reservePages: Int

    public init(maximumPages: Int? = nil, reservePages: Int = 256) {
        self.maximumPages = maximumPages
        self.reservePages = reservePages
    }
}

/// Operational limits of the replica.
public struct ReplicaLimits: Hashable, Sendable {
    /// Dependents released per bounded pass.
    public var releaseBatch: Int
    /// Entities projected per staging pass.
    public var stagingBatch: Int
    /// Overlay changes the publishing transaction may catch up itself; more need another pass first.
    public var publishCatchUp: Int
    /// Gap request attempts before a gap needs review.
    public var gapAttempts: Int
    /// Received operations that may wait for dependencies at once; more are throttled, never dropped.
    public var maximumWaiting: Int
    /// Bounds on decoded canonical entity state.
    public var merge: MergeLimits

    public init(
        releaseBatch: Int = 256, stagingBatch: Int = 256, publishCatchUp: Int = 512, gapAttempts: Int = 5,
        maximumWaiting: Int = 4096, merge: MergeLimits = .records
    ) {
        self.releaseBatch = releaseBatch
        self.stagingBatch = stagingBatch
        self.publishCatchUp = publishCatchUp
        self.gapAttempts = gapAttempts
        self.maximumWaiting = maximumWaiting
        self.merge = merge
    }
}

/// A snapshot of storage use, for monitoring WAL growth and pressure.
public struct StorageReport: Hashable, Sendable {
    public let pageSize: Int
    public let pageCount: Int
    public let freePages: Int
    public let maximumPages: Int?
    public let walBytes: Int
}

/// The installed canonical position.
public struct InstalledPosition: Hashable, Sendable {
    public let generation: Int64
    /// Absent until the first canonical batch or snapshot is installed.
    public let epoch: RecoveryEpoch?
    public let cursor: Int64
    public let scope: String?
}

/// A contiguous run of one writer's sequences.
public struct WriterRange: Hashable, Sendable {
    public let origin: InstallationID
    public let incarnation: IncarnationID
    public let first: Int64
    public let last: Int64

    public init(origin: InstallationID, incarnation: IncarnationID, first: Int64, last: Int64) {
        self.origin = origin
        self.incarnation = incarnation
        self.first = first
        self.last = last
    }

    public func contains(_ sequence: Int64) -> Bool { first <= sequence && sequence <= last }
}

/// A hole in a writer's received history and the state of its request.
public struct GapRequest: Hashable, Sendable {
    public let gap: WriterRange
    public let attempts: Int
    public let nextAttemptMilliseconds: Int64?
    /// Retries are used up: the history must come from verified Core decisions or a snapshot, or be reviewed.
    public let exhausted: Bool

    /// Whether a request may be sent at `milliseconds`.
    public func isDue(atMilliseconds milliseconds: Int64) -> Bool {
        !exhausted && (nextAttemptMilliseconds ?? .min) <= milliseconds
    }
}

/// An operation's exact signed bytes as held here, for submission or nearby exchange.
public struct StoredOperation: Hashable, Sendable {
    public let id: OperationID
    public let digest: Digest256
    public let dot: Dot
    public let bytes: Data
}

/// A redacted security event: identities and digests only, never content.
public struct IdentityEvent: Hashable, Sendable {
    public let sequence: Int64
    public let kind: String
    public let operation: OperationID?
    public let dot: Dot?
    public let recordedDigest: Digest256?
    public let observedDigest: Digest256?
    public let observedMilliseconds: Int64?
}

/// A durable recomputation intent for plans, briefs and schedules.
public struct FollowUp: Hashable, Sendable {
    public let sequence: Int64
    /// The entity whose change invalidated derived work; absent when everything must be recomputed.
    public let entity: EntityKey?
    public let kinds: Invalidation
}
