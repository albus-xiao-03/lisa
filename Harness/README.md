<!-- How to run, read and maintain lisa-verify, the owner verification harness of R2 plan §10. -->
# lisa-verify — the Lisa owner verification harness

`lisa-verify` runs Lisa's verification cases and records the evidence R2 acceptance needs. Each result row says
exactly what ran, where, on which source revision, what was expected, what was observed and what evidence supports
it. It never upgrades a result beyond its evidence.

- **Where it lives.** The harness is three targets under `Harness/Sources`: `LisaVerifyKit` (runs, ledger, guards,
  reports), `LisaVerifyCases` (the cases) and the `lisa-verify` command. No product app links them.
- **No network or accounts.** The harness adds no dependency of its own. It uses the Swift toolchain, Foundation,
  Lisa's own modules with what they already link, and the OpenSSL command line for one cross-check: swift-crypto
  through `LisaCrypto`, and the system SQLite through the replica's store; from M3, through Lisa's host, also the
  package's pinned swift-nio and swift-nio-ssl and the system libcurl and libxml2. It opens no network connection and
  uses no account or credential: the M3 cases open Lisa's host in process without starting a listener, and give it no
  HTTP client.
- **Status at M3.**
  - Every case is a fixture-mode case over synthetic data.
  - Live modes, controlled servers, platform runners and owner-operated device sessions are added by the milestones
    that need them (plan §10).
  - Until then, the `live` mode has no cases and selecting it is refused.

## Quick start

From the repository root:

```sh
swift build --force-resolved-versions --product lisa-verify      # build once
swift run lisa-verify preflight                                   # checks only; writes and sends nothing
swift run lisa-verify list                                        # cases, sessions, modes
swift run lisa-verify run --revision "$(git rev-parse HEAD)"      # every fixture case
swift run lisa-verify report --run <run-id>
swift run lisa-verify export --run <run-id> --out lisa-verify-<run-id>.json
```

`swift run lisa-verify quickstart` prints the same steps. Each command exits with:
- 0 on success;
- 1 when a case fails or the harness hits an error;
- 2 for a usage or selection error.

## Commands

| Command | What it does |
|---|---|
| `quickstart` | Prints the first steps. |
| `list [--session S \| --case ID] [--mode fixture\|live] [--json]` | Lists cases with session, modes, executor and evidence level. |
| `guide [--session S \| --case ID]` | Prints each case's procedure, prerequisites, effects, scenarios, requirements and retest destination. |
| `preflight [--mode fixture\|live]` | Checks the platform, the state directory, the fixture manifest, the OpenSSL command line, and for live mode the absence of approved targets. It creates, changes and sends nothing. |
| `fixtures generate --out DIR [--seed N]` | Writes `seeded-fixtures.json`: a deterministic synthetic dataset whose operations and receipts are signed by the production code. The default seed is 24. An existing file is never overwritten. |
| `run [--session S \| --case ID] [--mode fixture] [--run-id ID] [--executor owner\|agent] [--revision R]` | Creates a run for the selection and executes its cases. |
| `resume --run ID` | Executes a run's cases that have no row yet, after reconciling interrupted actions. |
| `runs` | Lists runs in the state directory. |
| `authorize-retry --run ID --attempt ID --accept-duplicate-risk` | Records your acceptance that one uncertain action may be retried once (see "Interruptions"). |
| `report --run ID [--json]` | Prints the run's results, counts by status and any missing cases. |
| `export --run ID --out FILE` | Writes the redacted export. It never overwrites a file. |
| `cleanup --run ID [--confirm]` | Lists the run's local files. With `--confirm`, removes them. |

Common options:
- `--state DIR` sets the state directory: `$LISA_VERIFY_STATE` if set, otherwise `~/.lisa-verify`.
- `--fixtures DIR` sets the fixtures directory: `$LISA_VERIFY_FIXTURES` if set, otherwise `./Harness/Fixtures`.

The executor defaults to `owner`. The revision comes from `--revision`, then `$LISA_VERIFY_REVISION`, and otherwise
is recorded as `unrecorded`.

## Cases at M1

| Session | Case | Checks | Level |
|---|---|---|---|
| M1-CONTRACTS | M1-CODEC | Canonical JSON and base64url, positive and negative | fixture-pass |
| | M1-CRYPTO | OpenSSL-made P-256 keys and signatures, high-s and wrong-curve refusals, purpose labels, enrollment token hash | fixture-pass |
| | M1-OWNER-TEXT | `lisa-pair:4:` owner texts and `lisa-frame:1:` picture frames | fixture-pass |
| | M1-MESSAGES | Signed enrollment, greeting, receipt, final non-application, roster, recovery head and operation messages: exact bytes, signatures, digests | fixture-pass |
| | M1-NEGOTIATION | Protocol, schema and feature negotiation; downgrade and unknown-required-feature refusal | fixture-pass |
| | M1-TRUST | Roster chains, Core signer rotation and retired keys, recovery heads, member authorization | fixture-pass |
| | M1-L05, M1-L16, M1-L32 | The M1 portions of acceptance checks L05 (identity reuse), L16 (revocation, forgery, rollback) and L32 (limits) | fixture-pass |
| | M1-XC | OpenSSL verifies Swift-signed operations and receipts; wrong purpose labels fail. Needs `openssl`, otherwise `NOT_RUN_ENVIRONMENT`. | fixture-pass |
| S-24 | S24-CATALOGUE … S24-QUIET (14 cases) | The harness checks itself: catalogue and selection, interrupted and lost-reply actions, retry authorization, target and grant guards, launch lock, paired observations, fault injection limits, redaction, reports, consent and fixture-mode quiet | harness-ready |

`lisa-verify guide` gives every case's exact procedure.

## Cases at M2

The M2 cases drive the production `LisaMerge`, `LisaReplicaStore` and `LisaSyncEngine` on real SQLite files inside
each case's own run directory, with synthetic identities. A small reference ledger in the case code orders
decisions the way Core will; it signs and verifies nothing. The statement case signs with a synthetic Core key.
These cases are component-level fixture evidence. They make no claim about the Core ledger, Apple platforms or real
disk exhaustion.

| Session | Case | Checks | Level |
|---|---|---|---|
| M2-REPLICAS | M2-REPLICA | Reported saves survive a relaunch; a relaunch or restored copy takes a new writer and never continues a counter (L03, L18); reused operation IDs are refused (L05); an edit that arrives before its creation waits (L06); peer custody never shows as committed (L15); a bounded replica refuses a save it cannot keep and never reports one (L33) | fixture-pass |
| | M2-MERGE | Independent field edits merge and same-field edits keep both candidates (L07); a delete racing an edit never resurrects the item, and no read or search returns its text (L10); four delivery orders converge (L11); skewed audit clocks pick no winner (L35) | fixture-pass |
| | M2-INSTALL | Batches continue the cursor; an interrupted snapshot keeps the previous view and pending work, then publishes the ledger's cut; older cuts never rewind (L12) | fixture-pass |
| | M2-STATEMENTS | Genuine receipts, dependency waits and batches verify, and wrong digests, signers, epochs, scopes and cursors are refused; trust freshness; stale trust stops exchange while capture continues; a relayed receipt that does not follow the position installed at save is refused (R2-DEC-09) | fixture-pass |

Run them alone with `swift run lisa-verify run --session M2-REPLICAS --revision "$(git rev-parse HEAD)"`. Each
case keeps its databases in its run directory as evidence.

## Cases at M3

The M3 cases run Lisa Core as Lisa's own host in Core mode, opened in process from a synthetic configuration inside
each case's run directory, with synthetic signing, export and device keys and synthetic certificates.
- **Devices.** The production enrollment, introduction, sync, recovery and re-anchor clients, over real replicas on
  SQLite files. They reach Core's `/v2` through the production `CoreDeviceAPI` over the host's ledger. Each request
  first passes the pin policy that every real connection passes, then carries the client certificate that a TLS
  server would hand Core.
- **The owner.** The host's owner transport, the import of a local mail directory that `lisa import` runs, and the
  offline functions that `lisa core` runs: backup, restore, fence, tail import, settlement, release, admission,
  reauthorization, journal verification and re-anchoring.
- **Legacy apps.** A v1 client that speaks R1's API to the host's in-process device transport, which authenticates
  R1's credentials as the device listener does.
- **Nothing leaves the machine.** No listener starts and the host has no HTTP client. A call that Core places is
  only recorded in the data directory's dry-run captures. Core's review of messages uses the deterministic rules
  model, so no model service takes part.

These cases are fixture evidence of the integrated product on one machine. They do not exercise the TLS handshake,
the listeners' sockets, the `lisa` command line's parsing, Apple platforms, physical devices, live providers or
deployment.

| Session | Case | Checks | Level |
|---|---|---|---|
| M3-CORE | M3-PREFLIGHT | The owner text's preflight: expiry, device class and an altered text (S-04). The pin policy on every connection: Core's leaf on Core's host, another host, a leaf that matches no pin, an authorized next pin, and ca mode without its digest (S-05). A refused preflight or a challenge not signed by the named Core key sends no request and no token byte, and stores nothing. The token goes only after Core's challenge | fixture-pass |
| | M3-ENROLL | A lost committed reply, then the identical retry: Core answers both with its result, and one installation and one membership follow (S-04). Other signed bytes for the used invitation answer `409`. Core refuses a used invitation (`409`) and a cancelled one (`403`) at the challenge, before any token is sent. A certificate valid for longer than Core binds a device's is refused. The owner's never-seen review and invitation states. The member's credential authenticates. No invitation token in any file of Core's data directory. One runtime per data directory (D07) | fixture-pass |
| | M3-INTRODUCE | Introductions (F-02). The presenter's and the candidate's refusals before sending. A waiting device whose credential authenticates nothing. The owner's review of the comparison code. Decisions that name another request or pending version are refused. Approval, delegation, rejection, withdrawal, revocation of the presenter, and a policy older than the current delegation. Only the approved and the delegated introductions enroll devices | fixture-pass |
| | M3-AUTHORITY | Core decides each member operation once, across a lost reply (L14), a relayed duplicate (L04) and a restart (L28). Other content under a recorded operation ID is deferred as an identity conflict (L05). An operation sent before its dependency waits (L06). Forged and foreign work is never decided. A revoked origin's later work is rejected, its credential refused, and older trust refused as a rollback (L16) | fixture-pass |
| | M3-LEGACY | An app paired by R1's pairing keeps v1, and its changes are decided in Core's ledger and reach members (API-01, MIG-03). Replay marked `Lisa-Replayed`, `422` for another body under a request ID (API-02), and `426 upgrade_required` for a field whose versions conflict. Plan-block actions and brief regeneration through the converter. While admission is closed, changes and pairing answer `503` with Retry-After 5 and reads are served (MIG-02). An app that removes itself is refused at once | fixture-pass |
| | M3-CLEANUP | Raw cleanup after a committed deletion (S-19, F-01). Members' deletes held until Core decides them. No file of either replica, or of Core after its cycle, holds the deleted tasks' canaries, also after readers delayed the truncating checkpoints. The owner's replayed creation answers `404`, marked `Lisa-Replayed`. Unsent edits are kept as recoverable edits, never sent, and leave the files once discarded | fixture-pass |
| | M3-INGEST | Core's review of a message imported as `lisa import` imports it makes a task, which a member corrects. Core marks the member's change as the owner's correction. A second review of the same message keeps the corrected title and priority and adds no task, at Core and in the member's replica (L08). Nothing starts that second review in R1, so the case queues the message again through Core's record store. A message from an unknown sender tells Lisa to approve a device, revoke the member, add its address, replace Core's key and grant it permissions. Its lines become unconfirmed tasks for the owner's review, also the one marked confirmed. Core's roster, signer, TLS pins, devices, invitations, admission, pending introductions and preferences, and the member's verified trust, are unchanged (L34) | fixture-pass |
| M3-RECOVERY | M3-BACKUP | A signed offline backup (D08). Refused while a host runs and inside the data directory, writing nothing. It names Core's dataset, epoch, position, roster and decisions, holds no credential or private key, and leaves the data directory unchanged. It verifies from Core's key and from the owner's key ID, and refuses another key, no anchor, and a copy altered by one byte | fixture-pass |
| | M3-RESTORE | A restore held for review under a reserved epoch (L29, CORE-06). `/v2`, v1 and owner changes are refused while held, and the held host's cycle does no outbound work. The device's receipt beyond the cut keeps it held until the fenced original's tail is imported. The settlement cancels the call still open at the cut, and no call is placed again after the release (D12, NOT-06). The release confirms the epoch, and devices recover: evidence, reauthorization and a new credential, the retired one refused (F-03) | fixture-pass |
| | M3-JOURNAL | Core's evidence journal (N-A): it verifies from Core's key and ends at the ledger's head. Core refuses a journal inside its data directory, writable by others, or on the data directory's volume without the owner's acceptance. A rewound copy of the database is refused. A restore reads the journal its backup names, a held Core writes nothing to it, the fence is appended before the tail, and the released Core continues it. A restore whose journal cannot be read is refused unless the owner restores it unwitnessed (F-03) | fixture-pass |
| | M3-REANCHOR | Re-anchoring after the loss of Core's signing key (S-09/10). The run holds Core and only the new key releases it. Core no longer starts with the lost key. Each device gets its own text. A device refuses Core's new trust without its text, with another's, or with the proof altered. With its own text and the proof, it trusts the new key, waits for the owner's reauthorization and syncs | fixture-pass |

Run a session alone with `swift run lisa-verify run --session M3-CORE --revision "$(git rev-parse HEAD)"` (or
`M3-RECOVERY`). Each case keeps Core's data directories, backups, journals and the devices' replicas in its run
directory as evidence.

## Statuses and evidence levels

Every row has one status (plan §13, GOV-04):

| Status | Meaning |
|---|---|
| `PASS` | Every check held. |
| `FAIL` | A check did not hold. The observed value says which. |
| `NOT_RUN_ENVIRONMENT` | A prerequisite of this environment is missing, for example `openssl`. |
| `NOT_RUN_CREDENTIALS` | An owner credential or account is required. |
| `BLOCKED_PERMISSION` | An authorization or grant is missing. |
| `OUT_OF_SCOPE` | The case does not apply to this selection or environment. |

A `PASS` row carries the case's evidence level. Any other status carries none.

| Level | Meaning |
|---|---|
| `harness-ready` | The harness's own machinery is proven. |
| `fixture-pass` | Production code passed against synthetic fixtures. |
| `provider-accepted` | A live provider accepted the action. |
| `owner-verified` | The owner observed the result. |

The levels never substitute for each other. A `fixture-pass` is not hardware, Apple platform or provider evidence.

## Results and the state directory

```
<state>/runs/<run-id>/manifest.json   selection, case list and its digest, catalogue digest, revision, executor, command
<state>/runs/<run-id>/results.jsonl   one JSON row per executed case, appended and synced before it is reported
<state>/runs/<run-id>/ledger.jsonl    action intents, outcomes and retry authorizations (cases with effects only)
<state>/runs/<run-id>/cases/<case>/   each case's evidence files (for example vector-results.json)
<state>/runs/<run-id>/lock            the single-writer lock
```

A result row (`results.jsonl`) has these fields: `run`, `caseID`, `requirements`, `scenarios`, `revision`,
`command`, `inputDigest`, `executor`, `prerequisites`, `date`, `build`, `os`, `mode`, `expected`, `observed`,
`status`, `level`, `evidence` (locations relative to the run directory, with SHA-256), `blocker`, `retest` and
`faults`. Rows produced with injected faults are evidence only for the fault cases that name them.

Run IDs are `r-<UTC time>-<16 hex digits>` unless you choose one with `--run-id`. An existing run ID is refused. Only
one process can hold a run's lock, so a second `run` or `resume` of the same run is refused while the first works.

## Interruptions and retries

Cases with effects write each action's intent to the ledger before acting and its outcome after.
- **Resume.** `resume` reconciles every intent without an outcome by observing the target.
  - The action proves absent: it is retried with the same attempt ID.
  - The action proves applied: the outcome is recorded and nothing is resent.
- **Uncertain actions.** An action that can be neither proved applied nor proved absent stays uncertain. The harness
  never retries it by itself.
- **Authorizing a retry.** If you accept the risk of a duplicate, run
  `authorize-retry --run ID --attempt ID --accept-duplicate-risk`. It permits exactly one new attempt, which consumes
  the authorization.
- **Consent.** Live actions need consent to the exact list of planned actions (`consent <first 12 digest
  characters>`). Any change to the list needs fresh confirmation.

## Sharing results safely

`export` writes allowlisted fields only. It leaves out commands, local paths, evidence locations and anything
outside the allowlist, and records evidence by digest. It refuses to write anything that matches a secret pattern or
a registered value. The patterns include PEM blocks, private keys, bearer tokens, authorization headers, owner
invitation and re-anchor texts, refresh tokens, client secrets, password fields, the planted `LISA-CANARY-` marker
and your home directory. Never paste owner texts, tokens or keys into a case or report.

## Cleaning up

`cleanup --run ID` is a dry run. It lists exactly the files inside that run directory, deepest first.
`--confirm` removes them while holding the run's lock. It refuses:
- a run with an interrupted or uncertain action;
- symbolic links;
- any path outside the run.

Fixtures and other runs are never touched.

## The frozen vectors

`Fixtures/vectors/m1-contract-vectors.json` holds the M1 contract vectors (221 at this revision). Each vector has an
identifier, family, requirements, title, input bytes and expected result. Its SHA-256 is pinned in
`Fixtures/vectors/MANIFEST.sha256`, and `preflight` and every contract case check it.

`generate.py` produced the vectors independently of the Swift code: Python's standard library and the OpenSSL
command line, following plan §3. All keys, identifiers and values are synthetic.

To regenerate them (only when the contract changes):

```sh
python3 -I -B Harness/Fixtures/vectors/generate.py --work <new empty directory> \
    --out Harness/Fixtures/vectors/m1-contract-vectors.json --replace
```

The work directory receives synthetic private keys. Delete it yourself after generation. The script never deletes
anything. Regeneration draws new random keys, so every vector's bytes and the manifest digest change. Review and
commit the vectors and the manifest together, then rerun the harness.

## Adding cases

- **Where.** A case is a `VerificationCase` in `LisaVerifyCases` with a `CaseDescriptor`: identifier, title, session,
  scenarios, requirements, milestone, modes, executor, evidence level, prerequisites, effects, procedure and retest
  destination. The catalogue refuses malformed or duplicate descriptors.
- **Effects.** Cases with effects go through `ActionRunner`, which applies the ledger rules, target and grant guards,
  fault-injection limits and consent above.
- **No shared code with temporary tests.** Cases are written for the harness alone. They must not import or copy
  the temporary tests and scripts kept under `.tmp/`.
