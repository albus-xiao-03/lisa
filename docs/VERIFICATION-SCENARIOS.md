<!-- R2 verification scenario register: purpose, commands, seeds, versions, inputs, expected and observed results, digests and evidence locations (plan §10 O-6, R2-DEV-02). -->
# Lisa — Verification Scenarios (R2)

This register is required by plan §10 (O-6) and R2-DEV-02. For every scenario it records:
- purpose;
- stage, executor and setting;
- commands, seeds, versions and inputs;
- expected and observed results;
- digests and evidence locations.

It contains no test code.

Two kinds of verification resource are kept apart:
- **Temporary harnesses** are created during implementation. They live only in fresh `.tmp/r2/<run-id>/` directories, which are never committed, deleted, renamed or overwritten.
- **The persistent owner harness** (`Harness/`, `Apps/OwnerVerification/`) is authored independently from the requirements, the plan and the public interfaces. It has its own case catalogue.

The R1 suite in `Tests/LisaTests/` stays unchanged (O-4, O-5, P-07).

- **Statuses (R2-GOV-04):** `PASS`, `FAIL`, `NOT_RUN_ENVIRONMENT`, `NOT_RUN_CREDENTIALS`, `BLOCKED_PERMISSION`, `OUT_OF_SCOPE`. A dash (—) means no result is recorded yet.
- **Evidence levels (plan §13):**
  - **harness-ready:** independent clean build and fixture execution;
  - **fixture-pass:** the designated controlled assertions passed;
  - **provider-accepted:** provider acknowledgement only;
  - **owner-verified:** the required actual observations were made.

A result counts only for the executor, platform, build and mode recorded with it.

## 1. Conventions

- **Run directories.** Each run has a run ID `YYYYMMDD-<label>` and its own directory, `.tmp/r2/<run-id>/`. A failed attempt keeps its files. A retry uses a new file or a new instance name.
- **Digests.** All digests are SHA-256.
- **Tree fingerprint.** Run this from the root of a tree:

  ```sh
  find . -type f ! -path './.git/*' ! -path './.tmp/*' ! -path './.build/*' -print0 \
    | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum
  ```

  On macOS, replace both `sha256sum` with `shasum -a 256`. The output format, and therefore the fingerprint, is the same.
- **Executors** (plan §10):
  - the agent in the existing Linux sandbox;
  - the agent in an authorized rootless environment;
  - the target operator;
  - the owner on a Mac with Xcode;
  - the owner on physical devices;
  - the owner with live integrations.
- **Synthetic data only.** Fixtures use `[Synthetic]`, `[Demo]` and `example.*` identities. No credential appears in a scenario record. Credentials that a throwaway loopback host issues to synthetic devices stay in the run directory, in owner-only files.

## 2. M0 baseline — run `20261224-m0`

**Baseline**
- Branch `feature/distributive`, HEAD `21c547ef5be0b79c22fb3fd54d39651617ac88c9`, clean working tree.
- Tree fingerprint `b69f3f1b8b72f2d70dfcba74fd14494969997f792c7972e77c62d4cb3f716929`, 873 files.
- `Package.resolved` `9608e8e024c6cbe0ea3fc269c5d80dcba8235c585f852de0e0c046a1dab37494`, with eight pins (plan §2).

**Toolchain**
- Swift 6.4.2 (`swift-6.4.2-RELEASE`) and swift-format 6.4.2.
- clang 21.0.0 and GNU gold 1.16.
- Debian 13 (Docker Hardened Images), Linux 7.0.14, x86_64.

**Executor:** the agent, in the existing Linux sandbox.

**Method.** Every build and test below ran on an extracted copy of the clean tree, `.tmp/r2/20261224-m0/freeze/source`. That copy has the same fingerprint as HEAD. Its build products are kept as the frozen R1 binaries for later stages (S-01–03, F-04a/b, M9). Nothing in the repository was modified.

| ID | Purpose | Command (in the frozen copy) | Expected | Observed | Evidence (under `.tmp/r2/20261224-m0/`) |
|---|---|---|---|---|---|
| M0-01 | Preserve R1 inputs before any change | `tar --exclude=./.git --exclude=./.tmp -cf …` from the clean tree, then extraction and fingerprint | Same fingerprint as HEAD | Same: `b69f3f1b…716929`, 873 files. Tar `3e7e0511c57b3760ae51db1c5551501fcfc4e2571a54318ec645e5b267a74656` (6,594,560 bytes). Re-checked after both builds: unchanged | `inventory/00-baseline-record.txt`, `e12/`, `inventory/03-frozen-products.txt` |
| M0-02 | Debug build, R2-L01 baseline portion | `swift build --force-resolved-versions --build-tests -j 6` | Exit 0 | Exit 0 in 92.19 s, no warnings, pins resolved at their locked versions, lockfile unchanged | `logs/01b-build-debug.log` |
| M0-03 | Debug suite, R2-L02 baseline | `.build/debug/LisaTests-test-runner --testing-library swift-testing` | All tests pass | **PASS**: 376 tests in 66 suites, none skipped, none failed (3.318 s) | `logs/02-test-debug.log` |
| M0-04 | Release build | `swift build --force-resolved-versions --build-tests -c release -j 10` | Exit 0 | Exit 0 in 142.25 s, no warnings | `logs/03-build-release.log` |
| M0-05 | Release suite | `.build/release/LisaTests-test-runner --testing-library swift-testing` | All tests pass | **PASS**: 376 tests in 66 suites, none skipped, none failed (3.368 s) | `logs/05-test-release.log` |
| M0-06 | Lint (plan §10 recipe, plus R1's own form) | `swift format lint --strict --configuration .swift-format -r Sources Apps Tests`, then the same without `--strict` | 0 findings | **PASS**: 0 findings and exit 0 in both forms | `logs/04-lint-strict.log`, `logs/04b-lint-nonstrict.log` |
| M0-07 | Runner location on this toolchain | `readlink .build/debug .build/release` | Plan path usable | `.build/debug` → `out/Products/Debug-linux-x86_64`; `.build/release` → `out/Products/Release-linux-x86_64`. The plan path works | `inventory/03-frozen-products.txt` |
| M0-08 | Frozen products | SHA-256 of `lisa`, the runners and `LisaTests.so` in both configurations, plus the fixture bundles | Recorded | Release `lisa` `a63c991b…`, debug `lisa` `f8eb0490…` (full digests in evidence) | `inventory/03-frozen-products.txt` |
| M0-09 | Fixture provenance | Compare the bundled fixtures with tracked `Fixtures/` | Identical | 11 of 11 files identical | `inventory/03-frozen-products.txt` |
| M0-10 | Frozen typed-client and queue drivers | A temporary package, `drivers/`, that links the unmodified R1 `LisaClient` and `LisaAPIContract` from the frozen copy. Built with the lockfile copy and `--force-resolved-versions` | Builds and uses only R1 code on the wire | Builds. The one warning was in driver code (`logs/06-…`); the rebuild after its fix has none (`logs/06b-…`). Bodies are decoded by R1's own `APIJSON` | `drivers/`, `logs/06-build-drivers.log`, `logs/06b-build-drivers.log` |
| M0-11 | Synthetic v4, queue and replay inputs | `synthetic/make-dataset.sh <instance> [port]`, and `VARIANT=deliveries make-dataset.sh …` | Schema 4, all steps as expected | `a1`: config rejected (`timezone` instead of `timeZone`), kept as a failed attempt. `a2`: one unexpected step, from a wrong harness expectation (anonymous `GET /v1/health` answers 401, as R1 documents). `a3` (default) and `d1` (deliveries): 72 steps each, 0 unexpected | `synthetic/SYNTHETIC-INPUTS-DIGESTS.txt`, `synthetic/<instance>/scenario.log` |
| M0-12 | E-5 system libraries | `probes/syslib-probe` (C, same pkg-config modules) and `probes/foundation-probe` | Recorded and reconciled | No version difference from the recorded environment. Runtime facts in §2.2 | `probes/E5-RECONCILIATION.md` |
| M0-13 | E-12 inputs for the later Mac build | §3 | Exact inputs defined | Defined; no Mac result yet | — |

**Failure classification (plan §10).** M0 found no regression, replaced behavior, environmental failure or baseline failure in the R1 suite or lint. There is no unexplained failure.

The `a1` failure and the `a2` unexpected step were in the agent's own temporary scripts. They are not R1 results.

### 2.1 Synthetic datasets

All three instances were produced by the frozen release `lisa` and the M0 drivers, through the same scenario:
- local import of the bundled mail, calendar and feed fixtures;
- a run-once cycle and one explicit preference;
- five owner tasks: future timed, date-only, overdue, future active and completed;
- an owner capture;
- pairing of a synthetic iPhone and iPad, each with dry-run push registration and permission status;
- device captures, including:
  - an identical retry, recorded with `Lisa-Replayed: true`;
  - a reused request ID with a different body, recorded as 422;
  - the same request ID from the other device, recorded as a separate capture;
- a task PATCH and its replay, and a stale PATCH (409);
- an idea edit, a reminder snooze and a notification-preference change;
- a device export attempt (403);
- three offline-queue files, which hold:
  - three pending entries;
  - one entry applied and one conflict after a flush;
  - one entry still pending after a flush against a closed port;
- a stop of the host, a second run-once and `lisa backup`.

The datasets use loopback only, dry-run delivery, no enabled source and the deterministic model.

| Collection | `a2` | `a3` | `d1` (deliveries) |
|---|---|---|---|
| tasks / ideas / captures | 7 / 4 / 6 | 7 / 4 / 6 | 7 / 4 / 6 |
| devices / idempotency | 2 / 26 | 2 / 26 | 2 / 26 |
| reminders / notifications / deliveries | 10 / 0 / 0 | 10 / 0 / 0 | 11 / 3 / 2 (`capturedDryRun` push, one per device) |
| emails / evidence / news / occurrences / proposals | 4 / 17 / 13 / 2 / 1 | same | same |
| briefs / plans / preferences / sources / audit | 1 / 1 / 1 / 4 / 28 | same | 1 / 1 / 1 / 4 / 30 |

- **Repeatability.** `a2` and `a3` have identical record counts in every collection. Identifiers and timestamps differ, because R1 uses the wall clock and random identifiers. Each instance keeps its own digests.
- **The deliveries variant.** It sets equal quiet-hour times (meaning no quiet hours) and overdue reminders at 00:00. R1's defaults would otherwise hold the overdue reminder at generation time, which was 04:20 in New York.
- **Rule for later stages.** Copy an instance into a fresh run directory before using it. Never migrate or write to the M0 copy.

Each instance contains:
- `data/` (`lisa.sqlite`, schema 4);
- `backup/` (an R1 backup with its manifest);
- `queues/` (`lisa-client-queue` version 1);
- `replay/`, with typed-client exchanges as JSON lines. Request bodies are byte-exact; the pairing code, the issued credential and `Authorization` values are redacted;
- `devices/`, the synthetic device identities, kept owner-only;
- `export.json`, `config.json5`, `out/` and `scenario.log`.

### 2.2 Observed R1 and platform facts

- **Health.** The device listener answers an anonymous `GET /v1/health` with 401. This is consistent with `docs/API.md`, where paired devices send their credential on every request.
- **Doctor text.** `lisa doctor` always adds "(the network server is not in this build)" to its API check, although `LisaAPIServer` is linked and `lisa serve` listens. This stale R1 diagnostic is recorded as a baseline gap and left unchanged.
- **SQLite 3.46.1:**
  - serialized thread safety;
  - WAL, JSON and JSONB;
  - **FTS5** and FTS4;
  - STRICT, RETURNING and UPSERT;
  - defensive mode off by default.
- **libxml2 2.9.14:**
  - With R1's parser options, an external entity is not disclosed.
  - `XML_PARSE_NOENT` would disclose it with the default loader. R1's refusing loader blocks it even then.
  - Exponential entity amplification is refused.
- **libcurl 8.14.1:**
  - OpenSSL 3.5.10;
  - nghttp2 1.64.0 (HTTP/2) and nghttp3 1.8.0 (HTTP/3);
  - IPv6.
- **Vendored BoringSSL.** NIOSSL uses `8eb25be6…` and swift-crypto uses `0226f304…`. Neither uses the system OpenSSL.
- **Foundation:**
  - 443 time zones and correct New York 2027 transitions;
  - 25-hour and 23-hour transition days;
  - exact fractional ISO 8601 round trips;
  - system tzdata 2026f.
- **Proxy exclusions.** Both `no_proxy` forms list `localhost`, `127.0.0.1` and `::1`.
- **Missing environment record.** `.tmp/r2/20261218-env/`, which plan §2 asks to preserve, does not exist in this clone. Nothing was reconstructed (ADD1-08). The Session 2 environment logs in `.tmp/env/20261222-session2/logs/` are the environment record instead.

## 3. E-12 — exact R1 inputs for the Mac build (owner, Mac with Xcode)

E-12 establishes the real build status of the unmodified R1 apps (ADD1-08) for the X7 upgrade rehearsal. It is recorded separately at X3, including failures.

1. Create the exact input tree from the baseline commit into an empty directory:

   ```sh
   git -C <repository> -c core.autocrlf=false archive --format=tar 21c547ef5be0b79c22fb3fd54d39651617ac88c9 \
     | tar -x -C <empty-directory>
   ```

2. In that directory, run the fingerprint command from §1. Expect `b69f3f1b8b72f2d70dfcba74fd14494969997f792c7972e77c62d4cb3f716929` and 873 files (`find . -type f | wc -l`). Record any difference as an E-12 provenance mismatch, and do not build from a mismatched tree.
3. Use XcodeGen 2.46.0 and Xcode 26 or later. Run `cd Apps && xcodegen generate --spec project.yml` (R1 `docs/SETUP-APPLE.md`). Put the Team ID only in the ignored `Config/Signing.local.xcconfig`.
4. Build `LisaMac` (Debug and Release), and `LisaCompanion` for the simulator and for a physical iPhone and iPad. Record for each:
   - Xcode, SDK and Swift versions;
   - the exact command or scheme;
   - the full log and its result, including every error.

   Do not change sources to make the build pass. A failure is the E-12 result.
5. Keep the built R1 apps, unchanged, for X7. Keep the R1 Linux binaries (M0-08) for the frozen-client scenarios.

## 4. Owner instructions — frozen R1 inputs from the M0 inventory

The agent's M0 generator is a temporary file and is not a deliverable. The persistent owner harness will provide its own fixture generation in a later milestone (plan §10). Until then, the owner can create equivalent R1 inputs with the frozen R1 CLI. This works on Linux, and on macOS with R1 built from the §3 tree.

1. Build R1 from the §3 tree with `swift build --force-resolved-versions -c release`. Use only that build's `lisa`.
2. Write a configuration with these settings:
   - `version: 1`;
   - an absolute `dataDirectory` in a new directory;
   - `timeZone: "America/New_York"`;
   - `api: { bindAddress: "127.0.0.1", port: <free port> }`;
   - `delivery.modes` all `"dryRun"`;
   - `approvedEmailAddresses: ["owner@example.com"]`.

   To reproduce the deliveries variant, also set `reminders.quietHours` to equal times and `reminders.overdueReminderTime: "00:00"`.
3. With no host running, import the bundled fixtures, then run one cycle and set one explicit preference:
   - `lisa import --format mail|calendar|feed --key fixtures-<kind> <tree>/Fixtures/<kind>`;
   - `lisa run-once`;
   - `lisa preference set brief.time 07:15`.
4. Start `lisa serve`. Then add tasks with `lisa task add …`:
   - a future timed deadline;
   - a date-only deadline;
   - a past deadline;
   - a further future deadline;
   - one task completed with `lisa task set-status completed`.

   Capture an idea with `lisa capture --request-id <id> …`.
5. Pair the real R1 companion apps with `lisa device pair-code` to produce device registrations, idempotency records and genuine queue files. Act offline on each device to create pending queue entries. The owner performs this step on the devices. The resulting queue files belong to the X7 rehearsal.
6. Stop the host and run `lisa backup --output <directory>`. Record the SHA-256 of `lisa.sqlite`, the backup and its manifest, and every queue file.

## 5. Scenario register (later stages)

Rows are added as scenarios are implemented and run. A dash (—) means no run is recorded yet.

| Scenario | Stage (plan §§9–10) | Executor | Status | Run records |
|---|---|---|---|---|
| S-01–03 frozen typed client, queue file and CLI against every §5 route | M3/M9 | Agent (Linux) with M0-08/10/11 inputs | — | — |
| S-04/05 enrollment preflight, retry and cancellation | M1/M3, X2, X4 | Agent, then owner | M1 contract portion PASS (fixture-pass, agent, Linux). M3, X2 and X4 open | §6 M1-06: M1-CRYPTO, M1-OWNER-TEXT, M1-MESSAGES |
| S-06–08 concurrent snapshots, cursor races, zone changes, 3 MiB note | M2/M3/M5 | Agent | M2 replica portion PASS (component, agent, Linux). A paged snapshot install interrupted by a relaunch or a process kill keeps the previous view and pending local work. It then resumes the same cut, or abandons a cut Core no longer serves and fetches again. The published view equals the ledger's cut, with the pending save kept over it. A batch that skips past the cursor and an older cut are refused. A peer delete during a snapshot swap stays held in both views. Open (M3/M5): the other S-06–08 cases (Core decisions during snapshots, a reviewed set and its operation in both orders across epochs, multi-day overlaps, zone changes crossing midnight, stale empty proofs, unseen edits, the 3 MiB note) and the stall measurements | §8 M2-06: M2-INSTALL; §8 M2-09: store InstallTests and CrashTests, engine ReconcileTests |
| S-09/10 and N-A restore with witnesses, fencing and re-anchoring | M3/M4, M8, X7 | Agent, rootless environment, owner | Open. The trust and recovery-head contract vectors it relies on PASS (fixture-pass, agent, Linux); no restore has run | §6 M1-06: M1-TRUST, M1-MESSAGES |
| S-11/12 claims at backup cut and handoff interruptions (KF-1/KF-2 observations) | M3/M8 | Agent | — | — |
| S-13 and N-B frozen startup, encrypted exports and rollback guards | M5/M9, X7 | Agent, owner | — | — |
| S-14/15 destination suite and actual publication | M7/X5, M4 | Agent, owner, operator | — | — |
| S-16/17 limits and real disk full | M1–M3/M6 | Agent, rootless environment (E-4) | S-16 M1 contract portion PASS (fixture-pass, agent, Linux): encoded bounds at and one over their limits, invalid UTF-8 and malformed encodings. Allocation was not measured. S-16 M2 portion PASS (component, agent, Linux): 300 waiting dependents released in bounded passes while interactive saves continue, staging interrupted by kills, abandoned cuts, and WAL growth under a pinned reader. The measured values are in §8 M2-11. S-17 M2 portion PASS (component): a page-limited replica refuses a save it cannot keep and reports none, and bulk intake stops at the reserve while local saves continue. Real disk full (E-4) is BLOCKED_PERMISSION, pending O-3 (§8 M2-13). M3 and M6 portions open | §6 M1-06: M1-CODEC, M1-MESSAGES, M1-L32; §8 M2-06: M2-REPLICA; §8 M2-09, M2-11, M2-13 |
| S-18/19 duplicate intent and deletion canaries | M2/M3/M5/M7–M9 | Agent | S-19 suppression at M2 PASS (component, agent, Linux). Synthetic canaries in a committed title and an unsent edit leave no read, search, exchange or submission while held, once committed or after a restart. A tombstoned item's view keeps no content. Reported, not passed: after a truncating checkpoint the deleted text remains in the signed envelopes and the search index's segments. Raw cleanup is due at M3 (R2-DEC-10). S-18, and S-19 from M3 (index purge, nested responses, generated artifacts, snapshots and rollback copies), open | §8 M2-06: M2-MERGE; §8 M2-10, M2-12 |
| S-20 heartbeat, lock, volume and signal | M3/M4 | Agent, rootless environment | — | — |
| S-21–24 controlled request counts and owner-harness checks | M1 onward | Agent, owner | S-24 PASS at M1 and again at M2 (harness-ready, agent, Linux; 14 cases). The owner's own S-24 run (§7) and S-21–23 (M7–M8) open | §6 M1-06, M1-07, M1-08; §8 M2-06, M2-07, M2-08 |
| F-01, F-01a provisional deletion and final non-application | M2/M3, M5/M6/M8/M9 | Agent, owner (X) | F-01 M2 replica portion PASS (component, agent, Linux; simulated Core). A valid peer delete during a snapshot swap stays held in both views. Process kills on both sides of hold persistence, publication and disposition leave the state before or after the step, and retries complete it once. On rejection the only unsent edit is restored once. A revoked origin's unseen delete is released only by a verified final non-application proof. A delete accepted before the revocation stays effective. Without a proof the item stays suppressed for review. Independent holds are released one by one. Open: the Core ledger and authenticated lookup (M3), relay paths (M6), and the M5, M8 and M9 repeats. F-01a: only its replica stage ran, in the temporary suites (not owner-harness evidence). Its M3 and M6 stages are open | §8 M2-09: store InstallTests and DeletionTests, engine RevocationTests; §8 M2-12 |
| F-02 separate consent and pending enrollment | M3/M5/M6 | Agent, owner (X2–X4) | — | — |
| F-03 unwitnessed restores | M3/M4, M8, X7 | Agent, rootless environment, owner | — | — |
| F-04a/F-04b R1 rollback replay and schedule regeneration | M9, X7 | Agent with M0 inputs, owner | — | — |
| F-05 trust-only refresh and peer repair | M6 | Agent, owner (X4) | — | — |
| F-06 concurrent planning intent | M2/M3/M5/M6, M8/M9 | Agent, owner (X3/X4) | The M2 causal portion passes in the temporary merge suites only (not owner-harness evidence). An accept and a move of one proposal on two devices both survive, equivalent placements collapse and independent split parts merge. Mismatched proposal bindings are refused, and a resolution keeps an unseen concurrent candidate. Open: Core, clients, relay and the M8/M9 integration | §8 M2-09: merge RuleTests |
| L36/DEL-02 three-client partition demonstration | M6/M9 | Agent | — | — |
| LIMIT-03 performance evidence | M2/M5/M6/M9, X4/X7 | Agent, owner | Open. M2 component latencies are recorded at small scale only (`docs/REPLICA.md`); they are not a §10 result. The §10 method (10,000 records, 100,000 operations, three clients, 200 trials, nearest-rank p95) is due by M5 | §8 M2-11 |

## 6. M1 contracts and owner harness — run `20261224-m1`

**Revision**
- Branch `feature/distributive`, HEAD `a023754c9a7171c40c98991c10bb476f164d2ee8`. The working tree was clean before and after every run.
- Tree fingerprint `22eb87841bd553c8c3c357e05da4f2facecaa8391137410d348a9f27e8b2824f`, 928 files.
- `Package.resolved` is unchanged (`9608e8e0…`). No dependency was added. P-08 is a proposal only (`docs/DECISIONS.md` R2-DEC-08).

**Toolchain:** as in §2, plus OpenSSL 3.5.10 at `/usr/bin/openssl` and Python 3.14.11 for the vector generator.

**Executor:** the agent, in the existing Linux sandbox.
- Fixture mode only: synthetic data and in-process controlled targets.
- No network connection, account or credential was used.

**Evidence categories.**
- **Implemented and locally verified (Linux):** the codecs, the message catalogue, the trust decisions and the owner harness.
- **Controlled substitutes:** the in-process targets of the S-24 cases.
- **Not run:**
  - integration with a Core, TLS or a network transport (no endpoint exists at M1);
  - Apple platforms (E-2, §7);
  - physical devices, live providers and owner-operated sessions.

| ID | Purpose | Command | Expected | Observed | Evidence (under `.tmp/r2/20261224-m1/`) |
|---|---|---|---|---|---|
| M1-01 | Committed, unchanged inputs | `git status --porcelain=v1 --untracked-files=all`, the §1 fingerprint and `sha256sum Package.resolved` | Clean tree; pins unchanged | 0 status lines before and after. Fingerprint `22eb8784…2824f`, 928 files. Lockfile `9608e8e0…` | `logs/149-tree-state.log`, `logs/164-tree-state-after.log` |
| M1-02 | Whole package from an empty build directory (R2-L01, M1 tree) | `swift build --force-resolved-versions --build-tests [-c release] --scratch-path <new directory>`. Dependencies came from the local SwiftPM cache at the pinned revisions | Exit 0, no warnings | Debug: exit 0 in 72.51 s. Release: exit 0 in 151.93 s. 0 warnings and 0 errors in both | `logs/166-clean-full-debug-build.log`, `logs/169-clean-full-release-build.log` |
| M1-03 | R1 suite on the M1 tree (R2-L02) | `<products>/LisaTests-test-runner --testing-library swift-testing` | 376 tests in 66 suites pass | **PASS** in debug and release, from the working build and from the M1-02 builds | `logs/151-…`, `logs/157-…`, `logs/167-…`, `logs/170-…` |
| M1-04 | Incremental builds | `swift build --force-resolved-versions --build-tests -j 6`, then with `-c release -j 10` | Exit 0, no warnings | Exit 0 and 0 warnings (4.08 s and 113.16 s) | `logs/150-debug-build.log`, `logs/156-release-build.log` |
| M1-05 | Lint, now including `Harness` | `swift format lint --strict --configuration .swift-format -r Sources Apps Tests Harness` | 0 findings | **PASS**: 0 findings, exit 0 | `logs/155-lint.log` |
| M1-06 | Owner harness, every case: contracts, the L05, L16 and L32 contract portions, and S-24 | `lisa-verify run --state <new directory> --executor agent --revision a023754c…` | 24 PASS | **PASS** in all five runs (debug, release, the M1-08 build and both M1-02 builds). Each run: 10 contract cases at fixture-pass and 14 S-24 cases at harness-ready. Case list digest `823893db…` | `logs/152-…`, `logs/153-debug-harness-report.md`, `logs/158-…`, `logs/160-…`, `logs/168-…`, `logs/171-…`; `harness-state-33`, `-34`, `-35`, `-37`, `-38` |
| M1-07 | Preflight writes and sends nothing | `lisa-verify preflight --state <absent directory>` | Exit 0; nothing created | Exit 0. The state directory was not created | `logs/154-preflight.log` |
| M1-08 | Independent harness build | `swift build --force-resolved-versions --product lisa-verify --scratch-path <new directory>` | Exit 0, no warnings | Exit 0 in 18.37 s, 0 warnings | `logs/159-clean-harness-build.log`, `clean-build-06/` |
| M1-09 | Frozen vectors | `python3 -I -B Harness/Fixtures/vectors/generate.py --work <new directory> --out … --replace`. It uses the Python standard library and the OpenSSL command line, independently of the Swift code | The manifest matches; every vector gives its expected result | 221 vectors in 13 families. SHA-256 `6bcb81a7…0f74` (536,226 bytes), the same as `MANIFEST.sha256`. The file holds no private key or PEM block. Per case: CODEC 52, CRYPTO 37, OWNER-TEXT 38, MESSAGES 49, NEGOTIATION 17, TRUST 27, L05 2, L16 23 and L32 11, all as expected | `logs/120-vector-generation.log`, `harness-vectors-work-07/` (synthetic keys), `logs/153-…` |
| M1-10 | Tampered fixtures are refused | `preflight` and `run --case M1-CODEC` against a copy of the fixtures whose vector file was edited after its manifest was written. This was run on an earlier, uncommitted vector file; S24-CATALOGUE repeats the check in every run (M1-06) | Refused before any vector is used | Preflight FAIL on the manifest check (exit 1). M1-CODEC FAIL: the vector file does not match the manifest. The redacted export of that run was written | `logs/68-tampered-fixtures.log`, `logs/70-tampered-fixtures.log`, `fixtures-tampered-01/`, `harness-export-02.json` |
| M1-11 | Temporary contract tests (not deliverables) | `swift test` in `contract-tests-03/` against the vectors | All pass | 54 tests in 10 suites passed | `logs/161-…`, `logs/162-test-contract-tests.log` |
| M1-12 | Reverse cross-check: Swift output verified by Python and OpenSSL | `python3 -I -B verify.py out-01/swift-signed-09.json out-01/verify-work-09`, in `crosscheck/` | 0 failures | 0 of 9 failures | `logs/163-crosscheck-verify.log` |
| M1-13 | Review fixes and mutation check (R2-DEC-09) | The pre-fix trust and label code, in a separate package copy, against the new vectors | The new vectors detect each flaw | Pre-fix M1-TRUST FAIL on TR-18, TR-19 and TR-21. Pre-fix M1-CRYPTO stopped with "Illegal instruction" (exit 132) on a purpose label. With the fixes: 24 PASS | `mutation-01/`, `logs/93-…` to `logs/96-…` |
| M1-14 | Requirement and scenario tags follow plan §§10 and 12 | Review of every vector's and case's tags against the plan's definitions | Each tag names what the case verifies | Corrected in `71b684cc`–`c573ec3d` (vectors and contract cases) and `a023754c` (M1-XC). `lisa-verify guide` and the report show the corrected tags | `logs/124-m1-commits-tags.log`, `logs/146-guide-xc.log`, `logs/147-m1-commit-xc.log` |
| M1-15 | `cleanup --confirm` removal | — | — | **BLOCKED_PERMISSION.** Not executed: every harness state directory here is a temporary file that must not be deleted (`CONSTRICTION.md`). The S-24 cases verify cleanup planning only (R2-DEC-07). The owner can run it on their own state directory | — |
| M1-16 | P-08 recheck | Read-only public fetches of the `swift-certificates` 1.21.1 tag, manifest and licence | Matches the plan | Tag 1.21.1 at `84f03faf…`. Tools version 6.1, Apache 2.0. Compatible with the current swift-crypto and swift-asn1 pins. Nothing was added | `logs/72-p08-recheck.txt` |
| M1-17 | E-2: the M1 modules on Apple platforms | §7 | — | **NOT_RUN_ENVIRONMENT.** It needs the owner's Mac with Xcode | — |

**Coverage of the M1 decisions.**
- **Persistent owner harness (fixture-pass).** It covers:
  - the codecs, signatures and purpose labels;
  - owner texts and picture frames;
  - the bytes and signatures of every M1 message type;
  - negotiation;
  - roster trust evaluation (`TrustEvaluator`), member authorization and replay identity.
- **The agent's temporary tests only** (`contract-tests-03/`, M1-11). They cover:
  - nearby admission and trust-refresh decisions (`NearbyAdmission`);
  - the binding of receipts, batches, assignments, TLS anchors and final non-application proofs to their context (`CoreStatementVerification`);
  - owner-text preflight and the pin policy;
  - trust freshness.

  These are implementation checks, not owner-harness evidence. Their owner-harness cases are due with the first milestones that use them:
  - M2 for Core statements and freshness in the replica engine (delivered: M2-STATEMENTS, §8);
  - M3 for enrollment preflight and pins;
  - M6 for nearby admission.

**Failure classification (plan §10).**
- No regression was found in the R1 suite, the builds or lint.
- These defects in the agent's own M1 work were found and fixed. Each is recorded with its evidence:
  - six review findings in the trust and label code (R2-DEC-09, M1-13);
  - requirement and scenario tags that did not match the plan's definitions (M1-14);
  - one line-length lint finding, fixed before the first commit (`logs/100-lint.log`, `logs/101-lint.log`).
- Agent-side incidents:
  - `python3 -m py_compile` wrote a `__pycache__` directory into `Harness/Fixtures/vectors/`, despite `-B`. It was moved to `stray-pycache-01/`, not deleted, and never committed.
  - `regression-03.sh` was prepared, superseded and never run.
- Earlier regression runs are kept with their logs:
  - run 01 and run 02 on the uncommitted M1 work;
  - run 04 at `de49db3c`;
  - run 05 at `c573ec3d`.

  Runs 06 and 07, at `a023754c`, are the M1 result.

## 7. E-2 — the M1 and M2 modules on Apple platforms (owner, Mac with Xcode)

E-2 starts at M1 with the real modules and stays due through X3 (plan §9 M1 exit; addendum R2-ADD1-09).
- **At M1 it covers:**
  - the portable modules `LisaCrypto`, `LisaSyncProtocol` and `LisaTrust`;
  - `LisaTime`, which they use;
  - the `lisa-verify` harness on macOS.
- **At M2 it adds** the replica modules `LisaMerge`, `LisaReplicaStore` and `LisaSyncEngine`, the `CSQLite` module map for the system SQLite, and the four M2 harness cases (§7.1).
- **Later:** the real clients join at M5 (X3).

Record every result, including failures, with the executor "owner, Mac with Xcode".

1. **Create the input tree.** From commit `a023754c9a7171c40c98991c10bb476f164d2ee8`, create the exact tree in an empty directory, as in §3 step 1:

   ```sh
   git -C <repository> -c core.autocrlf=false archive --format=tar a023754c9a7171c40c98991c10bb476f164d2ee8 \
     | tar -x -C <empty-directory>
   ```

   Run the §1 fingerprint there. Expect `22eb87841bd553c8c3c357e05da4f2facecaa8391137410d348a9f27e8b2824f` and 928 files. If the tree does not match, do not build it; record the mismatch.
2. **Record the environment:** `sw_vers`, `xcodebuild -version`, `xcodebuild -showsdks` and `swift --version`. The package needs Swift tools 6.2 or later.
3. **Build with SwiftPM on macOS.** In that tree, run:

   ```sh
   swift build --force-resolved-versions --product LisaTrust
   swift build --force-resolved-versions --product lisa-verify
   ```

4. **Build with Xcode for each platform.** Run `xcodebuild -list` and use the `LisaTrust` scheme it lists. That scheme builds its dependencies too.

   ```sh
   xcodebuild -scheme LisaTrust -destination 'generic/platform=macOS' build
   xcodebuild -scheme LisaTrust -destination 'generic/platform=iOS' build
   xcodebuild -scheme LisaTrust -destination 'generic/platform=iOS Simulator' build
   ```

   - **iPadOS.** iPadOS uses the iOS SDK, so the generic iOS destination builds these modules for iPhone and iPad alike.
   - **Scope.** Build only these modules. The R1 targets that use Linux system libraries are not part of E-2 at M1.
   - **Signing.** It does not apply, because only libraries are built. It applies once app targets exist (M5).
5. **Run the owner harness on the Mac.**

   ```sh
   swift run lisa-verify preflight
   swift run lisa-verify run --revision a023754c9a7171c40c98991c10bb476f164d2ee8
   swift run lisa-verify report --run <run-id>
   swift run lisa-verify export --run <run-id> --out lisa-verify-<run-id>.json
   ```

   - **Expected result:** 24 PASS, as on Linux.
   - **OpenSSL.** On macOS, `/usr/bin/openssl` is usually LibreSSL. M1-XC uses `openssl dgst -sha256 -verify`. Record what the case observes.
6. **Record each result.** For every build and run, record:
   - the versions;
   - the exact command;
   - the full log and the result, including every error.

   Do not change sources to make a build pass: a failure is the E-2 result. Share harness results only through `lisa-verify export`, which writes redacted fields.

### 7.1 At M2: the replica modules

Repeat steps 1–6 with these changes. The M1 steps stay valid for their own commit.

1. **Input tree.** Use commit `bc875b405ffadd07921d8500bbfd0e2e69390644`. Expect the fingerprint `7a6b235595daf22e6fe47bd5e5af4b6445ec720d50fbe5abf9ee8d37cb374810` and 952 files.
2. **Environment.** Also record the Mac's SQLite:

   ```sh
   sqlite3 --version
   sqlite3 :memory: 'PRAGMA compile_options;'
   ```

   - **FTS5.** The replica's search index needs FTS5 (`ENABLE_FTS5` in the list). Without it, opening a replica fails, and so does every M2 case. Record that as the result.
   - **Secure delete.** FTS5 `secure-delete`, planned for M3, needs SQLite 3.44 or later.
   - **Library.** The package links the SDK's `libsqlite3`, and the M2 cases use that library.
3. **SwiftPM.** In that tree, run:

   ```sh
   swift build --force-resolved-versions --product LisaSyncEngine
   swift build --force-resolved-versions --product lisa-verify
   ```

   `LisaSyncEngine` builds `LisaMerge`, `LisaReplicaStore` and the `CSQLite` module map with it.
4. **Xcode.** Use the `LisaSyncEngine` scheme with the three destinations of step 4. The scheme builds its dependencies, including the M1 modules.
5. **Harness.** Run step 5 with `--revision bc875b405ffadd07921d8500bbfd0e2e69390644`.
   - **Expected result:** 28 PASS, as on Linux. That is the M1 cases and the four M2 cases of session `M2-REPLICAS`.
   - **SQLite.** The M2 cases open real SQLite files in the run directory, so they also exercise the Mac's SQLite and FTS5.
6. **Record each result** as in step 6, with the SQLite version and compile options.

## 8. M2 replicas — run `20261224-m2`

**Revision**
- Branch `feature/distributive`, HEAD `bc875b405ffadd07921d8500bbfd0e2e69390644`. The working tree was clean before and after every run.
- The commits after this revision change documentation and records only: `869d372f` (the measured limits in
  `docs/REPLICA.md`, M2-11), this section and the checkpoint.
- Tree fingerprint `7a6b235595daf22e6fe47bd5e5af4b6445ec720d50fbe5abf9ee8d37cb374810`, 952 files.
- `Package.resolved` is unchanged (`9608e8e0…`). No dependency was added. The replica uses the package's existing
  SQLite module (`LisaSQLite`: the system SQLite, 3.46.1 with FTS5).

**Toolchain:** as in §2.

**Executor:** the agent, in the existing Linux sandbox.
- Fixture mode only: synthetic data, real SQLite files inside run directories, and in-process links.
- No network connection, account or credential was used.

**Evidence categories.**
- **Implemented and locally verified (Linux):** `LisaMerge`, `LisaReplicaStore`, `LisaSyncEngine` and the four M2
  harness cases.
- **Simulated:**
  - Core. The harness cases use a reference ledger that orders decisions as Core will, and M2-STATEMENTS signs its
    statements with a synthetic Core key. The temporary engine suites use a simulated Core. With a synthetic P-256
    key, it signs rosters, recovery heads, receipts, dependency waits, change batches, snapshot pages and final
    non-application proofs.
  - Nearby peers: engine pairs in one process, with no transport.
- **Not run:**
  - integration with the Core ledger (M3) and a nearby transport (M6);
  - real disk exhaustion (E-4, M2-13);
  - Apple platforms (E-2 for the M2 modules, M2-14);
  - physical devices, live providers and owner-operated sessions.

| ID | Purpose | Command | Expected | Observed | Evidence (under `.tmp/r2/20261224-m2/`) |
|---|---|---|---|---|---|
| M2-01 | Committed, unchanged inputs | `git status --porcelain=v1 --untracked-files=all`, the §1 fingerprint and `sha256sum Package.resolved` | Clean tree; pins unchanged | 0 status lines before and after. Fingerprint `7a6b2355…74810`, 952 files. Lockfile `9608e8e0…` | `logs/141-tree-state.log`, `logs/165-tree-state-after.log`; for the reruns `logs/167-…`, `logs/177-…`, `logs/179-…` and `logs/188-…` |
| M2-02 | Whole package from an empty build directory (R2-L01, M2 tree) | `swift build --force-resolved-versions --build-tests [-c release] --scratch-path <new directory>` | Exit 0, no warnings | Debug: exit 0 in 74.25 s. Release: exit 0 in 152.07 s. 0 warnings and 0 errors in both | `logs/150-clean-debug-build.log`, `logs/153-clean-release-build.log` |
| M2-03 | R1 suite on the M2 tree (R2-L02) | `<products>/LisaTests-test-runner --testing-library swift-testing` | 376 tests in 66 suites pass | **PASS** in debug and release, from the working build and from the M2-02 builds | `logs/144-…`, `logs/148-…`, `logs/151-…`, `logs/154-…` |
| M2-04 | Incremental builds | `swift build --force-resolved-versions --build-tests -j 6`, then with `-c release -j 10` | Exit 0, no warnings | Exit 0 and 0 warnings (4.13 s and 115.04 s) | `logs/143-build-debug.log`, `logs/147-build-release.log` |
| M2-05 | Lint | `swift format lint --strict --configuration .swift-format -r Sources Apps Tests Harness` | 0 findings | **PASS**: 0 findings, exit 0 | `logs/142-lint.log` |
| M2-06 | Owner harness, every case: M1 contracts, S-24 and the four M2 cases | `lisa-verify run --state <new directory> --executor agent --revision bc875b40…` | 28 PASS | **PASS** in all five runs (debug, release, both M2-02 builds and the M2-08 build). Each run: 10 contract cases and the four M2 cases at fixture-pass, and 14 S-24 cases at harness-ready. Case list digest `1eb199bd…` | `logs/145-…`, `logs/149-…`, `logs/152-…`, `logs/155-…`, `logs/157-…`; `harness-final-06` to `-10` |
| M2-07 | Preflight writes and sends nothing | `lisa-verify preflight --state <absent directory>` | Exit 0; nothing created | Exit 0. The state directory was not created | `logs/146-preflight.log` |
| M2-08 | Independent harness build | `swift build --force-resolved-versions --product lisa-verify --scratch-path <new directory>` | Exit 0, no warnings | Exit 0 in 18.49 s, 0 warnings | `logs/156-clean-harness-build.log`, `build-clean-06/` |
| M2-09 | Temporary suites (not deliverables) | `swift test` in `merge-tests-01/`, `store-tests-01/`, `engine-tests-01/` and `deletion-tests-01/`, in debug, then the last three in release. Then `store-tests-02/` and `engine-tests-01/` three more times in each configuration | All pass | **FAIL, then PASS after a test correction.** Merge: 31 tests in 5 suites. Engine: 32 in 6. Deletion: 4 tests in 2 suites (28 cases). All passed in each configuration. Store: 32 tests in 7 suites passed in release. In debug, one case failed: a helper killed 15 ms after launch had not yet reported its writer, and the test required that line (`logs/159-…`). The test stopped there, so its other checks did not run for that case. Earlier runs of the case had reported 0 to 6 saves. The corrected copy, `store-tests-02/`, accepts that outcome only if nothing is reported, committed or visible and the next writer names no predecessor. It also adds a 0 ms kill, which always produces that outcome. It passed 3 times in debug and 3 in release (`logs/166-…` to `logs/177-…`). The engine suite also passed 3 more times in each configuration (`logs/178-…` to `logs/188-…`). `store-tests-01/` is kept unchanged | `logs/158-…` to `logs/164-…`, `logs/166-…` to `logs/188-…`; `store-tests-02/` |
| M2-10 | Mutation checks: do the tests detect each rule's removal? | The rule removed, in the repository with the original saved and restored, or in a copy of the committed tree | The tests fail without the rule and pass with it | Epoch lineage: the engine test fails (`logs/52-…`) and passes restored (`logs/54-…`); the store test fails under the earlier rule (`logs/59-…`). Statement floor: forged receipts accepted (`logs/71-…`); in a copy of `f25d6591` without the check, M2-STATEMENTS FAIL, 2 of 9 checks (`logs/118-…`). Empty tombstoned view: under the earlier projection the canary test fails (`logs/131-…`) and M2-MERGE fails 4 of 12 checks (`logs/135-…`); both pass with it (`logs/129-…`, `logs/133-…`). Every original was restored byte for byte | `logs/39-…` to `logs/71-…`, `logs/116-…` to `logs/118-…`, `logs/127-…` to `logs/135-…`, `mutation-harness-01/` |
| M2-11 | Measured limits (LIMIT-03 small-scale portion; M2 exit "record actual limitations") | The store and engine suites at the revision above, four runs of each in debug and in release | Recorded | Release: while 300 dependents were released in passes of 64, an interactive save took a median of 0.62–0.77 ms and at most 0.85 ms in the store. Through the engine it took a median of 0.62–0.91 ms and at most 49 ms. An edit of an item with 300 residual operations took 15.5–16.8 ms (median of five edits). A reader held open for 200 saves let the WAL grow to 16,088,632 bytes. A passive checkpoint copied 97 of its 3,905 frames, and the WAL truncated to 0 once the reader closed. A replica limited to 160 pages of 4 KiB fit 8 saves and refused the next. The debug values and the full table are in `docs/REPLICA.md`. These are small-scale component measurements, not the §10 LIMIT-03 method | Store: `logs/159-…`, `logs/162-…`, `logs/170-…` to `logs/176-…`. Engine: `logs/160-…`, `logs/163-…`, `logs/181-…` to `logs/187-…`. `docs/REPLICA.md` |
| M2-12 | S-19 suppression at M2 and the F-01 replica portion | `deletion-tests-01/`: synthetic canaries in a committed title and an unsent edit; SIGKILL of a helper process around hold persistence, publication and disposition | No read, search, exchange or submission returns deleted text; every kill leaves the state before or after the step; retries complete it once | **PASS (component).** Nothing leaked while held, once committed or after a restart, and the tombstoned view is empty. Kills: 7 around custody of the delete, 14 around its acceptance or rejection (the rejected edit restored once), and 7 around publication while held, in which the hold stayed in force. Integrity "ok" after each. **Reported, not passed:** after a truncating checkpoint the deleted text remains in the signed envelopes and the search index's segments. The database file holds 5 copies of the committed title's canary and 2 of the unsent edit's, and the WAL holds none, in debug and in release. Raw cleanup is due at M3 (R2-DEC-10) | `logs/129-…`, `logs/161-…`, `logs/164-…` |
| M2-13 | E-4: real disk exhaustion on isolated bounded storage | — | — | **BLOCKED_PERMISSION.** O-3 could not show that the granted rootless engine and context match the only Docker context here (`unix:///var/run/docker.sock`). No Docker daemon was used. The page-limit refusal (L33) is covered at the component level (M2-REPLICA) | `logs/01-o3-check.txt` |
| M2-14 | E-2: the M2 modules on Apple platforms | §7, extended below | — | **NOT_RUN_ENVIRONMENT.** It needs the owner's Mac with Xcode | — |
| M2-15 | First final regression, at `f25d6591` | The M2-01 to M2-09 commands | — | All passed. It is superseded by this run, because the tombstoned-view fix followed (M2-12) | `logs/94-…` to `logs/115-…`; `harness-final-01` to `-05` |

**Coverage of the M2 work.**
- **Persistent owner harness (fixture-pass), session `M2-REPLICAS`.** Four cases drive the production modules on
  real SQLite files:
  - M2-REPLICA: L03, L05, L06, L15, L18 and the L33 page limit;
  - M2-MERGE: L07, L10 with no read or search of the deleted text, L11 and L35;
  - M2-INSTALL: L12, with the cursor rules of SYNC-05;
  - M2-STATEMENTS: receipts, dependency waits and batches verified by `CoreStatementVerification`, trust
    freshness, and the statement floor (R2-DEC-09).

  M2-STATEMENTS delivers the owner-harness case that §6 assigned to M2 (Core statements and freshness in the replica
  engine).
- **The agent's temporary suites only** (M2-09). These are implementation checks, not owner-harness evidence:
  - the §3.4 reducer rules, resolution and the causal part of F-06 (merge suites);
  - writer holes, gap requests and their backoff;
  - held deletes, revocation and the release of holds;
  - process kills during saves, snapshot staging and publication, and around holds;
  - storage reserve, WAL growth and the cost of residual work;
  - epoch lineage after a recovery (R2-DEC-10);
  - bounded nearby offers (L32);
  - convergence of three members over random schedules with skewed clocks (12 seeds);
  - deletion canaries (S-19 suppression).

**Failure classification (plan §10).**
- No regression was found in the R1 suite, the builds or lint.
- One defect was found after the first M2 commits and fixed in `4cc6a632`, with its check added to M2-MERGE in
  `fea29d69`. The S-19 canary check showed that the view of a tombstoned item, which `entity(_:)` returns, still held
  the deleted text (M2-10, M2-12).
- This run found one more defect, in a temporary test rather than the product. The store suite runs its tests in
  parallel. Under that load, the debug helper killed 15 ms after launch had not yet reported its writer, and the
  test required that line (`logs/159-…`, M2-09). No product code was involved or changed. The corrected copy
  accepts that outcome only with nothing committed or visible, and a 0 ms kill now covers it in every run
  (`logs/170-…`).
- These defects in the agent's own M2 work were found and fixed before their commits. Each is recorded with its
  evidence:
  - **Epoch lineage.** The first rule counted every previously installed epoch as an ancestor, which would have
    hidden a superseded epoch's decisions after a lossy restore. Lineage now comes from the verified recovery head
    (R2-DEC-10).
  - **A test that could not fail.** The first recovery test passed with the lineage rule removed, because the replica
    held no earlier-epoch work of its own (`logs/40-…`, `logs/41-…`, `logs/45-…` to `logs/49-…`). Its replacement
    fails under the same mutation.
  - **A fixture defect.** The temporary simulated Core listed recovery ancestors newest first; the contract orders
    them oldest first. The fixture was corrected; the production code was not involved.
  - **The R2-DEC-09 engine obligation** was not yet implemented when the engine first passed its suites. The
    statement floor implements it.
  - **A wrong expectation in a temporary kill test.** In release, a kill 15 ms after launch came before any commit,
    so no predecessor was named, as the writer rule requires (`logs/62-store-release-test.log`). The expectation
    was corrected (`logs/64-store-release-test.log`); the rule's deterministic test is in the engine suites.
  - **Harness construction errors.** All were fixed before the first harness commit:
    - the first build of the new cases failed (`logs/72-build-harness.log`);
    - the catalogue refused the cases' first session name (`logs/74-harness-m2.log`);
    - two cases were built wrongly: an operation that depended on itself, and a "skipping" batch that in fact
      started before the cursor (`logs/76-harness-m2.log`). After the fixes the four cases passed
      (`logs/78-harness-m2.log`);
    - the suite rename left lint findings, which formatting fixed (`logs/79-lint-all.log`, `logs/80-lint-all.log`).
  - **Evidence wording.** Before their commits, claims in R2-DEC-10 and in the requirements matrix were narrowed to
    the case or suite that shows each one.
- **Agent-side incidents.**
  - The new deletion package first failed to resolve because it had no lockfile (`logs/120-…`). The repository's
    `Package.resolved` was copied into it unchanged (`logs/122-…`).
  - Its first runs failed on two test-code errors, both fixed before any result was used: a type error
    (`logs/122-…`), and a test operation that named one dependency twice (`logs/124-…`).
- Earlier harness runs are kept with their state:
  - `harness-02/` and `harness-03/` (development);
  - `harness-regression-01/` (28 PASS on the uncommitted M2 work, `logs/85-harness-all.log`);
  - `harness-final-01/` to `-05/` (M2-15);
  - `harness-m2f-01/`, `harness-m2f-mutation-01/` and `harness-mutation-01/` (M2-10).
