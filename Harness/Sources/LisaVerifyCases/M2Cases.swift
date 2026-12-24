// M2 component cases (R2 plan §9 M2, §12): the production merge reducer, replica store and sync engine, on real
// SQLite files inside each case's scratch directory, with synthetic identities and content. The reference ledger
// below only orders decisions the way Core will; it signs and verifies nothing. The statement case signs with a
// synthetic Core key. These cases are fixture evidence at the component level: they make no Core, Apple-platform or
// real-disk-exhaustion claim.

import Foundation
import LisaCrypto
import LisaMerge
import LisaReplicaStore
import LisaSyncEngine
import LisaSyncProtocol
import LisaTime
import LisaTrust
import LisaVerifyKit

public enum M2Suite {
    /// The M2 cases, in catalogue order.
    public static var cases: [any VerificationCase] {
        [ReplicaCustodyCase(), MergeConvergenceCase(), InstallationCase(), StatementCase()]
    }
}

/// 2026-01-01T00:00:00Z, the fixed synthetic instant.
let benchInstant: Int64 = 1_767_225_600_000

func benchReference(_ text: String) throws -> EntityReference { try EntityReference(text) }

func benchTask(_ title: String) -> [String: CanonicalValue] {
    ["priority": .string("normal"), "splittable": .boolean(false), "title": .string(title)]
}

/// The current values of `field`, in candidate order.
func benchValues(_ view: EntityView?, _ field: String = "title") -> [String] {
    (view?.state.fields[field]?.values ?? []).map { value in
        if case .set(.string(let text)) = value { return text }
        return "\(value)"
    }
}

/// One synthetic installation: its replica on a real file, its signing key and the writer of this launch.
final class BenchDevice {
    let dataset: DatasetID
    let installation = InstallationID.random()
    let key = SoftwareP256SigningKey()
    let path: String
    let capacity: ReplicaCapacity
    let head: RecoveryHeadReference
    private(set) var store: ReplicaStore
    private(set) var writer: WriterState

    init(
        dataset: DatasetID, epoch: RecoveryEpoch, in directory: URL, name: String,
        capacity: ReplicaCapacity = ReplicaCapacity()
    ) throws {
        self.dataset = dataset
        head = RecoveryHeadReference(epoch: epoch, confirmation: 0)
        path = directory.appendingPathComponent("\(name).sqlite").path
        self.capacity = capacity
        store = try ReplicaStore(path: path, dataset: dataset, installation: installation, capacity: capacity)
        writer = try store.startWriter(startedMilliseconds: benchInstant)
    }

    /// Opens the same file again as a new launch with a new writer.
    func relaunch(at milliseconds: Int64 = benchInstant + 1) throws {
        store = try ReplicaStore(path: path, dataset: dataset, installation: installation, capacity: capacity)
        writer = try store.startWriter(startedMilliseconds: milliseconds)
    }

    /// Signs an operation on task `id` against the current view. It depends on the item's creations and on every
    /// current candidate of the fields it observes.
    func sign(
        _ verb: SyncVerb, _ id: String, _ payload: [String: CanonicalValue] = [:], observing fields: [String] = [],
        operationID: OperationID = .random(), audit: Int64 = benchInstant
    ) async throws -> SignedOperation {
        let target = EntityKey(.task, try benchReference(id))
        let preparation = try store.prepare(writer: writer.incarnation, entity: target)
        let state = preparation.view?.state
        var dependencies = Set<DependencyReference>()
        for creation in state?.creations ?? [] {
            dependencies.insert(DependencyReference(operation: creation.operation, digest: creation.digest))
        }
        var observed = [ObservedField]()
        for field in fields {
            let candidates = state?.fields[field]?.candidates ?? []
            guard !candidates.isEmpty else { continue }
            observed.append(try ObservedField(field: field, versions: candidates.map(\.operation)))
            for candidate in candidates {
                dependencies.insert(DependencyReference(operation: candidate.operation, digest: candidate.digest))
            }
        }
        let body = try OperationBody(
            dataset: dataset,
            dot: Dot(origin: installation, incarnation: writer.incarnation, sequence: preparation.sequence),
            operationID: operationID, type: OperationType(.task, verb), entityID: target.id, payload: .object(payload),
            dependencies: dependencies.sorted { $0.operation < $1.operation }, observed: observed, policyVersion: 1,
            auditMilliseconds: audit, signerKeyID: KeyID(key.publicKey), recoveryHead: head)
        return try await SignedMessage.sign(body, with: key)
    }

    /// Signs and durably commits a local operation; it returns only after the commit.
    @discardableResult
    func save(
        _ verb: SyncVerb, _ id: String, _ payload: [String: CanonicalValue] = [:], observing fields: [String] = [],
        audit: Int64 = benchInstant
    ) async throws -> SignedOperation {
        let operation = try await sign(verb, id, payload, observing: fields, audit: audit)
        _ = try store.commitLocal(operation, writer: writer.incarnation, savedMilliseconds: audit)
        return operation
    }

    /// Takes `operations` from a nearby peer, then releases what they unblocked.
    func take(_ operations: [SignedOperation]) throws -> [ReceiveOutcome] {
        let outcomes = try operations.map { try store.receive($0, source: .peer, receivedMilliseconds: benchInstant) }
        while try store.releaseDependents() {}
        return outcomes
    }

    func view(_ id: String) throws -> EntityView? { try store.entity(EntityKey(.task, try benchReference(id))) }

    func summary(_ operation: SignedOperation) throws -> StatusSummary? {
        try store.status(of: operation.body.operationID)?.summary
    }
}

/// Orders accepted operations the way Core will for these cases: a decision record, then the entity's reduced state
/// or its tombstone at the next position. It signs nothing and verifies nothing.
final class ReferenceLedger {
    let epoch: RecoveryEpoch
    private(set) var position: Int64 = 0
    private(set) var records = [ChangeRecord]()
    private var accepted = [EntityKey: [MergeOperation]]()
    private var directory = [OperationID: ReferencedOperation]()
    private var revisions = [EntityKey: Int64]()
    private var removed = Set<EntityKey>()

    init(epoch: RecoveryEpoch) { self.epoch = epoch }

    func accept(_ operations: SignedOperation...) throws {
        for operation in operations {
            let body = operation.body
            let target = EntityKey(body.type.entity, body.entityID)
            try append(
                .decision(
                    operation: body.operationID, digest: body.digest, dot: body.dot, outcome: .accepted, conflicts: []))
            let merge = MergeOperation(body)
            directory[merge.id] = ReferencedOperation(merge, target: target)
            if body.type.verb == .delete {
                removed.insert(target)
                try append(
                    .tombstone(
                        type: target.type, id: target.id, deletion: body.operationID, deletionDigest: body.digest))
                continue
            }
            guard !removed.contains(target) else { continue }
            accepted[target, default: []].append(merge)
            revisions[target, default: 0] += 1
            let state = EntityReducer.reduce(
                target, operations: accepted[target] ?? [], directory: OperationIndex(directory)
            ).state
            try append(
                .entity(type: target.type, id: target.id, revision: revisions[target] ?? 1, state: state.canonical))
        }
    }

    private func append(_ content: ChangeRecord.Content) throws {
        position += 1
        records.append(try ChangeRecord(position: LogPosition(position), content: content))
    }

    /// The incremental page after `after`, through the current position.
    func batch(after: Int64) throws -> VerifiedPage {
        VerifiedPage(
            epoch: epoch, scope: "all", after: try LogPosition(after), through: try LogPosition(position),
            cut: try LogPosition(position),
            headerDigest: Digest256.of(Data("batch \(epoch.text) \(after) \(position)".utf8), purpose: .payload),
            records: records.filter { $0.position.value > after })
    }

    /// A consistent cut at the current position: the latest record of every entity, in pages of at most `size`
    /// records whose ranges are contiguous from zero to the cut.
    func snapshot(pageSize size: Int) throws -> [VerifiedPage] {
        var latest = [EntityKey: ChangeRecord]()
        for record in records {
            switch record.content {
            case .entity(let type, let id, _, _), .tombstone(let type, let id, _, _):
                latest[EntityKey(type, id)] = record
            case .removal, .decision: break
            }
        }
        let ordered = latest.values.sorted { $0.position < $1.position }
        var pages = [VerifiedPage]()
        var after: Int64 = 0
        var start = 0
        while after < position {
            let chunk = Array(ordered[start..<min(start + size, ordered.count)])
            start += chunk.count
            let through = start >= ordered.count ? position : chunk.last?.position.value ?? position
            pages.append(
                VerifiedPage(
                    epoch: epoch, scope: "all", after: try LogPosition(after), through: try LogPosition(through),
                    cut: try LogPosition(position),
                    headerDigest: Digest256.of(
                        Data("page \(epoch.text) \(position) \(after) \(through)".utf8), purpose: .payload),
                    records: chunk))
            after = through
        }
        return pages
    }
}

/// Runs `body`, recording a thrown error as a failed check instead of ending the case.
func benchRun(_ checks: inout Checks, _ name: String, _ body: (inout Checks) async throws -> Void) async {
    do {
        try await body(&checks)
    } catch {
        checks.expect(false, "\(name) ran without an unexpected error (\(error))")
    }
}

func benchDescriptor(
    _ id: String, _ title: String, scenarios: [String], requirements: [String], procedure: String
) -> CaseDescriptor {
    CaseDescriptor(
        id: id, title: title, session: "M2-REPLICAS", scenarios: scenarios, requirements: requirements,
        milestone: "M2", modes: [.fixture], executor: .agent, level: .fixturePass,
        effects: ["run-directory files", "SQLite databases in the case directory"], procedure: procedure,
        retest:
            "lisa-verify run --session M2-REPLICAS after any change to LisaMerge, LisaReplicaStore or LisaSyncEngine")
}

// MARK: Custody, identity, dependencies and storage pressure

struct ReplicaCustodyCase: VerificationCase {
    let descriptor = benchDescriptor(
        "M2-REPLICA", "Replica custody, operation identity, dependency order and storage pressure",
        scenarios: ["L03", "L05", "L06", "L15", "L18", "L33"],
        requirements: ["DATA-01", "DATA-02", "SYNC-02", "SYNC-04", "TRUST-03", "LIMIT-02"],
        procedure: """
            Saves tasks on a replica file and opens it again as a new launch; restores a copy of the file; replays an \
            operation ID with other content; delivers a dependent edit before its creation; shares custody with a \
            peer; fills a replica bounded to a few pages until a save is refused. Expects every reported save to \
            survive, a new writer for every launch, identity reuse refused, the edit released only after its \
            creation, peer custody never shown as committed and no refused save reported.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        let dataset = DatasetID.random()
        let epoch = RecoveryEpoch.random()
        let directory = context.scratch
        await benchRun(&checks, "custody") { checks in
            let a = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "custody-a")
            var saved = [SignedOperation]()
            for index in 1...5 { saved.append(try await a.save(.create, "t\(index)", benchTask("Task \(index)"))) }
            let first = a.writer.incarnation
            // L03, DATA-01: a reported save survives the next launch, which takes a new writer.
            try a.relaunch()
            checks.expect(
                try saved.allSatisfy { try a.summary($0) == .savedOnThisDevice },
                "L03 every reported save is held after a relaunch")
            checks.expect(
                try a.store.visibleEntities(of: .task, limit: 100).count == 5, "L03 the five tasks are visible")
            checks.expect(
                a.writer.incarnation != first && a.writer.predecessor == first
                    && a.writer.predecessorLastSequence == 5,
                "L18 a relaunch takes a new writer naming the last durable sequence")
            // L18: a restored copy of the file never continues an earlier writer's counter.
            _ = try a.store.checkpoint(truncate: true)
            let copy = directory.appendingPathComponent("custody-a-restored.sqlite").path
            try FileManager.default.copyItem(atPath: a.path, toPath: copy)
            let restored = try ReplicaStore(path: copy, dataset: dataset, installation: a.installation)
            let restoredWriter = try restored.startWriter(startedMilliseconds: benchInstant + 2)
            let next = try restored.prepare(writer: restoredWriter.incarnation, entity: nil)
            checks.expect(
                restoredWriter.incarnation != first && restoredWriter.incarnation != a.writer.incarnation
                    && next.sequence == 1,
                "L18 a restored copy starts a new writer at sequence 1")
            // L05: an operation ID reused with other content is refused and recorded; the original stays.
            let b = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "custody-b")
            let original = saved[0]
            checks.expect(try b.take([original]) == [.stored(ready: true)], "L05 a peer copy is taken into custody")
            checks.expect(try b.take([original]) == [.duplicate], "L05 an identical copy is a duplicate")
            let reuse = try await a.sign(
                .create, "t1-other", benchTask("Other content"), operationID: original.body.operationID)
            checks.expect(try b.take([reuse]) == [.identityConflict], "L05 a reused ID with other content is refused")
            checks.expect(
                try !b.store.identityEvents().isEmpty && benchValues(b.view("t1")) == ["Task 1"],
                "L05 the refusal is recorded and the original content stays")
            // L06: an edit delivered before its creation waits, then applies once the creation arrives.
            let created = try await a.save(.create, "t9", benchTask("Before"))
            let edited = try await a.save(.update, "t9", ["title": .string("After")], observing: ["title"])
            checks.expect(try b.take([edited]) == [.stored(ready: false)], "L06 an early edit is held, not applied")
            checks.expect(
                try b.view("t9")?.visible != true && b.summary(edited) == .waitingForDependencies,
                "L06 the waiting edit shows as waiting for dependencies")
            _ = try b.take([created])
            checks.expect(
                try benchValues(b.view("t9")) == ["After"], "L06 the edit applies once its creation is held")
            // L15, SYNC-04: peer custody never shows as committed; only a ledger decision does.
            try a.store.markShared([created.body.operationID])
            checks.expect(
                try a.summary(created) == .sharedWithNearbyDevice && b.summary(created) != .committed,
                "L15 custody shared with a peer is not a commit on either side")
            let ledger = ReferenceLedger(epoch: epoch)
            try ledger.accept(created)
            _ = try a.store.applyBatch(try ledger.batch(after: 0))
            checks.expect(try a.summary(created) == .committed, "L15 only the installed decision commits")
        }
        await benchRun(&checks, "pressure") { checks in
            // L33, DATA-02, LIMIT-02: a bounded replica refuses a save it cannot keep and never reports one.
            let small = try BenchDevice(
                dataset: dataset, epoch: epoch, in: directory, name: "pressure",
                capacity: ReplicaCapacity(maximumPages: 220, reservePages: 40))
            var reported = [SignedOperation]()
            var refusal: Error?
            var attempted: SignedOperation?
            for index in 1...2_000 {
                let operation = try await small.sign(
                    .create, "p\(index)", benchTask(String(repeating: "x", count: 480)))
                attempted = operation
                do {
                    _ = try small.store.commitLocal(
                        operation, writer: small.writer.incarnation, savedMilliseconds: benchInstant)
                    reported.append(operation)
                } catch {
                    refusal = error
                    break
                }
            }
            checks.expect(!reported.isEmpty, "L33 saves fit until the bound")
            checks.expect(
                (refusal as? ReplicaError) == .insufficientStorage,
                "L33 the next save is refused as insufficient storage")
            try small.relaunch()
            checks.expect(
                try reported.allSatisfy { try small.summary($0) == .savedOnThisDevice },
                "L33 every reported save survives a relaunch")
            if let attempted {
                checks.expect(
                    try small.store.status(of: attempted.body.operationID) == nil, "L33 the refused save left nothing")
            }
        }
        return checks.outcome(
            expected: "every reported save survives; identity, dependency, custody and storage rules hold",
            context: context)
    }
}

// MARK: Merge, deletion, permutations and clock skew

struct MergeConvergenceCase: VerificationCase {
    let descriptor = benchDescriptor(
        "M2-MERGE", "Independent edits merge, deletes do not resurrect, permutations converge, clocks decide nothing",
        scenarios: ["L07", "L10", "L11", "L35"], requirements: ["SYNC-06", "SYNC-07", "DATA-05"],
        procedure: """
            Two replicas edit different and then the same field of one task concurrently and exchange operations; a \
            delete races an edit in both decision orders; three new replicas receive one concurrent operation set in \
            different orders; two concurrent renames carry audit times days apart. Expects both independent edits, \
            both same-field candidates, no resurrection and no read or search of a deleted item's text, identical \
            states in every order and no clock-chosen winner.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        let dataset = DatasetID.random()
        let epoch = RecoveryEpoch.random()
        let directory = context.scratch
        await benchRun(&checks, "merge") { checks in
            let a = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "merge-a")
            let b = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "merge-b")
            let created = try await a.save(.create, "t1", benchTask("Plan"))
            _ = try b.take([created])
            // L07: independent fields both apply; the same field keeps both candidates.
            let title = try await a.save(.update, "t1", ["title": .string("Plan the trip")], observing: ["title"])
            let notes = try await b.save(.update, "t1", ["notes": .string("Bring maps")], observing: ["notes"])
            _ = try a.take([notes])
            _ = try b.take([title])
            let (fromA, fromB) = (try a.view("t1"), try b.view("t1"))
            checks.expect(
                benchValues(fromA) == ["Plan the trip"] && benchValues(fromA, "notes") == ["Bring maps"]
                    && fromA?.state == fromB?.state,
                "L07 independent field edits merge to the same state on both replicas")
            let renameA = try await a.save(.update, "t1", ["title": .string("Trip A")], observing: ["title"])
            let renameB = try await b.save(.update, "t1", ["title": .string("Trip B")], observing: ["title"])
            _ = try a.take([renameB])
            _ = try b.take([renameA])
            let (renamedA, renamedB) = (try a.view("t1"), try b.view("t1"))
            checks.expect(
                Set(benchValues(renamedA)) == ["Trip A", "Trip B"] && renamedA?.state == renamedB?.state,
                "L07 concurrent same-field edits keep both candidates on both replicas")
            // L10: a delete racing an edit never lets the edit resurrect the item, in either decision order.
            for (index, deleteFirst) in [true, false].enumerated() {
                let id = "d\(index)"
                let item = try await a.save(.create, id, benchTask("Doomed \(index)"))
                _ = try b.take([item])
                let ledger = ReferenceLedger(epoch: epoch)
                try ledger.accept(item)
                let delete = try await a.save(.delete, id)
                let edit = try await b.save(.update, id, ["title": .string("Edited")], observing: ["title"])
                if deleteFirst { try ledger.accept(delete, edit) } else { try ledger.accept(edit, delete) }
                for device in [a, b] {
                    let fresh = try BenchDevice(
                        dataset: dataset, epoch: epoch, in: directory,
                        name: "merge-\(index)-\(device === a ? "a" : "b")")
                    _ = try fresh.take([item, delete, edit])
                    _ = try fresh.store.applyBatch(try ledger.batch(after: 0))
                    checks.expect(
                        try fresh.view(id)?.visible != true
                            && fresh.store.isTombstoned(EntityKey(.task, benchReference(id))),
                        "L10 \(deleteFirst ? "delete first" : "edit first"): the item stays deleted")
                    checks.expect(
                        try benchValues(fresh.view(id)).isEmpty && fresh.store.search("Doomed").isEmpty
                            && fresh.store.search("Edited").isEmpty,
                        "L10 \(deleteFirst ? "delete first" : "edit first"): no read or search returns its text")
                }
            }
            // L11: every delivery order converges, including edits that arrive before their creation.
            let source = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "perm-source")
            let other = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "perm-other")
            let base = try await source.save(.create, "p1", benchTask("Base"))
            _ = try other.take([base])
            let set = [
                base,
                try await source.save(.update, "p1", ["title": .string("Source title")], observing: ["title"]),
                try await other.save(.update, "p1", ["title": .string("Other title")], observing: ["title"]),
                try await other.save(.update, "p1", ["notes": .string("Other notes")], observing: ["notes"]),
            ]
            let orders = [[0, 1, 2, 3], [3, 2, 1, 0], [2, 0, 3, 1], [1, 3, 0, 2]]
            var views = [EntityView?]()
            for (index, order) in orders.enumerated() {
                let replica = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "perm-\(index)")
                for position in order { _ = try replica.take([set[position]]) }
                views.append(try replica.view("p1"))
            }
            checks.expect(
                views.allSatisfy { $0 != nil && $0?.state == views[0]?.state }
                    && Set(benchValues(views[0])) == ["Source title", "Other title"]
                    && benchValues(views[0], "notes") == ["Other notes"],
                "L11 four delivery orders, edits before creation included, converge to one state")
            // L35: audit times days apart do not pick a winner.
            let early = try await a.save(
                .update, "t1", ["title": .string("Early clock")], observing: ["title"],
                audit: benchInstant - 6 * 3_600_000)
            let late = try await b.save(
                .update, "t1", ["title": .string("Late clock")], observing: ["title"],
                audit: benchInstant + 3 * 86_400_000)
            _ = try a.take([late])
            _ = try b.take([early])
            let (skewedA, skewedB) = (try a.view("t1"), try b.view("t1"))
            checks.expect(
                Set(benchValues(skewedA)) == ["Early clock", "Late clock"] && skewedA?.state == skewedB?.state,
                "L35 skewed clocks keep both candidates and the same state everywhere")
        }
        return checks.outcome(
            expected: "edits merge, deletes hold, every order converges and clocks decide nothing", context: context)
    }
}

// MARK: Batches and staged snapshots

struct InstallationCase: VerificationCase {
    let descriptor = benchDescriptor(
        "M2-INSTALL", "Batches continue the cursor; an interrupted snapshot keeps the previous view and pending work",
        scenarios: ["L12"], requirements: ["SYNC-05"],
        procedure: """
            Installs a ledger batch, then stages a later snapshot cut in pages, relaunches the replica midway and \
            finishes the installation. Expects the previous view and a pending local save to survive the \
            interruption, the published view to equal the ledger's, the pending save to remain, and skipped or \
            rewinding pages to be refused.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        let dataset = DatasetID.random()
        let epoch = RecoveryEpoch.random()
        let directory = context.scratch
        await benchRun(&checks, "install") { checks in
            let ledger = ReferenceLedger(epoch: epoch)
            let a = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "install-a")
            let b = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "install-b")
            var created = [SignedOperation]()
            for index in 1...6 { created.append(try await a.save(.create, "t\(index)", benchTask("Task \(index)"))) }
            for operation in created { try ledger.accept(operation) }
            let skipping = try ledger.batch(after: 3)
            checks.expect(
                (try? b.store.applyBatch(skipping)) == nil, "SYNC-05 a batch that skips past the cursor is refused")
            let first = try ledger.batch(after: 0)
            checks.expect(
                try b.store.applyBatch(first) == .installed(through: first.through.value),
                "SYNC-05 a batch from the cursor installs")
            // Core moves on: a rename and a delete. B saves pending local work meanwhile.
            let renamed = try await a.save(.update, "t1", ["title": .string("Renamed")], observing: ["title"])
            let deleted = try await a.save(.delete, "t2")
            try ledger.accept(renamed, deleted)
            let pending = try await b.save(.update, "t3", ["notes": .string("Pending note")])
            let pages = try ledger.snapshot(pageSize: 2)
            checks.expect(pages.count >= 3, "L12 the cut spans several pages")
            _ = try b.store.stagePage(pages[0], startedMilliseconds: benchInstant)
            _ = try b.store.stagePage(pages[1], startedMilliseconds: benchInstant)
            // L12: an interruption keeps the previous view and the pending save.
            try b.relaunch()
            checks.expect(
                try b.store.stagingStatus()?.pages == 2 && benchValues(b.view("t1")) == ["Task 1"]
                    && b.view("t2")?.visible == true,
                "L12 an interrupted installation keeps the previous view")
            checks.expect(try b.summary(pending) == .savedOnThisDevice, "L12 pending local work survives staging")
            for page in pages.dropFirst(2) { _ = try b.store.stagePage(page, startedMilliseconds: benchInstant) }
            while try b.store.projectStaging() > 0 {}
            checks.expect(
                try b.store.publishStaged() == .published(cut: ledger.position), "L12 the completed cut publishes")
            checks.expect(
                try benchValues(b.view("t1")) == ["Renamed"] && b.view("t2")?.visible != true
                    && b.store.position().cursor == ledger.position,
                "L12 the published view is the ledger's cut")
            checks.expect(
                try b.summary(pending) == .savedOnThisDevice && benchValues(b.view("t3"), "notes") == ["Pending note"],
                "L12 the pending save stays applied over the new base")
            let older = VerifiedPage(
                epoch: epoch, scope: "all", after: try LogPosition(0), through: try LogPosition(2),
                cut: try LogPosition(2), headerDigest: Digest256.of(Data("older cut".utf8), purpose: .payload),
                records: [])
            checks.expect(
                (try? b.store.stagePage(older, startedMilliseconds: benchInstant)) == nil,
                "SYNC-05 an older cut never rewinds the installed view")
        }
        return checks.outcome(
            expected: "batches continue the cursor; interrupted snapshots keep the old view and pending work",
            context: context)
    }
}

// MARK: Core statements and trust freshness

struct StatementCase: VerificationCase {
    let descriptor = CaseDescriptor(
        id: "M2-STATEMENTS", title: "Core statements and trust freshness in the replica engine", session: "M2-REPLICAS",
        scenarios: ["L15", "L16"], requirements: ["SYNC-03", "TRUST-03"], milestone: "M2", modes: [.fixture],
        executor: .agent, level: .fixturePass,
        effects: ["run-directory files", "SQLite databases in the case directory"],
        procedure: """
            Signs a synthetic roster, receipts, dependency waits and change batches with a synthetic Core key and \
            checks them with the production verification, then drives the sync engine between two enrolled \
            replicas. Expects genuine statements to verify and wrong digests, keys, epochs, scopes and cursors to be \
            refused; expired or unreliable trust to stop peer exchange while local saves continue; and a relayed \
            receipt older than the position installed at save (R2-DEC-09) to be refused.
            """,
        retest: "lisa-verify run --session M2-REPLICAS after any change to LisaTrust or LisaSyncEngine")

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "statements") { checks in
            let dataset = DatasetID.random()
            let epoch = RecoveryEpoch.random()
            let core = SoftwareP256SigningKey()
            let directory = context.scratch
            let a = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "statements-a")
            let b = try BenchDevice(dataset: dataset, epoch: epoch, in: directory, name: "statements-b")
            let maximumAge: Int64 = 30 * 86_400
            let members = try [a, b].map { device in
                try RosterMember(
                    installation: device.installation, device: MemberDeviceID.random(), deviceClass: .iphone,
                    name: "Synthetic \(device === a ? "A" : "B")", status: .active, revokedAt: nil,
                    signingKeys: [KeyValidity(key: device.key.publicKey, from: .origin, until: nil)],
                    transportLeaves: [], exportKey: nil, capabilities: [])
            }
            let roster = try RosterBody(
                dataset: dataset, epoch: epoch, headConfirmation: 0, version: 1, position: LogPosition(0),
                issuedMilliseconds: benchInstant, maximumAgeSeconds: maximumAge, policyVersion: 1, capabilities: [],
                core: CoreDescriptor(
                    origin: "https://core.lisa.test:8443",
                    signingKeys: [KeyValidity(key: core.publicKey, from: .origin, until: nil)],
                    tlsPins: [Data(repeating: 9, count: 32)], exportKey: SoftwareP256SigningKey().publicKey),
                members: members.sorted { $0.installation < $1.installation }, signerKeyID: KeyID(core.publicKey))
            let trust = try TrustEvaluator.establish(
                anchor: core.publicKey, dataset: dataset,
                update: TrustUpdate(
                    roster: await SignedMessage.sign(roster, with: core), continuity: [], recoveryHead: nil))
            // Receipts: the genuine one verifies; another digest, key or epoch is refused.
            let operation = try await a.save(.create, "t1", benchTask("Statement subject"))
            func receipt(
                digest: Digest256? = nil, key: SoftwareP256SigningKey = core, epoch receiptEpoch: RecoveryEpoch? = nil,
                position: Int64 = 1
            ) async throws -> SignedReceipt {
                try await SignedMessage.sign(
                    ReceiptBody(
                        dataset: dataset, epoch: receiptEpoch ?? epoch, operationID: operation.body.operationID,
                        operationDigest: digest ?? operation.body.digest, outcome: .accepted,
                        position: LogPosition(position), issuedMilliseconds: benchInstant,
                        signerKeyID: KeyID(key.publicKey)), with: key)
            }
            func refused(_ body: () throws -> Void) -> Bool {
                do {
                    try body()
                    return false
                } catch { return true }
            }
            let genuine = try await receipt()
            checks.expect(
                (try? CoreStatementVerification.receipt(genuine, for: operation.body, trust: trust)) != nil,
                "SYNC-03 a genuine receipt verifies")
            let otherDigest = try await receipt(digest: Digest256.of(Data("other".utf8), purpose: .payload))
            let otherKey = try await receipt(key: SoftwareP256SigningKey())
            let otherEpoch = try await receipt(epoch: RecoveryEpoch.random())
            checks.expect(
                refused { _ = try CoreStatementVerification.receipt(otherDigest, for: operation.body, trust: trust) }
                    && refused {
                        _ = try CoreStatementVerification.receipt(otherKey, for: operation.body, trust: trust)
                    }
                    && refused {
                        _ = try CoreStatementVerification.receipt(otherEpoch, for: operation.body, trust: trust)
                    },
                "L16 receipts with another digest, signer or epoch are refused")
            // Dependency waits are current-epoch statements.
            func wait(_ waitEpoch: RecoveryEpoch) async throws -> SignedDependencyWait {
                try await SignedMessage.sign(
                    DependencyWaitBody(
                        dataset: dataset, epoch: waitEpoch, operationID: operation.body.operationID,
                        operationDigest: operation.body.digest, missing: [OperationID.random()],
                        observedMilliseconds: benchInstant, signerKeyID: KeyID(core.publicKey)), with: core)
            }
            let currentWait = try await wait(epoch)
            let staleWait = try await wait(RecoveryEpoch.random())
            checks.expect(
                (try? CoreStatementVerification.dependencyWait(currentWait, for: operation.body, trust: trust)) != nil
                    && refused {
                        _ = try CoreStatementVerification.dependencyWait(staleWait, for: operation.body, trust: trust)
                    },
                "SYNC-03 a dependency wait verifies only in the current epoch")
            // Batches continue the cursor exactly, in the agreed scope and epoch.
            func batch(scope: String = "all", after: Int64 = 0, epoch batchEpoch: RecoveryEpoch? = nil) async throws
                -> ChangeBatch
            {
                let records = [
                    try ChangeRecord(
                        position: LogPosition(after + 1),
                        content: .decision(
                            operation: operation.body.operationID, digest: operation.body.digest,
                            dot: operation.body.dot, outcome: .accepted, conflicts: []))
                ].map(\.canonical)
                let header = try ChangeBatchHeader(
                    dataset: dataset, epoch: batchEpoch ?? epoch, scope: scope, after: LogPosition(after),
                    through: LogPosition(after + 1), cut: LogPosition(after + 1), count: 1,
                    recordsDigest: ChangeBatch.digest(ofRecords: records), issuedMilliseconds: benchInstant,
                    signerKeyID: KeyID(core.publicKey))
                return try ChangeBatch(header: await SignedMessage.sign(header, with: core), records: records)
            }
            let good = try await batch()
            let skipped = try await batch(after: 4)
            let scoped = try await batch(scope: "work")
            let foreign = try await batch(epoch: RecoveryEpoch.random())
            let cursor = try LogPosition(0)
            checks.expect(
                (try? CoreStatementVerification.batch(good, scope: "all", after: cursor, trust: trust)) != nil,
                "SYNC-05 a batch continuing the cursor verifies")
            checks.expect(
                refused { _ = try CoreStatementVerification.batch(skipped, scope: "all", after: cursor, trust: trust) }
                    && refused {
                        _ = try CoreStatementVerification.batch(scoped, scope: "all", after: cursor, trust: trust)
                    }
                    && refused {
                        _ = try CoreStatementVerification.batch(foreign, scope: "all", after: cursor, trust: trust)
                    },
                "L16 batches that skip, change scope or come from another epoch are refused")
            // Freshness: fresh within the maximum age, expired after it, unknown when the clock reads early.
            let ageMilliseconds = maximumAge * 1_000
            checks.expect(
                trust.freshness(nowMilliseconds: benchInstant + 86_400_000)
                    == .fresh(
                        untilMilliseconds: benchInstant + ageMilliseconds)
                    && trust.freshness(nowMilliseconds: benchInstant + ageMilliseconds + 1)
                        == .expired(sinceMilliseconds: benchInstant + ageMilliseconds)
                    && trust.freshness(nowMilliseconds: benchInstant - 86_400_000) == .unreliableClock,
                "TRUST-03 trust is fresh, then expired, and unknown on an early clock")
            // The engine: stale trust stops peer exchange; local saves continue.
            let expiredClock = ManualWallClock(
                Date(timeIntervalSince1970: Double(benchInstant + ageMilliseconds + 60_000) / 1_000))
            let staleEngine = try SyncEngine(store: a.store, signer: a.key, trust: trust, clock: expiredClock)
            let inventory = PeerInventory(ranges: [], wanted: [], undecided: [])
            var exchangeRefused = false
            do { _ = try await staleEngine.offer(for: inventory, to: b.installation) } catch { exchangeRefused = true }
            let capture = try await staleEngine.save(
                LocalIntent(
                    OperationType(.task, .create), entity: try benchReference("t2"),
                    payload: .object(benchTask("Captured while stale"))))
            var captured = false
            if case .saved = capture { captured = true }
            checks.expect(exchangeRefused && captured, "TRUST-03 stale trust stops exchange but not capture")
            // R2-DEC-09: a relayed receipt that does not follow the position installed at save is refused.
            let ledger = ReferenceLedger(epoch: epoch)
            let earlier = try await a.save(.create, "t3", benchTask("Installed first"))
            try ledger.accept(earlier)
            _ = try a.store.applyBatch(try ledger.batch(after: 0))
            let floorSubject = try await a.save(.create, "t4", benchTask("Saved after the install"))
            let installed = try a.store.position().cursor
            let freshClock = ManualWallClock(Date(timeIntervalSince1970: Double(benchInstant + 60_000) / 1_000))
            let engine = try SyncEngine(store: a.store, signer: a.key, trust: trust, clock: freshClock)
            func relayed(_ position: Int64) async throws -> Data {
                try await SignedMessage.sign(
                    ReceiptBody(
                        dataset: dataset, epoch: epoch, operationID: floorSubject.body.operationID,
                        operationDigest: floorSubject.body.digest, outcome: .accepted, position: LogPosition(position),
                        issuedMilliseconds: benchInstant, signerKeyID: KeyID(core.publicKey)), with: core
                ).canonicalBytes
            }
            let early = try await engine.accept(
                PeerOffer(links: [], operations: [], receipts: [try await relayed(installed)]), from: b.installation)
            let afterEarly = try a.summary(floorSubject)
            checks.expect(
                early.refused == 1 && afterEarly != .committed,
                "L15 a relayed receipt at the save-time position is refused")
            let later = try await engine.accept(
                PeerOffer(links: [], operations: [], receipts: [try await relayed(installed + 1)]), from: b.installation
            )
            let afterLater = try a.summary(floorSubject)
            checks.expect(
                later.decisions == 1 && afterLater == .committed,
                "SYNC-03 a relayed receipt after that position commits the operation")
        }
        return checks.outcome(
            expected: "genuine statements verify, wrong ones and stale trust are refused, capture continues",
            context: context)
    }
}
