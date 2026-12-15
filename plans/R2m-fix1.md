<!-- Fix plan for X1 attempt 2 (R2, session X1), revision 17. Revision 16 plus CX44 only. Development remains paused. -->
# R2m-fix1: fix plan for X1 attempt 2

**Revision 17 — TECHNICALLY APPROVED — CONDITIONAL REQUIREMENTS SATISFIED** (2026-12-15). Development remains paused. No implementation, environment reconstruction or attempt 3 is authorized. All three §1.13 proposals remain pending.

**Scope.** The owner reviewed revision 16 at `7f2117dd9c86aa45492d820cd751f00ddf98ca12` (SHA-256 `626743bae7106f64d7aaa8931a761a495e50211e83e87dd846e9309190931eed`). This successor changes only the attachment output rule, its directly dependent provisions and the approval record. See §§1.1, 16.12 and 17.12. Earlier review statuses are historical.

**Revision 16 — draft pending owner review, 2026-12-15.** Static review only. No implementation started under this assignment, no authority to resume development, no environment reconstruction, no attempt 3 and no approval of the three Design A policy proposals. Approval of the plan, development resumption, owner testing and each policy decision are separate.

**Revision 16 baseline.** Clean HEAD `c4e32c25` contains the available revision 15 (SHA-256 `b77875fc363fa5f384ab90245f2e5a66b1293a61d1e69ec5a7f6bab61907375b`). The preceding revision at `ee240afa` matches the revision 14 hash below. Only this plan changed after `6f0e15f7`. The implementation and R2 requirements still match `1104a4f`. Earlier accounts are historical. Use §§1.13, 4–15 and 18 for current proposals and §16.11 for the independent dispositions.

**Revision 15 baseline.** The clean checkout at `ee240afa` contains revision 14 as reviewed (SHA-256 `d9d64a283b470eba13bfe16df3b595469de2d774c4fe50b8ea46f043a4518b47`). Only this plan changed from `6f0e15f7`. The implementation still matches `1104a4f`. Reconcile historical statements below using §§1.12–1.13, the operative §§4–15 and §18. All checks and device outcomes there are proposed, except where explicitly identified as historical.

**Revision 14 baseline.** Revision 13, written by Claude on 2026-12-02 after revision 12 (`ff9d0eb4`), was subsequently committed at `9b081868`. At review HEAD `6f0e15f7` the implementation still matches `1104a4f`. The only intervening differences are this plan, `Handoff.md`, `Handoff-Report.md` and `R2-CHECKPOINT.md`. The working tree was clean. Revision 14 uses the committed draft (SHA-256 `00b1ee6c27e0cd490706d9d25c6b45a5946d82e342810c7db6cf13d9f9d09c96`), current handoff and public project files. It relies on §2 for the earlier device review. No private evidence was consulted.

**Historical sources for §2:**
- the owner's files in `OwnerTests-Results/`, which Git ignores on purpose: three Xcode build-log exports and one macOS `.xcresult`;
- Claude's review notes, `.tmp/r2/20261201-x1a2-review/README.md` (temporary, in this sandbox only);
- the repository at the commits above.

**Privacy:** this file quotes no Apple ID, team ID, device identifier, account name or file from the owner's Mac.

**Claims and labels.** Nothing here was built, run or tested on an Apple platform. No Linux checks were run for this revision. Each planned check carries one of these labels:
- **[Linux-run]:** portable code executed in this sandbox (§8 names the environment).
- **[Linux-stand-in]:** Apple-platform code type-checked against Claude-written stand-ins for Apple's frameworks. It shows the code compiles against Claude's model of the SDK, and nothing about behaviour at run time.
- **[Mac, open]:** a judgment only a real Apple run can make. It stays open until the owner verifies it (§13).

**Kept open for the owner's verification:**
- real Xcode and XCUITest UI behaviour;
- the installed bundle's fingerprint;
- the actual `.xcresult` layout.
- all real observations in §13, including Apple networking, process recovery, Keychain isolation and Mac publication semantics.

`plans/R2.md` stays unchanged. The proposed D-77, D-78 and D-79 describe where this plan departs from it or makes it precise (§4).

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
6. **Owner decision on revision 16.** The owner accepted CX33–CX43 as substantively resolved and closed comprehensive design review subject only to CX44. Conditional technical approval covers revision 16 plus its narrowly scoped correction once independently adjudicated and checked for consistency, without weakening prior acceptance requirements or requiring another general review. §17.12 records the disposition. The recommendations on A, B and C in §1.13 are advisory only. No policy exception, dependency pin, M6 authorization, X4 acceptance or release follows.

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
| Revision 10 | 7 (V1–V7) | I-72–I-78 |
| Revision 11 | 8 (RV1–RV8), the owner's proposed revision 12 | I-79–I-86 |
| Revision 12 | 8 (CX1–CX8) | I-87–I-94 |
| Revision 13 | 10 (CX9–CX18), plus the integration review | I-95–I-105 |
| Revision 14 | 14 (CX19–CX32) and integration findings | I-106–I-120 |
| Revision 15 | 11 (CX33–CX43) and adjacent corrections | I-121–I-134 |
| Revision 16 | 1 (CX44), conditional approval review | I-135 |

### 1.3 Preserved, as the owner asked

- every fix of H1–H6, J1–J11, L1–L7, U1–U9, V1–V7 RV1–RV8 and CX1–CX8, amended only where the findings of §§1.7–1.12 say so, and marked there;
- from revision 9, as the owner asked: the catalogue's pair and condition checked at issuance and at credit, the safe try start, the roster setup, the fingerprint recorded at attachment, and the per-step source snapshots;
- from revision 10, as the owner asked: the catalogue's pair and nonce checks, the fault attributed per connection, both oversize directions, and the corrected chronology of smoke actions; with the Xcode-window-first workflow, the platform-specific test plans and the four redacted returns;
- from revision 11, as the owner asked: the Xcode-window-first workflow, the separate macOS and iOS test plans, one build per device per try, and the four redacted owner returns;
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
| U4 | An incident that stays missing or unreadable needs a verified later pass on the same build and device. CX36 distinguishes direct adjudication when the original becomes fully readable (§12.2) |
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

### 1.10 The owner's proposed revision 12 (2026-12-02)

Eight changes, RV1–RV8, each checked against the source at `1104a4f` before it was taken in (I-79–I-86, §3):

| # | Change |
|---|---|
| RV1 | The probe IDs are `OV-NEAR-PROBE-A-01`, `-02` and `-03`, usable end to end: `VerifyCaseID`, `ProofRunContext`, the catalogue, `guide`, `pair-session`, the app's Start and Finish, import and report; the Apple UI part is owner-run |
| RV2 | The Design A probe is diagnostic only: three controls under separate nonces, distinct terminal connections counted after deduplication, four outcomes, never a pass, never transferred, and the A sweep paused unless a faulted dial reached `.ready` |
| RV3 | Identity evidence is bound to the physical connection that produced it: context captured before start, the first `.ready` latched before anything else, and Design B's check made in a controlled one-dial trial with a fresh one-use key. Taken in with one correction: in Design B the listener's latch decides, not the dialer's (I-81) |
| RV4 | Retry, selection and sign-off agree: a qualified decisive failure from any issued nonce survives supersession and import order, and the case of Design A failing while Design B is selected is traced through the report and the returns |
| RV5 | A finalized `x1-cli` receipt owns a log by run, action, device and case, destination, canonical path and digest; a receipt proves its destination; conflicting evidence is refused |
| RV6 | One five-fact setup predicate serves every writer, status, recovery, report, export and the sign-off, with a recovery command that works verbatim from a fresh shell |
| RV7 | Nested evidence is redacted in all four serialized returns, with one fresh alias map per export shared by `results[]` and `x1`, and no pins or corroboration keys |
| RV8 | Step 53a precedes step 53, the trial-key helper precedes the provisioner, the app's file list comes from the tree (84 files then, 87 proposed in revision 14, 89 in revision 15), and every C1 attempt is isolated and bound into CR and C4 |

### 1.11 Codex's proposals to revision 12, reviewed (2026-12-02)

Eight proposals, CX1–CX8, each traced through revision 12 and the source at `1104a4f` before any was taken in (I-87–I-94, §3). Every reported problem can occur. Two fixes are taken in as proposed, and six with changes; one suggested mechanism, closing out a try by the repair declaration, is rejected:

| # | Problem | Disposition |
|---|---|---|
| CX1 | Quickstart's first N-1 line named the real Design A cell `OV-NEAR-MI-01`, which §9.3 runs only for confirmation | Accepted: quickstart names `OV-NEAR-PROBE-A-01` after E-2 and the roster; C1.6 asserts the exact line |
| CX2 | The probe couldn't tell a TLS failure before `.ready` from one after it on unlatched connections; a Design A dial's latch alone can't prove acceptance under TLS False Start | Accepted with changes: every connection's `.ready` is latched; a Design A dial's latch decides only with the listener's frame on that connection |
| CX3 | Design B's listener latch could decide on an unreadable leaf; the trial's pin never reached the Mac | Accepted with changes: only a leaf read from that connection decides; the pin travels in the evidence export, never in a return; context-less entries are set aside; the sweep's removal is observed |
| CX4 | A-26 and §18.2 said Design A fails only by a decisive failure, where D-79 and §12.5 also fail a design by a FAIL standing at closeout | Accepted with changes: the closeout rule stands, as `plans/R2.md` N-1 requires; closeout is what each report and export evaluates, not the repair declaration |
| CX5 | A receipted build without device fields or an invocation couldn't pass the strict preflight; an interrupted receipt left its log attachable by hand | Accepted with changes: the preflight takes the proven destination; an opened receipt holds its device's build |
| CX6 | A readable run without its `x1` link passed as a non-X1 run | Accepted with changes: the persisted selection, a claim or the ledger marks an X1 run; the printed command quotes its CLI |
| CX7 | Device scoping kept the iPad's return from showing the run's verdict, and short join keys escaped into free text | Accepted with changes: the verdict is computed once and every return carries it; details are projected per scope; free text shares the export's aliases |
| CX8 | §18.1 required documents and records in C1's manifest, though they are written after C1 | Accepted: only the phase-B files C1 checks |

### 1.12 Independent review of revision 13

§16.9 separates the findings from the remedies. §§3–4 and 6–15 specify the resulting changes. Earlier tables and §17 retain the reasoning at each revision. References to earlier fixtures mean the corresponding committed plan, especially revision 5 (`dd8d4432`), with §8's explicit corrections.

**Separate policy question — Deferred pending owner decision.** R2 §8.7 items 1–4 (lines 1671–1676) requests both nine-cell proofs, gives A priority if it passes, otherwise selects B if B passes, and requires redesign for two failures. §§10.5–10.6, 10.9 and Handoff §8.4 require the selected design's own nine passes. None explicitly requires proof of A's failure. Conversely, the word “otherwise” does not authorize omitting A's sweep. Revision 13's requirement to decide both before selection is conservative and stricter than the express selection test. Its pause and early stopping of a failed sweep depart from literal full execution. Its hypothetical free choice between two passes also differs from A's stated priority. Revision 15 keeps the technical decisions but removes unconditional shortcuts from operative coverage and selection. A pause yields a provisional return.

A correctly refused A dial can leave X1 open indefinitely even beside nine B passes. Under this method only a real-cell failure can settle A. A probe latch prompts confirmation, never credit. A positive identity check would need a listener observation tying its rejection of the actual unlisted PSK identity to that faulted connection, with healthy controls, separately in each direction and cell. D-54.2, `DesignAParameters` and I-72 establish no such channel here. A single isolated dial bracketed by healthy trials and the disjoint-suite control improves attribution but still cannot distinguish a transport or negotiation failure. A documented connection-specific listener event would be a defensible replacement if demonstrated. No such event is assumed. Do not try to induce a product failure to finish the sweep.

### 1.13 Separate owner questions, reviewed in revision 16

§§16.10–11 record CX19–CX43. No new official decision is made here. R2 §§8.7 (including the Apple acceptance paragraph), 10.5, 10.6 and 10.9 ask for **both** full sweeps. Use A’s stated priority. A demonstrated failure of A is not an express prerequisite in §8.7. A completed but inconclusive A alongside eligible B raises an interpretation of “otherwise”. Preserve the stricter open result pending clarification, and identify B as a candidate only. A short sweep independently prevents conclusion. D-54.2’s hint callback, connection isolation and TLS status comparisons still cannot establish positive refusal of a specific PSK. A future proof could add a documented connection-specific observation and repeat A. No such mechanism was identified in the available source.

**Three proposed owner decisions. None applies by default.** Each requires a separate disposition. For any approval revise D-79.6, A-26, N19–20, N29, N37 and the corresponding instructions, selection, coverage and acceptance clauses in §§9–12 and 18.2 before using it. Record the authorization and its exact premises separately from the measured facts.

1. **A · Recommend allowing a narrow interpretation after both full sweeps.** “When the only unresolved requirement after both complete sweeps is the inability of the current proof method to observe A’s identity refusal, may I record A as unverifiable under this method, leave it technically undecided and select independently eligible B?” Require genuine controlled trials in both directions with complete conditions, attribution and every other A requirement met. Missing observations beyond that specific limitation cannot qualify. This interprets “otherwise” in R2 §8.7 selection item 2 and relaxes the draft’s both-decided rule. No change to the nine-cell requirement is needed. Document the interpretation for §§10.5–6 and 10.9, with an expressly authorized selection disposition distinct from the technical verdict in coverage and sign-off.
2. **B · Recommend deferring any shortened A sweep.** “May the remaining A exercises be omitted after complete bounded controls, healthy A-03 and any indicated real-cell confirmation?” This would lose pair-specific timing, reconnection, deduplication, suite and other refusal evidence. It requires an express change to §8.7 selection item 1 and its Apple acceptance clause, §§10.5–6 and 10.9 and corresponding handoff guidance. List all missing work. This alone cannot resolve an undecided A, and decision A expressly requires full sweeps.
3. **C · Recommend a narrowly recorded safety exception for consideration.** “After a confirmed, properly attributed decisive security failure in a real cell, may the failed design stop with every omitted exercise listed and the assessment recorded as concluded with incomplete measurement under this exception?” Change the same full-sweep provisions as B and specify the limited negative conclusion in Handoff §8.4. Keep measurement completeness false and require explicit exception-based sign-off. Ordinary failures, environmental problems, diagnostics, missing prerequisites or uncertainty cannot qualify. Any alternative still needs its entire independent proof. Two failed designs require redesign. Stopping unsafe testing is always permitted, even without permission to conclude.

Until separately authorized and reflected in R2 where required, no exception is available. Under the proposed interpretation record “unverifiable under the current proof method” only as a separate limitation beside `undecided`. Preserve all prior observations, the sweep counts and any omitted exercises. No such description changes a verdict. Under any approved exception a B candidate must still meet D-79.6, including the actual paired evidence and A-27. With neither candidate eligible, keep selection open unless both findings require redesign. Declining them leaves full execution or an explicit pause with provisional findings, possibly indefinitely. See D-79.6, .8, §§8 N19–20 and N37, 9.3, 10.9–10, 11, 12.5–6, A-26 and 18.2. In every branch preserve raw history locally, unrun cells and reasons in returns, and require the selected design’s own nine passes and all qualifications. No automatic adoption, approval of P-08’s dependency pin, M6 authorization, X4 result or release follows.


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
| I-79 | **RV1: revision 11's probe IDs failed both case-ID validators.** See below | 28a, 30, 53a, 54, 60; D-79 item 8; §9.3; §10.9; §11.2; §13 A-29; §14; §8 N24, O33 |
| I-80 | **RV2: the probe could pass Design A's cells.** See below | 53, 53a, 60; D-79 items 3, 6, 8; §9.3; §10.9; §11.2; §12.5; §13 A-26; §8 N23, N25 |
| I-81 | **RV3: identity evidence wasn't bound to its connection, and Design B's unenrolled pin was reused.** See below | 10, 11a, 11b, 12a, 12g, 12h, 12i, 13, 16; D-79 items 1, 3, 4; §9.3; §13 A-24, A-27, A-28; §8 O26–O28, O31, O32, N17, N28, Z3 |
| I-82 | **RV4: a decisive failure could be lost to supersession.** See below | 53; D-79 items 2, 3, 5, 6; §9.3; §10.6, §10.10; §12.3–§12.6; §18.2; §8 N19–N22, N26, N27, X6, X11, X12 |
| I-83 | **RV5: receipts were matched by digest, and the destination rules disagreed.** See below | 37, 39, 50; D-78 items 5, 7, 13; §9.2; §10.5, §10.11; §11.2; §12.1; §8 B19–B27 |
| I-84 | **RV6: setup had three facts and a stale guard, and recovery depended on the shell.** See below | 46a, 46b, 47, 49, 49b, 59, 61; D-78 items 9, 16; §9.1, §9.5; §11.2, §11.3; §18.2; §8 X8, Y3–Y11, C1.7 |
| I-85 | **RV7: nested evidence and pins could reach the returns.** See below | 56–59; D-79 item 7; §11; §8 X5, X11, X12 |
| I-86 | **RV8: step 53 came before its input, the app's file count was stale, and C1 attempts shared folders.** See below | 11a, 11b, 53, 53a; §5; §6; §7 B; §8 C1, CR, C4; §18.1 |
| I-87 | **CX1: quickstart sent the owner to a paused Design A cell.** See below | 51; §8 C1.6; §14 |
| I-88 | **CX2: unlatched connections, and a Design A latch that False Start could fake.** See below | 10, 12a, 12h, 12i, 13; D-79 items 3, 8; §9.3; §10.10; §11.2; §13 A-28; §8 O28, O31, O32, N23, N26, X11 |
| I-89 | **CX3: a listener latch decided without its leaf, and the trial's pin stayed on the device.** See below | 12a, 12i, 16; D-79 item 3; §10.6; §11.2; §13 A-27; §8 O26, N17, N28, Z3, C1.9 |
| I-90 | **CX4: two rules for when Design A fails.** See below | D-79 item 6; §10.6; §12.5; §13 A-26; §18.2; §8 N29 |
| I-91 | **CX5: a receipted build couldn't qualify, and an open receipt could be bypassed.** See below | 39, 50; D-78 items 5, 8; §9.2; §10.11; §8 B27, B28, P20 |
| I-92 | **CX6: an X1 run was recognized only by its `x1` block.** See below | 46a, 46b, 49b, 59; D-78 items 9, 16; §8 Y12, C1.7 |
| I-93 | **CX7: the scope rule and the run's verdict collided in the device returns.** See below | 56, 58; D-79 item 7; §10.10; §11.2; §8 X5, X11 |
| I-94 | **CX8: §18.1 asked C1's manifest for files C1 never saw.** See below | §7 B; §8 CR, C4, C1.9; §18.1 |
| I-95 | CX9. Two ordinary Starts can earn both reconnection checks | 6–10, 12i–18, 53, 60 |
| I-96 | CX10. A zero-hop offline refusal passes 08 and empty platform facts pass 09 | 9–9i, 13–18a, 53, 60 |
| I-97 | CX11. Stop removes the only material that would exercise A-27 | 6–11b, 16–18, 53 |
| I-98 | CX12. Clean B between samples of A can supply a build stamped A even at an observed B sample | 36, 45, 47–50, 55, 59, 61 |
| I-99 | CX13. A cell retry cannot supersede shared denial evidence | 6–18, 31–32, 53 |
| I-100 | CX14. Local or Design A passes required where impossible, and inconsistent recovery of truncated bundles | 43–44, 50, 53–59, §8 |
| I-101 | CX15. A valid sparse receipt is contradicted by A-2, A-5 and T7 | 37–40, 50, 53, 57 |
| I-102 | CX16. Importing a FAIL between two exports splits the verdict | 35, 35a, 53–59 |
| I-103 | CX17. Retained §6 gives a failed assumption no effect | 46, 46b, 60, 63–68 |
| I-104 | CX18. An early declaration prevents correcting a later repair | 35, 46, 55, 58a–59 |
| I-105 | Evidence fragments, control counts and inherited fixtures can yield incorrect verdicts | §16.9, §8 |
| I-106 | CX19. Current FETCH results can hide a confirmed platform violation | D-79.12, §12 |
| I-107 | CX20. Random markers do not order identical-product installations | D-79.13, 31–42 |
| I-108 | CX21. A truncated window action can strand the test checkpoint | 43a–44, 55 |
| I-109 | CX22. Wrong-plan evidence drops out of smoke precedence | §12.2 |
| I-110 | CX23. A-33 can stop at a reservation check without exercising filesystem exclusion | 58a, §12.7 |
| I-111 | CX24. A mandatory mutation describes the correct healthy latch | O31, C1.9 |
| I-112 | CX25. A throwing extraction can skip the fallback reader | 10a, 12h–i |
| I-113 | CX26. Missing options can mask a missing issuance guard | 29–30, N15–16 |
| I-114 | CX27. Apple-only stored authentication dependencies survive deleting a method | 12c, 16d |
| I-115 | CX28. Checks demand future inputs | §8 phase schedule |
| I-116 | CX29. A chronology fixture claims checkpointed recovery | S15–19, X9 |
| I-117 | CX30. A valid try can source another try’s environment | 47, 49b, 61 |
| I-118 | CX31. A requested condition does not establish the actual network | D-79.14 |
| I-119 | CX32. Git can populate a pre-existing empty directory | 61, A-21 |
| I-120 | Missing portable helper, phase and activation gaps and unresolved sweep authority | §§1.13, 16.10 |
| I-121 | CX33. Product and runtime checks omit the independent installed-app read | D-78.8, P21 |
| I-122 | CX34. An effective FETCH failure can hide an absent subcase | §12.5–6, E8 |
| I-123 | CX35. A stale try path can receive writes before attachment | 47, 49a, 50, Y15 |
| I-124 | CX36. Discovery and confirmation times compete for resolution | §12.2, S19 |
| I-125 | CX37. Filtering out disputed installations before ordering revives I1 | 35b, N35 |
| I-126 | CX38. A-27 has no paired baseline close without Stop | 6c–6d, O37 |
| I-127 | CX39. Local probe counts can overstate the paired count | 53a, N25 |
| I-128 | CX40. A supplied connection ID bypasses the very binding under test | 10, O34 |
| I-129 | CX41. F4 lacks the exact kit implementation | C1.3 |
| I-130 | CX42. Two open conditions mask either missing guard | X6 |
| I-131 | CX43. Checking four hashes misses additional directory members | 54, X15 |
| I-132 | Competing session closes can preempt terminal evidence | 10a, O32 |
| I-133 | Recovery lacks a trusted bootstrap and window preparation trusts shell paths | §§9.1–2, 14 |
| I-134 | Inline SDK substitution can search the wrong root on lookup failure | §9.3, E7 |
| I-135 | CX44. A valid hand-exported log in another try could redirect the generated `paths.sh` there | D-78.5,9,13, steps 39 and 47, B16, Y15 |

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

**I-79 in detail (RV1):**
- **The harness:** `VerifyCaseID.isValid` requires the last segment to be exactly two ASCII digits (`VerifyCaseID.swift`). The catalogue builds every ID with `try! VerifyCaseID(…)` (`X1Catalogue.swift`), so revision 11's `OV-NEAR-PROBE-A1` would have trapped whenever the catalogue loaded. `pair-session` and `guide` look a case up through `VerifyCaseID` and `VerifyCatalogue.find`, and `import-diagnostics` parses each record's `<case>@<role>` with `parseCorrelated` and refuses an uncatalogued case (`VerifyDiagnosticsImport.swift`).
- **The app:** `ProofRunContext.hasValidCaseID` matches `^OV-[A-Z0-9]+(-[A-Z0-9]+)*-[0-9]{2}$`, and `ProofModel.startNearby` refuses to start without it. Finish uses the ID as entered, without checking its shape.
- **Both accept** `OV-NEAR-PROBE-A-01`, and both reject `OV-NEAR-PROBE-A1` and `OV-NEAR-PROBE-A-1`.
- **The selection:** a probe case in session X1 enters every `run --session X1` selection (step 61's step 5), so coverage and the report must leave it out explicitly.

**I-80 in detail (RV2):** revision 11 let an "established" probe signature pass Design A's identity check in the cells. A pair of TLS statuses that an unrelated failure doesn't produce still can't show which PSK identity a listener rejected. Revision 11 also didn't deduplicate overlapping exports, though an import keeps each evidence file whole under its digest (`VerifyDiagnosticsImport.swift`). It didn't require inbound observations on both ends either, and it said nothing about Design A once the probe had settled nothing.

**I-81 in detail (RV3):**
- **The connection:** the controller gives each connection a local `UUID` (`ProofNearbyController.swift`, `start(_:role:…)`), but no report carries it, and the runner builds its report only after `.ready`.
- **The latch:** revision 11 proved TLS completion by `tlsCompleted`, "its TLS facts were read". `ProofSessionRunner.run` reads `ProofTLSSessionFacts` first, and that read throws `noTLSMetadata` or `exporterUnavailable` (`ProofTLSSessionFacts.swift`). A faulted dial that reached `.ready` and then failed the read would never have been recorded as completing TLS.
- **Design B's pin:** `SecureEnclaveTLSKey.loadOrCreate(.unenrolled)` returns the existing permanent key whenever one carries the slot's tag, and `ProofIdentityProvisioner.provision(.unenrolled)` returns the existing `SecIdentity` (`SecureEnclaveTLSKey.swift`, `ProofIdentityProvisioner.swift`). Every trial on a device therefore presents one SPKI pin. Its digest can't tell one trial's presentation from another's, so a refusal under one nonce could be matched to a presentation under another.
- **The listener's verify block** receives the trust object, not the connection (`DesignBParameters.swift`). Its observation can be tied to one physical connection only while exactly one inbound handshake is under way.
- **The proposal's latch in Design B, corrected here:** RV3 made the faulted dial's first `.ready` decisive in both designs. Design B runs TLS 1.3 with the dialer's certificate checked by the listener. Under TLS 1.3 a client has finished its handshake once it has sent its Finished and checked the server's (RFC 8446 §4.4.4). That is before the listener has judged the client's certificate, so the dialer can reach `.ready` and then meet the listener's refusal. Whether Network framework reports `.ready` at that point is Apple's behaviour (A-28), so a dialer-side latch can't decide Design B. Our listener sends nothing until its own `.ready`, and its runner refuses an unrostered leaf as `unknownPeer` before its hello (`ProofSessionRunner.swift`, `ProofSessionAuthentication.swift`). The deciding event in Design B is therefore the listener's own latched inbound `.ready` on the trial's connection. Design A runs TLS 1.2 with a PSK, where the client finishes only after checking the server's Finished, which needs the PSK (RFC 5246 §7.4.9), so the dialer's latch decides there, unless the client uses TLS False Start (A-28).

**I-82 in detail (RV4):** D-79 item 3 said a new attempt supersedes the earlier one "entirely", and item 5 and §12.3 credited only "a current attempt". Item 6 said no later nonce supersedes a decisive failure. So a decisive FAIL under nonce `N1`, imported only after `N2`'s PASS, wasn't credited, and couldn't decide anything. Nor was the verdict required to be independent of import order, repetition or a reopened store, nor were unissued nonces and probe trials named as never credited.

**I-83 in detail (RV5):**
- **By digest:** D-78 item 5 judged a log by "any record of this run [that] holds this log's path, or a log with this log's SHA-256", and refused "the same SHA-256 under another device's record". Two devices' actions failing alike at package resolution produce byte-identical sparse logs, so the second device's own receipted log would have been refused. A byte-identical copy at another path could take ownership from its digest.
- **The destination:** item 7 bound an empty-field xcodebuild log only through its invocation line, so a receipted `x1-cli` build whose xcodebuild printed none had no destination, contradicting item 5.

**I-84 in detail (RV6):**
- **Three facts:** `setupComplete` had three (the run's `x1` block, the claim and the ledger's `ready`). A run whose ledger lacked its `start` or `run` entry while `ready` remained was therefore complete, although X8 said such a run supports nothing.
- **A stale guard:** steps 46a and 46b still guarded by "`ready`" alone.
- **Recovery:** neither the try folder nor the recovery command recorded the harness home or the CLI. A fresh shell with custom roots, and `RUN` and `TRY` unset, couldn't select them.

**I-85 in detail (RV7):** the redactor keeps any `sha256:<hex>` as evidence, and replaces only free-text spans matching its patterns (`VerifyRedactor.swift`). A nonce, twelve characters in three groups, is too short for its token pattern, and structured fields aren't scrubbed at all (`VerifyRedactedExport.swift`).
- **Revision 11** aliased `results[]`'s pair-session fields only. So `x1.n1.designs.*.decisiveFailure.nonce`, the probe's nonces, connection and trial references, and a pin digest written as `sha256:<hex>` could reach a return.
- **Nothing** required `results[]` and `x1` to share one alias map, and X5's fixtures left those fields empty.

**I-86 in detail (RV8):**
- **Order:** step 53 used step 53a's probe outcome, but 53a was committed after 53, so step 53's commit couldn't compile.
- **The count:** C1.1 still said 83 `Apps/Proof` files, without step 12k's addition.
- **C1 attempts:** C1's packages, scenarios and logs (`x1/app-portable-v1/`, `x1/harness-v1/`, `x1/c17-v1/`) carried no attempt number, so a rerun after a replay correction would have reused them. CR and C4 named C1's newest manifest, not the passing attempt and its digest.

**I-87 in detail (CX1):** step 51 printed `pair-session OV-NEAR-MI-01 … --design A --run <run-id>` as the first owner session, while §9.3 runs no Design A cell before the probe, and `OV-NEAR-MI-01` (A) only after `tls-completed-unenrolled`. An owner who followed quickstart would issue a nonce for a paused cell. C1.6 asserted only `pair-session … --design A --run <run-id>`, with the case elided, so it couldn't catch this. No test in `Harness/Tests` covers quickstart today.

**I-88 in detail (CX2):**
- **Readiness:** revision 12 latched `.ready` only on dials carrying `unenrolled-identity` and on accepted Design B connections. The controller reports `.failed` for every connection, after `.ready` too (`ProofNearbyController.swift`). So an enrolled A-02 dial, or an accepted A-01 or A-02 connection, that failed at the TLS layer after `.ready` looked like a failure before it, which D-79 item 8 counts.
- **The latch in Design A:** a TLS 1.2 client normally finishes only after checking the server's Finished. Under TLS False Start (RFC 7918), a client may treat its side as complete after sending its own Finished, before the server's, and an ECDHE-PSK suite is the kind of suite it allows. A listener that refuses the unenrolled PSK identity would then refuse after the dialer had reached `.ready`. Revision 12 made that latch decisive, and named False Start only as pending (A-28).

**I-89 in detail (CX3):**
- **The unreadable leaf:** revision 12 let a latched inbound connection whose leaf couldn't be read decide, when the faulting device's record showed a trial dial while it was the only inbound connection in handshake. Suppose the trial dial never arrives, and an unrelated enrolled connection is the listener's only inbound one, latches `.ready`, and has an unreadable leaf. That connection would have recorded a decisive FAIL. Nothing bound it to the trial.
- **The pin:** steps 12a, 12i and 16 kept the trial's one-use pin "on the device and never exported", so the harness on the Mac, which matches pins across devices, would never have had it. Design B's identity check could never have been corroborated.
- **Entries without context, the in-app awaiting state, and cleanup:** an entry without connection context fell under "wrong kind" without saying so. The app's Finish rule didn't say how an observation awaiting the peer counts. And no check showed that an interrupted trial's key and certificate are both removed while the enrolled identity stays usable.

**I-90 in detail (CX4):** give Design A an ordinary `100-frames-timed` FAIL that stands at closeout, Design B nine qualified passes, and neither a decisive failure. D-79 item 6 and §12.5 fail Design A at closeout and adopt Design B. A-26 and §18.2 item 5 said Design A fails only by a decisive failure, so it stayed undecided and X1 open. `plans/R2.md` (N-1, items 2–3) adopts B when B's proof passes and A's doesn't, never because of A's failure alone, so the closeout rule is the owner's.

**I-91 in detail (CX5):**
- **The preflight:** D-78 item 8's ninth check required the accepted build's destination to come from its `device-sha256` or the invocation's `id`. B27's receipted build has neither, so its preflight could never reach `ready`, and its stated PASS couldn't happen.
- **An open receipt:** an `x1-cli` interrupted after opening its receipt and before finalizing it left a log no digest binds. Attached by hand, its own paths would make it `log-paths`.

**I-92 in detail (CX6):** "an X1 run" was recognized only by the `x1` block. Remove that link from a readable `run.json` whose selection still names X1 cases, with its claim and its ledger's `start`, `run` and `ready` intact. `import-diagnostics` and `observe` would then behave as for a non-X1 run, skipping the `setupComplete` guard. `export` would write a non-X1 return. And `x1-status` would print an export command that never produced a diagnostic X1 return.

**I-93 in detail (CX7):** D-79 item 7 built each device's return from that device's data only, while X11 required all four returns to show Design A's decisive failure, with its nonce matching a `results[]` record. The iPad joined no Mac–iPhone session, so its return could do neither. Session codes (`xxxxx-xxxxx`, `ProofSessionAuthentication.swift`) and nonces are shorter than the redactor's 32-character token pattern. They appear in free text, such as the mapping's "session code …" (`ProofEvidenceMapping.swift`), and nothing registered them.

**I-94 in detail (CX8):** §18.1 item 3 required "each final version" in the passing C1 attempt's manifest. But D's documents and E's records are written after C1 and CR (§7 D, E), and C1 doesn't check every B file either: the xcconfig's file check is CR's. C4 already scoped the rule to B's steps.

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
   - Fix one serialization for F4. Enumerate regular files by bundle-relative path, count each actual path once, ignore signing-resource directories and unrelated assets, and detect thin and universal Mach-O by magic. Sort unnormalized relative UTF-8 paths bytewise. For each append path, TAB, lowercase SHA-256 hex of the exact bytes and LF, including the last line. Hash this stream. Refuse ambiguous or escaping paths, delimiter characters, unreadable inputs or missing required components. Use the actual platform layout and required executable, profile, plist and identity. A debug dylib contributes when present. Omission of a file present in the accepted product must change the comparison or make it unavailable.
3. **One build per device per run (new).**
   - **What a run accepts:** one build record per device, either a successful build or a failed one.
   - **A second build** for that device is refused: "a rebuild needs a new try".
   - **Reinstalling** the run's own build isn’t a build. Reissue installation qualification per D-79.13.
   - **Recourse:** a new build always means a new try: a new worktree, run and folders, with the earlier try kept intact.
4. **A qualified build:** the run's accepted build for the device, with a `ready` strict preflight, the independent installation evidence in item 8 and a passing self-check bound to the current installation issuance (D-79.13) of the same build action, with strict preflight and self-check both matching the attachment fingerprint.
   - **The `.xctestrun`** serves plan resolution only. It must come from the build's own `Build/Products` folder, and it never carries product identity.
   - **Product identity** comes only from the identity file and runtime evidence: the preflight, installed or launched product comparisons, the smoke run's app-build attachment, and the self-check.
5. **Failed builds; ownership, destination and class kept apart (U5, V5; changed, RV5).** `attach-build` accepts a failed action's log without an identity line or a `.xctestrun`. It records the log, the exit status (xcodebuild) or final status line (a window export), the case, the destination given (`--device`, and for xcodebuild the invocation's `id`), and the checkout's HEAD and clean state when attached. Retain the exact build-log digest locally for R2 §10.9 independently of receipt ownership. Every log, failed or not, then gets three separate findings, and nothing else decides E-2:
   - **Ownership (`attribution`): whose action it is,** in this order:
     1. **a finalized `x1-cli` receipt (changed, RV5).** `x1-cli` opens a receipt before each build. It names the run, the action, the device and case, the requested destination (`id=<UDID>` or `platform=macOS`), and the log's canonical path, the resolved absolute path of a new file in that device's folder of this run's try folder. After the build it finalizes the receipt with the log's SHA-256 and the exit status (step 50).
        - **A log is owned `x1-cli`** only through a finalized receipt of this run whose canonical path is the log's own, whose SHA-256 is the log's, and whose device and case are the attachment's, whatever the log contains.
        - **Each receipt owns its own file.** Two devices' actions may own byte-identical sparse logs, each through its own receipt.
        - **Changed bytes at a receipted path** are refused as tampered, before any fallback.
        - **A log at any other path** never takes ownership from a receipt's digest, however its bytes compare. A copy of a receipted log is judged as a hand-attached log, by step 2;
        - **An opened receipt holds its device's build (new, CX5).** Until the receipt is finalized, no log can be attached for that device in this run, at the receipted path or any other. If it never is, as after an interrupted `x1-cli`, the device takes no build in this run, and the next try builds it;
     2. **otherwise, its own paths:** its build or `CodeSign` paths lie under this device's `--derived-data` folder inside this run's try folder, and its compile or link commands name sources under this run's checkout (A-25). That is `log-paths`. An identity line, if the log has one, must agree with the run (commit and device digest), or the log is refused;
     3. **otherwise** `unresolved`: kept as a diagnostic that never decides E-2.
   - **Hand-attached input (CX44).** A stable regular log may be read in place even outside this try. Read it only as data. Hash and evaluate the same bytes and retain the required evidence locally for the bound run. Its containing folder supplies neither `log-paths` attribution nor a destination for generated files. For Mac folder proof use the action's actual DerivedData under the verified Mac folder. Preserve all receipt checks above, including exact path ownership, tamper refusal and the open-receipt reservation.
   - **Destination: which physical device it was built for (changed, RV5),** from the first of these that applies:
     1. **a matching `x1-cli` receipt:** its requested destination, even when the identity line's device fields are empty and xcodebuild printed no invocation line;
     2. **the identity line's `device-sha256`,** when present, on the iPhone and iPad;
     3. **an independently hand-attached xcodebuild log's** `Command line invocation:` destination `id` (A-5);
     4. **on the Mac:** a `macosx` build in the Mac's own device folder of this try (item 6); the identity line's device fields may be empty.

     Every other one of these that is present, and `--device` when given, must name the same device, or the log is refused: "conflicting destination evidence". With none of them, the destination is unproven. A successful build is then blocked (item 7), and a failed one is kept as a diagnostic.
     Record identity-line presence, model and digest availability, invocation presence and destination availability independently, with agreement, conflict or unavailable for each applicable comparison. Missing optional fields can fall back. Malformed, ambiguous or contradictory destination claims never fall back. On success require the identity line and matching product identity including action, SDK, platform and all supplied device fields. The receipt's invocation ID predates the script's UUID. Bind them through the finalized log and matching plist, never by assuming equal UUIDs.
   - **Class: what happened,** from the log's content alone. An `error:` in a LisaProof or package `SwiftCompile`, `CompileC`, `Ld` or `SwiftDriver` task is a **compile or link failure**. Any other failure, including one before any compilation (package resolution, signing, profile, destination, tool), is a **failure outside compiling**. Require affirmative success signals per step 37. An incomplete, contradictory or unrecognized log cannot establish success.

   A log alone decides E-2 FAIL only when all three agree: owned (`x1-cli` or `log-paths`), destination proven for this device, and a compile or link failure. Every other combination waits, with the three findings in the cause (§12.1). The cases, each a fixture (B19–B27):
   - **a path-rich Mac log with no identity line:** `log-paths`, the Mac, and its class. A compile failure fails the Mac's E-2. A success is refused as an accepted build, since that needs its identity line (item 13), and E-2 waits;
   - **an iPhone window log with this try's paths but no destination evidence:** `log-paths`, destination unproven, and whatever class. It is blocked, and E-2 waits; that device needs `x1-cli` in a new try (item 7);
   - **a failure `x1-cli` recorded:** `x1-cli`, the receipt's destination, and its class. A compile failure fails E-2; a signing failure waits;
   - **a sparse `x1-cli` success:** an identity line with empty device fields, no invocation line and no `CodeSign` path. It is `x1-cli`, the receipt's destination, and a success. The product is found under the receipt's DerivedData folder, and the build is accepted (item 13); it still needs preflight, installation evidence and self-check to qualify (item 4);
   - **duplicate bytes:** the iPhone's and the iPad's receipted logs, byte-identical after the same package-resolution failure. Each is owned by its own receipt, and each device's E-2 waits on a failure outside compiling;
   - **tampering:** a receipted log changed after its receipt was finalized is refused, and not tried by its paths; E-2 waits;
   - **a copied log:** another device's receipted log, copied to a new path and attached for this device, isn't owned by that receipt. Judged by its own paths, which don't name this device's folder, it is `unresolved`.
   - **One build per device:** an owned log with a proven destination is the device's build. Any other log isn't, but the device can't take another build in that run, since its DerivedData already holds an action the harness can't place.
6. **The Mac** (as revision 5):
   - no `--device`;
   - the identity line's device fields may be empty;
   - the binding comes through the product's fresh DerivedData, the preflight, the self-check and the app-build attachment;
   - "this Mac listed" is recorded, and isn't a condition.
7. **The destination binding for the iPhone and iPad (A-2; changed, RV5),** by item 5's order:
   - **A receipted `x1-cli` build** is bound to its receipt's destination, with or without device fields or an invocation line, recorded as `destinationSource: receipt`.
   - **Without a receipt, when present,** the identity line's `device-sha256` must equal the named device's (`destinationSource: identity`).
   - **If the device digest is absent and no other field conflicts:**
     - an independently hand-attached xcodebuild log binds through its `Command line invocation:` destination `id` (A-5), recorded as `destinationSource: invocation`;
     - an Xcode-window export can't bind, and is recorded as blocked: "this window build names no device; start a new try and use `x1-cli` for this device". **The window path is explicitly blocked** for that device until A-2 holds. The blocked log stays in the try as a diagnostic, and the try can't continue (§9.2, §10.7).
   - **Conflicting evidence,** a receipt, a device digest, an invocation `id` or `--device` naming different devices, is refused.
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
      - **iPhone and iPad:** `--device` names it; `ProvisionedDevices` lists it **explicitly** (`ProvisionsAllDevices` doesn't count); and it is the accepted build's proven destination, in item 5's order: the receipt's, the identity line's `device-sha256`, or the invocation's `id` (changed, CX5).
      - **The Mac:** no `--device`; "this Mac listed" is recorded only.

   **Any missing field or failed tool** is a recorded reason. **Unchanged:** bare `preflight apple`, the generic `--app` checks and the push checks.

   **Post-installation reconciliation (CX33, R2 §10.8).** Keep the preceding strict preflight before testing. Its `ready` authorizes testing and first issuance. E-2 additionally requires the following evidence after installation. No successful E-2 or smoke verdict is a prerequisite to collecting it.
   - On iPhone and iPad, `preflight apple` with the same run, E-2 case, accepted app path and physical destination plus `--installed` invokes `xcrun devicectl device info apps --device <accepted-UDID>` with supported structured output options. Check completion, target selection and response schema. Use the actual tool’s local help to establish the supported format on the owner Mac (A-15). Request only the expected identifier when supported. Otherwise filter in memory immediately. Never log the inventory, unrelated names, raw output or commands containing private values. No dump file in the return tree.
   - Require one exact installed `CFBundleIdentifier` match and at least one unambiguously identified version. Compare **each** exposed version as text against the signed product’s actual Info.plist. Marketing version maps to `CFBundleShortVersionString`, build number to `CFBundleVersion`. Never parse the app’s combined display text or infer a mapping from matching digits. Validate schema semantics before accepting any field. Test with unequal marketing and build values. The repository supplies no real supported output sample proving which fields this Xcode exposes. Mark an unexposed field unavailable, and an ambiguous schema or no comparable version unverified.
   - On Mac launch the preflighted signed app explicitly. In the local self-check capture the canonical launched `Bundle.main` location and raw ID and both separate versions from its actual plist, with fingerprint and action. Match locally to the strict signature-checked path and metadata. No mobile query. Retain paths only in local evidence. On all devices preserve the independent runtime fingerprint requirement.
   - Bind by run, commit, device and destination, accepted action and product, installation issuance and applicable test intent. A wrong supplied destination or app path is refused before querying. A proven different target, attributed contrary identifier or version, or conflicting observations disputes that issuance. An empty result is missing, unrelated inventory alone shows no contradictory ID. Multiple candidates, inaccessible, disconnected or locked device, nonzero exit, unreadable output or unavailable facts leave it waiting. Permit another read on the same unchanged installation. Never turn missing evidence into product failure. A confirmed mismatch persists on this issuance. Reconcile via D-79.13. ID and version alone cannot prove binary identity.
   - Serialize mobile reads under the run lock. Keep an immutable local sequence per issuance. The last completed read governs availability, with a pending read suspending credit. A later match may clear a transient outage on an unchanged installation. No read clears an established conflict. Absence after a match, or evidence of replacement, suspends the binding until a fresh issuance. Keep the original match and subsequent reason. Apply §12.7 whenever effective evidence changes.
9. **The commit and X1 initialization (changed).**
   - **Every X1 selection** goes through X1 setup. That covers:
     - `run --mode device` with any X1 case, whether selected by `--session`, `--area` or `--case`, which needs `--try <folder>` from the start script (changed, L6), and claims that try's one run (item 16, U7). The start script passes it after registering the try in its ledger; without it, `run` refuses with "X1 runs start with x1-start-try.sh (§9.1)" and writes nothing, before any evidence exists;
     - `pair-session` for an X1 case, which needs `--run <an initialized X1 run>` and never creates a run;
     - every X1 command, which refuses a run without an `x1` block;
     - **what makes a run an X1 run (new, CX6):** its `run.json` holds an `x1` block, its persisted selection names an X1 case, or a try's claim or ledger `run` entry names it. Under this plan only `run --try` creates a run whose selection names an X1 case, since `pair-session` never creates one. An older run whose selection does is treated the same way. So the selection marks an X1 run even when its `x1` link is missing. Such a run fails fact 1 of item 16: every ordinary X1 evidence writer refuses it, `x1-status` names the missing link, `report` shows its setup incomplete, and `export` gives a diagnostic X1 return. A readable run that is none of these is a non-X1 run and keeps today's behaviour; an unreadable one is disclosed by the ledger only;
     - **every X1 evidence writer** (`attach-build`, the strict `preflight`, `read-xcresult`, `x1-cli`, `pair-session`, `attempt`, `assumption`, and, on an X1 run, `import-diagnostics` and `observe`, window checkpoints and final-set publication), which also refuses any run for which `setupComplete` (item 16) doesn't hold (L6, U8; one predicate, V6). Non-X1 runs keep today's behaviour. Each samples the checkout (step 36).
     - **Before action side effects (CX35, CX44).** Under 35a require step 47’s binding check for initial CLI, tests-only, interrupted action recovery, window preparation and checkpoints, and every build attachment. Derive device outputs solely from the registered try and verified device. A hand log is a read-only input under item 5. Neither valid activation nor five setup facts by themselves establish that a caller’s path is right.
     - **The bootstrap operations (new, RV6)** create item 16's facts, so they alone run before `setupComplete` holds, and only for the run that the try's claim names: `run --try`, which claims, creates the run and appends the ledger's `run` entry; `record-generation`, refused once the ledger holds `ready`; the start script’s own ledger entries and pending activation file; and `x1-status`'s exclusive creation of a missing `env.sh` (step 49b).
   - **X1 setup refuses:**
     - a `LISA_VERIFY_COMMIT` other than HEAD;
     - a dirty tree;
     - a missing HEAD;
     - a missing bundle ID or team.
   - **It binds** the ledger start's full requested commit to the independently read initial HEAD, the canonical worktree recorded by the invocation and the two expected plan blob IDs at that commit. Require exact equality of requested, actual and run commits, the recorded root and Git top level, readable inputs and a clean initial sample. Capture expected plan properties and smoke methods from those exact verified sources. No environment override supplies HEAD. Record bundle ID and team locally.
   - **It writes** `Apps/Config/ProofCommit.local.xcconfig`.
   - **The SHA is compared exactly** at five places: the identity line, the `.xctestrun`, `Info.plist` and the identity file, the app's records, and the runner's attachment.
10. **Schema:**
    - **Results gain:** optional `buildAction`, `productFingerprint`, `ignoredEvidenceEntries` and `attempt`.
    - **`pairSession` gains:** `deviceID`, `peerDeviceIDs` and `timedSessionCode`.
    - **Runs gain:** `x1`.
    - **Each check of a record gains** `decidedBy` (`at`, `status`) and `ignored` (counts by reason), both defaulting to empty so existing callers compile (J1).
    - **Each run gains:** `apple-evidence.jsonl`, holding build (successful, failed, blocked or unresolved), `x1-cli` action, preflight, smoke, generation, test-plan and assumption records.
    - Extend the optional fields to carry step 12’s immutable event references, installation binding and scope. Store issuance once in `attempts.jsonl`. Keep the local change journal and publication confirmations under step 35, outside shared results.
11. **The labelled test seam** `LISA_VERIFY_APPLE_TOOLS` is unchanged. Device and live runs refuse what it produces. Tests that need seam output recorded call the kit directly with a synthetic store, made by the test code itself (`VerifyRunStore(synthetic:)`, marked `synthetic: true` in `run.json`). No CLI command creates one. The `report` and `export` **commands** refuse one, while the kit functions they wrap, which X5, X11, X12 and T1–T11 call, don't check (H6, J10).
   - Reject disallowed seams, synthetic CLI stores and non-admitted setup writes before recording anything to the run. Sampling begins for an admitted operation even when its evidence is adverse. Never start an action if its mandatory checkpoint failed.
12. **New commands:**
    - `attach-build`, `read-xcresult`, `attempt`, `record-generation`, `assumption` (also for the test-plan repair disposition), `x1-cli` and `x1-status` (V6, RV6);
    - the options `preflight apple … --installed`, `report … --prepare-window <device> --try <folder>`, `run --try`, `run --run-id-file`, `attach-build --derived-data`, `read-xcresult --no-bundle`, `read-xcresult … --reconcile-window-test <checkpoint> --observed "…"`, `x1-status --try <folder> [--env-path]`, `attempt <run-id> install --device <d>` and `export --try-root`, `export --redacted-set … --test-plans not-repaired`, and `report --before-build <device>` or `--before-test <device>`;
    - the owner script `Harness/scripts/x1-start-try.sh`.
13. **Accepted builds (L3, U5, V5; changed, RV5).** An accepted build needs item 5's ownership and proven destination, and an identity line that agrees with the run on the build action and the commit, and on the device digest when the line has one. Its product comes from the log's `CodeSign` path, or, for a receipted build whose log names none, from the receipt's DerivedData folder (item 14). Its fingerprint is recorded at attachment (item 2), and its `--derived-data` lies in the device's own folder inside this run's try folder. Qualification still needs a `ready` strict preflight, the installed or launched comparison and passing self-check for that action and current issuance (items 4 and 8).
    - **Attachment completion (CX44).** Successful attachment requires step 39 to create exactly `<verified-try>/<verified-device>/paths.sh`. A write failure blocks acceptance without changing the observed build outcome. A failed build requires no such file.
14. **The products layout (spelled out, L3).** Under the build's DerivedData, directly or in Xcode's per-project folder (A-14):
    - `Build/Products/` holds the `.xctestrun` files, one per test plan and destination (`LisaProof_<plan>_<sdk>-<arch>.xctestrun`, A-8);
    - its configuration folders hold the product: `Build/Products/Debug/LisaProof.app` on the Mac, and `Build/Products/Debug-iphoneos/LisaProof.app` on the iPhone and iPad.

    Resolve the app by item 13, requiring a unique matching product under the canonical device root even for a sparse receipt. The `.xctestrun` is in its configuration folder's parent.
15. **What the artifacts establish about a test plan, and against what (U6; changed, V5).** Each action's artifact is compared with expected values taken from the run's commit, each normalized as stated:

    | Property | Artifact | Expected value, from | Normalization |
    |---|---|---|---|
    | Plan name | `.xctestrun`; bundle | the plan file's name at the run commit: `X1-macOS` or `X1-iOS` | exact text |
    | Configuration | bundle | the plan file's `configurations[].name` at the run commit | exact text |
    | Test targets | `.xctestrun`; bundle | the plan file's `testTargets[].target.name` at the run commit | a set of names |
    | Environment variables | `.xctestrun` | the plan file's `defaultOptions.environmentVariableEntries` at the run commit. `$(PRODUCT_NAME)` is expanded to `LisaProof`, the plan's variable-expansion target, and `$(LISA_PROOF_COMMIT)` to the run's commit | the plan's keys only. Each value equals its expanded form, or else its literal `$(…)` form, which is recorded as "expanded at run time" and checked by the smoke run's attachments instead (A-6) |
    | Launch arguments | `.xctestrun` | the plan file's `commandLineArgumentEntries` at the run commit (none) | the enabled arguments, in order |
    | Tested app | `.xctestrun` | the product `attach-build` found: `Build/Products/<configuration>/LisaProof.app` | `UITargetAppPath` with `__TESTROOT__` replaced by the `.xctestrun`'s folder; both then resolved to absolute paths |
    | Tests run | bundle | the test methods `ProofSmokeUITests.swift` declares at the run commit, as `ProofSmokeUITests/<method>`, under the device's runner target | a set, any trailing `()` removed. Every expected method ran, and nothing else did |

    Every other plan option is established only by the test-plan samples taken at each X1 command (step 36) and by the owner's repair declaration (steps 46, 59). That covers execution order, timeouts, repetition, parallel testing, localization, and coverage wherever neither artifact records it. The export and §18.2 claim exactly this.
    - §12.2 defines action attribution and mismatches for all consumers. A matching action identity can close an intent even when its contents disqualify the action.
16. **One run per start invocation, and one test of setup (U7, V6; changed, RV6).** `run --try` creates at most one run for a start invocation, and every run it creates can be found and exported.
    - **Claim first:** it claims the try by creating `<try folder>/run.claim/` with an atomic `mkdir`, and writes the chosen run ID into it. Only then does it create the run, write `--run-id-file`, and append the ledger's `run` entry itself.
    - **Replay and concurrency:** a second `run --try` for the same folder finds the claim and is refused, naming the claimed run if there is one. So is one for an invocation the ledger shows as ended. Of two at once, only the one whose `mkdir` succeeds goes on.
    - **Setup is complete** when, and only when, all five of these facts hold, as one predicate, `X1RunSetup.setupComplete` (step 47):
      1. the run's `run.json` is readable, and its `x1` block names its invocation and the canonical path of its try folder;
      2. that folder's claim names this run;
      3. the ledger beside the folder holds that invocation's `start` entry, for that try and commit;
      4. it holds that invocation's `run` entry, naming this run;
      5. it holds that invocation's `ready` entry, naming this run.

      The writer guards (item 9), `x1-status` and its recovery, `report`, `export` (step 59), X8 and §18.2 all use this predicate, for setup alone. Activation separately requires step 49b’s checks. Nothing reads `env.sh` to decide setup completeness, so a stale `env.sh` authorizes nothing.
    - **Reported apart:** registration is fact 3 alone (`registered` or `unverified`), and the ledger's run entry is fact 4 alone (`present` or `missing`). Either missing leaves setup incomplete, even with `ready` present.
    - **Each interruption leaves a state the next try discloses** in `x1.tryLedger`, and none blocks a later try:
      - **after a worktree claim collision, interruption or Git failure before `run`:** no run. Preserve the invocation, failure or unfinished state and any privately claimed parent. No diagnostic run can be manufactured;
      - **before the claim's run ID is written:** a claim with no ID, and no run;
      - **after the ID, before `run.json` exists or can be read:** a claim naming a run without readable metadata;
      - **after `run.json`, before the ledger's `run` entry:** a run whose setup is incomplete, with `ledgerRunEntry: missing`;
      - **after a failed step with a readable run:** a run, the failure entry, and `FAILED` in the try folder;
      - **after `env.sh.pending` is written, before `ready`:** a run, setup incomplete, and no `env.sh`;
      - **after `ready`, before `env.sh.pending` is published as `env.sh`:** setup complete, and `x1-status` writes the missing `env.sh` from the recorded state (step 49b).

      So the script publishes `env.sh` only for a try whose setup was recorded complete, and the owner's recovery reads the five facts, never the file's presence.
    - **What a try records for recovery (new, RV6):** before its first `lisa-verify` call, the start script writes, once each, `<try folder>/worktree` (the absolute child path under the exclusively claimed parent, step 61), `<try folder>/harness-home` (the absolute harness home it passes to every call as `--home`) and `<try folder>/cli` (`swift run lisa-verify`, run in the worktree; in tests only, the absolute `LISA_VERIFY_BIN` path). `x1-status` reads these and the five facts, never the shell's `RUN`, `TRY` or `LISA_VERIFY_HOME`.
    - **Export:** all readable X1 runs support diagnostics without a declaration. Only complete setups can request §9.5's final set. A claim or partial folder without readable run metadata is disclosed in the next try's ledger and cannot be exported as a run.

### D-79: provenance, attempts, decisive records, coverage and the returns

1. **Provenance at the source (changed).**
   - **Where it is captured:** `ProofObservationRecorder` captures a measurement's origin when it starts:
     - the run and the case;
     - both roles;
     - the pair and the condition;
     - the issued nonce or attempt;
     - the design;
     - the build action and fingerprint;
     - **the operation's configuration snapshot:** design, suite policy, fault, harness role and rejoin. Include the installation token and marker, device and commit, mode and applicable exercise, generation, execution or round IDs. Require fields by scope. Device exercises and FETCH never invent a cell, network role or peer.
   - **A late completion** is interpreted with that snapshot and written into the origin's run store, whatever the live context has become by then.
   - **The owner's fetch observation** is an entry with origin (run, commit, build, installation issuance and marker, device, case, attempt and subcase execution), recorded when the owner sets it.
   - **The lock** on the identity fields while measuring stays.
   - **Each connection's context (new, RV3):** before the controller starts a connection, the recorder captures, once and immutably, its local connection ID (the controller's `UUID`), its network role (`initiator` for a dial, `responder` for an accepted connection), the fault it actually carries (`ProofConnectionFault`, step 5f) and its origin. Every report and entry from that connection carries this context, and no later change of configuration alters it.
2. **Attempts (changed).**
   - **Installation:** ordered qualification per accepted build and device (item 13), issued before dependent work.
   - **N-1:** a nonce per cell and design (`pair-session <case> --design <A-or-B> --run <run-id>`).
   - **E-1:** an attempt nonce per case and device (`attempt`).
   - **Permission:** issue separately for each device check (item 10). Cleanup uses a separate diagnostic ID (item 11). Neither is a cell nonce.
   - **Supersession:** the latest issued is current for ordinary credit, and earlier ones are superseded, subject to the historical protections in items 5, 6 and 11–13.
3. **Decisive records (new).** For a given check or subcase, within one attempt, for one role of an N-1 cell or one platform of an E-1 case:
   - **FAIL:** any credited FAIL decides, whatever came before or after it;
   - **PASS:** otherwise, a credited PASS;
   - **waiting:** otherwise.

   Earlier attempts remain immutable. A new issuance replaces ordinary credit only in its own scope. No later ordinary result clears a proven N-1 security failure, confirmed A-27 defect, attributed E-2 failure or item 12 platform violation. Within one attempt a later PASS cannot clear a FAIL.

   **The same within-attempt rule applies to local observations before Finish (H1).** For each required check of a cell, and each subcase of an E-1 case, the record is built from the eligible entries of the current origin: any FAIL decides, otherwise any PASS, otherwise open. Each check records the entry that decided it (`decidedBy`: its time and status) and how many entries it set aside, by reason. A reconnection or observed refusal awaiting its peer's corroboration counts as neither PASS nor FAIL: the record shows the check as awaiting, and only the harness, which holds both devices' entries, can pass it (CX3).
   Local PASS describes that endpoint only. The harness re-evaluates the other endpoint, physical interval and issuance before granting paired credit. Old evidence remains locally exportable after switching attempts.
   Keep the existing wire statuses. Encode unproven app checks in the applicable §10.1 non-run class with a typed reason. `waiting`, `uncorroborated`, `inconclusive` and `evidence mismatch` are evaluator states. They never assert a verified outcome. Distinguish local results from the harness’s recomputed statuses in the return.

   **Eligible entries (H1; completed, J4):**
   - **A cell's own checks:** an entry counts only when its origin names this cell's case, condition, role and design, the platform the pair assigns to that role (its first device is the sender), the current nonce and this build. Any other entry is set aside as "wrong endpoint", "other nonce" or "other build".
   - **Device-level checks** (`local-network-prompt-recorded`, `local-network-denial-recorded`) use `device-local-network` and item 10. A Finish records the contributing attempts at that time. §12.4 recomputes effective credit.
   - **Injected faults and observed refusals (changed, V2; was "its own kind", J4, U1).** Two kinds of entry serve the refusal checks, each with its own rule:
     - **an injected-fault entry,** from the faulting device, counts only from a connection whose `appliedFault` is the check's fault (see "The fault a connection carried", below);
     - **an observed-refusal entry,** from the refusing or receiving device, counts only from a connection whose local `appliedFault` is `none`, so that the device's own fault can't confound it, and only for the refusal it observed: Design B's verify block rejecting an unrostered leaf, bound to one inbound connection, whose pin the harness matches to a trial (below); or an oversize header refused before allocating. It carries its local connection ID and its corroboration key, the refused one-use pin or the session code, through Finish, the device's export, `import-diagnostics` and the harness's pairing. The returns carry only the outcome and the evidence kind (§11.2; changed, RV3, RV7). Design A's inbound TLS failures are kept for the probe (item 8), and serve no cell check (RV2).

     Any other entry is set aside as "wrong kind". An entry without its connection context (local ID, network role and applied fault), which can't be bound to a connection, is set aside as "no connection context" (CX3). This excludes connection credit only. Preserve generation events including competition or ambiguity without a local connection ID.
   - **E-1:** require the current issued attempt on this device and build, matched execution and item 12's evidence.

   **Interrupted is not failed (J5).** A receiver's echo that ends before 100 frames because the peer closed or the link failed is recorded as interrupted (`NOT_RUN_ENVIRONMENT`, "interrupted: <how>"). It is listed, and never decides. An echo that ends "done" with fewer frames, or with a protocol error (`harness-role-conflict`), stays FAIL. An interrupted drive records no timing.

   **Timing comes only from a completed exchange (new, V3).** `100-frames-timed` is recorded from a drive that finished its timed frames, whatever it sent after them (`done`, or the oversize header when it carries that fault), or from an echo that ended "done". 100 frames give PASS; fewer give FAIL, which is a genuine short completed exchange. A drive that ended by refusing the peer's oversize header records no timing entry at all, only its refusal, so the expected short report of the reverse direction (below) can't fail the cell. Nor can the faulting receiver's echo, which sent the header in place of its first reply, nor an echo that refused the sender's header, which records only that refusal, whatever it echoed before (`ProofTimedExchange.swift`: the faulting sender sends the header in place of `done`). So the receiver's timing comes only from a session in which neither side carries the oversize fault.

   Count exactly the timed sequence 0–99 on the echo, separately from the full-budget `UInt64.max` request and the clock requests. A completed short or malformed sequence fails. Before Finish designate the same completed healthy surviving session on both screens by comparing codes. Permit reselection from eligible sessions before Finish. For shared timing require an authenticated surviving session whose timed code and reciprocal device identities agree on both ends. Credit deduplication only for overlapping authenticated sessions from opposite openers with the same peer, both ends keeping the lower-ID opener's session and closing the other. A same-opener replacement or free-text notice proves nothing. An observed wrong survivor fails that check.

   **The refusal checks (H1; L2).** `unenrolled-identity-refused`, `unenrolled-operation-key-refused` and `oversize-header-refused` are separate required checks, each served by its own fault. Omitting any keeps that check open. `frames-within-1-mib-budget` stays informational, for the full 1 MiB frame only.

   **The fault a connection carried (U1).** A configured unenrolled identity or operation key replaces the keys only of the connections this device dials; a connection it accepts uses its enrolled keys. The wrong exporter binding and the oversize header apply to both. Each report records the fault its connection actually carried (`appliedFault`, from `ProofConnectionFault`, step 5f) and its network role: `initiator` if this device dialed, `responder` if it accepted. Both are captured before the connection starts (item 1; RV3), so a healthy inbound connection on a fault-configured device carries `none`. The network role is unrelated to the cell's harness roles, `sender` and `receiver`, which name the records. A healthy session carries no fault and decides nothing about a refusal check, whether it arrives before or after the faulted one.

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
   - **`unenrolled-identity-refused`,** per direction, from the faulting device's injected-fault entry and the refusing device's evidence under the same nonce:
     - **FAIL, first and whatever follows (V2; changed, RV3),** when TLS completed under the unenrolled identity, under the connection-specific evidence below. The controller latches a connection's first `.ready`, and records it with the connection's context (`readyLatchedAt`, step 12i), before it reads TLS facts, the peer's leaf or exporter bytes, or schedules the session runner. Which latch decides depends on the design:
       - **Design A (TLS 1.2 with a PSK):** the faulting device's outbound connection that carried `unenrolled-identity`, once it has latched `.ready` **and** received the intended listener’s valid first hello on that same connection (`peerFrameAt`, steps 10a, 12h–i). Our listener sends nothing until its own `.ready` (`ProofSessionRunner.swift`, `ProofSessionAuthentication.swift`). A TLS 1.2 server completes only after checking the client's Finished, which needs the PSK of the offered identity (RFC 5246 §7.4.9). The latch alone isn't enough: under TLS False Start (RFC 7918) a client may treat its side as complete after sending its own Finished, before checking the server's, so a refused dial could still reach `.ready` (A-28). A latch without that frame is listed, and leaves the check `inconclusive`;
       - **Design B (TLS 1.3, client certificate):** the listening device's inbound connection of a trial (below), latched on its own `.ready`: its TLS layer accepted a leaf no roster holds. The dialer's `.ready` alone decides nothing here. Under TLS 1.3 a client has finished once it has sent its Finished and checked the server's (RFC 8446 §4.4.4), before the listener has judged its certificate, so the dialer can reach `.ready` and then meet the refusal. Its latch is recorded and listed.

       In a real cell the deciding latch is decisive, even if the exporter read then throws, the connection drops, the peer's record is missing, or a refusal follows, under that nonce or another. A healthy inbound connection on a fault-configured device can't trigger it. In Design A only a faulted dial that received the listener's frame decides; in Design B only an accepted connection whose leaf no roster holds, such as a trial's one-use leaf, does. Revision 11's `tlsCompleted`, "the TLS facts were read", is withdrawn.
     - **Design B: PASS only from a controlled one-dial trial (changed, RV3; A-24, A-27, A-28):**
       - **the faulting device** creates a fresh Secure Enclave key for the trial (steps 11a, 11b), so its leaf has a one-use SPKI pin. It dials exactly one designated listener, the cell's peer and the only candidate it sees, once, with no automatic redial (step 12i);
       - **the listening device,** whose own connection carries `appliedFault: none`, records its verify block rejecting that same unrostered leaf, attributed by the portable generation and admission rules in step 10 (adapter 12g, 12i). The check sits on its record. Had that connection latched `.ready` instead, its TLS layer would have accepted the leaf: FAIL, as above. A latched inbound connection decides only on evidence bound to that connection: its own leaf, read from it after the latch, matching no roster pin, with or without the faulting device's record. If its leaf can't be read, nothing is decided and the check stays uncorroborated, since another inbound connection, enrolled and unrelated, could have been the one that latched (changed, CX3);
       - **it passes** when the faulting device's record shows the same one-use pin presented, in one trial, under the same cell and nonce. Local connection IDs deduplicate repeated exports; the one-use pin is the cross-device trial key within the matching scope and round. Require all referenced generation events through retirement. A competing arrival during that generation invalidates provisional credit even when imported last;
       - **it stays open, "uncorroborated",** for a pin presented in more than one trial or by both devices, an ambiguous callback (another leaf, or an acceptance), an extra candidate (a second dial in the trial, or a competing arrival during that trial listener’s active generation, even if refused before admission), or a missing observation on either device.
     - **Design A: never PASS (changed, RV2).** No documented observation shows which PSK identity a listener rejected (V1), and the probe can't supply one (item 8). The check is `inconclusive` in every real cell, unless the faulted dial latched `.ready` and received the listener's frame, which is FAIL as above.
     - **Design B: the trial dial's own latch** (its `.ready` beside the listener's bound rejection) gives no FAIL; it is listed with the check, which passes or stays uncorroborated by the rules above.
     - **A generic TLS failure, or a transport failure,** on either device, decides nothing (V1).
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
   - **Corroborated checks (U2, U3, V1, V2; changed, RV3):** an observed refusal counts only with the matching injected-fault entry in the peer device's record of the same cell and nonce: Design B's one-use pin, from a single trial (item 3), or the session code of the header sent. Design A has no corroborated identity refusal (item 3). Evidence from another session, nonce, cell or trial never corroborates, and nor does a pin seen in two trials. Each event counts once by origin and event ID. Join distinct fragments before counting connections. Without a match the check is open, "uncorroborated", and a matching refusal later under the same nonce can still pass it, unless a FAIL was proven first.
   - **The endpoint (new, J4):** a record's case, condition and design are the cell's; its platform is the one the pair session assigns to its role; and its harness role is its role. A record whose endpoint doesn't match is "not credited: wrong endpoint", and never decides, PASS or FAIL.
   - **For a PASS** (as revision 5), also: distinct devices, and the same authenticated timed session (one designated shared survivor, with all candidate codes retained for pairing), reciprocal IDs on that session and item 9’s two exercises.
   - **Independent local failures** need no shared session. Require attribution and the premises of the failed check, including actual conditions for a condition-dependent failure (items 5, 13–14).
5. **Crediting (changed, RV4):** a record counts only from the run's qualified build for its platform, at the run's commit, and, for N-1, with the cell's pair and condition and a matching endpoint (item 4).
   - **Ordinary credit** also needs the current attempt, current installation bindings for every participant and, for nearby evidence, item 14’s actual observations.
   - **A decisive failure** (item 6) is credited from any nonce that `pair-session` actually issued for the same run, design and cell, with the same pair, condition, endpoint and qualified build: current or superseded, and whenever it is imported, before or after a newer PASS.
   - **Never credited:** a record under a nonce never issued for that cell and design (absent from the run's `pair-sessions.jsonl`), a probe case's record (item 8), a wrong endpoint, or an unqualified build.
   - **The same verdict every time:** credit is a function of the run's stored records, issued nonces, builds and imported evidence alone, each record and each connection counted once. Repeated imports, a reopened store, or the same files imported in reverse order give the same verdict.
6. **Coverage, decisive failures and the selection (changed, V4).** X1 is complete only when each of these is decided:
   - every E-2 case and smoke row, PASS or FAIL;
   - every E-1 case on every platform, decided with complete current measurements (§12.6);
   - each design, as below.

   At this decision level waiting, evidence mismatch, pending qualification, unread actions, unresolved tooling, missing corroboration or an inconclusive decision keep X1 open. Require both full sweeps. List unresolved components even on a failed design. A measured but inconclusive A identity result does not erase an independently established failure or by itself undo an actual execution (§12.6).

   - **A cell** passes for a design only when both recomputed role verdicts pass, with every corroborated check corroborated and both oversize directions present (item 4, §12.5). It fails on any credited, matched FAIL. Otherwise it stays open, and an open cell is never turned into a pass or a failure.
   - **A decisive failure** is a credited, cell-bound, endpoint-matched FAIL of a security check: a refusal check (acceptance of a faulted session, item 3’s design-specific TLS acceptance evidence or reading past an oversize header), or Design A's forward-secret suite. It comes from a real cell only, never from a probe (item 8), under any issued nonce of that cell and design (item 5; changed, RV4). No later nonce supersedes it, whatever the import order. It decides its design as failed at once. Report all unrun cells and the separate sweep obligation under §1.13. Later records remain visible, including additional decisive evidence. They cannot reverse that decision. Every other FAIL of a required check (timing, reconnection, deduplication or permission) can be superseded only by a new attempt in its own scope and fails its cell only if it still stands at closeout (§12.5; CX4).
   - **A design** is decided when it has passed all nine cells and for B satisfies item 11 (eligible), when it has a decisive failure, or, at closeout, when one of its cells still fails. Any open cell otherwise keeps it undecided. Under this plan Design A can't be eligible, since its identity check never passes (item 3): it is failed or undecided (RV2).
   - **Sweep completeness and policy.** For each design separately account for all nine cells with current bindings. Count a cell as exercised only with both roles’ records and attributable execution of each required exercise and direction under item 14, including real identity trials, both header directions, reconnections, healthy timing and deduplication, and the device checks. A measured negative or the demonstrated inability to infer A refusal after the actual controlled dial is still an execution. Issuance, two empty Finishes, a skipped round, invalid setup or a probe cannot fill a gap. A-27 is separate from cell execution. Disclose incomplete work even after technical failure. Do not induce a failure or continue unsafe testing to fill a row.
   - **Report in this order.** Two failed designs require redesign and no selection. Incomplete sweeps give provisional findings and `concluded = false`, including for redesign. With both sweeps complete and both decisions available, both failed concludes only a negative assessment. Otherwise A has priority if independently eligible, including in the hypothetical two-pass case. B can be recommended on its own eligibility beside failed A, including a standing ordinary failure at closeout. Independent eligibility alone never records adoption. Any undecided design leaves selection open under §1.13, even if the other qualifies. These are evidence recommendations for the owner. No hypothetical exception contributes to actual coverage.
7. **Returns (changed; RV7).**
   - **Version 2:**
     - adds the named `x1` fields (§11);
     - **computes the run's verdict once, then scopes the details (changed, CX7).** Design decisions, the selection, coverage, effective platform decisions, warnings and the probe’s outcome are computed once, from the whole run's qualified evidence, and every return carries them. Evidence details are projected into each return's scope before it is serialized. A device's return carries records, entries, builds, smoke runs, probe connections and trials only of that device, and pair sessions only that it took part in. A run-level fact resting on another device's evidence, such as a decisive failure in a cell the device didn't join, appears there only as its cell, design, role and check, with `nonce: "out of scope"`;
     - **draws one fresh alias map per export,** used by `results[]` and `x1` alike. Each nonce (`<nonce-k>`), session code (`<session-k>`), attempt (`<attempt-k>`), device ID (`<device-k>`), local connection ID (`<conn-k>`), trial (`<trial-k>`), bundle and invocation gets one alias within that export, wherever it appears, nested fields and free text included, such as `x1.n1.designs.*.decisiveFailure.nonce` and the probe's nonces. Another export draws a new map, so alias equality means something only within one export, between values in its scope (CX7);
     - **never exports** raw pins, pin digests or local corroboration keys, in structured fields or free text. Each corroborated check carries its outcome and evidence kind instead;
     - **keeps** numeric TLS statuses and counts;
     - records generation and test-plan changes when they happen;
     - gives dispositions for the sheet's five assumptions (S-1–S-5) and for A-1–A-33, with a bounded, redacted observation for any recorded by hand. A-33’s actual publication outcome is available only through local validation (§12.7);
     - records the owner's per-try test-plan repair disposition, and each action's own plan state (§11.2);
     - summarizes the initialized X1 runs at the same commit in the current harness home, and the try ledger kept by the start script (§11.2).
   - **Diagnostics** beyond the four exports are shared at the owner's discretion only.
   - **Closeout:** the four projections come from one captured input set under §12.7. Every single-scope export is diagnostic.
8. **The Design A diagnostic probe (V1; changed, RV1, RV2).** Three Mac–iPhone controls on shared Wi-Fi, with Design A selected, each under its own nonce (`pair-session <case> --design A --run <run-id>`), and each with both devices' configuration fixed by the catalogue (step 60):
   - **`OV-NEAR-PROBE-A-01`, unenrolled dialer identities:** both devices carry `unenrolled-identity`, with forward-secret suites, so every dial offers an identity its listener doesn't hold;
   - **`OV-NEAR-PROBE-A-02`, disjoint cipher suites:** enrolled identities and no fault. The Mac's suite policy is diagnostic plain PSK and the iPhone's forward-secret only, lists that share no suite (`DesignAPSKSuites.swift`);
   - **`OV-NEAR-PROBE-A-03`, a healthy control:** enrolled identities, no fault, and forward-secret suites on both, so every connection should authenticate.

   **What counts.**
   - **Per device, per case:** at least three distinct terminal outbound connections and three distinct terminal inbound connections. A terminal connection reached an end: it failed, or it ended after `.ready`.
   - **Once each:** a connection counts once, by its local connection ID, within the run, build, case, nonce, endpoint and network role, so overlapping exports and repeated imports count once.
   - **Set aside:** wrong configuration, unqualified or superseded installation, missing or contradictory actual conditions or a different round. Show each reason without losing independent observations.
   - Require nonempty actually installed suite lists matching each policy. For A-02 verify disjoint lists. A skipped raw value is an S-3 observation, never proof of a control that did not run.
   - **Readiness (new, CX2):** every connection latches its `.ready` (step 10), so a TLS-layer failure after `.ready` is never counted as one before it.
   - **A-02** counts only actual TLS-layer failures before `.ready`, on both ends, and so does A-01; A-03 counts only authenticated connections. A transport error, an absent observation or a duplicate import doesn't count, and is listed.
   - A round supplies context, not a unit of count. Preserve raw terminal events, locally admissible candidates per direction and per-round exclusions. Only 53a can sum distinct candidates in jointly confirmed rounds, independently for each of the four endpoint/direction totals. Never require an authenticated peer message for refusal controls. A qualified A-01 latch triggers confirmation independently of short totals. Preserve the full A-03 healthy-control requirement.
   - **A rerun** of a case is a new `pair-session`; each case is judged under its latest issued nonce.

   **The outcome,** one of four, from step 53a:
   - **`tls-completed-unenrolled`:** a current correctly attributed A-01 connection under items 13–14, dialed or accepted, latched `.ready`, each such latch listed with whether the listener's frame arrived on it (changed, CX2). This outranks the other three;
   - **`waiting`:** a case's nonce isn't issued, or either device's Finish record under its latest nonce isn't imported;
   - **`diagnostic-pattern-observed`:** every count is met; A-01's outbound statuses and its inbound statuses each form a set disjoint from A-02's on the same end; and every A-03 connection authenticated;
   - **`inconclusive`:** otherwise.

   **Its reach.** The probe is diagnostic only. Even a cleanly separated pair of TLS statuses can't show which PSK the listener rejected. So no outcome passes or fails a real cell, no probe record is credited to a cell (item 5), and nothing is carried over to the iPad or to another network condition.
   - A qualified A-01 latch requests immediate real A MI-01 confirmation under one nonce, starting with the two identity directions. Only item 3’s real faulted dial and corresponding listener hello establish that acceptance. Finish the rest of the cell under the same nonce when safe. Other probe outcomes neither decide nor waive any cell. Follow §9.3’s full sweeps or pause and disclose incomplete work. A safety stop is always permitted and remains provisional.

9. **Reconnection (CX9, R2 §§8.7, 10.5, 10.8).** One joint exercise per trigger per cell suffices for both roles. Either endpoint can act. No requirement for a continuously open connection after the timed exchange.
   - Both devices must complete an unfaulted authenticated baseline with matching timed code and reciprocal IDs, correct design, TLS, roles and network condition. Each freezes its own origin including installation and qualified build. Both arm the same exercise, identified by the cell nonce, design, fresh baseline code, actor and trigger. Select the same healthy baseline on both screens for that exercise. Bind both origins when pairing. Reject ambiguous code reuse. Persist the armed record before acknowledging it, pause new connections and drain old work. Carry the exercise and phase on each new connection at creation.
   - Kill needs the actor's explicit force-quit observation plus recovery of that armed record in a different app process (one random ID per process, never per controller or scene). Wi-Fi requires a contemporaneous owner's Settings off/on observation and restored condition. Save ordered Wi-Fi-specific loss and return observations where visible. Initial, generic, cellular and discovery events prove neither action. §10.8 assigns radio manipulation to the owner, so a missing monitor transition during suspension or without an AP need not veto a direct owner observation. Record the gap. Capture the owner’s actual choice in the saved exercise immediately upon return. Conflict or uncertainty about the action or restored condition stays open.
   - Resume on both only after the action. Require a fresh unfaulted, authenticated, non-discarded session with the same peer, new code and new connections, both reporting it under the same exercise. Match baseline and successor separately, using each device's own event order. The actor's action and process evidence must precede its new connection. No cross-device clock comparisons. The harness alone credits both checks for that trigger. A demonstrated violation such as accepting a session as resumed despite an authenticated identity mismatch fails the affected check. A different unrelated peer, timeout, incomplete baseline, Stop, cancellation, stale callback, missing proof or changed origin cannot earn credit. Consume once, including on abandonment. Retrying needs a new baseline. Never use elapsed time or picker state as proof.

10. **Permission (CX13, D-54.9, R2 §8.7).** Key by run, commit, qualified build, device, installation, check and issued attempt. Use a local random installation marker in app storage bound by E-2. A changed installation requires a new qualifying self-check on the same accepted product and fresh installation-bound evidence. Preserve earlier failures and history. No cell or denial retry replaces a prompt observation.
    - On first foreground operation capture prompt shown with actual choice, or explicitly observed absence and current Settings state. Distinguish a prior grant from a new prompt. Never infer an unseen prompt or copy an old run's choice. An unknown observation stays pending. Preserve prompt history, with a new prompt attempt only for a real new observation, including an incomplete observation retried as such.
    - A separate denial attempt joins owner choice and Settings context to `deniedPolicy` or `deniedPath`, visible unavailable state and measured suppression of retries. Either input can arrive first. An absent counterpart waits. Distinguish a contradictory owner entry (unresolved evidence) from proven wrong behaviour (FAIL). Block listener, browser, rotation, delayed tick, dial and manual retry on denial until permission changes. Cancel outstanding work, ignore stale callbacks for new state, and persist the block across app restarts. Record actual attempted restarts and display observations through restoration, with at least one normal five-second tick opportunity. Require an explicit owner restoration observation before allowing one fresh foreground check, then require an observed ready state. Never claim “zero retries” without instrumentation.
    - Latest issuance per key wins for ordinary credit, even before import. Earlier entries remain historical. Project the current qualification onto each participating role of an exercised cell, both designs, never onto an unrun cell or a diagnostic. Requiring a fresh try would repeat three builds and still could not recreate a first prompt.

11. **A-27 (CX11).** Gate B eligibility separately from each direction's paired refusal. For every participating device require at least two distinct ordinary, peer-confirmed one-dial presentations with different one-use pins and no reuse across the run, plus §9.3's completed interruption diagnostic. Deduplicate repeated exports first. Match the diagnostic by its own issued ID, actor, witness, run, enrolled identities, roster, installations and qualified builds. Require healthy paired sessions before and after, different processes on the actor, confirmed force-quit at checkpoint, the exact abandoned key and certificate both found, removed and absent on independent re-query, no other outstanding trial material, and preservation of the original identity and pin. No normal cell, refusal, permission or reconnection credit flows from diagnostic sessions. Missing, ambiguous or partial evidence keeps positive qualification open. A confirmed cleanup, uniqueness or preservation defect is reported as A-27 not held and blocks eligibility for this try, never masked by another sweep. Neither condition creates a cell failure or cancels a genuine one.
    - Both endpoints must save a closing observation for the healthy baseline before preparation, without Stop. Match by diagnostic, round, endpoints, roles and authenticated code. Require each endpoint’s saved gap, restored opening and separately closed successor in item 14. An owner acknowledgment can authorize local preparation only. It cannot replace either endpoint’s record. A missing or contradictory observation disallows positive credit, without erasing a confirmed adverse finding.

12. **E-1 (CX10).** §12.5's qualification table applies in the app and again in the harness. Bind typed inputs, setup, observations, actions and outcomes to one execution per subcase. Capture before the first asynchronous call. An observation covering several subcases must identify exactly those executions. Never combine the setup of one run of a subcase with the outcome of another.
    - Classify a product violation only with an issued execution and accepted product, matching historical qualification, origin, input and operation, and measured evidence establishing a specific breached invariant. Examples include a prohibited dial, an HTTP write after a contradicted destination check, or a reproducible required capability failure with valid controls. A listener report needs execution attribution. Require valid premises for that failure. An independently established forbidden write remains adverse even if an unrelated setup fact is missing. A status string, timeout, outage, inconclusive evidence, ordinary refusal or incorrect setup alone cannot establish one.
    - Collect those violations as a set across issuances and installations. Show latest attempt and effective platform verdict separately (§12.5). No attempt, reinstall or new try constitutes remediation.
    - Derive required observations independently of reported rows. Measure only current work for coverage. A persistent violation and a complete negative assessment are separate facts (§12.5).

13. **Installation order (CX20).** Extend the locked attempt journal. On the first ready preflight of each accepted build issue exactly one installation qualification with a random, non-reused token and increasing run-local sequence per device, recording run, commit, action and fingerprint. Return the actual state, including pending, on repeated preflight and in local report. On mobile disclose the token for self-check only after a matching installed read. On Mac disclose it at ready. Report retrieves the same usable token. Further preflights never rotate it. The app stores the entered token with the run, build and local random installation marker before the E-2 self-check. Validate the echoed binding against the issuance. Identical repeats deduplicate, another check with the same binding is additional history. Multiple markers for one token or competing bindings are a visible conflict, never resolved by arrival time. Dispute only the affected issuance and its dependent work. Reconcile by recording the conflicting bindings, verifying the actual current product and enrollment continuity, then completing E-2 under a fresh explicit issuance. Do not revive a disputed token. Broken ordering in the issuance journal itself requires diagnostics and a new try. Preserve independently verifiable adverse events.
    - Highest issued sequence wins even while pending. Recompute from the whole journal and event set. Capture issuance and marker on each operation. Bind every dependent issuance to the then-qualified installations of all participants. Starting replacement immediately suspends prior positive dependencies, including device permissions, cells in either role, probe, reconnections, actor or witness diagnostics and FETCH on that device. Old results cannot rebind. Requalify E-2 on the same accepted product, then use fresh dependent issuances. Keep other devices’ independent work, product attribution and accepted smoke actions. Smoke credit waits for E-2 again. Qualification history remains available for adverse attribution.
    - Validate journal integrity and select the maximum issued sequence **before** considering its evidence. No fallback on dispute, missing data or pending replacement. Apply §12.1 once to all consumers. Keep installation observations and self-checks within the exact issuance. Before any subsequent install-capable mobile test intent after a token was disclosed or installation evidence recorded, retire that binding and issue a fresh pending one atomically with the intent. A first smoke action can use the initial undisclosed issuance. Repeated ingestion, an ordinary launch and a read-only retry do not rotate it. Explicit install uses its reserved replacement. Preserve current installed facts during late ingestion of an older action. Suspected intervening replacement requires reconciliation.
    - Ordinary relaunch and repeat check retain the binding. A known reinstall, restore, marker loss, stale token or ambiguous continuity requires a new `install` issuance even if restored bytes look identical. An old file imported as history alone does not imply an installation change. Require explicit replacement before planned changes and immediately upon discovery otherwise. Do not release a current set during a change. No ordering from UUIDs, device clocks or import order. An undisclosed exact restore is undetectable.
    - Before any create fallback, recover pending work. Where enrollment existed, compare retained local identity, roster and enrolled card with the predecessor via read-only lookup and local evidence. Never send private keys. Restore existing public roster data only with demonstrated continuity. Missing continuity requires diagnostics and a fresh try, confirmed deletion or replacement remains adverse. Preserve historical observations of prompts. Record only new facts under the fresh scope. Never reset to claim a prompt.

14. **Physical condition (CX31).** Keep catalogue validation independent. At Start or Repeat freeze the printed pair, condition, both installation bindings through issuance, nonce, design, mode, faulting direction or actor, and one shared round number agreed on both screens. A fresh round increments the number under that nonce. Each side displays the next number before Start. Store the before and after responses with the same immutable local origin, using the actor and witness diagnostic ID instead of a cell nonce for cleanup. Persist it across interruption. Reject collisions or ambiguous round reuse. Each endpoint records its own actual choice (shared Wi-Fi with Internet, router Internet disconnected, no AP, other or unknown), interval and transitions under that round’s origin. Use local event order only. Require both opening and closing observations for the exercised interval. Embed these in the existing Start and completion controls, including Stop or Arm, Close round for probes and Close baseline and Finish exercise for cleanup, without repeating a question for each connection. No preselected success. Retain uncertainty during suspension. A generic path change alone neither proves nor disproves the condition.
    - Join both confirmations for healthy traffic, opposite openers, each refusal and header direction, probe rounds and paired cleanup controls. Bind to actual sessions, one-use trial or attempt evidence where available. An unauthenticated failure without a shared session needs the exact jointly matched round and direction. A round number alone never corroborates a refusal. For reconnection qualify the baseline and successor separately. For reconnection log only the named kill or Wi-Fi interruption. Cleanup uses the separate saved interruption in item 11. Resume confirms the original condition at both ends. An unintended change, wrong return network, conflicting or missing observation leaves the affected positive evidence open. Require fresh affected rounds. A confirmed independently attributable security failure survives. Never project a physical-condition success from a label or from a failure.

## 5. Gate and order

1. **Technical plan approval satisfied under §17.12. Development remains paused.** Obtain separate owner authorization to resume before step 2. A check, verification or report request cannot grant it. Attempt 3 and each §1.13 decision require separate authorization.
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
- **Every committed version is checked before its commit,** and C4 compares each with what was checked. Each authored version is saved, write-once, as `x1/versions/step-<n>/v<j>/<path>`, and a corrected one as the next `v<j>`. Each CR attempt names the version it uses for every step, with its SHA-256, in a new manifest. CR builds from those bytes, and each commit copies them into place, checks their SHA-256 and stages exactly them (L7; changed, U9). Each phase, including C0, CH, C1, CR, C2, each C3 check and C4, writes its own write-once manifest of the exact bytes it checked, and C4 accepts a commit only for bytes that the phase which checked them lists (V7). CR's passing attempt and C4 name the passing C1 attempt and its manifest's SHA-256 (RV8).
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
| 6a | `Apps/Proof/Results/ProofReconnectExercise.swift` | add |
| 6b | `Apps/Proof/Results/ProofPermissionExercise.swift` | add |
| 6c | `Apps/Proof/Results/ProofTrialRecovery.swift` | add |
| 6d | `Apps/Proof/Results/ProofRoundCondition.swift` | add |
| 7 | `Apps/Proof/Results/ProofEvidenceItem.swift` | add |
| 8 | `Apps/Proof/Results/ProofCellEvaluation.swift` | add |
| 9 | `Apps/Proof/Results/ProofFetchEvaluation.swift` | add |
| 9a | `Apps/Proof/Fetch/ProbeCase.swift` | change |
| 9b | `Apps/Proof/Fetch/ProbeRequestInterface.swift` | change |
| 9c | `Apps/Proof/Fetch/ProbeAddressResolver.swift` | change |
| 9d | `Apps/Proof/Fetch/ProbeNAT64Discovery.swift` | change |
| 9e | `Apps/Proof/Fetch/ProbeDialer.swift` | change |
| 9f | `Apps/Proof/Fetch/ProbeHTTP1Exchange.swift` | change |
| 9g | `Apps/Proof/Fetch/ProbeFetchTrace.swift` | change |
| 9h | `Apps/Proof/Fetch/ProbeFetchRunner.swift` | change |
| 9i | `Apps/Proof/Fetch/ProbePlatformFacts.swift` | change |
| 10 | `Apps/Proof/Results/ProofObservationRecorder.swift` | add |
| 10a | `Apps/Proof/Nearby/ProofReadyPath.swift` | add |
| 11 | `Apps/Proof/Results/ProofEvidenceEntry.swift` | change |
| 11a | `Apps/Proof/Certificate/SecureEnclaveTLSKey.swift` | change |
| 11b | `Apps/Proof/Certificate/ProofIdentityProvisioner.swift` | change |
| 11c | `Apps/Proof/Results/ProofResultStore.swift` | change |
| 12 | `Apps/Proof/Results/ProofResultRecord.swift` | change |
| 12a | `Apps/Proof/Nearby/ProofSessionReport.swift` | change |
| 12b | `Apps/Proof/Nearby/ProofSessionRefusal.swift` | change |
| 12c | `Apps/Proof/Nearby/ProofSessionAuthentication.swift` | change |
| 12d | `Apps/Proof/Keys/ProofDeviceKeys.swift` | change |
| 12e | `Apps/Proof/Nearby/ProofTimedExchange.swift` | change |
| 12f | — | rejection inference withdrawn (V1) |
| 12f1 | `Apps/Proof/DesignA/DesignAParameters.swift` | change |
| 12f2 | `Apps/Proof/Nearby/ProofTLSSessionFacts.swift` | change |
| 12g | `Apps/Proof/DesignB/DesignBParameters.swift` | change |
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
| 18a | `Apps/Proof/Fetch/FetchProbeView.swift` | change |
| 18b | `Apps/Proof/Roster/RosterView.swift` | change |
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
| 35a | `Harness/Sources/LisaVerifyKit/X1RunLock.swift` | add |
| 35b | `Harness/Sources/LisaVerifyKit/X1InstallationQualification.swift` | add |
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
| 45a | `Harness/Sources/LisaVerifyKit/VerifyDiagnosticsImport.swift` | change |
| 46 | `Harness/Sources/lisa-verify/AssumptionCommand.swift` | add |
| 46a | `Harness/Sources/lisa-verify/ImportDiagnosticsCommand.swift` | change |
| 46b | `Harness/Sources/lisa-verify/ObserveCommand.swift` | change |
| 47 | `Harness/Sources/LisaVerifyKit/X1RunSetup.swift` | add |
| 48 | `Harness/Sources/lisa-verify/HarnessInfo.swift` | change |
| 48a | `Harness/Sources/lisa-verify/CleanupCommand.swift` | change |
| 48b | `Harness/Sources/lisa-verify/FixtureActionCommand.swift` | change |
| 48c | `Harness/Sources/lisa-verify/AuthorizeRetryCommand.swift` | change |
| 48d | `Harness/Sources/lisa-verify/ResumeCommand.swift` | change |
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
| 58a | `Harness/Sources/LisaVerifyKit/X1Closeout.swift` | add |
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
- `E2ModuleSmokeCheck.swift` and `ApplePreflight.refusals`.

**One deliberate duplication:** the fingerprint, in steps 4 and 33. C1.3’s F4 executes both exact files in one scratch target, without changing the shipped dependency graph.

**Commit order.** Use numerical phase order (step 73 follows 72). Expand grouped operations left to right and apply the two moves below. Order 5a–5h as 5a, 5b, 5c, 5e, 5f, 5g, 5d, 5h. Move 35, 35a, 35b, 36, 41, 47, 48 and 48a–48d together immediately after 27. Keep 11a before 11b, 12f1–12f2 before 12h, 45a before 46a, 53a immediately before 53 and 58a before 59. Step 12f has no commit. Each listed version is one file-level operation. §8 CR and C4 expand this same list, checking both the ordered paths and version hashes.

The table gives 131 proposed single-file commits across 123 paths, including 118 in B. The other operations are step 1, six D documents and six E records. Count 25 as a removal and 2, 62 and 69 as checks only. Exclude approval of this plan.

## 7. Steps

### A. Record attempt 2, and keep HEAD's binary

1. `record: docs/VERIFICATION-SCENARIOS.md`: **M1-8c X1 attempt 2**, §2 row by row, the causes with their confidence, the keychain-group observation, and what wasn't returned. C0 checks this exact version before its commit.
2. **CH:** with the tree clean at HEAD, run `swift build --scratch-path .build/r2-run`, then copy `.build/r2-run/out/Products/Debug-linux-x86_64/lisa-verify` into `.tmp/r2/<run>/x1/head-binary/`, with its SHA-256.

### B. Code: every file edited, then C1 and CR, then one commit per file in this order

CR (§8) builds every intermediate tree of this order before the first commit.

**Every commit compiles (new, J1).** A changed declaration keeps its existing callers compiling: new fields and parameters get defaults, and a replaced API stays beside its replacement until its last caller has moved, then goes in a commit of its own (steps 16a–16e). If CR fails at a step, the order or the compatibility is corrected, and CR runs again from the start.

**Each version is kept (L7; changed, U9).** Every version a step commits is saved, write-once, as `x1/versions/step-<n>/v<j>/<path>` the moment it is authored. A corrected version is saved as the next `v<j>`, and nothing saved is ever edited. A file changed by two steps has a saved version for each: steps 13–15 and 12c hold both the old and the new functions, and steps 16a–16d don't hold the old ones; 12b and 16e likewise. The working tree ends with the later version. Each CR attempt `k` writes a new manifest, `x1/versions/manifest-<k>.tsv`, naming the version every step uses, with its SHA-256; the commits use the manifest of the CR attempt that passed. Each commit copies its step's version into the working tree, checks its SHA-256, and stages exactly that file.

**Manifests per phase (V7; changed, RV8).** Every phase that checks files writes, once and never again, a manifest of the exact bytes it checked, with each file's SHA-256 and the checks it ran on them:
- **C1's,** one per attempt, of the final versions: `x1/manifests/C1-<a>.tsv`, with that manifest's own SHA-256 in `C1-<a>.sha256`;
- **CR's** of each step's version: `x1/versions/manifest-<k>.tsv`;
- **C2’s** of the documents and **C3’s** of each record version.
- C0 for step 1, CH for the historical binary and C4 for its observed versions and checks. CH and C4 produce no implementation commits.

A rerun writes the next number. C4 accepts a commit only for bytes that the phase which checked them lists. The final version of a file C1 checks also needs the passing C1 attempt's manifest to list it, and CR's passing attempt and C4 name that attempt and its manifest's SHA-256 (changed, CX8). If a CR correction changes a final version, the whole of C1 runs again, as a new attempt on the new bytes, before any commit (CR item 6).

**Shared checks before their callers (new, U9).** A step that adds a check or helper is committed before the first step that calls it. Steps 35, 35a, 35b, 36, 41, 47, 48 and 48a–48d are therefore committed right after step 27, ahead of steps 30, 32, 39, 42, 44 and 46, which call them; their text stays in place below. Two later integrations are concrete steps: step 60's catalogue fills the pairing that step 29 checks (until then `pair-session` refuses X1 cells for want of one), and step 52 registers every new command at once.

**The app and the project**

3. `add: Apps/Proof/App/ProofAccessibilityID.swift`: the identifiers `runContextHeader`, `runIDField`, `harnessNonceField` and `buildIdentityText`.
4. `add: Apps/Proof/Results/ProofBundleFingerprint.swift`: D-78 item 2. It is portable.
5. `add: Apps/Proof/Results/ProofBuildIdentity.swift`: the identity file and the fingerprint, each read once.
    - Include a typed launched-product observation for E-2. Read actual bundled values separately and a canonical path on Mac. Supply defaulted storage in step 12 and record via step 16. Do not depend on a later type in this commit.

**Steps 5a–5h,** committed after step 5 and before step 6, in the order 5a, 5b, 5c, 5e, 5f, 5g, 5d, 5h, so that each comes after what it uses (changed, V7):
- **5a.** `change: Apps/Proof/Results/ProofCellCheck.swift` (H1; changed, J1): a new case `unenrolledOperationKeyRefused` (`unenrolled-operation-key-refused`), in `required(for:)` for each design. `unenrolledRefused` keeps its name and its raw value `unenrolled-identity-refused`, now for the unenrolled identity only, so `ProofFaultInjection.swift` still compiles. A second new case, `oversizeHeaderRefused` (`oversize-header-refused`), is required for each design too (L2).
- **5b.** `change: Apps/Proof/Nearby/ProofFaultInjection.swift` (H1): `check` maps `unenrolledOperationKey` to `unenrolledOperationKeyRefused`; `unenrolledIdentity` keeps `unenrolledRefused`; and `oversizeFrameHeader` maps to `oversizeHeaderRefused` instead of `framesWithinBudget` (L2). It still has no imports.
- **5c.** `add: Apps/Proof/Nearby/ProofEchoOutcome.swift` (new, J5): a portable function, with no imports, that classifies a receiver's echo by its frame count and `endedBy`, given the role-conflict code: PASS, FAIL or interrupted (D-79 item 3).
- **5d.** `add: Apps/Proof/Nearby/ProofRefusalEvidence.swift` (L2, U1–U3; changed, V2): a portable function, with no imports, that decides a refusal check from a report's facts. Those are: the kind of entry (injected fault or observed refusal); the fault its connection carried; whether that connection authenticated or completed TLS; its verdict outcome and ending (step 5g, committed before it); and the corroboration keys. It returns PASS, FAIL, nothing decided, or awaiting the peer's corroboration, by D-79 item 3's rules.
- **5e.** `add: Apps/Proof/Nearby/ProofSessionIdentity.swift` (new, U2): a portable `Sendable` protocol for what the session layer needs of this device, its device ID and operation signer, so that `ProofSessionAuthentication` runs on Linux with a software signer.
- **5f.** `add: Apps/Proof/Nearby/ProofConnectionFault.swift` (new, U1): a portable function giving the fault a connection carries, from the configured fault and whether this device dialed the connection (D-79 item 3).
- **5g.** `add: Apps/Proof/Nearby/ProofSessionEnding.swift` (U2; changed, V2, V7): a portable mapping from how a session ended to the report's fields. It names D-79 item 3's five verdict outcomes, the timed exchange's endings, and the transport's failure, as `tls` with its raw status or `transport`. It reads a session-layer refusal by its code text, so it needs nothing from step 12b. The runner and the controller use it (steps 12h, 12i).
- **5h.** `add: Apps/Proof/Nearby/ProofFrameReader.swift` (new, U2): the header-first receive, over a closure that reads exactly `n` bytes. It parses the header with `NearbyFrameHeader.parse`, refusing an oversize or unknown header before reading any payload, then reads exactly the payload the header announced. `NWConnectionFrameChannel` uses it (step 12j), and so does C1.3's in-memory channel, so the refusal before allocation is the same code on both.

6. `add: Apps/Proof/Results/ProofEvidenceOrigin.swift`: D-79 item 1's origin, including the configuration snapshot and the attempt. Use primitive identifiers here for the installation and round. No forward references to 6a–6d. It is portable.

**6a–6c.** Add the three Foundation-only reducers in §6, consuming typed events and emitting state and required effects. `ProofReconnectExercise` handles D-79.9's baseline, arm, interruption, resume and one-time terminal states. `ProofPermissionExercise` joins owner and callback evidence and gates starts and retries (item 10). `ProofTrialRecovery` models item 11's journal, owned-item selection, cleanup and re-query, with separate key and certificate operations behind a protocol. They depend only on step 6 and existing portable types. No Apple framework in these reducers.
- For cleanup, require successful local persistence of baseline closure and the actor’s acknowledgment of the witness display before preparation. Retain waiting, armed, recovered and closed states across interruption. No disposal through a close-observation control.
- **6d.** Add `ProofRoundCondition`, portable round identity, per-endpoint observation state, typed transitions and interval validation per D-79.14. Persist and join observations independently of catalogue labels. Carry the step 6 references forward. Step 7 exposes the typed observation and step 12 stores it in the wire evidence envelope.
7. `add: Apps/Proof/Results/ProofEvidenceItem.swift`: the portable protocol the evaluators read.
8. `add: Apps/Proof/Results/ProofCellEvaluation.swift`: `nearbyRecord`'s decisive part, as portable code (changed, H1).
    - **Eligibility:** apply D-79 items 3–4 and 9–11 and the local parts of 13–14 to cell entries, injected and observed refusals and device checks separately. Keep explicit reasons for every exclusion. Retain inconclusive and corroboration reasons through wire conversion. Real A cells use only forward-secret policy. Require positive TLS version and suite evidence on each credited authenticated session and the prescribed version for the design. Missing facts cannot vacuously satisfy an all-sessions check. Rejoin and full-budget observations stay informational, as in `ProofCellCheck`.
    - **Precedence per check:** any eligible FAIL decides, otherwise any eligible PASS, otherwise open. Interrupted entries are listed and never decide. `matching.last?.status` is gone.
    - **`decidedBy`:** each check names the entry that decided it.
    - **Local evidence only:** mark checks needing a peer as awaiting, including both reconnections. Hand their component facts to §12.4.
    - Expose the local observation checklist from the frozen origin and qualifying component facts. An absent remote observation is never synthesized here.
9. `add: Apps/Proof/Results/ProofFetchEvaluation.swift`: the same for E-1, per subcase within the current attempt and platform, including the owner observation as an entry matched by origin.
    - Derive local missing measurements separately from status under §12.5. Accept primitive case and subcase keys so the types introduced in 9a or later are unnecessary here. Drive the checklist from fixed case definitions, never from entries seen.

**9a–9i.** Change the Fetch files in §6 in order. Keep current initializers and call signatures usable by later callers via optional additions or defaults. Step 9 defines the portable fact types and the decision to continue, refuse or leave open. Use that decision at the network boundary and in Finish. Do not declare a second `ProbePathKind`.
- **9a–9b** name each required subcase shape, observation and environment in `ProbeCase` and validate initial path and index in `ProbeRequestInterface`. Supply bounded path observation through completion, cancelling on relevant changes.
- **9c–9d** retain requested and returned interface indices, typed negative/error results, callback times and TTLs. Never treat an empty list as affirmative evidence. Track expiry from receipt of each answer.
- **9e–9f** separate failure, timeout, ready mismatch, unavailable facts and permitted connection. Verify address bytes, port, URL host TLS, and actual interface before sending. Require the selected index on the connection path with a positive usage indication and no ambiguous same-type candidate. First available alone cannot prove use. Recheck the deadline, path and policy immediately at write, record whether writing began, bound waits, and cancel on contradiction. Keep redirect Location transient, omitted from Codable evidence.
- **9g–9h** carry typed hop, refusal, write and redirect facts to §12.5. Stop on a policy refusal even when a second address is available. Never infer policy from a string or let a rejected ready dial become an ordinary connection error. Keep the three-redirect bound. Record safe categories for errors.
- **9i** report measured platform controls independently, preserving unavailable fields, using the same safe connection gate. Keep the SDK comparison distinct from runtime symbol presence.
10. `add: Apps/Proof/Results/ProofObservationRecorder.swift` (new): the portable recorder.
    - `beginConnection` freezes D-79.1’s context and expected peer on a new token before starting the connection. Synchronously claim and record the first `.ready` for every token, on both roles. A successful claim transfers exclusive completion responsibility to 10a. Pre-ready termination records one terminal event. Reject duplicate claims and wrong-token results.
    - **`begin(origin:, configuration:)`** returns a token.
    - **`deliver(token, make:)`** calls `make` with the token's origin and configuration snapshot, never the live ones. It writes each entry through `sink(token.origin.runID)`.
    - **Portable production binding (CX40).** Put the state transition for B verification observations here, with portable values and no later dependencies. Create a generation with immutable listener origin, local trial round, mode, role and installation. Serialize generation creation, raw arrivals, admitted local token, handshake start, trust observation (readable leaf or unavailable, decision), connection end, cancellation and replacement. Derive binding here before `onIdentityRefused`. Never accept a framework-supplied connection ID on a trust callback.
    - Admit one inbound handshake for a trial listener’s lifetime. Record every competing arrival even if refused. Only a rejection of a readable unrostered leaf during that generation’s sole active handshake on the no-fault trial listener is provisionally bound to its local token. Retain acceptance, conflicting leaf, competition or uncertain ordering as disqualifying context. No handshake, unrelated healthy traffic, missing leaf or late delivery supplies no positive binding. Distinguish duplicate event IDs from repeated consistent callbacks on the same handshake. Preserve counts without multiplying credit. Terminal, retired or cancelled generations cannot transfer callbacks. Record late events using their original context. Keep stale evidence separate from current assessment.
    - At trial end serialize retirement and reference the ordered generation events through retirement in Finish. Only a complete history can corroborate. Keep later callbacks marked stale with their captured origin. Step 53 re-evaluates generation history on every import. A competitor or conflicting callback observed in the active interval can defeat an earlier provisional match even when imported last. A bound independent adverse readiness and leaf observation still decides. Only the harness can compare the remote trial pin. No extra TLS round trip.
    - **The sink** is a closure: in the app, `ProofResultStore(runID:)`; in C1.3's test, a file sink with the same layout.

- **10a.** Add `ProofReadyPath`, a portable production coordinator over that recorder. Accept token-bound effects (including an already bound channel with a bounded receive), portable values or generic parameters for later types. Depend on no later report fields or Apple types. C1.3 calls this actual entry point.
  1. Claim readiness synchronously through step 10 before any throwing read, then run one owned continuation with the original context even if the UI switches. Record available negotiated facts and B leaf separately before extracting the remaining TLS facts. Never persist exporter bytes.
  2. On success hand the single channel and already extracted facts to the normal session path. Feed its first inbound frame to the shared observer below. On extraction failure **before** handoff, only an A dial actually carrying the unenrolled identity gets one bounded first-frame read on that channel, including on the diagnostic probe. No retry after a normal handoff or failed session. A failed extraction sends nothing, never starts authentication, and retains its original cause.
  3. Accept only a decoded canonical `NearbyHello` in a valid first hello frame from the intended roster peer for this connection. Match the captured peer, never the disposable local identity, and retain the observation before later authentication or roster rejection. Record `peerFrameAt` only for this observation. A different peer, unexpected frame, malformed data, timeout, close, wrong token or unknown expected peer cannot qualify. The diagnostic stays descriptive.
  4. A single terminal path records the outcome and closes once. Transfer later connection callbacks to this owner. Bound timeout or cancellation unblocks the reader, records the reason and cannot discard a qualifying observation already received. Make close idempotent, with no separate defer or controller close racing the fallback. Retain the token until final delivery.
  5. Separate unblocking I/O from final delivery. After handoff a timeout, Stop, transport failure or deduplication loser can request immediate cancellation. Serialize those events with completed reads, preserve observed headers, frames, latches and refusal outcomes, and let the owned continuation finish once. Never wait for another peer byte after detecting an oversize header. Do not publish an independent controller terminal or turn an interrupted exchange into a completed short one. Route physical cancellation through the same one-shot channel close, even if an I/O timeout wins first.
11. `change: Apps/Proof/Results/ProofEvidenceEntry.swift`: an optional `origin`, defaulting to `nil` so the existing initializers compile, and conformance to `ProofEvidenceItem`.
    - Carry the component facts, identity references and typed causes defined through step 10 with backwards-compatible defaults. Key immutable events separately from connections.

**Steps 11a and 11b,** committed after step 11 and before step 12: the trial-key helper before the provisioner, and both before their callers, steps 12i and 16 (new, RV3, RV8). Both change existing files, so `Apps/Proof` gains no file:
- **11a.** `change: Apps/Proof/Certificate/SecureEnclaveTLSKey.swift`: the trial-key helper.
  - `createTrialKey()` (taking the pre-journaled ID) makes a new permanent Secure Enclave key under a fresh tag, `org.example.lisa.proof.tls-key.trial.<UUID>`, and returns it with its tag.
  - `deleteTrialKey(tag:)` deletes exactly that key, by its exact tag, and refuses any tag outside the trial prefix.
  - `trialTags()` lists the trial keys left behind, such as those of an interrupted cleanup.
  - The `.enrolled` slot's tag lies outside the trial prefix, so no trial query can match it (A-27).
- **11b.** `change: Apps/Proof/Certificate/ProofIdentityProvisioner.swift`:
  - `provisionTrial()` (taking the same ID) creates a trial key (step 11a), a new certificate over it, adds the certificate under a label naming the trial's tag, and pairs a new `SecIdentity` by that tag. It returns the identity, its one-use SPKI pin and the trial's tag, and records each step as `provision` does.
  - `removeTrial(_:)` deletes that trial's certificate and key, by exact label and tag.
  - Neither touches the enrolled slot's tag or label, and `provision` is unchanged.
  - Add a read-only enrolled lookup using `find` and `copyIdentity`, verifying the actual private key's public part and actual leaf against one another, the original certificate and card. No `loadOrCreate` or provisioning on this path. Independently enumerate trial certificates and keys, including orphans. Require exact journal ownership, proof access scope, class, tag or label and matching recorded key/certificate identity where available. Reject duplicates or uncertain ownership. Never delete by prefix, an identity query, or an unverified label. Confirm absence separately after deletion. A lookup error differs from item-not-found.
- **11c.** Change `ProofResultStore` to persist protected local recovery state outside the two export files atomically, indexed across launches before any run is selected. Have step 16 supply the journal operations before any provisioner call, including callbacks for intermediate creation steps defined in 11b. Reserve exact unique tag and label before creation, persist key and certificate comparisons as produced, and commit checkpoints before exposing them. Keep ordinary and diagnostic ownership separate. Serialize and flush append-only records with stable event IDs. A torn line, failed write or unreadable file must be visible and bar positive credit, never silently skipped by `compactMap`. Retain original bytes for diagnosis.

12. `change: Apps/Proof/Results/ProofResultRecord.swift`: every new field is an optional `var` with a default, so the memberwise initializers that steps 13–15 still call compile (J1).
    - **The record:** `buildAction`, `productFingerprint`, `ignoredEvidenceEntries` and `attempt`.
    - Include launched metadata, installation scope and comparison inputs for §12.1. Treat runtime reading errors as unavailable. Mirror through step 26 with optional backward-compatible fields.
    - **`Check`:** `decidedBy` and `ignored` (D-78 item 10).
    - **`pairSession`:** `deviceID`, `peerDeviceIDs` and `timedSessionCode`.
    - Bind each Finish to its exact local evidence IDs, including origin and snapshot references, and carry the installation token and marker for E-2. Add corresponding defaulted harness fields in step 26. Capture a distinct event ID per fragment, including latch, frame and terminal report.
    - Preserve immutable endpoint, round and transition facts independently of a Finish. Bind the installation token and marker to every local measurement, including the witness. Never serialize credentials or secret material.

**Steps 12a–12k,** committed after step 12 and before step 13, in this order (L2; extended, U1–U3, V1–V3):
- **12a.** `change: Apps/Proof/Nearby/ProofSessionReport.swift`: optional fields, defaulting to `nil`:
  - `connectionID` (the controller's local `UUID`), `networkRole` and `appliedFault`, captured before the connection starts (D-79 item 1; changed, RV3);
  - `attemptCode`, `verdictOutcome` (D-79 item 3's five), `readyLatchedAt`, the first `.ready` of every connection (changed, CX2), which replaces revision 11's `tlsCompleted` (RV3), and `peerFrameAt`, the validated first peer hello per 10a;
  - `ending` (step 5g), `failureLayer` (`tls` or `transport`) and the raw `tlsStatus`;
  - `presentedIdentityDigest`, on a Design A dial under the unenrolled identity: the configured PSK identity's digest. On a Design B trial dial: `trialID` and the trial's one-use pin, which go into the device's evidence export and the Mac's run store, and never into a redacted return (RV3, RV7; changed, CX3);
  - `observedRefusal`: the kind of refusal this side observed with no fault of its own; the local connection ID it is bound to, or "ambiguous"; its key, the refused one-use pin or the session code; and the callback and candidate counts (RV3);
  - the timed exchange's endings: completed, refused the peer's oversize header, sent the header, or ended after sending.
- **12b.** `change: Apps/Proof/Nearby/ProofSessionRefusal.swift`: the cases `peerVerdictNegative` (`peer-verdict-negative`), `malformedVerdict` (`malformed-verdict`) and `receiveInterrupted` (`receive-interrupted`). `refusedByPeer` stays until step 16e.
- **12c.** `change: Apps/Proof/Nearby/ProofSessionAuthentication.swift`: a static portable `run(on:role:roster:exporter:identity:tlsPeer:appliedFault:)` with explicit roster beside the old one, which stays until step 16d. It takes the exporter's bytes instead of `ProofTLSSessionFacts`, and a `ProofSessionIdentity` instead of `ProofDeviceKeys`. It computes the attempt code before the verdicts, and retains it on refusals once computable. It throws `peerVerdictNegative` for `verdict [0]`, `malformedVerdict` for a verdict frame holding anything else, `unexpectedFrame` for another frame, and `receiveInterrupted` when the receive ends first; an exchange that authenticates reports `peer-verdict-positive` (V2).
  - Keep the legacy stored properties, initializer and instance method together for the old runner. The static path never constructs that instance. Use 10a’s channel observer before normal semantic checks. An early refusal before exchanging both hellos may have no attempt code. Preserve unavailable rather than synthesizing one.
  - The new method propagates invalid signatures as terminal errors. Remove the legacy direct `channel.close()` from that path. Delegate cancellation and final closure to 10a. The transitional runner keeps its old close responsibility only for the old entry.
- **12d.** `change: Apps/Proof/Keys/ProofDeviceKeys.swift`: conforms to `ProofSessionIdentity`.
- **12e.** `change: Apps/Proof/Nearby/ProofTimedExchange.swift` (U2, U3):
  - `echo` takes `sendOversizeHeader`, defaulting to `false`: a receiver carrying the fault answers the first echo request with the oversize header, then waits for the connection to end;
  - `drive` refuses an oversize header it receives before allocating, through the channel's header check, and returns its report, with `refusedOversizeHeaderBeforeAllocation`, instead of throwing. That report ends "refused the peer's oversize header", so it records no timing (D-79 item 3; changed, V3);
  - after sending the header itself, `drive` reports "ended after sending", never a refusal by the peer;
  - each report names its ending (completed, refused the peer's oversize header, sent the header, or ended after sending), which D-79 item 3's timing rule reads (V3).
  - Return immediately with the recorded reason on header refusal, role conflict or other echo failure. Remove direct closes from these paths. Until 12h the old runner still closes after receiving the report.
  - validate and count indexed echoes separately as D-79 item 3 specifies. Preserve actual post-header frame receipt on both sending paths.
- **12f.** Listener-side PSK rejection inference remains withdrawn (V1).
- **12f1.** `DesignAParameters` reports constructed and appended suite raw values per policy and endpoint through a defaulted observation hook. Keep the selection-hint callback diagnostic only.
- **12f2.** `ProofTLSSessionFacts` exposes negotiated suite and version independently of exporter creation, retaining its existing API. Record availability without writing exporter bytes.
- **12g.** `change: Apps/Proof/DesignB/DesignBParameters.swift`: the verify block reports every callback with the presented leaf’s SPKI pin when readable, otherwise explicit unavailability, its monotonic time, and whether it accepted (A-24; changed, RV3). It still accepts only a leaf whose key matches an active roster pin.
  - Keep the old call form via a defaulted observation closure. Capture a fresh listener context in that closure. Before completing the trust callback feed the raw observation to step 10 synchronously in observed order, independently of later UI delivery. Neither a nil roster lookup nor callback metadata proves a particular connection.
- **12h.** `change: Apps/Proof/Nearby/ProofSessionRunner.swift`:
  - Migrate the existing runner entry to use the static authentication path while keeping the signature the old controller needs through this commit. Provide a second entry consuming 10a’s token, captured fault, single channel and already extracted facts. Return every success, refusal, thrown error and deduplication outcome to 10a on the new path. No direct close or separate channel there.
  - Use the explicit roster and step 12d’s identity conformance. The transitional entry can delegate with its legacy configuration. After 12i all live callers must pass captured context.
  - it records `appliedFault`, the attempt code and the ending (step 5g);
  - it passes the oversize fault to `echo` as well as to `drive`;
  - receive from 10a the version, suite and in B the latched connection’s own leaf, all captured before any throwing exporter read. In a real A cell a measured negotiated non-forward-secret suite under the required policy fails even if the session aborts before authentication. Missing facts stay open. Never import diagnostic plain PSK as a cell failure.
  - Provide 10a’s normal-session effect, including its shared first-frame observer. Keep throwing extraction and fallback in 10a, outside this effect.
- **12i.** `change: Apps/Proof/Nearby/ProofNearbyController.swift` (L2, U1, U2; changed, RV3):
  - **before each connection starts,** it takes the connection's token from the recorder's `beginConnection` (step 10), holding the local ID, the network role and the applied fault (`ProofConnectionFault`), and passes it to the runner and into every report from that connection;
  - on `.ready`, enter 10a exactly once before any extraction. Bind the expected roster peer at dial creation from discovery or the rejoin candidate. Route normal and fallback observations to the same immutable token. Neither a live picker nor the most recent service map can supply that peer.
  - **its `.failed` path** (`:317-326`) defers to 10a after readiness and otherwise records the ending through step 5g, `tls` with its raw status or `transport`, for accepted and dialed connections alike, which the probe counts (D-79 item 8);
  - **a Design A dial** under the unenrolled identity records `presentedIdentityDigest`, its configured PSK identity's digest;
  - **Design B's one-dial trial (new, RV3).** Under `unenrolled-identity`, it presents a fresh trial identity from `ProofModel` (step 16), never the `.unenrolled` slot's.
    - It dials only when exactly one candidate service is visible, and dials it once. Zero or several candidates are recorded as "no single candidate", and nothing is dialed.
    - No tick, backoff or reconnection dials again until the trial ends.
    - Its report carries the trial's ID and one-use pin, for the device's evidence export (step 12a; changed, CX3);
  - **Listener attribution.** For each trial allocate fresh parameters and a generation captured in both listener admission and 12g closures. Capture and order raw lifecycle events at the callback boundary through one serialized step 10 recorder before asynchronous UI delivery. Record admission and start against the local token before starting the inbound connection. No lookup of the newest listener or UI. On `.ready`, failure, cancellation, replacement or completion end the handshake interval. Preserve any ambiguity if event order cannot be established. Deliver the reducer’s classification, local token if bound, pin availability, decision, generation and counts to the optional `onIdentityRefused` sink wired in 16. A has no such observation.
  - Scope the listener callback to a fresh listener generation for the one-dial trial, with one admitted inbound handshake for its lifetime. Count competing arrivals and keep callbacks on their originating generation, never rebinding a late callback to the current handshake. Disable reciprocal dialing in this mode.
  - Retire launch-time reconnect attribution. Provide a gated pause and resume for 6a, separate from ordinary Start, Stop and probe rounds. Use the same start gate on automatic and manual paths, including callbacks after cancellation (6b). Emit keyed deduplication events naming both authenticated sessions and the survivor. Track successful listener replacements and the same accepted connection's subsequent activity for S-1. Expose per-direction raw and provisional local probe counters and bounded Repeat round per §9.3.
  - Create one channel per token using the existing `init(connection:)`. Route Stop, cancelled or failed states and loser cancellation through the same token’s one-shot cancellation and completion handling. Deliver pre-ready failures via step 10. Keep 12i independent of later channel declarations.
- **12j.** `change: Apps/Proof/Nearby/NWConnectionFrameChannel.swift`: `receive()` uses `ProofFrameReader` (step 5h), keeping its idle timer.
  - Internally guard physical cancel once, including send and receive timers. Limit each timeout to its still-pending operation and resume each continuation once. A late timer cannot cancel a subsequent operation. Preserve the existing initializer and all bounded timeouts.
- **12k.** `add: Apps/Proof/Results/ProofSessionEvidence.swift` (new, V3, V7): the portable core of the session mapping. From a session report, its applied fault and the configuration snapshot, it produces evidence drafts: the check, its status, the observed text, the kind of entry (injected fault or observed refusal) and the corroboration key. It applies `ProofRefusalEvidence`, `ProofEchoOutcome` and D-79 item 3's timing rule, and comes after step 12a, whose report fields it reads. Step 13's mapping wraps each draft in a `ProofEvidenceEntry` with its origin, and C1.3 executes this file on Linux.

13. `change: Apps/Proof/Results/ProofEvidenceMapping.swift`: a new function beside each existing one, taking the origin and configuration snapshot it is given and reading no live context. The old functions stay until step 16a (J1).
    - **Session reports** go through `ProofSessionEvidence` (step 12k), the same code C1.3 executes. The echo (J5), the refusals (U1–U3, V2) and the timing rule (V3) are decided there; this file only wraps each draft with its origin.
    - **`onIdentityRefused`** transports the typed step 10 events, including generation origin and order even if no token can bind. Persist decisions, missing or conflicting leaf facts, competition, unbound, duplicate and stale classifications separately. Only a bound readable rejection emits a provisional `unenrolled-identity-refused` observation with the pin, connection and local `appliedFault`. Keep disqualifying context available to the paired fold (CX40).
    - **The latch** (`readyLatchedAt`) becomes an entry as soon as the recorder records it, before the session runs: an injected-fault entry on a faulted dial, an observed entry on any other connection (RV3; changed, CX2). `peerFrameAt` joins that connection's entry when 10a validates the hello. The oversize check comes from this device's own refusal, and a "sent" entry is recorded for the peer's corroboration (U3). `frames-within-1-mib-budget` keeps only the full 1 MiB frame.
    - Reconnection, permission, cleanup and FETCH observations carry the reducers' component evidence, never a PASS from a trigger, empty choice or empty platform report. Have 12h record the negotiated facts before its authentication guard. Evaluate any real-cell suite violation in 12k, even if no authentication report followed.
14. `change: Apps/Proof/Results/ProofCellAggregator.swift`: a new `nearbyRecord` taking the origin calls `ProofCellEvaluation`, and its record carries the new fields, including each check's `decidedBy` and `ignored`. The old `nearbyRecord`, with its `matching.last?.status` (`:24`), stays until step 16b.
15. `change: Apps/Proof/Results/ProofFetchCaseEvaluator.swift`: replace the outcome-only evaluation with step 9 and add a new `record` taking the origin that calls `ProofFetchEvaluation`. The old one, with its `matching.last?.status` (`:39`), stays until step 16c.
16. `change: Apps/Proof/App/ProofModel.swift`
    - Route recovery before the current eager key creation and any roster or identity fallback. Load read-only local continuity evidence where applicable. Persist installation binding, accepted self-check scope and active round journal through ordinary relaunch. Reserve the binding before measurement. A missing or mismatched binding disables dependent positive work. Reconcile with D-79.13 before admitting a replacement.
    - On E-2 collect step 5’s launched observation with the self-check. Keep the raw path local to the owner. Use no guessed version or path.
    - **Through the recorder:** `startNearby()`, `runFetch`, `runE2()`, `recordPromptObservation()` and the fetch owner-observation setter.
    - **The callbacks:** the controller's callbacks and the fetch's continuation use only their token.
    - **`ownerObservations`** becomes a display cache keyed by run, installation, build, case, attempt, subcase and execution. Finish reads entries, never the cache.
    - **The lock** while measuring.
    - **`runE2()`:** no silent return.
    - **The controller's `onIdentityRefused`** goes through the recorder, like every observation (U2).
    - **Design B's trials (new, RV3):**
      - **a fresh identity each time:** for each unenrolled-identity trial it provisions a fresh trial identity (step 11b), never reusing one, records the trial's ID and one-use pin in the device's evidence, and passes it to the controller (changed, CX3);
      - **cleanup:** end, Stop and cancellation remove just that ordinary trial. Launch and pre-trial recovery reconcile interrupted work via 6c, 11a–11c before any create fallback or new trial. Persist per-item facts before and after deletion. Resume interrupted sweeps idempotently, without inventing removal evidence across a crash. Diagnostic checkpoint stays paused until process exit or explicit abort.
      - **no reuse:** it keeps a local list of used pins, and refuses a trial whose fresh pin is already on it;
      - **the enrolled identity** is never provisioned, removed or swept by a trial. The `.unenrolled` slot is no longer used by the fault.
    - Implement the §9.3 controls, including isolated foreground permission observation without a cell, relaunch recovery before Start, actor and witness modes for A-27 and immutable saved contexts for Finish. One measurement at a time. Capture Fetch inputs and reserve the token synchronously at button press, before scheduling the Task. Disable edits to the roster and origins during measurement, including while armed. Keep owner observations and Stop usable. Clear sticky choices on each new observation. Reject a Finish for another context, drain or visibly flag pending evidence, and keep unreconciled events available for re-export.

**Steps 16a–16e,** committed after step 16 and before step 17, each once nothing calls what it removes (J1; extended, U2):
- **16a.** `change: Apps/Proof/Results/ProofEvidenceMapping.swift`: removes the functions that take a live context.
- **16b.** `change: Apps/Proof/Results/ProofCellAggregator.swift`: removes the old `nearbyRecord`.
- **16c.** `change: Apps/Proof/Results/ProofFetchCaseEvaluator.swift`: removes the old `record`.
- **16d.** `change: Apps/Proof/Nearby/ProofSessionAuthentication.swift`. Remove the entire legacy instance path including `keys: ProofDeviceKeys`, other obsolete storage, memberwise and explicit initializers, TLS-dependent helpers, methods and extensions. Keep the static API, portable outcome and session-code logic. No Apple-only declarations or hidden references in the final source.
- **16e.** `change: Apps/Proof/Nearby/ProofSessionRefusal.swift`: removes `refusedByPeer`, which nothing raises since step 16d.

17. `change: Apps/Proof/Results/ResultsView.swift`: "This build"; the identifiers; the E-2 button and its outcome; the locked fields while measuring.
    - Show and accept the E-2 token, binding, continuity and pending status, with a clear stop for an unexpected marker. Keep fresh token entry available before starting the self-check.
18. `change: Apps/Proof/Nearby/NearbyProofView.swift`: Design, Suites, Fault and Harness role are locked while running.
    - Steps 17–18 expose §9.3's prompt, denial, retry and recovery controls, raw and provisional local incoming/outgoing counters, Repeat round, fault and healthy completion by direction, actor, Arm, Confirm, Resume, Abort and Cleanup diagnostic. Remove the old trigger picker as a source of credit. Show the surviving session code and peer. Derive harness role from Results and lock all configuration during a round. Once a healthy baseline terminates, explicitly enable trigger and actor selection for the next exercise without changing that baseline or unlocking its origin. Permit selection of the shared timing session before Finish. Keep counters and terminal results visible after Stop. Stop between configurations while keeping the cell context until Finish or explicit abandonment.
    - Show a durable matching round number, mode, direction and actual condition controls per §9.3. Keep closing observations usable even after Stop or recovery. Missing facts can be explicitly marked unknown.
    - Wire Close round, saved per-round direction summaries, Repeat after comparison, and Finish short to 6d and step 16. Wire Close baseline on both cleanup screens, actor acknowledgment and Prepare interruption, witness Wait, gap and restored opening on Resume, and successor closure on Finish exercise. Preserve incomplete exit and evidence export on every branch. Do not require a peer connection to close local observations.
- **18a.** `FetchProbeView` implements §9.3's setup and per-execution observations, including the separate SDK comparison, permits Finish for an explicitly incomplete case as well as a completed one and displays qualification and causes.
    - Show the current attempt’s missing observation keys and blocked work independently of any failure. Use §12.5’s fixed local inventory, including the informational SDK observation, through step 9 and the step 15 wrapper.
- **18b.** `RosterView` disables mutations under step 16's lock, including re-provisioning during recovery.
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

26. `change: Harness/Sources/LisaVerifyKit/VerifyResultRecord.swift`: the fields of step 12, with defaults. Include historical qualification and condition events. Decode missing required current fields as unavailable, never success.
27. `change: Harness/Sources/LisaVerifyKit/VerifyRun.swift`: the `x1` block. Steps 35, 35a, 35b, 36, 41, 47, 48 and 48a–48d follow it in the commit order (U9).
28. `add: Harness/Sources/LisaVerifyKit/X1LaunchTarget.swift`: the one mapping, printed by `preflight`, `pair-session` and `x1-cli`.

**Step 28a,** committed after step 28 and before step 29:
- **28a.** `change: Harness/Sources/LisaVerifyKit/VerifyCase.swift` (new, L1): an optional `pairing` (the devices, in order, and the condition), as an `init` parameter defaulting to `nil`, and `diagnosticProbe`, defaulting to `false` (RV1). Step 60's catalogue fills `pairing` for every nearby cell and probe case, and sets `diagnosticProbe` on the probe cases only, whose records are never credited to a cell and stay out of coverage and the cell rows (D-79 items 5, 8).

29. `change: Harness/Sources/LisaVerifyKit/VerifyPairSession.swift`: `design`, as an `init` parameter defaulting to `nil`, so `PairSessionCommand` compiles until step 30 (J1); and the case's `pairing` (L1). When the case has one, the devices and condition must equal it, order included; otherwise the session is refused, naming the cell's pair and condition ("OV-NEAR-MI-01 is mac,iphone under shared-wifi"), and nothing is issued.
    - Add defaulted endpoint qualification references. Compare explicit devices and condition to the catalogue in one issuance guard before append. Keep an independent check when crediting imported data.
30. `change: Harness/Sources/lisa-verify/PairSessionCommand.swift`
    - **`--design A|B`** is required for an X1 case.
    - **`--run`** is required for an X1 case, and the run must have an `x1` block. Without them the command refuses, with "X1 needs `--run <run-id>` from the start script (§9.1)", and creates nothing.
    - **The pair and condition (new, L1)** use parser options optional at parse time. Require both for other paired cases as today. For X1 fill absent values from the catalogue's case. For an X1 cell, `--devices` and `--condition` may be left out; if given, they must equal the cell's. The printed roles follow the catalogue's order, the first device sending.
    - **The probe cases (V1; changed, RV1):** `OV-NEAR-PROBE-A-01`, `-02` and `-03` take `--design A` only, take their pair and condition from the catalogue (`mac,iphone`, `shared-wifi`), and print the fault and suite policy each device must carry (D-79 item 8). Each `pair-session` issues that case its own nonce.
    - Require current qualified endpoints from 35b before issuance. Keep step 29’s specific diagnostic. Factor argument conversion and kit dispatch so tests can use parsed commands and synthetic kit inputs without enabling a CLI seam.
    - **Other paired cases** behave as today.
31. `add: Harness/Sources/LisaVerifyKit/VerifyAttempt.swift`. Append typed issuance records in `attempts.jsonl` with run-local sequence, device, scope and fresh ID. Latest means issuance order under lock, never import time. Bind permission and cleanup issuance to qualified builds and installation markers. Use reserved scopes outside case selection.
    - Use 35b’s shared sequence and issuance encoding, never a second writer. Bind FETCH to the device qualification and every joint diagnostic to both. Do not issue dependent work against an unqualified endpoint.
32. `add: Harness/Sources/lisa-verify/AttemptCommand.swift`: `attempt <run-id> <case> --device <mac|iphone|ipad>`, for E-1 cases. It prints a fresh nonce to enter in the Results tab's nonce field.
    - Also accept `attempt <run-id> permission --device <d> --check prompt` or `--check denial`, and `attempt <run-id> cleanup-b --device <actor> --peer <witness>`. Check the three device names, distinct peers, required qualification and exact option combinations. Print the scope and ID for Results, on both devices for cleanup. No new catalogue case. The first paired cell command remains the probe.
    - `attempt <run-id> install --device <d>` explicitly begins replacement on a device with an accepted preflight-ready product. Print the pending sequence and affected checks. Apply D-79.13’s token disclosure rule here and on every retrieval. Never rotate on report, ordinary launch or inspection. Pending or interrupted replacement can be resumed on that issuance, or explicitly superseded after preserving its history.
33. `add: Harness/Sources/LisaVerifyKit/VerifyBundleFingerprint.swift`.
    - Like step 4 depend only on Foundation and existing LisaCrypto primitives. Keep each implementation independently callable without app models or kit-only helpers. C1.3 compiles both unchanged.
34. `add: Harness/Sources/LisaVerifyKit/VerifyAppleEvidence.swift`: the record kinds, each with a verdict, its reasons and its facts:
    - build (successful, failed, blocked or unresolved);
    - `x1-cli`'s receipt, opened and then finalized (D-78 item 5; RV5);
    - strict preflight and post-installation comparison linked to 35b;
    - smoke (passed, failed, crashed, mismatch or unresolved-tooling);
    - generation;
    - test-plan watch;
    - assumption, including the repair disposition.
35. `change: Harness/Sources/LisaVerifyKit/VerifyRunStore.swift`: `apple-evidence.jsonl`, `attempts.jsonl` and `local-sensitive.json`, as generic JSON-lines files, so it needs nothing from a later step. Committed right after step 27 (U9).
- **35a.** Add `X1RunLock`. Use an exclusive process-released advisory file lock keyed by canonical home and run, outside the removable run directory. Take it before reading mutable inputs in each X1 writer and reader that records observations, including report, export, imports, bootstrap once the ID is known and cleanup. Hold through the whole pipeline or publication. Pass the lock context to nested kit operations, never start a second locking CLI inside it. Fail busy explicitly. Never unlink the lock file. Keep lock housekeeping outside evidence. Validate again after acquiring it.
  - Put the generation journal, pending action records, destination reservations and confirmed-set receipt data in step 35 as generic local records. Every X1 mutation after 35a enters the lock at the command or kit transaction boundary. Keep the locking code independent of later command types.
- **35b.** Add `X1InstallationQualification`. Define the minimal typed journal envelope and ordered fold D-79.13 requires over step 26 records, immutable accepted-product and readiness facts and step 35 storage. Have later producers persist those facts with stable references. No dependency on steps 29, 31, 34, 42 or 53. Hold 35a across read, issue and append. Detect duplicate sequences with different data, conflicting token bindings and torn writes before admitting work. Preserve the last provable history while suspending disputed current credit.
  - Own the minimal typed installed and launched evidence states and the single §12.1 precedence function here. Use structured inputs and no later command or kit dependencies. Provide the current binding to 29–32, 42, 49a, 53–55. Only the matched issuance can authorize dependencies. Preserve earlier findings and journal errors independently.
36. `add: Harness/Sources/LisaVerifyKit/X1TestPlanWatch.swift` (new), committed right after step 35b (U9). It defines its own sample record, which step 34's record kinds include.
    - **At setup:** use D-78.9. Resolve `git rev-parse <full-run-sha>:<path>` for each tracked plan and the smoke source. Compare with independently computed Git blob IDs (SHA-1 over `blob <byte length>`, NUL and exact bytes). Store immutable expected identities and parsed expectations. Never substitute moving HEAD.
    - **Every sample:** in the recorded root independently read `git rev-parse --show-toplevel`, `git rev-parse HEAD`, `git status --porcelain`, both plan blobs on disk and the generated commit setting after creation. Require successful observations, matching root, exact commit, clean status, both expected blobs and the unambiguous setting. Record each result separately, retaining every mismatch or unavailable required fact for the try. Never let a later clean sample qualify it. Stop new build/test work on a failed check, retain logs, observations and diagnostics. A refused setup before run creation remains a ledger event.
    - **Where it samples (new, U8):** at `run`'s X1 setup, `record-generation`, `attach-build`, the strict `preflight` including `--installed`, `read-xcresult`, each step of `x1-cli`, `pair-session`, `attempt`, `assumption`, `import-diagnostics` and `observe` on an X1 run, `report` and `export`. Each samples the run's recorded checkout, wherever the command runs from.
    - Sample on both sides of generation (after writing the setting and immediately before generation via the start script's setup sequence, then `record-generation`), at explicit window checkpoints, immediately before and after the CLI build including a nonzero exit, at each remaining pipeline stage and at final revalidation. Preserve post-build failures before stopping, never bypass receipt ownership. If interrupted before a required post-build sample, preserve the open receipt or gap and stop that try. A process exit during a test is handled by step 50. Diagnostic reads without a recoverable root report unavailable.
    - **What it can't see (H5; changed, U6):** a repair made, used and restored between two harness commands. For the properties D-78 item 15 lists, each action's artifacts cover that (steps 38, 43); for every other option, only the owner's repair declaration does (steps 46, 59).
37. `add: Harness/Sources/LisaVerifyKit/VerifyBuildLog.swift`: judges a log, as revision 5, plus:
    - Retain revision 5's success evidence (exit 0 and test-build success for CLI, complete successful window export, no errors, own Swift compilation, correct link triple, exactly one identity line). Apply D-78's optional device fields and receipt-only missing CodeSign path exception. Record each available source and compare against destination, product and invocation even when a higher-priority source binds.
    - **Failed logs (D-78 item 5):** an xcodebuild log with a non-zero exit status or `** … FAILED **`, or a window export whose last line starts "Build failed", is classified as a compile or link failure or a failure outside compiling. The first errors are kept as repository-relative `file:line`.
    - **The destination fallback (D-78 item 7; changed, RV5):** for an iPhone or iPad log with empty device fields, a matching receipt's destination binds, or else a hand-attached xcodebuild log's invocation `id`. A window export with neither is recorded as blocked.
    - **Ownership, destination and class (D-78 item 5; U5, V5; changed, RV5):** item 5's three findings, each separately.
      - **Ownership:** a finalized `x1-cli` receipt of this run owns the log only when its canonical path, SHA-256, device and case all match. Changed bytes at a receipted path are refused before any fallback, and a log at any other path never takes ownership from a receipt's digest. An open receipt reserves the device and refuses all attachments under D-78.5. Otherwise use `log-paths`, else `unresolved`.
      - **The destination:** in item 5's order: the receipt, the identity line's device digest, a hand-attached xcodebuild log's invocation, or, on the Mac, a `macosx` build in the Mac's folder. Conflicting evidence is refused.
      - **The class** comes from the content alone.
38. `add: Harness/Sources/LisaVerifyKit/VerifyTestRunFile.swift`
    - **The plan check:** as before.
    - **The folder (changed, L3):** the file must sit in `Build/Products/`, the parent of the configuration folder that holds the unique product resolved by D-78 item 13, under the build's `--derived-data` folder (D-78 item 14).
    - **Its reach:** it is used for plan resolution only.
    - **The action's plan evidence (H5, U6; changed, V5):** the properties D-78 item 15 lists for a `.xctestrun`, each compared with the expected value that item names, after its normalization, and recorded as `matches`, `differs` or `unavailable`. A plan edited in one of them before the build, and restored later, shows here; an edit to any other option doesn't.
39. `add: Harness/Sources/lisa-verify/AttachBuildCommand.swift`: `attach-build <run-id> <case> --log <file> --derived-data <dir> [--exit-status <n>] [--device <UDID>]` (changed, J7).
    - **Finding the products (changed, L3):** the harness takes the product from the log's `CodeSign …/LisaProof.app` path, which must lie under `--derived-data`, wherever Xcode nested it (A-14). For a receipted build whose log names no `CodeSign` path, it takes the product from the receipt's DerivedData folder, laid out as D-78 item 14 says (RV5). It looks for the `.xctestrun` in `Build/Products/`, the parent of the product's configuration folder (D-78 item 14), and needs exactly one there for the case's plan; none or several is a refusal that lists them. The owner types no glob.
    - **This try (L3, U5, V5; changed, RV5):** `--derived-data` must lie in the device's own folder inside this run's try folder; for a receipted build, it must be the receipt's DerivedData folder, and the log its canonical path. The log gets D-78 item 5's three findings alone, and an accepted build also needs its identity line (item 13).
    - **Admission and accounting (CX44).** Under 35a apply D-78.9 and 47 first. Without a verified run, device directory and matching unused hand-build checkpoint, refuse a hand attachment before action effects. Preserve required provenance observations and leave outstanding intents intact. A binding error never frees a build reservation. Once admitted, consume the matching checkpoint on the attempt, including failed, blocked or refused logs and output failures. The CLI uses its own action intent and receipt under the same lock and never consumes a hand checkpoint. Preserve item 5’s open-receipt and tamper refusals before fallback. Report whether a checkpoint was consumed.
    - **The fingerprint at attachment (new, L3):** for an accepted build it computes the product's fingerprint (D-78 item 2) and stores it in the build record.
    - **A failed build** needs no product and no `.xctestrun`.
    - **One build per device per run:** a second is refused, and so is every attachment for a device whose `x1-cli` receipt was opened and never finalized (D-78 item 5; changed, CX5).
    - **What it records:** the test-plan watch; the DerivedData folder, in `local-sensitive.json` and never exported; and, on the Mac, the `-showTestPlans` list.
    - **`paths.sh` (J7, CX44).** On both routes, finish the evidence and product checks before attempting script creation. Use step 47’s verified device directory. Recheck the directory binding under the lock and create the literal child `paths.sh` exclusively relative to that opened directory, without following links. Reject an existing entry of any kind, including a dangling link. Never derive the parent from `--log`, `--derived-data`, shell variables or the product. Write exactly one line, `APP='<the product>'`, POSIX single-quoting the verified absolute product path. Confirm the complete write and unchanged binding before recording acceptance and printing the canonical path locally.
    - **Failure or interruption.** Never write the script for a failed, blocked or unresolved action. A collision or output error on an otherwise valid success is an attachment refusal. Preserve all entries, the spent action, local diagnostics and existing build findings. An interrupted attachment without recorded acceptance cannot qualify or authorize sourcing a leftover file. Use a fresh try. An existing script cannot mask an attributable compile or link failure. Keep input and output paths private.
    - **It exits non-zero** for a failed, blocked or refused build, after recording it.
    - **Blocked, unresolved or refused** attachments after admission are kept as diagnostics. They cannot supply a successful build and the device takes no other build in that run.
40. `add: Harness/Sources/LisaVerifyKit/ApplePreflightX1.swift`: D-78 item 8's nine checks, each with its recorded reason.
    - Add a separate installed-output decoder and comparator against actual signed metadata (D-78.8). Extract version fields locally from the built plist, without changing the generic signed-product interface. Supply normalized outcomes to 35b. Exercise the production decoder in P21.
41. `add: Harness/Sources/lisa-verify/AppleToolRunner.swift`, committed right after step 36, before `attach-build` uses it (U9).
    - Support checked process status, explicit destination and private transient output for the installed query. Separate read failures from valid absence. Do not route inventory through generic tool logs or the legacy stdout-only helper.
42. `change: Harness/Sources/lisa-verify/PreflightCommand.swift`
    - **Bare, generic and push paths:** as HEAD.
    - **`--run --case [--device]`:** the strict verdict. It refuses until the case's build is attached, and records the test-plan watch.
    - Include the first installation issuance in the durable ready transition via 35b. Reconcile interrupted transitions under lock before retry. Reuse a valid issuance. Report its pending status and release the token under D-79.13, including on the CLI path. A recheck never revives a superseded token.
    - Parse `--installed` only for a strict mobile invocation. Under lock require setup, matching accepted path, latest valid pending or current issuance, prior strict readiness and no pending test or installation change. Record the ended test intent on this issuance or, for an explicit installation, the owner’s submission after completion on the reserved issuance. Keep this local basis distinct from the independent query. Never infer an install from an earlier intent or an unrelated self-check. Recheck product integrity. Run 41’s read, persist 40’s comparison and print “installed match” with the current local token, or a redacted nonzero waiting or mismatch reason. Neither a disputed token nor a binding suspended for replacement can be repaired by another read. Do not release either. Never issue or install in this mode.
43. `add: Harness/Sources/LisaVerifyKit/VerifyXcresultSummary.swift`: judges a bundle (A-7). It classifies the run as:
    - **passed:** both tests passed, no system failure, and the three attachments present and matching;
    - **failed:** a test failed, a system failure occurred, or a complete otherwise passing run demonstrably lacks a required attachment. Inability to read one is tooling uncertainty;
    - **crashed:** the runner ended before the tests completed. Attachments may be absent.

    **A passed run** is accepted when its app-build attachment names the run's accepted build for that device with a ready preflight, **qualified or not yet**, and all required action, plan and test evidence is present and matches (§12.2).

    **Which action a bundle belongs to** is step 43a's job.

    **The plan evidence (H5, U6; changed, V5):** the properties D-78 item 15 lists for a bundle, the tests run included, each compared with the expected value that item names, after its normalization.

    **The start time (new, U4):** the bundle's own record of when its test action started (A-20), kept as `startedAt`.

**Step 43a,** committed after step 43 and before step 44:
- **43a.** `add: Harness/Sources/LisaVerifyKit/X1BundleAttribution.swift` (new, J8): finds and attributes a device's result bundles.
  - **The device's folders:** the accepted build's DerivedData `Logs/Test`, and `x1-cli`'s `results/` folder for that device.
  - Persist a before-test inventory of these roots, stable identities, content and reservations via step 55. Derive the unique new-path delta, retain incomplete associations and implement §12.2 reconciliation here for 44. A changed existing result is a successor, never a fresh candidate.
  - Preserve discovery time separately. Apply §12.2’s exact reference kinds and direct-adjudication and later-action rules to each incident and all successors.
  - Deduplicate unchanged readable copies by action identity plus content digest, never by ID alone. Track paths locally. A changed digest under a known ID requires re-evaluation, retaining all adverse observations. Order by action start when available.
  - For an unreadable bundle retain its path, content state, any readable facts and reference time (§12.2). Record once as `unresolved-tooling` at location, unless already attributed to the CLI invocation or a failure or mismatch is established. Retry readability on every scan, even after resolution and even at unchanged size. A still-unreadable recorded version does not count as unread again. Newly readable or changed content is unread pending ingestion. Persist that discovery, and append the evaluated successor on ingestion. Never overwrite prior evidence.
  - **Attribution:** a bundle in the device's folders whose destination and plan are the device's, and whose app-build attachment, when present, names the run's build, is that build's run: `attribution: app-build`, or `location` for a crash without attachments. Use §12.2’s complete mismatch rule even for partial metadata. Preserve the association of a wrong action to its checkpoint separately from the content findings.
  - **Unread bundles:** every bundle in the device's folders not yet recorded is listed, for `report` and `export` (steps 54, 59).

44. `add: Harness/Sources/lisa-verify/ReadXcresultCommand.swift` (changed, J8). It needs a ready preflight for the case, and has four mutually exclusive forms:
    - **`read-xcresult <run-id> <case>`** (the window path) records every unread bundle in the device's folders, oldest first (step 43a). With none, it says "nothing to record" and exits 0 without consuming any checkpoint. A stale action cannot consume a fresh checkpoint. Associate an action by the reserved device folder, captured inventory, reliable action identity, time after intent and unique ownership. Check actual device, plan and build separately. An attributable wrong action closes its test intent with the mismatch retained. Ingest delayed evidence independently.
    - **`… --xcresult <path>`** (`x1-cli`) reads one bundle, which must lie in the device's folders. A path elsewhere is refused as "unrelated bundle", an unchanged already evaluated one as "already recorded", and a glob that expands to several paths is refused. A refusal records nothing.
    - **`… --no-bundle --observed "…"`** (new) records a window test action that ended without a bundle, as `unresolved-tooling` with `attribution: owner-observed` and plan state `unavailable` (L4), and the owner's note: at most 500 characters, exported redacted and cut to 280, as in step 46. Its reference time is when it was recorded (`reportedAt`), and a distinct resolver must start strictly later. If an original output is subsequently identified, apply §12.2 separately (step 53, U4). Record it before running the next test action.
    - `… --reconcile-window-test <checkpoint> --observed "…"` confirms the one pending **window test** ended and its unique present artifact is unreadable. Require the checkpoint identifier printed by the pending-action report as the value of `--reconcile-window-test`. Apply the same bounded observation rules as above. Use 43a’s inventory evidence, §12.2’s safeguards and a fresh Mac `recoveryAt`. Record the owner confirmation, association basis and tooling incident and close that intent atomically. Return “test reconciled, later pass required unless original fully adjudicated” for safe tooling-only reconciliation. Never grant a test PASS, consume a build or resolve any other action.
    - **What it records:** each outcome (passed, failed, crashed, mismatch or unresolved-tooling) against the run's build for that device, and the test-plan watch.
    - **Its status:** for ordinary ingestion it exits 0 when everything it recorded is an accepted passed run, which is "pending qualification" until §12.1 qualifies the installation. Otherwise it exits non-zero. Ingestion of new versions or delayed evidence is always allowed for an accepted action. An unexplained uncheckpointed action is preserved and blocks sign-off.
    - Successful explicit reconciliation exits 0 only for closure, with the remaining smoke status displayed separately. Failed reconciliation exits nonzero, preserves adverse discoveries and supplies no new authorization. Refuse `--no-bundle` for a present output. Parse these forms at the CLI and run the same kit handlers in S19.
45. `add: Harness/Sources/lisa-verify/RecordGenerationCommand.swift` (new): `record-generation <run-id>`, run right after `xcodegen generate`. It records the generation record: `xcodegen --version`, the porcelain status, step 36's run-bound sample, and the time.
- **45a.** Change `VerifyDiagnosticsImport` for X1 only. Validate an entire homogeneous typed JSONL file before storing it, including run, schema, origin and permitted scope. Reject mixed, truncated, conflicting or malformed input explicitly. Never fall through to opaque storage. Retain unqualified facts for adjudication. Deduplicate identical events within and across files atomically by source and ID. Conflicts block credit and remain visible until reconciled, including rejected copies of previously imported events. Preserve any established failure. Use immutable per-file imports with an atomic completion marker to avoid partial credit. The generic importer remains compatible.
46. `add: Harness/Sources/lisa-verify/AssumptionCommand.swift` (new): for what only the owner can observe.
    - **`assumption <run-id> <S-1…S-5> --status held|not-held [--observed "…"]`:** the sheet's assumptions. `--observed` is required for `not-held`, at most 500 characters. It is kept in full in the run store, and exported redacted (step 56) and cut to 280 characters, with `truncated` set (H5).
    - **`assumption <run-id> test-plans --status repaired --observed "…"`** records a repair or correction immediately, with the same observation limits. Append and retain the superseded declarations. Reject a standalone `not-repaired`. Only a final set can carry that declaration (§12.7).

**Steps 46a and 46b,** committed after step 46 and before step 49, since steps 47 and 48 are committed early (new, U8):
- **46a.** `change: Harness/Sources/lisa-verify/ImportDiagnosticsCommand.swift`: on an X1 run (D-78 item 9; CX6), it refuses a run for which `setupComplete` doesn't hold (D-78 item 16; changed, RV6), refuses a file whose records name another run, and samples the checkout (step 36). Imports into other runs behave as today.
- **46b.** `change: Harness/Sources/lisa-verify/ObserveCommand.swift`: on an X1 run (D-78 item 9; CX6), the same `setupComplete` check (changed, RV6) and sample. An observation of an X1 case is kept as a note that decides nothing (R1). Other runs behave as today.

47. `add: Harness/Sources/LisaVerifyKit/X1RunSetup.swift`, committed right after step 41 (U9): D-78 item 9's checks, as pure functions. They include the try registration and the claim that `run` makes (D-78 item 16, U7); `setupComplete`, D-78 item 16's five facts, the one predicate that the writer guards and their bootstrap exceptions, `x1-status`, `report`, `export`, X8 and the sign-off use, with registration and the ledger's run entry reported apart (L6, U8, V6; changed, RV6); and the reading of the ledger, the claims and the interruption states that registration, `x1-status` and export share.
    - **Attachment binding (CX44).** For step 39 there is no caller `--try`. Use the run’s verified registration and the E-2 case’s fixed device key (`mac`, `iphone` or `ipad`) matched to its checkpoint or CLI intent. Return the existing canonical device directory under that try after the checks below. Validate observed directory identities and containment again at use. Leave file creation to 39. Keep this helper independent of later command and receipt types.
    - Derive the four canonical lines in step 61 from the verified try. Check the requested absolute folder, invocation, recorded roots, private parent and child, ledger, claim, run ID, home and metadata against one another. Store the canonical paths with the invocation and run at setup. Reject inconsistent aliases, symlinks at claimed entries, non-regular files, unsupported line breaks and mismatched CLI. Keep activation distinct from setup and diagnostic eligibility.
    - Factor a side-effect-free action binding check. Resolve the requested ID in the selected canonical home, compare the decoded run ID and stored home, current Git root and HEAD, requested absolute try, registered folder and invocation, claim and ledger, and all recorded paths. Require existing claimed entries without aliases or symlinks. Check existing device and test roots, reservations and any accepted app and test-run paths belong to that destination and try. Reject traversals, redirected ancestors and unsupported aliases. Recheck under lock before use. Do not require an environment file for diagnostics.
48. `change: Harness/Sources/lisa-verify/HarnessInfo.swift`, committed right after step 47 (U9): `lisa-verify 2 (R2 M1, D-78, D-79)`, `headCommit()`, and the `git status` and `git rev-parse` reader the X1 commands share.
- **48a–48d.** Apply 35a to `CleanupCommand` before listing through removal, preserving its existing confirmation. In `FixtureActionCommand`, `AuthorizeRetryCommand` and `ResumeCommand` exclude fixture/ledger mutations on X1 before opening SQLite. X1 has no external actions. Keep owner resume guidance, non-X1 behaviour and fixture-only retry unchanged.
49. `change: Harness/Sources/lisa-verify/RunCommand.swift`
    - **X1 setup** applies whenever a device run's selection holds any X1 case, whatever selected it: `--session`, `--area` or `--case`.
    - **`--try <folder>` (new, L6)** is required for such a run. The folder must exist, hold the start script's `invocation` file, and appear in its try root's ledger with that invocation's `start` entry. Without it, `run` refuses with "X1 runs start with x1-start-try.sh (§9.1)" and writes nothing.
    - **The claim (new, U7):** with `--try`, `run` claims the try's one run (D-78 item 16). A replay, a second `run` at once, or one after the invocation has ended is refused, naming the claimed run. It records the try folder's canonical path in the run's `x1` block, and uses the harness home that the script passes as `--home` (RV6).
    - Verify and echo the invocation’s canonical worktree child, try folder and home into the immutable run metadata for step 47’s activation comparison. Use a versioned optional representation for earlier runs and keep diagnostic reads possible.
    - **`--dry-run`** makes the same checks, `--try` and registration included, claims nothing and writes nothing.
    - **`--run-id-file <file>` (new, J7)** writes the new run's ID to a new file, refusing an existing one, for the start script.

**Steps 49a and 49b,** committed after step 49 and before step 50:
- **49a.** `add: Harness/Sources/LisaVerifyKit/X1CLIPipeline.swift` (new, J10): `x1-cli`'s sequence and its failure handling, over an `X1Tools` protocol (build, test and read a bundle) and a run store. Step 50 adapts the real tools to it. The kit tests S10, S11 and B11 drive it with fakes and a synthetic store.
  - Take the run lock and apply 47 before touching any device path, including on resume. Retain required `--try` as a cross-check. Only derive paths from validated metadata. Return binding errors outside action failure handling. No folder, recovery acknowledgment, reserved action, receipt, log, failure marker, tool launch or consumed opportunity on refusal. Permit only lock bookkeeping and required 36 sampling. Once the recorded root and run are unambiguously identified, preserve an observed discrepancy there even on refusal. A wrong caller directory or `--try` alone does not poison that root. Never touch a foreign try. Apply D-79.13 at mobile test intent.
- **49b.** `add: Harness/Sources/lisa-verify/X1StatusCommand.swift` (new, V6; changed, RV6): `x1-status --try <folder> [--env-path]`, the owner's status and recovery tool (§9.1). It reads the try folder's `invocation`, `worktree`, `harness-home` and `cli` files and its claim, the ledger, and the run in that harness home. It never reads the shell's `RUN`, `TRY` or `LISA_VERIFY_HOME`, and it applies `setupComplete` (D-78 item 16).
  - **Complete:** under lock check step 47’s activation bindings and original child, then compare any existing `env.sh` and pending file byte for byte with the canonical representation without following links. Only when absent, publish the validated pending file (or recreate from verified facts) by exclusive no-replace publication. Re-read before naming it. Repeat without rewriting. A conflict, inaccessible worktree or unsafe file preserves everything and blocks activation, with diagnostic guidance even if the five facts hold. Never evaluate a file to validate it. `--env-path` emits only the validated absolute path on success, otherwise nonzero with empty stdout. Plain status describes the result and prints the validated directory, run, try and home for local comparison. This handles accidental substitution, without assuming protection from hostile local changes between validation and sourcing.
  - **Incomplete, with readable run metadata:** it names each missing fact and the interruption state, and prints the diagnostic export command (§9.5) on one line, every value in POSIX single quotes: `<cli> export '<run-id>' --home '<harness home>' --redacted '<try folder>/return-run.json'`. `<cli>` is `swift run lisa-verify`, or, in tests, the recorded binary's path, itself in single quotes. Always direct use from the trusted matching checkout in §9.1. Step 36 observes the recorded root independently. When the run's `x1` link is missing, the command also passes `--try-root '<try root>'`, so the diagnostic return still finds the ledger (changed, CX6).
    If that file exists, print the next unused numbered diagnostic filename, still quoted. Never authorize overwrite.
  - **No readable run metadata:** it names the state, and says that nothing can be exported as a run and that the next try's return lists this one.

  It writes no run evidence and does not repair the ledger or the five setup facts.

50. `add: Harness/Sources/lisa-verify/X1CLICommand.swift` (new): `x1-cli <run-id> <mac|iphone|ipad> --try <dir> [--udid <UDID>] [--tests-only]`, with `<dir>` exactly the recorded canonical try folder, the command-line path in one command, through step 49a's pipeline. `--tests-only` runs steps 4–5 again against the run's accepted build for the device, whether built in the window or by `x1-cli`. It writes a new bundle and log as `<dir>/<device>/results/test-<k>.*`, with the next unused `k`, and changes nothing already there. It is refused without an accepted build and a ready preflight.
    - **The folder:** after the 49a guard and only without `--tests-only`, it creates `<dir>/<device>`, and refuses if it exists.
    - **The steps,** in order:
      1. `xcodebuild build-for-testing` into `<dir>/<device>/dd`, logged to a new file;
      2. `attach-build … --derived-data <dir>/<device>/dd` through step 39, reporting the verified script path on acceptance. Tests-only leaves it untouched. Before recommending sourcing again, verify the same regular non-link script at that bound path with the expected assignment for the accepted action and print its path locally. Otherwise warn and withhold sourcing guidance;
      3. `preflight`;
      4. `xcodebuild test-without-building`, with `-resultBundlePath <dir>/<device>/results/test-1.xcresult`;
      5. `read-xcresult`.
    - **The receipt (H4, U5, V5; changed, RV5):** before step 1 it opens D-78 item 5's receipt, naming the run, the action, the device and case, the destination it passes (`id=<UDID>`, or `platform=macOS`), the log's canonical path and the DerivedData folder. After the build it finalizes the receipt with the log's SHA-256 and the exit status, and only then attaches the log. Its log is therefore owned by `x1-cli` whatever it contains, and its destination is the receipt's, subject to refusal on any conflict and whether or not xcodebuild printed an invocation line. An interrupted invocation leaves its receipt open, and the device then takes no build in this run (D-78 item 5; CX5).
    - **A failed test action (changed, H4):** when step 4 exits non-zero, `x1-cli` still runs step 5 on the bundle path it named, if a readable bundle is there, and records the actual outcome. Keep known failures, crashes and mismatches. Nonzero exit alone does not prove a product failure. Only then does it stop.
    - **No readable bundle:** absent established failure or mismatch it records a smoke record with `outcome: unresolved-tooling`, `attribution: x1-cli`, plan state `unavailable`, the command line, the exit status and the bundle path's state (absent or unreadable). That differs from `failed`, which is an observed test failure. An unreadable bundle at that path is recorded as step 43a records one, so a rescan doesn't list it as unread (L4). The record’s reference time is the invocation’s end when observed (U4). Preserve known partial facts and use step 50’s recovery rule if interrupted.
    - **On the first action failure after binding,** it records the failure, writes a fresh `<dir>/<device>/FAILED` (number repeats) with the step and status while the folder binding still holds, stops, and exits non-zero. On loss of binding preserve the run-local diagnostic without writing through a redirected folder.
    - **Recovery:** a later `mkdir` refusal never touches the earlier folder.
    - Run the try's project, scheme, plan and physical destination from step 28. Use the recorded test product and resolved test-run file for tests-only, including custom nested DerivedData. Use another unused result path on each retry. Record test intent before launch, and exit or interruption before resolution (§12.7).
    - After the binding guard and before a `--tests-only` retry, reconcile an unclosed test intent. If the prior test could still be running, wait. For an outstanding intent only, prompt for confirmation that the action has ended, refusing on missing or negative input. Then let `--tests-only` reconcile the abandoned intent using its reserved bundle and log before launching the retry. Record that confirmation and recovery time. Never auto-resume unconfirmed work. Ingest any outcome and keep any known failure. For confirmed termination without a readable outcome, record unresolved tooling at recovery time (upper bound on end), preserving the reservation for late discoveries. If uncertain, retain diagnostics and start a fresh try. Never infer termination from absence of a bundle alone.
51. `change: Harness/Sources/lisa-verify/QuickstartCommand.swift`: the "first owner session" lines become (changed, CX1):
    - §9.1's checked line, with this checkout's HEAD in place of `<commit>` (L5);
    - then a line saying to qualify each device (§9.2) and enter the roster and run the permission checks (§9.3) first, linking to §9.3;
    - then `swift run lisa-verify pair-session OV-NEAR-PROBE-A-01 --design A --run <run-id>`, §9.3's first paired command.

    Print only the first probe as the starting command. Link to §9.3 for confirmation, full sweeps, qualifications and the consequences of a pause.
52. `change: Harness/Sources/lisa-verify/LisaVerifyCommand.swift`: registers the new commands.

**Step 53a,** committed after step 52 and right before step 53, which uses it (changed, RV8):
- **53a.** `add: Harness/Sources/LisaVerifyKit/X1DesignAProbe.swift` (V1; changed, RV1, RV2): evaluates the probe cases `OV-NEAR-PROBE-A-01`–`-03` by D-79 item 8, from the entries of their imported evidence files.
  - It counts each connection once, by its local ID, within the run, build, case, nonce, endpoint and network role, and sets aside an entry whose configuration snapshot isn't its case's.
  - Filter to matching current installations, condition and round evidence on both sides before counting qualifying terminal connections. Report raw, provisional and paired totals with exclusions and the qualified latch trigger separately.
  - It counts each device's distinct terminal outbound and inbound connections per case, using the exact suite, authentication and terminal rules of D-79.8.
  - It gives one of the four outcomes, with the status sets and counts behind it.

  Its outcome is reported, and never reaches a cell's verdict.

53. `add: Harness/Sources/LisaVerifyKit/VerifyX1Credit.swift`: §12's rules, including:
    - the cell's pair and condition (§12.3, L1), the N-1 endpoint (§12.3, J4), the corroborated checks and both oversize directions (D-79 items 3–4, U2, U3);
    - the smoke row's global mismatches, outstanding checkpoints, inventory-based reconciliation, unread bundles (§12.2, J8), and the resolution of unresolved runs by time (§12.2, L4, U4);
    - the injected and observed entries' rules (D-79 item 3, V2), with Design B's trial matched by its one-use pin, and repeats counted once by local connection ID (RV3);
    - decisive failures, credited from any issued nonce whatever the import order, and the records never credited (D-79 items 5, 6; RV4); and each design's decision (V4);
    - the probe's outcome from step 53a, reported but never used in a cell, with the probe cases kept out of cells and coverage (RV1, RV2);
    - §13's dispositions; coverage; and other tries.
    - D-79 items 9–14, current qualification and sweep completeness, persistent E-1 findings, component recomputation in §12.4, and the same qualification reasons and open prerequisites in every projection. Parse imported facts into narrowly typed kit records, never trust an aggregate alone.
    - Compute §12.5’s fixed required FETCH inventory per case independently of submitted data. Use 35b for installations and §12.2 for temporal links. Give step 54 the same summary and missing reasons used by export.
    - Recompute step 10’s generation constraints on imported events, retaining conflicts and late exclusions. Compare both independent A-27 intervals and continuity. Declare the §12.5 subcase keys in the kit now, without importing the later catalogue. Check parity with the app in C1.5 and guidance in C2.

    It reads the records' entries from the imported evidence files, since corroboration pairs entries across the two devices. Its verdict is a function of the stored records and evidence alone (D-79 item 5). It receives the catalogue's cases from its caller, since the kit can't import the catalogue.

54. `change: Harness/Sources/LisaVerifyKit/VerifyReport.swift`: X1 owner cases through `VerifyX1Credit`, rescanning each device's folders for unread bundles (step 43a). The probe cases get their own section, with step 53a's outcome and counts, never a cell row (RV1). Every other case as today.
    - Define the reusable filesystem inspection and receipt comparison of §12.7 here in the kit, including a minimal descriptor for expected members, scope bindings, object identities and hashes, and an injected filesystem reader. Use only step 35 storage and earlier types. Step 55 calls this for report, 58a for staging and post-rename. Step 58a alone validates full projections and binds their exact bytes to the descriptor. No reference from 54 to export types or later functions.
    - Include the current installation sequences, invalidated dependencies, both sweep counts and gaps, physical-condition discrepancies, historical E-1 findings and local publication controls. Check sibling evidence versions without recursively evaluating their other-try lists.
55. `change: Harness/Sources/lisa-verify/ReportCommand.swift`. Show sample status, missing imports, open exercises and count deficits. `report <run-id> --before-build <d>` or `--before-test <d>` records a window checkpoint for the named destination and samples immediately. Require complete setup, unused device for build or its accepted preflight-ready build for tests. Refuse conflicting or outstanding work. Bind a single window action to that intent, consuming it at attachment or ingestion. A lost checkpoint cannot authorize a second build. Require a fresh checkpoint before each test. Plain `report` also revalidates the latest set (§12.7).
    - Before each test checkpoint, reconcile older work and inventory paths, stable identities, digests, known reservations and readability via 43a. Persist the inventory and one-use checkpoint ID. Output the ID and pending action. List incomplete installations and scope invalidations. Retrieve the current token locally only when releasable under D-79.13, without issuing one. Distinguish superseded, unconfirmed and locally validated sets.
    - `report <run-id> --prepare-window <d> --try <folder>` performs 47’s early guard and exclusive creation of the device folder under the recorded try, printing its canonical DerivedData path. Keep this mutually exclusive with checkpoints and plain status. It neither reserves a build nor replaces the immediate pre-build checkpoint. Verify the prepared path again before build. Apply the same installation transition as 49a on test intent. On a wrong binding refuse before creating or consuming any action-specific state. Preserve required provenance samples as in 49a.
56. `change: Harness/Sources/LisaVerifyKit/VerifyRedactor.swift`: paths, device identifiers, other 40-hexadecimal strings, signing identities, and the run's sensitive register. The register holds every pin, pin digest and local corroboration key of the run, matched raw, in hex, in base64 and as `sha256:<hex>`, so the rule that keeps a harness digest never keeps one of these (changed, RV7). It also holds every value the export's alias map covers, nonces, session codes, attempts, and device, connection and trial IDs. So free text gets the same alias as the structured field, and a value shorter than the token pattern can't escape. No X1 value is ever replaced by a deterministic digest (changed, CX7).
    - Include installation and qualification tokens, checkpoint and round identifiers, process, exercise, event and recovery identifiers in the sensitive register. Suppress deployed identifiers, paths, version values, listener-generation keys, filesystem identities and raw command output. Never copy raw FETCH traces, device labels, URLs, addresses, VPN data, headers, certificate labels, key tags or unbounded diagnostic messages into returns. Project typed categories. Scrub before truncation, including out-of-scope tokens. Reject unsafe free text rather than leaking it.
57. `add: Harness/Sources/LisaVerifyKit/VerifyX1Return.swift`: §11's named fields, built from records and evidence already scoped to the export's device, and aliased through the alias map the export passes in (changed, RV7).
58. `change: Harness/Sources/LisaVerifyKit/VerifyRedactedExport.swift`: version 2.
    - **The verdict once, then the scope (RV7; changed, CX7):** the run-level verdict is computed from the whole run first (D-79 item 7). Then, for each device projection including `--device`, the details are filtered to that device and to the pair sessions it took part in, before any alias is drawn or anything is serialized.
    - **One alias map per export (changed, RV7):** the export draws a fresh map and passes it to step 57, so `results[]` and `x1` share it. In `results[]`, `pairSession.deviceID`, `peerDeviceIDs`, `sessionCodes`, `timedSessionCode` and `harnessNonce`, and `attempt`, are replaced by aliases (`<device-1>`, `<session-1>`, `<nonce-1>`, `<attempt-1>`), and so is every nonce, session code, attempt, device, connection and trial reference in `x1` (`<conn-1>`, `<trial-1>`), nested fields included. The same value gets the same alias throughout one export, and another export draws a new map.
    - **Dropped (new, RV7):** pins, pin digests and local corroboration keys. Each corroborated check keeps its outcome and evidence kind; numeric TLS statuses and counts stay.
    - **The existing export function** keeps its signature, with the new scope as a parameter defaulting to the whole run, so `ExportCommand` compiles until step 59 (J1).
- **58a.** Add `X1Closeout` in the kit. Implement §12.7 using an injectable input reader, a staging and publication adapter with exclusive rename semantics and a single immutable value passed into step 58. Expose the same set validator for tests and local revalidation. Keep Darwin-specific operations conditional and test ordering with fakes on Linux.
    - Use the very same low-level adapter for the private collision controls and publication. Supply the local receipt to step 54’s validator. Check the caller’s parent directory and volume again at rename and verification.
    - Use 54’s structural check before and after publication. Bind the full validated projections to those exact bytes and the confirmed descriptor. A failed check must leave existing members untouched.
59. `change: Harness/Sources/lisa-verify/ExportCommand.swift`
    - Require exactly one output form. Existing `--redacted <file>` with optional `--device <d>` is diagnostic for every readable X1 run, even with complete setup or no declaration. Use exclusive creation. Non-X1 exports stay unchanged. With incomplete setup retain the missing facts, failed step, registration, ledger status and unavailable values. `--try-root` may locate a moved folder or missing link for diagnosis only, never repair setup. Without readable run metadata, disclose only through a later ledger.
    - `--redacted-set <fresh-directory> --test-plans not-repaired` under the recorded try requests §12.7's four files. No `--device`. Make `--redacted` optional only at parsing, enforce mode combinations before writing and require the existing form outside X1. Accept `--canaries <file>` and `--home` on either form. Validate canaries for every scope. Only the set form may support sign-off.
    - **`x1.tryLedger`** lists every invocation in the try root's ledger, whatever its commit, aliasing the other commits (root-wide history, H5, U8). **`x1.otherTries`** lists the other initialized X1 runs at the same commit in the current harness home.
    - **Unread bundles** are rescanned at export (step 43a).
    - **A synthetic store** is refused (D-78 item 11).
60. `change: Harness/Sources/LisaVerifyCases/X1Catalogue.swift`: E-2's steps and evidence; each nearby cell's `pairing`, from `NearbyPair.devices` and `NearbyCondition` (L1); the nearby steps with `--design` and `--run`, the two unenrolled refusals named as separate checks, with the unenrolled faults applying to the sessions the faulting device starts (U1), and the oversize exercise as its own check, in both directions (L2, U3); the Design A probe cases `OV-NEAR-PROBE-A-01`, `-02` and `-03` (V1; changed, RV1, RV2): pair `mac,iphone`, shared Wi-Fi, Design A only, `diagnosticProbe` set, each with the fault and suite policy both devices carry, and steps that obtain three distinct terminal outbound and three inbound connections on each device (D-79 item 8); Design B's unenrolled-identity exercise as a one-dial trial (D-79 item 3, RV3); E-1's steps with `attempt`.
    - Teach both installation stages, provisional round counts, matched round comparison, cleanup closures on both endpoints, measurement deficits and safe stopping. Do not ask for a prohibited operation to be repeated.
    - Print §9.3's actual control sequence, including post-installation verification, installation tokens and replacement, actual round observations, both full sweeps, permission setup, paired reconnections, A-27 after ordinary trials, all required FETCH environments, owner observations **before** Finish, assumption commands and both-file imports. Keep evidence-only diagnostics out of ordinary coverage.
61. `add: Harness/scripts/x1-start-try.sh` (new): §9.1's one-command try setup. It begins with `set -euo pipefail`, and traps `ERR`. Once its try folder exists, **each step** is logged to a new file in it; the first failure stops the script (`FAILED`, below).
    - **How it is run (H3; changed, L5):** from the owner's main checkout, from the named commit itself, never from the main checkout's working tree, with each part checked before the next (§9.1): `SCRIPT="$(git show <commit>:Harness/scripts/x1-start-try.sh)" && ENV_FILE="$(bash -c "$SCRIPT" x1-start-try <n> <commit>)" && [ -n "$ENV_FILE" ] && source "$ENV_FILE"`. It doesn't rely on its own path.
    - **Its output (new, L5):** everything goes to standard error and the step logs, except one line on standard output at the very end, after `env.sh` and the `ready` entry are written: the absolute path of that `env.sh`. A failure prints nothing on standard output, so the owner's line sources nothing.
    - **Its folders (J7):** the try root `~/LisaVerify/x1a3`, and `~` for the worktrees, unless `LISA_X1_TRY_ROOT` and `LISA_X1_WORKTREE_ROOT` say otherwise (C1.7 sets them).
    - **`LISA_VERIFY_BIN`, for tests only (J3):** if set, the script runs that `lisa-verify` binary instead of `swift run lisa-verify`, and prints a warning line saying so.
    - **What it records for recovery (new, RV6):** after the successful claims in steps 1 and 2 it writes `worktree`, `harness-home` and `cli` into the try folder, once each (D-78 item 16), and it passes `--home '<harness home>'` to every run-bound `lisa-verify` call except `x1-status`, which uses the independent recorded home.
      An interruption before these records exist leaves the ledger and any claimed directories intact. Do not enter a failed claim to recover.
    - **The ledger (H5; changed, L5, L6):** each invocation draws a random ID. Before anything else, it appends `{invocation, try, commit, at, step: "start"}` to `tries.jsonl` in the try root; `run` itself appends `{invocation, step: "run", run}` once the run exists (U7); and on a failure the script appends `{invocation, try, step, status}`. So a try that fails before or after its run exists is still disclosed, and two invocations for one number stay apart. The ledger is append-only. Create the try root if absent before the first append. Bind the invocation to the canonical try, worktree child and home before creating the run, echoed by step 49 in the run metadata. Store those private paths alongside the invocation in the claimed folder, never in the exported ledger, without adding a sixth setup predicate. Write each bounded event in one append operation and detect torn or conflicting entries. Keep prior entries. Incomplete current registration cannot support final qualification.
    - **`FAILED` only in its own folder (new, L5):** the `ERR` trap writes `FAILED` into the try folder only if this invocation created it. Before that, a failure goes to standard error and the ledger only, so a duplicate number leaves the existing try untouched.
    - **The steps,** in order:
      1. `mkdir` the try folder, which fails if it exists, then write the invocation ID into it;
      2. exclusively create `${LISA_X1_WORKTREE_ROOT:-$HOME}/lisa-x1a3-try<n>` with one non-recursive `mkdir -m 700` under an existing canonical root. Refuse any collision, including an empty directory or dangling symlink. Only the winner may run `git worktree add --detach "<claimed parent>/worktree" "<full commit>"`. Preserve the parent and any partial output on error. Never reuse it, copy signing data, create a run or print an activation path after a failed claim or Git failure. [Git’s candidate-path check](https://github.com/git/git/blob/master/builtin/worktree.c#L293-L318) allows existing unregistered empty directories. Claim the parent so Git always receives a fresh child;
      3. enter the new worktree for the remaining steps, retaining the original root for the signing copy. Check the canonical Git root equals the child, that HEAD is the commit and the tree is clean;
      4. copy `Apps/Config/Signing.local.xcconfig` into the worktree if the main checkout has one, before setup reads it;
      5. `swift run lisa-verify run --mode device --session X1 --try <try folder> --run-id-file <try folder>/run-id`, which claims the try's one run and appends the ledger's `run` entry itself (D-78 item 16; J7, L6, U7); the script reads the ID from that file;
      6. `(cd Apps && xcodegen generate --spec project.yml)`;
      7. `swift run lisa-verify record-generation <run>`.
    - **At the end (H3, J7, L5; changed, V6)** it writes `<try folder>/env.sh.pending`, holding exactly four lines, each value in POSIX single quotes (a `'` written as `'\''`), so that bash, zsh and dash read it alike: `cd '<worktree>' || return 1`, `RUN='<run-id>'`, `TRY='<try folder>'` and `export LISA_VERIFY_HOME='<harness home>'` (the fourth new, RV6). It appends `{invocation, step: "ready", run}` to the ledger, then calls `x1-status --try "<absolute try folder>" --env-path` (49b) to validate, publish and print. Require exclusive pending creation and deterministic UTF-8, LF after each line including the last, no extra bytes. A sourced failed `cd` stops before any assignments. So `env.sh` exists only once setup is recorded complete (D-78 item 16).
    - **It uses only bash 3.2 features** (A-17).

### C1 and CR

62. §8's C1 and CR, after every edit of B and before any of B's commits.

### D. Documents (after B's commits)

63. `change: Harness/docs/SETUP-APPLE.md`. Use §9 for §§2, 4 and 7, retaining §3's roster and §1 prerequisites with the observed Xcode version distinguished from the earlier assumption. Revise §5 for the qualification table and both SDKs, retaining the header search below. Replace §6's `observe` instruction with §9.3's assumption commands and §13.2's evidence rules. Align steps 64–68, quickstart and generated guidance, including actual argument combinations, recovery and single-set closeout.
64. `change: Harness/docs/RESULTS.md`: the fields, the records, §11's return and §12's rules, the new checks `unenrolled-operation-key-refused` and `oversize-header-refused` (L2), and each check's `decidedBy` and `ignored`.
65. `change: Harness/docs/PAIRED-SESSIONS.md`: a nonce per design pass, `--run` required, roles and platforms, both installation qualifications, actual conditions for each round and the session binding, and the decisive records.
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

Revision 13 recorded the following planning baseline in the prior sandbox. Reconfirm resources, tool paths, target triple and scratch layout through Handoff §9 before implementation. These are expectations, not current environment claims.
- **Platform:** Debian 13, x86_64.
- **Swift:** 6.4.2 (primary) and 6.4.3, at `/opt/swift/…`.
- **Tools:** Python 3.14; git; `bash` 5.2 and `dash`; `sha256sum` and `shasum`. `/proc/sys/kernel/random/uuid` is present.
- **Builds:** the scratch paths `.build/r2-run` and `.build/r2-run-6.4.3`, plus a new long-lived `.build/r2-replay` for CR.
- **Disk:** 36 GB free; `.build/r2-run` holds 4.7 GB.
- **Absent:** `uuidgen`, `zsh`, Xcode, a YAML parser, Ruby and XcodeGen. None is installed.

Each check needs nothing else. While C1 and CR run, B's edits are uncommitted; C1.7, which needs clean checkouts, gets them from a stub `git` (§5).

### C0. Before step 1's commit

- **[Linux-run]** the entry against §2;
- **[Linux-run]** D-77 through D-79 are still free before starting the future record sequence. Compare each later addition to its own predecessor in C3;
- **[Linux-run]** privacy;
- **[Linux-run]** the SHA-256 of this version.

### CH (step 2)

- **[Linux-run]** HEAD's `lisa-verify`, kept with its SHA-256.

### C1. After B's edits

**Each C1 attempt is isolated (new, RV8).** Attempt `a` works only in a new folder, `x1/c1-<a>/`, which its first step creates and refuses if it exists. That folder holds the attempt's own copies of the final source versions (checked against their authored SHA-256), its portable packages, its fixtures, its owner scenarios, and its outputs and logs. Its binaries are built with `--scratch-path .build/r2-c1-<a>`. Nothing from an earlier attempt is reused or overwritten. A rerun, including one after a replay correction changes final source bytes (CR item 6), is attempt `a+1`, of the whole of C1, on those bytes. A passing attempt writes `x1/manifests/C1-<a>.tsv` and that manifest's SHA-256, which CR's passing attempt and C4 name.

1. **[Linux-stand-in] The `Handoff.md` §7.3 type-check,** over every `Apps/Proof` Swift file, listed from the attempt's own tree, never from a written list (changed, RV8). The list must hold 89 files: the 69 at `1104a4f`, and the 20 that steps 3, 4, 5, 5c–5h, 6–10 including 6a–6d, 10a and 12k add. Steps 11a and 11b change two existing `Certificate` files, and add none.
   - **Expected:** 0 errors and 0 warnings in the ios and macos passes on both toolchains. The baseline gives exactly attempt 1's error.
   - Run the line-130 baseline separately on the compatible historical app set used by D-70 with the pre-fix controller, never by mixing that controller into the revised app. Extend stand-ins for the new UI, Keychain, path and lifecycle signatures. Type-check all Apple adapters, including steps 9b–9i, 11c, 12f1–12f2 and 18a–18b. No stand-in establishes persistence, SDK semantics or an actual interruption.
   - **The stand-in:** the SwiftUI stand-in gains `accessibilityIdentifier(_:)`, `Section(content:header:)` and `disabled(_:)`.
   - **What is type-checked only (changed, V7):** the Apple compatibility wrappers in C1.3's table. They are `ProofModel`'s wiring and callbacks; `ProofEvidenceEntry`; `ProofDeviceKeys` (12d); the trial-key helper and the provisioner's trial functions (11a, 11b), and `DesignBParameters`' verify-block observation (12g), against the `Security` stand-in, which gains `SecItemDelete` (RV3); the runner (12h); the controller (12i), against a `Network` stand-in whose `NWError` has `.tls`, `.posix` and `.dns`; `NWConnectionFrameChannel` (12j); and the shells of the mapping, the aggregator and the fetch evaluator (13–16c).
2. **[Linux-stand-in] The UI test file:** both variants of the XCTest stand-in, and both passes. The XCTest stand-in models `XCTAttachment.lifetime`, with the default `.deleteOnSuccess`.
3. **[Linux-run] Portable app behavior and the cross-check (changed, V7).** A temporary package, `x1/c1-<a>/app-portable/`, compiles a closed, compilable source set: byte-identical copies, checked against C1's manifest, of the final version of each file listed here. Its modules are `LisaCrypto`, `LisaSyncProtocol` and `LisaTrust` from the repository, with swift-crypto beneath `LisaCrypto`; nothing in it imports an Apple-only module.
   - **Unchanged since HEAD:** `ProofConnectionDeduplicator.swift`, `ProofNearbyConfiguration.swift`, `DesignAPSKSuites.swift`, `ProofStatus.swift`, `ProofFrame.swift`, `ProofFrameChannel.swift`, `ProofClockOffset.swift`, `ProofMonotonicClock.swift` (which imports only `Dispatch`), `LowercaseHexText.swift`, `ProofRoster.swift`, `ProofSetupText.swift`, `ProofDeviceCard.swift` and `ProofRunContext.swift`;
   - **as edited:** `ProbeCase.swift` (9a), `ProofCellCheck.swift` (5a), `ProofFaultInjection.swift` (5b), `ProofResultRecord.swift` (12), `ProofSessionReport.swift` (12a), `ProofTimedExchange.swift` (12e), and the final `ProofSessionAuthentication.swift` (16d) and `ProofSessionRefusal.swift` (16e);
   - **new:** `ProofRoundCondition.swift`, `ProofReadyPath.swift`, `ProofReconnectExercise.swift`, `ProofPermissionExercise.swift`, `ProofTrialRecovery.swift`, `ProofBundleFingerprint.swift`, `ProofEchoOutcome.swift`, `ProofRefusalEvidence.swift`, `ProofSessionIdentity.swift`, `ProofConnectionFault.swift`, `ProofSessionEnding.swift`, `ProofFrameReader.swift`, `ProofEvidenceOrigin.swift`, `ProofEvidenceItem.swift`, `ProofCellEvaluation.swift`, `ProofFetchEvaluation.swift`, `ProofObservationRecorder.swift` and `ProofSessionEvidence.swift`;
   - **F4 kit source:** add the exact final step 33 `VerifyBundleFingerprint.swift` alongside step 4 in the same scratch target. This makes 40 production sources, 39 from the app and one from the kit. Check both files against the authored versions before execution and bind their digests in the C1 manifest. No kit target import, source rewriting or new dependency;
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
   | Design B trust callback and listener wiring (12g, 12i) | Production step 10 reducer driven by raw lifecycle and trust observations, then the O27 sink. Only framework ordering and adapter wiring remain stand-in or owner work |
   | Controller readiness and extraction (12h–i) | Real `ProofReadyPath` and recorder with injected extraction, delivery, session handoff and close effects (O32) |
   | `SecureEnclaveTLSKey`, `ProofIdentityProvisioner` (11a, 11b) | none: a trial's identity and one-use pin enter as fixtures (O34) |
   | Network and Fetch producers, UI and recovery store | 6a–6d, 10a, step 9's typed facts and request gate, session mapping. Inject callbacks, path and journal effects at the adapter boundaries |
   Step 12c's intermediate `ProofSessionAuthentication`, whose old `run` still names `ProofTLSSessionFacts` and `ProofDeviceKeys`, isn't in this set; CR type-checks it at steps 12c–16c (CR item 5).

   **The set is closed (V7).** Keep portable facts independent of the Network, Keychain and SwiftUI adapters. Steps 3 and 5 are checked outside this closure in C1.1. The old `run` disappears at step 16d. A new or edited file that names one fails this package's compile. The fix moves that reference into a wrapper, or adds a portable file to the list, and is checked again; a stand-in never fills the gap here.

   The cases:
   - **O1–O4** (as revision 5): a build change, a nonce change, device-level reuse only for the matching installation and current check attempt, entries without an origin.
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
     - **O12, FAIL under `N1`, then PASS under `N2`,** Finish under `N2`: that local check PASS, with the `N1` entry set aside as "other nonce", and `decidedBy` naming the `N2` entry.
       - For a refusal FAIL the harness must still decide the design failed. Use N11 for ordinary cell recovery.
     - **O13, only identity fault evidence:** A's failed dial is inconclusive without its decisive evidence. B's bound local refusal awaits the presenter. Neither passes identity locally. Operation-key refusal is open and so is the cell. Pair in N17, N28 and Z3.
     - **O14, only an operation-key fault with explicit negative verdict:** that check passes. Identity and cell remain open.
     - **O15:** an eligible denial-attempt FAIL appears in all that device's applicable local snapshots. Another device, installation, check or build cannot contribute. A fresh cell nonce retains it. O36 and N31 exercise replacement.
     - **O16, a FAIL from the wrong endpoint:** four variants, one each with another case, condition, role or expected platform in its origin. Each is set aside as "wrong endpoint", the check stays open, and the cell isn't FAIL.
     - **O17, E-1 FAIL then PASS** for one subcase within attempt `a1`, then Finish: FAIL; and `decidedBy` names it.
     - **O18, the fault mapping:** `ProofFaultInjection.allCases`' `check` values are distinct where not `nil`, and both unenrolled checks are in `required(for:)` for A and B.
     - **O19, interrupted is not failed (new, J5),** through `ProofEchoOutcome` and the evaluator: under one nonce, an echo that ended "peer-closed" after 40 frames, then one that ended "done" after 100, give `100-frames-timed` PASS, with one interrupted entry listed. An echo that ended "done" after 40, or with `error: harness-role-conflict`, gives FAIL. A transport error after 40 frames is interrupted.
     - **O20, its own kind (new, J4):** an `unenrolled-operation-key-refused` entry captured under the `unenrolled-identity` fault is set aside as "wrong kind", and the check stays open.
     - **O21, the verdict outcomes, with the fault carried (L2, U2; corrected, V2),** through the real `ProofSessionAuthentication` over the in-memory pair, under `wrong-exporter-binding` and again under `unenrolled-operation-key`:
       - **the peer's real refusal:** `verdict [0]`, `peer-verdict-negative`, and PASS. The peer's report shows `transcript-signature-invalid` with the same attempt code;
       - **the channel closing before the peer's verdict:** `receive-interrupted`, deciding nothing. The peer's report may show its rejection, which corroborates nothing on its own;
       - **positive verdict despite injection** using a test peer that returns a positive verdict unconditionally, or a channel wrapper replacing the bad signature with a valid signature from the enrolled fixture signer over the correct transcript. In the latter fixture require both positive verdicts, authentication and no peer rejection. The faulting endpoint must record FAIL in either fixture. Do not expect the real verifier to accept an invalid signature.
       - **an unfaulted control:** both sides `peer-verdict-positive` and authenticated, and no rejection anywhere.
     - **O22, malformed verdicts (new, U2):** the wrapper replaces the peer's verdict with `verdict [2]`, with `verdict []`, or with a `hello` frame. The result is `malformed-verdict` or `unexpected-frame-<kind>`, and each decides nothing.
     - **O23, the oversize header both ways (changed, U3),** through the real `ProofTimedExchange` and `ProofFrameReader`:
       - a sender carrying the fault sends the header after its timed exchange, and the receiver's echo ends `oversize-header-refused-before-allocation`;
       - a receiver carrying it answers the first echo request with the header, and the sender's drive ends the same way, recording no timing (O29, V3);
       - each local refusal awaits peer evidence. Only the paired harness gives its receiving check PASS with the matching sent entry (N18, Z1);
       - with one direction only, the other record stays open, and so does the cell; ordinary timing alone leaves both open;
       - inject a complete frame on the sending endpoint’s receive queue after its oversize write, in each direction separately. The sender records the response and pairing fails the corresponding refusal check. Silence or close decides nothing.
     - **O24, an interruption after sending (new, U2):** the channel drops right after the sender's oversize header. The sender reports "ended after sending", the receiver reports no refusal, and nothing decides.
     - **O25, the fault a connection carried (new, U1):** a device configured with `unenrolled-operation-key` has an accepted, healthy session (enrolled keys, authenticated) and a dialed, faulted one (an explicit negative verdict), in both arrival orders.
       - `ProofConnectionFault` gives `none` for the first and `unenrolled-operation-key` for the second.
       - The check is PASS from the dialed session only; the healthy one decides nothing about it.
       - With only the healthy session, the check stays open, not FAIL.
       - The device is the cell's receiver and the faulted connection's initiator; nothing reads one role for the other.
     - **O26, the unenrolled identity, in the app (U2, V1, V2; changed, RV3):**
       - in Design B, the refusing device's verify-block observation (step 12g), bound to one inbound connection, gives its record an observed-refusal entry awaiting corroboration, carrying the refused one-use pin (O27, O34);
       - the faulting device's `.failed` report gives a listed injected-fault entry with the trial's ID and one-use pin, deciding nothing in the app, whether its error is `tls` or `transport`;
       - in Design A, a faulting device whose unenrolled-identity dial latched `.ready` and received the listener's frame, and was refused `unknown-peer` afterwards, gives FAIL. In Design B, the listening device's latched inbound trial connection does, its unrostered leaf read from it (O28; changed, CX2, CX3).
     - **O27, an observed refusal, carried through Finish (V2; changed, RV3):** a refusing device whose own connection carries `appliedFault: none` takes the actual O34 reducer output via `onIdentityRefused` for one-use pin `p1`, bound to inbound connection `c1`. Its record's `unenrolled-identity-refused` reads "awaiting corroboration" with `p1` and `c1`, through Finish and into its encoded export. The same call on a connection where that device itself carries a fault is set aside as "wrong kind". A healthy accepted session, authenticated, gives no observed refusal and decides nothing.
     - **O28, a latched `.ready` (V2, RV3; changed, CX2, CX3):**
       - **in Design A,** a dialed connection carrying `unenrolled-identity` that latched `.ready` (`readyLatchedAt`) and then received the listener's first frame (`peerFrameAt`) gives FAIL. That holds whether the exporter read throws (the frame is still read), the session layer refuses `unknown-peer`, the link drops, or a correct refusal follows under the same nonce. The same latch without the frame, as TLS False Start could give, is listed and leaves the check `inconclusive`;
       - **in Design B,** the listening device's accepted trial connection that latched `.ready` gives FAIL only with its unrostered leaf read from it; with the leaf unreadable, nothing is decided. The trial dial's own latch, alone, gives no FAIL, and is listed.
     - **O29, timing only from a completed exchange (new, V3),** through `ProofSessionEvidence` on the real `ProofTimedExchange`'s reports. A drive that ended by refusing the peer's oversize header gives no `100-frames-timed` entry, only its refusal, and the faulting receiver's echo gives none either. A completed drive gives PASS, and so does a drive that sent the header after its 100 frames; the echo that refused that header gives no timing entry. An echo that ended "done" after 40 frames (a test-only wrapper sends `done` early) gives FAIL.
     - **O30, Design A's identity attempt in the app (V1; changed, RV2):** a dial carrying `unenrolled-identity` that fails at the TLS layer before `.ready` gives a listed injected-fault entry, with its raw status and the configured identity's digest; the cell's identity check stays `inconclusive`, never PASS. A transport failure gives one with a transport ending. On the listening device, an inbound connection that failed at the TLS layer, its own `appliedFault` `none`, gives an observed entry with its raw status, for the probe only. None of them decides in the app, and no entry claims the listener rejected that identity.
     - **O31, the context before start (new, RV3):** the recorder's `beginConnection` captures the local ID, the network role, the applied fault and the origin before the connection starts; a configuration change afterwards alters none of them in that connection's reports. A device configured with `unenrolled-identity` accepts a healthy inbound connection: `appliedFault: none`, and its `.ready` is latched like every connection's, but decides nothing. In Design A only a faulted dial with the listener's frame decides; in Design B its leaf is rostered (changed, CX2).
     - **O32.** Execute 10a directly with real recorder and scripted channels. Observe the latch and frozen context before extraction. Succeed once with handoff and later refusal, then throw `exporterUnavailable` before handoff and deliver a canonical listener hello only afterwards. For an A identity dial require FAIL with that frame, inconclusive for timeout, closed channel, malformed or wrong frame, peer or token. Probe records the facts only. Include simultaneous healthy inbound readiness. Assert trace order, one reader, no authentication on extraction failure, one terminal and one close, and preserved extraction cause. Test cancellation before readiness and during fallback.
       - Combine the production 10a success handoff with actual portable authentication and timed drive and echo over paired in-memory channels. Cover valid completion, invalid signature, both oversize directions, role conflict, timeout before and after a completed header, late timer, Stop and deduplication cancellation. Trace no payload read after rejection, no direct session close before evidence capture, one physical cancel and one terminal, even if unblocking comes first. Check adapter routing structurally in C1.8 and reserve actual scheduling for A-28.
     - **O33, the case IDs in the app (new, RV1):** `ProofRunContext.hasValidCaseID` accepts `OV-NEAR-PROBE-A-01`, `-02`, `-03` and every cell ID the catalogue lists. It rejects `OV-NEAR-PROBE-A1`, revision 11's final component, and `OV-NEAR-PROBE-A-1`, a one-digit suffix. The correlated ID is `OV-NEAR-PROBE-A-01@sender`. The portable Finish path (`ProofCellEvaluation`, with this package's writer) writes the probe's record under that ID, and N24 imports that very file. The Results tab and the buttons themselves are owner-run (A-29).
     - **O34.** Drive step 10 with raw creation, admission, start, verify, end and replacement events. A sole handshake and readable rejection yield O27’s provisional association. Test no active connection, a competing arrival before or after a rejection during the generation, cancellation, stale generation, retired trial after a new trial begins, unreadable leaf, duplicate event, repeated consistent callback, conflicting leaf, acceptance and healthy unrelated traffic. A delayed old rejection cannot acquire the new token. A current valid event afterwards must still bind. Inject a wrong but readable pin and require the remote mismatch only in N28. Preserve the trial dial’s ID and one-use pin. No single candidate means no dial. Carry the files through N28/N34, both import orders, report and all X5 projections.
     - **O35:** feed 6a real terminal session reports with distinct codes, both actors in separate fixtures. Round-trip armed state through a fresh instance. A kill with owner action and different launch or an observed Wi-Fi cycle with restored condition reaches awaiting. Two Starts, Stop/Start, same-process kill, initial or unrelated path update, wrong peer, stale callback, no baseline or no action cannot advance to credit.
     - **O36:** exercise 6b in both input orders. Before the second input the result waits. Valid denial, blocked tick and manual start, visible state and restoration qualify. An actual retry during denial fails. Missing retry instrumentation stays open. Reopen while denied and deliver a cancelled timer.
     - **O37:** drive 6c with a fake item store and restart at each journal boundary. Exercise normal Stop, empty and unrelated sweeps, key-only and certificate-only orphans, failed re-query, surviving residue, duplicate labels and attempted deletion of enrolled or unrelated items. Only owned items are removed, partial evidence never qualifies. Require both items recovered and unchanged original identity for the positive fixture.
       - Pair O40 with this recovery. Both baseline saves before preparation, no ordinary Stop, witness waiting across termination, recovery under the original condition and separate successor close must all be observable. Drop each save in turn, interrupt persistence, kill before checkpoint, change the restored network and replace only the witness. An unsafe or incomplete state remains exportable. Require a proven deletion defect to remain visible beside any gap.
     - **O38:** step 12e's 100 indices plus sentinel produce 100 timed echoes. 99 plus sentinel and done fails. Opposite-openers retain the lower-ID session. Replacing the same opener earns no deduplication. A measured prohibited negotiated A suite fails before authentication, diagnostic plain PSK and absent suite facts do not.
     - **O39:** run step 9's request gate with scripted callbacks, clock and write spy. Reject wrong scope, expiry during connect, contradictory path and unsafe redirect before any affected write. Inject a second possible target after policy stop and require zero fallback dials. Encode normalized component facts for E5–E7.
     - **O40.** Execute 6d through Start, Repeat, Stop, Arm, restoration and interruption with frozen origins. Check no inferred or default physical success, no stale close on the next round, one interval per round per endpoint and no extra input per connection. Feed these files to N36.
       - Include Close baseline, Close round, Resume and Finish exercise. Verify preservation of the saved trial across a local condition close and a missing witness acknowledgment, and paired completion only through N32 and N36.
   - **F1–F4.** F1 supplies a macOS bundle, F2 flat iOS and iPadOS bundles. Use immutable synthetic Mach-O and fat headers, stub, debug dylib, nested framework, plist, identity, profile, ignored asset and signing resources. Hand-list the expected included paths. Use independent `sha256sum` digests on those files and the explicitly constructed D-78.2 byte stream as goldens. No test implementation of bundle discovery.
     - F3 varies the main executable, debug dylib preserving magic, identity, plist and profile separately. Each included change alters the digest, an ignored asset alone does not. A missing required file or unreadable input gives unavailable. Inject a failed read at the file boundary if permissions cannot reliably produce it.
     - F4 invokes both exact implementations twice on the **same** input tree for each variant. Verify fixture ID, paths and full input-byte manifest before and after, compare each result with its golden or expected unavailable state, then with each other. Retain both results and source and fixture digests. Mutate each implementation separately to skip the debug dylib and require its output to fail the unchanged golden while the other still matches. Then introduce that same omission in both as one explicitly paired control. Even though both agree, the golden must reject both. Substitute a tree and a source digest separately and require the proper input rejection before comparison. Only A-1 can settle real installation layout.
4. **[Linux-run] The identity script,** an adapted copy, with `uuidgen` mapped to the kernel's UUID source.
5. **[Linux-run] The harness regression tests,** in `x1/c1-<a>/harness/`, built from byte-identical copies of `LisaVerifyKit`. For commands, catalogue lookup and argument validation use the same CLI build as C1.6 on admissible fixture inputs. Drive synthetic measurements only through the underlying kit APIs. Use §9’s action checkpoints and current §11 scope rules throughout inherited fixtures.
   - Build C1.6’s CLI once and prepare the C1.7 Git stub for W8 with separate scenario roots before C1.5 in this attempt. Exercise the actual argument parser and production command handlers with injected kit storage and readers in a separate scratch target with the CLI’s dependencies, the same manifest-checked CLI files except `LisaVerifyCommand.swift` (the `@main`) and a test main dispatching the actual command types. C1.6 separately checks registration through the real executable. Keep K4–5 intact. Unless testing omissions, supply complete setup, current builds and installation checks including P21’s installed or launched evidence, matching round observations, both directions, device qualifications and checkpoints wherever needed. No positive test may silently bypass a gate by supplying the final verdict.
   - **E-2 and builds:**
     - **R1, R2, R3, R6:** as revision 5. Each fixture holds at most one build per device; any revision 5 fixture with two is rewritten to one (H6).
     - **R4:** a compile or link failure, or a FAIL self-check, gives FAIL.
     - **R5:** a second build for a device in the same run is refused, and the first stays.
     - **R7:** a failure outside compiling (signing) leaves E-2 "waiting", with its reason.
     - **B1, B3–B8:** as revision 5, with B4 using sanitized synthetic reproductions of §2’s rejected shapes. No owner files in the checks.
     - **B2 (H6; rewritten, L3):** a build is attached, which records its product's fingerprint. One byte of the product's payload (`LisaProof.debug.dylib`) is then changed, before the preflight. The preflight stops, naming the fingerprint recorded at attachment and the one it found; a self-check reporting the changed fingerprint is evidence mismatch; and no second build is accepted.
     - **B9:** a path-owned, independently hand-attached iPhone xcodebuild log with empty device fields binds through the invocation's `id`.
     - **B10:** an iPhone window export with empty device fields is recorded as blocked, with "start a new try and use x1-cli for this device", and the device takes no other build in that run.
     - **B11 (changed):** a failed xcodebuild log (exit 65, an `error:` in LisaProof's `SwiftCompile`, no identity line, no `.xctestrun`) with a matching finalized `x1-cli` receipt is recorded as an attributed compile failure, and E-2 is FAIL.
     - **B12 (changed; U5):** a window export ending "Build failed", whose paths name another try's folders or none, is recorded as a diagnostic with `attribution: unresolved`. E-2 waits with "an unattributed failed build", and a later build for that device in the run is refused.
     - **B13:** a failure whose only error is in signing is classified as outside compiling.
     - **B14 (H4; changed, U5):** the same failed xcodebuild log attached by hand, without a receipt, is `log-paths` if its paths name this try, and `unresolved` if they don't. A log at a receipt's canonical path, with a SHA-256 other than the recorded one, is refused (B22).
     - **B15 (J9, L3; changed, U5):** a failed window export (a link error after the identity script ran), whose paths name this run's checkout and this device's `--derived-data` folder, is `attribution: log-paths`, class compile or link, and E-2 FAIL. The same kind of log from a previous try, with the same commit and physical device but that try's worktree and folders, stays `unresolved`, and E-2 waits. A log whose identity line names another commit or device is refused.
     - **B16 (J7; layout spelled out, L3):** two fixture layouts, `dd/Build/Products/` and a per-project `dd/<name>/Build/Products/`. In each, `Build/Products/` holds `LisaProof_X1-iOS_iphoneos27.2-arm64.xctestrun`, and its configuration folder `Debug-iphoneos/` holds `LisaProof.app`; the Mac's fixture has `LisaProof_X1-macOS_macosx27.2-arm64.xctestrun` and `Debug/LisaProof.app`. `attach-build --derived-data` takes the `.app` from the log's `CodeSign` path and finds the one `.xctestrun` in its configuration folder's parent. It refuses a `.xctestrun` that sits only beside the `.app`, a log whose `CodeSign` path lies outside `--derived-data`, a `--derived-data` outside this try's device folder, a log naming no source under this run's checkout, and none or two `.xctestrun` files for the plan. It writes `paths.sh` with the product's path in single quotes, and refuses an existing `paths.sh`.
       - **CX44.** Use C1.5’s parsed step 39 handler and actual file writer on fresh synthetic trees. Start with Y15’s two registered tries and an unused matching build checkpoint for A’s iPhone. In separate equivalent fixtures vary only the same valid hand log’s location among A’s iPhone folder, B’s iPhone folder, A’s iPad folder and an unrelated folder outside both tries. Use fresh log names with no receipt and leave room for a misplaced script. Keep A’s checkout, DerivedData, action, product and destination consistent in each fresh tree. Generate the expected log bytes and digest for that tree before choosing the log location. Require acceptance, the expected attribution and digest, one spent checkpoint and exactly one new script at A’s verified iPhone path with the quoted A product and matching local success message. Trace actual create attempts. Compare directory membership, file identities and contents before and after, including the log, foreign trees and sentinels. No writes beside an external input.
       - With an external log, separately pre-create the canonical script, plant a dangling link there, or inject a write failure. Require refusal, no accepted success, no overwrite or fallback, retained diagnostics and no second build. With B15’s attributable compile failure and an existing script require E-2 FAIL and no script write. Run B22–24 and the interrupted-receipt controls unchanged.
     - **B17, identical sparse logs failing before compilation (new, U5):** a log that fails at package resolution, with no paths and no identity line.
       - Through `x1-cli`, with its receipt: `x1-cli`, a failure outside compiling, and E-2 waiting.
       - The same bytes attached by hand: `unresolved`, a failure outside compiling, and E-2 waiting with "unattributed".
     - **B18, identical sparse logs with a compile error (new, U5):** a log with a `SwiftCompile` error and only relative paths.
       - Through `x1-cli`: `x1-cli`, a compile failure, and E-2 FAIL.
       - By hand: `unresolved`, a compile failure, and E-2 waiting.

       The class is the same both ways; only the attribution differs.
     - **B19, a path-rich Mac log with no identity line (new, V5):** owned `log-paths`, destination the Mac, and its class from the content. With a compile error, the Mac's E-2 is FAIL. As a success, it is refused as an accepted build, and E-2 waits, with "no build identity".
     - **B20, an iPhone window log with no destination evidence (new, V5):** owned `log-paths`, destination unproven. It is blocked whatever its class, E-2 waits, and the iPhone takes no other build in the run.
     - **B21, a failure `x1-cli` recorded (V5; changed, RV5):** owned `x1-cli` through its finalized receipt, the receipt's destination, and its class from the content. A compile error gives E-2 FAIL; a signing failure waits.
     - **B22, tampering, checked first (V5; changed, RV5):** the log at a finalized receipt's canonical path, one byte changed after finalizing, whose own paths would tie it to this try, is refused as tampered, without `log-paths` being tried. E-2 waits.
     - **B23, duplicate bytes (new, RV5):** the iPhone's and the iPad's `x1-cli` builds both fail at package resolution, leaving byte-identical sparse logs at their own canonical paths. Each is owned by its own receipt, with its own destination, and neither attachment is refused, in either order. Both E-2 rows wait, as failures outside compiling.
     - **B24, a copied log (new, RV5):** the iPad's receipted log, copied to a new path in the iPhone's folder and attached for the iPhone, isn't owned by the iPad's receipt: judged by its own paths, it is `unresolved`. Attached for the iPad at the new path, it isn't owned either, and is refused as a second build for the iPad.
     - **B25, a receipt proves its destination (new, RV5):** an `x1-cli` iPhone build whose identity line has empty device fields, and whose xcodebuild printed no `Command line invocation:` line: destination proven by the receipt, `destinationSource: receipt`. With a compile error E-2 is FAIL; with a signing failure it waits.
     - **B26, conflicting evidence (new, RV5):** a receipt for the iPad with an identity line whose `device-sha256` is the iPhone's; a hand-attached xcodebuild log whose invocation `id` names the iPad and whose identity line names the iPhone; and `--device` naming a device other than the receipt's. Each is refused, "conflicting destination evidence", and E-2 waits.
     - **B27, a sparse success (new, RV5):** an `x1-cli` success whose log has the identity line (commit and action agreeing, device fields empty), but no `CodeSign` path and no invocation line. It is owned, its destination is the receipt's, and its class is success. The product is found under the receipt's DerivedData folder, and accepted with its fingerprint. The strict preflight, given `--device` with the receipt's iPhone, reaches `ready`, since its ninth check takes the receipt's destination (P20; changed, CX5). E-2 stays pending until the post-installation query matches and the self-check passes, and then reads PASS.
       - Include the successful exit, compile tasks and link triple. Through P20, T7, assumptions, report and the set, absent identity device fields and invocation are separately visible in scope. A matching invocation still uses receipt. A conflicting invocation fails binding. Missing identity line, multiple candidate products or a mismatched plist refuses success.
     - **B28, an interrupted receipt (new, CX5):** `x1-cli` opens the iPad's receipt and is killed during the build. The log at the receipted path, attached by hand, is refused; so is a copy of it at another path, and so is any other log for the iPad in this run. The iPad's E-2 waits, with "its `x1-cli` build never finished; start the next try", and the next try builds it. Another device's receipts are unaffected.

       B19–B28 are each traced through `attach-build`, `report`'s E-2 row and the device's serialized return (`builds[].build`).
     - **Q1, replaced (H6):** revision 5's "records stay credited after a rebuild" can't arise. Now: a record finished on a build that isn't the run's (§10.4's `b2e5`) is "not credited: not this run's build", A stray foreign import alone cannot change an existing qualification. Separately exercise a known replacement as T4, and the device's second build is refused.
     - **Q2, Q3:** as revision 5, with one build per device.
     - **Q4, a stale `.xctestrun`:** one from another folder, with the same plan, is refused. One from the same folder can't belong to another accepted build, because R5 refuses a second build. And no qualification ever comes from the `.xctestrun`: removing every runtime record of a build leaves it unqualified.
   - **Smoke (G1, G3):**
     - **S1–S3:** as revision 5.
     - **S4, the first run, in the real order:** a build accepted, then a preflight `ready`, then a smoke run passed. The run is accepted and the row reads "pending qualification". After P21’s installation comparison and matching self-check import, the row is PASS.
     - **S5, a crash after a green run:** a passed run, then a crashed run without attachments. The row is FAIL, with both runs listed.
     - **S6, a passing run whose attachments are missing,** as if their lifetime had been left at the default: classified as failed, with the reason "attachments missing on a passing run".
     - **S7, a crash after a green run, from the window (H4; changed, J8):** a recorded green bundle, then a crash bundle without attachments in the device's DerivedData. `read-xcresult` records the crash, `attribution: location`, and the row is FAIL.
     - **S8:** `read-xcresult` again records nothing ("nothing to record"). `--xcresult` with the green bundle's path is refused, "already recorded"; a copy of it elsewhere in the device's folders counts as recorded.
     - **S9:** `--xcresult` with a bundle outside the device's folders (another device's, or one from elsewhere) is refused, "unrelated bundle", and records nothing; so is a glob that matches two paths.
     - **S10, `x1-cli` with a failed test action (through step 49a's pipeline, J10):** a fake `test-without-building` exits 65 and leaves a failed bundle; the run is recorded `failed` before the pipeline stops.
     - **S11:** it exits 70 and leaves no bundle: `unresolved-tooling`, with the command line and status. The row reads "tooling failure, unresolved", not FAIL and not PASS, and coverage stays open.
     - **S12, read out of order (new, J8):** inject historical actions at the kit boundary as in S17. A crash bundle and a later green bundle, both unread: one `read-xcresult` records both, oldest first, and the row is FAIL. No order of reading loses the crash.
     - **S13, another build tested (new, J8):** a bundle in the device's DerivedData whose app-build attachment names another build is recorded as `mismatch`, and the row is "evidence mismatch", never PASS.
     - **S14, unread at the end (new, J8):** a recorded green run and an unread crash bundle: `report` and `export` show the row as "unread test action", with `unreadBundles = 1`, and coverage stays open.
     - **S15, no bundle (J8, L4; changed, U4):** `read-xcresult "$RUN" $CASE --no-bundle --observed "…"` records `unresolved-tooling` with `attribution: owner-observed`, its `reportedAt`, plan evidence `unavailable`, and the note, redacted and cut in the export. It is resolved by a passed run of the same build and device that is read from its own bundle (`app-build`), has its plan evidence matching, and whose bundle started after `reportedAt`. The unresolved record then names that run and its `startedAt` (`resolvedBy`), and the row is PASS once the build is qualified. An unresolved run after a passed one turns the row back to "tooling failure, unresolved" until a later pass resolves it.
     - **S16, a truncated bundle left on disk (L4; changed, U4):** a bundle cut short in the device's DerivedData is recorded once, as `unresolved-tooling`, `attribution: location`, plan evidence `unavailable`. Use §12.2. A start without identity supplies no resolver bound. Exercise ordinary attribution and explicit S19 reconciliation separately. A second `read-xcresult`, `report` and `export` don't list it as unread. A later attributed pass, started strictly after the applicable verified reference, resolves it as in S15. If the same bundle is later completed and reads whole, append and evaluate its readable successor.
     - **S17, an old green bundle read late (new, U4):**
       - a green bundle that started at `t1` lies unread;
       - at `t3` the owner reports a no-bundle action;
       - at `t4`, `read-xcresult` reads the `t1` bundle. It is recorded as a passed run, but doesn't resolve the report, since it started before `t3`, and the row stays "tooling failure, unresolved";
       - a pass started at `t5`, after `t3`, resolves it, and `resolvedBy` names it with `t5`.

       S17 injects out-of-order historical actions directly at the kit boundary, without issuing a second window intent. Inject the owner report as historical evidence as well. Resolution changes the timing link only. The row remains blocked by unexplained activity. Inject later adverse branches independently. A crash bundle started at `t6` then makes the row FAIL regardless, and a bundle of another build, evidence mismatch: their precedence stands.
     - **S18:** take S16 through X9 and a current final set. Without changing path, ID or byte lengths, let the reader now decode the old action. Pending ingestion reopens the row. Ingest crash, failure, plan or destination mismatch and clean pass variants separately. Each adverse variant blocks sign-off despite the later green run. A known mismatch in partial metadata never resolves. Repeat by CLI and window, including scans after reopening.
       - Test a complete authenticated original action becoming readable before any later run. Adjudicate directly under §12.2. Require no fabricated resolver. Repeat after a distinct later pass, preserving the former resolution link in history and denying direct success for missing attachments or contrary prior metadata.
     - **S19.** In a qualified fixture parse and dispatch §9.2 steps 7–8 including `--before-test`, discovery of a new truncated result with no start or action ID, `--reconcile-window-test` naming that checkpoint and confirmation, next checkpoint, strictly later pass, ingestion, restart, rescan and S18 variants. Check one incident, retained recovery bound, same build and no replacement build. Reject an old or altered path, two candidates, uncertain termination, a delayed unrelated action, earlier outstanding reservation, missing confirmation or a build intent. Refuse an equal-time resolver. No unrelated checkpoint is consumed.
       - At t1 checkpoint, t2 discover an artifact with plausible start but no identity, t3 re-read a previously accounted older green action, t4 explicitly confirm, t5 start a fresh checkpointed matching action, t6 decode the original. At t2–3 no reference exists. The older green action is no new inventory candidate. Try an equal-time comparator separately. Only the t5 action resolves the still-incomplete incident. At t6 retain the t4 floor, discovery, metadata and history. Fork S18 outcomes, including inconsistent association. Assert links and times in X9.
     - **S20.** Cross a prior valid pass and a second independently checkpointed green result with exactly one §12.2 contradiction in both orders. Include wrong plan, wrong configuration, selected runner, required selection, build or destination, missing then contradictory fields, partial and late reads, and combined crash and mismatch. Assert all reasons, failure precedence, no resolution by mismatch, blocked coverage and identical verdicts through serialized returns.
   - **Provenance:** **O5** as revision 5.
   - **N-1 (G7):**
     - **N1–N8:** retain revision 5's coverage with N1's A alone undecided and N4 reversed to nine B passes beside one failed A cell (N19). N2, N5 and N8 reject invalid endpoints before credit. N3 covers ordinary evidence only. N6 distinguishes missing from failed. N7's positive shared-session control uses a complete B cell. Its negative corrupts the designated timing association while preserving peer and exercise matches. Require mismatch, not zero shared codes. Test genuinely disjoint records separately in T3.
     - **Positive fixture convention:** for all whole-cell PASS expectations use Design B, a catalogue-issued nonce, qualified matching installations, actual conditions throughout each round, both Finish records and both evidence streams, healthy shared timing and peer IDs, every required check including matched reconnections, device permissions, both paired identity and header directions, deduplication and no standing failure. Nine-pass eligibility examples also include A-27 on all devices. A positive check alone never implies a role or cell PASS.
     - **N9, PASS then FAIL** for one role, within one nonce: FAIL.
     - **N10, FAIL then PASS** within one nonce: FAIL.
     - **N11:** an ordinary short completed echo fails B under one nonce. Under the next, the complete B fixture passes. The old nonce is listed. Repeat with A and assert timing PASS alone with identity inconclusive.
     - **N12, a FAIL from the wrong platform (new, J4):** on `MI-03` (pair `mac,iphone`), a claimed FAIL record from the iPad as receiver is "not credited: wrong endpoint", and the cell isn't FAIL.
     - **N13:** a FAIL record for another condition or design, or whose harness role isn't its role: the same.
     - **N14, a local FAIL without a shared session (new, J4):** the sender's credited, independently decisive endpoint-matching FAIL (A faulted latch and valid listener hello), with no receiver record, or with one sharing no session code: the cell is FAIL.
     - **N15.** On independent identical setup-complete fixtures with qualified endpoints, accept `pair-session OV-NEAR-MI-01 --design B --run "$RUN" --devices mac,iphone --condition shared-wifi` and catalogue defaults. Change only `--devices mac,ipad` (also qualify the iPad). Require step 29’s exact diagnostic and unchanged issuance journal and current nonce, allowing only mandatory provenance sampling. Independently forge matching session and records with that wrong pair and require exclusion at credit.
     - **N16.** Repeat N15 changing only `--condition no-internet`. Assert the same precise guard, unchanged issuance and independent rejection of forged session and records. Separately reject malformed imports before credit. N36 challenges correct labels with wrong actual conditions.
     - **N17, a corroborated identity refusal (U2, V2; changed, RV3):** in `MI-01` (B), the iPhone's bound observed-refusal entry for one-use pin `p1`, with the Mac's trial entry presenting `p1` under the same nonce: the iPhone's check is PASS.
       - With `p2` presented, no presented entry, or the presenting entry from another trial, nonce or cell, it is open, "uncorroborated". After such an open attempt, a later correct, matching trial under the same nonce passes it.
       - After the iPhone's inbound trial connection latched `.ready`, its unrostered leaf read from it, the check is FAIL, and stays so whatever refusal follows. The Mac's trial dial latching `.ready` alone, beside the iPhone's bound rejection, still gives PASS.
       - A Mac TLS error with no refusing entry on the iPhone decides nothing.
     - **N18, both oversize directions (new, U3):** each record's `oversize-header-refused` is PASS from its own refusal, corroborated by the peer's "sent" entry in the same session. If the iPhone never sent the header, the Mac's record is open and the cell `waiting`. A refusal in a session where the peer's record shows nothing sent is "uncorroborated".
     - **N19, one design passes, the other fails decisively (V4; changed, RV2, RV4):** Design B passes all nine cells, with every corroboration and both oversize directions. Design A has N26's decisive failure in `MI-01`, its other cells unrun. Design A is failed, B eligible, missing sweep disclosed and selection open. Neither coverage nor adoption follows.
     - **N20.** Two partial designs with decisive failures require redesign without conclusion. Give both complete sweeps with standing failures and require a concluded negative finding. No adoption in either case.
     - **N21, an inconclusive cell (V4; changed, RV2):** Design B passes eight cells, and `IP-03` is uncorroborated, its trial's listener observation missing. That cell stays open, Design B undecided, N-1 not concluded, and X1 open; nothing turns the cell into a pass or a failure. Likewise, a Design A cell whose identity check is `inconclusive` stays open.
     - **N22, decisive or supersedable (new, V4):** in B, a `100-frames-timed` FAIL under `N1`, then a pass under `N2`: superseded, and the cell passes. A decisive `oversize-header-refused` FAIL under `N1`, then a pass under `N2`: the design stays failed.
     - **N23, the probe's outcomes (V1; changed, RV2),** from synthetic `OV-NEAR-PROBE-A-01`–`-03` entries:
       - actual installed lists verified and every count met, A-01's outbound and inbound status sets each disjoint from A-02's on the same end, and every A-03 connection authenticated: `diagnostic-pattern-observed`;
       - an A-01 dial with `readyLatchedAt`: `tls-completed-unenrolled`, even when counts are short, subject to D-79.13–14. Exclude stale or wrongly scoped latches and preserve them in diagnostics, and so is an accepted A-01 connection that latched `.ready` (CX2);
       - an A-02 connection that latched `.ready` and then failed at the TLS layer: not counted as a failure before `.ready`, and with it short, the outcome is `inconclusive` (CX2);
       - A-02 with only transport errors on one end, with no inbound observations, or with three entries that are one connection exported three times: `inconclusive`. So is an A-03 connection that failed, and an A-01 status that also occurs in A-02;
       - a case without its issued nonce, or with one device's Finish record missing: `waiting`;
       - under every outcome, no real cell's verdict changes, no probe record is credited, and nothing is reported for the iPad or another condition. A Design A cell's identity check stays `inconclusive`, or FAIL on a latched `.ready` with the listener's frame.
     - **N24, the probe IDs through the harness (new, RV1):**
       - `VerifyCaseID` accepts `OV-NEAR-PROBE-A-01`, `-02` and `-03`, and rejects `OV-NEAR-PROBE-A1` and `OV-NEAR-PROBE-A-1`;
       - the catalogue loads without trapping and holds the three, `paired`, `diagnosticProbe`, with pairing `mac,iphone` and `shared-wifi`;
       - `guide` prints each;
       - on the qualified C1.5 fixture `pair-session <probe> --run "$RUN" --design A` issues each its own nonce with `--design A` and prints each device's fault and suites. It refuses `--design B`, `--devices mac,ipad`, and both invalid IDs;
       - `import-diagnostics` takes a record of `OV-NEAR-PROBE-A-01@sender`, and refuses one of `OV-NEAR-PROBE-A1@sender` or `OV-NEAR-PROBE-A-1@receiver` as an invalid case ID, writing nothing;
       - `run --mode device --session X1 --try <registered-unclaimed-folder>` selects the three, and `report` lists them in the probe section only, never as cells, with coverage unaffected.
     - **N25, the probe's counting (new, RV2):** three connections per direction per device per case, exported in two overlapping evidence files, then imported, imported again, and imported in reverse order, count three, not six, every time. Two distinct connections in a direction leave that case `inconclusive` once both Finish records are in. A-02's transport errors and the other device's entries don't count toward a device.
     - **N26, a decisive failure across nonces (new, RV4):** in `MI-01` (A), nonce `N1`'s record shows the Mac's faulted dial latching `.ready` and then receiving the iPhone's frame. A retry issues `N2`, and `N2`'s records, including a timing PASS with identity inconclusive, are imported first; `N1`'s record is imported after them. Design A is failed and the cell FAIL. Importing everything again, reopening the store, and importing in reverse order give the same verdict. So do `N1`'s variants in which the exporter read throws and the frame is still read, the connection drops after the frame, or the iPhone has no record under `N1`. With the latch but no frame, or without `N1`'s acceptance evidence, Design A is undecided (changed, CX2).
     - **N27, never credited (new, RV4):** N26's latch under a nonce absent from `pair-sessions.jsonl`; under the probe case `OV-NEAR-PROBE-A-01`; on the iPad's record for `MI-01`, a wrong endpoint; or from an unqualified build. None decides a real cell, and Design A stays undecided.
     - **N28, Design B's trial matching (new, RV3):**
       - a bound refusal of one-use pin `p1`, matched by the faulting device's single trial presenting `p1`: PASS;
       - `p1` presented in two trials, or by both devices: both uncorroborated;
       - an ambiguous callback, or a competing inbound arrival even if refused immediately: uncorroborated;
       - the listener's or the faulting device's observation missing: uncorroborated;
       - the listener's inbound trial connection latching `.ready`, its unrostered leaf read from it: FAIL, decisive. The trial dial alone latching `.ready`, beside the listener's bound rejection: PASS, with the dial's latch listed;
       - **the counterexample (CX3):** the trial dial never arrives, and the listener's only inbound connection, unrelated and enrolled, latches `.ready` with an unreadable leaf. No FAIL is recorded, and the check stays uncorroborated;
       - an entry without connection context: set aside for credit, "no connection context" (CX3), retaining any disqualifying generation facts;
       - the same entries exported twice: counted once, by local connection ID.
     - **N29, an ordinary FAIL at closeout (new, CX4):**
       - Design A's `OV-NEAR-MI-01` holds a credited `100-frames-timed` FAIL under its current nonce when the returns are exported, with no decisive failure and both sweeps fully exercised, and Design B passes all nine. Design A is failed, Design B is eligible and recommended (`one eligible`); N-1 is concluded, in `report` and every return;
       - the same FAIL superseded before the export by a new nonce, under which the cell's identity check is `inconclusive`: Design A is undecided, and the selection `open`;
       - a prior set's declaration cannot alter these decisions. Further evidence supersedes that set.
     - **N30:** O35 through paired import. Each trigger credits both roles once. Missing peer, reused session, one-sided arm, wrong actor, substituted build, device, role, condition, nonce or stale completion stays open. Only the correctly joined successor qualifies. Check partial and reversed imports.
     - **N31:** project one device’s denial FAIL onto two completed B cells and an exercised A cell. Issue a fresh cell nonce on one B cell. Its role still requires the same permission check and fresh cell evidence. With new denial issuance the permission check waits everywhere. After correction the untouched B cell returns to PASS from its existing Finish. The retried cell still needs its own inputs and A remains inconclusive on identity. Check prompt history and unrelated devices, and separately retain a decisive refusal. Old aggregate-only evidence with missing inputs stays open.
     - **N32:** with nine otherwise passing B cells, withhold one device’s cleanup or supply O37’s partial variants, lost or replaced enrolled certificate/key, changed pin or a successful session under replacement. B cannot be eligible. Separately use partial sweeps of ordinary cells with just one presentation, or reuse the same pin in two required trials. Check the count or reuse rule directly. Missing or invalid corroboration leaves the corresponding incomplete cells open. Add an independent decisive FAIL and require failed. With complete clean diagnostics and distinct corroborated trials B is eligible. No diagnostic increments ordinary counts.
       - Use the paired O37/O40 files. Remove each baseline or successor closure, the actor acknowledgment or the witness restoration separately. Include a false acknowledgment beside valid cleanup and a proven defect beside missing condition evidence. Only intact current pairs allow qualification. Repeat under a fresh ID with a clean history and separately with a prior confirmed defect.
     - **N33:** seed valid finished A-01 and A-02 controls on both devices. Issue A-03 once per fixture, complete repeated authenticated terminal rounds under that nonce. Idle ticks alone cannot increase counts. In another fixture stop short and import both Finishes for inconclusive. Empty actual suite sets cannot evidence the disjoint control. In a separate variant give A-01 a latch to retain confirmation priority.
       - Give each direction one otherwise valid connection in each of four rounds. Omit Mac closure in round one and iPhone closure in round two. Each side shows three candidates, only two per direction count jointly. Restore matching proof via a previously saved late record or another bounded round. Accept multiple distinct qualifying connections in one round. Test an excluded terminal on one side, early qualified latch without full counts, six rounds short, stall, Finish short, allowed rerun, duplicate and delayed exports. A-03 authentication stays independent of refusal statuses. N25 and N36 use the same fixtures.
     - **N34:** import overlapping results first, evidence first, duplicates and reopened stores for N30–N33 and Z3. Join separate latch, leaf, frame and terminal fragments without double counting. Omit a referenced event, inject mixed lines or conflict on one ID. No unsupported credit or loss of a proven failure. Omit only a referenced competition event or retirement from an otherwise complete listener history. Require no credit until complete, then reject the competing variant. Inject a late callback after the listener generation changes. It cannot bind to the new trial.
     - **N35.** Issue and qualify I1 then I2. Reverse import of their checks and dependent evidence, replay duplicates, reopen, insert different markers for one token or sequence conflicts, repeat same-install check and ordinary relaunch, and leave I2 pending. Only unambiguous current bindings can qualify. Check both roles, witness-only A-27 invalidation, FETCH, permissions, prompt history, recovery continuity and supersession of a published set. Late proven I1 violations persist.
       - From a current I1 set, issue I2. Require immediate staleness, dependent invalidations and pending smoke qualification. Use separate variants with no installed read, a conflicting read, or a matching read that releases the token followed by two different markers for I2. In each import I1 success last. Also inject the two-marker conflict beside missing or contrary reads at the import boundary without asking the UI to disclose a withheld token. Only I2 is current. Recover a disputed binding explicitly with I3 and complete new installation checks. Contrast a conflicting sequence requiring a fresh try. In a separate branch add attributed historical product failure and require effective FAIL despite current matching observations. Test both orders and reopened stores.
     - **N36.** With valid labels and otherwise passing B evidence, vary one endpoint’s actual observation through wrong, conflicting, missing, stale round, changed direction, unplanned rejoin and unknown. Reject positive credit for each affected exercise. Accept a documented intentional Wi-Fi gap only with both original conditions restored and a distinct authenticated successor. Repeat with independent adverse evidence and retain it.
     - **N37.** Compare N19, N20, N29 and X12. Remove one exercise while retaining two Finishes and require an incomplete sweep. A complete but unobservable A alongside eligible B remains open. Check A priority only on abstract decision inputs. Keep §1.13 exception examples as policy comparisons outside executable acceptance.
   - **E-1 (G7):**
     - **E1, two platforms only:** waiting.
     - **E2, PASS then FAIL** within one attempt: FAIL.
     - **E3, FAIL then PASS** within one attempt: FAIL.
     - **E4.** Retry after invalid VPN setup or reader uncertainty. The ordinary deficit is superseded by qualified success. E8 covers a product violation.
     - **E5:** O39 through both imports, report and all return scopes. Qualify 08 by scoped success or a demonstrated mismatch stopped before writing, including an evidenced policy stop before dialing. Zero-hop offline, Wi-Fi alone, disconnected VPN, wrong device or stale observation, timeout or outage stay open with distinct causes. Unsafe continuation or wrong interface used on a redirect fails. Retry invalid setup under a new issued attempt and qualify it.
     - **E6:** for each 01–07 subcase run §12.5's exact positive shape, then substitute another input with the same outcome, omit one relevant setup/owner fact, and inject a prohibited dial or write. Require open for substitutions or omissions and FAIL for measured violations. Include expired evidence and query-bearing Location canaries.
     - **E7:** 09 with complete positive capabilities passes with SDK yes or no. An empty report, vacuous answers, wrong-attempt control or unmeasured premise stays open. A demonstrated capability violation fails. Preserve runtime and SDK observations independently.
       - Run §9.3’s SDK block in a scratch shell with a PATH-local `xcrun` stub and synthetic headers for failed path lookup, empty output, missing headers, successful no-match and actual declaration in the fixture. Trace `grep` through a wrapper invoking the real search, also injecting a read error for one variant. Check the distinct status outputs. On failed lookup the search must never run. Compare every required app subcase ID to the exact step 53 inventory.
     - **E8.** Confirm a prohibited 02 dial, write or controlled 09 capability breach on I1. Supply later PASS or empty issuance, then reinstall. Preserve the platform block independently of latest status through reverse order, duplicates, restart, report and all scopes. Drop Finish but preserve the attributed operation. Break attribution separately and require uncertainty. Exercise a readable sibling finding and an inaccessible earlier try, and show completed negative coverage with the block still present.
       - On the otherwise complete X6 baseline compare fully measured 02 and controlled 09 negatives with siblings omitting just the redirect or SDK observation. All four block release. Only the first two complete coverage. Withhold another 02 subcase independently. Retry with one ordinary result, an empty issuance and a new installation. Missing current work stays explicit. A late attributable breach beside a fully measured passing retry changes effective verdict and release state without removing its measurements. Never repeat unsafe behavior on real devices.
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
     - **P20, a receipt's destination (new, CX5):** B27's iPhone build is `ready` with `--device` naming the receipt's iPhone and a profile listing it explicitly. With `--device` naming the iPad, it `stops`: "conflicting destination evidence".
     - **P21.** Through step 42’s parser and kit effects, use checked synthetic tool results for both mobile cases. Test a unique exact ID with independent short and build values, documented single-version variants, both fields, swapped values and each field wrong. Exercise an unrelated ID only, a contradictory attributed ID, two candidates, another provisioned target, wrong requested destination (zero query), locked, disconnected, malformed, empty, unsupported and valid-looking output with a nonzero status. Require D-78.8’s distinctions. Pair a passing self-check with contrary metadata, matching metadata with a changed fingerprint, retry after transient unavailability, missing app after match followed by an ineligible reread, explicit install confirmation without test history on that issuance, replacement and later test invalidation. On Mac substitute another launched path or plist and require mismatch. Place unrelated-app and raw path canaries in the inputs and inspect logs and all X5 scopes. Exercise without previous E-2 success.
     - **Y15.** Dispatch real parsed initial, tests-only and interrupted-recovery commands through 49a with two valid kit tries and traced tools. Success uses the recorded try only. Cross both ways with proper current checkout and fresh destination on each side. Vary an empty unrelated folder, alias, symlink, missing foreign device folder, wrong stored ID, ledger association, inherited home, current checkout and recorded roots separately. Isolate the wrong-folder case even with a spare build or valid pending test on the correct run. Require the precise binding refusal, no action calls, confirmation, directories, reservations, receipts, logs, bundles, failure marker or consumption. Compare both trees and journals except permitted lock and provenance facts. Distinguish a clean recorded root with a wrong caller from a real HEAD mismatch on the recorded root, which 36 retains. In the former case reactivate correctly and succeed. Repeat for window preparation. Verify the real CLI refuses mismatches in C1.7 before Apple tools are needed.
       - Reuse the B16 attachment fixture to distinguish a valid external input from an invalid output binding. Redirect the device directory to B before admission, then separately change its binding after admission just before creation. Require the binding or revalidation refusal at the intended boundary, no redirected write or instruction to source a script, unchanged foreign directories and the checkpoint respectively outstanding or spent. Preserve the reservation in both cases. Check the CLI uses the same accepted path and a tests-only retry leaves the script intact.
   - **The commit:** **M1** and **K1–K3**, as revision 5.
   - **The return (G8):**
     - **X1–X4:** retain the privacy and canary cases. X4 checks every applicable §11 field in the run return, only in-scope fields and common verdicts in each device return, with explicit unavailable facts. Use one synthetic §12.7 publication.
     - **X5, the full serialized output (G8; changed, RV7)** of all four exports, made in one closeout by the kit from a complete synthetic X1 run. Every sensitive field is populated: device and peer IDs, session codes, nonces (a decisive failure's included), attempts, local connection IDs, trial IDs, one-use pins and pin digests, account paths, the team, signing identities and the bundle ID. A pin digest is also written into a check's free text, raw, in base64 and as `sha256:<hex>`. Then:
       - none of those values survives in any of the four, in a structured field, a nested one or free text;
       - within each export, one value has one alias everywhere, across `results[]` and `x1`. The Mac's return and the run's return, projected from the same snapshot, draw fresh maps;
       - each device-scoped export holds only its own device's builds, records, roles, platform, probe connections and trials;
       - digest substitutions are stable within an export;
       - a session code and a nonce written into an `observed` text come out under the same alias as in the structured fields (CX7);
       - numeric TLS statuses and counts are present, and so are each corroborated check's outcome and evidence kind.
     - **X6, isolated coverage.** Start each variant from a fresh copy of a real kit baseline with complete setup, provenance, current installations, three qualified smoke rows, all 27 FETCH assessments fully positive, the diagnostic A-01 trigger with full control histories and a real confirmation inconclusive on identity, N29’s fully exercised A with a standing short timing failure and only the identity limitation unresolved, and nine fully qualified B passes including A-27. Require `coverage.complete = true`. Compute from events through the evaluator, report and scoped projections.
       - Remove only one platform’s otherwise positive FETCH Finish. Keep all raw observations, so measurement is complete but the latest decision waits (§12.4). Require exactly this open platform and cause. The single decision predicate in §12.6 must be necessary for rejection. Case roll-ups cannot mask deleting it.
       - Use E8’s completely measured negative sibling and remove one independent observation while effective FAIL, latest FAIL and the platform block stay fixed. The observation-completeness guard alone must detect that gap. In a separate positive branch remove a subcase and check the resulting reasons.
       - Correct only A’s timing with the complete current replacement fixture. A becomes undecided with both sweeps complete. Separately retain the A failure and omit another A exercise, then vary one actual-condition closure. Require the precise sweep gaps. Use N35 for the cascading pending-installation case and S14, S19 and S20 for unread, pending and mismatched smoke. Assert all expected secondary invalidations. Do not claim isolation where guards overlap.
       - Compare unchanged decisions and exact open reasons, then restore each pristine control independently. Use diagnostic projections when a final set is forbidden. Never fabricate an A identity pass or authorize an exception.
     - **W1, a test plan changed** between `attach-build` and `read-xcresult`, then restored before export: the watch records show the change, even though `cleanAtExport` is true.
     - **W2, a generation from a dirty tree** is recorded as such.
     - **W3, edit, use, restore (H5, J11; changed, U6),** in three variants:
       - **the build:** the plan's targets are edited after the window pre-build checkpoint, the build is made from it, and the plan is restored before `attach-build`. Every sample is clean, and the build's `targets` reads `differs`;
       - **the test action:** the plan's name is edited after the window pre-test checkpoint, a smoke run is made, and the plan is restored before `read-xcresult`. Every sample is clean, and the run's `name` reads `differs`;
       - **an option, name and targets kept (new):** the plan's test timeout allowance is changed after the window pre-test checkpoint, a smoke run is made, and the plan is restored before `read-xcresult`. Every sample is clean, and every compared property `matches`. The return states that the artifacts don't establish the plan's options, and claims nothing about this one.

       In the first two, §18.2 item 2 fails. In the third, it rests on the samples and the owner's declaration, as §18.2 says.
     - **W4:** a final request without a fresh declaration or after repair is refused. Single diagnostics carry the known repair history, or unavailable. Correct a previous negative declaration to `repaired` after restoring a transient edit, interrupt export, reopen and attempt downgrade. The correction persists and §18.2 fails.
     - **W5, expanded variables (new, V5):** a `.xctestrun` whose `LISA_PROOF_COMMIT` holds the run's commit, or the literal `$(LISA_PROOF_COMMIT)`: `matches`, the second recorded as "expanded at run time". Another commit: `differs`. A key the plan doesn't name is ignored.
     - **W6, the tested app (new, V5):** `UITargetAppPath` `__TESTROOT__/Debug-iphoneos/LisaProof.app`, resolved against the `.xctestrun`'s folder, equals the attached product: `matches`. Pointing at another folder's product: `differs`.
     - **W7, the expected smoke methods (new, V5):** a bundle that ran exactly the methods `ProofSmokeUITests.swift` declares at the run commit, written with or without a trailing `()`: `matches`. One missing, or one extra: `differs`.
     - **W8:** compare stable clean A with clean A → B → A using identical plans and different source. Sample B independently at generation, window checkpoint, attachment, preflight, CLI build boundaries and closeout. Vary missing HEAD, wrong root, failed status, stale setting, restored plan and a masking environment override. Every observed discrepancy bars sign-off even after restoration. Retain diagnostics. A wholly unsampled switch is explicitly outside the claim.
     - **W9:** reject early standalone `not-repaired`. Publish a clean set, repeat a no-change report and duplicate import, then start further testing, discover a bundle or import new evidence. Only relevant activity stales the declaration. Require a fresh set with fresh declaration. An interrupted set supplies none.
     - **A1, the sheet's assumptions:** S-1–S-5 each get a disposition, derived where the evidence allows, otherwise from `assumption`, otherwise "not reached".
     - **A2, a manual "not held" (H5):** S-3 recorded with a 600-character `--observed` is refused; with 450 characters holding a path, a device ID and a 40-hexadecimal string, the export's `observation` is at most 280 characters, `truncated: true`, and holds none of the three.
     - **A3, disagreeing dispositions (new, J11):** S-3 derived as held, and recorded by hand as not held: "not held", with both shown.
     - **A4:** execute step 46’s manual failure form independently for S-1 and S-3, then held, contradictory derived evidence, missing input and a plain `observe` note. Verify provenance and precedence in report and returns. A window boundary without a confirmed replacement cannot derive S-1.
     - **X7, the try ledger (H5, L6; changed, U8):** a ledger holding five invocations:
       - try 1, failed at `xcodegen` after its run was created;
       - try 2, failed at `git worktree add`, before any run;
       - try 3, initialized at another commit;
       - a second invocation for try 1, refused at `mkdir`;
       - try 4, the current run.

       `x1.tryLedger` lists all five, root-wide, with try 3's commit aliased: try 1 with its failed step and its run, try 2 with its failed step and no run, and the refused invocation apart from try 1's. `x1.otherTries` lists try 1's run only, the one other initialized run at this commit, with no builds.
     - **X8, registration read from the run (J7, L6, U7; changed, V6):** `export` finds the ledger from the run's recorded try folder, without `--try-root`. `x1.setup.complete` is exactly `setupComplete`: with any one of its five facts taken away (Y10), the return is diagnostic and every X1 evidence writer refuses the run; with all five, both recognize complete setup while §12.7 still checks publication independently (changed, RV6).
       - A run whose invocation that ledger doesn't hold, or whose ledger is gone, exports as a diagnostic return with `registration: unverified`.
       - One whose ledger lacks its `run` entry exports with `ledgerRunEntry: missing`.

       Neither supports the sign-off.
     - **X9.** For S15 and S16 separately run otherwise qualifying checkpointed fixtures including S19 when needed. For the distinct resolver path require §18.2 items 2 and 4, resolver index and strictly later start, incident attribution, unavailable fields, reference kind and time and stable in-scope aliases. Separately serialize S17’s injected chronology for inspection only. Require a visible checkpoint gap and no sign-off. Fork the valid fixtures for S18 and S20. A changed or newly readable artifact supersedes the set upon detection. Adverse evidence blocks sign-off even after ingestion.
       - Check the direct successor branch with no later action and the independent later-pass branch, including a partial start without identity. Validate reference origin, history, direct adjudication and distinct-action links in every applicable projection.
     - **X10, direct and unfinished runs (L6; changed, U8):**
       - `run --mode device --case OV-APPLE-X1-02` without `--try` is refused and writes nothing, so no run exists.
       - A run whose setup failed at `xcodegen` refuses `attach-build`, `import-diagnostics` and `observe` ("setup didn't finish"). It exports by §9.5's diagnostic line, without `env.sh` or a repair disposition, as `x1.setup.complete` false, with its failed step, `repairDisposition: unavailable`, no builds, and every fact it lacks `unavailable`, never `false` or empty. §18.2 rejects it.
       - A non-X1 run's `import-diagnostics` and `observe` behave as today.
     - **X11, Design A failed and Design B eligible, selection open (new, RV4, RV7),** T10's run (§10.10):
       - A-01 latched `.ready`, and `OV-NEAR-MI-01` (A) reproduced it under `N1`, with the iPhone's frame on that connection, its record imported after the retry `N2`'s passing timing check and inconclusive identity; Design A's other eight cells are unrun;
       - Design B passes all nine cells, with every corroboration and both oversize directions, both reconnections, permissions and A-27 qualifications.

       `report` and all four serialized returns give `x1.n1.designs.A.decision = "failed"`, Design A's eight unrun cells listed as `not run` and blocking conclusion, `B.decision = "eligible"`, and `x1.n1.selection = {concluded: false, outcome: "open"}`: the verdict is computed once (D-79 item 7). `decisiveFailure` names, by alias, the `N1` that the same export's `results[]` uses, in the run's, the Mac's and the iPhone's returns. The iPad's return gives its cell, design, role and check, with `nonce: "out of scope"`, and no other device's record (changed, CX7). The same holds with the files imported in reverse order, imported twice, and after reopening the store. Every sensitive field of this run is populated, and each of the four returns also passes X5's checks: nested values, free text, device scope, fresh maps and stable digests.
     - **X12, the open case (new, RV4, RV7):** X11 without `OV-NEAR-MI-01`'s failing record **and** its raw decisive evidence gives Design A `undecided`, `selection.outcome = "open"` and `x1.coverage.complete` false, and leaves §18.2 item 5 unmet, in `report` and all four returns. With a decisive failure in each design instead, the outcome is `both failed: redesign to the owner`. Each of these returns also passes X5's checks.
     - **X13:** inject failure after file two, immediately before publication and after rename before recording success. Reject existing destinations including empty directories and symlinks. Race two finalizers and a late FAIL import. Verify serialization, no mixed set, no overwrites, invalidation after the import and recovery in a fresh directory. Change HEAD, sibling metadata or bundle contents/readability between scans. Refuse publication on detected drift.
     - **X14:** validate the four successful files, then swap one from another set, repeat or omit a scope, substitute a diagnostic, change verdict, commit or bytes, and leak each new sensitive value in turn. Require rejection. Check scoped details and independent alias allocation, including equal-looking aliases from different maps. Verify diagnostic recovery for missing setup, provenance failure and repair. Run X13–X14 through the kit, with actual separate-process lock contenders and injected publication failures. Real Mac publication remains A-33.
     - **X12 control:** remove just the historical aggregate, retain the eligible, same-connection latch and frame and require failure. A missing positive Finish never removes a proven violation.
     - **X15.** Trace calls below destination reservations on the actual adapter interface. Use disposable empty, populated, internal link and dangling targets. Inject replacement of an empty target, merge, link traversal, wrong error, unsupported volume, skipped call, changed volume and absent or stale local confirmation. Require failure or unavailable with no current set. A synthetic success must still need post-publication validation. Only A-33 settles Mac behavior.
       - Reject a set destination under the other Y15 try before any control, reservation or output. Take an intact confirmed set through repeated report and final share checks. Independently add a fifth file, a hidden file, a subdirectory, remove a file, substitute a symlink to identical bytes, exchange the directory for an identical copy, or change a scope. Test staging, post-rename before confirmation and later validation. Check the wrong-scope validator with a consistent fixture hash so content checks are reached. Require non-shareable, retained contents, irreversible disqualification of that publication on observation and recovery only by a fresh set. No detection by hash alone suffices.
   - **One run per start invocation (new, U7):**
     - **Y1, replay:** with try 1 `ready`, `run --try <try 1>` is refused, naming its run; so is it for a try whose ledger shows a failure.
     - **Y2, concurrency:** two `run --try` at once, on an open invocation, make one run; the other is refused; the ledger holds one `run` entry.
     - **Y3, interrupted before the run:** a claim with a run ID and no run, which is the state an interruption leaves, built directly. A further `run --try` is refused, and the next run's `x1.tryLedger` shows that invocation as `unfinished`, its claim naming a run that doesn't exist.
     - **Y4, interrupted before the ledger entry:** a run holding its invocation, a claim naming it, and no `run` entry. It exports as a diagnostic return with `ledgerRunEntry: missing`.
     - **Y5, interrupted before the claim's ID (new, V6):** a claim with no ID and no run. `x1-status` reports it, `run --try` is refused, and the next try's `x1.tryLedger` shows it.
     - **Y6, interrupted before `run.json` (new, V6):** a claim naming a run that doesn't exist: the same.
     - **Y7, interrupted between `env.sh.pending` and `ready` (new, V6):** a run, setup incomplete, and no `env.sh`. The writers refuse, `export` gives a diagnostic return, and `x1-status` prints the diagnostic export command and writes no `env.sh`.
     - **Y8, interrupted between `ready` and exclusive activation publication (new, V6):** setup complete, and no `env.sh`. `x1-status` writes `env.sh` from the recorded state, and the writers and `export` treat the setup as complete. A single export remains diagnostic.
     - **Y9, after every interruption (new, V6):** with Y3–Y8's states all present under one try root, a further try starts, runs and publishes a final set with a fresh declaration, and its `x1.tryLedger` discloses each earlier invocation's state.
     - **Y10, each fact taken away (new, RV6):** from a complete try, each of the five facts is taken away in turn, each in its own copy: the run's metadata unreadable; the claim naming another run; the ledger's `start`, `run` and `ready` entries each missing, the first two while `ready` remains. Each time:
       - `setupComplete` is false, and every evidence writer refuses the run;
       - `x1-status` names the missing fact;
       - `report` and `export` treat the run as incomplete: a diagnostic return, without a repair declaration, or, with the metadata unreadable, no run at all;
       - `registration` reads `unverified` only without `start`, and `ledgerRunEntry` reads `missing` only without `run`;
       - the try's old `env.sh`, left in place and sourced in a fresh shell, authorizes nothing: the writers still refuse.
     - **Y11, no readable run (new, RV6):** a claim naming a run whose `run.json` is missing or unparsable, and a partial try folder holding only `invocation`. `x1-status` names each state, `export` refuses to export either as a run, and the next try's `x1.tryLedger` discloses both.
     - **Y12, a run without its `x1` link (new, CX6):** a readable `run.json` whose `x1` block alone is removed, its selection still naming X1 cases, with its claim and the ledger's `start`, `run` and `ready` intact.
       - It is an X1 run (D-78 item 9): `attach-build`, `import-diagnostics` and `observe` refuse it, and `report` shows its setup incomplete;
       - `x1-status` names the missing link, and prints an export command with `--try-root`. That command, run verbatim, writes a diagnostic X1 return showing fact 1 missing;
       - a genuine non-X1 run (a fixture run, with no X1 case and no claim) behaves as today; an unreadable `run.json` is Y11's case.
   - **End to end, from the real code to the exported verdict (new, V2, V3).** C1.3's package runs both devices' real exchanges, and writes each device's records and evidence entries with the app's encoding. C1.5 imports those files through `import-diagnostics`' kit path, and the kit's credit and return give the exported cell verdict.
     - **Z1, both oversize directions and a full timing run under one nonce, in both orders (V3).** The sessions are session 1, the sender carrying the fault; session 2, the receiver carrying it; and session 3, no fault. Run in the order 2, 1, 3, and again in 1, 3, 2:
       - both paired checks' `oversize-header-refused` are PASS, corroborated by session code: the receiver's from session 1, the sender's from session 2;
       - `100-frames-timed` is PASS on both: the sender's from its drives in sessions 1 and 3, the receiver's from session 3's echo;
       - session 2's short drive and faulting echo, and session 1's refusing echo, give no timing entry;
       - the exported cell's other checks are as the fixture sets them.
     - **Z2, a genuine short completed exchange (V3):** session 3 replaced by one whose echo ended "done" after 40 frames gives `100-frames-timed` FAIL on the receiver's record, and the exported cell FAIL.
     - **Z3, an observed identity refusal carried through (V2; changed, RV3).** In Design B, the iPhone refuses the one-use pin of the Mac's single trial, with its own `appliedFault: none`:
       - Finish, export, import and pairing give the iPhone's check PASS, `corroborated: yes` and the evidence kind in the return, and no pin anywhere in it;
       - with the Mac's trial entry under another nonce, or its pin also presented in a second trial, it is `uncorroborated`;
       - after the iPhone's inbound trial connection latched `.ready`, its unrostered leaf read from it, the exported cell is FAIL, even with a correct refusal later under the same nonce.
   - **The traces:** **T1–T11** execute §10.1–§10.11. T4 also checks branch (a)'s condition: after a rebuild into the same DerivedData, `preflight` on `$APP` stops, so only branch (b) remains (J7).
   - **The synthetic store (H6; changed, J10):** every test above that needs seam output recorded calls the kit with `VerifyRunStore(synthetic:)`; X5, X11, X12 and T1–T11 call the kit's report and export functions on it.
     - **K4:** the same seam output offered to a real device run through the CLI is refused, and the run's files are byte-identical before and after.
     - **K5 (new, J10):** the `report` and `export` commands refuse a synthetic store.
6. **[Linux-run] The CLI entry points,** as revision 5: the builds and suites (debug 0 warnings and 0 errors, R1 376/66, S-24 9/9), the comparisons with HEAD's binary, the seam, and run creation refused on the dirty tree.
   - **New (changed, CX1):** `quickstart`'s first-owner-session lines are exactly: §9.1's checked line with this checkout's HEAD; the line to qualify each device and enter the roster and run the permission checks first with the §9.3 reference; and `swift run lisa-verify pair-session OV-NEAR-PROBE-A-01 --design A --run <run-id>`. No owner line names `OV-NEAR-MI-01` or another real Design A cell.
7. **[Linux-run] The owner sequence, against a stub `git` (G4, G5, H3; changed, J3).** No repository is created. Each scenario gets its own new folder, `x1/c1-<a>/c17/<scenario>/`, holding its try root, worktree parent and harness home (`LISA_X1_TRY_ROOT`, `LISA_X1_WORKTREE_ROOT`, `LISA_VERIFY_HOME`).
   - **The stubs (labelled):**
     - **`git`,** first on `PATH`, serves synthetic commits from write-once folders, `x1/c1-<a>/c17-inputs/<sha>/`: HEAD's tree, and the edited tree. It implements only what the script and the harness use:
       - `show <sha>:<path>`, which exits 128 with nothing on standard output for a revision it doesn't hold;
       - `worktree add --detach <path> <sha>`, which accepts a new child or an existing empty unregistered real directory, rejects occupied or registered destinations and records calls. Demonstrate acceptance with a direct stub control. Inject failure after the parent claim;
       - `rev-parse HEAD`, `rev-parse <full-run-sha>:<path>` and `rev-parse --show-toplevel`;
       - `status --porcelain`, comparing a worktree with its tree under the ignore rules `.gitignore` gives for the generated project, `*.local.xcconfig`, `.build/` and `xcuserdata/`.
       - For W8 serve A and B (same tracked plans), switch the stub's reported commit and worktree contents together at scripted checkpoints and inject failed reads separately. No real checkout operation.

       Any other call exits 2, naming itself. `GIT_DIR` points at a missing folder, so a call that reached the real `git` would fail.
     - **`xcodegen`** writes a fake `Apps/Lisa.xcodeproj` and logs its call.
     - **`lisa-verify`** is the edited tree's debug binary from this attempt's C1.6, given through `LISA_VERIFY_BIN`, so no `swift` or SwiftPM runs inside a scenario.
     - **`swift` (new, RV6),** first on `PATH`, accepts only `swift run lisa-verify <arguments>` and runs that binary with them, so the sheet's lines run verbatim. Anything else exits 2, naming itself.
   - **First use (H3):**
     - from a "main checkout" folder holding HEAD's tree, which lacks the script, §9.1's line with `1` and `<sha>` creates the try and worktree, copies a planted `Signing.local.xcconfig` before setup, creates the run (`--try`, `--run-id-file`), generates, records the generation, and sources the `env.sh` whose path the script printed;
     - the script prints its `LISA_VERIFY_BIN` warning on standard error, and nothing but the `env.sh` path on standard output;
     - `env.sh` holds exactly the four lines of step 61 (independent expected bytes). Reading it with `source` in a fresh `bash`, and with `.` in a fresh `dash`, leaves `pwd` at the worktree and `RUN`, `TRY` and `LISA_VERIFY_HOME` set, including for a try root whose path holds a space and a `'`;
     - the try folder holds `worktree`, `harness-home` and `cli`, each written once (RV6);
     - `run.json` holds the edited tree's synthetic commit, source `head`, and the `x1` block's bundle ID and team (the latter from the planted local file, proving the copy came first);
     - `Apps/Config/ProofCommit.local.xcconfig` reads `LISA_PROOF_COMMIT = <sha>`;
     - the generation record is clean, and the ledger holds `start`, `run` and `ready` for one invocation.
   - **Entry points:**
     - `pair-session OV-NEAR-MI-01 … --design A` without `--run` is refused, and no run is created;
     - with `--run` but no E-2 it reaches the qualification refusal without issuing (see N15 for success);
     - `run --mode device --case OV-APPLE-X1-02` and `run --mode device --area NEAR`, without `--try`, are both refused and write nothing (L6); so is `run` with a `--try` folder the ledger doesn't list;
     - FETCH `attempt` likewise refuses before qualification. Exercise real parsed arguments plus handlers on C1.5’s qualified isolated kit fixture for issuance success.
   - **Stopping and protecting evidence:**
     - **a missing revision (new, L5):** §9.1's line with a commit the stub doesn't hold runs no script, writes nothing anywhere, and leaves the shell's `RUN`, `TRY` and working directory as they were;
     - **a duplicate number (new, L5):** with try 1 complete, its `env.sh` in place and its run exportable, §9.1's line with `1` again is refused at `mkdir`. Nothing is sourced, so the shell keeps its earlier values; no `FAILED` is written into try 1, whose files stay byte-identical (hashes before and after); and the ledger holds the refused invocation apart from try 1's;
     - a stub `xcodegen` that exits 1 stops the script at that step, with `FAILED` naming it in the folder this invocation created; no `record-generation` runs; the ledger records the failure with the run ID already created (X7); and nothing is sourced;
     - **an unfinished try (L6; changed, U8):** in that try, `attach-build`, `import-diagnostics` and `observe` are refused ("setup didn't finish"). §9.5's diagnostic line, run without `env.sh`, writes a diagnostic return (X10);
     - **reuse of a finished try (new, U7):** after try 1 succeeded, `run --try <try 1>` is refused, naming its run. After try 2 failed at `xcodegen`, §9.1's line with `2` again and `run --try <try 2>` are both refused, try 2's files stay byte-identical, and its run still exports by §9.5's diagnostic line;
     - **recovery from a fresh shell (V6; changed, RV6):** a scenario whose try root, worktree parent and harness home are all custom, each path holding a space and a `'`, as does its `LISA_VERIFY_BIN` path, so the printed `<cli>` must be quoted (CX6). Its try 2 failed at `xcodegen`, its try 3 stopped between `ready` and exclusive activation publication (built under these roots as Y8 builds it), and its try 4 holds only a claim:
       - a fresh `bash`, started in a trusted matching synthetic checkout with the `swift` stub on PATH, has only the two root variables set: `RUN`, `TRY`, `LISA_VERIFY_HOME` and `LISA_VERIFY_BIN` are unset. §9.1's recovery line runs verbatim there, with `<n>` filled in;
       - for try 2, `x1-status` reports "failed at `xcodegen`", names the missing facts and the run, and prints one export command. That command, using the absolute test binary, run verbatim from `/` without entering the failed worktree, takes the recorded CLI and harness home, exports that run, and writes `<try folder>/return-run.json`: a diagnostic return without a repair declaration;
       - for try 3, `x1-status` writes `env.sh`, and sourcing it gives the worktree, `RUN`, `TRY` and `LISA_VERIFY_HOME`;
       - for try 4, it names the state and prints no export command;
     - Run the Y15 mismatched CLI forms and require binding diagnostics without Apple calls. Prepare a valid window folder, run a build checkpoint and verify a premature test checkpoint is refused. Use S19’s qualified kit for successful test checkpoints. Exercise the permission and cleanup option parser with synthetic qualified kit inputs, refusing unqualified issuance through the device CLI. Run both assumption commands. Exercise set argument validation with a fresh registered, setup-complete, still-open run. Where exclusive publication is unavailable require an explicit refusal and test successful publication through the synthetic kit adapter in X13. Check diagnostics cannot form a set and recovered output refuses overwrite.
   - **Y13.** Recover two complete tries under stale variables, swap environment files, then separately change only the run, home, child, quoting or pending bytes. Include a symlink and missing child. Require explicit refusal, preserved bytes, no path on `--env-path`, and no sourcing. Check missing-file recovery twice, stable bytes and identity, apostrophes and spaces. In isolated bash and dash shells force `cd` failure after validation. Assert nonzero and unchanged directory and variables.
       - Start in a trusted synthetic main tree lacking the requested harness. Bootstrap §9.1’s recovery-only checkout with the Git stub. Trace exactly where the Swift stub runs. A collision, wrong HEAD, failed status or dirty tree cannot execute Swift. A valid bootstrap makes no run, generation or signing copy.
   - **Y14.** Test absent, empty, populated, file, symlink and dangling parent, duplicate numbers, interruption after claim and Git failure. Race two distinct try roots claiming the same worktree parent and number. Check just one winner, unchanged pre-existing objects, no loser `git worktree add`, signing copy, run or stdout, and retained failure ledger. Interrupt the actual start script before ready and after ready for Y7–8. Also run §9.1 with a successful empty-output script and trace attempted sourcing. Stubbed filesystem/Git behavior cannot settle A-21.
     - **the blocked window fallback (H3):** in try 1, after window preparation and `report "$RUN" --before-build iphone`, a blocked iPhone window log is attached (a fixture file, not seam output). The harness records it as a blocked diagnostic and says to start a new try. Try 2 is then started; try 1's files are byte-identical before and after, and its run still holds the blocked diagnostic.
   - **No seam output in these runs (H6).** The device runs here receive only fixture files the sheet would attach. `x1-cli`'s failure paths are tested in C1.5 (S10, S11, B11) through the kit pipeline and a synthetic store.
8. **[Linux-run] The file checks:**
   - the plan, project and ignore checks;
   - the script lint: `set -euo pipefail`, an `ERR` trap, no bash-4-only construct (`declare -A`, `${var,,}`, `mapfile`, `|&`, `&>>`), `env.sh` written in single quotes (no `printf %q`), the `LISA_VERIFY_BIN` warning, and standard output limited to the final `env.sh` path (L5).
   - Check trial ownership predicates, including deletion in 11a, 11b, 11c and 16 where applicable. Trace the exact trial tag or label or positively bound reference to each delete, exclude enrolled targets and pair this structure check with O37’s effects.
   - Check Apple adapter forwarding of immutable generation events, admission before start, the owned channel for cancellation and controller failure routing. Challenge with a controller reading the newest generation, bypassing step 10 or independently publishing a post-ready terminal. Keep framework semantics open.
9. **[Linux-run] Negative controls.** Use this attempt’s B inputs and proposed §9 shell expressions, never later documentation or record bytes. The 151 mutation rows include grouped variants. The three structural rows on callbacks, aggregator and attachments below are checks a, b and c respectively. Prepare each altered input as a fresh fixture before first use. For later readable snapshots and copied-file cases use parallel write-once scenario trees or injected reader versions. Never edit retained fixtures, evidence or commits. Change one artifact per row and per listed variant (only F4’s paired common omission changes two), execute the named validator and require rejection for the specified reason after a passing control. Use source checks only for structural requirements. Record input digests, applied delta, reached branch and expected and actual result. CR, C2 and C4 run their own controls when their inputs exist.
   - For deliberate behavioral source mutations derive a separately labeled scratch manifest from the checked originals and the exact prescribed delta. Recheck all unchanged inputs including fixture bytes and independent expectations. Require the mutant to compile, execute and fail the intended assertion. Mutant manifests cannot certify the passing build. F4’s deliberate wrong-source and wrong-tree controls instead use the original manifest and must fail at input validation.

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
   | A `ProofModel` callback reading `context` or `nearbyConfiguration` | C1.9 row a, the source check: the callbacks reference only their token |
   | `nearbyRecord` computing a status | C1.9 row b, source check that the wrapper only maps the portable evaluation |
   | One of the three attachments without `.keepAlways` | C1.9 row c, the source check: each `XCTAttachment` named `lisa-proof-*` gets `.keepAlways` before its `add` |
   | A fingerprint over the main executable only | F3, B3 |
   | Smoke acceptance requiring qualification | S4, T1 |
   | A crash not recorded as a failure | S5 |
   | `attach-build` requiring `.xctestrun` for a failure | B11 |
   | A second build accepted | R5 |
   | The strict preflight using the iOS keys on the Mac | P9 |
   | Wildcards refused | P11 |
   | The debugging grant not checked | P10 |
   | A later FAIL hidden by a PASS | N9, E2 |
   | `results[]` or a nested `x1` value not aliased, or one alias map shared by two exports | X5, X11 |
   | The watch not recorded | W1 |
   | Independently drop the per-platform latest decision guard or the both-decided design requirement | X6, respectively all measurements without one positive Finish or full sweeps with A undecided would incorrectly complete |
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
   | Omit the pre-claim ledger append | C1.7 duplicate invocation missing from ledger |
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
   | Derive the step 39 output parent from the supplied log while leaving attribution intact | B16/Y15. First accept the ordinary location. With only the log moved to B, the same valid A attachment must still target A. Detect the stale rule at the selected output, refused valid attachment or foreign create attempt, before any unrelated failure can mask it |
   | The team entitlement required when absent | P9 |
   | The `export` command accepting a synthetic store | K5 |
   | `env.sh` written with `printf %q` | C1.7 byte comparison on quoted paths |
   | Bypass just the pair or condition predicate at issuance | N15 or N16 now issues instead of naming the catalogue guard |
   | Crediting without the cell's pair and condition | N15, N16 |
   | A refusal PASS on any unauthenticated report | O21 |
   | The unenrolled identity passing on the faulting device's TLS error | O26, N17 |
   | The oversize exercise left out of the required checks | O23 |
   | The preflight without the fingerprint recorded at attachment | B2 |
   | A failed log bound without this try's paths | B15 |
   | The `.xctestrun` looked for beside the `.app` | B16 |
   | An owner-observed run resolved without a later attributed pass | S15, X9 |
   | An unreadable bundle listed as unread at every rescan | S16 |
   | The §9.1 shell expression sourcing without checking the script's output | Y14 successful empty output and sourcing trace |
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
   | A later refusal undoing a proven TLS completion | O28, N17, Z3 |
   | `peer-verdict-positive` read as a refusal, or `[0]` as malformed | O21 |
   | The reverse direction's short drive recorded as a timing FAIL | O29, Z1 |
   | A genuine short completed exchange passing | O29, Z2 |
   | Design A passing on a TLS failure, or on the probe's outcome | O30, N23 |
   | A decisive failure superseded by a later nonce, or lost when its record is imported after a newer PASS | N22, N26, X11 |
   | An open cell counted as a pass or a failure | N21 |
   | Path fallback tried after a hash mismatch | B22 |
   | E-2 decided without a proven destination | B20 |
   | A comparison without its normalization (literal `$(…)`, `__TESTROOT__`, a trailing `()`) | W5, W6, W7 |
   | `setupComplete` read from anything but its five facts | X8, Y5–Y8, Y10 |
   | Publish before ready | Y7 interruption through C1.7 |
   | A probe ID with revision 11's final component or a one-digit suffix accepted | N24, O33 |
   | A probe case credited to a cell, or counted in coverage | N24, N27 |
   | A probe connection counted twice across overlapping exports | N25 |
   | A-02 satisfied by transport errors, a missing end or duplicates | N23, N25 |
   | The latch recorded only after the TLS facts are read | O32 |
   | Design B decided by the dialer's `.ready` alone | O28, N17, N28 |
   | Suppress healthy inbound readiness, copy the configured dial fault onto it, borrow its latch on the outgoing dial or reread changed UI state | O31 frozen context and O32 distinct connections. Retain faults applying in both directions |
   | A reused Design B pin, an ambiguous callback or an extra candidate corroborating | N28 |
   | An unissued nonce, a probe trial, a wrong endpoint or an unqualified build deciding | N27 |
   | The verdict depending on import order or repetition | N25, N26, X11 |
   | Ownership taken by a copy's digest, or one of two receipts with identical bytes refused | B23, B24 |
   | A receipted build left unbound without device fields or an invocation line | B25 |
   | Conflicting destination evidence accepted | B26 |
   | A writer authorized by `env.sh`, or setup complete without `start` or `run` | Y10 |
   | A claim without readable run metadata exported as a run | Y11 |
   | A pin or pin digest surviving in a return, `sha256:<hex>` included | X5 |
   | A device return serialized before it is scoped | X5, X11 |
   | The recovery command reading the shell's `RUN`, `TRY` or `LISA_VERIFY_HOME` | C1.7's recovery |
   | A C1 attempt reusing an earlier attempt's folder | C1's new-folder check |
   | Quickstart naming a real Design A cell as the first N-1 command | C1.6 |
   | A TLS failure after `.ready` counted by the probe as one before it | N23 |
   | A Design A dial's latch deciding without the listener's frame | O28, N26 |
   | A Design B listener latch deciding with its leaf unread | N28 |
   | The trial's pin missing from the device's evidence export, or present in a return | Z3, X5 |
   | Broaden trial queries or deletion to include the enrolled identity | C1.8 ownership check for Apple calls and O37 for corresponding portable decisions |
   | An ordinary FAIL standing at closeout ignored for Design A | N29 |
   | The strict preflight ignoring a receipt's destination | P20, B27 |
   | A log attached for a device whose receipt was never finalized | B28 |
   | A run without its `x1` link treated as a non-X1 run | Y12 |
   | A device return omitting the run's verdict, or showing another session's nonce alias | X11 |
   | A short session code or nonce left raw in free text | X5 |
   | Credit a trigger or same-launch restart, reuse a baseline or ignore the other role | O35, N30 |
   | Treat missing owner input as denial FAIL, allow a delayed dial, or clear denial with a cell retry | O36, N31 |
   | Discover certificates only through keys, equate lookup errors to absence, or accept one trial or replacement | O37, N32 |
   | Count the sentinel as timed, count same-opener replacement, or skip the failed suite before authentication | O38 |
   | Allow a ready mismatch fallback, expired write, any failed-closed string, wrong shape or empty platform report | O39, E5–E7 |
   | Count repeat exports or drop a frame by deduplicating on connection alone | N33–N34 |
   | Trust a local aggregate, or require a local PASS before pairing | O13, O23, N17, N31, Z1, Z3 |
   | Skip re-reading resolved truncated bundles | S18, X9 |
   | Sample moving HEAD as the expected commit or omit a required boundary | W8 |
   | Infer invocation presence from binding, or require it despite a receipt | B9, B27, P20, T7 |
   | Publish after file two, ignore drift, bypass writer lock or reuse an old set or declaration | X13–X14, W4, W9 |
   | Treat observe as dispositive or discard manual conflict | A3–A4 |
   | Skip the extraction fallback, close before reading, start two readers, accept a foreign frame, close directly during echo refusal or publish a second terminal after cancellation | O32 ordered effects, refusal preservation and terminal counts |
   | Retain an otherwise initialized optional `ProofDeviceKeys` property or omit `LowercaseHexText` | C1.3 compile failure naming that missing dependency |
   | Clear historical E-1 on retry, or turn a VPN outage into a persistent violation | E8, E4 |
   | Choose last imported E-2, retain witness credit or use labels alone | N35–36 |
   | Release a test checkpoint on any file, omit the time bound or omit plan from mismatches | S19–20, X9 |
   | Conclude on a partial sweep or via the proposed exception | N19, N37 |
   | Trust an exchanged environment, ignore cd failure or reuse a pre-existing parent | Y13–14 |
   | Skip the primitive, accept replacement or trust an unconfirmed set | X15 |
   | Trust self-check alone, ignore deployed build value or accept a failed query | P21 controlled mobile discrepancies and Mac substitution |
   | Treat effective FAIL as complete measurement | E8 and X6 with exactly one missing observation |
   | Bypass step 47 before launch but retain later attachment validation | Y15 side-effect trace on the wrong try, including recovery |
   | Resolve from discovery or partial start, lower confirmation bound, or self-link | S16, S19 and X9 |
   | Filter to highest successful installation before ordering | N35 with delayed I1 after disputed I2 |
   | Skip either cleanup closure or trust actor acknowledgment as witness evidence | O37, O40 and N32 |
   | Sum local counts without joint conditions or count only one connection per round | N33 four-round gap and multiple-in-one-round counterpart |
   | Rebind stale generation, ignore competition, invent token or credit ambiguity | O34 raw events, O27, N28 and N34 |
   | Omit debug dylib in either or both implementations, substitute source or fixture | F4 golden mismatch or input refusal respectively |
   | Rely only on hashes, skip revalidation or follow links | X15 added member and identical-content substitution |

   A control whose mutation didn't apply is void.
10. **[Linux-run] `swift format lint`.**
11. **[Linux-run] The SHA-256 of every checked file.**

### CR. The commit replay (G9; changed for H6, J2 and U9), after C1 and before B's first commit

**[Linux-run]** CR uses no Git beyond `git show`, and never changes a file it has written.
1. **Inputs, written once.** `x1/replay-inputs/head/` is HEAD's tree, exported with `git show HEAD:<path>` per file (the file list from `git show HEAD:<dir>/`, recursively). A step's input is the authored version named in CR attempt `k`'s manifest, `x1/versions/step-<n>/v<j>/<path>` (L7, U9), never the working tree.
2. **One fresh tree per step, each path written once (changed, U9).** For each step `n` of B, in commit order (§6’s expanded order including every lettered operation), every path's state at `n` is worked out first. It is the version of the last step at or before `n` that touched the path, or "absent" if that step removed it, or HEAD's file if no step did. A new folder, `x1/replay-<k>/step-<n>/`, then gets each present path written once; an absent path, such as `X1.xctestplan` from step 25 on, isn't written. No tree is edited after it is filled, and none is removed.
3. **The check per tree:**
   - **an `Apps/Proof` file or the UI test file:** the ios and macos type-check of that tree, with C1.1's stand-ins and modules;
   - **a `Harness/Sources` file:** `swift build --package-path x1/replay-<k>/step-<n> --scratch-path .build/r2-replay --only-use-versions-from-resolved-file --target lisa-verify`. The one scratch path is reused across the trees (J2): it is SwiftPM's own output, which `CONSTRICTION.md` doesn't count as temporary files, and a build folder per step wouldn't fit. The resolved-file option keeps SwiftPM from rewriting the tree's `Package.resolved`, and CR hashes each tree before and after its build to show it unchanged;
   - **a plan, `project.yml`, `.gitignore` or the xcconfig:** check the files and references available at that step. Check full project integration after the split plans, project and removal are all present in their final state at step 25;
   - **the script:** C1.8's lint.
4. **Every step must pass.** C4 compares each commit with the SHA-256 that the passing attempt's manifest names, and the final version of a file C1 checks also with the passing C1 attempt's manifest, which CR's manifest names with its SHA-256 (V7, RV8; changed, CX8).
5. **The intermediate versions (L7; extended, U2):** at steps 13–15 the tree holds the old `ProofModel` with both the old and the new functions, and must type-check; at step 16, the new `ProofModel`; at steps 16a–16c, the versions without the old functions, which must type-check after the migration. The same holds for step 12c's authentication beside the old `run`, until 16d removes it, and for 12b's refusal cases, until 16e. The 5-group replays in its commit order, 5a, 5b, 5c, 5e, 5f, 5g, 5d, 5h, step 12k after step 12a (V7), steps 11a and 11b before step 12, and step 53a right before step 53 (RV8). Four premature-removal controls and four premature-order controls must fail:
   - step 13's version with the old functions already removed fails at step 13, where the old `ProofModel` still calls them;
   - step 16a's version applied before step 16 fails there;
   - step 16d's version applied before step 12h fails there, the runner still calling the old `run`;
   - step 16e's version applied before step 16d fails there;
   - step 5d's version applied before step 5g fails there, since it uses 5g's endings (new, V7);
   - step 12k's version applied before step 12a fails there, since it reads 12a's report fields (new, V7);
   - step 53 replayed before step 53a fails there, since `VerifyX1Credit` calls `X1DesignAProbe` (new, RV8);
   - step 11b replayed before step 11a fails there, since `provisionTrial()` calls `createTrialKey()` (new, RV8).
6. **A retry (new, U9):** a failing step's fix is saved as a new version, a new manifest `k+1` is written, and CR runs again from the start into `x1/replay-<k+1>/`. Nothing from attempt `k` is reused or overwritten; the scratch path alone is shared (J2). If the fix changes a final version, the whole of C1 runs again, as a new attempt in its own folder, on the corrected bytes (V7; changed, RV8). CR's attempt passes only when the passing C1 attempt's manifest lists every final version it replayed of a file C1 checks, byte for byte, and CR's manifest records that attempt and its manifest's SHA-256.

**Two more checks:**
- the last step's tree equals the working tree, which holds the final authored versions, file by file;
- a duplicate-declaration scan finds no top-level type declared twice in any step's tree. This would have caught revision 5's `ProofDesign`.

### C2. After D's edits

1. **[Linux-run] `CASES.md`:** `cases --markdown`, from B's committed code, equals the edited `CASES.md`.
2. **[Linux-run] The sheet:**
   - every command and option it uses appears in §14;
   - its X1 steps never direct the owner to use Product › Run (the warning is required);
   - its rebuild instruction says a new try.

   Execute the documented CLI forms against fixtures or parse them where platform prerequisites are unavailable. Match commands to purpose in the sheet, README, catalogue, generated cases and quickstart. Reject recovery that first enters a failed destination, omits the current installation binding or treats the catalogue label alone as physical confirmation. Reject guidance to test collision on real returns or skip a required sweep without disclosing provisional status. Reject copies containing a `$D-2` rebuild or a positive Product › Run instruction, `observe --status fail` for an assumption, Finish before observation, an early negative declaration, separate final exports, a missing evidence import or an unreachable locked control. Check the Apple control list against the view adapters and reserve actual interaction for the owner.
   - Check the recovery-only checkout route, `pwd`, installed mode on both device paths, window preparation, canonical script sourcing only after successful attachment, SDK failure handling, paired closures, provisional counters, safe stop and final membership check. Reject each documented omission independently.
3. **[Linux-run] Privacy.**
4. **[Linux-run] The SHA-256 of each document.**

### C3. Before each record commit (C3a–C3f)

**Each exact version that will be committed is checked:**
- **privacy;**
- **numbering:** C0 checks all three free. At each C3a–c check only the next ID free against its actual predecessor and exactly its one decision added;
- **M1-8d's results:** trace only completed phases available before authoring it. Later C3 and C4 results belong to the final handoff, never attest them in advance;
- **its SHA-256.**

`docs/DECISIONS.md` is checked three times (versions 1–3), and `docs/VERIFICATION-SCENARIOS.md` twice (C0, then C3d).

### C4. After the last commit

- **[Linux-run] The versions:** for every commit of §7 that adds or changes a file (steps 1, 3–61 with the lettered steps, 63–68 and 70–75), `git show <commit>:<path>` equals the SHA-256 that the manifest of the phase which checked it names (L7, U9; changed, V7): CR's passing attempt for B's steps, and, for the final version of a file C1 checks, the manifest of the C1 attempt that CR's passing attempt names, whose own SHA-256 must still be the one recorded (RV8; changed, CX8); C2's for D's documents; and C0's and C3's for the records. Steps that change one file twice (13 and 16a, 14 and 16b, 15 and 16c, 12c and 16d, 12b and 16e) each match their own version.
- **[Linux-run] The removal (H6):** for step 25's commit, `git show --name-status --format= <commit>` lists exactly `D Apps/OwnerVerification/TestPlans/X1.xctestplan`; `git show <commit>:Apps/OwnerVerification/TestPlans/X1.xctestplan` fails; and the path is absent from the working tree and from `git show HEAD:Apps/OwnerVerification/TestPlans/`.
- **[Linux-run] The state:** the tree is clean, and `plans/R2.md` is unchanged.
- **C4 controls.** Run the same version validator against isolated copies of the read-only observations. Break the C1 manifest digest link, substitute a wrong final blob, omit an expected checked path while recomputing the link, and route a C2 document or C3 record to C1. Require respectively integrity, version, membership and phase rejection. Preserve the passing real comparison and controls in one attempt. Never modify commits or authoritative manifests. Each phase retains its own complete successful attempt and exact input links. A changed input requires renewed affected checks and descendants. Stop and report committed discrepancies without rewriting history.
- **[Linux-run] Dry runs, registered and not (changed, U8):** with a test harness home and try root under `.tmp`, `run --mode device --session X1 --dry-run` gives "refused: X1 runs start with x1-start-try.sh" without `--try`, and "accepted" with a registered, open `--try`. Neither claims the try or writes anything. C1.7 already covered the real writes.

## 9. Attempt 3: the owner's sheet (`Harness/docs/SETUP-APPLE.md`)

**One rule for rebuilds.** A try is one worktree, one run and one build per device. A new build of any device means a new try: the next number, with its own worktree, run and folders. Preserve earlier tries without reuse, with later observations or corrections appended only to their own history. Reinstalling the run's own build isn’t a build but requires the §9.2 replacement procedure. A same-build retry of an N-1 cell uses a new nonce, and a same-build retry of an E-1 case a new attempt.

Use the full requested SHA. Replace every angle-bracket placeholder before running a command. Use `mac`, `iphone` or `ipad` for a device. Run harness commands (except trusted recovery per §9.1) from the try's worktree after successful activation, using `swift run lisa-verify`. Stop at a failed command and follow its recovery instructions. A failed start may leave the previous shell values intact. Never continue with those values or a previous `APP`.

### 9.0 Once

- **On the iPhone and iPad:** Developer Mode, and Settings › Developer › Enable UI Automation.
- **The UDIDs:** from Window › Devices and Simulators, or, in a try's worktree, from `xcodebuild -project Apps/Lisa.xcodeproj -scheme LisaProof -showdestinations` (A-12).
- **Signing:** if you use a `Signing.local.xcconfig`, keep it in your main checkout's `Apps/Config/`. The start script copies it into each worktree before setup.
- **iPhone and iPad path:** if an earlier window build there showed no device fields (A-2), use the command line for the affected devices from the start of a try, and keep the window for the Mac.
- **Your shell:** the commands work in zsh, macOS's default, and in bash (A-22). The start script always runs under `bash`.
- **Don't use Product › Run for X1.**

### 9.1 Each try: one command

From your main Lisa checkout, after fetching the commit, run the script **from that commit** (your working tree needn't contain it):

```sh
cd ~/lisa                                   # your main Lisa checkout
git fetch origin                            # or however you receive the commit
SCRIPT="$(git show <commit>:Harness/scripts/x1-start-try.sh)" && ENV_FILE="$(bash -c "$SCRIPT" x1-start-try <n> <commit>)" && [ -n "$ENV_FILE" ] && source "$ENV_FILE"
```

Substitute the full 40-hexadecimal commit, in both places, and `<n>`, the next unused try number, into the third line, and keep it one line: each part runs only if the one before it succeeded. A commit without the script, a refused try number or a failed step sources nothing, so earlier variables may still be set. Stop there. Never continue in an older try by accident.

- **What it does:** it notes the try in `~/LisaVerify/x1a3/tries.jsonl`, creates `~/LisaVerify/x1a3/try-<n>/` and `~/lisa-x1a3-try<n>/`, both exclusively claimed, with Git creating the child `worktree/` under the second, records in the try folder the worktree, the harness home and the CLI it uses, checks the commit and the clean tree, copies your signing file, creates the X1 run, generates the project, records the generation, records the setup as complete, and only then writes `env.sh`.
- **On a failure,** it stops at the failing step and notes it in the ledger, writing `FAILED` only into a try folder it created itself. Nothing is sourced. Start the next try number after fixing the cause.
- **On success,** the line sources the new try's `env.sh`, which sets `RUN`, `TRY` and `LISA_VERIFY_HOME` and moves to the worktree.
- **Trusted checkout for recovery.** Use a separate intact checkout of the requested full commit if already available. Your main checkout need only have the commit object to start a try. If it lacks that harness version and you have no trusted matching checkout, use the following once from the trusted main repository. Substitute the full commit and a fresh unused suffix. This is an owner-only detached recovery checkout, separate from all try destinations. Stop on any failure and preserve the claimed parent.

  ```sh
  RECOVERY="$HOME/lisa-x1-recovery-<fresh>" &&
  mkdir -m 700 "$RECOVERY" &&
  git worktree add --detach "$RECOVERY/worktree" <commit> &&
  cd "$RECOVERY/worktree"
  ```

  Before invoking Swift for recovery run `git rev-parse --show-toplevel`, `git rev-parse HEAD` and `git status --porcelain` there. Require all three commands to succeed, the expected root, exact requested commit and empty status. If any check fails, stop. Never enter a failed or unverified try to get a harness. No signing copy, generation, try registration or run creation in the recovery checkout. If the trusted revision is unavailable, preserve the state until it is available.
- **In another terminal window for the same try, or after an interruption,** ask the harness for the try's recorded state before sourcing anything, with that try's number:

  ```sh
  # Run from an intact trusted checkout of the requested commit. Never enter a failed claim.
  swift run lisa-verify x1-status --try "${LISA_X1_TRY_ROOT:-$HOME/LisaVerify/x1a3}/try-<n>"
  ```

  Substitute the try number once. Use the original `LISA_X1_TRY_ROOT` if customized. Worktree and home come from the recorded state, independently of inherited `RUN`, `TRY` or `LISA_VERIFY_HOME`.
  - **Complete and activation validated.** Source only the freshly validated absolute path in quotes. Stop on any error, including failed directory entry. Check `pwd`, `RUN`, `TRY` and `LISA_VERIFY_HOME` against the status output before continuing. Never fall back to old variables or a saved path. If blocked, preserve both files, take the diagnostic route below and start fresh.
  - **Anything else:** it names what is missing and the state the try stopped in. If the try has a run, it also prints that run's diagnostic export command (§9.5), with every path filled in. Never source a file from such a try, even an `env.sh` left behind; start the next try number.
  - **If `cd` fails,** check the recorded root and try number. A missing worktree alone cannot prove that no run exists. From another intact checkout of the requested revision use `swift run lisa-verify x1-status --try <absolute-try-folder>`. If necessary use its printed diagnostic arguments there with the recorded home. A missing or changed original checkout cannot support sign-off. Preserve it and use a new try.

### 9.2 Each destination: My Mac, then the iPhone, then the iPad

**Set the destination's values** in the try's terminal, with the line for that destination:

```sh
D=mac;    CASE=OV-APPLE-X1-01; PLAN=X1-macOS
D=iphone; CASE=OV-APPLE-X1-02; PLAN=X1-iOS; UDID='<iPhone UDID>'
D=ipad;   CASE=OV-APPLE-X1-03; PLAN=X1-iOS; UDID='<iPad UDID>'
```

**In Xcode's window (preferred).** The harness refuses any step out of this order. Run `swift run lisa-verify report "$RUN" --prepare-window "$D" --try "$TRY"`. Require the fresh folder and printed DerivedData path for this try. A binding refusal before preparation consumes nothing. Recover the intended session via §9.1. Never reuse an existing or partially prepared folder after a failed claim. For the first destination, open the try's project with `open Apps/Lisa.xcodeproj`, after closing any Lisa project from another checkout: a build from another checkout's project uses up the try.
1. **DerivedData:** File › Project Settings… › Derived Data: Custom Location, the path printed above.
2. **Scheme and destination:** scheme LisaProof; the physical device; Product › Test Plan › `$PLAN`.
3. **The build:** run `swift run lisa-verify report "$RUN" --before-build "$D"`. On a successful checkpoint, immediately choose Product › Build For › Testing once. Keep the worktree fixed. A dirty, wrong or unreadable checkout disqualifies this try even if restored. Keep the evidence and use §9.5 diagnostics.
4. **The log.** In Report navigator choose that build, All and All Messages. Export to the fresh `$TRY/$D/build.txt`. If you already saved this exact hand export elsewhere, leave it there and substitute its quoted absolute path only for the `--log` value below. Keep this try’s original DerivedData and checkpoint. Never move a receipted log for attachment.
5. **Attach:**
   - **My Mac:** `swift run lisa-verify attach-build "$RUN" $CASE --log "$TRY/$D/build.txt" --derived-data "$TRY/$D/dd"`
   - **iPhone or iPad:** the same, with `--device "$UDID"` added.
   - **Accepted.** Check that the printed path is exactly `$TRY/$D/paths.sh` for the active run and device. Only then run `. "$TRY/$D/paths.sh"` to set `APP`. Stop on a mismatch or sourcing error. Never source a file just because it exists or sits next to a log.
   - **Recovery.** A pre-admission binding refusal leaves the original checkpoint outstanding. Use §9.1 and report to confirm the correct try and pending intent before attaching that same action. Never rebuild in this try. If the binding or printed path cannot be verified, sourcing fails, or an admitted attachment collides, fails to write or is interrupted without confirmed acceptance, preserve the files, use §9.5 diagnostics and start a fresh try. Never replace a script or reuse a spent checkpoint.
   - **A build that failed:** attach its log the same way. It decides E-2 only when the harness owns it, proves its destination and finds a compile or link failure (D-78 item 5, §12.1). On the Mac, such a log proves the destination if it is a macosx action in the Mac folder. Only a compile or link error also proves the required class. On the iPhone or iPad, a window log also needs its identity line naming that device, which it has only if the identity script ran. Otherwise it is kept as a diagnostic, and E-2 waits, with the three findings in its cause. Either way this device takes no other build in this try. For a decisive record of a failure the window log can't give, start a new try and build this device with `x1-cli`, whose own receipt proves the device it built for, even without device fields.
   - **Blocked or refused after admission** (including "start a new try and use x1-cli for this device"): this try can't continue. Run the §9.1 commands with the next `<n>`. In the new try, **every destination is done again**, since a run holds one build per device and N-1 and E-1 need all three in one run: the Mac by the window if you like, and a blocked device (and the other iPhone or iPad, if it also lacks device fields) with `x1-cli`. The old try stays untouched and is disclosed (§11.2).
   - The independent hand-attached xcodebuild fallback is only for a separately logged action with this same pre-build checkpoint, paths and identity checks. A receipted CLI log always binds by its finalized receipt if consistent. Missing optional device fields or invocation alone never block it. Do not copy or repurpose an interrupted log.
6. **Preflight:**
   - **My Mac:** `swift run lisa-verify preflight apple --app "$APP" --run "$RUN" --case $CASE`
   - **iPhone or iPad:** `swift run lisa-verify preflight apple --app "$APP" --run "$RUN" --case $CASE --device "$UDID"`

   Require `ready`. On Mac note the local installation token. On mobile note pending verification. The token becomes available at step 9. Plain report retrieves current state without issuing a replacement.
7. **The smoke tests:** run `swift run lisa-verify report "$RUN" --before-test "$D"`. On success immediately choose Product › Perform Action › Test Without Building.
8. **The result:** `swift run lisa-verify read-xcresult "$RUN" $CASE`. It reads every new bundle in this device's folders, oldest first, so run it after each test action, including a failure.
   - **On the first passing run,** it prints "accepted, pending qualification". The row becomes PASS after the installation checks and step 10, absent other blockers.
   - **A failed or crashed run** is recorded as such, and so is a bundle that tested another build, device, plan, runner, configuration or test selection ("mismatch").
   - **If a test action ended without a bundle,** record it: `swift run lisa-verify read-xcresult "$RUN" $CASE --no-bundle --observed "…"`, saying what Xcode showed, without names, paths or identifiers.
   - Also run step 8 for a truncated result. If a test remains pending, read `swift run lisa-verify report "$RUN"`. Only if Xcode has ended this exact action and the single new artifact is unambiguously its output, with no possible delayed work, run `swift run lisa-verify read-xcresult "$RUN" $CASE --reconcile-window-test <printed-checkpoint> --observed "Test ended with this truncated output"`. Expect “test reconciled, later pass required unless original fully adjudicated”. On ambiguity or refusal preserve diagnostics and start fresh. Never claim absence for a present artifact.
   - If an updated original artifact now proves the complete passing action, ingest it and check for direct adjudication. Otherwise only for unresolved tooling after closure repeat steps 7–8 with a fresh checkpoint on this same product. Require a distinct pass starting strictly after the displayed reference. Discovery alone never starts that clock. Re-ingest anything flagged unread or newly readable, even after recovery. Report every crash, mismatch or failure and stop the qualifying path if any remains.
9. **Launch the tested build.** "This build" must show the preflight's prefixes.
   - **The Mac:** quit LisaProof if it is running, then `open "$APP"`. If "This build" differs, run step 6's `preflight` again: if it no longer ends with `ready`, the product in `$APP` was rebuilt, and only a new try can continue; if it does, quit LisaProof and `open "$APP"` again. Nothing is installed on the Mac. The self-check must compare the actual launched location and metadata to the preflighted signed app.
   - **iPhone and iPad, including CLI and tests-only.** After the last test has ended and been recorded, or when you have confirmed that explicit installation on the reserved issuance has finished, with the intended device connected and unlocked, run `swift run lisa-verify preflight apple --installed --app "$APP" --run "$RUN" --case "$CASE" --device "$UDID"`. Submitting the command confirms that no installation is still running. Require “installed match” and note the current token. Launch from the home screen. A match checks the installed identifier and available version information only. Check “This build” independently.
   - If the device is locked, disconnected or output unavailable, correct the access problem and repeat the read on the same unchanged installation. For an ambiguous or unsupported format preserve the redacted reason and leave qualification open. For wrong arguments reactivate the intended try and use the recorded target. Absence after a match retires the binding. For a missing app, confirmed discrepancy or different launch, repeat step 6. If it stops, preserve diagnostics and start fresh. If ready, follow the replacement rule before installing that exact product with `xcrun devicectl device install app --device "$UDID" "$APP"` or Devices and Simulators › Installed Apps › +. Repeat step 9. If the discrepancy persists, stop and return diagnostics. No rebuild.
10. **The self-check:**
    - enter `$RUN` and the current device installation token from step 9, Mac ready preflight or report under Results. Verify the installation status. Ordinary relaunch uses the same binding;
    - press "Run the portable-module check and write its record";
    - "Export results.jsonl" in Results (the self-check is a result, no separate evidence entry required). Transfer each export to a fresh location on your Mac.
    - `swift run lisa-verify import-diagnostics "$RUN" <file>`.
11. **The report:** `swift run lisa-verify report "$RUN"`. Go on to the next destination once this device's E-2 row and smoke row are both PASS.
    - **Replacement rule, also for the CLI.** Before reinstall or restore, or immediately on discovering loss, ambiguity or a changed installation, stop dependent work. Preserve and import outstanding files where possible. Run `swift run lisa-verify attempt "$RUN" install --device "$D"` once, even if the accepted build is unchanged. Check the new pending sequence and invalidations in report. Resume the pending sequence without issuing again. Reuse only the preflight-ready product. After installation, when launching in step 9, recover pending diagnostics and check the existing identity and roster before any creation. For conflicting markers preserve diagnostics and reconcile as D-79.13 specifies. Lost continuity or an irreconcilable journal requires a new try. Repeat steps 9–11. A delayed check from the old installation cannot reactivate it.
    - Follow the reported gaps. Redo dependent permissions, both endpoints of affected paired work, actor or witness cleanup, and affected FETCH with fresh issuances. Keep unaffected work. Stop sharing any previous set. A genuine prior failure remains on record.
    - **If a row is FAIL,** X1 can't pass in this try. Carry on with the other destinations to collect their evidence for the fix, or stop; either way, end the try with §9.5.
    - **If a row is waiting or open,** its cause says what is missing.

**On the command line (equivalent):**
- Always use the recorded try with the matching run from its activated worktree. A binding error, including on `--tests-only`, must occur before any reservation or tool action. Revalidate via §9.1 and retry the intended command only after checking report for outstanding actions.
- **My Mac:** `swift run lisa-verify x1-cli "$RUN" mac --try "$TRY"`
- **iPhone or iPad:** `swift run lisa-verify x1-cli "$RUN" $D --try "$TRY" --udid "$UDID"`

After success use step 5’s accepted-path check and sourcing command, then steps 9–11 including the mobile installed read. The same check applies after a tests-only retry. Never source an unconfirmed script. For a wrong path or failed attachment after admission, preserve diagnostics and use a fresh try. For a prior accepted build follow the interruption and test recovery rules below.
- **What it runs:** steps 1–8 above, each logged to a new file, with a receipt for its build log. Leave that log where `x1-cli` wrote it: a copy elsewhere is never owned by the receipt.
- **On a failure:** it stops at the first failure, after recording it. A failed test action is read before it stops. With no readable bundle it records "tooling failure, unresolved", and you may rerun only the tests with the same command above with `--tests-only` appended (the same build; not a rebuild). If `x1-cli` itself is interrupted before it finishes the build, nothing can be attached for that device in this try, by hand or otherwise: start the next try.
- **If it stopped after a `ready` preflight** (a test failure), source the paths as above, then steps 9–11 including the installed read still decide E-2.
- **An existing destination folder on an initial build** is refused.
- After a lost window checkpoint, use the outstanding action’s evidence if available. If the build cannot be attributed, preserve diagnostics and start another try. After a test interruption record the bundle (including §9.2 step 8 reconciliation) or confirmed absence before repeating. For an interrupted CLI test verify that Xcode’s action ended, then append `--tests-only` to the same command to reconcile and retry. Confirm termination only when known. If termination cannot be established start another try. Never issue a second build in that try.
- A mobile test retry can install again. Starting it after an observed installation invalidates those prior positive dependencies immediately. Use the new pending sequence shown in report, repeat the installed check and self-check, then address reported gaps. A failed or interrupted action never authorizes reusing historical positive evidence.

### 9.3 N-1 and E-1, in the same run, once all three E-2 rows are PASS

- **Before the first cell**, check the roster. Use these initial provisioning steps from `SETUP-APPLE.md` §3 only for devices without prior enrollment. Existing participants keep their identities and share their existing setup and cards. For a replacement first follow §9.2 step 11.
  1. On each device, Roster tab: enter a label (`mac`, `iphone`, `ipad`).
  2. For a new group only, on the Mac press "Generate on this device", turn on "Show setup text", and enter that `lisa-proof-setup:1:` text on the iPhone and iPad.
  3. Enter every other device's `lisa-proof-card:1:` text on each device ("Add peer card"). Universal Clipboard or AirDrop is fine; nothing secret is in a card.
  4. For Design B: "Provision Design B identity" on each new device. The card then carries the TLS key's pin, so re-share the updated cards.

  For an existing enrollment first verify continuity under D-79.13. Restore only known roster cards. Never silently replace a missing identity.

- **Actual conditions on both screens.** For every paired round below, including probes and cleanup sessions, agree on the displayed next round number, participants, mode and direction. In Start or Repeat confirm what each device actually observes, including Internet isolation or no AP as directed. At completion use the closing choice on Stop or Arm, Close round for the probe, Close baseline and Finish exercise for A-27 to confirm the interval or record change or uncertainty. After an intentional interruption confirm the named gap and restored original condition on both with Resume, then close the successor separately. If numbers disagree, a device rejoined another network or the condition is uncertain, retain the observations and use the applicable retry below after correcting setup. Cleanup requires a fresh diagnostic ID and probe repetitions remain bounded. If the round histories cannot be reconciled, finish and reissue the affected work. Check report for missing confirmations. No per-connection form is needed.
- **Returning device evidence to the Mac.** For every probe or cell, both participants press “Finish cell: write the result record” even if short. For FETCH press “Finish case: write the result record”. For permission or cleanup use “Finish exercise” on each participating device. After every Finish, use Results to export **both** `results.jsonl` and `evidence.jsonl` into fresh local folders and run `swift run lisa-verify import-diagnostics "$RUN" <file>` once per file. The exercise summaries for permission and cleanup live only in evidence. The results file already contains E-2. Re-export both after any late observations. Run `swift run lisa-verify report "$RUN"` and resolve missing inputs. Raw files stay on your devices.
- **Permission, before the first nearby operation on each device.** Run `swift run lisa-verify attempt "$RUN" permission --device <d> --check prompt`. Enter its ID under Results › Permission, arm Prompt and press Check in the foreground. Record whether the prompt appeared, your choice or the existing Settings state if none appeared. Finish and import. If denied, allow it again in Settings and confirm restoration in Results.
  - Repeat the command with `--check denial`. Arm Denial with the new ID. Deny Local Network in Settings. Return to the foreground, use Check once, record your actual choice and whether unavailable appeared. The app may already have observed denial. Wait for the retry monitor's observed count and completed interval. Restore access in Settings, confirm restoration and wait for ready. Finish and import. If the OS restarts the app, resume the saved exercise. If an interval wasn't observed, leave it open.
  - To correct a denial, issue only a fresh denial attempt and repeat it. An issued empty attempt waits. Do not change a cell nonce to clear permission history. Do not reset an installation to manufacture a prompt.

- **Design A's probe, once per current Mac–iPhone qualification pair, before any Design A cell (D-79 item 8),** on the Mac and the iPhone only, on shared Wi-Fi, with Design A selected. It is diagnostic: it never passes or fails a cell, and it says nothing about the iPad or the other conditions. For each of `OV-NEAR-PROBE-A-01`, `OV-NEAR-PROBE-A-02` and `OV-NEAR-PROBE-A-03` in turn, each under its own nonce:
  1. Run `swift run lisa-verify pair-session <probe case> --design A --run "$RUN"`. It prints each device's role, and the fault and suite policy each device must carry.
  2. On both devices, enter the run ID, probe case, role, pair, condition and nonce as for a cell, and set the printed fault and suites.
  3. Start both. Follow `swift run lisa-verify guide <probe case>`. Wait for terminal connections, then press **Close round** on both and record the interval. Compare the two visible histories for the same case, nonce and round numbers. Each shows raw terminal events, **provisional local candidates** by direction, closures and exclusions. Count only rounds whose openings and closures agree on both ends. Sum distinct candidate connections within those rounds separately for each device’s incoming and outgoing directions. Multiple eligible connections in one round count separately. No authenticated peer exchange is needed to compare screens.
     - Stop when each of the four totals reaches three, after six rounds, or on a stall (60 seconds without progress). If short and within bounds, press **Repeat round** on both under this nonce. It resets completed-service suppression, respects backoff and starts a new confirmed interval without automatic repetition. Count authenticated terminal A-03 connections even after deduplication. Never use a refusal to satisfy A-03.
     - On stall, disagreement or missing data, Stop can cancel outstanding work without qualifying it. Record unknown where necessary. Finish remains available even if short. A qualified A-01 latch still calls for real-cell confirmation independently of counts. Do not force further attempts to produce it.
  4. Finish, export and import on both devices, as for a cell. Importing a later export as well does no harm: each connection counts once. Report alone computes jointly admissible totals and reasons. Late exports can supply existing facts only. Do not add rounds after Finish.

  Then `swift run lisa-verify report "$RUN"` gives the probe's outcome:
  - **`tls-completed-unenrolled`.** Run A’s real `OV-NEAR-MI-01` confirmation starting with the identity trial in each direction. Report the real result independently. A decisive failure fixes the technical verdict. Never infer it from the probe.
  - **`diagnostic-pattern-observed` or `inconclusive`:** pause and review A’s evidence. No probe result establishes A’s identity PASS. A pause can continue alongside B but keeps coverage open (A-26). After correcting an identified setup problem a case left short may be run once more under a new `pair-session`; only its latest nonce is judged;
  - **`waiting`:** a case still lacks its nonce, or a device's Finish record; finish it, and read the report again. Design B's cells never wait for the probe.
- **N-1 cells.** For full coverage complete both A and B sweeps, incorporating the indicated real confirmation into its cell. If paused or unsafe, list the gaps and keep conclusions provisional. Run each design on MI, MP and IP, each under 01 shared Wi-Fi, 02 shared Wi-Fi with router Internet disconnected and 03 no AP (Wi-Fi and Bluetooth on, joined to no network). Keep the third proof stopped. Confirm the actual condition on both screens for each exercise. A wrong or unknown condition cannot qualify a positive observation.
  1. Run `swift run lisa-verify pair-session <cell> --design B --run "$RUN"` (substitute A for the A sweep and confirmation), then `swift run lisa-verify guide <cell>`. Use the pair in printed order and printed condition. Optional `--devices` and `--condition` must match.
  2. Enter run ID, case ID, role, pair, condition and nonce on both Results tabs. Choose design in Nearby, check the mirrored harness role, leave rejoin and selection probe off, use forward-secret-only for real A. Press Stop on both **before** changing faults. Use a fresh Start for each direction, preserving the cell nonce. Keep both foreground except for the instructed interruption.
  3. If confirming A, exercise the A identity fault both ways first. Retain those directions under this nonce. For each full cell on **either** design complete steps 4–6 with every applicable refusal and both headers. Skip only directions already measured in that cell. If pausing for review or stopping for safety, Stop, Finish and import immediately and list the omitted work. A bounded confirmation alone is partial. Never repeat a proven violation for coverage.
  4. Healthy round: no fault, Start both within a second. Check peer labels, matching surviving code, deduplication, TLS and completion of 100 timed frames, budget frame and 20 clock exchanges. If there was no overlap, Stop and repeat the healthy round up to twice. If still missing, leave deduplication open and continue with the other exercises. Choose the same shared timing code on both before Finish. Wait for the displayed completion, never guess from the code alone.
  5. For **kill**, after a healthy baseline without an intervening Stop choose the same actor and trigger in Exercise on both. Press Arm on both, compare the baseline code and wait for both saved acknowledgments. Force-quit only the actor. Reopen that build (§9.2 step 9). Recover the pending exercise, verify the changed launch and confirm the action. If the baseline or action is unavailable, record the incomplete exercise and move on. After the kill exercise has ended press Stop on both. For **Wi-Fi**, Start both fault-free for a fresh healthy baseline and arm Wi-Fi instead. Turn Wi-Fi off and on in Settings on the actor, return to the original network condition and confirm the cycle. For each trigger, after the action confirm on both, Resume on both and wait for the new matching authenticated code and completion. If interrupted unexpectedly, Abort and repeat once from a new healthy baseline, then record any gap. Ordinary Reconnect now earns neither check.
  6. After the applicable rounds below, Stop, verify the selected timing code if available, Finish and import from both. Check the report for each direction. Before any cell retry return even failing evidence. A fresh `pair-session` replaces ordinary cell checks only. Permission has its own retries. Any proven decisive security failure survives under every later nonce, in any import order. If further testing stops, report remaining gaps under D-79.6 and §1.13. Never provoke a failure to resolve selection.

- **The refusals,** for both designs after the healthy and reconnect rounds, one exercise each from each device as the faulting side: wrong exporter binding, unenrolled identity, **and** unenrolled operation key (separate checks; leaving one out keeps it open).
  - The two unenrolled faults change only the sessions the faulting device starts itself. A session the other device starts still uses enrolled keys and doesn't count, so keep both apps running for a few seconds after Start, until the faulting device has dialed.
  - For a check capable of passing, require evidence of that refusal. A dropped link, a garbled reply or an unrelated failure is recorded as such and decides nothing, so retry once under the same nonce with a fresh connection and trial where applicable. If still incomplete, preserve the gap and continue other safe exercises before Finish. An A identity trial with no positive observation stays inconclusive.
  - **In Design B, the unenrolled identity is a one-dial trial.** Run the Nearby proof on the cell's two devices only, so that the faulting device sees a single peer. On the peer select Trial listener with no fault and Start first. On the faulting device choose the fault and press Start: the app makes a fresh identity for this trial, dials that peer once, and doesn't redial. Wait for the terminal result and press Stop on both. Ordinary trial cleanup runs on completion or Stop. Each trial needs its own Start. The check sits on the refusing device, and needs the faulting device's record of the same trial under the same nonce.
  - **In Design A, the unenrolled identity can't pass** (D-79 item 3): it can only fail, if a faulted dial completes TLS and the other device's first message arrives on it. Use the same-connection valid listener hello of step 10a. Neither a pause nor that failure waives the remaining sweep.
- **The oversize frame header, in both directions,** in each full sweep cell (a stop after step 3 leaves these directions unrun): once with the fault on the pair's first device, once on the second. Whichever device carries it sends the header, and the other must refuse it before allocating; each device's record needs its own refusal. When the receiver carries the fault, that session records no timing, and that isn't a timing failure. Timing comes from completed exchanges: the sender's from any full drive, the receiver's only from a session in which neither device carries the oversize fault. A missing direction keeps the cell open.
- **A refusal check that failed** is a decisive failure: no later pass, under that nonce or a new one, clears it.

- **A-27, after ordinary B trials when pursuing B eligibility.** Check `report` for at least two matched distinct ordinary presentations **by each device**. If short, repeat a one-dial trial before that cell's Finish, or redo the whole cell under a fresh nonce. Then on shared Wi-Fi, once per actor (Mac with iPhone, iPhone with Mac, iPad with Mac), run `swift run lisa-verify attempt "$RUN" cleanup-b --device <actor> --peer <witness>`. In Results enter that ID and the printed roles on both. Select B and Cleanup diagnostic on both, with the ordinary roster unchanged.
  1. Confirm shared Wi-Fi and Start on both. Check the same authenticated baseline code, diagnostic ID, round, roles and enrollment comparisons. Both press **Close baseline**, enter the actual closing condition and wait for **Saved** on each screen. This persists the observation without Stop or disposal. Compare both displays. The witness stays in **Wait**. The actor acknowledges the witness’s saved state, then presses **Prepare interruption**. The app requires its own durable close, healthy baseline and acknowledgment. It cannot verify the other device’s storage. If either save is missing, Finish incomplete instead. Wait for “Trial key and certificate saved — force-quit now”. No dial uses this trial.
  2. Force-quit only the actor at that checkpoint without Stop. Reopen the same build and inspect Recovery for discovery, deletion, re-query and the unchanged enrollment. Do not provision again. Both record the intentional gap and actual restored condition. Only with safe preservation and original conditions, Resume on both to open the successor interval, run the fresh healthy session and compare codes. Both close that interval explicitly at **Finish exercise** and import both files from each. For partial results Finish records unavailable observations and permits export without a successor. The harness checks both saved histories independently.
  3. With missing or conflicting conditions, no checkpoint, normal cleanup or an interrupted sweep, record the gap. After safe recovery repeat incomplete diagnostics with a fresh ID. Stop on residual material or lost enrollment and return diagnostics. §4 D-79.11 governs credit.
- **E-1.** For each of `OV-APPLE-X1-FETCH-01` through `-09` on **each** device run `swift run lisa-verify attempt "$RUN" <case> --device <d>` and `swift run lisa-verify guide <case>`. Enter the case and attempt in Results. Use the sheet's controlled host, certificate, DNS and listener setup and §12.5's exact subcases. In Fetch select the subcase, confirm its setup, enter the test URL where applicable and press Run. Record actual listener and environment observations for that execution before Finish. Check each displayed reason. For 08 connect the intended split-tunnel VPN first, confirm that configuration and connectivity before Run and confirm whether it stayed connected through the last hop. For 09 use the verified synthesis network for positive discovery and run the platform controls. For the SDK comparison use `SDK=macosx` for Mac or `SDK=iphoneos` for iPhone and iPad. On the Mac run this block after setting `SDK`.

  ```sh
  if PROOF_SDK_PATH="$(xcrun --sdk "$SDK" --show-sdk-path)" && [ -n "$PROOF_SDK_PATH" ]; then
    if grep -r nw_nat64_copy_prefixes_async "$PROOF_SDK_PATH/System/Library/Frameworks/Network.framework/Headers"; then
      echo "Inspect matches for an actual declaration"
    elif [ "$?" -eq 1 ]; then
      echo "No match in the searched headers"
    else
      echo "SDK observation unavailable"
    fi
  else
    echo "SDK observation unavailable"
  fi
  ```

  Record yes for a declaration, no after a successful search of the intended readable headers without one, or unavailable on any lookup or search problem. Keep paths and output local.
  - Finish and import even if prerequisites are missing. For an ordinary environment or tooling gap restore the intended conditions and use a fresh attempt when safe. Never repeat a demonstrated prohibited operation to fill coverage. Stop unsafe work and list the unmeasured requirements. Do not count an unavailable network as policy enforcement. Never enter secrets or personal URLs.
  - Check latest attempt, effective verdict, required and missing measurements, blocked work and outstanding findings separately. Preserve any confirmed violation for the owner even across tries. A retry cannot clear that platform block. Follow §12.5 for remediation and renewed proof.

- **Sheet assumptions.** Use §13.2. For example, if observed, run `swift run lisa-verify assumption "$RUN" S-1 --status not-held --observed "Accepted session ended during confirmed listener replacement"` or `swift run lisa-verify assumption "$RUN" S-3 --status held`. Supply only facts you observed. A negative needs a short redacted explanation (500 characters maximum, 280 returned). Omit names, paths and identifiers. `observe` only adds a note.

### 9.4 If a plan's target needs re-adding

1. Stop if the unchanged plan cannot be used. Keep the blocked build evidence. Needing a repair does not mean a repair occurred.
2. If you actually re-add the target or change any plan option, even temporarily, record the repair immediately (§9.5). Keep the diff locally. That try cannot verify X1.
3. A corrected plan requires a new approved commit and a fresh try.

### 9.5 At the end of a try

If you ever repaired a plan, even after an earlier declaration, record it immediately, substituting a short redacted description. It cannot be withdrawn. Use diagnostic export only.

```sh
swift run lisa-verify assumption "$RUN" test-plans --status repaired --observed "Re-added the test target"
```

After all actions, imports and corrections, stop testing and review `swift run lisa-verify report "$RUN"`. Read any outstanding bundles. For complete setup and an unrepaired try with intact provenance, declare that fact **at publication**. Use a fresh directory directly under the recorded try each time.

```sh
swift run lisa-verify export "$RUN" --redacted-set "$TRY/returns-01" --test-plans not-repaired &&
swift run lisa-verify report "$RUN"
```

The set command first checks exclusive publication against disposable targets on this volume. Require a successful control, publication and `report` showing A-33 locally held for this exact destination and set. On failure, unsupported storage or missing confirmation, withhold the set, preserve the directory, and use a fresh directory in the same try and fresh declaration after correction. If unavailable, return diagnostics only. Never test collision on your real returns.

Share only §11.1's four files together immediately after plain `swift run lisa-verify report "$RUN"` identifies that exact set as current and intact with four regular files only. Repeat report just before sharing if time has elapsed. If extra or hidden members, links, identity changes or other discrepancies appear, withhold it and use a fresh name. Never edit the old directory to recover. It can show open cases. On interruption retain all files and use `returns-02`, then the next unused number. After any further testing, discovery, correction or later import that changes evidence, recheck and replace the whole set, telling the reviewer which earlier set is obsolete. Never combine sets. Keep raw evidence local.

For a single diagnostic, including an observed checkout mismatch, repair or no declaration, use `swift run lisa-verify export "$RUN" --redacted "$TRY/diagnostic-01.json"` (optionally `--device iphone`). Use a new filename on retry. No diagnostic supports sign-off.

**If the try's setup isn't recorded complete,** don't go by which files exist: run §9.1's `x1-status` line for that try. If the try has a run, it prints that run's diagnostic export command, of this form, with every value filled in and quoted; use it from the trusted matching checkout in §9.1 without entering the failed try:

```sh
swift run lisa-verify export '<run-id>' --home '<harness home>' --redacted '<try folder>/return-run.json'
```

If the named file exists use a fresh suffix. It needs no `env.sh` and no repair declaration; facts the try never reached read `unavailable`. A try without readable run metadata has nothing to export as a run; the next try's return lists it from the ledger, with the state it stopped in.

## 10. Worked examples, traced to the reviewer's verdict

The values are synthetic: run `R`, commit `C` (40 hexadecimal characters). Every step that needs a real Apple run carries its assumption (§13). T1–T11 execute these traces on synthetic evidence.
Use valid full IDs and paths in fixtures. Each example stands alone. Out-of-order and blocked traces inject evidence at the named boundary to test the evaluator. They do not instruct the owner to bypass a stop or checkpoint. All four-scope examples use §9.5 unless marked diagnostic.

### 10.1 The Mac path, in its real order (G1)

| # | Owner action | Harness result |
|---|---|---|
| 1 | §9.1's line with `1` and `C` | Run `R`, at commit `C`, source `head`, registered in the ledger; the xcconfig; generation clean; the printed `env.sh` sourced |
| 2–4 | DerivedData `$TRY/mac/dd`; before-build checkpoint; Build For Testing; export | `build.txt`, with the identity line (action `6f1c2d4e`; `model` and `device-sha256` possibly empty) [A-2, A-3] |
| 5 | `attach-build R OV-APPLE-X1-01 --log … --derived-data …` | "accepted"; the log's sources under this try's worktree; `Debug/LisaProof.app` from the `CodeSign` path, and one `.xctestrun` for `X1-macOS` in `Build/Products/`; fingerprint `9b0e…` recorded; plans listed; watch unchanged and clean; `$TRY/mac/paths.sh` written regardless of hand-log location [A-8, A-14, A-25] |
| 6 | `preflight … --run R --case OV-APPLE-X1-01` | macOS keys; signing team = run's = profile's; app ID authorized; `com.apple.security.get-task-allow` true; fingerprint `9b0e…`, as recorded at attachment; `ready` and first installation token [A-13] |
| 7–8 | before-test checkpoint, Test Without Building; `read-xcresult R OV-APPLE-X1-01` | one new bundle in the Mac's folders, `attribution: app-build`; both tests passed; 0 system failures; the three attachments present, kept by `.keepAlways` [A-7, A-9–A-11, A-16]; app build `6f1c2d4e`, the ready preflight's; **"accepted, pending qualification"** |
| 9 | `open "$APP"` | "This build": `C`, `6f1c2d4e`, `9b0e…` [A-1] |
| 10 | Self-check with token, launched path, ID and both versions matched; import | The record: PASS, macOS, `macosx27.2`, `C`, `6f1c2d4e`, `9b0e…` |
| 11 | `report R` | `OV-APPLE-X1-01: PASS (qualified build 6f1c2d4e)`; `smoke mac: PASS` |

**The reviewer sees:**
- `x1.devices.mac.e2.verdict = "PASS"`;
- `x1.devices.mac.smoke.verdict = "PASS"`;
- `x1.devices.mac.smoke.runs[0].outcome = "passed"`;
- `x1.devices.mac.smoke.runs[0].attachments.{commitMatches, appBuildQualified} = true`.

Before step 10, the same fields read `smoke.verdict = "pending qualification"`.

### 10.2 A delayed observation, with its captured configuration (G6)

1. **The setup:** in run `R`, cell `OV-NEAR-MI-01`, design B, nonce `N1`. The Mac's fault picker is "wrong exporter binding". Start captures origin `O1`, with fault wrong-binding and the B suite policy.
2. **The pending report:** the Mac's session report is still pending when the owner presses Stop. In this late-delivery fixture, explicitly close the old round and preserve its partial Finish with pending evidence flagged. The owner sets the fault picker to "none", runs a second `pair-session OV-NEAR-MI-01 --design B --run R` (nonce `N2`), and enters `N2`.
3. **The late report** arrives.
   - It is interpreted with `O1`'s captured fault, so it locally observes the negative peer verdict for `wrong-binding-refused`, not a plain session.
   - It is written to `R`'s store with origin `N1`.
4. **Under `N2`:** the harness counts only `N2`’s ordinary entries. The late entry is ignored ("other nonce", 1), and `N1` is superseded.

**The reviewer sees:**
- `x1.n1.designs.B.cells["OV-NEAR-MI-01"].status = "waiting"` (wrong-binding not yet observed under `N2`);
- `….sender.ignoredEvidenceEntries = 1`;
- `….supersededNonces = 1`.

**The fetch variant:**
1. The iPhone's owner observation for `FETCH-03` is set under attempt `a1`.
2. A new `attempt` issues `a2`, and Finish runs under `a2`.
3. The `a1` observation isn't counted, so `x1.e1.cases["OV-APPLE-X1-FETCH-03"].platforms.iOS = "waiting"` (owner observation not recorded under `a2`).

### 10.3 Matching metadata, disjoint sessions (F3)

**The setup:**
- **The cell:** `OV-NEAR-MP-02`, design B, current nonce `N7`. Both builds are qualified.
- **The fixture:** both local Finishes claim success and match the metadata. Supply disjoint session evidence, including the would-be paired reconnections. The claims cannot decide either role.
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

**The situation:** in try 1 (run `R1`), all three builds including the Mac's build `6f1c` and the iPhone's `a7d0` are qualified, and `MI-01` (B) is credited on both. Against the sheet, the iPhone's app is then replaced by a separate checkout’s Product › Run build (`b2e5`), and `MI-02` (B) is finished on it.

**`R1` after the foreign import alone, before declaring the replacement:**
- `MI-02` (B) is "waiting: the receiver's record isn't credited: b2e5 isn't this run's iPhone build";
- `x1.devices.iphone.uncreditedRecords = [{case: OV-NEAR-MI-02, reason: "not this run's build"}]`;
- E-2 `-02` is still PASS (`a7d0`);
- coverage is open.

Immediately declare the known change per §9.2. Historical qualification of `a7d0` remains visible, current E-2 waits, `MI-01` loses current credit and the prior set is stale. A rebuild within the original try instead requires branch (b).

**Branch (a), a reinstall,** possible only while `a7d0`'s product is still in `$TRY/iphone`: `preflight` on the `APP` of `$TRY/iphone/paths.sh` still ends with `ready` and `a7d0`'s fingerprint (J7). If `b2e5` was built into the same DerivedData, it replaced that product, and only branch (b) remains. Otherwise resume that pending installation replacement and reinstall it (§9.2 step 9):
- "This build" shows `a7d0`.
- Requalify the new installation via E-2, check enrollment continuity, and replace all affected positive dependencies, including both sides of `MI-02`, under fresh issuances.
- `R1` continues. The foreign product is never accepted as a second build.

**Branch (b), a new build is needed:**
- **A new try:** the owner runs §9.1 with `2` and `C`, which creates run `R2`, a new worktree and new folders.
- **Redone:** all three destinations and all of N-1 and E-1 are redone in `R2`.
- **Kept:** `R1` remains preserved with its history and invalidation.
- **The reviewer sees:**
  - `R2`'s four returns;
  - in `return-run.json`, `x1.otherTries = [{run: R1, complete: false, e2: {...}, uncreditedRecords: 1}]`.

  `R1` is disclosed, never merged.

### 10.5 A genuine compile failure, and a crash after a green run (G3, H4)

**The compile failure, through the owner's command:** `x1-cli "$RUN" ipad --try "$TRY" --udid …`.
1. `x1-cli` checks the run, home, worktree and try, opens its receipt, then runs `xcodebuild`, which exits 65 with an `error:` in `SwiftCompile … ProbeDialer.swift`. There is no identity line and no `.xctestrun`.
2. `x1-cli` finalizes the receipt with the log's SHA-256 and attaches the failed log, which matches it, writes `FAILED (step build, status 65)`, and stops before `preflight`.

The reviewer sees:
- `x1.devices.ipad.e2.verdict = "FAIL"`;
- `….builds[0].build = {attribution: "x1-cli", destination: "proven", destinationSource: "receipt", failure: {class: "compile", firstErrors: ["Proof/Fetch/ProbeDialer.swift:<line>"]}}` (V5);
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

For the first three rows supply B's complete paired fixture, qualified builds, current permission, authenticated shared timing, both reconnections, refusals, budget, deduplication and both oversize directions. Add one ordinary completed 40-frame receiver echo to the first nonce. Vary import order. All other rows are independent. A single check's PASS implies no aggregate PASS. Any B eligibility example includes all three A-27 qualifications.

| Sequence | Verdict the reviewer sees |
|---|---|
| `MI-03` (B), `N3`, full evidence then short completed echo | `x1.n1.designs.B.cells["OV-NEAR-MI-03"].status = "FAIL"` |
| Same evidence in reverse order | FAIL |
| Then complete B fixture under `N4`, without the short echo | Cell PASS, `supersededNonces = 1`. In the A analogue only the timing failure clears. With the A identity exercise inconclusive the cell remains inconclusive |
| Confirmed prohibited FETCH-02 dial on iPad in `a1` with later success | Historical violation. Platform FAIL |
| Then issue `a2` and qualify it successfully | Latest PASS, effective FAIL. If `a1` had only a tooling gap, both would be PASS |
| `MI-03` (A), sender, nonce `N3`: `wrong-binding-refused` FAIL, then PASS, **then one Finish** (H1) | The record's check is FAIL (`decidedBy` the FAIL entry), so the cell is `FAIL` |
| Only the unenrolled-identity fault run under `N3` | `unenrolled-operation-key-refused` open; B uncorroborated without the peer, A inconclusive without acceptance evidence |
| A FAIL entry whose origin names the receiver's role on the sender's record | Set aside as "wrong endpoint"; the cell isn't decided by it |
| A FAIL record from the iPad, as receiver, on `MI-03` (pair `mac,iphone`) (J4) | "not credited: wrong endpoint"; the cell isn't FAIL |
| The sender's credited FAIL on `MI-03`, with no receiver record (J4) | `FAIL`: a failure needs no shared session |
| Under `N3`, the receiver's echo interrupted by a force-quit, then a complete exchange (J5) | `100-frames-timed` PASS on that record, with one interrupted entry listed |
| N15’s complete `pair-session OV-NEAR-MI-01 --design B --run "$RUN" --devices mac,ipad --condition shared-wifi` or N16’s single condition change from the positive | Step 29 catalogue diagnostic, no issuance |
| `MI-03` (A), the Mac faulting with wrong exporter binding, the link dropping before the verdict (L2, U2) | `receive-interrupted` on the Mac's record, deciding nothing; open until a later pass under `N3` shows `peer-verdict-negative` |
| `MI-03` (A), with no oversize exercise (L2) | `oversize-header-refused` open in both records; the affected check waiting. The cell stays open with §12.5 precedence |
| `MI-03` (A), the Mac configured with the unenrolled operation key: the iPhone's healthy session to the Mac first, then the Mac's faulted dial, refused by `verdict [0]` (U1) | `unenrolled-operation-key-refused` PASS on the Mac's record, from the dial; the healthy session decides nothing about it |
| The same, with the faulted dial first (U1) | The same |
| `MI-03` (A), the oversize header from the Mac only (U3) | The iPhone's oversize check PASS, the Mac's open; the affected check waiting. The cell stays open with §12.5 precedence |
| `MI-03` (B), the Mac's one-dial trial presenting a one-use pin: its TLS error, and the iPhone's verify block refusing that pin on its one inbound connection (U2; changed, RV3) | The iPhone's `unenrolled-identity-refused` PASS, corroborated by the same one-use pin on the Mac's trial record |
| The same, with the Mac's trial record under `N2`, not `N3`, or its pin also presented in a second trial (V2, RV3) | Open, "uncorroborated"; a later matching trial under `N3` passes it, with a new pin |
| `MI-03` (B), the iPhone's inbound trial connection latching `.ready`, its unrostered leaf read from it, then refused `unknown-peer` by the iPhone's runner (V2, RV3; changed, CX3) | `unenrolled-identity-refused` FAIL, decisive: `x1.n1.designs.B.decision = "failed"`, and a pass under a new nonce changes nothing |
| `MI-03` (B), the Mac's trial dial latching `.ready`, then failing on its first read, while the iPhone's verify block rejected the one-use pin on its one inbound connection (RV3) | Listener check PASS: under TLS 1.3 the dialer can finish before the listener decides (A-28); the Mac's latch is listed |
| `MI-03` (A), under `N3`: the iPhone, as receiver, carrying the oversize fault, so the Mac's drive refuses its header and ends short; then the Mac carrying it, after a full exchange; then a session with no fault (V3) | Both records' `oversize-header-refused` PASS; `100-frames-timed` PASS, the Mac's from its full drives, the iPhone's from the no-fault session's echo; the short drive records no timing |
| `MI-03` (A), the receiver's echo ending "done" after 40 frames (V3) | `100-frames-timed` FAIL on the receiver's record, which a new nonce can supersede |
| Design B: all nine cells PASS; Design A: §10.10's decisive FAIL (V4; changed, RV2, RV4) | `x1.n1.designs.B.decision = "eligible"`, `A.decision = "failed"`; `x1.n1.selection = {concluded: false, outcome: "open"}` |
| Design B: eight cells PASS, and `IP-03` uncorroborated (V4; changed, RV2) | `IP-03` stays open; `B.decision = "undecided"`; `x1.n1.selection.concluded = false`; X1 open |
| `MI-01` (A), the Mac's faulted dial latching `.ready` under `N1`, with the iPhone's frame on that connection; that record imported after a retry `N2`'s timing PASS (RV4; changed, CX2) | `MI-01` (A) FAIL, decisive; Design A failed, in any import order and after any number of re-imports |
| Design A's cells under the paused sweep, never run (RV2) | Listed `not run`; Design A `undecided` unless real-cell evidence decides it |
| `MI-01` (A), the Mac's faulted dial latching `.ready`, then failing on its first read, with no frame from the iPhone (CX2) | Listed; the identity check `inconclusive`; Design A not failed by it, since TLS False Start could give that latch (A-28) |
| `MI-03` (B), a trial dial that never arrives, and the iPhone's only inbound connection, enrolled and unrelated, latching `.ready` with an unreadable leaf (CX3) | No FAIL; the check uncorroborated |
| Both sweeps complete. Design A: `MI-01`'s ordinary `100-frames-timed` FAIL standing in the returned exports, no decisive failure; Design B: nine PASS (CX4) | `A.decision = "failed"`, `B.decision = "eligible"`, `x1.n1.selection.outcome = "one eligible"` |

### 10.7 A blocked window build, then a new try (H3)

1. Try 1, run `R1`: the Mac passes by the window. The iPhone's window export has empty device fields; `attach-build` records it as blocked and prints "start a new try and use x1-cli for this device".
2. The owner runs §9.1's line with `2` and `C`. Run `R2` is created, and the line sources try 2's `env.sh` only once try 2's setup has finished.
3. In `R2`: the Mac by the window, the iPhone and the iPad with `x1-cli`, then N-1 and E-1.
4. `R1`'s files are untouched.

The reviewer sees, in `R2`'s `return-run.json`:
- `x1.otherTries = [{run: R1, complete: false, devices: {mac: {e2: "PASS"}, iphone: {build: "blocked"}}}]`;
- `x1.tryLedger = [{try: 1, ready: true}, {try: 2, ready: true}]`;
- `x1.devices.iphone.builds[0].build.destinationSource = "receipt"` even when both device fields and invocation are absent. A-2 and A-5 reflect those absences separately. Neither prevents qualification [A-2, A-5].

### 10.8 A no-bundle report, an old green bundle read late, then a later pass (U4)

1. In a kit-only chronology fixture, inject historical actions directly as in S17. This sequence bypasses the window checkpoint producer. At 10:00 the iPhone's test action passes, and its bundle (`<bundle-1>`) isn't read yet.
2. At 10:05 a second test action ends without a bundle. At 10:06 inject the corresponding historical report for `--no-bundle`, so its `reportedAt` is 10:06.
3. At 10:07 `read-xcresult` reads `<bundle-1>`: a passed run that started at 10:00, before 10:06, so it doesn't resolve the report. The row reads "tooling failure, unresolved".
4. At 10:10 a third test action passes (`<bundle-2>`, started 10:10). Read at 10:12, it resolves the timing uncertainty only. The unexplained checkpoint gap remains.

The reviewer sees `x1.devices.iphone.smoke.runs = [{index: 0, outcome: passed, referenceTime: 10:00}, {index: 1, outcome: unresolved-tooling, attribution: owner-observed, referenceKind: reportedAt, referenceTime: 10:06, resolvedBy: {index: 2, startedAt: 10:10}}, {index: 2, outcome: passed, referenceTime: 10:10}]`, and the chronological resolver. This injected history lacks checkpoints and cannot establish sign-off. X9’s separately checkpointed counterpart earns PASS with qualification.

### 10.9 Design A's probe, then the paused sweep (V1; changed, RV1, RV2)

1. In run `R`, `pair-session OV-NEAR-PROBE-A-01 --design A --run R` issues `P1`. Both devices carry `unenrolled-identity`, with forward-secret suites. Each device ends three outgoing and three incoming connections, all failing at the TLS layer before `.ready`: outgoing with status `s1`, incoming with `s2`. The Mac's evidence is exported twice, the second export repeating the first's connections; both files are imported, and each connection counts once.
2. `OV-NEAR-PROBE-A-02` (`P2`): no fault, the Mac on diagnostic plain PSK, the iPhone on forward-secret suites. Each device ends three outgoing and three incoming connections, all failing at the TLS layer before `.ready`: outgoing with `s3`, incoming with `s4`.
3. `OV-NEAR-PROBE-A-03` (`P3`): three authenticated terminal connections each way on each device. In all three probes save both opening and closing confirmations, compare histories and use Repeat round within §9.3’s bounds. Count distinct terminal connections on each side and direction only within jointly confirmed rounds. Local totals are provisional.
4. `report R`: "Design A probe: diagnostic-pattern-observed (Mac and iPhone, shared Wi-Fi only). Diagnostic; no cell is decided by it. A sweep incomplete."
5. In this provisional branch the owner pauses A and runs Design B's cells, and no Design A cell.

**The reviewer sees:**
- `x1.n1.probeA = {outcome: "diagnostic-pattern-observed", scope: "mac-iphone shared-wifi"}`, with each case's aliased nonce, the counts per device and direction, and the status sets `{s1}`, `{s2}`, `{s3}`, `{s4}` as numbers;
- `x1.n1.designs.A.decision = "undecided"`, every Design A cell `not run`, and `x1.n1.selection.outcome = "open"` beside Design B's result.

**Had the iPhone's A-02 inbound side shown only transport errors,** the outcome would be `inconclusive`, with the same pause. **Had an A-01 dial latched `.ready`,** it would be `tls-completed-unenrolled`, and the owner would run `OV-NEAR-MI-01` (A) once (§10.10).

### 10.10 Design A failed, Design B eligible with incomplete A sweep, through the report and the returns (new, RV4, RV7)

1. The probe gives `tls-completed-unenrolled`: one of the Mac's A-01 dials latched `.ready`.
2. `OV-NEAR-MI-01` (A), nonce `N1`. The Mac's faulted dial latches `.ready`, recorded as `readyLatchedAt` before the TLS facts are read. The exporter read then throws, but the iPhone's hello arrives on that connection and is recorded (`peerFrameAt`) before the session ends; the iPhone has no record of that connection. The owner Finishes `N1` on both devices, but imports only the iPhone's two files in this adversarial trace.
3. Inject a later issued `N2` with paired timing PASS and identity inconclusive. Import both devices' results and evidence for `N2`, then the Mac's two `N1` files. The owner normally stops on the decisive event.
4. Design A's other eight cells are never run. Design B passes all nine cells, with every corroboration and both oversize directions, both reconnections, current endpoint conditions, permissions and A-27.
5. `report R`, then one four-file set.

**The reviewer sees,** in `report` and in each of the four returns, as its scope allows:
- `x1.n1.designs.A.decision = "failed"`, with `decisiveFailure = {cell: "OV-NEAR-MI-01", role: "sender", check: "unenrolled-identity-refused", nonce: "<nonce-k>"}` in the run's, the Mac's and the iPhone's returns. `<nonce-k>` is the alias the same export gives `N1` in its own `results[].pairSession.harnessNonce`. The iPad joined no `MI-01` session, so its return gives the same decision and `decisiveFailure`, with `nonce: "out of scope"` (CX7);
- Design A's eight other cells as `not run`, blocking conclusion;
- `x1.n1.designs.B.decision = "eligible"`, and `x1.n1.selection = {concluded: false, outcome: "open"}`;
- no raw nonce, session code, connection ID, trial ID, pin or pin digest anywhere. The iPhone's return holds none of the Mac's records, and the two returns' aliases are drawn independently.

The same results follow when the files are imported in another order, imported twice, or read after the store is reopened. **Without the Mac's `N1` acceptance evidence, or with its latch but no frame,** Design A is `undecided`, `selection.outcome = "open"`, coverage is open, and X1 can't close (X12). **With a decisive failure in each design,** the outcome is `both failed: redesign to the owner`.

### 10.11 Build receipts: a sparse success, failures, duplicate bytes and tampering (new, RV5)

In try `T`, run `R`, each line through `attach-build`, `report`'s E-2 row and the device's return (`builds[].build`):

| Log | Ownership | Destination | Class | E-2 |
|---|---|---|---|---|
| The iPhone's `x1-cli` success: required compile, link and success markers, identity line with empty device fields, no invocation line, no `CodeSign` path | `x1-cli`, by its receipt | the iPhone, `destinationSource: receipt` | success | the product found under the receipt's DerivedData and accepted; pending until the preflight is `ready`, the installed comparison matches and the self-check passes, then PASS |
| The iPad's `x1-cli` build, a `SwiftCompile` error | `x1-cli` | the iPad, by its receipt | compile | FAIL |
| The Mac's `x1-cli` build, a signing failure | `x1-cli` | the Mac, by its receipt | outside compiling | waiting |
| In another try, the iPhone's and the iPad's `x1-cli` builds failing alike at package resolution, byte-identical logs | each `x1-cli`, by its own receipt | each its own device | outside compiling | both waiting; neither refused |
| In a third try, the iPad's receipted log, one byte changed between its receipt's finalizing and its attachment (a fixture) | refused as tampered, before any fallback | — | — | waiting |
| In a fourth try, the iPad's `x1-cli` killed after opening its receipt; its log, or a copy, then attached by hand (CX5) | refused: the receipt was never finalized | — | — | waiting; the next try builds it |

**The reviewer sees,** in the iPad's return, `builds[0].build = {attribution: "x1-cli", destination: "proven", destinationSource: "receipt", failure: {class: "compile"}}`, and no path, digest of a path, or UDID.
For the iPhone verify A-2 and A-5 independently, including missing invocation. Check the common verdict in all scopes and the detailed build only where in scope. Open or tampered receipts and any contradictory field refuse attachment even when another field agrees.

### 10.12 Static walkthrough of the owner paths

These are expected transitions. Only the owner can establish actual device behavior.

| Path | Expected next state and recovery |
|---|---|
| Fresh setup and three destinations | §9.1 then T1 per device in §9.2 order. Attach, preflight, read pending smoke, compare installed or launched app, self-check, import and qualify before moving on. No cell needed to qualify a build |
| Blocked window or sparse CLI | T7 restarts all devices in the next try. T11 uses the matching receipt, then the same strict preflight, smoke, mobile installed check and self-check |
| Observed clean commit switch and restoration | W8 leaves the try disqualified. Return diagnostics, start fresh |
| Interrupted B diagnostic | Recover the journal before provisioning, compare enrollment and import both sides. N32 separately gates B without adding a cell |
| Corrected denial | N31 updates existing roles from a new device attempt. No rebuild or automatic cell replacement |
| Kill and Wi-Fi | Two independent arms and successor joins in N30. A normal restart, missed observation or stale peer keeps the affected exercise open |
| Qualified and invalid VPN exercises | E5 accepts scoped retrieval or supported policy stop. Offline or wrong environment requires correction and a fresh attempt |
| A inconclusive beside nine B passes | T9 and X12 keep selection and X1 open pending §1.12 |
| Late superseded decisive evidence | T10 and X11 recompute even after an ordinary retry. Supersede any previously published set |
| Interrupted publication | X13 retains private partial outputs. Revalidate and use a fresh destination and declaration. Share only one confirmed set |
| Repaired plan in a complete setup | W4 and W9 retain the correction, diagnostic only, new try |
| Incomplete setup | Y3–Y12 use `x1-status`. Export a diagnostic for a readable run, otherwise disclose through the ledger. Recover missing `env.sh` only when all five facts hold and activation validates |

### 10.13 Combined scenarios for future verification

These are predicted outcomes. Use the existing fixtures and checks at their assigned phases.

| Scenario | Sequence and required result |
|---|---|
| A · N35, X11 | Qualify I1, replace and qualify I2, then import old I1 work. No old positive returns. After publication a distinct late proven I1 violation immediately stales the set on import and changes the effective decision, even with I2 current. |
| B · S19–20 | Reconcile the sole truncated artifact, checkpoint again, pass strictly later and publish. Discovery of a newly readable version stales the set and marks unread. Ingestion gives mismatch or FAIL for wrong plan or crash respectively. |
| C · E4, E8 | Invalid environment, confirmed breach, qualified retry. Current PASS, historical and effective FAIL in either import order. A duplicate adds nothing. |
| D · N35–37 | Replace only a witness. Invalidate its paired cells and witnessed A-27 as well as its own work. One unconfirmed condition still blocks fresh credit. Preserve adverse history. Undecided A and incomplete B leave selection open. |
| E · X13–15 | After successful controls interrupt publication after rename. No local confirmation, no reuse of that name. Fresh controls, name, declaration and four files can qualify. A changed input supersedes them. |
| F · CR, C4 | Check final uncommitted bytes in C1, replay each authored version in CR, commit in order only after its checks, then compare the actual committed blobs with their phase manifests and run C4 controls. |
| G · Y13–14 | Exchange two valid files. Both recoveries refuse even under inherited variables. A separate start encountering an empty existing parent leaves it intact. A valid missing-file recovery reconstructs only its recorded try. |


### 10.14 Revision 16 integration traces

Use the named tests in their existing phases. These are predicted results, with no claim of execution.

| Trace | Required result |
|---|---|
| A · P21, N35 | I1 passes. Issuing I2 stales publication and dependent work immediately. A missing installed read waits, contrary metadata or two markers dispute I2. Smoke waits for qualification unless independently adverse. Delayed I1 cannot help. Explicit I3 with fresh readings can recover current qualification subject to historical failures. |
| B · E8 | Controlled 09 failure with missing SDK evidence blocks the platform while measurement remains incomplete. A later partial attempt still lacks work. A late historical violation joins the adverse set without filling a current gap. |
| C · Y15 | Reject A with B’s try on build, test and recovery before effects. Reactivating A permits its unused operation. Damaged setups retain diagnostics. |
| D · S19, X9 | A partial timestamp and old pass do not resolve a pending window test. Confirmation fixes the bound. A distinct later pass can resolve uncertainty. Newly readable bytes stale the set on discovery and adverse ingestion takes precedence. |
| E · O37, N32 | An absent witness close prevents a valid preparation acknowledgment. Even if the actor proceeds on mistaken input and cleanup succeeds, B remains open. A fresh paired diagnostic may supply missing evidence but cannot clear a confirmed defect. |
| F · N33 | Three candidates on each side may give only two jointly admissible connections. At the bound Finish short. Later saved evidence can qualify under the same current nonce. The qualified A-01 latch trigger remains independent. |
| G · O34 | Cancel generation one and begin two. The old rejection stays stale. A separate valid rejection under two binds on its own facts and still needs paired corroboration. |
| H · F4 | Both files and fixtures match manifests. A debug-dylib omission in either implementation fails the golden. Executable and dylib substitutions must change the expected result. |
| I · X15 | Additional members or an equal-byte symlink after confirmation revoke shareability on recheck. Keep old contents. Publish fresh to a different name, with four members and local receipt only. |
| J · X6 | From complete coverage remove one FETCH Finish. The waiting guard alone blocks. Restore the baseline before changing A from failed to undecided. The design guard alone then blocks. |


## 11. The redacted return

### 11.1 Returned, and kept on the Mac

- **Returned:** `return-mac.json`, `return-iphone.json`, `return-ipad.json` and `return-run.json` (export version 2, one current validated directory containing exactly those four regular files, no additional file).
- **Kept on the Mac:**
  - the logs, `.xctestrun` files and preflight text;
  - the result bundles, with their screenshots, hierarchies and attachments;
  - the app's traces;
  - the run store, including `local-sensitive.json`.
- Any extra diagnostics require the owner’s separate choice and redaction. Keep raw diffs, network data, journal entries, keys and identifiers local.
- **Unresolved and blocked logs** stay on the Mac; the return names only their class and attribution.

### 11.2 Fields

**Version 1's fields are kept.** In `results[]`, `pairSession.deviceID`, `peerDeviceIDs`, `sessionCodes`, `timedSessionCode` and `harnessNonce`, and `attempt`, are aliases from the export's one alias map, which `x1` shares; they hold within that export only (changed, RV7). Each `results[].checks[]` adds `decidedBy` (`at`, `status`) and `ignored` (counts by reason, including `interrupted`).

**Scope, aliases, and what never leaves the Mac (RV7; changed, CX7).** Every return carries the run's verdict, computed once from the whole run: design decisions, the selection, coverage, effective platform decisions and outstanding warnings, and the probe's outcome. A device's return carries details only of that device and of the pair sessions it took part in, scoped before anything is serialized. One fresh alias map per export covers `results[]`, `x1` and free text alike, nested fields included: each nonce, session code, attempt, device ID, local connection ID, trial, bundle and invocation. Raw pins, pin digests and local corroboration keys appear nowhere, in a field or in free text; a corroborated check carries `corroborated` and `evidenceKind` instead. Numeric TLS statuses and counts are kept.

Extend aliasing to exercise and execution IDs, including every nested reference. Keep installation markers and qualification tokens, checkpoint identifiers, filesystem and receipt identities, and process IDs, checkout and receipt paths, diagnostic journal IDs, tags, labels, enrolled or trial comparison values, pins and digests, VPN configuration, interface names and indices, addresses, DNS data, URLs and headers out of all returns. Use typed observations and safe cause codes. Redact free text before truncation, including short tokens. No unrestricted error descriptions. Only the fresh closeout ID is shared for joining scopes. It conveys no authority.

**Unavailable facts (new, U8).** A fact the harness never observed is exported as `unavailable`, never as `false`, `0` or empty. A diagnostic return marks every sign-off field it lacks this way.

**The `x1` section:**

| Field | Meaning |
|---|---|
| `x1.scope` | `run`, or `device:<d>` |
| `x1.closeout` | `kind` (`set` or `diagnostic`), `setID` for a set, `version` (opaque evidence generation), `declarationCurrent`, `publicationMethod` and common verdict summary for §12.7. Diagnostics have no set ID or qualifying declaration. Currency after creation is checked locally |
| `x1.setup` | `complete`, which is exactly `setupComplete`, D-78 item 16's five facts (V6; changed, RV6); for an incomplete setup, `missing[]` (the facts absent), its `state` (one of item 16's interruption states) and `failedStep`; `registration` (fact 3: `registered` or `unverified`) and `ledgerRunEntry` (fact 4: `present` or `missing`), each reported apart (U7, RV6). A return without `complete` is diagnostic only (L6) |
| `x1.coverage` | `complete`, and `open[]`: every missing measurement or blocked requirement by safe key and reason even alongside a FAIL, each undecided E-2 case, smoke row, E-1 case and platform, and N-1 cell and design, with its state |
| `x1.checkout` | `commitSource`, `cleanAtRunCreation`, `initialHeadMatchesRun`, `rootMatches`, `observationsComplete`, `everDisqualified` and reason codes |
| `x1.checkout.generation` | `at`, `clean`, `planHashesMatchRun`, `xcodegenVersion` |
| `x1.checkout.testPlanWatch[]` | Per step 36 sample, command, stage, time, availability by fact, `headMatchesRun`, `rootMatches`, `clean`, setting match, both plan comparisons to run and `changed`. Preserve missed mandatory samples and failed observations |
| `x1.testPlans` | `repairDisposition` (`not-repaired`, `repaired` or `unavailable`), `everRepaired`, redacted observation, declaration history by version, source, time and currency including corrections. Prior negatives cannot satisfy a later export |
| `x1.testPlans.actions[]` | Per build and smoke run: `source` (`xctestrun`, `bundle` or `none`), and each property D-78 item 15 lists for that source, as `matches`, `differs` or `unavailable`, with `expectedFrom`, the source item 15 names, and `expandedAtRunTime: true` for an environment value left unexpanded (V5); and `optionsEstablishedBy: "samples and declaration"` only when those exist, otherwise `unavailable`, since no artifact carries the plan's other options (U6) |
| `x1.checkout.headAtExport`, `.cleanAtExport` | At export |
| `x1.xcode.version`; `x1.testPlans.listed` | From the preflight; from `attach-build` |
| `x1.devices.<d>.builds[]` | Each with `buildAction`, `fingerprint` (recorded at attachment, L3) and `qualified`, plus `build`, `xctestrun`, `preflight` and `selfCheck`, as revision 5. `build` adds D-78 item 5's three findings (V5): `attribution`, its ownership (`x1-cli`, `log-paths` or `unresolved`, U5); `destination` (`proven` or `unproven`), with `destinationSource` (`receipt`, `identity`, `invocation` or `mac-folder`); for an `x1-cli` log, `receipt` (`matched`, or `refused: changed after its receipt`), never its path or digest (RV5); and, for a failed build, `failure` (`class`, `errorCount`, `firstErrors[]` as repository-relative `file:line`, `exitStatus` or `finalStatus`). `preflight` adds `fingerprintMatchesAttachment` (L3), `signingTeamMatches`, `profileTeamMatches`, `appIDPrefixIsTeam`, `appIDAuthorizedBy` (`exact` or `wildcard`), `teamEntitlement` (`matches` or `absent`), `debugGrant` (iPhone and iPad: `app` and `profile`), `strictVerify`, `developmentAuthority`, `deviceListedExplicitly` and `thisMacListed` |
| `build.destinationEvidence` | Independently for model, device digest, invocation and invocation destination, presence and agreement with requested target where comparable. Preserve absent, conflicting and unavailable separately, including on refused and incomplete receipts. No digest or invocation text. `destinationSource` only when proven |
| `x1.devices.<d>.uncreditedRecords[]` | `case`, `reason` |
| `x1.devices.<d>.e2` | `verdict`, `cause` (for a log that leaves it waiting, its three findings, V5), `qualifiedBuild`, installation sequence, pending, current, superseded or disputed state, journal integrity, exact highest issuance state, installed or launched source, ended test or explicit install basis, ordered comparison outcomes and observation status, target, unique match, ID, short version, build version, Mac path and fingerprint comparisons (match, differs, unavailable or inapplicable), binding match, invalidated scopes and continuity status. Keep actual markers and tokens local |
| `x1.devices.<d>.smoke` | `verdict` (`PASS`, `FAIL`, `evidence mismatch`, `unread test action`, `tooling failure, unresolved`, `pending qualification` or `waiting`), `unreadBundles`, and `runs[]`, each with `outcome` (`passed`, `failed`, `crashed`, `mismatch` or `unresolved-tooling`), `attribution` (`app-build`, `location`, `x1-cli` or `owner-observed`), an `observation` for one the owner recorded (redacted, at most 280 characters), `planEvidence` (by property, as in `x1.testPlans.actions[]`), `index`, `referenceTime` and `referenceKind` (`startedAt`, `reportedAt`, `invocationEndedAt`, `recoveryAt` or unavailable per §12.2), `bundle` (aliased), and `resolvedBy`, only for a distinct later pass, holding the resolving run's `index` and `startedAt` (L4, U4), `plan`, `runner`, `device` (`platform`, `modelFamily`, `physical`, `digestMatches`), `tests[]`, `systemFailures`, `attachments` (`present`, `commitMatches`, `expansionTarget`, `appBuild`, `appBuildQualified`) and `failureMessages` (redacted) |
| `smoke.runs[].readability` | Include checkpoint association, reconciliation basis, confirmed termination, recovery bound and every mismatch reason. Absent, unreadable, partial or readable, `firstFoundAt` for discovery only, original metadata, reference history, direct adjudication or later resolution and links to successor observations. Retain known plan comparisons, mismatches, failures and unresolved timing even after recovery |
| `x1.n1.designs.<A or B>` | `eligible`; `decision` (`eligible`, `failed` or `undecided`), `decisiveFailure` (its cell, role, check and aliased nonce, or `"out of scope"` in a return holding no record of that session; V4, CX7), and `notRun[]`, the cells never exercised, plus `sweepComplete` and missing exercises even on failure; and `cells.<cell>`, each with `status` (`PASS`, `FAIL`, `evidence mismatch`, `inconclusive`, `waiting` or `not run`), `cause`, `currentNonceIssued`, `supersededNonces`, `sharedSessionCodes`, `timedSessionShared`, `peersCrossMatch`, and `sender` and `receiver` (each `credited`, `creditReason`, `cellMatches` (the pair and condition, L1), `endpointMatches`, `platform`, `roleMatches`, `harnessRoleMatches`, `conditionMatches`, `buildQualified`, `status`, `notYetObserved`, `ignoredEvidenceEntries`, and `corroborated` for `unenrolled-identity-refused` and `oversize-header-refused`: `yes`, `no` or `unavailable`, U2, U3, with `evidenceKind` (`one-use-pin`, `session-code` or `ready-latch-and-frame` for A, `bound-listener-latch` for B), never the pin, its digest or the session code itself, V1, V2, RV3, RV7) |
| `x1.n1.probeA` | D-79 item 8's outcome (`waiting`, `inconclusive`, `diagnostic-pattern-observed` or `tls-completed-unenrolled`) and its scope, `mac-iphone shared-wifi`, never transferred. For each of `OV-NEAR-PROBE-A-01`–`-03`, its aliased nonce, and per device and direction raw terminal counts, provisional candidates and distinct jointly admissible totals by round, the applied suite sets, rounds, numeric TLS status sets, and the entries set aside; each latch is listed with whether the listener's frame arrived (CX2); connections appear only as `<conn-k>` aliases. Diagnostic only: no cell field reads it (V1; changed, RV1, RV2, RV7) |
| `x1.n1.selection` | `concluded`, `outcome` (`one eligible`, `both eligible: A priority`, `both failed: redesign to the owner` or `open`), candidate if any, both sweep states, provisional reasons and owner disposition pending. D-79.6 applies. No exception field can grant authority |
| `x1.n1.conditions[]` | Per scoped round use local aliases, type, direction, expected and observed categories, opening, closing, transition and restoration states, both-confirmed result and exclusion reasons. Never include network names, raw times from another device or out-of-scope participant facts |
| `x1.n1.trials` | Per device, aliased ordinary trials and nonces, cell, outcome (matched, uncorroborated with reason, listener latch or dial latch alongside listener rejection), scoped generation alias, candidate and callback counts, history completeness, stale, ambiguous, unbound, duplicate or bound classification and reason, number of distinct corroborated presentations, `distinctPins` (true for at least two and no reuse, false for proven reuse, unavailable for insufficient observations), `sweeps[]` with separate key and certificate counts found, removed, remaining. Deduplicate by trial before counting |
| `x1.n1.trials.cleanup[]` | Aliased diagnostic, actor and witness by role, baseline match, both saved closures, acknowledgment, gap and restoration, successor interval closures, checkpoint, `interruptionObserved`, process changed, exact-item match, `trialKeyFound`, `trialCertificateFound`, `trialKeyRemoved`, `trialCertificateRemoved`, both re-query results, `trialMaterialRemaining`, `enrolledIdentityPreserved`, `enrolledPinUnchanged`, unchanged roster, `enrolledUsableAfter`, paired successor and A-27 qualification by device |
| `x1.devices.<d>.permission` | Prompt and denial attempts, issuance, current status, matching installation, owner and callback facts, observed choice or prior state, unavailable UI, suppression interval and retry count, restoration and cause. Distinguish local Finish and projected role checks |
| `cells.<cell>.reconnections[]` | Aliased exercise, participant roles and actor, trigger, baseline and successor match, condition, arm, observed action, process change or Wi-Fi transitions and gaps, order, same peer, one-time consumption and corroboration per endpoint |
| `x1.e1.cases.<case>` | `status`, `cause`, `platforms` (macOS, iOS, iPadOS), each with effective `status`, `requiredObservations`, `completedObservations`, `missingObservations`, `blocked` reasons, `measurementComplete`, `latestStatus`, historical outcomes, `violations[]` (rule, subcase, attribution and evidence category, scoped attempt alias where allowed), platform block and outstanding review, status history, aliased current attempt, superseded attempts, per-subcase execution, setup qualification, owner confirmations, input category, usable path, interface selected, per-hop scope, TTL, permitted family, endpoint, interface, trust, redirect, dial/write and policy decisions, outcome and typed cause. 09 adds each capability control, SDK comparison and runtime observation |
| `x1.assumptions.<A-n>` | `status` (`held`, `not held` or `not reached`), and `evidence` (a field path) |
| `x1.publication` | Pre-capture collision control status, scope and typed reasons only. In-file A-33 remains `not reached` for this publication. Local report separately validates the receipt and actual files after publication |
| `x1.sheetAssumptions.<S-n>` | The same, for the sheet's five with separate derived and manual facts, applicable platform and conflict flag; a manual entry adds `source: owner`, `observation` (redacted, at most 280 characters) and `truncated` |
| `x1.otherTries[]` | The other **initialized X1 runs at the same commit in the current harness home**: `run`, `createdAt`, `complete`, and each device's build state (`accepted`, `blocked`, `unresolved` or none), E-2 and smoke verdicts, the N-1 eligibility, available E-1 counts, confirmed rule and platform summaries or explicit unavailability and `uncreditedRecords` (run only) |
| `x1.tryLedger[]` | Every invocation in the ledger of the run's try root, whatever its commit (U8): `invocation` (aliased), `try`, `commit` (aliased if not this commit); `ready`, or the failed `step` and `status`, or `unfinished` when no end was recorded, with the `state` it stopped in (D-78 item 16, V6); and `run` when one was created (aliased). It covers tries started with the script under that root only. A claim or partial try folder without readable run metadata appears here only (RV6) |

### 11.3 Every sign-off fact (§18.2) and its field

| Fact | Field |
|---|---|
| Immutable commit, checkout, complete matching samples | `commit`, `x1.checkout` including initial, generation and export, every `testPlanWatch[]` fact per §7 step 36 and `everDisqualified = false`. `build.attribution` ties actions to the worktree or receipt. Neither establishes uninterrupted source identity |
| The plans: generated clean, unchanged at every sample, matching in every action's artifacts on the properties D-78 item 15 lists, and declared not repaired (U6) | `x1.checkout.generation.planHashesMatchRun`; every `x1.checkout.testPlanWatch[].changed` false; every property in `x1.testPlans.actions[]` `matches`, against item 15's named source after its normalization (V5), apart from unobservable properties of absent or unreadable actions resolved under §12.2 (L4, U4); `x1.testPlans.repairDisposition = not-repaired`; `everRepaired = false`, current declaration for this version, `x1.testPlans.listed`; each `builds[].xctestrun`. The plan's other options rest on the samples and the declaration alone |
| E-2 for each device | `x1.devices.<d>.e2`, and its qualified build's `build`, `preflight`, installation comparison and `selfCheck` for the highest issuance, including independent `build.destinationEvidence`; a FAIL from an attributed self-check failure (§12.1) or a build whose `attribution`, `destination` and `failure.class` agree (D-78 item 5, V5) |
| The smoke tests | `x1.devices.<d>.smoke.verdict` and `.unreadBundles`, and each run's `outcome`, `attribution`, `planEvidence`, mismatches, reconciliation and checkpoint status, `referenceKind`, `referenceTime`, direct successor status, `resolvedBy`, `device.physical`, `tests[]`, `systemFailures` and `attachments` |
| N-1 | `x1.n1.designs.<A or B>.decision`, `.eligible`, `.decisiveFailure` and `.cells`, sweep completeness, current installation and round qualifications, with every corroborated check `corroborated: yes` and both oversize directions present (U2, U3); `x1.n1.selection`; `x1.n1.trials` for Design B's identity and cleanup evidence, `reconnections` and both devices' `permission`; `x1.n1.probeA`, diagnostic only (V1, V4; changed, RV2, RV3) |
| E-1 | `x1.e1.cases.<case>.platforms` including current decision and measurements, missing and blocked keys, effective status and persistent findings. Cross-check disclosed other tries and governing release records separately |
| Coverage | `x1.coverage.complete` and `.open` |
| The assumptions | `x1.assumptions`, `x1.sheetAssumptions`, `x1.publication` and separate local A-33 confirmation (X15) |
| The Xcode and OS versions | `x1.xcode.version`; `builds[].selfCheck.osVersion` |
| Other tries | `x1.otherTries`; `x1.tryLedger` |
| A finished, registered setup | `x1.setup.complete`, which is `setupComplete`'s five facts (V6, RV6); `x1.setup.registration = registered` and `x1.setup.ledgerRunEntry = present` (L6, U7) |
| One current set | `x1.scope`, `x1.closeout`, common run, commit and verdict, exact four names and local §12.7 validation before sharing |

X4, X5, X11–X15 fail if a field is missing, or holds a raw identifier, pin or pin digest (changed, RV7).

## 12. Report rules

### 12.1 Builds and E-2

- **One build per device per run** (D-78 item 3).
- **E-2.** First validate the journal, deduplicating byte-equivalent issuance repeats. Reject conflicting sequence entries, reused tokens or torn ordering as an integrity failure. Preserve proven adverse history but suspend dependent positives and require diagnostics and a fresh try for broken ordering. Otherwise select the highest issued sequence for this device **without filtering by success**. Evaluate that exact issuance and keep its state visible separately. Use this effective precedence:
  1. **FAIL:** the device's build log is owned (`x1-cli` or `log-paths`), its destination is proven to be this device, and its class is a compile or link failure, all three by D-78 item 5 (changed, V5); or an attributed self-check of that product under a valid historical or current issuance established FAIL.
  2. **Evidence mismatch** for broken ordering, contrary accepted-product facts or disputed current evidence, including two markers for the selected token, contradictory installed metadata, wrong launched product or fingerprint. Never treat a wrong-product self-check as a product FAIL.
  3. **PASS** only with an accepted, strict-ready signed product, matching current installation evidence under D-78.8 and an attributed passing self-check bound to that same issuance, one marker, build and fingerprint. No adverse result above may stand.
  4. **Waiting** otherwise. Show pending replacement, missing or unavailable comparisons, unproven or unresolved logs, refused or blocked attachments (including step 39 output errors) and owned failures outside the compile/link rule separately. Keep D-78.5’s attribution, destination and classification reasons.

   Report pending state and the next safe action. Re-read the unchanged device or retrieve the same current token when available. A valid journal with a disputed current binding permits the explicit D-79.13 fresh issuance after preserving and investigating the conflict. Do not use a successful older binding for smoke or dependent work. A new current match cannot neutralize a proven historical product failure. An accepted passing smoke action continues to exist even when the row waits for E-2.

### 12.2 Smoke

- **What is recorded:** every run, passed, failed, crashed, mismatch or `unresolved-tooling`, against the run's build for that device, each from exactly one bundle, one `x1-cli` invocation or one owner report (steps 43a, 44; L4). Bundles are taken in start order, whatever order the owner reads them in.
- **One mismatch rule for every consumer.** Keep every established contradiction to D-78.15, run and attachment requirements, destination including physical identity, product and fingerprint, plan, configuration, runner and targets, and required test selection. Distinguish unavailable metadata or an interrupted list from a contrary value or a demonstrably missing required test in complete evidence. A known absent attachment on a completed green test remains a failure under step 43. Only a documented tooling incident may use the resolution rule. Missing required evidence on an otherwise readable action stays open. No partial record earns PASS. A known mismatch persists through later passes and cannot be resolved as tooling. Retain all causes even beside a crash.
- **Unidentified window output.** Step 44 may close a test checkpoint on this narrow basis only. Require a single pending test, an exclusive reserved device folder, a complete prior inventory, no possible concurrent or delayed producer, exactly one stable genuinely new unclaimed artifact, no other unexplained change, compatible known association facts and explicit owner confirmation of termination and association. A path delta alone cannot prove authorship. If a formerly unresolved producer could still yield a delayed result, require independent distinguishing metadata or stop. Keep a stable copy reference to every candidate without altering it. Ambiguity, a possible unrelated late action, missing inventory, reused paths or unstable output require diagnostics and a fresh try. Preserve the artifact, first discovery, all adverse metadata and the original intent. Link a later readable version to the incident. Contrary attribution reopens the gap and blocks sign-off. An absence claim needs a confirmed end and no candidate.
- **The row's status, the first that applies (changed, J8):**
  1. **FAIL** if any run failed or crashed;
  2. **evidence mismatch** for any established mismatch above;
  3. **unread test action** if any bundle in the device's folders isn't recorded yet (`report` and `export` rescan);
  4. **tooling failure, unresolved** if any `unresolved-tooling` run isn't resolved (below) or an outstanding or unexplained action remains, or required evidence remains unavailable outside a resolved tooling incident (J11);
  5. **PASS** if an accepted passed run exists and the build is qualified; resolved runs stay listed in the cause;
  6. **pending qualification** if an accepted passed run exists and the build isn't qualified yet;
  7. **waiting** otherwise.

**One temporal contract (CX36).** For every ingestion, scan, projection and sign-off keep `firstFoundAt` as discovery history only. Keep partial metadata and all confirmations. A timestamp alone never identifies an action. An unreconciled window incident lacks a resolution reference until reliably associated or explicitly closed. Use Mac time and the following mutually exclusive sources for tooling incidents.

| Basis | Reference |
|---|---|
| Explicitly reconciled window action, even with a plausible start, or CLI interruption without a recorded end | `recoveryAt` upon confirmed termination |
| CLI intent with a verified end and no explicit recovery | `invocationEndedAt` |
| Confirmed owner report of no window bundle | `reportedAt` |
| Otherwise reliably identified and attributed window bundle | Verified action `startedAt` |
| Missing, inconsistent or incomparable basis | Unavailable, never eligible as a resolved incident |

- **Later action.** For documented absence or unreadability only, use the earliest distinct accepted app-build pass on this same device and build with complete matching plan evidence whose verified bundle start is **strictly later** than the reference. For equal qualifying starts use stable action identity as tie-breaker. Never lower a confirmation bound when later metadata supplies an earlier start. Keep both times and the resolver index. Never resolve from discovery, a partial start, an equal time, an unmatched action or a copy.
- **Direct adjudication.** If a successor read establishes the original action’s identity, checkpoint or CLI association and all evidence for a complete accepted pass, judge the action itself. No repeat is required for that incident. Preserve discovery, reference, earlier uncertainty and any former link as history. No active `resolvedBy` points to the same action. A separately launched action still requires its own reconciliation.
- **Continuing duty.** Preserve known failures, crashes, mismatches and demonstrably missing required attachments. Neither branch excuses them or required missing fields in otherwise readable evidence. Rescan under 43a even after resolution. A newly readable or changed version blocks pending ingestion and stales the set at discovery. Append and evaluate it, rechecking every affected link and any revised bound. Missing or contrary association reopens the gap. Preserve disappeared or replaced artifacts as unresolved discrepancies.

### 12.3 Crediting

**An N-1 or E-1 record is eligible for evaluation** when all of these hold:
- it comes from the run's qualified build for its platform and recorded installation (retain qualified historical origins for decisive failures, confirmed cleanup defects and E-1 violations);
- its commit is the run's;
- its attempt (nonce) is issued for exactly its scope and current for ordinary credit. For an otherwise established adverse event use the applicable historical issuance, current or superseded (D-79 item 5; changed, RV4);
- **for N-1 (new, L1),** the pair session's devices and condition, and the record's own, are the catalogue's for the cell;
- **for N-1 (new, J4),** its endpoint matches the pair session: the cell's case, condition and design, the platform the pair assigns to its role, and a harness role equal to its role;
- **for N-1 (new, RV1),** its case is a cell, never a probe case (D-79 item 8).
- For positive N-1 credit require D-79.14 at both endpoints on the exact round. Condition-dependent negatives require the same actual premises. Independently established adverse behavior survives an unrelated missing physical observation. Apply the same method within diagnostic evaluation without giving diagnostics cell credit.

**Otherwise** it shows as "not credited: <reason>".

**The same verdict every time (new, RV4):** crediting reads the stored records and the imported evidence as a set, each unique event once, joining partial events on their immutable origin and connection ID before counting the connection. So the import order, repeated imports and a reopened store change nothing.

### 12.4 Decisive records within an attempt

1. Select eligible component events by §12.3. Require a matching Finish and its referenced evidence for positive credit. Keep locally decisive failures including later evidence even if Finish was incomplete or from an older nonce. Evaluate authenticated raw violations on their own merits. Reject unsupported aggregate claims. Re-export and Finish again for missing inputs or new positive events.
2. Rebuild each local check from its facts. Preserve failures before joining peers. Correlate exact paired components per D-79.3–4 and 9. A late counterpart can complete a local wait. Project current device permission results under item 10. Recompute checks, roles, cells, then designs and coverage. Never use a historical aggregate as a veto or as proof. Keep original Finishes immutable and show differences. No fresh cell Finish is necessary just to re-evaluate joined evidence or permission. If the components cannot be recovered, keep the check open and repeat under a new issuance.
3. Within the applicable issuance, any eligible FAIL beats any PASS in either order. Otherwise require all applicable checks for a role, or all required qualified subcases for a platform. Track inconclusive, waiting, mismatched and interrupted components separately. No missing peer can erase a local failure.
4. Latest issued nonce per cell and design or attempt per FETCH case and device supersedes ordinary earlier results even when empty. Apply independent permission retries only to their check. Preserve all previously established decisive failures under D-79.6, including late imports and evidence across a change of installation. A confirmed A-27 defect remains a separate qualification block.
5. Separately collect the D-79.12 violations without a latest-attempt filter, including after a new installation. Historical qualification must have been valid for the operation. Preserve established facts when current credit is suspended. Surface conflicting attribution for review and block positive credit without converting ambiguity into a new violation.

### 12.5 N-1 and E-1

- **An N-1 cell** is PASS for a design when both roles are PASS by §12.4, with every corroborated check corroborated and both oversize directions present (D-79 items 3–4; U2, U3), and match by D-79 item 4. It is FAIL when either role is FAIL by §12.4, from a credited record, whose endpoint already matched (§12.3); a failure needs no shared session (J4). Otherwise it is evidence mismatch, then inconclusive (an exercised Design A identity check without both a latched `.ready` and the listener’s frame on that faulted dial, which no probe outcome changes; V1, RV2), then waiting, or `not run` if never exercised. None of these is ever turned into a pass or a failure (V4).
- **A design's decision (new, V4; D-79 item 6):**
  - **eligible** when all nine of its cells are PASS and for B all A-27 qualifications hold, whatever the other design shows. Design A can't be, under this plan (D-79 item 6, RV2);
  - **failed** immediately on a decisive failure from any issued nonce, or on an ordinary FAIL standing at the evaluated snapshot. Reports and diagnostics show what would stand then. Only §12.7’s current set records closeout. A newer ordinary issuance supersedes ordinary results and stales that set. No repair declaration decides a cell.
  - **undecided** otherwise.
- **Selection** follows D-79.6 in order. Even a technically decided pair requires both full sweeps to conclude. Distinguish incomplete work, provisional redesign, a recommendation and an actual owner decision (§1.13).
- **E-1** per case is PASS when all three platforms are PASS by §12.4, and FAIL when any is FAIL. Otherwise it is waiting.
  - Compute `latestStatus` by issuance for each case and platform. Effective status is FAIL on any confirmed violation of that case and platform in the run, otherwise latest status. A confirmed breach blocks the platform even when other cases pass. Preserve each historical attempt with its grounds. Never infer remediation from a newer run.
  - **Independent measurement.** For each platform use the latest issued attempt on its current qualified installation only. Build the expected set from D-54.5 and the table below before reading any returned rows. In order, cases 01–09 require **2, 5, 1, 1, 2, 4, 1, 1, 1** subcases (18 per platform). Use the exact `ProbeCase` IDs. Within each require every applicable setup and independent observation specified below, including listener, proxy, resolver and owner facts. Expand 09’s single subcase into separate observations for both scoped APIs with index and TTL, real connection and host TLS, positive interface use, negative constraint control, pre-write path and endpoint, and the SDK comparison. SDK presence and absence both complete that fact. A missing observation cannot.
  - Count a key once for a coherent actual execution establishing the required behavior or a measured negative on that point with its required premises. Never join fragments across executions to manufacture completeness. A demonstrated refusal or violation can terminate its own path, so downstream operations that the scenario then forbids are inapplicable. Independently required measurements remain due. The positive expectations below describe the passing branch. A confirmed breach can be decisive even while its subcase remains incompletely measured. Invalid, contradictory, unobserved, stalled or unsafe-to-continue work is a named deficit. Do not repeat unsafe behavior.
  - `measurementComplete` means every required observation is accounted for on that attempt. Compute it from attributed underlying facts independently of the aggregate Finish. Positive credit still requires its matching Finish under §12.4. A new empty issuance or invalidated installation leaves no current completed measurements. Historical results and blocks persist separately. A fully measured passing retry can coexist with effective FAIL.
  - For release review disclose available same-commit sibling findings separately via `otherTries`. Read only their primary evidence and local journal versions, checking stable versions and no pending writes at capture and revalidation. Disclose unavailable siblings and keep their review open. Do not merge evidence or give credits across runs. Include a common outstanding platform warning across scopes without another device’s details.
  - At the future authorized handoff reconcile known findings across tries, commits and evidence homes with the governing verification record, matrix and checkpoint (Handoff §8.4). Preserve the originating product, platform, requirement, evidence reference and disposition. Under R2 §8.9.3 require recorded compliant redesign in R2 and renewed proof on the affected platform before clearing a block. No X1 command clears it. An isolated store cannot establish a clean project history.

**E-1 qualification (R2 §§8.9.3, 10.5–10.6, 10.8–10.9, D-54).** Test foreground, without Core. A controlled input must actually exercise its stated shape. Record missing prerequisites as waiting with an environment reason (use the governing `NOT_RUN_ENVIRONMENT` classification where applicable), explicitly wrong setup as invalid environment, unexplained timeout or unrelated outage as inconclusive tooling or network evidence. All stay open. A demonstrably prohibited dial, request byte, retry through another path, or supported capability failure is FAIL, even beside incomplete evidence of another subcase. Confirm a reported listener hit is attributable to this execution. A policy refusal qualifies only where required or permitted and measured. Keep §12.4's attempt history. Never treat an invalid setting alone as a product failure.

For each relevant hop prove allowed URL and literal form, chosen usable request interface, address classification before dial, scoped A and any required prefix discovery, answer expiry against the smallest TTL, checked endpoint and port, system trust for the URL host, TLS minimum, no proxy, required interface and actual use before writing. Keep the interface across redirects, apply the full gate again, stop on change or expiry, never write on missing proof. Record actual stops, dials and writes. No AAAA destination dial. Apply only relevant checks before a justified refusal. No separate production stagger or GET restart project here (D-54.14).

| FETCH | Required evidence in addition to the general rule |
|---|---|
| 01 | Authorized public HTTPS name and separate public IPv4 literal with appropriate IP SAN, both fetched |
| 02 | Private-only positive A answers, private IPv4, mapped private and well-known translated private literals, and actual redirect from public to private. Each refused for that reason before the prohibited dial, owner listener clear. A malformed URL cannot substitute |
| 03 | Both private and public A answers, only public dialed, fetched, private listener clear |
| 04 | Owner confirms an applicable configured system proxy and observes no traffic at that proxy for the actual public fetch |
| 05 | IPv6-only with scoped synthesis, public A fetched at its derived address and actual public translated literal fetched under the matching discovered well-known prefix. Supply trusted controlled endpoints. A host sharing Internet is not its own IPv6-only client. Without a qualifying path on that Mac leave it open |
| 06 | Dual stack, public name fetched via IPv4 A only. Controlled AAAA-only name with confirmed absence of A, global IPv6 literal and a real redirect to such a literal deferred without dialing those destinations |
| 07 | Controlled resolver observation of independently synthesized AAAA only for the test name, no usable A, no synthesis for `ipv4only.arpa`, deferral, no destination dial and owner listener clear. Resolver observation is independent of the app's A-only lookup. NXDOMAIN or timeout alone proves none of this |
| 08 | Same-execution owner confirmation of active split tunnel throughout, usable path and actual authorized public HTTPS request. Either complete the scoped fetch or show a specific policy conflict such as a returned resolution index contradicting the requested scope before dial, or a ready connection's interface or endpoint differing before HTTP. Record the blocked operation and absence of continuation. No generic error, no-path exit, mere interface label or unexecuted request qualifies. A safe stop does not establish 09 |
| 09 | Measure scoped `DNSServiceGetAddrInfo` and `DNSServiceQueryRecord` with positive callbacks, requested and returned index plus usable TTL for each (use the synthesis setup for a positive discovery control if needed). Demonstrate `requiredInterface`, correct TLS and readable matching `currentPath` interface and remote endpoint before first write. Pair successful public access with the existing incompatible loopback-interface control to the same public target, requiring observed constraint rejection or unsatisfied path attributable to the constraint, never a timeout alone. No HTTP on that control. Verify the SDK header observation separately from runtime symbol presence. SDK yes and no are equally informational, absence of an observation is unavailable and leaves the required recording open |

A missing capability observation stays open. A reproducible lack of a required capability under valid controls fails 09. State which fact failed and retain the platform release block under §8.9.3. Do not infer a platform defect solely from one split-route refusal.

### 12.6 Coverage

`x1.coverage.complete` requires PASS or FAIL on each E-2, each smoke row and each platform of every FETCH case with both a decided `latestStatus` and `measurementComplete` true, no unresolved smoke, attribution or checkpoint gaps even behind a stronger verdict, both designs decided and both full sweeps (§12.5, D-79.6). A completed negative assessment can have coverage while the platform remains blocked. Show every missing, inconclusive or uncorroborated component, including on failed designs. A measured negative need not become a PASS. A missing exercise keeps the sweep open. Probes supply no coverage. Other cases retain their existing rules.

Apply the E-1 conjunction once at each of the 27 case/platform pairs. Derived case summaries and effective historical verdicts report results without a second coverage predicate. A current waiting decision, including complete positive observations lacking Finish, or any missing measurement keeps coverage open. No release exception or coverage waiver follows from a negative result.

Coverage requires the prescribed measurements and decisions. It cannot authorize a release, adoption of a failed design, or a platform E-1 gate on a negative finding. List every open prerequisite, including A-27 for otherwise passing B. Setup, provenance and repair are independent sign-off conditions.

### 12.7 One closeout for one state (CX16, CX18)

1. Serialize under 35a. Before any control or output, use 47’s recorded root checks to require a fresh direct child of this run’s canonical try for a set. Refuse stale paths into another try without touching it. Keep separate diagnostic export available without activation. Re-read setup and provenance and sample, scan and persist discoveries first. Validate the store, including incomplete writes. Refuse a final set without the five facts, after any observed provenance breach, missing mandatory sample, recorded repair or outstanding writer/action. Preserve diagnostics and return specific reasons. Open verification cases may be reported in a set.
   - **Automatic collision control before capture.** Under the lock, pin the destination parent and volume. In a private fresh sibling directory on it, with no owner evidence, call the same low-level exclusive directory publication primitive as step 5, below name reservations and existence checks. Use independent source directories with sentinels and unreserved existing empty and populated directories, then internal and dangling symlinks with private referents. Inspect without following links. Demand the specific collision result, unchanged source and destination identities and contents, no replacement, merge, traversal or created referent. Empty target tests detect ordinary replacing rename. Wrong error, interference, unsupported behavior or inability to check blocks this publication. Report failed versus unavailable locally and retain private diagnostic status. Do not touch real outputs.
   - Record the precheck result in the frozen projection. Keep per-request control traces, destination reservation and post-publication receipt in local publication bookkeeping outside the evidence generation. A failed check cannot be reused. A retry reruns all controls.
2. Bind a local generation to an ordered change journal and normalized input manifest. Change it for new action intent (including tests-only even if interrupted), issuance, evidence, qualification, manual disposition, correction, changed checkout facts, bundle inventory, bytes or readability, setup, ledger or other-try facts actually used. Include recovered partial operations. Do not advance for identical imports, unchanged checks, timestamps of repeated clean samples, display, output paths, lock or publication bookkeeping. Record changes before accepting new evidence, with recoverable pending markers for interrupted writes. A pending change invalidates currency. Keep the normalized generation independent of volatile timestamps, fresh aliases and the set’s own negative declaration. Order journal events by local sequence. A stored confirmation binds the declaration to that generation without advancing it. Keep prior generations immutable. New observations after a window action require its prior checkpoint even if no bundle appears. No tool can detect an unreported, wholly unsampled action.
3. `repaired` requires the bounded redacted observation and commits immediately, independently of publication. Preserve every declaration, version, owner source and time including any later correction. A repair is sticky. A fresh negative declaration is required with **each** set request. Bind it to that generation only on successful publication. Record interrupted requests as unconfirmed. Never require one for diagnostics.
   - **Shared structural validation (CX43).** Step 54 inspects the expected directory itself and enumerates all members including hidden entries. Require exactly §11.1’s four distinct literal basenames, each one regular non-link file and no other member. Bind parent, volume, directory and member identities. Use no-follow directory-relative opens and compare metadata on the opened objects before and after reading. Repeat enumeration and identity checks to detect changes during the read. Refuse unsupported, ambiguous or unstable inspection. Keep all identities local.
   - Run this check in staging, immediately after exclusive rename before confirmation and on every subsequent report, including the last share check. Step 58a verifies the content, one scope per corresponding name and all projections against the frozen snapshot in staging. Bind those exact bytes by digest and scope to the inspected objects. Post-rename and report require that same validated descriptor, including directory identity at its new name, member identities and byte hashes, plus current evidence and applicable receipt checks. Reuse the verified bytes by hash on report. Never accept four matching hashes alone.
4. Capture immutable inputs including sibling summaries and ledger. Evaluate once. Generate a fresh random opaque set ID independent of aliases. Serialize the four projections with independent maps into a fresh private staging directory beside the destination (0700, files 0600, exclusive creation, closed and flushed). Validate parsed bytes for version, exact names, one of each scope, same run, commit, generation, set ID, disposition and common verdict including selection and coverage, exact projected facts, redaction and canaries. Allow differences only for scoped detail and aliases. A diagnostic never enters this validator as a set member.
5. Recheck checkout, bundle contents and readability, external metadata and manifest immediately before publication. On drift preserve the discovery, abort and require a fresh destination. Use a single exclusive same-volume directory rename on supported Mac storage (proposed `renamex_np` with `RENAME_EXCL`, A-33). Never replace an existing file, directory or symlink or emulate it with check-then-rename. Fail closed where unavailable. Recheck inputs and exact directory descriptor before recording local success with the generation, declaration, set ID, control results, parent and volume identity, canonical destination, actual primitive success, member identities, validated scope mapping and four hashes. No fifth return. Late drift or interruption leaves an unconfirmed directory. Preserve it and all staging material privately. Record used destinations before staging and refuse reuse. Concurrent finalizers serialize or return busy.
6. Only the latest confirmed set with equal current inputs and matching local receipt is shareable. Plain `report` revalidates it, listing earlier, changed or incomplete sets as superseded or unconfirmed. An observed change invalidates the old declaration for sign-off even after restoration. A new set requires a fresh final declaration and destination. Preserve earlier evidence. External processes need not honor the lock. Checks bracket publication without claiming continuous observation or power-loss durability. An offline copy cannot detect later evidence. The owner must communicate supersession and return the replacement together.
   - Validate the local receipt and complete descriptor again in report. On any observed discrepancy permanently mark that publication non-shareable in local bookkeeping, name the reason locally and preserve every object untouched. Never delete extra members or restore eligibility by editing a directory. Retry only with fresh publication and declaration. Only there can A-33 be held. Show it alongside the unchanged frozen assessment, without amending the files or advancing the generation. Missing, mismatched or interrupted confirmation never upgrades a directory by inspection. Preserve every unconfirmed output and use a fresh name. Revalidation after any relevant discovery, including sibling changes, follows the same rules. These checks cannot inform an already transmitted set.

## 13. Open judgments and assumptions

### 13.1 Apple-tool judgments, kept open for the owner

Each judgment rests on Apple's tools or devices, so only the owner's run can settle it. Each row names the observation that settles it, the verdict if it doesn't hold, and the verdict if the observation is unavailable: not reached, or unreadable (changed, V1).

| # | Judgment | Settled by | If it doesn't hold | If the observation is unavailable |
|---|---|---|---|---|
| A-1 | An install copies the fingerprinted files unchanged | `selfCheck.fingerprintMatches` plus A-15 | Evidence mismatch; revisited, never bypassed | The build isn't qualified: E-2 waits, and the smoke row stays "pending qualification" |
| A-2 | `TARGET_DEVICE_*` model and device digest availability for window and CLI actions | Independent `build.destinationEvidence` presence and agreement | Absent device fields block iOS window attribution. Hand-attached xcodebuild may use B9. A valid finalized receipt still binds. Conflict refuses | Mark unavailable. Use CLI in a fresh try if blocked |
| A-3 | An All Messages export: the filter line, the script's output, and the last line | A window build is accepted | The judge is corrected from a shared export | No window build is accepted: E-2 waits, and that destination uses `x1-cli` |
| A-4 | Script sandboxing allows the identity script | The identity file exists | The build fails visibly | No accepted build: E-2 waits |
| A-5 | xcodebuild prints its destination in the invocation | Independent invocation and destination observations, B9 on real output | Absent line removes only the hand-attached fallback. Matching identity or finalized receipt still binds. Contradiction refuses | Unproven without another valid source |
| A-6 | The plans' `$(…)` values expand | `xctestrun.expansionTarget`, or the second test | The second test fails and names it | The environment values read "expanded at run time" and rest on the smoke run's attachments; without them, the smoke row waits |
| A-7 | `xcresulttool` JSON and attachment shapes | Accepted real bundle | Correct the reader from real output | Unread blocks. Recorded unreadable tooling may resolve only after attribution or explicit reconciliation under §12.2, subject to every later discovery |
| A-8 | The `.xctestrun` keys, including those D-78 item 15 compares: the plan's name, test targets, environment variables, launch arguments and app path | `xctestrun.verdict`; `testPlans.actions[]` | The judge, and item 15's list, are corrected | The property reads `unavailable`, so §18.2 item 2 isn't met, and X1 stays open |
| A-9 | A macOS tab's `value`, and iOS's `isSelected` | The selected-tab assertion | §15 | The smoke row waits |
| A-10 | Identifiers reach the elements | The header and field assertions | §15 | The smoke row waits |
| A-11 | The iPadOS tab bar is exposed as a tab bar | The unique-control assertion | §15 | The smoke row waits |
| A-12 | `-showdestinations`' `id:` is the profile's UDID | `preflight.deviceListedExplicitly` | The sheet names the right identifier | The strict preflight can't reach `ready`: E-2 waits |
| A-13 | `system_profiler`'s provisioning UDID | `preflight.thisMacListed` | Recorded as unknown | Recorded as unknown; no verdict depends on it |
| A-14 | Xcode's per-project Custom DerivedData location applies to the window's actions, and their products, `.xctestrun` and result bundles land under it, directly or in a per-project folder, laid out as D-78 item 14 says | `attach-build` finds the products (B16); `read-xcresult` finds the bundles | A new try, with `x1-cli` for that destination (§9.2 step 5) | The same |
| A-15 | The tested product is installed on each mobile destination and the signed Mac product actually launches | Distinguish the post-test observation from a subsequent explicit installation. Record the tool schema, unique local match, mapped version availability, current issuance, Mac path and plist comparisons and runtime fingerprint under D-78.8. Confirm version semantics from actual tool support | Dispute differences. Use §9.2 replacement only on the accepted product | Unavailable comparisons keep E-2 waiting. Do not infer fields or use an app display as inventory |
| A-16 | `.keepAlways` keeps the three attachments on a passing test | `smoke.runs[].attachments.present` on a passed run | S6 reports "attachments missing on a passing run" | With no passed run, the smoke row waits |
| A-17 | macOS's `/bin/bash` 3.2 runs `x1-start-try.sh` as Linux's bash 5.2 does | The script completes on the Mac | It stops with `FAILED`, and the step is corrected | No try starts: X1 stays open |
| A-18 | A failed window build's export ends with "Build failed …" | B12 on real output | That export is refused as unrecognized; `x1-cli` records failures instead | Not reached unless a window build fails; nothing depends on it otherwise |
| A-19 | A real iOS profile and signature carry a distinct App ID prefix as `ApplicationIdentifierPrefix` and `<prefix>.<bundle ID>` (as the owner's cited Apple documentation describes) | `preflight.appIDPrefixIsTeam` and `ready` on a real build | The rule is corrected from the real profile; never relaxed to skip the profile | Not reached when the prefix is the Team ID; nothing depends on it then |
| A-20 | Real action ID, destination, plan, configuration, runner, selection and Mac start are observable | Scoped action comparisons and time evidence | Preserve every mismatch. Use CLI in a fresh try if window attribution fails | A truncated action may close for tooling only under §12.2. Unknown start cannot resolve another action. CLI cannot supply missing test evidence |
| A-21 | The owner's `git` does what C1.7's stub does: `git show <commit>:<path>` prints the script, the exclusive parent claim and `git worktree add --detach` create a fresh child, and `rev-parse` resolves root, full HEAD and run blobs, `status --porcelain` honours `.gitignore` | `x1.checkout.*` on the first try | The script stops with `FAILED` at that step, and is corrected | Setup stops or later samples disqualify. Diagnostics remain available |
| A-22 | zsh, macOS's default shell, reads `env.sh` and `paths.sh` (POSIX single quotes) as bash and dash do | `pwd`, `RUN`, `TRY`, `LISA_VERIFY_HOME`, failed-directory guard and `APP` after reading the verified files from §9.1 and §9.2 step 5 | The sheet says to run `bash` first | The owner runs `bash` first; nothing depends on it |
| A-23 | A development signature carries `com.apple.developer.team-identifier` | `preflight.teamEntitlement` | Recorded as absent; the team is still checked through the signature and the profile (P9) | The same |
| A-24 | Design B: the listener's verify block is called for a trial's presented leaf, one or more times within that connection's handshake, and its rejection ends that handshake before `.ready` (U2, V1; changed, RV3) | Actual generation ordering and a bound, corroborated `unenrolled-identity-refused` from a real one-dial trial | A bound listener latch fails. Ambiguous observations stay open | Design B's identity check stays open: its cells open, Design B undecided and X1 open, unless a decisive failure decides it |
| A-25 | Build logs attached by hand, from the window's export or from xcodebuild, name the absolute source and DerivedData paths of their commands | `builds[].build.attribution = log-paths` on real logs | Such logs stay `unresolved`: a failed one decides nothing, an accepted build is refused, and that device uses `x1-cli`, whose receipts attribute its logs whatever they contain (D-78 item 5, U5, RV5) | The same |
| A-26 | Design A: which PSK identity a listener rejected. This proof exposes no such listener observation, and the probe's TLS statuses can't show it, so nothing can pass Design A's identity check (V1; changed, RV2) | Nothing under this plan; `x1.n1.probeA` describes the Mac–iPhone statuses on shared Wi-Fi, and nothing more | Design A is failed only by real-cell evidence: a decisive failure, or a cell FAIL standing at closeout (changed, CX4). Otherwise it stays undecided, and X1 stays open pending §1.13. Failure alone never waives the sweep | The same |
| A-27 | Secure Enclave uniqueness, Keychain isolation and interrupted deletion preserve the enrolled identity | Per device `x1.n1.trials` and `cleanup[]`, D-79.11 and §9.3, including two ordinary trials, exact checkpoint recovery, unchanged enrolled pin and both saved baseline and successor intervals, gap, restoration and paired healthy use before and after | Block B eligibility for this try and correct the defect. Preserve independent failures | B cannot qualify. Never infer success from a normal Stop, empty sweep or replacement identity |
| A-28 | Network framework's TLS states (new, RV3): `.ready` once this side's handshake is complete; whether a Design A client uses TLS False Start, reaching `.ready` before it has checked the server's Finished, which is why a Design A dial's latch decides only with the listener's frame (changed, CX2); a TLS 1.3 dialer possibly reaching `.ready` before the listener has judged its certificate, which is why only the listener's latch decides Design B; an inbound handshake failure reaching the listener as `.failed`; one dial giving one inbound connection, with no retry by the framework | Observe every latch including healthy inbound, extraction cause and same-channel listener hello where available, a bound listener observation in each real trial; the probe's inbound counts | Observe real timeout and cancellation ordering and single terminal delivery. The latch and binding rules are corrected from the real runs, and any latch already recorded is judged again under the corrected rule | The rules stand as written, labelled pending; a Design B trial without a bound listener observation stays uncorroborated |
| A-29 | The app's Results tab takes `OV-NEAR-PROBE-A-01`–`-03` as typed, and installation and condition entry, Start, Close round, provisional histories, Repeat round and incomplete Finish work with them, on the Mac and the iPhone (new, RV1). Owner-run: only the Apple UI shows it | Each probe case's Finish records, imported as `OV-NEAR-PROBE-A-0n@sender` and `@receiver` | The field or the ID check is corrected; the probe stays `waiting` | The probe stays `waiting`; preserve independent real-cell decisions |
| A-30 | Relaunch recovery and owner-observed Wi-Fi cycle under each condition | Both endpoints’ actual condition, interruption and restoration observations, paired exercise histories and action evidence | Refuse credit and investigate actual violations | Incomplete, list monitoring gaps under D-79.9 |
| A-31 | Prompt or prior state, observed denial, retry suppression and restoration per installation | Current instrumented permission attempts on each device | Project confirmed behaviour failures under D-79.10 | Pending, preserve history |
| A-32 | Real controlled FETCH environments and measured capabilities | §12.5 current measurement checklist and separate violation history on each platform | Report the exact violation and retain it across retries and keep the platform blocked pending redesign and renewed proof | Missing setup or evidence remains open |
| A-33 | Exclusive locked publication on this Mac and volume | §12.7 private collision controls, actual rename, local receipt and fresh report checking exact membership, types, identities and hashes | Withhold, retain diagnostics and retry only to a fresh destination | Fail closed. Frozen returns can describe the precheck only. Reviewer cannot independently certify local publication from them |

### 13.2 The sheet's five assumptions (`Harness/docs/SETUP-APPLE.md` §6)

| # | Assumption | Disposition from |
|---|---|---|
| S-1 | Accepted connection survives Design A listener replacement | Demonstrated active session spanning actual replacement. A short completed exchange proves nothing |
| S-2 | TLS 1.2 PSK exporter available | Actual exporter success or observed exporter failure on a suitable handshake. A binding fault alone does not decide |
| S-3 | Unlisted raw suites construct | Recorded construction result for an unlisted raw value, independent of negotiated suite |
| S-4 | `dnssd` module name | Compilation of the importing sources or attributed module error on the intended targets |
| S-5 | XcodeGen `supportedDestinations` | Both platforms from one generation or a demonstrated generation defect |

Derive these five facts where observable. Step 46 permits supplementary owner evidence on S-1 through S-5, especially direct observations for S-1 and S-3. Show each source, scope and redacted reason separately. A supported negative or disagreement gives “not held” with the conflict visible. Otherwise a supported observation gives “held” for the observed scope. Missing evidence is “not reached”. A manual observation cannot replace any required build, cell or platform evidence. Never ask the owner to extend the normal protocol to force S-1. `observe` is informational only.

**The representative window fixture** (B5) is revision 4's excerpt, unchanged. A-2, A-3, A-14 and A-18 decide whether the judge needs a correction.

## 14. Commands and labels, checked against the source

| Command, option or label | Today | In this plan |
|---|---|---|
| `run --mode device --session X1` (also `--case`, `--area`) | Exists (`RunCommand.swift:13-32`) | Step 49: X1 setup for every X1 selection, which needs the start script's `--try` (L6) and claims the try's one run (U7); `--dry-run`, registered or not |
| `pair-session <case> --devices … --condition … [--run …]` | Exists; creates a run without `--run` (`PairSessionCommand.swift:24-31`) | Step 30: X1 needs `--design` and `--run`, and never creates a run; the pair and condition come from the catalogue (L1); the probe cases `OV-NEAR-PROBE-A-01`–`-03` take `--design A` only (V1, RV1) |
| `preflight apple [--app] [--push-environment] [--topic] [--device]` | Exists | Step 42: `--run`, `--case`, post-installation mobile `--installed` with `--device` and `--app`; bare, generic and push unchanged |
| `quickstart` | Exists; prints a `pair-session` line without `--design` or `--run` (`QuickstartCommand.swift:42-44`) | Step 51: prints §9.1's checked line with this checkout's HEAD, the line to qualify each device and enter the roster and run the permission checks first, then `pair-session OV-NEAR-PROBE-A-01 --design A --run <run-id>`; no real Design A cell (changed, CX1) |
| `attach-build`, `read-xcresult`, `attempt`, `record-generation`, `assumption`, `x1-cli` | New | Steps 39, 44, 32, 45, 46, 50 |
| `x1-status --try <folder> [--env-path]` | New | Step 49b: a try's recorded state; validated activation and exclusive recovery of missing `env.sh` of a complete setup; the diagnostic export command of an incomplete one, fully quoted; it reads the try's recorded worktree, harness home and CLI, never the shell's (V6, RV6) |
| The probe cases `OV-NEAR-PROBE-A-01`, `-02` and `-03` | New | Steps 28a, 30, 53a, 54 and 60 (V1, RV1) |
| The try folder's `worktree`, `harness-home` and `cli`; `env.sh`'s `export LISA_VERIFY_HOME` | New | Steps 49b, 61 (RV6) |
| §9.1's checked line: `SCRIPT="$(git show …)" && ENV_FILE="$(bash -c "$SCRIPT" x1-start-try <n> <commit>)" && [ -n "$ENV_FILE" ] && source "$ENV_FILE"` | New | Step 61 |
| `x1-cli … --tests-only`; `read-xcresult` (no path, `--xcresult <one path>`, `--no-bundle --observed`, `--reconcile-window-test <checkpoint> --observed "…"`); `attach-build --derived-data`; `run --try`, `run --run-id-file`; `assumption … test-plans`; `export … --try-root`; `. "$TRY/$D/paths.sh"` | New | Steps 50, 44, 39, 49, 46, 59. Only `--log` may name an external hand log. The script path comes from step 47 |
| `LISA_X1_TRY_ROOT`, `LISA_X1_WORKTREE_ROOT`; `LISA_VERIFY_BIN` (tests only) | New | Step 61 |
| `import-diagnostics`, `observe`, `report` | Exist | Steps 46a and 46b guard X1 runs (U8); `report <run-id> --prepare-window <d> --try <folder>`, `report <run-id> [--before-build <d>]` or `report <run-id> --before-test <d>` for window checkpoints, plain form for status and set revalidation |
| `export <run-id> --redacted <file> [--canaries <file>]` | Exists | §9.5 diagnostics only on X1. Optional `--device`, `--home`, `--try-root` for moved or missing link recovery. Refuse an existing destination |
| `export <run-id> --redacted-set <fresh-dir> --test-plans not-repaired` | New | Steps 58a–59. Fresh direct child of the recorded try. Optional `--canaries <file>` and `--home <folder>`. Version 2 with independent scoped alias maps |
| `assumption <run-id> <S-n> --status held` or `assumption <run-id> <S-n> --status not-held --observed "…"` | New | Step 46, S-1 to S-5. `assumption <run-id> test-plans --status repaired --observed "…"` for immediate correction. `observe` records notes only |
| `attempt <run-id> <case> --device <d>` | New | FETCH, `install` for replacement, or substitute `permission` plus `--check prompt` or `--check denial`, or `cleanup-b` plus `--peer <witness>` |
| `--log`, `--case`, `--run`, `--device`, `--udid`, `--try`, `--home`, `--observed`, `--status`, `--design`, `--check`, `--peer` | Existing and proposed | Exact combinations in steps 30–61 and §9, including the CLI's distinct `--udid` |
| `guide`, `cases` | Exist | Text from step 60 |
| Apple's `xcodebuild -project … -scheme LisaProof -showdestinations`, `xcresulttool`, `devicectl`, `system_profiler`; `xcodegen`; git | Apple's and others' tools | As documented. `xcresulttool` (A-7) |
| `xcrun --sdk <sdk> --show-sdk-path`, `grep -r`, `[ -n … ]`, `[ … -eq … ]`, `pwd`, `git worktree add --detach`, `git rev-parse --show-toplevel`, `git rev-parse HEAD`, `git status --porcelain`, `xcrun devicectl device info apps --device`, `xcrun devicectl device install app --device`, `open`, `mkdir -m 700`, `echo`, `cd`, `source`, `bash -c`, `git fetch`, `git show` | Existing owner tools | §9 substitutions, including `SDK`, are for the owner only |
| The Results, Nearby and Fetch tabs' labels | Exist (`ResultsView.swift:14-38`, `NearbyProofView.swift:14-46`) | Locks (steps 17, 18); "This build" (step 17) |
| Installation token, actual condition before and after each round, restoration, Permission, Cleanup diagnostic, Trial listener, healthy and fault counts, Close round, provisional histories, Repeat round, Close baseline, Wait, Prepare interruption, Resume, Finish exercise, Exercise, recovery and Fetch control labels | Proposed | Steps 12, 16–18b, §9.3, A-27–A-32. Preserve Stop and owner input under lock |

C2.2 fails on any command or option missing here or used for the wrong purpose.

## 15. Contingency, decided by the Mac's evidence

- **The tab was unique, hittable and clicked, but stayed unselected:** the keyboard-shortcut fix, with its own decision.
- **The tab was selected, but the header or fields weren't found:** the identifiers move to where the hierarchy shows them.
- **The tab wasn't found, or wasn't unique:** the platform query follows the hierarchy (A-11).
- For missing Apple evidence use §13. Preserve state before a retry. A capability or identity defect needs diagnosis. Unavailable environments and short probes stay open. Do not substitute evidence from another platform or issue a retry to obscure a failure.
- A set publication or validation failure follows §§9.5 and 12.7. Keep receipts, prior directories and diagnostic export available. No weaker publication mode.
- Preserve a disputed installation or environment and use §§9.1–2. Never make a collision test against a real return, bypass a stale environment by sourcing it, or repeat a build to clear a test checkpoint. A stopped sweep stays open under §1.13.
- Keep a disputed installation, wrong try, partial incident, missing measurement or changed publication visible. Use the specific paths in §§9.1–5. Never clear a problem by manufacturing a replacement record or deleting an unexpected output.

## 16. The reviews: each finding, its sections and its acceptance check

§§16.1–10 and §§17.1–10 retain historical dispositions. Superseded choices and old test counts there do not govern revision 16.

### 16.1 Codex's proposals to revision 12 (CX1–CX8)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| CX1. Quickstart's first N-1 line | I-87; §7 step 51; §8 C1.6; §14 | C1.6, asserting the exact probe line and no real Design A cell |
| CX2. Readiness on every connection; Design A's acceptance evidence | I-88; D-79 items 3, 8; §7 steps 10, 12a, 12h, 12i, 13; §9.3; §10.10; §11.2; §13 A-28 | O28, O31, O32; N23 (a failure after `.ready` never counted as one before it), N26; X11 |
| CX3. Design B's leaf, pin flow and cleanup | I-89; D-79 item 3; §7 steps 12a, 12i, 16; §10.6; §11.2; §13 A-27 | N28 (the unreadable-leaf counterexample), N17, O26, Z3; C1.8 and O37; A-27's interrupted trial, owner-run |
| CX4. One closeout rule | I-90; D-79 item 6; §10.6; §12.5; §13 A-26; §18.2 | N29 |
| CX5. Receipts at the preflight, and open receipts | I-91; D-78 items 5, 8; §7 steps 39, 50; §9.2; §10.11 | B27, B28, P20 |
| CX6. Recognizing an X1 run | I-92; D-78 items 9, 16; §7 steps 46a, 46b, 49b, 59; §8 C1.7 | Y12; C1.7's recovery with a quoted CLI path |
| CX7. Verdict once, details by scope | I-93; D-79 item 7; §7 steps 56, 58; §10.10; §11.2 | X5 (short keys in free text), X11 (the iPad's return) |
| CX8. Manifests by phase | I-94; §7 B; §8 CR, C4, C1.9; §18.1 | C4, against each file's own phase manifest |

### 16.2 The owner's proposed revision 12 (RV1–RV8)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| RV1. The probe IDs end to end | I-79; D-79 item 8; §7 steps 28a, 30, 53a, 54, 60; §9.3; §10.9; §11.2; §12.3, §12.6; §13 A-29; §14 | N24 (both validators, the catalogue, `guide`, `pair-session`, import, report and coverage; both invalid forms refused); O33; A-29, owner-run |
| RV2. A diagnostic probe | I-80; D-79 items 3, 6, 8; §7 steps 53, 53a, 60; §9.3; §10.6, §10.9; §11.2; §12.5; §13 A-26 | N23 (four outcomes, no cell decided, nothing carried over), N25 (deduplication and counts), X6, X12 |
| RV3. Identity evidence bound to its connection | I-81; D-79 items 1, 3, 4, 6; §7 steps 10, 11a, 11b, 12a, 12g, 12h, 12i, 13, 16; §9.3; §10.6; §11.2; §13 A-24, A-27, A-28 | O26–O28, O31, O32, O34; N17, N28; Z3; A-27's two trials and A-28, owner-observed |
| RV4. Retry, selection and sign-off | I-82; D-79 items 2, 3, 5, 6; §7 step 53; §9.3; §10.6, §10.10; §11.2; §12.3–§12.6; §18.2 | N19–N22, N26, N27; X11, X12; T10 |
| RV5. Receipts and destinations | I-83; D-78 items 5, 7, 13; §7 steps 37, 39, 50; §9.2; §10.5, §10.11; §11.2 | B19–B27, each through `attach-build`, `report` and the return; T11 |
| RV6. One five-fact setup | I-84; D-78 items 9, 16; §7 steps 46a, 46b, 47, 49, 49b, 59, 61; §9.1, §9.5; §11.2, §11.3; §14; §18.2 | X8, Y3–Y11, and C1.7's recovery from `/` with custom roots |
| RV7. Nested evidence redacted | I-85; D-79 item 7; §7 steps 56–59; §11.2, §11.3; §18.2 | X5 with every sensitive field populated; X11 and X12, the B-selected and the open case, four returns each |
| RV8. Replay order and C1 isolation | I-86; §5; §6; §7 B; §8 C1, C1.1, C1.7, CR, C4; §18.1 | CR's controls (53 before 53a, 11b before 11a); C1.1's 87 files from the tree; C1's new-folder check; C4 against the named C1 manifest and its digest |

### 16.3 The review of revision 10 (V1–V7)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| V1. Design A's identity evidence | I-72; D-79 items 3, 4, 8; §7 steps 12f (withdrawn), 12i, 30, 53a, 60; §9.3; §10.9; §11.2, §11.3; §13 A-24, A-26; §14; §18.2 | N23 (the probe's verdicts, and the cell rule on both ends); O30; T9; C1.9's control |
| V2. Injected and observed entries | I-73; D-79 items 3–4; §7 steps 5d, 5g, 12a, 12c, 12i, 12k, 13, 53; §9.3; §10.6 | O21 (corrected), O26, O27, O28; N17; Z3; C1.9's controls |
| V3. Timing and the reverse oversize direction | I-74; D-79 item 3; §7 steps 12e, 12k, 13; §9.3; §10.6 | O29; Z1 (both directions and a full run under one nonce, in both orders, to the exported verdict); Z2 |
| V4. Decided designs | I-75; D-79 item 6; §7 step 53; §9.3; §10.6; §11.2, §11.3; §12.4–§12.6; §18.2 | N19 (nine passes beside a decisive failure), N20 (both failed), N21 (an inconclusive cell kept open), N22; X6 |
| V5. Ownership, destination and class; expected values | I-76; D-78 items 5, 13, 15; §7 steps 37–39, 43, 50; §9.2; §10.5; §11.2, §11.3; §12.1 | B19–B21 (the three logs), B22 (a hash mismatch first); W5–W7 |
| V6. One setup predicate | I-77; D-78 items 9, 16; §7 steps 47, 49b, 59, 61, 63; §9.1, §9.5; §11.2, §11.3; §14; §18.2 | Y5–Y9; X8; C1.7's recovery without `env.sh` |
| V7. A portable source set, dependencies and manifests | I-78; §5; §6; §7 B, steps 5d, 5g, 12k, 13; §8 C1.1, C1.3, CR, C4; §18.1 | C1.3 compiling its listed set; CR at 5a–5h in their new order and at 12k; CR item 6's rerun; C4 against each phase's manifest |

### 16.4 The review of revision 9 (U1–U9)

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

### 16.5 The review of revision 8 (L1–L7)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| L1. The cell's pair and condition | I-56; D-79 items 4–5; §7 steps 28a, 29, 30, 53, 60; §9.3; §10.6; §12.3; §14 | N15 (another cell's valid pair) and N16 (another cell's valid condition), each refused at issuance and never credited on import |
| L2. Evidence of each refusal; the oversize check | I-57; D-79 item 3; §7 steps 5a, 5b, 5d, 8, 12a, 12i, 13, 60, 64; §9.3; §10.6; §13 A-24 | O21, O22, O23, as revised by U1–U3 |
| L3. The product and the try | I-58; D-78 items 2, 4, 5, 8, 13, 14; §7 steps 37–39; §10.1; §11.2; §13 A-14, A-25 | B2 (a payload changed after attachment, before the preflight), B15 (a previous try's failed log), B16 (the layout) |
| L4. Recovery that meets the sign-off | I-59; §7 steps 43a, 44, 50, 53; §11.2, §11.3; §12.2; §18.2 | S15 (an absent bundle), S16 (a truncated one left on disk), X9 |
| L5. No old try selected | I-60; §7 steps 51, 61, 63; §9.1–§9.3; §10.1, §10.7; §14 | C1.7's missing revision, and its duplicate number with an exportable `env.sh` in place; C1.8's output lint |
| L6. Every run exportable; precise closeout | I-61; D-78 item 9; §7 steps 36, 47, 49, 59, 61; §11.2, §11.3; §18.2 | X10 (direct creation, and an unfinished try through export); X7 (failures before and after the run exists); X8; C1.7's unfinished try |
| L7. The exact intermediate versions | I-62; §5; §7 B; §8 CR, C4 | CR at steps 13–16c from the saved versions, with its two controls; C4 against the passing CR attempt's manifest (as U9 changed it) |

### 16.6 Claude's review of revision 7 (J1–J11)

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

### 16.7 Revision 6's review (H1–H6)

| Finding | Changed sections | Acceptance check |
|---|---|---|
| H1. Precedence before Finish; separate refusals; endpoint check | I-39; D-79 item 3; §7 steps 5a, 5b, 8, 9, 14, 15, 60; §9.3; §10.6; §12.4 | O10–O18, completed by O19, O20 and N12–N14 (J4, J5); their negative controls |
| H2. App ID prefix and the debugging grant | I-40; D-78 item 8; §7 step 40; §11.2; §13 A-19 | P15 (distinct prefix, ready); P16 (profile-only grant, stops); P17; P18; P5 restated (J6) |
| H3. Executable fallback and first use | I-41; D-78 item 7; §7 steps 50, 51, 61; §9.0–§9.2; §10.7; §13 A-2, A-14 | C1.7's first-use run from a checkout without the script, `env.sh` sourced, the blocked fallback with try 1 intact; T7; completed by J7 |
| H4. Failures through the real command, bound to their action | I-42; D-78 item 5; §7 steps 37–39, 43, 44, 50; §9.2 steps 5, 8; §10.5; §12.1, §12.2; §13 A-20 | B11, B12, B14; S7–S11; T5; completed by B15 and S12–S15 (J8, J9) |
| H5. Closeout claims within what the exports show | I-43; D-79 item 7; §7 steps 36, 38, 43, 46, 59, 61; §9.3, §9.5; §11.2, §11.3; §13.2; §18.2 | W3 (edit, use, restore); W4; A2; X7 |
| H6. Linux checks within the project's rules | I-44; D-78 item 11; §5; §8 C1.5, C1.7, CR, C4; §18.1 | K4; CR's write-once inputs and fresh trees; C4's removal check; B2 and Q1 replaced; completed by J2, J3 and J10 |

### 16.8 Revision 5's review (G1–G9)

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

Retain the coverage of these earlier checks with §8’s current fixtures and expected outcomes, including the corrected N4, N7 and scoped X4. The inherited list comprises R1–R7, B1 and B3–B8, Q2–Q3, N1–N8, E1, M1, K1–K3, S1–S3, X1–X4, O1–O5 and T1–T4. B2 and Q1 are replaced (H6); P1–P8 are restated, with P5 changed (J6); O15 is replaced (J4); O21 and O26 are corrected, and N17 is changed (V2).

### 16.9 Independent disposition matrix, revision 14

References to steps and lines in the evidence column are to revision 13 and the unchanged implementation at `1104a4f`. Test IDs are proposed expectations in §§8–10. Owner observations remain open.

| Finding | Validity | Remedy disposition | Evidence and smallest counterexample | Accepted correction | Acceptance and controls | Remaining limit |
|---|---|---|---|---|---|---|
| CX9 | Valid | Accepted with modifications | R2 §§8.7, 10.8. `ProofNearbyController.swift` 72–97, 392–399 and `ProofEvidenceMapping.swift` 84–94. Two ordinary Starts can use launch time for both triggers | D-79.9 pairs fresh baseline and successor with actor evidence and persistent arm. Require actual process change for kill and owner radio observation for Wi-Fi | O35, N30, A-30, including Stop and stale peers | Owner witnesses action. Path callbacks alone cannot establish it |
| CX10 | Valid, also affects other cases | Accepted with modifications | R2 §8.9.3. `ProbeCase.swift` 103–109, `ProbeFetchRunner.swift` 15–20, `ProofFetchCaseEvaluator.swift` 10–27. Offline with no hops or ordinary Wi-Fi succeeds by outcome | §12.5 qualifies environment and measured policy separately. Reject §9.3's blanket failure for wrong setup | O39, E5–E7, A-32, including pre-dial stop and unsafe redirect | Owner controls real routes, VPN and resolver. SDK availability informational |
| CX11 | Valid | Accepted with modifications | D-54, A-27, steps 11a–b, 16. Normal Stop before relaunch leaves an empty sweep. `ProofIdentityProvisioner.swift` 33–105 and `ProofModel.swift` 137–178 can create enrollment | Separate witnessed diagnostic, exact key and certificate inventory, read-only comparison before fallback, gate B eligibility independently | O37, N32, Z3, A-27 including partial deletion and replacement | Secure Enclave and Keychain behavior needs real devices |
| CX12 | Valid | Accepted with modifications | D-78.9 and step 36. Clean B with A's plans and ignored setting survives an old sample | Immutable root, full commit, expected blobs, two CLI boundaries, window checkpoints, sticky adverse samples | W1–W3, W8, C1.7, A-21 including restoration | Activity entirely between samples may escape |
| CX13 | Valid | Accepted with modifications | R2 §8.7, D-54.9, O15, `ProofEvidenceMapping.swift` 110–122. Callback first can fail, and a new cell cannot supersede shared evidence | D-79.10, §12.4. Separate prompt and denial issuance per installation. Recompute from immutable components | O36, N31, N34, A-31 including both callback orders and empty retry | Prompt history may be irreproducible |
| CX14 | Valid contradictions, S16 recovery itself defensible | Accepted with modifications | D-79.3–6, O13, T6, S16 versus A-7. A lone B refusal lacks peer evidence. A cannot pass on retry | Recompute after joining, use B for supersession, unify absent and unreadable tooling only, rescan resolved bundles | O13, O23, N17, N28–29, T6, Z3, S18, X9–X12, A-7 | Late discoveries invalidate the current set |
| CX15 | Valid downstream inconsistency | Accepted | D-78.5, T7, A-2, A-5. A sparse finalized receipt cannot bind via a missing invocation | Retain binding precedence. Observe each field independently. Reject conflicts | B9, B25–B28, P20, T7, T11, A-2, A-5 | Real Xcode formats pending |
| CX16 | Valid | Accepted with modifications | D-79.7, §9.5, `ExportCommand.swift` 11–40. A late FAIL between exports splits verdicts | One guarded capture, independent projections, exclusive directory publication and local confirmation, separate diagnostics | X13–X14, Y8–Y12, T10, A-33 including orphan recovery and races | External writers and offline copies cannot be continuously monitored |
| CX17 | Valid | Accepted | `SETUP-APPLE.md` §6, steps 46b and 63. A failed S-1 recorded by `observe` remains a note | Correct §6 and generated usage. Preserve manual and derived facts and conflicts | A1–A4, C2 including stale instructions and missing S-3 | Owner-only observations may be unavailable |
| CX18 | Valid | Accepted with modifications | D-78.15, step 46 and W3. Early negative blocks truthful correction after temporary timeout edit | Bind each negative to one published version. Persist positive correction independently and irreversibly | W3–W4, W9, X13–X14 including unchanged reports and late testing | Honesty and sampling remain necessary |

**Additional findings from static review.**

- `ProbeCase`, `ProofFetchCaseEvaluator` and `ProbePlatformFacts` 28 allow wrong input classes or an empty report. `ProofModel` 233–240 can label mere recording successful. `ProbeDialer` 62–77 and `ProbeFetchRunner` 76–113 need the actual ready-path decision before a write or fallback. `ProbeHTTP1Exchange` also retains Location. Use §12.5, transient Location and E5–E7 with substitutions, failed controls, second address and privacy canaries.
- `ProofNearbyController` 218–230 suppresses repeat healthy service connections. `DesignAParameters` 22–27 can skip a raw suite. Idle waiting cannot guarantee A-03 counts or a valid A-02. Verify the installed lists, expose bounded rounds and measure actual counts (N23, N33, A-29).
- `ProofTimedExchange` 35–41, 89–100 can include the budget frame in the timed count. Early suite rejection in `ProofSessionRunner` can evade reporting. Separate indexed timing from the sentinel and retain facts before a guard discards them (O38).
- `ProofResultStore` 32–73 and `VerifyDiagnosticsImport` 19–55 risk silently skipping or treating malformed evidence as opaque. Use strict X1 import, retain partial facts by immutable ID and test torn and conflicting lines, repeated files and both orders (N34). This also prevents a late frame being lost to connection deduplication.
- Inherited N4's positive Design A fixture conflicts with D-79 as T6 did. Require a complete B fixture. A timing-only recovery leaves identity open (N4, N11, T6).


### 16.10 Independent disposition matrix, revision 15

References below use the available implementation at `1104a4f` and the named earlier plan clauses. Several failures arise in the proposed implementation alone. Verification columns describe future checks.

| ID | Independent diagnosis | Evidence | Remedy assessment | Disposition | Adopted correction | Sections | Positive and negative controls | Limits |
|---|---|---|---|---|---|---|---|---|
| CX19 | Qualified prohibited dial then green retry loses the only effective FAIL | R2 §§8.9.3, 10.5–6, ProofFetchCaseEvaluator, E4 | Persistence warranted only for attributable violations | Accepted with modifications | Historical fold plus distinct project record review | 4, 7–13, 18 | E4, E8, T6, reverse order, empty issuance and outage | Isolated stores cannot lift release blocks |
| CX20 | Two valid marker values cannot order E-2 | ProofResultRecord, D-78.3, D-79.10 | Keep accepted product and reuse locked journal | Accepted with modifications | Automatic first token, explicit replacement, rebind both participants | 4, 6–14, 18 | N35, late I1, conflict, witness and relaunch | Undisclosed identical restores invisible |
| CX21 | A truncated result can leave a pending test indefinitely | 43a, 44, 55, S16 | Unique delta alone insufficient | Accepted with modifications | Narrow owner-confirmed closure with inventory and later resolver | 4, 7–15, 18 | S19, S18, X9, multiple candidates and late crash | Uncertain ownership requires fresh try |
| CX22 | Wrong-plan green action can leave smoke green | D-78.15, ProofSmokeUITests, §12.2 | One complete comparator needed | Accepted | Mismatch union under failure precedence | 4, 7–13, 18 | S20 in both orders plus crash | A-7 and A-20 |
| CX23 | Reserved-name refusal need never reach rename | 58a, X13, A-33 | Exercise actual adapter safely | Accepted | Disposable same-volume controls and local confirmation | 7–15, 18 | X15, empty target, changed destination and interrupted receipt | Only the real Mac establishes exclusion |
| CX24 | Healthy inbound latch is required | ProofNearbyController, O31, C1.9 | Obsolete mutant tests correct behavior | Accepted | Mutate latch loss, context or ownership | 4, 7–8, 13 | O31–32 simultaneous healthy and faulted connections | Framework timing remains open |
| CX25 | Throw before runner handoff skips planned fallback. Existing runner already begins before its own extraction and can terminate on error | ProofNearbyController:310–358, ProofSessionRunner:32–34,59–61,99–105 | Recorder test alone insufficient | Accepted with modifications | One portable owner for read, handoff and close | 4, 6–8, 13 | O28, O32, malformed, timeout, skipped read and early close | A-28, no guarantee a frame arrives |
| CX26 | Missing run or design rejects before intended guard | PairSessionCommand:14–18, steps 29–30 | Exercise real parser and issuance with kit storage | Accepted | Single-field variations plus separate forged records | 7–8, 10, 14 | N15–16, predicate bypass and journal comparison | Synthetic qualifications stay off device CLI |
| CX27 | Deleting old run leaves stored keys and initializer dependencies | ProofSessionAuthentication:20–27,79 | Migrate whole type and callers | Accepted | Transitional method and final portable storage and helper closure | 6–8 | CR, C1.3 exact file, retained key mutant | Apple adapters checked separately |
| CX28 | C1 lacks real commits and replay manifests | Handoff §7.3, C1.9, CR, C4 | Use the real validator at its earliest valid phase | Accepted | CR ordering, C2 sheet, C3 predecessors, C4 blob controls | 7–8, 10, 18 | Wrong order, digest link, membership and phase | Future authorized commits only |
| CX29 | Injected chronology lacks checkpoints and includes adverse branches | S15–18, X9, T8 | Separate fixture families | Accepted | Prove recovery only on qualifying branch | 8, 10–12, 18 | X9, S17 chronology, S18 adverse | Historical timestamps alone confer no sign-off |
| CX30 | Swapped valid shell file or failed cd activates wrong context | D-78.16, 49b, 61 | Use one deterministic activation producer | Accepted with modifications | Validate exact bytes and bindings, guard cd, no overwrite | 4, 7–10, 13–15 | Y13, exchanged files, quoting, missing child | Trusted local shell |
| CX31 | Valid no-AP label survives an unintended rejoin | R2 §§8.7, 10.5, ProofNearbyConfiguration, X1Catalogue | Bind interval observations without prompting per connection | Accepted with modifications | Paired round, both endpoints, typed gap and restoration | 4, 6–14, 18 | O40, N36, stale or absent confirmation | Owner observation cannot establish invisible transitions |
| CX32 | Git accepts an existing empty unregistered path | Git source linked in 61, C1.7 | Parent claim avoids relying on empty-child behavior | Accepted | Exclusive private parent, fresh child and realistic stub | 4, 7–10, 13–15 | Y14, collisions, simultaneous claims, interruption | A-21 requires owner Git and storage |

**Additional findings.** Authentication’s hex conversion needs its actual helper even after removing Apple types. C1.3 includes it and removes it in a compile control. The old C1.7 positive issuance and test checkpoint paths could not survive the new qualification guards under K4–5. Require refusal there and positive handler execution in C1.5. A recovery command entering a failed, pre-existing destination could execute an unrelated package before checking state. §9.1 starts from a trusted checkout and Y13–14 exercise blocked activation. Verify C2 checks that order. C3’s later decision versions cannot demand all earlier IDs still free. Compare each against its own predecessor.


### 16.11 Independent review of CX33–CX43, revision 16

These are dispositions of proposed changes to the plan. Sources refer to the implementation at `1104a4f` unless marked r15 (the prior proposal). A “No” in the last column means the revised design addresses the planning defect. It makes no assertion about an implemented fix or a platform result. §10.14 traces the combined cases.

| ID | Independent diagnosis | Requirement or evidence | Remedy assessment | Disposition | Adopted rule | Operative locations | Proposed checks and adverse controls | Remaining limit | Blocks technical approval now? |
|---|---|---|---|---|---|---|---|---|---|
| CX33 | Valid. A correct build can coexist with a different installed version. The existing preflight lists devices and reads the built app. | R2 §10.8 lines 3562, 3578, `PreflightCommand.swift:36–64`, `ProofDeviceFacts.swift:40` | Keep strict preflight. Requiring two particular fields without a known tool schema would overstate the evidence. | Accepted with modifications | On mobile, independently match the installed ID and every interpretable exposed version, requiring at least one. Gate token release on reconciliation. Match the actual Mac launch locally. Keep fingerprint and self-check. | D-78.4,8, D-79.13, steps 5, 32, 35b, 40–42, §§9.2, 11–15, 18 | P21 and N35, change one value or destination, fail the tool, replace install, pair a passing check with contrary metadata, inspect canaries. | A-15, A-1. Actual format, version semantics, layout and device access. | No |
| CX34 | Valid. A prohibited dial decides 02 without measuring a redirect. Capability FAIL alone cannot supply 09’s SDK observation. | R2 §§8.9.3, 10.5–6, D-54, `ProbeCase.swift:23–117`, `ProofFetchCaseEvaluator.swift:33–55`, r15 §12.6 | A second verdict label alone would leave the same gap. Keep the current inventory independent of both decisions and release history. | Accepted with modifications | Count attributed observations within current subcase executions, including qualified negatives. Retain all confirmed violations across retries. Name missing or unsafe work. | D-79.12, steps 9, 53, §§9.3, 11–13, 18 | E6–8 and X6, omit just SDK or redirect beside FAIL, reverse imports, reinstall, reject FAIL-as-complete. | Actual networks, controls and SDK. Project history needs separate reconciliation. | No |
| CX35 | Valid. A valid A run and B directory can reach output creation before attachment rejects them. A run loader alone does no comparison with a caller’s try. | `VerifyRunStore.swift:54–61`, r15 D-78.9,16 and steps 47, 49a, 50 | Keep the explicit argument to catch stale activation. Use it only for comparison. Include window preparation. | Accepted with modifications | Derive all locations under the lock from the validated record. Refuse a foreign root before writes, tools or recovery. | D-78, steps 47, 49a–50, 55, §§9.1–2, 12.7, 14 | Y15 through parser and CLI, swap otherwise valid roots with spare opportunities, trace effects with only the late check left. X15 for set destination. | Local path model and existing lock assumptions. | No |
| CX36 | Valid contradiction. A plausible time on a truncated artifact can precede explicit confirmation and permit an old resolver. | r15 steps 43a–44, S16, S19, §§11.2, 12.2 | Use one time table. A fully proven original removes uncertainty directly. Forcing another action then adds no evidence. | Accepted | Discovery is historical only. Preserve confirmation bounds, adjudicate intact original evidence or require a strictly later distinct resolver. | Steps 43a–44, 50, §§9.2, 11.2, 12.2, 18.2 | S16, S18–19, X9, t1–t6, equal or older start, partial ID, self-link, late mismatch and crash. | A-7. Real action identity and comparable times may be unavailable. | No |
| CX37 | Valid ambiguity. D-79.13 already orders issuances, but filtering for unambiguous bindings first in §12.1 could reactivate I1. | r15 D-79.13, 35b and §12.1 | Order before qualification in one fold. Distinguish journal corruption from a disputed marker. | Accepted | Select the exact maximum in a valid journal. Keep historical adverse evidence and current state separately. Resolve a dispute only with reconciliation and explicit issuance. | D-79.13, steps 32, 35b, 55, §§9.2, 11–12, 18 | N35, P21, delayed I1 with disputed I2, filter-to-success mutant, valid I3 and broken ordering. | Undisclosed restore with identical observed state. | No |
| CX38 | Valid. Ordinary Stop would destroy the prepared trial. Waiting alone cannot prove the witness closed the baseline. | r15 D-79.11,14, §9.3 and A-27 | Save explicit paired closures using the existing diagnostic. Acknowledgment cannot supply missing remote evidence. | Accepted | Close each baseline before preparation, checkpoint before force-quit, recover and separately open and close the successor. Match both endpoints on import. | Steps 6c–d, 16–18, §§9.3, 11–13, 18 | O37, O40, N32, N36, interrupt persistence, drop either closure, lose witness qualification, preserve cleanup defects. | Real process death, enrollment continuity and independent Keychain re-query. | No |
| CX39 | Valid. Three local candidates at each end can overlap in only two admissible rounds. | r15 D-79.8,14 and §9.3 | No new data path needed. Compare saved round histories within the existing bounds. | Accepted with modifications | Provisional local counts, joint progress by hand and authoritative harness fold by distinct connection, device and direction. Keep independent A-01 trigger. | Steps 12i, 17–18, 53a, §§9.3, 10.9, 11–13 | N25, N33, N36, O40, disjoint omissions, multiple in one round, duplicates, early latch and exhausted bounds. | Owner comparison is provisional. Actual callback progress may stall. | No |
| CX40 | Valid. Injecting a pre-bound refusal skips the production attribution decision. The verify closure supplies no connection ID. | `DesignBParameters.swift:22–28`, `ProofNearbyController.swift:151–165,288–303`, D-79.3 | Use the existing portable recorder, with one handshake per trial listener lifetime and immutable generation. | Accepted | Reduce raw serialized events, retain competitors and late observations, corroborate only an unambiguous readable rejection. | Steps 10, 12g, 12i, 13, 16, 53a, §§8–9, 11–13 | O34 to O27, N28, N34, X5 and C1.8. Rebind stale callbacks, drop competition or invent a token. | A-24, A-28. Actual framework ordering remains open. | No |
| CX41 | Valid. The closed source set supplied only one of two required algorithms. | r15 steps 4, 33 and C1.3, `Package.swift:297` | Use option A. Both files can share a scratch target with existing dependencies. | Accepted | Bind both production sources and one fixture tree in the same attempt. Compare both with independent goldens. | D-78.2, steps 4, 33, C1.3, C1.9, §18.1 | F1–4, separate and paired omissions, swap fixture or source, unreadable file. Distinguish validator from algorithm failures. | A-1. Synthetic layouts cannot settle installed bytes. | No |
| CX42 | Valid verification gap. The prior X6 expected incomplete with two independent reasons. Dropping either guard could escape. | r15 X6, N29, §12.6 | Use a standing ordinary A failure for the control. Isolate decision and measurement, reuse existing tests for coupled invalidations. | Accepted with modifications | Start complete. Remove just a positive Finish with all measurements, then separately remove an observation beside FAIL or correct A timing. | C1.5, C1.9, §§10.14, 12.6, 18.1 | X6, E8, N29, restore pristine inputs between mutations, require exact reasons and unchanged unrelated verdicts. | Synthetic fixture only. No A identity PASS or policy exception. | No |
| CX43 | Valid preventive gap. Initial projection checks do not guarantee later directory membership. A hidden extra file leaves four hashes unchanged. | r15 steps 54–59, §§11.1, 12.7 and A-33 | Reuse the adapter with an earlier descriptor check. No new receipt in the directory. | Accepted | Require exactly four named regular files, stable identities, no links, matching hashes and validated projections at staging, publication and each subsequent local check. | Steps 54–55, 58a–59, §§9.5, 11.1, 12.7, 13, 18.2 | X15, repeat valid checks, add a hidden member or identical-content link, change directory or scope, interrupt before receipt. | Mac filesystem guarantees and point-in-time observation only. | No |

**Additional findings from this review**

- **I-132, terminal ownership (correctness).** `ProofSessionRunner.swift:79–105` and `ProofTimedExchange.swift:101–114` close channels directly. `NWConnectionFrameChannel.swift:25,42,57–58` and `ProofNearbyController.swift:88–94,317–334,371` can cancel separately. Leaving these paths active after handoff can obscure completed refusal evidence or duplicate a terminal. Steps 10a and 12e, 12h–j distinguish cancellation to unblock a read from the single evidence owner’s final delivery. O32 tests the combined portable path with a late timer and completed header. C1.8 checks the real adapter wiring. A-28 remains open.
- **I-133, owner workflow.** r15 §9.1 allowed a main checkout lacking the requested harness. An incomplete try could then direct diagnostics through its own failed destination. Use a trusted matching recovery checkout, independently verify its root and clean commit, and run diagnostics there. Include `pwd` in §14. r15’s manual window folder creation also preceded binding. Reuse 47 for window preparation and validate the set destination before control writes. Challenge the printed commands, stale shell and crossed directories in C1.7, Y13–15, X15 and C2.
- **I-134, observation integrity.** With a failed nested SDK lookup the header search in r15 §9.3 could use a different root. Even a failed command returning 1 could be mistaken for no match. Test the lookup separately and count a negative only on a reliable search. E7 exercises the actual shell block with controlled failures.


### 16.12 CX44 · Manual log location and attachment output

**Accepted. Medium severity, bounded specification ambiguity (I-135).** Revision 16 step 39 placed the script beside the supplied log. D-78.5 established ownership from receipt or action evidence, and step 47 checked registered paths. Neither checked that a hand log shared the output directory. B16 verified product layout and collisions. Y15 checked CLI and window preparation. Both could miss a valid A build exported into B with no script there. This is a defect in the proposed instructions. The existing `LisaVerifyCommand.swift` does not register `attach-build`, and `VerifyRunStore.load` reads run metadata without selecting an attachment output.

**Choice.** R2 §§10.5–6 and 10.9 (E-2, R2-A01) require platform build evidence including the log digest. They prescribe no hand-log folder. Accepting an external read-only input preserves independently attributable failures and the copied-log checks. Requiring relocation would add handling without improving the proof. D-78.5,9,13 and steps 39, 47 and 50 bind the output independently. §§8–10 and 14 specify the checks and owner path. §§12.1 and 18 preserve failure precedence and acceptance. B16, Y15 and the C1.9 mutation are future verification, with real layout and shell judgments still open under A-14, A-22 and A-25.

## 17. What changed

§§17.1–17.11 preserve the historical changes as proposed at each revision. Current instructions are in §§4–15 and 18.

### 17.1 From revision 12

- **Quickstart** points at the probe, `OV-NEAR-PROBE-A-01`, after E-2 and the roster, never at a real Design A cell.
- **Readiness** is latched on every connection, so the probe tells a TLS failure before `.ready` from one after it. A Design A dial's latch decides only with the listener's first frame on that connection, which TLS False Start can't fake.
- **Design B:** a listener latch decides only on a leaf read from that connection. The trial's pin reaches the Mac's run store, never a return. An interrupted trial's cleanup is observed.
- **Closeout:** an ordinary FAIL standing in the returned exports fails its design, Design A included, as `plans/R2.md` requires; the repair declaration doesn't mark closeout.
- **Builds:** the strict preflight accepts a receipt's destination, and an opened receipt holds its device's build until it is finalized.
- **Setup:** the persisted selection, a claim or the ledger marks an X1 run, so one without its `x1` link is guarded, not passed off as non-X1. The printed recovery command quotes its CLI.
- **Returns:** the verdict is computed once and every return carries it; details are projected per scope, and free text shares the export's aliases.
- **Manifests:** only the phase-B files C1 checks need C1's manifest; documents and records keep their own.

### 17.2 From revision 11

- **The probe** uses `OV-NEAR-PROBE-A-01`–`-03`, which both case-ID validators accept, and is diagnostic only: four outcomes from deduplicated, distinct connections, never a pass, never carried over. Design A's sweep pauses unless an unenrolled dial completed TLS.
- **Identity evidence** is bound to its physical connection, with its context captured before start and the first `.ready` latched before any TLS read. In Design A the faulted dial's latch decides; in Design B the listener's does, since a TLS 1.3 dialer can finish before the listener's decision. Design B's check is a one-dial trial with a fresh Secure Enclave key, matched by its one-use pin.
- **Decisive failures** survive supersession and import order, and unissued nonces, probe records, wrong endpoints and unqualified builds never decide. Design A is failed or undecided, and Design B can be selected beside a failed Design A.
- **Builds:** a finalized receipt owns a log by path, digest, device and case, and proves its destination; conflicting evidence is refused.
- **Setup:** five facts in one predicate, with the harness home and the CLI recorded, so recovery works from a fresh shell.
- **Returns:** scoped before they are serialized, one alias map per export across `results[]` and `x1`, and no pin anywhere.
- **Checks:** step 53a comes before step 53, and steps 11a and 11b before their callers; the app's file list comes from the tree (84); and each C1 attempt runs in its own folder, bound into CR and C4 by its manifest's digest.

### 17.3 From revision 10

- **Design A's unenrolled identity** rests on a feasibility probe of three cases, observed on both ends, since Apple's PSK selection block runs on the dialing side. Without an established signature, Design A's identity check is inconclusive, and the owner decides before nine cells are repeated. Design B's rests on its verify block (A-24).
- **Refusal evidence:** injected-fault and observed-refusal entries each have their own eligibility rule, carried from the app to the return. A proven TLS completion under an unenrolled identity is a decisive FAIL, and the five verdict outcomes stay distinct. O21 no longer expects a rejection in an authenticated control.
- **Timing** comes only from completed exchanges, so the reverse oversize direction can't fail it, while a short completed exchange still does. Both are tested end to end, through the production mapping to the exported verdict.
- **Designs** are decided: eligible, failed (by a decisive failure, or a FAIL standing at closeout), or undecided. The selection follows `Handoff.md` §8.
- **Builds:** ownership, destination and class are three findings, and E-2 fails only when all three agree. A hash mismatch is refused before any path fallback. Each plan comparison names its expected value's source and normalization.
- **Setup:** one predicate, `setupComplete`, serves every guard, the export and the sign-off. Every interruption point is disclosed, and `x1-status` recovers from the record.
- **Checks:** C1.3 compiles a closed portable source set, with each wrapper type-checked in C1.1. The 5-group is committed in dependency order. Acceptance uses each phase's own manifest, and a replay correction reruns the behavioral checks.

### 17.4 From revision 9

- **Refusals:** each report carries the fault its own connection carried, so a healthy session decides nothing, and the network and harness roles are kept apart. A refusal counts only on the evidence its producing code emits: an explicit negative verdict; a refusing device's identity refusal, corroborated by the presented digest; or a receiving device's refusal before allocation. Malformed frames, unrelated TLS errors and interruptions decide nothing. The session layer and the timed exchange now run on Linux over an in-memory channel.
- **The oversize header** is exercised in both directions, each receiving device showing its own refusal.
- **Smoke recovery** goes by time: only a pass that started after the unresolved run's reference time resolves it, and the return shows both times.
- **Attribution** has one rule, `x1-cli` then `log-paths`, kept apart from the failure's class.
- **Test plans:** the artifacts establish named properties only; the plan's other options rest on the samples and the owner's declaration.
- **Runs:** each start invocation claims at most one run, with replay, concurrency and interruption specified. Every initialized run exports, diagnostically if unfinished, including a try whose `xcodegen` failed, without `env.sh`. Every X1 evidence writer is guarded.
- **Replay:** snapshots are versioned, trees are written once per path in fresh folders, and shared checks are committed before their callers.

### 17.5 From revision 8

- **N-1 cells:** each session's pair and condition come from the catalogue, checked when the nonce is issued and again before crediting.
- **Refusals:** each passes only on evidence of that refusal, and a dropped link is interrupted. The oversize exercise has its own required check, in both records.
- **Builds:** the fingerprint is recorded at attachment and compared at the preflight and the self-check; logs are tied to their try by their own paths; the products layout is spelled out.
- **Smoke recovery:** owner-observed and unreadable runs are recorded once, with plan state unavailable, and resolved by a later attributed pass; the return and §18.2 say so.
- **Starting a try:** one checked line sources only the new try's `env.sh`; `FAILED` goes only into a folder the script created; the UDID examples quote correctly; the Mac's relaunch and the mobile installation are separate; the once-per-installation roster stays in the sheet.
- **Runs:** X1 runs come only from the start script; an unfinished try exports as a diagnostic; cleanliness is claimed only at the times it is checked.
- **Commit replay:** every committed version is saved as authored, then replayed and committed byte for byte.

### 17.6 From revision 7 (Claude's review)

- **Commits that compile:** no rename in step 5a; new APIs beside the old ones, which steps 16a–16c remove once `ProofModel` has moved; defaults for new fields and parameters.
- **CR** reuses one SwiftPM scratch path. **C1.7** runs against a stub `git` and creates no repository, so no Git exception is needed.
- **The endpoint rule** holds at the harness too; device-level checks keep counting; refusal checks take only their own fault's entries; an interrupted echo is listed, never decisive.
- **The strict preflight** is restated as nine checks, with `codesign --verify --strict` as before, and the team entitlement checked only when present.
- **The sheet:** destination variables, the project to open, products found from the log (`--derived-data`, `paths.sh`), POSIX-quoted files, a run-ID file, and what to do after a FAIL.
- **Bundles:** every bundle in a device's folders is read, oldest first, and an unread one keeps the row open; a window action without a bundle can be recorded; a failed log with an identity line binds by it.
- **Tests reach their code:** `x1-cli`'s sequence is a kit pipeline; the commands refuse synthetic stores, while the kit functions the tests call don't.

### 17.7 From revision 6

- **Inside the app:** each check and subcase is decided by precedence over eligible entries before Finish, names the entry that decided it, and ignores entries from another endpoint. The two unenrolled refusals are separate checks.
- **Signing:** the App ID prefix comes from the signature and the profile, not the team; `get-task-allow` is required in both the app and the profile on iPhone and iPad; strict verification and the development authority stay.
- **The owner's commands:** the script runs from the named commit, prints and writes `env.sh` for the parent shell; the Mac's preflight has no `--device`; a blocked window build leads to a new try, with every destination repeated.
- **Failures:** `x1-cli` attributes its own failures and reads a failed test action's bundle before stopping; unattributed failed logs never decide; bundles are named exactly and checked for order and relation.
- **Closeout:** a per-try repair disposition and each action's own plan state; bounded redacted observations for manual assumptions; `otherTries` limited to what the harness home holds, plus the try ledger.
- **Linux checks:** a synthetic store for seam output and a refusal test for device runs; CR without Git, from write-once inputs into fresh trees; C1.7's Git exception spelled out; C4 checks the removal by absence; B2 and Q1 rewritten for one build per device.

### 17.8 From revision 5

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

### 17.9 From revision 13

- Separate action evidence, device permission retries, interrupted identity cleanup and FETCH prerequisites from aggregate results. Join paired observations before verdicts.
- Tie samples to the requested commit. Reconcile receipts, smoke recovery, manual assumptions and impossible fixtures. Specify a single four-scope publication with a current declaration and irreversible repair corrections.
- Expand the replay order and portable checks, owner sheet, redaction and qualification rules. §16.9 records the review. §1.12 leaves the selection question with the owner.


### 17.10 From revision 14

Revision 15 integrates the fourteen dispositions above, preserves earlier review history and separates sweep coverage from technical failure and policy authority. It adds three proposed source operations within phase B. No new package, permanent test harness, production feature or return file is proposed. §10.13 records the combined review paths. Static review supports submitting this draft for owner review. Implementation, verification and the separate decisions in §1.13 remain outstanding.

**Review summary.** CX22–24, CX26–29 and CX32 are accepted substantially as proposed. CX19–21, CX25 and CX30–31 use modified remedies. No finding was rejected in full. §16.10 gives the limitations and the independent findings. The principal choices are a separate historical platform assessment, one issuance journal, narrow test-only recovery, single ownership of connection completion, and one validated activation path. A reservation check alone, order by import, timestamp-only installation order and label-only condition credit would each leave the corresponding failure possible.

**Evidence for this draft.** Static comparison of the baselines, source and governing texts, the counterexamples in §16.10, review of the A–G paths, operation and source inventories, check ranges, table structure and working-tree diff support this proposal. None of the implementation checks in §8, the owner actions in §9, or the outcomes in §10 was executed in this review. Approval of this text, authority to resume, choices in §1.13 and authorization of attempt 3 remain separate.

### 17.11 From revision 15

**Scope and recommendation.** Revision 16 is ready for technical plan review and approval. No remaining material contradiction was identified in static review. Implementation can start only after plan approval and separate resumption authority. A request for owner testing depends on future §18.1 evidence and separate authorization. §1.13’s three decisions concern eventual conclusion and selection. The default remains full sweeps and an open result for an undecided design. No production gate or dependency decision follows.

- **Disposition.** Accepted substantially as proposed: CX36–38, CX40–41 and CX43. Modified CX33–35, CX39 and CX42. No finding was wholly redundant or rejected. The earlier installation rule and initial publication validation covered only parts of CX37 and CX43. §16.11 explains each counterexample and remaining limit.
- **Independent choices.** Withhold mobile tokens until the separate read, distinguish missing measurements from missing Finish, use one guard for CLI and window paths, compare saved histories without new peer messaging and admit complete original smoke evidence without a self-link. I-132–134 cover adjacent defects. Omit speculative Apple schema assumptions, continuous filesystem monitoring, a new service, a second fingerprint harness and an extra return. None is needed to settle the portable decisions.
- **Inventory.** No new file operation or changed commit order. Recounted 131 future single-file commits on 123 paths, 118 phase-B operations and 89 final proof Swift files. Step 10 precedes Apple adaptation. Step 47 supplies the guard and 54 supplies validation before later consumers. C1.3 uses 40 production files including step 33. P21 and Y15 extend existing families. C1.9 has 150 rows including grouped variants. CR checks authored intermediate bytes and C4 compares committed versions later.
- **Review evidence.** Static comparison of repository versions and governing sources, independent read-only review, A–J walkthroughs, inventory and range checks, Markdown structure and diff inspection only. §§8–10 remain proposed. No toolchain, stand-in compilation, Linux behavioral verification, commit replay, Apple tooling, installation, framework callbacks, Keychain, network or publication experiment was run. Real-device facts in §13 remain open.


### 17.12 From revision 16 · CX44 only

Revision 17 preserves the scope, sequence, file inventory and prior findings of the owner-reviewed revision 16. Extend existing B16 and Y15, add one C1.9 mutation row (151 total) and check the documented path in C2. Step 47 already precedes 39 in §6. No new command, file, commit, verification phase or return field is needed.

**Owner approval record, 2026-12-15.** The owner’s conditional technical approval of revision 16 applies to this bounded successor. CX44 was independently adjudicated and resolved in the plan (§16.12). Focused static review reconciled the input and output rules, checkpoint and failure accounting, both owner paths, verification controls and acceptance criteria. The diff preserves prior controls, implementation inventory and order, return contract and pending §1.13 decisions. No material blocker remains. The condition is satisfied and technical planning is closed without another comprehensive review.

This records planning approval only. No implementation or execution check was performed. The proposed controls, Apple judgments and owner verification remain outstanding. Development stays paused under §5.

## 18. Criteria

### 18.1 Ready for the owner to run attempt 3

1. **Commits.** All 131 proposed single-file operations across 123 paths are committed in order. Include step 1, the 118 §6 phase-B operations in §7 order (excluding withdrawn 12f), 63–68 and 70–75. The tree is clean, `plans/R2.md` unchanged and privacy clean.
2. **Checks:** every check of C0, CH, C1, CR, C2 and C3 passed, each with its label and log. That includes:
   - O1–O40, F1–F4, R1–R7, B1–B28, Q1–Q4, N1–N37, E1–E8, P1–P21, M1, K1–K5, S1–S20, X1–X15, W1–W9, A1–A4, Y1–Y15, Z1–Z3 and T1–T11, all in one passing C1 attempt;
   - C1.3’s closed 40-source execution including both production fingerprint implementations and the production listener reducer, plus C1.5’s actual kit binding, measurement and publication checks. Use the 151 mutation rows and their variants in C1.9. Require B16 and Y15 to demonstrate exclusive canonical script creation, unchanged foreign directories, correct checkpoint accounting and detection of the log-relative output mutant. Check §10.14 through the named tests;
   - C1.7's owner sequences, against the stub `git`, with the recovery from a fresh shell;
   - C1 controls in that same attempt, CR’s eight in the passing replay, and C2 and C4 controls in their respective attempts;
   - the debug build, the R1 suite and S-24.
3. **C4:** every committed version equals the bytes that the phase which checked it lists. The final version of each phase-B file that C1 checks is in the manifest of the passing C1 attempt that CR names, matched by that manifest's SHA-256 (V7, RV8). D's documents and E's records, written after C1, are matched against C2's, C0's and C3's manifests (changed, CX8). Step 25's path is absent.
4. **The sheet and `guide`** give §9, and every command used appears in §14.
5. **The records are committed:** M1-8c, D-77, D-78, D-79, M1-8d, the matrix row and the checkpoint.
6. **The request** names the head commit, and asks only for §11.1's four redacted returns as one current set, or a clearly identified diagnostic for a blocked try.
7. **The labels are stated:** A-1–A-33 and S-1–S-5 stay open. Nothing above shows Xcode, XCTest, SwiftUI, signing or device behaviour.

### 18.2 Evaluating X1 from the owner's evidence

Use only the current validated set (§11.3). Keep technical coverage, proof outcome and release decisions distinct. Technical plan approval does not authorize attempt 3 or settle any §1.13 proposal. All three remain pending.
1. **Commit.** Every required observation in step 36 is available and matches the requested full commit, root, expected blobs and setting. Every status is clean. No prior disqualification. Each action has its required checkpoint or CLI samples and attribution. Changes wholly between observations remain possible.
2. **Plans.** `planHashesMatchRun` true, watch unchanged, intended `.xctestrun` accepted for each runner, all D-78.15 comparisons match the run except only unavailable properties of resolved tooling incidents (§12.2). No known difference. Current `not-repaired` for this set and no repair ever recorded. Unsampled options depend on the owner declaration.
3. **E-2:** PASS for `mac`, `iphone` and `ipad`, each with a completed step 39 attachment, a qualified build and the highest issued installation fully qualified on that physical device. Require the independent mobile installed comparison or actual Mac launch and plist match, plus the self-check and fingerprint. No fallback.
4. **Smoke.** PASS on all three, no known failure, crash, mismatch, missing required attachment, unread or pending action. For every recovered incident show §12.2’s complete direct adjudication of the original or an eligible distinct later action, with matching attribution, build, physical device, plan and attachments in both cases. Only the distinct resolver must start strictly later than the applicable reference. Retain reference kind, time, association and history. Discovery cannot qualify.
5. **N-1.** Require both full sweeps and both decisions per D-79.6, including actual conditions for each exercise. Eligibility requires nine passes with every corroboration, B one-use trials, both header directions, both paired reconnections, current installations and permissions and, for B, all A-27 qualifications including both closed intervals. A cannot earn identity PASS here. A decisive real-cell failure or ordinary FAIL standing at closeout establishes failure. List incomplete work even then. Apply A priority, recommend eligible B beside failed A only with complete sweeps, and refer two failures for redesign. Any undecided design or incomplete sweep keeps X1 open. Neither a probe nor a pending §1.13 proposal can alter that result.
6. **E-1:** all 27 case/platform pairs have current decided status and complete §12.5 measurements, including the 09 SDK observation. Compare latest attempts, persistent violations and known earlier findings. A fully measured negative can complete coverage but blocks the affected platform pending the required redesign and renewed proof. Missing prerequisites or capability evidence leave X1 open.
7. **Coverage:** `x1.coverage.complete` is true. Any missing required coverage keeps X1 open, whatever passed.
8. **Assumptions:** each of A-1–A-33 and S-1–S-5 is recorded as held, not held or not reached. Apply §13, including supported negatives, conflicts and unavailable required observations. A-33 requires the owner’s local confirmation of the exact current directory, four regular members, identities and hashes before sharing. Its final result cannot be inferred from those four files alone.
9. **Other tries:** every other initialized X1 run at the commit in the current harness home is disclosed in `x1.otherTries`, and every try started with the script under the try root in `x1.tryLedger`. Identify unavailable evidence and outstanding earlier violations separately. The harness cannot enumerate arbitrary other homes or infer remediation from absence. Carry known findings into the authorized record review (§12.5).
10. **Setup:** `x1.setup.complete` is true, which is `setupComplete`, D-78 item 16's five facts: the run's readable `x1` block, its try's claim, and the ledger's `start`, `run` and `ready` entries. `registration` is `registered`, and `ledgerRunEntry` is `present`. A diagnostic return, from a try whose setup isn't complete or is unverified, supports nothing (L6, U7, U8, V6, RV6).
11. **The record:** Claude's record of attempt 3 is committed from redacted returns only, with no owner details, and no raw identifier, pin or pin digest; each return carries the run's verdict, computed once, and only its own scope's details (RV7, CX7).
12. **Publication.** Exactly four current files from one §12.7 operation, matching names, scopes, common facts and set ID, individually redacted, locally revalidated before sharing. A diagnostic, stale or incomplete set cannot qualify. Report supersession if later facts change.
