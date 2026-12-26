// Core backups (R2 plan §6): a consistent cut of the Core database, taken while no writer runs, and a manifest Core
// signs with its current key. The manifest describes the cut (dataset, epoch, head, positions, roster, signer history,
// schema and configuration references) and binds the file and every table by digest, so a verifier recomputes all of
// it from the file itself. Verification checks the file, its integrity, every digest and the signature, then
// establishes the backup's own trust from an anchor the owner holds apart from the backup, exactly as a device
// establishes first trust: a rehearsal of the restored ledger's trust that changes nothing. The manifest of a ledger
// that keeps an evidence journal (format 2) also names the journal prefix the backup relates to: the journal and the
// last entry the ledger recorded publishing there. Facts the journal holds after it are the backup's unknown tail.

import Foundation
import LisaCrypto
import LisaSQLite
import LisaStore
import LisaSyncProtocol
import LisaTrust

/// Why a Core backup could not be written or verified.
public enum CoreBackupError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The output directory cannot hold a backup.
    case output(String)
    /// The database holds no Core ledger.
    case notInitialized
    /// The signing key given is not Core's current signing key at the cut.
    case signerMismatch
    /// The manifest is missing, unreadable or malformed.
    case manifest(String)
    /// The database file is missing, or is not the file the manifest names.
    case file(String)
    /// SQLite's integrity check failed.
    case integrity(String)
    /// The backup's schema is outside the versions this build reads.
    case schema(found: Int, supported: ClosedRange<Int>)
    /// What the file holds differs from what the manifest states.
    case mismatch(String)
    /// The manifest's signature does not verify with Core's current key in the backup.
    case signature
    /// The anchor does not vouch for the backup's signer.
    case anchor(String)
    /// The backup's own roster, signer continuity and recovery head do not verify from the anchor.
    case trust(String)

    public var description: String {
        switch self {
        case .output(let detail): "the backup cannot be written there: \(detail)"
        case .notInitialized: "the database holds no Lisa Core dataset"
        case .signerMismatch: "the configured signing key is not the key Core signs with in this dataset"
        case .manifest(let detail): "the backup's manifest cannot be used: \(detail)"
        case .file(let detail): "the backup's database file cannot be used: \(detail)"
        case .integrity(let detail): "the backup's database fails SQLite's integrity check: \(detail)"
        case .schema(let found, let supported):
            "the backup has schema \(found), and this version of Lisa reads Core backups of schema "
                + "\(supported.lowerBound) to \(supported.upperBound)"
        case .mismatch(let detail): "the backup does not match its manifest: \(detail)"
        case .signature: "the manifest's signature does not verify with Core's signing key in the backup"
        case .anchor(let detail): "the trust anchor does not vouch for the backup: \(detail)"
        case .trust(let detail): "the backup's own trust does not verify from the anchor: \(detail)"
        }
    }
}

/// One table of a backup: how many rows it holds and their digest.
public struct CoreBackupTable: Hashable, Sendable {
    public let name: String
    public let rows: Int64
    public let digest: Digest256

    public init(name: String, rows: Int64, digest: Digest256) {
        self.name = name
        self.rows = rows
        self.digest = digest
    }
}

/// A count and digest over rows that never change once written, so a later copy of the same history yields the same
/// value for the part it shares with an earlier one.
public struct CoreBackupLineage: Hashable, Sendable {
    public let count: Int64
    public let digest: Digest256

    public init(count: Int64, digest: Digest256) {
        self.count = count
        self.digest = digest
    }
}

/// The evidence journal a backup's ledger keeps, and the last entry the ledger recorded publishing there: the journal
/// prefix the backup relates to (R2 plan §6).
public struct CoreBackupJournal: Hashable, Sendable {
    public let journal: JournalID
    /// The last entry the ledger recorded publishing there, 0 before its first.
    public let sequence: Int64
    /// That entry's digest, absent exactly when the sequence is 0.
    public let digest: Digest256?
    /// The change-log position of that entry's cut, absent exactly when the sequence is 0.
    public let cutPosition: Int64?

    public init(journal: JournalID, sequence: Int64, digest: Digest256?, cutPosition: Int64?) throws {
        let maximum = CanonicalValue.maximumIntegerMagnitude
        guard (0...maximum).contains(sequence), (sequence == 0) == (digest == nil),
            (sequence == 0) == (cutPosition == nil), cutPosition.map({ (0...maximum).contains($0) }) ?? true
        else {
            throw ProtocolError(
                .invalidValue, at: "\(CoreBackupManifestBody.messageName).journal",
                "a sequence above 0 has a digest and a cut position, and only such a one")
        }
        self.journal = journal
        self.sequence = sequence
        self.digest = digest
        self.cutPosition = cutPosition
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(
            value, at: path, required: ["journal", "sequence"], optional: ["cut_position", "digest"])
        let maximum = CanonicalValue.maximumIntegerMagnitude
        try self.init(
            journal: reader.id("journal", as: JournalID.self), sequence: reader.integer("sequence", in: 0...maximum),
            digest: reader.optionalDigest("digest"),
            cutPosition: reader.optionalInteger("cut_position", in: 0...maximum))
    }

    var canonical: CanonicalValue {
        var fields = FieldBuilder()
        fields.set("journal", .id(journal))
        fields.set("sequence", .integer(sequence))
        fields.setIfPresent("digest", digest.map { .digest($0) })
        fields.setIfPresent("cut_position", cutPosition.map { .integer($0) })
        return fields.object
    }
}

/// What Core signs about one backup.
public struct CoreBackupManifestBody: SignedBody, Hashable {
    public static let messageName = "core_backup_manifest"
    public static let purpose = SigningPurpose(fixed: "lisa-core-backup-manifest-v1")
    /// The format of a backup whose ledger keeps no evidence journal.
    public static let format = "lisa-core-backup-1"
    /// The format of a backup whose ledger keeps an evidence journal, which its manifest names.
    public static let journalFormat = "lisa-core-backup-2"

    public let format: String
    public let dataset: DatasetID
    public let epoch: RecoveryEpoch
    public let headConfirmation: Int64
    /// Core's change-log head at the cut.
    public let position: Int64
    public let epochStart: Int64
    public let compactedThrough: Int64
    public let rosterVersion: Int64
    public let rosterDigest: Digest256
    /// Core's signing-key history at the cut, oldest first; the last key is current.
    public let signingKeys: [KeyValidity]
    /// The configuration the roster publishes: how devices reach Core.
    public let origin: String
    public let tlsPins: [Data]
    public let exportKey: P256PublicKey
    public let schemaVersion: Int64
    public let createdMilliseconds: Int64
    public let applicationVersion: String
    /// The database file's name beside the manifest, its size and its SHA-256 digest.
    public let fileName: String
    public let fileBytes: Int64
    public let fileDigest: Digest256
    /// Every table of the database, by name.
    public let tables: [CoreBackupTable]
    /// Every decided operation's identity, decision and receipt, in position order.
    public let decisions: CoreBackupLineage
    /// Every roster version's epoch, position and digest, in version order.
    public let rosters: CoreBackupLineage
    public let signerKeyID: KeyID
    /// The evidence journal the ledger keeps, with the last entry it recorded publishing there, or nil when it keeps
    /// none; the manifest's format says which.
    public let journal: CoreBackupJournal?

    public init(
        dataset: DatasetID, epoch: RecoveryEpoch, headConfirmation: Int64, position: Int64, epochStart: Int64,
        compactedThrough: Int64, rosterVersion: Int64, rosterDigest: Digest256, signingKeys: [KeyValidity],
        origin: String, tlsPins: [Data], exportKey: P256PublicKey, schemaVersion: Int64, createdMilliseconds: Int64,
        applicationVersion: String, fileName: String, fileBytes: Int64, fileDigest: Digest256,
        tables: [CoreBackupTable], decisions: CoreBackupLineage, rosters: CoreBackupLineage, signerKeyID: KeyID,
        journal: CoreBackupJournal? = nil
    ) throws {
        func refuse(_ detail: String) -> ProtocolError { ProtocolError(.invalidValue, at: Self.messageName, detail) }
        guard headConfirmation >= 0, position >= 0, epochStart >= 0, epochStart <= position, compactedThrough >= 0,
            compactedThrough <= position, rosterVersion >= 1, schemaVersion >= 1, createdMilliseconds >= 0,
            fileBytes > 0, decisions.count >= 0, rosters.count >= 1
        else { throw refuse("a position, version, count or size is out of range") }
        guard (1...16).contains(signingKeys.count),
            zip(signingKeys, signingKeys.dropFirst()).allSatisfy({ earlier, later in
                earlier.until.map { $0 <= later.from } ?? false
            }),
            signingKeys.last?.until == nil, Set(signingKeys.map(\.keyID)).count == signingKeys.count
        else {
            throw refuse("the signing-key history must hold 1–16 distinct keys, ordered, not overlapping, ending open")
        }
        guard !origin.isEmpty, origin.utf8.count <= 2048, (1...4).contains(tlsPins.count),
            tlsPins.allSatisfy({ $0.count == 32 }), Set(tlsPins).count == tlsPins.count
        else { throw refuse("the origin or the TLS pins are malformed") }
        guard !applicationVersion.isEmpty, applicationVersion.utf8.count <= 128 else {
            throw refuse("the application version is malformed")
        }
        guard Self.isFileName(fileName) else { throw refuse("the file name is not a plain backup file name") }
        guard tables.count <= CoreBackup.maximumTables,
            tables.allSatisfy({ CoreBackup.isPlainName($0.name) && $0.rows >= 0 }),
            zip(tables, tables.dropFirst()).allSatisfy({ $0.name.utf8.lexicographicallyPrecedes($1.name.utf8) })
        else { throw refuse("the tables must be plain names, sorted bytewise without repeats") }
        format = journal == nil ? Self.format : Self.journalFormat
        self.dataset = dataset
        self.epoch = epoch
        self.headConfirmation = headConfirmation
        self.position = position
        self.epochStart = epochStart
        self.compactedThrough = compactedThrough
        self.rosterVersion = rosterVersion
        self.rosterDigest = rosterDigest
        self.signingKeys = signingKeys
        self.origin = origin
        self.tlsPins = tlsPins.map { Data($0) }
        self.exportKey = exportKey
        self.schemaVersion = schemaVersion
        self.createdMilliseconds = createdMilliseconds
        self.applicationVersion = applicationVersion
        self.fileName = fileName
        self.fileBytes = fileBytes
        self.fileDigest = fileDigest
        self.tables = tables
        self.decisions = decisions
        self.rosters = rosters
        self.signerKeyID = signerKeyID
        self.journal = journal
    }

    /// A backup database's file name: one path segment of at most 255 bytes, not hidden, ending in `.sqlite`.
    static func isFileName(_ name: String) -> Bool {
        name.utf8.count <= 255 && name.hasSuffix(".sqlite") && name.count > ".sqlite".count && !name.hasPrefix(".")
            && !name.contains("/") && !name.contains("\0") && !name.contains("\\")
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "application_version", "compacted_through", "configuration", "created_ms", "dataset", "decisions",
                "epoch", "epoch_start", "file", "format", "head_confirmation", "key_id", "keys", "position",
                "roster_digest", "roster_version", "rosters", "schema_version", "tables",
            ], optional: ["journal"])
        let format = try reader.string("format", maximumBytes: 64)
        guard format == Self.format || format == Self.journalFormat else {
            throw ProtocolError(
                .unsupportedSchema, at: "\(Self.messageName).format",
                "this version reads \(Self.format) and \(Self.journalFormat) only")
        }
        guard reader.has("journal") == (format == Self.journalFormat) else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.messageName).journal",
                "a \(Self.journalFormat) manifest names the evidence journal, and only such a one")
        }
        var journal: CoreBackupJournal?
        if reader.has("journal") {
            journal = try CoreBackupJournal(canonical: reader.object("journal"), at: "\(Self.messageName).journal")
        }
        let maximum = CanonicalValue.maximumIntegerMagnitude
        let configuration = try FieldReader(
            reader.object("configuration"), at: "\(Self.messageName).configuration",
            required: ["export_key", "origin", "tls_pins"])
        let file = try FieldReader(
            reader.object("file"), at: "\(Self.messageName).file", required: ["bytes", "digest", "name"])
        func lineage(_ key: String) throws -> CoreBackupLineage {
            let lineage = try FieldReader(
                reader.object(key), at: "\(Self.messageName).\(key)", required: ["count", "digest"])
            return CoreBackupLineage(
                count: try lineage.integer("count", in: 0...maximum), digest: try lineage.digest("digest"))
        }
        let keys = try reader.array("keys", maximumCount: 16, allowEmpty: false).map { element in
            let key = try FieldReader(
                element, at: "\(Self.messageName).keys", required: ["from", "key"], optional: ["until"])
            return try KeyValidity(
                key: key.publicKey("key"), from: key.position("from"), until: key.optionalPosition("until"))
        }
        let pins = try configuration.array("tls_pins", maximumCount: 4, allowEmpty: false).map { element in
            guard case .string(let text) = element else {
                throw ProtocolError(.wrongType, at: "\(Self.messageName).configuration.tls_pins", "expected bytes")
            }
            return try CanonicalBase64URL.decode(text, byteCount: 32)
        }
        let tables = try reader.array("tables", maximumCount: CoreBackup.maximumTables).map { element in
            let table = try FieldReader(
                element, at: "\(Self.messageName).tables", required: ["digest", "name", "rows"])
            return CoreBackupTable(
                name: try table.string("name", maximumBytes: 64), rows: try table.integer("rows", in: 0...maximum),
                digest: try table.digest("digest"))
        }
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            headConfirmation: reader.integer("head_confirmation", in: 0...maximum),
            position: reader.integer("position", in: 0...maximum),
            epochStart: reader.integer("epoch_start", in: 0...maximum),
            compactedThrough: reader.integer("compacted_through", in: 0...maximum),
            rosterVersion: reader.integer("roster_version", in: 1...maximum),
            rosterDigest: reader.digest("roster_digest"), signingKeys: keys,
            origin: configuration.string("origin", maximumBytes: 2048), tlsPins: pins,
            exportKey: configuration.publicKey("export_key"),
            schemaVersion: reader.integer("schema_version", in: 1...maximum),
            createdMilliseconds: reader.instant("created_ms"),
            applicationVersion: reader.string("application_version", maximumBytes: 128),
            fileName: file.string("name", maximumBytes: 255), fileBytes: file.integer("bytes", in: 1...maximum),
            fileDigest: file.digest("digest"), tables: tables, decisions: lineage("decisions"),
            rosters: lineage("rosters"), signerKeyID: reader.keyID("key_id"), journal: journal)
    }

    public var canonical: CanonicalValue {
        var fields: [String: CanonicalValue] = [
            "application_version": .string(applicationVersion), "compacted_through": .integer(compactedThrough),
            "configuration": .object([
                "export_key": .key(exportKey), "origin": .string(origin),
                "tls_pins": .array(tlsPins.map { .bytes($0) }),
            ]),
            "created_ms": .integer(createdMilliseconds), "dataset": .id(dataset),
            "decisions": .object(["count": .integer(decisions.count), "digest": .digest(decisions.digest)]),
            "epoch": .id(epoch), "epoch_start": .integer(epochStart),
            "file": .object(["bytes": .integer(fileBytes), "digest": .digest(fileDigest), "name": .string(fileName)]),
            "format": .string(format), "head_confirmation": .integer(headConfirmation), "key_id": .keyID(signerKeyID),
            "keys": .array(
                signingKeys.map { validity in
                    var key = FieldBuilder()
                    key.set("from", .position(validity.from))
                    key.set("key", .key(validity.key))
                    key.setIfPresent("until", validity.until.map { .position($0) })
                    return key.object
                }),
            "position": .integer(position), "roster_digest": .digest(rosterDigest),
            "roster_version": .integer(rosterVersion),
            "rosters": .object(["count": .integer(rosters.count), "digest": .digest(rosters.digest)]),
            "schema_version": .integer(schemaVersion),
            "tables": .array(
                tables.map {
                    .object(["digest": .digest($0.digest), "name": .string($0.name), "rows": .integer($0.rows)])
                }
            ),
        ]
        if let journal { fields["journal"] = journal.canonical }
        return .object(fields)
    }
}

public typealias SignedCoreBackupManifest = SignedMessage<CoreBackupManifestBody>

/// A backup just written: its database file, its manifest file and what the manifest states.
public struct CoreBackupResult: Hashable, Sendable {
    public let database: URL
    public let manifest: URL
    public let body: CoreBackupManifestBody
}

/// A backup that verified: what its manifest states, the anchor that vouched for it and the roster its trust
/// established.
public struct CoreBackupVerification: Hashable, Sendable {
    public let body: CoreBackupManifestBody
    public let anchor: KeyID
    public let activeMembers: Int
    public let revokedMembers: Int
}

/// Writing and verifying Core backups.
public enum CoreBackup {
    /// The schema of the first build that writes Core backups.
    public static let firstSchema = 10
    /// The schema of the first build whose ledger keeps an evidence journal.
    static let firstJournalSchema = 13
    /// The schema versions a Core backup can have: from the first that writes them to the newest this build knows.
    public static var supportedSchemas: ClosedRange<Int> { firstSchema...Migrations.latestVersion }
    /// The suffix of a manifest's file name after its database file's name.
    public static let manifestSuffix = ".manifest.json"
    static let maximumTables = 256
    static let maximumManifestBytes = 1 << 20
    static let manifestLimits = CanonicalJSONLimits(
        maximumBytes: maximumManifestBytes, maximumDepth: 8, maximumStringBytes: 8192, maximumArrayElements: 512,
        maximumObjectFields: 64)
    static let tablePurpose = SigningPurpose(fixed: "lisa-core-backup-table-v1")
    static let decisionsPurpose = SigningPurpose(fixed: "lisa-core-backup-decisions-v1")
    static let rostersPurpose = SigningPurpose(fixed: "lisa-core-backup-rosters-v1")

    // MARK: Writing

    /// Copies the Core database of `storage` into `directory` as one consistent cut and writes its manifest beside it,
    /// signed with `signingKey`, which must be Core's current signing key. The caller holds the data directory's lock,
    /// so no writer changes the database meanwhile; `storage` may be opened for reading only. Both files are staged in
    /// an owner-only directory, synced, and then moved into place, the database first: a manifest is present only
    /// beside a complete database.
    public static func write(
        from storage: LisaStorage, to directory: URL, signingKey: SoftwareP256SigningKey, applicationVersion: String,
        nowMilliseconds now: Int64
    ) throws -> CoreBackupResult {
        // The dataset names the files, and a key that is not Core's current key is refused before anything is copied.
        let dataset = try storage.ledgerRead { session, _ -> DatasetID in
            guard
                let bytes = try session.query("SELECT dataset FROM ledger_identity WHERE singleton = 1").first?[0].blob
            else { throw CoreBackupError.notInitialized }
            let current = try session.query("SELECT key_id FROM ledger_signing_keys WHERE until_position IS NULL")
            guard current.count == 1, current[0][0].text == KeyID(signingKey.publicKey).hex else {
                throw CoreBackupError.signerMismatch
            }
            return try DatasetID(bytes: bytes)
        }
        let manager = FileManager.default
        var isDirectory: ObjCBool = false
        if manager.fileExists(atPath: directory.path, isDirectory: &isDirectory) {
            guard isDirectory.boolValue else { throw CoreBackupError.output("\(directory.path) is not a directory") }
        } else {
            do {
                try manager.createDirectory(
                    at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            } catch {
                throw CoreBackupError.output("\(directory.path) cannot be created: \(error.localizedDescription)")
            }
        }
        let name = "lisa-core-\(dataset.text)-\(now).sqlite"
        let database = directory.appendingPathComponent(name)
        let manifest = directory.appendingPathComponent(name + manifestSuffix)
        guard !manager.fileExists(atPath: database.path), !manager.fileExists(atPath: manifest.path) else {
            throw CoreBackupError.output("\(name) already exists in \(directory.path)")
        }
        let staging = directory.appendingPathComponent(
            ".lisa-core-backup-\(UUID().uuidString.lowercased()).staging", isDirectory: true)
        do {
            try manager.createDirectory(
                at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        } catch {
            throw CoreBackupError.output("a staging directory cannot be created: \(error.localizedDescription)")
        }
        // Whatever happens below, nothing staged outlives this call: on success both files have left the directory.
        defer { try? manager.removeItem(at: staging) }
        let stagedDatabase = staging.appendingPathComponent(name)
        let stagedManifest = staging.appendingPathComponent(name + manifestSuffix)
        guard manager.createFile(atPath: stagedDatabase.path, contents: nil, attributes: [.posixPermissions: 0o600])
        else { throw CoreBackupError.output("the database file cannot be created in \(staging.path)") }
        try storage.copyDatabase(to: stagedDatabase.path)
        // The copy keeps no write-ahead log: a self-contained file that opens for reading without creating any.
        try withDatabase(at: stagedDatabase, readOnly: false) { session in
            let mode = try session.query("PRAGMA journal_mode = DELETE").first?.first?.text
            guard mode == "delete" else {
                throw CoreBackupError.integrity("the copy keeps journal mode \(mode ?? "?")")
            }
            try checkIntegrity(session)
        }
        let cut = try withDatabase(at: stagedDatabase, readOnly: true) { session in try describe(session) }
        guard KeyID(signingKey.publicKey) == cut.currentKeyID else { throw CoreBackupError.signerMismatch }
        try synchronize(stagedDatabase)
        let file = try fileDigest(stagedDatabase)
        let body = try CoreBackupManifestBody(
            dataset: cut.dataset, epoch: cut.epoch, headConfirmation: cut.headConfirmation, position: cut.position,
            epochStart: cut.epochStart, compactedThrough: cut.compactedThrough, rosterVersion: cut.rosterVersion,
            rosterDigest: cut.rosterDigest, signingKeys: cut.signingKeys, origin: cut.origin, tlsPins: cut.tlsPins,
            exportKey: cut.exportKey, schemaVersion: Int64(cut.schemaVersion), createdMilliseconds: now,
            applicationVersion: applicationVersion, fileName: name, fileBytes: file.bytes, fileDigest: file.digest,
            tables: cut.tables, decisions: cut.decisions, rosters: cut.rosters,
            signerKeyID: KeyID(signingKey.publicKey), journal: cut.journal)
        let signed = SignedCoreBackupManifest(
            body: body,
            signature: try signingKey.signNow(
                DomainSeparation.message(purpose: CoreBackupManifestBody.purpose, body: body.canonicalBytes)))
        do {
            try signed.canonicalBytes.write(to: stagedManifest, options: .withoutOverwriting)
            try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: stagedManifest.path)
            try synchronize(stagedManifest)
            try manager.moveItem(at: stagedDatabase, to: database)
            try manager.moveItem(at: stagedManifest, to: manifest)
        } catch {
            throw CoreBackupError.output("the backup cannot be moved into place: \(error.localizedDescription)")
        }
        synchronizeDirectory(directory)
        return CoreBackupResult(database: database, manifest: manifest, body: body)
    }

    // MARK: Verifying

    /// Verifies the backup whose manifest is at `manifest` and whose database file lies beside it: the file's size and
    /// digest, SQLite's integrity check, the schema, every table's rows and digest, the stated identity, positions,
    /// roster and signer history, and the signature by Core's current key in the backup. Then it establishes the
    /// backup's own trust from `anchor`, a Core signing key the owner holds apart from the backup: the anchor must be
    /// the backup's signer, or an earlier key that the backup's signer-continuity statements chain to it. Nothing is
    /// written.
    public static func verify(manifest: URL, anchor: KeyID, limits: ProtocolLimits = .standard) throws
        -> CoreBackupVerification
    {
        let signed = try readManifest(manifest)
        let body = signed.body
        let database = manifest.deletingLastPathComponent().appendingPathComponent(body.fileName)
        guard manifest.lastPathComponent == body.fileName + manifestSuffix else {
            throw CoreBackupError.manifest("its file name does not name the database \(body.fileName)")
        }
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: database.path)
        } catch {
            throw CoreBackupError.file("\(database.path) cannot be read: \(error.localizedDescription)")
        }
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw CoreBackupError.file("\(database.path) is not a regular file")
        }
        guard (attributes[.size] as? NSNumber)?.int64Value == body.fileBytes else {
            throw CoreBackupError.file("its size differs from the manifest's")
        }
        let file = try fileDigest(database)
        guard file.bytes == body.fileBytes, file.digest == body.fileDigest else {
            throw CoreBackupError.file("its SHA-256 digest differs from the manifest's")
        }
        return try withDatabase(at: database, readOnly: true) { session in
            try checkIntegrity(session)
            let cut = try describe(session)
            try compare(cut, with: body)
            guard let current = body.signingKeys.last, current.keyID == body.signerKeyID else {
                throw CoreBackupError.mismatch("the manifest's signer is not Core's current key in the backup")
            }
            do {
                try signed.verify(with: current.key)
            } catch {
                throw CoreBackupError.signature
            }
            guard let anchored = body.signingKeys.firstIndex(where: { $0.keyID == anchor }) else {
                throw CoreBackupError.anchor(
                    "key \(anchor.hex) is not one of the backup's Core signing keys; the backup was signed by "
                        + "\(body.signerKeyID.hex), and a key that replaced that key later cannot vouch for the backup")
            }
            let trust = try establishTrust(
                session, anchor: body.signingKeys[anchored].key, body: body, limits: limits)
            return CoreBackupVerification(
                body: body, anchor: anchor,
                activeMembers: trust.body.members.filter { $0.status == .active }.count,
                revokedMembers: trust.body.members.filter { $0.status == .revoked }.count)
        }
    }

    /// ``verify(manifest:anchor:limits:)`` with the anchor named by its key ID in text: 64 lower-case hexadecimal
    /// digits, as `lisa core status` prints Core's signing key.
    public static func verify(manifest: URL, anchorKeyID text: String, limits: ProtocolLimits = .standard) throws
        -> CoreBackupVerification
    {
        let anchor: KeyID
        do {
            anchor = try KeyID(hex: text)
        } catch {
            throw CoreBackupError.anchor("\"\(text)\" is not a key ID: 64 lower-case hexadecimal digits")
        }
        return try verify(manifest: manifest, anchor: anchor, limits: limits)
    }

    /// The signed manifest at `url`: a regular file of at most 1 MiB in canonical form. Its name is checked against
    /// the database it names by ``verify(manifest:anchor:limits:)``.
    static func readManifest(_ url: URL) throws -> SignedCoreBackupManifest {
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        } catch {
            throw CoreBackupError.manifest("\(url.path) cannot be read: \(error.localizedDescription)")
        }
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw CoreBackupError.manifest("\(url.path) is not a regular file")
        }
        guard let size = (attributes[.size] as? NSNumber)?.intValue, size <= maximumManifestBytes else {
            throw CoreBackupError.manifest("it is larger than \(maximumManifestBytes) bytes")
        }
        do {
            return try SignedCoreBackupManifest(canonicalBytes: try Data(contentsOf: url), limits: manifestLimits)
        } catch let error as ProtocolError {
            throw CoreBackupError.manifest(error.description)
        } catch {
            throw CoreBackupError.manifest(error.localizedDescription)
        }
    }

    /// Establishes the backup's trust from `anchor` through the evaluator devices use, and checks that it is the
    /// roster the manifest names, signed by the manifest's signer.
    static func establishTrust(
        _ session: SQLiteSession, anchor: P256PublicKey, body: CoreBackupManifestBody, limits: ProtocolLimits
    ) throws -> VerifiedTrust {
        do {
            guard
                let rosterBytes = try session.query(
                    "SELECT roster FROM ledger_rosters WHERE version = ?", [.integer(body.rosterVersion)]
                ).first?[0].blob
            else { throw CoreBackupError.mismatch("the roster version the manifest names is missing") }
            let roster = try SignedRoster(canonicalBytes: rosterBytes, limits: limits.controlJSON)
            let statements = try session.query("SELECT statement FROM ledger_continuity ORDER BY ordinal").map {
                row in
                guard let bytes = row[0].blob else { throw CoreBackupError.mismatch("a continuity statement is empty") }
                return try SignerContinuity(canonicalBytes: bytes, limits: limits.controlJSON)
            }
            let start = statements.firstIndex { $0.body.oldKeyID == KeyID(anchor) } ?? statements.count
            let continuity = Array(statements[start...])
            guard continuity.count <= TrustUpdate.maximumContinuity else {
                throw CoreBackupError.anchor(
                    "the anchor lies more than \(TrustUpdate.maximumContinuity) rotations before the backup's signer")
            }
            var head: SignedRecoveryHead?
            if body.headConfirmation > 0 {
                guard
                    let bytes = try session.query(
                        "SELECT head FROM ledger_heads WHERE confirmation = ? ORDER BY ordinal DESC LIMIT 1",
                        [.integer(body.headConfirmation)]
                    ).first?[0].blob
                else { throw CoreBackupError.mismatch("the confirmed recovery head is missing") }
                head = try SignedRecoveryHead(canonicalBytes: bytes, limits: limits.controlJSON)
            }
            let trust = try TrustEvaluator.establish(
                anchor: anchor, dataset: body.dataset,
                update: TrustUpdate(roster: roster, continuity: continuity, recoveryHead: head))
            guard trust.version == body.rosterVersion, trust.digest == body.rosterDigest,
                trust.epoch == body.epoch, trust.body.signerKeyID == body.signerKeyID
            else {
                throw CoreBackupError.mismatch("the established roster is not the one the manifest names")
            }
            return trust
        } catch let error as CoreBackupError {
            throw error
        } catch {
            throw CoreBackupError.trust(String(describing: error))
        }
    }

    // MARK: Describing a cut

    /// What a cut holds, read from the database itself.
    struct Cut {
        var schemaVersion: Int
        var dataset: DatasetID
        var epoch: RecoveryEpoch
        var headConfirmation: Int64
        var position: Int64
        var epochStart: Int64
        var compactedThrough: Int64
        var rosterVersion: Int64
        var rosterDigest: Digest256
        var signingKeys: [KeyValidity]
        var origin: String
        var tlsPins: [Data]
        var exportKey: P256PublicKey
        var tables: [CoreBackupTable]
        var decisions: CoreBackupLineage
        var rosters: CoreBackupLineage
        var journal: CoreBackupJournal?

        var currentKeyID: KeyID? {
            guard let last = signingKeys.last, last.until == nil else { return nil }
            return last.keyID
        }
    }

    static func describe(_ session: SQLiteSession) throws -> Cut {
        let schema = try session.userVersion()
        guard supportedSchemas.contains(schema) else {
            throw CoreBackupError.schema(found: schema, supported: supportedSchemas)
        }
        guard
            let row = try session.query(
                """
                SELECT dataset, epoch, head_confirmation, position, epoch_start, compacted_through, roster_version,
                    origin, tls_pins, export_key
                FROM ledger_identity WHERE singleton = 1
                """
            ).first
        else { throw CoreBackupError.notInitialized }
        guard let dataset = row[0].blob, let epoch = row[1].blob, let confirmation = row[2].integer,
            let position = row[3].integer, let epochStart = row[4].integer, let compacted = row[5].integer,
            let version = row[6].integer, let origin = row[7].text, let pins = row[8].blob, pins.count % 32 == 0,
            let exportKey = row[9].blob
        else { throw CoreBackupError.mismatch("the ledger's identity row is malformed") }
        guard
            let rosterDigest = try session.query(
                "SELECT digest FROM ledger_rosters WHERE version = ?", [.integer(version)]
            ).first?[0].blob
        else { throw CoreBackupError.mismatch("the current roster is missing") }
        let keys = try session.query(
            "SELECT public_key, from_position, until_position FROM ledger_signing_keys ORDER BY ordinal"
        ).map { key -> KeyValidity in
            guard let der = key[0].blob, let from = key[1].integer else {
                throw CoreBackupError.mismatch("a signing key row is malformed")
            }
            return try KeyValidity(
                key: P256PublicKey(spkiDER: der), from: LogPosition(from),
                until: key[2].integer.map { try LogPosition($0) })
        }
        var journal: CoreBackupJournal?
        if schema >= firstJournalSchema { journal = try Self.journal(session) }
        return Cut(
            schemaVersion: schema, dataset: try DatasetID(bytes: dataset), epoch: try RecoveryEpoch(bytes: epoch),
            headConfirmation: confirmation, position: position, epochStart: epochStart, compactedThrough: compacted,
            rosterVersion: version, rosterDigest: try Digest256(bytes: rosterDigest), signingKeys: keys,
            origin: origin,
            tlsPins: stride(from: 0, to: pins.count, by: 32).map {
                Data(pins[pins.startIndex + $0..<pins.startIndex + $0 + 32])
            },
            exportKey: try P256PublicKey(spkiDER: exportKey), tables: try tables(session),
            decisions: try decisions(session, throughPosition: nil), rosters: try rosters(session, throughVersion: nil),
            journal: journal)
    }

    /// The evidence journal the ledger keeps, with the last entry it recorded publishing there, or nil.
    static func journal(_ session: SQLiteSession) throws -> CoreBackupJournal? {
        guard
            let row = try session.query(
                "SELECT journal, sequence, digest, cut FROM ledger_journal WHERE singleton = 1"
            ).first
        else { return nil }
        do {
            guard let journal = row[0].blob, let sequence = row[1].integer else {
                throw CoreBackupError.mismatch("the ledger's journal record is malformed")
            }
            return try CoreBackupJournal(
                journal: JournalID(bytes: journal), sequence: sequence,
                digest: row[2].blob.map { try Digest256(bytes: $0) },
                cutPosition: row[3].blob.map { try CoreJournalCut(recorded: $0).position })
        } catch let error as CoreBackupError {
            throw error
        } catch {
            throw CoreBackupError.mismatch("the ledger's journal record is malformed: \(error)")
        }
    }

    /// Compares a cut read from a backup's file with what its manifest states.
    static func compare(_ cut: Cut, with body: CoreBackupManifestBody) throws {
        let differences: [(Bool, String)] = [
            (Int64(cut.schemaVersion) == body.schemaVersion, "schema version"),
            (cut.dataset == body.dataset, "dataset"), (cut.epoch == body.epoch, "epoch"),
            (cut.headConfirmation == body.headConfirmation, "head confirmation"),
            (cut.position == body.position, "position"), (cut.epochStart == body.epochStart, "epoch start"),
            (cut.compactedThrough == body.compactedThrough, "compacted position"),
            (cut.rosterVersion == body.rosterVersion, "roster version"),
            (cut.rosterDigest == body.rosterDigest, "roster digest"),
            (cut.signingKeys == body.signingKeys, "signing-key history"), (cut.origin == body.origin, "origin"),
            (cut.tlsPins == body.tlsPins, "TLS pins"), (cut.exportKey == body.exportKey, "export key"),
            (cut.tables == body.tables, "tables"), (cut.decisions == body.decisions, "decisions"),
            (cut.rosters == body.rosters, "rosters"), (cut.journal == body.journal, "evidence journal"),
        ]
        if let difference = differences.first(where: { !$0.0 }) {
            throw CoreBackupError.mismatch("the \(difference.1) differs")
        }
    }

    /// Every ordinary table's rows with their column names, as one digest per table, in bytewise order of the tables'
    /// names. Rows are read in primary-key order, and then in rowid order where the table has rowids, so the order is
    /// total. SQLite's own tables are left out.
    static func tables(_ session: SQLiteSession) throws -> [CoreBackupTable] {
        // PRAGMA table_list: schema, name, type, ncol, wr (without rowid), strict.
        let listed = try session.query("PRAGMA main.table_list").compactMap { row -> (String, Bool)? in
            guard row.count >= 5, row[0].text == "main", row[2].text == "table", let name = row[1].text,
                !name.hasPrefix("sqlite_")
            else { return nil }
            guard isPlainName(name) else { throw CoreBackupError.mismatch("a table's name is not a plain identifier") }
            return (name, row[4].integer == 1)
        }.sorted { $0.0.utf8.lexicographicallyPrecedes($1.0.utf8) }
        guard listed.count <= maximumTables else { throw CoreBackupError.mismatch("it has too many tables") }
        return try listed.map { name, withoutRowID in
            let columns = try session.query("PRAGMA table_info(\"\(name)\")")
            let columnNames = try columns.map { column -> String in
                guard column.count > 5, let text = column[1].text, isPlainName(text) else {
                    throw CoreBackupError.mismatch("a column of \(name) is not a plain identifier")
                }
                return text
            }
            let keyed = columns.filter { ($0[5].integer ?? 0) > 0 }.sorted {
                ($0[5].integer ?? 0) < ($1[5].integer ?? 0)
            }
            .compactMap { $0[1].text }
            let order = (keyed.map { "\"\($0)\"" } + (withoutRowID ? [] : ["rowid"])).joined(separator: ", ")
            var stream = Digests.Stream()
            stream.update(Data(tablePurpose.label.utf8) + Data([0]))
            append(.text(name), to: &stream)
            append(.integer(Int64(columnNames.count)), to: &stream)
            for column in columnNames { append(.text(column), to: &stream) }
            var rows: Int64 = 0
            try session.forEachRow(
                "SELECT \(columnNames.map { "\"\($0)\"" }.joined(separator: ", ")) FROM \"\(name)\" ORDER BY \(order)"
            ) { row in
                rows += 1
                for value in row { append(value, to: &stream) }
            }
            return CoreBackupTable(name: name, rows: rows, digest: try Digest256(bytes: stream.finalize()))
        }
    }

    /// The decided operations' identities, decisions and receipts, in position order, through `throughPosition` when
    /// given. Nothing a later change can touch is included, so an extension of the same history shares the value.
    static func decisions(_ session: SQLiteSession, throughPosition: Int64?) throws -> CoreBackupLineage {
        try lineage(
            session, purpose: decisionsPurpose,
            sql: """
                SELECT operation_id, digest, epoch, position, outcome, receipt FROM ledger_operations
                WHERE state = 'decided' AND position <= ? ORDER BY position, operation_id
                """, bound: throughPosition)
    }

    /// Every roster version's epoch, position and digest in version order, through `throughVersion` when given.
    static func rosters(_ session: SQLiteSession, throughVersion: Int64?) throws -> CoreBackupLineage {
        try lineage(
            session, purpose: rostersPurpose,
            sql: "SELECT version, epoch, position, digest FROM ledger_rosters WHERE version <= ? ORDER BY version",
            bound: throughVersion)
    }

    private static func lineage(_ session: SQLiteSession, purpose: SigningPurpose, sql: String, bound: Int64?) throws
        -> CoreBackupLineage
    {
        var stream = Digests.Stream()
        stream.update(Data(purpose.label.utf8) + Data([0]))
        var count: Int64 = 0
        try session.forEachRow(sql, [.integer(bound ?? Int64.max)]) { row in
            count += 1
            for value in row { append(value, to: &stream) }
        }
        return CoreBackupLineage(count: count, digest: try Digest256(bytes: stream.finalize()))
    }

    /// Adds one value, tagged with its type and, for text and blobs, preceded by its length, so the encoding of a
    /// sequence of values is unambiguous.
    static func append(_ value: SQLiteValue, to stream: inout Digests.Stream) {
        func bigEndian(_ number: UInt64) -> Data {
            Data((0..<8).reversed().map { UInt8(truncatingIfNeeded: number >> ($0 * 8)) })
        }
        switch value {
        case .null: stream.update(Data([0]))
        case .integer(let number): stream.update(Data([1]) + bigEndian(UInt64(bitPattern: number)))
        case .real(let number): stream.update(Data([2]) + bigEndian(number.bitPattern))
        case .text(let text):
            let bytes = Data(text.utf8)
            stream.update(Data([3]) + bigEndian(UInt64(bytes.count)))
            stream.update(bytes)
        case .blob(let bytes):
            stream.update(Data([4]) + bigEndian(UInt64(bytes.count)))
            stream.update(bytes)
        }
    }

    /// A plain SQL identifier: lower-case ASCII letters, digits and underscores, 1–64 bytes.
    static func isPlainName(_ name: String) -> Bool {
        !name.isEmpty && name.utf8.count <= 64
            && name.utf8.allSatisfy { ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x5F }
    }

    // MARK: Files

    /// Opens the database at `url` on its own connection for `body`. A read-only connection is also query-only and
    /// does not trust the schema.
    static func withDatabase<Value>(at url: URL, readOnly: Bool, _ body: (SQLiteSession) throws -> Value) throws
        -> Value
    {
        let database: SQLiteDatabase
        do {
            database = try SQLiteDatabase(path: url.path, readOnly: readOnly, create: false)
        } catch {
            throw CoreBackupError.file("\(url.path) cannot be opened: \(error)")
        }
        return try database.perform { session in
            try session.execute("PRAGMA trusted_schema = OFF")
            if readOnly { try session.execute("PRAGMA query_only = ON") }
            return try body(session)
        }
    }

    static func checkIntegrity(_ session: SQLiteSession) throws {
        let result = try session.query("PRAGMA integrity_check").first?.first?.text
        guard result == "ok" else { throw CoreBackupError.integrity(result ?? "no result") }
    }

    /// The size and SHA-256 digest of the file at `url`, read in parts.
    static func fileDigest(_ url: URL) throws -> (bytes: Int64, digest: Digest256) {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw CoreBackupError.file("\(url.path) cannot be read: \(error.localizedDescription)")
        }
        defer { try? handle.close() }
        var stream = Digests.Stream()
        var bytes: Int64 = 0
        while true {
            let part = try handle.read(upToCount: 1 << 20) ?? Data()
            if part.isEmpty { break }
            bytes += Int64(part.count)
            stream.update(part)
        }
        return (bytes, try Digest256(bytes: stream.finalize()))
    }

    static func synchronize(_ file: URL) throws {
        let handle = try FileHandle(forUpdating: file)
        defer { try? handle.close() }
        try handle.synchronize()
    }

    static func synchronizeDirectory(_ directory: URL) {
        guard let handle = try? FileHandle(forReadingFrom: directory) else { return }
        try? handle.synchronize()
        try? handle.close()
    }
}
