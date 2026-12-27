<!-- The Lisa host API, version 1: transport, authentication, request identities, errors, pagination and routes. -->
# Lisa API, version 1

The Lisa host API is used by the iPhone, iPad and Mac apps, the `lisa` command-line interface and the offline demo (API-01–API-03).

- **One router for every caller.** Calls made in the same process and calls made over the network go through the same router (`LisaAPI`). Validation, request identities, revision checks and permissions are therefore identical for every caller.
- **Network server.** `lisa serve` offers the same contract over HTTP/1.1 (`LisaAPIServer`), on loopback by default. See [Network server](#network-server).

The contract types live in `Sources/LisaAPIContract/`. Clients never see the host's internal records.

## Conventions

| Topic | Rule |
|---|---|
| Paths | Prefixed with `/v1`. Every response carries `Lisa-API-Version: 1.0`; clients refuse an unknown major version. |
| Bodies | JSON, UTF-8, at most 256 KiB per request. Larger requests get `413 payloadTooLarge`. |
| Instants | ISO 8601 UTC with milliseconds, for example `2026-11-16T12:00:00.000Z`. Instants without milliseconds are also accepted. |
| Local dates and times | Local dates are `YYYY-MM-DD`; local times are `HH:MM`. Both are in the owner's configured time zone. |
| Pagination | `limit` is 1–200 (default 50). `cursor` is the `nextCursor` of the previous page. Pages are ordered by record identifier, which is stable across inserts. |
| Revisions | Records carry `revision`. Updates send the revision they saw as `expectedRevision`. A mismatch returns `409 conflict` with `currentRevision`, so the client can reload and decide. A successful change answers with the record as stored after the host's follow-up work (replanning, reminder changes), so its `revision` is the one to send next. A later runtime cycle can still change the record, and the next change then gets the recoverable `409`. |

### Authentication and permissions

- **In-process callers.** The Mac app's embedded host, the CLI and the demo act as the **local owner** through the in-process transport. No credential is involved, because the caller is the host process itself.
- **Command-line clients.** While `lisa serve` owns the data directory, other `lisa` commands act as the local owner by sending that run's **owner credential** to the loopback owner listener. The credential is accepted nowhere else.
- **Paired devices.**
  - Every request sends `Authorization: Bearer <device credential>`. The credential is issued once at pairing.
  - The host stores only its SHA-256 verifier. A removed device's credential returns `401`.
- **Pairing.** `POST /v1/devices/pair` is authenticated by a one-time pairing code that is valid for 10 minutes. After five wrong codes, every pending code is discarded.
- **What paired devices may do.** A paired device may:
  - read the owner's day;
  - capture items;
  - act on tasks, ideas, reminders, plan blocks and event proposals;
  - change non-consequential preferences;
  - manage its own push registration, notification status, notification preferences and pairing.
- **What paired devices may not do.** A paired device may not:
  - create pairing codes;
  - export data;
  - remove other devices;
  - change consequential preferences: approved recipients, the phone number, email and call enablement, model settings, or the Time Sensitive opt-in.
- **Rate limits.** Each caller gets 300 requests per minute by default; unauthenticated pairing attempts get one tenth of that. Excess requests return `429` with `Retry-After`.

### Request identities

- **Required on every mutation.** Every `POST`, `PUT`, `PATCH` and `DELETE` carries `Lisa-Request-ID`: 8–128 characters from letters, digits and `._:-`. A mutation without one is rejected with `400`.
- **Scoped to the caller.** The same ID from two devices names two separate requests, and for captures two separate captures.
- **Retries replay.**
  - Retrying with the same ID returns the recorded response; the replay is marked `Lisa-Replayed: true`. The mutation is never applied twice.
  - Reusing an ID for a different request returns `422 requestIDReused`.
- **Retention.**
  - Definite answers are kept for at least 30 days, the documented maximum offline retry period: `2xx`, `400`, `403`, `404`, `409` and `413`.
  - The answers the network server gives before routing are never kept, including its `413`: the request never reaches the router, and a retry gets the same answer again (see below).
  - Retryable answers are not kept, so a retry runs again: `401`, `429` and `5xx`.
- **Pairing routes.** Pairing and pairing-code responses are never recorded, because they contain a credential or a code. A failed pairing is repeated with a new code.
- **Notification actions.** Devices derive the ID from the installation, the notification and the action (`na:<installation>:<notification>:<action>`). An action the system delivers twice is therefore applied once.

### Errors

Every error response has the body `{"code", "message", "field"?, "retryAfterSeconds"?, "currentRevision"?, "lisaCode"?}`. Messages never contain secrets or raw private content.

`lisaCode` (R2) is an optional machine reason that refines `code`, omitted when absent, so every client decodes every body. Lisa Core sets `upgrade_required` with `426` and code `forbidden` when it refuses a change that this app's version cannot make safely ([Core mode](#core-mode-r2)).

| Code | Status | Meaning |
|---|---|---|
| `invalidRequest` | 400 | Malformed input or a failed validation; `field` names the offending field |
| `unauthenticated` | 401 | Missing, unknown or revoked credential, or an invalid pairing code |
| `forbidden` | 403 | The caller may not perform this action |
| `notFound` | 404 | No such route or record |
| `conflict` | 409 | A revision check failed, or the record's state does not allow the change |
| `payloadTooLarge` | 413 | The body exceeds 256 KiB |
| `requestIDReused` | 422 | The request ID belongs to a different request |
| `throttled` | 429 | Too many requests; retry after `retryAfterSeconds` |
| `unavailable` | 503 | A temporary failure; retry later with the same request ID |
| `internalError` | 500 | An unexpected failure; details are only in the host's redacted log |

The network server itself answers a few requests before they reach the router, with the same body shape and code `invalidRequest` (or `payloadTooLarge`), and then closes the connection:

| Status | When |
|---|---|
| 400 | Not valid HTTP/1.1; `Content-Length` together with `Transfer-Encoding`; no or several `Host` fields; a repeated `Authorization`, `Content-Type`, `Expect` or `Lisa-Request-ID`; a badly encoded path or query |
| 405 | A method the API does not use; `Allow` lists `GET, POST, PUT, PATCH, DELETE` |
| 413 | The body exceeds 256 KiB |
| 417 | An expectation other than `100-continue` |
| 431 | The request line and header fields exceed 16 KiB, or there are more than 100 fields |

These answers are not recorded for replay, because the request never reaches the router. The server refuses an oversized body before reading it, so the body is never fingerprinted.

## Network server

- **Listeners.**
  - The **device listener** is at `api.bindAddress` and `api.port`, by default `127.0.0.1:8765`. It accepts device credentials, and pairing codes on `POST /v1/devices/pair`.
  - The **owner listener** is on `127.0.0.1` with a free port. It accepts only the owner credential, and only from this machine.
- **Transport security (API-01).**
  - `api.tls.mode` is `none` (plain HTTP, loopback addresses only), `native` (TLS served by Lisa) or `reverseProxy` (plain HTTP to a trusted proxy on a loopback or private address).
  - Native TLS takes the PEM certificate chain and the unencrypted PEM private key from `api.tls.certificateSecret` and `api.tls.privateKeySecret`. It allows TLS 1.2 with ECDHE and AES-GCM or ChaCha20-Poly1305, and TLS 1.3, with ALPN `http/1.1`. Encrypted keys are refused.
  - Behind a reverse proxy, no request counts as coming from this machine.
- **Request targets.** Paths and query values are percent-encoded with RFC 3986's unreserved characters only (`APIRequest.encodedTarget()`). The server decodes strictly: `+` is a literal plus, and an encoded `/` inside a segment is refused.
- **Responses.**
  - Every response carries `Cache-Control: no-store` and `X-Content-Type-Options: nosniff`.
  - A `401` carries `WWW-Authenticate: Bearer realm="lisa"`.
- **Connections.**
  - Requests on one connection are answered in order, one at a time. `Expect: 100-continue` is answered before the body is sent.
  - A connection must send its first request head within 20 seconds, which includes any TLS handshake, and each body within 30 seconds. An idle kept-alive connection is closed after 30 seconds. At most 64 connections are served at once.
- **Shutdown.** On SIGINT or SIGTERM, `lisa serve` stops accepting connections and lets requests in progress finish, marked `Connection: close`, for up to 5 seconds. It then stops the runtime and releases the data directory.

## Core mode (R2)

With `core.enabled`, the host is its dataset's **Lisa Core**: every change to a task, idea, capture or preference is decided in Core's signed ledger. [SYNC-PROTOCOL.md](SYNC-PROTOCOL.md) describes Core's member API; [SETUP-LINUX.md](SETUP-LINUX.md#9-lisa-core-r2) describes the setup.

- **Members use `/v2` on the device listener.**
  - Core mode needs `api.tls.mode native`.
  - In Core mode the device listener asks every connection for a client certificate. A member request needs both the device's transport certificate and its credential.
  - A member withdraws an introduction it signed with `POST /v2/introductions/withdraw`: the body is `{"session":"…"}`, the pairing session, at most 1 KiB. The answer is the attempt's `enrollment_status`. Core names the attempt by the authenticated member and the session, so a member withdraws only its own introductions. [SYNC-PROTOCOL.md](SYNC-PROTOCOL.md#introduction-routes-and-administration-m3d5b) gives the rules.
- **Devices enroll through `/v2` on the device listener.**
  - A device that holds the owner's invitation uses four routes without a credential: `POST /v2/challenges`, `POST /v2/enrollment`, `POST /v2/enrollment/status` and `POST /v2/enrollment/cancel`. [SYNC-PROTOCOL.md](SYNC-PROTOCOL.md#enrollment-routes-m3d2) gives their documents and checks.
  - A device that an enrolled member introduces through pairing uses the same routes: its request carries the member's signed introduction instead of an invitation's proof, and it takes no challenge to enroll.
  - `POST /v2/enrollment` binds the client certificate its connection presents: the request names that certificate's key and the SHA-256 of its DER. Without a certificate the answer is `401`.
  - `POST /v2/enrollment` answers `200` with Core's signed result, or `202` with Core's signed pending answer while an introduced device waits for the owner's approval. Sending the identical request again answers the same way until the owner decides, then with the result or the refusal.
  - Each route takes POST only, no query parameters, and a body of at most 1 KiB (challenges), 64 KiB (enrollment) or 4 KiB (status and cancellation).
  - The owner creates each device's invitation with `POST /admin/core/invitations` (below).
- **Devices recover through `/v2` after a restore or a re-anchor.**
  - A restore, or a re-anchor run once Core's signing key is lost, retires every device's credential. A returning device uses four routes without a credential: `POST /v2/recovery/challenges`, `POST /v2/recovery/evidence`, `POST /v2/recovery/credential` and, after a re-anchor, `POST /v2/recovery/reanchor`. [SYNC-PROTOCOL.md](SYNC-PROTOCOL.md#recovery-routes-and-the-owners-reauthorization-m3e5b) gives the first three's documents and checks, and [the re-anchor at the device](SYNC-PROTOCOL.md#re-anchoring-at-the-device-m3e6c) the fourth's.
  - Its connection must present the transport certificate that Core's current roster binds to the installation the body names. The evidence and the credential request are signed with that installation's current roster signing key over a one-use challenge.
  - Each route takes POST only, no query parameters, and a body of at most 1 KiB (challenges and the re-anchor proof), Core's control bound of 524,288 bytes (evidence) or 4 KiB (credential). The method, the certificate, the body's bound and the query are judged in that order, before the body is read.
  - `POST /v2/recovery/reanchor` takes `{"installation":"…"}`. Once the owner's review released a re-anchor run, it answers `200` with the exact bytes of the newest run's signed continuity proof, which the owner's `lisa-reanchor:2:` text names by length and SHA-256, with `Cache-Control: no-store`. It answers `503` `temporarily_unavailable` while a restore or a run holds Core, `400` `invalid_value` when Core was never re-anchored, and `403` `revoked` for a revoked installation. The proof grants nothing: the device verifies it against the trust it holds, and still needs the owner's reauthorization and a new credential.
  - A device's evidence restricts and never grants. The credential is replaced only once the review released Core, after the owner reauthorized the installation with `lisa core recovery reauthorize` and the installation reported its evidence. The replaced credential then answers `401`, saying that a restore retired it.
- **v1 serves apps paired by R1's pairing (M3f4).**
  - On the device listener, every request outside `/v2` is v1's, answered as on an R1 host: R1's credential, rate limit and checks, R1's reads, and Core's converter for every change a paired device makes. An unknown route is v1's typed `404`. `GET /v2/capabilities` reports `legacy: "open"`.
  - Pairing is R1's, with the owner's one-time code. A paired device holds R1's credential only and is not a member: v1 refuses a member's credential, and `/v2` a v1 credential (`401`). While admission is closed, `POST /v1/devices/pair` answers `503` `unavailable` with `retryAfterSeconds` 5 before the code is checked, so the code is neither spent nor counted as a failed attempt. Pairing codes live only in the running host's memory, and admission opens only while no host runs (`lisa core admission open`), so once admission is open the owner creates a new code (R2-DEC-46).
  - While admission is closed, a paired device's change answers `503` `unavailable` with `retryAfterSeconds` 5 and `Retry-After: 5`, recorded nowhere, and its reads are served. An R1 app keeps the change queued and sends it again later.
  - The converter is in place for tasks, ideas, captures and preferences (M3f2). A paired device's change to them is decided in Core's ledger, never applied by R1's services, with v1's validation, answers and replay. Removing or confirming a preference, and changing one Core administers, stay the owner's (`403`). A change that a v1 app cannot make safely, such as one to a field whose versions conflict, answers `426` with code `forbidden` and `lisaCode` `upgrade_required`, recorded for replay with the steps before it; until M3f4, a change on a route not yet converted answered so too, recorded nowhere. [SYNC-PROTOCOL.md](SYNC-PROTOCOL.md#legacy-route-families-at-core-m3f2) gives the rules.
  - The agenda actions follow (M3f3a). A paired device's actions on plan blocks, reminders, notifications and event proposals become schema 1's agenda verbs in Core's ledger, whose projection makes their effects, and its notification receipts are recorded at Core, with v1's checks, texts and answers. Core acts as for an enrolled device: an action on today's or a later plan plans the day again at once, so a rejected block leaves the plan and a deferred one returns as a suggestion, and a confirmed match also accepts the event proposal, whose revision then advances by two. A deletion removes the item's blocks from every stored plan (R2-DEC-46), so an action on one of them meets v1's checks: `409` for the plan's revision the device read, then `404` for the block. Correcting an event proposal, an action that schema 1 cannot carry, and an action on a block whose time the owner's devices dispute answer `426` `upgrade_required`. Agenda answers are not recorded: a retry renders the current plan, reminder, notification result or event proposal, marked `Lisa-Replayed`. [SYNC-PROTOCOL.md](SYNC-PROTOCOL.md#legacy-agenda-families-at-core-m3f3a) gives the rules.
  - The guarded jobs follow (M3f3b). A paired device's brief regeneration composes the next version of the day's one brief at Core, from Core's records and the owner's effective settings, and its captured-page retrieval reads the page once and keeps it on the capture's news item, with R1's checks, texts, answers and audit by the device. A regeneration's answer names its brief, so a retry renders that brief as it is then, or `404` once it is deleted; a composition that fails records R1's failure on the day's brief and is answered as in R1 (`500` for a record that cannot be read), recorded nowhere. A retrieval records its attempt before the page is read: a lasting failure is R1's recorded outcome, a temporary one R1's `503` with the site's wait, after which a retry reads again. A retry of a recorded outcome renders it over the capture and its item as they are then. An attempt that Core recorded and never answered, because Core stopped or could not keep what it read, may have asked the site already, so its retry answers `409` `conflict`, marked `Lisa-Replayed`, without reading again; asking again, under a new request ID, reads the page. [SYNC-PROTOCOL.md](SYNC-PROTOCOL.md#legacy-jobs-at-core-m3f3b) gives the rules.
  - The device's own registration follows (M3f4), so every change that R1 records for replay is now converted. A paired device's push registration, notification status and notification preferences, and its own removal, are converted with R1's checks in R1's order, R1's answers and R1's audit by the device, and recorded for replay as R1 records them. Two `403` refusals name nothing the app sent: "the app identifier is not configured for notifications" and "the app identifier is not the identifier of the paired app"; an unknown category is `400` "unknown notification category". A device removes only itself (`403` for another): its registration is revoked and its pending deliveries are cancelled together, so its credential stops at once. [SYNC-PROTOCOL.md](SYNC-PROTOCOL.md#v1-for-legacy-devices-m3f4) gives the rules.
  - Until M3f4 the device listener answered every request outside `/v2` with `426` and code `forbidden`, health and pairing included. An R1 app read this as a refusal: a queued change was marked failed and kept for the owner to resolve.
- **The owner keeps v1.**
  - The owner listener serves v1 to the owner's command line as before, except while a restore holds Core for review (below).
  - The owner's changes to tasks, ideas, captures and preferences are decided in Core's ledger, so enrolled devices receive them.
  - A retry of an owner's change whose recorded answer shows an item Core holds as deleted is answered `404` "the item was deleted", marked `Lisa-Replayed: true`, never with the recorded body (M3g). An answer shows an item when it is a success whose body names the item's identifier whole, as a lower-case UUID, the identifiers R1 and the converter give; an item that another client created over `/v2` under an identifier of another shape is not looked for, so an answer showing it is replayed until it expires. The host's cycle rewrites such recorded answers to that answer, keeping their key, fingerprint and expiry, so the change is still not applied again. In R1 mode replays are unchanged.
  - `/v2` on the owner listener is refused with `426` and a v2 error document, code `unsupported_feature`. Nothing of the request is reflected.
- **Body bounds by route.**
  - Requests under `/v2` may carry up to Core's transport bound, 715,436 bytes, the size of the largest operations batch. A member route applies its own smaller bound after authentication; an enrollment route applies its bound before decoding the body, and a recovery route after judging the client certificate and before decoding the body.
  - Every other request keeps the 256 KiB bound.
  - The bound follows the request target exactly as sent: a percent-encoded prefix such as `/%762` gets the 256 KiB bound.
  - A body above its bound gets the server's own `413` in v1's format, before Core reads it.
- **While a restore holds Core for review** (`lisa core restore`; [SYNC-PROTOCOL.md](SYNC-PROTOCOL.md#core-restores-and-the-held-host-m3e2b) gives the rules):
  - Every `/v2` route but a device's recovery answers `503` `temporarily_unavailable` with `Retry-After: 5`, before anything of the request is read. The recovery routes answer a device's evidence challenge and its evidence; a credential challenge, a credential request or a request for the re-anchor proof answers `503`.
  - v1 answers only `GET /v1/health`. Every other v1 request answers `503` `unavailable` with v1's error body and `Lisa-API-Version`, naming the hold. This holds in process and on both listeners, before the credential is checked; on the owner listener the answer comes after the check that the caller is on this machine.
  - Core's administration answers its reads, and `GET /admin/core/status` carries `recovery` (absent when nothing holds Core). A revocation or a delegation answers `409`, naming the hold, and an invitation answers `409` because admission is closed.
  - A host stays so until it stops, even once a review releases the hold.
  - A re-anchor run (`lisa core reanchor`, once Core's signing key is lost) holds Core in the same way, with the same answers, which word the hold as a restore's. In `GET /admin/core/status`, `recovery.reanchorRun` is `true` for a run and `false` for a restore; an earlier host's answer omits it.
- **Follow-up work.**
  - When a device's change is decided, Core's agenda follows it as R1 follows its own changes: notifications, reminders and the plan.
  - `lisa serve` applies this work right after the submission. `lisa run-once` and the Mac app's embedded host apply it in each runtime cycle.
  - The work is recorded with the decision, so work that a crash or a stop interrupts is done by the next run.
- **Core's administration.** `lisa core` uses these routes (`docs/OPERATIONS.md`).
  - Only the owner listener serves them, to the owner with the credential of the run, as for v1. The device listener answers them as v1 answers an unknown route.
  - `GET /admin/core/status` reports Core's dataset, epoch, history positions, roster version and signer key ID. It also reports the origin devices use, the published TLS pins (base64 SHA-256 digests), the device, operation and security-event counts, and whether admission is open and coverage complete. `neverSeenDevices` counts the active installations Core has not authenticated since they enrolled. `waitingIntroductions` counts the introduced devices that wait for the owner's approval. `contained` is true while a device's evidence received after a restore's release shows history Core lacks: admission stays closed and no device credential is replaced. It carries no owner content.
  - `GET /admin/core/devices` lists every installation of the current roster, active or revoked. Each entry has its device class, name, signing key IDs, transport leaf count and capabilities. The capability `introduce` means the owner delegated introductions to it (below). It also has its latest checkpoint report of the current epoch, as a position and when Core recorded it. The list carries Core's head position, so a device's lag can be read.
    - `enrolledAt` is when Core registered the installation's credential, at its enrollment.
    - `firstSeenAt` is when Core first authenticated it on the listener for devices, or absent if it never has. An active installation without it is one for the owner to review: if it is not the owner's device, revoke it.
  - `POST /admin/core/devices/{installation}/revoke` takes no body. It revokes the installation for good. The answer gives the position from which its authority ends and the roster version that publishes the revocation.
    - An installation already revoked answers `alreadyRevoked: true` and changes nothing. Of requests that revoke one installation at once, exactly one answers `alreadyRevoked: false`.
    - Before answering, the host applies the agenda work that the revocation released. If it could not, `agendaProblem` says why; the revocation stands, and the next cycle tries again.
  - `POST /admin/core/invitations` creates a single-use invitation for one device.
    - The body is JSON of at most 1,024 bytes: `{"name": "…", "deviceClass": "mac" | "iphone" | "ipad"}`. The name is 1–64 bytes of UTF-8 without control characters or line breaks. Other keys are ignored, as on every route.
    - The answer carries the invitation and its `ownerText`, the `lisa-pair:4:` text the device enrolls with. It holds the invitation's token, and no other answer ever carries it: Core keeps only a hash of the token. Nothing logs it.
    - The invitation expires ten minutes after its creation.
  - `GET /admin/core/invitations` lists every invitation, newest first. Each entry has its ID (`enrollment`), name, class, state, creation and expiry times and failed attempts. A used one also has the installation and device it enrolled and when.
    - The state is read as of the request: `open`, `committed` (used, and Core still holds the device's signed result), `purged` (used, result gone after 7 days), `cancelled`, `expired` or `invalidated` (after 5 failed attempts).
  - `POST /admin/core/invitations/{enrollment}/cancel` takes no body. It cancels an open invitation, so no device can enroll with it, and answers the invitation as it now stands.
    - An invitation that is no longer open answers `alreadyClosed: true` and changes nothing. A used one keeps its device, which only a revocation removes. Of requests that cancel one invitation at once, exactly one answers `alreadyClosed: false`.
  - `GET /admin/core/introductions` lists every introduction, newest first. An introduction is named by its presenter's installation ID (`presenter`) and its pairing session (`session`).
    - Each entry has the presenter's name in the roster, the state, the introduced device's name and class, the creation and expiry times, failed submissions, the digest of the request Core holds (`requestDigest`), and whether Core enrolled it under its presenter's delegation (`delegated`). A used one also has the installation and device it enrolled and when; a closed one has when it closed.
    - The state is read as of the request: `open`, `waitingForOwnerApproval`, `committed`, `purged`, `rejected`, `cancelled`, `expired` or `invalidated`. An introduction the presenter withdrew before the device's request arrived has no name or class.
    - While it waits, `review` holds what the owner checks before deciding: the pending version, the eight-digit comparison code both pairing screens showed, the installation ID and signing key ID the device would enroll with, when the presenter confirmed it, and the delegation policy the introduction names, if any.
  - `POST /admin/core/introductions/{presenter}/{session}/approve` and `…/reject` decide on an introduction that waits. The body is JSON of at most 1,024 bytes: `{"pendingVersion": 1, "requestDigest": "…"}`, as the listing gives them, so a decision binds the exact request the owner reviewed.
    - An approval checks the introduction again against Core's state now, then enrolls the device and publishes a roster. The answer is the introduction as it now stands.
    - A rejection closes it: the device cannot enroll with this introduction.
  - `POST /admin/core/devices/{installation}/delegation` grants or withdraws an active installation's delegation to introduce devices that enroll without the owner's separate approval. The body is `{"introduce": true | false}`, at most 1,024 bytes.
    - Each change advances the dataset's policy version and publishes a roster; an introduction signed under an earlier policy waits for the owner. The answer says whether the installation now holds it (`introduce`), whether this request changed it (`changed`), and the roster version.
    - A request that changes nothing answers `changed: false`. A revoked installation never holds the delegation: withdrawing it changes nothing, and granting it is a `409`.
  - Every answer carries `Lisa-Listener-Generation`, a random value for this start of the server, which `lisa serve` also writes to its owner endpoint file. Every document names its dataset.
  - Errors are v1 error documents:
    - `401` without the credential of the run;
    - `400` for a body on a route that takes none, a missing or malformed invitation, decision or delegation request, or a name Core cannot use (field `name`);
    - `400` for a malformed installation ID (field `installation` or `presenter`), invitation ID (field `enrollment`), pairing session ID (field `session`) or request digest (field `requestDigest`);
    - `413` for an invitation, decision or delegation request over 1,024 bytes;
    - `409` while 10 invitations are open, or while admission is closed;
    - `409` for a decision Core does not carry out, with what became of the introduction: one that no longer waits, a stale pending version or digest (it still waits), a full roster (it still waits), or a check that fails again at approval (it is now invalidated);
    - `409` for a delegation granted to a revoked installation;
    - `404` for an installation that is not enrolled, an invitation or introduction Core does not hold, or any other route under `/admin/core`;
    - `404` with "does not run Lisa Core" on a host without Core mode, after the credential is checked.

## Routes

| Operation | Route | Notes |
|---|---|---|
| Runtime health | `GET /v1/health` | Status, delivery modes (`dryRun`/`live`), outbox counts, source freshness, device warnings, and `model`: `{provider: none\|deterministic\|openAICompatible, name?, location?, deterministic, available, dailyRequestLimit?}`. `available` says whether the host could set the provider up, not that an endpoint answers. It never includes an endpoint address, a key reference or a credential; hosts that predate the field omit it (D-47) |
| Rundown | `GET /v1/rundown?date=` | The stored plan, computed on first request for today or a later date. A deleted task or idea leaves every stored plan, of any date, with the change notes and warnings that quote its title (M3h) |
| Plan-block action | `POST /v1/plans/{planID}/blocks/{blockID}/actions` | `{action: accept\|lock\|reject\|complete\|defer\|move, expectedRevision, start?, end?}`. `move` needs `start` and `end` on the plan's local day; the block becomes locked there. A move that would overlap a busy event or another held block, leave the day, touch a past day or a completed block is a `400` with the reason and field; a calendar event is a `403` (D-52) |
| Brief | `GET /v1/brief?date=` | Generated on first request for today. `items` holds what the brief shows; `omittedItems` holds the lower-priority items left out to meet the target length, for the full view, and `omittedCount` their number |
| Regenerate brief | `POST /v1/briefs/regenerate` | `{date?}`; creates a new version; no second notification |
| Capture | `POST /v1/captures` | `{kind: idea\|text\|link\|sharedAppleNews, text?, url?, title?, channel}`; `201` when created, `200` when the request ID matched an earlier capture by the same caller |
| Read a captured link | `POST /v1/captures/{id}/retrieve` | No body; local owner and paired devices. `200` `{retrieved, item, characters, truncated, failureClass?, failureSummary?}`, including when the page could not be read for a lasting reason; `404` unknown capture; `409` not an owner-captured link, the item was deleted, or the page was already read; `503` with `retryAfterSeconds` for a temporary failure or a read already in progress (D-46) |
| Tasks | `GET /v1/tasks?status=&limit=&cursor=`, `GET /v1/tasks/{id}`, `POST /v1/tasks`, `PATCH /v1/tasks/{id}` | Patches need `expectedRevision`; corrected fields are kept through later reprocessing |
| Ideas | `GET /v1/ideas?lifecycle=`, `PATCH /v1/ideas/{id}` | The original capture is never changed |
| Event proposals | `GET /v1/event-proposals?state=`, `POST /v1/event-proposals/{id}/actions` | `{action: confirmMatch\|dismiss\|correct\|reportAdded, expectedRevision, …}` |
| Proposal calendar file | `GET /v1/event-proposals/{id}/calendar-file` | `text/calendar`; adding it to a calendar stays the owner's action |
| Reminders | `GET /v1/reminders?state=`, `POST /v1/reminders/{id}/actions` | `{action: acknowledge\|snooze\|dismiss\|complete, expectedRevision?}`; acknowledging never completes the task |
| Notification action | `POST /v1/notifications/{id}/actions` | The action chosen on a delivered notification |
| Preferences | `GET /v1/preferences`, `PATCH /v1/preferences` | `{changes: [{key, value?, confirm?, expectedRevision?}]}`; omit `value` to delete |
| Source status | `GET /v1/sources/status` | Freshness, last success, failure class |
| Pairing code | `POST /v1/devices/pairing-codes` | Local owner only |
| Pair a device | `POST /v1/devices/pair` | Returns the credential once |
| Push registration | `PUT /v1/devices/current/push-registration` | `{token, environment, topic}`; only configured topics and environments are accepted, and the topic must be the app identifier the device paired with; otherwise `403` |
| Notification permission | `PUT /v1/devices/current/notification-status` | `{authorization, settings}` |
| Device notification preferences | `GET`/`PATCH /v1/devices/current/notification-preferences` | `{enabled, categories, showTitles, allowTimeSensitive}`; patches need `expectedRevision` |
| Notification receipts | `POST /v1/devices/current/notification-receipts` | `{notificationIDs}`; the only evidence that a notification was presented; `204` |
| Devices | `GET /v1/devices`, `DELETE /v1/devices/{id}` | Removal revokes the credential and cancels pending deliveries |
| Export | `GET /v1/export` | Local owner only; versioned JSON without credentials or tokens |

## Push payload

Ordinary APNs alert notifications use this payload (`PushPayload` in the contract; D-38):

```json
{
  "aps": {
    "alert": {"title-loc-key": "LISA_REMINDER_TITLE", "loc-key": "LISA_REMINDER_BODY"},
    "category": "LISA_REMINDER",
    "thread-id": "…",
    "sound": "default",
    "interruption-level": "active"
  },
  "lisa": {"v": 1, "kind": "reminder", "notification": "…", "subjectKind": "task", "subject": "…", "revision": 3}
}
```

- **Titled body.** A device that opted in to titles receives `loc-key` `LISA_<CATEGORY>_BODY_TITLED`, with the truncated title as its only `loc-args` value.
- **Interruption level.** `interruption-level` is `time-sensitive` only for urgent confirmed deadlines, when the owner opted in.
- **Categories and actions.**

  | Category | Actions |
  |---|---|
  | `LISA_REMINDER`, `LISA_OVERDUE` | `LISA_ACKNOWLEDGE`, `LISA_SNOOZE`, `LISA_COMPLETE` |
  | `LISA_PLAN_BLOCK` | `LISA_ACKNOWLEDGE`, `LISA_SNOOZE` |
  | `LISA_COMMITMENT_CHANGE` | `LISA_ACKNOWLEDGE` |
  | `LISA_EVENT_PROPOSAL`, `LISA_BRIEF` | Open only |

- **Size.** Payloads stay under 4,096 bytes.
