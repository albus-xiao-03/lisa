// Core backups from the owner's command line (R2 plan §6). A backup holds the data directory's lock for its whole run,
// so no host serves and no writer changes the database while it is copied; it reads the database through a connection
// that cannot write, and signs the manifest with Core's signing key from the configured secret store. Verifying a
// backup reads only the backup and the anchor the owner names, and changes nothing.

import Foundation
import LisaCoreLedger
import LisaCrypto
import LisaRuntime
import LisaSecrets
import LisaStore

#if canImport(Glibc)
    import Glibc
#elseif canImport(Darwin)
    import Darwin
#endif

/// A Core backup as the owner's commands report it.
public struct CoreBackupSummary: Codable, Hashable, Sendable {
    /// The database file and its manifest beside it.
    public var database: String
    public var manifest: String
    public var dataset: String
    public var epoch: String
    /// Core's change-log head at the cut.
    public var position: Int64
    public var headConfirmation: Int64
    public var rosterVersion: Int64
    public var schemaVersion: Int64
    /// The database file's size and SHA-256 digest (unpadded base64url).
    public var bytes: Int64
    public var digest: String
    /// The key ID of the Core signing key that signed the manifest.
    public var signerKeyID: String
    /// When the backup was taken, in milliseconds since 1970.
    public var createdAt: Int64
    public var tables: Int
    public var decisions: Int64
    /// The manifest's format.
    public var format: String
    /// The evidence journal the backup's ledger keeps, and the last entry it recorded publishing there: the journal
    /// prefix the backup relates to. Nil when the ledger keeps no journal.
    public var journal: String?
    public var journalSequence: Int64?

    init(_ body: CoreBackupManifestBody, database: URL, manifest: URL) {
        self.database = database.path
        self.manifest = manifest.path
        dataset = body.dataset.text
        epoch = body.epoch.text
        position = body.position
        headConfirmation = body.headConfirmation
        rosterVersion = body.rosterVersion
        schemaVersion = body.schemaVersion
        bytes = body.fileBytes
        digest = body.fileDigest.text
        signerKeyID = body.signerKeyID.hex
        createdAt = body.createdMilliseconds
        tables = body.tables.count
        decisions = body.decisions.count
        format = body.format
        journal = body.journal?.journal.text
        journalSequence = body.journal?.sequence
    }
}

/// A Core backup that verified, and the trust its anchor established.
public struct CoreBackupCheck: Codable, Hashable, Sendable {
    public var backup: CoreBackupSummary
    /// The key ID of the Core signing key that vouched for the backup.
    public var anchorKeyID: String
    public var activeMembers: Int
    public var revokedMembers: Int
}

extension LisaHost {
    /// Writes a signed backup of the Core dataset that the data directory of `settings` holds into `directory`, which
    /// must lie outside the data directory. The manifest is signed with Core's signing key, read from `secrets`. The
    /// backup holds the data directory's lock, so it fails with `RuntimeError.dataDirectoryInUse` while a host runs: a
    /// Core backup is taken offline, as one consistent cut.
    public static func backupCore(
        settings: HostSettings, secrets: any SecretStore, to directory: URL, now: Date = Date()
    ) throws -> CoreBackupSummary {
        let database = try coreDatabase(settings)
        if isInside(directory, settings.dataDirectory) {
            throw HostError.refused(
                "the backup directory \(directory.path) lies inside the data directory: keep backups apart from the "
                    + "data they protect")
        }
        let lock = try DataDirectoryLock.acquire(directory: settings.dataDirectory, mode: "core-backup", now: now)
        defer { lock.release() }
        let signingKey = try coreSigningKey(settings, secrets: secrets)
        let storage: LisaStorage
        do {
            storage = try LisaStorage.openForReading(path: database.path)
        } catch {
            throw HostError.storeUnavailable(String(describing: error))
        }
        let result = try CoreBackup.write(
            from: storage, to: directory, signingKey: signingKey, applicationVersion: settings.applicationVersion,
            nowMilliseconds: milliseconds(now))
        return CoreBackupSummary(result.body, database: result.database, manifest: result.manifest)
    }

    /// Verifies the Core backup whose manifest is at `manifest` (``CoreBackup/verify(manifest:anchor:limits:)``). The
    /// anchor is the Core signing key named by `signerKeyID` when given, else Core's signing key configured in
    /// `settings` and read from `secrets`: a key the owner holds apart from the backup. Nothing in a data directory is
    /// read or written.
    public static func verifyCoreBackup(
        manifest: URL, signerKeyID: String?, settings: HostSettings?, secrets: any SecretStore
    ) throws -> CoreBackupCheck {
        let anchor: String
        if let signerKeyID {
            anchor = signerKeyID
        } else if let settings {
            anchor = try coreSigningKey(settings, secrets: secrets).publicKey.fingerprintHex
        } else {
            throw HostError.refused(
                "name the Core signing key that vouches for the backup, or configure Core's signing key")
        }
        let verification = try CoreBackup.verify(manifest: manifest, anchorKeyID: anchor)
        let database = manifest.deletingLastPathComponent().appendingPathComponent(verification.body.fileName)
        return CoreBackupCheck(
            backup: CoreBackupSummary(verification.body, database: database, manifest: manifest),
            anchorKeyID: verification.anchor.hex, activeMembers: verification.activeMembers,
            revokedMembers: verification.revokedMembers)
    }

    /// Core's signing key, read from `secrets` as the configuration of `settings` names it.
    static func coreSigningKey(_ settings: HostSettings, secrets: any SecretStore) throws(HostError)
        -> SoftwareP256SigningKey
    {
        guard let core = settings.core else {
            throw .coreUnavailable("Core mode is off in the configuration (core.enabled)")
        }
        let pem: String
        do {
            pem = try secrets.secret(for: core.signingKey).revealed
        } catch {
            throw .coreUnavailable("Core's signing key cannot be read: \(error)")
        }
        do {
            return try SoftwareP256SigningKey(pemRepresentation: pem)
        } catch {
            throw .coreUnavailable("Core's signing key is not an unencrypted P-256 private key in PEM")
        }
    }

    /// Whether `candidate` is `directory` or lies inside it, once symbolic links are resolved.
    static func isInside(_ candidate: URL, _ directory: URL) -> Bool {
        let inner = physicalPath(candidate)
        let outer = physicalPath(directory)
        return inner == outer || inner.hasPrefix(outer.hasSuffix("/") ? outer : outer + "/")
    }

    /// The path `url` names once every symbolic link along it is resolved, as the file system resolves it when the
    /// directory is created. A backup directory usually does not exist yet, and Foundation resolves the links of a
    /// path only when the whole path exists, so the deepest ancestor that exists is resolved with `realpath(3)`, and
    /// the components after it, which cannot be links, are appended and normalized.
    static func physicalPath(_ url: URL) -> String {
        var existing = url.absoluteURL.path
        var remainder = [String]()
        while !FileManager.default.fileExists(atPath: existing) {
            let parent = (existing as NSString).deletingLastPathComponent
            guard !parent.isEmpty, parent != existing else { break }
            remainder.insert((existing as NSString).lastPathComponent, at: 0)
            existing = parent
        }
        if let resolved = realpath(existing, nil) {
            existing = String(cString: resolved)
            free(resolved)
        }
        var path = URL(fileURLWithPath: existing)
        for component in remainder { path.appendPathComponent(component) }
        return path.standardizedFileURL.path
    }
}
