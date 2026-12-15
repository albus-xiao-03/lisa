// PROOF ONLY — Keep one selected path for the complete E-1 execution.
// Discovery of candidate interfaces alone gives no credit for actual use.
import Foundation
import Network

enum ProbePathKind: String, Codable, Sendable {
    case ipv4Only = "ipv4-only"
    case ipv6Only = "ipv6-only"
    case dualStack = "dual-stack"
    case unsatisfied

    var fact: E1Proof.Path {
        switch self {
        case .ipv4Only: .ipv4
        case .ipv6Only: .ipv6
        case .dualStack: .dual
        case .unsatisfied: .unavailable
        }
    }
}

struct ProbeRequestInterface: @unchecked Sendable {
    let interface: NWInterface
    let pathKind: ProbePathKind
    let availableNames: [String]
    let watch: Watch
    var index: UInt32 { UInt32(interface.index) }
    var name: String { interface.name }

    // Allocate a request-scoped monitor. Serialize the final checks and
    // handoff to NWConnection against change notifications and cancellation.
    final class Watch: @unchecked Sendable {
        private let monitor: NWPathMonitor
        private let lock = NSLock()
        private var first: NWPath?
        private var changed: UInt64?
        private weak var active: NWConnection?
        init(_ type: NWInterface.InterfaceType?) {
            monitor = type.map { NWPathMonitor(requiredInterfaceType: $0) } ?? NWPathMonitor()
        }
        var changedAt: UInt64? { lock.withLock { changed } }
        func start() async -> NWPath? {
            await withCheckedContinuation { continuation in
                let queue = DispatchQueue(label: "org.example.lisa.proof.path")
                let once = ProbeOnce()
                monitor.pathUpdateHandler = { [weak self] path in
                    guard let self else { return }
                    if once.claim() {
                        self.first = path
                        continuation.resume(returning: path)
                    } else if let first = self.first {
                        if path.status != first.status || path.supportsIPv4 != first.supportsIPv4
                            || path.supportsIPv6 != first.supportsIPv6
                            || path.availableInterfaces.map(\.index) != first.availableInterfaces.map(\.index)
                            || first.availableInterfaces.contains(where: {
                                path.usesInterfaceType($0.type) != first.usesInterfaceType($0.type)
                            })
                        {
                            self.invalidate()
                        }
                    }
                }
                queue.asyncAfter(deadline: .now() + 5) {
                    if once.claim() { continuation.resume(returning: nil) }
                }
                monitor.start(queue: queue)
            }
        }
        func invalidate() {
            let connection = lock.withLock {
                if changed == nil { changed = ProofMonotonicClock.nowNanoseconds() }
                return active
            }
            connection?.cancel()
        }
        func perform(on connection: NWConnection, _ action: () -> Bool) -> Bool {
            lock.withLock {
                guard changed == nil else { return false }
                active = connection
                return action()
            }
        }
        func stop() { monitor.cancel() }
    }

    static func current(requiredType: NWInterface.InterfaceType? = nil) async -> ProbeRequestInterface? {
        let watch = Watch(requiredType)
        guard let path = await watch.start(), path.status == .satisfied,
            let first = path.availableInterfaces.first(where: { interface in
                requiredType.map { $0 == interface.type } ?? path.usesInterfaceType(interface.type)
            }),
            let index = UInt32(exactly: first.index), index > 0,
            path.supportsIPv4 || path.supportsIPv6
        else {
            watch.stop()
            return nil
        }
        let kind: ProbePathKind = path.supportsIPv4 ? (path.supportsIPv6 ? .dualStack : .ipv4Only) : .ipv6Only
        return ProbeRequestInterface(
            interface: first, pathKind: kind, availableNames: path.availableInterfaces.map(\.name), watch: watch)
    }
}
