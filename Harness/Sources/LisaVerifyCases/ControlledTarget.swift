// A controlled fixture-mode target: a durable in-process stand-in for a verification target that records every
// delivery, counts logical submissions and can lose replies after acceptance. It exists only in the harness.

import Foundation
import LisaCrypto
import LisaVerifyKit

/// Faults a controlled target can inject.
enum ControlledFault: String, Codable, Hashable, Sendable {
    /// Apply the attempt, then lose the reply.
    case loseReplyAfterApply = "lose-reply-after-apply"
    /// Lose the request before the target sees it.
    case failBeforeDelivery = "fail-before-delivery"
    /// Answer every observation with "unknown".
    case unobservable
    /// Refuse every request.
    case refuse
}

struct ControlledTransportError: Error {}

actor ControlledTarget: EffectTarget {
    struct State: Codable {
        /// Applied attempts and their receipts.
        var applied: [String: String] = [:]
        /// Requests that reached the target, applied or not.
        var deliveries = 0
        /// Logical submissions per request: how many times the same request took effect.
        var effects: [String: Int] = [:]
    }

    let file: URL
    let claimed: TargetIdentity
    private(set) var faults: Set<ControlledFault>

    init(directory: URL, identity: TargetIdentity, faults: Set<ControlledFault> = []) throws {
        try DurableFile.createDirectory(directory)
        file = directory.appendingPathComponent("target-state.json")
        claimed = identity
        self.faults = faults
    }

    /// A controlled target created for `runID`, with a fingerprint derived from its name.
    static func identity(
        name: String, runID: String, kind: String = TargetIdentity.controlledKind, protected: Bool = false
    )
        -> TargetIdentity
    {
        TargetIdentity(
            kind: kind, name: name, runID: runID, dataset: "synthetic-\(name)",
            fingerprint: Digests.sha256Hex(Data("controlled-target:\(name)".utf8)), protected: protected)
    }

    func setFaults(_ faults: Set<ControlledFault>) { self.faults = faults }

    func state() -> State {
        guard let data = FileManager.default.contents(atPath: file.path),
            let state = try? JSONDecoder().decode(State.self, from: data)
        else { return State() }
        return state
    }

    private func save(_ state: State) throws { try DurableFile.write(StableJSON.encode(state), to: file) }

    func identity() async throws -> TargetIdentity { claimed }

    func submit(attemptID: String, request: String) async throws -> SubmissionReply {
        var current = state()
        if faults.contains(.failBeforeDelivery) { throw ControlledTransportError() }
        current.deliveries += 1
        if faults.contains(.refuse) {
            try save(current)
            return .refused(reason: "controlled refusal")
        }
        let receipt: String
        if let existing = current.applied[attemptID] {
            // An attempt ID is idempotent at the target.
            receipt = existing
        } else {
            receipt = "receipt-" + Digests.sha256Hex(Data("\(attemptID)|\(request)".utf8)).prefix(16)
            current.applied[attemptID] = receipt
            current.effects[request, default: 0] += 1
        }
        try save(current)
        if faults.contains(.loseReplyAfterApply) { throw ControlledTransportError() }
        return .accepted(receipt: receipt)
    }

    func observe(attemptID: String) async throws -> Observation {
        if faults.contains(.unobservable) { return .unknown }
        return state().applied[attemptID].map { .applied(receipt: $0) } ?? .notApplied
    }
}
