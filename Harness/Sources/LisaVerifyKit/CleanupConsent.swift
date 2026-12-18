import LisaCrypto

/// A human confirmation interlock, not a signature or proof that another device was cleaned.
enum CleanupConsent {
    static func response(_ challenge: String) -> String {
        "DISCARD " + Digests.sha256Hex("LisaProof abandonment " + challenge).prefix(8).uppercased()
    }
}
