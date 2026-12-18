# Lisa owner-verification harness

**Current owner operation, amendment 6.** General verification is paused. Use [the owner decommissioning guide](docs/CLEANUP.md) from the primary checkout. Start with `swift run lisa-verify cleanup --all`. App deletion alone gives no Keychain guarantee. The verification workflow below is reference material.

For **X1 attempt 3** begin with [Apple setup and the owner sheet](docs/SETUP-APPLE.md). Keep this guide open as a command reference. Only the owner runs Apple or live sessions. Keep all raw data on your own devices.

## Prerequisites and first fixture run

Use a local Lisa checkout and Swift 6.2 or later. For Apple sessions use Xcode, XcodeGen 2.46.0 and your own local signing configuration as described in [project setup](../docs/SETUP-APPLE.md) §§1–3. Attempt 2 reported Xcode 27.2. Fixture cases use controlled servers on loopback and need no live accounts.

Run from the repository root.

```sh
swift run lisa-verify quickstart
swift run lisa-verify run --mode fixture
swift run lisa-verify report <run-id>
```

Substitute the printed fixture run ID. Quickstart copies the [configuration example](config/owner-verify.example.json5) to `~/LisaVerify/config.json5` only when missing and prints a local Apple inventory, case list and next steps. Keep any private values in your local copy and reference secrets through `file:` or `keychain:`. The fixture checks exercise the action ledger, ambiguity and retry safeguards, redaction canaries and cleanup. Expect fixture PASS results. These do not establish Apple or provider behavior.

## X1 in order

1. Use [§9.1](docs/SETUP-APPLE.md#91-start-a-new-try) from your main checkout with the requested full commit and a fresh try number. Preserve all previous tries. Use only the activation path verified for that try. Stop on failure. A rebuild of **any** destination requires a new try and redoing every destination.
2. Qualify Mac, iPhone and iPad in order in this same run. Choose Xcode’s window or the CLI per destination. One accepted build per physical device. Use the corresponding test plan, strict preflight, smoke tests, installation checks and E-2 import. See §9.2 for checkpoints and recovery. Both workflows require one logical Results control and independent selection and content checks. On iPad a matching nested pair can represent one control when no tab bar exists. Record a failed action, run report separately and stop qualification. Preserve private diagnostics. See [Try 6 recovery](docs/SETUP-APPLE.md#91-start-a-new-try) for multiple new results.
   - Leave results in place. A verified historical copy or an automatically retired copy with its original verified gives no additional credit. Continue only with the expected checkpoint. For pending, unavailable or invalid integrity stop and follow [§9.5](docs/SETUP-APPLE.md#95-at-the-end-of-a-try). Any transition supersedes an older set. A permanent violation requires a fresh try. Choose the CLI before preparing a destination.
3. Enter the proof roster and check permission before any paired round. Run the Design A diagnostics first for A and follow §9.3 for confirmation, full sweeps and any safety pause. A paused or incomplete sweep stays provisional. Run the Design B cleanup diagnostic separately. Exercise FETCH on each platform. Import current evidence throughout.
4. Record real assumptions and any repair. Use §9.5 for a single four-file closeout and local revalidation. A technical assessment does not authorize a design or a release.

## Commands

Prefix each CLI form with `swift run lisa-verify`. Replace placeholders, quote paths and use the activated worktree and recorded harness home for X1, except for the trusted recovery route in §9.1. `<d>` is `mac`, `iphone` or `ipad`. `<build-case>` is that destination’s E-2 case from §2. Use `--device <UDID>` for mobile build or preflight and `--udid <UDID>` for mobile CLI. Omit those options for Mac. On commands with store options `--home <folder>` can select the harness home. Never change it within a try.

| Setup and qualification | Purpose |
|---|---|
| `quickstart` | Initialize or preserve your local configuration, inventory tools and print the example for this checkout |
| `run --mode device --session X1 --try <folder> --run-id-file <path>` | Called by the start script once. X1 selections via `--case` or `--area` also require registered setup. `--dry-run` inspects a selection without creating a run. |
| `record-generation <run-id>` | Start script only, after XcodeGen and before ready |
| `x1-status --try <folder> [--env-path]` | From a trusted matching checkout check activation, recover missing activation for a complete setup or obtain a diagnostic route. The script uses `--env-path` for the validated path alone. |
| `report <run-id> --prepare-window <d> --try <folder>` | Reserve a fresh window destination folder and print its DerivedData path |
| `report <run-id> --before-build <d>` | Inspect the fresh destination before Build For Testing. A verified historical copy earns no credit. Require the pending checkpoint for this device. On refusal keep DerivedData intact and follow [§9.2](docs/SETUP-APPLE.md#92-qualify-my-mac-then-the-iphone-then-the-ipad). |
| `attach-build <run-id> <build-case> --log <file> --derived-data <folder> [--device <UDID>]` | Attach this build, including a failed build log. An external hand log is input only. After success verify the printed script equals `$TRY/$D/paths.sh` before sourcing. |
| `preflight apple --app <app> --run <run-id> --case <build-case> [--device <UDID>]` | Check accepted signed product, destination, profile and fingerprint |
| `report <run-id> --before-test <d>` | Require a pending test checkpoint for exactly one window Test Without Building |
| `read-xcresult <run-id> <build-case> [--xcresult <bundle>]` | Record all new results or one result. Read after each test action including failures. |
| `read-xcresult <run-id> <build-case> --no-bundle --observed "<reason>"` | Record a confirmed ended window action which produced no bundle |
| `read-xcresult <run-id> <build-case> --reconcile-window-test <checkpoint> --observed "<reason>"` | Reconcile one unambiguous truncated window result only after confirmed termination. See §9.2 for the distinct recovery rules. |
| `x1-cli <run-id> <d> --try <folder> [--udid <UDID>] [--tests-only]` | Equivalent CLI path through build, attachment, strict preflight, test and result. Use `--tests-only` for permitted same-product recovery. |
| `preflight apple --installed --app <app> --run <run-id> --case <build-case> --device <UDID>` | On both mobile paths check installed identifier and version after installation has ended, then use the current installation token for E-2 |
| `attempt <run-id> install --device <d>` | Reserve a replacement installation of the same product. Invalidate positive dependencies immediately. |

| Exercises and evidence | Purpose |
|---|---|
| `attempt <run-id> permission --device <d> --check prompt` | Arm the prompt exercise in Results with the issued ID. Substitute `--check denial` for the independent denial exercise. |
| `pair-session <case> --design <design> --run <run-id> [--devices <pair>] [--condition <condition>]` | New nonce for one design pass, paired to both current installations. Use A for probes, A or B for real cells. Optional pair and condition must match. See [paired sessions](docs/PAIRED-SESSIONS.md). |
| `attempt <run-id> cleanup-b --device <actor> --peer <witness>` | Bind the interrupted cleanup diagnostic to both participants |
| `attempt <run-id> <FETCH-case> --device <d>` | Issue a new FETCH attempt for this platform |
| `import-diagnostics <run-id> <file>` | Import one exported file. Use `results.jsonl` for the E-2 check and both it and `evidence.jsonl` for exercises. |
| `assumption <run-id> <S-n> --status held` | Record direct support for S-1 through S-5. For contrary evidence use `--status not-held --observed "<reason>"`. |
| `assumption <run-id> test-plans --status repaired --observed "<reason>"` | Record an actual repair immediately. Irreversible, diagnostic return only. |
| `observe <run-id> <case> --status <status> --observed "<note>"` | X1 notes are informational only. Use `assumption` for sheet assumptions. |
| `report <run-id>` | Rescan, print local status, write `summary.md` and revalidate any current X1 set |
| `export <run-id> --redacted-set <fresh-dir> --test-plans not-repaired` | Declare at closeout, publish one fresh set directly inside this try, then revalidate with plain report. Use only for an unrepaired try with complete setup. |
| `export <run-id> --redacted <fresh-file> [--device <d>]` | Single X1 diagnostic only. Use `--home` and `--try-root` as printed for recovery. Both export forms accept `--canaries <file>`. |

## Catalogue and other sessions

| Command | Purpose |
|---|---|
| `cases [--session X1] [--area NEAR] [--markdown]` | [Case catalogue](docs/CASES.md) |
| `guide <case>` | Environment, applied checks and steps |
| `preflight apple [--app <app>] [--push-environment <environment>] [--topic <topic>] [--device <UDID>]` | General inventory or signed product information. X1 uses the run-bound commands above. |
| `run --mode fixture` or `run --mode device` | Execute fixtures or start a generic device run with selection by `--case`, `--session` or `--area` |
| `pair-session <case> --devices <pair> --condition <condition> [--run <id>]` | Pair outside X1 |
| `observe <run-id> <case> --status <status> --observed "<text>" [--evidence <file>]` | Record an observation and optional evidence digest |
| `resume <run-id>`, `retry <run-id> <case>`, `actions <run-id>`, `authorize-retry <action-id>` | Continue a run, rerun a fixture, list actions or authorize one more attempt for an ambiguous action |
| `cleanup <run-id>` | Remove one local run, confirming its ID or using single-run `--yes`. Ordinary X1 evidence preservation still applies. |
| `cleanup --all` | Preview selected host resources and review participating destinations. See [cleanup](docs/CLEANUP.md) for historical aliases, exports and shared product selection. |
| `cleanup --all --apply` | Confirm permanent abandonment, retain deployment support, then separately confirm host disposal with a `--cleared` declaration per destination. |
| `cleanup --all --authorize-device <challenge>` | After host abandonment, get the response for a fresh LisaProofCleanup inspection. |

## What to share

For X1 send only the four current redacted files together after the exact directory passes local revalidation, or a clearly identified redacted diagnostic if blocked. See [results and privacy](docs/RESULTS.md). For other sessions use `export <run-id> --redacted <fresh-file>` and inspect that file before sharing. Never send the private store, account data, signing material or raw evidence.
