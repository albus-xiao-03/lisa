<!-- Fix plan for X1 attempt 2 (R2, session X1). A draft for the owner's review: nothing in it has been started. -->
# R2m-fix1: fix plan for X1 attempt 2

**Status:** draft for the owner's review, revision 2 (after Claude's self-review, §11). **Nothing in it has been started:** no environment or tool rebuild, no code change, no record.
**Written:** 2026-12-01, about 06:55Z, by Claude in the Linux sandbox, at HEAD `1104a4f`.

**Sources:**
- the owner's files in `OwnerTests-Results/`, which Git ignores on purpose: three Xcode build-log exports and one macOS `.xcresult`;
- Claude's review notes, `.tmp/r2/20261201-x1a2-review/README.md` (temporary, in this sandbox only).

**Privacy:** this file quotes no Apple ID, team ID, device identifier, account name or file from the owner's Mac. Every Apple fact in it comes from the owner's files. No Apple build, run or test happened in this sandbox.

`plans/R2.md` stays unchanged. Where this plan departs from it, D-77 records the owner's decision (§4).

## 1. The owner's decisions (2026-12-01)

1. **Per-platform runs: option B.** Test plan `X1` becomes two test plans, `X1-macOS` and `X1-iOS`, each holding only its own platform's UI test target (§4).
2. **Order:** first `Handoff.md` §9 steps 1–5 (the run directory, the environment amendment, the quota tools, the resume record), then this fix as §9 step 6.
3. **The keychain access group** stays `$(AppIdentifierPrefix)org.example.lisa.proof` in both entitlements files, although the bundle IDs now use the owner's prefix. Changing it would orphan proof keys already stored. It is recorded as an observation, not changed.

## 2. What attempt 2 showed (`Handoff.md` §8)

| Item | Status | Evidence |
|---|---|---|
| Platform | MacBook Air 15-inch (M5), macOS 27.2.1 (26B131), Xcode 27.2 (27B52); SDKs macOS 27.2, iPhoneOS 27.2 and iPhoneSimulator 27.2. The iPhone's and iPad's models and OS versions weren't stated | `.xcresult`, build logs |
| E-2, Mac (`OV-APPLE-X1-01`) | **Open, evidence incomplete.** The app built and ran under XCUITest. No preflight output, in-app E-2 record or harness observation came back | 17:08 log: a 1.7 s up-to-date build from Xcode's window |
| E-2, iPhone and iPad (`-02`, `-03`) | **Open, can't pass.** Both logs are iOS **Simulator** builds with no provisioning profile, which the preflight stops on. No device build came back | 17:11 and 17:12 logs, both replaying one 16:52 build |
| Supporting evidence for `-02` and `-03` | The test action's own build compiled **all 69 `Apps/Proof` files for iPhoneOS 27.2** (`arm64-apple-ios18.0`) with **0 warnings and 0 errors**, signed with an iOS development profile. That is the first real-SDK compile of the line-130 fix and the key-path bindings. It isn't a pass: no device build, install, preflight or in-app check | `.xcresult`, the test action's build log |
| Test plan `X1`, My Mac | **`FAIL`:** I-1 and I-2 below | `.xcresult` |
| Test plan `X1`, iPhone and iPad | Not run | — |
| N-1, E-1 | Not returned | — |
| Assumptions (the sheet's §6) | None failed. Two held: XcodeGen's `supportedDestinations` (LisaProof built for macOS, iPhoneOS and the Simulator), and the `dnssd` module name on iPhoneOS 27.2 (both files that import it compiled). The rest weren't reached | `.xcresult`, build logs |

## 3. The issues

| # | Issue | Fixed by (§6) |
|---|---|---|
| I-1 | Test plan `X1` holds both UI test targets. On My Mac, Xcode also built the iOS runner and launched it on the Mac: LaunchServices `-10661`, "Failed to install or launch the test runner" (the action's 2 errors). An iPhone or iPad destination would presumably fail the same way for the macOS target (not run) | Steps 4–6 and 8–10, 13 |
| I-2 | On macOS, `tap()` on the "Results" tab (`ProofSmokeUITests.swift:25`) didn't switch tabs. The event took 5.1 s, Roster stayed selected, and the test failed at line 26: "the run context fields are missing". The likely cause is that `tap()` doesn't operate the macOS toolbar tab, where `click()` is the mouse API. This can't be confirmed without a Mac | Step 7 |
| I-3 | **Latent:** the fields are found by their titles (`app.textFields["Run ID (run-…)"]`). In a macOS `Form`, the title shows as a separate label, and the text field has no label, identifier or placeholder. So the query would most likely fail even with Results open | Steps 2, 3, 7 |
| I-4 | Code coverage was collected although the plan doesn't ask for it, and the collection failed in the App Sandbox (3 of the 4 warnings; the 4th, "killed", is XCUITest's normal teardown) | Steps 4, 5 |
| I-5 | The iPhone and iPad E-2 builds were Simulator builds. The sheet's §2 already gives device builds from the command line (`'platform=iOS,id=<UDID>'`), but doesn't say that a Simulator build doesn't count. The E-2 guide also leaves out the preflight, which would have caught it | Steps 11, 13 |
| I-6 | The builds were made from Xcode's window, so `LISA_PROOF_COMMIT` wasn't set and the app reports commit "unknown". They were also up-to-date builds, whose logs show no compile. The sheet's commands set the commit, but nothing asks for a fresh build | Steps 11, 13 |

**Not fixed here:**
- N-1, E-1 and the iOS smoke test haven't run, so there is nothing to fix yet.
- The screen recording in the `.xcresult` wasn't viewed: there is no video decoder here, and none was installed.
- A gap from before attempt 2: `lisa-verify preflight apple` doesn't name the scheme, test plan and destination for each device, as plan L3520 says it should. See Q-1 (§10).

## 4. Decision D-77 (proposed; the next free number at the time of writing)

- **Decision:** X1's UI smoke test runs from two test plans in scheme `LisaProof`:
  - `X1-macOS`, with `LisaOwnerUITests-macOS`, the scheme's default plan;
  - `X1-iOS`, with `LisaOwnerUITests-iOS`, for the iPhone and iPad.

  `X1.xctestplan` is removed.
- **Why:** in a scheme with several destinations, a plan holding both platforms' targets always launches one runner on the wrong platform (I-1). A plan per platform can't. The owner chose this over keeping `X1` and passing `-only-testing:<target>` on every run.
- **What it changes in the plan:**
  - Plan §10.8 says "one test plan per session (`X1`–`X7`) and area" (L3519) and "test plan `X1`" (L3520). For X1 these become one test plan per session and platform.
  - This is the owner's decision of 2026-12-01. `plans/R2.md` itself stays unchanged, as with D-61, which amended §8.15.2 without editing the plan.
  - X2–X7 settle their plans when they're written.
- **What stays:** the session name X1 and its case IDs. The label "harness test plan X1" in the proof's result records (`Apps/Proof/Results/ProofCellAggregator.swift:69`) also stays, because it names the session.
- **The trade-off:** in Xcode's window, ⌘U uses the scheme's default plan. Testing on an iPhone or iPad needs Product › Test Plan › X1-iOS first. The sheet says so (step 13).

## 5. Gate and order

1. **The owner's go-ahead,** after reviewing this file. A "check", "verify" or "report" request isn't one (`Handoff.md`, at the top).
2. **`Handoff.md` §9 steps 1–5,** as the owner allowed:
   - inspect;
   - the run directory (§7.1);
   - the environment amendment;
   - the quota reader, tap, watchdog and guard (§7.4);
   - the resume record in `R2-CHECKPOINT.md` §9.

   The guard question is still the owner's: a guard v3 that accepts a daemon-spawned spare (`Handoff.md` §5). Without a decision, the guard is rebuilt to v2's rules, and pauses stay manual until a guard runs.
3. **This plan,** as §9 step 6: §6 below, in order.
4. **§9 step 7,** the M3 slice, follows once §6's records are committed. It doesn't wait for attempt 3: only M6's nearby transport and M7's retrieval design wait for X1 (`R2-CHECKPOINT.md` §6).

**Rules throughout** (`CONSTRICTION.md`, `Handoff.md` §4):
- **Commits:** one file-level operation per commit, with code and documents in separate commits.
  - **Message form:** `add:`, `change:`, `remove:` or `record:`, then the path in backticks, then ` — what changed (M1 X1, D-77)`.
  - **Never** amend, squash or rewrite a commit.
- **Temporary files** go only under `.tmp/r2/<run>/`. They are never edited in place, overwritten or removed.
- **Claims:** no Apple build, run or test happens here, and no Linux result is presented as one.
- **The UI test change:** `ProofSmokeUITests.swift` is an R2 file, so P-07, which covers R1's tests, doesn't apply.
  - The change fixes the test's own defects (I-2, I-3). It doesn't make a failing app pass: every assertion stays, and one is added.

## 6. Steps

**A. Record attempt 2 first** (`Handoff.md` §8, before any fix)

1. `record: docs/VERIFICATION-SCENARIOS.md`: a new entry **M1-8c X1 attempt 2**, after M1-8b. It holds §2's table as the platform and statuses, I-1 to I-6, the keychain-group observation, and what wasn't returned.

**B. Code**

Every file is edited first, then all of them are checked together (C), then committed one at a time in this order, so every commit leaves the project consistent. A failed check is fixed in the working tree before anything is committed.

2. `add: Apps/Proof/App/ProofAccessibilityID.swift`
   - A caseless `enum ProofAccessibilityID` with three `static let` strings: `runContextHeader`, `runIDField` and `harnessNonceField`. It has no imports.
   - It is compiled into the app and into both UI test targets, so the app and the tests can't disagree on a spelling.
3. `change: Apps/Proof/Results/ResultsView.swift`
   - **The section header:** `Section("From lisa-verify pair-session") { … }` becomes `Section { … } header: { Text("From lisa-verify pair-session").accessibilityIdentifier(ProofAccessibilityID.runContextHeader) }`. It is the same header, with an identifier on its text.
     - The identifier goes on that `Text`, not on the `Form`, because SwiftUI may pass a container's identifier down to its children.
   - **The fields:** `.accessibilityIdentifier(…)` on the run ID and session nonce `TextField`s.
   - Nothing else changes in behaviour, layout or text.
4. `add: Apps/OwnerVerification/TestPlans/X1-macOS.xctestplan`
   - It follows `X1.xctestplan`'s form, with a new configuration ID.
   - It has one test target, `LisaOwnerUITests-macOS`, with `targetForVariableExpansion` LisaProof, `testTimeoutsEnabled` true and `"codeCoverage": false`.
   - The target identifier is written as its name, as in `45bd246`.
5. `add: Apps/OwnerVerification/TestPlans/X1-iOS.xctestplan`: the same, with `LisaOwnerUITests-iOS`.
6. `change: Apps/project.yml`
   - Both UI test targets' `sources` gain `Proof/App/ProofAccessibilityID.swift`.
   - Scheme `LisaProof`'s `testPlans` become `X1-macOS.xctestplan` (`defaultPlan: true`) and `X1-iOS.xctestplan`, in place of `X1.xctestplan`.
   - The comment at line 167 names the two plans and their commands.
7. `change: Apps/OwnerVerification/Shared/ProofSmokeUITests.swift`
   - **Pressing the tab:** a `@MainActor` helper presses an element with `click()` under `#if os(macOS)`, and with `tap()` otherwise. It presses the "Results" tab.
   - **A new assertion,** before the fields: the element with `runContextHeader` exists within 5 s, or the test fails with "the Results area didn't open". A failure then says whether the navigation or the field query failed.
   - **The two fields** are queried by `runIDField` and `harnessNonceField`. Their failure messages stay.
   - **Unchanged:** the banner, the four areas, `continueAfterFailure = false` and the timeouts.
   - The header comment names the two plans.
8. `remove: Apps/OwnerVerification/TestPlans/X1.xctestplan`, once `git grep` finds no reference to it outside historical records.
9. `change: Harness/Sources/LisaVerifyKit/VerifyPairSession.swift`: a new `testPlan(for device:)` beside `destination(for:)`, giving `X1-macOS` for the Mac and `X1-iOS` for the iPhone and iPad.
10. `change: Harness/Sources/lisa-verify/PairSessionCommand.swift`: each device's line prints its own plan, in place of "test plan X1" (line 42).
11. `change: Harness/Sources/LisaVerifyCases/X1Catalogue.swift`, the E-2 cases (`portableBuild`):
    - **The destination:** the environment and the build step say to build for the device itself (`'platform=macOS'`, `'platform=iOS,id=<UDID>'`), never a Simulator, with a fresh `-derivedDataPath`.
    - **A new step after the build:** install, then run `lisa-verify preflight apple --app <product>` and check that it prints no "stops:" line.
    - **The pass rule:** the preflight output joins the required evidence. The expected outcome becomes "The build succeeds, the preflight shows no stops: line, and the E-2 self-check passes", the pass rule `Handoff.md` §8 states.
    - The header comment names the two plans.

**C. Linux checks**

These are temporary, under `.tmp/r2/<run>/x1/`, and nothing in them is committed. They show that the code type-checks against stand-ins and that the files are well formed. They show nothing about XCTest, SwiftUI or Xcode on an Apple platform.

12. The checks, in this order:
    1. **The `Handoff.md` §7.3 type-check, rebuilt:** the real modules, the stand-ins, and the three passes (ios, macos, baseline) over every `Apps/Proof` file, now 70.
       - The SwiftUI stand-in gains `accessibilityIdentifier(_:)` and `Section(content:header:)`.
       - **Expected, as §7.3 states:** the ios and macos passes give 0 errors and 0 warnings on Swift 6.4.2 and 6.4.3, and the baseline gives exactly attempt 1's error, at 130:17.
    2. **The UI test file, type-checked for the first time.** M1-8b only parsed `OwnerVerification`.
       - **How it's compiled:** as its own module (`-module-name LisaOwnerUITests -swift-version 6`), with `ProofAccessibilityID.swift` and an XCTest stand-in that holds exactly what the test uses.
       - **Two variants of the stand-in:**
         - the iOS variant has `tap()` and no `click()`;
         - the macOS variant has `click()` and no `tap()`.

         The macOS variant is stricter than the SDK, which also has `tap()` there (attempt 2 compiled it). It exists to catch `tap()` on the macOS path.
       - **The two passes:** the ios pass compiles the file as it is. The macos pass uses a copy with `os(macOS)` replaced by `true`, as §7.3 does for `ProofDeviceFacts.swift`.
       - **Which XCTest is loaded:** the stand-in shadows the toolchain's own Linux XCTest. That module has no `XCUIApplication`, so a passing check also shows the stand-in was the one loaded.
       - **Expected:** 0 errors and 0 warnings in both passes, on both toolchains.
    3. **The negative controls.** Each is a mutated copy that must fail its own check. §7.3's six must fail the ios pass, and there are five new ones:
       - a misspelled identifier constant in `ResultsView.swift`, which must fail the ios pass;
       - a misspelled identifier constant in the test, which must fail the UI test's ios pass;
       - `tap()` on the test's macOS path, which must fail the UI test's macos pass;
       - `X1.xctestplan` from HEAD, which must fail the plan check (two targets, no `codeCoverage`);
       - `Apps/project.yml` from HEAD, which must fail the project check.

       A control whose mutation didn't apply is void.
    4. **The plan check** (Python): each new plan is valid JSON and lists exactly its one target, with `codeCoverage` false and `targetForVariableExpansion` LisaProof.
    5. **The project check:** a line-and-indentation check, not a YAML parse. It requires:
       - the scheme's two plans;
       - no `X1.xctestplan` anywhere;
       - the identifier file in both UI test targets' sources.

       No YAML parser, Ruby or XcodeGen is installed here, and none will be. XcodeGen's own reading of the file is the owner's `xcodegen generate`.
    6. **The harness,** with its home in the run directory (`--home`):
       - the debug build with tests into `.build/r2-run`: 0 warnings, 0 errors;
       - the R1 suite: 376 tests in 66 suites;
       - `lisa-verify run --mode fixture` (S-24): 9 of 9 PASS;
       - `lisa-verify pair-session` for each of the three pairs: each device's line names its own plan;
       - `lisa-verify cases --markdown`: it may differ from `Harness/docs/CASES.md` only in the three E-2 rows' expected outcome.
    7. **`swift format lint`** on every changed Swift file.
    8. **The SHA-256 of every checked file** is recorded. After the commits, the committed blobs must match them.

**D. Documents** (after the code commits)

13. `change: Harness/docs/SETUP-APPLE.md`
    - **The introduction:** one sentence on attempt 2's outcome.
    - **§1:** Xcode 26 or later (attempt 2 used 27.2). On the iPhone and iPad: Developer Mode, and Settings › Developer › Enable UI Automation.
    - **§2:**
      - Build for the device itself, never a Simulator: a Simulator product has no profile, and the preflight stops on it.
      - Give each build a fresh `-derivedDataPath`, so its log shows the compile.
      - Builds from Xcode's window don't count for E-2, because they don't set `LISA_PROOF_COMMIT`.
      - The product paths for installing and for the preflight.
      - Add `-allowProvisioningUpdates` if `xcodebuild` reports a missing profile.
    - **Line 48, the test plans:**
      - the two plans and their commands, with `-resultBundlePath`;
      - choosing X1-iOS in Xcode for an iPhone or iPad;
      - the note on re-adding a missing target, now for each plan's one target.
14. `change: Harness/docs/CASES.md`: regenerated with `lisa-verify cases --markdown`, because step 11 changes the E-2 cases' expected outcome. Only if the generated output differs from the file.

**E. Records** (after the documents), each in its own commit

15. `record: docs/DECISIONS.md`: D-77 (§4).
16. `record: docs/VERIFICATION-SCENARIOS.md`: a new entry **M1-8d X1 attempt 3: the fix and its Linux checks**, as M1-8b recorded attempt 2's fix. It covers the commits, every check in C with its result, and what isn't shown.
17. `record: docs/REQUIREMENTS-MATRIX.md`: the X1 row (line 133) gets attempt 2's statuses (§2) and the fix's commits, and says attempt 3 is requested.
18. `record: R2-CHECKPOINT.md`:
    - §6: attempt 2's outcome and the attempt 3 request;
    - §10: results received and attempt 3 requested; still no live action;
    - §11: back to the M3 slice.

**F. The request for attempt 3** (§8), naming the head commit once E is committed, so the sheet the owner reads matches the code.

## 7. Contingency

**If `click()` still doesn't switch the tab** in attempt 3, the next fix makes navigation deterministic:
- `ProofRootView`'s `TabView` gets a `selection` binding and the shortcuts ⌘1–⌘4;
- the macOS test switches tabs with `typeKey`.

That changes the app, so it gets its own decision. It is held back until evidence asks for it.

**Telling the two failures apart:** the new header assertion (step 7) separates them. A missing header means the navigation failed. A header without its fields means the field identifiers didn't reach the fields.

## 8. Attempt 3: what the owner is asked to run

At the named commit or later, on the Mac, the iPhone and the iPad:

1. **Before fetching:** if Xcode changed `X1.xctestplan` locally (the sheet's re-add step), discard that change, because the fix removes the file. Then run `cd Apps && xcodegen generate --spec project.yml`.
2. **E-2, on each device:**
   - the sheet's §2 build, with a fresh `-derivedDataPath`, keeping the full log;
   - install;
   - the preflight, with no "stops:" line;
   - the in-app E-2 check;
   - `lisa-verify observe`.
3. **The smoke test:**
   - **Mac:** `xcodebuild test -scheme LisaProof -testPlan X1-macOS -destination 'platform=macOS' -resultBundlePath <new path>`.
   - **iPhone and iPad:** `xcodebuild test -scheme LisaProof -testPlan X1-iOS -destination 'platform=iOS,id=<UDID>' -resultBundlePath <new path>`.
   - **If `xcodebuild` reports several matching Mac destinations,** `xcodebuild -showdestinations -scheme LisaProof` lists them. Use the plain "My Mac", not "Designed for iPad".
4. **Then N-1 and E-1,** as the sheet's §3–§5 describe.
5. **What to return** (the sheet's §7):
   - `xcodebuild -version`;
   - the three build logs and the three preflight outputs;
   - the result bundles;
   - `lisa-verify report` and the redacted export.

   Put them in `OwnerTests-Results/` as before, out of Git.

## 9. Done when

- **Commits:** every step of §6 is committed, one file each.
- **Checks:** every check in C passed, and all eleven negative controls failed as expected (the six existing and the five new).
- **State:** `git status` is clean, `plans/R2.md` is unchanged, and no owner detail is in any commit.
- **What that means:** the fix is ready for attempt 3, not verified. X1 passes only on the owner's results from all three devices.

## 10. Question for the owner

- **Q-1: a per-device line in the preflight.** Plan L3520 says "`lisa-verify preflight apple` names the scheme, plan and destination for each device before a session". It doesn't today, and that predates attempt 2.
  - **Why it helps now:** with two plans, it would tell the owner which one to run on each device.
  - **Cost:** one more file (`Harness/Sources/lisa-verify/PreflightCommand.swift`) and its check.
  - **Recommended:** add it to this fix, after step 11.
  - **Default:** it's left out unless the owner says so.

## 11. What the self-review changed from the first draft

- **E-2 builds:** the sheet's §2 already gives command-line device builds with `LISA_PROOF_COMMIT`. The document change now covers only what was missing: the device and not a Simulator, a fresh derived-data path, and Developer Mode with UI Automation.
- **Harness tests:** no tracked test covers `pair-session`, because `Harness/` has no tests and `Tests/` doesn't cover it. The draft's "change the matching harness test" is replaced by check 12.6, the kind M1-9 used.
- **Results-area check:** the "Results area opened" check now uses an identifier on the header's `Text`, not on the `Form`.
- **Identifier file:** it moved from `Results/` to `App/`, the place for app-wide pieces.
- **Records:** attempt 2 is recorded first (M1-8c, as `Handoff.md` §8 asks). The fix gets its own entry (M1-8d), as M1-8b did for attempt 2's.
- **E-2 guide:** it gains the preflight that `Handoff.md` §8's pass rule needs, so `CASES.md` is regenerated.
- **D-77's trade-off, corrected:** ⌘U still uses the default plan, so the iOS plan has to be chosen in Xcode.
- **Checks:**
  - how `#if os(macOS)` is checked on Linux;
  - the UI test file as its own module;
  - the toolchain's own XCTest shadowed by the stand-in;
  - a textual project check, because there's no YAML parser here;
  - controls for the plan file and `project.yml`.
- **Commit order:** commits now come after the checks, and the committed blobs are compared with the checked files.
- **Numbering:** the decision number is "the next free" (D-77 now), in case §9 steps 2–5 add a decision first.
- **The request** names the head after the records, not the last code commit, so the owner's sheet matches the code.
