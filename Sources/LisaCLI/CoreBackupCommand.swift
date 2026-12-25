// `lisa core backup` and `lisa core verify-backup`: a signed backup of Lisa Core's dataset, and its verification
// (R2 plan §6). Core mode only.
//
// Privilege paths. A backup is taken while no host runs: it holds the data directory's lock, reads the database through
// a connection that cannot write, and signs the manifest with Core's signing key from the configured secret store.
// While `lisa serve` runs it is refused with code 4. Verification reads only the backup and the anchor: the Core
// signing key named with `--signer`, or else the configured one.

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
        ].joined(separator: "\n")
    }

    static func check(_ check: CoreBackupCheck) -> String {
        [
            "verified: the backup of Core dataset \(check.backup.dataset) at position \(check.backup.position) "
                + "(epoch \(check.backup.epoch), roster version \(check.backup.rosterVersion))",
            "database: \(check.backup.database) (\(check.backup.bytes) bytes, SHA-256 \(check.backup.digest))",
            "signed by \(check.backup.signerKeyID), vouched for by \(check.anchorKeyID)",
            "members: \(check.activeMembers) active, \(check.revokedMembers) revoked",
        ].joined(separator: "\n")
    }
}
