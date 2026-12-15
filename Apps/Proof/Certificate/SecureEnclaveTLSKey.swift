// PROOF ONLY — Apps/Proof never ships. Design B's TLS key (plan §8.7): a permanent P-256 key in the Secure Enclave,
// created through Security as a Keychain `SecKey` (kSecAttrTokenIDSecureEnclave, kSecAttrIsPermanent), and the
// certificate encoder's signing step through `SecKeyCreateSignature` (ECDSA, X9.62 DER, SHA-256 of the message).
//
// §8.7 says the proof encoder signs "through CryptoKit". A CryptoKit `SecureEnclave.P256.Signing.PrivateKey` is not a
// Keychain item, so Security cannot pair a certificate with it into a `SecIdentity`; a Keychain-resident Secure
// Enclave `SecKey` can, which is also the X4 path §8.7 names (docs/DECISIONS.md D-54).
//
// Permanent slots are never trial material. One-dial trials have distinct journaled UUIDs.

import Foundation
import Security

struct SecureEnclaveTLSKey: ProofCertificateSigning {
    enum Slot: String, Sendable, CaseIterable {
        case enrolled
        case unenrolled

        var applicationTag: Data {
            switch self {
            case .enrolled: Data("org.example.lisa.proof.tls-key".utf8)
            case .unenrolled: Data("org.example.lisa.proof.tls-key.unenrolled".utf8)
            }
        }
    }

    enum Failure: Error {
        case security(String)
    }

    let key: SecKey
    let publicKeyX963: [UInt8]

    init(key: SecKey) throws {
        guard let publicKey = SecKeyCopyPublicKey(key) else { throw Failure.security("no public key") }
        var error: Unmanaged<CFError>?
        guard let data = SecKeyCopyExternalRepresentation(publicKey, &error) as Data? else {
            throw Failure.security(String(describing: error?.takeRetainedValue()))
        }
        self.key = key
        publicKeyX963 = Array(data)
    }

    /// The slot's existing key, or a new one usable after first unlock on this device only.
    static func loadOrCreate(_ slot: Slot) throws -> SecureEnclaveTLSKey {
        if let existing = try find(slot) { return try SecureEnclaveTLSKey(key: existing) }
        return try create(tag: slot.applicationTag)
    }

    static let trialPrefix = "org.example.lisa.proof.tls-key.trial."
    static func trialTag(_ id: String) throws -> Data {
        guard UUID(uuidString: id)?.uuidString == id else { throw Failure.security("invalid trial ID") }
        return Data((trialPrefix + id).utf8)
    }
    static func trialTags() throws -> [Data] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassKey, kSecUseDataProtectionKeychain as String: true,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecMatchLimit as String: kSecMatchLimitAll, kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let rows = result as? [[String: Any]] else {
            throw Failure.security("key enumeration failed")
        }
        return rows.compactMap { $0[kSecAttrApplicationTag as String] as? Data }.filter {
            $0.starts(with: trialPrefix.utf8)
        }
    }
    static func createTrialKey(id: String) throws -> (Self, Data) {
        let tag = try trialTag(id)
        guard try !trialTags().contains(tag) else { throw Failure.security("duplicate trial key") }
        return (try create(tag: tag), tag)
    }
    static func trialKey(_ id: String) throws -> Self? {
        let tag = try trialTag(id)
        let matches = try trialTags().filter { $0 == tag }
        if matches.isEmpty { return nil }
        guard matches.count == 1 else { throw Failure.security("ambiguous trial key") }
        return try find(tag: tag).map { try Self(key: $0) }
    }
    static func deleteTrialKey(tag: Data) throws {
        guard let tagName = String(data: tag, encoding: .utf8),
            try trialTag(String(tagName.dropFirst(trialPrefix.count))) == tag
        else { throw Failure.security("not a trial key") }
        let query: [String: Any] = [
            kSecClass as String: kSecClassKey, kSecAttrApplicationTag as String: tag,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecUseDataProtectionKeychain as String: true,
        ]
        guard SecItemDelete(query as CFDictionary) == errSecSuccess else {
            throw Failure.security("trial deletion failed")
        }
    }
    private static func create(tag: Data) throws -> Self {
        var error: Unmanaged<CFError>?
        guard
            let access = SecAccessControlCreateWithFlags(
                nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, &error)
        else { throw Failure.security(String(describing: error?.takeRetainedValue())) }
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits as String: 256,
            kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
            kSecUseDataProtectionKeychain as String: true,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: true,
                kSecAttrApplicationTag as String: tag,
                kSecAttrAccessControl as String: access,
            ] as [String: Any],
        ]
        guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
            throw Failure.security(String(describing: error?.takeRetainedValue()))
        }
        return try SecureEnclaveTLSKey(key: key)
    }

    static func find(_ slot: Slot) throws -> SecKey? {
        try find(tag: slot.applicationTag)
    }
    private static func find(tag: Data) throws -> SecKey? {
        let query: [String: Any] = [
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecClass as String: kSecClassKey,
            kSecAttrApplicationTag as String: tag,
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecUseDataProtectionKeychain as String: true,
            kSecReturnRef as String: true,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let result else { throw Failure.security("key lookup status \(status)") }
        return (result as! SecKey)
    }

    func ecdsaSHA256SignatureDER(over message: [UInt8]) throws -> [UInt8] {
        var error: Unmanaged<CFError>?
        guard
            let signature = SecKeyCreateSignature(
                key, .ecdsaSignatureMessageX962SHA256, Data(message) as CFData, &error) as Data?
        else { throw Failure.security(String(describing: error?.takeRetainedValue())) }
        return Array(signature)
    }
}
