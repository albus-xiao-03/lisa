// Enrollment messages: Core's bootstrap challenge, the candidate's exact signed request, the pending-consent
// response, the result, and proof-bound status and cancellation (R2 plan §4.2, §4.4).

import Foundation
import LisaCrypto

/// Core's token-free challenge on the authenticated first-bootstrap path; its identity is bound into the request.
public struct BootstrapChallengeBody: SignedBody, Hashable {
    public static let messageName = "bootstrap_challenge"
    public static let purpose = SigningPurpose.bootstrapChallenge

    public let challenge: ChallengeID
    public let enrollmentID: EnrollmentID
    public let dataset: DatasetID
    public let nonce: Data
    public let expiresMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        challenge: ChallengeID, enrollmentID: EnrollmentID, dataset: DatasetID, nonce: Data, expiresMilliseconds: Int64,
        signerKeyID: KeyID
    ) throws {
        guard nonce.count == 32 else { throw ProtocolError(.invalidValue, at: "bootstrap_challenge.nonce", "32 bytes") }
        self.challenge = challenge
        self.enrollmentID = enrollmentID
        self.dataset = dataset
        self.nonce = Data(nonce)
        self.expiresMilliseconds = expiresMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: ["challenge", "dataset", "enrollment_id", "expires_ms", "key_id", "nonce"])
        try self.init(
            challenge: reader.id("challenge", as: ChallengeID.self),
            enrollmentID: reader.id("enrollment_id", as: EnrollmentID.self),
            dataset: reader.id("dataset", as: DatasetID.self), nonce: reader.bytes("nonce", count: 32),
            expiresMilliseconds: reader.instant("expires_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "challenge": .id(challenge), "dataset": .id(dataset), "enrollment_id": .id(enrollmentID),
            "expires_ms": .integer(expiresMilliseconds), "key_id": .keyID(signerKeyID), "nonce": .bytes(nonce),
        ])
    }
}

/// How a candidate proves it may enroll.
public enum EnrollmentProof: Hashable, Sendable {
    /// First bootstrap: the owner text's token and Core's challenge.
    case bootstrap(token: Data, challenge: ChallengeID)
    /// Pairing: the presenter's signed introduction, the transcript both parties approved, and both confirmations
    /// over it. Core checks the confirmations, and that the introduction names the transcript's candidate, against
    /// the transcript itself.
    case introduction(
        SignedIntroduction, transcript: PairingTranscript, displayConfirmation: PairingConfirmation,
        scannerConfirmation: PairingConfirmation)

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(
            value, at: path, required: ["kind"],
            optional: [
                "challenge", "display_confirmation", "introduction", "scanner_confirmation", "token", "transcript",
            ])
        switch try reader.string("kind", maximumBytes: 16) {
        case "bootstrap":
            _ = try FieldReader(value, at: path, required: ["challenge", "kind", "token"])
            self = .bootstrap(
                token: try reader.bytes("token", count: 32), challenge: try reader.id("challenge", as: ChallengeID.self)
            )
        case "introduction":
            _ = try FieldReader(
                value, at: path,
                required: ["display_confirmation", "introduction", "kind", "scanner_confirmation", "transcript"])
            self = .introduction(
                try SignedIntroduction(canonical: reader.object("introduction")),
                transcript: try PairingTranscript(canonical: reader.object("transcript")),
                displayConfirmation: try PairingConfirmation(canonical: reader.object("display_confirmation")),
                scannerConfirmation: try PairingConfirmation(canonical: reader.object("scanner_confirmation")))
        default:
            throw ProtocolError(.invalidValue, at: "\(path).kind", "unknown proof kind")
        }
    }

    var canonical: CanonicalValue {
        switch self {
        case .bootstrap(let token, let challenge):
            .object(["challenge": .id(challenge), "kind": .string("bootstrap"), "token": .bytes(token)])
        case .introduction(let introduction, let transcript, let display, let scanner):
            .object([
                "display_confirmation": display.canonical, "introduction": introduction.canonical,
                "kind": .string("introduction"), "scanner_confirmation": scanner.canonical,
                "transcript": transcript.canonical,
            ])
        }
    }
}

/// The candidate's request, signed with its new operation-signing key. It is persisted once with its signature and
/// retried byte for byte; it is never re-signed.
public struct EnrollmentRequestBody: SignedBody, Hashable {
    public static let messageName = "enrollment_request"
    public static let purpose = SigningPurpose.enrollmentRequest

    /// The enrollment ID for first bootstrap, or the pairing session for an introduction.
    public let attempt: Data
    public let dataset: DatasetID
    public let issuer: KeyID
    public let mode: TrustMode
    public let leafPin: Data
    public let caDigest: Data?
    public let installation: InstallationID
    public let incarnation: IncarnationID
    public let name: String
    public let deviceClass: DeviceClass
    public let signingKey: P256PublicKey
    public let transportKey: P256PublicKey
    /// SHA-256 of the production transport certificate DER.
    public let certificateDigest: Data
    public let exportKey: P256PublicKey
    /// SHA-256 of the new 256-bit device credential; the credential itself never leaves the device.
    public let credentialVerifier: Data
    public let proof: EnrollmentProof
    public let requestedMilliseconds: Int64

    public var signerKeyID: KeyID { KeyID(signingKey) }

    public init(
        attempt: Data, dataset: DatasetID, issuer: KeyID, mode: TrustMode, leafPin: Data, caDigest: Data?,
        installation: InstallationID, incarnation: IncarnationID, name: String, deviceClass: DeviceClass,
        signingKey: P256PublicKey, transportKey: P256PublicKey, certificateDigest: Data, exportKey: P256PublicKey,
        credentialVerifier: Data, proof: EnrollmentProof, requestedMilliseconds: Int64
    ) throws {
        guard attempt.count == 16, leafPin.count == 32, certificateDigest.count == 32, credentialVerifier.count == 32,
            (mode == .ca) == (caDigest != nil), caDigest.map({ $0.count == 32 }) ?? true
        else { throw ProtocolError(.invalidValue, at: Self.messageName, "malformed attempt, pins or digests") }
        guard !name.isEmpty, name.utf8.count <= 64 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).name", "1–64 bytes")
        }
        guard Set([KeyID(signingKey), KeyID(transportKey), KeyID(exportKey)]).count == 3 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "signing, transport and export keys are distinct")
        }
        if case .bootstrap(let token, _) = proof, token.count != 32 {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).proof.token", "32 bytes")
        }
        self.attempt = Data(attempt)
        self.dataset = dataset
        self.issuer = issuer
        self.mode = mode
        self.leafPin = Data(leafPin)
        self.caDigest = caDigest.map { Data($0) }
        self.installation = installation
        self.incarnation = incarnation
        self.name = name
        self.deviceClass = deviceClass
        self.signingKey = signingKey
        self.transportKey = transportKey
        self.certificateDigest = Data(certificateDigest)
        self.exportKey = exportKey
        self.credentialVerifier = Data(credentialVerifier)
        self.proof = proof
        self.requestedMilliseconds = requestedMilliseconds
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "attempt", "certificate_sha256", "class", "credential_verifier", "dataset", "export_key", "incarnation",
                "installation", "issuer", "leaf_pin", "mode", "name", "proof", "requested_ms", "signing_key",
                "transport_key",
            ],
            optional: ["ca_digest"])
        try self.init(
            attempt: reader.bytes("attempt", count: 16), dataset: reader.id("dataset", as: DatasetID.self),
            issuer: reader.keyID("issuer"), mode: reader.enumeration("mode", as: TrustMode.self),
            leafPin: reader.bytes("leaf_pin", count: 32),
            caDigest: reader.has("ca_digest") ? reader.bytes("ca_digest", count: 32) : nil,
            installation: reader.id("installation", as: InstallationID.self),
            incarnation: reader.id("incarnation", as: IncarnationID.self),
            name: reader.string("name", maximumBytes: 64),
            deviceClass: reader.enumeration("class", as: DeviceClass.self), signingKey: reader.publicKey("signing_key"),
            transportKey: reader.publicKey("transport_key"),
            certificateDigest: reader.bytes("certificate_sha256", count: 32), exportKey: reader.publicKey("export_key"),
            credentialVerifier: reader.bytes("credential_verifier", count: 32),
            proof: EnrollmentProof(canonical: reader.object("proof"), at: "\(Self.messageName).proof"),
            requestedMilliseconds: reader.instant("requested_ms"))
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("attempt", .bytes(attempt))
        builder.setIfPresent("ca_digest", caDigest.map { .bytes($0) })
        builder.set("certificate_sha256", .bytes(certificateDigest))
        builder.set("class", .string(deviceClass.rawValue))
        builder.set("credential_verifier", .bytes(credentialVerifier))
        builder.set("dataset", .id(dataset))
        builder.set("export_key", .key(exportKey))
        builder.set("incarnation", .id(incarnation))
        builder.set("installation", .id(installation))
        builder.set("issuer", .keyID(issuer))
        builder.set("leaf_pin", .bytes(leafPin))
        builder.set("mode", .string(mode.rawValue))
        builder.set("name", .string(name))
        builder.set("proof", proof.canonical)
        builder.set("requested_ms", .integer(requestedMilliseconds))
        builder.set("signing_key", .key(signingKey))
        builder.set("transport_key", .key(transportKey))
        return builder.object
    }
}

public typealias SignedEnrollmentRequest = SignedMessage<EnrollmentRequestBody>

extension SignedMessage where Body == EnrollmentRequestBody {
    /// The digest of the exact signed request, signature included, that the result and every retry bind.
    public var requestDigest: Digest256 { exactDigest(purpose: .enrollmentRequestDigest) }
}

/// Core's committed enrollment result.
public struct EnrollmentResultBody: SignedBody, Hashable {
    public static let messageName = "enrollment_result"
    public static let purpose = SigningPurpose.enrollmentResult

    public let requestDigest: Digest256
    public let attempt: Data
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let installation: InstallationID
    public let device: MemberDeviceID
    /// The candidate's signing, transport and export keys, as granted.
    public let signingKeyID: KeyID
    public let transportKeyID: KeyID
    public let exportKeyID: KeyID
    public let certificateDigest: Data
    public let rosterVersion: Int64
    public let rosterDigest: Digest256
    public let capabilities: [String]
    public let issuedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        requestDigest: Digest256, attempt: Data, dataset: DatasetID, epoch: RecoveryEpoch, installation: InstallationID,
        device: MemberDeviceID, signingKeyID: KeyID, transportKeyID: KeyID, exportKeyID: KeyID, certificateDigest: Data,
        rosterVersion: Int64, rosterDigest: Digest256, capabilities: [String], issuedMilliseconds: Int64,
        signerKeyID: KeyID
    ) throws {
        guard attempt.count == 16, certificateDigest.count == 32, rosterVersion >= 1 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "malformed attempt, digest or roster version")
        }
        guard capabilities == capabilities.sorted(), Set(capabilities).count == capabilities.count,
            capabilities.allSatisfy(CanonicalJSON.isValidKey)
        else { throw ProtocolError(.invalidValue, at: "\(Self.messageName).capabilities", "sorted distinct names") }
        self.requestDigest = requestDigest
        self.attempt = Data(attempt)
        self.dataset = dataset
        self.epoch = epoch
        self.installation = installation
        self.device = device
        self.signingKeyID = signingKeyID
        self.transportKeyID = transportKeyID
        self.exportKeyID = exportKeyID
        self.certificateDigest = Data(certificateDigest)
        self.rosterVersion = rosterVersion
        self.rosterDigest = rosterDigest
        self.capabilities = capabilities
        self.issuedMilliseconds = issuedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "attempt", "capabilities", "certificate_sha256", "dataset", "device", "epoch", "export_key_id",
                "installation", "issued_ms", "key_id", "request_digest", "roster_digest", "roster_version",
                "signing_key_id", "transport_key_id",
            ])
        try self.init(
            requestDigest: reader.digest("request_digest"), attempt: reader.bytes("attempt", count: 16),
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            installation: reader.id("installation", as: InstallationID.self),
            device: reader.id("device", as: MemberDeviceID.self), signingKeyID: reader.keyID("signing_key_id"),
            transportKeyID: reader.keyID("transport_key_id"), exportKeyID: reader.keyID("export_key_id"),
            certificateDigest: reader.bytes("certificate_sha256", count: 32),
            rosterVersion: reader.integer("roster_version", in: 1...CanonicalValue.maximumIntegerMagnitude),
            rosterDigest: reader.digest("roster_digest"),
            capabilities: reader.sortedStrings("capabilities", maximumCount: 32, maximumBytes: 64),
            issuedMilliseconds: reader.instant("issued_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "attempt": .bytes(attempt), "capabilities": .strings(capabilities),
            "certificate_sha256": .bytes(certificateDigest), "dataset": .id(dataset), "device": .id(device),
            "epoch": .id(epoch), "export_key_id": .keyID(exportKeyID), "installation": .id(installation),
            "issued_ms": .integer(issuedMilliseconds), "key_id": .keyID(signerKeyID),
            "request_digest": .digest(requestDigest), "roster_digest": .digest(rosterDigest),
            "roster_version": .integer(rosterVersion), "signing_key_id": .keyID(signingKeyID),
            "transport_key_id": .keyID(transportKeyID),
        ])
    }

    /// Whether this result answers exactly `request`: digest, attempt, dataset, installation and every key.
    public func binds(_ request: SignedEnrollmentRequest) -> Bool {
        let body = request.body
        return requestDigest.matches(request.requestDigest) && attempt == body.attempt && dataset == body.dataset
            && installation == body.installation && signingKeyID == KeyID(body.signingKey)
            && transportKeyID == KeyID(body.transportKey) && exportKeyID == KeyID(body.exportKey)
            && certificateDigest == body.certificateDigest
    }
}

public typealias SignedEnrollmentResult = SignedMessage<EnrollmentResultBody>

/// Core's bound response that an introduction waits for separate owner approval. It is distinct from a result and
/// grants nothing.
public struct EnrollmentPendingBody: SignedBody, Hashable {
    public static let messageName = "enrollment_pending"
    public static let purpose = SigningPurpose.enrollmentPending

    public let requestDigest: Digest256
    public let attempt: Data
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let pendingVersion: Int64
    /// The original introduction deadline; approval after it cannot consume the introduction.
    public let deadlineMilliseconds: Int64
    public let issuedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        requestDigest: Digest256, attempt: Data, dataset: DatasetID, epoch: RecoveryEpoch, pendingVersion: Int64,
        deadlineMilliseconds: Int64, issuedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard attempt.count == 16, pendingVersion >= 1 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "malformed attempt or version")
        }
        self.requestDigest = requestDigest
        self.attempt = Data(attempt)
        self.dataset = dataset
        self.epoch = epoch
        self.pendingVersion = pendingVersion
        self.deadlineMilliseconds = deadlineMilliseconds
        self.issuedMilliseconds = issuedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "attempt", "dataset", "deadline_ms", "epoch", "issued_ms", "key_id", "pending_version",
                "request_digest",
                "state",
            ])
        guard try reader.string("state", maximumBytes: 32) == "waiting_for_owner_approval" else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).state", "unexpected state")
        }
        try self.init(
            requestDigest: reader.digest("request_digest"), attempt: reader.bytes("attempt", count: 16),
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            pendingVersion: reader.integer("pending_version", in: 1...CanonicalValue.maximumIntegerMagnitude),
            deadlineMilliseconds: reader.instant("deadline_ms"), issuedMilliseconds: reader.instant("issued_ms"),
            signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "attempt": .bytes(attempt), "dataset": .id(dataset), "deadline_ms": .integer(deadlineMilliseconds),
            "epoch": .id(epoch), "issued_ms": .integer(issuedMilliseconds), "key_id": .keyID(signerKeyID),
            "pending_version": .integer(pendingVersion), "request_digest": .digest(requestDigest),
            "state": .string("waiting_for_owner_approval"),
        ])
    }
}

public typealias SignedEnrollmentPending = SignedMessage<EnrollmentPendingBody>

/// What a candidate asks about its own attempt without membership.
public enum EnrollmentQuery: String, Hashable, Sendable {
    case status
    case cancel
}

/// A candidate's nonce-challenged proof for status or cancellation, signed with the candidate key named in its request.
/// It carries no membership and cannot create anything.
public struct EnrollmentQueryBody: SignedBody, Hashable {
    public static let messageName = "enrollment_query"
    public static let purpose = SigningPurpose.enrollmentQuery

    public let query: EnrollmentQuery
    public let attempt: Data
    public let requestDigest: Digest256
    public let challenge: Data
    public let signerKeyID: KeyID

    public init(query: EnrollmentQuery, attempt: Data, requestDigest: Digest256, challenge: Data, signerKeyID: KeyID)
        throws
    {
        guard attempt.count == 16, challenge.count == 32 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "a 16-byte attempt and a 32-byte challenge")
        }
        self.query = query
        self.attempt = Data(attempt)
        self.requestDigest = requestDigest
        self.challenge = Data(challenge)
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName, required: ["attempt", "challenge", "key_id", "query", "request_digest"])
        try self.init(
            query: reader.enumeration("query", as: EnrollmentQuery.self), attempt: reader.bytes("attempt", count: 16),
            requestDigest: reader.digest("request_digest"), challenge: reader.bytes("challenge", count: 32),
            signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "attempt": .bytes(attempt), "challenge": .bytes(challenge), "key_id": .keyID(signerKeyID),
            "query": .string(query.rawValue), "request_digest": .digest(requestDigest),
        ])
    }
}

public typealias SignedEnrollmentQuery = SignedMessage<EnrollmentQueryBody>
