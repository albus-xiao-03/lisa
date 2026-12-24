// Checks that must pass before any enrollment byte is sent: owner-text preflight and HTTPS leaf pin policy
// (R2 plan §4.2).

import Foundation
import LisaCrypto
import LisaSyncProtocol

/// Owner-text preflight. A refusal here means no enrollment request is sent and no token byte leaves the device.
public enum OwnerTextPreflight {
    /// Decodes the owner text strictly and checks that it is unexpired and intended for this kind of device.
    public static func evaluate(
        _ text: String, deviceClass: DeviceClass, nowMilliseconds now: Int64, limits: ProtocolLimits = .standard
    ) throws -> PairInvitation {
        let invitation = try PairInvitation(ownerText: text, limits: limits)
        guard now < invitation.expiresMilliseconds else {
            throw ProtocolError(.expired, at: "lisa-pair.expires_ms", "the invitation has expired")
        }
        guard invitation.intendedClass == deviceClass else {
            throw ProtocolError(
                .bindingMismatch, at: "lisa-pair.class", "the invitation is for a \(invitation.intendedClass.rawValue)")
        }
        return invitation
    }
}

/// The decision for one HTTPS connection to Core, evaluated on every connection including retries and reconnects.
public enum CoreConnectionTrust: Hashable, Sendable {
    /// `pin` mode: the matched leaf is the only anchor.
    case pinnedLeaf
    /// `ca` mode: the caller must also evaluate the chain to the owner CA with this SHA-256 digest only.
    case ownerCA(digest: Data)
}

/// HTTPS leaf pin policy. The adapter supplies the presented host and leaf SubjectPublicKeyInfo digest after its own
/// certificate checks; this policy never widens trust.
public enum CorePinPolicy {
    /// The presented leaf must match one of `pins` (the current pin and any authorized overlapping next pin), and
    /// the host must be the origin's host.
    public static func evaluate(
        presentedHost: String, presentedLeafDigest: Data, origin: String, mode: TrustMode, pins: [Data],
        caDigest: Data?
    ) throws -> CoreConnectionTrust {
        guard let host = Self.host(of: origin), presentedHost.utf8.elementsEqual(host.utf8) else {
            throw ProtocolError(.bindingMismatch, at: "tls.host", "the connection is not to Core's origin")
        }
        guard !pins.isEmpty, pins.contains(where: { Digests.constantTimeEquals($0, presentedLeafDigest) }) else {
            throw ProtocolError(.bindingMismatch, at: "tls.leaf", "the leaf matches no pin")
        }
        switch mode {
        case .pin:
            return .pinnedLeaf
        case .ca:
            guard let caDigest, caDigest.count == 32 else {
                throw ProtocolError(.bindingMismatch, at: "tls.ca", "ca mode needs the owner CA digest")
            }
            return .ownerCA(digest: Data(caDigest))
        }
    }

    /// The pin decision for an invitation before enrollment: its single leaf pin.
    public static func evaluate(
        presentedHost: String, presentedLeafDigest: Data, invitation: PairInvitation
    ) throws -> CoreConnectionTrust {
        try evaluate(
            presentedHost: presentedHost, presentedLeafDigest: presentedLeafDigest, origin: invitation.origin,
            mode: invitation.mode, pins: [invitation.leafPin], caDigest: invitation.caDigest)
    }

    /// The host of a valid `https://host[:port]` origin; an IPv6 host has no brackets.
    static func host(of origin: String) -> String? {
        try? OwnerTextValidation.parseOrigin(origin, at: "origin").host
    }
}
