// PROOF ONLY — Interrupted echoes are not completed short exchanges.
enum ProofEchoOutcome {
    static func status(count: Int, endedBy: String, roleConflict: String) -> ProofStatus {
        if endedBy == roleConflict || endedBy == "invalid-index" { return .fail }
        guard endedBy == "done" else { return .notRunEnvironment }
        return count == 100 ? .pass : .fail
    }
}
