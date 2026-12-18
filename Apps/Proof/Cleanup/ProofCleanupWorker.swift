// Isolate blocking Security calls and serialize requests across proof windows.
import Foundation

actor ProofCleanupWorker {
    private let cleanup: ProofCleanup
    init(home: String, domain: String) {
        cleanup = ProofCleanup(
            vault: ProofCleanupKeychain(),
            local: ProofCleanupStorage(home: home, defaults: .standard, domain: domain))
    }

    func inspect() -> ProofCleanup.Inventory { cleanup.inspect() }
    func apply(_ inventory: ProofCleanup.Inventory, answer: String) throws -> [String] {
        try cleanup.apply(inventory, answer: answer)
    }
}
