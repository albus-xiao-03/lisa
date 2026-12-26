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
    /// Reads Core's status and devices from the data directory of `settings` without opening a host. The status counts
    /// the introductions that wait for the owner at `now`, and checks Core's evidence journal as Core would at its
    /// start, without writing. The read holds the data directory's lock, so it fails with
    /// `RuntimeError.dataDirectoryInUse` while a host runs.
    public static func inspectCore(settings: HostSettings, now: Date = Date()) throws -> CoreInspection {
        let database = try coreDatabase(settings)
        let lock = try DataDirectoryLock.acquire(directory: settings.dataDirectory, mode: "core-inspect", now: now)
        defer { lock.release() }
        return try readCore(database) { ledger in
            let overview = try ledger.overview()
            let waiting = CoreAdministration.waiting(try ledger.introductions(nowMilliseconds: milliseconds(now)))
            // Core's evidence journal, as Core would find it when it starts, checked without writing.
            let journal = try settings.core.flatMap { core in
                HostCore.checkJournal(
                    core.journalDirectory, onDataVolumeAccepted: core.journalOnDataVolume,
                    dataDirectory: settings.dataDirectory, record: try ledger.journalRecord(),
                    held: overview.status.recovery != nil, inspect: ledger.inspectJournal)
            }
            return CoreInspection(
                status: CoreAdministration.status(overview, waitingIntroductions: waiting, journal: journal),
                devices: CoreAdministration.devices(overview))
        }
    }

    /// Reads Core's invitations, with their states at `now`, from the data directory of `settings` without opening a
    /// host. An invitation past its expiry reads `expired` although nothing records it. The read holds the data
    /// directory's lock, so it fails with `RuntimeError.dataDirectoryInUse` while a host runs.
    public static func inspectCoreInvitations(settings: HostSettings, now: Date = Date()) throws -> CoreInvitationsDTO {
        let database = try coreDatabase(settings)
        let lock = try DataDirectoryLock.acquire(directory: settings.dataDirectory, mode: "core-inspect", now: now)
        defer { lock.release() }
        return try readCore(database) { ledger in
            CoreAdministration.invitations(
                try ledger.invitations(nowMilliseconds: milliseconds(now)),
                dataset: try ledger.overview().status.dataset)
        }
    }

    /// Reads Core's introductions, with their states at `now`, from the data directory of `settings` without opening a
    /// host. An introduction open or waiting past its expiry reads `expired` although nothing records it. The read
    /// holds the data directory's lock, so it fails with `RuntimeError.dataDirectoryInUse` while a host runs.
    public static func inspectCoreIntroductions(settings: HostSettings, now: Date = Date()) throws
        -> CoreIntroductionsDTO
    {
        let database = try coreDatabase(settings)
        let lock = try DataDirectoryLock.acquire(directory: settings.dataDirectory, mode: "core-inspect", now: now)
        defer { lock.release() }
        return try readCore(database) { ledger in
            CoreAdministration.introductions(
                try ledger.introductions(nowMilliseconds: milliseconds(now)), overview: try ledger.overview())
        }
    }

    /// `date` in whole milliseconds since 1970, as the ledger keeps time.
    static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded(.down))
    }

    /// The Core dataset that the data directory of `settings` holds, read without the lock, so a command can check
    /// that a running host serves it, or that a dataset exists before opening the host to change it. Reading takes no
    /// lock and cannot write.
    public static func coreDataset(settings: HostSettings) throws(HostError) -> String {
        try readCore(try coreDatabase(settings)).status.dataset.text
    }

    /// The database a Core-mode configuration names, which must exist: inspection never creates one. A data directory
    /// where a Core restore has not finished is refused, since it may lie between two databases.
    static func coreDatabase(_ settings: HostSettings) throws(HostError) -> URL {
        guard settings.core != nil else {
            throw .coreUnavailable("Core mode is off in the configuration (core.enabled)")
        }
        try refuseInterruptedCoreRestore(in: settings.dataDirectory)
        let database = settings.dataDirectory.appendingPathComponent("lisa.sqlite")
        guard FileManager.default.fileExists(atPath: database.path) else {
            throw .coreUnavailable("there is no Core dataset yet: the data directory holds no database")
        }
        return database
    }

    static func readCore(_ database: URL) throws(HostError) -> LedgerOverview {
        try readCore(database) { try $0.overview() }
    }

    /// Runs `read` on the Core ledger of `database`, opened for reading only.
    static func readCore<Value>(_ database: URL, _ read: (CoreLedgerInspection) throws -> Value) throws(HostError)
        -> Value
    {
        let storage: LisaStorage
        do {
            storage = try LisaStorage.openForReading(path: database.path)
        } catch {
            throw .storeUnavailable(String(describing: error))
        }
        do {
            return try read(try CoreLedgerInspection(storage: storage))
        } catch CoreLedgerError.notInitialized {
            throw .coreUnavailable("there is no Core dataset yet: start the host once to create it")
        } catch {
            throw .coreUnavailable("Core's ledger cannot be read: \(error)")
        }
    }
}
