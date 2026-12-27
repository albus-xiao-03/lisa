<!-- The R2 shared data and replication contract as implemented in LisaCrypto, LisaSyncProtocol and LisaTrust. -->
# Lisa R2 — Sync protocol contract

> **Status (M2).** M1 delivered the contract layer: codecs, the message catalogue, signatures, limits, typed errors,
> negotiation and the trust decisions. M2 adds the reducers, the durable replica and the sync engine ("Replica and
> engine rules (M2)" below, and `docs/REPLICA.md`). All of it is implemented and verified on Linux (see
> "Verification" below). The engine talks to Core and to peers only through ports, which M2 exercises over
> simulated links. M3 adds the durable Core ledger (`LisaCoreLedger`, "Core ledger rules (M3)" below), Core's `/v2`
> member API (`LisaCoreAPI`, "Core's member API (M3c2, M3c3)" below) and devices' link to it (`LisaCoreLink`,
> "Devices' link to Core (M3c4)" below). A host in Core mode serves that API on its TLS listener for devices ("Core
> mode in the host (M3c5a)" below), and the owner inspects Core and revokes installations with `lisa core` ("Core's
> administration (M3c5b)" below). Core admits a device that holds the owner's invitation through its `/v2` routes
> ("First-bootstrap enrollment at Core (M3d1)" and "Enrollment routes (M3d2)" below), and the owner creates and
> cancels invitations and reviews devices never seen ("Owner enrollment administration (M3d3)" below). A device enrolls
> with Lisa's own portable client ("Device enrollment client (M3d4)" below); its Apple adapters arrive in M5, and the
> nearby transport in M6. Core's ledger also admits a device that a member introduced, at once under the owner's
> delegation or once the owner approves ("Introductions at Core (M3d5a)" below); their routes and clients follow.
> Until then, a feature name in this document is vocabulary, not a running service. The governing texts are
> `specs/R2.md`, `specs/R2-addendum-1.md` and `plans/R2.md` §3–§4.

## Modules

| Module | Holds | Depends on |
|---|---|---|
| `LisaCrypto` | P-256 public keys as 91-byte uncompressed SubjectPublicKeyInfo; low-s ECDSA signatures; signing and agreement key handles; domain separation; the enrollment token hash; HMAC key confirmation | swift-crypto |
| `LisaSyncProtocol` | Canonical JSON and base64url; identifiers; limits; typed errors; negotiation; every wire message; owner text; pairing frames and transcripts | Foundation, `LisaTime`, `LisaCrypto` |
| `LisaTrust` | Pure decisions over verified Core-signed state: roster installation and rollback refusal, freshness, nearby admission and greetings, Core statement and member verification, enrollment preflight and pins, replay identity | `LisaSyncProtocol`, `LisaCrypto` |
| `LisaMerge` (M2) | Pure reducers: per-entity state from a base and operations, field candidates and conflicts, deletion and terminal actions, conflict identities | `LisaSyncProtocol`, `LisaCrypto` |
| `LisaReplicaStore` (M2) | One SQLite replica per installation: local save, custody, causal indexes, dependency queues, decisions, delete holds, staged snapshots, projections and search | `LisaSQLite`, `LisaMerge`, `LisaSyncProtocol`, `LisaCrypto` |
| `LisaSyncEngine` (M2) | One actor per replica: verified saves, reconnect order over the `CoreLink` port, peer inventory, offer and acceptance, hold settlement | `LisaReplicaStore`, `LisaTrust`, `LisaMerge`, `LisaSyncProtocol`, `LisaCrypto`, `LisaTime` |

None of these modules opens a socket, touches a store or imports an Apple-only framework. Platform key storage plugs
in through `P256SigningKeyHandle` and `P256AgreementKeyHandle`. Each decision takes the current time as an explicit
argument.

## Encoding

**Canonical JSON** is the only wire and signing encoding.
- UTF-8 without a byte-order mark and without whitespace.
- Object keys are ASCII names matching `[a-z][a-z0-9_]*`, 1–64 bytes. They are sorted bytewise, with no duplicates.
- Integers are decimal without leading zeros or `-0`, within ±(2^53−1). Floats, exponents and `null` are refused.
- Strings use minimal escapes: `\"`, `\\`, `\b`, `\t`, `\n`, `\f` and `\r`. Other control characters use `\u00xx`
  with lower-case hex. Every other character, including `/`, DEL and non-ASCII, is written raw. Invalid UTF-8,
  overlong forms and encoded surrogates are refused.
- Nesting depth is at most 32. Each message also bounds total bytes, string bytes, array elements and object fields.
- A decoder refuses unknown fields, missing fields and wrong types. It also requires that re-encoding the decoded
  message reproduces the input exactly. A message therefore has exactly one byte form.
- A tagged document, whose `kind` selects its fields, checks the fields that any of its kinds may carry in sorted
  order. A document that both lacks its kind's field and carries another kind's field therefore always receives the
  same code.

**Values.**
- Binary values are unpadded base64url with zero trailing bits.
- Identifiers are 16 random bytes (22 characters).
- Digests are 32 bytes (43 characters).
- Key identifiers are the SHA-256 of the SPKI DER, as 64 lower-case hexadecimal digits.
- Public keys are the SPKI DER in base64url. Only uncompressed P-256 points on the curve are accepted.
- Instants are UTC milliseconds. Log positions are non-negative integers.
- A dot is (origin installation, writer incarnation, sequence ≥ 1).

## Signatures and digests

ECDSA P-256 with SHA-256. Signatures are 64 raw bytes r‖s with s in the lower half of the group order. A high-s twin
is refused, and so are r or s equal to zero or at least the order.

The signing input is the purpose label in ASCII, a zero byte, the body length as a 64-bit big-endian integer, then
the canonical body. A signed message is the canonical object `{"body": …, "sig": …}`. Verifying with a key other
than the one the body's `key_id` names fails with `unknown_key` before any signature arithmetic.

| Purpose label | Used for |
|---|---|
| `lisa-operation-v1`, `lisa-writer-link-v1` | Member operations and writer incarnation links |
| `lisa-receipt-v1`, `lisa-dependency-wait-v1`, `lisa-batch-v1` | Core decisions, waits and change-batch headers |
| `lisa-final-non-application-v1` | Core's §3.4 final non-application proof |
| `lisa-roster-v1`, `lisa-signer-continuity-v1`, `lisa-recovery-head-v1`, `lisa-tls-anchors-v1`, `lisa-assignment-v1` | Core trust statements and assignments |
| `lisa-greeting-initiator-v1`, `lisa-greeting-responder-v1` | Nearby session greetings |
| `lisa-enrollment-request-v1`, `-result-v1`, `-pending-v1`, `-query-v1`, `lisa-bootstrap-challenge-v1` | Enrollment |
| `lisa-introduction-v1`, `lisa-pairing-confirmation-v1` | Dynamic Picture pairing signatures |
| `lisa-legacy-decision-v1` | Core's decision on a legacy child (M3f1) |

A purpose label is ASCII `lisa-`, a name of lower-case letters, digits and single hyphens, `-v` and a decimal
version without leading zeros, at most 64 bytes. The check works on the label's bytes; a label without a name or a
version is refused.

Digests use the same separation and then SHA-256:

| Digest | Purpose label | Input |
|---|---|---|
| Payload digest | `lisa-payload-v1` | Canonical payload |
| Operation body digest | `lisa-operation-body-v1` | Canonical operation body |
| Roster digest | `lisa-roster-digest-v1` | Canonical roster body |
| Enrollment request digest | `lisa-enrollment-request-digest-v1` | Whole signed request bytes |
| Batch records digest | `lisa-batch-records-v1` | Canonical record array |
| Pairing commitment and transcript | `lisa-pairing-commitment-v1`, `lisa-pairing-transcript-v1` | Canonical commitment and transcript bodies |
| Comparison code | `lisa-pairing-comparison-v1` | Transcript digest. The first 8 bytes, big-endian, modulo 10^8, as eight digits. |
| Listener tag | `lisa-pairing-listener-v1` | Session ID ‖ frame number. First 8 bytes. |
| Manual rendezvous | `lisa-manual-rendezvous-v1` | Rendezvous and key commitment |
| Planning suggestion fingerprint | `lisa-planning-suggestion-v1` | Canonical planning facts of the reviewed work (M3b2) |
| Proposal review digest | `lisa-proposal-review-v1` | Canonical reviewed content of an event proposal (M3b2) |
| Legacy child digest | `lisa-legacy-child-v1` | Canonical legacy child body (M3f1) |
| Legacy parent and origin | `lisa-legacy-parent-v1`, `lisa-legacy-origin-v1` | Length-prefixed parts (M3f1) |
| Legacy identities | `lisa-legacy-incarnation-v1`, `-operation-v1`, `-entity-v1` | Length-prefixed parts (M3f1) |
| Legacy plan review | `lisa-legacy-plan-review-v1` | Canonical `{"plan_id", "revision"}` of the plan a v1 device acted on (M3f3a) |

Two inputs are fixed outside this scheme:
- **Enrollment token hash** (plan §4.2): SHA-256 of ASCII `lisa-enroll-token-v1`, a zero byte, then the 32 token
  bytes. There is no length field. Core stores only this hash.
- **Export-key possession**: `lisa-export-possession-v1` is HKDF-SHA256 info, not a signature purpose.

## Versions, features and downgrade

- **Protocol.** This build speaks wire protocol 2 and nothing below it.
  - A peer offering a lower protocol is refused with `downgrade_refused`.
  - When Core's capabilities document lists several protocols, a member negotiates protocol 2 if it is listed.
    Otherwise it takes Core's highest, so the refusal names the real reason.
  - Protocol 1 is the frozen legacy HTTP API, which never negotiates into protocol 2.
- **Operation schema.** Schema 1. Peers agree on the highest common schema, or refuse with `unsupported_schema`.
- **Features.** Protocol 2 defines nine versioned feature names (`ProtocolFeature.defined`): `operations.1`,
  `receipts.1`, `changes.1`, `snapshots.1`, `artifacts.1`, `final_non_application.1`, `trust_refresh.1`, `relay.1`
  and `assignments.1`.
  - Features are negotiated separately from the protocol version.
  - Defining a feature is not serving it. An endpoint builds its offer with `FeatureOffer.local(supported:required:)`
    from the subsystems it actually runs. A name protocol 2 does not define is refused.
  - A peer's unknown optional feature is ignored. A missing required feature on either side ends negotiation with
    `unsupported_feature`, and callers do not retry in a loop.
  - At M1 no subsystem serves any feature yet. Each feature becomes advertisable at the milestone that delivers it.
- **Versioned texts.** Owner texts (`lisa-pair:4:`, `lisa-reanchor:2:`), picture frames (`lisa-frame:1:`) and
  transcripts carry their own version. An unknown version is refused before any effect.

Versioning for stored data is settled at M1, before any store exists:
- Every stored or signed form is one of the canonical messages above.
- An unknown field is a refusal, never something to ignore.
- A new incompatible form needs a new protocol, schema, feature or text version.

## Limits

| Limit | Default |
|---|---|
| Enrolled active devices per dataset | 10 |
| Operations per batch / batch bytes | 100 / 512 KiB |
| Operation payload / whole operation | 64 KiB / 96 KiB |
| Nearby frame | 1 MiB |
| JSON depth / immediate dependencies | 32 / 32 |
| Owner text / pairing frame text | 4 KiB / 1 KiB |
| Cached roster age for new data sessions | 30 days, or less if the roster says so |

Limits are configurable through `ProtocolLimits`. Inputs are refused as soon as a bound is exceeded, before any
effect.

## Typed errors

Every refusal is a `ProtocolError` with a stable code:

| Kind | Codes |
|---|---|
| Malformed input | `malformed_json`, `malformed_base64`, `unknown_field`, `missing_field`, `wrong_type`, `invalid_value`, `limit_exceeded` |
| Versions and features | `unsupported_protocol`, `unsupported_schema`, `unsupported_feature`, `downgrade_refused` |
| Keys and integrity | `invalid_key`, `invalid_signature`, `unknown_key`, `digest_mismatch`, `checksum_mismatch` |
| Bindings and time | `dataset_mismatch`, `epoch_mismatch`, `binding_mismatch`, `expired`, `not_yet_valid`, `replayed` |
| Trust | `rollback`, `divergent_version`, `revoked`, `stale_trust`, `not_a_member`, `unauthenticated`, `forbidden` |
| State | `identity_conflict`, `dependency_missing`, `conflict` |
| Enrollment | `enrollment_response_purged` (HTTP 410): Core consumed the request but no longer holds its result |
| Capacity | `throttled`, `insufficient_storage`, `temporarily_unavailable` |

Each code also maps to an HTTP status for the Core API.

## Message catalogue

Field lists are exact. Fields marked `?` are optional and present only when meaningful.

| Message | Signer | Fields |
|---|---|---|
| Operation | Origin member | audit_ms, dataset, dependencies[{digest, operation}], entity_id, entity_type, incarnation, key_id, observed[{field, versions}], operation_id, origin, payload, payload_digest, policy, protocol, recovery_head{confirmation, epoch}, schema, sequence, verb |
| Writer link | Member | dataset, incarnation, installation, key_id, started_ms, predecessor?, predecessor_last_sequence? |
| Receipt | Core | dataset, epoch, issued_ms, key_id, operation_digest, operation_id, outcome (`accepted`, `accepted_with_conflict`, `rejected`), position, conflicts?, reason?, remedy? |
| Dependency wait | Core | dataset, epoch, key_id, missing, observed_ms, operation_digest, operation_id |
| Change batch | Core (header) | header{after, count, cut, dataset, epoch, issued_ms, key_id, records_digest, scope, through}, records |
| Final non-application lookup | — | body_digest, challenge, dataset, epoch, head_confirmation, incarnation, operation_id, origin, origin_key_id, revocation{roster_digest, roster_version}, sequence |
| Final non-application proof | Core | The lookup's fields plus covered_position, effective_position, issued_ms, key_id, requester |
| Roster | Core | capabilities, core{export_key, origin, signing_keys, tls_pins}, dataset, epoch, head_confirmation, issued_ms, key_id, max_age_s, members, policy, position, version |
| Roster member | — | capabilities, class, device, installation, name, signing_keys[{from, key, until?}], status, transport_leaves[{not_after_ms, spki_sha256}], export_key?, revoked_at? |
| Signer continuity | Old and new Core keys | body{dataset, effective_position, epoch, issued_ms, new_key, old_key_id}, new_sig, old_sig |
| Recovery head | Core | ancestors, confirmation, dataset, epoch, issued_ms, key_id, replay_manifest_digest, roster_digest, roster_version, superseded |
| Trust update | — | continuity (at most 8), roster, recovery_head? |
| Trust refresh acknowledgement | — | outcome, roster_digest, roster_version |
| TLS anchors | Core | ca_digest, certificates, expires_ms, issued_ms, key_id, leaf_pins, origin |
| Assignment | Core | assignment, dataset, device, epoch, expires_ms, fire_ms, generation, interruption, issued_ms, key_id, occurrence, subject_id, subject_type |
| Capabilities | — | dataset, epoch, features, head_confirmation, head_position, legacy, limits{batch_bytes, batch_operations, payload_bytes}, protocols, readiness, required_features, schemas |
| Health | — | dataset, epoch, head_position, readiness, checkpoint?{epoch, position} |
| Submission | — | links, operations |
| Submission response | — | replies |
| Statement reply | — | kind `receipt` {statement}, `waiting` {statement}, `unknown`, or `deferred` {reason} |
| Lookup | — | kind `decision` {digest, operation}, or `final_non_application` {lookup} |
| Final non-application answer | — | kind `proof` {statement}, `decided` {statement}, or `unavailable` {reason} |
| Changes answer | — | kind `batch` {batch}, or `snapshot_required` |
| Snapshot answer | — | kind `page` {page}, or `cut_unavailable` |
| Checkpoint report | — | epoch, position, scope |
| Error | — | code, detail, retry |
| Nearby hello | — | dataset, features, installation, nonce, protocol, required_features, role, schemas, trust{epoch, head_confirmation, head_position, roster_digest, roster_version} |
| Greeting | Member | dataset, exporter, features, key_id, protocol, receiver, receiver_nonce, receiver_trust, role, sender, sender_nonce, sender_trust, sent_ms |
| Bootstrap challenge | Core | challenge, dataset, enrollment_id, expires_ms, key_id, nonce |
| Enrollment request | Enrolling device | attempt, certificate_sha256, class, credential_verifier, dataset, export_key, incarnation, installation, issuer, leaf_pin, mode, name, proof, requested_ms, signing_key, transport_key, ca_digest? |
| Enrollment proof | — | kind `bootstrap` {challenge, token}, or kind `introduction` {display_confirmation, introduction, scanner_confirmation, transcript} |
| Enrollment result | Core | attempt, capabilities, certificate_sha256, dataset, device, epoch, export_key_id, installation, issued_ms, key_id, request_digest, roster_digest, roster_version, signing_key_id, transport_key_id |
| Enrollment pending | Core | attempt, dataset, deadline_ms, epoch, issued_ms, key_id, pending_version, request_digest, state (`waiting_for_owner_approval`) |
| Enrollment answer | — | kind `result` {result}, or kind `pending` {pending} |
| Enrollment status | — | state (`open`, `waiting_for_owner_approval`, `committed`, `purged`, `rejected`, `cancelled`, `expired`, `invalidated`), deadline_ms? (exactly while `open`, `waiting_for_owner_approval` or `committed`) |
| Enrollment query | Enrolling device | attempt, challenge, key_id, query, request_digest |
| Pairing frame (`lisa-frame:1:`) | — | challenge, ephemeral_key_sha256, expires_ms, frame, purpose, role, session, v |
| Pairing party | — | agreement_key, class, contribution, export_key, name, nonce, role, signing_key, transport_key |
| Pairing transcript | — | challenge, core{core_key, leaf_pins, mode, origin, ca_digest?}, dataset, display, display_commitment, ephemeral_key_sha256, expires_ms, exporter, presenter, presenter_epoch, scanner, scanner_commitment, session, v |
| Pairing confirmation | Party's operation and transport keys | export_proof, op_sig, role, session, transcript_digest, transport_sig |
| Introduction | Presenter | candidate_class, candidate_export_key, candidate_name, candidate_signing_key, candidate_transport_key, confirmed_ms, dataset, epoch, expires_ms, key_id, presenter, scope, session, transcript_digest, delegation_policy? |
| Introduction withdrawal | — (the member route authenticates the presenter) | session |

The operation catalogue (schema 1) lists 30 entity-verb pairs, each with a payload schema:
- task: create, update, set_status, complete, cancel, reopen, delete, add_note
- idea: create, update, set_lifecycle, add_tag, remove_tag, add_note, delete
- capture: create, delete
- preference: set
- plan_block: accept, adjust, lock, reject, defer, complete
- reminder: acknowledge, dismiss, snooze
- proposal: accept, dismiss
- conflict: resolve

Devices may write only the preference keys in `ProjectionAllowlist.deviceWritablePreferenceKeys`. Core-administered
keys never travel as device operations.

## Owner texts and pairing

- **`lisa-pair:4:<object>:<checksum>`.** Printable ASCII, at most 4 KiB.
  - The object is base64url canonical JSON. The checksum is the first 8 hex digits of SHA-256(prefix ‖ object).
  - The text carries the origin, pin or CA mode, leaf pin, CA digest, dataset, enrollment ID, intended name and
    class, expiry, the 32-byte token and Core's key with its full fingerprint.
  - A fingerprint without its key is refused.
  - Origins are `https://` with a lower-case DNS name, a canonical dotted IPv4 address or a bracketed RFC 5952 IPv6
    address, and an optional port without leading zeros.
  - Every check runs before anything is sent, so a refused text discloses no token.
- **`lisa-reanchor:2:`.** Re-anchors one device after loss of Core's signing key. It names the device, the dataset,
  the confirmed epoch, Core's new key with its full fingerprint, the confirmation, the exact digest of the
  confirmation's head, and the length and SHA-256 of a bounded signed continuity proof. A device checks the proof
  against the trust it holds before it installs anything ("Re-anchoring after a lost signing key (M3e6a)", below).
  It grants no membership and changes no TLS pin.
- **Dynamic Picture.**
  - Frames carry only the version, purpose, display role, session, an increasing frame number, a one-use challenge,
    the expiry and the SHA-256 of the attempt's ephemeral key.
  - Each party commits to its signing, transport, export and one-attempt agreement keys and a 32-byte contribution
    before revealing them.
  - The transcript binds both parties, both commitments, the intended Core descriptor, the dataset and presenter
    epoch, the expiry and the TLS exporter. Both screens show its eight-digit comparison code.
  - Each party approves the exact transcript with both its operation key and its transport key. The approval
    includes an export-key possession proof: HMAC-SHA256 of the transcript digest under HKDF-SHA256(ECDH(export key,
    peer's challenge key), salt = session, info = `lisa-export-possession-v1` ‖ 0 ‖ role). Core checks the
    signatures. The peer checks the proof with its challenge key.
  - Any key shared between the parties is refused as reflection.

## Trust decisions (LisaTrust)

- **First trust** (`TrustEvaluator.establish`).
  - Starts from the Core key the owner text pinned or the pairing transcript confirmed.
  - The roster must be for the dataset and signed by a key that continues the anchor. Keys before the anchor are
    not trusted.
  - A roster that names a confirmed recovery head must bring that head.
- **Updates** (`TrustEvaluator.evaluate`) install, report "current", or refuse:
  - a lower version, policy or in-epoch position (`rollback`);
  - a different roster with a held version (`divergent_version`);
  - another dataset;
  - an unproven signer change (`unknown_key`);
  - a member that disappears without revocation (`binding_mismatch`);
  - an installation that changes device (`identity_conflict`);
  - a revoked member that reappears;
  - a new epoch without a signed recovery head continuing the lineage (`epoch_mismatch`).
- **Core signers.**
  - A roster is signed by the Core key whose validity covers the roster's position. The key must be held already,
    or be the anchor, or be introduced by a continuity statement that both the old and the new key signed and whose
    positions the roster's history records.
  - Within the held epoch positions only move forward, so a key retired before the held position cannot sign.
  - A new epoch may rewind positions, so its roster must also be signed by the history's open (current) key. A
    retired key never signs a new epoch. Core therefore starts a new epoch at or after its current key's first
    position, and never during an announced rotation.
  - A continuity statement must come from an epoch of the installed lineage: the roster's epoch, the held epoch, or
    an epoch the recovery head continues or supersedes (`epoch_mismatch`).
- **Recovery heads.**
  - A head must be for the roster's dataset, epoch and confirmation. It names this roster or an earlier version,
    with the digest this replica verified for that version when it holds one.
  - A head is signed by its roster's signer. When Core rotates its signing key, it re-issues the current head under
    the new key with the same lineage and replay manifest, and serves it with every roster.
  - A held head forwarded again byte for byte is kept. Another head for the same confirmation must repeat the held
    head's lineage and replay manifest (`divergent_version`).
- **Freshness.** A roster is usable for new data sessions for min(30 days, its own maximum age) from issue. A clock
  earlier than issue minus 5 minutes is unreliable.
- **Nearby admission.** A data session needs:
  - fresh trust and opposite roles;
  - no reflected installation or nonce;
  - both members active;
  - a bound, unexpired TLS leaf;
  - negotiated features;
  - a signed greeting within 10 minutes that binds both nonces, the exporter and both trust summaries.
  Peers with different roster versions get a trust-refresh-only session when both support `trust_refresh.1`.
- **Core statements.** Receipts, waits, batches, assignments, TLS anchors and final non-application proofs verify
  against Core's key at the stated position. For a change batch or snapshot page that position is its `cut`
  (R2-DEC-11). The proof must match the held delete, the outstanding challenge, the current epoch and the verified
  revocation reference.
- **Replay identity.** An operation ID and a dot are each bound to the first body digest. An identical replay is a
  duplicate. Any other reuse is `identity_conflict` (L05).

## Replica and engine rules (M2)

These rules are what `LisaReplicaStore` and `LisaSyncEngine` implement. They fill in details that plan §3 leaves to
the implementation. Decision R2-DEC-10 records them.

### Change records

- **Record kinds.** A change batch or snapshot page carries change records in increasing position order:
  - `entity`: type, ID, revision and canonical state;
  - `tombstone`: type, ID, deleting operation and its digest;
  - `removal`: an entity left the scope;
  - `decision`: operation, digest, dot, outcome and conflict references.
- **Accounting rule.** Core records every accepted operation's entity at a later position than its decision. The
  installed base therefore accounts for an accepted decision once the entity's base position passes it, in the same
  epoch.
- **Gaps in a range.** A range may contain positions with no record. Positions only increase.
- **Conflict references** are derived from the entity key and field under the purpose `lisa-conflict-id-v1`.

### Core and peer ports

- **`CoreLink`.** The engine's Core port has six calls:
  - `trust`;
  - `submit(links:operations:)`, which answers each operation with a receipt, a dependency wait, `deferred` or
    `unknown`;
  - `lookup(operation:digest:)`;
  - `changes(scope:epoch:after:maximumRecords:)`, which can answer `snapshotRequired`;
  - `snapshot(scope:cut:after:maximumRecords:)`, which can answer `cutUnavailable`;
  - `finalNonApplication`, which answers with a proof, a decision or `unavailable`.

  Every signed item crosses the port as canonical bytes. The engine decodes and verifies it.
- **Peer exchange.**
  - **Inventory.** It lists held writer ranges, wanted operation IDs and undecided operation IDs.
  - **Offer.** It answers an inventory with writer links, operations and receipts. Operations go dependency-first.
    The offer is bounded by `maximumBatchOperations` and `maximumNearbyFrameBytes`.
  - **Acceptance.** It verifies every link and operation against the verified roster before taking custody, and
    every relayed receipt as a Core statement. It yields to other work at a fixed interval and stops early under
    throttling or storage pressure.
  - **Acknowledgement.** It records custody only and never implies a decision.

### Saving and submission

- **Reconnect order** follows plan §3.3:
  1. refresh trust and apply revocations;
  2. catch up from the cursor, or install a snapshot;
  3. submit eligible operations dependency-first;
  4. catch up again;
  5. settle delete holds;
  6. release dependents in bounded passes.
- **Which operations may go to Core.** An operation may travel when it is ready and not revoked, under review or
  held. One addition: an undecided prerequisite of an undecided held delete may go to Core, but never to a peer.
  Otherwise such a delete could wait forever for its own held creation (plan §3.4: process prerequisites without
  publishing held content).
- **Delete holds.** A delete received after its item's tombstone creates no hold.
- **Committed deletion.** The view of a tombstoned item is empty, and the item has no search row. Raw cleanup then
  removes its retained envelopes and index terms from the replica's files ("Raw cleanup after a committed deletion
  (M3g)" below, R2-DEC-45).
- **Writer links.** A new writer names the latest earlier writer of its installation that committed an operation,
  with that writer's last durable sequence. A launch that commits nothing leaves no trace, so every named
  predecessor has a signed link. A restored database never continues an earlier writer's counter.
- **Saves during an epoch change.** While the installed epoch differs from the verified trust epoch, a local save is
  refused with `recoveryPending` until the new baseline installs. The caller keeps the draft.

### Epochs and statements

- **Epoch lineage.** A snapshot page carries the ancestors named by its epoch's verified recovery head, oldest first.
  A baseline of the epoch accounts for its ancestors' decisions. Decisions of any other earlier epoch, such as one a
  restore superseded, stay overlay evidence until a current-epoch decision accounts for them (M4 completes that
  path).
- **Statement floor (R2-DEC-09).** For each local operation, the replica records the installed epoch and position
  at save. A receipt for the operation, whether direct, looked up or relayed, must follow that floor:
  - in the same epoch, a later position;
  - otherwise, a later epoch in the verified lineage;
  - if the floor's epoch is outside the lineage, the current epoch.

  A retired Core key therefore cannot vouch for work saved after the replica had verified positions beyond the
  key's validity.

### Bounded work

| Bound | Default |
|---|---|
| Dependents released inside a receiving transaction | 16; the rest wait in a queue for later passes |
| Settle passes per call | 64 |
| Catch-up pages per reconcile | 256 |
| Records per page | 100 |
| Submission rounds | 16 |
| Gap requests | backoff from 30 s, doubling, capped at one hour, with random jitter |

## Core ledger rules (M3)

`LisaCoreLedger` keeps Core's authoritative record in the Core database (migration v5): operation identities and
decisions with their signed receipts, writer links, dependency waits, canonical entity states, the change log, signed
rosters, Core's signing-key history with continuity statements, recovery heads and redacted security events.
R2-DEC-11 records why each rule below was chosen.

### Decisions and positions

- A decision, its effect on canonical state, its change records and its signed receipt commit in one short
  synchronous transaction. Core signs inside it with the key its stored history names as current.
- One position counter runs across epochs. A decision takes a position and its effect the next. A revocation, a
  signer rotation and a new epoch each reserve a position of their own.
- Submission order for each operation:
  1. **Identity.** Changed content under a recorded operation ID or dot is deferred as `identity_conflict` and
     reported; nothing is reserved.
  2. **Authority.** Work that is not verifiably a member's is deferred as `unauthorized`; nothing is reserved.
     Genuine work under a revoked authority is recorded and rejected as `revoked_origin`.
  3. **Writer link.** Work needs its installation's link for its incarnation (`missing_writer_link`).
  4. **Throttle.** At the waiting bound new work is deferred as `throttled`.
  5. **Evaluation.** Lineage, policy and dependencies; then the reducer decides.
- Deferred answers are not decisions: the device may submit the same bytes again.

| Rejection code | When |
|---|---|
| `revoked_origin` | The origin's authority ended before the decision, in any incarnation. |
| `writer_fork` | The work continues an incarnation that a successor's link closed at an earlier sequence. |
| `unknown_lineage` | The work names an epoch Core never had. |
| `unknown_policy` | The work needs a newer policy version than Core has. |
| `dependency_digest_mismatch` | A declared dependency is recorded with other content. |
| `rejected_dependency` | A dependency, declared or referenced, was rejected. |
| `dependency_cycle` | Waiting would close a dependency cycle. |
| `unknown_target` | No item can be determined for the work. |
| `merge_refused`, `unresolved_reference` | The reducer refuses the work or cannot resolve what it names. |
| `state_too_large` | The item's state after the work would not fit one batch. |
| `invalid_value` | Core cannot use a value of the work: a preference value its owner settings refuse, or a channel choice that would turn on a channel the host has off. |

### Batches, snapshots and expiry

- Core signs every change batch and snapshot page with its current key; devices verify it at its `cut`.
- Core serves a cut only from the current key's `from`, the compaction horizon and the epoch start up to the head.
  Otherwise it answers `cutUnavailable`, and the engine starts a new cut.
- A batch or page never exceeds the batch byte bound. No record is larger, since Core refuses a change whose item
  state would not fit one batch (`state_too_large`).
- Expiry removes decision records and superseded entity records but keeps each item's latest record, so every cut
  from the horizon on is complete. An older cursor needs a snapshot.

### Trust, deletion and proofs

- `trust_update` carries the current roster, the continuity statements the requester's anchor needs (the newest
  eight without an anchor) and the confirmed recovery head, re-issued under the current key after a rotation.
- A revocation re-evaluates the origin's waiting work at once, so it is rejected even when its dependencies never
  arrive, and its dependents follow.
- A committed deletion clears the item's state, removes its earlier entity records from the change log and retires
  the signed bytes of every decided operation on the item, in the deciding transaction. Identities, digests,
  decisions and receipts remain. The host then truncates Core's write-ahead log (M3g).
- A final non-application proof is issued only under the conditions R2-DEC-11 lists. A recorded decision is
  returned instead, and every answer is read-only.

### Core's own changes and the domain projection (M3b)

`LisaCoreDomain` connects the ledger to Core's R1 records. R2-DEC-12 records why each rule below was chosen.

- **Core's writer.**
  - Every canonical change Core makes itself is a schema-1 operation that Core signs under its own writer.
  - The writer's origin is random, fixed for the dataset and never a roster member. A device's work under it is
    deferred as `unauthorized`.
  - Every start of Core is a new writer incarnation that names its predecessor and the predecessor's last sequence,
    so no dot repeats, even after a restore.
- **Routing.** Core's services write through `LedgerRecordStore`. Each write transaction is also a ledger
  transaction. When a task, idea, capture or synced preference record is inserted, changed or deleted, Core decides
  its own operations for the same change in that transaction.
  - Only changed fields travel. An update observes every current candidate of the fields it sets, so it supersedes
    them. Untouched fields keep their candidates and conflicts.
  - **Task status.**
    - Completion and cancellation are terminals.
    - Leaving one is an explicit `reopen` that names every effective terminal.
    - The active states use the status register.
  - **Tags.** Each new tag gets its own `add_tag`. A `remove_tag` names the additions of the tag it removes, at most
    64 per operation.
  - **Captures.** A saved capture never changes. A change to one of its synced fields is refused.
  - **Preferences.** Only device-writable keys replicate, and only an effective value (explicit, or inferred and
    confirmed). Core-administered keys never replicate.
  - **Dependencies.** Core decides its own operation at once, against everything current, so its dependencies are
    informational. They are, in order, creations, named operations and observed versions, cut at the
    immediate-edge bound.
  - **Refusal.** If Core refuses its own change, the whole service transaction rolls back, domain write included.
    Core refuses a change that would be rejected, that has no effect on a deleted item, that arrives while
    admission is closed, or that holds a value that cannot travel.
- **Wire bounds.**
  - A title or summary travels as its longest whole-character prefix within 512 bytes. Core keeps the whole text,
    and a device's value equal to that prefix keeps it whole.
  - Other content over its bound is refused, never cut: notes (16 KiB), an idea's original text and a capture's
    text (48 KiB), URLs (2 KiB) and tags (at most 32, each 1–64 bytes).
- **Removing a preference.**
  - Schema 1 has no verb that clears a preference. When the owner deletes a synced preference at Core, as R1
    allows, Core publishes the preference's empty state as an ordinary entity record. This is the one canonical
    change Core makes without an operation.
  - The removed values leave the change log, and the operations that set them keep no signed content, as for a
    deletion.
  - The key stays usable. A set decided afterwards sets the value again, even one a device made before it learned
    of the removal.
  - The empty state is not a `removal` record. A `removal` means leaving a scope's window, and replicas would then
    show their own earlier accepted value again.
- **Projecting devices' work.** In the deciding transaction, a device's accepted operation updates Core's records.
  - Only fields whose register changed are written.
  - For a conflicted register, Core keeps its record's value when it is a candidate, otherwise it takes the first
    candidate in display order. The choice carries no authority: the conflict stays until the owner resolves it.
  - A device's edit counts as the owner's correction. A material change advances the item's change sequence.
  - A device's capture becomes Core's capture once. Shared text and links also become the news item R1 makes.
  - A committed deletion deletes Core's record, marks briefs that cite it stale and is audited under the device.
  - A device's preference becomes an explicit, confirmed value.
- **Values Core cannot use** (`invalid_value`). Before anything is applied, Core rejects:
  - a preference value its owner settings refuse;
  - a channel choice that names notifications while the host's configuration turns them off;
  - a channel choice that names email while Core's administration turns it off.
- **Follow-ups.**
  - Each projected change records, in the deciding transaction, the R1 domain change it implies, so plans,
    reminders and briefs are recomputed.
  - The application reads the follow-ups (`CoreFollowUps.pending`), propagates them and then completes them.
  - Work is done at least once, so propagation must be safe to repeat.

### Devices' agenda actions at Core (M3b2)

A device's accepted plan-block, reminder and proposal actions change Core's plans, reminders and event proposals in
the deciding transaction. R2-DEC-13 records why each rule below was chosen.

- **Planning actions.** The work's register for the action's date, occurrence and part gives the owner's intent,
  which Core applies to its plan for the planning date and zone.
  - **Binding.** The action acts on the work's block at the placement the owner saw (`original`), preferring the
    block named by `plan.block_id`. An identifier alone never binds, and a new suggestion is never promoted.
  - **Current plans.** A plan is current when its zone is the owner's and its date is today or later there. Only a
    current plan gains a block or a move. Core computes a current plan it has not made yet, and plans a current plan
    again after the action, around the blocks it holds.
  - **Accept, lock and complete** set the bound block's state. Without one, a current plan holds the work at the
    reviewed placement when the work can still be planned and the time is free of busy calendar events and other
    held blocks. Completion needs neither check. Otherwise the plan notes why the intent waits.
  - **Adjust** moves the block by R1's `PlanBlockMove` rules and locks it.
  - **Reject** marks the block rejected. Core remembers the rejection only when `inputs.suggestion_fingerprint`
    equals its own digest of the work's agreed planning facts.
  - **Defer** releases the block's slot.
  - **Supersession.** An earlier held placement in the same register that the action replaced stops holding time.
  - **Disputes.** When the register is conflicted, the work's accepted and locked blocks at every candidate
    placement become suggestions, and the plan asks the owner to choose.
  - **Reminders.** A block that stops holding time loses its reminders in the same transaction.
  - **Lifecycle.** Acceptance or a move schedules an idea available for planning, and completion marks it explored.
    Completing a block never completes a task. This is a consequence every replica derives from the planning
    action, not a lifecycle operation: the replicated lifecycle register keeps the owner's explicit choices.
  - **Refused** (`invalid_value`): work Core does not hold, a placement outside the planning date's day in the
    zone, and a move (`change`) that is not on whole minutes.
- **Suggestion fingerprint** (`lisa-planning-suggestion-v1`). SHA-256, under that purpose, of the canonical JSON
  object `{"date", "deadline"?, "estimated_minutes"?, "priority"?, "work": {"entity_id", "entity_type"}}`.
  - `date` is the planning date as `YYYY-MM-DD`. The other facts are the work's register values as they travel.
  - A fact that is unset, cleared or not agreed is left out. Core remembers no rejection while any of the three
    registers is in conflict.
- **Reminder actions.** The action must name Core's reminder and its occurrence (`invalid_value` otherwise). Core's
  reminder takes the occurrence's canonical outcome:
  - a closure acknowledges it when any device acknowledged, and dismisses it otherwise;
  - a snooze defers it to the latest instant, unless Core's reminder is already snoozed to that instant or later,
    or fired at or after it;
  - a finished reminder stays as it is.
  - Acknowledgement never completes the task. The reminder's notifications are resolved and its pending
    deliveries suppressed.
  - No snooze policy bound applies yet (M8).
- **Proposal decisions.** `digest` is the review digest Core issues with the proposal (`lisa-proposal-review-v1`):
  SHA-256 of the canonical JSON object `{"id", "timing", "title"}`.
  - `timing` is `{"kind": "timed", "start_ms", "end_ms"?, "zone"?}`, `{"kind": "date", "date"}` or
    `{"kind": "unknown"}`.
  - Core refuses (`invalid_value`) a decision whose digest does not match the proposal's current content, whose
    `revision` is later than Core's, or that accepts a dismissed proposal.
  - Acceptance means the owner reports the event added to a calendar. Dismissal dismisses. Lisa never writes to a
    calendar.
  - Concurrent different decisions conflict on `decision`. Core keeps the one its record reflects when it is a
    candidate, otherwise the first in display order, until the owner resolves the conflict.
- **Audit and follow-ups.** Every change is audited under the device. A changed plan records `.planChanged`, which
  only resynchronizes reminders, and a changed proposal records `.proposalChanged`.
- **Core's own agenda actions** stay R1-local in M3: Core decides no canonical operation for its plans, reminders or
  proposals.

### Member authentication and checkpoints (M3c1)

R2-DEC-14 records why each rule below was chosen.

- **Two proofs.** A member request is authenticated by both of these:
  - its 256-bit device credential. Core stores only the credential's SHA-256 verifier, in migration v7's
    `ledger_member_credentials`, one per installation and unique;
  - the TLS client leaf its connection proved possession of. The SHA-256 of the leaf's SPKI must equal one of the
    installation's `transport_leaves` in the current roster, and that binding's `not_after_ms` must be later than
    Core's clock.
- **Outcomes.** The installation must be active in the current roster; a revoked one is refused as `revoked`. A
  malformed or unknown credential, a missing or unbound leaf and an expired binding are `unauthenticated`.
  Loopback, a VPN address and a reverse proxy confer nothing.
- **Admission.** An admission stores the verifier with the roster change. A verifier or installation that already
  has one refuses the admission and changes nothing.
- **Checkpoints.** Core keeps each installation's latest report for its scope (migration v7, `ledger_checkpoints`):
  the epoch, the position through which the device durably installed, and when Core received it.
  - Only an active member reports, for itself, for Core's scope and current epoch, at a position from the epoch
    start to the head. Other reports are refused and change nothing.
  - A lower report replaces a higher one, as after a device restores its own backup.
  - Reading changes or a snapshot never records a report.

| Ledger error | Protocol code | HTTP |
|---|---|---|
| `unauthenticated` | `unauthenticated` | 401 |
| `revoked` | `revoked` | 403 |
| `epochMismatch` | `epoch_mismatch` | 409 |

### Core's member API (M3c2, M3c3)

`LisaCoreAPI` answers members' `/v2` requests from the Core ledger; it opens no socket. R2-DEC-15 records why each
rule below was chosen.

- **Listener.** Member routes need Lisa's native TLS listener set to request client certificates
  (`APIClientCertificates.requested`).
  - Every handshake asks for a certificate, names no certificate authority, and proceeds with or without one. The
    chain is not validated, since a device leaf is self-signed and the roster binds it. TLS still verifies the
    client's CertificateVerify signature, so a connection carries a leaf only when its client holds the leaf's key.
  - The connection reads the leaf's SPKI and validity once, at its first request, and gives them to every request.
  - A listener that does not request certificates, a plain listener and a reverse proxy carry no leaf. Every
    member request on them is `unauthenticated`.
- **Authentication.** `Authorization: Bearer <credential>`, the 32-byte credential in unpadded base64url; the
  scheme is compared without case. The leaf's key must be P-256, and Core's clock must be within the leaf's
  validity, whose start may be up to `certificateClockSkewSeconds` (default 300) ahead. The ledger then checks
  both proofs (M3c1).
- **Order of checks.** Route, method, authentication, body, then the route's query and document. An
  unauthenticated caller learns only whether a route and method exist.

| Route | Method | Body | Answer |
|---|---|---|---|
| `/v2/capabilities` | GET | none | Capabilities |
| `/v2/health` | GET | none | Health: readiness and the requester's own last checkpoint |
| `/v2/trust?since=` | GET | none | Trust update; `since` names a held Core key, for the continuity from it |
| `/v2/operations` | POST | the transport bound | Submission response: one statement reply per operation, in order |
| `/v2/receipts/lookup` | POST | 64 KiB | A statement reply for `decision`; a final non-application answer otherwise |
| `/v2/changes?scope=&epoch=&after=&limit=` | GET | none | Changes answer: a signed batch, or `snapshot_required` |
| `/v2/snapshot/chunks?scope=&after=&cut=&limit=` | GET | none | Snapshot answer: a signed page, or `cut_unavailable`. Without `cut`, a new cut at the head |
| `/v2/checkpoints` | POST | 4 KiB | `204`; the report is recorded |

- **Queries.** An undefined parameter is `unknown_field` and a missing one `missing_field`. Positions and limits
  are decimal integers without sign or leading zeros, at most 16 digits. `limit` is 1 to the batch bound, which
  is also its default.
- **Transport documents.** Canonical JSON like every R2 message, but unsigned. They carry signed statements as their
  exact canonical bytes in unpadded base64url, and each statement is verified on its own. They decode within
  `ProtocolLimits.transportJSON`: a full batch in base64url plus 16 KiB, depth 4, at most a batch's operations per
  list and 16 fields per object.
- **Answers.** `200` with `Content-Type: application/json`, or `204` for a checkpoint, always with
  `Cache-Control: no-store`.
- **Refusals.** Every refusal is an error document with its code's HTTP status.
  - `retry` says what the caller may do: `never` (400, 413, 426), `after_reauthentication` (401), `stop` (403),
    `after_refresh` (409) or `later` (429, 503, 507, with `Retry-After: 5`). A 401 carries
    `WWW-Authenticate: Bearer`.
  - An unknown `/v2` route is `unsupported_feature`, and the refusal names no part of the path. A wrong method and a
    GET with a body are `invalid_value`. A body above the route's bound is `limit_exceeded`.
  - Closed admission refuses submissions as `temporarily_unavailable`; reads are still served.
  - An internal failure is `temporarily_unavailable`, "Core cannot serve this request now".
  - A detail never carries a credential, a verifier or owner content. Core logs a refusal by route and code, and an
    internal failure by route and error kind.

| Ledger error | Protocol code | HTTP |
|---|---|---|
| `forbidden` | `forbidden` | 403 |
| `limitExceeded` | `limit_exceeded` | 413 |
| `invalidRequest` | `invalid_value` | 400 |
| `admissionClosed` | `temporarily_unavailable` | 503 |
| `notInitialized`, `alreadyInitialized`, `signerUnavailable`, `corrupt`, `coreWriteRefused` | `temporarily_unavailable` | 503 |

### Devices' link to Core (M3c4)

`LisaCoreLink` gives the engine its `CoreLink` port over Core's member API. `HTTPCoreLink` serves one enrolled
device over an `APITransport` the platform provides. It opens no socket, holds no key and imports no network
library. R2-DEC-16 records why each rule below was chosen.

- **Transport.** The transport supplies TLS to Core's origin. It presents the device's client certificate and
  accepts only a server key whose SPKI SHA-256 digest the roster pins (`tls_pins`). The link adds the credential
  and never sees a key or a certificate.
- **Requests.** Every request carries `Authorization: Bearer <credential>` and `Accept: application/json`. A
  request with a body declares `Content-Type: application/json`. A page asks for between one record and the batch
  bound, whatever the engine asked for.

| Call | Request | Answer used |
|---|---|---|
| `trust()`, `trust(since:)` | `GET /v2/trust`, with `since` for an anchor | The trust update's bytes, declared JSON and within the control bound. The engine verifies them |
| `submit(links:operations:)` | `POST /v2/operations` | One reply per operation, in order |
| `lookup(operation:digest:)` | `POST /v2/receipts/lookup`, `decision` | A statement reply |
| `finalNonApplication(_:)` | `POST /v2/receipts/lookup`, `final_non_application` | A proof, a receipt or `unavailable` |
| `changes(scope:epoch:after:maximumRecords:)` | `GET /v2/changes` | A signed batch or `snapshot_required` |
| `snapshot(scope:cut:after:maximumRecords:)` | `GET /v2/snapshot/chunks` | A signed page or `cut_unavailable`. Every page after the first names its cut |
| `capabilities()`, `health()` | `GET /v2/capabilities`, `GET /v2/health` | The document, within the control bound |
| `reportCheckpoint(_:)` | `POST /v2/checkpoints` | `204`. Nothing is sent before the replica has installed an epoch |

- **Answers.** An answer is used only when it has its route's status (`204` for a checkpoint, `200` otherwise),
  declares a JSON media type (parameters such as `charset` are allowed) and decodes within its bound. Signed
  statements pass to the engine as their exact bytes, and the engine verifies each one.
- **Refusals.** Any other answer is a refusal only when it is a JSON error document whose code's status is the
  response's status: `CoreLinkError.refused(document, retryAfterSeconds:)`. `Retry-After` counts only as one to
  five ASCII digits, at most 86 400 seconds; any other form gives no delay. Every other answer is
  `CoreLinkError.invalidAnswer`. Transport failures stay the transport's own `APITransportError`.
- **No retries in the link.** The scheduler (M5) follows `retry` and the delay. Sending an operation again is safe,
  since Core decides it once. After a lost answer, the next catch-up records the decision from Core's history.

### Core mode in the host (M3c5a)

`LisaHost` runs as its dataset's Core when the configuration's `core` section is enabled (`HostCore`). R2-DEC-17
records why each rule below was chosen.

- **Configuration.** `core` holds `enabled`, `origin`, `signingKeySecret`, `exportKeySecret`, `nextTLSKeyPins` and
  `certificateClockSkewSeconds`; `config.example.json5` describes each one.
  - The origin is exactly `https://host[:port]`: a lower-case DNS name without a trailing dot, an IPv4 address or a
    bracketed IPv6 address, and a port from 1 to 65535 without leading zeros.
  - The keys are references to unencrypted P-256 PEM private keys, in PKCS #8 or SEC 1 form.
  - Core mode needs `api.tls.mode native`. The validator reports a missing origin, a missing key reference and any
    other TLS mode at `core.enabled`.
- **Opening.** The host opens the ledger right after its store, before anything writes.
  - Core mode creates the dataset only when the store holds no ledger and no records. A data directory that holds
    records of an earlier Lisa is refused; converting them is the cutover, which this version does not do.
  - Core mode then reopens the same dataset on every start. A signing key other than the one Core signs with is
    refused; a lost signing key is recovered by re-anchoring (plan §6).
  - A host without Core mode refuses a data directory that holds a Core ledger.
  - The host's services write through the ledger (`LedgerRecordStore`), so the owner's changes made over v1 are
    Core's own decided changes and reach every member.
- **Roster.** The roster pins the SHA-256 digest of the TLS leaf's SPKI, then each configured next pin that differs
  from it. At every start the host publishes a roster only when the origin, the pins or the export key changed.
- **Listeners.**
  - The TLS identity is read once, when the host opens. It asks every connection for a client certificate, and the
    listener for devices uses it.
  - `/v2` is answered by Core's member API on the listener for devices only. Elsewhere it is refused before any
    authentication with `unsupported_feature` (`426`), naming no part of the request.
  - Every other request on the listener for devices goes to v1's router, as on an R1 host, which serves apps
    paired by R1's pairing ([M3f4](#v1-for-legacy-devices-m3f4)), and `/v2/capabilities` reports
    `legacy: "open"`. The owner listener keeps v1.
- **Body bounds.** The server bounds a request body by its target's path, matched as sent, at a segment boundary
  and before any query.
  - `/v2` and the paths under it get the largest route bound, which is the transport bound. Each route then applies
    its own bound after authentication.
  - Every other target keeps v1's 256 KiB. A body above its bound gets the server's own `413`.
- **Follow-ups.** The follow-ups a device's decision records are applied to Core's agenda through
  `LisaApplication.propagate`, as R1 applies its own changes.
  - A consumer drains them in batches of 256, at most 16 batches per drain. It applies each batch before completing
    it, so a crash applies a batch again; the work is safe to repeat.
  - While `lisa serve` runs, every submission that Core answers with `200` wakes the consumer. The consumer also
    drains once when it starts, so follow-ups an earlier run left are applied without a new submission. It stops
    with the server.
  - Every runtime cycle also drains, which serves `lisa run-once` and the embedded host. A batch that cannot be
    applied stays pending, and the cycle reports it.
  - The same cycle compacts Core's expired history once per maintenance interval.
- **Restore.** R1's `lisa restore` refuses a backup that holds a Core ledger, and refuses to replace a database that
  holds one. Restoring would rewind members' confirmed history; Core recovery restores under a new recovery epoch
  (plan §6, M3e). A database that cannot be read is still replaced, as in R1.

### Core's administration (M3c5b)

The owner inspects Core and revokes its installations with `lisa core` (`docs/OPERATIONS.md`, `docs/API.md`).
R2-DEC-18 records why each rule below was chosen.

- **Documents.** `GET /admin/core/status` and `GET /admin/core/devices` are built from one ledger overview, read in a
  single transaction. The overview holds Core's summary, every member of the current roster and each installation's
  replication reports.
  - The status names the dataset, epoch, history positions, roster version, signer key ID, origin and published TLS
    pins. It also gives the member, operation and security-event counts, and whether admission is open and coverage
    complete. It carries no owner content.
  - The devices list keeps roster order. For each installation it shows the latest report of the current epoch, by
    the time Core recorded it. A report from an earlier epoch says nothing about the current history and is left
    out.
- **Revocation.** `POST /admin/core/devices/{installation}/revoke` reserves a position. It publishes a roster that
  marks the installation revoked from that position, without transport leaves or capabilities. Core then evaluates
  the installation's waiting operations again, which rejects them.
  - Revoking an installation already revoked changes nothing and answers `alreadyRevoked`. The ledger's write
    transaction decides whether a request revoked it (`CoreLedger.revocation(of:nowMilliseconds:)`), so of two
    revocations that run at once exactly one answers that it revoked.
  - Before it answers, the host drains the follow-ups once, on the consumer's actor, so the agenda takes in what the
    revocation released. A drain that stops at its bound wakes the consumer. A failed drain is reported as
    `agendaProblem`; the revocation stands, and a later drain applies the rest.
- **Who may administer.**
  - The owner listener serves `/admin/core` to local peers with the owner credential of the run. The host's
    in-process owner transport serves it too.
  - The listener for devices answers it as v1 answers an unknown route, in Core mode as otherwise.
  - A host without Core mode answers `404` once the owner credential is checked.
- **Inspection without a host.** While no host holds the data directory's lock, `lisa core status` and `devices`
  take the lock themselves.
  - They open the database read-only with `query_only` set (`LisaStorage.openForReading`), and read it through a
    keyless ledger that cannot sign (`CoreLedgerInspection`).
  - SQLite reads the committed changes in the write-ahead log. Nothing is migrated, no writer incarnation starts and
    no roster is published; the database and its log stay byte for byte as they were.
  - A database of another schema version is refused; only opening it for writing migrates it.
  - A missing database, or one without a ledger, is refused, and nothing is created.
- **The running host.** While `lisa serve` holds the lock, the command asks it over the owner listener, after
  checking the owner endpoint file:
  - the file names the process that holds the lock;
  - it names the data directory's identity on its volume, its device and inode, following symbolic links;
  - its dataset is the one the data directory holds, read read-only without the lock;
  - every answer carries the listener generation that the file names (`Lisa-Listener-Generation`, random for each
    start of the server) and names that dataset.

  A revocation is sent only after a status request has passed these checks. A mismatch exits 4 without using the
  answer.
- **The owner endpoint file.** `lisa serve` writes the listener generation beside the port and the credential. In
  Core mode it also writes the dataset and the directory identity.
  - A file without these fields, as earlier versions wrote it, still reads.
  - Reading the file changes nothing. Only the writer, which holds the lock, removes the staging directories that
    an interrupted write left.

### First-bootstrap enrollment at Core (M3d1)

`LedgerEnrollment.swift` admits a device that holds the owner's single-use invitation (plan §4.2, §4.4). The next
sections give its routes (M3d2) and the owner's administration (M3d3); introductions follow their own rules
("Introductions at Core (M3d5a)"). X.509 policy and the `ca` mode (P-08) are not here: Core binds the key and the exact
certificate digest of the TLS client certificate that the candidate's connection presented. R2-DEC-19 records why each
rule below was chosen.

- **Invitations.** The owner creates one per device.
  - It names Core's origin, its first published TLS pin (mode `pin`), Core's current signing key and the dataset. It
    also names an intended name of 1–64 bytes and a class.
  - It expires after ten minutes. Its token has 32 random bytes; Core stores only the token's domain-separated hash,
    and only while the invitation is open.
  - It is refused while admission is closed, and while ten invitations are open.
  - The owner's list shows each invitation's state as of now: `open`, `expired`, `committed`, `purged`, `cancelled`
    or `invalidated`. It never shows a token or a hash.
  - Cancelling an open invitation drops its token hash and its bootstrap challenges. An invitation in any other state
    stays as it is: a consumed one enrolled its device, which only a revocation removes.
- **Challenges.** Core signs a token-free `bootstrap_challenge` for an attempt and a purpose.
  - A `bootstrap` challenge needs an open invitation and open admission. It lives until the invitation expires,
    because the candidate sends its one request again, byte for byte, within that window.
  - A `query` challenge lives two minutes.
  - At most four unused, live challenges per attempt and purpose (`throttled`). An unknown attempt is `forbidden`.
  - An introduction's attempt is its pairing session. Core issues only `query` challenges for it, and only once it
    holds a request for the introduction.
- **A request is checked in this order.**
  1. It must decode as canonical control JSON and verify with the signing key its body names; otherwise nothing is
     recorded. A request whose proof is an introduction is admitted by the rules of "Introductions at Core (M3d5a)".
  2. The invitation must exist (`forbidden`). For a consumed invitation, the identical request receives the stored
     result; see the next rule. Different bytes are a `conflict`. A cancelled or invalidated invitation is
     `forbidden`, an expired one `expired`. None of these counts as a failure.
  3. The proof. Each failed check counts against the invitation:
     - the token, compared in constant time (`unauthenticated`);
     - a bootstrap challenge issued for this invitation (`binding_mismatch`), unused or used by this very request
       (`replayed`), and live (`expired`);
     - the dataset (`dataset_mismatch`), the invitation's Core key, the mode, the pin and no CA digest, the intended
       name and class (`binding_mismatch`);
     - the connection's client certificate: its key is the request's transport key and its SHA-256 is the request's
       `certificate_sha256` (`binding_mismatch`); it has not expired (`expired`), and it is valid for at most 181
       days from now (`invalid_value`).

     A failure binds its challenge to the failed request, so that no other request can use it. It adds one failure,
     records the security event `enrollment_attempt_failed` with only the request digest, and commits. The fifth
     failure invalidates the invitation and drops its token hash and bootstrap challenges.
  4. Admission must be open, a device slot free (fewer than ten active members; otherwise `forbidden`, and the owner
     revokes a device first) and every identity unused (`identity_conflict`):
     - the installation and the credential verifier are not registered;
     - no key of the request is one of Core's signing keys or its export key, a signing or export key of a member of
       the roster, active or revoked, or the key of a client certificate that the roster binds.

     These refusals are not failures. The invitation stays open, and the same bytes succeed once the owner has
     resolved the cause.
  5. One transaction then admits the device:
     - it draws a random device ID and stores the credential verifier;
     - it publishes a signed roster with the new member: active, its signing key valid from Core's current position,
       its client certificate's key digest and end of validity, its export key and no capabilities;
     - it signs an `enrollment_result` naming the request digest, attempt, dataset, epoch, installation, device, key
       IDs, certificate digest, the new roster's version and digest, and no capabilities;
     - it marks the invitation consumed with the request digest, the candidate's signing key, the installation, the
       device, the request's incarnation (kept as evidence only) and the result. Its bootstrap challenges go.
- **Identical retry and the purge.**
  - The identical request receives the stored result. It does so after the invitation's expiry, after Core rotates its
    key, after a restart, and over a connection with another client certificate. The result is public and changes
    nothing.
  - Seven days after consumption Core purges the result. The record of the enrollment stays: its state, the request
    digest, installation, device and times. From then on the identical request is answered
    `enrollment_response_purged` (HTTP 410), a terminal answer.
- **Time.** `CoreLedger.expireEnrollments(nowMilliseconds:)` records what time has decided:
  - open invitations past their expiry become `expired`, without token hash or bootstrap challenges;
  - results are purged seven days after consumption;
  - a query challenge is forgotten one lifetime after it expires, so a late query learns `expired` rather than meeting
    an unknown nonce.

  Every enrollment operation runs it in a transaction of its own first, so that a refusal afterwards cannot undo it.
  Once recorded, an expiry stands even if the clock later reads earlier. A host in Core mode also runs it in every
  runtime cycle (M3d3), so that retention holds while no request arrives.
- **Status and cancellation.** A candidate signs an `enrollment_query` of kind `status` or `cancel`.
  - It must carry a live, unused query challenge issued for its attempt. An unknown nonce, or one issued for another
    attempt or purpose, is `binding_mismatch`; a used one `replayed`; an expired one `expired`. Using the challenge
    spends it, whatever the answer.
  - Before consumption Core holds no key of the candidate to verify. Status reports the invitation's state, and
    `cancel` cancels an open invitation; that only ever removes access.
  - After consumption the query must name the consumed request's digest (`binding_mismatch`) and verify with that
    request's signing key. A `cancel` then changes nothing: only a revocation removes the device.
  - The answer, `enrollment_status`, carries the state and a deadline: the invitation's expiry while it is open, the
    purge time while the result is held.
- **Concurrency.** Each operation is one write transaction of the ledger.
  - Of different requests for one invitation sent at once, exactly one is admitted and the others are a `conflict`.
  - Identical requests sent at once all receive the one result.
  - A cancellation racing the consumption leaves either an enrolled device with a committed invitation, or a
    cancelled invitation and no device.

### Enrollment routes (M3d2)

`EnrollmentRequests.swift` serves the enrollment of the previous section on Core's TLS listener for devices (plan
§4.2, §4.4, §5.1). A candidate is not a member yet, so these routes are answered without member authentication, and
each request carries its own proof. R2-DEC-20 records why each rule below was chosen.

| Route | Method | Body | Answer |
|---|---|---|---|
| `/v2/challenges` | POST | 1 KiB: `challenge_request` | `challenge_answer`: the signed `bootstrap_challenge` |
| `/v2/enrollment` | POST | 64 KiB: the signed `enrollment_request` | `enrollment_answer`: the signed `enrollment_result` (200), or the signed `enrollment_pending` of an introduction that waits for the owner (202) |
| `/v2/enrollment/status` | POST | 4 KiB: a signed `enrollment_query` of kind `status` | `enrollment_status` |
| `/v2/enrollment/cancel` | POST | 4 KiB: a signed `enrollment_query` of kind `cancel` | `enrollment_status` |

- **Order of checks.** Route, method (`invalid_value`), the body's bound (`limit_exceeded`), no query parameters
  (`unknown_field`); for an enrollment, the connection's certificate; then the route's document and the ledger's
  checks. A credential is neither needed nor read.
- **The certificate.** `POST /v2/enrollment` binds the client certificate that its connection presented.
  - Without one the answer is `unauthenticated` (401), and nothing is recorded.
  - The certificate's start may be up to `certificateClockSkewSeconds` (default 300) ahead of Core's clock. A later
    start is `not_yet_valid` at `enrollment_request.certificate`. An end that does not fit in milliseconds is
    `invalid_value`. Neither counts as a failure.
  - The ledger receives the certificate's key, the SHA-256 of its DER and the end of its validity. It counts an
    expired certificate, or one valid for longer than 181 days, as a failure.
  - The network server reports the DER as the TLS library holds it: the signed part as received, the rest encoded as
    DER. A certificate sent as DER is therefore unchanged. One encoded otherwise has another digest and is refused as
    `binding_mismatch`.
- **Queries.** A query of the other kind than its route is `invalid_value` at `enrollment_query.query`, and its
  challenge is not spent.
- **Listeners.** Only the TLS listener for devices serves them. On the owner listener they are refused like member
  routes: `426`, `unsupported_feature`, and nothing of the request reflected.
- **Refusals.** As for members. The ledger's refusals of the previous section keep their codes; closed admission is
  `temporarily_unavailable` (503, `Retry-After: 5`). Core logs each refusal by route and code.

### Owner enrollment administration (M3d3)

The owner creates, lists and cancels invitations, and reviews installations never seen since they enrolled, with
`lisa core` (`docs/OPERATIONS.md`) over `/admin/core` (`docs/API.md`), as for the administration of M3c5b. R2-DEC-21
records why each rule below was chosen.

- **Creation.** `POST /admin/core/invitations` creates an invitation of the M3d1 rules for one device.
  - Its answer is the only place the owner text appears. Core stores only the token's hash, and neither the API,
    the host nor `lisa core` logs the text; `lisa core invite` prints it once, to standard output.
  - The name is 1–64 bytes of UTF-8 without control characters or line breaks (Unicode categories Cc, Zl and Zp), so
    every listing shows it on one line. `lisa core invite` checks it before it opens anything, and Core checks it
    again.
  - A request body over 1,024 bytes is refused before it is decoded.
- **Listing.** `GET /admin/core/invitations` reads each invitation's state as of the request and writes nothing, so an
  invitation past its expiry reads `expired` before a cycle records it. While no host runs, `lisa core invitations`
  reads through `CoreLedgerInspection`, as `status` and `devices` do.
- **Cancellation.** The ledger's write transaction decides whether a request closed the invitation
  (`CoreLedger.invitationCancellation(_:nowMilliseconds:)`). Of cancellations that run at once, exactly one answers
  that it cancelled. An invitation that is not open is left as it is.
- **First sightings.** Core records when an installation first authenticates on its listener for devices
  (`ledger_member_credentials.first_seen_ms`, schema 9).
  - The first successful authentication writes it once, in a short transaction after the read that authenticated.
    The write applies only while the time is still unset, so first requests that run at once record one time. Every
    later authentication only reads, and a refused one records nothing. A request that authenticates and is then
    refused for its content still records the sighting.
  - Schema 9 fills it in from each installation's earliest checkpoint report, since reporting needed authentication.
  - The status counts the active installations without a first sighting (`neverSeenDevices`); a revoked one is not
    counted. The devices list gives `enrolledAt`, when Core registered the credential, and `firstSeenAt`.
- **Deadlines.** Each runtime cycle of a host in Core mode runs `expireEnrollments` in its own transaction. An expired
  invitation loses its token hash and challenges, and a result is purged seven days after its use, while no request
  arrives. A failure is logged by its kind and reported as the cycle's problem, and the next cycle tries again.

### Device enrollment client (M3d4)

`DeviceEnrollment` (`LisaCoreLink`) is the device's side of first-bootstrap enrollment (plan §4.2, §4.4, §10
S-04/05). It is portable: the platform supplies the keys, the protected store and the transports. R2-DEC-22 records
why each rule below was chosen.

- **Ports.**
  - `CandidateIdentity` is the new identity the platform prepared: distinct signing, transport and export keys, the
    transport certificate's DER, and `KeyReferences`, the platform's names for the keys. The certificate must carry
    the transport key's exact SubjectPublicKeyInfo and is at most 16 KiB. Parsing it waits for P-08.
  - `EnrollmentVault` is the protected store: one attempt record and one membership record, each stored whole in one
    atomic step. On Apple platforms they are device-only Keychain items (M5).
  - `CoreTransportFactory` builds transports to a `CoreEndpoint`, an origin and its pins. Each presents the identity's
    client certificate and accepts, on every connection, only a server key that the endpoint pins. Anything else
    fails before a request byte is sent.
- **Before any byte.** The owner text (`PairInvitation`) must be unexpired by the device's clock, for the identity's
  device class and in `pin` mode. An owner CA (`ca` mode) is refused until P-08. These failures throw
  `refusedBeforeSending`, and nothing is stored or sent.
- **The challenge.** The device asks for a bootstrap challenge without the token. The challenge must be signed by the
  Core key that the owner text names and bound to the invitation's enrollment ID and dataset. Otherwise
  `invalidChallenge` is thrown, and no request is prepared.
- **One exact request.** The device draws a new installation, incarnation and 256-bit credential, signs the request
  once and stores the attempt as `prepared`. Before the first send it stores the attempt as `submitted`, possibly sent.
  From then on only the identical bytes are sent.
- **Answers to the request.**
  - A transport failure waits (`unreachable`); `resume` sends the identical request again.
  - `not_yet_valid` waits for Core's clock (`certificateNotYetValid`); Core does not count it.
  - `conflict` closes the attempt as `usedByAnotherRequest`, and `enrollment_response_purged` as `purged`.
  - After `forbidden` or `expired`, a status query decides. A cancelled, expired, invalidated or purged invitation
    closes the attempt alike. While the invitation stays open, `expired` (an expired certificate or challenge) closes
    it as `refused(expired)`, because the same bytes can never succeed. `forbidden`, such as a full roster, waits for
    the owner (`refusedWhileOpen`), and the same request is sent again later. A committed invitation waits, and the
    same request recovers its result.
  - Any other refusal with `retry` `later`, such as closed admission, waits (`coreBusy`) with Core's `Retry-After`.
    The rest close the attempt as `refused` with the code. A new attempt may start from the owner text while the
    invitation lasts.
  - An answer whose status does not match its document is unusable (`outcomeUnknown`). So are a `pending` answer and
    the states `waiting_for_owner_approval` and `rejected`, which only an introduction has: the attempt waits, and a
    cancellation keeps waiting for Core's answer.
- **The result.** It must decode within 64 KiB and bind the stored request and the dataset. One signed by the saved
  issuer is verified and staged (`committed`) at once. One signed by a later Core key, after a rotation, is verified
  against the trust that the next step establishes.
- **First trust and pairing.** With its new credential the device fetches trust since the owner text's key and
  establishes it from that key. The result must agree with that trust:
  - it is signed by one of Core's verified keys, in an epoch the trust recognizes;
  - the roster is no older than the result's, and it is the same roster when the versions match;
  - an active member holds exactly the request's identity;
  - Core's descriptor still has the owner text's origin and pin.

  The membership record is then stored, and only after it the attempt is removed. The device's first authenticated
  request is its first sighting at Core. When trust does not confirm the result, nothing is installed: the staged
  result is dropped, and the identical request recovers Core's stored result. A revoked installation closes the
  attempt as `revoked`.
- **Recovery window.** A `prepared` attempt was never sent, so it closes as `expired` at the invitation's expiry. A
  `submitted` or `cancelling` attempt may be sent again until a day after the invitation's expiry, and then closes as
  `unresolved`. If Core had admitted it, the device shows as never seen, and the owner revokes it (R2-DEC-21).
- **Status and cancellation.** Each query is signed by the identity's signing key over a fresh query challenge bound to
  the attempt. When the saved issuer signed the challenge, its signature must verify; after a rotation of Core's key
  the pinned connection authenticates it.
  - Core answers `binding_mismatch` when another request used the invitation, and also when it no longer knows the
    query's challenge. A query delivered more than two challenge lifetimes after its challenge meets the second case,
    for example after the device was suspended in between. So a `binding_mismatch` counts only when a second query over
    a fresh challenge repeats it.
  - Cancelling a `prepared` attempt sends nothing. A `submitted` one is stored as `cancelling` first, and from then on
    only the cancellation is sent, until Core answers. Core's state closes the attempt: `cancelled`, `expired`,
    `invalidated`, `purged`, or `committedBeforeCancellation` when Core had admitted the request first. A staged
    result closes as `committedBeforeCancellation` without a query. The device never uses such a membership; the owner
    revokes the installation.
- **Records.** The attempt and the membership are canonical JSON records, bounded so that every record made reads
  back. A closed attempt keeps no request, credential or result. Descriptions and reflection name no secret.
- **Turns.** Calls on one `DeviceEnrollment` take turns; a call while another runs is refused as `busy`. A new
  instance over the same store continues where the last one stopped.
- **Not yet.** The Apple adapters arrive in M5: Keychain items, and URLSession with the client identity and the pin
  evaluation. The candidate's and the presenter's clients for introductions arrive in M3d5c, and an owner CA with
  P-08.

### Introductions at Core (M3d5a)

`LedgerIntroductions.swift` admits a candidate that an existing member introduced through Dynamic Picture pairing
(plan §4.3, §4.4, §5.1). Core consumes the introduction at once when the owner delegated introduction to its
presenter, and otherwise keeps the exact request waiting for the owner's separate decision. The next section gives
their routes, the owner's commands and the presenter's withdrawal route (M3d5b); the clients arrive in M3d5c. As for
first bootstrap, Core binds the key and the exact certificate digest of the candidate's TLS client certificate, and
parses no X.509 (P-08). R2-DEC-23 records why each rule below was chosen, R2-DEC-24 the name rule of check 3.

- **Attempts.** An attempt is named by its presenter and its pairing session (`ledger_introductions`, schema 10); the
  request's `attempt` is the session. A row appears at the first submission of an authentic introduction, or at its
  presenter's withdrawal, and is never deleted. While the attempt waits for the owner it keeps the exact request
  (public keys, the transcript, signatures and the credential verifier, and no bearer secret), Core's signed
  `enrollment_pending` and the end of the submitting connection's certificate. Every other state drops them.
- **The proof** carries the presenter's signed introduction, the pairing transcript and both parties' confirmations.
  The transcript travels in the request, since Core takes part in no pairing.
- **A request is checked in this order.**
  1. As for first bootstrap, it must decode and verify with the signing key its body names.
  2. A request whose digest is the one the attempt holds recovers the attempt: the pending answer while it waits, the
     result until its purge (then `enrollment_response_purged`), or the refusal that closed it. This holds after the
     deadline, after a rotation of Core's key, after a restart and over a connection with another client certificate.
  3. The introduction must be authentic against Core's current trust: the dataset and epoch (`dataset_mismatch`,
     `epoch_mismatch`); both roles confirmed this exact transcript; the introduction names the transcript's session,
     digest and candidate (`binding_mismatch`); the presenter is an active member (`not_a_member`, `revoked`) that
     signed with its current key, the transcript's presenter key (`unknown_key`); now is before `expires_ms`
     (`expired`); the signature verifies (`invalid_signature`). Its `confirmed_ms` may be at most five minutes ahead
     of Core's clock (`invalid_value`). The candidate's name keeps to one line, as an invitation's name must: no
     control character and no line or paragraph separator (Unicode categories Cc, Zl and Zp; `invalid_value` at
     `introduction.candidate_name`). A request that fails this creates nothing and counts nowhere; Core records only
     the security event `introduction_refused` with the request's digest.
  4. An attempt that holds a request refuses different bytes as a `conflict`. A rejected, cancelled or invalidated
     attempt is `forbidden`, an expired one `expired`. A new attempt counts against its presenter: at most eight
     attempts created within ten minutes, an introduction's longest lifetime (`throttled`). None of these counts as a
     failure.
  5. The bindings, each counted against the attempt:
     - the presenter's transport key in the transcript is one of its bound TLS leaves, unexpired;
     - the request's attempt is the pairing session; its dataset is Core's (`dataset_mismatch`);
     - its issuer is the transcript's Core key and in Core's key history;
     - the transcript names Core's origin, and both the transcript and the request use `pin` mode without a CA digest;
       the request's pin is among the transcript's and Core's pins;
     - the request names the transcript's candidate: its name, class and the three keys;
     - the connection's client certificate, as for first bootstrap (`binding_mismatch`, `expired`, `invalid_value`).

     The first failure creates the attempt, open, with the introduction's name and class. Each adds one failure,
     keeps the earliest deadline of the attempt's introductions, records `introduction_attempt_failed` with the
     presenter and the request's digest, and commits. The fifth invalidates the attempt.
  6. Admission must be open; closed admission is not a failure.
  7. When the introduction names the dataset's current policy version (`delegation_policy`) and its presenter holds the
     capability `introduce`, one transaction consumes it as for first bootstrap: a full roster (`forbidden`) and
     identities in use (`identity_conflict`) refuse without counting; otherwise the device is admitted without
     capabilities, the attempt is recorded consumed and delegated, and the answer is the result.
  8. Otherwise the identities must be unused (`identity_conflict`, not counted). Core signs an `enrollment_pending`
     with the request's digest, the attempt, dataset, epoch, pending version 1, the deadline and the time, records the
     attempt as waiting with the exact request, and answers `pending`. It grants nothing.
- **The deadline** is the earliest expiry of the attempt's introductions: at most ten minutes after a confirmation that
  is at most five minutes ahead of Core's clock.
- **The owner's decision** names the presenter, the session, the pending version and the request's digest.
  - Core holds no such attempt: an invalid request. An attempt that no longer waits, or holds another version or
    request: `conflict`.
  - Approval runs every check again against Core's state now, in the transaction that consumes: authenticity, with
    the epoch and the presenter's eligibility and current key; every binding, with Core's pins and origin; the
    certificate; and the identities. A check that fails closes the attempt as `invalidated`, records
    `introduction_approval_refused`, and commits before the refusal. A full roster or closed admission refuses the
    approval and leaves the attempt waiting. The delegation the introduction claimed does not matter to an approval.
  - Approval consumes the attempt as for first bootstrap, not delegated. Rejection closes it as `rejected`.
- **Delegation.** Owner administration grants or withdraws `introduce` for an active member
  (`setIntroductionDelegation`). Each change advances the dataset's policy version and publishes a roster, so that an
  introduction signed under an earlier policy waits for the owner. A request that changes nothing publishes nothing.
  An unknown installation is refused, and so is a grant to a revoked one; a revocation drops every capability.
- **Revocation** of the presenter invalidates its open and waiting attempts in the same transaction.
- **The presenter's withdrawal** (`withdrawIntroduction`), by an active member for its own introduction:
  - an open or waiting attempt becomes `cancelled`; a consumed one stays committed, and only a revocation removes its
    device;
  - when Core holds no attempt yet, it records one as `cancelled`, counted against the presenter like a new attempt,
    so that the introduction is refused if it arrives later.
- **The candidate's queries.**
  - Core issues query challenges for a session only once it holds a request for it, and never bootstrap ones.
  - A query spends its challenge as for first bootstrap. It must name the digest of a request Core holds for the
    session (`binding_mismatch`), which also tells apart two presenters' attempts with one session, and verify with
    that request's signing key.
  - `cancel` cancels an attempt that waits for the owner. A consumed attempt stays committed.
  - The status reads `waiting_for_owner_approval` with the deadline, `committed` with the purge time, or `rejected`,
    `cancelled`, `expired`, `invalidated` or `purged`.
  - Before Core holds its request, the candidate cannot cancel; the presenter's withdrawal covers that time.
- **Time.** `expireEnrollments` also expires open and waiting attempts past their deadline, dropping the request,
  the pending answer and the certificate's end, and purges results seven days after consumption. The owner's list
  reads an attempt past its deadline as `expired` before that is recorded.
- **Concurrency.** Each operation is one write transaction of the ledger. Of different valid requests for one
  introduction, exactly one is recorded; identical requests all receive the one answer. An approval racing a
  revocation, a cancellation or a rejection, and a delegated request racing a withdrawal or a revocation, leave one
  consistent outcome.
- **Restores.** Holding a restored backup closes the attempts that are open or wait for the owner as `invalidated`,
  and drops their requests and pending answers (M3e2a; see "Restores held for review"). An approval already refuses
  an introduction from an earlier epoch. The clients are M3d5c's (see "Introduction clients").

### Introduction routes and administration (M3d5b)

Core serves the introductions of the previous section on its routes for devices, and to the owner on the owner
listener (plan §4.3, §4.4, §5.1). R2-DEC-24 records why each rule below was chosen.

- **Admission's status.** `POST /v2/enrollment` answers a result with 200 and the pending answer of an introduction
  that waits for the owner with 202, so the status tells them apart before the body is read. The identical request
  answers 202 with the same bytes until the owner decides, then 200 with the result, or the refusal.
- **The presenter's withdrawal**, `POST /v2/introductions/withdraw`, is a member route: Core authenticates the member
  with both proofs before it reads anything else.
  - Then, in order: the method (`invalid_value`), a body of at most 1 KiB (`limit_exceeded`), no query parameters
    (`unknown_field`), and one canonical `introduction_withdrawal` naming the pairing session.
  - Core names the attempt by the authenticated member and the session, so a member withdraws only its own
    introduction; another member's withdrawal of the same session records its own cancelled attempt.
  - The answer is the attempt's `enrollment_status` afterwards: `cancelled` for an attempt that was open, waiting or
    unknown; `committed` until the result's purge for a consumed one, whose device stays enrolled; otherwise the state
    it had. Withdrawing again changes nothing.
  - An unknown session counts against the presenter like a new introduction (`throttled`, 429). A revoked member is
    refused at authentication (`revoked`).
- **The owner's listing** (`GET /admin/core/introductions`) gives each attempt, newest first, with its presenter's
  name in the roster and its state read as of the request. While an attempt waits, it adds what the owner reviews: the
  pending version, the transcript's comparison code, the installation ID and signing key ID the device would enroll
  with, the confirmation time and the delegation policy the introduction names. It never carries the request, a
  credential verifier or a signature.
- **A decision binds the reviewed request.** `…/{presenter}/{session}/approve` or `…/reject` takes the pending version
  and the request's digest. The command line lists the introductions first, checks that the attempt waits with the
  digest the owner named, and sends the listed pending version with that digest; Core checks both again in the
  decision's transaction.
  - An attempt Core does not hold is `404`. A refusal is `409` and says why: a stale version or digest, a full roster
    or closed admission leaves the attempt waiting; a check that fails again closes it as `invalidated`; and an
    attempt that no longer waits is named with its state.
  - Each decision carried out is logged as "the owner approved an introduction" or "the owner rejected an
    introduction", with no name, ID or digest.
- **Delegation** (`POST /admin/core/devices/{installation}/delegation`, `{"introduce": true | false}`) answers whether
  the installation holds `introduce` afterwards, whether this request changed it, and the roster version. A grant to
  a revoked installation is `409`; withdrawing from one changes nothing, since a revocation drops every capability.
  Each change is logged without the installation.
- **The waiting count.** `GET /admin/core/status` counts the attempts that wait for the owner as of the request,
  and `lisa core status` names it when it is above zero. While no host runs, `lisa core status` and
  `lisa core introductions` read it through the read-only inspection, which writes nothing, so an attempt past its
  deadline reads as expired before a sweep records it.
- **Not yet.** Device names that the legacy converter carries into the roster must keep to one line as well (M3f).
  The candidate and presenter clients, and these routes over TLS end to end, followed in M3d5c.

### Introduction clients (M3d5c)

The devices' sides of an introduction (plan §4.3, §4.4) are in `LisaCoreLink`, beside the enrollment client of M3d4.
The pairing channel that carries the transcript, the confirmations and the introduction between the two devices is the
platform's. R2-DEC-25 records why each rule below was chosen.

- **The presenter.** `IntroductionPresenter` signs for an enrolled member with its current signing key. It refuses
  before signing unless, in order:
  - its verified trust is fresh (`stale_trust`), for its dataset (`dataset_mismatch`) and the transcript's epoch
    (`epoch_mismatch`);
  - the trust holds it as an active member (`not_a_member`, `revoked`) whose current key is the signer and the
    transcript's presenter key (`unknown_key`), and whose export key and a TLS leaf not yet expired are the
    presenter's keys in the transcript (`binding_mismatch`);
  - the transcript names Core exactly as the trust does: Core's current signing key, its origin and its pins, in
    `pin` mode (`binding_mismatch`);
  - the pairing session is still live (`expired`), and the introduction's lifetime is above zero and at most ten
    minutes (`invalid_value`);
  - the candidate's confirmation is the other role's and proves possession of the candidate's export key against the
    presenter's challenge key;
  - the candidate's name keeps to one line, as Core requires (`invalid_value`).

  The introduction names the trust's delegation policy only when the trust lists the presenter with `introduce`, so
  that Core may admit the candidate at once while that policy is current. Otherwise the owner decides at Core.
- **The candidate's parts.** `ConfirmedIntroduction` holds the transcript, both confirmations and the introduction.
  Each confirmation must be its role's and verify against the transcript. The introduction must name the transcript's
  session, dataset, presenter epoch, digest and candidate, and verify with the presenter's signing key in the
  transcript. Whether the presenter may introduce a device is Core's decision.
- **Before any byte.** `DeviceEnrollment.enroll(_:identity:)` refuses with `refusedBeforeSending`, storing and sending
  nothing, unless the introduction is unexpired by the device's clock, the identity is the transcript's candidate (its
  three keys and its class), the name keeps to one line, and the transcript names Core in `pin` mode. An owner CA waits
  for P-08.
- **One exact request, without a challenge.** The introduction is the proof. The request's issuer is the transcript's
  Core key, and its pin is the transcript's first pin, the only key the device's connection accepts. The attempt is
  named by the pairing session, records its kind, and is stored as `prepared`, then as `submitted` before the first
  send. From then on only the identical bytes are sent, as for an invitation.
- **Core's answers.**
  - A result (200) pairs as for an invitation, with first trust fetched since the transcript's Core key and
    established from it.
  - The pending answer (202) must answer exactly the stored request, for the attempt's dataset and the introduction's
    epoch, with a deadline no later than the introduction's expiry. When the saved issuer signed it, its signature must
    verify; after a rotation of Core's key the pinned connection authenticates it. The attempt then waits for the
    owner (`ownerApproval`, with the deadline). Nothing is stored, and the identical request recovers the owner's
    decision. Any other pending answer is unusable (`outcomeUnknown`).
  - A result under a status other than 200, or a pending answer under a status other than 202, is unusable. A
    first-bootstrap attempt never takes a pending answer.
  - After `forbidden` or `expired`, a status query decides as for an invitation, and `rejected` closes the attempt as
    `rejected`.
  - Core answers a status only for an introduction whose request it holds. When it holds none:
    - an `expired` refusal (an expired introduction or certificate) closes the attempt: `expired` once the device's
      clock passes the introduction's expiry, `refused(expired)` before;
    - a `forbidden` refusal waits (`refusedWhileOpen`) until the introduction's expiry plus the allowed clock skew of
      five minutes, then closes the attempt as `expired`. Core gives that refusal for a full roster under delegation,
      which the owner can fix, and for an introduction withdrawn or invalidated before this request arrived.
- **Cancellation.** Core cancels an introduction that waits for the owner, and `rejected` closes the attempt as
  `rejected`. While Core holds no request for the introduction, one sent earlier may still arrive, so the
  cancellation stays pending until the introduction's expiry plus the skew, and then the attempt closes as
  `cancelled`.
- **The presenter's withdrawal.** `HTTPCoreLink.withdrawIntroduction(_:)` sends the `introduction_withdrawal` of a
  session over the member link and returns Core's `enrollment_status` of the presenter's attempt (M3d5b).
- **Records.** An introduction's attempt records `"kind": "introduction"`, and a first-bootstrap attempt omits the
  field. The attempt's ID must be the pairing session and its expiry the introduction's, as its stored request
  proves. A closed attempt may be `rejected`. The pending answer is not stored.
- **Not yet.** The Apple adapters and the pairing channel (M5); an owner CA (P-08).

### Core backups (M3e1)

A Core backup (plan §6) is one consistent copy of Core's database and a manifest beside it that Core signs.
`CoreBackup` in `LisaCoreLedger` writes and verifies it; `lisa core backup` and `lisa core verify-backup` run it
(`docs/OPERATIONS.md`, "Backups and restore"). R2-DEC-26 records why each rule below was chosen.

- **The cut.** A backup is taken while the data directory's lock is held, so that no writer runs, and reads the
  database through a connection that cannot write. SQLite's online backup copies it into an owner-only file, which
  is then set to rollback-journal mode and must pass SQLite's integrity check. The signing key must be Core's current
  key, both before anything is written and in the copy.
- **The manifest** is the signed message `core_backup_manifest` (purpose `lisa-core-backup-manifest-v1`), format
  `lisa-core-backup-1` (`lisa-core-backup-2` once the ledger keeps an evidence journal, M3e4a below), with these
  fields:
  - the cut: `dataset`, `epoch`, `head_confirmation`, `position`, `epoch_start`, `compacted_through`,
    `roster_version`, `roster_digest`, and `keys`, Core's signing-key history oldest first (`key`, `from` and, for
    every key but the last, `until`);
  - `configuration`: the `origin`, `tls_pins` and `export_key` that rosters publish;
  - `schema_version`, `created_ms` and `application_version`;
  - `file`: the database's `name` beside the manifest, its size in `bytes` and its SHA-256 `digest`;
  - `tables`: for every table, its `name`, its `rows` and the `digest` below, in bytewise order of the names;
  - `decisions` and `rosters`: the `count` and `digest` of the two lineages below;
  - `key_id`, the signer, which must be the last key of the history.

  The manifest refuses an inconsistent cut: a position, version or count out of range; a key history that is empty,
  holds more than 16 keys, repeats a key, overlaps, or does not end with an open key (keys that touch, one ending
  where the next starts, are in order); an empty or overlong origin or application version, other than 1–4 distinct
  32-byte pins; a file name that is not one plain segment ending in `.sqlite`; tables that are not plain names
  (lower-case ASCII letters, digits and `_`, 1–64 bytes) sorted without repeats, or more than 256 of them. A format
  other than `lisa-core-backup-1` and `lisa-core-backup-2` is refused by name (`unsupported_schema`).
- **Values.** Each value is one type byte and its bytes: `0x00` for NULL; `0x01` and an integer as 8 bytes of
  big-endian two's complement; `0x02` and a real's IEEE 754 bit pattern as 8 big-endian bytes; `0x03` and a text's
  UTF-8 length as 8 big-endian bytes, then its bytes; `0x04` and a blob's length as 8 big-endian bytes, then its
  bytes.
- **Table digests.** A table's digest is the SHA-256 of its purpose label `lisa-core-backup-table-v1` and a zero
  byte, then the values of its name, of its number of columns and of each column's name, then the values of every
  row, column by column. Rows are read in primary-key order, by the key's own column order, and then in rowid order
  where the table has rowids, so the order is total. SQLite's own tables and every view are left out. A table or
  column whose name is not plain, or more than 256 tables, make the backup unusable.
- **Lineages.** A lineage's digest is the SHA-256 of its purpose label and a zero byte, then the values of its rows:
  - decisions (`lisa-core-backup-decisions-v1`): each decided operation's `operation_id`, `digest`, `epoch`,
    `position`, `outcome` and `receipt`, ordered by position and then operation ID;
  - rosters (`lisa-core-backup-rosters-v1`): each roster version's `version`, `epoch`, `position` and `digest`, in
    version order.

  Nothing a later change can touch is included, so a later backup of the same history, read through an earlier cut
  (decisions through its position, rosters through its roster version, both bounds included), has the earlier
  backup's lineages. The restore steps after M3e1 compare them.
- **Verification**, in order, refusing at the first difference:
  - the manifest: a regular file of at most 1 MiB, in canonical form, whose name is the database's name followed by
    `.manifest.json`;
  - the database beside it: a regular file, never followed through a link, of the stated size and SHA-256 digest,
    that passes SQLite's integrity check, of a schema from 10 to the newest this build knows;
  - the cut read from the file, compared field by field with the manifest, which names the first field that differs;
  - the signature, by the last key of the history, which the manifest must name as its signer;
  - the anchor, a key the owner holds apart from the backup: it must be one of the backup's signing keys;
  - the backup's own trust, established from the anchor by `TrustEvaluator` as a device establishes it, with the
    backup's roster at the stated version, its continuity statements from the one that the anchor signed as the old
    key (at most 8), and its recovery head at the stated confirmation when that is above 0. The established roster
    must be the stated version and digest, in the stated epoch, signed by the manifest's signer.
- **Not yet.** Restoring a Core backup is M3e2's (below). The fence of a running copy, the off-volume evidence journal
  and the rest of recovery follow (M3e3–M3e6).
- **Since then.** M3e4a added format `lisa-core-backup-2`, whose manifest names the evidence journal's prefix that the
  backup relates to ("Core's evidence journal (M3e4a)", below).

### Restores held for review (M3e2a)

A Core database that a restore installs from a verified backup comes back held for review (plan §6).
`CoreLedger.holdRestored` in `LisaCoreLedger` holds it, and `lisa core restore` installs a backup offline and holds it
(M3e2b, below). R2-DEC-27 records why each rule below was chosen.

- **Records.** Schema 11 adds two tables and a column:
  - `ledger_restores`, one row per restore. It holds:
    - the restore's 16-byte identifier;
    - the digest of the manifest it verified: SHA-256 over the manifest's canonical body, with the purpose label
      `lisa-core-backup-manifest-digest-v1`;
    - the backup's cut: its epoch, confirmed recovery head, position, roster version and roster digest, and when it
      was taken;
    - the key IDs of the manifest's signer and of the anchor that vouched for it;
    - the fresh recovery epoch the restore reserved, which no other restore may name;
    - when the restore held the ledger.
  - `ledger_coverage`, three rows per restore, one for each scope of plan §6: `identity` (identity and revocation),
    `content` (content and deletion) and `submission` (submission and assignment history). Each records the last
    position verified for the scope, which is the cut's head at first. Once a review releases the scope, it also
    records when and on what basis; it holds both or neither;
  - `retired_ms` on member credentials: when a restore retired the credential.
- **The hold** is one transaction. It refuses at the first difference below, and otherwise makes every change below:
  - The database must hold exactly the backup's cut: its dataset, epoch, confirmed recovery head, position, roster
    version and current roster's digest, with the manifest's signer as Core's current signing key. The refusal names
    the first part that differs.
  - The reserved epoch must be unknown to the ledger: neither an epoch of its history nor one another restore
    reserved.
  - It records the restore and holds its three scopes.
  - It closes admission and marks coverage incomplete.
  - It retires every member credential.
  - It closes, as `invalidated`, the open invitations and the introductions that are open or wait for the owner. It
    drops their token hashes, bootstrap challenges, requests and pending answers.
  - It drops every stored enrollment and introduction result, which would answer a retry with a retired credential.
  - It records the security event `backup_restored` with the manifest's digest.
  - Holding the same restore again, with the same source and reserved epoch, changes nothing and returns the hold, so
    an interrupted restore can resume. Another source or epoch under the same identifier is refused.
  - The hold needs no signing key and signs nothing.
- **Held.** Core is held while any scope of any restore is unreleased; the status shows the newest restore that
  still holds one, the one the database recorded last (since M3e3a). While Core is held:
  - Nothing takes a position or is published. Each of these refuses with `CoreLedgerError.recoveryHeld`, checked in
    its own transaction:
    - reserving a position: a revocation, a signer rotation, a new epoch, or deciding an operation that the release
      pass takes up because its dependencies were decided;
    - publishing a roster, which also refuses admitting a member and changing the descriptor or a delegation;
    - storing a recovery head;
    - compaction.

    A member's submission, Core's own writes and the removal of a preference refuse earlier, because admission is
    closed.
  - No member authenticates.
  - Every route of Core's `/v2` API answers `temporarily_unavailable` (503, `Retry-After: 5`) with the detail "Core
    is held for review after a restore", before anything of the request is read. This covers the member and the
    enrollment routes alike. These refusals are expected, so they are logged at debug level, not as warnings. A
    device's recovery routes are the only exceptions (M3e5b, "Recovery routes and the owner's reauthorization").
  - The owner's administration still answers its reads:
    - A revocation or a delegation answers 409 `conflict`, naming the hold. An invitation is refused because admission
      is closed.
    - `GET /admin/core/status` carries `recovery`, absent when nothing holds Core. Its fields are `restore`,
      `manifestDigest`, `sourceEpoch`, `sourcePosition`, `sourceRosterVersion`, `sourceCreatedAt`, `signerKeyID`,
      `anchorKeyID`, `reservedEpoch`, `restoredAt` and `heldScopes`, in scope order, and `reanchorRun` (M3e6b2),
      `true` while a re-anchor run holds Core: its `signerKeyID` is the lost key and its `anchorKeyID` the new key.
    - `lisa core status` adds a line naming the restore, when the backup was taken, its position, the held scopes
      and the reserved epoch.
- **Retired credentials.** A credential that a restore retired never authenticates again, even once every scope is
  released. It answers `unauthenticated` (401) with "a restore of Core retired this device credential". How a device
  is reauthorized is for the review and the recovery routes (M3e3, M3e5).
- **Since then.** M3e3 added the review that releases scopes and confirms the reserved epoch, in the ledger (M3e3a)
  and in the owner's commands (M3e3b), below. M3e4 added the evidence journal, which a held ledger never writes
  (M3e4a), and its reading at a restore, which the review settles before a release (M3e4b), below. M3e5 added
  devices' recovery: in the ledger (M3e5a), its routes and the owner's reauthorization (M3e5b), and the device's
  client (M3e5c). M3e6a added a device's verification of a re-anchor after a lost signing key, and M3e6b
  re-anchoring at Core: in the ledger (M3e6b1) and in the owner's commands (M3e6b2), below.
- **Not yet.** The route that serves the re-anchor proof and the device's re-anchor client (M3e6c).

### Core restores and the held host (M3e2b)

`lisa core restore` restores a verified Core backup offline and holds it for review, and a host opened on a held Core
runs in evidence-only mode (plan §6). `CoreRestore` in `LisaCoreLedger` and `LisaHost.restoreCore` implement the
restore. `docs/OPERATIONS.md` ("Backups and restore") describes the owner's commands, and R2-DEC-28 records why each
rule below was chosen.

- **Preconditions.**
  - No host runs: the restore holds the data directory's lock.
  - The backup lies outside the data directory, once symbolic links and `..` are resolved.
  - The backup is verified as M3e1 verifies it, with Core's configured signing key as the anchor. That key must also
    be the backup's signer, since the restored ledger signs with it and the hold requires the signer as Core's
    current key.
- **The target.** A new restore needs a data directory with no `lisa.sqlite` and none of its companions (`-wal`,
  `-shm`, `-journal`), or whose database holds the backup's dataset.
  - The dataset is read through a connection that cannot write, whatever the database's schema.
  - A database that cannot be read, holds no Core dataset or holds another dataset is refused. A refusal changes
    nothing, except that the read may leave an empty log and shared memory beside a database in WAL mode.
- **The record.**
  - The restore's progress is `core-restore.json` in the data directory: a JSON object of format
    `lisa-core-restore-intent-1`. It holds the restore's identifier, its reserved epoch and its stage; the backup's
    manifest path and the digest of the manifest's body; the dataset; when the restore started; and, for an
    abandonment, when it was abandoned.
  - It is written to `core-restore.json.partial`, synced, renamed over the record, and then the directory is synced.
  - The identifier and the epoch are drawn before anything changes, so every run of the restore holds the same
    identity.
- **Stages.**
  - `staging`. Nothing in the data directory's database has changed.
    - A copy that an earlier run left is moved aside, with its companions, to
      `lisa.sqlite.core-restore-<id>.interrupted-<ms>`.
    - The backup's database is copied to `lisa.sqlite.core-restore-<id>`, created exclusively and owner-only. Its
      size and SHA-256 digest are computed while it is copied. A file longer than the manifest states is refused before
      the excess is written, and a copy whose bytes are not the manifest's is refused. The copy is synced.
    - The copy is migrated to the newest schema, which keeps a copy at the backup's schema beside it, and held as
      M3e2a describes, under the recorded identity.
    - Its connection then closes, which checkpoints its log. A log or shared memory left beside it is refused.
    - The directory is synced and the stage recorded as `prepared`.
  - `prepared`. The held copy is whole.
    - The database it replaces is moved aside to `lisa.sqlite.before-core-restore-<id>`, with the same suffixes: its
      companions first, then the file.
    - The directory is synced, the copy is renamed to `lisa.sqlite`, and the directory is synced again.
    - An empty log or shared memory beside the held copy, as a reader leaves, stays under the copy's old name. A log
      or rollback journal there that is not empty is refused.
  - Then the installed database must hold the restore, with its reserved epoch and the manifest's digest. The stage is
    recorded as `installed`, the record is renamed to `core-restore-<id>.json`, and the directory is synced.
  - Every move refuses a name that exists, and nothing is deleted.
- **Stopping and resuming.**
  - A run that stops after it began to record its progress reports why, and what to do next according to the record
    it left.
  - Running again resumes from the record:
    - while staging, from the backup the record names, or from the same backup at another path, matched by the digest
      of its manifest's body;
    - from `prepared` on, without the backup.

    Another backup is refused.
  - A resumed run clears an abandonment time that an unfinished abandonment recorded.
- **Abandonment** is possible only while staging. The record gains the time it was abandoned and is renamed to
  `core-restore-<id>.abandoned.json`; the staged files are kept. From `prepared` on, the restore may have begun to
  move the database aside, so it can only be finished.
- **While a record exists**, each of these is refused, naming the restore and the next step:
  - every host;
  - Core's inspections and backups;
  - R1's `lisa restore`;
  - a Core restore of another backup.

  A record that cannot be read refuses all of them: it is not a regular file of at most 64 KiB, not JSON of the
  format, or names an identifier that does not parse or another format. The owner moves it aside only once the
  database is known to be whole.
- **The held host.** A host whose Core ledger a restore holds opens in evidence-only mode, and stays in it until it
  stops:
  - Core opens without publishing a changed descriptor, and Core's follow-up consumer does not start. Follow-ups
    recorded before the cut wait for the review.
  - The host registers no source and builds no connector, and its runtime is paused. Recovery after downtime and
    every cycle report why. No cycle synchronizes, runs the host's steps, the application's cycle or maintenance, or
    saves the schedule.
  - Its v1 API answers only `GET /v1/health`, in process for the owner and for devices, and on the owner listener.
    - Every other v1 route answers 503 `unavailable`, with the version header, naming the hold.
    - On the owner listener the refusal comes after the check that the caller is on this machine and before the
      router authenticates, so a local caller learns that Core is held.
    - On the in-process device transport, the health check still needs a device credential.
    - Core's administration answers as M3e2a describes.
  - Imports and local installations are refused, naming the hold.
  - The hold is read once, when the host opens. A host stays in evidence-only mode even once a review releases the
    hold, and the next start opens normally.
- **Since then.** M3e3 added the review that releases scopes, confirms the reserved epoch and reopens admission, in
  the ledger (M3e3a) and in the owner's commands (M3e3b), below. A host must start again to leave evidence-only mode.
- **Not yet.** M3e4–M3e6: as above.

### The review that releases a restore (M3e3a)

The restored Core's review keeps an inventory of the dataset's other copies, fences each copy in its own ledger,
imports the copies' tails, and releases the restore once the chain of fences is complete (plan §6 and §8 item 5).
`LedgerReview.swift`, `CoreFence.swift` and `CoreTailImport.swift` in `LisaCoreLedger` implement it in the ledger; the
owner's commands come in M3e3b. R2-DEC-29 records why each rule below was chosen.

- **Records.** Schema 12 adds two tables and four columns:
  - `ledger_restore_copies`, one row per copy in a restore's inventory. It holds:
    - the copy's 16-byte identifier, its restore and the owner's name for it;
    - the fresh 32-byte challenge that its statement must answer, and when the copy was added;
    - its state: `open`, `attested` or `fenced`;
    - the owner's attestation and when it was made;
    - for a fenced copy: its statement's digest, its tail's head, the tail's relation to the restored history
      (`extends` or `prefix`) and when it settled.
  - `ledger_fences`, one row per fence recorded in this copy's own ledger. It holds:
    - the restore and copy entry it answers, and the challenge;
    - the position and the time of the fence;
    - once a restore of this database consumed it, when and which restore.
  - On `ledger_restores`: `inventory_confirmed_ms`, `delivery_settled_ms` and `delivery_settlement` (`cancel_open` or
    `resume_open`).
  - On `ledger_identity`: `installed_restore`, the restore that installed this database. A restore records itself
    there. A database restored before schema 12 names the restore it recorded last.
- **Order.** Restores run on machines whose clocks need not agree, so the ledger orders them as the database recorded
  them, never by their times. A restore records itself after every restore its backup carried, and an installed tail
  records the restored database's restores after its own. The newest restore is the one recorded last: the status
  shows it, the review's listing starts with it, and an owner's step that names no restore acts on the newest that
  still holds the ledger.
- **The inventory** belongs to a restore that still holds the ledger. Its steps record no security event, and each
  refuses once the restore is released, saying that its review is closed.
  - **Adding a copy** gives it a fresh identifier and challenge, and returns its request.
    - A name is 1–64 bytes of UTF-8 without control characters or line breaks.
    - A name is unique within the inventory under Unicode canonical equivalence.
    - An inventory names at most 16 copies.
    - Adding a copy withdraws the owner's confirmation of the inventory and the settlement of its deliveries; both
      are given again with the copy in view.
  - **Redrawing.** The request of a copy not yet settled can be drawn again, and it is the same request.
  - **An attestation** is 1–1024 bytes on one line. It records the owner's word that the copy is stopped and cannot
    start, replaces an earlier one, and settles nothing.
  - **Confirming** the inventory complete needs at least one copy. Confirming again keeps the first time.
  - **Settling** the deliveries and reminders records `cancel_open` or `resume_open`, and runs what the settlement
    does in the same transaction. M3e3b applies it to R1's outbox and reminders.
- **The request** is owner text `lisa-fence:1:<object>:<checksum>`, formed as the other owner texts are ("Owner
  texts and pairing"). Its object has exactly these fields:
  - `v`, which is 1;
  - `dataset`, `restore`, `copy` and `name`;
  - `challenge`: 32 bytes in base64url;
  - `source_epoch`, `source_position` and `manifest_digest`: the restore's cut;
  - `anchor_key_id`: the first signing key of the restored history, which every copy of the history holds.
- **The fence** is recorded at the copy, while no host runs it, in one transaction of the copy's ledger.
  - It refuses:
    - a request for another dataset;
    - the copy that the request's restore installed, which is the copy under review;
    - a copy whose ledger does not hold the anchor key, since it does not share the history;
    - a signing key that is not the copy's current one, with `signerUnavailable`.
  - It records the fence at the copy's head, with the copy's epoch and roster version there, and the security event
    `copy_fenced`.
  - The same request again returns the fence. The same copy entry with another challenge is refused.
  - A request of another restore fences the copy again, at the same head.
  - A fence whose copy's head moved is corruption.
- **Fenced.** A database that records a fence no restore consumed never writes again.
  - `CoreLedger.open` refuses it with `CoreLedgerError.fenced`, naming the position and the restore.
  - So does every step that would take a position or publish a roster or a recovery head, also in a ledger opened
    before the fence, and every step of a review.
  - It can still be read, backed up, and fenced for another restore.
  - A restore of a fenced database consumes its fences, naming the restore: the restored copy is the one under
    review, not the fenced one.
- **The statement.** The fenced copy writes its tail, a Core backup of the fenced database signed with the copy's
  current key, and the statement beside it.
  - The file is `<tail database>.fence.json`, owner-only and written once.
  - It holds a signed `core_fence_statement` of format `lisa-core-fence-1`, under the purpose
    `lisa-core-fence-statement-v1`.
  - The statement echoes the request without the name. It adds the copy's `epoch`, `position` and `roster_version`
    at the fence, `fenced_ms`, `tail_digest` (the digest of the tail's manifest body) and `key_id`, its signer.
  - The restored Core records its digest: SHA-256 over the domain-separated canonical body, with the purpose label
    `lisa-core-fence-statement-digest-v1`.
  - A statement file is read only if it is a regular file of at most 16 KiB, named after a valid name of a tail
    database.
- **Verifying a tail** is done against the restored database, which must not be fenced.
  - The statement must settle a copy. It must name the restored ledger's dataset; a restore that holds the ledger and
    whose inventory names the copy; a copy not yet settled; the copy's challenge; the restore's cut; and the first key
    of the restored history as its anchor.
  - The tail must verify as a backup from that anchor. The statement must be signed by the tail's signer and describe
    the tail: its manifest's digest, dataset, epoch, position and roster version.
  - The tail must record the statement's fence, not consumed, at its head.
  - The two histories are compared. They must share the dataset, and the shorter history's epochs and signing keys
    must begin the longer one's, each key closed where the shorter history closed it. The decisions and rosters
    through the shorter history's head and roster version must be identical. Then:
    - a tail that holds the restored history, also exactly, extends it;
    - a tail that the restored history holds strictly is a prefix;
    - any other tail competes with the restored history. The import is refused, the security event
      `recovery_tail_forked` is recorded, and the restore keeps holding.
  - Verifying writes nothing else to the restored database.
- **Installing an extending tail.** The tail's database is copied as a restore copies a backup. The copy is held in
  one transaction of its own, which checks the statement, the fence and the relation again against the restored
  database.
  - It carries over the restored database's restores, coverage, inventories and fences:
    - a released scope stays released;
    - the later of two verified positions stands;
    - of two entries for one copy, the more settled stands, and the restored database's when both are equally
      settled;
    - a consumed fence stays consumed;
    - an inventory that both databases record keeps the owner's confirmation only if it names exactly the copies that
      the confirming side named.
  - It carries over the restored database's security events, from the earliest event, in the log's order, of a
    restore that the tail does not record. When the tail records them all, it starts at the installing restore's
    event. The log is kept at 10,000 events.
  - It then:
    - records the restored database's installing restore as its own;
    - closes the copy for review as a restore does, which consumes the tail's fences;
    - extends the held scopes of the statement's restore to the tail's head;
    - withdraws the delivery settlement of every restore that still holds;
    - settles the copy, and records `recovery_tail_installed` with the statement's and the tail's digests.
  - Holding the same copy again returns its review. When the copy's connection closes, no log or shared memory may
    remain beside it.
  - The host then installs the held copy in place of the restored database (M3e3b).
- **Settling a prefix.** A prefix tail settles its copy in the restored database, and nothing is installed.
  - First the tail's file is checked against its manifest again, and the statement, the fence and the relation are
    checked again.
  - Coverage stays as it was, and the security event `recovery_tail_settled` is recorded.
  - Settling again returns the review.
- **Release.** A restore that still holds is released only on a complete fenced chain:
  - the owner confirmed the inventory, and it names at least one copy;
  - every copy is fenced, and its tail imported;
  - the owner settled the restore's deliveries and reminders.

  The refusal lists what is outstanding. A release records, on every scope the restore still holds, when and on what
  basis: `complete fenced chain: all N copies of the confirmed inventory fenced and their tails imported, the history
  holding them through position P; deliveries settled as S`. It also records the security event `recovery_released`
  with the restore's manifest digest.
- **Confirmation.** Once no restore holds the ledger, the same transaction confirms the epoch that the installing
  restore reserved:
  - coverage becomes complete;
  - the epoch starts at a newly reserved position, and every earlier epoch not superseded before is its ancestor;
  - the current roster is republished in it;
  - a recovery head signed with Core's current key names the empty replay manifest: SHA-256 under
    `lisa-replay-manifest-v1` over the canonical object
    `{"dataset", "entries": [], "epoch", "format": "lisa-replay-manifest-1"}`;
  - the security event `recovery_epoch_confirmed` is recorded.

  A last release whose confirmation needs a key the caller does not hold refuses with `signerUnavailable` and changes
  nothing. The other restores' reserved epochs are never confirmed.
- **Admission** stays closed after the release. The owner opens it only once no restore holds the ledger and coverage
  is complete, and may close it at any time. Each change records `admission_opened` or `admission_closed`.
- **Since then.** M3e3b added the owner's commands, the staged install with its record, the settlement's effect on
  R1's outbox and reminders, and the host's refusal of a fenced copy (below).
- **Not yet.**
  - M3e5: identity review and devices' recovery routes. Credentials a restore retired stay retired.
  - M3e4 and M3e6: as above.

### The owner's review of a restore (M3e3b)

The owner reviews a restore with `lisa core recovery`, fences each other copy with `lisa core fence` run at that copy,
and opens admission with `lisa core admission`. `HostCoreRecovery.swift` in `LisaHost` runs the review's steps over
the ledger's (M3e3a) and installs an extending tail; `DeliveryRecoverySettlement.swift` in `LisaDelivery` and
`ReminderRecoverySettlement.swift` in `LisaAgenda` apply the settlement to R1's records; `CoreRecoveryCommand.swift`
in `LisaCLI` holds the commands. `docs/OPERATIONS.md` ("Reviewing a Core restore") describes them, and R2-DEC-30
records why each rule below was chosen.

- **Offline steps.** Every step holds the data directory's lock, so none runs while a host does. Each refuses:
  - while a restore or the install of a tail has not finished in the data directory;
  - a data directory without a database, or whose database holds no Core dataset. That is read through a connection
    that cannot write, without migrating.

  A step that changes the review opens the database as a host opens it, migrating it, and is one transaction of the
  ledger. The listing and a request drawn again read through a connection that cannot write. A refused step changes
  nothing, except that a read may leave an empty log and shared memory beside a database in WAL mode.
- **The fence at the copy** runs with the copy's own configuration and data directory.
  - The tail's directory must lie outside the data directory, once symbolic links and `..` are resolved.
  - The signing key is the configured one, which must be the copy's current key.
  - The fence is recorded in one transaction, and its connection closes. The tail is then written as a Core backup
    from a connection that cannot write, signed with that key, and the statement beside it.
  - The same request again writes another tail and statement for the fence already recorded.
- **A fenced copy.** A host refuses a database that records a fence no restore consumed, naming the fence, telling the
  owner to keep the copy as evidence and how to write a lost tail again. Every step of a review there refuses the
  same way, while the listing and a fence still run.
- **Importing a tail.**
  - The statement must lie outside the data directory.
  - The tail is verified against the restored database as M3e3a describes. That database is open only while the tail
    is verified and staged, so that the install can move it aside.
  - A prefix settles its copy, and a competing tail is refused with its fork recorded, each in one transaction.
  - An extending tail is installed through a record, as a restore is (M3e2b).
- **The install's record** is `core-recovery-tail.json`: a JSON object of format `lisa-core-tail-intent-1`.
  - It holds the restore, the copy and its name, the stage, the statement's path as the last run named it and the
    digest of its body, when the install started, and, for an abandonment, when it was abandoned.
  - It is written as the restore's record is: to `core-recovery-tail.json.partial`, synced, renamed over the record,
    and then the directory is synced.
  - The restore and the copy must parse as identifiers and the digest as a digest, since the copy names files in the
    data directory.
- **Stages.**
  - `staging`. Nothing in the data directory's database has changed.
    - A copy that an earlier run left is moved aside, with its companions, to
      `lisa.sqlite.core-tail-<copy>.interrupted-<ms>`.
    - The tail's database is copied to `lisa.sqlite.core-tail-<copy>` as a restore copies a backup, checked against
      its manifest, and held as M3e3a describes.
    - The directory is synced and the stage recorded as `prepared`.
  - `prepared`. The held copy is whole.
    - The restored database is moved aside to `lisa.sqlite.before-core-tail-<copy>`, with the same suffixes: its
      companions first, then the file.
    - The directory is synced, the copy is renamed to `lisa.sqlite`, and the directory is synced again.
    - A log or rollback journal beside the held copy that is not empty is refused.
  - Then the installed database must record the copy settled by the statement's digest, with its tail extending the
    restored history. The stage is recorded as `installed`, and the record is rewritten whenever the run differs from
    it, as when the statement was named at another path. The record is renamed to `core-recovery-tail-<copy>.json`.
  - Every move refuses a name that exists, and nothing is deleted.
- **Stopping and resuming.**
  - A run that stops after the record exists reports why the import stopped, and what to do next according to the
    record: `CoreTailImportStopped`. So does a run that cannot go on with an install an earlier run began, for example
    because it names another tail.
  - Running again resumes from the record:
    - while staging, from the statement named or recorded, which must have the recorded digest;
    - from `prepared` on, without the statement or the tail, or with a statement of the recorded digest, whose path
      is then recorded.
  - A resumed run clears an abandonment time that an unfinished abandonment recorded.
- **Abandonment** is possible only while staging. The record gains the time it was abandoned and is renamed to
  `core-recovery-tail-<copy>.abandoned-<ms>.json`; the staged files are kept. From `prepared` on, the install may
  have begun to move the restored database aside, so it can only be finished.
- **While a record exists**, every host is refused, and so are Core's inspections, backups, restores, fences and
  review steps, and R1's `lisa restore`, each naming the install and the next step. A record that cannot be read
  refuses all of them: it is not a regular file of at most 64 KiB, not JSON of the format, or names an identifier or
  digest that does not parse or another format. The owner moves it aside only once the database is known to be
  whole.
- **The settlement** of a restore's deliveries and reminders is refused until the inventory is confirmed and every
  copy in it is fenced and its tail imported, listing what is missing. It runs in the transaction that records it.
  - `cancel_open`:
    - every pending delivery is cancelled;
    - every delivery in progress whose last attempt was submitting becomes `outcome_unknown` and is never resent, as
      after an interrupted submission (D-26), and every other delivery in progress is cancelled;
    - the attempt that a delivery in progress holds open is finished with the reason, and its lease is cleared;
    - each closed delivery is audited as `delivery.<channel>` by the local owner, `failed` for outcome unknown and
      `skipped` for cancelled, with the detail `state=<state> mode=<mode> reason=<reason>`;
    - every reminder `scheduled` or `snoozed` and due at the settlement is suppressed with the reason, and audited as
      `reminder.recovery-settled` (`skipped`).

    The reason is `closed when the owner settled Lisa Core restore <restore> as cancel_open: a copy that the restore
    replaced may have sent or fired it`.
  - `resume_open` changes none of them: R1's recovery after downtime handles them when the host starts.
  - Either is audited as `core.recovery-settled` (`succeeded`), naming the restore, with the detail
    `settlement=<settlement> cancelled=<n> outcome_unknown=<n> suppressed=<n>`.
- **Release** signs the recovery head with Core's configured signing key, as M3e3a describes. The host serves again
  from its next start.
- **Admission** opens and closes as M3e3a describes, while no host runs.
- **Not yet.** M3e4–M3e6, as above; the review's harness cases (M3h).

### Core's evidence journal (M3e4a)

Core keeps an evidence journal (plan §6) in a directory that the owner configures outside the data directory and on
another volume: signed entries that record Core's trust transitions, revocations, deletion guards, fences, restores
and live delivery submissions, so that losing or rewinding the data directory's volume does not lose them.
`CoreJournal.swift` in `LisaCoreLedger` holds the format, its verification and the directory; `LedgerJournal.swift`
the ledger's record and its appends; `HostCoreJournal.swift` in `LisaHost` the checks of the directory and the keeper
that appends while a host runs; `CoreJournalCommand.swift` in `LisaCLI` the owner's commands. `docs/OPERATIONS.md`
("Core's evidence journal (R2)") describes them, and R2-DEC-31 records why each rule below was chosen.

- **The directory** holds one file per entry, `entry-<sequence>.json`, the sequence in 12 decimal digits from 1: one
  signed entry in canonical form, at most 64 KiB, readable and writable by the owner alone. Other names are ignored.
  The entries must be numbered from 1 without a gap.
  - An entry is published by writing `.entry-<sequence>-<random>.partial`, syncing it, linking it under the entry's
    name and syncing the directory. The partial name is then removed. A link fails when the name exists, so no entry
    is ever replaced, by a crash or by another writer: that failure means another writer published that sequence.
  - A file system without hard links cannot hold a journal.
- **Entries.** An entry is the signed message `core_journal_entry` (purpose `lisa-core-journal-entry-v1`), format
  `lisa-core-journal-1`, with these fields:
  - `journal`, the journal's random 16-byte identifier, and `dataset`;
  - `sequence`, from 1, and `previous`, the digest of the entry before it, absent exactly in the first;
  - `writer`, the `origin` and `incarnation` of Core's writer that appended it;
  - `recorded_ms`;
  - `cut`, the ledger's cut through which the journal holds every fact it records (below);
  - `events`, at most 128;
  - `key_id`, Core's current signing key, which signs it.

  An entry's digest is the SHA-256 over its canonical body under the purpose `lisa-core-journal-entry-digest-v1`. The
  first entry begins with the journal's `start` event, and no other event is one. Another format is refused by name
  (`unsupported_schema`).
- **The cut** is the ledger's `epoch`, change-log `position` and `roster_version`; `keys` and `epochs`, how many
  signing keys and epochs it records; `heads` and `fences`, the ordinals of the newest recovery head and fence, 0
  without one; and `restores`, how many restores it records. Each only grows. The last entry's cut is the journal's
  last verified cut: what Core committed after it is the journal's unknown tail.
- **Events** hold identifiers, positions and digests, never content. Each names its `kind`:
  - `start`, in the first entry only: `keys`, Core's current lineage of signing keys (`key`, `from` and, for every key
    but the last, `until`), its whole history or, once Core was re-anchored, its keys from the newest re-anchor's on
    (M3e6b1); and `continuity`, the statements that introduced each key after the first, so the journal verifies from
    an earlier key. When the owner began this journal in place of another, `replaces` names that
    journal, the last `sequence` this ledger published there and, above 0, that entry's `digest`;
  - `writer`: Core's writer `origin` and `incarnation`, and its `predecessor` with the `predecessor_last_sequence`
    when it had one;
  - `signer`: the continuity `statement` that introduced a new signing key;
  - `reanchor` (M3e6b1): the re-anchor that opened a new signing key once the key before it was lost: its `run`, the
    `lost_key_id`, the `new_key`, never the lost key, and its `effective_position`, from 1. A reader admits no key
    from it;
  - `epoch`: an epoch's `ordinal`, `epoch`, `confirmation` and `start_position`;
  - `roster`: a roster version's `version`, `epoch`, `position` and `digest`, each followed by a `revocation` for every
    member it newly revokes: `installation`, `position` and `roster_version`;
  - `head`: a recovery head's `ordinal`, `confirmation` and `digest`, the SHA-256 of the signed head under the purpose
    `lisa-core-journal-head-v1`;
  - `deletion`: a tombstone's `entity_type`, `entity_id`, `operation`, `digest` and `position`, the deletion guard;
  - `fence`: this copy's fence, its `restore`, `copy` and `position`;
  - `restore`: a restore that holds this ledger, its `restore`, `manifest_digest`, `source_epoch`, `source_position`
    and `reserved_epoch`;
  - `submission`: a live delivery attempt about to be submitted, its `delivery`, `payload_digest` (the SHA-256 of
    its payload key under the purpose `lisa-core-journal-payload-v1`), `channel` and `attempt`.
- **The ledger's record.** Schema 13 adds `ledger_journal`, one row: the journal; the last entry this ledger published
  there, with its digest, its cut and the writer incarnation that appended it, none before the first; an entry it
  began to publish, by sequence and digest; and, for a journal the owner began in place of another, that journal with
  the last sequence and digest this ledger published there. Schema 13 also indexes tombstones by position.
- **Appending.** An append reads from the ledger's own tables every fact committed after the cut of the last entry it
  published: new signing keys, each with the statement that introduced it or the re-anchor that opened it, epochs,
  roster versions with their revocations, recovery heads, tombstones, fences and restores, in that order, so that an
  entry carries the statement of a key that signs it. Before them come `start`
  and `writer` when the journal has no entry yet, and `writer` when Core's writer incarnation changed; after them,
  a submission to witness.
  - Without an event, nothing is appended, except at a clean stop: the cut alone is then appended when it moved.
  - Events are split into entries of at most 128 events and 56 KiB of events. All but the last carry the earlier
    cut, and the last the cut now, so that an append which stops halfway derives the same facts again.
  - Each entry is recorded as pending and signed in one transaction, only while the record still ends where the
    append began and Core still signs with the key it read. It is then published, and recorded as the last.
  - A pending entry is settled first, before every append and at a start: adopted, once the directory is synced,
    when the journal holds it with the recorded digest; forgotten when the journal holds no entry under its
    sequence; and another writer's when the journal holds another entry there.
- **At a start.** A host in Core mode with `core.journalDirectory` configured checks the directory before Core
  publishes anything:
  - the directory and the data directory must not lie inside each other;
  - it must exist and be a directory, owned by the user Lisa runs as and writable by no other user;
  - it must lie on another file system than the data directory (`st_dev`), unless the owner set
    `core.journalOnDataVolume`.

  A ledger that keeps no journal begins one, in a directory that holds no entry: it records a new journal, with the
  security event `journal_started`, and its first entry holds `start` and `writer`. Otherwise the journal must end
  at the entry the ledger recorded. Core does not start when the directory holds entries and the ledger has published
  none, lacks that entry, holds another entry under its sequence, or holds entries after it: another copy of the
  dataset wrote them, or this database was rewound. The refusal tells the owner to find out which copy wrote the
  journal and how to begin a new one. A ledger that keeps a journal does not start without its directory configured.
  Without a directory and without a record, Core keeps no journal.
- **While a host runs**, appends run one at a time: in every runtime cycle, at a clean stop and, while the host serves
  its API, after every commit of the ledger. Before each append the directory must still be the one Core started
  with, by device and inode; a directory replaced, such as the empty mount point of a volume no longer mounted, is
  reported and not appended to. A failed append is reported as the journal's problem, in the runtime's cycle report
  and in Core's status, and retried in the next cycle.
- **Containment.** When a publication finds its sequence taken by an entry this ledger did not publish, Core closes
  admission and records the security event `journal_foreign_entry` in one transaction, then appends and witnesses
  nothing more, so no live delivery is submitted. The next start refuses, naming the entry. Such an entry is found
  when Core next publishes, since an append without events publishes nothing.
- **Witnessing live deliveries.** A live delivery attempt is appended as a `submission` before it is marked
  submitting. One that cannot be witnessed waits 60 seconds, its attempt not counted, with the reason `deferred: its
  submission could not be witnessed`. Dry-run deliveries are not witnessed.
- **A held ledger** writes nothing to its journal: a host checks the journal without writing, against what the
  review read of it (M3e4b, below), and Core's status shows what it found. The owner's review appends offline:
  - a fence, at the fenced copy, before its tail is written, so that the tail's manifest names the entry that
    records the fence;
  - the last release, what the review committed.

  Neither step fails for the journal: what could not be appended is reported, and the next start appends it.
- **A new journal.** `lisa core journal start --replacing`, while no host runs, begins a new journal in the configured
  directory, which must hold no entry. In one transaction the record names a new journal and the one it replaces,
  with the last sequence and digest this ledger published there, and the security event `journal_replaced` is
  recorded; the new journal's first entry, whose `start` names the replaced journal, is then published. It is refused
  while a restore holds the ledger, at a fenced copy, and when the ledger keeps no journal yet. The old journal is
  neither read nor changed.
- **Verification** reads every entry from 1 and refuses at the first that is missing or malformed, of another dataset
  or journal, whose `previous` is not the digest of the entry before it, or whose signer is neither one of Core's
  signing keys nor introduced from a known key by a continuity statement in an entry up to it, or whose signature
  does not verify. A continuity statement from a key not known yet introduces nothing. It reports the journal, its
  last entry with its digest and cut, the journal it replaced, its writers and signers, and how many events of each
  kind it holds. `lisa core journal verify` also compares the journal with the ledger's record, as a start would.
- **Backups.** The manifest of a ledger that keeps a journal is of format `lisa-core-backup-2`, with the field
  `journal`: the `journal`, the last `sequence` the ledger recorded publishing there and, above 0, that entry's
  `digest` and `cut_position`. This is the journal prefix the backup relates to. A ledger without a record writes
  format `lisa-core-backup-1`. A manifest of format 2 without `journal`, or of format 1 with it, is refused, and
  verification compares `journal` with the record in the backup's database.
- **Not yet.** Pruning the journal is not provided.

### The evidence journal at a restore (M3e4b)

A restore of a backup whose manifest names an evidence journal reads that journal before it changes anything, to
learn what the dataset committed and submitted after the backup was taken (plan §6, §8 item 5): the witnessed tail.
The journal restricts and never releases. Every ledger fact it witnessed must be in the history the review installs
before a release, and a delivery it witnessed being submitted is settled as outcome unknown, never sent again blindly.
`LedgerWitness.swift` in `LisaCoreLedger` holds the witness, its reading and the release's checks;
`HostCoreRestore.swift`, `HostCoreRecovery.swift` and `HostCoreJournal.swift` in `LisaHost` the restore's reading,
the settlement and a held Core's journal; `DeliveryRecoverySettlement.swift` in `LisaDelivery` the witnessed closure.
`docs/OPERATIONS.md` ("Restoring with the evidence journal (R2)") describes the commands, and R2-DEC-32 records why
each rule was chosen.

- **Reading at the restore.** A run that copies and holds a backup reads, before it records its progress in
  `core-restore.json`, the journal in `core.journalDirectory`:
  - the directory is checked where it lies, as at a start;
  - every entry is verified from the backup's signing-key history, whose continuity statements in the journal
    introduce later keys;
  - every entry must belong to the journal the manifest names, and the journal must hold the manifest's prefix, the
    entry with its `sequence` and `digest`. Prefix 0, a journal the backup's ledger had published nothing to, is read
    from its first entry;
  - every event of the entries after the prefix is read.

  The run is refused, and nothing changes, when the directory is not configured or cannot be used, holds no entry,
  ends before the prefix, holds another journal, or holds another entry under the prefix: another copy of the
  journal's directory, or another writer, wrote it. Each refusal names `--unwitnessed`. A run that finishes a stopped
  restore does not read it again: the hold recorded what was read.
- **The witness.** Schema 14 adds `ledger_restore_witnesses`, one row per restore:
  - its `mode`: `journal` when the restore read the journal, `unwitnessed` when the owner restored without it, and
    `none` when the backup's ledger kept none, as for a backup of format 1, even with `--unwitnessed`;
  - the journal, and the prefix's sequence and digest;
  - the head, the journal's last entry when the review last read it, with its digest, cut, time and writer
    incarnation, and when it was read.

  `ledger_witnessed_events` holds every event of the entries after the prefix, by entry and place, with its kind and
  canonical form. The hold records both in its own transaction, once the database's journal record is the prefix
  that the manifest names, and with the security event `journal_witnessed` when the restore read the journal. While
  a restore holds the ledger, the record stays at the prefix, so that a backup of the held ledger never names the
  witnessed tail as its own. An installed tail carries the restored database's witnesses. Schema 14 also adds
  `adopted_ms` to `ledger_journal` (below).
- **What the history must hold.** Before a release, the history under review must hold every ledger fact the
  journal witnessed after the prefix. Starts, writers and submissions are not ledger facts. The facts are found by
  their fields:
  - a roster version by its version, epoch, position and digest;
  - a revocation as that roster version records the member revoked from that position;
  - a signing key by its key ID, from its position;
  - a recovery head by its ordinal, confirmation and digest;
  - an epoch by its ordinal, identifier, confirmation and start position;
  - a deletion by its entity and its tombstone's operation and digest;
  - a fence by the fenced copy's own record of it, or by the restore's record of the copy, fenced with its tail at
    that position;
  - a restore by its identifier, manifest digest, source epoch and position, and reserved epoch.

  Each kind of fact the history lacks gives one reason among what the review lists as outstanding, naming the first
  and how many there are, and a release is refused until the history holds them.
- **The settlement** reads the journal again first. It is verified from the ledger's signing-key history, and must
  still be the journal the restore read and hold the head the review read last, with its digest. The events of the
  entries after that head, which copies wrote until their fences, are recorded, and the head moves to the journal's
  last entry, with `journal_witnessed` when it moved. Then, in the settlement's transaction and under either
  settlement, before `cancel_open` closes anything, every delivery that the journal witnessed being submitted is
  settled:
  - one the database holds pending or in progress becomes outcome unknown and is never resent: the attempt it held
    open is finished with the reason, its lease is cleared, and the change is audited as the local owner's;
  - one already closed stays as it is;
  - one the database does not hold, created after the backup was taken, is counted.

  While a settlement stands, every copy in the inventory is fenced, so an entry after the head was written by a copy
  that the inventory does not name. The settlement and the release refuse it until the owner adds that copy, which
  withdraws the confirmation and the settlement, fences it and imports its tail.
- **The release** reads the journal again in the same way. It must end at the head the review read last. When the
  ledger's journal record keeps that journal with an entry at or before the head, the journal must hold that entry
  with the record's digest: a history that published another entry there is refused. Its basis adds "the history
  holding every fact the evidence journal witnessed after the cut, through entry N".
- **Adoption at the last release.** The restore that installed the database may have read the journal, while the
  ledger's record keeps that journal and ends before the head: the installed history published less than the review
  read. The last release then makes the ledger the journal's writer at the head, in its own transaction:
  - the record moves to the head, with its digest and writer;
  - the record keeps its cut, through which the journal holds the ledger's own facts. A ledger that published
    nothing there takes the cut of its genesis, so that its next append journals every fact its tables hold;
  - `adopted_ms` notes the adoption, and the security event `journal_adopted` is recorded.

  The next entry begins with a `writer` event, even when the ledger's writer is the incarnation that wrote the head,
  and that append clears the note.
- **Restoring without the journal.** With `--unwitnessed`, the hold records mode `unwitnessed`, and the record stays
  as the restored history keeps it, or as an installed tail moves it. While held, the configured directory must hold
  no entry. The last release begins a new journal in place of the one the record keeps, with `journal_replaced`. The
  new journal names that one with the last sequence and digest the installed history published there, and the
  release appends its first entry in the configured directory. A new journal that could not begin there begins at
  the next start in a directory that holds no entry. `lisa core journal start --replacing` replaces it again with one
  that names the journal the restore did not read.
- **A held Core's journal.** While a restore holds the ledger, a host checks without writing:
  - a journal its review read must hold the entry the record names, with its digest, and end at the head the review
    read last. Entries after the head were written by a copy after the review read the journal, and the review
    settles them with that copy in its inventory;
  - after a restore made without the journal, the directory must hold no entry.

  Each problem is reported with what the owner can do while the restore holds Core.

### Devices' recovery after a restore (M3e5a)

A restore retires every device credential (M3e2a), so a device reaches a restored Core only through recovery, while
the restore holds Core and after its release (plan §6, §10 F-03). The recovery run is the restore that installed the
database; its reserved epoch is the one its release confirms. While the run is held, a device reports what it holds,
and Core keeps the report as evidence that restricts and never grants. Once the run is released, the owner
reauthorizes each returning installation, and an installation that reported its evidence replaces the credential the
restore retired. `RecoveryTransport.swift` in `LisaSyncProtocol` holds the documents, and `LedgerDeviceRecovery.swift`
in `LisaCoreLedger` the ledger's side. R2-DEC-33 records why each rule was chosen. The `/v2` routes that carry the
documents and the owner's command come with M3e5b (below), and the device's client with M3e5c.

- **Authentication.** A retired credential proves nothing. A recovery request authenticates with the TLS client leaf
  that Core's current roster binds, unexpired, to an active installation, as for a member (M3c1), and evidence and
  credential requests are signed with that installation's current roster signing key over a one-use challenge. An
  installation that an authentic roster a device reported shows revoked is refused as revoked (below).
- **Documents.**
  - `recovery_challenge_request`: `installation` and `purpose`, `evidence` or `credential`.
  - `recovery_challenge`, unsigned, since a held Core signs nothing and the device reached Core over TLS with Core's
    key pinned: `purpose`, `dataset`, `installation`, `run` (the restore), `epoch` (the run's reserved epoch), `state`
    (`held` or `released`), a 32-byte `nonce`, `expires_ms` and, exactly when released, `trust`: Core's current
    `trust_update` with the most recent eight continuity statements, which the device verifies before it replaces its
    credential. While held, the restored roster is no current authority, and none is served.
  - `recovery_evidence`, signed for `lisa-recovery-evidence-v1`: `dataset`, `installation`, `run`, `epoch`,
    `challenge` (the nonce), `trust` (the `trust_update` the device verified last), `receipts` (at most 256 of Core's
    receipts, ordered by operation without repeats), `pending` (at most 256 operations the device may have submitted
    without a receipt, sorted, none with a receipt), `reported_ms` and `key_id`. The digest that names a report is
    SHA-256 under `lisa-recovery-evidence-digest-v1` of its exact signed bytes. The answer, `recovery_evidence_answer`,
    names the `run`, the report's digest as `evidence`, the run's `state` and `recorded_ms`.
  - `recovery_credential`, signed for `lisa-recovery-credential-v1`: `dataset`, `installation`, `run`, `epoch`,
    `challenge`, `credential_verifier` (SHA-256 of the new 256-bit credential, which never leaves the device),
    `requested_ms` and `key_id`. Its exact bytes' digest under `lisa-recovery-credential-digest-v1` is recorded as
    what spent the challenge. The answer, `recovery_credential_answer`, names the `installation`, the `run`, the
    `epoch` and `replaced_ms`.
- **Challenges.** Schema 15 adds `ledger_recovery_challenges`. A challenge is issued to the installation the leaf
  authenticates, for one purpose, the run and its epoch, and lives two minutes by default
  (`recoveryChallengeLifetimeMilliseconds`). At most four unused live challenges exist per installation and purpose;
  a fifth is `throttled`. A `credential` challenge is refused while held (`recovery_held`), and a Core no restore
  installed has no recovery to serve. A request spends its challenge: one Core never issued, issued to another
  installation or for another purpose is a `binding_mismatch`, a used one `replayed`, an expired one `expired`.
  Expired challenges are forgotten one further lifetime later, and a review that closes the ledger, at a restore or an
  installed tail, drops them all. A refused request spends nothing.
- **Evidence.** A report must be signed by the installation's current roster key and name Core's dataset, the run and
  its epoch. Core keeps its exact bytes in `ledger_device_evidence`, with when it arrived and whether after the
  release, and the facts it verified in `ledger_device_facts`, and changes nothing else, except revocations (below).
  An identical report again answers from the record, even once its challenge is forgotten. An installation reports
  at most four times per run (`limit_exceeded`).
  - Core judges a fact authentic by its own key history. A roster counts when it is the dataset's, signed by a key the
    ledger's key history holds or that the report's continuity statements introduce from such a key, both signatures
    verified, and valid at the roster's position by the roster's own history and by the merged one; a rotation a
    statement records ends the old key's validity at its position. A receipt counts when it is the dataset's and its
    signer is such a key valid at its position. Anything else is recorded `unverified` and blocks nothing.
  - What an authentic fact says of the history is read when the evidence is read, against the history then
    installed: a roster is `held` when `ledger_rosters` holds its version with its digest, a fork (`conflict`) when
    it holds the version with another, `beyond` when it lacks the version; a receipt is `held` when the history
    decided its operation with the identical receipt body, a fork when it decided it otherwise, `beyond` when it did
    not decide it. Pending operations are the device's own claim: they are recorded with how many the history decided,
    and never block.
  - **Revocations apply at once.** An authentic roster that lists an installation revoked while the current roster
    does not is recorded in `ledger_evidence_revocations`. From then on the recovery routes refuse that installation
    as revoked, and so does member authentication (M3c1), whatever the current roster says.
- **The release.** Before a release, the history must hold every authentic fact of the evidence of the run, that is
  of the restore that installed the database, whichever restore is released, since that run's epoch is the one
  confirmed. Each installation and kind of fact the history does not hold gives one reason among what the review lists
  as outstanding, naming the first and how many there are; a fact reported more than once counts once. A fact beyond
  the cut waits for a fenced copy's tail that holds it; a fork never holds, and only the owner can settle it. An
  installed tail carries the reports, their facts and the revocations they showed. The basis adds "the history holding
  every verified fact of the evidence N device(s) reported".
- **Containment.** A report recorded after the release with a fact the history does not hold contains Core in the
  same transaction: coverage becomes incomplete, admission closes, `ledger_containments` records the report, and the
  security event `recovery_contained` follows `device_evidence_recorded`. While Core is contained, the status says so
  (`contained`), opening admission is refused with its own reason, and no credential is replaced.
- **Reauthorization.** The owner reauthorizes an installation for the run offline, once no restore holds the ledger
  (`CoreLedger.reauthorize`): it must be active in the current roster, not revoked by a reported roster, and hold a
  credential that a restore retired. `ledger_reauthorizations` records it with the security event
  `identity_reauthorized`; reauthorizing again changes nothing. It grants only the right to replace the credential.
- **Replacement.** Over a `credential` challenge, once released and not contained, an installation that the owner
  reauthorized for the run and that reported its evidence for the run replaces the credential the restore retired
  (`forbidden` without either). The new verifier must be registered nowhere, current or retired. The replaced verifier
  moves to `ledger_retired_credentials`, so that presenting it still answers that a restore retired it, and an
  enrollment cannot reuse it; `ledger_credential_replacements` records the replacement with the security event
  `credential_replaced`. The same verifier again answers the same; another is refused.
- **The identity review** lists every installation of the current roster with its status, whether its credential is
  still retired, its reports, its reauthorization, its replacement and whether a reported roster revoked it, with the
  run's state and whether Core is contained.

### Recovery routes and the owner's reauthorization (M3e5b)

The routes carry M3e5a's documents between a returning device and Core, and the owner's offline command reauthorizes
the device once the review released Core (plan §6, §10 F-03). `RecoveryRequests.swift` in `LisaCoreAPI` holds the
routes, and `HostCoreRecovery.swift` in `LisaHost` the owner's side. R2-DEC-34 records why each rule was chosen.

- **Routes.** Each takes POST only and no query parameters, and its body is one canonical document:
  - `POST /v2/recovery/challenges`: a `recovery_challenge_request` of at most 1 KiB, answered with the
    `recovery_challenge`;
  - `POST /v2/recovery/evidence`: the exact signed `recovery_evidence`, of at most Core's control bound (524,288
    bytes, the batch bound), answered with the `recovery_evidence_answer`;
  - `POST /v2/recovery/credential`: the exact signed `recovery_credential`, of at most 4 KiB, answered with the
    `recovery_credential_answer`;
  - from M3e6c, `POST /v2/recovery/reanchor`, which serves the proof of a re-anchor ("Re-anchoring at the device
    (M3e6c)", below).
- **The held gate's only exceptions.** `CoreDeviceAPI.handle` answers the recovery routes before it applies the held
  gate, and every other route keeps it: while a restore holds Core, a member's route, a candidate's and a path Core
  does not serve, even one beside the recovery routes, answer `temporarily_unavailable` before anything of the request
  is read. A held Core issues evidence challenges and records evidence. A `credential` challenge or a credential
  request answers `temporarily_unavailable` with the hold's detail, logged at debug level as the gate's refusals are.
- **Proofs.** No bearer credential is read: a restore retired it. The connection's TLS client leaf must be present,
  within its validity, whose start may lie ahead of Core's clock by the allowed skew (300 seconds by default), and hold
  a P-256 key, as a member's (M3c3). The check is shared (`transportLeafDigest`), and a member's request still
  presents its credential first. The leaf's SPKI digest goes to the ledger, which requires Core's current roster to
  bind it, unexpired, to the installation the body names, and verifies the document's signature (M3e5a).
- **Order.** The method (400 `invalid_value`), the client leaf (401 `unauthenticated`), the body's bound (413
  `limit_exceeded`) and the query parameters (400 `unknown_field`) are judged in that order; then the ledger reads the
  body. A refused request spends no challenge.
- **Refusals** map as for members (M3c3):
  - no restore installed the database: 400 `invalid_value`, "no restore installed this Core: there is no recovery";
  - a `credential` challenge or a credential request while held: 503 `temporarily_unavailable`;
  - a leaf that Core's current roster does not bind to the installation, an installation it does not hold, an expired
    binding, or a signature that does not verify: 401 `unauthenticated`;
  - an installation revoked in Core's roster or in a roster a device reported: 403 `revoked`;
  - a challenge Core never issued for the request: 409 `binding_mismatch`; a used one: 403 `replayed`; an expired
    one: 403 `expired`;
  - a fifth unused challenge per installation and purpose: 429 `throttled`; a fifth report per installation and run:
    413 `limit_exceeded`;
  - another dataset, run or epoch, a contained Core, no credential that a restore retired, or a verifier already
    registered: 400 `invalid_value`;
  - no reauthorization, or no evidence, for the run: 403 `forbidden`.
- **Logging.** A refusal is logged at debug level with the route's name, `/recovery/challenges`, `/recovery/evidence`
  or `/recovery/credential`, and its code. No nonce, credential, signature or certificate digest is logged.
- **Bounds.** The listener's bound for `/v2` stays the largest route's, an operations batch (715,436 bytes), above the
  evidence route's.
- **Status.** `GET /admin/core/status` carries `contained`, true while Core is contained (M3e5a); a host that does not
  report it leaves it out. While it stands, `lisa core status` adds a line saying that admission stays closed and no
  device credential is replaced, and that `lisa core recovery` lists the evidence.
- **Reauthorization.** `lisa core recovery reauthorize <installation>` runs offline, while no host runs, under the data
  directory's lock, around `CoreLedger.reauthorize` (M3e5a). It reads the installation's ID as written, as `lisa core
  revoke` reads it. It prints the reauthorization, or that the installation was already reauthorized and when. It is
  refused while a restore holds Core, pointing to `lisa core recovery` for what is outstanding, and for an installation
  revoked in Core's roster or in a roster a device reported, whose device must enroll again as a new device.
- **The listing.** `lisa core recovery` adds the devices of the restore that installed the database: the run's state
  and whether Core is contained; each installation of the current roster, in the roster's order, by installation ID,
  with its status, whether its credential is retired or in use, its reports, its reauthorization, its replacement and
  whether a reported roster revoked it; and each report with when it arrived, whether after the release and whether it
  contained Core, and its facts by state: the roster's version and state, the receipts held, beyond the history, in
  conflict with it or unverified, and the operations possibly submitted without a receipt, with how many the history
  decided. `--json` gives them as `devices`.
- **Checkpoints are carried.** A restore leaves the checkpoints devices reported (M3c1) as they were: each names its
  epoch, a report in the new epoch replaces it, and `lisa core devices` reads only the current epoch's.

### The device's recovery client (M3e5c)

A returning device runs its side of a recovery through `DeviceRecovery` in `LisaCoreLink`, over M3e5b's routes (plan
§6, §10 F-03). As for enrollment (M3d4), the platform supplies the protected store, the transport, the engine and the
roster signing key. R2-DEC-35 records why each rule was chosen.

- **The link.** `HTTPRecoveryLink` posts to the three routes, and to the proof route after a re-anchor (M3e6c,
  below), with `Accept` and `Content-Type: application/json` and no `Authorization` header: the restore retired the
  credential.
  - Its transport is the one the device's `HTTPCoreLink` uses. It presents the device's client certificate and accepts
    only a server key that the roster pins.
  - An answer must be 200 and JSON, and decodes within the control bound. Anything else is a refusal,
    `CoreLinkError.refused`, when it carries a typed error document whose code matches the status, read with its
    `Retry-After` as `HTTPCoreLink` reads them, or else an invalid answer.
- **The store.** `RecoveryVault` holds the membership, as `EnrollmentVault` does, and one recovery record. Each call is
  one atomic step. On Apple platforms both are non-synchronizable, device-only Keychain items (M5).
- **The record** (`device_recovery_record`, canonical) holds the dataset, the installation, the run and the run's
  epoch, and then:
  - the exact signed report, from before it is first sent until Core answers that it recorded it, and then the digest
    Core recorded instead;
  - the new credential, from before the request that registers it until the membership holds it, and then when Core
    replaced it instead.

  A record holds a report or the recorded digest, never both. It holds a credential or the replacement only after the
  recorded digest, and never both. A credential is 32 bytes. A report is within the control bound and signed for the
  record's dataset, installation, run and epoch. The record's description names the installation, the run and the
  stage, and its reflection shows no field.
- **A pass.** `recover(engine:signer:lastTrust:transport:reanchor:)` runs one pass; the owner's re-anchor text,
  `reanchor`, is M3e6c's (below). Calls take turns: a call while another runs is refused (`busy`). Each step that
  must survive a crash is stored before the step that depends on it, so a new client over the same store continues
  where the last stopped:
  1. The membership must exist (`notEnrolled`), the engine must be its installation's (`mismatch`), and a stored
     record must name its dataset and installation (`inconsistentRecords`).
  2. The trust the engine acts under must keep the installation active, or the pass ends `revoked` without a request.
     An active installation's current roster key must be the signer's (`mismatch`).
  3. An `evidence` challenge, on every pass: it names the run and says whether a restore holds Core. A refusal that no
     restore installed this Core ends the pass `notRestored`. The challenge must be for the device's dataset,
     installation and purpose (`invalidAnswer`).
  4. A run that the record does not name starts a new record. Until Core recorded a report for the run, the stored
     report is sent again byte for byte; a new report is stored before it is first sent. A stored report whose
     challenge Core answers expired, used or never issued is replaced once by one over the pass's challenge. Core's
     answer must name the run and the report's digest, which the record then keeps instead of the report.
  5. While held: `held(run)`. The device keeps its pending work and asks again later.
  6. Released: the challenge carries Core's trust, which goes to the engine. The engine installs it only if it
     verifies against the trust it holds: the new epoch's roster under keys the device verified, a head that names the
     earlier epoch, no member lost and no revocation undone. An update it holds already verifies as current. A trust
     that does not verify ends the pass with `untrusted`, before any credential is stored or requested. The engine's
     trust must then be the run's epoch, and the installation active in it, or the pass ends `revoked`.
  7. The new credential, 32 random bytes, is stored in the record before the first request, and every request of the
     run registers it. A `credential` challenge for the same run and epoch comes first, then the signed request with
     the credential's SHA-256 verifier. On Core's answer the membership is stored with the new credential, nothing else
     changed, and then the record keeps when Core replaced it, without the secret: `recovered(membership)`. A record
     that shows the replacement is finished: a later pass returns `recovered` without a credential request.
- **The report.**
  - The trust is `lastTrust`: the exact update the engine acts under, which the caller persists as it persists every
    update the engine installs. It must name the engine's roster version and digest (`mismatch`), and is read only
    when a report is built.
  - The receipts are the newest the replica holds, by position, at most 256, in operation order.
  - The pending operations are those the replica sent to Core without a decision (progress `submitted` or
    `waiting`), the newest 256 at most, sorted.
  - While the signed report exceeds the control bound, the oldest eighth of the receipts is left out, then of the
    operations. A report that does not fit even without them is not built (`mismatch`).
- **Where a pass stops.** `RecoveryPass` carries the progress and, once the pass verified Core's trust after the
  release, the exact update the engine then acts under, whether the pass installed it or the engine held it. The caller
  persists it and gives it as `lastTrust` from then on. Refusals and failures map as follows:
  - `forbidden` once the run is known: `awaitingOwner(run)`, since the owner has not reauthorized the installation;
  - `revoked`: `revoked`;
  - `temporarily_unavailable` or `throttled`: `waiting(.coreBusy(retryAfterSeconds:))`;
  - a transport failure or an unusable answer: `waiting(.unreachable)`;
  - any other refusal: `refused(code, detail)`, for example an installation that the restored roster does not hold,
    or a contained Core;
  - an answer for another device, purpose, run or epoch: `DeviceRecoveryError.invalidAnswer`.
- **After `recovered`.** The device builds its `HTTPCoreLink` with the new credential. The engine's cursor is the
  earlier epoch's, so its next reconciliation takes the new epoch's snapshot, as after any new epoch (M2). Core decides
  the device's operations only once the owner has opened admission, the operations guide's seventh step; until then it
  refuses them as `temporarily_unavailable` ("ordinary admission is closed"), and they stay on the device without a
  decision.
- **The replica's queries.** `ReplicaStore.newestReceipts(limit:)` gives the exact receipts of the newest decisions,
  by position, and `possiblySubmitted(limit:)` the operations sent without a decision, newest first.
- **No secret leaves the device.** Core receives only the new credential's verifier. Nothing in the client logs.
- **Core's TLS key across a restore.** A device accepts only a server key that the roster it holds pins. A restored
  Core must present the key its backup's roster pins, or a configured next pin that the roster carried. Served with
  any other key, no returning device reaches it.

### Re-anchoring after a lost signing key (M3e6a)

Once Core's signing key is lost, no continuity statement can carry its signature over a successor (§4.5), so no trust
update from Core verifies on a device. The owner's `lisa-reanchor:2:` text vouches for Core's new key instead, and
names a bounded signed continuity proof that ties the new key to the history the device holds (plan §6 "Lost
signer"). M3e6a adds the proof (`Reanchor.swift` in `LisaSyncProtocol`), a device's verification
(`TrustEvaluator.reanchor` in `LisaTrust`) and its installation (`SyncEngine.reanchorTrust`). R2-DEC-36 records why
each rule was chosen.

- **The text** (`ReanchorStatement`, M1) names the target device, the dataset, the confirmed epoch, Core's new key and
  its full fingerprint, the confirmation, the confirmation digest (32 bytes) and the proof's length (1 byte to 1 MiB)
  and SHA-256. `ReanchorStatement(device:proof:)` gives a device's text for a proof. Its key is the proof roster's
  last key, which must be the proof's signer (`unknownKey`).
- **The proof** (`reanchor_proof`, canonical) holds `reanchor`, Core's statement signed with the new key
  (`ReanchorBody`, purpose `lisa-reanchor-v1`), and `trust`, Core's trust update at the re-anchor.
  - The statement names:
    - the dataset, and the epoch the re-anchor confirmed with its confirmation;
    - the lost key (`lost_key_id`), and the position where its validity ends and the new key's begins
      (`effective_position`);
    - the epoch the old history ended in (`prior_epoch`, never the new epoch);
    - the digests of the old history's last rosters, one per version from `prior_rosters_from`. There are 1 to 1024
      of them, a device's own retention, and the last is the old history's last roster;
    - the new key's first roster (`roster_version`, after the last prior version, and `roster_digest`), the exact
      digest of the confirmation's head (`head_digest`), when it was issued, and the new key (`key_id`, never the lost
      key).
  - The trust update carries the new key's first roster and the confirmation's head, and the old history's newest
    eight continuity statements, which a device behind a rotation needs to reach the lost key. The proof is refused
    when the update does not match the statement:
    - no head (`missingField`);
    - a roster of another dataset (`datasetMismatch`);
    - another epoch or confirmation in the roster or the head (`epochMismatch`);
    - another roster version, roster digest, signer or head digest (`bindingMismatch`).
  - The confirmation digest is SHA-256 of the head's exact signed bytes under `lisa-reanchor-confirmation-v1`, and the
    text carries the same 32 bytes.
  - The largest proof, naming 1024 rosters, decodes within a device's control bound.
- **A device's verification** runs these checks in order against the trust it holds, and changes nothing until all
  pass:
  1. The text is for the held dataset (`datasetMismatch`) and for this device (`bindingMismatch`). A device that
     already trusts the text's key answers `current`.
  2. The proof's bytes have the text's length and SHA-256 (`digestMismatch`) and decode within the control bound. The
     proof is signed by the text's key, and is for the held dataset. Its epoch, confirmation and head digest are the
     text's (`bindingMismatch`).
  3. The device's prior state lies inside the history the proof closes:
     - its roster is no newer than the old history's last (`divergentVersion`: the device verified a roster the
       re-anchored history lacks, a fork signed with the old key);
     - the proof names its roster (`staleTrust` when the device's trust is older than the named rosters: it enrolls
       again);
     - every roster digest the device verified and the proof names is the same (`divergentVersion`).
  4. The roster starts a new epoch (`epochMismatch`) and keeps the policy version (`rollback`).
  5. Its key history repeats the held one (`rollback`). Its last two keys close the lost key and open the text's key
     at the statement's position, without a gap (`bindingMismatch`).
  6. The lost key is held or reached through the proof's continuity statements (`unknownKey`), as is every earlier
     key of the history.
  7. The new key signs the roster at a position within its validity (`unknownKey`). The head names the roster, is
     signed by the same key, and continues or supersedes the held epoch (`epochMismatch`). Every continuity statement
     is from that lineage (`epochMismatch`).
  8. Core's origin, TLS pins and export key are the held ones (`bindingMismatch`): a re-anchor changes no pin, and a
     new TLS key needs independent trusted TLS recovery.
  9. Members and revocations are kept as for any update:
     - no member disappears unless the device holds it revoked (`bindingMismatch`);
     - no installation changes device (`identityConflict`);
     - no member's key history is rewritten and no revocation is undone (`rollback`).

  The installed trust keeps the roster digests the device verified, adds the new roster's, and keeps as many as its
  policy retains.
- **The engine.** `SyncEngine.reanchorTrust(_:proof:)`:
  - re-anchors only an installation its held trust keeps active (`notAuthorized`);
  - turns a refusal into `verificationFailed`, and changes nothing then;
  - installs at once, keeps pending local work, and stops every origin the new roster newly revokes, as `updateTrust`
    does. It returns how many, or nil when the device already trusted the key.

  The caller persists the trust the engine then acts under.
- **What a re-anchor does not give.** It grants no membership at Core. The device still needs the owner's
  reauthorization and a new credential through the recovery routes (M3e5).
- **Since then.** Core's re-anchor run, its release and confirmation, the signed proof and the texts are in the
  ledger (M3e6b1) and the owner's commands (M3e6b2), and the route that serves the proof and the device's client in
  M3e6c, below.

### Re-anchoring at Core (M3e6b1)

The owner re-anchors Core's database in place, offline, once the private part of Core's current signing key is lost:
a run that holds the ledger as a restore holds a restored database (M3e2a, M3e3a), reviewed and released as one, whose
release opens the new key and signs the proof that devices verify (M3e6a). `LedgerReanchor.swift` in `LisaCoreLedger`
holds the run, its confirmation, the texts and Core's current lineage. R2-DEC-37 records why each rule was chosen.

- **The run's record.** Schema 16 adds `ledger_reanchors`, one row per run: the lost key, the new key, when the run
  held the ledger and, from its confirmation, where the new key starts, the exact bytes of the proof and when it was
  confirmed. `ledger_restores` records the run as a restore of the ledger's own head: the head's epoch, confirmation,
  position and roster as the cut, the lost key as the cut's signer, the new key as its anchor, the reserved epoch,
  and, in place of a backup manifest's digest, the digest of the run's record. That digest is SHA-256 under the
  purpose `lisa-reanchor-run-v1` of the canonical object with `format` `lisa-reanchor-run-1`, the `dataset`, the
  `run`, the cut (`epoch`, `confirmation`, `position`, `roster_version`, `roster_digest`), the `lost_key_id`, the
  `new_key` and the `reserved_epoch`.
- **The witness.** Before the run holds anything, it reads the evidence journal after the ledger's own last entry, as a
  restore reads it after its backup's prefix (M3e4b): the prefix is the entry the ledger recorded publishing last, and
  the journal is verified from the ledger's signing-key history. A ledger that keeps no journal has no witness, and the
  owner may re-anchor without reading it. A witness whose prefix is no longer the ledger's record is refused.
- **The hold** (`CoreLedger.holdReanchor`) runs while no host runs. In one transaction it records the run, holds the
  three coverage scopes verified through the head, closes the ledger for review as a restore does (admission closed,
  member credentials retired), records the security event `reanchor_held` with the record's digest, and records the
  witness. It holds no key and signs nothing. It is refused:
  - while a restore or another run holds the ledger (`recoveryHeld`), and when a fence keeps the copy from writing;
  - when a device's evidence after a release contained Core: the owner settles that first;
  - when the lost key is not Core's current key, when the new key is already in the history, and when the history
    holds 16 keys, the most a roster carries;
  - when the reserved epoch is one of the ledger's epochs, or a restore's reserved epoch, confirmed or not.

  Holding the same run again with the same keys and epoch changes nothing; another key or epoch under its identifier is
  refused.
- **While held**, the ledger opens with the run's new key, since the lost key is gone. Nothing is signed until the
  release, and Core serves the roster the lost key signed.
- **The review** is the restore's, with two differences. Its inventory may be confirmed empty, since the database it
  holds is the history. A copy in it is settled by its fence or by the owner's attestation that it stopped: a copy
  that holds only the lost key cannot extend the signed history. The witness's facts are reported as witnessed after
  the ledger's last entry. Deliveries, the witness and the devices' evidence settle as for a restore. Its reasons and
  refusals name the run as a re-anchor run (M3e6b2, below).
- **The release** needs the new key's private part (`signerUnavailable` otherwise, and nothing changes). In the
  transaction that confirms the run's epoch, it:
  1. reserves a position, where the lost key's validity ends and the new key's begins, without a continuity statement;
  2. starts the run's epoch at the next position with a roster and a recovery head that the new key signs, the roster
     keeping Core's origin, TLS pins, export key and members;
  3. signs the proof with the new key: where the lost key ends, the epoch the old history ended in, the digests of the
     last rosters the lost key signed (at most 1024, one per version up to the last), the new roster and the
     confirmation's exact head, and Core's trust update with the old lineage's newest eight continuity statements;
  4. verifies the proof from Core's own trust before the release, through the evaluator devices use, then stores it
     and records `reanchor_confirmed` with its SHA-256.

  The release's basis names the re-anchor, the lost key and the new key, the copies settled (or that the confirmed
  inventory names no other copy), the position the history was held through and the settlements.
- **The texts.** `CoreLedger.reanchorText(storage:device:)` gives the `lisa-reanchor:2:` text of the newest confirmed
  re-anchor for an active member of Core's current roster, from the stored proof. It is refused when Core was never
  re-anchored, before the run is confirmed, and for a device that is not an active member. The owner gives each device
  its own text out of band; it grants nothing at Core, where the device still needs the owner's reauthorization and a
  new credential (M3e5). `reanchorProof()` returns the newest proof's exact bytes, and `reanchors()`, on the ledger
  and its inspection, every run, newest first.
- **The current lineage.** From the confirmation on, Core's lineage starts at the newest re-anchor's key:
  - a trust update serves only the continuity statements after it, and one from an anchor before it is refused, since
    that anchor's holder re-anchors with the owner's text;
  - Core's own trust is established from that lineage;
  - a fence request, and so a tail, anchors at the lineage's first key;
  - a backup is signed by the current key and verifies from the lineage. From a key before the re-anchor it does not
    verify, since no statement introduces the new key, and the lost key signs none.

  A rotation after the re-anchor extends the lineage with a continuity statement, as before. A second re-anchor starts
  the lineage again at its own key, and its proof carries the statements of the lineage it ends; a device that missed
  the first re-anchor enrolls again.
- **The journal.** The next append after the release journals the re-anchor as its own event, `reanchor`, with the
  run's `restore` event, the epoch, the roster and the head, signed by the new key. A reader admits no key from the
  event, so an entry the new key signed verifies only from a signing-key history that holds the new key: Core's after
  the release, or a later backup's. A restore whose journal witnessed a re-anchor after its backup's cut holds it when
  its history records the same run, keys and position. A journal that begins after a re-anchor starts from the current
  lineage: its keys from the re-anchor's key on, and the continuity statements after it. An unwitnessed run's release
  begins a new journal, which names the old one, as an unwitnessed restore's does.
- **Since then.** M3e6b2 added the host's offline commands, below.

### Re-anchoring at the host (M3e6b2)

The owner re-anchors Core offline, through `lisa core` commands over the host's functions, and the owner's texts of
the review name a run as a re-anchor run. `HostCoreReanchor.swift` in `LisaHost` and `CoreReanchorCommand.swift` in
`LisaCLI` hold the run and the texts; the review's own files carry the run's wording. R2-DEC-38 records why each rule
was chosen, and `docs/OPERATIONS.md` ("Re-anchoring Core after a lost signing key (R2)") gives the owner's procedure.

- **The run** (`LisaHost.reanchorCore`, `lisa core reanchor --lost-key <key ID> [--unwitnessed]`) holds the data
  directory's lock, as the review's steps do: while a host runs it is refused, with code 4. It refuses a restore or a
  tail's install that has not finished, and a data directory without a Core dataset.
  - The configured signing key is the new key. The owner names the lost key, as 64 lower-case hexadecimal digits; the
    configured key named as lost is refused, since Core still holds its private part.
  - A review that holds Core refuses the run, naming it: "restore X" or "re-anchor run X".
  - When the ledger keeps an evidence journal and the owner did not choose `--unwitnessed`, `core.journalDirectory`
    must be configured and placed as Core checks it at its start, and the run reads the journal there
    (`CoreLedger.readReanchorWitness`). A journal it cannot read refuses the run, naming `--unwitnessed`. Otherwise
    the run records that nothing was read: by the owner's choice, or because the ledger keeps no journal.
  - `CoreLedger.holdReanchor` then holds the ledger under a fresh run identifier and reserved epoch (M3e6b1), with
    the ledger's own refusals. The summary (`CoreReanchorSummary`) gives the dataset and the run's review.
- **Each device's text** (`LisaHost.coreReanchorText`, `lisa core reanchor-text <installation>`) is read under the data
  directory's lock, through a connection that cannot write. The owner names the installation, and the host finds its
  device among the active members of Core's current roster and gives `CoreLedger.reanchorText` for it, with the run,
  its new key and the position from which that key signs (`CoreReanchorTextSummary`). An installation that is revoked
  or unknown is refused, as are a Core never re-anchored and a run not yet released. The installation's ID is read as
  `lisa core revoke` reads one.
- **The run's wording.** A review names itself (`CoreRecoveryReview.runName`: "restore X" or "re-anchor run X"), and
  so do the ledger's reasons and refusals that name a review, the host's messages, the reasons the settlement records
  on deliveries and reminders, and the texts of `lisa core recovery`, `lisa core status` and `lisa core reanchor`. A
  run's witness reports its facts after "the ledger's last entry", where a restore's reports them after "the backup's
  cut" (`CoreRestoreWitness.isReanchorRun`). A restore's texts are unchanged, byte for byte.
  - The listing's review carries `reanchor`: the lost key, the new key and, once the run is confirmed, the position
    from which the new key signs and when. The summaries of the witness, the devices, a fence request, an attestation
    and a reauthorization carry `reanchorRun`, as `GET /admin/core/status`'s `recovery` does
    (`CoreRecoveryHold.isReanchorRun`; "Core restores and the held host (M3e2b)", above).
  - Some texts still name a restore while a run holds Core: the answers to devices and to the v1 API, the owner
    administration's refusal of a revocation or a delegation, the review steps' refusal of a held ledger, the fence at
    a copy and the import of its tail, and the line of a contained Core (R2-DEC-38).
- **The settlement** treats a copy the owner attested stopped as settled for a run, as the ledger does (M3e6b1). For a
  restore an attestation still settles nothing.
- **The release** of a run with any configured key but the run's new key is refused before the release reads
  anything else, naming the lost key and the new key, and nothing changes.
- **A tail's install** carries the run's record, `ledger_reanchors`, with the review into the installed tail
  (`CoreLedger.carryReanchors`), so the installed history keeps the run, and its review goes on with the new key.
- **The host's start** with a configured key that is not Core's says that a key whose private part is lost for good
  is replaced only by re-anchoring Core, and names `lisa core reanchor --lost-key <key ID>`.
- **Since then.** M3e6c added the route that serves the proof and the device's client, below.

### Re-anchoring at the device (M3e6c)

Once the owner's review released a re-anchor run (M3e6b1, M3e6b2), a returning device takes Core's new key from the
owner's text and the proof the text names from Core, and then recovers as after a restore (M3e5).
`RecoveryRequests.swift` in `LisaCoreAPI` holds the route that serves the proof, `LedgerReanchor.swift` in
`LisaCoreLedger` the proof it serves, `RecoveryTransport.swift` in `LisaSyncProtocol` the route's request, and
`RecoveryLink.swift` and `DeviceRecovery.swift` in `LisaCoreLink` the device's side. R2-DEC-39 records why each rule
was chosen.

- **The route.** `POST /v2/recovery/reanchor` takes a `reanchor_proof_request` (`ReanchorProofRequest`), whose one
  field is the `installation`, of at most 1 KiB. It answers 200 with the exact bytes of the newest confirmed proof that
  a release stored, as Core answers every canonical document. It is a recovery route: it reads no bearer credential,
  is answered before the held gate, and judges the method, the client leaf, the body's bound and the query in that
  order before the body is read, as M3e5b's routes do. A refusal is logged at debug level with the route's name,
  `/recovery/reanchor`, and its code.
- **The ledger** (`CoreLedger.servedReanchorProof(_:transportLeaf:nowMilliseconds:)`) reads and changes nothing. It
  checks, in order:
  1. the leaf and the installation, as for a recovery challenge: Core's current roster must bind the leaf, unexpired,
     to an installation it holds (401 `unauthenticated`), and the installation must be revoked neither in Core's
     roster nor in a roster a device reported (403 `revoked`). They come first, so that a caller who is not a member
     learns nothing of Core's state;
  2. that no restore or run holds Core (503 `temporarily_unavailable`, with the hold's detail): a run's proof exists
     only once its release confirmed it;
  3. that a re-anchor was confirmed (400 `invalid_value`, "Core was never re-anchored: there is no proof to serve").

  Every member is served the same bytes: the proof names no device, and the owner's text binds it to one. No challenge
  is spent and nothing is recorded.
- **The link.** `HTTPRecoveryLink.reanchorProof(installation:)` posts the request as M3e5c's requests are posted. It
  returns the answer's exact bytes once the answer is 200, JSON and within the control bound, and decodes nothing:
  the engine checks the bytes against the text's length and SHA-256 before it reads them. A refusal or an unusable
  answer is read as for the other routes.
- **The pass.** `recover(engine:signer:lastTrust:transport:reanchor:)` takes the owner's text (`ReanchorStatement`)
  as the platform parsed it. Without a text, the pass is M3e5c's. With one:
  1. The text must name the membership's dataset and device (`mismatch`), before any request.
  2. The evidence challenge and the report are M3e5c's: a report, sent while held or after the release, carries
     `lastTrust`, the trust the device verified last, from the old lineage.
  3. Once the challenge says that the release took effect, and before Core's trust is installed:
     - when the trust the engine acts under already holds the text's key, nothing is asked: a pass installed it;
     - otherwise the pass asks for the proof. A refusal, a transport failure or an unusable answer ends the pass as
       M3e5c maps them (`waiting`, `revoked`, `awaitingOwner` or `refused`), and nothing is installed;
     - the engine re-anchors with the text and the proof (`SyncEngine.reanchorTrust`, M3e6a). A refusal ends the
       pass with `untrusted`, and nothing is installed.
  4. Core's trust from the challenge is then installed as M3e5c installs it, now verified from the new key, and the
     credential is replaced as M3e5c replaces it.
- **Where a pass stops.** `RecoveryPass.reanchorProof` carries the exact proof that the pass installed, whatever the
  pass then ends with, and is nil otherwise. The caller keeps it with the text, as it keeps the trust the pass gives.
- **Without the text,** a released run's trust is signed by the new key, which a device that holds only the old
  lineage cannot verify: the pass ends with `untrusted`, after the challenge and any report, before any credential is
  stored. A device learns of the re-anchor from the owner.
- **A device that missed a re-anchor** cannot verify a later one. Core serves only the newest proof, and each text
  names it: a second run's proof closes a key that only the first run's proof introduced. Such a device enrolls again
  (M3e6b1).

### Legacy children at Core (M3f1)

Core converts a frozen v1 request into schema-1 changes that the code deciding members' work decides (plan §5.2,
O-4). The request is a parent, its changes are legacy children, and Core's separate signed decision on each binds
what the present state determined for it. M3f1 is the format and the ledger; the converter's route families (M3f2,
M3f3) and v1 for legacy devices on the device listener (M3f4) follow; until M3f4 devices' v1 stayed closed
(R2-DEC-17). `LegacyConversion.swift` and `Purposes.swift` in `LisaSyncProtocol` hold the format, `MergeOperation.swift`
in `LisaMerge` the merge view, `LedgerLegacy.swift` and `LedgerDecision.swift` in `LisaCoreLedger` the ledger,
migration 17 in `LisaStore` its tables, and `DomainProjection.swift` in `LisaCoreDomain` the projection. R2-DEC-40
records why each rule was chosen.

- **The parent.** `LegacyParentKey` is the caller's scope (1–256 printable ASCII bytes: `owner`, `device:<id>`) and
  v1's request ID (8–128 ASCII letters, digits, `.`, `_`, `:` or `-`), as v1's replay keys them. Its digest names the
  parent within the dataset; children name the parent only by it, never by its scope.
- **Derivations.** Each is the digest of its own purpose label (separated as above) over its parts, each part
  preceded by its length as a 64-bit big-endian integer. Identifiers are the digest's first 16 bytes.

  | Value | Label | Parts |
  |---|---|---|
  | Parent digest | `lisa-legacy-parent-v1` | dataset, scope, request ID |
  | Legacy origin | `lisa-legacy-origin-v1` | dataset |
  | Writer incarnation | `lisa-legacy-incarnation-v1` | parent digest |
  | Operation ID | `lisa-legacy-operation-v1` | parent digest, route, ordinal (64-bit big-endian) |
  | Created item | `lisa-legacy-entity-v1` | parent digest, route, ordinal |

  The legacy origin is one per dataset and no roster names it, so no member's operation verifies under it. A
  created item's identifier is the digest's first 16 bytes written as a lower-case UUID, with the version (8) and
  the RFC 9562 variant set, as R1's identifiers are lower-case UUIDs. Nothing depends on the path, a clock or the
  present state: the same request gives the same identities in every copy of the dataset.
- **The child.** `legacy_child` (`LegacyChildBody`) is unsigned. Its fields: `protocol` (2), `schema` (1),
  `converter` (1), `dataset`, `origin`, `incarnation`, `sequence` (the ordinal, from 1), `operation_id`,
  `entity_type`, `verb`, `entity_id`, `payload` (only what the request determines), `payload_digest` (as an
  operation's), `parent`, `route` (a lower-case key of at most 64 bytes), `predecessor` (the previous child's
  operation and digest, absent exactly for the first), `precondition` (the revision the request expected, optional),
  `policy` (1, frozen) and `audit_ms` (0, "unknown time"). It carries no signature, observed versions, dependencies,
  time, key or recovery head. Its digest, under `lisa-legacy-child-v1`, is its replay identity.
  - Building one refuses a route that is not a key, an ordinal below 1, a predecessor present for the first child or
    absent for a later one, a type outside schema 1 or a conflict resolution, a payload that is not an object within
    the operation payload bound, and a negative precondition.
  - Decoding refuses another protocol (`unsupported_protocol`), schema or converter (`unsupported_schema`), policy or
    audit time (`invalid_value`), an identity that the dataset, parent, route and sequence do not derive
    (`binding_mismatch`), a payload digest that does not match (`digest_mismatch`), and bytes that are not the body's
    canonical form.
- **The resolution** (`LegacyResolution`) is what the present state or the decision time determined: `observed`, the
  versions of each field the child supersedes (at most 64 fields, sorted, each once), and `payload`, the members that
  depend on state or time. A type resolves only these: a reopen's `terminal`, a tag removal's `adds` and a capture's
  `captured_ms` (M3f3 adds the agenda's). None holds what the owner wrote, so a decision that outlives a deleted item
  holds none of its content.
- **The effective operation** is the child's payload with the resolution's members added. A member the type does not
  resolve, or one the child sets itself, is refused (`binding_mismatch`), and the two together must be a valid
  schema-1 payload, a preference naming its own key. The reducers see it with the child's identity, digest, type and
  entity, and the resolution's observed versions (`MergeOperation(legacyChild:resolution:)`), so canonical states
  name the child's operation and digest as for any operation.
- **The decision** (`legacy_decision`, `LegacyDecisionBody`, signed under `lisa-legacy-decision-v1`) binds the
  dataset, the epoch, the child's operation and digest (`child_digest`), the outcome, the position it takes, any
  conflicts and the rejection reason as a receipt does, the resolution, the decision time (`issued_ms`) and Core's
  current key (`key_id`).
- **In the ledger** (migration 17):
  - `ledger_legacy_parents` keeps, per parent digest, the scope, the request ID, the request's fingerprint (64
    lower-case hexadecimal digits), the route, the state (`converting`, `converted` or `answered`), the number of
    decided children, the last child, and v1's status and body once answered. The scope and request ID are unique
    together, and never leave Core.
  - `ledger_legacy_replies` lists the items each stored answer shows.
  - A child's row in `ledger_operations` holds its legacy dot, its digest, its body as `envelope`, its decision as
    `receipt` and Core's key as `signer_key_id`. Its origin tells it apart from members' operations.
- **One transaction per step** (`CoreLedger.legacyWrite(_:actor:nowMilliseconds:_:)`). It refuses while a restore or
  a run holds Core (`recoveryHeld`) and while admission is closed (`admissionClosed`), before its body runs. Its
  context (`LegacyWriteContext`) then:
  1. `begin(fingerprint:route:)` records the parent as `converting`, once: a recorded parent is refused;
  2. `decide(_:)` decides the next child: see below;
  3. `finish()` records it as `converted`;
  4. `answer(status:body:showing:)` records v1's status (100–599) and body with the items it shows, once converted.
     A body that shows a deleted item is not kept: only the status is.

  A parent left `converting` continues in a later transaction from its recorded progress. `legacyParent(_:)` reads a
  parent, also while admission is closed or a restore holds Core.
- **Deciding a child,** for the context's actor (`LedgerActor.legacyDevice(_:)` for a legacy device):
  1. the parent must be `converting`;
  2. it observes the one current version of each field the converter names; a conflicted field is refused
     (`conflicted`), since a v1 client never sees a conflict;
  3. the body is built with the next ordinal and the last child as predecessor, and the effective operation with the
     resolution; a format refusal is `invalid_operation: <detail>`;
  4. a member's operation that holds the derived identity is refused (`identity_conflict`);
  5. the child is reserved and decided by the code that decides members' work: the reducers, with a directory that
     reads legacy children through their decisions, and the domain effects asked with the actor;
  6. a rejection is refused with its code (`merge_refused`, `unresolved_reference`, `invalid_value` and the others),
     a child on a deleted item with `item_deleted`, and an outcome other than `accepted` with `conflicted`;
  7. the parent's progress is recorded with the decision.

  Refusals are `coreWriteRefused`. Any failure of `decide` ends the transaction: every later call of the context, and
  `legacyWrite` when its body returns, throws it again, so a refused child keeps nothing, even when the converter
  caught its refusal. To keep the children before a refused one, the converter converts them again in a new
  transaction, where they take the same identities and bytes.
- **Projection.** `CoreDomainEffects` gains `admits(_:actor:records:)` and `apply(_:actor:records:nowMilliseconds:)`.
  By default they forward a member's change to the existing methods and refuse a legacy device's, so a conformer
  written before legacy devices refuses them (`invalid_value`). The domain projection applies the same rules to both
  and attributes a legacy device's work to `.pairedDevice(<its v1 identifier>)` in Core's records and audit.
- **Members.** Members receive the decision records and states that name legacy children with the legacy dot, as for
  any operation. Their later work can name a legacy child (a reopen's terminals, a tag removal's additions), which the
  directory reads through the child's decision. A legacy child has no receipt: Core answers a member's lookup of one
  with `unknown`, and device evidence that claims a receipt for one with `conflict`.
- **Deletion.** A committed deletion of an item, and the owner's removal of a synced preference, clear the body of
  every stored answer that shows it and its reply rows; the status stays, so a retry is answered without converting
  the request again. A child decided on a deleted item keeps no body, as any operation (R2-DEC-10); its decision
  keeps its resolution, which holds no owner content.
- **Backups and restores.** The new tables are among the tables a backup's manifest digests, and legacy children's
  decisions among its decided operations, so backups and their verification change in content, not in form. A
  restore's release brings the tails back with their conversions (M3e3).

### Legacy route families at Core (M3f2)

In Core mode the router hands every change a paired device makes on a v1 route that R1 records for replay to Core's
converter, never to R1's services (plan §5.2, O-4). M3f2 converts tasks, ideas, captures and preferences; M3f3 adds
the agenda and notification actions, and M3f4 the device's own routes and v1 for legacy devices on the device
listener, which answered them `426` until then (R2-DEC-17). `LegacyConverter.swift` and
`LegacyRoutes.swift` in `LisaAPI` hold the converter and the routes, and `LegacyChildren.swift` in `LisaCoreDomain`
the children's builders. R2-DEC-41 records why each rule was chosen.

- **The parent.** The device's scope (`device:<id>`), its `Lisa-Request-ID`, which a change carries as in v1 (a
  missing or malformed one is `400`, recorded nowhere), and R1's fingerprint of the request (SHA-256 over the method,
  the path, the sorted query and the body). A request ID recorded with another fingerprint is `422 requestIDReused`.
  The owner's v1 keeps R1's replay records and Core's own writer (R2-DEC-12).
- **Routes and their children.** Each route has a discriminator, which its children's bodies and identities carry:
  - `POST /v1/tasks` (`v1_task_create`): `task.create`, whose ordinal 1 names the new task.
  - `PATCH /v1/tasks/{id}` (`v1_task_update`): a `task.update` with the correction's fields, then the status's
    children as Core's own writes make them: a `reopen` naming every effective terminal, then `complete`, `cancel`
    or `set_status`.
  - `PATCH /v1/ideas/{id}` (`v1_idea_update`): an `idea.update` with the edit's fields, an `add_tag` per tag the idea
    lacks and, per tag it should no longer have, `remove_tag`s naming its additions not yet removed, 64 each; then a
    `set_lifecycle`.
  - `POST /v1/captures` (`v1_capture`): `capture.create` (ordinal 1), with the capture's time in the resolution, and
    for an idea capture an `idea.create` (ordinal 2) linked to it.
  - `PATCH /v1/preferences` (`v1_preferences`): a `preference.set` per change, in the request's order.

  An update observes the fields it sets, and a status or lifecycle child its register, so a field in conflict refuses
  the child (M3f1). A field the request leaves out is not sent, and a child that would set nothing is not made.
- **Steps.** A request converts in one transaction, in the steps R1's own transactions took: a task's correction,
  then its transition; an idea's edit, then its lifecycle; each preference change. A step decides its children and
  writes what schema 1 cannot carry, or stops the request with v1's answer before deciding anything; the steps before
  it stay.
- **What stays at Core.** Schema 1 carries display texts, so a title or summary over its bound travels as its display
  prefix, and Core's record keeps R1's whole text, as for the owner's changes. A task's confirmation is not in schema
  1: Core's record takes it with R1's `ownerCorrected` mark and change sequence, and its follow-up (replanning,
  reminders) is recorded with the transaction (`LegacyWriteContext.followUp(_:)`). A capture keeps R1's request ID, so
  R1's deduplication finds it: a capture request under the key of an earlier capture of the device is answered `200`
  with that capture, `created` false. An idea capture's idea keeps the whole captured text as its summary. R1's audit
  records are written with the device as actor.
- **R1's checks, in R1's order.** A malformed or oversized body and a failed validation answer as in R1 (`400`,
  `413`). A missing item is `404` and a stale `expectedRevision` `409` with `currentRevision`, both before any child.
  A refused transition is `409` and keeps the correction before it. A preferences request has 1 to 50 changes;
  removing a value and confirming an inferred one are the owner's, on the host (`403`), as is changing a
  Core-administered key (`403`); an unknown key or a value its preference does not accept is `400`; a stale revision
  is `409`.
- **Core's refusals.** A child Core refuses ends the transaction. The request is converted again with the steps
  before the refusing one, which take the same identities and bytes, and the refusal's answer is recorded with them:
  - `item_deleted`: `404`, "the <item> was deleted";
  - `invalid_value` on a preference: `403`, the delivery-channel rule (a device may not turn on a channel the host
    turned off);
  - `conflicted`: `426` with code `forbidden` and `lisaCode` `upgrade_required`, since a v1 client cannot resolve a
    conflict;
  - `identity_conflict`, `oversized` and `invalid_operation: …`: integrity failures, answered `500` and recorded
    nowhere;
  - any other: `426` `upgrade_required`.
- **Answers.** After a conversion Core's follow-up work runs, then v1's answer is rendered from Core's records and
  recorded with the items it shows, in a second transaction: the task or idea as stored, the capture with `created`,
  or the preference list. A preferences answer keeps no body: it shows Core-administered values, which no deletion
  tracks, so a retry renders the current list.
- **Retries.** A retry gets the recorded answer, marked `Lisa-Replayed: true`. When a deletion cleared its body, it
  gets `404` "the <item> was deleted", except a capture's retry, which shows the capture while it exists: the
  request's own (`201`, `created` true) or, when R1's deduplication answered, R1's earlier capture under the request's
  key (`200`, `created` false). A request converted and not yet answered is answered without converting again; one
  still converting is `500`.
- **What is not converted.** Since M3f4 every change that R1 records for replay is converted. One on a route
  without a family would answer `426` `upgrade_required`, recorded nowhere, as the routes that M3f3 and
  M3f4 convert did until then. While Core takes no changes (admission closed, a hold, no signer), a
  change is `503` `unavailable` with `retryAfterSeconds` 5, recorded nowhere. A second request under a
  request ID still being processed is `503` with `retryAfterSeconds` 1.

### Legacy agenda families at Core (M3f3a)

M3f3a converts a paired device's agenda actions on v1 (plan blocks, reminders, notifications and event proposals) and
its notification receipts, through the converter of M3f2 with its parent, steps, refusals and retries (plan §5.2,
O-4). An agenda action's children are schema 1's agenda verbs. Core's projection makes their effects and audits them
with the device as actor, as for a member's actions (M3b2), and the converter writes only what schema 1 cannot carry.
Brief regeneration and captured-page retrieval follow in M3f3b, and the device's push, status, preference and removal
routes in M3f4; until then they answered `426` `upgrade_required`. R2-DEC-42 records why each rule was chosen.

- **Routes and their children.**
  - `POST /v1/plans/{plan}/blocks/{block}/actions` (`v1_plan_block`): one planning child of the block's work, with
    the verb of the request's action: `accept`, `lock`, `reject`, `complete`, `defer_block`, or `adjust` for a move,
    whose payload holds the new placement as `change`. Its entity is the block's identifier and its precondition the
    plan's revision; it observes the work's register for the plan's date and the block (`intent`).
  - `POST /v1/reminders/{id}/actions` (`v1_reminder`): the occurrence's `acknowledge`, `dismiss` or `snooze`, with
    the request's `expectedRevision` as its precondition when it names one. A completion is an `acknowledge`, then,
    for a task reminder whose task is active, the task's completion children as in M3f2.
  - `POST /v1/notifications/{id}/actions` (`v1_notification`): for a reminder's notification, the reminder's
    children as above, without a precondition; for any other notification, no child.
  - `POST /v1/event-proposals/{id}/actions` (`v1_proposal`): `proposal.dismiss` for a dismissal and
    `proposal.accept` for `reportAdded` and `confirmMatch`, with the request's `expectedRevision` as the payload's
    `revision` and as the precondition, observing the proposal's `decision`.
  - `POST /v1/devices/current/notification-receipts` (`v1_notification_receipts`): no child.
- **Core's resolution.** A v1 request names only its record and what to do. Every fact the child's action reviews is
  Core's at the decision and is in the decision's resolution (M3f1), so the child binds nothing the device did not see:
  - a planning child: `work` (type, identifier, and the revision of Core's record), `plan` (block, plan, producer
    `core`, revision, and the plan review digest as `proposal_digest`), `inputs` (the plan's revision as checkpoint,
    the suggestion fingerprint of the work's agreed planning facts, and the plan review digest as `versions_digest`),
    `observed` (the register's candidates, at most 32, with their digests, and the block's state), `original` (the
    block's interval), `planning_date`, `zone`, and `segment` (the block's identifier as its lineage, and the block's
    whole minutes, 1 to 1440);
  - a reminder child: its `occurrence`, and for a snooze `until_ms`, the decision time plus the owner's effective
    snooze minutes;
  - a proposal child: the review `digest` of Core's proposal (`lisa-proposal-review-v1`).

  The plan review digest (`lisa-legacy-plan-review-v1`) is over `{"plan_id", "revision"}`: Core's stored plan at the
  revision the request named, which is all a v1 device reviewed. The owner's effective settings are the host's
  configured ones with Core's preferences over them, read in the conversion's transaction.
- **One block, one register.** The segment makes each block its own part of its work's register, so an action on one
  block of a split task never releases another. The ledger reads the register through a first view of the child, as
  the reducer keeps it. A register with more than one candidate is a dispute that waits for the owner (M3b2), not a
  conflict record: an action on its block is refused `conflicted`, `426`.
- **R1's checks, in R1's order,** with R1's texts, before any child:
  - a block: a move needs `start` and `end`, which no other action takes (`400`); the plan (`404`), its revision
    (`409` with `currentRevision`), the block (`404`), a calendar event's block (`403`); then a move's rules over
    Core's plan and calendar and the owner's effective settings, each `400`: the owner's zone, a day that has passed,
    whole minutes, an end after the start, the plan's day, a busy calendar event, a held block, a completed block. A
    deletion removes the item's blocks from every stored plan (R2-DEC-46), so an action on one of them meets these
    checks: `409` for the plan's revision the device read, then `404` for the block. A stored block of work Core
    does not hold is `404` "the task was deleted" (or idea), and a block whose identifiers schema 1 cannot carry is
    `426`;
  - a reminder: the reminder (`404`), its revision (`409`), a finished reminder (`409`, R1's invalid transition); an
    occurrence key over 128 bytes is `426`;
  - a notification: the notification (`404`), and for another subject an action other than an acknowledgement or a
    dismissal (`403`, R1's text);
  - receipts: at most 200 identifiers (`400`);
  - a proposal: `confirmMatch` needs `occurrenceID` (`400`), and a correction is `426`, since schema 1 has none; then
    the proposal (`404`), its revision (`409`), the confirmed occurrence (`404`), and R1's transition rules (`409`).
- **What stays at Core.**
  - A completed reminder keeps R1's `completed` state in Core's record, audited `reminder.complete`; its occurrence
    is closed as acknowledged. A refused task completion keeps the reminder's action.
  - A confirmed match keeps R1's match with the occurrence in Core's record after the child's acceptance, audited
    `proposal.reviewed`, since calendar occurrences never leave Core. A match already recorded changes nothing.
  - A notification action records the device's receipt first, and keeps it when the action is refused. Another
    subject's acknowledgement or dismissal resolves it with R1's audit (`notification.acknowledged`, its category).
  - A batch of receipts confirms this device's deliveries of the named notifications in one transaction, so a retry
    never finds part of it recorded.
- **Answers and retries.** After the follow-ups (replanning, reminders), v1's answer is rendered from Core's records:
  the plan's rundown, the reminder, the notification result with the reminder after the action, the event proposal,
  or `204` without a body for receipts. An agenda answer shows calendar events and event proposals, whose deletions at
  Core clear no recorded answer, so it is not recorded: a retry renders the current one, or `404` "the <item> was
  deleted" once the record is gone, and receipts answer `204` again. Refusals are recorded and replayed.
- **Effects at Core** are those of a member's actions (M3b2). An action on a current plan plans the day again, so a
  rejected block leaves the plan, remembered when no planning fact is in conflict, and a deferred block returns as a
  suggestion. A dispute returns its held blocks to suggestions. A completed block never completes its task. An idea's
  accepted block schedules the idea, and its completion marks it explored.

### Legacy jobs at Core (M3f3b)

M3f3b runs a paired device's brief regeneration and captured-page retrieval on v1 as Core's guarded jobs, through the
converter of M3f2 with its parent, refusals and retries (plan §5.2, O-4: "Guarded Core jobs with replay identity and
send uncertainty. One daily identity."). Neither writes a record that replicates: briefs, news items, evidence, raw
pages and audit records are Core's own. Each request is a parent without children, run by R1's rules at Core with the
device as principal and R1's audit by the device. `LegacyJobs.swift` in `LisaAPI` holds the jobs. The device's push,
status, preference and removal routes follow in M3f4, and until then answered `426` `upgrade_required`. R2-DEC-43
records why each rule was chosen.

- **Brief regeneration** (`POST /v1/briefs/regenerate`, `v1_brief_regenerate`).
  - R1's checks: a body over the API's limit is `413`, and a `date` that is not a local date is `400`, both
    recorded. A body that does not decode is ignored, as R1 ignores it; the day is then the owner's local date.
  - In the conversion's transaction, R1's template composer composes the day's brief from Core's records with the
    owner's effective settings (M3f3a), and stores it as the next version of the day's one brief, one per local date
    and zone. It sends nothing, so the brief and the request's answer commit together.
  - The answer is R1's brief, `200`. Only the brief's identifier is recorded: a retry renders that brief as Core
    holds it then, whatever the owner's zone and day are then, or `404` "the brief was deleted".
  - A composition that fails keeps nothing of the transaction. R1's failure is then recorded on the day's brief, its
    last good content kept, and the failure is answered as R1 answers it (`500` for a record that cannot be read),
    recorded nowhere, so a retry composes again.
- **Captured-page retrieval** (`POST /v1/captures/{id}/retrieve`, `v1_capture_retrieve`).
  - R1's checks, in R1's order, in one transaction: a body over the API's limit (`413`, recorded); a host that
    cannot read links (`503`, not recorded); the capture (`404`, recorded); a capture whose link is never read (an
    idea, a text, an Apple News share, one the owner did not make), an item that is gone (`409`, recorded); the page
    service's claim on the item, which the owner's reads share (`503` with `retryAfterSeconds` 5, not recorded); a
    page already read (`409`, recorded).
  - The transaction that passes them records the attempt: the parent is committed `converting`, without children,
    before the site is asked.
  - The page is read outside any transaction, under the claim, by the host's reader (R1's one request, within 20
    seconds). Then one transaction keeps it by R1's rules (the item's text, title and address, its evidence and R1's
    audit by the device, after checking again that the page was not read meanwhile) and records the answer `200`.
    The raw page is written first, and removed again when that transaction fails or R1's check refuses the page
    (`409` or `404`, recorded).
  - A lasting failure is R1's outcome: R1's audit by the device and `200` with the failure, recorded; the item stays
    unread. A temporary failure (R1's retryable classes) is audited as in R1 and withdraws the attempt: the
    `converting` parent without children is removed. The answer is R1's `503` with the site's wait, counted from
    the time of the failure, and a retry reads again, as R1 never records its `503`.
  - The recorded answer is the outcome's facts, never the page: the characters kept, whether the text was cut, and
    a failure's class and summary. A retry renders them over the capture and its item as Core holds them then, or
    `404` "the capture was deleted" or "the news item was deleted".
- **Send uncertainty.** A retrieval found `converting` while no attempt reads for it (Core stopped, or could not keep
  what it read, between the attempt's record and its answer) may have asked the site already. Core never reads the
  page again for that request: it records and answers `409` `conflict`, from a template, marked `Lisa-Replayed`, as
  the earlier attempt's outcome. Asking again, under a new request ID, is the new attempt. While an attempt reads,
  the same request ID is `503` with `retryAfterSeconds` 1, from the router's guard of requests in progress.
- **Never left converted.** A regeneration or retrieval records its answer with its last transaction. A parent of
  either found `converted` is `500` and stays as it is.

### v1 for legacy devices (M3f4)

In Core mode the listener for devices serves v1 to apps paired by R1's pairing, as an R1 host serves it, and every
change such an app makes reaches Core's records only through the converter of M3f2 (plan §5.2, O-4: "No v1 request
bypasses R2 admission"). M3f4 converts the last of the changes that R1 records for replay, the device's own
registration. The host builds Core's API with `legacy: "open"`, which `/v2/capabilities` reports, and no setting
closes v1 (R2-DEC-17). `DeviceService.swift` in `LisaDevices` gives the registration's steps, `LegacyRoutes.swift` in
`LisaAPI` holds their families, and `HostAPIServer.swift` and `HostCore.swift` in `LisaHost` open the listener.
R2-DEC-44 records why each rule was chosen.

- **The listener.** `/v2` stays Core's member API. Every other request goes to v1's router, as on an R1 host: R1's
  credential, rate limit and checks, R1's handlers for reads, and the converter for a paired device's changes.
  - An unknown route is v1's typed `404`, before any credential is checked. So is `/admin/core`, which only the owner
    listener serves.
  - While a restore holds Core, v1 answers only `GET /v1/health` on this listener as on the owner listener, and every
    other v1 request `503` (M3e2b).
- **Separate authority.** A legacy device is not a member.
  - v1 takes only R1's device credentials: a member's credential is `401` there, and a client certificate grants
    nothing. `/v2` takes no v1 credential (`401`).
  - A legacy device has no roster entry, transport leaf, member credential or capability, and nothing it does on v1
    changes the roster.
- **Pairing** (`POST /v1/devices/pair`) is R1's: the owner's one-time code, which only the owner creates, R1's checks,
  and a credential returned once and recorded nowhere. It makes an R1 registration, one of Core's own records, which
  does not replicate.
  - Core writes its own records while admission is closed, so the pairing asks first: while admission is closed it is
    `503` `unavailable` with `retryAfterSeconds` 5, before the code is checked. The code is neither spent nor counted
    as a failed attempt. Pairing codes live only in the running host's memory (`DeviceService`), and admission opens
    only while no host runs (`lisa core admission open`), so no code outlives a closed admission: once admission is
    open, the owner creates a new code. R2-DEC-46 corrects R2-DEC-44, which said the code pairs once admission opens.
- **The device's own registration.** Four families convert it, each a parent without children: a registration, its
  deliveries and R1's audit records are Core's own, which schema 1 does not carry. Each is one step in the
  conversion's transaction, made of R1's own steps (`DeviceService`'s, which R1's services run in their own
  transactions), with R1's checks in R1's order, R1's answers and R1's audit by the device.
  - `PUT /v1/devices/current/push-registration` (`v1_push_registration`): the environment's name and the token's form
    (`400`), the app identifier and the environment that the host's `notifications.apns` allows (`403`), then the
    registration: present (`404`), not removed, and of the app the identifier names (`403`).
  - `PUT /v1/devices/current/notification-status` (`v1_notification_status`): the authorization's name and at most
    20 settings (`400`), then the registration (`404`). An audit record is written only when the authorization
    changed, as in R1.
  - `PATCH /v1/devices/current/notification-preferences` (`v1_device_preferences`): the registration (`404`), the
    categories' names (`400` "unknown notification category", without the name sent), then the revision the app read
    (`409` with `currentRevision`).
  - `DELETE /v1/devices/{id}` (`v1_device_remove`): a device removes only itself, `403` for another before anything
    is read; removing another device stays the owner's. The registration is revoked and its pending deliveries are
    cancelled in one transaction, so its credential stops at once and a retry is `401`.
- **Answers and retries.** A success renders R1's answer from Core's records: the device (`200`, `isCurrent` true) or
  its preferences (`200`). The answer is recorded with its body, which shows only the device's own registration, and
  a retry gets it again, marked `Lisa-Replayed`. A refusal that R1 records (`400`, `403`, `404`, `409`) is recorded;
  any other failure, such as the device removed meanwhile (`401`), keeps nothing and is recorded nowhere. Two
  refusals come from templates where R1 repeats the app identifier sent: "the app identifier is not configured for
  notifications" and "the app identifier is not the identifier of the paired app", both `403`.
- **While Core takes no changes** (admission closed, a hold, no signer), a change is `503` `unavailable` with
  `retryAfterSeconds` 5 and `Retry-After: 5`, recorded nowhere, as every converted change is (M3f2). Reads are still
  served, as `/v2` serves them (R2-DEC-15): a rundown or a brief that plans or composes the day writes only Core's
  own records.
- **R1's client.** R1's `LisaClient` runs unchanged against Core over TLS: it pairs, reads, registers and removes its
  device, and flushes its offline queue through the converter. A `409` is the queue's conflict, and a `426`
  `upgrade_required` or a `403` a failure kept for the owner. A `503` while admission is closed, or a `401` once the
  owner removed the device, leaves the change pending.
- **Not yet.** A legacy device becomes a member only through the legacy link at enrollment (M9), which also moves an
  updated app's registration and reports to `/v2` (plan §5.2: "Upgraded devices use v2 for registration/reporting").
  Until then no legacy device is a member, and no name a legacy device chose enters the roster.

### Raw cleanup after a committed deletion (M3g)

Once a deletion is committed, the item's content leaves the files of devices' replicas and of Core, not only their
views (plan §3.4: "Bound physical cleanup, use secure deletion and WAL checkpoint/truncation with reader monitoring.
Distinguish logical suppression, raw cleanup and storage outside Lisa's control"). `ReplicaCleanup.swift` and
schema 2 in `LisaReplicaStore` do it on a replica, `SyncEngineReconcile.swift` in `LisaSyncEngine` runs it,
`LedgerMaintenance.swift` in `LisaCoreLedger` and `HostCore.swift` in `LisaHost` do it at Core, and
`OwnerReplays.swift` in `LisaAPI` covers the owner's recorded v1 answers. `SQLiteCheckpoint.swift` in `LisaSQLite`
gives both their bounded checkpoint. R2-DEC-45 records why each rule was chosen. Since M3h, `DomainProjection.swift`
in `LisaCoreDomain` and `DeletionService.swift` in `LisaOwnerData` also remove a deleted item from stored plans
(R2-DEC-46).

- **Three stages.** Logical suppression comes first and stays (M2): a verified tombstone hides the item at once and
  for good. Raw cleanup then removes the item's content from the database and its write-ahead log, in bounded steps.
  Storage outside Lisa's control is beyond both: backups taken before the deletion, devices not yet synchronized,
  exports, and what the file system or the storage device keeps of freed pages. No retroactive erasure is promised.
- **The replica's schema 2.** A replica at schema 1 migrates in one transaction when it opens: `operations` gains
  `retired_ms`, and `recoverable_edits` keeps the owner's recoverable edits. A new replica is created at schema 2.
  Any other version is still refused.
- **Retiring envelopes.** `cleanUpDeletions` retires, in one transaction of at most `maximumOperations` (256 by
  default), the signed envelopes of work, other than a delete, on items whose deletion this replica holds as
  committed. The row stays with its identity, digest, dependencies and decision, so a copy delivered again stays a
  duplicate; its signed bytes become empty and `retired_ms` records when. A delete keeps its envelope: it holds no
  content, and holds and relay need it. The same pass removes, within the bound, any base of such an item left in a
  generation, and reports whether work remains.
- **Recoverable edits.** In the same transaction, an envelope that holds the owner's edit left without effect is
  copied to `recoverable_edits` first: local work, other than a delete, that Core never decided, rejected, or decided
  only after the deletion took the item. The copy keeps the entity, the verb, the payload as signed, the deletion and
  when the edit was saved and kept. Work received from other devices is not kept, since its origin keeps its own, and
  work that took effect went with the item. Recoverable edits stay on the device: they are never indexed, projected
  or sent. They stay until the owner discards one (`discardRecoverableEdit`), whose content then leaves the files as
  cleanup's does. `recoverableEdits(limit:)` lists them oldest set aside first, and those set aside together in the
  order of their operation identifiers. Their screen is M5's.
- **What a tombstone covers is not stored again.** Installing a tombstone removes the item's base from every
  generation, a staging one included. A state of the item, such as one on a snapshot page cut before the deletion,
  is not kept. Work received for the item after the deletion is stored without its content, already retired.
- **Readers.** A retired envelope is never read: `signedOperation` returns nothing for it, and the view, the
  references the view follows, travel to peers and submission to Core all skip retired rows. Work retired before
  Core received it is therefore never sent: work of another item that depends on it waits at Core as on any
  dependency Core lacks. Lisa's engine makes such a dependency only when an intent names one.
- **The search index.** The replica's full-text index uses FTS5 `secure-delete` where the library has it, so a
  deleted row's terms leave the index at the deletion. The store asks for the option when it creates or migrates a
  replica, and at every later open while the library has refused it. A library without the option refuses it with
  SQLite's generic error; any other failure propagates. While the option is off, each deletion that removes index
  rows makes an `optimize` due, which the next storage step runs. A migrated replica has one due for the rows
  deleted under schema 1.
- **The first secure delete commits with the option.** The transaction that turns the option on also adds and
  deletes a throwaway row, so the index's first secure delete commits there. On SQLite 3.46.1, a first secure delete
  in a transaction that rolls back left the connection's later deletes in secure-delete's layout under the index's
  earlier format version, which SQLite's integrity check reports as a malformed index.
- **Truncating checkpoints with reader monitoring.** Every step that removes content marks a truncating checkpoint
  due. `maintainStorage` runs the due `optimize`, then `PRAGMA wal_checkpoint(TRUNCATE)`, which waits at most
  `waitMilliseconds` (100 by default) for readers and writers on other connections instead of the connection's busy
  timeout, which it then restores. Once the checkpoint completes, the marks clear. While readers block it, it stays
  due: the replica records when they first blocked it and how many steps they have, and a later step tries again. A
  reader can delay the truncation, not cancel it.
- **The engine.** After installing and releasing, `reconcile` runs at most `cleanupPasses` (4) passes of
  `cleanupBatch` (256), yielding between them, and once no envelope or base of a deleted item remains, the storage
  step, waiting at most `checkpointWaitMilliseconds` (100). Its report counts the envelopes retired and the edits
  kept, and says when readers kept the checkpoint from completing. Passes left over set `remainingWork`.
- **Where a deletion stands.** `deletionState(of:)` answers:
  - `held`: a verified delete holds the item, and the deletion may still be undone;
  - `suppressed`: the deletion is committed, and some of the item's content may still be in the replica's files;
  - `cleaned`: the deletion is committed, and no envelope, base, view, index row or log page of the item remains in
    the replica's files, apart from recoverable edits the owner keeps. Copies outside the replica are not covered.

  `rawCleanupStatus()` gives the pending envelopes and bases, whether a checkpoint or an `optimize` is due, since
  when and how often readers blocked the checkpoint, how deleted terms leave the index, and how many recoverable
  edits are kept.
- **Core.** Core's deciding transaction clears a deleted item from the ledger's tables (M3a), and `secure_delete`
  zeroes what it frees once the pages reach the database file. The host truncates Core's write-ahead log after every
  cycle in which the ledger changed since the log was last truncated, waiting at most 100 ms for readers. A blocked
  truncation is the cycle's problem, "a reader keeps Core's write-ahead log from being truncated, so it may still hold
  what deletions freed; the next cycle tries again", and nothing of an item is logged. While nothing changed, no
  truncation is tried. A held host runs no cycle.
- **Stored plans (M3h).** Core's projection of a committed deletion of a task or an idea removes its record, drops
  it from stored briefs, as R1's deletion does, and drops it from every stored plan of any date: the blocks,
  unscheduled entries and remembered rejections that cite it, and every change note and warning that quotes, in
  quotation marks, the title of an entry dropped there or the item's title at its deletion. The replanning that
  follows then compares with the plan without the item, so it writes no note naming it. Notes name no item: one that
  quotes the item under an earlier title, in a plan that holds no entry of it, stays, and one that quotes another
  item of exactly the same title goes too. R1's deletion does the same, for a capture's idea too. Until M3h a deleted
  task's title stayed in Core's day plan, in the note its replanning wrote ("… no longer fits and is listed as
  unscheduled"), which v1 serves in the rundown's `changes`.
- **The owner's recorded v1 answers.** In Core mode R1's router still records the owner's answers to v1 changes for
  replay, for `api.idempotencyRetentionDays` (30 by default).
  - An answer shows an item when it is a success (`2xx`) whose body names the item's identifier whole: R1's
    identifiers are lower-case UUIDs, so a run of 36 such characters that no other letter, digit or hyphen adjoins.
    Every entity type is checked. R1 and the converter give every item they create such an identifier, as does
    `EntityReference.random()`. An identifier of another shape, which only another client gives an item it creates
    over `/v2`, is not looked for: an answer showing such an item keeps its body until it expires, and a retry
    replays it.
  - An answer that shows an item Core holds as deleted is not replayed: a retry is answered `404` "the item was
    deleted", marked `Lisa-Replayed`, never with the recorded body and never with an empty success.
  - In the first cycle after the host starts, and after each newer deletion, the host rewrites such recorded answers
    to that answer, 256 per transaction, keeping each record's key, fingerprint and expiry, so a retry is still
    answered without being applied again.
  - A record that changed after the rewrite read it is skipped, and a request that raced the deletion can record an
    answer after the rewrite. Such a record is answered as deleted, and is rewritten after the next deletion or start
    of the host, or expires with its retention.
  - In R1 mode nothing changes.

## Verification

- **M2.**
  - Scratch suites under `.tmp/r2/20261224-m2/` exercise the reducers, the replica and the engine on real SQLite
    files, including process kills and simulated Core and peer links. A signed simulated Core uses the production
    trust code.
  - The owner harness adds the `M2-REPLICAS` session, which `Harness/README.md` describes.
- **M3.** Scratch suites under `.tmp/r2/20261224-m3/` run the following, on real Core databases:
  - the 32 M2 engine scenarios against the durable Core ledger in place of the simulated Core, plus a preference
    removal that reaches real member replicas;
  - 41 ledger tests, six of them of member authentication and checkpoints (M3c1);
  - six tests of client leaves on the TLS listener, with certificates made by OpenSSL and the OpenSSL and curl
    command-line clients (M3c2);
  - 18 tests of Core's `/v2` member API (M3c3);
  - 19 tests of devices' link to Core: real engines and replicas through Core's API over loopback TLS, with curl as
    the device's TLS client, and the link's own checks of answers in process (M3c4);
  - 35 tests of Core mode in the host (M3c5a). Hosts open from configuration files through Lisa's own loader and
    serve on loopback TLS; devices use the HTTPS link over curl, and the owner uses the CLI's loopback transport.
    Devices are admitted directly in the ledger, because enrollment arrives in M3d;
  - 35 tests of Core's administration (M3c5b): on the owner listener over curl, through the host's in-process
    transports, through read-only inspection of stopped hosts, and end to end through the `lisa` executable. Those
    run offline and against `lisa serve` as a separate process, including one killed mid-run, and revoke
    installation IDs that begin with dashes;
  - 29 tests of first-bootstrap enrollment in the ledger (M3d1): invitations, challenges, every proof check and its
    counting, admission and its uncounted refusals, identical retry and the purge, queries, the transport documents'
    codecs, and ten rounds each of concurrent requests and of a cancellation racing the consumption;
  - 14 tests (15 cases) of the enrollment routes (M3d2). In process: every route, its order of checks and refusals,
    the certificate's presence, start, end and digest, and the routes' names in logs. Over real TLS on the host,
    with certificates made by OpenSSL and curl as the client: an enrollment followed by the new member's trust fetch,
    the refusals, and certificates dated ahead of Core's clock;
  - 20 tests of the owner's invitations and the never-seen review (M3d3):
    - in the ledger: first sightings, with 20 rounds of concurrent first authentications and a second connection
      that holds SQLite's write lock; cancellations, with 30 rounds of concurrent ones; and schema 9's backfill;
    - over the administration API: the routes and their refusals and bounds, each state of an invitation, and the
      review;
    - in the host: its transports, and the deadlines of each cycle, including a cycle whose deadline step fails;
    - on the owner listener over curl, with a device synchronized over TLS and one never seen;
    - through the `lisa` executable, offline and against `lisa serve`. No file in the data directory holds an owner
      text or its token afterwards;
  - 40 tests of the device enrollment client (M3d4):
    - in process, against Core's production `/v2` API over real Core databases: pairing; the checks before any byte;
      untrusted challenges and query challenges; lost answers and identical retries; unusable, cross-bound and
      contradicted results, and results that name another roster or epoch; crashes around publication and before
      submission; cancellation in each phase and while Core is unreachable; the owner's cancellation, invalidation
      and expiry; the recovery windows; a full roster; certificates that start ahead of Core's clock, have expired or
      stay valid too long; a rotation of Core's key while a request waits, and a result signed before a rotation and
      recovered after it; a revocation before pairing; another request for the same invitation; Core's descriptor
      changing; closed admission; late queries; overlapping calls; and the records' bounds, round trips and
      redaction;
    - over loopback TLS on a host in Core mode, with certificates made by OpenSSL and curl as the device's TLS
      client: two devices pair from owner texts that the owner listener created, Core sees them, and they synchronize
      a task. No file in the data directory and no stored record holds an owner text or its token. A wrong pin sends
      nothing;
    - against `lisa serve` running as its own process: a device enrolls over TLS with the owner text that
      `lisa core invite` printed, and `lisa core devices` then lists it active and seen, its invitation used without a
      failure. Neither the data directory, the server's output nor the device's records hold the owner text or its
      token;
  - 54 tests of introductions in the ledger (M3d5a, M3d5b), with pairings built from the production pairing types:
    - consumption under delegation and waiting for the owner, with either party as the presenter;
    - identical retries, after the deadline, a rotation of Core's key and reopening, until the purge;
    - authenticity failures that create nothing, and each binding failure with its count, its code and the earliest
      deadline;
    - the presenter's leaves, the uncounted refusals and the presenter's quota at the end of its window;
    - the owner's decisions and every recheck at approval, including a new epoch, a capacity that leaves the attempt
      waiting and the deadline's boundary;
    - revocation, withdrawal before and after arrival, and delegation;
    - the candidate's queries, also for a session without a request;
    - restart, expiry, listing and the schema's invariants;
    - races of an approval with a revocation, a cancellation or a rejection, of different and of identical requests,
      and of a delegated request with a withdrawal or a revocation;
    - names that break a line, at admission and at approval, and the owner's read of one attempt (M3d5b);
  - 17 tests of introductions on Core's routes and in the owner's administration (M3d5b):
    - in process, over Core's member API and the administration API on real Core databases: 202 and 200, refusals
      that record nothing, the candidate's queries and cancellation, the presenter's withdrawal with its strict reading
      and quota, the listing and review, decisions and their refusals (a full roster, closed admission, a recheck that
      fails, a revoked presenter, stale and repeated decisions, malformed targets and bodies), delegation, and six
      rounds of concurrent decisions;
    - through the `lisa` executable, offline on a prepared data directory and against `lisa serve` as a separate
      process: the listing, which changes no byte while no host runs, the printed commands, the command line's
      refusals, the status line, and delegation, with a presenter whose installation ID begins with `-`; and,
      offline, introductions that waited past their expiry, which read as expired, with no review or commands, and
      which the status does not count;
  - 34 tests of the candidate's and the presenter's introduction clients (M3d5c):
    - in process, against Core's production device and owner APIs, through transports that inject faults and record
      every request;
    - over loopback TLS against a host in Core mode, with curl presenting device certificates made by OpenSSL;
    - against `lisa serve` running as its own process, with the owner's `lisa core` commands;
  - 45 tests of Core backups (M3e1):
    - backups of real Core databases and their verification from an anchor;
    - forgeries signed by Core's own key, one for each misstated field;
    - table digests and lineages checked against values that a Python script computed from the documented encoding;
    - output paths that reach the data directory through symbolic links or `..`;
    - `lisa core backup` and `lisa core verify-backup` through the `lisa` executable;
  - 19 tests of restores held for review (M3e2a):
    - holds of copies of real signed backups, including one that the M3e1 build wrote at schema 10, with a tampered
      copy for each part of the cut;
    - every gate while held, and again after a release that the tests write in SQL in place of M3e3's review;
    - Core's device API and the owner's administration over a held ledger;
    - `lisa core status` through the `lisa` executable;
  - 33 tests of Core restores and the held host (M3e2b):
    - restores of real signed backups into empty data directories and over the backup's dataset, including a
      database with the log a stopped writer left, and a backup that the M3e1 build wrote at schema 10;
    - every refused target, anchor and signer, with the data directory unchanged;
    - the record at each stage, written as a stopped run leaves it, then resumed, stopped again on a taken name, or
      abandoned;
    - unreadable records, and everything a record refuses;
    - the verified copy over changed backups;
    - a host opened on a held Core: nothing published, the runtime paused, v1 closed but for the health check, imports,
      local installations and follow-ups held, and a normal start after a release that the tests write in SQL;
    - `lisa core restore` through the `lisa` executable;
  - 36 tests of the review that releases a restore, in the ledger (M3e3a):
    - an original Core that kept writing after its backup, a stale copy and the restored Core, over databases the
      production ledger wrote: copies fenced in their own ledgers, and their tails verified, then installed, settled
      as prefixes or refused as competing;
    - forged and changed statements and tails, two restores under review, restores whose clocks disagree, and schema
      12's backfill;
    - the release, the confirmation of the reserved epoch, and admission;
  - 26 tests of the owner's review through the `lisa` executable (M3e3b):
    - an original Core and a stale copy fenced with `lisa core fence` at their own data directories, their tails
      imported, the inventory confirmed, the deliveries settled and the restore released, then admission opened;
    - the settlement over R1 deliveries and reminders that a stopped host left;
    - the install's record at each stage, written as a stopped run leaves it, then finished or abandoned, and
      unreadable records;
    - every refusal: while a host runs, while a restore or an install has not finished, without a restore, a Core
      dataset or a database, of malformed inputs, of a competing tail and of fences, and a fenced copy that no host
      opens;
  - 32 tests of Core's evidence journal (M3e4a), every journal directory on the data directory's volume, which the
    hosts accept in their configuration:
    - the entry's strict form and limits, and backup manifests of format 2;
    - verification of journals it cannot trust: another dataset, an unknown signer, a forged signature, a
      continuity statement the old key did not sign, a broken chain, another journal's entry, and files that are not
      entries;
    - the ledger's appends of every kind of fact, entries split at 128 events, the cut alone at a clean stop, a
      pending entry adopted, forgotten or found taken, and every journal a start refuses;
    - hosts that begin, keep and close the journal; append what Core commits while they serve, without waiting for
      a cycle, and nothing once they closed; refuse directories they cannot trust; contain another copy's entry
      found while they run; report a directory replaced or gone; witness a live local notification before it is
      submitted, with a recording notification center standing in for the platform's; and defer one that cannot be
      witnessed;
    - a restore reviewed end to end with the original's journal, and a stale copy whose journal went on;
    - `lisa core journal`, `lisa core status`, `lisa core backup` and `lisa core verify-backup` through the `lisa`
      executable;
  - 28 tests of the evidence journal at a restore (M3e4b), every journal directory on the data directory's volume:
    - restores refused, changing nothing, by every journal they cannot read, including another journal of the
      dataset and a copy of the directory that another copy went on writing; a backup without a journal; and the
      owner's restore without it;
    - the witness the hold records, and a held host's report of a journal that lost the head or the record's entry;
    - the facts a history holds, through the ledger's own predicate: every event of a released restore's journal and
      variants that differ in one field, revocations on a copy given a roster with an active and a revoked member, a
      fence through either of its records alone, and the reason each kind of unheld fact gives;
    - a deletion only the original holds, which keeps the restore held until the original's tail is imported;
    - the settlement's second reading and its closure of witnessed deliveries: open, closed by an installed tail, in
      progress, created after the backup, and before `cancel_open`, on hosts and on a new R1 store;
    - entries a copy outside the inventory wrote after the settlement, refused until it is fenced, and a history whose
      entry under its record is another;
    - the last release's adoption: keeping the prefix's cut, after a copy made while Core ran, and from a cut that
      holds nothing; and the new journal after an unwitnessed restore, also replaced again before it began;
    - `lisa core restore`, `lisa core recovery`, `settle-deliveries` and `release` through the `lisa` executable;
  - 46 tests of devices' recovery in the ledger (M3e5a): each purpose's challenges, their throttle, lifetime,
    spending and binding; evidence reports, their cap, the facts Core records and the keys it verifies them with,
    containment and the review's reasons; the identity review, the owner's reauthorization and the replacement of a
    retired credential;
  - 3 tests of the recovery routes on held and released databases (M3e5b): the hold's only exceptions, each route's
    checks and their order, the throttle and the listener's bound; and 4 tests that M3e5b added to the owner's review
    above: a held host serving a device's recovery over TLS through curl, the listing of each report's facts, the
    reauthorization and its refusals, and containment;
  - 17 tests of the device's recovery client (M3e5c), against hosts served by their own network server, with devices
    that enroll with the production client and sync through real replicas and engines over TLS, curl presenting each
    device's leaf, and the owner's backup, restore, review, admission and reauthorization through the host's functions
    and the `lisa` executable:
    - a phone that reports its evidence once while Core is held, verifies Core's trust after the release through its
      engine, waits for the owner's reauthorization, replaces its credential and syncs the new epoch with it;
    - each step that must survive a crash, with faults on the wire: a store that refuses the report or the credential,
      a report or a credential stored and not sent, an answer lost after Core recorded the report or replaced the
      credential, and a stored report whose challenge expired, each continued by a new client over the same store;
    - refusals and bounds: a Core no restore installed, a device its own trust or Core revokes, a trust that does not
      verify or is of another epoch, the throttle while held, the report trimmed to Core's bound, a pass's inputs and
      its turns;
    - answers that are not the recovery's: challenges and answers for another dataset, installation, purpose, run,
      epoch or report, answers that are not JSON or whose status is not their code's, reports refused as expired, and
      a record of an earlier restore;
    - the replica's queries for the report: the device's own newest receipts, and the operations sent without a
      decision, waiting ones included, newest first;
  - 26 tests of re-anchoring on devices (M3e6a), over real Core ledgers whose current key a test treats as lost. Each
    re-anchor is built from the ledger's rosters with a new software key, as Core will sign it (M3e6b):
    - the proof's and the text's canonical forms and round trip, the statement's bounds, the largest proof within a
      device's control bound, every binding between the proof's parts, and the fixed labels;
    - a device's verification: an installation after a rotation, a confirmed epoch and a revocation; devices behind
      one and two rotations; every refused text; prior states inside and outside the closed history; every refused
      roster, head, key placement, continuity lineage, origin, pin and export key; the members a device holds; and
      the digests its policy retains;
    - the engine's installation: pending work kept, revocations applied to the replica's operations, refusals that
      change nothing, and installations that the held roster does not keep active;
  - 31 tests of re-anchoring at Core (M3e6b1), over real Core databases whose current key a test treats as lost, the
    run held and released through the ledger's offline functions and the ledger opened again with the new key:
    - schema 16, the constraints of `ledger_reanchors`, and the run's record digest, recomputed independently;
    - the hold at the ledger's own head and its refusals: held, fenced, contained, a key that is not current, a new
      key in the history, a full history, a reserved epoch that an epoch or a restore of the ledger names, and a
      witness the ledger's record moved past; its idempotence; and the held ledger, which opens with the new key alone;
    - the review and the release: an inventory confirmed empty, a copy settled by an attestation, the release refused
      without the new key, the lost key's closing and the new key's opening, the confirmation under the new key, the
      proof as a device's evaluator verifies it, also behind rotations and at the bounds of its rosters and
      statements, and the texts;
    - Core's current lineage: its trust updates and its own trust, writes and an admission under the new key, a
      rotation after it, backups, a later restore's fences and tails, and a second re-anchor, also after a rotation
      before the first;
    - the evidence journal: the witness after the ledger's last entry, the re-anchor's own event and its checks when
      an entry is read, a copy whose journal went on, an unwitnessed run's new journal, and a restore whose journal
      witnessed re-anchors after its backup's cut;
  - 27 tests of re-anchoring at the host (M3e6b2), over real data directories whose current key a test treats as lost,
    through the host's functions and the `lisa` executable:
    - the run's hold and its wording in the summary, `lisa core status` and `lisa core recovery`, with the journal
      read after the ledger's last entry, not read by the owner's choice, or kept by no ledger;
    - every refusal of the run, with codes 1, 4 and 64, and the host's guidance at its start;
    - the review with no copy, with copies attested stopped, and with the deliveries and reminders it holds;
    - the release, refused with any key but the run's new one, after which Core serves from the new key;
    - each device's text, the devices' reauthorization, and a second run;
    - a copy that submitted a delivery after the ledger's last entry, witnessed and settled, and an entry written after
      the settlement's reading, which refuses the release;
    - a copy that kept the lost key, fenced, whose tail is installed with the run kept;
  - 9 tests of re-anchoring at the device (M3e6c), against hosts served by their own network server, with devices
    that enroll with the production client and sync through real replicas and engines over TLS, curl presenting
    each device's leaf, and the owner's re-anchor run, review, release, reauthorizations and texts through the
    `lisa` executable:
    - a phone that reports its evidence while the run holds Core, cannot verify Core after the release without its
      text, re-anchors with it, waits for the owner's reauthorization, replaces its credential and syncs the new
      epoch, and whose later passes ask for no proof;
    - texts of another device or dataset, refused before any request, and texts that differ in their key, epoch,
      confirmation or proof, which install nothing;
    - a proof lost, unreachable, not JSON, over the bound, changed, or refused with each code, which installs
      nothing, after which the next pass re-anchors; and a pass whose Core trust revokes the device after it
      re-anchored;
    - a device whose first report follows the release, and a second loss, whose text a device that installed the
      first re-anchor verifies and one that missed it cannot;
    - the route's checks in their order while a run holds Core, its answer once released, a revoked member, and a
      Core never re-anchored;
  - 25 tests of legacy children in Core's ledger (M3f1): identities derived from the dataset, the parent, the route
    and the ordinal only, checked against known answers that a script computed from this document alone; children
    decided in order under the legacy origin, signed and projected, with admission and an unheld ledger; refused
    children that keep nothing; two copies of a dataset that convert a request to the same bytes; and the stored
    answers that a committed deletion or the owner's removal of a preference clears;
  - 41 tests of the v1 route families through Core's converter (M3f2), through the production host: the task, idea,
    capture and preference routes with R1's validation, order and answers, R1's capture deduplication, replay marked
    `Lisa-Replayed`, `422` for another request under the same ID, `426` with `lisaCode: upgrade_required`, `503`
    while admission is closed, and retries after a deletion or a stop;
  - 36 tests of agenda actions and notification receipts through the converter (M3f3a): plan-block, reminder and
    event-proposal actions decided as schema 1's agenda verbs, with Core's reviewed facts and R1's checks in R1's
    order; a register in conflict answered `426`; and notification actions and receipts through R1's delivery rules,
    for the device's own deliveries;
  - 32 tests of brief regeneration and captured-page retrieval as Core's guarded jobs (M3f3b): R1's checks, order,
    answers and audit; retries after a deletion or a change of zone; failures that keep nothing; and the host's page
    reader asking a site scripted in process at the HTTP client;
  - 17 tests of v1 for legacy devices on the listener for devices (M3f4): pairing, which waits while admission is
    closed; push registration, notification status, preferences and removal through the converter; credentials of
    one API that grant nothing on the other; and R1's frozen `LisaClient` pairing, reading and flushing its queue
    against Core over TLS;
  - 21 tests of raw cleanup at the replica and through the engine (M3g): committed and unsent canaries leaving the
    replica's files, retired envelopes, recoverable edits kept apart and in order, index terms purged with or without
    `secure-delete`, bounded passes resumed after a restart, replicas migrated from schema 1, and truncating
    checkpoints that readers delay but cannot cancel;
  - 10 tests of Core's raw cleanup (M3g): the ledger's deleted identifiers, the owner's recorded v1 answers that show
    a deleted item answered as deleted and rewritten, R1 mode unchanged, and truncation that a reader delays until a
    later cycle;
  - 8 tests of stored plans after a deletion (M3h), in R1 mode and through Core's projection: the deleted item's
    blocks, unscheduled entries and rejections, and the notes and warnings that quote its titles, leave every stored
    plan, and the replanning names it nowhere;
  - 26 tests of Core's writer, routing and projection (M3b);
  - 27 tests of devices' planning, reminder and proposal actions at Core (M3b2).
- **Harness.** `lisa-verify` (Harness/) runs the M1 contract cases against 221 frozen vectors, covering codecs, keys
  and signatures, owner texts and frames, messages, negotiation, trust, authorization and replay identity.
  - `Harness/Fixtures/vectors/generate.py` produced the vectors with Python and the OpenSSL command line,
    independently of the Swift code.
  - Case M1-XC verifies Swift-signed operations and receipts with OpenSSL.
  - The S-24 cases check the harness itself.
  - The M2 cases drive the replica's production modules on real SQLite files (session `M2-REPLICAS`).
  - The eleven M3 cases (sessions `M3-CORE` and `M3-RECOVERY`) run Lisa Core as Lisa's own host in process, with
    the production device clients over real replicas: enrollment and introductions, Core's decisions and authority,
    v1 for apps paired by R1, raw cleanup after a deletion, Core's review of imported mail against the owner's
    corrections and the sender's instructions, backup, restore and devices' recovery, the evidence journal, and
    re-anchoring. No listener starts and no TLS handshake takes part.
  - See `Harness/README.md`.
- **Temporary contract tests.** The contract tests used during development are temporary files under `.tmp/r2/`,
  as `CONSTRICTION.md` requires.
- **Results.** Outcomes and evidence locations are recorded in `docs/VERIFICATION-SCENARIOS.md` and
  `docs/REQUIREMENTS-MATRIX.md`.
