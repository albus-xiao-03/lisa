// Re-anchoring Lisa Core after the loss of its signing key, from the owner's command line (R2 plan §6 "Lost signer";
// R2-DEC-37, R2-DEC-38). The re-anchor runs offline, holding the data directory's lock, on the database in the data
// directory: that database is the history, since no copy of Core can sign anything once the key is lost. The owner
// first configures a new signing key, then names the lost key, Core's current key, explicitly, so that a misconfigured
// key file never re-anchors by accident. The run holds Core for review as a restore holds a restored database: the
// owner reviews and releases it with `lisa core recovery`, and its last release opens the new key and signs the proof
// that each device's `lisa-reanchor:2:` text names, which `lisa core reanchor-text` gives, one text per device.
//
// When the ledger keeps Core's evidence journal, the run first reads it in the configured directory after the ledger's
// last entry, as a restore reads it after its backup's prefix (R2-DEC-32); the owner may re-anchor without reading it,
// explicitly.

import Foundation
import LisaCoreLedger
import LisaCrypto
import LisaRuntime
import LisaSecrets
import LisaStore
import LisaSyncProtocol

/// A re-anchor run's record, as the owner's commands report it (R2-DEC-37).
public struct CoreReanchorRunSummary: Codable, Hashable, Sendable {
    /// Core's current signing key when the run began, whose private part was lost, and the key that replaces it.
    public var lostKeyID: String
    public var newKeyID: String
    /// Where the lost key's validity ends and the new key's begins, and when the release confirmed the run, in
    /// milliseconds since 1970; nil until the run's release.
    public var effectivePosition: Int64?
    public var confirmedAt: Int64?

    init(_ reanchor: CoreReanchor) {
        lostKeyID = reanchor.lostKeyID.hex
        newKeyID = reanchor.newKeyID.hex
        effectivePosition = reanchor.effectivePosition
        confirmedAt = reanchor.confirmedMilliseconds
    }
}

/// A re-anchor run that holds Core, as `lisa core reanchor` reports it.
public struct CoreReanchorSummary: Codable, Hashable, Sendable {
    public var dataset: String
    /// The run's review once the run holds Core: its cut is Core's own head, and its `reanchor` names the lost key and
    /// the key that replaces it.
    public var review: CoreRecoveryReviewSummary
}

/// The `lisa-reanchor:2:` text for one device, as `lisa core reanchor-text` reports it.
public struct CoreReanchorTextSummary: Codable, Hashable, Sendable {
    /// The re-anchor run whose proof the text names, the key it opened and where that key starts.
    public var run: String
    public var newKeyID: String
    public var effectivePosition: Int64
    /// The installation the owner named, its device, which the text names, and its name.
    public var installation: String
    public var device: String
    public var name: String
    /// The owner text, `lisa-reanchor:2:…`, to give that device out of band.
    public var text: String
}

extension LisaHost {
    /// Re-anchors the Core dataset in the data directory of `settings` after the loss of the private part of its
    /// current signing key, which the owner names by its key ID, `lostKey` (R2 plan §6, R2-DEC-37). A new run holds the
    /// database for review at its own head, with a fresh recovery epoch reserved, the identity, content and submission
    /// coverage held, admission closed and every member credential retired, as a restore holds a restored database.
    /// The configured signing key, read from `secrets`, is the key that replaces the lost one: it must be new to
    /// Core's history, and it signs nothing until the run's last release (`lisa core recovery release`), which opens
    /// it where the lost key ends and signs the proof devices verify. When the ledger keeps Core's evidence journal,
    /// the run first reads it in `core.journalDirectory` after the ledger's last entry
    /// (``CoreLedger/readReanchorWitness(storage:journal:nowMilliseconds:)``), and the review checks what it witnessed;
    /// with `unwitnessed` the owner re-anchors without reading it, and the last release begins a new journal in its
    /// place. The run holds the data directory's lock and changes the database in one transaction: either the run
    /// holds Core, or nothing changed.
    ///
    /// - Throws: ``HostError`` when Core mode is off, when a restore or the install of a tail has not finished, when
    ///   the data directory holds no Core dataset, when `lostKey` is not a key ID, when the configured key cannot be
    ///   read or is the lost key, when a restore or another run holds Core, when the journal is needed and cannot be
    ///   read, and when the ledger refuses the run: when a fence keeps this copy from writing, when a device's evidence
    ///   after a release contained Core, when the lost key is not Core's current signing key, or when the configured
    ///   key is one of Core's keys already; `RuntimeError.dataDirectoryInUse` while a host runs.
    public static func reanchorCore(
        settings: HostSettings, secrets: any SecretStore, lostKey: String, unwitnessed: Bool = false,
        now: Date = Date()
    ) throws -> CoreReanchorSummary {
        let lost: KeyID
        do {
            lost = try KeyID(hex: lostKey)
        } catch {
            throw HostError.refused(
                "a signing key ID is 64 lower-case hexadecimal digits, as `lisa core status` prints Core's signer")
        }
        let newKey = try coreSigningKey(settings, secrets: secrets).publicKey
        guard KeyID(newKey) != lost else {
            throw HostError.refused(
                "the configured signing key is key \(lost.hex), the key named as lost: Core still holds its private "
                    + "part, so there is nothing to re-anchor. Re-anchor only once that private part is lost for good, "
                    + "with a new P-256 key configured as Core's signing key")
        }
        return try changeReview(settings, mode: "core-reanchor", now: now) { storage in
            let inspection = try CoreLedgerInspection(storage: storage)
            if let held = try inspection.recoveryReviews().first(where: { !$0.isReleased }) {
                throw HostError.refused(
                    "\(held.runName) holds Lisa Core for review: Core is re-anchored only once no review holds it; "
                        + "`lisa core recovery` shows what is outstanding")
            }
            let witness = try reanchorWitness(
                storage, record: try inspection.journalRecord(), settings: settings, unwitnessed: unwitnessed, now: now)
            let identity = CoreRestoreIdentity.random()
            try CoreLedger.holdReanchor(
                storage: storage, run: identity.restore, reservedEpoch: identity.reservedEpoch, lostKeyID: lost,
                newKey: newKey, witness: witness, nowMilliseconds: milliseconds(now))
            guard let review = try inspection.recoveryReview(restore: identity.restore) else {
                throw HostError.coreUnavailable("the ledger does not record the re-anchor run it held")
            }
            return CoreReanchorSummary(
                dataset: try inspection.overview().status.dataset.text, review: CoreRecoveryReviewSummary(review))
        }
    }

    /// What a re-anchor run reads of Core's evidence journal (R2-DEC-37): the journal that the ledger's journal
    /// `record` names, in `core.journalDirectory`, checked where it lies as Core checks it when it starts; nothing when
    /// the ledger keeps no journal, or when the owner re-anchors `unwitnessed`.
    static func reanchorWitness(
        _ storage: LisaStorage, record: CoreJournalRecord?, settings: HostSettings, unwitnessed: Bool, now: Date
    ) throws -> CoreRestoreWitnessReading {
        guard let record, !unwitnessed else {
            return try CoreLedger.readReanchorWitness(
                storage: storage, journal: .unwitnessed, nowMilliseconds: milliseconds(now))
        }
        func refused(_ reason: String) -> HostError {
            .refused(
                "the evidence journal \(record.journal.text) that Core's ledger keeps cannot be read: \(reason). A "
                    + "re-anchor reads it to learn what the dataset committed and submitted after the ledger's last "
                    + "entry: configure core.journalDirectory as the directory that holds it, or re-anchor with "
                    + "--unwitnessed, which records that nothing witnessed it and begins a new journal once the review "
                    + "releases the run")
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
            return try CoreLedger.readReanchorWitness(
                storage: storage, journal: .read(CoreJournalDirectory(directory)), nowMilliseconds: milliseconds(now))
        } catch let error as CoreJournalError {
            throw refused(String(describing: error))
        }
    }

    /// The `lisa-reanchor:2:` text of Core's newest confirmed re-anchor for the device of `installation`, an active
    /// installation of Core's current roster (R2 plan §6, R2-DEC-37), read from the data directory of `settings`
    /// without opening a host. The owner gives each device its own text, out of band, and the device checks the proof
    /// Core serves against it before it trusts the new key. A text grants nothing at Core, where the device still
    /// needs the owner's reauthorization and a new credential. The read holds the data directory's lock, so it fails
    /// with `RuntimeError.dataDirectoryInUse` while a host runs.
    ///
    /// - Throws: ``HostError`` when `installation` is not an active installation of the roster, when Core was never
    ///   re-anchored, or when its newest re-anchor run is not released yet.
    public static func coreReanchorText(settings: HostSettings, installation: String, now: Date = Date()) throws
        -> CoreReanchorTextSummary
    {
        let installation = try installationID(installation)
        return try readReview(settings, now: now) { storage in
            let inspection = try CoreLedgerInspection(storage: storage)
            guard let member = try inspection.overview().members.first(where: { $0.installation == installation }),
                member.status == .active
            else {
                throw HostError.refused(
                    "installation \(installation.text) is not an active installation of Core's roster: only the "
                        + "devices of members are re-anchored, and a revoked device enrolls again")
            }
            let text = try CoreLedger.reanchorText(storage: storage, device: member.device)
            guard let reanchor = try inspection.reanchors().first, let position = reanchor.effectivePosition else {
                throw HostError.coreUnavailable(
                    "the ledger gave a text for a re-anchor that it does not record as confirmed")
            }
            return CoreReanchorTextSummary(
                run: reanchor.run.text, newKeyID: reanchor.newKeyID.hex, effectivePosition: position,
                installation: installation.text, device: member.device.text, name: member.name, text: text)
        }
    }
}
