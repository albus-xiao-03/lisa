// Host operations behind CLI commands: one-off directory imports, backups and restores (CLI-01, CFG-03, DATA-05).

import Foundation
import LisaDomain
import LisaIngestion
import LisaLocalSources
import LisaPorts
import LisaRuntime
import LisaStore

extension LisaHost {
    /// Imports one local directory once, as source `key`, and applies the results. Re-importing the same files is
    /// deduplicated (L05). A host whose Lisa Core a restore holds for review refuses: it changes nothing until the
    /// review releases the hold (R2 plan §6).
    public func importDirectory(_ directory: URL, format: LocalSourceFormat, key: String, name: String) async throws
        -> SyncReport
    {
        if core?.hold != nil { throw HostError.refused(HostCore.heldGuidance) }
        let services = application.services
        let kind: SourceKind =
            switch format {
            case .mail: .localImport
            case .calendar: .calendarFeed
            case .feed: .newsFeed
            }
        let source = try services.sources.register(
            kind: kind, name: name, configurationKey: key, staleAfterSeconds: 6 * 3600)
        let connector = LocalDirectoryConnector(directory: directory, format: format)
        // The services' store: in Core mode every change to a record that replicates goes through the ledger.
        let store = services.store
        let runner = ConnectorRunner(store: store, clock: services.clock, logger: logger)
        let report: SyncReport
        switch format {
        case .mail:
            report = await runner.synchronize(
                sourceID: source.id, connector: connector,
                processor: MailBatchProcessor(
                    store: store, raw: storage.rawContent, settings: services.settings, clock: services.clock,
                    mailboxAddress: settings.emailSender.address, limits: settings.messageLimits),
                limits: settings.syncLimits)
        case .calendar:
            report = await runner.synchronize(
                sourceID: source.id, connector: connector,
                processor: CalendarBatchProcessor(
                    settings: services.settings, clock: services.clock, limits: settings.calendarLimits),
                limits: settings.syncLimits)
        case .feed:
            report = await runner.synchronize(
                sourceID: source.id, connector: connector,
                processor: NewsBatchProcessor(
                    store: store, raw: storage.rawContent, clock: services.clock,
                    maxFeedBytes: settings.maxFeedBytes),
                limits: settings.syncLimits)
        }
        try application.ingested(report)
        return report
    }

    /// Writes a consistent backup with its manifest into `directory`. A host in Core mode refuses: a restore of that
    /// backup would rewind Core's history, so Core's dataset is backed up with ``backupCore(settings:secrets:to:now:)``
    /// and restored by Core recovery under a new recovery epoch (R2 plan §6).
    public func backup(to directory: URL) throws -> BackupManifest {
        guard core == nil else { throw HostError.refused(Self.coreBackupGuidance) }
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return try storage.maintenance.backup(
            to: directory, now: application.services.clock.now(), applicationVersion: settings.applicationVersion)
    }

    /// Why the R1 backup refuses Core mode, and what backs a Core dataset up instead.
    public static let coreBackupGuidance =
        "`lisa backup` copies the data store of Lisa without Core, and this data directory is in Core mode: back up "
        + "Core's dataset with `lisa core backup --output <directory>` while no host runs. Core signs that backup, "
        + "and Core recovery restores it under a new recovery epoch"

    /// Restores a backup into a data directory that no runtime holds. The replaced database is kept beside it. A data
    /// directory where a Lisa Core restore stopped before it finished is refused: only that restore may continue.
    public static func restore(backupFile: URL, dataDirectory: URL, now: Date) throws -> RestoreReport {
        let lock = try DataDirectoryLock.acquire(directory: dataDirectory, mode: "restore", now: now)
        defer { lock.release() }
        try refuseInterruptedCoreRestore(in: dataDirectory)
        return try StoreRestore.restore(
            backupFile: backupFile, databasePath: dataDirectory.appendingPathComponent("lisa.sqlite").path, now: now)
    }
}
