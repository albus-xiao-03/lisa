// The host's network server (plan §5.2, step 10): the configured device listener for paired devices, plus a loopback
// owner listener on a free port for the CLI in client mode. Both go through the host's one router. In Core mode
// (R2 plan §5.1) the device listener is Lisa's own TLS and asks every connection for a client certificate; requests
// under `/v2` go to Core's member API, with a body bound of their own, and the v1 API is closed to devices. The owner
// listener also serves Core's administration to the local owner, naming its generation in every answer. While a
// restore holds Core for review (R2 plan §6), the owner listener's v1 API answers only its health check, and Core's
// follow-up consumer does not run.

import Foundation
import LisaAPI
import LisaAPIContract
import LisaAPIServer
import LisaCoreAPI
import LisaCrypto
import LisaSecrets

/// A running network server and what local clients need to reach it.
public final class HostAPIServer: Sendable {
    let server: APIServer
    let ownerAccess: OwnerAccess
    /// Core mode's follow-up consumer, which submissions wake while the server runs.
    let coreConsumer: Task<Void, Never>?
    /// The listeners actually bound.
    public let listeners: [BoundAPIListener]
    /// A random value naming this start of the server. Core's administration answers carry it, and `lisa serve`
    /// writes it to the owner endpoint file, so a command can tell which run answered.
    public let generation: String

    private init(
        server: APIServer, ownerAccess: OwnerAccess, coreConsumer: Task<Void, Never>?, listeners: [BoundAPIListener],
        generation: String
    ) {
        self.server = server
        self.ownerAccess = ownerAccess
        self.coreConsumer = coreConsumer
        self.listeners = listeners
        self.generation = generation
    }

    /// The owner listener's port on 127.0.0.1.
    public var ownerPort: Int? { listeners.first { $0.role == .owner }?.port }

    /// Starts serving `host`. Returns the server and the owner credential, which is issued for this run only and
    /// returned only here.
    public static func start(for host: LisaHost, limits: APIServerLimits = APIServerLimits()) async throws(HostError)
        -> (server: HostAPIServer, ownerCredential: String)
    {
        let core = host.core
        let devices = try deviceListener(host.settings.api, secrets: host.secrets, core: core)
        let owner = APIListenerConfiguration(role: .owner, address: "127.0.0.1", port: 0, transport: .plain)
        let router = host.router
        let access = host.ownerAccess
        let held = core?.hold != nil
        let generation = Base64URL.encode(RandomTokens.bytes(16))
        var limits = limits
        if let core {
            limits.bodyBounds.append(
                APIBodyBound(pathPrefix: CoreDeviceAPI.prefix, maxBodyBytes: core.maximumRequestBytes))
        }
        let server = APIServer(listeners: [devices, owner], limits: limits, logger: host.logger) { request, peer in
            if let core {
                if CoreDeviceAPI.serves(request.path) { return core.handle(request, peer: peer) }
                if peer.listener == .devices { return HostCore.legacyClosed }
            }
            if peer.listener == .owner, CoreAdministrationRoutes.serves(request.path) {
                var response = await administer(request, peer: peer, core: core, access: access)
                response.headers[CoreAdministrationRoutes.generationHeader] = generation
                return response
            }
            guard let origin = origin(for: peer) else { return forbidden }
            if held, HostCore.closedWhileHeld(request) { return HostCore.heldLegacy }
            return await router.handle(request, origin: origin)
        }
        let credential = host.ownerAccess.issue()
        do {
            let bound = try await server.start()
            let consumer = core.map { core in Task { await core.run() } }
            return (
                HostAPIServer(
                    server: server, ownerAccess: host.ownerAccess, coreConsumer: consumer, listeners: bound,
                    generation: generation),
                credential
            )
        } catch {
            host.ownerAccess.revoke()
            throw .apiUnavailable(error.description)
        }
    }

    /// Stops serving: requests in progress finish within the grace period, then Core's follow-up consumer stops and
    /// the owner credential is revoked.
    public func stop() async {
        await server.shutdown()
        coreConsumer?.cancel()
        await coreConsumer?.value
        ownerAccess.revoke()
    }

    /// The device listener for the configured protection. Native TLS material is read from the secret store now and
    /// never kept as text. In Core mode the listener uses Core's TLS identity, read when the host opened, which asks
    /// every connection for a client certificate.
    static func deviceListener(_ settings: APIServerSettings, secrets: any SecretStore, core: HostCore? = nil)
        throws(HostError) -> APIListenerConfiguration
    {
        let transport: APIListenerTransport
        switch settings.protection {
        case .none:
            transport = .plain
        case .reverseProxy:
            transport = .reverseProxy
        case .native(let chainReference, let keyReference):
            if let core {
                transport = .tls(core.identity)
                break
            }
            let chain: String
            let key: String
            do {
                chain = try secrets.secret(for: chainReference).revealed
                key = try secrets.secret(for: keyReference).revealed
            } catch {
                throw .apiUnavailable("the TLS certificate or key cannot be read: \(error)")
            }
            do {
                transport = .tls(
                    try APIServerTLS(certificateChainPEM: Array(chain.utf8), privateKeyPEM: Array(key.utf8)))
            } catch {
                throw .apiUnavailable(error.description)
            }
        }
        return APIListenerConfiguration(
            role: .devices, address: settings.bindAddress, port: settings.port, transport: transport)
    }

    /// Core's administration on the owner listener: local peers only, then the owner credential issued for this run,
    /// then a host in Core mode.
    static func administer(_ request: APIRequest, peer: APIPeer, core: HostCore?, access: OwnerAccess) async
        -> APIResponse
    {
        guard peer.isLocal else { return forbidden }
        guard let credential = ownerCredential(in: request), access.verify(credential) else {
            return CoreAdminAPI.failure(
                APIErrorBody(code: .unauthenticated, message: "the owner credential of this run is required"))
        }
        guard let core else { return CoreAdminAPI.coreOff }
        return await core.administer(request)
    }

    /// The credential of an `Authorization: Bearer` header, if it has a plausible length.
    static func ownerCredential(in request: APIRequest) -> String? {
        guard let header = request.header(APIVersioning.authorizationHeader), header.hasPrefix("Bearer ") else {
            return nil
        }
        let credential = header.dropFirst("Bearer ".count).trimmingCharacters(in: .whitespaces)
        guard !credential.isEmpty, credential.count <= 512 else { return nil }
        return credential
    }

    /// The router's view of a caller. The owner listener accepts only local peers; everything else must
    /// authenticate as a device.
    static func origin(for peer: APIPeer) -> RequestOrigin? {
        switch peer.listener {
        case .owner: peer.isLocal ? .loopbackOwner : nil
        case .devices: .authenticateHeaders(isLoopback: peer.isLocal)
        }
    }

    static let forbidden: APIResponse = {
        let body = APIErrorBody(
            code: .forbidden, message: "the owner listener accepts connections from this machine only")
        return APIResponse(
            status: 403,
            headers: ["Content-Type": "application/json", APIVersioning.versionHeader: APIVersioning.version],
            body: (try? APIJSON.encoder().encode(body)) ?? Data())
    }()
}
