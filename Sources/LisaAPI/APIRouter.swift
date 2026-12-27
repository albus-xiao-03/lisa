// The transport-independent API router (API-01–API-03): authentication, request identities, revision checks,
// throttling and typed errors over the application facade.

import Foundation
import LisaAPIContract
import LisaApplication
import LisaCrypto
import LisaDomain
import LisaLogging
import Synchronization

/// Routes API requests to the application. Every client (the in-process transport, the network server) goes through
/// this one router, so validation, idempotency and authorization are identical for all of them.
public final class APIRouter: Sendable {
    let application: LisaApplication
    let configuration: RouterConfiguration
    let status: any RuntimeStatusProvider
    let logger: Logger
    let limiter: RateLimiter
    /// Lisa Core's converter of paired devices' changes, in Core mode; nil on an R1 host.
    let legacy: LegacyConverter?
    /// The scoped request IDs being processed.
    let inFlight = Mutex<Set<String>>([])

    /// - Parameter legacy: in Core mode, the converter every change of a paired device goes through (R2 plan §5.2):
    ///   such a change never reaches R1's services.
    public init(
        application: LisaApplication, configuration: RouterConfiguration, status: any RuntimeStatusProvider,
        logger: Logger, legacy: LegacyConverter? = nil
    ) {
        self.application = application
        self.configuration = configuration
        self.status = status
        self.logger = logger
        self.limiter = RateLimiter(perMinute: max(10, configuration.requestsPerMinute))
        self.legacy = legacy
    }

    /// Handles one request. Failures become typed error responses; nothing private is echoed.
    public func handle(_ request: APIRequest, origin: RequestOrigin) async -> APIResponse {
        var routeName = "unknown"
        var callerKind = "anonymous"
        let response: APIResponse
        do {
            guard let route = APIRoute.match(method: request.method, path: request.path) else {
                throw APIFailure(
                    body: APIErrorBody(
                        code: .notFound, message: "no route matches \(request.method.rawValue) \(request.path)"))
            }
            routeName = Self.name(of: route)
            let caller = try authenticate(request, route: route, origin: origin)
            callerKind = caller.scope.split(separator: ":").first.map(String.init) ?? caller.scope
            if let retryAfter = limiter.admit(caller.scope, now: application.services.clock.now()) {
                throw APIFailure(
                    body: APIErrorBody(code: .throttled, message: "too many requests", retryAfterSeconds: retryAfter))
            }
            if route.isMutation, Self.usesLedger(route), let legacy, case .pairedDevice(let device) = caller.principal {
                response = try await legacyChange(route, request, caller, device: device, converter: legacy)
            } else if route.isMutation, Self.usesLedger(route) {
                response = try await idempotent(request, route: route, caller: caller)
            } else {
                try Self.checkBodySize(request)
                response = try await dispatch(route, request: request, caller: caller, requestID: nil)
            }
        } catch {
            response = Self.error(ErrorMapping.body(for: error))
            if case .internalError = ErrorMapping.body(for: error).code {
                logger.error(
                    "request failed", ["route": .public(routeName), "error": .private(String(describing: error))])
            }
        }
        logger.info(
            "api request",
            ["route": .public(routeName), "status": .count(response.status), "caller": .public(callerKind)])
        return response
    }

    /// Pairing responses carry a credential or a pairing code; they are never stored for replay.
    static func usesLedger(_ route: APIRoute) -> Bool {
        route != .pairDevice && route != .createPairingCode
    }

    func authenticate(_ request: APIRequest, route: APIRoute, origin: RequestOrigin) throws -> Caller {
        switch origin {
        case .trustedLocalOwner:
            return Caller(principal: .localOwner, deviceID: nil)
        case .loopbackOwner:
            guard let credential = Self.bearerCredential(request), let verifier = configuration.ownerCredentialVerifier,
                verifier(credential)
            else {
                throw APIFailure.unauthenticated
            }
            return Caller(principal: .localOwner, deviceID: nil)
        case .authenticateHeaders:
            if route == .pairDevice { return Caller(principal: nil, deviceID: nil) }
            guard let credential = Self.bearerCredential(request),
                let device = try application.authenticateDevice(credential: credential)
            else {
                throw APIFailure.unauthenticated
            }
            return Caller(principal: .pairedDevice(device.id), deviceID: device.id)
        }
    }

    /// The credential of an `Authorization: Bearer` header, if it has a plausible length.
    static func bearerCredential(_ request: APIRequest) -> String? {
        guard let header = request.header(APIVersioning.authorizationHeader), header.hasPrefix("Bearer ") else {
            return nil
        }
        let credential = header.dropFirst("Bearer ".count).trimmingCharacters(in: .whitespaces)
        guard !credential.isEmpty, credential.count <= 512 else { return nil }
        return credential
    }

    /// Runs a mutation at most once per (caller, request ID). A retry returns the recorded response.
    func idempotent(_ request: APIRequest, route: APIRoute, caller: Caller) async throws -> APIResponse {
        let requestID = try Self.requestID(request)
        let scopedKey = "\(caller.scope):\(requestID)"
        let fingerprint = Self.fingerprint(request)
        switch try application.lookupRequest(scopedKey: scopedKey, fingerprint: fingerprint) {
        case .replay(let statusCode, let body):
            // In Core mode an answer that shows an item Core holds as deleted is not replayed (R2-DEC-45).
            let deleted =
                try legacy.map { try OwnerReplays.showsDeletedItem(status: statusCode, body: body, ledger: $0.ledger) }
                ?? false
            var replayed = APIResponse(
                status: deleted ? OwnerReplays.deletedStatus : statusCode,
                headers: Self.headers(contentType: "application/json"), body: deleted ? OwnerReplays.deletedBody : body)
            replayed.headers["Lisa-Replayed"] = "true"
            return replayed
        case .mismatch:
            throw APIFailure(
                body: APIErrorBody(
                    code: .requestIDReused, message: "this request ID was already used for a different request"))
        case .unknown:
            break
        }
        let claimed = inFlight.withLock { $0.insert(scopedKey).inserted }
        guard claimed else {
            throw APIFailure(
                body: APIErrorBody(
                    code: .unavailable, message: "the same request is still being processed", retryAfterSeconds: 1))
        }
        defer { _ = inFlight.withLock { $0.remove(scopedKey) } }
        let response: APIResponse
        do {
            // Inside the ledger, so a 413 is a definite answer that a retry replays (D-35).
            try Self.checkBodySize(request)
            response = try await dispatch(route, request: request, caller: caller, requestID: requestID)
        } catch {
            response = Self.error(ErrorMapping.body(for: error))
        }
        if Self.isRecordable(response.status) {
            try application.recordRequest(
                scopedKey: scopedKey, fingerprint: fingerprint, statusCode: response.status, body: response.body,
                retentionDays: configuration.idempotencyRetentionDays)
        }
        return response
    }

    /// The mutation's request ID, which every mutating request carries.
    static func requestID(_ request: APIRequest) throws -> String {
        guard let requestID = request.header(APIVersioning.requestIDHeader), isValidRequestID(requestID) else {
            throw APIFailure.invalid(
                "mutating requests need a \(APIVersioning.requestIDHeader) header of 8 to 128 letters, digits or . _ : -",
                field: APIVersioning.requestIDHeader)
        }
        return requestID
    }

    /// Refuses a body over the API limit. The network server refuses such a body before reading it, so only
    /// in-process callers reach this check with one.
    static func checkBodySize(_ request: APIRequest) throws {
        if let body = request.body, body.count > APIVersioning.maxRequestBytes {
            throw APIFailure(
                body: APIErrorBody(
                    code: .payloadTooLarge, message: "the request body exceeds \(APIVersioning.maxRequestBytes) bytes"))
        }
    }

    /// Definite answers are replayed; authentication, throttling and temporary failures are not.
    static func isRecordable(_ status: Int) -> Bool {
        (200..<300).contains(status) || [400, 403, 404, 409, 413].contains(status)
    }

    static func isValidRequestID(_ text: String) -> Bool {
        (8...128).contains(text.count)
            && text.unicodeScalars.allSatisfy {
                CharacterSet.alphanumerics.contains($0) && $0.isASCII || "._:-".unicodeScalars.contains($0)
            }
    }

    static func fingerprint(_ request: APIRequest) -> String {
        var data = Data("\(request.method.rawValue) \(request.path)\n".utf8)
        for (key, value) in request.query.sorted(by: { $0.key < $1.key }) {
            data.append(Data("\(key)=\(value)\n".utf8))
        }
        if let body = request.body { data.append(body) }
        return Digests.sha256Hex(data)
    }

    static func name(of route: APIRoute) -> String {
        String(describing: route).split(separator: "(").first.map(String.init) ?? "route"
    }
}
