<!-- Resumable R2 implementation checkpoint (plan §1, O-7). Updated at every milestone and before pauses. -->
# Lisa R2 — Implementation Checkpoint

Last updated: 2026-12-24, at the end of M1.

## Position

- **Branch:** `feature/distributive`. The upstream is `origin/feature/distributive`. Nothing has been pushed in R2, and pushing is not authorized.
- **Baseline:** R1 at `21c547ef5be0b79c22fb3fd54d39651617ac88c9`.
  - Tree fingerprint: `b69f3f1b8b72f2d70dfcba74fd14494969997f792c7972e77c62d4cb3f716929`, 873 files.
  - `Package.resolved`: `9608e8e024c6cbe0ea3fc269c5d80dcba8235c585f852de0e0c046a1dab37494`, unchanged through M1.
- **Last code commit:** `a023754c9a7171c40c98991c10bb476f164d2ee8`.
  - Tree fingerprint `22eb87841bd553c8c3c357e05da4f2facecaa8391137410d348a9f27e8b2824f`, 928 files.
  - The commits after it change records only.
- **Stage:** M0 and M1 are complete. M2 (durable, convergent replicas) is next.
- **Authority:** the owner's instruction of 24 December 2026. It authorizes implementation of plan replacement revision 3 from M0 through M9, with local commits of one file each (`docs/DECISIONS.md` R2-DEC-01).

## Completed

| Stage | Completed IDs | Commits |
|---|---|---|
| M0 | M0-01–M0-13 (`docs/VERIFICATION-SCENARIOS.md` §2). GOV-01 and ADD1-01/11 met. M0 portions of SCOPE-03, MIG-01, ADD1-08 and ADD1-10 met. ADD1-07 recorded | `251e767f` scenario register, `cdcd0583` requirements matrix, `90302174` decisions, `d78f4853` this file |
| M1 | M1-01–M1-14 and M1-16 (register §6). Not completed: M1-15 (`cleanup --confirm`) is BLOCKED_PERMISSION, and M1-17 (E-2) is NOT_RUN_ENVIRONMENT. Details below | See below |

**M1 results.**
- **PASS (fixture-pass, agent, Linux):** the M1 portions of SYNC-01, API-01, API-03 and LIMIT-01, and of R2-L05, R2-L16 and R2-L32.
- **PASS (harness-ready):** S-24.
- **On the M1 tree (Linux):** R2-L01 and R2-L02.
- **Met for M1:** SCOPE-04, ADD1-07, DEV-04 and ADD1-10, with P-08 pending.
- **Contract vectors PASS:** for S-04/05, S-09/10, S-16, and for the trust, sync and nearby requirements, whose later stages stay open (`docs/REQUIREMENTS-MATRIX.md`).

**M1 commits.**
- **Implementation and docs:** 57 commits, `182e1588`–`de49db3c`. The list is in `.tmp/r2/20261224-m1/logs/102-m1-commits.log`.
- **Tag corrections:** `71b684cc`, `86b0213c`, `0a5d5a34`, `c573ec3d` and `a023754c`.
- **Records:**
  - `a46763e8` and `fee12968`, the scenario register;
  - `3d972271`, the matrix;
  - the commit adding this version of this file.

## Files

- **Tracked files changed in M1:**
  - `Sources/LisaCrypto`: `DomainSeparation`, `P256Keys`, `P256Signatures` and `P256Agreement` (new);
  - `Sources/LisaSyncProtocol` (new, 23 files) and `Sources/LisaTrust` (new, 7 files);
  - `Harness/` (new): 13 sources, `README.md`, and in `Fixtures/vectors/` the generator, the vectors and their manifest;
  - `Package.swift`: new targets and products only, no dependency change;
  - `docs/SYNC-PROTOCOL.md` and `docs/CONFLICTS.md` (new);
  - `docs/ARCHITECTURE.md` and `docs/SECURITY.md`;
  - `docs/DECISIONS.md` (R2-DEC-07–09);
  - `docs/VERIFICATION-SCENARIOS.md` (§§5–7) and `docs/REQUIREMENTS-MATRIX.md`;
  - this file.
- **Unchanged:**
  - the R1 suite in `Tests/LisaTests/`;
  - `Package.resolved`;
  - `LisaPorts`, whose R2 ports arrive with their first users at M2 and M3 (R2-DEC-07).
- **Uncommitted work:** none.
- **Temporary work:** both directories below are ignored by Git and never deleted.
  - `.tmp/r2/20261224-m0/` is as described at M0.
  - `.tmp/r2/20261224-m1/` holds:
    - `logs/` 01–175;
    - the patch and commit scripts, and `regression-01.sh`–`regression-07-clean.sh`;
    - `contract-tests*/`, the temporary Swift tests, and `crosscheck/`, the Python and OpenSSL reverse check;
    - `mutation-01/`, the pre-fix copy;
    - `harness-state-*/`, `harness-vectors-work-*/` (synthetic keys only), `clean-build-*/` and `clean-full-*/`;
    - `fixtures-tampered-01/`, `format-check-01/` and `stray-pycache-01/`.

## Last buildable and tested revision

- **`a023754c`:**
  - It builds from an empty build directory in debug and release with 0 warnings.
  - 376 tests in 66 suites passed in both configurations.
  - The harness gave 24 PASS in each of five runs.
  - Lint reported 0 findings.
  - Preflight created nothing.

  All of these are in `docs/VERIFICATION-SCENARIOS.md` §6.
- **`HEAD`:** it differs from `a023754c` only in documentation.

## Commands

- **Debug build:** `swift build --force-resolved-versions --build-tests -j 6`.
- **Release build:** `swift build -c release --force-resolved-versions --build-tests -j 10`.
- **Suite:** `.build/debug/LisaTests-test-runner --testing-library swift-testing`. Use `.build/release/…` for release.
- **Lint:** `swift format lint --strict --configuration .swift-format -r Sources Apps Tests Harness`.
- **Harness:** `.build/debug/lisa-verify run --state <new directory> --executor agent --revision <commit>`, then `report --state <same directory> --run <run-id>`.
  - Always pass a new `--state` directory under `.tmp/r2/<run-id>/`. The default, `~/.lisa-verify`, is outside the repository.
  - Never run `cleanup --confirm` on a temporary directory.
- **Vectors:** `python3 -I -B Harness/Fixtures/vectors/generate.py --work <new directory> --out Harness/Fixtures/vectors/m1-contract-vectors.json --replace`.
  - Use it only when the contract changes. It also rewrites `MANIFEST.sha256`.
  - Commit the vectors and the manifest as separate commits, then rerun the harness.
  - Do not run `python3 -m py_compile` inside the repository: it writes `__pycache__` despite `-B`.
- **Fingerprint:** `docs/VERIFICATION-SCENARIOS.md` §1.
- **Synthetic R1 data:** `.tmp/r2/20261224-m0/synthetic/make-dataset.sh <new-instance> [port]`. Set `VARIANT=deliveries` for the delivery variant. The script refuses existing instance names.
- **Toolchain:** Swift 6.4.2 at `/opt/swift/swift-6.4.2-RELEASE-debian13`. Use `bash -l -c` if `swift` is not on `PATH`.

## Results and evidence

- `docs/VERIFICATION-SCENARIOS.md` lists every result with its evidence path: §2 for M0 and §6 for M1. §7 has the owner's E-2 steps.
- `docs/REQUIREMENTS-MATRIX.md` gives the status of every R2 requirement and acceptance case.

## Pending external checks

All of these are reserved for the owner, and none has been run.

- **E-2.** Build the M1 modules for macOS, iOS and iPadOS on the owner's Mac, and run the harness there (`docs/VERIFICATION-SCENARIOS.md` §7). It is due through X3.
- **E-12.** Build R1 on the owner's Mac from the archive at `21c547ef` (register §3, the X3 result). The X7 result follows later.
- **Harness cleanup.** The owner may run `lisa-verify cleanup --confirm` on their own state directory (M1-15).
- **A cases.** All R2-A cases need Apple platforms and devices.
- **D cases.** The real host portions of R2-D cases need the owner's VPN and Docker host.
- **Owner-only work.** Live providers, credentials, APNs, signing, devices and deployment.
- **Placeholders.** The owner replaces `TEAMID0000` and `org.example.lisa.*`.

## Permission scopes

- **Authorized:**
  - R2 implementation from M0 through M9, in this sandbox, with synthetic data and controlled substitutes;
  - local `git add` and `git commit`, one file per commit, under the existing Git identity;
  - the continuation watchdog, armed and supervising this session.
- **Not authorized:**
  - push, branch, switch, fetch or pull, history rewriting, and any Git configuration change;
  - installs, `sudo`, and changes to the environment;
  - dependency changes;
  - deployment, publishing, owner accounts, live providers and Apple-platform work;
  - development beyond R2.

## Conflicts

The plan's status line ("No authorization to execute") is superseded by the owner's instruction of 24 December 2026, as recorded in R2-DEC-01. The plan file is unchanged.

No other conflicts are open.

## Owner decisions and blockers

- **P-08 (owner decision pending).** The decision is to approve, defer or decline the exact change R2-DEC-08 describes:
  - add `swift-certificates` 1.21.1 at `84f03faf…`, exact;
  - add its `X509` product, for a focused `LisaCertificates` target;
  - add one new pin to `Package.resolved`, with no other pin changed.

  It is needed before M3 production issuance. It does not block M2.
- **O-3.** Before any Docker daemon use, check the earlier rootless grant against the actual context. That use includes the M2 real-ENOSPC check (E-4), M3, M4, M7 and M9.

## Obligations carried forward

- **M2 and M3 engine (R2-DEC-09).** A receipt or proof for an operation must have a position after the one the replica had verified when it submitted the operation.
- **M3 Core (R2-DEC-09).**
  - After a rotation, re-issue the current recovery head under the new key.
  - Serve the head with every roster.
- **M3 and M9 restore (R2-DEC-09).** A new epoch starts at or after the current key's `from`, never during an announced rotation.
- **Owner-harness cases due** (register §6, coverage):
  - M2: Core statements and freshness;
  - M3: enrollment preflight and pins;
  - M6: nearby admission.
- **WORK-01.** The planning operations are defined in the catalogue. F-06 and L19 verify them from M2.

## In-flight operations

No build, server or driver process is running.

The owner-authorized continuation watchdog runs outside the repository and supervises this session. It is not a development process.

## Next concrete step

Start M2 (plan §9):
- Build `LisaMerge`, `LisaReplicaStore` and `LisaSyncEngine` on `LisaSQLite`, with the scoped ports they need (R2-DEC-07).
- Implement:
  - local save, causal indexes and durable custody;
  - candidate artifacts, dependency queues, search and snapshot publication;
  - reversible delete holds and causal planning candidates.
- Exercise these at the component level: L03, L05–L12, L15–L18 and L32/33/35.
- Check O-3 before the real-ENOSPC check (E-4).
- Write a new run directory, `.tmp/r2/<date>-m2/`.

Before resuming, check:
- the watchdog status;
- `git status`;
- `.tmp/r2/`.
