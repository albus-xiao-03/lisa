// PROOF ONLY — A permission check is a device exercise, never inferred from an unrelated cell.
import Foundation

struct ProofPermissionExercise: Sendable, Codable {
    let check: String
    var prompt: String?
    var choice: String?
    var unavailableVisible: Bool?
    private(set) var denial: String?
    private(set) var restored = false
    private(set) var readyAfterRestore = false
    private(set) var checkStarted = false
    private(set) var retries: Int?
    private(set) var tickObserved = false
    private(set) var blocked = false
    var finished = false

    mutating func start(restoring: Bool) -> Bool {
        if restoring {
            guard blocked, !restored else { return false }
            restored = true
        } else {
            guard !checkStarted, !blocked, !finished else { return false }
            checkStarted = true
        }
        return true
    }
    mutating func observe(_ state: String, restoring: Bool) {
        guard checkStarted, restoring == restored else { return }
        if state == "denied-dns-policy-65570" || state == "denied-path-localNetworkDenied" {
            blocked = true
            if denial == nil { denial = state }
            if restoring { restored = false }
        } else if state == "ready" && restoring {
            readyAfterRestore = true
            blocked = false
        }
    }
    mutating func retryInterval(attempts: Int) {
        guard blocked, !restored else { return }
        retries = (retries ?? 0) + attempts
        tickObserved = true
    }
    var status: ProofStatus {
        guard checkStarted, choice == "allowed" || choice == "denied" else { return .notRunEnvironment }
        if check == "prompt" {
            guard prompt == "shown" || prompt == "not-shown", denial == nil || choice == "denied" else {
                return .notRunEnvironment
            }
            return .pass
        }
        guard choice == "denied", denial != nil, let unavailableVisible else { return .notRunEnvironment }
        if !unavailableVisible || (retries ?? 0) > 0 { return .fail }
        return restored && readyAfterRestore && tickObserved && retries == 0 ? .pass : .notRunEnvironment
    }
}
