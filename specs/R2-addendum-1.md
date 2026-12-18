# Lisa R2 Addendum 1 — Native pairing and nearby synchronization

**R2-addendum1** · 18 December 2026 · Approved

- **Amends** `specs/R2.md` (16 November 2026)
- **Historical reference** `plans/R2.md` (revision 13, 23 November 2026)

**Owner decisions.** Adopt Design B for nearby synchronization. Make Dynamic Picture the
primary pairing experience. Terminate X1 and restart R2 from R1 on a fresh branch.
Production acceptance remains open.

## 1. Authority and scope

### R2-ADD1-01 — Governing documents

Apply `CONSTRICTION.md`, current repository instructions and explicit owner directions.
Per O-1, the three blank references in R2-GOV-01, R2-SCOPE-03 and R2-DEV-02 mean
`CONSTRICTION.md`. Upon approval, this addendum takes precedence over conflicting R2
provisions within its scope. All unaffected R2 requirements and inherited R1 obligations
remain in force. Keep the original specification intact.

Revision 13 records prior engineering work and owner decisions. Its approval applies to
that revision alone. Retain applicable owner decisions within their original scope.
Replace the obsolete procedures identified below in one new, self-contained
implementation plan. Use the section references below only to locate affected material
in the recommitted plan.

The detailed interaction and verification schedule below are proposed defaults under
R2-GOV-03. Section 3 retains Core’s authority under R2-ARCH-02 and R2-TRUST-01–05.

### R2-ADD1-02 — Native Apple experience

For every owner-facing workflow on Mac, iPhone and iPad, start with established Apple
interaction conventions and supported public platform capabilities. Evaluate what the
owner sees and does, including permissions, confirmation, accessibility, failure and
recovery. Document the specific unmet requirement before introducing a custom mechanism.
Apply R2-UI-01, R2-UI-02 and R2-UI-04 to the entire flow.

Follow the familiar Apple Watch interaction of showing a picture on one device and
framing it with another. Use Lisa’s own visual design and public APIs within the current
deployment targets. Do not depend on Apple’s proprietary pairing format or private
services.

## 2. Selected architecture

### R2-ADD1-03 — Design B is the sole production transport for nearby sync

Apply R2-NEAR-01–05 and R2-SYNC-01–08. Preserve the Linux Docker Core, HTTPS over the
private VPN, native Apple clients and the Core-assisted, Internet-assisted and offline
capabilities. Nearby synchronization remains available in each mode when conditions
permit. Keep the Apple adapter behind the portable synchronization interface.

- **Discover.** Use Bonjour and Apple’s Network framework with peer-to-peer Wi-Fi
  enabled where needed. Bound browsing and connection attempts, avoid stable identifying
  advertisements, and handle simultaneous connections. Stop browsing after establishing
  useful connections and close idle sessions. Discovery establishes reachability only.
- **Authenticate.** Require TLS 1.3 mutual authentication. Each installation uses its
  own Secure Enclave-backed P-256 transport key and X.509 identity, with Keychain
  protection. Keep operation signing separate. Match each peer's leaf public key to its
  active entry in the newest verified Core-signed roster for the same dataset. If a
  required protected key is unavailable, report the limitation. Never silently
  substitute a software key or accept an unknown peer.
- **Bind the session.** Before exchanging owner data, verify both devices’ signed
  greetings against the roster using their operation-signing keys. Bind the protocol,
  both device identities and fresh nonces, roster state, synchronization head and a TLS
  exporter from this connection. Reject mismatches, replay and downgrade. Never fall
  back to unauthenticated exchange.
- **Synchronize.** Reuse operation identities, signatures, conflict handling and receipt
  semantics across direct and relayed paths. Resume after interruption without duplicate
  effects. Keep local save, peer custody and verified Core commitment distinct. A relay
  uses its own credential and preserves the origin's signature.

Withdraw Design A and retire its pairwise pre-shared keys, shared discovery secret,
`GET /v2/trust/nearby-secret`, secret rotation, rejoin procedure and A-specific checks. A
failed production check requires correction and a focused retest. Changing the selected
architecture requires an explicit owner decision.

## 3. Dynamic Picture pairing

### R2-ADD1-04 — What the owner does

1. For an additional device, the owner chooses **Add Device** on a trusted installation.
   Lisa shows a short-lived, changing, machine-readable picture. On the joining device,
   the owner chooses **Pair with Lisa** and scans it. The reference flow is a Mac
   displaying the picture to an iPhone.
2. Lisa guides alignment, acknowledges capture and shows the intended devices and a
   matching session confirmation on both screens. The owner can approve or cancel. The
   confirmation binds the specific devices and attempt. A successful scan alone never
   authorizes access.
3. Lisa reports the actual outcome. Show **Waiting for Lisa Core** when local
   confirmation is complete but membership is pending. Show **Paired** only after
   durable verification of enrollment. Report synchronization progress separately.
4. On later encounters, authorized devices discover, authenticate and synchronize
   automatically in the foreground. Retain **Sync nearby devices**. Routine reconnection
   requires no scan, manual key exchange or repeated approval. Persist pending work
   before suspension and show when sync must wait for an active app.

Support Mac–iPhone, Mac–iPad and iPhone–iPad. Allow display and scanning roles to follow
device capabilities, including when a Mac joins. Keep membership roles explicit if the
camera direction reverses. An enrolled Mac is never a prerequisite.

Offer **Pair Manually** on every client. Support a static QR alternative for reduced
motion or unreliable capture where useful. Each path must enforce equivalent identity,
freshness, authorization and replay checks. The primary flow must carry fresh,
machine-readable session information in the changing image itself. Use public camera and
scanning APIs, request access only when scanning, and provide a usable path after
denial, loss of access or cancellation. Support VoiceOver, Reduce Motion, appropriate
text sizing and keyboard use.

### R2-ADD1-05 — What pairing authorizes

**First installation.** With no enrolled presenter, use the owner-controlled, single-use
Core bootstrap. Retain complete manual entry on all platforms and both `pin` and `ca`
trust modes. Never require an already paired device to enroll the first one.

**Additional installation.** Local discovery, scan and mutual confirmation must work
over a supported local link without Internet or Core. Restrict that exchange to pairing
material. The enrolled device can introduce a candidate. Only Core can authorize dataset
membership, bind the installation's keys and capabilities, issue its authorization
record and update the signed roster. Preserve the separate owner administrative
boundary. Normal pairing should require no terminal commands or copying cryptographic
material between Apple devices.

**While Core is unavailable.** An unenrolled installation can retain local drafts. It
cannot read replicas, exchange owner records, relay operations, receive private
notifications or exercise a member's credentials. An unsubmitted attempt can proceed
when Core returns if it remains valid. Otherwise restart pairing without losing drafts.
Follow the recovery rule below if submission may have occurred. Already enrolled,
authorized devices continue to sync offline within their trust limits.

### R2-ADD1-06 — Binding, failure and recovery

- Bind the visual challenge to a version, purpose, fresh session identifier, one-time
  challenge, expiry and an ephemeral public-key fingerprint. Bind the confirmed exchange
  to both roles, their keys and the intended Core and dataset. Prove key possession. A
  name, short code, captured frame or copied invitation alone must never grant trust.
- Reject mixed sessions, stale or malformed frames, substituted keys, cross-dataset
  attempts and replay. Invalidate unconsumed challenges on cancellation, replacement or
  expiry. The visual carries no private key, reusable credential or owner data. Process
  camera frames locally and discard them. Keep pairing secrets and raw payloads out of
  advertisements, logs, diagnostics, exports and replicated state.
- Preserve the trust guarantees of revision 13 §8.1.2. Authenticate the intended host,
  leaf pin, Core signing key and applicable CA chain before disclosing a token. Verify
  the signed result against the exact request, enrolled keys, roster and authorization.
  Send enrollment secrets and legacy migration credentials only on the direct,
  authenticated Core path. A client cannot gain administrative rights by presenting a
  picture.
- If Core may have committed, retain bounded, device-only retry state. Reconcile the
  original request idempotently through restart. A missing or invalid reply installs no
  partial trust. After a lost reply, retry the identical signed request within its
  recovery window. After cancellation, reconcile status without starting another
  enrollment or claiming rollback. Show unresolved membership and the available review
  or revocation action.
- Retain signed roster updates, rollback protection, revocation, renewal, key rotation,
  reinstall and lost-device recovery. A scan cannot undo revocation or replace signer
  recovery. Preserve committed work and keep rejected local edits available for review.
  Reject known revocations immediately. A disconnected device can learn a revocation
  only on receipt of verified evidence. Stale trust blocks new data sessions after the
  configured limit (default 30 days). Preserve local reading and capture. Require
  verified trust refresh before admitting an unknown or newly rotated key.

## 4. X1 termination

### R2-ADD1-07 — Close the selection exercise

Record **X1 terminated by owner decision** and **N-1 architecture selected by owner**.
These are decision records. Neither is a test result. Do not mark X1 passed, Design A
failed, Design B qualified, or any unexecuted requirement waived.

Remove the A/B comparison, proof-only app and issuer, comparative trials, retries,
repair cycles and X1 prerequisites from the active schedule. Do not recreate the
campaign under a different name. No preliminary experiment is required to choose the
architecture. A concrete implementation blocker may justify a narrow diagnostic within
authorized work. Record what it establishes and stop when that question is answered.

## 5. Historical preservation and clean restart

### R2-ADD1-08 — Permitted baseline

The owner handles archiving, branching from `main` at R1 and recommitting the
specification and historical plan. Start a fresh Codex context on the owner-prepared
branch. Use its actual R1 tree and governing instructions, the original R2
specification, this addendum and the recommitted revision 13 plan. The specification and
plan are the only carryovers from the abandoned R2 effort.

Leave the archive intact and outside the working context. Do not inspect other branches,
follow historical commit references or import old R2 code, patches, fix plans,
checkpoints, generated files, harnesses, logs, test records or conversation state. Do
not ask the owner to reconstruct that history. Begin with no R2 milestones completed.
Historical results retain their original scope and cannot close current acceptance
checks. Preserve outstanding R1 verification gaps. Establish the real R1 Mac build
status (E-12) for the X7 upgrade rehearsal.

## 6. Verification reassignment

### R2-ADD1-09 — Verify the shipping behavior

Use revision 13’s milestone and session names for traceability. The new plan may move a
check with its dependency if it names the replacement, executor, evidence and release
gate. Remove X1 as a prerequisite for M6 and M7. This moves evidence to implementation
and acceptance without waiving any production requirement.

- **M0–M1 · Baseline and contracts.** Inventory R1, record unmodified debug and release
  outcomes, and define trust, pairing and protocol vectors.
- **First Apple builds through M5/X3 · E-2 and R2-A01.** Build portable modules and real
  clients for macOS, iOS and iPadOS. Include module maps, swift-crypto, linking and
  signing where applicable.
- **M3/X2 · Enrollment and E-3.** Verify both trust modes, camera denial, zero token
  disclosure on preflight failure, exact retry after lost or invalid results and one
  durable enrollment.
- **M5/X3 and M6/X4 · Dynamic Picture and R2-A15.** Exercise the full native flow,
  accessible alternatives and recovery on physical devices. Verify reconnect without
  scanning.
- **M6/X4 · N-1 production obligations and E-11.** Verify R2-A03–A07 with the production
  transport. Cover all nine combinations below. Exercise issuance, Keychain identity
  formation, roster pinning and renewal with the production issuer.
- **M7/X5 · E-1 with E-8 and S-14.** On each platform with Core unavailable, retain
  public retrieval and inference checks, destination and redirect refusals, address
  families, NAT64, interface changes and split VPN. Verify refusal before a prohibited
  connection. Runtime deferral to Core cannot close a failing platform’s gate.
- **X2, X4 and M9/X7 · R2-A08 and R2-A16.** Verify protected storage, locked-device
  behavior, renewal, revocation, reinstall, recovery and the original performance
  target.

**Nine production combinations.** Test Mac–iPhone, Mac–iPad and iPhone–iPad each on
shared Wi-Fi, on a shared network with Internet disconnected, and without an access
point using peer-to-peer Wi-Fi. Record each result separately with build, OS, roles,
condition, negotiated TLS version and suite, and correlated redacted observations from
both ends. Require ordinary reconnects to succeed without pairing again.

**Pairing checks.** Cover first installation, adding a Mac, manual entry, camera denial
or loss, interrupted scans, cancellation, expiry, replay, mixed frames, simultaneous
attempts and the wrong device or dataset. Confirm locally with Core offline. Verify that
no owner data moves to the newcomer. Reconnect to Core and finish enrollment once, or
recover safely after expiry.

**Session checks.** Reject unenrolled, stale or revoked identities, invalid certificates
and incorrect channel bindings. Verify permission recovery, radio changes, reconnect,
duplicate suppression, offline sync, relay in both directions and a verifiable Core
receipt. Distinguish suspension, termination and force-quit. Retain N-1’s 100-frame
timing evidence separately from the R2-LIMIT-03 target of 100 small text operations
converging within five seconds of an authenticated foreground connection on a healthy
local link.

**Evidence.** Keep portable checks including R2-L04, L15–L18, L32, L36 and the
three-device scenario in R2 §18.2. Use synthetic inputs and controlled failures where
appropriate. The owner runs physical-device and credentialed checks. Simulations cannot
close Apple rows. Apply R2-GOV-04. Record expected and observed outcomes, executor,
evidence, and the precise cause of each blocked or unexecuted check. Retain X6,
migration, recovery, provider and all other unaffected obligations. The Apple clients
gate (G3) and release gate (G5) stay open until their required evidence exists.

## 7. Implementation plan reconciliation

### R2-ADD1-10 — Produce one coherent replacement plan

When planning is authorized, rebuild the operative plan around the current R1 baseline.
Preserve sound, unaffected decisions after checking applicability. The owner must be
able to read the new plan without following earlier revisions.

1. Map each affected requirement and old decision to **retained**, **replaced**,
   **retired** or **reassigned**. Reconcile revision 13 throughout, especially §§4, 7–12
   and 14–22, including module dependencies, enrollment, trust, retrieval, migration,
   session instructions, permissions, known findings and release gates.
2. Define the enrolled and joining roles, first-device path, visual frame format,
   bounds, expiry, manual fallback, authorization, durable states, key lifecycle and
   recovery. Identify which transitions need Core. Preserve the v1 migration boundary,
   direct handling of legacy credentials and separate recovery after loss of the Core
   signer.
3. Resolve production certificate issuance before its first dependent use. Revision 13
   includes the certificate in the M3/X2 signed enrollment request. Provide the issuer
   and protected-key integration by then or explicitly reschedule dependent steps. X4
   verifies it. A proof-only issuer cannot stand in for production.
4. Remove P-08's obsolete X1 trigger. If using `swift-certificates`, present its exact
   commit, toolchain and dependency compatibility, and manifest and lockfile changes.
   Obtain the owner’s approval of that pin before adding the dependency. Continue
   independent authorized work while a dependency is unresolved.
5. Reconcile the owner harness, acceptance matrix, decision log, security and setup
   documentation, checkpoint and release reporting. Remove X1 from prerequisites,
   commands, case counts and gate formulas. Map these addendum IDs in
   `docs/REQUIREMENTS-MATRIX.md` and record the decisions in `docs/DECISIONS.md` during
   implementation. Retain unaffected decisions such as O-6, O-7 and P-09a within scope.
   Carry KF-1 and KF-2 as open, deferred findings without a waiver.

## 8. Development authorization

### R2-ADD1-11 — Separate decisions from execution

Approval of this addendum establishes the amended requirements. Approval of the
replacement plan and direction to begin implementation remain separate owner actions.
The next deliverable, when requested, is the reconciled plan. Start implementation at M0
only under an applicable owner instruction. Create a fresh `R2-CHECKPOINT.md` from the
actual baseline at that stage.

This addendum grants no new permission for Git operations, dependency changes, account
use, device sessions, live actions or deployment. Honor permissions that demonstrably
apply to the current scope. Report specific blockers and continue independent authorized
work.