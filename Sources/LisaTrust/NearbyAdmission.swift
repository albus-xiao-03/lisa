// Nearby session admission: TLS leaf to roster, hello checks and negotiation, then exporter-bound greetings that open
// either the data path or a trust-only refresh (R2 plan §4.5).

import Foundation
import LisaCrypto
import LisaSyncProtocol

/// Which way a trust-only refresh runs.
public enum TrustRefreshDirection: String, Hashable, Sendable {
    /// This side holds the newer roster and sends it.
    case send
    /// The peer holds the newer roster; this side receives and verifies it.
    case receive
}

/// What a verified nearby connection may carry.
public enum NearbySessionDecision: Hashable, Sendable {
    /// Both sides hold the same verified trust: owner data may flow.
    case data(NegotiatedSession)
    /// Both sides authenticated under fresh trust but hold different roster versions. Only one bounded trust update
    /// and its acknowledgement may pass, then both sides close; owner data needs a fresh connection.
    case trustRefreshOnly(NegotiatedSession, direction: TrustRefreshDirection)
}

/// One mutually authenticated nearby connection after the hello exchange.
public struct NearbyConnection: Hashable, Sendable {
    public let localHello: NearbyHello
    public let peerHello: NearbyHello
    public let peer: RosterMember
    public let session: NegotiatedSession
    /// The 32-byte TLS exporter of this exact connection.
    public let exporter: Data
}

/// Admission and greeting decisions for nearby connections. Each refusal is a typed ``ProtocolError``; the caller
/// closes the connection without sending owner data.
public enum NearbyAdmission {
    /// Checks the hellos after mutual TLS. The peer's TLS leaf must be bound to an active, unrevoked roster member,
    /// trust must be fresh, both sides must be in this dataset in opposite roles with distinct challenges, the local
    /// hello must advertise this replica's actual trust and the offers must negotiate.
    public static func admit(
        localHello: NearbyHello, peerHello: NearbyHello, peerLeafDigest: Data, exporter: Data, trust: VerifiedTrust,
        nowMilliseconds now: Int64, policy: TrustPolicy = .standard
    ) throws -> NearbyConnection {
        try trust.requireFresh(nowMilliseconds: now, policy: policy)
        guard exporter.count == 32 else {
            throw ProtocolError(.bindingMismatch, at: "exporter", "the connection's exporter is unavailable")
        }
        guard localHello.dataset == trust.dataset, peerHello.dataset == trust.dataset else {
            throw ProtocolError(.datasetMismatch, at: "nearby_hello.dataset", "the peer is in another dataset")
        }
        guard localHello.role != peerHello.role else {
            throw ProtocolError(.bindingMismatch, at: "nearby_hello.role", "both sides claim the same role")
        }
        guard localHello.installation != peerHello.installation,
            !Digests.constantTimeEquals(localHello.nonce, peerHello.nonce)
        else { throw ProtocolError(.replayed, at: "nearby_hello", "the hello reflects this side's identity or nonce") }
        let advertised = localHello.trust
        guard advertised.rosterVersion == trust.version, advertised.rosterDigest == trust.digest,
            advertised.epoch == trust.epoch, advertised.headConfirmation == trust.body.headConfirmation
        else { throw ProtocolError(.bindingMismatch, at: "nearby_hello.trust", "the local hello misstates trust") }
        _ = try trust.activeMember(localHello.installation)
        let peer = try trust.activeMember(peerHello.installation)
        guard
            let leaf = peer.transportLeaves.first(where: { Digests.constantTimeEquals($0.spkiDigest, peerLeafDigest) })
        else { throw ProtocolError(.bindingMismatch, at: "tls.leaf", "the TLS leaf is not bound to the member") }
        guard now < leaf.notAfterMilliseconds else {
            throw ProtocolError(.expired, at: "tls.leaf", "the member's TLS leaf binding has expired")
        }
        let session = try Negotiation.negotiate(local: localHello.offer(), remote: peerHello.offer())
        return NearbyConnection(
            localHello: localHello, peerHello: peerHello, peer: peer, session: session, exporter: Data(exporter))
    }

    /// The greeting this side signs with its roster-bound operation key.
    public static func greeting<Role: GreetingRole>(
        on connection: NearbyConnection, as role: Role.Type, signerKeyID: KeyID, nowMilliseconds now: Int64
    ) throws -> GreetingBody<Role> {
        guard connection.localHello.role == Role.name else {
            throw ProtocolError(
                .bindingMismatch, at: "greeting.role", "this side's role is \(connection.localHello.role)")
        }
        return try GreetingBody<Role>(
            features: connection.session.features.map(\.name).sorted(), dataset: connection.localHello.dataset,
            sender: connection.localHello.installation, receiver: connection.peerHello.installation,
            senderNonce: connection.localHello.nonce, receiverNonce: connection.peerHello.nonce,
            senderTrust: connection.localHello.trust, receiverTrust: connection.peerHello.trust,
            exporter: connection.exporter, sentMilliseconds: now, signerKeyID: signerKeyID)
    }

    /// Verifies the peer's greeting against this exact connection and decides what the connection may carry.
    public static func decide<Role: GreetingRole>(
        _ greeting: SignedMessage<GreetingBody<Role>>, on connection: NearbyConnection, trust: VerifiedTrust,
        nowMilliseconds now: Int64, policy: TrustPolicy = .standard
    ) throws -> NearbySessionDecision {
        let body = greeting.body
        let local = connection.localHello
        let remote = connection.peerHello
        guard Role.name == remote.role else {
            throw ProtocolError(.bindingMismatch, at: "greeting.role", "the greeting is for the other role")
        }
        guard body.dataset == trust.dataset, body.sender == remote.installation, body.receiver == local.installation
        else { throw ProtocolError(.bindingMismatch, at: "greeting", "the greeting names other identities") }
        guard Digests.constantTimeEquals(body.senderNonce, remote.nonce),
            Digests.constantTimeEquals(body.receiverNonce, local.nonce)
        else { throw ProtocolError(.replayed, at: "greeting", "the greeting is not bound to this connection's nonces") }
        guard Digests.constantTimeEquals(body.exporter, connection.exporter) else {
            throw ProtocolError(.bindingMismatch, at: "greeting.exporter", "the greeting is for another connection")
        }
        guard body.features == connection.session.features.map(\.name).sorted() else {
            throw ProtocolError(.bindingMismatch, at: "greeting.features", "the greeting names other features")
        }
        guard body.senderTrust == remote.trust, body.receiverTrust == local.trust else {
            throw ProtocolError(.bindingMismatch, at: "greeting.trust", "the transcripts differ")
        }
        guard body.sentMilliseconds >= now - policy.greetingSkewMilliseconds else {
            throw ProtocolError(.expired, at: "greeting.sent_ms", "the greeting is too old")
        }
        guard body.sentMilliseconds <= now + policy.greetingSkewMilliseconds else {
            throw ProtocolError(.notYetValid, at: "greeting.sent_ms", "the greeting is from the future")
        }
        let peer = try trust.activeMember(remote.installation)
        guard let key = peer.currentSigningKey, key.keyID == body.signerKeyID else {
            throw ProtocolError(.unknownKey, at: "greeting.key_id", "not the member's current signing key")
        }
        try greeting.verify(with: key.key)
        if local.trust.rosterVersion == remote.trust.rosterVersion {
            guard local.trust.rosterDigest == remote.trust.rosterDigest, local.trust.epoch == remote.trust.epoch,
                local.trust.headConfirmation == remote.trust.headConfirmation
            else { throw ProtocolError(.divergentVersion, at: "greeting.trust", "equal versions with different trust") }
            return .data(connection.session)
        }
        guard connection.session.features.contains(.trustRefresh) else {
            throw ProtocolError(.unsupportedFeature, at: "greeting.trust", "trust differs and refresh is unavailable")
        }
        let direction: TrustRefreshDirection =
            local.trust.rosterVersion > remote.trust.rosterVersion ? .send : .receive
        return .trustRefreshOnly(connection.session, direction: direction)
    }
}
