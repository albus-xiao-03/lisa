// Domain-separated signing inputs and digests: purpose/version prefix, zero delimiter, length-delimited body
// (R2 plan §3.2).

import Foundation

/// Why a purpose label was refused.
public enum DomainSeparationError: Error, Hashable, Sendable, CustomStringConvertible {
    case invalidPurpose(String)

    public var description: String {
        switch self {
        case .invalidPurpose(let purpose): "\"\(purpose)\" is not a valid purpose label (lisa-<name>-v<version>)"
        }
    }
}

/// A purpose label such as `lisa-operation-v1`, unique to one kind of signed or hashed object and its version.
///
/// A label is ASCII `lisa-`, then lower-case letters, digits and single hyphens, then `-v` and a decimal version
/// without leading zeros. Distinct labels keep a signature or digest made for one purpose from being accepted for
/// another.
public struct SigningPurpose: Hashable, Sendable, CustomStringConvertible {
    public let label: String

    public init(_ label: String) throws {
        guard Self.isValid(label) else { throw DomainSeparationError.invalidPurpose(label) }
        self.label = label
    }

    /// For labels fixed in source; a wrong label is a programming error.
    public init(fixed label: StaticString) {
        let text = label.description
        precondition(Self.isValid(text), "invalid purpose label \(text)")
        self.label = text
    }

    /// Checks the label's bytes: the version marker is the last `-v` after the `lisa-` prefix.
    static func isValid(_ label: String) -> Bool {
        let bytes = Array(label.utf8)
        let prefix = Array("lisa-".utf8)
        let hyphen: UInt8 = 0x2D
        guard bytes.count <= 64, bytes.starts(with: prefix) else { return false }
        let rest = bytes[prefix.count...]
        guard let marker = rest.indices.dropLast().last(where: { rest[$0] == hyphen && rest[$0 + 1] == 0x76 }),
            marker > rest.startIndex
        else { return false }
        let name = rest[..<marker]
        let version = rest[(marker + 2)...]
        guard name.first != hyphen, name.last != hyphen,
            !zip(name, name.dropFirst()).contains(where: { $0 == hyphen && $1 == hyphen }),
            name.allSatisfy({ ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == hyphen }),
            !version.isEmpty, version.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
            version.count == 1 || version.first != 0x30
        else { return false }
        return true
    }

    public var description: String { label }
}

/// Builds the exact bytes that Lisa signs or hashes for a purpose.
public enum DomainSeparation {
    /// ASCII purpose label, one zero byte, the body length as an unsigned 64-bit big-endian integer, then the body.
    public static func message(purpose: SigningPurpose, body: Data) -> Data {
        var result = Data(purpose.label.utf8)
        result.append(0)
        let length = UInt64(body.count)
        for shift in stride(from: 56, through: 0, by: -8) {
            result.append(UInt8(truncatingIfNeeded: length >> UInt64(shift)))
        }
        result.append(body)
        return result
    }

    /// SHA-256 of the domain-separated message.
    public static func digest(purpose: SigningPurpose, body: Data) -> Data {
        Digests.sha256(message(purpose: purpose, body: body))
    }

    /// Signs the domain-separated message.
    public static func sign(
        purpose: SigningPurpose, body: Data, with key: some P256SigningKeyHandle
    ) async throws -> P256Signature {
        try await key.sign(message(purpose: purpose, body: body))
    }

    /// Verifies a signature over the domain-separated message.
    public static func verify(
        _ signature: P256Signature, purpose: SigningPurpose, body: Data, key: P256PublicKey
    ) -> Bool {
        P256Verification.isValid(signature, of: message(purpose: purpose, body: body), by: key)
    }
}

/// The enrollment token hash the plan fixes byte for byte: SHA-256 of ASCII `lisa-enroll-token-v1`, one zero byte,
/// then the 32 token bytes (R2 plan §4.2). Core stores only this hash.
public enum EnrollmentTokenHash {
    public static let label = "lisa-enroll-token-v1"

    public static func digest(token: Data) -> Data {
        var input = Data(label.utf8)
        input.append(0)
        input.append(token)
        return Digests.sha256(input)
    }

    /// Compares a presented token with a stored hash in time that does not depend on where they differ.
    public static func matches(token: Data, storedHash: Data) -> Bool {
        Digests.constantTimeEquals(digest(token: token), storedHash)
    }
}
