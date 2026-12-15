# Paired-device sessions

## X1 setup

Use the activated worktree from [the owner sheet](SETUP-APPLE.md) §§9.1–9.2. Complete E-2 and smoke on the Mac, iPhone and iPad, then establish the roster and permissions in §9.3. Keep the nonparticipating app stopped. For Design A start with the diagnostic controls on the Mac and iPhone. For each pair of installations these precede any real A cell.

```sh
swift run lisa-verify pair-session OV-NEAR-PROBE-A-01 --design A --run "$RUN"
swift run lisa-verify guide OV-NEAR-PROBE-A-01
```

For each real cell issue a **new nonce for that design pass**. For example, on the B sweep use these two commands for the Mac–iPhone shared Wi-Fi cell.

```sh
swift run lisa-verify pair-session OV-NEAR-MI-01 --design B --run "$RUN"
swift run lisa-verify guide OV-NEAR-MI-01
```

Both `--run` and `--design` are required for X1. The command records the two current qualified installations, run, case, ordered pair, condition, design and new nonce in `pair-sessions.jsonl`. Both devices must be qualified before issuance. Optional `--devices` and `--condition` must exactly match the catalogue. Read the roles and mapping printed for each device.

| Pair in `OV-NEAR-<pair>-<NN>` | Devices | Sender | Receiver |
|---|---|---|---|
| MI | `mac,iphone` | macOS | iOS |
| MP | `mac,ipad` | macOS | iPadOS |
| IP | `iphone,ipad` | iOS | iPadOS |

The conditions are 01 `shared-wifi`, 02 `no-internet` and 03 `no-access-point`. The three A probe cases always use `mac,iphone` on `shared-wifi`.

## Recording an exercise

1. In Results enter the base case ID, run, devices, role, condition and identical printed nonce on both endpoints. Keep each device’s own installation token. Select the printed design, suites and fault in Nearby. A change of fault direction needs a fresh round under the same nonce. Close the previous round first. Keep the Results context fixed until Finish.
2. Compare round number, mode and direction. Record each actual condition **before** Start or Repeat round, again before the closing control, and before Resume for a restored interval. A missing closure, wrong condition or unmatched round leaves a gap. Use §9.3 for exact controls, actor choices and interruption checkpoints.
3. For probes compare closed histories on both devices. Count distinct qualifying terminal connections by device and direction across jointly confirmed rounds. Local counts remain provisional. Stop at the required totals, six rounds, or a stall. Finish even with gaps. The report determines the outcome and whether real A confirmation is indicated. No probe earns cell credit.
4. For a real cell select the same surviving authenticated **Shared timing code** on both devices. A cell needs the sender’s drive and receiver’s corresponding echo. In each direction the refusal checks need actual paired evidence of the injected fault and the corresponding refusal. Run oversize both ways. Each reconnect needs its own saved baseline, intentional interruption, restored condition and different authenticated session with the same peer. The separate Design B interrupted-cleanup diagnostic uses its own `attempt` ID and gives no cell credit.
5. Finish on each device, export both `results.jsonl` and `evidence.jsonl` and run `swift run lisa-verify import-diagnostics "$RUN" <file>` separately for each exported file. Repeat for late evidence. Run `swift run lisa-verify report "$RUN"` and inspect role checks, probe counts and missing observations. Preserve all original evidence, including failures.

## Reading the joined verdict

Results carry `<case>@sender` or `<case>@receiver`. The harness matches run, commit, product, installation, design, case, issued nonce, ordered devices, physical condition, platform and role. Peer and session checks correlate corresponding evidence before recomputing roles, cells and design status. A local Finish can remain waiting until the matching peer evidence arrives.

A repeat of a cell needs a fresh `pair-session` for the same design. The latest issuance supersedes ordinary results immediately, even while empty. Changed installation on either end requires requalification and reissuing affected work on both ends. Permission retries are separate, per device and check. A properly attributed decisive security failure from any issued real-cell nonce persists even if imported late. It does not need a successful shared timing session. Missing or ambiguous attribution never supplies positive evidence. Both full sweeps remain required. An incomplete sweep stays provisional. See [results](RESULTS.md) for selection and coverage.

## Timing and other sessions

Each endpoint uses its own monotonic clock. Round trips for the 100-operation sample are measured on the sender. A four-timestamp exchange repeated 20 times uses the least-delay sample to estimate clock offset for reporting one-way events. Never subtract monotonic readings from different devices. Wall clocks help correlate records.

Other sessions such as X4 or X7 retain the generic form `pair-session <case> --devices <pair> --condition <condition> [--run <run-id>]`. The first device sends and the second receives. Only the generic form can start a new run when `--run` is omitted.
