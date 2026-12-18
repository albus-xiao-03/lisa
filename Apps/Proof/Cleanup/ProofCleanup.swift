// PROOF ONLY. Deliberately independent of ProofModel, enrollment and all run writers.
import Foundation

enum ProofResource: String, CaseIterable {
    case password = "Synthetic credentials"
    case key = "Permanent and trial TLS keys"
    case certificate = "Proof certificates"
}

enum CleanupFailure: String, Error {
    case group = "UNAVAILABLE · signing group"
    case entitlement = "BLOCKED · missing entitlement"
    case locked = "UNAVAILABLE · unlock device"
    case denied = "BLOCKED · access denied"
    case query = "UNVERIFIED · query failed"
    case unknown = "BLOCKED · unknown ownership"
    case changed = "INTERRUPTED · inventory changed"
    case remains = "STILL PRESENT · inspect again"
    case refused = "CANCELLED"
}

struct ProofItem: Hashable {
    let kind: ProofResource
    let reference: Data
    let name: String
    var service: String = ""
    var enclavePrivateP256 = false
    var proofCertificate = false
    var revision = Date.distantPast

    var owned: Bool {
        guard !reference.isEmpty else { return false }
        let base = "org.example.lisa.proof.tls-key"
        func trial(_ prefix: String) -> Bool {
            guard name.hasPrefix(prefix) else { return false }
            let id = String(name.dropFirst(prefix.count))
            return UUID(uuidString: id)?.uuidString == id
        }
        switch kind {
        case .password:
            return service == "org.example.lisa.proof"
                && ["device-id", "operation-key-se", "operation-key-sw", "agreement-key", "proof-setup-text"].contains(
                    name)
        case .key:
            return enclavePrivateP256 && (name == base || name == base + ".unenrolled" || trial(base + ".trial."))
        case .certificate:
            return proofCertificate
                && (name == "Lisa proof-only TLS certificate" || name == "Lisa proof-only TLS certificate (unenrolled)"
                    || trial("Lisa proof trial " + base + ".trial."))
        }
    }
}

protocol ProofVault {
    func list(_ kind: ProofResource) throws -> [ProofItem]
    func erase(_ item: ProofItem) throws
}

struct ProofCleanup {
    let vault: any ProofVault
    let local: ProofCleanupStorage
    struct Inventory: Equatable {
        var items = Set<ProofItem>()
        var files: [CleanupNode] = []
        var preferences = [String: Data]()
        var problems = [String]()
        var challenge = UUID().uuidString.prefix(8).description
        var empty: Bool { items.isEmpty && files.isEmpty && preferences.isEmpty && problems.isEmpty }
        var report: [String] {
            var rows = ProofResource.allCases.map { kind in
                "\(kind.rawValue) · \(items.filter { $0.kind == kind }.count)"
            }
            rows += ["Preferences · \(preferences.count)", "Recovery and Documents entries · \(files.count)"]
            return rows + problems + (empty ? ["ALREADY ABSENT · this group and container"] : [])
        }
    }
    func inspect() -> Inventory {
        var plan = Inventory()
        for kind in ProofResource.allCases {
            do {
                for item in try vault.list(kind) {
                    if !item.owned || !plan.items.insert(item).inserted {
                        plan.problems.append(kind.rawValue + " · " + CleanupFailure.unknown.rawValue)
                    }
                }
            } catch { plan.problems.append(kind.rawValue + " · " + ((error as? CleanupFailure) ?? .query).rawValue) }
        }
        do { try local.inspect(&plan) } catch { plan.problems.append("BLOCKED · unsafe or unreadable local storage") }
        return plan
    }

    func apply(_ plan: Inventory, answer: String) throws -> [String] {
        guard answer == CleanupConsent.response(plan.challenge) else { throw CleanupFailure.refused }
        guard plan.problems.isEmpty else { throw CleanupFailure.unknown }
        var current = inspect()
        current.challenge = plan.challenge
        guard plan == current else { throw CleanupFailure.changed }
        for item in plan.items {
            guard item.owned, try vault.list(item.kind).contains(item) else { throw CleanupFailure.changed }
            try vault.erase(item)
        }
        for kind in ProofResource.allCases {
            guard try vault.list(kind).isEmpty else { throw CleanupFailure.remains }
        }
        try local.clear(plan)
        let final = inspect()
        guard final.empty else { throw CleanupFailure.remains }
        return zip(plan.report, final.report).map { before, after in
            before + (before == after ? " · ALREADY ABSENT" : " · REMOVED AND VERIFIED")
        }
    }
}
