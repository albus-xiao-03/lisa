// The signed roster, key histories and Core signer continuity (R2 plan §4.5).

import Foundation
import LisaCrypto

/// The class of an enrolled device.
public enum DeviceClass: String, Hashable, Sendable, CaseIterable {
    case mac
    case iphone
    case ipad
}

/// One key with the change-log positions between which it was valid. Old keys stay listed so historic signatures
/// still verify.
public struct KeyValidity: Hashable, Sendable {
    public let key: P256PublicKey
    public let from: LogPosition
    /// Absent while the key is current.
    public let until: LogPosition?

    public init(key: P256PublicKey, from: LogPosition, until: LogPosition?) throws {
        if let until, until <= from {
            throw ProtocolError(.invalidValue, at: "keys", "a key's validity must end after it starts")
        }
        self.key = key
        self.from = from
        self.until = until
    }

    public var keyID: KeyID { KeyID(key) }

    /// Whether the key was valid at `position`.
    public func covers(_ position: LogPosition) -> Bool {
        position >= from && (until.map { position < $0 } ?? true)
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["from", "key"], optional: ["until"])
        try self.init(
            key: reader.publicKey("key"), from: reader.position("from"), until: reader.optionalPosition("until"))
    }

    var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("from", .position(from))
        builder.set("key", .key(key))
        builder.setIfPresent("until", until.map { .position($0) })
        return builder.object
    }

    /// Validates an ordered, non-overlapping history whose last key may be current.
    static func validateHistory(_ history: [KeyValidity], at path: String) throws {
        guard !history.isEmpty, history.count <= 16 else {
            throw ProtocolError(.invalidValue, at: path, "a key history has 1–16 keys")
        }
        for (earlier, later) in zip(history, history.dropFirst()) {
            guard let end = earlier.until, end <= later.from else {
                throw ProtocolError(.invalidValue, at: path, "key validities must be ordered and must not overlap")
            }
        }
        guard Set(history.map(\.keyID)).count == history.count else {
            throw ProtocolError(.invalidValue, at: path, "a key appears twice in one history")
        }
    }

    static func decodeHistory(_ elements: [CanonicalValue], at path: String) throws -> [KeyValidity] {
        let history = try elements.enumerated().map { try KeyValidity(canonical: $1, at: "\(path)[\($0)]") }
        try validateHistory(history, at: path)
        return history
    }
}

/// A transport (TLS) leaf the roster binds to a member: SHA-256 of the leaf's SubjectPublicKeyInfo.
public struct TransportLeafBinding: Hashable, Sendable {
    public let spkiDigest: Data
    public let notAfterMilliseconds: Int64

    public init(spkiDigest: Data, notAfterMilliseconds: Int64) throws {
        guard spkiDigest.count == 32 else {
            throw ProtocolError(.invalidValue, at: "transport_leaves", "a leaf pin is 32 bytes")
        }
        self.spkiDigest = Data(spkiDigest)
        self.notAfterMilliseconds = notAfterMilliseconds
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["not_after_ms", "spki_sha256"])
        try self.init(
            spkiDigest: reader.bytes("spki_sha256", count: 32), notAfterMilliseconds: reader.instant("not_after_ms"))
    }

    var canonical: CanonicalValue {
        .object(["not_after_ms": .integer(notAfterMilliseconds), "spki_sha256": .bytes(spkiDigest)])
    }
}

/// Whether a member may still act.
public enum MemberStatus: String, Hashable, Sendable {
    case active
    case revoked
}

/// One enrolled installation.
public struct RosterMember: Hashable, Sendable {
    public let installation: InstallationID
    public let device: MemberDeviceID
    public let deviceClass: DeviceClass
    public let name: String
    public let status: MemberStatus
    /// Where the revocation took effect; present exactly for revoked members.
    public let revokedAt: LogPosition?
    public let signingKeys: [KeyValidity]
    public let transportLeaves: [TransportLeafBinding]
    public let exportKey: P256PublicKey?
    public let capabilities: [String]

    public init(
        installation: InstallationID, device: MemberDeviceID, deviceClass: DeviceClass, name: String,
        status: MemberStatus, revokedAt: LogPosition?, signingKeys: [KeyValidity],
        transportLeaves: [TransportLeafBinding], exportKey: P256PublicKey?, capabilities: [String]
    ) throws {
        guard !name.isEmpty, name.utf8.count <= 64 else {
            throw ProtocolError(.invalidValue, at: "member.name", "a device name is 1–64 bytes")
        }
        guard (status == .revoked) == (revokedAt != nil) else {
            throw ProtocolError(.invalidValue, at: "member.revoked_at", "present exactly for revoked members")
        }
        try KeyValidity.validateHistory(signingKeys, at: "member.signing_keys")
        guard transportLeaves.count <= 4 else {
            throw ProtocolError(.limitExceeded, at: "member.transport_leaves", "at most 4 leaves")
        }
        guard capabilities == capabilities.sorted(), Set(capabilities).count == capabilities.count,
            capabilities.count <= 32, capabilities.allSatisfy(CanonicalJSON.isValidKey)
        else {
            throw ProtocolError(.invalidValue, at: "member.capabilities", "sorted distinct capability names")
        }
        self.installation = installation
        self.device = device
        self.deviceClass = deviceClass
        self.name = name
        self.status = status
        self.revokedAt = revokedAt
        self.signingKeys = signingKeys
        self.transportLeaves = transportLeaves
        self.exportKey = exportKey
        self.capabilities = capabilities
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(
            value, at: path,
            required: [
                "capabilities", "class", "device", "installation", "name", "signing_keys", "status",
                "transport_leaves",
            ],
            optional: ["export_key", "revoked_at"])
        try self.init(
            installation: reader.id("installation", as: InstallationID.self),
            device: reader.id("device", as: MemberDeviceID.self),
            deviceClass: reader.enumeration("class", as: DeviceClass.self),
            name: reader.string("name", maximumBytes: 64),
            status: reader.enumeration("status", as: MemberStatus.self),
            revokedAt: reader.optionalPosition("revoked_at"),
            signingKeys: KeyValidity.decodeHistory(
                reader.array("signing_keys", maximumCount: 16, allowEmpty: false), at: "\(path).signing_keys"),
            transportLeaves: reader.array("transport_leaves", maximumCount: 4).enumerated().map {
                try TransportLeafBinding(canonical: $1, at: "\(path).transport_leaves[\($0)]")
            },
            exportKey: reader.optionalPublicKey("export_key"),
            capabilities: reader.sortedStrings("capabilities", maximumCount: 32, maximumBytes: 64))
    }

    var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("capabilities", .strings(capabilities))
        builder.set("class", .string(deviceClass.rawValue))
        builder.set("device", .id(device))
        builder.setIfPresent("export_key", exportKey.map { .key($0) })
        builder.set("installation", .id(installation))
        builder.set("name", .string(name))
        builder.setIfPresent("revoked_at", revokedAt.map { .position($0) })
        builder.set("signing_keys", .array(signingKeys.map(\.canonical)))
        builder.set("status", .string(status.rawValue))
        builder.set("transport_leaves", .array(transportLeaves.map(\.canonical)))
        return builder.object
    }

    /// The signing key that was valid at `position`, if any.
    public func signingKey(at position: LogPosition) -> KeyValidity? {
        signingKeys.first { $0.covers(position) }
    }

    /// The current signing key, if the member is active.
    public var currentSigningKey: KeyValidity? {
        status == .active ? signingKeys.last.flatMap { $0.until == nil ? $0 : nil } : nil
    }
}

/// How devices reach and authenticate Core.
public struct CoreDescriptor: Hashable, Sendable {
    /// The intended VPN HTTPS origin, such as `https://lisa.vpn.example:8443`.
    public let origin: String
    /// Core's application signing key history.
    public let signingKeys: [KeyValidity]
    /// SHA-256 pins of the current and any authorized next HTTPS leaf SubjectPublicKeyInfo.
    public let tlsPins: [Data]
    public let exportKey: P256PublicKey

    public init(origin: String, signingKeys: [KeyValidity], tlsPins: [Data], exportKey: P256PublicKey) throws {
        try OwnerTextValidation.validateOrigin(origin, at: "core.origin")
        try KeyValidity.validateHistory(signingKeys, at: "core.signing_keys")
        guard (1...4).contains(tlsPins.count), tlsPins.allSatisfy({ $0.count == 32 }),
            Set(tlsPins).count == tlsPins.count
        else { throw ProtocolError(.invalidValue, at: "core.tls_pins", "1–4 distinct 32-byte pins") }
        self.origin = origin
        self.signingKeys = signingKeys
        self.tlsPins = tlsPins.map { Data($0) }
        self.exportKey = exportKey
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: ["export_key", "origin", "signing_keys", "tls_pins"])
        let pins = try reader.array("tls_pins", maximumCount: 4, allowEmpty: false).map { element -> Data in
            guard case .string(let text) = element, let pin = try? CanonicalBase64URL.decode(text, byteCount: 32) else {
                throw ProtocolError(.malformedBase64, at: "\(path).tls_pins", "expected 32-byte pins")
            }
            return pin
        }
        try self.init(
            origin: reader.string("origin", maximumBytes: 256),
            signingKeys: KeyValidity.decodeHistory(
                reader.array("signing_keys", maximumCount: 16, allowEmpty: false), at: "\(path).signing_keys"),
            tlsPins: pins, exportKey: reader.publicKey("export_key"))
    }

    var canonical: CanonicalValue {
        .object([
            "export_key": .key(exportKey), "origin": .string(origin),
            "signing_keys": .array(signingKeys.map(\.canonical)), "tls_pins": .array(tlsPins.map { .bytes($0) }),
        ])
    }

    /// The Core signing key valid at `position`.
    public func signingKey(at position: LogPosition) -> KeyValidity? {
        signingKeys.first { $0.covers(position) }
    }
}

/// A signed roster version: who belongs to the dataset, with which keys, under which Core.
public struct RosterBody: SignedBody, Hashable {
    public static let messageName = "roster"
    public static let purpose = SigningPurpose.roster

    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let headConfirmation: Int64
    /// Strictly increasing per dataset.
    public let version: Int64
    /// The Core change-log position this version takes effect at.
    public let position: LogPosition
    public let issuedMilliseconds: Int64
    /// How long devices may rely on this version for new data sessions.
    public let maximumAgeSeconds: Int64
    public let policyVersion: Int64
    public let capabilities: [String]
    public let core: CoreDescriptor
    public let members: [RosterMember]
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, headConfirmation: Int64, version: Int64, position: LogPosition,
        issuedMilliseconds: Int64, maximumAgeSeconds: Int64, policyVersion: Int64, capabilities: [String],
        core: CoreDescriptor, members: [RosterMember], signerKeyID: KeyID, limits: ProtocolLimits = .standard
    ) throws {
        guard version >= 1 else { throw ProtocolError(.invalidValue, at: "roster.version", "versions start at 1") }
        guard (60...(366 * 86_400)).contains(maximumAgeSeconds) else {
            throw ProtocolError(.invalidValue, at: "roster.max_age_s", "between one minute and one year")
        }
        guard capabilities == capabilities.sorted(), Set(capabilities).count == capabilities.count,
            capabilities.allSatisfy(CanonicalJSON.isValidKey)
        else { throw ProtocolError(.invalidValue, at: "roster.capabilities", "sorted distinct names") }
        guard zip(members, members.dropFirst()).allSatisfy({ $0.installation < $1.installation }) else {
            throw ProtocolError(.invalidValue, at: "roster.members", "sorted by installation without repeats")
        }
        guard Set(members.map(\.device)).count == members.count else {
            throw ProtocolError(.invalidValue, at: "roster.members", "a device identity appears twice")
        }
        guard members.filter({ $0.status == .active }).count <= limits.maximumDevices else {
            throw ProtocolError(.limitExceeded, at: "roster.members", "more active devices than allowed")
        }
        guard core.signingKeys.contains(where: { $0.keyID == signerKeyID }) else {
            throw ProtocolError(.unknownKey, at: "roster.key_id", "the signer is not in Core's key history")
        }
        self.dataset = dataset
        self.epoch = epoch
        self.headConfirmation = headConfirmation
        self.version = version
        self.position = position
        self.issuedMilliseconds = issuedMilliseconds
        self.maximumAgeSeconds = maximumAgeSeconds
        self.policyVersion = policyVersion
        self.capabilities = capabilities
        self.core = core
        self.members = members
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "capabilities", "core", "dataset", "epoch", "head_confirmation", "issued_ms", "key_id", "max_age_s",
                "members", "policy", "position", "version",
            ])
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            headConfirmation: reader.integer("head_confirmation", in: 0...CanonicalValue.maximumIntegerMagnitude),
            version: reader.integer("version", in: 1...CanonicalValue.maximumIntegerMagnitude),
            position: reader.position("position"), issuedMilliseconds: reader.instant("issued_ms"),
            maximumAgeSeconds: reader.integer("max_age_s", in: 0...CanonicalValue.maximumIntegerMagnitude),
            policyVersion: reader.integer("policy", in: 0...CanonicalValue.maximumIntegerMagnitude),
            capabilities: reader.sortedStrings("capabilities", maximumCount: 64, maximumBytes: 64),
            core: CoreDescriptor(canonical: reader.object("core"), at: "roster.core"),
            members: reader.array("members", maximumCount: 256).enumerated().map {
                try RosterMember(canonical: $1, at: "roster.members[\($0)]")
            }, signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "capabilities": .strings(capabilities), "core": core.canonical, "dataset": .id(dataset),
            "epoch": .id(epoch),
            "head_confirmation": .integer(headConfirmation), "issued_ms": .integer(issuedMilliseconds),
            "key_id": .keyID(signerKeyID), "max_age_s": .integer(maximumAgeSeconds),
            "members": .array(members.map(\.canonical)), "policy": .integer(policyVersion),
            "position": .position(position), "version": .integer(version),
        ])
    }

    /// The digest that names this roster version.
    public var digest: Digest256 { Digest256.of(canonicalBytes, purpose: .rosterDigest) }

    public func member(_ installation: InstallationID) -> RosterMember? {
        members.first { $0.installation == installation }
    }
}

public typealias SignedRoster = SignedMessage<RosterBody>

/// Core signer rotation: the old and the new key both sign the same continuity statement, with explicit positions.
public struct SignerContinuityBody: CanonicalMessage, Hashable {
    public static let messageName = "signer_continuity"

    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let oldKeyID: KeyID
    public let newKey: P256PublicKey
    /// The position from which the new key signs; the old key's validity ends there.
    public let effectivePosition: LogPosition
    public let issuedMilliseconds: Int64

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, oldKeyID: KeyID, newKey: P256PublicKey,
        effectivePosition: LogPosition, issuedMilliseconds: Int64
    ) throws {
        guard KeyID(newKey) != oldKeyID else {
            throw ProtocolError(.invalidValue, at: "signer_continuity", "the new key must differ from the old key")
        }
        self.dataset = dataset
        self.epoch = epoch
        self.oldKeyID = oldKeyID
        self.newKey = newKey
        self.effectivePosition = effectivePosition
        self.issuedMilliseconds = issuedMilliseconds
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: ["dataset", "effective_position", "epoch", "issued_ms", "new_key", "old_key_id"])
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            oldKeyID: reader.keyID("old_key_id"), newKey: reader.publicKey("new_key"),
            effectivePosition: reader.position("effective_position"), issuedMilliseconds: reader.instant("issued_ms"))
    }

    public var canonical: CanonicalValue {
        .object([
            "dataset": .id(dataset), "effective_position": .position(effectivePosition), "epoch": .id(epoch),
            "issued_ms": .integer(issuedMilliseconds), "new_key": .key(newKey), "old_key_id": .keyID(oldKeyID),
        ])
    }
}

/// The continuity statement with both signatures.
public struct SignerContinuity: CanonicalMessage, Hashable {
    public static let messageName = "signer_continuity_signed"

    public let body: SignerContinuityBody
    public let oldSignature: P256Signature
    public let newSignature: P256Signature

    public init(body: SignerContinuityBody, oldSignature: P256Signature, newSignature: P256Signature) {
        self.body = body
        self.oldSignature = oldSignature
        self.newSignature = newSignature
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["body", "new_sig", "old_sig"])
        body = try SignerContinuityBody(canonical: reader.object("body"))
        do {
            oldSignature = try P256Signature(rawRepresentation: reader.bytes("old_sig", count: 64))
            newSignature = try P256Signature(rawRepresentation: reader.bytes("new_sig", count: 64))
        } catch let error as ProtocolError {
            throw error
        } catch {
            throw ProtocolError(.invalidSignature, at: Self.messageName, "\(error)")
        }
    }

    public var canonical: CanonicalValue {
        .object([
            "body": body.canonical, "new_sig": .bytes(newSignature.rawRepresentation),
            "old_sig": .bytes(oldSignature.rawRepresentation),
        ])
    }

    public static func sign(
        _ body: SignerContinuityBody, old: some P256SigningKeyHandle, new: some P256SigningKeyHandle
    ) async throws -> SignerContinuity {
        guard KeyID(old.publicKey) == body.oldKeyID, new.publicKey == body.newKey else {
            throw ProtocolError(.bindingMismatch, at: messageName, "the keys are not the ones the statement names")
        }
        let bytes = body.canonicalBytes
        return SignerContinuity(
            body: body,
            oldSignature: try await DomainSeparation.sign(purpose: .signerContinuity, body: bytes, with: old),
            newSignature: try await DomainSeparation.sign(purpose: .signerContinuity, body: bytes, with: new))
    }

    /// Verifies both signatures; `oldKey` must be the verified current Core key.
    public func verify(oldKey: P256PublicKey) throws {
        guard KeyID(oldKey) == body.oldKeyID else {
            throw ProtocolError(.unknownKey, at: Self.messageName, "the old key is not the named key")
        }
        let bytes = body.canonicalBytes
        guard DomainSeparation.verify(oldSignature, purpose: .signerContinuity, body: bytes, key: oldKey),
            DomainSeparation.verify(newSignature, purpose: .signerContinuity, body: bytes, key: body.newKey)
        else { throw ProtocolError(.invalidSignature, at: Self.messageName, "both keys must sign the statement") }
    }
}
