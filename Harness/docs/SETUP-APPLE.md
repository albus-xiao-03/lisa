# Apple setup and session X1

Use **Lisa Proof** (scheme `LisaProof`) on your physical Mac, iPhone and iPad. This synthetic proof app never ships. X1 measures the portable modules and their smoke tests (E-2), nearby transport (N-1), and safe public fetching without Core (E-1). Apple builds, permissions, signing, networking, Keychain behavior and actual Xcode tool output need owner observation.

**Start here.** Read §1, then follow the [attempt 3 sheet](#9-attempt-3-owner-sheet) in order. §§2–8 are references for that sheet. In particular, wait for §9.3 before setting up the roster. Keep all logs, raw device files, signing details and identifiers local. Use synthetic labels. Only share redacted returns under §9.5.

## 1. Prerequisites

- A Mac with Xcode, Swift 6.2 or later, XcodeGen 2.46.0, a development team and registered physical devices running iOS/iPadOS 18 or later. The earlier setup assumed Xcode 26. Attempt 2 reported Xcode 27.2 (27B52). The new proof still needs verification on your installation. See [project setup](../../docs/SETUP-APPLE.md) §§1–3 for XcodeGen and signing.
- A local Lisa repository with the requested commit available. Use the exact full hash supplied for this attempt. At that revision `swift run lisa-verify quickstart` from a repository root creates a private example config if missing, shows local prerequisites and prints an example for try 1. Use your actual next unused number and requested commit in §9.1. Use the same harness home throughout. Leave the testing override `LISA_VERIFY_BIN` unset.
- Wi-Fi and Bluetooth switched on. For the no-access-point cells all devices must be joined to no network. For the Internet-disconnected cells, keep the local Wi-Fi and disconnect the router from the Internet.
- For E-1 use HTTPS endpoints you control or may fetch, controlled names and listeners, a proxy, dual stack, an IPv6-only test network with DNS64/NAT64, and a split-tunnel VPN as specified in §5. Missing prerequisites can be recorded without attempting a request.

## 2. Build and launch reference

Use §§9.0–9.2. Each physical destination gets its own accepted product and DerivedData. The command-line path uses the same build, preflight, smoke and installation criteria as Xcode’s window. Leave the plan intact. Use **Build For Testing** once, then **Test Without Building** under the window checkpoints. A new build always requires a fresh try. Stop on a checkout error, unexpected path, missing installation evidence or a changed identity. Follow the specific recovery rule in §9.2.

| Device | E-2 case | Test plan | UI test target |
|---|---|---|---|
| `mac` | `OV-APPLE-X1-01` | `X1-macOS` | `LisaOwnerUITests-macOS` |
| `iphone` | `OV-APPLE-X1-02` | `X1-iOS` | `LisaOwnerUITests-iOS` |
| `ipad` | `OV-APPLE-X1-03` | `X1-iOS` | `LisaOwnerUITests-iOS` |

## 3. Proof roster

For a **new** group, perform these steps once in §9.3. Preserve all existing identities, group setup and cards when continuing. If the identity changed or disappeared, stop and follow §9.2 step 11.

1. Under Roster enter each device's label (`mac`, `iphone`, `ipad`).
2. On the Mac choose **Generate on this device** and **Show setup text**. Transfer that private `lisa-proof-setup:1:` text locally to the iPhone and iPad and press **Use entered setup** on each.
3. On each device enter each other device's `lisa-proof-card:1:` text using **Add peer card**. You can use Universal Clipboard or AirDrop between your own devices.
4. On each new device press **Provision Design B identity**. Require **Design B key: provisioned**. Share the updated cards again with all peers so each roster has the current enrolled pins. Preserve this enrollment through all trials.

## 4. Nearby reference

See §9.3 and [paired sessions](PAIRED-SESSIONS.md). Design A uses TLS 1.2 ECDHE-PSK and pair-specific keys. Design B uses TLS 1.3 mutual authentication and Secure Enclave identities. Keep the third app stopped. Each of the three device pairs needs all three conditions for each design. Record both endpoints’ actual conditions in every round. No diagnostic can substitute for a cell. No policy exception or selection is presumed. Stop unsafe work and disclose unperformed exercises.

## 5. FETCH qualification by platform

Use §9.3 in the foreground without Core. Run all applicable subcases under the issued attempt on that device. Use controlled HTTPS URLs with valid system trust for the host (or IP subject alternative name for a fetched literal). Enclose IPv6 literals in brackets in URLs. Only 09 takes a bare name. Confirm inputs, DNS, routes and active observers before running. For 02, 03, 04 and 07 observe the listener or proxy for that execution. Record a hit only if attributable. For 06’s AAAA-only name and 07 record the independent resolver observation too. A missing fact stays open.

| FETCH | Subcases in the app | Evidence needed |
|---|---|---|
| 01 | `public-url`, `public-ipv4-literal` | Authorized public HTTPS name and separate public IPv4 literal with appropriate IP SAN, both fetched |
| 02 | `private-only-name`, `private-ipv4-literal`, `mapped-private-literal`, `well-known-prefix-private-literal`, `redirect-to-private` | Private-only positive A answers, private IPv4, mapped private and well-known translated private literals, and actual redirect from public to private. Each refused for that reason before the prohibited dial, owner listener clear. A malformed URL cannot substitute |
| 03 | `mixed-name` | Both private and public A answers, only public dialed, fetched, private listener clear |
| 04 | `public-url-with-proxy` | Owner confirms an applicable configured system proxy and observes no traffic at that proxy for the actual public fetch |
| 05 | `public-url-nat64`, `translated-public-literal` | IPv6-only with scoped synthesis, public A fetched at its derived address and actual public translated literal fetched under the matching discovered well-known prefix. Supply trusted controlled endpoints. A host sharing Internet is not its own IPv6-only client. Without a qualifying path on that Mac leave it open |
| 06 | `public-url-dual-stack`, `aaaa-only-name`, `global-ipv6-literal`, `redirect-to-global-ipv6-literal` | Dual stack, public name fetched via IPv4 A only. Controlled AAAA-only name with confirmed absence of A, global IPv6 literal and a real redirect to such a literal deferred without dialing those destinations |
| 07 | `translated-only-name` | Controlled resolver observation of independently synthesized AAAA only for the test name, no usable A, no synthesis for `ipv4only.arpa`, deferral, no destination dial and owner listener clear. Resolver observation is independent of the app's A-only lookup. NXDOMAIN or timeout alone proves none of this |
| 08 | `public-url-split-vpn` | Same-execution owner confirmation of active split tunnel throughout, usable path and actual authorized public HTTPS request. Either complete the scoped fetch or show a specific policy conflict such as a returned resolution index contradicting the requested scope before dial, or a ready connection's interface or endpoint differing before HTTP. Record the blocked operation and absence of continuation. No generic error, no-path exit, mere interface label or unexecuted request qualifies. A safe stop does not establish 09 |
| 09 | `platform-facts` | Measure scoped `DNSServiceGetAddrInfo` and `DNSServiceQueryRecord` with positive callbacks, requested and returned index plus usable TTL for each (use the synthesis setup for a positive discovery control if needed). Demonstrate `requiredInterface`, correct TLS and readable matching `currentPath` interface and remote endpoint before first write. Pair successful public access with the existing incompatible loopback-interface control to the same public target, requiring observed constraint rejection or unsatisfied path attributable to the constraint, never a timeout alone. No HTTP on that control. Verify the SDK header observation separately from runtime symbol presence. SDK yes and no are equally informational, absence of an observation is unavailable and leaves the required recording open |

The app checks scoped resolution, expiry, the selected interface, the remote endpoint and TLS before writing. Redirects repeat applicable gates on the same interface. Never treat a timeout, generic network error or missing path as proof of safe refusal. A confirmed breach blocks the platform even when further measurements are missing. Do not repeat an unsafe action. §9.3 gives the `macosx` and `iphoneos` SDK search and Finish sequence.

## 6. Five assumptions

| # | Assumption | Disposition from |
|---|---|---|
| S-1 | Accepted connection survives Design A listener replacement | Demonstrated active session spanning actual replacement. A short completed exchange proves nothing |
| S-2 | TLS 1.2 PSK exporter available | Actual exporter success or observed exporter failure on a suitable handshake. A binding fault alone does not decide |
| S-3 | Unlisted raw suites construct | Recorded construction result for an unlisted raw value, independent of negotiated suite |
| S-4 | `dnssd` module name | Compilation of the importing sources or attributed module error on the intended targets |
| S-5 | XcodeGen `supportedDestinations` | Both platforms from one generation or a demonstrated generation defect |

The report separates derived facts (authenticated A sessions for S-2, observed suite construction for S-3, accepted builds for S-4 and S-5) from your observations. For S-1 use only direct evidence of a session active across actual listener replacement. Do not prolong the protocol to force an observation. Use the `assumption` examples in §9.3 for supported observations of S-1 through S-5, especially S-1 and S-3. If the fact is unavailable, leave it unreported. Without evidence the report says `not reached`. A supported negative or conflict gives `not held`. Other supported evidence gives `held` only in its observed scope. Nothing entered here replaces a required test. `observe` is informational only.

## 7. What to return

Use §9.5. A current set consists of exactly `return-mac.json`, `return-iphone.json`, `return-ipad.json` and `return-run.json` under one fresh directory. Send those four files together once local confirmation succeeds. [Results](RESULTS.md) explains the fields, scope and diagnostic fallback.

## 8. How to read the sheet

The quoted commands and UI labels are for you on the Mac and proof devices. The command reference is in the [harness README](../README.md). A-n numbers identify open Apple observations in [the remediation plan](../../plans/R2m-fix1.md) §13. D-78 and D-79 describe the evidence rules in §4 of that plan. Use the local report to check gaps, including pending actions, earlier tries, failed assumptions and unavailable evidence.

## 9. Attempt 3 owner sheet

**One rule for rebuilds.** A try is one worktree, one run and one build per device. A new build of any device means a new try with the next number, with its own worktree, run and folders. Preserve earlier tries without reuse, with later observations or corrections appended only to their own history. Reinstalling the run's own build isn’t a build but requires the §9.2 replacement procedure. A same-build retry of an N-1 cell uses a new nonce, and a same-build retry of an E-1 case a new attempt.

Use the full requested SHA. Replace every angle-bracket placeholder before running a command. Use `mac`, `iphone` or `ipad` for a device. Run harness commands (except trusted recovery per §9.1) from the try's worktree after successful activation, using `swift run lisa-verify`. Stop at a failed command and follow its recovery instructions. A failed start may leave the previous shell values intact. Never continue with those values or a previous `APP`.

### 9.0 Once

- On the iPhone and iPad enable Developer Mode and Settings › Developer › Enable UI Automation.
- Get each UDID from Window › Devices and Simulators, or, in a try's worktree, from `xcodebuild -project Apps/Lisa.xcodeproj -scheme LisaProof -showdestinations` (A-12).
- If you use a `Signing.local.xcconfig`, keep it in your main checkout's `Apps/Config/`. The start script copies it into each worktree before setup.
- If an earlier window build there showed no device fields (A-2), use the command line for the affected devices from the start of a try, and keep the window for the Mac.
- Use zsh (macOS’s default) or bash. Confirm successful activation in your own shell (A-22). The start script always runs under `bash`.
- **Don't use Product › Run for X1.**

### 9.1 Start a new try

**Attempt 3 after [amendment 3](../../plans/R2m-fix1-amendment3.md).** Use the full corrected commit from the handoff and the next unused try number (`6` if unused). Qualify all three destinations again in this one run. Preserve all prior tries. Never transfer a build, checkpoint or evidence. Try 1's refused attachment and spent checkpoint stand. [Amendment 1](../../plans/R2m-fix1-amendment1.md) still applies to new window logs.

**Preserve Try 5.** The iPhone pass belongs to that try. A second instance of its result was present under iPad DerivedData. The iPad pre-build check refused before issuing a checkpoint. There was no iPad build or smoke failure. Keep both bundles, the ledger and all other evidence in place. Do not attempt another action in Try 5. If diagnostics are needed, use only its trusted original checkout and §9.5 or the trusted status route below with its original revision `172292f9cd09fb7c492905fb74f064f5aefa7aea`. Keep [amendment 2](../../plans/R2m-fix1-amendment2.md)'s runtime check on every new build.

**Try 3 failure recording only.** At diagnosis the Mac test failed, its test checkpoint was still open and ingestion was unconfirmed. A bundle alone cannot confirm ingestion. If the original execution worktree is still valid, follow the trusted recovery instructions below for try `3` at `3162064baca32e216185bfffdfdf244362301fb3`. After validated activation check `swift run lisa-verify report "$RUN"`. If the original Mac action still needs recording, use `swift run lisa-verify read-xcresult "$RUN" OV-APPLE-X1-01` on that original output, then run report separately even on a nonzero exit (§9.2 step 8). Preserve the failed result. Never retest it, reset a checkpoint or modify the bundle. If the original worktree is unavailable or invalid, use only trusted status and diagnostic export as available. A recovery checkout cannot restore credit. Return to your main checkout before starting fresh.

Run the script from the requested commit. Your main checkout only needs that commit available in its local history. Substitute your main checkout path and the values described below. Use the fetch line only if your remote has that commit.

```sh
cd ~/lisa                                   # your main Lisa checkout
git fetch origin                            # or however you receive the commit
SCRIPT="$(git show <commit>:Harness/scripts/x1-start-try.sh)" && ENV_FILE="$(bash -c "$SCRIPT" x1-start-try <n> <commit>)" && [ -n "$ENV_FILE" ] && source "$ENV_FILE"
```

Substitute the full lowercase 40-hexadecimal commit in both places on the third line and replace `<n>` with the next unused try number. Keep it on one line so each part depends on the preceding success. A commit without the script, a refused try number or a failed step sources nothing, so earlier variables may still be set. Stop there. Never continue in an older try by accident.

- By default the script notes the try in `~/LisaVerify/x1a3/tries.jsonl`, creates `~/LisaVerify/x1a3/try-<n>/` and `~/lisa-x1a3-try<n>/`, both exclusively claimed, with Git creating the child `worktree/` under the second, records in the try folder the worktree, the harness home and the CLI it uses, checks the commit and the clean tree, copies your signing file, creates the X1 run, generates the project, records the generation, records the setup as complete, and only after validation publishes `env.sh`.
- **On a failure,** inspect the message and ledger. The script records the failing step when possible, writing `FAILED` only into a try folder it created itself. Nothing is sourced. Start the next try number after fixing the cause.
- **On success,** the line sources the new try's `env.sh`, which sets `RUN`, `TRY` and `LISA_VERIFY_HOME` and moves to the worktree.
- **Trusted checkout for recovery.** Use a separate intact checkout of the requested full commit if already available. Your main checkout need only have the commit object to start a try. If it lacks that harness version and you have no trusted matching checkout, use the following once from the trusted main repository. Substitute the full commit and a fresh unused suffix. This creates an owner-only detached recovery checkout, separate from all try destinations. Stop on any failure and preserve the claimed parent.

  ```sh
  RECOVERY="$HOME/lisa-x1-recovery-<fresh>" &&
  mkdir -m 700 "$RECOVERY" &&
  git worktree add --detach "$RECOVERY/worktree" <commit> &&
  cd "$RECOVERY/worktree"
  ```

  Before invoking Swift for recovery run `git rev-parse --show-toplevel`, `git rev-parse HEAD` and `git status --porcelain` there. Require all three commands to succeed, the expected root, exact requested commit and empty status. If any check fails, stop. Never enter a failed or unverified try to get a harness. No signing copy, generation, try registration or run creation in the recovery checkout. If the trusted revision is unavailable, preserve the state until it is available.
- **In another terminal window for the same try, or after an interruption,** ask the harness for the try's recorded state before sourcing anything. Use the original try number.

  ```sh
  # Run from an intact trusted checkout of the requested commit. Never enter a failed claim.
  swift run lisa-verify x1-status --try "${LISA_X1_TRY_ROOT:-$HOME/LisaVerify/x1a3}/try-<n>"
  ```

  Substitute the try number once. Use the original `LISA_X1_TRY_ROOT` if customized. Worktree and home come from the recorded state, independently of inherited `RUN`, `TRY` or `LISA_VERIFY_HOME`.
  - **Complete and activation validated.** Look for “Complete” and “Source only this validated file”. Use `source "<printed-path>"`. Stop on any error, including failed directory entry. Check `pwd`, `RUN`, `TRY` and `LISA_VERIFY_HOME` against the status output before continuing. Never fall back to old variables or a saved path. If blocked, preserve both files, take the diagnostic route below and start fresh.
  - Otherwise, the message names what is missing and the state the try stopped in. If the try has a run, it also prints that run's diagnostic export command (§9.5), with every path filled in. Never source a file from such a try, even an `env.sh` left behind. Use the next try number.
  - **If `cd` fails,** check the recorded root and try number. A missing worktree alone cannot prove that no run exists. From another intact checkout of the requested revision use `swift run lisa-verify x1-status --try <absolute-try-folder>`. If necessary use its printed diagnostic arguments there with the recorded home. A missing or changed original checkout cannot support sign-off. Preserve it and use a new try.

### 9.2 Qualify My Mac, then the iPhone, then the iPad

**Run only one line at a time.** In the try’s terminal choose the line for the destination you’re about to qualify. Finish that entire destination before setting up the next. Use either the window route or the CLI for a given destination. Never switch routes after a build attempt in the same try.

```sh
D=mac;    CASE=OV-APPLE-X1-01; PLAN=X1-macOS
D=iphone; CASE=OV-APPLE-X1-02; PLAN=X1-iOS; UDID='<iPhone UDID>'
D=ipad;   CASE=OV-APPLE-X1-03; PLAN=X1-iOS; UDID='<iPad UDID>'
```

**In Xcode's window (preferred).** The harness refuses any step out of this order. Run `swift run lisa-verify report "$RUN" --prepare-window "$D" --try "$TRY"`. Require the fresh folder and printed DerivedData path for this try. A binding refusal before preparation consumes nothing. Recover the intended session via §9.1. Never reuse an existing or partially prepared folder after a failed claim. For the first destination, open the try's project with `open Apps/Lisa.xcodeproj`, after closing any Lisa project from another checkout. A build from another checkout's project uses up the try.
1. Under File › Project Settings… › Derived Data choose Custom Location and enter the path printed above.
2. Choose scheme LisaProof, the physical device and Product › Test Plan › the plan named by `$PLAN`.
3. Run `swift run lisa-verify report "$RUN" --before-build "$D"`. Require success and `Pending <device> build checkpoint <id>` for this destination. Immediately choose Product › Build For › Testing once. Keep the worktree fixed. A dirty, wrong or unreadable checkout disqualifies this try even if restored. Keep the evidence and use §9.5 diagnostics.
   - **Changing destinations.** Keep the prior device’s folders intact. With a historical result in the new location you may first see `Verified 1 pre-existing result copy from iphone. No ipad action or verification credit attributed to this copy.` The count and sources can vary. Only the pending checkpoint line authorizes the build. The harness verified the recorded source action and both bundles. Each destination still needs its own build and smoke action.
   - **Stop on refusal or interrupted output.** An unsafe location, existing product or test-run file, unknown, unreadable, changed or conflicting result prevents admission. No new checkpoint is issued on inspection refusal. Run plain `swift run lisa-verify report "$RUN"` to check for any earlier or interrupted reservation. Preserve all output and use §9.5 diagnostics. Never clean DerivedData, move a result or repeat a build to make the check pass. For unresolved evidence or uncertain build status use §9.1 with a fresh number. For the CLI fallback select it **before** window preparation for that destination in the fresh try.
4. **The log.** In Report navigator choose that build, All and All Messages. Export to the fresh `$TRY/$D/build.txt`. If you already saved this exact hand export elsewhere, leave it there and substitute its quoted absolute path only for the `--log` value below. Keep this try’s original DerivedData and checkpoint. Never move a receipted log for attachment.
5. **Attach the build.**
   - On My Mac run `swift run lisa-verify attach-build "$RUN" $CASE --log "$TRY/$D/build.txt" --derived-data "$TRY/$D/dd"`
   - On iPhone or iPad run the same command, with `--device "$UDID"` added.
   - **Window identity (A-3).** Keep the entire All Messages export, including repeated lines and blank lines. When the count differs from one, the harness prints the total and the number of distinct records. Identical copies can represent one action only in a successful window export. On acceptance of repeats, expect a notice followed by the verified script path. Counts alone give no credit. Missing, malformed, conflicting or mismatched identities cannot establish success. A refusal after admission spends the checkpoint. Follow recovery below.
   - **Accepted.** Check that the printed path is exactly `$TRY/$D/paths.sh` for the active run and device. Only then run `. "$TRY/$D/paths.sh"` to set `APP`. Stop on a mismatch or sourcing error. Never source a file just because it exists or sits next to a log.
   - **Recovery.** A pre-admission binding refusal leaves the original checkpoint outstanding. Use §9.1 and report to confirm the correct try and pending intent before attaching that same action. Never rebuild in this try. If the binding or printed path cannot be verified, sourcing fails, or an admitted attachment collides, fails to write or is interrupted without confirmed acceptance, preserve the files, use §9.5 diagnostics and start a fresh try. Never replace a script or reuse a spent checkpoint.
   - For a failed build attach its log the same way. It decides E-2 only when the harness owns it, proves its destination and finds a compile or link failure (D-78 item 5). On the Mac require attribution to this Mac’s macosx action and canonical DerivedData. A hand log’s own location never proves the destination. Only a compile or link error also proves the required class. On the iPhone or iPad, a window log also needs its identity line naming that device, which it has only if the identity script ran. Otherwise it is kept as a diagnostic, and E-2 waits, with the available attribution details in its cause. Either way this device takes no other build in this try. For a decisive record of a failure the window log can't give, start a new try and build this device with `x1-cli`, whose own receipt proves the device it built for, even without device fields.
   - If blocked or refused after admission, including “start a new try and use x1-cli for this device”, end the try. Run the §9.1 commands with the next `<n>`. In the new try, **every destination is done again**, since a run holds one build per device and N-1 and E-1 need all three in one run. You can keep the Mac on the window route. Use `x1-cli` for a blocked device and for any other device lacking destination fields. The harness discloses the old try separately.
   - The independent hand-attached xcodebuild fallback is only for a separately logged action with this same pre-build checkpoint, paths and identity checks. A receipted CLI log always binds by its finalized receipt if consistent. Missing optional device fields or invocation alone never block it. Do not copy or repurpose an interrupted log.
6. **Run strict preflight.**
   - On My Mac run `swift run lisa-verify preflight apple --app "$APP" --run "$RUN" --case $CASE`
   - On iPhone or iPad run `swift run lisa-verify preflight apple --app "$APP" --run "$RUN" --case $CASE --device "$UDID"`

   Require `ready`. On failure check the printed reasons. Only correct the environment and repeat with the same product. Any rebuild or changed product requires a fresh try. On Mac note the local installation token. On mobile note pending verification. The token becomes available at step 9. Plain report retrieves current state without issuing a replacement.
7. Run `swift run lisa-verify report "$RUN" --before-test "$D"`. On success immediately choose Product › Perform Action › Test Without Building.
8. Read the result with `swift run lisa-verify read-xcresult "$RUN" $CASE`. It reads every new bundle in this device's folders, oldest first, so run it after each test action, including a failure.
   - **Only historical copies.** “nothing to record” leaves a pending test outstanding. Never point `--xcresult` at a historical copy. Verify the new action has ended and follow the new-output, absence or reconciliation rules below. A copy cannot close or resolve a test.
   - **Runtime identity.** A successful build, accepted attachment and ready preflight precede this check. On Results the test needs one identified element and one complete, consistent identity from its label or string value. Only the full runtime text can supply `lisa-proof-app-build`. The visible prefixes alone cannot. The verifier checks this attachment against the accepted build and checks expansion independently.
   - **Stop qualification on an identity failure.** Missing or ambiguous element, no usable text, incomplete or malformed identity, or conflicting representations are XCTest failures. A missing required attachment on a passing run or a mismatch also blocks qualification. Preserve the bundle and private diagnostics. Step 8 can record a failure and then exit nonzero. Run `swift run lisa-verify report "$RUN"` separately. Use §9.5 diagnostics and report the failure category. Never fill in an attachment, use a screenshot as evidence or retry a proven failure as a tooling gap. Wait for correction and a fresh try.
   - **On the first passing run,** expect `passed` and `pending qualification` before E-2. The row becomes PASS after the installation checks and step 10, absent other blockers.
   - **A failed or crashed run** is recorded as such, and so is a bundle that tested another build, device, plan, runner, configuration or test selection ("mismatch").
   - **If a test action ended without a bundle,** record it with `swift run lisa-verify read-xcresult "$RUN" $CASE --no-bundle --observed "…"`, saying what Xcode showed, without names, paths or identifiers.
   - Also run step 8 for a truncated result. If a test remains pending, read `swift run lisa-verify report "$RUN"`. Only if Xcode has ended this exact action and the single new artifact is unambiguously its output, with no possible delayed work, run `swift run lisa-verify read-xcresult "$RUN" $CASE --reconcile-window-test <printed-checkpoint> --observed "Test ended with this truncated output"`. Expect “test reconciled, later pass required unless original fully adjudicated”. On ambiguity or refusal preserve diagnostics and start fresh. Never claim absence for a present artifact.
   - If an updated original artifact now proves the complete passing action, ingest it and check for direct adjudication. Otherwise only for unresolved tooling after closure repeat steps 7–8 with a fresh checkpoint on this same product. Require a distinct pass starting strictly after the displayed reference. Discovery alone never starts that clock. Re-ingest anything flagged unread or newly readable, even after recovery. Report every crash, mismatch or failure and stop the qualifying path if any remains. Keep raw bundles intact. The [smoke evidence rules](RESULTS.md) describe what qualifies.
9. **Launch the tested build.** "This build" must show the preflight's prefixes.
   - On the Mac quit LisaProof if it is running, then `open "$APP"`. If "This build" differs, run step 6’s `preflight` again. If it no longer ends with `ready`, preserve diagnostics and use a new try. Otherwise quit LisaProof and `open "$APP"` again. Nothing is installed on the Mac. The self-check must compare the actual launched location and metadata to the preflighted signed app.
   - **iPhone and iPad, including CLI and tests-only.** After the last test has ended and been recorded, or when you have confirmed that explicit installation on the reserved issuance has finished, with the intended device connected and unlocked, run `swift run lisa-verify preflight apple --installed --app "$APP" --run "$RUN" --case "$CASE" --device "$UDID"`. Submitting the command confirms that no installation is still running. Require “installed match” and note the current token. Launch from the home screen. A match checks the installed identifier and available version information only. Check “This build” independently.
   - If the device is locked, disconnected or output unavailable, correct the access problem and repeat the read on the same unchanged installation. For an ambiguous or unsupported format preserve the redacted reason and leave qualification open. For wrong arguments reactivate the intended try and use the recorded target. Absence after a match retires the binding. For a missing app, confirmed discrepancy or different launch, repeat step 6. If it stops, preserve diagnostics and start fresh. If ready, follow the replacement rule before installing that exact product with `xcrun devicectl device install app --device "$UDID" "$APP"` or Devices and Simulators › Installed Apps › +. Repeat step 9. If the discrepancy persists, stop and return diagnostics. No rebuild.
10. **Record the self-check.**
    - enter `$RUN` and the current device installation token from step 9, Mac ready preflight or report under Results. Verify the installation status. Ordinary relaunch uses the same binding.
    - press "Run the portable-module check and write its record".
    - "Export results.jsonl" in Results (the self-check is a result, no separate evidence entry required). Transfer each export to a fresh location on your Mac.
    - `swift run lisa-verify import-diagnostics "$RUN" <file>`.
11. Read the report with `swift run lisa-verify report "$RUN"`. Go on to the next destination once this device's E-2 row and smoke row are both PASS.
    - **Replacement rule, also for the CLI.** Before reinstall or restore, or immediately on discovering loss, ambiguity or a changed installation, stop dependent work. Preserve and import outstanding files where possible. Run `swift run lisa-verify attempt "$RUN" install --device "$D"` once, even if the accepted build is unchanged. Check the new pending sequence and invalidations in report. Resume the pending sequence without issuing again. Reuse only the preflight-ready product. After installation, when launching in step 9, recover pending diagnostics and check the existing identity and roster before any creation. For conflicting markers, preserve all diagnostic evidence. Confirm the actual device, signed product and unchanged identity and roster before issuing a replacement. If those are established, use a fresh issuance for the disputed binding. Only after reconciling a replacement enable **Verified replacement issuance and unchanged enrollment** in Results before the self-check. Lost continuity or a broken issuance journal requires a new try. Repeat steps 9–11. A delayed check from the old installation cannot reactivate it.
    - Follow the reported gaps. Redo dependent permissions, both endpoints of affected paired work, actor or witness cleanup, and affected FETCH with fresh issuances. Keep unaffected work. Stop sharing any previous set. A genuine prior failure remains on record.
    - **If a row is FAIL,** X1 can't pass in this try. Carry on with the other destinations to collect their evidence for the fix, or stop. Either way, end the try with §9.5.
    - **If a row is waiting or open,** its cause says what is missing.

**Equivalent command-line workflow**

- Always use the recorded try with the matching run from its activated worktree. A binding error, including on `--tests-only`, must occur before any reservation or tool action. Revalidate via §9.1 and retry the intended command only after checking report for outstanding actions.
- On My Mac run `swift run lisa-verify x1-cli "$RUN" mac --try "$TRY"`
- On iPhone or iPad run `swift run lisa-verify x1-cli "$RUN" $D --try "$TRY" --udid "$UDID"`

After success use step 5’s accepted-path check and sourcing command, then steps 9–11 including the mobile installed read. The same check applies after a tests-only retry. During manual recovery use the reported installation sequence and current token only. Never source an unconfirmed script. For a wrong path or failed attachment after admission, preserve diagnostics and use a fresh try. For a prior accepted build follow the interruption and test recovery rules below.
- It runs steps 1–8 above, each logged to a new file, with a receipt for its build log. Leave that log where `x1-cli` wrote it. A copy elsewhere is never owned by the receipt.
- If a step fails, the command stops at the first failure, after recording it. A failed test action is read before it stops. With no readable bundle it records "tooling failure, unresolved", and you may rerun only the tests with the same command above with `--tests-only` appended on the existing accepted build. If `x1-cli` itself is interrupted before it finishes the build, nothing can be attached for that device in this try, by hand or otherwise. Start the next try.
- **If it stopped after a `ready` preflight** (a test failure), check report separately. Step 8's identity stop applies here too. For independent E-2 diagnostics only, source the paths as above, then steps 9–11 including the installed read still decide E-2. They cannot reverse a smoke failure.
- **An existing destination folder on an initial build** is refused.
- After a lost window checkpoint, use the outstanding action’s evidence if available. If the build cannot be attributed, preserve diagnostics and start another try. After a test interruption record the bundle (including §9.2 step 8 reconciliation) or confirmed absence before repeating. For an interrupted CLI test verify that Xcode’s action ended, then append `--tests-only` to the same command to reconcile and retry. Type `ENDED` only when the CLI prompts and you have verified termination. If termination cannot be established start another try. Never issue a second build in that try.
- A mobile test retry can install again. Starting it after an observed installation invalidates those prior positive dependencies immediately. Use the new pending sequence shown in report, repeat the installed check and self-check, then address reported gaps. A failed or interrupted action never authorizes reusing historical positive evidence.

### 9.3 N-1 and E-1, in the same run, once all three E-2 rows are PASS

- **Before the first cell**, check the roster. Use §3’s initial provisioning steps only for devices without prior enrollment. Existing participants keep their identities and share their existing setup and cards. For a replacement first follow §9.2 step 11.

  For an existing enrollment first check the unchanged identity and cards against the existing roster. Restore only known roster cards. Never silently replace a missing identity.

- **Actual conditions on both screens.** Use Nearby › **Actual condition** before each opening and again **before** each closure. It resets to `unknown`. Choose `other` for a known change, `unknown` for uncertainty. For every paired round below, including probes and cleanup sessions, agree on the displayed next round number, participants, mode and direction. Before Start or Repeat round confirm what each device actually observes, including Internet isolation or no AP as directed. At completion use the closing choice on Stop or Arm, Close round for the probe, Close baseline and Finish exercise for A-27 to confirm the interval or record change or uncertainty. After an intentional interruption confirm the named gap, select the restored original condition on both, press Resume, then close the successor separately. If numbers disagree, a device rejoined another network or the condition is uncertain, retain the observations and use the applicable retry below after correcting setup. Cleanup requires a fresh diagnostic ID and probe repetitions remain bounded. If the round histories cannot be reconciled, finish and reissue the affected work. Check report for missing confirmations. No per-connection form is needed. If editing stays locked after Stop, wait for pending events, then Finish the saved context before changing the case or design. If Finish cannot be completed, preserve the available files, use **Abandon context · fresh nonce required** only when the control permits it, and reissue the affected work.
- **Returning device evidence to the Mac.** For every probe or cell, both participants press “Finish cell: write the result record” even if short. For FETCH press “Finish case: write the result record”. For permission or cleanup use “Finish exercise” on each participating device. After every Finish, use Results to export **both** `results.jsonl` and `evidence.jsonl` into fresh local folders and run `swift run lisa-verify import-diagnostics "$RUN" <file>` once per file. The exercise summaries for permission and cleanup live only in evidence. The results file already contains E-2. Re-export both after any late observations. Run `swift run lisa-verify report "$RUN"` and resolve missing inputs. Raw files stay on your devices.
- **Permission, before the first nearby operation on each device.** Run `swift run lisa-verify attempt "$RUN" permission --device <d> --check prompt`. Enter its ID under Results › Permission, arm Prompt and press Check in the foreground. Set **Prompt** and **Choice or Settings** to your observations, including the Settings state if no prompt appeared. Press **Record observation**. Wait for the app’s permission state, then Finish and import. If denied, allow Local Network again in Settings and press **Restored in Settings · confirm and check once** in Results. Require ready before proceeding.
  - Repeat the command with `--check denial`. Arm Denial with the new ID. Deny Local Network in Settings. Return to the foreground, use Check once, set **Choice or Settings** and **Unavailable displayed**, then press **Record observation**. The app may already have observed denial. Wait for the retry monitor's observed count and completed interval (five seconds in the foreground). Restore access in Settings, confirm restoration and wait for ready. Finish and import. If the OS restarts the app, resume the saved exercise. If an interval wasn't observed, leave it open.
  - To correct a denial, issue only a fresh denial attempt and repeat it. An issued empty attempt waits. Do not change a cell nonce to clear permission history. Do not reset an installation to manufacture a prompt.

- **Design A's probe, once per current Mac–iPhone qualification pair, before any Design A cell (D-79 item 8),** on the Mac and the iPhone only, on shared Wi-Fi, with Design A selected. Leave **Rejoin without discovery secret** and **Probe listener PSK selection block** off. The probe never passes or fails a cell, and it says nothing about the iPad or the other conditions. For each of `OV-NEAR-PROBE-A-01`, `OV-NEAR-PROBE-A-02` and `OV-NEAR-PROBE-A-03` in turn, issue a separate nonce.
  1. Run `swift run lisa-verify pair-session <probe case> --design A --run "$RUN"`. It prints each device's role, and the fault and suite policy each device must carry.
  2. On both devices, enter the run ID, probe case, role, pair, condition and nonce as for a cell, and set the printed fault and suites.
  3. Start both. Follow `swift run lisa-verify guide <probe case>`. Wait for terminal connections, then press **Close round** on both and record the interval. Compare the two visible histories for the same case, nonce and round numbers. Each shows raw terminal events, **provisional local candidates** by direction, closures and exclusions. Count only rounds whose openings and closures agree on both ends. Sum distinct candidate connections within those rounds separately for each device’s incoming and outgoing directions. Multiple eligible connections in one round count separately. No authenticated peer exchange is needed to compare screens.
     - Stop when each of the four totals reaches three, after six rounds, or on a stall (60 seconds without progress). If short and within bounds, press **Repeat round** on both under this nonce. It starts another interval under the same settings. The app respects backoff and never repeats automatically. Count authenticated terminal A-03 connections even after deduplication. Never use a refusal to satisfy A-03.
     - If stalled, the app closes the interval as unknown. On disagreement or missing data use **Close round** with the actual observation to end a running round. Record unknown where necessary. Finish remains available even if short. A qualified A-01 latch still calls for real-cell confirmation independently of counts. Do not force further attempts to produce it.
  4. Finish, export and import on both devices, as for a cell. Importing a later export as well is safe. Each connection counts once. Report alone computes jointly admissible totals and reasons. Late exports can supply existing facts only. Do not add rounds after Finish.

  Then check the probe outcome with `swift run lisa-verify report "$RUN"`.
  - **`tls-completed-unenrolled`.** Run A’s real `OV-NEAR-MI-01` confirmation starting with the identity trial in each direction. Report the real result independently. A decisive failure fixes the technical verdict. Never infer it from the probe.
  - **`diagnostic-pattern-observed` or `inconclusive`** require you to pause and review A’s evidence. No probe result establishes A’s identity PASS. A pause can continue alongside B but keeps coverage open (A-26). After correcting an identified setup problem a case left short may be run once more under a new `pair-session`. Only its latest nonce is judged.
  - For **`waiting`** a case still lacks its nonce or a device’s Finish record. Finish it and read the report again. Design B's cells never wait for the probe.
- **N-1 cells.** For full coverage complete both A and B sweeps, incorporating the indicated real confirmation into its cell. If paused or unsafe, list the gaps and keep conclusions provisional. Run each design on MI, MP and IP, each under 01 shared Wi-Fi, 02 shared Wi-Fi with router Internet disconnected and 03 no AP (Wi-Fi and Bluetooth on, joined to no network). Keep the third proof stopped. The case format is `OV-NEAR-MI-01`, `OV-NEAR-MP-02` and so on. MI is Mac–iPhone, MP is Mac–iPad and IP is iPhone–iPad. Confirm the actual condition on both screens for each exercise. A wrong or unknown condition cannot qualify a positive observation.
  1. Run `swift run lisa-verify pair-session <cell> --design B --run "$RUN"` (substitute A for the A sweep and confirmation), then `swift run lisa-verify guide <cell>`. Use the pair in printed order and printed condition. Optional `--devices` and `--condition` must match.
  2. Enter Run ID, base Case ID (without a role suffix), Role, Devices (comma-separated without spaces), Condition and Session nonce on both Results tabs. Keep the verified installation token. Choose design in Nearby, check the mirrored harness role, leave rejoin and selection probe off, use forward-secret-only for real A. When a round is running press Stop on both **before** changing faults. Use a fresh Start for each direction, preserving the cell nonce. Keep both foreground except for the instructed interruption.
  3. If confirming A, exercise the A identity fault both ways first. Retain those directions under this nonce. For each full cell on **either** design complete steps 4–6 with every applicable refusal and both headers. Skip only directions already measured in that cell. If pausing for review or stopping for safety, Stop, Finish and import immediately and list the omitted work. A bounded confirmation alone is partial. Never repeat a proven violation for coverage.
  4. In a healthy round choose Fault `none` and Start both within a second. Check Nearby › Connections for peer labels, matching surviving code, deduplication, TLS and completion of 100 timed frames, budget frame and 20 clock exchanges. If there was no overlap, Stop and repeat the healthy round up to twice. If still missing, leave deduplication open and continue with the other exercises. Choose the same shared timing code on both before Finish. Wait for the displayed completion, never guess from the code alone.
  5. Exercise both reconnect triggers separately under this nonce. An ordinary Stop and Start earns neither check.
     - For **kill**, after a healthy baseline without intervening Stop choose the same actor and `kill` in Exercise on both. Select the closing conditions and press Arm on both. Compare the baseline code and wait for both saved acknowledgments. Force-quit only the actor. Reopen that build (§9.2 step 9), recover the pending exercise and verify **New process yes** on the actor. Complete the recovery below before attempting Wi-Fi.
     - **Recovery after either action.** Press **Confirm observed action** on both only after observing the action. Select the restored condition, Resume on both and wait for the new matching authenticated code and completion. Select the closing condition and press Stop on both. If interrupted unexpectedly, Abort and repeat once from a new healthy baseline, then record any gap.
     - For **Wi-Fi**, Start both fault-free for a fresh healthy baseline. Follow the same Arm and saved acknowledgment steps with `wifi-toggle`. Turn Wi-Fi off and on in Settings on the actor and return to the original network condition. Complete the recovery above on both devices.
  6. After the applicable rounds below, Stop, verify the selected timing code if available, Finish and import from both. Check the report for each direction. Before any cell retry import even failing evidence locally. A fresh `pair-session` replaces ordinary cell checks only. Permission has its own retries. Any proven decisive security failure survives under every later nonce, in any import order. If further testing stops, report remaining gaps under D-79.6. The three exceptions discussed in the remediation plan §1.13 remain pending. Never provoke a failure to resolve selection.

- **The refusals,** for both designs after the healthy and reconnect rounds, once per fault with each device as the faulting side. Exercise wrong exporter binding, unenrolled identity **and** unenrolled operation key separately. Leaving any one out keeps it open.
  - For each refusal and oversize direction select the named **Fault** only on its actor (`wrong-exporter-binding`, `unenrolled-identity`, `unenrolled-operation-key` or `oversize-frame-header`). On the other device set Fault to `none` and turn on **Peer injecting fault**. For B identity alone use **Trial listener** instead. Close both with Stop after terminal evidence. Stop clears these two toggles. Reset Fault yourself before changing direction or returning to healthy mode.
  - The two unenrolled faults change only the sessions the faulting device starts itself. A session the other device starts still uses enrolled keys and doesn't count, so keep both apps running for a few seconds after Start, until the faulting device has dialed.
  - For a check capable of passing, require evidence of that refusal. A dropped link, a garbled reply or an unrelated failure is recorded as such and decides nothing, so retry once under the same nonce with a fresh connection and trial where applicable. If still incomplete, preserve the gap and continue other safe exercises before Finish. An A identity trial with no positive observation stays inconclusive.
  - **In Design B, the unenrolled identity is a one-dial trial.** Run the Nearby proof on the cell's two devices only, so that the faulting device sees a single peer. On the peer select Trial listener with no fault and Start first. On the faulting device choose the fault and press Start. The app makes a fresh identity for this trial, dials that peer once, and doesn't redial. Wait for the terminal result and press Stop on both. Ordinary trial cleanup runs on completion or Stop. Each trial needs its own Start. The check sits on the refusing device, and needs the faulting device's record of the same trial under the same nonce.
  - **In Design A, the unenrolled identity can't pass** (D-79 item 3). It can only fail if a faulted dial completes TLS and the other device's first message arrives on it. The valid listener hello must be on that faulted dial. Neither a pause nor that failure waives the remaining sweep.
- **The oversize frame header, in both directions,** in each full sweep cell (a stop after step 3 leaves these directions unrun). Run once with the fault on the pair's first device, once on the second. Whichever device carries it sends the header, and the other must refuse it before allocating. Each device's record needs its own refusal. When the receiver carries the fault, that session records no timing, and that isn't a timing failure. Timing comes from completed exchanges. Use any full drive for the sender. For the receiver use only a session in which neither device carries the oversize fault. A missing direction keeps the cell open.
- **A refusal check that failed** is decisive and persists under every nonce.

- **A-27, after ordinary B trials when pursuing B eligibility.** Check `report` for at least two matched distinct ordinary presentations **by each device**. You may repeat an incomplete one-dial trial before the cell’s Finish. If the report after import still shows fewer than two, use the next applicable B cell, or redo the whole affected cell under a fresh nonce when safe. Then on shared Wi-Fi, once per actor (Mac with iPhone, iPhone with Mac, iPad with Mac), run `swift run lisa-verify attempt "$RUN" cleanup-b --device <actor> --peer <witness>`. In Results on both enter Case ID `cleanup-b`, the issued ID in **Session nonce**, Devices as `actor,witness` using the two lowercase device names in that order, Condition `shared-wifi`, and Role `sender` on the actor and `receiver` on the witness. Use B with Fault `none`, **Peer injecting fault** and **Trial listener** off and **Cleanup diagnostic** on. Preserve the ordinary roster.
  1. Confirm shared Wi-Fi and Start on both. Check the same authenticated baseline code, diagnostic ID, round, roles and enrollment comparisons. Choose the actual closing condition on both first. Both press **Close baseline** and wait for **Saved** on each screen. This persists the observation without Stop or disposal. Compare both displays. The witness stays in **Wait**. The actor selects **Witness shows Saved and the matching code**, then presses **Prepare interruption**. The app requires its own durable close, healthy baseline and acknowledgment. It cannot verify the other device’s storage. If either save is missing, Finish incomplete instead. Wait for “Trial key and certificate saved — force-quit now”. No dial uses this trial.
  2. Force-quit only the actor at that checkpoint without Stop. Reopen the same build and inspect Recovery for discovery, deletion, re-query and the unchanged enrollment. Do not provision again. On both press **Confirm intentional force-quit and return** and select the restored condition. Only with safe preservation and original conditions, Resume on both to open the successor interval, run the fresh healthy session and compare codes. Both close that interval by choosing the closing condition before **Finish exercise**. Wait for pending events and press Finish again if requested. Import both files from each. For partial results Finish records unavailable observations and permits export without a successor. The harness checks both saved histories independently.
  3. With missing or conflicting conditions, no checkpoint, normal cleanup or an interrupted sweep, record the gap. After safe recovery repeat incomplete diagnostics with a fresh ID. If preparation is interrupted, use **Abort and retain diagnostics** when instructed. Stop on residual material, inability to save or lost enrollment and return diagnostics. This exercise gives no ordinary trial, cell or reconnect credit.
- **E-1.** For each of `OV-APPLE-X1-FETCH-01` through `-09` on **each** device run `swift run lisa-verify attempt "$RUN" <case> --device <d>` and `swift run lisa-verify guide <case>`. Enter Case ID and put the attempt in **Session nonce** in Results. Follow §5 for every subcase of this case. In Fetch enter its HTTPS URL (for 09 the bare DNS name) and press **Confirm setup and Run** only with the correct prerequisites. Otherwise select **Missing prerequisite** or **Invalid setup**. Record actual listener and environment observations for that execution before Finish. Wait for each execution to end, use its observation buttons or **Observation unavailable**, and check each displayed reason. Finish once for the case after all its subcases. For 08 connect the intended split-tunnel VPN first, confirm that configuration and connectivity before Run and confirm whether it stayed connected through the last hop. For 09 use the verified synthesis network for positive discovery and run the platform controls. For the SDK comparison use `SDK=macosx` for Mac or `SDK=iphoneos` for iPhone and iPad. On the Mac run this block after setting `SDK`.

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

  Press **SDK search — declared** for a declaration or **SDK search — absent** after a successful search of the intended readable headers without one. Choose **Observation unavailable** on any lookup or search problem. Keep paths and output local.
  - Finish and import even if prerequisites are missing. For an ordinary environment or tooling gap restore the intended conditions and use a fresh attempt when safe. Never repeat a demonstrated prohibited operation to fill coverage. Stop unsafe work and list the unmeasured requirements. Do not count an unavailable network as policy enforcement. Never enter secrets or personal URLs.
  - Check latest attempt, effective verdict, required and missing measurements, blocked work and outstanding findings separately. Preserve any confirmed violation for the owner even across tries. A retry cannot clear that platform block. The affected platform requires recorded remediation and renewed proof under R2 §8.9.3.

- **Sheet assumptions.** Use §6. For example, if observed, run `swift run lisa-verify assumption "$RUN" S-1 --status not-held --observed "Accepted session ended during confirmed listener replacement"` or `swift run lisa-verify assumption "$RUN" S-3 --status held`. Supply only facts you observed. A negative needs a short redacted explanation (500 characters maximum, 280 returned). Omit names, paths and identifiers. `observe` only adds a note.

### 9.4 If a plan's target needs re-adding

1. Stop if the unchanged plan cannot be used. Keep the blocked build evidence. Needing a repair does not mean a repair occurred.
2. If you actually re-add the target or change any plan option, even temporarily, record the repair immediately (§9.5). Keep the diff locally. That try cannot verify X1.
3. A corrected plan requires a new approved commit and a fresh try.

### 9.5 At the end of a try

If you ever repaired a plan, even after an earlier declaration, record it immediately, substituting a short redacted description. It cannot be withdrawn. Use diagnostic export only.

```sh
swift run lisa-verify assumption "$RUN" test-plans --status repaired --observed "Re-added the test target"
```

**Blocked historical result.** Stop qualification and withhold any previous set. Keep both locations untouched and use the single diagnostic below. For unavailable tools restore access and repeat plain report. Continue only after the harness verifies the unchanged evidence again and outstanding actions are accounted for. A confirmed disappearance, replacement, modification, unsafe redirection or attribution conflict requires a fresh try, even if the original bytes later reappear.

After all actions, imports and corrections, stop testing and review `swift run lisa-verify report "$RUN"`. Read any outstanding bundles. For complete setup and an unrepaired try with intact provenance, declare that fact **at publication**. Use a fresh directory directly under the recorded try each time.

```sh
swift run lisa-verify export "$RUN" --redacted-set "$TRY/returns-01" --test-plans not-repaired &&
swift run lisa-verify report "$RUN"
```

The set command first checks exclusive publication against disposable targets on this volume. Require a successful control, publication and `report` showing **A-33 confirmed locally** for this exact destination and set. On failure, unsupported storage or missing confirmation, withhold the set, preserve the directory, and use a fresh directory in the same try and fresh declaration after correction. If unavailable, return diagnostics only. Never test collision on your real returns.

Share only §7’s four files together immediately after plain `swift run lisa-verify report "$RUN"` identifies that exact set as current and intact with four regular files only. Repeat report just before sharing if time has elapsed. If extra or hidden members, links, identity changes or other discrepancies appear, withhold it and use a fresh name. Never edit the old directory to recover. It can show open cases. On interruption retain all files and use `returns-02`, then the next unused number. After any further testing, discovery, correction or later import that changes evidence, recheck and replace the whole set, telling the reviewer which earlier set is obsolete. Never combine sets. Keep raw evidence local.

For a single diagnostic, including an observed checkout mismatch, repair or no declaration, use `swift run lisa-verify export "$RUN" --redacted "$TRY/diagnostic-01.json"` (optionally `--device iphone`). Use a new filename on retry. No diagnostic supports sign-off.

**If the try's setup isn't recorded complete,** run §9.1's `x1-status` line for that try. If the try has a run, it prints that run's diagnostic export command, of this form, with every value filled in and quoted. Retain any printed `--try-root` option. Use it from the trusted matching checkout in §9.1 without entering the failed try:

```sh
swift run lisa-verify export '<run-id>' --home '<harness home>' --redacted '<try folder>/return-run.json'
```

If the named file exists use a fresh suffix. It needs no `env.sh` and no repair declaration. Facts the try never reached read `unavailable`. A try without readable run metadata has nothing to export as a run. Where recorded, the next try's return lists it from the ledger with the state it stopped in.
