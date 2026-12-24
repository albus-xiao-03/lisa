// M1 contract cases: each runs a group of frozen vectors through the production modules (R2 plan §9 M1, §10).

import Foundation
import LisaVerifyKit

/// A group of frozen vectors selected by family or by acceptance tag.
struct VectorCase: VerificationCase {
    let descriptor: CaseDescriptor
    let families: Set<String>
    let tag: String?

    func selects(_ vector: Vector) -> Bool {
        if let tag { return vector.requirements.contains(tag) }
        return families.contains(vector.family)
    }

    func execute(_ context: CaseContext) async -> CaseOutcome {
        let loaded: (file: VectorFile, digest: String)
        do {
            loaded = try VectorFile.load(from: context.fixtures)
        } catch {
            return CaseOutcome(
                status: .fail, expected: "the frozen vector file loads", observed: "\(error)", inputDigest: "",
                blocker: "fixtures missing or modified; run lisa-verify preflight")
        }
        let selected = loaded.file.vectors.filter(selects)
        guard !selected.isEmpty else {
            return CaseOutcome(
                status: .fail, expected: "at least one vector", observed: "no vector selected",
                inputDigest: loaded.digest)
        }
        let results = selected.map(VectorEvaluator.evaluate)
        let failed = results.filter { !$0.passed }
        let evidence = recordEvidence(results, named: "vector-results.json", in: context)
        let accepted = results.filter { $0.expected == "accept" }.count
        let observed =
            failed.isEmpty
            ? "\(results.count) vectors as expected (\(accepted) accepted, \(results.count - accepted) refused)"
            : "\(failed.count) of \(results.count) vectors differ: "
                + failed.prefix(8).map { "\($0.id) expected \($0.expected), observed \($0.observed)" }.joined(
                    separator: "; ")
        return CaseOutcome(
            status: failed.isEmpty ? .pass : .fail,
            expected: "every selected vector decodes, re-encodes and verifies or refuses exactly as frozen",
            observed: observed, inputDigest: loaded.digest, evidence: evidence)
    }
}

enum ContractCases {
    static let retest = "M1 regression; rerun after any LisaCrypto, LisaSyncProtocol or LisaTrust change"

    static func descriptor(
        _ id: String, _ title: String, scenarios: [String], requirements: [String], procedure: String
    ) -> CaseDescriptor {
        CaseDescriptor(
            id: id, title: title, session: "M1-CONTRACTS", scenarios: scenarios, requirements: requirements,
            milestone: "M1", modes: [.fixture], executor: .agent, level: .fixturePass,
            procedure: procedure
                + " Inputs are the frozen synthetic vectors in Harness/Fixtures/vectors, produced by generate.py with"
                + " Python and OpenSSL independently of the Swift codecs.",
            retest: retest)
    }

    static let all: [any VerificationCase] = [
        VectorCase(
            descriptor: descriptor(
                "M1-CODEC", "Canonical JSON and base64url", scenarios: ["S-16"], requirements: ["SYNC-01", "LIMIT-01"],
                procedure: "Decode each canonical JSON and base64url vector with the production codecs; positives must"
                    + " re-encode to identical bytes and negatives must fail with the frozen typed error."),
            families: ["canonical_json", "base64url"], tag: nil),
        VectorCase(
            descriptor: descriptor(
                "M1-CRYPTO", "P-256 keys, signatures and the enrollment token hash", scenarios: ["S-04"],
                requirements: ["SYNC-01", "TRUST-01", "TRUST-02"],
                procedure: "Parse OpenSSL-produced SubjectPublicKeyInfo, verify OpenSSL signatures over the domain-"
                    + "separated signing input, refuse high-s twins and other curves, check purpose labels and"
                    + " compare token hashes."),
            families: ["spki", "signature", "purpose", "token_hash"], tag: nil),
        VectorCase(
            descriptor: descriptor(
                "M1-OWNER-TEXT", "Owner invitation text and Dynamic Picture frames", scenarios: ["S-04", "S-05"],
                requirements: ["TRUST-01", "ADD1-04", "ADD1-06", "LIMIT-01"],
                procedure: "Decode each lisa-pair:4 owner text and lisa-frame:1 frame; positives must round-trip and"
                    + " give the token hash Core stores; negatives must be refused before any request."),
            families: ["owner_text", "pairing_frame"], tag: nil),
        VectorCase(
            descriptor: descriptor(
                "M1-MESSAGES", "Signed protocol messages", scenarios: ["S-04", "S-09", "S-16"],
                requirements: [
                    "SYNC-01", "SYNC-02", "SYNC-03", "SYNC-04", "SYNC-07", "TRUST-01", "TRUST-02", "TRUST-03",
                    "NEAR-01", "CORE-06", "API-02", "ADD1-03", "ADD1-06", "LIMIT-01",
                ],
                procedure: "Decode the enrollment request and result, greetings, receipts, final non-application"
                    + " proofs, rosters, recovery heads and operations; check exact bytes, signatures and digests."),
            families: ["message"], tag: nil),
        VectorCase(
            descriptor: descriptor(
                "M1-NEGOTIATION", "Version and feature negotiation without downgrade", scenarios: ["API-01"],
                requirements: ["API-01"],
                procedure: "Negotiate this build's offer against Core capabilities documents and nearby hellos: the"
                    + " highest common protocol and schema, the common features, and typed refusal of downgrades,"
                    + " unknown required features and malformed offers before any exchange."),
            families: ["negotiation"], tag: nil),
        VectorCase(
            descriptor: descriptor(
                "M1-TRUST", "Roster transitions, recovery proofs and membership authorization",
                scenarios: ["S-09", "S-10"],
                requirements: ["TRUST-01", "TRUST-02", "TRUST-03", "CORE-06", "ADD1-06"],
                procedure: "Establish trust from the anchored Core key, then apply each roster update and recovery"
                    + " proof in order; authorize member operations against the installed trust."),
            families: ["trust", "authorization"], tag: nil),
        VectorCase(
            descriptor: descriptor(
                "M1-L05", "L05: operation identity reuse", scenarios: ["L05"], requirements: ["SYNC-01", "SYNC-02"],
                procedure: "Classify operations by ID and dot: a reused ID or dot with other content is an identity"
                    + " conflict, an identical replay is a duplicate, and a changed payload digest is refused."),
            families: [], tag: "L05"),
        VectorCase(
            descriptor: descriptor(
                "M1-L16", "L16: revoked origins, forged signatures, wrong datasets and trust rollback",
                scenarios: ["L16"], requirements: ["TRUST-02", "TRUST-03"],
                procedure: "Refuse revoked and unknown origins, forged member and roster signatures, rosters of"
                    + " another dataset and every form of roster rollback."),
            families: [], tag: "L16"),
        VectorCase(
            descriptor: descriptor(
                "M1-L32", "L32: bounded frames, batches and content", scenarios: ["L32", "S-16"],
                requirements: ["LIMIT-01"],
                procedure: "Check encoded boundaries just at and just above the limits: JSON depth, owner text and"
                    + " frame size, 64 KiB payloads, immediate dependencies and active devices."),
            families: [], tag: "L32"),
    ]
}
