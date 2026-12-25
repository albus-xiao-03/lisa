// Typed protocol failures with stable machine codes and their HTTP classes (R2 plan §3.2, §5.1).

import Foundation

/// A stable machine reason. Every refusal carries one; texts never include secrets or owner content.
public enum ProtocolErrorCode: String, Hashable, Sendable, CaseIterable, Codable {
    // Encoding.
    case malformedJSON = "malformed_json"
    case malformedBase64 = "malformed_base64"
    case unknownField = "unknown_field"
    case missingField = "missing_field"
    case wrongType = "wrong_type"
    case invalidValue = "invalid_value"
    case limitExceeded = "limit_exceeded"
    // Versions and features.
    case unsupportedProtocol = "unsupported_protocol"
    case unsupportedSchema = "unsupported_schema"
    case unsupportedFeature = "unsupported_feature"
    case downgradeRefused = "downgrade_refused"
    // Keys, signatures and digests.
    case invalidKey = "invalid_key"
    case invalidSignature = "invalid_signature"
    case unknownKey = "unknown_key"
    case digestMismatch = "digest_mismatch"
    case checksumMismatch = "checksum_mismatch"
    // Bindings, time and trust.
    case datasetMismatch = "dataset_mismatch"
    case epochMismatch = "epoch_mismatch"
    case bindingMismatch = "binding_mismatch"
    case expired = "expired"
    case notYetValid = "not_yet_valid"
    case replayed = "replayed"
    case rollback = "rollback"
    case divergentVersion = "divergent_version"
    case revoked = "revoked"
    case staleTrust = "stale_trust"
    case notAMember = "not_a_member"
    case unauthenticated = "unauthenticated"
    case forbidden = "forbidden"
    // Identity reuse and ordering.
    case identityConflict = "identity_conflict"
    case dependencyMissing = "dependency_missing"
    case conflict = "conflict"
    // Enrollment.
    /// Core consumed the enrollment request but no longer holds the signed result: its retention ended (plan §4.4).
    case enrollmentResponsePurged = "enrollment_response_purged"
    // Capacity and availability.
    case throttled = "throttled"
    case insufficientStorage = "insufficient_storage"
    case temporarilyUnavailable = "temporarily_unavailable"

    /// The HTTP status a Core response uses for this reason (plan §5.1).
    public var httpStatus: Int {
        switch self {
        case .malformedJSON, .malformedBase64, .unknownField, .missingField, .wrongType, .invalidValue,
            .invalidKey, .invalidSignature, .digestMismatch, .checksumMismatch:
            400
        case .unauthenticated, .unknownKey: 401
        case .forbidden, .revoked, .notAMember, .expired, .notYetValid, .replayed: 403
        case .datasetMismatch, .epochMismatch, .bindingMismatch, .rollback, .divergentVersion, .staleTrust,
            .identityConflict, .dependencyMissing, .conflict:
            409
        case .enrollmentResponsePurged: 410
        case .limitExceeded: 413
        case .unsupportedProtocol, .unsupportedSchema, .unsupportedFeature, .downgradeRefused: 426
        case .throttled: 429
        case .insufficientStorage: 507
        case .temporarilyUnavailable: 503
        }
    }
}

/// A refusal: a machine code, where it applies, and a safe explanation.
public struct ProtocolError: Error, Hashable, Sendable, CustomStringConvertible {
    public let code: ProtocolErrorCode
    /// A dotted field path or message name, when the refusal concerns one.
    public let location: String?
    public let detail: String

    public init(_ code: ProtocolErrorCode, at location: String? = nil, _ detail: String) {
        self.code = code
        self.location = location
        self.detail = detail
    }

    public var description: String {
        if let location { return "\(code.rawValue) at \(location): \(detail)" }
        return "\(code.rawValue): \(detail)"
    }

    /// Maps a codec failure to a protocol refusal.
    public static func from(_ error: CanonicalJSONError, at location: String? = nil) -> ProtocolError {
        switch error {
        case .tooLarge, .depthExceeded, .stringTooLong, .tooManyElements, .tooManyFields:
            ProtocolError(.limitExceeded, at: location, error.description)
        default:
            ProtocolError(.malformedJSON, at: location, error.description)
        }
    }
}
