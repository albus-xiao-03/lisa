<!-- Fix plan for X1 attempt 2 (R2, session X1), revision 4. A draft for the owner's review: nothing in it has been started. -->
# R2m-fix1: fix plan for X1 attempt 2

**Status:** revision 4, a draft for the owner's review. It replaces revision 3 (`8a7f7e2`) and takes in the owner's review of revision 3 (§1.3). **Nothing in it has been started:** no environment or tool rebuild, no code change, no record and no attempt 3. Each needs the owner's separate go-ahead.
**Written:** 2026-12-01, from 08:15Z, by Claude in the Linux sandbox. The reviews used `feature/distributive` at `1104a4f`. HEAD is `8a7f7e2`, whose commits since `1104a4f` change only this file, so every code reference below holds at both.

**Sources:**
- the owner's files in `OwnerTests-Results/`, which Git ignores on purpose: three Xcode build-log exports and one macOS `.xcresult`;
- Claude's review notes, `.tmp/r2/20261201-x1a2-review/README.md` (temporary, in this sandbox only);
- the repository at the commits above.

**Privacy:** this file quotes no Apple ID, team ID, device identifier, account name or file from the owner's Mac.

**Claims and labels.** Nothing here was built, run or tested on an Apple platform. Each check in §8 carries one of these labels:
- **[Linux-run]:** portable code executed on Linux. That covers the harness, and the app's portable rules compiled for Linux.
- **[Linux-stand-in]:** Apple-platform code type-checked against Claude-written stand-ins for Apple's frameworks. It shows the code compiles against Claude's model of the SDK, and nothing about behaviour at run time.
- **[Mac]:** what only the owner's Mac and devices can show. §12 lists the run-time assumptions these checks confirm.

`plans/R2.md` stays unchanged. D-77, D-78 and D-79 record where this plan departs from it or makes it precise (§4).

## 1. Decisions and scope

### 1.1 The owner's decisions

1. **Per-platform runs: option B** (2026-12-01). Test plan `X1` becomes `X1-macOS` and `X1-iOS`, each holding only its own platform's UI test target (D-77).
2. **Order (`Handoff.md`):** §9 steps 1–5 first, then this fix as §9 step 6. Inside it, §8's order applies:
   - record attempt 2 first;
   - then one fix covering every reported error, with the §7.3 type-check and a negative control for each failure's shape;
   - commit;
   - request attempt 3, naming the commit.
3. **The keychain access group** stays `$(AppIdentifierPrefix)org.example.lisa.proof` in both entitlements files. It is recorded as an observation only.
4. **Raw evidence stays on the owner's Mac,** as plan §10.8 says. The owner returns redacted exports, and chooses any further diagnostics to share (review of revision 3, finding 7).
5. **The Xcode window is the preferred path** for Apple builds and tests. The command-line path stays equivalent (review of revision 3, finding 6).

### 1.2 The review of revision 2

Its six findings were answered in revision 3 and are kept here: I-7 to I-13 (§3).

### 1.3 The review of revision 3 (2026-12-01)

- **The eight findings:** each was checked against the code at `1104a4f` and confirmed. They are I-14 to I-21 (§3).
- **Kept, as the owner asked:**
  - the corrected attempt-2 record (§2);
  - the `X1-macOS` and `X1-iOS` split (D-77);
  - the Results-tab diagnostics (§7 step 18);
  - the keychain decision;
  - the Handoff order (§5);
  - I-13's requirement for E-1 evidence from all three platforms.
- **The mapping:** §14 maps each finding to its sections and to the check that would catch a recurrence.

## 2. What attempt 2 showed (corrected; unchanged from revision 3)

| Evidence | Status | Source |
|---|---|---|
| Platform | **Mac:** MacBook Air 15-inch (M5), macOS 27.2.1 (26B131); Xcode 27.2 (27B52); SDKs macOS 27.2, iPhoneOS 27.2 and iPhoneSimulator 27.2. **iPhone and iPad:** models and OS versions weren't stated | `.xcresult`, build logs |
| iPhoneOS 27.2 SDK compile, inside the Mac test action | **Succeeded, credited.** All 69 `Apps/Proof` files and the package modules compiled for `arm64-apple-ios18.0` with 0 warnings and 0 errors. The app was signed with an Apple Development identity and an iOS team provisioning profile. It is the first real-SDK compile of the line-130 fix and the key-path bindings. One SDK serves the iPhone and the iPad | The test action's build log, in the `.xcresult` |
| macOS build | **Succeeded,** from Xcode's window. The 17:08 export is a 1.7 s up-to-date build that replays cached output, so it shows no compile diagnostics. The app was signed with a Mac team profile, ran sandboxed and launched under XCUITest | 17:08 log, `.xcresult` |
| iOS Simulator builds | **Succeeded, for the Simulator only.** Two builds, 17:11 and 17:12, both replay one 16:52 build and have no provisioning profile. They aren't device evidence and say nothing against a device build | 17:11 and 17:12 logs |
| Physical-device install, preflight and in-app self-check | **Not returned, for all three devices.** There was no build or install for the physical iPhone or iPad, no preflight output for any product, no in-app E-2 record and no harness run | — |
| E-2 cases | **`OV-APPLE-X1-01`: open.** The build succeeded; the preflight and the self-check are missing. **`-02` and `-03`: open.** The SDK compile is credited; the device build, install, preflight and self-check are missing. **None failed** | — |
| Smoke test on My Mac | **`FAIL`, with two separate failures:** (a) the iOS runner, built for iPhoneOS, couldn't launch on the Mac (I-1, the action's 2 errors); (b) the macOS test ran and failed at line 26 after pressing "Results" (I-2) | `.xcresult` |
| Smoke test on the physical iPhone and iPad | **Not run.** The iOS runner's failed launch on the Mac isn't an iOS run | — |
| N-1, E-1 | **Not run,** as far as the evidence shows. No results came back | — |
| The sheet's §6 assumptions | **None failed.** Two held: XcodeGen's `supportedDestinations` (LisaProof built for macOS, iPhoneOS and the Simulator), and the `dnssd` module name on iPhoneOS 27.2 (both files that import it compiled). The rest weren't reached | `.xcresult`, build logs |

**The causes, and how sure each is:**

| Issue | Cause | How sure |
|---|---|---|
| I-1 | Test plan `X1` lists both platforms' UI test targets, so on My Mac Xcode built and launched the iOS runner | **Shown** by the result bundle: the runner's path, its iPhoneOS build, and LaunchServices `-10661` |
| I-2 | `tap()` doesn't operate the macOS toolbar tab | **Unconfirmed.** The bundle shows the tap's target, its 5.1 s duration and Roster still selected, but can't show why |
| I-3 | Queries by title don't match macOS `Form` text fields | **Unconfirmed and latent.** It is inferred from the Roster form's hierarchy; Results never appeared |
| I-4 | Coverage collection fails in the App Sandbox | The failure is **shown** (3 warnings). Why coverage was on at all is **unconfirmed**: the plan doesn't ask for it |
| I-5, I-6 | Simulator builds, and up-to-date builds from Xcode's window | **Shown** by the logs |

## 3. Issues

| # | Issue | Fixed by (§7) |
|---|---|---|
| I-1 | Test plan `X1` holds both UI test targets, so on My Mac the iOS runner was launched there (`-10661`) | 15–17, 19, 22–24, 33, 48 |
| I-2 | On macOS, `tap()` on "Results" (`ProofSmokeUITests.swift:25`) didn't switch tabs. The test failed at line 26 | 18 |
| I-3 | **Latent:** the fields are found by their titles, which macOS shows as separate labels | 2, 12, 18 |
| I-4 | Coverage was collected without being asked for, and failed in the App Sandbox | 15, 16 |
| I-5 | The iPhone and iPad builds were Simulator builds. The sheet doesn't say that a Simulator build doesn't count, and the E-2 guide leaves out the preflight | 28–31, 33, 46, 48 |
| I-6 | The builds came from Xcode's window: no commit, and up-to-date logs with no compile | 13, 14, 17, 28, 36–38, 46, 48 |
| I-7 | **A false E-2 PASS path.** `runE2()` returns before the check when the run ID is missing (`ProofModel.swift:263-264`); `combinedStatus` passes an unpaired case on one passing record (`VerifyReport.swift:46-49`); the import checks no commit, platform or SDK | 7, 11, 12, 20, 26–30, 40–45 |
| I-8 | **The preflight isn't affirmative.** Tool failures are swallowed (`PreflightCommand.swift:86-92`), unreadable entitlements parse as `[:]` (`AppleSignedProduct.swift:32`), `stops:` exits 0, and the device check is skipped without `--device` | 22, 26, 27, 31–33, 48 |
| I-9 | **The commit isn't carried everywhere.** The target-level `LISA_PROOF_COMMIT: ""` (`Apps/project.yml:129`) overrides any xcconfig, so Xcode's window builds report "unknown" | 4, 7–9, 12–18, 33, 36–38, 40 |
| I-10 | **Plan resolution is unverified.** The plans name targets by name (`45bd246`), and the sheet's re-add step repairs only a local copy | 15–18, 29, 48 |
| I-11 | **The Results-tab failure can't be diagnosed.** `descendants(matching: .any)["Results"].firstMatch` hides ambiguity and records no tab state | 18 |
| I-12 | **Revision 2's attempt-2 table** didn't credit the iPhoneOS compile, and merged items with different statuses | 1 (§2 above) |
| I-13 | **E-1 passes on one device,** although its expected outcome needs every platform | 40, 41 |
| I-14 | **Builds aren't bound to their destination and product** (finding 1). See below | 3, 4, 17, 25, 28–31, 33, 40 |
| I-15 | **The origin of observations is lost** (finding 2). See below | 5, 6, 8–11, 40 |
| I-16 | **N-1 can't support the M6 decision** (finding 3). See below | 23, 24, 40, 41, 46, 50 |
| I-17 | **The preflight isn't strict for X1, and isn't scoped to it** (finding 4). See below | 21, 31–33, 36, 38, 52 |
| I-18 | **The commit isn't checked end to end** (finding 5). See below | 17, 18, 21, 28, 29, 31, 34–38 |
| I-19 | **The Xcode-window workflow is incomplete** (finding 6). See below | 17, 28, 29, 34, 35, 48 |
| I-20 | **Raw evidence leaves the Mac, and the redactor leaks** (finding 7). See below | 27, 43–45, 48, 49 |
| I-21 | **Revision 3's checks ran before their inputs existed** (finding 8). See below | §7 C0–C4, §8 |

**I-14 in detail:**
- **The stub:** revision 3 bound E-2 by the commit and a digest of `Bundle.main.executableURL`. In a Debug build that executable is a stub. Attempt 2's own build log links `LisaProof.debug.dylib` and `__preview.dylib` and builds the stub with `ConstructStubExecutorLinkFileList`, on both platforms.
- **The destination:** nothing tied a log to its destination, since the iPhone and iPad share `arm64-apple-ios18.0`. An Xcode-window export names no destination at all.
- **The product:** nothing tied a log to the product it signed.

**I-15 in detail:**
- **Nearby cells:** `ProofCellAggregator.nearbyRecord` keeps entries by `<case>@<role>` and design, and takes each check's latest (`ProofCellAggregator.swift:17-25`).
- **E-1:** `ProofFetchCaseEvaluator.record` keeps entries by case only (`ProofFetchCaseEvaluator.swift:35-40`).
- **The entry:** `ProofEvidenceEntry` has no build or nonce field.
- **The effect:** build A's measurements can be finished on build B, and an earlier nonce's entries still count after a retry.

**I-16 in detail:**
- **One design hides the other:** `combinedStatus` returns the first status that isn't PASS (`VerifyReport.swift:46-58`), so one Design B failure fails the whole cell and hides Design A.
- **Not checked:**
  - the nonce, against `pair-sessions.jsonl`;
  - the platforms, against the pair;
  - that two different devices supplied the two roles.
- **The nonce:** `pair-session` issues one nonce per cell, not one per design.

**I-17 in detail:**
- **Skipped checks:** `ApplePreflight.refusals` skips the device check when the profile has no device list, and skips the expiry and app-ID checks when those fields are missing (`ApplePreflight.swift:28-35`).
- **No bundle ID check:** it checks no bundle ID at all.
- **Too broad:** revision 3 would have changed bare and generic preflight as well.
- **The device hint:** the owner config example tells the owner to take a UDID from `xcrun devicectl list devices` (`owner-verify.example.json5:14`). That listing's identifier may not be the UDID a profile lists (A-12).

**I-18 in detail:**
- **The override:** `HarnessInfo.commit()` prefers `LISA_VERIFY_COMMIT` over HEAD (`HarnessInfo.swift:12`), so an X1 run can record a commit other than the checkout's.
- **The runner:** revision 3 compared the runner's commit with nothing.

**I-19 in detail:**
- **Where the result is stated:** revision 3 said an Xcode export's header states the result. In attempt 2's exports, the second line names the filter ("Showing Recent Messages") and the **last** line states the result ("Build succeeded    11/30/26, 5:08 PM    1.7 seconds").
- **Missing from the sheet:**
  - how to keep the products of different destinations apart, since the iPhone and iPad builds share `Debug-iphoneos` in one DerivedData;
  - how to check the `.xctestrun`;
  - how to establish success without an exit status.
- **Retries** could reuse DerivedData or a result bundle.

**I-20 in detail:**
- **The return:** revision 3 asked for raw logs and result bundles, against plan §10.8 (L3589–L3590).
- **The redactor's gaps:** `VerifyRedactor` misses two kinds of string:
  - home paths that a dot or a space breaks into runs shorter than 32 characters;
  - modern 25-character UDIDs, which its 32-character token rule doesn't reach.

**I-21 in detail:**
- Revision 3's step 33 checked the regenerated `CASES.md`, and mutated the revised owner sheet, before steps 34–37 created them.

## 4. Decisions to record (the next free numbers at the time of writing)

### D-77: two X1 test plans (the owner's decision of 2026-12-01; unchanged from revision 3)

- **Decision:** X1's UI tests run from two test plans in scheme `LisaProof`:
  - `X1-macOS`, holding `LisaOwnerUITests-macOS`, the default plan;
  - `X1-iOS`, holding `LisaOwnerUITests-iOS`, for the iPhone and iPad.

  `X1.xctestplan` is removed. Both plans:
  - set `"codeCoverage": false`;
  - name LisaProof as the target for variable expansion;
  - carry `LISA_PROOF_EXPANSION_TARGET = $(PRODUCT_NAME)` and `LISA_PROOF_COMMIT = $(LISA_PROOF_COMMIT)`.
- **Why:** a plan holding both platforms' targets always launches one runner on the wrong platform (I-1).
- **What it changes in the plan:** plan §10.8's "one test plan per session and area" (L3519) and "test plan `X1`" (L3520) become, for X1, one test plan per session and platform. `plans/R2.md` itself stays unchanged, as with D-61.
- **What stays:** the session name, its case IDs, and the label "harness test plan X1" in the proof's records (`ProofCellAggregator.swift:69`).
- **The trade-off:** ⌘U uses the default plan. Testing on an iPhone or iPad needs Product › Test Plan › X1-iOS first.

### D-78: X1's build and product identity, E-2's evidence, the strict X1 preflight and the commit

1. **The build identity:** a post-build script in LisaProof, "Lisa Proof build identity", runs on every build.
   - **What it writes:** `LisaProofBuildIdentity.plist` into the product, holding:
     - a fresh build-action UUID;
     - the commit;
     - `PLATFORM_NAME` and `SDK_NAME`;
     - `TARGET_DEVICE_MODEL`;
     - the SHA-256 of `TARGET_DEVICE_IDENTIFIER`.
   - **What it prints:** the same values as one line in the build log: `LISA_PROOF_BUILD_IDENTITY action=… commit=… platform=… sdk=… model=… device-sha256=…`.
   - **Sandboxing:** user-script sandboxing stays on, because the script's one output is declared.
   - **The raw UDID** never enters the product or the log.
2. **The product fingerprint** is a SHA-256 over a sorted manifest of `<relative path> TAB <SHA-256>` lines.
   - **The files it covers:**
     - every file in the bundle that starts with a Mach-O or universal-binary magic number: the stub `LisaProof`, `LisaProof.debug.dylib`, `__preview.dylib`, and any embedded framework, dylib or plug-in executable;
     - `Info.plist`;
     - `LisaProofBuildIdentity.plist`;
     - the embedded provisioning profile.
   - **What it leaves out:** other resources and `_CodeSignature/`. The Mach-O signatures already bind those.
   - **Who computes it:** the app, over its own installed bundle, and the preflight, over the `.app`. These are two implementations of one algorithm, cross-checked by execution on Linux.
3. **E-2's three parts per case,** bound by one build action and one fingerprint (§11.1):
   - **the build:** `attach-build` takes the log and the `.xctestrun` of the same `build-for-testing` action;
   - **the preflight:** the strict X1 preflight of the product;
   - **the self-check:** the imported app record.
4. **The strict X1 preflight** applies only to `preflight apple --run <X1 run> --case <E-2 case>`.
   - **What it checks:** §7 step 31's list.
   - **A missing required field** is a recorded reason, never a skipped check.
   - **Unchanged:** bare `preflight apple` (used by `quickstart`), the generic `--app` checks and the push checks.
5. **The commit:**
   - **X1 run creation refuses:**
     - a `LISA_VERIFY_COMMIT` that differs from HEAD;
     - a dirty tree;
     - a missing HEAD.
   - **It records:** the commit, and the configured LisaProof bundle ID and team (from the checkout's `Apps/project.yml` and signing xcconfigs).
   - **It writes** the git-ignored `Apps/Config/ProofCommit.local.xcconfig`.
   - **Where the SHA is then compared, exactly:**
     - the build-identity line;
     - the `.xctestrun`;
     - the product's `Info.plist` and identity file;
     - the app's records;
     - the runner's attachment.
6. **Schema:**
   - **Results** gain optional `buildAction`, `productFingerprint` and `ignoredEvidenceEntries`.
   - **Runs** gain an optional `x1` block (the configured bundle ID, the team and the commit's source).
   - **Each run** gains `apple-evidence.jsonl`, holding build, preflight and smoke records.
7. **A labelled test seam:** `LISA_VERIFY_APPLE_TOOLS=<dir>` replays recorded outputs of `codesign`, `security`, `xcrun` and `xcresulttool`, so the CLI paths can be exercised on Linux.
   - Output produced this way says so.
   - A device or live run refuses evidence produced through it.
8. **The assumptions** it rests on are §12's A-1 to A-12.

D-78 follows plan L3562's rule that the preflight reads the signed product, never build settings: the identity file is read from the signed product. It changes no requirement in `plans/R2.md`.

### D-79: the origin of observations, N-1 by design, E-1's coverage and the returns

1. **The origin rule.** Every evidence entry records the origin it was made under:
   - the build action and product fingerprint of the app that made it;
   - for a nearby-cell entry, also the context's issued nonce, role, pair, condition and design at that moment.

   A Finish counts an entry only when its origin matches the Finish's own:
   - **always,** the same build;
   - **for cell entries,** also the same nonce, role, pair, condition and design.

   **What may be reused:**
   - device-level permission observations, across cells and nonces, on the same build;
   - any entry across app relaunches, on the same build and, for cell entries, the same nonce. This is what the reconnect-after-kill check needs.

   **What may not:** anything across builds or nonces.

   **Older entries without an origin** never count. The record reports how many were ignored.
2. **A nonce per design pass.** `pair-session <cell> --design A|B` issues a nonce for that cell and design. The latest one is current; earlier ones for the same cell and design are superseded.
3. **N-1 by design and cell** (§11.3).
   - **When a record counts:** it is credited (§11.2), and it matches all of:
     - the run;
     - the case;
     - the case's condition;
     - the current nonce for its design;
     - the expected platform for its assigned role;
     - a device distinct from the other role's.
   - **Missing evidence is never reported as a failure.**
   - **A design is eligible when it passes all nine cells,** whatever the other design shows, as `Handoff.md` §8 says.
4. **E-1's coverage (I-13):** each E-1 case needs a credited PASS record from each of macOS, iOS and iPadOS.
5. **Returns** (plan §10.8, L3589–L3590):
   - **Raw evidence stays on the Mac.**
   - **The return** is the redacted export per device and per run.
   - **The redactor** also scrubs:
     - home paths, account and full names, and computer names;
     - device identifiers and names;
     - the team ID and signing identities;
     - bundle IDs.

## 5. Gate and order

1. **The owner's go-ahead,** after reviewing this file. A "check", "verify" or "report" request isn't one.
2. **`Handoff.md` §9 steps 1–5:**
   - inspect;
   - the run directory (§7.1);
   - the environment amendment;
   - the quota reader, tap, watchdog and guard (§7.4);
   - the resume record in `R2-CHECKPOINT.md` §9.

   The guard v3 question stays the owner's (`Handoff.md` §5). Without a decision, the guard is rebuilt to v2's rules, and pauses stay manual until it runs.
3. **This plan, as §9 step 6:** §7, in order.
4. **§9 step 7,** the M3 slice, follows once §7's records are committed. It doesn't wait for attempt 3: only M6's nearby transport and M7's retrieval design wait for X1 (`R2-CHECKPOINT.md` §6).

**Rules throughout** (`CONSTRICTION.md`, `Handoff.md` §4):
- **Commits:** one file-level operation per commit, with code, documents and records in separate commits, using the message form `add:`, `change:`, `remove:` or `record:`, then the path in backticks, then ` — what changed (M1 X1, D-nn)`.
- **No rewriting:** never amend, squash or rewrite a commit.
- **Check before commit:** every file is checked before it is committed, and after the last commit every committed file is compared with the file that was checked (C4).
- **Temporary files** go only under `.tmp/r2/<run>/`. They are never edited in place, overwritten or removed.
- **Claims:** no Apple build, run or test happens here, and every check carries its label.
- **The UI test change:** `ProofSmokeUITests.swift` is an R2 file, so P-07 doesn't apply. The change fixes the test's own defects (I-2, I-3, I-11). Every assertion stays, with the same condition and message; assertions and attachments are only added.

## 6. Affected files

| Step | File | Operation |
|---|---|---|
| 1, 58 | `docs/VERIFICATION-SCENARIOS.md` | record M1-8c, then M1-8d |
| 2 | `Apps/Proof/App/ProofAccessibilityID.swift` | add |
| 3 | `Apps/Proof/Results/ProofBundleFingerprint.swift` | add |
| 4 | `Apps/Proof/Results/ProofBuildIdentity.swift` | add |
| 5 | `Apps/Proof/Results/ProofEvidenceOrigin.swift` | add |
| 6 | `Apps/Proof/Results/ProofEvidenceEntry.swift` | change |
| 7 | `Apps/Proof/Results/ProofResultRecord.swift` | change |
| 8 | `Apps/Proof/Results/ProofEvidenceMapping.swift` | change |
| 9 | `Apps/Proof/Results/ProofCellAggregator.swift` | change |
| 10 | `Apps/Proof/Results/ProofFetchCaseEvaluator.swift` | change |
| 11 | `Apps/Proof/App/ProofModel.swift` | change |
| 12 | `Apps/Proof/Results/ResultsView.swift` | change |
| 13 | `Apps/Config/Proof.xcconfig` | add |
| 14 | `.gitignore` | change |
| 15, 16 | `Apps/OwnerVerification/TestPlans/X1-macOS.xctestplan`, `X1-iOS.xctestplan` | add |
| 17 | `Apps/project.yml` | change |
| 18 | `Apps/OwnerVerification/Shared/ProofSmokeUITests.swift` | change |
| 19 | `Apps/OwnerVerification/TestPlans/X1.xctestplan` | remove |
| 20 | `Harness/Sources/LisaVerifyKit/VerifyResultRecord.swift` | change |
| 21 | `Harness/Sources/LisaVerifyKit/VerifyRun.swift` | change |
| 22 | `Harness/Sources/LisaVerifyKit/X1LaunchTarget.swift` | add |
| 23 | `Harness/Sources/LisaVerifyKit/VerifyPairSession.swift` | change |
| 24 | `Harness/Sources/lisa-verify/PairSessionCommand.swift` | change |
| 25 | `Harness/Sources/LisaVerifyKit/VerifyBundleFingerprint.swift` | add |
| 26 | `Harness/Sources/LisaVerifyKit/VerifyAppleEvidence.swift` | add |
| 27 | `Harness/Sources/LisaVerifyKit/VerifyRunStore.swift` | change |
| 28 | `Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift` | add |
| 29 | `Harness/Sources/LisaVerifyKit/VerifyTestRunFile.swift` | add |
| 30 | `Harness/Sources/lisa-verify/AttachBuildCommand.swift` | add |
| 31 | `Harness/Sources/LisaVerifyKit/ApplePreflightX1.swift` | add |
| 32 | `Harness/Sources/lisa-verify/AppleToolRunner.swift` | add |
| 33 | `Harness/Sources/lisa-verify/PreflightCommand.swift` | change |
| 34 | `Harness/Sources/LisaVerifyKit/VerifyXcresultSummary.swift` | add |
| 35 | `Harness/Sources/lisa-verify/ReadXcresultCommand.swift` | add |
| 36 | `Harness/Sources/LisaVerifyKit/X1RunSetup.swift` | add |
| 37 | `Harness/Sources/lisa-verify/HarnessInfo.swift` | change |
| 38 | `Harness/Sources/lisa-verify/RunCommand.swift` | change |
| 39 | `Harness/Sources/lisa-verify/LisaVerifyCommand.swift` | change |
| 40 | `Harness/Sources/LisaVerifyKit/VerifyX1Credit.swift` | add |
| 41 | `Harness/Sources/LisaVerifyKit/VerifyReport.swift` | change |
| 42 | `Harness/Sources/lisa-verify/ReportCommand.swift` | change |
| 43 | `Harness/Sources/LisaVerifyKit/VerifyRedactor.swift` | change |
| 44 | `Harness/Sources/LisaVerifyKit/VerifyRedactedExport.swift` | change |
| 45 | `Harness/Sources/lisa-verify/ExportCommand.swift` | change |
| 46 | `Harness/Sources/LisaVerifyCases/X1Catalogue.swift` | change |
| 48 | `Harness/docs/SETUP-APPLE.md` | change |
| 49 | `Harness/docs/RESULTS.md` | change |
| 50 | `Harness/docs/PAIRED-SESSIONS.md` | change |
| 51 | `Harness/README.md` | change |
| 52 | `Harness/config/owner-verify.example.json5` | change |
| 53 | `Harness/docs/CASES.md` | change (regenerated) |
| 55, 56, 57 | `docs/DECISIONS.md` | record D-77, then D-78, then D-79 |
| 59 | `docs/REQUIREMENTS-MATRIX.md` | record |
| 60 | `R2-CHECKPOINT.md` | record |

**Unchanged on purpose:**
- `plans/R2.md`;
- both entitlements files, so the keychain group stays;
- `Package.swift` and `Package.resolved`;
- `E2ModuleSmokeCheck.swift`, the checks themselves;
- `ApplePreflight.refusals`, which the S-24 fixture `OV-HARNESS-PREFLIGHT-01` exercises and the generic path keeps using.

**One deliberate duplication:** the fingerprint algorithm exists twice, in steps 3 and 25. That keeps `Package.swift` and the app's package dependencies unchanged. Check C1.3 executes both implementations on the same bundles and requires equal results.

## 7. Steps

### A. Record attempt 2 first

1. `record: docs/VERIFICATION-SCENARIOS.md`: a new entry **M1-8c X1 attempt 2**, after M1-8b. It records:
   - §2's two tables, row by row, each item with its own status;
   - the causes, each with its confidence;
   - the keychain-group observation;
   - what wasn't returned.

   Check C0 runs before its commit.

### B. Code

Every file is edited first, then checked (C1), then committed one at a time in this order. New parameters have defaults and new types land before their users, so every commit builds. A failed check is fixed in the working tree before anything is committed.

**The app and the project**

2. `add: Apps/Proof/App/ProofAccessibilityID.swift`: `runContextHeader`, `runIDField`, `harnessNonceField` and `buildIdentityText`. It has no imports, and is compiled into the app and both UI test targets.
3. `add: Apps/Proof/Results/ProofBundleFingerprint.swift`: D-78 item 2's algorithm over a bundle directory. It uses Foundation and LisaCrypto, and it is portable.
4. `add: Apps/Proof/Results/ProofBuildIdentity.swift`: reads `LisaProofBuildIdentity.plist` from the app's bundle and computes the fingerprint once. It is "unknown" when either can't be read.
5. `add: Apps/Proof/Results/ProofEvidenceOrigin.swift`: the origin type and D-79's one selection rule, generic over the entries it filters. It is portable.
6. `change: Apps/Proof/Results/ProofEvidenceEntry.swift`: an optional `origin`.
7. `change: Apps/Proof/Results/ProofResultRecord.swift`: optional `buildAction`, `productFingerprint` and `ignoredEvidenceEntries`, all defaulting to nil.
8. `change: Apps/Proof/Results/ProofEvidenceMapping.swift`: every entry it makes carries its origin:
   - **a cell entry:** the build, plus the context's nonce, role, pair, condition and design;
   - **a device-level entry:** the build only.
9. `change: Apps/Proof/Results/ProofCellAggregator.swift`
   - **`nearbyRecord`** selects through the origin rule instead of `caseID` and design alone.
   - **Every record** carries the build action, the fingerprint and the count of ignored entries.
10. `change: Apps/Proof/Results/ProofFetchCaseEvaluator.swift`: `record` selects through the origin rule, by build only.
11. `change: Apps/Proof/App/ProofModel.swift`
    - **`runE2()`:** no silent return. Without a valid run ID, its outcome is "not run: enter the run ID from `lisa-verify run` first".
    - **Fetch evidence:** entries carry their origin.
    - **The E-2 record's required evidence** names D-78's three parts.
12. `change: Apps/Proof/Results/ResultsView.swift`
    - **A first section, "This build":** one `Text`, identified by `buildIdentityText`, showing the commit's first 12 characters, the build action's first 8 and the fingerprint's first 16.
    - **The run-context header and fields** get their identifiers, as in revision 3.
    - **The E-2 button** is disabled until the run ID is valid, and shows its outcome.
13. `add: Apps/Config/Proof.xcconfig`: `LISA_PROOF_COMMIT =` (empty by default), then `#include? "ProofCommit.local.xcconfig"`.
14. `change: .gitignore`: adds `Apps/Config/ProofCommit.local.xcconfig`.
15. `add: Apps/OwnerVerification/TestPlans/X1-macOS.xctestplan`
    - one target, `LisaOwnerUITests-macOS`, written by name as in `45bd246`;
    - `targetForVariableExpansion` LisaProof, `testTimeoutsEnabled` true, `"codeCoverage": false`;
    - the two environment entries of D-77.
16. `add: Apps/OwnerVerification/TestPlans/X1-iOS.xctestplan`: the same, with `LisaOwnerUITests-iOS`.
17. `change: Apps/project.yml`
    - **LisaProof's settings:** `Config/Proof.xcconfig` becomes its target xcconfig, and the target-level `LISA_PROOF_COMMIT: ""` is removed.
    - **LisaProof's build script:** a post-build script, "Lisa Proof build identity" (D-78 item 1).
      - It runs on every build (`basedOnDependencyAnalysis: false`).
      - Its one declared output is `$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/LisaProofBuildIdentity.plist`.
      - It uses only `/usr/bin/uuidgen` and `/usr/bin/shasum`.
    - **Both UI test targets:** their sources gain `Proof/App/ProofAccessibilityID.swift`.
    - **Scheme `LisaProof`:** its test plans become `X1-macOS` (default) and `X1-iOS`.
    - **The comments** at lines 103 and 167.
18. `change: Apps/OwnerVerification/Shared/ProofSmokeUITests.swift`. Revision 3's changes are kept:
    - one unique Results-tab control for each platform (macOS: `app.toolbars.tabGroups.tabs`; iOS and iPadOS: `app.tabBars.buttons`), asserted unique and hittable;
    - `click()` on macOS and `tap()` on iOS and iPadOS;
    - the selected-tab assertion (macOS `value` 1; iOS `isSelected`);
    - the header assertion;
    - the field identifiers;
    - the diagnostics attached on failure: the hierarchy, every tab's state before and after the press, every element labelled "Results", and a screenshot;
    - the second test, `testPlanExpandsLisaProofSettings`.

    **New:**
    - **Pass or fail,** the smoke test attaches the label of `buildIdentityText` (attachment `lisa-proof-app-build`). It asserts nothing about it.
    - **The second test** attaches its two values as plain text, `lisa-proof-commit` and `lisa-proof-expansion-target`.
19. `remove: Apps/OwnerVerification/TestPlans/X1.xctestplan`, once `git grep` finds no reference to it outside historical records.

**The harness**

20. `change: Harness/Sources/LisaVerifyKit/VerifyResultRecord.swift`: the three optional fields of step 7, last in `init`, with defaults.
21. `change: Harness/Sources/LisaVerifyKit/VerifyRun.swift`: an optional `x1` block: the configured bundle ID, the team, and the commit's source (`head`).
22. `add: Harness/Sources/LisaVerifyKit/X1LaunchTarget.swift`: the one mapping (Q-1) that `preflight` and `pair-session` both print from.

    | Device | E-2 case | Scheme | Test plan | Runner | Destination | Product platform | Device family | App platform |
    |---|---|---|---|---|---|---|---|---|
    | mac | `OV-APPLE-X1-01` | LisaProof | X1-macOS | `LisaOwnerUITests-macOS` | `'platform=macOS'` | `macosx` | Mac | macOS |
    | iphone | `OV-APPLE-X1-02` | LisaProof | X1-iOS | `LisaOwnerUITests-iOS` | `'platform=iOS,id=<UDID>'` | `iphoneos` | iPhone | iOS |
    | ipad | `OV-APPLE-X1-03` | LisaProof | X1-iOS | `LisaOwnerUITests-iOS` | `'platform=iOS,id=<UDID>'` | `iphoneos` | iPad | iPadOS |
23. `change: Harness/Sources/LisaVerifyKit/VerifyPairSession.swift`: an optional `design`, and the destination taken from the mapping.
24. `change: Harness/Sources/lisa-verify/PairSessionCommand.swift`: `--design A|B`, required for X1's nearby cells. Each device's line comes from the mapping.
25. `add: Harness/Sources/LisaVerifyKit/VerifyBundleFingerprint.swift`: the harness's copy of step 3's algorithm.
26. `add: Harness/Sources/LisaVerifyKit/VerifyAppleEvidence.swift`: the build, preflight and smoke records.
    - **Each record holds** the run, case, time, build action, fingerprint and commit, a verdict with its reasons, and the facts the record kind needs (§11).
    - **Device identifiers** appear only as SHA-256.
    - **A line without a known verdict** reads as "no verdict".
27. `change: Harness/Sources/LisaVerifyKit/VerifyRunStore.swift`
    - **`apple-evidence.jsonl`:** appended to and read.
    - **`local-sensitive.json`:** the run's register of strings that must never leave the Mac. It holds the account and full name, the computer name, device names and identifiers, the team ID, signing identities and bundle IDs. It is never exported.
28. `add: Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift`: judges a build log, from xcodebuild or exported from Xcode's window. It **accepts** a log only if all of these hold:
    - **The format:**
      - for xcodebuild's output, `** TEST BUILD SUCCEEDED **` (or `** BUILD SUCCEEDED **`) and exit status 0, which is required;
      - for an export from Xcode's window, line 2 reads "Showing All Messages" and the last non-blank line starts "Build succeeded". It has no exit status.
    - **No failures:** no `** … FAILED **`, "Build failed" or `error:` line.
    - **LisaProof itself compiled:** in its own section ("Build target LisaProof of project Lisa"), at least one `SwiftCompile` task "(in target 'LisaProof' …)", so the log isn't an up-to-date replay.
    - **The build identity:** exactly one `LISA_PROOF_BUILD_IDENTITY` line, whose:
      - commit is the run's;
      - platform and SDK are the case's (`macosx`, or `iphoneos`, never a Simulator);
      - model's family is the case's (iPhone or iPad);
      - `device-sha256` is the named device's.
    - **The triples:** LisaProof's link lines use the case's triple (`-apple-macos`, or `-apple-ios` without `-simulator`).
    - **The product:** a `CodeSign …/LisaProof.app` task, whose path is recorded as a digest.
    - **xcodebuild only:** if a `Command line invocation:` line names a destination `id`, its digest is the named device's.

    It reports everything it found, so a wrong rejection can be diagnosed.
29. `add: Harness/Sources/LisaVerifyKit/VerifyTestRunFile.swift`: judges the `.xctestrun`.
    - **It requires:**
      - format version 2;
      - one test configuration and one test target, whose `BlueprintName` is the case's runner;
      - a UI test bundle whose `UITargetAppPath` ends in `LisaProof.app`;
      - a file name naming the case's plan.
    - **The two expanded values,** if the file holds them, must be `LisaProof` and the run's commit. If the file holds them unexpanded, that is recorded as "expanded at run time" and checked by the second test (A-6).
30. `add: Harness/Sources/lisa-verify/AttachBuildCommand.swift`: `attach-build <run-id> <case> --log <file> --xctestrun <file> [--exit-status <n>] [--device <UDID>]`.
    - **`--device`** is required for the iPhone and iPad cases, and refused for the Mac.
    - **What it does:** keeps both files under `evidence/` by their digests, judges them, records the build record and prints what it found.
    - **It exits non-zero unless the build is accepted.**
31. `add: Harness/Sources/LisaVerifyKit/ApplePreflightX1.swift`: the strict verdict, a pure function of what the command read, used only for an X1 case in a recorded run.
    - **`ready` only if every check passes:**
      1. **The bundle is readable:** `Info.plist` parses, the identity file parses, and every fingerprinted file can be read.
      2. **The bundle ID:** `CFBundleIdentifier` is the run's configured LisaProof bundle ID.
      3. **The platform:** `DTPlatformName` and the identity file's platform are the case's. A Simulator product is reported as one.
      4. **The build action** is the case's latest accepted build. The product's path digest is that build's `CodeSign` path.
      5. **The commit:** `LisaProofCommit` and the identity file's commit are the run's.
      6. **The signature:** `codesign --verify --strict` exits 0. `codesign -dvv` shows an Apple Development authority and a team identifier equal to the run's team.
      7. **The entitlements:** `codesign -d --entitlements` exits 0 with a property list. Its application identifier is `<team>.<bundle ID>`, and `get-task-allow` is true.
      8. **The profile:** an embedded profile exists, and `security cms -D` exits 0. Each of these fields is present and matches:
         - `TeamIdentifier`, which is the run's team;
         - `ExpirationDate`, which is in the future;
         - the application identifier, which is exactly `<team>.<bundle ID>`;
         - `ProvisionedDevices`.
      9. **The device, for the iPhone and iPad:**
         - `--device` names it;
         - it is listed **explicitly** in `ProvisionedDevices` (`ProvisionsAllDevices` doesn't count);
         - its digest is the accepted build's `device-sha256`.
    - **Any missing field or failed tool** is a recorded reason.
32. `add: Harness/Sources/lisa-verify/AppleToolRunner.swift`
    - **What it does:** runs `codesign`, `security`, `xcrun` and `xcodebuild`, returning each one's output and exit status. Nothing is swallowed.
    - **The labelled seam (D-78 item 7):** with `LISA_VERIFY_APPLE_TOOLS` set, it replays recorded outputs instead.
33. `change: Harness/Sources/lisa-verify/PreflightCommand.swift`
    - **Unchanged:** bare `preflight apple` and `preflight apple --app …`, including the push options. Same output, same use of `ApplePreflight.refusals`, same exit status. They now run through the tool runner.
    - **New, `--run <run-id> --case <case> [--device <UDID>]`** with exactly one `--app`. It:
      - runs the strict X1 verdict;
      - prints the mapping line, each check with ok or its reason, the commit, the build action and the fingerprint, then `ready` or `stops: <reasons>`;
      - records the verdict, whatever it is;
      - exits 0 only on `ready`.
34. `add: Harness/Sources/LisaVerifyKit/VerifyXcresultSummary.swift`: judges a result bundle from `xcresulttool`'s JSON and its attachment export, both read as data. It **accepts** only if all of these hold:
    - **The run:** the plan and runner are the case's, and the device is physical, not a Simulator.
    - **The device:** its platform and family are the case's, and its identifier digest is the case's device. The Mac is exempt from the digest.
    - **The tests:** `testProofLaunchesWithBannerAreasAndRunContext` and `testPlanExpandsLisaProofSettings` both ran and passed, with no system failure.
    - **The attachments:**
      - `lisa-proof-commit` is exactly the run's 40-character commit;
      - `lisa-proof-expansion-target` is `LisaProof`;
      - `lisa-proof-app-build` shows the commit, build action and fingerprint prefixes of the case's ready preflight.
35. `add: Harness/Sources/lisa-verify/ReadXcresultCommand.swift`: `read-xcresult <run-id> <case> --xcresult <path>`.
    - **On the Mac,** it runs:
      - `xcrun xcresulttool get test-results summary --path …`;
      - `xcrun xcresulttool get test-results tests --path …`;
      - `xcrun xcresulttool export attachments --path … --output-path <new folder>` (A-7).
    - **Then** it reads the exported attachments' manifest and files, judges them and records the smoke record.
    - **It exits non-zero unless the result is accepted.** It never changes the bundle.
36. `add: Harness/Sources/LisaVerifyKit/X1RunSetup.swift`: the X1 run checks, as a pure function. It takes:
    - HEAD;
    - `LISA_VERIFY_COMMIT`;
    - the porcelain status;
    - `Apps/project.yml`, for LisaProof's `PRODUCT_BUNDLE_IDENTIFIER`, read as a narrow line-based extraction;
    - the signing xcconfigs, for `DEVELOPMENT_TEAM`.

    It refuses on any conflict or gap, and produces the local xcconfig's text.
37. `change: Harness/Sources/lisa-verify/HarnessInfo.swift`
    - **The version** becomes `lisa-verify 2 (R2 M1, D-78, D-79)`.
    - **`headCommit()`** is exposed apart from the override.
38. `change: Harness/Sources/lisa-verify/RunCommand.swift`: `run --mode device --session X1` runs `X1RunSetup`. Then it either:
    - refuses, printing the reason; or
    - records the run, writes `Apps/Config/ProofCommit.local.xcconfig` (git-ignored), and prints what it wrote.
39. `change: Harness/Sources/lisa-verify/LisaVerifyCommand.swift`: registers `attach-build` and `read-xcresult`.
40. `add: Harness/Sources/LisaVerifyKit/VerifyX1Credit.swift`: the report rules of §11. These are:
    - E-2's bound parts;
    - each device's smoke row;
    - crediting a record by its build and nonce;
    - N-1 by design and cell, with each design's eligibility;
    - E-1's coverage.
41. `change: Harness/Sources/LisaVerifyKit/VerifyReport.swift`
    - X1 owner cases use `VerifyX1Credit`. Every other case keeps `combinedStatus` unchanged.
    - New parameters default, so callers build unchanged.
42. `change: Harness/Sources/lisa-verify/ReportCommand.swift`: passes the evidence and the pair sessions.
43. `change: Harness/Sources/LisaVerifyKit/VerifyRedactor.swift`: new rules, before the existing ones:
    - home and account paths (`/Users/<name>/`, `/var/folders/…`), however short;
    - modern UDIDs (8 hexadecimal characters, a hyphen, then 16), UUID-shaped identifiers, and 40-hexadecimal strings other than the run's commit;
    - `Apple Development: …` and other signing identity names;
    - every string in the run's sensitive register.
44. `change: Harness/Sources/LisaVerifyKit/VerifyRedactedExport.swift`
    - **`--device <d>`** limits the export to one device's return (§10).
    - **The X1 summaries** are allowlisted fields only.
    - **Free text** goes through the redactor.
45. `change: Harness/Sources/lisa-verify/ExportCommand.swift`: `--device`, the evidence and the register.
46. `change: Harness/Sources/LisaVerifyCases/X1Catalogue.swift`
    - **E-2:**
      - **the steps:** §9.2's sequence, using the mapping;
      - **the required evidence:** the attached build, a ready preflight and the imported self-check;
      - **the expected outcome:** "The build is accepted, the preflight is ready for this device's product, and the imported self-check passes for that product".
    - **The nearby steps:** one `pair-session --design` per design pass.
    - **The header comment** names the two plans.

### C1. Code checks (step 47)

47. §8's C1, run after every edit of B and before any of B's commits.

### D. Documents (after B's commits)

48. `change: Harness/docs/SETUP-APPLE.md`: the owner's sheet, as §9 sets out, with the Xcode window first and the command line beside it.
49. `change: Harness/docs/RESULTS.md`:
    - the new result fields;
    - `apple-evidence.jsonl` and `local-sensitive.json`;
    - §11's report rules;
    - §10's redacted returns.
50. `change: Harness/docs/PAIRED-SESSIONS.md`:
    - one nonce per design pass;
    - superseded nonces;
    - the expected platform for each role;
    - two distinct devices.
51. `change: Harness/README.md`: the command table gains `attach-build` and `read-xcresult`, `preflight`'s X1 options, `pair-session --design` and `export --device`.
52. `change: Harness/config/owner-verify.example.json5`: the device hint names the UDID from `xcodebuild -showdestinations` or Xcode's Devices window, not `devicectl`'s listing (A-12).
53. `change: Harness/docs/CASES.md`: regenerated with `lisa-verify cases --markdown`, built from B's committed code.

### C2. Document checks (step 54)

54. §8's C2, run after every edit of D and before any of D's commits.

### E. Records (after D's commits)

55. `record: docs/DECISIONS.md`: D-77.
56. `record: docs/DECISIONS.md`: D-78.
57. `record: docs/DECISIONS.md`: D-79.
58. `record: docs/VERIFICATION-SCENARIOS.md`: a new entry **M1-8d X1 attempt 3: the fix and its Linux checks**. It records:
    - the commits;
    - every check of C1 and C2 with its label and result;
    - the assumptions still open (§12);
    - what isn't shown.
59. `record: docs/REQUIREMENTS-MATRIX.md`: the X1 row (line 133).
60. `record: R2-CHECKPOINT.md`: §6, §10 and §11.

### C3 and C4. Record checks, then the final comparison (steps 61–62)

61. §8's C3, run after every edit of E and before any of E's commits.
62. §8's C4, run after the last commit.

### F. The request

63. **The request for attempt 3,** naming the head commit, with §9 and §10.

## 8. Checks

Every check's input exists before it runs. Logs go to new files under `.tmp/r2/<run>/x1/`, named with the UTC time. Nothing in them is committed.

### C0. Before step 1's commit

- **[Linux-run] The entry against §2:** M1-8c is checked row by row against §2. Every item has its own status, and every cause its confidence.
- **[Linux-run] Privacy:** a grep of its diff finds no Apple ID, team ID, device identifier or account name.
- **[Linux-run] Its SHA-256** is recorded.

### C1. After B's edits, before B's commits

1. **[Linux-stand-in] The `Handoff.md` §7.3 type-check, rebuilt,** over every `Apps/Proof` file, now 73.
   - **The stand-ins:** the SwiftUI stand-in gains `accessibilityIdentifier(_:)`, `Section(content:header:)` and `disabled(_:)`.
   - **Expected:**
     - in the ios and macos passes: 0 errors and 0 warnings, on Swift 6.4.2 and 6.4.3;
     - in the baseline: exactly attempt 1's error, at 130:17.
2. **[Linux-stand-in] The UI test file,** compiled as its own module, `LisaOwnerUITests`, in Swift 6 mode.
   - **The XCTest stand-in has two variants:** an iOS one with `tap()` and no `click()`, and a macOS one with `click()` and no `tap()`. The macOS variant is stricter than the SDK on purpose.
   - **The two passes:** the ios pass compiles the file as it is. The macos pass uses a copy with `os(macOS)` replaced by `true`.
   - **Which XCTest loads:** the stand-in shadows Linux's own XCTest, which has no `XCUIApplication`, so a pass shows the stand-in was loaded.
   - **Expected:** 0 errors and 0 warnings.
3. **[Linux-run] The app's portable rules, executed.** A temporary package compiles copies of `ProofEvidenceOrigin.swift` and `ProofBundleFingerprint.swift`, checked by SHA-256, with test-only entry types.
   - **O1, a build change between measurement and Finish:** build A's entries are excluded when B finishes. Their checks read "not yet observed", never PASS.
   - **O2, a nonce change between measurement and Finish:** the earlier nonce's cell entries are excluded.
   - **O3, device-level entries:** permission entries count across cells and nonces on the same build, and don't count on another build.
   - **O4, older entries without an origin:** excluded, and counted in `ignoredEvidenceEntries`.
   - **F1, the macOS layout:** `Contents/MacOS/LisaProof`, `LisaProof.debug.dylib`, `__preview.dylib`, `Contents/Info.plist`, the identity file and `embedded.provisionprofile` are all covered.
   - **F2, the iOS layout:** the same, at the bundle root, with `embedded.mobileprovision`.
   - **F3, the debug dylib:** changing one byte of `LisaProof.debug.dylib` changes the fingerprint. Changing an asset outside the manifest doesn't.
   - **F4, the cross-check:** the harness's implementation (step 25) gives the same value as the app's over the same bundles.
4. **[Linux-run] The build-identity script,** run as an adapted copy (only its tool paths are mapped to Linux's) with synthetic build settings.
   - **Expected:** the plist's keys and the log line's form. An empty `TARGET_DEVICE_IDENTIFIER` leaves `device-sha256` empty.
5. **[Linux-run] The harness regression tests,** a swift-testing package in `x1/harness-v1/`.
   - **How it is built:** it compiles byte-identical copies of `Harness/Sources/LisaVerifyKit/*.swift` (checked by SHA-256 before every run) against the root package's `LisaCrypto` and `LisaSQLite` products.
   - **E-2's rule:**
     - **R1:** a manual `observe --status pass` alone stays "waiting".
     - **R2:** a complete, bound case passes.
     - **R3:** each mismatch is named: the commit ("unknown", or another one), the platform, a Simulator SDK, the build action, the fingerprint.
     - **R4:** a failed build, preflight or self-check gives FAIL.
     - **R5:** the latest record of a part decides, with earlier ones listed.
     - **R6:** the fixture cases' statuses are unchanged.
   - **Binding the build** (finding 1):
     - **B1, a swapped log:** the iPhone's log attached to the iPad case is rejected for its model family and device digest. Even if it were accepted, the iPad product's build action wouldn't match it.
     - **B2, a stale log:** an Xcode-window log of build action 1, paired with a newer product of action 2, gives the preflight `stops: the product's build action isn't the attached build's`.
     - **B3, a changed payload at the same commit:** one byte changed in `LisaProof.debug.dylib` keeps the action and the commit. The self-check's fingerprint then differs from the preflight's, giving "evidence mismatch".
     - **B4, attempt 2's three real exports** (redacted copies in the run directory): rejected. They show "Showing Recent Messages", no LisaProof `SwiftCompile`, no identity line, and, in two of them, Simulator triples. Their last-line status is still read correctly.
     - **B5, the representative Xcode-window fixture (§12.2):** accepted. Each variant is rejected: "Showing Recent Messages", no identity line, another commit in the identity line, a last line "Build failed", an `error:` line, a `CodeSign` for another path.
     - **B6, the xcodebuild fixture:** accepted. Each variant is rejected: exit 65, no exit status, a `Command line invocation:` destination whose digest isn't the identity line's.
     - **B7, `.xctestrun` fixtures:** two targets, the other runner, another plan name and another expanded commit are each rejected. Unexpanded values are accepted, with the note "expanded at run time".
   - **Crediting by origin and nonce:**
     - **O5:** a record whose nonce wasn't issued, or whose build has no ready preflight on its platform, isn't credited.
   - **N-1** (finding 3):
     - **N1, Design A alone:** A is judged cell by cell, and B shows "waiting: no records" in every cell.
     - **N2, one device supplying both roles,** by the same platform or the same fingerprint: "evidence mismatch".
     - **N3, the nonce:** an unissued nonce gives a mismatch. A superseded nonce gives "superseded", which isn't counted, while the current nonce's records decide.
     - **N4, A passes all nine cells and B fails one:** A is "eligible", and B is "not eligible: FAIL in MP-02". Each cell shows A's and B's results separately, and no cell collapses to one FAIL.
     - **N5, the platforms:** a sender record from the wrong platform for the pair's order gives a mismatch.
     - **N6, missing against failed:** a credited record whose checks weren't all observed gives "waiting: not yet observed …". A credited FAIL gives FAIL.
   - **E-1:**
     - **E1:** credited PASS records from macOS and iOS only give "waiting: no record from iPadOS".
   - **The strict preflight** (finding 4):
     - **P1:** a differently identified but validly signed app gives `stops: CFBundleIdentifier isn't the configured LisaProof bundle ID`.
     - **P2:** a missing device list gives `stops: the profile has no device list`.
     - **P3:** an unlisted device, and `ProvisionsAllDevices` without the device, each give `stops`.
     - **P4:** a missing `ExpirationDate`, `TeamIdentifier`, application identifier or entitlements each give `stops`, with the missing field named.
     - **P5:** an application identifier that isn't `<team>.<bundle ID>`, a signing team other than the run's, or `get-task-allow` false each give `stops`.
     - **P6:** an unreadable bundle, a Simulator product, the wrong build action or the wrong commit each give `stops`.
     - **P7:** a complete product gives `ready`.
   - **The mapping (Q-1):**
     - **M1:** for mac, iphone and ipad, the lines `pair-session` and `preflight` print both come from `X1LaunchTarget` and equal step 22's table.
   - **The commit** (finding 5):
     - **K1, X1 run setup:** `LISA_VERIFY_COMMIT` other than HEAD is refused. Equal to HEAD, it is accepted, with source `head`. Unset, HEAD is used. A dirty tree, a missing HEAD, a missing bundle ID or a missing team are each refused, with the reason.
     - **K2, a well-formed but wrong 40-character SHA** in each place:
       - the identity line: rejected;
       - the `.xctestrun`: rejected;
       - `Info.plist`: `stops`;
       - the app record: "evidence mismatch";
       - the runner's attachment: rejected.
   - **The smoke reader** (A-7's shapes as fixtures):
     - **S1:** both tests passed on the case's physical device: accepted.
     - **S2:** each of these is rejected: the other runner, the other plan, a Simulator device, a missing attachment, an app-build attachment from another build.
     - **S3:** a failure shaped like attempt 2's (a system failure, and the macOS test failing at line 26) gives FAIL, with both causes.
   - **Redaction** (finding 7):
     - **X1, failure paths:** a short home path, a modern UDID, a device-identifier UUID, a device name, the team ID, a signing identity and the bundle ID, placed in preflight reasons, build errors, test failure messages and causes. None of them appears in the export, and the verdicts survive.
     - **X2, a successful run:** none of them appears.
     - **X3, the canaries:** S-24's planted canaries still never appear.
6. **[Linux-run] The CLI entry points,** using the built `lisa-verify` with its home in the run directory:
   - **The builds and suites:**
     - the debug build with tests into `.build/r2-run`: 0 warnings, 0 errors;
     - the R1 suite: 376 tests in 66 suites;
     - `run --mode fixture`: 9 of 9 PASS (S-24).
   - **Bare preflight:** `quickstart` and bare `preflight apple` print the same lines as HEAD's binary does for the same home, and exit 0.
   - **Through the recorded-tool seam:**
     - `preflight apple --app` (generic), with and without the push options, prints the same lines and exit status that HEAD's code produces for those inputs;
     - the strict X1 path gives P1, P2 and P3 through `preflight apple --run --case --device`;
     - a device run refuses to record a verdict made through the seam.
   - **The other commands:**
     - `pair-session --design`;
     - `attach-build` on B5's and B6's fixtures;
     - `read-xcresult` through the seam on S1–S3;
     - `run --mode device --session X1` against this checkout, read-only: accepted. With `LISA_VERIFY_COMMIT` set to another SHA: refused.
     - `report`, and `export --redacted [--device]`, on a synthetic run that covers R1–R5, N1–N6 and X1–X2.
7. **[Linux-run] The file checks:**
   - **The plan check:** each plan's JSON, its one target, coverage off, LisaProof as the expansion target, and the two environment entries. Its control is HEAD's `X1.xctestplan`.
   - **The project check** (a line-and-indentation check, since no YAML parser, Ruby or XcodeGen is installed here). It requires:
     - LisaProof's target xcconfig, and no target-level `LISA_PROOF_COMMIT`;
     - the identity script, with its declared output and `basedOnDependencyAnalysis: false`;
     - the scheme's two plans;
     - no `X1.xctestplan`;
     - the identifier file in both UI test targets.

     Its control is HEAD's `project.yml`.
   - **The ignore check:** the `.gitignore` entry.
8. **[Linux-run] Negative controls on the code.** Each mutated copy must fail its check:
   - **§7.3's six,** in the ios pass;
   - **misspelled identifiers,** in `ResultsView.swift` and in the test;
   - **`tap()` on the macOS path;**
   - **the press restored to `firstMatch`;**
   - **the aggregator without the origin rule,** which O1 and O2 must catch;
   - **a fingerprint over the main executable only,** which F3 and B3 must catch;
   - **a strict preflight that accepts a missing device list,** which P2 must catch;
   - **a redactor without the UDID rule,** which X1 must catch.
9. **[Linux-run] `swift format lint`** on every changed Swift file.
10. **[Linux-run] The SHA-256 of every checked file** is recorded.

### C2. After D's edits, before D's commits

1. **[Linux-run] `CASES.md`:** `lisa-verify cases --markdown`, built from B's committed code, is byte-identical to the edited `CASES.md`.
2. **[Linux-run] The sheet's checks:**
   - every logged command-line step sets `set -o pipefail` and keeps `$?` in a file;
   - every try and destination folder is created with a guard against an existing path;
   - no step names an existing result bundle or DerivedData path.

   Its control is a copy of the revised sheet with one guard removed.
3. **[Linux-run] Privacy:** a grep of D's diffs.
4. **[Linux-run] The SHA-256 of every checked document** is recorded.

### C3. After E's edits, before E's commits

1. **[Linux-run] M1-8d's results:** every result it states is traced to its log in C1 or C2.
2. **[Linux-run] The numbers:** the decision numbers are the next free ones, with no collision.
3. **[Linux-run] Privacy:** a grep of E's diffs.
4. **[Linux-run] The SHA-256 of every checked record** is recorded.

### C4. After the last commit

- **[Linux-run] The comparison:** every file committed by steps 1–60 is byte-identical to the file its check recorded (`git show <commit>:<path>` hashed against the recorded SHA-256).
- **[Linux-run] The state:** the tree is clean, and `plans/R2.md` is unchanged.

## 9. Attempt 3: the owner's sheet (`Harness/docs/SETUP-APPLE.md`)

All of it happens on the Mac, from one checkout and one run per try.
- **A try** is one pass at one commit.
- **A new try:** a corrected plan, a new commit, or any retry that would need a build. It gets a new try number, a new worktree, new folders and a new run. Earlier tries stay untouched as evidence.

### 9.0 Once, before attempt 3

- **On the iPhone and iPad:** Developer Mode on; Settings › Developer › Enable UI Automation; paired with the Mac and trusted.
- **Each UDID:** take it from Xcode's Window › Devices and Simulators ("Identifier"), or from `xcodebuild -showdestinations -scheme LisaProof` (the `id:`). That is the identifier the profile lists (A-12).

### 9.1 Each try: the checkout, the run and the clean generation

```sh
set -o pipefail
n=1                                                  # the next unused try number
TRY=~/LisaVerify/x1a3/try-$n; mkdir -p ~/LisaVerify/x1a3 && mkdir "$TRY"   # fails if this try exists: use the next n
git worktree add --detach ~/lisa-x1a3-try$n <commit>   # in your Lisa repository, after fetching <commit>
cd ~/lisa-x1a3-try$n
git rev-parse HEAD                                   # must print <commit>
git status --porcelain                               # must print nothing
swift run lisa-verify run --mode device --session X1 2>&1 | tee "$TRY/run.txt"; echo $? > "$TRY/run.exit"
#   Refuses a LISA_VERIFY_COMMIT other than HEAD, a dirty tree or no HEAD. Records the commit and the configured
#   LisaProof bundle ID and team, and writes Apps/Config/ProofCommit.local.xcconfig. Note RUN=<run-id>.
(cd Apps && xcodegen generate --spec project.yml)    # a fresh worktree makes this a clean generation
xcodebuild -project Apps/Lisa.xcodeproj -scheme LisaProof -showTestPlans > "$TRY/test-plans.txt"  # X1-macOS, X1-iOS
```

- **Don't set `LISA_VERIFY_COMMIT`.**
- **Don't open the test plans in Xcode's editor,** which may rewrite them.
- **Signing:** the team setting comes from the tracked `Signing.xcconfig`. A `Signing.local.xcconfig`, if you use one, must be copied into the worktree.

### 9.2 Each destination: My Mac, then the iPhone, then the iPad

| Device | `D` | `CASE` | `PLAN` | `DEST` | The product, under `$TRY/$D/dd/Build/Products/` |
|---|---|---|---|---|---|
| My Mac | `mac` | `OV-APPLE-X1-01` | `X1-macOS` | `platform=macOS` | `Debug/LisaProof.app` |
| iPhone | `iphone` | `OV-APPLE-X1-02` | `X1-iOS` | `platform=iOS,id=<iPhone UDID>` | `Debug-iphoneos/LisaProof.app` |
| iPad | `ipad` | `OV-APPLE-X1-03` | `X1-iOS` | `platform=iOS,id=<iPad UDID>` | `Debug-iphoneos/LisaProof.app` |

Finish each destination before starting the next. Its E-2 row and its smoke row must both be PASS in the report, and its evidence must be kept under `$TRY/$D/`.

**In Xcode's window (preferred).** Run `D=… CASE=… PLAN=… UDID=…` in the Terminal first, then `mkdir "$TRY/$D"`, which fails if that folder exists.
1. **DerivedData for this destination:** File › Project Settings… › Derived Data: Custom Location, set to `$TRY/$D/dd`, which must not exist yet. One fresh folder per destination and per try means no earlier build, `.xctestrun` or result bundle can be reused, and the iPhone's and iPad's products stay apart.
2. **Scheme and destination:**
   - scheme LisaProof;
   - the physical destination: "My Mac", or the iPhone or iPad by name, never a Simulator;
   - Product › Test Plan › `$PLAN`.
3. **The build:** Product › Build For › Testing. The window's "Build Succeeded" is informational. Success is established in step 6.
4. **The build log:**
   - Report navigator › that build;
   - set the filter to All, and to All Messages, not Recent;
   - export it as in attempt 2, to `$TRY/$D/build.txt`.
5. **The test run file:** `$TRY/$D/dd/Build/Products/LisaProof_${PLAN}_*.xctestrun`. There is exactly one, since the folder is fresh.
6. **Attach:** `swift run lisa-verify attach-build $RUN $CASE --log "$TRY/$D/build.txt" --xctestrun <that file> --device $UDID`. Leave out `--device` for the Mac. It must print "accepted" and exit 0. This is the build's success, for a window action with no exit status.
7. **Preflight:** `swift run lisa-verify preflight apple --app "$TRY/$D/dd/Build/Products/<product>" --run $RUN --case $CASE --device $UDID 2>&1 | tee "$TRY/$D/preflight.txt"`. It must print `ready` and exit 0. Leave out `--device` for the Mac.
8. **The smoke tests:** Product › Perform Action › Test Without Building. The Test navigator's result is informational. Success is established in step 9.
9. **The result bundle:** `$TRY/$D/dd/Logs/Test/` holds exactly one `.xcresult`. Run `swift run lisa-verify read-xcresult $RUN $CASE --xcresult <it>`. It must print "accepted" and exit 0. To find the bundle from the window instead, use the test's context menu in the Report navigator › Show in Finder.
10. **The installed bundle:** the test run installed the product it tested. On the device, open Lisa Proof › Results. "This build" must show the commit, build-action and fingerprint prefixes that the preflight printed. If it doesn't (for example, after a Product › Run that rebuilt), install the preflighted product:
    - iPhone or iPad: Window › Devices and Simulators › the device › Installed Apps › + › the `.app` from step 7, or `xcrun devicectl device install app --device $UDID <that .app>`;
    - Mac: quit Lisa Proof and open the `.app` from step 7 in Finder.

    If a rebuild was needed, it is a new build. Repeat steps 3–9 into a new destination folder (`$TRY/$D-2`).
11. **The self-check:**
    - enter `$RUN` in the run ID field;
    - press "Run the portable-module check and write its record", and the outcome must read "PASS, record written to `$RUN`";
    - export `results.jsonl` to the Mac, and run `swift run lisa-verify import-diagnostics $RUN <file>`.
12. **Before the next destination:**
    - run `swift run lisa-verify report $RUN > "$TRY/$D/report.txt"`;
    - this device's E-2 row and smoke row must both be PASS;
    - if a row isn't PASS, its cause names the part to fix (§11).

**On the command line (equivalent),** for example the iPhone:

```sh
set -o pipefail
D=iphone CASE=OV-APPLE-X1-02 PLAN=X1-iOS DEST='platform=iOS,id=<iPhone UDID>' UDID=<iPhone UDID>
OUT="$TRY/$D"; mkdir "$OUT"                          # fails if it exists: use D=$D-2 for a second build
xcodebuild build-for-testing -project Apps/Lisa.xcodeproj -scheme LisaProof -testPlan $PLAN -destination "$DEST" \
  -derivedDataPath "$OUT/dd" 2>&1 | tee "$OUT/build.txt"; echo $? > "$OUT/build.exit"
swift run lisa-verify attach-build $RUN $CASE --log "$OUT/build.txt" --exit-status $(cat "$OUT/build.exit") \
  --xctestrun "$OUT"/dd/Build/Products/LisaProof_${PLAN}_*.xctestrun --device $UDID
APP="$OUT/dd/Build/Products/Debug-iphoneos/LisaProof.app"        # the Mac: …/Build/Products/Debug/LisaProof.app
swift run lisa-verify preflight apple --app "$APP" --run $RUN --case $CASE --device $UDID 2>&1 \
  | tee "$OUT/preflight.txt"; echo $? > "$OUT/preflight.exit"
xcodebuild test-without-building -project Apps/Lisa.xcodeproj -scheme LisaProof -testPlan $PLAN -destination "$DEST" \
  -derivedDataPath "$OUT/dd" -resultBundlePath "$OUT/test.xcresult" 2>&1 | tee "$OUT/test.txt"; echo $? > "$OUT/test.exit"
swift run lisa-verify read-xcresult $RUN $CASE --xcresult "$OUT/test.xcresult"
```

- **The commit** comes from the local xcconfig that run creation wrote, so the window and the command line build alike. A conflicting value is caught at `attach-build`.
- **A result bundle path that already exists** makes `xcodebuild` refuse, which keeps earlier evidence.
- **Then** steps 10–12 as above.

### 9.3 N-1 and E-1, in the same run, after all three destinations pass

- **Each cell and design:**
  1. Run `swift run lisa-verify pair-session <cell> --devices <pair> --condition <condition> --design A --run $RUN`.
  2. Enter its nonce, the role, the pair and the condition on both devices.
  3. Measure and Finish on both devices, then export and import both devices' files.
  4. Repeat with `--design B`, which issues a new nonce.
- **A retry of a cell's design:**
  - run a new `pair-session` for that cell and design; the earlier nonce becomes superseded;
  - enter the new nonce on both devices;
  - redo every cell-level check;
  - device-level permission checks carry over on the same build.
- **After a rebuild or reinstall of another bundle on a device:**
  - preflight that product (§9.2 steps 4–9);
  - redo every unfinished measurement on that device;
  - records already finished on a credited build keep their credit.
- **E-1:** each `FETCH` case on each of the three devices: Finish, export and import.

### 9.4 If a plan's target needs re-adding

**The signs:**
- `-showTestPlans` doesn't list a plan;
- `attach-build` rejects the `.xctestrun`;
- the plan editor shows a target as missing.

**What to do:**
1. **Stop.** No run from a repaired plan counts.
2. Re-add the target in Xcode's plan editor. Share `git diff -- Apps/OwnerVerification/TestPlans/`, which holds only target identifiers, and `test-plans.txt`.
3. Run `xcodegen generate` again and confirm that the target's identifier in the project hasn't changed.
4. Claude commits the corrected plan and names the new commit.
5. Start a new try (§9.1), which preserves this one's evidence.

### 9.5 At the end of a try

```sh
git -C ~/lisa-x1a3-try$n status --porcelain > "$TRY/final-status.txt"   # must be empty
swift run lisa-verify report $RUN > "$TRY/summary.txt"
for d in mac iphone ipad; do swift run lisa-verify export $RUN --redacted "$TRY/return-$d.json" --device $d; done
swift run lisa-verify export $RUN --redacted "$TRY/return-run.json"
```

## 10. What to return, and what stays on the Mac

**Return,** for example in `OwnerTests-Results/attempt-3/`: the redacted exports only, `return-mac.json`, `return-iphone.json`, `return-ipad.json` and `return-run.json`.

**A per-device return holds allowlisted fields and redacted text** — enough to review:

| Part | What it holds |
|---|---|
| The build | Verdict; final status line; LisaProof compile-task count; platform, SDK, model family and triple; device digest; commit; build action; the log's digest |
| The `.xctestrun` | Plan; runner; UI target name; the two values, or "expanded at run time" |
| The preflight | Verdict; each check with its reason; profile kind and expiry date; device listed (yes or no); commit; build action; fingerprint |
| The smoke tests | Plan; runner; device platform, model family and whether it is physical; each test and its result; redacted failure messages; the three attachments' comparisons |
| The self-check | Status and its checks; bound or not, with the reason |
| Verdicts | This device's E-2 case; its N-1 roles, by cell and design; its E-1 cases |

**The run's return** holds:
- the run's commit, Xcode version and harness version;
- the report's sections (§11);
- each design's N-1 eligibility.

**Stays on the Mac:**
- the build logs and `.xctestrun` files;
- the preflight text;
- the result bundles, with their screenshots, hierarchy dumps and attachments;
- the app's `evidence.jsonl` traces;
- the run store, including `local-sensitive.json`.

**Investigating a failure:** Claude names the diagnostic it needs, for example the failing test's hierarchy attachment, and the owner chooses whether to share it.

## 11. Report rules

### 11.1 E-2: three parts, bound together

| Part | Accepted when |
|---|---|
| The build | §7 step 28's judge accepts the log and step 29's judge accepts the `.xctestrun` |
| The preflight | The strict X1 verdict is `ready` for the build's action |
| The self-check | An imported PASS record for the case. Its run ID is the run; its platform is the case's (iOS for `-02`, iPadOS for `-03`); its SDK is the device SDK; its commit is the run's; its model's family is the build's; its build action and fingerprint are the ready preflight's |

- **The latest record of each part decides.** Earlier records are listed in the cause.
- **The case's status** is the first of these that applies:
  1. **FAIL:** a part failed. That is a failed build, a `stops`, or a FAIL self-check.
  2. **Evidence mismatch:** a part is present but doesn't match.
  3. **Waiting:** a part is missing, or a preflight line has no verdict.
  4. **PASS.**
- **A manual observation** is listed as "manual (not counted for E-2)".

### 11.2 Smoke rows and crediting

- **Each device has a smoke row,** from its latest smoke record (§7 step 34): PASS, FAIL, evidence mismatch or waiting.
- **An N-1 or E-1 record is credited** only when all of these hold:
  - its commit is the run's;
  - its build action and fingerprint match a ready preflight on its platform;
  - for N-1, its nonce is issued.
- **An uncredited record** shows as "not credited: <reason>".

### 11.3 N-1: each design across the nine cells

- **The grid:** for each design, nine cells: the three pairs × the three conditions.
- **A design's cell is PASS** when both roles have a credited, matching PASS record. Matching means:
  - the run and the case;
  - the case's condition;
  - the cell and design's current nonce;
  - the pair's expected platform for each role;
  - two distinct devices, by platform and fingerprint.
- **Otherwise the cell is, in this order:**
  1. **FAIL:** a credited, matching record failed. This is an observed failure.
  2. **Evidence mismatch:** records exist but don't match.
  3. **Waiting:** a role has no credited record, or its checks weren't all observed. This is missing evidence, not a failure.
- **Superseded nonces'** records are listed and not counted.
- **Eligibility:** a design is eligible when all nine of its cells are PASS, whatever the other design shows. The report states each design's eligibility separately.
- **The selection** is recorded by Claude, and only from a pass (`Handoff.md` §8).

### 11.4 E-1 and every other case

- **E-1** is PASS only with credited PASS records from macOS, iOS and iPadOS. Otherwise it is FAIL (a credited failure) or "waiting: no record from <platform>".
- **Every other case** is reported as today.

## 12. Assumptions about Apple's tools, to confirm on the Mac

### 12.1 The assumptions

| # | Assumption | What confirms it in attempt 3 | If it doesn't hold |
|---|---|---|---|
| A-1 | A development install copies the fingerprinted files unchanged | The self-check's fingerprint equals the preflight's | Evidence mismatch with both values; the binding is revisited, not bypassed |
| A-2 | For a connected-device destination, Xcode sets `TARGET_DEVICE_IDENTIFIER` and `TARGET_DEVICE_MODEL`, from the window and from `xcodebuild` | The identity line's `model` and `device-sha256` are filled | `attach-build` rejects the iOS log. The command line's `Command line invocation:` destination becomes the binding, and the window path waits for a fix |
| A-3 | An "All Messages" export reads "Showing All Messages" on line 2, includes the identity script's output, and ends with "Build succeeded …" for Build For Testing | `attach-build` accepts the export | The judge is corrected from the real export, which the owner chooses to share. The command-line path still works |
| A-4 | Script sandboxing lets the identity script run `uuidgen` and `shasum` and write its declared output | The identity file exists in the product | The build fails visibly; the script is adjusted |
| A-5 | xcodebuild prints `Command line invocation:` with the destination | B6's check is satisfied on real output | That check is skipped, with a note; the identity line still binds |
| A-6 | The plans' `$(…)` values expand from LisaProof's settings, in the `.xctestrun` or at run time | The `.xctestrun` values, or the second test's attachments | The second test fails and names it |
| A-7 | `xcresulttool get test-results summary` and `tests`, and `export attachments`, exist in Xcode 27.2 with the JSON and manifest shapes S1–S3 model | `read-xcresult` accepts a passing bundle | The reader is corrected from real output; the bundle stays on the Mac |
| A-8 | The `.xctestrun` keys B7 models (`TestConfigurations`, `TestTargets`, `BlueprintName`, `UITargetAppPath`, `EnvironmentVariables`) | `attach-build` accepts it | The judge is corrected from the real file |
| A-9 | XCUITest shows a macOS toolbar tab's `value` as 1 when selected, and an iOS tab-bar button's `isSelected` | The selected-tab assertion | The attached tab states show what is exposed (§13) |
| A-10 | Identifiers set on `TextField` and `Text` reach the accessibility elements | The header and field assertions | The attached hierarchy shows where they went (§13) |
| A-11 | The iPadOS 18+ tab bar is exposed as a tab bar with buttons | The iPad's unique-control assertion | The attached list of elements labelled "Results" names the type to use |
| A-12 | Xcode's `-showdestinations` `id:` (and the Devices window's identifier) is the UDID that profiles list; `devicectl`'s listing shows a different identifier | P3 on real profiles: the named device is listed | The sheet names whichever identifier the profile lists |

### 12.2 The representative Xcode-window build-log fixture

This is synthetic, modelled on attempt 2's real Xcode 27.2 exports: the filter line, the target sections, the task lines with their transcripts, and the final status line. The identity line and the compile tasks are what a fresh device build should add.

```text

Showing All Messages

Prepare build
…
Build target LisaProof of project Lisa with configuration Debug

PhaseScriptExecution Lisa\ Proof\ build\ identity <dd>/Build/Intermediates.noindex/Lisa.build/Debug-iphoneos/LisaProof.build/Script-….sh (in target 'LisaProof' from project 'Lisa' at path '<project>')
    cd <project>
    /bin/sh -c <dd>/Build/Intermediates.noindex/Lisa.build/Debug-iphoneos/LisaProof.build/Script-….sh
LISA_PROOF_BUILD_IDENTITY action=6f1c…-… commit=<40 hex> platform=iphoneos sdk=iphoneos27.2 model=iPhone17,1 device-sha256=<64 hex>

SwiftCompile normal arm64 Compiling\ ProofModel.swift <project>/Proof/App/ProofModel.swift (in target 'LisaProof' from project 'Lisa' at path '<project>')
…
Ld <dd>/Build/Products/Debug-iphoneos/LisaProof.app/LisaProof.debug.dylib normal (in target 'LisaProof' from project 'Lisa' at path '<project>')
    … -target arm64-apple-ios18.0 …
CodeSign <dd>/Build/Products/Debug-iphoneos/LisaProof.app (in target 'LisaProof' from project 'Lisa' at path '<project>')
    Signing Identity:     "<identity>"
    Provisioning Profile: "<profile>"
…

Build succeeded    12/2/26, 10:15 AM    94.3 seconds

```

**Still to confirm on the Mac:**
- the exact filter line for an All Messages export;
- whether the identity script's output appears under its `PhaseScriptExecution` task in an export (A-3);
- the final line of a Build For Testing export;
- whether `SwiftCompile` tasks for LisaProof appear after a fresh build;
- `TARGET_DEVICE_*` (A-2).

B5 runs this fixture and its variants. The first real export decides whether the judge needs a correction.

## 13. Contingency, decided by the Mac's evidence (unchanged)

These follow from the Mac's attached tab states and hierarchy:
- **The tab was unique, hittable and clicked, but stayed unselected:** navigation fails. The keyboard-shortcut fix follows: `TabView(selection:)` with ⌘1–⌘4, and the test using `typeKey`. It changes the app, so it gets its own decision.
- **The tab was selected, but the header or the fields weren't found:** an exposure problem. The identifiers move to where the hierarchy shows SwiftUI exposes them.
- **The tab wasn't found, or wasn't unique:** the platform query follows the hierarchy. On the iPad, see A-11.

## 14. The review findings: where each is answered, and what catches a recurrence

| Finding | Revised sections | Check that catches a recurrence |
|---|---|---|
| 1. Bind each E-2 build to its destination and product | §3 I-14; D-78 items 1–3; §7 steps 3, 4, 17, 25, 28–31, 33; §11.1; §12 A-1–A-5 | C1.3 F1–F4; C1.4; C1.5 B1 (a swapped log), B2 (a stale Xcode-window log with a newer product), B3 (a changed payload at the same commit), B4–B7; C1.8's fingerprint control |
| 2. Preserve the origin of N-1 and E-1 observations | §3 I-15; D-79 item 1; §7 steps 5, 6, 8–11; §9.3 | C1.3 O1 (a build change), O2 (a nonce change), O3, O4; C1.5 O5; C1.8's origin control |
| 3. N-1 supports the M6 decision | §3 I-16; D-79 items 2–3; §7 steps 23, 24, 40, 41; §11.3 | C1.5 N1 (A alone), N2 (one device, both roles), N3 (an unissued or stale nonce), N4 (A eligible while B fails one cell), N5, N6 |
| 4. A strict preflight, specific to X1 | §3 I-17; D-78 item 4; §7 steps 31–33, 36, 52; §12 A-12 | C1.5 P1 (a differently identified app), P2 (a missing device list), P3 (an unlisted device), P4–P7; C1.6 through the CLI entry points (bare, generic, push, X1); C1.8's device-list control |
| 5. The exact commit, end to end | §3 I-18; D-78 item 5; §7 steps 18, 21, 28, 29, 31, 34–38; §9.1 | C1.5 K1 (a conflicting override), K2 (a well-formed wrong SHA at each of five places); C1.6's run-creation check |
| 6. A complete, repeatable Xcode-window workflow | §3 I-19; §9.1–§9.5; §12 | C1.5 B4, B5 (the window fixture), B7, S1–S3; C2.2's guards on fresh paths, with its control |
| 7. Raw evidence stays on the Mac | §3 I-20; D-79 item 5; §7 steps 27, 43–45; §10 | C1.5 X1 (failure paths with a home path and a device identifier), X2 (a successful run), X3; C1.8's redactor control |
| 8. The check order | §3 I-21; §7 C0–C4; §8 | C2.1 (`CASES.md` against the generator, after it exists); C2.2 (the sheet, after it exists); C4 (committed files equal checked files) |

The review of revision 2's six findings (I-7 to I-13) keeps its checks: R1–R6, P1–P7, M1 (now in C1.6 through `pair-session` and `preflight`), E1, C1.2 and C0.

## 15. What changed from revision 3

- **E-2's binding:**
  - a build-identity script phase writes one build-action ID, the commit and the destination's model and digest into both the product and the same build's log;
  - the product fingerprint covers `LisaProof.debug.dylib` and every other Mach-O file;
  - `attach-build` takes the log and the `.xctestrun` of one action;
  - the preflight and the self-check must name that action and fingerprint.
- **The origin rule:** evidence carries its origin, and Finish counts only entries from the same build and, for cells, the same nonce. Older entries are ignored and counted.
- **N-1:**
  - one nonce per design pass;
  - per-design results across the nine cells, matched on run, case, condition, nonce, platforms, roles and distinct devices;
  - missing evidence apart from failure;
  - each design's eligibility judged on its own.
- **The preflight:**
  - strict only for a recorded X1 case: the configured bundle ID, team, signing and profile fields, validity, and explicit device membership;
  - bare, generic and push preflight are unchanged;
  - the CLI entry points are exercised.
- **The commit:**
  - X1 run creation refuses a conflicting `LISA_VERIFY_COMMIT` and writes the local xcconfig;
  - the SHA is compared at five places, including the runner's attachment through `read-xcresult`.
- **The Xcode window:**
  - exact actions for each destination, with fresh DerivedData for each destination and try;
  - success established by `attach-build` and `read-xcresult`;
  - a representative window fixture;
  - the list of what to confirm on the Mac.

  Revision 3's "the export's header states the result" is corrected: the last line does.
- **Returns:** redacted exports per device and per run only. Raw evidence stays on the Mac, and the redactor covers paths, names, identifiers, the team ID and signing identities.
- **The check order:** C0 to C4, each after its inputs exist, ending with a byte comparison of every committed file.
- **New sections:**
  - the assumptions about Apple's tools (§12);
  - two new commands, `attach-build` and `read-xcresult`;
  - D-79.

## 16. Criteria

### 16.1 Ready for the owner to run attempt 3

1. **The commits:** steps 1–60 are committed, one file each, in order.
   - The tree is clean, and `plans/R2.md` is unchanged.
   - C0, C3 and the privacy greps found no Apple ID, team ID, device identifier or account name.
2. **Every check of C1 and C2 passed,** each with its label and log:
   - **[Linux-stand-in]:** the type-checks of the app and the UI tests (both passes, both toolchains), and the baseline;
   - **[Linux-run]:**
     - O1–O5, F1–F4, R1–R6, B1–B7, N1–N6, E1, P1–P7, M1, K1, K2, S1–S3 and X1–X3;
     - the CLI entry points;
     - the file checks;
     - every negative control caught: §7.3's six and the code controls of C1.8;
     - `swift format lint`;
     - the debug build (0 warnings, 0 errors), the R1 suite (376/66) and S-24 (9/9);
     - `CASES.md` and the sheet's checks.
3. **C4:** every committed file equals the file that was checked.
4. **The sheet and `lisa-verify guide`** give §9's steps for both paths, and `CASES.md` is regenerated.
5. **The records are committed:** M1-8c, D-77, D-78, D-79, M1-8d, the matrix row and the checkpoint.
6. **The request** names the head commit, and asks only for §10's redacted returns.
7. **The labels are stated:** nothing above shows Xcode, XCTest, SwiftUI, signing or device behaviour. A-1 to A-12 stay open until attempt 3.

### 16.2 X1 verified from the owner's evidence

All from the returned redacted exports:
1. **The commit:** the run's commit is the requested commit, from HEAD, with a clean tree before and after (`final-status.txt` reported empty).
2. **The plans:** each device's `.xctestrun` was accepted, with exactly its intended runner and LisaProof as the UI target, and no repair (§9.4).
3. **E-2:** `OV-APPLE-X1-01`, `-02` and `-03` are PASS by §11.1. Each case's build, preflight and self-check are bound to one build action and one fingerprint, on that case's physical device.
4. **The smoke tests:** each device's smoke row is PASS. Each comes from its own plan and runner, on My Mac, the physical iPhone or the physical iPad, with:
   - both tests passed and no system failure;
   - `lisa-proof-commit` equal to the run's commit;
   - the app-build attachment matching that device's ready preflight.
5. **N-1:** each design's nine cells are judged by §11.3, and each design's eligibility is reported independently. The selection, or the absence of one, is recorded as `Handoff.md` §8 says.
6. **E-1:** each of `FETCH-01` to `-09` has credited records from macOS, iOS and iPadOS, judged against the sheet's expectations.
7. **Assumptions:** A-1 to A-12 are each recorded as held, or not with what was seen, and so are the sheet's §6 assumptions.
8. **The record:** Claude's record of attempt 3 (M1-8e, the matrix row and the checkpoint) is committed, from redacted evidence only, with no owner details.
