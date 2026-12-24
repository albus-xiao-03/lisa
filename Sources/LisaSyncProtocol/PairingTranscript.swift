// The pairing transcript, commit-then-reveal contributions, the comparison code, role-specific confirmations and the
// presenter's introduction (R2 plan §4.3).

import Foundation
import LisaCrypto

/// Which side of the picture a party is on.
public enum PairingRole: String, Hashable, Sendable {
    case display
    case scanner
}

/// One party's keys and fresh values.
public struct PairingParty: Hashable, Sendable {
    public let role: PairingRole
    public let name: String
    public let deviceClass: DeviceClass
    /// The operation-signing key.
    public let signingKey: P256PublicKey
    /// The protected transport (TLS identity) key.
    public let transportKey: P256PublicKey
    /// The export agreement key.
    public let exportKey: P256PublicKey
    /// A one-attempt agreement challenge key; the peer proves possession of its export key against it.
    public let agreementKey: P256PublicKey
    public let nonce: Data
    /// The random contribution, revealed only after both commitments are exchanged.
    public let contribution: Data

    public init(
        role: PairingRole, name: String, deviceClass: DeviceClass, signingKey: P256PublicKey,
        transportKey: P256PublicKey, exportKey: P256PublicKey, agreementKey: P256PublicKey, nonce: Data,
        contribution: Data
    ) throws {
        guard !name.isEmpty, name.utf8.count <= 64, nonce.count == 32, contribution.count == 32 else {
            throw ProtocolError(.invalidValue, at: "pairing.party", "a name of 1–64 bytes and 32-byte random values")
        }
        guard Set([KeyID(signingKey), KeyID(transportKey), KeyID(exportKey), KeyID(agreementKey)]).count == 4 else {
            throw ProtocolError(.invalidValue, at: "pairing.party", "the party's four keys are distinct")
        }
        self.role = role
        self.name = name
        self.deviceClass = deviceClass
        self.signingKey = signingKey
        self.transportKey = transportKey
        self.exportKey = exportKey
        self.agreementKey = agreementKey
        self.nonce = Data(nonce)
        self.contribution = Data(contribution)
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(
            value, at: path,
            required: [
                "agreement_key", "class", "contribution", "export_key", "name", "nonce", "role", "signing_key",
                "transport_key",
            ])
        try self.init(
            role: reader.enumeration("role", as: PairingRole.self), name: reader.string("name", maximumBytes: 64),
            deviceClass: reader.enumeration("class", as: DeviceClass.self), signingKey: reader.publicKey("signing_key"),
            transportKey: reader.publicKey("transport_key"), exportKey: reader.publicKey("export_key"),
            agreementKey: reader.publicKey("agreement_key"), nonce: reader.bytes("nonce", count: 32),
            contribution: reader.bytes("contribution", count: 32))
    }

    var canonical: CanonicalValue {
        .object([
            "agreement_key": .key(agreementKey), "class": .string(deviceClass.rawValue),
            "contribution": .bytes(contribution), "export_key": .key(exportKey), "name": .string(name),
            "nonce": .bytes(nonce), "role": .string(role.rawValue), "signing_key": .key(signingKey),
            "transport_key": .key(transportKey),
        ])
    }

    /// The commitment sent before the contribution is revealed: a domain-separated hash of role, session, keys and
    /// contribution.
    public func commitment(session: PairingSessionID) -> Digest256 {
        let body: CanonicalValue = .object([
            "agreement_key": .key(agreementKey), "contribution": .bytes(contribution), "export_key": .key(exportKey),
            "role": .string(role.rawValue), "session": .id(session), "signing_key": .key(signingKey),
            "transport_key": .key(transportKey),
        ])
        return Digest256.of(CanonicalJSON.encode(body), purpose: .pairingCommitment)
    }
}

/// The intended Core and trust descriptor both parties pin.
public struct PairingCoreDescriptor: Hashable, Sendable {
    public let origin: String
    public let coreKey: P256PublicKey
    public let mode: TrustMode
    public let leafPins: [Data]
    public let caDigest: Data?

    public init(origin: String, coreKey: P256PublicKey, mode: TrustMode, leafPins: [Data], caDigest: Data?) throws {
        try OwnerTextValidation.validateOrigin(origin, at: "pairing.core.origin")
        guard (1...4).contains(leafPins.count), leafPins.allSatisfy({ $0.count == 32 }),
            (mode == .ca) == (caDigest != nil), caDigest.map({ $0.count == 32 }) ?? true
        else { throw ProtocolError(.invalidValue, at: "pairing.core", "1–4 pins, and a CA digest exactly in ca mode") }
        self.origin = origin
        self.coreKey = coreKey
        self.mode = mode
        self.leafPins = leafPins.map { Data($0) }
        self.caDigest = caDigest.map { Data($0) }
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(
            value, at: path, required: ["core_key", "leaf_pins", "mode", "origin"], optional: ["ca_digest"])
        let pins = try reader.array("leaf_pins", maximumCount: 4, allowEmpty: false).map { element -> Data in
            guard case .string(let text) = element, let pin = try? CanonicalBase64URL.decode(text, byteCount: 32) else {
                throw ProtocolError(.malformedBase64, at: "\(path).leaf_pins", "expected 32-byte pins")
            }
            return pin
        }
        try self.init(
            origin: reader.string("origin", maximumBytes: 256), coreKey: reader.publicKey("core_key"),
            mode: reader.enumeration("mode", as: TrustMode.self), leafPins: pins,
            caDigest: reader.has("ca_digest") ? reader.bytes("ca_digest", count: 32) : nil)
    }

    var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.setIfPresent("ca_digest", caDigest.map { .bytes($0) })
        builder.set("core_key", .key(coreKey))
        builder.set("leaf_pins", .array(leafPins.map { .bytes($0) }))
        builder.set("mode", .string(mode.rawValue))
        builder.set("origin", .string(origin))
        return builder.object
    }
}

/// The single ordered transcript of one pairing attempt. Every binding the plan lists is in it, so the comparison code
/// and both confirmations cover all of them.
public struct PairingTranscript: CanonicalMessage, Hashable {
    public static let messageName = "pairing_transcript"

    public let session: PairingSessionID
    public let expiresMilliseconds: Int64
    public let challenge: Data
    public let ephemeralKeyDigest: Data
    public let display: PairingParty
    public let scanner: PairingParty
    public let displayCommitment: Digest256
    public let scannerCommitment: Digest256
    /// Which party is the enrolled presenter.
    public let presenter: PairingRole
    public let dataset: DatasetID
    public let presenterEpoch: RecoveryEpoch
    public let core: PairingCoreDescriptor
    /// The TLS exporter value of the pairing channel.
    public let exporter: Data

    public init(
        session: PairingSessionID, expiresMilliseconds: Int64, challenge: Data, ephemeralKeyDigest: Data,
        display: PairingParty, scanner: PairingParty, presenter: PairingRole, dataset: DatasetID,
        presenterEpoch: RecoveryEpoch, core: PairingCoreDescriptor, exporter: Data
    ) throws {
        try self.init(
            session: session, expiresMilliseconds: expiresMilliseconds, challenge: challenge,
            ephemeralKeyDigest: ephemeralKeyDigest, display: display, scanner: scanner,
            displayCommitment: display.commitment(session: session),
            scannerCommitment: scanner.commitment(session: session),
            presenter: presenter, dataset: dataset, presenterEpoch: presenterEpoch, core: core, exporter: exporter)
    }

    init(
        session: PairingSessionID, expiresMilliseconds: Int64, challenge: Data, ephemeralKeyDigest: Data,
        display: PairingParty, scanner: PairingParty, displayCommitment: Digest256, scannerCommitment: Digest256,
        presenter: PairingRole, dataset: DatasetID, presenterEpoch: RecoveryEpoch, core: PairingCoreDescriptor,
        exporter: Data
    ) throws {
        guard display.role == .display, scanner.role == .scanner else {
            throw ProtocolError(.bindingMismatch, at: Self.messageName, "the parties' roles are swapped")
        }
        guard challenge.count == 32, ephemeralKeyDigest.count == 32, exporter.count == 32 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "challenge, key digest and exporter are 32 bytes")
        }
        // Reflection: any key shared between the parties, or the same contribution or nonce on both sides, is refused.
        let keys = [display, scanner].flatMap { [$0.signingKey, $0.transportKey, $0.exportKey, $0.agreementKey] }
        guard Set(keys.map { KeyID($0) }).count == keys.count, display.contribution != scanner.contribution,
            display.nonce != scanner.nonce
        else { throw ProtocolError(.bindingMismatch, at: Self.messageName, "both parties presented the same values") }
        // Each revealed contribution must open the commitment sent earlier.
        guard display.commitment(session: session).matches(displayCommitment),
            scanner.commitment(session: session).matches(scannerCommitment)
        else {
            throw ProtocolError(.bindingMismatch, at: Self.messageName, "a contribution does not open its commitment")
        }
        self.session = session
        self.expiresMilliseconds = expiresMilliseconds
        self.challenge = Data(challenge)
        self.ephemeralKeyDigest = Data(ephemeralKeyDigest)
        self.display = display
        self.scanner = scanner
        self.displayCommitment = displayCommitment
        self.scannerCommitment = scannerCommitment
        self.presenter = presenter
        self.dataset = dataset
        self.presenterEpoch = presenterEpoch
        self.core = core
        self.exporter = Data(exporter)
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "challenge", "core", "dataset", "display", "display_commitment", "ephemeral_key_sha256", "expires_ms",
                "exporter", "presenter", "presenter_epoch", "scanner", "scanner_commitment", "session", "v",
            ])
        guard try reader.integer("v", in: 0...1000) == 1 else {
            throw ProtocolError(.unsupportedProtocol, at: "\(Self.messageName).v", "unsupported transcript version")
        }
        try self.init(
            session: reader.id("session", as: PairingSessionID.self), expiresMilliseconds: reader.instant("expires_ms"),
            challenge: reader.bytes("challenge", count: 32),
            ephemeralKeyDigest: reader.bytes("ephemeral_key_sha256", count: 32),
            display: PairingParty(canonical: reader.object("display"), at: "\(Self.messageName).display"),
            scanner: PairingParty(canonical: reader.object("scanner"), at: "\(Self.messageName).scanner"),
            displayCommitment: reader.digest("display_commitment"),
            scannerCommitment: reader.digest("scanner_commitment"),
            presenter: reader.enumeration("presenter", as: PairingRole.self),
            dataset: reader.id("dataset", as: DatasetID.self),
            presenterEpoch: reader.id("presenter_epoch", as: RecoveryEpoch.self),
            core: PairingCoreDescriptor(canonical: reader.object("core"), at: "\(Self.messageName).core"),
            exporter: reader.bytes("exporter", count: 32))
    }

    public var canonical: CanonicalValue {
        .object([
            "challenge": .bytes(challenge), "core": core.canonical, "dataset": .id(dataset),
            "display": display.canonical, "display_commitment": .digest(displayCommitment),
            "ephemeral_key_sha256": .bytes(ephemeralKeyDigest), "expires_ms": .integer(expiresMilliseconds),
            "exporter": .bytes(exporter), "presenter": .string(presenter.rawValue),
            "presenter_epoch": .id(presenterEpoch), "scanner": scanner.canonical,
            "scanner_commitment": .digest(scannerCommitment), "session": .id(session), "v": .integer(1),
        ])
    }

    /// The digest every confirmation and the introduction sign.
    public var digest: Digest256 { Digest256.of(canonicalBytes, purpose: .pairingTranscript) }

    /// The eight-digit code both screens show, derived from the whole transcript.
    public var comparisonCode: String {
        let derived = DomainSeparation.digest(purpose: .pairingComparison, body: digest.bytes)
        let value = derived.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        let code = String(value % 100_000_000)
        return String(repeating: "0", count: 8 - code.count) + code
    }

    /// The party being introduced.
    public var candidate: PairingParty { presenter == .display ? scanner : display }
    /// The enrolled presenter.
    public var presenterParty: PairingParty { presenter == .display ? display : scanner }
}

/// One party's approval of an exact transcript, signed with both its operation key and its transport key. It carries
/// the party's export-key possession proof: HMAC-SHA256 of the transcript digest under a key that only the holder of
/// the export key and the holder of the peer's agreement challenge key can derive. Core verifies the signatures from
/// the public keys alone; the peer verifies the possession proof with its challenge key.
public struct PairingConfirmation: CanonicalMessage, Hashable {
    public static let messageName = "pairing_confirmation"

    public let role: PairingRole
    public let session: PairingSessionID
    public let transcriptDigest: Digest256
    public let exportProof: Data
    public let operationSignature: P256Signature
    public let transportSignature: P256Signature

    init(
        role: PairingRole, session: PairingSessionID, transcriptDigest: Digest256, exportProof: Data,
        operationSignature: P256Signature, transportSignature: P256Signature
    ) throws {
        guard exportProof.count == 32 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).export_proof", "a proof is 32 bytes")
        }
        self.role = role
        self.session = session
        self.transcriptDigest = transcriptDigest
        self.exportProof = Data(exportProof)
        self.operationSignature = operationSignature
        self.transportSignature = transportSignature
    }

    static func body(
        role: PairingRole, session: PairingSessionID, transcriptDigest: Digest256, exportProof: Data
    ) -> Data {
        CanonicalJSON.encode(
            .object([
                "approved": .boolean(true), "export_proof": .bytes(exportProof), "role": .string(role.rawValue),
                "session": .id(session), "transcript_digest": .digest(transcriptDigest),
            ]))
    }

    /// The HKDF inputs for `role`'s possession proof: the session bytes as salt, and the purpose label, a zero byte
    /// and the role name as info.
    static func proofInputs(role: PairingRole, session: PairingSessionID) -> (salt: Data, info: Data) {
        var info = Data(SigningPurpose.exportPossession.label.utf8)
        info.append(0)
        info.append(Data(role.rawValue.utf8))
        return (session.bytes, info)
    }

    /// Signs approval of `transcript` for `role`, proving possession of the party's export key against the peer's
    /// agreement challenge key.
    public static func approve(
        _ transcript: PairingTranscript, as role: PairingRole, operationKey: some P256SigningKeyHandle,
        transportKey: some P256SigningKeyHandle, exportKey: some P256AgreementKeyHandle
    ) async throws -> PairingConfirmation {
        let party = role == .display ? transcript.display : transcript.scanner
        let peer = role == .display ? transcript.scanner : transcript.display
        guard operationKey.publicKey == party.signingKey, transportKey.publicKey == party.transportKey,
            exportKey.publicKey == party.exportKey
        else { throw ProtocolError(.bindingMismatch, at: messageName, "the keys are not this party's transcript keys") }
        let inputs = proofInputs(role: role, session: transcript.session)
        let proofKey = try await exportKey.deriveKey(
            with: peer.agreementKey, salt: inputs.salt, info: inputs.info, byteCount: 32)
        let proof = KeyConfirmation.code(key: proofKey, message: transcript.digest.bytes)
        let body = body(
            role: role, session: transcript.session, transcriptDigest: transcript.digest, exportProof: proof)
        return try PairingConfirmation(
            role: role, session: transcript.session, transcriptDigest: transcript.digest, exportProof: proof,
            operationSignature: try await DomainSeparation.sign(
                purpose: .pairingConfirmation, body: body, with: operationKey),
            transportSignature: try await DomainSeparation.sign(
                purpose: .pairingConfirmation, body: body, with: transportKey))
    }

    /// Verifies this confirmation's signatures against the transcript it claims, using only the public keys in it.
    public func verify(against transcript: PairingTranscript) throws {
        guard session == transcript.session, transcriptDigest.matches(transcript.digest) else {
            throw ProtocolError(.bindingMismatch, at: Self.messageName, "the confirmation is for another transcript")
        }
        let party = role == .display ? transcript.display : transcript.scanner
        let body = Self.body(role: role, session: session, transcriptDigest: transcriptDigest, exportProof: exportProof)
        guard
            DomainSeparation.verify(
                operationSignature, purpose: .pairingConfirmation, body: body, key: party.signingKey),
            DomainSeparation.verify(
                transportSignature, purpose: .pairingConfirmation, body: body, key: party.transportKey)
        else {
            throw ProtocolError(.invalidSignature, at: Self.messageName, "a confirmation signature does not verify")
        }
    }

    /// The peer's check: the signatures verify and the confirming party holds the export key in the transcript.
    /// `challengeKey` is the verifying party's own one-attempt agreement challenge key.
    public func verifyExportPossession(
        against transcript: PairingTranscript, challengeKey: some P256AgreementKeyHandle
    ) async throws {
        try verify(against: transcript)
        let party = role == .display ? transcript.display : transcript.scanner
        let verifier = role == .display ? transcript.scanner : transcript.display
        guard challengeKey.publicKey == verifier.agreementKey else {
            throw ProtocolError(.bindingMismatch, at: Self.messageName, "not this party's challenge key")
        }
        let inputs = Self.proofInputs(role: role, session: session)
        let proofKey = try await challengeKey.deriveKey(
            with: party.exportKey, salt: inputs.salt, info: inputs.info, byteCount: 32)
        guard KeyConfirmation.matches(exportProof, key: proofKey, message: transcriptDigest.bytes) else {
            throw ProtocolError(.invalidSignature, at: "\(Self.messageName).export_proof", "the possession proof fails")
        }
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: ["export_proof", "op_sig", "role", "session", "transcript_digest", "transport_sig"])
        do {
            try self.init(
                role: reader.enumeration("role", as: PairingRole.self),
                session: reader.id("session", as: PairingSessionID.self),
                transcriptDigest: reader.digest("transcript_digest"),
                exportProof: reader.bytes("export_proof", count: 32),
                operationSignature: P256Signature(rawRepresentation: reader.bytes("op_sig", count: 64)),
                transportSignature: P256Signature(rawRepresentation: reader.bytes("transport_sig", count: 64)))
        } catch let error as P256SignatureError {
            throw ProtocolError(.invalidSignature, at: Self.messageName, error.description)
        }
    }

    public var canonical: CanonicalValue {
        .object([
            "export_proof": .bytes(exportProof), "op_sig": .bytes(operationSignature.rawRepresentation),
            "role": .string(role.rawValue), "session": .id(session), "transcript_digest": .digest(transcriptDigest),
            "transport_sig": .bytes(transportSignature.rawRepresentation),
        ])
    }
}

/// The presenter's signed, single-use, short-lived introduction of exactly one candidate with ordinary capabilities.
public struct IntroductionBody: SignedBody, Hashable {
    public static let messageName = "introduction"
    public static let purpose = SigningPurpose.introduction

    /// The introduction identity is the pairing session.
    public let session: PairingSessionID
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let presenter: InstallationID
    public let transcriptDigest: Digest256
    public let candidateSigningKey: P256PublicKey
    public let candidateTransportKey: P256PublicKey
    public let candidateExportKey: P256PublicKey
    public let candidateName: String
    public let candidateClass: DeviceClass
    public let confirmedMilliseconds: Int64
    /// At most ten minutes after confirmation by default.
    public let expiresMilliseconds: Int64
    /// The owner-admin delegation policy version, when introduction is delegated; otherwise separate owner consent is
    /// required at Core.
    public let delegationPolicy: Int64?
    public let signerKeyID: KeyID

    public static let maximumLifetimeMilliseconds: Int64 = 600_000

    public init(
        session: PairingSessionID, dataset: DatasetID, epoch: RecoveryEpoch, presenter: InstallationID,
        transcript: PairingTranscript, confirmedMilliseconds: Int64, expiresMilliseconds: Int64,
        delegationPolicy: Int64?, signerKeyID: KeyID
    ) throws {
        let candidate = transcript.candidate
        try self.init(
            session: session, dataset: dataset, epoch: epoch, presenter: presenter, transcriptDigest: transcript.digest,
            candidateSigningKey: candidate.signingKey, candidateTransportKey: candidate.transportKey,
            candidateExportKey: candidate.exportKey, candidateName: candidate.name,
            candidateClass: candidate.deviceClass,
            confirmedMilliseconds: confirmedMilliseconds, expiresMilliseconds: expiresMilliseconds,
            delegationPolicy: delegationPolicy, signerKeyID: signerKeyID)
        guard transcript.session == session, transcript.dataset == dataset,
            KeyID(transcript.presenterParty.signingKey) == signerKeyID
        else {
            throw ProtocolError(
                .bindingMismatch, at: Self.messageName, "the introduction does not match the transcript")
        }
    }

    init(
        session: PairingSessionID, dataset: DatasetID, epoch: RecoveryEpoch, presenter: InstallationID,
        transcriptDigest: Digest256, candidateSigningKey: P256PublicKey, candidateTransportKey: P256PublicKey,
        candidateExportKey: P256PublicKey, candidateName: String, candidateClass: DeviceClass,
        confirmedMilliseconds: Int64, expiresMilliseconds: Int64, delegationPolicy: Int64?, signerKeyID: KeyID
    ) throws {
        guard expiresMilliseconds > confirmedMilliseconds,
            expiresMilliseconds - confirmedMilliseconds <= Self.maximumLifetimeMilliseconds
        else { throw ProtocolError(.invalidValue, at: "\(Self.messageName).expires_ms", "at most ten minutes") }
        guard !candidateName.isEmpty, candidateName.utf8.count <= 64 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).candidate_name", "1–64 bytes")
        }
        self.session = session
        self.dataset = dataset
        self.epoch = epoch
        self.presenter = presenter
        self.transcriptDigest = transcriptDigest
        self.candidateSigningKey = candidateSigningKey
        self.candidateTransportKey = candidateTransportKey
        self.candidateExportKey = candidateExportKey
        self.candidateName = candidateName
        self.candidateClass = candidateClass
        self.confirmedMilliseconds = confirmedMilliseconds
        self.expiresMilliseconds = expiresMilliseconds
        self.delegationPolicy = delegationPolicy
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "candidate_class", "candidate_export_key", "candidate_name", "candidate_signing_key",
                "candidate_transport_key", "confirmed_ms", "dataset", "epoch", "expires_ms", "key_id", "presenter",
                "scope", "session", "transcript_digest",
            ],
            optional: ["delegation_policy"])
        guard try reader.string("scope", maximumBytes: 16) == "ordinary" else {
            throw ProtocolError(.forbidden, at: "\(Self.messageName).scope", "introductions grant ordinary scope only")
        }
        try self.init(
            session: reader.id("session", as: PairingSessionID.self), dataset: reader.id("dataset", as: DatasetID.self),
            epoch: reader.id("epoch", as: RecoveryEpoch.self),
            presenter: reader.id("presenter", as: InstallationID.self),
            transcriptDigest: reader.digest("transcript_digest"),
            candidateSigningKey: reader.publicKey("candidate_signing_key"),
            candidateTransportKey: reader.publicKey("candidate_transport_key"),
            candidateExportKey: reader.publicKey("candidate_export_key"),
            candidateName: reader.string("candidate_name", maximumBytes: 64),
            candidateClass: reader.enumeration("candidate_class", as: DeviceClass.self),
            confirmedMilliseconds: reader.instant("confirmed_ms"), expiresMilliseconds: reader.instant("expires_ms"),
            delegationPolicy: reader.optionalInteger(
                "delegation_policy", in: 0...CanonicalValue.maximumIntegerMagnitude),
            signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("candidate_class", .string(candidateClass.rawValue))
        builder.set("candidate_export_key", .key(candidateExportKey))
        builder.set("candidate_name", .string(candidateName))
        builder.set("candidate_signing_key", .key(candidateSigningKey))
        builder.set("candidate_transport_key", .key(candidateTransportKey))
        builder.set("confirmed_ms", .integer(confirmedMilliseconds))
        builder.set("dataset", .id(dataset))
        builder.setIfPresent("delegation_policy", delegationPolicy.map { .integer($0) })
        builder.set("epoch", .id(epoch))
        builder.set("expires_ms", .integer(expiresMilliseconds))
        builder.set("key_id", .keyID(signerKeyID))
        builder.set("presenter", .id(presenter))
        builder.set("scope", .string("ordinary"))
        builder.set("session", .id(session))
        builder.set("transcript_digest", .digest(transcriptDigest))
        return builder.object
    }

    /// Whether Core must obtain separate owner consent before consuming this introduction.
    public var requiresOwnerConsent: Bool { delegationPolicy == nil }
}

public typealias SignedIntroduction = SignedMessage<IntroductionBody>
