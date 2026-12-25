// The fence of one copy of Core's dataset (R2 plan §6): "Require enforced local restart fence under lock with a signed
// final journal position and tail where possible ... Bind proof to specific copy, fresh challenge, target key verified
// independently, restore ID and cut." A restored Core draws a request for each copy in the owner's inventory; the
// owner carries it to the copy as `lisa-fence:1:` owner text; the copy records the fence in its own ledger, so that no
// host opens it as a writer again, writes its tail as a signed Core backup of the fenced database, and signs a
// statement that binds the request to the tail. The restored Core verifies the tail from the first signing key of its
// own history, which the request names and every copy of that history holds, compares the tail's signing-key history
// with its own, and verifies the statement with the tail's signer. Nothing here is sent to a device.

import Foundation
import LisaCrypto
import LisaSyncProtocol

/// The kind of a copy's identifier.
public enum CopyKind: SyncIdentifierKind {
    public static let name = "copy"
}

/// Names one copy of Core's dataset in a restore's inventory.
public typealias CopyID = SyncID<CopyKind>

/// The owner's request to fence one copy of Core's dataset, as the restored Core draws it: the `lisa-fence:1:` owner
/// text, in the form and with the checksum of every Lisa owner text. It names the restore, the copy and its fresh
/// challenge, the cut the restore installed, and the first signing key of the restored history, from which the copy's
/// tail must verify. Owner custody authenticates it; the statement it yields is verified apart from it.
public struct CoreFenceRequest: Hashable, Sendable {
    public static let family = "lisa-fence"
    public static let version = 1
    static let location = "lisa-fence"

    public let dataset: DatasetID
    public let restore: RestoreID
    public let copy: CopyID
    /// The owner's name for the copy: 1–64 bytes on one line.
    public let name: String
    /// The fresh 32-byte challenge the copy's statement must answer.
    public let challenge: Data
    /// The cut the restore installed: the backup's epoch, change-log head and manifest digest.
    public let sourceEpoch: RecoveryEpoch
    public let sourcePosition: Int64
    public let manifestDigest: Digest256
    /// The first signing key of the restored history. Every copy of that history holds it, however often the key was
    /// replaced since, so the copy's tail verifies from it through the copy's own signer-continuity statements.
    public let anchorKeyID: KeyID

    public init(
        dataset: DatasetID, restore: RestoreID, copy: CopyID, name: String, challenge: Data,
        sourceEpoch: RecoveryEpoch, sourcePosition: Int64, manifestDigest: Digest256, anchorKeyID: KeyID
    ) throws {
        guard Self.isName(name) else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.location).name",
                "a copy's name is 1–64 bytes without control characters or line breaks")
        }
        guard challenge.count == 32 else {
            throw ProtocolError(.invalidValue, at: "\(Self.location).challenge", "the challenge is 32 bytes")
        }
        guard sourcePosition >= 0 else {
            throw ProtocolError(.invalidValue, at: "\(Self.location).source_position", "a position is not negative")
        }
        self.dataset = dataset
        self.restore = restore
        self.copy = copy
        self.name = name
        self.challenge = Data(challenge)
        self.sourceEpoch = sourceEpoch
        self.sourcePosition = sourcePosition
        self.manifestDigest = manifestDigest
        self.anchorKeyID = anchorKeyID
    }

    /// Reads a request from its owner text, checking the form, the checksum and every field before anything acts on
    /// it.
    public init(ownerText text: String, limits: ProtocolLimits = .standard) throws {
        let value = try OwnerTextValidation.decodeObject(
            text, family: Self.family, version: Self.version, limits: limits)
        let reader = try FieldReader(
            value, at: Self.location,
            required: [
                "anchor_key_id", "challenge", "copy", "dataset", "manifest_digest", "name", "restore", "source_epoch",
                "source_position", "v",
            ])
        guard try reader.integer("v", in: 0...1000) == Int64(Self.version) else {
            throw ProtocolError(
                .unsupportedProtocol, at: "\(Self.location).v", "the object version does not match the prefix")
        }
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), restore: reader.id("restore", as: RestoreID.self),
            copy: reader.id("copy", as: CopyID.self), name: reader.string("name", maximumBytes: 64),
            challenge: reader.bytes("challenge", count: 32),
            sourceEpoch: reader.id("source_epoch", as: RecoveryEpoch.self),
            sourcePosition: reader.integer("source_position", in: 0...CanonicalValue.maximumIntegerMagnitude),
            manifestDigest: reader.digest("manifest_digest"), anchorKeyID: reader.keyID("anchor_key_id"))
    }

    /// The request as owner text.
    public var ownerText: String {
        OwnerTextValidation.encode(
            .object([
                "anchor_key_id": .keyID(anchorKeyID), "challenge": .bytes(challenge), "copy": .id(copy),
                "dataset": .id(dataset), "manifest_digest": .digest(manifestDigest), "name": .string(name),
                "restore": .id(restore), "source_epoch": .id(sourceEpoch), "source_position": .integer(sourcePosition),
                "v": .integer(Int64(Self.version)),
            ]), family: Self.family, version: Self.version)
    }

    /// Whether `name` can name a copy: 1–64 bytes of UTF-8 without control characters or line breaks.
    public static func isName(_ name: String) -> Bool {
        (1...64).contains(name.utf8.count) && CoreLedger.keepsToOneLine(name)
    }
}

/// What a fenced copy signs: the request it answered, its own final position, and the digest of its tail's manifest.
/// The copy signs it with its current signing key, the key that signed the tail.
public struct CoreFenceStatementBody: SignedBody, Hashable {
    public static let messageName = "core_fence_statement"
    public static let purpose = SigningPurpose(fixed: "lisa-core-fence-statement-v1")
    /// The one format this build writes and reads.
    public static let format = "lisa-core-fence-1"

    public let format: String
    public let dataset: DatasetID
    public let restore: RestoreID
    public let copy: CopyID
    public let challenge: Data
    /// The restore's cut, as the request named it.
    public let sourceEpoch: RecoveryEpoch
    public let sourcePosition: Int64
    public let manifestDigest: Digest256
    /// The restored Core's key the request named.
    public let anchorKeyID: KeyID
    /// The fenced copy's own epoch, change-log head and roster version when it was fenced: its final position.
    public let epoch: RecoveryEpoch
    public let position: Int64
    public let rosterVersion: Int64
    /// The digest of the tail's manifest (``CoreBackupManifestBody/digest``).
    public let tailDigest: Digest256
    public let fencedMilliseconds: Int64
    /// The copy's current signing key, which signed the tail and signs this statement.
    public let signerKeyID: KeyID

    /// The statement of `fence`, whose tail's manifest has the digest `tailDigest`.
    public init(fence: CoreCopyFence, tailDigest: Digest256) throws {
        let request = fence.request
        try self.init(
            dataset: request.dataset, restore: request.restore, copy: request.copy, challenge: request.challenge,
            sourceEpoch: request.sourceEpoch, sourcePosition: request.sourcePosition,
            manifestDigest: request.manifestDigest, anchorKeyID: request.anchorKeyID, epoch: fence.epoch,
            position: fence.position, rosterVersion: fence.rosterVersion, tailDigest: tailDigest,
            fencedMilliseconds: fence.fencedMilliseconds, signerKeyID: fence.signerKeyID)
    }

    init(
        dataset: DatasetID, restore: RestoreID, copy: CopyID, challenge: Data, sourceEpoch: RecoveryEpoch,
        sourcePosition: Int64, manifestDigest: Digest256, anchorKeyID: KeyID, epoch: RecoveryEpoch, position: Int64,
        rosterVersion: Int64, tailDigest: Digest256, fencedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        func refuse(_ detail: String) -> ProtocolError { ProtocolError(.invalidValue, at: Self.messageName, detail) }
        guard challenge.count == 32 else { throw refuse("the challenge is 32 bytes") }
        guard sourcePosition >= 0, position >= 0, rosterVersion >= 1, fencedMilliseconds >= 0 else {
            throw refuse("a position, version or time is out of range")
        }
        format = Self.format
        self.dataset = dataset
        self.restore = restore
        self.copy = copy
        self.challenge = Data(challenge)
        self.sourceEpoch = sourceEpoch
        self.sourcePosition = sourcePosition
        self.manifestDigest = manifestDigest
        self.anchorKeyID = anchorKeyID
        self.epoch = epoch
        self.position = position
        self.rosterVersion = rosterVersion
        self.tailDigest = tailDigest
        self.fencedMilliseconds = fencedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "anchor_key_id", "challenge", "copy", "dataset", "epoch", "fenced_ms", "format", "key_id",
                "manifest_digest", "position", "restore", "roster_version", "source_epoch", "source_position",
                "tail_digest",
            ])
        guard try reader.string("format", maximumBytes: 64) == Self.format else {
            throw ProtocolError(
                .unsupportedSchema, at: "\(Self.messageName).format", "this version reads \(Self.format) only")
        }
        let maximum = CanonicalValue.maximumIntegerMagnitude
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self), restore: reader.id("restore", as: RestoreID.self),
            copy: reader.id("copy", as: CopyID.self), challenge: reader.bytes("challenge", count: 32),
            sourceEpoch: reader.id("source_epoch", as: RecoveryEpoch.self),
            sourcePosition: reader.integer("source_position", in: 0...maximum),
            manifestDigest: reader.digest("manifest_digest"), anchorKeyID: reader.keyID("anchor_key_id"),
            epoch: reader.id("epoch", as: RecoveryEpoch.self), position: reader.integer("position", in: 0...maximum),
            rosterVersion: reader.integer("roster_version", in: 1...maximum), tailDigest: reader.digest("tail_digest"),
            fencedMilliseconds: reader.instant("fenced_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "anchor_key_id": .keyID(anchorKeyID), "challenge": .bytes(challenge), "copy": .id(copy),
            "dataset": .id(dataset), "epoch": .id(epoch), "fenced_ms": .integer(fencedMilliseconds),
            "format": .string(format), "key_id": .keyID(signerKeyID), "manifest_digest": .digest(manifestDigest),
            "position": .integer(position), "restore": .id(restore), "roster_version": .integer(rosterVersion),
            "source_epoch": .id(sourceEpoch), "source_position": .integer(sourcePosition),
            "tail_digest": .digest(tailDigest),
        ])
    }

    /// The digest a restored Core records of a statement it imported: SHA-256 over the domain-separated canonical
    /// body.
    public var digest: Digest256 { Digest256.of(canonicalBytes, purpose: Self.digestPurpose) }

    static let digestPurpose = SigningPurpose(fixed: "lisa-core-fence-statement-digest-v1")
}

public typealias SignedCoreFenceStatement = SignedMessage<CoreFenceStatementBody>

/// Writing and reading fence statements.
public enum CoreFence {
    /// The suffix of a statement's file name after its tail database's name.
    public static let statementSuffix = ".fence.json"
    static let maximumStatementBytes = 16 * 1024
    static let statementLimits = CanonicalJSONLimits(
        maximumBytes: maximumStatementBytes, maximumDepth: 4, maximumStringBytes: 256, maximumArrayElements: 8,
        maximumObjectFields: 32)

    /// Signs `body` with `signingKey`, which must be the key the body names and the key that signed `tail`, and
    /// writes the statement beside the tail's database as an owner-only file that did not exist, synced with its
    /// directory.
    ///
    /// - Throws: ``CoreBackupError/signerMismatch`` when the key is not the statement's or the tail's signer, and
    ///   ``CoreBackupError/output(_:)`` when the statement does not name the tail or cannot be written.
    @discardableResult
    public static func writeStatement(
        _ body: CoreFenceStatementBody, signingKey: SoftwareP256SigningKey, beside tail: CoreBackupResult
    ) throws -> URL {
        guard KeyID(signingKey.publicKey) == body.signerKeyID, tail.body.signerKeyID == body.signerKeyID else {
            throw CoreBackupError.signerMismatch
        }
        guard body.tailDigest == tail.body.digest, body.dataset == tail.body.dataset,
            body.position == tail.body.position
        else { throw CoreBackupError.output("the fence statement does not name the tail it is written beside") }
        let signed = SignedCoreFenceStatement(
            body: body,
            signature: try signingKey.signNow(
                DomainSeparation.message(purpose: CoreFenceStatementBody.purpose, body: body.canonicalBytes)))
        let url = statementURL(forTail: tail.database)
        do {
            try signed.canonicalBytes.write(to: url, options: .withoutOverwriting)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            try CoreBackup.synchronize(url)
        } catch {
            throw CoreBackupError.output("the fence statement cannot be written: \(error.localizedDescription)")
        }
        CoreBackup.synchronizeDirectory(url.deletingLastPathComponent())
        return url
    }

    /// Where the statement of the tail whose database is at `database` lies: beside it, named after it.
    public static func statementURL(forTail database: URL) -> URL {
        database.deletingLastPathComponent().appendingPathComponent(database.lastPathComponent + statementSuffix)
    }

    /// The signed statement at `url`, read but not verified: a regular file of at most 16 KiB in canonical form whose
    /// name is its tail database's name and ``statementSuffix``, and the manifest of that tail, which lies beside it.
    ///
    /// - Throws: ``CoreBackupError/manifest(_:)`` when the file cannot be read or is not a statement.
    public static func readStatement(at url: URL) throws -> (statement: SignedCoreFenceStatement, manifest: URL) {
        let name = url.lastPathComponent
        let database = String(name.dropLast(statementSuffix.count))
        guard name.hasSuffix(statementSuffix), CoreBackupManifestBody.isFileName(database) else {
            throw CoreBackupError.manifest(
                "a fence statement's file name is its tail database's name followed by \(statementSuffix)")
        }
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        } catch {
            throw CoreBackupError.manifest("\(url.path) cannot be read: \(error.localizedDescription)")
        }
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw CoreBackupError.manifest("\(url.path) is not a regular file")
        }
        guard let size = (attributes[.size] as? NSNumber)?.intValue, size <= maximumStatementBytes else {
            throw CoreBackupError.manifest("the fence statement is larger than \(maximumStatementBytes) bytes")
        }
        let signed: SignedCoreFenceStatement
        do {
            signed = try SignedCoreFenceStatement(canonicalBytes: try Data(contentsOf: url), limits: statementLimits)
        } catch let error as ProtocolError {
            throw CoreBackupError.manifest("the fence statement cannot be read: \(error.description)")
        } catch {
            throw CoreBackupError.manifest("the fence statement cannot be read: \(error.localizedDescription)")
        }
        return (
            signed, url.deletingLastPathComponent().appendingPathComponent(database + CoreBackup.manifestSuffix)
        )
    }
}
