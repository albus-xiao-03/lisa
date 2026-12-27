// The digests agenda actions bind (R2 plan §3.2, §7): what the owner saw when acting on a planning suggestion or an
// event proposal. Each is SHA-256 over a canonical JSON object under its own purpose label, so every replica and Core
// compute the same digest from the same facts.

import Foundation

/// Digests of the reviewed facts of planning and event-proposal actions.
public enum AgendaDigests {
    /// The observed suggestion fingerprint of a planning action (`inputs.suggestion_fingerprint`): the work and the
    /// planning facts a rejection is remembered against, as canonical values of the work's registers. An absent value
    /// (unset, cleared or not agreed) is left out of the object.
    ///
    /// The object is `{"date", "deadline"?, "estimated_minutes"?, "priority"?, "work": {"entity_id", "entity_type"}}`,
    /// with the work's `deadline`, `estimated_minutes` and `priority` register values as they travel, and the planning
    /// date as `YYYY-MM-DD`.
    public static func planningSuggestion(
        workType: SyncEntityType, workID: EntityReference, estimatedMinutes: CanonicalValue?,
        deadline: CanonicalValue?, priority: CanonicalValue?, planningDate: String
    ) -> Digest256 {
        var facts: [String: CanonicalValue] = [
            "date": .string(planningDate),
            "work": .object(["entity_id": .string(workID.rawValue), "entity_type": .string(workType.rawValue)]),
        ]
        if let estimatedMinutes { facts["estimated_minutes"] = estimatedMinutes }
        if let deadline { facts["deadline"] = deadline }
        if let priority { facts["priority"] = priority }
        return Digest256.of(CanonicalJSON.encode(.object(facts)), purpose: .planningSuggestion)
    }

    /// The reviewed content of an event proposal (a proposal action's `digest`): the proposal's identifier, title and
    /// timing as Core presents them. Core issues it with the proposal; a device returns it unchanged.
    ///
    /// `timing` is `{"kind": "timed", "start_ms", "end_ms"?, "zone"?}`, `{"kind": "date", "date"}` or
    /// `{"kind": "unknown"}`.
    public static func proposalReview(proposal: EntityReference, title: String, timing: CanonicalValue) -> Digest256 {
        let content: CanonicalValue = .object([
            "id": .string(proposal.rawValue), "timing": timing, "title": .string(title),
        ])
        return Digest256.of(CanonicalJSON.encode(content), purpose: .proposalReview)
    }

    /// The plan a v1 device acted on (a legacy planning child's `plan.proposal_digest` and `inputs.versions_digest`):
    /// Core's stored plan at the revision the request named, which is all that a v1 device reviewed. The object is
    /// `{"plan_id", "revision"}`.
    public static func legacyPlanReview(plan: EntityReference, revision: Int64) -> Digest256 {
        let content: CanonicalValue = .object(["plan_id": .string(plan.rawValue), "revision": .integer(revision)])
        return Digest256.of(CanonicalJSON.encode(content), purpose: .legacyPlanReview)
    }
}
