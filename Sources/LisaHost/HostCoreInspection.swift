// Reading Lisa Core without opening a host (R2 plan §5.1): the owner's inspection holds the data directory's lock and
// reads the database through a connection that cannot write, so nothing is migrated, no writer starts and no roster
// is published. While a host runs, the owner asks that host instead, and reads only the dataset here to check that
// the host serves this data directory's dataset.

import Foundation
import LisaAPIContract
import LisaCoreAPI
import LisaCoreLedger
import LisaRuntime
import LisaStore

/// Core's status and devices, read together.
public struct CoreInspection: Hashable, Sendable {
    public let status: CoreStatusDTO
    public let devices: CoreDevicesDTO

    public init(status: CoreStatusDTO, devices: CoreDevicesDTO) {
        self.status = status
        self.devices = devices
    }
}

extension LisaHost {
    /// Reads Core's status and devices from the data directory of `settings` without opening a host. The read holds
    /// the data directory's lock, so it fails with `RuntimeError.dataDirectoryInUse` while a host runs.
    public static func inspectCore(settings: HostSettings, now: Date = Date()) throws -> CoreInspection {
        let database = try coreDatabase(settings)
        let lock = try DataDirectoryLock.acquire(directory: settings.dataDirectory, mode: "core-inspect", now: now)
        defer { lock.release() }
        let overview = try readCore(database)
        return CoreInspection(
            status: CoreAdministration.status(overview), devices: CoreAdministration.devices(overview))
    }

    /// The Core dataset that the data directory of `settings` holds, read without the lock, so a command can check
    /// that a running host serves it, or that a dataset exists before opening the host to change it. Reading takes no
    /// lock and cannot write.
    public static func coreDataset(settings: HostSettings) throws(HostError) -> String {
        try readCore(try coreDatabase(settings)).status.dataset.text
    }

    /// The database a Core-mode configuration names, which must exist: inspection never creates one.
    static func coreDatabase(_ settings: HostSettings) throws(HostError) -> URL {
        guard settings.core != nil else {
            throw .coreUnavailable("Core mode is off in the configuration (core.enabled)")
        }
        let database = settings.dataDirectory.appendingPathComponent("lisa.sqlite")
        guard FileManager.default.fileExists(atPath: database.path) else {
            throw .coreUnavailable("there is no Core dataset yet: the data directory holds no database")
        }
        return database
    }

    static func readCore(_ database: URL) throws(HostError) -> LedgerOverview {
        let storage: LisaStorage
        do {
            storage = try LisaStorage.openForReading(path: database.path)
        } catch {
            throw .storeUnavailable(String(describing: error))
        }
        do {
            return try CoreLedgerInspection(storage: storage).overview()
        } catch CoreLedgerError.notInitialized {
            throw .coreUnavailable("there is no Core dataset yet: start the host once to create it")
        } catch {
            throw .coreUnavailable("Core's ledger cannot be read: \(error)")
        }
    }
}
