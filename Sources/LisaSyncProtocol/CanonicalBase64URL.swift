// Unpadded base64url (RFC 4648 §5) with a single accepted spelling for each byte string (R2 plan §3.2).

import Foundation

/// Why text is not canonical unpadded base64url.
public enum Base64URLError: Error, Hashable, Sendable, CustomStringConvertible {
    case invalidCharacter(offset: Int)
    case invalidLength(Int)
    case nonZeroPaddingBits
    case unexpectedByteCount(expected: Int, actual: Int)

    public var description: String {
        switch self {
        case .invalidCharacter(let offset): "character at offset \(offset) is not unpadded base64url"
        case .invalidLength(let length): "\(length) characters cannot be unpadded base64url"
        case .nonZeroPaddingBits: "the final character carries non-zero unused bits"
        case .unexpectedByteCount(let expected, let actual): "expected \(expected) bytes, decoded \(actual)"
        }
    }
}

/// Strict unpadded base64url. Decoding refuses padding, the standard alphabet's `+` and `/`, whitespace, impossible
/// lengths and non-zero unused bits, so every byte string has exactly one accepted text.
public enum CanonicalBase64URL {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".utf8)

    private static let values: [Int8] = {
        var table = [Int8](repeating: -1, count: 256)
        for (index, character) in alphabet.enumerated() { table[Int(character)] = Int8(index) }
        return table
    }()

    public static func encode(_ data: Data) -> String {
        let bytes = [UInt8](data)
        var output = [UInt8]()
        output.reserveCapacity((bytes.count * 4 + 2) / 3)
        var index = 0
        while index + 3 <= bytes.count {
            let chunk = UInt32(bytes[index]) << 16 | UInt32(bytes[index + 1]) << 8 | UInt32(bytes[index + 2])
            output.append(alphabet[Int(chunk >> 18 & 0x3F)])
            output.append(alphabet[Int(chunk >> 12 & 0x3F)])
            output.append(alphabet[Int(chunk >> 6 & 0x3F)])
            output.append(alphabet[Int(chunk & 0x3F)])
            index += 3
        }
        switch bytes.count - index {
        case 1:
            let chunk = UInt32(bytes[index]) << 16
            output.append(alphabet[Int(chunk >> 18 & 0x3F)])
            output.append(alphabet[Int(chunk >> 12 & 0x3F)])
        case 2:
            let chunk = UInt32(bytes[index]) << 16 | UInt32(bytes[index + 1]) << 8
            output.append(alphabet[Int(chunk >> 18 & 0x3F)])
            output.append(alphabet[Int(chunk >> 12 & 0x3F)])
            output.append(alphabet[Int(chunk >> 6 & 0x3F)])
        default:
            break
        }
        return String(decoding: output, as: UTF8.self)
    }

    /// Decodes canonical text; `byteCount`, when given, must match exactly.
    public static func decode(_ text: String, byteCount: Int? = nil) throws -> Data {
        let characters = Array(text.utf8)
        guard characters.count % 4 != 1 else { throw Base64URLError.invalidLength(characters.count) }
        var sextets = [UInt8]()
        sextets.reserveCapacity(characters.count)
        for (offset, character) in characters.enumerated() {
            let value = values[Int(character)]
            guard value >= 0 else { throw Base64URLError.invalidCharacter(offset: offset) }
            sextets.append(UInt8(value))
        }
        var output = [UInt8]()
        output.reserveCapacity(characters.count * 3 / 4)
        var index = 0
        while index + 4 <= sextets.count {
            let chunk =
                UInt32(sextets[index]) << 18 | UInt32(sextets[index + 1]) << 12 | UInt32(sextets[index + 2]) << 6
                | UInt32(sextets[index + 3])
            output.append(UInt8(chunk >> 16 & 0xFF))
            output.append(UInt8(chunk >> 8 & 0xFF))
            output.append(UInt8(chunk & 0xFF))
            index += 4
        }
        switch sextets.count - index {
        case 2:
            guard sextets[index + 1] & 0x0F == 0 else { throw Base64URLError.nonZeroPaddingBits }
            output.append(sextets[index] << 2 | sextets[index + 1] >> 4)
        case 3:
            guard sextets[index + 2] & 0x03 == 0 else { throw Base64URLError.nonZeroPaddingBits }
            output.append(sextets[index] << 2 | sextets[index + 1] >> 4)
            output.append((sextets[index + 1] & 0x0F) << 4 | sextets[index + 2] >> 2)
        default:
            break
        }
        if let byteCount, byteCount != output.count {
            throw Base64URLError.unexpectedByteCount(expected: byteCount, actual: output.count)
        }
        return Data(output)
    }
}
