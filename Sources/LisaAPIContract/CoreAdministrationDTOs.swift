// The owner's administration of Lisa Core (R2 plan §5.1, §4.5, §4.2, §4.3, §4.4): Core's status, its enrolled devices
// and their revocation, the single-use invitations that devices enroll with, the devices that members introduce with
// the owner's decision on those that wait for it, and the delegation that lets a member's introductions enroll without
// that decision. Only the host's owner listener serves these routes, to the local owner; devices never reach them.
// Errors are `APIErrorBody` documents, as on every other owner route. Every answer names Core's dataset, and the
// network server adds the generation of the listener that answered.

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

    /// `GET`: `CoreInvitationsDTO`. `POST` with a `CoreInvitationRequestDTO` body of at most
    /// `maximumInvitationRequestBytes`: creates an invitation and answers `CoreInvitationCreatedDTO`, the only answer
    /// that ever carries its owner text.
    public static let invitations = "/admin/core/invitations"
    /// The largest body `POST /admin/core/invitations` accepts.
    public static let maximumInvitationRequestBytes = 1024

    /// `POST`, without a body: revokes `installation` and answers `CoreRevocationDTO`.
    public static func revocation(of installation: String) -> String {
        "\(devices)/\(installation)/revoke"
    }

    /// `POST`, without a body: cancels the invitation `enrollment` and answers `CoreInvitationCancellationDTO`.
    public static func cancellation(of enrollment: String) -> String {
        "\(invitations)/\(enrollment)/cancel"
    }

    /// `GET`: `CoreIntroductionsDTO`.
    public static let introductions = "/admin/core/introductions"
    /// The largest body that a decision on an introduction or a delegation request may have.
    public static let maximumDecisionRequestBytes = 1024

    /// `POST` with a `CoreIntroductionDecisionDTO` body: approves the introduction that the installation `presenter`
    /// signed for the pairing session `session`, so that its device enrolls, and answers `CoreIntroductionDecidedDTO`.
    public static func approval(presenter: String, session: String) -> String {
        "\(introductions)/\(presenter)/\(session)/approve"
    }

    /// `POST` with a `CoreIntroductionDecisionDTO` body: rejects the introduction, as ``approval(presenter:session:)``
    /// names it, and answers `CoreIntroductionDecidedDTO`.
    public static func rejection(presenter: String, session: String) -> String {
        "\(introductions)/\(presenter)/\(session)/reject"
    }

    /// `POST` with a `CoreDelegationRequestDTO` body: grants or withdraws the delegation of `installation` to
    /// introduce devices, and answers `CoreDelegationDTO`.
    public static func delegation(of installation: String) -> String {
        "\(devices)/\(installation)/delegation"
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
    /// Active installations Core has not authenticated since their enrollment, which the owner reviews with
    /// `GET /admin/core/devices`; nil from a host that does not count them.
    public var neverSeenDevices: Int?
    public var decidedOperations: Int
    /// Operations Core holds but has not decided, such as those waiting for a dependency.
    public var waitingOperations: Int
    public var securityEvents: Int
    public var admissionOpen: Bool
    public var coverageComplete: Bool
    /// Introduced devices that wait for the owner's approval, which the owner reviews with
    /// `GET /admin/core/introductions`; nil from a host that does not count them.
    public var waitingIntroductions: Int?
    /// The restore that holds Core for review, or nil when none does.
    public var recovery: CoreRecoveryDTO?
    /// Core's evidence journal, or nil when Core keeps none and none is configured, or from a host that does not
    /// report it.
    public var journal: CoreJournalDTO?
    /// Whether a device's evidence after the release of a restore showed history that Core's ledger lacks or
    /// contradicts: Core is contained, admission stays closed and no device credential is replaced. Nil from a host
    /// that does not report it.
    public var contained: Bool?

    public init(
        dataset: String, epoch: String, position: Int64, epochStart: Int64, compactedThrough: Int64,
        headConfirmation: Int64, rosterVersion: Int64, signerKeyID: String, origin: String, tlsPins: [String],
        activeDevices: Int, revokedDevices: Int, decidedOperations: Int, waitingOperations: Int, securityEvents: Int,
        admissionOpen: Bool, coverageComplete: Bool, neverSeenDevices: Int? = nil, waitingIntroductions: Int? = nil,
        recovery: CoreRecoveryDTO? = nil, journal: CoreJournalDTO? = nil, contained: Bool? = nil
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
        self.neverSeenDevices = neverSeenDevices
        self.decidedOperations = decidedOperations
        self.waitingOperations = waitingOperations
        self.securityEvents = securityEvents
        self.admissionOpen = admissionOpen
        self.coverageComplete = coverageComplete
        self.waitingIntroductions = waitingIntroductions
        self.recovery = recovery
        self.journal = journal
        self.contained = contained
    }
}

/// Core's evidence journal (R2 plan §6): where it lies, the last entry the ledger published there and the cut that
/// entry carries, which is the journal's last verified cut.
public struct CoreJournalDTO: Codable, Hashable, Sendable {
    /// The configured directory, or nil when none is configured.
    public var directory: String?
    /// Whether the directory lies on another volume than the data directory, or nil when that is unknown.
    public var separateVolume: Bool?
    /// The journal the ledger keeps, or nil when it keeps none yet.
    public var journal: String?
    /// The last entry the ledger published there, 0 before its first.
    public var sequence: Int64
    /// The change-log position of that entry's cut: the journal's last verified cut. Whatever Core committed after it
    /// is the journal's unknown tail.
    public var cutPosition: Int64?
    /// When the ledger last recorded the journal.
    public var recordedAt: Date?
    /// The journal this one replaced, when the owner started this one in its place.
    public var replaces: String?
    /// Why the journal cannot be appended to, or why Core would not start with it, or nil.
    public var problem: String?

    public init(
        directory: String?, separateVolume: Bool?, journal: String?, sequence: Int64, cutPosition: Int64?,
        recordedAt: Date?, replaces: String?, problem: String?
    ) {
        self.directory = directory
        self.separateVolume = separateVolume
        self.journal = journal
        self.sequence = sequence
        self.cutPosition = cutPosition
        self.recordedAt = recordedAt
        self.replaces = replaces
        self.problem = problem
    }
}

/// A restore that holds Core for review (R2 plan §6). Until the review releases every held scope, Core publishes
/// nothing, serves devices only to take their evidence and admits none; the restore retired every device credential
/// the backup carried.
public struct CoreRecoveryDTO: Codable, Hashable, Sendable {
    public var restore: String
    /// The digest of the backup manifest the restore verified (unpadded base64url).
    public var manifestDigest: String
    /// The backup's cut: its epoch, its change-log head and its roster version, and when it was taken.
    public var sourceEpoch: String
    public var sourcePosition: Int64
    public var sourceRosterVersion: Int64
    public var sourceCreatedAt: Date
    /// The key ID of the Core signing key that signed the backup, and of the key that vouched for it.
    public var signerKeyID: String
    public var anchorKeyID: String
    /// The fresh recovery epoch the restore reserved; Core publishes in it only once a review confirms it.
    public var reservedEpoch: String
    public var restoredAt: Date
    /// The coverage scopes still held: `identity`, `content` and `submission`.
    public var heldScopes: [String]
    /// Whether a re-anchor run holds Core rather than a restore (R2 plan §6 "Lost signer"): its cut is Core's own head
    /// when the run held it, `manifestDigest` is the digest of the run's record, `signerKeyID` is the lost key and
    /// `anchorKeyID` the key that replaces it. Nil from a host that does not report it.
    public var reanchorRun: Bool?

    public init(
        restore: String, manifestDigest: String, sourceEpoch: String, sourcePosition: Int64,
        sourceRosterVersion: Int64, sourceCreatedAt: Date, signerKeyID: String, anchorKeyID: String,
        reservedEpoch: String, restoredAt: Date, heldScopes: [String], reanchorRun: Bool? = nil
    ) {
        self.restore = restore
        self.manifestDigest = manifestDigest
        self.sourceEpoch = sourceEpoch
        self.sourcePosition = sourcePosition
        self.sourceRosterVersion = sourceRosterVersion
        self.sourceCreatedAt = sourceCreatedAt
        self.signerKeyID = signerKeyID
        self.anchorKeyID = anchorKeyID
        self.reservedEpoch = reservedEpoch
        self.restoredAt = restoredAt
        self.heldScopes = heldScopes
        self.reanchorRun = reanchorRun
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
    /// What the owner granted the installation beyond ordinary membership: `introduce` while it holds the delegation
    /// to introduce devices (`CoreDelegationDTO.capability`).
    public var capabilities: [String]
    /// The position through which the installation last reported installing Core's history in the current epoch.
    public var checkpoint: Int64?
    /// When Core recorded that report.
    public var checkpointReportedAt: Date?
    /// When Core registered the installation's device credential, at its enrollment; nil for an installation without
    /// one, or from a host that does not report it.
    public var enrolledAt: Date?
    /// When Core first authenticated the installation on its listener for devices; nil when it never has, or from a
    /// host that does not report it. An active installation never seen since its enrollment is one for the owner to
    /// review: if it is not the owner's device, revoke it.
    public var firstSeenAt: Date?

    public init(
        installation: String, device: String, deviceClass: CoreDeviceClassValue, name: String,
        status: CoreDeviceStatusValue, revokedAt: Int64?, signingKeyIDs: [String], transportLeaves: Int,
        capabilities: [String], checkpoint: Int64?, checkpointReportedAt: Date?, enrolledAt: Date? = nil,
        firstSeenAt: Date? = nil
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
        self.enrolledAt = enrolledAt
        self.firstSeenAt = firstSeenAt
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

/// The state of an owner invitation, named as Core's enrollment status names it.
public enum CoreInvitationStateValue: String, Codable, Hashable, Sendable, CaseIterable {
    /// No device enrolled with it yet, and one can until it expires.
    case open
    /// A device enrolled with it, and Core still holds the signed result for the device's retry.
    case committed
    /// A device enrolled with it, and the signed result's retention has ended.
    case purged
    /// The owner or the candidate cancelled it before a device enrolled.
    case cancelled
    /// It expired before a device enrolled.
    case expired
    /// Too many failed attempts invalidated it.
    case invalidated
}

/// `POST /admin/core/invitations`: the one device an invitation is for.
public struct CoreInvitationRequestDTO: Codable, Hashable, Sendable {
    /// The device's name: 1–64 bytes of UTF-8 without control characters or line breaks. The device enrolls under
    /// exactly this name.
    public var name: String
    public var deviceClass: CoreDeviceClassValue

    public init(name: String, deviceClass: CoreDeviceClassValue) {
        self.name = name
        self.deviceClass = deviceClass
    }

    /// Why `name` cannot name an invited device, or nil when it can. Every listing shows the name on one line, so it
    /// may hold no control character and no line break; the protocol bounds it to 1–64 bytes of UTF-8.
    public static func nameProblem(_ name: String) -> String? {
        guard !name.isEmpty, name.utf8.count <= 64 else { return "a device name is 1–64 bytes of UTF-8" }
        let breaking: Set<Unicode.GeneralCategory> = [.control, .lineSeparator, .paragraphSeparator]
        guard !name.unicodeScalars.contains(where: { breaking.contains($0.properties.generalCategory) }) else {
            return "a device name has no control characters or line breaks"
        }
        return nil
    }
}

/// One owner invitation. It never carries the invitation's token.
public struct CoreInvitationDTO: Codable, Hashable, Sendable {
    /// The invitation's enrollment ID: 22 base64url characters.
    public var enrollment: String
    public var name: String
    public var deviceClass: CoreDeviceClassValue
    /// The state when Core answered: an open invitation past its expiry reads `expired`.
    public var state: CoreInvitationStateValue
    public var createdAt: Date
    public var expiresAt: Date
    /// Failed attempts so far; the fifth invalidates the invitation.
    public var failures: Int
    /// For an invitation a device enrolled with: the installation and device it enrolled, and when.
    public var installation: String?
    public var device: String?
    public var enrolledAt: Date?

    public init(
        enrollment: String, name: String, deviceClass: CoreDeviceClassValue, state: CoreInvitationStateValue,
        createdAt: Date, expiresAt: Date, failures: Int, installation: String?, device: String?, enrolledAt: Date?
    ) {
        self.enrollment = enrollment
        self.name = name
        self.deviceClass = deviceClass
        self.state = state
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.failures = failures
        self.installation = installation
        self.device = device
        self.enrolledAt = enrolledAt
    }
}

/// `POST /admin/core/invitations`: the new invitation and its owner text. Core keeps only a hash of the invitation's
/// token, so this is the only answer that ever carries the text: give it to the device once, and nothing can show it
/// again.
public struct CoreInvitationCreatedDTO: Codable, Hashable, Sendable {
    public var dataset: String
    public var invitation: CoreInvitationDTO
    /// The `lisa-pair:4:` text the device enrolls with. It holds the invitation's single-use token, so it belongs
    /// only on the owner's screen and the device, never in a log, a ticket or a chat.
    public var ownerText: String

    public init(dataset: String, invitation: CoreInvitationDTO, ownerText: String) {
        self.dataset = dataset
        self.invitation = invitation
        self.ownerText = ownerText
    }
}

/// `GET /admin/core/invitations`: every invitation, newest first.
public struct CoreInvitationsDTO: Codable, Hashable, Sendable {
    public var dataset: String
    public var invitations: [CoreInvitationDTO]

    public init(dataset: String, invitations: [CoreInvitationDTO]) {
        self.dataset = dataset
        self.invitations = invitations
    }
}

/// `POST /admin/core/invitations/{enrollment}/cancel`. Cancelling closes an open invitation for good; an invitation
/// that is no longer open stays as it was. One a device enrolled with keeps its device, which only a revocation
/// removes.
public struct CoreInvitationCancellationDTO: Codable, Hashable, Sendable {
    public var dataset: String
    /// The invitation as it stands after the request.
    public var invitation: CoreInvitationDTO
    /// Whether the invitation was no longer open, so that this request changed nothing.
    public var alreadyClosed: Bool

    public init(dataset: String, invitation: CoreInvitationDTO, alreadyClosed: Bool) {
        self.dataset = dataset
        self.invitation = invitation
        self.alreadyClosed = alreadyClosed
    }
}

/// The state of an introduction: a device that an enrolled member, its presenter, introduced through pairing. The
/// states are named as Core's enrollment status names them.
public enum CoreIntroductionStateValue: String, Codable, Hashable, Sendable, CaseIterable {
    /// Every submission so far failed one of Core's checks, and another may pass until the introduction expires.
    case open
    /// Core holds the device's exact request, which waits for the owner to approve or reject it until the
    /// introduction expires.
    case waitingForOwnerApproval
    /// The device enrolled with it, and Core still holds the signed result for the device's retry.
    case committed
    /// The device enrolled with it, and the signed result's retention has ended.
    case purged
    /// The owner rejected it.
    case rejected
    /// The device or the presenter cancelled it before the device enrolled.
    case cancelled
    /// It expired before the device enrolled.
    case expired
    /// It can never enroll a device: five failed submissions, the presenter's revocation, or a check that failed when
    /// the owner approved it.
    case invalidated
}

/// What the owner reviews of an introduction that waits for approval. A decision names the pending version and the
/// request's digest, so that it applies only to the exact request reviewed.
public struct CoreIntroductionReviewDTO: Codable, Hashable, Sendable {
    /// The version of Core's pending record, which a decision names.
    public var pendingVersion: Int64
    /// The eight digits that both pairing screens showed.
    public var comparisonCode: String
    /// The installation the device enrolls as when the owner approves it.
    public var installation: String
    /// The key ID (64 hexadecimal digits) of the device's signing key.
    public var signingKeyID: String
    /// When the presenter confirmed the introduction, by the presenter's clock.
    public var confirmedAt: Date
    /// The delegation policy version the introduction claimed, or nil when its presenter asked for the owner's
    /// approval. An introduction that claims a version waits because its presenter did not hold the delegation under
    /// Core's current policy when Core received it.
    public var delegationPolicy: Int64?

    public init(
        pendingVersion: Int64, comparisonCode: String, installation: String, signingKeyID: String, confirmedAt: Date,
        delegationPolicy: Int64?
    ) {
        self.pendingVersion = pendingVersion
        self.comparisonCode = comparisonCode
        self.installation = installation
        self.signingKeyID = signingKeyID
        self.confirmedAt = confirmedAt
        self.delegationPolicy = delegationPolicy
    }
}

/// One introduction, named by its presenter and its pairing session.
public struct CoreIntroductionDTO: Codable, Hashable, Sendable {
    /// The installation that introduced the device.
    public var presenter: String
    /// The presenter's name in the current roster.
    public var presenterName: String?
    /// The pairing session (22 base64url characters): with the presenter, the introduction's identity.
    public var session: String
    /// The state when Core answered: an introduction open or waiting past its expiry reads `expired`.
    public var state: CoreIntroductionStateValue
    /// The device's name and class; nil for an introduction its presenter withdrew before Core received it.
    public var name: String?
    public var deviceClass: CoreDeviceClassValue?
    public var createdAt: Date
    /// The introduction's own expiry, after which no device enrolls with it; for an introduction its presenter withdrew
    /// before Core received it, the time of the withdrawal.
    public var expiresAt: Date
    /// Failed submissions so far; the fifth invalidates the introduction.
    public var failures: Int
    /// The digest (43 base64url characters) of the request that Core holds or consumed, which a decision names.
    public var requestDigest: String?
    /// Whether Core enrolled the device at once under its presenter's delegation, without the owner's approval.
    public var delegated: Bool
    /// For an introduction a device enrolled with: the installation and device it enrolled, and when.
    public var installation: String?
    public var device: String?
    public var enrolledAt: Date?
    /// When the introduction reached its final state.
    public var closedAt: Date?
    /// While the introduction waits for the owner: what the owner reviews before deciding.
    public var review: CoreIntroductionReviewDTO?

    public init(
        presenter: String, presenterName: String?, session: String, state: CoreIntroductionStateValue, name: String?,
        deviceClass: CoreDeviceClassValue?, createdAt: Date, expiresAt: Date, failures: Int, requestDigest: String?,
        delegated: Bool, installation: String?, device: String?, enrolledAt: Date?, closedAt: Date?,
        review: CoreIntroductionReviewDTO?
    ) {
        self.presenter = presenter
        self.presenterName = presenterName
        self.session = session
        self.state = state
        self.name = name
        self.deviceClass = deviceClass
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.failures = failures
        self.requestDigest = requestDigest
        self.delegated = delegated
        self.installation = installation
        self.device = device
        self.enrolledAt = enrolledAt
        self.closedAt = closedAt
        self.review = review
    }
}

/// `GET /admin/core/introductions`: every introduction, newest first.
public struct CoreIntroductionsDTO: Codable, Hashable, Sendable {
    public var dataset: String
    public var introductions: [CoreIntroductionDTO]

    public init(dataset: String, introductions: [CoreIntroductionDTO]) {
        self.dataset = dataset
        self.introductions = introductions
    }
}

/// `POST /admin/core/introductions/{presenter}/{session}/approve` or `…/reject`: the exact waiting request the owner
/// reviewed. Core refuses the decision as a conflict when the introduction no longer waits, or holds another version
/// or request.
public struct CoreIntroductionDecisionDTO: Codable, Hashable, Sendable {
    public var pendingVersion: Int64
    /// The request's digest: 43 base64url characters.
    public var requestDigest: String

    public init(pendingVersion: Int64, requestDigest: String) {
        self.pendingVersion = pendingVersion
        self.requestDigest = requestDigest
    }
}

/// The answer to a decision: the introduction as it stands after it. After an approval its device is enrolled.
public struct CoreIntroductionDecidedDTO: Codable, Hashable, Sendable {
    public var dataset: String
    public var introduction: CoreIntroductionDTO

    public init(dataset: String, introduction: CoreIntroductionDTO) {
        self.dataset = dataset
        self.introduction = introduction
    }
}

/// `POST /admin/core/devices/{installation}/delegation`.
public struct CoreDelegationRequestDTO: Codable, Hashable, Sendable {
    /// Whether the installation may introduce devices that enroll without the owner's separate approval.
    public var introduce: Bool

    public init(introduce: Bool) {
        self.introduce = introduce
    }
}

/// The answer to a delegation request. Each change advances Core's delegation policy and publishes a roster, so that
/// an introduction signed before it waits for the owner. Only an active installation can be granted the delegation;
/// a revocation removes it.
public struct CoreDelegationDTO: Codable, Hashable, Sendable {
    /// The capability a delegated installation holds in the roster and in `CoreDeviceDTO.capabilities`.
    public static let capability = "introduce"

    public var dataset: String
    public var installation: String
    /// Whether the installation holds the delegation after the request.
    public var introduce: Bool
    /// Whether the request changed anything.
    public var changed: Bool
    /// The roster version when Core answered: the one that publishes a change.
    public var rosterVersion: Int64

    public init(dataset: String, installation: String, introduce: Bool, changed: Bool, rosterVersion: Int64) {
        self.dataset = dataset
        self.installation = installation
        self.introduce = introduce
        self.changed = changed
        self.rosterVersion = rosterVersion
    }
}
