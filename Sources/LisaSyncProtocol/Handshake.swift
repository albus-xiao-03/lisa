// The nearby challenge exchange before signed greetings, and the bounded trust-only refresh that follows greetings
// whose trust summaries differ (R2 plan §4.5).

import Foundation
import LisaCrypto

/// The first message each side sends on a mutually authenticated nearby connection: its offer, identity, a fresh
/// 32-byte challenge and its verified trust summary. It is unsigned; the greetings that follow sign all of it.
public struct NearbyHello: CanonicalMessage, Hashable {
    public static let messageName = "nearby_hello"

    public let role: String
    public let protocolVersion: Int64
    public let schemas: [Int64]
    public let features: [String]
    public let requiredFeatures: [String]
    public let dataset: DatasetID
    public let installation: InstallationID
    public let nonce: Data
    public let trust: TrustSummary

    public init(
        role: String, protocolVersion: Int64, schemas: [Int64], features: [String], requiredFeatures: [String],
        dataset: DatasetID, installation: InstallationID, nonce: Data, trust: TrustSummary
    ) throws {
        guard role == GreetingInitiator.name || role == GreetingResponder.name else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).role", "initiator or responder")
        }
        guard nonce.count == 32 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).nonce", "a challenge is 32 bytes")
        }
        func ascending(_ names: [String]) -> Bool {
            zip(names, names.dropFirst()).allSatisfy { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        }
        guard !schemas.isEmpty, schemas.count <= 16, schemas[0] >= 1,
            zip(schemas, schemas.dropFirst()).allSatisfy({ $0 < $1 }), features.count <= 64, ascending(features),
            ascending(requiredFeatures), Set(requiredFeatures).isSubset(of: features)
        else { throw ProtocolError(.invalidValue, at: Self.messageName, "sorted distinct schemas and features") }
        self.role = role
        self.protocolVersion = protocolVersion
        self.schemas = schemas
        self.features = features
        self.requiredFeatures = requiredFeatures
        self.dataset = dataset
        self.installation = installation
        self.nonce = Data(nonce)
        self.trust = trust
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "dataset", "features", "installation", "nonce", "protocol", "required_features", "role", "schemas",
                "trust",
            ])
        let schemas = try reader.array("schemas", maximumCount: 16, allowEmpty: false).map { element -> Int64 in
            guard case .integer(let number) = element, number >= 1 else {
                throw ProtocolError(.wrongType, at: "\(Self.messageName).schemas", "expected positive integers")
            }
            return number
        }
        try self.init(
            role: reader.string("role", maximumBytes: 16),
            protocolVersion: reader.integer("protocol", in: 1...1000), schemas: schemas,
            features: reader.sortedStrings("features", maximumCount: 64, maximumBytes: 64),
            requiredFeatures: reader.sortedStrings("required_features", maximumCount: 64, maximumBytes: 64),
            dataset: reader.id("dataset", as: DatasetID.self),
            installation: reader.id("installation", as: InstallationID.self),
            nonce: reader.bytes("nonce", count: 32),
            trust: TrustSummary(canonical: reader.object("trust"), at: "\(Self.messageName).trust"))
    }

    public var canonical: CanonicalValue {
        .object([
            "dataset": .id(dataset), "features": .strings(features), "installation": .id(installation),
            "nonce": .bytes(nonce), "protocol": .integer(protocolVersion),
            "required_features": .strings(requiredFeatures), "role": .string(role),
            "schemas": .array(schemas.map { .integer($0) }), "trust": trust.canonical,
        ])
    }

    /// This hello's negotiation offer. Feature names that this build does not know are kept, so that a required
    /// unknown feature fails negotiation closed.
    public func offer() throws -> FeatureOffer {
        FeatureOffer(
            protocolVersion: protocolVersion, operationSchemas: schemas,
            supported: Set(try features.map { try ProtocolFeature($0) }),
            required: Set(try requiredFeatures.map { try ProtocolFeature($0) }))
    }
}

/// A bounded Core-signed trust update passed between authenticated peers whose greetings showed different trust
/// summaries: the newer roster, any signer continuity statements needed to reach its signer, and the recovery head
/// when the epoch changed. It carries no owner data.
public struct TrustUpdate: CanonicalMessage, Hashable {
    public static let messageName = "trust_update"
    public static let maximumContinuity = 8

    public let roster: SignedRoster
    /// Continuity statements in rotation order, oldest first.
    public let continuity: [SignerContinuity]
    public let recoveryHead: SignedRecoveryHead?

    public init(roster: SignedRoster, continuity: [SignerContinuity], recoveryHead: SignedRecoveryHead?) throws {
        guard continuity.count <= Self.maximumContinuity else {
            throw ProtocolError(.limitExceeded, at: "\(Self.messageName).continuity", "at most 8 statements")
        }
        if let recoveryHead {
            let head = recoveryHead.body
            guard head.dataset == roster.body.dataset, head.epoch == roster.body.epoch else {
                throw ProtocolError(
                    .bindingMismatch, at: "\(Self.messageName).recovery_head", "another dataset or epoch")
            }
        }
        self.roster = roster
        self.continuity = continuity
        self.recoveryHead = recoveryHead
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName, required: ["continuity", "roster"], optional: ["recovery_head"])
        try self.init(
            roster: SignedRoster(canonical: reader.object("roster")),
            continuity: reader.array("continuity", maximumCount: Self.maximumContinuity).map {
                try SignerContinuity(canonical: $0)
            },
            recoveryHead: reader.has("recovery_head")
                ? SignedRecoveryHead(canonical: reader.object("recovery_head")) : nil)
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("continuity", .array(continuity.map(\.canonical)))
        builder.setIfPresent("recovery_head", recoveryHead?.canonical)
        builder.set("roster", roster.canonical)
        return builder.object
    }
}

/// The receiver's acknowledgement of a trust update. After it, both sides close the connection; owner traffic
/// requires a fresh connection whose greetings show equal trust summaries.
public struct TrustRefreshAcknowledgement: CanonicalMessage, Hashable {
    public static let messageName = "trust_refresh_ack"

    public enum Outcome: String, Hashable, Sendable {
        /// The update was verified and installed.
        case installed
        /// The receiver already held this version or a newer one.
        case current
        /// The update failed verification; nothing was installed.
        case refused
    }

    public let outcome: Outcome
    /// The receiver's trust after handling the update.
    public let rosterVersion: Int64
    public let rosterDigest: Digest256

    public init(outcome: Outcome, rosterVersion: Int64, rosterDigest: Digest256) throws {
        guard rosterVersion >= 1 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).roster_version", "versions start at 1")
        }
        self.outcome = outcome
        self.rosterVersion = rosterVersion
        self.rosterDigest = rosterDigest
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName, required: ["outcome", "roster_digest", "roster_version"])
        try self.init(
            outcome: reader.enumeration("outcome", as: Outcome.self),
            rosterVersion: reader.integer("roster_version", in: 1...CanonicalValue.maximumIntegerMagnitude),
            rosterDigest: reader.digest("roster_digest"))
    }

    public var canonical: CanonicalValue {
        .object([
            "outcome": .string(outcome.rawValue), "roster_digest": .digest(rosterDigest),
            "roster_version": .integer(rosterVersion),
        ])
    }
}
