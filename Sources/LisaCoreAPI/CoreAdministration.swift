// The owner's administration of Lisa Core (R2 plan §5.1, §4.5, §4.2, §4.3, §4.4): Core's status, its enrolled devices
// and their revocation, with the review of devices never seen since they enrolled, the single-use invitations that
// devices enroll with, the devices that members introduce, with the owner's decision on those that wait for it, and
// the delegation that lets a member's introductions enroll without that decision. The documents are built from what
// the ledger holds, whether the host's open ledger answers or the owner's command reads a stopped host's database for
// reading only. The routes run on the host's owner listener, after the host has authenticated the local owner; no
// member reaches them. An invitation's owner text appears in the answer that creates it and nowhere else: never in a
// log.

import Foundation
import LisaAPIContract
import LisaCoreLedger
import LisaLogging
import LisaSyncProtocol

/// The administration documents, built from what a ledger holds.
public enum CoreAdministration {
    /// Core's status. `waitingIntroductions` counts the introductions that wait for the owner, when the caller read
    /// them.
    public static func status(
        _ overview: LedgerOverview, waitingIntroductions: Int? = nil, journal: CoreJournalDTO? = nil
    ) -> CoreStatusDTO {
        let status = overview.status
        let seen = firstSeen(overview)
        return CoreStatusDTO(
            dataset: status.dataset.text, epoch: status.epoch.text, position: status.position,
            epochStart: status.epochStart, compactedThrough: status.compactedThrough,
            headConfirmation: status.headConfirmation, rosterVersion: status.rosterVersion,
            signerKeyID: status.signerKeyID.hex, origin: status.origin,
            tlsPins: status.tlsPins.map { $0.base64EncodedString() }, activeDevices: status.activeMembers,
            revokedDevices: status.revokedMembers, decidedOperations: status.decided,
            waitingOperations: status.waiting, securityEvents: status.securityEvents,
            admissionOpen: status.admissionOpen, coverageComplete: status.coverageComplete,
            neverSeenDevices: overview.members.filter { $0.status == .active && seen[$0.installation] == nil }.count,
            waitingIntroductions: waitingIntroductions, recovery: status.recovery.map { Self.recovery($0) },
            journal: journal, contained: status.contained)
    }

    /// The restore, or the re-anchor run, that holds Core for review.
    static func recovery(_ hold: CoreRecoveryHold) -> CoreRecoveryDTO {
        let source = hold.source
        return CoreRecoveryDTO(
            restore: hold.restore.text, manifestDigest: source.manifestDigest.text, sourceEpoch: source.epoch.text,
            sourcePosition: source.position, sourceRosterVersion: source.rosterVersion,
            sourceCreatedAt: date(source.createdMilliseconds), signerKeyID: source.signerKeyID.hex,
            anchorKeyID: source.anchorKeyID.hex, reservedEpoch: hold.reservedEpoch.text,
            restoredAt: date(hold.restoredMilliseconds), heldScopes: hold.heldScopes.map(\.rawValue),
            reanchorRun: hold.isReanchorRun)
    }

    /// The current roster's installations in roster order, each with its latest replication report of the current
    /// epoch, its enrollment and when Core first saw it. A report from an earlier epoch says nothing about the
    /// current history, so it is left out.
    public static func devices(_ overview: LedgerOverview) -> CoreDevicesDTO {
        let status = overview.status
        var reports: [InstallationID: LedgerCheckpoint] = [:]
        for checkpoint in overview.checkpoints where checkpoint.epoch == status.epoch {
            if let held = reports[checkpoint.installation],
                held.reportedMilliseconds >= checkpoint.reportedMilliseconds
            {
                continue
            }
            reports[checkpoint.installation] = checkpoint
        }
        var enrolled: [InstallationID: Int64] = [:]
        for sighting in overview.sightings {
            enrolled[sighting.installation] = sighting.enrolledMilliseconds
        }
        let seen = firstSeen(overview)
        return CoreDevicesDTO(
            dataset: status.dataset.text, position: status.position, rosterVersion: status.rosterVersion,
            devices: overview.members.map { member in
                let report = reports[member.installation]
                return CoreDeviceDTO(
                    installation: member.installation.text, device: member.device.text,
                    deviceClass: deviceClass(member.deviceClass), name: member.name,
                    status: member.status == .active ? .active : .revoked, revokedAt: member.revokedAt?.value,
                    signingKeyIDs: member.signingKeys.map { KeyID($0.key).hex },
                    transportLeaves: member.transportLeaves.count, capabilities: member.capabilities,
                    checkpoint: report?.position.value,
                    checkpointReportedAt: report.map { Self.date($0.reportedMilliseconds) },
                    enrolledAt: enrolled[member.installation].map { Self.date($0) },
                    firstSeenAt: seen[member.installation].map { Self.date($0) })
            })
    }

    /// Every invitation as the ledger lists it, newest first.
    public static func invitations(_ invitations: [LedgerInvitation], dataset: DatasetID) -> CoreInvitationsDTO {
        CoreInvitationsDTO(dataset: dataset.text, invitations: invitations.map { Self.invitation($0) })
    }

    /// One invitation, without its token, which Core does not hold.
    public static func invitation(_ invitation: LedgerInvitation) -> CoreInvitationDTO {
        CoreInvitationDTO(
            enrollment: invitation.enrollment.text, name: invitation.name,
            deviceClass: deviceClass(invitation.deviceClass), state: state(invitation.state),
            createdAt: date(invitation.createdMilliseconds), expiresAt: date(invitation.expiresMilliseconds),
            failures: invitation.failures, installation: invitation.installation?.text,
            device: invitation.device?.text, enrolledAt: invitation.consumedMilliseconds.map { Self.date($0) })
    }

    /// Every introduction as the ledger lists it, newest first, each with its presenter's name in the roster.
    public static func introductions(_ introductions: [LedgerIntroduction], overview: LedgerOverview)
        -> CoreIntroductionsDTO
    {
        let names = Dictionary(
            overview.members.map { ($0.installation, $0.name) }, uniquingKeysWith: { first, _ in first })
        return CoreIntroductionsDTO(
            dataset: overview.status.dataset.text,
            introductions: introductions.map { Self.introduction($0, presenterName: names[$0.presenter]) })
    }

    /// How many of `introductions` wait for the owner.
    public static func waiting(_ introductions: [LedgerIntroduction]) -> Int {
        introductions.filter { $0.state == .waitingForOwnerApproval }.count
    }

    /// One introduction, with what the owner reviews while it waits.
    public static func introduction(_ introduction: LedgerIntroduction, presenterName: String?) -> CoreIntroductionDTO {
        CoreIntroductionDTO(
            presenter: introduction.presenter.text, presenterName: presenterName, session: introduction.session.text,
            state: introductionState(introduction.state), name: introduction.name,
            deviceClass: introduction.deviceClass.map { Self.deviceClass($0) },
            createdAt: date(introduction.createdMilliseconds), expiresAt: date(introduction.deadlineMilliseconds),
            failures: introduction.failures, requestDigest: introduction.requestDigest?.text,
            delegated: introduction.delegated, installation: introduction.installation?.text,
            device: introduction.device?.text, enrolledAt: introduction.consumedMilliseconds.map { Self.date($0) },
            closedAt: introduction.closedMilliseconds.map { Self.date($0) },
            review: introduction.pending.flatMap { Self.review($0) })
    }

    /// What the owner reviews of a waiting introduction, or nil for a request whose proof is not an introduction,
    /// which Core never holds as waiting.
    static func review(_ pending: LedgerPendingIntroduction) -> CoreIntroductionReviewDTO? {
        let request = pending.request
        guard case .introduction(let introduction, _, _, _) = request.proof else { return nil }
        return CoreIntroductionReviewDTO(
            pendingVersion: pending.pendingVersion, comparisonCode: pending.comparisonCode,
            installation: request.installation.text, signingKeyID: KeyID(request.signingKey).hex,
            confirmedAt: date(introduction.body.confirmedMilliseconds),
            delegationPolicy: introduction.body.delegationPolicy)
    }

    static func introductionState(_ value: EnrollmentState) -> CoreIntroductionStateValue {
        switch value {
        case .open: .open
        case .waitingForOwnerApproval: .waitingForOwnerApproval
        case .committed: .committed
        case .purged: .purged
        case .rejected: .rejected
        case .cancelled: .cancelled
        case .expired: .expired
        case .invalidated: .invalidated
        }
    }

    /// When Core first authenticated each installation that it has seen.
    static func firstSeen(_ overview: LedgerOverview) -> [InstallationID: Int64] {
        var seen: [InstallationID: Int64] = [:]
        for sighting in overview.sightings {
            seen[sighting.installation] = sighting.firstSeenMilliseconds
        }
        return seen
    }

    static func deviceClass(_ value: DeviceClass) -> CoreDeviceClassValue {
        switch value {
        case .mac: .mac
        case .iphone: .iphone
        case .ipad: .ipad
        }
    }

    static func deviceClass(_ value: CoreDeviceClassValue) -> DeviceClass {
        switch value {
        case .mac: .mac
        case .iphone: .iphone
        case .ipad: .ipad
        }
    }

    static func state(_ value: EnrollmentState) -> CoreInvitationStateValue {
        switch value {
        case .open: .open
        case .committed: .committed
        case .purged: .purged
        case .cancelled: .cancelled
        case .expired: .expired
        case .invalidated: .invalidated
        // Only an introduction waits for the owner or is rejected; an invitation never is. Should one ever read so,
        // it is shown as unusable.
        case .waitingForOwnerApproval, .rejected: .invalidated
        }
    }

    static func date(_ milliseconds: Int64) -> Date {
        Date(timeIntervalSince1970: Double(milliseconds) / 1000)
    }
}

/// Answers the owner's administration requests under `CoreAdministrationRoutes.prefix`. The host authenticates the
/// owner before calling `handle`. Ledger calls are short synchronous transactions, so `handle` may block briefly;
/// call it from a task that may.
public struct CoreAdminAPI: Sendable {
    let ledger: CoreLedger
    let logger: Logger
    let clock: @Sendable () -> Int64
    let released: @Sendable () async -> String?
    let journal: @Sendable () -> CoreJournalDTO?

    /// - Parameters:
    ///   - clock: Core's current time, in milliseconds since 1970.
    ///   - released: applies to Core's agenda the decisions a revocation released, and returns why it could not, or
    ///     nil. The revocation stands either way.
    ///   - journal: the state of Core's evidence journal for the status, or nil when Core keeps none.
    public init(
        ledger: CoreLedger, logger: Logger, clock: @escaping @Sendable () -> Int64,
        released: @escaping @Sendable () async -> String?,
        journal: @escaping @Sendable () -> CoreJournalDTO? = { nil }
    ) {
        self.ledger = ledger
        self.logger = logger
        self.clock = clock
        self.released = released
        self.journal = journal
    }

    /// Answers one request. Every failure is an `APIErrorBody` response; nothing private is reflected.
    public func handle(_ request: APIRequest) async -> APIResponse {
        do {
            if request.method == .get, request.path == CoreAdministrationRoutes.status {
                try Self.requireNoBody(request)
                let waiting = CoreAdministration.waiting(try ledger.introductions(nowMilliseconds: clock()))
                return try Self.success(
                    CoreAdministration.status(ledger.overview(), waitingIntroductions: waiting, journal: journal()))
            }
            if request.method == .get, request.path == CoreAdministrationRoutes.devices {
                try Self.requireNoBody(request)
                return try Self.success(CoreAdministration.devices(ledger.overview()))
            }
            if request.method == .post, let text = Self.revocationTarget(request.path) {
                try Self.requireNoBody(request)
                return try Self.success(await revoke(text))
            }
            if request.method == .get, request.path == CoreAdministrationRoutes.invitations {
                try Self.requireNoBody(request)
                return try Self.success(invitations())
            }
            if request.method == .post, request.path == CoreAdministrationRoutes.invitations {
                return try Self.success(invite(request))
            }
            if request.method == .post, let text = Self.cancellationTarget(request.path) {
                try Self.requireNoBody(request)
                return try Self.success(cancel(text))
            }
            if request.method == .get, request.path == CoreAdministrationRoutes.introductions {
                try Self.requireNoBody(request)
                return try Self.success(introductions())
            }
            if request.method == .post, let target = Self.decisionTarget(request.path) {
                return try Self.success(decide(request, target))
            }
            if request.method == .post, let text = Self.delegationTarget(request.path) {
                return try Self.success(delegate(request, installation: text))
            }
            throw APIErrorBody(
                code: .notFound,
                message: "no administration route matches \(request.method.rawValue) "
                    + Self.describedPath(request.path))
        } catch let error as APIErrorBody {
            return Self.failure(error)
        } catch let error as CoreLedgerError {
            switch error {
            case .invalidRequest(let detail):
                return Self.failure(APIErrorBody(code: .invalidRequest, message: detail))
            case .limitExceeded(let detail):
                return Self.failure(APIErrorBody(code: .conflict, message: detail))
            case .admissionClosed:
                return Self.failure(
                    APIErrorBody(
                        code: .conflict, message: "Core does not admit new devices now: its admission is closed"))
            case .recoveryHeld:
                return Self.failure(
                    APIErrorBody(
                        code: .conflict,
                        message: "Core is held for review after a restore: it publishes nothing and changes no "
                            + "device's standing until the review releases it; `lisa core status` shows the hold"))
            default:
                logger.error("Core's administration failed", ["error": .public(Self.kind(error))])
                return Self.failure(
                    APIErrorBody(code: .internalError, message: "Core could not answer; the host's log has the reason"))
            }
        } catch {
            logger.warning("Core's administration was not served", ["error": .public(Self.kind(error))])
            return Self.failure(
                APIErrorBody(code: .unavailable, message: "Core cannot answer now; try again", retryAfterSeconds: 1))
        }
    }

    /// Revokes one installation, then has the decisions it released applied to Core's agenda. Revoking an
    /// installation already revoked changes nothing and says so; the ledger's write decides which request revoked it.
    func revoke(_ text: String) async throws -> CoreRevocationDTO {
        let installation: InstallationID
        do {
            installation = try InstallationID(text: text)
        } catch {
            throw APIErrorBody(
                code: .invalidRequest, message: "an installation ID is 22 base64url characters",
                field: "installation")
        }
        let before = try ledger.overview()
        guard let member = before.members.first(where: { $0.installation == installation }) else {
            throw APIErrorBody(
                code: .notFound, message: "no installation \(installation.text) is enrolled in this Core")
        }
        if let revokedAt = member.revokedAt {
            return CoreRevocationDTO(
                dataset: before.status.dataset.text, installation: installation.text, revokedAt: revokedAt.value,
                rosterVersion: before.status.rosterVersion, alreadyRevoked: true, agendaProblem: nil)
        }
        let revocation = try ledger.revocation(of: installation, nowMilliseconds: clock())
        let after = try ledger.status()
        guard revocation.revoked else {
            return CoreRevocationDTO(
                dataset: after.dataset.text, installation: installation.text, revokedAt: revocation.position.value,
                rosterVersion: after.rosterVersion, alreadyRevoked: true, agendaProblem: nil)
        }
        logger.notice("the owner revoked an installation", ["position": .count(Int(revocation.position.value))])
        let problem = await released()
        return CoreRevocationDTO(
            dataset: after.dataset.text, installation: installation.text, revokedAt: revocation.position.value,
            rosterVersion: after.rosterVersion, alreadyRevoked: false, agendaProblem: problem)
    }

    /// Every invitation, newest first, with its state now.
    func invitations() throws -> CoreInvitationsDTO {
        let list = try ledger.invitations(nowMilliseconds: clock())
        return CoreAdministration.invitations(list, dataset: try ledger.status().dataset)
    }

    /// Creates a single-use invitation for the device the request names. Only this answer carries the invitation's
    /// owner text: nothing logs it, and Core keeps only a hash of its token, so nothing can show it again.
    func invite(_ request: APIRequest) throws -> CoreInvitationCreatedDTO {
        let wanted = try Self.decode(
            CoreInvitationRequestDTO.self, request, limit: CoreAdministrationRoutes.maximumInvitationRequestBytes,
            noun: "an invitation request")
        if let problem = CoreInvitationRequestDTO.nameProblem(wanted.name) {
            throw APIErrorBody(code: .invalidRequest, message: problem, field: "name")
        }
        let now = clock()
        let invitation = try ledger.createInvitation(
            name: wanted.name, deviceClass: CoreAdministration.deviceClass(wanted.deviceClass), nowMilliseconds: now)
        logger.notice("the owner created an invitation", [:])
        return CoreInvitationCreatedDTO(
            dataset: invitation.dataset.text,
            invitation: CoreInvitationDTO(
                enrollment: invitation.enrollmentID.text, name: invitation.intendedName,
                deviceClass: CoreAdministration.deviceClass(invitation.intendedClass), state: .open,
                createdAt: CoreAdministration.date(now),
                expiresAt: CoreAdministration.date(invitation.expiresMilliseconds), failures: 0, installation: nil,
                device: nil, enrolledAt: nil),
            ownerText: invitation.ownerText)
    }

    /// Cancels one invitation. Cancelling an invitation that is no longer open changes nothing and says so; the
    /// ledger's write decides which of concurrent requests closed it.
    func cancel(_ text: String) throws -> CoreInvitationCancellationDTO {
        let enrollment: EnrollmentID
        do {
            enrollment = try EnrollmentID(text: text)
        } catch {
            throw APIErrorBody(
                code: .invalidRequest, message: "an invitation ID is 22 base64url characters", field: "enrollment")
        }
        guard let cancellation = try ledger.invitationCancellation(enrollment, nowMilliseconds: clock()) else {
            throw APIErrorBody(code: .notFound, message: "this Core holds no invitation \(enrollment.text)")
        }
        if cancellation.cancelled { logger.notice("the owner cancelled an invitation", [:]) }
        return CoreInvitationCancellationDTO(
            dataset: try ledger.status().dataset.text,
            invitation: CoreAdministration.invitation(cancellation.invitation), alreadyClosed: !cancellation.cancelled)
    }

    /// Every introduction, newest first, with its state now.
    func introductions() throws -> CoreIntroductionsDTO {
        let list = try ledger.introductions(nowMilliseconds: clock())
        return CoreAdministration.introductions(list, overview: try ledger.overview())
    }

    /// Approves or rejects the exact request of an introduction that waits for the owner: the decision names its
    /// pending version and digest. A refused decision says what became of the introduction, since Core closes one
    /// whose checks fail again at approval and leaves one waiting when its roster is full.
    func decide(_ request: APIRequest, _ target: DecisionTarget) throws -> CoreIntroductionDecidedDTO {
        let presenter: InstallationID
        do {
            presenter = try InstallationID(text: target.presenter)
        } catch {
            throw APIErrorBody(
                code: .invalidRequest, message: "an installation ID is 22 base64url characters", field: "presenter")
        }
        let pairing: PairingSessionID
        do {
            pairing = try PairingSessionID(text: target.session)
        } catch {
            throw APIErrorBody(
                code: .invalidRequest, message: "a pairing session ID is 22 base64url characters", field: "session")
        }
        let decision = try Self.decode(
            CoreIntroductionDecisionDTO.self, request, limit: CoreAdministrationRoutes.maximumDecisionRequestBytes,
            noun: "a decision")
        let digest: Digest256
        do {
            digest = try Digest256(text: decision.requestDigest)
        } catch {
            throw APIErrorBody(
                code: .invalidRequest, message: "a request digest is 43 base64url characters", field: "requestDigest")
        }
        let now = clock()
        guard try ledger.introduction(presenter: presenter, session: pairing, nowMilliseconds: now) != nil else {
            throw APIErrorBody(
                code: .notFound,
                message: "this Core holds no introduction by installation \(presenter.text) for session "
                    + pairing.text)
        }
        let decided: LedgerIntroduction
        do {
            if target.approve {
                decided = try ledger.approveIntroduction(
                    presenter: presenter, session: pairing, pendingVersion: decision.pendingVersion,
                    requestDigest: digest, nowMilliseconds: now)
            } else {
                decided = try ledger.rejectIntroduction(
                    presenter: presenter, session: pairing, pendingVersion: decision.pendingVersion,
                    requestDigest: digest, nowMilliseconds: now)
            }
        } catch let error as ProtocolError {
            let after = try ledger.introduction(presenter: presenter, session: pairing, nowMilliseconds: clock())
            throw APIErrorBody(
                code: .conflict, message: Self.decisionRefusal(error, approve: target.approve, after: after?.state))
        }
        logger.notice(target.approve ? "the owner approved an introduction" : "the owner rejected an introduction", [:])
        let overview = try ledger.overview()
        let presenterName = overview.members.first { $0.installation == presenter }?.name
        return CoreIntroductionDecidedDTO(
            dataset: overview.status.dataset.text,
            introduction: CoreAdministration.introduction(decided, presenterName: presenterName))
    }

    /// Why Core refused a decision, with what became of the introduction: `after` is its state once refused.
    static func decisionRefusal(_ error: ProtocolError, approve: Bool, after: EnrollmentState?) -> String {
        let detail = error.location.map { "\($0): \(error.detail)" } ?? error.detail
        guard let after else { return "Core refused the decision: \(detail)" }
        let state = CoreAdministration.introductionState(after).rawValue
        if error.code == .conflict {
            return after == .waitingForOwnerApproval
                ? "Core holds another request or pending version for this introduction than the decision names; "
                    + "list the introductions again"
                : "the introduction no longer waits for the owner's decision: it is \(state)"
        }
        let refused = "Core refused the \(approve ? "approval" : "rejection") (\(error.code.rawValue): \(detail))"
        return after == .waitingForOwnerApproval
            ? refused + "; the introduction still waits for the owner's decision"
            : refused + "; the introduction is now \(state)"
    }

    /// Grants or withdraws an installation's delegation to introduce devices. A request that changes nothing says so;
    /// the ledger's write decides which of concurrent requests changed it.
    func delegate(_ request: APIRequest, installation text: String) throws -> CoreDelegationDTO {
        let installation: InstallationID
        do {
            installation = try InstallationID(text: text)
        } catch {
            throw APIErrorBody(
                code: .invalidRequest, message: "an installation ID is 22 base64url characters",
                field: "installation")
        }
        let wanted = try Self.decode(
            CoreDelegationRequestDTO.self, request, limit: CoreAdministrationRoutes.maximumDecisionRequestBytes,
            noun: "a delegation request")
        guard let member = try ledger.overview().members.first(where: { $0.installation == installation }) else {
            throw APIErrorBody(
                code: .notFound, message: "no installation \(installation.text) is enrolled in this Core")
        }
        let revoked = APIErrorBody(
            code: .conflict,
            message: "installation \(installation.text) is revoked, and a revoked installation never introduces "
                + "devices")
        if wanted.introduce, member.status != .active { throw revoked }
        let changed: Bool
        do {
            changed = try ledger.setIntroductionDelegation(
                installation, delegated: wanted.introduce, nowMilliseconds: clock())
        } catch CoreLedgerError.invalidRequest {
            // Revoked since the read above.
            throw revoked
        }
        if changed {
            logger.notice(
                wanted.introduce
                    ? "the owner delegated introduction to an installation"
                    : "the owner withdrew an installation's delegation to introduce", [:])
        }
        let after = try ledger.overview()
        let holds =
            after.members.first { $0.installation == installation }?.capabilities.contains(
                IntroductionDelegation.capability) ?? false
        return CoreDelegationDTO(
            dataset: after.status.dataset.text, installation: installation.text, introduce: holds, changed: changed,
            rosterVersion: after.status.rosterVersion)
    }

    /// The installation text of `POST /admin/core/devices/{installation}/revoke`, or nil for any other path.
    static func revocationTarget(_ path: String) -> String? {
        target(of: path, under: CoreAdministrationRoutes.devices, action: "revoke")
    }

    /// The invitation text of `POST /admin/core/invitations/{enrollment}/cancel`, or nil for any other path.
    static func cancellationTarget(_ path: String) -> String? {
        target(of: path, under: CoreAdministrationRoutes.invitations, action: "cancel")
    }

    /// The installation text of `POST /admin/core/devices/{installation}/delegation`, or nil for any other path.
    static func delegationTarget(_ path: String) -> String? {
        target(of: path, under: CoreAdministrationRoutes.devices, action: "delegation")
    }

    /// A decision's path: `POST /admin/core/introductions/{presenter}/{session}/approve` or `…/reject`.
    struct DecisionTarget: Hashable {
        let presenter: String
        let session: String
        let approve: Bool
    }

    /// The decision `path` names, or nil for any other path.
    static func decisionTarget(_ path: String) -> DecisionTarget? {
        let start = CoreAdministrationRoutes.introductions + "/"
        guard path.hasPrefix(start) else { return nil }
        let segments = path.dropFirst(start.count).split(separator: "/", omittingEmptySubsequences: false)
        guard segments.count == 3, !segments[0].isEmpty, !segments[1].isEmpty else { return nil }
        let approve: Bool
        switch segments[2] {
        case "approve": approve = true
        case "reject": approve = false
        default: return nil
        }
        return DecisionTarget(presenter: String(segments[0]), session: String(segments[1]), approve: approve)
    }

    /// The one path segment between `collection` and `action`, or nil when `path` is not `collection/{x}/action`.
    static func target(of path: String, under collection: String, action: String) -> String? {
        let start = collection + "/"
        let end = "/" + action
        guard path.hasPrefix(start), path.hasSuffix(end), path.count > start.count + end.count else { return nil }
        let middle = path.dropFirst(start.count).dropLast(end.count)
        return middle.contains("/") ? nil : String(middle)
    }

    /// The JSON body of `request`, at most `limit` bytes, decoded as `Document`. `noun` names the request in the
    /// refusal of a body that is too large.
    static func decode<Document: Decodable>(_ type: Document.Type, _ request: APIRequest, limit: Int, noun: String)
        throws -> Document
    {
        guard let body = request.body, !body.isEmpty else {
            throw APIErrorBody(code: .invalidRequest, message: "a JSON request body is required")
        }
        guard body.count <= limit else {
            throw APIErrorBody(code: .payloadTooLarge, message: "\(noun) is at most \(limit) bytes")
        }
        do {
            return try APIJSON.decoder().decode(type, from: body)
        } catch {
            throw APIErrorBody(
                code: .invalidRequest, message: "the request body does not match the documented schema for this route")
        }
    }

    static func requireNoBody(_ request: APIRequest) throws {
        guard request.body?.isEmpty ?? true else {
            throw APIErrorBody(code: .invalidRequest, message: "Core's administration routes take no request body")
        }
    }

    /// A path for an error message: at most 80 characters of the administration path, so a long request is never
    /// reflected whole.
    static func describedPath(_ path: String) -> String {
        path.count <= 80 ? path : String(path.prefix(80)) + "…"
    }

    static func success<Document: Encodable>(_ document: Document) throws -> APIResponse {
        APIResponse(
            status: 200, headers: ["Content-Type": "application/json", "Cache-Control": "no-store"],
            body: try APIJSON.encoder().encode(document))
    }

    /// The response for an administration failure. The network server names the Bearer scheme on a 401, as on every
    /// other route.
    public static func failure(_ error: APIErrorBody) -> APIResponse {
        var headers = ["Content-Type": "application/json", "Cache-Control": "no-store"]
        if let seconds = error.retryAfterSeconds { headers["Retry-After"] = String(seconds) }
        return APIResponse(
            status: error.code.httpStatus, headers: headers, body: (try? APIJSON.encoder().encode(error)) ?? Data())
    }

    /// The answer on a host that does not run Core: there is nothing to administer.
    public static let coreOff = failure(
        APIErrorBody(code: .notFound, message: "this Lisa host does not run Lisa Core (core.enabled is off)"))

    /// The kind of an error, safe to log.
    static func kind(_ error: any Error) -> String {
        if let error = error as? CoreLedgerError {
            switch error {
            case .corrupt: return "CoreLedgerError.corrupt"
            case .coreWriteRefused: return "CoreLedgerError.coreWriteRefused"
            default: return "CoreLedgerError"
            }
        }
        return String(describing: type(of: error))
    }
}
