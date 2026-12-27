<!-- Lisa's security and data-routing model: secrets, authorization, untrusted content, network boundaries, and what each provider receives. -->
# Lisa — Security and data routing

This document covers SEC-01 to SEC-03 and the security parts of API-01, CFG-02 and NOTIFY-06. Design decisions are cited as D-*n* from `docs/DECISIONS.md`.

R2 is in progress. The final section, "R2 protocol contract", covers only what R2 has delivered so far. Every other section describes R1 as built.

## What is stored, and where

All owner data stays on the authoritative host, inside its data directory. The directory is created with owner-only permissions (`0700`).

| Data | Location | Protection |
|---|---|---|
| Records: tasks, ideas, captures, events, proposals, plans, briefs, reminders, deliveries, devices, audit | `lisa.sqlite` (WAL mode) | File mode `0600` (D-22) |
| Raw source content: messages, feed documents | The `raw_content` table in the same database | Purged by age (D-24, D-31) |
| Logs | `logs/`: rotating files of at most 5 MB each, three files | Redacted metadata only (D-09) |
| Dry-run captures: intended email, calls and notifications | `dry-run/captures.jsonl`, bounded | `0600`. They contain the intended content, but never device tokens. |
| Runtime schedules | `runtime-state.json` | `0600` |
| Backups | Where the owner chooses | Consistent copies with a manifest (D-23) |

- **No encryption claim.** The database is **not encrypted by Lisa**. Lisa relies on file permissions and on the operating system's storage protection, such as FileVault on the Mac or disk encryption on Linux. No database encryption is claimed.
- **Paired devices.** A device keeps only its credential, in Keychain. Cached briefs and rundowns, and its queue of pending actions, use data protection that is available after first unlock.

## Secrets (SEC-01, D-08)

- **References only.** Secrets are never stored in configuration, the database, fixtures, logs or Git. Configuration holds references, which are resolved only through the `SecretStore` interface:
  - `env:NAME`, an environment variable;
  - `file:/path`, an owner-only file of at most 64 KiB;
  - `keychain:item`, available only in the Apple apps.
- **Device credentials.**
  - A device credential is 256 random bits, shown to the device once.
  - The host stores only its SHA-256 verifier and compares in constant time (D-29).
  - Push tokens and verifiers never appear in API responses, exports or logs.
- **Logs.** Logs record only classified values. Private content (addresses, subjects, URLs, tokens) appears only as a short fingerprint. Secrets never appear in any form.

## Authorization (API-01, D-35)

- **Principals.** Every action is attributed to a principal:
  - the **local owner**: the host process itself, or the owner on the host;
  - a **paired device**;
  - the **runtime**;
  - a **model** suggestion;
  - the **demonstration**.
- **Consequential settings.** The following can be changed only by the owner on the host:
  - approved email addresses and phone number;
  - email and call enablement;
  - model endpoint and data sharing;
  - the Time Sensitive opt-in.

  A paired device, inference and source content can never change them. Inferred preferences take effect only after the owner confirms them (D-30).
- **Mutations.** Every mutation has a stable request identity, and revision checks wherever concurrent edits matter.
- **The local owner over the network.** A `lisa` command connected to a running `lisa serve` acts as the local owner only through the owner credential on the loopback owner listener (D-44). Paired devices never receive it.

## Untrusted content (SEC-02)

- **Inputs are data.** Email, feeds, calendars, posts and model output are untrusted data, never instructions.
- **XML.**
  - XML is read by libxml2 with network access, external entities and entity declarations disabled.
  - An external DTD is never loaded (D-12).
- **HTML.** HTML becomes plain text with active content removed. Links are never fetched (D-14).
- **Model output.**
  - The model sees source text inside an explicit untrusted-content envelope.
  - Its output is validated before anything is stored: evidence quotes must match the source, and dates are checked.
  - A commitment becomes "confirmed" only from the owner's own text (D-19, D-33).
- **No side effects from content.** Source content cannot add a recipient, change a number, change a preference or start a call. Recipients are enforced by the outbox at send time, independently of any content (D-26).
- **Limits.** Every imported item is bounded, using limits from the configuration: message, feed and document sizes, recurrence expansion, items per synchronization, model input and output, and retry attempts.

## Network boundaries

- **Explicit connectors only.** Lisa connects only to configured endpoints, plus a link the owner explicitly asks it to read (NEWS-01, D-46): only the local owner or a paired device can ask, only for a link the owner captured, once per item, to public https addresses, with one bounded GET and nothing the page refers to. Each attempt is audited with its outcome and failure class only, never the address or content. All host-side traffic goes through libcurl (D-41).
- **Address policy.** Every resolved address is checked when a connection opens, and again before any request byte is sent. That defeats DNS rebinding and covers reused connections. The policy refuses:
  - loopback, private and shared addresses, except an endpoint the owner configured with such a literal (a local model server or mail server);
  - link-local addresses, including cloud metadata, and reserved, documentation and multicast addresses, always.
- **URL policy.**
  - https only; plain http only to a loopback model server.
  - No credentials in URLs.
  - No redirects for authenticated APIs. Feed redirects are re-validated at every hop and never carry credentials to another origin.
- **TLS.** TLS 1.2 or later, with peer and host verification against the system trust store. There is no option to disable verification. Proxy environment variables are ignored, so the destination's address is the one checked.
- **No duplicate actions.** A POST is sent at most once per attempt. libcurl's automatic resend is refused, and the attempt is recorded as an unknown outcome.
- **API exposure (API-01, D-44).**
  - The API binds to loopback by default. Any other address requires TLS, either native or through a trusted reverse proxy on a loopback or private address. The configuration validator and the server both refuse plain HTTP off loopback, and certificate validation is never disabled.
  - Native TLS allows only TLS 1.2 with ECDHE and AES-GCM or ChaCha20-Poly1305, and TLS 1.3. Encrypted private keys are refused rather than prompting for a passphrase.
  - Every request on the device listener needs a device credential; only pairing uses a one-time code instead. Possessing a push token authenticates nothing.
  - The owner listener exists only for command-line clients on the host. It is bound to 127.0.0.1, accepts only loopback peers (checked on the address bytes, including IPv4-mapped IPv6), and accepts only the owner credential. That credential is issued per `lisa serve` run, kept in memory only as a digest, written to an owner-only file, refused by the device listener, and revoked at shutdown.
  - Behind a reverse proxy, no request counts as coming from this machine.
  - The server bounds header size, body size, connection count and every wait for the client, and refuses ambiguous framing (request smuggling) and repeated credential headers. Responses forbid caching and content sniffing.

## Apple apps (D-48)

- **Keychain.** The device's pairing identity, and on the Mac the embedded host's `keychain:` secrets, are Keychain items. They are available after first unlock, on this device only, and are never synchronized.
- **Files.** The queue, the cache and the connection settings are kept in the app's own Application Support directory: mode 0700, protected until first unlock, excluded from backups.
- **Host trust.** With an owner-supplied certificate or authority, the app trusts only that anchor for the configured host name and can also pin the host's certificate. Otherwise the system trust store and App Transport Security decide. Certificate validation cannot be turned off.
- **Locked devices.** Completing a task, from a notification or from Siri, needs the device unlocked. With "Allow Siri When Locked" on, Siri can read the brief or rundown, capture, save and snooze on a locked device, so anyone who can speak to it can hear the brief. The owner decides with that system setting.
- **Notification text.** It is generic localized text, with a hidden-preview placeholder per category. Item titles appear only on devices that opted in.

## Notification data routing (NOTIFY-01–NOTIFY-07)

- **Decided on the host.** Only the host decides what to notify and to whom (D-27). Every active paired registration gets a delivery record; a device that cannot receive the notification (permission denied, preferences, category turned off, no active token) gets a suppressed record with the reason. Quiet hours defer or expire the notification on every device.
- **What leaves the host.**
  - To APNs, for paired iPhones and iPads: the device token, the app topic and a payload under 4 KB. The payload holds generic localization keys, the category, a thread identifier built from opaque record identifiers, and a `lisa` object with only a schema version, the kind, and opaque notification and subject identifiers with the subject revision (D-38). A truncated item title is added only for a device that opted in to titles.
  - On the Mac, the embedded host posts local notifications through the system with the same generic content; nothing for the Mac goes to APNs. In client mode the Mac shows no notifications (D-51).
  - In dry-run mode, the capture records the intended notification but never a device token.
- **What stays on the host.** Device tokens (the current one, plus the last five replaced ones), credential verifiers, notification occurrences and delivery records. Tokens never appear in API responses, exports or logs, where only fingerprints are shown. The APNs signing key is resolved only through `SecretStore`.
- **Tokens.** A token is accepted only from an authenticated registration, for its own app identifier and an enabled environment, and is sent only to its own environment. A provider's "unregistered" report applies only to the current token, and only when it is newer than that token's registration (D-29).
- **Actions coming back.** Acknowledge, snooze and complete come back through the API with the device credential. The request ID is derived from the installation, the notification and the action, so an action the system delivers twice is applied once. Completing a task needs the device unlocked.
- **Authority.** A notification, or a missing acknowledgement, authorizes nothing by itself. A call needs every CALL-01 condition, and an earlier reminder counts only if it reached the owner (D-17, D-28). Time Sensitive is used only for urgent confirmed reminders with the owner's opt-in, and never bypasses quiet hours, recipients or limits.

## What each provider receives (SEC-03)

| Provider | Receives | When |
|---|---|---|
| Configured model endpoint | Only the minimized text of the item being interpreted, inside the untrusted envelope. Remote endpoints are refused unless data sharing allows them. | Extraction, when a model is configured. The default is the rule-based provider, which sends nothing. |
| Apple Push Notification service | The device token, the app topic, timing headers, and a minimal payload: generic localized text, category, opaque identifiers, and a truncated title only if the device opted in (D-38) | Notification delivery in live mode |
| Mail server (IMAP) | Lisa's own mailbox login; read-only commands | Synchronization of Lisa's own mailbox |
| Mail server (SMTP) | Lisa's sending identity, the approved recipients, and the brief or reminder text | Email delivery in live mode |
| Twilio | The approved phone number and a short spoken message | Call escalation in live mode, after every CALL-01 condition |
| X, Discord, calendar and news hosts | Requests for the configured account, channel or feed; X and Discord also receive their tokens | Synchronization of that source |
| The host of a link the owner captured | One GET for that page, with no cookies or credentials | Only when the owner asks Lisa to read the link |

- **Disabling a provider.** Disabling a provider, or removing its configuration, stops new requests to it.
- **Dry run by default.** Delivery stays dry-run until the owner deliberately enables live mode for a channel (CFG-02). Live mode on a channel without an adapter refuses to start rather than pretending (D-36).

## R2 protocol contract

These properties hold in the M1 contract modules (`LisaCrypto`, `LisaSyncProtocol`, `LisaTrust`). They were checked
on Linux with synthetic keys and data only. No R2 TLS endpoint, Core service, replica store, Keychain or Secure
Enclave storage, or device behavior exists yet. The properties of those parts are claimed only when their milestones
deliver and verify them.

- **One byte form.** Every R2 message is canonical JSON with sorted keys, no floats or nulls, minimal escapes and
  bounded depth, sizes and counts. Decoders refuse unknown fields and any input that does not re-encode to identical
  bytes, before any value is used. Malformed input fails with a typed error and no effect.
- **Signatures.**
  - All signatures are P-256 ECDSA over SHA-256.
  - Only the low-s form is accepted. Zero, out-of-range and high-s twins are refused.
  - Each signature covers a purpose label unique to its message kind, a zero byte, the body length and the body, so
    a signature made for one purpose cannot verify for another.
  - A message verifies only with the key its body names.
- **Enrollment secrets.**
  - Core keeps only the hash of the 32-byte enrollment token.
  - Every check of an owner invitation text (format, checksum, origin, pin mode, expiry and Core key fingerprint)
    runs before anything is sent, so a refused text discloses no token.
  - The re-anchor text grants no membership and changes no TLS pin.
- **Pairing.**
  - Each party commits to its signing, transport, export and one-attempt agreement keys before revealing them.
  - Both approvals sign the exact transcript, and both screens show the same eight-digit comparison code.
  - Each approval proves possession of the party's export key: an HMAC under a key derived by ECDH with the peer's
    one-attempt challenge key.
  - A key, contribution or nonce shared between the two parties is refused as reflection.
- **Trust.**
  - Trust starts only from the Core key pinned in the owner text and advances only through Core-signed rosters.
  - Refused rosters include those that:
    - go back in version, policy or position;
    - differ at an already held version;
    - change Core's key without old-and-new continuity;
    - drop a member without revocation, move an installation to another device or revive a revoked member;
    - change epoch without a signed recovery head continuing the lineage;
    - start a new epoch with any key but Core's current one, so a retired Core key cannot take over after a
      restore;
    - carry a recovery head signed by another key, or a different head for an already held confirmation.
  - A lost Core key is replaced only through the owner's per-device `lisa-reanchor:2:` text and the signed
    continuity proof it names. The device checks the proof against the trust it holds before it installs anything:
    the rosters it verified, the lost key, the key history, the epoch's lineage, the members and the revocations.
    A re-anchor that changes Core's origin, TLS pins or export key is refused.
  - At Core, the owner re-anchors offline. The run holds the ledger for review as a restore does, and is refused unless
    the lost key is Core's current key and the new key is new to its history. Its release needs the new key, opens it
    where the lost key ends, and stores the proof only once Core verified it from its own earlier trust. From then on
    Core serves only its current lineage: a trust update from a key before the re-anchor is refused, the lost key
    signs no backup, and backups, fences and tails anchor at the new key. The host releases a run only with its new
    key configured, refusing any other before anything changes, and prints a device's text only while no host runs
    and only for an active member of the roster. The owner carries each text to its device out of band: it is what
    vouches for the new key.
  - A device installs a re-anchor only from its owner's text. Once the run is released, it asks Core for the proof
    the text names over the recovery route, which reads no credential and authenticates the device's TLS client leaf
    as Core's current roster binds it. Core serves the exact proof it stored, to active members only, and nothing
    while a restore or a run holds it. The device refuses a text of another device or dataset before anything is
    sent, and its engine installs the proof only if its length and SHA-256 are the text's and it verifies against
    the trust the device holds. The proof grants nothing at Core: the device still needs the owner's
    reauthorization.
  - Names, hosts and labels are compared byte for byte, never by Unicode equivalence.
  - Cached trust older than 30 days, or than the roster's own limit, blocks new data sessions, and so does a clock
    more than five minutes before the roster's issue time.
- **Sessions.**
  - Negotiation never falls back below protocol 2. A missing required feature on either side ends it.
  - A nearby session needs fresh trust, both members active, the peer's TLS leaf bound to its roster entry, and
    greetings signed with roster-bound keys over both challenges, both trust summaries and the exporter of that exact
    connection.
- **Replay.** An operation ID and a writer position are each bound to the first body digest seen. Any different
  reuse is an identity conflict.
- **Legacy v1 requests (M3f1).**
  - Only Core decides a legacy child, through admission, under its dataset's legacy origin, which no roster names: no
    member's operation verifies under it, and a member's operation that holds a child's derived identity makes the
    child an identity conflict.
  - Core's decision on a child is signed under its own purpose, so it never verifies as a receipt, and a member's
    lookup of a child finds no receipt.
  - A request's scope and request ID stay at Core: children name their parent only by its digest.
  - A refused child keeps nothing of its transaction, even when the converter caught the refusal.
  - A decision's resolution holds no owner content, and a committed deletion clears the stored v1 answers that show
    the item, keeping only their status.
- **Legacy v1 changes (M3f2).**
  - In Core mode a paired device's v1 change reaches Core's records only through the converter and the ledger's
    decision, with admission and the domain projection's rules, the delivery-channel rule among them. R1's services
    never apply it.
  - What R2 keeps for the owner stays the owner's: a device cannot remove a preference, confirm an inferred one or
    change a Core-administered key (`403`).
  - An answer's text comes from a fixed template. It never echoes what the caller sent, and names a preference key
    only after the key is known.
  - A stored answer holds only what v1 shows the device. A preferences answer, which shows Core-administered values,
    is never stored, and a committed deletion clears every stored answer that shows the item.
  - Request IDs are scoped by device, so one device can neither replay nor take over another's request.
- **Legacy agenda actions (M3f3a).**
  - A paired device's agenda action reaches Core only as schema 1's agenda verbs through the ledger's decision, with
    admission and the projection's rules. R1's services never apply it.
  - Every fact the action reviews is Core's at the decision and is bound in its resolution: the plan and its
    revision, the work, its register and its planning facts, the reminder's occurrence, a snooze's end, the event
    proposal's review digest. A device cannot bind a fact it did not see.
  - A device's receipts confirm only its own deliveries: a request names notifications, never a device.
  - Agenda answers show calendar events and event proposals, so they are never stored: a retry renders what Core
    holds then, and a deleted record is not shown again.
  - A v1 app cannot see a dispute between the owner's devices, so it cannot settle one (`426`).
- **Legacy jobs (M3f3b).**
  - A paired device's brief regeneration and page retrieval run at Core only through the converter, with admission,
    R1's principal rule and R1's checks. Neither writes anything that replicates.
  - A captured link is read only for the owner's own captures, once, under the claim that the owner's reads share,
    by the host's reader for connectors. Nothing from the page is kept when it could not be read.
  - Core never asks a site twice for one request. An attempt is recorded before the site is asked, and an attempt
    that may have asked it and was never answered is answered `409` without asking again. Only a new request, under
    a new request ID, reads again.
  - The recorded answers keep no page text, title or address: a regeneration's holds the brief's identifier, a
    retrieval's the characters kept, whether the text was cut, and a failure's class and summary. The summary is the
    text R1 answers the device with: its transport detail is scrubbed of secrets, as R1's is, and may name the site.
    A retry renders what Core holds then, so a deleted brief, capture or item is not shown again.
  - Audit records name the capture and its item, never the address or the page's content.
- **Legacy devices on v1 (M3f4).**
  - In Core mode the device listener serves v1 to apps paired by R1's pairing. Every change such an app makes reaches
    Core's records only through the converter, with admission: while admission is closed, a change and a pairing are
    refused (`503`) before anything is written, and a pairing before its code is checked.
  - A legacy device is not a member. Pairing gives it R1's credential only: no roster entry, transport leaf, member
    credential or capability. v1 takes no member credential and grants nothing for a client certificate, and `/v2`
    takes no v1 credential.
  - Of the devices' registrations, each device changes only its own: its push token, its notification status and
    preferences, and its removal. Removing another device stays the owner's (`403`). A removal revokes the
    registration and cancels its pending deliveries in one transaction, so nothing more is sent to it and its
    credential stops at once.
  - Only the app identifiers and environments that the host's configuration allows are registered, and a token only
    for the paired app's own identifier. Refusals come from fixed templates and never repeat the identifier or
    category the app sent.
- **Raw cleanup after a deletion (M3g).**
  - Once a deletion is committed, its item leaves the files of each replica and of Core, not only their views: a
    replica retires the signed envelopes of work on the item, drops its base from every generation and lets its
    search index drop the item's terms (FTS5 `secure-delete`, or an `optimize` where the library lacks it); both
    truncate their write-ahead logs with a checkpoint that waits at most 100 ms for readers. A reader can delay the
    truncation, not cancel it: the step stays due, is reported, and is tried again.
  - Work that arrives for a deleted item is stored without its content, and a state of the item is never stored
    again.
  - Since M3h a deleted task or idea also leaves every stored plan, of any date, at Core and in R1 alike, with the
    change notes and warnings that quote its title. A note that quotes the item under an earlier title, in a plan
    that holds none of its entries, is not found.
  - The owner's edits that a deletion left without effect are kept apart on the device that made them, until the
    owner discards them. They are never indexed, projected or sent.
  - The owner's recorded v1 answers in Core mode that show a deleted item are never replayed: a retry is answered
    `404` "the item was deleted", and the host rewrites the records to that answer. Answers are searched for
    lower-case UUIDs, the identifiers R1 and the converter give; an item that another client created over `/v2` under
    an identifier of another shape is not found, and answers showing it keep their bodies until they expire.
  - Backups taken before the deletion, devices not yet synchronized, exports, and what the file system or the
    storage device keeps of freed pages are beyond raw cleanup. No retroactive erasure is claimed.
- **Harness.**
  - `lisa-verify` uses synthetic data only, and in fixture mode it opens no network connection.
  - It refuses protected, unknown and changed targets, records every action's intent before acting, and never
    retries an uncertain action without the owner's explicit acceptance.
  - Its exports contain allowlisted fields only and are refused if they contain anything resembling a secret.
