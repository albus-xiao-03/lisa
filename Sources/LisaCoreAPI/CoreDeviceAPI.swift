// Core's `/v2` API on its TLS listener for devices (R2 plan §5.1). For members: capabilities and health, trust,
// submission, decision and final non-application lookups, change batches, snapshot pages, checkpoint reports and the
// withdrawal of an introduction the member signed (§4.3, §4.4), all over the Core ledger. Every member route
// authenticates its caller with both proofs (R2-DEC-14) before it reads a body. A candidate's enrollment routes
// (EnrollmentRequests.swift) carry their own proofs instead, as do a device's recovery routes after a restore
// (RecoveryRequests.swift), the only routes served while a restore holds Core for review. No route administers Core.

import Foundation
import LisaAPIContract
import LisaCoreLedger
import LisaLogging
import LisaSyncProtocol

/// The settings of Core's member API.
public struct CoreDeviceAPISettings: Hashable, Sendable {
    /// The state of the frozen v1 API on this Core, as capabilities report it: `open` or `closed`.
    public var legacy: String
    /// How far the start of a client certificate's validity may lie ahead of Core's clock, in seconds.
    public var certificateClockSkewSeconds: Int64

    public init(legacy: String = "closed", certificateClockSkewSeconds: Int64 = 300) {
        self.legacy = legacy
        self.certificateClockSkewSeconds = certificateClockSkewSeconds
    }
}

/// Answers `/v2` requests from members and candidates. Ledger calls are short synchronous transactions, so `handle`
/// may block briefly; call it from a task that may.
public struct CoreDeviceAPI: Sendable {
    /// The path prefix this API serves.
    public static let prefix = "/v2"

    /// The features Core serves to members, and those it requires of them.
    static let served: Set<ProtocolFeature> = [
        .operations, .receipts, .changes, .snapshots, .finalNonApplication, .trustRefresh,
    ]
    static let required: Set<ProtocolFeature> = [.operations, .receipts, .changes, .snapshots, .trustRefresh]

    let ledger: CoreLedger
    let settings: CoreDeviceAPISettings
    let clock: @Sendable () -> Int64
    let logger: Logger

    /// - Parameters:
    ///   - clock: Core's current time, in milliseconds since 1970.
    public init(
        ledger: CoreLedger, settings: CoreDeviceAPISettings = CoreDeviceAPISettings(), logger: Logger,
        clock: @escaping @Sendable () -> Int64
    ) throws {
        guard ["closed", "open"].contains(settings.legacy), settings.certificateClockSkewSeconds >= 0 else {
            throw CoreDeviceAPIError.invalidSettings
        }
        _ = try FeatureOffer.local(supported: Self.served, required: Self.required)
        self.ledger = ledger
        self.settings = settings
        self.logger = logger
        self.clock = clock
    }

    /// Whether `path` belongs to this API.
    public static func serves(_ path: String) -> Bool { path == prefix || path.hasPrefix(prefix + "/") }

    /// Whether `request` submits operations, which may leave decided changes for Core's application to follow up.
    public static func submits(_ request: APIRequest) -> Bool {
        request.method == Route.operations.method && request.path == prefix + Route.operations.path
    }

    /// The largest request body any route reads: the bound a server puts on requests under ``prefix``. Each route
    /// still judges its own bound: a member route after authentication, a candidate route first.
    public var maximumRequestBytes: Int {
        let member = Route.allCases.map { $0.maximumBody(ledger.limits) }
        let recovery = RecoveryRoute.allCases.map { $0.maximumBody(ledger.limits) }
        return (member + EnrollmentRoute.allCases.map(\.maximumBody) + recovery).max() ?? 0
    }

    /// Refuses a request under ``prefix`` that arrived where members are not served: on a listener that asks for no
    /// client certificate, such as a plain or reverse-proxy listener or the owner's loopback listener, a member's
    /// request cannot carry both proofs, and a candidate cannot bind its certificate. Nothing of the request is read
    /// or reflected.
    public func refuseOffMemberListener(_ request: APIRequest) -> APIResponse {
        refuse(
            ProtocolError(.unsupportedFeature, "Core serves members only on its TLS listener for devices"), request)
    }

    /// Answers one request. `clientLeaf` is the TLS client certificate its connection presented, if any. Every
    /// failure is a typed error response. While a restore holds Core for review, every route but a device's recovery
    /// is refused as temporarily unavailable before anything of the request is read.
    public func handle(_ request: APIRequest, clientLeaf: APIClientLeaf?) -> APIResponse {
        let now = clock()
        do {
            // A device's recovery is the hold's only exception: the restore retired its credential, and the recovery
            // routes carry their own proofs.
            if let route = RecoveryRoute(request.path) {
                return try answer(route, request, clientLeaf: clientLeaf, now: now)
            }
            if try ledger.isHeld() { throw CoreLedgerError.recoveryHeld }
            // A candidate is not a member yet: its routes are answered without member authentication.
            if let route = EnrollmentRoute(request.path) {
                return try answer(route, request, clientLeaf: clientLeaf, now: now)
            }
            // The refusal names no part of an unknown path: nothing a caller sends is reflected before it is
            // authenticated.
            guard let route = Route(request.path) else {
                throw ProtocolError(.unsupportedFeature, "Core does not serve this \(Self.prefix) route")
            }
            guard request.method == route.method else {
                throw ProtocolError(.invalidValue, "\(request.path) does not accept \(request.method.rawValue)")
            }
            let requester = try authenticate(request, clientLeaf, now: now)
            let size = request.body?.count ?? 0
            if route.method == .get, size > 0 { throw ProtocolError(.invalidValue, "a GET request has no body") }
            guard size <= route.maximumBody(ledger.limits) else {
                throw ProtocolError(.limitExceeded, "the request body is too large for \(request.path)")
            }
            return try answer(route, request, requester: requester, now: now)
        } catch {
            return refuse(error, request)
        }
    }

    // MARK: Routes

    enum Route: CaseIterable {
        case capabilities, health, trust, operations, lookup, changes, snapshot, checkpoints, withdrawal

        init?(_ path: String) {
            guard let route = Self.allCases.first(where: { CoreDeviceAPI.prefix + $0.path == path }) else { return nil }
            self = route
        }

        var path: String {
            switch self {
            case .capabilities: "/capabilities"
            case .health: "/health"
            case .trust: "/trust"
            case .operations: "/operations"
            case .lookup: "/receipts/lookup"
            case .changes: "/changes"
            case .snapshot: "/snapshot/chunks"
            case .checkpoints: "/checkpoints"
            case .withdrawal: "/introductions/withdraw"
            }
        }

        var method: HTTPMethod {
            switch self {
            case .capabilities, .health, .trust, .changes, .snapshot: .get
            case .operations, .lookup, .checkpoints, .withdrawal: .post
            }
        }

        /// The largest body the route reads.
        func maximumBody(_ limits: ProtocolLimits) -> Int {
            switch self {
            case .capabilities, .health, .trust, .changes, .snapshot: 0
            case .operations: limits.transportJSON.maximumBytes
            case .lookup: 65_536
            case .checkpoints: 4096
            case .withdrawal: 1024
            }
        }
    }

    func answer(_ route: Route, _ request: APIRequest, requester: InstallationID, now: Int64) throws -> APIResponse {
        let query = Query(request.query)
        switch route {
        case .capabilities:
            try query.only([])
            return .canonical(try capabilities())
        case .health:
            try query.only([])
            return .canonical(try health(requester))
        case .trust:
            try query.only(["since"])
            let anchor = try query.optional("since").map { text in
                do { return try KeyID(hex: text) } catch {
                    throw ProtocolError(.invalidValue, at: "since", "a key identifier is 64 lower-case hex digits")
                }
            }
            return .canonical(bytes: try ledger.trustUpdate(since: anchor))
        case .operations:
            let submission = try SubmissionRequest(
                canonicalBytes: request.body ?? Data(), limits: ledger.limits.transportJSON)
            let replies = try ledger.submit(
                links: submission.links, operations: submission.operations, from: requester, nowMilliseconds: now)
            return .canonical(SubmissionResponse(replies: replies.map(StatementReply.init)))
        case .lookup:
            switch try LookupRequest(canonicalBytes: request.body ?? Data(), limits: ledger.limits.controlJSON) {
            case .decision(let operation, let digest):
                let reply = try ledger.lookup(operation: operation, digest: digest, requester: requester)
                return .canonical(StatementReply(reply))
            case .finalNonApplication(let lookup):
                let answer = try ledger.finalNonApplication(lookup, requester: requester, nowMilliseconds: now)
                return .canonical(FinalNonApplicationAnswer(answer))
            }
        case .changes:
            try query.only(["after", "epoch", "limit", "scope"])
            let answer = try ledger.changes(
                scope: try query.scope(), epoch: try query.epoch(), after: try query.position("after"),
                maximumRecords: try query.limit(ledger.limits), requester: requester, nowMilliseconds: now)
            switch answer {
            case .batch(let bytes): return .canonical(ChangesAnswer.batch(bytes))
            case .snapshotRequired: return .canonical(ChangesAnswer.snapshotRequired)
            }
        case .snapshot:
            try query.only(["after", "cut", "limit", "scope"])
            let answer = try ledger.snapshot(
                scope: try query.scope(), cut: try query.optionalPosition("cut"), after: try query.position("after"),
                maximumRecords: try query.limit(ledger.limits), requester: requester, nowMilliseconds: now)
            switch answer {
            case .page(let bytes): return .canonical(SnapshotAnswer.page(bytes))
            case .cutUnavailable: return .canonical(SnapshotAnswer.cutUnavailable)
            }
        case .checkpoints:
            let report = try CheckpointReport(
                canonicalBytes: request.body ?? Data(), limits: ledger.limits.controlJSON)
            try ledger.recordCheckpoint(
                scope: report.scope, epoch: report.epoch, position: report.position, requester: requester,
                nowMilliseconds: now)
            return APIResponse(status: 204, headers: ["Cache-Control": "no-store"])
        case .withdrawal:
            // The requester withdraws only its own introduction: Core names the attempt by the authenticated
            // presenter and the session.
            try query.only([])
            let withdrawal = try IntroductionWithdrawal(
                canonicalBytes: request.body ?? Data(), limits: ledger.limits.controlJSON)
            return .canonical(try ledger.withdrawIntroduction(withdrawal.session, by: requester, nowMilliseconds: now))
        }
    }

    /// What Core offers: protocol, schema and features, its head and epoch, limits and redacted readiness.
    func capabilities() throws -> CapabilitiesDocument {
        let status = try ledger.status()
        let offer = try FeatureOffer.local(supported: Self.served, required: Self.required)
        func names(_ features: Set<ProtocolFeature>) -> [String] {
            features.map(\.name).sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        }
        let limits = ledger.limits
        return try CapabilitiesDocument(
            protocols: [offer.protocolVersion], schemas: offer.operationSchemas, features: names(offer.supported),
            requiredFeatures: names(offer.required), dataset: status.dataset, epoch: status.epoch,
            headConfirmation: status.headConfirmation, headPosition: try LogPosition(status.position),
            maximumBatchOperations: Int64(limits.maximumBatchOperations),
            maximumBatchBytes: Int64(limits.maximumBatchBytes),
            maximumOperationPayloadBytes: Int64(limits.maximumOperationPayloadBytes), legacy: settings.legacy,
            readiness: Self.readiness(status))
    }

    /// Core's readiness and the requester's own last checkpoint report.
    func health(_ requester: InstallationID) throws -> HealthDocument {
        let status = try ledger.status()
        let report = try ledger.checkpoints().first { $0.installation == requester && $0.scope == ledger.scope }
        return try HealthDocument(
            dataset: status.dataset, epoch: status.epoch, headPosition: try LogPosition(status.position),
            readiness: Self.readiness(status), checkpoint: report.map { ($0.epoch, $0.position) })
    }

    /// Readiness by capability: ordinary admission, and the decision coverage final non-application proofs need.
    static func readiness(_ status: LedgerStatus) -> [String: String] {
        [
            "admission": status.admissionOpen ? "ready" : "unavailable",
            "coverage": status.coverageComplete ? "ready" : "degraded",
        ]
    }
}

/// Why the member API cannot be built.
public enum CoreDeviceAPIError: Error, Hashable, Sendable {
    /// The legacy state is not `open` or `closed`, or the clock skew is negative.
    case invalidSettings
}

extension StatementReply {
    init(_ reply: LedgerReply) {
        switch reply {
        case .receipt(let bytes): self = .receipt(bytes)
        case .waiting(let bytes): self = .waiting(bytes)
        case .unknown: self = .unknown
        case .deferred(let reason): self = .deferred(reason)
        }
    }
}

extension FinalNonApplicationAnswer {
    init(_ reply: LedgerProofReply) {
        switch reply {
        case .proof(let bytes): self = .proof(bytes)
        case .decided(let bytes): self = .decided(bytes)
        case .unavailable(let reason): self = .unavailable(reason)
        }
    }
}

extension APIResponse {
    /// A canonical JSON answer that no cache keeps.
    static func canonical(_ message: some CanonicalMessage) -> APIResponse { canonical(bytes: message.canonicalBytes) }

    static func canonical(bytes: Data) -> APIResponse {
        APIResponse(
            status: 200, headers: ["Content-Type": "application/json", "Cache-Control": "no-store"], body: bytes)
    }
}
