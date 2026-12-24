// Dynamic Picture frames, the manual pairing value and the rotating listener tag (R2 plan §4.3).
//
// A frame carries no stable identifier, owner record, token or private key: only the version, purpose, display role,
// the attempt's session, an increasing frame number, a fresh one-use challenge, the expiry and the SHA-256 of the
// attempt's ephemeral public key.

import Foundation
import LisaCrypto

/// One picture frame. Its text form is `lisa-frame:1:<base64url canonical JSON>`, at most 1 KiB.
public struct PairingFrame: CanonicalMessage, Hashable {
    public static let messageName = "pairing_frame"
    public static let textPrefix = "lisa-frame:1:"
    public static let purposeName = "lisa-pairing"

    public let session: PairingSessionID
    public let frameNumber: Int64
    public let challenge: Data
    public let expiresMilliseconds: Int64
    public let ephemeralKeyDigest: Data

    public init(
        session: PairingSessionID, frameNumber: Int64, challenge: Data, expiresMilliseconds: Int64,
        ephemeralKeyDigest: Data
    ) throws {
        guard frameNumber >= 0, challenge.count == 32, ephemeralKeyDigest.count == 32 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "a frame has a 32-byte challenge and key digest")
        }
        self.session = session
        self.frameNumber = frameNumber
        self.challenge = Data(challenge)
        self.expiresMilliseconds = expiresMilliseconds
        self.ephemeralKeyDigest = Data(ephemeralKeyDigest)
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: ["challenge", "ephemeral_key_sha256", "expires_ms", "frame", "purpose", "role", "session", "v"])
        guard try reader.integer("v", in: 0...1000) == 1 else {
            throw ProtocolError(.unsupportedProtocol, at: "\(Self.messageName).v", "unsupported frame version")
        }
        guard try reader.string("purpose", maximumBytes: 32) == Self.purposeName,
            try reader.string("role", maximumBytes: 16) == "display"
        else { throw ProtocolError(.invalidValue, at: Self.messageName, "not a Lisa pairing display frame") }
        try self.init(
            session: reader.id("session", as: PairingSessionID.self),
            frameNumber: reader.integer("frame", in: 0...CanonicalValue.maximumIntegerMagnitude),
            challenge: reader.bytes("challenge", count: 32), expiresMilliseconds: reader.instant("expires_ms"),
            ephemeralKeyDigest: reader.bytes("ephemeral_key_sha256", count: 32))
    }

    public var canonical: CanonicalValue {
        .object([
            "challenge": .bytes(challenge), "ephemeral_key_sha256": .bytes(ephemeralKeyDigest),
            "expires_ms": .integer(expiresMilliseconds), "frame": .integer(frameNumber),
            "purpose": .string(Self.purposeName), "role": .string("display"), "session": .id(session), "v": .integer(1),
        ])
    }

    /// The text a picture encodes.
    public var text: String { Self.textPrefix + CanonicalBase64URL.encode(canonicalBytes) }

    /// Decodes one complete frame text within the frame limit.
    public init(text: String, limits: ProtocolLimits = .standard) throws {
        guard text.utf8.count <= limits.maximumPairingFrameBytes, text.hasPrefix(Self.textPrefix) else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "not a complete Lisa frame within 1 KiB")
        }
        let bytes: Data
        do {
            bytes = try CanonicalBase64URL.decode(String(text.dropFirst(Self.textPrefix.count)))
        } catch {
            throw ProtocolError(.malformedBase64, at: Self.messageName, "the frame is not unpadded base64url")
        }
        try self.init(canonicalBytes: bytes, limits: limits.pairingFrameJSON)
    }

    /// Frame windows: the current and the immediately preceding frame stay eligible up to `graceMilliseconds`.
    public func isEligible(
        currentFrame: Int64, currentFrameStartedMilliseconds: Int64, nowMilliseconds: Int64,
        graceMilliseconds: Int64 = 4000
    ) -> Bool {
        guard nowMilliseconds < expiresMilliseconds else { return false }
        if frameNumber == currentFrame { return true }
        return frameNumber == currentFrame - 1 && nowMilliseconds - currentFrameStartedMilliseconds <= graceMilliseconds
    }

    /// The rotating tag that identifies the attempt's ephemeral listener for one frame, without publishing the
    /// session, challenge or key: the first 8 bytes of a domain-separated digest of session and frame number.
    public static func listenerTag(session: PairingSessionID, frameNumber: Int64) -> Data {
        var body = session.bytes
        for shift in stride(from: 56, through: 0, by: -8) {
            body.append(UInt8(truncatingIfNeeded: UInt64(bitPattern: frameNumber) >> UInt64(shift)))
        }
        return DomainSeparation.digest(purpose: .pairingListener, body: body).prefix(8)
    }
}

/// The one-use manual pairing value: 10 random rendezvous bytes, a 4-byte commitment to the ephemeral key, and a
/// 2-byte checksum, shown as 26 Crockford base-32 characters in groups of four.
public struct ManualPairingCode: Hashable, Sendable {
    public let rendezvous: Data
    public let keyCommitment: Data

    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    /// A fresh value committing to the ephemeral key digest.
    public init(ephemeralKeyDigest: Data) {
        let rendezvous = RandomTokens.bytes(10)
        self.rendezvous = rendezvous
        keyCommitment = Self.commitment(rendezvous: rendezvous, ephemeralKeyDigest: ephemeralKeyDigest)
    }

    init(rendezvous: Data, keyCommitment: Data) {
        self.rendezvous = rendezvous
        self.keyCommitment = keyCommitment
    }

    static func commitment(rendezvous: Data, ephemeralKeyDigest: Data) -> Data {
        DomainSeparation.digest(purpose: .manualRendezvous, body: Data([0x01]) + rendezvous + ephemeralKeyDigest)
            .prefix(4)
    }

    static func checksum(rendezvous: Data, keyCommitment: Data) -> Data {
        DomainSeparation.digest(purpose: .manualRendezvous, body: Data([0x02]) + rendezvous + keyCommitment).prefix(2)
    }

    /// Whether the live listener's ephemeral key matches the commitment the owner typed.
    public func matches(ephemeralKeyDigest: Data) -> Bool {
        Digests.constantTimeEquals(
            Self.commitment(rendezvous: rendezvous, ephemeralKeyDigest: ephemeralKeyDigest), keyCommitment)
    }

    /// The grouped display form, for example `7K3M-…`.
    public var text: String {
        let bytes = [UInt8](
            rendezvous + keyCommitment + Self.checksum(rendezvous: rendezvous, keyCommitment: keyCommitment))
        var bits = 0
        var accumulator = 0
        var characters = [Character]()
        for byte in bytes {
            accumulator = (accumulator << 8 | Int(byte)) & 0xFFFF
            bits += 8
            while bits >= 5 {
                characters.append(Self.alphabet[(accumulator >> (bits - 5)) & 0x1F])
                bits -= 5
            }
        }
        if bits > 0 { characters.append(Self.alphabet[(accumulator << (5 - bits)) & 0x1F]) }
        return stride(from: 0, to: characters.count, by: 4).map {
            String(characters[$0..<min($0 + 4, characters.count)])
        }.joined(separator: "-")
    }

    /// Reads a typed value. Case, spaces and hyphens are ignored; O reads as 0 and I or L as 1.
    public init(text: String) throws {
        var values = [Int]()
        for character in text.uppercased() where character != "-" && character != " " {
            let normalized: Character =
                switch character {
                case "O": "0"
                case "I", "L": "1"
                default: character
                }
            guard let value = Self.alphabet.firstIndex(of: normalized) else {
                throw ProtocolError(.invalidValue, at: "manual_code", "use only the characters shown")
            }
            values.append(value)
        }
        guard values.count == 26 else {
            throw ProtocolError(.invalidValue, at: "manual_code", "the value has 26 characters")
        }
        var bytes = [UInt8]()
        var accumulator = 0
        var bits = 0
        for value in values {
            accumulator = (accumulator << 5 | value) & 0xFFFF
            bits += 5
            if bits >= 8 {
                bytes.append(UInt8((accumulator >> (bits - 8)) & 0xFF))
                bits -= 8
            }
        }
        guard bytes.count == 16, accumulator & ((1 << bits) - 1) == 0 else {
            throw ProtocolError(.invalidValue, at: "manual_code", "the value is not a Lisa pairing value")
        }
        let rendezvous = Data(bytes[0..<10])
        let commitment = Data(bytes[10..<14])
        guard Data(bytes[14..<16]) == Self.checksum(rendezvous: rendezvous, keyCommitment: commitment) else {
            throw ProtocolError(.checksumMismatch, at: "manual_code", "check the value for typing errors")
        }
        self.init(rendezvous: rendezvous, keyCommitment: commitment)
    }
}
