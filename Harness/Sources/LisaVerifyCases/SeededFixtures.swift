// Seeded synthetic fixtures signed by the production Swift code, and the case that verifies them with the OpenSSL
// command line from an independently built signing input (R2 plan §9 M1: compare independently encoded bytes and
// verification across consumers).

import Foundation
import LisaCrypto
import LisaSyncProtocol
import LisaVerifyKit

/// One Swift-signed message, written in standard base64.
struct SignedSample: Codable, Hashable {
    let name: String
    let purpose: String
    let body: String
    let signature: String
    let key: String
    let message: String
}

/// A synthetic dataset and Swift-signed messages derived from one seed. Keys and identifiers are reproducible;
/// ECDSA signatures are randomized and therefore differ between generations.
struct SeededFixtures: Codable {
    let seed: UInt64
    let dataset: String
    let epoch: String
    let samples: [SignedSample]

    static func make(seed: UInt64) async throws -> SeededFixtures {
        let dataset = try DatasetID(bytes: derive(seed, "dataset", 16))
        let epoch = try RecoveryEpoch(bytes: derive(seed, "epoch", 16))
        let installation = try InstallationID(bytes: derive(seed, "installation", 16))
        let incarnation = try IncarnationID(bytes: derive(seed, "incarnation", 16))
        let member = signingKey(seed, "member")
        let core = signingKey(seed, "core")
        let base: Int64 = 1_798_070_400_000
        var samples = [SignedSample]()
        for index in 1...3 {
            let payload: CanonicalValue = .object([
                "original_text": .string("Seeded synthetic idea \(index) — ünïcode “quotes” \\ and \"escapes\"\n"),
                "summary": .string("Seeded idea \(index)"),
            ])
            let body = try OperationBody(
                dataset: dataset,
                dot: Dot(origin: installation, incarnation: incarnation, sequence: Int64(index)),
                operationID: OperationID(bytes: derive(seed, "operation-\(index)", 16)),
                type: OperationType(.idea, .create), entityID: EntityReference("idea-\(index)"), payload: payload,
                dependencies: [], observed: [], policyVersion: 1, auditMilliseconds: base + Int64(index),
                signerKeyID: KeyID(member.publicKey), recoveryHead: RecoveryHeadReference(epoch: epoch, confirmation: 0)
            )
            let operation = try await SignedOperation.sign(body, with: member)
            samples.append(sample("operation-\(index)", operation, key: member.publicKey))
            let receiptBody = try ReceiptBody(
                dataset: dataset, epoch: epoch, operationID: body.operationID, operationDigest: body.digest,
                outcome: .accepted, position: LogPosition(Int64(10 + index)), issuedMilliseconds: base + 1000,
                signerKeyID: KeyID(core.publicKey))
            let receipt = try await SignedReceipt.sign(receiptBody, with: core)
            samples.append(sample("receipt-\(index)", receipt, key: core.publicKey))
        }
        return SeededFixtures(seed: seed, dataset: dataset.text, epoch: epoch.text, samples: samples)
    }

    static func sample<Body>(_ name: String, _ message: SignedMessage<Body>, key: P256PublicKey) -> SignedSample {
        SignedSample(
            name: name, purpose: Body.purpose.label, body: message.body.canonicalBytes.base64EncodedString(),
            signature: message.signature.rawRepresentation.base64EncodedString(),
            key: key.spkiDER.base64EncodedString(), message: message.canonicalBytes.base64EncodedString())
    }

    /// SHA-256 based derivation from the seed; never used for real keys.
    static func derive(_ seed: UInt64, _ label: String, _ count: Int, counter: UInt8 = 0) -> Data {
        var input = Data("lisa-verify-seed-v1".utf8)
        input.append(0)
        input.append(contentsOf: (0..<8).map { UInt8(truncatingIfNeeded: seed >> (56 - 8 * $0)) })
        input.append(Data(label.utf8))
        input.append(counter)
        return Digests.sha256(input).prefix(count)
    }

    static func signingKey(_ seed: UInt64, _ label: String) -> SoftwareP256SigningKey {
        var counter: UInt8 = 0
        while true {
            if let key = try? SoftwareP256SigningKey(
                rawRepresentation: derive(seed, "key-\(label)", 32, counter: counter))
            {
                return key
            }
            counter &+= 1
        }
    }
}

/// Verifies Swift-signed operations and receipts with the OpenSSL command line.
struct CrossCheckCase: VerificationCase {
    let descriptor = CaseDescriptor(
        id: "M1-XC", title: "Swift-signed messages verify with OpenSSL", session: "M1-CONTRACTS",
        scenarios: ["SYNC-01"], requirements: ["SYNC-01", "TRUST-02"], milestone: "M1", modes: [.fixture],
        executor: .agent, level: .fixturePass, prerequisites: ["openssl"],
        procedure: "Sign seeded synthetic operations and receipts with the production code, rebuild each signing input"
            + " independently (label, zero byte, 64-bit big-endian length, body), convert each signature to DER and"
            + " verify it with `openssl dgst -sha256 -verify`. A wrong purpose label must fail.",
        retest: ContractCases.retest)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        let expected = "every Swift signature is low-s and verifies with OpenSSL; a wrong label never verifies"
        guard let openssl = EnvironmentFacts.which("openssl") else {
            return CaseOutcome(
                status: .notRunEnvironment, expected: expected, observed: "openssl is not on PATH", inputDigest: "",
                blocker: "install or expose an OpenSSL or LibreSSL command line, then rerun this case")
        }
        let fixtures: SeededFixtures
        do {
            fixtures = try await SeededFixtures.make(seed: 24)
        } catch {
            return CaseOutcome(status: .fail, expected: expected, observed: "signing failed: \(error)", inputDigest: "")
        }
        var failures = [String]()
        var checked = 0
        for sample in fixtures.samples {
            guard let body = Data(base64Encoded: sample.body), let raw = Data(base64Encoded: sample.signature),
                let spki = Data(base64Encoded: sample.key), raw.count == 64
            else {
                failures.append("\(sample.name): malformed sample")
                continue
            }
            if !Self.isLowS(raw.suffix(32)) { failures.append("\(sample.name): high s") }
            let stem = context.scratch.appendingPathComponent(sample.name)
            let key = URL(fileURLWithPath: stem.path + ".pub.pem")
            let signature = URL(fileURLWithPath: stem.path + ".sig.der")
            let good = URL(fileURLWithPath: stem.path + ".signing-input")
            let wrong = URL(fileURLWithPath: stem.path + ".wrong-label-input")
            do {
                try DurableFile.write(Data(Self.pem(spki).utf8), to: key)
                try DurableFile.write(Self.der(raw), to: signature)
                try DurableFile.write(Self.signingInput(label: sample.purpose, body: body), to: good)
                try DurableFile.write(Self.signingInput(label: "lisa-unrelated-v1", body: body), to: wrong)
            } catch {
                failures.append("\(sample.name): \(error)")
                continue
            }
            let arguments = ["dgst", "-sha256", "-verify", key.path, "-signature", signature.path]
            if Self.status(openssl, arguments + [good.path]) != 0 { failures.append("\(sample.name): did not verify") }
            if Self.status(openssl, arguments + [wrong.path]) == 0 {
                failures.append("\(sample.name): wrong label verified")
            }
            checked += 1
        }
        let evidence = recordEvidence(fixtures, named: "seeded-fixtures.json", in: context)
        return CaseOutcome(
            status: failures.isEmpty && checked == fixtures.samples.count ? .pass : .fail, expected: expected,
            observed: failures.isEmpty
                ? "\(checked) Swift signatures verified by \(openssl.path); \(checked) wrong-label inputs refused"
                : failures.joined(separator: "; "),
            inputDigest: evidence.first?.sha256 ?? "", evidence: evidence)
    }

    /// The signing input built here, independently of DomainSeparation.
    static func signingInput(label: String, body: Data) -> Data {
        var data = Data(label.utf8)
        data.append(0)
        data.append(contentsOf: (0..<8).map { UInt8(truncatingIfNeeded: UInt64(body.count) >> (56 - 8 * $0)) })
        data.append(body)
        return data
    }

    /// Half the P-256 group order, rounded down.
    static let halfOrder: [UInt8] = [
        0x7F, 0xFF, 0xFF, 0xFF, 0x80, 0x00, 0x00, 0x00, 0x7F, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
        0xDE, 0x73, 0x7D, 0x56, 0xD3, 0x8B, 0xCF, 0x42, 0x79, 0xDC, 0xE5, 0x61, 0x7E, 0x31, 0x92, 0xA8,
    ]

    static func isLowS(_ s: Data) -> Bool { !halfOrder.lexicographicallyPrecedes(Array(s)) }

    static func der(_ raw: Data) -> Data {
        func integer(_ bytes: Data) -> Data {
            var value = Array(bytes.drop { $0 == 0 })
            if value.isEmpty { value = [0] }
            if value[0] & 0x80 != 0 { value.insert(0, at: 0) }
            return Data([0x02, UInt8(value.count)] + value)
        }
        let content = integer(raw.prefix(32)) + integer(raw.suffix(32))
        return Data([0x30, UInt8(content.count)]) + content
    }

    static func pem(_ spki: Data) -> String {
        let encoded = spki.base64EncodedString()
        var lines = ["-----BEGIN PUBLIC KEY-----"]
        var index = encoded.startIndex
        while index < encoded.endIndex {
            let next = encoded.index(index, offsetBy: 64, limitedBy: encoded.endIndex) ?? encoded.endIndex
            lines.append(String(encoded[index..<next]))
            index = next
        }
        lines.append("-----END PUBLIC KEY-----")
        return lines.joined(separator: "\n") + "\n"
    }

    static func status(_ tool: URL, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return -1
        }
        process.waitUntilExit()
        return process.terminationStatus
    }
}
