// The `/v2` recovery documents between a device and a restored Core (R2 plan §6, §10 F-03). A restore retires every
// device credential, so a device reaches a restored Core only through the recovery routes, while a restore holds Core
// for review and after its release. It authenticates with the TLS client leaf that Core's current roster binds to it,
// and signs its evidence and its new credential with its current roster signing key over a one-use challenge, which
// binds the purpose, the dataset, the installation, the recovery run (the restore) and the run's reserved epoch.
// Evidence is quarantined at Core and grants nothing. A new credential needs the owner's reauthorization of the
// installation after the release. A re-anchor run after the loss of Core's signing key (Reanchor.swift) is a recovery
// run too: once its release confirmed it, a device asks, with the same leaf, for the proof its owner's text names.

import Foundation
import LisaCrypto

/// What a device needs a recovery challenge for.
public enum RecoveryChallengePurpose: String, Hashable, Sendable, CaseIterable {
    /// Reporting what the device holds: its verified trust, its receipts and the operations it may have submitted.
    case evidence
    /// Replacing the device credential a restore retired, once the run is released.
    case credential
}

/// Where a recovery run stands.
public enum RecoveryRunState: String, Hashable, Sendable, CaseIterable {
    /// A restore holds Core for review: a device reports its evidence and keeps its pending work.
    case held
    /// The run's release confirmed its epoch: a device verifies Core's trust and then replaces its credential.
    case released
}

/// `POST /v2/recovery/challenges`: a device's request for one recovery challenge. The connection's TLS client leaf must
/// be bound to `installation` in Core's current roster.
public struct RecoveryChallengeRequest: CanonicalMessage, Hashable {
    public static let messageName = "recovery_challenge_request"

    public let installation: InstallationID
    public let purpose: RecoveryChallengePurpose

    public init(installation: InstallationID, purpose: RecoveryChallengePurpose) {
        self.installation = installation
        self.purpose = purpose
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["installation", "purpose"])
        self.init(
            installation: try reader.id("installation", as: InstallationID.self),
            purpose: try reader.enumeration("purpose", as: RecoveryChallengePurpose.self))
    }

    public var canonical: CanonicalValue {
        .object(["installation": .id(installation), "purpose": .string(purpose.rawValue)])
    }
}

/// Core's answer to a recovery challenge request. It is not signed: the device reached Core over TLS with Core's key
/// pinned, and a held Core signs nothing. The device signs its request over the nonce, and Core's trust in the answer
/// is verified on its own.
public struct RecoveryChallenge: CanonicalMessage, Hashable {
    public static let messageName = "recovery_challenge"

    public let purpose: RecoveryChallengePurpose
    public let dataset: DatasetID
    public let installation: InstallationID
    /// The recovery run: the restore that installed Core's database.
    public let run: SyncID<RestoreKind>
    /// The epoch the run reserved, which its release confirms.
    public let epoch: RecoveryEpoch
    public let state: RecoveryRunState
    /// The one-use value the device's signed request repeats.
    public let nonce: Data
    public let expiresMilliseconds: Int64
    /// Core's current trust, exactly when the run is released: the device verifies it before it replaces its
    /// credential. While a restore holds Core, the restored roster is no current authority, and none is served.
    public let trust: TrustUpdate?

    public init(
        purpose: RecoveryChallengePurpose, dataset: DatasetID, installation: InstallationID,
        run: SyncID<RestoreKind>, epoch: RecoveryEpoch, state: RecoveryRunState, nonce: Data,
        expiresMilliseconds: Int64, trust: TrustUpdate?
    ) throws {
        guard nonce.count == 32 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).nonce", "32 bytes")
        }
        guard (trust != nil) == (state == .released) else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.messageName).trust", "Core's trust is served exactly once released")
        }
        if let trust, trust.roster.body.dataset != dataset {
            throw ProtocolError(.datasetMismatch, at: "\(Self.messageName).trust", "the trust is for another dataset")
        }
        self.purpose = purpose
        self.dataset = dataset
        self.installation = installation
        self.run = run
        self.epoch = epoch
        self.state = state
        self.nonce = Data(nonce)
        self.expiresMilliseconds = expiresMilliseconds
        self.trust = trust
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: ["dataset", "epoch", "expires_ms", "installation", "nonce", "purpose", "run", "state"],
            optional: ["trust"])
        try self.init(
            purpose: reader.enumeration("purpose", as: RecoveryChallengePurpose.self),
            dataset: reader.id("dataset", as: DatasetID.self),
            installation: reader.id("installation", as: InstallationID.self),
            run: reader.id("run", as: SyncID<RestoreKind>.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            state: reader.enumeration("state", as: RecoveryRunState.self), nonce: reader.bytes("nonce", count: 32),
            expiresMilliseconds: reader.instant("expires_ms"),
            trust: reader.has("trust") ? TrustUpdate(canonical: reader.object("trust")) : nil)
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("dataset", .id(dataset))
        builder.set("epoch", .id(epoch))
        builder.set("expires_ms", .integer(expiresMilliseconds))
        builder.set("installation", .id(installation))
        builder.set("nonce", .bytes(nonce))
        builder.set("purpose", .string(purpose.rawValue))
        builder.set("run", .id(run))
        builder.set("state", .string(state.rawValue))
        builder.setIfPresent("trust", trust?.canonical)
        return builder.object
    }
}

/// `POST /v2/recovery/evidence`: what a device holds, signed with its current roster signing key over an `evidence`
/// challenge. Core quarantines it: the exact bytes and the facts it verified are recorded, and nothing else changes,
/// except that a revocation an authentic roster shows takes effect at once.
public struct RecoveryEvidenceBody: SignedBody, Hashable {
    public static let messageName = "recovery_evidence"
    public static let purpose = SigningPurpose.recoveryEvidence
    /// The most receipts, and the most operations possibly submitted without a receipt, one report carries.
    public static let maximumReceipts = 256
    public static let maximumPending = 256

    public let dataset: DatasetID
    public let installation: InstallationID
    public let run: SyncID<RestoreKind>
    public let epoch: RecoveryEpoch
    /// The challenge's nonce.
    public let challenge: Data
    /// The trust the device verified last, as the update it installed: its roster, the continuity statements that
    /// reached its signer and its recovery head.
    public let trust: TrustUpdate
    /// Core's receipts that the device holds, ordered by operation without repeats.
    public let receipts: [SignedReceipt]
    /// Operations the device may have submitted and holds no receipt for, sorted without repeats. They are the
    /// device's own claim: Core records them and they decide nothing.
    public let pending: [OperationID]
    public let reportedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, installation: InstallationID, run: SyncID<RestoreKind>, epoch: RecoveryEpoch,
        challenge: Data, trust: TrustUpdate, receipts: [SignedReceipt], pending: [OperationID],
        reportedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard challenge.count == 32 else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).challenge", "32 bytes")
        }
        guard receipts.count <= Self.maximumReceipts, pending.count <= Self.maximumPending else {
            throw ProtocolError(.limitExceeded, at: Self.messageName, "at most 256 receipts and 256 operations")
        }
        let operations = receipts.map(\.body.operationID)
        guard zip(operations, operations.dropFirst()).allSatisfy({ $0 < $1 }) else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.messageName).receipts", "ordered by operation without repeats")
        }
        guard zip(pending, pending.dropFirst()).allSatisfy({ $0 < $1 }) else {
            throw ProtocolError(.invalidValue, at: "\(Self.messageName).pending", "sorted without repeats")
        }
        guard Set(operations).isDisjoint(with: pending) else {
            throw ProtocolError(
                .invalidValue, at: "\(Self.messageName).pending", "an operation with a receipt is not pending")
        }
        guard trust.roster.body.dataset == dataset else {
            throw ProtocolError(.datasetMismatch, at: "\(Self.messageName).trust", "the trust is for another dataset")
        }
        self.dataset = dataset
        self.installation = installation
        self.run = run
        self.epoch = epoch
        self.challenge = Data(challenge)
        self.trust = trust
        self.receipts = receipts
        self.pending = pending
        self.reportedMilliseconds = reportedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "challenge", "dataset", "epoch", "installation", "key_id", "pending", "receipts", "reported_ms", "run",
                "trust",
            ])
        let pending = try reader.array("pending", maximumCount: Self.maximumPending).map { element in
            guard case .string(let text) = element else {
                throw ProtocolError(.wrongType, at: "\(Self.messageName).pending", "expected operation identifiers")
            }
            do {
                return try OperationID(text: text)
            } catch {
                throw ProtocolError(.malformedBase64, at: "\(Self.messageName).pending", "expected identifiers")
            }
        }
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self),
            installation: reader.id("installation", as: InstallationID.self),
            run: reader.id("run", as: SyncID<RestoreKind>.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            challenge: reader.bytes("challenge", count: 32), trust: TrustUpdate(canonical: reader.object("trust")),
            receipts: reader.array("receipts", maximumCount: Self.maximumReceipts).map {
                try SignedReceipt(canonical: $0)
            },
            pending: pending, reportedMilliseconds: reader.instant("reported_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "challenge": .bytes(challenge), "dataset": .id(dataset), "epoch": .id(epoch),
            "installation": .id(installation), "key_id": .keyID(signerKeyID),
            "pending": .array(pending.map { .id($0) }), "receipts": .array(receipts.map(\.canonical)),
            "reported_ms": .integer(reportedMilliseconds), "run": .id(run), "trust": trust.canonical,
        ])
    }
}

public typealias SignedRecoveryEvidence = SignedMessage<RecoveryEvidenceBody>

extension SignedMessage where Body == RecoveryEvidenceBody {
    /// The digest that names this exact report, signature included.
    public var evidenceDigest: Digest256 { exactDigest(purpose: .recoveryEvidenceDigest) }
}

/// Core's answer to a recorded evidence report, and to an identical retry of it.
public struct RecoveryEvidenceAnswer: CanonicalMessage, Hashable {
    public static let messageName = "recovery_evidence_answer"

    public let run: SyncID<RestoreKind>
    /// The digest of the report Core recorded (``SignedMessage/evidenceDigest``).
    public let evidence: Digest256
    /// Where the run stands now.
    public let state: RecoveryRunState
    /// When Core recorded the report.
    public let recordedMilliseconds: Int64

    public init(run: SyncID<RestoreKind>, evidence: Digest256, state: RecoveryRunState, recordedMilliseconds: Int64) {
        self.run = run
        self.evidence = evidence
        self.state = state
        self.recordedMilliseconds = recordedMilliseconds
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName, required: ["evidence", "recorded_ms", "run", "state"])
        self.init(
            run: try reader.id("run", as: SyncID<RestoreKind>.self), evidence: try reader.digest("evidence"),
            state: try reader.enumeration("state", as: RecoveryRunState.self),
            recordedMilliseconds: try reader.instant("recorded_ms"))
    }

    public var canonical: CanonicalValue {
        .object([
            "evidence": .digest(evidence), "recorded_ms": .integer(recordedMilliseconds), "run": .id(run),
            "state": .string(state.rawValue),
        ])
    }
}

/// `POST /v2/recovery/credential`: a device's new credential after a release, signed with its current roster signing
/// key over a `credential` challenge. The credential itself never leaves the device: Core keeps its SHA-256 verifier.
public struct RecoveryCredentialBody: SignedBody, Hashable {
    public static let messageName = "recovery_credential"
    public static let purpose = SigningPurpose.recoveryCredential

    public let dataset: DatasetID
    public let installation: InstallationID
    public let run: SyncID<RestoreKind>
    public let epoch: RecoveryEpoch
    /// The challenge's nonce.
    public let challenge: Data
    /// SHA-256 of the new 256-bit device credential.
    public let credentialVerifier: Data
    public let requestedMilliseconds: Int64
    public let signerKeyID: KeyID

    public init(
        dataset: DatasetID, installation: InstallationID, run: SyncID<RestoreKind>, epoch: RecoveryEpoch,
        challenge: Data, credentialVerifier: Data, requestedMilliseconds: Int64, signerKeyID: KeyID
    ) throws {
        guard challenge.count == 32, credentialVerifier.count == 32 else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "a 32-byte challenge and a 32-byte verifier")
        }
        self.dataset = dataset
        self.installation = installation
        self.run = run
        self.epoch = epoch
        self.challenge = Data(challenge)
        self.credentialVerifier = Data(credentialVerifier)
        self.requestedMilliseconds = requestedMilliseconds
        self.signerKeyID = signerKeyID
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName,
            required: [
                "challenge", "credential_verifier", "dataset", "epoch", "installation", "key_id", "requested_ms", "run",
            ])
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self),
            installation: reader.id("installation", as: InstallationID.self),
            run: reader.id("run", as: SyncID<RestoreKind>.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            challenge: reader.bytes("challenge", count: 32),
            credentialVerifier: reader.bytes("credential_verifier", count: 32),
            requestedMilliseconds: reader.instant("requested_ms"), signerKeyID: reader.keyID("key_id"))
    }

    public var canonical: CanonicalValue {
        .object([
            "challenge": .bytes(challenge), "credential_verifier": .bytes(credentialVerifier),
            "dataset": .id(dataset), "epoch": .id(epoch), "installation": .id(installation),
            "key_id": .keyID(signerKeyID), "requested_ms": .integer(requestedMilliseconds), "run": .id(run),
        ])
    }
}

public typealias SignedRecoveryCredential = SignedMessage<RecoveryCredentialBody>

/// Core's answer to a replaced credential, and to an identical retry: from then on the device authenticates with the
/// new credential.
public struct RecoveryCredentialAnswer: CanonicalMessage, Hashable {
    public static let messageName = "recovery_credential_answer"

    public let installation: InstallationID
    public let run: SyncID<RestoreKind>
    public let epoch: RecoveryEpoch
    public let replacedMilliseconds: Int64

    public init(
        installation: InstallationID, run: SyncID<RestoreKind>, epoch: RecoveryEpoch, replacedMilliseconds: Int64
    ) {
        self.installation = installation
        self.run = run
        self.epoch = epoch
        self.replacedMilliseconds = replacedMilliseconds
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName, required: ["epoch", "installation", "replaced_ms", "run"])
        self.init(
            installation: try reader.id("installation", as: InstallationID.self),
            run: try reader.id("run", as: SyncID<RestoreKind>.self),
            epoch: try reader.id("epoch", as: RecoveryEpoch.self),
            replacedMilliseconds: try reader.instant("replaced_ms"))
    }

    public var canonical: CanonicalValue {
        .object([
            "epoch": .id(epoch), "installation": .id(installation), "replaced_ms": .integer(replacedMilliseconds),
            "run": .id(run),
        ])
    }
}

/// `POST /v2/recovery/reanchor`: a device's request for the proof of Core's newest re-anchor (``ReanchorProof``), which
/// the owner's `lisa-reanchor:2:` text names by its length and SHA-256. The connection's TLS client leaf must be bound
/// to `installation` in Core's current roster. Core answers with the proof's exact canonical bytes, which the device
/// checks against the text before it reads them.
public struct ReanchorProofRequest: CanonicalMessage, Hashable {
    public static let messageName = "reanchor_proof_request"

    public let installation: InstallationID

    public init(installation: InstallationID) {
        self.installation = installation
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(value, at: Self.messageName, required: ["installation"])
        self.init(installation: try reader.id("installation", as: InstallationID.self))
    }

    public var canonical: CanonicalValue { .object(["installation": .id(installation)]) }
}
