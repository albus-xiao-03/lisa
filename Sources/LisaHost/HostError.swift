// Why a host could not be opened. Messages are actionable and contain no secrets.

import Foundation

public enum HostError: Error, Hashable, Sendable, CustomStringConvertible {
    /// Live delivery is configured for a channel whose adapter is not available, so nothing could actually be sent.
    case liveDeliveryUnavailable(channel: String, reason: String)
    case storeUnavailable(String)
    /// The network API could not be started: an unusable listener, TLS identity or address.
    case apiUnavailable(String)
    /// Core mode could not start: its keys, TLS identity or data directory do not allow it, or the data directory
    /// holds a Core dataset while Core mode is off.
    case coreUnavailable(String)
    /// The command does not apply as asked, such as the R1 backup of a Core dataset or a backup inside the data
    /// directory it protects; the message says what to do instead.
    case refused(String)

    public var description: String {
        switch self {
        case .liveDeliveryUnavailable(let channel, let reason):
            "live \(channel) delivery is configured, but its adapter cannot be used: \(reason); fix it or set the "
                + "\(channel) mode to dryRun"
        case .storeUnavailable(let reason): "the data store could not be opened: \(reason)"
        case .apiUnavailable(let reason): "the network API could not be started: \(reason)"
        case .coreUnavailable(let reason): "Lisa Core could not be opened: \(reason)"
        case .refused(let reason): reason
        }
    }
}
