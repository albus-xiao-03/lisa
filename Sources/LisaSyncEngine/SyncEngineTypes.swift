// Values of the sync engine: an owner's save intent with its reviewed context, the engine's bounds, its typed
// refusals and the report of one reconciliation (R2 plan §3.2, §3.3).

import Foundation
import LisaMerge
import LisaSyncProtocol

/// What the owner reviewed before an edit: the field versions the operation observes. Observed versions become
/// causal dependencies, so the operation supersedes exactly what was seen and nothing unseen.
public enum ObservedContext: Hashable, Sendable {
    /// The current candidates of these fields, read once at the first preparation and kept on every retry.
    case current(fields: [String])
    /// The exact versions the owner reviewed, with their digests.
    case reviewed([ReviewedField])
}

/// The versions of one field that the owner reviewed.
public struct ReviewedField: Hashable, Sendable {
    public let field: String
    public let versions: [DependencyReference]

    public init(field: String, versions: [DependencyReference]) {
        self.field = field
        self.versions = versions
    }
}

/// One local change the owner made. The engine allocates the operation ID and dot, binds the reviewed context and
/// the observed recovery head, signs outside the store lock and commits atomically.
public struct LocalIntent: Hashable, Sendable {
    public var type: OperationType
    public var entity: EntityReference
    public var payload: CanonicalValue
    public var observed: ObservedContext
    /// Further causal dependencies the change relies on, such as the candidates a resolution names.
    public var dependencies: [DependencyReference]
    /// The entity the change applies to when it is not the operation's own entity, as for a conflict resolution.
    public var target: EntityKey?
    /// The command identity that makes UI re-entry save once.
    public var command: String?
    /// A device draft the save consumes.
    public var draft: String?

    public init(
        _ type: OperationType, entity: EntityReference, payload: CanonicalValue = .object([:]),
        observed: ObservedContext = .current(fields: []), dependencies: [DependencyReference] = [],
        target: EntityKey? = nil, command: String? = nil, draft: String? = nil
    ) {
        self.type = type
        self.entity = entity
        self.payload = payload
        self.observed = observed
        self.dependencies = dependencies
        self.target = target
        self.command = command
        self.draft = draft
    }
}

/// Bounds on the engine's work per call. Work beyond them stays durable and continues on the next call.
public struct SyncEngineLimits: Hashable, Sendable {
    /// Release passes per settle call; the engine yields between passes so interactive work interleaves.
    public var settlePasses: Int
    /// Change batches or snapshot pages per reconciliation.
    public var catchUpPages: Int
    /// Records requested per batch or page; never more than a batch may carry.
    public var batchRecords: Int
    /// Submission batches per reconciliation.
    public var submissionRounds: Int
    /// Preparations of one local save before contention is reported.
    public var preparationAttempts: Int
    /// Held deletes looked up per reconciliation.
    public var dispositionLookups: Int
    /// Submit operations received from peers as well as local ones (relay).
    public var relay: Bool
    /// The first retry delay of a writer-history hole; it doubles per attempt up to the maximum, with jitter.
    public var gapBackoffMilliseconds: Int64
    public var maximumGapBackoffMilliseconds: Int64
    /// Received operations stored between yields while taking an offer.
    public var intakeYieldInterval: Int
    /// Raw cleanup passes after committed deletions per reconciliation; the engine yields between passes.
    public var cleanupPasses: Int
    /// Envelopes retired, and bases removed, per cleanup pass.
    public var cleanupBatch: Int
    /// How long the truncating checkpoint after a deletion waits for readers before it is left due.
    public var checkpointWaitMilliseconds: Int

    public init(
        settlePasses: Int = 64, catchUpPages: Int = 256, batchRecords: Int = 100, submissionRounds: Int = 16,
        preparationAttempts: Int = 8, dispositionLookups: Int = 16, relay: Bool = true,
        gapBackoffMilliseconds: Int64 = 30_000, maximumGapBackoffMilliseconds: Int64 = 3_600_000,
        intakeYieldInterval: Int = 16, cleanupPasses: Int = 4, cleanupBatch: Int = 256,
        checkpointWaitMilliseconds: Int = 100
    ) {
        self.settlePasses = settlePasses
        self.catchUpPages = catchUpPages
        self.batchRecords = batchRecords
        self.submissionRounds = submissionRounds
        self.preparationAttempts = preparationAttempts
        self.dispositionLookups = dispositionLookups
        self.relay = relay
        self.gapBackoffMilliseconds = gapBackoffMilliseconds
        self.maximumGapBackoffMilliseconds = maximumGapBackoffMilliseconds
        self.intakeYieldInterval = intakeYieldInterval
        self.cleanupPasses = cleanupPasses
        self.cleanupBatch = cleanupBatch
        self.checkpointWaitMilliseconds = checkpointWaitMilliseconds
    }
}

/// Why the engine refused or stopped.
public enum SyncEngineError: Error, Hashable, Sendable, CustomStringConvertible {
    /// This installation is not an active member, or its authority ended: sync stops and local data stays
    /// inspectable.
    case notAuthorized(String)
    /// The engine's signing key is not the installation's current roster key.
    case signingKeyMismatch
    /// Verified trust moved to another recovery epoch: local saves wait for the new baseline. Offer a draft.
    case recoveryPending
    /// Preparation kept going stale; nothing was saved.
    case contention(String)
    /// Material from Core or a peer failed verification. The session stops; nothing unverified was installed.
    case verificationFailed(String)
    /// The peer is not an active member of the dataset.
    case unknownPeer
    /// An offer exceeds the configured bounds; nothing in it was taken.
    case limitExceeded(String)
    /// Core's answer breaks the exchange rules.
    case protocolViolation(String)
    /// A reconciliation is already running.
    case busy

    public var description: String {
        switch self {
        case .notAuthorized(let detail): "not authorized: \(detail)"
        case .signingKeyMismatch: "the signing key is not this installation's current key"
        case .recoveryPending: "the dataset is being recovered; changes wait for the new baseline"
        case .contention(let detail): "the save kept going stale: \(detail)"
        case .verificationFailed(let detail): "verification failed: \(detail)"
        case .unknownPeer: "the peer is not an active member"
        case .limitExceeded(let detail): "limit exceeded: \(detail)"
        case .protocolViolation(let detail): "protocol violation: \(detail)"
        case .busy: "a reconciliation is already running"
        }
    }
}

/// What one reconciliation did. Counts cover this call only.
public struct ReconcileReport: Hashable, Sendable {
    /// A newer verified trust was installed.
    public internal(set) var trustInstalled = false
    /// Origins whose revocation this call applied.
    public internal(set) var revokedOrigins = 0
    /// The cut of a snapshot published by this call.
    public internal(set) var snapshotPublished: Int64?
    /// Change batches and snapshot pages installed or staged.
    public internal(set) var pages = 0
    /// The installed position after the call.
    public internal(set) var installedThrough: Int64 = 0
    public internal(set) var submitted = 0
    /// Decisions newly recorded from receipts.
    public internal(set) var decided = 0
    /// Operations Core reported waiting for dependencies; never commits.
    public internal(set) var waiting = 0
    /// Operations Core did not take now; they stay pending.
    public internal(set) var deferred = 0
    /// Verified dispositions recorded for held deletes.
    public internal(set) var dispositions = 0
    /// Held deletes whose outcome stays unknown, marked for review.
    public internal(set) var holdsNeedingReview = 0
    /// Envelopes of work on deleted items that raw cleanup retired (R2-DEC-45).
    public internal(set) var retired = 0
    /// Of those, the owner's edits the deletion left without effect, kept apart as recoverable.
    public internal(set) var recoverable = 0
    /// Readers kept the truncating checkpoint due after a deletion from completing; a later call tries again.
    public internal(set) var checkpointBlocked = false
    /// Bounded work remains; call again.
    public internal(set) var remainingWork = false

    public init() {}
}
