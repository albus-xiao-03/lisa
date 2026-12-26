// Restoring a verified Core backup (R2 plan §6, R2-DEC-28). A restore copies the backup's database only as the bytes
// its manifest names, checked while they are copied, since the backup may change after it was verified; then it
// migrates the copy and holds it for review before the host installs it. The host keeps the restore's progress in the
// data directory, so these steps take the restore's identity from the host and can be repeated after an interruption.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaStore
import LisaSyncProtocol

#if canImport(Glibc)
    import Glibc
#elseif canImport(Darwin)
    import Darwin
#endif

/// The identity a restore takes before it holds a ledger: the restore's identifier and the fresh recovery epoch it
/// reserves. The host records it first, so that a restore that stops resumes as the same restore.
public struct CoreRestoreIdentity: Hashable, Sendable {
    public let restore: RestoreID
    /// The fresh recovery epoch reserved for the review that confirms the restore.
    public let reservedEpoch: RecoveryEpoch

    /// A new restore's identity, drawn at random.
    public static func random() -> CoreRestoreIdentity {
        CoreRestoreIdentity(restore: .random(), reservedEpoch: .random())
    }

    /// The identity that `restore` and `reservedEpoch` name as text (``SyncID/text``).
    ///
    /// - Throws: ``ProtocolError`` when either is not an identifier.
    public init(restore: String, reservedEpoch: String) throws {
        self.init(restore: try RestoreID(text: restore), reservedEpoch: try RecoveryEpoch(text: reservedEpoch))
    }

    init(restore: RestoreID, reservedEpoch: RecoveryEpoch) {
        self.restore = restore
        self.reservedEpoch = reservedEpoch
    }
}

/// The steps of a Core restore that touch a database.
public enum CoreRestore {
    /// Copies the database file of the backup that `verification` verified, which lies beside its manifest at
    /// `manifest`, to `destination`, which must not exist. The copy is owner-only. While copying, it computes the size
    /// and SHA-256 digest of the bytes and refuses unless they are the manifest's, since the file may have changed
    /// after it was verified; a copy that is kept is synced to stable storage before this returns.
    ///
    /// - Throws: ``CoreBackupError/file(_:)`` when the backup cannot be read, the destination cannot be created or
    ///   written, or the bytes copied are not the manifest's. A refused copy stays at `destination`.
    public static func copyDatabase(of verification: CoreBackupVerification, manifest: URL, to destination: URL)
        throws
    {
        let body = verification.body
        let source = manifest.deletingLastPathComponent().appendingPathComponent(body.fileName)
        let input: FileHandle
        do {
            input = try FileHandle(forReadingFrom: source)
        } catch {
            throw CoreBackupError.file("\(source.path) cannot be read: \(error.localizedDescription)")
        }
        defer { try? input.close() }
        let descriptor = open(destination.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, mode_t(0o600))
        guard descriptor >= 0 else {
            throw CoreBackupError.file("\(destination.path) cannot be created: \(String(cString: strerror(errno)))")
        }
        let output = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? output.close() }
        var stream = Digests.Stream()
        var bytes: Int64 = 0
        do {
            while true {
                let part = try input.read(upToCount: 1 << 20) ?? Data()
                if part.isEmpty { break }
                bytes += Int64(part.count)
                guard bytes <= body.fileBytes else {
                    throw CoreBackupError.file(
                        "it is longer than the manifest states: it changed after it was verified")
                }
                stream.update(part)
                try output.write(contentsOf: part)
            }
        } catch let error as CoreBackupError {
            throw error
        } catch {
            throw CoreBackupError.file("it cannot be copied to \(destination.path): \(error.localizedDescription)")
        }
        let digest = try Digest256(bytes: stream.finalize())
        guard bytes == body.fileBytes, digest == body.fileDigest else {
            throw CoreBackupError.file(
                "the bytes copied are not the ones its manifest names: it changed after it was verified")
        }
        do {
            try output.synchronize()
        } catch {
            throw CoreBackupError.file(
                "the copy at \(destination.path) cannot be synced: \(error.localizedDescription)")
        }
    }

    /// Holds the database at `database`, a copy of the backup that `verification` verified that no connection has open,
    /// for review as the restore `identity` names, with `witness`, what the restore read of the backup's evidence
    /// journal, as ``CoreLedger/holdRestored(storage:restore:reservedEpoch:source:witness:nowMilliseconds:)``
    /// describes. The copy is migrated to the newest schema first, which keeps a copy of the backup's schema beside it.
    /// When its only connection closes, SQLite checkpoints the write-ahead log into the file and removes the log and
    /// its shared memory; they must be gone, so that the file alone holds the held ledger and can be renamed into
    /// place. Holding the same copy again returns its hold.
    ///
    /// - Throws: ``CoreLedgerError/invalidRequest(_:)`` when the copy does not hold the backup's cut, a store error
    ///   when it cannot be opened or migrated, and ``CoreBackupError/file(_:)`` when its log stays after it closes.
    public static func hold(
        database: URL, as identity: CoreRestoreIdentity, verification: CoreBackupVerification,
        witness: CoreRestoreWitnessReading? = nil, now: Date
    ) throws -> CoreRecoveryHold {
        let hold = try openAndHold(database, identity, CoreRestoreSource(verification), witness, now)
        for suffix in ["-wal", "-shm"] where FileManager.default.fileExists(atPath: database.path + suffix) {
            throw CoreBackupError.file(
                "\(database.path)\(suffix) stayed after the restored database closed: its log was not checkpointed")
        }
        return hold
    }

    /// Opens `database`, holds it and returns the hold; the connection closes when this returns.
    private static func openAndHold(
        _ database: URL, _ identity: CoreRestoreIdentity, _ source: CoreRestoreSource,
        _ witness: CoreRestoreWitnessReading?, _ now: Date
    ) throws -> CoreRecoveryHold {
        let storage = try LisaStorage.open(path: database.path, now: now)
        return try CoreLedger.holdRestored(
            storage: storage, restore: identity.restore, reservedEpoch: identity.reservedEpoch, source: source,
            witness: witness, nowMilliseconds: Int64((now.timeIntervalSince1970 * 1000).rounded(.down)))
    }

    /// The record of `restore` in the database at `database`, read through a connection that cannot write, or nil
    /// when its ledger names no such restore. The database must have the newest schema.
    public static func recoveryHold(in database: URL, restore: RestoreID) throws -> CoreRecoveryHold? {
        try CoreLedgerInspection(storage: try LisaStorage.openForReading(path: database.path))
            .recoveryHold(restore: restore)
    }

    /// The dataset of the Core ledger in the database at `database`, or nil when the database holds no Core ledger.
    /// It is read through a connection that cannot write, whatever the database's schema, so that a restore can check
    /// the database it would replace before anything migrates it.
    public static func ledgerDataset(at database: URL) throws -> DatasetID? {
        let connection = try SQLiteDatabase(path: database.path, readOnly: true, create: false)
        return try connection.perform { session -> DatasetID? in
            try session.execute("PRAGMA query_only = ON")
            try session.execute("PRAGMA trusted_schema = OFF")
            let tables = try session.query(
                "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'ledger_identity'")
            guard !tables.isEmpty else { return nil }
            let rows = try session.query("SELECT dataset FROM ledger_identity WHERE singleton = 1")
            guard let row = rows.first else { return nil }
            guard let bytes = row[0].blob else { throw CoreLedgerError.corrupt("ledger identity dataset") }
            return try DatasetID(bytes: bytes)
        }
    }
}

extension CoreLedger {
    /// The record of `restore` with its coverage, whether or not a review released it, or nil when the ledger names no
    /// such restore.
    public func recoveryHold(restore: RestoreID) throws -> CoreRecoveryHold? {
        try storage.ledgerRead { session, _ in try hold(session, restore) }
    }
}
