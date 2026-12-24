// The locally verified trust a device holds: the highest verified roster, the union of every verified revocation, the
// verified recovery head and the digests of earlier verified roster versions (R2 plan §4.5).

import Foundation
import LisaCrypto
import LisaSyncProtocol

/// Local trust settings. The defaults follow the plan: cached trust older than 30 days blocks new data sessions.
public struct TrustPolicy: Hashable, Sendable {
    /// The longest a device relies on a roster for new data sessions, whatever the roster allows.
    public var maximumAgeMilliseconds: Int64
    /// How far a Core statement's issue time may lie ahead of the local clock before the clock counts as unreliable.
    public var futureSkewMilliseconds: Int64
    /// How far a greeting's send time may differ from the local clock.
    public var greetingSkewMilliseconds: Int64
    /// How many earlier roster digests to keep for checking revocation references.
    public var retainedRosterDigests: Int

    public init(
        maximumAgeMilliseconds: Int64, futureSkewMilliseconds: Int64, greetingSkewMilliseconds: Int64,
        retainedRosterDigests: Int
    ) {
        self.maximumAgeMilliseconds = maximumAgeMilliseconds
        self.futureSkewMilliseconds = futureSkewMilliseconds
        self.greetingSkewMilliseconds = greetingSkewMilliseconds
        self.retainedRosterDigests = retainedRosterDigests
    }

    public init(limits: ProtocolLimits) {
        self.init(
            maximumAgeMilliseconds: Int64(limits.trustMaximumAgeDays) * 86_400_000, futureSkewMilliseconds: 300_000,
            greetingSkewMilliseconds: 600_000, retainedRosterDigests: 1024)
    }

    public static let standard = TrustPolicy(limits: .standard)
}

/// Every revocation this device has verified, keyed by installation, with its effective position. Revocations only
/// accumulate: a later roster cannot undo or move one.
public struct RevocationLedger: Hashable, Sendable {
    public private(set) var entries: [InstallationID: LogPosition]

    public init() {
        entries = [:]
    }

    public func isRevoked(_ installation: InstallationID) -> Bool { entries[installation] != nil }

    public func effectivePosition(of installation: InstallationID) -> LogPosition? { entries[installation] }

    /// The union of this ledger and the revoked members of `roster`. Throws if `roster` shows a revoked installation
    /// as active or moves a revocation's effective position.
    func merging(_ roster: RosterBody) throws -> RevocationLedger {
        var merged = self
        for (installation, position) in entries {
            guard let member = roster.member(installation) else { continue }
            guard member.status == .revoked, let revokedAt = member.revokedAt else {
                throw ProtocolError(.rollback, at: "roster.members", "a revoked installation appears active again")
            }
            guard revokedAt == position else {
                throw ProtocolError(.divergentVersion, at: "roster.members", "a revocation's effective position moved")
            }
        }
        for member in roster.members where member.status == .revoked {
            if let revokedAt = member.revokedAt {
                merged.entries[member.installation] = revokedAt
            }
        }
        return merged
    }
}

/// Trust that has passed verification. Only ``TrustEvaluator`` creates it.
public struct VerifiedTrust: Hashable, Sendable {
    public let roster: SignedRoster
    public let revocations: RevocationLedger
    /// The verified recovery head for the roster's epoch, when one has been received.
    public let recoveryHead: SignedRecoveryHead?
    /// Digests of verified roster versions, the current one included, newest retained.
    public let verifiedDigests: [Int64: Digest256]

    init(
        roster: SignedRoster, revocations: RevocationLedger, recoveryHead: SignedRecoveryHead?,
        verifiedDigests: [Int64: Digest256]
    ) {
        self.roster = roster
        self.revocations = revocations
        self.recoveryHead = recoveryHead
        self.verifiedDigests = verifiedDigests
    }

    public var body: RosterBody { roster.body }
    public var dataset: DatasetID { roster.body.dataset }
    public var epoch: RecoveryEpoch { roster.body.epoch }
    public var version: Int64 { roster.body.version }
    public var digest: Digest256 { roster.body.digest }
    public var core: CoreDescriptor { roster.body.core }

    /// The trust summary advertised in nearby hellos and greetings, with this replica's verified Core head.
    public func summary(headPosition: LogPosition) -> TrustSummary {
        TrustSummary(
            rosterVersion: version, rosterDigest: digest, epoch: epoch, headConfirmation: roster.body.headConfirmation,
            headPosition: headPosition)
    }

    /// An active, unrevoked member, or a typed refusal.
    public func activeMember(_ installation: InstallationID) throws -> RosterMember {
        guard let member = roster.body.member(installation) else {
            throw ProtocolError(.notAMember, at: "installation", "the installation is not in the verified roster")
        }
        guard member.status == .active, !revocations.isRevoked(installation) else {
            throw ProtocolError(.revoked, at: "installation", "the installation is revoked")
        }
        return member
    }

    /// The Core signing key valid at `position`, which must be the key `keyID` names.
    public func coreKey(_ keyID: KeyID, at position: LogPosition) throws -> P256PublicKey {
        guard let validity = core.signingKey(at: position), validity.keyID == keyID else {
            throw ProtocolError(.unknownKey, at: "key_id", "not Core's signing key at position \(position.value)")
        }
        return validity.key
    }

    /// Whether `epoch` is the current epoch or one the verified recovery head continues.
    public func recognizes(epoch candidate: RecoveryEpoch) -> Bool {
        candidate == epoch || (recoveryHead?.body.ancestors.contains(candidate) ?? false)
    }
}

/// Whether cached trust may still open new data sessions.
public enum TrustFreshness: Hashable, Sendable {
    case fresh(untilMilliseconds: Int64)
    case expired(sinceMilliseconds: Int64)
    /// The local clock reads earlier than Core's issue time beyond the allowed skew, so the age is unknown.
    case unreliableClock
}

extension VerifiedTrust {
    public func freshness(nowMilliseconds now: Int64, policy: TrustPolicy = .standard) -> TrustFreshness {
        let issued = roster.body.issuedMilliseconds
        guard now >= issued - policy.futureSkewMilliseconds else { return .unreliableClock }
        let allowed = min(roster.body.maximumAgeSeconds * 1000, policy.maximumAgeMilliseconds)
        let (until, overflow) = issued.addingReportingOverflow(allowed)
        if overflow { return .fresh(untilMilliseconds: .max) }
        return now < until ? .fresh(untilMilliseconds: until) : .expired(sinceMilliseconds: until)
    }

    /// Throws `stale_trust` unless the trust is fresh.
    public func requireFresh(nowMilliseconds now: Int64, policy: TrustPolicy = .standard) throws {
        switch freshness(nowMilliseconds: now, policy: policy) {
        case .fresh:
            return
        case .expired(let since):
            throw ProtocolError(.staleTrust, at: "roster", "cached trust expired at \(since); refresh from Core")
        case .unreliableClock:
            throw ProtocolError(.staleTrust, at: "roster", "the clock is unreliable; refresh from Core")
        }
    }
}
