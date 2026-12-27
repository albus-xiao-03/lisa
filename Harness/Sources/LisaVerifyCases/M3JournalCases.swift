// M3 journal case (R2 plan §6, §9 M3, §10 portions of N-A and F-03; R2-DEC-31, R2-DEC-32): Core's evidence journal,
// which Core keeps in a directory apart from its data directory and signs with its key. Core appends what its ledger
// committed while it runs, and refuses to start with a journal that lies in the wrong place or that does not end
// where its ledger recorded, as on a rewound copy of its database. A restore reads the journal its backup names to
// learn what the dataset committed after the backup, a held Core writes nothing to it, and the release continues it;
// a restore whose journal cannot be read is refused unless the owner restores it unwitnessed. Core is the real host
// in Core mode, in process (CoreBench.swift). Fixture evidence: the journal's directory lies on the volume of the
// case's directory, which the configuration accepts; a journal on a separate volume is a deployment's (D08, X7).

import Foundation
import LisaHost
import LisaVerifyKit

/// `settings` with the evidence journal in `directory`.
func journalling(_ settings: HostSettings, in directory: URL?, onDataVolume: Bool = true) -> HostSettings {
    var changed = settings
    changed.core?.journalDirectory = directory
    changed.core?.journalOnDataVolume = onDataVolume
    return changed
}

/// Why the host of `core` refuses to open with `settings`, or nil when it opens.
func openRefusal(_ core: CoreBench, _ settings: HostSettings) -> String? {
    do {
        let host = try core.open(settings)
        host.close()
        return nil
    } catch HostError.coreUnavailable(let reason) {
        return reason
    } catch {
        return String(describing: error)
    }
}

/// A new directory that only its owner may write, as Core's journal needs.
func journalDirectory(_ url: URL, permissions: Int = 0o700) throws -> URL {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
    return url
}

struct JournalCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-JOURNAL", "Core's evidence journal, a rewound copy and the restore's witness", session: "M3-RECOVERY",
        scenarios: ["N-A", "F-03"], requirements: ["CORE-04", "CORE-06"],
        procedure: """
            Opens a synthetic Lisa Core that keeps its evidence journal in a directory beside its data directory; \
            a member makes a change that Core decides, Core runs a cycle and stops. Verifies the journal. Opens the \
            Core with its journal inside the data directory, in a directory other users may write, and on the data \
            directory's volume without the owner's acceptance. Copies the database while no host runs, takes a \
            backup, and lets the member rename its task on the original Core. Opens the copied database with the \
            original's journal. Restores the backup onto a second machine that reads the original's journal, opens \
            it while held, then fences the original, imports its tail, settles the review, releases it, and opens it \
            again. Restores the backup onto a third machine whose journal directory holds no journal, without and \
            then with the owner's statement that the restore is unwitnessed. Expects a journal signed with Core's \
            key that ends where the ledger recorded; each wrong placement and the rewound copy refused to start; \
            the restore's witness of the journal after the cut; nothing written to the journal while held; the \
            journal continued by the released Core; and the third restore refused, then recorded as unwitnessed.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "journal") { checks in
            let clock = benchClock()
            let a = try CoreBench(in: context.scratch, name: "core-a", clock: clock, journal: true)
            guard let configured = a.settings.core?.journalDirectory else {
                throw BenchFailure("the Core keeps no journal")
            }
            let journal = try journalDirectory(configured)
            let transports = BenchTransports(core: a)
            let backups = context.scratch.appendingPathComponent("backups")
            let tails = context.scratch.appendingPathComponent("tails")
            let macDirectory = context.scratch.appendingPathComponent("mac")
            for directory in [backups, tails, macDirectory] {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }

            // The journal while Core runs: a member's decided change, a cycle and a clean stop.
            let (mac, status) = try await withHost(a) { host in
                transports.attach(try a.deviceAPI(host))
                defer { transports.attach(nil) }
                let member = try await CoreBench.enroll(host, name: "Journal Mac", clock: clock, transports: transports)
                let mac = try BenchReplica(
                    member, name: "replica", in: macDirectory, clock: clock, transports: transports)
                _ = try await mac.save(.create, "j1", benchTask("Journalled"))
                guard try await mac.reconcile().decided == 1 else {
                    throw BenchFailure("Core did not decide the member's change")
                }
                clock.advance(by: 60)
                _ = await host.runtime.runOnce()
                return (mac, try await CoreBench.status(host))
            }
            let written = try LisaHost.verifyCoreJournal(settings: a.settings, now: clock.now())
            checks.expect(
                written.journal != nil && written.sequence >= 1 && written.problem == nil
                    && written.recordedJournal == written.journal && written.recordedSequence == written.sequence
                    && written.cutPosition == status.position
                    && written.signers == [a.signingKey.publicKey.fingerprintHex],
                "N-A Core's journal verifies from Core's key and ends where its ledger recorded, at Core's head")

            // Wrong placements keep Core from starting.
            let inside = try journalDirectory(a.settings.dataDirectory.appendingPathComponent("journal"))
            let shared = try journalDirectory(a.directory.appendingPathComponent("shared-journal"), permissions: 0o770)
            let insideRefusal = openRefusal(a, journalling(a.settings, in: inside))
            let sharedRefusal = openRefusal(a, journalling(a.settings, in: shared))
            let volumeRefusal = openRefusal(a, journalling(a.settings, in: journal, onDataVolume: false))
            checks.expect(
                insideRefusal?.contains("must not lie inside each other") == true
                    && sharedRefusal?.contains("writable by no other user") == true
                    && volumeRefusal?.contains("lies on the data directory's volume") == true,
                "N-A Core refuses to start with its journal inside its data directory, writable by others, or on the "
                    + "data directory's volume without the owner's acceptance")

            // A copy of the database taken now, the backup, and the member's rename on the original Core.
            let rewound = try CoreBench(copying: a, in: context.scratch, name: "core-rewound")
            for name in try FileManager.default.contentsOfDirectory(atPath: a.settings.dataDirectory.path)
            where name.hasPrefix("lisa.sqlite") {
                try FileManager.default.copyItem(
                    at: a.settings.dataDirectory.appendingPathComponent(name),
                    to: rewound.settings.dataDirectory.appendingPathComponent(name))
            }
            clock.advance(by: 60)
            let backup = try LisaHost.backupCore(
                settings: a.settings, secrets: a.secrets, to: backups, now: clock.now())
            clock.advance(by: 60)
            try await withHost(a) { host in
                transports.attach(try a.deviceAPI(host))
                defer { transports.attach(nil) }
                _ = try await mac.save(
                    .update, "j1", ["title": .string("Renamed after the backup")], observing: ["title"])
                guard try await mac.reconcile().decided == 1 else {
                    throw BenchFailure("Core did not decide the member's rename")
                }
                _ = await host.runtime.runOnce()
            }
            let tail = try LisaHost.verifyCoreJournal(settings: a.settings, now: clock.now())
            let rewoundRefusal = openRefusal(rewound, journalling(rewound.settings, in: journal))
            checks.expect(
                backup.journal == written.journal && (backup.journalSequence ?? 0) >= written.sequence
                    && tail.sequence > (backup.journalSequence ?? Int64.max) && tail.problem == nil
                    && rewoundRefusal?.contains("Core does not start with this journal") == true,
                "N-A a copy of the database from before the journal's last entries is refused, while the original runs")

            // The restore that reads the original's journal; nothing written while held.
            clock.advance(by: 60)
            let c = try CoreBench(copying: a, in: context.scratch, name: "core-c")
            let witnessing = journalling(c.settings, in: journal)
            let restored = try LisaHost.restoreCore(
                settings: witnessing, secrets: c.secrets, manifest: URL(fileURLWithPath: backup.manifest),
                now: clock.now())
            checks.expect(
                restored.witness?.mode == "journal" && restored.witness?.journal == backup.journal
                    && restored.witness?.prefixSequence == backup.journalSequence
                    && restored.witness?.headSequence == tail.sequence,
                "F-03 the restore reads the journal its backup names, through what the original wrote after the cut")
            let heldBefore = try LisaHost.verifyCoreJournal(settings: witnessing, now: clock.now())
            let heldCycle = try await withHost(c, witnessing) { host in await host.runtime.runOnce() }
            let heldAfter = try LisaHost.verifyCoreJournal(settings: witnessing, now: clock.now())
            checks.expect(
                heldCycle.problem != nil && heldBefore.sequence == tail.sequence
                    && heldAfter.sequence == heldBefore.sequence && heldAfter.digest == heldBefore.digest,
                "N-A a Core held for review writes nothing to the journal")

            // The review: the original fenced, its tail imported, and the release, which continues the journal.
            let request = try LisaHost.addCoreRecoveryCopy(
                settings: witnessing, name: "Machine A", restore: nil, now: clock.now())
            let fence = try LisaHost.fenceCoreCopy(
                settings: a.settings, secrets: a.secrets, request: request.request, to: tails, now: clock.now())
            let imported = try LisaHost.importCoreTail(
                settings: witnessing, statement: URL(fileURLWithPath: fence.statement), now: clock.now())
            _ = try LisaHost.confirmCoreRecoveryInventory(settings: witnessing, restore: nil, now: clock.now())
            _ = try LisaHost.settleCoreDeliveries(
                settings: witnessing, settlement: .cancelOpen, restore: nil, now: clock.now())
            let released = try LisaHost.releaseCoreRestore(
                settings: witnessing, secrets: c.secrets, restore: nil, now: clock.now())
            clock.advance(by: 60)
            let releasedCycle = try await withHost(c, witnessing) { host in await host.runtime.runOnce() }
            let continued = try LisaHost.verifyCoreJournal(settings: witnessing, now: clock.now())
            let fencedAt = fence.journal?.sequence ?? Int64.max
            checks.expect(
                fencedAt > tail.sequence && fence.tail.journalSequence == fencedAt && imported.relation == "extends",
                "N-A the fence is appended to the original's journal before its tail, which names that entry")
            // The tail installed is the database that wrote the journal, so the release continues it as its writer
            // (it adopts the journal only when the installed history is another's).
            checks.expect(
                released.newJournal == nil && released.journal?.journal == written.journal
                    && released.journal?.sequence == fencedAt + 1 && releasedCycle.problem == nil
                    && continued.journal == written.journal && continued.sequence > fencedAt + 1
                    && continued.recordedSequence == continued.sequence && continued.problem == nil,
                "N-A the released Core continues the journal it read and ends it where its ledger recorded")

            // A restore whose journal cannot be read.
            let d = try CoreBench(copying: a, in: context.scratch, name: "core-d")
            let empty = try journalDirectory(d.directory.appendingPathComponent("journal"))
            let unread = journalling(d.settings, in: empty)
            var refusal: String?
            do {
                _ = try LisaHost.restoreCore(
                    settings: unread, secrets: d.secrets, manifest: URL(fileURLWithPath: backup.manifest),
                    now: clock.now())
            } catch HostError.refused(let reason) {
                refusal = reason
            }
            let left = try FileManager.default.contentsOfDirectory(atPath: d.settings.dataDirectory.path)
            let unwitnessed = try LisaHost.restoreCore(
                settings: unread, secrets: d.secrets, manifest: URL(fileURLWithPath: backup.manifest),
                unwitnessed: true, now: clock.now())
            checks.expect(
                refusal?.contains("--unwitnessed") == true && !left.contains("lisa.sqlite")
                    && unwitnessed.witness?.mode == "unwitnessed",
                "F-03 a restore whose journal cannot be read is refused, unless the owner restores it unwitnessed")
        }
        return checks.outcome(
            expected: "a journal that witnesses Core's history and refuses a rewound or misplaced start",
            context: context)
    }
}
