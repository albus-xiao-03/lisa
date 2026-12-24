// S-24: the harness verifies itself from clean inputs (R2 plan §10 "Owner verification harness contract"). Each case
// builds a fresh state directory inside its own scratch directory and exercises the real ledger, guards, consent,
// lock, redaction, report, preflight and cleanup planning against a controlled target.

import Foundation
import LisaCrypto
import LisaVerifyKit

/// Accumulates named checks.
struct Checks {
    private(set) var passed = [String]()
    private(set) var failed = [String]()

    mutating func expect(_ condition: Bool, _ name: String) {
        if condition { passed.append(name) } else { failed.append(name) }
    }

    func outcome(expected: String, context: CaseContext, evidenceName: String = "checks.json", faults: [String] = [])
        -> CaseOutcome
    {
        struct Record: Encodable {
            let passed: [String]
            let failed: [String]
        }
        let evidence = S24Case.record(Record(passed: passed, failed: failed), named: evidenceName, in: context)
        return CaseOutcome(
            status: failed.isEmpty && !passed.isEmpty ? .pass : .fail, expected: expected,
            observed: failed.isEmpty
                ? "\(passed.count) checks held: " + passed.joined(separator: "; ")
                : "\(failed.count) of \(passed.count + failed.count) checks failed: " + failed.joined(separator: "; "),
            inputDigest: Digests.sha256Hex(Data((passed + failed).joined(separator: "\n").utf8)), evidence: evidence,
            faults: faults)
    }
}

/// The kind of harness error a call ends with, or nil when it succeeds.
func errorKind(_ body: () async throws -> Void) async -> HarnessError.Kind? {
    do {
        try await body()
        return nil
    } catch let error as HarnessError {
        return error.kind
    } catch {
        return .storage
    }
}

/// A miniature run inside a case's scratch directory.
struct Sandbox {
    let store: RunStore
    let run: RunHandle
    let target: ControlledTarget
    let identity: TargetIdentity

    static func make(
        _ context: CaseContext, name: String, mode: ExecutionMode = .fixture,
        kind: String = TargetIdentity.controlledKind,
        faults: Set<ControlledFault> = []
    ) throws -> Sandbox {
        let store = RunStore(stateDirectory: context.scratch.appendingPathComponent("state-\(name)"))
        let runID = RunStore.newRunID()
        let manifest = RunManifest(
            runID: runID, created: HarnessClock.timestamp(), selection: Selection(session: "S-24", mode: mode),
            caseIDs: ["S24-SAMPLE"], listDigest: Digests.sha256Hex(Data(name.utf8)), catalogueDigest: "s-24",
            revision: "s-24", executor: .agent, command: "s-24 \(name)")
        let run = try store.create(manifest)
        let identity = ControlledTarget.identity(name: name, runID: runID, kind: kind)
        let target = try ControlledTarget(
            directory: context.scratch.appendingPathComponent("target-\(name)"), identity: identity, faults: faults)
        return Sandbox(store: store, run: run, target: target, identity: identity)
    }

    func action(_ id: String, to destination: TargetIdentity? = nil) -> PlannedAction {
        PlannedAction(
            id: id, caseID: "S24-SAMPLE", effect: "submit a synthetic request", destination: destination ?? identity,
            cost: "none", request: "request-\(id)")
    }

    func runner(_ actions: [PlannedAction], consent: ConsentRecord? = nil, faults: [String] = []) throws -> ActionRunner
    {
        ActionRunner(
            run: run.manifest, plan: try ActionPlan(actions: actions), ledger: run.ledger, consent: consent,
            faults: faults)
    }
}

/// One S-24 check group.
struct S24Case: VerificationCase {
    let descriptor: CaseDescriptor
    let body: @Sendable (CaseContext) async throws -> CaseOutcome

    init(
        _ id: String, _ title: String, requirements: [String] = ["DEV-02", "GOV-04"], procedure: String,
        body: @escaping @Sendable (CaseContext) async throws -> CaseOutcome
    ) {
        descriptor = CaseDescriptor(
            id: id, title: title, session: "S-24", scenarios: ["S-24"], requirements: requirements, milestone: "M1",
            modes: [.fixture], executor: .agent, level: .harnessReady, procedure: procedure,
            retest: "S-24 at every milestone from a clean build")
        self.body = body
    }

    func execute(_ context: CaseContext) async -> CaseOutcome {
        do {
            return try await body(context)
        } catch {
            return CaseOutcome(
                status: .fail, expected: descriptor.title, observed: "unexpected error: \(error)", inputDigest: "")
        }
    }

    static func record<Value: Encodable>(_ value: Value, named name: String, in context: CaseContext)
        -> [EvidenceReference]
    {
        let url = context.scratch.appendingPathComponent(name)
        let data = StableJSON.encode(value, pretty: true)
        guard (try? DurableFile.write(data, to: url)) != nil else { return [] }
        return [
            EvidenceReference(
                location: String(url.path.dropFirst(context.run.directory.path.count + 1)),
                sha256: Digests.sha256Hex(data))
        ]
    }
}

enum S24Cases {
    /// The checks the plan names for S-24 and the cases that perform them.
    static let coverage: [(check: String, cases: [String])] = [
        ("catalogue completeness", ["S24-CATALOGUE"]), ("selection", ["S24-SELECTION"]),
        ("interrupted actions", ["S24-INTERRUPTED"]), ("refusal of wrong targets", ["S24-TARGETS"]),
        ("protected grants", ["S24-GRANTS"]), ("duplicate launch", ["S24-LAUNCH"]),
        ("paired result matching", ["S24-PAIRED"]), ("fault exclusion", ["S24-FAULTS"]),
        ("redaction canaries", ["S24-REDACTION"]), ("reports", ["S24-REPORTS"]),
        ("acceptance followed by reply loss", ["S24-REPLY-LOSS"]),
        ("interrupted start reconciled to its operation receipt", ["S24-INTERRUPTED"]),
        ("one consumed retry", ["S24-RETRY"]), ("fresh confirmation for new actions", ["S24-CONSENT"]),
        ("export only allowlisted redacted fields", ["S24-REDACTION"]),
        ("no secret-bearing export or accidental live request", ["S24-REDACTION", "S24-TARGETS", "S24-QUIET"]),
    ]

    static let all: [any VerificationCase] = [
        catalogue, selection, interrupted, replyLoss, retry, targets, grants, launch, paired, faults, redaction,
        reports, consent, quietPaths,
    ]

    static let catalogue = S24Case(
        "S24-CATALOGUE", "Catalogue completeness",
        procedure: "Validate the full catalogue, require every frozen vector to be selected by a contract case, every"
            + " S-24 check to have a case, and the acceptance tags L05, L16, L32 and S-24 to be covered. Copy the"
            + " fixtures into the case directory, change the vector file by one byte and require it to be refused."
    ) { context in
        var checks = Checks()
        let cases = HarnessSuite.cases
        let catalogue = try CaseCatalogue(cases.map(\.descriptor))
        checks.expect(catalogue.cases.count == cases.count, "every case validates")
        let tags = Set(catalogue.cases.flatMap(\.scenarios))
        for tag in ["L05", "L16", "L32", "S-24"] { checks.expect(tags.contains(tag), "\(tag) is covered") }
        let vectors = try VectorFile.load(from: context.fixtures).file.vectors
        let vectorCases = cases.compactMap { $0 as? VectorCase }
        let unselected = vectors.filter { vector in !vectorCases.contains { $0.selects(vector) } }.map(\.id)
        checks.expect(unselected.isEmpty, "all \(vectors.count) vectors are selected (\(unselected.prefix(5)))")
        checks.expect(Set(vectors.map(\.id)).count == vectors.count, "vector identifiers are unique")
        let missing = coverage.filter { !$0.cases.allSatisfy { catalogue.descriptor($0) != nil } }.map(\.check)
        checks.expect(missing.isEmpty, "each of the \(coverage.count) named S-24 checks has its cases \(missing)")
        checks.expect(
            catalogue.cases.allSatisfy { !$0.modes.contains(.live) }, "no M1 case acts in live mode")
        checks.expect(
            (try? CaseCatalogue(cases.map(\.descriptor) + [cases[0].descriptor])) == nil,
            "a duplicated case is refused")
        // A copy of the fixtures whose vector file differs from its manifest by one trailing byte must be refused
        // before any vector is evaluated; the unchanged copy must load.
        let copy = context.scratch.appendingPathComponent("fixtures-copy")
        try DurableFile.createDirectory(copy.appendingPathComponent("vectors"))
        for name in [VectorFile.fileName, VectorFile.manifestName] {
            let bytes = try Data(contentsOf: context.fixtures.appendingPathComponent(name))
            try DurableFile.write(bytes, to: copy.appendingPathComponent(name))
        }
        checks.expect((try? VectorFile.load(from: copy)) != nil, "an unchanged fixtures copy loads")
        let changed = try Data(contentsOf: copy.appendingPathComponent(VectorFile.fileName)) + Data(" ".utf8)
        try DurableFile.write(changed, to: copy.appendingPathComponent(VectorFile.fileName))
        checks.expect(
            await errorKind { _ = try VectorFile.load(from: copy) } == .fixtures,
            "a vector file that differs from its manifest is refused")
        return checks.outcome(expected: "the catalogue is complete and well formed", context: context)
    }

    static let selection = S24Case(
        "S24-SELECTION", "Selection by session, mode and case",
        procedure: "Select by session, by single case and by mode; refuse unknown names, mixed selections and modes"
            + " a case does not support."
    ) { context in
        var checks = Checks()
        let catalogue = try CaseCatalogue(HarnessSuite.cases.map(\.descriptor))
        let s24 = try catalogue.select(Selection(session: "S-24"))
        checks.expect(s24.allSatisfy { $0.session == "S-24" } && s24.count == all.count, "session S-24 selects S-24")
        checks.expect(try catalogue.select(Selection(caseID: "M1-L05")).map(\.id) == ["M1-L05"], "one case")
        checks.expect(try catalogue.select(Selection()).count == catalogue.cases.count, "everything in fixture mode")
        for (selection, name) in [
            (Selection(caseID: "M1-NOPE"), "unknown case"), (Selection(session: "NOPE"), "unknown session"),
            (Selection(session: "S-24", caseID: "S24-SELECTION"), "session and case together"),
            (Selection(mode: .live), "live mode without live cases"),
            (Selection(caseID: "M1-L05", mode: .live), "a case in a mode it does not support"),
        ] {
            let kind = await errorKind { _ = try catalogue.select(selection) }
            checks.expect(kind == .selection, "\(name) is refused")
        }
        return checks.outcome(expected: "selections are exact and refusals are explicit", context: context)
    }

    static let interrupted = S24Case(
        "S24-INTERRUPTED", "Interrupted actions resume by observation",
        procedure: "Leave an intent without an outcome as a crash would, once before delivery and once after the"
            + " target applied it; a new runner must reconcile by observation: retry the same ID only when the target"
            + " proves it absent, and record the target's receipt without resending when it was applied."
    ) { context in
        var checks = Checks()
        // Crash before delivery.
        let before = try Sandbox.make(context, name: "before")
        let action = before.action("start")
        try before.run.ledger.append(
            LedgerEntry(
                kind: .intent, run: before.run.manifest.runID, listDigest: before.run.manifest.listDigest,
                action: action.id, attempt: "start.a1", target: before.identity, request: action.request))
        checks.expect(try before.run.ledger.interrupted().map(\.attempt) == ["start.a1"], "the intent is open")
        let resumed = try await before.runner([action]).perform(action, on: before.target)
        checks.expect(
            { if case .accepted(let attempt, _, false) = resumed { attempt == "start.a1" } else { false } }(),
            "proved absent, the same attempt ID is retried")
        checks.expect(await before.target.state().effects[action.request] == 1, "one logical submission")
        checks.expect(try before.run.ledger.interrupted().isEmpty, "nothing is left open")

        // Crash after the target applied the start: reconcile to the operation receipt.
        let after = try Sandbox.make(context, name: "after")
        let start = after.action("start")
        try after.run.ledger.append(
            LedgerEntry(
                kind: .intent, run: after.run.manifest.runID, listDigest: after.run.manifest.listDigest,
                action: start.id, attempt: "start.a1", target: after.identity, request: start.request))
        let applied = try await after.target.submit(attemptID: "start.a1", request: start.request)
        let reconciled = try await after.runner([start]).perform(start, on: after.target)
        checks.expect(
            {
                if case .accepted("start.a1", let receipt, true) = reconciled, case .accepted(receipt) = applied {
                    true
                } else {
                    false
                }
            }(), "the interrupted start is reconciled to its receipt")
        let state = await after.target.state()
        checks.expect(state.deliveries == 1 && state.effects[start.request] == 1, "nothing was resent")
        let again = try await after.runner([start]).perform(start, on: after.target)
        checks.expect(again == .alreadyRecorded(attempt: "start.a1", outcome: .accepted), "a rerun sends nothing")
        return checks.outcome(expected: "interrupted actions resume by observation only", context: context)
    }

    static let replyLoss = S24Case(
        "S24-REPLY-LOSS", "Acceptance followed by reply loss",
        procedure: "Make the controlled target apply a request and lose the reply; the runner must observe the"
            + " receipt, record acceptance once and never resend."
    ) { context in
        var checks = Checks()
        let sandbox = try Sandbox.make(context, name: "reply-loss", faults: [.loseReplyAfterApply])
        let action = sandbox.action("send")
        let runner = try sandbox.runner([action], faults: [ControlledFault.loseReplyAfterApply.rawValue])
        let result = try await runner.perform(action, on: sandbox.target)
        checks.expect(
            { if case .accepted(_, _, true) = result { true } else { false } }(),
            "the lost reply is reconciled to acceptance")
        let repeated = try await runner.perform(action, on: sandbox.target)
        checks.expect(
            { if case .alreadyRecorded(_, .accepted) = repeated { true } else { false } }(), "a repeat sends nothing")
        let state = await sandbox.target.state()
        checks.expect(state.deliveries == 1 && state.effects[action.request] == 1, "one delivery and one effect")
        return checks.outcome(
            expected: "acceptance after reply loss is recorded once", context: context,
            faults: [ControlledFault.loseReplyAfterApply.rawValue])
    }

    static let retry = S24Case(
        "S24-RETRY", "One consumed retry after an uncertain action",
        procedure: "Lose the reply of an unobservable target; the runner must refuse another attempt until the owner"
            + " accepts the duplicate risk, use that authorization for exactly one new attempt ID, and require a new"
            + " authorization if that attempt is uncertain too."
    ) { context in
        var checks = Checks()
        let sandbox = try Sandbox.make(context, name: "retry", faults: [.loseReplyAfterApply, .unobservable])
        let action = sandbox.action("pay")
        let runner = try sandbox.runner(
            [action], faults: [ControlledFault.loseReplyAfterApply.rawValue, ControlledFault.unobservable.rawValue])
        checks.expect(
            await errorKind { _ = try await runner.perform(action, on: sandbox.target) } == .uncertain, "uncertain")
        checks.expect(
            await errorKind { _ = try await runner.perform(action, on: sandbox.target) } == .retryNeedsAuthorization,
            "no new attempt without authorization")
        checks.expect(await sandbox.target.state().deliveries == 1, "nothing resent while uncertain")
        checks.expect(
            await errorKind {
                try sandbox.run.ledger.authorizeRetry(
                    run: sandbox.run.manifest, attempt: "pay.a1", acceptDuplicateRisk: false)
            } == .retryNeedsAuthorization, "authorization needs explicit duplicate-risk acceptance")
        try sandbox.run.ledger.authorizeRetry(run: sandbox.run.manifest, attempt: "pay.a1", acceptDuplicateRisk: true)
        checks.expect(
            await errorKind { _ = try await runner.perform(action, on: sandbox.target) } == .uncertain, "a2 sent")
        checks.expect(await sandbox.target.state().deliveries == 2, "exactly one new attempt was sent")
        checks.expect(
            await errorKind { _ = try await runner.perform(action, on: sandbox.target) } == .retryNeedsAuthorization,
            "the authorization was consumed once")
        try sandbox.run.ledger.authorizeRetry(run: sandbox.run.manifest, attempt: "pay.a2", acceptDuplicateRisk: true)
        await sandbox.target.setFaults([])
        let final = try await runner.perform(action, on: sandbox.target)
        checks.expect(
            { if case .accepted("pay.a3", _, false) = final { true } else { false } }(),
            "a fresh authorization allows attempt a3")
        let consumed = try sandbox.run.ledger.entries().filter { $0.kind == .consumed }.count
        checks.expect(consumed == 2, "two authorizations, two consumed")
        return checks.outcome(
            expected: "each duplicate-risk authorization is consumed by one attempt", context: context,
            faults: [ControlledFault.loseReplyAfterApply.rawValue, ControlledFault.unobservable.rawValue])
    }

    static let targets = S24Case(
        "S24-TARGETS", "Refusal of wrong targets",
        procedure: "Present protected, unlisted, changed, other-run and live-kind targets; every one must be refused"
            + " before any delivery."
    ) { context in
        var checks = Checks()
        let sandbox = try Sandbox.make(context, name: "targets")
        let runID = sandbox.run.manifest.runID
        func attempt(_ claimed: TargetIdentity, planned: TargetIdentity? = nil) async throws -> HarnessError.Kind? {
            let target = try ControlledTarget(
                directory: context.scratch.appendingPathComponent("wrong-\(UUID().uuidString.lowercased())"),
                identity: claimed)
            let action = sandbox.action("touch", to: planned ?? claimed)
            let kind = await errorKind { _ = try await sandbox.runner([action]).perform(action, on: target) }
            checks.expect(await target.state().deliveries == 0, "nothing delivered to \(claimed.name)")
            return kind
        }
        var protected = sandbox.identity
        protected.protected = true
        checks.expect(try await attempt(protected) == .targetRefused, "protected target")
        var changed = sandbox.identity
        changed.fingerprint = Digests.sha256Hex(Data("replaced".utf8))
        checks.expect(try await attempt(changed, planned: sandbox.identity) == .targetRefused, "changed target")
        checks.expect(
            try await attempt(ControlledTarget.identity(name: "other-run", runID: "r-other")) == .targetRefused,
            "target of another run")
        checks.expect(
            try await attempt(ControlledTarget.identity(name: "live", runID: runID, kind: "verification-core"))
                == .targetRefused, "live target in fixture mode")
        let stranger = ControlledTarget.identity(name: "stranger", runID: runID)
        let listed = sandbox.action("listed")
        let unlisted = sandbox.action("unlisted", to: stranger)
        let kind = await errorKind { _ = try await sandbox.runner([listed]).perform(unlisted, on: sandbox.target) }
        checks.expect(kind == .actionNotPlanned, "unlisted action and target")
        checks.expect(await sandbox.target.state().deliveries == 0, "the listed target received nothing")
        return checks.outcome(expected: "wrong targets are refused before any effect", context: context)
    }

    static let grants = S24Case(
        "S24-GRANTS", "Protected grants",
        procedure: "Check grant references: protected grants and grants of another run, subject or project are"
            + " refused; only the run's dedicated grant is accepted."
    ) { context in
        var checks = Checks()
        let sandbox = try Sandbox.make(context, name: "grants")
        let run = sandbox.run.manifest
        let dedicated = GrantReference(
            provider: "synthetic", project: "verify-project", subject: "verify-subject", runID: run.runID,
            protected: false)
        checks.expect(
            await errorKind {
                try GrantGuard.verify(dedicated, run: run, subject: "verify-subject", project: "verify-project")
            }
                == nil, "the dedicated grant is accepted")
        var everyday = dedicated
        everyday.protected = true
        var otherRun = dedicated
        otherRun.runID = "r-other"
        var otherSubject = dedicated
        otherSubject.subject = "owner-everyday"
        var otherProject = dedicated
        otherProject.project = "production"
        for (grant, name) in [
            (everyday, "protected grant"), (otherRun, "another run's grant"), (otherSubject, "another subject"),
            (otherProject, "another project"),
        ] {
            let kind = await errorKind {
                try GrantGuard.verify(grant, run: run, subject: "verify-subject", project: "verify-project")
            }
            checks.expect(kind == .grantRefused, "\(name) is refused")
        }
        return checks.outcome(expected: "only the run's dedicated grant is usable", context: context)
    }

    static let launch = S24Case(
        "S24-LAUNCH", "Duplicate launch",
        procedure: "Hold a run's lock and start a second worker on the same run; it must be refused until the first"
            + " releases the lock."
    ) { context in
        var checks = Checks()
        let sandbox = try Sandbox.make(context, name: "launch")
        let first = try sandbox.run.lock()
        checks.expect(await errorKind { _ = try sandbox.run.lock() } == .alreadyRunning, "a second launch is refused")
        let executor = try CaseExecutor(cases: [HarnessSuite.cases[0]])
        let other = try executor.createRun(
            in: sandbox.store, selection: Selection(caseID: HarnessSuite.cases[0].descriptor.id),
            runID: RunStore.newRunID(),
            revision: "s-24", executor: .agent, command: "s-24")
        let otherLock = try other.lock()
        checks.expect(
            await errorKind { _ = try await executor.execute(other, fixtures: context.fixtures, command: "s-24") }
                == .alreadyRunning, "case execution respects the lock")
        otherLock.release()
        first.release()
        let again = try sandbox.run.lock()
        checks.expect(true, "the lock is free after release")
        again.release()
        return checks.outcome(expected: "one worker per run", context: context)
    }

    static let paired = S24Case(
        "S24-PAIRED", "Paired result matching",
        procedure: "Correlate two ends of a case by a fresh opaque ID; mismatched correlation, run, case or side"
            + " must not match."
    ) { context in
        var checks = Checks()
        let correlation = PairedObservation.newCorrelation()
        let mac = PairedObservation(correlation: correlation, run: "r-1", caseID: "X4-01", side: "mac", observed: "a")
        let phone = PairedObservation(
            correlation: correlation, run: "r-1", caseID: "X4-01", side: "iphone", observed: "b")
        checks.expect(PairMatcher.match(mac, phone), "the two ends match")
        var other = phone
        other.correlation = PairedObservation.newCorrelation()
        checks.expect(!PairMatcher.match(mac, other), "another correlation")
        other = phone
        other.run = "r-2"
        checks.expect(!PairMatcher.match(mac, other), "another run")
        other = phone
        other.caseID = "X4-02"
        checks.expect(!PairMatcher.match(mac, other), "another case")
        checks.expect(!PairMatcher.match(mac, mac), "the same side twice")
        checks.expect(correlation != PairedObservation.newCorrelation(), "correlations are fresh")
        return checks.outcome(expected: "only correlated opposite ends match", context: context)
    }

    static let faults = S24Case(
        "S24-FAULTS", "Fault exclusion",
        procedure: "Faults are permitted only in fixture mode against controlled targets; a live run or a live"
            + " target with a fault is refused before delivery, and faulted rows are labelled."
    ) { context in
        var checks = Checks()
        let live = ControlledTarget.identity(name: "live", runID: "r-1", kind: "verification-core")
        let controlled = ControlledTarget.identity(name: "controlled", runID: "r-1")
        checks.expect(
            await errorKind { try FaultPolicy.permit(["x"], mode: .fixture, target: controlled) } == nil, "fixture")
        checks.expect(
            await errorKind { try FaultPolicy.permit(["x"], mode: .live, target: controlled) } == .faultRefused,
            "live mode")
        checks.expect(
            await errorKind { try FaultPolicy.permit(["x"], mode: .fixture, target: live) } == .faultRefused,
            "live target")
        let sandbox = try Sandbox.make(context, name: "faults", mode: .live)
        let action = sandbox.action("live-fault")
        let plan = try ActionPlan(actions: [action])
        let consent = try ConsentRecord(plan: plan, phrase: ConsentRecord.expectedPhrase(for: plan))
        let kind = await errorKind {
            _ = try await sandbox.runner([action], consent: consent, faults: ["lose-reply-after-apply"]).perform(
                action, on: sandbox.target)
        }
        checks.expect(kind == .faultRefused, "a live run refuses injected faults")
        checks.expect(await sandbox.target.state().deliveries == 0, "nothing delivered")
        let faulted = ResultRow(
            run: sandbox.run.manifest.runID, caseID: "S24-SAMPLE", requirements: ["DEV-02"], scenarios: ["S-24"],
            revision: "s-24", command: "c", inputDigest: "", executor: .agent, prerequisites: [], date: "d",
            build: "b", os: "o", mode: .fixture, expected: "e", observed: "o", status: .pass, level: .harnessReady,
            evidence: [], blocker: nil, retest: "r", faults: ["lose-reply-after-apply"])
        let report = RunReport(manifest: sandbox.run.manifest, latest: ["S24-SAMPLE": faulted])
        let exported = try RedactedExport.export(report.rows, scanner: CanaryScanner(homeDirectory: nil))
        checks.expect(
            report.rows.first?.faults == ["lose-reply-after-apply"]
                && String(decoding: exported, as: UTF8.self).contains("lose-reply-after-apply"),
            "faulted rows stay labelled in reports and exports")
        return checks.outcome(expected: "faults never reach live runs or live targets", context: context)
    }

    static let redaction = S24Case(
        "S24-REDACTION", "Redaction canaries and allowlisted export",
        procedure: "Plant synthetic canaries, tokens, owner text and local paths in result rows; the export must be"
            + " refused for each, and a clean export must contain only allowlisted fields."
    ) { context in
        var checks = Checks()
        let token = "LISA-CANARY-" + PairedObservation.newCorrelation()
        let synthetic = PairedObservation.newCorrelation()
        let scanner = CanaryScanner(registered: [synthetic], homeDirectory: "/home/synthetic-owner")
        func row(_ observed: String) -> ResultRow {
            ResultRow(
                run: "r-1", caseID: "S24-SAMPLE", requirements: ["DEV-02"], scenarios: ["S-24"], revision: "s-24",
                command: "lisa-verify run --state /home/synthetic-owner/state", inputDigest: "", executor: .agent,
                prerequisites: [], date: HarnessClock.timestamp(), build: "b", os: "o", mode: .fixture,
                expected: "e", observed: observed, status: .pass, level: .harnessReady,
                evidence: [EvidenceReference(location: "/home/synthetic-owner/evidence.json", sha256: "00")],
                blocker: nil, retest: "r", faults: [])
        }
        for (observed, name) in [
            ("value \(token)", "planted canary"), ("token \(synthetic)", "registered synthetic token"),
            ("text lisa-pair:4:abc:00000000", "owner invitation text"), ("-----BEGIN PRIVATE KEY-----", "PEM key"),
            ("Authorization: Bearer abc", "bearer header"), ("see /home/synthetic-owner/x", "local path"),
        ] {
            let kind = await errorKind { _ = try RedactedExport.export([row(observed)], scanner: scanner) }
            checks.expect(kind == .redactionRefused, "\(name) blocks the export")
        }
        let clean = try RedactedExport.export([row("12 checks held")], scanner: scanner)
        let decoded = try JSONSerialization.jsonObject(with: clean) as? [[String: Any]]
        let keys = Set(decoded?.first?.keys.map { $0 } ?? [])
        checks.expect(!keys.contains("command") && !keys.contains("evidence"), "commands and paths stay local")
        checks.expect(keys.contains("evidenceDigests") && keys.contains("status"), "allowlisted fields are exported")
        checks.expect(
            !String(decoding: clean, as: UTF8.self).contains("/home/synthetic-owner"), "no local path in the export")
        return checks.outcome(expected: "secret-bearing exports are refused", context: context)
    }

    static let reports = S24Case(
        "S24-REPORTS", "Reports",
        procedure: "Build a report from rows of every status; counts, missing cases and the table must agree with"
            + " the rows, and only R2-GOV-04 statuses may appear."
    ) { context in
        var checks = Checks()
        let ids = ResultStatus.allCases.indices.map { "CASE-\($0)" } + ["CASE-MISSING"]
        let manifest = RunManifest(
            runID: "r-report", created: HarnessClock.timestamp(), selection: Selection(), caseIDs: ids,
            listDigest: "d", catalogueDigest: "c", revision: "s-24", executor: .agent, command: "s-24")
        var latest = [String: ResultRow]()
        for (index, status) in ResultStatus.allCases.enumerated() {
            latest["CASE-\(index)"] = ResultRow(
                run: "r-report", caseID: "CASE-\(index)", requirements: ["DEV-02"], scenarios: ["S-24"],
                revision: "s-24", command: "c", inputDigest: "", executor: .agent, prerequisites: [], date: "d",
                build: "b", os: "o", mode: .fixture, expected: "e", observed: "o|pipe", status: status,
                level: status == .pass ? .harnessReady : .none, evidence: [], blocker: nil, retest: "r", faults: [])
        }
        let report = RunReport(manifest: manifest, latest: latest)
        checks.expect(report.selected == ids.count && report.rows.count == ResultStatus.allCases.count, "row count")
        checks.expect(report.missing == ["CASE-MISSING"] && !report.isComplete, "missing cases are listed")
        checks.expect(ResultStatus.allCases.allSatisfy { report.counts[$0.rawValue] == 1 }, "one row per status")
        checks.expect(Set(report.counts.keys) == Set(ResultStatus.allCases.map(\.rawValue)), "only GOV-04 statuses")
        let markdown = report.markdown
        checks.expect(ids.dropLast().allSatisfy { markdown.contains("| \($0) |") }, "every row is in the table")
        checks.expect(markdown.contains("o\\|pipe"), "table cells are escaped")
        return checks.outcome(expected: "reports agree with their rows", context: context)
    }

    static let consent = S24Case(
        "S24-CONSENT", "Consent to the exact list and fresh confirmation for new actions",
        procedure: "In a live-mode run against a controlled disposable target, refuse actions without consent, with a"
            + " wrong phrase and after the list changed; accept after fresh confirmation of the new list."
    ) { context in
        var checks = Checks()
        let sandbox = try Sandbox.make(context, name: "consent", mode: .live)
        let first = sandbox.action("first")
        let added = sandbox.action("added")
        let planA = try ActionPlan(actions: [first])
        let planB = try ActionPlan(actions: [first, added])
        checks.expect(
            await errorKind { _ = try await sandbox.runner([first]).perform(first, on: sandbox.target) } == .consent,
            "no consent, no action")
        checks.expect(
            await errorKind { _ = try ConsentRecord(plan: planA, phrase: "yes") } == .consent, "the phrase must match")
        let consentA = try ConsentRecord(plan: planA, phrase: ConsentRecord.expectedPhrase(for: planA))
        let accepted = try await sandbox.runner([first], consent: consentA).perform(first, on: sandbox.target)
        checks.expect({ if case .accepted = accepted { true } else { false } }(), "the consented action runs")
        let stale = try sandbox.runner([first, added], consent: consentA)
        checks.expect(
            await errorKind { _ = try await stale.perform(added, on: sandbox.target) } == .consent, "new action")
        checks.expect(planA.digest != planB.digest, "a changed list has a new digest")
        let consentB = try ConsentRecord(plan: planB, phrase: ConsentRecord.expectedPhrase(for: planB))
        let fresh = try await sandbox.runner([first, added], consent: consentB).perform(added, on: sandbox.target)
        checks.expect({ if case .accepted = fresh { true } else { false } }(), "fresh confirmation allows it")
        checks.expect(await sandbox.target.state().deliveries == 2, "exactly the two consented deliveries")
        return checks.outcome(expected: "every live action is covered by consent to the current list", context: context)
    }

    static let quietPaths = S24Case(
        "S24-QUIET", "No implicit sends; scoped cleanup planning",
        procedure: "Run preflight and plan cleanup next to a controlled target: neither may deliver anything. Cleanup"
            + " planning must stay inside the run directory and refuse runs with uncertain actions. The harness never"
            + " executes the removal during S-24."
    ) { context in
        var checks = Checks()
        let sandbox = try Sandbox.make(context, name: "quiet")
        let preflight = Preflight.run(
            stateDirectory: sandbox.store.stateDirectory, fixtures: context.fixtures, mode: .fixture)
        checks.expect(preflight.contains { $0.name == "egress" && $0.status == .pass }, "fixture mode has no egress")
        checks.expect(preflight.contains { $0.name == "fixtures" && $0.status == .pass }, "fixtures match the manifest")
        let action = sandbox.action("quiet")
        _ = try await sandbox.runner([action]).perform(action, on: sandbox.target)
        let plan = try ScopedCleanup.plan(for: sandbox.run, store: sandbox.store)
        checks.expect(
            !plan.removals.isEmpty && plan.removals.allSatisfy { !$0.hasPrefix("/") && !$0.contains("..") },
            "cleanup lists only paths inside the run")
        checks.expect(plan.removals.contains("ledger.jsonl") && plan.removals.contains("manifest.json"), "run files")
        let uncertain = try Sandbox.make(
            context, name: "quiet-uncertain", faults: [.loseReplyAfterApply, .unobservable])
        let risky = uncertain.action("risky")
        _ = await errorKind { _ = try await uncertain.runner([risky]).perform(risky, on: uncertain.target) }
        checks.expect(
            await errorKind { _ = try ScopedCleanup.plan(for: uncertain.run, store: uncertain.store) }
                == .cleanupRefused,
            "cleanup refuses a run with an uncertain action")
        checks.expect(await sandbox.target.state().deliveries == 1, "preflight and planning sent nothing")
        return checks.outcome(
            expected: "preflight and cleanup planning have no effects outside the run", context: context)
    }
}
