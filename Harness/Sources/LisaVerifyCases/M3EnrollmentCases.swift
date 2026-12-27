// M3 enrollment cases (R2 plan §4.2, §9 M3, §10 S-04/05): the owner's invitation, the device's preflight and pins,
// first-bootstrap enrollment with its identical retry, the owner's view of enrolled devices, and the data directory's
// single owner. Core is the real host in Core mode, in process (CoreBench.swift); the devices are the production
// enrollment client over in-process transports. Fixture evidence: no TLS handshake, Apple platform or physical
// device takes part.

import Foundation
import LisaAPIContract
import LisaCoreLink
import LisaCrypto
import LisaHost
import LisaSyncProtocol
import LisaTime
import LisaTrust
import LisaVerifyKit

func coreDescriptor(
    _ id: String, _ title: String, session: String, scenarios: [String], requirements: [String], procedure: String
) -> CaseDescriptor {
    CaseDescriptor(
        id: id, title: title, session: session, scenarios: scenarios, requirements: requirements, milestone: "M3",
        modes: [.fixture], executor: .agent, level: .fixturePass,
        effects: ["run-directory files", "Lisa Core data directories and SQLite databases in the case directory"],
        procedure: procedure,
        retest: "lisa-verify run --session \(session) after any change to Lisa Core, its host, APIs or device clients")
}

/// A fresh clock at the harness's fixed instant.
func benchClock() -> ManualWallClock { ManualWallClock(Date(millisecondsSince1970: benchInstant)) }

/// Every encoding in which a secret's bytes could appear in a request body or a file.
func secretForms(_ secret: Data) -> [Data] {
    let base64 = secret.base64EncodedString()
    let base64URL = base64.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
    let hex = secret.map { String(format: "%02x", $0) }.joined()
    return [secret, Data(base64.utf8), Data(base64URL.utf8), Data(hex.utf8), Data(hex.uppercased().utf8)]
}

/// `body` with a later request time: other bytes for the same attempt, which only a party holding the owner text and
/// the device's key could send.
func laterRequest(_ body: EnrollmentRequestBody) throws -> EnrollmentRequestBody {
    try EnrollmentRequestBody(
        attempt: body.attempt, dataset: body.dataset, issuer: body.issuer, mode: body.mode, leafPin: body.leafPin,
        caDigest: body.caDigest, installation: body.installation, incarnation: body.incarnation, name: body.name,
        deviceClass: body.deviceClass, signingKey: body.signingKey, transportKey: body.transportKey,
        certificateDigest: body.certificateDigest, exportKey: body.exportKey,
        credentialVerifier: body.credentialVerifier, proof: body.proof,
        requestedMilliseconds: body.requestedMilliseconds + 1)
}

/// Whether any form of `secret` appears in `data`.
func contains(_ data: Data, anyFormOf secret: Data) -> Bool {
    secretForms(secret).contains { data.range(of: $0) != nil }
}

/// The files under `directory` that hold any form of `secret`, as paths relative to it.
func files(under directory: URL, holding secret: Data) throws -> [String] {
    var found = [String]()
    let keys: [URLResourceKey] = [.isRegularFileKey]
    guard let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: keys) else {
        throw BenchFailure("cannot read \(directory.lastPathComponent)")
    }
    for case let url as URL in walker where try url.resourceValues(forKeys: Set(keys)).isRegularFile == true {
        if contains(try Data(contentsOf: url), anyFormOf: secret) {
            found.append(String(url.path.dropFirst(directory.path.count + 1)))
        }
    }
    return found
}

// MARK: Preflight and pins

struct EnrollmentPreflightCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-PREFLIGHT", "Enrollment preflight and pins", session: "M3-CORE", scenarios: ["S-04", "S-05"],
        requirements: ["TRUST-01", "TRUST-02", "ADD1-06"],
        procedure: """
            Opens a synthetic Lisa Core in process and creates the owner's invitation. Checks the owner-text preflight \
            (expiry, device class, altered text) and the pin policy (host, current and next pins, ca mode without its \
            digest). Lets the enrollment client try with an expired invitation, the wrong device class and a Core \
            whose signing key the owner text does not name, then enrolls. Expects no request on a preflight refusal, \
            no enrollment request after a challenge that does not verify, no token byte in any request before Core's \
            challenge verifies, and the challenge before the enrollment request.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "preflight") { checks in
            let clock = benchClock()
            let core = try CoreBench(in: context.scratch, name: "core", clock: clock)
            let host = try core.open()
            defer { host.close() }
            let transports = BenchTransports(core: core)
            transports.attach(try core.deviceAPI(host))
            let created = try await CoreBench.invite(host, name: "Preflight Mac")
            let text = created.ownerText
            let invitation = try PairInvitation(ownerText: text)
            let now = clock.now().millisecondsSince1970

            // Owner-text preflight (plan §4.2): decoded strictly, unexpired, for this device class.
            checks.expect(
                (try? OwnerTextPreflight.evaluate(text, deviceClass: .mac, nowMilliseconds: now)) == invitation,
                "S-04 the owner text passes preflight on the intended device class")
            checks.expect(
                (try? OwnerTextPreflight.evaluate(
                    text, deviceClass: .mac, nowMilliseconds: invitation.expiresMilliseconds)) == nil,
                "S-04 an expired owner text is refused")
            checks.expect(
                (try? OwnerTextPreflight.evaluate(text, deviceClass: .iphone, nowMilliseconds: now)) == nil,
                "S-04 an owner text for another device class is refused")
            checks.expect(
                (try? OwnerTextPreflight.evaluate(String(text.dropLast(3)), deviceClass: .mac, nowMilliseconds: now))
                    == nil, "S-04 an altered owner text is refused")
            checks.expect(
                invitation.leafPin == core.tlsPin && invitation.origin == benchCoreOrigin
                    && invitation.coreKey == core.signingKey.publicKey,
                "S-05 the owner text pins Core's TLS key and names its origin and signing key")

            // The pin policy, on every connection (plan §4.2).
            let other = Digests.sha256(Data("another key".utf8))
            checks.expect(
                (try? CorePinPolicy.evaluate(
                    presentedHost: benchCoreHost, presentedLeafDigest: core.tlsPin, invitation: invitation))
                    == .pinnedLeaf, "S-05 Core's pinned leaf on Core's host is accepted")
            checks.expect(
                (try? CorePinPolicy.evaluate(
                    presentedHost: "other.lisa-verify.invalid", presentedLeafDigest: core.tlsPin,
                    invitation: invitation)) == nil, "S-05 the pinned key on another host is refused")
            checks.expect(
                (try? CorePinPolicy.evaluate(
                    presentedHost: benchCoreHost, presentedLeafDigest: other, invitation: invitation)) == nil,
                "S-05 a leaf that matches no pin is refused")
            checks.expect(
                (try? CorePinPolicy.evaluate(
                    presentedHost: benchCoreHost, presentedLeafDigest: other, origin: benchCoreOrigin, mode: .pin,
                    pins: [core.tlsPin, other], caDigest: nil)) == .pinnedLeaf,
                "S-05 an authorized next pin is accepted beside the current one")
            checks.expect(
                (try? CorePinPolicy.evaluate(
                    presentedHost: benchCoreHost, presentedLeafDigest: core.tlsPin, origin: benchCoreOrigin,
                    mode: .ca, pins: [core.tlsPin], caDigest: nil)) == nil,
                "S-05 ca mode without the owner CA's digest is refused")

            // The client sends nothing on a preflight refusal.
            let phone = try BenchCandidate(
                name: "Preflight Phone", deviceClass: .iphone, clock: clock, transports: transports)
            await expectRefusedBeforeSending(
                &checks, phone.enrollment(transports, clock: clock), text, try phone.identity(),
                "S-04 a device of another class")
            let late = ManualWallClock(Date(millisecondsSince1970: invitation.expiresMilliseconds))
            let mac = try BenchCandidate(name: "Preflight Mac", clock: clock, transports: transports)
            await expectRefusedBeforeSending(
                &checks, mac.enrollment(transports, clock: late), text, try mac.identity(),
                "S-04 a device whose clock is past the expiry")
            checks.expect(transports.carried.isEmpty, "S-04 no request was sent after a preflight refusal")

            // A challenge for this invitation signed by a key the owner text does not name, as a party holding Core's
            // TLS key could make: it is refused, and the token stays on the device.
            let impostor = SoftwareP256SigningKey()
            transports.rewriteReply(to: "/v2/challenges") { body in
                let limits = ProtocolLimits.standard.controlJSON
                let answer = try EnrollmentChallengeAnswer(canonicalBytes: body, limits: limits)
                let genuine = try SignedMessage<BootstrapChallengeBody>(
                    canonicalBytes: answer.challenge, limits: limits)
                let forged = try BootstrapChallengeBody(
                    challenge: genuine.body.challenge, enrollmentID: genuine.body.enrollmentID,
                    dataset: genuine.body.dataset, nonce: genuine.body.nonce,
                    expiresMilliseconds: genuine.body.expiresMilliseconds, signerKeyID: KeyID(impostor.publicKey))
                let signed = try await SignedMessage.sign(forged, with: impostor)
                return EnrollmentChallengeAnswer(challenge: signed.canonicalBytes).canonicalBytes
            }
            var refusedChallenge = false
            do {
                _ = try await mac.enrollment(transports, clock: clock).enroll(
                    ownerText: text, identity: try mac.identity())
            } catch DeviceEnrollmentError.invalidChallenge {
                refusedChallenge = true
            }
            let tried = transports.carried
            checks.expect(refusedChallenge, "S-05 a challenge not signed by the named Core key is refused")
            checks.expect(
                tried.map(\.path) == ["/v2/challenges"],
                "S-05 only the token-free challenge was sent; no enrollment request followed")
            checks.expect(
                !tried.contains { contains($0.body, anyFormOf: invitation.token) },
                "S-05 no token byte left the device")
            checks.expect(try mac.vault.attempt() == nil, "S-05 the refused attempt stored nothing")

            // Core's own challenge: the challenge first, then the request.
            let progress = try await mac.enrollment(transports, clock: clock).enroll(
                ownerText: text, identity: try mac.identity())
            let genuine = Array(transports.carried.dropFirst(tried.count))
            if case .paired = progress {
                checks.expect(true, "S-04 the device enrolls with the owner's invitation")
            } else {
                checks.expect(false, "S-04 the device enrolls with the owner's invitation (\(progress))")
            }
            checks.expect(
                genuine.map(\.path) == ["/v2/challenges", "/v2/enrollment", "/v2/trust"],
                "S-05 the challenge comes first, then the request, then trust fetched as the new member")
            checks.expect(
                genuine.first.map { !contains($0.body, anyFormOf: invitation.token) } ?? false,
                "S-05 the challenge request carries no token byte")
        }
        return checks.outcome(
            expected:
                "preflight and pins refuse before anything is sent; the token is sent only after Core's challenge "
                + "verifies", context: context)
    }

    func expectRefusedBeforeSending(
        _ checks: inout Checks, _ enrollment: DeviceEnrollment, _ text: String, _ identity: CandidateIdentity,
        _ name: String
    ) async {
        do {
            _ = try await enrollment.enroll(ownerText: text, identity: identity)
            checks.expect(false, "\(name) is refused before sending")
        } catch DeviceEnrollmentError.refusedBeforeSending {
            checks.expect(true, "\(name) is refused before sending")
        } catch {
            checks.expect(false, "\(name) is refused before sending (\(error))")
        }
    }
}

// MARK: First-bootstrap enrollment

struct FirstEnrollmentCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-ENROLL", "First-bootstrap enrollment, exact retry and the owner's devices", session: "M3-CORE",
        scenarios: ["S-04", "S-05", "L32", "D07"], requirements: ["TRUST-01", "ADD1-06", "SYNC-03", "OPS-01"],
        procedure: """
            Opens a synthetic Lisa Core in process. Enrolls a device whose first committed reply is lost, then resumes \
            it; sends Core other signed bytes for the used invitation; tries the used invitation again with another \
            device; cancels another invitation and tries it; reviews the devices never seen since enrollment before \
            and after the device's first member request; scans Core's data directory for the invitation tokens; and \
            opens the data directory a second time. Expects the identical request on retry and one membership, other \
            bytes for the used invitation refused as a conflict, used and cancelled invitations refused at their \
            token-free challenge with no new device, the device listed as never seen until it is, no token in any \
            file, and the second runtime refused.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "enroll") { checks in
            let clock = benchClock()
            let core = try CoreBench(in: context.scratch, name: "core", clock: clock)
            let host = try core.open()
            defer { host.close() }
            let transports = BenchTransports(core: core)
            transports.attach(try core.deviceAPI(host))
            var tokens = [Data]()

            // The committed reply is lost; the identical request recovers it (S-04/05, plan §4.2).
            let first = try await CoreBench.invite(host, name: "Bench Mac")
            tokens.append(try PairInvitation(ownerText: first.ownerText).token)
            let mac = try BenchCandidate(name: "Bench Mac", clock: clock, transports: transports)
            transports.loseReplies(to: "/v2/enrollment")
            let lost = try await mac.enrollment(transports, clock: clock).enroll(
                ownerText: first.ownerText, identity: try mac.identity())
            if case .waiting(.unreachable) = lost {
                checks.expect(true, "S-04 a lost committed reply leaves the attempt waiting")
            } else {
                checks.expect(false, "S-04 a lost committed reply leaves the attempt waiting (\(lost))")
            }
            // The never-seen review (R2-DEC-21): Core committed the device, which has not authenticated yet.
            var devices = try await CoreBench.devices(host)
            var status = try await CoreBench.status(host)
            checks.expect(
                devices.devices.count == 1 && devices.devices.first?.firstSeenAt == nil
                    && devices.devices.first?.enrolledAt != nil && status.neverSeenDevices == 1,
                "S-04 a committed device not yet seen is listed for the owner's review")
            let resumed = try await mac.enrollment(transports, clock: clock).resume(identity: try mac.identity())
            var membership: EnrolledMembership?
            if case .paired(let paired) = resumed { membership = paired }
            checks.expect(membership != nil, "S-04 the resumed attempt is paired")
            let requests = transports.carried.filter { $0.path == "/v2/enrollment" }
            checks.expect(
                requests.count == 2 && requests.allSatisfy(\.delivered) && requests[0].body == requests[1].body
                    && requests.allSatisfy { $0.status == 200 },
                "S-04 the retry sent the identical request and Core answered both with its result")
            devices = try await CoreBench.devices(host)
            status = try await CoreBench.status(host)
            checks.expect(
                devices.devices.count == 1 && devices.devices.first?.installation == membership?.installation.text,
                "S-04 Core enrolled exactly one installation")
            checks.expect(
                devices.devices.first?.firstSeenAt != nil && status.neverSeenDevices == 0,
                "S-04 the device's first member request, its trust fetch, records its first sighting")
            checks.expect(
                try await mac.enrollment(transports, clock: clock).membership() == membership && membership != nil,
                "S-04 the device keeps one published membership")

            // Other signed bytes for the used invitation conflict, and Core hands out no result (plan §4.2: never
            // consume twice): the committed request with a later request time, signed with the device's own key. The
            // device's client never sends such bytes, since Core refuses a used invitation's challenge.
            guard let committedBytes = requests.first?.body else {
                throw BenchFailure("no enrollment request was carried")
            }
            let committed = try SignedEnrollmentRequest(
                canonicalBytes: committedBytes, limits: ProtocolLimits.standard.controlJSON)
            let altered = try await SignedEnrollmentRequest.sign(laterRequest(committed.body), with: mac.signer)
            let firstInvitation = try PairInvitation(ownerText: first.ownerText)
            let link = HTTPEnrollmentLink(
                transport: try transports.transport(
                    to: try CoreEndpoint(origin: firstInvitation.origin, pins: [firstInvitation.leafPin]),
                    presenting: mac.references))
            var mark = transports.carried.count
            let conflicting = try? await link.enroll(altered.canonicalBytes)
            let conflictCarried = Array(transports.carried.dropFirst(mark))
            devices = try await CoreBench.devices(host)
            checks.expect(
                conflicting == nil && conflictCarried.map(\.path) == ["/v2/enrollment"]
                    && conflictCarried.first?.status == 409 && devices.devices.count == 1,
                "S-04 other bytes for the used invitation conflict (409): no result returned, no device enrolled")

            // A used invitation and a cancelled one enroll no device: Core refuses each at its token-free challenge,
            // before any request carries the token.
            let other = try BenchCandidate(name: "Second Mac", clock: clock, transports: transports)
            mark = transports.carried.count
            let reused = try? await other.enrollment(transports, clock: clock).enroll(
                ownerText: first.ownerText, identity: try other.identity())
            let reuseCarried = Array(transports.carried.dropFirst(mark))
            checks.expect(!isPaired(reused), "S-04 a used invitation enrolls no second device")
            let cancelled = try await CoreBench.invite(host, name: "Cancelled Mac")
            tokens.append(try PairInvitation(ownerText: cancelled.ownerText).token)
            let cancellation = try await CoreBench.owner(
                host, .post, "/admin/core/invitations/\(cancelled.invitation.enrollment)/cancel")
            checks.expect(cancellation.status == 200, "S-04 the owner cancels an open invitation")
            let third = try BenchCandidate(name: "Cancelled Mac", clock: clock, transports: transports)
            mark = transports.carried.count
            let refused = try? await third.enrollment(transports, clock: clock).enroll(
                ownerText: cancelled.ownerText, identity: try third.identity())
            let cancelCarried = Array(transports.carried.dropFirst(mark))
            checks.expect(!isPaired(refused), "S-04 a cancelled invitation enrolls no device")
            checks.expect(
                reuseCarried.map(\.path) == ["/v2/challenges"] && reuseCarried.first?.status == 409
                    && cancelCarried.map(\.path) == ["/v2/challenges"] && cancelCarried.first?.status == 403,
                "S-04 Core refuses the used (409) and the cancelled (403) invitation at its challenge; no token is sent"
            )
            // A transport certificate valid for longer than Core binds a device's (plan §4.1) is refused.
            let longLived = try await CoreBench.invite(host, name: "Long-lived Mac")
            tokens.append(try PairInvitation(ownerText: longLived.ownerText).token)
            let fourth = try BenchCandidate(
                name: "Long-lived Mac", clock: clock, transports: transports, lifetimeDays: 400)
            let tooLong = try? await fourth.enrollment(transports, clock: clock).enroll(
                ownerText: longLived.ownerText, identity: try fourth.identity())
            checks.expect(
                tooLong == .closed(.refused(.invalidValue)),
                "S-05 a certificate valid for longer than Core binds a device's is refused")
            devices = try await CoreBench.devices(host)
            checks.expect(devices.devices.count == 1, "S-04 the refused attempts added no device")
            let invitations = try CoreBench.decode(
                CoreInvitationsDTO.self, try await CoreBench.owner(host, .get, "/admin/core/invitations"))
            let states = Dictionary(uniqueKeysWithValues: invitations.invitations.map { ($0.enrollment, $0.state) })
            checks.expect(
                states[first.invitation.enrollment] == .committed
                    && states[cancelled.invitation.enrollment] == .cancelled,
                "S-04 the owner sees the used invitation committed and the other cancelled")

            // The membership's credential and certificate authenticate member requests at the roster's origin and
            // pins.
            if let membership {
                let trust = try membership.verifiedTrust()
                let link = try HTTPCoreLink(
                    transport: try transports.transport(
                        to: try CoreEndpoint(origin: trust.core.origin, pins: trust.core.tlsPins),
                        presenting: membership.references), credential: membership.credential)
                checks.expect(
                    (try? await link.capabilities()) != nil,
                    "S-04 the member's credential and certificate authenticate a member request")
            }

            // No invitation token in Core's files: Core keeps only a hash (plan §4.2).
            let holding = try tokens.flatMap { try files(under: core.directory, holding: $0) }
            checks.expect(holding.isEmpty, "S-05 no invitation token is stored or logged in Core's data directory")

            // One runtime per data directory (D07 portable portion).
            var second: Error?
            do {
                let again = try core.open()
                again.close()
            } catch {
                second = error
            }
            checks.expect(
                second.map { "\($0)".contains("owned by another Lisa runtime") } ?? false,
                "D07 a second runtime cannot open the same data directory")
            var offline: Error?
            do {
                _ = try LisaHost.backupCore(
                    settings: core.settings, secrets: core.secrets,
                    to: context.scratch.appendingPathComponent("refused-backup"), now: clock.now())
            } catch {
                offline = error
            }
            checks.expect(offline != nil, "D07 an offline command refuses the data directory a runtime holds")
        }
        return checks.outcome(
            expected: "one membership per invitation across retries; refusals add nothing; the owner's review and the "
                + "single runtime hold; no token at rest", context: context)
    }
}

func isPaired(_ progress: EnrollmentProgress?) -> Bool {
    if case .paired = progress { return true }
    return false
}
