<!-- Fix plan for X1 attempt 2 (R2, session X1), revision 3. A draft for the owner's review: nothing in it has been started. -->
# R2m-fix1: fix plan for X1 attempt 2

**Status:** revision 3, a draft for the owner's review. It replaces revision 2 (`81f1697`) and takes in the owner's review of revision 2 (§1.2). **Nothing in it has been started:** no environment or tool rebuild, no code change, no record and no attempt 3. Each needs the owner's separate go-ahead.
**Written:** 2026-12-01, from 07:32Z, by Claude in the Linux sandbox. The review used `feature/distributive` at `1104a4f`. HEAD is `81f1697`, which only added revision 2 of this file, so every code reference below holds at both.

**Sources:**
- the owner's files in `OwnerTests-Results/`, which Git ignores on purpose: three Xcode build-log exports and one macOS `.xcresult`;
- Claude's review notes, `.tmp/r2/20261201-x1a2-review/README.md` (temporary, in this sandbox only);
- the repository at the commits above.

**Privacy:** this file quotes no Apple ID, team ID, device identifier, account name or file from the owner's Mac.

**Claims:** every Apple fact here comes from the owner's files. Nothing was built, run or tested on an Apple platform in this sandbox. The Linux checks in §8 type-check Apple code against stand-ins and test the harness. They show nothing about Xcode, XCTest, SwiftUI, signing or devices.

`plans/R2.md` stays unchanged. D-77 and D-78 record where this plan departs from it or makes it precise (§4).

## 1. Decisions and scope

### 1.1 The owner's decisions (2026-12-01)

1. **Per-platform runs: option B.** Test plan `X1` becomes `X1-macOS` and `X1-iOS`, each holding only its own platform's UI test target (D-77).
2. **Order (`Handoff.md`):** §9 steps 1–5 first, then this fix as §9 step 6. Inside it, §8's order applies:
   - record attempt 2 first;
   - then one fix covering every reported error, with the §7.3 type-check and a negative control for each failure's shape;
   - commit;
   - request attempt 3, naming the commit.
3. **The keychain access group** stays `$(AppIdentifierPrefix)org.example.lisa.proof` in both entitlements files. It is recorded as an observation only.

### 1.2 The owner's review of revision 2 (2026-12-01)

- **The six findings:** each was checked against the repository and confirmed (§3, I-7 to I-12). §13 maps each to the sections that answer it and to the check that would catch a recurrence.
- **Q-1 is now in scope:** one mapping of scheme, plan and destination for both `preflight apple` and `pair-session`.
- **One more gap,** found while checking finding 1, is added as I-13. An E-1 case passes on one device's record, although its expected outcome needs every platform. The owner may strike it.

## 2. What attempt 2 showed (corrected)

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
| I-1 | Test plan `X1` holds both UI test targets, so on My Mac the iOS runner was launched there (`-10661`) | 10–12, 14, 16–18, 24, 34 |
| I-2 | On macOS, `tap()` on "Results" (`ProofSmokeUITests.swift:25`) didn't switch tabs. The test failed at line 26 | 13 |
| I-3 | **Latent:** the fields are found by their titles, which macOS shows as separate labels | 2, 7, 13 |
| I-4 | Coverage was collected without being asked for, and failed in the App Sandbox | 10, 11 |
| I-5 | The iPhone and iPad builds were Simulator builds. The sheet doesn't say that a Simulator build doesn't count, and the E-2 guide leaves out the preflight | 21–24, 32, 34 |
| I-6 | The builds came from Xcode's window: no commit, and up-to-date logs with no compile | 8, 9, 12, 21, 32, 34 |
| I-7 | **A false E-2 PASS path** (finding 1). See below | 3–7, 15, 19–22, 26–30 |
| I-8 | **The preflight isn't affirmative** (finding 3). See below | 16, 19, 20, 23, 24, 34 |
| I-9 | **The commit isn't carried everywhere** (finding 2). See below | 3–5, 8–13, 24, 26 |
| I-10 | **Plan resolution is unverified** (finding 4). See below | 10, 11, 13, 34 |
| I-11 | **The Results-tab failure can't be diagnosed** (finding 5). See below | 13 |
| I-12 | **Revision 2's attempt-2 table** (finding 6) didn't credit the iPhoneOS compile, and it merged items with different statuses | 1 (§2 above) |
| I-13 | **E-1 passes on one device.** Its expected outcome is "Each subcase ends in its passing outcome on every platform", but the report passes it on any one passing record | 26, 27 |

**I-7 in detail:**
- **The app:** `ProofModel.runE2()` returns before running the check when the run ID is missing (`Apps/Proof/App/ProofModel.swift:263-264`, through `store()` at `:299`). Only a banner message says so.
- **The report:** `VerifyReport.combinedStatus` passes an unpaired case when every record passed (`Harness/Sources/LisaVerifyKit/VerifyReport.swift:46-49`). So one `observe --status pass` passes E-2.
- **The import:** `import-diagnostics` checks the run ID and the case, but not the commit, platform or SDK.

**I-8 in detail:**
- **Swallowed failures:** `tool()` discards stderr and ignores exit statuses (`Harness/Sources/lisa-verify/PreflightCommand.swift:86-92`).
- **A false `ready`:** an unreadable signature becomes empty entitlements (`:58`), which parse as `[:]` (`AppleSignedProduct.swift:32`). The product can still print `ready` (`:83`).
- **The signature** is never verified.
- **The verdict:** the command exits 0 after `stops:`, and skips the device check when `--device` is missing.
- **Not checked:** the product's platform and its commit.

**I-9 in detail:**
- **The target setting:** LisaProof sets `LISA_PROOF_COMMIT: ""` as a target build setting (`Apps/project.yml:129`), which overrides any xcconfig.
- **The effect:** only a command-line build can set the commit. Product › Run and Xcode's test actions build with "", and the app reports "unknown".
- **The records:** N-1 and E-1 records aren't checked against the run's commit.

**I-10 in detail:**
- The plans name their targets by name (`45bd246`).
- The sheet tells the owner to re-add a missing target in Xcode, which repairs only the local copy.
- Attempt 2's working tree at test time is unknown.

**I-11 in detail:**
- `app.descendants(matching: .any)["Results"].firstMatch` (`:25`) takes any element labelled "Results", hides ambiguity and records no tab state.
- Revision 2's "a missing header means navigation failed" was wrong: it can also mean the header isn't exposed.

## 4. Decisions to record

### D-77: two X1 test plans (the owner's decision of 2026-12-01)

- **Decision:** X1's UI tests run from two test plans in scheme `LisaProof`:
  - `X1-macOS`, holding `LisaOwnerUITests-macOS`, the default plan;
  - `X1-iOS`, holding `LisaOwnerUITests-iOS`, for the iPhone and iPad.

  `X1.xctestplan` is removed. Both plans:
  - set `"codeCoverage": false`;
  - name LisaProof as the target for variable expansion;
  - carry two environment entries expanded from it, `LISA_PROOF_EXPANSION_TARGET = $(PRODUCT_NAME)` and `LISA_PROOF_COMMIT = $(LISA_PROOF_COMMIT)`, so every run shows its expansion target and its commit (step 13's second test).
- **Why:** in a scheme with several destinations, a plan holding both platforms' targets always launches one runner on the wrong platform (I-1). A plan per platform can't. The owner chose this over keeping `X1` with `-only-testing:<target>`.
- **What it changes in the plan:**
  - Plan §10.8 says "one test plan per session (`X1`–`X7`) and area" (L3519) and "test plan `X1`" (L3520). For X1 these become one test plan per session and platform.
  - `plans/R2.md` itself stays unchanged, as with D-61.
  - X2–X7 settle their plans when they're written.
- **What stays:** the session name X1 and its case IDs. The label "harness test plan X1" in the proof's records (`ProofCellAggregator.swift:69`) also stays, because it names the session.
- **The trade-off:** in Xcode's window, ⌘U uses the default plan. Testing on an iPhone or iPad needs Product › Test Plan › X1-iOS first.

### D-78: X1's evidence and how it is credited

1. **E-2 needs three harness-recorded parts per case** (`OV-APPLE-X1-01` Mac, `-02` iPhone, `-03` iPad):
   - **the build:** a log accepted by `lisa-verify attach-build`, showing a fresh, successful build for the device;
   - **the preflight:** a `ready` verdict from `lisa-verify preflight apple --run --case` for the expected signed LisaProof bundle, on the expected platform and, for the iPhone and iPad, on the named device;
   - **the self-check:** an imported, passing app record whose run ID, case, platform, device SDK and commit match, and whose binary is the preflighted one.

   A manual observation never counts for E-2.
2. **The preflight is affirmative.**
   - It says `ready` only when every check in §7 step 23 passed.
   - A failed or missing input prints `stops:` with its reason and exits non-zero.
   - Every verdict, ready or not, is recorded in the run.
3. **X1 device records count only from a preflighted build.** An N-1 or E-1 record is credited only when:
   - its commit is the run's;
   - its binary digest matches a `ready` preflight on its platform in the same run.

   An E-1 case needs a credited record from each of macOS, iOS and iPadOS.
4. **Commit identity:**
   - The run's commit is the checkout's HEAD when the run is created.
   - LisaProof takes `LISA_PROOF_COMMIT` from a target xcconfig that includes a git-ignored local file. Xcode's window, Product › Run and the test actions then carry it.
   - The command line may still set it.
5. **Schema:**
   - Results gain an optional `executableDigest`: the SHA-256 of the app's main executable, computed by the app.
   - Each run gains `apple-evidence.jsonl`, which holds the build and preflight records.
   - A device's UDID is kept only as its SHA-256.
6. **Scope:** every other case, including the fixture cases and later sessions, keeps today's rule.
7. **The assumption it rests on (A-1):** a development install copies the signed executable unchanged, so the app's digest equals the product's. Attempt 3 tests this. If an exact install shows a different digest, the report says so, and the rule is revisited rather than bypassed.

Plan §10.8 already asks the preflight to stop a case before it runs, and asks E-2 to rest on the build and the self-check. D-78 makes the evidence and the verdict explicit. It changes no requirement in `plans/R2.md`.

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
- **Commits:**
  - one file-level operation per commit, with code and documents in separate commits;
  - the message form `add:`, `change:`, `remove:` or `record:`, then the path in backticks, then ` — what changed (M1 X1, D-77 or D-78)`;
  - never amend, squash or rewrite.
- **Temporary files** go only under `.tmp/r2/<run>/`. They are never edited in place, overwritten or removed.
- **Claims:** no Apple build, run or test happens here, and no Linux result is presented as one.
- **The UI test change:** `ProofSmokeUITests.swift` is an R2 file, so P-07 doesn't apply.
  - The change fixes the test's own defects (I-2, I-3, I-11). It doesn't make a failing app pass.
  - Every assertion stays, with the same condition and message. Assertions are only added.

## 6. Affected files

| Step | File | Operation |
|---|---|---|
| 1, 40 | `docs/VERIFICATION-SCENARIOS.md` | record M1-8c, then M1-8d |
| 2 | `Apps/Proof/App/ProofAccessibilityID.swift` | add |
| 3 | `Apps/Proof/Results/ProofDeviceFacts.swift` | change |
| 4 | `Apps/Proof/Results/ProofResultRecord.swift` | change |
| 5 | `Apps/Proof/Results/ProofCellAggregator.swift` | change |
| 6 | `Apps/Proof/App/ProofModel.swift` | change |
| 7 | `Apps/Proof/Results/ResultsView.swift` | change |
| 8 | `Apps/Config/Proof.xcconfig` | add |
| 9 | `.gitignore` | change |
| 10, 11 | `Apps/OwnerVerification/TestPlans/X1-macOS.xctestplan`, `X1-iOS.xctestplan` | add |
| 12 | `Apps/project.yml` | change |
| 13 | `Apps/OwnerVerification/Shared/ProofSmokeUITests.swift` | change |
| 14 | `Apps/OwnerVerification/TestPlans/X1.xctestplan` | remove |
| 15 | `Harness/Sources/LisaVerifyKit/VerifyResultRecord.swift` | change |
| 16 | `Harness/Sources/LisaVerifyKit/X1LaunchTarget.swift` | add |
| 17 | `Harness/Sources/LisaVerifyKit/VerifyPairSession.swift` | change |
| 18 | `Harness/Sources/lisa-verify/PairSessionCommand.swift` | change |
| 19 | `Harness/Sources/LisaVerifyKit/VerifyAppleEvidence.swift` | add |
| 20 | `Harness/Sources/LisaVerifyKit/VerifyRunStore.swift` | change |
| 21 | `Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift` | add |
| 22 | `Harness/Sources/lisa-verify/AttachBuildCommand.swift` | add |
| 23 | `Harness/Sources/LisaVerifyKit/ApplePreflightVerdict.swift` | add |
| 24 | `Harness/Sources/lisa-verify/PreflightCommand.swift` | change |
| 25 | `Harness/Sources/lisa-verify/LisaVerifyCommand.swift` | change |
| 26 | `Harness/Sources/LisaVerifyKit/VerifyX1Credit.swift` | add |
| 27 | `Harness/Sources/LisaVerifyKit/VerifyReport.swift` | change |
| 28 | `Harness/Sources/lisa-verify/ReportCommand.swift` | change |
| 29 | `Harness/Sources/LisaVerifyKit/VerifyRedactedExport.swift` | change |
| 30 | `Harness/Sources/lisa-verify/ExportCommand.swift` | change |
| 31 | `Harness/Sources/lisa-verify/HarnessInfo.swift` | change |
| 32 | `Harness/Sources/LisaVerifyCases/X1Catalogue.swift` | change |
| 34 | `Harness/docs/SETUP-APPLE.md` | change |
| 35 | `Harness/docs/RESULTS.md` | change |
| 36 | `Harness/README.md` | change |
| 37 | `Harness/docs/CASES.md` | change (regenerated) |
| 38, 39 | `docs/DECISIONS.md` | record D-77, then D-78 |
| 41 | `docs/REQUIREMENTS-MATRIX.md` | record |
| 42 | `R2-CHECKPOINT.md` | record |

**Unchanged on purpose:**
- `plans/R2.md`;
- both entitlements files, so the keychain group stays;
- `Apps/Proof/Results/E2ModuleSmokeCheck.swift`, the checks themselves;
- `ApplePreflight.refusals`, which the S-24 fixture `OV-HARNESS-PREFLIGHT-01` exercises.

## 7. Steps

### A. Record attempt 2 first

1. `record: docs/VERIFICATION-SCENARIOS.md`: a new entry **M1-8c X1 attempt 2**, after M1-8b. It records:
   - §2's two tables, row by row, each item with its own status;
   - the causes, each with its confidence;
   - the keychain-group observation;
   - what wasn't returned.

### B. Code

Every file is edited first. Then all of them are checked together (C). Then they are committed one at a time, in this order, so that every commit builds: new parameters have defaults, and new types land before their users. A failed check is fixed in the working tree before anything is committed.

**The app and the project**

2. `add: Apps/Proof/App/ProofAccessibilityID.swift`
   - A caseless `enum` with `runContextHeader`, `runIDField` and `harnessNonceField`, and no imports.
   - It is compiled into the app and into both UI test targets, so the app and the tests can't disagree on a spelling.
3. `change: Apps/Proof/Results/ProofDeviceFacts.swift`: `executableDigest`, the SHA-256 of `Bundle.main.executableURL`, computed once. It is "unknown" if the file can't be read.
4. `change: Apps/Proof/Results/ProofResultRecord.swift`: an optional `executableDigest`, defaulting to nil, so older lines still decode.
5. `change: Apps/Proof/Results/ProofCellAggregator.swift`: every record carries `ProofDeviceFacts.executableDigest`. All of the app's records (E-2, N-1 and E-1) pass through `record(…)` here.
6. `change: Apps/Proof/App/ProofModel.swift`, `runE2()`
   - **No silent return:** without a valid run ID, it sets the E-2 outcome to "not run: enter the run ID from `lisa-verify run` first" and writes nothing.
   - **Otherwise:** it runs the check and writes the record. The outcome becomes "PASS, record written to <run ID>" (or FAIL), or "record not written: <error>".
   - **The record's required evidence** names D-78's three parts.
7. `change: Apps/Proof/Results/ResultsView.swift`
   - **The header:** `Section("From lisa-verify pair-session")` becomes `Section { … } header: { Text("From lisa-verify pair-session").accessibilityIdentifier(…runContextHeader) }`.
   - **The fields:** identifiers on the run ID and session nonce fields.
   - **The E-2 section:**
     - a line "This build: commit <commit>, binary <first 16 hex characters of executableDigest>";
     - the button, disabled until the run ID is valid, with the reason shown;
     - the last E-2 outcome.
8. `add: Apps/Config/Proof.xcconfig`: `LISA_PROOF_COMMIT =` (empty by default), then `#include? "ProofCommit.local.xcconfig"`, with a comment on how the owner writes that file.
9. `change: .gitignore`: adds `Apps/Config/ProofCommit.local.xcconfig`.
10. `add: Apps/OwnerVerification/TestPlans/X1-macOS.xctestplan`
    - It follows `X1.xctestplan`'s form, with a new configuration ID.
    - Its one target is `LisaOwnerUITests-macOS`, written by name as in `45bd246`.
    - `targetForVariableExpansion` LisaProof, `testTimeoutsEnabled` true, `"codeCoverage": false`.
    - `environmentVariableEntries`: `LISA_PROOF_EXPANSION_TARGET = $(PRODUCT_NAME)` and `LISA_PROOF_COMMIT = $(LISA_PROOF_COMMIT)`.
11. `add: Apps/OwnerVerification/TestPlans/X1-iOS.xctestplan`: the same, with `LisaOwnerUITests-iOS`.
12. `change: Apps/project.yml`
    - **LisaProof:** `Config/Proof.xcconfig` becomes its Debug and Release target xcconfig. The target-level `LISA_PROOF_COMMIT: ""` is removed, so the xcconfig's value applies.
    - **Both UI test targets:** their sources gain `Proof/App/ProofAccessibilityID.swift`.
    - **Scheme `LisaProof`:** its test plans become `X1-macOS` (default) and `X1-iOS`, in place of `X1`.
    - **The comments** at lines 103 and 167 name the local xcconfig, the plans and their commands.
13. `change: Apps/OwnerVerification/Shared/ProofSmokeUITests.swift`
    - **Unchanged:**
      - `continueAfterFailure = false`;
      - the banner assertion and the four-area assertions;
      - the two field assertions' conditions and messages;
      - the timeouts.
    - **The Results tab, as one control appropriate to each platform:**
      - macOS: among `app.toolbars.tabGroups.tabs`, the tab labelled "Results";
      - iOS and iPadOS: among `app.tabBars.buttons`, the button labelled "Results".

      The test asserts that exactly one exists and that it is hittable. Its messages name the platform query and the count found. It filters elements by label without `NSPredicate`, so the Linux type-check covers the code.
    - **The press:** `click()` on macOS and `tap()` on iOS and iPadOS, through a `@MainActor` helper.
    - **New: the tab became selected** within 5 s. On macOS its `value` is 1, as attempt 2's hierarchy shows for a selected tab; on iOS, `isSelected`. Otherwise the test fails with "the Results tab wasn't selected after the press".
    - **New: the header exists** (`runContextHeader`) within 5 s. Otherwise the test fails with "the Results tab is selected, but the run-context header wasn't found". That separates exposure from navigation.
    - **The fields** are queried by `runIDField` and `harnessNonceField`.
    - **Diagnostics on any failure of these steps.** Before failing, the test attaches, with lifetime "keep always":
      - the accessibility hierarchy (`app.debugDescription`);
      - every tab's label, identifier, value, `isSelected`, `isHittable` and frame, before and after the press;
      - every element labelled "Results", with its type and frame;
      - a screenshot.
    - **A second test, `testPlanExpandsLisaProofSettings`:**
      - it checks that the runner's environment has `LISA_PROOF_EXPANSION_TARGET` equal to `LisaProof`, and `LISA_PROOF_COMMIT` as 40 hexadecimal characters;
      - both values are attached to the result.
    - **The header comment** names the two plans.
14. `remove: Apps/OwnerVerification/TestPlans/X1.xctestplan`, once `git grep` finds no reference to it outside historical records.

**The harness**

15. `change: Harness/Sources/LisaVerifyKit/VerifyResultRecord.swift`: an optional `executableDigest`, last in `init`, with a default.
16. `add: Harness/Sources/LisaVerifyKit/X1LaunchTarget.swift`: the one mapping (Q-1).

    | Device | E-2 case | Scheme | Test plan | Destination | Product platform | App platform |
    |---|---|---|---|---|---|---|
    | mac | `OV-APPLE-X1-01` | LisaProof | X1-macOS | `'platform=macOS'` | `macosx` | macOS |
    | iphone | `OV-APPLE-X1-02` | LisaProof | X1-iOS | `'platform=iOS,id=<UDID>'` | `iphoneos` | iOS |
    | ipad | `OV-APPLE-X1-03` | LisaProof | X1-iOS | `'platform=iOS,id=<UDID>'` | `iphoneos` | iPadOS |

    It also produces the line both commands print: "scheme LisaProof, test plan <plan>, destination <destination>".
17. `change: Harness/Sources/LisaVerifyKit/VerifyPairSession.swift`: `destination(for:)` comes from the mapping.
18. `change: Harness/Sources/lisa-verify/PairSessionCommand.swift`: each device's line is the mapping's line, in place of "test plan X1" (line 42).
19. `add: Harness/Sources/LisaVerifyKit/VerifyAppleEvidence.swift`: one record per build or preflight. It holds:
    - the kind, run ID, case and time;
    - the **verdict**, with its reasons: `accepted` or `rejected` for a build, `ready` or `stops` for a preflight;
    - the product's platform and SDK, the commit and the executable digest;
    - the device's SHA-256, never the UDID itself;
    - for a build: the log's digest, the exit status, the number of compile steps and the target triples seen.

    A line without a known verdict reads as "no verdict".
20. `change: Harness/Sources/LisaVerifyKit/VerifyRunStore.swift`: appends to and reads the run's `apple-evidence.jsonl`.
21. `add: Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift`: judges a log.
    - **It accepts a log only if all of these hold:**
      - **Output from xcodebuild:** `** BUILD SUCCEEDED **` or `** TEST BUILD SUCCEEDED **`, with an exit status of 0, which is required.
      - **An export from Xcode's window:** a header that says the build succeeded. It has no exit status.
      - No failure marker and no `error:` line.
      - LisaProof's compile steps appear, so it isn't an up-to-date replay.
      - The expected triple appears: `-apple-macos` for the Mac, and `-apple-ios` without `-simulator` for the iPhone and iPad. No Simulator triple appears.
      - Any commit set on the command line is the run's.
    - **It returns what it found,** so a wrong rejection can be diagnosed.
22. `add: Harness/Sources/lisa-verify/AttachBuildCommand.swift`: `attach-build <run-id> <case> --log <file> [--exit-status <n>]`.
    - It keeps the log under `evidence/` by its digest, judges it, records the verdict and prints what it found.
    - It exits non-zero on a rejection.
23. `add: Harness/Sources/LisaVerifyKit/ApplePreflightVerdict.swift`: the affirmative verdict, as a pure function of what the command read, so it can be tested on Linux.
    - **`ready` only if every check passes:**
      1. **The bundle is readable:** `Info.plist` parses, with `CFBundleIdentifier` and `CFBundleExecutable`, and the executable can be read and digested.
      2. **It is LisaProof** (`CFBundleExecutable`).
      3. **The platform:** `DTPlatformName` is the case's, `macosx` or `iphoneos`. A Simulator product is reported as one.
      4. **The signature:** `codesign --verify --strict` exits 0.
      5. **The entitlements:** `codesign -d --entitlements` exits 0 and yields a property list.
      6. **The profile:** an embedded profile exists, `security cms -D` exits 0, and the profile parses.
      7. **`ApplePreflight.refusals` is empty:** the profile hasn't expired, the app ID matches, and the device is listed.
      8. **The device:** for the iPhone or iPad, a device was named.
      9. **The commit:** `LisaProofCommit` is 40 hexadecimal characters and equals the run's commit.
    - **A missing input fails its check.** Nothing is skipped.
24. `change: Harness/Sources/lisa-verify/PreflightCommand.swift`
    - **New options:** `--run <run-id>` and `--case <case>`, which take exactly one `--app`. The iPhone and iPad cases require `--device <UDID>`; the Mac case refuses it.
    - **What it reads:** each tool's output together with its exit status, the executable digest, `DTPlatformName`, `DTSDKName` and `LisaProofCommit`.
    - **What it prints:**
      - the mapping line for the case;
      - each check, with ok or its reason;
      - the commit and the binary digest;
      - then `ready`, or `stops: <reasons>`.
    - **With `--run`,** it records the verdict, whatever it is.
    - **It exits 0 only on `ready`.** Without `--run`, it prints as before, but with the affirmative checks, and it exits non-zero on `stops:`.
25. `change: Harness/Sources/lisa-verify/LisaVerifyCommand.swift`: registers `attach-build`.
26. `add: Harness/Sources/LisaVerifyKit/VerifyX1Credit.swift`, with three rules (§11):
    - E-2's three parts;
    - crediting an X1 device record by its commit and binary digest;
    - E-1's coverage of all three platforms.

    N-1 keeps the existing pairing rule, applied to credited records.
27. `change: Harness/Sources/LisaVerifyKit/VerifyReport.swift`
    - X1 owner cases use `VerifyX1Credit`. Every other case keeps `combinedStatus` unchanged.
    - `summary` gains a defaulted `appleEvidence:` parameter.
    - Each device result is marked credited, not credited (with the reason), or manual (not counted).
28. `change: Harness/Sources/lisa-verify/ReportCommand.swift`: reads `apple-evidence.jsonl` and passes it on.
29. `change: Harness/Sources/LisaVerifyKit/VerifyRedactedExport.swift`: the export adds, for each X1 case:
    - its status and cause from §11;
    - the evidence verdicts and digests.

    It includes no paths and no UDIDs.
30. `change: Harness/Sources/lisa-verify/ExportCommand.swift`: passes the evidence on.
31. `change: Harness/Sources/lisa-verify/HarnessInfo.swift`: the version becomes `lisa-verify 2 (R2 M1, D-78)`, so runs judged by the new rules can be told apart.
32. `change: Harness/Sources/LisaVerifyCases/X1Catalogue.swift`, E-2 (`portableBuild`)
    - **The steps:** §9.2's sequence, using the mapping's destination; the device itself, never a Simulator.
    - **Required evidence:** the build log through `attach-build`, a `ready` preflight, and the imported self-check.
    - **The expected outcome:** "The build log is accepted, the preflight is ready for this device, and the imported self-check passes for this commit and binary."
    - **The header comment** names the two plans.

### C. Checks

33. The Linux checks of §8, all run before any of B is committed.

### D. Documents (after B's commits)

34. `change: Harness/docs/SETUP-APPLE.md`, rewritten around §9:
    - §1: Xcode 26 or later (attempt 2 used 27.2); on the iPhone and iPad, Developer Mode and Settings › Developer › Enable UI Automation;
    - the checkout and its commit;
    - the clean generation and the plan check;
    - one run;
    - each device, by the command-line path and the Xcode-window path;
    - installing the exact bundle;
    - the self-check, its export and its import;
    - N-1 and E-1 only after three E-2 PASS rows;
    - re-adding a target (§9.4);
    - what to return (§10).

    Every logged command uses `set -o pipefail` and keeps its exit status.
35. `change: Harness/docs/RESULTS.md`: `executableDigest`, `apple-evidence.jsonl`, the report's states (§11) and the export's addition.
36. `change: Harness/README.md`: the command table gains `attach-build` and `preflight`'s new options.
37. `change: Harness/docs/CASES.md`: regenerated with `lisa-verify cases --markdown`, because step 32 changes E-2's expected outcome.

### E. Records (after the documents)

38. `record: docs/DECISIONS.md`: D-77.
39. `record: docs/DECISIONS.md`: D-78.
40. `record: docs/VERIFICATION-SCENARIOS.md`: a new entry **M1-8d X1 attempt 3: the fix and its Linux checks**. It records the commits, every check of §8 with its result, the assumptions still open, and what isn't shown.
41. `record: docs/REQUIREMENTS-MATRIX.md`: the X1 row (line 133) gets §2's statuses and the fix's commits, and says attempt 3 is requested.
42. `record: R2-CHECKPOINT.md`:
    - §6: attempt 2's outcome and the request;
    - §10: results received and attempt 3 requested, with still no live action;
    - §11: back to the M3 slice.

### F. The request

43. **The request for attempt 3,** naming the head commit after step 42, with §9 and §10.

## 8. Linux checks (step 33)

These are temporary files under `.tmp/r2/<run>/x1/`, and nothing in them is committed. Every log is a new file named with the UTC time.

1. **The `Handoff.md` §7.3 type-check, rebuilt,** over every `Apps/Proof` file, now 70:
   - the real modules, the stand-ins, and three passes: ios, macos and baseline;
   - the SwiftUI stand-in gains `accessibilityIdentifier(_:)`, `Section(content:header:)` and `disabled(_:)`;
   - **expected:** 0 errors and 0 warnings in the ios and macos passes on Swift 6.4.2 and 6.4.3, and exactly attempt 1's error, at 130:17, in the baseline.
2. **The UI test file, type-checked for the first time** (M1-8b only parsed it):
   - **How it's compiled:** as its own module, `-module-name LisaOwnerUITests -swift-version 6`, together with `ProofAccessibilityID.swift`.
   - **The XCTest stand-in** holds exactly what the test uses: the queries, `allElementsBoundByIndex`, element state, `XCTAttachment`, screenshots and `add(_:)`.
   - **Two variants of it:** an iOS one with `tap()` and no `click()`, and a macOS one with `click()` and no `tap()`. The macOS variant is stricter than the SDK, which has `tap()` too. It exists to catch `tap()` on the macOS path.
   - **The two passes:** the ios pass compiles the file as it is. The macos pass uses a copy with `os(macOS)` replaced by `true`, as §7.3 does.
   - **Which XCTest is loaded:** the stand-in shadows the toolchain's Linux XCTest, which has no `XCUIApplication`. A passing check therefore shows the stand-in was the module loaded.
   - **Expected:** 0 errors and 0 warnings in both passes, on both toolchains.
3. **The harness regression tests,** a swift-testing package in `x1/harness-v1/`.
   - **How it's built:** `LisaVerifyKit` isn't a product, so the package compiles byte-identical copies of `Harness/Sources/LisaVerifyKit/*.swift` as its own target, against the root package's `LisaCrypto` and `LisaSQLite` products. Every copy's SHA-256 is checked against the working tree before each run.
   - **The E-2 rule:**
     - **R1:** a manual `observe --status pass` alone gives "waiting", with all three parts missing. Never PASS.
     - **R2:** a complete, matching case gives PASS.
     - **R3:** each of these mismatches gives "evidence mismatch", naming the field:
       - a self-check with commit "unknown", or with another commit;
       - the iPadOS platform for `-02`;
       - a Simulator SDK;
       - a binary other than the preflighted one;
       - a build log for the wrong platform.
     - **R4:** each of these failures gives FAIL, naming the part: a build that exited 65, a preflight that said `stops`, a self-check that was FAIL.
     - **R5:** a failed preflight followed by a `ready` one gives PASS, with the earlier verdict listed.
     - **R6:** the fixture cases' statuses are unchanged for the same records.
   - **Crediting:**
     - **N1:** an N-1 record with another commit, or with no ready preflight for its binary, isn't credited, and its cell isn't PASS.
     - **N2:** an E-1 case with credited PASS records from macOS and iOS only gives "waiting: no record from iPadOS".
   - **The preflight verdict:**
     - **P1, an unreadable bundle:** no `Info.plist`, an unreadable executable, `codesign` exiting non-zero, or an undecodable profile each give `stops`.
     - **P2, a device missing from the profile:** gives `stops: the profile doesn't list this device`.
     - **P3, a missing verdict:** an evidence line without a verdict reads as "no verdict", and the case waits. An iPhone case without `--device` gives `stops`.
     - **P4:** a Simulator product gives `stops`.
     - **P5:** an empty `LisaProofCommit`, or another commit, gives `stops`.
     - **P6:** a complete product gives `ready`.
   - **The mapping:**
     - **M1:** for mac, iphone and ipad, the lines `pair-session` and `preflight` print both come from `X1LaunchTarget` and equal step 16's table.
   - **Build logs:**
     - **B1:** attempt 2's three exports, as redacted copies in the run directory, are rejected: none has compile steps, and two have Simulator triples. Their success header is still read correctly.
     - **B2:** a synthetic xcodebuild log is accepted. Each variant is rejected: exit 65, no success marker, a Simulator triple, no compile steps, another command-line commit, no exit status.
4. **The CLI end to end,** with the harness home in the run directory:
   - the debug build with tests, into `.build/r2-run`: 0 warnings, 0 errors;
   - the R1 suite: 376 tests in 66 suites;
   - `lisa-verify run --mode fixture`: 9 of 9 PASS (S-24, with `OV-HARNESS-PREFLIGHT-01` unchanged);
   - `pair-session` for each pair;
   - `attach-build` on B2's logs;
   - `report` and `export --redacted` on a synthetic X1 run covering R1–R5, with no UDID and no path in the export;
   - `cases --markdown` equal to the regenerated `CASES.md`.
5. **The xcresult reader,** a new version of the review's scripts (`x1/xcresult_x1_check_v1.py`), which Claude runs on attempt 3's bundles.
   - **It reports:**
     - the plan and the test bundle, which is the runner;
     - the device: its name, platform, and whether it is physical or a Simulator;
     - every test with its result;
     - any system failure.
   - **Its negative control** is attempt 2's bundle. It must report FAIL, with the iOS runner's failed launch on a Mac and the macOS test failing at line 26.
   - **No passing sample** exists before attempt 3, which is recorded.
6. **Negative controls.** Each mutated copy must fail its check. §7.3's six must fail the ios pass. The new ones:
   - a misspelled identifier constant in `ResultsView.swift`, which must fail the ios pass;
   - a misspelled identifier in the test, which must fail the UI test's ios pass;
   - `tap()` on the test's macOS path, which must fail the UI test's macos pass;
   - the press restored to `descendants(matching: .any)["Results"].firstMatch`, which must fail the source check that the press goes through the platform control helper;
   - `X1.xctestplan` from HEAD, which must fail the plan check;
   - `Apps/project.yml` from HEAD, which must fail the project check;
   - a copy of the new sheet with one `set -o pipefail` removed, which must fail the documents check.

   A control whose mutation didn't apply is void.
7. **The file checks:**
   - **The plan check** (Python): each plan is valid JSON. It has exactly its one target, `codeCoverage` false, LisaProof as the expansion target, and the two environment entries.
   - **The project check:** a line-and-indentation check rather than a YAML parse, because no YAML parser, Ruby or XcodeGen is installed here, and none will be. It requires:
     - LisaProof's target xcconfig;
     - no target-level `LISA_PROOF_COMMIT`;
     - the scheme's two plans;
     - no `X1.xctestplan`;
     - the identifier file in both UI test targets;
     - the `.gitignore` entry.
   - **The documents check:** every `| tee` in the sheet is preceded by `set -o pipefail` and followed by keeping `$?`.
8. **`swift format lint`** on every changed Swift file.
9. **The SHA-256 of every checked file** is recorded. After the commits, the committed blobs must match them.

## 9. Attempt 3: the owner's steps (`Harness/docs/SETUP-APPLE.md`)

Everything happens on the Mac, from one checkout, in one run.

### 9.1 Once

```sh
git worktree add --detach ~/lisa-x1a3 <commit>       # in your Lisa repository, after fetching the commit
cd ~/lisa-x1a3
git rev-parse HEAD                                    # must print <commit>
git status --porcelain                                # must print nothing
mkdir -p ~/LisaVerify/x1a3 && OUT=~/LisaVerify/x1a3
{ git rev-parse HEAD; git status --porcelain; xcodebuild -version; xcodegen --version; } > $OUT/checkout.txt
printf 'LISA_PROOF_COMMIT = %s\n' "$(git rev-parse HEAD)" > Apps/Config/ProofCommit.local.xcconfig
(cd Apps && xcodegen generate --spec project.yml)     # in a fresh worktree, this is a clean generation
xcodebuild -project Apps/Lisa.xcodeproj -scheme LisaProof -showTestPlans > $OUT/test-plans.txt   # X1-macOS, X1-iOS
swift run lisa-verify run --mode device --session X1  # note the run ID: RUN=<run-id>
```

- **Signing:** the team setting comes from the tracked `Apps/Config/Signing.xcconfig`. If you use a `Signing.local.xcconfig`, copy it into the worktree.
- **Before testing:** don't open the test plans in Xcode's editor, which may rewrite them.

### 9.2 Each device: Mac, iPhone, iPad

| Device | `D` | `PLAN` | `CASE` | `DEST` | `APP` (the product) |
|---|---|---|---|---|---|
| Mac | `mac` | `X1-macOS` | `OV-APPLE-X1-01` | `platform=macOS` | `$OUT/dd-mac/Build/Products/Debug/LisaProof.app` |
| iPhone | `iphone` | `X1-iOS` | `OV-APPLE-X1-02` | `platform=iOS,id=<iPhone UDID>` | `$OUT/dd-iphone/Build/Products/Debug-iphoneos/LisaProof.app` |
| iPad | `ipad` | `X1-iOS` | `OV-APPLE-X1-03` | `platform=iOS,id=<iPad UDID>` | `$OUT/dd-ipad/Build/Products/Debug-iphoneos/LisaProof.app` |

**On the command line,** for example the iPhone:

```sh
set -o pipefail
D=iphone PLAN=X1-iOS CASE=OV-APPLE-X1-02 DEST='platform=iOS,id=<iPhone UDID>'
APP=$OUT/dd-$D/Build/Products/Debug-iphoneos/LisaProof.app
# 1. Build once: the app and its runner, fresh, for the device itself, with the commit
xcodebuild build-for-testing -project Apps/Lisa.xcodeproj -scheme LisaProof -testPlan $PLAN -destination "$DEST" \
  -derivedDataPath $OUT/dd-$D LISA_PROOF_COMMIT=$(git rev-parse HEAD) 2>&1 | tee $OUT/build-$D.log
echo $? > $OUT/build-$D.exit
swift run lisa-verify attach-build $RUN $CASE --log $OUT/build-$D.log --exit-status $(cat $OUT/build-$D.exit)
# 2. The plan resolved its target: one test target (LisaOwnerUITests-macOS or -iOS), LisaProof.app as the UI
#    target, and the two expanded environment values
plutil -p $OUT/dd-$D/Build/Products/*$PLAN*.xctestrun > $OUT/xctestrun-$D.txt
# 3. Preflight the exact product (the Mac: leave out --device)
swift run lisa-verify preflight apple --app "$APP" --run $RUN --case $CASE --device <iPhone UDID> 2>&1 \
  | tee $OUT/preflight-$D.txt
echo $? > $OUT/preflight-$D.exit                     # must be 0, and the output must end with "ready"
# 4. The smoke tests, on that same build
xcodebuild test-without-building -project Apps/Lisa.xcodeproj -scheme LisaProof -testPlan $PLAN -destination "$DEST" \
  -derivedDataPath $OUT/dd-$D -resultBundlePath $OUT/test-$D.xcresult 2>&1 | tee $OUT/test-$D.log
echo $? > $OUT/test-$D.exit
xcrun xcresulttool get test-results tests --path $OUT/test-$D.xcresult   # both tests: Passed
```

**Installing the exact bundle:**
- **iPhone or iPad:** `xcrun devicectl device install app --device <UDID> "$APP"`. The smoke test already installed this same bundle, so installing it again does no harm.
- **Mac:** quit any Lisa Proof that's running, then `open "$APP"`. Don't launch it any other way.

**In Xcode's window, instead of steps 1–4:**
1. **Open** `Apps/Lisa.xcodeproj` from the worktree, and choose:
   - scheme LisaProof;
   - the device itself as the destination ("My Mac" for the Mac, never a Simulator);
   - Product › Test Plan › `$PLAN`.
2. **The build:** Product › Clean Build Folder, then Product › Build For › Testing. The commit comes from `ProofCommit.local.xcconfig`.
3. **The log:**
   - In the Report navigator, select that build and set the filter to All and All Messages, not Recent.
   - Export it as in attempt 2.
   - Run `attach-build $RUN $CASE --log <export>` without `--exit-status`: the export's header states the result.
4. **The product:** Product › Show Build Folder in Finder, then `Products/Debug-iphoneos/LisaProof.app` (`Products/Debug/` for the Mac). Preflight it as in step 3.
5. **The smoke tests:** Product › Perform Action › Test Without Building. For the result bundle, use the test's context menu in the Report navigator › Show in Finder, and copy the `.xcresult`.
6. **Product › Run** is allowed: it carries the commit. If it rebuilt, the binary changed, so preflight the product it installed again before using the app for E-2, N-1 or E-1.

**The self-check, on the device:**
1. In the Results tab, enter `$RUN` in the run ID field.
2. Check that "This build" shows the commit and the binary digest that the preflight printed.
3. Press "Run the portable-module check and write its record". The outcome must read "PASS, record written to `$RUN`".
4. Export `results.jsonl` (for example by AirDrop to the Mac), then run `swift run lisa-verify import-diagnostics $RUN <file>`.
5. Run `swift run lisa-verify report $RUN`. This case's row must be PASS. If it isn't, its cause names the missing, failed or mismatched part (§11). Fix that part, in the same run, before going on.

### 9.3 Then N-1 and E-1, in the same run

- **When:** only after all three E-2 rows are PASS, on the bundles installed above.
- **Before each session:** check "This build" on each device.
- **How:** `pair-session … --run $RUN` prints each device's plan and destination, from the same mapping as the preflight. Then follow the sheet's §3–§5, exporting and importing every file.
- **Credit:** the report credits a record only when it has the run's commit and a preflighted binary.

### 9.4 If a plan's target needs re-adding

**The signs:**
- `-showTestPlans` doesn't list a plan;
- the xctestrun has no target, or the wrong one;
- `build-for-testing` reports a missing target;
- the plan editor shows the target as missing.

**What to do:**
1. **Stop.** No smoke-test run from a repaired plan counts.
2. Re-add the target in Xcode's plan editor. Send `git diff -- Apps/OwnerVerification/TestPlans/` and `test-plans.txt`.
3. Run `xcodegen generate` once more and confirm that the target's identifier in the project hasn't changed. Only a stable identifier can be committed.
4. Claude commits the corrected plan as its own commit and names the new commit.
5. Start again at §9.1 in a fresh worktree. The plan must then resolve without any repair.

### 9.5 At the end

```sh
git -C ~/lisa-x1a3 status --porcelain > $OUT/final-status.txt       # must be empty: no local change, plans included
swift run lisa-verify report $RUN
swift run lisa-verify export $RUN --redacted $OUT/$RUN-redacted.json
```

## 10. Evidence to return

Put these in `OwnerTests-Results/attempt-3/`, out of Git as before:
- **The checkout and the plans:** `checkout.txt`, `final-status.txt` and `test-plans.txt`.
- **For each device:**
  - `build-<d>.log` and `.exit`, or the export from Xcode's window;
  - `xctestrun-<d>.txt`;
  - `preflight-<d>.txt` and `.exit`;
  - `test-<d>.xcresult`, `test-<d>.log` and `.exit`;
  - the exported `results.jsonl` and `evidence.jsonl`.
- **The run:** `summary.md` from the report, and the redacted export.
- **If §9.4 happened:** the plan diff.

## 11. How the report shows X1 evidence

**E-2's three parts** are the build, the preflight and the self-check. For each part, the latest record decides, and earlier records are listed in the cause.

| A part is | When |
|---|---|
| missing | There is no record of the part, or a preflight line has no verdict |
| failed | The build exited non-zero, or shows a failure marker or errors. The preflight said `stops`. The self-check was FAIL |
| mismatched | It is present and hasn't failed, but doesn't match. Examples: another commit, or "unknown"; the wrong platform, or a Simulator SDK; a binary other than the preflighted one; a log with no compile steps, or for another platform |
| accepted, ready or PASS | The part holds |

**The case's status** is the first of these that applies:
1. **FAIL,** if any part failed.
2. **Evidence mismatch,** if any part is mismatched.
3. **Waiting,** if any part is missing.
4. **PASS.**

**The cause** lists every part, for example: "build: accepted (exit 0, 812 compile steps, arm64-apple-ios18.0) · preflight: ready (commit 1a2b…, binary 3c4d…) · self-check: PASS (iOS, iphoneos27.2, matches)". A manual observation is listed as "manual (not counted for E-2)".

**N-1 and E-1:**
- **Not credited:** a record without the run's commit, or without a ready preflight for its binary on its platform. It is shown as "not credited: <reason>" and doesn't count.
- **N-1:** keeps its pairing rule, over credited records.
- **E-1:** is PASS only with credited PASS records from macOS, iOS and iPadOS. Otherwise it is "waiting: no record from <platform>", or FAIL if a credited record failed.
- **Every other case:** reported as today.

## 12. Contingency, decided by the Mac's evidence

The Mac's `.xcresult`, with its attached tab states and hierarchy, decides which fix follows:
- **The Results tab was unique, hittable and clicked, but stayed unselected:** navigation fails. The keyboard-shortcut fix follows: a `TabView(selection:)` with ⌘1–⌘4, and the test using `typeKey`. It changes the app, so it gets its own decision.
- **The tab was selected, but the header or the fields weren't found:** an exposure problem. The fix moves the identifiers to where the attached hierarchy shows SwiftUI exposes them. The shortcut fix doesn't apply.
- **The tab wasn't found, or wasn't unique:** the platform query is changed to follow the attached hierarchy. On the iPad, the list of elements labelled "Results" names the element type its tab bar uses.

## 13. The review findings: where each is answered, and what catches a recurrence

| Finding | Revised sections | Check that catches a recurrence |
|---|---|---|
| 1. A false E-2 PASS | §3 I-7; D-78 item 1; §7 steps 3–7, 15, 19–22, 26–30; §9.2; §11 | §8.3: R1 (a manual PASS alone stays waiting), R2 (a complete case passes), R3 (each mismatch is named), R4, R6. §8.4: the report on a synthetic run |
| 2. The commit, through attempt 3 | §3 I-9; D-78 items 3 and 4; §7 steps 3–5, 7–13, 24, 26; §9.1–§9.3 | §8.3: P5 and R3 (the commit), N1 (an uncredited record). §8.7: the target xcconfig, no target-level setting, the `.gitignore` entry, the plans' commit entry. In attempt 3: the second UI test, the preflight's commit, and "This build" |
| 3. An affirmative preflight | §3 I-8; D-78 item 2; §7 steps 16–18, 23, 24; §9.2 | §8.3: P1 (an unreadable bundle), P2 (a device missing from the profile), P3 (a missing verdict, and no `--device`), P4, P6, and M1 (one mapping). §8.6: the pipefail control |
| 4. The plans after a clean generation | §3 I-10; D-77; §7 steps 10, 11, 13; §9.1, §9.2 step 2, §9.4, §9.5 | §8.7: the plan check, with its control. §8.5: the reader, with attempt 2 as its control. In attempt 3: the xctestrun, `final-status.txt` and the second UI test |
| 5. A diagnosable Results tab | §3 I-11; §7 step 13; §12 | §8.2: both passes. §8.6: the controls (`firstMatch` restored, `tap()` on the macOS path, misspelled identifiers) |
| 6. The attempt-2 record | §2; §3 I-12; §7 step 1 | M1-8c is checked row by row against §2 before its commit, and the privacy grep runs on its diff |

## 14. What changed from revision 2

- **§2 is corrected** (finding 6): the iPhoneOS compile is credited, every item has its own status, and every cause carries its confidence.
- **New issues** I-7 to I-13, and a new decision, D-78, for the evidence and its crediting.
- **E-2:**
  - it is credited only from three harness-recorded parts;
  - the app no longer skips its check silently;
  - records carry the binary's digest.
- **The preflight:**
  - it is affirmative, and records its verdict;
  - it needs `--device` for the iPhone and iPad;
  - it shares one mapping with `pair-session` (Q-1, now in scope).
- **The commit:**
  - it is verified and recorded before the generation;
  - a target xcconfig with a local include carries it through Xcode's window, Product › Run and the tests;
  - the exact preflighted bundle is installed;
  - N-1 and E-1 are credited only from the preflighted build.
- **The plans:** they carry two expanded environment values. The owner checks them after a clean generation in a fresh worktree. Re-adding a target follows a procedure that ends in a tracked fix.
- **The smoke test:**
  - one unique control for the Results tab, appropriate to each platform;
  - a selected-tab assertion;
  - diagnostics on failure;
  - a second test for the plan's expansion and the commit.

  Revision 2's "a missing header means navigation failed" is gone.
- **One build per device,** with `build-for-testing` and then `test-without-building`, so the tested bundle is the preflighted one. Every logged command keeps its exit status.
- **The checks:** regression tests R1–R6, N1, N2, P1–P6, M1, B1 and B2; an xcresult reader; more negative controls.
- **Separate criteria** for being ready and for being verified (§15).

## 15. Criteria

### 15.1 Ready for the owner to run attempt 3

1. **The commits:** steps 1–32 and 34–42 are committed, one file each, in order.
   - The tree is clean, and `plans/R2.md` is unchanged.
   - A privacy grep of every diff finds no Apple ID, team ID, device identifier or account name.
2. **Every check in §8 passed,** each with its log:
   - the type-checks of the app and the UI tests, in both passes and on both toolchains, and the baseline;
   - every control caught: §7.3's six and the seven new ones;
   - R1–R6, N1, N2, P1–P6, M1, B1 and B2;
   - the debug build (0 warnings, 0 errors), the R1 suite (376/66) and S-24 (9/9);
   - the CLI end to end, and the reader's FAIL on attempt 2;
   - `swift format lint`;
   - the committed blobs equal the checked files.
3. **The sheet and `lisa-verify guide`** give §9's steps for E-2, and `CASES.md` is regenerated.
4. **The records are committed:** M1-8c, D-77, D-78, M1-8d, the matrix row and the checkpoint.
5. **The request** names the head commit and lists §10.
6. **The limits are stated:** nothing above shows Xcode, XCTest, SwiftUI, signing or device behaviour. A-1, and the expansion of the plans' environment values, stay open until attempt 3.

### 15.2 X1 verified from the owner's evidence

1. **The checkout:** `checkout.txt` names the requested commit and a clean tree, `final-status.txt` is empty, and the run's commit is the same.
2. **The plans:**
   - `test-plans.txt` lists X1-macOS and X1-iOS;
   - each `xctestrun-<d>.txt` shows exactly its intended runner, with LisaProof as the UI target;
   - no repair happened (§9.4).
3. **E-2:** `OV-APPLE-X1-01`, `-02` and `-03` are PASS in the report, by D-78's rule.
4. **The smoke tests:** three `.xcresult` bundles, from My Mac, the physical iPhone and the physical iPad (not Simulators). Claude's reader (§8.5) confirms that each:
   - comes from its own plan and runner, with no system failure;
   - shows `testProofLaunchesWithBannerAreasAndRunContext` run and passed;
   - shows `testPlanExpandsLisaProofSettings` passed, with LisaProof and the run's commit.
5. **N-1:** for each design, all nine cells have credited, joined results from both devices. The selection, or the absence of one, is recorded as `Handoff.md` §8 says.
6. **E-1:** each of `FETCH-01` to `-09` has credited records from macOS, iOS and iPadOS, judged against the sheet's expectations.
7. **Assumptions:** the sheet's §6 assumptions are recorded, and so is A-1.
8. **The record:** Claude's record of attempt 3 (M1-8e, the matrix row and the checkpoint) is committed, with no owner details.
