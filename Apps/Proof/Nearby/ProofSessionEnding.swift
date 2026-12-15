// PROOF ONLY — Preserve the layer and the cause. Never infer a rejection from a transport error.
struct ProofSessionEnding: Sendable {
    enum Exchange: String, Codable, Sendable {
        case completed
        case refusedHeader = "refused-header"
        case sentHeader = "sent-header"
        case endedAfterSending = "ended-after-sending"
        case interrupted
    }
    static let positive = "peer-verdict-positive"
    static let negative = "peer-verdict-negative"
    static func verdict(_ code: String) -> String? {
        if [positive, negative, "malformed-verdict", "receive-interrupted"].contains(code)
            || code.hasPrefix("unexpected-frame-")
        {
            return code
        }
        return nil
    }
    let failureLayer: String
    let tlsStatus: Int32?
    init(tlsStatus: Int32?) {
        self.tlsStatus = tlsStatus
        failureLayer = tlsStatus == nil ? "transport" : "tls"
    }
}
