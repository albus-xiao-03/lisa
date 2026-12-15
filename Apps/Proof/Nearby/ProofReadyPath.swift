// PROOF ONLY — Sole continuation for a claimed ready connection, including fallback after extraction failure.
import Foundation
import LisaSyncProtocol
import LisaTrust

enum ProofReadyPath {
    typealias Token = ProofObservationRecorder.Token
    typealias Observer = @Sendable (ProofFrame) -> Void
    static func enter<TLS: Sendable, Result: Sendable>(
        _ token: Token, channel: some ProofFrameChannel,
        record: @escaping @Sendable (Token, String) -> Void,
        extract: @Sendable () throws -> TLS,
        run: @escaping @Sendable (TLS, @escaping Observer) async -> Result,
        failure: @escaping @Sendable (any Error) -> Result,
        finish: @escaping @Sendable (Result) -> Void
    ) {
        guard token.ready(at: ProofMonotonicClock.nowNanoseconds()) else { return }
        record(token, "latch")
        let facts = Swift.Result { try extract() }
        let observe: Observer = { frame in
            guard frame.kind == .hello, let expected = token.expectedPeer,
                let hello = try? NearbyHello(canonicalBody: frame.payload), hello.deviceID.hex == expected,
                (try? hello.canonicalBody()) == frame.payload,
                token.frame(at: ProofMonotonicClock.nowNanoseconds())
            else { return }
            record(token, "peer-frame")
        }
        Task {
            let result: Result
            switch facts {
            case .success(let tls): result = await run(tls, observe)
            case .failure(let error):
                if token.origin.design == "A", token.networkRole == "initiator",
                    token.appliedFault == .unenrolledIdentity,
                    let first = try? await channel.receive()
                {
                    observe(first)
                }
                result = failure(error)
            }
            guard token.end(owned: true) else { return }
            finish(result)
            channel.close()
        }
    }
}
