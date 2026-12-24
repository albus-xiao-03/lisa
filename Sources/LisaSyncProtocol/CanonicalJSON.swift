// Canonical UTF-8 JSON for signed and hashed R2 messages (R2 plan §3.2).
//
// One value has exactly one encoding:
// - no whitespace outside strings;
// - object keys are ASCII field names (lower-case letter, then lower-case letters, digits or underscores), sorted
//   bytewise, without duplicates;
// - strings are exact UTF-8, never normalized; only `"` and `\` and control characters are escaped, using the short
//   forms \b \t \n \f \r where they exist and \u00xx (lower-case hex) otherwise;
// - integers are decimal without leading zeros, sign for zero, fraction or exponent, within ±(2^53 − 1);
// - there are no floats and no null: an absent optional field is omitted.
// The decoder refuses every other spelling before building anything larger than the input, then re-encodes the value
// and requires the same bytes.

import Foundation

/// A canonical JSON value.
public enum CanonicalValue: Hashable, Sendable {
    case object([String: CanonicalValue])
    case array([CanonicalValue])
    case string(String)
    case integer(Int64)
    case boolean(Bool)

    /// The largest magnitude an integer may have: 2^53 − 1, exactly representable everywhere JSON is read.
    public static let maximumIntegerMagnitude: Int64 = 9_007_199_254_740_991

    // Strings compare by their exact UTF-8 bytes. Swift's String equality uses canonical equivalence, which would make
    // two different signed byte strings equal.
    public static func == (lhs: CanonicalValue, rhs: CanonicalValue) -> Bool {
        switch (lhs, rhs) {
        case (.object(let left), .object(let right)): left == right
        case (.array(let left), .array(let right)): left == right
        case (.string(let left), .string(let right)): left.utf8.elementsEqual(right.utf8)
        case (.integer(let left), .integer(let right)): left == right
        case (.boolean(let left), .boolean(let right)): left == right
        default: false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .object(let fields):
            hasher.combine(0)
            for key in fields.keys.sorted(by: CanonicalJSON.precedes) {
                hasher.combine(key)
                hasher.combine(fields[key])
            }
        case .array(let elements):
            hasher.combine(1)
            hasher.combine(elements)
        case .string(let text):
            hasher.combine(2)
            hasher.combine(Array(text.utf8))
        case .integer(let value):
            hasher.combine(3)
            hasher.combine(value)
        case .boolean(let value):
            hasher.combine(4)
            hasher.combine(value)
        }
    }
}

/// Bounds applied while decoding, before allocation grows with the input.
public struct CanonicalJSONLimits: Hashable, Sendable {
    public var maximumBytes: Int
    public var maximumDepth: Int
    public var maximumStringBytes: Int
    public var maximumArrayElements: Int
    public var maximumObjectFields: Int

    public init(
        maximumBytes: Int, maximumDepth: Int = 32, maximumStringBytes: Int? = nil, maximumArrayElements: Int = 4096,
        maximumObjectFields: Int = 128
    ) {
        self.maximumBytes = maximumBytes
        self.maximumDepth = maximumDepth
        self.maximumStringBytes = maximumStringBytes ?? maximumBytes
        self.maximumArrayElements = maximumArrayElements
        self.maximumObjectFields = maximumObjectFields
    }
}

/// Why bytes are not canonical JSON within the limits.
public enum CanonicalJSONError: Error, Hashable, Sendable, CustomStringConvertible {
    case tooLarge(bytes: Int, limit: Int)
    case truncated
    case unexpectedByte(offset: Int)
    case whitespace(offset: Int)
    case byteOrderMark
    case depthExceeded(limit: Int)
    case invalidUTF8(offset: Int)
    case controlCharacter(offset: Int)
    case nonCanonicalEscape(offset: Int)
    case stringTooLong(offset: Int, limit: Int)
    case floatNotAllowed(offset: Int)
    case nonCanonicalInteger(offset: Int)
    case integerOutOfRange(offset: Int)
    case nullNotAllowed(offset: Int)
    case invalidKey(offset: Int)
    case duplicateKey(String)
    case keyOrder(String)
    case tooManyElements(offset: Int, limit: Int)
    case tooManyFields(offset: Int, limit: Int)
    case trailingBytes(offset: Int)
    case roundTripMismatch

    public var description: String {
        switch self {
        case .tooLarge(let bytes, let limit): "\(bytes) bytes exceed the limit of \(limit)"
        case .truncated: "the JSON ends before the value is complete"
        case .unexpectedByte(let offset): "unexpected byte at offset \(offset)"
        case .whitespace(let offset): "whitespace outside a string at offset \(offset)"
        case .byteOrderMark: "a byte order mark is not allowed"
        case .depthExceeded(let limit): "nesting deeper than \(limit)"
        case .invalidUTF8(let offset): "invalid UTF-8 at offset \(offset)"
        case .controlCharacter(let offset): "unescaped control character at offset \(offset)"
        case .nonCanonicalEscape(let offset): "non-canonical escape at offset \(offset)"
        case .stringTooLong(let offset, let limit): "string at offset \(offset) is longer than \(limit) bytes"
        case .floatNotAllowed(let offset): "a fraction or exponent at offset \(offset); only integers are allowed"
        case .nonCanonicalInteger(let offset): "non-canonical integer at offset \(offset)"
        case .integerOutOfRange(let offset): "integer at offset \(offset) is outside ±(2^53 − 1)"
        case .nullNotAllowed(let offset): "null at offset \(offset); omit absent fields instead"
        case .invalidKey(let offset): "object key at offset \(offset) is not a lower-case ASCII field name"
        case .duplicateKey(let key): "duplicate key \"\(key)\""
        case .keyOrder(let key): "key \"\(key)\" is out of bytewise order"
        case .tooManyElements(let offset, let limit): "array at offset \(offset) has more than \(limit) elements"
        case .tooManyFields(let offset, let limit): "object at offset \(offset) has more than \(limit) fields"
        case .trailingBytes(let offset): "bytes after the value at offset \(offset)"
        case .roundTripMismatch: "the value does not re-encode to the same bytes"
        }
    }
}

/// Encoding and strict decoding of canonical JSON.
public enum CanonicalJSON {
    /// The canonical bytes of `value`. Keys and integers built in code must already be valid; an invalid one is a
    /// programming error.
    public static func encode(_ value: CanonicalValue) -> Data {
        var output = [UInt8]()
        append(value, to: &output)
        return Data(output)
    }

    /// Decodes canonical bytes within `limits`, refusing any other spelling.
    public static func decode(_ data: Data, limits: CanonicalJSONLimits) throws -> CanonicalValue {
        guard data.count <= limits.maximumBytes else {
            throw CanonicalJSONError.tooLarge(bytes: data.count, limit: limits.maximumBytes)
        }
        let bytes = [UInt8](data)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { throw CanonicalJSONError.byteOrderMark }
        var parser = Parser(bytes: bytes, limits: limits)
        let value = try parser.parseValue(depth: 0)
        guard parser.index == bytes.count else { throw CanonicalJSONError.trailingBytes(offset: parser.index) }
        // Defense in depth: the parser accepts only canonical spellings, so this always holds for accepted input.
        guard encode(value) == data else { throw CanonicalJSONError.roundTripMismatch }
        return value
    }

    /// Whether `key` is a valid field name: 1–64 bytes, a lower-case ASCII letter, then letters, digits or `_`.
    public static func isValidKey(_ key: String) -> Bool {
        let bytes = Array(key.utf8)
        guard let first = bytes.first, bytes.count <= 64, first >= 0x61, first <= 0x7A else { return false }
        return bytes.allSatisfy { ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x5F }
    }

    /// Bytewise order of field names.
    static func precedes(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.lexicographicallyPrecedes(rhs.utf8)
    }

    private static func append(_ value: CanonicalValue, to output: inout [UInt8]) {
        switch value {
        case .object(let fields):
            output.append(0x7B)
            var first = true
            for key in fields.keys.sorted(by: precedes) {
                precondition(isValidKey(key), "invalid canonical JSON key \(key)")
                if !first { output.append(0x2C) }
                first = false
                appendString(key, to: &output)
                output.append(0x3A)
                append(fields[key]!, to: &output)
            }
            output.append(0x7D)
        case .array(let elements):
            output.append(0x5B)
            for (index, element) in elements.enumerated() {
                if index > 0 { output.append(0x2C) }
                append(element, to: &output)
            }
            output.append(0x5D)
        case .string(let text):
            appendString(text, to: &output)
        case .integer(let number):
            precondition(
                number >= -CanonicalValue.maximumIntegerMagnitude && number <= CanonicalValue.maximumIntegerMagnitude,
                "canonical JSON integer out of range")
            output.append(contentsOf: Array(String(number).utf8))
        case .boolean(let flag):
            output.append(contentsOf: Array((flag ? "true" : "false").utf8))
        }
    }

    private static let hexDigits = Array("0123456789abcdef".utf8)

    private static func appendString(_ text: String, to output: inout [UInt8]) {
        output.append(0x22)
        for byte in text.utf8 {
            switch byte {
            case 0x22: output.append(contentsOf: [0x5C, 0x22])
            case 0x5C: output.append(contentsOf: [0x5C, 0x5C])
            case 0x08: output.append(contentsOf: [0x5C, 0x62])
            case 0x09: output.append(contentsOf: [0x5C, 0x74])
            case 0x0A: output.append(contentsOf: [0x5C, 0x6E])
            case 0x0C: output.append(contentsOf: [0x5C, 0x66])
            case 0x0D: output.append(contentsOf: [0x5C, 0x72])
            case 0x00..<0x20:
                output.append(contentsOf: [
                    0x5C, 0x75, 0x30, 0x30, hexDigits[Int(byte >> 4)], hexDigits[Int(byte & 0x0F)],
                ])
            default: output.append(byte)
            }
        }
        output.append(0x22)
    }

    private struct Parser {
        let bytes: [UInt8]
        let limits: CanonicalJSONLimits
        var index = 0

        init(bytes: [UInt8], limits: CanonicalJSONLimits) {
            self.bytes = bytes
            self.limits = limits
        }

        mutating func parseValue(depth: Int) throws -> CanonicalValue {
            guard index < bytes.count else { throw CanonicalJSONError.truncated }
            switch bytes[index] {
            case 0x7B: return try parseObject(depth: depth + 1)
            case 0x5B: return try parseArray(depth: depth + 1)
            case 0x22: return .string(try parseString())
            case 0x2D, 0x30...0x39: return .integer(try parseInteger())
            case 0x74: return .boolean(try parseLiteral("true", value: true))
            case 0x66: return .boolean(try parseLiteral("false", value: false))
            case 0x6E:
                throw CanonicalJSONError.nullNotAllowed(offset: index)
            case 0x20, 0x09, 0x0A, 0x0D:
                throw CanonicalJSONError.whitespace(offset: index)
            default:
                throw CanonicalJSONError.unexpectedByte(offset: index)
            }
        }

        mutating func parseObject(depth: Int) throws -> CanonicalValue {
            guard depth <= limits.maximumDepth else {
                throw CanonicalJSONError.depthExceeded(limit: limits.maximumDepth)
            }
            let start = index
            index += 1
            var fields = [String: CanonicalValue]()
            var previous: String?
            if try peek() == 0x7D {
                index += 1
                return .object(fields)
            }
            while true {
                guard try peek() == 0x22 else { throw try unexpected() }
                let keyOffset = index
                let key = try parseString()
                guard CanonicalJSON.isValidKey(key) else { throw CanonicalJSONError.invalidKey(offset: keyOffset) }
                if let previous {
                    if previous == key { throw CanonicalJSONError.duplicateKey(key) }
                    if !CanonicalJSON.precedes(previous, key) { throw CanonicalJSONError.keyOrder(key) }
                }
                guard fields.count < limits.maximumObjectFields else {
                    throw CanonicalJSONError.tooManyFields(offset: start, limit: limits.maximumObjectFields)
                }
                try expect(0x3A)
                fields[key] = try parseValue(depth: depth)
                previous = key
                switch try peek() {
                case 0x2C: index += 1
                case 0x7D:
                    index += 1
                    return .object(fields)
                default: throw try unexpected()
                }
            }
        }

        mutating func parseArray(depth: Int) throws -> CanonicalValue {
            guard depth <= limits.maximumDepth else {
                throw CanonicalJSONError.depthExceeded(limit: limits.maximumDepth)
            }
            let start = index
            index += 1
            var elements = [CanonicalValue]()
            if try peek() == 0x5D {
                index += 1
                return .array(elements)
            }
            while true {
                guard elements.count < limits.maximumArrayElements else {
                    throw CanonicalJSONError.tooManyElements(offset: start, limit: limits.maximumArrayElements)
                }
                elements.append(try parseValue(depth: depth))
                switch try peek() {
                case 0x2C: index += 1
                case 0x5D:
                    index += 1
                    return .array(elements)
                default: throw try unexpected()
                }
            }
        }

        mutating func parseString() throws -> String {
            let start = index
            index += 1
            var output = [UInt8]()
            while true {
                guard index < bytes.count else { throw CanonicalJSONError.truncated }
                let byte = bytes[index]
                switch byte {
                case 0x22:
                    index += 1
                    // Every byte was validated as UTF-8 above, so decoding repairs nothing.
                    return String(decoding: output, as: UTF8.self)
                case 0x5C:
                    output.append(try parseEscape())
                case 0x00..<0x20:
                    throw CanonicalJSONError.controlCharacter(offset: index)
                case 0x20..<0x80:
                    output.append(byte)
                    index += 1
                default:
                    try appendMultibyte(to: &output)
                }
                guard output.count <= limits.maximumStringBytes else {
                    throw CanonicalJSONError.stringTooLong(offset: start, limit: limits.maximumStringBytes)
                }
            }
        }

        /// Accepts only the canonical escapes and returns the byte they stand for.
        mutating func parseEscape() throws -> UInt8 {
            let offset = index
            guard index + 1 < bytes.count else { throw CanonicalJSONError.truncated }
            let marker = bytes[index + 1]
            index += 2
            switch marker {
            case 0x22: return 0x22
            case 0x5C: return 0x5C
            case 0x62: return 0x08
            case 0x74: return 0x09
            case 0x6E: return 0x0A
            case 0x66: return 0x0C
            case 0x72: return 0x0D
            case 0x75:
                guard index + 4 <= bytes.count else { throw CanonicalJSONError.truncated }
                let digits = Array(bytes[index..<index + 4])
                index += 4
                // Only \u00xx for a control character without a short form, in lower-case hex.
                guard digits[0] == 0x30, digits[1] == 0x30, let high = lowerHex(digits[2]),
                    let low = lowerHex(digits[3])
                else { throw CanonicalJSONError.nonCanonicalEscape(offset: offset) }
                let value = high << 4 | low
                guard value < 0x20, ![0x08, 0x09, 0x0A, 0x0C, 0x0D].contains(value) else {
                    throw CanonicalJSONError.nonCanonicalEscape(offset: offset)
                }
                return value
            default:
                throw CanonicalJSONError.nonCanonicalEscape(offset: offset)
            }
        }

        func lowerHex(_ byte: UInt8) -> UInt8? {
            switch byte {
            case 0x30...0x39: byte - 0x30
            case 0x61...0x66: byte - 0x61 + 10
            default: nil
            }
        }

        /// Validates one multi-byte UTF-8 sequence (no overlong forms, surrogates or values above U+10FFFF).
        mutating func appendMultibyte(to output: inout [UInt8]) throws {
            let offset = index
            let lead = bytes[index]
            let count: Int
            var lower: UInt8 = 0x80
            var upper: UInt8 = 0xBF
            switch lead {
            case 0xC2...0xDF: count = 1
            case 0xE0:
                count = 2
                lower = 0xA0
            case 0xE1...0xEC, 0xEE...0xEF: count = 2
            case 0xED:
                count = 2
                upper = 0x9F
            case 0xF0:
                count = 3
                lower = 0x90
            case 0xF1...0xF3: count = 3
            case 0xF4:
                count = 3
                upper = 0x8F
            default: throw CanonicalJSONError.invalidUTF8(offset: offset)
            }
            guard index + count < bytes.count else { throw CanonicalJSONError.invalidUTF8(offset: offset) }
            for position in 1...count {
                let continuation = bytes[index + position]
                let low: UInt8 = position == 1 ? lower : 0x80
                let high: UInt8 = position == 1 ? upper : 0xBF
                guard continuation >= low, continuation <= high else {
                    throw CanonicalJSONError.invalidUTF8(offset: offset)
                }
            }
            output.append(contentsOf: bytes[index...(index + count)])
            index += count + 1
        }

        mutating func parseInteger() throws -> Int64 {
            let start = index
            var negative = false
            if bytes[index] == 0x2D {
                negative = true
                index += 1
            }
            let digitsStart = index
            while index < bytes.count, bytes[index] >= 0x30, bytes[index] <= 0x39 { index += 1 }
            let digits = bytes[digitsStart..<index]
            if index < bytes.count, [0x2E, 0x65, 0x45].contains(bytes[index]) {
                throw CanonicalJSONError.floatNotAllowed(offset: start)
            }
            guard !digits.isEmpty else {
                if index < bytes.count { throw try unexpected() }
                throw CanonicalJSONError.truncated
            }
            if digits.count > 1, digits.first == 0x30 { throw CanonicalJSONError.nonCanonicalInteger(offset: start) }
            if negative, digits == [0x30] { throw CanonicalJSONError.nonCanonicalInteger(offset: start) }
            guard digits.count <= 16 else { throw CanonicalJSONError.integerOutOfRange(offset: start) }
            var magnitude: Int64 = 0
            for digit in digits { magnitude = magnitude * 10 + Int64(digit - 0x30) }
            guard magnitude <= CanonicalValue.maximumIntegerMagnitude else {
                throw CanonicalJSONError.integerOutOfRange(offset: start)
            }
            return negative ? -magnitude : magnitude
        }

        mutating func parseLiteral(_ literal: String, value: Bool) throws -> Bool {
            let expected = Array(literal.utf8)
            guard index + expected.count <= bytes.count else { throw CanonicalJSONError.truncated }
            guard Array(bytes[index..<index + expected.count]) == expected else { throw try unexpected() }
            index += expected.count
            return value
        }

        func peek() throws -> UInt8 {
            guard index < bytes.count else { throw CanonicalJSONError.truncated }
            return bytes[index]
        }

        mutating func expect(_ byte: UInt8) throws {
            guard try peek() == byte else { throw try unexpected() }
            index += 1
        }

        func unexpected() throws -> CanonicalJSONError {
            let byte = try peek()
            if [0x20, 0x09, 0x0A, 0x0D].contains(byte) { return .whitespace(offset: index) }
            return .unexpectedByte(offset: index)
        }
    }
}
