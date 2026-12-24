// The port to Core (R2 plan §3.1, §3.3). The engine's one reconciler drives trust refresh, change catch-up,
// snapshots, submission, lookup and final non-application through it. Adapters implement it (HTTPS at M3, synthetic
// links in verification). Every signed statement crosses it as exact canonical bytes, which the engine decodes
// within its limits and verifies against verified trust; an adapter never interprets or alters them.

import Foundation
import LisaSyncProtocol

/// Core's answer for one submitted or looked-up operation.
public enum SubmissionReply: Hashable, Sendable {
    /// A signed receipt, as canonical bytes: the only proof of a decision.
    case receipt(Data)
    /// A signed, non-final dependency wait, as canonical bytes. It is never a commit.
    case waiting(Data)
    /// Core holds no decision for the operation (a lookup answer).
    case unknown
    /// Core did not take the operation now and decided nothing, for the stated reason; it stays pending here.
    case deferred(String)
}

/// Core's answer to an incremental change request.
public enum ChangesReply: Hashable, Sendable {
    /// A signed change batch, as canonical bytes.
    case batch(Data)
    /// The cursor or epoch can no longer be continued: recover from a snapshot.
    case snapshotRequired
}

/// Core's answer to a snapshot page request.
public enum SnapshotReply: Hashable, Sendable {
    /// A signed snapshot page, as canonical change-batch bytes.
    case page(Data)
    /// The requested cut is no longer served: start again from a new cut.
    case cutUnavailable
}

/// Core's answer to a final non-application lookup.
public enum FinalNonApplicationReply: Hashable, Sendable {
    /// A signed `final_non_application` proof, as canonical bytes.
    case proof(Data)
    /// A signed receipt for the held delete instead: Core decided it.
    case decided(Data)
    /// Neither a proof nor a decision can be given now. The hold stays and needs review.
    case unavailable(String)
}

/// An authenticated session with Core. Implementations negotiate before the engine uses them, bound every request
/// with a deadline and report transport failures by throwing; a thrown request may or may not have reached Core.
public protocol CoreLink: Sendable {
    /// Core's current trust, as a canonical `trust_update`.
    func trust() async throws -> Data

    /// Submits writer links and then operations, in the order given. The reply holds one answer per operation, in
    /// the same order.
    func submit(links: [Data], operations: [Data]) async throws -> [SubmissionReply]

    /// Looks up the decision for an operation by identity and digest, without sending its content.
    func lookup(operation: OperationID, digest: Digest256) async throws -> SubmissionReply

    /// The next change batch of `scope` after `after` in `epoch`, with at most `maximumRecords` records.
    func changes(scope: String, epoch: RecoveryEpoch, after: LogPosition, maximumRecords: Int) async throws
        -> ChangesReply

    /// A snapshot page of `scope`: the first page of a new cut when `cut` is nil, otherwise the page of that cut
    /// that follows `after`.
    func snapshot(scope: String, cut: LogPosition?, after: LogPosition, maximumRecords: Int) async throws
        -> SnapshotReply

    /// Requests a final non-application proof with a canonical `final_non_application_lookup`.
    func finalNonApplication(_ lookup: Data) async throws -> FinalNonApplicationReply
}
