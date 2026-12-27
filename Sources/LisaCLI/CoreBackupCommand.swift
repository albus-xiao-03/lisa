// `lisa core backup`, `lisa core verify-backup` and `lisa core restore`: a signed backup of Lisa Core's dataset, its
// verification, and its restore, held for review (R2 plan §6). Core mode only.
//
// Privilege paths. A backup is taken while no host runs: it holds the data directory's lock, reads the database through
// a connection that cannot write, and signs the manifest with Core's signing key from the configured secret store.
// While `lisa serve` runs it is refused with code 4. Verification reads only the backup and the anchor: the Core
// signing key named with `--signer`, or else the configured one. A restore also runs while no host runs, holding the
// lock, and is refused with code 4 otherwise: its anchor is the configured signing key, which must have signed the
// backup, and it moves the database it replaces aside, never deleting it.

import ArgumentParser
import Foundation
import LisaHost
import LisaRuntime

extension CoreCommand {
    struct Backup: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "backup",
            abstract: "Back up Core's dataset with a manifest Core signs (no host may be running).",
            discussion: """
                The backup is one consistent copy of the database and a manifest beside it that binds the copy, its \
                tables, Core's recovery head, roster and signing keys, signed with Core's signing key. Keep the \
                backup away from the data directory, and note the signing key ID it prints: `lisa core \
                verify-backup` checks the backup against that key, and Core recovery restores it under a new \
                recovery epoch.
                """)

        @OptionGroup var host: HostOptions

        @Option(help: ArgumentHelp("The directory for the backup and its manifest.", valueName: "directory"))
        var output: String

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let summary: CoreBackupSummary
            do {
                summary = try LisaHost.backupCore(
                    settings: settings, secrets: HostSession.platform(mode: "cli").secrets,
                    to: URL(fileURLWithPath: (output as NSString).expandingTildeInPath))
            } catch let error as RuntimeError {
                if case .dataDirectoryInUse(let directory, let owner) = error {
                    Output.error(
                        "the data directory \(directory) is owned by another Lisa runtime"
                            + (owner.map { " (\($0))" } ?? "")
                            + ": a Core backup is taken while no host runs, so stop it first")
                } else {
                    Output.error(error.description)
                }
                throw LisaExit.dataDirectoryInUse
            } catch {
                Output.error(String(describing: error))
                throw LisaExit.failure
            }
            try host.output.emit(summary) { CoreBackupText.backup($0) }
        }
    }

    struct VerifyBackup: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "verify-backup",
            abstract: "Verify a Core backup against a Core signing key the owner holds.",
            discussion: """
                Verification checks the database file against the manifest, SQLite's integrity check, every table \
                and the signature, then establishes the backup's roster from the anchor as a device would. The \
                anchor is the signing key named with --signer, which must be the backup's signer or an earlier Core \
                signing key that the backup's signer-continuity statements chain to it; without --signer it is the \
                configured signing key. Nothing is changed.
                """)

        @OptionGroup var host: HostOptions

        @Argument(
            help: ArgumentHelp(
                "The backup's manifest (lisa-core-<dataset>-<time>.sqlite.manifest.json).", valueName: "manifest"))
        var manifest: String

        @Option(
            help: ArgumentHelp(
                "The key ID of the Core signing key that vouches for the backup, 64 hexadecimal digits, as "
                    + "`lisa core backup` and `lisa core status` print it (default: the configured signing key).",
                valueName: "key-id"))
        var signer: String?

        func run() async throws {
            // A named signer needs no configuration; otherwise the configured signing key is the anchor.
            var settings: HostSettings?
            if signer == nil { settings = try CoreSession.coreSettings(host) }
            let check: CoreBackupCheck
            do {
                check = try LisaHost.verifyCoreBackup(
                    manifest: URL(fileURLWithPath: (manifest as NSString).expandingTildeInPath),
                    signerKeyID: signer, settings: settings, secrets: HostSession.platform(mode: "cli").secrets)
            } catch {
                Output.error(String(describing: error))
                throw LisaExit.failure
            }
            try host.output.emit(check) { CoreBackupText.check($0) }
        }
    }

    struct Restore: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "restore",
            abstract: "Restore a Core backup, held for review (no host may be running).",
            discussion: """
                The backup is verified with the configured signing key, which must be the key that signed it, then \
                copied beside the database, held for review and renamed into place; the database it replaces is \
                moved aside, never deleted. A new restore needs a data directory without a database, or with the \
                database of the backup's dataset. Until a review releases the hold, the host starts in evidence-only \
                mode: it publishes nothing, runs no source, delivery, reminder or maintenance, and its v1 API answers \
                only the health check. A restore that stopped is finished by running `lisa core restore` again, with \
                or without the backup; one that has installed nothing can be abandoned with --abandon. A backup whose \
                ledger kept Core's evidence journal names it: the restore reads it in core.journalDirectory first, \
                and records what it witnessed after the backup was taken, which the review checks; a journal that \
                cannot be read refuses the restore, unless the owner restores with --unwitnessed.
                """)

        @OptionGroup var host: HostOptions

        @Argument(
            help: ArgumentHelp(
                "The backup's manifest (lisa-core-<dataset>-<time>.sqlite.manifest.json); omit it to finish a "
                    + "restore that stopped.", valueName: "manifest"))
        var manifest: String?

        @Flag(help: "Abandon a restore that stopped before it installed anything.")
        var abandon = false

        @Flag(
            help: ArgumentHelp(
                "Restore without reading the evidence journal the backup names: nothing then witnesses what the "
                    + "dataset committed and submitted after the backup was taken, and Core begins a new journal once "
                    + "the review releases the restore."))
        var unwitnessed = false

        func validate() throws {
            if abandon, manifest != nil { throw ValidationError("--abandon takes no manifest") }
            if abandon, unwitnessed { throw ValidationError("--abandon takes no --unwitnessed") }
        }

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            if abandon {
                let abandonment = try Self.attempt { try LisaHost.abandonCoreRestore(settings: settings) }
                try host.output.emit(abandonment) { CoreBackupText.abandonment($0) }
                return
            }
            let backup = manifest.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            let summary = try Self.attempt {
                try LisaHost.restoreCore(
                    settings: settings, secrets: HostSession.platform(mode: "cli").secrets, manifest: backup,
                    unwitnessed: unwitnessed)
            }
            try host.output.emit(summary) { CoreBackupText.restore($0) }
        }

        /// Runs `body`, reporting its failure: code 4 while another Lisa runtime owns the data directory.
        static func attempt<Value>(_ body: () throws -> Value) throws -> Value {
            do {
                return try body()
            } catch let error as RuntimeError {
                if case .dataDirectoryInUse(let directory, let owner) = error {
                    Output.error(
                        "the data directory \(directory) is owned by another Lisa runtime"
                            + (owner.map { " (\($0))" } ?? "")
                            + ": a Core restore runs while no host runs, so stop it first")
                } else {
                    Output.error(error.description)
                }
                throw LisaExit.dataDirectoryInUse
            } catch {
                Output.error(String(describing: error))
                throw LisaExit.failure
            }
        }
    }
}

/// The human-readable forms of backup results.
enum CoreBackupText {
    static func backup(_ summary: CoreBackupSummary) -> String {
        [
            "backed up Core dataset \(summary.dataset) at position \(summary.position) "
                + "(epoch \(summary.epoch), roster version \(summary.rosterVersion), schema \(summary.schemaVersion))",
            "database: \(summary.database) (\(summary.bytes) bytes, SHA-256 \(summary.digest))",
            "manifest: \(summary.manifest)",
            "signed by Core signing key \(summary.signerKeyID)",
        ].joined(separator: "\n") + journal(summary)
    }

    /// The line naming the journal prefix a backup relates to, when its ledger keeps an evidence journal.
    static func journal(_ summary: CoreBackupSummary) -> String {
        guard let journal = summary.journal, let sequence = summary.journalSequence else { return "" }
        return "\nevidence journal: \(journal), through entry \(sequence) when the backup was taken"
    }

    static func check(_ check: CoreBackupCheck) -> String {
        [
            "verified: the backup of Core dataset \(check.backup.dataset) at position \(check.backup.position) "
                + "(epoch \(check.backup.epoch), roster version \(check.backup.rosterVersion))",
            "database: \(check.backup.database) (\(check.backup.bytes) bytes, SHA-256 \(check.backup.digest))",
            "signed by \(check.backup.signerKeyID), vouched for by \(check.anchorKeyID)",
            "members: \(check.activeMembers) active, \(check.revokedMembers) revoked",
        ].joined(separator: "\n") + journal(check.backup)
    }

    static func restore(_ summary: CoreRestoreSummary) -> String {
        [
            (summary.resumed ? "finished restoring" : "restored") + " Core dataset \(summary.dataset) from the "
                + "backup at position \(summary.sourcePosition) (epoch \(summary.sourceEpoch), roster version "
                + "\(summary.sourceRosterVersion))",
            "backup: \(summary.manifest), signed by Core signing key \(summary.signerKeyID)",
            "restore: \(summary.restore), recorded in \(summary.record)",
            summary.previousDatabase.map { "the database it replaced was moved to \($0)" }
                ?? "the data directory held no database",
            "held for review: \(summary.heldScopes.joined(separator: ", ")); recovery epoch \(summary.reservedEpoch) "
                + "is reserved for the review",
            "until a review releases the hold, the host starts in evidence-only mode: it publishes nothing, runs no "
                + "source, delivery, reminder or maintenance, and its v1 API answers only the health check",
        ]
        .joined(separator: "\n") + (summary.witness.map { "\n" + witness($0).joined(separator: "\n") } ?? "")
    }

    /// What Core's evidence journal witnessed of a restore's backup, or after the ledger's last entry for a re-anchor
    /// run, as lines.
    static func witness(_ witness: CoreRestoreWitnessSummary) -> [String] {
        let journal = witness.journal ?? "?"
        let run = witness.reanchorRun
        switch witness.mode {
        case "journal":
            let events = witness.events.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }
            let prefix = run ? "the ledger's last entry" : "the backup's prefix"
            let after = run ? "the ledger's last entry" : "the backup's cut"
            let readAt = witness.readAt.map { " at \(CoreRecoveryText.date($0))" } ?? ""
            let witnessed = events.isEmpty ? "nothing" : events.joined(separator: ", ")
            var lines = [
                "evidence journal \(journal): \(prefix) is entry \(witness.prefixSequence ?? 0), and the review read "
                    + "it through entry \(witness.headSequence ?? 0)\(readAt)",
                "witnessed after \(after): \(witnessed)",
            ]
            if witness.submissions > 0 {
                let attempts = "\(witness.submissions) attempt\(witness.submissions == 1 ? "" : "s")"
                let deliveries = "\(witness.deliveries) deliver\(witness.deliveries == 1 ? "y" : "ies")"
                lines.append(
                    "witnessed submissions: \(attempts) of \(deliveries); the settlement makes those the database "
                        + "holds open outcome unknown, never resent")
            }
            return lines + witness.unheld.map { "not held: \($0)" }
        case "unwitnessed" where run:
            return [
                "evidence journal \(journal): not read, by the owner's choice: nothing witnessed whether the dataset "
                    + "committed or submitted more than this database holds; Core begins a new journal, which names "
                    + "it as replaced, once the review releases the run"
            ]
        case "unwitnessed":
            return [
                "evidence journal \(journal): not read, by the owner's choice: nothing witnessed what the dataset "
                    + "committed and submitted after the backup was taken; Core begins a new journal, which names it "
                    + "as replaced, once the review releases the restore"
            ]
        case _ where run:
            return [
                "evidence journal: Core's ledger keeps none, so nothing witnessed whether the dataset committed or "
                    + "submitted more than this database holds"
            ]
        default:
            return [
                "evidence journal: the backup's ledger kept none, so nothing witnessed what the dataset committed "
                    + "and submitted after the backup was taken"
            ]
        }
    }

    static func abandonment(_ abandonment: CoreRestoreAbandonment) -> String {
        (["abandoned restore \(abandonment.restore) of \(abandonment.manifest), recorded in \(abandonment.record)"]
            + abandonment.staged.map { "kept: \($0)" }).joined(separator: "\n")
    }
}
