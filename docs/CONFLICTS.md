<!-- How Lisa R2 merges concurrent changes and handles deletion, and how far the implementation has reached. -->
# Lisa R2 — Conflicts, merging and deletion

> **Status (M1).** The rules below are the plan's (`plans/R2.md` §3.4). M1 delivers only the signed vocabulary the
> rules need: operations that state what they observed, receipts that report conflicts, the resolution operation and
> the final non-application proof. It contains no reducer, conflict store, suppression hold or Core issuance logic.
> The replica reducers and holds arrive in M2, the Core ledger decisions and proof issuance in M3, and the owner-facing
> review in M5. Until then nothing here describes running behavior.

## Principles

- **Causal, not chronological.** For each field, a replica computes the maximal causal candidates from the versions
  each operation says it observed. Arrival order and wall-clock time never decide a winner. The same accepted set
  always yields the same result.
- **Stable order is for display only.** Candidates are shown and serialized in stable identifier order. That order
  carries no authority.
- **Nothing is silently lost.** Incompatible values stay visible with their context until the owner resolves them. An
  unseen concurrent change is never overwritten by an operation that did not observe it.

## Rules by situation

| Situation | Outcome |
|---|---|
| Different fields, or sequential changes | Independent fields merge. An operation supersedes only the candidates it observed. Owner corrections outrank any reprocessing. Inferred preferences and model suggestions stay proposals until validly accepted. |
| The same scalar, or the same held plan block | Equivalent values collapse, keeping their provenance. Incompatible values are kept with their context, the uncertainty is shown, and consequential escalation is suppressed. Planning actions on the same work are reconciled across plan versions and devices. Provably independent parts merge. Incompatible, ambiguously overlapping or infeasible intents wait for explicit resolution. |
| Resolution | The owner's resolution names every candidate reviewed, with its digest. It waits for the complete verified candidate set and never extrapolates from a cursor. A concurrent candidate the owner did not see survives the resolution. |
| Notes and tags | Notes are appended by unique note ID. Removing a tag removes only the tag additions the writer observed. An unseen addition survives. |
| Task lifecycle | Edits survive completion and cancellation. Concurrent terminal actions both persist and both suppress delivery. Reopening must name the terminal actions it reverses. An unseen terminal action stays in effect. |
| Reminder actions | Acknowledgement or dismissal of an occurrence defeats a concurrent snooze of it. Of two snoozes, the later instant that policy permits applies. Acknowledgement never completes a task by itself. |
| Derived work | Distinct plan and brief versions are kept. Generated text is never merged as an owner edit. |
| Delete and restore | Deletion defeats stale and concurrent edits. Independent work stays inspectable where retention allows. An explicit owner restoration creates a new item that records where it came from. Filtering never implies deletion. |

## What the M1 contract provides

These are protocol 2 / operation schema 1 messages in `LisaSyncProtocol`. They are verified by the M1 vectors and
the temporary contract tests.

| Rule | Contract element |
|---|---|
| Supersede only what was observed | Every operation carries `observed`: for each field it changes, the sorted, distinct operation IDs (at most 64) that last set that field as the writer saw it. It also carries up to 32 `dependencies`, each bound to an operation's body digest. |
| Conflicts reported by Core | A receipt's outcome is `accepted`, `accepted_with_conflict` or `rejected`. `conflicts` lists the affected entities, and only for `accepted_with_conflict`. |
| Resolution names reviewed candidates | `conflict.resolve` carries `field` and 1–64 `candidates` (`{digest, operation}`), plus exactly one of `chosen` (a candidate's operation) or `value` (a new owner value). |
| Observed tag removal | `idea.remove_tag` carries `tag` and `adds`: the 1–64 tag-addition operations being removed. |
| Explicit reopen | `task.reopen` carries `terminal`: the 1–64 terminal operations it reverses. Terminal verbs are `complete`, `cancel` and `delete`. |
| Reminder occurrences | `reminder.acknowledge` and `reminder.dismiss` name the `occurrence`. `reminder.snooze` adds `until_ms`. |
| Bound planning actions | Every `plan_block` verb signs the work and its revision, the plan block, the proposal digest, the inputs checkpoint, the observed state and candidates, the original interval, the planning date and zone. `adjust` adds the new interval. |
| Restoration provenance | `task.create` and `idea.create` accept `restored_from`, the item a restoration came from. |
| Final non-application of an unseen delete | `final_non_application_lookup` (what the holding replica sends) and the Core-signed `final_non_application` proof (`lisa-final-non-application-v1`). They bind the requester and its challenge, the dataset, epoch and head confirmation, the covered and effective positions, the verified revocation reference, the origin installation and signing key, the dot, the operation ID and the canonical body digest. `CoreStatementVerification` checks a proof against the held delete, the outstanding challenge, the current epoch and verified trust. |
| Identity of operations | An operation ID and a dot are each bound to the first body digest seen. An identical replay is a duplicate. Any other reuse is `identity_conflict` (L05). |

## Deletion, holds and disposition (summary of plan §3.4)

- **Provisional deletion.** A valid local or peer delete persists a suppression hold at once. The hold hides the item
  from reads, indexes, generated outputs, model inputs, replies, exports, relay, snapshots, and future reminders and
  deliveries. Only the retention-permitted recovery inputs are protected outside those paths. Permanent R1 deletion
  is never invoked provisionally.
- **Disposition.** After a verified revocation, unauthorized work stops at once. The delete's privacy hold survives
  restarts. The replica looks up the decision by ID and digest. Only two things release a hold without a tombstone:
  a verified rejection, or Core's final non-application proof.
- **Final non-application.** Core issues the proof only when both conditions hold at one committed cut:
  - the cut is at or after the origin's effective revocation, with no application or prior decision for the delete;
  - the delete can never take effect later.
  The proof is a read-only lookup result, distinct from a receipt.
- **Release.** Release happens in one publication transaction, after verified coverage of the item. The replica
  removes only that delete's hold and rebuilds from the verified base. These never release the hold: a timeout, a
  lookup miss, a missing receipt, an uncertain proof or a filtered absence. Each leaves a content-free "Needs review"
  state.
- **Committed deletion.** Irreversible retirement needs a verified applied decision or a verified effective
  tombstone. The tombstone propagates to every replica, index, derivation, export and queue. Lisa does not promise to
  erase copies it cannot reach, such as old backups, disconnected devices and earlier exports.

## What M2 implements

`LisaMerge` reduces an entity from its installed base plus residual operations. `LisaReplicaStore` keeps the base,
the residual work and the holds. `LisaSyncEngine` keeps them current.

- **Fields.**
  - A field holds the candidates no other candidate observed.
  - Independent fields merge.
  - Concurrent edits of one field keep every candidate as a conflict until a resolution names them all (L07).
  - Audit times never pick a winner (L35).
- **Order independence.** The same accepted set reduces to the same state in any delivery order, including edits
  that arrive before their creation and wait (L06, L11).
- **Deletion.**
  - An accepted delete installs a tombstone, which hides the item on every replica. The tombstoned item's view
    keeps no content. Physical removal of its retained envelopes and index terms comes at M3 (R2-DEC-10).
  - A later or concurrent edit never brings the item back, in either decision order (L10).
  - A delete from a revoked origin is held, not applied. Its prerequisites may reach Core, never peers. The item
    stays hidden until a verified decision, a tombstone or a final non-application proof settles the hold.
- **Rejection and revocation.** A rejected or revoked operation leaves the view at once, and its descendants are
  blocked. The signed input stays for review and export (L17).
- **Accounting.**
  - A provisional operation leaves the residual set once the installed base accounts for its decision.
  - A baseline of a later epoch accounts for the decisions of the epochs its verified recovery head names as
    ancestors. Re-applying them would revive values the baseline superseded.
- **Where it runs.** All of this runs in the replica. Core's reducer, which M3 builds, is to use the same
  `LisaMerge` code.

## Where to look

- Contract: `docs/SYNC-PROTOCOL.md`, `Sources/LisaSyncProtocol/Operation.swift`, `OperationCatalog.swift`,
  `Receipts.swift`, `FinalNonApplication.swift`.
- Replica: `docs/REPLICA.md`, `Sources/LisaMerge/`, `Sources/LisaReplicaStore/`, `Sources/LisaSyncEngine/`.
- Verification: `Harness/README.md` (cases M1-MESSAGES, M1-L05, M2-MERGE and M2-REPLICA) and
  `docs/VERIFICATION-SCENARIOS.md`.
