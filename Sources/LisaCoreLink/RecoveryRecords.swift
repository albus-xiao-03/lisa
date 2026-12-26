// What a device keeps while it recovers after a restore of Core (R2 plan §6, §10 F-03, R2-DEC-33): one record per
// recovery run, which holds the exact evidence report until Core recorded it and the new credential until the
// membership holds it, and the port through which the platform keeps it. The record holds a secret while a credential
// waits to be registered. It lives only in the device's protected store, never in a replica, a log, diagnostics or an
// export, and its description names no secret.

import Foundation
import LisaCrypto
import LisaSyncProtocol

/// The device's protected store for a recovery: its membership, whose credential the recovery replaces, and one
/// recovery record. Each call is one atomic step, and a store replaces the item. On Apple platforms the membership is
/// the non-synchronizable, device-only Keychain item that `EnrollmentVault` keeps, and the record is kept as
/// protected, since it holds the new credential until the membership does.
public protocol RecoveryVault: Sendable {
    func membership() throws -> Data?
    func storeMembership(_ record: Data) throws
    func recovery() throws -> Data?
    func storeRecovery(_ record: Data) throws
}

/// The bounds a stored recovery record is decoded within: room for an evidence report of Core's control bound, in
/// base64url, with the record's other fields.
let recoveryRecordLimits = CanonicalJSONLimits(
    maximumBytes: (ProtocolLimits.standard.controlJSON.maximumBytes + 2) / 3 * 4 + 4096, maximumDepth: 4,
    maximumArrayElements: 1, maximumObjectFields: 16)

/// A device's recovery after one restore of Core: what it reported and what it registers. Each step is stored before
/// the step that depends on it, so that a pass after a crash sends only what the last pass may have sent.
public struct DeviceRecoveryRecord: CanonicalMessage, Hashable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable
{
    public static let messageName = "device_recovery_record"

    public let dataset: DatasetID
    public let installation: InstallationID
    /// The recovery run: the restore that installed Core's database.
    public let run: SyncID<RestoreKind>
    /// The epoch the run reserved, which its release confirms.
    public let epoch: RecoveryEpoch
    /// The exact signed evidence report, from when it is stored, before it is sent, until Core answers that it
    /// recorded it. Only these bytes are sent again.
    public let evidence: Data?
    /// The digest of the report Core recorded for the run (`evidenceDigest`).
    public let recorded: Digest256?
    /// The new credential, from when it is stored, before the request that registers it is sent, until the membership
    /// holds it. Every request for the run registers this one.
    public let credential: Data?
    /// When Core replaced the credential the restore retired, by Core's clock.
    public let replacedMilliseconds: Int64?
    public let updatedMilliseconds: Int64

    init(
        dataset: DatasetID, installation: InstallationID, run: SyncID<RestoreKind>, epoch: RecoveryEpoch,
        evidence: Data?, recorded: Digest256?, credential: Data?, replacedMilliseconds: Int64?,
        updatedMilliseconds: Int64
    ) throws {
        guard evidence == nil || recorded == nil else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "a recorded report is not kept")
        }
        guard credential == nil || recorded != nil, replacedMilliseconds == nil || recorded != nil else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "a credential follows the recorded evidence")
        }
        guard credential == nil || replacedMilliseconds == nil, credential.map({ $0.count == 32 }) ?? true else {
            throw ProtocolError(.invalidValue, at: Self.messageName, "a replaced credential is the membership's")
        }
        if let evidence {
            guard evidence.count <= ProtocolLimits.standard.controlJSON.maximumBytes else {
                throw ProtocolError(.limitExceeded, at: Self.messageName, "the report exceeds Core's control bound")
            }
            let body = try SignedRecoveryEvidence(
                canonicalBytes: evidence, limits: ProtocolLimits.standard.controlJSON
            ).body
            guard body.dataset == dataset, body.installation == installation, body.run == run, body.epoch == epoch
            else { throw ProtocolError(.bindingMismatch, at: Self.messageName, "the report is for another run") }
        }
        self.dataset = dataset
        self.installation = installation
        self.run = run
        self.epoch = epoch
        self.evidence = evidence.map { Data($0) }
        self.recorded = recorded
        self.credential = credential.map { Data($0) }
        self.replacedMilliseconds = replacedMilliseconds
        self.updatedMilliseconds = updatedMilliseconds
    }

    public init(canonical value: CanonicalValue) throws {
        let reader = try FieldReader(
            value, at: Self.messageName, required: ["dataset", "epoch", "installation", "run", "updated_ms"],
            optional: ["credential", "evidence", "recorded", "replaced_ms"])
        try self.init(
            dataset: reader.id("dataset", as: DatasetID.self),
            installation: reader.id("installation", as: InstallationID.self),
            run: reader.id("run", as: SyncID<RestoreKind>.self), epoch: reader.id("epoch", as: RecoveryEpoch.self),
            evidence: reader.has("evidence")
                ? reader.bytes("evidence", maximumCount: ProtocolLimits.standard.controlJSON.maximumBytes) : nil,
            recorded: reader.optionalDigest("recorded"),
            credential: reader.has("credential") ? reader.bytes("credential", count: 32) : nil,
            replacedMilliseconds: reader.optionalInstant("replaced_ms"),
            updatedMilliseconds: reader.instant("updated_ms"))
    }

    public var canonical: CanonicalValue {
        var builder = FieldBuilder()
        builder.set("dataset", .id(dataset))
        builder.set("epoch", .id(epoch))
        builder.set("installation", .id(installation))
        builder.set("run", .id(run))
        builder.set("updated_ms", .integer(updatedMilliseconds))
        builder.setIfPresent("credential", credential.map { .bytes($0) })
        builder.setIfPresent("evidence", evidence.map { .bytes($0) })
        builder.setIfPresent("recorded", recorded.map { .digest($0) })
        builder.setIfPresent("replaced_ms", replacedMilliseconds.map { .integer($0) })
        return builder.object
    }

    /// A new run's record, before anything is reported.
    static func started(
        dataset: DatasetID, installation: InstallationID, run: SyncID<RestoreKind>, epoch: RecoveryEpoch,
        nowMilliseconds now: Int64
    ) throws -> DeviceRecoveryRecord {
        try DeviceRecoveryRecord(
            dataset: dataset, installation: installation, run: run, epoch: epoch, evidence: nil, recorded: nil,
            credential: nil, replacedMilliseconds: nil, updatedMilliseconds: now)
    }

    /// The record with `evidence` stored, to be sent.
    func storing(evidence bytes: Data, nowMilliseconds now: Int64) throws -> DeviceRecoveryRecord {
        try DeviceRecoveryRecord(
            dataset: dataset, installation: installation, run: run, epoch: epoch, evidence: bytes, recorded: nil,
            credential: nil, replacedMilliseconds: nil, updatedMilliseconds: now)
    }

    /// The record once Core recorded the report `digest` names; the report itself is not kept.
    func recording(_ digest: Digest256, nowMilliseconds now: Int64) throws -> DeviceRecoveryRecord {
        try DeviceRecoveryRecord(
            dataset: dataset, installation: installation, run: run, epoch: epoch, evidence: nil, recorded: digest,
            credential: nil, replacedMilliseconds: nil, updatedMilliseconds: now)
    }

    /// The record with the new credential stored, to be registered.
    func storing(credential secret: Data, nowMilliseconds now: Int64) throws -> DeviceRecoveryRecord {
        try DeviceRecoveryRecord(
            dataset: dataset, installation: installation, run: run, epoch: epoch, evidence: nil, recorded: recorded,
            credential: secret, replacedMilliseconds: nil, updatedMilliseconds: now)
    }

    /// The record once the membership holds the new credential: the secret is not kept.
    func replaced(at replaced: Int64, nowMilliseconds now: Int64) throws -> DeviceRecoveryRecord {
        try DeviceRecoveryRecord(
            dataset: dataset, installation: installation, run: run, epoch: epoch, evidence: nil, recorded: recorded,
            credential: nil, replacedMilliseconds: replaced, updatedMilliseconds: now)
    }

    public var description: String {
        let stage: String
        if replacedMilliseconds != nil {
            stage = "credential replaced"
        } else if credential != nil {
            stage = "credential to register"
        } else if recorded != nil {
            stage = "evidence recorded"
        } else if evidence != nil {
            stage = "evidence to send"
        } else {
            stage = "started"
        }
        return "recovery of installation \(installation.text) after restore \(run.text): \(stage)"
    }

    public var debugDescription: String { description }

    /// Reflection shows no field, so that generic diagnostics print no secret.
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}

extension EnrolledMembership {
    /// The membership with `credential` in place of the credential a restore of Core retired. Nothing else changes:
    /// the result and the trust stay those verified at pairing, and the engine's later trust is its own.
    func replacingCredential(_ credential: Data) throws -> EnrolledMembership {
        try EnrolledMembership(
            dataset: dataset, installation: installation, device: device, name: name, deviceClass: deviceClass,
            coreKey: coreKey, credential: credential, signingKey: signingKey, transportKey: transportKey,
            exportKey: exportKey, references: references, requestDigest: requestDigest, result: result, trust: trust,
            pairedMilliseconds: pairedMilliseconds)
    }
}
