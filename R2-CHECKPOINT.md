<!-- Resumable R2 implementation checkpoint (plan §1, O-7). Updated at every milestone and before pauses. -->
# Lisa R2 — Implementation Checkpoint

Last updated: 2026-12-25, during M3, after the M3e3b commits.

## Position

- **Branch:** `feature/distributive`. The upstream is `origin/feature/distributive`. Nothing has been pushed in R2, and pushing is not authorized.
- **Baseline:** R1 at `21c547ef5be0b79c22fb3fd54d39651617ac88c9`.
  - Tree fingerprint: `b69f3f1b8b72f2d70dfcba74fd14494969997f792c7972e77c62d4cb3f716929`, 873 files.
  - `Package.resolved`: `9608e8e024c6cbe0ea3fc269c5d80dcba8235c585f852de0e0c046a1dab37494`, unchanged through M2.
- **Last formally tested revision:** `bc875b405ffadd07921d8500bbfd0e2e69390644`, M2's final regression from empty build directories.
  - Tree fingerprint `7a6b235595daf22e6fe47bd5e5af4b6445ec720d50fbe5abf9ee8d37cb374810`, 952 files.
  - Its last code commit is `fea29d69`; the commits between it and this revision change documentation and records only. M3's code commits follow this revision. Each M3 step's code was checked before its commits, as the entries below record, and M3's formal regression from empty build directories is due at its end.
- **Stage:** M0, M1 and M2 are complete, apart from the checks listed as not completed below. M3 (Core authority and enrollment) is in progress.
  - **Committed:** M3a, the Core ledger (R2-DEC-11); M3b, Core's writer, routing and projection (R2-DEC-12); M3b2, devices' plan-block, reminder and proposal actions at Core (R2-DEC-13); M3c1, member authentication and replication checkpoints in the ledger (R2-DEC-14); M3c2 and M3c3, client leaves on the TLS listener and Core's `/v2` member API (R2-DEC-15); M3c4, devices' HTTPS link to Core (R2-DEC-16); M3c5a, Core mode in the host (R2-DEC-17); M3c5b, `lisa core` status, devices and revocation (R2-DEC-18); M3d1, first-bootstrap enrollment in the Core ledger (R2-DEC-19); M3d2, the `/v2` enrollment routes (R2-DEC-20); M3d3, the owner's invitations and the never-seen review (R2-DEC-21); M3d4, the portable enrollment client (R2-DEC-22); M3d5a, introductions and pending owner decisions in Core's ledger (R2-DEC-23); M3d5b, the routes for introductions: the owner's list, approval, rejection and delegation, with their `lisa core` commands, the presenter's withdrawal, and 202 for a pending answer (R2-DEC-24); and M3d5c, the candidate's and the presenter's clients for introductions: the presenter's checks before it signs, the candidate's enrollment by an introduction with Core's pending answer and the owner's decision, refusals while Core holds no request, cancellation, and the presenter's withdrawal over its Core link (R2-DEC-25); M3e1, Core's signed backup and its verification: `lisa core backup` offline under the data directory's lock and outside it, with a manifest that binds what the copy holds, `lisa core verify-backup` from an anchor the owner holds, and R1's backup refused in Core mode (R2-DEC-26); M3e2a, restores held for review in the ledger and Core's APIs: schema 11's restores and coverage, the hold that checks the backup's cut, reserves a fresh epoch and closes what the backup carried, gates on every position, publication, compaction and authentication, every device route refused while Core is held, and the hold in the owner's status (R2-DEC-27); M3e2b, the offline Core restore and the host in held mode: `lisa core restore` of a verified backup under the data directory's lock, with a record that resumes the restore or abandons it, the held copy installed in place of the database it moves aside, refusals everywhere else while the record exists, and a host that opens a held Core in evidence-only mode (R2-DEC-28); and M3e3a, the review that releases a restore, in the ledger: schema 12, each restore's inventory of the dataset's other copies, the `lisa-fence:1:` request and the fence that a copy records in its own ledger, after which it never writes again, the signed tail and its statement verified against the restored history and installed with the review carried over or settled as a prefix, the owner's delivery settlement, the release on a complete fenced chain that confirms the reserved epoch, admission, and restores ordered as the database recorded them (R2-DEC-29); and M3e3b, the owner's offline review of a restore: `lisa core recovery` (the listing, copies and their fence requests, attestations, the inventory's confirmation, the settlement applied to R1's deliveries and reminders, tail imports that settle a prefix or install an extending tail through a staged install with a record that resumes or abandons it, and the release), `lisa core fence` at a copy, `lisa core admission`, and the host's refusal of a fenced copy, with guidance (R2-DEC-30).
  - **Next:** M3e4, the non-rewinding off-volume evidence journal, with the journal's last verified cut in a new manifest format (R2-DEC-26), then M3e5 and M3e6. Then M3f–M3h.
  - **M3 commits:**
    - M3a: `5d781a3d`–`c3410f0a` (`.tmp/r2/20261224-m3/commits/m3a-commits.log`).
    - M3b: `2ff926df`–`206667dc` (`.tmp/r2/20261224-m3/commits/m3b-commits.log`).
    - M3b2: `fc353dda`–`3e12d6fc` (`.tmp/r2/20261224-m3/commits/m3b2-commits.log`). Because each commit holds one file, `b08056f3` to `b5926eca` are not meant to build on their own: the LedgerDecision change needs the DomainProjection change, and the agenda projection needs the Package.swift dependencies. The verified state is `ba7bcf32`.
    - M3c1: `dcb6c596`–`10516f14` (`.tmp/r2/20261224-m3/commits/m3c1-commits.log`). The verified state is `544347b9`.
    - M3c2: `a1ce5339`–`39be5cab` (`.tmp/r2/20261224-m3/commits/m3c2-commits.log`). The verified state is `39be5cab`.
    - M3c3: `3ee07ed8`–`674e69f0` (`.tmp/r2/20261224-m3/commits/m3c3-commits.log`), with the docs for M3c2 and M3c3. The verified state is `075af69a`.
    - M3c4: `e11942ca`–`3e35837e` (`.tmp/r2/20261224-m3/commits/m3c4-commits.log`). The verified state is `61a6b190`.
    - M3c5a: `3b868c09`–`f88d001c` (`.tmp/r2/20261224-m3/commits/m3c5a-commits.log`). Because each commit holds one file, not every commit from `9b653bfc` to `e1bf3739` builds on its own: an initializer changes before its callers, and `HostCore.swift` needs the dependencies that `f9929b65` adds to Package.swift. The R1 suite also needs the example configuration of `3d14ccd1`. The verified state is `3d14ccd1`; the commits after it change documentation only.
    - M3c5b: `1fca330b`–`72e41410` (`.tmp/r2/20261224-m3/commits/m3c5b-commits.log` for the first 13, `m3c5b-commits-resume.log` for the rest). The first script stopped before its 14th commit because another Git process held `.git/index.lock`; the file was staged, nothing else changed, and a resume script committed it and the rest in the same order. Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one. The verified state is `cdbc11e9`; the commits after it change documentation only.
    - M3d1: `1eb3d5fe`–`8d3b1029` (`.tmp/r2/20261224-m3/commits/m3d1-commits.log`). Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one. The verified state is `115938b5`; the commits after it change documentation only.
    - M3d2: `ec35db72`–`962cc122` (`.tmp/r2/20261224-m3/commits/m3d2-commits.log`). Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one. The verified state is `3afb0b4a`; the commits after it change documentation only.
    - M3d3: `3bf3dcf5`–`51d45199` (`.tmp/r2/20261224-m3/commits/m3d3-commits.log`). Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one. The verified state is `85e2bd84`; the commits after it change documentation only.
    - M3d4: `90d18978`–`7fda6446` (`.tmp/r2/20261224-m3/commits/m3d4-commits.log`). Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one. The verified state is `3c593dd9`; the commits after it change documentation only.
    - M3d5a: `1d92c8de`–`8e9ec8a1` (`.tmp/r2/20261224-m3/commits/m3d5a-commits.log` for the first 12, `m3d5a-commits-resume.log` for the 13th). The script's 13th commit stopped because another Git process held `.git/index.lock`; `docs/DECISIONS.md` was staged, nothing else changed, and a resume script committed it once the lock was gone. Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one. The verified state is `ef2f49bb`; the commits after it change documentation only.
    - M3d5b: `a6e4adb2`–`29b1380c` (`.tmp/r2/20261224-m3/commits/m3d5b-commits.log` for the first 10, `m3d5b-commits-resume.log` for the last 4). The script's 11th commit stopped because another Git process created `.git/index.lock` after the script's wait for it; `docs/API.md` was staged, nothing else changed, and a resume script, which retries a commit refused on the lock, committed it and the rest in the same order. Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one, and `f9946d67`, the new command file, builds only with `a6845940`, which registers it. The verified state is `a6845940`; the commits after it change documentation only.
    - M3d5c: `00817bab`–`875cbf8e` (`.tmp/r2/20261224-m3/commits/m3d5c-commits.log`). Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one, and the commits before `d70a726b` do not build on their own: `00817bab` and `6c277b4f` change the record's initializer and the link's answer, which `DeviceEnrollment.swift` uses. The verified state is `d70a726b`; the commits after it change documentation only.
    - M3e1: `8b961222`–`3d5383c2` (`.tmp/r2/20261224-m3/commits/m3e1-commits.log` for the first 10, `m3e1-commits-resume.log` for the last 3). The script's 11th commit, `docs/OPERATIONS.md`, was refused because another Git process held `.git/index.lock` at that moment; the lock was gone when the script looked, so its retry took the refusal for another problem and stopped (log 1426). `docs/OPERATIONS.md` was staged and nothing else changed; a resume script, whose retry reads Git's refusal instead of the lock's presence, committed it and the two other docs in the same order (log 1427). Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one. The verified state is `7061239b`; the commits after it change documentation only.
    - M3e2a: `95a19bef`–`cef2e44b` (`.tmp/r2/20261224-m3/commits/m3e2a-commits.log`, log 1563). The script waited once for `.git/index.lock`, which another Git process held for a moment. Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one, and `0b65d174` (`LedgerRestore.swift`) and `d4351398` (`CoreLedger.swift`) each use the other's additions, so neither builds without the other. The verified state is `23fe5be9`; the commits after it change documentation only.
    - M3e2b: `8d34bdab`–`6d9af0ac` (`.tmp/r2/20261224-m3/commits/m3e2b-commits.log`, log 1692). Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one, and `8d34bdab` (`CoreRestore.swift`) and `18474dfd` (`CoreLedgerInspection.swift`) each use the other's additions, so neither builds without the other. The verified state is `042770f9`; the commits after it change documentation only.
    - M3e3a: `dfde24c9`–`60efa991` (`.tmp/r2/20261224-m3/commits/m3e3a-commits.log`, log 1934). Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one. `9960203b` (`CoreFence.swift`) uses `CoreCopyFence` from `d3109001` (`LedgerReview.swift`), which uses additions of `b36b2995` (`CoreLedger.swift`) and `00289eae` (`CoreTailImport.swift`), which use its own, and `b36b2995` adds a case of `CoreLedgerError` that `65a446fa` (`MemberRequests.swift`) handles, so the commits from `9960203b` to `65a446fa` do not build on their own. The verified state is `b761f0c6`; the commits after it change documentation only.
    - M3e3b: `33ca76ed`–`cc9b29f6` (`.tmp/r2/20261224-m3/commits/m3e3b-commits.log`, log 2035). Each commit holds one file, ordered so that additions come before their users; the intermediate commits were not built one by one, and `fe2975ac` (`HostCoreRestore.swift`) calls `refuseInterruptedCoreTail`, which `ee17ce2b` (`HostCoreRecovery.swift`) adds, so it does not build on its own. The verified state is `204b5437`; the commits after it change documentation only.
  - **M3b code at `206667dc`.** It was checked before its commits, with the code unchanged since: lint (log 66), the scratch suites (logs 67–72), the debug build with 0 warnings (log 73), the R1 suite of 376 tests in 66 suites (log 74) and the harness, 28 PASS (log 75). Logs are under `.tmp/r2/20261224-m3/logs/`.
  - **M3b2 code at `ba7bcf32`.** It was checked before its commits, with the code unchanged since:
    - lint (logs 126–127);
    - `authority-tests-08/`, 53 tests (logs 119–120);
    - mutation checks: 21 of 26 failed tests at once (logs 91–116), and each of the other five failed the test added for it (logs 121–125);
    - the debug build with 0 warnings (log 128);
    - the R1 suite of 376 tests in 66 suites (log 129);
    - the harness, 28 PASS (logs 130–131);
    - the ledger and engine suites, 35 and 33 tests (logs 132–135).
  - **M3c1 code at `544347b9`.** It was checked before its commits, with the code unchanged since:
    - `ledger-tests-03/`, 41 tests in 11 suites (logs 136–139);
    - mutation checks: each of 13 mutations failed a test, and every file was restored (logs 140–152);
    - lint (log 153), the debug build with 0 warnings (log 154) and the R1 suite of 376 tests in 66 suites (log 155);
    - the harness, 28 PASS (logs 156–157);
    - the authority and engine suites, 53 and 33 tests, rebuilt on the M3c1 source (logs 158–161).
  - **M3c2 code at `39be5cab`.** It was checked before its commits, with the code unchanged since:
    - `tls-tests-02/`, 6 tests over real TLS on loopback (logs 166–167). `tls-tests-01/` failed on two errors in its own checks (logs 164–165);
    - mutation checks: each of 3 mutations failed a test, and every file was restored (logs 168–170);
    - lint (log 171), the debug build with 0 warnings (log 172) and the R1 suite of 376 tests in 66 suites (log 173);
    - the harness, 28 PASS (logs 174–175), and `tls-tests-02/` rebuilt (logs 176–177).
  - **M3c3 code at `075af69a`.** It was checked before its commits, with the code unchanged since:
    - `router-tests-01/`, 18 tests in 4 suites on real Core databases (logs 180–183). Log 181 is an arithmetic overflow in the new transport documents, fixed before commit (R2-DEC-15);
    - mutation checks: each of 23 mutations failed a test, and every file was restored (logs 184–206);
    - lint (log 207), the debug build with 0 warnings (log 208) and the R1 suite of 376 tests in 66 suites (log 209);
    - the harness, 28 PASS (logs 210–211);
    - rebuilt on the final source: `router-tests-02/` (18 tests), `tls-tests-02/` (6), `ledger-tests-03/` (41), `authority-tests-08/` (53) and `ledger-engine-tests-03/` (33) (logs 212–221).
  - **M3c4 code at `61a6b190`.** It was checked before its commits, with the code unchanged since:
    - `link-tests-10/`, 19 tests in 4 suites: real engines and replicas syncing through Core's API over loopback TLS, with curl as the device's TLS client (logs 308–311). Earlier copies failed on faults in the tests and their tooling, each fixed in a new copy (R2-DEC-16);
    - mutation checks: each of 29 mutations failed a test, and every file was restored (logs 279–307 and 312). The first run, `mutations-08/` (logs 242–270), decided nothing for six mutations, because the test process crashed in Foundation;
    - lint (log 313), the debug build with 0 warnings (log 314) and the R1 suite of 376 tests in 66 suites (log 315);
    - the harness, 28 PASS (logs 316–317);
    - rebuilt on the final source: `link-tests-10/` (19 tests), `router-tests-02/` (18), `tls-tests-02/` (6), `ledger-tests-03/` (41), `authority-tests-08/` (53) and `ledger-engine-tests-03/` (33) (logs 318–329).
  - **M3c5a code at `3d14ccd1`.** It was checked before its commits, with the code unchanged since:
    - `host-core-tests-02/`, 33 tests, and `host-core-tests-03/`, 35 tests in 5 suites. Hosts open through `LisaHost.open` from configuration files that Lisa's loader reads, and serve on loopback TLS that asks for client certificates; devices are admitted directly in the ledger (logs 339–340 and 385–386). `host-core-tests-01/` did not compile, on a fault in its own code (log 338);
    - mutation checks: 42 of 44 mutations failed a test at once (`mutations-11/`, logs 341–384). The other two, and one added mutation, each failed a test added for it (`mutations-12/`, logs 387–389). Every file was restored;
    - lint (logs 331–332 and 390), the debug build with 0 warnings (logs 330, 333 and 391) and the R1 suite of 376 tests in 66 suites (logs 334–335 and 392). Log 334 failed one R1 check until `config.example.json5` documented the new `core` section;
    - the harness, 28 PASS (logs 336–337 and 393–394);
    - rebuilt on the final source: `host-core-tests-03/` (35 tests), `link-tests-10/` (19), `router-tests-02/` (18), `tls-tests-02/` (6), `ledger-tests-03/` (41), `authority-tests-08/` (53) and `ledger-engine-tests-03/` (33) (logs 395–408, `regression-m3c5a-01/run.sh`).
  - **M3c5b code at `cdbc11e9`.** It was checked before its commits, with the code unchanged since (`notes/m3c5b-committed-sources.sha256` equals the sources the last mutations and the regression ran on):
    - `core-admin-tests-05/` to `-07/`, 31, 35 and 35 tests in 5 suites: the owner listener over curl, the in-process transports, read-only inspection, and the `lisa` executable offline and against `lisa serve` as its own process (logs 430–431, 489–490 and 507–508). Earlier copies found two defects and three test errors, each fixed in a new copy (logs 417–429, R2-DEC-18);
    - mutation checks: `mutations-13/`, 50 of 53 failed a test; m32 survives as an equivalent, m49 did not compile and m53 changed nothing (logs 432–485). `mutations-14/`, 13 of 14 (logs 491–505); its survivor was one of three runs of the race mutation n01, which `mutations-15/` found in five runs of five against the 30-round test (logs 509–514). Every file was restored;
    - lint (logs 413, 427, 506 and 515), the debug build with 0 warnings (logs 486 and 516) and the R1 suite of 376 tests in 66 suites (logs 415 and 517);
    - the harness, 28 PASS (logs 518–519);
    - rebuilt on the final source: `core-admin-tests-07/` (35 tests), `host-core-tests-03/` (35), `link-tests-10/` (19), `router-tests-02/` (18), `tls-tests-02/` (6), `ledger-tests-03/` (41), `authority-tests-08/` (53) and `ledger-engine-tests-03/` (33) (logs 520–535, `regression-m3c5b-01/run.sh`).
  - **M3d1 code at `115938b5`.** It was checked before its commits, with the code unchanged since:
    - `enrollment-tests-04/` and `-05/`, 23 and 29 tests on real Core databases, in process (logs 545–546 and 595–596). Earlier copies found one product defect, fixed: the expiry sweep ran inside each operation's transaction, so a refusal rolled it back and a purged result stayed stored. They also found three test errors, each fixed in a new copy (logs 537–544, R2-DEC-19);
    - mutation checks: `mutations-16/`, 42 of 48 failed a test; q05 and x07 survive as defence in depth that no test reaches, and the other four each failed the test added for it in `mutations-17/` (logs 547–600). Every file was restored. They ran on the source before lint rewrapped four lines, which changed no behaviour (`notes/m3d1-rewrap-ledger-enrollment.diff`); the checks below ran on the committed source (`notes/m3d1-committed-sources.sha256`);
    - lint (logs 601–602; the first found four long lines), the debug build with 0 warnings (logs 540 and 603) and the R1 suite of 376 tests in 66 suites (log 604);
    - the harness, 28 PASS (logs 605 and 607; log 606 is a report command with a wrong option);
    - rebuilt on the final source: `enrollment-tests-05/` (29 tests), `ledger-tests-03/` (41), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `router-tests-02/` (18), `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-07/` (35) (logs 608–625, `regression-m3d1/run-suites.sh`).
  - **M3d2 code at `3afb0b4a`.** It was checked before its commits, with the code unchanged since (`notes/m3d2-committed-sources.sha256`):
    - `enrollment-routes-tests-02/`, 14 tests (15 cases): eleven in process, and three over loopback TLS on a host opened from its configuration file, with OpenSSL-made certificates and curl as the client (logs 630–631). The first copy did not compile, a test error (log 629);
    - mutation checks: `mutations-18/`, 28 of 29 failed a test; d02 survives as an equivalent, because the member route `receipts/lookup` has the same 64 KiB bound as the largest candidate route (logs 632–660). Every file was restored;
    - lint (logs 627–628 and 661; the first found one long line), the debug build with 0 warnings (logs 626 and 662) and the R1 suite of 376 tests in 66 suites (log 663);
    - the harness, 28 PASS (logs 664–665);
    - rebuilt on the final source: `enrollment-routes-tests-02/` (14 tests), `enrollment-tests-05/` (29), `ledger-tests-03/` (41), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `router-tests-02/` (18), `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-07/` (35) (logs 666–685, `regression-m3d2/run-suites.sh`).
  - **M3d3 code at `85e2bd84`.** It was checked before its commits, with the code unchanged since (`notes/m3d3-committed-sources.sha256`):
    - `core-invitations-tests-05/` and `-06/`, 19 and 20 tests in 5 suites: the ledger's first sightings and cancellations, the administration API, the host's transports and cycle, the owner listener over curl, and the `lisa` executable offline and against `lisa serve` (logs 704–705 and 757–758). Earlier copies found two test errors, each fixed in a new copy, and two untested paths found while planning the mutations (logs 697–703, R2-DEC-21);
    - mutation checks: `mutations-19/`, 46 of 48 failed a test (logs 707–755); its two survivors, a02 and a04, each failed the write-lock test that `-06/` added (`mutations-20/`, logs 759–761). Every file was restored;
    - lint (logs 687–688, 695 and 762; the first found seven findings), the debug build with 0 warnings (logs 686, 694, 696 and 763; logs 689 and 692 failed when the disk filled) and the R1 suite of 376 tests in 66 suites (log 764);
    - the harness, 28 PASS (logs 765–766);
    - rebuilt on the final source (logs 767–788, `regression-m3d3/run.sh`): `core-invitations-tests-06/` (20 tests), `enrollment-routes-tests-02/` (14), `enrollment-tests-05/` (29), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-07/` (35). `ledger-tests-03/` and `router-tests-02/` failed only where they compared table fingerprints across a member's first authentication, which now records its first sighting; `ledger-tests-04/` (41) and `router-tests-03/` (18) have each member authenticate once first, and pass (logs 789–792).
  - **M3d4 code at `3c593dd9`.** It was checked before its commits, with the code unchanged since (`notes/m3d4-committed-sources.sha256`):
    - `enrollment-client-tests-04/` to `-07/`, 31, 35, 38 and 40 tests: the client in process against Core's production `/v2` API over real Core databases, over loopback TLS against a host in Core mode with OpenSSL-made certificates and curl as the device's TLS client, and against `lisa serve` with the owner text that `lisa core invite` printed (logs 803–804, 807–810 and 877–879). Earlier copies found three test errors, each fixed in a new copy (logs 799–802). Planning the mutations found a product defect, fixed before `-05/`: a query's `binding_mismatch`, which Core also gives for a challenge it no longer knows, closed the attempt as used by another request; a second query now confirms it (log 805, R2-DEC-22);
    - mutation checks: `mutations-21/`, 63 of 65 failed a test (logs 811–876); r11 and r12 survive as defence in depth that no input reaches with the standard limits. `mutations-22/`: d49 failed the rotation test that `-07/` added (logs 880–881). Every file was restored;
    - lint (logs 794–795, 797–798, 806 and 882; the first found twelve findings, two of them Package.swift's earlier ones), the build with 0 warnings (logs 793, 796, 805, 877 and 883) and the R1 suite of 376 tests in 66 suites (log 884);
    - the harness, 28 PASS (logs 885–886, `harness-15/`);
    - rebuilt on the final source (logs 887–910, `regression-m3d4/run.sh`, driver log 911): `enrollment-client-tests-07/` (40 tests), `core-invitations-tests-06/` (20), `enrollment-routes-tests-02/` (14), `enrollment-tests-05/` (29), `ledger-tests-04/` (41), `router-tests-03/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-07/` (35).
  - **M3d5a code at `ef2f49bb`.** It was checked before its commits, with the code unchanged since (`notes/m3d5a-committed-sources.sha256`):
    - `introduction-tests-03/` and `-04/`, 48 and 51 tests in 7 suites: introductions, pending owner decisions, delegation, withdrawal, the candidate's queries, time, restart and races, against real Core databases with pairings built from the production pairing types (logs 918–919 and 994–995). Earlier copies found two test errors, each fixed in a new copy (logs 915–917). `enrollment-tests-06/`, 29 tests, follows the contract change (logs 920–921). Writing it found a product defect, fixed before its build: a tagged transport document that both lacked a field and carried a foreign one received a random code; fields are now checked in sorted order (R2-DEC-23);
    - mutation checks: `mutations-23/`, 61 of 69 failed a test (logs 924–993). Seven survivors lacked a test, which `-04/` adds, and each failed it (`mutations-24/`, logs 996–1003). The eighth, i51, is equivalent: every caller checks the state first. Every file was restored;
    - lint (logs 912–914, 922 and 1004; the first found one long line), the build with 0 warnings (logs 912, 923 and 1005) and the R1 suite of 376 tests in 66 suites (log 1006);
    - the harness, 28 PASS (logs 1007–1008, `harness-16/`);
    - rebuilt on the final source (logs 1009–1034, `regression-m3d5a/run.sh`, driver log 1035): `introduction-tests-04/` (51 tests), `enrollment-tests-06/` (29), `enrollment-client-tests-07/` (40), `enrollment-routes-tests-02/` (14), `ledger-tests-04/` (41), `router-tests-03/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-07/` (35). `core-invitations-tests-06/` failed only its schema 9 backfill test, which revoked a member at schema 8 and expected schema 9 to be the newest; `core-invitations-tests-07/` revokes after the migration and expects schema 10, and passes its 20 tests (logs 1036–1037).
  - **M3d5b code at `a6845940`.** It was checked before its commits, with the code unchanged since (`notes/m3d5b-committed-sources.sha256`):
    - `introduction-routes-tests-02/` and `-03/`, 16 and 17 tests in 3 suites: Core's routes in process on real Core databases, the owner's administration API, and the `lisa` executable offline and against `lisa serve` as its own process (logs 1050–1051 and 1090–1091). Copy 01 linked only after the removal of superseded `.build` output, when the volume filled (logs 1046–1048), and its run found one test error, fixed in copy 02 (log 1049, R2-DEC-24). `introduction-tests-05/`, 54 tests in 8 suites, and `core-admin-tests-08/`, 35 tests in 5 suites, follow the ledger and status changes (logs 1042–1045);
    - mutation checks: `mutations-25/`, 34 of 36 failed a test (logs 1053–1088, final `lisa` build 1089); its two survivors, p08 (the decision notices swapped) and h02 (the offline listing read at time zero), each failed the check that `-03/` added for it (`mutations-26/`, logs 1092–1093, final `lisa` build 1094). Every file was restored;
    - lint (logs 1039–1040 and 1095; the first found eight long lines), the build with 0 warnings (logs 1038, 1041 and 1096) and the R1 suite of 376 tests in 66 suites (log 1097);
    - the harness, 28 PASS (logs 1098–1099, `harness-17/`);
    - rebuilt on the final source (logs 1100–1127, `regression-m3d5b/run.sh`, driver log 1128): `introduction-routes-tests-03/` (17 tests), `introduction-tests-05/` (54), `enrollment-tests-06/` (29), `enrollment-client-tests-07/` (40), `core-invitations-tests-07/` (20), `enrollment-routes-tests-02/` (14), `ledger-tests-04/` (41), `router-tests-03/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-08/` (35).
  - **M3d5c code at `d70a726b`.** It was checked before its commits, with the code unchanged since (`notes/m3d5c-committed-sources.sha256`):
    - `introduction-client-tests-04/`, `-05/` and `-06/`, 34 tests in 7 suites each: the presenter's checks and signature, the candidate's parts and its enrollment by an introduction, Core's pending answer, faults, refusals while Core holds no request, cancellation, the withdrawal and the records. They run in process against real Core databases, over loopback TLS against Lisa's host in Core mode, and against `lisa serve` (logs 1137–1138, 1211–1212 and 1255–1256). Copies 01 and 02 did not compile, and copy 03 found one test error, each fixed in a new copy (logs 1133–1136, R2-DEC-25). `enrollment-client-tests-08/`, 40 tests in 8 suites, names the new closure (logs 1217–1218);
    - mutation checks: `mutations-27/`, 66 of 71 failed a test (logs 1139–1209). Its five survivors each lacked a test: `-05/` adds one for i10, i21 and r01 (`mutations-28/`, logs 1213–1215), and `-06/` one for i19 and i20, the order of the presenter's refusals (`mutations-29/`, logs 1257–1258); each failed it. Every file was restored;
    - lint (logs 1130–1131 and 1220; the first found four long lines), the build with 0 warnings (logs 1129, 1132 and 1221) and the R1 suite of 376 tests in 66 suites (log 1222);
    - the harness, 28 PASS (logs 1223–1224, `harness-18/`);
    - rebuilt on the final source (logs 1225–1254, `regression-m3d5c/run.sh`, driver log 1219): `introduction-client-tests-05/` (34 tests), `introduction-routes-tests-03/` (17), `introduction-tests-05/` (54), `enrollment-tests-06/` (29), `enrollment-client-tests-08/` (40), `core-invitations-tests-07/` (20), `enrollment-routes-tests-02/` (14), `ledger-tests-04/` (41), `router-tests-03/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-08/` (35). `introduction-client-tests-06/` ran after it on the same source (logs 1255–1256).
  - **M3e1 code at `7061239b`.** It was checked before its commits, with the code unchanged since (`notes/m3e1-committed-sources.sha256`):
    - `core-backup-tests-01/` to `-05/`: Core backups written and verified on real Core databases that the production ledger wrote, the host's backup and verification from configuration files that Lisa's loader reads, forgeries signed by Core's own key, and the `lisa` executable as its own process (logs 1265–1284 and 1370–1371). Copy 01 found a backup written into the data directory through a symbolic link, which the host now resolves with `realpath(3)` (logs 1268–1269). Copy 03 did not build (logs 1279 and 1282). Copies 04 and 05 pass 41 and 45 tests. `golden-01/golden.py` computes the table digests and lineages apart from Lisa's code (log 1278);
    - mutation checks: `mutations-30/`, 71 of 79 failed a test that checks the path they changed (logs 1286–1364, driver log 1365). c22, the late check of the signer, is equivalent while the data directory's lock is held. c27, h05 and h06 each failed the check that copy 05 added (`mutations-31/`, logs 1373–1377, with c27's halves c63 and c64). h09, rewritten so that it builds, and k03, k04 and k06 (k05 as meant), which the full volume had spoiled or which did not build, each failed a test (logs 1378–1383; k05 itself did not build, log 1380). Every file was restored, the last one by hand after the volume filled (log 1367);
    - lint (logs 1262, 1264, 1267, 1271, 1273, 1277 and 1387; the first found nine findings), the build with 0 warnings (logs 1260–1261, 1263, 1266, 1270, 1272, 1276, 1369 and 1388) and the R1 suite of 376 tests in 66 suites (log 1389);
    - the harness, 28 PASS (logs 1390–1391, `harness-19/`);
    - rebuilt on the final source (logs 1392–1423, `regression-m3e1/run.sh`, driver log 1386): `core-backup-tests-05/` (45 tests), `introduction-client-tests-06/` (34), `introduction-routes-tests-03/` (17), `introduction-tests-05/` (54), `enrollment-tests-06/` (29), `enrollment-client-tests-08/` (40), `core-invitations-tests-07/` (20), `enrollment-routes-tests-02/` (14), `ledger-tests-04/` (41), `router-tests-03/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/` (35). `host-core-tests-03/` failed only its test that made an R1 backup of a Core dataset through the host, which M3e1 refuses (log 1421); `host-core-tests-04/` checks that refusal, makes the backup with the store's own backup instead, and passes its 35 tests (logs 1424–1425).
  - **M3e2a code at `23fe5be9`.** It was checked before its commits, with the code unchanged since (`notes/m3e2a-sources-after-mutations-32.sha256`):
    - `held-tests-01/` to `-04/`: holds of copies of real signed backups, among them one that the M3e1 build wrote at schema 10, with a tampered copy for each part of the cut; every gate while held and after a release that the tests write in SQL; Core's device API and the owner's administration over a held ledger; and `lisa core status` through the `lisa` executable (logs 1433–1441 and 1498–1502). Copies 01 and 03 each failed by a fault of their own tests (logs 1434 and 1499); copies 02 and 04 pass 17 and 19 tests;
    - mutation checks: `mutations-32/`, 45 of 49 failed a test that checks the path they changed (logs 1445–1493, driver log 1444). t02, the gate in `storeHead`, is equivalent today, since both its callers publish a roster first. c01, ad03 and ad04 each failed the check that copy 03 added and copy 04 corrected (`mutations-33/`, logs 1505–1507, driver log 1504). Every file was restored;
    - lint (logs 1430–1431, 1439 and 1510; the first found three long lines), the build with 0 warnings (logs 1429, 1432, 1438, 1496 and 1511) and the R1 suite of 376 tests in 66 suites (log 1512);
    - the harness, 28 PASS (logs 1513–1514, `harness-20/`);
    - rebuilt on the final source (logs 1515–1548, `regression-m3e2a/run.sh`, driver log 1509): `held-tests-04/` (19 tests), `host-core-tests-04/` (35), `introduction-client-tests-06/` (34), `introduction-routes-tests-03/` (17), `enrollment-client-tests-08/` (40), `enrollment-routes-tests-02/` (14), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/` (35). Six suites failed in their tests alone, as M3e2a's intended changes make them (logs 1520, 1525, 1527, 1532, 1535 and 1537): four switch over every `CoreLedgerError` and no longer built, one expected schema 10, and one let the ledger write at schema 8. Their next copies change only that, build without warnings and pass (logs 1550–1561, `regression-m3e2a/copies.sh`, driver log 1562): `introduction-tests-06/` (54), `enrollment-tests-07/` (29), `ledger-tests-05/` (41), `router-tests-04/` (18), `core-backup-tests-06/` (45) and `core-invitations-tests-08/` (20).
  - **M3e2b code at `042770f9`.** It was checked before its commits, with the code unchanged since (`notes/m3e2b-sources-before-mutations-34.sha256`):
    - `restore-tests-01/` to `-03/`: restores of copies of real signed backups that the production ledger and `LisaHost.backupCore` wrote, into empty data directories and over the backup's dataset; the record at each stage, resumed, stopped again and abandoned; a host opened on a held Core; and `lisa core restore` through the `lisa` executable (logs 1570–1571, 1573–1574 and 1578–1579). Copy 01 failed by two faults of its own tests, fixed in copy 02, which passes 26 tests. Writing copy 03 found a product defect, fixed before it was built: the install refused a held copy beside which a read-only look had left an empty log, which would have stopped such a restore for good (logs 1575–1577, R2-DEC-28). Copy 03 passes 33 tests in 5 suites;
    - mutation checks: `mutations-34/`, 66 of 66 failed a test that checks the path they changed, each run with only those tests to keep the volume from filling (logs 1581–1649, driver log 1583). Every file was restored;
    - lint (logs 1566–1567, 1576 and 1651; the first found three long lines), the build with 0 warnings (logs 1565, 1568, 1575 and 1652) and the R1 suite of 376 tests in 66 suites (logs 1569, 1577 and 1653);
    - the harness, 28 PASS (logs 1654–1655, `harness-21/`);
    - rebuilt on the final source (logs 1656–1691, `regression-m3e2b/run.sh`, driver log 1650): `restore-tests-03/` (33 tests), `held-tests-04/` (19), `host-core-tests-04/` (35), `core-backup-tests-06/` (45), `introduction-client-tests-06/` (34), `introduction-routes-tests-03/` (17), `introduction-tests-06/` (54), `enrollment-tests-07/` (29), `enrollment-client-tests-08/` (40), `core-invitations-tests-08/` (20), `enrollment-routes-tests-02/` (14), `ledger-tests-05/` (41), `router-tests-04/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/` (35).
  - **M3e3a code at `b761f0c6`.** It was checked before its commits, with the code unchanged since (`mutations-37/sources.txt`):
    - `review-tests-01/` to `-06/`: every step of the review at the ledger level, over databases that the production ledger wrote, restored and backed up: inventories, fences in the copies' own ledgers, signed tails verified against the restored history (extending, prefix and competing), installs that carry the review over, prefixes settled, the delivery settlement, releases with the confirmation of the reserved epoch, admission, and the order of restores by record (logs 1708, 1710–1711, 1713–1714, 1721–1722, 1851–1852 and 1854–1855). Copy 01 did not build and copy 02 failed one test, each by a fault of its own; copies 03 to 06 pass 27, 30, 35 and 36 tests. Writing the tests found three product faults, fixed before they first built (the anchor at Core's current key, a ledger opened before its fence still writing, and an install losing an earlier restore's events); a review then found restores ordered by their clocks, fixed before copy 04 and, for the status, the listing and the default restore, after mutations-35 (R2-DEC-29);
    - mutation checks: `mutations-35/`, 100 of 111 failed a test that checks the path they changed (logs 1723–1834); the other 11 survived the whole of copy 04 (`mutations-36/`, logs 1835–1847). Copies 05 and 06 add a test for each, and `mutations-37/` (logs 1857–1871) killed 12 of 13, among them three of the order of restores. p03 and t06 are equivalent, t06 after the whole of copy 06 (`mutations-38/`, logs 1872–1874). Every file was restored;
    - lint (logs 1696–1697, 1702, 1705–1706, 1717, 1719, 1850 and 1875; the first found four long lines and another a missing line break), the build with 0 warnings (logs 1695, 1698, 1700, 1701, 1704, 1707, 1716, 1718, 1849 and 1876, after log 1694's missing import) and the R1 suite of 376 tests in 66 suites (logs 1699, 1703 and 1877);
    - the harness, 28 PASS (logs 1878–1879, `harness-22/`);
    - rebuilt on the final source (logs 1880–1918, `regression-m3e3a/run.sh`, driver log 1919): `review-tests-06/` (36 tests), `host-core-tests-04/` (35), `core-backup-tests-06/` (45), `introduction-client-tests-06/` (34), `introduction-routes-tests-03/` (17), `enrollment-client-tests-08/` (40), `core-invitations-tests-08/` (20), `enrollment-routes-tests-02/` (14), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/` (35). Six suites failed as M3e3a's intended changes make them: four switch over every `CoreLedgerError` case and no longer compiled (logs 1894, 1896, 1904 and 1906), and two expected schema 11 (logs 1883 and 1885). Their next copies change only that and pass (logs 1920–1932, `regression-m3e3a/copies.sh`, driver log 1933): `restore-tests-04/` (33), `held-tests-05/` (19), `introduction-tests-07/` (54), `enrollment-tests-08/` (29), `ledger-tests-06/` (41) and `router-tests-05/` (18).
  - **M3e3b code at `204b5437`.** It was checked before its commits, with the code unchanged since (`mutations-39/sources.txt`, which the committed sources match):
    - `recovery-tests-01/` to `-03/`: the owner's review through the `lisa` executable of the debug build, over data directories that the production host, backup and restore wrote: the listing, copies and their requests, the fence at a copy with its tail and statement, imports that settle a prefix or install an extending tail, installs resumed from records written as a stopped run leaves them, abandoned, or refused while unfinished, the settlement's `cancel_open` and `resume_open` on R1's deliveries and reminders, the release, admission, the host's refusal of a fenced copy, and the exit codes (logs 1942–1944 and 1947–1948). Copy 01 failed three tests by faults of its own, and copy 02 did not build, a missing import; copy 03 passes 26 tests in 4 suites. A review before the first run found that a run which could not go on with an earlier install reported no guidance, and writing copy 03 found that a kept record could keep an old statement path; both were fixed before the tests that check them (R2-DEC-30);
    - mutation checks: `mutations-39/`, 38 of 38 failed a test of the path they changed, each run against the whole of copy 03 (logs 1950–1987). Every file was restored;
    - lint (logs 1937–1938, 1941, 1946 and 1988; the first found three long lines and an indentation), the build with 0 warnings (logs 1936, 1939, 1940, 1945 and 1989) and the R1 suite of 376 tests in 66 suites (log 1990);
    - the harness, 28 PASS (logs 1991–1992, `harness-23/`);
    - rebuilt on the final source (logs 1993–2033, `regression-m3e3b/run.sh`, driver log 2034), 607 tests in all: `recovery-tests-03/` (26 tests), `review-tests-06/` (36), `restore-tests-04/` (33), `held-tests-05/` (19), `host-core-tests-04/` (35), `core-backup-tests-06/` (45), `introduction-client-tests-06/` (34), `introduction-routes-tests-03/` (17), `introduction-tests-07/` (54), `enrollment-tests-08/` (29), `enrollment-client-tests-08/` (40), `core-invitations-tests-08/` (20), `enrollment-routes-tests-02/` (14), `ledger-tests-06/` (41), `router-tests-05/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/` (35).
  - **Not yet run for M3:** the formal regression from empty build directories at the end of M3.
- **Authority:** the owner's instruction of 24 December 2026. It authorizes implementation of plan replacement revision 3 from M0 through M9, with local commits of one file each (`docs/DECISIONS.md` R2-DEC-01).

## Completed

| Stage | Completed IDs | Commits |
|---|---|---|
| M0 | M0-01–M0-13 (`docs/VERIFICATION-SCENARIOS.md` §2). GOV-01 and ADD1-01/11 met. M0 portions of SCOPE-03, MIG-01, ADD1-08 and ADD1-10 met. ADD1-07 recorded | `251e767f` scenario register, `cdcd0583` requirements matrix, `90302174` decisions, `d78f4853` this file |
| M1 | M1-01–M1-14 and M1-16 (register §6). Not completed: M1-15 (`cleanup --confirm`) is BLOCKED_PERMISSION, and M1-17 (E-2) is NOT_RUN_ENVIRONMENT | 57 implementation and docs commits, `182e1588`–`de49db3c`; tag corrections `71b684cc`, `86b0213c`, `0a5d5a34`, `c573ec3d` and `a023754c`; records `a46763e8`, `fee12968`, `3d972271` and `62545287` |
| M2 | M2-01–M2-12 and M2-15 (register §8). M2-09 passed only after a correction to one temporary test. Not completed: M2-13 (real disk exhaustion, E-4) is BLOCKED_PERMISSION, pending O-3, and M2-14 (E-2 for the M2 modules) is NOT_RUN_ENVIRONMENT | See below |

**M2 results.**
- **PASS (component, agent, Linux):** R2-L03, L07, L11 and L12. Also the M2 portions of R2-L05, L06, L09, L10, L15, L17, L18, L32, L33 (page limit) and L35, and of DATA-01/02/05, SYNC-02–08, TRUST-03 and LIMIT-02 (`docs/REQUIREMENTS-MATRIX.md`).
- **PASS (component):** S-19 suppression at M2 and the F-01 replica portion (register §8 M2-12).
- **Reported, not passed:** physical cleanup after a committed deletion is delayed until M3. LIMIT-03 has small-scale latencies only.
- **Owner harness:** session `M2-REPLICAS`, four cases. With the M1 cases, 28 PASS.

**M2 commits.**
- 35 implementation and docs commits, `c951651b`–`f25d6591`. The list is in `.tmp/r2/20261224-m2/logs/119-m2-commits.log`.
- The tombstoned-view fix and its check: `4cc6a632` and `fea29d69`.
- Docs after the fix: `1c8b9305`, `13ebb29c`, `a4d04d7b`, `a83e98ae`, `64ca83f6` and `bc875b40`.
- After the final regression: `869d372f`, the measured limits in `docs/REPLICA.md`.
- Records: `66e0d376`, the scenario register, and the commit adding this version of this file.

## Files

- **Tracked files changed in M2:**
  - `Sources/LisaSyncProtocol`: `Purposes` and `Operation`, and `ChangeRecords` (new);
  - `Sources/LisaMerge` (new, 6 files), `Sources/LisaReplicaStore` (new, 8 files) and `Sources/LisaSyncEngine` (new, 6 files);
  - `Harness/`: `M2Cases.swift` and `HarnessSuite.swift` (new), `S24Cases.swift`, `lisa-verify/LisaVerify.swift` and `README.md`;
  - `Package.swift`: three new targets and products, and the harness cases' new dependencies. No dependency change;
  - `docs/REPLICA.md` (new), `docs/SYNC-PROTOCOL.md`, `docs/ARCHITECTURE.md`, `docs/CONFLICTS.md` and `docs/DECISIONS.md` (R2-DEC-10);
  - `docs/VERIFICATION-SCENARIOS.md` (§§5–8) and `docs/REQUIREMENTS-MATRIX.md`;
  - this file.
- **Unchanged:**
  - the R1 suite in `Tests/LisaTests/`;
  - `Package.resolved`;
  - `LisaPorts`. The M2 ports (`CoreLink`, and the peer exchange values) live in `LisaSyncEngine` with their first users (R2-DEC-07).
- **Uncommitted work:** none.
- **Temporary work:** all of it is ignored by Git and never deleted.
  - `.tmp/r2/20261224-m0/` and `.tmp/r2/20261224-m1/` are as described at M0 and M1.
  - `.tmp/r2/20261224-m2/` holds:
    - `logs/` 01–188;
    - the commit scripts (`commits/`), `final-regression-01.sh`, `final-regression-02.sh`, `mutation-harness-01.sh`, `rerun-store-02.sh` and `rerun-engine-01.sh`;
    - `merge-tests-01/`, `store-tests-01/`, `store-tests-02/` (the corrected copy), `engine-tests-01/` and `deletion-tests-01/`, the temporary Swift suites, with their databases under `db/`;
    - `mutation-harness-01/`, a mutated copy of the tree;
    - `harness-*/` state directories, `build-clean-01/` to `-06/` and `preflight-absent-*` paths, which were never created;
    - `drafts/`, with the scripts that applied the register update, and `apply-dryrun-01/`, where that script was tried on a copy.
  - `.tmp/r2/20261224-m3/` holds:
    - `logs/` 01–2036 (log 2036 records this file's commit), and `logs/.tally.txt`, a one-line-per-log tally of `mutations-35/`'s results (build and test exits, the restored file's digest check, any full disk);
    - the commit scripts, their messages and the commit logs (`commits/`);
    - the scratch suites, mutation runs, regression scripts, probes, disk scripts and harness state directories that R2-DEC-11 to R2-DEC-30 name as evidence;
    - `notes/m3-plan-notes.md`, the working notes for M3, and the source hashes taken around the M3c5a formatting pass (`notes/m3c5a-preformat-hashes.txt`, `notes/m3c5a-postformat-hashes.txt`);
    - the M3c5b notes: the design (`notes/m3c5b-design.md`), the parsing defect (`notes/m3c5b-dash-id-fix.md`), the drafts of R2-DEC-18 (`notes/r2-dec-18-draft-01.md` to `-04.md`), and the source hashes around its formatting pass and of its commits (`notes/m3c5b-*.txt`, `notes/m3c5b-committed-sources.sha256`);
    - the M3d design, its M3d1 and M3d2 findings and the M3d3 plan (`notes/m3d-design.md`), the M3d3 findings (`notes/m3d3-findings.md`), the draft of R2-DEC-20 (`notes/r2-dec-20-draft-01.md`), and the hashes of the committed sources (`notes/m3d1-committed-sources.sha256`, `notes/m3d2-committed-sources.sha256`, `notes/m3d3-committed-sources.sha256`), and the M3d4 source hashes before copy 07 and of its commits (`notes/m3d4-sources-before-copy07.sha256`, `notes/m3d4-committed-sources.sha256`);
    - the M3d5 design (`notes/m3d5-design.md`), the M3d5a source hashes before the mutations and of its commits (`notes/m3d5a-pre-mutations-23.sha256`, `notes/m3d5a-committed-sources.sha256`), and the hashes of the M3d5b commits' sources (`notes/m3d5b-committed-sources.sha256`);
    - the M3d5c source hashes before its mutations and of its commits (`notes/m3d5c-sources-before-mutations-27.sha256`, `notes/m3d5c-sources-before-mutations-28.sha256`, `notes/m3d5c-committed-sources.sha256`), and a superseded first draft of R2-DEC-25's evidence (`notes/r2-dec-25-evidence-draft-01.md`), written before the regression and before i19 and i20 were tested.
    - the M3e design (`notes/m3e-design.md`), the hashes of the M3e1 commits' sources (`notes/m3e1-committed-sources.sha256`), the M3e2 design notes (`notes/m3e2-design.md`), the hashes of the M3e2a sources after its mutations, which its commits hold (`notes/m3e2a-sources-after-mutations-32.sha256`), and the hashes of the M3e2b sources before its mutations, which its commits hold (`notes/m3e2b-sources-before-mutations-34.sha256`);
    - the M3e3 design notes with what changed while M3e3a was implemented (`notes/m3e3-design.md`), the draft of R2-DEC-29 without its evidence (`notes/r2-dec-29-draft-01.md`), and the M3e3b design notes with what changed while M3e3b was implemented (`notes/m3e3b-design.md`). The hashes of the M3e3a sources, which its commits hold, are `mutations-37/sources.txt`, and those of the M3e3b sources `mutations-39/sources.txt`.
  - The volume filled twice during M3e1. The SwiftPM build output (`.build/`) of superseded scratch copies, and of the M0–M2 scratch packages, was removed to make room (logs 1280–1281, 1366, 1368 and 1385); their sources, run artifacts and logs stay, and each package can be built again. The second time, a mutation's restore emptied a source file, which was restored from the mutation's copy of the original and checked (log 1367). During M3e2a, to keep room, the build output of superseded copies, of suites whose next copy was due and of M2's first final clean builds was removed in the same way (logs 1435, 1442, 1494–1495, 1497, 1500, 1508 and 1549). During M3e2b, the build output of the superseded copies `restore-tests-01/` and `-02/` was removed in the same way (logs 1572 and 1580). During M3e3a, with the volume at 2.7 GB free after mutations-36, the build output of superseded and completed copies was removed in the same way (logs 1709, 1712, 1715, 1720, 1848, 1853 and 1856), and the regression removed each suite's after its run (logs 1918 and 1932); about 13.7 GB stayed free. During M3e3b, the build output of the superseded copies `recovery-tests-01/` and `-02/` was removed in the same way (log 1949), and the regression removed each suite's after its run (log 2033); about 8.8 GB stayed free.

## Last buildable and tested revision

- **`bc875b40`:**
  - It builds from an empty build directory in debug and release with 0 warnings.
  - 376 tests in 66 suites passed in both configurations.
  - The harness gave 28 PASS in each of five runs.
  - The temporary suites passed. One store test passed only after a correction to its own timing assumption, made in a copy of the suite (register §8 M2-09).
  - Lint reported 0 findings.
  - Preflight created nothing.

  All of these are in `docs/VERIFICATION-SCENARIOS.md` §8.
- **`HEAD`:** M3's code commits follow `bc875b40`. Each M3 step's code was checked before its commits, as **Position** records; the last is M3e3b's at `204b5437`, and the commits after it change documentation and records only. M3's formal regression from empty build directories is due at its end.

## Commands

- **Debug build:** `swift build --force-resolved-versions --build-tests -j 6`.
- **Release build:** `swift build -c release --force-resolved-versions --build-tests -j 10`.
- **Suite:** `.build/debug/LisaTests-test-runner --testing-library swift-testing`. Use `.build/release/…` for release.
- **Lint:** `swift format lint --strict --configuration .swift-format -r Sources Apps Tests Harness`.
- **Harness:** `.build/debug/lisa-verify run --state <new directory> --executor agent --revision <commit>`, then `report --state <same directory> --run <run-id>`. Add `--session M2-REPLICAS` for the M2 cases alone.
  - Always pass a new `--state` directory under `.tmp/r2/<run-id>/`. The default, `~/.lisa-verify`, is outside the repository.
  - Never run `cleanup --confirm` on a temporary directory.
- **Temporary suites:** `swift build --force-resolved-versions --build-tests` and then `swift test --force-resolved-versions --skip-build`, inside the suite's directory under `.tmp/r2/20261224-m2/`.
  - Each suite depends on the repository by path.
  - A new suite needs a copy of `Package.resolved`.
- **Vectors:** `python3 -I -B Harness/Fixtures/vectors/generate.py --work <new directory> --out Harness/Fixtures/vectors/m1-contract-vectors.json --replace`.
  - Use it only when the contract changes. It also rewrites `MANIFEST.sha256`.
  - Commit the vectors and the manifest as separate commits, then rerun the harness.
  - Do not run `python3 -m py_compile` inside the repository: it writes `__pycache__` despite `-B`.
- **Fingerprint:** `docs/VERIFICATION-SCENARIOS.md` §1.
- **Synthetic R1 data:** `.tmp/r2/20261224-m0/synthetic/make-dataset.sh <new-instance> [port]`. Set `VARIANT=deliveries` for the delivery variant. The script refuses existing instance names.
- **Toolchain:** Swift 6.4.2 at `/opt/swift/swift-6.4.2-RELEASE-debian13`. Use `bash -l -c` if `swift` is not on `PATH`.

## Results and evidence

- `docs/VERIFICATION-SCENARIOS.md` lists every result with its evidence path: §2 for M0, §6 for M1 and §8 for M2. §7 has the owner's E-2 steps, with the M2 additions.
- `docs/REQUIREMENTS-MATRIX.md` gives the status of every R2 requirement and acceptance case.
- `docs/REPLICA.md` records the replica's retained data, offline outcomes, measured limits and known gaps.

## Pending external checks

All of these are reserved for the owner, and none has been run.

- **E-2.** Build the M1 and M2 modules for macOS, iOS and iPadOS on the owner's Mac, and run the harness there (`docs/VERIFICATION-SCENARIOS.md` §7). It is due through X3.
- **E-4.** Real disk exhaustion on isolated bounded storage. It needs the O-3 decision below.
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
  - Docker daemon use until O-3 is settled;
  - development beyond R2.

## Conflicts

The plan's status line ("No authorization to execute") is superseded by the owner's instruction of 24 December 2026, as recorded in R2-DEC-01. The plan file is unchanged.

No other conflicts are open.

## Owner decisions and blockers

- **P-08 (owner decision pending).** The decision is to approve, defer or decline the exact change R2-DEC-08 describes:
  - add `swift-certificates` 1.21.1 at `84f03faf…`, exact;
  - add its `X509` product, for a focused `LisaCertificates` target;
  - add one new pin to `Package.resolved`, with no other pin changed.

  It is needed before M3 production issuance. M3 work that does not depend on certificates continues without it.
- **O-3 (owner decision pending).** The decision is whether Docker may be used here, or in which authorized rootless environment.
  - The check of 24 December found only the default Docker context, `unix:///var/run/docker.sock`. It could not show that this is the rootless engine and context the earlier grant named (`.tmp/r2/20261224-m2/logs/01-o3-check.txt`).
  - Blocked until it is decided: E-4 (M2-13). Later, the M3 development image and verification Compose runs, and the M4, M7 and M9 container checks.

## Obligations carried forward

- **Discharged at M2:** the engine's statement floor (R2-DEC-09; register §8 M2-10) and the owner-harness case for Core statements and freshness (M2-STATEMENTS).
- **Discharged at M3a (R2-DEC-11):**
  - Core re-issues the confirmed recovery head under the new key after a rotation, and `trust_update` serves it with the roster (R2-DEC-09).
  - A batch's statement position is its cut, and Core serves only cuts its current key covers (R2-DEC-10).
  - Core retires the signed envelopes of a committed deletion.
- **Discharged at M3c2 and M3c3 (R2-DEC-15):** client leaves on the TLS device listener; both proofs on every member route, with the ledger errors mapped; checkpoints recorded only from `POST /v2/checkpoints`.
- **Discharged in part at M3c4 (R2-DEC-16):** the device-side HTTPS `CoreLink` over the `/v2` documents. It bounds every answer, keeps each refusal's `retry` and delay, and reports a checkpoint only from the replica's installed position. Presenting the client leaf and pinning Core's server key belong to the transport the platform gives it (M3d below), and following the refusals and reporting after each installation belong to the scheduler (M5 below).
- **Discharged at M3c5a (R2-DEC-17):**
  - Core's member router runs on the native TLS device listener, which asks every connection for a client certificate, in the server's request tasks and never on an event loop. Every other listener refuses `/v2`. Only `/v2` has the larger body bound; v1 keeps its limits.
  - The host's services run over `LedgerRecordStore`, and the ledger opens once per process with `DomainProjection(configured:)`. A consumer passes `CoreFollowUps` to `LisaApplication.propagate`, `.planChanged` and `.proposalChanged` included.
- **Discharged at M3c5b (R2-DEC-18):** `lisa core` status, devices and revocation. A revocation drains the follow-ups it released before it answers, and wakes the consumer when the drain stops at its bound.
- **Discharged at M3d3 (R2-DEC-21):** the host runs `expireEnrollments` in every runtime cycle; the owner creates, lists and cancels invitations over `/admin/core` and `lisa core`, sees the owner text once, and reviews the devices never seen since they enrolled.
- **Discharged at M3d4 (R2-DEC-22):** the device's enrollment client. It enrolls with the owner text that `lisa core invite` prints, over TLS end to end, gives the device Core's origin, the roster's server pins, its client identity and its credential, sends its certificate as DER, reads `not_yet_valid` as a clock problem, and its first authenticated request records its first sighting.
- **Discharged at M3d5a (R2-DEC-23):** R2-DEC-22's question of the pairing transcript: the introduction proof carries it, and Core checks the confirmations and the introduction's candidate against it. Core's ledger redeems introductions, keeps pending owner decisions, and invalidates a revoked presenter's open introductions.
- **Discharged at M3d5b (R2-DEC-24):** R2-DEC-23's M3d5b items. The owner lists, approves and rejects introductions and delegates over `/admin/core` and `lisa core`, and a decision binds the request the owner reviewed. The presenter withdraws over an authenticated member route. `/v2/enrollment` answers a pending enrollment with 202. `docs/API.md` and `docs/OPERATIONS.md` describe them. Introduced names that would break a line are refused at admission and at approval.
- **Discharged at M3d5c (R2-DEC-25):** R2-DEC-24's M3d5c items. The candidate enrolls by an introduction, with the identical retry, Core's 202 pending answer and the owner's decision, end to end over loopback TLS and against `lisa serve`. The presenter checks the pairing against its own verified trust before it signs, and withdraws its introduction over its member link. The client keeps the first-bootstrap records and states, with the attempt's kind and a `rejected` closure.
- **Discharged in part at M3e1 (R2-DEC-26):** plan §6's backup: a consistent cut taken with the writer quiesced by the data directory's lock, with a manifest signed by Core's current key that binds the schema, the dataset, the recovery head, the signer history, the positions, every table's content and the decisions' and rosters' lineages, and its verification against an anchor the owner holds apart from the backup. R1's backup refuses Core mode.
- **Discharged in part at M3e2a (R2-DEC-27):** plan §6's held state in the ledger: coverage persisted by restore and scope before admission, a fresh epoch reserved with the restore, old bearers retired, open invitations and open or waiting introductions invalidated, stored results dropped, and every path that publishes, takes a position, expires history or authenticates refused while Core is held, with every device route answered as temporarily unavailable.
- **Discharged in part at M3e2b (R2-DEC-28):** R2-DEC-26's and R2-DEC-27's M3e2b items: a restore only of a backup that verifies from Core's configured key, offline under the data directory's lock, with a record bound to the backup's manifest that resumes or abandons it, then the hold; a held ledger opened in the host without publishing and without ordinary cycle work, in evidence-only mode, with v1 closed but for its health check.
- **Discharged in part at M3e3a (R2-DEC-29):** R2-DEC-26's and R2-DEC-27's M3e3 items in the ledger: a release only with a recorded basis, for every restore that holds; the reserved epoch confirmed in the last release's transaction; admission reopened only by the owner after the release; each held scope's last verified position extended as tails are installed; and the lineages compared through the shorter history's head when a fenced tail is imported.
- **Discharged in part at M3e3b (R2-DEC-30):** R2-DEC-28's and R2-DEC-29's M3e3b items: the owner's commands, `lisa core recovery`, `lisa core fence` and `lisa core admission`, offline under the data directory's lock; the staged install of an extending tail with its record, which resumes or abandons it, reusing the restore's files; the delivery settlement applied to R1's outbox and reminders; the host's refusal of a fenced copy, with guidance; and the operations guide's note that a running host must start again to leave evidence-only mode.
- **M3 (R2-DEC-11 to R2-DEC-30):**
  - M3d: M3d1 admits the enrollment request's `credential_verifier` and binds its client certificate (R2-DEC-19), M3d2 serves the `/v2` enrollment routes with the certificate's DER in `APIClientLeaf` (R2-DEC-20), M3d3 adds the owner's administration (R2-DEC-21), M3d4 the device's client (R2-DEC-22), M3d5a introductions and pending owner decisions in the ledger, with the transcript in the proof (R2-DEC-23), M3d5b their routes, the owner's decisions and delegation, and the presenter's withdrawal (R2-DEC-24), and M3d5c the candidate's and the presenter's clients (R2-DEC-25). Still due:
    - The Apple transport presents the identity and pins the server key (R2-DEC-16).
  - M3e: only the restore path and the review set `coverage_complete` and `admission_open`; since M3e3b `lisa core admission` opens and closes admission through the ledger's `setAdmission`. Since M3e2a a hold closes admission, retires every credential, and invalidates open invitations (R2-DEC-21) and every open or waiting introduction (R2-DEC-23), which the candidate then reads as `invalidated` (R2-DEC-25). Core recovery restores under a new recovery epoch; R1's `lisa restore` refuses a Core dataset (R2-DEC-17). Still due:
    - M3e4: record the journal's last verified cut in a new manifest format (R2-DEC-26).
    - M3e5: the devices' recovery routes are the device API's exceptions while Core is held (R2-DEC-27); identity review, device-held evidence and the replay manifest's entries; carry or retire credentials and checkpoints across the new epoch, since credentials stay retired after the release until then (R2-DEC-29). The confirmation supersedes no epoch, so it needs no new lookups; a superseded epoch's lookups stay M4's (R2-DEC-10).
    - Later than M3e: the owner's disposition of gaps and forks that can never close (R2-DEC-29).
  - M3f: the v1 path applies the channel rule and the preference removal. Existing R1 records get canonical states before routing applies. The converter opens v1 to devices (`legacy: "open"`); until then the device listener refuses v1 with `426` (R2-DEC-17). Device names that the converter carries into the roster keep to one line (R2-DEC-24).
  - M3g: schedule truncating checkpoints after deletions.
  - M3h: add the harness cases and matrix rows for Core's backup and its verification (R2-DEC-26). Enter the R1 defect that R2-DEC-18 fixed (reading the owner endpoint removed a write in progress) in the findings register and the R1 rows of the matrix. Add the harness cases, matrix rows and register entries for the owner's invitations and the never-seen review (R2-DEC-21), for the device's enrollment client (R2-DEC-22), for introductions, pending owner decisions, the owner's decisions and delegation, and the presenter's withdrawal (R2-DEC-23, R2-DEC-24), for the candidate's and the presenter's clients (R2-DEC-25), for restores held for review (R2-DEC-27), for the offline restore and the held host (R2-DEC-28), for the review that releases a restore (R2-DEC-29), and for the owner's offline review and its commands (R2-DEC-30).
  - Core's export (§5.1, not yet assigned to a step) reports unseen devices from `first_seen_ms` (R2-DEC-21).
- **M3g raw cleanup after committed deletion at the replica (R2-DEC-10, plan §3.4):**
  - retire the deleted item's signed envelopes, keeping the owner's recoverable edits separately;
  - purge its index terms (FTS5 `secure-delete` on SQLite 3.44 and later, a bounded `optimize` before that);
  - schedule truncating checkpoints with reader monitoring.

  `deletion-tests-01/CanaryTests` measures the result.
- **M3 and M9 restore (R2-DEC-09).** A new epoch starts at or after the current key's `from`, never during an announced rotation.
- **M4 restore (R2-DEC-10).** Repeat the authorized lookups for a superseded epoch's decided operations, and record the current epoch's decisions.
- **M5 clients (R2-DEC-10).** Map or retire the R1 fields that `docs/REPLICA.md` lists before any UI reads from a replica.
- **M5 clients (R2-DEC-22).** The Apple adapters of the enrollment client: the vault as non-synchronizable, device-only Keychain items; the transport over URLSession, presenting the client identity and evaluating the host name and the pins; the keys and the certificate issuer; and a user interface that shows **Paired** only on `paired`, and the first sync separately.
- **M5 clients (R2-DEC-25).** The pairing channel between the devices (the code display, the camera, the local connection), the presenter's and the candidate's Apple entry points, and a user interface that shows the wait for the owner with its deadline.
- **M5 clients (R2-DEC-13).** Send `suggestion_fingerprint` and the proposal review digest as defined, and derive an idea's lifecycle consequence from its planning actions as Core does.
- **DATA-03 projections, M3 or M5 (R2-DEC-13, R2-DEC-17).** Publish the proposal review digest (`DomainProjection.reviewDigest`) in the v2 proposal projections. No v2 proposal projection exists yet.
- **M5 scheduler (R2-DEC-16).** Follow each refusal's `retry` and `Retry-After` delay, and report a checkpoint through the link after each installation.
- **M8 (R2-DEC-13).** Bind the snooze policy (the latest permitted snooze instant) and the §8 firing and suppression rules for device-held slots.
- **LIMIT-03.** Run the plan §10 method (10,000 records, 100,000 operations, 200 trials, nearest-rank p95) no later than M5.
- **Owner-harness cases due** (register §6, coverage):
  - M3: enrollment preflight and pins;
  - M6: nearby admission.

  The M2 case, Core statements and freshness, is delivered as M2-STATEMENTS.
- **WORK-01.** The causal part of F-06 is checked in the temporary merge suites. L19 is due at M5.

## In-flight operations

No build, server or driver process is running.

The owner-authorized continuation watchdog runs outside the repository and supervises this session. It is not a development process.

## Next concrete step

Continue M3 (plan §9) in `.tmp/r2/20261224-m3/` with new log numbers from 2037 and new commit messages from 270.
- **In order:**
  - M3e4: the non-rewinding off-volume evidence journal, with its last verified cut in a new manifest format (R2-DEC-26);
  - M3e5 and M3e6: the devices' recovery routes and clients with identity review, and re-anchoring after a lost signer;
  - M3f: the legacy v1 converter;
  - M3g: raw cleanup at the replica;
  - M3h: harness cases, docs, the formal regression, records and commits.
- Carry out the M3 obligations above.
- Ask for P-08 and O-3 again where M3 work reaches them.
- The scratch suites to rerun after ledger or domain changes are `authority-tests-08/`, `ledger-engine-tests-03/` and `ledger-tests-06/`; after API changes, also `router-tests-05/`, `tls-tests-02/` and `link-tests-10/`; after host, configuration or runtime changes, also `host-core-tests-04/`; after host, client or CLI changes, also `core-admin-tests-08/`; after backup changes, also `core-backup-tests-06/`; after restore or held-mode changes, also `held-tests-05/` and `restore-tests-04/`; after changes to the review, also `review-tests-06/`; after changes to the review's commands, the restore's files or R1's deliveries and reminders, also `recovery-tests-03/`, which drives the repository's `.build/debug/lisa`, so the repository is built first; after enrollment changes, also `introduction-client-tests-06/`, `introduction-tests-07/`, `introduction-routes-tests-03/`, `enrollment-tests-08/`, `enrollment-routes-tests-02/`, `core-invitations-tests-08/` and `enrollment-client-tests-08/`. `regression-m3e3b/run.sh` runs the M3e3b set of 20 suites, with lint, the build, the R1 suite and the harness, writes `harness-23/`, and removes each suite's build output after its run. A new script names the current copies and `harness-24/`. A new public case of `CoreLedgerError` breaks the scratch helpers that switch over every case, and a new schema breaks the tests that name the newest one; both need new copies. Earlier copies stay as evidence and are not edited. Commit scripts wait for `.git/index.lock` and retry an add or a commit that Git refuses with a message about the lock, as `commits/commit-m3e3b.sh` does. Before a mutation run, check the free space: `mutations-39/mutate.py` refuses to start a mutation below 1500 MB, and takes a `swift test --filter` for each mutation or, as in mutations-39, runs the whole suite; a survivor of a filter runs again against the whole suite. About 8.8 GB were free after the M3e3b regression.

Before resuming, check:
- the watchdog status;
- `git status`;
- `.tmp/r2/`.
