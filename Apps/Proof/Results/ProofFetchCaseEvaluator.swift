// PROOF ONLY — X1 E-1. Finish references component events, never a
// user-entered aggregate or an outcome label. Re-evaluate again at import.
import Foundation

@MainActor
enum ProofFetchCaseEvaluator {
    static func record(
        for probeCase: ProbeCase, evidence: [ProofEvidenceEntry], origin: ProofEvidenceOrigin,
        context: ProofRunContext, startedAt: (wall: String, monotonic: UInt64)
    ) -> ProofResultRecord {
        let checks = E1Proof.checks(probeCase.id).map { id -> ProofResultRecord.Check in
            let row = ProofFetchEvaluation.check(id, origin: origin, evidence: evidence)
            var check = ProofResultRecord.Check(
                id: id, status: row.status, observed: row.observed, evidenceEntries: row.count)
            if let at = row.decidedAt { check.decidedBy = .init(at: at, status: row.status) }
            check.attempt = origin.attempt
            check.ignored = row.ignored
            return check
        }
        let failed = checks.filter { $0.status == .fail }.map(\.id)
        let complete = !checks.isEmpty && checks.allSatisfy { $0.status == .pass }
        let status: ProofStatus = !failed.isEmpty ? .fail : complete ? .pass : .notRunEnvironment
        return ProofCellAggregator.record(
            caseID: probeCase.id, context: context, configuration: ["case": probeCase.id, "coreConfigured": "false"],
            providerInterface: "DNSServiceGetAddrInfo + DNSServiceQueryRecord + NWConnection (system TLS)",
            assumptions: ["no Core", "owner-authorized controlled endpoints", probeCase.setup],
            requiredEvidence: checks.flatMap { E1Proof.observations($0.id) },
            expected: probeCase.title,
            observed: checks.map { "\($0.id) \($0.status.rawValue) \($0.observed)" }.joined(separator: "; "),
            status: status,
            cause: !failed.isEmpty ? "confirmed E-1 breach" : complete ? "qualified" : "open measurements",
            design: nil, pairSession: nil, checks: checks, startedAt: startedAt)
    }
}
