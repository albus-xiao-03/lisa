// Read-only answers (R2 plan §3.3 step 4, §3.4, §5.1): decision lookup by identity and digest, and the signed
// `final_non_application` proof for a revoked origin's unseen delete. A lookup never reserves an identity or dot,
// invents a rejection, changes pending work or advances history.

import Foundation
import LisaMerge
import LisaSQLite
import LisaSyncProtocol
import LisaTrust

extension CoreLedger {
    /// The stored receipt for an operation, recovered by identity and digest without its content. A legacy child has
    /// no receipt: its decision is Core's own record, and no member submitted it.
    public func lookup(operation: OperationID, digest: Digest256, requester: InstallationID) throws -> LedgerReply {
        try storage.ledgerRead { session, _ in
            _ = try requireMember(session, requester)
            guard let recorded = try recorded(session, id: operation), recorded.identity.digest.matches(digest),
                recorded.decided, let receipt = recorded.receipt,
                try recorded.identity.dot.origin != LegacyDerivation.origin(dataset: identity(session).dataset)
            else { return .unknown }
            return .receipt(receipt)
        }
    }

    /// Answers a §3.4 lookup for a revoked origin's delete that the requester holds. Core issues the proof only when,
    /// at its current head in the requester's confirmed lineage, the origin's revocation took effect at or before
    /// the head, the referenced roster records that revocation, the decision history is complete, and neither the
    /// operation ID nor its dot was ever recorded. A recorded decision is returned instead; anything else leaves the
    /// requester's hold in place.
    public func finalNonApplication(_ bytes: Data, requester: InstallationID, nowMilliseconds now: Int64) throws
        -> LedgerProofReply
    {
        let lookup: FinalNonApplicationLookup
        do {
            lookup = try FinalNonApplicationLookup(canonicalBytes: bytes, limits: limits.controlJSON)
        } catch {
            throw CoreLedgerError.invalidRequest("malformed final non-application lookup")
        }
        return try storage.ledgerRead { session, _ in
            let identity = try identity(session)
            let trust = try requireMember(session, requester)
            guard lookup.dataset == identity.dataset else { return .unavailable("another dataset") }
            guard lookup.epoch == identity.epoch, lookup.headConfirmation == identity.headConfirmation else {
                return .unavailable("not the current confirmed lineage")
            }
            guard requester != lookup.dot.origin else { return .unavailable("the origin cannot request it") }
            guard identity.coverageComplete else { return .unavailable("the decision history is incomplete") }
            guard let origin = trust.body.member(lookup.dot.origin), origin.status == .revoked,
                let effective = origin.revokedAt,
                origin.signingKeys.contains(where: { $0.keyID == lookup.originKeyID })
            else { return .unavailable("the origin's authority has not ended") }
            guard
                let stored = try session.query(
                    "SELECT digest, roster FROM ledger_rosters WHERE version = ?",
                    [.integer(lookup.revocation.rosterVersion)]
                ).first, let digest = stored[0].blob, let rosterBytes = stored[1].blob,
                try Digest256(bytes: digest).matches(lookup.revocation.rosterDigest)
            else { return .unavailable("an unknown roster") }
            let referenced = try SignedRoster(canonicalBytes: rosterBytes, limits: limits.controlJSON).body
            guard referenced.member(lookup.dot.origin)?.revokedAt == effective else {
                return .unavailable("the referenced roster does not record this revocation")
            }
            if let recorded = try recorded(session, id: lookup.operationID) {
                guard recorded.identity.digest.matches(lookup.bodyDigest), recorded.identity.dot == lookup.dot else {
                    return .unavailable("the identity is recorded with other content")
                }
                if recorded.decided, let receipt = recorded.receipt { return .decided(receipt) }
                return .unavailable("a decision is pending")
            }
            if try recorded(session, dot: lookup.dot) != nil {
                return .unavailable("the dot is recorded for another operation")
            }
            guard identity.position >= effective.value else {
                return .unavailable("the revocation is not yet in effect")
            }
            let proof = try FinalNonApplicationProofBody(
                requester: requester, challenge: lookup.challenge, dataset: identity.dataset, epoch: identity.epoch,
                headConfirmation: identity.headConfirmation, coveredPosition: LogPosition(identity.position),
                revocation: lookup.revocation, effectivePosition: effective, originKeyID: lookup.originKeyID,
                dot: lookup.dot, operationID: lookup.operationID, bodyDigest: lookup.bodyDigest,
                issuedMilliseconds: now, signerKeyID: signerKeyID(session))
            return .proof(try sign(proof, session).canonicalBytes)
        }
    }

    /// The canonical state of every item Core holds, and the deleted items, for comparisons and inspection.
    public func canonicalStates() throws -> (states: [EntityKey: EntityState], tombstoned: Set<EntityKey>) {
        try storage.ledgerRead { session, _ in
            var states = [EntityKey: EntityState]()
            var tombstoned = Set<EntityKey>()
            for row in try session.query(
                "SELECT entity_type, entity_id, state, tombstone_operation FROM ledger_entities")
            {
                guard let type = row[0].text.flatMap(SyncEntityType.init(rawValue:)), let id = row[1].text else {
                    throw CoreLedgerError.corrupt("entity row")
                }
                let key = EntityKey(type, try EntityReference(id))
                if row[3].blob != nil {
                    tombstoned.insert(key)
                } else if let state = row[2].blob {
                    states[key] = try EntityState(canonical: CanonicalJSON.decode(state, limits: Self.stateJSONLimits))
                }
            }
            return (states, tombstoned)
        }
    }
}
