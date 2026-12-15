// PROOF ONLY — The condition is physically observed, separately on both endpoints.
import Foundation

struct ProofRoundCondition: Codable, Sendable {
    enum Actual: String, CaseIterable, Codable, Sendable {
        case shared = "shared-wifi"
        case isolated = "no-internet"
        case noAP = "no-access-point"
        case other, unknown
    }
    let opening: Actual
    var closing: Actual?
    var gap: String?
    var transitions: [String] = []
    mutating func close(_ value: Actual) {
        if closing == nil { closing = value }
    }
    func qualifies(_ expected: String) -> Bool {
        opening != .unknown && opening != .other && opening.rawValue == expected && closing == opening
            && transitions.isEmpty
    }
}
