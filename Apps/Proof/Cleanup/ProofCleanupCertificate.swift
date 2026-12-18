// Rebuild the exact proof template with the original public inputs. No private key is needed.
import Foundation

struct ProofCleanupCertificate: ProofCertificateSigning {
    let publicKeyX963: [UInt8]
    let signature: [UInt8]
    func ecdsaSHA256SignatureDER(over message: [UInt8]) throws -> [UInt8] { signature }

    static func matches(_ der: Data, point: [UInt8], verify: (Data, Data) -> Bool) -> Bool {
        typealias Encoder = ProofCertificateEncoder
        // Both outer and TBS sequences in this fixed template use two length octets.
        let serial = 8 + Encoder.versionV3.count + 2
        let date = serial + Encoder.serialLength + Encoder.ecdsaWithSHA256.count + Encoder.distinguishedName().count + 2
        let bytes = Array(der)
        guard bytes.count > date + 17, bytes.count < 1024 else { return false }
        let length = Int(bytes[date + 1])
        guard length == 13 || length == 15 else { return false }
        let utc = String(decoding: bytes[(date + 2)..<(date + 2 + length)], as: UTF8.self)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMddHHmmss'Z'"
        let century = utc.prefix(2) < "50" ? "20" : "19"
        let start = (Int(bytes[6]) << 8) + Int(bytes[7]) + 8 + Encoder.ecdsaWithSHA256.count + 3
        guard start < bytes.count, let before = formatter.date(from: length == 13 ? century + utc : utc)
        else { return false }
        let signer = Self(publicKeyX963: point, signature: Array(bytes[start...]))
        guard
            let proof = try? Encoder.certificate(
                signer: signer, notBefore: before,
                serial: Array(bytes[serial..<(serial + Encoder.serialLength)])), proof.der == bytes
        else { return false }
        return verify(Data(proof.tbsDER), Data(proof.signatureDER))
    }
}
