// PROOF ONLY — Apps/Proof never ships. The pipeline of one established nearby connection under either design
// (plan §8.7): check the negotiated TLS version and suite, bind Design B's TLS peer to the roster, run the session
// layer, hand over Design A's discovery secret, apply deduplication, then the timed exchange of the harness role.

import Foundation
import LisaSyncProtocol
import LisaTrust
import Network

struct ProofSessionRunner: Sendable {
    let configuration: ProofNearbyConfiguration
    let roster: ProofRoster
    /// This side's identity for this connection: the enrolled keys or an injected fault's throwaway keys.
    let keys: ProofDeviceKeys
    /// The discovery secret this side hands over as a responder (nil while acting as a rejoining device).
    let handoverSecret: [UInt8]?
    /// The secret a rejoining initiator expects to receive, compared by digest only.
    let expectedSecret: [UInt8]?

    func run(
        connection: NWConnection, role: NearbyRole, pskKind: DesignAPSKEntry.Kind?,
        admit: @escaping @Sendable (ProofSessionAuthentication.Outcome) async -> Bool,
        stillLive: @escaping @Sendable () async -> Bool
    ) async -> ProofSessionReport {
        var report = ProofSessionReport(
            design: configuration.design.rawValue, role: role.rawValue,
            harnessRole: configuration.harnessRole.rawValue, fault: configuration.fault.rawValue,
            startedAtNanoseconds: ProofMonotonicClock.nowNanoseconds())
        report.pskIdentityKind = pskKind?.rawValue
        if configuration.design == .a { report.suitePolicy = configuration.suitePolicy.rawValue }
        report.interfaces = connection.currentPath?.availableInterfaces.map(\.name) ?? []
        let channel = NWConnectionFrameChannel(connection: connection)
        defer { channel.close() }
        do {
            let facts = try ProofTLSSessionFacts.read(from: connection)
            let peer = ProofPeerKeyPin.peer(for: ProofPeerKeyPin.leaf(of: connection), roster: roster)?.deviceID
            return await run(
                report: report, channel: channel, role: role, tls: facts, leafPeer: peer,
                fault: ProofConnectionFault.applied(configuration.fault, dialed: role == .initiator),
                observe: { _ in }, admit: admit, stillLive: stillLive)
        } catch {
            report.refusal = "tls-facts-unavailable"
            report.endedAtNanoseconds = ProofMonotonicClock.nowNanoseconds()
            return report
        }
    }

    func run(
        report initial: ProofSessionReport, channel: some ProofFrameChannel, role: NearbyRole,
        tls: ProofTLSSessionFacts, leafPeer: Identifier128?, fault: ProofFaultInjection,
        observe: @escaping ProofReadyPath.Observer,
        admit: @escaping @Sendable (ProofSessionAuthentication.Outcome) async -> Bool,
        stillLive: @escaping @Sendable () async -> Bool
    ) async -> ProofSessionReport {
        var report = initial
        report.appliedFault = fault.rawValue
        do {
            report.tlsVersionRaw = tls.protocolVersionRaw
            report.tlsVersion = ProofCipherSuiteNames.version(tls.protocolVersionRaw)
            report.cipherSuiteRaw = tls.cipherSuiteRaw
            report.cipherSuite = ProofCipherSuiteNames.suite(tls.cipherSuiteRaw)
            var tlsPeer: Identifier128?
            switch configuration.design {
            case .a:
                guard tls.protocolVersionRaw == 0x0303 else {
                    throw ProofSessionRefusal.tlsVersionNotAllowed(tls.protocolVersionRaw)
                }
                let forwardSecret = DesignAPSKSuites.isForwardSecret(tls.cipherSuiteRaw)
                report.forwardSecret = forwardSecret
                if configuration.suitePolicy == .forwardSecretOnly, !forwardSecret {
                    throw ProofSessionRefusal.suiteNotForwardSecret(tls.cipherSuiteRaw)
                }
            case .b:
                guard tls.protocolVersionRaw == 0x0304 else {
                    throw ProofSessionRefusal.tlsVersionNotAllowed(tls.protocolVersionRaw)
                }
                guard let peer = leafPeer else {
                    throw ProofSessionRefusal.unknownPeer
                }
                tlsPeer = peer
            }
            let outcome = try await ProofSessionAuthentication.run(
                on: channel, role: role, roster: roster,
                exporter: tls.exporter, identity: keys, tlsPeer: tlsPeer, appliedFault: fault, observe: observe,
                attempt: { report.attemptCode = $0 })
            report.verdictOutcome = ProofSessionEnding.positive
            report.authenticated = true
            report.authenticatedAtNanoseconds = ProofMonotonicClock.nowNanoseconds()
            report.peerDeviceID = outcome.peer.deviceID.hex
            report.peerLabel = outcome.peer.card.label
            report.sessionCode = outcome.sessionCode
            if configuration.design == .a {
                if role == .initiator {
                    let received = try await ProofSecretHandover.initiate(on: channel, needSecret: configuration.rejoin)
                    if configuration.rejoin {
                        report.rejoinSecretMatched = ProofSecretHandover.sameSecret(received, expectedSecret)
                    }
                } else {
                    try await ProofSecretHandover.respond(on: channel, secret: handoverSecret)
                }
            }
            guard await admit(outcome) else {
                report.closedByDeduplication = true

                report.endedAtNanoseconds = ProofMonotonicClock.nowNanoseconds()
                return report
            }
            // Both devices admit their sessions independently; a short settle lets the loser close first.
            try await Task.sleep(for: .milliseconds(1_500))
            guard await stillLive() else {
                report.closedByDeduplication = true

                report.endedAtNanoseconds = ProofMonotonicClock.nowNanoseconds()
                return report
            }
            switch configuration.harnessRole {
            case .sender:
                report.timing = try await ProofTimedExchange().drive(
                    on: channel, payloadBytes: configuration.framePayloadBytes,
                    sendOversizeHeader: fault == .oversizeFrameHeader)
                report.ending = report.timing?.ending.rawValue
                report.frameAfterHeader = report.timing?.frameAfterHeader
            case .receiver:
                report.echo = await ProofTimedExchange().echo(
                    on: channel, sendOversizeHeader: fault == .oversizeFrameHeader)
                report.ending = report.echo?.ending.rawValue
                report.frameAfterHeader = report.echo?.frameAfterHeader
            }

        } catch let refusal as ProofSessionRefusal {
            report.refusal = refusal.code
            if report.attemptCode != nil && !report.authenticated {
                report.verdictOutcome = ProofSessionEnding.verdict(refusal.code)
            }

        } catch {
            report.refusal = "session-interrupted"

        }
        report.endedAtNanoseconds = ProofMonotonicClock.nowNanoseconds()
        return report
    }
}
