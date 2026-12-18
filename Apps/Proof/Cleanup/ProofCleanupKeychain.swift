// PROOF ONLY. Ask for attributes and persistent references, never password or private key data.
import Foundation
import Security

struct ProofCleanupKeychain: ProofVault {
    private func query(_ kind: ProofResource) throws -> [String: Any] {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "LisaProofKeychainGroup") as? String,
            group.wholeMatch(of: /[A-Za-z0-9]+\.org\.example\.lisa\.proof/) != nil
        else { throw CleanupFailure.group }
        var q: [String: Any] = [kSecUseDataProtectionKeychain as String: true, kSecAttrAccessGroup as String: group]
        switch kind {
        case .password:
            q[kSecClass as String] = kSecClassGenericPassword
            q[kSecAttrService as String] = ProofKeychain.service
        case .key:
            q[kSecClass as String] = kSecClassKey
            q[kSecAttrKeyClass as String] = kSecAttrKeyClassPrivate
            q[kSecAttrKeyType as String] = kSecAttrKeyTypeECSECPrimeRandom
        case .certificate:
            q[kSecClass as String] = kSecClassCertificate
        }
        return q
    }

    private func check(_ status: OSStatus) throws {
        switch status {
        case errSecSuccess: return
        case errSecInteractionNotAllowed: throw CleanupFailure.locked
        case errSecAuthFailed, errSecUserCanceled: throw CleanupFailure.denied
        case errSecMissingEntitlement: throw CleanupFailure.entitlement
        case errSecNotAvailable: throw CleanupFailure.group
        default: throw CleanupFailure.query
        }
    }

    private func proof(_ der: Data) -> Bool {
        guard let certificate = SecCertificateCreateWithData(nil, der as CFData),
            let key = SecCertificateCopyKey(certificate),
            let point = SecKeyCopyExternalRepresentation(key, nil) as Data?
        else { return false }
        return ProofCleanupCertificate.matches(der, point: Array(point)) { message, signature in
            SecKeyVerifySignature(key, .ecdsaSignatureMessageX962SHA256, message as CFData, signature as CFData, nil)
        }
    }

    func list(_ kind: ProofResource) throws -> [ProofItem] {
        var q = try query(kind)
        q[kSecMatchLimit as String] = kSecMatchLimitAll
        q[kSecReturnAttributes as String] = true
        q[kSecReturnPersistentRef as String] = true
        if kind == .certificate { q[kSecReturnData as String] = true }
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        try check(status)
        guard let rows = result as? [[String: Any]], !rows.isEmpty else { throw CleanupFailure.query }
        return try rows.map { row in
            guard let reference = row[kSecValuePersistentRef as String] as? Data,
                let group = row[kSecAttrAccessGroup as String] as? String,
                group == q[kSecAttrAccessGroup as String] as? String
            else { throw CleanupFailure.unknown }
            let name: String
            switch kind {
            case .password: name = row[kSecAttrAccount as String] as? String ?? ""
            case .key: name = String(decoding: row[kSecAttrApplicationTag as String] as? Data ?? Data(), as: UTF8.self)
            case .certificate: name = row[kSecAttrLabel as String] as? String ?? ""
            }
            var item = ProofItem(kind: kind, reference: reference, name: name)
            item.service = row[kSecAttrService as String] as? String ?? ""
            item.revision = row[kSecAttrModificationDate as String] as? Date ?? .distantPast
            if kind == .key {
                item.enclavePrivateP256 =
                    (row[kSecAttrTokenID as String] as? String) == (kSecAttrTokenIDSecureEnclave as String)
                    && (row[kSecAttrKeySizeInBits as String] as? Int) == 256
            }
            if kind == .certificate, let der = row[kSecValueData as String] as? Data {
                item.proofCertificate = proof(der)
            }
            return item
        }
    }

    func erase(_ item: ProofItem) throws {
        // Data-protection keychain persistent references include the class. Mixing a token
        // reference with extra search attributes can be rejected. Check the full scoped
        // attributes immediately before addressing exactly this one item. No broad fallback.
        guard item.owned, try list(item.kind).filter({ $0.reference == item.reference }) == [item]
        else { throw CleanupFailure.changed }
        let q: [String: Any] = [
            kSecUseDataProtectionKeychain as String: true,
            kSecValuePersistentRef as String: item.reference,
        ]
        try check(SecItemDelete(q as CFDictionary))
    }
}
