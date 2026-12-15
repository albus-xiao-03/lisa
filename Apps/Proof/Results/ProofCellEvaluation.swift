// PROOF ONLY — Per-endpoint decision. Corroboration and current issuance are checked again on the Mac.
import Foundation

enum ProofCellEvaluation {
    struct Check {
        var status = ProofStatus.notRunEnvironment
        var at: UInt64?
        var observed: String
        var count = 0
        var ignored: [String: Int] = [:]
        var attempt: String?
    }

    static func evaluate<T: ProofEvidenceItem>(_ entries: [T], for target: ProofEvidenceOrigin) -> [ProofCellCheck:
        Check]
    {
        var result: [ProofCellCheck: Check] = [:]
        let local = entries.filter { $0.origin?.sameInstallation(target) == true }
        let closed = Dictionary(
            grouping: local.compactMap { entry -> ProofEvidenceOrigin? in
                guard let origin = entry.origin, entry.roundCondition?.closing != nil else { return nil }
                return origin
            }, by: \.executionID)
        let intervals = Set(
            local.compactMap { entry -> String? in
                guard let source = entry.origin, closed[source.executionID]?.count == 1,
                    source.matches(target), entry.roundCondition?.qualifies(target.condition) == true
                else { return nil }
                return source.executionID
            })

        for check in ProofCellCheck.required(for: target.configuration.design) {
            var value = Check(
                observed: check == .unenrolledRefused && target.design == "A" ? "inconclusive" : "waiting")
            let inputs = entries.filter { $0.check == check.rawValue }
            if check.isDeviceLevel {
                value.attempt =
                    inputs.last { $0.origin?.sameInstallation(target) == true && $0.origin?.mode == "permission" }?
                    .origin?.attempt
            }
            var seen: Set<String> = []
            for entry in inputs {
                func exclude(_ reason: String) { value.ignored[reason, default: 0] += 1 }
                guard let id = entry.eventID, seen.insert(id).inserted else {
                    exclude("missing or duplicate event")
                    continue
                }
                guard let o = entry.origin, entry.runID == target.runID, o.platform == target.platform else {
                    exclude("wrong endpoint")
                    continue
                }
                guard o.sameInstallation(target) else {
                    exclude("other build")
                    continue
                }
                if check.isDeviceLevel {
                    guard o.mode == "permission", o.caseID == ProofCellCheck.deviceLevelCaseKey,
                        entry.caseID == o.caseID,
                        o.attempt == value.attempt, entry.details["kind"] == "finish", target.mode != "probe"
                    else {
                        exclude("other exercise")
                        continue
                    }
                } else {
                    guard o.attempt == target.attempt else {
                        exclude("other nonce")
                        continue
                    }
                    guard o.matches(target), o.endpointMatches, entry.design == target.design,
                        entry.caseID == target.caseID + "@" + target.role, !target.caseID.contains("PROBE"),
                        ["healthy", "refusal", "reconnect"].contains(o.mode),
                        o.design != "A" || o.configuration.suitePolicy == .forwardSecretOnly
                    else {
                        exclude("wrong endpoint")
                        continue
                    }
                    let fault = ProofFaultInjection(rawValue: entry.details["appliedFault"] ?? "")
                    let refusal = ProofFaultInjection.allCases.contains { $0.check == check }
                    if refusal {
                        guard let role = entry.details["networkRole"], ["initiator", "responder"].contains(role),
                            entry.details["connectionID"]?.isEmpty == false, let fault
                        else {
                            exclude("no connection context")
                            continue
                        }
                        let observed =
                            entry.details["kind"] == "observed" && fault == .none
                            && (check == .oversizeHeaderRefused
                                || (check == .unenrolledRefused && o.design == "B" && role == "responder"))
                        let injected = entry.details["kind"] == "injected" && fault.check == check
                        guard observed || injected,
                            ProofConnectionFault.applied(o.configuration.fault, dialed: role == "initiator") == fault
                        else {
                            exclude("wrong kind")
                            continue
                        }
                        if check == .unenrolledRefused
                            && ((o.design == "B" && injected) || (o.design == "A" && role != "initiator"))
                        {
                            exclude("inconclusive")
                            continue
                        }
                    }
                    if entry.status == .pass
                        && [
                            ProofCellCheck.unenrolledRefused, .oversizeHeaderRefused, .reconnectAfterKill,
                            .reconnectAfterWiFiToggle,
                        ].contains(check)
                    {
                        exclude("needs peer")
                        continue
                    }
                    if !intervals.contains(o.executionID)
                        && !(entry.status == .fail && (refusal || check == .forwardSecretSuite))
                    {
                        exclude("condition unavailable")
                        continue
                    }
                }
                guard entry.status == .fail || entry.status == .pass else {
                    if value.at == nil && entry.observed.contains("awaiting") {
                        value.observed = "awaiting corroboration"
                    }
                    exclude(entry.observed.hasPrefix("interrupted") ? "interrupted" : "incomplete")
                    continue
                }
                value.count += 1
                if value.at == nil || value.status != .fail && entry.status == .fail {
                    value.at = entry.monotonicNanoseconds
                    value.status = entry.status
                    value.observed = entry.observed
                }
            }
            result[check] = value
        }
        return result
    }
}
