// Field-by-field reading and building of canonical message objects. Readers refuse unknown and missing fields before
// any value is used (R2 plan §3.2: no unknown fields in signed versions).

import Foundation
import LisaCrypto

/// A message that has exactly one canonical JSON form.
public protocol CanonicalMessage: Sendable {
    /// The name used in refusal locations.
    static var messageName: String { get }
    init(canonical value: CanonicalValue) throws
    var canonical: CanonicalValue { get }
}

extension CanonicalMessage {
    /// The canonical bytes.
    public var canonicalBytes: Data { CanonicalJSON.encode(canonical) }

    /// Decodes canonical bytes within `limits` and then the message's fields. The decoded message must re-encode to
    /// exactly the input, so a value that the message would normalize (such as an unsorted list) is refused.
    public init(canonicalBytes: Data, limits: CanonicalJSONLimits) throws {
        let value: CanonicalValue
        do {
            value = try CanonicalJSON.decode(canonicalBytes, limits: limits)
        } catch let error as CanonicalJSONError {
            throw ProtocolError.from(error, at: Self.messageName)
        }
        try self.init(canonical: value)
        guard canonical == value else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "the bytes are not this message's canonical form")
        }
    }
}

/// Reads the fields of one object. Construction refuses unknown fields and absent required fields.
public struct FieldReader: Sendable {
    public let fields: [String: CanonicalValue]
    public let path: String

    public init(_ value: CanonicalValue, at path: String, required: Set<String>, optional: Set<String> = []) throws {
        guard case .object(let fields) = value else {
            throw ProtocolError(.wrongType, at: path, "expected an object")
        }
        for key in fields.keys.sorted(by: CanonicalJSON.precedes)
        where !required.contains(key) && !optional.contains(key) {
            throw ProtocolError(.unknownField, at: "\(path).\(key)", "the field is not part of this message version")
        }
        for key in required.sorted(by: CanonicalJSON.precedes) where fields[key] == nil {
            throw ProtocolError(.missingField, at: "\(path).\(key)", "a required field is absent")
        }
        self.fields = fields
        self.path = path
    }

    public func has(_ key: String) -> Bool { fields[key] != nil }

    func location(_ key: String) -> String { "\(path).\(key)" }

    public func value(_ key: String) throws -> CanonicalValue {
        guard let value = fields[key] else {
            throw ProtocolError(.missingField, at: location(key), "a required field is absent")
        }
        return value
    }

    public func string(_ key: String, maximumBytes: Int, allowEmpty: Bool = false) throws -> String {
        guard case .string(let text) = try value(key) else {
            throw ProtocolError(.wrongType, at: location(key), "expected a string")
        }
        let count = text.utf8.count
        guard count <= maximumBytes else {
            throw ProtocolError(.limitExceeded, at: location(key), "longer than \(maximumBytes) bytes")
        }
        guard allowEmpty || count > 0 else { throw ProtocolError(.invalidValue, at: location(key), "empty string") }
        return text
    }

    public func optionalString(_ key: String, maximumBytes: Int, allowEmpty: Bool = false) throws -> String? {
        has(key) ? try string(key, maximumBytes: maximumBytes, allowEmpty: allowEmpty) : nil
    }

    public func integer(_ key: String, in range: ClosedRange<Int64>) throws -> Int64 {
        guard case .integer(let number) = try value(key) else {
            throw ProtocolError(.wrongType, at: location(key), "expected an integer")
        }
        guard range.contains(number) else {
            throw ProtocolError(.invalidValue, at: location(key), "outside \(range.lowerBound)...\(range.upperBound)")
        }
        return number
    }

    public func optionalInteger(_ key: String, in range: ClosedRange<Int64>) throws -> Int64? {
        has(key) ? try integer(key, in: range) : nil
    }

    public func boolean(_ key: String) throws -> Bool {
        guard case .boolean(let flag) = try value(key) else {
            throw ProtocolError(.wrongType, at: location(key), "expected a boolean")
        }
        return flag
    }

    /// Unpadded base64url bytes of exactly `count` bytes.
    public func bytes(_ key: String, count: Int) throws -> Data {
        let text = try string(key, maximumBytes: (count * 4 + 2) / 3)
        do {
            return try CanonicalBase64URL.decode(text, byteCount: count)
        } catch {
            throw ProtocolError(.malformedBase64, at: location(key), "expected \(count) bytes of base64url")
        }
    }

    /// Unpadded base64url bytes of 1 to `maximumCount` bytes.
    public func bytes(_ key: String, maximumCount: Int) throws -> Data {
        let text = try string(key, maximumBytes: (maximumCount * 4 + 2) / 3)
        do {
            return try CanonicalBase64URL.decode(text)
        } catch {
            throw ProtocolError(.malformedBase64, at: location(key), "expected base64url")
        }
    }

    public func object(_ key: String) throws -> CanonicalValue {
        let value = try value(key)
        guard case .object = value else { throw ProtocolError(.wrongType, at: location(key), "expected an object") }
        return value
    }

    public func array(_ key: String, maximumCount: Int, allowEmpty: Bool = true) throws -> [CanonicalValue] {
        guard case .array(let elements) = try value(key) else {
            throw ProtocolError(.wrongType, at: location(key), "expected an array")
        }
        guard elements.count <= maximumCount else {
            throw ProtocolError(.limitExceeded, at: location(key), "more than \(maximumCount) elements")
        }
        guard allowEmpty || !elements.isEmpty else {
            throw ProtocolError(.invalidValue, at: location(key), "the array is empty")
        }
        return elements
    }

    public func enumeration<Value: RawRepresentable>(_ key: String, as type: Value.Type) throws -> Value
    where Value.RawValue == String {
        let text = try string(key, maximumBytes: 64)
        guard let value = Value(rawValue: text) else {
            throw ProtocolError(.invalidValue, at: location(key), "\"\(text)\" is not an accepted value")
        }
        return value
    }

    public func id<Kind>(_ key: String, as type: SyncID<Kind>.Type) throws -> SyncID<Kind> {
        let text = try string(key, maximumBytes: 22)
        do {
            return try SyncID(text: text)
        } catch {
            throw ProtocolError(.malformedBase64, at: location(key), "expected a 128-bit identifier")
        }
    }

    public func optionalID<Kind>(_ key: String, as type: SyncID<Kind>.Type) throws -> SyncID<Kind>? {
        has(key) ? try id(key, as: type) : nil
    }

    public func digest(_ key: String) throws -> Digest256 {
        try Digest256(bytes: bytes(key, count: 32))
    }

    public func optionalDigest(_ key: String) throws -> Digest256? {
        has(key) ? try digest(key) : nil
    }

    public func keyID(_ key: String) throws -> KeyID {
        let text = try string(key, maximumBytes: 64)
        do {
            return try KeyID(hex: text)
        } catch {
            throw ProtocolError(.invalidValue, at: location(key), "expected a 64-digit lower-case hex key identifier")
        }
    }

    public func publicKey(_ key: String) throws -> P256PublicKey {
        let der = try bytes(key, maximumCount: 128)
        do {
            return try P256PublicKey(spkiDER: der)
        } catch {
            throw ProtocolError(.invalidKey, at: location(key), "\(error)")
        }
    }

    public func optionalPublicKey(_ key: String) throws -> P256PublicKey? {
        has(key) ? try publicKey(key) : nil
    }

    public func position(_ key: String) throws -> LogPosition {
        try LogPosition(integer(key, in: 0...CanonicalValue.maximumIntegerMagnitude))
    }

    public func optionalPosition(_ key: String) throws -> LogPosition? {
        has(key) ? try position(key) : nil
    }

    /// UTC milliseconds since 1970.
    public func instant(_ key: String) throws -> Int64 {
        try integer(key, in: 0...CanonicalValue.maximumIntegerMagnitude)
    }

    public func optionalInstant(_ key: String) throws -> Int64? {
        has(key) ? try instant(key) : nil
    }

    public func entity(_ key: String) throws -> EntityReference {
        let text = try string(key, maximumBytes: 128)
        return try EntityReference(text)
    }

    /// A strictly increasing array of strings (no duplicates), each from `allowed` when given.
    public func sortedStrings(_ key: String, maximumCount: Int, maximumBytes: Int, allowed: Set<String>? = nil) throws
        -> [String]
    {
        let elements = try array(key, maximumCount: maximumCount)
        var result = [String]()
        for element in elements {
            guard case .string(let text) = element, !text.isEmpty, text.utf8.count <= maximumBytes else {
                throw ProtocolError(.invalidValue, at: location(key), "expected non-empty strings")
            }
            if let allowed, !allowed.contains(text) {
                throw ProtocolError(.invalidValue, at: location(key), "\"\(text)\" is not an accepted value")
            }
            if let last = result.last, !last.utf8.lexicographicallyPrecedes(text.utf8) {
                throw ProtocolError(.invalidValue, at: location(key), "values must be sorted bytewise without repeats")
            }
            result.append(text)
        }
        return result
    }
}

extension CanonicalValue {
    /// Unpadded base64url text of `data`.
    public static func bytes(_ data: Data) -> CanonicalValue { .string(CanonicalBase64URL.encode(data)) }

    public static func id<Kind>(_ identifier: SyncID<Kind>) -> CanonicalValue { .string(identifier.text) }

    public static func digest(_ digest: Digest256) -> CanonicalValue { .string(digest.text) }

    public static func key(_ key: P256PublicKey) -> CanonicalValue { .bytes(key.spkiDER) }

    public static func keyID(_ identifier: KeyID) -> CanonicalValue { .string(identifier.hex) }

    public static func position(_ position: LogPosition) -> CanonicalValue { .integer(position.value) }

    public static func strings(_ values: [String]) -> CanonicalValue { .array(values.map { .string($0) }) }
}

/// Builds an object, leaving out absent optional fields.
public struct FieldBuilder: Sendable {
    public private(set) var fields: [String: CanonicalValue] = [:]

    public init() {}

    public mutating func set(_ key: String, _ value: CanonicalValue) {
        fields[key] = value
    }

    public mutating func setIfPresent(_ key: String, _ value: CanonicalValue?) {
        if let value { fields[key] = value }
    }

    public var object: CanonicalValue { .object(fields) }
}
