// Core's evidence journal (R2 plan §6): "Maintain non-rewinding off-volume evidence of trust transitions, revocations,
// deletion guards, writer fences and submission history separately from ordinary backups. Record its last verified
// cut and unknown tail." Core appends signed entries, chained by digest, to a directory on another volume. Each entry
// is published under its sequence number by a hard link, which fails when the name exists, so neither a crash nor a
// second writer can replace one. An entry records facts as Core committed them, identifiers and digests only, never
// content, and the ledger's cut through which the journal holds every fact it records: the last entry's cut is the
// journal's last verified cut, and whatever Core committed after it is its unknown tail. The journal is evidence and
// never authority: it releases nothing. LedgerJournal.swift derives the facts from the ledger and appends them.

import Foundation
import LisaCrypto
import LisaSyncProtocol

#if canImport(Glibc)
    import Glibc
#elseif canImport(Darwin)
    import Darwin
#endif

/// The kind of an evidence journal's identifier.
public enum JournalKind: SyncIdentifierKind {
    public static let name = "journal"
}

/// Names one evidence journal.
public typealias JournalID = SyncID<JournalKind>

/// Why an evidence journal could not be read, verified or appended to.
public enum CoreJournalError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The directory cannot hold a journal, or cannot be read as one.
    case directory(String)
    /// The entry with this sequence cannot be read, or is not a journal entry.
    case entry(sequence: Int64, String)
    /// The entries do not form one journal of the dataset, or an entry's signature does not verify.
    case broken(String)
    /// Another writer published an entry under this sequence first.
    case taken(sequence: Int64)
    /// The journal and the ledger's record of it disagree.
    case mismatch(String)
    /// An entry could not be written.
    case write(String)

    public var description: String {
        switch self {
        case .directory(let detail): "the evidence journal's directory cannot be used: \(detail)"
        case .entry(let sequence, let detail): "journal entry \(sequence) cannot be used: \(detail)"
        case .broken(let detail): "the evidence journal does not verify: \(detail)"
        case .taken(let sequence): "another writer published journal entry \(sequence) first"
        case .mismatch(let detail): "the evidence journal is not the one this ledger keeps: \(detail)"
        case .write(let detail): "the evidence journal cannot be appended to: \(detail)"
        }
    }
}

// MARK: - Cuts

/// The ledger's cut that an entry carries: the epoch, the change-log head and the roster version, and monotone markers
/// over tables the ledger only appends to. A journal holds every fact the ledger committed after the journal began and
/// through the cut of its last entry.
public struct CoreJournalCut: Hashable, Sendable {
    public let epoch: RecoveryEpoch
    /// Core's change-log head.
    public let position: Int64
    public let rosterVersion: Int64
    /// How many signing keys Core's history holds.
    public let keys: Int64
    /// How many epochs the ledger records, the genesis epoch included.
    public let epochs: Int64
    /// The ordinal of the newest recovery head the ledger stores, or 0 when it stores none.
    public let heads: Int64
    /// The ordinal of the newest fence this copy's ledger records, or 0 when it records none.
    public let fences: Int64
    /// How many restores the ledger records.
    public let restores: Int64

    public init(
        epoch: RecoveryEpoch, position: Int64, rosterVersion: Int64, keys: Int64, epochs: Int64, heads: Int64,
        fences: Int64, restores: Int64
    ) throws {
        let maximum = CanonicalValue.maximumIntegerMagnitude
        guard (0...maximum).contains(position), (1...maximum).contains(rosterVersion), (1...maximum).contains(keys),
            (1...maximum).contains(epochs), (0...maximum).contains(heads), (0...maximum).contains(fences),
            (0...maximum).contains(restores)
        else {
            throw ProtocolError(
                .invalidValue, at: "core_journal_cut", "a position, version, count or ordinal is out of range")
        }
        self.epoch = epoch
        self.position = position
        self.rosterVersion = rosterVersion
        self.keys = keys
        self.epochs = epochs
        self.heads = heads
        self.fences = fences
        self.restores = restores
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        let reader = try FieldReader(
            value, at: path,
            required: ["epoch", "epochs", "fences", "heads", "keys", "position", "restores", "roster_version"])
        let maximum = CanonicalValue.maximumIntegerMagnitude
        try self.init(
            epoch: reader.id("epoch", as: RecoveryEpoch.self), position: reader.integer("position", in: 0...maximum),
            rosterVersion: reader.integer("roster_version", in: 1...maximum),
            keys: reader.integer("keys", in: 1...maximum), epochs: reader.integer("epochs", in: 1...maximum),
            heads: reader.integer("heads", in: 0...maximum), fences: reader.integer("fences", in: 0...maximum),
            restores: reader.integer("restores", in: 0...maximum))
    }

    var canonical: CanonicalValue {
        .object([
            "epoch": .id(epoch), "epochs": .integer(epochs), "fences": .integer(fences), "heads": .integer(heads),
            "keys": .integer(keys), "position": .integer(position), "restores": .integer(restores),
            "roster_version": .integer(rosterVersion),
        ])
    }

    /// The cut's canonical bytes, as the ledger records the cut of its last entry.
    var canonicalBytes: Data { CanonicalJSON.encode(canonical) }

    /// The cut the ledger recorded as `bytes`.
    init(recorded bytes: Data) throws {
        try self.init(
            canonical: CanonicalJSON.decode(bytes, limits: CanonicalJSONLimits(maximumBytes: 1024)),
            at: "core_journal_cut")
        guard canonicalBytes == bytes else {
            throw ProtocolError(.invalidValue, at: "core_journal_cut", "the bytes are not the cut's canonical form")
        }
    }
}

// MARK: - Events

/// A journal this ledger wrote before, as the first entry of the journal that replaced it names it.
public struct CoreJournalReference: Hashable, Sendable {
    public let journal: JournalID
    /// The last entry this ledger wrote there, 0 when it published none.
    public let sequence: Int64
    /// That entry's digest, absent exactly when the sequence is 0.
    public let digest: Digest256?

    public init(journal: JournalID, sequence: Int64, digest: Digest256?) throws {
        guard (0...CanonicalValue.maximumIntegerMagnitude).contains(sequence), (sequence == 0) == (digest == nil) else {
            throw ProtocolError(
                .invalidValue, at: "core_journal_reference", "a sequence above 0 has a digest, and only such a one")
        }
        self.journal = journal
        self.sequence = sequence
        self.digest = digest
    }
}

/// What the first entry of a journal records: Core's signing-key history with the continuity statements that chain it,
/// so the journal verifies from an earlier key, and the journal it replaces, if any.
public struct CoreJournalStart: Hashable, Sendable {
    /// Core's signing-key history when the journal began, oldest first; the last key is current.
    public let keys: [KeyValidity]
    /// The continuity statements of the history: the statement at index i introduces key i + 1.
    public let continuity: [SignerContinuity]
    /// The journal this ledger kept before, when the owner replaced it.
    public let replaces: CoreJournalReference?

    public init(keys: [KeyValidity], continuity: [SignerContinuity], replaces: CoreJournalReference?) throws {
        func refuse(_ detail: String) -> ProtocolError {
            ProtocolError(.invalidValue, at: "core_journal_start", detail)
        }
        guard (1...CoreJournal.maximumKeys).contains(keys.count), keys.last?.until == nil,
            Set(keys.map(\.keyID)).count == keys.count,
            zip(keys, keys.dropFirst()).allSatisfy({ earlier, later in earlier.until == later.from })
        else { throw refuse("the signing-key history must hold 1–16 distinct keys, each ending where the next begins") }
        guard continuity.count == keys.count - 1,
            continuity.indices.allSatisfy({ index in
                let statement = continuity[index].body
                return statement.oldKeyID == keys[index].keyID && statement.newKey == keys[index + 1].key
                    && statement.effectivePosition == keys[index + 1].from
            })
        else { throw refuse("each key after the first needs the continuity statement that introduced it") }
        self.keys = keys
        self.continuity = continuity
        self.replaces = replaces
    }
}

/// A delivery attempt about to be submitted, as the journal witnesses it: identifiers and a digest, never content.
public struct CoreJournalSubmission: Hashable, Sendable {
    /// The delivery's identifier.
    public let delivery: EntityReference
    /// The digest of the delivery's payload key (``CoreJournal/payloadDigest(_:)``).
    public let payloadDigest: Digest256
    /// The delivery's channel: 1–32 ASCII letters, digits or underscores.
    public let channel: String
    /// The attempt's number, from 1.
    public let attempt: Int64

    public init(delivery: EntityReference, payloadDigest: Digest256, channel: String, attempt: Int64) throws {
        guard (1...32).contains(channel.utf8.count),
            channel.utf8.allSatisfy({
                ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x5F
            })
        else {
            throw ProtocolError(
                .invalidValue, at: "core_journal_submission.channel", "a channel is 1–32 ASCII letters, digits or _")
        }
        guard (1...CanonicalValue.maximumIntegerMagnitude).contains(attempt) else {
            throw ProtocolError(.invalidValue, at: "core_journal_submission.attempt", "an attempt is numbered from 1")
        }
        self.delivery = delivery
        self.payloadDigest = payloadDigest
        self.channel = channel
        self.attempt = attempt
    }
}

/// One fact an entry records.
public enum CoreJournalEvent: Hashable, Sendable {
    /// The journal began (first entry only).
    case start(CoreJournalStart)
    /// A writer incarnation of Core started, after its predecessor, which used sequences through the one named.
    case writer(
        origin: InstallationID, incarnation: IncarnationID, predecessor: IncarnationID?,
        predecessorLastSequence: Int64?)
    /// A roster version was signed and stored.
    case roster(version: Int64, epoch: RecoveryEpoch, position: Int64, digest: Digest256)
    /// An installation was revoked in a roster version, from a position.
    case revocation(installation: InstallationID, position: Int64, rosterVersion: Int64)
    /// Core's signing key was replaced: the continuity statement that introduced the new key.
    case signer(SignerContinuity)
    /// A recovery head was stored: its ordinal, confirmation and the digest of its signed bytes
    /// (``CoreJournal/headDigest(_:)``).
    case head(ordinal: Int64, confirmation: Int64, digest: Digest256)
    /// An epoch was recorded: its ordinal, confirmation and first position.
    case epoch(ordinal: Int64, epoch: RecoveryEpoch, confirmation: Int64, startPosition: Int64)
    /// A deletion committed its tombstone: the deletion guard.
    case deletion(
        type: SyncEntityType, entity: EntityReference, operation: OperationID, digest: Digest256, position: Int64)
    /// This copy was fenced for the review of a restore made elsewhere.
    case fence(restore: RestoreID, copy: CopyID, position: Int64)
    /// A restore installed a backup into this ledger, which it holds for review.
    case restore(
        restore: RestoreID, manifestDigest: Digest256, sourceEpoch: RecoveryEpoch, sourcePosition: Int64,
        reservedEpoch: RecoveryEpoch)
    /// A delivery attempt was about to be submitted.
    case submission(CoreJournalSubmission)
    /// Core's signing key was re-anchored after its private part was lost: the run that re-anchored it, the lost key,
    /// the new key and the position where the lost key's validity ends and the new key's begins. No continuity
    /// statement introduces the new key, and a reader admits none from this event: an entry the new key signed
    /// verifies only from a signing-key history that holds the new key.
    case reanchor(run: RestoreID, lostKeyID: KeyID, newKey: P256PublicKey, effectivePosition: Int64)

    /// The event's kind as entries name it.
    public var kind: String {
        switch self {
        case .start: "start"
        case .writer: "writer"
        case .roster: "roster"
        case .revocation: "revocation"
        case .signer: "signer"
        case .head: "head"
        case .epoch: "epoch"
        case .deletion: "deletion"
        case .fence: "fence"
        case .restore: "restore"
        case .submission: "submission"
        case .reanchor: "reanchor"
        }
    }

    var isStart: Bool {
        if case .start = self { return true }
        return false
    }

    var canonical: CanonicalValue {
        var fields = FieldBuilder()
        fields.set("kind", .string(kind))
        switch self {
        case .start(let start):
            fields.set(
                "keys",
                .array(
                    start.keys.map { validity in
                        var key = FieldBuilder()
                        key.set("from", .position(validity.from))
                        key.set("key", .key(validity.key))
                        key.setIfPresent("until", validity.until.map { .position($0) })
                        return key.object
                    }))
            fields.set("continuity", .array(start.continuity.map(\.canonical)))
            fields.setIfPresent(
                "replaces",
                start.replaces.map { replaced in
                    var reference = FieldBuilder()
                    reference.set("journal", .id(replaced.journal))
                    reference.set("sequence", .integer(replaced.sequence))
                    reference.setIfPresent("digest", replaced.digest.map { .digest($0) })
                    return reference.object
                })
        case .writer(let origin, let incarnation, let predecessor, let last):
            fields.set("origin", .id(origin))
            fields.set("incarnation", .id(incarnation))
            fields.setIfPresent("predecessor", predecessor.map { .id($0) })
            fields.setIfPresent("predecessor_last_sequence", last.map { .integer($0) })
        case .roster(let version, let epoch, let position, let digest):
            fields.set("version", .integer(version))
            fields.set("epoch", .id(epoch))
            fields.set("position", .integer(position))
            fields.set("digest", .digest(digest))
        case .revocation(let installation, let position, let version):
            fields.set("installation", .id(installation))
            fields.set("position", .integer(position))
            fields.set("roster_version", .integer(version))
        case .signer(let statement):
            fields.set("statement", statement.canonical)
        case .head(let ordinal, let confirmation, let digest):
            fields.set("ordinal", .integer(ordinal))
            fields.set("confirmation", .integer(confirmation))
            fields.set("digest", .digest(digest))
        case .epoch(let ordinal, let epoch, let confirmation, let start):
            fields.set("ordinal", .integer(ordinal))
            fields.set("epoch", .id(epoch))
            fields.set("confirmation", .integer(confirmation))
            fields.set("start_position", .integer(start))
        case .deletion(let type, let entity, let operation, let digest, let position):
            fields.set("entity_type", .string(type.rawValue))
            fields.set("entity_id", .string(entity.rawValue))
            fields.set("operation", .id(operation))
            fields.set("digest", .digest(digest))
            fields.set("position", .integer(position))
        case .fence(let restore, let copy, let position):
            fields.set("restore", .id(restore))
            fields.set("copy", .id(copy))
            fields.set("position", .integer(position))
        case .restore(let restore, let manifest, let sourceEpoch, let sourcePosition, let reserved):
            fields.set("restore", .id(restore))
            fields.set("manifest_digest", .digest(manifest))
            fields.set("source_epoch", .id(sourceEpoch))
            fields.set("source_position", .integer(sourcePosition))
            fields.set("reserved_epoch", .id(reserved))
        case .submission(let submission):
            fields.set("delivery", .string(submission.delivery.rawValue))
            fields.set("payload_digest", .digest(submission.payloadDigest))
            fields.set("channel", .string(submission.channel))
            fields.set("attempt", .integer(submission.attempt))
        case .reanchor(let run, let lost, let key, let position):
            fields.set("run", .id(run))
            fields.set("lost_key_id", .keyID(lost))
            fields.set("new_key", .key(key))
            fields.set("effective_position", .integer(position))
        }
        return fields.object
    }

    init(canonical value: CanonicalValue, at path: String) throws {
        guard case .object(let object) = value, case .string(let kind)? = object["kind"] else {
            throw ProtocolError(.invalidValue, at: path, "an event is an object with its kind")
        }
        let maximum = CanonicalValue.maximumIntegerMagnitude
        func reader(_ required: Set<String>, optional: Set<String> = []) throws -> FieldReader {
            try FieldReader(value, at: "\(path).\(kind)", required: required.union(["kind"]), optional: optional)
        }
        switch kind {
        case "start":
            let fields = try reader(["continuity", "keys"], optional: ["replaces"])
            let keys = try fields.array("keys", maximumCount: CoreJournal.maximumKeys, allowEmpty: false).map {
                element in
                let key = try FieldReader(
                    element, at: "\(path).start.keys", required: ["from", "key"], optional: ["until"])
                return try KeyValidity(
                    key: key.publicKey("key"), from: key.position("from"), until: key.optionalPosition("until"))
            }
            let continuity = try fields.array("continuity", maximumCount: CoreJournal.maximumKeys - 1).map {
                try SignerContinuity(canonical: $0)
            }
            var replaces: CoreJournalReference?
            if fields.has("replaces") {
                let reference = try FieldReader(
                    fields.object("replaces"), at: "\(path).start.replaces", required: ["journal", "sequence"],
                    optional: ["digest"])
                replaces = try CoreJournalReference(
                    journal: reference.id("journal", as: JournalID.self),
                    sequence: reference.integer("sequence", in: 0...maximum),
                    digest: reference.optionalDigest("digest"))
            }
            self = .start(try CoreJournalStart(keys: keys, continuity: continuity, replaces: replaces))
        case "writer":
            let fields = try reader(["incarnation", "origin"], optional: ["predecessor", "predecessor_last_sequence"])
            let predecessor = try fields.optionalID("predecessor", as: IncarnationID.self)
            let last = try fields.optionalInteger("predecessor_last_sequence", in: 0...maximum)
            guard (predecessor == nil) == (last == nil) else {
                throw ProtocolError(
                    .invalidValue, at: "\(path).writer", "a predecessor comes with its last sequence, and only then")
            }
            self = .writer(
                origin: try fields.id("origin", as: InstallationID.self),
                incarnation: try fields.id("incarnation", as: IncarnationID.self), predecessor: predecessor,
                predecessorLastSequence: last)
        case "roster":
            let fields = try reader(["digest", "epoch", "position", "version"])
            self = .roster(
                version: try fields.integer("version", in: 1...maximum),
                epoch: try fields.id("epoch", as: RecoveryEpoch.self),
                position: try fields.integer("position", in: 0...maximum), digest: try fields.digest("digest"))
        case "revocation":
            let fields = try reader(["installation", "position", "roster_version"])
            self = .revocation(
                installation: try fields.id("installation", as: InstallationID.self),
                position: try fields.integer("position", in: 0...maximum),
                rosterVersion: try fields.integer("roster_version", in: 1...maximum))
        case "signer":
            let fields = try reader(["statement"])
            self = .signer(try SignerContinuity(canonical: fields.object("statement")))
        case "head":
            let fields = try reader(["confirmation", "digest", "ordinal"])
            self = .head(
                ordinal: try fields.integer("ordinal", in: 1...maximum),
                confirmation: try fields.integer("confirmation", in: 0...maximum), digest: try fields.digest("digest"))
        case "epoch":
            let fields = try reader(["confirmation", "epoch", "ordinal", "start_position"])
            self = .epoch(
                ordinal: try fields.integer("ordinal", in: 0...maximum),
                epoch: try fields.id("epoch", as: RecoveryEpoch.self),
                confirmation: try fields.integer("confirmation", in: 0...maximum),
                startPosition: try fields.integer("start_position", in: 0...maximum))
        case "deletion":
            let fields = try reader(["digest", "entity_id", "entity_type", "operation", "position"])
            self = .deletion(
                type: try fields.enumeration("entity_type", as: SyncEntityType.self),
                entity: try fields.entity("entity_id"), operation: try fields.id("operation", as: OperationID.self),
                digest: try fields.digest("digest"), position: try fields.integer("position", in: 1...maximum))
        case "fence":
            let fields = try reader(["copy", "position", "restore"])
            self = .fence(
                restore: try fields.id("restore", as: RestoreID.self), copy: try fields.id("copy", as: CopyID.self),
                position: try fields.integer("position", in: 0...maximum))
        case "restore":
            let fields = try reader(["manifest_digest", "reserved_epoch", "restore", "source_epoch", "source_position"])
            self = .restore(
                restore: try fields.id("restore", as: RestoreID.self),
                manifestDigest: try fields.digest("manifest_digest"),
                sourceEpoch: try fields.id("source_epoch", as: RecoveryEpoch.self),
                sourcePosition: try fields.integer("source_position", in: 0...maximum),
                reservedEpoch: try fields.id("reserved_epoch", as: RecoveryEpoch.self))
        case "submission":
            let fields = try reader(["attempt", "channel", "delivery", "payload_digest"])
            self = .submission(
                try CoreJournalSubmission(
                    delivery: fields.entity("delivery"), payloadDigest: fields.digest("payload_digest"),
                    channel: fields.string("channel", maximumBytes: 32),
                    attempt: fields.integer("attempt", in: 1...maximum)))
        case "reanchor":
            let fields = try reader(["effective_position", "lost_key_id", "new_key", "run"])
            let lost = try fields.keyID("lost_key_id")
            let key = try fields.publicKey("new_key")
            guard KeyID(key) != lost else {
                throw ProtocolError(
                    .invalidValue, at: "\(path).reanchor", "the new key must differ from the lost key")
            }
            self = .reanchor(
                run: try fields.id("run", as: RestoreID.self), lostKeyID: lost, newKey: key,
                effectivePosition: try fields.integer("effective_position", in: 1...maximum))
        default:
            throw ProtocolError(.invalidValue, at: "\(path).kind", "\"\(kind)\" is not an event this version reads")
        }
    }
}

// MARK: - Entries

/// What Core signs in one journal entry.
public struct CoreJournalEntryBody: SignedBody, Hashable {
    public static let messageName = "core_journal_entry"
    public static let purpose = SigningPurpose(fixed: "lisa-core-journal-entry-v1")
    /// The one format this build writes and reads.
    public static let format = "lisa-core-journal-1"
    /// The most events one entry holds.
    public static let maximumEvents = 128

    public let format: String
    public let journal: JournalID
    public let dataset: DatasetID
    /// The entry's place in the journal, from 1.
    public let sequence: Int64
    /// The digest of the entry before, absent exactly in the first entry.
    public let previous: Digest256?
    /// The writer that appended the entry: Core's origin and the incarnation of its run.
    public let origin: InstallationID
    public let incarnation: IncarnationID
    public let recordedMilliseconds: Int64
    /// The ledger's cut through which the journal holds every fact it records.
    public let cut: CoreJournalCut
    public let events: [CoreJournalEvent]
    /// Core's current signing key when the entry was appended, which signs it.
    public let signerKeyID: KeyID

    public init(
        journal: JournalID, dataset: DatasetID, sequence: Int64, previous: Digest256?, origin: InstallationID,
        incarnation: IncarnationID, recordedMilliseconds: Int64, cut: CoreJournalCut, events: [CoreJournalEvent],
        signerKeyID: KeyID
    ) throws {
        func refuse(_ detail: String) -> ProtocolError { ProtocolError(.invalidValue, at: Self.messageName, detail) }
        guard (1...CanonicalValue.maximumIntegerMagnitude).contains(sequence), recordedMilliseconds >= 0 else {
            throw refuse("the sequence or the time is out of range")
        }
        guard (sequence == 1) == (previous == nil) else {
            throw refuse("the first entry names no entry before it, and every later entry names one")
        }
        guard events.count <= Self.maximumEvents else { throw refuse("an entry holds at most 128 events") }
        let starts = events.indices.filter { events[$0].isStart }
        guard starts == (sequence == 1 ? [0] : []) else {
            throw refuse("the first entry begins with the journal's start, and no other event is one")
        }
        format = Self.format
        self.journal = journal
        self.dataset = dataset
        self.sequence = sequence
        self.previous = previous
        self.origin = origin
        self.incarnation = incarnation
        self.recordedMilliseconds = recordedMilliseconds
        self.cut = cut
        self.events = events
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "cut", "dataset", "events", "format", "journal", "key_id", "recorded_ms", "sequence", "writer",
            ], optional: ["previous"])
        guard try reader.string("format", maximumBytes: 64) == Self.format else {
            throw ProtocolError(
                .unsupportedSchema, at: "\(Self.messageName).format", "this version reads \(Self.format) only")
        }
        let writer = try FieldReader(
            reader.object("writer"), at: "\(Self.messageName).writer", required: ["incarnation", "origin"])
        let events = try reader.array("events", maximumCount: Self.maximumEvents).enumerated().map {
            index, element in
            try CoreJournalEvent(canonical: element, at: "\(Self.messageName).events[\(index)]")
        }
        try self.init(
            journal: reader.id("journal", as: JournalID.self), dataset: reader.id("dataset", as: DatasetID.self),
            sequence: reader.integer("sequence", in: 1...CanonicalValue.maximumIntegerMagnitude),
            previous: reader.optionalDigest("previous"), origin: writer.id("origin", as: InstallationID.self),
            incarnation: writer.id("incarnation", as: IncarnationID.self),
            recordedMilliseconds: reader.instant("recorded_ms"),
            cut: CoreJournalCut(canonical: reader.object("cut"), at: "\(Self.messageName).cut"), events: events,
            signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        var fields = FieldBuilder()
        fields.set("cut", cut.canonical)
        fields.set("dataset", .id(dataset))
        fields.set("events", .array(events.map(\.canonical)))
        fields.set("format", .string(format))
        fields.set("journal", .id(journal))
        fields.set("key_id", .keyID(signerKeyID))
        fields.setIfPresent("previous", previous.map { .digest($0) })
        fields.set("recorded_ms", .integer(recordedMilliseconds))
        fields.set("sequence", .integer(sequence))
        fields.set("writer", .object(["incarnation": .id(incarnation), "origin": .id(origin)]))
        return fields.object
    }

    /// The digest that chains the next entry to this one and that the ledger records: SHA-256 over the
    /// domain-separated canonical body.
    public var digest: Digest256 { Digest256.of(canonicalBytes, purpose: Self.digestPurpose) }

    static let digestPurpose = SigningPurpose(fixed: "lisa-core-journal-entry-digest-v1")
}

public typealias SignedCoreJournalEntry = SignedMessage<CoreJournalEntryBody>

// MARK: - The directory

/// A journal's directory: one owner-only file per entry, named `entry-<sequence in 12 digits>.json`. Other names are
/// not entries: an append stages its entry under a hidden name first.
public struct CoreJournalDirectory: Hashable, Sendable {
    public let url: URL

    public init(_ url: URL) {
        self.url = url
    }

    static let digits = 12

    /// The file name of the entry with `sequence`.
    public static func fileName(sequence: Int64) -> String {
        let number = String(sequence)
        return "entry-" + String(repeating: "0", count: max(0, digits - number.count)) + number + ".json"
    }

    /// The sequence that the file name `name` gives an entry, or nil when it names no entry.
    static func sequence(ofFileName name: String) -> Int64? {
        let utf8 = Array(name.utf8)
        guard utf8.count == 6 + digits + 5, name.hasPrefix("entry-"), name.hasSuffix(".json") else { return nil }
        let number = utf8[6..<(6 + digits)]
        guard number.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
            let value = Int64(String(decoding: number, as: UTF8.self)), value >= 1
        else { return nil }
        return value
    }

    /// The sequence of the last entry the directory holds, or 0 when it holds none. The entries must be numbered from
    /// 1 without a gap.
    ///
    /// - Throws: ``CoreJournalError/directory(_:)`` when the directory cannot be listed, and
    ///   ``CoreJournalError/broken(_:)`` when an entry is missing before the last.
    public func lastSequence() throws -> Int64 {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: url.path)
        } catch {
            throw CoreJournalError.directory("\(url.path) cannot be listed: \(error.localizedDescription)")
        }
        let sequences = names.compactMap(Self.sequence(ofFileName:)).sorted()
        for (index, sequence) in sequences.enumerated() where sequence != Int64(index) + 1 {
            throw CoreJournalError.broken("entry \(Int64(index) + 1) is missing, and entry \(sequence) follows")
        }
        return Int64(sequences.count)
    }

    /// Whether the directory holds an entry under `sequence`.
    func containsEntry(_ sequence: Int64) throws -> Bool {
        let path = url.appendingPathComponent(Self.fileName(sequence: sequence)).path
        var status = stat()
        if lstat(path, &status) == 0 { return true }
        let code = errno
        guard code == ENOENT else {
            throw CoreJournalError.directory("\(path) cannot be examined: \(Self.reason(code))")
        }
        return false
    }

    /// The entry with `sequence`, read but not verified: a regular file of at most 64 KiB, in canonical form, that
    /// names its own sequence.
    ///
    /// - Throws: ``CoreJournalError/entry(sequence:_:)`` when the file is missing, unreadable or not such an entry.
    public func entry(_ sequence: Int64) throws -> SignedCoreJournalEntry {
        let path = url.appendingPathComponent(Self.fileName(sequence: sequence)).path
        var status = stat()
        guard lstat(path, &status) == 0 else {
            throw CoreJournalError.entry(sequence: sequence, "\(path) cannot be read: \(Self.reason(errno))")
        }
        guard (status.st_mode & S_IFMT) == S_IFREG else {
            throw CoreJournalError.entry(sequence: sequence, "\(path) is not a regular file")
        }
        let bytes: Data
        do {
            let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
            defer { try? handle.close() }
            bytes = try handle.read(upToCount: CoreJournal.maximumEntryBytes + 1) ?? Data()
        } catch {
            throw CoreJournalError.entry(sequence: sequence, "\(path) cannot be read: \(error.localizedDescription)")
        }
        guard bytes.count <= CoreJournal.maximumEntryBytes else {
            throw CoreJournalError.entry(sequence: sequence, "it is larger than \(CoreJournal.maximumEntryBytes) bytes")
        }
        let entry: SignedCoreJournalEntry
        do {
            entry = try SignedCoreJournalEntry(canonicalBytes: bytes, limits: CoreJournal.entryLimits)
        } catch {
            throw CoreJournalError.entry(sequence: sequence, "it is not a journal entry: \(error)")
        }
        guard entry.body.sequence == sequence else {
            throw CoreJournalError.entry(sequence: sequence, "it names sequence \(entry.body.sequence)")
        }
        return entry
    }

    /// Publishes `entry` under its sequence. The entry is written to a new hidden file and synced, then linked to its
    /// name, which fails when the name exists, and the directory is synced; the hidden name is then removed, the
    /// entry keeping the file.
    ///
    /// - Throws: ``CoreJournalError/taken(sequence:)`` when an entry with the sequence exists: another writer
    ///   published it. ``CoreJournalError/write(_:)`` when the entry cannot be written or linked, or the directory
    ///   cannot be synced; the entry may then be published or not, as the next read of the directory shows.
    public func publish(_ entry: SignedCoreJournalEntry) throws {
        let bytes = entry.canonicalBytes
        guard bytes.count <= CoreJournal.maximumEntryBytes else {
            throw CoreJournalError.write("the entry is larger than \(CoreJournal.maximumEntryBytes) bytes")
        }
        let sequence = entry.body.sequence
        let name = Self.fileName(sequence: sequence)
        let staged = url.appendingPathComponent(".entry-\(sequence)-\(UUID().uuidString.lowercased()).partial").path
        let target = url.appendingPathComponent(name).path
        let descriptor = open(staged, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else {
            throw CoreJournalError.write("a new file cannot be created in \(url.path): \(Self.reason(errno))")
        }
        defer { unlink(staged) }
        do {
            defer { close(descriptor) }
            try Self.writeAll(bytes, to: descriptor)
            guard fsync(descriptor) == 0 else {
                throw CoreJournalError.write("the entry cannot be synced: \(Self.reason(errno))")
            }
        }
        guard link(staged, target) == 0 else {
            let code = errno
            if code == EEXIST { throw CoreJournalError.taken(sequence: sequence) }
            throw CoreJournalError.write(
                "\(name) cannot be linked into place (\(Self.reason(code))); the journal's file system must support "
                    + "hard links")
        }
        try synchronize()
    }

    /// Syncs the directory, so that the names it holds survive a crash.
    func synchronize() throws {
        let descriptor = open(url.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw CoreJournalError.write("\(url.path) cannot be opened to sync it: \(Self.reason(errno))")
        }
        defer { close(descriptor) }
        guard fsync(descriptor) == 0 else {
            throw CoreJournalError.write("\(url.path) cannot be synced: \(Self.reason(errno))")
        }
    }

    private static func writeAll(_ bytes: Data, to descriptor: Int32) throws {
        try bytes.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress else { return }
            var offset = 0
            while offset < buffer.count {
                let written = write(descriptor, base + offset, buffer.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    throw CoreJournalError.write("the entry cannot be written: \(reason(errno))")
                }
                offset += written
            }
        }
    }

    static func reason(_ code: Int32) -> String { String(cString: strerror(code)) }
}

// MARK: - Verification

/// What verifying a whole journal established.
public struct CoreJournalVerification: Hashable, Sendable {
    public let journal: JournalID
    public let dataset: DatasetID
    /// The last entry's sequence and digest.
    public let sequence: Int64
    public let digest: Digest256
    /// The last entry's cut: the journal's last verified cut.
    public let cut: CoreJournalCut
    /// When the last entry was appended, in milliseconds since 1970.
    public let recordedMilliseconds: Int64
    /// The journal that the first entry says this one replaced, if any.
    public let replaces: CoreJournalReference?
    /// The writer incarnations that appended entries, in the order they first did.
    public let writers: [IncarnationID]
    /// The keys that signed entries, in the order they first did.
    public let signers: [KeyID]
    /// How many events of each kind the entries hold.
    public let events: [String: Int]
}

/// Reading and verifying evidence journals.
public enum CoreJournal {
    /// The largest entry, signature included.
    public static let maximumEntryBytes = 64 * 1024
    /// The most signing keys a start records, as a backup's manifest does.
    static let maximumKeys = 16
    static let entryLimits = CanonicalJSONLimits(
        maximumBytes: maximumEntryBytes, maximumDepth: 10, maximumStringBytes: 512,
        maximumArrayElements: CoreJournalEntryBody.maximumEvents, maximumObjectFields: 16)
    static let headPurpose = SigningPurpose(fixed: "lisa-core-journal-head-v1")
    static let payloadPurpose = SigningPurpose(fixed: "lisa-core-journal-payload-v1")

    /// The digest a submission event records of a delivery's payload key.
    public static func payloadDigest(_ payloadKey: String) -> Digest256 {
        Digest256.of(Data(payloadKey.utf8), purpose: payloadPurpose)
    }

    /// The digest a head event records of a recovery head's signed bytes.
    public static func headDigest(_ signedHead: Data) -> Digest256 {
        Digest256.of(signedHead, purpose: headPurpose)
    }

    /// Verifies every entry of the journal in `directory`: numbered from 1 without a gap, of one journal and of
    /// `dataset`, each naming the digest of the one before, the first beginning with the journal's start, and each
    /// signed by a key that `keys` holds or that a continuity statement in an entry up to it introduces from such a
    /// key. `visit` sees each entry, in order, once it verified. Returns nil when the directory holds no entry. Nothing
    /// is written.
    public static func verify(
        _ directory: CoreJournalDirectory, dataset: DatasetID, keys: [P256PublicKey],
        visiting visit: (CoreJournalEntryBody) throws -> Void = { _ in }
    ) throws -> CoreJournalVerification? {
        let last = try directory.lastSequence()
        guard last > 0 else { return nil }
        var known = [KeyID: P256PublicKey]()
        for key in keys { known[KeyID(key)] = key }
        var journal: JournalID?
        var previous: Digest256?
        var replaces: CoreJournalReference?
        var writers = [IncarnationID]()
        var signers = [KeyID]()
        var counts = [String: Int]()
        var lastBody: CoreJournalEntryBody?
        for sequence in 1...last {
            let entry = try directory.entry(sequence)
            let body = entry.body
            guard body.dataset == dataset else {
                throw CoreJournalError.broken("entry \(sequence) belongs to dataset \(body.dataset.text)")
            }
            if let journal, body.journal != journal {
                throw CoreJournalError.broken("entry \(sequence) belongs to journal \(body.journal.text)")
            }
            journal = body.journal
            guard body.previous == previous else {
                throw CoreJournalError.broken("entry \(sequence) does not name the digest of the entry before it")
            }
            for event in body.events {
                counts[event.kind, default: 0] += 1
                switch event {
                case .start(let start):
                    replaces = start.replaces
                    for statement in start.continuity { try admit(statement, into: &known, sequence: sequence) }
                case .signer(let statement):
                    try admit(statement, into: &known, sequence: sequence)
                default:
                    break
                }
            }
            guard let key = known[body.signerKeyID] else {
                throw CoreJournalError.broken(
                    "entry \(sequence) is signed by key \(body.signerKeyID.hex), which neither Core's signing-key "
                        + "history nor a continuity statement in the journal introduces")
            }
            do {
                try entry.verify(with: key)
            } catch {
                throw CoreJournalError.broken("the signature of entry \(sequence) does not verify")
            }
            try visit(body)
            if !writers.contains(body.incarnation) { writers.append(body.incarnation) }
            if !signers.contains(body.signerKeyID) { signers.append(body.signerKeyID) }
            previous = body.digest
            lastBody = body
        }
        guard let lastBody, let journal, let previous else { return nil }
        return CoreJournalVerification(
            journal: journal, dataset: dataset, sequence: lastBody.sequence, digest: previous, cut: lastBody.cut,
            recordedMilliseconds: lastBody.recordedMilliseconds, replaces: replaces, writers: writers,
            signers: signers, events: counts)
    }

    /// Adds the key that `statement` introduces when its old key is known and both signatures verify. A statement
    /// from a key not known yet vouches for nothing.
    private static func admit(_ statement: SignerContinuity, into known: inout [KeyID: P256PublicKey], sequence: Int64)
        throws
    {
        guard let old = known[statement.body.oldKeyID] else { return }
        do {
            try statement.verify(oldKey: old)
        } catch {
            throw CoreJournalError.broken("a continuity statement in entry \(sequence) does not verify")
        }
        known[KeyID(statement.body.newKey)] = statement.body.newKey
    }
}
