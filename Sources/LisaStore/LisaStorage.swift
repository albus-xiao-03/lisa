// Opens the database for writing (protective pragmas, owner-only file permissions, migrations and a schema check),
// or for reading only, for inspection.

import Foundation
import LisaPorts
import LisaSQLite
import Synchronization

/// The opened store: records, raw content and maintenance on one serialized connection.
public final class LisaStorage: Sendable {
    public let records: SQLiteRecordStore
    public let rawContent: SQLiteRawContentStore
    public let maintenance: SQLiteStoreMaintenance
    public let migration: MigrationReport
    public let path: String
    private let database: SQLiteDatabase
    /// Called after every write transaction of ``ledgerWrite(_:)`` that committed.
    private let ledgerCommitObserver = Mutex<(@Sendable () -> Void)?>(nil)

    /// Opens or creates the database at `path` and migrates it to the newest schema.
    ///
    /// A failed migration leaves the previous data in place (and a pre-migration copy beside it); the database is never
    /// recreated or discarded.
    public static func open(path: String, now: Date, migrations: [Migration] = Migrations.all) throws -> LisaStorage {
        let isNew = !FileManager.default.fileExists(atPath: path)
        let database = try SQLiteDatabase(path: path)
        if isNew { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path) }
        try database.perform { session in
            try session.query("PRAGMA journal_mode = WAL")
            try session.execute("PRAGMA synchronous = FULL")
            try session.execute("PRAGMA foreign_keys = ON")
            try session.execute("PRAGMA trusted_schema = OFF")
            // Deleted content is overwritten in the file rather than left in free pages (R2 plan §3.4).
            try session.execute("PRAGMA secure_delete = ON")
        }
        let report = try MigrationRunner.migrate(database, migrations: migrations, now: now)
        if report.toVersion == Migrations.latestVersion { try verifySchema(database) }
        return LisaStorage(database: database, migration: report)
    }

    /// Opens an existing database for reading only, for inspection while the caller holds the data directory's lock
    /// (R2 plan §5.1). SQLite opens the connection read-only and refuses every write through it; it still reads
    /// changes committed to the write-ahead log. Nothing is migrated or created, and the schema must be the newest
    /// this build knows: only opening the database for writing migrates an older one.
    public static func openForReading(path: String) throws -> LisaStorage {
        guard FileManager.default.fileExists(atPath: path) else {
            throw StoreError.unavailable("there is no database at \(path)")
        }
        let database = try SQLiteDatabase(path: path, readOnly: true, create: false)
        let version = try database.perform { session in
            try session.execute("PRAGMA query_only = ON")
            try session.execute("PRAGMA trusted_schema = OFF")
            return try session.userVersion()
        }
        if version > Migrations.latestVersion {
            throw StoreError.schemaTooNew(found: version, supported: Migrations.latestVersion)
        }
        guard version == Migrations.latestVersion else {
            throw StoreError.unavailable(
                "the database has schema \(version) and needs schema \(Migrations.latestVersion); "
                    + "start the host once to migrate it")
        }
        try verifySchema(database)
        return LisaStorage(
            database: database,
            migration: MigrationReport(fromVersion: version, toVersion: version, preMigrationBackup: nil))
    }

    private init(database: SQLiteDatabase, migration: MigrationReport) {
        self.database = database
        records = SQLiteRecordStore(database: database)
        rawContent = SQLiteRawContentStore(database: database)
        maintenance = SQLiteStoreMaintenance(database: database)
        self.migration = migration
        path = database.path
    }

    /// Runs `body` in one write transaction that sees both the ledger's tables and the domain records, so a Core
    /// decision, its domain effect and its change-log position commit together or not at all (R2 plan §3.3). The
    /// transaction is short and synchronous: no suspension, network I/O or nested store call may happen inside it.
    @discardableResult
    public func ledgerWrite<T>(_ body: (SQLiteSession, any RecordWriting) throws -> T) throws -> T {
        let result = try mapBusy { try database.writeTransaction { try body($0, RecordSession(session: $0)) } }
        ledgerCommitObserver.withLock { $0 }?()
        return result
    }

    /// Sets the function called after every write transaction of ``ledgerWrite(_:)`` that committed, or removes it.
    /// It runs on the committing thread once the transaction has ended, and must return at once: Core's evidence
    /// journal uses it to learn that the ledger changed.
    public func observeLedgerCommits(_ observer: (@Sendable () -> Void)?) {
        ledgerCommitObserver.withLock { $0 = observer }
    }

    /// Runs `body` in one read transaction over the ledger's tables and the domain records.
    @discardableResult
    public func ledgerRead<T>(_ body: (SQLiteSession, any RecordReading) throws -> T) throws -> T {
        try mapBusy { try database.readTransaction { try body($0, RecordSession(session: $0)) } }
    }

    /// Runs `body` on the connection outside any transaction, for maintenance such as a WAL checkpoint.
    @discardableResult
    public func ledgerMaintenance<T>(_ body: (SQLiteSession) throws -> T) throws -> T {
        try mapBusy { try database.perform(body) }
    }

    /// Copies the whole database to the file at `path` as one consistent cut, with SQLite's online backup API. The
    /// caller creates the file first, where only the owner can reach it.
    public func copyDatabase(to path: String) throws {
        try mapBusy { try database.backup(to: path) }
    }

    private func mapBusy<T>(_ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch let error as SQLiteError where error.isBusy {
            throw StoreError.unavailable("the database is busy")
        }
    }

    /// Confirms every collection and indexed column the code expects exists.
    private static func verifySchema(_ database: SQLiteDatabase) throws {
        try database.perform { session in
            for type in CollectionRegistry.all {
                let columns = Set(
                    try session.query("PRAGMA table_info(\(type.collectionName))").compactMap {
                        $0.count > 1 ? $0[1].text : nil
                    })
                let expected = Set(type.indexes.map(\.name) + ["id", "revision", "updated_at", "body"])
                let missing = expected.subtracting(columns)
                guard missing.isEmpty else {
                    throw StoreError.corrupt(
                        "collection \(type.collectionName) lacks columns \(missing.sorted().joined(separator: ", "))")
                }
            }
        }
    }
}
