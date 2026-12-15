// PROOF ONLY — All producers use a frozen origin. No callback reads a live context.
import Foundation

enum ProofEvidenceMapping {
    static func wallClock() -> String {
        ISO8601DateFormatter().string(from: Date())
    }
    static func entry(
        _ origin: ProofEvidenceOrigin, check: String, text: String, status: ProofStatus = .notRunEnvironment,
        details: [String: String] = [:]
    ) -> ProofEvidenceEntry {
        let paired = ["probe", "refusal", "healthy", "reconnect"].contains(origin.mode)
        var entry = ProofEvidenceEntry(
            runID: origin.runID, caseID: paired ? origin.caseID + "@" + origin.role : origin.caseID,
            design: paired || origin.mode == "cleanup-b" ? origin.design : nil, check: check, status: status,
            observed: text,
            monotonicNanoseconds: ProofMonotonicClock.nowNanoseconds(), wallClock: wallClock())
        entry.eventID = UUID().uuidString
        entry.details = details
        entry.origin = origin
        return entry
    }

    static func entries(for report: ProofSessionReport, origin: ProofEvidenceOrigin, kind: String)
        -> [ProofEvidenceEntry]
    {
        ProofSessionEvidence.drafts(report, origin: origin, kind: kind).map { draft in
            var item = entry(
                origin, check: draft.check, text: draft.observed, status: draft.status, details: draft.details)
            if draft.check == "session" { item.session = report }
            return item
        }
    }

    static func listener(_ event: ProofObservationRecorder.ListenerEvent, origin: ProofEvidenceOrigin)
        -> ProofEvidenceEntry
    {
        let bound = event.classification == "bound" && event.pin != nil && event.connectionID != nil
        var fields = ["kind": bound ? "observed" : "listener", "networkRole": "responder", "appliedFault": "none"]
        fields["connectionID"] = event.connectionID
        fields["key"] = event.pin
        var result = entry(
            origin, check: bound ? ProofCellCheck.unenrolledRefused.rawValue : "listener",
            text: bound ? "awaiting corroboration" : event.classification, details: fields)
        result.listener = event
        result.eventID = event.eventID
        return result
    }
}
