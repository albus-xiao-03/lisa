# Owner-test cleanup

**This is permanent decommissioning.** Only the owner may carry it out. The first confirmed host step abandons the selected evidence, including failed, invalidated and incomplete tries. No previous results, synthetic identities, enrollment, installation qualifications or session continuity can be used for sign-off afterward. No command here awards verification credit. For the Try 16 handoff, stop after independent inspection in step 12.

## Choose the scope

- `swift run lisa-verify cleanup <run-id>` lists one run and asks you to type its ID. Only this form permits `--yes`. It removes only that local run directory. Preserve ordinary X1 evidence unless deliberately decommissioning.
- Replacing an installation changes eligibility under the installation rules. Design B's **Cleanup diagnostic** and interrupted-trial recovery test the existing identity under A-27. Neither removes the whole environment.
- `swift run lisa-verify cleanup --all` previews the selected host store, historical workspaces, exports and participating devices. `--all --apply` starts or resumes decommissioning. **Do not run it to repair a test.**
- Uninstalling an app does not prove Keychain deletion. [Apple describes persistence after uninstall as an implementation detail](https://developer.apple.com/forums/thread/36442). A matching [entitled access group](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps) may still see records. An empty new container tells you nothing about another group.

## Owner procedure

### 1. Prepare the Mac

Quit Xcode, LisaProof on every device, test runners and builds. End any active harness actions. Check for old shells, background jobs and other installations using the same proof group. A checkpoint can outlive a writer. Confirm abandonment only after proving the writer stopped. Start a fresh terminal in the **primary Lisa checkout** with this amendment, outside all test worktrees. Check the revision against the handoff and use the existing Xcode, XcodeGen 2.46.0 and signing setup in [Apple project setup](../../docs/SETUP-APPLE.md). Keep the primary signing files and developer certificates.

```sh
git rev-parse HEAD
git status --short
swift run lisa-verify cleanup --help
```

Expect the delivered revision, your understood local changes only and the `--all`, `--apply`, `--authorize-device` and `--cleared` options. Stop for a wrong checkout, active process or missing tools. Never source a historical activation for cleanup.

### 2. Discover without deleting

```sh
swift run lisa-verify cleanup --all
```

Defaults are `~/LisaVerify`, `~/LisaVerify/x1a3` and the home directory containing `lisa-x1a3-tryN/worktree`. For custom locations restore the original absolute `LISA_VERIFY_HOME`, `LISA_X1_TRY_ROOT` and `LISA_X1_WORKTREE_ROOT` values first. `--home` selects only the store. All three roots are independent. Use canonical paths without links or trailing slashes. Review each additional distinct environment separately. Keep the same checkout, roots and selection options on **every** invocation through step 12. Finish one scope before starting another.

Optional selectors are repeatable. Add each after `--all` on every line below, including challenge and final commands. Keep a private note of these options.

| Option | Use |
|---|---|
| `--destination sim-1`, `--destination iphone-2` | Declare any additional historical device even when offline or already uninstalled. Use mac, iphone, ipad or sim plus a hyphen and one to five digits. |
| `--exports "/absolute/dedicated/export-folder"` | Select a separate local export file or dedicated folder outside the repository and run/try stores. Never select an entire home or shared personal folder. |
| `--derived-data "/absolute/project-derived-data"` | Select an individual shared Xcode project directory with an info.plist bound to the primary Apps/Lisa.xcodeproj. Only identified proof and runner products are candidates. Shared caches and ordinary Lisa products remain. |

Expect host counts including outstanding checkpoints, listed devices, optional hashed aliases, **OWNER ACTION REQUIRED** and **Preview only**. Review the entire history, including other signing teams, old containers and simulators. A listed device has not been cleaned. Discovery may be unavailable or miss shutdown, deleted or detached installations. Compare Xcode's Devices and Simulators locally. For a device alias compare its first ten digest characters privately with `printf '%s' "$UDID" | shasum -a 256` using its exact local identifier. Do not share identifiers. Account for each alias, including the base categories. If you cannot map one, stop before final host removal.

**BLOCKED** requires investigation. Check roots, access, invocation and run records, worktree status including ignored files, locks, dedicated product layout and unknown files. Never force removal, prune registrations, clean DerivedData, edit evidence or clear the cleanup marker. Keep disputed material and seek review. See recovery below if protected cleanup must proceed separately.

### 3. Prepare the cleanup build and abandon evidence

From the primary checkout, ensure regenerating the ignored project is safe. Preserve independent project edits. Generate without starting a run.

```sh
(cd Apps && xcodegen generate --spec project.yml)
swift run lisa-verify cleanup --all --apply
```

Review again. Enter the complete newly printed **STOPPED DISCARD** phrase only if all writers have stopped and all permanent losses are intended. Another answer cancels. A changed inventory requires another review. Expect **Evidence abandoned · OWNER ACTION REQUIRED**, with a nonzero exit because device cleanup remains. This is irreversible. No host deployment artifacts have been removed. A pending marker excludes ordinary harness work. Do not chain subsequent commands on this exit code.

```sh
open Apps/Lisa.xcodeproj
```

Select **LisaProofCleanup**, then **Edit Scheme → Run → Arguments**. Confirm `--lisa-proof-cleanup` is enabled *before* Run. Use the same development signing prefix and entitled proof access group as the original installation. Use **Product → Run**, never Test. Do not launch by tapping the icon. A launch without the argument starts ordinary verification initialization.

The scheme uses LisaProof itself, including after deletion. Use the current `dev.albusxiao.lisa.proof` identifier. For an older surviving `org.example.lisa.proof` container use the same generated LisaProof target with its Debug **Product Bundle Identifier** set in Xcode to that historical value and the matching authorized signing team. Repeat for each previously used installation and prefix. Restore the generated setting afterward. No app source edit is needed. The group must expand to the original signing prefix followed by `org.example.lisa.proof`. If the Apple profile, group, container or signing prefix is unavailable, record **UNAVAILABLE**, keep deployment support and stop that path. Do not change security settings.

### 4. Mac protected storage

Choose **My Mac → Product → Run**. Expect **LisaProof cleanup**, even with damaged enrollment. If ordinary proof navigation or the recovery error appears, stop immediately, check the scheme argument and relaunch in cleanup mode. The normal banner's **Cleanup instructions** is help only.

1. Select **Inspect this installation**. Review the counts for credentials, TLS keys, certificates, preferences and local files. If all are **ALREADY ABSENT**, skip deletion and independently recheck in step 8.
2. For eligible data, use the eight uppercase characters on this screen as `CHALLENGE`. In the original terminal run the following with your unchanged selectors.

```sh
printf 'Enter the eight characters from LisaProof\n'
read -r CHALLENGE
swift run lisa-verify cleanup --all --authorize-device "$CHALLENGE"
```

3. Enter the entire **DISCARD** response, including the space, into the app. Select **Discard proof data** only on the intended destination. **Cancel** leaves that installation intact. A fresh inspection needs a fresh response. This is a deliberate interaction check, not a remote certificate of deletion.
4. Expect **REMOVED AND VERIFIED** or **ALREADY ABSENT** for each category. On any other result retain the installation and consult recovery. Stop the app using Xcode.

### 5. Physical iPhone

Select the unlocked physical iPhone in the same scheme and Run. This installs the cleanup-capable app if the previous copy was deleted. Repeat all of step 4 locally, including a new challenge if needed. A matching installed product or the Try 16 smoke pass cannot establish absence. Stop for a missing entitlement, lock, identity ambiguity or unverified result.

### 6. Physical iPad

Select the physical iPad and repeat step 4 with its own inspection. Expect the same local status categories. Never infer its outcome from iPhone or Mac. Leave it pending if offline.

### 7. Historical simulators and other destinations

Inspect **Window → Devices and Simulators** and, locally, `xcrun simctl list devices`. For each previously used simulator, select that destination under **LisaProofCleanup**, Run and repeat step 4. This requires no Secure Enclave provisioning. If an unavailable runtime, simulator entitlement or signing group prevents inspection, report it as unresolved. Do not erase simulators. Repeat steps 4–6 for other physical installations. A missing device remains unresolved.

### 8. Independent verification on each device

Stop and relaunch through the cleanup scheme. Select **Inspect this installation** again. Require all five counts zero with **ALREADY ABSENT** and no errors. Record the destination aliases and group coverage privately. If material reappears, another writer may be active. Stop, quiesce it and repeat discovery. Do not switch to the ordinary scheme to check deletion.

### 9. Remove proof applications and dedicated runners

Only after protected storage is clear on every affected installation, stop the scheme. On physical mobile devices use **Delete App** for Lisa Proof and the dedicated LisaOwnerUITests runner if present, or remove those specific installed applications in Xcode's device window. On simulators use **Delete App** or `xcrun simctl uninstall "$SIMULATOR_UDID" dev.albusxiao.lisa.proof` with the actual simulator identifier and actual installed bundle ID. Remove only the identified proof runner. On Mac quit LisaProof, use Finder to remove independently installed LisaProof and dedicated runner copies after checking identity. Leave host-managed products for step 10. Check the inventories again. Preserve LisaMac, LisaCompanion and all unrelated apps. Quit Xcode and other writers.

### 10. Host-side removal

```sh
swift run lisa-verify cleanup --all
swift run lisa-verify cleanup --all --apply --cleared mac --cleared iphone --cleared ipad
```

For the second line append **one** `--cleared` per extra required alias, for example `--cleared sim-1`, in addition to unchanged selection options. Include every alias marked **OWNER ACTION REQUIRED**, even if one device corresponds to both a category and a historical digest. These declarations mean you personally checked the protected resources and handled removal. They never attest a remote verification by the harness. Do not declare missing devices. A new destination can require another first-phase review without clearances.

Expect a new **STOPPED DISCARD** confirmation and a recheck before removal. Require **Selected host resources verified absent** and review all residuals. A blocked or interrupted operation requires rediscovery. The original configuration, source checkout and signing settings stay in place.

### 11. External copies and residuals

The default export selection includes the ignored `OwnerTests-Results/` in the primary checkout. Older Report navigator build text needs proof target evidence. Historical test bundles require a recognized file inventory and an independent read of the X1 plan, proof runner and smoke methods. Generic filenames alone never select evidence. Tracked material, mixed contents and unknown formats require separate review. Preserve any unrelated files.

Review Files, Finder, AirDrop transfers, iCloud Drive, other backups and any copies shared outside these roots. Check provenance before using the owner's normal deletion controls. Review unrecognized outputs and separately managed Xcode caches or logs. The harness does not inspect accounts, backups, arbitrary personal folders, inaccessible containers or system-managed logs. Report **UNVERIFIED** or **OWNER ACTION REQUIRED** where necessary. No provider-side credential reset is included. Privacy permissions may persist and first-use prompts may not recur.

### 12. Final independent check

Repeat `swift run lisa-verify cleanup --all` with the same selectors. Require **Host selections · ALREADY ABSENT**, zero run, registration, ledger and lock counts, and no pending marker. Discovery still asks for device review by design. Compare with step 8 and your uninstall checks. A nonzero exit, unresolved group, unaccounted device or uncertain export precludes a comprehensive success claim. No permanent receipt is required.

### 13. Leave verification paused

Close the project. There is no further verification operation in this procedure. A future separately authorized verification would require new state, unused numbering checked against every surviving environment and newly established evidence. No prior credit carries forward.

## Recovery and ownership limits

- **CANCELLED** leaves this phase unchanged. Earlier confirmed abandonment remains effective. **INTERRUPTED** means inspect again using the same roots and options. After interruption during device cleanup repeat step 4. After interruption during host removal resume step 10. If the host still reports live runs or needs to pin destinations, repeat the first confirmation without clearances. Never remove the hidden abandonment directory manually.
- **STILL PRESENT**, **UNAVAILABLE**, **UNVERIFIED** or **BLOCKED** calls for a fresh inspection after resolving access or unlocking. Unknown ownership, malformed provenance, changed parents, unexpected files, dirty worktrees and conflicting Git registrations require review. Do not force removal. If host ownership is disputed but the scope is correct and no live writer exists, `swift run lisa-verify cleanup --all --apply --devices-first` permits explicit **STOPPED ABANDON** for protected cleanup alone. This leaves the host locked and retains uncertain resources. It cannot authorize host disposal. Only after resolving outstanding issues may step 10 finish.
- The private marker stores a scope digest and destination aliases. Losing the original scope options can prevent resumption. The lock covers updated harness and setup processes. Old binaries, other groups, remote devices and third-party writers must be stopped by the owner.
- Discovery uses recorded try provenance, per-destination evidence, detached Git registrations, exact proof product identities and validated export formats. No path from a journal is executed. Xcode, Git and SwiftPM layouts vary. Unknown generated layouts can require review. Preserve deployment support until the last device is done.
- The app inspects local data-protection Keychain items only in its authorized group, including orphaned trial tags and signed proof certificates, plus its own five proof preferences, recovery file and proof Documents. The proof code defines no other persistent cache or temporary store. Clean app-managed files through the app before uninstall. An unreadable class is never counted as verified absent.
