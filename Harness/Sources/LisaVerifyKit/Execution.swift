// Executing selected cases into durable result rows (R2 plan §10 and §13).

import Foundation
import LisaCrypto

/// What a case sees while it runs.
public struct CaseContext: Sendable {
    public let run: RunHandle
    public let fixtures: URL
    /// The case's own directory inside the run; fixture cases write nowhere else.
    public let scratch: URL
    public let environment: EnvironmentFacts
}

/// What a case reports.
public struct CaseOutcome: Sendable {
    public var status: ResultStatus
    public var expected: String
    public var observed: String
    public var inputDigest: String
    public var evidence: [EvidenceReference]
    public var blocker: String?
    public var faults: [String]

    public init(
        status: ResultStatus, expected: String, observed: String, inputDigest: String,
        evidence: [EvidenceReference] = [], blocker: String? = nil, faults: [String] = []
    ) {
        self.status = status
        self.expected = expected
        self.observed = observed
        self.inputDigest = inputDigest
        self.evidence = evidence
        self.blocker = blocker
        self.faults = faults
    }
}

/// One executable case.
public protocol VerificationCase: Sendable {
    var descriptor: CaseDescriptor { get }
    func execute(_ context: CaseContext) async -> CaseOutcome
}

extension VerificationCase {
    /// Writes `value` as the case's evidence file and returns its reference.
    public func recordEvidence<Value: Encodable>(_ value: Value, named name: String, in context: CaseContext)
        -> [EvidenceReference]
    {
        let url = context.scratch.appendingPathComponent(name)
        let data = StableJSON.encode(value, pretty: true)
        do {
            try DurableFile.write(data, to: url)
        } catch {
            return []
        }
        let relative = String(url.path.dropFirst(context.run.directory.path.count + 1))
        return [EvidenceReference(location: relative, sha256: Digests.sha256Hex(data))]
    }
}

/// Runs a manifest's cases in order and records one row per execution.
public struct CaseExecutor: Sendable {
    public let catalogue: CaseCatalogue
    let cases: [String: any VerificationCase]

    public init(cases: [any VerificationCase]) throws {
        catalogue = try CaseCatalogue(cases.map(\.descriptor))
        self.cases = Dictionary(uniqueKeysWithValues: cases.map { ($0.descriptor.id, $0) })
    }

    /// Creates a run for `selection`.
    public func createRun(
        in store: RunStore, selection: Selection, runID: String, revision: String, executor: Executor, command: String
    ) throws -> RunHandle {
        let chosen = try catalogue.select(selection)
        let manifest = RunManifest(
            runID: runID, created: HarnessClock.timestamp(), selection: selection, caseIDs: chosen.map(\.id),
            listDigest: StableJSON.digest(chosen), catalogueDigest: catalogue.digest, revision: revision,
            executor: executor, command: command)
        return try store.create(manifest)
    }

    /// Executes every case of the run that has no row yet (all of them on a fresh run) while holding the run lock.
    public func execute(
        _ run: RunHandle, fixtures: URL, command: String, progress: (ResultRow) -> Void = { _ in }
    ) async throws -> RunReport {
        let lock = try run.lock()
        defer { lock.release() }
        guard run.manifest.catalogueDigest == catalogue.digest else {
            throw HarnessError(.catalogue, "run \(run.manifest.runID) was created by a different case catalogue")
        }
        let environment = EnvironmentFacts.current()
        let done = try run.latestResults()
        for caseID in run.manifest.caseIDs where done[caseID] == nil {
            guard let item = cases[caseID] else { throw HarnessError(.catalogue, "case \(caseID) is not available") }
            let context = CaseContext(
                run: run, fixtures: fixtures, scratch: try run.scratch(for: caseID), environment: environment)
            let outcome = await item.execute(context)
            let descriptor = item.descriptor
            let row = ResultRow(
                run: run.manifest.runID, caseID: caseID, requirements: descriptor.requirements,
                scenarios: descriptor.scenarios, revision: run.manifest.revision, command: command,
                inputDigest: outcome.inputDigest, executor: run.manifest.executor,
                prerequisites: descriptor.prerequisites, date: HarnessClock.timestamp(), build: environment.build,
                os: environment.os, mode: run.manifest.mode, expected: outcome.expected, observed: outcome.observed,
                status: outcome.status, level: outcome.status == .pass ? descriptor.level : .none,
                evidence: outcome.evidence, blocker: outcome.blocker, retest: descriptor.retest, faults: outcome.faults)
            try run.append(row)
            progress(row)
        }
        return RunReport(manifest: run.manifest, latest: try run.latestResults())
    }
}
