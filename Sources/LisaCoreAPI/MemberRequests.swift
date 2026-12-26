// How Core's `/v2` API reads a member request (R2 plan §5.1, R2-DEC-14): the two authentication proofs, strict query
// parameters, and typed refusals with a retry direction that never reveal secrets or owner content. A device's
// recovery after a restore presents the client certificate alone (RecoveryRequests.swift).

import Foundation
import LisaAPIContract
import LisaCoreLedger
import LisaCrypto
import LisaLogging
import LisaSyncProtocol

extension CoreDeviceAPI {
    // MARK: Authentication

    /// The installation a request authenticates as: its bearer credential and the TLS client certificate of its
    /// connection must both belong to one active member, and the certificate must hold a P-256 key and be within
    /// its validity. Loopback, a VPN address or a reverse proxy confers nothing.
    func authenticate(_ request: APIRequest, _ leaf: APIClientLeaf?, now: Int64) throws -> InstallationID {
        guard let authorization = request.header("Authorization") else {
            throw CoreLedgerError.unauthenticated("the request carries no device credential")
        }
        let parts = authorization.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].lowercased() == "bearer",
            let credential = try? CanonicalBase64URL.decode(String(parts[1]), byteCount: 32)
        else { throw CoreLedgerError.unauthenticated("the device credential is malformed") }
        return try ledger.authenticate(
            credential: credential, transportLeaf: try transportLeafDigest(leaf, now: now), nowMilliseconds: now)
    }

    /// The SHA-256 of the SPKI of the TLS client certificate that a request's connection presented, which the ledger
    /// looks for in Core's roster. The certificate must hold a P-256 key and be within its validity, whose start may
    /// lie ahead of Core's clock by the allowed skew.
    func transportLeafDigest(_ leaf: APIClientLeaf?, now: Int64) throws -> Data {
        guard let leaf else {
            throw CoreLedgerError.unauthenticated("the connection presented no client certificate")
        }
        let seconds = now / 1000
        guard leaf.notValidBefore <= seconds + settings.certificateClockSkewSeconds, seconds <= leaf.notValidAfter
        else { throw CoreLedgerError.unauthenticated("the client certificate is outside its validity; renew it") }
        let spki = Data(leaf.subjectPublicKeyInfo)
        guard (try? P256PublicKey(spkiDER: spki)) != nil else {
            throw CoreLedgerError.unauthenticated("the client certificate's key is not a P-256 key")
        }
        return Digests.sha256(spki)
    }

    // MARK: Refusals

    /// The typed refusal for `error`. Details never carry secrets; an unexpected failure is logged by its kind only.
    func refuse(_ error: any Error, _ request: APIRequest) -> APIResponse {
        let (code, detail) = Self.refusal(error)
        let route = Self.routeName(request.path)
        // A held Core refuses every request on purpose, so each refusal is no news to the owner.
        if code == .temporarilyUnavailable, (error as? CoreLedgerError) != .recoveryHeld {
            logger.warning("v2 request not served", ["route": .public(route), "error": .public(Self.kind(error))])
        } else {
            logger.debug("v2 request refused", ["route": .public(route), "code": .public(code.rawValue)])
        }
        let document = TransportErrorDocument(code: code, detail: detail)
        var headers = ["Content-Type": "application/json", "Cache-Control": "no-store"]
        if document.retry == .later { headers["Retry-After"] = "5" }
        if code == .unauthenticated { headers["WWW-Authenticate"] = "Bearer" }
        return APIResponse(status: code.httpStatus, headers: headers, body: document.canonicalBytes)
    }

    static func refusal(_ error: any Error) -> (ProtocolErrorCode, String) {
        switch error {
        case let error as CoreLedgerError:
            switch error {
            case .unauthenticated(let detail): (.unauthenticated, detail)
            case .revoked: (.revoked, error.description)
            case .forbidden(let detail): (.forbidden, detail)
            case .epochMismatch: (.epochMismatch, error.description)
            case .limitExceeded(let detail): (.limitExceeded, detail)
            case .invalidRequest(let detail): (.invalidValue, detail)
            case .admissionClosed, .recoveryHeld: (.temporarilyUnavailable, error.description)
            case .notInitialized, .alreadyInitialized, .signerUnavailable, .corrupt, .coreWriteRefused, .fenced:
                (.temporarilyUnavailable, "Core cannot serve this request now")
            }
        case let error as ProtocolError:
            (error.code, error.location.map { "\($0): \(error.detail)" } ?? error.detail)
        default:
            (.temporarilyUnavailable, "Core cannot serve this request now")
        }
    }

    /// The route `path` names, safe to log: a path Core does not serve is logged as `unknown`.
    static func routeName(_ path: String) -> String {
        Route(path)?.path ?? EnrollmentRoute(path)?.path ?? RecoveryRoute(path)?.path ?? "unknown"
    }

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

/// A request's query parameters, read strictly: a parameter a route does not define is refused.
struct Query {
    let values: [String: String]

    init(_ values: [String: String]) {
        self.values = values
    }

    func only(_ names: Set<String>) throws {
        if let unknown = values.keys.filter({ !names.contains($0) }).min() {
            throw ProtocolError(.unknownField, at: unknown, "the route does not define this parameter")
        }
    }

    func optional(_ name: String) throws -> String? { values[name] }

    func required(_ name: String) throws -> String {
        guard let value = values[name] else { throw ProtocolError(.missingField, at: name, "a required parameter") }
        return value
    }

    func scope() throws -> String {
        let scope = try required("scope")
        guard !scope.isEmpty, scope.utf8.count <= 64 else {
            throw ProtocolError(.invalidValue, at: "scope", "1–64 bytes")
        }
        return scope
    }

    func epoch() throws -> RecoveryEpoch { try RecoveryEpoch(text: try required("epoch")) }

    func position(_ name: String) throws -> LogPosition { try Self.position(name, try required(name)) }

    func optionalPosition(_ name: String) throws -> LogPosition? {
        try values[name].map { try Self.position(name, $0) }
    }

    /// The records a batch or page may carry: at most the batch bound, which is also the default.
    func limit(_ limits: ProtocolLimits) throws -> Int {
        guard let text = values["limit"] else { return limits.maximumBatchOperations }
        let value = try Self.integer("limit", text)
        guard value >= 1, value <= Int64(limits.maximumBatchOperations) else {
            throw ProtocolError(.invalidValue, at: "limit", "1 to \(limits.maximumBatchOperations) records")
        }
        return Int(value)
    }

    static func position(_ name: String, _ text: String) throws -> LogPosition {
        do {
            return try LogPosition(try integer(name, text))
        } catch let error as ProtocolError where error.location == name {
            throw error
        } catch {
            throw ProtocolError(.invalidValue, at: name, "a position is a non-negative integer")
        }
    }

    /// A decimal integer without sign, leading zeros or other characters.
    static func integer(_ name: String, _ text: String) throws -> Int64 {
        let digits = Array(text.utf8)
        guard !digits.isEmpty, digits.count <= 16, digits.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
            digits.count == 1 || digits[0] != 0x30, let value = Int64(text)
        else { throw ProtocolError(.invalidValue, at: name, "a decimal integer without sign or leading zeros") }
        return value
    }
}
