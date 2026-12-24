// Configurable protocol bounds with the plan's proposed defaults (R2 plan §3.2, §4.2, §4.3).

import Foundation

/// The bounds both transports enforce on encoded bytes, including escaping and framing overhead. Processing stops at
/// the first bound reached; lengths, depth and counts are checked before allocation.
public struct ProtocolLimits: Hashable, Sendable {
    /// Enrolled devices per dataset.
    public var maximumDevices: Int
    /// Operations per submitted or relayed batch.
    public var maximumBatchOperations: Int
    /// Encoded bytes per batch.
    public var maximumBatchBytes: Int
    /// Encoded bytes of one operation's payload.
    public var maximumOperationPayloadBytes: Int
    /// Encoded bytes of one signed operation envelope, payload included.
    public var maximumOperationBytes: Int
    /// Bytes of one nearby frame.
    public var maximumNearbyFrameBytes: Int
    /// Nesting depth of any canonical JSON value.
    public var maximumDepth: Int
    /// Immediate causal dependencies of one operation; larger reviews use checked paged sets.
    public var maximumImmediateDependencies: Int
    /// Raw bytes per streamed chunk.
    public var chunkBytes: Int
    /// Chunks in flight per transfer.
    public var maximumOutstandingChunks: Int
    /// Bytes of one large text object.
    public var maximumLargeTextBytes: Int
    /// Unbound staging bytes per source.
    public var maximumStagingBytesPerSource: Int
    /// Days of incremental history before a snapshot is required.
    public var incrementalHistoryDays: Int
    /// Hours and count of pending local requests per device.
    public var pendingRequestHours: Int
    public var maximumPendingRequests: Int
    /// Automatic attempts per retry cycle.
    public var automaticAttemptsPerCycle: Int
    /// The frozen v1 request limit, kept separately.
    public var legacyRequestBytes: Int
    /// Owner text (`lisa-pair:4:` and `lisa-reanchor:2:`), ASCII characters.
    public var maximumOwnerTextBytes: Int
    /// One pairing picture frame.
    public var maximumPairingFrameBytes: Int
    /// Days a cached roster stays usable for new data sessions.
    public var trustMaximumAgeDays: Int

    public init(
        maximumDevices: Int = 10, maximumBatchOperations: Int = 100, maximumBatchBytes: Int = 524_288,
        maximumOperationPayloadBytes: Int = 65_536, maximumOperationBytes: Int = 98_304,
        maximumNearbyFrameBytes: Int = 1_048_576, maximumDepth: Int = 32, maximumImmediateDependencies: Int = 32,
        chunkBytes: Int = 131_072, maximumOutstandingChunks: Int = 2, maximumLargeTextBytes: Int = 16_777_216,
        maximumStagingBytesPerSource: Int = 67_108_864, incrementalHistoryDays: Int = 90, pendingRequestHours: Int = 48,
        maximumPendingRequests: Int = 32, automaticAttemptsPerCycle: Int = 5, legacyRequestBytes: Int = 262_144,
        maximumOwnerTextBytes: Int = 4096, maximumPairingFrameBytes: Int = 1024, trustMaximumAgeDays: Int = 30
    ) {
        self.maximumDevices = maximumDevices
        self.maximumBatchOperations = maximumBatchOperations
        self.maximumBatchBytes = maximumBatchBytes
        self.maximumOperationPayloadBytes = maximumOperationPayloadBytes
        self.maximumOperationBytes = maximumOperationBytes
        self.maximumNearbyFrameBytes = maximumNearbyFrameBytes
        self.maximumDepth = maximumDepth
        self.maximumImmediateDependencies = maximumImmediateDependencies
        self.chunkBytes = chunkBytes
        self.maximumOutstandingChunks = maximumOutstandingChunks
        self.maximumLargeTextBytes = maximumLargeTextBytes
        self.maximumStagingBytesPerSource = maximumStagingBytesPerSource
        self.incrementalHistoryDays = incrementalHistoryDays
        self.pendingRequestHours = pendingRequestHours
        self.maximumPendingRequests = maximumPendingRequests
        self.automaticAttemptsPerCycle = automaticAttemptsPerCycle
        self.legacyRequestBytes = legacyRequestBytes
        self.maximumOwnerTextBytes = maximumOwnerTextBytes
        self.maximumPairingFrameBytes = maximumPairingFrameBytes
        self.trustMaximumAgeDays = trustMaximumAgeDays
    }

    /// The plan's proposed defaults.
    public static let standard = ProtocolLimits()

    /// Decoding bounds for one signed operation envelope.
    public var operationJSON: CanonicalJSONLimits {
        CanonicalJSONLimits(
            maximumBytes: maximumOperationBytes, maximumDepth: maximumDepth,
            maximumArrayElements: max(maximumImmediateDependencies, 256))
    }

    /// Decoding bounds for a batch of operations or canonical records.
    public var batchJSON: CanonicalJSONLimits {
        CanonicalJSONLimits(
            maximumBytes: maximumBatchBytes, maximumDepth: maximumDepth,
            maximumArrayElements: max(maximumBatchOperations, 256))
    }

    /// Decoding bounds for control messages (receipts, rosters, greetings, enrollment and proofs).
    public var controlJSON: CanonicalJSONLimits {
        CanonicalJSONLimits(maximumBytes: maximumBatchBytes, maximumDepth: maximumDepth, maximumArrayElements: 1024)
    }

    /// Decoding bounds for one pairing frame.
    public var pairingFrameJSON: CanonicalJSONLimits {
        CanonicalJSONLimits(maximumBytes: maximumPairingFrameBytes, maximumDepth: 4, maximumArrayElements: 8)
    }

    /// Decoding bounds for the object inside owner text.
    public var ownerTextJSON: CanonicalJSONLimits {
        CanonicalJSONLimits(maximumBytes: maximumOwnerTextBytes, maximumDepth: 4, maximumArrayElements: 8)
    }
}
