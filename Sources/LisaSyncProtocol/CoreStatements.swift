// Core-signed statements: notification assignments, recovery heads and the TLS anchor bundle, and Core's unsigned
// capabilities document (R2 plan §4.2, §5.1, §6, §8).

import Foundation
import LisaCrypto

/// How strongly a delegated notification may interrupt.
public enum InterruptionLevel: String, Hashable, Sendable {
    case passive
    case active
    case timeSensitive = "time_sensitive"
}

/// Core's signed assignment of one notification slot to one device for one subject occurrence and generation.
public struct AssignmentBody: SignedBody, Hashable {
    public static let messageName = "assignment"
    public static let purpose = SigningPurpose.assignment

    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let assignment: AssignmentID
    public let device: MemberDeviceID
    public let subjectType: SyncEntityType
    public let subjectID: EntityReference
    public let occurrence: String
    /// Increases whenever Core replaces the schedule; a device keeps only the highest generation.
    public let generation: Int64
    public let fireMilliseconds: Int64
    public let interruption: InterruptionLevel
    public let expiresMilliseconds: Int64
    public let issuedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, assignment: AssignmentID, device: MemberDeviceID,
        subjectType: SyncEntityType, subjectID: EntityReference, occurrence: String, generation: Int64,
        fireMilliseconds: Int64, interruption: InterruptionLevel, expiresMilliseconds: Int64, issuedMilliseconds: Int64,
        signerKeyID: KeyID
    ) throws {
        guard !occurrence.isEmpty, occurrence.utf8.count <= 128, generation >= 1,
            expiresMilliseconds > fireMilliseconds
        else { throw ProtocolError(.invalidValue, at: Self.messageName, "malformed occurrence, generation or expiry") }
        self.dataset = dataset
        self.epoch = epoch
        self.assignment = assignment
        self.device = device
        self.subjectType = subjectType
        self.subjectID = subjectID
        self.occurrence = occurrence
        self.generation = generation
        self.fireMilliseconds = fireMilliseconds
        self.interruption = interruption
        self.expiresMilliseconds = expiresMilliseconds
        self.issuedMilliseconds = issuedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "assignment", "dataset", "device", "epoch", "expires_ms", "fire_ms", "generation", "interruption",
                "issued_ms", "key_id", "occurrence", "subject_id", "subject_type",
            ])
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            assignment: reader.id("assignment", as: AssignmentID.self),
            device: reader.id("device", as: MemberDeviceID.self),
            subjectType: reader.enumeration("subject_type", as: SyncEntityType.self),
            subjectID: reader.entity("subject_id"), occurrence: reader.string("occurrence", maximumBytes: 128),
            generation: reader.integer("generation", in: 1...CanonicalValue.maximumIntegerMagnitude),
            fireMilliseconds: reader.instant("fire_ms"),
            interruption: reader.enumeration("interruption", as: InterruptionLevel.self),
            expiresMilliseconds: reader.instant("expires_ms"), issuedMilliseconds: reader.instant("issued_ms"),
            signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "assignment": .id(assignment), "dataset": .id(dataset), "device": .id(device), "epoch": .id(epoch),
            "expires_ms": .integer(expiresMilliseconds), "fire_ms": .integer(fireMilliseconds),
            "generation": .integer(generation), "interruption": .string(interruption.rawValue),
            "issued_ms": .integer(issuedMilliseconds), "key_id": .keyID(signerKeyID), "occurrence": .string(occurrence),
            "subject_id": .string(subjectID.rawValue), "subject_type": .string(subjectType.rawValue),
        ])
    }
}

public typealias SignedAssignment = SignedMessage<AssignmentBody>

/// The signed recovery head Core publishes after a restore: the new epoch, an increasing confirmation sequence, the
/// lineage it continues or supersedes, the verified roster and the finite replay manifest.
public struct RecoveryHeadBody: SignedBody, Hashable {
    public static let messageName = "recovery_head"
    public static let purpose = SigningPurpose.recoveryHead

    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let confirmation: Int64
    /// Earlier epochs this head continues, oldest first.
    public let ancestors: [RecoveryEpoch]
    /// Heads explicitly superseded by this one.
    public let superseded: [RecoveryEpoch]
    public let rosterVersion: Int64
    public let rosterDigest: Digest256
    public let replayManifestDigest: Digest256
    public let issuedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, confirmation: Int64, ancestors: [RecoveryEpoch],
        superseded: [RecoveryEpoch], rosterVersion: Int64, rosterDigest: Digest256, replayManifestDigest: Digest256,
        issuedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard confirmation >= 1, rosterVersion >= 1, ancestors.count <= 64, superseded.count <= 64 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "malformed confirmation, roster or lineage")
        }
        guard !ancestors.contains(epoch), !superseded.contains(epoch), Set(ancestors).count == ancestors.count,
            superseded == superseded.sorted(), Set(superseded).count == superseded.count
        else { throw ProtocolError(.invalidValue, at: Self.messageName, "the lineage repeats an epoch") }
        self.dataset = dataset
        self.epoch = epoch
        self.confirmation = confirmation
        self.ancestors = ancestors
        self.superseded = superseded
        self.rosterVersion = rosterVersion
        self.rosterDigest = rosterDigest
        self.replayManifestDigest = replayManifestDigest
        self.issuedMilliseconds = issuedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "ancestors", "confirmation", "dataset", "epoch", "issued_ms", "key_id", "replay_manifest_digest",
                "roster_digest", "roster_version", "superseded",
            ])
        func epochs(_ key: String) throws -> [RecoveryEpoch] {
            try reader.array(key, maximumCount: 64).map { element in
                guard case .string(let text) = element else {
                    throw ProtocolError(.wrongType, at: "\(Self.messageName).\(key)", "expected epochs")
                }
                return try RecoveryEpoch(text: text)
            }
        }
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            confirmation: reader.integer("confirmation", in: 1...CanonicalValue.maximumIntegerMagnitude),
            ancestors: epochs("ancestors"), superseded: epochs("superseded"),
            rosterVersion: reader.integer("roster_version", in: 1...CanonicalValue.maximumIntegerMagnitude),
            rosterDigest: reader.digest("roster_digest"), replayManifestDigest: reader.digest("replay_manifest_digest"),
            issuedMilliseconds: reader.instant("issued_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "ancestors": .array(ancestors.map { .id($0) }), "confirmation": .integer(confirmation),
            "dataset": .id(dataset), "epoch": .id(epoch), "issued_ms": .integer(issuedMilliseconds),
            "key_id": .keyID(signerKeyID), "replay_manifest_digest": .digest(replayManifestDigest),
            "roster_digest": .digest(rosterDigest), "roster_version": .integer(rosterVersion),
            "superseded": .array(superseded.map { .id($0) }),
        ])
    }
}

public typealias SignedRecoveryHead = SignedMessage<RecoveryHeadBody>

/// The signed bundle served without a bearer at `GET /v2/trust/tls-anchors` in `ca` mode: the owner CA, any
/// intermediates and the leaf pins, signed by Core's application key.
public struct TLSAnchorBundleBody: SignedBody, Hashable {
    public static let messageName = "tls_anchors"
    public static let purpose = SigningPurpose.tlsAnchors

    public let origin: String
    /// SHA-256 of the owner CA certificate DER; it must equal the digest the owner text carries.
    public let caDigest: Data
    /// DER certificates: the owner CA first, then intermediates.
    public let certificates: [Data]
    public let leafPins: [Data]
    public let issuedMilliseconds: Int64
    public let expiresMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        origin: String, caDigest: Data, certificates: [Data], leafPins: [Data], issuedMilliseconds: Int64,
        expiresMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        try OwnerTextValidation.validateOrigin(origin, at: "\(Self.messageName).origin")
        guard caDigest.count == 32, (1...4).contains(certificates.count),
            certificates.allSatisfy({ (1...8192).contains($0.count) }), (1...4).contains(leafPins.count),
            leafPins.allSatisfy({ $0.count == 32 }), expiresMilliseconds > issuedMilliseconds
        else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "malformed digest, certificates, pins or times")
        }
        guard Digests.constantTimeEquals(Digests.sha256(certificates[0]), caDigest) else {
            throw ProtocolError(
                .digestMismatch, at: "\(Self.messageName).certificates", "the first is not the owner CA")
        }
        self.origin = origin
        self.caDigest = Data(caDigest)
        self.certificates = certificates.map { Data($0) }
        self.leafPins = leafPins.map { Data($0) }
        self.issuedMilliseconds = issuedMilliseconds
        self.expiresMilliseconds = expiresMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: ["ca_digest", "certificates", "expires_ms", "issued_ms", "key_id", "leaf_pins", "origin"])
        func blobs(_ key: String, maximum: Int) throws -> [Data] {
            try reader.array(key, maximumCount: 4, allowEmpty: false).map { element in
                guard case .string(let text) = element, let data = try? CanonicalBase64URL.decode(text),
                    data.count <= maximum
                else { throw ProtocolError(.malformedBase64, at: "\(Self.messageName).\(key)", "expected base64url") }
                return data
            }
        }
        try self.init(
            origin: reader.string("origin", maximumBytes: 256), caDigest: reader.bytes("ca_digest", count: 32),
            certificates: blobs("certificates", maximum: 8192), leafPins: blobs("leaf_pins", maximum: 32),
            issuedMilliseconds: reader.instant("issued_ms"), expiresMilliseconds: reader.instant("expires_ms"),
            signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "ca_digest": .bytes(caDigest), "certificates": .array(certificates.map { .bytes($0) }),
            "expires_ms": .integer(expiresMilliseconds), "issued_ms": .integer(issuedMilliseconds),
            "key_id": .keyID(signerKeyID), "leaf_pins": .array(leafPins.map { .bytes($0) }), "origin": .string(origin),
        ])
    }
}

public typealias SignedTLSAnchorBundle = SignedMessage<TLSAnchorBundleBody>

/// Core's unsigned capabilities document (`GET /v2/capabilities`), read by members to negotiate before any data
/// exchange. Readiness is redacted to states, never details.
public struct CapabilitiesDocument: CanonicalMessage, Hashable {
    public static let messageName = "capabilities"

    public let protocols: [Int64]
    public let schemas: [Int64]
    public let features: [String]
    public let requiredFeatures: [String]
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let headConfirmation: Int64
    public let headPosition: LogPosition
    public let maximumBatchOperations: Int64
    public let maximumBatchBytes: Int64
    public let maximumOperationPayloadBytes: Int64
    /// The frozen v1 API's state: `open` or `closed`.
    public let legacy: String
    /// Capability readiness by name, each `ready`, `degraded` or `unavailable`.
    public let readiness: [String: String]

    public init(
        protocols: [Int64], schemas: [Int64], features: [String], requiredFeatures: [String], dataset: DatasetID,
        epoch: RecoveryEpoch, headConfirmation: Int64, headPosition: LogPosition, maximumBatchOperations: Int64,
        maximumBatchBytes: Int64, maximumOperationPayloadBytes: Int64, legacy: String, readiness: [String: String]
    ) throws {
        func ascending(_ values: [Int64]) -> Bool { zip(values, values.dropFirst()).allSatisfy { $0 < $1 } }
        func ascending(_ names: [String]) -> Bool {
            zip(names, names.dropFirst()).allSatisfy { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        }
        guard !protocols.isEmpty, ascending(protocols), protocols[0] >= 1, !schemas.isEmpty, ascending(schemas),
            schemas[0] >= 1, ascending(features), ascending(requiredFeatures),
            Set(requiredFeatures).isSubset(of: features)
        else { throw ProtocolError(.invalidValue, at: Self.messageName, "sorted distinct versions and features") }
        guard ["closed", "open"].contains(legacy),
            readiness.allSatisfy({
                CanonicalJSON.isValidKey($0.key) && ["degraded", "ready", "unavailable"].contains($0.value)
            })
        else { throw ProtocolError(.invalidValue, at: Self.messageName, "unknown legacy or readiness state") }
        self.protocols = protocols
        self.schemas = schemas
        self.features = features
        self.requiredFeatures = requiredFeatures
        self.dataset = dataset
        self.epoch = epoch
        self.headConfirmation = headConfirmation
        self.headPosition = headPosition
        self.maximumBatchOperations = maximumBatchOperations
        self.maximumBatchBytes = maximumBatchBytes
        self.maximumOperationPayloadBytes = maximumOperationPayloadBytes
        self.legacy = legacy
        self.readiness = readiness
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "dataset", "epoch", "features", "head_confirmation", "head_position", "legacy", "limits", "protocols",
                "readiness", "required_features", "schemas",
            ])
        func integers(_ key: String) throws -> [Int64] {
            try reader.array(key, maximumCount: 16, allowEmpty: false).map { element in
                guard case .integer(let number) = element else {
                    throw ProtocolError(.wrongType, at: "\(Self.messageName).\(key)", "expected integers")
                }
                return number
            }
        }
        let limits = try FieldReader(
            reader.object("limits"), at: "\(Self.messageName).limits",
            required: ["batch_bytes", "batch_operations", "payload_bytes"])
        guard case .object(let readinessFields) = try reader.object("readiness") else {
            throw ProtocolError(.wrongType, at: "\(Self.messageName).readiness", "expected an object")
        }
        var readiness = [String: String]()
        for (key, state) in readinessFields {
            guard case .string(let text) = state else {
                throw ProtocolError(.wrongType, at: "\(Self.messageName).readiness.\(key)", "expected a state")
            }
            readiness[key] = text
        }
        try self.init(
            protocols: integers("protocols"), schemas: integers("schemas"),
            features: reader.sortedStrings("features", maximumCount: 64, maximumBytes: 64),
            requiredFeatures: reader.sortedStrings("required_features", maximumCount: 64, maximumBytes: 64),
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            headConfirmation: reader.integer("head_confirmation", in: 0...CanonicalValue.maximumIntegerMagnitude),
            headPosition: reader.position("head_position"),
            maximumBatchOperations: limits.integer("batch_operations", in: 1...100_000),
            maximumBatchBytes: limits.integer("batch_bytes", in: 1...1_073_741_824),
            maximumOperationPayloadBytes: limits.integer("payload_bytes", in: 1...1_073_741_824),
            legacy: reader.string("legacy", maximumBytes: 16), readiness: readiness)
    }

    public var canonical: CanonicalValue {
        .object([
            "dataset": .id(dataset), "epoch": .id(epoch), "features": .strings(features),
            "head_confirmation": .integer(headConfirmation), "head_position": .position(headPosition),
            "legacy": .string(legacy),
            "limits": .object([
                "batch_bytes": .integer(maximumBatchBytes), "batch_operations": .integer(maximumBatchOperations),
                "payload_bytes": .integer(maximumOperationPayloadBytes),
            ]),
            "protocols": .array(protocols.map { .integer($0) }),
            "readiness": .object(readiness.mapValues { .string($0) }),
            "required_features": .strings(requiredFeatures), "schemas": .array(schemas.map { .integer($0) }),
        ])
    }

    /// Core's offer for negotiation: this build's protocol when Core lists it, otherwise Core's highest, so that
    /// negotiation refuses with the precise reason (a downgrade or an unsupported protocol). Unknown feature names
    /// never match a local feature; a required unknown feature makes negotiation fail closed.
    public func offer() throws -> FeatureOffer {
        guard let highest = protocols.last else {
            throw ProtocolError(.unsupportedProtocol, at: Self.messageName, "no protocol offered")
        }
        let chosen = protocols.contains(ProtocolVersions.protocolVersion) ? ProtocolVersions.protocolVersion : highest
        return FeatureOffer(
            protocolVersion: chosen, operationSchemas: schemas,
            supported: Set(try features.map { try ProtocolFeature($0) }),
            required: Set(try requiredFeatures.map { try ProtocolFeature($0) }))
    }
}
