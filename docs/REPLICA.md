<!-- The R2 replica as milestone M2 delivers it: retained data, offline outcomes, measured limits and open gaps. -->
# Lisa R2 — The replica (M2)

> **Status (M2).** `LisaMerge`, `LisaReplicaStore` and `LisaSyncEngine` are implemented. They are verified on Linux
> against real SQLite files, over simulated Core and peer links with synthetic data. No Core ledger (M3), nearby
> transport (M6) or Apple client (M5) uses them yet, and no UI reads from them. The rules they follow are in
> `docs/SYNC-PROTOCOL.md` ("Replica and engine rules (M2)") and `docs/CONFLICTS.md`. The evidence is listed in
> `docs/VERIFICATION-SCENARIOS.md`.
>
> **Raw cleanup (M3g).** After a committed deletion a replica retires the item's signed envelopes, keeps the
> owner's recoverable edits apart, lets the search index drop the item's terms and truncates its write-ahead log
> ("Raw cleanup after a committed deletion" below). Verified on Linux against real SQLite files and the durable
> Core ledger, with synthetic data; Apple platforms are not verified.

## What a replica keeps

Each installation keeps one SQLite database (WAL mode, `STRICT` tables). Nothing is copied between devices as a
file: replicas exchange signed operations and Core statements only.

| Class | Tables | Kept |
|---|---|---|
| Signed operations, as received | `operations`, `causal_edges` | Always. The original signed bytes are never re-signed or rewritten. A refused or revoked operation stays, marked, for review and export. After a committed deletion raw cleanup retires the item's envelopes: the row stays, its signed bytes go (M3g). |
| Writer history | `writers`, `writer_links`, `received_ranges`, `gap_requests` | Always. A launch that commits nothing leaves no writer link to chain to. |
| Dependency work | `dependency_waits`, `release_queue`, `blocked_queue`, `core_waits` | Until released, blocked or decided. |
| Core decisions and receipts | `decisions`, `statement_floors` | Always. Decisions are not compacted in M2. |
| Security events | `identity_events` | Always. Redacted: identifiers and digests, never content. |
| Canonical base | `canonical_entities`, `tombstones` | Per installed generation. Earlier generations are retired in bounded steps. A tombstone removes the item's base from every generation (M3g). |
| Snapshot staging | `staging`, `staging_pages`, `staging_work`, `overlay_log` | Until the cut publishes or is abandoned. |
| Deletion holds | `holds`, `dispositions` | Outside replaceable generations, until coverage settles them (plan §3.4). |
| Views and index | `projections`, `conflicts`, `conflict_routes`, `search_rows` | Rebuilt from the base and residual work. A tombstoned item's view is empty and has no search row. |
| Owner work in progress | `commands`, `drafts`, `follow_up` | Until consumed. |
| Epoch lineage | `epoch_lineage` | Always. |
| The owner's recoverable edits | `recoverable_edits` | Until the owner discards them (M3g). Never indexed, projected or sent. |

## Offline outcomes

| Situation | What the owner sees | What happens |
|---|---|---|
| Save with no connection | Saved on this device | Durable before the save returns. Survives a kill at any moment. |
| A nearby device took custody | Shared with a nearby device | Custody only. It never shows as committed (L15). |
| Sent to Core, answer lost | Waiting to sync | Lookup or identical resubmission recovers it. Core decides once. |
| Core waits for missing work | Waiting for dependencies | Non-final. Never labelled committed. |
| Core decided | Committed, committed with conflict, or rejected | Only from a verified receipt or an installed decision. |
| A delete from a revoked device | Item stays hidden; "Needs review" if Core cannot settle it | Held until verified coverage settles it (plan §3.4). |
| Cached trust expired or the clock is unreliable | Capture and reading continue | Peer and Core exchange stop until trust is refreshed. |
| Storage nearly full | The save fails visibly | A save the replica cannot keep is refused, never reported. Bulk intake stops at the reserve. |
| Core moved to a new recovery epoch | Saves wait for the new baseline | A save is refused with `recoveryPending` and the caller keeps the draft. |
| A snapshot installation is interrupted | The previous view | Verified pages resume after restart, or the cut is abandoned and fetched again. |

## R1 fields the R2 catalogue does not carry

The UI must not switch to replica-backed views until these fields are mapped or retired (plan §9 M2). Replica
metadata (`revision`, `updatedAt`, `changeSequence`) is replaced by positions and is not listed.

| R1 type | Fields without an R2 operation field |
|---|---|
| Task | `unresolvedDeadlineText`, `confirmation`, `origin`, `evidenceIDs`, `extractedTitle`, `ownerCorrected`, `createdAt`, `completedAt` (terminal actions record completion, but not as this field) |
| Idea | `unschedulableReason`, `unschedulableCount`, `createdAt` |
| Capture | `channel`, `principal`, `requestID`, `processing`, `resultingIdeaID`, `resultingNewsID` |
| Preference | `origin`, `evidenceIDs`, `confirmed` |
| Event proposal | Everything except the owner's decision: `title`, `timing`, `location`, `participants`, `evidenceIDs`, `uncertainty`, `matchState`, `ownerCorrected`, `lastFollowUpAt` |

## Measured limits (Linux x86_64, synthetic data)

Each cell gives the range over four runs of the temporary suites at the tested M2 revision (register §8 M2-11). A
latency is a run's median or maximum. The suites run their tests in parallel, so other tests load the machine during
every measurement.

| Measurement | Debug | Release |
|---|---|---|
| Interactive save while 300 dependents are released in passes of 64 (store) | median 1.65–1.88 ms, max 1.72–2.26 ms | median 0.62–0.77 ms, max 0.65–0.85 ms |
| Interactive save during the same fan-out through the engine | median 1.5–4.2 ms, max 82–165 ms | median 0.62–0.91 ms, max 19–49 ms |
| Edit cost by residual operations on one item (0 / 50 / 150 / 300), median of five edits | 5.8–8.2 / 25.6–26.4 / 67.6–69.6 / 116.8–118.9 ms | 2.9–6.4 / 3.7–15.1 / 8.4–8.6 / 15.5–16.8 ms |
| WAL growth under a reader held open for 200 saves | 16,088,632 bytes; a passive checkpoint copied 97 of 3,905 frames; truncated to 0 after the reader closed | same |
| Page-limited replica (160 pages of 4 KiB) | 8 saves fit, the next was refused. Bulk intake stopped at the 60-page reserve after 7 received operations | same |

- **Residual cost grows** with the provisional operations on one item, roughly linearly from about 50. Each one is
  re-reduced on every edit. Core decisions remove them from the residual set. Five edits per run make the small
  values noisy: one release run measured 15.1 ms at 50 operations.
- **The engine's maximum save latency** during a fan-out is bounded by one release pass. Releases run 16 at a time
  inside the receiving transaction, and the rest in later passes.
- **A long-lived reader stops WAL checkpoints.** The WAL grows until the reader closes. Readers must stay short.
  Raw cleanup's truncating checkpoint waits at most 100 ms for such a reader, then stays due and is tried again
  (M3g).
- **Real disk exhaustion has not been tested.** Storage pressure was tested only through SQLite's page limit. The
  real-ENOSPC test (E-4) needs an authorized rootless volume (decision O-3), which this environment could not show.

## Raw cleanup after a committed deletion (M3g)

Logical suppression (M2) hides a deleted item at once. Raw cleanup then removes its content from the replica's
database and write-ahead log, in bounded steps that the engine runs after each reconciliation. The rules are in
`docs/SYNC-PROTOCOL.md` ("Raw cleanup after a committed deletion (M3g)") and R2-DEC-45.

| Step | What it removes | Bound |
|---|---|---|
| Tombstone installation | The item's base in every generation, a staging one included; states of the item that arrive later are not kept | The installing transaction |
| Retirement pass (`cleanUpDeletions`) | The signed bytes of work on the item, other than the delete; the owner's edits without effect are first copied to `recoverable_edits` | 256 envelopes and 256 bases per pass, 4 passes per reconciliation |
| Search index | The item's terms: FTS5 `secure-delete` at the deletion, or an `optimize` where the library lacks it | One `optimize` per storage step |
| Storage step (`maintainStorage`) | The freed pages in the write-ahead log: a truncating checkpoint | Waits at most 100 ms for readers; stays due while they block it |

- **Schema 2.** A replica at schema 1 migrates when it opens, in one transaction, and its index's terms of rows
  deleted under schema 1 wait for one `optimize`. The migration was checked on a real schema-1 replica written by
  M2's code, with a deleted canary in its index and an envelope.
- **Deletion states.** `deletionState(of:)` gives `held`, `suppressed` or `cleaned`. `cleaned` means that no
  envelope, base, view, index row or log page of the item remains in the replica's files, apart from the owner's
  recoverable edits; copies outside the replica are not covered.
- **Recoverable edits.** The owner's edits that a deletion left without effect are kept apart, with the deletion,
  until the owner discards them; the store lists them oldest set aside first. Their screen and any retention period
  are M5's.
- **The index's first secure delete.** SQLite 3.46.1's FTS5 left an index that its integrity check reports as
  malformed when the index's first secure delete was in a transaction that rolled back. The transaction that turns
  the option on therefore commits a first secure delete of a throwaway row (R2-DEC-45).
- **Canaries.** After a deletion and the engine's next reconciliation, synthetic canaries in a committed title and
  in an unsent edit were found in no table and in neither the database file nor its write-ahead log, apart from the
  unsent edit in `recoverable_edits`; once the owner discarded it, nowhere. The checks search for each canary and
  for its random tail, since an index leaf stores a term after the prefix it shares with the term before it.

## Known gaps carried forward

- **Storage outside the replica.** Raw cleanup covers the replica's own files. Backups taken before a
  deletion, devices not yet synchronized, exports, and what the file system or the storage device keeps of
  freed pages are beyond it, and no retroactive erasure is promised. Excluding the replica's file from device
  backups is M5's.
- **Superseded recovery epochs.** After a restore that supersedes an epoch, its decisions stay overlay evidence and
  can raise conflicts the new baseline already settled. M4 adds the plan §6 path: repeat the authorized lookups
  and record the current epoch's decisions in their place.
- **Compaction.**
  - Decisions are not compacted.
  - A resolution that chose a value compacted away waits.
  - Candidate lists over 64 are not yet paged.
- **Peer progress** (`peer_progress`) arrives with the nearby transport (M6).
- **Writer links after a key rotation.**
  - A writer link verifies only against its installation's current signing key.
  - Peers therefore refuse links signed before a rotation (the M1 rule).
  - Core is unaffected, because it holds key history.
- **Resolutions that do not travel.** A resolution whose conflict has not reached this replica stays unrouted and
  does not travel until it is routed.
- **Waiting for a merge.** A merge-level wait for a missing candidate is not yet a separate status.
- **Platforms.** FTS5 and SQLite behavior on Apple platforms is not verified (M5).
