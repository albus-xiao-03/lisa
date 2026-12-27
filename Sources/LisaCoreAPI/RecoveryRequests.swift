// Core's `/v2` routes for a device's recovery after a restore (R2 plan §6, §10 F-03; R2-DEC-33): a one-use challenge,
// the device's evidence report and the replacement of the credential the restore retired; and, after a re-anchor of
// Core's lost signing key, the proof the owner's `lisa-reanchor:2:` text names (R2-DEC-36, R2-DEC-37). They are the
// only routes Core answers while a restore holds it for review, and they read no bearer credential, since the restore
// retired it. The connection's TLS client leaf must be one that Core's current roster binds to the installation the
// body names, and the evidence and the new credential are signed with that installation's current roster signing key
// over a challenge bound to the purpose, the dataset, the installation, the run and its epoch; the ledger checks both
// (LedgerDeviceRecovery.swift). Evidence is quarantined and grants nothing. The proof is served as the ledger stored
// it, once the run's release confirmed it (LedgerReanchor.swift), and a device checks it against its text.

import Foundation
import LisaAPIContract
import LisaCoreLedger
import LisaSyncProtocol

extension CoreDeviceAPI {
    /// The routes of a device's recovery. Each is a POST whose body is one canonical document, with no query
    /// parameters.
    enum RecoveryRoute: CaseIterable {
        case challenges, evidence, credential, reanchor

        init?(_ path: String) {
            guard let route = Self.allCases.first(where: { CoreDeviceAPI.prefix + $0.path == path }) else { return nil }
            self = route
        }

        var path: String {
            switch self {
            case .challenges: "/recovery/challenges"
            case .evidence: "/recovery/evidence"
            case .credential: "/recovery/credential"
            case .reanchor: "/recovery/reanchor"
            }
        }

        var method: HTTPMethod { .post }

        /// The largest body the route reads: an evidence report may carry Core's control bound, with the trust the
        /// device verified last and up to 256 receipts.
        func maximumBody(_ limits: ProtocolLimits) -> Int {
            switch self {
            case .challenges: 1024
            case .evidence: limits.controlJSON.maximumBytes
            case .credential: 4096
            case .reanchor: 1024
            }
        }
    }

    /// Answers a device's recovery request. The method, the connection's client leaf, the body's size and the absence
    /// of query parameters are judged first; then the ledger checks that Core's current roster binds the leaf to the
    /// installation the document names, and a signed document's own proof.
    func answer(_ route: RecoveryRoute, _ request: APIRequest, clientLeaf: APIClientLeaf?, now: Int64) throws
        -> APIResponse
    {
        guard request.method == route.method else {
            throw ProtocolError(.invalidValue, "\(request.path) does not accept \(request.method.rawValue)")
        }
        let leaf = try transportLeafDigest(clientLeaf, now: now)
        let body = request.body ?? Data()
        guard body.count <= route.maximumBody(ledger.limits) else {
            throw ProtocolError(.limitExceeded, "the request body is too large for \(request.path)")
        }
        try Query(request.query).only([])
        switch route {
        case .challenges:
            let asked = try RecoveryChallengeRequest(canonicalBytes: body, limits: ledger.limits.controlJSON)
            return .canonical(try ledger.recoveryChallenge(asked, transportLeaf: leaf, nowMilliseconds: now))
        case .evidence:
            return .canonical(try ledger.recordEvidence(body, transportLeaf: leaf, nowMilliseconds: now))
        case .credential:
            return .canonical(try ledger.replaceCredential(body, transportLeaf: leaf, nowMilliseconds: now))
        case .reanchor:
            let asked = try ReanchorProofRequest(canonicalBytes: body, limits: ledger.limits.controlJSON)
            return .canonical(bytes: try ledger.servedReanchorProof(asked, transportLeaf: leaf, nowMilliseconds: now))
        }
    }
}
