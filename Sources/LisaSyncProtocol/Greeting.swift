// Exporter-bound nearby greetings, one signing purpose per role (R2 plan §4.5).

import Foundation
import LisaCrypto

/// A greeting role and its signing purpose.
public protocol GreetingRole: Sendable {
    static var name: String { get }
    static var purpose: SigningPurpose { get }
}

/// The side that opened the connection.
public enum GreetingInitiator: GreetingRole {
    public static var name: String { "initiator" }
    public static var purpose: SigningPurpose { .greetingInitiator }
}

/// The side that accepted the connection.
public enum GreetingResponder: GreetingRole {
    public static var name: String { "responder" }
    public static var purpose: SigningPurpose { .greetingResponder }
}

/// A trust summary each side advertises: its verified roster version and digest and its verified Core head.
public struct TrustSummary: Hashable, Sendable {
    public let rosterVersion: Int64
    public let rosterDigest: Digest256
    public let epoch: RecoveryEpoch
    public let headConfirmation: Int64
    public let headPosition: LogPosition

    public init(
        rosterVersion: Int64, rosterDigest: Digest256, epoch: RecoveryEpoch, headConfirmation: Int64,
        headPosition: LogPosition
    ) {
        self.rosterVersion = rosterVersion
        self.rosterDigest = rosterDigest
        self.epoch = epoch
        self.headConfirmation = headConfirmation
        self.headPosition = headPosition
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(
            value, at: path,
            required: ["epoch", "head_confirmation", "head_position", "roster_digest", "roster_version"])
        rosterVersion = try reader.integer("roster_version", in: 1...CanonicalValue.maximumIntegerMagnitude)
        rosterDigest = try reader.digest("roster_digest")
        epoch = try reader.id("epoch", as: RecoveryEpoch.self)
        headConfirmation = try reader.integer("head_confirmation", in: 0...CanonicalValue.maximumIntegerMagnitude)
        headPosition = try reader.position("head_position")
    }

    var canonical: CanonicalValue {
        .object([
            "epoch": .id(epoch), "head_confirmation": .integer(headConfirmation),
            "head_position": .position(headPosition),
            "roster_digest": .digest(rosterDigest), "roster_version": .integer(rosterVersion),
        ])
    }
}

/// A role-separated greeting signed with the sender's roster-bound operation key. It binds protocol and negotiated
/// features, dataset, both identities, both nonces, both trust summaries and the exporter of this exact TLS connection.
public struct GreetingBody<Role: GreetingRole>: SignedBody, Hashable {
    public static var messageName: String { "greeting_\(Role.name)" }
    public static var purpose: SigningPurpose { Role.purpose }

    public let features: [String]
    public let dataset: DatasetID
    public let sender: InstallationID
    public let receiver: InstallationID
    public let senderNonce: Data
    public let receiverNonce: Data
    public let senderTrust: TrustSummary
    /// What the sender saw the receiver advertise.
    public let receiverTrust: TrustSummary
    public let exporter: Data
    public let sentMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        features: [String], dataset: DatasetID, sender: InstallationID, receiver: InstallationID, senderNonce: Data,
        receiverNonce: Data, senderTrust: TrustSummary, receiverTrust: TrustSummary, exporter: Data,
        sentMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard senderNonce.count == 32, receiverNonce.count == 32, exporter.count == 32 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "nonces and exporter are 32 bytes")
        }
        guard sender != receiver, senderNonce != receiverNonce else {
            throw ProtocolError(.bindingMismatch, at: Self.messageName, "a greeting cannot be reflected")
        }
        guard features == features.sorted(), Set(features).count == features.count, features.count <= 64 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).features", "sorted distinct features")
        }
        self.features = features
        self.dataset = dataset
        self.sender = sender
        self.receiver = receiver
        self.senderNonce = Data(senderNonce)
        self.receiverNonce = Data(receiverNonce)
        self.senderTrust = senderTrust
        self.receiverTrust = receiverTrust
        self.exporter = Data(exporter)
        self.sentMilliseconds = sentMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "dataset", "exporter", "features", "key_id", "protocol", "receiver", "receiver_nonce", "receiver_trust",
                "role", "sender", "sender_nonce", "sender_trust", "sent_ms",
            ])
        guard try reader.integer("protocol", in: 0...1000) == ProtocolVersions.protocolVersion else {
            throw ProtocolError(
                .unsupportedProtocol, at: "\(Self.messageName).protocol", "this build speaks protocol 2")
        }
        guard try reader.string("role", maximumBytes: 16) == Role.name else {
            throw ProtocolError(.bindingMismatch, at: "\(Self.messageName).role", "the greeting is for the other role")
        }
        try self.init(
            features: reader.sortedStrings("features", maximumCount: 64, maximumBytes: 64),
            dataset: reader.id("dataset", as: DatasetID.self), sender: reader.id("sender", as: InstallationID.self),
            receiver: reader.id("receiver", as: InstallationID.self),
            senderNonce: reader.bytes("sender_nonce", count: 32),
            receiverNonce: reader.bytes("receiver_nonce", count: 32),
            senderTrust: TrustSummary(canonical: reader.object("sender_trust"), at: "\(Self.messageName).sender_trust"),
            receiverTrust: TrustSummary(
                canonical: reader.object("receiver_trust"), at: "\(Self.messageName).receiver_trust"),
            exporter: reader.bytes("exporter", count: 32), sentMilliseconds: reader.instant("sent_ms"),
            signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "dataset": .id(dataset), "exporter": .bytes(exporter), "features": .strings(features),
            "key_id": .keyID(signerKeyID), "protocol": .integer(ProtocolVersions.protocolVersion),
            "receiver": .id(receiver), "receiver_nonce": .bytes(receiverNonce),
            "receiver_trust": receiverTrust.canonical,
            "role": .string(Role.name), "sender": .id(sender), "sender_nonce": .bytes(senderNonce),
            "sender_trust": senderTrust.canonical, "sent_ms": .integer(sentMilliseconds),
        ])
    }
}

public typealias InitiatorGreeting = SignedMessage<GreetingBody<GreetingInitiator>>
public typealias ResponderGreeting = SignedMessage<GreetingBody<GreetingResponder>>
