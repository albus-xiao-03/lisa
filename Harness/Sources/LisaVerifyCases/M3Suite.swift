// The M3 cases (R2 plan §9 M3, §10: ship each runner with its first dependent milestone): Lisa Core as the real host
// in Core mode, in process, with the production enrollment, sync, recovery and legacy paths. Fixture evidence only: no
// TLS handshake, Apple platform, physical device or deployed host takes part.

import Foundation
import LisaVerifyKit

public enum M3Suite {
    /// The M3 cases, in catalogue order.
    public static var cases: [any VerificationCase] {
        [
            EnrollmentPreflightCase(), FirstEnrollmentCase(), IntroductionCase(), AuthorityCase(), LegacyCase(),
            CleanupCase(), IngestCase(), BackupCase(), RestoreCase(), JournalCase(), ReanchorCase(),
        ]
    }
}
