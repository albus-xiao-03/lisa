// Protocol and schema versions, separately negotiated features, and the downgrade rule (R2 plan §3.2, §5.1).

import Foundation

/// The versions this build speaks.
public enum ProtocolVersions {
    /// Wire protocol 2. Version 1 is the frozen legacy HTTP API, which never negotiates into protocol 2.
    public static let protocolVersion: Int64 = 2
    /// Operation schema 1.
    public static let operationSchema: Int64 = 1
    /// The lowest protocol this build accepts. There is no fallback below it.
    public static let minimumProtocol: Int64 = 2
}

/// A named optional capability. Features are negotiated separately from versions; a feature that either side marks
/// required and the other lacks fails closed.
public struct ProtocolFeature: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let name: String

    public init(_ name: String) throws {
        let bytes = Array(name.utf8)
        guard (1...64).contains(bytes.count),
            bytes.allSatisfy({ ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2E || $0 == 0x5F })
        else { throw ProtocolError(.invalidValue, at: "feature", "a feature name is lower-case ASCII") }
        self.name = name
    }

    init(fixed name: String) {
        self.name = name
    }

    public var description: String { name }

    public static func < (lhs: ProtocolFeature, rhs: ProtocolFeature) -> Bool { lhs.name < rhs.name }

    public static let operations = ProtocolFeature(fixed: "operations.1")
    public static let receipts = ProtocolFeature(fixed: "receipts.1")
    public static let changes = ProtocolFeature(fixed: "changes.1")
    public static let snapshots = ProtocolFeature(fixed: "snapshots.1")
    public static let artifacts = ProtocolFeature(fixed: "artifacts.1")
    public static let finalNonApplication = ProtocolFeature(fixed: "final_non_application.1")
    public static let trustRefresh = ProtocolFeature(fixed: "trust_refresh.1")
    public static let relay = ProtocolFeature(fixed: "relay.1")
    public static let assignments = ProtocolFeature(fixed: "assignments.1")

    /// Every feature protocol 2 defines. Defining a feature is not serving it: an endpoint advertises only the
    /// features whose subsystems it actually runs, through ``FeatureOffer/local(supported:required:)``.
    public static let defined: Set<ProtocolFeature> = [
        .operations, .receipts, .changes, .snapshots, .artifacts, .finalNonApplication, .trustRefresh, .relay,
        .assignments,
    ]
}

/// What one side offers.
public struct FeatureOffer: Hashable, Sendable {
    public let protocolVersion: Int64
    public let operationSchemas: [Int64]
    public let supported: Set<ProtocolFeature>
    public let required: Set<ProtocolFeature>

    public init(
        protocolVersion: Int64, operationSchemas: [Int64], supported: Set<ProtocolFeature>,
        required: Set<ProtocolFeature>
    ) {
        self.protocolVersion = protocolVersion
        self.operationSchemas = operationSchemas
        self.supported = supported.union(required)
        self.required = required
    }

    /// This endpoint's offer of this build's protocol and operation schema. It advertises exactly `supported` and
    /// `required`, which the caller derives from the subsystems it runs; a feature that protocol 2 does not define is
    /// refused, so an endpoint can never claim a capability this build has no name for.
    public static func local(supported: Set<ProtocolFeature>, required: Set<ProtocolFeature>) throws -> FeatureOffer {
        if let undefined = supported.union(required).subtracting(ProtocolFeature.defined).min() {
            throw ProtocolError(
                .unsupportedFeature, at: "features", "feature \(undefined) is not defined by protocol 2")
        }
        return FeatureOffer(
            protocolVersion: ProtocolVersions.protocolVersion, operationSchemas: [ProtocolVersions.operationSchema],
            supported: supported, required: required)
    }
}

/// The agreed session parameters.
public struct NegotiatedSession: Hashable, Sendable {
    public let protocolVersion: Int64
    public let operationSchema: Int64
    public let features: Set<ProtocolFeature>
}

/// Version and feature negotiation. There is no downgrade: a lower protocol, a missing schema or an unsupported
/// required feature ends negotiation with a typed refusal, and callers must not retry in a loop.
public enum Negotiation {
    public static func negotiate(local: FeatureOffer, remote: FeatureOffer) throws -> NegotiatedSession {
        guard remote.protocolVersion >= ProtocolVersions.minimumProtocol else {
            throw ProtocolError(
                .downgradeRefused, at: "protocol", "protocol \(remote.protocolVersion) is below the minimum")
        }
        guard remote.protocolVersion == local.protocolVersion else {
            throw ProtocolError(.unsupportedProtocol, at: "protocol", "protocol \(remote.protocolVersion)")
        }
        guard let schema = Set(local.operationSchemas).intersection(remote.operationSchemas).max() else {
            throw ProtocolError(.unsupportedSchema, at: "schema", "no common operation schema")
        }
        if let missing = remote.required.subtracting(local.supported).min() {
            throw ProtocolError(.unsupportedFeature, at: "features", "required feature \(missing) is not supported")
        }
        if let missing = local.required.subtracting(remote.supported).min() {
            throw ProtocolError(.unsupportedFeature, at: "features", "the peer lacks required feature \(missing)")
        }
        return NegotiatedSession(
            protocolVersion: local.protocolVersion, operationSchema: schema,
            features: local.supported.intersection(remote.supported))
    }
}
