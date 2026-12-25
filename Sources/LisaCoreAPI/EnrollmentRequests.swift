// Core's `/v2` routes for a candidate that is not a member yet (R2 plan §4.2, §4.4, §5.1): a token-free challenge,
// admission by first bootstrap or by introduction, and proof-bound status and cancellation of its own attempt. They
// are answered without member authentication, and each carries its own proof: admission binds the TLS client
// certificate of its connection and the invitation's token or the presenter's signed introduction, and a query is
// signed over a single-use challenge. They grant no general queries. Admission answers 200 with a result, or 202 with
// the signed pending answer of an introduction that waits for the owner.

import Foundation
import LisaAPIContract
import LisaCoreLedger
import LisaCrypto
import LisaSyncProtocol

extension CoreDeviceAPI {
    /// The routes of a candidate. Each is a POST whose body is one canonical document, with no query parameters.
    enum EnrollmentRoute: CaseIterable {
        case challenges, enrollment, status, cancel

        init?(_ path: String) {
            guard let route = Self.allCases.first(where: { CoreDeviceAPI.prefix + $0.path == path }) else { return nil }
            self = route
        }

        var path: String {
            switch self {
            case .challenges: "/challenges"
            case .enrollment: "/enrollment"
            case .status: "/enrollment/status"
            case .cancel: "/enrollment/cancel"
            }
        }

        var method: HTTPMethod { .post }

        /// The largest body the route reads.
        var maximumBody: Int {
            switch self {
            case .challenges: 1024
            case .enrollment: 65_536
            case .status, .cancel: 4096
            }
        }
    }

    /// Answers a candidate's request. Nothing authenticates it as a member: the method, the body's size and the
    /// absence of query parameters are judged first, then the ledger checks the document's own proof.
    func answer(_ route: EnrollmentRoute, _ request: APIRequest, clientLeaf: APIClientLeaf?, now: Int64) throws
        -> APIResponse
    {
        guard request.method == route.method else {
            throw ProtocolError(.invalidValue, "\(request.path) does not accept \(request.method.rawValue)")
        }
        let body = request.body ?? Data()
        guard body.count <= route.maximumBody else {
            throw ProtocolError(.limitExceeded, "the request body is too large for \(request.path)")
        }
        try Query(request.query).only([])
        switch route {
        case .challenges:
            let asked = try EnrollmentChallengeRequest(canonicalBytes: body, limits: ledger.limits.controlJSON)
            let challenge = try ledger.enrollmentChallenge(
                for: asked.attempt, purpose: asked.purpose, nowMilliseconds: now)
            return .canonical(EnrollmentChallengeAnswer(challenge: challenge))
        case .enrollment:
            let leaf = try enrollmentLeaf(clientLeaf, now: now)
            let answer = try ledger.enroll(body, leaf: leaf, nowMilliseconds: now)
            var response = APIResponse.canonical(answer)
            // A pending answer grants nothing yet: its status tells it from a result before the body is read.
            if case .pending = answer { response.status = 202 }
            return response
        case .status, .cancel:
            let query = try SignedEnrollmentQuery(canonicalBytes: body, limits: ledger.limits.controlJSON)
            guard query.body.query == (route == .status ? .status : .cancel) else {
                throw ProtocolError(
                    .invalidValue, at: "enrollment_query.query", "the query does not match \(request.path)")
            }
            return .canonical(try ledger.enrollmentQuery(body, nowMilliseconds: now))
        }
    }

    /// The TLS client certificate of an enrollment request's connection, as the ledger binds it: its key, the digest
    /// of its exact DER and the end of its validity. Its validity must have begun by Core's clock, with the allowed
    /// skew; the ledger counts an expired or too long-lived certificate against the invitation.
    func enrollmentLeaf(_ leaf: APIClientLeaf?, now: Int64) throws -> EnrollmentLeaf {
        guard let leaf, let der = leaf.certificateDER else {
            throw CoreLedgerError.unauthenticated("the connection presented no client certificate")
        }
        guard leaf.notValidBefore <= now / 1000 + settings.certificateClockSkewSeconds else {
            throw ProtocolError(
                .notYetValid, at: "enrollment_request.certificate", "the client certificate is not valid yet")
        }
        let (notAfter, overflow) = leaf.notValidAfter.multipliedReportingOverflow(by: 1000)
        guard !overflow else {
            throw ProtocolError(
                .invalidValue, at: "enrollment_request.certificate",
                "the client certificate's validity is out of range")
        }
        return EnrollmentLeaf(
            subjectPublicKeyInfo: Data(leaf.subjectPublicKeyInfo), certificateDigest: Digests.sha256(Data(der)),
            notAfterMilliseconds: notAfter)
    }
}
