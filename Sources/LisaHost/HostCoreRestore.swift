// Restoring a Core backup from the owner's command line (R2 plan §6, R2-DEC-28). A restore runs offline, holding the
// data directory's lock. It verifies the backup with Core's configured signing key as the anchor, which must also be
// the key that signed it, and records its progress in `core-restore.json` before it changes anything. It copies the
// backup beside the database, holds the copy for review, moves the database it replaces aside and renames the copy
// into its place; nothing is deleted. While that record exists, no host opens the data directory and no other restore
// replaces its database: the owner finishes the restore, or abandons it before it installs anything. A backup whose
// ledger kept Core's evidence journal names it, and the restore reads it in the configured directory before it records
// anything, to learn what the dataset committed and submitted after the backup was taken (R2-DEC-32); the owner may
// restore without it, explicitly.

import Foundation
import LisaCoreLedger
import LisaRuntime
import LisaSecrets

#if canImport(Glibc)
    import Glibc
#elseif canImport(Darwin)
    import Darwin
#endif

/// A finished Core restore as the owner's commands report it.
public struct CoreRestoreSummary: Codable, Hashable, Sendable {
    public var restore: String
    public var dataset: String
    /// The backup's manifest, as the last run named it, and the digest of its signed body.
    public var manifest: String
    public var manifestDigest: String
    /// The backup's cut: its recovery epoch, Core's change-log head and roster version, and when it was taken, in
    /// milliseconds since 1970.
    public var sourceEpoch: String
    public var sourcePosition: Int64
    public var sourceRosterVersion: Int64
    public var sourceCreatedAt: Int64
    /// The Core signing key that signed the backup, which vouched for it as Core's configured signing key.
    public var signerKeyID: String
    /// The fresh recovery epoch reserved for the review that confirms the restore.
    public var reservedEpoch: String
    /// The scopes the restore holds until a review releases them.
    public var heldScopes: [String]
    /// Where the database the restore replaced was moved, or nil when the data directory held none.
    public var previousDatabase: String?
    /// The record of the finished restore, kept in the data directory.
    public var record: String
    /// Whether this run finished a restore that an earlier run started.
    public var resumed: Bool
    /// What Core's evidence journal witnessed of the backup, as the restore recorded it.
    public var witness: CoreRestoreWitnessSummary?
}

/// What Core's evidence journal witnessed of a restore's backup (R2-DEC-32), or after the ledger's last entry for a
/// re-anchor run (R2-DEC-37), as the owner's commands report it.
public struct CoreRestoreWitnessSummary: Codable, Hashable, Sendable {
    /// `journal`: the restore read the journal its backup names; `unwitnessed`: the owner restored without it, and the
    /// restored Core begins a new journal once the review releases it; `none`: the backup's ledger kept no journal.
    public var mode: String
    /// The backup's journal and the last entry its ledger recorded publishing there.
    public var journal: String?
    public var prefixSequence: Int64?
    /// The journal's last entry when the review last read it, its digest, and when the review read it, in
    /// milliseconds since 1970.
    public var headSequence: Int64?
    public var headDigest: String?
    public var readAt: Int64?
    /// How many events of each kind the entries after the prefix hold.
    public var events: [String: Int]
    /// The delivery attempts witnessed after the prefix, and the distinct deliveries they name.
    public var submissions: Int
    public var deliveries: Int
    /// The witnessed ledger facts that the history does not hold, as a release names them.
    public var unheld: [String]
    /// Whether a re-anchor run recorded the witness: its prefix is then the entry the ledger recorded publishing last,
    /// not a backup's, and its ledger is this Core's own.
    public var reanchorRun: Bool

    init(_ witness: CoreRestoreWitness) {
        mode = witness.mode.rawValue
        journal = witness.journal?.text
        prefixSequence = witness.prefixSequence
        headSequence = witness.head?.sequence
        headDigest = witness.head?.digest?.text
        readAt = witness.readMilliseconds
        events = witness.events
        submissions = witness.submissions.count
        deliveries = witness.witnessedDeliveries.count
        unheld = witness.outstanding
        reanchorRun = witness.isReanchorRun
    }
}

/// A Core restore that the owner abandoned before it installed anything.
public struct CoreRestoreAbandonment: Codable, Hashable, Sendable {
    public var restore: String
    public var manifest: String
    /// The record of the abandoned restore, kept in the data directory.
    public var record: String
    /// The files the restore had staged beside the database, which are kept.
    public var staged: [String]
}

/// A Core restore that stopped after it began to record its progress in the data directory. Nothing was deleted, and
/// no host opens the data directory until the restore is finished, or abandoned before it installs anything.
public struct CoreRestoreStopped: Error, Hashable, Sendable, CustomStringConvertible {
    /// Why it stopped.
    public let reason: String
    /// What the owner can do next.
    public let guidance: String

    public var description: String { "the Core restore stopped: \(reason). \(guidance)" }
}

/// A Core restore's progress, recorded in the data directory while it runs and kept once it finishes or is abandoned.
struct CoreRestoreIntent: Codable, Hashable, Sendable {
    static let currentFormat = "lisa-core-restore-intent-1"

    enum Stage: String, Codable, Sendable {
        /// The backup is being copied and held beside the database, which nothing has changed.
        case staging
        /// The held copy is whole; the database it replaces may be partly moved aside.
        case prepared
        /// The held copy is the data directory's database.
        case installed
    }

    var format = Self.currentFormat
    var restore: String
    var reservedEpoch: String
    var stage: Stage
    /// The backup's manifest, as the last run named it.
    var manifest: String
    /// The digest of the manifest's signed body: a restore continues only from the same backup.
    var manifestDigest: String
    var dataset: String
    /// When the restore started and, once abandoned, when it was, in milliseconds since 1970.
    var startedAt: Int64
    var abandonedAt: Int64?

    func identity() throws -> CoreRestoreIdentity {
        try CoreRestoreIdentity(restore: restore, reservedEpoch: reservedEpoch)
    }
}

/// A file operation of a Core restore that failed.
struct CoreRestoreFileFailure: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }

    /// A failure of a system call, with the reason `code` gives.
    init(_ what: String, code: Int32) {
        description = "\(what): \(String(cString: strerror(code)))"
    }
}

/// The files of Core restores in a data directory, and the file operations a restore makes there. Every move refuses a
/// destination that exists, and nothing is deleted.
struct CoreRestoreFiles {
    /// The files SQLite keeps beside a database: its write-ahead log, shared memory and rollback journal.
    static let companions = ["-wal", "-shm", "-journal"]
    static let maximumRecordBytes = 65_536

    let directory: URL

    /// The progress of the restore that has not finished.
    var intentFile: URL { directory.appendingPathComponent("core-restore.json") }
    var databaseFile: URL { directory.appendingPathComponent("lisa.sqlite") }

    /// The copy of the backup that restore `restore` holds before it installs it.
    func staged(_ restore: String) -> URL {
        directory.appendingPathComponent("lisa.sqlite.core-restore-\(restore)")
    }

    /// Where restore `restore` moves the database it replaces.
    func previous(_ restore: String) -> URL {
        directory.appendingPathComponent("lisa.sqlite.before-core-restore-\(restore)")
    }

    /// Where a run of restore `restore` moves a copy that an earlier run left staging.
    func interrupted(_ restore: String, at stamp: Int64) -> URL {
        directory.appendingPathComponent("lisa.sqlite.core-restore-\(restore).interrupted-\(stamp)")
    }

    /// The kept record of restore `restore` once it finished.
    func record(_ restore: String) -> URL {
        directory.appendingPathComponent("core-restore-\(restore).json")
    }

    /// The kept record of restore `restore` once it was abandoned.
    func abandoned(_ restore: String) -> URL {
        directory.appendingPathComponent("core-restore-\(restore).abandoned.json")
    }

    /// Whether anything, even a dangling symbolic link, is at `path`.
    func exists(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0
    }

    /// Whether `path` names an empty regular file, and not a symbolic link.
    func isEmptyFile(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFREG && info.st_size == 0
    }

    /// The progress of the restore that has not finished, or nil when none is recorded.
    func readIntent() throws(HostError) -> CoreRestoreIntent? {
        guard let intent = try readRecord(CoreRestoreIntent.self, at: intentFile, damaged: damaged) else { return nil }
        do {
            _ = try intent.identity()
        } catch {
            throw damaged(String(describing: error))
        }
        guard intent.format == CoreRestoreIntent.currentFormat else {
            throw damaged("its format is \(intent.format), which this version of Lisa does not read")
        }
        return intent
    }

    /// The record at `file`, or nil when there is none: a regular file of at most 64 KiB, and not a symbolic link, that
    /// holds a `Record` in JSON. `damaged` says why a record that is there cannot be read.
    func readRecord<Record: Decodable>(_ type: Record.Type, at file: URL, damaged: (String) -> HostError)
        throws(HostError) -> Record?
    {
        var info = stat()
        guard lstat(file.path, &info) == 0 else {
            let code = errno
            if code == ENOENT { return nil }
            throw damaged(String(cString: strerror(code)))
        }
        guard (info.st_mode & S_IFMT) == S_IFREG, Int64(info.st_size) <= Int64(Self.maximumRecordBytes) else {
            throw damaged("it is not a regular file of at most 64 KiB")
        }
        do {
            return try JSONDecoder().decode(Record.self, from: Data(contentsOf: file))
        } catch {
            throw damaged(String(describing: error))
        }
    }

    private func damaged(_ reason: String) -> HostError {
        .refused(
            "\(intentFile.path) records a Lisa Core restore that has not finished, but it cannot be read (\(reason)); "
                + "no host opens the data directory while it is there, so move it aside only once the data "
                + "directory's database is known to be whole")
    }

    /// Records `intent`, as ``writeRecord(_:to:)`` writes a record.
    func writeIntent(_ intent: CoreRestoreIntent) throws {
        try writeRecord(intent, to: intentFile)
    }

    /// Records `record` in JSON at `file`: written to a new owner-only file beside it, synced, renamed over `file`, and
    /// the directory synced.
    func writeRecord<Record: Encodable>(_ record: Record, to file: URL) throws {
        let partialFile = URL(fileURLWithPath: file.path + ".partial")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(record)
        let descriptor = open(partialFile.path, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
        guard descriptor >= 0 else {
            throw CoreRestoreFileFailure("\(partialFile.path) cannot be written", code: errno)
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
        } catch {
            throw CoreRestoreFileFailure("\(partialFile.path) cannot be written: \(error.localizedDescription)")
        }
        guard rename(partialFile.path, file.path) == 0 else {
            throw CoreRestoreFileFailure("\(partialFile.path) cannot be renamed to \(file.path)", code: errno)
        }
        try syncDirectory()
    }

    /// Syncs the data directory, so that the names a restore created, moved or renamed there are on stable storage.
    func syncDirectory() throws {
        let descriptor = open(directory.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw CoreRestoreFileFailure("\(directory.path) cannot be opened to sync it", code: errno)
        }
        defer { close(descriptor) }
        guard fsync(descriptor) == 0 else {
            throw CoreRestoreFileFailure("\(directory.path) cannot be synced", code: errno)
        }
    }

    /// Moves `source` to `destination`, which must be free.
    func move(_ source: String, to destination: String) throws {
        guard !exists(destination) else { throw CoreRestoreFileFailure("\(destination) already exists") }
        guard rename(source, destination) == 0 else {
            throw CoreRestoreFileFailure("\(source) cannot be moved to \(destination)", code: errno)
        }
    }

    /// Moves the database at `source`, with whichever companions it has, to `destination` and the same names after
    /// it. The companions move first, so that no database is ever left beside another database's log.
    func moveDatabase(_ source: URL, to destination: URL) throws {
        for suffix in Self.companions + [""] where exists(source.path + suffix) {
            try move(source.path + suffix, to: destination.path + suffix)
        }
    }

    /// Installs the copy that restore `restore` holds: the database it replaces moves aside with its companions, then
    /// the copy is renamed into its place. When the copy is gone, an earlier run installed it.
    ///
    /// The hold leaves the copy whole in its own file. A connection that only read it since, such as the owner's
    /// look at a restore that stopped, may have left an empty log and shared memory beside it: they hold nothing of
    /// the copy and stay under its old name. A log or rollback journal that is not empty means that something wrote
    /// to the copy after it was held, and is refused.
    func install(_ restore: String) throws {
        try install(held: staged(restore), replacing: previous(restore))
    }

    /// Installs the held copy at `staged` as ``install(_:)`` installs a restore's: the database moves aside to
    /// `previous` with its companions, then the copy is renamed into its place. When the copy is gone, an earlier run
    /// installed it.
    func install(held staged: URL, replacing previous: URL) throws {
        guard exists(staged.path) else { return }
        for suffix in ["-wal", "-journal"] where exists(staged.path + suffix) && !isEmptyFile(staged.path + suffix) {
            throw CoreRestoreFileFailure(
                "\(staged.path)\(suffix) lies beside the held copy and is not empty: something wrote to the copy "
                    + "after it was held, and a held copy must be whole in its own file")
        }
        try moveDatabase(databaseFile, to: previous)
        try syncDirectory()
        try move(staged.path, to: databaseFile.path)
        try syncDirectory()
    }

    /// Keeps the record of the restore as `record`, which must be free: the restore no longer stops a host.
    func keep(as record: URL) throws {
        try keep(intentFile, as: record)
    }

    /// Keeps the progress record at `file` as `record`, which must be free: it no longer stops a host.
    func keep(_ file: URL, as record: URL) throws {
        try move(file.path, to: record.path)
        try syncDirectory()
    }

    /// The files that restore `restore` staged, and that its runs moved aside, beside the database.
    func stagedFiles(_ restore: String) -> [String] {
        let prefix = staged(restore).lastPathComponent
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) }.sorted().map { directory.appendingPathComponent($0).path }
    }
}

extension LisaHost {
    /// Restores a Core backup into the data directory of `settings`, held for review (R2 plan §6, R2-DEC-28), and
    /// returns what it restored. No host may run: the restore holds the data directory's lock, and fails with
    /// `RuntimeError.dataDirectoryInUse` otherwise.
    ///
    /// `manifest` names the backup's manifest. The backup is verified with Core's signing key, read from `secrets`, as
    /// the anchor, and that key must be the key that signed it, since the restored ledger signs with it. A new restore
    /// needs a data directory without a database, or with the database of the backup's dataset, which it replaces; it
    /// refuses a database that it cannot read, that holds no Core dataset or that holds another, which the owner moves
    /// aside first. It records its progress, copies the backup's bytes as its manifest names them, migrates and holds
    /// the copy, then moves the database it replaces aside and renames the copy into its place.
    ///
    /// A restore that stopped continues when it runs again: with the same backup, or without `manifest`, from the
    /// backup it recorded. Once its held copy is whole, it finishes without the backup. No restore runs while the
    /// install of a fenced copy's tail has not finished (``importCoreTail(settings:statement:now:)``).
    ///
    /// A backup whose ledger kept Core's evidence journal names it: before a run copies and holds the backup, it reads
    /// that journal in `core.journalDirectory` (``CoreRestore/readWitness(of:journal:nowMilliseconds:)``), and the hold
    /// records what the journal witnessed after the backup's cut. A journal that is not configured, cannot be read,
    /// does not verify, is another journal or lacks the backup's prefix refuses the run. With `unwitnessed`, the owner
    /// restores without reading it: the restore records that nothing witnessed the backup's tail, and the restored
    /// Core begins a new journal, which names the backup's journal as replaced, once the review releases it.
    ///
    /// - Throws: ``CoreRestoreStopped`` when it stops after it began to record its progress; otherwise the refusal or
    ///   the verification failure, with nothing changed.
    public static func restoreCore(
        settings: HostSettings, secrets: any SecretStore, manifest: URL?, unwitnessed: Bool = false,
        now: Date = Date()
    ) throws -> CoreRestoreSummary {
        guard settings.core != nil else {
            throw HostError.coreUnavailable("Core mode is off in the configuration (core.enabled)")
        }
        let directory = settings.dataDirectory
        let named = manifest?.standardizedFileURL
        if let named, isInside(named, directory) {
            throw HostError.refused(
                "the backup \(named.path) lies inside the data directory: restore from a backup kept apart from the "
                    + "data it replaces")
        }
        let lock = try DataDirectoryLock.acquire(directory: directory, mode: "core-restore", now: now)
        defer { lock.release() }
        try refuseInterruptedCoreTail(in: directory)
        let files = CoreRestoreFiles(directory: directory)
        let started = try files.readIntent()
        // The backup is needed to start a restore or to stage its copy; once the copy is whole, it is not.
        var verification: CoreBackupVerification?
        var source = named
        if source == nil, let started, started.stage == .staging {
            source = URL(fileURLWithPath: started.manifest)
        }
        if let source {
            verification = try verifyForRestore(manifest: source, settings: settings, secrets: secrets)
        }
        var intent: CoreRestoreIntent
        if let started {
            if let verification, verification.body.digest.text != started.manifestDigest {
                throw HostError.refused(
                    "the data directory holds a Lisa Core restore of another backup that has not finished. "
                        + interruptedGuidance(started))
            }
            intent = started
            if let source { intent.manifest = source.path }
            intent.abandonedAt = nil
        } else {
            guard let source, let verification else {
                throw HostError.refused(
                    "no Lisa Core restore waits to finish: name the manifest of the backup to restore")
            }
            try refuseRestoreTarget(files, backup: verification.body)
            let identity = CoreRestoreIdentity.random()
            intent = CoreRestoreIntent(
                restore: identity.restore.text, reservedEpoch: identity.reservedEpoch.text, stage: .staging,
                manifest: source.path, manifestDigest: verification.body.digest.text,
                dataset: verification.body.dataset.text, startedAt: milliseconds(now))
        }
        // A run that copies and holds the backup reads its journal first, before anything changes.
        var witness: CoreRestoreWitnessReading?
        if intent.stage == .staging, let verification {
            witness = try readRestoreWitness(verification, settings: settings, unwitnessed: unwitnessed, now: now)
        }
        do {
            try files.writeIntent(intent)
            let identity = try intent.identity()
            if intent.stage == .staging, let source, let verification {
                let staged = files.staged(intent.restore)
                try files.moveDatabase(staged, to: files.interrupted(intent.restore, at: milliseconds(now)))
                try CoreRestore.copyDatabase(of: verification, manifest: source, to: staged)
                _ = try CoreRestore.hold(
                    database: staged, as: identity, verification: verification, witness: witness, now: now)
                try files.syncDirectory()
                intent.stage = .prepared
                try files.writeIntent(intent)
            }
            if intent.stage == .prepared { try files.install(intent.restore) }
            guard let review = try CoreRestore.recoveryReview(in: files.databaseFile, restore: identity.restore),
                review.hold.reservedEpoch == identity.reservedEpoch,
                review.hold.source.manifestDigest.text == intent.manifestDigest
            else {
                throw CoreRestoreFileFailure(
                    "the data directory's database does not hold restore \(intent.restore) of the backup")
            }
            let hold = review.hold
            if intent.stage != .installed {
                intent.stage = .installed
                try files.writeIntent(intent)
            }
            let record = files.record(intent.restore)
            try files.keep(as: record)
            let previous = files.previous(intent.restore)
            return CoreRestoreSummary(
                restore: intent.restore, dataset: intent.dataset, manifest: intent.manifest,
                manifestDigest: intent.manifestDigest, sourceEpoch: hold.source.epoch.text,
                sourcePosition: hold.source.position, sourceRosterVersion: hold.source.rosterVersion,
                sourceCreatedAt: hold.source.createdMilliseconds, signerKeyID: hold.source.signerKeyID.hex,
                reservedEpoch: hold.reservedEpoch.text, heldScopes: hold.heldScopes.map(\.rawValue),
                previousDatabase: files.exists(previous.path) ? previous.path : nil, record: record.path,
                resumed: started != nil, witness: review.witness.map(CoreRestoreWitnessSummary.init))
        } catch {
            let left: CoreRestoreIntent? = try? files.readIntent()
            throw CoreRestoreStopped(
                reason: String(describing: error),
                guidance: left.map(interruptedGuidance) ?? "The data directory's database was not changed.")
        }
    }

    /// Abandons the Core restore that has not finished in the data directory of `settings`, when it has installed
    /// nothing: its record is kept as abandoned, and the copies it staged stay beside the database, which it never
    /// changed. A restore whose held copy is whole may have begun to move the database aside, so it can only be
    /// finished. No host may run: this holds the data directory's lock.
    public static func abandonCoreRestore(settings: HostSettings, now: Date = Date()) throws
        -> CoreRestoreAbandonment
    {
        let directory = settings.dataDirectory
        let lock = try DataDirectoryLock.acquire(directory: directory, mode: "core-restore", now: now)
        defer { lock.release() }
        let files = CoreRestoreFiles(directory: directory)
        guard var intent = try files.readIntent() else {
            throw HostError.refused("no Lisa Core restore waits to finish in \(directory.path)")
        }
        guard intent.stage == .staging else {
            throw HostError.refused(
                "restore \(intent.restore) of \(intent.manifest) may have begun to install the restored database, so "
                    + "it cannot be abandoned: run `lisa core restore` again to finish it")
        }
        intent.abandonedAt = milliseconds(now)
        let record = files.abandoned(intent.restore)
        do {
            try files.writeIntent(intent)
            try files.keep(as: record)
        } catch {
            throw CoreRestoreStopped(
                reason: String(describing: error),
                guidance: "Restore \(intent.restore) is not abandoned yet: run `lisa core restore --abandon` again.")
        }
        return CoreRestoreAbandonment(
            restore: intent.restore, manifest: intent.manifest, record: record.path,
            staged: files.stagedFiles(intent.restore))
    }

    /// Refuses while the data directory `directory` records a Core restore, or the install of a fenced copy's tail
    /// (``refuseInterruptedCoreTail(in:)``), that has not finished: until it finishes, or is abandoned before it
    /// installs anything, the data directory may lie between two databases.
    static func refuseInterruptedCoreRestore(in directory: URL) throws(HostError) {
        if let intent = try CoreRestoreFiles(directory: directory).readIntent() {
            throw .refused(
                "the data directory \(directory.path) holds a Lisa Core restore that has not finished, and no host "
                    + "opens it and no other restore replaces its database until then. " + interruptedGuidance(intent))
        }
        try refuseInterruptedCoreTail(in: directory)
    }

    /// What the owner can do about a restore that has not finished.
    static func interruptedGuidance(_ intent: CoreRestoreIntent) -> String {
        switch intent.stage {
        case .staging:
            "Restore \(intent.restore) of \(intent.manifest) has installed nothing: run `lisa core restore` again to "
                + "finish it, or `lisa core restore --abandon` to abandon it."
        case .prepared, .installed:
            "Restore \(intent.restore) of \(intent.manifest) has a whole held copy and may have begun to install it: "
                + "run `lisa core restore` again to finish it."
        }
    }

    /// What a restore reads of the evidence journal that the backup `verification` verified names (R2-DEC-32): the
    /// journal in `core.journalDirectory`, checked where it lies as Core checks it when it starts; nothing when the
    /// backup's ledger kept no journal, or when the owner restores `unwitnessed`.
    static func readRestoreWitness(
        _ verification: CoreBackupVerification, settings: HostSettings, unwitnessed: Bool, now: Date
    ) throws -> CoreRestoreWitnessReading {
        guard let prefix = verification.body.journal, !unwitnessed else {
            return try CoreRestore.readWitness(
                of: verification, journal: .unwitnessed, nowMilliseconds: milliseconds(now))
        }
        func refused(_ reason: String) -> HostError {
            .refused(
                "the evidence journal \(prefix.journal.text) that the backup's ledger kept cannot be read: \(reason). "
                    + "A restore reads it to learn what the dataset committed and submitted after the backup was "
                    + "taken: configure core.journalDirectory as the directory that holds it, or restore with "
                    + "--unwitnessed, which records that nothing witnessed the backup's tail and begins a new journal "
                    + "once the review releases the restore")
        }
        guard let core = settings.core, let directory = core.journalDirectory else {
            throw refused("core.journalDirectory is not configured")
        }
        do throws(HostError) {
            _ = try CoreJournalPlacement.check(
                directory, dataDirectory: settings.dataDirectory, onDataVolumeAccepted: core.journalOnDataVolume)
        } catch {
            throw refused(HostCore.reason(error))
        }
        do {
            return try CoreRestore.readWitness(
                of: verification, journal: .read(CoreJournalDirectory(directory)), nowMilliseconds: milliseconds(now))
        } catch let error as CoreJournalError {
            throw refused(String(describing: error))
        }
    }

    /// Verifies the backup at `manifest` for a restore: its anchor is Core's configured signing key, which must also be
    /// the key that signed it, since the restored ledger signs with that key.
    static func verifyForRestore(manifest: URL, settings: HostSettings, secrets: any SecretStore) throws
        -> CoreBackupVerification
    {
        let anchor = try coreSigningKey(settings, secrets: secrets).publicKey.fingerprintHex
        let verification: CoreBackupVerification
        do {
            verification = try CoreBackup.verify(manifest: manifest, anchorKeyID: anchor)
        } catch CoreBackupError.anchor(let reason) {
            throw HostError.refused(
                "Core's configured signing key does not vouch for the backup: \(reason). A restore needs the key that "
                    + "signed the backup configured as Core's signing key")
        }
        guard verification.body.signerKeyID.hex == anchor else {
            throw HostError.refused(
                "the backup was signed by Core signing key \(verification.body.signerKeyID.hex), not by the "
                    + "configured key \(anchor): a restore needs the key that signed the backup configured as Core's "
                    + "signing key")
        }
        return verification
    }

    /// Refuses a new restore unless the data directory holds no database, or the database of the backup's dataset.
    static func refuseRestoreTarget(_ files: CoreRestoreFiles, backup body: CoreBackupManifestBody) throws {
        let database = files.databaseFile
        guard files.exists(database.path) else {
            let strays = CoreRestoreFiles.companions.filter { files.exists(database.path + $0) }
            guard strays.isEmpty else {
                throw HostError.refused(
                    "the data directory holds " + strays.map { "lisa.sqlite\($0)" }.joined(separator: ", ")
                        + " without lisa.sqlite: move them aside before restoring, since a restored database must "
                        + "not lie beside another database's files")
            }
            return
        }
        let found: String?
        do {
            found = try CoreRestore.ledgerDataset(at: database)?.text
        } catch {
            throw HostError.refused(
                "the data directory's database cannot be read (\(error)): a restore replaces only the database of the "
                    + "backup's dataset, so move a damaged database aside, with its -wal and -shm files, then restore "
                    + "again")
        }
        guard let found else {
            throw HostError.refused(
                "the data directory holds Lisa data without a Core dataset: a restore replaces only the database of "
                    + "the backup's dataset, so restore into another data directory, or move that database aside, "
                    + "with its -wal and -shm files, first")
        }
        guard found == body.dataset.text else {
            throw HostError.refused(
                "the data directory holds Core dataset \(found), not the backup's dataset \(body.dataset.text): a "
                    + "restore replaces only the database of the backup's dataset")
        }
    }
}
