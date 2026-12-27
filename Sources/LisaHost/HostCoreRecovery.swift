// The owner's review of a Lisa Core restore from the command line (R2 plan §6, §8 item 5; R2-DEC-29, R2-DEC-30). Every
// step runs while no host runs: it holds the data directory's lock, and refuses while a restore, or the install of a
// fenced copy's tail, has not finished. A step that changes the review opens the database as a host opens it and is one
// transaction of the restored ledger; the listing and a fence request drawn again read through a connection that
// cannot write. The fence of another copy runs at that copy, with its own data directory and signing key.
//
// A tail that extends the restored history is installed in the restored database's place as a restore installs a
// backup: its progress is recorded in `core-recovery-tail.json` before anything changes, the tail's database is copied
// beside the database and held there, then the restored database is moved aside, never deleted, and the held copy is
// renamed into its place. While that record exists, no host opens the data directory and no other step changes it.
//
// When the restore read Core's evidence journal (R2-DEC-32), the settlement and the release read it again in the
// configured directory: the settlement records what copies wrote until their fences and settles every delivery the
// journal witnessed being submitted as outcome unknown, and the release needs the journal to end where the settlement
// read it.
//
// Devices report their evidence to the restored Core over the recovery routes (R2-DEC-33). The listing shows each
// installation's part in the recovery and each report's facts, and once the restore that installed the database is
// released, the owner reauthorizes each returning installation, which may then replace the credential the restore
// retired.

import Foundation
import LisaAgenda
import LisaCoreLedger
import LisaCrypto
import LisaDelivery
import LisaDomain
import LisaRuntime
import LisaSecrets
import LisaStore
import LisaSyncProtocol

/// One copy in a restore's inventory, as the owner's commands report it.
public struct CoreRecoveryCopySummary: Codable, Hashable, Sendable {
    public var copy: String
    public var name: String
    /// `open`, `attested` or `fenced`.
    public var state: String
    /// When the owner added the copy, in milliseconds since 1970.
    public var addedAt: Int64
    /// What the owner attested of the copy, and when; nil unless the owner attested it.
    public var attestation: String?
    public var attestedAt: Int64?
    /// For a copy settled by its fence: its statement's digest, its tail's head, how the tail relates to the restored
    /// history (`extends` or `prefix`) and when the tail settled the copy.
    public var statementDigest: String?
    public var tailPosition: Int64?
    public var tailRelation: String?
    public var settledAt: Int64?

    init(_ copy: CoreRestoreCopy) {
        self.copy = copy.copy.text
        name = copy.name
        state = copy.state.rawValue
        addedAt = copy.addedMilliseconds
        attestation = copy.attestation
        attestedAt = copy.attestedMilliseconds
        statementDigest = copy.statementDigest?.text
        tailPosition = copy.tailPosition
        tailRelation = copy.tailRelation?.rawValue
        settledAt = copy.settledMilliseconds
    }
}

/// How far one scope of a restore is verified, and whether a review released it.
public struct CoreRecoveryCoverageSummary: Codable, Hashable, Sendable {
    public var scope: String
    public var verifiedThrough: Int64
    /// When a review released the scope and why; nil while the scope is held.
    public var releasedAt: Int64?
    public var basis: String?

    init(_ coverage: CoreCoverage) {
        scope = coverage.scope.rawValue
        verifiedThrough = coverage.verifiedThrough
        releasedAt = coverage.releasedMilliseconds
        basis = coverage.basis
    }
}

/// A restore's review, as the owner's commands report it.
public struct CoreRecoveryReviewSummary: Codable, Hashable, Sendable {
    public var restore: String
    /// The backup's cut: the digest of its manifest, its recovery epoch, Core's change-log head and roster version,
    /// and when it was taken, in milliseconds since 1970.
    public var manifestDigest: String
    public var sourceEpoch: String
    public var sourcePosition: Int64
    public var sourceRosterVersion: Int64
    public var sourceCreatedAt: Int64
    /// When the restore held the ledger, in milliseconds since 1970.
    public var restoredAt: Int64
    /// The fresh recovery epoch the restore reserved.
    public var reservedEpoch: String
    public var coverage: [CoreRecoveryCoverageSummary]
    /// The scopes the restore still holds; empty once a release released them.
    public var heldScopes: [String]
    public var released: Bool
    /// When the owner confirmed the inventory complete, or nil.
    public var inventoryConfirmedAt: Int64?
    /// How and when the owner settled the deliveries and reminders the restore holds: `cancel_open` or `resume_open`.
    public var deliverySettlement: String?
    public var deliverySettledAt: Int64?
    /// The inventory, in the order the copies were added.
    public var copies: [CoreRecoveryCopySummary]
    /// What keeps a release from taking effect, in the order a release checks it.
    public var outstanding: [String]
    /// What Core's evidence journal witnessed of the restore's backup, or nil when the restore recorded no witness.
    public var witness: CoreRestoreWitnessSummary?
    /// The re-anchor that the run records, or nil when the run is a restore (R2-DEC-37). A re-anchor run's cut is
    /// Core's own head when the run held it: `manifestDigest` is the digest of the run's record, and
    /// `sourceCreatedAt` when the run held the ledger.
    public var reanchor: CoreReanchorRunSummary?

    init(_ review: CoreRecoveryReview) {
        let hold = review.hold
        restore = hold.restore.text
        manifestDigest = hold.source.manifestDigest.text
        sourceEpoch = hold.source.epoch.text
        sourcePosition = hold.source.position
        sourceRosterVersion = hold.source.rosterVersion
        sourceCreatedAt = hold.source.createdMilliseconds
        restoredAt = hold.restoredMilliseconds
        reservedEpoch = hold.reservedEpoch.text
        coverage = hold.coverage.map(CoreRecoveryCoverageSummary.init)
        heldScopes = hold.heldScopes.map(\.rawValue)
        released = review.isReleased
        inventoryConfirmedAt = review.inventoryConfirmedMilliseconds
        deliverySettlement = review.deliverySettlement?.rawValue
        deliverySettledAt = review.deliverySettledMilliseconds
        copies = review.copies.map(CoreRecoveryCopySummary.init)
        outstanding = review.outstanding
        witness = review.witness.map(CoreRestoreWitnessSummary.init)
        reanchor = review.reanchor.map(CoreReanchorRunSummary.init)
    }
}

/// A fence recorded in this copy's own ledger.
public struct CoreRecoveryFenceSummary: Codable, Hashable, Sendable {
    /// The restore whose review asked for the fence, and its copy entry.
    public var restore: String
    public var copy: String
    /// The copy's head at the fence, and when the fence was recorded, in milliseconds since 1970.
    public var position: Int64
    public var fencedAt: Int64
    /// When a restore of this database consumed the fence, and which; nil while the fence keeps the copy from writing.
    public var consumedAt: Int64?
    public var consumedBy: String?

    init(_ fence: CoreLedgerFence) {
        restore = fence.restore.text
        copy = fence.copy.text
        position = fence.position
        fencedAt = fence.fencedMilliseconds
        consumedAt = fence.consumedMilliseconds
        consumedBy = fence.consumedBy?.text
    }
}

/// Every review that a Core database records, and the fences of its own ledger.
public struct CoreRecoveryListing: Codable, Hashable, Sendable {
    public var dataset: String
    /// Every restore the ledger records, with its review, newest first.
    public var reviews: [CoreRecoveryReviewSummary]
    /// The fences recorded in this copy's own ledger, oldest first. One that no restore consumed keeps the copy from
    /// ever writing again.
    public var fences: [CoreRecoveryFenceSummary]
    /// The devices' recovery after the restore that installed the database, or nil when no restore did.
    public var devices: CoreRecoveryDevicesSummary?
}

/// The devices' recovery after the restore that installed the database (R2-DEC-33): every installation of Core's
/// current roster with its part in it, and the evidence reports in the order they arrived.
public struct CoreRecoveryDevicesSummary: Codable, Hashable, Sendable {
    public var restore: String
    /// `held` while the restore holds Core, `released` once its release confirmed the new epoch.
    public var state: String
    /// Whether a report after the release contained Core: admission stays closed and no credential is replaced.
    public var contained: Bool
    public var installations: [CoreIdentityReviewEntrySummary]
    public var evidence: [CoreDeviceEvidenceSummary]
    /// Whether the run that holds or held Core is a re-anchor run rather than a restore.
    public var reanchorRun: Bool

    init(_ review: CoreIdentityReview, evidence: [CoreDeviceEvidence], reanchorRun: Bool) {
        restore = review.run.text
        state = review.state.rawValue
        contained = review.contained
        installations = review.entries.map(CoreIdentityReviewEntrySummary.init)
        self.evidence = evidence.map(CoreDeviceEvidenceSummary.init)
        self.reanchorRun = reanchorRun
    }
}

/// One installation of Core's current roster in the identity review of a recovery.
public struct CoreIdentityReviewEntrySummary: Codable, Hashable, Sendable {
    public var installation: String
    public var name: String
    /// `active` or `revoked`, in Core's roster.
    public var status: String
    /// Whether its device credential is still the one a restore retired.
    public var credentialRetired: Bool
    /// How many evidence reports it sent for the recovery.
    public var evidenceReports: Int
    /// When the owner reauthorized it after the release, and when it replaced its credential, in milliseconds since
    /// 1970; nil until then.
    public var reauthorizedAt: Int64?
    public var replacedAt: Int64?
    /// Whether an authentic roster a device reported shows it revoked: it is refused from then on.
    public var revokedByEvidence: Bool

    init(_ entry: CoreIdentityReviewEntry) {
        installation = entry.installation.text
        name = entry.name
        status = entry.status == .active ? "active" : "revoked"
        credentialRetired = entry.credentialRetired
        evidenceReports = entry.evidenceReports
        reauthorizedAt = entry.reauthorizedMilliseconds
        replacedAt = entry.replacedMilliseconds
        revokedByEvidence = entry.revokedByEvidence
    }
}

/// One device's evidence report, by what its Core-signed facts say of the history now.
public struct CoreDeviceEvidenceSummary: Codable, Hashable, Sendable {
    public var installation: String
    /// The digest of the exact signed report.
    public var digest: String
    /// When Core recorded it, in milliseconds since 1970.
    public var receivedAt: Int64
    /// Whether it arrived after the release, and whether it contained Core.
    public var afterRelease: Bool
    public var contained: Bool
    /// The roster the device verified last: its version, and `held`, `beyond`, `conflict` or `unverified`.
    public var rosterVersion: Int64?
    public var rosterState: String?
    /// Its receipts by what they say of the history: held exactly, decided after the restored history (`beyond`),
    /// decided otherwise (`conflict`), or not verifiable from Core's key history.
    public var receiptsHeld: Int
    public var receiptsBeyond: Int
    public var receiptsConflict: Int
    public var receiptsUnverified: Int
    /// The operations the device may have submitted without a receipt, and how many of them the history decided.
    public var pending: Int
    public var pendingDecided: Int

    init(_ report: CoreDeviceEvidence) {
        installation = report.installation.text
        digest = report.digest.text
        receivedAt = report.receivedMilliseconds
        afterRelease = report.afterRelease
        contained = report.contained
        let roster = report.facts.first { $0.kind == .roster }
        rosterVersion = roster?.rosterVersion
        rosterState = roster?.state.rawValue
        let receipts = report.facts.filter { $0.kind == .receipt }
        func count(_ state: CoreDeviceFactState) -> Int { receipts.filter { $0.state == state }.count }
        receiptsHeld = count(.held)
        receiptsBeyond = count(.beyond)
        receiptsConflict = count(.conflict)
        receiptsUnverified = count(.unverified)
        pending = report.pending.count
        pendingDecided = report.pendingDecided
    }
}

/// The request that fences a copy in a restore's inventory, to carry to that copy.
public struct CoreFenceRequestSummary: Codable, Hashable, Sendable {
    public var restore: String
    public var copy: String
    public var name: String
    /// The request as owner text, `lisa-fence:1:…`, for `lisa core fence` at the copy.
    public var request: String
    /// Whether the review is a re-anchor run's rather than a restore's.
    public var reanchorRun: Bool

    init(_ request: CoreFenceRequest, reanchorRun: Bool) {
        restore = request.restore.text
        copy = request.copy.text
        name = request.name
        self.request = request.ownerText
        self.reanchorRun = reanchorRun
    }
}

/// An attestation the owner recorded.
public struct CoreRecoveryAttestationSummary: Codable, Hashable, Sendable {
    public var restore: String
    public var copy: CoreRecoveryCopySummary
    /// Whether the review is a re-anchor run's, for which the attestation settles the copy; for a restore's it settles
    /// nothing.
    public var reanchorRun: Bool
}

/// How the owner settles the deliveries and reminders a restore holds (R2 plan §8 item 5).
public enum CoreRecoverySettlement: String, CaseIterable, Hashable, Sendable {
    /// Every delivery still open is closed, and every reminder already due is suppressed.
    case cancelOpen = "cancel_open"
    /// The owner states that no copy the restore replaced could have sent them: none changes.
    case resumeOpen = "resume_open"

    var ledger: CoreDeliverySettlement {
        switch self {
        case .cancelOpen: .cancelOpen
        case .resumeOpen: .resumeOpen
        }
    }
}

/// The owner's settlement of the deliveries and reminders a restore holds, and what it changed.
public struct CoreDeliverySettlementSummary: Codable, Hashable, Sendable {
    /// The review after the settlement.
    public var review: CoreRecoveryReviewSummary
    /// `cancel_open` or `resume_open`.
    public var settlement: String
    /// Deliveries cancelled, deliveries that may have been submitted and are now outcome unknown, and reminders
    /// already due that were suppressed: all zero for `resume_open`, which changes none.
    public var deliveriesCancelled: Int
    public var deliveriesOutcomeUnknown: Int
    public var remindersSuppressed: Int
    /// The deliveries that Core's evidence journal witnessed being submitted after the restored backup was taken: those
    /// that were open, now outcome unknown under either settlement; those already closed; and those the database does
    /// not hold.
    public var witnessedOutcomeUnknown: Int
    public var witnessedClosed: Int
    public var witnessedAbsent: Int
}

/// A fenced copy's tail that the owner imported.
public struct CoreTailImportSummary: Codable, Hashable, Sendable {
    public var restore: String
    public var copy: String
    public var name: String
    /// `extends`: the tail held the whole restored history and was installed in its place; `prefix`: the restored
    /// history held the whole tail, which settled its copy where it stands.
    public var relation: String
    /// The fence statement, as the last run named it, and its digest.
    public var statement: String
    public var statementDigest: String
    /// The copy's head at its fence: the tail's position.
    public var tailPosition: Int64
    /// For an installed tail: where the database it replaced was moved, and the kept record of the install.
    public var previousDatabase: String?
    public var record: String?
    /// Whether this run finished an install that an earlier run started.
    public var resumed: Bool
    /// What still keeps the restore from being released.
    public var outstanding: [String]
}

/// The install of a tail that the owner abandoned before it replaced anything.
public struct CoreTailAbandonment: Codable, Hashable, Sendable {
    public var restore: String
    public var copy: String
    public var name: String
    public var statement: String
    /// The record of the abandoned install, kept in the data directory.
    public var record: String
    /// The files the install had staged beside the database, which are kept.
    public var staged: [String]
}

/// A release of a restore's hold.
public struct CoreRecoveryReleaseSummary: Codable, Hashable, Sendable {
    /// The review after the release.
    public var review: CoreRecoveryReviewSummary
    /// Why the release released the scopes, as each scope records it.
    public var basis: String
    /// The epoch the release confirmed once no restore held the ledger, its confirmation and the position it starts
    /// at; nil while another restore still holds the ledger.
    public var confirmedEpoch: String?
    public var confirmation: Int64?
    public var epochStart: Int64?
    /// The restores that still hold the ledger, newest first.
    public var stillHeld: [String]
    /// What the release appended to Core's evidence journal once no restore holds Core, or nil.
    public var journal: CoreJournalStepSummary?
    /// The entry of the journal the restore read at which the release made this Core that journal's writer, or nil.
    public var journalAdopted: Int64?
    /// The journal the release began in place of the one its restore did not read, by the owner's choice, and that
    /// journal with the last entry the history published there; nil unless the release began one.
    public var newJournal: String?
    public var replacedJournal: String?
    public var replacedSequence: Int64?
}

/// The fence of this copy for another restore's review, with the tail and statement written for it.
public struct CoreCopyFenceSummary: Codable, Hashable, Sendable {
    public var dataset: String
    /// The restore whose review asked for the fence, and the copy entry and name it gave this copy.
    public var restore: String
    public var copy: String
    public var name: String
    /// This copy's epoch, head and roster version at the fence, and when the fence was recorded.
    public var epoch: String
    public var position: Int64
    public var rosterVersion: Int64
    public var fencedAt: Int64
    /// This copy's current signing key, which signed the tail and the statement.
    public var signerKeyID: String
    /// Whether this run recorded the fence: false when the copy was fenced for the same request before.
    public var newFence: Bool
    /// The tail: a Core backup of the fenced database.
    public var tail: CoreBackupSummary
    /// The statement beside the tail, and its digest, for the owner to carry with the tail to the restored Core.
    public var statement: String
    public var statementDigest: String
    /// What the fence appended to this copy's evidence journal before the tail was written, or nil.
    public var journal: CoreJournalStepSummary?
}

/// Whether ordinary admission is open, after the owner's change.
public struct CoreAdmissionSummary: Codable, Hashable, Sendable {
    public var dataset: String
    public var admissionOpen: Bool
    public var coverageComplete: Bool
    /// Whether this run changed it.
    public var changed: Bool
}

/// The owner's reauthorization of a returning installation after a release (R2-DEC-33).
public struct CoreReauthorizationSummary: Codable, Hashable, Sendable {
    public var installation: String
    /// The restore that installed the database, which the reauthorization is recorded for.
    public var restore: String
    /// When the owner reauthorized it, in milliseconds since 1970.
    public var reauthorizedAt: Int64
    /// Whether this run recorded it; false when the owner had already reauthorized it.
    public var changed: Bool
    /// Whether the run that installed the database is a re-anchor run rather than a restore.
    public var reanchorRun: Bool

    init(_ record: CoreReauthorization, reanchorRun: Bool) {
        installation = record.installation.text
        restore = record.run.text
        reauthorizedAt = record.reauthorizedMilliseconds
        changed = record.isNew
        self.reanchorRun = reanchorRun
    }
}

/// The install of a tail that stopped after it began to record its progress in the data directory. Nothing was
/// deleted, and no host opens the data directory until the install is finished, or abandoned before it replaced
/// anything.
public struct CoreTailImportStopped: Error, Hashable, Sendable, CustomStringConvertible {
    /// Why it stopped.
    public let reason: String
    /// What the owner can do next.
    public let guidance: String

    public var description: String { "the import of the tail stopped: \(reason). \(guidance)" }
}

/// The install of a tail, recorded in the data directory while it runs and kept once it finishes or is abandoned.
struct CoreTailIntent: Codable, Hashable, Sendable {
    static let currentFormat = "lisa-core-tail-intent-1"

    enum Stage: String, Codable, Sendable {
        /// The tail is being copied and held beside the database, which nothing has changed.
        case staging
        /// The held copy is whole; the restored database may be partly moved aside.
        case prepared
        /// The held copy is the data directory's database.
        case installed
    }

    var format = Self.currentFormat
    /// The restore whose review the tail settles, and the copy it settles.
    var restore: String
    var copy: String
    var name: String
    var stage: Stage
    /// The fence statement, as the last run named it, and its digest: an install continues only with the same one.
    var statement: String
    var statementDigest: String
    /// When the install started and, once abandoned, when it was, in milliseconds since 1970.
    var startedAt: Int64
    var abandonedAt: Int64?
}

extension CoreRestoreFiles {
    /// The progress of the install of a tail that has not finished.
    var tailIntentFile: URL { directory.appendingPathComponent("core-recovery-tail.json") }

    /// The copy of the tail of copy `copy` that an install holds before it installs it.
    func stagedTail(_ copy: String) -> URL {
        directory.appendingPathComponent("lisa.sqlite.core-tail-\(copy)")
    }

    /// Where the install of the tail of copy `copy` moves the database it replaces.
    func beforeTail(_ copy: String) -> URL {
        directory.appendingPathComponent("lisa.sqlite.before-core-tail-\(copy)")
    }

    /// Where a run of an install moves a copy of the tail of copy `copy` that an earlier run left staging.
    func interruptedTail(_ copy: String, at stamp: Int64) -> URL {
        directory.appendingPathComponent("lisa.sqlite.core-tail-\(copy).interrupted-\(stamp)")
    }

    /// The kept record of the install of the tail of copy `copy` once it finished.
    func tailRecord(_ copy: String) -> URL {
        directory.appendingPathComponent("core-recovery-tail-\(copy).json")
    }

    /// The kept record of an install of the tail of copy `copy` abandoned at `stamp`.
    func abandonedTail(_ copy: String, at stamp: Int64) -> URL {
        directory.appendingPathComponent("core-recovery-tail-\(copy).abandoned-\(stamp).json")
    }

    /// The progress of the install of a tail that has not finished, or nil when none is recorded.
    func readTailIntent() throws(HostError) -> CoreTailIntent? {
        guard let intent = try readRecord(CoreTailIntent.self, at: tailIntentFile, damaged: damagedTail) else {
            return nil
        }
        guard intent.format == CoreTailIntent.currentFormat else {
            throw damagedTail("its format is \(intent.format), which this version of Lisa does not read")
        }
        // The copy names files in the data directory, so it must be an identifier.
        do {
            _ = try RestoreID(text: intent.restore)
            _ = try CopyID(text: intent.copy)
            _ = try Digest256(text: intent.statementDigest)
        } catch {
            throw damagedTail(String(describing: error))
        }
        return intent
    }

    private func damagedTail(_ reason: String) -> HostError {
        .refused(
            "\(tailIntentFile.path) records the install of a fenced copy's tail that has not finished, but it cannot "
                + "be read (\(reason)); no host opens the data directory while it is there, so move it aside only once "
                + "the data directory's database is known to be whole")
    }

    /// Records `intent` as the progress of the install of a tail.
    func writeTailIntent(_ intent: CoreTailIntent) throws {
        try writeRecord(intent, to: tailIntentFile)
    }

    /// The files that installs of the tail of copy `copy` staged, and that their runs moved aside, beside the database.
    func stagedTailFiles(_ copy: String) -> [String] {
        let prefix = stagedTail(copy).lastPathComponent
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) }.sorted().map { directory.appendingPathComponent($0).path }
    }
}

extension LisaHost {
    // MARK: Reading the review

    /// Every review the Core database of `settings` records, with the fences of its own ledger, read without opening
    /// a host. The read holds the data directory's lock, so it fails with `RuntimeError.dataDirectoryInUse` while a
    /// host runs.
    public static func coreRecoveryListing(settings: HostSettings, now: Date = Date()) throws -> CoreRecoveryListing {
        try readReview(settings, now: now) { storage in
            let inspection = try CoreLedgerInspection(storage: storage)
            let runs = Set(try inspection.reanchors().map(\.run))
            return CoreRecoveryListing(
                dataset: try inspection.overview().status.dataset.text,
                reviews: try inspection.recoveryReviews().map(CoreRecoveryReviewSummary.init),
                fences: try inspection.fences().map(CoreRecoveryFenceSummary.init),
                devices: try inspection.identityReview().map { review in
                    CoreRecoveryDevicesSummary(
                        review, evidence: try inspection.deviceEvidence(run: review.run),
                        reanchorRun: runs.contains(review.run))
                })
        }
    }

    /// The request that fences `copy`, drawn again: the same request, since nothing it names changes while the copy is
    /// in the inventory. It is read without opening a host, holding the data directory's lock.
    public static func coreFenceRequest(settings: HostSettings, copy: String, now: Date = Date()) throws
        -> CoreFenceRequestSummary
    {
        let copy = try copyID(copy)
        return try readReview(settings, now: now) { storage in
            let request = try CoreLedger.fenceRequest(storage: storage, copy: copy)
            return CoreFenceRequestSummary(request, reanchorRun: try isReanchorRun(storage, request.restore))
        }
    }

    // MARK: The inventory

    /// Adds a copy of the dataset named `name` to the inventory of `restore`, or of the newest restore that holds Core
    /// when `restore` is nil, and returns the request that fences it. Adding a copy withdraws the owner's confirmation
    /// of the inventory and settlement of the deliveries, which are given again with the copy in view.
    public static func addCoreRecoveryCopy(settings: HostSettings, name: String, restore: String?, now: Date = Date())
        throws -> CoreFenceRequestSummary
    {
        let restore = try restore.map(restoreID)
        return try changeReview(settings, now: now) { storage in
            let request = try CoreLedger.addCopy(
                storage: storage, name: name, restore: restore, nowMilliseconds: milliseconds(now))
            return CoreFenceRequestSummary(request, reanchorRun: try isReanchorRun(storage, request.restore))
        }
    }

    /// Records the owner's attestation that `copy` is stopped and cannot start. For a restore it settles nothing: a
    /// release needs every copy fenced. For a re-anchor run it settles the copy, which holds only the lost key and so
    /// cannot extend the signed history (R2-DEC-37).
    public static func attestCoreRecoveryCopy(
        settings: HostSettings, copy: String, attestation: String, now: Date = Date()
    ) throws -> CoreRecoveryAttestationSummary {
        let copy = try copyID(copy)
        return try changeReview(settings, now: now) { storage in
            let entry = try CoreLedger.attestCopy(
                storage: storage, copy: copy, attestation: attestation, nowMilliseconds: milliseconds(now))
            return CoreRecoveryAttestationSummary(
                restore: entry.restore.text, copy: CoreRecoveryCopySummary(entry),
                reanchorRun: try isReanchorRun(storage, entry.restore))
        }
    }

    /// Records the owner's confirmation that the inventory of `restore`, or of the newest restore that holds Core,
    /// names every copy of the dataset that could start.
    public static func confirmCoreRecoveryInventory(settings: HostSettings, restore: String?, now: Date = Date())
        throws -> CoreRecoveryReviewSummary
    {
        let restore = try restore.map(restoreID)
        return try changeReview(settings, now: now) { storage in
            CoreRecoveryReviewSummary(
                try CoreLedger.confirmInventory(storage: storage, restore: restore, nowMilliseconds: milliseconds(now)))
        }
    }

    // MARK: Deliveries and reminders

    /// Settles the deliveries and reminders that `restore`, or the newest restore that holds Core, holds (R2 plan §8
    /// item 5), in one transaction with the settlement's record. It is the review's last step before the release: the
    /// inventory must be confirmed and every copy in it fenced and its tail imported, since a copy may send or fire
    /// until its fence; for a re-anchor run, a copy may instead be attested stopped (R2-DEC-37). `cancelOpen` closes
    /// every delivery still open, outcome unknown where an attempt may have submitted it, and suppresses every reminder
    /// already due; `resumeOpen` records the owner's statement that no copy the restore replaced could have sent them,
    /// and changes none, so that the host's recovery after downtime handles them when it starts. Either is audited.
    /// When the restore read Core's evidence journal, the journal in `core.journalDirectory` is read again first and
    /// what copies wrote until their fences is recorded
    /// (``CoreLedger/refreshWitness(storage:restore:directory:nowMilliseconds:)``); then, under either settlement,
    /// every delivery the journal witnessed being submitted that is still open becomes outcome unknown.
    public static func settleCoreDeliveries(
        settings: HostSettings, settlement: CoreRecoverySettlement, restore: String?, now: Date = Date()
    ) throws -> CoreDeliverySettlementSummary {
        let named = try restore.map(restoreID)
        return try changeReview(settings, now: now) { storage in
            var review = try heldReview(storage, named)
            let restore = review.hold.restore
            let run = review.reanchor != nil
            var unsettled = [String]()
            if review.inventoryConfirmedMilliseconds == nil {
                unsettled.append("the owner has not confirmed the inventory complete")
            }
            // A re-anchor run's copy that the owner attested stopped is settled: it holds only the lost key.
            for copy in review.copies where copy.state != .fenced && !(run && copy.state == .attested) {
                unsettled.append(
                    "copy \"\(copy.name)\" is "
                        + (run ? "neither fenced nor attested stopped" : "not settled by its fence"))
            }
            guard unsettled.isEmpty else {
                let until =
                    run
                    ? ", or attested stopped, since a copy may send or fire until it stops: "
                    : ", since a copy may send or fire until its fence: "
                throw HostError.refused(
                    "the deliveries and reminders of \(review.runName) are settled last, once the inventory is "
                        + "confirmed and every copy in it is fenced and its tail imported" + until
                        + unsettled.joined(separator: "; "))
            }
            if let witness = review.witness, witness.mode == .journal {
                let directory = try witnessJournal(settings, run: review.runName, journal: witness.journal)
                review = try readingJournal(review) {
                    try CoreLedger.refreshWitness(
                        storage: storage, restore: restore, directory: directory, nowMilliseconds: milliseconds(now))
                }
            }
            let witnessed = review.witness?.witnessedDeliveries ?? []
            let reason =
                "closed when the owner settled Lisa Core \(review.runName) as \(settlement.rawValue): "
                + (run ? "another copy of the dataset" : "a copy that the restore replaced")
                + " may have sent or fired it"
            let witnessReason =
                "outcome unknown since the owner settled Lisa Core \(review.runName): Core's evidence journal "
                + "witnessed it being submitted after "
                + (run
                    ? "the ledger's last entry, so another copy of the dataset"
                    : "the restored backup was taken, so a copy that the restore replaced") + " may have sent it"
            var closure = DeliveryRecoveryClosure()
            var witnessClosure = DeliveryWitnessClosure()
            var suppressed = 0
            let after = try CoreLedger.settleDeliveries(
                storage: storage, restore: restore, settlement: settlement.ledger, nowMilliseconds: milliseconds(now)
            ) { records in
                witnessClosure = try DeliveryOutbox.closeWitnessedForRecovery(
                    witnessed, reason: witnessReason, at: now, in: records)
                if settlement == .cancelOpen {
                    closure = try DeliveryOutbox.closeOpenForRecovery(reason: reason, at: now, in: records)
                    suppressed = try ReminderService.suppressDueForRecovery(reason: reason, at: now, in: records)
                }
                var detail =
                    "settlement=\(settlement.rawValue) cancelled=\(closure.cancelled) "
                    + "outcome_unknown=\(closure.outcomeUnknown) suppressed=\(suppressed)"
                if !witnessed.isEmpty {
                    detail +=
                        " witnessed_outcome_unknown=\(witnessClosure.outcomeUnknown) "
                        + "witnessed_closed=\(witnessClosure.closed) witnessed_absent=\(witnessClosure.absent)"
                }
                try records.insert(
                    AuditEvent(
                        action: "core.recovery-settled", actor: .localOwner, at: now, affected: [restore.text],
                        outcome: .succeeded, detail: detail))
            }
            return CoreDeliverySettlementSummary(
                review: CoreRecoveryReviewSummary(after), settlement: settlement.rawValue,
                deliveriesCancelled: closure.cancelled, deliveriesOutcomeUnknown: closure.outcomeUnknown,
                remindersSuppressed: suppressed, witnessedOutcomeUnknown: witnessClosure.outcomeUnknown,
                witnessedClosed: witnessClosure.closed, witnessedAbsent: witnessClosure.absent)
        }
    }

    // MARK: Release and admission

    /// Releases every scope that `restore`, or the newest restore that holds Core, still holds, on a complete fenced
    /// chain, and once no restore holds Core confirms in the same transaction the epoch that the restore which
    /// installed the database reserved, signed with Core's signing key from `secrets`. Admission stays closed. The host
    /// serves again from its next start. Once no restore holds Core, what the release committed is appended to Core's
    /// evidence journal, when it keeps one. When the restore read the evidence journal, the release reads it again in
    /// `core.journalDirectory` first, and the last release makes this Core the journal's writer at the head the review
    /// read last (``CoreLedger/releaseRestore(storage:restore:signingKeys:settings:journal:nowMilliseconds:)``); when
    /// the owner restored without reading it, the last release begins a new journal in its place, which Core begins
    /// in a configured directory that holds no entry. A re-anchor run is released the same way (R2-DEC-37): the
    /// configured signing key must be the run's new key, which its last release opens where the lost key ends and with
    /// which it signs the proof that `lisa core reanchor-text` names.
    public static func releaseCoreRestore(
        settings: HostSettings, secrets: any SecretStore, restore: String?, now: Date = Date()
    ) throws -> CoreRecoveryReleaseSummary {
        let restore = try restore.map(restoreID)
        let signingKey = try coreSigningKey(settings, secrets: secrets)
        return try changeReview(settings, now: now) { storage in
            let reviews = try CoreLedgerInspection(storage: storage).recoveryReviews()
            let target: CoreRecoveryReview?
            if let restore {
                target = reviews.first { $0.hold.restore == restore }
            } else {
                target = reviews.first { !$0.isReleased }
            }
            // A run's last release opens its new key and signs with it: no other configured key can release it.
            if let target, !target.isReleased, let reanchor = target.reanchor,
                KeyID(signingKey.publicKey) != reanchor.newKeyID
            {
                throw HostError.refused(
                    "the configured signing key is key \(KeyID(signingKey.publicKey).hex), but \(target.runName) "
                        + "replaces lost key \(reanchor.lostKeyID.hex) with key \(reanchor.newKeyID.hex), the key "
                        + "configured when the run began, and its release opens and signs with that key: configure it "
                        + "as Core's signing key, then release again")
            }
            var journal: CoreJournalDirectory?
            if let target, !target.isReleased, let witness = target.witness, witness.mode == .journal {
                journal = try witnessJournal(settings, run: target.runName, journal: witness.journal)
            }
            let release = try readingJournal(target) {
                try CoreLedger.releaseRestore(
                    storage: storage, restore: restore, signingKeys: [signingKey], journal: journal,
                    nowMilliseconds: milliseconds(now))
            }
            let held = try CoreLedgerInspection(storage: storage).recoveryReviews().filter { !$0.isReleased }
            // A held ledger writes nothing to its journal (R2-DEC-31): the last release appends what the review
            // committed.
            let appended =
                held.isEmpty
                ? appendJournalOffline(settings, storage: storage, signingKey: signingKey, now: now) : nil
            return CoreRecoveryReleaseSummary(
                review: CoreRecoveryReviewSummary(release.review), basis: release.basis,
                confirmedEpoch: release.confirmation?.epoch.text, confirmation: release.confirmation?.confirmation,
                epochStart: release.confirmation?.startPosition, stillHeld: held.map(\.hold.restore.text),
                journal: appended, journalAdopted: release.adoptedJournal?.sequence,
                newJournal: release.replacedJournal?.journal.text,
                replacedJournal: release.replacedJournal?.replaces?.journal.text,
                replacedSequence: release.replacedJournal?.replaces?.sequence)
        }
    }

    /// Records the owner's reauthorization of `installation`, an installation of Core's roster, after the release of
    /// the restore that installed the database (R2 plan §6, R2-DEC-33). It grants only the right to replace the device
    /// credential that the restore retired, which the device does over the recovery routes once it has reported its
    /// evidence. It runs while no host runs, holding the data directory's lock; reauthorizing again changes nothing.
    public static func reauthorizeCoreInstallation(settings: HostSettings, installation: String, now: Date = Date())
        throws -> CoreReauthorizationSummary
    {
        let installation = try installationID(installation)
        return try changeReview(settings, now: now) { storage in
            do {
                let record = try CoreLedger.reauthorize(
                    storage: storage, installation: installation, nowMilliseconds: milliseconds(now))
                return CoreReauthorizationSummary(record, reanchorRun: try isReanchorRun(storage, record.run))
            } catch CoreLedgerError.recoveryHeld {
                throw HostError.refused(
                    "\(holder(storage)) holds Lisa Core for review: devices are reauthorized once the review releases "
                        + "it; `lisa core recovery` shows what is outstanding")
            } catch CoreLedgerError.revoked {
                throw HostError.refused(
                    "installation \(installation.text) is revoked, in Core's roster or in a roster a device reported: "
                        + "it is not reauthorized, and its device must enroll again as a new device")
            }
        }
    }

    /// Opens or closes ordinary admission as the owner decides. Admission opens only once no restore holds Core and
    /// coverage is complete; it closes at any time.
    public static func setCoreAdmission(settings: HostSettings, open: Bool, now: Date = Date()) throws
        -> CoreAdmissionSummary
    {
        try changeReview(settings, mode: "core-admission", now: now) { storage in
            let changed: Bool
            do {
                changed = try CoreLedger.setAdmission(storage: storage, open: open, nowMilliseconds: milliseconds(now))
            } catch CoreLedgerError.recoveryHeld {
                throw HostError.refused(
                    "\(holder(storage)) holds Lisa Core for review: admission opens only once the review releases it; "
                        + "`lisa core recovery` shows what is outstanding")
            }
            let status = try CoreLedgerInspection(storage: storage).overview().status
            return CoreAdmissionSummary(
                dataset: status.dataset.text, admissionOpen: status.admissionOpen,
                coverageComplete: status.coverageComplete, changed: changed)
        }
    }

    // MARK: The fence of this copy

    /// Fences the Core dataset copy in the data directory of `settings` for the review that `request` names, a
    /// restore made from another copy, then writes its tail into `directory`, which must lie outside the data
    /// directory: a Core backup of the fenced database signed with this copy's signing key from `secrets`, which must
    /// be its current key, and the fence statement beside it. From then on no host opens this copy. Fencing it again
    /// for the same request writes a new tail and statement, so that a lost tail can be written again. When the copy
    /// keeps an evidence journal, the fence is appended to it before the tail is written, so that the tail's manifest
    /// names the entry that records it: the copy's signed final journal position.
    public static func fenceCoreCopy(
        settings: HostSettings, secrets: any SecretStore, request text: String, to directory: URL, now: Date = Date()
    ) throws -> CoreCopyFenceSummary {
        let request: CoreFenceRequest
        do {
            request = try CoreFenceRequest(ownerText: text)
        } catch {
            throw HostError.refused("the fence request cannot be read: \(error)")
        }
        if isInside(directory, settings.dataDirectory) {
            throw HostError.refused(
                "the tail's directory \(directory.path) lies inside the data directory: keep the tail apart from the "
                    + "data it copies")
        }
        let signingKey = try coreSigningKey(settings, secrets: secrets)
        let lock = try DataDirectoryLock.acquire(directory: settings.dataDirectory, mode: "core-fence", now: now)
        defer { lock.release() }
        let database = try coreDatabase(settings)
        try requireCoreDataset(database)
        let fence = try reviewing { try fenceLedger(database, request, signingKey, now) }
        let journal = appendJournalOffline(
            settings, storage: try openForReview(database, now: now), signingKey: signingKey, now: now)
        let reading: LisaStorage
        do {
            reading = try LisaStorage.openForReading(path: database.path)
        } catch {
            throw HostError.storeUnavailable(String(describing: error))
        }
        let tail = try CoreBackup.write(
            from: reading, to: directory, signingKey: signingKey, applicationVersion: settings.applicationVersion,
            nowMilliseconds: milliseconds(now))
        let body = try CoreFenceStatementBody(fence: fence, tailDigest: tail.body.digest)
        let statement = try CoreFence.writeStatement(body, signingKey: signingKey, beside: tail)
        return CoreCopyFenceSummary(
            dataset: request.dataset.text, restore: request.restore.text, copy: request.copy.text, name: request.name,
            epoch: fence.epoch.text, position: fence.position, rosterVersion: fence.rosterVersion,
            fencedAt: fence.fencedMilliseconds, signerKeyID: fence.signerKeyID.hex, newFence: fence.isNew,
            tail: CoreBackupSummary(tail.body, database: tail.database, manifest: tail.manifest),
            statement: statement.path, statementDigest: body.digest.text, journal: journal)
    }

    /// Records the fence in the database at `database`, opened for writing as a host opens it; the connection closes
    /// when this returns.
    private static func fenceLedger(
        _ database: URL, _ request: CoreFenceRequest, _ signingKey: SoftwareP256SigningKey, _ now: Date
    ) throws -> CoreCopyFence {
        let storage = try openForReview(database, now: now)
        return try CoreLedger.fence(
            storage: storage, request: request, signingKey: signingKey, nowMilliseconds: milliseconds(now))
    }

    // MARK: Tails

    /// Imports the tail of a fenced copy, whose fence statement is at `statement`, into the review of the Core database
    /// of `settings`, and returns what it settled. The statement and the tail beside it are verified against the
    /// restored database. A tail that the restored history holds settles its copy where it stands. A tail that holds
    /// the restored history is installed in its place: its progress is recorded first, the tail is copied as its
    /// manifest names it and held beside the database, the restored database is moved aside, never deleted, and the
    /// held copy is renamed into its place. A tail that competes with the restored history is refused, and the fork
    /// is recorded. No host may run: this holds the data directory's lock.
    ///
    /// An install that stopped continues when it runs again: with the same statement, or without `statement`, from the
    /// statement it recorded. Once its held copy is whole, it finishes without the tail.
    ///
    /// - Throws: ``CoreTailImportStopped`` when an install stops after it began to record its progress, or when this
    ///   run cannot go on with an install that an earlier run began; otherwise the refusal or the verification
    ///   failure, with nothing changed but a recorded fork.
    public static func importCoreTail(settings: HostSettings, statement: URL?, now: Date = Date()) throws
        -> CoreTailImportSummary
    {
        guard settings.core != nil else {
            throw HostError.coreUnavailable("Core mode is off in the configuration (core.enabled)")
        }
        let directory = settings.dataDirectory
        let named = statement?.standardizedFileURL
        if let named, isInside(named, directory) {
            throw HostError.refused(
                "the fence statement \(named.path) lies inside the data directory: import a tail kept apart from the "
                    + "data it settles")
        }
        let lock = try DataDirectoryLock.acquire(directory: directory, mode: "core-recovery", now: now)
        defer { lock.release() }
        let files = CoreRestoreFiles(directory: directory)
        if let restore = try files.readIntent() {
            throw HostError.refused(
                "the data directory holds a Lisa Core restore that has not finished, and no tail is imported until "
                    + "then. " + interruptedGuidance(restore))
        }
        let started = try files.readTailIntent()
        var intent: CoreTailIntent
        do {
            if let started, started.stage != .staging {
                if let named, try statementDigest(named) != started.statementDigest {
                    throw HostError.refused(
                        "the data directory holds the install of another tail that has not finished")
                }
                intent = started
            } else {
                guard let source = named ?? started.map({ URL(fileURLWithPath: $0.statement) }) else {
                    throw HostError.refused(
                        "no tail's install waits to finish: name the fence statement of the tail to import")
                }
                switch try stageTail(files, statement: source, started: started, settings: settings, now: now) {
                case .settled(let summary): return summary
                case .staged(let staged): intent = staged
                }
            }
        } catch {
            // An install that an earlier run began stays recorded, whatever kept this run from going on with it.
            throw started == nil ? error : tailStopped(files, error)
        }
        do {
            if let named { intent.statement = named.path }
            if intent.stage == .prepared {
                try files.install(held: files.stagedTail(intent.copy), replacing: files.beforeTail(intent.copy))
            }
            guard let review = try installedReview(files.databaseFile, intent) else {
                throw CoreRestoreFileFailure(
                    "the data directory's database does not hold the installed tail of copy \"\(intent.name)\"")
            }
            // The kept record names the statement as this run named it.
            if intent.stage != .installed || intent != started {
                intent.stage = .installed
                try files.writeTailIntent(intent)
            }
            let record = files.tailRecord(intent.copy)
            try files.keep(files.tailIntentFile, as: record)
            let previous = files.beforeTail(intent.copy)
            let entry = review.copies.first { $0.copy.text == intent.copy }
            return CoreTailImportSummary(
                restore: intent.restore, copy: intent.copy, name: intent.name,
                relation: CoreTailRelation.extends.rawValue, statement: intent.statement,
                statementDigest: intent.statementDigest, tailPosition: entry?.tailPosition ?? 0,
                previousDatabase: files.exists(previous.path) ? previous.path : nil, record: record.path,
                resumed: started != nil, outstanding: review.outstanding)
        } catch {
            throw tailStopped(files, error)
        }
    }

    /// What staging a tail ended with: a tail that the restored history holds settled its copy at once, and one that
    /// holds the restored history is held beside the database, whole, for its install.
    private enum TailStaging {
        case settled(CoreTailImportSummary)
        case staged(CoreTailIntent)
    }

    /// Verifies the statement at `statement` against the restored database and settles or stages its tail, continuing
    /// `started` when an earlier run began to stage it, which the caller then reports with every failure. The restored
    /// database is open only while this runs, so that the install can move it aside.
    private static func stageTail(
        _ files: CoreRestoreFiles, statement: URL, started: CoreTailIntent?, settings: HostSettings, now: Date
    ) throws -> TailStaging {
        let database = files.databaseFile
        guard files.exists(database.path) else {
            throw HostError.coreUnavailable("there is no Core dataset yet: the data directory holds no database")
        }
        try requireCoreDataset(database)
        let live = try openForReview(database, now: now)
        let verification = try reviewing {
            try CoreTailImport.verify(statement: statement, live: live, nowMilliseconds: milliseconds(now))
        }
        if let started, verification.statementDigest.text != started.statementDigest {
            throw HostError.refused("the data directory holds the install of another tail that has not finished")
        }
        let restore = verification.statement.restore
        let copy = verification.statement.copy
        let name =
            try CoreLedgerInspection(storage: live).recoveryReview(restore: restore)?.copies.first { $0.copy == copy }?
            .name ?? copy.text
        switch verification.relation {
        case .prefix:
            let review = try reviewing {
                try CoreTailImport.settle(verification: verification, live: live, nowMilliseconds: milliseconds(now))
            }
            return .settled(
                CoreTailImportSummary(
                    restore: restore.text, copy: copy.text, name: name, relation: CoreTailRelation.prefix.rawValue,
                    statement: statement.path, statementDigest: verification.statementDigest.text,
                    tailPosition: verification.statement.position, previousDatabase: nil, record: nil, resumed: false,
                    outstanding: review.outstanding))
        case .extends:
            var intent =
                started
                ?? CoreTailIntent(
                    restore: restore.text, copy: copy.text, name: name, stage: .staging, statement: statement.path,
                    statementDigest: verification.statementDigest.text, startedAt: milliseconds(now))
            intent.statement = statement.path
            intent.abandonedAt = nil
            do {
                try files.writeTailIntent(intent)
                let staged = files.stagedTail(intent.copy)
                try files.moveDatabase(staged, to: files.interruptedTail(intent.copy, at: milliseconds(now)))
                try CoreRestore.copyDatabase(of: verification.tail, manifest: verification.manifest, to: staged)
                _ = try CoreTailImport.hold(database: staged, verification: verification, live: live, now: now)
                try files.syncDirectory()
                intent.stage = .prepared
                try files.writeTailIntent(intent)
            } catch {
                throw tailStopped(files, error)
            }
            return .staged(intent)
        }
    }

    /// The review of the install's restore in the database at `database`, read through a connection that cannot
    /// write, when it records the install's tail as settling its copy; nil otherwise.
    private static func installedReview(_ database: URL, _ intent: CoreTailIntent) throws -> CoreRecoveryReview? {
        let review = try CoreLedgerInspection(storage: try LisaStorage.openForReading(path: database.path))
            .recoveryReview(restore: try RestoreID(text: intent.restore))
        guard let review,
            review.copies.contains(where: {
                $0.copy.text == intent.copy && $0.state == .fenced && $0.statementDigest?.text == intent.statementDigest
                    && $0.tailRelation == .extends
            })
        else { return nil }
        return review
    }

    /// The digest of the fence statement at `url`, read but not verified.
    private static func statementDigest(_ url: URL) throws -> String {
        try CoreFence.readStatement(at: url).statement.body.digest.text
    }

    /// The error an install that stopped reports, with what the owner can do next.
    private static func tailStopped(_ files: CoreRestoreFiles, _ error: any Error) -> any Error {
        if error is CoreTailImportStopped { return error }
        let left: CoreTailIntent? = try? files.readTailIntent()
        return CoreTailImportStopped(
            reason: String(describing: error),
            guidance: left.map(tailGuidance) ?? "The data directory's database was not changed.")
    }

    /// Abandons the install of a tail that has not finished in the data directory of `settings`, when it has replaced
    /// nothing: its record is kept as abandoned, and the copies it staged stay beside the database, which it never
    /// changed. An install whose held copy is whole may have begun to move the restored database aside, so it can only
    /// be finished. No host may run: this holds the data directory's lock.
    public static func abandonCoreTailImport(settings: HostSettings, now: Date = Date()) throws -> CoreTailAbandonment {
        let directory = settings.dataDirectory
        let lock = try DataDirectoryLock.acquire(directory: directory, mode: "core-recovery", now: now)
        defer { lock.release() }
        let files = CoreRestoreFiles(directory: directory)
        guard var intent = try files.readTailIntent() else {
            throw HostError.refused("no tail's install waits to finish in \(directory.path)")
        }
        guard intent.stage == .staging else {
            throw HostError.refused(
                "the install of the tail of copy \"\(intent.name)\" may have begun to replace the restored database, "
                    + "so it cannot be abandoned: run `lisa core recovery import-tail` again to finish it")
        }
        intent.abandonedAt = milliseconds(now)
        let record = files.abandonedTail(intent.copy, at: milliseconds(now))
        do {
            try files.writeTailIntent(intent)
            try files.keep(files.tailIntentFile, as: record)
        } catch {
            throw CoreTailImportStopped(
                reason: String(describing: error),
                guidance: "The install of the tail of copy \"\(intent.name)\" is not abandoned yet: run `lisa core "
                    + "recovery import-tail --abandon` again.")
        }
        return CoreTailAbandonment(
            restore: intent.restore, copy: intent.copy, name: intent.name, statement: intent.statement,
            record: record.path, staged: files.stagedTailFiles(intent.copy))
    }

    /// Refuses while the data directory `directory` records the install of a tail that has not finished: until it
    /// finishes, or is abandoned before it replaces anything, the data directory may lie between two databases.
    static func refuseInterruptedCoreTail(in directory: URL) throws(HostError) {
        guard let intent = try CoreRestoreFiles(directory: directory).readTailIntent() else { return }
        throw .refused(
            "the data directory \(directory.path) holds the install of a fenced copy's tail that has not finished, and "
                + "no host opens it and nothing else changes its database until then. " + tailGuidance(intent))
    }

    /// What the owner can do about the install of a tail that has not finished.
    static func tailGuidance(_ intent: CoreTailIntent) -> String {
        switch intent.stage {
        case .staging:
            "The install of the tail of copy \"\(intent.name)\" from \(intent.statement) has replaced nothing: run "
                + "`lisa core recovery import-tail` again to finish it, or `lisa core recovery import-tail --abandon` "
                + "to abandon it."
        case .prepared, .installed:
            "The install of the tail of copy \"\(intent.name)\" from \(intent.statement) has a whole held copy and may "
                + "have begun to replace the restored database: run `lisa core recovery import-tail` again to finish it."
        }
    }

    // MARK: Fenced copies

    /// Why a host does not start a copy of the dataset that a review fenced, and what the owner can do with it.
    static func fencedGuidance(_ detail: String) -> String {
        CoreLedgerError.fenced(detail).description
            + ". Do not start this copy again: keep it as evidence. If its tail was lost, write it again here with "
            + "`lisa core fence <request> --output <directory>`, which needs no host"
    }

    // MARK: Steps

    /// Runs `step` on the Core database of `settings`, opened for writing as a host opens it, while no host runs: it
    /// holds the data directory's lock, and refuses while a restore or the install of a tail has not finished, or when
    /// the data directory holds no Core dataset.
    static func changeReview<Value>(
        _ settings: HostSettings, mode: String = "core-recovery", now: Date, _ step: (LisaStorage) throws -> Value
    ) throws -> Value {
        let lock = try DataDirectoryLock.acquire(directory: settings.dataDirectory, mode: mode, now: now)
        defer { lock.release() }
        let database = try coreDatabase(settings)
        try requireCoreDataset(database)
        let storage = try openForReview(database, now: now)
        return try reviewing { try step(storage) }
    }

    /// Runs `read` on the Core database of `settings`, opened for reading only, while no host runs, as
    /// ``changeReview(_:mode:now:_:)`` would.
    static func readReview<Value>(_ settings: HostSettings, now: Date, _ read: (LisaStorage) throws -> Value) throws
        -> Value
    {
        let lock = try DataDirectoryLock.acquire(directory: settings.dataDirectory, mode: "core-inspect", now: now)
        defer { lock.release() }
        let database = try coreDatabase(settings)
        try requireCoreDataset(database)
        let storage: LisaStorage
        do {
            storage = try LisaStorage.openForReading(path: database.path)
        } catch {
            throw HostError.storeUnavailable(String(describing: error))
        }
        return try reviewing { try read(storage) }
    }

    /// The database at `database`, opened for writing and migrated as a host opens it.
    static func openForReview(_ database: URL, now: Date) throws -> LisaStorage {
        do {
            return try LisaStorage.open(path: database.path, now: now)
        } catch {
            throw HostError.storeUnavailable(String(describing: error))
        }
    }

    /// Refuses unless the database at `database` holds a Core ledger, read without migrating it.
    static func requireCoreDataset(_ database: URL) throws {
        let dataset: DatasetID?
        do {
            dataset = try CoreRestore.ledgerDataset(at: database)
        } catch {
            throw HostError.storeUnavailable(String(describing: error))
        }
        guard dataset != nil else {
            throw HostError.coreUnavailable("there is no Core dataset yet: start the host once to create it")
        }
    }

    /// The review of `restore`, or of the newest restore that holds the ledger when `restore` is nil, which must still
    /// hold it.
    static func heldReview(_ storage: LisaStorage, _ restore: RestoreID?) throws -> CoreRecoveryReview {
        let reviews = try CoreLedgerInspection(storage: storage).recoveryReviews()
        guard let restore else {
            guard let review = reviews.first(where: { !$0.isReleased }) else {
                throw HostError.refused("no restore holds Lisa Core: there is no review to settle")
            }
            return review
        }
        guard let review = reviews.first(where: { $0.hold.restore == restore }) else {
            throw HostError.refused(
                "this Core records no restore \(restore.text); `lisa core recovery` lists the restores it records")
        }
        guard !review.isReleased else {
            throw HostError.refused("\(review.runName) is released: its review is closed")
        }
        return review
    }

    /// What holds the ledger of `storage`, as a refusal names it: `a restore`, or the re-anchor run that holds it.
    static func holder(_ storage: LisaStorage) -> String {
        guard let held = try? CoreLedgerInspection(storage: storage).recoveryReviews().first(where: { !$0.isReleased }),
            held.reanchor != nil
        else { return "a restore" }
        return held.runName
    }

    /// Whether `run` is a re-anchor run of the ledger of `storage` rather than a restore.
    static func isReanchorRun(_ storage: LisaStorage, _ run: RestoreID) throws -> Bool {
        try CoreLedgerInspection(storage: storage).reanchors().contains { $0.run == run }
    }

    /// The directory of the evidence journal `journal` that the restore or re-anchor run named `run` read, which its
    /// review reads again: the configured directory, checked where it lies as Core checks it when it starts.
    static func witnessJournal(_ settings: HostSettings, run: String, journal: JournalID?) throws
        -> CoreJournalDirectory
    {
        let reading =
            "\(run) read Core's evidence journal \(journal?.text ?? "") when it held this Core, and its review reads "
            + "that journal again"
        guard let core = settings.core, let directory = core.journalDirectory else {
            throw HostError.refused("\(reading): configure core.journalDirectory as the directory that holds it")
        }
        do throws(HostError) {
            _ = try CoreJournalPlacement.check(
                directory, dataDirectory: settings.dataDirectory, onDataVolumeAccepted: core.journalOnDataVolume)
        } catch {
            throw HostError.refused("\(reading), but \(HostCore.reason(error))")
        }
        return CoreJournalDirectory(directory)
    }

    /// Runs `body`, reporting an evidence journal that the run of `review` read and that cannot be read again as the
    /// owner reads it.
    static func readingJournal<Value>(_ review: CoreRecoveryReview?, _ body: () throws -> Value) throws -> Value {
        do {
            return try body()
        } catch let error as CoreJournalError {
            throw HostError.refused(
                "the evidence journal that \(review?.runName ?? "the restore") read cannot be read again (\(error)): "
                    + "the review settles and releases the "
                    + (review?.reanchor == nil ? "restore" : "re-anchor run")
                    + " only with that journal, ending where the review read it last")
        }
    }

    /// Runs `body`, reporting the ledger's refusals as the owner reads them.
    static func reviewing<Value>(_ body: () throws -> Value) throws -> Value {
        do {
            return try body()
        } catch let error as CoreLedgerError {
            switch error {
            case .invalidRequest(let detail), .limitExceeded(let detail):
                throw HostError.refused(detail)
            case .fenced(let detail):
                throw HostError.refused(fencedGuidance(detail))
            case .recoveryHeld:
                throw HostError.refused(
                    "a restore holds Lisa Core for review: admission opens only once the review releases it; "
                        + "`lisa core recovery` shows what is outstanding")
            case .signerUnavailable:
                throw HostError.coreUnavailable(
                    "the signing key is not the key this copy of Core signs with now: a review step signs only with "
                        + "the current key, configured as Core's signing key")
            default:
                throw HostError.coreUnavailable("the Core ledger refused the step: \(error)")
            }
        }
    }

    /// The restore that `text` names.
    static func restoreID(_ text: String) throws -> RestoreID {
        do {
            return try RestoreID(text: text)
        } catch {
            throw HostError.refused("a restore ID is 22 base64url characters, as `lisa core recovery` prints it")
        }
    }

    /// The copy that `text` names.
    static func copyID(_ text: String) throws -> CopyID {
        do {
            return try CopyID(text: text)
        } catch {
            throw HostError.refused("a copy ID is 22 base64url characters, as `lisa core recovery` prints it")
        }
    }

    /// The installation that `text` names.
    static func installationID(_ text: String) throws -> InstallationID {
        do {
            return try InstallationID(text: text)
        } catch {
            throw HostError.refused(
                "an installation ID is 22 base64url characters, as `lisa core recovery` and `lisa core devices` print "
                    + "it")
        }
    }
}
