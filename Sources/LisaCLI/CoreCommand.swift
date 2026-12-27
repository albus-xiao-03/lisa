// `lisa core`: Lisa Core's status, its enrolled devices and their revocation, and the single-use invitations devices
// enroll with (R2 plan §5.1, §4.5, §4.2). The introductions that members make, the owner's decisions on them and the
// delegation to introduce are in CoreIntroductionCommand.swift (§4.3, §4.4), Core's backups, their verification
// and their restore in CoreBackupCommand.swift (§6), the review that releases a restore or a re-anchor run, the fence
// of another copy and the owner's admission in CoreRecoveryCommand.swift (§6, §8 item 5), and the re-anchor after a
// lost signing key with each device's text in CoreReanchorCommand.swift (§6). Core mode only.
//
// Privilege paths, for the subcommands here and in CoreIntroductionCommand.swift; the other files state their own.
// While no host runs, `status`, `devices`, `invitations` and `introductions` hold the data directory's lock and read
// the database through a connection that cannot write, and the other subcommands open the host as every changing
// command does. While `lisa serve` runs, every subcommand asks that host over its loopback owner listener with the
// credential of its run, and first verifies the serving process, the data directory's volume, the listener's
// generation and the dataset. An invitation's owner text is printed once, to standard output, and nowhere else.

import ArgumentParser
import Foundation
import LisaAPIContract
import LisaClient
import LisaHost
import LisaRuntime

struct CoreCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "core", abstract: "Inspect Lisa Core, invite devices and revoke them (Core mode only).",
        subcommands: [
            Status.self, Devices.self, Revoke.self, Invite.self, Invitations.self, CancelInvitation.self,
            Introductions.self, ApproveIntroduction.self, RejectIntroduction.self, Delegate.self, Backup.self,
            VerifyBackup.self, Restore.self, Recovery.self, Fence.self, Reanchor.self, ReanchorText.self,
            Admission.self, Journal.self,
        ], defaultSubcommand: Status.self)

    struct Status: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "status", abstract: "Report Core's dataset, history, roster and published TLS pins.")

        @OptionGroup var host: HostOptions

        func run() async throws {
            let inspection = try await CoreSession.inspect(host)
            try host.output.emit(inspection.status) { CoreText.status($0) }
        }
    }

    struct Devices: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "devices", abstract: "List enrolled installations and how far each has synchronized.")

        @OptionGroup var host: HostOptions

        func run() async throws {
            let inspection = try await CoreSession.inspect(host)
            try host.output.emit(inspection.devices) { CoreText.devices($0) }
        }
    }

    struct Revoke: AsyncParsableCommand {
        // An installation ID may begin with "-", and ArgumentParser reads a token with one leading dash as a group of
        // short options, before parsing: with `-h` among the help names, an ID holding an "h" printed the help.
        static let configuration = CommandConfiguration(
            commandName: "revoke",
            abstract: "Revoke an installation for good: it can never act again, and its device must enroll anew.",
            helpNames: [.long])

        @OptionGroup var host: HostOptions

        /// Every input that is not an option above, as written, so that an ID beginning with "-" or "--" is read too.
        @Argument(
            parsing: .allUnrecognized,
            help: ArgumentHelp(
                "The installation ID, as `lisa core devices` prints it. An ID that begins with `-` is read as "
                    + "written; after `--`, any ID is.", valueName: "installation"))
        var installation: [String] = []

        func run() async throws {
            let installation = try CoreSession.installationID(installation)
            let revocation = try await CoreSession.revoke(host, installation: installation)
            try host.output.emit(revocation) { CoreText.revocation($0) }
        }
    }

    struct Invite: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "invite",
            abstract: "Create a single-use invitation for one device and print its owner text, once.",
            discussion: """
                The device enrolls with the owner text within ten minutes, by entering or pasting it. Lisa keeps \
                only a hash of the text's token, so nothing can show the text again: if it is lost, cancel the \
                invitation and create another. Keep the text out of logs, tickets and chats.
                """)

        @OptionGroup var host: HostOptions

        @Option(
            help: ArgumentHelp(
                "The device's name, 1–64 bytes, as the device will show it. A name that begins with `-` is given "
                    + "as `--name=-…`.", valueName: "name"))
        var name: String

        @Option(
            name: .customLong("class"),
            help: ArgumentHelp("The kind of device: mac, iphone or ipad.", valueName: "class"))
        var deviceClass: String

        func run() async throws {
            let request = try CoreSession.invitationRequest(name: name, deviceClass: deviceClass)
            let created = try await CoreSession.invite(host, request)
            try host.output.emit(created) { CoreText.created($0) }
        }
    }

    struct Invitations: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "invitations",
            abstract: "List invitations, newest first: open, used, cancelled, expired or invalidated.")

        @OptionGroup var host: HostOptions

        func run() async throws {
            let invitations = try await CoreSession.invitations(host)
            try host.output.emit(invitations) { CoreText.invitations($0) }
        }
    }

    struct CancelInvitation: AsyncParsableCommand {
        // An invitation ID may begin with "-", as an installation ID may: see `Revoke`.
        static let configuration = CommandConfiguration(
            commandName: "cancel-invitation",
            abstract: "Cancel an open invitation, so that no device can enroll with it.", helpNames: [.long])

        @OptionGroup var host: HostOptions

        /// Every input that is not an option above, as written, so that an ID beginning with "-" or "--" is read too.
        @Argument(
            parsing: .allUnrecognized,
            help: ArgumentHelp(
                "The invitation ID, as `lisa core invitations` prints it. An ID that begins with `-` is read as "
                    + "written; after `--`, any ID is.", valueName: "invitation"))
        var invitation: [String] = []

        func run() async throws {
            let invitation = try CoreSession.invitationID(invitation)
            let cancellation = try await CoreSession.cancelInvitation(host, invitation: invitation)
            try host.output.emit(cancellation) { CoreText.cancellation($0) }
        }
    }
}

/// How `lisa core` reaches Core: offline through the data directory, or through the running host after verifying it.
enum CoreSession {
    /// Core's status and devices. While no host runs they are read from the database without changing anything;
    /// otherwise the running host answers.
    static func inspect(_ options: HostOptions) async throws -> CoreInspection {
        try await read(options) { settings in
            try LisaHost.inspectCore(settings: settings)
        } running: { client in
            CoreInspection(status: try await client.status(), devices: try await client.devices())
        }
    }

    /// Core's invitations, read like ``inspect(_:)``.
    static func invitations(_ options: HostOptions) async throws -> CoreInvitationsDTO {
        try await read(options) { settings in
            try LisaHost.inspectCoreInvitations(settings: settings)
        } running: { client in
            try await client.invitations()
        }
    }

    /// Revokes `installation`, changing Core like ``change(_:_:)``.
    static func revoke(_ options: HostOptions, installation: String) async throws -> CoreRevocationDTO {
        try await change(options) { try await $0.revoke(installation) }
    }

    /// Creates an invitation, changing Core like ``change(_:_:)``.
    static func invite(_ options: HostOptions, _ request: CoreInvitationRequestDTO) async throws
        -> CoreInvitationCreatedDTO
    {
        try await change(options) { try await $0.invite(request) }
    }

    /// Cancels an invitation, changing Core like ``change(_:_:)``.
    static func cancelInvitation(_ options: HostOptions, invitation: String) async throws
        -> CoreInvitationCancellationDTO
    {
        try await change(options) { try await $0.cancelInvitation(invitation) }
    }

    /// Reads Core: while no host runs, `offline` reads the database without changing anything; otherwise the running
    /// host answers through `running`.
    static func read<Answer>(
        _ options: HostOptions, offline: (HostSettings) throws -> Answer,
        running: (CoreAdminClient) async throws -> Answer
    ) async throws -> Answer {
        let settings = try coreSettings(options)
        do {
            return try offline(settings)
        } catch let error as RuntimeError {
            guard case .dataDirectoryInUse(_, let owner) = error else {
                Output.error(error.description)
                throw LisaExit.dataDirectoryInUse
            }
            let client = try runningCore(settings: settings, owner: owner, refusal: error)
            return try await running(client)
        } catch let error as HostError {
            Output.error(error.description)
            throw LisaExit.failure
        }
    }

    /// Changes Core through `request`. While no host runs, the host is opened to sign and store the change; otherwise
    /// the running host makes it, after a status request has verified its generation and dataset. A data directory
    /// without a Core dataset is refused first, since opening the host there would create a new dataset.
    static func change<Answer>(_ options: HostOptions, _ request: (CoreAdminClient) async throws -> Answer)
        async throws -> Answer
    {
        let settings = try coreSettings(options)
        do {
            _ = try LisaHost.coreDataset(settings: settings)
        } catch {
            Output.error(error.description)
            throw LisaExit.failure
        }
        let host: LisaHost
        do {
            host = try LisaHost.open(settings: settings, platform: HostSession.platform(mode: "cli"))
        } catch let error as RuntimeError {
            guard case .dataDirectoryInUse(_, let owner) = error else {
                Output.error(error.description)
                throw LisaExit.dataDirectoryInUse
            }
            let client = try runningCore(settings: settings, owner: owner, refusal: error)
            _ = try await client.status()
            return try await request(client)
        } catch let error as HostError {
            Output.error(error.description)
            throw LisaExit.hostRefused
        }
        defer { host.close() }
        return try await request(CoreAdminClient(transport: host.ownerTransport, credential: nil, expected: nil))
    }

    /// The host settings of a configuration in Core mode.
    static func coreSettings(_ options: HostOptions) throws -> HostSettings {
        let settings = try HostSession.settings(try HostSession.configuration(options), options)
        guard settings.core != nil else {
            Output.error("Lisa Core is off in this configuration: `lisa core` needs core.enabled")
            throw LisaExit.failure
        }
        return settings
    }

    /// The administration of the host that owns the data directory, once its owner endpoint names the lock's owner,
    /// this data directory on this volume, and the dataset the data directory holds (R2 plan §5.1). Every answer must
    /// then come from the endpoint's listener generation and name that dataset.
    static func runningCore(settings: HostSettings, owner: LockOwner?, refusal: RuntimeError) throws
        -> CoreAdminClient
    {
        let endpoint: OwnerEndpoint?
        do {
            endpoint = try OwnerEndpointFile(dataDirectory: settings.dataDirectory).read()
        } catch {
            Output.error("\(refusal.description); its owner endpoint cannot be read: \(error)")
            throw LisaExit.dataDirectoryInUse
        }
        guard let endpoint, let owner, owner.processID == endpoint.processID else {
            Output.error(
                "\(refusal.description); it does not serve the network API, so this command cannot connect to it")
            throw LisaExit.dataDirectoryInUse
        }
        guard let generation = endpoint.generation, let dataset = endpoint.dataset,
            let directory = endpoint.dataDirectory
        else {
            Output.error(
                "\(refusal.description); it does not serve Lisa Core's administration: it runs without Core mode "
                    + "or is an earlier version of Lisa")
            throw LisaExit.dataDirectoryInUse
        }
        guard (try? DirectoryIdentity.of(settings.dataDirectory)) == directory else {
            Output.error(
                "\(refusal.description); its owner endpoint describes another data directory or volume, so this "
                    + "command does not trust it")
            throw LisaExit.dataDirectoryInUse
        }
        let held: String
        do {
            held = try LisaHost.coreDataset(settings: settings)
        } catch {
            Output.error("\(refusal.description); the data directory's Core dataset cannot be read: \(error)")
            throw LisaExit.dataDirectoryInUse
        }
        guard held == dataset else {
            Output.error(
                "\(refusal.description); it serves another Core dataset than this data directory holds, so this "
                    + "command does not trust it")
            throw LisaExit.dataDirectoryInUse
        }
        let transport: LoopbackOwnerTransport
        do {
            transport = try LoopbackOwnerTransport(
                port: endpoint.port, network: HostSession.platform(mode: "cli").network)
        } catch {
            Output.error(error.description)
            throw LisaExit.hostRefused
        }
        return CoreAdminClient(
            transport: transport, credential: endpoint.credential,
            expected: CoreAdminClient.Expected(generation: generation, dataset: dataset))
    }

    /// The one installation ID among the inputs that `lisa core revoke` does not recognize as options.
    static func installationID(_ inputs: [String]) throws -> String {
        try identifier(inputs, command: "revoke", noun: "installation", purpose: "revoke", listing: "lisa core devices")
    }

    /// The one invitation ID among the inputs that `lisa core cancel-invitation` does not recognize as options.
    static func invitationID(_ inputs: [String]) throws -> String {
        try identifier(
            inputs, command: "cancel-invitation", noun: "invitation", purpose: "cancel",
            listing: "lisa core invitations")
    }

    /// The one ID among the inputs of `lisa core <command>` that it does not recognize as options: 22 base64url
    /// characters, as `listing` prints it. The `--` that ends the options is not an input.
    static func identifier(_ inputs: [String], command: String, noun: String, purpose: String, listing: String) throws
        -> String
    {
        let values = inputs.filter { $0 != "--" }
        guard let value = values.first else {
            Output.error("name the \(noun) to \(purpose), as `\(listing)` prints it")
            throw LisaExit.failure
        }
        guard values.count == 1 else {
            Output.error(
                "`lisa core \(command)` takes one \(noun) ID and the options that `--help` lists, but it was "
                    + "given \(values.count) other inputs")
            throw LisaExit.failure
        }
        guard value.count == 22, value.allSatisfy(isIdentifierCharacter) else {
            Output.error("an \(noun) ID is 22 base64url characters, as `\(listing)` prints it")
            throw LisaExit.failure
        }
        return value
    }

    /// The characters of an ID (base64url), which also keep it a single path segment.
    static func isIdentifierCharacter(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber || character == "-" || character == "_")
    }

    /// The invitation request for `lisa core invite`, checked before anything is opened. Core checks it again.
    static func invitationRequest(name: String, deviceClass: String) throws -> CoreInvitationRequestDTO {
        guard let value = CoreDeviceClassValue(rawValue: deviceClass) else {
            Output.error("--class is mac, iphone or ipad")
            throw LisaExit.failure
        }
        if let problem = CoreInvitationRequestDTO.nameProblem(name) {
            Output.error("--name: \(problem)")
            throw LisaExit.failure
        }
        return CoreInvitationRequestDTO(name: name, deviceClass: value)
    }
}

/// Sends Core's administration requests over an owner transport. Against a running host, an answer from another
/// listener generation or about another dataset is refused before it is used.
struct CoreAdminClient {
    struct Expected {
        let generation: String
        let dataset: String
    }

    let transport: any APITransport
    /// The owner credential of the running host's run; nil in process, where the owner is trusted.
    let credential: String?
    let expected: Expected?

    func status() async throws -> CoreStatusDTO {
        let status = try await call(.get, CoreAdministrationRoutes.status, returning: CoreStatusDTO.self)
        try check(dataset: status.dataset)
        return status
    }

    func devices() async throws -> CoreDevicesDTO {
        let devices = try await call(.get, CoreAdministrationRoutes.devices, returning: CoreDevicesDTO.self)
        try check(dataset: devices.dataset)
        return devices
    }

    func revoke(_ installation: String) async throws -> CoreRevocationDTO {
        let revocation = try await call(
            .post, CoreAdministrationRoutes.revocation(of: installation), returning: CoreRevocationDTO.self)
        try check(dataset: revocation.dataset)
        return revocation
    }

    func invitations() async throws -> CoreInvitationsDTO {
        let invitations = try await call(.get, CoreAdministrationRoutes.invitations, returning: CoreInvitationsDTO.self)
        try check(dataset: invitations.dataset)
        return invitations
    }

    func invite(_ request: CoreInvitationRequestDTO) async throws -> CoreInvitationCreatedDTO {
        let created = try await call(
            .post, CoreAdministrationRoutes.invitations, body: try APIJSON.encoder().encode(request),
            returning: CoreInvitationCreatedDTO.self)
        try check(dataset: created.dataset)
        return created
    }

    func cancelInvitation(_ invitation: String) async throws -> CoreInvitationCancellationDTO {
        let cancellation = try await call(
            .post, CoreAdministrationRoutes.cancellation(of: invitation), returning: CoreInvitationCancellationDTO.self)
        try check(dataset: cancellation.dataset)
        return cancellation
    }

    func call<Document: Decodable>(
        _ method: HTTPMethod, _ path: String, body: Data? = nil, returning type: Document.Type
    ) async throws -> Document {
        var headers: [String: String] = [:]
        if let credential { headers[APIVersioning.authorizationHeader] = "Bearer \(credential)" }
        if body != nil { headers["Content-Type"] = "application/json" }
        let response: APIResponse
        do {
            response = try await transport.send(APIRequest(method: method, path: path, headers: headers, body: body))
        } catch {
            Output.error("Lisa Core could not be reached: \(error)")
            throw LisaExit.failure
        }
        if let expected, response.header(CoreAdministrationRoutes.generationHeader) != expected.generation {
            Output.error(
                "the answer did not come from the run of the host that its owner endpoint names, so it was not used")
            throw LisaExit.dataDirectoryInUse
        }
        guard response.isSuccess else {
            if let body = try? APIJSON.decoder().decode(APIErrorBody.self, from: response.body) {
                Output.error(body.message)
            } else {
                Output.error("Lisa Core answered with status \(response.status)")
            }
            throw LisaExit.failure
        }
        do {
            return try APIJSON.decoder().decode(type, from: response.body)
        } catch {
            Output.error("Lisa Core's answer could not be read")
            throw LisaExit.failure
        }
    }

    func check(dataset: String) throws {
        if let expected, dataset != expected.dataset {
            Output.error("the running host answered about another Core dataset, so the answer was not used")
            throw LisaExit.dataDirectoryInUse
        }
    }
}

/// The human-readable forms of Core's administration documents.
enum CoreText {
    static func status(_ status: CoreStatusDTO) -> String {
        [
            "Lisa Core: dataset \(status.dataset), epoch \(status.epoch)",
            "history: position \(status.position), epoch from \(status.epochStart), compacted through "
                + "\(status.compactedThrough), confirmed head \(status.headConfirmation)",
            "roster: version \(status.rosterVersion), signer \(status.signerKeyID)",
            "origin: \(status.origin)",
            "TLS pins: " + status.tlsPins.joined(separator: ", "),
            "devices: \(status.activeDevices) active, \(status.revokedDevices) revoked",
            status.neverSeenDevices.flatMap { count in
                count == 0
                    ? nil
                    : "never seen since enrolling: \(count) active device\(count == 1 ? "" : "s"); "
                        + "review with `lisa core devices`, and revoke any that is not yours"
            },
            status.waitingIntroductions.flatMap { count in
                count == 0
                    ? nil
                    : "waiting for your approval: \(count) introduced device\(count == 1 ? "" : "s"); "
                        + "review with `lisa core introductions`"
            },
            "operations: \(status.decidedOperations) decided, \(status.waitingOperations) waiting; "
                + "security events: \(status.securityEvents)",
            "admission: \(status.admissionOpen ? "open" : "closed"); coverage: "
                + (status.coverageComplete ? "complete" : "incomplete"),
            status.contained == true
                ? "contained: a device's evidence after the release of a restore shows history this Core lacks; "
                    + "admission stays closed and no device credential is replaced; `lisa core recovery` lists the "
                    + "evidence"
                : nil,
            status.recovery.map { recovery in
                (recovery.reanchorRun == true
                    ? "held for review by re-anchor run \(recovery.restore) at position \(recovery.sourcePosition), "
                        + "since \(APIDates.string(from: recovery.restoredAt)): Core signing key "
                        + "\(recovery.signerKeyID) is recorded as lost, and \(recovery.anchorKeyID) replaces it once "
                        + "the review releases the run; "
                    : "held for review after restore \(recovery.restore) of the backup taken "
                        + "\(APIDates.string(from: recovery.sourceCreatedAt)) at position \(recovery.sourcePosition): ")
                    + "Core publishes nothing and serves devices only to take their evidence until the review releases "
                    + recovery.heldScopes.joined(separator: ", ") + "; reserved epoch \(recovery.reservedEpoch)"
            },
            status.journal.map(journal),
        ].compactMap { $0 }.joined(separator: "\n")
    }

    /// Core's evidence journal: where it lies, how far it holds Core's facts, and why Core would not start with it.
    static func journal(_ journal: CoreJournalDTO) -> String {
        var line = "evidence journal: "
        if let id = journal.journal {
            line +=
                journal.sequence == 0
                ? "\(id), no entry yet"
                : "\(id) through entry \(journal.sequence)"
                    + (journal.cutPosition.map { ", holding Core's facts through position \($0)" } ?? "")
        } else {
            line += "none yet"
        }
        if let directory = journal.directory {
            line += " in \(directory)" + (journal.separateVolume == false ? " (on the data directory's volume)" : "")
        }
        if let replaces = journal.replaces { line += "; it replaced journal \(replaces)" }
        if let problem = journal.problem { line += "\nevidence journal problem: \(problem)" }
        return line
    }

    static func devices(_ list: CoreDevicesDTO) -> String {
        guard !list.devices.isEmpty else { return "no enrolled devices (roster version \(list.rosterVersion))" }
        return list.devices.map { device in
            let head = "\(device.installation)  \(device.name) (\(device.deviceClass.rawValue), "
            if let revokedAt = device.revokedAt { return head + "revoked from position \(revokedAt))" }
            let enrolled = device.enrolledAt.map { " at \(APIDates.string(from: $0))" } ?? ""
            let unseen = device.firstSeenAt != nil ? "" : "; never seen since it enrolled" + enrolled
            let delegated =
                device.capabilities.contains(CoreDelegationDTO.capability)
                ? "; introduces devices without your approval" : ""
            guard let checkpoint = device.checkpoint else {
                return head + "active), no checkpoint reported yet" + unseen + delegated
            }
            let reported = device.checkpointReportedAt.map { ", reported \(APIDates.string(from: $0))" } ?? ""
            return head + "active), installed through \(checkpoint) of \(list.position) "
                + "(\(max(0, list.position - checkpoint)) behind)\(reported)" + unseen + delegated
        }.joined(separator: "\n")
    }

    static func revocation(_ revocation: CoreRevocationDTO) -> String {
        var lines = [
            revocation.alreadyRevoked
                ? "installation \(revocation.installation) was already revoked from position "
                    + "\(revocation.revokedAt); nothing changed"
                : "revoked installation \(revocation.installation) from position \(revocation.revokedAt) "
                    + "(roster version \(revocation.rosterVersion))"
        ]
        if let problem = revocation.agendaProblem {
            lines.append("the agenda has not taken in the released operations yet: \(problem)")
        }
        return lines.joined(separator: "\n")
    }

    static func created(_ created: CoreInvitationCreatedDTO) -> String {
        let invitation = created.invitation
        return [
            "invitation \(invitation.enrollment) for \(invitation.name) (\(invitation.deviceClass.rawValue)), open until "
                + APIDates.string(from: invitation.expiresAt),
            "Enter this owner text on the device, once. Lisa keeps only a hash of its token and cannot show it again:",
            created.ownerText,
        ].joined(separator: "\n")
    }

    static func invitations(_ list: CoreInvitationsDTO) -> String {
        guard !list.invitations.isEmpty else { return "no invitations" }
        return list.invitations.map { invitation in
            "\(invitation.enrollment)  \(invitation.name) (\(invitation.deviceClass.rawValue)): " + state(invitation)
        }.joined(separator: "\n")
    }

    static func cancellation(_ cancellation: CoreInvitationCancellationDTO) -> String {
        let invitation = cancellation.invitation
        guard cancellation.alreadyClosed else {
            return "cancelled invitation \(invitation.enrollment) for \(invitation.name): no device can enroll with it"
        }
        var lines = ["invitation \(invitation.enrollment) was not open (\(state(invitation))); nothing changed"]
        if let installation = invitation.installation {
            lines.append(
                "to remove the device that enrolled with it, revoke its installation: lisa core revoke \(installation)")
        }
        return lines.joined(separator: "\n")
    }

    /// An invitation's state, in words.
    static func state(_ invitation: CoreInvitationDTO) -> String {
        switch invitation.state {
        case .open:
            let failures = invitation.failures
            return "open until \(APIDates.string(from: invitation.expiresAt))"
                + (failures == 0 ? "" : ", \(failures) failed attempt\(failures == 1 ? "" : "s")")
        case .committed, .purged:
            let who = invitation.installation.map { "installation \($0)" } ?? "a device"
            let when = invitation.enrolledAt.map { " at \(APIDates.string(from: $0))" } ?? ""
            return "used: \(who) enrolled\(when)"
        case .cancelled:
            return "cancelled"
        case .expired:
            return "expired at \(APIDates.string(from: invitation.expiresAt))"
        case .invalidated:
            return "invalidated after \(invitation.failures) failed attempts"
        }
    }
}
