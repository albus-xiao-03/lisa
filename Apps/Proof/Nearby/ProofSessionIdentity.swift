// PROOF ONLY — Authentication needs no key storage or TLS handle.
import LisaCrypto
import LisaSyncProtocol
import LisaTrust

protocol ProofSessionIdentity: Sendable {
    var deviceID: Identifier128 { get }
    var operationSigner: any MessageSigning { get }
}
