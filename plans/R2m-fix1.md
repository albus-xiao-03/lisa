<!-- Revision 12. Proposed plan for the X1 attempt 2 findings. -->
# R2m-fix1: fix plan for X1 attempt 2

**Status:** Revision 12, proposed for Claude’s review and conditional acceptance as a plan. The changes apply to the fix plan only. Implementation and an Apple owner run each require the owner’s separate go-ahead.

**Baseline:** Revision 11 at `a0ac9d832f898884d9b40225e0ae5d56fec6c4f2` on `feature/distributive`. The implementation references use `1104a4f`. The intervening revisions changed the plan.

**Sources:**
- the owner's files in `OwnerTests-Results/`, which Git ignores on purpose: three Xcode build-log exports and one macOS `.xcresult`;
- Claude's review notes, `.tmp/r2/20261201-x1a2-review/README.md` (temporary, in this sandbox only);
- the repository at the commits above.

**Privacy:** this file quotes no Apple ID, team ID, device identifier, account name or file from the owner's Mac.

**Claims and labels.** These labels specify where future implementation checks must run. Revision 12 involved document and source inspection. Its Apple checks and owner attempt remain pending.
- **[Linux-run]** Execute the specified portable code in the §8 environment and record the result.
- **[Linux-stand-in]** Type-check against the described framework stand-ins. Record real SDK and runtime behavior separately.
- **[Mac, open]:** a judgment only a real Apple run can make. It stays open until the owner verifies it (§13).

**Kept open for the owner's verification:**
- real Xcode and XCUITest UI behaviour;
- the installed bundle's fingerprint;
- the actual `.xcresult` layout.
- the three exact public probe IDs through Start and Finish, per-dial TLS readiness including unavailable exporter, and Design B trial-key separation, rejection and scoped cleanup on Apple hardware.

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
4. **Raw evidence stays on the owner's Mac.** The owner returns redacted exports only. Any further diagnostic is shared at the owner's discretion (plan §10.8, L3589–L3590).
5. **The Xcode window is the preferred path.** The command line stays equivalent.

### 1.2 Earlier reviews, kept

| Review | Findings | Issues |
|---|---|---|
| Revision 2 | 6 | I-7–I-13 |
| Revision 3 | 8 | I-14–I-21 |
| Revision 4 | 8, taken from that request's eight named points | I-22–I-29 |
| Revision 5 | 9 (G1–G9) | I-30–I-38 |
| Revision 6 | 6 (H1–H6) | I-39–I-44 |
| Revision 7, Claude's review | 11 (J1–J11) | I-45–I-55 |
| Revision 8 | 7 (L1–L7) | I-56–I-62 |
| Revision 9 | 9 (U1–U9) | I-63–I-71 |

### 1.3 Preserved, as the owner asked

- the prior fixes through revision 11, with the changes to evidence, setup and replay specified in §1.10 and their operative sections below,
- from revision 9, as the owner asked: the catalogue's pair and condition checked at issuance and at credit, the safe try start, the roster setup, the fingerprint recorded at attachment, and the per-step source snapshots;
- from revision 10, as the owner asked: the catalogue's pair and nonce checks, the fault attributed per connection, both oversize directions, and the corrected chronology of smoke actions; with the Xcode-window-first workflow, the platform-specific test plans and the four redacted returns;
- the first-run smoke sequence (accepted pending qualification) and the `.keepAlways` attachments;
- one build per device per run, a rebuild being a new try;
- origin capture at the start of a measurement (`ProofObservationRecorder`);
- the split test plans;
- the full commit SHA;
- the per-build identity, and the fingerprint covering the Debug dylib;
- independent Design A and Design B decisions;
- the Xcode-window workflow;
- generic preflight behaviour;
- redacted-only returns.

Also kept: the corrected attempt-2 record (§2), the Results-tab diagnostics, the keychain decision, the Handoff order, and I-13's requirement for E-1 evidence from all three platforms.

### 1.4 The review of revision 5 (2026-12-01)

Nine findings, each checked against the source and confirmed (I-30–I-38, §3):

| # | Finding |
|---|---|
| G1 | The first Mac smoke run must be possible, and its attachments must survive a passing test |
| G2 | The signing and destination rules must follow each platform's keys |
| G3 | Genuine build and test failures must be recordable |
| G4 | One rebuild procedure, protecting the previous try |
| G5 | The public X1 entry points must go through X1 setup, and successful setup must be exercised |
| G6 | Observation provenance must be tested where observations are made |
| G7 | Conflicting results and incomplete coverage must be explicit |
| G8 | The final return must be complete and redacted |
| G9 | The commit sequence must satisfy its own gates |

### 1.5 The review of revision 6 (2026-12-01)

Six findings, each checked against the source and confirmed (I-39–I-44, §3):

| # | Finding |
|---|---|
| H1 | Failure precedence must apply before Finish, each requirement must name the observation that satisfied it, the two unenrolled refusals must be separate, and a FAIL must come from the cell's own endpoint |
| H2 | The signing correction must allow App ID prefixes other than the Team ID, and require the debugging grant in both the app and the profile on iPhone and iPad |
| H3 | The window-to-command-line fallback and the first-use commands must be executable |
| H4 | Failures must be recorded through the owner's actual command and bound to the action that produced them |
| H5 | The closeout claims must match what the exports can establish |
| H6 | The Linux checks must follow the project's own rules |

### 1.6 Claude's review of revision 7 (2026-12-01)

The owner asked Claude to review revision 7. Eleven defects were found, each checked against the source, `CONSTRICTION.md` or the sandbox (I-45–I-55, §3). The owner's findings H1–H6 stand; J4, J5, J6, J8 and J10 complete their fixes.

| # | Finding |
|---|---|
| J1 | The commit order breaks its own replay: step 5a's rename, and steps 13–15's new signatures, leave intermediate commits that don't compile |
| J2 | CR's per-step build folders don't fit on the sandbox's disk |
| J3 | C1.7's Git exception isn't one the owner can grant by permission under `CONSTRICTION.md` |
| J4 | H1's endpoint rule reached the app but not the harness, and would have discarded the device-level checks |
| J5 | With H1's precedence, an exchange interrupted by the owner's own reconnection steps becomes a FAIL for the whole nonce |
| J6 | The strict preflight's inherited test P5 contradicts H2, its full check list was lost in revision 6, and revision 7 changed `codesign --verify --strict` without saying so |
| J7 | The owner's sheet leaves `D`, `CASE`, `PLAN` and the UDID unset, doesn't name the project to open, assumes Xcode's DerivedData layout, quotes `env.sh` for bash only, gives no step after a FAIL, and offers a reinstall that a rebuild may already have destroyed |
| J8 | Refusing an older bundle can lose a crash for good, and a window test action that leaves no bundle can't be recorded |
| J9 | A failed log carrying an identity line had no attribution rule |
| J10 | The tests run exports and `x1-cli` on a synthetic store that the commands refuse or can't reach |
| J11 | Smaller inconsistencies: non-commit steps counted as commits, lists out of order, the HEAD reference, conflicting assumption dispositions, an unresolved smoke run judged two ways, and a self-contradicting `--tests-only` |

### 1.7 The review of revision 8 (2026-12-01)

Seven findings, each checked against the source and confirmed (I-56–I-62, §3):

| # | Finding |
|---|---|
| L1 | Each N-1 session must be bound to its catalogue cell's pair and condition, when its nonce is issued and again before records are credited |
| L2 | A refusal check needs evidence of that refusal, and the oversize-header exercise needs a required check of its own |
| L3 | Build evidence must be tied to its product and its try: a fingerprint recorded at attachment, failed logs tied to this try, and the products layout spelled out |
| L4 | Recovery after a missing or unreadable result bundle must agree with the final sign-off |
| L5 | A failed or duplicate start must never select an old try; the sheet's quoting, relaunch and roster steps need fixing |
| L6 | Every run that can exist must be exportable, the ledger test must match the script, and cleanliness claims must match the times they are checked |
| L7 | CR must build from, and the commits must hold, the exact intermediate versions |

### 1.8 The review of revision 9 (2026-12-01)

Nine findings, each checked against the source at `1104a4f` and confirmed (I-63–I-71, §3):

| # | Finding |
|---|---|
| U1 | A report must carry the fault its own connection carried, so that a healthy session decides no fault exercise, in either arrival order; network roles must stay apart from harness roles |
| U2 | Refusal evidence must be traced from the code that produces it to the exported verdict, separating real refusals from malformed frames, unrelated TLS errors and interruptions, with the peer's corroboration where the local signal is ambiguous, and tested on the real producing code |
| U3 | The oversize header must be exercised in both directions in every cell and design, each receiving device showing its own refusal, with the catalogue's pair and timing roles kept |
| U4 | A missing or unreadable smoke result may be resolved only by a pass shown to have run later on the same build and device, verifiably in the return |
| U5 | Failed-build attribution needs one rule everywhere, kept apart from the failure's classification |
| U6 | The plan must say exactly which test-plan properties the artifacts establish, and the export and sign-off must claim no more |
| U7 | Each start invocation must lead to exactly one recoverable run, through replay, concurrency and interruption |
| U8 | Setup, readiness and export must agree end to end, with every X1 evidence writer guarded and the checks aligned |
| U9 | The authored snapshots must be kept exactly, replay trees written once per path in fresh places, and shared checks committed before their callers |

### 1.9 The review of revision 10 (2026-12-01)

Seven findings, each checked against the source at `1104a4f`, and the first against Apple's headers too (I-72–I-78, §3):

| # | Finding |
|---|---|
| V1 | Design A's unenrolled-identity evidence must rest on an observation Apple documents. With none established, the plan must say what can be verified, what stays open, and how feasibility is shown before nine cells are repeated |
| V2 | Injected faults and observed peer refusals need distinct eligibility rules, carried end to end. A proven TLS completion on the unenrolled connection decides FAIL, and the verdict outcomes must stay distinct |
| V3 | The reverse oversize refusal must contribute no timing FAIL, while a genuine short completed exchange still fails, through the production mapping to the exported verdict |
| V4 | D-79, §12, §18.2 and `Handoff.md` §8 must agree: both directions and corroboration for a pass, a defined decisive failure, and an inconclusive cell kept open |
| V5 | Build-log ownership, physical destination and failure class must be kept apart, and each test-plan comparison must name its expected value's source and normalization |
| V6 | One setup-completion predicate must serve the writer guards, export, X8 and the sign-off, with every interruption point disclosed and recovery based on recorded readiness |
| V7 | C1.3 must be a compilable portable source set; every intermediate commit must have its dependencies; and acceptance must use immutable per-phase manifests, rerunning behavioral checks after a replay correction |

### 1.10 Revision 12 review and conditional acceptance

| Review item | What Claude should verify | Planned regression or gate |
|---|---|---|
| R12.1. Public probe IDs | The literal IDs end in a separate two-digit component and pass both validators through the owner workflow. | N23, T9 |
| R12.2. Design A evidence | Three controls distinguish diagnostic observations on the Mac/iPhone pair. Repeated or incomplete observations cannot establish identity refusal in a real cell. | O30, N23, T9 |
| R12.3. Connection evidence | The faulted TLS dial records `.ready` before exporter access. Design B needs an unambiguous one-dial pin match. The receiving endpoint records its own observation with local fault `none`. | O13–O14, O26–O30, N17, Z3 |
| R12.4. Retry and selection | A qualified real-cell security failure survives a retry and delayed import. A failed design’s remaining cells can be unrun. Nine passing cells qualify the other design for selection. | N19–N23, X6, §18.2 |
| R12.5. Build receipts | Each completed CLI action binds its original path, bytes, device and requested destination. Independent identical logs can belong to both actions. | B9, B17–B22, §10.5 |
| R12.6. Setup and recovery | Every consumer agrees on run metadata, claim, start, run and ready. A fresh shell can use the recovery instruction with the actual roots. | X8, Y5–Y9, C1.7 |
| R12.7. Redaction | All four serialized returns protect nested decisive-failure and corroboration identifiers, including values used to correlate trials. | X5, X6, §11 |
| R12.8. Replay | Step 53a precedes its caller. C1 derives the app source count and preserves separate fixture inputs, products, behavioral results and manifests for each attempt. | C1.1, CR, C4, §18.1 |

Claude should trace each row through its implementation step, owner instructions, example, test and sign-off where applicable. Report each as resolved or identify a counterexample and the section to change. Conditional acceptance means the plan is implementable subject to its stated device-only questions and the owner’s authorization. Apple SDK, Xcode and physical-device observations remain pending until their labeled checks run.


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
| I-1 | Test plan `X1` holds both UI test targets | 21–23, 25, 28–30, 42, 63 |
| I-2 | On macOS, `tap()` on "Results" didn't switch tabs | 24 |
| I-3 | **Latent:** title-based field queries | 3, 17, 24 |
| I-4 | Coverage was collected without being asked for | 21, 22 |
| I-5 | Simulator builds counted as device builds | 37–40, 42, 60, 63 |
| I-6 | Window builds had no commit and showed no compile | 19, 20, 23, 37, 47–49, 60, 63 |
| I-7 | A false E-2 PASS path | 12, 16, 17, 26, 34–39, 53–59 |
| I-8 | The preflight wasn't affirmative | 28, 34, 35, 40–42, 63 |
| I-9 | The commit wasn't carried everywhere | 5, 12–14, 17, 19–24, 42, 47–49, 53 |
| I-10 | Plan resolution was unverified | 21–24, 38, 63 |
| I-11 | The Results-tab failure couldn't be diagnosed | 24 |
| I-12 | Revision 2's attempt-2 table | 1 (§2) |
| I-13 | E-1 passed on one device | 53, 54 |
| I-14 | Builds weren't bound to their destination and product | 4, 5, 23, 33, 37–40, 42, 53 |
| I-15 | The origin of observations was lost | 6–11, 13–16, 53 |
| I-16 | One design's failure hid the other | 29, 30, 53, 54, 60, 65 |
| I-17 | The preflight wasn't strict for X1, or scoped to it | 27, 40–42, 47, 49, 67 |
| I-18 | The commit wasn't checked end to end | 23, 24, 27, 37, 38, 40, 43, 44, 47–49 |
| I-19 | The window workflow was incomplete | 23, 37, 38, 43, 44, 63 |
| I-20 | Raw evidence left the Mac, and the redactor leaked | 35, 56–59, 63, 64 |
| I-21 | Revision 3's checks ran before their inputs | §7 C0–C4, §8 |
| I-22 | The Mac's path was undefined | 37, 39, 40, 42, 43, 53, 63 |
| I-23 | Observations took the context of when they arrived | 6, 10, 11, 13, 16–18 |
| I-24 | Pairs were matched on metadata, not on a shared session | 8, 12, 26, 53 |
| I-25 | A rebuild could revoke a PASS, and credit came from a merely preflighted build | 53, 54, 60, 63 |
| I-26 | Revision 4's sheet disagreed with the source | 30, 49, 51, 60, 63, 66 |
| I-27 | Revision 4's Linux gate couldn't run as stated | 2, 49; §8 |
| I-28 | The aggregation control didn't reach the aggregator | 7–9, 14, 15; §8 |
| I-29 | Sign-off facts had no named fields | 53, 57–59, 64 |
| I-30 | **G1: the first Mac smoke run couldn't pass, and its attachments wouldn't survive.** See below | 24, 43, 44, 53; §9.2, §10.1, §12.2 |
| I-31 | **G2: the signing and destination rules ignored the platforms' keys and wildcards.** See below | 37, 40, 42; §13 A-2 |
| I-32 | **G3: genuine failures couldn't be recorded, and a later crash could hide.** See below | 34, 37–39, 43, 44, 50, 53; §10.5, §12.1–§12.2 |
| I-33 | **G4: two rebuild procedures, and commands that don't stop.** See below | 39, 50, 53, 61, 63; §9, §10.4 |
| I-34 | **G5: the public entry points bypassed X1 setup.** See below | 30, 47, 49, 51, 66; §8 C1.7; §14 |
| I-35 | **G6: provenance was tested downstream of where it is made.** See below | 6, 10, 15, 16; §8 C1.3 |
| I-36 | **G7: conflicts and incomplete coverage could pass silently.** See below | 12, 26, 31, 32, 53; §12; §18.2 |
| I-37 | **G8: the return couldn't show a repair, and leaked through `results[]`.** See below | 36, 45, 46, 53, 56–59; §11, §13 |
| I-38 | **G9: the commit sequence broke its own gates.** See below | §7; §8 CR, C3, C4 |
| I-39 | **H1: the app's evaluators let a later PASS hide a FAIL before Finish, merged the two unenrolled refusals, and let any endpoint's FAIL decide.** See below | 5a, 5b, 8, 9, 14, 15, 60, 64; §9.3; §12.4 |
| I-40 | **H2: the application identifier rule assumed the App ID prefix is the Team ID, and the mobile debug check read only the profile.** See below | 40; D-78 item 8; §13 A-19 |
| I-41 | **H3: the fallback sent the owner into a refusal, and the first-use commands didn't run.** See below | 50, 51, 61; §9.1, §9.2; §10.7; §13 A-2, A-14 |
| I-42 | **H4: failed test actions skipped ingestion, a glob picked the bundle, and an unstamped failed log was attributed by circumstance.** See below | 37–39, 43, 44, 50; §9.2; §10.5; §12.1, §12.2 |
| I-43 | **H5: the watch can't see a repair between commands, manual assumptions carried no explanation, and `otherTries` claimed more than it can see.** See below | 36, 45, 46, 57–59, 61; §11; §13.2; §18.2 |
| I-44 | **H6: C1.7 put seam output in a device run, CR overwrote and deleted temporary files and used Git beyond `init`, C4 hashed a deleted file, and inherited fixtures assumed rebuilds.** See below | §5; §8 C1.5, C1.7, CR, C4; §18.1 |
| I-45 | **J1: intermediate commits that don't compile.** See below | 5a, 11–16c, 29, 58; §7 B; §8 CR |
| I-46 | **J2: CR's build folders exceed the disk.** See below | §8 CR |
| I-47 | **J3: a Git exception the owner can't grant.** See below | 36, 61; §5; §8 C1.7; §13 A-21 |
| I-48 | **J4: the endpoint rule stopped at the app.** See below | 8, 53; D-79 items 3–5; §12.3, §12.5 |
| I-49 | **J5: interruptions became failures.** See below | 5c, 13; D-79 item 3; §9.3 |
| I-50 | **J6: the strict preflight's list and tests.** See below | 40; D-78 item 8; §8 C1.5; §13 A-23 |
| I-51 | **J7: gaps in the owner's sheet.** See below | 39, 49, 51, 61; §9.0–§9.3; §10.4; §13 A-14, A-22 |
| I-52 | **J8: reading bundles could lose a failure.** See below | 43a, 44, 54, 59; §9.2; §12.2 |
| I-53 | **J9: stamped failed logs.** See below | 37; D-78 item 5; §12.1 |
| I-54 | **J10: tests out of reach of their code.** See below | 49a, 50; D-78 item 11; §8 C1.5 |
| I-55 | **J11: smaller inconsistencies.** See below | §8 C1.5, C4; §13.2; §18 |
| I-56 | **L1: a session could name another cell's pair or condition.** See below | 28a, 29, 30, 53, 60; D-79 items 4–5; §9.3; §12.3 |
| I-57 | **L2: refusals passed without evidence, and the oversize exercise decided nothing.** See below | 5a, 5b, 5d, 8, 12a, 12i, 13, 60, 64; D-79 item 3; §9.3; §13 A-24 |
| I-58 | **L3: build evidence wasn't tied to its product or its try.** See below | 37–40, 53; D-78 items 2, 4, 5, 8; §8 B2, B15, B16; §13 A-25 |
| I-59 | **L4: a recovered smoke run couldn't meet the sign-off.** See below | 43a, 44, 50, 53; §11.2, §11.3; §12.2; §18.2 |
| I-60 | **L5: a failed or duplicate start could select an old try.** See below | 61; §9.1–§9.3; §10.1, §10.7 |
| I-61 | **L6: runs that couldn't be exported, a wrong ledger test, and a broad cleanliness claim.** See below | 36, 47, 49, 59, 61; D-78 item 9; §8 X7, X8, X10; §11.2, §11.3; §18.2 |
| I-62 | **L7: the intermediate versions weren't kept.** See below | §5; §7 B; §8 CR, C4 |
| I-63 | **U1: a report named the configured fault, not its connection's.** See below | 5f, 12a, 12h, 12i, 13; D-79 item 3; §9.3 |
| I-64 | **U2: refusal evidence could be mistaken, and the tests didn't run the producing code.** See below | 5d, 5e, 5g, 5h, 12a–12j, 13, 16d, 16e, 53; D-79 items 3–4; §8 C1.3; §13 A-24 |
| I-65 | **U3: the oversize header went one way only.** See below | 12e, 12h, 13, 53, 60; D-79 item 3; §9.3 |
| I-66 | **U4: a later pass wasn't shown to be later.** See below | 43, 43a, 44, 50, 53, 57; §10.8; §11.2; §12.2; §18.2 |
| I-67 | **U5: failed-build attribution had more than one rule.** See below | 37, 39, 50; D-78 items 5, 13; §11.2; §12.1; §13 A-25 |
| I-68 | **U6: plan state was claimed beyond what the artifacts carry.** See below | 36, 38, 43, 57; D-78 item 15; §11.2, §11.3; §18.2 |
| I-69 | **U7: a start invocation could lead to no run, or to two.** See below | 47, 49, 59, 61; D-78 items 9, 16 |
| I-70 | **U8: setup, readiness and export didn't agree, and some writers were unguarded.** See below | 36, 46a, 46b, 59, 63; §9.5; §8 W4, X7–X10, C1.7, C4; §18.2 |
| I-71 | **U9: replay trees and retries could reuse files, and shared checks came after their callers.** See below | §5; §6; §7 B; §8 CR, C4 |
| I-72 | **V1: Design A's identity evidence relied on a client-side callback.** See below | 12f, 12i, 53a, 60; D-79 items 3, 8; §9.3; §13 A-26 |
| I-73 | **V2: the refusing device's evidence failed the faulting side's eligibility rule.** See below | 5d, 12a, 12c, 12i, 12k, 13, 53; D-79 items 3–4; §8 O21, O27, O28, N17, Z3 |
| I-74 | **V3: the reverse oversize refusal would have failed the timing check.** See below | 12e, 12k; D-79 item 3; §8 O29, Z1, Z2 |
| I-75 | **V4: what makes a design fail was undefined.** See below | 53; D-79 item 6; §9.3; §12.5, §12.6; §18.2 |
| I-76 | **V5: E-2 left the destination implicit, and plan comparisons named no expected values.** See below | 37–39, 43, 50; D-78 items 5, 13, 15; §9.2; §10.5; §11.2; §12.1 |
| I-77 | **V6: "setup complete" had three readings, and some interruptions none.** See below | 47, 49b, 59, 61; D-78 items 9, 16; §9.1, §9.5; §8 Y5–Y9, C1.7 |
| I-78 | **V7: C1.3 couldn't compile, some commits lacked their dependencies, and acceptance trusted one manifest.** See below | 5d, 5g, 12k; §5; §7 B; §8 C1.1, C1.3, CR, C4 |

**I-30 in detail (G1):**
- **The circle:** in revision 5, `read-xcresult` (§9.2 step 8) ran before the self-check (step 10). Its S4 rule rejected an app-build attachment unless that build was already qualified, and qualification needs that very self-check. So the first smoke run could never be accepted.
- **The attachments:** none of the three attachments set `lifetime`. XCTest's default, delete on success, would drop them from a passing test.

**I-31 in detail (G2):**
- **The keys:** revision 5's step 38 required a literal `get-task-allow` and an exact `<team>.<bundle ID>` profile value on every platform. macOS uses `com.apple.security.get-task-allow` and `com.apple.application-identifier`. The existing parser already reads both (`AppleProvisioningProfile.swift:36-43`); revision 5's rule didn't use them.
- **The team:** the signing team wasn't verified independently of the profile.
- **Wildcards:** a valid wildcard profile was refused.
- **iPhone and iPad:** the profile's own debugging grant wasn't checked.
- **A-2's fallback:** an iOS log without device fields was simply rejected, with no working alternative.

**I-32 in detail (G3):**
- **A compile failure** produces no identity line, since the post-build script never runs, and may produce no `.xctestrun`. `attach-build` required both, so R4's failure couldn't be recorded.
- **A stale `.xctestrun`** wasn't shown unable to qualify another build.
- **A runner crash** after a green run, before attachments were written, had no rule. The earlier PASS could hide it.

**I-33 in detail (G4):**
- **Two procedures:** §9 opened a new worktree and run for any retry needing a build, while §9.2 and §10.4 reused the run (`$D-2`) and kept credit.
- **Commands that don't stop:** `set -o pipefail` alone doesn't stop a sequence. A failed `mkdir`, `cd` or setup let later commands, and a later `tee`, overwrite earlier evidence.
- **Signing configuration:** a local signing file was copied only after X1 setup had read the signing configuration.

**I-34 in detail (G5):**
- **`quickstart`** prints `pair-session OV-NEAR-MI-01 --devices mac,iphone --condition shared-wifi`, with no `--design` and no `--run` (`QuickstartCommand.swift:42-44`).
- **`pair-session` without `--run`** creates a device run itself (`PairSessionCommand.swift:24-31`), bypassing X1 setup.
- **`run`** selects X1 cases by `--case` or `--area` (`RunCommand.swift:23-32`) without X1 setup.
- **Revision 5's only test** of successful setup was a dry run, which writes nothing and so can't catch a bad write.

**I-35 in detail (G6):**
- **What O6 and O7 tested:** entries that were already stamped. A late callback that took the new run's stamp, or wrote into the wrong store, would still pass.
- **The live configuration:** the report's meaning depends on the live configuration, so the origin must capture it at the start. `ProofEvidenceMapping.entries` reads `configuration.design`, `.suitePolicy` and `.fault` (`ProofEvidenceMapping.swift:9-35`).
- **The fetch observation:** the owner's fetch observation is keyed by case alone (`ProofModel.swift:39, 122-123`), and read again at Finish (`:257`).

**I-36 in detail (G7):**
- **Hidden failures:** in an append-only run, a later credited FAIL could sit behind earlier PASS records for the same role and nonce, or for the same FETCH case and platform.
- **Coverage:** §18.2 didn't keep X1 open for missing or mismatched evidence.

**I-37 in detail (G8):**
- **What a clean export can't show:** whether a test plan was repaired, used and restored.
- **Missing dispositions:** the sheet's five assumptions had none.
- **A required diff:** §9.4 required one.
- **The legacy array:** version 2's legacy `results[]` copied `pairSession` unredacted (`VerifyRedactedExport.swift`, which scrubs only free text). That exposed nonces, session codes, and the new device and peer IDs.

**I-38 in detail (G9):**
- **A duplicate declaration:** revision 5's step 4 added `ProofDesign.swift` while the enum still stood in `ProofNearbyConfiguration.swift:4-7`. The LisaProof target takes every file under `Proof/` (`project.yml:111-112`), so that commit wouldn't build.
- **Unchecked versions:** steps 63–65 committed three versions of `docs/DECISIONS.md`, but C3 checked only the last.
- **An unchecked claim:** "every commit builds" was asserted, never checked.

**I-39 in detail (H1):**
- **Before Finish:** §12.3–§12.5 decide between finished records, but each record is built by `ProofCellAggregator.nearbyRecord` and `ProofFetchCaseEvaluator.record`, which take `matching.last?.status` for every check and subcase (`ProofCellAggregator.swift:24`, `ProofFetchCaseEvaluator.swift:39`). Under one nonce or attempt, a FAIL followed by a PASS and one Finish gives a PASS record, so §12.4 never sees the failure.
- **Two refusals in one check:** `ProofFaultInjection.check` maps both `unenrolledIdentity` and `unenrolledOperationKey` to `.unenrolledRefused` (`ProofFaultInjection.swift:24`), so observing either one satisfies the check, although the sheet requires both (`SETUP-APPLE.md:68`).
- **Which endpoint failed:** nothing checks that a FAIL came from this cell's case, condition, role and expected platform before it decides the cell.

**I-40 in detail (H2):**
- **The prefix:** D-78 item 8 required the signed application identifier to be `<signing team>.<bundle ID>`. Apple's documentation, which the owner cited (developer.apple.com), supports iOS App ID prefixes that differ from the Team ID. Such a valid build would be refused.
- **The debugging grant:** on the iPhone and iPad only the profile's `get-task-allow` was read. A build whose signature doesn't claim it would pass.

**I-41 in detail (H3):**
- **The fallback:** §9.2 step 5 said "use x1-cli" after a blocked window build. By then `$TRY/$D` exists, `x1-cli` refuses it, and another build needs a new try anyway.
- **The script:** "after fetching the commit" doesn't put the new script into the main checkout's working tree, so `bash Harness/scripts/x1-start-try.sh` fails there.
- **The parent shell:** the script ran in a child shell, so `cd`, `RUN` and `TRY` couldn't reach the owner's shell, and nothing printed them in a usable form.
- **The Mac preflight:** step 6 showed `--device <UDID>` for every destination.

**I-42 in detail (H4):**
- **A failed test action:** step 50 stops at the first failed subprocess, so a non-zero `test-without-building` skipped `read-xcresult`, and the failed run was never recorded.
- **No bundle:** with no readable bundle, nothing distinguished an observed test failure from a tool failure.
- **The glob:** `"$TRY/$D"/dd/Logs/Test/*.xcresult` matches both an earlier green run and a later crash.
- **Unstamped failed logs:** for a failed window build without an identity line, the case and device the owner typed and HEAD at import don't show which action produced the log. Revision 6 still let it decide E-2.

**I-43 in detail (H5):**
- **Between commands:** the watch samples hashes only when a harness command runs. A plan repaired, used in Xcode and restored before the next command leaves every sample clean.
- **Manual assumptions:** `assumption` exported only a status and a field path, so a "not held" S-1 or S-3 had no explanation.
- **`otherTries`:** it reads runs in the harness home, so a try whose setup failed before `run` created a run is invisible, while §18.2 claimed "every other try".

**I-44 in detail (H6):**
- **Seam output in a device run:** C1.7 had `x1-cli` record a seam failure in a device run, which D-78 item 11 forbids.
- **CR:** it applied files into one replay tree, overwriting and deleting temporary files against §5's rule, and C1.7 ran Git operations beyond `git init`.
- **C4:** a removed file has no committed blob to hash.
- **Inherited fixtures:** revision 5's Q1 (records stay credited after a rebuild) and B2 (a newer product in the same run) assume a second build in a run, which R5 now refuses.

**I-45 in detail (J1):**
- **Step 5a** renamed `unenrolledRefused`, which `ProofFaultInjection.swift:24` still names until step 5b, so step 5a's commit wouldn't compile.
- **Steps 13–15** replaced the signatures that `ProofModel` calls (`ProofModel.swift:169-220, 256`) three commits before step 16 moves `ProofModel`.
- **Steps 12, 29 and 58** added fields or parameters without saying that existing callers keep compiling. `ProofResultRecord.Check` is built through its memberwise initializer, and `VerifyPairSession` has an explicit `init`.
- **The lettered steps** "5a." and "5b." aren't Markdown list items, so they rendered inside step 5's paragraph.

CR would have failed at step 5a, while §18.1 required it to pass.

**I-46 in detail (J2):** `.build/r2-run` holds 4.7 GB, and the sandbox has 36 GB free. Revision 7 gave each of CR's 35 harness steps its own build folder; even a third of that size per step doesn't fit.

**I-47 in detail (J3):**
- **The rule:** `CONSTRICTION.md` says that "explicit permission applies only where this document expressly permits an exception".
- **The conflict:** C1.7's disposable repositories needed a first commit, which creates a branch ("create … branches by alternative means"), and one commit holding a whole tree ("MUST NOT combine file-level operations on multiple functional implementation files … into a single commit"). Neither rule has an exception clause, so the owner's go-ahead couldn't cover them; only a change to `CONSTRICTION.md` could.
- **The watch** ran `git hash-object`, which isn't among the commands `CONSTRICTION.md` lets Claude use.

**I-48 in detail (J4):**
- **The harness:** §12.5 made a cell FAIL on any credited FAIL record, without checking that record's case, condition, role and platform against the pair session. A FAIL from the wrong endpoint could still decide the cell.
- **Device-level checks:** the in-app rule required each entry's case to be the cell's. The two local-network checks are recorded under `device-local-network` (`ProofEvidenceMapping.swift:110, 122`) and copied into every cell, so they would all have been ignored.
- **O15's example,** a `wrong-binding-refused` FAIL with no peer session, can't occur: that FAIL is recorded only when a session authenticated under the fault (`ProofEvidenceMapping.swift:21-25`).

**I-49 in detail (J5):** the receiver records `100-frames-timed` FAIL whenever its echo ends before 100 frames (`ProofEvidenceMapping.swift:61-67`), including "peer-closed" and transport errors (`ProofTimedExchange.swift:111-115`). Force-quitting the sender or turning Wi-Fi off during an exchange, both steps of the sheet's reconnection checks, does exactly that. Under H1's rule that FAIL stands for the whole nonce.

**I-50 in detail (J6):**
- **P5,** inherited from revision 4, still expects `stops` for an application identifier other than `<team>.<bundle ID>`, which P15 now accepts.
- **The check list:** revision 4's strict preflight listed nine checks (readable bundle, bundle ID, platform, build action, commit, signature, entitlements, profile, device). Revision 6's D-78 item 8 kept only the entitlement and profile parts, so the others survived only through inherited tests.
- **The signature check:** revision 5 used `codesign --verify --strict`; revision 7 wrote `--strict --deep` without saying so.
- **The team entitlement:** revision 6 made `com.apple.developer.team-identifier` required on both platforms. Whether a Mac development signature carries it hasn't been observed, and its absence would have stopped every Mac preflight.

**I-51 in detail (J7):**
- **Variables:** §9.2's commands use `$D`, `$CASE`, `$PLAN` and a UDID that nothing sets.
- **The project:** nothing says to open the try's `Apps/Lisa.xcodeproj`. A build from the main checkout's project would use up the try.
- **DerivedData layout:** the `--xctestrun` glob and the product paths assume `dd/Build/Products`. Whether Xcode's per-project Custom Location puts the products there directly or in a per-project folder is open (A-14).
- **`env.sh`:** `printf %q` quoting is bash's, while macOS's default interactive shell is zsh.
- **After a FAIL:** step 11 required both rows to pass before the next destination, with no instruction if one fails.
- **The run ID:** the start script would have had to parse `run`'s human-readable output.
- **The reinstall:** §10.4's branch (a) reinstalled the accepted build after a Product › Run. A Product › Run in the try's project builds into the same DerivedData, replacing that product, so the reinstall would install the rebuild.

**I-52 in detail (J8):**
- **An older bundle:** revision 7 refused a bundle older than a recorded one. If the owner read a later green bundle first, an earlier crash could never be recorded.
- **No bundle:** a window test action that ends without a bundle had no way to be recorded.

**I-53 in detail (J9):** a window build that fails after the identity script has run carries an identity line, which binds the log to its action. Revision 7 treated every window failure as unresolved.

**I-54 in detail (J10):**
- **Exports:** X5 and T1–T7 export a synthetic run, while D-78 item 11 said `export` refuses one.
- **`x1-cli`:** its sequence lived in the `lisa-verify` executable target, which the kit tests S10, S11 and B11 don't build.

**I-55 in detail (J11):**
- **Commits:** C4 and §18.1 counted steps 2, 62 and 69, which aren't commits.
- **Order:** B13 came after B14, and P15–P18 before P10.
- **Assumptions:** a derived and a manual disposition of one S-n could disagree, with no rule.
- **An unresolved smoke run:** §12.2 let a later passed run decide the row, while §18.2 item 4 refused any unresolved run.
- **`--tests-only`** "touched nothing" in a folder it writes to.

**I-56 in detail (L1):** `VerifyPairSession`'s initializer checks `--devices` against `deviceChoices` and `--condition` against `conditions`, each on its own (`VerifyPairSession.swift:18-27`). A cell's pair and condition are fixed by the catalogue: `nearbyCell` builds `OV-NEAR-<pair>-<NN>` from `NearbyPair` and `NearbyCondition` (`X1Catalogue.swift:33-35`, `NearbyPair.swift:4-45`). So `pair-session OV-NEAR-MI-01 --devices mac,ipad` was accepted, both endpoints then agreed on the wrong pair, and D-79 item 4 compared records only with the session, never the session with the cell.

**I-57 in detail (L2):**
- **Refusals without evidence:** under a fault, the mapper records the refusal check as PASS whenever the faulting side's report is unauthenticated (`ProofEvidenceMapping.swift:21-25`). The controller emits such a report for any failed connection, link loss included (`ProofNearbyController.swift:317-326`), so a dropped link with the fault selected passed the check.
- **The oversize exercise:** it was recorded under `frames-within-1-mib-budget` (`ProofEvidenceMapping.swift:52-59, 68-70`), which ordinary timing passes too, and that check isn't among those that decide a cell (`ProofCellCheck.swift:22-29`). Leaving the exercise out changed nothing.

**I-58 in detail (L3):**
- **B2** expected the identity file to name the product's fingerprint. The file holds no fingerprint (D-78 item 1), and the fingerprint covers the file itself (item 2), so the test couldn't be built as written. Nothing recorded the fingerprint at attachment, so a payload changed between attachment and preflight was measured as found.
- **B15:** an identity line names a build action, its commit and its device. A failed log from a previous try, at the same commit on the same device, names the same commit and device, and the current run expects no particular action for a failure, so such a log could decide this try's E-2.
- **B16** didn't say where the files sit. The `.xctestrun` lies at the products root, `Build/Products/`, and the `.app` one level down, in its configuration folder (`Debug/` on the Mac, `Debug-iphoneos/` on the iPhone and iPad), as the owner's reference shows (keith.github.io). Revision 8's step 39 looked for the `.xctestrun` beside the `.app`.

**I-59 in detail (L4):**
- **The sign-off:** S15 let a later passed run follow a window test action that left no bundle. §18.2 item 4 required every run to be attributed to a bundle or an `x1-cli` invocation, and item 2 every action's plan state to match HEAD. The owner-reported run has neither.
- **A truncated bundle** left on disk can't be read, so revision 8 listed it as unread at every rescan, keeping a recovered row open for good.

**I-60 in detail (L5):**
- **An empty script:** when `git show` fails, `bash <(git show …)` runs an empty script and exits 0; bash doesn't report a process substitution's status (the owner's reference, tiswww.cwru.edu). The `source` line ran on its own either way.
- **A duplicate number:** the script refuses an existing try folder, but the `source` line still loaded that old try's `env.sh`, and the `ERR` trap would have written `FAILED` into the old try's folder.
- **Quoting:** in `UDID='<the iPhone's UDID>'` the apostrophe ends the quote.
- **Relaunch and installation:** step 9 offered `devicectl` installation for the Mac too.
- **The roster:** `SETUP-APPLE.md` §3's once-per-installation roster and Design B identity steps (`SETUP-APPLE.md:50-55`) had no place in §9, which replaces that sheet's X1 steps.

**I-61 in detail (L6):**
- **Direct runs:** `run --mode device` with X1 cases initialized X1 (D-78 item 9), but only the start script wrote the `ready` entry that `export` required, so such a run could collect evidence and never be exported.
- **X7:** the script creates the run before `xcodegen`, so a generation failure has a run ID. X7 assumed it didn't.
- **Cleanliness:** §11.3 claimed "a clean checkout throughout", while cleanliness was checked only at run creation, generation and export.

**I-62 in detail (L7):** steps 13–15 add compatible functions, and steps 16a–16c remove the originals from the same three files. CR took each step's input from the working tree after all edits, where only the final versions remain. The intermediate versions that would be replayed and committed didn't exist anywhere.

**I-63 in detail (U1):** a configured unenrolled identity or operation key replaces the keys only of the connections this device dials (`ProofNearbyController.swift:238-242, 268`); a connection it accepts uses its enrolled keys (`:189`). Every report names the configured fault, though (`:321`, and the runner's report, `ProofSessionRunner.swift:27`). So a healthy accepted session, authenticated with enrolled keys, read as a FAIL of the unenrolled exercise under revision 9's rule, whichever session arrived first. Revision 9 also wrote "role" both for a report's network role (`initiator`, `responder`) and for the cell's harness role (`sender`, `receiver`).

**I-64 in detail (U2):**
- **The verdict:** any verdict frame other than `verdict [1]`, and any other frame in its place, raises the same `refusedByPeer` (`ProofSessionAuthentication.swift:69`), so a malformed frame read as the peer's refusal.
- **TLS errors:** revision 9 passed the unenrolled identity on any TLS-layer failure of the faulting device, which can't tell a refused enrollment from an unrelated TLS error. The refusing device's own evidence isn't recorded. Design B's verify block reports a refusal to an `observe` callback that nothing wires (`DesignBParameters.swift:12-26`), and Design A's PSK selection probe records only the hint's length (`DesignAParameters.swift:14, 28-33`).
- **The oversize header:** after sending it, the sender records `peerClosedAfterOversize = true` for any receive error, a dropped link included (`ProofTimedExchange.swift:57-63`).
- **The tests** ran a classifier on hand-written facts, not the code that produces the reports.

**I-65 in detail (U3):** the owner's sheet asks for each fault from each device in turn (`SETUP-APPLE.md:68`). Revision 9 let only the sender send the oversize header, because only the sender's drive can (`ProofTimedExchange.swift:57-63`; the runner passes the fault to the drive only, `ProofSessionRunner.swift:91-97`). The receiving direction was never exercised.

**I-66 in detail (U4):** revision 9 resolved an unresolved run by the first pass *recorded* after it. An old green bundle read after a newer no-bundle report is recorded later but ran earlier, so it resolved the report. Nothing in the return let a reviewer check the order.

**I-67 in detail (U5):** D-78 item 5 attributed a failed log by an `x1-cli` action record, or by an identity line with this try's paths. Item 13 said logs are tied "only by their own paths", and that a failed log without them "stays unresolved, whatever its identity line says", which left an `x1-cli` log without paths undecided. Steps 37, 39 and 50, A-25 and §12.1 each paraphrased one of these, and the E-2 rule mixed attribution with the failure's class.

**I-68 in detail (U6):** steps 38 and 43 compared "the test targets and configuration" and "the test-plan name and the targets" with HEAD's plan, and §18.2 claimed "every action's own plan state matching HEAD". A `.xctestrun` and a result bundle carry only some of a plan's properties. An option changed with the name and targets kept passed unseen, while the claim covered it.

**I-69 in detail (U7):** `run --try` checked the ledger's `start` entry but didn't claim it, so running it again, or twice at once, made a second run for one try. The script appended the ledger's `run` entry after `run` returned, so an interruption in between left a run that `export` refused as unregistered.

**I-70 in detail (U8):**
- **A failed generation:** the try's `env.sh` is written only at the end, so the sheet gave no way to export a try whose `xcodegen` failed. That export would also have needed the repair disposition, which `assumption` refuses before `ready`.
- **Writers:** `import-diagnostics` imports into any run (`ImportDiagnosticsCommand.swift:17-27`), and `observe` writes for any case. Neither was guarded for X1.
- **Sampling:** where the checkout is sampled wasn't stated.
- **The checks disagreed:** W4 refused every export without the disposition; X7 listed only some of the ledger's tries, while §11.2 described the whole root; X8 refused runs that U7 now makes exportable; and C4's dry run had no `--try`.

**I-71 in detail (U9):** CR copied every input up to a step "in order", writing a path changed twice twice into one tree. A retry after a fix reused `versions-v1/` and `replay-v1/`, against the write-once rule. And shared checks were committed after their callers: steps 35, 36, 41, 47 and 48 after steps 30, 32, 39, 42, 44 and 46, which use them.

**I-72 in detail (V1):** Apple documents `sec_protocol_pre_shared_key_selection_t` as the "Block to be invoked when the client must choose a PSK identity given a hint from its peer", whose `psk_identity_hint` carries "the peer's (optional) PSK identity hint" (`SecProtocolOptions.h`, in `apple-oss-distributions/Security`). It runs on the dialing side, with the listener's hint, so revision 10's step 12f couldn't observe the identity a listener rejected. `SecProtocolMetadata.h` documents only "the PSKs supported by the local instance", and no accessor for the identity a peer offered, or for an alert or failure reason. No documented listener-side observation of a rejected Design A identity exists, and revision 10 had no fallback.

**I-73 in detail (V2):**
- **Eligibility:** D-79 item 3 counted only entries from connections that carried the check's fault. The identity and oversize refusals it credited come from the refusing device, whose own connection carries none, so revision 10 would have set aside the very observations it required.
- **A proven TLS completion** followed by a later event had no rule, and a valid `verdict [1]` had no named outcome.
- **O21** expected the peer's signature rejection "each time", even in an authenticated control.

**I-74 in detail (V3):** revision 10's step 12e cut the sender's timing short when the receiver answered with the oversize header. The mapping records `100-frames-timed` FAIL for any driver report short of 100 frames (`ProofEvidenceMapping.swift:46-51`), so the reverse direction would have failed the cell's timing check.

**I-75 in detail (V4):** `Handoff.md` §8 adopts a design only if its own proof passes all nine cells, records the selection only from a pass, and sends a redesign to the owner if both designs fail (`Handoff.md:423`). Revision 10 never said what makes a design fail. Any FAIL could be superseded by a new nonce, so a design could be retried until it passed, and §18.2 kept X1 open while any cell of either design was open, without saying when a failed design's other cells could be skipped.

**I-76 in detail (V5):**
- **The destination:** D-78 item 5 decided E-2 from attribution and class. A mobile window log with this try's paths but no device evidence could be attributed and, holding a compile error, fail a device it never proved it was built for.
- **The hash:** a log at an `x1-cli` action's path with a different SHA-256 could still fall through to path attribution.
- **The comparisons:** D-78 item 15 named the plan properties, but not where each expected value comes from or how values are normalized: expanded variables, the tested app's path, and the names of the smoke tests.

**I-77 in detail (V6):** "setup complete" was read three ways: the writers checked the ledger's `ready`, `export` checked registration and setup, and §18.2 checked `x1.setup.complete`. An interruption before the claim's run ID, before `run.json`, or between `env.sh` and `ready` had no defined result. And the sheet's other-window instruction sourced `env.sh` whether or not setup had been recorded as ready.

**I-78 in detail (V7):**
- **C1.3** listed step 12c's `ProofSessionAuthentication`, whose old `run` still names `ProofTLSSessionFacts` and `ProofDeviceKeys` (Network, CryptoKit), so the portable package couldn't compile.
- **Order:** step 5d used step 5g's type, and step 5g step 12b's refusal cases, so those commits couldn't compile in order.
- **The production mapping** reaches Network-bound types (`ProofLocalNetworkState`, the controller's `ReconnectObservation`, and `ProbePlatformFactsReport` through `ProofEvidenceEntry`), so it couldn't execute on Linux.
- **Acceptance:** C4 compared commits with CR's manifest only, so a replay fix to a final version could be committed without the behavioral checks having run on its bytes.

## 4. Decisions to record (the next free numbers at the time of writing)

### D-77: two X1 test plans (the owner's decision of 2026-12-01; unchanged)

- **Decision:** two test plans in scheme `LisaProof`:
  - `X1-macOS`, holding `LisaOwnerUITests-macOS`, the default plan;
  - `X1-iOS`, holding `LisaOwnerUITests-iOS`.

  `X1.xctestplan` is removed. Both plans set `"codeCoverage": false`, name LisaProof as the target for variable expansion, and carry `LISA_PROOF_EXPANSION_TARGET = $(PRODUCT_NAME)` and `LISA_PROOF_COMMIT = $(LISA_PROOF_COMMIT)`.
- **Why:** a plan holding both platforms' targets always launches one runner on the wrong platform (I-1).
- **Effect on R2:** for X1, plan §10.8's "one test plan per session and area" (L3519–L3520) becomes one per session and platform. `plans/R2.md` itself stays unchanged.
- **The trade-off:** ⌘U uses the default plan. Testing on an iPhone or iPad needs Product › Test Plan › X1-iOS first.

### D-78: builds, products, E-2's evidence, the strict X1 preflight and the commit

1. **The build identity** (unchanged): a post-build script, "Lisa Proof build identity", runs on every LisaProof build.
   - **What it writes:** `LisaProofBuildIdentity.plist`, holding a fresh build-action UUID, the commit, `PLATFORM_NAME`, `SDK_NAME`, `TARGET_DEVICE_MODEL`, and the SHA-256 of `TARGET_DEVICE_IDENTIFIER`.
   - **What it prints:** the same values as one log line.
   - **Sandboxing** stays on.
2. **The product fingerprint:** a SHA-256 over every Mach-O file in the bundle (the stub `LisaProof`, `LisaProof.debug.dylib`, `__preview.dylib`, and embedded frameworks, dylibs and plug-ins), plus `Info.plist`, the identity file and the embedded profile.
   - **Recorded at attachment (new, L3):** `attach-build` computes it over the product it finds, and stores it in the build record. The preflight and the self-check compare the product they see with that value.
3. **One build per device per run (new).**
   - **What a run accepts:** one build record per device, either a successful build or a failed one.
   - **A second build** for that device is refused: "a rebuild needs a new try".
   - **Reinstalling** the run's own build isn't a build.
   - **Recourse:** a new build always means a new try: a new worktree, run and folders, with the earlier try kept intact.
4. **A qualified build:** the run's accepted build for the device, with a `ready` strict preflight and a passing self-check of the same build action, both seeing the fingerprint recorded at attachment.
   - **The `.xctestrun`** serves plan resolution only. It must come from the build's own `Build/Products` folder, and it never carries product identity.
   - **Product identity** comes only from the identity file and runtime evidence: the preflight, the smoke run's app-build attachment, and the self-check.
5. **Failed builds; ownership, destination and class kept apart (U5; changed, V5).** `attach-build` accepts a failed action's log without an identity line or a `.xctestrun`. It records the log, the exit status (xcodebuild) or final status line (a window export), the case, the destination given (`--device`, and for xcodebuild the invocation's `id`), and the checkout's HEAD and clean state when attached. Every log, failed or not, then gets three separate findings, and nothing else decides E-2:
   - **Ownership (`attribution`): whose action it is,** in this order:
     1. Look up the canonical try-owned log path in this run’s CLI build-action receipts. Grant `x1-cli` only when the finalized receipt names this run, action, device/case, requested destination and path, and its SHA-256 matches the attached bytes. Refuse an unfinished, mismatched or conflicting receipt at that path before fallback. An exact receipt wins even if an independent action on another device produced identical bytes. Without an exact receipt, a copy of another device’s recorded bytes is refused before path fallback. A digest alone never grants ownership.
     2. **otherwise, its own paths:** its build or `CodeSign` paths lie under this device's `--derived-data` folder inside this run's try folder, and its compile or link commands name sources under this run's checkout (A-25). That is `log-paths`. An identity line, if the log has one, must agree with the run (commit and device digest), or the log is refused;
     3. **otherwise** `unresolved`: kept as a diagnostic that never decides E-2.
   - **Destination: which physical device it was built for,** proven by one of:
     - **On iPhone and iPad**, use a matching identity-line `device-sha256`, otherwise the destination `id` in the exact CLI receipt, otherwise the printed `Command line invocation:` destination for a hand-attached xcodebuild log. All available evidence must agree with the named device. Refuse conflicting identity or destination evidence.
     - **on the Mac:** a `macosx` build in the Mac's own device folder of this try (item 6); the identity line's device fields may be empty.

     Otherwise the destination is unproven. A successful build is then blocked (item 7), and a failed one is kept as a diagnostic.
   - **Class: what happened,** from the log's content alone. An `error:` in a LisaProof or package `SwiftCompile`, `CompileC`, `Ld` or `SwiftDriver` task is a **compile or link failure**. Any other failure, including one before any compilation (package resolution, signing, profile, destination, tool), is a **failure outside compiling**. Otherwise it is a **success**.

   E-2 is FAIL only when all three agree: owned (`x1-cli` or `log-paths`), destination proven for this device, and a compile or link failure. Every other combination waits, with the three findings in the cause (§12.1). Three cases, each a fixture (B19–B21):
   - **a path-rich Mac log with no identity line:** `log-paths`, the Mac, and its class. A compile failure fails the Mac's E-2. A success is refused as an accepted build, since that needs its identity line (item 13), and E-2 waits;
   - **an iPhone window log with this try's paths but no destination evidence:** `log-paths`, destination unproven, and whatever class. It is blocked, and E-2 waits; that device needs `x1-cli` in a new try (item 7);
   - **a failure `x1-cli` recorded:** `x1-cli`, the destination `x1-cli` recorded, and its class. A compile failure fails E-2; any other class waits.
   - **One build per device:** an owned failure with a proven destination is the device's build. Any other log isn't, but the device can't take another build in that run, since its DerivedData already holds an action the harness can't place.
6. **The Mac** (as revision 5):
   - no `--device`;
   - the identity line's device fields may be empty;
   - the binding comes through the product's fresh DerivedData, the preflight, the self-check and the app-build attachment;
   - "this Mac listed" is recorded, and isn't a condition.
7. **The destination binding for the iPhone and iPad (changed, A-2):**
   - **Normally:** the identity line's `device-sha256` must equal the named device's.
   - **If the device fields are empty:**
     - an exact CLI receipt binds its recorded destination even when xcodebuild printed no invocation (`destinationSource: x1-cli`). A hand-attached xcodebuild log can use a matching printed destination (`destinationSource: invocation`, A-5). Without either source the destination remains unproven.
     - an Xcode-window export can't bind, and is recorded as blocked: "this window build names no device; start a new try and use `x1-cli` for this device". **The window path is explicitly blocked** for that device until A-2 holds. The blocked log stays in the try as a diagnostic, and the try can't continue (§9.2, §10.7).
8. **The strict X1 preflight (restated in full, J6).** It applies only to `preflight apple --run <X1 run> --case <E-2 case>`. Each platform uses its own keys: `application-identifier` and `get-task-allow` on iOS and iPadOS; `com.apple.application-identifier` and `com.apple.security.get-task-allow` on macOS. `ready` only if every check passes:
   1. **The bundle is readable:** `Info.plist` and the identity file parse, and every fingerprinted file can be read.
   2. **The bundle ID:** `CFBundleIdentifier` is the run's configured bundle ID.
   3. **The platform:** `DTPlatformName` and the identity file's platform are the case's. A Simulator product stops, named as one.
   4. **The build:** the identity file's build action is the run's accepted build for this device, and the product's fingerprint equals the one recorded at attachment (item 2). A product changed since then stops (L3).
   5. **The commit:** `LisaProofCommit` in `Info.plist` and the identity file's commit are the run's.
   6. **The signature (as revision 5):** `codesign --verify --strict` exits 0, and `codesign -dvv` shows an Apple Development authority. Its `TeamIdentifier` is the **signing team**, which must equal the run's configured team. The team is checked on its own, and is never used to build the application identifier (H2).
   7. **The entitlements** (`codesign -d --entitlements`):
      - the application identifier has the form `<prefix>.<bundle ID>`, with the configured bundle ID; `<prefix>` is read from it, never assumed to be the team (H2);
      - `get-task-allow` (on macOS `com.apple.security.get-task-allow`) is true;
      - `com.apple.developer.team-identifier`, if present, equals the signing team. If it is absent, that is recorded and doesn't stop (A-23).
   8. **The profile** (`security cms -D` on the embedded profile):
      - its `TeamIdentifier` holds the signing team, and its `ExpirationDate` is in the future;
      - `<prefix>` is one of its `ApplicationIdentifierPrefix` entries;
      - its own application-identifier entitlement equals `<prefix>.<bundle ID>`, or is a valid wildcard covering it: `<prefix>.*`, or `<prefix>.<stem>.*` with the bundle ID starting with `<stem>.` A prefix other than the Team ID is accepted when the profile authorizes it (A-19);
      - **on the iPhone and iPad,** its own `get-task-allow` is true too, so a debug build needs the grant **in both** the signed app and the profile (H2).
   9. **The device:**
      - **iPhone and iPad:** `--device` names it, `ProvisionedDevices` lists it explicitly (`ProvisionsAllDevices` is insufficient), and it matches the accepted build’s destination evidence under item 7.
      - **The Mac:** no `--device`; "this Mac listed" is recorded only.

   **Any missing field or failed tool** is a recorded reason. **Unchanged:** bare `preflight apple`, the generic `--app` checks and the push checks.
9. **The commit and X1 initialization (changed).**
   - **Every X1 selection** goes through X1 setup. That covers:
     - `run --mode device` with any X1 case, whether selected by `--session`, `--area` or `--case`, which needs `--try <folder>` from the start script (changed, L6), and claims that try's one run (item 16, U7). The start script passes it after registering the try in its ledger; without it, `run` refuses with "X1 runs start with x1-start-try.sh (§9.1)" and writes nothing, before any evidence exists;
     - `pair-session` for an X1 case, which needs `--run <an initialized X1 run>` and never creates a run;
     - identify a device run by its persisted X1 case selection even if its `x1` metadata is damaged. A readable X1 selection with a missing link is incomplete. Item 16 and step 59 provide its diagnostic path. Other runs keep their usual behavior.
     - **every X1 evidence writer** (`attach-build`, the strict `preflight`, `read-xcresult`, `x1-cli`, `pair-session`, `attempt`, `assumption`, and, on an X1 run, `import-diagnostics` and `observe`), which also refuses any run for which `setupComplete` (item 16) doesn't hold (L6, U8; one predicate, V6). Non-X1 runs keep today's behaviour. Each samples the checkout (step 36).
   - **X1 setup refuses:**
     - a `LISA_VERIFY_COMMIT` other than HEAD;
     - a dirty tree;
     - a missing HEAD;
     - a missing bundle ID or team.
   - **It records** the commit, the bundle ID, the team, the checkout path and the try folder (paths are never exported).
   - **It writes** `Apps/Config/ProofCommit.local.xcconfig`.
   - **The SHA is compared exactly** at five places: the identity line, the `.xctestrun`, `Info.plist` and the identity file, the app's records, and the runner's attachment.
10. **Schema:**
    - **Results gain:** optional `buildAction`, `productFingerprint`, `ignoredEvidenceEntries` and `attempt`.
    - **`pairSession` gains:** `deviceID`, `peerDeviceIDs` and `timedSessionCode`.
    - **Runs gain:** `x1`.
    - **Each check of a record gains** `decidedBy` (`at`, `status`) and `ignored` (counts by reason), both defaulting to empty so existing callers compile (J1).
    - **Each run gains:** `apple-evidence.jsonl`, holding build (successful, failed, blocked or unresolved), `x1-cli` action, preflight, smoke, generation, test-plan, attempt and assumption records.
11. **The labelled test seam** `LISA_VERIFY_APPLE_TOOLS` is unchanged. Device and live runs refuse what it produces. Tests that need seam output recorded call the kit directly with a synthetic store, made by the test code itself (`VerifyRunStore(synthetic:)`, marked `synthetic: true` in `run.json`). No CLI command creates one. The `report` and `export` **commands** refuse one, while the kit functions they wrap, which X5 and T1–T9 call, don't check (H6, J10).
12. **New commands:**
    - `attach-build`, `read-xcresult`, `attempt`, `record-generation`, `assumption` (also for the test-plan repair disposition) and `x1-cli`;
    - the options `run --try`, `run --run-id-file`, `attach-build --derived-data`, `read-xcresult --no-bundle` and `export --try-root`;
    - the owner script `Harness/scripts/x1-start-try.sh`.
13. **Accepted builds (L3, U5; changed, V5).** An accepted build needs item 5's ownership and proven destination, and an identity line that agrees with the run (build action, commit and device digest). Its `--derived-data` lies in the device's own folder inside this run's try folder.
14. **The products layout (spelled out, L3).** Under the build's DerivedData, directly or in Xcode's per-project folder (A-14):
    - `Build/Products/` holds the `.xctestrun` files, one per test plan and destination (`LisaProof_<plan>_<sdk>-<arch>.xctestrun`, A-8);
    - its configuration folders hold the product: `Build/Products/Debug/LisaProof.app` on the Mac, and `Build/Products/Debug-iphoneos/LisaProof.app` on the iPhone and iPad.

    The `.app` comes from the log's `CodeSign` path, and the `.xctestrun` from its configuration folder's parent.
15. **What the artifacts establish about a test plan, and against what (U6; changed, V5).** Each action's artifact is compared with expected values taken from the run's commit, each normalized as stated:

    | Property | Artifact | Expected value, from | Normalization |
    |---|---|---|---|
    | Plan name | `.xctestrun`; bundle | the plan file's name at HEAD: `X1-macOS` or `X1-iOS` | exact text |
    | Configuration | bundle | the plan file's `configurations[].name` at HEAD | exact text |
    | Test targets | `.xctestrun`; bundle | the plan file's `testTargets[].target.name` at HEAD | a set of names |
    | Environment variables | `.xctestrun` | the plan file's `defaultOptions.environmentVariableEntries` at HEAD. `$(PRODUCT_NAME)` is expanded to `LisaProof`, the plan's variable-expansion target, and `$(LISA_PROOF_COMMIT)` to the run's commit | the plan's keys only. Each value equals its expanded form, or else its literal `$(…)` form, which is recorded as "expanded at run time" and checked by the smoke run's attachments instead (A-6) |
    | Launch arguments | `.xctestrun` | the plan file's `commandLineArgumentEntries` at HEAD (none) | the enabled arguments, in order |
    | Tested app | `.xctestrun` | the product `attach-build` found: `Build/Products/<configuration>/LisaProof.app` | `UITargetAppPath` with `__TESTROOT__` replaced by the `.xctestrun`'s folder; both then resolved to absolute paths |
    | Tests run | bundle | the test methods `ProofSmokeUITests.swift` declares at HEAD, as `ProofSmokeUITests/<method>`, under the device's runner target | a set, any trailing `()` removed. Every expected method ran, and nothing else did |

    Every other plan option is established only by the test-plan samples taken at each X1 command (step 36) and by the owner's repair declaration (step 46). That covers execution order, timeouts, repetition, parallel testing, localization, and coverage wherever neither artifact records it. The export and §18.2 claim exactly this.
16. **One run per start invocation, and one test of setup (U7; changed, V6).** `run --try` creates at most one run for a start invocation, and every run it creates can be found and exported.
    - **Claim first:** it claims the try by creating `<try folder>/run.claim/` with an atomic `mkdir`, and writes the chosen run ID into it. Only then does it create the run, write `--run-id-file`, and append the ledger's `run` entry itself.
    - **Replay and concurrency:** a second `run --try` for the same folder finds the claim and is refused, naming the claimed run if there is one. So is one for an invocation the ledger shows as ended. Of two at once, only the one whose `mkdir` succeeds goes on.
    - **Setup is complete** exactly when five facts agree. (1) Readable `run.json` links its `x1` block to the invocation and canonical try folder. (2) That folder’s claim names the run. (3) The sibling ledger has the invocation’s `start` with its try and commit. (4) Its `run` names this run. (5) Its `ready` names this run. Missing, contradictory or wrong-invocation facts make `X1RunSetup.setupComplete` false. `registration` reports the matching `start`. `ledgerRunEntry` independently reports the matching `run`. All evidence writers, status/recovery, report, export and sign-off use this predicate. Neither `env.sh` nor its pending file is a fact. `run --try` and the guarded `record-generation` bootstrap may create the prerequisite records before `ready`.
    - **Each interruption leaves a state the next try discloses** in `x1.tryLedger`, and none blocks a later try:
      - **before the claim's run ID is written:** a claim with no ID, and no run;
      - **After writing the ID but before publishing readable `run.json`**, report the claimed ID and whether a partial run-store directory exists. Neither a directory nor the claim is exportable. The next try discloses this invocation.
      - **After publishing `run.json`, before the ledger’s `run`**, the registered run exports a diagnostic with `ledgerRunEntry: missing`.
      - **after a failed step:** a run, the failure entry, and `FAILED` in the try folder;
      - **after `env.sh.pending` is written, before `ready`:** a run, setup incomplete, and no `env.sh`;
      - **After `ready`, before the rename**, status can publish a missing `env.sh` only if all five facts agree. Otherwise report the missing or conflicting fact, keep setup incomplete and never recommend sourcing even an existing `env.sh`.

      A published `env.sh` shows that setup completed at publication. Recovery always rechecks the five recorded facts. A stale file after loss or corruption of a ledger entry cannot restore completion.
    - **Export.** A readable X1 run always has a diagnostic or complete return. If its `x1` link is missing, use persisted case selection to identify it and the known try folder/root and matching claim, where available, to locate history. Mark unverifiable facts unavailable. With no readable `run.json`, status describes the partial state and a later return’s ledger discloses it.

### D-79: provenance, attempts, decisive records, coverage and the returns

1. **Provenance at the source (changed).**
   - **Where it is captured:** `ProofObservationRecorder` captures a measurement's origin when it starts:
     - the run and the case;
     - both roles;
     - the pair and the condition;
     - the issued nonce or attempt;
     - the design;
     - the build action and fingerprint;
     - **the operation's configuration snapshot:** design, suite policy, fault, harness role and rejoin.
   - **A late completion** is interpreted with that snapshot and written into the origin's run store, whatever the live context has become by then.
   - **The owner's fetch observation** is an entry with origin (run, build, case, attempt), recorded when the owner sets it.
   - **The lock** on the identity fields while measuring stays.
2. **Attempts (changed).**
   - **N-1:** a nonce per cell and design (`pair-session --design`).
   - **E-1:** an attempt nonce per case and device (`attempt`).
   - **Supersession.** The latest issued nonce is current. Retain every issuance and its imported evidence for the historical N-1 decision in item 6.
3. **Decisive records (new).** Within one attempt, for one role of an N-1 cell or one platform of an E-1 case:
   - **FAIL:** any credited FAIL decides, whatever came before or after it;
   - **PASS:** otherwise, a credited PASS;
   - **waiting:** otherwise.

   A retry replaces ordinary evidence for that cell and design, or that E-1 case and device. A FAIL wins over PASS within one attempt. A qualified decisive N-1 failure under any issued cell nonce survives retries, including when first imported after a retry.

   **The same rule applies inside the app, before Finish (H1).** For each required check of a cell, and each subcase of an E-1 case, the record is built from the eligible entries of the current origin: any FAIL decides, otherwise any PASS, otherwise open. Each check records the entry that decided it (`decidedBy`: its time and status) and how many entries it set aside, by reason.

   **Eligible entries (H1; completed, J4):**
   - **A cell's own checks:** an entry counts only when its origin names this cell's case, condition, role and design, the platform the pair assigns to that role (its first device is the sender), the current nonce and this build. Any other entry is set aside as "wrong endpoint", "other nonce" or "other build".
   - **Device-level checks** (`local-network-prompt-recorded`, `local-network-denial-recorded`) are recorded once per device under `device-local-network`. They count by run, build and device, in every cell of that device (as O3).
   - **Refusal evidence.** An injected entry must come from a connection carrying the check’s fault. An observed refusal must come from the expected receiving endpoint with local `appliedFault: none`. Design B’s verify block can observe rejection of an unrostered leaf key. The frame reader can observe its own refusal of an oversize header before allocation. Preserve entry kind, immutable connection origin and local corroboration key through Finish, device evidence export, import and pairing. Redact the owner return under §11.2. Design A’s inbound TLS status is diagnostic.

     Any other entry is set aside as "wrong kind".
   - **E-1:** an entry counts when its origin names this case, the current attempt and this build.

   **Interrupted is not failed (J5).** A receiver's echo that ends before 100 frames because the peer closed or the link failed is recorded as interrupted (`NOT_RUN_ENVIRONMENT`, "interrupted: <how>"). It is listed, and never decides. An echo that ends "done" with fewer frames, or with a protocol error (`harness-role-conflict`), stays FAIL. An interrupted drive records no timing.

   **Timing comes only from a completed exchange (new, V3).** `100-frames-timed` is recorded from a drive that finished its timed frames, whatever it sent after them (`done`, or the oversize header when it carries that fault), or from an echo that ended "done". 100 frames give PASS; fewer give FAIL, which is a genuine short completed exchange. A drive that ended by refusing the peer's oversize header records no timing entry at all, only its refusal, so the expected short report of the reverse direction (below) can't fail the cell. Nor can the faulting receiver's echo, which sent the header in place of its first reply, nor an echo that refused the sender's header, which records only that refusal, whatever it echoed before (`ProofTimedExchange.swift`: the faulting sender sends the header in place of `done`). So the receiver's timing comes only from a session in which neither side carries the oversize fault.

   **The refusal checks (H1; L2).** `unenrolled-identity-refused`, `unenrolled-operation-key-refused` and `oversize-header-refused` are separate required checks, each served by its own fault. Omitting any keeps that check open. `frames-within-1-mib-budget` stays informational, for the full 1 MiB frame only.

   **The fault a connection carried (U1).** A configured unenrolled identity or operation key replaces the keys only of the connections this device dials; a connection it accepts uses its enrolled keys. The wrong exporter binding and the oversize header apply to both. Each report records the fault its connection actually carried (`appliedFault`, from `ProofConnectionFault`, step 5f) and its network role: `initiator` if this device dialed, `responder` if it accepted. The network role is unrelated to the cell's harness roles, `sender` and `receiver`, which name the records. A healthy session carries no fault and decides nothing about a refusal check, whether it arrives before or after the faulted one.

   **The session layer's verdict outcomes (changed, V2).** Each side's report names how the peer's verdict ended the exchange, as one of five distinct outcomes:
   - `peer-verdict-positive`: a `verdict` frame holding exactly `1`;
   - `peer-verdict-negative`: exactly `0`;
   - `malformed-verdict`: a `verdict` frame holding anything else;
   - `unexpected-frame-<kind>`: another frame in its place;
   - `receive-interrupted`: the receive ended first.

   **Evidence of each refusal, from the code that produces it (U2; changed, V1, V2):**
   - **`wrong-binding-refused` and `unenrolled-operation-key-refused`,** decided on the faulting device's record, from its injected-fault entry:
     - **PASS** on `peer-verdict-negative`;
     - **FAIL** when that connection authenticated: the peer's `peer-verdict-positive`, with this side's own check of the peer's signature passing;
     - **nothing decided** for `malformed-verdict`, `unexpected-frame-<kind>` or `receive-interrupted`.

     The refusing device's `transcript-signature-invalid` for the same attempt code is listed beside a PASS. It isn't expected when the session authenticated, nor in an unfaulted control, where both sides authenticate.
   - **`unenrolled-identity-refused`, per direction.** Either design FAILs on a credited outbound TLS-enabled connection whose immutable origin records that it carried `unenrolled-identity` and reached `NWConnection.State.ready`. Latch and record this fact on the state handler before launching the runner or reading TLS metadata or exporter bytes. It needs no listener record. A missing exporter, later refusal, drop or correct refusal cannot erase it. A healthy inbound connection on a fault-configured device cannot trigger it.
     - **Design B PASS** requires a controlled one-dial presentation. Isolate the designated dialer and listener, suppress parallel and retry dials and provision a previously unused unenrolled leaf key for this dial. Before enabling the one-shot dial, persist the reserved trial ID and actual key pin locally. Consume that reservation atomically at connection creation. After an interruption never rearm that credential. Bind the pin to its outbound connection ID. The qualified inbound verify block must reject that leaf key as absent from the roster with local fault `none`. Match the run, each endpoint’s qualified build, cell, design, direction, issued nonce and one-use pin. Deduplicate cumulative observations by local ID. A reused pin, extra candidate, missing event or unavailable isolation/provisioning leaves the result uncorroborated. Local connection IDs cannot join endpoints. Retry with a fresh key.
     - **Design A** has no documented listener observation identifying which offered PSK it rejected. All raw TLS statuses are diagnostic. Without independent decisive failure, the identity check stays inconclusive. A future positive rule requires an owner-approved revision with same-attempt, identity-specific listener evidence.
   - **`oversize-header-refused`,** on each receiving device's record, from its observed-refusal entry:
     - **PASS** on that device's own refusal of an oversize header before allocating, reported by the code that read the header (`ProofFrameReader`, step 5h), when the peer's record shows the header sent in the same session (the same session code);
     - **FAIL** when the peer's record shows, in that session, a frame received back after the header;
     - **nothing decided** by a sending device's "connection ended after sending".

   **The oversize header in both directions (U3).** In every cell and design, each device of the pair sends the header once, so each receiving device refuses one. The catalogue's pair and the harness roles stay as they are:
   - a sender carrying the fault sends the header after its timed exchange, as today;
   - a receiver carrying it answers the sender's first echo request with the header, and the sender's drive refuses it before allocating, which ends that session without timing (above).

   Each record needs its own refusal. A missing direction keeps the cell open.

   Interrupted entries are listed and never decide, as in J5.
4. **N-1 matching.**
   - **The cell (new, L1):** the pair session's devices, in order, and its condition are the ones the catalogue fixes for the case (`NearbyPair`, `NearbyCondition`), and so are each record's `devices` and `condition`. This is checked when the nonce is issued (step 30) and again before crediting (step 53). A record that doesn't match is "not credited: not this cell's pair" or "… condition", and never decides.
   - **Corroborated checks.** Design B uses item 3’s one-use pin and qualified direct observations. Oversize uses the reader’s refusal and the peer’s sent entry under the same session code, cell and nonce. Ambiguous or missing matches stay open. A later qualified match may resolve them subject to any prior decisive FAIL. Design A statuses never corroborate identity.
   - **The endpoint (new, J4):** a record's case, condition and design are the cell's; its platform is the one the pair session assigns to its role; and its harness role is its role. A record whose endpoint doesn't match is "not credited: wrong endpoint", and never decides, PASS or FAIL.
   - **For a PASS** (as revision 5), also: distinct devices, and a shared authenticated session.
   - **A FAIL needs only the cell and the endpoint.** A genuine failure on one device counts even when no shared session was established.
5. **Crediting.** Verify the qualified build, run commit and issued attempt against the run’s records. For N-1 also verify the exact design, cell, pair, condition and endpoint (item 4). Use the current attempt for ordinary evidence. Evaluate decisive N-1 failures across all matching issued attempts (§12.3).
6. **Coverage, decisive failures and the selection (changed, V4).** X1 is complete only when each of these is decided:
   - every E-2 case and smoke row, PASS or FAIL;
   - every E-1 case on every platform, PASS or FAIL;
   - each design, as below.

   An undecided design or a required E-2, smoke or E-1 row still awaiting a verdict blocks coverage. Preserve the observed state of each remaining cell of a decided failed design in the return.

   - **A cell** passes only when both current roles pass, match under item 4 and supply every required corroboration and both oversize directions. The Design A probe supplies diagnostic observations only. A credited, matched FAIL decides its cell. Otherwise preserve its open state.
   - **A decisive N-1 failure** is a qualified, cell-bound observation of the peer accepting the faulted session, TLS completing on the real cell’s unenrolled-identity connection, an oversize header being read past, or failure of Design A’s required forward-secret suite. Apply the check’s evidence and endpoint requirements to the same connection. Read all genuinely issued matching cell nonces, including evidence first imported after replacement. The first report or export after that evidence arrives must show the design failed, independently of arrival order, duplicate imports or a later PASS. Remaining cells of that design may be left unexercised. Timing, reconnection, deduplication, permission and rejoin failures follow current-attempt retry rules.
   - **A design** fails on a decisive failure. At closeout it also fails on a standing current-cell FAIL. Otherwise it is eligible only on nine PASS cells, or undecided. Qualified real-cell evidence can fail Design A with any probe outcome.
   - **The selection follows `Handoff.md` §8:** a design is adopted only from a pass of all nine of its own cells, whatever the other design shows.
     - **One eligible, the other failed:** the eligible one is adopted.
     - **Both failed:** nothing is adopted, and a redesign goes to the owner as a plan revision.
     - **Both eligible:** the choice between them is the owner's, recorded as a decision.
     - **Either undecided.** N-1 and X1 remain open, including when B passes all nine and A has only diagnostic results. Proceeding without deciding A requires an owner-approved revision (A-26).

     N-1 is concluded when each design is decided.
7. **Returns (changed).**
   - **Version 2:**
     - adds the named `x1` fields (§11);
      - scopes each return before serialization and aliases sensitive identifiers throughout the legacy and `x1` fields with one mapping per export (§11.2). Keep certificate pins and their digests local. Return the corroboration finding and evidence kind.
     - records generation and test-plan changes when they happen;
     - gives dispositions for the sheet's five assumptions (S-1–S-5) and for A-1–A-26, with a bounded, redacted observation for any recorded by hand;
     - records the owner's per-try test-plan repair disposition, and each action's own plan state (§11.2);
     - summarizes the initialized X1 runs at the same commit in the current harness home, and the try ledger kept by the start script (§11.2).
   - **Diagnostics** beyond the four exports are shared at the owner's discretion only.
8. **Design A diagnostics.** On Mac/iPhone shared Wi-Fi, issue three separate current nonces, one per case.
   - `OV-NEAR-PROBE-A-01` (A1). Both devices dial unenrolled identities with forward-secret suites and accept with enrolled keys.
   - `OV-NEAR-PROBE-A-02` (A2). Use enrolled identities with disjoint Mac diagnostic plain-PSK and iPhone forward-secret suites.
   - `OV-NEAR-PROBE-A-03` (A3). Use enrolled identities and forward-secret suites on both devices.

   Snapshot the endpoint, actual fault, suite, network role, immutable local connection ID, ending, failure layer, raw TLS status and `.ready` latch. Across cumulative imports deduplicate by run, build, case, nonce, endpoint, network role and local connection ID. Preserve `.ready` across subsequent events. Report conflicting records, wrong configuration or origin, and missing IDs. They cannot supply a qualifying observation.

   Each case needs at least three distinct terminal dials and three distinct terminal inbound connections per device. For `diagnostic-pattern-observed`, every A1 connection must show a pre-ready TLS failure with a nonempty, consistent status for its role. Every A2 connection must show a pre-ready TLS failure with a nonempty status distinct from both A1 statuses. Every A3 connection must authenticate. In-progress collection is `waiting`. Finish carries the owner’s decision to stop collection and any missing-control reason. Closed evidence failing a control is `inconclusive`. These states describe only the measured pair and network. None grants identity PASS.

   A qualified A1 faulted dial reaching `.ready` takes precedence as `tls-completed-unenrolled`, even with a missing exporter or incomplete controls. Exercise only the first real A cell to confirm. An independently qualified faulted dial reaching `.ready` there decisively fails A. Otherwise A stays undecided unless other qualified real-cell evidence decides it under item 6. Pause the remaining A sweep. B proceeds independently.

## 5. Gate and order

1. **The owner's go-ahead,** after reviewing this file. A "check", "verify" or "report" request isn't one.
2. **`Handoff.md` §9 steps 1–5:** inspect, the run directory, the environment amendment, the quota tools, and the resume record. The guard v3 question stays the owner's. Without a decision, the guard is rebuilt to v2's rules, and pauses stay manual.
3. **This plan, as §9 step 6:** §7, in order.
4. **§9 step 7,** the M3 slice, follows once §7's records are committed.

**Git in the checks (changed, J3).** Claude runs only the Git commands `CONSTRICTION.md` lets it use, all in the project repository: `status`, `diff`, `log`, `show` and `rev-parse` to read, and `add` and `commit` for §7's commits. No other repository is created. SwiftPM's own handling of the declared dependencies, which `CONSTRICTION.md` allows, stays SwiftPM's.
- **CR** reads HEAD with `git show`, and builds each step's tree from files (§8 CR).
- **C1.7** runs the start script and the harness against a labelled stub `git`, which serves synthetic commits from files and creates no repository, branch or commit (§8 C1.7). Real Git's part in the script stays open (A-21).
- **The harness** itself uses only `git status` and `git rev-parse`. The test-plan watch computes blob IDs itself.

Revision 7's request for a Git exception is withdrawn: no owner decision is needed for it.

**Rules throughout** (`CONSTRICTION.md`, `Handoff.md` §4):
- **Commits:** one file-level operation per commit, with code, documents and records in separate commits, using the message form `add:`, `change:`, `remove:` or `record:`, then the path in backticks, then ` — what changed (M1 X1, D-nn)`.
- **No rewriting:** never amend, squash or rewrite a commit.
- **Every committed version is checked before its commit,** and C4 compares each with what was checked. Each authored version is saved, write-once, as `x1/versions/step-<n>/v<j>/<path>`, and a corrected one as the next `v<j>`. Each CR attempt names the version it uses for every step, with its SHA-256, in a new manifest. CR builds from those bytes, and each commit copies them into place, checks their SHA-256 and stages exactly them (L7; changed, U9). Every phase that checks files, C1, CR, C2 and C3, writes its own write-once manifest of the exact bytes it checked, and C4 accepts a commit only for bytes that the phase which checked them lists (V7).
- **Temporary files** go only under `.tmp/r2/<run>/`. They are never edited in place, overwritten or removed.
- **Labels:** every check carries one.
- **The UI test change:** `ProofSmokeUITests.swift` is an R2 file, so P-07 doesn't apply. Its assertions stay, and assertions and attachments are only added.

## 6. Affected files

| Step | File | Operation |
|---|---|---|
| 1, 73 | `docs/VERIFICATION-SCENARIOS.md` | record M1-8c, then M1-8d |
| 3 | `Apps/Proof/App/ProofAccessibilityID.swift` | add |
| 4 | `Apps/Proof/Results/ProofBundleFingerprint.swift` | add |
| 5 | `Apps/Proof/Results/ProofBuildIdentity.swift` | add |
| 5a | `Apps/Proof/Results/ProofCellCheck.swift` | change |
| 5b | `Apps/Proof/Nearby/ProofFaultInjection.swift` | change |
| 5c | `Apps/Proof/Nearby/ProofEchoOutcome.swift` | add |
| 5d | `Apps/Proof/Nearby/ProofRefusalEvidence.swift` | add |
| 5e | `Apps/Proof/Nearby/ProofSessionIdentity.swift` | add |
| 5f | `Apps/Proof/Nearby/ProofConnectionFault.swift` | add |
| 5g | `Apps/Proof/Nearby/ProofSessionEnding.swift` | add |
| 5h | `Apps/Proof/Nearby/ProofFrameReader.swift` | add |
| 6 | `Apps/Proof/Results/ProofEvidenceOrigin.swift` | add |
| 7 | `Apps/Proof/Results/ProofEvidenceItem.swift` | add |
| 8 | `Apps/Proof/Results/ProofCellEvaluation.swift` | add |
| 9 | `Apps/Proof/Results/ProofFetchEvaluation.swift` | add |
| 10 | `Apps/Proof/Results/ProofObservationRecorder.swift` | add |
| 11 | `Apps/Proof/Results/ProofEvidenceEntry.swift` | change |
| 12 | `Apps/Proof/Results/ProofResultRecord.swift` | change |
| 12a | `Apps/Proof/Nearby/ProofSessionReport.swift` | change |
| 12b | `Apps/Proof/Nearby/ProofSessionRefusal.swift` | change |
| 12c | `Apps/Proof/Nearby/ProofSessionAuthentication.swift` | change |
| 12d | `Apps/Proof/Keys/ProofDeviceKeys.swift` | change |
| 12e | `Apps/Proof/Nearby/ProofTimedExchange.swift` | change |
| 12f | — | withdrawn (V1): `DesignAParameters.swift` stays unchanged |
| 12g | `Apps/Proof/DesignB/DesignBParameters.swift` | change |
| 12g1 | `Apps/Proof/Certificate/SecureEnclaveTLSKey.swift` | change (one-use trial key) |
| 12g2 | `Apps/Proof/Certificate/ProofIdentityProvisioner.swift` | change (provision and retire that trial identity) |
| 12h | `Apps/Proof/Nearby/ProofSessionRunner.swift` | change |
| 12i | `Apps/Proof/Nearby/ProofNearbyController.swift` | change |
| 12j | `Apps/Proof/Nearby/NWConnectionFrameChannel.swift` | change |
| 12k | `Apps/Proof/Results/ProofSessionEvidence.swift` | add |
| 13 | `Apps/Proof/Results/ProofEvidenceMapping.swift` | change |
| 14 | `Apps/Proof/Results/ProofCellAggregator.swift` | change |
| 15 | `Apps/Proof/Results/ProofFetchCaseEvaluator.swift` | change |
| 16 | `Apps/Proof/App/ProofModel.swift` | change |
| 16a, 16b, 16c | `Apps/Proof/Results/ProofEvidenceMapping.swift`, `ProofCellAggregator.swift`, `ProofFetchCaseEvaluator.swift` | change (each removes the API that step 13, 14 or 15 replaced) |
| 16d, 16e | `Apps/Proof/Nearby/ProofSessionAuthentication.swift`, `ProofSessionRefusal.swift` | change (removing the old `run`, and `refusedByPeer`) |
| 17 | `Apps/Proof/Results/ResultsView.swift` | change |
| 18 | `Apps/Proof/Nearby/NearbyProofView.swift` | change |
| 19 | `Apps/Config/Proof.xcconfig` | add |
| 20 | `.gitignore` | change |
| 21, 22 | `Apps/OwnerVerification/TestPlans/X1-macOS.xctestplan`, `X1-iOS.xctestplan` | add |
| 23 | `Apps/project.yml` | change |
| 24 | `Apps/OwnerVerification/Shared/ProofSmokeUITests.swift` | change |
| 25 | `Apps/OwnerVerification/TestPlans/X1.xctestplan` | remove |
| 26 | `Harness/Sources/LisaVerifyKit/VerifyResultRecord.swift` | change |
| 27 | `Harness/Sources/LisaVerifyKit/VerifyRun.swift` | change |
| 28 | `Harness/Sources/LisaVerifyKit/X1LaunchTarget.swift` | add |
| 28a | `Harness/Sources/LisaVerifyKit/VerifyCase.swift` | change |
| 29 | `Harness/Sources/LisaVerifyKit/VerifyPairSession.swift` | change |
| 30 | `Harness/Sources/lisa-verify/PairSessionCommand.swift` | change |
| 31 | `Harness/Sources/LisaVerifyKit/VerifyAttempt.swift` | add |
| 32 | `Harness/Sources/lisa-verify/AttemptCommand.swift` | add |
| 33 | `Harness/Sources/LisaVerifyKit/VerifyBundleFingerprint.swift` | add |
| 34 | `Harness/Sources/LisaVerifyKit/VerifyAppleEvidence.swift` | add |
| 35 | `Harness/Sources/LisaVerifyKit/VerifyRunStore.swift` | change |
| 36 | `Harness/Sources/LisaVerifyKit/X1TestPlanWatch.swift` | add |
| 37 | `Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift` | add |
| 38 | `Harness/Sources/LisaVerifyKit/VerifyTestRunFile.swift` | add |
| 39 | `Harness/Sources/lisa-verify/AttachBuildCommand.swift` | add |
| 40 | `Harness/Sources/LisaVerifyKit/ApplePreflightX1.swift` | add |
| 41 | `Harness/Sources/lisa-verify/AppleToolRunner.swift` | add |
| 42 | `Harness/Sources/lisa-verify/PreflightCommand.swift` | change |
| 43 | `Harness/Sources/LisaVerifyKit/VerifyXcresultSummary.swift` | add |
| 43a | `Harness/Sources/LisaVerifyKit/X1BundleAttribution.swift` | add |
| 44 | `Harness/Sources/lisa-verify/ReadXcresultCommand.swift` | add |
| 45 | `Harness/Sources/lisa-verify/RecordGenerationCommand.swift` | add |
| 46 | `Harness/Sources/lisa-verify/AssumptionCommand.swift` | add |
| 46a | `Harness/Sources/lisa-verify/ImportDiagnosticsCommand.swift` | change |
| 46b | `Harness/Sources/lisa-verify/ObserveCommand.swift` | change |
| 47 | `Harness/Sources/LisaVerifyKit/X1RunSetup.swift` | add |
| 48 | `Harness/Sources/lisa-verify/HarnessInfo.swift` | change |
| 49 | `Harness/Sources/lisa-verify/RunCommand.swift` | change |
| 49a | `Harness/Sources/LisaVerifyKit/X1CLIPipeline.swift` | add |
| 49b | `Harness/Sources/lisa-verify/X1StatusCommand.swift` | add |
| 50 | `Harness/Sources/lisa-verify/X1CLICommand.swift` | add |
| 51 | `Harness/Sources/lisa-verify/QuickstartCommand.swift` | change |
| 52 | `Harness/Sources/lisa-verify/LisaVerifyCommand.swift` | change |
| 53a | `Harness/Sources/LisaVerifyKit/X1DesignAProbe.swift` | add |
| 53 | `Harness/Sources/LisaVerifyKit/VerifyX1Credit.swift` | add |
| 54 | `Harness/Sources/LisaVerifyKit/VerifyReport.swift` | change |
| 55 | `Harness/Sources/lisa-verify/ReportCommand.swift` | change |
| 56 | `Harness/Sources/LisaVerifyKit/VerifyRedactor.swift` | change |
| 57 | `Harness/Sources/LisaVerifyKit/VerifyX1Return.swift` | add |
| 58 | `Harness/Sources/LisaVerifyKit/VerifyRedactedExport.swift` | change |
| 59 | `Harness/Sources/lisa-verify/ExportCommand.swift` | change |
| 60 | `Harness/Sources/LisaVerifyCases/X1Catalogue.swift` | change |
| 61 | `Harness/scripts/x1-start-try.sh` | add |
| 63 | `Harness/docs/SETUP-APPLE.md` | change |
| 64 | `Harness/docs/RESULTS.md` | change |
| 65 | `Harness/docs/PAIRED-SESSIONS.md` | change |
| 66 | `Harness/README.md` | change |
| 67 | `Harness/config/owner-verify.example.json5` | change |
| 68 | `Harness/docs/CASES.md` | change (regenerated) |
| 70, 71, 72 | `docs/DECISIONS.md` | record D-77, then D-78, then D-79; three versions, each checked before its commit |
| 74 | `docs/REQUIREMENTS-MATRIX.md` | record |
| 75 | `R2-CHECKPOINT.md` | record |

**Unchanged on purpose:**
- `plans/R2.md`, both entitlements files, `Package.swift` and `Package.resolved`;
- `ProofNearbyConfiguration.swift`, with `ProofDesign` staying where it is (G9). It has no imports, and neither has `DesignAPSKSuites.swift` (whose `tls_ciphersuite_t` appears only in comments). Both compile on Linux as they are. `ProofFaultInjection.swift` and `ProofCellCheck.swift` change (steps 5a, 5b) and still have no imports;
- `E2ModuleSmokeCheck.swift`, `ApplePreflight.refusals` and `ProofResultStore.swift`.

**One deliberate duplication:** the fingerprint, in steps 4 and 33. C1.3's F4 executes both.

**Step numbers** are revision 6's, so earlier cross-references hold. New steps are lettered (5a–5h, 12a–12k including 12g1 and 12g2, 16a–16e, 28a, 43a, 46a, 46b, 49a, 49b, 53a), committed after their numbered neighbour except for 53a, which immediately precedes its consumer 53; within 5a–5h, in the order 5a, 5b, 5c, 5e, 5f, 5g, 5d, 5h, each after what it uses (V7). Step 12f is withdrawn (V1). Steps 35, 36, 41, 47 and 48 keep their numbers and their places in the text, but are committed right after step 27, before their first callers (U9).

## 7. Steps

### A. Record attempt 2, and keep HEAD's binary

1. `record: docs/VERIFICATION-SCENARIOS.md`: **M1-8c X1 attempt 2**, §2 row by row, the causes with their confidence, the keychain-group observation, and what wasn't returned. C0 checks this exact version before its commit.
2. **CH:** with the tree clean at HEAD, run `swift build --scratch-path .build/r2-run`, then copy `.build/r2-run/out/Products/Debug-linux-x86_64/lisa-verify` into `.tmp/r2/<run>/x1/head-binary/`, with its SHA-256.

### B. Code: every file edited, then C1 and CR, then one commit per file in this order

CR (§8) builds every intermediate tree of this order before the first commit.

**Every commit compiles (new, J1).** A changed declaration keeps its existing callers compiling: new fields and parameters get defaults, and a replaced API stays beside its replacement until its last caller has moved, then goes in a commit of its own (steps 16a–16c). If CR fails at a step, the order or the compatibility is corrected, and CR runs again from the start.

**Each version is kept (L7; changed, U9).** Every version a step commits is saved, write-once, as `x1/versions/step-<n>/v<j>/<path>` the moment it is authored. A corrected version is saved as the next `v<j>`, and nothing saved is ever edited. A file changed by two steps has a saved version for each: steps 13–15 and 12c hold both the old and the new functions, and steps 16a–16d don't hold the old ones; 12b and 16e likewise. The working tree ends with the later version. Each CR attempt `k` writes a new manifest, `x1/versions/manifest-<k>.tsv`, naming the version every step uses, with its SHA-256; the commits use the manifest of the CR attempt that passed. Each commit copies its step's version into the working tree, checks its SHA-256, and stages exactly that file.

**Manifests per phase (new, V7).** Every phase that checks files writes, once and never again, a manifest of the exact bytes it checked, with each file's SHA-256 and the checks it ran on them: C1's of the final versions (`x1/manifests/C1-<k>.tsv`), CR's of each step's version (`x1/versions/manifest-<k>.tsv`), C2's of the documents, and C3's of each record version. A rerun writes the next `k`. C4 accepts a commit only for bytes that the phase which checked them lists, and a final version also needs C1's newest manifest to list it. If a CR correction changes a final version, full C1 runs again on the new bytes and writes the next manifest before any commit (CR item 6). Each C1 attempt allocates a fresh `x1/c1-<k>/` for fixture packages, source copies, derived inputs, binaries, mutations, exports and logs. Refuse an existing root. The full passing manifest includes every final source digest and links the inputs and result of every required check. On changed final bytes, rerun full C1 in the new root. CR and C1 counters are independent. The passing CR records the exact passing C1 manifest path and digest.

**Shared checks before their callers (new, U9).** A step that adds a check or helper is committed before the first step that calls it. Steps 35, 36, 41, 47 and 48 are therefore committed right after step 27, ahead of steps 30, 32, 39, 42, 44 and 46, which call them; their text stays in place below. Two later integrations are concrete steps: step 60's catalogue fills the pairing that step 29 checks (until then `pair-session` refuses X1 cells for want of one), and step 52 registers every new command at once.

**The app and the project**

3. `add: Apps/Proof/App/ProofAccessibilityID.swift`: the identifiers `runContextHeader`, `runIDField`, `harnessNonceField` and `buildIdentityText`.
4. `add: Apps/Proof/Results/ProofBundleFingerprint.swift`: D-78 item 2. It is portable.
5. `add: Apps/Proof/Results/ProofBuildIdentity.swift`: the identity file and the fingerprint, each read once.

**Steps 5a–5h,** committed after step 5 and before step 6, in the order 5a, 5b, 5c, 5e, 5f, 5g, 5d, 5h, so that each comes after what it uses (changed, V7):
- **5a.** `change: Apps/Proof/Results/ProofCellCheck.swift` (H1; changed, J1): a new case `unenrolledOperationKeyRefused` (`unenrolled-operation-key-refused`), in `required(for:)` for each design. `unenrolledRefused` keeps its name and its raw value `unenrolled-identity-refused`, now for the unenrolled identity only, so `ProofFaultInjection.swift` still compiles. A second new case, `oversizeHeaderRefused` (`oversize-header-refused`), is required for each design too (L2).
- **5b.** `change: Apps/Proof/Nearby/ProofFaultInjection.swift` (H1): `check` maps `unenrolledOperationKey` to `unenrolledOperationKeyRefused`; `unenrolledIdentity` keeps `unenrolledRefused`; and `oversizeFrameHeader` maps to `oversizeHeaderRefused` instead of `framesWithinBudget` (L2). It still has no imports.
- **5c.** `add: Apps/Proof/Nearby/ProofEchoOutcome.swift` (new, J5): a portable function, with no imports, that classifies a receiver's echo by its frame count and `endedBy`, given the role-conflict code: PASS, FAIL or interrupted (D-79 item 3).
- **5d.** `add: Apps/Proof/Nearby/ProofRefusalEvidence.swift` (L2, U1–U3; changed, V2): a portable function, with no imports, that decides a refusal check from a report's facts. Those are: the kind of entry (injected fault or observed refusal); the fault its connection carried; whether that connection authenticated or completed TLS; its verdict outcome and ending (step 5g, committed before it); and the corroboration keys. It returns PASS, FAIL, nothing decided, or awaiting the peer's corroboration, by D-79 item 3's rules.
- **5e.** `add: Apps/Proof/Nearby/ProofSessionIdentity.swift` (new, U2): a portable protocol for what the session layer needs of this device, its device ID and operation signer, so that `ProofSessionAuthentication` runs on Linux with a software signer.
- **5f.** `add: Apps/Proof/Nearby/ProofConnectionFault.swift` (new, U1): a portable function giving the fault a connection carries, from the configured fault and whether this device dialed the connection (D-79 item 3).
- **5g.** `add: Apps/Proof/Nearby/ProofSessionEnding.swift` (U2; changed, V2, V7): a portable mapping from how a session ended to the report's fields. It names D-79 item 3's five verdict outcomes, the timed exchange's endings, and the transport's failure, as `tls` with its raw status or `transport`. It reads a session-layer refusal by its code text, so it needs nothing from step 12b. The runner and the controller use it (steps 12h, 12i).
- **5h.** `add: Apps/Proof/Nearby/ProofFrameReader.swift` (new, U2): the header-first receive, over a closure that reads exactly `n` bytes. It parses the header with `NearbyFrameHeader.parse`, refusing an oversize or unknown header before reading any payload, then reads exactly the payload the header announced. `NWConnectionFrameChannel` uses it (step 12j), and so does C1.3's in-memory channel, so the refusal before allocation is the same code on both.

6. `add: Apps/Proof/Results/ProofEvidenceOrigin.swift`: D-79 item 1's origin, including the configuration snapshot and the attempt. It is portable.
7. `add: Apps/Proof/Results/ProofEvidenceItem.swift`: the portable protocol the evaluators read.
8. `add: Apps/Proof/Results/ProofCellEvaluation.swift`: `nearbyRecord`'s decisive part, as portable code (changed, H1).
    - **Eligibility.** Match cell, condition, harness role, expected platform, design, nonce and build. Match device-level checks by run, build and device. Require the actual fault on injected entries and local `appliedFault: none` on the receiving endpoint’s observed refusal. Carry eligible direct observations forward for cross-device corroboration. Keep Design A statuses diagnostic. Count exclusions by reason.
    - **Precedence per check:** any eligible FAIL decides, otherwise any eligible PASS, otherwise open. Interrupted entries are listed and never decide. `matching.last?.status` is gone.
    - **`decidedBy`:** each check names the entry that decided it.
    - **No peer needed:** an entry counts whether or not the peer's record exists. Matching the two roles is the harness's job (§12.5).
9. `add: Apps/Proof/Results/ProofFetchEvaluation.swift`: the same for E-1, per subcase within the current attempt and platform, including the owner observation as an entry matched by origin.
10. `add: Apps/Proof/Results/ProofObservationRecorder.swift` (new): the portable recorder.
    - **`begin(origin:, configuration:)`** returns a token.
    - **`deliver(token, make:)`** calls `make` with the token's origin and configuration snapshot, never the live ones. It writes each entry through `sink(token.origin.runID)`.
    - **The sink** is a closure: in the app, `ProofResultStore(runID:)`; in C1.3's test, a file sink with the same layout.
11. `change: Apps/Proof/Results/ProofEvidenceEntry.swift`: an optional `origin`, defaulting to `nil` so the existing initializers compile, and conformance to `ProofEvidenceItem`. Carry the immutable local connection ID, role, actual applied fault, diagnostic layer/status, ready event and trial evidence through the local evidence envelope with compatible optional fields. Missing legacy fields leave the affected evidence unavailable.
12. `change: Apps/Proof/Results/ProofResultRecord.swift`: every new field is an optional `var` with a default, so the memberwise initializers that steps 13–15 still call compile (J1).
    - **The record:** `buildAction`, `productFingerprint`, `ignoredEvidenceEntries` and `attempt`.
    - **`Check`:** `decidedBy` and `ignored` (D-78 item 10).
    - **`pairSession`:** `deviceID`, `peerDeviceIDs` and `timedSessionCode`.

**Steps 12a–12k,** committed after step 12 and before step 13, in this order (L2; extended, U1–U3, V1–V3):
- **12a.** `change: Apps/Proof/Nearby/ProofSessionReport.swift`: optional fields, defaulting to `nil`:
  - immutable local connection ID and network role, actual `appliedFault`, `attemptCode`, `verdictOutcome` and a monotonic `tlsCompleted` latch set at `.ready`;
  - `ending`, `failureLayer` and raw `tlsStatus` independently of the ready latch;
  - `presentedIdentityDigest` for the faulted outbound (A’s configured PSK or B’s one-use leaf-key pin), and observed-refusal kind/key on the receiver. Older absent fields decode as unavailable and give no credit;
  - the timed exchange's endings: completed, refused the peer's oversize header, sent the header, or ended after sending.
- **12b.** `change: Apps/Proof/Nearby/ProofSessionRefusal.swift`: the cases `peerVerdictNegative` (`peer-verdict-negative`), `malformedVerdict` (`malformed-verdict`) and `receiveInterrupted` (`receive-interrupted`). `refusedByPeer` stays until step 16e.
- **12c.** `change: Apps/Proof/Nearby/ProofSessionAuthentication.swift`: a portable `run(on:role:exporter:identity:tlsPeer:appliedFault:)` beside the old one, which stays until step 16d. It takes the exporter's bytes instead of `ProofTLSSessionFacts`, and a `ProofSessionIdentity` instead of `ProofDeviceKeys`. It computes the attempt code before the verdicts, and returns it with any refusal. It throws `peerVerdictNegative` for `verdict [0]`, `malformedVerdict` for a verdict frame holding anything else, `unexpectedFrame` for another frame, and `receiveInterrupted` when the receive ends first; an exchange that authenticates reports `peer-verdict-positive` (V2).
- **12d.** `change: Apps/Proof/Keys/ProofDeviceKeys.swift`: conforms to `ProofSessionIdentity`.
- **12e.** `change: Apps/Proof/Nearby/ProofTimedExchange.swift` (U2, U3):
  - `echo` takes `sendOversizeHeader`, defaulting to `false`: a receiver carrying the fault answers the first echo request with the oversize header, then waits for the connection to end;
  - `drive` refuses an oversize header it receives before allocating, through the channel's header check, and returns its report, with `refusedOversizeHeaderBeforeAllocation`, instead of throwing. That report ends "refused the peer's oversize header", so it records no timing (D-79 item 3; changed, V3);
  - after sending the header itself, `drive` reports "ended after sending", never a refusal by the peer;
  - each report names its ending (completed, refused the peer's oversize header, sent the header, or ended after sending), which D-79 item 3's timing rule reads (V3).
- **12f.** Withdrawn. The PSK selection block runs on the client with the server’s hint. `DesignAParameters.swift` stays unchanged. D-79 item 8 records diagnostics.
- **12g.** `change: Apps/Proof/DesignB/DesignBParameters.swift`. The inbound verify block reports the leaf-key digest only when a leaf exists and its key is absent from the active roster. Use a dedicated, single-trial listener context. Its verify callback can precede an accepted-connection callback. Buffer the direct observation on that context and require exactly one candidate connection before assigning its local ID. If that association is unavailable or ambiguous, leave the trial uncorroborated. A missing leaf, transport error or generic verification failure is insufficient.
- **12g1.** `change: Apps/Proof/Certificate/SecureEnclaveTLSKey.swift`. Add a trial-specific fresh-key factory with a collision-refusing unique proof-only application tag. Keep the existing enrolled and legacy slots compatible. Return a cleanup handle scoped to that exact newly created key.
- **12g2.** `change: Apps/Proof/Certificate/ProofIdentityProvisioner.swift`. Use 12g1 to provision a matching certificate and `SecIdentity` with its own trial label. Return the actual leaf SPKI digest and exact cleanup handle. Use the same SPKI canonicalization as `ProofPeerKeyPin`. Keep identity alive through verification and terminal callbacks. On success, failure, cancellation and recovery clean only that trial’s material, after recording its terminal evidence. On partial provisioning clean what the attempt created. Never delete the enrolled identity. A certificate issued over a reused key has the same SPKI and cannot qualify.
- **12h.** `change: Apps/Proof/Nearby/ProofSessionRunner.swift`:
  - accept actual applied fault and immutable connection context from the controller. Preserve a compile-compatible legacy entry whose missing context is ineligible for fault credit until step 12i wires the caller. Never infer the applied fault from global configuration.
  - it uses step 12c's `run`, with `keys` as the identity;
  - it records `appliedFault`, the attempt code and the ending (step 5g);
  - it passes the oversize fault to `echo` as well as to `drive`.
- **12i.** `change: Apps/Proof/Nearby/ProofNearbyController.swift` (L2; changed, U1, U2):
  - before start, snapshot stable local connection ID, endpoint, network role, origin and actual applied fault. On the first `.ready`, latch and emit the origin-bound acceptance event before scheduling the runner, independently of TLS facts/exporter success. Merge updates by local ID without clearing the latch;
  - preserve terminal TLS statuses or transport cause on both network roles. Record A’s configured identity digest on its faulted dial;
  - use one fresh unrostered B leaf key for exactly one outbound connection to the designated listener. Suppress automatic/retry dials for the trial and retire the credential after use. Failure to provision or isolate leaves the result uncorroborated;
  - pass the receiving verify observation’s captured trial origin, local ID, actual fault and refused pin through `onIdentityRefused` to `ProofModel` (step 16). Design A has no such callback.
- **12j.** `change: Apps/Proof/Nearby/NWConnectionFrameChannel.swift`: `receive()` uses `ProofFrameReader` (step 5h), keeping its idle timer.
- **12k.** `add: Apps/Proof/Results/ProofSessionEvidence.swift` (new, V3, V7): the portable core of the session mapping. From a session report, its applied fault and the configuration snapshot, it produces evidence drafts: the check, its status, the observed text, the kind of entry (injected fault or observed refusal) and the corroboration key. It applies `ProofRefusalEvidence`, `ProofEchoOutcome` and D-79 item 3's timing rule, and comes after step 12a, whose report fields it reads. Step 13's mapping wraps each draft in a `ProofEvidenceEntry` with its origin, and C1.3 executes this file on Linux.

13. `change: Apps/Proof/Results/ProofEvidenceMapping.swift`: a new function beside each existing one, taking the origin and configuration snapshot it is given and reading no live context. The old functions stay until step 16a (J1).
    - **Session reports** go through `ProofSessionEvidence` (step 12k), the same code C1.3 executes. The echo (J5), the refusals (U1–U3, V2) and the timing rule (V3) are decided there; this file only wraps each draft with its origin.
    - A Design B verify callback with local fault `none` yields an observed refusal pending a qualified one-use pin match. Keep the outbound `.ready` event independent of the runner’s ending. Oversize refusal comes from the reader. The peer’s sent entry corroborates it. `frames-within-1-mib-budget` keeps only the full 1 MiB frame.
14. `change: Apps/Proof/Results/ProofCellAggregator.swift`: a new `nearbyRecord` taking the origin calls `ProofCellEvaluation`, and its record carries the new fields, including each check's `decidedBy` and `ignored`. The old `nearbyRecord`, with its `matching.last?.status` (`:24`), stays until step 16b.
15. `change: Apps/Proof/Results/ProofFetchCaseEvaluator.swift`: a new `record` taking the origin calls `ProofFetchEvaluation`. The old one, with its `matching.last?.status` (`:39`), stays until step 16c.
16. `change: Apps/Proof/App/ProofModel.swift`
    - **Through the recorder:** `startNearby()`, `runFetch`, `runE2()`, `recordPromptObservation()` and the fetch owner-observation setter.
    - **The callbacks:** the controller's callbacks and the fetch's continuation use only their token.
    - **`ownerObservations`** becomes a display cache keyed by run, build, case and attempt. Finish reads entries, never the cache.
    - **The lock** while measuring.
    - **`runE2()`:** no silent return.
    - **The controller's `onIdentityRefused`** goes through the recorder, like every observation (U2). Bind the `.ready` and refusal callbacks to immutable connection/trial context. Remove the model’s cached `provision(.unenrolled)` from the controlled B path and use the one-dial controller. Preserve enrolled provisioning. Expose the designated direction and completion/block reason to the owner.

**Steps 16a–16e,** committed after step 16 and before step 17, each once nothing calls what it removes (J1; extended, U2):
- **16a.** `change: Apps/Proof/Results/ProofEvidenceMapping.swift`: removes the functions that take a live context.
- **16b.** `change: Apps/Proof/Results/ProofCellAggregator.swift`: removes the old `nearbyRecord`.
- **16c.** `change: Apps/Proof/Results/ProofFetchCaseEvaluator.swift`: removes the old `record`.
- **16d.** `change: Apps/Proof/Nearby/ProofSessionAuthentication.swift`: removes the old `run`, which nothing calls since step 12h.
- **16e.** `change: Apps/Proof/Nearby/ProofSessionRefusal.swift`: removes `refusedByPeer`, which nothing raises since step 16d.

17. `change: Apps/Proof/Results/ResultsView.swift`: "This build"; the identifiers; the E-2 button and its outcome; the locked fields while measuring.
18. `change: Apps/Proof/Nearby/NearbyProofView.swift`: Design, Suites, Fault and Harness role are locked while running. For a controlled B trial, expose the designated dial/listen direction, arm it once with the current nonce, then show completed or uncorroborated. A second attempt requires a fresh key. Freeze these controls once armed.
19. `add: Apps/Config/Proof.xcconfig`: `LISA_PROOF_COMMIT =`, then `#include? "ProofCommit.local.xcconfig"`.
20. `change: .gitignore`: adds `Apps/Config/ProofCommit.local.xcconfig`.
21. `add: Apps/OwnerVerification/TestPlans/X1-macOS.xctestplan`.
22. `add: Apps/OwnerVerification/TestPlans/X1-iOS.xctestplan`.
23. `change: Apps/project.yml`: LisaProof's xcconfig, the identity script, the identifier file in both UI test targets, and the scheme's two plans.
24. `change: Apps/OwnerVerification/Shared/ProofSmokeUITests.swift`: revision 5's test, plus:
    - **`lifetime = .keepAlways`** on `lisa-proof-app-build`, `lisa-proof-commit` and `lisa-proof-expansion-target`, set before each `add(_:)`. XCTest's default deletes attachments when a test passes (A-16).
    - **The failure diagnostics** keep their `.keepAlways`.
25. `remove: Apps/OwnerVerification/TestPlans/X1.xctestplan`.

**The harness**

26. `change: Harness/Sources/LisaVerifyKit/VerifyResultRecord.swift`: the fields of step 12, with defaults. Decode optional connection/trial evidence and preserve the run’s local joins through imports. Older records lacking these facts cannot establish a new refusal or create a decisive event.
27. `change: Harness/Sources/LisaVerifyKit/VerifyRun.swift`: the `x1` block. Steps 35, 36, 41, 47 and 48 follow it in the commit order (U9).
28. `add: Harness/Sources/LisaVerifyKit/X1LaunchTarget.swift`: the one mapping, printed by `preflight`, `pair-session` and `x1-cli`.

**Step 28a,** committed after step 28 and before step 29:
- **28a.** `change: Harness/Sources/LisaVerifyKit/VerifyCase.swift` (new, L1): an optional `pairing` (the devices, in order, and the condition), as an `init` parameter defaulting to `nil`. Step 60's catalogue fills it for every nearby cell.

29. `change: Harness/Sources/LisaVerifyKit/VerifyPairSession.swift`: `design`, as an `init` parameter defaulting to `nil`, so `PairSessionCommand` compiles until step 30 (J1); and the case's `pairing` (L1). When the case has one, the devices and condition must equal it, order included; otherwise the session is refused, naming the cell's pair and condition ("OV-NEAR-MI-01 is mac,iphone under shared-wifi"), and nothing is issued.
30. `change: Harness/Sources/lisa-verify/PairSessionCommand.swift`
    - **`--design A|B`** is required for an X1 case.
    - **`--run`** is required for an X1 case, and the run must have an `x1` block. Without them the command refuses, with "X1 needs `--run <run-id>` from the start script (§9.1)", and creates nothing.
    - **The pair and condition (new, L1)** come from the catalogue's case. For an X1 cell, `--devices` and `--condition` may be left out; if given, they must equal the cell's. The printed roles follow the catalogue's order, the first device sending.
    - `OV-NEAR-PROBE-A-01`, `OV-NEAR-PROBE-A-02` and `OV-NEAR-PROBE-A-03` take `--design A` only and print both endpoints’ configurations and distinct connection minima (D-79 item 8).
    - **Other paired cases** behave as today.
31. `add: Harness/Sources/LisaVerifyKit/VerifyAttempt.swift`: E-1's attempt nonces (`attempts.jsonl`, append-only).
32. `add: Harness/Sources/lisa-verify/AttemptCommand.swift`: `attempt <run-id> <case> --device <mac|iphone|ipad>`, for E-1 cases. It prints a fresh nonce to enter in the Results tab's nonce field.
33. `add: Harness/Sources/LisaVerifyKit/VerifyBundleFingerprint.swift`.
34. `add: Harness/Sources/LisaVerifyKit/VerifyAppleEvidence.swift`: the record kinds, each with a verdict, its reasons and its facts:
    - build (successful, failed, blocked or unresolved);
    - `x1-cli`'s action record;
    - preflight;
    - smoke (passed, failed, crashed, mismatch or unresolved-tooling);
    - generation;
    - test-plan watch;
    - assumption, including the repair disposition.
35. `change: Harness/Sources/LisaVerifyKit/VerifyRunStore.swift`: `apple-evidence.jsonl`, `attempts.jsonl` and `local-sensitive.json`, as generic JSON-lines files, so it needs nothing from a later step. Committed right after step 27 (U9).
36. `add: Harness/Sources/LisaVerifyKit/X1TestPlanWatch.swift` (new), committed right after step 35 (U9). It defines its own sample record, which step 34's record kinds include.
    - **On every X1 command:** each X1 command computes the two test plans' git blob IDs itself (SHA-1 over `blob <length>`, a zero byte and the content) and compares them with HEAD's (`git rev-parse HEAD:<path>`). It runs no `git hash-object` (J3).
    - **What it records:** a watch record, `{at, command, changed, clean}`: the plans' state, and whether `git status --porcelain` showed the checkout clean at that command (new, L6). A repaired plan shows up at the next command if it is still repaired then.
    - **Where it samples (new, U8):** at `run`'s X1 setup, `record-generation`, `attach-build`, the strict `preflight`, `read-xcresult`, each step of `x1-cli`, `pair-session`, `attempt`, `assumption`, `import-diagnostics` and `observe` on an X1 run, `report` and `export`. Each samples the run's recorded checkout, wherever the command runs from.
    - **What it can't see (H5; changed, U6):** a repair made, used and restored between two harness commands. For the properties D-78 item 15 lists, each action's artifacts cover that (steps 38, 43); for every other option, only the owner's repair declaration does (step 46).
37. `add: Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift`: judges a log, as revision 5, plus:
    - **Failed logs (D-78 item 5):** an xcodebuild log with a non-zero exit status or `** … FAILED **`, or a window export whose last line starts "Build failed", is classified as a compile or link failure or a failure outside compiling. The first errors are kept as repository-relative `file:line`.
    - For sparse iPhone and iPad logs use D-78 items 5 and 7. An exact CLI receipt supplies its recorded destination even with no invocation echo. Hand-attached xcodebuild needs the printed destination if identity device fields are empty. A window export with those fields empty stays blocked.
    - Determine ownership, destination and class separately. Apply the exact receipt and conflict rules before path-based ownership. Determine failure class from the content.
38. `add: Harness/Sources/LisaVerifyKit/VerifyTestRunFile.swift`
    - **The plan check:** as before.
    - **The folder (changed, L3):** the file must sit in `Build/Products/`, the parent of the configuration folder that holds the log's `CodeSign …/LisaProof.app`, under the build's `--derived-data` folder (D-78 item 14).
    - **Its reach:** it is used for plan resolution only.
    - **The action's plan evidence (H5, U6; changed, V5):** the properties D-78 item 15 lists for a `.xctestrun`, each compared with the expected value that item names, after its normalization, and recorded as `matches`, `differs` or `unavailable`. A plan edited in one of them before the build, and restored later, shows here; an edit to any other option doesn't.
39. `add: Harness/Sources/lisa-verify/AttachBuildCommand.swift`: `attach-build <run-id> <case> --log <file> --derived-data <dir> [--exit-status <n>] [--device <UDID>]` (changed, J7).
    - **Finding the products (changed, L3):** the harness takes the product from the log's `CodeSign …/LisaProof.app` path, which must lie under `--derived-data`, wherever Xcode nested it (A-14). It looks for the `.xctestrun` in `Build/Products/`, the parent of the product's configuration folder (D-78 item 14), and needs exactly one there for the case's plan; none or several is a refusal that lists them. The owner types no glob.
    - **This try (L3, U5; changed, V5):** `--derived-data` must lie in the device's own folder inside this run's try folder. The log gets D-78 item 5's three findings alone, and an accepted build also needs its identity line (item 13).
    - **The fingerprint at attachment (new, L3):** for an accepted build it computes the product's fingerprint (D-78 item 2) and stores it in the build record.
    - **A failed build** needs no product and no `.xctestrun`.
    - **One build per device per run:** a second is refused.
    - **What it records:** the test-plan watch; the DerivedData folder, in `local-sensitive.json` and never exported; and, on the Mac, the `-showTestPlans` list.
    - **`paths.sh` (new, J7):** for an accepted build it writes `paths.sh` beside the log, refusing an existing one. It holds one line, `APP='<the product>'`, in POSIX single quotes, for the next commands.
    - **It exits non-zero** for a failed, blocked or refused build, after recording it.
    - **Blocked, unresolved or refused** logs are kept as diagnostics. They aren't the device's build, but the device takes no other build in that run.
40. `add: Harness/Sources/LisaVerifyKit/ApplePreflightX1.swift`: D-78 item 8's nine checks, each with its recorded reason.
41. `add: Harness/Sources/lisa-verify/AppleToolRunner.swift`, committed right after step 36, before `attach-build` uses it (U9).
42. `change: Harness/Sources/lisa-verify/PreflightCommand.swift`
    - **Bare, generic and push paths:** as HEAD.
    - **`--run --case [--device]`:** the strict verdict. It refuses until the case's build is attached, and records the test-plan watch.
43. `add: Harness/Sources/LisaVerifyKit/VerifyXcresultSummary.swift`: judges a bundle (A-7). It classifies the run as:
    - **passed:** both tests passed, no system failure, and the three attachments present and matching;
    - **failed:** a test failed, a system failure occurred, or a passing run lacks an attachment;
    - **crashed:** the runner ended before the tests completed. Attachments may be absent.

    **A passed run** is accepted when its app-build attachment names the run's accepted build for that device with a ready preflight, **qualified or not yet**.

    **Which action a bundle belongs to** is step 43a's job.

    **The plan evidence (H5, U6; changed, V5):** the properties D-78 item 15 lists for a bundle, the tests run included, each compared with the expected value that item names, after its normalization.

    **The start time (new, U4):** the bundle's own record of when its test action started (A-20), kept as `startedAt`.

**Step 43a,** committed after step 43 and before step 44:
- **43a.** `add: Harness/Sources/LisaVerifyKit/X1BundleAttribution.swift` (new, J8): finds and attributes a device's result bundles.
  - **The device's folders:** the accepted build's DerivedData `Logs/Test`, and `x1-cli`'s `results/` folder for that device.
  - **Each bundle** is recorded once, by its identifier (A-20) or else a SHA-256 over its `Info.plist` and database; a copy of a recorded bundle counts as recorded. Bundles are taken in the order of their start times.
  - **An unreadable bundle (new, L4),** such as one truncated on disk, is recorded once too: as `unresolved-tooling`, `attribution: location`, plan state `unavailable`, identified by its path in the device's folder and a SHA-256 over its file names and sizes. Its reference time is the bundle's start if its metadata reads, and otherwise when it was first found (U4). A rescan doesn't list it as unread again. If the same bundle later reads whole, its readable record replaces the unreadable one.
  - **Attribution:** a bundle in the device's folders whose destination and plan are the device's, and whose app-build attachment, when present, names the run's build, is that build's run: `attribution: app-build`, or `location` for a crash without attachments. One that tested another build or destination is recorded as `mismatch`.
  - **Unread bundles:** every bundle in the device's folders not yet recorded is listed, for `report` and `export` (steps 54, 59).

44. `add: Harness/Sources/lisa-verify/ReadXcresultCommand.swift` (changed, J8). It needs a ready preflight for the case, and has three forms:
    - **`read-xcresult <run-id> <case>`** (the window path) records every unread bundle in the device's folders, oldest first (step 43a). With none, it says "nothing to record" and exits 0.
    - **`… --xcresult <path>`** (`x1-cli`) reads one bundle, which must lie in the device's folders. A path elsewhere is refused as "unrelated bundle", a recorded one as "already recorded", and a glob that expands to several paths is refused. A refusal records nothing.
    - **`… --no-bundle --observed "…"`** (new) records a window test action that ended without a bundle, as `unresolved-tooling` with `attribution: owner-observed` and plan state `unavailable` (L4), and the owner's note: at most 500 characters, exported redacted and cut to 280, as in step 46. Its reference time is when it was recorded (`reportedAt`), and only a pass whose bundle started after that time can resolve it (step 53, U4). Record it before running the next test action.
    - **What it records:** each outcome (passed, failed, crashed, mismatch or unresolved-tooling) against the run's build for that device, and the test-plan watch.
    - **Its status:** it exits 0 when everything it recorded is an accepted passed run, which is "pending qualification" until the self-check arrives. Otherwise it exits non-zero.
45. `add: Harness/Sources/lisa-verify/RecordGenerationCommand.swift` (new): `record-generation <run-id>`, run right after `xcodegen generate`. It records the generation record: `xcodegen --version`, the porcelain status, the test plans' hashes against HEAD's, and the time.
46. `add: Harness/Sources/lisa-verify/AssumptionCommand.swift` (new): for what only the owner can observe.
    - **`assumption <run-id> <S-1…S-5> --status held|not-held --observed "…"`:** the sheet's assumptions. `--observed` is required for `not-held`, at most 500 characters. It is kept in full in the run store, and exported redacted (step 56) and cut to 280 characters, with `truncated` set (H5).
    - **`assumption <run-id> test-plans --status not-repaired|repaired [--observed "…"]` (new, H5):** the owner's per-try repair disposition, given once before export. `repaired` needs `--observed`. A second disposition is refused.

**Steps 46a and 46b,** committed after step 46 and before step 49, since steps 47 and 48 are committed early (new, U8):
- **46a.** `change: Harness/Sources/lisa-verify/ImportDiagnosticsCommand.swift`: on an X1 run, it refuses a run for which `setupComplete` is false, refuses a file whose records name another run, and samples the checkout (step 36). Imports into other runs behave as today.
- **46b.** `change: Harness/Sources/lisa-verify/ObserveCommand.swift`: on an X1 run, the same `setupComplete` check and sample. An observation of an X1 case is kept as a note that decides nothing (R1). Other runs behave as today.

47. `add: Harness/Sources/LisaVerifyKit/X1RunSetup.swift`, committed right after step 41 (U9): D-78 item 9's checks, as pure functions. They include the try registration and the claim that `run` makes (D-78 item 16, U7); `setupComplete`, the one predicate the writer guards, `export`, X8 and the sign-off use (L6, U8, V6); and the reading of the ledger, the claims and the interruption states that registration, `x1-status` and export share.
48. `change: Harness/Sources/lisa-verify/HarnessInfo.swift`, committed right after step 47 (U9): `lisa-verify 2 (R2 M1, D-78, D-79)`, `headCommit()`, and the `git status` and `git rev-parse` reader the X1 commands share.
49. `change: Harness/Sources/lisa-verify/RunCommand.swift`
    - **X1 setup** applies whenever a device run's selection holds any X1 case, whatever selected it: `--session`, `--area` or `--case`.
    - **`--try <folder>` (new, L6)** is required for such a run. The folder must exist, hold the start script's `invocation` file, and appear in its try root's ledger with that invocation's `start` entry. Without it, `run` refuses with "X1 runs start with x1-start-try.sh (§9.1)" and writes nothing.
    - **The claim (new, U7):** with `--try`, `run` claims the try's one run (D-78 item 16). A replay, a second `run` at once, or one after the invocation has ended is refused, naming the claimed run.
    - **`--dry-run`** makes the same checks, `--try` and registration included, claims nothing and writes nothing.
    - **`--run-id-file <file>` (new, J7)** writes the new run's ID to a new file, refusing an existing one, for the start script.

**Steps 49a and 49b,** committed after step 49 and before step 50:
- **49a.** `add: Harness/Sources/LisaVerifyKit/X1CLIPipeline.swift` (new, J10): `x1-cli`'s sequence and its failure handling, over an `X1Tools` protocol (build, test and read a bundle) and a run store. Step 50 adapts the real tools to it. The kit tests S10, S11 and B11 drive it with fakes and a synthetic store.
- **49b.** `add: Harness/Sources/lisa-verify/X1StatusCommand.swift` (new, V6): `x1-status --try <folder>` reports a try's recorded state from the ledger, the claim and the run: complete; or which interruption state of D-78 item 16 it is in, with its run if one exists. For a complete setup whose `env.sh` is missing, it writes it from the recorded state. For an incomplete one with a run, it prints §9.5's diagnostic export command. It writes nothing else, and it is the owner's recovery tool (§9.1). For an incomplete readable X1 run print a shell command that enters the recorded worktree, selects the recorded harness home and CLI, and exports the claimed run to a new file under the actual try folder. Shell-quote every argument, including embedded apostrophes. A partial directory without readable `run.json` has no export command.

50. `add: Harness/Sources/lisa-verify/X1CLICommand.swift` (new): `x1-cli <run-id> <mac|iphone|ipad> --try <dir> [--udid <UDID>] [--tests-only]`, the command-line path in one command, through step 49a's pipeline. `--tests-only` runs steps 4–5 again against the run's accepted build for the device, whether built in the window or by `x1-cli`. It writes a new bundle and log as `<dir>/<device>/results/test-<k>.*`, with the next unused `k`, and changes nothing already there. It is refused without an accepted build and a ready preflight.
    - **The folder:** without `--tests-only`, it creates `<dir>/<device>`, and refuses if it exists.
    - **The steps,** in order:
      1. `xcodebuild build-for-testing` into `<dir>/<device>/dd`, logged to a new file;
      2. `attach-build … --derived-data <dir>/<device>/dd`;
      3. `preflight`;
      4. `xcodebuild test-without-building`, with `-resultBundlePath <dir>/<device>/results/test-1.xcresult`;
      5. `read-xcresult`.
    - **The action record.** Before launch, record the run, build action, device/case, exact destination and canonical new log path. After exit, finalize the receipt with the log’s SHA-256 before attachment on success or failure. Only an exact finalized receipt grants `x1-cli` ownership under D-78 item 5.
    - **A failed test action (changed, H4):** when step 4 exits non-zero, `x1-cli` still runs step 5 on the bundle path it named, if a readable bundle is there, and records the run as `failed` or `crashed`. Only then does it stop.
    - **No readable bundle:** it records a smoke record with `outcome: unresolved-tooling`, `attribution: x1-cli`, plan state `unavailable`, the command line, the exit status and the bundle path's state (absent or unreadable). That differs from `failed`, which is an observed test failure. An unreadable bundle at that path is recorded as step 43a records one, so a rescan doesn't list it as unread (L4). The record's reference time is the invocation's end (U4).
    - **On the first failure,** it records the failure, writes `<dir>/<device>/FAILED` with the step and status, stops, and exits non-zero.
    - **Recovery:** a later `mkdir` refusal never touches the earlier folder.
51. `change: Harness/Sources/lisa-verify/QuickstartCommand.swift`: the "first owner session" lines become:
    - §9.1's checked line, with this checkout's HEAD in place of `<commit>` (L5);
    - after completing the three builds and roster setup on the owner sheet, start N-1 with `swift run lisa-verify pair-session OV-NEAR-PROBE-A-01 --design A --run "$RUN"` from the recorded worktree.
52. `change: Harness/Sources/lisa-verify/LisaVerifyCommand.swift`: registers the new commands.
- **53a.** `add: Harness/Sources/LisaVerifyKit/X1DesignAProbe.swift`. Commit this evaluator immediately before step 53. It accepts catalogue case metadata and imported observations as inputs and depends only on earlier types. Apply D-79 item 8 and return `waiting`, `inconclusive`, `diagnostic-pattern-observed` or `tls-completed-unenrolled`, with counts by case, endpoint and role, and observed statuses. Only the last outcome calls for one real-cell confirmation.

53. `add: Harness/Sources/LisaVerifyKit/VerifyX1Credit.swift`. Implement §12’s qualified build, catalogue, pair, condition, endpoint and attempt checks, the smoke unread-bundle and time-resolution rules, §13 dispositions, coverage and other tries. Accept catalogue cases from the caller. Read both endpoints’ imported evidence for D-79 items 3–4 with required corroboration and oversize directions. Evaluate qualified decisive N-1 failures across the run’s matching issued cell nonces before folding ordinary current-attempt results. Use step 53a for the separately reported probe diagnostic. The probe result alone changes no real-cell or design verdict.

54. `change: Harness/Sources/LisaVerifyKit/VerifyReport.swift`: X1 owner cases through `VerifyX1Credit`, rescanning each device's folders for unread bundles (step 43a). Every other case as today. Report setup using the shared five-fact classifier. An incomplete readable X1 run is diagnostic and cannot show sign-off eligibility.
55. `change: Harness/Sources/lisa-verify/ReportCommand.swift`.
56. `change: Harness/Sources/LisaVerifyKit/VerifyRedactor.swift`. Apply the sensitive register, path, signing, device and other 40-hex identifier rules. Keep pins and pin digests local, including free text.
57. `add: Harness/Sources/LisaVerifyKit/VerifyX1Return.swift`. Implement §11’s named fields and evidence dispositions. Scope device details to their own device before rendering.
58. `change: Harness/Sources/LisaVerifyKit/VerifyRedactedExport.swift`. Emit version 2.
    - Use a fresh, typed alias map for each export, shared by `results[]` and all `x1` fields. Cover device and peer IDs, nonces including `decisiveFailure.nonce`, attempts, session codes, and any exported trial/connection identifiers. Omit local join keys. Carry numeric OSStatus values and aggregate counts as observations. §11.2 defines the projection.
    - **The existing export function** keeps its signature, with the new scope as a parameter defaulting to the whole run, so `ExportCommand` compiles until step 59 (J1).
59. `change: Harness/Sources/lisa-verify/ExportCommand.swift`
    - **`--device`** scopes the export.
    - **The checkout** is sampled at export (step 36).
    - **Every readable initialized X1 run exports.** Recognize persisted X1 case selection even if its `x1` block is missing. Find the ledger from the recorded try or an explicit `--try-root` and matching claim when available. Missing links produce an incomplete diagnostic. A partial directory without readable run metadata is disclosed by status and a later return’s ledger.
      - **A complete return:** a run for which `setupComplete` holds (D-78 item 16, V6).
      - **A diagnostic return:** any other run. It carries `x1.setup.complete`, false for an unfinished setup, with its failed step; its registration (`registered` or `unverified`) and `ledgerRunEntry` (`present` or `missing`); and every fact it lacks as `unavailable`. It never supports the sign-off. Report missing or mismatched `start`, `run`, `ready`, claim and X1 link separately. Use the recorded command `export --redacted` in diagnostic mode automatically. A repair disposition is unnecessary for this path.
    - **The repair disposition** is required for a complete return (W4). A diagnostic return without it records `unavailable` (U8).
    - **`x1.tryLedger`** lists every invocation in the try root's ledger, whatever its commit, aliasing the other commits (root-wide history, H5, U8). **`x1.otherTries`** lists the other initialized X1 runs at the same commit in the current harness home.
    - **Unread bundles** are rescanned at export (step 43a).
    - **A synthetic store** is refused (D-78 item 11).
60. `change: Harness/Sources/LisaVerifyCases/X1Catalogue.swift`: E-2's steps and evidence; each nearby cell's `pairing`, from `NearbyPair.devices` and `NearbyCondition` (L1); the nearby steps with `--design` and `--run`, the two unenrolled refusals named as separate checks, with the unenrolled faults applying to the sessions the faulting device starts (U1), and the oversize exercise as its own check, in both directions (L2, U3); the Design A probe cases `OV-NEAR-PROBE-A-01`, `OV-NEAR-PROBE-A-02` and `OV-NEAR-PROBE-A-03` (pair `mac,iphone`, shared Wi-Fi, Design A only), each with the fault and suite policy both devices carry, and D-79 item 8’s distinct inbound and outbound minima per endpoint and stop rules (V1); E-1's steps with `attempt`.
61. `add: Harness/scripts/x1-start-try.sh` (new): §9.1's one-command try setup. It begins with `set -euo pipefail`, and traps `ERR`. Once its try folder exists, **each step** is logged to a new file in it; the first failure stops the script (`FAILED`, below).
    - **How it is run (H3; changed, L5):** from the owner's main checkout, from the named commit itself, never from the main checkout's working tree, with each part checked before the next (§9.1): `SCRIPT="$(git show <commit>:Harness/scripts/x1-start-try.sh)" && ENV_FILE="$(bash -c "$SCRIPT" x1-start-try <n> <commit>)" && [ -n "$ENV_FILE" ] && source "$ENV_FILE"`. It doesn't rely on its own path.
    - **Its output (new, L5):** everything goes to standard error and the step logs, except one line on standard output at the very end, after `env.sh` and the `ready` entry are written: the absolute path of that `env.sh`. A failure prints nothing on standard output, so the owner's line sources nothing.
    - **Its folders (J7):** the try root `~/LisaVerify/x1a3`, and `~` for the worktrees, unless `LISA_X1_TRY_ROOT` and `LISA_X1_WORKTREE_ROOT` say otherwise (C1.7 sets them).
    - **`LISA_VERIFY_BIN`, for tests only (J3):** if set, the script runs that `lisa-verify` binary instead of `swift run lisa-verify`, and prints a warning line saying so.
    - **The ledger (H5; changed, L5, L6):** each invocation draws a random ID. Before anything else, it appends `{invocation, try, commit, at, step: "start"}` to `tries.jsonl` in the try root; `run` itself appends `{invocation, step: "run", run}` once the run exists (U7); and on a failure the script appends `{invocation, try, step, status}`. So a try that fails before or after its run exists is still disclosed, and two invocations for one number stay apart. The ledger is append-only. Persist the canonical worktree, try folder, effective harness home and selected test CLI path (or production Swift command mode) as local recovery metadata when the invocation begins. Keep paths out of returns. Refuse ambiguous metadata or inconsistent run/try/commit links.
    - **`FAILED` only in its own folder (new, L5):** the `ERR` trap writes `FAILED` into the try folder only if this invocation created it. Before that, a failure goes to standard error and the ledger only, so a duplicate number leaves the existing try untouched.
    - **The steps,** in order:
      1. `mkdir` the try folder, which fails if it exists, then write the invocation ID into it;
      2. `git worktree add --detach`, which fails if the path exists;
      3. check that HEAD is the commit and the tree is clean;
      4. copy `Apps/Config/Signing.local.xcconfig` into the worktree if the main checkout has one, before setup reads it;
      5. `swift run lisa-verify run --mode device --session X1 --try <try folder> --run-id-file <try folder>/run-id`, which claims the try's one run and appends the ledger's `run` entry itself (D-78 item 16; J7, L6, U7); the script reads the ID from that file;
      6. `(cd Apps && xcodegen generate --spec project.yml)`;
      7. `swift run lisa-verify record-generation <run>`.
    - **At the end (H3, J7, L5; changed, V6)** it writes `<try folder>/env.sh.pending`, holding exactly three lines, each value in POSIX single quotes (a `'` written as `'\''`), so that bash, zsh and dash read it alike: `cd '<worktree>'`, `RUN='<run-id>'` and `TRY='<try folder>'`. It appends `{invocation, step: "ready", run}` to the ledger, renames `env.sh.pending` to `env.sh`, and only then prints the `env.sh` path on standard output. So `env.sh` exists only once setup is recorded complete (D-78 item 16).
    - **It uses only bash 3.2 features** (A-17).

### C1 and CR

62. §8's C1 and CR, after every edit of B and before any of B's commits.

### D. Documents (after B's commits)

63. `change: Harness/docs/SETUP-APPLE.md`: §9's sheet replaces §2's build-and-install steps, §4's session steps and §7's return. §3's proof roster, once per installation and with the Design B identity, stays word for word, as §9.3's first part (L5). §9.5's diagnostic export of a try whose setup failed is new (U8), and so are §9.3's Design A probe (V1) and §9.1's recovery through `x1-status` (V6). §1, §5 and §6 stay.
64. `change: Harness/docs/RESULTS.md`: the fields, the records, §11's return and §12's rules, the new checks `unenrolled-operation-key-refused` and `oversize-header-refused` (L2), and each check's `decidedBy` and `ignored`.
65. `change: Harness/docs/PAIRED-SESSIONS.md`: a nonce per design pass, `--run` required, roles and platforms, the session binding, and the decisive records.
66. `change: Harness/README.md`: the command table (§14).
67. `change: Harness/config/owner-verify.example.json5`: the UDID hint (A-12).
68. `change: Harness/docs/CASES.md`: regenerated.

### C2

69. §8's C2, after every edit of D and before any of D's commits.

### E. Records, each version checked (C3) before its own commit

70. `record: docs/DECISIONS.md`: D-77 (C3a).
71. `record: docs/DECISIONS.md`: D-78, on top of step 70's committed version (C3b).
72. `record: docs/DECISIONS.md`: D-79, on top of step 71's (C3c).
73. `record: docs/VERIFICATION-SCENARIOS.md`: M1-8d, on top of step 1's committed version (C3d).
74. `record: docs/REQUIREMENTS-MATRIX.md`: the X1 row (C3e).
75. `record: R2-CHECKPOINT.md`: §6, §10 and §11 (C3f).

### C4 and F

76. §8's C4, after the last commit.
77. **The request for attempt 3,** naming the head commit, with §9 and §11.

## 8. Checks

### The stated environment

The gate runs in this sandbox:
- **Platform:** Debian 13, x86_64.
- **Swift:** 6.4.2 (primary) and 6.4.3, at `/opt/swift/…`.
- **Tools:** Python 3.14; git; `bash` 5.2 and `dash`; `sha256sum` and `shasum`. `/proc/sys/kernel/random/uuid` is present.
- **Builds:** the scratch paths `.build/r2-run` and `.build/r2-run-6.4.3`, plus a new long-lived `.build/r2-replay` for CR.
- **Disk:** 36 GB free; `.build/r2-run` holds 4.7 GB.
- **Absent:** `uuidgen`, `zsh`, Xcode, a YAML parser, Ruby and XcodeGen. None is installed.

Each check needs nothing else. While C1 and CR run, B's edits are uncommitted; C1.7, which needs clean checkouts, gets them from a stub `git` (§5).

### C0. Before step 1's commit

- **[Linux-run]** the entry against §2;
- **[Linux-run]** privacy;
- **[Linux-run]** the SHA-256 of this version.

### CH (step 2)

- **[Linux-run]** HEAD's `lisa-verify`, kept with its SHA-256.

### C1. After B's edits

1. **[Linux-stand-in] The `Handoff.md` §7.3 type-check** enumerates the complete final `Apps/Proof/**/*.swift` set and compares its paths against the C1 manifest before both passes. The planned set is 84 (69 baseline files, eight additions in steps 3–10, six in 5c–5h and one in 12k).
   - **Expected:** 0 errors and 0 warnings in the ios and macos passes on both toolchains. The baseline gives exactly attempt 1's error.
   - **The stand-in:** the SwiftUI stand-in gains `accessibilityIdentifier(_:)`, `Section(content:header:)` and `disabled(_:)`.
   - **What is type-checked only (changed, V7):** the Apple compatibility wrappers in C1.3's table. They are `ProofModel`'s wiring and callbacks; `ProofEvidenceEntry`; `ProofDeviceKeys` (12d); `DesignBParameters`' verify-block observation (12g), against the `Security` stand-in; the runner (12h); the controller (12i), against a `Network` stand-in whose `NWError` has `.tls`, `.posix` and `.dns`; `NWConnectionFrameChannel` (12j); and the shells of the mapping, the aggregator and the fetch evaluator (13–16c). Include the two existing `Certificate/` files changed in 12g1/12g2. Stand-ins exercise prefix compatibility. Physical tests must verify two independent trials produce different pins, cross-trial reuse is refused, enrolled keys are stable and cleanup touches only trial material.
2. **[Linux-stand-in] The UI test file:** both variants of the XCTest stand-in, and both passes. The XCTest stand-in models `XCTAttachment.lifetime`, with the default `.deleteOnSuccess`.
3. **[Linux-run] The app's portable code, executed (changed, V7).** A temporary package, `x1/c1-<k>/app-portable/`, compiles a closed, compilable source set: byte-identical copies, checked against C1's manifest, of the final version of each file listed here. Its modules are `LisaCrypto`, `LisaSyncProtocol` and `LisaTrust` from the repository, with swift-crypto beneath `LisaCrypto`; nothing in it imports an Apple-only module.
   - **Unchanged since HEAD:** `ProofNearbyConfiguration.swift`, `DesignAPSKSuites.swift`, `ProofStatus.swift`, `ProofFrame.swift`, `ProofFrameChannel.swift`, `ProofClockOffset.swift`, `ProofMonotonicClock.swift` (which imports only `Dispatch`), `ProofRoster.swift`, `ProofSetupText.swift`, `ProofDeviceCard.swift` and `ProofRunContext.swift`;
   - **as edited:** `ProofCellCheck.swift` (5a), `ProofFaultInjection.swift` (5b), `ProofResultRecord.swift` (12), `ProofSessionReport.swift` (12a), `ProofTimedExchange.swift` (12e), and the final `ProofSessionAuthentication.swift` (16d) and `ProofSessionRefusal.swift` (16e);
   - **new:** `ProofBundleFingerprint.swift`, `ProofEchoOutcome.swift`, `ProofRefusalEvidence.swift`, `ProofSessionIdentity.swift`, `ProofConnectionFault.swift`, `ProofSessionEnding.swift`, `ProofFrameReader.swift`, `ProofEvidenceOrigin.swift`, `ProofEvidenceItem.swift`, `ProofCellEvaluation.swift`, `ProofFetchEvaluation.swift`, `ProofObservationRecorder.swift` and `ProofSessionEvidence.swift`;
   - **test-only:** an in-memory channel pair, whose `receive` is `ProofFrameReader` over a byte queue; a wrapper that can replace or drop one frame, or close the channel at a chosen point; `P256RawSigner` identities; and a writer that encodes records and entries as the app's exports do.

   **Where each part runs (V7).** Each Apple compatibility wrapper is type-checked in C1.1 against the stand-ins, and the portable code it calls executes here:

   | Wrapper, type-checked in C1.1 | Portable code, executed here |
   |---|---|
   | `ProofSessionRunner` (12h); the controller's `.failed` path (12i) | `ProofSessionAuthentication` (final), `ProofTimedExchange`, `ProofSessionEnding`, `ProofConnectionFault` |
   | `NWConnectionFrameChannel` (12j) | `ProofFrameReader` |
   | `ProofEvidenceMapping`'s shell (13, 16a) | `ProofSessionEvidence`, `ProofRefusalEvidence`, `ProofEchoOutcome` |
   | `ProofCellAggregator`, `ProofFetchCaseEvaluator` (14–16c) | `ProofCellEvaluation`, `ProofFetchEvaluation` |
   | `ProofModel`'s callbacks (16) | `ProofObservationRecorder` |
   | `ProofDeviceKeys` (12d) | `ProofSessionIdentity`, with `P256RawSigner` |
   | `DesignBParameters`' verify block (12g) | none: its observation enters as an `onIdentityRefused` call (O27) |

   Step 12c's intermediate `ProofSessionAuthentication`, whose old `run` still names `ProofTLSSessionFacts` and `ProofDeviceKeys`, isn't in this set; CR type-checks it at steps 12c–16c (CR item 5).

   **The set is closed (V7).** At HEAD, the unchanged and edited files above name no type outside the set and the three modules, apart from the old `run` that step 16d removes. A new or edited file that names one fails this package's compile. The fix moves that reference into a wrapper, or adds a portable file to the list, and is checked again; a stand-in never fills the gap here.

   The cases:
   - **O1–O4** (as revision 5): a build change, a nonce change, device-level reuse, entries without an origin.
   - **O6, a delayed completion across a nonce change (G6):** `begin` under (`R`, `N1`, fault wrong-binding, suite forward-secret-only). The live context then changes to (`R`, `N2`, fault none), and a second `begin` happens. Then the first token's completion is delivered:
     - its entries are written into `R`'s sink with origin `N1`;
     - `make` received the captured wrong-binding fault, not none;
     - `N2`'s Finish doesn't count them.
   - **O7, a delayed completion across a run change:** `begin` under `R`, then context `R2`, then delivery. The entry is in `R`'s sink. **Both sinks are inspected,** and `R2`'s holds nothing from it.
   - **O8, the configuration snapshot:** a suite-policy change between start and completion doesn't change how the report is interpreted.
   - **O9, the owner's fetch observation:** set under (`R`, build `b1`, `FETCH-03`, attempt `a1`). It counts for that origin's Finish only. A Finish under attempt `a2`, run `R2` or build `b2` doesn't count it.
   - **Before Finish (H1),** each through the real `ProofCellEvaluation` and `ProofFetchEvaluation`, with one Finish:
     - **O10, FAIL then PASS** for `wrong-binding-refused` under one nonce: the record's check is FAIL, and `decidedBy` names the FAIL entry.
     - **O11, PASS then FAIL** under one nonce: FAIL.
     - **O12, FAIL under `N1`, then PASS under `N2`,** Finish under `N2`: PASS, with the `N1` entry set aside as "other nonce", and `decidedBy` naming the `N2` entry.
     - **O13, identity alone.** At Finish a local B leaf rejection remains pending peer corroboration. An A TLS status is diagnostic. Neither gives an app-side identity PASS. The operation-key check stays open.
     - **O14, operation-key alone.** Its valid negative peer verdict can pass it. Identity stays open and the cell remains incomplete.
     - **O15, device-level checks (replaced, J4):** a `local-network-denial-recorded` FAIL recorded under `device-local-network`, with this run, build and device, decides that check in every cell record of the device. The same entry from another build is set aside as "other build".
     - **O16, a FAIL from the wrong endpoint:** four variants, one each with another case, condition, role or expected platform in its origin. Each is set aside as "wrong endpoint", the check stays open, and the cell isn't FAIL.
     - **O17, E-1 FAIL then PASS** for one subcase within attempt `a1`, then Finish: FAIL; and `decidedBy` names it.
     - **O18, the fault mapping:** `ProofFaultInjection.allCases`' `check` values are distinct where not `nil`, and both unenrolled checks are in `required(for:)` for A and B.
     - **O19, interrupted is not failed (new, J5),** through `ProofEchoOutcome` and the evaluator: under one nonce, an echo that ended "peer-closed" after 40 frames, then one that ended "done" after 100, give `100-frames-timed` PASS, with one interrupted entry listed. An echo that ended "done" after 40, or with `error: harness-role-conflict`, gives FAIL. A transport error after 40 frames is interrupted.
     - **O20, its own kind (new, J4):** an `unenrolled-operation-key-refused` entry captured under the `unenrolled-identity` fault is set aside as "wrong kind", and the check stays open.
     - **O21, the verdict outcomes, with the fault carried (L2, U2; corrected, V2),** through the real `ProofSessionAuthentication` over the in-memory pair, under `wrong-exporter-binding` and again under `unenrolled-operation-key`:
       - **the peer's real refusal:** `verdict [0]`, `peer-verdict-negative`, and PASS. The peer's report shows `transcript-signature-invalid` with the same attempt code;
       - **the channel closing before the peer's verdict:** `receive-interrupted`, deciding nothing. The peer's report may show its rejection, which corroborates nothing on its own;
       - **a peer that accepts the faulted signature** (a test-only wrapper that verifies nothing): `verdict [1]` both ways, `peer-verdict-positive`, the session authenticated, and FAIL. The peer's report shows no rejection;
       - **an unfaulted control:** both sides `peer-verdict-positive` and authenticated, and no rejection anywhere.
     - **O22, malformed verdicts (new, U2):** the wrapper replaces the peer's verdict with `verdict [2]`, with `verdict []`, or with a `hello` frame. The result is `malformed-verdict` or `unexpected-frame-<kind>`, and each decides nothing.
     - **O23, the oversize header both ways (changed, U3),** through the real `ProofTimedExchange` and `ProofFrameReader`:
       - a sender carrying the fault sends the header after its timed exchange, and the receiver's echo ends `oversize-header-refused-before-allocation`;
       - a receiver carrying it answers the first echo request with the header, and the sender's drive ends the same way, recording no timing (O29, V3);
       - each receiving device's record is PASS once the peer's "sent" entry shares the session code;
       - with one direction only, the other record stays open, and so does the cell; ordinary timing alone leaves both open;
       - a receiving end that answers a frame after the header (the wrapper strips the header's refusal) gives that record FAIL, from the sender's report of a frame received back.
     - **O24, an interruption after sending (new, U2):** the channel drops right after the sender's oversize header. The sender reports "ended after sending", the receiver reports no refusal, and nothing decides.
     - **O25, the fault a connection carried (new, U1):** a device configured with `unenrolled-operation-key` has an accepted, healthy session (enrolled keys, authenticated) and a dialed, faulted one (an explicit negative verdict), in both arrival orders.
       - `ProofConnectionFault` gives `none` for the first and `unenrolled-operation-key` for the second.
       - The check is PASS from the dialed session only; the healthy one decides nothing about it.
       - With only the healthy session, the check stays open, not FAIL.
       - The device is the cell's receiver and the faulted connection's initiator; nothing reads one role for the other.
     - **O26, the unenrolled identity, in the app (U2; changed, V1, V2):**
       - B emits the inbound unrostered leaf-pin observation pending corroboration, with immutable origin and local connection ID. The outbound entry records its isolated one-use presentation.
       - A pre-ready TLS/transport failure alone gives no identity verdict. A faulted outbound reaching `.ready` gives FAIL immediately in a qualified real cell.
     - **O27.** A B verify callback for a present unrostered leaf, local fault `none`, retains its pin through Finish and local device evidence export. An absent leaf, healthy session or locally faulted receiver cannot supply this observation.
     - **O28.** Drive the portable ready-event mapping with the same immutable context supplied by the controller with an outbound unenrolled origin. Cover `.ready` followed by absent TLS metadata, failed exporter, `unknown-peer` or a drop before any runner report. All retain FAIL even after a correct refusal. Healthy inbound `.ready` and pre-ready outbound failures cannot trigger it. Verify the real controller ordering on Apple with a forced facts-read failure.
     - **O29, timing only from a completed exchange (new, V3),** through `ProofSessionEvidence` on the real `ProofTimedExchange`'s reports. A drive that ended by refusing the peer's oversize header gives no `100-frames-timed` entry, only its refusal, and the faulting receiver's echo gives none either. A completed drive gives PASS, and so does a drive that sent the header after its 100 frames; the echo that refused that header gives no timing entry. An echo that ended "done" after 40 frames (a test-only wrapper sends `done` early) gives FAIL.
     - **O30.** A faulted pre-ready TLS failure records its status and configured PSK identity digest. A transport failure records its layer. An unfaulted listener contributes only its diagnostic status. Matching statuses at both endpoints confer no refusal PASS.
   - **F1–F4** (as revision 5): both layouts, the debug dylib, and the cross-check.
4. **[Linux-run] The identity script,** an adapted copy, with `uuidgen` mapped to the kernel's UUID source.
5. **[Linux-run] The harness regression tests,** in `x1/c1-<k>/harness/`, built from byte-identical copies of `LisaVerifyKit`.
   - **E-2 and builds:**
     - **R1, R2, R3, R6:** as revision 5. Each fixture holds at most one build per device; any revision 5 fixture with two is rewritten to one (H6).
     - **R4:** a compile or link failure, or a FAIL self-check, gives FAIL.
     - **R5:** a second build for a device in the same run is refused, and the first stays.
     - **R7:** a failure outside compiling (signing) leaves E-2 "waiting", with its reason.
     - **B1, B3–B8:** as revision 5.
     - **B2 (H6; rewritten, L3):** a build is attached, which records its product's fingerprint. One byte of the product's payload (`LisaProof.debug.dylib`) is then changed, before the preflight. The preflight stops, naming the fingerprint recorded at attachment and the one it found; a self-check reporting the changed fingerprint is evidence mismatch; and no second build is accepted.
     - **B9:** With identity device fields empty, a successful hand-attached iPhone xcodebuild log binds through its printed destination (`invocation`). Repeat with an exact CLI receipt and no printed invocation (`x1-cli`), then with neither (blocked). Keep the required successful-build identity, source, product and plan evidence in each fixture.
     - **B10:** an iPhone window export with empty device fields is recorded as blocked, with "start a new try and use x1-cli for this device", and the device takes no other build in that run.
     - **B11 (changed):** a failed xcodebuild log (exit 65, an `error:` in LisaProof's `SwiftCompile`, no identity line, no `.xctestrun`) with a matching `x1-cli` action record is recorded as an attributed compile failure, and E-2 is FAIL.
     - **B12 (changed; U5):** a window export ending "Build failed", whose paths name another try's folders or none, is recorded as a diagnostic with `attribution: unresolved`. E-2 waits with "an unattributed failed build", and a later build for that device in the run is refused.
     - **B13:** a failure whose only error is in signing is classified as outside compiling.
     - **B14 (H4; changed, U5):** the same failed xcodebuild log attached by hand, without an action record, is `log-paths` if its paths name this try, and `unresolved` if they don't. A log at an action record's path, with a SHA-256 other than the recorded one, is refused.
     - **B15 (J9, L3; changed, U5):** a failed window export (a link error after the identity script ran), whose paths name this run's checkout and this device's `--derived-data` folder, is `attribution: log-paths`, class compile or link, and E-2 FAIL. The same kind of log from a previous try, with the same commit and physical device but that try's worktree and folders, stays `unresolved`, and E-2 waits. A log whose identity line names another commit or device is refused.
     - **B16 (J7; layout spelled out, L3):** two fixture layouts, `dd/Build/Products/` and a per-project `dd/<name>/Build/Products/`. In each, `Build/Products/` holds `LisaProof_X1-iOS_iphoneos27.2-arm64.xctestrun`, and its configuration folder `Debug-iphoneos/` holds `LisaProof.app`; the Mac's fixture has `LisaProof_X1-macOS_macosx27.2-arm64.xctestrun` and `Debug/LisaProof.app`. `attach-build --derived-data` takes the `.app` from the log's `CodeSign` path and finds the one `.xctestrun` in its configuration folder's parent. It refuses a `.xctestrun` that sits only beside the `.app`, a log whose `CodeSign` path lies outside `--derived-data`, a `--derived-data` outside this try's device folder, a log naming no source under this run's checkout, and none or two `.xctestrun` files for the plan. It writes `paths.sh` with the product's path in single quotes, and refuses an existing `paths.sh`.
     - **B17, identical sparse logs failing before compilation (new, U5):** a log that fails at package resolution, with no paths and no identity line. Use independent CLI and manual-attachment fixtures. The manual fixture’s path has no receipt and there is no foreign receipt for these bytes.
       - Through `x1-cli`, with its action record: `x1-cli`, a failure outside compiling, and E-2 waiting.
       - The same bytes attached by hand: `unresolved`, a failure outside compiling, and E-2 waiting with "unattributed".
     - **B18, identical sparse logs with a compile error (new, U5):** a log with a `SwiftCompile` error and only relative paths. Use the same independent fixture setup as B17.
       - Through `x1-cli`: `x1-cli`, a compile failure, and E-2 FAIL.
       - By hand: `unresolved`, a compile failure, and E-2 waiting.

       The class is the same both ways; only the attribution differs.
     - **B19, a path-rich Mac log with no identity line (new, V5):** owned `log-paths`, destination the Mac, and its class from the content. With a compile error, the Mac's E-2 is FAIL. As a success, it is refused as an accepted build, and E-2 waits, with "no build identity".
     - **B20, an iPhone window log with no destination evidence (new, V5):** owned `log-paths`, destination unproven. It is blocked whatever its class, E-2 waits, and the iPhone takes no other build in the run.
     - **B21, a failure `x1-cli` recorded (new, V5):** owned `x1-cli`, destination the `id` it recorded, and its class from the content. A compile error gives E-2 FAIL; a signing failure waits.
     - **B22, receipt precedence.** Change one byte at a receipted path that would otherwise qualify as `log-paths` and require refusal. Refuse an unreceipted copy of another device’s log. Independently record identical sparse build logs at the iPhone and iPad action paths with their respective exact receipts and destinations. Both are owned and bind only to their own destination even without an invocation echo. Refuse a conflicting receipt at the same path. Check attribution, destination, class and E-2 through attachment, report and export.
     - **Q1, replaced (H6):** revision 5's "records stay credited after a rebuild" can't arise. Now: a record finished on a build that isn't the run's (§10.4's `b2e5`) is "not credited: not this run's build", the run's qualified build keeps its PASS, and the device's second build is refused.
     - **Q2, Q3:** as revision 5, with one build per device.
     - **Q4, a stale `.xctestrun`:** one from another folder, with the same plan, is refused. One from the same folder can't belong to another accepted build, because R5 refuses a second build. And no qualification ever comes from the `.xctestrun`: removing every runtime record of a build leaves it unqualified.
   - **Smoke (G1, G3):**
     - **S1–S3:** as revision 5.
     - **S4, the first run, in the real order:** a build accepted, then a preflight `ready`, then a smoke run passed. The run is accepted and the row reads "pending qualification". After the self-check's import, the row is PASS.
     - **S5, a crash after a green run:** a passed run, then a crashed run without attachments. The row is FAIL, with both runs listed.
     - **S6, a passing run whose attachments are missing,** as if their lifetime had been left at the default: classified as failed, with the reason "attachments missing on a passing run".
     - **S7, a crash after a green run, from the window (H4; changed, J8):** a recorded green bundle, then a crash bundle without attachments in the device's DerivedData. `read-xcresult` records the crash, `attribution: location`, and the row is FAIL.
     - **S8:** `read-xcresult` again records nothing ("nothing to record"). `--xcresult` with the green bundle's path is refused, "already recorded"; a copy of it elsewhere in the device's folders counts as recorded.
     - **S9:** `--xcresult` with a bundle outside the device's folders (another device's, or one from elsewhere) is refused, "unrelated bundle", and records nothing; so is a glob that matches two paths.
     - **S10, `x1-cli` with a failed test action (through step 49a's pipeline, J10):** a fake `test-without-building` exits 65 and leaves a failed bundle; the run is recorded `failed` before the pipeline stops.
     - **S11:** it exits 70 and leaves no bundle: `unresolved-tooling`, with the command line and status. The row reads "tooling failure, unresolved", not FAIL and not PASS, and coverage stays open.
     - **S12, read out of order (new, J8):** a crash bundle and a later green bundle, both unread: one `read-xcresult` records both, oldest first, and the row is FAIL. No order of reading loses the crash.
     - **S13, another build tested (new, J8):** a bundle in the device's DerivedData whose app-build attachment names another build is recorded as `mismatch`, and the row is "evidence mismatch", never PASS.
     - **S14, unread at the end (new, J8):** a recorded green run and an unread crash bundle: `report` and `export` show the row as "unread test action", with `unreadBundles = 1`, and coverage stays open.
     - **S15, no bundle (J8, L4; changed, U4):** `read-xcresult --no-bundle --observed "…"` records `unresolved-tooling` with `attribution: owner-observed`, its `reportedAt`, plan evidence `unavailable`, and the note, redacted and cut in the export. It is resolved by a passed run of the same build and device that is read from its own bundle (`app-build`), has its plan evidence matching, and whose bundle started after `reportedAt`. The unresolved record then names that run and its `startedAt` (`resolvedBy`), and the row is PASS once the build is qualified. An unresolved run after a passed one turns the row back to "tooling failure, unresolved" until a later pass resolves it.
     - **S16, a truncated bundle left on disk (L4; changed, U4):** a bundle cut short in the device's DerivedData is recorded once, as `unresolved-tooling`, `attribution: location`, plan evidence `unavailable`. Its reference time is the bundle's start if its metadata reads, otherwise when it was first found. A second `read-xcresult`, `report` and `export` don't list it as unread. A later attributed pass, started after that time, resolves it as in S15. If the same bundle is later completed and reads whole, its readable record replaces the unreadable one.
     - **S17, an old green bundle read late (new, U4):**
       - a green bundle that started at `t1` lies unread;
       - at `t3` the owner reports a no-bundle action;
       - at `t4`, `read-xcresult` reads the `t1` bundle. It is recorded as a passed run, but doesn't resolve the report, since it started before `t3`, and the row stays "tooling failure, unresolved";
       - a pass started at `t5`, after `t3`, resolves it, and `resolvedBy` names it with `t5`.

       A crash bundle started at `t6` then makes the row FAIL regardless, and a bundle of another build, evidence mismatch: their precedence stands.
   - **Provenance:** **O5** as revision 5.
   - **N-1 (G7):**
     - **N1–N8:** as revision 5.
     - **N9, PASS then FAIL** for one role, within one nonce: FAIL.
     - **N10, FAIL then PASS** within one nonce: FAIL.
     - **N11, ordinary retry.** A timing FAIL under one nonce followed by a fully evidenced PASS under its replacement passes the current check. List the earlier nonce as superseded.
     - **N12, a FAIL from the wrong platform (new, J4):** on `MI-03` (pair `mac,iphone`), a credited FAIL record from the iPad as receiver is "not credited: wrong endpoint", and the cell isn't FAIL.
     - **N13:** a FAIL record for another condition or design, or whose harness role isn't its role: the same.
     - **N14, a local FAIL without a shared session (new, J4):** the sender's credited, endpoint-matching FAIL, with no receiver record, or with one sharing no session code: the cell is FAIL.
     - **N15, another cell's pair (new, L1):** `pair-session OV-NEAR-MI-01 --devices mac,ipad`, a valid pair that belongs to the `MP` cells, is refused, and nothing is issued. Records for `MI-01` that both say `mac,ipad`, matching each other and a pair-session entry written by hand, are "not credited: not this cell's pair"; the cell stays waiting, and coverage stays open.
     - **N16, another cell's condition (new, L1):** `pair-session OV-NEAR-MI-01 --condition no-internet`, a valid condition that belongs to `MI-02`, is refused. Records for `MI-01` that say `no-internet` are "not credited: not this cell's condition", and decide nothing.
     - **N17, B identity.** For `MI-01`, two qualified endpoints in an isolated one-dial trial have one fresh pin matched to one direct unknown-roster-pin rejection. PASS. Reimporting cumulative evidence counts once. A reused pin over two physical dials under one nonce, an extra listener candidate, a different pin/endpoint/session/nonce/cell, missing observer or unavailable fresh key/isolation stays uncorroborated. A later fresh trial can qualify absent prior decisive FAIL. Origin-bound `.ready` without an exporter yields decisive FAIL without a receiver. Healthy inbound `.ready` and generic failures decide nothing.
     - **N18, both oversize directions (new, U3):** each record's `oversize-header-refused` is PASS from its own refusal, corroborated by the peer's "sent" entry in the same session. If the iPhone never sent the header, the Mac's record is open and the cell `waiting`. A refusal in a session where the peer's record shows nothing sent is "uncorroborated".
     - **N19, B selected.** With diagnostic-only A probe evidence, record A1 `.ready`, confirm in the first real A cell on an issued nonce and hold that qualified record offline. Issue a replacement, then import the earlier real-cell failure. Leave remaining A cells unrun. Give B nine fully corroborated PASS cells with both oversize directions. Assert A failed, B eligible and selected, N-1 concluded, and coverage complete when the other rows are decided. Repeat without the real-cell failure. A is undecided, selection open and coverage incomplete.
     - **N20, both failed.** A decisive real-cell failure per design concludes N-1 with redesign referred to the owner and no adoption.
     - **N21, an open cell.** Give B eight PASS cells and an uncorroborated ninth. B is undecided. N-1 and X1 remain open even when A has a decisive failure.
     - **N22, historical failure.** Issue N1, retain its qualified decisive oversize FAIL offline, issue N2 and import its passing evidence, then import N1 for the first time. Report, export, repeat import and reopen the store. Require the same failure and design decision as importing N1 before the retry. An ordinary historical timing FAIL permits current PASS. An unissued nonce, another run/design/cell, wrong pair/condition/role or unqualified build cannot fail this design. With two qualified decisive failures, import both orders and require identical displayed source and verdict.
     - **N23.** Use both validators and the three literal D-79 item 8 IDs through the portable app context check and Finish mapping, catalogue lookup, `guide`, `pair-session`, evidence import and report. Exercise the actual Start and Finish controls with those same literals on Apple in §9.3 and record those UI results as owner-only. Reject the prior unseparated last component and a one-digit suffix. At least three distinct terminal dials and three inbound per endpoint in each case, consistent A1 pre-ready statuses, disjoint A2 TLS failures and authenticated A3 yield `diagnostic-pattern-observed`. The same tuple in a real cell on this or another pair/condition leaves identity inconclusive. Empty or transport-only A2, missing/overlapping status, too few distinct events, unauthenticated A3, wrong configuration, missing IDs and duplicate imports cannot yield a pattern. Two overlapping files with two seen IDs and one new ID count three. Faulted A1 `.ready` with missing exporter requests one real-cell confirmation. Qualified real-cell faulted `.ready` stands independently of probe or peer availability.
   - **E-1 (G7):**
     - **E1, two platforms only:** waiting.
     - **E2, PASS then FAIL** within one attempt: FAIL.
     - **E3, FAIL then PASS** within one attempt: FAIL.
     - **E4, a new attempt's PASS:** PASS, with the earlier attempt superseded.
   - **The strict preflight (G2; restated in full against D-78 item 8, J6):**
     - **P1:** a differently identified but validly signed app: `stops: CFBundleIdentifier isn't the configured bundle ID`.
     - **P2:** a profile without `ProvisionedDevices`: `stops`.
     - **P3:** an unlisted device, and `ProvisionsAllDevices` without the device: each `stops`.
     - **P4:** a missing `ExpirationDate`, `TeamIdentifier`, `ApplicationIdentifierPrefix`, application identifier or entitlements: each `stops`, naming the field.
     - **P5 (changed, J6):** an application identifier whose bundle-ID part isn't the configured one, or `get-task-allow` false in the signed app: each `stops`. Revision 4's P5 also refused every prefix other than the team; P15 and P17 replace that part.
     - **P6:** an unreadable bundle, a Simulator product, another build action, or another commit: each `stops`.
     - **P7:** a complete iPhone product: `ready`.
     - **P8, the Mac:** `--device` is refused. "This Mac listed" yes, no or unknown never changes the verdict.
     - **P9, a valid Mac fixture** with macOS keys: `ready`. The same without `com.apple.developer.team-identifier`: `ready`, with its absence recorded (A-23).
     - **P10, an iPhone profile that lists the device but has no `get-task-allow`:** `stops: the profile doesn't grant debugging`.
     - **P11, a valid wildcard** (`<prefix>.*`, and `<prefix>.<stem>.*`): `ready`.
     - **P12, a wildcard that doesn't cover the bundle ID:** `stops`.
     - **P13, a signing team other than the run's:** `stops`.
     - **P14, a signing team other than the profile's:** `stops`.
     - **P15, a valid distinct prefix (H2):** an iPhone fixture signed `<prefix>.<bundle ID>`, where `<prefix>` differs from the Team ID and is in the profile's `ApplicationIdentifierPrefix`, with a profile authorizing it, the team matching everywhere, and `get-task-allow` in both: `ready`.
     - **P16, debugging granted by the profile only (H2):** an iPhone profile with `get-task-allow` true, and a signed app without it: `stops: the signed app doesn't claim get-task-allow`.
     - **P17 (H2):** a prefix not in the profile's `ApplicationIdentifierPrefix`: `stops`.
     - **P18:** a failing `codesign --verify --strict`, and a non-development authority: each `stops`. The checks are revision 4's; the test is new.
     - **P19 (new, J6):** a `com.apple.developer.team-identifier` other than the signing team: `stops`.
   - **The commit:** **M1** and **K1–K3**, as revision 5.
   - **The return (G8):**
     - **X1–X4:** as revision 5.
     - **X5, full serialization.** Exercise all three device exports and the whole-run export using the real export functions. Seed distinct raw device/peer IDs, session codes, current and superseded nonces, attempts, probe trial/connection IDs and a 64-hex certificate pin digest. Populate `decisiveFailure`, matched and ambiguous corroboration, probe observations and set-aside reasons. Use complete and open runs from N19.
       - Scan all four serialized byte streams including nested fields and free text for canaries, raw signing/bundle identifiers and account paths. Check known identifier fields for stable digest substitutions. Preserve approved public commit and build fields.
       - Check consistent within-export references across legacy and `x1` fields and independently assigned aliases across exports. Validate corroboration through outcome and evidence kind. Each device return exposes only its own builds, records, roles and platform.
     - **X6, sign-off from a redacted return.** Read N19’s B-selected export. A’s failure names its real cell and aliased issued nonce. B has all nine passing cells. Unrun A cells are visible and nonblocking. With other required evidence present, N-1 concludes and coverage is complete. An undecided A, a missing required B corroboration, or a waiting E-1 platform keeps coverage incomplete and the affected sign-off open.
     - **W1, a test plan changed** between `attach-build` and `read-xcresult`, then restored before export: the watch records show the change, even though `cleanAtExport` is true.
     - **W2, a generation from a dirty tree** is recorded as such.
     - **W3, edit, use, restore (H5, J11; changed, U6),** in three variants:
       - **the build:** the plan's targets are edited after `record-generation`, the build is made from it, and the plan is restored before `attach-build`. Every sample is clean, and the build's `targets` reads `differs`;
       - **the test action:** the plan's name is edited after `preflight`, a smoke run is made, and the plan is restored before `read-xcresult`. Every sample is clean, and the run's `name` reads `differs`;
       - **an option, name and targets kept (new):** the plan's test timeout allowance is changed after `preflight`, a smoke run is made, and the plan is restored before `read-xcresult`. Every sample is clean, and every compared property `matches`. The return states that the artifacts don't establish the plan's options, and claims nothing about this one.

       In the first two, §18.2 item 2 fails. In the third, it rests on the samples and the owner's declaration, as §18.2 says.
     - **W4 (changed, U8):** a complete return without a repair disposition is refused; with `repaired`, `x1.testPlans.repairDisposition` says so and §18.2 item 2 fails. A diagnostic return proceeds without one, recording `unavailable`.
     - **W5, expanded variables (new, V5):** a `.xctestrun` whose `LISA_PROOF_COMMIT` holds the run's commit, or the literal `$(LISA_PROOF_COMMIT)`: `matches`, the second recorded as "expanded at run time". Another commit: `differs`. A key the plan doesn't name is ignored.
     - **W6, the tested app (new, V5):** `UITargetAppPath` `__TESTROOT__/Debug-iphoneos/LisaProof.app`, resolved against the `.xctestrun`'s folder, equals the attached product: `matches`. Pointing at another folder's product: `differs`.
     - **W7, the expected smoke methods (new, V5):** a bundle that ran exactly the methods `ProofSmokeUITests.swift` declares at HEAD, written with or without a trailing `()`: `matches`. One missing, or one extra: `differs`.
     - **A1, the sheet's assumptions:** S-1–S-5 each get a disposition, derived where the evidence allows, otherwise from `assumption`, otherwise "not reached".
     - **A2, a manual "not held" (H5):** S-3 recorded with a 600-character `--observed` is refused; with 450 characters holding a path, a device ID and a 40-hexadecimal string, the export's `observation` is at most 280 characters, `truncated: true`, and holds none of the three.
     - **A3, disagreeing dispositions (new, J11):** S-3 derived as held, and recorded by hand as not held: "not held", with both shown.
     - **X7, the try ledger (H5, L6; changed, U8):** a ledger holding five invocations:
       - try 1, failed at `xcodegen` after its run was created;
       - try 2, failed at `git worktree add`, before any run;
       - try 3, initialized at another commit;
       - a second invocation for try 1, refused at `mkdir`;
       - try 4, the current run.

       `x1.tryLedger` lists all five, root-wide, with try 3's commit aliased: try 1 with its failed step and its run, try 2 with its failed step and no run, and the refused invocation apart from try 1's. `x1.otherTries` lists try 1's run only, the one other initialized run at this commit, with no builds.
     - **X8, the setup truth table.** Start with all five facts in D-78 item 16. Expect complete status, writer access and a sign-off-eligible setup field. Remove each fact alone, preserving the other four, particularly `ready` with `start` missing, then with `run` missing. Repeat with mismatched invocation/run IDs and conflicting try/commit bindings. In each case every X1 evidence writer refuses, status reports the cause without publishing or sourcing `env.sh`, report and export are diagnostic for a readable run, and sign-off rejects it. Registration and ledger-run presence report their own facts. With only the `x1` block removed exercise ordinary run-ID export on persisted X1 case selection. With no ledger report unverified. A genuine non-X1 run retains its usual behavior.
     - **X9, recovered runs in the return (L4; changed, U4):** after S15's, S16's and S17's sequences, the serialized return shows each unresolved run with its `attribution`, plan evidence `unavailable`, its reference time and kind, and `resolvedBy`, holding the resolving run's index and `startedAt`. From the return alone, a reviewer can check that each resolver started later, passed, and ran on the same build and device. The aliased bundle identifiers match within the export, and §18.2 items 2 and 4 hold.
     - **X10, direct and unfinished runs (L6; changed, U8):**
       - `run --mode device --case OV-APPLE-X1-02` without `--try` is refused and writes nothing, so no run exists.
       - A run whose setup failed at `xcodegen` refuses `attach-build`, `import-diagnostics` and `observe` ("setup didn't finish"). It exports by §9.5's diagnostic line, without `env.sh` or a repair disposition, as `x1.setup.complete` false, with its failed step, `repairDisposition: unavailable`, no builds, and every fact it lacks `unavailable`, never `false` or empty. §18.2 rejects it.
       - A non-X1 run's `import-diagnostics` and `observe` behave as today.
   - **One run per start invocation (new, U7):**
     - **Y1, replay:** with try 1 `ready`, `run --try <try 1>` is refused, naming its run; so is it for a try whose ledger shows a failure.
     - **Y2, concurrency:** two `run --try` at once, on an open invocation, make one run; the other is refused; the ledger holds one `run` entry.
     - **Y3, interrupted before the run:** a claim with a run ID and no run, which is the state an interruption leaves, built directly. A further `run --try` is refused, and the next run's `x1.tryLedger` shows that invocation as `unfinished`, its claim naming a run that doesn't exist.
     - **Y4, interrupted before the ledger entry:** a run holding its invocation, a claim naming it, and no `run` entry. It exports as a diagnostic return with `ledgerRunEntry: missing`.
     - **Y5, interrupted before the claim's ID (new, V6):** a claim with no ID and no run. `x1-status` reports it, `run --try` is refused, and the next try's `x1.tryLedger` shows it.
     - **Y6, interrupted before `run.json`.** Test a missing run directory and an existing partial directory without readable `run.json`. Status reports the claimed ID and distinguishes them, prints no export command and writes no `env.sh`. Retrying the same claim is refused. The next successful try discloses it.
     - **Y7, interrupted between `env.sh.pending` and `ready` (new, V6):** a run, setup incomplete, and no `env.sh`. The writers refuse, `export` gives a diagnostic return, and `x1-status` prints the diagnostic export command and writes no `env.sh`.
     - **Y8, interrupted between `ready` and the rename (new, V6):** setup complete, and no `env.sh`. `x1-status` writes `env.sh` from the recorded state, and the writers and `export` treat the run as complete.
     - **Y9, after every interruption (new, V6):** with Y3–Y8's states all present under one try root, a further try starts, runs and exports a complete return normally, and its `x1.tryLedger` discloses each earlier invocation's state.
   - **End to end, from the real code to the exported verdict (new, V2, V3).** C1.3's package runs both devices' real exchanges, and writes each device's records and evidence entries with the app's encoding. C1.5 imports those files through `import-diagnostics`' kit path, and the kit's credit and return give the exported cell verdict.
     - **Z1, both oversize directions and a full timing run under one nonce, in both orders (V3).** The sessions are session 1, the sender carrying the fault; session 2, the receiver carrying it; and session 3, no fault. Run in the order 2, 1, 3, and again in 1, 3, 2:
       - both records' `oversize-header-refused` are PASS, corroborated by session code: the receiver's from session 1, the sender's from session 2;
       - `100-frames-timed` is PASS on both: the sender's from its drives in sessions 1 and 3, the receiver's from session 3's echo;
       - session 2's short drive and faulting echo, and session 1's refusing echo, give no timing entry;
       - the exported cell's other checks are as the fixture sets them.
     - **Z2, a genuine short completed exchange (V3):** session 3 replaced by one whose echo ended "done" after 40 frames gives `100-frames-timed` FAIL on the receiver's record, and the exported cell FAIL.
     - **Z3.** Mac presents one fresh leaf key on an isolated dial. The iPhone (local fault `none`) directly rejects it as unrostered. Finish, local evidence export, import and pairing give the receiver PASS with `corroborated: yes`. Duplicate cumulative evidence counts once. A reused pin across physical dials under one nonce, multiple inbound candidates, mismatched nonce or missing presenter stays uncorroborated. Faulted outbound `.ready` is decisive even without exporter/receiver and despite a later genuine refusal.
   - **The traces:** **T1–T9** execute §10.1–§10.9. T4 also checks branch (a)'s condition: after a rebuild into the same DerivedData, `preflight` on `$APP` stops, so only branch (b) remains (J7).
   - **The synthetic store (H6; changed, J10):** every test above that needs seam output recorded calls the kit with `VerifyRunStore(synthetic:)`; X5 and T1–T9 call the kit's report and export functions on it.
     - **K4:** the same seam output offered to a real device run through the CLI is refused, and the run's files are byte-identical before and after.
     - **K5 (new, J10):** the `report` and `export` commands refuse a synthetic store.
6. **[Linux-run] The CLI entry points,** as revision 5: the builds and suites (debug 0 warnings and 0 errors, R1 376/66, S-24 9/9), the comparisons with HEAD's binary, the seam, and run creation refused on the dirty tree.
   - **New:** `quickstart`'s first-owner-session lines give §9.1's checked line with this checkout's HEAD, and the exact `OV-NEAR-PROBE-A-01` pair-session command from step 51.
7. **[Linux-run] The owner sequence, against a stub `git` (G4, G5, H3; changed, J3).** No repository is created. Each scenario gets its own new folder, `x1/c1-<k>/owner/<scenario>/`, holding its try root, worktree parent and harness home (`LISA_X1_TRY_ROOT`, `LISA_X1_WORKTREE_ROOT`, `LISA_VERIFY_HOME`).
   - **The stubs (labelled):**
     - **`git`,** first on `PATH`, serves synthetic commits from write-once folders, `x1/c1-<k>/owner-inputs/<sha>/`: HEAD's tree, and the edited tree. It implements only what the script and the harness use:
       - `show <sha>:<path>`, which exits 128 with nothing on standard output for a revision it doesn't hold;
       - `worktree add --detach <path> <sha>`, which copies that tree into a new folder and refuses an existing path;
       - `rev-parse HEAD`, `rev-parse HEAD:<path>` and `rev-parse --show-toplevel`;
       - `status --porcelain`, comparing a worktree with its tree under the ignore rules `.gitignore` gives for the generated project, `*.local.xcconfig`, `.build/` and `xcuserdata/`.

       Any other call exits 2, naming itself. `GIT_DIR` points at a missing folder, so a call that reached the real `git` would fail.
     - **`xcodegen`** writes a fake `Apps/Lisa.xcodeproj` and logs its call.
     - **`lisa-verify`** is this attempt’s C1.6 binary, copied under `x1/c1-<k>/bin/` with its SHA-256, given through `LISA_VERIFY_BIN`, so no `swift` or SwiftPM runs inside a scenario.
   - **First use (H3):**
     - from a "main checkout" folder holding HEAD's tree, which lacks the script, §9.1's line with `1` and `<sha>` creates the try and worktree, copies a planted `Signing.local.xcconfig` before setup, creates the run (`--try`, `--run-id-file`), generates, records the generation, and sources the `env.sh` whose path the script printed;
     - the script prints its `LISA_VERIFY_BIN` warning on standard error, and nothing but the `env.sh` path on standard output;
     - `env.sh` holds exactly the three lines. Reading it with `source` in a fresh `bash`, and with `.` in a fresh `dash`, leaves `pwd` at the worktree and `RUN` and `TRY` set, including for a try root whose path holds a space and a `'`;
     - `run.json` holds the edited tree's synthetic commit, source `head`, and the `x1` block's bundle ID and team (the latter from the planted local file, proving the copy came first);
     - `Apps/Config/ProofCommit.local.xcconfig` reads `LISA_PROOF_COMMIT = <sha>`;
     - the generation record is clean, and the ledger holds `start`, `run` and `ready` for one invocation.
   - **Entry points:**
     - `pair-session OV-NEAR-MI-01 … --design A` without `--run` is refused, and no run is created;
     - with `--run` it prints the mapping and a nonce;
     - `run --mode device --case OV-APPLE-X1-02` and `run --mode device --area NEAR`, without `--try`, are both refused and write nothing (L6); so is `run` with a `--try` folder the ledger doesn't list;
     - `attempt` prints a nonce.
   - **Stopping and protecting evidence:**
     - **a missing revision (new, L5):** §9.1's line with a commit the stub doesn't hold runs no script, writes nothing anywhere, and leaves the shell's `RUN`, `TRY` and working directory as they were;
     - **a duplicate number (new, L5):** with try 1 complete, its `env.sh` in place and its run exportable, §9.1's line with `1` again is refused at `mkdir`. Nothing is sourced, so the shell keeps its earlier values; no `FAILED` is written into try 1, whose files stay byte-identical (hashes before and after); and the ledger holds the refused invocation apart from try 1's;
     - a stub `xcodegen` that exits 1 stops the script at that step, with `FAILED` naming it in the folder this invocation created; no `record-generation` runs; the ledger records the failure with the run ID already created (X7); and nothing is sourced;
     - **an unfinished try (L6; changed, U8):** in that try, `attach-build`, `import-diagnostics` and `observe` are refused ("setup didn't finish"). §9.5's diagnostic line, run without `env.sh`, writes a diagnostic return (X10);
     - **reuse of a finished try (new, U7):** after try 1 succeeded, `run --try <try 1>` is refused, naming its run. After try 2 failed at `xcodegen`, §9.1's line with `2` again and `run --try <try 2>` are both refused, try 2's files stay byte-identical, and its run still exports by §9.5's diagnostic line;
      - **Recovery without `env.sh`.** Use nondefault try, worktree, harness-home and test-binary paths containing a space and an apostrophe. Start with `RUN`/`TRY` unset. Invoke status with the configured roots and selected binary.
        - On try 2 run the emitted diagnostic command verbatim from an unrelated directory in a second fresh shell without root/binary overrides. Its return under try 2 identifies the run and failed xcodegen step. The default store and Swift are unused. Repeating refuses the existing export without changing it.
       - on a try left between `ready` and the rename (built under C1.7's roots as Y8 builds it), `x1-status` writes `env.sh`, and sourcing it gives the worktree, `RUN` and `TRY`;
     - **the blocked window fallback (H3):** in try 1, a blocked iPhone window log is attached (a fixture file, not seam output). The harness records it as a blocked diagnostic and says to start a new try. Try 2 is then started; try 1's files are byte-identical before and after, and its run still holds the blocked diagnostic.
   - **No seam output in these runs (H6).** The device runs here receive only fixture files the sheet would attach. `x1-cli`'s failure paths are tested in C1.5 (S10, S11, B11) through the kit pipeline and a synthetic store.
8. **[Linux-run] The file checks:**
   - the plan, project and ignore checks;
   - the script lint: `set -euo pipefail`, an `ERR` trap, no bash-4-only construct (`declare -A`, `${var,,}`, `mapfile`, `|&`, `&>>`), `env.sh` written in single quotes (no `printf %q`), the `LISA_VERIFY_BIN` warning, and standard output limited to the final `env.sh` path (L5).
9. **[Linux-run] Negative controls.** Each mutated copy must fail the named check, which executes the mutated code:

   | Mutation | Caught by |
   |---|---|
   | §7.3's six | the ios pass |
   | Misspelled identifiers | the type-checks |
   | `tap()` on the macOS path | the macos pass |
   | The press restored to `firstMatch` | the source check |
   | `ProofCellEvaluation` without its origin filter | O1, O2, O6 |
   | `ProofFetchEvaluation` without its origin filter | O7, O9 |
   | `ProofObservationRecorder` writing to the live run's sink | O7 |
   | `ProofObservationRecorder` passing the live configuration | O6, O8 |
   | A `ProofModel` callback reading `context` or `nearbyConfiguration` | C1.9a, the source check: the callbacks reference only their token |
   | `nearbyRecord` computing a status | C1.9b, the source check |
   | One of the three attachments without `.keepAlways` | C1.9c, the source check: each `XCTAttachment` named `lisa-proof-*` gets `.keepAlways` before its `add` |
   | A fingerprint over the main executable only | F3, B3 |
   | Smoke acceptance requiring qualification | S4, T1 |
   | A crash not recorded as a failure | S5 |
   | `attach-build` requiring `.xctestrun` for a failure | B11 |
   | A second build accepted | R5 |
   | The strict preflight using the iOS keys on the Mac | P9 |
   | Wildcards refused | P11 |
   | The debugging grant not checked | P10 |
   | A later FAIL hidden by a PASS | N9, E2 |
   | `results[]` not aliased | X5 |
   | The watch not recorded | W1 |
   | Coverage ignoring waiting | X6 |
   | `pair-session` creating an X1 run | C1.7 |
   | The script without the `ERR` trap | C1.7's failing stub |
   | `ProofCellEvaluation` taking the last entry's status | O10 |
   | `ProofFetchEvaluation` taking the last entry's status | O17 |
   | Both unenrolled faults mapped to one check | O13, O14, O18 |
   | The endpoint filter removed | O16 |
   | The application identifier built from the team | P15 |
   | The app's `get-task-allow` not read on iOS | P16 |
   | `x1-cli` stopping before `read-xcresult` | S10 |
   | `read-xcresult` accepting a recorded or unrelated bundle | S8, S9 |
   | An unresolved failed log deciding E-2 | B12, B14 |
   | The action's plan state not compared | W3 |
   | The ledger not written before `mkdir` | X7 |
   | Seam output accepted by a device run | K4 |
   | The harness's FAIL without the endpoint check | N12, N13 |
   | Device-level checks filtered by cell | O15 |
   | An interrupted echo mapped to FAIL | O19 |
   | Refusal checks taking any fault's entries | O20 |
   | Bundles read newest first, or an older one refused | S12 |
   | A mismatched bundle counted as a run of the build | S13 |
   | `report` ignoring unread bundles | S14 |
   | A stamped failed log left unresolved | B15 |
   | The product path assumed at `dd/Build/Products` | B16 |
   | The team entitlement required when absent | P9 |
   | The `export` command accepting a synthetic store | K5 |
   | `env.sh` written with `printf %q` | C1.7's `dash` case |
   | `pair-session` accepting another cell's pair or condition | N15, N16 |
   | Crediting without the cell's pair and condition | N15, N16 |
   | A refusal PASS on any unauthenticated report | O21 |
   | The unenrolled identity passing on the faulting device's TLS error | O26, N17 |
   | The oversize exercise left out of the required checks | O23 |
   | The preflight without the fingerprint recorded at attachment | B2 |
   | A failed log bound without this try's paths | B15 |
   | The `.xctestrun` looked for beside the `.app` | B16 |
   | An owner-observed run resolved without a later attributed pass | S15, X9 |
   | An unreadable bundle listed as unread at every rescan | S16 |
   | The sheet's line sourcing without checking the script's output | C1.7's duplicate-number case |
   | `FAILED` written into a folder the invocation didn't create | C1.7's duplicate-number case |
   | `run` accepting an X1 run without `--try` | C1.7, X10 |
   | `export` refusing a registered run whose setup didn't finish | X10 |
   | Any verdict other than `[1]` read as the peer's refusal | O22 |
   | The drive reading any receive error after sending as the peer's refusal | O24 |
   | The configured fault read instead of the applied one | O25 |
   | The receiver unable to send the oversize header | O23 |
   | `ProofFrameReader` reading the payload before checking the header | O23 |
   | A corroborated check credited without the peer's entry | N17, N18 |
   | Resolution by record order instead of start time | S17 |
   | An `x1-cli` log attributed by its content | B17, B18 |
   | A manual log attributed without this try's paths | B12, B17 |
   | A plan property outside D-78 item 15 reported as compared | W3 |
   | `run --try` creating a second run for one invocation | Y1, Y2 |
   | Registration read from the ledger's `run` entry | Y4, X8 |
   | `import-diagnostics` writing into an unfinished X1 run | X10 |
   | Observed refusals required to carry the check's fault | O27, Z3 |
   | A later refusal or failed exporter hides `.ready`, or a reused Design B pin joins different dials | O28, N17, Z3 |
   | `peer-verdict-positive` read as a refusal, or `[0]` as malformed | O21 |
   | The reverse direction's short drive recorded as a timing FAIL | O29, Z1 |
   | A genuine short completed exchange passing | O29, Z2 |
   | Design A passes on a status pattern, or transport-only/empty A2 or repeat imports satisfy the controls | O30, N23, T9 |
   | A decisive failure superseded by a later nonce | N22 |
   | An open cell counted as a pass or a failure | N21 |
   | A digest alone grants ownership, a foreign equal digest masks an exact receipt, or fallback follows a known receipt conflict | B17–B22 |
   | E-2 decided without a proven destination | B20 |
   | A comparison without its normalization (literal `$(…)`, `__TESTROOT__`, a trailing `()`) | W5, W6, W7 |
   | `setupComplete` ignores a matching fact or treats a partial directory as a readable run | X8, Y5–Y8 |
   | `env.sh` appearing before `ready` | Y7 |
   | A final version committed without C1's newest manifest listing it | C4 |

   A control whose mutation didn't apply is void.
10. **[Linux-run] `swift format lint`.**
11. **[Linux-run] The SHA-256 of every checked file.**

### CR. The commit replay (G9; changed for H6, J2 and U9), after C1 and before B's first commit

**[Linux-run]** CR uses no Git beyond `git show`, and never changes a file it has written.
1. **Inputs, written once.** `x1/replay-inputs/head/` is HEAD's tree, exported with `git show HEAD:<path>` per file (the file list from `git show HEAD:<dir>/`, recursively). A step's input is the authored version named in CR attempt `k`'s manifest, `x1/versions/step-<n>/v<j>/<path>` (L7, U9), never the working tree.
2. **One fresh tree per step, each path written once (changed, U9).** For each step `n` of B, in commit order (lettered steps, and steps 35, 36, 41, 47 and 48 after step 27, included), every path's state at `n` is worked out first. It is the version of the last step at or before `n` that touched the path, or "absent" if that step removed it, or HEAD's file if no step did. A new folder, `x1/replay-<k>/step-<n>/`, then gets each present path written once; an absent path, such as `X1.xctestplan` from step 25 on, isn't written. No tree is edited after it is filled, and none is removed. Place 53a immediately before 53 and compile both prefixes independently.
3. **The check per tree:**
   - **an `Apps/Proof` file or the UI test file:** the ios and macos type-check of that tree, with C1.1's stand-ins and modules;
   - **a `Harness/Sources` file:** `swift build --package-path x1/replay-<k>/step-<n> --scratch-path .build/r2-replay --only-use-versions-from-resolved-file --target lisa-verify`. The one scratch path is reused across the trees (J2): it is SwiftPM's own output, which `CONSTRICTION.md` doesn't count as temporary files, and a build folder per step wouldn't fit. The resolved-file option keeps SwiftPM from rewriting the tree's `Package.resolved`, and CR hashes each tree before and after its build to show it unchanged;
   - **a plan, `project.yml`, `.gitignore` or the xcconfig:** the file checks;
   - **the script:** C1.8's lint.
4. **Every step must pass.** C4 compares each commit with the SHA-256 that the passing attempt's manifest names, and a final version also with C1's newest manifest (V7).
5. **The intermediate versions (L7; extended, U2):** at steps 13–15 the tree holds the old `ProofModel` with both the old and the new functions, and must type-check; at step 16, the new `ProofModel`; at steps 16a–16c, the versions without the old functions, which must type-check after the migration. The same holds for step 12c's authentication beside the old `run`, until 16d removes it, and for 12b's refusal cases, until 16e. The 5-group replays in its commit order, 5a, 5b, 5c, 5e, 5f, 5g, 5d, 5h, and step 12k after step 12a (V7). Four premature-removal controls and three premature-order controls must fail:
   - step 13's version with the old functions already removed fails at step 13, where the old `ProofModel` still calls them;
   - step 16a's version applied before step 16 fails there;
   - step 16d's version applied before step 12h fails there, the runner still calling the old `run`;
   - step 16e's version applied before step 16d fails there;
   - step 5d's version applied before step 5g fails there, since it uses 5g's endings (new, V7);
   - step 12k's version applied before step 12a fails there, since it reads 12a's report fields (new, V7).
   - as an additional order control, replay step 53 before 53a and require the missing probe dependency to be detected. Normal prefixes for 12g1, 12g2, 12h and 12i compile in that order.
6. **A retry (new, U9):** a failing step's fix is saved as a new version, a new manifest `k+1` is written, and CR runs again from the start into `x1/replay-<k+1>/`. Nothing from attempt `k` is reused or overwritten; the scratch path alone is shared (J2). If the fix changes a final version, full C1 runs again on the corrected bytes in a fresh C1 attempt and writes its next manifest. CR's attempt passes only when C1's newest manifest lists every final version it replayed (V7). C1 rebuilds its source-dependent packages, executables and controls in a new attempt. Rerun full C1 for a changed final snapshot. Passing CR records the exact passing full C1 manifest path and digest. Compare the complete final snapshot before committing.

**Two more checks:**
- the last step's tree equals the working tree, which holds the final authored versions, file by file;
- a duplicate-declaration scan finds no top-level type declared twice in any step's tree. This would have caught revision 5's `ProofDesign`.

### C2. After D's edits

1. **[Linux-run] `CASES.md`:** `cases --markdown`, from B's committed code, equals the edited `CASES.md`.
2. **[Linux-run] The sheet:**
   - every command and option it uses appears in §14;
   - its X1 steps contain no Product › Run;
   - its rebuild instruction says a new try.

   Its control is a copy with a `$D-2` rebuild.
3. **[Linux-run] Privacy.**
4. **[Linux-run] The SHA-256 of each document.**

### C3. Before each record commit (C3a–C3f)

**Each exact version that will be committed is checked:**
- **privacy;**
- **numbering:** D-77, D-78 and D-79 are free, and each version adds exactly its one decision;
- **M1-8d's results:** each traced to its log;
- **its SHA-256.**

`docs/DECISIONS.md` is checked three times (versions 1–3), and `docs/VERIFICATION-SCENARIOS.md` twice (C0, then C3d).

### C4. After the last commit

- **[Linux-run] The versions:** for every commit of §7 that adds or changes a file (steps 1, 3–61 with the lettered steps, 63–68 and 70–75), the SHA-256 of `git show <commit>:<path>` equals the SHA-256 that the manifest of the phase which checked it names (L7, U9; changed, V7): CR's passing attempt for B's steps, and, for a final version, C1's newest manifest as well; C2's for D's documents; and C0's and C3's for the records. Steps that change one file twice (13 and 16a, 14 and 16b, 15 and 16c, 12c and 16d, 12b and 16e) each match their own version. C4 verifies the passing CR’s C1 manifest identity and digest against the latest completed C1 attempt. A stale, failed, incomplete or mismatched attempt cannot qualify final bytes.
- **[Linux-run] The removal (H6):** for step 25's commit, `git show --name-status --format= <commit>` lists exactly `D Apps/OwnerVerification/TestPlans/X1.xctestplan`; `git show <commit>:Apps/OwnerVerification/TestPlans/X1.xctestplan` fails; and the path is absent from the working tree and from `git show HEAD:Apps/OwnerVerification/TestPlans/`.
- **[Linux-run] The state:** the tree is clean, and `plans/R2.md` is unchanged.
- **[Linux-run] Dry runs, registered and not (changed, U8):** with a test harness home and try root under `.tmp`, `run --mode device --session X1 --dry-run` gives "refused: X1 runs start with x1-start-try.sh" without `--try`, and "accepted" with a registered, open `--try`. Neither claims the try or writes anything. C1.7 already covered the real writes.

## 9. Attempt 3: the owner's sheet (`Harness/docs/SETUP-APPLE.md`)

**One rule for rebuilds.** A try is one worktree, one run and one build per device. A new build of any device means a new try: the next number, with its own worktree, run and folders. Earlier tries are never reused, and their existing evidence is never overwritten. Reinstalling the run's own build isn't a build. A same-build retry of an N-1 cell uses a new nonce, and a same-build retry of an E-1 case a new attempt.

### 9.0 Once

- **On the iPhone and iPad:** Developer Mode, and Settings › Developer › Enable UI Automation.
- **The UDIDs:** from Window › Devices and Simulators, or, in a try's worktree, from `xcodebuild -project Apps/Lisa.xcodeproj -scheme LisaProof -showdestinations` (A-12).
- **Signing:** if you use a `Signing.local.xcconfig`, keep it in your main checkout's `Apps/Config/`. The start script copies it into each worktree before setup.
- **iPhone and iPad path:** if an earlier window build there showed no device fields (A-2), use the command line for those two from the start of a try, and keep the window for the Mac.
- **Your shell:** the commands work in zsh, macOS's default, and in bash (A-22). The start script always runs under `bash`.
- **Don't use Product › Run for X1.**

### 9.1 Each try: one command

From your main Lisa checkout, after fetching the commit, run the script **from that commit** (your working tree needn't contain it):

```sh
cd ~/lisa                                   # your main Lisa checkout
git fetch origin                            # or however you receive the commit
SCRIPT="$(git show <commit>:Harness/scripts/x1-start-try.sh)" && ENV_FILE="$(bash -c "$SCRIPT" x1-start-try <n> <commit>)" && [ -n "$ENV_FILE" ] && source "$ENV_FILE"
```

Put the commit, in both places, and `<n>`, the next unused try number, into the third line, and keep it one line: each part runs only if the one before it succeeded. A commit without the script, a refused try number or a failed step sources nothing, so your shell never picks up an older try.

- **What it does:** with the default roots it notes the try in `~/LisaVerify/x1a3/tries.jsonl`, creates `~/LisaVerify/x1a3/try-<n>/` and `~/lisa-x1a3-try<n>/`, both refused if they exist, checks the commit and the clean tree, copies your signing file, creates the X1 run, generates the project, records the generation, records the setup as complete, and only then writes `env.sh`.
- **On a failure,** it stops at the failing step and notes it in the ledger, writing `FAILED` only into a try folder it created itself. Nothing is sourced. Start the next try number after fixing the cause.
- **On success,** the line sources the new try's `env.sh`, which sets `RUN` and `TRY` and moves to the worktree.
- In another terminal restore the try, worktree and harness-home overrides used by the interrupted start, including the absolute test CLI if one was configured. Use the interrupted try number here.

  ```sh
  try_number=2 # replace with the interrupted try number
  worktree="${LISA_X1_WORKTREE_ROOT:-$HOME}/lisa-x1a3-try${try_number}"
  try_folder="${LISA_X1_TRY_ROOT:-$HOME/LisaVerify/x1a3}/try-${try_number}"
  (cd "$worktree" && if [ -n "${LISA_VERIFY_BIN:-}" ]; then "$LISA_VERIFY_BIN" x1-status --try "$try_folder"; else swift run lisa-verify x1-status --try "$try_folder"; fi)
  ```

  - **Complete:** source the exact quoted `env.sh` path printed by status, which reconstructs the file if missing.
  - **Anything else:** it names the state the try stopped in, and, if the try has a run, prints that run's diagnostic export command (§9.5). Never source a file from such a try; start the next try number.
  - If `cd` fails, check the recorded try and worktree roots. If setup stopped before creating the worktree, there is no run to export. The next try discloses the invocation.

### 9.2 Each destination: My Mac, then the iPhone, then the iPad

**Set the destination's values** in the try's terminal, with the line for that destination:

```sh
D=mac;    CASE=OV-APPLE-X1-01; PLAN=X1-macOS
D=iphone; CASE=OV-APPLE-X1-02; PLAN=X1-iOS; UDID='<iPhone UDID>'
D=ipad;   CASE=OV-APPLE-X1-03; PLAN=X1-iOS; UDID='<iPad UDID>'
```

**In Xcode's window (preferred).** The harness refuses any step out of this order. First run `mkdir "$TRY/$D" && echo "$TRY/$D/dd"`; `mkdir` fails if the folder exists. For the first destination, open the try's project with `open Apps/Lisa.xcodeproj`, after closing any Lisa project from another checkout: a build from another checkout's project uses up the try.
1. **DerivedData:** File › Project Settings… › Derived Data: Custom Location, the path printed above.
2. **Scheme and destination:** scheme LisaProof; the physical device; Product › Test Plan › `$PLAN`.
3. **The build:** Product › Build For › Testing.
4. **The log:** Report navigator › that build, with All and All Messages; export it to `$TRY/$D/build.txt`.
5. **Attach:**
   - **My Mac:** `swift run lisa-verify attach-build "$RUN" $CASE --log "$TRY/$D/build.txt" --derived-data "$TRY/$D/dd"`
   - **iPhone or iPad:** the same, with `--device "$UDID"` added.
   - **Accepted:** it writes `$TRY/$D/paths.sh`. Run `. "$TRY/$D/paths.sh"`, which sets `APP` to the product.
   - **A build that failed:** attach its log the same way. It decides E-2 only when the harness owns it, proves its destination and finds a compile or link failure (D-78 item 5, §12.1). On the Mac, a log whose own paths tie it to this try does all three. On the iPhone or iPad, a window log also needs its identity line naming that device, which it has only if the identity script ran. Otherwise it is kept as a diagnostic, and E-2 waits, with the three findings in its cause. Either way this device takes no other build in this try. For a decisive record of a failure the window log can't give, start a new try and build this device with `x1-cli`.
   - **Blocked or refused** ("start a new try and use x1-cli for this device", or any other refusal): this try can't continue. Run the §9.1 commands with the next `<n>`. In the new try, **every destination is done again**, since a run holds one build per device and N-1 and E-1 need all three in one run: the Mac by the window if you like, and a blocked device (and the other iPhone or iPad, if it also lacks device fields) with `x1-cli`. The old try stays untouched and is disclosed (§11.2).
6. **Preflight:**
   - **My Mac:** `swift run lisa-verify preflight apple --app "$APP" --run "$RUN" --case $CASE`
   - **iPhone or iPad:** `swift run lisa-verify preflight apple --app "$APP" --run "$RUN" --case $CASE --device "$UDID"`

   It must end with `ready`.
7. **The smoke tests:** Product › Perform Action › Test Without Building.
8. **The result:** `swift run lisa-verify read-xcresult "$RUN" $CASE`. It reads every new bundle in this device's folders, oldest first, so run it after each test action, or once after several.
   - **On the first passing run,** it prints "accepted, pending qualification". The row becomes PASS after step 10.
   - **A failed or crashed run** is recorded as such, and so is a bundle that tested another build ("mismatch").
   - **If a test action ended without a bundle,** record it: `swift run lisa-verify read-xcresult "$RUN" $CASE --no-bundle --observed "…"`, saying what Xcode showed, without names, paths or identifiers.
9. **Launch the tested build.** "This build" must show the preflight's prefixes.
   - **The Mac:** quit LisaProof if it is running, then `open "$APP"`. If "This build" differs, run step 6's `preflight` again: if it no longer ends with `ready`, the product in `$APP` was rebuilt, and only a new try can continue; if it does, quit LisaProof and `open "$APP"` again. Nothing is installed on the Mac.
   - **iPhone and iPad:** launch it from the home screen. If "This build" differs, run step 6's `preflight` again: if it no longer ends with `ready`, only a new try can continue; if it does, install that product with `xcrun devicectl device install app --device "$UDID" "$APP"`, or Devices and Simulators › Installed Apps › +, and launch it again. That isn't a rebuild.
10. **The self-check:**
    - enter `$RUN`;
    - press "Run the portable-module check and write its record";
    - "Export results.jsonl";
    - `swift run lisa-verify import-diagnostics "$RUN" <file>`.
11. **The report:** `swift run lisa-verify report "$RUN"`. Go on to the next destination once this device's E-2 row and smoke row are both PASS.
    - **If a row is FAIL,** X1 can't pass in this try. Carry on with the other destinations to collect their evidence for the fix, or stop; either way, end the try with §9.5.
    - **If a row is waiting or open,** its cause says what is missing.

**On the command line (equivalent):**
- **My Mac:** `swift run lisa-verify x1-cli "$RUN" mac --try "$TRY"`
- **iPhone or iPad:** `swift run lisa-verify x1-cli "$RUN" $D --try "$TRY" --udid "$UDID"`

After a successful CLI pipeline, `. "$TRY/$D/paths.sh"`, and steps 9–11. On iPhone/iPad an exact CLI receipt proves destination even with empty identity device fields and no invocation echo. Keep all successful-product and preflight requirements.
- **What it runs:** steps 1–8 above, each logged to a new file.
- **On a failure:** it stops at the first failure, after recording it. A failed test action is read before it stops. With no readable bundle it records "tooling failure, unresolved", and you may rerun only the tests with `x1-cli … --tests-only` (the same build; not a rebuild).
- **If it stopped after a `ready` preflight** (a test failure), steps 9–11 still decide E-2.
- **An existing destination folder** is refused.

### 9.3 N-1 and E-1, in the same run, once all three E-2 rows are PASS

- **Once per installation, before the first cell** (the first try on a device, or after LisaProof was deleted from it), the proof roster, as `SETUP-APPLE.md` §3 keeps it:
  1. On each device, Roster tab: enter a label (`mac`, `iphone`, `ipad`).
  2. On the Mac press "Generate on this device", turn on "Show setup text", and enter that `lisa-proof-setup:1:` text on the iPhone and iPad.
  3. Enter every other device's `lisa-proof-card:1:` text on each device ("Add peer card"). Universal Clipboard or AirDrop is fine; nothing secret is in a card.
  4. For Design B: "Provision Design B identity" on each device. The card then carries the TLS key's pin, so re-share the updated cards.

  If a device's Roster tab is empty when a later try starts, do these steps again on it.
- **Design A's probe, once in the run, before any Design A cell (D-79 item 8),** on the Mac and the iPhone, on shared Wi-Fi, with Design A selected. For each of `OV-NEAR-PROBE-A-01`, `OV-NEAR-PROBE-A-02` and `OV-NEAR-PROBE-A-03` in turn:
  1. Run `swift run lisa-verify pair-session <probe case> --design A --run "$RUN"`. It prints each device's role, and the fault and suite policy each device must carry. Use each printed literal unchanged in the app.
  2. On both devices, enter the run ID, probe case, role, pair, condition and nonce as for a cell, and set the printed fault and suites.
  3. Start both and follow `lisa-verify guide <probe case>` until each device has three distinct terminal outbound and three distinct terminal inbound observations meeting the case’s control, or record why collection could not finish.
  4. Finish, export and import, as for a cell.

  Read `swift run lisa-verify report "$RUN"`. `waiting` identifies missing observations. Close an incomplete diagnostic explicitly after Finish has recorded the stop or missing-control reason for that case. Then report `inconclusive`. `inconclusive` or `diagnostic-pattern-observed` leaves identity inconclusive. Pause A’s sweep and run B independently. For `tls-completed-unenrolled`, run the first real A cell once. Its own qualified faulted outbound `.ready` decisively fails A. Otherwise preserve any independently qualified real-cell failure, or leave A undecided and refer continuation to the owner (A-26).
- **N-1, for each cell and design:**
  1. Run `swift run lisa-verify pair-session <cell> --design A|B --run "$RUN"`. It takes the cell's pair and condition from the catalogue and prints them, with each device's role (the first device sends); `--devices` and `--condition`, if you give them, must match.
  2. On both devices, enter the run ID, case ID, role, pair, condition and nonce in the Results tab. In the Nearby tab, choose the design and set the harness role.
  3. Start, which locks the context; follow `lisa-verify guide <cell>`; Stop. Let each session's timed exchange finish, a few seconds after the session code appears, before you force-quit an app or turn Wi-Fi off. An exchange you interrupt is recorded as interrupted, which neither passes nor fails.
  4. "Finish cell: write the result record", then export and import.

  **Retrying a cell’s design** issues a new `pair-session` nonce. Repeat its ordinary checks under the new nonce. Keep older evidence, including records imported afterward.

  **Stop a failed design** when `report` finds a qualified decisive real-cell failure under any of its issued cell nonces (D-79 item 6). This includes `.ready` on the cell’s faulted unenrolled dial with any probe outcome. The report gives the cell and check. Leave remaining cells unrun and continue with the other design. A retry can supersede ordinary timing, reconnection, deduplication, permission or rejoin failures.
- **E-1, for each `FETCH` case on each device:**
  1. Run `swift run lisa-verify attempt $RUN <case> --device <d>`, and enter its nonce in the Results tab's nonce field.
  2. Run the subcases, and set the owner observation.
  3. "Finish case: write the result record", then export and import.

  **A retry** is a new `attempt`. A subcase run under the wrong network condition records a failure; start a new attempt for that case and device.
- **Refusal exercises** are separate in each direction where a cell is exercised. Wrong exporter binding, unenrolled identity and unenrolled operation key each have their own check. The two unenrolled faults apply only to outbound connections from the faulting device.
  - For B identity, run one designated outbound against one designated listener with a newly generated one-use unrostered leaf key. Isolate it from automatic/parallel/retry dials and export both endpoints. Retrying requires another leaf key. Record unavailable isolation or a missing leaf observation as incomplete.
  - For A follow the diagnostic stop/confirmation rule. A qualified real-cell faulted outbound reaching `.ready` decisively fails either design. A drop, malformed reply or generic TLS error cannot verify refusal.
- **The oversize frame header, in both directions,** in every cell proposed for PASS: once with the fault on the pair's first device, once on the second. Whichever device carries it sends the header, and the other must refuse it before allocating; each device's record needs its own refusal. When the receiver carries the fault, that session records no timing, and that isn't a timing failure. Timing comes from completed exchanges: the sender's from any full drive, the receiver's only from a session in which neither device carries the oversize fault. A missing direction keeps the cell open.
- **A refusal check that failed** is a decisive failure: no later pass, under that nonce or a new one, clears it.
- **Assumptions S-1 and S-3,** when you observe them: `swift run lisa-verify assumption "$RUN" S-1 --status held|not-held --observed "…"`. For `not-held`, say briefly what you saw (at most 500 characters; the return carries a redacted 280-character excerpt). Leave out names, paths and identifiers.

### 9.4 If a plan's target needs re-adding

1. **Stop.** That try can't verify X1. At §9.5, record `--status repaired`.
2. Re-add the target in Xcode if you want to see what Xcode changes. Sharing the resulting `git diff` is your choice.
3. Claude commits a corrected plan, and you start a new try at that commit.

### 9.5 At the end of a try

First, say whether you repaired a test plan at any time in this try, even if you restored it:

```sh
swift run lisa-verify assumption "$RUN" test-plans --status not-repaired      # or: --status repaired --observed "…"
```

Then:

```sh
swift run lisa-verify report $RUN > "$TRY/summary.txt"
for d in mac iphone ipad; do swift run lisa-verify export $RUN --redacted "$TRY/return-$d.json" --device $d; done
swift run lisa-verify export $RUN --redacted "$TRY/return-run.json"
```

`export` refuses an existing file, and samples the checkout.

**If setup is incomplete**, ask `x1-status` about the actual try (§9.1). For a readable X1 run, execute its diagnostic line verbatim. It enters the recorded worktree, passes the effective harness home, uses the selected CLI and supplies the literal run ID and new absolute export path in this try. It needs no `RUN`, `TRY`, caller working directory, sourced `env.sh` or repair declaration. Unreached facts read `unavailable`. A claimed but unreadable or missing `run.json` is reported locally and disclosed by the next return’s ledger.

## 10. Worked examples, traced to the reviewer's verdict

The values are synthetic: run `R`, commit `C` (40 hexadecimal characters). Every step that needs a real Apple run carries its assumption (§13). T1–T9 execute these traces on synthetic evidence.

### 10.1 The Mac path, in its real order (G1)

| # | Owner action | Harness result |
|---|---|---|
| 1 | §9.1's line with `1` and `C` | Run `R`, at commit `C`, source `head`, registered in the ledger; the xcconfig; generation clean; the printed `env.sh` sourced |
| 2–4 | DerivedData `$TRY/mac/dd`; Build For Testing; export | `build.txt`, with the identity line (action `6f1c2d4e`; `model` and `device-sha256` possibly empty) [A-2, A-3] |
| 5 | `attach-build R OV-APPLE-X1-01 --log … --derived-data …` | "accepted"; the log's sources under this try's worktree; `Debug/LisaProof.app` from the `CodeSign` path, and one `.xctestrun` for `X1-macOS` in `Build/Products/`; fingerprint `9b0e…` recorded; plans listed; watch unchanged and clean; `paths.sh` written [A-8, A-14, A-25] |
| 6 | `preflight … --run R --case OV-APPLE-X1-01` | macOS keys; signing team = run's = profile's; app ID authorized; `com.apple.security.get-task-allow` true; fingerprint `9b0e…`, as recorded at attachment; `ready` [A-13] |
| 7–8 | Test Without Building; `read-xcresult R OV-APPLE-X1-01` | one new bundle in the Mac's folders, `attribution: app-build`; both tests passed; 0 system failures; the three attachments present, kept by `.keepAlways` [A-7, A-9–A-11, A-16]; app build `6f1c2d4e`, the ready preflight's; **"accepted, pending qualification"** |
| 9 | `open "$APP"` | "This build": `C`, `6f1c2d4e`, `9b0e…` [A-1] |
| 10 | Self-check; import | The record: PASS, macOS, `macosx27.2`, `C`, `6f1c2d4e`, `9b0e…` |
| 11 | `report R` | `OV-APPLE-X1-01: PASS (qualified build 6f1c2d4e)`; `smoke mac: PASS` |

**The reviewer sees:**
- `x1.devices.mac.e2.verdict = "PASS"`;
- `x1.devices.mac.smoke.verdict = "PASS"`;
- `x1.devices.mac.smoke.runs[0].outcome = "passed"`;
- `x1.devices.mac.smoke.runs[0].attachments.{commitMatches, appBuildQualified} = true`.

Before step 10, the same fields read `smoke.verdict = "pending qualification"`.

### 10.2 A delayed observation, with its captured configuration (G6)

1. **The setup:** in run `R`, cell `OV-NEAR-MI-01`, design A, nonce `N1`. The Mac's fault picker is "wrong exporter binding". Start captures origin `O1`, with fault wrong-binding and suite forward-secret-only.
2. **The pending report:** the Mac's session report is still pending when the owner presses Stop. The owner sets the fault picker to "none", runs a second `pair-session --design A` (nonce `N2`), and enters `N2`.
3. **The late report** arrives.
   - It is interpreted with `O1`'s captured fault, so it credits `wrong-binding-refused`, not a plain session.
   - It is written to `R`'s store with origin `N1`.
4. **Under `N2`:** Finish counts only `N2`'s entries. The late entry is ignored ("other nonce", 1), and `N1` is superseded.

**The reviewer sees:**
- `x1.n1.designs.A.cells["OV-NEAR-MI-01"].status = "waiting"` (wrong-binding not yet observed under `N2`);
- `….sender.ignoredEvidenceEntries = 1`;
- `….supersededNonces = 1`.

**The fetch variant:**
1. The iPhone's owner observation for `FETCH-03` is set under attempt `a1`.
2. A new `attempt` issues `a2`, and Finish runs under `a2`.
3. The `a1` observation isn't counted, so `x1.e1.cases["OV-APPLE-X1-FETCH-03"].platforms.iOS = "waiting"` (owner observation not recorded under `a2`).

### 10.3 Matching metadata, disjoint sessions (F3; unchanged)

**The setup:**
- **The cell:** `OV-NEAR-MP-02`, design B, current nonce `N7`. Both builds are qualified.
- **The records:** both pass, and match the run, case, condition, nonce, design, roles and harness roles.
- **The sessions:**
  - the Mac's codes are `[K1, K2]`, with `K1` its timed session, and its peers `[dX]`;
  - the iPad's codes are `[K9]`, and its peers `[dY]`.

**The result:** there is no shared code, and neither device names the other as a peer.

**The reviewer sees:**
- `x1.n1.designs.B.cells["OV-NEAR-MP-02"].status = "evidence mismatch"`;
- `sharedSessionCodes = 0`;
- `peersCrossMatch = false`;
- B isn't eligible while the cell isn't PASS;
- no FAIL.

### 10.4 A rebuild after partial success, under one rule (G4)

**The situation:** in try 1 (run `R1`), the Mac's build `6f1c` and the iPhone's `a7d0` are qualified, and `MI-01` (A) is credited on both. Against the sheet, the iPhone's app is then rebuilt with Product › Run (`b2e5`), and `MI-02` (A) is finished on it.

**`R1`'s report:**
- `MI-02` (A) is "waiting: the receiver's record isn't credited: b2e5 isn't this run's iPhone build";
- `x1.devices.iphone.uncreditedRecords = [{case: OV-NEAR-MI-02, reason: "not this run's build"}]`;
- E-2 `-02` is still PASS (`a7d0`);
- coverage is open.

**Branch (a), a reinstall,** possible only while `a7d0`'s product is still in `$TRY/iphone`: `preflight` on the `APP` of `$TRY/iphone/paths.sh` still ends with `ready` and `a7d0`'s fingerprint (J7). If `b2e5` was built into the same DerivedData, it replaced that product, and only branch (b) remains. Otherwise reinstall it (§9.2 step 9):
- "This build" shows `a7d0`.
- `MI-02`'s iPhone side is measured again under a new nonce, and credited.
- `R1` continues. No rebuild happened in the run's terms.

**Branch (b), a new build is needed:**
- **A new try:** the owner runs §9.1 with `2` and `C`, which creates run `R2`, a new worktree and new folders.
- **Redone:** all three destinations and all of N-1 and E-1 are redone in `R2`.
- **Kept:** `R1` stays untouched.
- **The reviewer sees:**
  - `R2`'s four returns;
  - in `return-run.json`, `x1.otherTries = [{run: R1, complete: false, e2: {...}, uncreditedRecords: 1}]`.

  `R1` is disclosed, never merged.

### 10.5 A genuine compile failure, and a crash after a green run (G3, H4)

**The compile failure, through the owner's command:** `x1-cli "$RUN" ipad --try "$TRY" --udid …`.
1. `x1-cli` writes its action record, then runs `xcodebuild`, which exits 65 with an `error:` in `SwiftCompile … ProbeDialer.swift`. There is no identity line and no `.xctestrun`.
2. `x1-cli` attaches the failed log, which matches its action record, writes `FAILED (step build, status 65)`, and stops before `preflight`.

The reviewer sees:
- `x1.devices.ipad.e2.verdict = "FAIL"`;
- `….builds[0].build = {attribution: "x1-cli", destination: "proven", destinationSource: "x1-cli", failure: {class: "compile", firstErrors: ["Proof/Fetch/ProbeDialer.swift:<line>"]}}` (V5);
- the iPad's smoke row is "waiting";
- coverage is open.

**The same failure from the window (changed, V5):** a log whose own paths don't tie it to this try is `attribution: "unresolved"`. One whose paths do is `log-paths`, but on the iPad its destination is proven only by an identity line naming the iPad. Without one, `x1.devices.ipad.e2.verdict = "waiting"`, cause "owned (log-paths), destination unproven, compile failure", and a decisive record needs `x1-cli` in a new try. On the Mac, the same log owned by its paths decides, since the Mac's own folder proves its destination (B19).

The fix is a new commit, and so a new try.

**The crash, from the window:** the iPhone's first smoke run passed and is qualified. A second Test Without Building crashes before writing attachments. `read-xcresult` finds the one new bundle in the iPhone's DerivedData, for the iPhone and `X1-iOS`, and records it as `crashed`, `attribution: location`. Had the owner run the tests again before reading, both bundles would be recorded, oldest first; had the owner never read it, the row would show "unread test action" (J8).

**A failed test action through `x1-cli`:** `test-without-building` exits 65; `x1-cli` reads the bundle before stopping, so the run is recorded `failed`. With no bundle, `outcome: unresolved-tooling`.

The reviewer sees:
- `x1.devices.iphone.smoke.verdict = "FAIL"`;
- `runs = [{outcome: passed}, {outcome: crashed, attribution: location}]`.

The earlier PASS doesn't hide it.

### 10.6 Conflicting records (G7)

| Sequence | Verdict the reviewer sees |
|---|---|
| `MI-03` (B), sender, nonce `N3`: PASS, then FAIL | `x1.n1.designs.B.cells["OV-NEAR-MI-03"].status = "FAIL"` |
| The same, FAIL then PASS within `N3` | `FAIL` |
| Ordinary timing FAIL within N3, then timed PASS under issued N4 | The timing check passes, with `supersededNonces = 1`. A qualified decisive real-cell FAIL under N3, even if first imported after N4, instead leaves the design failed. |
| `FETCH-05` on the iPad, attempt `a1`: FAIL, then PASS | `x1.e1.cases["OV-APPLE-X1-FETCH-05"].platforms.iPadOS = "FAIL"` |
| The same, then a new attempt `a2` with PASS | `PASS`, with `a1` superseded |
| `MI-03` (A), sender, nonce `N3`: `wrong-binding-refused` FAIL, then PASS, **then one Finish** (H1) | The record's check is FAIL (`decidedBy` the FAIL entry), so the cell is `FAIL` |
| Only the unenrolled-identity fault run under `N3` | `unenrolled-operation-key-refused` open; the cell `waiting` |
| A FAIL entry whose origin names the receiver's role on the sender's record | Set aside as "wrong endpoint"; the cell isn't decided by it |
| A FAIL record from the iPad, as receiver, on `MI-03` (pair `mac,iphone`) (J4) | "not credited: wrong endpoint"; the cell isn't FAIL |
| The sender's credited FAIL on `MI-03`, with no receiver record (J4) | `FAIL`: a failure needs no shared session |
| Under `N3`, the receiver's echo interrupted by a force-quit, then a complete exchange (J5) | `100-frames-timed` PASS on that record, with one interrupted entry listed |
| `pair-session OV-NEAR-MI-01 --devices mac,ipad` (L1) | Refused; nothing is issued |
| `MI-03` (A), the Mac faulting with wrong exporter binding, the link dropping before the verdict (L2, U2) | `receive-interrupted` on the Mac's record, deciding nothing; open until a later pass under `N3` shows `peer-verdict-negative` |
| `MI-03` (A), with no oversize exercise (L2) | `oversize-header-refused` open in both records; the cell `waiting` |
| `MI-03` (A), the Mac configured with the unenrolled operation key: the iPhone's healthy session to the Mac first, then the Mac's faulted dial, refused by `verdict [0]` (U1) | `unenrolled-operation-key-refused` PASS on the Mac's record, from the dial; the healthy session decides nothing about it |
| The same, with the faulted dial first (U1) | The same |
| `MI-03` (A), the oversize header from the Mac only (U3) | The iPhone's record PASS, the Mac's open; the cell `waiting` |
| `MI-03` (B), isolated fresh one-use Mac leaf key, iPhone directly refuses the same unrostered pin | Receiver identity PASS on this single trial |
| Same pin on two N3 dials, or presented under N2 | Uncorroborated. Another fresh one-use trial under N3 may qualify. |
| The qualified faulted Mac dial reaches `.ready` before exporter failure with no receiver record | Decisive FAIL even after a later valid refusal. |
| `MI-03` (A), under `N3`: the iPhone, as receiver, carrying the oversize fault, so the Mac's drive refuses its header and ends short; then the Mac carrying it, after a full exchange; then a session with no fault (V3) | Both records' `oversize-header-refused` PASS; `100-frames-timed` PASS, the Mac's from its full drives, the iPhone's from the no-fault session's echo; the short drive records no timing |
| `MI-03` (A), the receiver's echo ending "done" after 40 frames (V3) | `100-frames-timed` FAIL on the receiver's record, which a new nonce can supersede |
| A has a qualified real-cell decisive FAIL. B has nine fully corroborated passing cells. Other A cells are unrun. | A failed, B eligible, B selected, `selection.concluded = true`. |
| B has eight PASS cells and `IP-03` is uncorroborated | B undecided, selection open, X1 open. |

### 10.7 A blocked window build, then a new try (H3)

1. Try 1, run `R1`: the Mac passes by the window. The iPhone's window export has empty device fields; `attach-build` records it as blocked and prints "start a new try and use x1-cli for this device".
2. The owner runs §9.1's line with `2` and `C`. Run `R2` is created, and the line sources try 2's `env.sh` only once try 2's setup has finished.
3. In `R2`: the Mac by the window, the iPhone and the iPad with `x1-cli`, then N-1 and E-1.
4. `R1`'s files are untouched.

The reviewer sees, in `R2`'s `return-run.json`:
- `x1.otherTries = [{run: R1, complete: false, devices: {mac: {e2: "PASS"}, iphone: {build: "blocked"}}}]`;
- `x1.tryLedger = [{try: 1, ready: true}, {try: 2, ready: true}]`;
- `x1.devices.iphone.builds[0].build.destinationSource = "x1-cli"`. The matching action receipt proves R2’s iPhone destination when both device fields and the invocation echo are absent (A-2, A-5).

### 10.8 A no-bundle report, an old green bundle read late, then a later pass (U4)

1. At 10:00 the iPhone's test action passes, and its bundle (`<bundle-1>`) isn't read yet.
2. At 10:05 a second test action ends without a bundle. At 10:06 the owner records it with `--no-bundle`, so its `reportedAt` is 10:06.
3. At 10:07 `read-xcresult` reads `<bundle-1>`: a passed run that started at 10:00, before 10:06, so it doesn't resolve the report. The row reads "tooling failure, unresolved".
4. At 10:10 a third test action passes (`<bundle-2>`, started 10:10). Read at 10:12, it resolves the report.

The reviewer sees `x1.devices.iphone.smoke.runs = [{index: 0, outcome: passed, referenceTime: 10:00}, {index: 1, outcome: unresolved-tooling, attribution: owner-observed, referenceKind: reportedAt, referenceTime: 10:06, resolvedBy: {index: 2, startedAt: 10:10}}, {index: 2, outcome: passed, referenceTime: 10:10}]`, and the row PASS once the build is qualified.

### 10.9 Design A diagnostics and first-cell confirmation

1. Run `OV-NEAR-PROBE-A-01`, `OV-NEAR-PROBE-A-02` and `OV-NEAR-PROBE-A-03` under separate nonces on Mac/iPhone shared Wi-Fi. Collect three distinct terminal outbound and inbound observations per endpoint in every case. A1 fails before `.ready` at TLS with `s1`/`s2`, A2 likewise with disjoint `s3`/`s4`, A3 authenticates in both network roles.
2. `report` gives `x1.n1.probeA.verdict = diagnostic-pattern-observed`, statuses and distinct counts. Pause A’s sweep and run B. A real-cell fixture with `s1`/`s2` stays inconclusive even on the measured pair.
3. Reimport an overlapping export or replace A2 with transport errors. Duplicates add no new observations. A transport-only A2 cannot qualify on closure.
4. Separately, a faulted A1 outbound reaches `.ready` and the exporter fails. `tls-completed-unenrolled` calls for one real-cell confirmation. Only independently qualified real-cell evidence can fail the design. A qualified faulted dial reaching `.ready` there suffices even without a listener record. Otherwise keep A undecided pending owner review.

## 11. The redacted return

### 11.1 Returned, and kept on the Mac

- **Returned:** `return-mac.json`, `return-iphone.json`, `return-ipad.json` and `return-run.json` (export version 2).
- **Kept on the Mac:**
  - the logs, `.xctestrun` files and preflight text;
  - the result bundles, with their screenshots, hierarchies and attachments;
  - the app's traces;
  - the run store, including `local-sensitive.json`.
- **Diagnostics, including §9.4's diff,** are shared only if the owner chooses.
- **Unresolved and blocked logs** stay on the Mac; the return names only their class and attribution.

### 11.2 Fields

**Version 1 fields remain.** Scope data before redaction. Use a fresh alias map per file across `results[]` and `x1` for devices/peers, session codes, nonces, attempts and any returned trial/connection references. Return aggregate counts as counts. Match pin digests and session join keys locally and export corroboration outcome and evidence kind. Exclude raw join keys and certificate digests from structured fields and free text. Each `results[].checks[]` adds `decidedBy` (`at`, `status`) and `ignored` counts by reason including `interrupted`.

**Unavailable facts (new, U8).** A fact the harness never observed is exported as `unavailable`, never as `false`, `0` or empty. A diagnostic return marks every sign-off field it lacks this way.

**The `x1` section:**

| Field | Meaning |
|---|---|
| `x1.scope` | `run`, or `device:<d>` |
| `x1.setup` | `complete` equals D-78 item 16’s five-fact predicate. `registration` reports the matching ledger `start` (`registered`/`unverified`) and `ledgerRunEntry` its matching `run` (`present`/`missing`). Incomplete returns report `state` and, when known, `failedStep`. They are diagnostic only. |
| `x1.coverage` | `complete` and `open[]`, the blocking undecided E-2 cases, smoke rows, E-1 platforms/cases and N-1 designs/cells. Unexercised cells of an already failed design remain visible under its `cells` without blocking coverage. |
| `x1.checkout.commitSource`, `.cleanAtRunCreation` | `head`; true |
| `x1.checkout.generation` | `at`, `clean`, `planHashesMatchHead`, `xcodegenVersion` |
| `x1.checkout.testPlanWatch[]` | `at`, `command`, `changed` and `clean`, one per X1 command, at the commands step 36 lists (U8). It samples only then |
| `x1.testPlans.repairDisposition` | `not-repaired` or `repaired`, and for `repaired` its redacted `observation`, as the owner recorded it |
| `x1.testPlans.actions[]` | Per build and smoke run: `source` (`xctestrun`, `bundle` or `none`), and each property D-78 item 15 lists for that source, as `matches`, `differs` or `unavailable`, with `expectedFrom`, the source item 15 names, and `expandedAtRunTime: true` for an environment value left unexpanded (V5); and `optionsEstablishedBy: "samples and declaration"`, since no artifact carries the plan's other options (U6) |
| `x1.checkout.headAtExport`, `.cleanAtExport` | At export |
| `x1.xcode.version`; `x1.testPlans.listed` | From the preflight; from `attach-build` |
| `x1.devices.<d>.builds[]` | Each with `buildAction`, `fingerprint` (recorded at attachment, L3) and `qualified`, plus `build`, `xctestrun`, `preflight` and `selfCheck`, as revision 5. `build` adds D-78 item 5's three findings (V5): `attribution`, its ownership (`x1-cli`, `log-paths` or `unresolved`, U5); `destination` (`proven` or `unproven`), with `destinationSource` (`identity`, `invocation`, `x1-cli` or `mac-folder`); and, for a failed build, `failure` (`class`, `errorCount`, `firstErrors[]` as repository-relative `file:line`, `exitStatus` or `finalStatus`). `preflight` adds `fingerprintMatchesAttachment` (L3), `signingTeamMatches`, `profileTeamMatches`, `appIDPrefixIsTeam`, `appIDAuthorizedBy` (`exact` or `wildcard`), `teamEntitlement` (`matches` or `absent`), `debugGrant` (iPhone and iPad: `app` and `profile`), `strictVerify`, `developmentAuthority`, `deviceListedExplicitly` and `thisMacListed` |
| `x1.devices.<d>.uncreditedRecords[]` | `case`, `reason` |
| `x1.devices.<d>.e2` | `verdict`, `cause` (for a log that leaves it waiting, its three findings, V5), `qualifiedBuild` |
| `x1.devices.<d>.smoke` | `verdict` (`PASS`, `FAIL`, `evidence mismatch`, `unread test action`, `tooling failure, unresolved`, `pending qualification` or `waiting`), `unreadBundles`, and `runs[]`, each with `outcome` (`passed`, `failed`, `crashed`, `mismatch` or `unresolved-tooling`), `attribution` (`app-build`, `location`, `x1-cli` or `owner-observed`), an `observation` for one the owner recorded (redacted, at most 280 characters), `planEvidence` (by property, as in `x1.testPlans.actions[]`), `index`, `referenceTime` and `referenceKind` (`startedAt` for a bundle, `reportedAt` for an owner's report, `invocationEndedAt` for `x1-cli`, `firstFoundAt` for an unreadable bundle without metadata), `bundle` (aliased), and `resolvedBy`, holding the resolving run's `index` and `startedAt` (L4, U4), `plan`, `runner`, `device` (`platform`, `modelFamily`, `physical`, `digestMatches`), `tests[]`, `systemFailures`, `attachments` (`present`, `commitMatches`, `expansionTarget`, `appBuild`, `appBuildQualified`) and `failureMessages` (redacted) |
| `x1.n1.designs.<A or B>` | `eligible`, `decision` (`eligible`, `failed`, `undecided`) and, for a decisive failure, `decisiveFailure` with cell, role, check and per-export nonce alias. Each `cells.<cell>` keeps `status`, `cause`, `currentNonceIssued`, `supersededNonces`, `sharedSessionCodes`, `timedSessionShared`, `peersCrossMatch` and `sender`/`receiver`. Each role gives `credited`, `creditReason`, `cellMatches`, `endpointMatches`, `platform`, `roleMatches`, `harnessRoleMatches`, `conditionMatches`, `buildQualified`, `status`, `notYetObserved`, `ignoredEvidenceEntries` and the required checks’ `corroborated` outcome (`yes`, `no`, `unavailable`) and evidence kind. Apply §11.2’s alias and scope rules throughout. |
| `x1.n1.probeA` | D-79 item 8’s diagnostic outcome (`waiting`, `inconclusive`, `diagnostic-pattern-observed`, `tls-completed-unenrolled`), observed numeric statuses, per-case nonce state and distinct counts by endpoint and role, with scoped exclusions by reason. Alias any returned nonce, trial or connection reference. A probe outcome cannot decide a cell or design. |
| `x1.n1.selection` | `concluded`, `selectedDesign` (A or B only when chosen, otherwise absent), and `outcome`: `one eligible` (the other failed), `both eligible: the owner's choice`, `both failed: redesign to the owner`, or `open` (either undecided) (D-79 item 6, `Handoff.md` §8; V4) |
| `x1.e1.cases.<case>` | `status`, `cause`, `platforms.<macOS, iOS or iPadOS>` (`status`, per-export `currentAttempt` alias when present, and `supersededAttempts` count) |
| `x1.assumptions.<A-n>` | `status` (`held`, `not held` or `not reached`), and `evidence` (a field path) |
| `x1.sheetAssumptions.<S-n>` | The same, for the sheet's five; a manual entry adds `source: owner`, `observation` (redacted, at most 280 characters) and `truncated` |
| `x1.otherTries[]` | The other **initialized X1 runs at the same commit in the current harness home**: `run`, `createdAt`, `complete`, and each device's build state (`accepted`, `blocked`, `unresolved` or none), E-2 and smoke verdicts, the N-1 eligibility, the E-1 counts and `uncreditedRecords` (run only) |
| `x1.tryLedger[]` | Every invocation in the ledger of the run's try root, whatever its commit (U8): `invocation` (aliased), `try`, `commit` (aliased if not this commit); `ready`, or the failed `step` and `status`, or `unfinished` when no end was recorded, with the `state` it stopped in (D-78 item 16, V6); and `run` when one was created (aliased). It covers tries started with the script under that root only |

### 11.3 Every sign-off fact (§18.2) and its field

| Fact | Field |
|---|---|
| The commit, from HEAD, with the checkout clean each time it was checked: at run creation, at generation, at every X1 command and at export (changed, L6) | `commit`; `x1.checkout.commitSource`; `.cleanAtRunCreation`; `.generation.clean`; every `.testPlanWatch[].clean`; `.headAtExport` equals `commit`; `.cleanAtExport`. An edit made and undone between two checks isn't seen. That each build came from this try's worktree is `builds[].build.attribution` |
| The plans: generated clean, unchanged at every sample, matching in every action's artifacts on the properties D-78 item 15 lists, and declared not repaired (U6) | `x1.checkout.generation.planHashesMatchHead`; every `x1.checkout.testPlanWatch[].changed` false; every property in `x1.testPlans.actions[]` `matches`, against item 15's named source after its normalization (V5), apart from unresolved runs with no artifact, each resolved (L4, U4); `x1.testPlans.repairDisposition = not-repaired`; `x1.testPlans.listed`; each `builds[].xctestrun`. The plan's other options rest on the samples and the declaration alone |
| E-2 for each device | `x1.devices.<d>.e2`, and its qualified build's `build`, `preflight` and `selfCheck`; a FAIL only from a build whose `attribution`, `destination` and `failure.class` agree (D-78 item 5, V5) |
| The smoke tests | `x1.devices.<d>.smoke.verdict` and `.unreadBundles`, and each run's `outcome`, `attribution`, `planEvidence`, `referenceTime`, `resolvedBy`, `device.physical`, `tests[]`, `systemFailures` and `attachments` |
| N-1 | Read each design’s `decision`, `decisiveFailure` and `cells`, then `x1.n1.selection`. An eligible design needs nine passing cells with all required corroboration and both oversize directions. For a failed design read the qualified decisive cell, role, check and nonce alias, or its standing current-cell FAIL at closeout. Other cells of that design may be unrun. `x1.n1.probeA` gives diagnostic context only. |
| E-1 | `x1.e1.cases.<case>.platforms` |
| Coverage | `x1.coverage.complete` and `.open` |
| The assumptions | `x1.assumptions`, `x1.sheetAssumptions` |
| The Xcode and OS versions | `x1.xcode.version`; `builds[].selfCheck.osVersion` |
| Other tries | `x1.otherTries`; `x1.tryLedger` |
| A finished, registered setup | `x1.setup.complete` is true under D-78 item 16, `.registration = registered` and `.ledgerRunEntry = present`. |

X4 checks required fields and dispositions. X5 scans all four serialized returns, including nested failure, corroboration and probe details, for raw identifiers, certificate digests and scope leaks.

## 12. Report rules

### 12.1 Builds and E-2

- **One build per device per run** (D-78 item 3).
- **E-2's status:**
  1. **FAIL:** the device's build log is owned (`x1-cli` or `log-paths`), its destination is proven to be this device, and its class is a compile or link failure, all three by D-78 item 5 (changed, V5); or a self-check of the run's build was FAIL.
  2. **PASS:** the run's build for the device is qualified.
  3. **Evidence mismatch:** a part of the build doesn't match.
  4. **Waiting:** otherwise: an owned failure outside compiling, an owned log whose destination is unproven, an unresolved log of any class, or a blocked log, each with its three findings in the cause (U5, V5).

### 12.2 Smoke

- **What is recorded:** every run, passed, failed, crashed, mismatch or `unresolved-tooling`, against the run's build for that device, each from exactly one bundle, one `x1-cli` invocation or one owner report (steps 43a, 44; L4). Bundles are taken in start order, whatever order the owner reads them in.
- **The row's status, the first that applies (changed, J8):**
  1. **FAIL** if any run failed or crashed;
  2. **evidence mismatch** if any bundle in the device's folders tested another build or destination;
  3. **unread test action** if any bundle in the device's folders isn't recorded yet (`report` and `export` rescan);
  4. **tooling failure, unresolved** if any `unresolved-tooling` run isn't resolved (below); the latest run being one is a case of this (J11);
  5. **PASS** if an accepted passed run exists and the build is qualified; resolved runs stay listed in the cause;
  6. **pending qualification** if an accepted passed run exists and the build isn't qualified yet;
  7. **waiting** otherwise.

**Resolution (L4; changed, U4).** An `unresolved-tooling` run has a reference time: the latest moment its action can have happened. That is its `reportedAt` if owner-observed, its invocation's end for `x1-cli`, and for an unreadable bundle the bundle's start, or else when that bundle was first found. It is resolved by the earliest passed run, read from its own bundle (`app-build`) on the same build and device, with its plan evidence matching, whose bundle started after that reference time. Its record then names that run, with its `startedAt` (`resolvedBy`). A run that started earlier never resolves it, however late it was read. A failed or crashed run still decides FAIL, and a mismatch still gives evidence mismatch, whatever was resolved.

### 12.3 Crediting

**Validate issuance and evidence before applying precedence.** For both N-1 and E-1 require:
- the run’s qualified build for the record’s platform and the run’s commit,
- an attempt the run actually issued for the exact case/device (E-1) or design/cell/pair/condition (N-1). Use the recorded issuance, including superseded entries. Require a current attempt for ordinary credit.
- **for N-1 (new, L1),** the pair session's devices and condition, and the record's own, are the catalogue's for the cell;
- **for N-1 (new, J4),** its endpoint matches the pair session: the cell's case, condition and design, the platform the pair assigns to its role, and a harness role equal to its role.

List nonmatching evidence with its reason. Retain qualified decisive N-1 failures across all matching issued cell nonces. Exclude probe trials and other scopes. Earlier ordinary N-1 and E-1 results remain historical.

### 12.4 Decisive records within an attempt

**Inside each record,** the app has already applied the same precedence to its raw entries before Finish (D-79 item 3), using only entries from the cell's own endpoint. So a finished PASS record never hides a FAIL observed under the same nonce or attempt.

For one role of an N-1 cell and design, or one platform of an E-1 case, within one attempt:
1. **FAIL:** any credited FAIL decides, in either order with a PASS.
2. **PASS:** otherwise, a credited PASS.
3. **Waiting:** otherwise.

**Retry and import order.** A new attempt replaces ordinary evidence. At every report/export, evaluate decisive N-1 evidence across all matching issued cell attempts, including evidence first imported after the retry. Any qualified decisive failure controls the design. If several qualify, select the displayed `decisiveFailure` by issuance order, then fixed catalogue-cell, role and check order. Reversing import order, repeating import and reopening the store must preserve the displayed failure and verdict.

### 12.5 N-1 and E-1

- **N-1 cell.** A qualified decisive FAIL from any matching issued cell attempt decides FAIL. Otherwise use current-attempt evidence. A matched FAIL from either role decides FAIL without requiring a shared session. PASS requires both matched roles and every required check, including corroboration and both oversize directions. Otherwise return the actual evidence mismatch, inconclusive or waiting state. Probe observations give no positive proof of Design A’s identity check.
- **A design's decision (new, V4; D-79 item 6):**
  - **eligible** when all nine of its cells are PASS, whatever the other design shows;
  - **failed** at once on a decisive failure, which no later nonce supersedes; or at closeout, the try's final `report` and `export` (§9.5), when one of its cells is still FAIL;
  - **undecided** otherwise.
- **The selection** follows `Handoff.md` §8 (D-79 item 6): only an eligible design is adopted, and only once the other is decided. Eligible beside failed adopts it; both failed sends a redesign to the owner as a plan revision; both eligible leaves the choice to the owner. While either is undecided, N-1 isn't concluded and nothing is adopted. N-1 is concluded when both designs are decided.
- **E-1** is PASS when all three platforms are PASS by §12.4, and FAIL when any is FAIL. Otherwise it is waiting.

### 12.6 Coverage

`x1.coverage.complete` requires decided E-2 and smoke rows for every device, decided E-1 cases on all three platforms, and a decision for both N-1 designs (§12.5). Populate `open[]` with outstanding requirements. Preserve each failed design’s unrun, uncorroborated or inconclusive cells under that design’s `cells`. Only undecided designs contribute N-1 blockers. Owner sign-off also requires the outcomes in §18.2.

## 13. Open judgments and assumptions

### 13.1 Apple-tool judgments, kept open for the owner

Each judgment rests on Apple's tools or devices, so only the owner's run can settle it. Each row names the observation that settles it, the verdict if it doesn't hold, and the verdict if the observation is unavailable: not reached, or unreadable (changed, V1).

| # | Judgment | Settled by | If it doesn't hold | If the observation is unavailable |
|---|---|---|---|---|
| A-1 | An install copies the fingerprinted files unchanged | `selfCheck.fingerprintMatches` | Evidence mismatch; revisited, never bypassed | The build isn't qualified: E-2 waits, and the smoke row stays "pending qualification" |
| A-2 | `TARGET_DEVICE_*` identifies the connected iPhone or iPad | `build.destinationSource = identity` | With empty fields use the CLI receipt or hand-attached xcodebuild’s printed destination (B9). A window export is blocked (B10). | A blocked window build waits. Start a new try with `x1-cli` for that device. |
| A-3 | An All Messages export: the filter line, the script's output, and the last line | A window build is accepted | The judge is corrected from a shared export | No window build is accepted: E-2 waits, and that destination uses `x1-cli` |
| A-4 | Script sandboxing allows the identity script | The identity file exists | The build fails visibly | No accepted build: E-2 waits |
| A-5 | A hand-attached xcodebuild log prints its destination in `Command line invocation:` | B9 on real output | Without the echo or identity device fields the hand attachment cannot establish destination. | An exact CLI receipt still proves its own recorded destination. |
| A-6 | The plans' `$(…)` values expand | `xctestrun.expansionTarget`, or the second test | The second test fails and names it | The environment values read "expanded at run time" and rest on the smoke run's attachments; without them, the smoke row waits |
| A-7 | The `xcresulttool` JSON and attachment-export shapes | `read-xcresult` accepts a real bundle | The reader is corrected from real output | The bundle stays unread or `unresolved-tooling`: the smoke row is open, never PASS |
| A-8 | The `.xctestrun` keys, including those D-78 item 15 compares: the plan's name, test targets, environment variables, launch arguments and app path | `xctestrun.verdict`; `testPlans.actions[]` | The judge, and item 15's list, are corrected | The property reads `unavailable`, so §18.2 item 2 isn't met, and X1 stays open |
| A-9 | A macOS tab's `value`, and iOS's `isSelected` | The selected-tab assertion | §15 | The smoke row waits |
| A-10 | Identifiers reach the elements | The header and field assertions | §15 | The smoke row waits |
| A-11 | The iPadOS tab bar is exposed as a tab bar | The unique-control assertion | §15 | The smoke row waits |
| A-12 | `-showdestinations`' `id:` is the profile's UDID | `preflight.deviceListedExplicitly` | The sheet names the right identifier | The strict preflight can't reach `ready`: E-2 waits |
| A-13 | `system_profiler`'s provisioning UDID | `preflight.thisMacListed` | Recorded as unknown | Recorded as unknown; no verdict depends on it |
| A-14 | Xcode's per-project Custom DerivedData location applies to the window's actions, and their products, `.xctestrun` and result bundles land under it, directly or in a per-project folder, laid out as D-78 item 14 says | `attach-build` finds the products (B16); `read-xcresult` finds the bundles | A new try, with `x1-cli` for that destination (§9.2 step 5) | The same |
| A-15 | A test run installs the product it tested | `selfCheck.fingerprintMatches` after launch | Reinstall the product (§9.2 step 9) | Not qualified: E-2 waits until a launched product matches |
| A-16 | `.keepAlways` keeps the three attachments on a passing test | `smoke.runs[].attachments.present` on a passed run | S6 reports "attachments missing on a passing run" | With no passed run, the smoke row waits |
| A-17 | macOS's `/bin/bash` 3.2 runs `x1-start-try.sh` as Linux's bash 5.2 does | The script completes on the Mac | It stops with `FAILED`, and the step is corrected | No try starts: X1 stays open |
| A-18 | A failed window build's export ends with "Build failed …" | B12 on real output | That export is refused as unrecognized; `x1-cli` records failures instead | Not reached unless a window build fails; nothing depends on it otherwise |
| A-19 | A real iOS profile and signature carry a distinct App ID prefix as `ApplicationIdentifierPrefix` and `<prefix>.<bundle ID>` (as the owner's cited Apple documentation describes) | `preflight.appIDPrefixIsTeam` and `ready` on a real build | The rule is corrected from the real profile; never relaxed to skip the profile | Not reached when the prefix is the Team ID; nothing depends on it then |
| A-20 | A bundle records its run destination, its test plan and configuration, the targets and tests it ran, an identifier, and its test action's start on the Mac's clock (A-7) | `smoke.runs[].attribution` and `.referenceTime`, `testPlans.actions[]`, on real output | Attribution falls back to `x1-cli` only, the window smoke path is blocked like A-2's, and a bundle without a start time resolves nothing (U4) | Window smoke runs can't be attributed, so the row stays open; `x1-cli` runs still count |
| A-21 | The owner's `git` does what C1.7's stub does: `git show <commit>:<path>` prints the script, `git worktree add --detach` refuses an existing path, and `status --porcelain` honours `.gitignore` | `x1.checkout.*` on the first try | The script stops with `FAILED` at that step, and is corrected | No try starts: X1 stays open |
| A-22 | zsh, macOS's default shell, reads `env.sh` and `paths.sh` (POSIX single quotes) as bash and dash do | `pwd`, `RUN`, `TRY` and `APP` after reading them | The sheet says to run `bash` first | The owner runs `bash` first; nothing depends on it |
| A-23 | A development signature carries `com.apple.developer.team-identifier` | `preflight.teamEntitlement` | Recorded as absent; the team is still checked through the signature and the profile (P9) | The same |
| A-24 | Design B directly reports an unrostered leaf key in a controlled one-dial trial | A fresh one-use presented pin and exactly one qualified inbound rejection match | Missing, reused or ambiguous evidence is uncorroborated | B stays undecided unless independently failed or all nine cells pass. |
| A-25 | Build logs attached by hand, from the window's export or from xcodebuild, name the absolute source and DerivedData paths of their commands | `builds[].build.attribution = log-paths` on real logs | Such logs stay `unresolved`: a failed one decides nothing, an accepted build is refused, and that device uses `x1-cli`, whose action records attribute its logs whatever they contain (D-78 item 5, U5) | The same |
| A-26 | Design A has no documented identity-specific listener rejection. Diagnostics characterize the measured setting. | Item 8 control verdict and counts | No probe status grants identity PASS. Confirm probe `.ready` once in a real cell. | A stays undecided unless independently failed. New positive criteria require owner review. |

### 13.2 The sheet's five assumptions (`Harness/docs/SETUP-APPLE.md` §6)

| # | Assumption | Disposition from |
|---|---|---|
| S-1 | An accepted connection survives the listener's replacement every 15 minutes (Design A) | A Design A session report spanning a listener replacement; otherwise `assumption` |
| S-2 | The TLS 1.2 PSK exporter is available | Design A's `exporter-bound-hello` checks |
| S-3 | Unlisted suite values pass through `tls_ciphersuite_t(rawValue:)` | A session report with an unlisted raw suite; otherwise `assumption` |
| S-4 | The `dnssd` module name | Each device's build: the two `dnssd` files compiled |
| S-5 | XcodeGen's `supportedDestinations` | The Mac and iOS builds of one generated project |

**Each disposition is "held", "not held" or "not reached",** with its evidence field (`x1.sheetAssumptions`). One recorded by hand (`assumption`) also carries the owner's bounded, redacted observation, so a "not held" S-1 or S-3 explains itself. **When a derived and a manual disposition disagree,** the result is "not held", with both shown (A3, J11).

**The representative window fixture** (B5) is revision 4's excerpt, unchanged. A-2, A-3, A-14 and A-18 decide whether the judge needs a correction.

## 14. Commands and labels, checked against the source

| Command, option or label | Today | In this plan |
|---|---|---|
| `run --mode device --session X1` (also `--case`, `--area`) | Exists (`RunCommand.swift:13-32`) | Step 49: X1 setup for every X1 selection, which needs the start script's `--try` (L6) and claims the try's one run (U7); `--dry-run`, registered or not |
| `pair-session <case> --devices … --condition … [--run …]` | Exists; creates a run without `--run` (`PairSessionCommand.swift:24-31`) | Step 30: X1 needs `--design` and `--run`, and never creates a run; the pair and condition come from the catalogue (L1); the probe cases take `--design A` only (V1) |
| `preflight apple [--app] [--push-environment] [--topic] [--device]` | Exists | Step 42: `--run`, `--case`; bare, generic and push unchanged |
| `quickstart` | Exists; prints a `pair-session` line without `--design` or `--run` (`QuickstartCommand.swift:42-44`) | Step 51: prints §9.1's checked line with this checkout's HEAD, then `pair-session … --design A --run <run-id>` |
| `attach-build`, `read-xcresult`, `attempt`, `record-generation`, `assumption`, `x1-cli` | New | Steps 39, 44, 32, 45, 46, 50 |
| `x1-status --try <folder>` | New | Step 49b: a try's recorded state; the missing `env.sh` of a complete setup; the diagnostic export command of an incomplete one (V6) |
| `OV-NEAR-PROBE-A-01`, `OV-NEAR-PROBE-A-02`, `OV-NEAR-PROBE-A-03` | New | Steps 30, 53a and 60 |
| §9.1's checked line: `SCRIPT="$(git show …)" && ENV_FILE="$(bash -c "$SCRIPT" x1-start-try <n> <commit>)" && [ -n "$ENV_FILE" ] && source "$ENV_FILE"` | New | Step 61 |
| `x1-cli … --tests-only`; `read-xcresult` (no path, `--xcresult <one path>`, `--no-bundle --observed`); `attach-build --derived-data`; `run --try`, `run --run-id-file`; `assumption … test-plans`; `export … --try-root`; `. <dir>/paths.sh` | New | Steps 50, 44, 39, 49, 46, 59 |
| `LISA_X1_TRY_ROOT`, `LISA_X1_WORKTREE_ROOT`; `LISA_VERIFY_BIN` (tests only) | New | Step 61 |
| `import-diagnostics`, `observe`, `report` | Exist | Steps 46a and 46b guard X1 runs (U8); `report`: step 55 |
| `export <run-id> --redacted <file> [--canaries]`, refusing an existing file | Exists (`ExportCommand.swift:11-13`) | Step 59: `--device`; version 2; every initialized X1 run exports, diagnostically if unfinished; `--try-root` only if the try folder has moved (U7, U8) |
| `guide`, `cases` | Exist | Text from step 60 |
| Apple's `xcodebuild`, `xcresulttool`, `devicectl`, `system_profiler`; `xcodegen`; git | Apple's and others' tools | As documented. `xcresulttool` (A-7) |
| The Results, Nearby and Fetch tabs' labels | Exist (`ResultsView.swift:14-38`, `NearbyProofView.swift:14-46`) | Locks (steps 17, 18); "This build" (step 17) |

C2.2 fails on any command or option missing here.

## 15. Contingency, decided by the Mac's evidence (unchanged)

- **The tab was unique, hittable and clicked, but stayed unselected:** the keyboard-shortcut fix, with its own decision.
- **The tab was selected, but the header or fields weren't found:** the identifiers move to where the hierarchy shows them.
- **The tab wasn't found, or wasn't unique:** the platform query follows the hierarchy (A-11).

## 16. The reviews: each finding, its sections and its acceptance check

The current revision’s eight review items and acceptance checks are in §1.10. The following tables record earlier reviews in their original revision context.

### 16.1 The review of revision 10 (V1–V7)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| V1. Design A's identity evidence | I-72; D-79 items 3, 4, 8; §7 steps 12f (withdrawn), 12i, 30, 53a, 60; §9.3; §10.9; §11.2, §11.3; §13 A-24, A-26; §14; §18.2 | N23 (the probe's verdicts, and the cell rule on both ends); O30; T9; C1.9's control |
| V2. Injected and observed entries | I-73; D-79 items 3–4; §7 steps 5d, 5g, 12a, 12c, 12i, 12k, 13, 53; §9.3; §10.6 | O21 (corrected), O26, O27, O28; N17; Z3; C1.9's controls |
| V3. Timing and the reverse oversize direction | I-74; D-79 item 3; §7 steps 12e, 12k, 13; §9.3; §10.6 | O29; Z1 (both directions and a full run under one nonce, in both orders, to the exported verdict); Z2 |
| V4. Decided designs | I-75; D-79 item 6; §7 step 53; §9.3; §10.6; §11.2, §11.3; §12.4–§12.6; §18.2 | N19 (nine passes beside a decisive failure), N20 (both failed), N21 (an inconclusive cell kept open), N22; X6 |
| V5. Ownership, destination and class; expected values | I-76; D-78 items 5, 13, 15; §7 steps 37–39, 43, 50; §9.2; §10.5; §11.2, §11.3; §12.1 | B19–B21 (the three logs), B22 (a hash mismatch first); W5–W7 |
| V6. One setup predicate | I-77; D-78 items 9, 16; §7 steps 47, 49b, 59, 61, 63; §9.1, §9.5; §11.2, §11.3; §14; §18.2 | Y5–Y9; X8; C1.7's recovery without `env.sh` |
| V7. A portable source set, dependencies and manifests | I-78; §5; §6; §7 B, steps 5d, 5g, 12k, 13; §8 C1.1, C1.3, CR, C4; §18.1 | C1.3 compiling its listed set; CR at 5a–5h in their new order and at 12k; CR item 6's rerun; C4 against each phase's manifest |

### 16.2 The review of revision 9 (U1–U9)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| U1. The fault a connection carried | I-63; D-79 item 3; §7 steps 5f, 12a, 12h, 12i, 13; §9.3; §10.6 | O25 (both arrival orders; network and harness roles kept apart) |
| U2. Refusal evidence from its source | I-64; D-79 items 3–4; §7 steps 5d, 5e, 5g, 5h, 12a–12j, 13, 16, 16d, 16e, 53; §8 C1.3; §10.6; §13 A-24 | O21, O22, O24 and O26, run on the real producing code; N17; C1.9's controls |
| U3. The oversize header both ways | I-65; D-79 items 3–4; §7 steps 12e, 12h, 13, 53, 60; §9.3; §10.6 | O23; N18 |
| U4. Resolution by time | I-66; §7 steps 43, 43a, 44, 50, 53, 57; §10.8; §11.2; §12.2; §13 A-20; §18.2 | S15, S16, S17 (an old green bundle read late, then a later pass); X9; T8 |
| U5. One attribution rule | I-67; D-78 items 5, 13; §7 steps 37, 39, 50; §10.5; §11.2; §12.1; §13 A-25 | B17 and B18 (identical sparse logs, through `x1-cli` and by hand, before and at compilation); B12, B14, B15 |
| U6. The plan's established properties | I-68; D-78 item 15; §7 steps 36, 38, 43; §11.2, §11.3; §13 A-8, A-20; §18.2 | W3's third variant (an option changed, name and targets kept); W4 |
| U7. One recoverable run per start | I-69; D-78 items 9, 16; §7 steps 47, 49, 59, 61 | Y1–Y4; X8; C1.7's reuse after success and after failure |
| U8. Setup, readiness and export together | I-70; D-78 item 9; §7 steps 36, 46a, 46b, 59, 63; §9.5; §11.2, §11.3; §14; §18.2 | X7, X10, W4; C1.7's diagnostic export without `env.sh`; C4's registered and unregistered dry runs |
| U9. Snapshots, trees and order | I-71; §5; §6; §7 B; §8 CR, C4 | CR's trees written once per path, its fresh retry folders and its four premature-removal controls; C4's per-version comparison |

### 16.3 The review of revision 8 (L1–L7)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| L1. The cell's pair and condition | I-56; D-79 items 4–5; §7 steps 28a, 29, 30, 53, 60; §9.3; §10.6; §12.3; §14 | N15 (another cell's valid pair) and N16 (another cell's valid condition), each refused at issuance and never credited on import |
| L2. Evidence of each refusal; the oversize check | I-57; D-79 item 3; §7 steps 5a, 5b, 5d, 8, 12a, 12i, 13, 60, 64; §9.3; §10.6; §13 A-24 | O21, O22, O23, as revised by U1–U3 |
| L3. The product and the try | I-58; D-78 items 2, 4, 5, 8, 13, 14; §7 steps 37–39; §10.1; §11.2; §13 A-14, A-25 | B2 (a payload changed after attachment, before the preflight), B15 (a previous try's failed log), B16 (the layout) |
| L4. Recovery that meets the sign-off | I-59; §7 steps 43a, 44, 50, 53; §11.2, §11.3; §12.2; §18.2 | S15 (an absent bundle), S16 (a truncated one left on disk), X9 |
| L5. No old try selected | I-60; §7 steps 51, 61, 63; §9.1–§9.3; §10.1, §10.7; §14 | C1.7's missing revision, and its duplicate number with an exportable `env.sh` in place; C1.8's output lint |
| L6. Every run exportable; precise closeout | I-61; D-78 item 9; §7 steps 36, 47, 49, 59, 61; §11.2, §11.3; §18.2 | X10 (direct creation, and an unfinished try through export); X7 (failures before and after the run exists); X8; C1.7's unfinished try |
| L7. The exact intermediate versions | I-62; §5; §7 B; §8 CR, C4 | CR at steps 13–16c from the saved versions, with its two controls; C4 against the passing CR attempt's manifest (as U9 changed it) |

### 16.4 Claude's review of revision 7 (J1–J11)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| J1. Every commit compiles | I-45; §6; §7 B's rule, steps 5a, 11–16c, 29, 58 | CR passes at every step, including 5a–5c and 16a–16c |
| J2. CR fits the disk | I-46; §8 CR | CR's one scratch path |
| J3. No Git beyond `CONSTRICTION.md`'s list | I-47; §5; §7 steps 36, 61; §8 C1.7; §13 A-21 | C1.7 against the stub `git`, with the real `git` made to fail; W1 with the watch's own blob IDs |
| J4. The endpoint at the harness; device-level checks; kinds | I-48; D-79 items 3–5; §7 steps 8, 53; §10.6; §12.3, §12.5 | N12–N14; O15; O20 |
| J5. Interrupted is not failed | I-49; D-79 item 3; §7 steps 5c, 13; §9.3; §10.6 | O19 |
| J6. The strict preflight in full | I-50; D-78 item 8; §7 step 40; §11.2; §13 A-23 | P1–P19 |
| J7. The sheet runs as written | I-51; §7 steps 39, 49, 51, 61; §9.0–§9.3; §10.1, §10.4; §13 A-14, A-22; §14 | B16; C1.7's first use (`--run-id-file`, `env.sh` in bash and dash, a path with a space and a `'`); X8; T4's branch (a) condition |
| J8. No failure lost in reading | I-52; §7 steps 43a, 44, 54, 59; §9.2 step 8; §10.5; §12.2 | S7–S9, S12–S15 |
| J9. Stamped failed logs | I-53; D-78 item 5; §7 step 37; §12.1 | B15 |
| J10. Tests reach their code | I-54; D-78 item 11; §7 steps 49a, 50; §8 C1.5 | K5; S10, S11 and B11 through the pipeline; X5 and T1–T7 through the kit |
| J11. Smaller | I-55; §8 C1.5, C4; §13.2; §18 | A3; W3's two variants; C4's commit list; §12.2 and §18.2 item 4 agreeing; the lists in order |

### 16.5 Revision 6's review (H1–H6)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| H1. Precedence before Finish; separate refusals; endpoint check | I-39; D-79 item 3; §7 steps 5a, 5b, 8, 9, 14, 15, 60; §9.3; §10.6; §12.4 | O10–O18, completed by O19, O20 and N12–N14 (J4, J5); their negative controls |
| H2. App ID prefix and the debugging grant | I-40; D-78 item 8; §7 step 40; §11.2; §13 A-19 | P15 (distinct prefix, ready); P16 (profile-only grant, stops); P17; P18; P5 restated (J6) |
| H3. Executable fallback and first use | I-41; D-78 item 7; §7 steps 50, 51, 61; §9.0–§9.2; §10.7; §13 A-2, A-14 | C1.7's first-use run from a checkout without the script, `env.sh` sourced, the blocked fallback with try 1 intact; T7; completed by J7 |
| H4. Failures through the real command, bound to their action | I-42; D-78 item 5; §7 steps 37–39, 43, 44, 50; §9.2 steps 5, 8; §10.5; §12.1, §12.2; §13 A-20 | B11, B12, B14; S7–S11; T5; completed by B15 and S12–S15 (J8, J9) |
| H5. Closeout claims within what the exports show | I-43; D-79 item 7; §7 steps 36, 38, 43, 46, 59, 61; §9.3, §9.5; §11.2, §11.3; §13.2; §18.2 | W3 (edit, use, restore); W4; A2; X7 |
| H6. Linux checks within the project's rules | I-44; D-78 item 11; §5; §8 C1.5, C1.7, CR, C4; §18.1 | K4; CR's write-once inputs and fresh trees; C4's removal check; B2 and Q1 replaced; completed by J2, J3 and J10 |

### 16.6 Revision 5's review (G1–G9)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| G1. The first Mac smoke run | I-30; §7 steps 24, 43, 44, 53; §9.2 steps 7–11; §10.1; §12.2; §13 A-16 | S4 and T1 in the real order; S6; C1.9c (`.keepAlways`) |
| G2. Signing and destination rules | I-31; D-78 items 7–8; §7 steps 37, 40, 42; §13 A-2, A-5 | P9–P14; B9; B10 |
| G3. Genuine failures | I-32; D-78 items 4–5; §7 steps 34, 37–39, 43, 44, 50; §10.5; §12.1–§12.2 | B11–B13; Q4; S5; T5 |
| G4. One rebuild procedure | I-33; D-78 item 3; §7 steps 39, 50, 61; §9 (the rule, §9.1); §10.4 | R5; T4; C1.7's stop and intact-evidence cases |
| G5. The public entry points | I-34; D-78 item 9; §7 steps 30, 47, 49, 51; §14 | C1.6's quickstart lines; C1.7's executed owner sequence, now against a stub `git` (J3) |
| G6. Provenance at the source | I-35; D-79 item 1; §7 steps 6, 10, 13, 16 | O6–O9 through `ProofObservationRecorder`, with both sinks inspected; C1.9a |
| G7. Conflicts and coverage | I-36; D-79 items 2, 3, 6; §7 steps 12, 26, 31, 32, 53; §10.6; §12.4–§12.6; §18.2 | N9–N11; E2–E4; X6; T6 |
| G8. A complete, redacted return | I-37; D-79 item 7; §7 steps 36, 45, 46, 57–59; §9.4; §11; §13.2 | X5 (four full exports, scoped, aliased); W1; W2; A1 |
| G9. Commit gates | I-38; §6 (no move); §7 E (versions); §8 CR, C3, C4 | CR's replay and duplicate scan; C3a–C3f; C4's per-version comparison |

Earlier reviews' checks stand: R1–R7, B1 and B3–B8, Q2–Q3, N1–N8, E1, M1, K1–K3, S1–S3, X1–X4, O1–O5 and T1–T4. B2 and Q1 are replaced (H6); P1–P8 are restated, with P5 changed (J6); O15 is replaced (J4); O21 and O26 are corrected, and N17 is changed (V2).

## 17. What changed

Revision 12 changes are summarized in §1.10. The following subsections describe what each earlier revision introduced at the time.

### 17.1 From revision 10

- **Unenrolled identity (updated in revision 12).** A’s three cases characterize the measured pair and network. Statuses cannot prove which PSK the listener refused. A probe `.ready` calls for one real-cell confirmation. B requires a directly refused one-use leaf-key pin in an isolated dial. A credited faulted outbound `.ready` decisively fails either design.
- **Refusal evidence:** injected-fault and observed-refusal entries each have their own eligibility rule, carried from the app to the return. A proven TLS completion under an unenrolled identity is a decisive FAIL, and the five verdict outcomes stay distinct. O21 no longer expects a rejection in an authenticated control.
- **Timing** comes only from completed exchanges, so the reverse oversize direction can't fail it, while a short completed exchange still does. Both are tested end to end, through the production mapping to the exported verdict.
- **Designs** are decided: eligible, failed (by a decisive failure, or a FAIL standing at closeout), or undecided. The selection follows `Handoff.md` §8.
- **Builds:** ownership, destination and class are three findings, and E-2 fails only when all three agree. A hash mismatch is refused before any path fallback. Each plan comparison names its expected value's source and normalization.
- **Setup:** one predicate, `setupComplete`, serves every guard, the export and the sign-off. Every interruption point is disclosed, and `x1-status` recovers from the record.
- **Checks:** C1.3 compiles a closed portable source set, with each wrapper type-checked in C1.1. The 5-group is committed in dependency order. Acceptance uses each phase's own manifest, and a replay correction reruns the behavioral checks.

### 17.2 From revision 9

- **Refusals:** each report carries the fault its own connection carried, so a healthy session decides nothing, and the network and harness roles are kept apart. A refusal counts only on the evidence its producing code emits: an explicit negative verdict; a refusing device's identity refusal, corroborated by the presented digest; or a receiving device's refusal before allocation. Malformed frames, unrelated TLS errors and interruptions decide nothing. The session layer and the timed exchange now run on Linux over an in-memory channel.
- **The oversize header** is exercised in both directions, each receiving device showing its own refusal.
- **Smoke recovery** goes by time: only a pass that started after the unresolved run's reference time resolves it, and the return shows both times.
- **Attribution** has one rule, `x1-cli` then `log-paths`, kept apart from the failure's class.
- **Test plans:** the artifacts establish named properties only; the plan's other options rest on the samples and the owner's declaration.
- **Runs:** each start invocation claims at most one run, with replay, concurrency and interruption specified. Every initialized run exports, diagnostically if unfinished, including a try whose `xcodegen` failed, without `env.sh`. Every X1 evidence writer is guarded.
- **Replay:** snapshots are versioned, trees are written once per path in fresh folders, and shared checks are committed before their callers.

### 17.3 From revision 8

- **N-1 cells:** each session's pair and condition come from the catalogue, checked when the nonce is issued and again before crediting.
- **Refusals:** each passes only on evidence of that refusal, and a dropped link is interrupted. The oversize exercise has its own required check, in both records.
- **Builds:** the fingerprint is recorded at attachment and compared at the preflight and the self-check; logs are tied to their try by their own paths; the products layout is spelled out.
- **Smoke recovery:** owner-observed and unreadable runs are recorded once, with plan state unavailable, and resolved by a later attributed pass; the return and §18.2 say so.
- **Starting a try:** one checked line sources only the new try's `env.sh`; `FAILED` goes only into a folder the script created; the UDID examples quote correctly; the Mac's relaunch and the mobile installation are separate; the once-per-installation roster stays in the sheet.
- **Runs:** X1 runs come only from the start script; an unfinished try exports as a diagnostic; cleanliness is claimed only at the times it is checked.
- **Commit replay:** every committed version is saved as authored, then replayed and committed byte for byte.

### 17.4 From revision 7 (Claude's review)

- **Commits that compile:** no rename in step 5a; new APIs beside the old ones, which steps 16a–16c remove once `ProofModel` has moved; defaults for new fields and parameters.
- **CR** reuses one SwiftPM scratch path. **C1.7** runs against a stub `git` and creates no repository, so no Git exception is needed.
- **The endpoint rule** holds at the harness too; device-level checks keep counting; refusal checks take only their own fault's entries; an interrupted echo is listed, never decisive.
- **The strict preflight** is restated as nine checks, with `codesign --verify --strict` as before, and the team entitlement checked only when present.
- **The sheet:** destination variables, the project to open, products found from the log (`--derived-data`, `paths.sh`), POSIX-quoted files, a run-ID file, and what to do after a FAIL.
- **Bundles:** every bundle in a device's folders is read, oldest first, and an unread one keeps the row open; a window action without a bundle can be recorded; a failed log with an identity line binds by it.
- **Tests reach their code:** `x1-cli`'s sequence is a kit pipeline; the commands refuse synthetic stores, while the kit functions the tests call don't.

### 17.5 From revision 6

- **Inside the app:** each check and subcase is decided by precedence over eligible entries before Finish, names the entry that decided it, and ignores entries from another endpoint. The two unenrolled refusals are separate checks.
- **Signing:** the App ID prefix comes from the signature and the profile, not the team; `get-task-allow` is required in both the app and the profile on iPhone and iPad; strict verification and the development authority stay.
- **The owner's commands:** the script runs from the named commit, prints and writes `env.sh` for the parent shell; the Mac's preflight has no `--device`; a blocked window build leads to a new try, with every destination repeated.
- **Failures:** `x1-cli` attributes its own failures and reads a failed test action's bundle before stopping; unattributed failed logs never decide; bundles are named exactly and checked for order and relation.
- **Closeout:** a per-try repair disposition and each action's own plan state; bounded redacted observations for manual assumptions; `otherTries` limited to what the harness home holds, plus the try ledger.
- **Linux checks:** a synthetic store for seam output and a refusal test for device runs; CR without Git, from write-once inputs into fresh trees; C1.7's Git exception spelled out; C4 checks the removal by absence; B2 and Q1 rewritten for one build per device.

### 17.6 From revision 5

- **The smoke result** is accepted pending qualification, and becomes PASS after the self-check. The three attachments are kept with `.keepAlways`.
- **The strict preflight:**
  - each platform's keys;
  - the signing team checked independently;
  - wildcard profiles;
  - the debugging grant and explicit membership on the iPhone and iPad.

  The window path is explicitly blocked when device fields are absent.
- **Failed builds and crashed smoke runs** are recorded. The `.xctestrun` serves plan resolution only.
- **One build per device per run.** A rebuild is a new try, made by a script that stops on failure and protects earlier evidence. The signing file is copied before setup.
- **Every X1 entry point** goes through X1 setup, and the owner's sequence is executed in a disposable clean checkout (since revision 8, against a stub `git` instead).
- **`ProofObservationRecorder`** captures provenance and configuration at the start, with tests on both stores. The fetch observation is scoped by run, build, case and attempt.
- **Decisive records within an attempt;** E-1 attempts; explicit coverage; independent eligibility.
- **Generation and test-plan changes** are recorded when they happen. Dispositions cover S-1–S-5 and A-1–A-18. `results[]` is aliased, and `otherTries` is disclosed.
- **No `ProofDesign` move;** a commit replay; and each record version checked.

## 18. Criteria

### 18.1 Ready for the owner to run attempt 3

1. **Commits:** steps 1, 3–61 (with 5a–5h in §7 B's order, 12a–12e and 12g–12k including 12g1 and 12g2 before 12h, 16a–16e, 28a, 43a, 46a, 46b, 49a, 49b and 53a immediately before 53, and with steps 35, 36, 41, 47 and 48 right after step 27; step 12f is withdrawn), 63–68 and 70–75 are committed, one file each, in order. The tree is clean, `plans/R2.md` is unchanged, and privacy is clean.
2. **Checks:** every check of CH, C1, CR, C2 and C3 passed, each with its label and log. Apple-only follow-ups designated `[Mac, open]` remain for the owner. That includes:
   - O1–O30, F1–F4, R1–R7, B1–B22, Q1–Q4, N1–N23, E1–E4, P1–P19, M1, K1–K5, S1–S17, X1–X10, W1–W7, A1–A3, Y1–Y9, Z1–Z3 and T1–T9;
   - C1.7's owner sequences, against the stub `git`, with the recovery without `env.sh`;
   - every negative control, CR’s seven included;
   - the debug build, the R1 suite and S-24.
3. **C4:** every committed version equals the bytes that the phase which checked it lists, each final version is in C1's newest manifest (V7), and step 25's path is absent.
4. **The sheet and `guide`** give §9, and every command used appears in §14.
5. **The records are committed:** M1-8c, D-77, D-78, D-79, M1-8d, the matrix row and the checkpoint.
6. **The request** names the head commit, and asks only for §11.1's four redacted returns.
7. **The labels are stated:** A-1–A-26 and S-1–S-5 stay open. Nothing above shows Xcode, XCTest, SwiftUI, signing or device behaviour.

### 18.2 X1 verified from the owner's evidence

From the returned exports' named fields (§11.3):
1. **The commit:** the requested commit, from HEAD, with the checkout clean each time it was checked: at run creation, at generation, at every X1 command that step 36 lists, and at export. An edit made and undone between two checks can't be seen; each build is tied to this try's worktree by its log (L3, L6).
2. **The plans:** `planHashesMatchHead` true, every test-plan watch record unchanged, in every action's artifacts, each property D-78 item 15 lists matching HEAD, apart from unresolved runs with no artifact, each resolved (L4, U4); and the owner's declaration `not-repaired`. Each device's `.xctestrun` was accepted with its intended runner. The artifacts establish only item 15's properties. Every other option rests on the samples, which a change restored between two commands escapes, and on the declaration (U6).
3. **E-2:** PASS for `mac`, `iphone` and `ipad`, each with a qualified build on that physical device.
4. **The smoke tests:** PASS for all three. No run failed, crashed or mismatched, and no bundle is unread. Every run is attributed: to its own bundle, to an `x1-cli` invocation, or to the owner's report. Every unresolved run is resolved by a passed run read from its own bundle, on the same build and device, with its plan evidence matching, that started after the unresolved run's reference time; the return shows both times (`resolvedBy`; L4, U4). Each accepted run has its attachments matching.
5. **N-1.** Read both design decisions and the selection (§11.3, §12.5). Each eligible design has nine fully corroborated PASS cells including both oversize directions. A failed design needs a qualified decisive real-cell failure or a standing current-cell FAIL at closeout, irrespective of probe status. If A fails under an issued cell nonce and B is eligible, N-1 concludes with B selected. A’s remaining cells may be unrun. If A remains undecided and B is eligible, X1 stays open with no selection. Two failed designs return a redesign to the owner. Two eligible designs require the owner’s choice under `Handoff.md` §8. A probe alone supplies no design decision.
6. **E-1:** every `FETCH` case is decided on macOS, iOS and iPadOS.
7. **Coverage.** Require `x1.coverage.complete` and an empty blocking `open[]`. Unexercised cells disclosed under an already failed design are compatible with complete coverage (§12.6). All other applicable sign-off items still apply.
8. **Assumptions:** each of A-1–A-26 and S-1–S-5 is recorded as held, not held or not reached. A "not held" goes through its row in §13 first.
9. **Other tries:** every other initialized X1 run at the commit in the current harness home is disclosed in `x1.otherTries`, and every try started with the script under the try root in `x1.tryLedger`. Tries started any other way can't be seen, and the record says so.
10. **Setup.** Require `x1.setup.complete = true` under D-78 item 16’s five matching facts, `registration = registered` and `ledgerRunEntry = present`. A missing or inconsistent fact keeps the return diagnostic and prevents sign-off.
11. **The record:** Claude's record of attempt 3 is committed from redacted returns only, with no owner details.
