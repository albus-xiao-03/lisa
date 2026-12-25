// What a device holds while it enrolls and once it is enrolled (R2 plan §4.1, §4.3, §4.4): its new identity, the retry
// record of its one attempt, by an owner invitation or by an introduction, and the completion marker of its membership,
// and the ports through which the platform keeps them and reaches Core. The records hold secrets. They live only in
// the device's protected store (on Apple platforms, device-only Keychain items), never in a replica, a log,
// diagnostics or an export, and their descriptions name no secret.

import Foundation
import LisaAPIContract
import LisaCrypto
import LisaSyncProtocol
import LisaTrust

/// Opaque names of the candidate's protected keys, chosen by the platform so that it finds the same keys again after a
/// restart. Lisa stores them and hands them back unchanged.
public struct KeyReferences: Hashable, Sendable {
    public let signing: String
    public let transport: String
    public let export: String

    public init(signing: String, transport: String, export: String) throws {
        for (name, reference) in [("signing", signing), ("transport", transport), ("export", export)] {
            guard (1...256).contains(reference.utf8.count), reference.utf8.allSatisfy({ $0 >= 0x20 && $0 <= 0x7E })
            else { throw ProtocolError(.invalidValue, at: "key_references.\(name)", "1–256 printable ASCII bytes") }
        }
        self.signing = signing
        self.transport = transport
        self.export = export
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["export", "signing", "transport"])
        try self.init(
            signing: reader.string("signing", maximumBytes: 256),
            transport: reader.string("transport", maximumBytes: 256),
            export: reader.string("export", maximumBytes: 256))
    }

    var canonical: CanonicalValue {
        .object(["export": .string(export), "signing": .string(signing), "transport": .string(transport)])
    }
}

/// The new identity a device enrolls with, prepared by the platform before enrollment (plan §4.1): distinct
/// operation-signing, transport and export agreement keys, and the transport certificate that the platform's transport
/// presents. Only the signing key signs here; the others appear by their public keys.
public struct CandidateIdentity: Sendable {
    /// The largest transport certificate accepted.
    public static let maximumCertificateBytes = 16_384

    public let deviceClass: DeviceClass
    public let signer: any P256SigningKeyHandle
    public let transportKey: P256PublicKey
    /// The DER of the transport certificate. The request binds its SHA-256, and Core binds the certificate that the
    /// enrollment request's TLS connection presents.
    public let certificate: Data
    public let exportKey: P256PublicKey
    public let references: KeyReferences

    /// Refuses keys that are not distinct and a certificate that cannot be the transport key's: one that does not
    /// carry the key's exact SubjectPublicKeyInfo. Building and fully inspecting the certificate is the platform
    /// issuer's work (plan §4.1); Core checks the key on the TLS connection.
    public init(
        deviceClass: DeviceClass, signer: any P256SigningKeyHandle, transportKey: P256PublicKey, certificate: Data,
        exportKey: P256PublicKey, references: KeyReferences
    ) throws {
        guard Set([KeyID(signer.publicKey), KeyID(transportKey), KeyID(exportKey)]).count == 3 else {
            throw ProtocolError(.invalidValue, at: "identity", "signing, transport and export keys are distinct")
        }
        guard (1...Self.maximumCertificateBytes).contains(certificate.count) else {
            throw ProtocolError(.limitExceeded, at: "identity.certificate", "a certificate is 1 byte to 16 KiB")
        }
        guard Data(certificate).range(of: transportKey.spkiDER) != nil else {
            throw ProtocolError(
                .bindingMismatch, at: "identity.certificate", "the certificate does not carry the transport key")
        }
        self.deviceClass = deviceClass
        self.signer = signer
        self.transportKey = transportKey
        self.certificate = Data(certificate)
        self.exportKey = exportKey
        self.references = references
    }
}

/// Where a device reaches Core, and the server keys it accepts there.
public struct CoreEndpoint: Hashable, Sendable {
    /// `https://host[:port]`.
    public let origin: String
    /// SHA-256 digests of the accepted server keys' SubjectPublicKeyInfo, the current key first.
    public let pins: [Data]

    public init(origin: String, pins: [Data]) throws {
        try OwnerTextValidation.validateOrigin(origin, at: "endpoint.origin")
        guard !pins.isEmpty, pins.allSatisfy({ $0.count == 32 }) else {
            throw ProtocolError(.invalidValue, at: "endpoint.pins", "one or more 32-byte pins")
        }
        self.origin = origin
        self.pins = pins.map { Data($0) }
    }
}

/// Builds the transports through which a device reaches Core.
public protocol CoreTransportFactory: Sendable {
    /// A transport to `endpoint.origin` that presents the client certificate of the transport key `references`
    /// names. On every connection, reconnections included, it accepts only a server for the origin's host whose key
    /// one of `endpoint.pins` names (``CorePinPolicy``); anything else fails before a request byte is sent.
    func transport(to endpoint: CoreEndpoint, presenting references: KeyReferences) throws -> any APITransport
}

/// The device's protected store for enrollment: one attempt record and one membership record, each kept whole. Each
/// call is one atomic step, and a store replaces the item. On Apple platforms these are non-synchronizable,
/// device-only Keychain items.
public protocol EnrollmentVault: Sendable {
    func attempt() throws -> Data?
    func storeAttempt(_ record: Data) throws
    func removeAttempt() throws
    func membership() throws -> Data?
    func storeMembership(_ record: Data) throws
}

/// The bounds a stored record is decoded within: a membership carries Core's result and a trust update.
let enrollmentRecordLimits = CanonicalJSONLimits(
    maximumBytes: 2 * ProtocolLimits.standard.controlJSON.maximumBytes, maximumDepth: 8, maximumArrayElements: 16,
    maximumObjectFields: 32)

/// Why an attempt ended without membership. A closed attempt keeps no secret.
public enum EnrollmentClosure: Hashable, Sendable {
    /// Cancelled before Core consumed a request, by the owner or by this device.
    case cancelled
    /// The invitation expired before Core consumed a request.
    case expired
    /// Too many failed attempts invalidated the invitation.
    case invalidated
    /// Another request used the invitation.
    case usedByAnotherRequest
    /// Core no longer holds this request's result.
    case purged
    /// Core refused this request for its content, so the same bytes cannot succeed. A new attempt may start from the
    /// owner text while the invitation lasts.
    case refused(ProtocolErrorCode)
    /// The recovery window ended without a known outcome. If Core admitted the request, the device shows as never
    /// seen at Core, and the owner revokes it.
    case unresolved
    /// Core had admitted the request before the cancellation reached it. This device does not use the membership; the
    /// owner revokes its installation.
    case committedBeforeCancellation
    /// Core admitted the request, but the membership was revoked before this device completed pairing.
    case revoked
    /// The owner rejected the introduction at Core.
    case rejected

    static let names: [String: EnrollmentClosure] = [
        "cancelled": .cancelled, "expired": .expired, "invalidated": .invalidated,
        "used_by_another_request": .usedByAnotherRequest, "purged": .purged, "unresolved": .unresolved,
        "committed_before_cancellation": .committedBeforeCancellation, "revoked": .revoked, "rejected": .rejected,
    ]

    var name: String {
        switch self {
        case .cancelled: "cancelled"
        case .expired: "expired"
        case .invalidated: "invalidated"
        case .usedByAnotherRequest: "used_by_another_request"
        case .purged: "purged"
        case .refused: "refused"
        case .unresolved: "unresolved"
        case .committedBeforeCancellation: "committed_before_cancellation"
        case .revoked: "revoked"
        case .rejected: "rejected"
        }
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["reason"], optional: ["code"])
        let reason = try reader.string("reason", maximumBytes: 64)
        if reason == "refused" {
            _ = try FieldReader(value, at: path, required: ["code", "reason"])
            self = .refused(try reader.enumeration("code", as: ProtocolErrorCode.self))
        } else if let closure = Self.names[reason], !reader.has("code") {
            self = closure
        } else {
            throw ProtocolError(.invalidValue, at: "\(path).reason", "unknown closure")
        }
    }

    var canonical: CanonicalValue {
        if case .refused(let code) = self {
            return .object(["code": .string(code.rawValue), "reason": .string(name)])
        }
        return .object(["reason": .string(name)])
    }
}

/// The retry record of a device's one enrollment attempt (plan §4.4 "Prepared → possibly submitted"): the exact
/// signed request and the credential while the attempt is open, the expected bindings and the verified TLS material
/// it was prepared for, and, once closed, only non-secret status.
///
/// An attempt by an introduction keeps the same fields: its enrollment ID holds the pairing session, which is the
/// introduction's identity; its origin, pin and Core key come from the transcript both parties approved; and its
/// invitation expiry is the introduction's.
public struct EnrollmentAttempt: CanonicalMessage, Hashable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable
{
    public static let messageName = "enrollment_attempt"
    /// How long after the invitation's or the introduction's expiry an attempt may still recover an existing outcome.
    public static let recoveryWindowMilliseconds: Int64 = 86_400_000
    /// The largest signed request or result a record keeps, so that every record made can be read back.
    public static let maximumMessageBytes = 65_536

    /// What the attempt proves its right to enroll with.
    public enum Kind: String, Hashable, Sendable, CaseIterable {
        /// The owner's invitation: its token and Core's challenge. A record without a kind is one.
        case bootstrap
        /// A member's introduction from a pairing that both devices approved.
        case introduction
    }

    public enum Phase: String, Hashable, Sendable, CaseIterable {
        /// Prepared and stored; never sent, so Core cannot have it.
        case prepared
        /// Possibly sent: only the identical bytes are sent again.
        case submitted
        /// Core's verified result is staged; pairing completes after trust is verified.
        case committed
        /// A cancellation waits to reach Core; nothing else is sent.
        case cancelling
        /// Ended without membership; the secrets are gone.
        case closed
    }

    public let phase: Phase
    public let kind: Kind
    public let enrollmentID: EnrollmentID
    public let dataset: DatasetID
    public let origin: String
    /// The SHA-256 pin of Core's HTTPS key that the owner text names, or the transcript's first pin.
    public let leafPin: Data
    /// The Core signing key that the owner text or the transcript names: the request's issuer and the anchor of first
    /// trust.
    public let coreKey: P256PublicKey
    /// The expiry of the invitation or of the introduction: after it, Core admits no request it does not hold yet.
    public let invitationExpiresMilliseconds: Int64
    public let installation: InstallationID
    public let name: String
    public let deviceClass: DeviceClass
    public let signingKey: P256PublicKey
    public let transportKey: P256PublicKey
    public let exportKey: P256PublicKey
    public let references: KeyReferences
    /// The digest of the exact signed request, which every retry, query and result binds.
    public let requestDigest: Digest256
    /// The exact signed request, which carries the token; absent once closed.
    public let request: Data?
    /// The new device credential; absent once closed.
    public let credential: Data?
    /// Core's result, verified and staged; present exactly while committed.
    public let result: Data?
    /// Why the attempt ended; present exactly while closed.
    public let closure: EnrollmentClosure?
    public let updatedMilliseconds: Int64

    init(
        phase: Phase, kind: Kind, enrollmentID: EnrollmentID, dataset: DatasetID, origin: String, leafPin: Data,
        coreKey: P256PublicKey, invitationExpiresMilliseconds: Int64, installation: InstallationID, name: String,
        deviceClass: DeviceClass, signingKey: P256PublicKey, transportKey: P256PublicKey, exportKey: P256PublicKey,
        references: KeyReferences, requestDigest: Digest256, request: Data?, credential: Data?, result: Data?,
        closure: EnrollmentClosure?, updatedMilliseconds: Int64
    ) throws {
        guard (phase == .closed) == (closure != nil), (phase == .committed) == (result != nil) else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "the phase does not match the record's contents")
        }
        guard (phase == .closed) == (request == nil), (request == nil) == (credential == nil),
            credential.map({ $0.count == 32 }) ?? true
        else { throw ProtocolError(.invalidValue, at: Self.messageName, "an open attempt holds its request") }
        guard (request?.count ?? 0) <= Self.maximumMessageBytes, (result?.count ?? 0) <= Self.maximumMessageBytes else {
            throw ProtocolError(.limitExceeded, at: Self.messageName, "a request or result is at most 64 KiB")
        }
        try OwnerTextValidation.validateOrigin(origin, at: "\(Self.messageName).origin")
        guard leafPin.count == 32, !name.isEmpty, name.utf8.count <= 64 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "malformed pin or name")
        }
        if let request {
            let signed = try SignedEnrollmentRequest(
                canonicalBytes: request, limits: ProtocolLimits.standard.controlJSON)
            let body = signed.body
            guard signed.requestDigest.matches(requestDigest), body.attempt == enrollmentID.bytes,
                body.dataset == dataset, body.installation == installation, body.signingKey == signingKey,
                body.transportKey == transportKey, body.exportKey == exportKey, body.issuer == KeyID(coreKey),
                body.leafPin == leafPin, credential.map({ Digests.sha256($0) == body.credentialVerifier }) ?? false
            else {
                throw ProtocolError(.bindingMismatch, at: Self.messageName, "the request does not match the record")
            }
            switch (kind, body.proof) {
            case (.bootstrap, .bootstrap):
                break
            case (.introduction, .introduction(let introduction, let transcript, _, _)):
                guard transcript.session.bytes == enrollmentID.bytes,
                    introduction.body.expiresMilliseconds == invitationExpiresMilliseconds
                else {
                    throw ProtocolError(
                        .bindingMismatch, at: Self.messageName, "the introduction does not match the record")
                }
            default:
                throw ProtocolError(.bindingMismatch, at: Self.messageName, "the request proves another kind")
            }
        }
        self.phase = phase
        self.kind = kind
        self.enrollmentID = enrollmentID
        self.dataset = dataset
        self.origin = origin
        self.leafPin = Data(leafPin)
        self.coreKey = coreKey
        self.invitationExpiresMilliseconds = invitationExpiresMilliseconds
        self.installation = installation
        self.name = name
        self.deviceClass = deviceClass
        self.signingKey = signingKey
        self.transportKey = transportKey
        self.exportKey = exportKey
        self.references = references
        self.requestDigest = requestDigest
        self.request = request.map { Data($0) }
        self.credential = credential.map { Data($0) }
        self.result = result.map { Data($0) }
        self.closure = closure
        self.updatedMilliseconds = updatedMilliseconds
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "class", "core_key", "dataset", "enrollment_id", "export_key", "installation", "invitation_expires_ms",
                "key_references", "leaf_pin", "name", "origin", "phase", "request_digest", "signing_key",
                "transport_key", "updated_ms",
            ],
            optional: ["closure", "credential", "kind", "request", "result"])
        // Only an introduction names its kind, so that a first-bootstrap record keeps the form it always had.
        if reader.has("kind"), try reader.string("kind", maximumBytes: 16) != Kind.introduction.rawValue {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).kind", "unknown attempt kind")
        }
        try self.init(
            phase: reader.enumeration("phase", as: Phase.self), kind: reader.has("kind") ? .introduction : .bootstrap,
            enrollmentID: reader.id("enrollment_id", as: EnrollmentID.self),
            dataset: reader.id("dataset", as: DatasetID.self), origin: reader.string("origin", maximumBytes: 256),
            leafPin: reader.bytes("leaf_pin", count: 32), coreKey: reader.publicKey("core_key"),
            invitationExpiresMilliseconds: reader.instant("invitation_expires_ms"),
            installation: reader.id("installation", as: InstallationID.self),
            name: reader.string("name", maximumBytes: 64),
            deviceClass: reader.enumeration("class", as: DeviceClass.self),
            signingKey: reader.publicKey("signing_key"), transportKey: reader.publicKey("transport_key"),
            exportKey: reader.publicKey("export_key"),
            references: KeyReferences(
                canonical: reader.object("key_references"), at: "\(Self.messageName).key_references"),
            requestDigest: reader.digest("request_digest"),
            request: reader.has("request") ? reader.bytes("request", maximumCount: Self.maximumMessageBytes) : nil,
            credential: reader.has("credential") ? reader.bytes("credential", count: 32) : nil,
            result: reader.has("result") ? reader.bytes("result", maximumCount: Self.maximumMessageBytes) : nil,
            closure: reader.has("closure")
                ? EnrollmentClosure(canonical: reader.object("closure"), at: "\(Self.messageName).closure") : nil,
            updatedMilliseconds: reader.instant("updated_ms"))
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("class", .string(deviceClass.rawValue))
        builder.setIfPresent("closure", closure?.canonical)
        builder.set("core_key", .key(coreKey))
        builder.setIfPresent("credential", credential.map { .bytes($0) })
        builder.set("dataset", .id(dataset))
        builder.set("enrollment_id", .id(enrollmentID))
        builder.set("export_key", .key(exportKey))
        builder.set("installation", .id(installation))
        builder.set("invitation_expires_ms", .integer(invitationExpiresMilliseconds))
        builder.set("key_references", references.canonical)
        builder.setIfPresent("kind", kind == .introduction ? .string(kind.rawValue) : nil)
        builder.set("leaf_pin", .bytes(leafPin))
        builder.set("name", .string(name))
        builder.set("origin", .string(origin))
        builder.set("phase", .string(phase.rawValue))
        builder.setIfPresent("request", request.map { .bytes($0) })
        builder.set("request_digest", .digest(requestDigest))
        builder.setIfPresent("result", result.map { .bytes($0) })
        builder.set("signing_key", .key(signingKey))
        builder.set("transport_key", .key(transportKey))
        builder.set("updated_ms", .integer(updatedMilliseconds))
        return builder.object
    }

    /// Until when the identical request may be sent to recover an existing outcome: a day after the invitation's or
    /// the introduction's expiry.
    public var recoveryDeadlineMilliseconds: Int64 {
        let (deadline, overflow) = invitationExpiresMilliseconds.addingReportingOverflow(
            Self.recoveryWindowMilliseconds)
        return overflow ? .max : deadline
    }

    /// The endpoint the attempt was prepared for: the owner text's or the transcript's origin, and the single pin the
    /// request names.
    public var endpoint: CoreEndpoint {
        // Both were validated when the record was made.
        try! CoreEndpoint(origin: origin, pins: [leafPin])
    }

    public var description: String {
        "enrollment attempt \(enrollmentID.text) for installation \(installation.text): \(phase.rawValue)"
    }

    public var debugDescription: String { description }

    /// Reflection shows no field, so that generic diagnostics print no secret.
    public var customMirror: Mirror { Mirror(self, children: [:]) }

    /// The same attempt in `phase`, updated at `now`.
    func moved(to phase: Phase, result: Data? = nil, nowMilliseconds now: Int64) throws -> EnrollmentAttempt {
        try EnrollmentAttempt(
            phase: phase, kind: kind, enrollmentID: enrollmentID, dataset: dataset, origin: origin, leafPin: leafPin,
            coreKey: coreKey, invitationExpiresMilliseconds: invitationExpiresMilliseconds, installation: installation,
            name: name, deviceClass: deviceClass, signingKey: signingKey, transportKey: transportKey,
            exportKey: exportKey, references: references, requestDigest: requestDigest, request: request,
            credential: credential, result: result, closure: nil, updatedMilliseconds: now)
    }

    /// The same attempt closed for `closure`, without its request, credential or result.
    func closed(_ closure: EnrollmentClosure, nowMilliseconds now: Int64) throws -> EnrollmentAttempt {
        try EnrollmentAttempt(
            phase: .closed, kind: kind, enrollmentID: enrollmentID, dataset: dataset, origin: origin, leafPin: leafPin,
            coreKey: coreKey, invitationExpiresMilliseconds: invitationExpiresMilliseconds, installation: installation,
            name: name, deviceClass: deviceClass, signingKey: signingKey, transportKey: transportKey,
            exportKey: exportKey, references: references, requestDigest: requestDigest, request: nil,
            credential: nil, result: nil, closure: closure, updatedMilliseconds: now)
    }
}

/// The completion marker of a device's enrollment (plan §4.4 "Result → paired"): what the device needs as a member,
/// published once after the result and trust were verified, and bound to the exact request.
public struct EnrolledMembership: CanonicalMessage, Hashable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable
{
    public static let messageName = "enrolled_membership"
    /// The largest trust update a membership keeps: the largest control message.
    public static let maximumTrustBytes = ProtocolLimits.standard.controlJSON.maximumBytes

    public let dataset: DatasetID
    public let installation: InstallationID
    public let device: MemberDeviceID
    public let name: String
    public let deviceClass: DeviceClass
    /// The Core signing key that the owner text named: the anchor every later trust check starts from.
    public let coreKey: P256PublicKey
    /// The device's 256-bit credential for member requests.
    public let credential: Data
    public let signingKey: P256PublicKey
    public let transportKey: P256PublicKey
    public let exportKey: P256PublicKey
    public let references: KeyReferences
    public let requestDigest: Digest256
    /// Core's signed result, exact bytes.
    public let result: Data
    /// The trust update verified at pairing, exact bytes.
    public let trust: Data
    public let pairedMilliseconds: Int64

    init(
        dataset: DatasetID, installation: InstallationID, device: MemberDeviceID, name: String,
        deviceClass: DeviceClass, coreKey: P256PublicKey, credential: Data, signingKey: P256PublicKey,
        transportKey: P256PublicKey, exportKey: P256PublicKey, references: KeyReferences, requestDigest: Digest256,
        result: Data, trust: Data, pairedMilliseconds: Int64
    ) throws {
        guard credential.count == 32, !name.isEmpty, name.utf8.count <= 64, !result.isEmpty, !trust.isEmpty else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "malformed credential, name, result or trust")
        }
        guard result.count <= EnrollmentAttempt.maximumMessageBytes, trust.count <= Self.maximumTrustBytes else {
            throw ProtocolError(.limitExceeded, at: Self.messageName, "the result or the trust update is too large")
        }
        self.dataset = dataset
        self.installation = installation
        self.device = device
        self.name = name
        self.deviceClass = deviceClass
        self.coreKey = coreKey
        self.credential = Data(credential)
        self.signingKey = signingKey
        self.transportKey = transportKey
        self.exportKey = exportKey
        self.references = references
        self.requestDigest = requestDigest
        self.result = Data(result)
        self.trust = Data(trust)
        self.pairedMilliseconds = pairedMilliseconds
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "class", "core_key", "credential", "dataset", "device", "export_key", "installation", "key_references",
                "name", "paired_ms", "request_digest", "result", "signing_key", "transport_key", "trust",
            ])
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self),
            installation: reader.id("installation", as: InstallationID.self),
            device: reader.id("device", as: MemberDeviceID.self), name: reader.string("name", maximumBytes: 64),
            deviceClass: reader.enumeration("class", as: DeviceClass.self), coreKey: reader.publicKey("core_key"),
            credential: reader.bytes("credential", count: 32), signingKey: reader.publicKey("signing_key"),
            transportKey: reader.publicKey("transport_key"), exportKey: reader.publicKey("export_key"),
            references: KeyReferences(
                canonical: reader.object("key_references"), at: "\(Self.messageName).key_references"),
            requestDigest: reader.digest("request_digest"),
            result: reader.bytes("result", maximumCount: EnrollmentAttempt.maximumMessageBytes),
            trust: reader.bytes("trust", maximumCount: Self.maximumTrustBytes),
            pairedMilliseconds: reader.instant("paired_ms"))
    }

    public var canonical: CanonicalValue {
        .object([
            "class": .string(deviceClass.rawValue), "core_key": .key(coreKey), "credential": .bytes(credential),
            "dataset": .id(dataset), "device": .id(device), "export_key": .key(exportKey),
            "installation": .id(installation), "key_references": references.canonical, "name": .string(name),
            "paired_ms": .integer(pairedMilliseconds), "request_digest": .digest(requestDigest),
            "result": .bytes(result),
            "signing_key": .key(signingKey), "transport_key": .key(transportKey), "trust": .bytes(trust),
        ])
    }

    /// The trust verified at pairing, established again from the owner text's Core key. The engine starts from it;
    /// later updates replace it under the engine's rules.
    public func verifiedTrust(limits: ProtocolLimits = .standard) throws -> VerifiedTrust {
        try TrustEvaluator.establish(
            anchor: coreKey, dataset: dataset, update: TrustUpdate(canonicalBytes: trust, limits: limits.controlJSON))
    }

    public var description: String {
        "enrolled membership of installation \(installation.text) as device \(device.text)"
    }

    public var debugDescription: String { description }

    /// Reflection shows no field, so that generic diagnostics print no secret.
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}
