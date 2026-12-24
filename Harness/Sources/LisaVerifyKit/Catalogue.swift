// The case catalogue and run selection (R2 plan §10 "Owner verification harness contract").

import Foundation
import LisaCrypto

/// One verification case: what it checks, where it may run and what evidence it can produce.
public struct CaseDescriptor: Codable, Hashable, Sendable {
    /// A stable identifier such as `M1-CJ`.
    public let id: String
    public let title: String
    /// The session a run can select, such as `M1-contracts` or `S-24`.
    public let session: String
    /// Scenario and acceptance identifiers (plan §10 and §12), such as `S-24` or `L05`.
    public let scenarios: [String]
    /// R2 requirement identifiers.
    public let requirements: [String]
    /// The milestone that ships the case.
    public let milestone: String
    public let modes: [ExecutionMode]
    public let executor: Executor
    /// The level a passing execution of this case provides.
    public let level: EvidenceLevel
    /// Tools or conditions the case needs; a missing one makes the result NOT_RUN_ENVIRONMENT.
    public let prerequisites: [String]
    /// The effects the case may have. Fixture cases write only inside their run directory.
    public let effects: [String]
    /// The procedure `lisa-verify guide` prints.
    public let procedure: String
    /// Where a failing or unexecuted result is retested.
    public let retest: String

    public init(
        id: String, title: String, session: String, scenarios: [String], requirements: [String], milestone: String,
        modes: [ExecutionMode], executor: Executor, level: EvidenceLevel, prerequisites: [String] = [],
        effects: [String] = ["run-directory files"], procedure: String, retest: String
    ) {
        self.id = id
        self.title = title
        self.session = session
        self.scenarios = scenarios
        self.requirements = requirements
        self.milestone = milestone
        self.modes = modes
        self.executor = executor
        self.level = level
        self.prerequisites = prerequisites
        self.effects = effects
        self.procedure = procedure
        self.retest = retest
    }
}

/// Which cases a run executes.
public struct Selection: Codable, Hashable, Sendable {
    public var session: String?
    public var caseID: String?
    public var mode: ExecutionMode

    public init(session: String? = nil, caseID: String? = nil, mode: ExecutionMode = .fixture) {
        self.session = session
        self.caseID = caseID
        self.mode = mode
    }
}

/// A validated catalogue: unique well-formed identifiers, requirements and procedures for every case.
public struct CaseCatalogue: Sendable {
    public let cases: [CaseDescriptor]

    public init(_ cases: [CaseDescriptor]) throws {
        var seen = Set<String>()
        for item in cases {
            guard Self.isIdentifier(item.id) else {
                throw HarnessError(.catalogue, "case identifier \"\(item.id)\" is not upper-case letters, digits and -")
            }
            guard seen.insert(item.id).inserted else {
                throw HarnessError(.catalogue, "case \(item.id) is listed twice")
            }
            guard !item.title.isEmpty, !item.procedure.isEmpty, !item.retest.isEmpty, Self.isIdentifier(item.session)
            else { throw HarnessError(.catalogue, "case \(item.id) lacks a title, procedure, retest or session") }
            guard !item.requirements.isEmpty, !item.scenarios.isEmpty, !item.modes.isEmpty else {
                throw HarnessError(.catalogue, "case \(item.id) names no requirement, scenario or mode")
            }
            guard item.level != .none else { throw HarnessError(.catalogue, "case \(item.id) provides no evidence") }
        }
        self.cases = cases
    }

    public var sessions: [String] { Array(Set(cases.map(\.session))).sorted() }

    public func descriptor(_ id: String) -> CaseDescriptor? { cases.first { $0.id == id } }

    /// The cases a selection names, in catalogue order. Unknown names and empty selections are refused.
    public func select(_ selection: Selection) throws -> [CaseDescriptor] {
        if let caseID = selection.caseID {
            guard selection.session == nil else {
                throw HarnessError(.selection, "select either a session or a case, not both")
            }
            guard let item = descriptor(caseID) else { throw HarnessError(.selection, "there is no case \(caseID)") }
            guard item.modes.contains(selection.mode) else {
                throw HarnessError(.selection, "case \(caseID) does not run in \(selection.mode.rawValue) mode")
            }
            return [item]
        }
        if let session = selection.session, !sessions.contains(session) {
            throw HarnessError(
                .selection, "there is no session \(session); sessions: \(sessions.joined(separator: ", "))")
        }
        let chosen = cases.filter {
            (selection.session == nil || $0.session == selection.session) && $0.modes.contains(selection.mode)
        }
        guard !chosen.isEmpty else {
            throw HarnessError(.selection, "no case matches this selection in \(selection.mode.rawValue) mode")
        }
        return chosen
    }

    /// A digest of the whole catalogue, recorded with every run.
    public var digest: String { StableJSON.digest(cases) }

    static func isIdentifier(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        return (2...48).contains(bytes.count) && bytes.first != UInt8(ascii: "-")
            && bytes.allSatisfy { ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == UInt8(ascii: "-") }
    }
}

/// Deterministic JSON for digests and files: sorted keys, no escaped slashes.
public enum StableJSON {
    public static func encode<Value: Encodable>(_ value: Value, pretty: Bool = false) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting =
            pretty
            ? [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted]
            : [
                .sortedKeys, .withoutEscapingSlashes,
            ]
        do {
            return try encoder.encode(value)
        } catch {
            preconditionFailure("harness values always encode: \(error)")
        }
    }

    public static func digest<Value: Encodable>(_ value: Value) -> String { Digests.sha256Hex(encode(value)) }

    public static func decode<Value: Decodable>(_ type: Value.Type, from data: Data, at path: String) throws -> Value {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw HarnessError(.storage, "\(path) is not a valid \(type) record")
        }
    }
}
