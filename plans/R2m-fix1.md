<!-- Fix plan for X1 attempt 2 (R2, session X1), revision 5. A draft for the owner's review: nothing in it has been started. -->
# R2m-fix1: fix plan for X1 attempt 2

**Status:** revision 5, a draft for the owner's review. It replaces revision 4 (`4d40a35`) and takes in the owner's review of revision 4 (§1.4). **Nothing in it has been started:** no environment or tool rebuild, no code change, no record and no attempt 3. Each needs the owner's separate go-ahead.
**Written:** 2026-12-01, from 17:08Z, by Claude in the Linux sandbox. The reviews used `feature/distributive` at `1104a4f`. HEAD is `4d40a35`, whose commits since `1104a4f` change only this file, so every code reference below holds at both.

**Sources:**
- the owner's files in `OwnerTests-Results/`, which Git ignores on purpose: three Xcode build-log exports and one macOS `.xcresult`;
- Claude's review notes, `.tmp/r2/20261201-x1a2-review/README.md` (temporary, in this sandbox only);
- the repository at the commits above.

**Privacy:** this file quotes no Apple ID, team ID, device identifier, account name or file from the owner's Mac.

**Claims and labels.** Nothing here was built, run or tested on an Apple platform. Each check carries one of these labels:
- **[Linux-run]:** portable code executed in this sandbox (§8 names the environment).
- **[Linux-stand-in]:** Apple-platform code type-checked against Claude-written stand-ins for Apple's frameworks. It shows the code compiles against Claude's model of the SDK, and nothing about behaviour at run time.
- **[Mac, open]:** a judgment only a real Apple run can make. It stays open until attempt 3, and §13 lists each one.

`plans/R2.md` stays unchanged. D-77, D-78 and D-79 record where this plan departs from it or makes it precise (§4).

## 1. Decisions and scope

### 1.1 The owner's decisions

1. **Per-platform runs: option B** (2026-12-01). Test plan `X1` becomes `X1-macOS` and `X1-iOS` (D-77).
2. **Order (`Handoff.md`):** §9 steps 1–5 first, then this fix as §9 step 6. Inside it, §8's order applies:
   - record attempt 2 first;
   - then one fix covering every reported error, with the §7.3 type-check and a negative control for each failure's shape;
   - commit;
   - request attempt 3, naming the commit.
3. **The keychain access group** stays `$(AppIdentifierPrefix)org.example.lisa.proof`. It is recorded as an observation only.
4. **Raw evidence stays on the owner's Mac.** The owner returns redacted exports only, and chooses any further diagnostics to share (plan §10.8, L3589–L3590).
5. **The Xcode window is the preferred path.** The command line stays equivalent.

### 1.2 Earlier reviews

- **The review of revision 2:** its six findings are I-7 to I-13. They are kept.
- **The review of revision 3:** its eight findings are I-14 to I-21. They are kept.

### 1.3 Preserved, as the owner asked

- the per-build identity;
- the fingerprint covering the Debug dylib;
- the full-SHA binding;
- independent Design A and Design B decisions;
- the Xcode-window workflow;
- generic preflight compatibility;
- redacted-only returns.

Also kept: the corrected attempt-2 record (§2), the plan split, the Results-tab diagnostics, the keychain decision, the Handoff order, and I-13's requirement for E-1 evidence from all three platforms.

### 1.4 The review of revision 4 (2026-12-01)

The review's own text didn't come with the request. Its eight findings are taken from the request's eight named points. §16 maps each one, and is the place to correct this if the review's wording differs:

| # | Finding |
|---|---|
| F1 | One valid Mac path, from Build For Testing to smoke PASS |
| F2 | A delayed observation across a run or nonce change |
| F3 | A pair with matching test metadata but disjoint authenticated sessions |
| F4 | A rebuild after partial success |
| F5 | The commands, checked against the current source |
| F6 | A pre-commit Linux gate that can execute in its stated environment |
| F7 | An aggregation negative control that reaches the code it mutates |
| F8 | A named field in the redacted return for every fact final sign-off needs |

Each was checked against the source and confirmed (I-22 to I-29, §3). §10 traces F1–F4 through to the verdict the reviewer sees.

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
| I-1 | Test plan `X1` holds both UI test targets, so the iOS runner was launched on the Mac | 22–24, 26, 29–31, 40, 56 |
| I-2 | On macOS, `tap()` on "Results" didn't switch tabs | 25 |
| I-3 | **Latent:** the fields are found by their titles, which macOS shows as separate labels | 3, 18, 25 |
| I-4 | Coverage was collected without being asked for, and failed in the App Sandbox | 22, 23 |
| I-5 | Simulator builds counted as device builds, and the E-2 guide leaves out the preflight | 35–38, 40, 54, 56 |
| I-6 | Builds from Xcode's window carried no commit, and their logs showed no compile | 20, 21, 24, 35, 43–45, 54, 56 |
| I-7 | **A false E-2 PASS path:** a silent `runE2()` return, and a manual PASS counting | 13, 17, 18, 27, 33–37, 47–53 |
| I-8 | **The preflight isn't affirmative:** swallowed tool failures, `stops:` exiting 0 | 29, 33, 34, 38–40, 56 |
| I-9 | **The commit isn't carried everywhere:** the target-level `LISA_PROOF_COMMIT: ""` | 7, 13–15, 18, 20–25, 40, 43–45, 47 |
| I-10 | **Plan resolution is unverified** | 22–25, 36, 56 |
| I-11 | **The Results-tab failure can't be diagnosed** | 25 |
| I-12 | **Revision 2's attempt-2 table** didn't credit the iPhoneOS compile | 1 (§2 above) |
| I-13 | **E-1 passes on one device** | 47, 48 |
| I-14 | **Builds aren't bound to their destination and product;** the Debug code lives in `LisaProof.debug.dylib` | 6, 7, 24, 32, 35–38, 40, 47 |
| I-15 | **The origin of observations is lost** | 8–12, 14–17, 47 |
| I-16 | **N-1 can't support the M6 decision:** one design's failure hides the other | 30, 31, 47, 48, 54, 58 |
| I-17 | **The preflight isn't strict for X1, and isn't scoped to it** | 28, 38–40, 43, 45, 60 |
| I-18 | **The commit isn't checked end to end** | 24, 25, 28, 35, 36, 38, 41–45 |
| I-19 | **The Xcode-window workflow is incomplete** | 24, 35, 36, 41, 42, 56 |
| I-20 | **Raw evidence leaves the Mac, and the redactor leaks** | 34, 50–53, 56, 57 |
| I-21 | **Revision 3's checks ran before their inputs existed** | §7 C0–C4, §8 |
| I-22 | **F1: the Mac's path was undefined.** See below | 35, 37, 38, 40, 41, 47, 56; §10.1 |
| I-23 | **F2: observations take the context of when they arrive, not when they were made.** See below | 8, 12, 14, 17–19; §10.2 |
| I-24 | **F3: a pair is matched on metadata, not on a shared authenticated session.** See below | 10, 13, 27, 47; §10.3 |
| I-25 | **F4: a rebuild can revoke an earlier PASS, and credit comes from a merely preflighted build.** See below | 47, 48, 54, 56; §10.4 |
| I-26 | **F5: revision 4's sheet disagreed with the source.** See below | 31, 45, 54, 56, 59; §14 |
| I-27 | **F6: revision 4's Linux gate couldn't run as stated.** See below | 2, 45; §8 |
| I-28 | **F7: the aggregation control didn't reach the aggregator.** See below | 4, 5, 9–11, 15, 16; §8 C1.3, C1.8 |
| I-29 | **F8: final sign-off facts had no named fields in the return.** See below | 47, 51–53, 57; §11 |

**I-22 in detail (F1):**
- **Rules written only for iOS devices:** revision 4's build judge required "the model's family is the case's (iPhone or iPad)" and "`device-sha256` is the named device's". For the Mac, `--device` is refused, so neither rule has a value to check.
- **An empty identity line:** `TARGET_DEVICE_*` may be empty for My Mac (A-2).
- **Unspecified:**
  - what binds the Mac's build and product to this Mac;
  - which `.app` the Mac's self-check runs from;
  - which device field the Mac's smoke row compares.
- **No walk-through** of the Mac path existed to check these against.

**I-23 in detail (F2):**
- **The callbacks:** the nearby controller's callbacks build entries from the live `context` and `nearbyConfiguration` when they fire (`ProofModel.swift:166-184`).
- **The store:** `append` writes into the store of the run ID that is current at that moment (`store()`, `:299-305`).
- **A fetch** builds its entry after `await ProbeFetchRunner.fetch` (`:246-250`), from the context of that later moment.
- **Nothing is locked** while a measurement runs. The run ID, case, role, pair, condition and nonce fields (`ResultsView.swift:14-21`) stay editable, and so do the Nearby tab's design, suite, fault and harness-role pickers (`NearbyProofView.swift:14-27`).
- **The effect:** revision 4's "the origin at that moment" would stamp a late report with the new nonce and write it into the new run.

**I-24 in detail (F3):**
- **The data exists:** a nearby record carries `sessionCodes`, documented as "equal on both devices of one TLS session" (`ProofResultRecord.swift:28-29`).
- **Nothing compares it:** revision 4's matching compares neither device's codes, nor the session used for the timed frames.
- **No identities:** the records carry neither device's own proof identity nor its peers'.
- **Two role fields:** the Results tab's role and the Nearby tab's harness role are separate fields, and nothing checks that they agree.

**I-25 in detail (F4):**
- **A revoked PASS:** revision 4's rule that "the latest record of a part decides" lets a later, incomplete rebuild turn an E-2 PASS into a mismatch.
- **Too little to credit:** N-1 and E-1 were credited from a merely preflighted build.
- **A build that can't qualify:** revision 4 allowed Product › Run, whose build has no `.xctestrun` for `attach-build` to take.

**I-26 in detail (F5):**
- **Missing entries:** revision 4's N-1 steps didn't enter the case ID (`ResultsView.swift:15`), or choose the Nearby tab's design and harness role.
- **Product › Run:** allowing it contradicted `attach-build`'s need for the same action's test-run file.
- **No inventory:** nothing separated existing commands and options from new ones.
- **Unchanged:** the existing `export` already refuses an existing file (`ExportCommand.swift:12`).

**I-27 in detail (F6):**
- **A dirty tree:** C1 runs with B's edits uncommitted, so `run --mode device --session X1` would refuse the dirty tree, not "accept".
- **No HEAD binary:** "HEAD's binary" was built nowhere.
- **No macOS branch on Linux:** HEAD's generic `--app` path is compiled only for macOS, so it can't produce a Linux output to compare against.
- **A missing tool:** `uuidgen` isn't installed in this sandbox, and installing it needs permission.

**I-28 in detail (F7):**
- **What O1 and O2 reached:** they exercised only `ProofEvidenceOrigin.swift`. The rule's use in `nearbyRecord` and in the fetch record was type-checked only.
- **Why the entries can't run on Linux:** `ProofEvidenceEntry` refers to `ProbePlatformFactsReport` (in a file importing `Darwin` and `Network`), and its fetch trace refers to `ProbePathKind`, `ProbeNAT64Evidence` and `ProbeDial` (in files importing `Network`, `dnssd` and `Security`).
- **Why the checks can't either:** `ProofCellCheck` needs `ProofDesign`, which lives in a file that also refers to `DesignAPSKSuites`.

**I-29 in detail (F8):**
- **Facts outside the return:** revision 4's sign-off needed `final-status.txt`, the listed plans, the Xcode version, whether each device was physical, and each assumption's outcome. Some of these were plain files outside the return, and some had no field at all.

## 4. Decisions to record (the next free numbers at the time of writing)

### D-77: two X1 test plans (the owner's decision of 2026-12-01; unchanged)

- **Decision:** two test plans in scheme `LisaProof`:
  - `X1-macOS`, holding `LisaOwnerUITests-macOS`, the default plan;
  - `X1-iOS`, holding `LisaOwnerUITests-iOS`.

  `X1.xctestplan` is removed. Both plans set `"codeCoverage": false`, name LisaProof as the target for variable expansion, and carry `LISA_PROOF_EXPANSION_TARGET = $(PRODUCT_NAME)` and `LISA_PROOF_COMMIT = $(LISA_PROOF_COMMIT)`.
- **Why:** a plan holding both platforms' targets always launches one runner on the wrong platform (I-1).
- **What it changes in the plan:** plan §10.8's "one test plan per session and area" (L3519) and "test plan `X1`" (L3520) become, for X1, one test plan per session and platform. `plans/R2.md` itself stays unchanged.
- **What stays:** the session name, its case IDs, and the label "harness test plan X1" in the proof's records.
- **The trade-off:** ⌘U uses the default plan. Testing on an iPhone or iPad needs Product › Test Plan › X1-iOS first.

### D-78: the build and product identity, E-2's evidence, the strict X1 preflight and the commit

1. **The build identity:** a post-build script, "Lisa Proof build identity", runs on every LisaProof build.
   - **What it writes:** `LisaProofBuildIdentity.plist` into the product, holding a fresh build-action UUID, the commit, `PLATFORM_NAME`, `SDK_NAME`, `TARGET_DEVICE_MODEL`, and the SHA-256 of `TARGET_DEVICE_IDENTIFIER`.
   - **What it prints:** the same values as one log line, `LISA_PROOF_BUILD_IDENTITY action=… commit=… platform=… sdk=… model=… device-sha256=…`.
   - **Sandboxing:** user-script sandboxing stays on, because the script's one output is declared.
2. **The product fingerprint** is a SHA-256 over a sorted manifest of `<relative path> TAB <SHA-256>` lines.
   - **It covers:**
     - every file starting with a Mach-O or universal-binary magic number: the stub `LisaProof`, `LisaProof.debug.dylib`, `__preview.dylib`, and any embedded framework, dylib or plug-in executable;
     - `Info.plist`;
     - `LisaProofBuildIdentity.plist`;
     - the embedded provisioning profile.
   - **It leaves out** other resources and `_CodeSignature/`.
   - **Who computes it:** the app, over its own bundle, and the preflight, over the `.app`. These are two implementations, cross-checked by execution on Linux.
3. **A qualified build (new).** A build (one build action and one fingerprint) of a case's device is qualified when all three of these hold:
   - its build record is accepted: the log and the `.xctestrun` of one Build For Testing action;
   - its strict preflight is `ready`;
   - an imported self-check of the same action and fingerprint passed.

   Qualification may come after measurements made on that build. Records count from the moment their build qualifies. A build without a test-run file, such as one from Product › Run, can't qualify, so the sheet forbids Product › Run for X1.
4. **The Mac (new):**
   - **No device to name:** the Mac case names no `--device`.
   - **The identity line:** it may leave `model` and `device-sha256` empty for My Mac (A-2). If they are filled, the model's family must be Mac. A Mac case's log needs the `macosx` platform and SDK and the `-apple-macos` triple.
   - **What binds the Mac's product to this Mac:**
     - the build log and the product come from this Mac's fresh DerivedData;
     - the preflight runs on this Mac against that product;
     - the self-check and the smoke run carry that product's build action and fingerprint.
   - **Profile listing:** whether the Mac's profile lists this Mac's provisioning UDID (read with `system_profiler`) is recorded, but it isn't a condition (A-13).
5. **The strict X1 preflight** applies only to `preflight apple --run <X1 run> --case <E-2 case>`.
   - **What it checks:** §7 step 38's list.
   - **A missing required field** is a recorded reason.
   - **Unchanged:** bare `preflight apple` (used by `quickstart`), the generic `--app` checks and the push checks, including their exit status 0 after `stops:`.
6. **The commit:**
   - **X1 run creation refuses** a `LISA_VERIFY_COMMIT` that differs from HEAD, a dirty tree, or a missing HEAD.
   - **It records** the commit, the configured LisaProof bundle ID and team, and the checkout's local path. The path is never exported.
   - **It writes** the git-ignored `Apps/Config/ProofCommit.local.xcconfig`.
   - **`--dry-run`** checks and prints without writing anything.
   - **The SHA is compared exactly** in the identity line, the `.xctestrun`, `Info.plist` and the identity file, the app's records, and the runner's `lisa-proof-commit` attachment.
7. **Schema:**
   - **Results gain:** optional `buildAction`, `productFingerprint` and `ignoredEvidenceEntries`.
   - **A record's `pairSession` gains:** optional `deviceID`, `peerDeviceIDs` and `timedSessionCode`.
   - **Runs gain:** an optional `x1` block.
   - **Each run gains:** `apple-evidence.jsonl`.
8. **A labelled test seam:** `LISA_VERIFY_APPLE_TOOLS=<dir>` replays recorded outputs of Apple's tools.
   - Output produced this way says so.
   - A device or live run refuses evidence produced through it.
   - Without the variable, behaviour on Linux is HEAD's.

### D-79: the origin of observations, N-1 by design, E-1's coverage and the returns

1. **The origin rule, captured at the start (changed).**
   - **When the origin is fixed:** at the moment a measurement starts (Start in the Nearby tab, a subcase's Run in the Fetch tab, the E-2 button, a prompt observation). It is fixed as:
     - the run;
     - the case;
     - the Results-tab role, and the Nearby-tab harness role;
     - the pair and the condition;
     - the issued nonce;
     - the design;
     - the build action and fingerprint.
   - **How it is used:**
     - every entry the measurement produces carries that origin, however late it arrives;
     - the entry is written to the origin's run store;
     - a Finish counts only entries whose origin matches its own.
   - **The lock:** while a nearby measurement runs, the identity-bearing fields and pickers are locked. The reconnection-trigger picker stays free, because the procedure changes it mid-cell.
   - **What may be reused:**
     - device-level permission observations, across cells and nonces, in the same run on the same build;
     - any entry across app relaunches, with the same origin.

     Nothing else.
   - **Older entries without an origin** never count. They are counted as ignored.
2. **A nonce per design pass.** `pair-session <cell> --design A|B` issues it. The latest for a cell and design is current, and earlier ones are superseded.
3. **N-1 by design and cell.** A cell's design is PASS only when it has two credited records, matching on all of these:
   - the run, the case and the case's condition;
   - the current nonce;
   - the expected platform for each role;
   - each record's harness role equal to its role;
   - two distinct devices;
   - **one authenticated session, at least (new):**
     - the two records share a session code;
     - the sender's timed session appears in the receiver's codes;
     - each record's peers name the other record's device.

   **Missing evidence is never a failure.** A design is eligible when all nine of its cells are PASS, whatever the other design shows (`Handoff.md` §8).
4. **Crediting (changed):** an N-1 or E-1 record is credited only from a qualified build of its platform, with the run's commit. E-1 needs credited records from macOS, iOS and iPadOS.
5. **Returns:**
   - **The format:** version 2 of the redacted export. It adds an `x1` section of named fields (§11), one per device and one for the run.
   - **Raw evidence** stays on the Mac.
   - **The redactor** covers paths, names, device identifiers, the team ID, signing identities and bundle IDs.

## 5. Gate and order

1. **The owner's go-ahead,** after reviewing this file. A "check", "verify" or "report" request isn't one.
2. **`Handoff.md` §9 steps 1–5:**
   - inspect;
   - the run directory (§7.1);
   - the environment amendment;
   - the quota tools (§7.4);
   - the resume record.

   The guard v3 question stays the owner's (`Handoff.md` §5). Without a decision, the guard is rebuilt to v2's rules, and pauses stay manual.
3. **This plan, as §9 step 6:** §7, in order.
4. **§9 step 7,** the M3 slice, follows once §7's records are committed. It doesn't wait for attempt 3.

**Rules throughout** (`CONSTRICTION.md`, `Handoff.md` §4):
- **Commits:** one file-level operation per commit, with code, documents and records in separate commits, using the message form `add:`, `change:`, `remove:` or `record:`, then the path in backticks, then ` — what changed (M1 X1, D-nn)`.
- **No rewriting:** never amend, squash or rewrite a commit.
- **Check before commit:** every file is checked before it is committed, and C4 compares every committed file with the file that was checked.
- **Temporary files** go only under `.tmp/r2/<run>/`. They are never edited in place, overwritten or removed.
- **Labels:** every check carries one.
- **The UI test change:** `ProofSmokeUITests.swift` is an R2 file, so P-07 doesn't apply. Every assertion stays, with the same condition and message; assertions and attachments are only added.

## 6. Affected files

| Step | File | Operation |
|---|---|---|
| 1, 66 | `docs/VERIFICATION-SCENARIOS.md` | record M1-8c, then M1-8d |
| 3 | `Apps/Proof/App/ProofAccessibilityID.swift` | add |
| 4 | `Apps/Proof/Nearby/ProofDesign.swift` | add (the enum moved, unchanged) |
| 5 | `Apps/Proof/Nearby/ProofNearbyConfiguration.swift` | change (the enum moved out) |
| 6 | `Apps/Proof/Results/ProofBundleFingerprint.swift` | add |
| 7 | `Apps/Proof/Results/ProofBuildIdentity.swift` | add |
| 8 | `Apps/Proof/Results/ProofEvidenceOrigin.swift` | add |
| 9 | `Apps/Proof/Results/ProofEvidenceItem.swift` | add |
| 10 | `Apps/Proof/Results/ProofCellEvaluation.swift` | add |
| 11 | `Apps/Proof/Results/ProofFetchEvaluation.swift` | add |
| 12 | `Apps/Proof/Results/ProofEvidenceEntry.swift` | change |
| 13 | `Apps/Proof/Results/ProofResultRecord.swift` | change |
| 14 | `Apps/Proof/Results/ProofEvidenceMapping.swift` | change |
| 15 | `Apps/Proof/Results/ProofCellAggregator.swift` | change |
| 16 | `Apps/Proof/Results/ProofFetchCaseEvaluator.swift` | change |
| 17 | `Apps/Proof/App/ProofModel.swift` | change |
| 18 | `Apps/Proof/Results/ResultsView.swift` | change |
| 19 | `Apps/Proof/Nearby/NearbyProofView.swift` | change |
| 20 | `Apps/Config/Proof.xcconfig` | add |
| 21 | `.gitignore` | change |
| 22, 23 | `Apps/OwnerVerification/TestPlans/X1-macOS.xctestplan`, `X1-iOS.xctestplan` | add |
| 24 | `Apps/project.yml` | change |
| 25 | `Apps/OwnerVerification/Shared/ProofSmokeUITests.swift` | change |
| 26 | `Apps/OwnerVerification/TestPlans/X1.xctestplan` | remove |
| 27 | `Harness/Sources/LisaVerifyKit/VerifyResultRecord.swift` | change |
| 28 | `Harness/Sources/LisaVerifyKit/VerifyRun.swift` | change |
| 29 | `Harness/Sources/LisaVerifyKit/X1LaunchTarget.swift` | add |
| 30 | `Harness/Sources/LisaVerifyKit/VerifyPairSession.swift` | change |
| 31 | `Harness/Sources/lisa-verify/PairSessionCommand.swift` | change |
| 32 | `Harness/Sources/LisaVerifyKit/VerifyBundleFingerprint.swift` | add |
| 33 | `Harness/Sources/LisaVerifyKit/VerifyAppleEvidence.swift` | add |
| 34 | `Harness/Sources/LisaVerifyKit/VerifyRunStore.swift` | change |
| 35 | `Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift` | add |
| 36 | `Harness/Sources/LisaVerifyKit/VerifyTestRunFile.swift` | add |
| 37 | `Harness/Sources/lisa-verify/AttachBuildCommand.swift` | add |
| 38 | `Harness/Sources/LisaVerifyKit/ApplePreflightX1.swift` | add |
| 39 | `Harness/Sources/lisa-verify/AppleToolRunner.swift` | add |
| 40 | `Harness/Sources/lisa-verify/PreflightCommand.swift` | change |
| 41 | `Harness/Sources/LisaVerifyKit/VerifyXcresultSummary.swift` | add |
| 42 | `Harness/Sources/lisa-verify/ReadXcresultCommand.swift` | add |
| 43 | `Harness/Sources/LisaVerifyKit/X1RunSetup.swift` | add |
| 44 | `Harness/Sources/lisa-verify/HarnessInfo.swift` | change |
| 45 | `Harness/Sources/lisa-verify/RunCommand.swift` | change |
| 46 | `Harness/Sources/lisa-verify/LisaVerifyCommand.swift` | change |
| 47 | `Harness/Sources/LisaVerifyKit/VerifyX1Credit.swift` | add |
| 48 | `Harness/Sources/LisaVerifyKit/VerifyReport.swift` | change |
| 49 | `Harness/Sources/lisa-verify/ReportCommand.swift` | change |
| 50 | `Harness/Sources/LisaVerifyKit/VerifyRedactor.swift` | change |
| 51 | `Harness/Sources/LisaVerifyKit/VerifyX1Return.swift` | add |
| 52 | `Harness/Sources/LisaVerifyKit/VerifyRedactedExport.swift` | change |
| 53 | `Harness/Sources/lisa-verify/ExportCommand.swift` | change |
| 54 | `Harness/Sources/LisaVerifyCases/X1Catalogue.swift` | change |
| 56 | `Harness/docs/SETUP-APPLE.md` | change |
| 57 | `Harness/docs/RESULTS.md` | change |
| 58 | `Harness/docs/PAIRED-SESSIONS.md` | change |
| 59 | `Harness/README.md` | change |
| 60 | `Harness/config/owner-verify.example.json5` | change |
| 61 | `Harness/docs/CASES.md` | change (regenerated) |
| 63, 64, 65 | `docs/DECISIONS.md` | record D-77, then D-78, then D-79 |
| 67 | `docs/REQUIREMENTS-MATRIX.md` | record |
| 68 | `R2-CHECKPOINT.md` | record |

**Unchanged on purpose:**
- `plans/R2.md`, both entitlements files, `Package.swift` and `Package.resolved`;
- `E2ModuleSmokeCheck.swift`;
- `ApplePreflight.refusals`;
- `ProbePlatformFacts.swift` and the other Network files. The evaluators read entries through a small protocol, so the payload types don't need to move.

**One deliberate duplication:** the fingerprint exists twice, in steps 6 and 32. C1.3's F4 executes both on the same bundles.

## 7. Steps

### A. Record attempt 2 first

1. `record: docs/VERIFICATION-SCENARIOS.md`: a new entry **M1-8c X1 attempt 2**. It records §2's two tables row by row, the causes with their confidence, the keychain-group observation, and what wasn't returned. C0 runs before its commit.
2. **Keep HEAD's harness binary** (CH, before any edit of B):
   - with the tree clean at HEAD, `swift build --scratch-path .build/r2-run` (reporting no compile if it is current);
   - then copy `.build/r2-run/out/Products/Debug-linux-x86_64/lisa-verify` to `.tmp/r2/<run>/x1/head-binary/`, recording its SHA-256.

   It is the baseline for C1.6.

### B. Code

Every file is edited first, then checked (C1), then committed one at a time in this order. New parameters have defaults and new types land before their users, so every commit builds. A failed check is fixed in the working tree before anything is committed.

**The app and the project**

3. `add: Apps/Proof/App/ProofAccessibilityID.swift`: `runContextHeader`, `runIDField`, `harnessNonceField` and `buildIdentityText`.
4. `add: Apps/Proof/Nearby/ProofDesign.swift`: `ProofDesign`, moved unchanged from `ProofNearbyConfiguration.swift`. With no imports and no dependencies, it lets `ProofCellCheck` compile on Linux.
5. `change: Apps/Proof/Nearby/ProofNearbyConfiguration.swift`: the moved enum is removed. Nothing else changes.
6. `add: Apps/Proof/Results/ProofBundleFingerprint.swift`: D-78 item 2's algorithm. It uses Foundation and LisaCrypto, and is portable.
7. `add: Apps/Proof/Results/ProofBuildIdentity.swift`: reads the identity file and computes the fingerprint once. It is "unknown" if either can't be read.
8. `add: Apps/Proof/Results/ProofEvidenceOrigin.swift`: the origin of D-79 item 1, fixed when a measurement starts. It is portable.
9. `add: Apps/Proof/Results/ProofEvidenceItem.swift`: the portable protocol that the evaluators read. It exposes:
   - the case key, the check and the design;
   - the status and what was observed;
   - the origin;
   - the session code;
   - the peer device ID;
   - whether this entry is the timed session.
10. `add: Apps/Proof/Results/ProofCellEvaluation.swift`: **the decisive part of `nearbyRecord`, as portable code.** It is generic over `ProofEvidenceItem`. Given the entries, the Finish's origin and the design, it returns:
    - each check's status;
    - the cell's status and cause;
    - the ignored entries, counted by reason (other build, other nonce, other run, no origin);
    - the session codes, the peers and the timed session's code.
11. `add: Apps/Proof/Results/ProofFetchEvaluation.swift`: the same for an E-1 case's subcases and the owner's observation.
12. `change: Apps/Proof/Results/ProofEvidenceEntry.swift`: an optional `origin`, and conformance to `ProofEvidenceItem`. The conformance is one line per property and is type-checked only.
13. `change: Apps/Proof/Results/ProofResultRecord.swift`
    - **The record:** optional `buildAction`, `productFingerprint` and `ignoredEvidenceEntries`.
    - **`pairSession`:** optional `deviceID`, `peerDeviceIDs` and `timedSessionCode`.
14. `change: Apps/Proof/Results/ProofEvidenceMapping.swift`: every entry is built from a given origin, never from the live context.
15. `change: Apps/Proof/Results/ProofCellAggregator.swift`
    - **`nearbyRecord`** calls `ProofCellEvaluation` and computes no status itself.
    - **`record(…)`** carries the build action, the fingerprint, the ignored count and the new pair-session fields.
16. `change: Apps/Proof/Results/ProofFetchCaseEvaluator.swift`: `record` calls `ProofFetchEvaluation`.
17. `change: Apps/Proof/App/ProofModel.swift`
    - **Starting a measurement:** `startNearby()`, `runFetch`, `runE2()` and `recordPromptObservation()` each fix the origin when they start.
    - **Late entries:** the controller's callbacks and the fetch's continuation use that fixed origin, and write to the origin's run store.
    - **The lock:** `measurementInProgress` drives it.
    - **`runE2()`:** no silent return.
18. `change: Apps/Proof/Results/ResultsView.swift`
    - **A first section, "This build":** the commit's first 12 characters, the build action's first 8 and the fingerprint's first 16 (`buildIdentityText`).
    - **The identifiers.**
    - **The E-2 button,** with its outcome.
    - **The lock:** the run ID, case, role, pair, condition and nonce fields are disabled while a measurement runs.
19. `change: Apps/Proof/Nearby/NearbyProofView.swift`: the Design, Suites, Fault and Harness role pickers are disabled while running. "Next reconnection trigger" isn't.
20. `add: Apps/Config/Proof.xcconfig`: `LISA_PROOF_COMMIT =`, then `#include? "ProofCommit.local.xcconfig"`.
21. `change: .gitignore`: adds `Apps/Config/ProofCommit.local.xcconfig`.
22. `add: Apps/OwnerVerification/TestPlans/X1-macOS.xctestplan`: one target, `LisaOwnerUITests-macOS`, written by name, with D-77's settings and environment entries.
23. `add: Apps/OwnerVerification/TestPlans/X1-iOS.xctestplan`: the same, with `LisaOwnerUITests-iOS`.
24. `change: Apps/project.yml`
    - **LisaProof:** `Proof.xcconfig` becomes its target xcconfig, and the target-level `LISA_PROOF_COMMIT` is removed.
    - **The identity script:** a post-build script, "Lisa Proof build identity". It runs every build, its one declared output is `$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/LisaProofBuildIdentity.plist`, and it uses only `/usr/bin/uuidgen` and `/usr/bin/shasum`.
    - **The UI test targets:** both gain the identifier file.
    - **The scheme:** its two plans.
    - **The comments.**
25. `change: Apps/OwnerVerification/Shared/ProofSmokeUITests.swift`: revision 4's test, unchanged:
    - the unique platform control for the Results tab;
    - `click()` on macOS and `tap()` on iOS and iPadOS;
    - the selected-tab assertion;
    - the header and field identifiers;
    - the diagnostics on failure;
    - the `lisa-proof-app-build` attachment;
    - the second test, attaching `lisa-proof-commit` and `lisa-proof-expansion-target`.
26. `remove: Apps/OwnerVerification/TestPlans/X1.xctestplan`, once `git grep` finds no reference to it outside historical records.

**The harness**

27. `change: Harness/Sources/LisaVerifyKit/VerifyResultRecord.swift`: the fields of step 13, last in each `init`, with defaults.
28. `change: Harness/Sources/LisaVerifyKit/VerifyRun.swift`: an optional `x1` block:
    - the configured bundle ID;
    - the team;
    - the commit's source;
    - the checkout's local path, which is never exported.
29. `add: Harness/Sources/LisaVerifyKit/X1LaunchTarget.swift`: the one mapping that `preflight` and `pair-session` both print from (unchanged from revision 4).

    | Device | E-2 case | Plan | Runner | Destination | Product platform | Family | App platform |
    |---|---|---|---|---|---|---|---|
    | mac | `OV-APPLE-X1-01` | X1-macOS | `LisaOwnerUITests-macOS` | `'platform=macOS'` | `macosx` | Mac | macOS |
    | iphone | `OV-APPLE-X1-02` | X1-iOS | `LisaOwnerUITests-iOS` | `'platform=iOS,id=<UDID>'` | `iphoneos` | iPhone | iOS |
    | ipad | `OV-APPLE-X1-03` | X1-iOS | `LisaOwnerUITests-iOS` | `'platform=iOS,id=<UDID>'` | `iphoneos` | iPad | iPadOS |
30. `change: Harness/Sources/LisaVerifyKit/VerifyPairSession.swift`: an optional `design`, and the destination taken from the mapping.
31. `change: Harness/Sources/lisa-verify/PairSessionCommand.swift`
    - **`--design A|B`,** required for X1's nearby cells.
    - **Each device's line:** from the mapping.
    - **What it prints:** the case ID, role, pair, condition, nonce, design and harness role to enter on each device.
32. `add: Harness/Sources/LisaVerifyKit/VerifyBundleFingerprint.swift`: the harness's copy of step 6.
33. `add: Harness/Sources/LisaVerifyKit/VerifyAppleEvidence.swift`: the build, preflight and smoke records, each with a verdict, its reasons and its facts (§11). A line without a known verdict reads as "no verdict".
34. `change: Harness/Sources/LisaVerifyKit/VerifyRunStore.swift`: `apple-evidence.jsonl`, and `local-sensitive.json` (never exported).
35. `add: Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift`: revision 4's judge, plus the Mac's rules (D-78 item 4).
    - **It accepts:**
      - an xcodebuild log ending `** TEST BUILD SUCCEEDED **` with exit status 0, or an Xcode-window export reading "Showing All Messages" on line 2 and ending with "Build succeeded";
      - no failure marker and no `error:` line;
      - LisaProof's own `SwiftCompile` tasks;
      - exactly one identity line, with the run's commit, the case's platform and SDK, the model's family (for the Mac: empty, or Mac) and the device digest (for the Mac: empty, or recorded);
      - the case's link triple;
      - a `CodeSign …/LisaProof.app` task.
    - **It reports** everything it found.
36. `add: Harness/Sources/LisaVerifyKit/VerifyTestRunFile.swift`: the `.xctestrun` judge, as in revision 4.
37. `add: Harness/Sources/lisa-verify/AttachBuildCommand.swift`: `attach-build <run-id> <case> --log <file> --xctestrun <file> [--exit-status <n>] [--device <UDID>]`.
    - **`--device`:** required for the iPhone and iPad, refused for the Mac.
    - **On the Mac,** it also runs `xcodebuild -project Apps/Lisa.xcodeproj -scheme LisaProof -showTestPlans` and records the listed plans.
    - **It exits non-zero** unless the build is accepted.
38. `add: Harness/Sources/LisaVerifyKit/ApplePreflightX1.swift`: the strict verdict, as revision 4's nine checks. Each check:
    1. **The bundle is readable:** `Info.plist`, the identity file and every fingerprinted file.
    2. **The bundle ID** is the configured one.
    3. **The platform** is the case's. A Simulator product is reported as one.
    4. **The build action** is an accepted build's, at that build's `CodeSign` path.
    5. **The commit** is the run's.
    6. **The signature:** `codesign --verify --strict` exits 0, with an Apple Development authority and the run's team.
    7. **The entitlements:** the application identifier is `<team>.<bundle ID>`, and `get-task-allow` is true.
    8. **The profile:** its team, a future expiry, an exact application identifier, and a `ProvisionedDevices` list.
    9. **The device, for the iPhone and iPad:** named, explicitly listed, and its digest equal to the build's.

    **The Mac:** check 9 doesn't apply. "This Mac listed" is recorded as yes, no or unknown, and isn't a condition.
39. `add: Harness/Sources/lisa-verify/AppleToolRunner.swift`: runs Apple's tools with their exit statuses, plus the labelled seam.
40. `change: Harness/Sources/lisa-verify/PreflightCommand.swift`
    - **Bare and generic paths:** as HEAD. On Linux without the seam, they print HEAD's line, byte for byte. On the Mac, the same printed lines and exit statuses.
    - **`--run <run-id> --case <case> [--device <UDID>]`** with exactly one `--app`. It:
      - runs the strict verdict;
      - prints the mapping line, each check, the commit, the build action, the fingerprint and `xcodebuild -version`, then `ready` or `stops: <reasons>`;
      - records the verdict;
      - exits 0 only on `ready`.
41. `add: Harness/Sources/LisaVerifyKit/VerifyXcresultSummary.swift`: revision 4's judge of a result bundle.
    - **The Mac:** the device must be a physical Mac (platform macOS, not a Simulator). No device digest is compared. Its binding is the `lisa-proof-app-build` attachment.
42. `add: Harness/Sources/lisa-verify/ReadXcresultCommand.swift`: `read-xcresult <run-id> <case> --xcresult <path>`. On the Mac it runs `xcresulttool`'s `get test-results summary` and `tests`, and `export attachments` into a new folder (A-7). It exits non-zero unless the result is accepted.
43. `add: Harness/Sources/LisaVerifyKit/X1RunSetup.swift`: the X1 run checks, a pure function. It takes HEAD, `LISA_VERIFY_COMMIT`, the porcelain status, `project.yml` and the signing xcconfigs.
44. `change: Harness/Sources/lisa-verify/HarnessInfo.swift`: `lisa-verify 2 (R2 M1, D-78, D-79)`, and `headCommit()`.
45. `change: Harness/Sources/lisa-verify/RunCommand.swift`: `run --mode device --session X1 [--dry-run]`.
    - **It runs `X1RunSetup`,** then either refuses with the reason, or records the run and writes the local xcconfig.
    - **`--dry-run`** prints the same decision and writes nothing: no run and no xcconfig.
46. `change: Harness/Sources/lisa-verify/LisaVerifyCommand.swift`: registers `attach-build` and `read-xcresult`.
47. `add: Harness/Sources/LisaVerifyKit/VerifyX1Credit.swift`: §12's rules:
    - qualified builds;
    - E-2;
    - smoke rows;
    - crediting;
    - N-1, with the session binding;
    - E-1;
    - the assumption outcomes of §13.
48. `change: Harness/Sources/LisaVerifyKit/VerifyReport.swift`: X1 owner cases use `VerifyX1Credit`. Every other case keeps `combinedStatus` unchanged.
49. `change: Harness/Sources/lisa-verify/ReportCommand.swift`: passes the evidence and the pair sessions.
50. `change: Harness/Sources/LisaVerifyKit/VerifyRedactor.swift`: home and account paths, UDIDs and UUIDs, 40-hexadecimal strings other than the run's commit, signing identities, and the run's sensitive register.
51. `add: Harness/Sources/LisaVerifyKit/VerifyX1Return.swift`: builds §11's `x1` section, every named field from `VerifyX1Credit`'s results, scoped to one device or to the run.
52. `change: Harness/Sources/LisaVerifyKit/VerifyRedactedExport.swift`: export version 2, carrying `x1`.
53. `change: Harness/Sources/lisa-verify/ExportCommand.swift`
    - **`--device <mac|iphone|ipad>`** scopes the export to one device.
    - **For an X1 run,** it reads `git rev-parse HEAD` and `git status --porcelain` in the run's checkout, for `x1.checkout`.
54. `change: Harness/Sources/LisaVerifyCases/X1Catalogue.swift`
    - **E-2:** §9.2's sequence, its evidence, and the outcome "a qualified build".
    - **The nearby steps:** one `pair-session --design` per pass, and the fields to enter, including the case ID, design and harness role.

### C1. Code checks

55. §8's C1, after every edit of B and before any of B's commits.

### D. Documents (after B's commits)

56. `change: Harness/docs/SETUP-APPLE.md`: §9's sheet, with the Xcode window first.
57. `change: Harness/docs/RESULTS.md`: the new fields, `apple-evidence.jsonl`, §11's return schema and §12's rules.
58. `change: Harness/docs/PAIRED-SESSIONS.md`: a nonce per design pass, roles and platforms, and the session binding.
59. `change: Harness/README.md`: the command table (§14).
60. `change: Harness/config/owner-verify.example.json5`: the UDID hint (A-12).
61. `change: Harness/docs/CASES.md`: regenerated.

### C2. Document checks

62. §8's C2, after every edit of D and before any of D's commits.

### E. Records (after D's commits)

63. `record: docs/DECISIONS.md`: D-77.
64. `record: docs/DECISIONS.md`: D-78.
65. `record: docs/DECISIONS.md`: D-79.
66. `record: docs/VERIFICATION-SCENARIOS.md`: **M1-8d X1 attempt 3: the fix and its Linux checks**. It records every check with its label and result, and the open assumptions.
67. `record: docs/REQUIREMENTS-MATRIX.md`: the X1 row (line 133).
68. `record: R2-CHECKPOINT.md`: §6, §10 and §11.

### C3, C4 and F

69. §8's C3, after every edit of E and before any of E's commits.
70. §8's C4, after the last commit.
71. **The request for attempt 3,** naming the head commit, with §9 and §11.

## 8. Checks

### The stated environment

The gate runs in this sandbox:
- **Platform:** Debian 13, x86_64.
- **Swift:** 6.4.2 (primary) and 6.4.3, at `/opt/swift/…`.
- **Tools:** Python 3.14, git, `sha256sum` and `shasum`. `/proc/sys/kernel/random/uuid` is present.
- **Builds:** the existing scratch paths `.build/r2-run` and `.build/r2-run-6.4.3`.
- **Absent:** `uuidgen`, Xcode, a YAML parser, Ruby and XcodeGen. None is installed.

Each check names what it needs, and needs nothing else. While C1 runs, B's edits are uncommitted and the tree is dirty. A check that needs a clean tree runs in C4.

### C0. Before step 1's commit

- **[Linux-run] The entry against §2:** M1-8c, row by row.
- **[Linux-run] Privacy:** a grep of its diff.
- **[Linux-run] Its SHA-256.**

### CH. Before any edit of B (step 2)

- **[Linux-run] HEAD's binary:** HEAD's `lisa-verify` is kept, with its SHA-256.

### C1. After B's edits, before B's commits

1. **[Linux-stand-in] The `Handoff.md` §7.3 type-check,** over every `Apps/Proof` file, now 77 (69 plus the 8 new files of steps 3, 4 and 6–11).
   - **The stand-ins:** the SwiftUI stand-in gains `accessibilityIdentifier(_:)`, `Section(content:header:)` and `disabled(_:)`.
   - **Expected:** 0 errors and 0 warnings in the ios and macos passes, on both toolchains. The baseline gives exactly attempt 1's error, at 130:17.
   - **What is type-checked only:** `ProofEvidenceEntry`'s conformance to `ProofEvidenceItem`, and the aggregators' assembly of records.
2. **[Linux-stand-in] The UI test file,** as in revision 4: its own module, two variants of the XCTest stand-in, and two passes.
3. **[Linux-run] The app's decisive code, executed.** It is a temporary package, `x1/app-portable-v1/`. Its target is byte-identical copies, checked by SHA-256, of these files:
   - `ProofDesign.swift`, `ProofStatus.swift` and `ProofCellCheck.swift`;
   - `ProofEvidenceOrigin.swift` and `ProofEvidenceItem.swift`;
   - `ProofCellEvaluation.swift` and `ProofFetchEvaluation.swift`;
   - `ProofBundleFingerprint.swift`.

   It builds against the root package's `LisaCrypto` product, with a test-only item type. It needs Swift 6.4.2 and nothing else.
   - **The origin (F2, F7):**
     - **O1, a build change between measurement and Finish:** excluded; the check shows "not yet observed".
     - **O2, a nonce change between measurement and Finish:** excluded.
     - **O3, device-level entries:** counted across cells and nonces, in the same run and on the same build.
     - **O4, no origin:** ignored, and counted.
     - **O6, a delayed entry:** an entry whose origin was fixed under nonce N1, and which arrives after the context changed to N2, isn't counted by N2's Finish. It is counted by reason, "other nonce" (§10.2).
     - **O7, a run change during a fetch:** the run-R entry isn't counted by run R2's Finish.
   - **The decisive statuses:** an evaluation that marks a required check PASS from another origin's entry gives O1, O2 or O6 a wrong result.
   - **The session data (F3):** `ProofCellEvaluation` returns the codes, peers and timed code that N7 needs.
   - **The fingerprint:**
     - **F1, the macOS layout:** covered.
     - **F2, the iOS layout:** covered.
     - **F3, the debug dylib:** one changed byte changes the fingerprint, and an asset doesn't.
     - **F4, the cross-check:** the harness's copy agrees with the app's.
4. **[Linux-run] The build-identity script,** as an adapted copy. `/usr/bin/uuidgen` is mapped to reading `/proc/sys/kernel/random/uuid`, since `uuidgen` isn't installed. `shasum` is the system's.
   - **Expected:** the plist's keys and the line's form. Empty `TARGET_DEVICE_*` values give empty `model` and `device-sha256`, as My Mac may (A-2).
5. **[Linux-run] The harness regression tests,** a swift-testing package, `x1/harness-v1/`, using byte-identical copies of `Harness/Sources/LisaVerifyKit/*.swift` against `LisaCrypto` and `LisaSQLite`.
   - **E-2 (I-7, I-25):**
     - **R1:** a manual PASS alone stays "waiting".
     - **R2:** one qualified build gives PASS.
     - **R3:** each mismatch is named.
     - **R4:** a compile or link failure, or a FAIL self-check, gives FAIL.
     - **R5:** a later, incomplete build doesn't revoke a qualified build's PASS, and is listed.
     - **R6:** the fixture cases are unchanged.
     - **R7:** a later preflight `stops`, or a rejected log, leaves that build unqualified without failing E-2.
   - **Binding the build (I-14, I-22):**
     - **B1, a swapped iPhone and iPad log:** rejected.
     - **B2, a stale Xcode-window log with a newer product:** `stops`.
     - **B3, a changed payload at the same commit:** "evidence mismatch".
     - **B4, attempt 2's three exports:** rejected.
     - **B5, the representative window fixture:** accepted, and its variants rejected.
     - **B6, the xcodebuild fixture:** accepted, and its variants rejected.
     - **B7, `.xctestrun` fixtures:** as in revision 4.
     - **B8, the Mac:** an identity line with empty `model` and `device-sha256` is accepted for `-01`. One naming an iPhone model, or an `iphoneos` triple, is rejected for `-01`.
   - **Qualification after a rebuild (F4):**
     - **Q1, the trace of §10.4:** records finished on a qualified build stay credited after a rebuild. Records finished on an unqualified build wait, and count once that build qualifies.
     - **Q2:** a build log offered without a test-run file from the same action is refused, with the reason "no test-run file", which is the Product › Run case.
     - **Q3:** a build that never qualifies leaves its records "not credited: build not qualified" for good.
   - **Crediting:**
     - **O5:** a record whose nonce wasn't issued, or whose build isn't qualified, isn't credited.
   - **N-1 (I-16, I-24):**
     - **N1, Design A alone:** A is judged, and B waits.
     - **N2, one device supplying both roles:** a mismatch.
     - **N3, an unissued or superseded nonce:** a mismatch, or "superseded".
     - **N4, A passes nine cells and B fails one:** A is eligible, and B isn't.
     - **N5, the wrong platform for a role:** a mismatch.
     - **N6, missing against failed:** waiting against FAIL.
     - **N7, matching metadata with disjoint authenticated sessions** (§10.3): "evidence mismatch: no shared authenticated session". The same pair with one shared code, the timed session on both sides, and peers that name each other gives PASS.
     - **N8, a harness role other than the role:** a mismatch.
   - **E-1:**
     - **E1:** only two platforms gives "waiting".
   - **The strict preflight:**
     - **P1, a differently identified but validly signed app:** `stops`.
     - **P2, a missing device list:** `stops`.
     - **P3, an unlisted device:** `stops`.
     - **P4–P7:** as in revision 4.
     - **P8, the Mac:** `--device` is refused. "This Mac listed" yes, no or unknown never changes the verdict.
   - **The mapping:**
     - **M1:** both commands print one mapping.
   - **The commit:**
     - **K1:** run setup's refusals.
     - **K2:** a well-formed but wrong SHA, at five places.
     - **K3:** a dry run gives the accepted decision, and writes nothing.
   - **The smoke reader:**
     - **S1–S3:** as in revision 4.
     - **S4, the Mac:** accepted with no device digest. Rejected if the app-build attachment names a build other than a qualified Mac build.
   - **Redaction:**
     - **X1, failure paths:** a short home path, a 25-character UDID, a device name, the team ID, a signing identity and a bundle ID never appear in the export.
     - **X2, a successful run:** none of them appears.
     - **X3, the canaries:** never appear.
     - **X4, the return (F8):** a complete synthetic X1 run's run return and each device's return contain every field §11.2 names, each holding the expected value.
   - **The traces (§10), executed:**
     - **T1:** the Mac path reaches the verdicts and fields of §10.1.
     - **T2:** the delayed observation reaches those of §10.2.
     - **T3:** the disjoint sessions reach those of §10.3.
     - **T4:** the rebuild after partial success reaches those of §10.4.
6. **[Linux-run] The CLI entry points,** using the built `lisa-verify`, with homes in the run directory:
   - **The builds and suites:**
     - the debug build with tests into `.build/r2-run`: 0 warnings, 0 errors;
     - the R1 suite: 376 tests in 66 suites;
     - `run --mode fixture`: 9 of 9 PASS (S-24).
   - **Against HEAD's binary (CH):**
     - **bare `preflight apple`** and **`preflight apple --app <synthetic bundle>`** without the seam: byte-identical output and exit status;
     - **`quickstart`:** identical, apart from the harness-version line;
     - **`ApplePreflight.refusals`:** `git diff` shows no change.
   - **Through the seam:**
     - the generic `--app` and push paths print the lines of HEAD's `report(_:)` format strings, filled with the recorded values, and exit 0 after `stops:`, as HEAD's code does;
     - the strict path gives P1, P2, P3 and P8 through `preflight apple --run --case [--device]`;
     - a device run refuses a verdict made through the seam.
   - **Run creation, against this dirty tree:**
     - `run --mode device --session X1` refuses, naming the dirty tree;
     - with a conflicting `LISA_VERIFY_COMMIT`, it refuses, naming the override.

     The accepted path through the CLI runs in C4.
   - **The other commands:**
     - `pair-session --design`;
     - `attach-build` on B5's, B6's and B8's fixtures;
     - `read-xcresult` through the seam on S1–S4;
     - `report`, and `export --redacted [--device]`, on T1–T4's runs.
7. **[Linux-run] The file checks:** the plan, project and ignore checks, as in revision 4. The project check also requires the script's declared output and `basedOnDependencyAnalysis: false`.
8. **[Linux-run] Negative controls.** Each mutated copy must fail its check. Each control mutates code that its catching check executes:
   - **§7.3's six,** in the ios pass;
   - **misspelled identifiers,** in `ResultsView.swift` and in the test;
   - **`tap()` on the macOS path;**
   - **the press restored to `firstMatch`;**
   - **`ProofCellEvaluation` without its origin filter:** O1, O2 and O6 must catch it;
   - **`ProofFetchEvaluation` without its origin filter:** O7 must catch it;
   - **`nearbyRecord` computing a status instead of calling the evaluation:** C1.8a must catch it. That source check runs on the real file: `nearbyRecord`'s body calls `ProofCellEvaluation` and contains no `.pass` or `.fail` literal;
   - **a fingerprint over the main executable only:** F3 and B3 must catch it;
   - **the strict preflight accepting a missing device list:** P2 must catch it;
   - **the redactor without the UDID rule:** X1 must catch it;
   - **`VerifyX1Credit` without the session binding:** N7 must catch it;
   - **qualification without the self-check:** R2's companion case and Q1 must catch it;
   - **a return builder dropping `x1.checkout.cleanAtExport`:** X4 must catch it.

   A control whose mutation didn't apply is void.
9. **[Linux-run] `swift format lint`** on every changed Swift file.
10. **[Linux-run] The SHA-256 of every checked file** is recorded.

### C2. After D's edits, before D's commits

1. **[Linux-run] `CASES.md`:** `cases --markdown`, from B's committed code, equals the edited `CASES.md`.
2. **[Linux-run] The sheet:**
   - **the logged commands:** every one sets `set -o pipefail` and keeps `$?`;
   - **the folders:** every one is created by a plain `mkdir`, which fails if it exists;
   - **no Product › Run** in the X1 steps;
   - **the commands:** every one in the sheet appears in §14's inventory, with its options.

   Its control is a copy with one guard removed.
3. **[Linux-run] Privacy:** a grep of D's diffs.
4. **[Linux-run] SHA-256** of every checked document.

### C3. After E's edits, before E's commits

- **[Linux-run] M1-8d:** every result it states is traced to its log.
- **[Linux-run] The numbers:** decision numbers are free.
- **[Linux-run] Privacy:** a grep of E's diffs.
- **[Linux-run] SHA-256** of every checked record.

### C4. After the last commit

- **[Linux-run] The comparison:** every committed file equals its checked SHA-256.
- **[Linux-run] The state:** the tree is clean, and `plans/R2.md` is unchanged.
- **[Linux-run] The accepted path,** now that the tree is clean: `run --mode device --session X1 --dry-run` gives "accepted (dry run)", with the run's commit as HEAD and source `head`, and writes nothing. That is checked by comparing `git status --porcelain` and the harness home before and after.

## 9. Attempt 3: the owner's sheet (`Harness/docs/SETUP-APPLE.md`)

All of it happens on the Mac, from one checkout and one run per try. A new try, for a corrected plan, a new commit or any retry that needs a build, gets a new number, worktree, folders and run. Earlier tries stay untouched.

### 9.0 Once

- **On the iPhone and iPad:** Developer Mode; Settings › Developer › Enable UI Automation; paired and trusted.
- **Each UDID:** from Window › Devices and Simulators ("Identifier"), or from `xcodebuild -showdestinations -scheme LisaProof` (`id:`) (A-12).
- **Don't use Product › Run for X1.** It builds outside the qualified path. To rebuild, make a new Build For Testing into a new folder (§9.2).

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
```

- **Don't set `LISA_VERIFY_COMMIT`.**
- **Don't open the test plans in Xcode's editor.**
- **Signing:** the team comes from the tracked `Signing.xcconfig`. A `Signing.local.xcconfig`, if you use one, must be copied into the worktree.

### 9.2 Each destination: My Mac, then the iPhone, then the iPad

| Device | `D` | `CASE` | `PLAN` | `DEST` | The product, under `$TRY/$D/dd/Build/Products/` |
|---|---|---|---|---|---|
| My Mac | `mac` | `OV-APPLE-X1-01` | `X1-macOS` | `platform=macOS` | `Debug/LisaProof.app` |
| iPhone | `iphone` | `OV-APPLE-X1-02` | `X1-iOS` | `platform=iOS,id=<iPhone UDID>` | `Debug-iphoneos/LisaProof.app` |
| iPad | `ipad` | `OV-APPLE-X1-03` | `X1-iOS` | `platform=iOS,id=<iPad UDID>` | `Debug-iphoneos/LisaProof.app` |

Finish each destination before the next. The destination is finished when the report shows its E-2 row as PASS (a qualified build) and its smoke row as PASS.

**In Xcode's window (preferred).** In the Terminal, set `D=… CASE=… PLAN=… UDID=…` (no `UDID` for the Mac), then run `mkdir "$TRY/$D"`, which fails if that folder exists.
1. **DerivedData:** File › Project Settings… › Derived Data: Custom Location, set to `$TRY/$D/dd`, which doesn't exist yet.
2. **Scheme and destination:**
   - scheme LisaProof;
   - the physical destination ("My Mac", or the iPhone or iPad by name, never a Simulator);
   - Product › Test Plan › `$PLAN`.
3. **The build:** Product › Build For › Testing. The window's status is informational.
4. **The build log:**
   - Report navigator › that build;
   - the filter set to All and All Messages;
   - export it as in attempt 2, to `$TRY/$D/build.txt`.
5. **Attach:** `swift run lisa-verify attach-build $RUN $CASE --log "$TRY/$D/build.txt" --xctestrun "$TRY/$D"/dd/Build/Products/LisaProof_${PLAN}_*.xctestrun --device $UDID`, with no `--device` for the Mac. It must print "accepted" and exit 0. That establishes the build's success.
6. **Preflight:** `swift run lisa-verify preflight apple --app "$TRY/$D/dd/Build/Products/<product>" --run $RUN --case $CASE --device $UDID 2>&1 | tee "$TRY/$D/preflight.txt"`, with no `--device` for the Mac. It must print `ready` and exit 0.
7. **The smoke tests:** Product › Perform Action › Test Without Building.
8. **The result bundle:** run `swift run lisa-verify read-xcresult $RUN $CASE --xcresult "$TRY/$D"/dd/Logs/Test/*.xcresult`. There is one bundle, since the folder is fresh. It must print "accepted" and exit 0. That establishes the tests' success.
9. **The installed bundle:**
   - **iPhone and iPad:** the test run installed the tested product. Launch Lisa Proof from the home screen.
   - **The Mac:** quit any Lisa Proof, then open `$TRY/mac/dd/Build/Products/Debug/LisaProof.app` in Finder.

   In both cases, "This build" (Results tab) must show the commit, build-action and fingerprint prefixes that the preflight printed. If it doesn't, install the product from step 6:
   - iPhone or iPad: Window › Devices and Simulators › Installed Apps › +, or `xcrun devicectl device install app --device $UDID <the .app>`;
   - Mac: open it in Finder, as above.
10. **The self-check:**
    - enter `$RUN`;
    - press "Run the portable-module check and write its record", and the outcome must read "PASS, record written to `$RUN`";
    - use "Export results.jsonl", then run `swift run lisa-verify import-diagnostics $RUN <file>`.
11. **Before the next destination:** run `swift run lisa-verify report $RUN > "$TRY/$D/report.txt"`. The E-2 row and the smoke row must both be PASS. If not, the cause names the part (§12).

**A rebuild,** of any destination at any time: set `D=$D-2` (then `-3`), and repeat steps 1–10 into the new folder. §10.4 traces what counts meanwhile.

**On the command line (equivalent),** for example the iPhone:

```sh
set -o pipefail
D=iphone CASE=OV-APPLE-X1-02 PLAN=X1-iOS DEST='platform=iOS,id=<iPhone UDID>' UDID=<iPhone UDID>
OUT="$TRY/$D"; mkdir "$OUT"                          # fails if it exists: use D=$D-2 for a rebuild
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

Then steps 9–11. For the Mac, leave out `UDID` and `--device`.

### 9.3 N-1 and E-1, in the same run, after all three destinations pass

- **Each cell and design:**
  1. Run `swift run lisa-verify pair-session <cell> --devices <pair> --condition <condition> --design A --run $RUN`. It prints, for each device: the case ID, role, pair, condition, nonce, design and harness role.
  2. On both devices, in the Results tab, enter the run ID, **case ID**, role, pair, condition and nonce.
  3. In the Nearby tab, choose the **design** and set the **harness role** to the printed role.
  4. Measure:
     - press Start (foreground only), and the context then locks;
     - follow the guide (`lisa-verify guide <cell>`);
     - change "Next reconnection trigger" as it says;
     - press Stop before changing anything locked.
  5. Press "Finish cell: write the result record" on both devices, then export and import both devices' files.
  6. Repeat with `--design B`, which issues a new nonce.
- **A retry of a cell's design:** a new `pair-session` for it, which supersedes the earlier nonce. Then enter the new nonce on both devices, and redo every cell-level check. Device-level permission checks carry over on the same build.
- **E-1:** on each of the three devices, each `FETCH` case's subcases (Run …), then "Finish case: write the result record", then export and import.

### 9.4 If a plan's target needs re-adding

1. **Stop.** No run from a repaired plan counts.
2. Re-add the target in Xcode's plan editor.
3. Share `git diff -- Apps/OwnerVerification/TestPlans/`, which holds only target identifiers.
4. Run `xcodegen generate` again and confirm that the target's identifier hasn't changed.
5. Claude commits the corrected plan and names the new commit.
6. Start a new try (§9.1).

### 9.5 At the end of a try

```sh
swift run lisa-verify report $RUN > "$TRY/summary.txt"
for d in mac iphone ipad; do swift run lisa-verify export $RUN --redacted "$TRY/return-$d.json" --device $d; done
swift run lisa-verify export $RUN --redacted "$TRY/return-run.json"
```

`export` refuses an existing file. It reads HEAD and the porcelain status of the run's checkout for `x1.checkout`, so the final checkout state needs no separate file.

## 10. Worked examples, traced to the reviewer's verdict

The values are synthetic: run `run-20261202T101500Z-k4m7qa`, commit `C` (40 hexadecimal characters, shown as `3f2a9c…e71b`). Each step that only a real Apple run can confirm is marked with its assumption (§13). T1–T4 (C1.5) execute these traces on synthetic evidence.

### 10.1 One valid Mac path: Build For Testing to smoke PASS (F1)

| # | Owner action | What the harness shows or records |
|---|---|---|
| 1 | §9.1 | Run `R` created: commit `C`, source `head`, a clean tree. `ProofCommit.local.xcconfig` written |
| 2 | `mkdir "$TRY/mac"`; DerivedData set to `$TRY/mac/dd`; scheme LisaProof, My Mac, test plan X1-macOS | — |
| 3 | Product › Build For › Testing | The script prints `LISA_PROOF_BUILD_IDENTITY action=6f1c2d4e-… commit=C platform=macosx sdk=macosx27.2 model= device-sha256=`. `model` and `device-sha256` may be empty, or filled [Mac, open: A-2] |
| 4 | Export the log: All, All Messages | `build.txt`: line 2 "Showing All Messages"; LisaProof `SwiftCompile` tasks; `-target arm64-apple-macos15.0`; `CodeSign …/Debug/LisaProof.app`; last line "Build succeeded …" [Mac, open: A-3] |
| 5 | `attach-build R OV-APPLE-X1-01 --log … --xctestrun …/LisaProof_X1-macOS_*.xctestrun` | "accepted": the window format, the LisaProof compile count, the macOS triple, the identity's action, commit and platform. The Mac's empty model is accepted. `.xctestrun`: X1-macOS, `LisaOwnerUITests-macOS`, `LisaProof.app` [Mac, open: A-6, A-8]. The listed plans are recorded. Exit 0 |
| 6 | `preflight apple --app …/Debug/LisaProof.app --run R --case OV-APPLE-X1-01` | "scheme LisaProof, test plan X1-macOS, destination 'platform=macOS'"; checks 1–8 ok; check 9 not applicable; "this Mac listed: yes, no or unknown" [Mac, open: A-13]; commit `C`, action `6f1c2d4e`, fingerprint `9b0e…`; `ready`; exit 0 |
| 7 | Product › Perform Action › Test Without Building | One bundle in `$TRY/mac/dd/Logs/Test/` |
| 8 | `read-xcresult R OV-APPLE-X1-01 --xcresult …` | X1-macOS; `LisaOwnerUITests-macOS`; a physical Mac; `testProofLaunchesWithBannerAreasAndRunContext` and `testPlanExpandsLisaProofSettings` both passed; 0 system failures; `lisa-proof-commit` = `C`; expansion `LisaProof`; app build `C[:12] 6f1c2d4e 9b0e…` [Mac, open: A-7, A-9–A-11]; "accepted" |
| 9 | Quit Lisa Proof; open `$TRY/mac/dd/Build/Products/Debug/LisaProof.app` | "This build" shows `3f2a9c…`, `6f1c2d4e` and `9b0e…`, the preflight's [Mac, open: A-1] |
| 10 | Enter `R`; press the E-2 button; "Export results.jsonl"; `import-diagnostics R <file>` | "PASS, record written to R". The record carries platform macOS, SDK `macosx27.2`, commit `C`, action `6f1c2d4e` and fingerprint `9b0e…`. "Results added: 1" |
| 11 | `report R` | `OV-APPLE-X1-01: PASS — qualified build 6f1c2d4e (build accepted · preflight ready · self-check PASS)`; `smoke mac: PASS (X1-macOS, LisaOwnerUITests-macOS, 2 of 2 passed)` |

**The reviewer sees,** in `return-mac.json`:
- `x1.devices.mac.e2.verdict = "PASS"`
- `x1.devices.mac.e2.qualifiedBuilds = ["6f1c2d4e"]`
- `x1.devices.mac.builds[0]`:
  - `.build.verdict = "accepted"`
  - `.preflight.verdict = "ready"`
  - `.selfCheck.status = "PASS"`
  - `.selfCheck.fingerprintMatches = true`
- `x1.devices.mac.smoke.verdict = "PASS"`
- `x1.devices.mac.smoke.runs[0]`:
  - `.device.physical = true`
  - `.attachments.commitMatches = true`
  - `.attachments.appBuildQualified = true`

### 10.2 A delayed observation across a nonce change (F2)

**The setup:** the Mac's build `6f1c2d4e` and the iPhone's build `a7d0…` are qualified. Running `pair-session OV-NEAR-MI-01 --devices mac,iphone --condition shared-wifi --design A --run R` issues nonce `N1`. Both devices are set as printed: the Mac as sender, the iPhone as receiver.

1. **Start:** the Mac's Start fixes origin `O1` = (`R`, `OV-NEAR-MI-01`, sender, harness role sender, `mac,iphone`, shared-wifi, `N1`, A, `6f1c2d4e`, `9b0e…`). The context locks.
2. **The reconnect-after-kill step:** the iPhone is force-quit and reopened. The Mac's session report for the killed session is still pending.
3. **A mistaken retry:** the owner presses Stop, runs a second `pair-session … --design A` by mistake (nonce `N2`), and enters `N2`.
4. **The late report** arrives now. It becomes an entry with origin `O1`, written to `R`'s store under `N1`. Revision 4 would have stamped it `N2`.
5. **The second measurement:** Start fixes origin `O2` (nonce `N2`). Some checks are measured, but not reconnect-after-kill. Then Finish runs on both devices. The sender's record under `N2` counts only `O2`'s entries:
   - reconnect-after-kill: "not yet observed";
   - `ignoredEvidenceEntries`: 1, for the reason "other nonce".
6. **The harness:** `N1` is superseded by `N2` for (`MI-01`, A). The `N2` records decide.

**The reviewer sees:**
- `x1.n1.designs.A.cells["OV-NEAR-MI-01"].status = "waiting"`
- `….sender.notYetObserved = ["reconnect-after-kill"]`
- `….sender.ignoredEvidenceEntries = 1`
- `….supersededNonces = 1`

The cell is neither PASS nor FAIL. Design A's eligibility shows "waiting on MI-01".

**The run-change variant:**
1. On the iPhone, the owner changes the run ID from `R` to `R2` while a fetch subcase of `OV-APPLE-X1-FETCH-03` is in flight.
2. The fetch's entry carries origin `R`, and is written to `R`'s store.
3. In `R2`, that subcase still reads "not yet run".

The reviewer sees `x1.e1.cases["OV-APPLE-X1-FETCH-03"].platforms.iOS = "waiting"` in `R2`'s return.

### 10.3 Matching metadata, disjoint authenticated sessions (F3)

**The setup:** cell `OV-NEAR-MP-02` (Mac–iPad, no-internet), design B. The current nonce `N7` was issued for (`MP-02`, B). Both builds are qualified. Both records:
- pass every check;
- match the run, the case, the condition, `N7`, design B, the roles (Mac sender, macOS; iPad receiver, iPadOS) and the harness roles;
- come from distinct fingerprints.

**But their sessions are disjoint:**
- **The Mac's record:** `deviceID dM`, `peerDeviceIDs [dX]`, `sessionCodes [K1, K2]`, `timedSessionCode K1`.
- **The iPad's record:** `deviceID dP`, `peerDeviceIDs [dY]`, `sessionCodes [K9]`.

This happens, for example, when each device talked to a stale roster identity or to a third device.

**The rule (D-79 item 3) fails on every count:**
- the records share no session code;
- `K1` isn't among the iPad's codes;
- `dP` isn't among the Mac's peers, and `dM` isn't among the iPad's.

Revision 4 would have reported PASS.

**The reviewer sees:**
- `x1.n1.designs.B.cells["OV-NEAR-MP-02"].status = "evidence mismatch"`
- `….cause = "no shared authenticated session"`
- `….sharedSessionCodes = 0`
- `….timedSessionShared = false`
- `….peersCrossMatch = false`
- `x1.n1.designs.B.eligible = false`, while the cell isn't PASS

There is no FAIL, because nothing failed. The fix is a retry of (`MP-02`, B) with a new nonce, after the roster is checked.

### 10.4 A rebuild after partial success (F4)

**Before the rebuild:**
- **The iPhone's build `a7d0…`** is qualified. `OV-APPLE-X1-02` is PASS, and the iPhone's smoke row is PASS.
- **Already finished on `a7d0`, and credited:**
  - the receiver record of `OV-NEAR-MI-01` (A);
  - the sender record of `OV-NEAR-IP-01` (A).

**What happens:**
1. **An unqualified rebuild:** against the sheet, the iPhone's app is rebuilt and installed with Product › Run, as build `b2e5…`. The receiver record of `OV-NEAR-MI-02` (A) is then finished on `b2e5`.
2. **The report then shows:**
   - `MI-01` (A) and `IP-01` (A): unchanged and credited;
   - `MI-02` (A): "waiting: the receiver's record isn't credited: build b2e5 isn't qualified";
   - `OV-APPLE-X1-02`: still PASS (`a7d0` is qualified), and its history lists "build b2e5: no build record";
   - the iPhone's smoke row: still PASS, bound to `a7d0`.
3. **`b2e5` can't qualify.** Its Run log has no test-run file, so `attach-build` refuses it with "no test-run file from the same build" (Q2). Its records stay uncredited for good (Q3).
4. **The way back (§9.2's rebuild):** `D=iphone-2`, a fresh Build For Testing into `$TRY/iphone-2/dd` as build `c91f…`.
   - Its log is accepted, its preflight is `ready`, and its smoke run is PASS, bound to `c91f`.
   - The installed app shows `c91f`. Its self-check is PASS, so `c91f` is qualified.
   - `MI-02` (A) is measured again on `c91f`.
5. **The report now shows:**
   - `MI-02` (A): PASS, provided the Mac's side and the session binding hold;
   - `OV-APPLE-X1-02`: PASS, qualified builds `a7d0` and `c91f`;
   - the iPhone's smoke row: PASS, with two runs.

**The reviewer sees:**
- `x1.devices.iphone.e2.qualifiedBuilds = ["a7d0…", "c91f…"]`
- `x1.devices.iphone.uncreditedRecords = [{"case": "OV-NEAR-MI-02", "reason": "build b2e5 not qualified"}]`
- `x1.n1.designs.A.cells["OV-NEAR-MI-02"].receiver.credited = true` (build `c91f`)
- `x1.n1.designs.A.cells["OV-NEAR-MI-02"].status = "PASS"`

**If `c91f`'s build had failed to compile** instead, `OV-APPLE-X1-02` would be FAIL, with both builds listed (R4). A new try would keep both tries' evidence.

## 11. The redacted return: named fields

### 11.1 What is returned, and what stays on the Mac

- **Returned:** `return-mac.json`, `return-iphone.json`, `return-ipad.json` (each scoped to one device) and `return-run.json`, all from `export --redacted`, version 2.
- **Stays on the Mac:**
  - the build logs and `.xctestrun` files;
  - the preflight text;
  - the result bundles, with their screenshots, hierarchies and attachments;
  - the app's `evidence.jsonl` traces;
  - the run store, including `local-sensitive.json`.
- **On a failure,** Claude names the diagnostic it needs, and the owner chooses whether to share it.

### 11.2 The `x1` section

Version 2 keeps every version-1 field (`run`, `mode`, `commit`, `harnessVersion`, `results`, `actions`), and adds the following. `<d>` is `mac`, `iphone` or `ipad`. A device-scoped return holds only its own `devices.<d>`, its own roles in `n1` and its own platform in `e1`.

| Field | Meaning |
|---|---|
| `x1.scope` | `run`, or `device:<d>` |
| `x1.checkout.commitSource` | `head` |
| `x1.checkout.cleanAtRunCreation` | Always true for an accepted run |
| `x1.checkout.headAtExport` | HEAD of the run's checkout when exported |
| `x1.checkout.cleanAtExport` | `git status --porcelain` was empty at export |
| `x1.checkout.testPlansChangedAtExport` | Any change under `Apps/OwnerVerification/TestPlans/` at export |
| `x1.xcode.version` | `xcodebuild -version`, from the latest preflight |
| `x1.testPlans.listed` | The plans `-showTestPlans` listed, from the latest `attach-build` |
| `x1.devices.<d>.case` | The device's E-2 case |
| `x1.devices.<d>.builds[]` | Each build: `buildAction` (prefix), `fingerprint` (prefix), `qualified`, and the parts below |
| `….build` | `verdict`, `format`, `exitStatus`, `finalStatus`, `lisaProofCompileTasks`, `platform`, `sdk`, `triple`, `modelFamily`, `deviceDigestMatches` (iPhone and iPad), `commitMatches`, `logDigest`, `reasons` |
| `….xctestrun` | `verdict`, `plan`, `runner`, `uiTargetApp`, `expansionTarget`, `commitMatches` or `expandedAtRunTime`, `reasons` |
| `….preflight` | `verdict`, `checks[]` (`id`, `ok`, `reason`), `bundleIDMatches`, `teamMatches`, `profileKind`, `profileExpiry`, `deviceListedExplicitly` (iPhone and iPad), `thisMacListed` (Mac), `commitMatches`, `buildActionMatches`, `reasons` |
| `….selfCheck` | `status`, `platform`, `sdk`, `modelFamily`, `osVersion`, `commitMatches`, `buildActionMatches`, `fingerprintMatches`, `checks[]` |
| `x1.devices.<d>.uncreditedRecords[]` | `case`, `reason` |
| `x1.devices.<d>.e2` | `verdict`, `cause`, `qualifiedBuilds` |
| `x1.devices.<d>.smoke` | `verdict`, and `runs[]`, each with `plan`, `runner`, `device` (`platform`, `modelFamily`, `physical`, `digestMatches` for the iPhone and iPad), `tests[]` (`name`, `result`), `systemFailures`, `attachments` (`commitMatches`, `expansionTarget`, `appBuild`, `appBuildQualified`) and `failureMessages` (redacted) |
| `x1.n1.designs.<A or B>.eligible` | True only when all nine cells are PASS |
| `x1.n1.designs.<A or B>.cells.<cell>` | `status`, `cause`, `currentNonceIssued`, `supersededNonces`, `sharedSessionCodes`, `timedSessionShared`, `peersCrossMatch`, and `sender` and `receiver`, each with `credited`, `creditReason`, `platform`, `roleMatches`, `harnessRoleMatches`, `conditionMatches`, `buildQualified`, `status`, `notYetObserved` and `ignoredEvidenceEntries` |
| `x1.e1.cases.<case>` | `status`, `cause`, and `platforms` (`macOS`, `iOS`, `iPadOS`): `PASS`, `FAIL`, `waiting` or `not credited` |
| `x1.assumptions.<A-n>` | `status` (`held`, `not held` or `not reached`) and `evidence` (the field that shows it) |

### 11.3 Every sign-off fact (§18.2) and its field

| Sign-off fact | Field |
|---|---|
| The run's commit is the requested one, from HEAD | `commit`; `x1.checkout.commitSource` |
| The tree was clean at creation and at the end | `x1.checkout.cleanAtRunCreation`; `x1.checkout.cleanAtExport`; `x1.checkout.headAtExport` equals `commit` |
| The plans were listed and resolved without repair | `x1.testPlans.listed`; `x1.devices.<d>.builds[].xctestrun.{verdict, plan, runner, uiTargetApp}`; `x1.checkout.testPlansChangedAtExport` false |
| E-2 for each device | `x1.devices.<d>.e2.verdict` and `.qualifiedBuilds`, with that build's `build`, `preflight` and `selfCheck` fields |
| The smoke tests on each physical device | `x1.devices.<d>.smoke.verdict`, and in `runs[]`: `device.physical`, `device.platform`, `tests[]`, `systemFailures`, `attachments.commitMatches`, `attachments.expansionTarget` and `attachments.appBuildQualified` |
| N-1 for each design | `x1.n1.designs.<A or B>.eligible` and `.cells.<cell>.status` and `.cause` |
| E-1 on all three platforms | `x1.e1.cases.<case>.platforms` |
| The Xcode version and the OS versions | `x1.xcode.version`; `x1.devices.<d>.builds[].selfCheck.osVersion` |
| Each assumption's outcome | `x1.assumptions.<A-n>` |

X4 (C1.5) fails if any of these fields is missing from a complete synthetic run's returns.

## 12. Report rules

### 12.1 Builds and E-2

- **A qualified build:** D-78 item 3.
- **E-2's status for a case** is the first of these that applies:
  1. **FAIL:** a build of the case failed to compile or link, or a self-check of the case was FAIL. These are observed failures.
  2. **PASS:** at least one build of the case is qualified.
  3. **Evidence mismatch:** a build has a mismatched part, and none is qualified.
  4. **Waiting.**
- **A preflight `stops`,** or a rejected log, leaves that build unqualified, with its reason. It isn't an E-2 failure.
- **Every build** is listed with its parts.
- **A manual observation** is listed as "manual (not counted)".

### 12.2 Smoke

- **The row covers** the device's smoke records bound, by their app-build attachment, to a qualified build of that device.
- **Its status:** FAIL if any of them failed; PASS if at least one exists and none failed; otherwise evidence mismatch or waiting.
- **A failure** stays visible. Its recourse is a new try.

### 12.3 Crediting

**An N-1 or E-1 record is credited** when all of these hold:
- its build is a qualified build of its platform;
- its commit is the run's;
- for N-1, its nonce was issued for its cell and design.

**Records on a build that qualifies later** are credited from then on. An uncredited record shows as "not credited: <reason>".

### 12.4 N-1

- **The grid:** for each design, nine cells.
- **A cell is PASS** for a design when both roles have credited, matching PASS records, by D-79 item 3, including the shared authenticated session.
- **Otherwise the cell is, in this order:**
  1. **FAIL:** a credited, matching record failed.
  2. **Evidence mismatch:** records exist but don't match, including disjoint sessions.
  3. **Waiting:** a role is missing, or its checks weren't all observed.
- **Superseded nonces** are listed.
- **Eligibility:** a design is eligible when all nine of its cells are PASS, whatever the other design shows.
- **The selection** comes only from a pass, and is recorded by Claude (`Handoff.md` §8).

### 12.5 E-1 and every other case

- **E-1** is PASS only with credited PASS records from macOS, iOS and iPadOS. Otherwise it is FAIL (a credited failure) or "waiting: no record from <platform>".
- **Every other case** is reported as today.

## 13. Open judgments that need a real Apple run

| # | Judgment | Confirmed in attempt 3 by | If it doesn't hold |
|---|---|---|---|
| A-1 | A development install copies the fingerprinted files unchanged | `selfCheck.fingerprintMatches` | Evidence mismatch; the binding is revisited, not bypassed |
| A-2 | `TARGET_DEVICE_IDENTIFIER` and `TARGET_DEVICE_MODEL` are set for a connected iPhone or iPad, from the window and from `xcodebuild`. For My Mac they may be empty | `build.modelFamily` and `build.deviceDigestMatches` | iOS logs are rejected. The command-line invocation's destination binds instead, and the window path waits |
| A-3 | An All Messages export: line 2 reads "Showing All Messages", the script's output is included, and the last line reads "Build succeeded …" | `build.verdict` for a window export | The judge is corrected from a shared export |
| A-4 | Script sandboxing allows the identity script | The identity file exists in the product | The build fails visibly |
| A-5 | xcodebuild prints `Command line invocation:` | B6's check holds on real output | That check is skipped, with a note |
| A-6 | The plans' `$(…)` values expand | `xctestrun.expansionTarget`, or the second test | The second test fails and names it |
| A-7 | `xcresulttool get test-results` and `export attachments` give the shapes S1–S4 model | `smoke.verdict` is accepted | The reader is corrected from real output |
| A-8 | The `.xctestrun` keys B7 models | `xctestrun.verdict` | The judge is corrected |
| A-9 | A macOS tab's `value` and an iOS tab-bar button's `isSelected` show the selection | The smoke test's selected-tab assertion | §15 |
| A-10 | Identifiers reach the accessibility elements | The header and field assertions | §15 |
| A-11 | The iPadOS tab bar is exposed as a tab bar with buttons | The iPad's unique-control assertion | §15 |
| A-12 | `-showdestinations`' `id:` is the UDID that profiles list | `preflight.deviceListedExplicitly` | The sheet names the right identifier |
| A-13 | `system_profiler` shows this Mac's provisioning UDID, as a Mac profile lists it | `preflight.thisMacListed` | Recorded as unknown; never a condition |
| A-14 | File › Project Settings' custom DerivedData applies to the next Build For Testing and Test Without Building, and Xcode's window writes the `.xctestrun` there | `attach-build` finds the test-run file in `$TRY/$D/dd` | The command-line path is used for that destination |
| A-15 | A test run installs on the iPhone or iPad the exact product it tested | `selfCheck.fingerprintMatches`, after launching from the home screen | Install the preflighted product (§9.2 step 9) |

`x1.assumptions` reports each one as held, not held or not reached, from the field named above.

**The representative Xcode-window fixture** (B5) is revision 4's §12.2 excerpt, unchanged. It is modelled on attempt 2's real exports: line 2 for the filter, task lines with their transcripts, and the last line for the result. It adds a `PhaseScriptExecution` task with the identity line, and LisaProof's `SwiftCompile` tasks. **Still to confirm on the Mac:** A-2, A-3 and A-14.

## 14. Commands and labels, checked against the source

| Command, option or label | Today | In this plan |
|---|---|---|
| `lisa-verify run --mode device --session X1` | Exists (`RunCommand.swift:13-16`) | Step 45: the X1 checks, the local xcconfig, `--dry-run` |
| `lisa-verify pair-session <case> --devices … --condition … --run …` | Exists (`PairSessionCommand.swift:14-18`) | Step 31: `--design A\|B`, and the fields to enter |
| `lisa-verify preflight apple [--app …] [--push-environment …] [--topic …] [--device …]` | Exists (`PreflightCommand.swift:15-20`) | Step 40: `--run`, `--case`; bare and generic paths as today |
| `lisa-verify attach-build …` | New | Step 37 |
| `lisa-verify read-xcresult …` | New | Step 42 |
| `lisa-verify import-diagnostics <run-id> <file>` | Exists | Unchanged |
| `lisa-verify report <run-id>` | Exists | Step 49 |
| `lisa-verify export <run-id> --redacted <file> [--canaries <file>]`, refusing an existing file | Exists (`ExportCommand.swift:11-13`) | Step 53: `--device`; version 2 |
| `lisa-verify quickstart`, `guide <case>`, `cases [--session …] [--area …] [--markdown]` | Exist | Unchanged; the guide's text comes from step 54 |
| `xcodebuild build-for-testing`, `test-without-building`, `-testPlan`, `-derivedDataPath`, `-resultBundlePath`, `-showTestPlans`, `-showdestinations` | Apple's tool | Used as Apple documents them |
| `xcrun xcresulttool get test-results summary` and `tests`, `export attachments` | Apple's tool, Xcode 16 and later | A-7 |
| `xcrun devicectl device install app --device … <app>` | Apple's tool | §9.2 step 9 |
| `git worktree add --detach`, `rev-parse`, `status --porcelain` | git | §9.1, and `export` |
| Results tab: "Run ID (run-…)", "Case ID (OV-…)", "Role", "Devices (mac,iphone …)", "Condition (shared-wifi …)", "Session nonce shown by the harness" | Exist (`ResultsView.swift:14-21`) | Locked while a measurement runs (step 18) |
| "Run the portable-module check and write its record"; "Export results.jsonl" | Exist (`ResultsView.swift`) | The outcome line is new (step 18) |
| Nearby tab: "Design", "Suites", "Fault", "Harness role", "Next reconnection trigger", "Start (foreground only)", "Stop", "Finish cell: write the result record" | Exist (`NearbyProofView.swift:14-46`) | The first four lock while running (step 19) |
| Fetch tab: "Run <subcase>"; "Finish case: write the result record" | Exist | Unchanged |
| "This build" section | New | Step 18 |

C2.2 fails if the sheet uses a command or option that isn't in this table.

## 15. Contingency, decided by the Mac's evidence (unchanged)

- **The tab was unique, hittable and clicked, but stayed unselected:** the keyboard-shortcut fix follows, with its own decision.
- **The tab was selected, but the header or the fields weren't found:** the identifiers move to where the hierarchy shows them.
- **The tab wasn't found, or wasn't unique:** the platform query follows the hierarchy (A-11).

## 16. The review of revision 4: each finding, its sections and its acceptance check

| Finding | Changed sections | Acceptance check |
|---|---|---|
| F1. A valid Mac path | §3 I-22; D-78 item 4; §7 steps 35, 37, 38, 40, 41; §9.2; §10.1; §13 A-2, A-13 | T1; B8; P8; S4 |
| F2. A delayed observation across a run or nonce change | §3 I-23; D-79 item 1; §7 steps 8, 12, 14, 17–19; §9.3; §10.2 | O6; O7; T2; C1.8's evaluation controls |
| F3. Matching metadata, disjoint sessions | §3 I-24; D-79 item 3; §7 steps 10, 13, 27, 47; §10.3; §12.4 | N7; N8; T3; C1.8's binding control |
| F4. A rebuild after partial success | §3 I-25; D-78 item 3; D-79 item 4; §9.0, §9.2; §10.4; §12.1–§12.3 | Q1–Q3; R5; R7; T4; C1.8's qualification control |
| F5. The commands against the source | §3 I-26; §7 steps 31, 45, 54; §9.3; §14 | C2.2's inventory check; C1.6 |
| F6. An executable Linux gate | §3 I-27; §7 step 2 (CH); §8 (the environment, C1.4, C1.6, C4) | C1.6 against HEAD's binary; C1.4's mapped `uuidgen`; C4's dry run on a clean tree |
| F7. A control that reaches the aggregation | §3 I-28; §7 steps 4, 5, 9–11, 15, 16; §8 C1.3, C1.8 | O1, O2, O6 and O7 against the mutated evaluations; C1.8a's source check on `nearbyRecord` |
| F8. Named fields for sign-off | §3 I-29; §7 steps 47, 51–53; §11 | X4; C1.8's return control |

Earlier reviews' findings keep their checks: I-7 to I-21 (R1–R7, B1–B7, N1–N6, P1–P7, M1, K1, K2, S1–S3, X1–X3, O1–O5 and E1).

## 17. What changed from revision 4

- **The Mac's rules, and the Mac path traced (§10.1):** no device to name; the identity line's device fields optional; the binding through the product's fresh DerivedData, the preflight, the self-check and the app-build attachment.
- **Origins fixed when a measurement starts:**
  - late entries keep the start's origin and the start's run store;
  - the identity fields lock while measuring;
  - traced in §10.2.
- **N-1's session binding:**
  - a shared session code;
  - the timed session on both sides;
  - peers naming each other;
  - the harness role agreeing with the role;
  - traced in §10.3.
- **Qualified builds:**
  - E-2 is PASS from any qualified build, and FAIL only on an observed compile, link or self-check failure;
  - credit comes only from qualified builds;
  - Product › Run is forbidden for X1;
  - traced in §10.4.
- **The command inventory (§14),** and the sheet's corrections: the case ID, the design and the harness role.
- **The Linux gate:**
  - its stated environment;
  - HEAD's binary kept before any edit;
  - refusal checks during C1, and the accepted path in C4 by `--dry-run`;
  - `uuidgen` mapped to the kernel's UUID source.
- **Executable decisive code:** `ProofCellEvaluation` and `ProofFetchEvaluation`, portable and executed, with controls that mutate them, and a source check that `nearbyRecord` calls the evaluation.
- **Export version 2,** with the named `x1` fields, and a map from every sign-off fact to its field.
- **New open judgments:** A-13 to A-15.

## 18. Criteria

### 18.1 Ready for the owner to run attempt 3

1. **The commits:** steps 1 and 3–68 are committed, one file each, in order. The tree is clean, `plans/R2.md` is unchanged, and the privacy greps are clean.
2. **Every check of CH, C1 and C2 passed,** each with its label and log:
   - **[Linux-stand-in]:** the type-checks;
   - **[Linux-run]:**
     - O1–O7, F1–F4, R1–R7, B1–B8, Q1–Q3, N1–N8, E1, P1–P8, M1, K1–K3, S1–S4, X1–X4 and T1–T4;
     - the CLI checks against HEAD's binary;
     - the file checks;
     - every negative control caught;
     - `swift format lint`;
     - the debug build, the R1 suite (376/66) and S-24 (9/9);
     - the document checks.
3. **C4:** the committed files equal the checked ones, and the accepted dry run writes nothing.
4. **The sheet and `lisa-verify guide`** give §9, and every command used appears in §14.
5. **The records are committed:** M1-8c, D-77, D-78, D-79, M1-8d, the matrix row and the checkpoint.
6. **The request** names the head commit, and asks only for §11.1's four redacted returns.
7. **The labels are stated:** nothing above shows Xcode, XCTest, SwiftUI, signing or device behaviour. A-1 to A-15 stay open.

### 18.2 X1 verified from the owner's evidence

Each fact is read from its named field (§11.3) in the returned redacted exports:
1. **The commit:** `commit` is the requested commit, from HEAD, with a clean tree at creation and at export.
2. **The plans:** `X1-macOS` and `X1-iOS` were listed, each device's `.xctestrun` was accepted with its intended runner and LisaProof as the UI target, and no test plan changed.
3. **E-2:** `x1.devices.<d>.e2.verdict` is PASS for `mac`, `iphone` and `ipad`, each with a qualified build on that physical device.
4. **The smoke tests:** `x1.devices.<d>.smoke.verdict` is PASS for all three. Each run is on a physical device, has both tests passed and no system failure, and has `attachments.commitMatches` and `appBuildQualified` true.
5. **N-1:** each design's nine cells are reported, and its `eligible` value is stated independently. The selection, or none, is recorded as `Handoff.md` §8 says.
6. **E-1:** every `FETCH` case has credited results from macOS, iOS and iPadOS, judged against the sheet's expectations.
7. **Assumptions:** `x1.assumptions` reports A-1 to A-15. Any "not held" leads to its row in §13 before X1 is called verified.
8. **The record:** Claude's record of attempt 3 (M1-8e, the matrix row and the checkpoint) is committed from the redacted returns only, with no owner details.
