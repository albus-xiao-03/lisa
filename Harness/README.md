<!-- How to run, read and maintain lisa-verify, the owner verification harness of R2 plan §10. -->
# lisa-verify — the Lisa owner verification harness

`lisa-verify` runs Lisa's verification cases and records the evidence R2 acceptance needs. Each result row says
exactly what ran, where, on which source revision, what was expected, what was observed and what evidence supports
it. It never upgrades a result beyond its evidence.

- **Where it lives.** The harness is three targets under `Harness/Sources`: `LisaVerifyKit` (runs, ledger, guards,
  reports), `LisaVerifyCases` (the cases) and the `lisa-verify` command. No product app links them.
- **No network or accounts.** The harness uses only the Swift toolchain, Foundation, swift-crypto through
  `LisaCrypto`, and the OpenSSL command line for one cross-check. It opens no network connection and uses no account
  or credential.
- **Status at M1.**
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
