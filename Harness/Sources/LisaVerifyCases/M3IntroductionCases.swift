// M3 introduction case (R2 plan §4.3, §4.4, §5.1, §10 F-02): an enrolled member introduces a device it paired with;
// the owner reviews the exact request and decides at Core; delegation admits a device at once only under the current
// policy; withdrawal, rejection and the presenter's revocation leave no device. Core is the real host in Core mode, in
// process (CoreBench.swift); the presenter and the candidates are the production introduction and enrollment clients.
// The pairing channel between the two devices is the platform's (M5): the case hands the transcript and the
// confirmations from one device to the other.

import Foundation
import LisaAPIContract
import LisaCoreLink
import LisaCrypto
import LisaHost
import LisaSyncProtocol
import LisaTime
import LisaTrust
import LisaVerifyKit

/// The protocol error code that `operation` throws, or nil when it throws none or succeeds.
func protocolCode<Value>(_ operation: () async throws -> Value) async -> ProtocolErrorCode? {
    do {
        _ = try await operation()
        return nil
    } catch let error as ProtocolError {
        return error.code
    } catch {
        return nil
    }
}

/// Whether `operation` is refused before anything is sent.
func refusedBeforeSending(_ operation: () async throws -> EnrollmentProgress) async -> Bool {
    do {
        _ = try await operation()
        return false
    } catch DeviceEnrollmentError.refusedBeforeSending {
        return true
    } catch {
        return false
    }
}

func isOwnerApproval(_ progress: EnrollmentProgress?) -> Bool {
    if case .waiting(.ownerApproval) = progress { return true }
    return false
}

/// The owner's listing of introductions.
func introductions(_ host: LisaHost) async throws -> [CoreIntroductionDTO] {
    try CoreBench.decode(
        CoreIntroductionsDTO.self, try await CoreBench.owner(host, .get, CoreAdministrationRoutes.introductions)
    ).introductions
}

struct IntroductionCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-INTRODUCE", "Introductions, the owner's decision and delegation", session: "M3-CORE",
        scenarios: ["F-02", "S-04", "S-05"], requirements: ["TRUST-01", "TRUST-05", "ADD1-04", "ADD1-05", "ADD1-06"],
        procedure: """
            Opens a synthetic Lisa Core in process and enrolls a presenter. Pairs it with candidates and lets it \
            introduce them: one the owner approves after refused decisions on another request and version, one \
            admitted at once under the presenter's delegation, one signed under an earlier delegation policy that the \
            owner rejects, one the presenter withdraws before it arrives, and one left waiting when the owner revokes \
            the presenter. Also asks the presenter to introduce for a Core named otherwise than in its trust and a \
            name over two lines. Expects refusals before signing or sending, the pending answer and nothing granted \
            while the owner decides, the owner's review of the exact request, one device per approved or delegated \
            introduction, and no device from a rejected, withdrawn or invalidated one.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "introduce") { checks in
            let clock = benchClock()
            let core = try CoreBench(in: context.scratch, name: "core", clock: clock)
            let host = try core.open()
            defer { host.close() }
            let transports = BenchTransports(core: core)
            let api = try core.deviceAPI(host)
            transports.attach(api)
            let presenter = try await CoreBench.enroll(
                host, name: "Presenter Mac", clock: clock, transports: transports)
            let first = try presenter.membership.verifiedTrust()
            let now = clock.now().millisecondsSince1970

            // The presenter refuses before signing (plan §4.3, R2-DEC-25).
            let stranger = try BenchCandidate(
                name: "Stranger iPad", deviceClass: .ipad, clock: clock, transports: transports)
            let elsewhere = try await BenchPairing(
                presenter: presenter, trust: first, candidate: stranger, nowMilliseconds: now,
                origin: "https://other.lisa-verify.invalid:8443")
            let otherCore = await protocolCode {
                try await elsewhere.introduce(presenter, trust: first, nowMilliseconds: now)
            }
            checks.expect(
                otherCore == .bindingMismatch,
                "S-05 the presenter refuses a transcript that names Core otherwise than its trust")
            let twoLines = try BenchCandidate(
                name: "Two\nLines", deviceClass: .iphone, clock: clock, transports: transports)
            let lines = try await BenchPairing(
                presenter: presenter, trust: first, candidate: twoLines, nowMilliseconds: now)
            let lineCode = await protocolCode {
                try await lines.introduce(presenter, trust: first, nowMilliseconds: now)
            }
            checks.expect(lineCode == .invalidValue, "ADD1-06 the presenter refuses a candidate name over two lines")

            // F-02: without the delegation the owner decides separately; the device waits with nothing granted.
            let ipad = try BenchCandidate(
                name: "Scanner iPad", deviceClass: .ipad, clock: clock, transports: transports)
            let pairing = try await BenchPairing(
                presenter: presenter, trust: first, candidate: ipad, nowMilliseconds: now)
            let introduction = try await pairing.introduce(presenter, trust: first, nowMilliseconds: now)
            checks.expect(
                introduction.body.delegationPolicy == nil,
                "F-02 a presenter without the delegation leaves the decision to the owner")
            let confirmed = try pairing.confirmed(introduction)
            checks.expect(
                (try? ConfirmedIntroduction(
                    transcript: pairing.transcript, displayConfirmation: pairing.scanner,
                    scannerConfirmation: pairing.display, introduction: introduction)) == nil,
                "ADD1-04 the candidate refuses confirmations that are not each its role's")
            let before = transports.carried.count
            let notCandidate = await refusedBeforeSending {
                try await stranger.enrollment(transports, clock: clock).enroll(
                    confirmed, identity: try stranger.identity())
            }
            checks.expect(
                notCandidate && transports.carried.count == before,
                "S-04 a device that is not the transcript's candidate is refused before sending")
            let waiting = try await ipad.enrollment(transports, clock: clock).enroll(
                confirmed, identity: try ipad.identity())
            let sent = Array(transports.carried.dropFirst(before))
            if case .waiting(.ownerApproval(let deadline)) = waiting {
                checks.expect(
                    deadline <= introduction.body.expiresMilliseconds,
                    "F-02 the introduced device waits for the owner's approval until the introduction expires")
            } else {
                checks.expect(false, "F-02 the introduced device waits for the owner's approval (\(waiting))")
            }
            checks.expect(
                sent.map(\.path) == ["/v2/enrollment"] && sent.first?.status == 202,
                "F-02 the introduction is the proof: no challenge comes first, and Core answers 202 pending")
            let attempt = try await ipad.enrollment(transports, clock: clock).attempt()
            if let attempt, let credential = attempt.credential {
                let pending = try HTTPCoreLink(
                    transport: try transports.transport(
                        to: try CoreEndpoint(origin: first.core.origin, pins: first.core.tlsPins),
                        presenting: ipad.references), credential: credential)
                checks.expect(
                    (try? await pending.capabilities()) == nil,
                    "TRUST-05 a waiting device's credential authenticates nothing")
            } else {
                checks.expect(false, "TRUST-05 a waiting device's credential authenticates nothing (no attempt)")
            }
            var devices = try await CoreBench.devices(host)
            checks.expect(devices.devices.count == 1, "ADD1-05 nothing is granted while the introduction waits")
            let again = try await ipad.enrollment(transports, clock: clock).resume(identity: try ipad.identity())
            let submissions = Array(transports.carried.filter { $0.path == "/v2/enrollment" }.suffix(2))
            checks.expect(
                isOwnerApproval(again) && submissions.count == 2 && submissions[0].body == submissions[1].body
                    && submissions.allSatisfy { $0.status == 202 },
                "F-02 the identical request answers 202 again while the owner has not decided")

            // The owner's review binds the exact request (R2-DEC-24).
            var listing = try await introductions(host)
            let entry = listing.first {
                $0.session == pairing.transcript.session.text && $0.presenter == presenter.installation.text
            }
            let review = entry?.review
            let status = try await CoreBench.status(host)
            checks.expect(
                entry?.state == .waitingForOwnerApproval && entry?.name == "Scanner iPad"
                    && review?.pendingVersion == 1 && review?.comparisonCode == pairing.transcript.comparisonCode
                    && review?.comparisonCode.count == 8 && review?.installation == attempt?.installation.text
                    && review?.signingKeyID == KeyID(ipad.signer.publicKey).hex
                    && entry?.requestDigest == attempt?.requestDigest.text && status.waitingIntroductions == 1,
                "F-02 the owner reviews the comparison code both screens showed and the request it would enroll")
            let approval = CoreAdministrationRoutes.approval(
                presenter: presenter.installation.text, session: pairing.transcript.session.text)
            let digest = attempt?.requestDigest.text ?? ""
            let decision: [String: any Sendable] = ["pendingVersion": 1, "requestDigest": digest]
            let decisionBody = try JSONSerialization.data(withJSONObject: [
                "pendingVersion": 1, "requestDigest": digest,
            ])
            let onDevices = api.handle(
                APIRequest(
                    method: .post, path: approval, headers: ["Content-Type": "application/json"], body: decisionBody),
                clientLeaf: presenter.candidate.certificate.leaf)
            let another = try Digest256(bytes: Digests.sha256(Data("another request".utf8))).text
            let staleDigest = try await CoreBench.owner(
                host, .post, approval, json: ["pendingVersion": 1, "requestDigest": another])
            let staleVersion = try await CoreBench.owner(
                host, .post, approval, json: ["pendingVersion": 2, "requestDigest": digest])
            listing = try await introductions(host)
            let stillWaiting =
                listing.first { $0.session == pairing.transcript.session.text }?.state == .waitingForOwnerApproval
            checks.expect(
                !onDevices.isSuccess && stillWaiting,
                "TRUST-05 the owner's decision is not served to devices")
            checks.expect(
                staleDigest.status == 409 && staleVersion.status == 409 && stillWaiting,
                "F-02 a decision naming another request or pending version is refused, and the introduction waits")
            let approved = try CoreBench.decode(
                CoreIntroductionDecidedDTO.self, try await CoreBench.owner(host, .post, approval, json: decision))
            checks.expect(
                approved.introduction.state == .committed && !approved.introduction.delegated
                    && approved.introduction.installation == attempt?.installation.text,
                "F-02 the owner's approval of the reviewed request enrolls the device, not delegated")
            let paired = try await ipad.enrollment(transports, clock: clock).resume(identity: try ipad.identity())
            var ipadMembership: EnrolledMembership?
            if case .paired(let membership) = paired { ipadMembership = membership }
            devices = try await CoreBench.devices(host)
            checks.expect(
                ipadMembership != nil && ipadMembership?.installation == attempt?.installation
                    && devices.devices.count == 2,
                "F-02 the identical request then recovers Core's result and the device pairs as reviewed")
            if let ipadMembership {
                let link = try BenchMember(candidate: ipad, membership: ipadMembership).link(transports)
                checks.expect(
                    (try? await link.capabilities()) != nil,
                    "ADD1-05 the approved device's own credential authenticates")
            }
            let twice = try await CoreBench.owner(host, .post, approval, json: decision)
            checks.expect(twice.status == 409, "F-02 a second decision on a decided introduction is refused")

            // Delegation admits at once, only under the dataset's current policy (R2-DEC-23).
            let delegation = CoreAdministrationRoutes.delegation(of: presenter.installation.text)
            let granted = try CoreBench.decode(
                CoreDelegationDTO.self, try await CoreBench.owner(host, .post, delegation, json: ["introduce": true]))
            let regranted = try CoreBench.decode(
                CoreDelegationDTO.self, try await CoreBench.owner(host, .post, delegation, json: ["introduce": true]))
            devices = try await CoreBench.devices(host)
            let holder = devices.devices.first { $0.installation == presenter.installation.text }
            checks.expect(
                granted.introduce && granted.changed && regranted.introduce && !regranted.changed
                    && regranted.rosterVersion == granted.rosterVersion
                    && holder?.capabilities.contains("introduce") == true,
                "ADD1-05 the owner delegates introductions to the presenter; granting again changes nothing")
            let delegated = try await presenter.refreshedTrust(first, transports: transports)
            let iphone = try BenchCandidate(
                name: "Delegated iPhone", deviceClass: .iphone, clock: clock, transports: transports)
            let atOnce = try await BenchPairing(
                presenter: presenter, trust: delegated, candidate: iphone, nowMilliseconds: now)
            let delegatedIntroduction = try await atOnce.introduce(presenter, trust: delegated, nowMilliseconds: now)
            let beforeDelegated = transports.carried.count
            let admitted = try await iphone.enrollment(transports, clock: clock).enroll(
                try atOnce.confirmed(delegatedIntroduction), identity: try iphone.identity())
            let delegatedSent = Array(transports.carried.dropFirst(beforeDelegated))
            checks.expect(
                delegatedIntroduction.body.delegationPolicy == delegated.body.policyVersion && isPaired(admitted)
                    && delegatedSent.first?.path == "/v2/enrollment" && delegatedSent.first?.status == 200,
                "F-02 under the current delegation Core admits the introduced device at once")
            listing = try await introductions(host)
            let delegatedEntry = listing.first { $0.session == atOnce.transcript.session.text }
            checks.expect(
                delegatedEntry?.state == .committed && delegatedEntry?.delegated == true,
                "F-02 the owner's listing marks the device enrolled under the presenter's delegation")

            // An introduction under an earlier policy waits; the owner rejects it.
            let policyChange = try await CoreBench.owner(
                host, .post, CoreAdministrationRoutes.delegation(of: attempt?.installation.text ?? ""),
                json: ["introduce": true])
            let mini = try BenchCandidate(
                name: "Earlier-policy iPad", deviceClass: .ipad, clock: clock, transports: transports)
            let earlier = try await BenchPairing(
                presenter: presenter, trust: delegated, candidate: mini, nowMilliseconds: now)
            let earlierIntroduction = try await earlier.introduce(presenter, trust: delegated, nowMilliseconds: now)
            let held = try await mini.enrollment(transports, clock: clock).enroll(
                try earlier.confirmed(earlierIntroduction), identity: try mini.identity())
            listing = try await introductions(host)
            let earlierEntry = listing.first { $0.session == earlier.transcript.session.text }
            checks.expect(
                policyChange.status == 200 && earlierIntroduction.body.delegationPolicy == delegated.body.policyVersion
                    && isOwnerApproval(held) && earlierEntry?.state == .waitingForOwnerApproval
                    && earlierEntry?.review?.delegationPolicy == delegated.body.policyVersion,
                "F-02 an introduction signed under an earlier delegation policy waits for the owner")
            let rejection = try await CoreBench.owner(
                host, .post,
                CoreAdministrationRoutes.rejection(
                    presenter: presenter.installation.text, session: earlier.transcript.session.text),
                json: [
                    "pendingVersion": Int(earlierEntry?.review?.pendingVersion ?? 0),
                    "requestDigest": earlierEntry?.requestDigest ?? "",
                ])
            let afterRejection = try await mini.enrollment(transports, clock: clock).resume(
                identity: try mini.identity())
            devices = try await CoreBench.devices(host)
            checks.expect(
                rejection.status == 200 && afterRejection == .closed(.rejected) && devices.devices.count == 3,
                "F-02 the owner's rejection enrolls no device and closes the device's attempt as rejected")

            // The presenter withdraws an introduction before its request arrives.
            let current = try await presenter.refreshedTrust(delegated, transports: transports)
            let phone = try BenchCandidate(
                name: "Withdrawn iPhone", deviceClass: .iphone, clock: clock, transports: transports)
            let withdrawn = try await BenchPairing(
                presenter: presenter, trust: current, candidate: phone, nowMilliseconds: now)
            let withdrawnIntroduction = try await withdrawn.introduce(presenter, trust: current, nowMilliseconds: now)
            let withdrawal = try await presenter.link(transports).withdrawIntroduction(withdrawn.transcript.session)
            checks.expect(
                withdrawal.state == .cancelled, "F-02 the presenter withdraws an introduction before it arrives")
            let late = try await phone.enrollment(transports, clock: clock).enroll(
                try withdrawn.confirmed(withdrawnIntroduction), identity: try phone.identity())
            listing = try await introductions(host)
            let withdrawnEntry = listing.first { $0.session == withdrawn.transcript.session.text }
            devices = try await CoreBench.devices(host)
            checks.expect(
                withdrawnIntroduction.body.delegationPolicy == current.body.policyVersion
                    && late == .waiting(.refusedWhileOpen(.forbidden)) && withdrawnEntry?.state == .cancelled
                    && withdrawnEntry?.name == nil && devices.devices.count == 3,
                "F-02 a withdrawn introduction enrolls no device, even under the current delegation")

            // Revoking the presenter invalidates its waiting introductions.
            let tablet = try BenchCandidate(
                name: "Invalidated iPad", deviceClass: .ipad, clock: clock, transports: transports)
            let invalidated = try await BenchPairing(
                presenter: presenter, trust: delegated, candidate: tablet, nowMilliseconds: now)
            let invalidatedIntroduction = try await invalidated.introduce(
                presenter, trust: delegated, nowMilliseconds: now)
            let pendingTablet = try await tablet.enrollment(transports, clock: clock).enroll(
                try invalidated.confirmed(invalidatedIntroduction), identity: try tablet.identity())
            let revoked = try await CoreBench.owner(
                host, .post, CoreAdministrationRoutes.revocation(of: presenter.installation.text))
            listing = try await introductions(host)
            let invalidatedEntry = listing.first { $0.session == invalidated.transcript.session.text }
            let afterRevocation = try await tablet.enrollment(transports, clock: clock).resume(
                identity: try tablet.identity())
            checks.expect(
                isOwnerApproval(pendingTablet) && revoked.status == 200 && invalidatedEntry?.state == .invalidated
                    && !isPaired(afterRevocation),
                "F-02 revoking the presenter invalidates its waiting introduction, which enrolls no device")
            var revokedRefused = false
            do {
                _ = try await presenter.link(transports).withdrawIntroduction(invalidated.transcript.session)
            } catch {
                revokedRefused = true
            }
            let regrant = try await CoreBench.owner(host, .post, delegation, json: ["introduce": true])
            checks.expect(
                revokedRefused && regrant.status == 409,
                "F-02 a revoked presenter is refused, and so is a delegation to it")
            let final = try await CoreBench.status(host)
            checks.expect(
                final.waitingIntroductions == 0 && final.activeDevices == 2 && final.revokedDevices == 1,
                "ADD1-05 only the approved and the delegated introductions enrolled devices")
        }
        return checks.outcome(
            expected:
                "one device per approved or delegated introduction; nothing granted while the owner decides; no device "
                + "from a refused, rejected, withdrawn or invalidated introduction", context: context)
    }
}
