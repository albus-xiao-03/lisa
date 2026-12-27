// `lisa core reanchor` and `lisa core reanchor-text`: re-anchoring Lisa Core after the loss of its signing key (R2 plan
// §6 "Lost signer"; R2-DEC-37, R2-DEC-38), and the text that each device verifies the re-anchor with. The run's review
// and release are `lisa core recovery`'s (CoreRecoveryCommand.swift). Core mode only.
//
// Privilege paths. Both subcommands run while no host runs: they hold the data directory's lock and are refused with
// code 4 while `lisa serve` runs. The re-anchor opens the database as a host opens it and holds it for review in one
// transaction of the ledger; it reads the configured signing key, which must be the new key, and signs nothing with
// it: the run's last release does. The text is read through a connection that cannot write and printed to standard
// output, for the owner to give one device out of band. It names a public key and a proof's digest, so it holds no
// secret, and it grants nothing at Core.

import ArgumentParser
import Foundation
import LisaHost
import LisaRuntime

extension CoreCommand {
    struct Reanchor: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "reanchor",
            abstract: "Re-anchor Core after the loss of its signing key, held for review (no host may be running).",
            discussion: """
                Only for a signing key whose private part is lost for good: devices then trust Core again only \
                through each one's re-anchor text. Configure a new P-256 key as Core's signing key first, then name \
                the lost key, Core's current signing key as `lisa core status` prints it. The run holds Core for \
                review as a restore does: admission closes, every device credential is retired, and until the review \
                releases the run the host starts in evidence-only mode. Review it with `lisa core recovery`: add any \
                other copy of the dataset that could start, fence it or attest that it is stopped, confirm the \
                inventory, which may name no copy, settle the deliveries and reminders, and release it. The release \
                opens the new key and signs the proof devices verify; then give each device its text with `lisa core \
                reanchor-text`. When Core keeps an evidence journal, the run reads it in core.journalDirectory first, \
                and records what it witnessed after the ledger's last entry, which the review checks; a journal that \
                cannot be read refuses the run, unless you re-anchor with --unwitnessed.
                """)

        @OptionGroup var host: HostOptions

        @Option(
            name: .customLong("lost-key"),
            help: ArgumentHelp(
                "The key ID of the lost signing key, Core's current signing key: 64 lower-case hexadecimal digits, as "
                    + "`lisa core status` prints it.", valueName: "key-id"))
        var lostKey: String

        @Flag(
            help: ArgumentHelp(
                "Re-anchor without reading the evidence journal Core keeps: nothing then witnesses whether the dataset "
                    + "committed or submitted more than this database holds, and Core begins a new journal once the "
                    + "review releases the run."))
        var unwitnessed = false

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let summary = try CoreReanchorSession.attempt {
                try LisaHost.reanchorCore(
                    settings: settings, secrets: HostSession.platform(mode: "cli").secrets, lostKey: lostKey,
                    unwitnessed: unwitnessed)
            }
            try host.output.emit(summary) { CoreReanchorText.reanchor($0) }
        }
    }

    struct ReanchorText: AsyncParsableCommand {
        // An installation ID may begin with "-": see `CoreCommand.Revoke`.
        static let configuration = CommandConfiguration(
            commandName: "reanchor-text",
            abstract: "Print the re-anchor text for one device, to give it out of band (no host may be running).",
            discussion: """
                Once the release of a re-anchor run has signed its proof, each device that is yours needs its own \
                text: enter it on that device, which fetches the proof from Core and checks it against the text \
                before it trusts the new key. Give each text only to its device. The text grants nothing at Core: \
                reauthorize the device with `lisa core recovery reauthorize` so that it can replace its credential.
                """, helpNames: [.long])

        @OptionGroup var host: HostOptions

        /// Every input that is not an option above, as written, so that an ID beginning with "-" or "--" is read too.
        @Argument(
            parsing: .allUnrecognized,
            help: ArgumentHelp(
                "The installation ID, as `lisa core devices` prints it. An ID that begins with `-` is read as "
                    + "written; after `--`, any ID is.", valueName: "installation"))
        var installation: [String] = []

        func run() async throws {
            let installation = try CoreSession.identifier(
                installation, command: "reanchor-text", noun: "installation", purpose: "re-anchor",
                listing: "lisa core devices")
            let settings = try CoreSession.coreSettings(host)
            let text = try CoreReanchorSession.attempt {
                try LisaHost.coreReanchorText(settings: settings, installation: installation)
            }
            try host.output.emit(text) { CoreReanchorText.text($0) }
        }
    }
}

/// How `lisa core reanchor` and `lisa core reanchor-text` reach Core: offline, through the data directory.
enum CoreReanchorSession {
    /// Runs `body`, reporting its failure: code 4 while another Lisa runtime owns the data directory.
    static func attempt<Value>(_ body: () throws -> Value) throws -> Value {
        do {
            return try body()
        } catch let error as RuntimeError {
            if case .dataDirectoryInUse(let directory, let owner) = error {
                Output.error(
                    "the data directory \(directory) is owned by another Lisa runtime"
                        + (owner.map { " (\($0))" } ?? "")
                        + ": Core is re-anchored while no host runs, so stop it first")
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

/// The human-readable forms of a re-anchor's results.
enum CoreReanchorText {
    static func reanchor(_ summary: CoreReanchorSummary) -> String {
        let review = summary.review
        var lines = [
            "re-anchor run \(review.restore) holds Core dataset \(summary.dataset) at its head, position "
                + "\(review.sourcePosition) (epoch \(review.sourceEpoch), roster version \(review.sourceRosterVersion))"
        ]
        if let reanchor = review.reanchor {
            lines.append(
                "Core signing key \(reanchor.lostKeyID) is recorded as lost; the configured key \(reanchor.newKeyID) "
                    + "replaces it once the review releases the run")
        }
        lines += [
            "held for review: \(review.heldScopes.joined(separator: ", ")); recovery epoch \(review.reservedEpoch) is "
                + "reserved for the review",
            "admission is closed and every device credential is retired; until the review releases the run, the host "
                + "starts in evidence-only mode: it publishes nothing, runs no source, delivery, reminder or "
                + "maintenance, and serves devices only to take their evidence",
        ]
        if let witness = review.witness { lines += CoreBackupText.witness(witness) }
        lines.append(
            "next: review the run with `lisa core recovery` and release it with `lisa core recovery release`; then "
                + "give each device its text with `lisa core reanchor-text <installation>`")
        return lines.joined(separator: "\n")
    }

    static func text(_ text: CoreReanchorTextSummary) -> String {
        [
            "the re-anchor text of installation \(text.installation) \"\(text.name)\" (device \(text.device)) for "
                + "re-anchor run \(text.run): Core signing key \(text.newKeyID) from position "
                + "\(text.effectivePosition)",
            "Give it to that device only, out of band, then reauthorize the installation with `lisa core recovery "
                + "reauthorize`:",
            text.text,
        ].joined(separator: "\n")
    }
}
