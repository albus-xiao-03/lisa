// The in-process API transport and the runtime-status bridge used by the router.

import Foundation
import LisaAPI
import LisaAPIContract
import LisaCoreAPI
import LisaRuntime

/// Sends requests straight to the router inside the host process. The owner transport acts as the local owner; the
/// device transport authenticates each request by its device credential, exactly like the network server. The owner
/// transport also reaches Lisa Core's administration, as the owner listener does (R2 plan §5.1).
public struct InProcessTransport: APITransport {
    let router: APIRouter
    let origin: RequestOrigin
    let administration: (@Sendable (APIRequest) async -> APIResponse)?
    let heldRefusal: APIResponse?

    /// - Parameters:
    ///   - administration: answers Core's administration requests for the trusted local owner; nil on a host without
    ///     Core mode, where they are refused.
    ///   - heldRefusal: the answer to every v1 request but the health check while a restore holds Lisa Core for
    ///     review (R2 plan §6); nil when nothing holds it.
    public init(
        router: APIRouter, origin: RequestOrigin,
        administration: (@Sendable (APIRequest) async -> APIResponse)? = nil, heldRefusal: APIResponse? = nil
    ) {
        self.router = router
        self.origin = origin
        self.administration = administration
        self.heldRefusal = heldRefusal
    }

    public func send(_ request: APIRequest) async throws -> APIResponse {
        if case .trustedLocalOwner = origin, CoreAdministrationRoutes.serves(request.path) {
            guard let administration else { return CoreAdminAPI.coreOff }
            return await administration(request)
        }
        if let heldRefusal, HostCore.closedWhileHeld(request) { return heldRefusal }
        return await router.handle(request, origin: origin)
    }
}

/// Reports the runtime's health facts to the router.
struct RuntimeStatusBridge: RuntimeStatusProvider {
    let runtime: HostRuntime

    func runtimeStatus() -> RuntimeStatus {
        let health = runtime.health()
        return RuntimeStatus(
            startedAt: health.startedAt, lastCycleAt: health.lastCycleAt, lastCycleProblem: health.lastCycleProblem,
            warnings: health.warnings)
    }
}
