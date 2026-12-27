// M3 restore case (R2 plan §6, §9 M3, §10 L29, the portable portions of D08 and D12 and a portion of F-03;
// R2-DEC-27–30, R2-DEC-33–35): the owner restores a signed Core backup onto another machine. The restored Core is held
// for review: it answers devices and the owner as the hold requires and does no outbound work. The owner fences the
// original Core, imports its tail, settles the deliveries still open, and releases the restore under a new epoch; a
// device whose credential the restore retired replaces it once the owner reauthorizes it. Core is the real host in Core
// mode, in process (CoreBench.swift); deliveries go to Core's dry run, which records what it would send. Fixture
// evidence on a synthetic dataset: the rehearsal on a real host is D08's and D12's, and F-03's other portions are the
// scratch suites' and X7's.

import Foundation
import LisaAPIContract
import LisaCoreLink
import LisaDomain
import LisaHost
import LisaSyncProtocol
import LisaTime
import LisaVerifyKit

/// The owner's approved number for calls: a number reserved for fiction.
let restoreCallNumber = "+12025550143"

/// The spoken text of every call that the dry run of `core` recorded, oldest first.
func capturedCalls(_ core: CoreBench) throws -> [String] {
    let file = core.settings.dataDirectory.appendingPathComponent("dry-run").appendingPathComponent("captures.jsonl")
    guard FileManager.default.fileExists(atPath: file.path) else { return [] }
    let lines = String(decoding: try Data(contentsOf: file), as: UTF8.self).split(separator: "\n")
    return try lines.compactMap { line in
        let capture = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
        guard capture?["channel"] as? String == "call" else { return nil }
        return capture?["content"] as? String ?? ""
    }
}

/// Whether `progress` is `.held` for `restore`.
func isHeld(_ progress: RecoveryProgress, run restore: String) -> Bool {
    if case .held(let run) = progress { return run.text == restore }
    return false
}

/// Whether `progress` is `.awaitingOwner` for `restore`.
func isAwaitingOwner(_ progress: RecoveryProgress, run restore: String) -> Bool {
    if case .awaitingOwner(let run) = progress { return run.text == restore }
    return false
}

/// The code of the refusal a member's request for Core's trust met, or nil when Core answered it.
func trustRefusal(_ replica: BenchReplica) async throws -> (code: ProtocolErrorCode, retryAfter: Int?)? {
    do {
        _ = try await replica.link.trust()
        return nil
    } catch CoreLinkError.refused(let document, let retryAfter) {
        return (document.code, retryAfter)
    }
}

struct RestoreCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-RESTORE", "Restore held for review, its release under a new epoch and device recovery",
        session: "M3-RECOVERY", scenarios: ["L29", "D08", "D12", "F-03"],
        requirements: ["CORE-06", "NOT-06", "TRUST-03"],
        procedure: """
            Opens a synthetic Lisa Core whose owner approved calls for urgent commitments. A member makes a change \
            that Core decides; the owner creates two commitments due 20 and 40 minutes later. Core's cycles fire \
            both reminders and place the first commitment's call in the dry run once due; the second call still \
            waits when the owner takes a backup. The member then renames its task on the original Core (the tail). \
            The owner restores the backup onto a second machine with the same keys and opens it: checks a member's \
            /v2 request, v1 on the owner's and the devices' transports, an invitation, a revocation, Core's status, \
            a cycle once the second call is due, and the device's recovery pass. Then fences the original Core, \
            imports its tail, confirms the inventory, cancels the deliveries still open, releases the restore and \
            opens admission. On the released Core, runs a cycle, uses the retired credential, lets the device \
            recover before and after the owner reauthorizes it, and syncs with the new credential. Expects the hold's \
            answers, no outbound work while held, the device's receipt beyond the cut holding the restore until the \
            tail holds it, the fenced copy refusing to open, one cancelled call and no call placed after the \
            release, the reserved epoch confirmed, the retired credential refused, and the tail's change at the \
            member and the owner.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "restore") { checks in
            // Midday, outside the owner's quiet hours, so that reminders and calls are due when Core's cycle runs.
            let clock = benchClock()
            let start = Date(millisecondsSince1970: benchInstant + 12 * 3_600_000)
            clock.set(start)
            func at(_ minutes: Int) { clock.set(start.addingTimeInterval(TimeInterval(minutes * 60))) }
            let owner = OwnerSettings(
                zone: .utc, reminders: ReminderSettings(deadlineOffsetsMinutes: [10]),
                calls: CallSettings(
                    enabled: true, approvedNumber: restoreCallNumber, requireEarlierUnacknowledgedReminder: false))
            let a = try CoreBench(in: context.scratch, name: "core-a", clock: clock, owner: owner)
            let transports = BenchTransports(core: a)
            let backups = context.scratch.appendingPathComponent("backups")
            let tails = context.scratch.appendingPathComponent("tails")
            let macDirectory = context.scratch.appendingPathComponent("mac")
            for directory in [backups, tails, macDirectory] {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }

            // The original Core: the member's decided change, two urgent commitments, the first call placed once
            // due and the second still waiting at the cut.
            let (mac, firedEarly, firedLate, callsBefore) = try await withHost(a) { host in
                transports.attach(try a.deviceAPI(host))
                defer { transports.attach(nil) }
                let member = try await CoreBench.enroll(host, name: "Restore Mac", clock: clock, transports: transports)
                let mac = try BenchReplica(
                    member, name: "replica", in: macDirectory, clock: clock, transports: transports)
                _ = try await mac.save(.create, "r1", benchTask("Before the backup"))
                guard try await mac.reconcile().decided == 1 else {
                    throw BenchFailure("Core did not decide the member's change")
                }
                let ownerClient = LegacyClient(transport: host.ownerTransport, credential: nil)
                for (number, (title, minutes)) in [("Early commitment", 20), ("Late commitment", 40)].enumerated() {
                    let deadline = DeadlineDTO(
                        instant: start.addingTimeInterval(TimeInterval(minutes * 60)), zone: "UTC")
                    _ = try decodeV1(
                        TaskDTO.self,
                        try await ownerClient.send(
                            .post, "/v1/tasks", requestID: "restore-task-000\(number + 1)",
                            body: TaskCreateRequest(title: "[Synthetic] \(title)", priority: .high, deadline: deadline))
                    )
                }
                _ = await host.runtime.runOnce()
                at(10)
                let firedEarly = await host.runtime.runOnce().cycle?.remindersFired
                at(16)
                _ = await host.runtime.runOnce()
                at(30)
                let firedLate = await host.runtime.runOnce().cycle?.remindersFired
                return (mac, firedEarly, firedLate, try capturedCalls(a))
            }
            checks.expect(
                firedEarly == 1 && (firedLate ?? 0) >= 1 && callsBefore.count == 1
                    && callsBefore.first?.contains("Early commitment") == true,
                "D12 Core places the first commitment's call once due; the second call waits at the cut")

            let backup = try LisaHost.backupCore(
                settings: a.settings, secrets: a.secrets, to: backups, now: clock.now())

            // The tail: the member renames its task on the original Core after the backup.
            at(31)
            let lastTrust = try await withHost(a) { host in
                transports.attach(try a.deviceAPI(host))
                defer { transports.attach(nil) }
                _ = try await mac.save(.update, "r1", ["title": .string("After the backup")], observing: ["title"])
                guard try await mac.reconcile().decided == 1 else {
                    throw BenchFailure("Core did not decide the member's rename")
                }
                let trust = try await mac.link.trust()
                try await mac.engine.updateTrust(trust)
                return trust
            }

            // The restore onto a second machine with the same keys, held for review.
            at(32)
            let b = try CoreBench(copying: a, in: context.scratch, name: "core-b")
            let restored = try LisaHost.restoreCore(
                settings: b.settings, secrets: b.secrets, manifest: URL(fileURLWithPath: backup.manifest),
                now: clock.now())
            checks.expect(
                restored.sourceEpoch == backup.epoch && restored.sourcePosition == backup.position
                    && restored.reservedEpoch != backup.epoch && !restored.heldScopes.isEmpty,
                "L29 the restore installs the backup's cut, held for review, and reserves a new epoch")

            let recovery = DeviceRecovery(vault: MemoryRecoveryVault(membership: mac.member.membership), clock: clock)
            let trust = try mac.member.membership.verifiedTrust()
            let macTransport = try transports.transport(
                to: try CoreEndpoint(origin: trust.core.origin, pins: trust.core.tlsPins),
                presenting: mac.member.membership.references)
            func pass(_ last: Data) async throws -> RecoveryPass {
                try await recovery.recover(
                    engine: mac.engine, signer: mac.member.candidate.signer, lastTrust: last, transport: macTransport)
            }
            let (v2, v1, invitation, revocation, heldStatus, heldCycle, heldProgress) = try await withHost(b) { host in
                transports.attach(try b.deviceAPI(host))
                defer { transports.attach(nil) }
                let v2 = try await trustRefusal(mac)
                var v1 = [Int]()
                for transport in [host.ownerTransport, host.deviceTransport] {
                    let client = LegacyClient(transport: transport, credential: nil)
                    v1.append(try await client.send(.get, "/v1/health").status)
                    v1.append(try await client.send(.get, "/v1/tasks").status)
                }
                let invitation = try await CoreBench.owner(
                    host, .post, "/admin/core/invitations", json: ["name": "Held", "deviceClass": "mac"])
                let revocation = try await CoreBench.owner(
                    host, .post, "/admin/core/devices/\(mac.member.installation.text)/revoke")
                let status = try await CoreBench.status(host)
                at(36)
                let cycle = await host.runtime.runOnce()
                let progress = try await pass(lastTrust).progress
                return (v2, v1, invitation.status, revocation.status, status, cycle, progress)
            }
            checks.expect(
                v2?.code == .temporarilyUnavailable && v2?.retryAfter == 5,
                "L29 while held, a member's /v2 request answers 503 temporarily_unavailable with Retry-After 5")
            // Without a credential, the devices' transport answers the health check 401, as it does when nothing
            // holds Core; the hold answers every other request before the credential is checked.
            checks.expect(
                v1 == [200, 503, 401, 503],
                "L29 while held, v1 answers its health check as usual and every other request 503 before authentication"
            )
            checks.expect(
                invitation == 409 && revocation == 409 && heldStatus.recovery != nil && !heldStatus.admissionOpen,
                "L29 while held, an invitation and a revocation answer 409, and Core's status names the hold")
            let callsWhileHeld = try capturedCalls(b)
            checks.expect(
                heldCycle.cycle == nil && heldCycle.problem?.contains("held for review") == true
                    && callsWhileHeld.isEmpty,
                "L29 D12 a held Core's cycle does no outbound work, though the second call is due")
            checks.expect(
                isHeld(heldProgress, run: restored.restore),
                "F-03 while held, the device reports its evidence and waits")

            // The review: the original Core fenced and its tail imported, the inventory confirmed, the deliveries
            // still open cancelled, the release and admission.
            let waiting =
                try LisaHost.coreRecoveryListing(settings: b.settings, now: clock.now()).reviews.first?
                .outstanding ?? []
            let request = try LisaHost.addCoreRecoveryCopy(
                settings: b.settings, name: "Machine A", restore: nil, now: clock.now())
            let fence = try LisaHost.fenceCoreCopy(
                settings: a.settings, secrets: a.secrets, request: request.request, to: tails, now: clock.now())
            var fencedRefused = false
            do {
                let host = try a.open()
                host.close()
            } catch HostError.coreUnavailable {
                fencedRefused = true
            }
            let imported = try LisaHost.importCoreTail(
                settings: b.settings, statement: URL(fileURLWithPath: fence.statement), now: clock.now())
            let covered =
                try LisaHost.coreRecoveryListing(settings: b.settings, now: clock.now()).reviews.first?
                .outstanding ?? []
            let installation = mac.member.installation.text
            checks.expect(
                waiting.contains { $0.contains(installation) && $0.contains("receipt") }
                    && !covered.contains { $0.contains(installation) },
                "CORE-06 the device's receipt beyond the cut keeps the restore held until the imported tail holds it")
            checks.expect(
                fencedRefused && imported.relation == "extends" && fence.tail.position > backup.position,
                "D08 the fenced original no longer opens, and its tail extends the restored history")

            _ = try LisaHost.confirmCoreRecoveryInventory(settings: b.settings, restore: nil, now: clock.now())
            let settled = try LisaHost.settleCoreDeliveries(
                settings: b.settings, settlement: .cancelOpen, restore: nil, now: clock.now())
            let released = try LisaHost.releaseCoreRestore(
                settings: b.settings, secrets: b.secrets, restore: nil, now: clock.now())
            let admission = try LisaHost.setCoreAdmission(settings: b.settings, open: true, now: clock.now())
            checks.expect(
                settled.deliveriesCancelled == 1, "D12 the owner's settlement cancels the call still open at the cut")
            checks.expect(
                released.confirmedEpoch == restored.reservedEpoch && released.confirmedEpoch != backup.epoch
                    && released.stillHeld.isEmpty && admission.admissionOpen && admission.coverageComplete,
                "L29 the release confirms the reserved epoch, and admission opens with coverage complete")

            // The released Core: no call placed again, the retired credential refused, and the device waiting for
            // the owner's reauthorization.
            at(37)
            let (cycle, retired, status, first) = try await withHost(b) { host in
                transports.attach(try b.deviceAPI(host))
                defer { transports.attach(nil) }
                _ = try host.runtime.recover()
                let cycle = await host.runtime.runOnce()
                let retired = try await trustRefusal(mac)
                return (cycle, retired, try await CoreBench.status(host), try await pass(lastTrust))
            }
            let callsAfterRelease = try capturedCalls(b)
            checks.expect(
                cycle.problem == nil && cycle.cycle != nil && callsAfterRelease.isEmpty,
                "D12 after the release, Core's cycle places neither the call placed before the cut nor the cancelled")
            checks.expect(
                status.epoch == released.confirmedEpoch && retired?.code == .unauthenticated,
                "L29 the released Core serves under the new epoch and refuses the credential the restore retired")
            checks.expect(
                isAwaitingOwner(first.progress, run: restored.restore) && first.trust != nil,
                "F-03 once released, the device verifies Core's trust and waits for the owner's reauthorization")

            // The owner's reauthorization; the device replaces its credential and syncs with the new one.
            let reauthorized = try LisaHost.reauthorizeCoreInstallation(
                settings: b.settings, installation: installation, now: clock.now())
            at(38)
            let (recovered, oldRefused, titles) = try await withHost(b) { host in
                transports.attach(try b.deviceAPI(host))
                defer { transports.attach(nil) }
                guard let newer = first.trust else { throw BenchFailure("the pass verified no trust") }
                let second = try await pass(newer)
                guard case .recovered(let membership) = second.progress else {
                    throw BenchFailure("the device did not recover: \(second.progress)")
                }
                let link = try BenchMember(candidate: mac.member.candidate, membership: membership).link(transports)
                _ = try await mac.engine.reconcile(with: link)
                let oldRefused = try await trustRefusal(mac)
                let tasks = try decodeV1(
                    Page<TaskDTO>.self,
                    try await LegacyClient(transport: host.ownerTransport, credential: nil).send(.get, "/v1/tasks"))
                return (membership, oldRefused, tasks.items.map(\.title))
            }
            checks.expect(
                reauthorized.changed && recovered.credential != mac.member.membership.credential
                    && oldRefused?.code == .unauthenticated,
                "F-03 once reauthorized, the device replaces its credential and syncs; the retired one stays refused")
            checks.expect(
                try mac.titles("r1") == ["After the backup"] && titles.contains("After the backup")
                    && !titles.contains("Before the backup"),
                "D08 the restored Core holds the tail's change, at the member and for the owner")
        }
        return checks.outcome(
            expected: "a restore held for review, released under a new epoch, with no blind replay", context: context)
    }
}
