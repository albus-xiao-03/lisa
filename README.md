<p align="center">
  <img src="./assets/logo.png" alt="Lisa logo" width="420">
</p>

<h1 align="center">Lisa</h1>

<p align="center">
  <strong>A personal secretary for one owner.</strong><br>
  A morning brief, a plan for the day, and time for ideas worth exploring.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/R1-Linux%20tested-blue" alt="R1 tested on Linux">
  <img src="https://img.shields.io/badge/R2-experimental-8A2BE2" alt="R2 experimental">
  <img src="https://img.shields.io/badge/Swift-6.4.2-F05138" alt="Swift 6.4.2">
  <img src="https://img.shields.io/badge/storage-SQLite-003B57" alt="SQLite storage">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License">
</p>

[Quick start](#quick-start) · [R1 workflow](#r1-workflow) · [R1 architecture](#r1-architecture) · [R2 design](#r2-design) · [Verification](#verification) · [Documentation](#documentation)

## Overview

**Lisa** turns selected email, calendar subscriptions, and captured ideas into a morning brief and a plan for the day. She tracks deadlines, explains what couldn't fit, and makes room for ideas you want to explore.

You decide which messages to forward, which commitments to confirm, and whether to add a proposed event to your calendar.

| Branch | Status |
| --- | --- |
| [`main`](https://github.com/albus-xiao-03/lisa/tree/main) | R1 · Single-host Swift implementation with an offline Linux demo |
| [`feature/distributive`](https://github.com/albus-xiao-03/lisa/tree/feature/distributive) | R2 · Distributed architecture under development, with Lisa Core and device replicas |

> [!IMPORTANT]
> R1 has been tested on Linux with synthetic data. Apple builds, physical devices, and live integrations still need verification.

## Quick start

The R1 demo needs no accounts, credentials, or personal data. The recorded environment was Debian 13 on ARM64 with [Swift 6.4.2](./.swift-version).

Install Git and follow the [Linux setup guide](./docs/SETUP-LINUX.md) for the toolchain and system libraries. Start from a fresh checkout or skip the first two commands if you're already at the root of `main`.

```sh
git clone --branch main https://github.com/albus-xiao-03/lisa.git
cd lisa
swift package resolve
swift build
swift run lisa demo
```

Cloning and fetching dependencies require network access. The demo itself runs offline in a fresh temporary directory. It records intended deliveries without sending anything and exits with status `0` when all checks pass.

Use `swift run lisa demo --json` for a machine-readable report. To keep the data in a directory of your choice, pass `--data-dir` with a new or empty directory.

### A morning in the demo

The [demo scenario](./Fixtures/README.md) starts at 08:00 on a Monday in New York. Alex has slides due at 08:45, a planning meeting that moved to 10:30, and an idea for a weekly review template.

| Input or action | What Lisa does |
| --- | --- |
| Two copies of the same task email arrive | Stores the message once and extracts two confirmed tasks |
| A forwarded email mentions a budget review | Creates a proposal and leaves the calendar unchanged |
| Another message tries to redirect reminders | Keeps the approved recipients unchanged |
| A news feed is unavailable | Flags the missing source in the brief |
| The slides are overdue at 09:00 | Records a reminder for two simulated devices |
| Alex acknowledges it on the iPad | Suppresses the pending iPhone alert and leaves the task open |
| Alex completes the task on the iPhone | Cancels its remaining reminders |

The [demo](./Sources/LisaDemo/DemoScenario.swift) previews the written brief and the text prepared for speech. It also restarts the host and checks for duplicate records and deliveries.

## R1 workflow

### Collect and review

Forward or copy selected messages to Lisa's dedicated mailbox. Your personal inbox stays outside Lisa's access.

Calendar subscriptions are read-only. Lisa checks proposed events against existing appointments. You can export a proposal as an `.ics` file and import it yourself.

Lisa also accepts RSS and Atom feeds, authorized X and Discord sources, and Apple News links or text you explicitly share.

### Plan and brief

The planner reserves fixed events, protected time, locked blocks, and buffers. It schedules confirmed deadline-sensitive work first, then other confirmed tasks by priority. Ideas marked available for planning can use the remaining time within your exploration budget.

The rundown separates fixed events from proposed work and explains why anything was left unscheduled.

The morning brief brings together commitments, relevant mail, deadlines, ideas, and news, with references to the underlying records and warnings about unavailable sources.

### Follow up

Email and calls can go only to destinations you approve.

Calls require explicit enablement and a confirmed, urgent commitment that remains incomplete and unacknowledged. Quiet hours, escalation rules, and rate limits still apply.

Incoming messages and model output cannot authorize new recipients or trigger a call on their own.

## R1 architecture

One host owns the SQLite database and runs the scheduler. It can be the headless `lisa serve` process or the runtime embedded in the Mac app.

Only one runtime may write to a data directory.

```mermaid
flowchart TD
    CLI["Command-line client"] <--> API
    Apps["Mac, iPhone and iPad apps"] <--> API
    Sources["Mail, calendars and feeds"] --> Engine

    subgraph Host["R1 host"]
        API["Versioned API"] <--> Engine["Application services"]
        Scheduler["Scheduler"] --> Engine
        Engine <--> Store["SQLite"]
        Engine --> Outbox["Delivery outbox"]
    end

    Outbox -->|Policy checks| Channels["Email, calls and notifications"]
```

The portable Swift package contains the engine, adapters, runtime, API, and CLI. The SwiftUI apps live in `Apps/` outside the package and use the versioned API.

When the host is asleep or stopped, it cannot refresh sources, make new reminder decisions, or send deliveries. Apple may still deliver notifications it already accepted.

The iPhone and iPad apps cache briefs and rundowns and queue supported actions offline. The app retries queued actions when it returns to the foreground or you choose **Send Now**. Restoring connectivity alone does not trigger a retry.

### Configuration and data handling

The [example configuration](./config.example.json5) disables all sources, email, and calls. It uses the built-in rule-based provider.

- **Models.** An OpenAI-compatible endpoint is optional. A remote endpoint requires explicit data sharing. If a configured model becomes unavailable, messages that need it wait for interpretation. Planning and reminders continue for existing records.
- **Delivery.** Email, calls, and Apple Push Notification service (APNs) default to dry runs. Enabled sources and models can still make network requests. The embedded Mac host posts live local notifications when authorized. A Mac running as a client receives none.
- **Storage.** Lisa relies on filesystem permissions and operating-system storage protection. It does not encrypt SQLite itself. Dry-run captures can contain private text.
- **Secrets.** Use references such as `env:NAME` or `file:/absolute/path`. The embedded Mac host also supports `keychain:` references. Paired Apple devices keep their credentials in Keychain.

Review [data routing](./docs/SECURITY.md) and [integration requirements](./docs/INTEGRATIONS.md) before enabling services.

After editing a private configuration as described in the Linux guide, check it locally without contacting providers.

```sh
swift run lisa doctor --config ~/.config/lisa/config.json5
```

R1's [`doctor` output](./Sources/LisaCLI/DoctorCommand.swift) incorrectly reports that the network server is missing. [`lisa serve`](./Sources/LisaCLI/ServeCommand.swift) starts the included server.

## R2 design

R2 aims to keep Lisa useful when the Mac is asleep or the server is unreachable. This section describes the target architecture. The [development checkpoint](#r2-development-checkpoint) tracks implementation progress.

**Lisa Core** would run in Docker on Linux. Each Mac, iPhone, and iPad would keep a durable local working set and a journal of pending changes.

```mermaid
flowchart TD
    Core["Lisa Core · Docker on Linux"]
    Mac["Mac"]
    Phone["iPhone"]
    Tablet["iPad"]

    Core <-->|HTTPS over VPN| Mac
    Core <-->|HTTPS over VPN| Phone
    Core <-->|HTTPS over VPN| Tablet

    Mac <-.-> Phone
    Phone <-.-> Tablet
    Mac <-.-> Tablet
```

Solid links represent access to Core over the owner's VPN. Dotted links represent authenticated nearby synchronization between enrolled devices. Each connection can operate independently.

| Connectivity | Planned behavior |
| --- | --- |
| Core reachable | Synchronize changes, refresh configured private sources, and generate the shared plan and brief |
| Internet available, Core unreachable | Continue local work, fetch supported public feeds or URLs on request, and optionally use a separately authorized model provider |
| Fully offline | Capture and edit supported records, search local data, prepare a provisional plan and structured brief, and manage permitted local reminders |

Direct model access on a device is disabled by default.

Core retains control of private connectors, membership, global reminder policy, email, calls, and APNs submission.

### Pairing and nearby synchronization

The first installation uses a single-use invitation from Core.

To add another device, the planned **Dynamic Picture** flow lets one device display a changing picture and the other scan it. The owner confirms the pairing attempt on both screens. The design also provides a manual option.

Local confirmation can happen offline. **Only Core can authorize membership.** Until then, a joining device can keep local drafts but cannot read or relay the owner's records.

Enrolled devices can synchronize nearby in the foreground using Bonjour and Apple's Network framework, even without Core or the Internet. An iPhone and iPad can do this without a Mac. Continuous background synchronization is not guaranteed.

### How a change reaches Core

A device saves a change locally and may copy it to a nearby peer for relay. The sender keeps its pending operation even after a peer has a copy.

Core can apply a change, retain it as a conflict candidate, or reject it. An operation can also wait for missing dependencies.

The device reads the outcome in a verified Core receipt to distinguish acceptance, conflict, and rejection.

In the [three-device scenario](https://github.com/albus-xiao-03/lisa/blob/d51d8384ec71d38abca41ecb3b383d5fc8dc8967/specs/R2.md#182-concrete-three-device-scenario), an iPhone shares a new idea with an iPad while both are disconnected from Core. The owner edits the title independently on each device. The iPad reconnects and relays changes, then stops after Core commits them but before all receipts arrive.

After a restart and retry, the expected result is one idea with both titles preserved until the owner resolves the conflict.

## Verification

### R1 on `main`

The [R1 implementation report](./IMPLEMENTATION-REPORT.md) records the following results.

| Area | Evidence |
| --- | --- |
| Swift package | 376 tests in 66 suites passed in both debug and release on Linux, covering L01–L33 |
| Apple applications | Swift syntax checked on Linux. Apple builds and acceptance tests A01–A18 remain outstanding |
| Integrations | Tested with local servers and scripted transports. Live providers remain unverified |
| Siri and Shortcuts | App Intents are written. The owner configures the alarm automation in Shortcuts. Device checks remain outstanding |

A separate temporary package passed 113 of 116 checks. Three checks assumed an earlier database schema. The maintained suite covers migration and recovery against the updated schema.

#### Known R1 limitations

- The host suppresses obsolete pending alerts. Devices do not yet clear previously displayed notifications when another device resolves the item.
- The R1 API cannot remove an existing task duration estimate.
- Stored plans can retain a deleted item's title.
- A CLI command that reads the owner endpoint during startup can cause `lisa serve` to fail.

The [R2 verification register](https://github.com/albus-xiao-03/lisa/blob/d51d8384ec71d38abca41ecb3b383d5fc8dc8967/docs/VERIFICATION-SCENARIOS.md#L570-L571) documents fixes for the deleted-title and startup issues on the development branch.

### R2 development checkpoint

The [December 28, 2026 checkpoint](https://github.com/albus-xiao-03/lisa/blob/d51d8384ec71d38abca41ecb3b383d5fc8dc8967/R2-CHECKPOINT.md#position) records local Linux verification through M3a–M3h, including device replicas, Core's handling of changes, and portable enrollment logic.

At that checkpoint, **M3 acceptance was pending** and development had paused before M4 service packaging. Apple builds, physical-device pairing and synchronization, container deployment, and owner-operated checks were still outstanding.

## Documentation

### R1

| Area | References |
| --- | --- |
| Requirements and development | [Specification](./specs/R1.md) · [Implementation plan](./plans/R1.md) · [Repository instructions](./CONSTRICTION.md) |
| Setup | [Linux](./docs/SETUP-LINUX.md) · [Apple platforms](./docs/SETUP-APPLE.md) · [Example configuration](./config.example.json5) |
| Engineering | [Architecture](./docs/ARCHITECTURE.md) · [API](./docs/API.md) · [Design decisions](./docs/DECISIONS.md) |
| Operations | [Host and recovery](./docs/OPERATIONS.md) · [Security](./docs/SECURITY.md) · [Integrations](./docs/INTEGRATIONS.md) |
| Verification | [Requirements matrix](./docs/REQUIREMENTS-MATRIX.md) · [Implementation report](./IMPLEMENTATION-REPORT.md) |

### R2

| Area | References on `feature/distributive` |
| --- | --- |
| Design | [Specification](https://github.com/albus-xiao-03/lisa/blob/feature/distributive/specs/R2.md) · [Pairing and nearby synchronization addendum](https://github.com/albus-xiao-03/lisa/blob/feature/distributive/specs/R2-addendum-1.md) |
| Implementation | [Replacement plan](https://github.com/albus-xiao-03/lisa/blob/feature/distributive/plans/R2.md) · [Checkpoint](https://github.com/albus-xiao-03/lisa/blob/feature/distributive/R2-CHECKPOINT.md) |
| Verification | [Requirements matrix](https://github.com/albus-xiao-03/lisa/blob/feature/distributive/docs/REQUIREMENTS-MATRIX.md) · [Verification scenarios](https://github.com/albus-xiao-03/lisa/blob/feature/distributive/docs/VERIFICATION-SCENARIOS.md) |

## License

Lisa is distributed under the [MIT License](./LICENSE).

Copyright © 2026 albus.xiao