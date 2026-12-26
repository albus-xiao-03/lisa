// Random 128-bit protocol identifiers, entity references, dots and change-log positions (R2 plan §3.2).

import Foundation
import LisaCrypto

/// Names one kind of protocol identifier, so identifiers of different kinds cannot be mixed up.
public protocol SyncIdentifierKind: Sendable {
    static var name: String { get }
}

/// A random 128-bit identifier, written as 22 characters of unpadded base64url.
public struct SyncID<Kind: SyncIdentifierKind>: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let bytes: Data

    public init(bytes: Data) throws {
        guard bytes.count == 16 else {
            throw ProtocolError(.invalidValue, at: Kind.name, "an identifier must be 16 bytes")
        }
        self.bytes = Data(bytes)
    }

    public init(text: String) throws {
        do {
            bytes = try CanonicalBase64URL.decode(text, byteCount: 16)
        } catch {
            throw ProtocolError(.malformedBase64, at: Kind.name, "an identifier must be 22 base64url characters")
        }
    }

    /// A new identifier from the platform random generator.
    public static func random() -> SyncID {
        try! SyncID(bytes: RandomTokens.bytes(16))
    }

    public var text: String { CanonicalBase64URL.encode(bytes) }

    public var description: String { text }

    public static func < (lhs: SyncID, rhs: SyncID) -> Bool {
        lhs.bytes.lexicographicallyPrecedes(rhs.bytes)
    }
}

public enum DatasetKind: SyncIdentifierKind {
    public static let name = "dataset"
}

public enum InstallationKind: SyncIdentifierKind {
    public static let name = "installation"
}

public enum IncarnationKind: SyncIdentifierKind {
    public static let name = "incarnation"
}

public enum OperationKind: SyncIdentifierKind {
    public static let name = "operation"
}

public enum EnrollmentKind: SyncIdentifierKind {
    public static let name = "enrollment"
}

public enum PairingSessionKind: SyncIdentifierKind {
    public static let name = "pairing_session"
}

public enum RecoveryEpochKind: SyncIdentifierKind {
    public static let name = "epoch"
}

public enum MemberDeviceKind: SyncIdentifierKind {
    public static let name = "device"
}

public enum AssignmentKind: SyncIdentifierKind {
    public static let name = "assignment"
}

public enum ChallengeKind: SyncIdentifierKind {
    public static let name = "challenge"
}

/// The kind of a restore's identifier: one restore of a Core backup, from the restore's intent to the review that
/// releases it. Core and its devices name a recovery run by it.
public enum RestoreKind: SyncIdentifierKind {
    public static let name = "restore"
}

/// The owner's dataset.
public typealias DatasetID = SyncID<DatasetKind>
/// One installation of a Lisa app or Core, independent of its writer incarnations.
public typealias InstallationID = SyncID<InstallationKind>
/// One writer of an installation; allocated afresh on every launch under the installation lock.
public typealias IncarnationID = SyncID<IncarnationKind>
/// The random, stable identity of one operation.
public typealias OperationID = SyncID<OperationKind>
/// A first-bootstrap enrollment or a pairing introduction.
public typealias EnrollmentID = SyncID<EnrollmentKind>
/// One pairing attempt; it is also the identity of the introduction that attempt produces.
public typealias PairingSessionID = SyncID<PairingSessionKind>
/// A recovery epoch. Any restore that could move canonical history backward starts a new random epoch.
public typealias RecoveryEpoch = SyncID<RecoveryEpochKind>
/// The device identity Core assigns at enrollment.
public typealias MemberDeviceID = SyncID<MemberDeviceKind>
/// One notification assignment.
public typealias AssignmentID = SyncID<AssignmentKind>
/// A one-use challenge.
public typealias ChallengeID = SyncID<ChallengeKind>

/// An owner-data entity identifier: 1–128 printable ASCII characters without spaces. R1 identifiers (lower-case UUIDs
/// and derived keys) stay valid.
public struct EntityReference: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) throws {
        let bytes = Array(rawValue.utf8)
        guard !bytes.isEmpty, bytes.count <= 128, bytes.allSatisfy({ $0 >= 0x21 && $0 <= 0x7E }) else {
            throw ProtocolError(.invalidValue, at: "entity_id", "an entity identifier must be 1–128 printable ASCII")
        }
        self.rawValue = rawValue
    }

    /// A new random entity identifier in R1's form (a lower-case UUID), so frozen v1 consumers can read it.
    public static func random() -> EntityReference {
        try! EntityReference(UUID().uuidString.lowercased())
    }

    public var description: String { rawValue }

    public static func < (lhs: EntityReference, rhs: EntityReference) -> Bool {
        lhs.rawValue.utf8.lexicographicallyPrecedes(rhs.rawValue.utf8)
    }
}

/// The writer position of an operation: origin installation, writer incarnation and sequence (from 1). Within a
/// dataset one dot belongs to exactly one operation identity.
public struct Dot: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let origin: InstallationID
    public let incarnation: IncarnationID
    public let sequence: Int64

    public init(origin: InstallationID, incarnation: IncarnationID, sequence: Int64) throws {
        guard sequence >= 1, sequence <= CanonicalValue.maximumIntegerMagnitude else {
            throw ProtocolError(.invalidValue, at: "sequence", "a sequence starts at 1")
        }
        self.origin = origin
        self.incarnation = incarnation
        self.sequence = sequence
    }

    public var description: String { "\(origin.text)/\(incarnation.text)/\(sequence)" }

    public static func < (lhs: Dot, rhs: Dot) -> Bool {
        if lhs.origin != rhs.origin { return lhs.origin < rhs.origin }
        if lhs.incarnation != rhs.incarnation { return lhs.incarnation < rhs.incarnation }
        return lhs.sequence < rhs.sequence
    }
}

/// A Core change-log position within one recovery epoch. Positions only grow within an epoch.
public struct LogPosition: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let value: Int64

    public init(_ value: Int64) throws {
        guard value >= 0, value <= CanonicalValue.maximumIntegerMagnitude else {
            throw ProtocolError(.invalidValue, at: "position", "a position is a non-negative integer")
        }
        self.value = value
    }

    public static let origin = try! LogPosition(0)

    public var description: String { String(value) }

    public static func < (lhs: LogPosition, rhs: LogPosition) -> Bool { lhs.value < rhs.value }
}

/// A SHA-256 digest (32 bytes), written as unpadded base64url.
public struct Digest256: Hashable, Sendable, CustomStringConvertible {
    public let bytes: Data

    public init(bytes: Data) throws {
        guard bytes.count == 32 else { throw ProtocolError(.invalidValue, at: "digest", "a digest is 32 bytes") }
        self.bytes = Data(bytes)
    }

    public init(text: String) throws {
        do {
            bytes = try CanonicalBase64URL.decode(text, byteCount: 32)
        } catch {
            throw ProtocolError(.malformedBase64, at: "digest", "a digest is 43 base64url characters")
        }
    }

    /// The digest of a domain-separated body.
    public static func of(_ body: Data, purpose: SigningPurpose) -> Digest256 {
        try! Digest256(bytes: DomainSeparation.digest(purpose: purpose, body: body))
    }

    public var text: String { CanonicalBase64URL.encode(bytes) }

    public var description: String { text }

    /// Compares in time independent of where the digests differ.
    public func matches(_ other: Digest256) -> Bool {
        Digests.constantTimeEquals(bytes, other.bytes)
    }
}

/// A key identifier: the full lower-case hexadecimal SHA-256 fingerprint of the key's DER SubjectPublicKeyInfo.
public struct KeyID: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let hex: String

    public init(hex: String) throws {
        let bytes = Array(hex.utf8)
        guard bytes.count == 64, bytes.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }) else {
            throw ProtocolError(.invalidValue, at: "key_id", "a key identifier is 64 lower-case hexadecimal digits")
        }
        self.hex = hex
    }

    public init(_ key: P256PublicKey) {
        hex = key.fingerprintHex
    }

    public var description: String { hex }

    public static func < (lhs: KeyID, rhs: KeyID) -> Bool { lhs.hex < rhs.hex }
}
