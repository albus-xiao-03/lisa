// The owner's administration of Lisa Core (R2 plan §5.1, §4.5): Core's status, its enrolled devices and their
// revocation. Only the host's owner listener serves these routes, to the local owner; devices never reach them. Errors
// are `APIErrorBody` documents, as on every other owner route. Every answer names Core's dataset, and the network
// server adds the generation of the listener that answered.

import Foundation

/// The owner's Core administration routes.
public enum CoreAdministrationRoutes {
    /// The prefix of every administration path.
    public static let prefix = "/admin/core"
    /// `GET`: `CoreStatusDTO`.
    public static let status = "/admin/core/status"
    /// `GET`: `CoreDevicesDTO`.
    public static let devices = "/admin/core/devices"
    /// The response header naming the generation of the owner listener that answered. Each start of the network
    /// server has a new random generation, which it also writes to the owner endpoint file.
    public static let generationHeader = "Lisa-Listener-Generation"

    /// `POST`, without a body: revokes `installation` and answers `CoreRevocationDTO`.
    public static func revocation(of installation: String) -> String {
        "\(devices)/\(installation)/revoke"
    }

    /// Whether `path` is the prefix or a path under it.
    public static func serves(_ path: String) -> Bool {
        path == prefix || path.hasPrefix(prefix + "/")
    }
}

/// The kind of device an installation runs on, as the roster records it.
public enum CoreDeviceClassValue: String, Codable, Hashable, Sendable, CaseIterable {
    case mac
    case iphone
    case ipad
}

/// Whether an installation may still act for the owner.
public enum CoreDeviceStatusValue: String, Codable, Hashable, Sendable, CaseIterable {
    case active
    case revoked
}

/// `GET /admin/core/status`: what Core holds and what it publishes to devices. It carries no owner content.
public struct CoreStatusDTO: Codable, Hashable, Sendable {
    public var dataset: String
    public var epoch: String
    /// The change-log head: the last position Core reserved.
    public var position: Int64
    /// The first position of the current recovery epoch.
    public var epochStart: Int64
    /// The position through which incremental history has expired; devices behind it need a snapshot.
    public var compactedThrough: Int64
    public var headConfirmation: Int64
    public var rosterVersion: Int64
    /// The key ID (64 hexadecimal digits) of Core's current signing key.
    public var signerKeyID: String
    /// The HTTPS origin devices reach Core at.
    public var origin: String
    /// The base64 SHA-256 digests of the TLS keys devices may pin, the current key first.
    public var tlsPins: [String]
    public var activeDevices: Int
    public var revokedDevices: Int
    public var decidedOperations: Int
    /// Operations Core holds but has not decided, such as those waiting for a dependency.
    public var waitingOperations: Int
    public var securityEvents: Int
    public var admissionOpen: Bool
    public var coverageComplete: Bool

    public init(
        dataset: String, epoch: String, position: Int64, epochStart: Int64, compactedThrough: Int64,
        headConfirmation: Int64, rosterVersion: Int64, signerKeyID: String, origin: String, tlsPins: [String],
        activeDevices: Int, revokedDevices: Int, decidedOperations: Int, waitingOperations: Int, securityEvents: Int,
        admissionOpen: Bool, coverageComplete: Bool
    ) {
        self.dataset = dataset
        self.epoch = epoch
        self.position = position
        self.epochStart = epochStart
        self.compactedThrough = compactedThrough
        self.headConfirmation = headConfirmation
        self.rosterVersion = rosterVersion
        self.signerKeyID = signerKeyID
        self.origin = origin
        self.tlsPins = tlsPins
        self.activeDevices = activeDevices
        self.revokedDevices = revokedDevices
        self.decidedOperations = decidedOperations
        self.waitingOperations = waitingOperations
        self.securityEvents = securityEvents
        self.admissionOpen = admissionOpen
        self.coverageComplete = coverageComplete
    }
}

/// One enrolled installation of the roster, active or revoked.
public struct CoreDeviceDTO: Codable, Hashable, Sendable {
    public var installation: String
    public var device: String
    public var deviceClass: CoreDeviceClassValue
    public var name: String
    public var status: CoreDeviceStatusValue
    /// The position from which a revoked installation's authority ends.
    public var revokedAt: Int64?
    /// The key IDs of the installation's signing keys, oldest first.
    public var signingKeyIDs: [String]
    /// How many TLS client leaves the installation may present.
    public var transportLeaves: Int
    public var capabilities: [String]
    /// The position through which the installation last reported installing Core's history in the current epoch.
    public var checkpoint: Int64?
    /// When Core recorded that report.
    public var checkpointReportedAt: Date?

    public init(
        installation: String, device: String, deviceClass: CoreDeviceClassValue, name: String,
        status: CoreDeviceStatusValue, revokedAt: Int64?, signingKeyIDs: [String], transportLeaves: Int,
        capabilities: [String], checkpoint: Int64?, checkpointReportedAt: Date?
    ) {
        self.installation = installation
        self.device = device
        self.deviceClass = deviceClass
        self.name = name
        self.status = status
        self.revokedAt = revokedAt
        self.signingKeyIDs = signingKeyIDs
        self.transportLeaves = transportLeaves
        self.capabilities = capabilities
        self.checkpoint = checkpoint
        self.checkpointReportedAt = checkpointReportedAt
    }
}

/// `GET /admin/core/devices`: the current roster's installations with Core's head, so lag can be read.
public struct CoreDevicesDTO: Codable, Hashable, Sendable {
    public var dataset: String
    /// Core's change-log head when the list was read.
    public var position: Int64
    public var rosterVersion: Int64
    public var devices: [CoreDeviceDTO]

    public init(dataset: String, position: Int64, rosterVersion: Int64, devices: [CoreDeviceDTO]) {
        self.dataset = dataset
        self.position = position
        self.rosterVersion = rosterVersion
        self.devices = devices
    }
}

/// `POST /admin/core/devices/{installation}/revoke`. Revoking is permanent: the installation can never act again,
/// and the device must enroll anew with a new identity.
public struct CoreRevocationDTO: Codable, Hashable, Sendable {
    public var dataset: String
    public var installation: String
    /// The position from which the installation's authority ends. Decisions before it stand.
    public var revokedAt: Int64
    /// The roster version that publishes the revocation.
    public var rosterVersion: Int64
    /// Whether the installation was already revoked, so that this request changed nothing.
    public var alreadyRevoked: Bool
    /// Why Core's agenda could not yet take in the decisions the revocation released, or nil when it did. The
    /// revocation stands either way, and the next runtime cycle tries again.
    public var agendaProblem: String?

    public init(
        dataset: String, installation: String, revokedAt: Int64, rosterVersion: Int64, alreadyRevoked: Bool,
        agendaProblem: String?
    ) {
        self.dataset = dataset
        self.installation = installation
        self.revokedAt = revokedAt
        self.rosterVersion = rosterVersion
        self.alreadyRevoked = alreadyRevoked
        self.agendaProblem = agendaProblem
    }
}
