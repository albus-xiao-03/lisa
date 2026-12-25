// `lisa core introductions`, `approve-introduction`, `reject-introduction` and `delegate`: the devices that enrolled
// members introduce through pairing, the owner's decision on those that wait for it, and the delegation that lets a
// member's introductions enroll without that decision (R2 plan §4.3, §4.4, §5.1). Core mode only. They reach Core as
// the other `lisa core` subcommands do (CoreCommand.swift): `introductions` reads without changing anything while no
// host runs, and the others open the host, or ask the running one after verifying it.

import ArgumentParser
import Foundation
import LisaAPIContract
import LisaHost

extension CoreCommand {
    struct Introductions: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "introductions",
            abstract: "List the devices that members introduced, newest first, with those waiting for your approval.")

        @OptionGroup var host: HostOptions

        func run() async throws {
            let introductions = try await CoreSession.introductions(host)
            try host.output.emit(introductions) { CoreText.introductions($0) }
        }
    }

    struct ApproveIntroduction: AsyncParsableCommand {
        // An ID may begin with "-": see `Revoke`.
        static let configuration = CommandConfiguration(
            commandName: "approve-introduction",
            abstract: "Approve an introduced device that waits for your approval, so that it enrolls.",
            discussion: """
                Name the introduction by its presenter and pairing session, and the request you reviewed by its \
                digest, as `lisa core introductions` prints them. Approve only a device you recognize, whose \
                comparison code both pairing screens showed. Core checks the introduction again before the device \
                enrolls.
                """, helpNames: [.long])

        @OptionGroup var host: HostOptions

        @Option(
            name: .customLong("request"),
            help: ArgumentHelp(
                "The digest of the request you reviewed, as `lisa core introductions` prints it.", valueName: "digest"))
        var request: String

        /// Every input that is not an option above, as written, so that an ID beginning with "-" or "--" is read too.
        @Argument(
            parsing: .allUnrecognized,
            help: ArgumentHelp(
                "The presenter's installation ID and the pairing session ID, as `lisa core introductions` prints "
                    + "them. An ID that begins with `-` is read as written; after `--`, any ID is.",
                valueName: "presenter session"))
        var introduction: [String] = []

        func run() async throws {
            let target = try CoreSession.introductionTarget(
                introduction, command: "approve-introduction", digest: request)
            let decided = try await CoreSession.decide(host, target, approve: true)
            try host.output.emit(decided) { CoreText.decided($0, approved: true) }
        }
    }

    struct RejectIntroduction: AsyncParsableCommand {
        // An ID may begin with "-": see `Revoke`.
        static let configuration = CommandConfiguration(
            commandName: "reject-introduction",
            abstract: "Reject an introduced device that waits for your approval, so that it cannot enroll.",
            discussion: """
                Name the introduction and the request you reviewed as for `lisa core approve-introduction`.
                """, helpNames: [.long])

        @OptionGroup var host: HostOptions

        @Option(
            name: .customLong("request"),
            help: ArgumentHelp(
                "The digest of the request you reviewed, as `lisa core introductions` prints it.", valueName: "digest"))
        var request: String

        /// Every input that is not an option above, as written, so that an ID beginning with "-" or "--" is read too.
        @Argument(
            parsing: .allUnrecognized,
            help: ArgumentHelp(
                "The presenter's installation ID and the pairing session ID, as `lisa core introductions` prints "
                    + "them. An ID that begins with `-` is read as written; after `--`, any ID is.",
                valueName: "presenter session"))
        var introduction: [String] = []

        func run() async throws {
            let target = try CoreSession.introductionTarget(
                introduction, command: "reject-introduction", digest: request)
            let decided = try await CoreSession.decide(host, target, approve: false)
            try host.output.emit(decided) { CoreText.decided($0, approved: false) }
        }
    }

    struct Delegate: AsyncParsableCommand {
        // An installation ID may begin with "-": see `Revoke`.
        static let configuration = CommandConfiguration(
            commandName: "delegate",
            abstract: "Let an installation introduce devices that enroll without your separate approval, or stop it.",
            discussion: """
                A device that a delegated installation introduces enrolls as soon as both pairing screens confirm it. \
                Without the delegation, each introduced device waits for `lisa core approve-introduction`. Each \
                change publishes a new roster, and an introduction signed before it waits for your approval. A \
                revoked installation never holds the delegation.
                """, helpNames: [.long])

        @OptionGroup var host: HostOptions

        @Flag(help: "Withdraw the delegation instead of granting it.")
        var withdraw = false

        /// Every input that is not an option above, as written, so that an ID beginning with "-" or "--" is read too.
        @Argument(
            parsing: .allUnrecognized,
            help: ArgumentHelp(
                "The installation ID, as `lisa core devices` prints it. An ID that begins with `-` is read as "
                    + "written; after `--`, any ID is.", valueName: "installation"))
        var installation: [String] = []

        func run() async throws {
            let installation = try CoreSession.identifier(
                installation, command: "delegate", noun: "installation",
                purpose: withdraw ? "withdraw the delegation from" : "delegate to", listing: "lisa core devices")
            let delegation = try await CoreSession.delegate(host, installation: installation, introduce: !withdraw)
            try host.output.emit(delegation) { CoreText.delegation($0) }
        }
    }
}

/// The introduction a decision names, and the digest of the request the owner reviewed.
struct IntroductionTarget: Hashable {
    let presenter: String
    let session: String
    let digest: String
}

extension CoreSession {
    /// Core's introductions, read like ``inspect(_:)``.
    static func introductions(_ options: HostOptions) async throws -> CoreIntroductionsDTO {
        try await read(options) { settings in
            try LisaHost.inspectCoreIntroductions(settings: settings)
        } running: { client in
            try await client.introductions()
        }
    }

    /// Approves or rejects the introduction `target` names, changing Core like ``change(_:_:)``. Core's list must show
    /// it waiting with the request the owner reviewed; the decision then names that request's pending version and
    /// digest, and Core checks both again.
    static func decide(_ options: HostOptions, _ target: IntroductionTarget, approve: Bool) async throws
        -> CoreIntroductionDecidedDTO
    {
        try await change(options) { client in
            let list = try await client.introductions()
            guard
                let found = list.introductions.first(where: {
                    $0.presenter == target.presenter && $0.session == target.session
                })
            else {
                Output.error(
                    "this Core holds no introduction by installation \(target.presenter) for session "
                        + "\(target.session); `lisa core introductions` lists them")
                throw LisaExit.failure
            }
            guard found.state == .waitingForOwnerApproval, let review = found.review else {
                Output.error("the introduction does not wait for your decision: it is \(CoreText.state(found))")
                throw LisaExit.failure
            }
            guard found.requestDigest == target.digest else {
                Output.error(
                    "Core holds another request for this introduction than the digest you named; list the "
                        + "introductions again and review it")
                throw LisaExit.failure
            }
            let decision = CoreIntroductionDecisionDTO(
                pendingVersion: review.pendingVersion, requestDigest: target.digest)
            return try await client.decide(
                presenter: target.presenter, session: target.session, approve: approve, decision)
        }
    }

    /// Grants or withdraws an installation's delegation to introduce devices, changing Core like ``change(_:_:)``.
    static func delegate(_ options: HostOptions, installation: String, introduce: Bool) async throws
        -> CoreDelegationDTO
    {
        try await change(options) { try await $0.delegate(installation, introduce: introduce) }
    }

    /// The presenter and session among the inputs of `lisa core <command>` that it does not recognize as options, and
    /// the digest of `--request`, each checked before anything is opened. Core checks them again.
    static func introductionTarget(_ inputs: [String], command: String, digest: String) throws -> IntroductionTarget {
        let values = inputs.filter { $0 != "--" }
        guard values.count == 2 else {
            Output.error(
                "`lisa core \(command)` takes the presenter's installation ID and the pairing session ID, as "
                    + "`lisa core introductions` prints them, but it was given \(values.count) other inputs")
            throw LisaExit.failure
        }
        guard values.allSatisfy({ $0.count == 22 && $0.allSatisfy(isIdentifierCharacter) }) else {
            Output.error(
                "an installation or pairing session ID is 22 base64url characters, as `lisa core introductions` "
                    + "prints it")
            throw LisaExit.failure
        }
        guard digest.count == 43, digest.allSatisfy(isIdentifierCharacter) else {
            Output.error(
                "--request: a request digest is 43 base64url characters, as `lisa core introductions` prints it")
            throw LisaExit.failure
        }
        return IntroductionTarget(presenter: values[0], session: values[1], digest: digest)
    }
}

extension CoreAdminClient {
    func introductions() async throws -> CoreIntroductionsDTO {
        let introductions = try await call(
            .get, CoreAdministrationRoutes.introductions, returning: CoreIntroductionsDTO.self)
        try check(dataset: introductions.dataset)
        return introductions
    }

    func decide(presenter: String, session: String, approve: Bool, _ decision: CoreIntroductionDecisionDTO)
        async throws -> CoreIntroductionDecidedDTO
    {
        let path =
            approve
            ? CoreAdministrationRoutes.approval(presenter: presenter, session: session)
            : CoreAdministrationRoutes.rejection(presenter: presenter, session: session)
        let decided = try await call(
            .post, path, body: try APIJSON.encoder().encode(decision), returning: CoreIntroductionDecidedDTO.self)
        try check(dataset: decided.dataset)
        return decided
    }

    func delegate(_ installation: String, introduce: Bool) async throws -> CoreDelegationDTO {
        let delegation = try await call(
            .post, CoreAdministrationRoutes.delegation(of: installation),
            body: try APIJSON.encoder().encode(CoreDelegationRequestDTO(introduce: introduce)),
            returning: CoreDelegationDTO.self)
        try check(dataset: delegation.dataset)
        return delegation
    }
}

extension CoreText {
    static func introductions(_ list: CoreIntroductionsDTO) -> String {
        guard !list.introductions.isEmpty else { return "no introductions" }
        return list.introductions.map { introduction($0) }.joined(separator: "\n")
    }

    /// One introduction on one line, and for one that waits, what to review and the commands that decide it.
    static func introduction(_ introduction: CoreIntroductionDTO) -> String {
        var lines = [
            "\(introduction.presenter) \(introduction.session)  \(device(introduction)), introduced by "
                + presenter(introduction) + ": " + state(introduction)
        ]
        if let review = introduction.review, let digest = introduction.requestDigest {
            let ids = "\(introduction.presenter) \(introduction.session) --request=\(digest)"
            lines += [
                "  comparison code \(review.comparisonCode); it would enroll as installation \(review.installation) "
                    + "with signing key \(review.signingKeyID)",
                "  approve: lisa core approve-introduction \(ids)",
                "  reject:  lisa core reject-introduction \(ids)",
            ]
        }
        return lines.joined(separator: "\n")
    }

    static func decided(_ decided: CoreIntroductionDecidedDTO, approved: Bool) -> String {
        let introduction = decided.introduction
        guard approved else {
            return "rejected \(device(introduction)), introduced by \(presenter(introduction)): it cannot enroll "
                + "with this introduction"
        }
        let installation = introduction.installation.map { " as installation \($0)" } ?? ""
        return "approved \(device(introduction)), introduced by \(presenter(introduction)): it enrolled"
            + installation
    }

    static func delegation(_ delegation: CoreDelegationDTO) -> String {
        let installation = "installation \(delegation.installation)"
        switch (delegation.introduce, delegation.changed) {
        case (true, true):
            return "\(installation) now introduces devices that enroll without your approval (roster version "
                + "\(delegation.rosterVersion))"
        case (true, false):
            return "\(installation) already introduces devices without your approval; nothing changed"
        case (false, true):
            return "\(installation) no longer introduces devices without your approval (roster version "
                + "\(delegation.rosterVersion)); its introductions wait for you"
        case (false, false):
            return "\(installation) does not introduce devices without your approval; nothing changed"
        }
    }

    /// An introduction's state, in words.
    static func state(_ introduction: CoreIntroductionDTO) -> String {
        let failures = introduction.failures
        let failed = failures == 0 ? "" : ", \(failures) failed submission\(failures == 1 ? "" : "s")"
        let expires = APIDates.string(from: introduction.expiresAt)
        switch introduction.state {
        case .open:
            return "open until \(expires)\(failed)"
        case .waitingForOwnerApproval:
            return "waiting for your approval until \(expires)\(failed)"
        case .committed, .purged:
            let who = introduction.installation.map { "installation \($0)" } ?? "a device"
            let when = introduction.enrolledAt.map { " at \(APIDates.string(from: $0))" } ?? ""
            let how = introduction.delegated ? "under its presenter's delegation" : "with your approval"
            return "used: \(who) enrolled\(when) \(how)"
        case .rejected:
            return "rejected"
        case .cancelled:
            return "cancelled"
        case .expired:
            return "expired at \(expires)\(failed)"
        case .invalidated:
            return "invalidated\(failed)"
        }
    }

    /// The introduced device's name and class.
    static func device(_ introduction: CoreIntroductionDTO) -> String {
        guard let name = introduction.name else { return "a device" }
        return name + (introduction.deviceClass.map { " (\($0.rawValue))" } ?? "")
    }

    /// The presenter, by its name in the roster when it has one.
    static func presenter(_ introduction: CoreIntroductionDTO) -> String {
        introduction.presenterName.map { "\($0) (installation \(introduction.presenter))" }
            ?? "installation \(introduction.presenter)"
    }
}
