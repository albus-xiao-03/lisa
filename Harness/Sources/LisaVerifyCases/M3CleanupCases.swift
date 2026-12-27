// M3 cleanup case (R2 plan §3.4, §9 M3; R2-DEC-45): once a deletion is committed, the item's content leaves the
// files of members' replicas and of Lisa Core, not only their views, and an owner's recorded v1 answer that showed the
// item is no longer replayed. Two enrolled members keep production replicas on real files and reach Core through the
// production engine and member link; the owner is a v1 client of the host's owner transport. Core is the real host in
// Core mode, in process (CoreBench.swift). A reader the case holds open on a database stands for another process's
// query: it may delay a truncating checkpoint, never cancel it.

import Foundation
import LisaAPIContract
import LisaHost
import LisaMerge
import LisaReplicaStore
import LisaRuntime
import LisaSQLite
import LisaSyncEngine
import LisaSyncProtocol
import LisaVerifyKit

/// A read transaction held open on a database file through a connection of its own, as another process's query
/// would hold one, until it is released.
struct BenchReader: Sendable {
    let database: SQLiteDatabase

    init(holding path: String) throws {
        database = try SQLiteDatabase(path: path, readOnly: true, create: false)
        try database.perform { session in
            try session.execute("BEGIN DEFERRED")
            _ = try session.query("SELECT COUNT(*) FROM sqlite_schema")
        }
    }

    func release() throws { try database.perform { try $0.execute("COMMIT") } }
}

/// The files under `directory` that hold `text` in any letter case, as paths relative to it. SQLite keeps text as
/// UTF-8, and the full-text index keeps its terms in lower case.
func files(under directory: URL, holdingText text: String) throws -> [String] {
    let needle = Data(text.lowercased().utf8)
    var found = [String]()
    let keys: [URLResourceKey] = [.isRegularFileKey]
    guard let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: keys) else {
        throw BenchFailure("cannot read \(directory.lastPathComponent)")
    }
    for case let url as URL in walker where try url.resourceValues(forKeys: Set(keys)).isRegularFile == true {
        let lowered = Data(try Data(contentsOf: url).map { (0x41...0x5A).contains($0) ? $0 | 0x20 : $0 })
        if lowered.range(of: needle) != nil { found.append(String(url.path.dropFirst(directory.path.count + 1))) }
    }
    return found
}

struct CleanupCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-CLEANUP", "Raw cleanup after a committed deletion", session: "M3-CORE", scenarios: ["S-19", "F-01"],
        requirements: ["SYNC-07"],
        procedure: """
            Opens a synthetic Lisa Core in process and enrolls two members, each with a replica on a real file in a \
            directory of its own. The owner creates a task over v1 whose title is a canary; one member renames it to a \
            second canary and Core decides the change; the other member receives both, then renames it offline to a \
            third canary that it never sends. The owner creates a second task titled with a fourth canary and cancels \
            it, which leaves a note quoting its title in today's plan where no entry of it remains. The first member \
            deletes both tasks and Core decides the deletions. Retries the owner's creation, runs Core's cycles with a \
            reader holding Core's database open and then without it, and reconciles the second member with a reader \
            holding its replica open and then without it; finally the owner discards the kept edit. Expects the \
            deletions held, then cleaned on the deleting member; the owner's retry answered 404 "the item was \
            deleted", marked as a replay, without the recorded body, and its request ID still bound to its request; a \
            blocked truncation reported and retried; no file of Core and no text of the owner's rundown holding any \
            canary; the unsent edit never sent and kept only as a recoverable edit; the replica's cleanup suppressed \
            while the reader blocks its checkpoint and cleaned once it is released; no file of either replica holding \
            the deleted text; and the kept edit's text gone from the files once discarded.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "cleanup") { checks in
            // Synthetic canaries, each a single search term: the owner's title, a member's decided rename, the other
            // member's rename that is never sent, and the title of a second task that the owner cancels.
            let ownerCanary = "Zqcanaryowner4f81"
            let macCanary = "Xkcanarymac72b3"
            let phoneCanary = "Wvcanaryphone93d7"
            let cancelCanary = "Qmcanarycancel61"

            let clock = benchClock()
            let core = try CoreBench(in: context.scratch, name: "core", clock: clock)
            let host = try core.open()
            defer { host.close() }
            let transports = BenchTransports(core: core)
            transports.attach(try core.deviceAPI(host))
            let macDirectory = context.scratch.appendingPathComponent("mac")
            let phoneDirectory = context.scratch.appendingPathComponent("iphone")
            for directory in [macDirectory, phoneDirectory] {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            let mac = try BenchReplica(
                try await CoreBench.enroll(host, name: "Cleanup Mac", clock: clock, transports: transports),
                name: "replica", in: macDirectory, clock: clock, transports: transports)
            let phone = try BenchReplica(
                try await CoreBench.enroll(
                    host, name: "Cleanup iPhone", deviceClass: .iphone, clock: clock, transports: transports),
                name: "replica", in: phoneDirectory, clock: clock, transports: transports)
            _ = try await mac.reconcile()
            _ = try await phone.reconcile()

            // The owner's v1 creation, a member's decided rename, and the other member's offline rename.
            let owner = LegacyClient(transport: host.ownerTransport, credential: nil)
            let request = TaskCreateRequest(title: "[Synthetic] \(ownerCanary)")
            let created = try await owner.send(.post, "/v1/tasks", requestID: "cleanup-task-0001", body: request)
            let task = try decodeV1(TaskDTO.self, created)
            let key = EntityKey(.task, try benchReference(task.id))
            // The owner cancels the second task: today's replanning notes under its title that it left the plan, a
            // generated text where no entry of the task remains.
            let errand = try decodeV1(
                TaskDTO.self,
                try await owner.send(
                    .post, "/v1/tasks", requestID: "cleanup-task-0002",
                    body: TaskCreateRequest(title: "[Synthetic] \(cancelCanary)")))
            let errandKey = EntityKey(.task, try benchReference(errand.id))
            let cancelled = try decodeV1(
                TaskDTO.self,
                try await owner.send(
                    .patch, "/v1/tasks/\(errand.id)", requestID: "cleanup-task-0003",
                    body: TaskPatchRequest(expectedRevision: errand.revision, status: .cancelled)))
            let planted = try decodeV1(
                RundownDTO.self, try await owner.send(.get, "/v1/rundown", query: ["date": "2026-01-01"]))
            let entries = planted.blocks.map(\.title) + planted.unscheduled.map(\.title)
            checks.expect(
                cancelled.status == .cancelled && planted.changes.contains { $0.contains(cancelCanary) }
                    && !entries.contains { $0.contains(cancelCanary) },
                "S-19 the owner's cancellation leaves a note quoting the task's title in today's plan, with no entry")
            _ = try await mac.reconcile()
            _ = try await phone.reconcile()
            _ = try await mac.save(
                .update, task.id, ["title": .string("[Synthetic] \(macCanary)")], observing: ["title"])
            let renamed = try await mac.reconcile()
            let received = try await phone.reconcile()
            let phoneTitles = try phone.titles(task.id)
            let phoneHeld = try [ownerCanary, macCanary, cancelCanary].map {
                try files(under: phoneDirectory, holdingText: $0)
            }
            let coreHeld = try [ownerCanary, macCanary, cancelCanary].map {
                try files(under: core.directory, holdingText: $0)
            }
            checks.expect(
                created.status == 201 && renamed.decided == 1 && received.pages > 0
                    && phoneTitles == ["[Synthetic] \(macCanary)"] && phoneHeld.allSatisfy { !$0.isEmpty }
                    && coreHeld.allSatisfy { !$0.isEmpty },
                "S-19 before the deletions the tasks' canaries are in the second member's files and in Core's")
            let edit = try await phone.save(
                .update, task.id, ["title": .string("[Synthetic] \(phoneCanary)")], observing: ["title"])

            // The first member deletes both tasks: held until Core decides, then committed and cleaned there.
            let deletion = try await mac.save(.delete, task.id)
            let errandDeletion = try await mac.save(.delete, errand.id)
            let heldStates = try [key, errandKey].map { try mac.store.deletionState(of: $0) }
            let deleted = try await mac.reconcile()
            let macStates = try [key, errandKey].map { try mac.store.deletionState(of: $0) }
            let deletionStatuses = try [deletion, errandDeletion].map { try mac.summary($0) }
            checks.expect(
                heldStates == [.held, .held] && deleted.decided == 2 && deletionStatuses == [.committed, .committed]
                    && macStates == [.cleaned, .cleaned],
                "F-01 the member's deletes are held until Core decides them, then committed and cleaned on that member")
            let macLeft = try [ownerCanary, macCanary, phoneCanary, cancelCanary].flatMap {
                try files(under: macDirectory, holdingText: $0)
            }
            // Core's change batches carry canonical states, not envelopes, so a member holds envelopes of its own
            // work only: here the rename, which took effect, so it is retired and not kept.
            checks.expect(
                deleted.retired == 1 && deleted.recoverable == 0 && !deleted.checkpointBlocked && macLeft.isEmpty,
                "S-19 the deleting member retires its work on the tasks and no file of its replica holds a canary")

            // The owner's recorded answer showed the task: its retry is answered as deleted, never replayed.
            let guarded = try await owner.send(.post, "/v1/tasks", requestID: "cleanup-task-0001", body: request)
            let read = try await owner.send(.get, "/v1/tasks/\(task.id)")
            checks.expect(
                guarded.status == 404 && isReplayed(guarded) && v1Error(guarded)?.code == .notFound
                    && v1Error(guarded)?.message == "the item was deleted"
                    && guarded.body.range(of: Data(ownerCanary.utf8)) == nil && read.status == 404,
                "S-19 the owner's retry of the creation answers 404 the item was deleted, marked Lisa-Replayed")

            // Core's cycle: a reader on Core's database blocks the log's truncation, which the next cycle completes.
            let coreDatabase = core.directory.appendingPathComponent("data").appendingPathComponent("lisa.sqlite")
            let coreReader = try BenchReader(holding: coreDatabase.path)
            let blockedCycle = await host.runtime.runOnce()
            try coreReader.release()
            let cycle = await host.runtime.runOnce()
            checks.expect(
                blockedCycle.problem?.contains("a reader keeps Core's write-ahead log from being truncated") == true
                    && cycle.problem == nil,
                "S-19 a reader delays Core's log truncation after the deletion and the next cycle completes it")
            // The owner's rundown is read first, so that the files are searched after anything it writes.
            let deletedTexts = [ownerCanary, macCanary, cancelCanary]
            let rundown = try decodeV1(
                RundownDTO.self, try await owner.send(.get, "/v1/rundown", query: ["date": "2026-01-01"]))
            let shown = rundown.blocks.map(\.title) + rundown.unscheduled.map(\.title) + rundown.changes
            let quoting = (shown + rundown.warnings).filter { text in deletedTexts.contains { text.contains($0) } }
            let coreLeft = try deletedTexts.flatMap { try files(under: core.directory, holdingText: $0) }
            checks.expect(
                coreLeft.isEmpty && quoting.isEmpty,
                "S-19 after Core's cycle neither Core's files nor the owner's rundown hold the deleted tasks' text")
            let rewritten = try await owner.send(.post, "/v1/tasks", requestID: "cleanup-task-0001", body: request)
            let rebound = try await owner.send(
                .post, "/v1/tasks", requestID: "cleanup-task-0001", body: TaskCreateRequest(title: "[Synthetic] Other"))
            checks.expect(
                rewritten.status == 404 && isReplayed(rewritten) && rewritten.body == guarded.body
                    && rebound.status == 422 && v1Error(rebound)?.code == .requestIDReused,
                "S-19 the rewritten record still answers the retry as deleted and keeps its request ID bound")

            // The second member: its offline rename is never sent; a reader delays its checkpoint, never cancels it.
            let phoneReader = try BenchReader(holding: phoneDirectory.appendingPathComponent("replica.sqlite").path)
            let blocked = try await phone.reconcile()
            let suppressed = try phone.store.deletionState(of: key)
            let waiting = try phone.store.rawCleanupStatus()
            // Its one envelope on the task is its own edit, which Core never decided, so it is kept.
            checks.expect(
                blocked.submitted == 0 && blocked.retired == 1 && blocked.recoverable == 1,
                "F-01 the receiving member never sends its offline edit and retires all the work it held on the task")
            checks.expect(
                blocked.checkpointBlocked && suppressed == .suppressed && waiting.checkpointDue
                    && waiting.blockedSinceMilliseconds != nil && waiting.blockedAttempts == 1
                    && waiting.pendingOperations == 0 && waiting.pendingBases == 0,
                "S-19 while a reader blocks the replica's truncating checkpoint the deletion stays suppressed")
            try phoneReader.release()
            let resumed = try await phone.reconcile()
            let cleaned = try phone.store.deletionState(of: key)
            let errandCleaned = try phone.store.deletionState(of: errandKey)
            let status = try phone.store.rawCleanupStatus()
            checks.expect(
                !resumed.checkpointBlocked && cleaned == .cleaned && errandCleaned == .cleaned && !status.checkpointDue
                    && !status.optimizeDue
                    && status.blockedSinceMilliseconds == nil && status.blockedAttempts == 0
                    && status.recoverableEdits == 1,
                "S-19 with the reader gone the next reconciliation completes the checkpoint and the deletions are clean"
            )
            let phoneLeft = try [ownerCanary, macCanary, cancelCanary].flatMap {
                try files(under: phoneDirectory, holdingText: $0)
            }
            let searched = try [ownerCanary, macCanary, phoneCanary, cancelCanary].flatMap {
                try phone.store.search($0)
            }
            let views = try [key, errandKey].map { try phone.store.entity($0) }
            checks.expect(
                phoneLeft.isEmpty && searched.isEmpty && views.allSatisfy { benchValues($0).isEmpty },
                "S-19 no file of the receiving replica holds the deleted text and nothing of the task is found")

            // The unsent edit is kept apart, only in the recoverable edits, until the owner discards it.
            let kept = try phone.store.recoverableEdits()
            let keptEdit = kept.first
            let keptText = try files(under: phoneDirectory, holdingText: phoneCanary)
            let keptEnvelope = try phone.store.signedOperation(edit)
            checks.expect(
                kept.count == 1 && keptEdit?.operation == edit && keptEdit?.entity == key
                    && keptEdit?.deletion == deletion && keptEdit?.type == OperationType(.task, .update)
                    && keptEdit?.payload == .object(["title": .string("[Synthetic] \(phoneCanary)")])
                    && keptEnvelope == nil && !keptText.isEmpty,
                "F-01 the unsent edit is kept as a recoverable edit naming the deletion, its envelope retired")
            let sentAnywhere =
                try files(under: core.directory, holdingText: phoneCanary)
                + files(under: macDirectory, holdingText: phoneCanary)
            checks.expect(sentAnywhere.isEmpty, "F-01 the unsent edit's text never reached Core or the other member")
            let discarded = try phone.store.discardRecoverableEdit(edit)
            let afterDiscard = try await phone.reconcile()
            let finalStatus = try phone.store.rawCleanupStatus()
            let finalState = try phone.store.deletionState(of: key)
            let editLeft = try files(under: phoneDirectory, holdingText: phoneCanary)
            checks.expect(
                discarded && !afterDiscard.checkpointBlocked && finalStatus.recoverableEdits == 0
                    && !finalStatus.checkpointDue && finalState == .cleaned && editLeft.isEmpty,
                "S-19 once the owner discards the kept edit its text leaves the replica's files")
        }
        return checks.outcome(
            expected: "a committed deletion's text leaves replicas, Core and replays", context: context)
    }
}
