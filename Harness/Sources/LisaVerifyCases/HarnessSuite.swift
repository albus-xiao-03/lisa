// Every case this release of the harness ships, by milestone (R2 plan §10: ship each runner with its first
// dependent milestone).

import Foundation
import LisaVerifyKit

public enum HarnessSuite {
    /// The catalogue: the M1 cases, then the M2 cases, then the M3 cases.
    public static var cases: [any VerificationCase] { M1Suite.cases + M2Suite.cases + M3Suite.cases }

    /// The seeded synthetic dataset and Swift-signed messages `lisa-verify fixtures generate` writes.
    public static func seededFixtures(seed: UInt64) async throws -> Data {
        try await M1Suite.seededFixtures(seed: seed)
    }
}
