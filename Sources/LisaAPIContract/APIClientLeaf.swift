// The TLS client certificate a connection presented (R2 plan §4.1, §5.1), as the network server reports it to the
// request handler. It lives here, free of NIO, so routers can authenticate callers without depending on the server.

/// A TLS client certificate whose private key the client proved it holds in the handshake. Nothing else about it is
/// verified: whether its key is bound to the caller, and whether its dates are acceptable, is the handler's decision.
public struct APIClientLeaf: Hashable, Sendable {
    /// The DER SubjectPublicKeyInfo of the certificate's key, as the TLS library encodes it.
    public var subjectPublicKeyInfo: [UInt8]
    /// The start of the certificate's validity, in seconds since 1970-01-01T00:00:00Z.
    public var notValidBefore: Int64
    /// The end of the certificate's validity, in seconds since 1970-01-01T00:00:00Z.
    public var notValidAfter: Int64
    /// The certificate's DER, which a handler that binds the exact certificate hashes. The network server always
    /// reports it; nil only from a caller that did not capture it, and a handler that needs it then refuses as if no
    /// certificate was presented.
    public var certificateDER: [UInt8]?

    public init(
        subjectPublicKeyInfo: [UInt8], notValidBefore: Int64, notValidAfter: Int64, certificateDER: [UInt8]? = nil
    ) {
        self.subjectPublicKeyInfo = subjectPublicKeyInfo
        self.notValidBefore = notValidBefore
        self.notValidAfter = notValidAfter
        self.certificateDER = certificateDER
    }
}
