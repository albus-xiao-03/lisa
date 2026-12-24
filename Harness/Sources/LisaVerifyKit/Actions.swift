// Effects on verification targets: identity checks before every effect, consent to the exact action list, the
// intent-before-I/O action ledger and resume by observation (R2 plan §10 "Owner verification harness contract").

import Foundation
import LisaCrypto

/// What a target claims to be. Verification targets are disposable and created for one run.
public struct TargetIdentity: Codable, Hashable, Sendable {
    /// `controlled` for harness-owned fixture targets; other kinds are live targets such as `verification-core`.
    public var kind: String
    public var name: String
    /// The run the target was created for.
    public var runID: String
    /// The synthetic dataset the target holds, if any.
    public var dataset: String?
    /// A digest of the target's identity key or configuration.
    public var fingerprint: String
    /// Everyday or production targets are protected: the harness never acts on them.
    public var protected: Bool

    public init(kind: String, name: String, runID: String, dataset: String?, fingerprint: String, protected: Bool) {
        self.kind = kind
        self.name = name
        self.runID = runID
        self.dataset = dataset
        self.fingerprint = fingerprint
        self.protected = protected
    }

    public static let controlledKind = "controlled"
}

/// Refuses protected, unknown and changed targets.
public enum TargetGuard {
    public static func verify(
        expected: TargetIdentity, observed: TargetIdentity, run: RunManifest, plannedTargets: [TargetIdentity]
    ) throws {
        guard !observed.protected, !expected.protected else {
            throw HarnessError(.targetRefused, "\(observed.name) is a protected target; the harness never acts on it")
        }
        guard plannedTargets.contains(expected) else {
            throw HarnessError(.targetRefused, "\(expected.name) is not a target of this run's action list")
        }
        guard observed.runID == run.runID else {
            throw HarnessError(.targetRefused, "\(observed.name) was not created for run \(run.runID)")
        }
        guard observed == expected else {
            throw HarnessError(.targetRefused, "\(observed.name) changed since it was selected; select it again")
        }
        guard run.mode == .live || observed.kind == TargetIdentity.controlledKind else {
            throw HarnessError(.targetRefused, "fixture mode acts only on controlled targets")
        }
    }
}

/// A credential reference for a live integration. The harness never reads the secret; it checks the reference.
public struct GrantReference: Codable, Hashable, Sendable {
    public var provider: String
    /// The provider project or tenant.
    public var project: String
    /// The dedicated verification subject (account) the grant belongs to.
    public var subject: String
    public var runID: String
    /// Grants of everyday accounts and production clients are protected.
    public var protected: Bool

    public init(provider: String, project: String, subject: String, runID: String, protected: Bool) {
        self.provider = provider
        self.project = project
        self.subject = subject
        self.runID = runID
        self.protected = protected
    }
}

/// Refuses protected grants and grants of another run, subject or project.
public enum GrantGuard {
    public static func verify(_ grant: GrantReference, run: RunManifest, subject: String, project: String) throws {
        guard !grant.protected else {
            throw HarnessError(.grantRefused, "a protected \(grant.provider) grant is never used or changed")
        }
        guard grant.runID == run.runID, grant.subject == subject, grant.project == project else {
            throw HarnessError(.grantRefused, "the \(grant.provider) grant is not this run's dedicated grant")
        }
    }
}

/// Fault injection is a fixture-mode control on controlled targets only; shipped products have no such control.
public enum FaultPolicy {
    public static func permit(_ faults: [String], mode: ExecutionMode, target: TargetIdentity) throws {
        guard !faults.isEmpty else { return }
        guard mode == .fixture, target.kind == TargetIdentity.controlledKind, !target.protected else {
            throw HarnessError(.faultRefused, "faults are injected only in fixture mode into controlled targets")
        }
    }
}

/// One planned effect.
public struct PlannedAction: Codable, Hashable, Sendable {
    /// The logical action; each attempt has its own ledger ID derived from it.
    public var id: String
    public var caseID: String
    public var effect: String
    public var destination: TargetIdentity
    public var cost: String
    /// What is sent, as a digest or a slot name.
    public var request: String

    public init(id: String, caseID: String, effect: String, destination: TargetIdentity, cost: String, request: String)
    {
        self.id = id
        self.caseID = caseID
        self.effect = effect
        self.destination = destination
        self.cost = cost
        self.request = request
    }
}

/// The exact action list a live run asks consent for.
public struct ActionPlan: Codable, Hashable, Sendable {
    public var actions: [PlannedAction]

    public init(actions: [PlannedAction]) throws {
        guard Set(actions.map(\.id)).count == actions.count else {
            throw HarnessError(.consent, "an action is listed twice")
        }
        self.actions = actions
    }

    public var digest: String { StableJSON.digest(actions) }
    public var targets: [TargetIdentity] { actions.map(\.destination) }
}

/// The owner's consent to one exact action list. A different list needs fresh confirmation.
public struct ConsentRecord: Codable, Hashable, Sendable {
    public var listDigest: String
    public var confirmed: String
    /// The phrase the owner typed: `consent <first 12 digits of the digest>`.
    public var phrase: String

    public init(plan: ActionPlan, phrase: String, now: Date = Date()) throws {
        guard phrase == Self.expectedPhrase(for: plan) else {
            throw HarnessError(.consent, "type exactly \"\(Self.expectedPhrase(for: plan))\" to consent to this list")
        }
        listDigest = plan.digest
        confirmed = HarnessClock.timestamp(now)
        self.phrase = phrase
    }

    public static func expectedPhrase(for plan: ActionPlan) -> String { "consent \(plan.digest.prefix(12))" }
}

/// What a target reports about one attempt.
public enum Observation: Hashable, Sendable {
    /// The target applied the attempt; the receipt identifies the result.
    case applied(receipt: String)
    /// The target proves the attempt was never applied and never will be.
    case notApplied
    /// The target cannot tell.
    case unknown
}

/// A reply to a submission.
public enum SubmissionReply: Hashable, Sendable {
    case accepted(receipt: String)
    case refused(reason: String)
}

/// A verification target the harness acts on. Every call is a real effect or observation.
public protocol EffectTarget: Sendable {
    func identity() async throws -> TargetIdentity
    /// Applies one attempt. Throws when the reply is lost, whether or not the target applied it.
    func submit(attemptID: String, request: String) async throws -> SubmissionReply
    /// Looks up one attempt without applying anything.
    func observe(attemptID: String) async throws -> Observation
}

/// Recorded outcomes.
public enum ActionOutcome: String, Codable, Hashable, Sendable {
    case accepted
    case refused
    /// Proved not applied: the same attempt ID may be retried.
    case notApplied = "not_applied"
    /// Neither applied nor excluded: a new attempt needs explicit duplicate-risk authorization.
    case uncertain
}

/// One ledger line.
public struct LedgerEntry: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        /// Written and flushed before the effect.
        case intent
        case outcome
        /// The owner accepted the duplicate risk of one new attempt after an uncertain one.
        case authorization
        /// An authorization was used by exactly one new attempt.
        case consumed
    }

    public var kind: Kind
    public var run: String
    public var listDigest: String
    public var action: String
    public var attempt: String
    public var target: TargetIdentity?
    public var request: String?
    public var outcome: ActionOutcome?
    public var receipt: String?
    public var detail: String?
    public var recorded: String

    public init(
        kind: Kind, run: String, listDigest: String, action: String, attempt: String, target: TargetIdentity? = nil,
        request: String? = nil, outcome: ActionOutcome? = nil, receipt: String? = nil, detail: String? = nil,
        recorded: String = HarnessClock.timestamp()
    ) {
        self.kind = kind
        self.run = run
        self.listDigest = listDigest
        self.action = action
        self.attempt = attempt
        self.target = target
        self.request = request
        self.outcome = outcome
        self.receipt = receipt
        self.detail = detail
        self.recorded = recorded
    }
}

/// The append-only action ledger of one run.
public struct ActionLedger: Sendable {
    public let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func entries() throws -> [LedgerEntry] {
        try DurableFile.lines(of: file).enumerated().map {
            try StableJSON.decode(LedgerEntry.self, from: $1, at: "\(file.path):\($0 + 1)")
        }
    }

    public func append(_ entry: LedgerEntry) throws {
        try DurableFile.appendLine(StableJSON.encode(entry), to: file)
    }

    /// Attempts with an intent and no later outcome: interrupted effects that need reconciliation.
    public func interrupted() throws -> [LedgerEntry] {
        var open = [String: LedgerEntry]()
        for entry in try entries() {
            switch entry.kind {
            case .intent: open[entry.attempt] = entry
            case .outcome: open[entry.attempt] = nil
            case .authorization, .consumed: break
            }
        }
        return open.values.sorted { $0.recorded < $1.recorded }
    }

    /// Attempts whose latest outcome is uncertain.
    public func uncertain() throws -> [LedgerEntry] {
        var latest = [String: LedgerEntry]()
        for entry in try entries() where entry.kind == .outcome { latest[entry.attempt] = entry }
        return latest.values.filter { $0.outcome == .uncertain }.sorted { $0.recorded < $1.recorded }
    }

    /// Records the owner's acceptance of the duplicate risk of one new attempt after the uncertain `attempt`.
    public func authorizeRetry(run: RunManifest, attempt: String, acceptDuplicateRisk: Bool) throws {
        guard acceptDuplicateRisk else {
            throw HarnessError(.retryNeedsAuthorization, "a new attempt needs --accept-duplicate-risk")
        }
        guard let uncertain = try uncertain().first(where: { $0.attempt == attempt }) else {
            throw HarnessError(.usage, "attempt \(attempt) is not uncertain; nothing needs authorization")
        }
        try append(
            LedgerEntry(
                kind: .authorization, run: run.runID, listDigest: run.listDigest, action: uncertain.action,
                attempt: attempt, detail: "owner accepted the duplicate risk of one new attempt"))
    }
}

/// The result of one `perform` call.
public enum ActionResult: Hashable, Sendable {
    /// Accepted now, or found applied by observation; `reconciled` when no new submission was needed.
    case accepted(attempt: String, receipt: String, reconciled: Bool)
    case refused(attempt: String, reason: String)
    /// Already completed earlier; nothing was sent.
    case alreadyRecorded(attempt: String, outcome: ActionOutcome)
}

/// Performs planned actions with the ledger discipline. One process per run holds the run lock while it does so.
public struct ActionRunner: Sendable {
    public let run: RunManifest
    public let plan: ActionPlan
    public let ledger: ActionLedger
    public let consent: ConsentRecord?
    public let faults: [String]

    public init(
        run: RunManifest, plan: ActionPlan, ledger: ActionLedger, consent: ConsentRecord?, faults: [String] = []
    ) {
        self.run = run
        self.plan = plan
        self.ledger = ledger
        self.consent = consent
        self.faults = faults
    }

    public func perform(_ action: PlannedAction, on target: some EffectTarget) async throws -> ActionResult {
        guard plan.actions.contains(action) else {
            throw HarnessError(.actionNotPlanned, "action \(action.id) is not in the consented list")
        }
        if run.mode == .live {
            guard let consent, consent.listDigest == plan.digest else {
                throw HarnessError(.consent, "the action list changed or has no consent; confirm it again")
            }
        }
        // Verify the target's identity before every effect.
        let observed = try await target.identity()
        try TargetGuard.verify(expected: action.destination, observed: observed, run: run, plannedTargets: plan.targets)
        try FaultPolicy.permit(faults, mode: run.mode, target: observed)

        let history = try ledger.entries().filter { $0.action == action.id }
        let attempt: String
        var note: String?
        if let last = history.last(where: { $0.kind == .intent }) {
            let outcome = history.last { $0.kind == .outcome && $0.attempt == last.attempt }
            switch outcome?.outcome {
            case .some(let done) where done == .accepted || done == .refused:
                return .alreadyRecorded(attempt: last.attempt, outcome: done)
            case .some(.notApplied):
                attempt = last.attempt
                note = "retry of an attempt proved not applied"
            case .some(.uncertain):
                let consumed = Set(history.filter { $0.kind == .consumed }.map(\.attempt))
                guard
                    history.contains(where: {
                        $0.kind == .authorization && $0.attempt == last.attempt && !consumed.contains(last.attempt)
                    })
                else {
                    throw HarnessError(
                        .retryNeedsAuthorization,
                        "attempt \(last.attempt) is uncertain; authorize-retry with --accept-duplicate-risk first")
                }
                attempt = Self.attemptID(action.id, number: history.filter { $0.kind == .consumed }.count + 2)
                try ledger.append(entry(.consumed, action, attempt: last.attempt, detail: "new attempt \(attempt)"))
                note = "authorized new attempt after uncertain \(last.attempt)"
            case .some:
                preconditionFailure("every outcome is handled above")
            case .none:
                // Interrupted after the intent: resume by observation, never by blind resubmission.
                switch try await target.observe(attemptID: last.attempt) {
                case .applied(let receipt):
                    try ledger.append(
                        entry(
                            .outcome, action, attempt: last.attempt, outcome: .accepted, receipt: receipt,
                            detail: "found applied after an interruption"))
                    return .accepted(attempt: last.attempt, receipt: receipt, reconciled: true)
                case .notApplied:
                    try ledger.append(
                        entry(
                            .outcome, action, attempt: last.attempt, outcome: .notApplied,
                            detail: "proved not applied after an interruption"))
                    attempt = last.attempt
                    note = "retry of an interrupted attempt proved not applied"
                case .unknown:
                    try ledger.append(
                        entry(
                            .outcome, action, attempt: last.attempt, outcome: .uncertain,
                            detail: "interrupted and unobservable"))
                    throw HarnessError(.uncertain, "attempt \(last.attempt) is uncertain; nothing was resent")
                }
            }
        } else {
            attempt = Self.attemptID(action.id, number: 1)
        }

        // Persist the intent before any I/O.
        try ledger.append(entry(.intent, action, attempt: attempt, detail: note))
        let reply: SubmissionReply
        do {
            reply = try await target.submit(attemptID: attempt, request: action.request)
        } catch {
            // The reply is lost: reconcile by observation now.
            let observation = (try? await target.observe(attemptID: attempt)) ?? .unknown
            switch observation {
            case .applied(let receipt):
                try ledger.append(
                    entry(
                        .outcome, action, attempt: attempt, outcome: .accepted, receipt: receipt,
                        detail: "reply lost; found applied"))
                return .accepted(attempt: attempt, receipt: receipt, reconciled: true)
            case .notApplied:
                try ledger.append(
                    entry(.outcome, action, attempt: attempt, outcome: .notApplied, detail: "reply lost; not applied"))
                throw HarnessError(.notApplied, "attempt \(attempt) was not applied; it may be retried as is")
            case .unknown:
                try ledger.append(
                    entry(.outcome, action, attempt: attempt, outcome: .uncertain, detail: "reply lost; unobservable"))
                throw HarnessError(.uncertain, "attempt \(attempt) is uncertain; nothing will be resent")
            }
        }
        switch reply {
        case .accepted(let receipt):
            try ledger.append(entry(.outcome, action, attempt: attempt, outcome: .accepted, receipt: receipt))
            return .accepted(attempt: attempt, receipt: receipt, reconciled: false)
        case .refused(let reason):
            try ledger.append(entry(.outcome, action, attempt: attempt, outcome: .refused, detail: reason))
            return .refused(attempt: attempt, reason: reason)
        }
    }

    static func attemptID(_ action: String, number: Int) -> String { "\(action).a\(number)" }

    private func entry(
        _ kind: LedgerEntry.Kind, _ action: PlannedAction, attempt: String, outcome: ActionOutcome? = nil,
        receipt: String? = nil, detail: String? = nil
    ) -> LedgerEntry {
        LedgerEntry(
            kind: kind, run: run.runID, listDigest: run.listDigest, action: action.id, attempt: attempt,
            target: kind == .intent ? action.destination : nil, request: kind == .intent ? action.request : nil,
            outcome: outcome, receipt: receipt, detail: detail)
    }
}

/// Correlates the two ends of a paired case by a fresh opaque correlation ID.
public struct PairedObservation: Codable, Hashable, Sendable {
    public var correlation: String
    public var run: String
    public var caseID: String
    public var side: String
    public var observed: String

    public init(correlation: String, run: String, caseID: String, side: String, observed: String) {
        self.correlation = correlation
        self.run = run
        self.caseID = caseID
        self.side = side
        self.observed = observed
    }

    public static func newCorrelation() -> String {
        (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }
}

public enum PairMatcher {
    /// Two observations match only when run, case and correlation agree and they come from different sides.
    public static func match(_ first: PairedObservation, _ second: PairedObservation) -> Bool {
        first.correlation == second.correlation && first.run == second.run && first.caseID == second.caseID
            && first.side != second.side && first.correlation.utf8.count == 32
    }
}
