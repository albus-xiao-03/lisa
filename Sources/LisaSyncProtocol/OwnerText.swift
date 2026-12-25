// Owner text: the single-use `lisa-pair:4:` enrollment invitation and the `lisa-reanchor:2:` signer re-anchor
// (R2 plan §4.2 step 2, §6 "Lost signer").
//
// Form: `<prefix><object>:<checksum>`, ASCII, at most 4 KiB. The object is unpadded base64url of canonical JSON. The
// checksum is the first four bytes of SHA-256 over the prefix and object text (without the checksum), as eight
// lower-case hexadecimal digits; it catches typing errors, and owner custody authenticates the source. Every check
// runs before anything is sent: a refused text discloses no token.

import Foundation
import LisaCrypto

/// Shared owner-text rules.
public enum OwnerTextValidation {
    /// Splits and checks `text` as owner text of `family` at `version`, returning the decoded canonical object.
    public static func decodeObject(
        _ text: String, family: String, version: Int, limits: ProtocolLimits
    ) throws -> CanonicalValue {
        let location = "\(family):\(version)"
        let bytes = Array(text.utf8)
        guard bytes.count <= limits.maximumOwnerTextBytes, bytes.allSatisfy({ $0 >= 0x21 && $0 <= 0x7E }) else {
            throw ProtocolError(.limitExceeded, at: location, "owner text is printable ASCII up to 4 KiB")
        }
        let familyPrefix = "\(family):"
        guard text.hasPrefix(familyPrefix) else {
            throw ProtocolError(.invalidValue, at: location, "the text does not start with \(familyPrefix)")
        }
        let prefix = "\(familyPrefix)\(version):"
        guard text.hasPrefix(prefix) else {
            throw ProtocolError(.unsupportedProtocol, at: location, "unsupported owner text version")
        }
        let rest = text.dropFirst(prefix.count)
        guard let separator = rest.lastIndex(of: ":") else {
            throw ProtocolError(.invalidValue, at: location, "the checksum is missing")
        }
        let object = String(rest[..<separator])
        let checksum = String(rest[rest.index(after: separator)...])
        guard checksum.utf8.count == 8,
            checksum.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) })
        else { throw ProtocolError(.invalidValue, at: location, "the checksum is eight lower-case hex digits") }
        guard checksum == Self.checksum(prefix: prefix, object: object) else {
            throw ProtocolError(.checksumMismatch, at: location, "the checksum does not match; check for typing errors")
        }
        let json: Data
        do {
            json = try CanonicalBase64URL.decode(object)
        } catch {
            throw ProtocolError(.malformedBase64, at: location, "the object is not unpadded base64url")
        }
        do {
            return try CanonicalJSON.decode(json, limits: limits.ownerTextJSON)
        } catch let error as CanonicalJSONError {
            throw ProtocolError.from(error, at: location)
        }
    }

    /// Encodes `value` as owner text of `family` at `version`: the prefix, the object and its checksum.
    public static func encode(_ value: CanonicalValue, family: String, version: Int) -> String {
        let prefix = "\(family):\(version):"
        let object = CanonicalBase64URL.encode(CanonicalJSON.encode(value))
        return "\(prefix)\(object):\(checksum(prefix: prefix, object: object))"
    }

    static func checksum(prefix: String, object: String) -> String {
        Digests.sha256Hex(Data((prefix + object).utf8)).prefix(8).lowercased()
    }

    /// Reads a Core signing key and its full fingerprint, refusing a fingerprint without the key.
    static func coreKey(_ reader: FieldReader) throws -> P256PublicKey {
        if !reader.has("core_key"), reader.has("core_key_fingerprint") {
            throw ProtocolError(
                .missingField, at: "\(reader.path).core_key", "a fingerprint alone cannot authenticate Core's key")
        }
        let key = try reader.publicKey("core_key")
        let fingerprint = try reader.string("core_key_fingerprint", maximumBytes: 64)
        guard fingerprint == key.fingerprintHex else {
            throw ProtocolError(
                .digestMismatch, at: "\(reader.path).core_key_fingerprint", "the fingerprint does not match the key")
        }
        return key
    }

    /// Validates an HTTPS origin: `https://host[:port]` without user information, path, query or fragment.
    public static func validateOrigin(_ origin: String, at location: String) throws {
        _ = try parseOrigin(origin, at: location)
    }

    /// Parses an origin of exactly `https://host[:port]` by hand, so that every platform accepts the same strings:
    /// a lower-case DNS name, a canonical dotted IPv4 address or a bracketed IPv6 address in RFC 5952 form, and an
    /// optional port from 1 to 65535 without leading zeros. Paths, queries, fragments and user information are
    /// refused. The returned host has no brackets.
    public static func parseOrigin(_ origin: String, at location: String) throws -> (host: String, port: Int?) {
        let invalid = ProtocolError(.invalidValue, at: location, "expected https://host[:port] only")
        let bytes = Array(origin.utf8)
        let scheme = Array("https://".utf8)
        guard bytes.count <= 256, bytes.starts(with: scheme) else { throw invalid }
        var rest = bytes[scheme.count...]
        let host: String
        if rest.first == UInt8(ascii: "[") {
            guard let close = rest.firstIndex(of: UInt8(ascii: "]")) else { throw invalid }
            let literal = String(decoding: rest[(rest.startIndex + 1)..<close], as: UTF8.self)
            guard let canonical = canonicalIPv6(literal), canonical == literal else { throw invalid }
            host = literal
            rest = rest[(close + 1)...]
        } else {
            let end = rest.firstIndex(of: UInt8(ascii: ":")) ?? rest.endIndex
            host = String(decoding: rest[rest.startIndex..<end], as: UTF8.self)
            guard isDNSNameOrIPv4(host) else { throw invalid }
            rest = rest[end...]
        }
        guard let colon = rest.first else { return (host, nil) }
        let digits = rest.dropFirst()
        guard colon == UInt8(ascii: ":"), (1...5).contains(digits.count), digits.first != UInt8(ascii: "0"),
            digits.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
            let port = Int(String(decoding: digits, as: UTF8.self)), (1...65_535).contains(port)
        else { throw ProtocolError(.invalidValue, at: location, "the port is not 1–65535 without leading zeros") }
        return (host, port)
    }

    /// Lower-case LDH labels of 1–63 bytes, at most 253 bytes in all; an all-numeric name must be a canonical
    /// dotted IPv4 address.
    static func isDNSNameOrIPv4(_ host: String) -> Bool {
        let bytes = Array(host.utf8)
        guard (1...253).contains(bytes.count) else { return false }
        let labels = bytes.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        let isDigit = { (byte: UInt8) in byte >= 0x30 && byte <= 0x39 }
        for label in labels {
            guard (1...63).contains(label.count), label.first != UInt8(ascii: "-"), label.last != UInt8(ascii: "-"),
                label.allSatisfy({ isDigit($0) || ($0 >= 0x61 && $0 <= 0x7A) || $0 == UInt8(ascii: "-") })
            else { return false }
        }
        guard labels.allSatisfy({ $0.allSatisfy(isDigit) }) else { return true }
        return labels.count == 4
            && labels.allSatisfy { label in
                label.count <= 3 && (label.count == 1 || label.first != UInt8(ascii: "0"))
                    && Int(String(decoding: label, as: UTF8.self)).map { $0 <= 255 } == true
            }
    }

    /// The RFC 5952 text of an IPv6 address written as groups of hexadecimal digits, or nil if `text` is not one.
    /// Embedded IPv4 notation and zone identifiers are not accepted.
    static func canonicalIPv6(_ text: String) -> String? {
        let bytes = Array(text.utf8)
        guard (2...39).contains(bytes.count),
            bytes.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) || $0 == UInt8(ascii: ":") })
        else { return nil }
        func groups(_ part: String) -> [UInt16]? {
            if part.isEmpty { return [] }
            var values = [UInt16]()
            for group in part.split(separator: ":", omittingEmptySubsequences: false) {
                guard (1...4).contains(group.utf8.count), let value = UInt16(group, radix: 16) else { return nil }
                values.append(value)
            }
            return values
        }
        let halves = text.components(separatedBy: "::")
        var address: [UInt16]
        switch halves.count {
        case 1:
            guard let all = groups(text), all.count == 8 else { return nil }
            address = all
        case 2:
            guard let head = groups(halves[0]), let tail = groups(halves[1]), head.count + tail.count <= 7 else {
                return nil
            }
            address = head + [UInt16](repeating: 0, count: 8 - head.count - tail.count) + tail
        default:
            return nil
        }
        var bestStart = -1
        var bestLength = 0
        var index = 0
        while index < 8 {
            guard address[index] == 0 else {
                index += 1
                continue
            }
            var end = index
            while end < 8, address[end] == 0 { end += 1 }
            if end - index > bestLength {
                bestStart = index
                bestLength = end - index
            }
            index = end
        }
        let hex = address.map { String($0, radix: 16) }
        guard bestLength >= 2 else { return hex.joined(separator: ":") }
        let head = hex[..<bestStart].joined(separator: ":")
        let tail = hex[(bestStart + bestLength)...].joined(separator: ":")
        return head + "::" + tail
    }
}

/// How the candidate authenticates Core's HTTPS server.
public enum TrustMode: String, Hashable, Sendable {
    /// Anchor solely to the pinned leaf.
    case pin
    /// Evaluate the chain to the owner's private CA, and also check the pinned leaf.
    case ca
}

/// The `lisa-pair:4:` first-bootstrap invitation.
public struct PairInvitation: Hashable, Sendable {
    public static let family = "lisa-pair"
    public static let version = 4

    public let origin: String
    public let mode: TrustMode
    /// SHA-256 of the HTTPS leaf SubjectPublicKeyInfo.
    public let leafPin: Data
    /// SHA-256 of the owner CA certificate; present exactly in `ca` mode.
    public let caDigest: Data?
    public let dataset: DatasetID
    public let enrollmentID: EnrollmentID
    public let intendedName: String
    public let intendedClass: DeviceClass
    public let expiresMilliseconds: Int64
    /// The 32-byte single-use token. Never log or display it after the owner text.
    public let token: Data
    public let coreKey: P256PublicKey

    public init(
        origin: String, mode: TrustMode, leafPin: Data, caDigest: Data?, dataset: DatasetID, enrollmentID: EnrollmentID,
        intendedName: String, intendedClass: DeviceClass, expiresMilliseconds: Int64, token: Data,
        coreKey: P256PublicKey
    ) throws {
        try OwnerTextValidation.validateOrigin(origin, at: "lisa-pair.origin")
        guard leafPin.count == 32 else { throw ProtocolError(.invalidValue, at: "lisa-pair.leaf_pin", "32 bytes") }
        guard (mode == .ca) == (caDigest != nil), caDigest.map({ $0.count == 32 }) ?? true else {
            throw ProtocolError(.invalidValue, at: "lisa-pair.ca_digest", "present with 32 bytes exactly in ca mode")
        }
        guard !intendedName.isEmpty, intendedName.utf8.count <= 64 else {
            throw ProtocolError(.invalidValue, at: "lisa-pair.name", "a device name is 1–64 bytes")
        }
        guard token.count == 32 else { throw ProtocolError(.invalidValue, at: "lisa-pair.token", "32 bytes") }
        self.origin = origin
        self.mode = mode
        self.leafPin = Data(leafPin)
        self.caDigest = caDigest.map { Data($0) }
        self.dataset = dataset
        self.enrollmentID = enrollmentID
        self.intendedName = intendedName
        self.intendedClass = intendedClass
        self.expiresMilliseconds = expiresMilliseconds
        self.token = Data(token)
        self.coreKey = coreKey
    }

    /// Decodes and checks owner text. Expiry is checked separately against a trusted clock.
    public init(ownerText text: String, limits: ProtocolLimits = .standard) throws {
        let value = try OwnerTextValidation.decodeObject(
            text, family: Self.family, version: Self.version, limits: limits)
        let reader = try FieldReader(
            value, at: "lisa-pair",
            required: [
                "class", "core_key", "core_key_fingerprint", "dataset", "enrollment_id", "expires_ms", "leaf_pin",
                "mode",
                "name", "origin", "token", "v",
            ],
            optional: ["ca_digest"])
        guard try reader.integer("v", in: 0...1000) == Int64(Self.version) else {
            throw ProtocolError(.unsupportedProtocol, at: "lisa-pair.v", "the object version does not match the prefix")
        }
        let coreKey = try OwnerTextValidation.coreKey(reader)
        try self.init(
            origin: reader.string("origin", maximumBytes: 256), mode: reader.enumeration("mode", as: TrustMode.self),
            leafPin: reader.bytes("leaf_pin", count: 32),
            caDigest: reader.has("ca_digest") ? reader.bytes("ca_digest", count: 32) : nil,
            dataset: reader.id("dataset", as: DatasetID.self),
            enrollmentID: reader.id("enrollment_id", as: EnrollmentID.self),
            intendedName: reader.string("name", maximumBytes: 64),
            intendedClass: reader.enumeration("class", as: DeviceClass.self),
            expiresMilliseconds: reader.instant("expires_ms"), token: reader.bytes("token", count: 32), coreKey: coreKey
        )
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.setIfPresent("ca_digest", caDigest.map { .bytes($0) })
        builder.set("class", .string(intendedClass.rawValue))
        builder.set("core_key", .key(coreKey))
        builder.set("core_key_fingerprint", .string(coreKey.fingerprintHex))
        builder.set("dataset", .id(dataset))
        builder.set("enrollment_id", .id(enrollmentID))
        builder.set("expires_ms", .integer(expiresMilliseconds))
        builder.set("leaf_pin", .bytes(leafPin))
        builder.set("mode", .string(mode.rawValue))
        builder.set("name", .string(intendedName))
        builder.set("origin", .string(origin))
        builder.set("token", .bytes(token))
        builder.set("v", .integer(Int64(Self.version)))
        return builder.object
    }

    /// The owner text, shown once.
    public var ownerText: String {
        OwnerTextValidation.encode(canonical, family: Self.family, version: Self.version)
    }

    /// What Core stores instead of the token.
    public var tokenHash: Data { EnrollmentTokenHash.digest(token: token) }
}

/// The `lisa-reanchor:2:` owner text for re-anchoring after loss of Core's signing key. It grants no membership and
/// changes no TLS pin.
public struct ReanchorStatement: Hashable, Sendable {
    public static let family = "lisa-reanchor"
    public static let version = 2

    public let device: MemberDeviceID
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let coreKey: P256PublicKey
    /// The highest confirmed recovery sequence.
    public let confirmedSequence: Int64
    /// The exact digest of that confirmation.
    public let confirmationDigest: Data
    /// The length and SHA-256 of the bounded signed continuity proof delivered separately.
    public let proofLength: Int64
    public let proofDigest: Data

    public init(
        device: MemberDeviceID, dataset: DatasetID, epoch: RecoveryEpoch, coreKey: P256PublicKey,
        confirmedSequence: Int64, confirmationDigest: Data, proofLength: Int64, proofDigest: Data
    ) throws {
        guard confirmationDigest.count == 32, proofDigest.count == 32 else {
            throw ProtocolError(.invalidValue, at: "lisa-reanchor", "digests are 32 bytes")
        }
        guard (1...1_048_576).contains(proofLength) else {
            throw ProtocolError(.invalidValue, at: "lisa-reanchor.proof_length", "the proof is 1 byte to 1 MiB")
        }
        self.device = device
        self.dataset = dataset
        self.epoch = epoch
        self.coreKey = coreKey
        self.confirmedSequence = confirmedSequence
        self.confirmationDigest = Data(confirmationDigest)
        self.proofLength = proofLength
        self.proofDigest = Data(proofDigest)
    }

    public init(ownerText text: String, limits: ProtocolLimits = .standard) throws {
        let value = try OwnerTextValidation.decodeObject(
            text, family: Self.family, version: Self.version, limits: limits)
        let reader = try FieldReader(
            value, at: "lisa-reanchor",
            required: [
                "confirmation_digest", "confirmed_sequence", "core_key", "core_key_fingerprint", "dataset", "device",
                "epoch", "proof_length", "proof_sha256", "v",
            ])
        guard try reader.integer("v", in: 0...1000) == Int64(Self.version) else {
            throw ProtocolError(.unsupportedProtocol, at: "lisa-reanchor.v", "the object version does not match")
        }
        let coreKey = try OwnerTextValidation.coreKey(reader)
        try self.init(
            device: reader.id("device", as: MemberDeviceID.self), dataset: reader.id("dataset", as: DatasetID.self),
            epoch: reader.id("epoch", as: RecoveryEpoch.self), coreKey: coreKey,
            confirmedSequence: reader.integer("confirmed_sequence", in: 0...CanonicalValue.maximumIntegerMagnitude),
            confirmationDigest: reader.bytes("confirmation_digest", count: 32),
            proofLength: reader.integer("proof_length", in: 0...CanonicalValue.maximumIntegerMagnitude),
            proofDigest: reader.bytes("proof_sha256", count: 32))
    }

    public var canonical: CanonicalValue {
        .object([
            "confirmation_digest": .bytes(confirmationDigest), "confirmed_sequence": .integer(confirmedSequence),
            "core_key": .key(coreKey), "core_key_fingerprint": .string(coreKey.fingerprintHex), "dataset": .id(dataset),
            "device": .id(device), "epoch": .id(epoch), "proof_length": .integer(proofLength),
            "proof_sha256": .bytes(proofDigest), "v": .integer(Int64(Self.version)),
        ])
    }

    public var ownerText: String {
        OwnerTextValidation.encode(canonical, family: Self.family, version: Self.version)
    }

    /// Whether `proof` is the continuity proof this statement names.
    public func matchesProof(_ proof: Data) -> Bool {
        Int64(proof.count) == proofLength && Digests.constantTimeEquals(Digests.sha256(proof), proofDigest)
    }
}
