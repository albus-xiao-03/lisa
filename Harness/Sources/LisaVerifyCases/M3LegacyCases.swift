// M3 legacy case (R2 plan §5.2, §9 M3; R2-DEC-40 to R2-DEC-44): an app paired by R1's pairing keeps v1, and every
// change it makes is decided in Core's ledger through the converter, so enrolled members receive it. The R1 app is a
// v1 client of the host's in-process device transport, which authenticates by R1's credential as the device listener
// does; the owner is a v1 client of the owner transport. Core is the real host in Core mode, in process
// (CoreBench.swift). No TLS handshake and no R1 app binary take part.

import Foundation
import LisaAPIContract
import LisaCoreLink
import LisaCrypto
import LisaHost
import LisaMerge
import LisaReplicaStore
import LisaSyncEngine
import LisaSyncProtocol
import LisaTime
import LisaVerifyKit

/// A v1 client of one of the host's in-process transports: the owner's, or a paired device's with R1's credential.
struct LegacyClient: Sendable {
    let transport: any APITransport
    let credential: String?

    func send(
        _ method: HTTPMethod, _ path: String, query: [String: String] = [:], requestID: String? = nil,
        body: (any Encodable & Sendable)? = nil
    ) async throws -> APIResponse {
        var headers = [String: String]()
        if let credential { headers[APIVersioning.authorizationHeader] = "Bearer \(credential)" }
        if let requestID { headers[APIVersioning.requestIDHeader] = requestID }
        var data: Data?
        if let body {
            data = try APIJSON.encoder().encode(body)
            headers["Content-Type"] = "application/json"
        }
        return try await transport.send(
            APIRequest(method: method, path: path, query: query, headers: headers, body: data))
    }
}

func decodeV1<Value: Decodable>(_ type: Value.Type, _ response: APIResponse) throws -> Value {
    guard response.isSuccess else {
        throw BenchFailure(
            "expected a v1 success, got \(response.status): \(String(decoding: response.body, as: UTF8.self))")
    }
    return try APIJSON.decoder().decode(type, from: response.body)
}

func v1Error(_ response: APIResponse) -> APIErrorBody? {
    try? APIJSON.decoder().decode(APIErrorBody.self, from: response.body)
}

func isReplayed(_ response: APIResponse) -> Bool { response.header("Lisa-Replayed") == "true" }

/// The titles of the visible tasks in a member's replica.
func taskTitles(_ replica: BenchReplica) throws -> [String] {
    try replica.store.visibleEntities(of: .task).flatMap { benchValues($0) }
}

struct LegacyCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-LEGACY", "v1 for apps paired by R1, decided in Core's ledger", session: "M3-CORE",
        scenarios: ["S-01"], requirements: ["API-01", "API-02", "MIG-02", "MIG-03"],
        procedure: """
            Opens a synthetic Lisa Core in process with two enrolled members. Pairs an app by R1's pairing with the \
            owner's one-time code, then lets it create a task, retry it with the same request ID and with another \
            body, use its credential on /v2 and a member's on v1, edit a field whose versions conflict, act on a plan \
            block, regenerate the brief, change while the owner has closed admission and again once it is open, and \
            remove itself. The owner edits the task over v1. Expects every change decided in Core's ledger and \
            received by the members, R1's replay and 422, the credentials kept apart, 426 upgrade_required for a \
            conflicting field, agenda and job retries marked Lisa-Replayed, 503 with Retry-After 5 while admission \
            is closed with reads still served, the same pairing code accepted once it opens, and the removed app's \
            credential refused.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "legacy") { checks in
            let clock = benchClock()
            let core = try CoreBench(in: context.scratch, name: "core", clock: clock)
            var host = try core.open()
            defer { host.close() }
            let transports = BenchTransports(core: core)
            let api = try core.deviceAPI(host)
            transports.attach(api)
            let mac = try BenchReplica(
                try await CoreBench.enroll(host, name: "Legacy-era Mac", clock: clock, transports: transports),
                name: "mac", in: context.scratch, clock: clock, transports: transports)
            let ipad = try BenchReplica(
                try await CoreBench.enroll(
                    host, name: "Legacy-era iPad", deviceClass: .ipad, clock: clock, transports: transports),
                name: "ipad", in: context.scratch, clock: clock, transports: transports)
            var owner = LegacyClient(transport: host.ownerTransport, credential: nil)

            // R1's pairing with the owner's one-time code (API-01).
            let code = try decodeV1(
                PairingCodeDTO.self,
                try await owner.send(.post, "/v1/devices/pairing-codes", requestID: "legacy-code-0001"))
            let spare = try decodeV1(
                PairingCodeDTO.self,
                try await owner.send(.post, "/v1/devices/pairing-codes", requestID: "legacy-code-0002"))
            let anonymous = LegacyClient(transport: host.deviceTransport, credential: nil)
            let paired = try decodeV1(
                PairDeviceResponse.self,
                try await anonymous.send(
                    .post, "/v1/devices/pair", requestID: "legacy-pair-0001",
                    body: PairDeviceRequest(
                        code: code.code, installationID: UUID().uuidString.lowercased(),
                        name: "[Synthetic] Legacy iPhone", deviceClass: .iPhone,
                        appBundleID: "org.example.lisa.synthetic", environment: .development)))
            var app = LegacyClient(transport: host.deviceTransport, credential: paired.credential)
            let health = try await app.send(.get, "/v1/health")
            checks.expect(
                health.status == 200 && !paired.credential.isEmpty,
                "API-01 an R1 app pairs with the owner's one-time code and reads v1 with R1's credential")

            // A change by the app is decided in Core's ledger (MIG-03, R2-DEC-41).
            let decidedBefore = try await CoreBench.status(host).decidedOperations
            let request = TaskCreateRequest(title: "[Synthetic] Legacy task", estimatedMinutes: 30)
            let created = try await app.send(.post, "/v1/tasks", requestID: "legacy-task-0001", body: request)
            let task = try decodeV1(TaskDTO.self, created)
            var status = try await CoreBench.status(host)
            checks.expect(
                created.status == 201 && status.decidedOperations == decidedBefore + 1,
                "MIG-03 the R1 app's change is decided in Core's ledger")
            _ = try await mac.reconcile()
            checks.expect(
                try taskTitles(mac).contains("[Synthetic] Legacy task"),
                "MIG-03 an enrolled member receives the R1 app's change from Core")
            let replay = try await app.send(.post, "/v1/tasks", requestID: "legacy-task-0001", body: request)
            status = try await CoreBench.status(host)
            checks.expect(
                replay.status == 201 && isReplayed(replay) && replay.body == created.body
                    && status.decidedOperations == decidedBefore + 1,
                "API-02 a retry with the same request ID replays the recorded answer, marked Lisa-Replayed")
            let reused = try await app.send(
                .post, "/v1/tasks", requestID: "legacy-task-0001",
                body: TaskCreateRequest(title: "[Synthetic] Another task"))
            checks.expect(
                reused.status == 422 && v1Error(reused)?.code == .requestIDReused,
                "API-02 the same request ID with another body answers 422")

            // R1's credential and a member's are kept apart (R2-DEC-44).
            let memberOnV1 = try await LegacyClient(
                transport: host.deviceTransport,
                credential: CanonicalBase64URL.encode(mac.member.membership.credential)
            ).send(.get, "/v1/tasks")
            let v1OnV2 = api.handle(
                APIRequest(
                    method: .get, path: "/v2/capabilities",
                    headers: [APIVersioning.authorizationHeader: "Bearer \(paired.credential)"]),
                clientLeaf: mac.member.candidate.certificate.leaf)
            checks.expect(
                memberOnV1.status == 401 && v1OnV2.status == 401,
                "API-01 v1 refuses a member's credential and /v2 refuses R1's")

            // The owner's v1 change is decided in Core's ledger and reaches members.
            let ownerEdit = try decodeV1(
                TaskDTO.self,
                try await owner.send(
                    .patch, "/v1/tasks/\(task.id)", requestID: "legacy-owner-0001",
                    body: TaskPatchRequest(expectedRevision: task.revision, title: "[Synthetic] Owner's title")))
            _ = try await mac.reconcile()
            _ = try await ipad.reconcile()
            let ipadTitles = try taskTitles(ipad)
            checks.expect(
                ownerEdit.title == "[Synthetic] Owner's title" && ipadTitles.contains("[Synthetic] Owner's title"),
                "MIG-03 the owner's v1 change is decided in Core's ledger and reaches members")

            // Conflicting versions of a field: v1 cannot edit it safely (426 upgrade_required, R2-DEC-41).
            guard let view = try mac.store.visibleEntities(of: .task).first(where: { $0.key.id.rawValue == task.id })
            else { throw BenchFailure("the member has no task \(task.id)") }
            // Titles in the other direction: a member's v2 edit reaches the R1 app over v1.
            _ = try await mac.save(
                .update, view.key.id.rawValue, ["title": .string("[Synthetic] Member's title")], observing: ["title"])
            _ = try await mac.reconcile()
            _ = try await ipad.reconcile()
            let seen = try decodeV1(TaskDTO.self, try await app.send(.get, "/v1/tasks/\(task.id)"))
            checks.expect(
                seen.title == "[Synthetic] Member's title" && seen.revision > ownerEdit.revision,
                "MIG-03 a member's v2 edit reaches the R1 app over v1")
            _ = try await mac.save(
                .update, view.key.id.rawValue, ["title": .string("Mac's title")], observing: ["title"])
            _ = try await ipad.save(
                .update, view.key.id.rawValue, ["title": .string("iPad's title")], observing: ["title"])
            _ = try await mac.reconcile()
            _ = try await ipad.reconcile()
            let current = try decodeV1(TaskDTO.self, try await app.send(.get, "/v1/tasks/\(task.id)"))
            let unsafe = try await app.send(
                .patch, "/v1/tasks/\(task.id)", requestID: "legacy-task-0002",
                body: TaskPatchRequest(expectedRevision: current.revision, title: "[Synthetic] App's title"))
            checks.expect(
                unsafe.status == 426 && v1Error(unsafe)?.code == .forbidden
                    && v1Error(unsafe)?.lisaCode == "upgrade_required",
                "MIG-03 an edit of a field whose versions conflict answers 426 upgrade_required")

            // An agenda action becomes schema 1's agenda verb at Core (R2-DEC-42).
            let rundown = try decodeV1(
                RundownDTO.self, try await app.send(.get, "/v1/rundown", query: ["date": "2026-01-01"]))
            if let block = rundown.blocks.first {
                let decidedBeforeAction = try await CoreBench.status(host).decidedOperations
                let action = PlanBlockActionRequest(action: .accept, expectedRevision: rundown.revision)
                let acted = try await app.send(
                    .post, "/v1/plans/\(rundown.planID)/blocks/\(block.blockID)/actions",
                    requestID: "legacy-block-0001", body: action)
                let actedStatus = try await CoreBench.status(host)
                let again = try await app.send(
                    .post, "/v1/plans/\(rundown.planID)/blocks/\(block.blockID)/actions",
                    requestID: "legacy-block-0001", body: action)
                checks.expect(
                    acted.status == 200 && actedStatus.decidedOperations > decidedBeforeAction
                        && again.status == 200 && isReplayed(again),
                    "MIG-03 a plan-block action is decided in Core's ledger and its retry renders the plan, replayed")
            } else {
                checks.expect(false, "MIG-03 a plan-block action is decided in Core's ledger (no block planned)")
            }

            // A guarded job: the brief's regeneration at Core (R2-DEC-43).
            let regenerated = try await app.send(
                .post, "/v1/briefs/regenerate", requestID: "legacy-brief-0001", body: [String: String]())
            let brief = try decodeV1(BriefDTO.self, regenerated)
            let rendered = try await app.send(
                .post, "/v1/briefs/regenerate", requestID: "legacy-brief-0001", body: [String: String]())
            checks.expect(
                regenerated.status == 200 && isReplayed(rendered)
                    && (try? decodeV1(BriefDTO.self, rendered))?.briefID == brief.briefID,
                "MIG-03 a brief regeneration is composed at Core, and its retry renders that brief, replayed")

            // Closed admission: changes answer 503 with Retry-After 5 and are recorded nowhere; reads are served.
            host.close()
            transports.attach(nil)
            _ = try LisaHost.setCoreAdmission(settings: core.settings, open: false, now: clock.now())
            host = try core.open()
            transports.attach(try core.deviceAPI(host))
            app = LegacyClient(transport: host.deviceTransport, credential: paired.credential)
            let later = TaskCreateRequest(title: "[Synthetic] Queued while closed")
            let closed = try await app.send(.post, "/v1/tasks", requestID: "legacy-task-0003", body: later)
            let read = try await app.send(.get, "/v1/tasks")
            let pairWhileClosed = PairDeviceRequest(
                code: spare.code, installationID: UUID().uuidString.lowercased(), name: "[Synthetic] Second iPhone",
                deviceClass: .iPhone, appBundleID: "org.example.lisa.synthetic", environment: .development)
            let deferredPairing = try await LegacyClient(transport: host.deviceTransport, credential: nil).send(
                .post, "/v1/devices/pair", requestID: "legacy-pair-0002", body: pairWhileClosed)
            checks.expect(
                closed.status == 503 && v1Error(closed)?.code == .unavailable
                    && v1Error(closed)?.retryAfterSeconds == 5 && closed.header("Retry-After") == "5"
                    && read.status == 200,
                "MIG-02 while admission is closed a change answers 503 with Retry-After 5, and reads are served")
            checks.expect(
                deferredPairing.status == 503 && v1Error(deferredPairing)?.retryAfterSeconds == 5,
                "MIG-02 while admission is closed pairing answers 503 before the code is checked")
            host.close()
            transports.attach(nil)
            _ = try LisaHost.setCoreAdmission(settings: core.settings, open: true, now: clock.now())
            host = try core.open()
            transports.attach(try core.deviceAPI(host))
            app = LegacyClient(transport: host.deviceTransport, credential: paired.credential)
            let reopened = try await app.send(.post, "/v1/tasks", requestID: "legacy-task-0003", body: later)
            checks.expect(
                reopened.status == 201 && !isReplayed(reopened),
                "MIG-02 once admission opens the queued change is applied, never replayed from the 503")
            // Admission opens only while no host runs, and R1's pairing codes live in the host's memory: the code
            // from before the restart is gone, and the owner gives a new one (R2-DEC-46 corrects R2-DEC-44 here).
            let device = LegacyClient(transport: host.deviceTransport, credential: nil)
            let staleCode = try await device.send(
                .post, "/v1/devices/pair", requestID: "legacy-pair-0003", body: pairWhileClosed)
            owner = LegacyClient(transport: host.ownerTransport, credential: nil)
            let fresh = try decodeV1(
                PairingCodeDTO.self,
                try await owner.send(.post, "/v1/devices/pairing-codes", requestID: "legacy-code-0003"))
            let pairedLater = try await device.send(
                .post, "/v1/devices/pair", requestID: "legacy-pair-0004",
                body: PairDeviceRequest(
                    code: fresh.code, installationID: pairWhileClosed.installationID, name: pairWhileClosed.name,
                    deviceClass: .iPhone, appBundleID: pairWhileClosed.appBundleID, environment: .development))
            checks.expect(
                staleCode.status == 401 && pairedLater.isSuccess,
                "MIG-02 once admission opens, a code from before the restart is gone and a new code pairs")

            // The app removes itself; its credential stops at once (R2-DEC-44).
            let removed = try await app.send(.delete, "/v1/devices/\(paired.device.id)", requestID: "legacy-remove-01")
            let afterRemoval = try await app.send(.get, "/v1/tasks")
            checks.expect(
                removed.isSuccess && afterRemoval.status == 401,
                "API-01 an R1 app removes itself and its credential is refused at once")
        }
        return checks.outcome(
            expected:
                "R1 apps keep v1; their changes and the owner's are decided in Core's ledger with R1's replay; "
                + "closed admission defers them; credentials stay apart", context: context)
    }
}
