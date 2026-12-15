// PROOF ONLY — The journal authorizes each disposable item independently of the other.
import Foundation

protocol ProofTrialItems {
    func lookup(_ kind: ProofTrialRecovery.Kind, id: String) throws -> String?
    func delete(_ kind: ProofTrialRecovery.Kind, id: String, expected: String) throws
    func remaining() throws -> Bool
}

struct ProofTrialRecovery: Codable, Sendable {
    enum Kind: String, Codable, Sendable { case key, certificate }
    enum Stage: String, Codable, Sendable { case waiting, reserved, armed, recovering, recovered, closed, aborted }
    enum Failure: Error { case unsafe, foreign, remaining }
    let id, launch, enrolledPin, enrolledCertificate, rosterDigest: String
    let diagnostic: Bool
    var stage: Stage = .waiting
    var baselineCode, successorCode: String?
    var witnessAcknowledged, interruptionObserved, ownerConfirmed: Bool?
    var keyComparison, certificateComparison: String?
    var trialKeyFound, trialCertificateFound, trialKeyRemoved, trialCertificateRemoved: Bool?
    var trialMaterialRemaining, enrolledIdentityPreserved, enrolledPinUnchanged, enrolledUsableAfter: Bool?
    var recoveryLaunch: String?
    var defect: String?

    mutating func prepare(actor: Bool, durableClose: Bool, witnessSaved: Bool) throws {
        guard stage == .waiting, actor, !diagnostic || (durableClose && witnessSaved && baselineCode != nil) else {
            throw Failure.unsafe
        }
        if diagnostic { witnessAcknowledged = true }
        stage = .reserved
    }
    mutating func arm() throws {
        guard stage == .reserved, keyComparison != nil, certificateComparison != nil else { throw Failure.unsafe }
        stage = .armed
    }

    /// Save observations before and after every deletion. A missing item after a crash cannot prove removal.
    mutating func sweep(
        _ items: some ProofTrialItems, launchID: String, abort: Bool = false,
        persist: (Self) throws -> Void
    ) throws {
        guard stage == .armed || stage == .reserved || stage == .recovering,
            !diagnostic || launchID != launch || abort
        else { throw Failure.unsafe }
        if stage != .recovering {
            recoveryLaunch = launchID
            if diagnostic { interruptionObserved = stage == .armed && launchID != launch && !abort }
            stage = .recovering
            try persist(self)
        }
        for kind: Kind in [.key, .certificate] {
            let present = try items.lookup(kind, id: id)
            let expected = kind == .key ? keyComparison : certificateComparison
            if kind == .key, trialKeyFound == nil { trialKeyFound = present != nil }
            if kind == .certificate, trialCertificateFound == nil { trialCertificateFound = present != nil }
            try persist(self)
            if let present {
                guard present == expected else { throw Failure.foreign }
                try items.delete(kind, id: id, expected: present)
                let removed = try items.lookup(kind, id: id) == nil
                if kind == .key { trialKeyRemoved = removed } else { trialCertificateRemoved = removed }
                if !removed { defect = "trial-material-remains" }
                try persist(self)
            }
        }
        trialMaterialRemaining = try items.remaining()
        try persist(self)
        guard trialMaterialRemaining == false else { throw Failure.remaining }
        stage = .recovered
        try persist(self)
    }
}
