// Declarative payload schemas: typed fields, bounds and cross-field rules, checked before any payload is used.

import Foundation
import LisaTime

/// The type of one payload field.
public indirect enum PayloadFieldType: Sendable {
    /// UTF-8 text of at most `maximumBytes` bytes, exact (never normalized).
    case text(maximumBytes: Int, allowEmpty: Bool)
    case integer(ClosedRange<Int64>)
    /// `true` only. Used for explicit clear markers, so absence and `false` cannot be confused.
    case marker
    case boolean
    case choice(Set<String>)
    case entity
    case operation
    case digest
    /// UTC milliseconds since 1970.
    case instant
    /// An ISO calendar date, `YYYY-MM-DD`.
    case localDate
    /// An IANA time-zone identifier known to this system.
    case zone
    /// `{"date": "YYYY-MM-DD"}` or `{"at_ms": …}` with an optional `"zone"`.
    case deadline
    /// A tagged preference value (`PreferenceWireValue`).
    case preferenceValue
    case list(PayloadFieldType, maximumItems: Int, allowEmpty: Bool)
    case record(PayloadSchema)
}

/// A rule spanning several optional fields.
public enum PayloadConstraint: Sendable {
    case atLeastOne([String])
    case exactlyOne([String])
    /// `end` must be after `start` (both instants) within one record.
    case ordered(start: String, end: String)
    /// When `field` is present, `excluded` must be absent.
    case excludes(field: String, excluded: String)
}

/// The fields of one payload or nested record.
public struct PayloadSchema: Sendable {
    public let required: [String: PayloadFieldType]
    public let optional: [String: PayloadFieldType]
    public let constraints: [PayloadConstraint]

    public init(
        required: [String: PayloadFieldType] = [:], optional: [String: PayloadFieldType] = [:],
        constraints: [PayloadConstraint] = []
    ) {
        self.required = required
        self.optional = optional
        self.constraints = constraints
    }

    /// An empty payload: `{}`.
    public static let empty = PayloadSchema()

    /// Validates `value` against this schema.
    public func validate(_ value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(value, at: path, required: Set(required.keys), optional: Set(optional.keys))
        for (key, type) in required.sorted(by: { CanonicalJSON.precedes($0.key, $1.key) }) {
            try Self.validate(reader.value(key), as: type, at: "\(path).\(key)")
        }
        for (key, type) in optional.sorted(by: { CanonicalJSON.precedes($0.key, $1.key) }) where reader.has(key) {
            try Self.validate(reader.value(key), as: type, at: "\(path).\(key)")
        }
        for constraint in constraints {
            try check(constraint, reader: reader, at: path)
        }
    }

    private func check(_ constraint: PayloadConstraint, reader: FieldReader, at path: String) throws {
        switch constraint {
        case .atLeastOne(let fields):
            guard fields.contains(where: reader.has) else {
                throw ProtocolError(.missingField, at: path, "needs at least one of \(fields.joined(separator: ", "))")
            }
        case .exactlyOne(let fields):
            guard fields.filter(reader.has).count == 1 else {
                throw ProtocolError(.invalidValue, at: path, "needs exactly one of \(fields.joined(separator: ", "))")
            }
        case .ordered(let start, let end):
            if reader.has(start), reader.has(end) {
                let first = try reader.instant(start)
                let last = try reader.instant(end)
                guard last > first else {
                    throw ProtocolError(.invalidValue, at: "\(path).\(end)", "must be after \(start)")
                }
            }
        case .excludes(let field, let excluded):
            if reader.has(field), reader.has(excluded) {
                throw ProtocolError(.invalidValue, at: path, "\(field) and \(excluded) cannot be combined")
            }
        }
    }

    static func validate(_ value: CanonicalValue, as type: PayloadFieldType, at path: String) throws {
        switch type {
        case .text(let maximumBytes, let allowEmpty):
            guard case .string(let text) = value else { throw ProtocolError(.wrongType, at: path, "expected text") }
            guard text.utf8.count <= maximumBytes else {
                throw ProtocolError(.limitExceeded, at: path, "longer than \(maximumBytes) bytes")
            }
            guard allowEmpty || !text.isEmpty else { throw ProtocolError(.invalidValue, at: path, "empty text") }
        case .integer(let range):
            guard case .integer(let number) = value else {
                throw ProtocolError(.wrongType, at: path, "expected an integer")
            }
            guard range.contains(number) else {
                throw ProtocolError(.invalidValue, at: path, "outside \(range.lowerBound)...\(range.upperBound)")
            }
        case .marker:
            guard value == .boolean(true) else { throw ProtocolError(.invalidValue, at: path, "a marker is true") }
        case .boolean:
            guard case .boolean = value else { throw ProtocolError(.wrongType, at: path, "expected a boolean") }
        case .choice(let choices):
            guard case .string(let text) = value else { throw ProtocolError(.wrongType, at: path, "expected text") }
            guard choices.contains(text) else {
                throw ProtocolError(.invalidValue, at: path, "\"\(text)\" is not an accepted value")
            }
        case .entity:
            guard case .string(let text) = value else { throw ProtocolError(.wrongType, at: path, "expected an id") }
            _ = try EntityReference(text)
        case .operation:
            guard case .string(let text) = value else { throw ProtocolError(.wrongType, at: path, "expected an id") }
            _ = try OperationID(text: text)
        case .digest:
            guard case .string(let text) = value else { throw ProtocolError(.wrongType, at: path, "expected a digest") }
            _ = try Digest256(text: text)
        case .instant:
            guard case .integer(let number) = value, number >= 0 else {
                throw ProtocolError(.invalidValue, at: path, "expected UTC milliseconds")
            }
        case .localDate:
            guard case .string(let text) = value, let date = LocalDate(iso: text), date.description == text else {
                throw ProtocolError(.invalidValue, at: path, "expected a YYYY-MM-DD date")
            }
        case .zone:
            guard case .string(let text) = value, TimeZoneID(text) != nil else {
                throw ProtocolError(.invalidValue, at: path, "expected a known IANA time zone")
            }
        case .deadline:
            try DeadlineWire.validate(value, at: path)
        case .preferenceValue:
            _ = try PreferenceWireValue(canonical: value, at: path)
        case .list(let element, let maximumItems, let allowEmpty):
            guard case .array(let elements) = value else {
                throw ProtocolError(.wrongType, at: path, "expected a list")
            }
            guard elements.count <= maximumItems else {
                throw ProtocolError(.limitExceeded, at: path, "more than \(maximumItems) items")
            }
            guard allowEmpty || !elements.isEmpty else { throw ProtocolError(.invalidValue, at: path, "empty list") }
            for (index, item) in elements.enumerated() {
                try validate(item, as: element, at: "\(path)[\(index)]")
            }
        case .record(let schema):
            try schema.validate(value, at: path)
        }
    }
}

/// Deadlines keep date-only and timed meanings distinct on the wire.
public enum DeadlineWire {
    public static func validate(_ value: CanonicalValue, at path: String) throws {
        guard case .object(let fields) = value else { throw ProtocolError(.wrongType, at: path, "expected a deadline") }
        if fields["date"] != nil {
            try PayloadSchema(required: ["date": .localDate]).validate(value, at: path)
        } else {
            try PayloadSchema(required: ["at_ms": .instant], optional: ["zone": .zone]).validate(value, at: path)
        }
    }
}

/// A preference value on the signed wire. Numbers travel as the exact IEEE 754 binary64 bit pattern in lower-case
/// hexadecimal, tagged `f64:`, so no decimal conversion can change them; only finite values are accepted.
public enum PreferenceWireValue: Hashable, Sendable {
    case text(String)
    case number(Double)
    case flag(Bool)
    case list([String])

    public static let maximumTextBytes = 4096
    public static let maximumListItems = 64

    public init(canonical value: CanonicalValue, at path: String = "value") throws {
        let reader = try FieldReader(value, at: path, required: [], optional: ["flag", "list", "number", "text"])
        guard reader.fields.count == 1, let key = reader.fields.keys.first else {
            throw ProtocolError(.invalidValue, at: path, "a preference value has exactly one tag")
        }
        switch key {
        case "text":
            self = .text(try reader.string("text", maximumBytes: Self.maximumTextBytes, allowEmpty: true))
        case "flag":
            self = .flag(try reader.boolean("flag"))
        case "list":
            let elements = try reader.array("list", maximumCount: Self.maximumListItems)
            self = .list(
                try elements.enumerated().map { index, element in
                    guard case .string(let text) = element, text.utf8.count <= 256 else {
                        throw ProtocolError(
                            .invalidValue, at: "\(path).list[\(index)]", "expected text up to 256 bytes")
                    }
                    return text
                })
        default:
            let text = try reader.string("number", maximumBytes: 20)
            self = .number(try Self.decodeNumber(text, at: "\(path).number"))
        }
    }

    public var canonical: CanonicalValue {
        switch self {
        case .text(let text): .object(["text": .string(text)])
        case .number(let number): .object(["number": .string(Self.encodeNumber(number))])
        case .flag(let flag): .object(["flag": .boolean(flag)])
        case .list(let items): .object(["list": .strings(items)])
        }
    }

    /// `f64:` and 16 lower-case hexadecimal digits of the bit pattern. Callers must pass a finite value.
    public static func encodeNumber(_ number: Double) -> String {
        precondition(number.isFinite, "preference numbers are finite")
        let hex = String(number.bitPattern, radix: 16)
        return "f64:" + String(repeating: "0", count: 16 - hex.count) + hex
    }

    static func decodeNumber(_ text: String, at path: String) throws -> Double {
        let digits = text.dropFirst(4)
        guard text.hasPrefix("f64:"), digits.count == 16,
            digits.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }),
            let bits = UInt64(digits, radix: 16)
        else { throw ProtocolError(.invalidValue, at: path, "expected f64: and 16 lower-case hex digits") }
        let number = Double(bitPattern: bits)
        guard number.isFinite else { throw ProtocolError(.invalidValue, at: path, "the number is not finite") }
        return number
    }
}
