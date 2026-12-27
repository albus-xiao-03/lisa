// `lisa core recovery`, `lisa core fence` and `lisa core admission`: the owner's review of a Core restore, which releases
// it once every other copy of the dataset is fenced and its tail imported (R2 plan §6, §8 item 5); the fence of such a
// copy, run at that copy; and the owner's opening and closing of ordinary admission (R2-DEC-29, R2-DEC-30). After the
// release the owner reauthorizes each returning device, whose evidence the listing shows (R2-DEC-33). A re-anchor run
// (`lisa core reanchor`, CoreReanchorCommand.swift) is reviewed and released here as a restore is, with the two
// differences R2-DEC-37 states: its inventory may name no copy, and an attestation settles a copy. Core mode only.
//
// Privilege paths. Every subcommand runs while no host runs: it holds the data directory's lock, is refused with code 4
// while `lisa serve` runs, and refuses while a restore or the install of a tail has not finished. A step that changes
// the review opens the database as a host opens it and records its effect in one transaction of the ledger; the
// listing and a request drawn again read through a connection that cannot write. The release signs Core's recovery
// head with the configured signing key, and a fence signs its tail and statement with the copy's own current key. A
// fence request is owner text that the owner carries to the copy: it asks that copy to stop for good, and grants
// nothing else.

import ArgumentParser
import Foundation
import LisaAPIContract
import LisaHost
import LisaRuntime

extension CoreCommand {
    struct Recovery: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "recovery",
            abstract: "Review a restore of Core so that it can be released (no host may be running).",
            discussion: """
                A restore holds Core until its review is complete. Add every other copy of the dataset that could \
                start to the inventory, and carry each copy's fence request to it: `lisa core fence` there stops the \
                copy for good and writes its tail and statement. Import each tail here, confirm the inventory, settle \
                the deliveries and reminders the restore holds, then release it. The last release confirms Core's new \
                recovery epoch, and the host serves again from its next start; admission stays closed until you open \
                it with `lisa core admission open`. The restore retired every device's credential: each device \
                reports its evidence, and once you reauthorize it after the release it replaces its credential. A \
                re-anchor run (`lisa core reanchor`) is reviewed and released the same way, except that its \
                inventory may name no copy, and a copy attested stopped is settled, since it holds only the lost key.
                """,
            subcommands: [
                List.self, AddCopy.self, Request.self, Attest.self, ConfirmInventory.self, SettleDeliveries.self,
                ImportTail.self, Release.self, Reauthorize.self,
            ], defaultSubcommand: List.self)
    }

    struct Fence: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "fence",
            abstract: "Fence this copy of Core's dataset for a restore's review and write its tail (no host may be "
                + "running).",
            discussion: """
                Run it at the copy that the fence request names, with that copy's configuration and signing key. The \
                fence stops the copy for good: no host opens it again. Its tail, a backup of the fenced database, and \
                the statement beside it go into the output directory; carry them to the restored Core and run `lisa \
                core recovery import-tail <statement>` there. Running it again for the same request writes a new tail \
                and statement, should the first be lost.
                """)

        @OptionGroup var host: HostOptions

        @Argument(
            help: ArgumentHelp(
                "The fence request (lisa-fence:1:…), as `lisa core recovery add-copy` printed it.",
                valueName: "request"))
        var request: String

        @Option(
            help: ArgumentHelp(
                "The directory for the tail and its statement, outside the data directory.", valueName: "directory"))
        var output: String

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let fence = try CoreRecoverySession.attempt {
                try LisaHost.fenceCoreCopy(
                    settings: settings, secrets: HostSession.platform(mode: "cli").secrets, request: request,
                    to: URL(fileURLWithPath: (output as NSString).expandingTildeInPath))
            }
            try host.output.emit(fence) { CoreRecoveryText.fence($0) }
        }
    }

    struct Admission: AsyncParsableCommand {
        enum Change: String, CaseIterable, ExpressibleByArgument {
            case open
            case close
        }

        static let configuration = CommandConfiguration(
            commandName: "admission",
            abstract: "Open or close the admission of new devices (no host may be running).",
            discussion: """
                While admission is closed, no invitation is created and no device enrolls or is introduced. A restore \
                closes it; it opens only once no restore holds Core and the review has made its coverage complete. It \
                can be closed at any time.
                """)

        @OptionGroup var host: HostOptions

        @Argument(help: ArgumentHelp("open or close.", valueName: "open|close"))
        var change: Change

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let admission = try CoreRecoverySession.attempt {
                try LisaHost.setCoreAdmission(settings: settings, open: change == .open)
            }
            try host.output.emit(admission) { CoreRecoveryText.admission($0) }
        }
    }
}

extension CoreCommand.Recovery {
    struct List: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "list",
            abstract: "List every restore of this Core with its review, newest first, and this copy's fences.")

        @OptionGroup var host: HostOptions

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let listing = try CoreRecoverySession.attempt { try LisaHost.coreRecoveryListing(settings: settings) }
            try host.output.emit(listing) { CoreRecoveryText.listing($0) }
        }
    }

    struct AddCopy: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "add-copy",
            abstract: "Add a copy of the dataset that could start to the inventory, and print its fence request.",
            discussion: """
                Name every copy that could start: another machine that ran this Core, a copy of its data directory, \
                or a database that a restore moved aside. Carry the fence request to the copy and run `lisa core \
                fence` there. Adding a copy withdraws the confirmation of the inventory and the settlement of the \
                deliveries, which you give again with the copy in view.
                """)

        @OptionGroup var host: HostOptions

        @Option(
            help: ArgumentHelp(
                "The copy's name, 1–64 bytes on one line. A name that begins with `-` is given as `--name=-…`.",
                valueName: "name"))
        var name: String

        @Option(help: CoreRecoverySession.restoreHelp)
        var restore: String?

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let request = try CoreRecoverySession.attempt {
                try LisaHost.addCoreRecoveryCopy(settings: settings, name: name, restore: restore)
            }
            try host.output.emit(request) { CoreRecoveryText.request($0, added: true) }
        }
    }

    struct Request: AsyncParsableCommand {
        // A copy ID may begin with "-", as an installation ID may: see `CoreCommand.Revoke`.
        static let configuration = CommandConfiguration(
            commandName: "request", abstract: "Print a copy's fence request again: it is the same request.",
            helpNames: [.long])

        @OptionGroup var host: HostOptions

        /// Every input that is not an option above, as written, so that an ID beginning with "-" or "--" is read too.
        @Argument(parsing: .allUnrecognized, help: CoreRecoverySession.copyHelp)
        var copy: [String] = []

        func run() async throws {
            let copy = try CoreRecoverySession.copyID(copy, command: "request")
            let settings = try CoreSession.coreSettings(host)
            let request = try CoreRecoverySession.attempt {
                try LisaHost.coreFenceRequest(settings: settings, copy: copy)
            }
            try host.output.emit(request) { CoreRecoveryText.request($0, added: false) }
        }
    }

    struct Attest: AsyncParsableCommand {
        // A copy ID may begin with "-": see `CoreCommand.Revoke`.
        static let configuration = CommandConfiguration(
            commandName: "attest",
            abstract: "Record that a copy which cannot be fenced is stopped and cannot start.",
            discussion: """
                An attestation shows why a copy cannot be fenced, for example a machine that was destroyed. It \
                cannot prove what the copy did, so for a restore it releases nothing: a release still needs every \
                copy fenced. For a re-anchor run it settles the copy, which holds only the lost key and so cannot \
                extend the signed history.
                """, helpNames: [.long])

        @OptionGroup var host: HostOptions

        @Option(
            help: ArgumentHelp(
                "What you attest, 1–1024 bytes on one line. Text that begins with `-` is given as "
                    + "`--attestation=-…`.", valueName: "text"))
        var attestation: String

        /// Every input that is not an option above, as written, so that an ID beginning with "-" or "--" is read too.
        @Argument(parsing: .allUnrecognized, help: CoreRecoverySession.copyHelp)
        var copy: [String] = []

        func run() async throws {
            let copy = try CoreRecoverySession.copyID(copy, command: "attest")
            let settings = try CoreSession.coreSettings(host)
            let attested = try CoreRecoverySession.attempt {
                try LisaHost.attestCoreRecoveryCopy(settings: settings, copy: copy, attestation: attestation)
            }
            try host.output.emit(attested) { CoreRecoveryText.attestation($0) }
        }
    }

    struct ConfirmInventory: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "confirm-inventory",
            abstract: "Confirm that the inventory names every copy of the dataset that could start.")

        @OptionGroup var host: HostOptions

        @Option(help: CoreRecoverySession.restoreHelp)
        var restore: String?

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let review = try CoreRecoverySession.attempt {
                try LisaHost.confirmCoreRecoveryInventory(settings: settings, restore: restore)
            }
            try host.output.emit(review) { CoreRecoveryText.confirmed($0) }
        }
    }

    struct SettleDeliveries: AsyncParsableCommand {
        enum Choice: String, CaseIterable, ExpressibleByArgument {
            case cancelOpen = "cancel-open"
            case resumeOpen = "resume-open"
        }

        static let configuration = CommandConfiguration(
            commandName: "settle-deliveries",
            abstract: "Settle the deliveries and reminders the restore holds: the last step before the release.",
            discussion: """
                A copy that the restore replaced may have sent a delivery or fired a reminder that the restored Core \
                still holds open, and nothing in its history shows it. Settle them once the inventory is confirmed and \
                every copy in it is fenced and its tail imported. cancel-open closes every delivery still open, as \
                outcome unknown where an attempt may have submitted it, and suppresses every reminder already due. \
                resume-open states that no copy the restore replaced could have sent them: they stay as they are, and \
                the host handles them as after any downtime when it starts. For a re-anchor run, settle them once \
                every copy in its inventory is fenced or attested stopped.
                """)

        @OptionGroup var host: HostOptions

        @Argument(help: ArgumentHelp("cancel-open or resume-open.", valueName: "settlement"))
        var settlement: Choice

        @Option(help: CoreRecoverySession.restoreHelp)
        var restore: String?

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let choice: CoreRecoverySettlement = settlement == .cancelOpen ? .cancelOpen : .resumeOpen
            let settled = try CoreRecoverySession.attempt {
                try LisaHost.settleCoreDeliveries(settings: settings, settlement: choice, restore: restore)
            }
            try host.output.emit(settled) { CoreRecoveryText.settled($0) }
        }
    }

    struct ImportTail: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "import-tail",
            abstract: "Import a fenced copy's tail, by its fence statement, into the restore's review.",
            discussion: """
                The statement and the tail beside it are verified against this Core. A tail that this Core's history \
                holds settles its copy where it stands. A tail whose history holds this Core's is installed in its \
                place: copied beside the database, held, and renamed into place, with the database it replaces moved \
                aside, never deleted. A tail whose history competes with this Core's is refused, and the fork is \
                recorded. An install that stopped is finished by running `lisa core recovery import-tail` again, with \
                or without the statement; one that has replaced nothing can be abandoned with --abandon.
                """)

        @OptionGroup var host: HostOptions

        @Argument(
            help: ArgumentHelp(
                "The fence statement (<tail database>.fence.json); omit it to finish an install that stopped.",
                valueName: "statement"))
        var statement: String?

        @Flag(help: "Abandon an install that stopped before it replaced anything.")
        var abandon = false

        func validate() throws {
            if abandon, statement != nil { throw ValidationError("--abandon takes no statement") }
        }

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            if abandon {
                let abandonment = try CoreRecoverySession.attempt {
                    try LisaHost.abandonCoreTailImport(settings: settings)
                }
                try host.output.emit(abandonment) { CoreRecoveryText.abandonment($0) }
                return
            }
            let named = statement.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            let imported = try CoreRecoverySession.attempt {
                try LisaHost.importCoreTail(settings: settings, statement: named)
            }
            try host.output.emit(imported) { CoreRecoveryText.imported($0) }
        }
    }

    struct Release: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "release",
            abstract: "Release a restore whose review is complete; the last release confirms Core's new epoch.",
            discussion: """
                A release needs a complete chain: the inventory confirmed, every copy in it fenced and its tail \
                imported, and the deliveries and reminders settled. Once no restore holds Core, the release confirms \
                the recovery epoch reserved for the review, signed with the configured signing key, and the host \
                serves again from its next start. Admission stays closed until you open it. A re-anchor run's \
                release opens the configured signing key, the run's new key, where the lost key ends, and signs the \
                proof that `lisa core reanchor-text` gives each device.
                """)

        @OptionGroup var host: HostOptions

        @Option(help: CoreRecoverySession.restoreHelp)
        var restore: String?

        func run() async throws {
            let settings = try CoreSession.coreSettings(host)
            let release = try CoreRecoverySession.attempt {
                try LisaHost.releaseCoreRestore(
                    settings: settings, secrets: HostSession.platform(mode: "cli").secrets, restore: restore)
            }
            try host.output.emit(release) { CoreRecoveryText.release($0) }
        }
    }
}

extension CoreCommand.Recovery {
    struct Reauthorize: AsyncParsableCommand {
        // An installation ID may begin with "-": see `CoreCommand.Revoke`.
        static let configuration = CommandConfiguration(
            commandName: "reauthorize",
            abstract: "Reauthorize a returning device after the release, so that it can replace its credential.",
            discussion: """
                A restore or a re-anchor run retired every device's credential. Once the restore or run that \
                installed this Core is released, reauthorize each device that is yours and that you still use: it \
                then replaces its credential, once it has reported its evidence and, after a re-anchor, installed \
                its text. A reauthorization grants nothing else. Revoke a device you do not recognize with `lisa \
                core revoke` instead.
                """, helpNames: [.long])

        @OptionGroup var host: HostOptions

        /// Every input that is not an option above, as written, so that an ID beginning with "-" or "--" is read too.
        @Argument(
            parsing: .allUnrecognized,
            help: ArgumentHelp(
                "The installation ID, as `lisa core recovery` prints it. An ID that begins with `-` is read as "
                    + "written; after `--`, any ID is.", valueName: "installation"))
        var installation: [String] = []

        func run() async throws {
            let installation = try CoreSession.identifier(
                installation, command: "recovery reauthorize", noun: "installation", purpose: "reauthorize",
                listing: "lisa core recovery")
            let settings = try CoreSession.coreSettings(host)
            let reauthorized = try CoreRecoverySession.attempt {
                try LisaHost.reauthorizeCoreInstallation(settings: settings, installation: installation)
            }
            try host.output.emit(reauthorized) { CoreRecoveryText.reauthorization($0) }
        }
    }
}

/// How `lisa core recovery`, `fence` and `admission` reach Core: offline, through the data directory.
enum CoreRecoverySession {
    static let restoreHelp = ArgumentHelp(
        "The restore or re-anchor run, as `lisa core recovery` prints it (default: the newest that holds Core). An ID "
            + "that begins with `-` is given as `--restore=-…`.", valueName: "restore")

    static let copyHelp = ArgumentHelp(
        "The copy's ID, as `lisa core recovery` prints it. An ID that begins with `-` is read as written; after `--`, "
            + "any ID is.", valueName: "copy")

    /// Runs `body`, reporting its failure: code 4 while another Lisa runtime owns the data directory.
    static func attempt<Value>(_ body: () throws -> Value) throws -> Value {
        do {
            return try body()
        } catch let error as RuntimeError {
            if case .dataDirectoryInUse(let directory, let owner) = error {
                Output.error(
                    "the data directory \(directory) is owned by another Lisa runtime"
                        + (owner.map { " (\($0))" } ?? "")
                        + ": Core's recovery runs while no host runs, so stop it first")
            } else {
                Output.error(error.description)
            }
            throw LisaExit.dataDirectoryInUse
        } catch {
            Output.error(String(describing: error))
            throw LisaExit.failure
        }
    }

    /// The one copy ID among the inputs of `lisa core recovery <command>` that it does not recognize as options: 22
    /// base64url characters, as `lisa core recovery` prints it. The `--` that ends the options is not an input.
    static func copyID(_ inputs: [String], command: String) throws -> String {
        let values = inputs.filter { $0 != "--" }
        guard let value = values.first else {
            Output.error("name the copy, by its ID as `lisa core recovery` prints it")
            throw LisaExit.failure
        }
        guard values.count == 1 else {
            Output.error(
                "`lisa core recovery \(command)` takes one copy ID and the options that `--help` lists, but it was "
                    + "given \(values.count) other inputs")
            throw LisaExit.failure
        }
        guard value.count == 22, value.allSatisfy(CoreSession.isIdentifierCharacter) else {
            Output.error("a copy ID is 22 base64url characters, as `lisa core recovery` prints it")
            throw LisaExit.failure
        }
        return value
    }
}

/// The human-readable forms of the review's documents.
enum CoreRecoveryText {
    static func listing(_ listing: CoreRecoveryListing) -> String {
        var lines = ["Lisa Core dataset \(listing.dataset)"]
        if listing.reviews.isEmpty { lines.append("no restore of this dataset is recorded") }
        for review in listing.reviews { lines += self.review(review) }
        if let devices = listing.devices { lines += self.devices(devices) }
        if !listing.fences.isEmpty { lines.append("fences of this copy:") }
        for fence in listing.fences {
            let consumed = fence.consumedBy.map { restore in
                "consumed by restore \(restore)" + (fence.consumedAt.map { " at \(date($0))" } ?? "")
            }
            lines.append(
                "  fenced at position \(fence.position) at \(date(fence.fencedAt)) for restore \(fence.restore) as "
                    + "copy \(fence.copy): " + (consumed ?? "this copy never writes again"))
        }
        return lines.joined(separator: "\n")
    }

    /// A review as lines: the restore or re-anchor run, then its inventory, settlement and what is outstanding,
    /// indented.
    static func review(_ review: CoreRecoveryReviewSummary) -> [String] {
        let run = review.reanchor != nil
        let name = (run ? "re-anchor run " : "restore ") + review.restore
        var cut =
            "backup taken \(date(review.sourceCreatedAt)) at position \(review.sourcePosition) (epoch "
            + "\(review.sourceEpoch), roster version \(review.sourceRosterVersion))"
        if let reanchor = review.reanchor {
            cut =
                "Core signing key \(reanchor.lostKeyID), lost, replaced by \(reanchor.newKeyID)"
                + (reanchor.effectivePosition.map { " from position \($0)" } ?? "") + "; held at position "
                + "\(review.sourcePosition) (epoch \(review.sourceEpoch), roster version \(review.sourceRosterVersion))"
        }
        guard !review.released else {
            let released = review.coverage.compactMap(\.releasedAt).max().map { " at \(date($0))" } ?? ""
            let basis = review.coverage.compactMap(\.basis).first.map { ": \($0)" } ?? ""
            return ["\(name): released\(released)\(basis); \(cut)"]
        }
        var lines = [
            "\(name): holds \(review.heldScopes.joined(separator: ", ")) since "
                + "\(date(review.restoredAt)); \(cut); reserved epoch \(review.reservedEpoch)",
            "  inventory: "
                + (review.inventoryConfirmedAt.map { "confirmed complete at \(date($0))" } ?? "not confirmed"),
        ]
        lines += review.copies.map { "  " + copy($0, run: run) }
        lines.append(
            "  deliveries and reminders: "
                + (review.deliverySettlement.map { settlement in
                    "settled as \(settlement)" + (review.deliverySettledAt.map { " at \(date($0))" } ?? "")
                } ?? "not settled"))
        if let witness = review.witness {
            lines += CoreBackupText.witness(witness).filter { !$0.hasPrefix("not held: ") }.map { "  " + $0 }
        }
        lines.append("  " + outstanding(review.outstanding, run: run))
        return lines
    }

    /// The devices' recovery after the restore that installed this Core: each installation, then each report.
    static func devices(_ devices: CoreRecoveryDevicesSummary) -> [String] {
        let note =
            devices.contained
            ? " Core is contained: a device's evidence after the release shows history it lacks, so admission stays "
                + "closed and no credential is replaced"
            : devices.installations.isEmpty ? " no device is in Core's roster" : ""
        let run = devices.reanchorRun ? "re-anchor run" : "restore"
        var lines = ["devices after \(run) \(devices.restore) (\(devices.state)):" + note]
        for entry in devices.installations {
            var parts = [entry.status]
            if entry.revokedByEvidence { parts.append("revoked in a roster a device reported") }
            if entry.status == "active", !entry.revokedByEvidence {
                parts.append(entry.credentialRetired ? "credential retired by the \(run)" : "credential in use")
            }
            parts.append(entry.evidenceReports == 1 ? "1 evidence report" : "\(entry.evidenceReports) evidence reports")
            if let at = entry.reauthorizedAt { parts.append("reauthorized at \(date(at))") }
            if let at = entry.replacedAt { parts.append("credential replaced at \(date(at))") }
            lines.append("  installation \(entry.installation) \"\(entry.name)\": " + parts.joined(separator: "; "))
        }
        for report in devices.evidence {
            lines.append("  " + evidence(report))
        }
        return lines
    }

    /// One evidence report, by what its facts say of the history.
    static func evidence(_ report: CoreDeviceEvidenceSummary) -> String {
        var facts = [String]()
        if let version = report.rosterVersion, let state = report.rosterState {
            facts.append("roster version \(version) \(state)")
        }
        let receipts = [
            ("held", report.receiptsHeld), ("beyond the history", report.receiptsBeyond),
            ("in conflict with it", report.receiptsConflict), ("unverified", report.receiptsUnverified),
        ].filter { $0.1 > 0 }.map { "\($0.1) \($0.0)" }
        facts.append(receipts.isEmpty ? "no receipts" : "receipts: " + receipts.joined(separator: ", "))
        if report.pending > 0 {
            facts.append(
                (report.pending == 1 ? "1 operation" : "\(report.pending) operations")
                    + " possibly submitted without a receipt, \(report.pendingDecided) decided")
        }
        return "evidence from installation \(report.installation) at \(date(report.receivedAt))"
            + (report.afterRelease ? ", after the release" : "") + (report.contained ? ", which contained Core" : "")
            + ": " + facts.joined(separator: "; ")
    }

    /// A copy in the inventory of a restore, or of a re-anchor run when `run`, in words.
    static func copy(_ copy: CoreRecoveryCopySummary, run: Bool = false) -> String {
        let head = "copy \(copy.copy) \"\(copy.name)\": "
        switch copy.state {
        case "fenced":
            let relation = copy.tailRelation == "extends" ? "installed in place of the restored history" : "a prefix"
            return head + "fenced; its tail at position \(copy.tailPosition.map(String.init) ?? "?") is \(relation)"
                + (copy.settledAt.map { ", imported at \(date($0))" } ?? "")
        case "attested":
            return head + "attested" + (copy.attestedAt.map { " at \(date($0))" } ?? "")
                + (copy.attestation.map { ": \($0)" } ?? "")
                + (run ? " (settled: it holds only the lost key)" : " (an attestation settles nothing)")
        default:
            return head + (run ? "neither fenced nor attested stopped" : "not fenced")
        }
    }

    /// What keeps a release of a restore, or of a re-anchor run when `run`, from taking effect, or that nothing does.
    static func outstanding(_ outstanding: [String], run: Bool = false) -> String {
        outstanding.isEmpty
            ? "nothing is outstanding: `lisa core recovery release` releases the " + (run ? "re-anchor run" : "restore")
            : "outstanding: " + outstanding.joined(separator: "; ")
    }

    static func request(_ request: CoreFenceRequestSummary, added: Bool) -> String {
        let copy = "copy \(request.copy) \"\(request.name)\""
        let name = (request.reanchorRun ? "re-anchor run " : "restore ") + request.restore
        return [
            added
                ? "added \(copy) to the inventory of \(name)"
                : "the fence request of \(copy) in the inventory of \(name)",
            "Carry this fence request to the copy and run `lisa core fence <request> --output <directory>` there, with "
                + "that copy's configuration"
                + (request.reanchorRun
                    ? "; a copy that cannot be fenced is settled once you attest that it is stopped with `lisa core "
                        + "recovery attest`:"
                    : ":"),
            request.request,
        ].joined(separator: "\n")
    }

    static func attestation(_ attested: CoreRecoveryAttestationSummary) -> String {
        attested.reanchorRun
            ? "recorded for re-anchor run \(attested.restore): " + copy(attested.copy, run: true)
            : "recorded for restore \(attested.restore): " + copy(attested.copy)
                + "; the release still needs the copy fenced"
    }

    static func confirmed(_ review: CoreRecoveryReviewSummary) -> String {
        let count = review.copies.count
        let run = review.reanchor != nil
        return [
            "the inventory of \(run ? "re-anchor run" : "restore") \(review.restore) is confirmed complete: \(count) "
                + (count == 1 ? "copy" : "copies"),
            outstanding(review.outstanding, run: run),
        ].joined(separator: "\n")
    }

    static func settled(_ settled: CoreDeliverySettlementSummary) -> String {
        let effect =
            settled.settlement == "cancel_open"
            ? "\(settled.deliveriesCancelled) deliveries cancelled, \(settled.deliveriesOutcomeUnknown) outcome "
                + "unknown and never resent, \(settled.remindersSuppressed) reminders already due suppressed"
            : "they stay as they are, and the host handles them as after any downtime when it starts"
        let run = settled.review.reanchor != nil
        var lines = [
            "settled the deliveries and reminders of \(run ? "re-anchor run" : "restore") \(settled.review.restore) "
                + "as \(settled.settlement): " + effect
        ]
        if settled.witnessedOutcomeUnknown + settled.witnessedClosed + settled.witnessedAbsent > 0 {
            lines.append(
                "deliveries the evidence journal witnessed being submitted after "
                    + (run ? "the ledger's last entry: " : "the backup was taken: ")
                    + "\(settled.witnessedOutcomeUnknown) outcome unknown and never resent, \(settled.witnessedClosed) "
                    + "closed already, \(settled.witnessedAbsent) not in this database")
        }
        lines.append(outstanding(settled.review.outstanding, run: run))
        return lines.joined(separator: "\n")
    }

    static func imported(_ imported: CoreTailImportSummary) -> String {
        var lines = [String]()
        if imported.relation == "extends" {
            lines.append(
                (imported.resumed ? "finished installing" : "installed") + " the tail of copy \(imported.copy) "
                    + "\"\(imported.name)\" at position \(imported.tailPosition) in place of the restored database")
            lines.append(
                imported.previousDatabase.map { "the database it replaced was moved to \($0)" }
                    ?? "the database it replaced was moved aside by an earlier run")
            if let record = imported.record { lines.append("install recorded in \(record)") }
        } else {
            lines.append(
                "the tail of copy \(imported.copy) \"\(imported.name)\" at position \(imported.tailPosition) is a "
                    + "prefix of this Core's history: it settles the copy, and nothing was installed")
        }
        lines.append(outstanding(imported.outstanding))
        return lines.joined(separator: "\n")
    }

    static func abandonment(_ abandonment: CoreTailAbandonment) -> String {
        ([
            "abandoned the install of the tail of copy \(abandonment.copy) \"\(abandonment.name)\" from "
                + "\(abandonment.statement), recorded in \(abandonment.record)"
        ] + abandonment.staged.map { "kept: \($0)" }).joined(separator: "\n")
    }

    static func release(_ release: CoreRecoveryReleaseSummary) -> String {
        let reanchor = release.review.reanchor
        let run = reanchor == nil ? "restore" : "re-anchor run"
        var lines = ["released \(run) \(release.review.restore): \(release.basis)"]
        if let epoch = release.confirmedEpoch {
            lines.append(
                "confirmed recovery epoch \(epoch)"
                    + (release.confirmation.map { ", confirmation \($0)" } ?? "")
                    + (release.epochStart.map { ", from position \($0)" } ?? "")
                    + (reanchor == nil ? ": no restore holds Core now" : ": no review holds Core now")
                    + ", and the host serves again from its next start")
            if let reanchor {
                lines.append(
                    "Core signing key \(reanchor.newKeyID) replaces lost key \(reanchor.lostKeyID)"
                        + (reanchor.effectivePosition.map { " from position \($0)" } ?? "")
                        + ": give each device that is yours its text with `lisa core reanchor-text <installation>`")
            }
            lines.append("admission stays closed until you open it with `lisa core admission open`")
        } else {
            lines.append(
                "restores that still hold Core: " + release.stillHeld.joined(separator: ", ")
                    + "; the last release confirms the new epoch")
        }
        if let adopted = release.journalAdopted {
            lines.append(
                "evidence journal: this Core continues the journal its \(run) read, from entry \(adopted), the last "
                    + "the review read")
        }
        if let new = release.newJournal {
            lines.append(
                "evidence journal: its \(run) did not read journal \(release.replacedJournal ?? "?"), so this Core "
                    + "begins journal \(new) in its place, which names it through entry "
                    + "\(release.replacedSequence ?? 0)")
        }
        return (lines + journal(release.journal)).joined(separator: "\n")
    }

    /// What an owner's step appended to Core's evidence journal, when Core keeps one.
    static func journal(_ journal: CoreJournalStepSummary?) -> [String] {
        guard let journal else { return [] }
        if let problem = journal.problem {
            return ["evidence journal: nothing was appended: \(problem)"]
        }
        let entries = journal.entries == 1 ? "1 entry" : "\(journal.entries) entries"
        return [
            "evidence journal: appended \(entries); journal \(journal.journal ?? "?") ends at entry \(journal.sequence)"
        ]
    }

    static func fence(_ fence: CoreCopyFenceSummary) -> String {
        ([
            (fence.newFence ? "fenced" : "already fenced:") + " this copy of dataset \(fence.dataset) at position "
                + "\(fence.position) (epoch \(fence.epoch), roster version \(fence.rosterVersion)) for restore "
                + "\(fence.restore) as copy \(fence.copy) \"\(fence.name)\"; it never starts again",
            "tail: \(fence.tail.manifest), signed by \(fence.signerKeyID)",
            "statement: \(fence.statement)",
        ] + journal(fence.journal) + [
            "Carry both, with the tail's database beside them, to the restored Core and run `lisa core recovery "
                + "import-tail <statement>` there."
        ]).joined(separator: "\n")
    }

    static func reauthorization(_ reauthorized: CoreReauthorizationSummary) -> String {
        let run = reauthorized.reanchorRun ? "re-anchor run" : "restore"
        return reauthorized.changed
            ? "reauthorized installation \(reauthorized.installation) after \(run) \(reauthorized.restore): once it "
                + (reauthorized.reanchorRun
                    ? "has installed its re-anchor text and reported its evidence, its device replaces the credential "
                        + "the re-anchor run retired"
                    : "has reported its evidence, its device replaces the credential the restore retired")
            : "installation \(reauthorized.installation) was already reauthorized after \(run) "
                + "\(reauthorized.restore) at \(date(reauthorized.reauthorizedAt)); nothing changed"
    }

    static func admission(_ admission: CoreAdmissionSummary) -> String {
        let state = admission.admissionOpen ? "open" : "closed"
        return admission.changed ? "admission is now \(state)" : "admission was already \(state); nothing changed"
    }

    /// `milliseconds` since 1970 as the API writes times.
    static func date(_ milliseconds: Int64) -> String {
        APIDates.string(from: Date(timeIntervalSince1970: Double(milliseconds) / 1000))
    }
}
