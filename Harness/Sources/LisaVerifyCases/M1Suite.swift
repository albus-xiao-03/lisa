// The cases this release of the harness ships (R2 plan §10: ship each runner with its first dependent milestone).

import Foundation
import LisaVerifyKit

public enum M1Suite {
    /// Every case, in catalogue order: contract cases, the OpenSSL cross-check and the S-24 self-checks.
    public static var cases: [any VerificationCase] { ContractCases.all + [CrossCheckCase()] + S24Cases.all }

    /// The seeded synthetic dataset and Swift-signed messages `lisa-verify fixtures generate` writes.
    public static func seededFixtures(seed: UInt64) async throws -> Data {
        StableJSON.encode(try await SeededFixtures.make(seed: seed), pretty: true)
    }
}
