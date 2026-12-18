# Results

## Intentional decommissioning

[Comprehensive owner cleanup](CLEANUP.md) permanently abandons the selected environment. Preview and cancellation before the first confirmation preserve it. After the first confirmation a private abandonment marker blocks ordinary harness use and the run metadata is withdrawn from lookup. A cached run cannot confer current installation or publication credit. Never share an earlier set for sign-off, including after interruption. Resume cleanup with the same scope. Do not repair, ingest or reuse discarded evidence.

A failed action, permanent integrity violation and amendment 5 retirement retain their meanings until disposal. Cleanup issues no verdict and cannot qualify an installation or demonstrate the paired A-27 trial. Only local protected-storage checks establish absence within an accessible signing group and container. Host device declarations are owner reports. Historical groups, exports, backups, OS privacy decisions, logs and caches require separate accounting. See the guide for residuals and recovery.

## `results.jsonl`

Each line is a JSON object with sorted keys. A case can have multiple observations, attempts and Finish records.

| Key | Meaning |
|---|---|
| `runID` | `run-YYYYMMDDTHHMMSSZ-<6 lowercase base32 characters>` |
| `caseID` | The case, or `<case>@sender` / `<case>@receiver` for one device of a paired case |
| `commit`, `harnessVersion` | The commit built and the harness or app version that recorded it |
| `providerInterface` | For example "Gmail API", "IMAP via Bridge", "Network framework TLS 1.2 PSK" |
| `configuration` | `digest` of the whole non-secret configuration and allowlisted `fields` |
| `platform`, `deviceModel`, `osVersion`, `xcodeVersion` | Where it ran |
| `apnsEnvironment`, `profileKind`, `modelID` | When the case involves them (omitted otherwise) |
| `assumptions`, `requiredEvidence` | What the case assumed and what it must show |
| `expectedResult`, `observedResult` | What should happen and what did |
| `resultLevel` | Only on `PASS`, one of `harness-ready`, `fixture-pass`, `provider-accepted` or `owner-verified` |
| `requiredResultLevel` | The level the case needs |
| `status` | `PASS`, `FAIL`, `NOT_RUN_ENVIRONMENT`, `NOT_RUN_CREDENTIALS`, `BLOCKED_PERMISSION` or `OUT_OF_SCOPE` |
| `executor`, `cause` | `claude` or `owner`, and the exact cause |
| `actions` | `<action ID>=<state>` for each logical action the case caused |
| `times` | Wall-clock start and end (correlation only) and monotonic start and end in nanoseconds |
| `evidenceFiles` | Evidence names, with `sha256:` digests where the harness computed them |
| `knownFinding` | The known finding (plan §17.1) the result is recorded against, if any |
| `design` | `A` or `B` for a nearby proof (X1 runs both designs under one case ID) |
| `pairSession` | `baseCaseID`, `role`, `devices`, `condition`, `harnessNonce`, `sessionCodes` plus X1 endpoint and selected timing fields |
| `checks` | Each criterion includes `id`, `status`, `observed`, `evidenceEntries` and, when available, `decidedBy` and `ignored` |

The following checks apply to nearby cells.
- `peer-identification`, `unenrolled-identity-refused`, `unenrolled-operation-key-refused`, `oversize-header-refused`, `exporter-bound-hello`, `wrong-binding-refused`.
- `reconnect-after-kill`, `reconnect-after-wifi-toggle`, `deduplication`, `100-frames-timed`.
- `tls-version-and-suite-recorded`, `local-network-prompt-recorded`, `local-network-denial-recorded`.
- For Design A, also `forward-secret-ecdhe-psk-suite`.

The proof app also records `frames-within-1-mib-budget` and `rejoin-without-discovery-secret` as information. Lisa Proof writes these same keys, so its exports import unchanged.

## The action ledger

Each logical action is recorded in the run's `actions.sqlite` under `OVA-<run-id>-<case>-<n>`. A logical action is anything that can reach a person, a device, an account or a provider. The ledger records the following states.
- `intent` is committed before any I/O.
- `submitting` is committed before the first byte.
- `accepted` or `refused` records the observed outcome.
- `ambiguous` means a submission had no answer and no evidence was found.
- `superseded` means the action was replaced by the single retry `<id>.r2` you authorized by typing `may duplicate <id>`.

## X1 evidence on your devices

Use the [owner sheet](SETUP-APPLE.md) for each step. The app writes `results.jsonl` for E-2, nearby and FETCH. The self-check needs only that file. The app writes `evidence.jsonl` for individual observations, including the separate permission and cleanup exercises. After every Finish copy both available exports to fresh locations and import each with `swift run lisa-verify import-diagnostics "$RUN" <file>`. Use `swift run lisa-verify report "$RUN"` to see the joined results and gaps.

- Each X1 event has an `eventID`. Records carry build action, fingerprint, device ID, installation token and marker. Evidence carries an immutable `origin` with the run, commit, platform, case, attempt, execution, configuration and applicable pair, design, role, direction and round. Endpoint identities, connection IDs and session codes associate observed events without aligning clocks. A Finish records its contributing evidence. `decidedBy` holds the deciding local instant `at` and `status` where known. `ignored` counts excluded evidence by reason, including interruptions.
- The harness keeps originals locally in the run's `evidence/` folder and records their digests. Re-export after late events. Repeated imports of the same event add no credit. Conflicting bytes for one event ID are quarantined and block positive credit. Keep the files intact. A waiting local check can gain its counterpart without overwriting the original Finish.
- Preserve `run.json`, `apple-evidence.jsonl`, `attempts.jsonl`, `pair-sessions.jsonl`, `local-sensitive.json`, the try ledger, build outputs, log files, result bundles and all device evidence locally. `summary.md` is also private. Never send raw setup text, keys, pins or digests, identity or network details, session codes, screenshots or logs.

## Evaluating X1

Under [D-78 amendment 1](../../plans/R2m-fix1-amendment1.md), the local build event records `identityOccurrences` and `distinctIdentities` when the log can be evaluated. Compare full UTF-8 identity lines, excluding their terminators. Only a successful Xcode window export may repeat an identical valid identity for one action. CLI logs still require one occurrence for success. The digest covers the unchanged input. A malformed identity alone establishes neither a destination conflict nor a compilation failure.

The scoped return keeps the build status and a redacted reason, including acceptance of repeated representations only after the product, test plan and script checks. The raw lines and counts stay local. This acceptance supplies one build and leaves the remaining E-2 checks open.

| Report area | Evidence and precedence |
|---|---|
| Setup and checkout | Require the matching run link, claim, start, run and ready entries for one try. Check generation separately. Compare checkout samples with the recorded root, commit and plan contents. An observed mismatch or a declared repair disqualifies sign-off even after restoration. A clean sample cannot rule out every intervening edit. |
| E-2 | An attributed compile or link failure on the proved destination or an attributed failed self-check survives retries. An unattributed failure stays diagnostic. Require one accepted signed build with a matching product fingerprint and strict ready preflight. A matching finalized CLI receipt binds its log first. Other sources include matching identity fields, an eligible hand invocation or the Mac folder. Conflicts block acceptance. |
| Installation | Use only the highest issued sequence of an intact journal, even if pending or disputed. Require matching installed app and version observations on mobile, launched location and metadata on Mac, and the correct current self-check on each device. Disputed bindings block positive credit. A new sequence invalidates affected permissions, pairs including reconnect, actor or witness cleanup, and FETCH. No earlier success reactivates. |
| Smoke | Require a checkpointed action for the correct build, plan, runner, configuration, test selection and destination, including the required attachments. Apply crash or failure first, then known mismatch, unread evidence, unresolved tooling or outstanding actions. Otherwise an accepted passing action gives PASS with E-2 qualified or pending qualification without it. No such pass means waiting. |
| Nearby | Join matching roles as described in [paired sessions](PAIRED-SESSIONS.md). Recompute current device permission checks and eligible local observations, retain failures, then evaluate paired refusals, reconnections, timing and physical conditions. Both roles must pass including both oversize directions. A local snapshot alone cannot qualify a cell. |
| Designs | A decisive security failure stands across all issued real-cell nonces. A standing ordinary failure counts until superseded. Each design requires all nine current cells for eligibility, and B requires successful A-27 on every device. A's identity refusal cannot earn PASS under this proof. Its diagnostic pattern leaves A undecided absent a genuine failure. Two failed designs require redesign. B can be recommended only if A failed and B independently qualified. Incomplete sweeps keep conclusions provisional. All policy decisions remain with the owner. |
| FETCH | Require every subcase on each platform under the latest issued attempt, using coherent controlled executions and matching Finish for positive credit. See SETUP-APPLE §5. Preserve confirmed violations across retries and replacements. A measured negative can complete its own observation, never a missing independent observation. Keep environment and tooling gaps open. A confirmed violation blocks release on the affected platform until the governing remediation and renewed proof. |
| Assumptions | A-1 through A-33 concern Apple observations. S-1 through S-5 use separate manual and derived evidence under SETUP-APPLE §6. A conflict is reported and counts as not held. Unobserved facts remain unavailable or not reached. |

Within an issuance an eligible FAIL outranks PASS. New issuances supersede ordinary outcomes in their own scope immediately, including when no evidence has arrived. Historical decisive failures, confirmed B cleanup defects and applicable platform violations remain visible. Unqualified or unsupported records earn no positive credit. A note from `observe` cannot change that verdict.

### Historical copies at a destination change

Under [D-78 amendment 3](../../plans/R2m-fix1-amendment3.md) the first window build checkpoint can bind pre-existing result copies under direct or per-project `dd/Logs/Test`. In Try 5 the same recorded iPhone result appeared under iPad DerivedData. The mechanism is unknown. The check uses the original run, try, commit, other destination, accepted build, test checkpoint, discovery and ingested pass. Both physically distinct trees must remain stable with identical relative inventories and bytes. The reader verifies each against **the source build**, including action, destination, plan, selection and all three attachments. A filename or hash alone proves no ownership. This check gives neither device new credit and never substitutes for installation qualification.

[D-78 amendment 5](../../plans/R2m-fix1-amendment5.md) changes only the rule for complete loss of an admitted redundant copy. The private build checkpoint retains the exact versions, paths, original action references and parent identities. Device smoke reports show `historicalCopies` with source category, scoped bundle alias, state and safe reason. Read `copyCounts` for the total and breakdown alongside `copyIntegrity` and `copyReason`.

| State | Consequence |
|---|---|
| `verified` | The admitted copy remains present. Only its bound original can supply credit. |
| `retired` | Repeated checks confirmed the exact entry absent under the same trusted directories. A full read of the unchanged original matched the source build, action, checkpoint, plan, selection and attachments. No independent block or credit. The location stays reserved. |
| `unavailable` | Inspection or original interpretation is pending. Withhold dependent qualification until a full recheck succeeds. A filesystem-only check cannot authorize retirement or clear a hold. |
| `invalid` | Permanent block, including loss of an original, replacement, modification, partial deletion, missing or redirected parents, conflicting ownership or any object returning to a retired slot. Restoring bytes cannot clear it. |

Keep each physical before-test inventory. Only the exact earlier path and version of a retired copy can explain that difference. Still require a single genuine new action with independent chronology and ownership. A copy cannot consume a test checkpoint, resolve an incident or justify a no-bundle claim. Other arrivals and readable results at a reused location remain subject to discovery, mismatch, crash and failure checks.

Reports and exports rescan. A transition, even retirement, supersedes a previous publication. Keep the old set private, follow [§9.5](SETUP-APPLE.md#95-at-the-end-of-a-try) and publish afresh only when clear. An unchanged audit creates no new copy event. Diagnostics remain available while blocked.

### Smoke evidence and recovery

[D-78 amendment 4](../../plans/R2m-fix1-amendment4.md) follows the physical iPad hierarchy reported in Try 6. XCTest found no tab bar there. This explains a discovery failure after a successful build and ready preflight. The owner subsequently reported a physical iPad smoke pass with runtime and expansion evidence and a passing E-2 import in Try 8. Mac preflight then observed a missing historical iPad copy. The former permanent block stands. No Mac test checkpoint was issued. The cause of disappearance remains open under A-14.

Require four destinations and one logical Results control. Mac uses toolbar tabs and click. Mobile uses a single tab bar and tap. A broken bar blocks navigation. Only an iPad without one can use a single group of four sibling buttons. A direct matching child can share its parent's branch only with consistent identity, overlapping frames and agreeing selection. Independent siblings remain separate. Activate one enabled, hittable representation once, preferring the outer button. Afterward verify Mac value or mobile selection on the same logical destination, even if SwiftUI rebuilt the elements. The header and both fields are separate assertions.

On failure, inspect the private tabs attachment for the strategy, owner branches, available states, pre-activation inventory and subsequent observation or reason for stopping. Use the ordinary reader before stopping when possible, then report separately. Preserve every failure even if multiple new actions cannot bind to a single checkpoint. The historical iPhone copy earns no iPad credit. See [Try 6 recovery](SETUP-APPLE.md#91-start-a-new-try). Never repeat an uncheckpointed action or switch workflows to excuse a failure.

[D-78 amendment 2](../../plans/R2m-fix1-amendment2.md) separates runtime extraction from build attachment and preflight. After navigation to Results, XCTest waits up to five seconds for the designated static text. It requires exactly one `buildIdentityText` and reads its label and string value. One or both must supply the same full hyphenated action UUID, 40-hex commit and 64-hex fingerprint separated by single ASCII spaces. Empty or absent companions are allowed. The only other permitted text is the exact visible caption with all three matching 12-character prefixes. Missing or ambiguous elements, unavailable text, malformed payloads and conflicts have separate failure messages.

The test retains one unchanged `lisa-proof-app-build` on successful extraction. The separate expansion test retains `lisa-proof-commit` and `lisa-proof-expansion-target`. All three use `.keepAlways`. Ingestion compares the runtime text, including case and any padding, to the independently accepted action, run commit and product fingerprint. A complete wrong identity is retained for mismatch detection. A passing action missing a required attachment fails when the export establishes absence. Unavailable tool output alone leaves evidence open. Failures and crashes stand. Even a matching ingested pass needs E-2 qualification and cannot by itself verify X1.

Keep the failure diagnostics (`lisa-proof-tabs`, `lisa-proof-hierarchy`, `lisa-proof-results`, `lisa-proof-screen`) private. A hierarchy preview may abbreviate text. It cannot establish either the full value XCTest read or a replacement payload. Preserve the failed action and follow [the owner sheet](SETUP-APPLE.md) §9.2 step 8.

`firstFoundAt` records discovery only. Until an action is identified or explicitly reconciled, a partial start time supplies no recovery basis. For an eligible tooling incident use `referenceKind` and `referenceTime` from the confirmed recovery (`recoveryAt`), a CLI action's verified end (`invocationEndedAt`), the owner's no-bundle report (`reportedAt`), or an otherwise reliably matched window action's `startedAt`. Keep the confirmation bound when a previously unreadable bundle reveals an earlier start.

An eligible absent or unreadable result can be resolved by a **distinct** matching pass starting strictly later on the same build and destination. `resolvedBy` points to that later action. If a reread instead establishes the original complete matching pass, judge it directly without a self-link. Continue checking for changed or newly readable actions. Re-ingest them even after recovery. A proven crash, failure, mismatch or missing required attachment cannot be excused by either path.

## X1 version 2 returns

The root carries `format`, `version`, `run`, `mode`, `commit`, `harnessVersion`, scoped `results`, `actions` and `x1`. The same run-wide verdict appears in each scope. The device files restrict detailed records to that device and its participation. Aliases for nonces, devices, connections, trials, attempts, bundles and session codes agree within one file across nested fields and free text. Alias maps are independent across files. Never join files by alias spelling.

| Field under `x1` | What to inspect |
|---|---|
| `scope`, `closeout`, `publication` | Scope, diagnostic or set, shared set ID and common verdict, repair declaration currency, prepublication collision check and the local-confirmation boundary |
| `setup`, `checkout`, `testPlans` | Setup facts and missing steps, generation and checkout samples, plan comparisons, limitations and declaration history |
| `tryLedger`, `otherTries`, `historyUnavailable` | Earlier stops and same-commit run summaries for separate review. Never pool credits across runs. Reconcile known findings independently when a store is unavailable. |
| `devices` | Per device, `builds` including attribution, receipt, destination evidence and preflight, `e2` with installation and self-check comparisons, `permission`, `smoke` including runs and unread counts, and `uncreditedRecords` |
| `n1` | Probe counts and outcome, conditions and connections, trials, design decisions, cells, role checks, decisive failures, missing work and provisional selection |
| `e1.cases` | Per platform, `latestStatus`, `effectiveStatus`, history, blocked work, required, completed and missing observations, `measurementComplete`, `violations` and `platformBlocked`. An effective FAIL can coexist with a current PASS or incomplete measurements. |
| `coverage`, `assumptions`, `sheetAssumptions` | Technical coverage and open reasons, Apple judgments, and supplementary owner observations and conflicts |

Technical coverage requires decided E-2 and smoke results, decided and completely measured current FETCH cases on all three platforms and both full nearby sweeps with decisions. Inspect every reported gap. Coverage, a finding of failure, transport adoption and release clearance are separate judgments.

Follow §9.5 of the owner sheet to publish one fresh set containing exactly `return-mac.json`, `return-iphone.json`, `return-ipad.json` and `return-run.json`. Check that all scopes and common facts match. The frozen files cannot attest to their own publication. The harness checks exclusive publication on the same volume and keeps the local receipt outside the set. Require **A-33 confirmed locally** for this destination from a fresh report before sharing. An extra file, hidden member, link, replacement, missing member, conflicting identity or hash, missing confirmation or changed evidence invalidates current sharing. Keep the directory intact. Publish a fresh set and disclose earlier superseded copies. Already transmitted copies cannot update themselves.

A single X1 `--redacted` file is a diagnostic only. Never assemble a set from diagnostics. All exports accept `--canaries <file>` with one value per line. Inspect redacted content before sharing and withhold any file with private data.

## Other sessions

For sessions outside X1 use `lisa-verify export <run-id> --redacted <file>`. This export keeps allowlisted configuration, digests provider references and replaces sensitive patterns in free text with aliases. Keep raw files on your machine.
