// Native TLS for a listener (API-01): TLS 1.2 or later with forward-secret AEAD suites only, ALPN http/1.1, and a
// client certificate only when the listener requests one (R2 plan §4.1, §5.1). Encrypted private keys are refused,
// because BoringSSL would otherwise prompt on standard input.

import NIOSSL

/// Whether a TLS listener asks connecting clients for a certificate.
public enum APIClientCertificates: Hashable, Sendable {
    /// No certificate is requested (R1).
    case none
    /// A certificate is requested but not required. The handshake proves the client holds the private key of a
    /// certificate it presents. The certificate's chain is not validated against any authority: the request handler
    /// decides whether its key is bound to the caller, as Core's roster binds transport leaves by SPKI digest.
    case requested
}

/// A TLS identity for a listener, built once from PEM bytes. Building it is expensive; do it before serving.
public struct APIServerTLS: Sendable {
    let context: NIOSSLContext
    /// Whether connecting clients are asked for a certificate.
    public let clientCertificates: APIClientCertificates
    /// The DER SubjectPublicKeyInfo of the server certificate's key: what Core's roster pins, by SHA-256 digest, so
    /// devices accept this server and no other (R2 plan §4.5).
    public let serverKeySubjectPublicKeyInfo: [UInt8]

    /// The TLS 1.2 suites offered: ECDHE key exchange with AES-GCM or ChaCha20-Poly1305 (TLS 1.3 suites are fixed).
    static let cipherSuites: [NIOTLSCipher] = [
        .TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256, .TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
        .TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384, .TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
        .TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256, .TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    ]

    /// - Parameters:
    ///   - certificateChainPEM: the server certificate followed by any intermediates, in PEM.
    ///   - privateKeyPEM: the unencrypted private key of the server certificate, in PEM.
    ///   - clientCertificates: whether connecting clients are asked for a certificate.
    public init(
        certificateChainPEM: [UInt8], privateKeyPEM: [UInt8], clientCertificates: APIClientCertificates = .none
    ) throws(APIServerError) {
        if Self.looksEncrypted(privateKeyPEM) {
            throw .invalidTLSMaterial(
                "the private key is encrypted; provide an unencrypted key protected by file permissions or the "
                    + "secret store")
        }
        let chain: [NIOSSLCertificate]
        do {
            chain = try NIOSSLCertificate.fromPEMBytes(certificateChainPEM)
        } catch {
            throw .invalidTLSMaterial("the certificate chain is not valid PEM")
        }
        guard let leaf = chain.first else { throw .invalidTLSMaterial("the certificate chain contains no certificate") }
        do {
            serverKeySubjectPublicKeyInfo = try leaf.extractPublicKey().toSPKIBytes()
        } catch {
            throw .invalidTLSMaterial("the server certificate's public key cannot be read")
        }
        let key: NIOSSLPrivateKey
        do {
            // A passphrase callback that refuses keeps BoringSSL from prompting on standard input.
            key = try NIOSSLPrivateKey(bytes: privateKeyPEM, format: .pem) { (_: ([UInt8]) -> Void) throws in
                throw APIServerError.invalidTLSMaterial("the private key is encrypted")
            }
        } catch {
            throw .invalidTLSMaterial("the private key is not a valid unencrypted PEM key")
        }
        var configuration = TLSConfiguration.makeServerConfiguration(
            certificateChain: chain.map { .certificate($0) }, privateKey: .privateKey(key))
        configuration.minimumTLSVersion = .tlsv12
        configuration.cipherSuiteValues = Self.cipherSuites
        configuration.applicationProtocols = ["http/1.1"]
        switch clientCertificates {
        case .none:
            configuration.certificateVerification = .none
        case .requested:
            // A presented certificate goes to the custom verification of `makeHandler()`, never to a system trust
            // store, and no authority names are sent: a client presents its own leaf or nothing.
            configuration.certificateVerification = .optionalVerification
            configuration.trustRoots = .certificates([])
            configuration.sendCANameList = false
        }
        configuration.renegotiationSupport = .none
        do {
            context = try NIOSSLContext(configuration: configuration)
        } catch {
            throw .invalidTLSMaterial("the certificate and private key do not form a usable TLS identity")
        }
        self.clientCertificates = clientCertificates
    }

    /// The TLS handler for one connection.
    func makeHandler() -> NIOSSLServerHandler {
        switch clientCertificates {
        case .none:
            return NIOSSLServerHandler(context: context)
        case .requested:
            // BoringSSL still verifies the client's handshake signature with the presented leaf's key, so a
            // connection that completes proved possession of that key. Which keys count is the handler's decision.
            return NIOSSLServerHandler(context: context) { certificates, promise in
                promise.succeed(certificates.isEmpty ? .failed : .certificateVerified)
            }
        }
    }

    /// PEM markers of encrypted keys: PKCS #8 `ENCRYPTED PRIVATE KEY` and legacy `Proc-Type: 4,ENCRYPTED`.
    static func looksEncrypted(_ pem: [UInt8]) -> Bool {
        let text = String(decoding: pem, as: UTF8.self)
        return text.contains("ENCRYPTED PRIVATE KEY") || text.contains("Proc-Type: 4,ENCRYPTED")
    }
}
