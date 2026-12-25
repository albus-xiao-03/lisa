// `lisa core`: Lisa Core's status, its enrolled devices and their revocation (R2 plan §5.1, §4.5). Core mode only.
//
// Privilege paths. While no host runs, `status` and `devices` hold the data directory's lock and read the database
// through a connection that cannot write, and `revoke` opens the host as every changing command does. While
// `lisa serve` runs, every subcommand asks that host over its loopback owner listener with the credential of its run,
// and first verifies the serving process, the data directory's volume, the listener's generation and the dataset.

import ArgumentParser
import Foundation
import LisaAPIContract
import LisaClient
import LisaHost
import LisaRuntime

struct CoreCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "core", abstract: "Inspect Lisa Core and revoke its devices (Core mode only).",
        subcommands: [Status.self, Devices.self, Revoke.self], defaultSubcommand: Status.self)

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
}

/// How `lisa core` reaches Core: offline through the data directory, or through the running host after verifying it.
enum CoreSession {
    /// Core's status and devices. While no host runs they are read from the database without changing anything;
    /// otherwise the running host answers.
    static func inspect(_ options: HostOptions) async throws -> CoreInspection {
        let settings = try coreSettings(options)
        do {
            return try LisaHost.inspectCore(settings: settings)
        } catch let error as RuntimeError {
            guard case .dataDirectoryInUse(_, let owner) = error else {
                Output.error(error.description)
                throw LisaExit.dataDirectoryInUse
            }
            let client = try runningCore(settings: settings, owner: owner, refusal: error)
            return CoreInspection(status: try await client.status(), devices: try await client.devices())
        } catch let error as HostError {
            Output.error(error.description)
            throw LisaExit.failure
        }
    }

    /// Revokes `installation`. While no host runs, the host is opened to sign the new roster; otherwise the running
    /// host revokes, after a status request has verified its generation and dataset. A data directory without a Core
    /// dataset is refused first, since opening the host there would create a new dataset.
    static func revoke(_ options: HostOptions, installation: String) async throws -> CoreRevocationDTO {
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
            return try await client.revoke(installation)
        } catch let error as HostError {
            Output.error(error.description)
            throw LisaExit.hostRefused
        }
        defer { host.close() }
        return try await CoreAdminClient(transport: host.ownerTransport, credential: nil, expected: nil)
            .revoke(installation)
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

    /// The one installation ID among the inputs that `lisa core revoke` does not recognize as options: 22 base64url
    /// characters. The `--` that ends the options is not an input.
    static func installationID(_ inputs: [String]) throws -> String {
        let values = inputs.filter { $0 != "--" }
        guard let value = values.first else {
            Output.error("name the installation to revoke, as `lisa core devices` prints it")
            throw LisaExit.failure
        }
        guard values.count == 1 else {
            Output.error(
                "`lisa core revoke` takes one installation ID and the options that `--help` lists, but it was "
                    + "given \(values.count) other inputs")
            throw LisaExit.failure
        }
        guard value.count == 22, value.allSatisfy(isInstallationCharacter) else {
            Output.error("an installation ID is 22 base64url characters, as `lisa core devices` prints it")
            throw LisaExit.failure
        }
        return value
    }

    /// The characters of an installation ID (base64url), which also keep it a single path segment.
    static func isInstallationCharacter(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber || character == "-" || character == "_")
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

    private func call<Document: Decodable>(
        _ method: HTTPMethod, _ path: String, returning type: Document.Type
    ) async throws -> Document {
        var headers: [String: String] = [:]
        if let credential { headers[APIVersioning.authorizationHeader] = "Bearer \(credential)" }
        let response: APIResponse
        do {
            response = try await transport.send(APIRequest(method: method, path: path, headers: headers))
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

    private func check(dataset: String) throws {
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
            "operations: \(status.decidedOperations) decided, \(status.waitingOperations) waiting; "
                + "security events: \(status.securityEvents)",
            "admission: \(status.admissionOpen ? "open" : "closed"); coverage: "
                + (status.coverageComplete ? "complete" : "incomplete"),
        ].joined(separator: "\n")
    }

    static func devices(_ list: CoreDevicesDTO) -> String {
        guard !list.devices.isEmpty else { return "no enrolled devices (roster version \(list.rosterVersion))" }
        return list.devices.map { device in
            let head = "\(device.installation)  \(device.name) (\(device.deviceClass.rawValue), "
            if let revokedAt = device.revokedAt { return head + "revoked from position \(revokedAt))" }
            guard let checkpoint = device.checkpoint else { return head + "active), no checkpoint reported yet" }
            let reported = device.checkpointReportedAt.map { ", reported \(APIDates.string(from: $0))" } ?? ""
            return head + "active), installed through \(checkpoint) of \(list.position) "
                + "(\(max(0, list.position - checkpoint)) behind)\(reported)"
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
}
