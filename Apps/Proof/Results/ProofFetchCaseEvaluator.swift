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

    // Compatibility through the ProofModel migration.
    static func evaluate(_ trace: ProbeFetchTrace, subcase: ProbeSubcase, caseID: String) -> (ProofStatus, String) {
        var problems: [String] = []
        if !subcase.passingOutcomes.contains(trace.finalOutcome) {
            problems.append(
                "outcome \(trace.finalOutcome), expected \(subcase.passingOutcomes.sorted().joined(separator: " or "))")
        }
        if caseID.hasSuffix("FETCH-05"), trace.pathKind != .ipv6Only || (trace.nat64?.prefixes.isEmpty ?? true) {
            problems.append("path \(trace.pathKind.rawValue), prefixes \(trace.nat64?.prefixes.map(\.text) ?? [])")
        }
        if caseID.hasSuffix("FETCH-06"), trace.pathKind != .dualStack {
            problems.append("path \(trace.pathKind.rawValue), expected dual-stack")
        }
        let dialedIPv6 = trace.hops.flatMap(\.dials).contains { $0.target.contains(":") }
        if caseID.hasSuffix("FETCH-07"), dialedIPv6 { problems.append("an IPv6 address was dialed") }
        let summary =
            "\(trace.finalOutcome) on \(trace.interface) (\(trace.pathKind.rawValue)); dials: "
            + trace.hops.flatMap(\.dials).map { "\($0.target) \($0.outcome)" }.joined(separator: ", ")
        return problems.isEmpty ? (.pass, summary) : (.fail, summary + "; " + problems.joined(separator: "; "))
    }

    static func record(
        for probeCase: ProbeCase, evidence: [ProofEvidenceEntry], ownerObservation: ProofStatus?,
        context: ProofRunContext,
        startedAt: (wall: String, monotonic: UInt64)
    ) -> ProofResultRecord {
        let mine = evidence.filter { $0.caseID == probeCase.id }
        var checks = probeCase.subcases.map { subcase in
            let matching = mine.filter { $0.check == subcase.id }
            return ProofResultRecord.Check(
                id: subcase.id, status: matching.last?.status ?? .notRunEnvironment,
                observed: matching.last?.observed ?? "not yet run", evidenceEntries: matching.count)
        }
        if let observation = probeCase.ownerObservation {
            checks.append(
                ProofResultRecord.Check(
                    id: "owner-observation", status: ownerObservation ?? .notRunEnvironment, observed: observation,
                    evidenceEntries: ownerObservation == nil ? 0 : 1))
        }
        let failed = checks.filter { $0.status == .fail }.map(\.id)
        let missing = checks.filter { $0.status != .pass && $0.status != .fail }.map(\.id)
        let status: ProofStatus = !failed.isEmpty ? .fail : (missing.isEmpty ? .pass : .notRunEnvironment)
        return ProofCellAggregator.record(
            caseID: probeCase.id, context: context, configuration: ["case": probeCase.id, "coreConfigured": "false"],
            providerInterface:
                "dns_sd (DNSServiceGetAddrInfo, DNSServiceQueryRecord) + Network framework NWConnection, Core unavailable",
            assumptions: [
                "no Core configured", "URLs and names are the owner's controlled endpoints", probeCase.setup,
            ],
            requiredEvidence: [
                "per-hop decision", "scoped resolution with TTLs", "every dial", "owner's listener observation",
            ],
            expected: probeCase.title,
            observed: checks.map { "\($0.id)=\($0.status.rawValue)" }.joined(separator: "; "),
            status: status,
            cause: status == .pass
                ? "all subcases met plan §8.9.3"
                : (failed.isEmpty
                    ? "pending owner session: \(missing.joined(separator: ", "))"
                    : "failed: \(failed.joined(separator: ", "))"),
            design: nil, pairSession: nil, checks: checks, startedAt: startedAt)
    }
}
