// Field authority shared by both transports: what devices may change, what replicates to them, and what stays under
// direct Core administration (R2 plan §3.3, "Authority by field").

import Foundation

/// The explicit operation and projection allowlists. Unknown keys and fields are refused by default; Core enforces
/// the same lists on import, the CLI, v1 and v2.
public enum ProjectionAllowlist {
    /// Preference keys a paired device may set through an operation. They match R1's preference keys
    /// (`LisaDomain.PreferenceKey`).
    public static let deviceWritablePreferenceKeys: Set<String> = [
        "timeZone",
        "planning.windows",
        "planning.protectedTime",
        "planning.bufferMinutes",
        "planning.maximumAllocation",
        "brief.time",
        "brief.targetWords",
        "brief.topics",
        "news.interests",
        "news.mutedSources",
        "news.mutedTopics",
        "reminders.deadlineOffsetsMinutes",
        // A channel choice can only narrow delivery; Core refuses one that would enable a globally disabled channel.
        "reminders.channels",
        "quietHours",
        "ideas.explorationMinutes",
        "ideas.explorationPerWeek",
    ]

    /// Keys only authenticated owner administration at Core may change: everything consequential (who is contacted,
    /// how, and where private content goes), plus model routing and sharing. They never replicate as operations.
    public static let coreAdministeredPreferenceKeys: Set<String> = [
        "calls.escalation",
        "model.endpoint",
        "model.dataSharing",
        "delivery.approvedEmailAddresses",
        "delivery.approvedPhoneNumber",
        "delivery.emailEnabled",
        "delivery.callsEnabled",
        "notifications.timeSensitive",
    ]

    /// Preference keys whose values replicate to devices.
    public static let replicatedPreferenceKeys: Set<String> = deviceWritablePreferenceKeys

    /// Fields of each entity type that replicate in canonical projections. Anything not listed stays at Core.
    public static let replicatedFields: [SyncEntityType: Set<String>] = [
        .task: [
            "capture_id", "completed_ms", "confirmation", "created_ms", "deadline", "estimated_minutes", "notes",
            "origin", "priority", "revision", "splittable", "status", "title", "unresolved_deadline_text",
        ],
        .idea: [
            "capture_id", "created_ms", "deadline", "estimated_minutes", "lifecycle", "notes", "original_text",
            "priority", "revision", "summary", "tags", "unschedulable_reason",
        ],
        .capture: ["captured_ms", "kind", "source", "text", "title", "url"],
        .preference: ["key", "origin", "revision", "value"],
        .planBlock: ["end_ms", "plan_id", "start_ms", "state", "work"],
        .reminder: ["occurrence", "state", "subject", "when_ms"],
        .proposal: ["digest", "end_ms", "revision", "start_ms", "state", "title"],
        .conflict: ["candidates", "entity", "field", "state"],
    ]

    /// Whether a device may change this preference key with an operation.
    public static func deviceMayWrite(preferenceKey key: String) -> Bool {
        deviceWritablePreferenceKeys.contains(key)
    }
}
