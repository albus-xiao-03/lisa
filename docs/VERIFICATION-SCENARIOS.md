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
| S-04/05 enrollment preflight, retry and cancellation | M1/M3, X2, X4 | Agent, then owner | — | — |
| S-06–08 concurrent snapshots, cursor races, zone changes, 3 MiB note | M2/M3/M5 | Agent | — | — |
| S-09/10 and N-A restore with witnesses, fencing and re-anchoring | M3/M4, M8, X7 | Agent, rootless environment, owner | — | — |
| S-11/12 claims at backup cut and handoff interruptions (KF-1/KF-2 observations) | M3/M8 | Agent | — | — |
| S-13 and N-B frozen startup, encrypted exports and rollback guards | M5/M9, X7 | Agent, owner | — | — |
| S-14/15 destination suite and actual publication | M7/X5, M4 | Agent, owner, operator | — | — |
| S-16/17 limits and real disk full | M1–M3/M6 | Agent, rootless environment (E-4) | — | — |
| S-18/19 duplicate intent and deletion canaries | M2/M3/M5/M7–M9 | Agent | — | — |
| S-20 heartbeat, lock, volume and signal | M3/M4 | Agent, rootless environment | — | — |
| S-21–24 controlled request counts and owner-harness checks | M1 onward | Agent, owner | — | — |
| F-01, F-01a provisional deletion and final non-application | M2/M3, M5/M6/M8/M9 | Agent, owner (X) | — | — |
| F-02 separate consent and pending enrollment | M3/M5/M6 | Agent, owner (X2–X4) | — | — |
| F-03 unwitnessed restores | M3/M4, M8, X7 | Agent, rootless environment, owner | — | — |
| F-04a/F-04b R1 rollback replay and schedule regeneration | M9, X7 | Agent with M0 inputs, owner | — | — |
| F-05 trust-only refresh and peer repair | M6 | Agent, owner (X4) | — | — |
| F-06 concurrent planning intent | M2/M3/M5/M6, M8/M9 | Agent, owner (X3/X4) | — | — |
| L36/DEL-02 three-client partition demonstration | M6/M9 | Agent | — | — |
| LIMIT-03 performance evidence | M2/M5/M6/M9, X4/X7 | Agent, owner | — | — |
