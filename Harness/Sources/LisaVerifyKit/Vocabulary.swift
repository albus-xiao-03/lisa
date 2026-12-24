// The owner harness's result vocabulary (R2-GOV-04, R2 plan §10 and §13 "Evidence and completion states").

import Foundation

/// The only statuses a result may carry (R2-GOV-04).
public enum ResultStatus: String, Codable, CaseIterable, Hashable, Sendable {
    /// Executed successfully, with evidence.
    case pass = "PASS"
    /// Executed and failed.
    case fail = "FAIL"
    /// A required platform, runtime, hardware or tool is unavailable.
    case notRunEnvironment = "NOT_RUN_ENVIRONMENT"
    /// Live verification needs credentials or authorized account access.
    case notRunCredentials = "NOT_RUN_CREDENTIALS"
    /// A required operation lacks authorization.
    case blockedPermission = "BLOCKED_PERMISSION"
    /// Explicitly excluded by the specification.
    case outOfScope = "OUT_OF_SCOPE"
}

/// Evidence levels. They are distinct kinds of evidence, not a ranking: an aggregate closes only when each
/// constituent reaches its own required level.
public enum EvidenceLevel: String, Codable, CaseIterable, Hashable, Sendable {
    /// Nothing executed.
    case none
    /// Independent clean build and fixture execution of the harness itself.
    case harnessReady = "harness-ready"
    /// The designated controlled assertions passed.
    case fixturePass = "fixture-pass"
    /// A provider acknowledged a request; nothing more.
    case providerAccepted = "provider-accepted"
    /// The owner made the required actual observations.
    case ownerVerified = "owner-verified"
}

/// Fixture mode runs only synthetic inputs against controlled targets and opens no public connection. Live mode acts
/// on owner-selected disposable targets only after consent to the exact action list.
public enum ExecutionMode: String, Codable, CaseIterable, Hashable, Sendable {
    case fixture
    case live
}

/// Who executes a case.
public enum Executor: String, Codable, CaseIterable, Hashable, Sendable {
    /// An automated executor without owner devices or accounts.
    case agent
    /// The owner, on the owner's own devices or accounts.
    case owner
}

/// Harness failures. Messages never contain secrets.
public struct HarnessError: Error, Hashable, Sendable, CustomStringConvertible {
    public enum Kind: String, Hashable, Sendable {
        case usage
        case catalogue
        case selection
        case storage
        case alreadyRunning = "already_running"
        case unknownRun = "unknown_run"
        case consent
        case targetRefused = "target_refused"
        case grantRefused = "grant_refused"
        case faultRefused = "fault_refused"
        case actionNotPlanned = "action_not_planned"
        case retryNeedsAuthorization = "retry_needs_authorization"
        case uncertain
        case notApplied = "not_applied"
        case redactionRefused = "redaction_refused"
        case cleanupRefused = "cleanup_refused"
        case fixtures
    }

    public let kind: Kind
    public let message: String

    public init(_ kind: Kind, _ message: String) {
        self.kind = kind
        self.message = message
    }

    public var description: String { "\(kind.rawValue): \(message)" }
}
