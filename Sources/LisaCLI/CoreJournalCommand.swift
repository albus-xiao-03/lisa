// `lisa core journal`: Core's evidence journal (R2 plan §6, R2-DEC-31). `verify` verifies every entry of the journal in
// the configured directory for this Core's dataset and compares it with the ledger's record of it; `start --replacing`
// begins a new journal in the configured directory, which must hold no entry, in place of the journal Core keeps, when
// that journal was lost or holds entries this Core did not write. A host begins Core's first journal by itself when it
// starts with `core.journalDirectory` configured. Core mode only.
//
// Privilege paths. Both run while no host runs: they hold the data directory's lock, are refused with code 4 while
// `lisa serve` runs, and refuse while a restore or the install of a tail has not finished. `verify` reads the database
// through a connection that cannot write, and reads the journal's directory; it writes nothing. `start --replacing`
// opens the database as a host opens it, records the new journal in one transaction of the ledger, and publishes its
// first entry, signed with the configured signing key; the old journal is neither read nor changed, and stays evidence.

import ArgumentParser
import Foundation
import LisaHost
import LisaRuntime

extension CoreCommand {
    struct Journal: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "journal",
            abstract: "Verify Core's evidence journal, or begin a new one in place of it (no host may be running).",
            discussion: """
                With core.journalDirectory configured, the host keeps Core's evidence journal there: signed entries \
                that record Core's trust transitions, revocations, deletions, fences, restores and live delivery \
                submissions, which neither a lost nor a rewound data volume takes along. Core does not start with a \
                journal that does not end where its ledger recorded.
                """,
            subcommands: [Verify.self, Start.self], defaultSubcommand: Verify.self)
    }
}

extension CoreCommand.Journal {
    struct Verify: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "verify",
            abstract: "Verify every entry of the evidence journal and compare it with Core's record of it.",
            discussion: """
                Exits with 1 when an entry does not verify, or when Core would not start with the journal.
                """)

        @OptionGroup var host: HostOptions

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let check = try CoreJournalSession.attempt { try LisaHost.verifyCoreJournal(settings: settings) }
            try host.output.emit(check) { CoreJournalText.check($0) }
            if let problem = check.problem {
                Output.error(problem)
                throw LisaExit.failure
            }
        }
    }

    struct Start: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "start",
            abstract: "Begin a new evidence journal in the configured directory in place of the journal Core keeps.",
            discussion: """
                Use it when Core's journal was lost, or holds entries this Core did not write, once you have found out \
                which copy of the dataset wrote them. Configure an empty directory on another volume as \
                core.journalDirectory first. The new journal's first entry names the old journal and the last entry \
                this Core wrote there; keep the old journal as evidence.
                """)

        @OptionGroup var host: HostOptions

        @Flag(name: .long, help: "Replace the journal Core keeps (required).")
        var replacing = false

        func validate() throws {
            guard replacing else {
                throw ValidationError(
                    "the host begins Core's first journal when it starts; `start --replacing` begins a new journal in "
                        + "place of the one Core keeps")
            }
        }

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let started = try CoreJournalSession.attempt {
                try LisaHost.startCoreJournal(settings: settings, secrets: HostSession.platform(mode: "cli").secrets)
            }
            try host.output.emit(started) { CoreJournalText.start($0) }
        }
    }
}

enum CoreJournalSession {
    /// Runs `body`, reporting its failure: code 4 while another Lisa runtime owns the data directory.
    static func attempt<Value>(_ body: () throws -> Value) throws -> Value {
        do {
            return try body()
        } catch let error as RuntimeError {
            if case .dataDirectoryInUse(let directory, let owner) = error {
                Output.error(
                    "the data directory \(directory) is owned by another Lisa runtime"
                        + (owner.map { " (\($0))" } ?? "")
                        + ": Core's evidence journal is verified or replaced while no host runs, so stop it first")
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

/// The human-readable forms of the journal commands' results.
enum CoreJournalText {
    static func check(_ check: CoreJournalCheckSummary) -> String {
        guard let journal = check.journal else {
            return "evidence journal: \(check.directory) holds no entry"
                + (check.recordedJournal.map { "; Core keeps journal \($0)" } ?? "")
        }
        var lines = [
            "verified: evidence journal \(journal) of dataset \(check.dataset) in \(check.directory), entries 1 to "
                + "\(check.sequence)",
            "last entry: \(check.sequence), digest \(check.digest ?? "?")"
                + (check.appendedAt.map { ", appended \(CoreRecoveryText.date($0))" } ?? "")
                + (check.cutPosition.map { "; it holds Core's facts through position \($0)" } ?? ""),
            "writers: \(check.writers); signed by " + check.signers.joined(separator: ", "),
            "events: "
                + check.events.sorted(by: { $0.key < $1.key }).map { "\($0.value) \($0.key)" }.joined(separator: ", "),
        ]
        if let replaces = check.replaces {
            lines.append("it replaced journal \(replaces) after entry \(check.replacesSequence ?? 0)")
        }
        if let recorded = check.recordedJournal {
            lines.append("Core recorded publishing entry \(check.recordedSequence ?? 0) of journal \(recorded)")
        } else {
            lines.append("Core keeps no journal")
        }
        return lines.joined(separator: "\n")
    }

    static func start(_ started: CoreJournalStartSummary) -> String {
        [
            "began evidence journal \(started.journal) in \(started.directory); it holds \(started.sequence) "
                + "entr\(started.sequence == 1 ? "y" : "ies")",
            "it replaces journal \(started.replaces), in which this Core recorded entry \(started.replacesSequence) "
                + "as its last: keep that journal as evidence",
        ].joined(separator: "\n")
    }
}
