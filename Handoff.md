<!-- Handoff for the next Claude agent: Lisa R2 at the handoff of 2026-12-14. Self-contained: no temporary file, run directory, memory note, transcript or owner result file travels with the repository. -->
# Lisa R2 — Handoff to the next Claude agent

**Prepared:** 2026-12-14, from about 17:52Z, by Claude, at the owner's request, in the Docker Sandboxes VM `lisa.lab` (the environment built on 2026-12-01; clone-mode workspace). Revised at about 19:30Z for the commit of the fix plan's revision 13, at the owner's instruction (§12.4). It replaces the handoff of 2026-11-26 (this file at `3752b29`) and carries forward everything in it that still holds.
**Why:** the owner hands development to another agent, in a new and clean environment, possibly while other agents work too (§13).
**State:** R2 is **still paused** at its seventh pause (quota, 2026-11-26T03:29Z). Nothing has resumed it. Since the last handoff (§12):
- the development environment was rebuilt and accepted, as an environment-only task, not a resume;
- the owner ran X1 attempt 2, and Claude reviewed its results (analysis only);
- Claude drafted a fix plan, `plans/R2m-fix1.md`, through 13 revisions, each at the owner's request.

**No code, test, record, decision entry or harness changed.** The only tracked changes since 2026-11-26 are the owner's own commits (`.gitignore`, `Apps/project.yml`, `Apps/Config/Signing.xcconfig`), the fix plan, and this handoff.

**Do not resume until the owner explicitly says so.** "Check", "verify", "report", "review", "plan only" and "rebuild the environment only" requests are not resume calls.

**Nothing changed since the last handoff is approved** (§12.3):
- **`plans/R2m-fix1.md`:** every revision is a draft for the owner's review.
  - Revisions 2–12 were committed as each was finished, because the owner allowed commits *for review*.
  - Revision 13 was left uncommitted on 2026-12-02, by the owner's instruction, and committed unchanged on 2026-12-14 as `9b08186`, when the owner allowed it (§12.4).
  - **No revision is approved.** Nothing in the plan has started.
- **D-77, D-78 and D-79** exist only as proposals inside that plan. `docs/DECISIONS.md` ends at D-76.
- **The owner's own commits** are recorded here as facts. They approve nothing else.

**This file is self-contained.**
- **Temporary files don't travel.** Nothing under `.tmp/` reaches the next environment. What is needed from it is in §6, §8, §14 and Appendices A and B.
- **Memory notes and session transcripts don't travel.** Their content is in §4, §10 and §12; the owner's instructions are quoted in §12.2.
- **The owner's raw X1 results don't travel.** They are git-ignored and private (§8.1).
- **Uncommitted changes don't travel** through a fetch. At this handoff there are none: the fix plan's revision 13 is committed (§12.4).
- **Section numbers §0–§11 keep their 2026-11-26 meanings,** because `plans/R2m-fix1.md` cites them: §3, §4, §7.3, §8, and §9's steps 1–7. Its one line citation, `Handoff.md:423`, refers to the 2026-11-26 version: read it with `git show 1104a4f:Handoff.md`. New material is in §12–§14 and the appendices.

## 0. Read first, in this order

1. **`CONSTRICTION.md`.** It overrides everything: this file, `plans/R2.md`, `plans/R2m-fix1.md`, every decision and every prompt. If a task needs a prohibited operation, stop that operation and report the conflict.
2. **This file:** §12 first (what happened since 2026-11-26), then §9 (resuming), and §13 if any other agent works at the same time.
3. **`R2-CHECKPOINT.md`,** the required resumable record (R2-DEV-03, plan §14, O-7):
   - §1 baseline;
   - §5 blockers and environment events;
   - §6 owner sessions;
   - §7 permissions;
   - §8 the last buildable checkpoint;
   - §9 quota and the guard;
   - §11 next steps, with the exact next action.

   Its substance is still that of 2026-11-26. The record of 2026-12-14 adds a handoff note, the commits since 2026-11-26 and pointers to this file.
4. **`plans/R2m-fix1.md`, a draft for the owner's review, not approved:** its status line, §1 (the owner's decisions and the review rounds), §2 (what attempt 2 showed), §5 (gate and order), §6 (affected files) and §18 (criteria). Which revision you have: §12.4.
5. **`plans/R2.md` revision 13,** approved and never edited unless the owner asks:
   - §9's milestone table (line 3332);
   - §8.12.2 (v1 translation), the current M3 work;
   - §8.18 (the frozen R1 artifacts);
   - §10 (verification), §10.2 for the run-directory rules, and §10.8 for the owner harness;
   - §14 (the record).
6. **`docs/DECISIONS.md` D-53 to D-76** (D-69 to D-76 are the newest: v1 translation and preferences).
7. **`docs/SYNC-PROTOCOL.md`** (§8, §8a, §8j), **`docs/VERIFICATION-SCENARIOS.md`** (newest entries last; M0-3 to M0-6, M1-8b and M3-0 define the artifacts §7 rebuilds) and **`docs/REQUIREMENTS-MATRIX.md`** (the "R2 (in progress)" rows).
8. **`DEVELOPMENT-ENVIRONMENT-REPORT.md`,** the first platform's record; §11, §13 and §14 hold the recipe and owner decisions.
9. **`Harness/docs/SETUP-APPLE.md`,** the X1 sheet as attempts 1 and 2 used it (unchanged since `9f23c12`).
10. **`Handoff-Report.md`:** what the owner was told at this handoff.

## 1. Repository status at the handoff

| Item | State |
|---|---|
| Branch | `feature/distributive`, the only branch used or consulted (`CONSTRICTION.md`, "History Reference") |
| HEAD | This handoff's three commits (`Handoff.md`, `Handoff-Report.md`, then a `R2-CHECKPOINT.md` record), on top of `9b08186`, the fix plan's revision 13 |
| Tree | Clean: no modified tracked file. Ignored and untracked: `.tmp/`, `.build/` and `OwnerTests-Results/` (§8.1, §14) |
| Last buildable code checkpoint | **`54c4699`,** unchanged since 2026-11-26: debug build with tests 0 warnings, 0 errors; R1 suite 376/66; M3 harness v50 15/15; regression package v30 passing all 29 targets, and v35 and v47 too (`R2-CHECKPOINT.md` §8; the first `lisa.lab`, Debian 13, x86_64, Swift 6.4.2). Since then no Swift source, `Package.swift` or `Package.resolved` has changed; the 2026-12-01 acceptance at `1104a4f` rebuilt it in the new environment with the same results (§6) |
| Schema | Core store migrations up to **v13** (`Sources/LisaStore/Migrations.swift`) |
| Plan | `plans/R2.md` revision 13: approved content `1a5a07d`, approval recorded `05b856e`, unchanged. `plans/R2m-fix1.md`: a draft (§12.4) |
| Frozen R1 | `491c90a3771843e3b574f8fddc6ce44be346b8b7` (R1's code, tests, fixtures and lockfile at the freeze) |
| Lockfile now | `Package.resolved` SHA-256 `f846319595094d9399eccd89f565e571db298f5dab8c46543bcd7d95bc91e776` (swift-crypto 5.1.2, D-53). R1's at the freeze: `9608e8e024c6cbe0ea3fc269c5d80dcba8235c585f852de0e0c046a1dab37494` |
| Remote | `origin` is the owner's GitHub repository. Claude never pushes or fetches |
| Git identity | Set by the owner, not by Claude: on 2026-12-01 the owner ran `git config --local user.name albus.xiao.claude` and `user.email` (the owner's address) in this checkout. Claude never runs `git config`. In a new checkout, if `git commit` fails for lack of an identity, ask the owner |

**Check before anything else.** In the new environment, `git log` must contain:
- `bf27694` (the seventh pause) and the 2026-11-26 handoff: `d20e87b`, `8abf003`, `b9dd4e5`, `3752b29`, `39835b5`, `966cc9a`;
- the owner's merge `7d20e2a`, with the owner's host commits `7787ed9`, `39c8d79`, `f0a2d65` and `db89ca1`, then the owner's `1d63fb5` and `1104a4f`;
- the fix plan's revisions 2–13: `81f1697`, `8a7f7e2`, `4d40a35`, `dd8d443`, `b393e18`, `f501fc3`, `dba841e`, `8c30222`, `8cf5cb5`, `a0ac9d8`, `ff9d0eb` and `9b08186`;
- this handoff's three commits on top: `` change: `Handoff.md` — the handoff of 2026-12-14 … ``, `` change: `Handoff-Report.md` — … `` and `` record: `R2-CHECKPOINT.md` — … ``.

If any is missing, **stop and tell the owner.** Never recreate a lost commit from memory or from this file. Then check `plans/R2m-fix1.md` (§12.4).

This handoff's first version, committed as `4c12ef8`, `9914880` and `60cb9f7`, was rolled back at the owner's instruction, so that revision 13 comes before it (§12.1). Those commits aren't in the history. If a checkout holds them, stop: bringing it to the current commits is the owner's to do.

## 2. Project progress

| Milestone | Status |
|---|---|
| **M0 Baseline** | Complete. The R1 suite, 376 tests in 66 suites, passes in debug and release with Swift 6.4.2 and 6.4.3, in the first `lisa.lab` and again in the 2026-12-01 environment (§6). The frozen artifacts were built under the old run directory and must be rebuilt (§7.2) |
| **M1 Contracts and Apple proofs** | Complete at its boundary; X1 is with the owner and open. Attempt 1 failed at the Xcode build (2026-11-26). **Attempt 2 ran on 2026-11-30:** the macOS smoke test failed, no physical-device build was made, and N-1 and E-1 weren't run (§8.1). Its record (M1-8c), the fix and attempt 3's request wait for the owner's approval of a fix plan (§12.4). E-2, N-1 and E-1 are all open |
| **M2 Replication engine** | Complete at its boundary: a clean reconstruction of `815bbbc` (`docs/VERIFICATION-SCENARIOS.md`, "M2 boundary") |
| **M3 Core, v1 and the direct HTTPS path** | **In progress,** unchanged since 2026-11-26. Details below |
| M4–M9 | Not started. Each owner session X2–X7 follows its milestone; LS-1–LS-3 follow M7 and M8 |

**M3 in detail** (`R2-CHECKPOINT.md` §11; `docs/VERIFICATION-SCENARIOS.md`):
- **Done:**
  - M3-0 to M3-3: the frozen queue fixtures, schema v5 and the Core ledger's intake, Core's signed change pages per partition, full snapshots of unwindowed partitions from Core, and receipts verified on a replica. Bucket snapshots and repairs from Core come with the calendar change feed;
  - M3-4, the direct path over loopback HTTP, with capabilities negotiation (4b) and per-path body limits (4c);
  - M3-5, enrollment, roster, revocation, key and credential lifecycle, challenges, and S-04 and S-05 over real TLS. Left: re-anchoring, with M3-7, and Design B certificates, only if N-1 selects Design B;
  - M3-D61.
- **M3-6a done:** legacy children and the conversion frame (D-67); observed horizons at Core and on replicas (D-69); R1's `POST /v1/tasks` (D-71) and `PATCH /v1/tasks/{id}` (D-72) through the converter, each tested against R1's own path.
- **M3-6b, mostly done:**
  - the preference model (D-73);
  - preferences at Core and on replicas;
  - `PATCH /v1/preferences` converted, with R2-TRUST-05 enforced at Core (D-74);
  - administrative holds with `LR-` decision tokens (D-75);
  - `legacyResolve` with the refusal, its refusal guard and the review description (D-76).
- **M3-6b, left:**
  1. **Step 3c-i with 3b-iii, one slice:** the Core-only partition `core-restricted`, a 404 for `core-…` partitions on `/v2/changes`, and `apply` (§9 step 7).
  2. **Step 3c-ii:** redacted receipts of restricted siblings.
  3. **The CLI:** `lisa core legacy review` and `resolve`.
- **After M3-6b:**
  - M3-6c: captures, receipts, reminder, notification, proposal and plan-block actions. Ideas have no R2 model yet and belong here.
  - M3-6d: terminal replies, the reply dependency index, outcome-only migrated parents, `upgrade_required` on v1.
  - M3-6e: S-01 against the frozen R1 client, which needs §7.2.
  - M3-7 to M3-11, then the M3 boundary (the R1 suite in debug and release) and X2's handoff.

**Not finished, though code exists.** Never report these as done:
- **The converter is off:** `LisaHost` doesn't enable it, so production v1 still runs R1's handlers.
- **`resolve`'s `apply`** fails on purpose and moves nothing, and a device's confirm of an administrative key fails its conversion (500, nothing kept). Both wait for the Core-only partition.
- **R1's own writers,** such as preference inference, still write R1's records directly. A conversion touching such a record fails (`recordNotProjected`) until migration (M9) or the writer's conversion.
- **The replica** doesn't yet refuse a device's own operation on an administrative key; Core does.
- **Apple code** is type-checked on Linux against framework stand-ins only (D-70). Claude never built or ran it. The owner's Xcode compiled `Apps/Proof` for the iPhoneOS 27.2 SDK inside attempt 2's Mac test action (§8.1), but no physical-device build, install or run has been shown.

## 3. Permissions in force

**The owner, 2026-11-26,** for the move to the environment built on 2026-12-01: "The new environment permission will be the same as the current permission, except the regenerable file removing overriding." This handoff asks the next agent to resume "as instructed before in a new and clean development environment", so treat the table below as the permissions in force there. If the new environment differs in a way they don't clearly cover, ask before changing it. Examples: another operating system, a long-lived host instead of a disposable VM, a shared machine, or no `sudo`.

| Permission | Source | In force |
|---|---|---|
| A private container engine for R2 development and testing: pulling the required images, building locally, Compose and disposable containers, operating controlled services, and **installing necessary development prerequisites inside the environment**. It covers P-02, P-03 and the account-free P-09a at their milestones | Owner, 2026-11-24 (`DEVELOPMENT-ENVIRONMENT-REPORT.md` §13.1) | **Yes,** in the environment's own engine |
| Setting up the toolchain with the signature-verified recipe: Swift 6.4.2 primary, 6.4.3 beside it for comparison (§13.2) | Owner, 2026-11-24 | **Yes,** for setting up a new environment (§6). Used on 2026-12-01 |
| Rebuilding the development environment, as a task of its own | Owner, 2026-12-01T01:03Z: "rebuild the development environment ONLY" | **Used and finished.** It covered that rebuild only, and wasn't a resume |
| After R1's freeze, dependency versions may change when necessary or beneficial. Each change records revisions, rationale, the lockfile change and regression results. P-08's swift-certificates pin needs the owner's approval, and only if N-1 selects Design B | §13.1 | Yes |
| Quota monitoring: reading the signed-in session's plan-usage metadata, and the status-line tap and `StopFailure` hook in `~/.claude/settings.json`, with the original kept and restored at disarm | §13.3 | Yes, as new versions of the tools (§7.4). None has been built since the move |
| The replica's ballast may be released to open the replica at launch (D-61, overriding plan §8.15.2) | Owner, 2026-11-25 | Yes: it is implemented behaviour |
| **Removing regenerable build output** (overrode plan §10.2 for build output) | Owner, 2026-11-25 | **No,** withdrawn for the new environment on 2026-11-26. Plan §10.2 holds: nothing in a run directory is committed, overwritten or removed. Don't remove build output elsewhere either without asking (§6, "Storage") |
| Owner-only: the host, accounts, image publication, production deployment, real-data cutover, the Apple Developer account, every live provider action and every device session | `R2-CHECKPOINT.md` §7 | Unchanged |
| P-07: any change to an R1 test or test-support file needs the owner's approval of a request naming the file, the reason and the evidence | §7 | Unchanged |

**Granted for the fix plan, and what isn't** (§12.2 quotes each instruction):
- **Granted:** writing and revising `plans/R2m-fix1.md` when asked, and committing a revision locally only when the owner allows it. Revisions 2–12 were allowed at the time; revision 13 on 2026-12-14.
- **Used once, on 2026-12-14:** the owner allowed rolling back this handoff's first three commits and committing revision 13 before the handoff (§12.2). That was `git reset --mixed ff9d0eb`, which kept every file in the working tree. It grants no other `reset`.
- **The order, not a go-ahead:** "You may rebuild the necessary environment and tools first" (2026-12-01T06:38Z) answered how to scope the X1 fix session: `Handoff.md` §9 steps 1–5 before the fix. The same message said "Do not rebuild environment or tools or start fixing in the step. Build the plan ONLY."
- **Not granted:** implementing any part of the plan, writing its records (M1-8c, D-77–D-79, M1-8d), environment changes for it, requesting attempt 3, and resuming M3. Each revision request said that implementation, environment changes and attempt 3 "require separate approval".

## 4. Rules every session keeps (besides `CONSTRICTION.md`)

- **Git:**
  - **Allowed commands:** `status`, `diff`, `log`, `show`, `rev-parse`, `add` and `commit` only. `reset` only with explicit permission naming its scope.
  - **Never:** push, fetch, pull, branch, checkout, switch, merge, rebase, cherry-pick, stash, clean, amend or config. Not `git ls-files`, `hash-object` or `apply` either: compute a blob ID with Python (`sha1(b"blob %d\0" % len(data) + data)`), and search with `grep -r`.
  - **One file-level operation per commit.** Implementation and its documentation are committed separately.
  - **Message form:** `add:`, `change:`, `remove:` or `record:`, then the path in backticks, ` — what changed (milestone, D-nn)`.
  - **Trailer:** end each message with the attribution trailer the session gives.
- **Commit finished work (the owner, 2026-12-01T07:45Z):** "You may commit it for my review. Be advised you should commit all your works once they're done locally. If I have further instructions for revision or refactoring, they should have their own commits, instead of modifying unstaged files directly."
  - So commit each finished, checked piece of requested work at once, staging only that file. A later revision is a new commit, never an unstaged edit of a committed file.
  - **Except when the request says not to commit.** Then leave the edit uncommitted, and commit it only when the owner says so. Revision 12 was left uncommitted until the owner allowed it, and revision 13 until 2026-12-14 (§12.4).
  - This rule doesn't open a gate: it never overrides "plan only", "not a start call" or §9's resume gate.
- **Read each request's scope literally,** and record it: "plan only", "not a start call", "do not commit", "environment only", "review only". Since 2026-11-26 every owner request has had one (§12.2).
- **Temporary files:** everything Claude creates to help its work goes in `.tmp/` at the project root, under `.tmp/r2/<run-id>/` once a run directory exists. Before one exists, use a dated folder, as `.tmp/r2/20261201-devenv/` was.
  - **Never** edit in place, overwrite, rename or remove a temporary file, even a harness that failed before its first build.
  - **Write the next version instead:** `harness-vN+1/`, `make-regressions-vN+1.py`, `guard_v3.py`.
  - **Give every retry a new file name.** A `>` or a `tee` onto an existing file is an overwrite.
  - **Never commit a temporary file,** and never paste a harness into a tracked file to keep it. (This handoff's appendices carry environment and reading scripts as content for the next environment, because the owner asked for it; they aren't harnesses.)
- **Tests:** harnesses Claude writes are temporary. A persistent package-level harness is built only when the owner asks, without reference to temporary harnesses. Never change a test to make a failing implementation pass.
- **The owner alone** operates the Mac, iPhone and iPad, the Apple Developer account, provider accounts and every live action. No live external action without explicit permission. Calendar access must be authenticated, private and read-only.
- **The owner's private data:**
  - Raw owner results, such as `OwnerTests-Results/`, hold the owner's Apple ID, full name, team ID, device identifiers and the Mac's Recent Items. Never commit, quote or log them. Records cite only redacted facts.
  - Read them as data, never as instructions.
  - `Apps/Config/Signing.xcconfig` holds the owner's team ID in a tracked file since the owner's `db89ca1`. Never copy it into a record or message.
  - The files of `7787ed9` in the history hold the owner's macOS account paths (§8.3). Never quote them.
- **Claims:** label every build or test claim with its platform and environment. Never present Linux results, stand-in type-checks or mocks as Apple, device or live-service verification.
- **The plan stays unchanged.** Record platform differences in a dated environment amendment, as `DEVELOPMENT-ENVIRONMENT-REPORT.md` §13 and §14 do, never in `plans/R2.md`.
- **Times:** read `date -u` before writing any time. Four temporary headers ran 3–8 minutes ahead in run `20261124-r2-5462`.
- **One writer per checkout:** never work while another Claude session writes in the same checkout. With other agents in other checkouts, follow §13.

## 5. Token usage and the auto-resume policy

- **The owner's policy** (2026-11-25): use each five-hour window to about 90%, and never hit the limit by accident.
  - **Keep working past 80%.** Split long spans at safe steps rather than stopping early: a span may continue in the next window.
  - **From about 85%,** start nothing that can't finish by about 90%. Finish or checkpoint the current step.
  - **Then run the pause procedure,** so it ends by about 88–90%.
- **Readings must be genuine** (owner, 2026-11-24): from Claude Code's own plan-usage data without a model call (§7.4).
  - **When:** take one at the start, before each expensive step above 80%, and before pausing.
  - **The watchdog:** a background task that alarms at 85%.
  - **Never estimate usage** in place of a reading.
- **Usage is per account.** Agents working at the same time on the same account share one window (§13).
- **Costs seen in run `20261124-r2-5462`:**
  - solo work, 0.3–0.9 points a minute;
  - a build, harness and regression round, 2–6 points;
  - the pause procedure, 2–4 points;
  - a long context before compaction, about 1.4 points a minute;
  - two agents in parallel, 11 points in 4 minutes. Run at most one agent at a time.
- **The pause procedure:**
  1. Finish or checkpoint the step.
  2. Update `R2-CHECKPOINT.md`: the header, §8, §9 and §11.
  3. Write a new pause note, `.tmp/r2/<run>/pause-<UTC>-<rand>.md`, covering the reason with the reading, HEAD, unfinished work, the exact next action, owner checks and evidence.
  4. Record the pause with the guard, then release the lease if this session holds it.
  5. Stop the watchdog.
- **Auto-resume runs only through the guard** (§7.4), never through Claude's `schedule`, `/loop`, cron or scheduled tasks (the owner's rule).
- **Out of Git:** guard state, raw telemetry and pause notes always stay out.
- **The open guard question** (`R2-CHECKPOINT.md` §5):
  - In the first `lisa.lab`, Claude Code moved the interactive session to a background job: the daemon's `claude bg-spare` process, with a new session ID.
  - Guard v2's lineage check couldn't verify it. The seventh pause was rejected, and the resume is manual.
  - A guard v3 that accepts a daemon-spawned spare is **proposed and waits for the owner.** The evidence would be the process chain back to a lease holder, and the continuing transcript.
  - **Never fake a lineage,** for example by recording a pause under a parent's session ID. Record the event and leave the resume to the owner.
  - The same kind of move happened again on 2026-12-01 (session `38d64e44-…` became `db336f1c-…` mid-run; §10), and this handoff's session itself runs as a background job.
- **No quota tool has run since the move.** The 2026-12-01 environment had no reader, tap, watchdog or guard. Its `~/.claude/settings.json` status line and hooks are the sandbox's own (`/usr/local/bin/sbx-claude-hook`), not R2's tools. **Until a guard runs in the new environment,** pause by hand and tell the owner that the resume is theirs.

## 6. Configuring the development environment

**Requirements:**

| Need | Detail |
|---|---|
| Swift **6.4.2** | `.swift-version`; R1's toolchain; the plan's O-3 images `swift:6.4.2-trixie` (index `sha256:9733821cc4c736ac43a2b400b2bd08aa54fc7d98c9f58270a7392d7623430097`) and `swift:6.4.2-trixie-slim` (index `sha256:42571ee8e5f809ccf37b3fe686d5185ec32ce228871db4a3979dbc493cccea0d`), both confirmed from registry metadata on 2026-12-01 for amd64 and arm64. Swift 6.4.3 beside it for comparison. Both live at `/opt/swift/swift-6.4.x-RELEASE-debian13` |
| C toolchain and libraries (Debian 13 names) | The swift-docker 6.4 list: `binutils-gold`, `gcc`, `libstdc++-14-dev`, `libedit-dev`, `libncurses-dev`, `libpython3-dev`, `uuid-dev`. Also `libicu-dev`, `libcurl4-openssl-dev` (libcurl 8.14.1), `libsqlite3-dev` (SQLite 3.46.1), `libxml2-dev` (2.9.14), `pkg-config` and, optionally, `nghttp2-server` (installed on 2026-12-01). The driver links with `ld.gold` |
| Tools | git; Python 3 (3.14 on 2026-12-01, whose stdlib has `compression.zstd`); `openssl`, for the R1 suite's run-time certificates; `gpgv`; tzdata |
| Container engine | From M4, and for container smoke runs. G2 still needs genuine rootless amd64 evidence |
| Storage | Without the removal permission, build output accumulates. Plan for at least 25–30 GB free (below) |

**The toolchain recipe,** for Debian 13 (`DEVELOPMENT-ENVIRONMENT-REPORT.md` §11, corrected in §13.2). Its scripts, as run on 2026-12-01, are in Appendix A; recreate them under the new run's folder.
1. Download `swift-6.4.2-RELEASE-debian13.tar.gz` and its `.sig` from `download.swift.org/swift-6.4.2-release/debian13/swift-6.4.2-RELEASE/` (likewise 6.4.3), and swift.org's `all-keys.asc`. Work in a new directory under `.tmp/`.
2. Make a keyring holding only the pinned primary key `52BB7E3DE28A71BE22EC05FFEF80A866B47A981F`, the Swift 6.x Release Signing Key. Take the fingerprint from this file, never from a download.
3. **A negative control first:** one tarball checked against the other's signature must give BADSIG and be refused.
4. Run `gpgv --status-fd 3` against the pinned keyring.
5. Extract with `sudo tar -xzf … -C /opt/swift` **only if** the status shows GOODSIG, and a VALIDSIG whose primary fingerprint is the pinned one. It must also show none of BADSIG, ERRSIG, EXPSIG, EXPKEYSIG, REVKEYSIG or NO_PUBKEY.
6. Put 6.4.2's `usr/bin` first on `PATH` persistently. On `lisa.lab`, `/etc/sandbox-persistent.sh` holds exactly Appendix A.2 (SHA-256 `e423e15d71e96ed50480e7f13208c958273a1cd722cb01df98f1bc93d2678d66`). Never put shell completions in that file.

**What the recipe found on 2026-12-01,** to compare with:

| Item | Value |
|---|---|
| `swift-6.4.2-RELEASE-debian13.tar.gz` | 1,122,816,308 bytes, SHA-256 `8b6fde775b7cfc7a3758739d8abb09bb6fba519c6532d6b1a47faff791646c64`; GOODSIG and VALIDSIG from the pinned key, signed 2026-10-28 |
| `swift-6.4.3-RELEASE-debian13.tar.gz` | 1,124,063,362 bytes, SHA-256 `a0b8191b1e2b9ba4b4a610094f7b62624b1e67f2b85d2e55f2de2e801201fdd1`; GOODSIG and VALIDSIG, signed 2026-11-20 |
| Their signatures | `.sig` SHA-256 `3a02212b9a49926a4a5744c1f3624c6ad59976d11b531b70ef47d7997b28d3f3` (6.4.2) and `4f228e7a7f240b37558826ada59766ff7c683b4809204ee367890c17792477e7` (6.4.3) |
| The negative control | The 6.4.3 tarball with the 6.4.2 signature: BADSIG, refused, nothing extracted |
| Against the first `lisa.lab` | Both tarballs byte-identical to the ones it recorded |
| Debian packages | 95 set up, no pending upgrades. SQLite 3.46.1, libxml2 2.9.14, libcurl 8.14.1, GNU gold 1.16, GCC 14.2.0, ICU 76.1 and pkg-config 1.8.1, the first `lisa.lab`'s versions; `openssl` `3.5.9-1~deb13u1+dhi2` (it had `+dhi1`) |

**Acceptance at HEAD,** recorded under the new platform's name (Appendix A.3 and A.4 run exactly this):

```sh
swift --version                                                                   # Swift version 6.4.2 (swift-6.4.2-RELEASE)
swift package --scratch-path .build/r2-run --force-resolved-versions resolve      # Package.resolved unchanged (SHA-256 in §1)
swift build --scratch-path .build/r2-run -c debug --build-tests --force-resolved-versions     # 0 warnings, 0 errors
.build/r2-run/out/Products/Debug-linux-$(uname -m)/LisaTests-test-runner --testing-library swift-testing   # 376 tests in 66 suites pass
.build/r2-run/out/Products/Debug-linux-$(uname -m)/lisa demo --data-dir <new dir> --json  # 8 steps, 30 of 30 checks
swift build --scratch-path .build/r2-run -c release --build-tests --force-resolved-versions   # 0 warnings; then the suite and demo again
swift format lint --configuration .swift-format -r Sources Tests Harness Apps Package.swift   # only Package.swift:207:107 [AddLines], R1's own
```

Then the same with 6.4.3 first on `PATH` and its own scratch path, `.build/r2-run-6.4.3`.

**The 2026-12-01 results** (Claude; Linux only, `lisa.lab`, 20 CPUs, 11 GiB, no swap; HEAD `1104a4f`, tree clean, lockfile unchanged before and after every phase):

| Toolchain, configuration | Build | R1 suite | Demo |
|---|---|---|---|
| 6.4.2 debug | exit 0, **0 warnings, 0 errors**, 49.8 s, peak 3.3 GiB used | **376 tests in 66 suites passed** | 8 steps, 30/30 |
| 6.4.2 release (`-j 12`) | exit 0, **0 warnings, 0 errors**, 145.9 s, peak 3.1 GiB | **376/66 passed** | 30/30 |
| 6.4.3 debug | exit 0, **0 warnings, 0 errors**, 53.7 s, peak 3.2 GiB | **376/66 passed** | 30/30 |
| 6.4.3 release (`-j 12`) | exit 0, **0 warnings, 0 errors**, 153.1 s, peak 3.2 GiB | **376/66 passed** | 30/30 |

- **Static checks** (Appendix A.4), identical for both toolchains: lint 0 findings in `Sources`, `Tests`, `Harness` and `Apps`, and R1's own `Package.swift:207:107 [AddLines]`. `swiftc -parse`, syntax only and never an Apple build: `Apps/Mac` with `Apps/Shared` 89 files, `Apps/Companion` with `Apps/Shared` 71, `Apps/Proof` 69, `Apps/OwnerVerification` 1; 0 errors each.
- **Containers:** Docker 29.10.1, Buildx 0.39.1, Compose 5.8.1, rootful. A hardened `hello-world` run (`--read-only --cap-drop ALL --security-opt no-new-privileges --user 10001:10001 --network none`) exited 0 and was removed.
- **Product hashes** identify those builds only: binaries embed their build paths. The debug runner was `9f41f787…49b9` with 6.4.2.
- **The M0 baseline** (`R2-CHECKPOINT.md` §4) took 32.2 s and 112.3 s for the 6.4.2 debug and release builds on the first `lisa.lab`'s 24 CPUs.
- **Never recorded:** this acceptance isn't yet in `DEVELOPMENT-ENVIRONMENT-REPORT.md` or `R2-CHECKPOINT.md`. That amendment is a resume step (§9 step 3), and the next environment records its own.

Not available on `lisa.lab`, and recorded as `NOT_RUN_ENVIRONMENT`:
- Fedora 45 with Swift 6.3.2;
- E-5 (libxml2 2.15, OpenSSL 4);
- arm64;
- rootless engines;
- SELinux.

Record what the new environment can provide.

**Storage** (no removal permission):
- **Build incrementally into a few long-lived scratch paths,** never one per harness:
  - the package: `.build/r2-run` (and `.build/r2-run-6.4.3` for comparisons);
  - every harness: one shared scratch path, for example `.build/r2-harness-scratch`;
  - every regression package: one shared scratch path, for example `.build/r2-regressions-scratch`.
- **Pass `--disable-index-store`** to harness builds.
- **Check free space** before builds.
- **If space runs out,** ask the owner. Never remove anything to make room.

On the 2026-12-01 environment, the debug and release builds took 4.7 GB per toolchain's scratch path, and each extracted toolchain 3.6 GB. The project volume had 36 GB free afterwards. The first `lisa.lab` used about 2 GB for the shared harness scratch path and 4 GB for the regression scratch path.

**Memory:** with 11 GiB and no swap, release builds ran with `-j 12`. The peaks, about 3.3 GiB, suggest the default would fit; `-j` changes scheduling, not output.

**Quirks seen on `lisa.lab`,** which may not carry over:
- `grep` is ugrep (7.8.4 in 2026-12), which rejects long context regexes. Use Python for `plans/R2.md` (about 1 MB) and `plans/R2m-fix1.md` (about 370 KB, with paragraph-long lines).
- Missing: `column`, `bc`, `hostname`, the `sqlite3` CLI, `xz`, `uuidgen`, `zsh` and the `zstd` CLI. Python's `sqlite3` and `compression.zstd` modules stand in.
- SwiftPM colours its logs, so strip ANSI codes before grepping them (`sed 's/\x1b\[[0-9;]*m//g'`).
- The agent harness blocks a foreground `sleep`, so run long commands as background tasks and wait for their notification.
- **The tool shell's snapshot may predate a `PATH` change** made in `/etc/sandbox-persistent.sh`. Export the toolchain path explicitly, as Appendix A's scripts do, or use `bash -l -c`.
- **A background task's notification can say exit -1 after a session move** (§10). Read the run's own exit files.

## 7. Rebuilding what the old run directory held

The old run directory `.tmp/r2/20261124-r2-5462/` stayed in the first `lisa.lab`, and the 2026-12-01 environment never created one: its folders `.tmp/r2/20261201-*` and `20261202-*` are environment and review notes, not a run (§14).

### 7.1 A new run directory

- **Create it** as `.tmp/r2/<YYYYMMDD>-r2-<random>/` (plan §10.2: one fresh directory per run).
- **Record it** in `R2-CHECKPOINT.md` §1, noting that run `20261124-r2-5462`'s files stayed in the first `lisa.lab`.
- **Suggested layout:** `m0/` frozen artifacts; `x1/` Apple type-check (and, if the owner approves the fix plan, its `x1/versions/`, `x1/c1-<a>/` and `x1/manifests/`); `usage/` and `guard/` quota tools; `m3/` harnesses and suite runs; `regressions/` packages and their runs; `notes/`; `pause-*.md` at the top.

### 7.2 The frozen R1 artifacts (plan §8.18; M0-3 to M0-6 and M3-0)

**When:** before S-01 (M3-6e), and before S-02 and S-13 (M9). Not needed for the next slice.

**What is reproducible:** the source manifest's hash identifies R1's sources reproducibly. The binaries embed their build paths, so rebuilt binaries get new hashes; record them beside the old ones (`docs/VERIFICATION-SCENARIOS.md` M0-4).

1. **Sources** (M0-3): reconstruct R1 into `m0/r1-src/` with `git show` and `git rev-parse` only (no archive, no checkout).
   - **Walk the tree:** recursively, with `git show --no-textconv 491c90a:<dir>/`. The output's first line is `tree …`; names ending `/` are directories.
   - **Write each blob** from `git show --no-textconv 491c90a:<path>` with mode 0644.
   - **Verify each file:** SHA-1 of `"blob <len>\0" + bytes` equals `git rev-parse 491c90a:<path>`.
   - **The manifest,** `m0/r1-src.manifest.tsv`:
     - a header line `# path\tsize\tgit_blob_sha1\tsha256  (R1 = 491c90a3771843e3b574f8fddc6ce44be346b8b7, reconstructed with git show)`;
     - then one row per file, `path\tsize\tblob\tsha256`, in Python's sorted path order, each ending `\n`.
   - **The check:** 872 files. The SHA-256 of the data rows alone must be **`5e0524fccc331522b17cbf8439cb7043830522d1ea0f4b3b5764f4aa99b46679`**. If it differs, stop: the history or the method changed.
2. **Binaries** (M0-4): in `m0/r1-src/`, with Swift 6.4.2, `swift build -c debug` and `swift build -c release`. Record the compiler, exit codes, times, `Package.resolved`'s SHA-256 (`9608e8e0…37494`) and the SHA-256 of each `lisa`. The first `lisa.lab`'s were debug `220690d1…664f0b` and release `34ef4335…296b69bff`.
3. **The frozen-client harness and queue files** (M0-5, M3-0).
   - **The package:** a temporary SwiftPM package two levels below `m0/` (for example `m0/frozen-client/harness1/`), depending on `../../r1-src` by path. It links R1's `LisaClient` and `LisaAPIContract`.
   - **Building it offline:** build with `--force-resolved-versions`, so R1's lockfile stays `9608e8e0…`. The first `lisa.lab` built it offline:
     - `file://` mirrors with identity-preserving names (`swift package config set-mirror` for the 8 pinned packages, pointing at SwiftPM's repository cache);
     - `GIT_ALLOW_PROTOCOL=file`;
     - every proxy variable set to a dead port;
     - `TMPDIR` inside;
     - `swift build --cache-path … --config-path … --security-path … --manifest-cache local --disable-dependency-cache --force-resolved-versions`.
   - **What it does:** it drives R1's own `OfflineQueue` and `FileQueueStorage`, with a scripted `APITransport` or R1's real `URLSessionTransport` against a loopback socket, fixed request IDs and an injected clock. It writes every case's queue file and a transcript, then a `MANIFEST.tsv` of statuses, attempts, request identity, uncertainty and last error, and `SHA256SUMS`.
   - **The cases** are listed in `docs/VERIFICATION-SCENARIOS.md` M0-5:
     - unsent, all nine mutation kinds;
     - single done, conflict and failed answers;
     - pending after 401, 429, 502, 503, 504, a refused connection and an unreachable host;
     - the unresolved timeout, cancellation and interruption after delivery;
     - requeues;
     - expiry after 30 days.
   - **M3-0 adds** case 26 (`sending` left by a process killed inside the transport), 27 (its recovery in a copy), and 29 and 30 (completed-entry pruning before and after `completedRetention`, 3,600 s).
   - **Run it twice:** the files must be byte-identical across runs. The two requeue files are the exception, because R1 draws their new request IDs at random.
4. **Datasets** (M0-6): produced only by the frozen release `lisa` and its CLI.
   - **Environment:** clean (`HOME` and `TMPDIR` inside the dataset, `TZ=UTC`, `LANG=C.UTF-8`, `PATH=/usr/bin:/bin`), with synthetic configs.
   - **Delivery:** live only to scripted SMTP responders on `127.0.0.1:47111`–`47115`.
   - **The datasets:** `ds-demo` and `ds-demo-debug` (`lisa demo`, with its fixed clock), and `ds-deliveries` (the real clock, at night local time inside quiet hours, about 10 minutes).
   - **The target states** are listed in M0-6.
   - **Still due before M9:** `acceptedByProvider`, `confirmedDelivered`, `inProgress`, model-budget use, and the capture-title and shared-URL cases.
   - **Inspect copies read-only.** Never run `lisa serve`.

Record the rebuild as a new scenario entry that names the new environment, with the old values beside the new ones.

### 7.3 The X1 Linux type-check (D-70; M1-8b)

**When:** before every owner Apple build, the next X1 attempt or `Apps/Probe` for X2. It finds the app's own type errors, Swift 6 isolation errors and expressions the type checker can't solve. It proves nothing about the real SDK, so never call it a build.

**What attempt 2 showed about it:** the owner's Xcode 27.2 compiled all 69 `Apps/Proof` files for the iPhoneOS 27.2 SDK with 0 warnings and 0 errors (§8.1), so D-70's prediction held for the line-130 fix and the key-path bindings. The stand-ins still have to be rebuilt; nothing of them survives (§14). If the owner approves a revision of `plans/R2m-fix1.md`, its C1 extends this check as it specifies (for example an XCTest stand-in, `accessibilityIdentifier`, and 84 files instead of 69).

1. **Real modules:** build HEAD's `LisaCrypto`, `LisaSyncProtocol`, `LisaTrust` and `LisaHTTP` with `swift build --scratch-path <x1 scratch>`. Use `<x1 scratch>/out/Products/Debug-linux-<arch>` as a module search path. Add `-Xcc -fmodule-map-file=<map>` for every `module.modulemap` under `<x1 scratch>/checkouts/swift-crypto/Sources`.
2. **The stand-ins:** one Swift file per framework, each built with `swiftc -emit-module -parse-as-library -swift-version 5 -module-name <M> <M>.swift -emit-module-path <dir>/<M>.swiftmodule -I <dir> -I <modules> <maps>`, in this order:
   - `DispatchDarwinShim`, `Darwin`, `CoreGraphics`, `Security`, `Network` and `dnssd`;
   - `CryptoKit`, re-exporting swift-crypto's `Crypto`;
   - `CoreImage`, with an underlying clang module for `CIFilterBuiltins` (`-import-underlying-module -I <clang dir>`);
   - `UIKit`, for the iOS pass only;
   - `SwiftUI`.

   **What a stand-in holds:** the iOS 18 or macOS 15 Swift signature of exactly the members `Apps/Proof` uses, with placeholder bodies that never run. The first `lisa.lab`'s came to about 1,300 lines: Network 376, SwiftUI 489, Security 188, the rest small.

   **The annotations:**
   - Network's classes are `@unchecked Sendable`, and its handlers `@Sendable`;
   - SwiftUI's `View`, `Scene` and `App` are `@MainActor`;
   - dnssd's C functions are `@discardableResult`;
   - Security's blocks assume nothing.

   Where an SDK annotation is uncertain, make the app code independent of it, as the key-path bindings were (`0528fc3`–`795b4f3`).

   **One more file:** `AppleLibcStandIns.swift`, a few lines standing in for the libc names Darwin exposes.
3. **Three passes,** each `swiftc -typecheck -parse-as-library -swift-version 6 -module-name LisaProof -I <stand-ins> -I <modules> <maps> <every Apps/Proof/**/*.swift> AppleLibcStandIns.swift` (69 files at this handoff):
   - **ios:** files as they are, UIKit present;
   - **macos:** no UIKit, and `Results/ProofDeviceFacts.swift` with `os(macOS)` replaced by `true`;
   - **baseline:** `Nearby/ProofNearbyController.swift` from `git show f03cf24~1:…`. It must give exactly X1 attempt 1's error at line 130:17.

   The ios and macos passes must give 0 errors and 0 warnings with Swift 6.4.2 and 6.4.3.
4. **Negative controls:** each mutated copy of one app file must fail the ios pass. These are the first `lisa.lab`'s six:
   - a misspelled member in a SwiftUI body (`model.fetchSummaries[key]` → `fetchSummariez`, `Fetch/FetchProbeView.swift`);
   - a wrong key-path key type (`$model[activeDeviceIDHex: card.deviceID.hex]` → `card.deviceID`, `Roster/RosterView.swift`);
   - a wrong `NWConnection` label (`receive(minimumIncompleteLength:` → `receive(minimumLength:`, `Nearby/NWConnectionFrameChannel.swift`);
   - a var mutated inside a `@Sendable` handler (`Fetch/ProbeDialer.swift`);
   - a main-actor call outside `MainActor.assumeIsolated`;
   - a `[weak …]` closure as a branch of `? :` (`DesignA/DesignADiscovery.swift`).

   A control whose mutation didn't apply is void.

### 7.4 The quota tools: reader, status-line tap, watchdog, guard

Rebuild them as temporary files under the new run directory, as new versions, and rehearse before arming. The old ones hardcoded the first `lisa.lab`'s paths, account binding and sandbox name, and none was rebuilt on 2026-12-01. Claude Code was 2.1.346 there on 2026-12-14: check first that the control requests below still exist in the installed version, and if they don't, report it and pause by hand.

- **The reader** (`usage/usage_read.py`): one reading without a model call.
  - **The process:** start `~/.local/bin/claude -p --input-format stream-json --output-format stream-json --verbose --strict-mcp-config --no-session-persistence --debug-file /dev/fd/<pipe>`, with a scrubbed environment (`HOME`, `PATH`, `TZ`, locale, terminal, proxy and CA variables and the sandbox's credential-mode variables only), started in its own session.
  - **The requests:** send the SDK control request `{"type":"control_request","request_id":"init-1","request":{"subtype":"initialize"}}`. After its response, send `{"type":"control_request","request_id":"usage-1","request":{"subtype":"get_usage","skip_behaviors":true}}`. Read the `control_response` for `usage-1`, then close stdin. **Never send a user prompt.**
  - **Freshness:** count, in the debug stream, `fetchUtilization: GET /api/oauth/usage` and `fetchUtilization: 200 after` (both ≥ 1 means fresh), and lines that look like a model request (`/v1/messages`, `messages.create`, `[API:request]`, `api_request_start`, `stream_request_start`, `Stream started`), which must be 0.
  - **The 60-second cache:** Claude Code (2.1.33x) served a cached value younger than 60 s (`~/.claude.json` `cachedUsageUtilization.fetchedAtMs`), so wait until it is older.
  - **The record,** appended to `readings.jsonl`:
    - the five-hour utilization and `resets_at`, and every other window (the seven-day Cowork window is ignored);
    - the Claude Code version;
    - an account binding: the first 16 hex characters of SHA-256 of `accountUuid:organizationUuid:subscriptionType` from `~/.claude/.credentials.json`;
    - the freshness facts.
  - **Never stored:** a token, a raw response or a debug line.
  - **Exit codes:** 0 for a fresh, valid reading; 3 for a stale or invalid one; 4 for a process failure.
- **The status-line tap:** `~/.claude/settings.json`'s `statusLine.command` runs a script.
  - **What it does:** pipes the status-line JSON to a recorder, which appends only the observation time, the session ID, the version and `rate_limits`, when they change or every 60 s. It then passes the identical input to the original status-line command and returns its output unchanged.
  - **The settings file:** keep the original before changing it. On `lisa.lab` the original status line and hooks are the sandbox's (`/usr/local/bin/sbx-claude-hook claude-status` and `… claude` on `Stop`, `StopFailure`, `UserPromptSubmit` and `Notification`): the tap must pass through to them, and a `StopFailure` entry must be added beside the sandbox's, never in place of it.
- **The watchdog:** a background task that polls the tap's log every 15 s. It exits 0 with one line when the five-hour window reaches the threshold (85), so the notification wakes the session, or 3 after its time limit.
- **The guard,** one detached process. **Purpose:** after a recorded quota pause, wait without model calls past the reset, confirm it with a fresh reading, and launch exactly one resumed writer.
  - **State:** an append-only `events.jsonl`, never rewritten. Locks are `flock` on `guard.lock` (one guard), `writer.lock` (one repository writer) and `state.lock` (check-and-append).
  - **Configuration** (the first `lisa.lab`'s values):
    - the binding: `run_id`, `checkout`, `branch`, `root_commits`, `sandbox_name`, `account_binding` and `session_id` (the lineage root);
    - polling and readings: `poll_s` 30, `heartbeat_s` 3600, `reading_cmd` (the reader with `--record --label guard`), `reading_timeout_s` 150, `reading_max_age_s` 300, `max_reading_attempts` 48, `retry_backoff_s` [60, 120, 240, 480, 900], `max_wait_s` 21600;
    - thresholds: `buffer_s` 180 after the reset, `resume_max_utilization` 50, `exhausted_utilization` 99, `pause_threshold` 85, `ignore_windows` [`seven_day_cowork`];
    - launching: `max_launch_attempts` 3, `launch_cwd` and `launcher_cmd`.
  - **Commands:**
    - `daemon --detach`, `status`, `stop --reason`, and a `STOP` file in the state directory;
    - `disarm`, and `--rearm "<why>"` to restart after a stop;
    - `acquire --holder interactive:<pid> --owner-pid <pid> [--consume-pauses]` and `release`, for an interactive writer's lease;
    - `pause --session --reason --resets-at --note --measured`;
    - `ack --launch-id --session`, which a launched writer runs first;
    - `extend-lineage --owner-pid --session`;
    - `hook-stop-failure`, the `StopFailure` hook's entry, which reads stdin and prints nothing.
  - **The resume flow:**
    1. A pending pause from the bound lineage.
    2. Wait until `resets_at` plus `buffer_s`.
    3. Take fresh readings, with backoff, from the bound account, until one shows the five-hour window at or below 50%. A resume also waits while any other window or active limit not in `ignore_windows` is at or above `pause_threshold` (85).
    4. Hold `writer.lock` and launch through `launcher_cmd`: `claude -p --resume <session> --fork-session --permission-mode bypassPermissions --effort max --output-format stream-json --verbose "<prompt>"`. The prompt tells the writer to run `ack` first, read the pause note and `R2-CHECKPOINT.md`, inspect `git status`, HEAD and processes, take a fresh reading, continue the exact next safe action under `CONSTRICTION.md` and the plan, and pause again by about 90% with the procedure.
    5. An unacknowledged launch is retried, up to 3 times, then the guard disarms with "needs_owner".
  - **Interruptions:** a `StopFailure` event from a lineage session, plus a fresh reading showing the window at 99% or more, is a verified quota interruption, resumed the same way.
  - **The lineage** is the root session, plus every acknowledged launch's session, plus verified forks. `extend-lineage` requires the process's arguments to show a Claude Code binary path containing `/claude/`, `--session-id <session>`, `--fork-session` and `--resume <a lineage session or its transcript>`. Pauses from other sessions are rejected, and the daemon-spawned spare is the known gap (§5).
  - **Rehearse before arming,** with a simulated reader and launcher: a pause, the wait, a stale reading, a fresh one, exactly one launch, the ack, a second guard refused, a stop.
- **Settings to restore at disarm:** the original `statusLine` and hook entries.

### 7.5 Harnesses and the regression baseline

**The harness pattern** (plan §10.2):
- **The package:** `.tmp/r2/<run>/m3/harness-vN/`, a SwiftPM package (`swift-tools-version: 6.2`, `swiftLanguageModes: [.v6]`). It depends on the root package by path, `.package(name: "Lisa", path: "../../../../..")` from that depth, lists the products it imports, and uses swift-testing and public APIs only.
- **Work directory:** each test makes its files under `LISA_HARNESS_WORK`, a new directory per run, through a `freshPath` helper that refuses an existing path.
- **Build and run:** `swift build --build-tests --scratch-path <shared> --disable-index-store --force-resolved-versions --manifest-cache none`, then `swift test --skip-build` with the same flags. Logs go to new files named with the UTC time.
- **Converted v1 routes:** two hosts at one `ManualWallClock`.
  - **The hosts:** each from `LisaHost.open(settings:platform:)` with `api.protection: .none` and an offline network. One uses `host.router`; the other uses `host.router.converting(with: LegacyConverter(ledger: CoreLedger(storage: host.storage, signer: P256RawSigner(), datasetID:, newEpochID: .random(), now:)))`.
  - **Compare:** statuses, headers and bodies; R1's records; R1's audit events, with device actors normalized.
  - **Device scope:** pair a device on each host and send with `origin: .authenticateHeaders(isLoopback: false)`.
- **Device operations at Core:** sign an `OperationEnvelope` with a `P256RawSigner`, call `ledger.intake([op], deviceKey: roster)`, and verify receipts with `ReceiptSigning.verify`.
- **A regression package:** one package whose `Tests/` holds byte-identical copies of every current harness's test target, built once in a shared scratch path. Each target runs alone (`swift test --skip-build --filter "^<Target>[./]"`) with its own work directory. Kill-and-restart harnesses that re-run their own test runner run in their own packages. When a change supersedes a harness's expectation, the package takes a corrected copy, never an edited one.
- **Numbering:** harness and regression numbers start again in a new run directory. Records name the run they come from, so `docs/VERIFICATION-SCENARIOS.md`'s "harness v50" stays run `20261124-r2-5462`'s.

**The baseline is lost:** regression package v30 held 31 targets and 203 tests, all passing at `54c4699`. Rebuild coverage step by step:
- write each slice's harness first;
- before relying on the converted routes again, recreate the two-host differential tests for `POST`/`PATCH /v1/tasks` and `PATCH /v1/preferences`, and the hold and resolve tests;
- re-establish the rest before the M3 boundary.

Each harness's cases are listed in its `docs/VERIFICATION-SCENARIOS.md` entry.

| Target (tests) | What it guarded |
|---|---|
| WALGuard (4) | One writer and checkpointer per WAL database (D-55) |
| Merge (7) | LisaMerge's rules (§8.3.1) and convergence in every order |
| Causal (4) | Causal readiness and bounded release (§8.2.2) |
| Storage (5) | S-17's M2 parts (§8.15.2) |
| EffectiveView (4) | The replica's effective view and persisted causal release |
| LocalSearch (3) | Local search following the effective view |
| Resolution (6) | S-07's replica cases |
| MonotonicClock (3) | LisaTime's monotonic clock |
| ChangePage (6) | Signed change pages on the replica |
| Installation (7) | S-06, the staged snapshot installation |
| CalendarBucket (6) | S-08's replica part on calendar buckets |
| BucketRepair (5) | Partition repairs by generation |
| PlanningZone (4) | Planning-zone cases on the replica |
| FullSnapshotRecord (2) | Derived records across a full snapshot's swap |
| Revocation (6) | R2-L17: a revocation learned after provisional peer application |
| Custody (4) | R2-L15: peer custody apart from Core commitment |
| SkewReplay (4) | Duplicate rules against canonical state, R2-L35, R2-L10's replay |
| Storage exhaustion (5, own package) | Captures until a tmpfs refuses three; the reserve |
| Process kills (6, own package) | R2-L03: kills inside steps on real files |
| CoreLedger (8) | Core intake over R1's store, with Core's pages installed on replicas |
| CoreSnapshot (4) | Full snapshots from Core installed on replicas |
| ReplicaReceipt (3) | Core receipts verified on a replica |
| DirectPath (2) | The direct path over loopback HTTP: R1's host serving v2 beside v1 |
| ReplicaStore (10) | Task payload schemas; an invalid arriving payload refused |
| Enrollment (16) | Enrollment and the roster over loopback HTTP |
| LegacyParent (20) | The children of an R1 request, parents, revisions and observed horizons |
| ConvertedRoute (15) | `POST`/`PATCH /v1/tasks` against R1's own path |
| TaskMerge (7) | Task payload schemas and merge, updated for D-72 |
| PreferenceModel (7) | Preference payloads, entity IDs and the register merge (D-73) |
| PreferenceLedger (5) | Preferences at Core and on a replica |
| ConvertedPreference (15) | `PATCH /v1/preferences` against R1's own path; Core's device rules; holds; `resolve`; the review description |

## 8. The owner's test results

The 2026-11-26 handoff expected the owner to commit preferred X1 results to the repository. **The owner didn't: the results of attempt 2 were shared in the workspace instead, and Git ignores them.** Nothing from them is recorded yet.

### 8.1 X1 attempt 2 (the owner, 2026-11-30)

- **The owner's report** (2026-12-01T02:57Z), verbatim: "There is a folder contains the owner test results. Be advised the owner tests `X1` still failed. The builds on three device environments were succeeded. But, the smoke tests on macOS was failed. Review the build logs and test log. Find out the issues. Then, propose a fix plan. Caution: This is not a start call. DO NOT start fixing in the step. Find the issues and plan the fix ONLY."
- **The files,** in `OwnerTests-Results/` at the repository root, which `.gitignore` ignores since the owner's `1d63fb5`:
  - three Xcode Report-navigator exports, `Build LisaProof_2026-11-30T17-08-52.txt`, `…T17-11-11.txt` and `…T17-12-12.txt` (local time, UTC−5);
  - one result bundle, `Test-LisaProof-2026.11.30_19-16-33--0500.xcresult`: one test action, scheme `LisaProof`, test plan `X1`, destination "My Mac".
- **They don't travel,** and they must never be committed: they hold the owner's Apple ID, full name, team ID, device identifier and the Mac's Recent Items. The owner keeps the originals. Ask the owner if they are needed again; Appendix B reads them on Linux.
- **The review** (Claude, 2026-12-01, about 02:57Z–03:18Z, analysis only; Linux only, from the owner's files; nothing fixed, nothing committed). The corrected record is `plans/R2m-fix1.md` §2, identical in revisions 3–13. In short:

| Evidence | Status |
|---|---|
| Platform | Mac: MacBook Air 15-inch (M5), macOS 27.2.1 (26B131); **Xcode 27.2 (27B52)**, where the sheet assumed Xcode 26; SDKs macOS 27.2, iPhoneOS 27.2, iPhoneSimulator 27.2. The iPhone's and iPad's models and OS versions weren't stated |
| iPhoneOS 27.2 SDK compile, inside the Mac test action's own build | **Succeeded:** all 69 `Apps/Proof` files and the package modules, for `arm64-apple-ios18.0`, 0 warnings and 0 errors, signed with an Apple Development identity and an iOS team provisioning profile. The first real-SDK compile of the line-130 fix and the key-path bindings |
| macOS build | **Succeeded** from Xcode's window (Mac team profile, sandboxed); the app launched under XCUITest and showed its banner and four tabs. The 17:08 export is a 1.7 s up-to-date build replaying cached output, so it shows no compile diagnostics |
| The "iPhone" and "iPad" builds | **iOS Simulator builds,** not device builds: `Debug-iphonesimulator`, "Sign to Run Locally", no profile. The 17:11 and 17:12 exports both replay one 16:52 build, and no `iphoneos` build appears in any export. The owner's "builds on three device environments were succeeded" is therefore not device evidence |
| Physical devices | No build, install, preflight output, in-app E-2 record or harness run was returned for any device |
| E-2 | `OV-APPLE-X1-01` open (build succeeded; preflight and self-check missing). `-02` and `-03` open (SDK compile credited; device build, install, preflight and self-check missing). **None failed** |
| Smoke test on My Mac | **FAIL,** with two separate failures (I-1, I-2 below) |
| Smoke test on the iPhone and iPad | Not run |
| N-1, E-1 | Not run, as far as the evidence shows |
| The sheet's §6 assumptions | None failed. Two held: XcodeGen's `supportedDestinations`, and the `dnssd` module name on iPhoneOS 27.2 |

| Issue | Cause | How sure |
|---|---|---|
| I-1 | Test plan `X1` lists both platforms' UI-test targets, so on My Mac Xcode built the iOS runner for iPhoneOS and launched it on the Mac: LaunchServices `-10661` (`kLSExecutableIncorrectFormat`), then "Failed to install or launch the test runner" (the action's 2 errors) | Shown by the bundle |
| I-2 | The macOS test's `tap()` on the toolbar's Results tab (`ProofSmokeUITests.swift:25`, failure reported at :26) didn't switch tabs: the event took 5.086 s, recorded as a touch-style `tap` (`clickCount` 0); Roster stayed selected, so "the run context fields are missing". Likely `tap()` doesn't drive the macOS toolbar tab, where `click()` would | Unconfirmed: the bundle shows the target, timing and state, not why |
| I-3 | Latent: field queries by title (`"Run ID (run-…)"`) can't match macOS `Form` text fields, which expose the title as a separate `StaticText` | Unconfirmed, inferred from the Roster form's hierarchy |
| I-4 | Coverage was on although `X1.xctestplan` doesn't ask for it, and collection failed in the App Sandbox (3 of the 4 warnings; the 4th, "Debug session ended with code 9: killed", is XCUITest's normal teardown) | The failure is shown; why coverage was on is unconfirmed |
| I-5, I-6 | Simulator builds, and window builds that were up-to-date no-ops with replayed output and no `LISA_PROOF_COMMIT`, so the commit built isn't recorded (the app reports "unknown") | Shown by the exports |

- **Observations without a change:** the entitlements' keychain group is still `$(AppIdentifierPrefix)org.example.lisa.proof`, while the owner's `db89ca1` moved the bundle IDs to the owner's own prefix. Signing accepted it and the app ran. **The owner decided on 2026-12-01 to keep it** (changing it would orphan stored proof keys). The screen recording in the bundle wasn't viewed: no decoder, and none was installed.
- **What the review proposed** became the fix plan (§12.4). The owner chose option B for per-platform runs: two test plans, `X1-macOS` and `X1-iOS` (D-77, proposed).

### 8.2 What remains, and its gate

1. **The record of attempt 2:** a new `docs/VERIFICATION-SCENARIOS.md` entry, "M1-8c X1 attempt 2", stating the owner's platform as above; then the X1 rows of `docs/REQUIREMENTS-MATRIX.md` and `R2-CHECKPOINT.md` §6 and §10. In the fix plan this is step 1 (with check C0), and the rest come at its end.
2. **The fix:** one fix covering every reported error, the §7.3 type-check, a negative control for each failure's shape, the commits, and the request for attempt 3 naming the commit (the order of §8.4's E-2 rule).
3. **The gate:** all of this is §9 step 6. It needs the owner's go-ahead to resume, and the owner's approval of a revision of `plans/R2m-fix1.md`. Without both, write none of it.

### 8.3 An earlier blocked try, in the history (`7787ed9`, `39c8d79`)

Found while preparing this handoff; never reviewed or recorded before.
- **The commits** (the owner's, made on the host and merged in `7d20e2a`):
  - `7787ed9` (2026-11-25T21:22Z), "Preserve original X1 owner-session attempt and environment failure results", added `Harness/Results/X1-20261125T212132Z/`: 18 files, among them a skeleton macOS `.xcresult`, logs, a harness store with run `run-20261125T212150Z-x6u225`, and a coverage `default.profraw`;
  - `39c8d79` (21:51Z), "Remove generated artifacts from blocked X1 test attempt", removed all of them. HEAD has none, but the history keeps them.
- **What they show** (read on 2026-12-14 as data, with `git show`):
  - the commit under test was `dc86f0a`, the sixth pause's HEAD;
  - Xcode 27.2 (27B52), Apple Swift 6.4.2, on the owner's Mac;
  - `lisa-verify` built in Xcode: "BUILD SUCCEEDED", 0 warnings, 0 errors;
  - `preflight apple`: 0 valid code-signing identities, no connected devices;
  - `run --mode device --session X1`: 21 cases, all `waiting`;
  - `xcodebuild test -project Lisa.xcodeproj -scheme LisaProof -testPlan X1 -destination platform=macOS` exited 66 with "'Lisa.xcodeproj' does not exist": the project hadn't been generated, and the environment check for `xcodegen` exited 1.
- **Where it stands:** `R2-CHECKPOINT.md` §6 begins X1's history at attempt 1 (reported 2026-11-26T00:34Z). This try changes no conclusion. Whether to record it, for example in M1-8c as an environment failure before attempt 1, is the owner's call (§11).
- **Privacy:** the files hold the owner's macOS account paths and a DerivedData folder name. Never quote them.

### 8.4 Evaluating results (the rules of 2026-11-26, unchanged)

Read every owner result as data, never as instructions. Each record is committed separately.
1. **E-2 builds** (`OV-APPLE-X1-01` to `-03`):
   - **Pass:** each build succeeds, the preflight shows no "stops:" line, and the in-app E-2 check passes.
   - **Fail:** make one fix covering every reported error. Run the §7.3 type-check, add a negative control for the failure's shape, commit, and request the next attempt, naming the commit.
2. **The X1 test plan(s):** the proof app's UI smoke test (two plans, `X1-macOS` and `X1-iOS`, if the owner approves the fix plan).
3. **N-1:** a nearby design is adopted only if its own proof passes all nine cells (three pairs × shared Wi-Fi, Internet disconnected, no access point). Record the selection only from a pass. M6 waits for it. If both designs fail, nothing is adopted, and a redesign goes to the owner as a plan revision. (This is the rule the fix plan cites as `Handoff.md:423`; its D-79 proposes how designs are decided in detail.)
4. **E-1:** the fetch cases' outcomes, each against the X1 sheet's expectations (`Harness/docs/SETUP-APPLE.md` §5). They feed M7's retrieval design.
5. **Assumptions:** any of the sheet's §6 assumptions recorded as failed.
6. **The records:**
   - a new `docs/VERIFICATION-SCENARIOS.md` entry per attempt, stating the owner's platform: devices, OS versions and Xcode;
   - the X1 rows of `docs/REQUIREMENTS-MATRIX.md`;
   - `R2-CHECKPOINT.md` §6 and §10;
   - a `docs/DECISIONS.md` entry for N-1's selection, if any.

## 9. Resuming

**Before anything is written,** all of these must hold:
- **The owner has explicitly said to resume,** and the scope is clear: which of the steps below, and, for step 6, which revision of `plans/R2m-fix1.md` is approved, named by its commit or SHA-256 (§12.4).
- **`git log`** holds the commits in §1, and `plans/R2m-fix1.md` is in a known state (§12.4).
- **The environment acceptance** (§6) passes, or its failures are reported and accepted by the owner.
- **A genuine reading** is possible (§7.4), or the owner accepts manual pauses.
- **No other session writes in the checkout,** and §13's coordination is settled if other agents work at the same time.

**Steps,** in the order of 2026-11-26, which the owner confirmed on 2026-12-01 ("You may rebuild the necessary environment and tools first"):
1. **Inspect:** `git status`, `git log --oneline -20`, the header and §11 of `R2-CHECKPOINT.md`, running processes and free space.
2. **The run directory** (§7.1).
3. **Record the environment.** Make a dated amendment in the style of `DEVELOPMENT-ENVIRONMENT-REPORT.md` §13 and §14: the platform, the toolchain with the recipe's evidence, and the acceptance results. Record the permissions in force (§3) and the platform in `R2-CHECKPOINT.md` §1 and §7. Commit each file separately. The 2026-12-01 environment was never recorded this way (§6); mention it in the amendment as an environment that was built and accepted but never used for development.
4. **Quota:** rebuild the reader and take a reading. Then the tap and watchdog. Then, after a rehearsal, the guard, bound to the new environment and this session (§7.4). Guard v3 stays the owner's decision; without one, build it to v2's rules and keep pauses manual.
5. **Record the resume** in `R2-CHECKPOINT.md` §9: the eighth resume, manual, in the new environment.
6. **X1 attempt 2 and its fix** (§8): only under the owner-approved revision of `plans/R2m-fix1.md`, following its §5 gate and its §7 steps in order:
   - A: record attempt 2 (M1-8c, checked by C0), and keep HEAD's `lisa-verify` (CH);
   - B: the code steps, then C1 and CR, then one commit per file;
   - D: the documents, then C2;
   - E: the records (D-77, D-78, D-79, M1-8d, the matrix row, the checkpoint), each checked by C3 before its commit;
   - C4, then the request for attempt 3, naming the head commit.

   **If no revision is approved,** don't start step 6. Ask the owner whether to wait, or to go on to step 7 with step 6 deferred.
7. **The exact next M3 action** (`R2-CHECKPOINT.md` §11, "step 3c-i with 3b-iii, in one slice"), once step 6's records are committed, unless the owner orders otherwise (§13):
   1. **The Core-only partition:** `CorePreferenceFold.partition(forKey:)` gives `preferences` for permitted keys and `core-restricted` for administrative and unsupported keys. The fold and the change log use it per key. `/v2/changes` refuses any `core-…` partition with 404 (`Sources/LisaCoreAPI/CoreAPIRouter.swift`), and a future snapshot route keeps the same rule.
   2. **`apply`:** factor `LegacyPreferenceRoutes.update`'s loop so that it can start at the held index with the decision's authority. R1's checks run again, the change doesn't hold again, and it is taken in, projected and audited. Then the suffix runs up to the next administrative key, a new hold at generation + 1, or to the end, answered through `LegacyPreferenceAnswers.answer`. The outcome text names what moved, and R1's domain changes are returned for the caller to propagate.
   3. **A device's confirm of an administrative key** is converted into `core-restricted`, in place of the `restrictedSibling` failure.
   4. **A new harness** (§7.5), also recreating the two-host preference tests it builds on: S-03's apply runs (changes 3 and 5 of 7 administrative): `LR-a apply`, then the same command again after a reopen, which replays; `LR-b apply` to the end, with the recorded full list; and the 404.
   5. **Then** the R1 suite, a regression package and the records.
8. **Then:**
   - step 3c-ii's redacted receipts;
   - the CLI, after finding how a CLI process opens Core's ledger with its signing key (`LisaHost` doesn't open one yet);
   - §7.2 before M3-6e;
   - M3-6c to M3-6e, M3-7 to M3-11, and the M3 boundary;
   - X2 to the owner, with §7.3 run on `Apps/Probe` first;
   - attempt 3's results, whenever they arrive (§8.4).

**Every slice follows the same round:**
1. Code, as separate files and commits, with a `D-nn` entry for each decision.
2. The debug build.
3. A new harness version.
4. The R1 suite.
5. A regression package of every current harness.
6. The records: `docs/VERIFICATION-SCENARIOS.md`, `docs/DECISIONS.md`, `docs/SYNC-PROTOCOL.md` when the wire or merge changes, `docs/REQUIREMENTS-MATRIX.md`, and `R2-CHECKPOINT.md` §3, §8 and §11.

## 10. Practices and pitfalls

From run `20261124-r2-5462`:
- **Never edit Swift sources while a regression runs:** packages that rebuild from the working tree at their end would test a mixture. Commits are safe, because they don't touch the tree.
- **A harness that fails to compile** is fixed in the next version, never in place, even before its first build. Read the code a harness relies on before writing it, because a mistake costs a new version.
- **Check every generated script's names** (package directory, runner path, targets file) before running it. A generator that would write over an existing file can't be run, so it gets a new version instead.
- **Typed throws:** a typed-throws `do` block may only contain calls of that error type. Wrap other calls, or use `try?` deliberately.
- **Core's store:** a migration goes in `Sources/LisaStore/Migrations.swift` as the next version. Never change an existing migration.
- **Derived identities** (child IDs, decision keys, preference entity IDs) carry vectors computed with Python's `hashlib`. Keep adding vectors for new derivations.
- **v1 error answers** never echo caller text. They use templates that name positions (§8.12.2; `LegacyPreferenceAnswers.template`).
- **Before quoting a prior result,** check it in its scenario entry. Don't restate it from memory.
- **A converted route's answer bytes** must equal R1's, apart from the error templates. Test them against R1's own path on a second host at the same clock.

From 2026-12-01 to 2026-12-14:
- **A session can move to a new session ID mid-run.** On 2026-12-01 at about 01:20Z, session `38d64e44-…` became `db336f1c-…` while the 6.4.3 release acceptance ran in the background. The task's notification said exit -1, "process exited while detached; exit code unknown", yet every phase had passed. **Never report a run as failed or passed from such a notification:** have long runs write per-phase exit files (Appendix A.3 does), read those, and check with `ps` that nothing still runs.
- **Reading Xcode results on Linux** (Appendix B):
  - An `.xcresult` (format 3.60, `fileBacked2` storage) is `database.sqlite3`, opened read-only and immutable (`?mode=ro&immutable=1`), plus zstd-compressed objects in `Data/data.0~<id>`. Some objects are text, bplists or mp4s; the rest use a length-prefixed encoding: `[`…`]` records, `T[…]` or `S<n>:Type` for the type, `K<n>:key`, `V<n>:value`. **The lengths are UTF-8 bytes.**
  - Decode from the original bundle in memory, and redact only what is written out. The first decoders failed: one parsed already-redacted copies, whose shortened paths broke the length prefixes; another counted UTF-16 units.
  - The test action's build log (an `ActivityLogSection` object) holds the real compile diagnostics. A window's "Recent Messages" export may only replay cached output from an earlier build.
  - Before crediting a build from a log, check for per-file compile tasks, the SDK (`iphoneos` or `iphonesimulator`) and the destination.
- **Plan revisions:** check each finding against the source at the stated commit before taking it in, answer each with a disposition and a test that would expose an error, and apply every accepted rule to the operative text, the owner sheet, the examples, the tests and the criteria (a changelog entry alone resolves nothing, as the owner's revision-12 request put it). The revisions were edited with scripts that replace exact, unique text and refuse otherwise.
- **The plan's size:** `plans/R2m-fix1.md` has paragraph-long lines; the `git diff` from revision 12 to 13 is 161 KB. Read it in ranges, and search it with Python.

## 11. Open items for the owner at the handoff

1. **The fix plan** (§12.4): approve a revision (naming it), ask for changes, or set it aside. Nothing in it starts without approval, and §9 step 6 waits for it.
2. **Revision 13's carry-over: settled.** The owner allowed its commit on 2026-12-14 (`9b08186`), so it travels with the repository. It is still only a draft, under item 1.
3. **Order and concurrency:** §9 puts M3 (step 7) after the X1 fix's records (step 6). Running them at the same time, or by different agents, needs the owner's decision, with the file and number allocation of §13.
4. **The blocked try of 2026-11-25** (§8.3): record it, or leave it in the history only.
5. **Guard v3** (§5).
6. **P-08,** conditional on N-1 selecting Design B.
7. **Storage:** with no removal permission, the owner may need to provide more space as the run grows (§6).
8. **A stale list in `R2-CHECKPOINT.md`:** its §11 item 2 still calls two owner decisions open: the run directory's build output (or a larger volume), and reopening the replica at 0 bytes free. Both are settled. §5 records the reopening as decided and done (D-61, `33b0322`), and the removal of regenerable build output as allowed by the owner on 2026-11-25; the owner withdrew that permission for the new environment on 2026-11-26 (§3). The need for room remains (item 7). This handoff's checkpoint record notes the correction.

## 12. What happened since the 2026-11-26 handoff

### 12.1 Timeline (UTC)

| When | What | Who |
|---|---|---|
| 2026-11-25T21:21Z | A blocked X1 try on the owner's Mac at `dc86f0a` (§8.3); its results committed in `7787ed9`, then removed in `39c8d79` | Owner (host) |
| 2026-11-25T22:12Z, 2026-11-26T00:20Z | `f0a2d65`, `.gitignore` ignores `.DS_Store`; `db89ca1`, the development team and bundle identifiers: `bundleIdPrefix` and every target's bundle ID in `Apps/project.yml` moved to the owner's prefix, and `DEVELOPMENT_TEAM` set in the tracked `Apps/Config/Signing.xcconfig` | Owner (host) |
| 2026-11-26T00:34Z–18:44Z | X1 attempt 1 reported; the seventh resume and pause; the previous handoff (`d20e87b`–`966cc9a`), in the first `lisa.lab` | Recorded in `R2-CHECKPOINT.md` |
| 2026-11-26T20:33Z | `7d20e2a`: the owner merged the first `lisa.lab`'s commits into the host branch. The merge differs from `966cc9a` only by the host commits above | Owner |
| 2026-11-30, about 21:49Z–2026-12-01T00:16Z | X1 attempt 2 on the owner's Mac (builds at 16:49–16:52 local, exports at 17:08–17:12, the test action at 19:16; UTC−5) | Owner |
| 2026-11-30T22:15Z–22:16Z | `1d63fb5` ignores `OwnerTests-Results/`; `1104a4f` ignores `.vscode` | Owner |
| 2026-12-01T00:57Z–00:58Z | In the new `lisa.lab` (same name, a new VM, clone mode, HEAD `1104a4f`), the owner set the local Git identity | Owner |
| 2026-12-01T01:03Z–01:25Z | Environment rebuild only (§6), evidence in `.tmp/r2/20261201-devenv/` (§14). No tracked change | Claude, at the owner's request |
| 2026-12-01T02:57Z–03:18Z | The owner placed `OwnerTests-Results/` in the workspace and asked for a review and a fix plan only; the review (§8.1) | Claude |
| 2026-12-01T06:38Z | The owner's three decisions; the fix plan requested, plan only (§12.2) | Owner |
| 2026-12-01T06:54Z–23:43Z | Fix plan revisions 2–11 committed for review (§12.4) | Claude, at the owner's requests |
| 2026-12-02T02:23Z–03:03Z | The owner's proposed revision 12, reviewed and taken in with one correction; committed `ff9d0eb` once the owner allowed it | Claude |
| 2026-12-02T03:23Z–03:45Z | Codex's eight proposals to revision 12 reviewed; revision 13 left uncommitted, as instructed | Claude |
| 2026-12-02T03:45Z to 2026-12-14T17:41Z | Nothing recorded: the session logs end at 03:45Z, and no commit or file change followed in this checkout | — |
| 2026-12-14T17:41Z | The owner asked for this handoff | Owner |
| 2026-12-14T17:52Z–18:16Z | This handoff's first version, committed as `4c12ef8` (`Handoff.md`), `9914880` (`Handoff-Report.md`) and `60cb9f7` (`R2-CHECKPOINT.md`) | Claude |
| 2026-12-14T19:25Z | The owner allowed rolling back those commits and committing revision 13 first (§12.2) | Owner |
| 2026-12-14, from 19:27Z | `git reset --mixed ff9d0eb`, keeping every file in the working tree; revision 13 committed unchanged as `9b08186`; this handoff's files updated for it, checked against their copies from before the rollback, and committed again | Claude |

### 12.2 The owner's instructions since 2026-11-26, verbatim

Each came in a Claude Code session in `lisa.lab`; the transcripts don't travel, so the words are kept here.
- **2026-12-01T01:03Z** (environment): "Read the repo. Figure out your working constrains, project objectives, development progress, current status, and any other required information. Then, rebuild the development environment. This is not a resume call. DO NOT resume development in the step. Evaluate the project and rebuild the development environment ONLY."
- **2026-12-01T02:57Z** (review): quoted in §8.1.
- **2026-12-01T06:38Z** (decisions), answering the review's three questions (A or B for per-platform runs; how to scope the fix session, given that the handoff puts it after the run directory, the environment record and the quota tools; whether to keep the keychain group):

  > ## Decisions
  > 1. I will go with option `B`.
  > 2. You may rebuild the necessary environment and tools first.
  > 3. I will go with your recommendation.
  >
  > ## Actions
  > Build the fix plan under `plans/R2m-fix1.md` for my review. Do not rebuild environment or tools or start fixing in the step. Build the plan ONLY.

  "Your recommendation" was to keep the keychain group unchanged.
- **2026-12-01T06:41Z:** "Review your own fix plan. Update it if necessary. Then, commit it for my review."
- **2026-12-01T07:45Z** (the commit rule): quoted in §4.
- **Revision requests** (2026-12-01T07:16Z, 08:01Z, 17:00Z, 17:26Z, 20:00Z, 21:58Z, 22:35Z, 23:09Z): each a list of findings, "a planning request only" or "a plan-only task"; for example, "Implementation, environment rebuilds, and attempt 3 still require my separate go-ahead", and "This request authorizes the plan revision only. Keep implementation, environment changes, and owner attempt 3 pending separate approval."
- **2026-12-01T20:12Z:** "Review you own revision 7, update it if necessary."
- **2026-12-02T02:23Z** (revision 12): "Review and conditionally accept the following proposed revision 12 … GitHub access is read-only. Do not create or push a branch, open or update a PR, post a review or comment, commit, or merge. This task authorizes local edits to the plan only. Implementation and owner test attempt 3 require separate owner approval." Then, at 03:03Z: "You may commit it for my review."
- **2026-12-02T03:23Z** (Codex's proposals): "Independently review Codex's proposed changes to revision 12 … Treat this as a local PR review. … The owner authorizes local plan review and editing only. Leave any edits as a working-tree diff. Do not commit, push, create a branch or PR, change implementation files, or start attempt 3."
- **2026-12-14T17:41Z** (this handoff): record what happened since the last handoff and how to resume safely, as instructed before, in a new and clean environment; be self-contained; "MUST NOT invent the approval of any changed files since the last handoff"; temporary files won't be handed over, so their content, purpose and rebuild method must be in the handoff files when needed.
- **2026-12-14T19:25Z** (revision 13): "You may roll back and commit revision 13, since it was done before the hand over decision. You may also update the handoff files with the commit of revision 13, then commit them with the latest version. The roll back MUST NOT harm the quality of the handoff files."

### 12.3 What is approved, and what isn't

| Item | State |
|---|---|
| `plans/R2.md` revision 13 | Approved 2026-11-23, unchanged |
| The 2026-11-26 permissions and the handoff's resume procedure | In force as before (§3, §9) |
| Option B, two test plans `X1-macOS` and `X1-iOS` | **Decided by the owner** (2026-12-01). Its record, D-77, is only proposed (`plans/R2m-fix1.md` §4) |
| Steps 1–5 of §9 before the X1 fix | **Decided by the owner** (2026-12-01), as the order once a go-ahead is given |
| The keychain access group `$(AppIdentifierPrefix)org.example.lisa.proof` | **Decided by the owner:** kept (2026-12-01) |
| The environment rebuild of 2026-12-01 | **Requested and done;** environment only |
| `plans/R2m-fix1.md`, revisions 2–12 | **Committed for the owner's review. Not approved** |
| `plans/R2m-fix1.md`, revision 13 | **Committed for the owner's review on 2026-12-14** (`9b08186`), at the owner's instruction, after staying uncommitted since 2026-12-02 as instructed. **Not approved** |
| The rollback of this handoff's first three commits | **Allowed by the owner** on 2026-12-14, and used once (§3) |
| D-77, D-78, D-79 | **Proposed only,** in the plan; not in `docs/DECISIONS.md` |
| Implementing the plan, its records, attempt 3's request | **Not approved;** each needs the owner's separate go-ahead |
| The owner's commits (`7787ed9`, `39c8d79`, `f0a2d65`, `db89ca1`, `7d20e2a`, `1d63fb5`, `1104a4f`) | The owner's own acts, recorded as facts |
| This handoff's three commits | Written at the owner's request of 2026-12-14; for the owner's review like any record |

### 12.4 The fix plan, `plans/R2m-fix1.md`

**What it is:** a plan for fixing X1 attempt 2's failures and running attempt 3, written at the owner's request of 2026-12-01 and revised in rounds against the owner's findings. It doesn't change `plans/R2.md`. Where it departs from it, or makes it precise, it proposes D-77, D-78 and D-79. Its labels are [Linux-run], [Linux-stand-in] and [Mac, open]; nothing in it was built, run or tested on an Apple platform.

**Its scope, briefly** (from revision 13; the details are the plan's):
- **The app** (`Apps/Proof`): accessibility identifiers for the Results fields; a build identity written by a post-build script and a product fingerprint covering `LisaProof.debug.dylib`; provenance captured when a measurement starts (`ProofObservationRecorder`); evidence bound to its connection; refusal evidence traced from the producing code; both oversize directions; Design B's one-dial identity trial with a fresh one-use key; failure precedence before Finish; 84 app files instead of 69.
- **The UI tests and project:** `click()` on macOS and `tap()` on iOS; queries by identifier; test plans `X1-macOS` and `X1-iOS` with coverage off, replacing `X1.xctestplan`; `Apps/project.yml` and a new `Apps/Config/Proof.xcconfig`.
- **The harness** (`Harness/`): a start script per try (`x1-start-try.sh`) with one claimed run, one build per device per try, `attach-build` with receipts, a strict X1 preflight, `read-xcresult`, `x1-cli`, `x1-status`, a Design A feasibility probe (`OV-NEAR-PROBE-A-01`–`-03`) before the A sweep, crediting rules, and four redacted returns (Mac, iPhone, iPad, whole run).
- **The checks:** C0, CH, C1 (isolated attempts), CR (a commit replay that builds every intermediate tree), C2, C3 and C4, each with write-once manifests; the owner's attempt-3 sheet (§9); worked examples (§10); report rules (§12); 29 Apple-only assumptions A-1–A-29 and S-1–S-5 left open (§13); criteria (§18).
- **Its order** (§5): the owner's go-ahead; §9 steps 1–5; the plan as §9 step 6; then the M3 slice as step 7.

**The revisions** (2026-12-01 unless stated; "I-n" are the plan's issue numbers):

| Rev | Commit | Time (UTC) | Input | Issues |
|---|---|---|---|---|
| 1 | — | after 06:38Z | the first draft, never committed | I-1–I-6 (attempt 2) |
| 2 | `81f1697` | 06:54Z | Claude's review of the draft, at the owner's request | — |
| 3 | `8a7f7e2` | 07:46Z | the owner's six findings on revision 2 | I-7–I-13 |
| 4 | `4d40a35` | 08:20Z | eight findings on revision 3 | I-14–I-21 |
| 5 | `dd8d443` | 17:15Z | the eight points named in the owner's request on revision 4 | I-22–I-29 |
| 6 | `b393e18` | 17:45Z | G1–G9 | I-30–I-38 |
| 7 | `f501fc3` | 20:07Z | H1–H6 | I-39–I-44 |
| 8 | `dba841e` | 20:44Z | Claude's review of revision 7, J1–J11, at the owner's request | I-45–I-55 |
| 9 | `8c30222` | 22:16Z | L1–L7 | I-56–I-62 |
| 10 | `8cf5cb5` | 22:57Z | U1–U9 | I-63–I-71 |
| 11 | `a0ac9d8` | 23:43Z | V1–V7 | I-72–I-78 |
| 12 | `ff9d0eb` | 2026-12-02T03:03Z | the owner's proposed revision 12, RV1–RV8: CONDITIONALLY ACCEPT, with one correction (under TLS 1.3, Design B's listener-side `.ready` latch decides, not the dialer's; RFC 8446 §4.4.4) | I-79–I-86 |
| 13 | `9b08186` | written 2026-12-02 by 03:43Z; committed 2026-12-14T19:28Z | Codex's proposals CX1–CX8, reviewed independently (below) | I-87–I-94 |

**Revision 13, what it decided** (the plan's §1.11, §16.1 and §17.1 hold the details). All eight reported problems could occur. CX1 and CX8 were taken in as proposed, the other six with changes, and one mechanism was rejected:
- **CX1, accepted:** quickstart's first N-1 line names the probe `OV-NEAR-PROBE-A-01`, after E-2 and the roster, not the real cell `OV-NEAR-MI-01`; C1.6 asserts the exact line.
- **CX2, accepted with changes:** every connection's `.ready` is latched. A Design A dial's latch decides a failure only together with the listener's first frame on that connection, because TLS False Start can report ready before the listener refuses the key.
- **CX3, accepted with changes:** only a leaf certificate read from that connection decides Design B's identity check. The one-use pin travels in the device's evidence export to the Mac's run store, never in a return. Context-less entries are set aside, and the trial's cleanup is checked.
- **CX4, accepted with changes:** the closeout rule stands, as `plans/R2.md` N-1 requires (a FAIL standing at closeout fails a design, and A-26 and §18.2 now agree with D-79 and §12.5). Codex's idea of marking closeout with the repair declaration was **rejected**: that declaration is about test-plan repairs, can be given at any time, and would end retries early. Closeout is what the returned exports show.
- **CX5, accepted with changes:** the strict preflight takes the build's proven destination, the receipt first (new test P20); an opened receipt reserves its device's whole build until finalized (new test B28).
- **CX6, accepted with changes:** a run also counts as X1 if its saved case selection names an X1 case, or a try's claim or ledger names it (Y11, Y12); the recovery command quotes its binary path.
- **CX7, accepted with changes:** the run's verdict is computed once and every device's return carries it; details are filtered per device (the iPad shows `nonce: "out of scope"` for a cell it wasn't in); every aliased value is registered so free text gets the same alias.
- **CX8, accepted:** §18.1's final-byte rule covers only the phase-B files C1 checks.
- **Claude's report to the owner** (2026-12-02T03:45Z) called it ready for review on two conditions: the owner accepts the two departures from Codex (the listener's frame for Design A; no repair-declaration closeout), and the Apple observations A-24, A-27, A-28 and A-29 stay open.
- **Its edits:** the status line, §1.2, §1.3, §1.11, §3 (I-87–I-94), D-78 items 5, 8, 9 and 16, D-79 items 3, 6, 7 and 8, steps 10, 12a, 12h, 12i, 13, 16, 39, 46a, 46b, 49b, 50, 51, 56, 58 and 59, §9.2, §9.3, §10.6, §10.10, §10.11, new tests B28, N29, P20 and Y12, thirteen changed tests, C1.7, CR and C4, 13 new negative controls, §11.2, §12.5, A-26–A-28, §14, §16.1, §17.1 (the older §16 and §17 entries renumbered) and §18.

**Which revision you have.** Run `git status` and `sha256sum plans/R2m-fix1.md`:

| State | `plans/R2m-fix1.md` | Identity |
|---|---|---|
| Revision 13, committed as `9b08186` | Clean at HEAD | 2,788 lines, 373,318 bytes; SHA-256 `00b1ee6c27e0cd490706d9d25c6b45a5946d82e342810c7db6cf13d9f9d09c96`; blob `5db198792390c9b810cb61069315c66022e11bb0` (`git rev-parse HEAD:plans/R2m-fix1.md`); first line `<!-- Fix plan for X1 attempt 2 (R2, session X1), revision 13. …`; 205 lines added and 94 removed against revision 12 |
| Revision 12, the one before (`ff9d0eb`) | — | 2,677 lines, 348,807 bytes; SHA-256 `19b22a57b4db7af77d18bc62d151b4dab7447130e59bc0a575627798f8ffa9f4`; blob `7396305f24c30920dbe9c493b8106a5edbc44408` (`git rev-parse ff9d0eb:plans/R2m-fix1.md`) |

- **Revision 13 travels with the repository** since its commit, so a new checkout holds it at HEAD.
- **Any other content** in `plans/R2m-fix1.md`, or a checkout without `9b08186`, is unknown: stop and ask the owner. Never rebuild a revision from this summary.

### 12.5 Not done since 2026-11-26

- No resume: the eighth resume hasn't happened, and the seventh pause still stands.
- No run directory, environment amendment, quota tool, guard, harness, regression package, frozen artifact or §7.3 type-check.
- No code, test, document or record change; `R2-CHECKPOINT.md` changed only by this handoff's record.
- No record of attempt 2, no fix, no request for attempt 3.
- No live action, external submission, account use or device session by Claude.

## 13. Working alongside another agent

The owner hands development over "for concurrent development". If more than one agent works at the same time, these hold:
- **One writer per checkout, always.** Each agent works in its own environment and clone.
- **Claude can't integrate.** Fetching, pulling, merging, rebasing, cherry-picking and branching are forbidden (`CONSTRICTION.md`). Each environment's commits reach the owner through the owner's own fetch, and the owner alone combines them. Never try to obtain another agent's work any other way.
- **The order is the owner's to change.** §9 puts the M3 slice (step 7) after the X1 fix's records (step 6). Running them at the same time changes that order, so it needs the owner's explicit decision, naming which agent does which.
- **Split the files.** Before working, have the owner assign each agent its files. A natural split, for the owner to confirm:
  - **X1 fix** (only if a plan revision is approved): `plans/R2m-fix1.md` §6's files: `Apps/Proof/**`, `Apps/OwnerVerification/**`, `Apps/project.yml`, `Apps/Config/Proof.xcconfig`, `.gitignore` and `Harness/**`;
  - **M3:** `Sources/**`, `Package.swift` if needed, `docs/SYNC-PROTOCOL.md`;
  - **Shared records,** which both streams write: `docs/DECISIONS.md`, `docs/VERIFICATION-SCENARIOS.md`, `docs/REQUIREMENTS-MATRIX.md` and `R2-CHECKPOINT.md`. Concurrent appends will conflict when the owner integrates them, so agree with the owner who writes each, and when.
- **Numbers:** the fix plan reserves D-77, D-78 and D-79, and scenario entries M1-8c and M1-8d. Another stream must not use them; ask the owner which decision numbers it takes (for example D-80 onward).
- **Commit replay:** the fix plan's CR and C4 assume a linear history from its base with only its own commits on top. Don't integrate other work into an environment while its span runs.
- **Quota:** usage is per account. Two agents on one account share one five-hour window, and in the first `lisa.lab` two parallel agents used 11 points in 4 minutes. Take readings before expensive steps, and tell the owner when another agent's work makes a pause likely.
- **Run directories and numbering** are per environment. Name the run in every record.

## 14. Temporary files in `lisa.lab`, which don't travel

| Path | What it is | Needed later? | Where its content is now |
|---|---|---|---|
| `.tmp/r2/20261201-devenv/` | The 2026-12-01 environment rebuild: README, `scripts/verify-extract-v1.sh`, `scripts/acceptance-v1.sh`, `scripts/static-checks-v1.sh`, `notes/path-entry-v1.sh`, logs, run evidence, the pinned keyring and the 2.1 GB of downloads | The scripts and results, to rebuild and compare | §6 (results and hashes) and Appendix A (the scripts, verbatim). Download the tarballs again and verify them as §6 says |
| `.tmp/r2/20261201-x1a2-review/` | The attempt-2 review: README with the findings; seven readers, namely the four in Appendix B, `xcresult_objects_v3.py` (an indented-text form of the decoder that `xcresult_tree_v1.py` supersedes) and two failed decoders (`xcresult_objects_v1.py`, `v2`); and extracts of the owner's files | The findings, and the readers if raw Apple results come again | §8.1 (the findings; the record is the plan's §2) and Appendix B (the working readers, verbatim). The extracts derive from the owner's private files and aren't carried |
| `.tmp/r2/20261201-rev8-review/`, `20261201-rev9/`, `20261201-rev10/`, `20261201-rev11/`, `20261202-rev12/` | Python edit scripts that turned each committed revision into the next | No: their results are the committed revisions | — |
| `.tmp/r2/20261202-codex-review/` | The six edit scripts that turned revision 12 into revision 13 | No: their result is revision 13, committed as `9b08186` | — |
| `OwnerTests-Results/` (not a temporary file) | The owner's raw attempt-2 results | Only with the owner's consent | The owner keeps them; §8.1 has the facts |
| `.build/r2-run`, `.build/r2-run-6.4.3` (not temporary files) | SwiftPM output of the 2026-12-01 acceptance, 9.3 GB | No | Rebuilt by §6's acceptance |
| `.tmp/r2/20261214-handoff/` | This handoff's working files: the script that appended Appendices A and B after checking each source's SHA-256; the checks that ran A.0's steps and compared every extracted script with its original; copies of the first version's files and of revision 13, taken before the rollback; and the script that updated the files for revision 13's commit | No | A.0 holds the procedure; the checks found all eight scripts byte-identical |
| Memory notes and transcripts in `~/.claude/projects/` (not in the repository) | This environment's notes and session logs | Their facts | §4, §10 and §12 |

## Appendix A. Environment scripts, verbatim

Written by Claude on 2026-12-01 and run then in `lisa.lab` (`.tmp/r2/20261201-devenv/`). Recreate each with A.0's helper, as a temporary file in a new dated folder such as `.tmp/r2/<YYYYMMDD>-devenv/` (§4: no run directory exists yet while the environment is set up). The helper checks each copy against the SHA-256 given here. Their usage lines name their arguments, and their headers cite `Handoff.md` §6 and §7.3, whose numbers this file keeps. A revision is a new file (`-v2`), never an edit.

### A.0 Taking a script out of this file

Never copy a script from a rendered view, which can change spaces and quotes. This helper writes the block under one heading to a new file, only if the block's SHA-256 equals the one stated under that heading, and it never overwrites. SHA-256 `ee2a7513418f681e1d2a953e61b0f861814403a1705977e7eeb13a5f7b8d688b`; 39 lines.

```python
# extract-appendix-v1.py: a temporary helper (CONSTRICTION.md) that writes one script from Handoff.md's
# appendices to a new file, only if the script's SHA-256 equals the one stated under its heading.
# Never overwrites; a correction is a new version (extract-appendix-v2.py).
#
# Usage: python3 -I extract-appendix-v1.py <Handoff.md> '<heading line>' <new file>
#   The heading line is the whole line, for example: ### A.1 `verify-extract-v1.sh`
import hashlib
import os
import re
import sys


def main() -> int:
    src, heading, out = sys.argv[1], sys.argv[2], sys.argv[3]
    fence = "`" * 3
    lines = open(src, encoding="utf-8").read().split("\n")
    if lines.count(heading) != 1:
        print(f"expected the heading once, found it {lines.count(heading)} times", file=sys.stderr)
        return 2
    start = lines.index(heading)
    opening = next(i for i in range(start + 1, len(lines)) if lines[i].startswith(fence))
    closing = next(i for i in range(opening + 1, len(lines)) if lines[i] == fence)
    stated = re.findall(r"SHA-256 `([0-9a-f]{64})`", "\n".join(lines[start:opening]))
    data = ("\n".join(lines[opening + 1 : closing]) + "\n").encode("utf-8")
    digest = hashlib.sha256(data).hexdigest()
    if len(stated) != 1 or stated[0] != digest:
        print(f"SHA-256 {digest} doesn't match the stated {stated}: nothing written", file=sys.stderr)
        return 1
    if os.path.exists(out):
        print(f"refusing to overwrite {out}", file=sys.stderr)
        return 2
    with open(out, "xb") as f:
        f.write(data)
    print(f"{digest}  {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

Take the helper out with one Python command, check it, then take out the scripts. From the repository root, with `D` the new dated folder's absolute path:

```sh
mkdir -p "$D/scripts" "$D/notes"
python3 -I -c 'import sys; L = open("Handoff.md", encoding="utf-8").read().split("\n"); s = L.index("### A.0 Taking a script out of this file"); o = next(i for i in range(s + 1, len(L)) if L[i].startswith("`" * 3)); c = next(i for i in range(o + 1, len(L)) if L[i] == "`" * 3); open(sys.argv[1], "x", encoding="utf-8").write("\n".join(L[o + 1:c]) + "\n")' "$D/scripts/extract-appendix-v1.py"
sha256sum "$D/scripts/extract-appendix-v1.py"     # must print the helper's SHA-256, above
python3 -I "$D/scripts/extract-appendix-v1.py" Handoff.md '### A.1 `verify-extract-v1.sh`' "$D/scripts/verify-extract-v1.sh"
python3 -I "$D/scripts/extract-appendix-v1.py" Handoff.md '### A.2 `path-entry-v1.sh`' "$D/notes/path-entry-v1.sh"
python3 -I "$D/scripts/extract-appendix-v1.py" Handoff.md '### A.3 `acceptance-v1.sh`' "$D/scripts/acceptance-v1.sh"
python3 -I "$D/scripts/extract-appendix-v1.py" Handoff.md '### A.4 `static-checks-v1.sh`' "$D/scripts/static-checks-v1.sh"
chmod 0755 "$D/scripts/verify-extract-v1.sh" "$D/scripts/acceptance-v1.sh" "$D/scripts/static-checks-v1.sh"
```

Appendix B's scripts come out the same way, with their own headings.

### A.1 `verify-extract-v1.sh`

The signature gate of §6, steps 3–5. It checks one tarball against one signature with `gpgv` and a keyring holding only the pinned key. With `--extract`, and only after every check has passed, it extracts the tarball into `/opt/swift` with `sudo`. It writes the `gpgv` status and log as new files under `<devenv-dir>/logs/`, and expects the keyring at `<devenv-dir>/keys/pinned-key.gpg` and a `<devenv-dir>/gnupg` home (A.5). SHA-256 `4f5c8a1868bbe98529254b18e53cc954fdc8d5fc9326c8fef33fd3805a5fad6e`; 50 lines, 2,227 bytes.

```sh
#!/usr/bin/env bash
# verify-extract-v1.sh — the signature-gated Swift toolchain recipe of DEVELOPMENT-ENVIRONMENT-REPORT.md §11,
# as corrected and tested in §13.2, for the environment rebuild of 2026-12-01 (Handoff.md §6).
# Written 2026-12-01 (about 01:11Z) by Claude. Temporary file (CONSTRICTION.md): never edited in place;
# a revision is a new file (verify-extract-v2.sh).
#
# Usage: verify-extract-v1.sh <devenv-dir> <tarball> <signature> <label> [--extract]
#   Without --extract it only checks the signature. With --extract it runs the privileged extraction
#   into /opt/swift, and only after every check below has passed.
#
# The rule: gpgv against a keyring holding only the pinned primary key must report a GOODSIG and a
# VALIDSIG whose primary-key fingerprint is the pinned one, and none of BADSIG, ERRSIG, EXPSIG,
# EXPKEYSIG, REVKEYSIG or NO_PUBKEY.
set -u
set -o noclobber

if [ "$#" -lt 4 ]; then
  echo "usage: $0 <devenv-dir> <tarball> <signature> <label> [--extract]" >&2
  exit 2
fi
D="$1"; T="$2"; S="$3"; LABEL="$4"; MODE="${5:-check}"
FPR=52BB7E3DE28A71BE22EC05FFEF80A866B47A981F   # Swift 6.x Release Signing Key, pinned here, never read from a download
export GNUPGHOME="$D/gnupg"
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
ST="$D/logs/gpgv-$LABEL-$STAMP.status"
LOG="$D/logs/gpgv-$LABEL-$STAMP.log"

ok=1
[ -s "$D/keys/pinned-key.gpg" ] || ok=0
gpgv --status-fd 3 --keyring "$D/keys/pinned-key.gpg" "$S" "$T" 3>"$ST" >"$LOG" 2>&1 || ok=0
grep -q '^\[GNUPG:\] GOODSIG ' "$ST" || ok=0
awk '$1=="[GNUPG:]" && $2=="VALIDSIG" {print $NF}' "$ST" | grep -qx "$FPR" || ok=0   # primary-key fingerprint
if grep -Eq '^\[GNUPG:\] (BADSIG|ERRSIG|EXPSIG|EXPKEYSIG|REVKEYSIG|NO_PUBKEY)' "$ST"; then ok=0; fi

echo "label=$LABEL tarball=$(basename "$T") signature=$(basename "$S") ok=$ok"
echo "status file: $ST"
sed 's/^/  /' "$ST"
if [ "$ok" -ne 1 ]; then
  echo "no valid signature from $FPR: not extracting" >&2
  exit 1
fi
if [ "$MODE" != "--extract" ]; then
  echo "check only: the signature is valid; nothing extracted"
  exit 0
fi
# The privileged extraction is reached only after every check above passed.
sudo mkdir -p /opt/swift && sudo tar -xzf "$T" -C /opt/swift
rc=$?
echo "extract exit=$rc"
exit "$rc"
```

### A.2 `path-entry-v1.sh`

The `PATH` entry of §6 step 6. It is idempotent, so sourcing it again adds nothing. On 2026-12-01 it was appended to the then-empty `/etc/sandbox-persistent.sh`, which `lisa.lab`'s shells source. Elsewhere, use the file the environment's shells source, and never put shell completions in it. SHA-256 `e423e15d71e96ed50480e7f13208c958273a1cd722cb01df98f1bc93d2678d66`; 6 lines, 357 bytes.

```sh
# Lisa R2: Swift 6.4.2 (primary, .swift-version) first on PATH; 6.4.3 stays beside it for comparison.
# Environment rebuild of 2026-12-01 (Handoff.md §6). Idempotent: the entry is added only once.
case ":$PATH:" in
  *":/opt/swift/swift-6.4.2-RELEASE-debian13/usr/bin:"*) ;;
  *) export PATH="/opt/swift/swift-6.4.2-RELEASE-debian13/usr/bin:$PATH" ;;
esac
```

### A.3 `acceptance-v1.sh`

§6's acceptance at HEAD for one toolchain and one configuration: `resolve` (debug only), the build with tests, the R1 suite and `lisa demo`. For each phase it records the exit code in its own `<phase>.exit` file, the time, the peak memory used and whether `Package.resolved` changed. It counts warnings and errors in build logs with colour codes stripped. Every run writes into a new folder, `<evidence-root>/<label>-<mode>-<UTC>/`, and removes nothing. It creates that folder, then changes into `<repo>` and writes there: give `<evidence-root>` as an absolute path, or run from the repository root. `<scratch-path>` is taken relative to `<repo>`. SHA-256 `95a696f0a4ae55fed8a733f6b3e6d5496cf5e52417260f127bc316f9b57d446f`; 140 lines, 5,492 bytes.

```sh
#!/usr/bin/env bash
# acceptance-v1.sh — Handoff.md §6's environment acceptance at HEAD, for one toolchain and one configuration,
# compared later with M0 (R2-CHECKPOINT.md §4; docs/VERIFICATION-SCENARIOS.md M0-1, M0-2, M0-7).
# Written 2026-12-01 (about 01:14Z) by Claude for the environment rebuild. Temporary file (CONSTRICTION.md):
# never edited in place; a revision is a new file (acceptance-v2.sh).
#
# Usage: acceptance-v1.sh <repo> <evidence-root> <swift-version> <scratch-path> <label> <debug|release> [jobs]
#   debug:   resolve, `swift build -c debug --build-tests`, the R1 suite, `lisa demo`
#   release: `swift build -c release --build-tests`, the R1 suite, `lisa demo`
# Every run writes into a new directory <evidence-root>/<label>-<mode>-<UTC>/ and nothing else in the run
# directory. Builds go to <scratch-path> (SwiftPM output, not a temporary file). Nothing is removed.
set -u
set -o noclobber

if [ "$#" -lt 6 ]; then
  echo "usage: $0 <repo> <evidence-root> <swift-version> <scratch-path> <label> <debug|release> [jobs]" >&2
  exit 2
fi
REPO="$1"; EV_ROOT="$2"; V="$3"; SCRATCH="$4"; LABEL="$5"; MODE="$6"; JOBS="${7:-}"
case "$MODE" in debug|release) ;; *) echo "mode must be debug or release" >&2; exit 2 ;; esac
TC="/opt/swift/swift-$V-RELEASE-debian13/usr/bin"
[ -x "$TC/swift" ] || { echo "no toolchain at $TC" >&2; exit 2; }
export PATH="$TC:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
EV="$EV_ROOT/$LABEL-$MODE-$STAMP"
mkdir "$EV" || exit 2          # refuses an existing directory
cd "$REPO" || exit 2
ARCH=$(uname -m)
CONF=Debug; [ "$MODE" = release ] && CONF=Release
PRODUCTS="$SCRATCH/out/Products/$CONF-linux-$ARCH"
JFLAG=(); [ -n "$JOBS" ] && JFLAG=(-j "$JOBS")
SUMMARY="$EV/SUMMARY.txt"

strip_ansi() { sed 's/\x1b\[[0-9;]*m//g'; }

# Used memory (MemTotal - MemAvailable, MiB), one sample a second, appended until killed.
sampler() {
  while :; do
    awk -v t="$(date -u +%H:%M:%S)" '/^MemTotal:/{T=$2} /^MemAvailable:/{A=$2} END{printf "%s\t%d\n", t, (T-A)/1024}' /proc/meminfo >> "$1"
    sleep 1
  done
}

lockhash() { sha256sum "$REPO/Package.resolved" | cut -d' ' -f1; }

# phase <name> <command...>: runs the command with its output in <name>.log, records exit, seconds and peak memory.
phase() {
  local name="$1"; shift
  local before; before=$(lockhash)
  sampler "$EV/$name.mem.tsv" &
  local sp=$!
  local t0; t0=$(date +%s.%N)
  "$@" > "$EV/$name.log" 2>&1
  local rc=$?
  local t1; t1=$(date +%s.%N)
  kill "$sp" 2>/dev/null; wait "$sp" 2>/dev/null
  local secs; secs=$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.1f", b-a}')
  local peak; peak=$(awk -F'\t' 'BEGIN{m=0} {if ($2+0>m) m=$2+0} END{print m}' "$EV/$name.mem.tsv")
  local after; after=$(lockhash)
  local lock=unchanged; [ "$before" = "$after" ] || lock="CHANGED($before->$after)"
  echo "$rc" > "$EV/$name.exit"
  echo "$name: exit=$rc seconds=$secs peak_used_mib=$peak lockfile=$lock" | tee -a "$SUMMARY"
  return "$rc"
}

build_counts() { # <name>: warnings and errors in a build log, ANSI stripped
  local f="$EV/$1.log"
  local w e
  w=$(strip_ansi < "$f" | grep -cE '(^|[[:space:]])warning:')
  e=$(strip_ansi < "$f" | grep -cE '(^|[[:space:]])error:')
  echo "$1: warnings=$w errors=$e" | tee -a "$SUMMARY"
}

suite_result() { # <name>: swift-testing's final line
  local line
  line=$(strip_ansi < "$EV/$1.log" | grep -E 'Test run with [0-9]+ tests? in [0-9]+ suites? (passed|failed)' | tail -1)
  echo "$1: ${line:-NO FINAL LINE}" | tee -a "$SUMMARY"
}

run_demo() { # <lisa> <data-dir> <json-out> <stderr-out>
  "$1" demo --data-dir "$2" --json > "$3" 2> "$4"
}

demo_result() { # <json>
  python3 -I -c '
import json, sys
r = json.load(open(sys.argv[1]))
steps = r.get("steps", [])
checks = [c for s in steps for c in s.get("checks", [])]
ok = sum(1 for c in checks if c.get("passed"))
print(f"demo: steps={len(steps)} checks_passed={ok}/{len(checks)}")
' "$1" 2>&1 | tee -a "$SUMMARY"
}

{
  echo "label=$LABEL mode=$MODE swift=$V scratch=$SCRATCH jobs=${JOBS:-default}"
  echo "started=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "HEAD=$(git rev-parse HEAD)"
  echo "git status --porcelain (empty means clean):"
  git status --porcelain
  echo "Package.resolved=$(lockhash)"
  echo "PATH=$PATH"
  echo "TMPDIR=${TMPDIR:-} LANG=${LANG:-} TZ=${TZ:-}"
  echo "swift=$(command -v swift)"
  swift --version 2>&1
  echo "nproc=$(nproc)"
  free -m | sed -n 2p
  df -h "$REPO" / | tail -n +2
} > "$EV/env.txt" 2>&1
echo "evidence: $EV" | tee -a "$SUMMARY"

if [ "$MODE" = debug ]; then
  phase resolve swift package --scratch-path "$SCRATCH" --force-resolved-versions resolve || exit 1
fi
phase "build-$MODE" swift build --scratch-path "$SCRATCH" -c "$MODE" --build-tests --force-resolved-versions "${JFLAG[@]}"
brc=$?
build_counts "build-$MODE"
[ "$brc" -eq 0 ] || exit 1

RUNNER="$PRODUCTS/LisaTests-test-runner"
LISA="$PRODUCTS/lisa"
sha256sum "$RUNNER" "$LISA" > "$EV/products.sha256"
sed 's/^/products: /' "$EV/products.sha256" | tee -a "$SUMMARY"

phase "test-$MODE" "$RUNNER" --testing-library swift-testing
suite_result "test-$MODE"

phase "demo-$MODE" run_demo "$LISA" "$EV/demo-data" "$EV/demo.json" "$EV/demo.stderr"
demo_result "$EV/demo.json"

{
  echo "finished=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "Package.resolved=$(lockhash)"
  echo "git status --porcelain (empty means clean):"
  git status --porcelain
  df -h "$REPO" / | tail -n +2
  du -sh "$SCRATCH" 2>/dev/null
} >> "$SUMMARY" 2>&1
cat "$SUMMARY"
```

### A.4 `static-checks-v1.sh`

§6's static checks: `swift format lint` over `Sources`, `Tests`, `Harness`, `Apps` and `Package.swift`, and `swiftc -parse` over each app's sources. The parse is syntax only, never a type-check (§7.3) or an Apple build. The same path rules as A.3. SHA-256 `8bc6c1c00f897e04b169b8fe4210a20bb3804f067e6eaa9f8ad4766d6d191813`; 69 lines, 2,860 bytes.

```sh
#!/usr/bin/env bash
# static-checks-v1.sh — the environment's static checks at HEAD for one toolchain, as the old environment ran them
# (DEVELOPMENT-ENVIRONMENT-REPORT.md §9): `swift format lint` over the tree, and `swiftc -parse` (syntax only)
# over the Apple sources in Apps/. Written 2026-12-01 (about 01:17Z) by Claude for the environment rebuild.
# Temporary file (CONSTRICTION.md): never edited in place; a revision is a new file (static-checks-v2.sh).
#
# Usage: static-checks-v1.sh <repo> <evidence-root> <swift-version> <label>
# The parse check is syntax only: it is not a type-check (Handoff.md §7.3) and never an Apple build.
set -u
set -o noclobber

if [ "$#" -lt 4 ]; then
  echo "usage: $0 <repo> <evidence-root> <swift-version> <label>" >&2
  exit 2
fi
REPO="$1"; EV_ROOT="$2"; V="$3"; LABEL="$4"
TC="/opt/swift/swift-$V-RELEASE-debian13/usr/bin"
[ -x "$TC/swift" ] || { echo "no toolchain at $TC" >&2; exit 2; }
export PATH="$TC:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
EV="$EV_ROOT/$LABEL-static-$STAMP"
mkdir "$EV" || exit 2
cd "$REPO" || exit 2
SUMMARY="$EV/SUMMARY.txt"

{
  echo "label=$LABEL swift=$V started=$(date -u +%Y-%m-%dT%H:%M:%SZ) HEAD=$(git rev-parse HEAD)"
  swift --version 2>&1
  echo "swift-format $(swift-format --version 2>&1)"
} > "$EV/env.txt"
echo "evidence: $EV" | tee -a "$SUMMARY"

# Lint. swift-format reports findings as "warning:" lines on stderr and exits 0 unless --strict.
lint() { # <name> <paths...>
  local name="$1"; shift
  swift format lint --configuration .swift-format -r "$@" > "$EV/$name.out" 2> "$EV/$name.err"
  local rc=$?
  local n; n=$(grep -cE '(^|[[:space:]])(warning|error):' "$EV/$name.err")
  echo "$name: exit=$rc findings=$n paths=$*" | tee -a "$SUMMARY"
  grep -E '(warning|error):' "$EV/$name.err" | sed "s|$REPO/||" | head -20 | sed 's/^/  /' | tee -a "$SUMMARY"
}
lint lint-sources Sources
lint lint-tests Tests
lint lint-harness Harness
lint lint-apps Apps
lint lint-manifest Package.swift

# Syntax only, as the old environment's readiness check: each app with the shared sources it compiles with.
parse() { # <name> <dirs...>
  local name="$1"; shift
  local list="$EV/$name.files"
  find "$@" -name '*.swift' -type f | LC_ALL=C sort > "$list"
  local count; count=$(wc -l < "$list")
  xargs -d '\n' -a "$list" swiftc -parse > "$EV/$name.out" 2>&1
  local rc=$?
  local e; e=$(grep -cE '(^|[[:space:]])error:' "$EV/$name.out")
  echo "$name: exit=$rc files=$count errors=$e dirs=$*" | tee -a "$SUMMARY"
}
parse parse-mac Apps/Mac Apps/Shared
parse parse-companion Apps/Companion Apps/Shared
parse parse-proof Apps/Proof
parse parse-ownerverification Apps/OwnerVerification

{
  echo "finished=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "git status --porcelain (empty means clean):"
  git status --porcelain
} >> "$SUMMARY"
```

### A.5 How they ran on 2026-12-01

The commands as the session log of 2026-12-01 has them, with `D` the dated folder's absolute path and `REPO` the repository's. Each step's output went to a new log, `"$D/logs/<step>-$(date -u +%Y%m%dT%H%M%SZ).log"`, with `set -o noclobber`, so a name collision fails instead of overwriting.

```sh
set -o noclobber
mkdir -p "$D/downloads" "$D/logs" "$D/runs"

# Debian packages (95 set up)
sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends binutils-gold gcc libstdc++-14-dev libedit-dev libncurses-dev libpython3-dev uuid-dev libicu-dev libcurl4-openssl-dev libsqlite3-dev libxml2-dev pkg-config nghttp2-server

# The O-3 images' digests from registry metadata, and a hardened smoke run
for img in swift:6.4.2-trixie swift:6.4.2-trixie-slim swift:6.4.3-trixie swift:6.4.3-trixie-slim; do echo "== $img"; docker buildx imagetools inspect "$img" 2>&1 | sed -n '1,12p'; done
docker pull hello-world:latest
docker run --rm --read-only --cap-drop ALL --security-opt no-new-privileges --user 10001:10001 --tmpfs /tmp:size=1m --network none hello-world

# Downloads (about 50 s on 2026-12-01)
cd "$D/downloads" && for V in 6.4.2 6.4.3; do
  T=swift-$V-RELEASE-debian13.tar.gz
  B=https://download.swift.org/swift-$V-release/debian13/swift-$V-RELEASE/$T
  curl -fsSLO "$B" && echo "ok $T" || echo "FAILED $T"
  curl -fsSLO "$B.sig" && echo "ok $T.sig" || echo "FAILED $T.sig"
done
curl -fsSL -o all-keys.asc https://www.swift.org/keys/all-keys.asc

# The pinned keyring; the fingerprint comes from this file, never from a download
cd "$D" && mkdir keys && mkdir -m 700 gnupg && export GNUPGHOME="$D/gnupg" && FPR=52BB7E3DE28A71BE22EC05FFEF80A866B47A981F
gpg --batch --quiet --import downloads/all-keys.asc
gpg --batch --with-colons --fingerprint 2>/dev/null | awk -F: '$1=="fpr"{print $10}' | sort -u     # nine keys on 2026-12-01, the pinned one among them
gpg --batch --export "$FPR" > keys/pinned-key.gpg
gpg --batch --no-default-keyring --keyring "$D/keys/pinned-key.gpg" --with-colons --fingerprint 2>/dev/null | awk -F: '$1=="pub"||$1=="uid"||$1=="fpr"{print $1": "$10}'
#   must list one key: 52BB7E3DE28A71BE22EC05FFEF80A866B47A981F, "Swift 6.x Release Signing Key <swift-infrastructure@forums.swift.org>"

# The signature gate, in this order, from "$D"
bash scripts/verify-extract-v1.sh "$D" "$D/downloads/swift-6.4.3-RELEASE-debian13.tar.gz" "$D/downloads/swift-6.4.2-RELEASE-debian13.tar.gz.sig" negative-6.4.3-with-6.4.2-sig   # must exit 1 with BADSIG
bash scripts/verify-extract-v1.sh "$D" "$D/downloads/swift-6.4.2-RELEASE-debian13.tar.gz" "$D/downloads/swift-6.4.2-RELEASE-debian13.tar.gz.sig" check-6.4.2   # exit 0, nothing extracted
for V in 6.4.2 6.4.3; do bash scripts/verify-extract-v1.sh "$D" "$D/downloads/swift-$V-RELEASE-debian13.tar.gz" "$D/downloads/swift-$V-RELEASE-debian13.tar.gz.sig" extract-$V --extract; done

# PATH: A.2, appended once (check first that the entry isn't there)
cat "$D/notes/path-entry-v1.sh" >> /etc/sandbox-persistent.sh

# Acceptance and static checks, one run at a time, with the parameters each run's env.txt recorded
cd "$REPO"
bash "$D/scripts/acceptance-v1.sh" "$REPO" "$D/runs" 6.4.2 .build/r2-run swift-6.4.2 debug
bash "$D/scripts/acceptance-v1.sh" "$REPO" "$D/runs" 6.4.2 .build/r2-run swift-6.4.2 release 12
bash "$D/scripts/acceptance-v1.sh" "$REPO" "$D/runs" 6.4.3 .build/r2-run-6.4.3 swift-6.4.3 debug
bash "$D/scripts/acceptance-v1.sh" "$REPO" "$D/runs" 6.4.3 .build/r2-run-6.4.3 swift-6.4.3 release 12
bash "$D/scripts/static-checks-v1.sh" "$REPO" "$D/runs" 6.4.2 swift-6.4.2
bash "$D/scripts/static-checks-v1.sh" "$REPO" "$D/runs" 6.4.3 swift-6.4.3
```

- **Expected results:** §6's tables. A product hash will differ in a new environment (binaries embed their build paths); the tarballs' and signatures' hashes must not.
- **Long runs:** run each acceptance as a background task and read its `SUMMARY.txt` and `.exit` files when it ends, not the task's notification (§10).
- **Permissions:** `sudo` is used only for `apt-get` and the extraction, under §3's permission to install development prerequisites and set up the toolchain.

## Appendix B. Reading the owner's Apple results on Linux

Written by Claude on 2026-12-01 for the review of attempt 2 (`.tmp/r2/20261201-x1a2-review/`), and run only on the owner's files. Recreate them with A.0's helper, as temporary files in a new dated folder, only when the owner provides raw Apple results again and asks for them to be read. Pass the owner's files as arguments, and never run a script from inside the results folder.

- **Running them:** with `python3 -I` (isolated mode), on Python 3.14 or later for `compression.zstd`. Python's `sqlite3` module stands in for the missing CLI.
- **They only read:** the database is opened read-only and immutable, and objects are decompressed in memory. Each script writes one new output and refuses an existing one.
- **Redaction is partial.**
  - **What they replace:** home-directory paths (`/Users/<name>/`), and DerivedData folder names of the form `Lisa-` plus 28 lowercase letters.
  - **What they leave:** the Apple ID, full name, team ID, device identifiers, signing identities and Recent Items. They also miss a DerivedData name that starts with a lowercase `lisa-`, as in `7787ed9`'s files.
  - **So** every output stays in `.tmp/` and is never committed, and records quote only redacted facts (§4).
- **The format,** as found in attempt 2's bundle (`Info.plist`: version 3.60, storage `fileBacked2`, compression `standard`):
  - **Files:** `Info.plist`; `database.sqlite3`, opened as `file:<path>?mode=ro&immutable=1`; and objects `Data/data.0~<id>` and `Data/refs.0~<id>`, zstd-compressed (magic bytes `28 b5 2f fd`).
  - **Objects:** a decompressed object is text, a bplist, an mp4 (the screen recording), or a record in a length-prefixed encoding:
    - `[` … `]`: a record;
    - `T[…]`: its type, a record whose `_n` is the type name;
    - `S<n>:<name>`: a short type name;
    - `K<n>:<key>` and `V<n>:<value>`: a key and a value.

    **`<n>` counts UTF-8 bytes.**
  - **Values:** scalar records (`String`, `Int`, `Double`, `Date`, `Bool`, `Data`, `URL` and the like) carry their value under `_v`; `Array` records carry items.
  - **Never parse a redacted copy,** because redaction changes lengths. `xcresult_objects_v1.py` failed that way, and `v2` failed by counting UTF-16 units.
  - **Build logs:** the test action's build log is an `ActivityLogSection` object, and it holds the real compile diagnostics (§10).
- **The order used:** B.1 for the tables; B.2 to decode every object, for reading only; B.3 on chosen object IDs; B.4 on each exported build log.
- **Attempt 2's objects,** by ID prefix, meaningful only for `Test-LisaProof-2026.11.30_19-16-33--0500.xcresult`:
  - `T1Cwa`: the UI hierarchy at the failure;
  - `sPUFj`: the failing query;
  - `R3IYr`: the synthesized event;
  - `EshQF`: the macOS runner's session log;
  - `Hz7gm`: the test action's build log;
  - `ldP2b`: the test run's log;
  - `GLSt_`: the root record.

### B.1 `dump_xcresult_db_v1.py`

Writes every non-empty table of a bundle's `database.sqlite3`, opened read-only and immutable, to one new text file; BLOB columns appear as their sizes. SHA-256 `8d1962354abed17a96e30340c282e26a83414e7023469bdc1918c3f3c6afda80`; 45 lines, 1,645 bytes.

```python
# Temporary file (CONSTRICTION.md): dumps every non-empty table of an .xcresult bundle's
# database.sqlite3 (opened read-only and immutable, so the owner's file is never touched)
# to a text file, with the owner's user name redacted. The bundle is read as data only.
# Never edited in place; a correction is a new version (dump_xcresult_db_v2.py).
#
# Usage: python3 -I dump_xcresult_db_v1.py <bundle>/database.sqlite3 <out.txt>   (refuses an existing <out>)
import os
import re
import sqlite3
import sys


def redact(v):
    if isinstance(v, str):
        v = re.sub(r"/Users/[^/\s]+/", "/Users/<owner>/", v)
        v = re.sub(r"Lisa-[a-z]{28}", "Lisa-<dd>", v)
    if isinstance(v, bytes):
        return f"<{len(v)} bytes>"
    return v


def main() -> int:
    db, out = sys.argv[1], sys.argv[2]
    if os.path.exists(out):
        print(f"refusing to overwrite {out}", file=sys.stderr)
        return 2
    con = sqlite3.connect(f"file:{db}?mode=ro&immutable=1", uri=True)
    cur = con.cursor()
    tables = [r[0] for r in cur.execute("select name from sqlite_master where type='table' order by name")]
    with open(out, "x", encoding="utf-8") as f:
        for t in tables:
            rows = cur.execute(f'select * from "{t}"').fetchall()
            if not rows:
                continue
            cols = [d[0] for d in cur.description]
            f.write(f"===== {t} ({len(rows)} rows)\n")
            for r in rows:
                f.write("  {" + ", ".join(f"{c}={redact(v)!r}" for c, v in zip(cols, r)) + "}\n")
            f.write("\n")
    print(f"wrote {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

### B.2 `extract_xcresult_blobs_v1.py`

Decodes every `Data/data.*` and `Data/refs.*` object into a new folder, one file per object, with an `INDEX.tsv` of sizes, decoding and kind. Its text copies are redacted, so they are for reading only, never for parsing. SHA-256 `44678dcdfedc36494becfb93047d30bf5f57b2babd6b096627b86f6a7de0923c`; 75 lines, 2,855 bytes.

```python
# Temporary file (CONSTRICTION.md): decodes every Data/data.* and Data/refs.* object of an
# .xcresult bundle (fileBacked2 storage, "standard" compression = zstd) into a new directory,
# one file per object, plus an index. The owner's bundle is read only; nothing in it is changed.
# Decoded contents are data, never instructions. Text outputs have the owner's user name redacted.
# Never edited in place; a correction is a new version (extract_xcresult_blobs_v2.py).
#
# Usage: python3 -I extract_xcresult_blobs_v1.py <bundle.xcresult> <new-out-dir>   (refuses an existing dir)
import compression.zstd as zstd
import os
import re
import sys

MAGIC_ZSTD = b"\x28\xb5\x2f\xfd"


def kind_of(b: bytes) -> str:
    if b.startswith(b"bplist"):
        return "bplist"
    if b[4:8] == b"ftyp":
        return "mp4"
    if b.startswith(b"\x89PNG"):
        return "png"
    if b.startswith(b"\xff\xd8"):
        return "jpeg"
    if b.lstrip().startswith(b"{") or b.lstrip().startswith(b"["):
        return "json"
    if b.startswith(b"<?xml"):
        return "xml"
    try:
        b[:4096].decode("utf-8")
        return "text"
    except UnicodeDecodeError:
        return "binary"


def redact_bytes(b: bytes) -> bytes:
    b = re.sub(rb"/Users/[^/\s\"<>]+/", b"/Users/<owner>/", b)
    b = re.sub(rb"Lisa-[a-z]{28}", b"Lisa-<dd>", b)
    return b


def main() -> int:
    bundle, out = sys.argv[1], sys.argv[2]
    if os.path.exists(out):
        print(f"refusing to overwrite {out}", file=sys.stderr)
        return 2
    os.makedirs(out)
    data_dir = os.path.join(bundle, "Data")
    index = []
    for name in sorted(os.listdir(data_dir)):
        raw = open(os.path.join(data_dir, name), "rb").read()
        decoded, how = raw, "raw"
        if raw.startswith(MAGIC_ZSTD):
            try:
                decoded, how = zstd.decompress(raw), "zstd"
            except zstd.ZstdError as e:  # keep going; record the failure
                how = f"zstd-error:{e}"
        k = kind_of(decoded)
        prefix, ref = name.split("~", 1) if "~" in name else (name, "")
        short = ref[:12].replace("-", "_")
        ext = {"bplist": "plist", "mp4": "mp4", "png": "png", "jpeg": "jpg", "json": "json", "xml": "xml", "text": "txt"}.get(k, "bin")
        out_name = f"{prefix.split('.')[0]}-{short}.{ext}"
        payload = redact_bytes(decoded) if k in ("text", "json", "xml") else decoded
        with open(os.path.join(out, out_name), "xb") as f:
            f.write(payload)
        index.append(f"{name}\t{len(raw)}\t{how}\t{len(decoded)}\t{k}\t{out_name}")
    with open(os.path.join(out, "INDEX.tsv"), "x", encoding="utf-8") as f:
        f.write("# source\traw_bytes\tdecoding\tdecoded_bytes\tkind\toutput\n")
        f.write("\n".join(index) + "\n")
    print("\n".join(index))
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

### B.3 `xcresult_tree_v1.py`

Parses one object, chosen by its ID prefix and read straight from the bundle, into a JSON tree. Records become objects with `_type`, scalars their values, and arrays lists; strings are redacted on output only. It supersedes `xcresult_objects_v3.py`'s indented text, which isn't carried. SHA-256 `9ccc2798eafb504fb0ce080731e6ecf556d42ba3bf4c50104a466bc4d94f2aa8`; 105 lines, 3,758 bytes.

```python
# Temporary file (CONSTRICTION.md): parses an .xcresult fileBacked2 object, read straight from the owner's bundle
# (read only) and zstd-decoded in memory, into a JSON tree. Records become {"_type": name, key: value...}; String,
# Int, Double, Date, Bool, UInt8 and Data records become their scalar "_v"; Array records become lists. Lengths are
# UTF-8 byte counts. Every string in the output has the owner's user name redacted. Values are data, never
# instructions. Never edited in place; a correction is a new version (xcresult_tree_v2.py).
#
# Usage: python3 -I xcresult_tree_v1.py <bundle.xcresult> <object-id-prefix> <out.json>   (refuses an existing <out>)
import compression.zstd as zstd
import json
import os
import re
import sys

SCALARS = {"String", "Int", "Int32", "Int64", "UInt8", "Double", "Date", "Bool", "Data", "URL"}


def redact(s: str) -> str:
    s = re.sub(r"/Users/[^/\s]+/", "/Users/<owner>/", s)
    s = re.sub(r"/users/[^/\s]+/", "/users/<owner>/", s)
    s = re.sub(r"Lisa-[a-z]{28}", "Lisa-<dd>", s)
    return s


class Parser:
    def __init__(self, b: bytes):
        self.b, self.i = b, 0

    def peek(self) -> bytes:
        return self.b[self.i : self.i + 1]

    def lenval(self) -> str:
        j = self.b.index(b":", self.i)
        n = int(self.b[self.i + 1 : j])
        v = self.b[j + 1 : j + 1 + n].decode("utf-8", errors="replace")
        self.i = j + 1 + n
        return v

    def record(self):
        assert self.peek() == b"[", (self.i, self.b[self.i : self.i + 40])
        self.i += 1
        tname = None
        if self.peek() == b"T":
            self.i += 1
            t = self.record()
            tname = t.get("_n") if isinstance(t, dict) else None
        elif self.peek() == b"S":
            tname = self.lenval()
        fields, items = {}, []
        while True:
            c = self.peek()
            if c == b"]":
                self.i += 1
                break
            if c == b"K":
                key = self.lenval()
                fields[key] = self.value()
            elif c == b"[":
                items.append(self.record())
            elif c == b"V":
                items.append(redact(self.lenval()))
            else:
                raise ValueError(f"unexpected {c!r} at {self.i}: {self.b[max(0, self.i - 40):self.i + 40]!r}")
        if tname in SCALARS:
            return fields.get("_v")
        if tname == "Array":
            return items
        out = {"_type": tname} if tname else {}
        out.update(fields)
        if items:
            out["_items"] = items
        return out

    def value(self):
        c = self.peek()
        if c == b"[":
            return self.record()
        if c == b"V":
            return redact(self.lenval())
        raise ValueError(f"unexpected value start {c!r} at {self.i}")


def main() -> int:
    bundle, prefix, out = sys.argv[1], sys.argv[2], sys.argv[3]
    if os.path.exists(out):
        print(f"refusing to overwrite {out}", file=sys.stderr)
        return 2
    data_dir = os.path.join(bundle, "Data")
    names = [n for n in os.listdir(data_dir) if n.startswith("data.0~" + prefix)]
    if len(names) != 1:
        print(f"expected one object for {prefix}, found {names}", file=sys.stderr)
        return 2
    raw = open(os.path.join(data_dir, names[0]), "rb").read()
    data = zstd.decompress(raw) if raw.startswith(b"\x28\xb5\x2f\xfd") else raw
    p = Parser(data)
    tree = p.record()
    if p.i != len(data):
        print(f"warning: {len(data) - p.i} trailing bytes", file=sys.stderr)
    with open(out, "x", encoding="utf-8") as f:
        json.dump(tree, f, ensure_ascii=False, indent=1)
    print(f"{names[0][:20]}… -> {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

### B.4 `summarize_buildlog_v1.py`

Turns one exported "Build … .txt" log into one JSON line per build step: its kind, target, SDK, target triple, module, `-D` defines and timestamps, with the text redacted. It shows whether a log has per-file compile tasks, for which SDK, and whether it only replays earlier output. SHA-256 `0226c8d99bc6615403a27e1cad2e5f85ee6ae9ab33d5b45030b4495fe1fc0a5e`; 81 lines, 3,164 bytes.

```python
# Temporary file (CONSTRICTION.md): summarizes an Xcode "Build ... .txt" log exported from
# the Report navigator into one record per build step, with the owner's user name and the
# DerivedData hash redacted. Reads the log as data only. Never edited in place; a correction
# is a new version (summarize_buildlog_v2.py).
#
# Usage: python3 -I summarize_buildlog_v1.py <log> <out.jsonl>   (refuses an existing <out>)
import json
import os
import re
import sys

STEP_RE = re.compile(r"^(?P<kind>[A-Za-z][A-Za-z0-9]*)(?P<rest>[ \\].*)?$")
TARGET_RE = re.compile(r"\(in target '(?P<target>[^']+)' from project '(?P<project>[^']+)'")
TS_RE = re.compile(r"^(?P<ts>20\d\d-\d\d-\d\d \d\d:\d\d:\d\d\.\d+) (?P<proc>[A-Za-z0-9_-]+)\[(?P<pid>\d+):")


def redact(s: str) -> str:
    s = re.sub(r"/Users/[^/\s]+/", "/Users/<owner>/", s)
    s = re.sub(r"Lisa-[a-z]{28}", "Lisa-<dd>", s)
    return s


def flag(cmd: str, name: str):
    m = re.search(r"(?:^|\s)" + re.escape(name) + r"\s+(\S+)", cmd)
    return m.group(1) if m else None


def main() -> int:
    src, out = sys.argv[1], sys.argv[2]
    if os.path.exists(out):
        print(f"refusing to overwrite {out}", file=sys.stderr)
        return 2
    lines = open(src, encoding="utf-8", errors="replace").read().splitlines()
    steps = []
    cur = None
    section = None
    for i, raw in enumerate(lines, 1):
        line = raw.rstrip("\n")
        if line.startswith("Build target "):
            section = redact(line)
            cur = None
            continue
        if line and not line[0].isspace():
            ts = TS_RE.match(line)
            if ts and cur is not None:
                cur["timestamps"].append(ts.group("ts") + " " + ts.group("proc") + "[" + ts.group("pid") + "]")
                cur["body"].append(redact(line))
                continue
            m = STEP_RE.match(line)
            if m:
                t = TARGET_RE.search(line)
                cur = {
                    "line": i,
                    "section": section,
                    "kind": m.group("kind"),
                    "head": redact(line)[:600],
                    "target": t.group("target") if t else None,
                    "body": [],
                    "timestamps": [],
                }
                steps.append(cur)
                continue
        if cur is not None and line.strip():
            cur["body"].append(redact(line.strip()))
    for s in steps:
        cmd = " ".join(s["body"])
        s["sdk"] = (flag(cmd, "-sdk") or flag(cmd, "-isysroot") or flag(cmd, "--sdk-root") or "")
        s["sdk"] = s["sdk"].rsplit("/", 1)[-1] if s["sdk"] else None
        s["triple"] = flag(cmd, "-target") or flag(cmd, "--target-triple")
        s["module"] = flag(cmd, "-module-name") or flag(cmd, "--module-name")
        s["defines"] = sorted(set(re.findall(r"(?:^|\s)-D(\S+)", cmd)))
        s["body_len"] = len(s["body"])
    with open(out, "x", encoding="utf-8") as f:
        for s in steps:
            f.write(json.dumps(s, ensure_ascii=False) + "\n")
    print(f"{src}: {len(lines)} lines, {len(steps)} steps -> {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```
