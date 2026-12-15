// PROOF ONLY — Apps/Proof never ships. Design B's identity at X1 (plan §8.7, "X1, proof-only provisioning"): the
// Secure Enclave TLS key, a certificate from the fixed-template encoder, the certificate added to the Keychain beside
// the key so that Security pairs them into a `SecIdentity`, and `sec_identity_create` for Network framework. Each
// step's outcome is recorded, because forming the identity is itself part of what X1 observes. Trials never use a permanent slot.

import Foundation
import LisaCrypto
import LisaSyncProtocol
import Network
import Security

struct ProofIdentityProvisioner {
    static func certificateLabel(_ slot: SecureEnclaveTLSKey.Slot) -> String {
        switch slot {
        case .enrolled: "Lisa proof-only TLS certificate"
        case .unenrolled: "Lisa proof-only TLS certificate (unenrolled)"
        }
    }

    struct Provisioned: @unchecked Sendable {
        let identity: sec_identity_t
        /// SHA-256 of the canonical SPKI: the Design B pin that goes into this device's proof card.
        let spkiSHA256: Digest256
        /// Step name → observation, copied into the result's evidence.
        let steps: [String: String]
    }

    enum Failure: Error {
        case step(String, [String: String])
    }

    static func provision(_ slot: SecureEnclaveTLSKey.Slot = .enrolled) throws -> Provisioned {
        var steps: [String: String] = ["slot": slot.rawValue]
        let key: SecureEnclaveTLSKey
        do {
            key = try SecureEnclaveTLSKey.loadOrCreate(slot)
            steps["secure-enclave-key"] = "ok"
        } catch {
            steps["secure-enclave-key"] = "failed: \(error)"
            throw Failure.step("secure-enclave-key", steps)
        }
        let spki = ProofCertificateEncoder.p256SPKIPrefix + key.publicKeyX963
        guard let verifier = try? P256Verifier(canonicalSPKI: spki),
            let pin = try? Digest256(bytes: verifier.fingerprint)
        else {
            steps["spki"] = "not a canonical P-256 key"
            throw Failure.step("spki", steps)
        }
        if let identity = try copyIdentity(slot) {
            steps["identity"] = "existing SecIdentity found"
            return try wrap(identity, pin: pin, steps: steps)
        }
        let certificate: ProofCertificate
        do {
            certificate = try ProofCertificateEncoder.certificate(signer: key, notBefore: Date())
            steps["certificate-encoded"] = "serial \(LowercaseHexText.encode(certificate.serial))"
        } catch {
            steps["certificate-encoded"] = "failed: \(error)"
            throw Failure.step("certificate-encoded", steps)
        }
        guard let secCertificate = SecCertificateCreateWithData(nil, Data(certificate.der) as CFData) else {
            steps["certificate-parsed"] = "SecCertificateCreateWithData refused the DER"
            throw Failure.step("certificate-parsed", steps)
        }
        steps["certificate-parsed"] = "ok"
        let status = SecItemAdd(
            [
                kSecClass as String: kSecClassCertificate,
                kSecValueRef as String: secCertificate,
                kSecAttrLabel as String: certificateLabel(slot),
                kSecUseDataProtectionKeychain as String: true,
            ] as CFDictionary, nil)
        steps["certificate-added"] = "status \(status)"
        guard status == errSecSuccess || status == errSecDuplicateItem else {
            throw Failure.step("certificate-added", steps)
        }
        guard let identity = try copyIdentity(slot) else {
            steps["identity"] = "Security formed no SecIdentity for the key and certificate"
            throw Failure.step("identity", steps)
        }
        steps["identity"] = "SecIdentity formed"
        return try wrap(identity, pin: pin, steps: steps)
    }

    /// The identity whose private key carries the slot's application tag.
    static func copyIdentity(_ slot: SecureEnclaveTLSKey.Slot) throws -> SecIdentity? {
        try copyIdentity(tag: slot.applicationTag)
    }
    private static func copyIdentity(tag: Data) throws -> SecIdentity? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecAttrApplicationTag as String: tag,
            kSecUseDataProtectionKeychain as String: true,
            kSecReturnRef as String: true,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let result else { throw Failure.step("identity-lookup \(status)", [:]) }
        return (result as! SecIdentity)
    }

    static func wrap(_ identity: SecIdentity, pin: Digest256, steps: [String: String]) throws -> Provisioned {
        var steps = steps
        guard let wrapped = sec_identity_create(identity) else {
            steps["sec-identity-create"] = "returned nil"
            throw Failure.step("sec-identity-create", steps)
        }
        steps["sec-identity-create"] = "ok"
        return Provisioned(identity: wrapped, spkiSHA256: pin, steps: steps)
    }
}

extension ProofIdentityProvisioner: ProofTrialItems {
    typealias Trial = ProofTrialRecovery

    private static func pin(_ key: SecureEnclaveTLSKey) throws -> Digest256 {
        let spki = ProofCertificateEncoder.p256SPKIPrefix + key.publicKeyX963
        return try Digest256(bytes: P256Verifier(canonicalSPKI: spki).fingerprint)
    }
    private static func comparison(_ cert: SecCertificate) -> String {
        LowercaseHexText.encode(Array(Digests.sha256(SecCertificateCopyData(cert) as Data)))
    }

    static func enrolled(expectedPin: String, certificate: String? = nil) throws -> (Provisioned, String) {
        guard let stored = try SecureEnclaveTLSKey.find(.enrolled), let identity = try copyIdentity(.enrolled) else {
            throw Failure.step("missing-enrollment", [:])
        }
        var privateKey: SecKey?
        var leaf: SecCertificate?
        guard SecIdentityCopyPrivateKey(identity, &privateKey) == errSecSuccess, let privateKey,
            SecIdentityCopyCertificate(identity, &leaf) == errSecSuccess, let leaf,
            let publicKey = SecCertificateCopyKey(leaf)
        else {
            throw Failure.step("unavailable-enrollment", [:])
        }
        var error: Unmanaged<CFError>?
        guard let raw = SecKeyCopyExternalRepresentation(publicKey, &error) as Data? else {
            throw Failure.step("unreadable-leaf", [:])
        }
        let key = try SecureEnclaveTLSKey(key: privateKey)
        let digest = try pin(key)
        let comparison = comparison(leaf)
        guard digest.hex == expectedPin, try SecureEnclaveTLSKey(key: stored).publicKeyX963 == key.publicKeyX963,
            Array(raw) == key.publicKeyX963, certificate == nil || certificate == comparison
        else {
            throw Failure.step("changed-enrollment", [:])
        }
        return (try wrap(identity, pin: digest, steps: ["lookup": "unchanged"]), comparison)
    }

    private static let labelPrefix = "Lisa proof trial "
    private static func label(_ id: String) throws -> String {
        labelPrefix + String(decoding: try SecureEnclaveTLSKey.trialTag(id), as: UTF8.self)
    }
    static func trialLabels() throws -> [String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassCertificate, kSecUseDataProtectionKeychain as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll, kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let rows = result as? [[String: Any]] else {
            throw Failure.step("certificate-list", [:])
        }
        return rows.compactMap { $0[kSecAttrLabel as String] as? String }.filter { $0.hasPrefix(labelPrefix) }
    }

    static func provisionTrial(_ id: String, save: (Trial.Kind, String) throws -> Void) throws -> Provisioned {
        guard try !trialLabels().contains(label(id)) else { throw Trial.Failure.foreign }
        let (key, tag) = try SecureEnclaveTLSKey.createTrialKey(id: id)
        let pin = try pin(key)
        try save(.key, pin.hex)
        let certificate = try ProofCertificateEncoder.certificate(signer: key, notBefore: Date())
        guard let leaf = SecCertificateCreateWithData(nil, Data(certificate.der) as CFData) else {
            throw Failure.step("trial-certificate", [:])
        }
        try save(.certificate, comparison(leaf))
        let query: [String: Any] = [
            kSecClass as String: kSecClassCertificate,
            kSecValueRef as String: leaf, kSecAttrLabel as String: try label(id),
            kSecUseDataProtectionKeychain as String: true,
        ]
        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess, let identity = try copyIdentity(tag: tag) else {
            throw Failure.step("trial-pair", [:])
        }
        return try wrap(
            identity, pin: pin,
            steps: ["trialID": id, "certificate": "added", "key": "generated", "identity": "paired"])
    }

    func lookup(_ kind: Trial.Kind, id: String) throws -> String? {
        if kind == .key {
            return try SecureEnclaveTLSKey.trialKey(id).map { try Self.pin($0).hex }
        }
        let label = try Self.label(id)
        let count = try Self.trialLabels().filter { $0 == label }.count
        if count == 0 { return nil }
        guard count == 1 else { throw Trial.Failure.foreign }
        let query: [String: Any] = [
            kSecClass as String: kSecClassCertificate, kSecAttrLabel as String: label,
            kSecReturnRef as String: true, kSecUseDataProtectionKeychain as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let result else {
            throw Failure.step("trial-leaf-lookup", [:])
        }
        return Self.comparison(result as! SecCertificate)
    }
    func delete(_ kind: Trial.Kind, id: String, expected: String) throws {
        guard try lookup(kind, id: id) == expected else { throw Trial.Failure.foreign }
        if kind == .key {
            try SecureEnclaveTLSKey.deleteTrialKey(tag: SecureEnclaveTLSKey.trialTag(id))
        } else {
            let query: [String: Any] = [
                kSecClass as String: kSecClassCertificate, kSecAttrLabel as String: try Self.label(id),
                kSecUseDataProtectionKeychain as String: true,
            ]
            guard SecItemDelete(query as CFDictionary) == errSecSuccess else { throw Failure.step("trial-remove", [:]) }
        }
    }
    func remaining() throws -> Bool {
        let keys = try SecureEnclaveTLSKey.trialTags()
        let certificates = try Self.trialLabels()
        return !keys.isEmpty || !certificates.isEmpty
    }
    static func removeTrial(_ journal: inout Trial, abort: Bool = false, save: (Trial) throws -> Void) throws {
        try journal.sweep(Self(), launchID: ProofReconnectExercise.launchID, abort: abort, persist: save)
    }
}
