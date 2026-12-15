// The X1 cases (plan §10.6 X1, §10.5 N-1, E-1 and E-2, §10.9 rows R2-A01, R2-A03, R2-A04 and E-1): the nine nearby
// cells for both designs' proofs, the three portable-module builds and the nine fetch-probe cases. All are the
// owner's, on the owner's devices, with `Apps/Proof` (scheme `LisaProof`) and the platform-specific X1 plans.

import LisaVerifyKit

/// X1's catalogue.
public enum X1Catalogue {
    static let nearbySteps = [
        "After qualification and diagnostic controls use pair-session <case> --design A --run <run-id> or --design B for a separate issuance. Follow SETUP-APPLE.md §9.3.",
        "Match run, case, nonce, devices, design and condition on both endpoints. Use the printed roles. Confirm the actual network at both ends of every round.",
        "Start healthy on both devices. Compare the peer and session code, 100 timed frames, 1 MiB round trip, clock exchange, TLS and suite. Start together to check deduplication.",
        "Repeat each fault in both directions. Inject wrong exporter binding, unenrolled identity and unenrolled operation key separately on the dialing device. Match the peer refusal. Exercise oversize header refusal before allocation separately in both directions.",
        "Arm each reconnection after a healthy baseline. Observe kill and Wi-Fi off/on separately. Restore the condition and compare the new authenticated session on both endpoints.",
        "Finish on both devices. Run import-diagnostics <run-id> <file> for results.jsonl and evidence.jsonl from each device.",
    ]

    static func probe(_ n: Int) -> VerifyCase {
        let setting = [
            "Both devices use unenrolled-identity with forward-secret suites.",
            "Both use no fault. Mac uses diagnostic plain PSK and iPhone uses forward-secret suites.",
            "Both devices use no fault and forward-secret suites.",
        ][n - 1]
        return VerifyCase(
            id: try! VerifyCaseID("OV-NEAR-PROBE-A-0\(n)"), title: "Design A diagnostic control \(n)", provider: "MI",
            interface: "Network framework TLS 1.2 PSK", capability: "Diagnostic only",
            environment: NearbyCondition.sharedWiFi.setup, modes: [.device], requiredResultLevel: .ownerVerified,
            requiredEvidence: [
                "Jointly confirmed round histories", "Terminal connections by direction",
                "Readiness and installed suites",
            ], executor: .owner, prerequisites: ["Qualified Mac and iPhone", "Roster and permission checks"],
            gate: "Diagnostic only", expectedOutcome: "Report the diagnostic pattern without cell credit",
            manualSteps: [
                "Use pair-session OV-NEAR-PROBE-A-0\(n) --design A --run <run-id> on shared Wi-Fi.", setting,
                "Compare closed round histories. Aim for three qualifying connections each way per device under one nonce. Stop at six rounds or a stall. Finish even if incomplete and import both files per device. Follow SETUP-APPLE.md §9.3 for real-cell confirmation.",
            ], session: "X1", paired: true, pairing: .init("mac,iphone", "shared-wifi"), diagnosticProbe: true)
    }

    /// `OV-NEAR-<pair>-<NN>`: one cell, both designs' proofs, a result per device under `<case>@<role>`.
    public static func nearbyCell(_ pair: NearbyPair, _ condition: NearbyCondition) -> VerifyCase {
        VerifyCase(
            id: try! VerifyCaseID("OV-NEAR-\(pair.rawValue)-\(condition.number)"),
            title: "Nearby proof, \(pair.title), \(condition.rawValue) (N-1, designs A and B)", provider: pair.rawValue,
            interface: "Network framework: Design A TLS 1.2 ECDHE-PSK; Design B TLS 1.3 mutual authentication",
            capability: "Nearby transport security (N-1)", environment: condition.setup, modes: [.device],
            requiredResultLevel: .ownerVerified,
            requiredEvidence: [
                "peer identity", "TLS version and suite", "the session nonce and session code on both devices",
                "refusals with the faulting device named", "reconnection after kill and after the Wi-Fi toggle",
                "deduplication", "100 frames timed by round trips on one device",
                "local-network prompt and denial",
            ],
            executor: .owner,
            prerequisites: [
                "A Mac, iPhone and iPad with Lisa Proof built from the same commit and signed by the owner",
                "Each device's proof card and the shared setup text entered on every device (Roster tab)",
                "Design B: each device's identity provisioned and its updated card re-shared",
            ],
            gate: "N-1 (release requirement): selects the nearby design for M6; Apple clients gate (G3)",
            expectedOutcome:
                "Every check passes on this cell for a design, with an ECDHE-PSK suite on every Design A session; the "
                + "design is selected only if its proof passes on all nine cells",
            manualSteps: nearbySteps, session: "X1", paired: true, pairing: .init(pair.devices, condition.rawValue))
    }

    /// `OV-APPLE-X1-01`–`03`: the portable modules built for macOS, iOS and iPadOS through `LisaProof` (E-2).
    public static func portableBuild(_ number: Int) -> VerifyCase {
        let platform = ["Mac (macOS)", "iPhone (iOS)", "iPad (iPadOS)"][number - 1]
        return VerifyCase(
            id: try! VerifyCaseID("OV-APPLE-X1-0\(number)"),
            title: "Portable modules and swift-crypto build for the \(platform) (E-2)", provider: "X1",
            interface: "Xcode, scheme LisaProof", capability: "Apple SDK module maps and swift-crypto (E-2)",
            environment: "The owner's Mac with Xcode; the \(platform) as the destination", modes: [.device],
            requiredResultLevel: .ownerVerified,
            requiredEvidence: [
                "Xcode version", "scheme", "destination", "build-log digest", "product and installation comparison",
                "fingerprint", "smoke attachments", "the app's E-2 self-check",
            ],
            executor: .owner,
            prerequisites: ["Xcode and XcodeGen as for R1's apps", "the owner's team ID in Signing.local.xcconfig"],
            gate: "Apple builds (E-2); R2-A01", expectedOutcome: "The build succeeds and the E-2 self-check passes",
            manualSteps: [
                "Follow SETUP-APPLE.md §9.2. Checkpoint the window build and attach its log. Use the platform plan and strict preflight.",
                "Run the checkpointed smoke test without rebuilding and ingest its result. Use x1-cli in a fresh try for a blocked window workflow.",
                "Verify installed metadata on iPhone and iPad. Launch the accepted app, enter its installation token, run the E-2 self-check and import results.jsonl.",
            ], session: "X1")
    }

    static let fetchTitles = [
        "Owner-authorized public URL over https (and a public IPv4 literal)",
        "Private destinations refused before any TCP connection (names, literals, a redirect)",
        "Mixed name dialed only at its public address", "A configured system proxy is not used",
        "IPv6-only NAT64 network (macOS Internet Sharing)",
        "Dual-stack network: A records only; AAAA-only names and global IPv6 literals deferred",
        "Independently translated destination never dialed by its AAAA",
        "Split-tunnel VPN: one interface or fail closed", "Platform behavior the design relies on",
    ]

    /// `OV-APPLE-X1-FETCH-01`–`09`: the E-1 probe with Core unavailable, on each of the three devices.
    public static func fetchCase(_ number: Int) -> VerifyCase {
        VerifyCase(
            id: try! VerifyCaseID("OV-APPLE-X1-FETCH-0\(number)"), title: fetchTitles[number - 1], provider: "X1",
            interface: "dns_sd and Network framework NWConnection, Core unavailable",
            capability: "Public fetch on Apple with Core unavailable (E-1)",
            environment: "Mac, iPhone and iPad in turn, no Core configured; the network the case names",
            modes: [.device], requiredResultLevel: .ownerVerified,
            requiredEvidence: [
                "the probe's trace per hop", "the owner's listener or proxy log where the case names one",
            ],
            executor: .owner,
            prerequisites: ["Lisa Proof installed", "the controlled names, listener or network the case needs"],
            gate: "E-1 (release requirement): the production retrieval design (M7)",
            expectedOutcome: "Each subcase ends in its passing outcome on every platform",
            manualSteps: [
                "Issue attempt <run-id> <case> --device <device> and enter its ID. Arrange the case's network and controlled endpoints.",
                "In Fetch, use Confirm setup and Run for each applicable subcase with controlled inputs.",
                "Record the listener, proxy, resolver, VPN or SDK observation for that execution before Finish case: write the result record. Report missing prerequisites explicitly.",
                "Import results.jsonl and evidence.jsonl. Stop unsafe testing and disclose missing observations.",
            ], session: "X1")
    }

    public static var all: [VerifyCase] {
        var cases: [VerifyCase] = []
        for pair in NearbyPair.allCases {
            for condition in NearbyCondition.allCases { cases.append(nearbyCell(pair, condition)) }
        }
        cases += (1...3).map(probe)
        cases += (1...3).map(portableBuild)
        cases += (1...9).map(fetchCase)
        return cases
    }
}
