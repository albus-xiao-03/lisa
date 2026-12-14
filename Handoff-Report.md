<!-- Handoff report to the owner: Lisa R2 at the handoff of 2026-12-14, for development by another agent in a new environment. -->
# Lisa R2 — Handoff report to the owner

**Prepared:** 2026-12-14, from about 17:52Z to 18:20Z, and revised at about 19:30Z after your instruction to commit revision 13 first (§2), by Claude, at your request of 17:41Z, in `lisa.lab` (the environment rebuilt on 2026-12-01). It replaces the report of 2026-11-26. The next agent's companion is `Handoff.md`, rewritten to stand on its own; the full record is still `R2-CHECKPOINT.md`.

## 1. Summary

- **R2 is still paused** at its seventh pause (quota, 2026-11-26T03:29Z). Nothing has resumed it. Since the last handoff:
  - **2026-12-01:** the development environment was rebuilt and accepted, as an environment-only task, not a resume;
  - **2026-11-30 to 2026-12-01:** you ran X1 attempt 2, and I reviewed the results (analysis only);
  - **2026-12-01 to 2026-12-02:** I drafted the fix plan `plans/R2m-fix1.md` through 13 revisions, each at your request.
- **Nothing changed since the last handoff is approved** (§5):
  - revisions 2–13 of the fix plan are committed for your review: revision 13 on 2026-12-14 at your instruction, after staying uncommitted since 2026-12-02 as you had asked;
  - D-77–D-79 exist only as proposals inside the plan.

  No code, test, record or harness changed.
- **This handoff is three commits,** on top of revision 13's commit `9b08186`:
  1. `Handoff.md`, rewritten and self-contained. It quotes your instructions since 2026-11-26, and carries the temporary scripts the next agent needs verbatim in its appendices.
  2. This report.
  3. A short `R2-CHECKPOINT.md` record.

  Their first version (`4c12ef8`, `9914880`, `60cb9f7`) was rolled back at your instruction, so that revision 13 comes first (§2).
- **Before you remove `lisa.lab`** (§2): fetch the commits. Revision 13 now travels with them.
- **For concurrent development** (§6): decide which agent does what and in which order, and how the files are split. Only you can combine their work.
- **No owner test is requested now.** X1 attempt 3 waits for an approved fix plan and its implementation.

## 2. Before you remove this environment

1. **Fetch the commits.** The sandbox is a clone-mode workspace, so its commits stay inside it until you fetch them.
   - **What it holds:** on top of `1104a4f`, the fix plan's 12 revision commits (`81f1697`–`9b08186`) and this handoff's three, minus whatever you fetched already.
   - **On your host:**

     ```sh
     git fetch sandbox-lisa.lab
     git log --oneline -5 sandbox-lisa.lab/feature/distributive   # this handoff's three commits, then 9b08186 (revision 13) and ff9d0eb
     git merge --ff-only sandbox-lisa.lab/feature/distributive    # with feature/distributive checked out
     ```

   - **Then** push to GitHub if you want them there. Claude never pushes, and the sandbox serves its Git daemon only while it runs.
   - **If you fetched between 18:16Z and the rollback at 19:27Z,** your `sandbox-lisa.lab/feature/distributive` held the first version (`4c12ef8`, `9914880`, `60cb9f7`), and the next fetch replaces it. If you merged it into your branch, `--ff-only` refuses the new commits, and moving your branch to them is yours to do.
2. **Revision 13 of `plans/R2m-fix1.md` is committed** as `9b08186`, before this handoff's commits, as you instructed today. It is my review of Codex's eight proposals to revision 12 (two taken in as proposed, six with changes, one mechanism rejected), written on 2026-12-02 and unchanged since. It is still a draft for your review.
   - **Its identity:** 2,788 lines, 373,318 bytes, SHA-256 `00b1ee6c27e0cd490706d9d25c6b45a5946d82e342810c7db6cf13d9f9d09c96`, blob `5db19879…`; 205 lines added and 94 removed against `ff9d0eb`.
   - **How:** `git reset --mixed ff9d0eb` took this handoff's first three commits off the branch and kept every file in the working tree. Then revision 13 was committed alone, and the handoff files, updated for it, were committed again.
   - **Quality:** each file was compared with its copy from before the rollback, and the only differences are the updates for revision 13's commit. The copies are in `.tmp/r2/20261214-handoff/before-rollback-v1/`.
3. **What stays behind** with the sandbox (`Handoff.md` carries what the next agent needs from it, in §14 and Appendices A and B):
   - `.tmp/`: the environment evidence of 2026-12-01, with 2.1 GB of downloads; the review's extracts; the plan revisions' edit scripts; and this handoff's working files;
   - `.build/`: 9.3 GB of build output;
   - your `OwnerTests-Results/`, which Git ignores. You keep the originals.
4. **Nothing to stop.** No guard, watchdog or quota tool runs here; R2's tools were never rebuilt after the move. `~/.claude/settings.json` is the sandbox's own. Apart from this session, only Claude Code's idle spare processes are running.

## 3. Repository status

| Item | State |
|---|---|
| Branch | `feature/distributive` |
| HEAD | This handoff's three commits (`Handoff.md`, this report, the `R2-CHECKPOINT.md` record) on `9b08186`, the fix plan's revision 13 |
| Tree | Clean. Ignored: `.tmp/`, `.build/`, `OwnerTests-Results/` |
| Last buildable checkpoint | `54c4699`, unchanged since 2026-11-26: debug build 0 warnings and 0 errors, R1 suite 376/66, M3 harness v50 15/15, regression package v30 passing all 29 targets with v35 and v47. No Swift source or package file has changed since |
| Environment acceptance, 2026-12-01 | At `1104a4f`, Linux only (`lisa.lab`, Debian 13, x86_64), Swift 6.4.2 and 6.4.3, debug and release: 0 warnings and 0 errors, 376/66, demo 30/30; lockfile unchanged. Never recorded in a tracked file: that is a resume step |
| Schema | Core store migrations up to v13 |
| Plans | `plans/R2.md` revision 13, approved, unchanged. `plans/R2m-fix1.md` revision 13, a draft |
| Lockfile | `Package.resolved` SHA-256 `f8463195…bc91e776` (swift-crypto 5.1.2, D-53) |

## 4. What happened since 2026-11-26

`Handoff.md` §12 has the full timeline, with your instructions quoted.
- **2026-11-25, on your Mac,** found in the history while preparing this handoff: a blocked X1 try at `dc86f0a`, committed in `7787ed9` and removed in `39c8d79`. `lisa-verify` built, but the preflight saw no signing identity and no device, and `xcodebuild test` exited 66 because `Lisa.xcodeproj` hadn't been generated. Nothing records it yet (§7).
- **2026-12-01T01:03Z–01:25Z, the environment rebuild** (`Handoff.md` §6):
  - both Swift toolchains through the signature gate, with a refused negative control first;
  - the acceptance above, the static checks and a hardened container run;
  - no tracked change, and nothing resumed.
- **2026-12-01T02:57Z–03:18Z, the review of attempt 2** (`Handoff.md` §8.1):
  - **What succeeded:** the macOS build, and a real iPhoneOS 27.2 compile of all 69 proof-app files inside the Mac test action. That is the first Apple-SDK confirmation of attempt 1's fix.
  - **Two separate smoke-test failures on My Mac:** test plan `X1` launched the iOS runner on the Mac (I-1), and `tap()` didn't open the Results tab (I-2, cause unconfirmed).
  - **Not device evidence:** the "iPhone" and "iPad" builds were iOS Simulator builds. No physical-device build, preflight, in-app E-2 check, N-1 or E-1 came back.
- **2026-12-01T06:38Z, your decisions:** option B (test plans `X1-macOS` and `X1-iOS`); the environment and tools first, when development resumes; and the keychain group kept as it is.
- **2026-12-01 to 2026-12-02:**
  - revisions 2–12 of the fix plan, each committed for your review;
  - revision 13, from Codex's proposals, left uncommitted as you asked, until you allowed its commit on 2026-12-14.
- **2026-12-02T03:45Z to 2026-12-14T17:41Z:** nothing. No session, commit or file change.
- **2026-12-14:** this handoff, first committed at 18:12Z–18:16Z. At your instruction of 19:25Z, those three commits were rolled back, revision 13 was committed first, and the handoff was committed again (§2).

## 5. What is approved, and what isn't

| Item | State |
|---|---|
| `plans/R2.md` revision 13; the permissions and resume procedure of 2026-11-26 | Approved earlier; in force |
| Option B; environment and tools first; the keychain group kept | Your decisions of 2026-12-01 |
| The environment rebuild of 2026-12-01 | Requested and done, environment only |
| `plans/R2m-fix1.md` revisions 2–12 | Committed for your review, **not approved** |
| `plans/R2m-fix1.md` revision 13 | Committed for your review on 2026-12-14 (`9b08186`), **not approved** |
| The rollback of the first three handoff commits | Allowed by you on 2026-12-14; used once, as `git reset --mixed ff9d0eb` |
| D-77, D-78, D-79; records M1-8c and M1-8d | Proposed in the plan only |
| Implementing the plan, its records, attempt 3's request, resuming M3 | **Not approved**; each needs your go-ahead |
| This handoff's three commits | Written at your request of 2026-12-14, for your review like any record |

`Handoff.md` states the same without exception, and tells the next agent not to start the fix plan without your approval of a named revision.

## 6. The new environment, and concurrent development

**What each agent's environment needs:**
- **The fetched repository,** which now includes revision 13.
- **Permissions:** the ones in force, as `Handoff.md` §3 lists them. Your 2026-11-26 permissions carry over: the toolchain recipe and prerequisites, a private container engine, dependency changes with records, quota monitoring, and D-61. Removing build output stays withdrawn. If an environment differs in a way they don't clearly cover, the agent will ask, for example another OS, a shared machine or no `sudo`.
- **Storage:** the 2026-12-01 rebuild used about 19 GB (2.1 GB of downloads, 7.2 GB for two toolchains, 9.3 GB of build output). Development adds more, and nothing is removed. Plan for 25–30 GB free beyond that, or tell the agent where space is limited.
- **A Git identity:** you set it with `git config --local` last time. Claude never runs `git config`.
- **Your explicit go-ahead,** naming its scope.

**What concurrent work needs you to decide** (`Handoff.md` §13):
1. **Who does what:** for example, one agent on the X1 fix (once you approve a plan revision) and one on M3's next slice (step 3c-i with 3b-iii).
2. **The order:** `Handoff.md` §9 puts the M3 slice after the X1 fix's records. Running both at once changes that order, and needs your decision.
3. **The split of files:**
   - **the X1 fix:** `Apps/Proof/**`, `Apps/OwnerVerification/**`, `Apps/project.yml`, `Apps/Config/Proof.xcconfig`, `.gitignore` and `Harness/**`;
   - **M3:** `Sources/**` and `docs/SYNC-PROTOCOL.md`;
   - **shared records,** which both streams would write: `docs/DECISIONS.md`, `docs/VERIFICATION-SCENARIOS.md`, `docs/REQUIREMENTS-MATRIX.md` and `R2-CHECKPOINT.md`. Say who writes them and when, because parallel appends will conflict when you combine the work.
4. **Numbers:** the fix plan reserves D-77–D-79 and scenario entries M1-8c and M1-8d. Give another stream its own range, for example D-80 onward.
5. **Integration:** the agents can't fetch, merge or branch (`CONSTRICTION.md`), so you combine their commits. The fix plan's commit replay assumes a linear history from its base.
6. **Quota:** agents on one account share one five-hour window. Two parallel agents once used 11 points in 4 minutes. Until a guard runs, every resume after a quota pause is yours to start.

## 7. Decisions waiting for you

1. **The fix plan:** approve a named revision, ask for changes, or set it aside. The record of attempt 2, the fix and attempt 3 all wait for it.
   - **Revision 13** is ready for review on two conditions, given in my report of 2026-12-02:
     - you accept its two departures from Codex: a Design A failure needs the listener's first message on that connection, and closeout isn't marked by the repair declaration;
     - A-24, A-27, A-28 and A-29 stay open until the Apple devices show them.
2. **Concurrency:** the order, the agents' roles, the file split and the numbers (§6).
3. **The blocked try of 2026-11-25:** record it with attempt 2's record (for example, as an environment failure before attempt 1), or leave it in the history only.
4. **Guard v3,** unchanged since 2026-11-26: accept a daemon-spawned session as part of a lineage, or keep resumes manual. Claude Code moved a running session to a new ID again on 2026-12-01.
5. **P-08,** only if N-1 selects Design B.
6. **Storage,** as above.

## 8. Notices

- **A stale list, corrected:**
  - `R2-CHECKPOINT.md` §11 item 2, and my 2026-11-26 report, listed two decisions as open: reopening the replica at 0 bytes free, and the build output.
  - Both were settled. §5 records the reopening as done (D-61, `33b0322`), and §7 records that the build-output permission of 2026-11-25 was withdrawn for the new environment on 2026-11-26.
  - This handoff's checkpoint record notes it, and `Handoff.md` §11 says so.
- **Your private data:**
  - **`OwnerTests-Results/`** holds your Apple ID, full name, team ID, device identifier and the Mac's Recent Items. It was never committed or quoted, and the handoff files cite only redacted facts.
  - **The review's extracts** are only partly redacted, so they stay in `.tmp/`.
  - **Your team ID** is in the tracked `Apps/Config/Signing.xcconfig`, from your own `db89ca1`. `.gitignore` already ignores `Apps/Config/Signing.local.xcconfig`, in case you meant it for that file. I haven't touched it.
  - **The 2026-11-25 try's files** in the history (`7787ed9`) hold your macOS account paths.
- **The appendices of `Handoff.md` contain scripts:**
  - **Appendix A:** the four environment scripts of 2026-12-01;
  - **Appendix B:** the four Linux readers of Xcode results;
  - **A.0:** a helper that extracts them byte for byte.

  They are there because you asked that needed temporary files travel inside the handoff files. They are neither harnesses nor tests. I ran the extraction steps as written, and all eight scripts came out identical to the originals.
- **Not verified anywhere yet:**
  - Apple device builds and behaviour, and the iOS smoke test;
  - N-1 and E-1;
  - live services;
  - arm64, a rootless engine and SELinux;
  - Fedora with Swift 6.3.2;
  - E-5.

  Every result above names the Linux sandbox it ran on.
- **No live action,** account use, device session or external submission happened, and none was requested.

## 9. What I did for this handoff, and what I didn't

- **Did:**
  - read the repository, its history, the temporary files, and the session logs of 2026-12-01 and 2026-12-02;
  - checked each fact the handoff files state against its source;
  - rewrote `Handoff.md`, with the temporary scripts and their extraction helper, and checked the extraction end to end;
  - wrote this report and the checkpoint record, and committed each file on its own.
- **My working files:** `.tmp/r2/20261214-handoff/`.
- **At your instruction of 19:25Z:** rolled back this handoff's first three commits (`git reset --mixed ff9d0eb`, keeping every file), committed revision 13 unchanged, updated the handoff files for it, and committed each again.
- **Didn't:**
  - resume, build, test, or change code, tests, documents or records beyond the checkpoint record;
  - change revision 13's content;
  - run `git config`, fetch or push.
