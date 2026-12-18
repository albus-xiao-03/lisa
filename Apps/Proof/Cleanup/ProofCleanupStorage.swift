// PROOF ONLY. No application-support directory creation or recovery decoding during inspection.
import Foundation

struct ProofCleanupStorage {
    let home: String
    let defaults: UserDefaults
    let domain: String
    static let preferences = [
        "proof.label", "proof.designB.pin", "proof.run-context",
        "proof.roster.cards", "proof.roster.inactive",
    ]

    func inspect(_ plan: inout ProofCleanup.Inventory) throws {
        guard defaults.synchronize() else { throw CleanupFailure.query }
        let dictionary = defaults.persistentDomain(forName: domain) ?? [:]
        for (name, value) in dictionary where name.hasPrefix("proof.") {
            guard Self.preferences.contains(name) else { throw CleanupFailure.unknown }
            plan.preferences[name] = try PropertyListSerialization.data(
                fromPropertyList: value, format: .binary, options: 0)
        }
        if let recovery = try CleanupNode.find(home + "/Library/Application Support/LisaProof-Recovery.json") {
            guard !recovery.directory else { throw CleanupFailure.unknown }
            plan.files.append(recovery)
        }
        guard let root = try CleanupNode.find(home + "/Documents/LisaProof") else { return }
        for id in try root.names() {
            guard id.wholeMatch(of: /[A-Za-z0-9-]{1,64}/) != nil,
                let run = try CleanupNode.find(root.path + "/" + id)
            else { throw CleanupFailure.unknown }
            for name in try run.names() {
                guard ["results.jsonl", "evidence.jsonl"].contains(name),
                    let file = try CleanupNode.find(run.path + "/" + name), !file.directory
                else { throw CleanupFailure.unknown }
                plan.files.append(file)
            }
            plan.files.append(run)
        }
        plan.files.append(root)
    }

    func clear(_ plan: ProofCleanup.Inventory) throws {
        var current = ProofCleanup.Inventory()
        try inspect(&current)
        guard current.files == plan.files, current.preferences == plan.preferences else { throw CleanupFailure.changed }
        for file in plan.files { try file.remove() }
        for key in plan.preferences.keys { defaults.removeObject(forKey: key) }
        guard defaults.synchronize() else { throw CleanupFailure.query }
    }
}
