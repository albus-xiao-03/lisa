// The frozen M1 contract vectors (Harness/Fixtures/vectors) and their evaluation against the production codecs,
// key handling and trust decisions. The vectors come from an independent Python and OpenSSL generator.

import Foundation
import LisaCrypto
import LisaSyncProtocol
import LisaTrust
import LisaVerifyKit

/// The vector file. Byte inputs use standard base64, which no production codec reads.
struct VectorFile: Decodable {
    struct Contract: Decodable {
        let protocolVersion: Int
        let operationSchema: Int

        enum CodingKeys: String, CodingKey {
            case protocolVersion = "protocol"
            case operationSchema = "operation_schema"
        }
    }

    let format: String
    let contract: Contract
    let synthetic: Bool
    let vectors: [Vector]

    static let fileName = "vectors/m1-contract-vectors.json"
    static let manifestName = "vectors/MANIFEST.sha256"

    /// Loads the vector file after checking the bytes it read against `MANIFEST.sha256`, so a changed or substituted
    /// file is refused before any vector is evaluated.
    static func load(from fixtures: URL) throws -> (file: VectorFile, digest: String) {
        let url = fixtures.appendingPathComponent(fileName)
        guard let data = FileManager.default.contents(atPath: url.path) else {
            throw HarnessError(.fixtures, "\(fileName) is missing from the fixtures directory")
        }
        let digest = Digests.sha256Hex(data)
        let manifest = fixtures.appendingPathComponent(manifestName)
        let listed = String(decoding: FileManager.default.contents(atPath: manifest.path) ?? Data(), as: UTF8.self)
            .split(separator: "\n").contains { line in
                let parts = line.split(separator: " ", maxSplits: 1)
                return parts.count == 2 && parts[0] == digest
                    && parts[1].trimmingCharacters(in: CharacterSet(charactersIn: " *")) == url.lastPathComponent
            }
        guard listed else { throw HarnessError(.fixtures, "\(fileName) does not match \(manifestName)") }
        let file = try StableJSON.decode(VectorFile.self, from: data, at: fileName)
        guard file.format == "lisa-verify-vectors-v1", file.synthetic,
            file.contract.protocolVersion == ProtocolVersions.protocolVersion, file.contract.operationSchema == 1
        else { throw HarnessError(.fixtures, "\(fileName) is not a synthetic protocol 2, schema 1 vector file") }
        return (file, digest)
    }
}

struct Expectation: Decodable, Hashable {
    let result: String
    let code: String?
    let bytes: String?
    let hash: String?
    let fingerprint: String?
    let valid: Bool?
    let digest: String?
    /// A negotiated session as `protocol;schema;features`, the features sorted and comma-separated.
    let session: String?

    /// The observation that satisfies this expectation; a refusal without a code accepts any refusal.
    func matches(_ observed: String) -> Bool {
        switch result {
        case "refuse": code.map { observed == "refuse:\($0)" } ?? observed.hasPrefix("refuse:")
        default: observed == result
        }
    }

    var summary: String { result == "refuse" ? "refuse:\(code ?? "any")" : result }
}

struct Step: Decodable {
    let update: String?
    let input: String?
    let digest: String?
    let expect: Expectation
}

/// This build's side of a negotiation vector: the features it serves and those it requires.
struct LocalOffer: Decodable {
    let supported: [String]
    let required: [String]
}

struct Vector: Decodable {
    let id: String
    let family: String
    let requirements: [String]
    let title: String
    let expect: Expectation
    let input: String?
    let text: String?
    let key: String?
    let purpose: String?
    let signature: String?
    let message: String?
    let anchor: String?
    let dataset: String?
    let steps: [Step]?
    let updates: [String]?
    let local: LocalOffer?
}

/// One vector's evaluation.
struct VectorResult: Codable, Hashable {
    let id: String
    let family: String
    let expected: String
    let observed: String
    let passed: Bool
}

enum VectorEvaluator {
    static let control = ProtocolLimits.standard.controlJSON

    static func evaluate(_ vector: Vector) -> VectorResult {
        let observed: String
        let passed: Bool
        do {
            switch vector.family {
            case "trust":
                (observed, passed) = try trust(vector)
            case "replay":
                (observed, passed) = try replay(vector)
            default:
                let outcome = try single(vector)
                observed = outcome
                passed = vector.expect.matches(outcome)
            }
        } catch {
            observed = "harness error: \(error)"
            passed = false
        }
        return VectorResult(
            id: vector.id, family: vector.family, expected: vector.expect.summary, observed: observed, passed: passed)
    }

    static func bytes(_ text: String?, _ field: String, _ id: String) throws -> Data {
        guard let text, let data = Data(base64Encoded: text) else {
            throw HarnessError(.fixtures, "vector \(id) lacks base64 \(field)")
        }
        return data
    }

    /// Lower-case hexadecimal of `data` (not a digest).
    static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

    static func refusal(_ error: Error) -> String {
        switch error {
        case let error as ProtocolError: "refuse:\(error.code.rawValue)"
        case let error as CanonicalJSONError: "refuse:\(ProtocolError.from(error).code.rawValue)"
        case is Base64URLError: "refuse:malformed_base64"
        case is P256KeyError: "refuse:invalid_key"
        default: "refuse:\(String(describing: type(of: error)))"
        }
    }

    /// Families with one input and one expected outcome.
    static func single(_ vector: Vector) throws -> String {
        switch vector.family {
        case "canonical_json":
            let input = try bytes(vector.input, "input", vector.id)
            do {
                let value = try CanonicalJSON.decode(input, limits: control)
                return CanonicalJSON.encode(value) == input ? "accept" : "accept-with-different-bytes"
            } catch {
                return refusal(error)
            }
        case "base64url":
            do {
                let decoded = try CanonicalBase64URL.decode(vector.text ?? "")
                return hex(decoded) == vector.expect.bytes
                    ? "accept" : "accept-with-different-bytes"
            } catch {
                return refusal(error)
            }
        case "token_hash":
            let token = try bytes(vector.input, "input", vector.id)
            return hex(EnrollmentTokenHash.digest(token: token)) == vector.expect.hash
                ? "accept" : "different-hash"
        case "spki":
            do {
                let key = try P256PublicKey(spkiDER: bytes(vector.input, "input", vector.id))
                return key.fingerprintHex == vector.expect.fingerprint ? "accept" : "different-fingerprint"
            } catch {
                return refusal(error)
            }
        case "purpose":
            do {
                let purpose = try SigningPurpose(vector.text ?? "")
                return purpose.label == vector.text ? "accept" : "accept-with-different-text"
            } catch {
                return refusal(error)
            }
        case "signature":
            let body = try bytes(vector.input, "input", vector.id)
            let key = try P256PublicKey(spkiDER: bytes(vector.key, "key", vector.id))
            let purpose = try SigningPurpose(vector.purpose ?? "")
            let valid: Bool
            if let signature = try? P256Signature(rawRepresentation: bytes(vector.signature, "signature", vector.id)) {
                valid = DomainSeparation.verify(signature, purpose: purpose, body: body, key: key)
            } else {
                valid = false
            }
            return valid == vector.expect.valid ? "accept" : "valid=\(valid)"
        case "owner_text":
            do {
                let invitation = try PairInvitation(ownerText: vector.text ?? "")
                guard invitation.ownerText == vector.text else { return "accept-with-different-text" }
                return hex(invitation.tokenHash) == vector.expect.hash ? "accept" : "different-hash"
            } catch {
                return refusal(error)
            }
        case "pairing_frame":
            do {
                let frame = try PairingFrame(text: vector.text ?? "")
                return frame.text == vector.text ? "accept" : "accept-with-different-text"
            } catch {
                return refusal(error)
            }
        case "message":
            return try message(vector)
        case "authorization":
            return try authorization(vector)
        case "negotiation":
            return try negotiation(vector)
        default:
            throw HarnessError(.fixtures, "vector \(vector.id) has unknown family \(vector.family)")
        }
    }

    /// A decoded message: its re-encoded bytes, a signature check and its digest where the contract defines one.
    struct Decoded {
        let canonical: Data
        let verify: (P256PublicKey) throws -> Void
        let digest: String?
    }

    static func decode(_ name: String, _ input: Data) throws -> Decoded {
        func make<Body>(_ message: SignedMessage<Body>, digest: String? = nil) -> Decoded {
            Decoded(canonical: message.canonicalBytes, verify: { try message.verify(with: $0) }, digest: digest)
        }
        switch name {
        case "enrollment_request":
            let message = try SignedEnrollmentRequest(canonicalBytes: input, limits: control)
            return make(message, digest: message.requestDigest.text)
        case "enrollment_result": return make(try SignedEnrollmentResult(canonicalBytes: input, limits: control))
        case "initiator_greeting": return make(try InitiatorGreeting(canonicalBytes: input, limits: control))
        case "responder_greeting": return make(try ResponderGreeting(canonicalBytes: input, limits: control))
        case "receipt": return make(try SignedReceipt(canonicalBytes: input, limits: control))
        case "final_non_application":
            return make(try SignedFinalNonApplicationProof(canonicalBytes: input, limits: control))
        case "recovery_head": return make(try SignedRecoveryHead(canonicalBytes: input, limits: control))
        case "roster":
            let message = try SignedRoster(canonicalBytes: input, limits: control)
            return make(message, digest: message.body.digest.text)
        case "operation":
            let message = try SignedOperation(canonicalBytes: input, limits: ProtocolLimits.standard.operationJSON)
            return make(message, digest: message.body.digest.text)
        default:
            throw HarnessError(.fixtures, "unknown message \(name)")
        }
    }

    static func message(_ vector: Vector) throws -> String {
        let input = try bytes(vector.input, "input", vector.id)
        let decoded: Decoded
        do {
            decoded = try decode(vector.message ?? "", input)
        } catch let error as HarnessError {
            throw error
        } catch {
            return refusal(error)
        }
        guard decoded.canonical == input else { return "accept-with-different-bytes" }
        if let key = vector.key {
            do {
                try decoded.verify(P256PublicKey(spkiDER: bytes(key, "key", vector.id)))
            } catch {
                return refusal(error)
            }
        }
        if let expected = vector.expect.digest, decoded.digest != expected { return "different-digest" }
        return "accept"
    }

    /// Negotiates this build's offer against Core's capabilities document or a peer's nearby hello.
    static func negotiation(_ vector: Vector) throws -> String {
        guard let local = vector.local else { throw HarnessError(.fixtures, "vector \(vector.id) lacks local") }
        let input = try bytes(vector.input, "input", vector.id)
        let session: NegotiatedSession
        do {
            let localOffer = try FeatureOffer.local(
                supported: Set(local.supported.map { try ProtocolFeature($0) }),
                required: Set(local.required.map { try ProtocolFeature($0) }))
            let remote: FeatureOffer
            switch vector.message {
            case "capabilities": remote = try CapabilitiesDocument(canonicalBytes: input, limits: control).offer()
            case "nearby_hello": remote = try NearbyHello(canonicalBytes: input, limits: control).offer()
            default: throw HarnessError(.fixtures, "vector \(vector.id) names no offer document")
            }
            session = try Negotiation.negotiate(local: localOffer, remote: remote)
        } catch let error as HarnessError {
            throw error
        } catch {
            return refusal(error)
        }
        let agreed = [
            String(session.protocolVersion), String(session.operationSchema),
            session.features.map(\.name).sorted().joined(separator: ","),
        ].joined(separator: ";")
        return agreed == vector.expect.session ? "accept" : "session \(agreed)"
    }

    static func establish(_ vector: Vector, updates: [String]) throws -> VerifiedTrust {
        let anchor = try P256PublicKey(spkiDER: bytes(vector.anchor, "anchor", vector.id))
        let dataset = try DatasetID(text: vector.dataset ?? "")
        var held: VerifiedTrust?
        for update in updates {
            let decoded = try TrustUpdate(canonicalBytes: bytes(update, "update", vector.id), limits: control)
            if let current = held {
                if case .install(let next) = try TrustEvaluator.evaluate(decoded, against: current) { held = next }
            } else {
                held = try TrustEvaluator.establish(anchor: anchor, dataset: dataset, update: decoded)
            }
        }
        guard let held else { throw HarnessError(.fixtures, "vector \(vector.id) establishes no trust") }
        return held
    }

    static func authorization(_ vector: Vector) throws -> String {
        let trust = try establish(vector, updates: vector.updates ?? [])
        do {
            let operation = try SignedOperation(
                canonicalBytes: bytes(vector.input, "input", vector.id), limits: ProtocolLimits.standard.operationJSON)
            _ = try MemberAuthorization.operation(operation, trust: trust)
            return "accept"
        } catch let error as HarnessError {
            throw error
        } catch {
            return refusal(error)
        }
    }

    /// Steps through a trust chain from the anchored Core key, holding the last installed trust.
    static func trust(_ vector: Vector) throws -> (String, Bool) {
        let anchor = try P256PublicKey(spkiDER: bytes(vector.anchor, "anchor", vector.id))
        let dataset = try DatasetID(text: vector.dataset ?? "")
        var held: VerifiedTrust?
        var observations = [String]()
        var passed = true
        for step in vector.steps ?? [] {
            let observed: String
            do {
                let update = try TrustUpdate(canonicalBytes: bytes(step.update, "update", vector.id), limits: control)
                if let current = held {
                    switch try TrustEvaluator.evaluate(update, against: current) {
                    case .install(let next):
                        held = next
                        observed = "install"
                    case .current:
                        observed = "current"
                    }
                } else {
                    held = try TrustEvaluator.establish(anchor: anchor, dataset: dataset, update: update)
                    observed = "install"
                }
            } catch let error as HarnessError {
                throw error
            } catch {
                observed = refusal(error)
            }
            passed = passed && step.expect.matches(observed)
            observations.append(observed)
        }
        return (observations.joined(separator: " → "), passed)
    }

    /// Replay identity: one operation ID and one dot per dataset, each bound to the first body digest.
    static func replay(_ vector: Vector) throws -> (String, Bool) {
        var byID = [OperationID: RecordedIdentity]()
        var byDot = [Dot: RecordedIdentity]()
        var observations = [String]()
        var passed = true
        for step in vector.steps ?? [] {
            let operation = try SignedOperation(
                canonicalBytes: bytes(step.input, "input", vector.id), limits: ProtocolLimits.standard.operationJSON)
            let identity = RecordedIdentity(operation.body)
            var observed: String
            do {
                switch try ReplayIdentity.classify(
                    identity, recordedByID: byID[identity.operationID], recordedByDot: byDot[identity.dot])
                {
                case .new:
                    byID[identity.operationID] = identity
                    byDot[identity.dot] = identity
                    observed = "new"
                case .duplicate:
                    observed = "duplicate"
                }
            } catch let error as ProtocolError where error.code == .identityConflict {
                observed = "identity_conflict"
            }
            if identity.digest.text != step.digest { observed += "(digest differs)" }
            passed = passed && step.expect.matches(observed)
            observations.append(observed)
        }
        return (observations.joined(separator: " → "), passed)
    }
}
