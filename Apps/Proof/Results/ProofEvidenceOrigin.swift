// PROOF ONLY — Value snapshot captured before work starts. No live UI fields are read during delivery.
import Foundation

struct ProofEvidenceOrigin: Codable, Sendable, Equatable {
    let runID, commit, buildAction, productFingerprint, deviceID, installationToken, installationMarker: String
    let platform, caseID, attempt, design, role, devices, condition, mode, direction: String
    var executionID: String
    let round: Int
    let configuration: ProofNearbyConfiguration

    var device: String {
        switch platform {
        case "macOS": "mac"
        case "iOS": "iphone"
        case "iPadOS": "ipad"
        default: ""
        }
    }
    var endpointMatches: Bool {
        let pair = devices.components(separatedBy: ",")
        guard pair.count == 2, role == "sender" || role == "receiver" else { return false }
        return pair[role == "sender" ? 0 : 1] == device && role == configuration.harnessRole.rawValue
            && design == configuration.design.rawValue
    }
    func sameInstallation(_ other: Self) -> Bool {
        runID == other.runID && commit == other.commit && buildAction == other.buildAction
            && productFingerprint == other.productFingerprint && platform == other.platform
            && deviceID == other.deviceID && installationToken == other.installationToken
            && installationMarker == other.installationMarker
    }
    func matches(_ other: Self) -> Bool {
        guard sameInstallation(other), caseID == other.caseID, attempt == other.attempt else { return false }
        if mode == "fetch" || mode == "permission" || mode == "e2" { return mode == other.mode }
        return design == other.design && role == other.role && devices == other.devices && condition == other.condition
    }
}
