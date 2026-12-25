// The owner's administration of Lisa Core (R2 plan §5.1, §4.5): Core's status, its enrolled devices and their
// revocation. The documents are built from one ledger overview, whether the host's open ledger answers or the owner's
// command reads a stopped host's database for reading only. The routes run on the host's owner listener, after the
// host has authenticated the local owner; no member reaches them.

import Foundation
import LisaAPIContract
import LisaCoreLedger
import LisaLogging
import LisaSyncProtocol

/// The administration documents, built from what a ledger holds.
public enum CoreAdministration {
    /// Core's status.
    public static func status(_ overview: LedgerOverview) -> CoreStatusDTO {
        let status = overview.status
        return CoreStatusDTO(
            dataset: status.dataset.text, epoch: status.epoch.text, position: status.position,
            epochStart: status.epochStart, compactedThrough: status.compactedThrough,
            headConfirmation: status.headConfirmation, rosterVersion: status.rosterVersion,
            signerKeyID: status.signerKeyID.hex, origin: status.origin,
            tlsPins: status.tlsPins.map { $0.base64EncodedString() }, activeDevices: status.activeMembers,
            revokedDevices: status.revokedMembers, decidedOperations: status.decided,
            waitingOperations: status.waiting, securityEvents: status.securityEvents,
            admissionOpen: status.admissionOpen, coverageComplete: status.coverageComplete)
    }

    /// The current roster's installations in roster order, each with its latest replication report of the current
    /// epoch. A report from an earlier epoch says nothing about the current history, so it is left out.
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
                    checkpointReportedAt: report.map {
                        Date(timeIntervalSince1970: Double($0.reportedMilliseconds) / 1000)
                    })
            })
    }

    static func deviceClass(_ value: DeviceClass) -> CoreDeviceClassValue {
        switch value {
        case .mac: .mac
        case .iphone: .iphone
        case .ipad: .ipad
        }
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

    /// - Parameters:
    ///   - clock: Core's current time, in milliseconds since 1970.
    ///   - released: applies to Core's agenda the decisions a revocation released, and returns why it could not, or
    ///     nil. The revocation stands either way.
    public init(
        ledger: CoreLedger, logger: Logger, clock: @escaping @Sendable () -> Int64,
        released: @escaping @Sendable () async -> String?
    ) {
        self.ledger = ledger
        self.logger = logger
        self.clock = clock
        self.released = released
    }

    /// Answers one request. Every failure is an `APIErrorBody` response; nothing private is reflected.
    public func handle(_ request: APIRequest) async -> APIResponse {
        do {
            if request.method == .get, request.path == CoreAdministrationRoutes.status {
                try Self.requireNoBody(request)
                return try Self.success(CoreAdministration.status(ledger.overview()))
            }
            if request.method == .get, request.path == CoreAdministrationRoutes.devices {
                try Self.requireNoBody(request)
                return try Self.success(CoreAdministration.devices(ledger.overview()))
            }
            if request.method == .post, let text = Self.revocationTarget(request.path) {
                try Self.requireNoBody(request)
                return try Self.success(await revoke(text))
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

    /// The installation text of `POST /admin/core/devices/{installation}/revoke`, or nil for any other path.
    static func revocationTarget(_ path: String) -> String? {
        let start = CoreAdministrationRoutes.devices + "/"
        let end = "/revoke"
        guard path.hasPrefix(start), path.hasSuffix(end), path.count > start.count + end.count else { return nil }
        let middle = path.dropFirst(start.count).dropLast(end.count)
        return middle.contains("/") ? nil : String(middle)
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
