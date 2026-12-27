// M3 re-anchor case (R2 plan §6 "Lost signer", §9 M3, §10 portions of S-09/10; R2-DEC-36–39): the owner replaces Core's
// lost signing key. The run holds Core for review as a restore does; its release opens the new key where the lost key
// ends and signs the proof that each device's `lisa-reanchor:2:` text names. A device trusts the new key only through
// its own text and the proof that text names, verified against the trust it holds; a missing, wrong or altered proof
// changes nothing. Core is the real host in Core mode, in process (CoreBench.swift); the devices are the production
// recovery client and engine. Fixture evidence on a synthetic dataset: the out-of-band delivery of the texts and the
// devices' platforms are M5's and X7's.

import Foundation
import LisaCoreLink
import LisaHost
import LisaSyncProtocol
import LisaVerifyKit

/// Where a device's recovery pass ended: its progress, or the error that stopped it.
enum PassResult {
    case progress(RecoveryPass)
    case failed(any Error)

    var untrusted: Bool {
        if case .failed(DeviceRecoveryError.untrusted) = self { return true }
        return false
    }

    var mismatch: Bool {
        if case .failed(DeviceRecoveryError.mismatch) = self { return true }
        return false
    }
}

struct ReanchorCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-REANCHOR", "Re-anchoring Core after the loss of its signing key", session: "M3-RECOVERY",
        scenarios: ["S-09/10"], requirements: ["TRUST-03", "CORE-06"],
        procedure: """
            Opens a synthetic Lisa Core and enrolls two members; one makes a change that Core decides. With the \
            host stopped, asks for a re-anchor that names a malformed key ID and one whose configured key is the \
            lost key, then configures the next key and re-anchors. Opens the held Core: checks a member's /v2 \
            request, Core's status and the device's recovery pass. Settles the review, asks for the release with \
            the lost key configured, releases it with the new key, opens admission and reads each device's text. \
            Opens Core with the lost key configured, then with the new key, and lets the device recover with no \
            text, with the other device's text, with its own text while the proof is altered in transit, with its \
            own text, and once the owner reauthorized it. Also reads a text altered by one character. Expects the \
            malformed and same-key runs and the release under the lost key refused; the run held as a restore is; \
            Core refusing to start with the lost key; each device's own text naming the new key; the device \
            refusing Core's new trust without its text, another device's text, an altered proof and an altered \
            text, with its trust unchanged; and, with its own text and proof, the new key trusted, then the \
            credential replaced and the member's change in sync.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "reanchor") { checks in
            let clock = benchClock()
            let core = try CoreBench(in: context.scratch, name: "core", clock: clock)
            let next = core.settingsWithNextKey
            let lostKey = core.signingKey.publicKey.fingerprintHex
            let newKey = core.nextSigningKey.publicKey.fingerprintHex
            let transports = BenchTransports(core: core)
            let macDirectory = context.scratch.appendingPathComponent("mac")
            try FileManager.default.createDirectory(at: macDirectory, withIntermediateDirectories: true)

            // Two members; the mac's change decided; the mac's engine under Core's current trust.
            let (mac, phone, lastTrust) = try await withHost(core) { host in
                transports.attach(try core.deviceAPI(host))
                defer { transports.attach(nil) }
                let mac = try BenchReplica(
                    try await CoreBench.enroll(host, name: "Anchor Mac", clock: clock, transports: transports),
                    name: "replica", in: macDirectory, clock: clock, transports: transports)
                let phone = try await CoreBench.enroll(
                    host, name: "Anchor iPhone", deviceClass: .iphone, clock: clock, transports: transports)
                _ = try await mac.save(.create, "k1", benchTask("Kept across the re-anchor"))
                guard try await mac.reconcile().decided == 1 else {
                    throw BenchFailure("Core did not decide the member's change")
                }
                let trust = try await mac.link.trust()
                try await mac.engine.updateTrust(trust)
                return (mac, phone, trust)
            }

            // The run: refused for a malformed key ID and while the lost key is still configured.
            clock.advance(by: 60)
            var malformedRefused = false
            do {
                _ = try LisaHost.reanchorCore(
                    settings: next, secrets: core.secrets, lostKey: "not-a-key-id", now: clock.now())
            } catch HostError.refused {
                malformedRefused = true
            }
            var sameKeyRefused = false
            do {
                _ = try LisaHost.reanchorCore(
                    settings: core.settings, secrets: core.secrets, lostKey: lostKey, now: clock.now())
            } catch HostError.refused {
                sameKeyRefused = true
            }
            let run = try LisaHost.reanchorCore(
                settings: next, secrets: core.secrets, lostKey: lostKey, now: clock.now())
            checks.expect(
                malformedRefused && sameKeyRefused && run.review.reanchor?.lostKeyID == lostKey
                    && run.review.reanchor?.newKeyID == newKey && !run.review.heldScopes.isEmpty,
                "S-09/10 the owner's re-anchor names the lost key and a new one, and holds Core; other requests refused"
            )

            let recovery = DeviceRecovery(vault: MemoryRecoveryVault(membership: mac.member.membership), clock: clock)
            let trust = try mac.member.membership.verifiedTrust()
            let macTransport = try transports.transport(
                to: try CoreEndpoint(origin: trust.core.origin, pins: trust.core.tlsPins),
                presenting: mac.member.membership.references)
            func pass(_ last: Data, text: String? = nil) async -> PassResult {
                do {
                    let statement = try text.map { try ReanchorStatement(ownerText: $0) }
                    return .progress(
                        try await recovery.recover(
                            engine: mac.engine, signer: mac.member.candidate.signer, lastTrust: last,
                            transport: macTransport, reanchor: statement))
                } catch {
                    return .failed(error)
                }
            }

            // Held as a restore is held.
            let (v2, status, held) = try await withHost(core, next) { host in
                transports.attach(try core.deviceAPI(host))
                defer { transports.attach(nil) }
                return (try await trustRefusal(mac), try await CoreBench.status(host), await pass(lastTrust))
            }
            var heldProgress = false
            if case .progress(let recorded) = held { heldProgress = isHeld(recorded.progress, run: run.review.restore) }
            checks.expect(
                v2?.code == .temporarilyUnavailable && status.recovery?.reanchorRun == true && !status.admissionOpen
                    && heldProgress,
                "S-09/10 the run holds Core as a restore does, and the device reports its evidence and waits")

            // The review and the release, which only the new key can make.
            _ = try LisaHost.confirmCoreRecoveryInventory(settings: next, restore: nil, now: clock.now())
            _ = try LisaHost.settleCoreDeliveries(
                settings: next, settlement: .cancelOpen, restore: nil, now: clock.now())
            var lostKeyRelease = false
            do {
                _ = try LisaHost.releaseCoreRestore(
                    settings: core.settings, secrets: core.secrets, restore: nil, now: clock.now())
            } catch HostError.refused {
                lostKeyRelease = true
            }
            let released = try LisaHost.releaseCoreRestore(
                settings: next, secrets: core.secrets, restore: nil, now: clock.now())
            _ = try LisaHost.setCoreAdmission(settings: next, open: true, now: clock.now())
            let macText = try LisaHost.coreReanchorText(
                settings: next, installation: mac.member.installation.text, now: clock.now())
            let phoneText = try LisaHost.coreReanchorText(
                settings: next, installation: phone.installation.text, now: clock.now())
            checks.expect(
                lostKeyRelease && released.confirmedEpoch != nil && released.review.reanchor?.confirmedAt != nil
                    && macText.newKeyID == newKey && phoneText.newKeyID == newKey && macText.text != phoneText.text
                    && macText.text.hasPrefix("lisa-reanchor:2:")
                    && macText.installation == mac.member.installation.text,
                "S-09/10 only the new key releases the run, and each device gets its own text naming the new key")
            let lostKeyRefusal = openRefusal(core, core.settings)
            checks.expect(
                lostKeyRefusal?.contains("the configured signing key is not the key Core signs with") == true,
                "S-09/10 Core no longer starts with the lost key configured")

            // The device: Core's new trust only through its own text and proof.
            var altered = Array(macText.text)
            let position = altered.count - 3
            altered[position] = altered[position] == "A" ? "B" : "A"
            var alteredTextRefused = false
            do {
                _ = try ReanchorStatement(ownerText: String(altered))
            } catch {
                alteredTextRefused = true
            }
            let (untexted, otherText, alteredProof, own, keyAfterRefusals) = try await withHost(core, next) { host in
                transports.attach(try core.deviceAPI(host))
                defer { transports.attach(nil) }
                let untexted = await pass(lastTrust)
                let otherText = await pass(lastTrust, text: phoneText.text)
                transports.rewriteReply(to: "/v2/recovery/reanchor") { body in
                    var changed = body
                    changed[changed.count / 2] ^= 0x01
                    return changed
                }
                let alteredProof = await pass(lastTrust, text: macText.text)
                let keyAfterRefusals = await mac.engine.trust.core.signingKeys.last?.key
                let own = await pass(lastTrust, text: macText.text)
                return (untexted, otherText, alteredProof, own, keyAfterRefusals)
            }
            checks.expect(
                untexted.untrusted && otherText.mismatch && alteredProof.untrusted && alteredTextRefused
                    && keyAfterRefusals == core.signingKey.publicKey,
                "S-09/10 the device refuses Core's new trust without its text, with another's, or altered; trust unchanged"
            )
            guard case .progress(let installed) = own else {
                throw BenchFailure("the device's own text failed: \(own)")
            }
            let trustedKey = await mac.engine.trust.core.signingKeys.last?.key
            checks.expect(
                isAwaitingOwner(installed.progress, run: run.review.restore) && installed.reanchorProof != nil
                    && installed.trust != nil && trustedKey == core.nextSigningKey.publicKey,
                "S-09/10 with its own text and the proof it names, the device trusts the new key and awaits the owner")

            // The owner's reauthorization, the new credential and the member's change in sync.
            let reauthorized = try LisaHost.reauthorizeCoreInstallation(
                settings: next, installation: mac.member.installation.text, now: clock.now())
            let (recovered, titles) = try await withHost(core, next) { host in
                transports.attach(try core.deviceAPI(host))
                defer { transports.attach(nil) }
                guard let newer = installed.trust else { throw BenchFailure("the pass verified no trust") }
                guard case .progress(let second) = await pass(newer, text: macText.text),
                    case .recovered(let membership) = second.progress
                else { throw BenchFailure("the device did not recover its credential") }
                let link = try BenchMember(candidate: mac.member.candidate, membership: membership).link(transports)
                _ = try await mac.engine.reconcile(with: link)
                return (membership, try mac.titles("k1"))
            }
            checks.expect(
                reauthorized.reanchorRun && recovered.credential != mac.member.membership.credential
                    && titles == ["Kept across the re-anchor"],
                "S-09/10 once reauthorized, the device replaces its credential and syncs the member's change")
        }
        return checks.outcome(
            expected: "a re-anchor that devices trust only through their own text and proof", context: context)
    }
}
