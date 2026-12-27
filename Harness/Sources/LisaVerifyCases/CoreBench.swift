// The M3 cases' Core (R2 plan §9 M3, §10): Lisa's real host in Core mode, opened in process from a synthetic
// configuration inside the case's directory, with no listener started. Devices reach Core's `/v2` through the
// production `CoreDeviceAPI` over the host's ledger, handed the client certificate that a TLS server hands it; the
// owner reaches Core through the host's owner transport and the offline commands that `lisa core` runs. Nothing opens a
// network connection: the host's network stack refuses to make an HTTP client. The TLS handshake itself is not part of
// these cases.

import Foundation
import LisaAPIContract
import LisaCoreAPI
import LisaCoreLink
import LisaCrypto
import LisaDomain
import LisaHost
import LisaLogging
import LisaSecrets
import LisaSyncProtocol
import LisaTime
import LisaTrust
import Synchronization

/// A step the case expected to work did not.
struct BenchFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// Why a harness host has no HTTP client.
struct NoNetwork: Error, CustomStringConvertible {
    let description = "the owner verification harness opens no network connection"
}

/// The host devices reach the harness's Core at. Nothing listens there.
let benchCoreHost = "core.lisa-verify.invalid"
let benchCoreOrigin = "https://\(benchCoreHost):8443"

/// One synthetic Core: its keys, TLS identity, secrets and settings, in its own directory. Secrets reach the host
/// through an explicit dictionary: no key file is written and no process environment is read.
struct CoreBench: Sendable {
    static let signingSecret = "LISA_VERIFY_CORE_SIGNING"
    static let nextSigningSecret = "LISA_VERIFY_CORE_SIGNING_NEXT"
    static let exportSecret = "LISA_VERIFY_CORE_EXPORT"
    static let chainSecret = "LISA_VERIFY_TLS_CHAIN"
    static let tlsKeySecret = "LISA_VERIFY_TLS_KEY"

    let directory: URL
    let clock: ManualWallClock
    let secrets: EnvironmentSecretStore
    let settings: HostSettings
    let signingKey: SoftwareP256SigningKey
    /// The key the owner configures in place of a lost one (`lisa core reanchor`).
    let nextSigningKey: SoftwareP256SigningKey
    let tlsCertificate: SyntheticCertificate

    /// - Parameters:
    ///   - journal: whether Core keeps its evidence journal, in `journal/` beside the data directory.
    ///   - owner: the owner's settings in Core's configuration.
    init(
        in parent: URL, name: String, clock: ManualWallClock, journal: Bool = false,
        owner: OwnerSettings = OwnerSettings(zone: .utc)
    ) throws {
        directory = parent.appendingPathComponent(name)
        let data = directory.appendingPathComponent("data")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        self.clock = clock
        signingKey = SoftwareP256SigningKey()
        nextSigningKey = SoftwareP256SigningKey()
        // Any P-256 private key in PEM serves as Core's export (agreement) key.
        let exportKey = SoftwareP256SigningKey()
        let tlsKey = SoftwareP256SigningKey()
        let now = clock.now().millisecondsSince1970 / 1_000
        tlsCertificate = try SyntheticCertificate(
            key: tlsKey, commonName: benchCoreHost, dnsName: benchCoreHost, notValidBefore: now - 86_400,
            notValidAfter: now + 400 * 86_400)
        secrets = EnvironmentSecretStore(environment: [
            Self.signingSecret: signingKey.pemRepresentation, Self.nextSigningSecret: nextSigningKey.pemRepresentation,
            Self.exportSecret: exportKey.pemRepresentation, Self.chainSecret: tlsCertificate.pem,
            Self.tlsKeySecret: tlsKey.pemRepresentation,
        ])
        settings = HostSettings(
            dataDirectory: data, applicationVersion: "lisa-verify", ownerSettings: owner,
            api: APIServerSettings(
                bindAddress: "127.0.0.1", port: 8443,
                protection: .native(
                    certificateChain: .environment(Self.chainSecret), privateKey: .environment(Self.tlsKeySecret))),
            core: CoreHostSettings(
                origin: benchCoreOrigin, signingKey: .environment(Self.signingSecret),
                exportKey: .environment(Self.exportSecret),
                journalDirectory: journal ? directory.appendingPathComponent("journal") : nil,
                journalOnDataVolume: true))
    }

    /// The same Core on another machine: the same keys, TLS identity and secrets, with a data directory of its own in
    /// `parent`, as the owner configures the machine a backup is restored onto.
    init(copying other: CoreBench, in parent: URL, name: String) throws {
        directory = parent.appendingPathComponent(name)
        let data = directory.appendingPathComponent("data")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        clock = other.clock
        signingKey = other.signingKey
        nextSigningKey = other.nextSigningKey
        tlsCertificate = other.tlsCertificate
        secrets = other.secrets
        var settings = other.settings
        settings.dataDirectory = data
        if settings.core?.journalDirectory != nil {
            settings.core?.journalDirectory = directory.appendingPathComponent("journal")
        }
        self.settings = settings
    }

    /// The settings after the owner points `core.signingKeySecret` at the next key.
    var settingsWithNextKey: HostSettings {
        var changed = settings
        changed.core?.signingKey = .environment(Self.nextSigningSecret)
        return changed
    }

    /// The SHA-256 of Core's TLS key, as rosters pin it.
    var tlsPin: Data { Digests.sha256(tlsCertificate.subjectPublicKeyInfo) }

    func platform() -> HostPlatform {
        var network = HostNetwork.libcurl(userAgent: "lisa-verify")
        network.makeHTTPClient = { _ in throw NoNetwork() }
        return HostPlatform(
            clock: clock, secrets: secrets, logToStandardError: false, mode: "lisa-verify", network: network)
    }

    /// Opens the host as `lisa serve` would, without starting a listener.
    func open(_ settings: HostSettings? = nil) throws -> LisaHost {
        try LisaHost.open(settings: settings ?? self.settings, platform: platform())
    }

    /// Core's `/v2` router over `host`'s ledger, with the settings the host gives its own on the listener for devices.
    func deviceAPI(_ host: LisaHost) throws -> CoreDeviceAPI {
        guard let core = host.core else { throw BenchFailure("the host did not open in Core mode") }
        let clock = clock
        return try CoreDeviceAPI(
            ledger: core.ledger, settings: CoreDeviceAPISettings(legacy: "open", certificateClockSkewSeconds: 300),
            logger: Logger(category: "lisa-verify", sink: DiscardingSink()),
            clock: { clock.now().millisecondsSince1970 })
    }

    // MARK: The owner

    /// One owner request through the host's in-process owner transport.
    static func owner(
        _ host: LisaHost, _ method: HTTPMethod, _ path: String, json: [String: any Sendable]? = nil
    ) async throws -> APIResponse {
        var headers = [String: String]()
        var body: Data?
        if let json {
            body = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
            headers["Content-Type"] = "application/json"
        }
        return try await host.ownerTransport.send(APIRequest(method: method, path: path, headers: headers, body: body))
    }

    static func decode<Value: Decodable>(_ type: Value.Type, _ response: APIResponse) throws -> Value {
        guard response.isSuccess else {
            throw BenchFailure(
                "expected a success, got \(response.status): \(String(decoding: response.body, as: UTF8.self))")
        }
        return try APIJSON.decoder().decode(type, from: response.body)
    }

    /// Creates a single-use invitation (`POST /admin/core/invitations`).
    static func invite(_ host: LisaHost, name: String, deviceClass: String = "mac") async throws
        -> CoreInvitationCreatedDTO
    {
        try decode(
            CoreInvitationCreatedDTO.self,
            try await owner(host, .post, "/admin/core/invitations", json: ["name": name, "deviceClass": deviceClass]))
    }

    static func devices(_ host: LisaHost) async throws -> CoreDevicesDTO {
        try decode(CoreDevicesDTO.self, try await owner(host, .get, "/admin/core/devices"))
    }

    static func status(_ host: LisaHost) async throws -> CoreStatusDTO {
        try decode(CoreStatusDTO.self, try await owner(host, .get, "/admin/core/status"))
    }
}

// MARK: Devices' transports

/// A request as the in-process transport carried it.
struct CarriedRequest: Sendable {
    let path: String
    let body: Data
    /// Whether it reached Core.
    let delivered: Bool
    let status: Int?
}

/// The transports through which the cases' devices reach Core: the platform's HTTPS transport (plan §4.2) without a
/// socket. Every request first passes the pin policy for Core's TLS key, as every real connection does, then reaches
/// `CoreDeviceAPI` with the client certificate of the transport key the device presents. A case can lose replies after
/// Core answered, rewrite a reply in transit, and stop Core.
final class BenchTransports: CoreTransportFactory {
    typealias Rewrite = @Sendable (Data) async throws -> Data

    struct State {
        var api: CoreDeviceAPI?
        var leaves = [String: APIClientLeaf]()
        var carried = [CarriedRequest]()
        var lostReplies = [String: Int]()
        var rewrites = [String: [Rewrite]]()
    }

    private let state = Mutex(State())
    let serverPin: Data

    init(core: CoreBench) { serverPin = core.tlsPin }

    /// The Core devices reach now; nil while it does not run.
    func attach(_ api: CoreDeviceAPI?) { state.withLock { $0.api = api } }

    /// The certificate a device's transport presents for its transport key.
    func register(_ references: KeyReferences, leaf: APIClientLeaf) {
        state.withLock { $0.leaves[references.transport] = leaf }
    }

    /// Loses Core's reply to the next `count` requests to `path`, after Core answered them.
    func loseReplies(to path: String, count: Int = 1) { state.withLock { $0.lostReplies[path, default: 0] += count } }

    /// Replaces the body of Core's next reply to `path` with what `rewrite` makes of it: a party on the path that
    /// holds Core's TLS key and nothing else.
    func rewriteReply(to path: String, _ rewrite: @escaping Rewrite) {
        state.withLock { $0.rewrites[path, default: []].append(rewrite) }
    }

    var carried: [CarriedRequest] { state.withLock { $0.carried } }

    func transport(to endpoint: CoreEndpoint, presenting references: KeyReferences) throws -> any APITransport {
        BenchTransport(transports: self, endpoint: endpoint, references: references)
    }

    func carry(_ request: APIRequest, endpoint: CoreEndpoint, references: KeyReferences) async throws -> APIResponse {
        let body = request.body ?? Data()
        do {
            _ = try CorePinPolicy.evaluate(
                presentedHost: benchCoreHost, presentedLeafDigest: serverPin, origin: endpoint.origin, mode: .pin,
                pins: endpoint.pins, caDigest: nil)
        } catch {
            state.withLock {
                $0.carried.append(CarriedRequest(path: request.path, body: body, delivered: false, status: nil))
            }
            throw APITransportError.refused("Core's TLS key matches no pin: \(error)")
        }
        let (api, leaf, lose, rewrite) = state.withLock { state -> (CoreDeviceAPI?, APIClientLeaf?, Bool, Rewrite?) in
            guard state.api != nil else { return (nil, nil, false, nil) }
            var lose = false
            if let count = state.lostReplies[request.path], count > 0 {
                state.lostReplies[request.path] = count - 1
                lose = true
            }
            var rewrite: Rewrite?
            if var queued = state.rewrites[request.path], !queued.isEmpty {
                rewrite = queued.removeFirst()
                state.rewrites[request.path] = queued
            }
            return (state.api, state.leaves[references.transport], lose, rewrite)
        }
        guard let api else {
            state.withLock {
                $0.carried.append(CarriedRequest(path: request.path, body: body, delivered: false, status: nil))
            }
            throw APITransportError.unreachable("Core is not running")
        }
        var response = api.handle(request, clientLeaf: leaf)
        if let rewrite { response.body = try await rewrite(response.body) }
        state.withLock {
            $0.carried.append(CarriedRequest(path: request.path, body: body, delivered: true, status: response.status))
        }
        if lose { throw APITransportError.interrupted("the reply was lost after Core answered") }
        return response
    }
}

struct BenchTransport: APITransport {
    let transports: BenchTransports
    let endpoint: CoreEndpoint
    let references: KeyReferences

    func send(_ request: APIRequest) async throws -> APIResponse {
        try await transports.carry(request, endpoint: endpoint, references: references)
    }
}

/// The device's protected enrollment store: the Keychain's place on Apple platforms (M5), in memory here.
final class MemoryEnrollmentVault: EnrollmentVault {
    private let records = Mutex<(attempt: Data?, membership: Data?)>((nil, nil))

    func attempt() throws -> Data? { records.withLock { $0.attempt } }
    func storeAttempt(_ record: Data) throws { records.withLock { $0.attempt = record } }
    func removeAttempt() throws { records.withLock { $0.attempt = nil } }
    func membership() throws -> Data? { records.withLock { $0.membership } }
    func storeMembership(_ record: Data) throws { records.withLock { $0.membership = record } }
}

/// The device's protected recovery store (`DeviceRecovery`), holding its membership: in memory here, as above.
final class MemoryRecoveryVault: RecoveryVault {
    private let records: Mutex<(membership: Data?, recovery: Data?)>

    init(membership: EnrolledMembership) { records = Mutex((membership.canonicalBytes, nil)) }

    func membership() throws -> Data? { records.withLock { $0.membership } }
    func storeMembership(_ record: Data) throws { records.withLock { $0.membership = record } }
    func recovery() throws -> Data? { records.withLock { $0.recovery } }
    func storeRecovery(_ record: Data) throws { records.withLock { $0.recovery = record } }
}

/// One synthetic device: distinct signing, transport and export keys, its transport certificate and its protected
/// store. Its keys never leave the process.
struct BenchCandidate: Sendable {
    let name: String
    let deviceClass: LisaSyncProtocol.DeviceClass
    let signer = SoftwareP256SigningKey()
    let transportKey = SoftwareP256SigningKey()
    let exportKey = SoftwareP256AgreementKey()
    let references: KeyReferences
    let certificate: SyntheticCertificate
    let vault = MemoryEnrollmentVault()

    /// - Parameter lifetimeDays: how long the transport certificate stays valid; Core binds at most about 180 days.
    init(
        name: String, deviceClass: LisaSyncProtocol.DeviceClass = .mac, clock: ManualWallClock,
        transports: BenchTransports, lifetimeDays: Int64 = 90
    ) throws {
        self.name = name
        self.deviceClass = deviceClass
        let suffix = UUID().uuidString.lowercased()
        references = try KeyReferences(
            signing: "sign-\(suffix)", transport: "tls-\(suffix)", export: "export-\(suffix)")
        let now = clock.now().millisecondsSince1970 / 1_000
        certificate = try SyntheticCertificate(
            key: transportKey, commonName: name, notValidBefore: now - 3_600, notValidAfter: now + lifetimeDays * 86_400
        )
        transports.register(references, leaf: certificate.leaf)
    }

    func identity() throws -> CandidateIdentity {
        try CandidateIdentity(
            deviceClass: deviceClass, signer: signer, transportKey: transportKey.publicKey,
            certificate: certificate.der,
            exportKey: exportKey.publicKey, references: references)
    }

    func enrollment(_ transports: BenchTransports, clock: ManualWallClock) -> DeviceEnrollment {
        DeviceEnrollment(vault: vault, transports: transports, clock: clock)
    }
}

// MARK: Members and pairings

/// An enrolled device: its keys and its published membership.
struct BenchMember: Sendable {
    let candidate: BenchCandidate
    let membership: EnrolledMembership

    var installation: InstallationID { membership.installation }

    /// The member link over the device's pinned transport, authenticated by its credential and certificate.
    func link(_ transports: BenchTransports) throws -> HTTPCoreLink {
        let trust = try membership.verifiedTrust()
        return try HTTPCoreLink(
            transport: try transports.transport(
                to: try CoreEndpoint(origin: trust.core.origin, pins: trust.core.tlsPins),
                presenting: membership.references),
            credential: membership.credential)
    }

    /// The trust Core publishes now, verified against `current` as a device verifies an update.
    func refreshedTrust(_ current: VerifiedTrust, transports: BenchTransports) async throws -> VerifiedTrust {
        let update = try TrustUpdate(
            canonicalBytes: try await link(transports).trust(), limits: ProtocolLimits.standard.controlJSON)
        switch try TrustEvaluator.evaluate(update, against: current) {
        case .install(let newer): return newer
        case .current: return current
        }
    }
}

extension CoreBench {
    /// Invites a device and enrolls it with the production client; throws unless it pairs.
    static func enroll(
        _ host: LisaHost, name: String, deviceClass: LisaSyncProtocol.DeviceClass = .mac, clock: ManualWallClock,
        transports: BenchTransports
    ) async throws -> BenchMember {
        let created = try await invite(host, name: name, deviceClass: deviceClass.rawValue)
        let candidate = try BenchCandidate(name: name, deviceClass: deviceClass, clock: clock, transports: transports)
        let progress = try await candidate.enrollment(transports, clock: clock).enroll(
            ownerText: created.ownerText, identity: try candidate.identity())
        guard case .paired(let membership) = progress else {
            throw BenchFailure("\(name) did not enroll: \(progress)")
        }
        return BenchMember(candidate: candidate, membership: membership)
    }
}

/// One Dynamic Picture pairing (plan §4.3) between an enrolled presenter on the display and a candidate on the
/// scanner, as the two devices hold it once the pairing channel closed: the transcript, the presenter's one-attempt
/// challenge key and both confirmations. The channel itself is the platform's (M5), so the exporter value and the
/// ephemeral key's digest are fresh random values here.
struct BenchPairing: Sendable {
    let transcript: PairingTranscript
    let presenterChallenge: SoftwareP256AgreementKey
    let display: PairingConfirmation
    let scanner: PairingConfirmation

    /// - Parameter origin: the Core origin the transcript names; the trust's by default.
    init(
        presenter: BenchMember, trust: VerifiedTrust, candidate: BenchCandidate, nowMilliseconds now: Int64,
        origin: String? = nil
    ) async throws {
        let presenterChallenge = SoftwareP256AgreementKey()
        let candidateChallenge = SoftwareP256AgreementKey()
        let keys = presenter.candidate
        let display = try PairingParty(
            role: .display, name: presenter.membership.name, deviceClass: presenter.membership.deviceClass,
            signingKey: keys.signer.publicKey, transportKey: keys.transportKey.publicKey,
            exportKey: keys.exportKey.publicKey, agreementKey: presenterChallenge.publicKey,
            nonce: RandomTokens.bytes(32), contribution: RandomTokens.bytes(32))
        let scanner = try PairingParty(
            role: .scanner, name: candidate.name, deviceClass: candidate.deviceClass,
            signingKey: candidate.signer.publicKey, transportKey: candidate.transportKey.publicKey,
            exportKey: candidate.exportKey.publicKey, agreementKey: candidateChallenge.publicKey,
            nonce: RandomTokens.bytes(32), contribution: RandomTokens.bytes(32))
        guard let current = trust.core.signingKeys.last else { throw BenchFailure("the trust names no Core key") }
        let core = try PairingCoreDescriptor(
            origin: origin ?? trust.core.origin, coreKey: current.key, mode: .pin, leafPins: trust.core.tlsPins,
            caDigest: nil)
        let transcript = try PairingTranscript(
            session: .random(), expiresMilliseconds: now + IntroductionBody.maximumLifetimeMilliseconds,
            challenge: RandomTokens.bytes(32),
            ephemeralKeyDigest: Digests.sha256(SoftwareP256AgreementKey().publicKey.spkiDER), display: display,
            scanner: scanner, presenter: .display, dataset: trust.dataset, presenterEpoch: trust.epoch, core: core,
            exporter: RandomTokens.bytes(32))
        self.transcript = transcript
        self.presenterChallenge = presenterChallenge
        self.display = try await PairingConfirmation.approve(
            transcript, as: .display, operationKey: keys.signer, transportKey: keys.transportKey,
            exportKey: keys.exportKey)
        self.scanner = try await PairingConfirmation.approve(
            transcript, as: .scanner, operationKey: candidate.signer, transportKey: candidate.transportKey,
            exportKey: candidate.exportKey)
    }

    /// The presenter's signed introduction of the candidate, under the trust the presenter holds.
    func introduce(_ presenter: BenchMember, trust: VerifiedTrust, nowMilliseconds now: Int64) async throws
        -> SignedIntroduction
    {
        try await IntroductionPresenter(membership: presenter.membership, signer: presenter.candidate.signer)
            .introduce(
                transcript, candidateConfirmation: scanner, challengeKey: presenterChallenge, trust: trust,
                nowMilliseconds: now)
    }

    /// What the candidate holds after the pairing: the transcript, both confirmations and the introduction.
    func confirmed(_ introduction: SignedIntroduction) throws -> ConfirmedIntroduction {
        try ConfirmedIntroduction(
            transcript: transcript, displayConfirmation: display, scannerConfirmation: scanner,
            introduction: introduction)
    }
}
