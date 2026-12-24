<!-- Resumable R2 implementation checkpoint (plan §1, O-7). Updated at every milestone and before pauses. -->
# Lisa R2 — Implementation Checkpoint

Last updated: 2026-12-24, at the end of M0.

## Position

- **Branch:** `feature/distributive`. The upstream is `origin/feature/distributive`. Nothing has been pushed in R2, and pushing is not authorized.
- **Baseline:** R1 at `21c547ef5be0b79c22fb3fd54d39651617ac88c9`.
  - Tree fingerprint: `b69f3f1b8b72f2d70dfcba74fd14494969997f792c7972e77c62d4cb3f716929`, 873 files.
  - `Package.resolved`: `9608e8e024c6cbe0ea3fc269c5d80dcba8235c585f852de0e0c046a1dab37494`.
- **Stage:** M0 (freeze and measure the baseline) is complete. M1 (shared contracts and verification tooling) is next.
- **Authority:** the owner's instruction of 24 December 2026. It authorizes implementation of plan replacement revision 3 from M0 through M9, with local commits of one file each (`docs/DECISIONS.md` R2-DEC-01).

## Completed

| Stage | Completed IDs | Commits |
|---|---|---|
| M0 | M0-01–M0-13 (`docs/VERIFICATION-SCENARIOS.md` §2); GOV-01 and ADD1-01/11 met. M0 portions of SCOPE-03, MIG-01, ADD1-08 and ADD1-10 met. ADD1-07 recorded | `251e767f` scenario register, `cdcd0583` requirements matrix, `90302174` decisions, and the commit adding this file |

## Files

- **Tracked files changed in R2:**
  - `docs/VERIFICATION-SCENARIOS.md` (new);
  - `docs/REQUIREMENTS-MATRIX.md`;
  - `docs/DECISIONS.md`;
  - `R2-CHECKPOINT.md` (new).
- **Source:** no source, test, manifest, lockfile or app file has changed. There is no uncommitted tracked work.
- **Temporary work:** `.tmp/r2/20261224-m0/` (ignored by Git; it is kept and never deleted):
  - `inventory/` holds the baseline record, the module, test and schema inventory, and the frozen product digests;
  - `logs/` holds the build, test and lint logs;
  - `freeze/source/` is the frozen R1 copy with its debug and release products;
  - `drivers/` is the temporary R1 CLI, typed-client and queue driver package;
  - `synthetic/` holds the generator, the datasets `a1`, `a2`, `a3` and `d1`, and `SYNTHETIC-INPUTS-DIGESTS.txt`;
  - `e12/` holds the archive for the owner's Mac build;
  - `probes/` holds the E-5 probes and `E5-RECONCILIATION.md`;
  - `docs-gen/` holds the matrix generator.

## Last buildable and tested revision

- **`21c547ef`:**
  - built from the frozen copy in debug and release, with 0 warnings;
  - 376 tests in 66 suites passed in both configurations;
  - `swift format lint --strict` reported 0 findings.
- **`HEAD`:** it differs from `21c547ef` only in documentation, so its build state is the same.

## Commands

- **Debug build:** `swift build --force-resolved-versions --build-tests -j 6`.
- **Release build:** `swift build -c release --force-resolved-versions --build-tests -j 10`.
- **Suite:** `.build/debug/LisaTests-test-runner --testing-library swift-testing`. Use `.build/release/…` for release.
- **Lint:** `swift format lint --strict --configuration .swift-format -r Sources Apps Tests`.
- **Fingerprint:** `docs/VERIFICATION-SCENARIOS.md` §1.
- **Synthetic R1 data:** `.tmp/r2/20261224-m0/synthetic/make-dataset.sh <new-instance> [port]`. Set `VARIANT=deliveries` for the delivery variant. The script refuses existing instance names.
- **Toolchain:** Swift 6.4.2 at `/opt/swift/swift-6.4.2-RELEASE-debian13`. Use `bash -l -c` if `swift` is not on `PATH`.

## Results and evidence

`docs/VERIFICATION-SCENARIOS.md` §2 lists every M0 result with its evidence path. `docs/REQUIREMENTS-MATRIX.md` gives the status of every R2 requirement and acceptance case.

## Pending external checks

All of these are reserved for the owner, and none has been run.

- **E-12.** Build R1 on the owner's Mac from the archive at `21c547ef` (`docs/VERIFICATION-SCENARIOS.md` §3, the X3 result). The X7 result follows later.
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

## Blockers

- **P-08.** Owner approval of `swift-certificates` 1.21.1 is needed before work that depends on certificates (M3 production issuance). The proposal goes to the owner during M1.
- **O-3.** Before any Docker daemon use (the M2 ENOSPC check, M3, M4, M7 and M9), check the earlier rootless grant against the actual context.

Neither blocks the start of M1.

## In-flight operations

No build, server or driver process is running.

The owner-authorized continuation watchdog runs outside the repository and supervises this session. It is not a development process.

## Next concrete step

Start M1:
- canonical JSON and the base64url codecs, then signing inputs and the remaining §3 contracts, in `LisaSyncProtocol`, `LisaTrust`, `LisaCrypto` and `LisaPorts`;
- frozen byte vectors;
- the separate `Harness/` targets;
- `docs/SYNC-PROTOCOL.md`, `docs/SECURITY.md`, `docs/ARCHITECTURE.md` and `docs/CONFLICTS.md`;
- the P-08 proposal to the owner, without adding the pin.

Before resuming, check:
- the watchdog status;
- `git status`;
- `.tmp/r2/`.
