<!-- Significant implementation decisions and assumptions for Lisa R1 and R2, with their evidence. -->
# Lisa — Implementation Decisions

This file records significant architectural choices and assumptions, as R1 §1 requires. The plan (`plans/R1.md`, revision 3) holds the overall design; entries here add the evidence and details settled during implementation. Each entry names the requirements it serves.

The R2 entries are under [R2 decisions](#r2-decisions) at the end. The R1 entries D-01 to D-52 are unchanged and describe R1 only.

## D-01 — Module layout and dependency direction

- **Decision:** the portable package is split into the modules listed in plan §5.1. Every module depends only on modules earlier in that table, so the graph is acyclic. Application services reach persistence and adapters only through protocols in `LisaPorts`; only the composition root (`LisaHost`) names concrete implementations. Apple targets live in `Apps/`, outside `Package.swift`.
- **Requirements:** ARCH-01, ARCH-02, APPLE-01.

## D-02 — Instants are whole milliseconds, built from the reference-date representation

- **Decision:** stored and compared instants are rounded to whole milliseconds. `Date(millisecondsSince1970:)` builds the value from `Date`'s own reference-date interval.
- **Evidence:** during Phase 1 verification, building the same millisecond through `timeIntervalSince1970` produced `816519660.1229999` while ISO 8601 parsing produced `816519660.123` (reference-date seconds). The two instants compared unequal. Building from the reference-date interval yields the nearest representable value, and the check then passed.
- **Requirements:** DATA-02, DATA-03.

## D-03 — Daylight-saving gaps and overlaps follow RFC 5545

- **Decision:** a local time inside a spring-forward gap uses the offset in force before the gap, which moves it later by the gap length. A local time inside a fall-back overlap resolves to the earlier instant unless a caller asks for the later one. `ZoneRules` reports both cases explicitly instead of relying on platform calendar behavior.
- **Evidence:** in America/New_York, 2026-03-08 02:30 resolves to 07:30Z (03:30 EDT), and 2026-11-01 01:30 resolves to 05:30Z (earlier) or 06:30Z (later). Those days are 23 and 25 hours long.
- **Requirements:** DATA-03, CAL-01, PLAN-02.

## D-04 — Ambiguous dates stay unresolved unless an explicit setting settles them

- **Decision:** `RelativeDateResolver` resolves a phrase against a documented reference date: the local date of the source timestamp in its zone. These cases return `ambiguous` with every candidate:
  - "next \<weekday\>";
  - today's own weekday name;
  - numeric dates whose parts are both at most 12;
  - year-less dates that have already passed this year.

  Only the owner settings `numericDateOrder` and `nextWeekday` can settle them.
- **Requirements:** DATA-03 ("keep ambiguous dates unresolved").

## D-05 — Date-only deadlines keep their meaning

- **Decision:** `Deadline.onDate` stores only a local date. Planning uses the end of that local day as a boundary, computed on demand and never stored or displayed as the deadline. Reminders for date-only deadlines need a configured reminder time (REM-02).
- **Requirements:** DATA-03, REM-02.

## D-06 — Typed identifiers, explicit revisions and natural keys

- **Decision:** records use typed random identifiers (`EntityID<Tag>`) and an explicit `Revision`. Deduplication relies on unique natural keys rather than derived identifiers. Examples:
  - an email's `messageKey`, such as `imap:<uidvalidity>:<uid>`;
  - a reminder's `occurrenceKey`;
  - a delivery's `idempotencyKey`;
  - a notification's `occurrenceKey`.

  The keys are enforced by unique indexes in the store.
- **Requirements:** DATA-02, MAIL-02, REM-03, NOTIFY-03.

## D-07 — Notification occurrence identity (plan §6.4, correction of 2026-11-15)

- **Decision:**
  - **Important changes:** each is a new occurrence keyed by `(subject, changeSequence)`. The change sequence increases with every material change.
  - **Collapse keys:** for changes, the collapse key is per subject and category, so a newer change replaces an older one on the device.
  - **Coalescing:** applies only while an occurrence has no submitted delivery.
  - **Brief availability:** keyed by local date and zone, as an explicit one-per-day policy.
- **Requirements:** NOTIFY-03, L32.

## D-08 — Secrets are references; protected files must be owner-only

- **Decision:** configuration holds only `SecretReference` values: `env:NAME`, `file:/path` or `keychain:service/account`.
  - **Protected-file rules:** the protected-file store refuses files other users can read, files the user doesn't own, non-regular files, and files over 64 KiB.
  - **Keychain:** references resolve only where a Keychain store is injected (the Apple applications); elsewhere they report "unsupported" instead of falling back.
  - **Logging:** `Sensitive` values describe themselves as `<redacted>`.
- **Requirements:** SEC-01.

## D-09 — Logs classify every metadata value

- **Decision:** metadata values are `public`, `private` (logged only as a 16-hex-digit FNV-1a fingerprint), `secret` (never logged) or a count. The file sink writes JSON lines, rotates at a size limit and keeps a fixed number of files, so log growth is bounded.
- **Requirements:** OPS-01, OPS-02, SEC-01.

## D-10 — Platform minimums

- **Decision:** macOS 15 and iOS/iPadOS 18, which provide Observation, Synchronization (`Mutex`) and mature App Intents. Language mode is Swift 6, and the toolchain is pinned to 6.4.2 (`.swift-version`).
- **Requirements:** ARCH-01, APPLE-01.

## D-11 — Supported iCalendar subset (CAL-01 documented subset)

- **Components:** `VCALENDAR`, `VEVENT` and `VTIMEZONE` (with `STANDARD`/`DAYLIGHT` observances). `VTODO`, `VJOURNAL`, `VFREEBUSY` and `VALARM` are ignored.
- **Properties:** `UID`, `DTSTART`, `DTEND`, `DURATION`, `SUMMARY`, `LOCATION`, `DESCRIPTION`, `STATUS` (`CANCELLED`, `TENTATIVE`, otherwise confirmed), `TRANSP` (`TRANSPARENT` makes the time free), `SEQUENCE`, `LAST-MODIFIED`, `RRULE`, `RDATE` (DATE or DATE-TIME values), `EXDATE`, `RECURRENCE-ID` (overrides and cancelled instances) and `X-WR-CALNAME`.
- **Time semantics:**
  - UTC (`Z`), IANA `TZID`s, and embedded `VTIMEZONE` definitions, including Windows-style names such as "Eastern Standard Time", evaluated from their own rules.
  - Floating times are interpreted in the zone configured for the subscription.
  - All-day values use `VALUE=DATE`.
  - Day-based durations keep the local time across daylight-saving changes.
- **RRULE:**
  - `FREQ=DAILY|WEEKLY|MONTHLY|YEARLY`, with `INTERVAL`, `COUNT` and `UNTIL`.
  - `BYDAY`, with ordinals for `MONTHLY`/`YEARLY` (relative to the month when `BYMONTH` is present, otherwise to the year).
  - `BYMONTHDAY`, including negative values, plus `BYMONTH`, `BYSETPOS` and `WKST`.
- **Outside the subset:** `FREQ=SECONDLY|MINUTELY|HOURLY`; `BYHOUR`, `BYMINUTE`, `BYSECOND`, `BYYEARDAY` and `BYWEEKNO`; `BYDAY` ordinals with `DAILY`/`WEEKLY`; `BYMONTHDAY` with `WEEKLY`; `RDATE;VALUE=PERIOD`; `RECURRENCE-ID;RANGE=THISANDFUTURE`.
  - These produce a visible warning and mark the calendar's availability uncertain. Only the first occurrence is shown; a series is never silently turned into a one-off event.
  - An unknown `TZID` is interpreted in the floating zone, with a warning and uncertainty.
- **Bounds (`ICalendarLimits`):** input bytes, line length, line count, nesting depth, events, occurrences per event (1,000), total occurrences (20,000) and recurrence iterations (50,000). Hitting one produces a warning and uncertainty.
- **Export:** `.ics` writes UTC `DATE-TIME` or `VALUE=DATE`, with escaped text and 75-octet folding. Importing it into a calendar stays an owner action (EVENT-01).
- **Occurrence identity (amended in Phase 4):**
  - a one-off event (no `RRULE` or `RDATE`) has the stable key `single`, so moving it is reconciled as a change to the same occurrence, not as a removal plus an addition;
  - instances of a series are keyed by their original start, which an override carries as its `RECURRENCE-ID`, so moving one instance keeps its key;
  - an override whose series is not in the feed keeps its `RECURRENCE-ID` key.

## D-12 — XML and HTML parsing hardening (SEC-02)

- **libxml2 options:** `XML_PARSE_NONET`, never `NOENT`/`DTDLOAD`/`DTDATTR`/`HUGE`. A process-wide external-entity loader refuses every load.
- **DOCTYPE handling:**
  - Documents whose internal subset declares entities are refused, which covers entity-expansion attacks.
  - A `DOCTYPE` that only names an external DTD is accepted, but the DTD is never fetched or used.
- **Undefined entity references:** before parsing, these are rewritten outside CDATA and comments. Common HTML names become numeric character references; other names stay visible as literal text.
  - **Evidence:** in Phase 2 verification, libxml2's recovery mode dropped `&nbsp;` together with the following text, the same loss seen with FoundationXML during setup. With the rewrite, the text is kept, and the feed warns how many references were rewritten.
- **Malformed feeds:** read with recovery and labeled "not well-formed", never treated as complete.

## D-13 — Character sets (REC-SYS-04 used)

- **Decoding:** Foundation for UTF-8/16, US-ASCII, ISO-8859-1/2, Windows-1250–1254, Shift_JIS and ISO-2022-JP; platform `iconv` for others, such as EUC-JP, GBK/GB18030, Big5, EUC-KR, KOI8-R, ISO-8859-3…16 and Windows-1255–1258.
- **Unsupported or invalid text:** becomes a visible marker, never silently garbled.
- **Linking:** `iconv` comes from glibc on Linux; on Apple platforms the target links `libiconv`. The macOS link is not verified (`NOT_RUN_ENVIRONMENT`).
- **Evidence:** a sandbox probe showed that Foundation on Linux decodes Windows-1252, ISO-8859-2, Shift_JIS, ISO-2022-JP, UTF-16LE and Windows-1251, but not EUC-JP; `iconv_open("UTF-8", "GBK")` succeeded.

## D-14 — HTML to text

- **Dropped:** scripts, styles, frames, objects, media, forms and images. Images become `[image: alt]` when they have alt text.
- **Links:** collected and never fetched.
- **Layout:** block elements become line breaks, and the output is collapsed and bounded.
- **Fallback:** if libxml2 cannot parse a document at all, the visible tag-stripped text is used, never an empty result.

## D-15 — Deterministic planner details (PLAN-02, PLAN-03)

- **Defaults:**
  - maximum allocation 75% of free time;
  - idea exploration budget 60 minutes a day;
  - default durations 30 minutes;
  - buffer 0 minutes, applied around busy events only when configured; travel time is never invented.
- **Today:** time before `now`, rounded up to five minutes, is unavailable.
- **Reason precedence:** an item that fits nowhere is reported as having no free interval (before its deadline, when it has one) rather than as hitting the allocation cap.
- **Preserved blocks:** locked and completed blocks are kept exactly. Accepted blocks are kept unless they now conflict, in which case they are re-placed with a warning: the block is proposed again at its new time, and the reminder for the old time is cancelled.
- **Revisions:** a recomputation that changes no block, unscheduled item or availability keeps the stored revision. So the warning and the explanation of the last change stay until the plan next changes. The planner's other warnings follow from the blocks, which include the calendar's events, and from availability (Phase T).
- **Availability:** notes on a cancelled occurrence, such as the removal note a complete refresh leaves, do not make the day uncertain (Phase T).
- **Rejections:** a rejected suggestion is remembered by subject plus a fingerprint of duration, deadline, priority and date.
- **Evidence:** the §16.2 fixture produced task 09:00–09:30 and idea 09:30–10:00. After the 09:00–09:30 event was added, it produced task 09:30–10:00 and idea 11:00–11:30.

## D-16 — Reminder rules (REM-01, REM-02)

- **Occurrence keys:** include the subject's change sequence, so changing a deadline yields new reminders and makes the old ones obsolete.
- **Newly discovered commitments:** only receive reminders still in the future. If every offset has passed but the deadline has not, a single "soon" reminder is created instead. This happens only when no offset reminder exists for the deadline, so a commitment whose last offset reminder is due never gets a second one (Phase T).
- **Date-only deadlines:** reminded only at a configured local time.
- **Once-per-day rules:** overdue reminders at most once per local day (default 09:00), and proposal follow-ups at most once per day.
- **Plan blocks:** reminders 10 minutes before an accepted or locked block.

## D-17 — Urgency, Time Sensitive and calls (CALL-01, NOTIFY-06)

- **Urgent deadline:** confirmed, high or urgent priority, a timed deadline within the window (15 minutes), and the task still active. Model wording never counts.
- **Time Sensitive:**
  - Used only for the reminder category and only with the owner's opt-in.
  - A device can opt out, which downgrades the notification to `active`.
  - It never affects quiet hours, recipients or limits.
- **Calls:**
  - A call requires every CALL-01 condition: enabled, the approved number, confirmed, high priority, the urgency window, still active, an outstanding earlier reminder, outside quiet hours, within daily limits, and not provisional.
  - The decision lists each unmet condition.
  - An earlier reminder counts only if it reached a provider or was presented locally.

## D-18 — Brief composition (BRIEF-01, BRIEF-02, BRIEF-04)

- **Construction:** a deterministic template. Both versions are rendered from the same items, so material items (commitments, deadlines, unresolved events, changes, source failures, uncertainty) always appear in both.
- **Spoken version:** no URLs or identifiers.
- **Source honesty:** "Could not check …" for failing or stale sources is distinct from "Checked, nothing new to report: …". The owner's own shares ("Shared by the owner") are not a checked source, because nothing synchronizes them, so they appear in neither list (Phase 9).
- **Length:** optional items are dropped by priority to meet the target length (default 220 words); omitted items stay in the full view: the API returns them as the brief's `omittedItems`, and the apps list them under the brief (Phase 9).
- **Spoken duration:** an estimate, words ÷ words-per-minute (default 150).

## D-19 — Extraction validation (MODEL-02, MODEL-03, MAIL-02)

- **Evidence quotes:** must occur in the content that was sent, ignoring case and whitespace; otherwise the item is rejected.
- **Confirmation:**
  - "confirmed" survives only when the quote comes from the owner's own text, such as the note above a forward.
  - For CC'd or unknown-sender mail, items are never confirmed and never addressed to the owner.
- **Dates:** resolved against the message time and the planning zone; ambiguity stays unresolved with its candidates. Dates outside −1 year … +5 years are rejected.
- **Bounds:** durations 1–1,440 minutes; response at most 64 KiB and 25 items.
- **Repair:** an invalid payload gets one repair request, then the extraction fails.
- **Data sharing:** checked before anything is sent. Remote providers receive minimized text, with email addresses, links and phone numbers replaced.
- **Deterministic provider:** labeled `deterministic-rules`, so its output is never presented as live inference.

## D-20 — Event matching thresholds (EVENT-01)

- **Title similarity:** Jaccard similarity of folded title tokens, with filler words removed.
- **States:**
  - `matched`: the same UID, or similarity ≥ 0.8 with a start within five minutes.
  - `possibleMatch`: similarity ≥ 0.5 on the same local day, or the same start with similarity ≥ 0.3.
  - `notFound`: otherwise.
- **Owner decisions:** dismissed and matched are kept. "Owner reports added" stays until a matching occurrence appears.

## D-21 — News ranking (NEWS-01)

- **Selection:** an item needs an interest match or positive feedback. Muted sources and topics are excluded, and "less like this" items are dropped.
- **Duplicates:** removed by canonical URL (lower-cased host, no `www.`, no fragment, no tracking parameters) and by 80% title-word overlap.
- **Score:** interest matches × recency (24-hour half-life) × source weight × 0.8 for title-only items.
- **Reasons:** each selected item carries a short reason, and title-only items are labeled.

## D-22 — Record storage design (DATA-02, DATA-04, MAIL-02)

- **Records:** each collection is a table of JSON record bodies (`DomainJSON`, millisecond instants) plus the indexed columns its entity declares (`LisaPorts/EntityIndexes.swift`).
- **Queries:** may name only declared fields (plus `id`, `revision`, `updated_at`), and every value is a bound parameter.
- **Deduplication:** unique natural keys enforce it. Examples:
  - per-source email key;
  - occurrence key (source, UID, original start);
  - capture request key: the caller and the request ID (`<principal>:<request ID>`, since schema v4; D-35);
  - reminder and notification occurrence keys;
  - delivery idempotency key;
  - device installation and credential verifier.
- **Updates:** succeed only when the stored revision equals the caller's (optimistic concurrency); the stored revision then increases by one.
- **Connection:** one serialized connection per store with `journal_mode=WAL`, `synchronous=FULL` (an outbox intent is durable before any side effect), `foreign_keys=ON` and `trusted_schema=OFF`. The database file is created with mode 0600.
- **Search index:** none in R1. Deleting an item invalidates the generated plans and briefs that referenced it, which are regenerated (DATA-05).

## D-23 — Migrations, backups and restore (DATA-02, DATA-05)

- **Migrations:** append-only SQL, one transaction each, including the `user_version` change.
  - v1: core collections.
  - v2: devices and notification occurrences.
  - v3: idempotency records, plus a `deliveries.payload_key` column backfilled from stored JSON.
  - v4: the unique capture `request_id` column holds the caller and the request ID, derived from each stored record, so two callers may use the same ID (D-35).
- **Before migrating:** an existing database is copied to `<db>.pre-migration-v<n>-<ms>.sqlite`.
- **Failures:** a failed migration rolls back and reports; the database is never recreated or discarded. A database with a newer schema is refused.
- **Schema check:** at open, the code checks that every collection and indexed column it expects exists.
- **Backups:** use SQLite's online backup API and write a manifest (format, schema version, creation time, application version, record counts).
- **Restore:** checks the manifest format, schema version, integrity and the backup's own `user_version`, then moves the current database aside (`.before-restore-<ms>`, never deleted) before copying the backup into place.
- **Evidence (temporary checks):**
  - a v1 database with a delivery migrated to v3, and the backfilled `payload_key` found the record;
  - a broken v4 left the schema at v3, the data intact and no partial tables (before the real v4 existed);
  - `user_version` 99 was refused;
  - restore returned the pre-backup state and kept the replaced file.

## D-24 — Raw content retention (DATA-05)

- **Storage:** raw source bytes (messages, feed documents) live in a separate `raw_content` table, referenced from evidence by `RawContentRef`.
- **Retention:** purging by storage time never touches records, so retention of raw content and of generated records can differ. The settings are documented in `docs/OPERATIONS.md` (Phase 5).

## D-25 — Additional direct dependencies (ARCH-02)

- **Decision:** a few modules declare one more direct dependency than plan §5.1 lists. Each new edge points to an earlier row, so the graph stays acyclic:
  - `LisaMatching` and `LisaInference` → `LisaTime`, for local dates and date resolution;
  - `LisaPorts` → `LisaRedaction`, because a push message carries the device token as `Sensitive<String>`;
  - `LisaReview` → `LisaTime`, and `LisaApplication` → `LisaTime` and `LisaLogging`, for the injected clock and logger.
- **Phase 5 additions**, again only edges to earlier rows or new modules placed before their users:
  - `LisaAPI` → `LisaTime`, `LisaLogging`, `LisaCrypto`, `LisaPorts`, `LisaAgenda`, `LisaDevices` and `LisaOwnerData`, for the types in the facade's signatures and SHA-256 request fingerprints;
  - `LisaRuntime` → `LisaDomain`, `LisaIngestion` and `LisaOwnerData`;
  - `LisaHost` → the service and adapter modules it composes, plus `LisaConfig`, `LisaMIME` and `LisaICalendar` for the configured limits;
  - `LisaDemo` → the modules its scenario drives;
  - `LisaCLI` → `LisaConfig`, `LisaHost`, `LisaClient`, `LisaDemo` and swift-argument-parser.
- **New modules:** `LisaLocalSources` (D-37) sits before `LisaHost`. `LisaFixtures` is rooted at `Fixtures/`, as plan §5.1 says.
- **Why:** declaring every imported module keeps the dependency graph explicit; nothing relies on a transitive import.

## D-26 — Delivery outbox processing (REM-03, NOTIFY-03, EMAIL-01, CALL-01)

- **Durability:** a delivery is recorded in the same transaction as its decision. A worker claims due deliveries under a lease and opens a *preparing* attempt. Before any transport call, it durably marks the attempt *submitting*.
- **Send-time re-checks:** the payload owner (`LisaAgenda`) re-derives the content when the delivery is sent. Anything resolved, superseded, snoozed, deleted or expired is suppressed with a reason. The outbox then enforces recipients independently of any content:
  - email: only to owner-approved addresses, and only while email is enabled;
  - calls: only to the approved number, after the full CALL-01 gate;
  - notifications: only to an active, eligible device on its own transport.
- **Quiet hours:** notifications are deferred to the end of quiet hours if they are still valid then, and expire otherwise. Calls are refused by the call gate during quiet hours. Email is not an interruption and is not deferred.
- **Attempts:** every claim that reaches content preparation counts toward the attempt limit, including attempts interrupted by a restart, so a crash loop cannot retry forever. A quiet-hours deferral removes its attempt because nothing was sent. Both lease recovery and claiming enforce the limit (Phase T):
  - a delivery whose interrupted attempt was its last fails with "the host stopped before it was sent; the attempt limit was reached";
  - a pending delivery that has already used every attempt fails when claimed, with "the attempt limit was reached".
- **Result classification:**
  - not sent and throttled: retried with exponential backoff and jitter, inside the attempt limit and the validity window;
  - rejected: failed. A rejection that invalidates the recipient deactivates the device token through `DeviceTokenFeedback`;
  - unknown, or a lease that expired while submitting: *outcome unknown*, never resent automatically.
- **No silent downgrade:** a live delivery on a channel without a live transport fails with a configuration reason. It is never captured as a dry run or sent another way.
- **Dry runs:** dry-run captures record the intended recipient, subject and content, but never a device token. They count toward call limits, so dry runs show the same limits as live operation.
- **Receipts:** "confirmed delivered" is set only when a device reports the notification as presented.

## D-27 — Notification occurrences (NOTIFY-01, NOTIFY-03, plan §6.4)

- **Reminder occurrence key:** `reminder:<id>:<firing instant>`. A snoozed reminder fires again as a new occurrence.
- **Important change occurrence key:** `commitmentChange:<subject>:<change sequence>`. It is recorded for changes, cancellations and removals of non-tentative calendar events that have not ended more than an hour ago and start within 48 hours. Changes the owner makes to a task are not notified back to the owner; closing a task resolves its notifications.
- **Brief availability occurrence key:** `brief:<local date>:<zone>`, at most one per day by policy. The same record marks the day's brief as dispatched. A brief missed beyond the catch-up window is recorded as an expired occurrence with an audit event, and nothing is sent.
- **Routing:** every active registration gets a delivery record. A device that cannot receive a notification gets a *suppressed* record with the reason (permission, preferences, category, no active token).
- **Collapse key:** the raw key is stored. The APNs adapter sends a fixed-length digest of it.

## D-28 — Call escalation (CALL-01, REM-01)

- **Queueing:** an urgent confirmed deadline queues the call five minutes after the reminder notification, so an acknowledgement in that window suppresses the call.
- **Gate at send time:** the whole CALL-01 gate is evaluated when the call is sent. The "earlier reminder outstanding" condition comes from stored reminder states and delivery outcomes, never from a missing push acknowledgement alone:
  - a reminder counts only if one of its notification or email deliveries was accepted by a provider or presented locally (D-17, plan §6.8);
  - failed, unknown, pending and dry-run deliveries reached no one, so they never count. When every reminder channel is a dry run and nothing was presented locally, a call is refused.
- **Classification:** the Time Sensitive level never authorizes a call.

## D-29 — Pairing and device credentials (NOTIFY-02, SEC-03)

- **Pairing codes:** live only in host memory for 10 minutes. Each is eight Crockford base-32 characters and single use. Five failed attempts discard every pending code.
- **Credentials:** a 256-bit random credential is shown to the device once. The host stores its SHA-256 verifier and compares in constant time (swift-crypto, REC-DEP-06).
- **Push tokens:**
  - accepted only from an authenticated registration, for a configured topic and environment, and only for the registration's own app: the topic must be the app identifier it paired with, never another configured app's (a 403);
  - the last five replaced tokens are kept;
  - provider "unregistered" reports apply only when their timestamp is newer than the token's registration.
- **Mac app:** its embedded host registers as a local-notification installation.

## D-30 — Preference values and authority (MEM-01)

- **Value formats:**
  - times: `HH:MM`;
  - windows: `[daily|weekdays|weekend|mon,tue…] HH:MM-HH:MM`;
  - quiet hours: one daily range;
  - lists: entries or comma-separated text;
  - phone numbers: E.164;
  - the model endpoint: https or loopback;
  - data sharing: `none`, `localOnly` or `remoteMinimized` (the inference module's `ModelDataSharing` values; corrected in Phase 5).
- **Exploration frequency:** a frequency of n per week becomes a daily idea budget of duration × n ÷ 7 minutes.
- **Authority:**
  - explicit values replace inferred ones, never the reverse;
  - inferred values take effect only after the owner confirms them;
  - inference is refused for consequential keys;
  - paired devices cannot set consequential keys;
  - model keys configure the host and do not map to owner settings.
- **Effective settings:** the configuration file overlaid with effective preferences, and the `SettingsSource` every service reads.

## D-31 — Captures, deletion, export and retention (IDEA-01, DATA-04, DATA-05)

- **Captures:**
  - idempotent per caller and request ID: another device's capture with the same ID is a new capture (D-35);
  - an idea is stored verbatim at once, before any interpretation;
  - shared links and text become shared news items under the "Shared by the owner" source. Sharing the same address again (case-insensitive scheme and host, fragment ignored) links to the same item.
- **Deletion:**
  - deleting a capture also deletes its idea, and the reverse;
  - deleting an email or news item deletes its evidence and raw content, and unlinks tasks and proposals, which keep their text;
  - stored briefs drop items that cite deleted records and are marked stale for regeneration;
  - disabling a source states whether imported records are kept; if not, they are deleted with their raw content.
- **Export:** format `lisa-export` version 1, with the schema and application versions. Device credential verifiers and push tokens are never exported.
- **Retention defaults:**
  - raw content: 90 days;
  - final delivery history: 180 days;
  - audit records: 365 days;
  - unshared, unrated feed items: 30 days;
  - zero keeps a category indefinitely;
  - logs rotate by size (D-09).

## D-32 — Ingestion and reconciliation (INGEST-01, MAIL-02, CAL-02, NEWS-01)

- **Runner:**
  - each page is stored in the transaction that advances the cursor;
  - a source counts as freshly synchronized only after its last page;
  - failures are classified on the source, and the cursor stays put;
  - the most recent capability and parse notes are kept on the source.
- **Mail:**
  - deduplicated by the stable per-source message key, and by Message-ID across all sources (made global in Phase 5, so a message imported through a second source is never stored or extracted twice);
  - owner addressing comes from the owner's approved addresses: forwarded by the owner, sent by the owner, direct, carbon copy, or unknown sender;
  - the owner's own words (the note above a forward, or the body of a message the owner sent) are stored separately as the only text that can confirm a commitment;
  - attached invitations become event proposals without a model;
  - Message-ID duplicates, already stored or earlier in the same batch, are recognized before raw content is kept, so a duplicate leaves no copy that deleting the message could not remove (Phase T). Known limit: if the same message arrives through another source between preparation and commit, or the commit fails, its raw bytes stay until raw-content retention purges them, which never happens when that retention is zero.
- **Calendar:**
  - additions and material changes increase the occurrence's change sequence;
  - only a complete snapshot can cancel missing occurrences, and only inside the expansion window (7 days back, 120 days ahead);
  - a failed or partial retrieval changes nothing it did not see;
  - a local source fails the refresh instead of returning an incomplete snapshot (Phase T): a configured file that is missing or unreadable fails with class `configuration`, and a snapshot file over the size limit fails with class `partial`. Nothing is cancelled either way. Mail directories are incremental, so an oversized message file is skipped there with a visible note.
- **News:** keys are per source; cross-source duplicates are grouped by ranking.

## D-33 — Extraction results (MAIL-02, EVENT-01, MODEL-03, MODEL-04)

- **Mapping of validated items:**
  - commitments and requests addressed to the owner become tasks, with the item's confirmation;
  - requests also mark the email for attention;
  - meetings become event proposals with their uncertainty;
  - changes and information become attention notes for the brief.
- **Reprocessing:** a task re-extracted from the same evidence with the same title is updated, never duplicated, and fields the owner corrected are left untouched. "The same title" is the title the extraction gave the task, which the task keeps as `extractedTitle`, so a task the owner renamed is still recognized (Phase T). Matching compares the stored title, which is at most 200 characters.
- **Without a usable model:** the email waits as "awaiting model" instead of being guessed.

## D-34 — Transaction discipline (DATA-02, OPS-02)

- **Rule:** code inside a store transaction uses only that transaction. Effective settings (which read preferences) and raw content are read or written before or after it; batch processors read settings in their preparation step.
- **Guard:** `SQLiteDatabase` detects use of the connection from inside one of its own transactions on the same thread and fails with `SQLITE_MISUSE`, instead of deadlocking on its lock. Phase 4 verification found exactly this deadlock in ingestion before the rule was applied.

## D-35 — API contract and router (API-01–API-03)

- **Contract:** `LisaAPIContract` depends on Foundation only. It defines every route, request and response type, the error model, pagination, the push-payload schema, and the notification category and action identifiers. Clients never see domain types.
- **Routes:** the API-02 list, plus documented extensions:
  - creating tasks;
  - editing ideas;
  - plan-block actions;
  - listing reminders;
  - notification actions;
  - a proposal's `.ics` file;
  - pairing codes;
  - export.
- **Callers:** the in-process transport is trusted as the local owner. Every other caller authenticates with a device credential (`Authorization: Bearer`), or with the owner credential that the network phase adds. The pairing route is authenticated by its one-time code.
- **Request identities:**
  - every mutation carries `Lisa-Request-ID` (8–128 letters, digits or `._:-`);
  - the ledger keys requests by caller and ID, and fingerprints the method, path, query and body with SHA-256;
  - captures are matched by caller and ID too, so the same ID from two devices makes two captures;
  - a retry replays the recorded answer; reusing an ID for a different request is a 422;
  - definite answers (2xx, 400, 403, 404, 409, 413) are kept for 30 days, while 401, 429 and 5xx are retried for real;
  - the router checks the body size after authentication and inside the ledger, so its 413 is replayed. The network server refuses an oversized body before reading it, so that 413 never reaches the router and is not recorded;
  - concurrent duplicates wait for the first;
  - pairing responses carry a credential or a pairing code, so they are never recorded.
- **Revision checks:** task and idea patches, proposal actions, plan-block actions and device preferences require the revision the client saw; a mismatch is a 409 with the current revision.
- **Limits and errors:**
  - pages of at most 200, with a stable cursor (the last record ID);
  - request bodies of at most 256 KiB;
  - a fixed one-minute window per caller (300 requests; anonymous callers get a tenth);
  - typed error codes with distinct statuses; messages never echo secrets or private content.

## D-36 — Host composition and runtime (ARCH-03, OPS-01, OPS-02)

- **Single writer:** an exclusive `flock` on `<data directory>/lisa.lock`, released by the operating system if the process dies. A second writer fails with the owner's process ID and mode.
- **Startup order:** the host opens in plan §5.2 order, then recovers after downtime: expired leases first, then missed reminders.
- **No silent substitution:**
  - live delivery on a channel without an adapter refuses to start instead of falling back to a dry run;
  - a configured source whose adapter is not in the build is registered and marked unavailable;
  - a missing remote model adapter leaves email "awaiting model".
- **Cycle:**
  - due sources run with bounded concurrency, isolated from each other;
  - failures back off exponentially with jitter, never earlier than a provider's retry-after;
  - then the application cycle runs, and daily maintenance (retention and ledger pruning).
- **Persistence:** schedules persist in `runtime-state.json`, and dry-run captures in `dry-run/captures.jsonl` (owner-only, bounded).
- **Shutdown:** SIGINT and SIGTERM end the loop after the current cycle.

## D-37 — Local directory sources (INGEST-01, CLI-01, DEMO-01)

- **New module:** `LisaLocalSources`, not in plan §5.1, imports local files for `lisa import` and the offline demo:
  - `.eml` mail, read incrementally by file name;
  - `.ics` calendars and RSS/Atom feeds, read as complete snapshots.
- **File handling:** regular files only, without following symbolic links or descending into subdirectories, within the sync limits. An oversized file is skipped with a note.
- **Effect on later phases:** `LisaCalendarFeeds` (Phase 6) therefore covers HTTPS subscriptions only.

## D-38 — Push payload (NOTIFY-04, NOTIFY-06)

- **Source:** keys verified on 2026-11-16 against Apple's "Generating a remote notification" and "Sending notification requests to APNs" (official DocC JSON).
- **`aps` dictionary:** `alert` with `title-loc-key` and `loc-key`, plus `category`, `thread-id`, `sound: "default"`, and `interruption-level` `active` or `time-sensitive`. There are no silent, badge or critical keys.
- **Item titles:** a device that opted in to titles gets the `<CATEGORY>_BODY_TITLED` localization key, with the truncated title as its only `loc-args` value.
- **Custom data:** the `lisa` object holds only a schema version, the kind, and opaque notification and subject identifiers with the subject revision.
- **Size:** payloads stay under 4 KB (4,096 bytes), and collapse identifiers within 64 bytes.

## D-39 — Command-line interface and offline demonstration (CLI-01, DEMO-01, CFG-02)

- **`lisa` commands:**
  - `doctor`, `demo`, `run-once`, `import`, `capture`, `plan`, `brief`, `status`, `export`, `backup` and `restore`;
  - `device` (`pair-code`, `list`, `revoke`), `task`, `reminder`, `proposal` and `preference`.

  `serve` and client mode arrive with the network server (Phase 7).
- **Paths:** the configuration file is `--config`, then `$LISA_CONFIG`, then `~/.config/lisa/config.json5`. `--data-dir` overrides the configured directory.
- **Lock:** every command takes the single-writer lock, so while another runtime owns the directory it exits with code 4 instead of competing.
- **Exit codes:** 0 success, 1 failure, 3 invalid configuration, 4 data directory in use, 5 checks failed, 6 host refused to start, 64 usage error.
- **Client path:** commands act through the owner's in-process client, exactly the path the apps use.
- **Demonstration:**
  - It runs only in a new or empty directory, so it can never touch real data.
  - Its clock is fixed at 2026-11-16 08:00 America/New_York, its identities and fixtures are synthetic and labeled, every channel is dry-run, and extraction uses the rule-based provider.
  - Two synthetic devices pair, register and acknowledge through the same API path real devices use.
  - It restarts once, and fails any check whose evidence is missing.

## D-40 — Defects found and fixed in Phase 5

- **Recurrence durations (CAL-01).** Every repeat after the first was measured from its own start to the series' DTEND, so repeats lasted zero minutes and looked like free time to the planner. Instances now use the series' own duration; overrides and one-off events keep their own.
- **CRLF lines (MAIL-01).** Swift treats `"\r\n"` as one character, so `components(separatedBy: "\n")` did not split it. HTML-converted text kept CRLF, and a `Due:` line in an HTML paragraph never reached its task. HTML text and mail text are now normalized, and line-based readers split on any newline.
- **Feed raw content (DATA-05).** The feed document was stored on every synchronization, even when every entry was already known. It is now kept only when an entry is new.
- **Cross-source duplicates (L05).** Message-IDs were deduplicated per source, so importing a message through a second source stored it, and extracted its commitments, twice. They are now deduplicated across sources (D-32).

## D-41 — HTTP boundary and the libcurl layer (ARCH-01, SEC-02, NOTIFY-04)

- **Modules.**
  - `LisaHTTP` holds the protocol and the policies: requests, responses, classified failures, URL, redirect and address policy, and `Retry-After`. It uses Foundation only; the plan allowed LisaTime, but nothing needed it.
  - `LisaCurl` implements it with libcurl 8.14.1, and adds SMTP submission and the IMAP session hand-over.
  - Adapters depend only on the protocol, so the same code runs against a scripted test double.
- **C boundary.**
  - `CCurl` is the system-library module map. It links `curl` directly, because SwiftPM drops pkg-config's `-isystem` flag.
  - `CCurlShim` exposes plain C types only, so libcurl's declarations come from `CCurl` alone. It wraps the variadic `curl_easy_setopt` and `curl_easy_getinfo`, and holds the callbacks for address checks, cancellation and socket waits.
- **Address checks (SEC-02).**
  - Every resolved address is checked in `CURLOPT_OPENSOCKETFUNCTION` before a socket opens. The connected address is checked again in `CURLOPT_PREREQFUNCTION` before any request byte is sent, which also covers reused connections.
  - Address classes follow RFC 6890. IPv6 is allowed only within `2000::/3`, minus documentation, 6to4 and protocol blocks. IPv4-mapped and NAT64 (RFC 6052) addresses are judged by their IPv4 part.
  - `publicOnly` is the default. `allowLocalNetworks` applies only to an endpoint configured with a loopback or private literal or `localhost`. `loopbackOnly` is the only policy that allows plain http, for a model server on the same machine.
  - Link-local addresses, including cloud metadata, are refused under every policy.
  - The live IANA registry needed a sandbox approval, so RFC 6890 was used.
- **No proxy.** `CURLOPT_PROXY` is the empty string, so proxy environment variables are ignored. Behind a proxy, the address Lisa checks would be the proxy's.
- **TLS.**
  - TLS 1.2 or later is required (libcurl 8.14.1 itself allows TLS 1.0). Peer and host verification are always on, against the system trust store.
  - `trustStorePath` replaces the trust store only for loopback verification against a synthetic CA. The host never sets it from configuration.
- **HTTP/2-only requests (NOTIFY-04).**
  - They use `CURL_HTTP_VERSION_2_PRIOR_KNOWLEDGE` instead of the plan's `2TLS`. With `2TLS`, libcurl falls back to HTTP/1.1 and may already have sent the request before the version can be checked. With prior knowledge over HTTPS, libcurl 8.10.0 and later offer only `h2`.
  - `CURLINFO_HTTP_VERSION` is checked after every exchange. HTTP/2-only requests need libcurl ≥ 8.10.0 with HTTP/2, checked at run time; without that they fail as unsupported before anything is sent.
  - libcurl still speaks h2 to a TLS server that selects no ALPN protocol at all. Such an exchange fails and is reported as possibly sent (seen on loopback).
- **Sent or not.**
  - A failure counts as "may have been sent" once the pre-request check has passed or any response byte has arrived.
  - libcurl silently resends a request on a new connection when a reused one dies without a response (curl 8.14.1 `transfer.c`). The gate therefore lets POST and PATCH go out at most once per exchange. A refused resend is reported as a lost connection after sending, so the outcome is unknown and never resent automatically.
  - The harness shows that libcurl does resend a GET in that situation, and that a POST is sent once.
- **Limits.**
  - Body and header sizes are enforced in the write and header callbacks.
  - Total and connect timeouts apply, and cancellation works through the progress callback.
  - Headers containing CR, LF or NUL, and malformed header names, are refused, because libcurl sends header strings verbatim.
- **Redirects.**
  - libcurl never follows redirects itself. `HTTPRedirects` follows them only when the request allows it, and re-validates every hop with the URL policy.
  - Methods are rewritten per RFC 9110 §15.4. Credentials are dropped when a hop leaves the origin.
- **Threads.** Each blocking libcurl call runs on its own thread, never on Swift's cooperative pool. A handle is never shared between threads; idle handles and their connections are pooled and reset.
- **Mail.**
  - IMAP and SMTP use implicit TLS or required STARTTLS (`CURLUSESSL_ALL`); there is no plaintext mode.
  - Authentication uses libcurl's negotiation over the verified connection. Forcing `AUTH=PLAIN` would remove IMAP's `LOGIN` fallback (`lib/imap.c`).
  - libcurl sends no LOGOUT when cleaning up a connect-only session (M6a), so LisaIMAP sends its own. The EHLO name is always set, so this machine's host name is never sent.

## D-42 — Network adapters (CAL-01, NEWS-01–NEWS-03, MAIL-01, MAIL-02, EMAIL-01, CALL-01, MODEL-01, NOTIFY-04)

- **Shared source support.** `LisaHTTPSources` is a module added to the plan, with `package` access. It holds the address resolution (public URL or a secret read at use time), the conditional-request cursor, representation headers, status classification and the pass deadline. Its first versions were duplicated in both feed modules; one copy replaced both.
- **Calendar and news feeds.**
  - Requests are conditional GETs (ETag and Last-Modified), limited to public addresses, following at most three re-validated redirects.
  - A 304 changes nothing: it is never a snapshot, so no event is removed.
  - Validators expire after 6 hours (calendars) and 24 hours (news), forcing a full download.
  - Content is checked before ingestion. Private addresses never appear in errors.
- **Owner-initiated retrieval (NEWS-01, SEC-02).**
  - `OwnerPageRetriever` fetches a link the owner or a paired device captured: one https GET, public addresses only, text through LisaHTMLText, no subresources.
  - Apple News items and links found in content are never fetched.
  - It was connected to the capture workflow in Phase 7 (D-46).
- **X.**
  - Reads a selected account through API v2 with an app bearer token, with a `since_id` cursor and bounded pagination.
  - The OpenAPI spec names the fields parameter `post.fields`, while the guides and changelog say `tweet.fields`. Lisa sends `tweet.fields` from one place; this needs a live check.
  - The first synchronization reads only the newest page.
- **Discord.**
  - Reads a channel through REST API v10 as a bot, with an `after` cursor and rate-limit gates.
  - Messages withheld by the `MESSAGE_CONTENT` intent are never stored as empty posts. A capability note explains them, or the source fails as `capabilityDenied` when nothing is readable.
- **IMAP (M6a passed: option C).**
  - Lisa sends only `EXAMINE`, windowed `UID SEARCH`, a size-only `UID FETCH`, `UID FETCH … BODY.PEEK[]` and `LOGOUT`. The size probe and LOGOUT were added to the plan's list.
  - EXAMINE must report `READ-ONLY`. The cursor is (UIDVALIDITY, last UID); a UIDVALIDITY change resynchronizes, with duplicates removed by Message-ID.
  - Oversized messages are named, not downloaded. A message missing in the middle of a pass stops the cursor before it.
  - All seven checks of plan §7.3 passed against a synthetic loopback server. A live mailbox is not tested.
- **SMTP.**
  - Messages are composed with LisaMIME and submitted with `CurlSMTPSubmission`.
  - Results:
    - authentication failure → `rejected`, because repeated failed logins risk lockouts;
    - missing or failed TLS, or a connection failure → `notSent`;
    - 4xx → `temporarilyUnavailable`;
    - 5xx → `rejected`;
    - any failure after the complete message was handed over → `unknown`.
  - Non-ASCII subjects are shortened to about 39 bytes, because LisaMIME writes one unfolded encoded word.
- **Twilio.**
  - One Calls request with inline TwiML: escaped `<Say>`, never `Url`, at most 4,000 characters.
  - Results: 2xx → `accepted` with the call SID; 429 → `throttled`, which Twilio documents as unprocessed; other 4xx → `rejected`; 408 → `temporarilyUnavailable`.
  - 5xx and failures after the request was sent are `unknown`, because call creation has no idempotency key.
- **APNs (M6b passed).** The plan's §6 details were checked against Apple's pages. The differences, now implemented:
  - only `ExpiredProviderToken` regenerates the token (`InvalidProviderToken` is a configuration rejection);
  - 5xx responses are retried no sooner than 15 minutes later (`temporarilyUnavailable`);
  - every 410 invalidates the token, and its timestamp is in milliseconds;
  - priority is 10 for time-sensitive or actionable categories and 5 otherwise;
  - each environment may have its own key;
  - offline storage keeps one notification per app, "in most cases" the latest.

  On loopback, a real HTTP/2 exchange with nghttpd and the transport's exact headers and body were verified, and the JWT was checked with `openssl dgst -verify`.
- **OpenAI-compatible model.**
  - Sends Chat Completions with `model`, `messages`, `max_tokens` (switchable to `max_completion_tokens`), a clamped `temperature`, the `json_object` response format and `stream: false`.
  - The address policy and the model's location come from the endpoint, and no redirects are followed.
  - Minimization and validation stay in the extraction pipeline, as before.
- **Host composition.**
  - `SourceAccess` names each network source.
  - `HostAdapters` builds connectors, the model provider, and live transports only for channels set to live. A live channel whose adapter is missing or unusable stops startup.
  - `HostDiagnostics` reports readiness for `lisa doctor` without contacting any service.
  - The platform supplies the network stack (`HostNetwork`); harnesses inject a scripted client this way.

## D-43 — Defects found and fixed in Phase 6

- **Floating times (CAL-01).** Calendar reconciliation ignored each source's configured floating zone and always used the owner's zone. The processor now takes the source's zone.
- **Unchanged feeds.** An empty, non-snapshot batch (a 304) added the warning "not a complete snapshot"; it no longer does.
- **Secret store reflection (SEC-01).** Printing or dumping an `EnvironmentSecretStore` could show every environment value. Its description and mirror now show nothing.
- **Loopback policy.** `loopbackOnly` refused loopback and allowed public addresses; IPv6 literals kept their brackets, so `http://[::1]` was refused. Both are fixed.
- **Duplicate sends (external actions).** libcurl's automatic resend of POST requests is refused (D-41).
- **SMTP outcome.** A connection lost after the whole message was sent was reported as "not complete". It is now unknown.
- **Temporary provider failures.** APNs 5xx responses were recorded as "throttled by the provider". `TransportResult.temporarilyUnavailable` now carries the provider's reason and retry time.
- **Device tokens.** Registration assumed 32–200 characters and accepted fullwidth digits. It now accepts ASCII hexadecimal of any even length up to 1,024.
- **Private data in descriptions.** HTTP requests and headers now redact credentials and show only method, origin and header names. MIME's invalid-address error no longer contains the address.
- **libcurl cleanup.** libcurl can call back into Lisa from `curl_easy_cleanup`, so cleanup is now explicit while the callback state is still alive. Returned handles are reset first.

## D-44 — Network API server, local client mode and the model request budget (API-01–API-03, ARCH-03, CLI-01, MODEL-01)

- **Server.** `LisaAPIServer` serves HTTP/1.1 with swift-nio 2.105.0 and swift-nio-ssl 2.37.6, handling one request at a time per connection. It depends on `LisaAPIContract` only, not on `LisaAPI` as the plan's module table says; `LisaHost` maps each connection to the router's `RequestOrigin`, so the server holds no application types.
- **Two listeners.**
  - The device listener is at `api.bindAddress` and `api.port` (default `127.0.0.1:8765`).
  - The owner listener is on `127.0.0.1` with a free port, for the CLI in client mode.

  Plain HTTP is allowed only on loopback; any other address needs native TLS or a trusted reverse proxy. The configuration validator checks this, and the server checks it again. Bind addresses must be IP literals and are never resolved.
- **Authentication per listener.**
  - The device listener accepts device credentials, and pairing codes on `POST /v1/devices/pair`. It never accepts the owner credential, whatever the peer's address.
  - The owner listener accepts only the owner credential, and only from loopback peers.
  - Loopback is decided on raw address bytes, including IPv4-mapped IPv6 peers (NIO's sockets are always dual-stack). Behind a reverse proxy, no peer counts as local.
- **The owner credential.**
  - It is issued for each `lisa serve` run: 256 random bits, kept in memory only as a SHA-256 digest, compared in constant time and revoked at shutdown.
  - `lisa serve` writes it with the owner port to `<data directory>/run/owner-endpoint.json` and removes the file at shutdown. The file is mode 0600 in a 0700 directory, replaced atomically, and refused when other users can read it.
  - Client mode uses the file only when its process ID matches the owner of the data-directory lock, so a stale file is never used.
- **Client mode uses libcurl.** The CLI connects through `LoopbackOwnerTransport`:
  - only to 127.0.0.1, enforced by connect-time address checks;
  - with no proxy and no redirects;
  - with the Authorization header marked sensitive.

  The CLI is host-side code, so it uses the host's network stack (plan §5). The URLSession transport is for the companion apps (D-45).
- **TLS.**
  - The minimum is TLS 1.2; NIOSSL's default is 1.0.
  - TLS 1.2 is limited to ECDHE key exchange with AES-GCM or ChaCha20-Poly1305. The default list also offers RSA key exchange and CBC suites. TLS 1.3 uses BoringSSL's fixed suites.
  - ALPN is `http/1.1`; there are no client certificates and no renegotiation.
  - Encrypted private keys are refused at start-up, because BoringSSL would otherwise prompt for a passphrase on standard input.
- **HTTP behavior that NIO leaves to the application.**
  - **Parser errors.** An oversized request line or header fields get 431; NIO's default handler answers 400. Other parser errors get 400 and the connection is closed. llhttp's strict mode refuses `Content-Length` together with `Transfer-Encoding`, and repeated lengths.
  - **Body size.** Bodies over 256 KiB get 413. A declared oversized body is read and discarded, up to 1 MiB, so the client sees the answer; anything larger closes the connection.
  - **Expectations.** `Expect: 100-continue` is answered with 100 before the body is read (RFC 9110 §10.1.1). Any other expectation gets 417. Expectations in HTTP/1.0 requests are ignored.
  - **Methods and header fields.** Methods the API does not use get 405 with `Allow`. An HTTP/1.1 request without exactly one `Host` gets 400, as does a repeated `Authorization`, `Content-Type`, `Host`, `Expect` or `Lisa-Request-ID`.
  - **Request targets.** Percent-decoding is strict: `+` is not a space, `%2F` inside a segment is refused, and so are repeated query parameters. Clients encode targets with `APIRequest.encodedTarget()`, which uses only RFC 3986's unreserved characters.
  - **Timeouts.** NIO has none of its own. The first request head must arrive within 20 seconds of connecting, which also bounds the TLS handshake. A body must finish within 30 seconds of its head, and a kept-alive connection must start its next request within 30 seconds. Nothing is timed while the host prepares a response.
  - **Connections.** At most 64 at once; further ones are closed immediately.
  - **Response headers.** Every response carries `Cache-Control: no-store` and `X-Content-Type-Options: nosniff`. A 401 carries `WWW-Authenticate: Bearer realm="lisa"`.
- **Shutdown.**
  - The server stops accepting connections and sends each open one `ChannelShouldQuiesceEvent`, so requests in progress finish with `Connection: close`.
  - Connections still open after 5 seconds are closed. The runtime loop then stops and the data-directory lock is released.
  - `ServerQuiescingHelper` is not used, because it is in swift-nio-extras, which is not approved.
- **Resolved dependencies.**
  - `Package.resolved` gains swift-atomics 1.3.1, swift-collections 1.7.6, swift-nio 2.105.0, swift-nio-ssl 2.37.6 and swift-system 1.9.0.
  - swift-certificates, which swift-nio-ssl declares only for its own tests, is neither fetched nor pinned. The swift-crypto 5.1.1 conflict noted in the plan therefore does not arise.
- **The model request budget (MODEL-01).**
  - Every provider request, including the single repair attempt, is first reserved against `maxRequestsPerDay`.
  - The count is kept per owner-local day in `<data directory>/model-requests.json` (mode 0600), so a restart never resets it.
  - When the limit is reached, or the count cannot be read or written, items wait (MODEL-04). A damaged file, or one written by another version, is an error, never a reset.
  - The deterministic offline provider is not counted.

## D-45 — The companions' URLSession transport (API-01, NOTIFY-07)

- **Endpoint.** `HostEndpoint` accepts an `https` address, or `http` only for a loopback IP literal or `localhost`. It refuses user names and passwords, queries and fragments. An optional path prefix allows a reverse proxy that serves Lisa under a sub-path. Error messages never repeat the address.
- **Session.** `URLSessionTransport` uses one ephemeral session with no cookies, no credential storage and no cache.
  - Every request is a delegate-driven data task, so on every platform redirects are refused (a 3xx comes back as the response) and the 4 MiB response limit is enforced while the body arrives.
  - Requests that set framing headers (`Host`, `Content-Length` and similar), contain CR, LF or non-ASCII header values, or are GETs with a body are refused before sending. Paths must start with `/v1/` and are encoded with `APIRequest.encodedTarget()`.
- **Challenges.**
  - A challenge is never answered with a credential, except a server-trust challenge when a `ServerTrustEvaluator` is configured. The Security-framework evaluator that pins the host's key or certificate authority is an Apple adapter (Phase 8).
  - swift-corelibs-foundation never raises server-trust challenges, so on Linux the transport refuses to start with an evaluator rather than silently using system trust.
  - A 401 with `WWW-Authenticate: Bearer realm="lisa"` is safe on Linux: swift-corelibs-foundation raises a challenge only for Basic with a realm. Answering such a challenge with a credential would make it resend the request repeatedly, which the transport never does.
- **Failures on Linux.** swift-corelibs-foundation's error codes are not reliable: TLS failures arrive as `URLError -1`, and `cannotConnectToHost` can follow a request that was already delivered. The transport therefore reads libcurl's message.
  - A connect failure is `unreachable`, and a TLS handshake failure is `refused`.
  - Everything else is `interrupted`, so a queued mutation is retried with the same request ID and never assumed unapplied.
  - Reasons contain neither the message nor any request content.
- **Linux limitations.**
  - IPv6 literal hosts are refused when the transport is created, because swift-corelibs-foundation rejects every such URL.
  - `resourceTimeout` is ignored there.
  - FoundationNetworking's libcurl sends even loopback requests through a proxy named by `http_proxy`, `all_proxy` or `ALL_PROXY` unless `no_proxy` lists the host, and URLSession cannot turn that off. That is why the CLI reaches a running host with libcurl directly (D-44).
- **Not verified on Apple platforms.** The delegate method signatures, the server-trust path, `resourceTimeout`, IPv6 literals and system proxy behavior stay unverified until the apps are built and run on a Mac and devices (`NOT_RUN_ENVIRONMENT`).

## D-46 — Reading captured links (NEWS-01, SEC-02)

- **Path.** The application's `CapturedPageService` calls the `CapturedPageRetrieval` port in LisaPorts. LisaHost adapts `OwnerPageRetriever` to that port, using the connectors' libcurl client. The core never imports an adapter.
- **Who and what.**
  - Only the local owner and paired devices may ask; the model, runtime and demonstration principals get 403.
  - Only a `link` capture made by the owner is eligible. Ideas, text and Apple News shares are never fetched, and neither are links inside any content.
  - `OwnerPageRequest` checks eligibility again before any request is made.
- **Once per item.** `NewsItem.pageURL`, the final address after redirects, marks a page as read, so a second request is a 409 conflict. A read already in progress is a 503 with a 5-second retry.
- **Boundary.**
  - The new `ContentBoundary.pageText` labels what an anonymous reader sees, which for a paywall may be only the teaser. `fullText` would overclaim.
  - Text is bounded like a feed item's (4,000 characters, marked "…" when cut).
  - A page with a title but no readable text stays `titleOnly`. A title is replaced only when it was the bare link.
- **Provenance and retention.**
  - The item and its evidence are updated in one transaction: the evidence holds an excerpt and a reference to the raw page, which is stored as raw content kind `page` under raw-content retention.
  - If the transaction fails, the raw page is removed again. Deleting the item removes both.
  - Records are JSON bodies, so the new optional field needs no migration.
- **Failures.**
  - A lasting failure (sign-in or payment needed, not text, too large, refused address) is a 200 whose body says why, and leaves the item untouched.
  - A temporary failure is a 503 with the site's `Retry-After`, or 60 seconds. It is not recorded, so a retry with the same request ID runs again.
  - Each attempt is audited with its outcome and failure class only.
- **CLI.** `lisa capture --kind link --retrieve` derives the retrieval's request ID from `--request-id`, so a rerun replays. `--retrieve` with another kind is a usage error.

## D-47 — The Mac app's view models, model status in health, and current revisions in answers (UI-01, UI-03, MODEL-01, EVENT-01)

- **Where.** The Mac screens' view models are in LisaPresentation, beside the companion's, and are built and tested on Linux. The SwiftUI views come later and only display them.
  - Inbox: event proposals that need review, and extracted tasks still marked possible.
  - Ideas, and Memory (the owner's preferences).
  - Settings and health, which includes paired devices.
  - The brief screen can step through earlier days.
- **Model status in health.** `GET /v1/health` gains an optional `model` object, so the Mac app can show the model configuration in client mode too. It holds:
  - the provider (`none`, `deterministic` or `openAICompatible`), the model's name and where it runs;
  - `deterministic`, and `available`, which says whether the host could set the provider up (not that an endpoint answers);
  - the daily request limit.

  An OpenAI-compatible model is named by its configured identifier, never by the provider's descriptor, which contains the endpoint's origin. The object never holds an endpoint address, a key reference or a credential. Older JSON without it decodes as `nil`.
- **Answers carry the stored record.** Commands that change a task, idea, proposal, reminder or preference now answer with the record as stored after their follow-up work.
  - Before, when replanning changed the record again (as it does when it records why it cannot place an idea), the answer was one revision behind, so the client's next change conflicted.
  - A later runtime cycle, such as matching proposals against refreshed calendars, can still change a record after the answer. The next change then gets the recoverable 409.
- **Undated proposals.** A proposal with no date stays "needs details" even when the calendars hold nothing to compare it with. Before, matching against an empty calendar turned it into "not found".
- **Screen semantics.**
  - Dismissing an extracted task in the inbox cancels it.
  - "Schedule" for an idea offers it for planning; it becomes scheduled when the owner accepts the planner's block.
  - Idea changes are not in the offline queue. The Mac app reaches its host in process or on loopback, so an unreachable host is reported as unavailable and nothing is kept.
  - Two offline changes to the same preference or proposal are not merged: the second becomes a recoverable conflict.
- **Limits of the API, kept as they are.**
  - No route reads one idea or proposal, so after a conflict the screens look for it in the list, within a bound.
  - Tasks cannot be filtered by origin or confirmation, so the inbox filters open tasks itself.
  - No route lists preference keys: the app names the R1 keys itself and shows unknown keys by name.

## D-48 — The apps' shared Apple adapters (SEC-01, NOTIFY-05, NOTIFY-06, SIRI-01, UI-02, UI-03)

- **One process, one set of services.** `LisaClientEnvironment` holds the process's client, durable queue and response cache, and the app configures it once in `App.init`.
  - The App Intents live in the app targets, not in an extension. They run in the app's process and use the same queue, so each storage file has one writer.
  - An intent that runs before Lisa is set up reports that Lisa is unavailable.
- **Keychain.** These are generic-password items: the device's pairing identity, plus the embedded host's `keychain:` secrets on the Mac.
  - They are available after first unlock, on this device only, and are never synchronized.
  - On the Mac they use the data-protection keychain. That needs a signed build with a provisioning profile; otherwise it fails with `errSecMissingEntitlement`, with no fallback to the login keychain.
  - Service names derive from the bundle identifier: `<bundleID>.client-identity` and `<bundleID>.secrets.<service>`.
- **Files.** The queue, the cache and the connection settings live in `Application Support/<bundleID>/Client`.
  - The connection settings (the host address and any owner-supplied trust) are in `connection.json`, not UserDefaults.
  - The directory has mode 0700, is protected until first unlock on iOS and iPadOS, and is excluded from backups.
- **Host trust.** The owner can supply the host's certificate or its authority. `PinnedServerTrustEvaluator` then:
  - anchors only to that certificate, checks the host name and fetches nothing from the network;
  - can also pin the host certificate's SHA-256;
  - refuses anything else.

  Without owner-supplied trust, the system trust store and App Transport Security decide. Certificate validation can never be turned off.
- **Notifications.**
  - Categories and actions follow plan §6.5, with an explicit Open action and a hidden-preview placeholder per category. "Complete" needs the device unlocked.
  - A response goes to `NotificationActionHandler`: it is queued durably first, then submitted within 10 seconds.
  - Receipts are recorded only on paired devices, once per notification.
  - Authorization (alerts and sounds) is requested only when pairing offers it.
  - Push registration runs at each launch once the device is paired. The APNs environment follows the build configuration (`DEBUG`), matching the entitlements.
  - `Localizable.strings` holds every key the host sends, with generic text only.
- **Siri and Shortcuts (SIRI-01).** There are six intents. Tasks and reminders are entities keyed by the host's stable identifiers, and a spoken name with several matches asks which one is meant.
  - Replies are truthful: done, queued until Lisa is reachable, unavailable, or failed. A cached brief states its age.
  - Completing a task requires authentication.
  - Reading the brief or rundown, capturing, saving and snoozing can run while the device is locked, so an alarm automation can speak the brief (SIRI-02). The system's "Allow Siri When Locked" setting governs this.
  - "Read the brief" in the app speaks only while the app is in use. The brief and rundown intents return their text for Shortcuts to speak.
- **Evidence.** The pure logic is in LisaPresentation and is tested on Linux against a real in-process host: Siri replies, entity matching, token text, receipts and connection settings. The Apple adapters are only syntax-checked with `swiftc -parse`. Type-checking, Keychain entitlements, background time for actions, Siri timeouts and lock-screen behavior need an Apple build and devices.

## D-49 — The companion app (UI-02, UI-03, NOTIFY-05)

- **Layout.** iPad uses a sidebar with a detail view; iPhone uses five tabs, each with its own navigation stack. The screen in use is kept across iPad size changes. The app has one window, because the Info.plist has no scene manifest.
- **Launch and foreground.**
  - The shared environment is configured once, in `App.init`.
  - Each launch and each real return from the background reads the notification permission, reports it, sends the queue and refreshes the screen in use.
  - An APNs token is requested only once the device is paired.
  - Unpairing or a revoked credential hides every screen's data.
- **Notifications.** Opening a notification shows its screen, not the item itself, because no route reads a single task or reminder. An event proposal says to review it on the Mac, since UI-02 has no review screen. Permission is requested only from the pairing offer.
- **Known limits.**
  - Editing a task cannot remove an estimate, because the API has no way to express it. Setting or removing a deadline was added later (D-51), as were block actions and reading the rundown aloud.
  - The queue is sent on foreground return and on Send Now, with no network-change trigger.
  - Some display logic lives in the views and is untested on Linux: which screen a notification opens, words for states, and the changed-fields check. Moving it into LisaPresentation is follow-up work.
- **Evidence.** Syntax-checked with `swiftc -parse` on Linux only; not compiled for any Apple platform.

## D-50 — The Mac app outside the sandbox, and local-network transport security (APPLE-01, API-01, ARCH-03)

- **Not sandboxed.** The Mac app embeds the host. The host:
  - reads the owner's configuration and data directory at the same paths `lisa` uses, so the app, `lisa serve` and the CLI share one data directory under one lock (ARCH-03);
  - binds the API listeners and opens outbound connections through libcurl;
  - reads `file:` secrets from owner-only files;
  - writes the owner endpoint file in the data directory.

  A sandboxed app sees only its container and security-scoped bookmarks, so the app and the CLI could no longer share a data directory. The app uses the hardened runtime instead, with no entitlement that weakens it. Sandboxing becomes a separate decision if the app is ever distributed beyond the owner's own Macs.
- **`NSAllowsLocalNetworking`.** Both apps set it, and no other App Transport Security exception; in particular there is no `NSAllowsArbitraryLoads`.
  - It lets a device reach the host by a `.local` or unqualified name with the owner's own certificate.
  - It does not allow plain HTTP: Lisa's endpoint rules still require `https` except on loopback, and the host refuses plain HTTP off loopback.
  - The companion's trust rules (D-48) still apply.

## D-51 — The Mac app (UI-01, ARCH-03, NOTIFY-05, PLAN-04)

- **Layout.** One window with a sidebar: Today, Brief, Inbox, Ideas, Memory, and Settings and health. Menus and shortcuts cover the main actions: Command-N captures, Command-comma opens settings, Command-1 to 6 switch sections, and a Host menu holds the host commands.
- **Embedded host.** The app opens LisaHost in its own process, in mode `mac-app`.
  - It uses the CLI's configuration path (`$LISA_CONFIG`, otherwise `~/.config/lisa/config.json5`) and the CLI's secret stores, plus `KeychainSecretStore` for `keychain:` references.
  - It serves the network API and writes the owner endpoint file, as `lisa serve` does.
  - Quitting stops the server, removes the endpoint file, stops the runtime, and only then releases the lock. The app waits up to 20 seconds for this.
- **Client fallback.** When a running `lisa serve` holds the data directory, the app reads the owner endpoint file, checks the process ID as the CLI does, and connects through `LoopbackOwnerTransport`. It never switches mode by itself; Try Again switches at the owner's request.
- **Local notifications.**
  - With the embedded host, a notification is posted at delivery time with no trigger, identified by its delivery ID.
  - The transport reports one of three results: rejected, accepted, or confirmed delivered when Notification Center lists it.
  - Permission is requested only from "Turn On Notifications…".
  - The installation is registered through `LisaHost.registerLocalInstallation`, which reaches the host's store without an API route.
- **No notifications in client mode (owner decision, 2026-11-18).** While a running `lisa serve` holds the data directory, the Mac gets no Lisa notifications; the paired iPhone and iPad still get theirs.
  - Registering for APNs would need the Mac to pair as a device through the device listener, since the owner listener refuses push registration. It would then get every notification twice once it embeds the host again.
  - This replaces plan §6.5's statement that a Mac in client mode registers for APNs. Accordingly, the Mac app has no `com.apple.developer.aps-environment` entitlement, and only the companion's App ID needs Push Notifications (plan §6.9).
- **Start at login** uses `SMAppService.mainApp`, with its status and approval shown in Settings and health.
- **Keychain secrets.** Settings and health → Secrets stores values for `keychain:` references in a secure field. A stored value is never shown again.
- **Plan blocks.** On the Mac's Today and on the companion's rundown, blocks can be accepted, locked, rejected, deferred or completed. Actions go through the durable queue with the plan's revision, and conflicts are recoverable. The rundown can also be read aloud, stating its age when it is not current.
- **Gaps.**
  - Moving a block (PLAN-04) was added later (D-52).
  - A task's estimate cannot be removed, because the API has no way to express it.
  - Some display logic is in the views and is not tested on Linux.
- **Evidence.** Syntax-checked with `swiftc -parse` on Linux only; not compiled for any Apple platform.

## D-52 — Moving a plan block, and held parts of a task (PLAN-03, PLAN-04)

- **Moving.** The owner gives a block a new start and end on the same local day. The block becomes `locked` there, the only state the planner keeps exactly (D-15), and keeps its ID, subject and title. Its day is replanned around it in the same transaction, and its reminders follow it: the old one is cancelled and a new one is due 10 minutes before the new start.
- **What can be moved.** Proposed, accepted, locked, rejected and deferred blocks can be moved, on today's rundown or a later one in the owner's current zone.
  - A completed block is a 400.
  - A calendar event is a 403: it is changed in the calendar.
  - An unknown block is a 404; a stale revision is the usual 409.
- **Refused with 400, with the reason and the field.** Nothing changes when:
  - the end is not after the start, or a time is not a whole minute;
  - the block would leave the plan's local day (ending at the closing midnight is allowed);
  - it would overlap a busy calendar event (entries marked free don't count), or another accepted, locked or completed block.

  Planning windows, protected time and buffers shape Lisa's suggestions, but they do not limit where the owner puts a block.
- **Later changes.** Replanning keeps a moved block where the owner put it. If a new busy event later overlaps a moved or locked block, the block stays, and the plan warns that it now overlaps a calendar commitment.
- **Interfaces.** The API is `{action: "move", expectedRevision, start, end}`. `start` and `end` are left out of the JSON for other actions, so older clients are unaffected. The CLI is `lisa plan block move --block <id> --start HH:MM --end HH:MM [--date]`, in the rundown's zone; `24:00` is the closing midnight, and on a fall-back day a repeated time means its first occurrence. The Mac's Today and the companion's rundown offer "Move…".
- **Held parts of a task.** Before this change, a block the owner held (locked, moved, completed, or accepted and still valid) marked its whole task as placed. A splittable task's remaining minutes then vanished, neither planned nor reported. Now:
  - the remaining time is planned as further parts around the held one, with IDs that never repeat a held block's;
  - when the remaining time does not fit, it is reported as unscheduled with the minutes left;
  - a task that is not splittable stays as the owner placed it.

## R2 decisions

These entries record decisions for R2. The authorities are:
- the [R2 specification](../specs/R2.md), as amended by the approved [R2 addendum 1](../specs/R2-addendum-1.md);
- the [R2 implementation plan](../plans/R2.md), replacement revision 3.

The entries use the prefix R2-DEC so their numbers do not collide with:
- the R1 entries above;
- the plan's own decision records (O-, P-, E-, N-, X- and KF- identifiers).

Requirement IDs are R2 requirements unless marked R1.

## R2-DEC-01 — Governing authority and the start of implementation

- **Decision:** R2 is implemented under plan replacement revision 3. The plan's status line (plan line 5) still reads "Approved by the human owner on 18 December 2026. No authorization to execute."
  - The owner's written instruction of 24 December 2026 declared revision 3 approved and stated that the declaration supersedes any pending approval statement left in the plan. It authorized implementation from M0 through M9, with local commits of one file each.
  - The same instruction directed that the plan not be rewritten, so `plans/R2.md` is left as it is. This entry, `R2-CHECKPOINT.md` and the requirements matrix record that the plan's status line is superseded.
  - Approval (18 December) and the instruction to start (24 December) were separate decisions. No M0 work began before the instruction.
- **Evidence:**
  - commit `21c547ef` records the owner's approval of revision 3;
  - the first M0 commit is `251e767f` (24 December 2026);
  - the M0 baseline logs are in `.tmp/r2/20261224-m0/logs/`, all written on 24 December 2026.
- **Requirements:** ADD1-01, ADD1-11, GOV-02.

## R2-DEC-02 — X1 and N-1 are decisions, not results

- **Decision:** the owner terminated the X1 selection exercise and selected the N-1 architecture. Design B nearby transport is the only design.
  - Both are recorded as owner decisions only. Neither is a test result, a qualification or a waiver.
  - No preliminary selection work is done.
  - Design A is retired, together with its pairwise pre-shared keys, the shared discovery secret, the comparison work and the proof application.
  - Production failures are corrected and the affected cases retested. Only the owner can change the architecture.
- **Requirements:** ADD1-03, ADD1-07.

## R2-DEC-03 — Retained owner decisions and owner checks still pending

- **Retained (plan §2):**
  - O-1, O-2 and O-7.
  - O-3, O-10, O-11 and P-02/03/05: a digest-pinned Swift 6.4.2 trixie builder and a slim runtime. The first authorized rootless work is at M2 and the production image at M4.
  - O-4, O-5 and P-07: v1 compatibility frozen per route, with no ledger bypass. The R1 tests and support stay unchanged.
  - O-6 and its extension (R2-DEC-05).
  - O-8 and O-9.
  - P-09a.
  - KF-1 and KF-2 stay open and deferred, without waiver.
- **Pending before use:**
  - **P-08.** The `swift-certificates` dependency (exact 1.21.1, commit `84f03fafeca28c19f5fc4b528df3d22ce8896bd7`) is not added. At M1 the exact change goes to the owner for explicit approval. Work that needs certificates waits for that approval.
  - **O-3.** Before any use of a Docker daemon, check that the earlier rootless grant matches the actual engine and context. If they differ, ask for permission or use an authorized external rootless environment. M0 did not use a Docker daemon.
- **Reserved for the owner:**
  - the Apple Developer account, signing, registrations and provisioning profiles;
  - APNs, real services, credentials and physical devices;
  - Apple-platform builds and deployment.
- **Requirements:** ADD1-10, GOV-02, DEV-04.

## R2-DEC-04 — How the R1 baseline was frozen at M0

- **Decision:** the R1 baseline is commit `21c547ef`. Its tree was copied, without `.git` or `.tmp`, to `.tmp/r2/20261224-m0/freeze/source/`.
  - Tree fingerprint: `b69f3f1b8b72f2d70dfcba74fd14494969997f792c7972e77c62d4cb3f716929`, 873 files, the same as the working tree.
  - The copy was built with `--force-resolved-versions` in debug and release. `Package.resolved` was unchanged by those builds.
  - The R1 drivers for the CLI, the typed client and the offline queue are a separate temporary SwiftPM package. It depends on the frozen copy by path.
  - R1 itself produced the synthetic v4 databases, backups, queue files and replay inputs, through its own CLI and client library. None were written by hand.
  - Two datasets are the baseline inputs:
    - `a3` uses the default configuration;
    - `d1` sets the quiet hours to 00:00–00:00 and the overdue reminder time to 00:00, so dry-run deliveries occur even though the data was generated at night.

    The earlier attempts `a1` and `a2` are kept as failed attempts.
  - The digests of products, fixtures and datasets are in `docs/VERIFICATION-SCENARIOS.md` §2 and in `.tmp/r2/20261224-m0/`.
  - For the owner's Mac build (E-12), the clean tree at that commit is archived as `.tmp/r2/20261224-m0/e12/lisa-r1-21c547ef-tree.tar` (SHA-256 `3e7e0511c57b3760ae51db1c5551501fcfc4e2571a54318ec645e5b267a74656`). `docs/VERIFICATION-SCENARIOS.md` §3 gives the owner the procedure.
- **Requirements:** GOV-01, MIG-01, ADD1-08, DEV-02.

## R2-DEC-05 — Test resources (O-6)

- **Decision:**
  - `Tests/LisaTests/` stays unchanged.
  - Temporary checks and harnesses go in a fresh `.tmp/r2/<run-id>/` directory. Each is a separate SwiftPM package that depends on the repository or the frozen copy by path. They are never committed and never deleted.
  - The persistent owner harness (`Harness/` and `Apps/OwnerVerification`) is written independently. It is not copied from temporary work.
  - No other persistent package-wide test suite is added.
  - Executed scenarios are recorded in `docs/VERIFICATION-SCENARIOS.md`. Each result names its executor and environment.
- **Requirements:** DEV-02, ADD1-09, GOV-04.

## R2-DEC-06 — R1 baseline findings recorded without change

- **`lisa doctor`.** Its `api` check always ends with "(the network server is not in this build)" (`Sources/LisaCLI/DoctorCommand.swift:63`). That is stale: the `LisaCLI` target links `LisaAPIServer`. The text is left unchanged at M0. Any correction belongs to the stage that changes `LisaCLI` and will be recorded there.
- **Anonymous health requests.** An anonymous `GET /v1/health` returns 401 in R1, as `docs/API.md` documents. The M0 drivers expect that result.
- **Missing environment record.** Plan §2 says to preserve `.tmp/r2/20261218-env/`, but that directory does not exist in this clone. It was not reconstructed. M0 recorded the system libraries again in `.tmp/r2/20261224-m0/probes/`.
- **Known R1 gaps.** These are carried in the requirements matrix:
  - R1 NOTIFY-03 is partial: device-side stale cleanup is missing;
  - the Apple targets have never been compiled;
  - the identifiers `TEAMID0000` and `org.example.lisa.*` are placeholders.
- **Requirements:** GOV-01, GOV-04, O-4/O-5 (R1 support unchanged).

## R2-DEC-07 — M1 contract and harness design choices

- **Ports arrive with their first users.**
  - M1 defines the two ports its contract needs, both in `LisaCrypto`:
    - `P256SigningKeyHandle`, an asynchronous signer, so that Keychain and Secure Enclave keys can plug in later;
    - `P256AgreementKeyHandle`, ECDH followed by HKDF-SHA256.
  - The R2 storage, transport and HTTP ports are defined at M2 and M3, together with their first implementations.
    No port is declared without a user, so the product contains no placeholder.
  - `LisaPorts` is unchanged at M1.
- **Pure decisions.** `LisaSyncProtocol` and `LisaTrust` perform no I/O and read no clock. Every decision takes the
  current time as an argument.
- **Defined features are not served features.**
  - `ProtocolFeature.defined` names the nine features protocol 2 defines.
  - An endpoint advertises only what its running subsystems serve, through
    `FeatureOffer.local(supported:required:)`, which refuses undefined names.
  - When Core lists several protocols, a member negotiates protocol 2 if it is listed.
  - At M1 no endpoint exists, so no feature is advertised anywhere.
- **Export-key possession in pairing.**
  - Each party also commits to a one-attempt P-256 agreement key, and every key of the two parties must be distinct.
  - Each pairing confirmation carries `export_proof`. It is HMAC-SHA256 over the transcript digest, under a key derived
    by HKDF-SHA256 from ECDH between the party's export key and the peer's agreement key. The salt is the session
    identifier. The info is `lisa-export-possession-v1`, a zero byte, then the role.
  - Core checks the confirmation's two signatures. The peer, which holds its own agreement key, checks the proof.
- **Harness scope at M1.**
  - Fixture mode only, with synthetic inputs.
  - Controlled targets are in-process actors with durable state. Controlled network servers (`LisaVerifyServers`)
    are added at the first milestone whose cases need them.
  - The `cleanup --confirm` removal path is implemented. It was not executed during development, because every
    harness state directory there is a temporary file that must not be deleted (`CONSTRICTION.md`). The S-24 cases
    verify cleanup planning only.
- **Vectors.**
  - The frozen vectors come from `Harness/Fixtures/vectors/generate.py`, which uses Python's standard library and
    the OpenSSL command line and shares no code with the Swift implementation.
  - Their digest is pinned in `MANIFEST.sha256`. Every contract case refuses a vector file that does not match it.
  - The synthetic private keys of each generation stay in a work directory under `.tmp/r2/20261224-m1/`.
- **Requirements:** SYNC-01–05, TRUST-01–05, API-01, ADD1-03/04/06, DEV-02, GOV-04.

## R2-DEC-08 — P-08 dependency proposal submitted for the owner's decision

- **Status:** proposed, not applied. `Package.swift` and `Package.resolved` do not contain this dependency. Applying
  it needs the owner's explicit approval (plan §4.1, P-08; `CONSTRICTION.md`).
- **Proposal.** Add `https://github.com/apple/swift-certificates.git` at exactly 1.21.1, commit
  `84f03fafeca28c19f5fc4b528df3d22ce8896bd7`. Only a focused `LisaCertificates` module uses it, for certificate
  parsing, signing requests and issuance on the certificate path. No other module depends on it.
- **Exact `Package.swift` change:**

  ```diff
       products: [
  +        .library(name: "LisaCertificates", targets: ["LisaCertificates"]),
       ...
       dependencies: [
           .package(url: "https://github.com/apple/swift-nio-ssl.git", exact: "2.37.6"),
  +        // Approved by the owner on <date> (plan P-08): X.509 for LisaCertificates only.
  +        .package(url: "https://github.com/apple/swift-certificates.git", exact: "1.21.1"),
       ],
       targets: [
  +        .target(
  +            name: "LisaCertificates",
  +            dependencies: ["LisaCrypto", .product(name: "X509", package: "swift-certificates")]),
  ```

- **Exact `Package.resolved` (version 3) change.**
  - One pin is added between `swift-atomics` and `swift-collections`:

    ```json
        {
          "identity" : "swift-certificates",
          "kind" : "remoteSourceControl",
          "location" : "https://github.com/apple/swift-certificates.git",
          "state" : {
            "revision" : "84f03fafeca28c19f5fc4b528df3d22ce8896bd7",
            "version" : "1.21.1"
          }
        },
    ```

  - SwiftPM recomputes `originHash` from the new dependency list.
  - The other eight pins stay as they are. The package needs swift-crypto `3.12.3..<6.0.0` and swift-asn1 from
    `1.1.0`, which the current 5.1.1 and 1.7.4 satisfy. No further package is fetched.
- **Evidence.**
  - Plan line 159 holds the original source-level assessment.
  - On 2026-12-24 a read-only public fetch confirmed the following:
    - The release page shows tag 1.21.1 at commit `84f03fafeca28c19f5fc4b528df3d22ce8896bd7`.
    - The manifest at that commit declares tools 6.1, swift-crypto `"3.12.3"..<"6.0.0"` and swift-asn1
      `from: "1.1.0"`. The single product `X509` depends on `_CertificateInternals`, `SwiftASN1`, `Crypto` and
      `_CryptoExtras`.
    - The manifest switches to local path dependencies when `SWIFTCI_USE_LOCAL_DEPS` is set. Lisa builds must not
      set that variable.
    - `LICENSE.txt` at that commit is the Apache License 2.0, without a runtime library exception.
  - No `git` remote operation was used. The fetched facts are recorded in
    `.tmp/r2/20261224-m1/logs/72-p08-recheck.txt`.
- **Consequences.**
  - If approved, the M3 certificate path (enrollment certificate binding and Core TLS issuance in CA mode) uses
    `X509`. The package graph gains one pin. The build gains `X509` and the modules it depends on
    (`_CertificateInternals`, swift-crypto's `_CryptoExtras` and swift-asn1's `SwiftASN1`).
  - Until approved, M1 and M2 proceed unchanged. They need no certificates.
  - Certificate-dependent work waits at M3 entry. Independent M3 work continues.
- **Alternatives.**
  - Approve as proposed.
  - Defer the decision to M3 entry.
  - Decline. Certificate handling would then need hand-written DER and ASN.1 code, which is more security-sensitive
    custom code. This is not recommended.
- **Recommendation:** approve as proposed, before M3.
- **Decision needed from the owner:** approve, defer or decline the exact change above. If approved, the comment's
  `<date>` becomes the approval date.
- **Requirements:** ADD1-10, TRUST-01, TRUST-02.

## R2-DEC-09 — Trust review fixes before the first M1 commit

- **Origin.** On 2026-12-24 an independent, read-only review of the security-critical M1 files reported seven
  findings. Each one was checked against the code. Six were confirmed and fixed before the first M1 commit. The
  seventh is intended behaviour.
- **Fixed.**
  - **A retired Core key could install a new epoch.**
    - Before the fix, `TrustEvaluator.evaluate` trusted every key in the held history. In a new epoch it checked
      only that the signer's validity covered the roster's position, and positions may rewind there.
    - A key retired by an earlier rotation could therefore sign a new-epoch roster and its recovery head, and so
      change members, keys, pins or the export key.
    - Now a new-epoch roster must be signed by its history's open (current) key: the held current key, or a
      successor proven by continuity.
    - Within the held epoch the existing rule stands, because positions only move forward there.
  - **A held head was refused after a Core rotation.**
    - A head is signed by its roster's signer. A held head forwarded again byte for byte is now kept.
    - Any other head for the same confirmation must be signed by the roster's signer and must repeat the held head's
      lineage and replay manifest.
  - **A continuity statement's epoch was not checked.** Each statement must now come from the installed lineage.
  - **Dead check removed.** The digest lookup for a version above the held one could never match.
  - **`SigningPurpose.init(_:)` crashed on a label without a name**, such as `lisa-v1` or `lisa-verify`. The
    computed range had a lower bound above its upper bound. The check now works on bytes and refuses such labels.
  - **Names were compared by Unicode equivalence.**
    - The introduction's candidate name is now compared byte for byte with the transcript's. "Zoë" in precomposed
      and in decomposed form are two different names.
    - The TLS host check also compares bytes. This is defensive, since valid hosts are ASCII.
- **Kept as intended.** `MemberAuthorization.operation` accepts any key in the origin's key history, as plan line 111
  requires ("known key history"). The M3 ledger bounds old incarnations through writer links
  (`predecessor_last_sequence`) and current revocation.
- **Obligations on later milestones.**
  - **M3 Core:**
    - After rotating its signing key, Core re-issues its current recovery head under the new key, with the same
      lineage and replay manifest, and serves the current head with every roster.
    - A replica that holds only a pre-rotation head refreshes it from Core before presenting first trust to a new
      device.
  - **M3 and M9 restore:** a new epoch starts at or after the current signing key's first position, and never during
    an announced rotation. The first roster of a new epoch is therefore signed by the open key.
  - **M2 and M3 engine:**
    - A positional Core statement (receipt, batch, proof) is still verified with the key valid at its position. Plan
      line 200 keeps old keys for historic receipts.
    - A statement about an operation that the replica submitted after verifying position p must be at a position
      after p. A retired key therefore cannot vouch for newer work.
- **Evidence.**
  - **New vectors.** Seven trust vectors, TR-16 to TR-22: rotation, rotation without continuity, continuity from
    another lineage, the retired-key attack, re-issued heads, forwarded heads and keys before the anchor. Sixteen
    purpose-label vectors, PUR-A01–A04 and PUR-R01–R12. There are 221 frozen vectors in all.
  - **Harness.** Run `m1-review-fixes-01`: 24 PASS.
  - **Mutation check.** The same vectors were run against the pre-fix code in a scratch copy:
    - M1-TRUST fails on TR-18, TR-19 and TR-21. In TR-19 the new-epoch roster signed by the retired key installs.
    - M1-CRYPTO crashes on the label vectors (`SIGILL`, exit 132).
  - **Temporary contract tests.** 54 tests in 10 suites passed, including the equivalent-name and label checks.
  - Logs 90–101 are under `.tmp/r2/20261224-m1/logs/`.
- **Requirements:** TRUST-01–05, SYNC-01, ADD1-06.

## R2-DEC-10 — M2 replica and engine rules

- **Origin.** These choices fill details plan §3 leaves to the implementation. Each was made while building and
  testing `LisaMerge`, `LisaReplicaStore` and `LisaSyncEngine` on 2026-12-24. None changes the architecture,
  the M1 wire contract or a dependency. `docs/SYNC-PROTOCOL.md` ("Replica and engine rules (M2)") states them as
  rules.
- **Decided.**
  - **Prerequisites of a held delete go to Core, never to peers.**
    - A held delete's own prerequisites, such as the creation of the item it deletes, are held too. They could
      therefore never reach Core, and the delete waited forever (found by the engine tests).
    - Undecided prerequisites of an undecided held delete may now be submitted to Core. Relay to peers stays closed
      (plan §3.4).
  - **No hold over a tombstone.** A delete received after its item's tombstone creates no hold. Before the change,
    such a hold could never be released.
  - **Epoch lineage comes from the verified recovery head.**
    - A baseline of a new epoch accounts for the decisions of the ancestors its verified head names. Their
      operations are not re-applied as provisional work.
    - Re-applying them revived a value the baseline had superseded, as a false conflict that also stayed pending.
    - An earlier rule counted every previously installed epoch as an ancestor. It would have hidden the effects of
      a superseded epoch's decisions after a lossy restore.
    - Decisions of epochs outside the lineage now stay overlay evidence.
  - **Statement floor (the R2-DEC-09 engine obligation).**
    - Each local operation records the installed epoch and position at save. A receipt for it must follow that
      floor.
    - The floor is taken at save, not at submission. A relayed copy may reach Core first, and a snapshot carries no
      decision records, so a submission-time floor could refuse an honest receipt.
  - **Writer predecessors.** A new writer names the latest earlier writer that committed an operation. A launch
    that commits nothing leaves no link, so naming it would break the chain peers verify.
  - **Bounded release.** A receiving transaction releases at most 16 dependents itself. The rest are queued for
    `releaseDependents` passes, so one arrival cannot hold the write lock for a whole fan-out.
  - **Saves during an epoch change** are refused with `recoveryPending` until the new baseline installs.
  - **A committed deletion keeps no content in the view.**
    - The view of a tombstoned item is empty and hidden, and nothing is reduced for it again.
    - Before this, the projection re-reduced the item's retained accepted operations, so the hidden view, which
      `entity(_:)` returns, still held the deleted text (found by the S-19 canary check).
    - A held item keeps its view, because a hold is reversible.
- **Obligations on later milestones.**
  - **M3 Core (batch statement position).**
    - `CoreStatementVerification.batch` verifies a batch with the key valid at `through`.
    - After a Core signer rotation, an honest snapshot's first pages cover positions from before the rotation. If
      Core signs them with its current key, they fail that check.
    - When M3 implements rotation it must define a batch's statement position (recommended: its `cut`, under the
      current key). It must also define which cuts Core still serves across a rotation, with the engine abandoning
      a staged cut that cannot be served.
    - M2 has no rotation, so nothing in M2 depends on this.
  - **M4 restore (superseded epochs).**
    - After a restore that supersedes an epoch, repeat the authorized lookups for that epoch's decided operations.
    - Record the current epoch's decisions in their place. `recordDecision` keeps the first decision today.
    - Until then, such operations stay overlay evidence and can raise conflicts the new baseline already settled.
  - **M3 raw cleanup after committed deletion (plan §3.4).** M2 implements logical suppression only. After a
    committed deletion and a truncating checkpoint, the deleted text still remains physically in two places:
    - the signed envelopes of the item's operations, which the replica keeps;
    - the search index's segments. FTS5 keeps a removed row's terms until its segments merge.

    M3 must retire those envelopes and keep the owner's recoverable edits separately, keeping only minimal decision
    metadata. It must also purge the index terms, using FTS5 `secure-delete` where the SQLite version has it (3.44
    and later) and a bounded `optimize` where it does not. Finally it must schedule truncating checkpoints with
    reader monitoring. `PRAGMA secure_delete` is already on.
  - **M5 clients.** Map or retire the R1 fields that `docs/REPLICA.md` lists before any UI reads from a replica.
- **Evidence.**
  - Each rule has a scratch test under `.tmp/r2/20261224-m2/`.
  - Mutation checks reverted the lineage rule (logs 50–52 and 57–59) and the floor check (logs 69–71). The new
    tests failed each time, and the restored code passed.
  - Owner harness case M2-STATEMENTS also covers the floor rule. The lineage rule has scratch-test evidence only.
    With the floor check removed from a copy of the committed tree, M2-STATEMENTS failed 2 of its 9 checks
    (`logs/118-mutation-harness-run.log`).
  - The empty tombstoned view: the canary test (`deletion-tests-01/`) and four M2-MERGE checks fail against the
    earlier projection (`logs/131-…`, `logs/135-…`) and pass with the change (`logs/129-…`, `logs/133-…`).
- **Requirements:** SYNC-02, SYNC-03, SYNC-05–07, TRUST-03, DATA-02.

## R2-DEC-11 — M3 Core ledger rules

- **Origin.** These choices fill details plan §3.1–§3.4, §4.5 and §6 leave to the implementation. Each was made
  while building and testing `LisaCoreLedger` (M3a) on 2026-12-24. None changes the architecture or a dependency.
  One discharges the R2-DEC-10 obligation on a batch's statement position, which changes how devices verify batches.
  `docs/SYNC-PROTOCOL.md` ("Core ledger rules (M3)") states them as rules.
- **Decided.**
  - **Where the ledger lives.**
    - The ledger is part of the R1 Core database: migration v5 adds its STRICT tables.
    - A decision, its domain effect, its change records and its receipt commit in one short synchronous write
      transaction (`LisaStorage.ledgerWrite`).
    - Core signs with its software key synchronously inside that transaction, so nothing suspends while the
      database is locked.
  - **Signing follows the stored history.**
    - Core signs only with the key its signing-key history names as current.
    - A rotation makes the new private key available inside the rotating transaction, so a rotation that rolls
      back never signs anything.
    - The ledger opens only with the current key's private key (`signerUnavailable` otherwise).
  - **Positions.**
    - One position counter runs across all epochs. A decision takes a position and its effect the next.
    - A revocation, a signer rotation and a new epoch each reserve their own position. Every earlier statement lies
      before it and every later decision after it.
    - Rosters are published at the current head without reserving one.
  - **A batch's statement position is its cut** (the R2-DEC-10 obligation).
    - Core signs every change batch and snapshot page with its current key. `CoreStatementVerification.batch`
      verifies it with the key valid at the batch's `cut`, no longer at `through`.
    - Core serves a cut only when it lies at or after the current key's `from`, the compaction horizon and the
      epoch start, and at or before the head. Otherwise it answers `cutUnavailable`, and the engine abandons the
      staged cut and starts a new one (the M2 engine already does).
  - **Trust updates carry the continuity an anchor needs.**
    - `trustUpdate(since:)` carries the continuity statements from the requester's anchor; without an anchor, the
      newest eight.
    - An anchor that needs more than eight is refused (`limitExceeded`). Re-anchoring covers that case.
  - **Recovery heads follow the signer** (R2-DEC-09). When the roster is published under a key other than the one
    that signed the confirmed head, Core re-issues the head under the new key: same epoch, confirmation, ancestors,
    superseded epochs and replay manifest, bound to the new roster.
  - **Admission order.**
    - Identity is checked before anything is reserved (`ReplayIdentity`). Changed content under a recorded
      operation ID or dot is deferred as `identity_conflict` with a redacted security event.
    - Then authority. Work that is not verifiably a member's (forged, an unknown key, not a member) reserves
      nothing and is deferred as `unauthorized`, so it cannot claim a genuine identity first (L05, L16).
    - Genuine work under a revoked authority is reserved and rejected as `revoked_origin`, in any writer
      incarnation and without a writer link.
  - **Writer links are kept per installation.**
    - A link is stored under (installation, incarnation), and work needs its own installation's link for its
      incarnation (`missing_writer_link` otherwise).
    - Found in review: keyed by incarnation alone, one member could register a link for another member's
      incarnation first and block that member's work.
  - **A successor's link bounds its predecessor.**
    - Later work of the named predecessor beyond the named last sequence is rejected as `writer_fork`. When several
      successors name it, the lowest bound applies.
    - A link that closes history Core already applied is kept and reported as a `writer_fork` security event.
      Decisions already made stand.
  - **Dependencies.**
    - Work waits for its declared, digest-bound dependencies and for every operation its payload or observed
      versions reference (`MergeRouting.references`, without a digest).
    - A missing one gives a signed, non-final dependency wait and no position.
    - A dependency recorded with other content rejects the work as `dependency_digest_mismatch`. A rejected one
      rejects it as `rejected_dependency`.
    - A wait that would close a cycle rejects the closing operation as `dependency_cycle`. The search is bounded to
      1,024 operations; beyond that the work keeps waiting.
    - New work is throttled at `maximumWaiting` (default 10,000): it is deferred as `throttled` and reserves
      nothing.
    - A deciding transaction releases at most 16 dependents; bounded passes release the rest.
  - **Every evaluation rechecks authority.**
    - Released work is evaluated under the current roster. A revocation therefore rejects its origin's waiting work
      even when the dependencies never arrive, and the dependents follow as `rejected_dependency`.
    - A decided operation keeps no dependency waits. Found in review: a rejection could leave its waits behind.
  - **Committed deletion at Core** (plan §3.4, R2-DEC-10).
    - In the deciding transaction the item's state is cleared and its earlier entity records leave the change log.
      The signed bytes of every decided operation on the item are retired.
    - Work decided on the item later keeps no content either, whatever its outcome. Found in review: a rejection
      after the deletion kept its bytes.
    - Identities, digests, decisions and receipts remain.
    - With `PRAGMA secure_delete` on and after a truncating checkpoint, none of the item's text remains in the
      database files (canary test).
    - Undecided work on a deleted item keeps its bytes until it is decided.
  - **Every record fits one batch** (L32).
    - Core sends at least one record per batch. An item state larger than the batch bound would therefore make a
      batch no device can decode, and the device could never catch up.
    - The merge limits allow such states, for example 64 candidates of 16 KiB notes.
    - Core therefore refuses a change whose item state would not fit one batch on its own. It is rejected as
      `state_too_large` with a remedy. The contract leaves rejection codes open, so this needs no contract change.
    - Found while documenting the batch bound.
  - **History expiry** removes decision records and every entity record a later one supersedes. Each item's latest
    record (entity or tombstone) stays, so every cut from the compaction horizon on is complete. Older cursors need
    a snapshot.
  - **Final non-application.** Core issues the proof only when all of these hold, checked in this order:
    - the same dataset;
    - the current epoch and confirmation;
    - a requester other than the origin;
    - complete decision history;
    - the origin is revoked and the named key is in its history;
    - the referenced roster version is stored with the same digest and records the same effective position;
    - neither the operation ID nor its dot is recorded. A recorded decision is returned instead.

    Every answer is read-only.
  - **Every ledger table has a rowid.** The R1 failed-migration test (L23) reads every table in rowid order and is
    meant to stay valid as migrations are added. A `WITHOUT ROWID` table broke it (R1 suite, M3 log 16). The table
    was changed, not the test.
- **Obligations on later milestones.**
  - **M3b domain effects.**
    - The domain projection (`CoreDomainEffects`) runs inside the deciding transaction, and an error rolls the
      decision back.
    - It must therefore succeed for every state the reducer produces. Otherwise one released operation that always
      fails would block every later release pass and submission.
  - **M3e restore.** Only the restore path sets `coverage_complete` and `admission_open`. The restore must also
    look up superseded-epoch decisions again (R2-DEC-10).
  - **M3g and maintenance.** Schedule truncating checkpoints after deletions. The ledger tests run one explicitly.
- **Evidence.** Under `.tmp/r2/20261224-m3/`:
  - the 32 M2 engine scenarios against the durable ledger in place of the simulated Core
    (`ledger-engine-tests-01/`, log 27);
  - 35 ledger tests in 9 suites (`ledger-tests-01/`, log 25). They include the link squatting case, the stale
    waits after a rejection, the canary scan with a rejection after the deletion and the oversized state;
  - before the M3a commits: the R1 suite, 376 tests in 66 suites (log 30), and the owner harness, 28 PASS on the
    debug build (log 31).

  No mutation checks were run for the four review fixes.
- **Requirements:** SYNC-02, SYNC-03, SYNC-05–07, TRUST-03, CORE-06.

## R2-DEC-12 — M3b Core writer, routing and projection

- **Origin.**
  - These choices fill details that plan §3.3 step 3 and §3.4 leave to the implementation. They were made on
    2026-12-24 while building Core's writer and `LisaCoreDomain` (M3b).
  - None changes the architecture or a dependency. Four were found in review before the M3b commits.
  - `docs/SYNC-PROTOCOL.md` ("Core's own changes and the domain projection (M3b)") states them as rules.
- **Decided.**
  - **Scope.**
    - M3b covers Core's own operations, the routing of R1 task, idea, capture and preference writes, the
      projection of devices' work on those four types, and durable follow-ups.
    - Devices' plan-block, reminder and proposal actions, which feed R1's agenda and review effects (plan §7 inputs,
      §8 suppression), move to a new step, M3b2.
  - **Core's writer.**
    - Core writes under a random origin fixed for the dataset and absent from every roster (migration v6,
      `ledger_core_writer`).
    - `CoreLedger.create` and `open` each start a new incarnation that records its predecessor and the
      predecessor's last sequence. A ledger is opened once per process.
  - **One transaction.**
    - `CoreLedger.coreWrite` runs a service's write and Core's decisions on it in one `ledgerWrite` transaction.
    - The whole transaction rolls back, domain write included, when Core's change would be rejected, would have no
      effect (a deleted item), holds a value that cannot travel (`coreWriteRefused`), or arrives while admission is
      closed (`admissionClosed`).
    - `LedgerRecordStore` maps these errors to R1 errors. Closed admission and an unavailable signer become
      `StoreError.unavailable`. A refusal becomes `DomainError.invalidValue`.
  - **Core's operations are not projected.** The domain write that caused them is their projection. Only devices'
    operations pass `CoreDomainEffects.admits` and `apply`.
  - **Dependencies of Core's operations** are informational, since Core decides at once against everything
    current. They are, in order, creations, named operations and observed versions, cut at the immediate-edge
    bound (32).
  - **Routing.**
    - Only changed fields travel. An update observes every current candidate of the fields it sets.
    - Task status uses terminals and an explicit reopen of every effective terminal. The active states use the
      status register.
    - Tag changes are additions and removals that name the additions they remove, at most 64 per removal.
    - A saved capture never changes.
    - Preferences replicate only for device-writable keys, and only with an effective value.
  - **Wire bounds.**
    - A title or summary travels as its longest whole-character prefix within 512 bytes.
    - Other content over its bound is refused, never silently cut: notes 16 KiB, an idea's original text and a
      capture's text 48 KiB, URLs 2 KiB, at most 32 tags of 1–64 bytes.
  - **Projection.**
    - Only changed registers are written.
    - A conflicted register keeps Core's value when it is a candidate. That choice carries no authority.
    - A device's edits count as the owner's corrections.
    - A shared text or link capture also becomes R1's news item.
    - A deletion is audited under `.pairedDevice(<installation>)`. Each deleted item has its own deletion
      operation; deleting one item deletes no other.
  - **Follow-ups.**
    - Follow-ups are stored in `ledger_followups` (migration v6) in the deciding transaction and done at least once.
    - A read deduplicates them. Payloads that no longer decode are counted and dropped on completion.
  - **Found in review, before the M3b commits.**
    1. **Deleting a synced preference.**
       - *The fault.* The first version refused the deletion. That broke R1's requirement that the owner can
         inspect, edit and delete preferences (R1 MEM-01 and DATA-05).
       - *Why not reset to a default.* Schema 1 has no verb that clears a preference. Setting the configured
         default instead cannot always be expressed: `ideas.explorationPerWeek` maps to a rounded budget, and
         `reminders.channels` cannot be empty.
       - *The fix.* Core publishes the preference's empty state as an ordinary entity record, without an
         operation. It removes the earlier values from the change log and retires the signed content of the
         operations that set them (R2-SYNC-07).
       - *A failed first attempt.* The protocol's `removal` record was tried first. The replica-level test showed
         that members then showed their own earlier accepted value again. A replica overlays accepted work until
         its base for the item reaches the decision (M2 rule), and a removal leaves no base. The empty state
         moves the base past every earlier decision.
       - *Later sets.* A set decided after the removal sets the value again, even one a device made before it
         learned of the removal. A cleared preference is a setting returned to its default, not a deleted item,
         so "deletion wins" does not apply.
    2. **Channel choices.**
       - *The fault.* `reminders.channels` sets the host-wide `notifications.enabled`, so a device could turn on
         notifications that the host's configuration turns off.
       - *The fix.* Core rejects a device's channel choice as `invalid_value` when it names notifications while the
         configuration turns them off, or email while Core's administration turns it off. The `ProjectionAllowlist`
         contract and plan §3.3 ("Channel choices cannot enable a global channel") require this.
       - *Consequence.* `DomainProjection` now takes the host's configured owner settings.
    3. **Whole display text.**
       - *The fault.* The projection compared candidates with Core's whole text, while the register holds its
         512-byte prefix. A device re-saving the title it showed, or a conflict, could replace Core's whole title
         or summary with the prefix.
       - *The fix.* A candidate equal to the prefix of Core's text keeps the whole text.
    4. **No projection failure on Core's own values** (the R2-DEC-11 obligation). Core's current deadline or
       preference value is converted to the wire only to find it among the candidates. A value that cannot travel
       is no longer an error, so it cannot block later releases.
  - **Recorded differences and limitations.** These are not faults of this step.
    - A device may set an estimate up to the schema-1 bound of 10,080 minutes. R1's own commands keep 1–1,440.
      Core stores the device's value as given.
    - Appended notes (`add_note`) stay in the canonical state but are not projected into R1's notes text.
    - An idea that arrives before its capture is not linked from the capture (`resultingIdeaID`).
    - Content over the wire bounds waits for artifacts, which come in a later milestone.
    - Suppression of escalation for conflicted fields belongs to §8 (M8).
- **Obligations on later milestones.**
  - **M3c.**
    - Compose the host's services over `LedgerRecordStore`.
    - Open the ledger once per process with `DomainProjection(configured:)` from the host's configuration.
    - Run a consumer that propagates `CoreFollowUps` as R1 propagates `DomainChange`, then completes them.
  - **M3f.**
    - The v1 legacy path applies the channel rule and the preference removal.
    - Existing R1 records get canonical states before routing applies. Changing a record that has none is refused
      as corrupt.
  - **M3b2.** Devices' plan-block, reminder and proposal actions. Done: R2-DEC-13.
- **Evidence.** All under `.tmp/r2/20261224-m3/`.
  - `authority-tests-03/`: 26 tests in 4 suites (logs 67–68). The first version, `authority-tests-01/`, passed 22
    (logs 32–33 and 45–46).
  - `ledger-engine-tests-03/`: 33 tests, the 32 engine scenarios plus the preference removal on real member
    replicas (logs 69–70). The `removal`-record attempt failed that test (`ledger-engine-tests-02/`, log 54).
  - `ledger-tests-02/`: 35 ledger tests (logs 71–72).
  - Mutation checks: seven on the first version (`mutations-01/`, logs 38–44) and seven on the review fixes
    (`mutations-02/`, logs 59–65). Every mutation failed at least one test, and every file was restored byte for
    byte.
  - Before the M3b commits:
    - lint (log 66);
    - the debug build with tests, without warnings (log 73);
    - the R1 suite, 376 tests in 66 suites (log 74);
    - the owner harness, 28 PASS on the debug build (log 75).
- **Requirements:** SYNC-01, SYNC-03, SYNC-06, SYNC-07, TRUST-05, ARCH-02, SCOPE-01 (R1 behaviour kept).

## R2-DEC-13 — M3b2 devices' agenda actions at Core

- **Origin.**
  - R2-DEC-12 moved devices' plan-block, reminder and event-proposal actions to M3b2. These choices fill details
    that plan §7 ("From proposal to owner intent"), §3.4 (the held-block and reminder rows) and §3.3 step 3 leave to
    the implementation. They were made on 2026-12-24.
  - None changes the architecture or adds an external dependency. `LisaCoreDomain` now also depends on the
    package's own `LisaAgenda` and `LisaPlanning`.
  - `docs/SYNC-PROTOCOL.md` ("Devices' agenda actions at Core (M3b2)") states them as rules.
- **Decided.**
  - **The effect carries its operation.** `LedgerEffect.entity` now carries the decided operation. A planning
    action's date, zone, reviewed placement and block identifier are in its payload, not in the reduced state.
  - **Binding.**
    - A planning action binds the block of its work at the placement the owner saw, preferring the block
      identifier the device named.
    - An identifier alone never binds. A reused identifier on other work, or on the work at another time, is not
      the block the owner acted on (F-06). A new suggestion is never promoted to an accepted block.
  - **Agreed intents.** The register for the action's date, occurrence and part gives the owner's effective intent.
    - *Accept, lock and complete* give the bound block that state.
    - Without a bound block, Core holds the work at the reviewed placement, but only on a current plan (the
      planning date is today or later in the owner's zone), only while the work can still be planned, and only
      when the time is free: no busy calendar event and no other held block. Completion is history and needs
      neither. Otherwise the intent stays in the canonical state and the plan gets a note.
    - A block Core adds has an identifier of Core's own form, `<subject key>#<n>`.
    - *Adjust* follows R1's `PlanBlockMove` rules on a current plan and locks the block at its new time. A move
      that R1 would refuse leaves a note with R1's reason.
    - *Reject* marks the block rejected. R1 remembers the rejection only when the owner saw the work's current
      planning facts, so a changed suggestion can return.
    - *Defer* releases the block's slot.
    - An earlier held placement of the same register that the action replaced is released. Completed work stays.
  - **Seen planning facts.** A new digest, `lisa-planning-suggestion-v1`, covers the work's identity and type, its
    estimate, deadline and priority, and the planning date. A device sends it as `suggestion_fingerprint`. Core
    computes it from the agreed registers and refuses to remember a rejection when any of them is in conflict.
  - **Disputed placements.**
    - Concurrent intents on one register hold no time. The work's accepted and locked blocks at any candidate
      placement become suggestions, and the plan asks the owner to choose.
    - The reminders of every block that stops holding time are cancelled in the deciding transaction (§3.3 step 3
      suppression, §7 "invalidating superseded placements under §8").
  - **Replanning.**
    - A current plan is planned again by R1's planner around the blocks it holds, keeping its rejections. A current
      plan Core has not made yet is computed first.
    - A plan for a past date, or for another zone, is not planned again and gains no block and no move. Accept,
      lock, complete, reject and defer change only the bound block's state, replaced placements are released, and
      a dispute note becomes one of the plan's warnings. Without a stored plan the action is audited as skipped.
  - **Lifecycle.** Acceptance or a move schedules an idea available for planning, and completion marks it explored,
    as R1's own block actions do. Completing a block never completes a task.
    - Core derives this consequence from the reconciled planning action (§7) and decides no `idea.set_lifecycle`
      operation for it. Every replica holds the same action and derives the same consequence. Core's idea record
      can therefore show `scheduled` or `explored` while the replicated lifecycle register still holds the owner's
      last explicit choice. An explicit lifecycle change from either side replaces the derived value.
  - **Audit and follow-up.** Each planning action is audited as `plan.block-<verb>` (`plan.block-move` for adjust,
    `plan.block-disputed`) under `.pairedDevice(<installation>)`. A changed plan records the new R1 domain change
    `.planChanged(<plan>)`, which does not trigger planning: the plan is already replanned.
  - **Admission** (`invalid_value`). Core refuses an action on work it does not hold, a placement outside the
    planning date's day in the zone, and a move that is not on whole minutes. The schema already checks the zone,
    the date and that the placement has positive length.
  - **Reminders.**
    - Admission requires Core's reminder with the payload's occurrence.
    - Core's reminder takes the occurrence's canonical outcome. A closure acknowledges it when any device
      acknowledged and otherwise dismisses it. A snooze defers it to the latest instant, unless Core's reminder is
      already snoozed to that instant or later, or fired at or after it.
    - A finished reminder (acknowledged, dismissed, completed, cancelled or suppressed) stays as it is.
    - The reminder's notification intents are resolved and its pending deliveries suppressed. The change is
      audited as `reminder.<action>` under the device. Acknowledgement never completes the task.
  - **Event proposals.**
    - A new digest, `lisa-proposal-review-v1`, covers the proposal's identity, title and timing: the content the
      owner reviewed, not its match state.
    - Admission requires the proposal, a review digest equal to Core's current content and a revision Core issued.
      Accepting a dismissed proposal is refused: dismissal is final in R1 unless the owner resolves it.
    - Acceptance means the owner reports the event added to a calendar (R1's "reported added"). Lisa never writes
      to a calendar. Dismissal dismisses.
    - Concurrent different decisions conflict on the `decision` field. Core keeps the decision its record reflects
      when it is a candidate, otherwise the first in display order. The conflict stays until the owner resolves it.
    - A change advances the proposal's change sequence, is audited as `proposal.reviewed` under the device and
      records `.proposalChanged`.
  - **Core's own agenda actions** on plans, reminders and proposals stay R1-local, as before: Core decides no
    canonical operation for them. Devices see their effect through Core's plan, reminder and proposal projections.
  - **R1 transaction helpers.** The projection uses R1's own rules inside the deciding transaction through new
    public static entry points: `PlanService.compute`, `replan`, `calendar` and `fingerprint`,
    `ReminderService.cancelAll` and `record`, and `EffectiveSettings.overlay`. The existing instance methods call
    them, so R1's behaviour is unchanged.
- **Recorded limitations.** These are not faults of this step.
  - No snooze policy bound exists yet, so the latest snooze instant is not limited (§3.4 "policy-permitted
    instant within bounds"). M8 binds it.
  - Rejections are remembered only when a device's `suggestion_fingerprint` follows the definition above. M5
    clients must compute it. Until then a rejected suggestion may return, which is the safe direction.
  - The planning payload's `proposal_digest`, `versions_digest` and `checkpoint` are kept as evidence of what the
    owner saw. Core does not check them against current state, and does not compare the observed work revision.
  - R1's planner drops an accepted block that now overlaps a buffer or protected time, with R1's own warning.
  - Split portions rely on R1's planner, which counts each held portion once.
- **Obligations on later milestones.**
  - **M3c.** The follow-up consumer passes `.planChanged` and `.proposalChanged` to `LisaApplication.propagate`,
    whose reminder sync follows the replanned blocks. The v2 proposal projections publish the review digest
    (`DomainProjection.reviewDigest`).
  - **M5.** Clients send `suggestion_fingerprint` and the proposal review digest as defined here, and derive an
    idea's lifecycle consequence from its planning actions as Core does.
  - **M8.** Bind the snooze policy and the §8 firing and suppression rules for device-held slots.
- **Evidence.** All under `.tmp/r2/20261224-m3/`.
  - `authority-tests-08/`: 53 tests in 7 suites (logs 119–120). These are the 26 M3b tests of the third iteration
    and 27 M3b2 tests of planning, reminder and proposal actions, all on real Core databases.
  - Earlier iterations:
    - `-04/` passed 47 tests (logs 78–79).
    - `-05/` failed one new test (log 81), because two tasks created at the same instant tie in R1's planning order.
      `-06/` creates the second task a minute later and passed 49 tests (logs 82–84, and log 90 after the final
      line-length change).
    - `-07/` had two wrong expectations in its new tests (log 118). The other-zone test had the same creation tie,
      and R1's replanning drops a remembered rejection from the plan rather than keeping a rejected block. `-08/`
      corrects both.
  - Mutation checks on `AgendaProjection.swift`:
    - `mutations-03/`, logs 91–116: 26 mutations against `-06/`. 21 failed at least one test.
    - The five that passed were a later Core snooze, a plan in another zone, work that can no longer be planned,
      and the reminders of rejected and moved blocks. `-07/` and `-08/` add a test for each.
    - `mutations-04/`, logs 121–125: each of the five fails its new test.
    - Every file was restored byte for byte.
  - Before the M3b2 commits:
    - lint (logs 126–127);
    - the debug build with tests, without warnings (log 128);
    - the R1 suite, 376 tests in 66 suites (log 129);
    - the owner harness, 28 PASS on the debug build (logs 130–131);
    - the 35 ledger tests (logs 132–133) and the 33 engine scenarios (logs 134–135), on the final source.
- **Requirements:** WORK-01, WORK-04, SYNC-06, SCOPE-01 (R1 behaviour kept).

## R2-DEC-14 — M3c1 member authentication and replication checkpoints

- **Origin.**
  - Plan §4.1 gives each device a random 256-bit credential, with only its SHA-256 verifier at Core. Plan §5.1
    requires application authentication on the device listener even inside the VPN, gives loopback no authority,
    and has `POST checkpoints` persist installation acknowledgements but never advance a checkpoint on request
    receipt. The roster binds each member's TLS client leaves (`transport_leaves`).
  - M3c1 is the ledger's part. The TLS listener (M3c2) and the `/v2` routes (M3c3) build on it. These choices were
    made on 2026-12-24. None changes the architecture or adds a dependency.
  - `docs/SYNC-PROTOCOL.md` ("Member authentication and checkpoints (M3c1)") states them as rules.
- **Decided.**
  - **Two proofs.** A device request authenticates with both its device credential and the TLS client leaf its
    connection proved possession of. Either alone is refused: a copied credential is useless without the private
    key of a bound leaf, and so is that key without the credential.
    - The credential is 32 bytes, and its SHA-256 verifier is on record.
    - The current roster lists its installation as active. A revoked installation is refused as `revoked`.
    - The SHA-256 of the leaf's SPKI equals one of that installation's bound leaves, compared in constant time.
    - That binding's `not_after_ms` is later than Core's clock.
    - Anything else is `unauthenticated`, with a reason that names no secret.
  - **No other authority.** Loopback, a VPN address or a reverse proxy confers nothing. Such connections present
    no client leaf, so member routes need Lisa's native TLS listener (M3c2).
  - **Verifiers.** Core stores SHA-256 of the credential, not a slow password hash. The credential is uniformly
    random and 256 bits long, so a fast digest suffices, and it is the `credential_verifier` the enrollment request
    already carries. Core looks up a verifier by value, which reveals nothing about other credentials.
  - **Admission.** Admission stores the verifier (migration v7, `ledger_member_credentials`) in the transaction that
    publishes the roster. A verifier or installation that already has one refuses the admission and leaves the
    roster unchanged; the table's uniqueness and length constraints repeat both checks. A member admitted without a
    verifier cannot authenticate on the device listener.
  - **Checkpoints.** Core keeps one report per installation and scope (migration v7, `ledger_checkpoints`): the
    epoch, the position through which the device durably installed, and when Core received it.
    - Only an active member reports, for itself, for Core's scope and current epoch, at a position from the epoch
      start to the head.
    - A lower report replaces a higher one: a device restored from its own backup really is behind.
    - Reading changes or a snapshot never records a report.
    - A revoked member's last report stays as evidence.
  - **Errors.** `CoreLedgerError` gains `unauthenticated` (HTTP 401), `revoked` (403) and `epochMismatch` (409).
    M3c3 maps them to the protocol codes `unauthenticated`, `revoked` and `epoch_mismatch`.
- **Recorded limitations.** These are not faults of this step.
  - No path issues credentials or leaves yet. Enrollment (M3d) admits them. Credential refresh and leaf renewal
    (§5.1 `credentials/refresh`, `keys/renew`) need the §6 identity coverage and follow M3d and M3e.
  - Failed authentication is not counted per source. A 256-bit credential cannot be guessed, and the listener's
    connection and request limits bound the load.
  - Every test ledger has one epoch starting at position 0, so the lower bound of a report at a later epoch start
    is not exercised until M3e creates later epochs. Reports of an earlier epoch remain with their epoch; M3e
    decides what recovery does with them.
- **Obligations on later milestones.**
  - **M3c2.** Request and accept client leaves on the TLS device listener, and give the router the SPKI and
    validity of the leaf each connection proved possession of. Refuse member routes on plain and reverse-proxy
    listeners.
  - **M3c3.** Authenticate every member route with both proofs and map the errors. Record a checkpoint only from
    `POST checkpoints`, after the device's durable installation.
  - **M3d.** Admit the enrollment request's `credential_verifier` and leaf pin.
  - **M3e.** Carry or retire credentials and checkpoints across a new epoch.
- **Evidence.** All under `.tmp/r2/20261224-m3/`.
  - `ledger-tests-03/`: 41 tests in 11 suites (logs 136–139). These are the 35 earlier ledger tests and six new
    tests of authentication and checkpoints, on real Core databases. One test confirms the database and its
    write-ahead log hold the verifier and never the credential. The first build (log 137) failed on two missing
    `await`s in the new tests.
  - `mutations-05/`, logs 140–152: 13 mutations of authentication, admission and checkpoints. Each failed at
    least one test, and every file was restored byte for byte. Two of them, removing the duplicate and length
    checks, were refused by the table constraints instead, as an untyped database error.
  - Before the M3c1 commits (`regression-m3c1-01/run.sh`):
    - lint (log 153);
    - the debug build with tests, without warnings (log 154);
    - the R1 suite, 376 tests in 66 suites (log 155);
    - the owner harness, 28 PASS on the debug build (logs 156–157);
    - the 53 authority tests (logs 158–159) and the 33 engine scenarios (logs 160–161), rebuilt on the M3c1
      source.
- **Requirements:** TRUST-02, TRUST-04, SYNC-05, API-02, API-03.

## R2-DEC-15 — M3c2 and M3c3: client leaves on the TLS listener and Core's `/v2` member API

- **Origin.**
  - Plan §5.1 lists Core's `/v2` routes. It also requires:
    - application authentication on the device listener, even inside the VPN;
    - that loopback confers no authority;
    - request limits by route and `no-store` responses;
    - that a checkpoint never advances on request receipt.
  - Plan §4.1 binds each device's TLS client leaf in the roster and requires roster membership and verified
    certificate policy at each data handshake. R2-DEC-14 gave the ledger's part.
  - M3c2 is the TLS listener's part and M3c3 the router over the ledger. These choices were made on 2026-12-24. None
    changes the architecture or adds a dependency.
  - `docs/SYNC-PROTOCOL.md` ("Core's member API (M3c2, M3c3)") states them as rules.
- **Decided.**
  - **Client leaves (M3c2).** A native TLS listener can request client certificates
    (`APIClientCertificates.requested`).
    - It asks for a certificate in every handshake, names no certificate authority, and completes the handshake
      with or without one.
    - It does not validate the chain: a device leaf is self-signed, and the roster, not an authority, binds it.
      BoringSSL still verifies the client's CertificateVerify signature with the leaf's key (checked in the pinned
      source), so a connection carries a leaf only when its client holds the leaf's private key.
    - The connection reads the leaf once, at its first complete request: its SPKI DER and validity, as
      `APIPeer.clientLeaf` (`LisaAPIContract.APIClientLeaf`, free of NIO).
    - A listener that does not request certificates, a plain listener and a reverse proxy carry no leaf, so member
      routes refuse every request on them.
  - **Router (M3c3).** `CoreDeviceAPI`, in the new target `LisaCoreAPI`, answers the eight member routes from the
    ledger and opens no socket. Checks run in this order: route, method, both proofs, body, then the route's query
    and document. A response's status always equals its code's HTTP status.
    - An unknown `/v2` route is `unsupported_feature` (426). The protocol has no not-found code, and an unknown
      route is a feature this Core does not serve. The refusal names no part of the path, so nothing a caller sends
      is reflected before it is authenticated.
    - A wrong method is `invalid_value`. A GET with a body is `invalid_value`. A body above the route's bound is
      `limit_exceeded`, judged only after authentication. The bounds are 4 KiB for a checkpoint, 64 KiB for a
      lookup and the transport bound for a submission.
    - Query parameters are strict. Integers are decimal without sign or leading zeros, at most 16 digits.
  - **Authentication at the router.**
    - The credential travels as `Authorization: Bearer`, in unpadded base64url; the scheme is compared without case.
    - The leaf's key must parse as P-256, even when the roster binds its digest: only a P-256 device key is a
      device leaf.
    - Core's clock must be within the leaf's validity. The start may be up to `certificateClockSkewSeconds` ahead
      (default 300) for devices whose clocks run fast, while the end has no grace.
    - Then the ledger checks both proofs (R2-DEC-14).
  - **Transport documents.** They are canonical JSON like every R2 message, but unsigned. Each carries signed
    statements as their exact canonical bytes, and every statement is verified on its own, so the documents need no
    signature of their own. Their authority is the authenticated connection's.
  - **No separate snapshot manifest.** Plan §5.1 lists `snapshot/manifest` and `snapshot/chunks`. Each signed
    snapshot page already carries its cut and the position it reaches (R2-DEC-11), and a request without `cut`
    starts a new cut at the head. A manifest would add a round trip and nothing a device verifies, so
    `/v2/snapshot/manifest` is not served.
  - **Health.** It carries redacted readiness by capability (`admission`, `coverage`) and only the requester's own
    last checkpoint, so the device can tell its lag. It names no other installation and holds no owner content.
  - **Refusals.** Every refusal is an error document `{code, detail, retry}`.
    - `retry` follows the status: 401 `after_reauthentication`, 403 `stop`, 409 `after_refresh`, 429, 503 and 507
      `later` (with `Retry-After: 5`), and anything else `never`. A 401 carries `WWW-Authenticate: Bearer`.
    - Closed admission is `temporarily_unavailable`, and reads are still served.
    - An internal failure is `temporarily_unavailable`, "Core cannot serve this request now". It is logged as a
      warning, by route and error kind only.
    - Other refusals are logged at debug level, by route and code.
  - **Checkpoints.** `POST /v2/checkpoints` answers `204`. Reading changes or snapshots never records a report.
  - **Settings.** `legacy` (`open` or `closed`, as capabilities reports it) and `certificateClockSkewSeconds`
    (zero or more). Anything else refuses to build the API.
- **Defects found and fixed before commit.**
  - The first router test run (log 181) stopped on an arithmetic overflow trap. The transport documents decoded
    statements with a byte bound of `Int.max`, and the field reader's base64 bound overflowed. A single final
    non-application lookup would have stopped Core. A named 64 MiB ceiling replaced it, and the document's decoding
    limits stay the binding bound.
  - While the tests were written, the router answered a GET with a body as `limit_exceeded`, because the size check
    ran first, and an unknown route's refusal repeated its path. Both were changed to the rules above.
- **Recorded limitations.**
  - Per-handshake certificate policy (key usage, extended key usage, basic constraints and the self-signature)
    needs an X.509 parser, which is P-08 (swift-certificates), pending the owner's decision. Until then:
    - the handshake proves possession of the leaf's key;
    - the router checks the key type and the validity window;
    - the roster binds the exact SPKI, and the credential is also required.
  - R1 Apple clients answer a client-certificate request with default handling. That they then continue without a
    certificate follows URLSession's documented behaviour, but it is not verified on an Apple platform
    (NOT_RUN_ENVIRONMENT).
  - No host serves the router yet; M3c5 composes it.
  - `handle` runs short synchronous ledger transactions, so its caller must run it where blocking briefly is
    allowed, never on a NIO event loop.
  - Failed authentication is not counted per source (R2-DEC-14).
- **Obligations on later milestones.**
  - **M3c4.** A device-side HTTPS `CoreLink` over these documents. It presents the device's client leaf, pins
    Core's server SPKI, bounds every response, follows each refusal's `retry` and reports checkpoints only after
    durable installation.
  - **M3c5.** Compose the router on a native TLS listener that requests client certificates, off the event loop.
    Refuse `/v2` on plain and reverse-proxy listeners. Raise the body bound for `/v2` only, keeping v1's limits.
  - **M3d.** The enrollment routes. **M3e.** Readiness `coverage` and the epoch rules.
- **Evidence.** All under `.tmp/r2/20261224-m3/`.
  - **M3c2.**
    - `tls-tests-01/` (logs 164–165) failed twice, on errors in the tests' own checks. curl's `-o` applied to the
      first URL only, and `s_client` prints "No client certificate CA names sent" even without a certificate
      request.
    - `tls-tests-02/` (logs 166–167): six tests over real TLS on loopback, with certificates made by OpenSSL and the
      OpenSSL and curl clients. They cover TLS 1.2 and 1.3, concurrent connections, a connection without a
      certificate, RSA and expired leaves passed on for the router to judge, no CA names, and no leaf on a
      listener that does not request one, on plain loopback or behind a reverse proxy.
    - `mutations-06/` (logs 168–170): three mutations, each failing a test, every file restored.
    - Regression before the M3c2 commits (`regression-m3c2-01/run.sh`, logs 171–177): lint, the debug build
      without warnings, the R1 suite of 376 tests in 66 suites, the harness with 28 PASS, and `tls-tests-02/`.
  - **M3c3.**
    - `router-tests-01/` (logs 180–183): 18 tests in 4 suites on real Core databases. They cover the router's
      authentication, routes and bounds, every member route verified as a device verifies its statements,
      availability, and redaction. Log 181 is the overflow above; logs 182–183 the run after the fix.
    - `mutations-07/` (logs 184–206): 23 mutations of the router, its refusals and a transport document. Each failed
      at least one test, and every file was restored byte for byte. Under r07 a test then stopped on an unguarded
      index after its expectations had failed. `router-tests-02/` is a copy that requires lengths before indexing.
    - Regression before the M3c3 commits (`regression-m3c3-01/run.sh`, logs 207–221):
      - lint;
      - the debug build with tests, without warnings;
      - the R1 suite, 376 tests in 66 suites;
      - the owner harness, 28 PASS;
      - rebuilt on the final source: `router-tests-02/` (18 tests), `tls-tests-02/` (6), `ledger-tests-03/` (41),
        `authority-tests-08/` (53) and `ledger-engine-tests-03/` (33).
- **Requirements:** TRUST-02, TRUST-04, SYNC-05, API-01, API-02, API-03, SEC-03.

## R2-DEC-16 — M3c4: devices' HTTPS link to Core

- **Origin.**
  - Plan §3.3 gives the engine one port to Core, `CoreLink`, and §5.1 lists Core's `/v2` member routes, which
    M3c3 answers (R2-DEC-15). R2-DEC-15 left M3c4 a device-side HTTPS link. It must present the device's client
    leaf, pin Core's server key, bound every answer, follow each refusal's `retry`, and report checkpoints only
    after durable installation.
  - These choices were made on 24 and 25 December 2026. None changes the architecture or adds a dependency.
  - `docs/SYNC-PROTOCOL.md` ("Devices' link to Core (M3c4)") states them as rules.
- **Decided.**
  - **A portable link over an injected transport.** `HTTPCoreLink`, in the new target and library `LisaCoreLink`,
    implements `CoreLink` over `LisaAPIContract.APITransport`. It depends on the engine, the replica, the protocol
    and the API contract, and on no network library.
    - The platform's transport supplies TLS. It presents the device's client certificate and accepts only a server
      key the roster pins (`tls_pins`, SPKI SHA-256). The link adds the credential and never holds a key or a
      certificate.
    - R2's devices are Apple apps, whose transport is URLSession. R1's `URLSessionTransport` and
      `PinnedServerTrustEvaluator` present no client identity and pin certificate bytes. Presenting the enrolled
      identity and pinning the key belong to enrollment and the clients (M3d, M5).
    - A NIO client in the product was rejected. The product's NIO serves Core only, and a Linux device transport
      is not in R2's scope.
  - **Requests.**
    - Every request carries `Authorization: Bearer <credential>` (unpadded base64url) and
      `Accept: application/json`. A request with a body declares `Content-Type: application/json`.
    - A page asks for between one record and the batch bound, which is all Core serves.
    - A continued snapshot names its cut. `trust(since:)` names an anchor key.
  - **Answers.**
    - An answer is used only when its status is the route's: `204` for a checkpoint, `200` otherwise.
    - It must declare a JSON media type, with or without parameters.
    - It must decode within its bound. The control bound applies to trust, capabilities, health and refusals, and
      the transport bound to everything else.
    - A submission answer has one reply per operation.
    - Anything else is `CoreLinkError.invalidAnswer`. Signed statements reach the engine as their exact bytes, and
      the engine verifies each one.
  - **Refusals.**
    - Another status is a refusal only when it carries a JSON error document whose code's status equals the
      response's status: `CoreLinkError.refused(document, retryAfterSeconds:)`.
    - `Retry-After` counts only as one to five ASCII digits, at most 86 400 seconds. Any other form, such as the
      HTTP date, gives no delay, and the scheduler's own back-off applies.
    - A transport failure stays the transport's own `APITransportError`.
  - **No retries in the link.** The scheduler (M5) follows `retry` and the delay.
    - Sending an operation again is safe because Core decides an operation once.
    - After a lost answer, the device's next catch-up records the decision from Core's history. It neither sends
      the operation again nor looks it up (verified below).
  - **Checkpoints.** `reportCheckpoint(_:)` reports the replica's durable `InstalledPosition`. Before the replica
    has installed an epoch and scope, it sends nothing and returns false.
  - **Beyond the engine's port.** `trust(since:)`, `capabilities()` and `health()`, for enrollment and the
    clients' status.
- **Two faults in the test tooling, not the product.** The tests run curl once per request, many at a time.
  - In log 232, under parallel load, a device's trust request returned a truncated trust update. The engine refused
    it (`verification failed: trust: malformed_json`), so nothing was installed.
    - The cause was the tests' process runner. It assembled curl's output in the process's termination handler
      while a readability handler could still be appending a chunk. curl had exited 0, so it had received the whole
      body Core declared.
    - `link-tests-06/` read each output to its end on a thread of its own, and its curl transport compares the body
      with `Content-Length`.
  - In the first mutation run (`mutations-08/`, logs 242–270), six of the 29 runs ended in crashes of the test
    process inside Foundation's `Process.run()`, and once in a `FileHandle` read that a signal interrupted (EINTR).
    No product code was on those stacks, and those six runs decided nothing about their mutations.
    - `link-tests-09/` starts its tools with posix_spawn, reads their output with poll and waits with waitpid. Each
      call is repeated when a signal interrupts it.
    - `mutations-09/` repeated all 29 mutations against it.
- **Recorded limitations.**
  - No Apple transport exists yet, and its behaviour can be verified only on an Apple platform
    (NOT_RUN_ENVIRONMENT here). curl, built on OpenSSL, stands in for the device's TLS stack in these tests.
  - Core in these tests is a host composed in the scratch package around the production ledger, router and API
    server, not the product host (M3c5). Its handler calls the router inside the server's request task, so the
    router's short transactions run on Swift's cooperative threads. No NIO event loop runs them: the server
    serves each connection in a task of its own, with no executor preference.
- **Obligations on later milestones.**
  - **M3c5.** The product host serves the router on the TLS device listener that requests client certificates,
    and never on an event loop.
  - **M3d.** Enrollment gives the device Core's origin, the roster's server pins, its client identity and its
    credential. The Apple transport presents the identity and pins the key.
  - **M5.** The scheduler follows `retry` and `Retry-After`, and reports a checkpoint after each installation.
- **Evidence.** All under `.tmp/r2/20261224-m3/`.
  - Log 222: the debug build with `LisaCoreLink`.
  - The link tests: a scratch package, copied anew for each fix.
    - `link-tests-01/` (log 223) and `link-tests-04/` (log 230) did not compile. The first had a `try` that did not
      cover a whole expression; the second passed bytes where a digest belongs.
    - `link-tests-02/` (logs 224–225): 8 of 9 tests. The lost-answer test expected the device to send its operation
      again or to look it up. Core's history gave the device the decision at its next catch-up instead.
      `link-tests-03/` expects one submission and no lookup (logs 226–229: 9 of 9, three times).
    - `link-tests-05/` (logs 231–232): 15 of 17 tests. One failure is the truncation above. In the other, a test of
      paged snapshots counted the device's own first snapshot request. `link-tests-06/` fixes both (logs 233–239:
      17 of 17, six times), and `link-tests-07/` adds a test of undeclared JSON (logs 240–241: 18 of 18).
    - `link-tests-08/` (log 271) did not compile: Swift's Glibc module does not declare `pipe2`. `link-tests-09/`
      uses `pipe` and `fcntl` (logs 272–278: 18 of 18, six times).
    - `link-tests-10/` adds a test of the transport bound (logs 308–311: 19 of 19, three times).
  - Mutations of the link. Each was run against the whole scratch suite, and every file was restored byte for byte.
    - `mutations-08/` (logs 242–270), against `link-tests-07/`: 23 of 29 failed a test. The other six are the
      crashes above.
    - `mutations-09/` (logs 279–307), against `link-tests-09/`: 28 of 29 failed a test, and nothing crashed. The
      survivor decoded change and snapshot answers within the control bound instead of the transport bound. It led
      to `link-tests-10/`.
    - `mutations-10/` (log 312): that mutation fails the test of the transport bound.
  - Regression before the M3c4 commits (`regression-m3c4-03/run.sh`, logs 313–329). The scripts in
    `regression-m3c4-01/` and `regression-m3c4-02/` were superseded before they ran.
    - lint;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS;
    - rebuilt on the final source: `link-tests-10/` (19 tests), `router-tests-02/` (18), `tls-tests-02/` (6),
      `ledger-tests-03/` (41), `authority-tests-08/` (53) and `ledger-engine-tests-03/` (33).
- **Requirements:** TRUST-02, TRUST-03, SYNC-03, SYNC-05, SYNC-08, API-02, API-03, LIMIT-01.

## R2-DEC-17 — M3c5a: Core mode in the host

- **Origin.**
  - Plan §3.3 makes Core decide every canonical change and has the application follow devices' decisions. §5.1
    serves the member routes on Core's TLS listener, with request limits by route and no admin access there. §5.2
    keeps v1 frozen and refuses its unsafe mutations with an upgrade refusal. §4.5 publishes new HTTPS keys in
    advance, §5.3 makes the cutover a separate step, and §6 never lets a restore rewind members.
  - Earlier decisions left this step obligations: the services over `LedgerRecordStore`, one ledger per process
    with the host's projection, and a follow-up consumer (R2-DEC-12, R2-DEC-13). The router is to run on a native
    TLS listener that requests client certificates, never on an event loop, with a body bound of its own for `/v2`
    only (R2-DEC-15, R2-DEC-16).
  - These choices were made on 25 December 2026. None changes the architecture or adds a dependency.
  - `docs/SYNC-PROTOCOL.md` ("Core mode in the host (M3c5a)") states them as rules. `docs/API.md`,
    `docs/SETUP-LINUX.md` §9, `docs/OPERATIONS.md` and `config.example.json5` describe them for the owner.
- **Decided.**
  - **A `core` configuration section, off by default.**
    - It holds `enabled`, `origin`, `signingKeySecret`, `exportKeySecret`, `nextTLSKeyPins` (at most three) and
      `certificateClockSkewSeconds` (0–3600, default 300).
    - The origin is exactly `https://host[:port]`, as rosters carry it. Core checks it again when it publishes it.
    - The keys are references to protected secrets, as every Lisa secret is: unencrypted P-256 PEM keys, in
      PKCS #8 or SEC 1 form.
    - Core mode needs `api.tls.mode native`, because a device proves itself with a client certificate that only
      Lisa's own TLS can request. The validator reports a missing origin or key reference, and any other TLS mode,
      at `core.enabled`.
  - **A new data directory only.**
    - Core mode creates its dataset only when the store holds no ledger and no records. A data directory with R1
      records is refused: converting them is the cutover (§5.3), which needs its own fence and the owner's
      approval.
    - A host without Core mode refuses a data directory that holds a Core ledger. Its writes would change records
      around the ledger, and members would never learn of them.
    - A signing key other than the one Core signs with is refused. A lost key is recovered by re-anchoring (§6),
      never by configuring another key.
  - **The ledger first.**
    - The host opens the ledger right after its store, before anything writes, with
      `DomainProjection(configured:)` from its configuration.
    - The host's services are composed over `LedgerRecordStore`. The owner's v1 changes on the owner listener are
      therefore Core's own decided changes, and members receive them.
    - One-off imports write through the same store. Today's importers write no record that replicates, so this
      changes nothing yet; it keeps future importers on the ledger.
  - **Pins and rosters.**
    - The roster pins the SHA-256 digest of the native TLS leaf's SPKI, then each configured next pin that differs
      from it, so a new key can be published before it is installed (§4.5).
    - `CoreLedger.updateDescriptor` now returns whether it published. At every start the host publishes a roster
      only when the origin, the pins or the export key changed.
  - **One TLS identity, and `/v2` only where members are.**
    - The identity is read when the host opens, and asks every connection for a client certificate. The listener
      for devices uses it.
    - The member API answers `/v2` on that listener only. Anywhere else, `/v2` is refused before authentication
      with `unsupported_feature` (`426`), and nothing of the request is reflected.
  - **v1 closed to devices until its converter exists.**
    - In Core mode, every request outside `/v2` on the listener for devices gets v1's `forbidden` error with
      status `426` and the v1 version header. Capabilities report `legacy: "closed"`.
    - v1's device path lacks the channel rule and the preference removal (R2-DEC-12), and v1 pairing would issue
      credentials outside Core's membership. Opening it waits for the converter (M3f).
    - R1 clients read the refusal: a queued change is marked failed and kept. The owner listener keeps v1 for the
      owner's command line.
  - **Body bounds by route at the server.**
    - `APIServerLimits.bodyBounds` holds bounds by path prefix. The first bound that covers a request's target
      applies; other targets keep `maxBodyBytes`.
    - A bound covers its prefix and the paths under it, at a segment boundary, before any query or fragment. It
      matches the target as sent, so a percent-encoded prefix gets the default, smaller bound.
    - In Core mode, `/v2` gets the largest route bound, which is the transport bound. Each route applies its own
      bound after authentication, and v1 keeps 256 KiB and its `413`.
  - **Follow-ups.**
    - An actor drains the ledger's follow-ups and passes them to `LisaApplication.propagate`, as R1 propagates its
      own changes, including `.planChanged` and `.proposalChanged` (R2-DEC-13).
    - It reads batches of 256, at most 16 per drain, and applies each batch before completing it. A crash
      therefore applies a batch again; the work is safe to repeat.
    - While the network server runs, every submission that Core answers with `200` wakes the consumer, without
      blocking the request. The consumer drains once when it starts, so an earlier run's follow-ups are applied
      without a new submission. It stops with the server.
    - Every runtime cycle also drains, through a new hook for the host's own steps (`HostRuntime`'s `steps`). This
      serves `lisa run-once` and the embedded host. A step's problem is reported in the cycle's outcome.
    - The same cycle compacts Core's expired history once per maintenance interval. A failed compaction is
      retried at the next cycle.
  - **The request path.** The handler runs Core's short ledger transactions in the server's request task, as the
    v1 router runs its own. No NIO event loop runs them (R2-DEC-15, R2-DEC-16).
  - **R1's restore never rewinds a Core dataset.**
    - `StoreRestore` refuses a backup that holds a ledger, and refuses to replace a database that holds one, with
      `RestoreRefusal.coreDataset`. Nothing is changed.
    - A database that cannot be read is still replaced, as in R1. Core's own recovery restores under a new
      recovery epoch (§6, M3e).
- **Rejected.**
  - Converting an R1 data directory when Core mode first starts. That is the cutover, which needs inventory,
    validation and a fence (§5.3).
  - Keeping v1 open to devices before the converter.
  - Applying follow-ups inside the submitting request. The member's answer would wait for replanning, and a
    failure there would look like a failed submission.
- **Recorded limitations.**
  - Devices cannot enroll yet (M3d). The tests admit members directly in the ledger with a credential verifier and
    their leaf's pin, as enrollment will.
  - A `/v2` body above the transport bound gets the server's own `413` in v1's format, before Core reads it. The
    engine never sends one.
  - The owner listener applies the same body bounds, then refuses `/v2`.
  - `lisa doctor` reports that Core's key references resolve, not that they hold P-256 keys. The host's start
    reports that.
  - A drain runs `propagate` on the consumer's actor, so it occupies one cooperative thread during its SQLite work,
    as R1's router does.
- **Obligations on later milestones.**
  - **M3c5b.** `lisa core` status, devices and revoke. A revocation releases waiting operations, so it wakes the
    consumer as a submission does.
  - **M3d.** Enrollment gives the device the roster's pins, its client identity and its credential.
  - **M3e.** Core recovery, which restores under a new recovery epoch where R1's restore refuses.
  - **M3f.** The converter opens v1 to devices (`legacy: "open"`) with the channel rule and the preference
    removal.
  - **DATA-03 projections (M3/M5).** The v2 proposal projections publish the review digest (R2-DEC-13). No v2
    proposal projection exists yet.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, over loopback, with synthetic keys,
  certificates and data. No Apple platform, physical device or deployed host took part.
  - Logs 330–337, on the M3c5a source:
    - the debug build without warnings (logs 330 and 333);
    - lint (log 331: four lines too long, then fixed; log 332: clean);
    - the R1 suite (log 334: the example configuration lacked the new `core` section, which
      `config.example.json5` now documents; log 335: 376 tests in 66 suites);
    - the owner harness, 28 PASS (logs 336–337).
  - The host tests: a scratch package, copied anew for each change. Each host opens through `LisaHost.open` from a
    configuration file that Lisa's loader reads, and `HostAPIServer` serves it on loopback TLS that asks every
    connection for a client certificate. Devices use the HTTPS link over curl with their client certificates and
    Core's pin; the owner uses the CLI's loopback transport over libcurl. Devices are admitted directly in the
    ledger, because enrollment arrives in M3d.
    - `host-core-tests-01/` (log 338) did not compile: a cancelled reminder's state carries a reason.
      `host-core-tests-02/` fixes the test (logs 339–340: 33 of 33).
    - `host-core-tests-03/` adds tests for the two survivors below and for a step's problem (logs 385–386: 35 of
      35).
  - Mutations of Core mode in the host. Each was run against the whole scratch suite, and every file was restored
    byte for byte.
    - `mutations-11/` (logs 341–384), against `host-core-tests-02/`: 42 of 44 failed a test. They cover the
      listeners' dispatch and refusals, the body bounds, the follow-up consumer and runtime step, the opening rules,
      roster publication, the configuration rules, the settings mapping and the restore guard. One survivor matched
      a body bound against the target with its query; the other ignored the configured clock skew for client
      certificates. They led to `host-core-tests-03/`.
    - `mutations-12/` (logs 387–389), against `host-core-tests-03/`: both survivors fail a test, and so does a new
      mutation that drops a step's problem.
  - Regression before the M3c5a commits (`regression-m3c5a-01/run.sh`, logs 390–408):
    - lint;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS;
    - rebuilt on the final source: `host-core-tests-03/` (35 tests), `link-tests-10/` (19), `router-tests-02/` (18),
      `tls-tests-02/` (6), `ledger-tests-03/` (41), `authority-tests-08/` (53) and `ledger-engine-tests-03/` (33).
  - Not tested, because nothing can exercise it yet: imports through the ledger's store. No importer writes a
    record that replicates.
- **Requirements:** API-01, API-02, API-03, CORE-03, CORE-04, CORE-06, TRUST-02, TRUST-03, TRUST-04, MIG-04, LIMIT-01,
  NOT-01, WORK-01 (each in part).

## R2-DEC-18 — M3c5b: `lisa core` status, devices and revocation

- **Origin.**
  - Plan §5.1 proposes `core` commands for health and devices, with administrative equivalents for listing and
    revoking members. An owner command against a running host uses the protected credential of its run and verifies
    the dataset, the volume, the listener generation and the process. Offline commands hold the exclusive lock and
    read SQLite with its write-ahead log, and inspecting the files grants no power to change them. §4.5 has the owner
    revoke a lost device: its credentials and waiting work stop, and the remaining devices learn of it.
  - R2-DEC-17 left this step the three commands, and the obligation that a revocation, which releases waiting
    operations, wakes the follow-up consumer as a submission does.
  - These choices were made on 25 December 2026. None changes the architecture or adds a dependency.
  - `docs/SYNC-PROTOCOL.md` ("Core's administration (M3c5b)") states them as rules. `docs/API.md`,
    `docs/OPERATIONS.md` ("Lisa Core administration") and `docs/SETUP-LINUX.md` §9 describe them for the owner.
- **Decided.**
  - **Three commands now.** `lisa core status` (the default), `lisa core devices` and `lisa core revoke`. The
    commands for enrollment, recovery, conversion, the cutover and delivery arrive with their features (M3d–M3f, M4,
    M8).
  - **Routes on the owner listener only.**
    - `GET /admin/core/status`, `GET /admin/core/devices` and `POST /admin/core/devices/{installation}/revoke`. None
      takes a body.
    - The checks run in this order: a local peer; the owner credential of the run; Core mode, without which the
      answer is `404` "does not run Lisa Core"; the route and method (`404`); no body (`400`); the installation
      (`400` with field `installation`, or `404` when it is not enrolled).
    - The listener for devices never serves them: it answers v1's `426` in Core mode and an unknown route otherwise.
    - The host's in-process owner transport serves them too, to the trusted local owner.
  - **v1 error bodies.** The owner's command line already reads `APIErrorBody`, and administration is no member
    protocol. Every answer has `Cache-Control: no-store`, and a `503` has `Retry-After`. The server adds the Bearer
    challenge to every `401`, so the administration adds none of its own.
  - **One overview in one transaction.** Status and devices are built from `CoreLedger.overview()`: Core's summary,
    the members of the current roster and the replication reports. The devices list shows, for each installation,
    the latest report of the current epoch by the time Core recorded it.
  - **Revocation.**
    - It reserves a position and publishes a roster that marks the installation revoked from there, without
      transport leaves or capabilities. The installation's waiting operations are evaluated again, which rejects
      them.
    - Revoking an installation already revoked changes nothing and answers `alreadyRevoked`.
    - Whether a request revoked the installation comes from the ledger's write transaction
      (`CoreLedger.revocation(of:nowMilliseconds:)`), not from a read before it. Of two revocations that run at
      once, exactly one answers that it revoked. `revoke(_:nowMilliseconds:)` keeps its signature and returns the
      same position.
    - Before it answers, the host drains the follow-ups once, on the consumer's actor, so the agenda takes in what the
      revocation released. A drain that stops at its bound wakes the consumer. This discharges R2-DEC-17's
      obligation. A failed drain is reported as `agendaProblem`; the revocation stands, and a later drain applies the
      rest.
  - **Inspection without a host.**
    - `status` and `devices` take the data directory's lock and open the database with
      `LisaStorage.openForReading`: a read-only SQLite connection with `query_only` set, which reads the committed
      changes in the write-ahead log.
    - The schema must be the current one; only opening for writing migrates. A missing database, or one without a
      ledger, is refused and nothing is created.
    - The ledger is read through `CoreLedgerInspection`, which holds no key and cannot sign. No writer incarnation
      starts and no roster is published, so the database and its log stay byte for byte as they were.
  - **Revocation without a host opens the host.** Signing the new roster needs Core's key and its writer, as every
    changing command does. A data directory without a Core dataset is refused first, because opening the host there
    would create a dataset.
  - **A data directory that cannot be used exits 4**, as R1's commands exit for every lock failure. No running host
    is asked.
  - **The running host is verified before it is trusted.**
    - The owner endpoint file must name the process that holds the lock, and carry a listener generation, a dataset
      and the data directory's identity. A file without them comes from a host without Core mode or an earlier
      version.
    - The identity is the directory's device and inode, following symbolic links, and must be the command's own data
      directory.
    - The dataset, read read-only without the lock, must be the one the data directory holds.
    - Every answer must carry the listener generation of the file (`Lisa-Listener-Generation`, 128 random bits for
      each start of the server) and name the dataset. A revocation is sent only after a status request has passed
      these checks. A mismatch exits 4 without using the answer.
  - **The owner endpoint file.** `lisa serve` writes the generation for every run, and the dataset and the directory
    identity in Core mode only, so a host without Core mode never computes them. The fields are optional, so a file
    of an earlier version still reads.
  - **Installation IDs on the command line.**
    - An installation ID is 22 base64url characters, so about one in 64 begins with `-`. ArgumentParser splits a
      token with one leading dash into short options, and looks for help among them before parsing.
      `lisa core revoke` with such an ID holding an `h` printed its help and exited 0 without revoking; without an
      `h` it failed as an unknown option.
    - `lisa core revoke` now answers help to `--help` only. It collects every input that is not an option
      (`.allUnrecognized`, which also collects the `--` that ends the options, so `--` is dropped), and requires
      exactly one, of 22 base64url characters. Anything else exits 1 and names the problem.
    - An ID that begins with `-` or `--` is read as written, and `lisa core revoke --config <file> -- <installation>`
      reads any ID.
  - **An R1 defect fixed on the way: reading the owner endpoint changed it.**
    - `OwnerEndpointFile.read()` removed staging directories as leftovers of an interrupted write. A reader that ran
      while `lisa serve` wrote the file removed the write in progress, and `lisa serve` failed to start with exit 1.
      Any `lisa` command in client mode could cause this.
    - Only the writer, which holds the lock, now removes leftovers, before it writes. Reading changes nothing.
    - No R1 test or harness case covered the removal on read, and D-44 does not describe it.
- **Rejected.**
  - Opening the host for `status` and `devices` without a running host. Opening migrates, starts a writer
    incarnation and may publish a roster, so inspection would change what it inspects.
  - Trusting the owner endpoint file on its process ID alone, as R1's client mode does. §5.1 asks for the dataset,
    the volume and the listener generation too.
  - Draining the released follow-ups only by waking the consumer. The answer would come before the agenda took them
    in.
  - Requiring `--` before installation IDs that begin with `-`. A copied ID would fail about once in 64.
  - Telling revocations apart by the overview read before the write. Two requests that ran at once both read the
    installation active and both answered that they revoked it.
- **Recorded limitations.**
  - The owner listener's local-peer check cannot be exercised over loopback.
  - The ledger failures that answer `400`, `409`, `500` and `503` cannot be reached through the routes without fault
    injection. A non-nil `agendaProblem`, and a drain that stops at its bound, are not exercised either.
  - Epochs change only from M3e, so the tests write reports of an earlier epoch directly in SQL.
  - An installation ID that begins with three dashes, about one in 262,144, must follow `--`. ArgumentParser refuses
    such a token before parsing (exit 64), and nothing is revoked.
  - The concurrent-revocation test depends on the scheduler to interleave two requests. It finds the race it guards
    against often, not always (Evidence).
  - The other R1 commands keep ArgumentParser's convention, so positional text that begins with `-` needs `--`.
- **Obligations on later milestones.**
  - **M3d.** Enrolled devices appear in `lisa core devices`, and enrollment's own commands join `lisa core`.
  - **M3e.** Recovery changes the epoch. The devices list already leaves out reports of earlier epochs.
  - **M3h.** The R1 defect above enters the findings register and the R1 rows of the matrix.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, over loopback, with synthetic keys,
  certificates and data. No Apple platform, physical device or deployed host took part.
  - Logs 409–416 and 419, 424, 486, on the M3c5b source as it grew:
    - the debug builds without warnings (log 410 failed on a compiler diagnostic, then fixed);
    - lint (log 412 found formatting, then fixed; logs 413, 427 and 506 clean);
    - the R1 suite after the first source (log 415).
  - The administration tests: a scratch package, copied anew for each change. Hosts open through `LisaHost.open`
    from configuration files that Lisa's loader reads. The owner listener is reached over curl, the in-process
    transports directly, and the command line through the `lisa` executable of the repository's debug build,
    offline and against `lisa serve` running as its own process. Members are admitted directly in the ledger,
    because enrollment arrives in M3d.
    - `core-admin-tests-01/` (logs 417–418): two failures. `DirectoryIdentity.of` did not follow symbolic links, a
      defect, fixed. The devices test expected a report that no device had made, a test error.
    - `core-admin-tests-02/` (logs 420–421): 29 of 29. One start of `lisa serve` failed with exit 1 and was retried:
      the R1 reader cleanup above.
    - `core-admin-tests-03/`: against the unfixed source, 300 of 300 writes of the owner endpoint failed while two
      readers read it (logs 422–423); after the fix, none of 300 (logs 425–426), 30 of 30.
    - `core-admin-tests-04/` (logs 428–429): one failure, a test error (admitting members reserves no position).
      `core-admin-tests-05/` (logs 430–431): 31 of 31.
    - `core-admin-tests-06/` (logs 489–490): 35 of 35, adding installation IDs that begin with dashes, the shapes of
      `lisa core revoke`'s inputs, an unusable data directory, concurrent revocations and the ledger's answer.
    - `core-admin-tests-07/` (logs 507–508): 35 of 35, with 30 rounds of concurrent revocations instead of 6.
  - Probes of the `lisa` executable's parsing (logs 487–488): `--help` is help and `-h` is an input; IDs with one
    or two leading dashes are read; three dashes exit 64; `--` is collected and dropped.
  - Mutations. Each ran against a whole scratch suite, after the `lisa` executable was built, and every file was
    restored byte for byte.
    - `mutations-13/` (logs 432–485), 53 against `core-admin-tests-05/`. 50 failed a test. They cover the documents,
      the routes and their refusals, the owner listener's and in-process dispatch, read-only inspection and its
      storage, the owner endpoint file, `lisa serve`'s endpoint, and the command line's checks of the running host.
      - m32, without `query_only`, survives: the read-only connection already refuses every write.
      - m49 did not compile, and m53 changed nothing. Both were replaced in `mutations-14/`.
      - Under m03, a random installation ID that began with `-` showed the parsing defect above (log 434).
    - `mutations-14/` (logs 491–505), 14 against `core-admin-tests-06/`. 13 failed a test.
      - n01 drops the use of the ledger's answer and was run three times. The concurrent test found it twice; one run
        (log 491) survived, because the scheduler never interleaved two requests.
      - n06 keeps `--` among the inputs and fails: ArgumentParser does collect it.
    - `mutations-15/` (logs 509–514): n01 five times against `core-admin-tests-07/`, whose 30 rounds found it
      every time.
  - Regression before the M3c5b commits (`regression-m3c5b-01/run.sh`, logs 515–535):
    - lint;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS;
    - rebuilt on the final source: `core-admin-tests-07/` (35 tests), `host-core-tests-03/` (35), `link-tests-10/`
      (19), `router-tests-02/` (18), `tls-tests-02/` (6), `ledger-tests-03/` (41), `authority-tests-08/` (53) and
      `ledger-engine-tests-03/` (33).
- **Requirements:** API-02, API-04, CORE-05, TRUST-03, TRUST-05 (each in part). The R1 fix concerns R1's ARCH-03
  (D-44).

## R2-DEC-19 — M3d1: first-bootstrap enrollment in the Core ledger

- **Origin.**
  - Plan §4.2 has the owner give each new device a single-use invitation. Its owner text names Core's origin, the TLS
    pin or CA, Core's key, the dataset, the enrollment ID, the intended name and class, an expiry and a token. Core
    keeps only the token's hash. §4.2 also proposes client certificates valid for 180 days.
  - §4.4 ("Core admits a request") serializes by enrollment ID, refuses unknown IDs and checks the proof before it
    reserves a new identity, and the invitation is consumed once.
    - "Lost/corrupt/wrong result": the device sends the byte-identical request again within the original window.
      Core keeps the signed, public-only result for seven days after consumption, then a compact record for the
      enrollment's lifetime, and answers `enrollment_response_purged` after the purge.
    - "Cancel or terminal expiry": status and cancellation use direct proofs challenged by a nonce and bound to
      purpose, attempt, request digest and candidate key.
  - §10 S-04/05 list the enrollment acceptance cases. P-08, the certificate dependency, is undecided, so this step
    parses no X.509. R2-DEC-18 left enrollment's commands to M3d.
  - These choices were made on 25 December 2026. None changes the architecture or adds a dependency.
  - `docs/SYNC-PROTOCOL.md` ("First-bootstrap enrollment at Core (M3d1)") states them as rules.
- **Decided.**
  - **M3d in five steps.**
    - M3d1, this record: enrollment in the ledger.
    - M3d2: the `/v2` routes, with the digest of the connection's client certificate.
    - M3d3: the owner's administration and commands, and the host's periodic sweep.
    - M3d4: the portable client, and enrollment end to end over TLS.
    - M3d5: introductions and pending owner decisions.
  - **Two tables, migration 8.**
    - `ledger_enrollments` keeps each invitation for its lifetime. Checks tie its columns to its state: the token
      hash exists exactly while it is open; the closing time exactly once it is closed; the request digest and the
      consumption time exactly once it is consumed; a result only then.
    - `ledger_enrollment_challenges` keeps Core's challenges, each nonce unique.
  - **Invitations.**
    - Mode `pin` only, with Core's first published pin and its current signing key.
    - Ten minutes of life and 32 random bytes of token.
    - At most ten open at once, and none while admission is closed.
  - **Challenges.**
    - A bootstrap challenge lives until its invitation expires, because the candidate sends its one request again,
      byte for byte, within that window.
    - A query challenge lives two minutes.
    - Four unused, live ones per attempt and purpose.
  - **Only proof failures count.** A wrong token, challenge, binding or certificate can come from someone guessing,
    so each counts and the fifth invalidates the invitation.
    - A failure binds its challenge to the failed request, so that no other request can use it. It records
      `enrollment_attempt_failed` with only the request digest, and commits before the refusal is answered.
    - Closed admission, a full roster or an identity in use is Core's own state. The refusal counts nothing, the
      invitation stays open, and the same bytes succeed once the owner has resolved it.
  - **The client certificate, without X.509 parsing.** The TLS handshake proved that the candidate holds the
    certificate's key.
    - Core binds that key: the certificate's SubjectPublicKeyInfo must be the request's transport key.
    - Core binds the exact certificate: the SHA-256 of its DER must be the request's `certificate_sha256`.
    - Core refuses an expired certificate, and one valid for more than 181 days from now: the plan's 180 days, and a
      day for a device clock ahead of Core's.
    - The roster binds the key's digest and the end of validity, as M3c1 authenticates.
  - **No capabilities.** The plan calls the scope of ordinary capabilities a proposed detail and allows no implicit
    administrative grant (§13). Enrolled devices receive none; M3d5 decides the delegation of introductions.
  - **The incarnation is evidence only.** The device still sends its first writer link with its first work.
  - **Identities are unique across Core and the roster.**
    - The installation and the credential verifier must not be registered.
    - No key of the request may be one of Core's signing keys or its export key, a signing or export key of a
      member, active or revoked, or the key of a client certificate that the roster binds.
  - **A full roster is `forbidden`.** `limit_exceeded` (413) describes the size of a request, and a full roster
    needs the owner to revoke a device.
  - **Results are kept seven days, then purged.** The record of the enrollment stays. The new code
    `enrollment_response_purged` answers HTTP 410: Core knows the request, its answer is gone for good, and no retry
    changes that.
  - **Time is recorded in its own transaction.**
    - `CoreLedger.expireEnrollments(nowMilliseconds:)` commits before each enrollment operation, so that no refusal
      afterwards undoes it. Each operation still applies it inside its own transaction too.
    - Once recorded, an expiry stands even if the clock later reads earlier.
    - A query challenge is forgotten one lifetime after it expires, so a late query learns `expired`.
  - **Queries before consumption bind no candidate key.** Core holds none before consumption. Status then reveals
    only the state, and cancellation only removes access. The enrollment ID travels only in the owner text and over
    TLS.
  - **An unknown attempt is `forbidden`.**
- **Rejected.**
  - Applying time's decisions only inside each operation's transaction, as the first version did. A refusal after
    the sweep rolled it back. In scratch run 539 the refused retry at seven days left the purged result stored, and
    an expired query challenge was answered `binding_mismatch`.
  - Counting refusals for closed admission, a full roster or an identity in use. They are no evidence of guessing,
    and Core's own state would invalidate the owner's invitation.
  - Granting ordinary capabilities at enrollment before their scope is decided.
  - Parsing the client certificate now. It needs P-08's dependency or a hand-written DER parser.
- **Recorded limitations.**
  - Two checks are defence in depth that no test reaches, and their mutations (q05, x07) survive:
    - a bootstrap challenge's own expiry, which equals its invitation's, checked first;
    - the sweep inside each operation's transaction, after the same sweep committed just before.
  - Nothing runs the sweep without a request until M3d3 adds it to the host.
  - The ledger is reached only in process until M3d2's routes.
- **Obligations on later milestones.**
  - **M3d2.** The routes, and the certificate's DER digest in `APIClientLeaf`.
  - **M3d3.** The host runs `expireEnrollments` periodically. The owner's commands create, list and cancel
    invitations, and show the owner text once.
  - **M3d5.** `EnrollmentProof.introduction` lacks the pairing transcript that `MemberAuthorization.introduction`
    needs: a change to the contract, to be decided there.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, in process, with synthetic keys and
  data. No TLS connection, Apple platform or physical device took part.
  - Builds without warnings (logs 536, 540, 603). Lint found four long lines (log 601), then was clean (log 602).
    The R1 suite passed 376 tests in 66 suites (log 604), and the owner harness 28 cases (logs 605, 607; log 606 is
    a report command with a wrong option).
  - The enrollment tests: a scratch package on real Core databases, copied anew for each change.
    - `enrollment-tests-01/` (log 537) did not compile: a `try` inside `&&`, a test error.
    - `enrollment-tests-02/` (logs 538–539): 3 of 22 tests failed. Two failures were the product defect above,
      fixed. The third was a test error: a helper expected a bound challenge after the failure that invalidates its
      invitation, which deletes it.
    - `enrollment-tests-03/`: a build reusing the copied build folder failed (log 541), because the module cache
      names its folder; a fresh build passed (log 543). Two of 23 tests failed (log 544), both assuming the old
      behaviour of time.
    - `enrollment-tests-04/` (logs 545–546): 23 of 23.
    - `enrollment-tests-05/` (logs 595–596): 29 of 29. It adds the transport documents' codecs and the tests for
      the mutations below.
  - Mutations. Each ran against a whole scratch suite, and every file was restored byte for byte.
    - `mutations-16/` (logs 547–594), 48 against `enrollment-tests-04/`. 42 failed a test; q05 and x07 survive as
      described. Four survivors showed gaps: a request naming another key of Core's history (q07), an installation
      that only the roster names (a03), a member's certificate key (a05), and the start of the new signing key's
      validity (a08).
    - `mutations-17/` (logs 597–600): those four against `enrollment-tests-05/`, all failing a test.
  - Rebuilt on the final source and passing (logs 608–625): `enrollment-tests-05/` (29 tests), `ledger-tests-03/`
    (41), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `router-tests-02/` (18), `tls-tests-02/` (6),
    `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-07/` (35). They open their Core
    databases through migration 8.
- **Requirements:** TRUST-01, ADD1-05, ADD1-06 (each in part: first bootstrap at Core, without routes, a client,
  introductions or local approval).

## R2-DEC-20 — M3d2: the enrollment routes of Core's `/v2` API

- **Origin.**
  - Plan §5.1 lists `POST enrollment, enrollment/status, enrollment/cancel, challenges` for scoped bootstrap,
    proof-bound status and cancellation "as §4", with no general queries. It requires application authentication on
    the device listener and permits "only purpose-specific pre-membership and recovery requests using the proofs
    below".
  - R2-DEC-19 put the ledger's side of enrollment in place and left the routes, and the digest of the connection's
    certificate in `APIClientLeaf`, to M3d2. P-08 is still undecided, so nothing parses X.509.
  - These choices were made on 25 December 2026. None changes the architecture or adds a dependency.
  - `docs/SYNC-PROTOCOL.md` ("Enrollment routes (M3d2)") states them as rules, and `docs/API.md` (Core mode)
    summarizes them.
- **Decided.**
  - **Four POST routes, answered before member authentication.** `/v2/challenges`, `/v2/enrollment`,
    `/v2/enrollment/status` and `/v2/enrollment/cancel`.
    - A candidate holds no credential, so they read none. Each request carries its own proof, which the ledger
      checks (R2-DEC-19).
    - They are served where member routes are: only on the TLS listener for devices.
  - **Checks before the ledger.** The method, then the body's bound, then no query parameters.
    - The bounds are 1 KiB for a challenge request, 64 KiB for an enrollment request and 4 KiB for a query. Each is
      many times the document's size.
    - A refusal here reaches no ledger code, so nothing is recorded or counted.
  - **The certificate's DER travels with the client leaf.**
    - `APIClientLeaf.certificateDER` is optional and defaults to nil, so existing callers keep compiling. A handler
      that needs it refuses as if no certificate was presented.
    - The network server always fills it, and reports no certificate when it cannot encode one. BoringSSL keeps the
      received certificate and replays its signed part; it encodes the signature's fields anew as DER. A certificate
      sent as DER therefore keeps its bytes.
  - **The router checks what the ledger cannot see.**
    - A request without a certificate is `unauthenticated`.
    - A certificate whose start lies beyond the clock skew allowed for members (300 seconds by default) is
      `not_yet_valid`. The ledger never sees the start, and a candidate's clock ahead of Core's is no evidence of
      guessing, so this is not counted.
    - The end of validity reaches the ledger in milliseconds. An end that does not fit is `invalid_value`, also not
      counted.
    - The ledger counts an expired certificate and one valid for longer than 181 days, as R2-DEC-19 decided.
  - **One query kind per route.** A status query on the cancellation route, or the reverse, is `invalid_value`. Its
    challenge stays unspent, so a candidate's mistake costs no challenge.
  - **Logs name candidate routes** by their path, as member routes are logged.
  - **The server-wide bound for `/v2` includes the candidate routes.** With standard limits it stays the transport
    bound, 715,436 bytes.
- **Rejected.**
  - Requiring a credential or a certificate for challenges and queries. A candidate has no credential; a challenge
    request carries no secret and the ledger limits challenges; a query spends a single-use challenge and, once a
    device is enrolled, must verify with its key.
  - Counting a certificate that is not valid yet: see above.
  - Parsing the certificate in the router. That waits for P-08.
- **Recorded limitations.**
  - A certificate sent in an encoding other than DER has another digest at Core, so its enrollment fails as
    `binding_mismatch`, counted. Lisa's own client (M3d4) sends DER.
  - Anyone who can reach the listener can send a request that decodes, and Core then runs the ledger's sweep, a write
    transaction, before refusing it. The server's connection limits and the ledger's limit on live challenges bound
    this; no other rate limit exists.
  - The owner cannot create invitations through the host until M3d3; the tests create them through the ledger.
  - The candidate routes cannot raise the server-wide bound today: the member route `receipts/lookup` has the same
    64 KiB bound as the largest candidate route. Its mutation (d02) therefore survives as an equivalent. The code
    includes the candidate routes so that a later change to a bound keeps the rule.
- **Obligations on later milestones.**
  - **M3d3.** The owner's routes and commands for invitations, and the host's periodic sweep (R2-DEC-19).
  - **M3d4.** The portable client sends its certificate as DER, and reads `not_yet_valid` as a clock problem.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys, certificates and
  data. The TLS tests ran over loopback with certificates made by OpenSSL and curl as the client. No Apple platform,
  physical device or external network took part.
  - Builds without warnings (logs 626, 662). Lint found one long line (log 627), then was clean (logs 628, 661). The
    R1 suite passed 376 tests in 66 suites (log 663), and the owner harness 28 cases (logs 664–665).
  - The route tests: a scratch package, copied anew for each change.
    - `enrollment-routes-tests-01/` (log 629) did not compile: an overload of a test helper, a test error.
    - `enrollment-routes-tests-02/` (logs 630–631): 14 tests (15 cases) pass. Eleven run in process. Three run over
      TLS on a host opened from its configuration file and served by its own network server: an enrollment with an
      OpenSSL certificate followed by the new member's trust fetch through the production link, the refusals, and
      certificates dated 10 and 2 minutes ahead of Core's clock.
    - An enrollment over TLS is admitted only when the SHA-256 that the request names, computed from the DER that
      openssl wrote, equals the digest Core computed from the DER its server reported.
  - Mutations: `mutations-18/` (logs 632–660), 29 against `enrollment-routes-tests-02/`. 28 failed a test, d02
    survives as described, and every file was restored byte for byte.
  - Rebuilt on the final source and passing (logs 666–685, `regression-m3d2/run-suites.sh`):
    `enrollment-routes-tests-02/` (14 tests), `enrollment-tests-05/` (29), `ledger-tests-03/` (41),
    `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `router-tests-02/` (18), `tls-tests-02/` (6),
    `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-07/` (35). `router-tests-02/` and
    `link-tests-10/` build client leaves without a DER in process and pass unchanged.
- **Requirements:** TRUST-01, ADD1-05, ADD1-06 (each in part: first bootstrap at Core over its routes, without a
  client, introductions or local approval).

## R2-DEC-21 — M3d3: the owner's invitations and the never-seen review

- **Origin.**
  - Plan §4.2 has the owner create each invitation "on an owner-only administrative surface". It asks to "support
    list/cancel and never-seen device review" and to "present single-use owner text once". §5.1's administrative
    equivalents also report unseen devices.
  - R2-DEC-19 and R2-DEC-20 left this step the owner's routes and commands for invitations, and a periodic run of the
    ledger's deadlines in the host. R2-DEC-18 left enrollment's commands to `lisa core`.
  - These choices were made on 25 December 2026. None changes the architecture or adds a dependency. Schema 9 adds one
    column.
  - `docs/SYNC-PROTOCOL.md` ("Owner enrollment administration (M3d3)") states them as rules. `docs/API.md` and
    `docs/OPERATIONS.md` ("Lisa Core administration") describe them for the owner.
- **Decided.**
  - **Three routes on the owner listener, three commands.**
    - `POST /admin/core/invitations` creates an invitation, `GET /admin/core/invitations` lists them newest first, and
      `POST /admin/core/invitations/{enrollment}/cancel` cancels one. They are checked in M3c5b's order (R2-DEC-18),
      and the listener for devices never serves them.
    - `lisa core invite --name <name> --class <class>`, `lisa core invitations` and `lisa core cancel-invitation
      <enrollment>`. An enrollment ID is read as an installation ID is (R2-DEC-18): help answers `--help` only, and an
      ID that begins with `-` is read as written.
  - **The owner text appears once.**
    - Only the creating answer carries it, and `lisa core invite` prints it once, to standard output. Core keeps only
      the token's hash (R2-DEC-19), so no listing, log or later answer can show it.
    - An owner who loses it cancels the invitation, or lets it expire, and creates another.
  - **The contract checks names.** `CoreInvitationRequestDTO.nameProblem` accepts 1–64 bytes of UTF-8 without control
    characters or line breaks (Unicode categories Cc, Zl and Zp). Every listing therefore shows a name on one line,
    and the bound is the protocol's. `lisa core invite` checks a name before it opens anything, and Core checks it
    again.
  - **The request is bounded.** A body over 1,024 bytes is refused (`413`) before it is decoded. A missing, empty or
    undecodable body is `400`. Keys the schema does not name are ignored, as on every route.
  - **The ledger's write decides a cancellation.**
    - `CoreLedger.invitationCancellation(_:nowMilliseconds:)` first applies time's decisions, in their own
      transaction and again inside its own. It then closes the invitation only if it is still open, and says whether
      it did. Of cancellations that run at once, exactly one answers that it cancelled.
    - `cancelInvitation(_:nowMilliseconds:)` keeps its signature.
    - An invitation that is no longer open answers `alreadyClosed: true` and stays as it is. A used one keeps its
      device, and `lisa core cancel-invitation` names the revocation that would remove it.
  - **Core records each installation's first sighting.**
    - Schema 9 adds `ledger_member_credentials.first_seen_ms`. An installation's first successful authentication on
      the listener for devices writes Core's time there. The write is a short transaction after the read that
      authenticated, and it applies only while the column is unset.
    - Every later authentication only reads. A refused authentication writes nothing.
    - A request that authenticates and is then refused for its content still records the sighting: the device
      connected with both proofs. The refusal itself changes nothing else.
    - The migration fills the column from each installation's earliest checkpoint report, since only an authenticated
      member reports.
  - **The never-seen review.**
    - The status counts the active installations without a first sighting (`neverSeenDevices`). A revoked one is not
      counted: nothing is left for the owner to do about it.
    - The devices list gives `enrolledAt`, when Core registered the credential, and `firstSeenAt`.
    - `lisa core status` names the count and the command to review it, and `lisa core devices` marks each device
      never seen.
  - **Listing only reads.** The route and the offline `lisa core invitations` compute each state as of the request
    (`CoreLedger.invitations(nowMilliseconds:)`), so an invitation past its expiry reads `expired` before anything
    records it. While no host runs, the command reads through `CoreLedgerInspection`, as `status` and `devices` do.
  - **Creating and cancelling write the ledger.** While no host runs, `lisa core invite` and `lisa core
    cancel-invitation` open the host, as `lisa core revoke` does.
  - **Deadlines in every cycle.**
    - A host in Core mode runs `expireEnrollments` in each runtime cycle, in its own transaction, after the follow-ups
      and compaction. An expired invitation loses its token hash and challenges, and a result is purged seven days
      after its use, while no request arrives.
    - A failure is logged by its kind and reported as the cycle's problem, and the next cycle tries again.
    - This discharges R2-DEC-19's obligation.
  - **Logs name no invitation.** Creation and an effective cancellation are logged as notices without the owner text,
    the name or the ID.
  - **Refusals.**
    - `409` while ten invitations are open, or while admission is closed.
    - `404` for an invitation Core does not hold.
    - `400` with field `enrollment` for a malformed invitation ID, and with field `name` for a name Core cannot use.
- **Rejected.**
  - Recording the time of every authentication, a "last seen". Every request would write, and §4.2 asks only about
    devices never seen.
  - Writing the first sighting within the authentication's read. Every authentication would take the write lock,
    although only the first one writes.
  - Storing the owner text, or any way to show it again. It holds the token, of which Core keeps only the hash.
  - Counting revoked installations as never seen.
  - Telling cancellations apart by a read before the write. R2-DEC-18 found that race for revocations.
  - Applying deadlines only when a request arrives. On a quiet Core, an expired invitation would keep its token hash
    and challenges, and a result would outlive its seven days.
- **Recorded limitations.**
  - Admission can be closed only through SQL until M3e, so the tests reach the `409` for closed admission that way.
  - An installation that authenticated before schema 9 but never reported a checkpoint reads as never seen until it
    next authenticates.
  - Of first authentications that run at once, the time recorded is that of the write that commits first. It can be
    slightly later than the earliest request.
  - An installation's first authentication costs one write transaction more.
  - If the creating answer is lost, for example on a dropped connection, the owner text is lost with it. The
    invitation then expires unused after ten minutes, or the owner cancels it.
  - The revocation hint of `lisa core cancel-invitation` names `lisa core revoke <installation>`. For an installation
    ID that begins with three dashes, about one in 262,144, that command is refused (exit 64) and nothing changes;
    the owner adds `--`, as R2-DEC-18 describes.
- **Obligations on later milestones.**
  - **M3d4.** The portable client enrolls with the owner text that `lisa core invite` prints, over TLS end to end. Its
    first authenticated request is its first sighting.
  - **M3e.** The owner opens and closes admission. A restore invalidates open invitations (§6).
  - **M3h.** Harness cases, matrix rows and the register for the owner's invitations and the never-seen review.
  - **Core's export.** The export that §5.1 lists reports unseen devices from `first_seen_ms` when it is built. No
    step of the plan's M3 list builds it yet.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, with synthetic keys, certificates and
  data. TLS ran over loopback with certificates made by OpenSSL and curl as the client. No Apple platform, physical
  device or external network took part.
  - Builds without warnings (logs 686, 694, 696). Log 689 failed when the disk filled. That left two truncated static
    libraries, which failed the next build (log 692). Superseded scratch build output was removed (log 691), then the
    truncated libraries (log 693). Lint found five long lines, an indentation and a missing line break (log 687),
    then was clean (logs 688, 695).
  - The invitation tests: a scratch package, copied anew for each change.
    - Hosts open from configuration files that Lisa's loader reads. The owner listener is reached over curl, the
      in-process transports directly, and the command line through the `lisa` executable of the repository's debug
      build, offline and against `lisa serve` running as its own process.
    - Members are admitted directly in the ledger, or enrolled through the ledger with synthetic candidates, because
      Lisa's own enrollment client arrives in M3d4.
    - `core-invitations-tests-01/` (log 697) did not compile: a missing import, a test error.
    - `core-invitations-tests-02/` (logs 698–699): one of 18 tests failed. The concurrent first sightings admitted 20
      members at once, beyond the roster's 10 active devices, a test error.
    - `core-invitations-tests-03/` (logs 700–701): 18 of 18. Each round of concurrent first sightings revokes its
      member.
    - `core-invitations-tests-04/` (logs 702–703): 19 of 19. It adds a cycle whose deadline step fails.
    - `core-invitations-tests-05/` (logs 704–705): 19 of 19. The command line's offline listing now reads an
      invitation past its expiry. The superseded copies' build output was removed (log 706).
    - `core-invitations-tests-06/` (logs 757–758): 20 of 20. A second SQLite connection holds the write lock: an
      installation already seen authenticates at once, and a first authentication waits for the lock and keeps
      the time that connection recorded meanwhile. A probe typechecked its helpers first (log 756).
    - Concurrency: 20 rounds of 8 first authentications at once, and 30 rounds of 8 cancellations at once.
    - The command-line tests search every file of the test's folder and data directory, the database and logs
      included, for each owner text and its token, raw and in base64url, base64 and hex. No file holds one.
  - Mutations. Each ran against a whole scratch suite, after the `lisa` executable was built, and every file was
    restored byte for byte.
    - `mutations-19/` (logs 707–755), 48 against `core-invitations-tests-05/`. 46 failed a test. They cover the
      first sighting's write, its time, its row and its guard; the sightings in the overview; the backfill;
      the cancellation's outcome, sweep and closing state; the name rule and the routes in the contract; the owner
      routes' bodies, bound, refusals, logging and answers; the never-seen review; the cycle's deadlines and their
      failure; the offline listing's clock; and the command line's checks and texts.
    - Two survived: a02, which writes at every authentication behind the guard, and a04, which drops the guard.
      Neither changes anything that suite observed.
    - `mutations-20/` (logs 759–761): both against `core-invitations-tests-06/`, both failing its write-lock test.
      Under a02 a later authentication waited for the lock and failed as busy after five seconds. Under a04 the
      waiting write replaced the time recorded meanwhile.
  - Regression before the M3d3 commits (`regression-m3d3/run.sh`, logs 762–788):
    - lint, clean;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS with the expected case-list digest;
    - rebuilt on the final source and passing: `core-invitations-tests-06/` (20 tests),
      `enrollment-routes-tests-02/` (14), `enrollment-tests-05/` (29), `authority-tests-08/` (53),
      `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and
      `core-admin-tests-07/` (35).
    - `ledger-tests-03/` failed one test (log 774) and `router-tests-02/` four (log 780). Each compared table
      fingerprints across requests that included a member's first successful authentication, which now records
      its first sighting. Under M3c1 no authentication wrote, so the tests assumed none would.
    - `ledger-tests-04/` (logs 789–790, 41 tests) and `router-tests-03/` (logs 791–792, 18 tests) have each member
      authenticate once before the fingerprint is taken, and check that its first sighting was recorded. Every
      refusal, and every later success, must still leave the tables unchanged. Both pass.
- **Requirements:** TRUST-01, ADD1-05, ADD1-06 (each in part: the owner's side of first bootstrap, without the
  device's client, introductions or local approval).

## R2-DEC-22 — M3d4: the portable enrollment client

- **Origin.**
  - Plan §4.2 and §4.4 describe the device's side of first bootstrap:
    - checks before any byte;
    - a challenge without the token;
    - one exact signed request, stored before it is sent ("Prepared → possibly submitted") and sent again only byte
      for byte;
    - verification of the result and of first trust, anchored on the owner text;
    - one completion marker ("Result → paired");
    - status and cancellation, bound to proofs.

    §10 S-04/05 test them.
  - R2-DEC-19 and R2-DEC-20 built Core's side. R2-DEC-21 left this step its obligation: the portable client enrolls
    with the owner text that `lisa core invite` prints, over TLS end to end, and its first authenticated request is its
    first sighting.
  - These choices were made on 25 December 2026. None changes the architecture or adds a dependency. `LisaCoreLink`
    now also depends on `LisaTrust`, `LisaCrypto` and `LisaTime`, modules of this package.
  - `docs/SYNC-PROTOCOL.md` ("Device enrollment client (M3d4)") states them as rules.
- **Decided.**
  - **The client is portable and works through ports.**
    - `DeviceEnrollment`, an actor in `LisaCoreLink`, enrolls through three things the platform supplies: the protected
      store (`EnrollmentVault`), the transports (`CoreTransportFactory`) and the new identity (`CandidateIdentity`).
    - `HTTPEnrollmentLink` sends the four enrollment requests and checks each answer's status, type, size and shape, as
      `HTTPCoreLink` does. It neither signs nor verifies.
    - Nothing in the client logs. It uses Foundation and Lisa's own modules, and no Apple-only framework. The Apple
      adapters follow in M5.
  - **The identity holds together without parsing its certificate.**
    - The three keys must be distinct.
    - The certificate is 1 byte to 16 KiB and must carry the transport key's exact SubjectPublicKeyInfo. Parsing it
      waits for P-08.
    - Core binds the certificate that the TLS connection presents, and the request binds its SHA-256.
    - Key references are 1–256 printable ASCII bytes, which the platform chooses and Lisa hands back unchanged.
  - **Checks before any byte.** The invitation must be unexpired by the device's clock, for the identity's class and
    in `pin` mode. An owner CA (`ca` mode) is refused until P-08.
  - **The challenge must be the owner text's Core's.** It must be signed by the Core key that the owner text names,
    and bound to the invitation's enrollment ID and dataset. Otherwise no request is prepared and nothing is stored.
  - **One exact request.**
    - The request is signed once, with a new installation, incarnation and 256-bit credential.
    - It is stored as `prepared`, and stored again as `submitted` before the first send.
    - Every retry sends the identical bytes, which Core answers with the stored result (R2-DEC-19).
  - **Core's refusal decides the attempt's next step.**
    - `forbidden` and `expired` say only that Core took no request, so a status query decides between them. A full
      roster waits for the owner, because the same request may succeed later. An expired certificate or challenge
      closes the attempt while the invitation stays open, because the same bytes can never succeed. An invitation
      that Core already closed closes the attempt alike.
    - `conflict` and `enrollment_response_purged` are final.
    - `not_yet_valid` waits for Core's clock.
    - A refusal with `retry` `later` waits, with Core's `Retry-After`. Any other refusal is final for these bytes;
      a new attempt may start from the owner text while the invitation lasts.
  - **A result after a rotation of Core's key.**
    - A result signed by the saved issuer is verified and staged at once.
    - A result signed by another key is verified against trust, which the next step establishes from the owner text's
      key through the roster's key continuity. A pending attempt therefore still pairs after a rotation.
  - **First trust is anchored on the owner text.**
    - With its new credential, the device fetches trust since the owner text's key and establishes it from that key.
    - The result must be signed by one of Core's verified keys, in an epoch the trust recognizes.
    - The roster must be no older than the result's, and the very roster when the versions match.
    - An active member must hold exactly the request's identity.
    - Core's descriptor must still carry the owner text's origin and pin.
  - **A result that trust does not confirm is dropped.** The attempt returns to `submitted`, so that the identical
    request recovers the result Core stored, and nothing is installed. A revoked installation closes the attempt.
  - **The membership is published once, before the attempt goes.** The membership record is stored first, then the
    attempt is removed. After a crash between the two, `resume` checks that both name the same request digest and
    finishes the removal without a request.
  - **The recovery window is a day after the invitation's expiry** (plan §4.4). A `submitted` or `cancelling` attempt
    is sent again until then, and then closes as `unresolved`. A `prepared` attempt was never sent, so it closes at the
    expiry.
  - **Cancellation.**
    - A `prepared` attempt is cancelled on the device.
    - A `submitted` one is stored as `cancelling` before its query, and from then on only the cancellation is sent,
      until Core answers.
    - A result Core had committed closes the attempt as `committedBeforeCancellation`. The device does not use the
      membership, and the owner revokes the installation.
  - **Queries.**
    - The query challenge must be bound to the attempt.
    - Its signature is verified when the saved issuer made it. After a rotation, the pinned TLS connection
      authenticates it, as it does the unsigned status answer.
    - A `binding_mismatch` counts only when a second query, over a fresh challenge, repeats it. Core gives that answer
      both for an invitation another request used and for a challenge it no longer knows. A query that reaches Core
      more than two challenge lifetimes after its challenge, for example after the device was suspended, meets the
      second case.
  - **Secrets end with the attempt.**
    - Closing drops the request, which carries the token, the credential and any staged result.
    - The records' descriptions, debug descriptions and reflection name no secret.
  - **Every record made reads back.** A record keeps requests and results of at most 64 KiB and trust of at most one
    control message, and the store decodes records within 1 MiB. A result over 64 KiB is not staged; the attempt waits
    instead.
  - **Calls take turns.** A call while another runs is refused as `busy`. A new instance over the same store continues
    where the last one stopped.
- **Rejected.**
  - Signing the request again for a retry. A second request for the same invitation would conflict with the first,
    and Core could already hold either.
  - Closing the attempt on `forbidden` at once. A full roster is the owner's to fix, and the same request succeeds
    afterwards.
  - Waiting on `expired` while the invitation stays open. The same bytes can never succeed.
  - Reading every `binding_mismatch` from a query as use by another request. A late query would close a pending
    cancellation with a false alarm.
  - Verifying every query challenge with the saved key. After a rotation, a pending attempt could then never be
    queried or cancelled.
  - Starting an attempt from a challenge that another key signed. The device holds no trust yet to verify that key.
  - Parsing the certificate in the client now. It needs P-08's dependency or a hand-written DER parser.
  - Keeping the owner text. The stored request carries the token only while the attempt is open.
- **Recorded limitations.**
  - An invitation issued before a rotation of Core's key cannot start an attempt after it: the challenge is signed by
    the new key, which the owner text does not name (`invalidChallenge`). The owner issues a new invitation.
  - The certificate check finds the key's bytes in the certificate. Full X.509 checks wait for P-08, and Core checks
    the key on the TLS connection.
  - The device's clock decides the expiry before sending and the recovery window. A device clock that is wrong can make
    the device stop early or try too long; Core's own checks still decide admission.
  - A query delivered late twice in a row is still read as use by another request.
  - The TLS tests reach the invitation's origin, a name no resolver knows there, at the served loopback port. curl
    checks the server key against the pins and not the host name. M5's Apple adapter checks both.
  - The tests cannot count the challenge rows of a served host, because the ledger's storage is internal to its
    module.
- **Obligations on later milestones.**
  - **M3d5.** Introductions and pending owner decisions keep the same records and states where they apply. The
    introduction proof carries the signed introduction and both confirmations, while Core's check of an
    introduction also takes the pairing transcript; M3d5 decides how Core obtains it.
  - **M5.** The Apple adapters:
    - the vault as non-synchronizable, device-only Keychain items;
    - the transport over URLSession, with the client identity and evaluation of the host name and the pins;
    - the keys and the certificate issuer;
    - a user interface that shows **Paired** only on `paired`, and the first sync separately.
  - **M3h.** Harness cases, matrix rows and register entries for the client.
  - **P-08.** An owner CA (`ca` mode) and full certificate checks.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, with synthetic keys, certificates and
  data. TLS ran over loopback with certificates made by OpenSSL and curl as the client. No Apple platform, physical
  device or external network took part.
  - Builds of `LisaCoreLink` without warnings (logs 793, 796, 805). Lint found nine long lines and a missing line break
    in the new files, with Package.swift's two earlier findings because that run included it (log 794), then was clean
    (logs 795, 797, 798, 806).
  - The client tests: a scratch package, copied anew for each change.
    - In process, the client enrolls against Core's production `/v2` API over real Core databases. A test wire can
      keep a request from Core, lose or replace Core's answer, hold a request, or act before Core receives it. Over
      loopback TLS, a host in Core mode opens from a configuration file through its production composition root, and
      curl is the device's TLS client.
    - `enrollment-client-tests-01/` (log 799) did not compile: a missing import, a test error.
    - `enrollment-client-tests-02/` (log 800) did not compile: `#expect` expands a key path argument into a call
      that can throw, a test error.
    - `enrollment-client-tests-03/` (logs 801–802): 29 of 31. Two tests forged results with `SignedMessage.sign`,
      which refuses a key other than the one the body names, a test error.
    - `enrollment-client-tests-04/` (logs 803–804): 31 of 31 in 5 suites.
    - `enrollment-client-tests-05/` (logs 807–808): 35 of 35 in 6 suites. It adds certificates Core cannot bind,
      results that name another roster or epoch, untrusted query challenges and late queries.
    - `enrollment-client-tests-06/` (logs 809–810): 38 of 38 in 7 suites. It adds an admission between a refusal
      and its status query, a cancellation's deadline and a purged result.
    - `enrollment-client-tests-07/` (logs 878–879): 40 of 40 in 8 suites. It adds a result Core signed before
      rotating its key and recovered after the rotation, and `lisa serve` running as its own process: a device enrolls
      with the owner text `lisa core invite` printed, and `lisa core devices` lists it active and seen. The `lisa`
      executable of the repository's debug build was built first (log 877).
    - The TLS tests search every file of the data directory and the devices' stored records, and the `lisa serve`
      test also the server's output, for each invitation's token, raw and in base64url, and for the owner text.
      None holds one.
  - A defect found while the mutations were planned, and fixed before `enrollment-client-tests-05/`: the client read
    every `binding_mismatch` answer to a query as use by another request. Core gives that answer also for a query
    challenge it no longer knows, so a query delivered more than two challenge lifetimes after its challenge would have
    closed a pending cancellation as `usedByAnotherRequest`. The client now asks again over a fresh challenge and
    believes only a repeated answer (log 805). The late-query test covers both queries.
  - Mutations. Each ran against a whole scratch suite, and every file was restored byte for byte.
    - `mutations-21/` (logs 811–875, driver log 876), 65 against `enrollment-client-tests-06/`. 63 failed a test.
      They cover the checks before any byte; the challenge's signature and binding; the records before sending, the
      recovery deadline and the expiry, each at its boundary; each refusal's next step; the result's binding and
      signature, and dropping a result trust does not confirm; trust's anchor, device, origin, pin, roster version,
      digest, epoch and revocation; the publication order and the paired time; the records' agreement and turns;
      the certificate and reference checks; cancellation in each phase, its record, conflicts and deadline; the
      queries' verification, binding and confirmed mismatches; an admission after a refusal and a purged result; the
      records' validation, recovery window and redaction; and the link's status checks, routes and `Retry-After`.
    - Two survived: r11 and r12, the size bounds the records' initializers check. With the standard limits no input
      reaches them: requests are built from certificates of at most 16 KiB, an answer over 64 KiB is refused before
      it is recorded, and trust is decoded within one control message first. The decoders check the same bounds when
      a record is read.
    - `mutations-22/` (logs 880–881): d49, which accepts a result only from Core's current key, against
      `enrollment-client-tests-07/`. It failed the rotation test.
  - Regression before the M3d4 commits (`regression-m3d4/run.sh`, logs 882–911), on the sources whose digests
    `notes/m3d4-committed-sources.sha256` records, the same the mutations ran on:
    - lint, clean;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS with the expected case-list digest (`harness-15/`);
    - rebuilt on the final source, each without warnings, and passing: `enrollment-client-tests-07/` (40 tests),
      `core-invitations-tests-06/` (20), `enrollment-routes-tests-02/` (14), `enrollment-tests-05/` (29),
      `ledger-tests-04/` (41), `router-tests-03/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33),
      `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-07/` (35);
    - `Package.resolved` had the same digest before and after.
- **Requirements:** TRUST-01, ADD1-05, ADD1-06 (each in part: the device's client for first bootstrap, without
  introductions, local approval or the Apple adapters).

## R2-DEC-23 — M3d5a: introductions and pending owner decisions at Core

- **Origin.**
  - Plan §4.3 lets the owner delegate introduction to a member under a policy version. Plan §4.4 asks that:
    - Core consume an introduction from a delegated presenter at once, and keep any other "waiting for owner
      approval" as protected public evidence;
    - the identical request recover its state, and different bytes conflict;
    - every check run again when the owner approves;
    - revoking the presenter invalidate its open introductions;
    - cancellation be possible before consumption.

    §5.1 has the matching messages and states. §10 F-02 tests pending decisions.
  - R2-DEC-22 left this step to decide how Core obtains the pairing transcript, which its check of an introduction
    takes along with the signed introduction and both confirmations.
  - M3d5 has three parts:
    - M3d5a: the contract and Core's ledger;
    - M3d5b: the routes, the owner's administration, the `lisa core` commands and the presenter's withdrawal route;
    - M3d5c: the candidate's and the presenter's clients, end to end over TLS.
  - These choices were made on 25 December 2026. None changes the architecture or adds a dependency. The contract
    gains:
    - the transcript in the introduction proof;
    - the answer kind `pending`, whose signed body the catalogue already had;
    - the states `waiting_for_owner_approval` and `rejected`.

    Schema 10 adds one table.
  - `docs/SYNC-PROTOCOL.md` ("Introductions at Core (M3d5a)") states them as rules.
- **Decided.**
  - **The proof carries the transcript.**
    - Core takes part in no pairing, so the candidate sends the pairing transcript in its request's proof.
    - The transcript holds only public values: the parties' keys and commitments, and Core's descriptor as both
      screens showed it.
    - Core computes its digest, which the introduction and both confirmations sign.
  - **Delegation is a roster capability under a policy version.**
    - Owner administration grants or withdraws the capability `introduce` for an active member.
    - Each change advances the dataset's policy version and publishes a roster.
    - Core consumes an introduction at once only when it names the current policy version and its presenter holds
      `introduce` at that moment. Any other authentic introduction waits for the owner; it is never refused for its
      delegation claim.
  - **The identical request recovers first.**
    - A request whose digest is the one the attempt holds receives the attempt's state before any check of time or
      trust. It recovers after the deadline, after a rotation of Core's key, after a restart, and from another client
      certificate, as for first bootstrap (R2-DEC-19).
    - For any other request, authenticity runs before the attempt's state is consulted. A request that is not authentic
      learns nothing about the attempt, creates nothing and counts nowhere. Core records only the security event
      `introduction_refused` with its digest.
  - **Core bounds the confirmation time.**
    - `confirmed_ms` may be at most five minutes (`TrustPolicy.standard.futureSkewMilliseconds`) ahead of Core's
      clock. A later one is an authenticity failure, `invalid_value`, and not counted.
    - An introduction lives at most ten minutes from its confirmation, so every deadline is at most fifteen minutes
      after Core receives it.
  - **Failures count per attempt.**
    - An attempt is its presenter and pairing session. After authenticity, each failed binding counts against it, and
      the fifth invalidates it.
    - Each failure keeps the earliest deadline of the attempt's introductions, so that another introduction for the
      same session cannot extend it. The deadline of a pending attempt is that minimum too.
  - **Each presenter has a quota.** At most eight new attempts per presenter are created within ten minutes,
    including withdrawals recorded before their introduction arrives (`throttled`, recorded nowhere). This bounds the
    rows that one member's introductions add.
  - **Rows stay.**
    - An attempt's row is never deleted, because a withdrawal must outlast any introduction that could still arrive.
    - Results are purged seven days after consumption, as for first bootstrap.
    - Every closed state drops the stored request, the pending answer and the certificate's end.
  - **A pending attempt keeps the exact request.**
    - It holds public keys, the transcript, signatures and the credential verifier, and no bearer secret.
    - It also holds Core's signed pending answer and the end of the submitting connection's certificate.
    - An approval rebuilds the evidence from these bytes.
  - **Identities are checked twice.** They must be unused when the attempt starts waiting, without counting, and
    again at approval.
  - **A decision names what it decides.**
    - The owner's approval or rejection names the presenter, the session, the pending version and the request's
      digest. A decision made on stale information is a `conflict`.
    - The pending version is always 1, because Core never rewrites a pending record.
  - **Approval runs every check again.**
    - Every check runs against Core's state at that moment, in the transaction that consumes: authenticity, with the
      epoch and the presenter's current key; every binding; the certificate; and the identities.
    - A check that can no longer pass closes the attempt as `invalidated`, recorded before the refusal.
    - Expiry is applied first, so an approval at or after the deadline finds the attempt expired.
    - A full roster or closed admission leaves the attempt waiting, because the owner can resolve either.
  - **Revocation invalidates the presenter's open and waiting attempts** in the revocation's transaction.
  - **The presenter may withdraw** its introduction.
    - An open or waiting attempt becomes `cancelled`.
    - When Core holds none yet, it records the attempt as `cancelled`, so the introduction is refused if it arrives
      later.
    - A consumed attempt stays committed.
  - **The candidate's queries are bound to its request.**
    - Core issues query challenges for a session only once it holds a request for it.
    - A query must name the digest of that request and verify with its signing key.
    - `cancel` cancels an attempt that waits for the owner.
  - **First-bootstrap code treats the new answers as unusable.**
    - The enrollment link refuses a `pending` answer to a first-bootstrap request as invalid.
    - The device's client waits on a status naming `waiting_for_owner_approval` or `rejected`.
    - Owner administration reads them as `invalidated` for an invitation, which never holds them.
  - **Tagged transport documents check their fields in sorted order.**
    - Before this step, a document that both lacked its kind's field and carried another kind's field was refused
      with `missing_field` or `unknown_field`, depending on the process's randomized `Set` order.
    - The enrollment test that found this now expects `missing_field` every time.
- **Rejected.**
  - Core fetching the transcript from the presenter. Core takes part in no pairing, and the presenter may be offline
    when the candidate submits.
  - Keeping only the transcript's digest. An approval must check the evidence again, not a summary of it.
  - Counting a request that is not authentic against the attempt it names. Anyone could then invalidate another
    device's introduction by sending bytes that name its presenter and session.
  - Refusing an introduction whose delegation Core cannot confirm. The plan has it wait for the owner.
  - Deleting closed attempts after a retention time. A withdrawal could be forgotten before its introduction arrives.
  - A candidate's cancellation before Core holds its request. Core would hold no key to verify the query, so anyone
    who knew the session could cancel it.
- **Recorded limitations.**
  - Until Core holds its request, the candidate cannot cancel; the presenter's withdrawal covers that time. A
    consumption that wins the race against a withdrawal or a cancellation reads `committed`, and the owner reviews or
    revokes the device. The plan allows this outcome.
  - A waiting introduction outlives a change of epoch until its deadline or a decision. An approval refuses it as
    `epoch_mismatch` and invalidates it.
  - The `/v2/enrollment` route already carries a `pending` answer, with HTTP 200. M3d5b decides its status.
  - Core parses no X.509, as for first bootstrap (P-08).
- **Obligations on later milestones.**
  - **M3d5b.**
    - The owner's routes and `lisa core` commands to list, approve and reject introductions and to delegate.
    - The presenter's withdrawal route.
    - The status of a `pending` answer.
    - `docs/API.md` and `docs/OPERATIONS.md`.
  - **M3d5c.** The candidate's and the presenter's clients, end to end over TLS.
  - **M3e.** Restoring a backup invalidates every open and waiting introduction attempt.
  - **M3h.** Harness cases, matrix rows and register entries for introductions.
  - **P-08.** An owner CA (`ca` mode) and full certificate checks.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, with synthetic keys, certificates
  and data, against real Core databases. No Apple platform, physical device, TLS connection or external network took
  part: the ledger receives the candidate's certificate as its key, digest and end of validity.
  - The ledger and its consumers built without warnings (log 912). Lint found one long line in the new file (log
    913), then was clean (logs 914, 922). The debug build with tests then had no warnings (log 923).
  - The introduction tests: a scratch package, copied anew for each change. Pairings are built from the production
    pairing types: a transcript, both parties' confirmations over it and the presenter's signed introduction.
    - `introduction-tests-01/` (log 915) did not compile: three calls awaited inside synchronous closures, a test
      error.
    - `introduction-tests-02/` (logs 916–917): 47 of 48. A query naming another key expected `invalid_signature`,
      where `SignedMessage.verify` refuses it first as `unknown_key`, as the first-bootstrap tests expect; a test
      error.
    - `introduction-tests-03/` (logs 918–919): 48 of 48 in 7 suites. It adds a forged signature in the candidate's
      name.
    - `introduction-tests-04/` (logs 994–995): 51 of 51 in 7 suites, after the sorted field check. It adds what the
      mutations found untested (below).
  - `enrollment-tests-06/` (logs 920–921): 29 of 29 in 6 suites. It changes three tests of `-05` for the new
    contract:
    - an introduction whose presenter is not a member is now refused as `not_a_member`, and only a security event is
      recorded, where `-05` expected `unsupported_feature`;
    - the answer decodes `pending`;
    - the status dates `waiting_for_owner_approval`.
  - A defect found while `enrollment-tests-06/` was written, and fixed before its build: `TransportStatements.exactly`
    walked a `Set`, so a document that both lacked its kind's field and carried another kind's field received
    `missing_field` or `unknown_field` at random. It now checks the fields in sorted order, and the test expects
    `missing_field`.
  - Mutations. Each ran against a whole scratch suite, and every file was restored byte for byte
    (`notes/m3d5a-pre-mutations-23.sha256`).
    - `mutations-23/` (logs 925–993, driver log 924): 69 mutations, 68 against `introduction-tests-03/` and one
      against `enrollment-tests-06/`. 61 failed a test.
    - They cover:
      - recovery and its order;
      - authenticity, the confirmation's bound and its boundary;
      - every binding;
      - the failure limit and the deadline;
      - admission, delegation and its claim;
      - the identities at the pending stage;
      - the pending answer's version and deadline;
      - the quota and its window;
      - a consumed row's request;
      - conflicts;
      - every recheck at approval;
      - the decision's state, version and digest;
      - rejection;
      - the policy version, revoked members and unchanged delegations;
      - withdrawal by members and its quota;
      - the queries' digest, key, deadline and challenges;
      - expiry, its boundary and the listing;
      - the purge and its boundary;
      - revocation;
      - first bootstrap's capacity;
      - two schema checks;
      - the sorted field check.
    - Eight survived. Seven lacked a test:
      - i11, the request's issuer bound to the transcript's Core key while Core's history holds both;
      - i15, a transcript in `ca` mode with a request in `pin` mode;
      - i24, a second failure extending the deadline;
      - i34, the quota's window, whose last check in `-03` passed on an expired introduction;
      - i37, an approval without authenticity;
      - i56, the owner's listing of a waiting attempt past its deadline;
      - e03, a query for a session without a request.

      `introduction-tests-04/` adds a test for each. The eighth, i51, removes the state filter of
      `closeIntroduction`; every caller checks the state in the same transaction first, so it cannot change an
      outcome.
    - `mutations-24/` (logs 997–1003, driver log 996): the seven against `introduction-tests-04/`. All failed a test.
  - Regression before the M3d5a commits (`regression-m3d5a/run.sh`, logs 1004–1034, driver log 1035), on the sources
    whose digests `notes/m3d5a-committed-sources.sha256` records, the same the mutations ran on:
    - lint, clean;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS with the expected case-list digest (`harness-16/`);
    - rebuilt on the final source, each without warnings, and passing: `introduction-tests-04/` (51 tests),
      `enrollment-tests-06/` (29), `enrollment-client-tests-07/` (40), `enrollment-routes-tests-02/` (14),
      `ledger-tests-04/` (41), `router-tests-03/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33),
      `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-07/` (35);
    - `core-invitations-tests-06/` failed one test (log 1016). Its schema 9 backfill test revoked a member in a
      database it had left at schema 8, and a revocation now also invalidates the member's introductions, which only
      schema 10 records. The test also expected schema 9 to be the newest. Production opens the ledger only after
      every migration. `core-invitations-tests-07/` revokes after the migration and expects schema 10. It passes its
      20 tests (logs 1036–1037);
    - `Package.resolved` had the same digest before and after.
- **Requirements:** TRUST-01, TRUST-05, ADD1-05, ADD1-06 (each in part: introductions and the owner's pending
  decisions in Core's ledger, without their routes, the owner's commands, the clients, local approval or the Apple
  adapters). Scenario F-02 in part, at the ledger.

## R2-DEC-24 — M3d5b: introduction routes, the owner's decisions and delegation

- **Origin.**
  - R2-DEC-23 left four things to this step: the owner's routes and `lisa core` commands to list, approve and reject
    introductions and to delegate; the presenter's withdrawal route; the HTTP status of a `pending` answer; and
    `docs/API.md` and `docs/OPERATIONS.md`.
  - Plan §4.4 asks that the owner's approval be separate and bound to the exact pending request, and that the
    presenter can withdraw its introduction before consumption. §5.1 lists the routes' documents. §10 F-02 tests
    pending decisions.
  - While the owner's listing was written, a gap was found: Core recorded an introduced device's name as the
    candidate chose it. An invitation's name must keep to one line (R2-DEC-21), so that a listing never shows a name
    that breaks it. An introduced name had no such rule, so a name with a line break or a terminal control sequence
    could reach `lisa core introductions`, `lisa core devices` and the roster.
  - These choices were made on 25 December 2026. None changes the architecture or adds a dependency.
    - The contract gains one document, `introduction_withdrawal`.
    - The owner's API gains four routes and one status field.
    - The ledger gains the name rule and a read of one attempt.
  - `docs/SYNC-PROTOCOL.md` ("Introduction routes and administration (M3d5b)"), `docs/API.md` and
    `docs/OPERATIONS.md` state them as rules.
- **Decided.**
  - **A pending answer is 202.**
    - `POST /v2/enrollment` answers a result with 200 and a pending answer with 202. A client tells the outcomes apart
      before reading the body, and nothing that looks only at the status takes a pending answer for an enrollment.
    - The identical request answers 202 with the same bytes until the owner decides.
    - The first-bootstrap client accepts only 200, so it still refuses a pending answer as unusable (R2-DEC-23). A
      first-bootstrap request never waits.
  - **The presenter's withdrawal is a member route,** `POST /v2/introductions/withdraw`.
    - It authenticates the presenter with both proofs (R2-DEC-14) before it reads the body. The document carries no
      signature of its own, since a withdrawal only removes access.
    - Core names the attempt by the authenticated presenter and the session, so no member withdraws another's
      introduction.
    - It reads one canonical `introduction_withdrawal` of at most 1 KiB, with no query parameters.
    - It answers the attempt's `enrollment_status`, as the candidate's status query reads it: `cancelled`, or
      `committed` with the end of the result's retention when the device already enrolled.
  - **A candidate's name keeps to one line.**
    - Core refuses an introduction whose candidate name holds a control character or a line or paragraph separator
      (Unicode categories Cc, Zl and Zp), as part of its authenticity: `invalid_value` at
      `introduction.candidate_name`. Nothing is created or counted, and Core records `introduction_refused`.
    - The approval's recheck applies the rule too.
    - With invitations' rule (R2-DEC-21), no listing of the owner's ever shows a name that breaks a line, not even a
      failed attempt's.
  - **The owner's routes.**
    - `GET /admin/core/introductions` lists every attempt with its state as of the request and its presenter's name in
      the roster. While an attempt waits, it adds what the owner reviews: the pending version, the comparison code, the
      installation ID and signing key ID the device would enroll with, the confirmation time and the delegation policy
      the introduction names. It carries no request, credential verifier or signature.
    - `POST /admin/core/introductions/{presenter}/{session}/approve` and `…/reject` take
      `{pendingVersion, requestDigest}`, at most 1,024 bytes.
    - `POST /admin/core/devices/{installation}/delegation` takes `{introduce}`, at most 1,024 bytes.
    - `GET /admin/core/status` adds `waitingIntroductions`.
  - **A decision binds the reviewed request.**
    - The listing prints each waiting request's digest and the exact commands that decide it. The owner names the
      digest (`--request=`).
    - The command line lists the introductions first, checks that the attempt waits with that digest, and sends the
      listed pending version with it. Core checks both again in the decision's transaction (R2-DEC-23).
    - The owner therefore never decides on a request other than the one reviewed.
  - **A refusal says what became of the attempt.**
    - A decision Core does not carry out is `409`, with the reason and the attempt's state afterwards: still waiting
      (a stale version or digest, a full roster), now invalidated (a recheck failed), or no longer waiting.
    - Closed admission keeps the message invitations already use. An attempt Core does not hold is `404`.
    - The owner can act on the answer without listing again.
  - **Delegation reports what holds.**
    - The answer says whether the installation holds `introduce` after the request, as the roster reads, whether this
      request changed it, and the roster version.
    - A grant to a revoked installation is `409`, also when a revocation races the grant. Withdrawing from one changes
      nothing, since a revocation drops every capability.
  - **Logs name no one.** The owner's decisions and delegation changes are logged as fixed notices, with no
    installation, session, name or digest, as invitations are (R2-DEC-21).
  - **The waiting count.**
    - The status counts the attempts that wait as of the request. `lisa core status` names the count when it is above
      zero, so the owner learns of a waiting device without listing.
    - While no host runs, the count and the listing come from the read-only inspection, which writes nothing.
  - **IDs that begin with `-`.** As for `revoke` (R2-DEC-18), the decision and delegation commands read every input
    that is not an option as written, and take `--help` only.
  - **One test's expectation changed.** `core-admin-tests-07/` compared whole status documents that lacked
    `waitingIntroductions`. `core-admin-tests-08/` expects the new field, 0.
- **Rejected.**
  - 200 for both answers, with the kind only in the body. A client that checks only the status could take a pending
    answer for an enrollment.
  - A signed withdrawal document. The member route already authenticates the presenter with both proofs, and a
    withdrawal only removes access.
  - Escaping breaking characters where names are shown, instead of refusing them. Every consumer of the roster would
    have to escape them. Refusing keeps names clean at the source, as for invitations.
  - Deciding by presenter and session alone, or letting the command line take the digest from a fresh listing. The
    owner would then approve whatever request Core holds when the command runs, not the one reviewed.
  - Logging the decided installation or name. R2-DEC-21 keeps owner-visible names and IDs out of logs.
- **Recorded limitations.**
  - The routes ran in process, and the command line ran the `lisa` executable over the owner listener on loopback.
    No candidate or presenter client uses the device routes over TLS yet (M3d5c).
  - Closed admission refuses a decision with the message invitations use. That message does not add that the
    attempt still waits, although it does.
  - The delegation route's check of a revoked installation and its handling of a racing revocation each cover the
    other. Removing either alone changes no outcome a test can observe, except in that race.
- **Obligations on later milestones.**
  - **M3d5c.** The candidate's and the presenter's clients; 202, the identical retry and the withdrawal end to end
    over TLS.
  - **M3e.** Restoring a backup invalidates every open and waiting introduction attempt (R2-DEC-23).
  - **M3f.** Device names that the legacy converter carries into the roster keep to one line.
  - **M3h.** Harness cases, matrix rows and register entries for introductions.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, with synthetic keys, certificates
  and data, against real Core databases. No Apple platform, physical device or external network took part. The
  device routes ran in process; the command line ran the `lisa` executable, offline and against `lisa serve` as a
  separate process over the owner listener on loopback.
  - The sources built without warnings (log 1038). Lint found eight long lines (log 1039), then was clean (log 1040).
    The build was then clean (log 1041).
  - `introduction-tests-05/` (logs 1042–1043): 54 of 54 in 8 suites. It adds the name rule at admission and at
    approval and the owner's read of one attempt, and checks the withdrawal's exact answers.
  - `core-admin-tests-08/` (logs 1044–1045): 35 of 35 in 5 suites, with the status's new field.
  - `introduction-routes-tests-01/`. Its first build (log 1046) compiled, then failed to link when the repository's
    volume ran out of space. The `.build` output of superseded copies was removed (log 1047), as at logs 691 and 693.
    It then built (log 1048), and its run (log 1049) passed 15 of 16. In the test against `lisa serve`, the helper put
    `--config` and `--json` after `--`, which ends option parsing: a test error.
  - `introduction-routes-tests-02/` (logs 1050–1051) puts every option before `--`: 16 of 16 in 3 suites. Copy 01's
    `.build` output was then removed (log 1052).
  - Mutations. Each ran against a whole scratch suite, and every file was restored byte for byte; the digests after
    the last restoration are those of `notes/m3d5b-committed-sources.sha256`. A mutation of the host's inspection or
    of the command line, which only the `lisa` executable reaches, built that executable first, and each run ended by
    building it again from the restored sources.
    - `mutations-25/` (logs 1053–1088, final build log 1089): 36 mutations, 35 against
      `introduction-routes-tests-02/` and one against `introduction-tests-05/`. 34 failed a test that checks the path
      they changed.
    - They cover:
      - the 202 of a pending answer;
      - the withdrawal route's body bound and its parameters;
      - the one-line name rule and each class of character it refuses;
      - the withdrawal's answer and its quota;
      - the owner's decision: its direction, its refusal texts, an unknown target, the path's shape, the body bound
        and the log;
      - delegation: the changed flag, the log, the body bound and a grant to a revoked installation;
      - the waiting count, the status, the review and the presenter's name;
      - the offline status and listing;
      - the command line's checks of its inputs and of the reviewed digest, the pending version it sends, and its
        texts.
    - Two survived, each for lack of a test:
      - p08, the approval and the rejection logging each other's notice: the tests read the log only after both;
      - h02, the offline listing read at time zero: no test read an introduction offline after its deadline.

      `introduction-routes-tests-03/` (logs 1090–1091) adds a check of the log after the approval alone, and a test
      whose introductions were made eleven minutes before the real time, so that offline they read as expired, with
      no review or commands, and the status counts none waiting: 17 of 17 in 3 suites.
    - `mutations-26/` (logs 1092–1093, final build log 1094): p08 and h02 against `introduction-routes-tests-03/`.
      Each failed the check added for it.
  - Regression before the M3d5b commits (`regression-m3d5b/run.sh`, logs 1095–1127, driver log 1128), on the sources
    whose digests `notes/m3d5b-committed-sources.sha256` records, the same the mutations ran on:
    - lint, clean;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS with the expected case-list digest (`harness-17/`);
    - rebuilt on the final source, each without warnings, and passing: `introduction-routes-tests-03/` (17 tests),
      `introduction-tests-05/` (54), `enrollment-tests-06/` (29), `enrollment-client-tests-07/` (40),
      `core-invitations-tests-07/` (20), `enrollment-routes-tests-02/` (14), `ledger-tests-04/` (41),
      `router-tests-03/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6),
      `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-08/` (35);
    - `Package.resolved` had the same digest before and after.
- **Requirements:** TRUST-01, TRUST-05, ADD1-05, ADD1-06 (each in part: the device routes, the owner's decisions and
  delegation, and the presenter's withdrawal, without the clients, local approval or the Apple adapters). Scenario
  F-02 in part, at Core's routes and the owner's commands.

## R2-DEC-25 — M3d5c: the candidate's and the presenter's clients for introductions

- **Origin.**
  - Plan §4.3 and §4.4 describe the devices' sides of an introduction:
    - both devices approve the exact pairing transcript;
    - the enrolled presenter signs a short-lived introduction of exactly that candidate;
    - the candidate submits the introduction with the transcript and both confirmations;
    - Core admits the candidate at once under the presenter's delegation, or holds the request for the owner's
      separate approval;
    - the presenter may withdraw the introduction before Core consumes it.
  - R2-DEC-23 and R2-DEC-24 built Core's side. R2-DEC-24 left this step the candidate's and the presenter's clients,
    with the 202 answer, the identical retry and the withdrawal end to end over TLS. R2-DEC-22 asked that
    introductions keep the enrollment client's records and states where they apply.
  - These choices were made on 25 December 2026. None changes the architecture, the contract or a dependency.
    `LisaCoreLink` gains `IntroductionPresenter`, `ConfirmedIntroduction`, an `enroll` for introductions,
    `HTTPCoreLink.withdrawIntroduction(_:)`, one wait (`ownerApproval`), one closure (`rejected`) and the attempt's
    `kind`.
  - `docs/SYNC-PROTOCOL.md` ("Introduction clients (M3d5c)") states them as rules.
- **Decided.**
  - **One client for both kinds.** `DeviceEnrollment.enroll(_:identity:)` takes a `ConfirmedIntroduction` and keeps the
    M3d4 attempt: the same phases, records, retries, recovery window, status and cancellation. The attempt records its
    kind. Its ID is the pairing session and its expiry the introduction's, and the stored request must prove both.
  - **The presenter checks against its own verified trust before it signs.**
    - Its trust must be fresh, for its dataset and the transcript's epoch, and hold it as an active member whose
      current signing key, export key and a live TLS leaf are the presenter's keys in the transcript.
    - The transcript must name Core exactly as that trust does: Core's current signing key, origin and pins, in `pin`
      mode. The candidate holds no trust before it enrolls, so this check is what lets it rely on the transcript's
      Core.
    - The pairing session must be live, the lifetime at most ten minutes, the candidate's confirmation the other
      role's with its proof of the export key against the presenter's challenge key, and the name one line.
  - **Delegation is claimed only when it holds.** The introduction names the trust's policy version only when the
    trust lists the presenter with `introduce`. Core admits at once only while that version is current
    (R2-DEC-23), so a delegation withdrawn in between sends the request to the owner.
  - **The candidate's parts are checked together.** `ConfirmedIntroduction` refuses confirmations that are not one per
    role or do not verify against the transcript, and an introduction that names another session, dataset, epoch,
    transcript or candidate, or does not verify with the presenter's key in the transcript.
  - **The request.** No challenge comes first: the introduction is the proof. The issuer is the transcript's Core key,
    and the pin is the transcript's first pin, which the host lists first as the key it serves now. The candidate
    checks before any byte that it is the transcript's candidate, that the introduction is unexpired by its clock and
    that the name is one line. First trust is fetched since the transcript's Core key and established from it, as from
    the owner text's.
  - **The pending answer is verified, not stored.**
    - It must answer exactly the stored request, for the attempt's dataset and the introduction's epoch, with a
      deadline no later than the introduction's expiry. When the saved issuer signed it, its signature must verify;
      after a rotation of Core's key the pinned connection authenticates it, as for query challenges (R2-DEC-22).
    - The attempt waits for the owner with that deadline. The answer grants nothing, and the identical request recovers
      Core's state and then the owner's decision.
    - The enrollment link takes a result only with 200 and a pending answer only with 202 (R2-DEC-24). A first-bootstrap
      attempt never takes a pending answer.
  - **Refusals.** As for an invitation, a status query decides after `forbidden` or `expired`, and `rejected` closes
    the attempt as `rejected`. A status that says the request waits, after Core refused it, is an answer that
    disagrees: the attempt waits with the outcome unknown and asks again.
  - **When Core holds no request.** Core answers no status for an introduction whose request it does not hold, so the
    candidate cannot learn why it refused.
    - An `expired` refusal (the introduction or the certificate) closes the attempt: the same bytes can never succeed.
    - A `forbidden` refusal may be a full roster under delegation, which the owner can fix, or a withdrawal or an
      invalidation before the request arrived. The attempt waits until Core can no longer admit the introduction, its
      expiry plus the five minutes by which Core's clock may lag, and then closes as `expired`.
  - **Cancellation.** Core cancels a request that waits for the owner. While Core holds none, a request sent earlier
    may still arrive, so the cancellation stays pending until the same point, and the attempt then closes as
    `cancelled`.
  - **The presenter's withdrawal** goes through its member link, `HTTPCoreLink.withdrawIntroduction(_:)`, and returns
    Core's `enrollment_status` of its attempt.
- **Rejected.**
  - Storing the pending answer. It grants nothing, and the identical request recovers it; a stored copy would be one
    more record to keep consistent with the attempt.
  - Pinning every pin the transcript names. The request and the attempt carry one pin, as for an invitation, and Core
    checks that pin against its own descriptor.
  - Closing the attempt at once on `forbidden` while Core holds no request. A full roster under delegation is the
    owner's to fix, and the same request succeeds afterwards.
  - Waiting on `forbidden` until the recovery deadline. After the expiry plus the skew, Core can admit no request it
    does not hold, so waiting longer only delays the answer.
  - Letting the candidate check the presenter's membership or delegation. It holds no trust before it enrolls, and
    Core decides both.
  - Signing the introduction without the presenter's own checks. A presenter with a stale trust, or a transcript
    naming another Core, would hand the candidate an introduction Core must refuse, or one that points it at another
    server.
- **Recorded limitations.**
  - A withdrawal before the request arrives, or any other refusal without a held request, shows on the candidate as
    refused while open until the introduction's expiry plus five minutes, and then as expired.
  - The candidate pins only the transcript's first pin. A Core that changes its TLS key between the pairing and the
    request is unreachable for the attempt, which the presenter's next pairing replaces.
  - An owner CA (`ca` mode) waits for P-08, on both sides.
  - The pairing channel between the devices (the code display, the camera, the local connection) is the platform's
    and arrives with M5. The tests build transcripts and confirmations with the production pairing types directly.
  - The device's clock decides the expiry before sending and the waits; Core's own checks decide admission.
- **Obligations on later milestones.**
  - **M3e.** Restoring a backup invalidates every open and waiting introduction (R2-DEC-23); the candidate then reads
    `invalidated` from its status query.
  - **M5.** The Apple adapters, the pairing channel and a user interface that shows the wait for the owner with its
    deadline, and **Paired** only on `paired`.
  - **M3h.** Harness cases, matrix rows and register entries for the clients.
  - **P-08.** An owner CA and full certificate checks.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, with synthetic keys, certificates
  and data, against real Core databases. No Apple platform, physical device, pairing channel between devices or
  external network took part. The clients ran in three settings:
  - in process, against Core's production device and owner APIs, through transports that inject faults and record
    every request;
  - over real loopback TLS against Lisa's host in Core mode, with curl (OpenSSL) presenting OpenSSL-made device
    certificates and pinning the keys the transcript names;
  - against `lisa serve` as its own process, with the owner's `lisa core` commands.

  The results:
  - The sources built without warnings (log 1129). Lint found four long lines (log 1130), then was clean (log 1131).
    The build was then clean (log 1132).
  - `introduction-client-tests-01/` (log 1133) did not compile: a helper was declared twice, and two test names were
    joined with `+`, which a test name cannot be. `introduction-client-tests-02/` (log 1134) did not compile: a
    throwing initializer lacked `try` inside `#expect`.
  - `introduction-client-tests-03/` (logs 1135–1136) built with one warning, a redundant `#require`, and passed 30 of
    31. The failure was a test error: the test forged an introduction signed by an impostor through `IntroductionBody`,
    which refuses a signer other than the transcript's presenter, so the forgery threw before the check it fed.
  - `introduction-client-tests-04/` (logs 1137–1138) forges that introduction through its canonical fields and drops
    the redundant `#require`. It adds a presenter whose TLS leaf expires, three identities that each differ from the
    candidate in one key, a request lost until the introduction expires, and a refusal while Core reports the request
    waiting: 34 of 34 in 7 suites, built without warnings.
  - Mutations. Each ran against a whole scratch suite, and every file was restored byte for byte; the digests after
    the last restoration are those of `notes/m3d5c-committed-sources.sha256`. None needed the `lisa` executable
    rebuilt, since only the test process runs this code.
    - `mutations-27/` (logs 1139–1209, driver log 1210): 71 mutations against `introduction-client-tests-04/`. 66
      failed a test that checks the path they changed.
    - They cover:
      - `ConfirmedIntroduction`'s roles, the verification of both confirmations, and the introduction's binding and
        signature;
      - each of the presenter's checks before it signs, the leaf's expiry and its boundary, and its delegation claim;
      - the candidate's checks before any byte, with the expiry's boundary, the CA mode and the pin it sends;
      - the pending answer: taken as a result or by a first-bootstrap attempt, its binding to the request, attempt,
        dataset and epoch, its deadline and that deadline's boundary, and its signature;
      - the refusals, with and without a held request, the expiry, the skew and their boundaries, and the
        cancellation's branches;
      - the link's pairing of 200 and 202 with their answers;
      - the record's binding to the introduction, its kind and its proof by the request, its encoding, and the
        rejected closure;
      - the withdrawal's route and session.
    - Five survived, each for lack of a test:
      - i10, a transcript that names another key as the presenter's, signed with the member's current key;
      - i21, the presenter's own confirmation taken as the candidate's;
      - r01, a record whose request names another attempt than the transcript's session;
      - i19 and i20, a lifetime of zero, or of one millisecond over ten minutes, let through the presenter's own
        check. `IntroductionBody` then refuses that lifetime with the same code at the same field, so only the order
        of the refusals changes, which `docs/SYNC-PROTOCOL.md` states.
    - `introduction-client-tests-05/` (logs 1211–1212) adds a test for each of the first three: 34 of 34 in 7 suites,
      built without warnings.
      - For i21 the presenter's confirmation comes with the candidate's challenge key, which its possession proof
        answers, so that only the role check refuses it.
      - For r01 the request is signed again for another attempt and recorded consistently with it, so that only the
        transcript's session refuses it.
    - `mutations-28/` (logs 1213–1215, driver log 1216): i10, i21 and r01, exactly as `mutations-27/` defines them,
      against `introduction-client-tests-05/`. Each failed the check added for it: the refusal had another code (i10),
      the presenter signed (i21), and the record was accepted (r01).
    - `introduction-client-tests-06/` (logs 1255–1256), built and run on the final source after the regression below,
      adds a check that a lifetime out of range is refused before a wrong challenge key: 34 of 34 in 7 suites, built
      without warnings.
    - `mutations-29/` (logs 1257–1258, driver log 1259): i19 and i20, exactly as `mutations-27/` defines them, against
      `introduction-client-tests-06/`. Each failed that check: the lifetime was no longer the refusal.
  - `enrollment-client-tests-08/` (logs 1217–1218), a copy of -07 whose record test names the new closure: 40 of 40 in
    8 suites.
  - Regression before the M3d5c commits (`regression-m3d5c/run.sh`, logs 1220–1254, driver log 1219), on the sources
    whose digests `notes/m3d5c-committed-sources.sha256` records, the same the mutations ran on:
    - lint, clean;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS with the expected case-list digest (`harness-18/`);
    - rebuilt on the final source, each without warnings, and passing: `introduction-client-tests-05/` (34 tests),
      `introduction-routes-tests-03/` (17), `introduction-tests-05/` (54), `enrollment-tests-06/` (29),
      `enrollment-client-tests-08/` (40), `core-invitations-tests-07/` (20), `enrollment-routes-tests-02/` (14),
      `ledger-tests-04/` (41), `router-tests-03/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33),
      `tls-tests-02/` (6), `link-tests-10/` (19), `host-core-tests-03/` (35) and `core-admin-tests-08/` (35);
    - `Package.resolved` had the same digest before and after.
- **Requirements:** TRUST-01, TRUST-05, ADD1-05, ADD1-06 (each in part: the candidate's and the presenter's clients
  for introductions, without local approval or the Apple adapters). Scenario F-02 in part, end to end over loopback
  TLS.

## R2-DEC-26 — M3e1: Core's signed backup and its verification

- **Origin.**
  - Plan §6 asks for a consistent cut of Core with a signed manifest. The manifest binds the schema, the dataset, the
    recovery head, the signer history, the positions, the canonical data and the decisions with their receipts.
    §5.1 lists the backup's validation among the `core` commands. R2-DEC-17 left R1's `lisa restore` refusing a Core
    dataset, with Core's own recovery to come under a new epoch.
  - `notes/m3e-design.md` divides §6 into six steps (M3e1–M3e6); this is the first. The survey behind it found that
    R1's `lisa backup` worked on a Core data directory but opened the whole host, which could start a writer and
    publish a roster, and wrote an R1 manifest that binds none of Core's history.
  - These choices were made on 25 December 2026. None changes the architecture or a dependency.
    - The contract gains one signed message, `core_backup_manifest` (format `lisa-core-backup-1`).
    - `LisaSQLite` gains `SQLiteSession.forEachRow`, `LisaCrypto` `Digests.Stream` and `LisaStore`
      `LisaStorage.copyDatabase(to:)`.
    - `LisaCoreLedger` gains `CoreBackup`, `LisaHost` `backupCore`, `verifyCoreBackup` and `HostError.refused`, and
      the command line `lisa core backup` and `lisa core verify-backup`.
  - `docs/SYNC-PROTOCOL.md` ("Core backups (M3e1)") states the rules, and `docs/OPERATIONS.md` ("Backups and
    restore") the commands.
- **Decided.**
  - **Offline, as one cut.** A Core backup holds the data directory's lock and reads the database through a
    connection that cannot write; while a host runs it is refused (exit 4). The lock is the plan's quiesced writer:
    no writer runs while the backup holds it, so the copy is a cut of a history that nothing extends meanwhile.
  - **Bound by content, not only by bytes.** The manifest states the file's size and SHA-256 digest. It also states
    what the copy itself holds: the identity row, positions, recovery-head confirmation, roster version and digest,
    signing-key history, the configuration rosters publish, a digest of every table, and the lineages of the
    decisions and the rosters.
    - Verification reads each of them again from the file and compares them field by field. A manifest signed by
      Core's own key that misstates the file is refused, and the refusal names the field.
    - The encoding of the digests is fixed by the format: typed, length-prefixed values, primary-key then rowid
      order, purpose labels. Changing it needs a new format, which this version refuses by name.
  - **Lineages for the later tail import.** The lineages hold only what a later change cannot touch: each decided
    operation's identity, decision and receipt, and each roster version's epoch, position and digest. A later backup
    of the same history, read through an earlier cut, therefore reproduces the earlier backup's values. M3e3
    compares them to check that a fenced tail extends a restore's source cut.
  - **Signed by Core's current key, vouched for by an anchor the owner holds.**
    - The manifest's signer must be the last key of the backup's own history, and the signature must verify with it.
    - The backup's own trust is then established from the anchor by the devices' `TrustEvaluator`, from the backup's
      own roster, continuity statements and recovery head. The anchor must be the signer, or an earlier key that the
      backup's continuity chains to it in at most 8 rotations. The established roster must be the one the manifest
      names.
    - A key that replaced the signer after the cut cannot vouch for the backup: nothing in the backup proves its
      authority.
  - **Staged, synced and moved into place.** Both files are written owner-only in a hidden staging directory inside
    the output directory, synced, and moved into place, the database first, so a manifest never stands beside an
    incomplete database. The staging directory is removed on every exit, as `OwnerOnlyFile` removes its temporary
    file. A file of the same name is never replaced.
  - **A self-contained copy.** The copy is set to rollback-journal mode and must pass SQLite's integrity check, so
    opening it for reading creates nothing beside it, and verification leaves its folder exactly as it was.
  - **Outside the data directory.** The output directory must lie outside the data directory, compared after
    resolving symbolic links.
    - In this toolchain Foundation resolves the links of a path only when the whole path exists (log 1269), and a
      backup directory usually does not exist yet. The deepest existing ancestor is therefore resolved with
      `realpath(3)`, and the remaining components are appended and normalized. A `..` after a link resolves
      physically, as the file system resolves it.
    - `core-backup-tests-01/` found the first version, which resolved links with Foundation alone, writing a backup
      into the data directory through a link (log 1268).
  - **R1's backup refuses Core mode before opening a host.** `lisa backup` names `lisa core backup` instead, and
    `LisaHost.backup(to:)` refuses Core mode as well (`HostError.refused`).
  - **Verification reads only the backup and the anchor.** It never follows a link to the database, reads nothing in
    a data directory, and with `--signer` needs no configuration.
- **Rejected.**
  - Reserving optional journal and fence fields in the manifest now, which `notes/m3e-design.md` item 7 proposed.
    The manifest is a closed format. A step that adds fields adds them with a new format, which an older reader
    refuses by name rather than misreads.
  - A backup through the running host. Its cut would need the host's writer quiesced through the owner listener,
    and M3e's restore path does not need it.
  - Accepting an anchor that is a later key than the backup's signer. The backup holds no statement of that key, and
    accepting it would let any later signer vouch for an older history.
  - R1's manifest and record counts, which bind none of Core's history.
- **Recorded limitations.**
  - A backup is as large as the database. It is neither compacted nor compressed.
  - A Core backup cannot be restored yet (M3e2).
  - The manifest binds the database file only. Configuration files and secrets, including Core's signing key, are
    not in the backup; the owner keeps them apart.
  - Verification establishes the backup's trust from the anchor, but cannot tell whether Core's history went further
    after the cut. That is the fence's and the journal's (M3e3, M3e4).
- **Obligations on later milestones.**
  - M3e2 restores only a backup that verifies from an anchor the owner gives, into held mode, and binds the
    restore's intent to the manifest.
  - M3e3 compares the lineages through the source cut when it imports a fenced tail.
  - M3e4 adds the journal's last verified cut, in a new manifest format where the manifest must carry it.
  - M3h adds the harness cases and the matrix rows for the backup and its verification.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, with synthetic keys and data,
  against real Core databases that the production ledger wrote: members admitted, operations decided, a member
  revoked, Core's signer rotated and a recovery head confirmed. The command line ran as its own process, the `lisa`
  executable of the repository's debug build. No Apple platform, physical device or external network took part.
  - The sources built without warnings (logs 1260–1261). Lint found eight long lines and one indentation (log 1262),
    then was clean (log 1264). The builds and lints after each change below were clean as well (logs 1263–1277).
  - `core-backup-tests-01/` (logs 1265, 1268): 23 tests in 5 suites, built without warnings. One failed: a backup
    into the data directory through a symbolic link was not refused, and its files were written there. A probe
    showed why (log 1269): Foundation resolves a path's links only when the whole path exists. The host now
    resolves the deepest existing ancestor with `realpath(3)`.
  - `core-backup-tests-02/` (logs 1274–1275) adds links to the data directory and to its parent, missing components
    after them, and `..` after a link: 25 tests in 6 suites passed, built without warnings.
  - `golden-01/golden.py` (log 1278) computes the table digests and the lineages in Python, apart from Lisa's code,
    from the documented encoding. Its database has tables with and without rowids, an `AUTOINCREMENT` table, a
    primary key whose columns are in another order than the table's, every value type, and a view and an index,
    which are not tables.
  - `core-backup-tests-03/` did not build. The first attempt stopped when the volume filled (log 1279), and the build
    output of superseded copies was removed (logs 1280–1281). The second attempt could not type-check one expression
    in reasonable time (log 1282).
  - `core-backup-tests-04/` (logs 1283–1284) writes that expression as a loop: 41 tests in 9 suites passed, built
    without warnings. Beyond copy 02 it holds:
    - forgeries signed by Core's own key: each misstated field, another signer, an index that fails the integrity
      check, a swapped roster, and a manifest that omits a confirmed recovery head;
    - `golden-01/`'s digests and lineages, and an encoder written in the test from the documentation, checked against
      every table of a real backup;
    - the refusal of names that are not plain identifiers and of more than 256 tables;
    - the lineages' inclusive bounds and the verification's messages.
  - Mutations. Each ran against a whole scratch suite. The mutations of the command line also rebuilt the `lisa`
    executable, which those tests run.
    - `mutations-30/` (logs 1286–1364, driver log 1365) holds 79 mutations against `core-backup-tests-04/`. They
      cover:
      - the manifest body's refusals and its canonical form;
      - writing and verifying a backup;
      - the table digests and the lineages;
      - the host's backup and verification, and the R1 backup's refusal in Core mode;
      - the helpers added to LisaSQLite, LisaCrypto and LisaStore;
      - the command line.
    - 71 failed a test that checks the path they changed.
    - Four survived:
      - c22, the late check of the signer against the copy. It is equivalent while the data directory's lock is held,
        as `write` requires, since the copy's current key is then the one the early check read. It stays, as a check
        against a caller that does not hold the lock.
      - c27, a backup's names that already exist, for lack of a test.
      - h05, the data directory's prefix without its separator, for lack of a test.
      - h06, no normalization of `..` after missing components, for lack of a test.
    - h09 did not build (log 1355): it named `KeyID`, which `HostCoreBackup.swift` does not see.
    - k03, k04 and k05 ran while the volume filled.
      - k03's tests failed, but some of those failures were the full volume's (log 1362), so k03 is not counted.
      - k04's build stopped on an assertion of the build system (log 1363).
      - k05's build could not write (log 1364), and restoring its file then failed, which left
        `Sources/LisaCLI/CoreBackupCommand.swift` empty.
      - Space was freed by removing build output only (logs 1366, 1368). The file was restored from the mutation's
        copy of the original, and its digest checked with those of the other mutated files (log 1367). The repository
        was then built again (log 1369).
    - `core-backup-tests-05/` (logs 1370–1371) adds a test for each of c27, h05 and h06: 45 tests in 10 suites passed,
      built without warnings. The tests cover:
      - a manifest, or a database, of the backup's name already in the output directory;
      - a directory beside the data directory whose name extends the data directory's;
      - a missing component followed by `..`.
    - `mutations-31/` (logs 1373–1380, driver log 1381; logs 1382–1383, driver log 1384) ran against
      `core-backup-tests-05/`:
      - c27, and its two halves c63 (the database's name) and c64 (the manifest's name);
      - h05 and h06;
      - h09, with a random key's fingerprint;
      - k04, and k03 again.
    - Each failed the test that checks it.
    - k05 did not build: its replacement took the message's closing quote along with the guidance (log 1380). k06
      removes only the guidance, and failed the test that checks the message (log 1383).
    - Every file was restored byte for byte. The digests after the last restoration are those of
      `notes/m3e1-committed-sources.sha256`.
  - Regression before the M3e1 commits (`regression-m3e1/run.sh`, logs 1387–1423, driver log 1386), on the sources
    whose digests `notes/m3e1-committed-sources.sha256` records, the same the mutations ran on:
    - lint, clean;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS with the expected case-list digest (`harness-19/`);
    - rebuilt on the final source, each without warnings, and passing: `core-backup-tests-05/` (45 tests),
      `introduction-client-tests-06/` (34), `introduction-routes-tests-03/` (17), `introduction-tests-05/` (54),
      `enrollment-tests-06/` (29), `enrollment-client-tests-08/` (40), `core-invitations-tests-07/` (20),
      `enrollment-routes-tests-02/` (14), `ledger-tests-04/` (41), `router-tests-03/` (18), `authority-tests-08/`
      (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/`
      (35);
    - `host-core-tests-03/` failed one test of 35 (log 1421), as M3e1 intends. The test made a backup that holds a
      Core dataset with `LisaHost.backup(to:)`, which M3e1 refuses in Core mode. `host-core-tests-04/` (logs
      1424–1425) checks that refusal, and makes that backup with the store's own backup of the Core database, as a
      build before M3e1 wrote it. What it checks of the restore is unchanged: 35 of 35 in 5 suites, built without
      warnings;
    - `Package.resolved` had the same digest before and after.
- **Requirements:** CORE-06 in part: Core's coherent, signed backup and its verification; the restore, the new epoch
  and coverage before admission follow in M3e2–M3e6. CORE-04 in part: a Core backup holds the data directory's lock,
  so no writer runs while it copies, and R1's backup refuses Core mode.

## R2-DEC-27 — M3e2a: restores held for review in the ledger and Core's APIs

- **Origin.**
  - Plan §6 sets these rules for a restore:
    - any possible rewind creates a fresh random epoch;
    - a restore invalidates old bearers, open bootstrap grants and unconsumed introductions, including pending
      approvals;
    - v1 mutation access stays closed through review, and the restored Core starts in evidence-only mode, with
      ordinary writes closed;
    - coverage is persisted by restore ID, source cut and affected scope before admission. Identity and revocation,
      content and deletion, and submission and assignment history are tracked independently, each with its last
      verified position and release basis. The holds are reloaded before listeners or jobs open, on every restart;
    - "Never publish a backup roster or old enrollment result as current authority."
  - `notes/m3e-design.md` divides §6 into six steps, and the restore into held mode is the second.
    `notes/m3e2-design.md` maps each clause of §6's restore bullet to that step and divides it in two:
    - M3e2a, the held state in the ledger and Core's APIs (this decision);
    - M3e2b, the offline `lisa core restore` and the host's held mode.
  - These choices were made on 25 December 2026. None changes the architecture or a dependency.
    - Schema 11 adds `ledger_restores`, `ledger_coverage` and `retired_ms` on member credentials.
    - `LisaCoreLedger` gains `RestoreID`, `CoreRestoreSource`, `CoreCoverageScope`, `CoreCoverage`,
      `CoreRecoveryHold`, `CoreLedger.holdRestored`, `recoveryHold()`, `isHeld()`, `CoreLedgerError.recoveryHeld`,
      `LedgerStatus.recovery` and `CoreBackupManifestBody.digest`.
    - `LisaAPIContract` gains `CoreRecoveryDTO` and `CoreStatusDTO.recovery`.
    - `LisaCoreAPI` refuses device requests while Core is held and maps the hold for the owner, and `lisa core
      status` shows it.
  - `docs/SYNC-PROTOCOL.md` ("Restores held for review (M3e2a)") states the rules, and `docs/OPERATIONS.md`
    (`lisa core status`) what the owner sees.
- **Decided.**
  - **Held is a state of the database, derived from its coverage.** Core is held while any scope of any restore is
    unreleased, and nothing else records it.
    - The hold travels with the database. Every connection, process and copy of the file reads it, so a restart, a
      second process or a later backup cannot lose it. This meets the rule to reload holds before listeners or jobs
      open.
    - No separate flag exists to disagree with the coverage.
  - **Three scopes per restore**, `identity`, `content` and `submission`: the three histories plan §6 tracks
    independently.
    - Each scope starts verified through the cut's head.
    - A release records when it happened and on what basis, both or neither, which a CHECK constraint enforces.
    - Terminal evidence, gaps and affected dependants are left to M3e3, which records what its review establishes.
  - **A fresh epoch reserved at the hold.** The restore names its recovery epoch from the start.
    - The epoch must be unknown to the ledger: neither an epoch of its history nor one another restore reserved
      (`UNIQUE`).
    - Nothing is published in it until M3e3 confirms it.
    - Reserving it with the restore binds the epoch to the restore's identity. M3e2b's intent can therefore name it,
      and an interrupted restore resumes under the same epoch.
  - **The hold requires the backup's exact cut.**
    - The database must hold the verified manifest's dataset, epoch, confirmed head, position, roster version and
      current roster, with the manifest's signer as Core's current key. A refusal names the first part that differs.
    - The hold thus applies only to the database that verification established, not to another file put in its
      place.
    - The restore records the manifest's digest, its signer and the anchor that vouched for it, so the review knows
      exactly which backup it reviews.
  - **Idempotent by restore.** Holding the same restore again, with the same source and reserved epoch, returns the
    hold unchanged. Another source or epoch under that identifier is refused. An interrupted restore can repeat its
    last step, but cannot switch backups or epochs.
  - **What a restore closes, in the hold's transaction.**
    - Admission closes and coverage is marked incomplete, so every admission path refuses as it already does when
      admission is closed.
    - Every member credential is retired for good, and its row is kept with the time. A credential at the cut may have
      been revoked or replaced in the lost tail, which the backup cannot show. The kept rows are evidence of what the
      backup carried.
    - Open invitations, and introductions that are open or wait for the owner, close as `invalidated`. Their token
      hashes, bootstrap challenges, requests and pending answers are dropped, as a cancellation drops them.
    - Every stored enrollment and introduction result is dropped. Otherwise a retry would be answered with the
      backup's roster and a credential the restore retired: an old enrollment result presented as current authority.
    - A security event `backup_restored` names the manifest's digest.
  - **Gates in the transactions that publish or take a position.**
    - `nextPosition`, `publishRoster`, `storeHead` and compaction each refuse with `recoveryHeld`, checked in their own
      transaction. Authentication also refuses while Core is held, before it looks anything up.
    - Every path that signs a roster or a recovery head, or takes a position, passes one of these gates. That holds
      whichever caller reaches it: the API, the host's cycle, an in-process command or code added later.
    - Checking within the transaction leaves no window between the check and the write.
    - The gate in `storeHead` is never the first to refuse today, because both of its callers publish a roster first
      in the same transaction (mutation t02). It stays so that a later caller cannot store a head while held.
    - Compaction is held because the review may need the incremental history it would expire.
  - **The device API refuses every route first.** While Core is held, every `/v2` route answers
    `temporarily_unavailable`, with "Core is held for review after a restore" and `Retry-After: 5`, before any of the
    request is read.
    - A device keeps its pending work and retries.
    - A bootstrap attempt learns nothing about its token.
    - The refusals are logged at debug level, since each one is expected.
  - **The owner reads; changes that would publish are refused.**
    - The administration still answers its reads.
    - It refuses a revocation or a delegation with 409 `conflict`, with a message that names the hold and
      `lisa core status`.
    - The status carries the newest restore that still holds Core, with its held scopes. The field is absent
      otherwise, so a status without a hold is unchanged.
  - **A retired credential stays refused after the release**, with its own message, so a device learns that a restore
    ended its credential, not a revocation.
- **Rejected.**
  - A held flag beside `admission_open`. It could disagree with the coverage; the held state is computed from the
    coverage rows alone.
  - Deleting what the backup carried: credentials, invitations, introductions and results. The rows stay as evidence
    for the review, as R1's restore never deletes. Only secrets and answers that would serve as authority are cleared.
  - Gating only the device API. The host's cycle and in-process commands would still publish or take positions.
  - A new protocol error for the hold. It would change the `/v2` contract, while devices already treat
    `temporarily_unavailable` as a reason to keep their work and retry. Devices learn of the recovery through M3e5's
    routes.
  - Releasing in this step. A release needs the review that M3e3 adds; until then the tests release in SQL.
  - Verifying the backup again inside the hold. Verification is `CoreBackup.verify`'s (M3e1): M3e2b runs it on the file
    it installs and copies the file with its digest checked. The hold checks that the installed database holds the
    verified cut.
- **Recorded limitations.**
  - Nothing in production holds a ledger yet: `lisa core restore` arrives in M3e2b. The tests hold copies of real
    backups through `holdRestored` directly.
  - No production path releases a scope (M3e3); the tests write releases in SQL.
  - While Core is held, a device sees only `temporarily_unavailable`. It cannot learn of the recovery or prove anything
    until M3e5's recovery routes, which will be the gate's exceptions.
  - A retired credential can never authenticate again: each device needs a new one after the review (M3e3, M3e5).
  - The coverage records only the last verified position and the release basis. Terminal evidence, gaps and affected
    dependants come with M3e3.
  - A host opens a held ledger whose descriptor is unchanged, but its cycle would then report the gates' refusals as
    problems. The host's held mode is M3e2b's.
- **Obligations on later milestones.**
  - M3e2b:
    - install a verified backup offline, under the data directory's lock, with a persisted intent, and then hold it;
    - open a held ledger in the host without publishing and without ordinary cycle work. `updateDescriptor`
      publishes a changed descriptor, which the hold refuses;
    - keep v1 closed while Core is held.
  - M3e3:
    - release a scope only with a recorded basis, for every restore that holds one, since a backup taken while Core
      was held carries holds;
    - confirm the reserved epoch, which the position gate refuses while Core is held, so the release and the
      confirmation must be ordered within one transaction;
    - reopen admission only after the release;
    - extend each scope's last verified position as tails are verified.
  - M3e5: the recovery routes are the device API's exceptions while Core is held.
  - M3h: harness cases and matrix rows for the hold.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux, with synthetic keys and data. The
  tests held copies of real backups: the production ledger wrote each Core database, and M3e1's `CoreBackup` signed
  and verified each backup. The command line ran as its own process, the `lisa` executable of the repository's debug
  build. No Apple platform, physical device or external network took part.
  - The sources built without warnings (log 1429). Lint found three long lines in `LedgerRestore.swift` (log 1430),
    then was clean (log 1431), and so was the build after it (log 1432).
  - `held-tests-01/` (logs 1433–1434): 17 tests in 4 suites, built without warnings. One test failed, with two
    faults of the test, not of the product:
    - its populated Core had reserved no position, so the tampering that names another current signing key broke a
      CHECK constraint at position 0;
    - its sanity case, a copy left untouched, expected the database unchanged, although the hold succeeds there.
  - `held-tests-02/` (logs 1436–1437) fixes both. Its Core admits and revokes two members without credentials, so the
    cut's head is position 2, and a copy stays unchanged exactly when the hold is refused. 17 tests in 4 suites
    passed, built without warnings.
  - Two conditions that could never be false were then removed from `LedgerRestore.swift`:
    - a count of coverage rows, which the table's key and its CHECK constraint already bound;
    - the roster's version, which the roster's digest already covers.

    The build (log 1438) and lint (log 1439) were clean, and `held-tests-02/` passed again, 17 of 17 (logs
    1440–1441).
  - The tests cover:
    - backups whose databases hold what a restore must close: an enrolled device's kept result, an open invitation
      with its bootstrap challenge, an introduction waiting for the owner, and one enrolled under delegation;
    - the hold's records, its idempotence and its refusals, with a tampered copy for each part of the cut and for a
      known or reserved epoch;
    - a backup that the M3e1 build wrote at schema 10, copied from `core-backup-tests-05/`'s work folder, then
      verified, migrated to schema 11 and held;
    - every gate while held: publication, positions, compaction, authentication and admission. The same paths are
      run again after a release that the tests write in SQL, standing in for M3e3's review;
    - Core's device API and the owner's administration over a held ledger;
    - `lisa core status` for a stopped host's held Core, in text and in JSON.
  - Mutations. Each ran against a whole scratch suite. The mutation of the command line also rebuilt the `lisa`
    executable, which those tests run, and the repository was built again after it (log 1496).
    - `mutations-32/` (logs 1445–1493, driver log 1444) holds 49 mutations against `held-tests-02/`. They cover:
      - the hold (r01–r33): its idempotence, the cut and each of its parts, known and reserved epochs, the coverage
        it writes and what it closes, the security event, reading the newest hold, released scopes, the release
        basis, the anchor, the manifest digest's purpose and the source's dataset;
      - the gates on positions, rosters, recovery heads, compaction and authentication, and the retired credential
        (c01, t01, t02, k01, a01, a02);
      - the status's hold, the held error's description, and the device API's gate, mapping and log level (c02, c03,
        d01, m01, m02);
      - the owner's administration (ad01–ad04) and the command line (cl01).
    - 45 failed tests that check the path they changed. No log reports a full volume.
    - Four survived:
      - t02, the gate in `storeHead`. It is equivalent today: both callers publish a roster first in the same
        transaction, and that gate refuses. It stays for later callers.
      - c01, the gate in `nextPosition`. No test took the one path where it refuses first: the release pass, deciding
        an operation that was ready at the cut.
      - ad03, the signer's key ID in the owner's status. In every test the backup's signer was also its anchor.
      - ad04, the scopes still held in the owner's status. In every test all three scopes were held.
    - `held-tests-03/` (logs 1498–1499) adds two tests for these three:
      - an operation left ready at the cut, which the release pass must not decide while held;
      - the owner's status after Core's signer rotated before the backup, and after a release of two of the three
        scopes.

      One test failed, by a fault of the new test. It expected the head to move by one, but an accepted creation
      records its decision and then its entity's change, each at a position of its own, as the test's kept databases
      showed.
    - `held-tests-04/` (logs 1501–1502) expects the decision at the first position after the cut and the head two
      further: 19 tests in 4 suites passed, built without warnings.
    - `mutations-33/` (logs 1505–1507, driver log 1504) ran c01, ad03 and ad04 against `held-tests-04/`. Each failed
      the test that checks it.
    - Every file was restored byte for byte. The digests after the last restoration are those of
      `notes/m3e2a-sources-after-mutations-32.sha256`.
  - Space. Only SwiftPM's build output was removed, never sources, `db/` or `work/`:
    - of superseded copies and of a suite whose next copy was due (logs 1435, 1442, 1494, 1497, 1500); log 1495
      corrects a count that log 1494 printed;
    - of M2's first final clean builds, which M2's second final regression rebuilt (log 1508).
  - Regression before the M3e2a commits (`regression-m3e2a/run.sh`, logs 1510–1548, driver log 1509), on the sources
    whose digests `notes/m3e2a-sources-after-mutations-32.sha256` records, the same the mutations ran on:
    - lint, clean;
    - the debug build with tests, without warnings;
    - the R1 suite, 376 tests in 66 suites;
    - the owner harness, 28 PASS with the expected case-list digest (`harness-20/`);
    - rebuilt on the final source, each without warnings, and passing: `held-tests-04/` (19 tests),
      `host-core-tests-04/` (35), `introduction-client-tests-06/` (34), `introduction-routes-tests-03/` (17),
      `enrollment-client-tests-08/` (40), `enrollment-routes-tests-02/` (14), `authority-tests-08/` (53),
      `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/` (35);
    - six suites failed, as M3e2a's intended changes make them, each in its tests alone:
      - `introduction-tests-05/`, `enrollment-tests-06/`, `ledger-tests-04/` and `router-tests-03/` did not build
        (logs 1525, 1527, 1535, 1537). Each has a helper that switches over every `CoreLedgerError`, which gains
        `recoveryHeld`;
      - `core-backup-tests-05/` failed one expectation of 45 tests (log 1520): the host's backup is at schema 11,
        where the test expected 10;
      - `core-invitations-tests-07/` failed one test of 20 (log 1532), "no such table: ledger_coverage". Its schema 9
        backfill test let the ledger write at schema 8, and since M3e2a every publication first reads schema 11's
        holds;
    - the next copy of each of the six changes only that (`regression-m3e2a/copies.sh`, logs 1550–1561, driver log
      1562). The build output of the six superseded copies was removed first (log 1549). Each new copy built without
      warnings and passed:
      - `introduction-tests-06/` (54 tests), `enrollment-tests-07/` (29), `ledger-tests-05/` (41) and
        `router-tests-04/` (18) name `recoveryHeld` in their helpers;
      - `core-backup-tests-06/` (45) expects the host's backup at the newest schema this build knows;
      - `core-invitations-tests-08/` (20) lets the ledger write the dataset at the newest schema. It then copies the
        rows of each ledger table that schema 8 has into a database that migrations 1–8 made, and checks that every
        other table holds as many rows in both. The rest of its backfill test is unchanged;
    - `Package.resolved` had the same digest before and after each part.
- **Requirements:**
  - CORE-06 in part: a restore's held state, with its coverage persisted by restore and scope before admission, a
    fresh epoch reserved, and old bearers, open bootstrap grants and unconsumed introductions invalidated. The restore
    itself, the review and the confirmation follow in M3e2b–M3e6.
  - R2-L29 in part: the restore reserves its new recovery epoch, which M3e3 confirms, and while held, Core publishes
    nothing and serves no device. Suspending the host's outbound work is M3e2b's.

## R2-DEC-28 — M3e2b: the offline Core restore and the host in held mode

- **Origin.**
  - Plan §6's restore bullet asks a restore to:
    - select a verified empty or identified target under an exclusive lock;
    - persist its intent;
    - validate the current signing key and lineage;
    - fence the existing writer and stage an atomic installation;
    - on restart, resume only a matching intent;
    - start the restored Core "in evidence-only mode with all ordinary writes, connectors, scheduler and outbound
      effects closed";
    - "never depend on an already running listener for offline setup".

    It also asks that holds be reloaded before listeners or jobs open, on every restart.
  - `notes/m3e2-design.md` maps each clause to M3e2 and divides the step in two. M3e2a, the held state in the ledger
    and Core's APIs, is R2-DEC-27. M3e2b, the offline `lisa core restore` and the host's held mode, is this decision.
  - These choices were made on 25 December 2026. None changes the architecture or a dependency.
    - `LisaCoreLedger` gains `CoreRestore`, `CoreRestoreIdentity`, `CoreLedger.recoveryHold(restore:)` and
      `CoreLedgerInspection.recoveryHold(restore:)`.
    - `LisaHost` gains:
      - `LisaHost.restoreCore` and `LisaHost.abandonCoreRestore`;
      - `CoreRestoreSummary`, `CoreRestoreAbandonment` and `CoreRestoreStopped`;
      - `HostCore.hold`;
      - the held gates on `InProcessTransport` and on the owner listener.
    - `LisaRuntime` gains `HostRuntime`'s `paused`.
    - The command line gains `lisa core restore [<manifest>] [--abandon]`.
  - `docs/SYNC-PROTOCOL.md` ("Core restores and the held host (M3e2b)") states the rules. `docs/OPERATIONS.md`
    ("Backups and restore") describes the commands.
- **Decided.**
  - **Offline, under the data directory's lock.**
    - The restore replaces the database file, which a running host holds open.
    - The lock also excludes `lisa serve`, every changing command and a second restore.
    - The restore uses no listener, so it depends on nothing already running.
  - **The anchor is Core's configured signing key, which must also be the backup's signer.**
    - The restored ledger signs with the configured key, and the hold requires the manifest's signer to be Core's
      current key (R2-DEC-27). Only that key can therefore restore.
    - Trust is established from the key the restored Core will sign with.
    - An earlier anchor that vouches through continuity statements adds nothing a restore can use. The owner who wants
      that check runs `lisa core verify-backup --signer` first.
  - **A new restore replaces only an empty data directory or its own dataset's database.**
    - The data directory's database is read through a connection that cannot write, whatever its schema, so nothing
      migrates or changes the database the restore would replace.
    - A database it cannot read, one without a Core dataset, one of another dataset, and a log or journal without a
      database are refused. The owner moves them aside explicitly.
  - **The record comes before any change.**
    - `core-restore.json` names the restore's identifier and reserved epoch, drawn once, with the stage, the
      manifest's path and the digest of its body, the dataset and the start.
    - It is written to a partial file, synced, renamed over the record, and the directory is synced.
    - Every run of one restore holds the same identity. The hold's idempotence (R2-DEC-27) therefore lets a resumed
      run repeat the hold, and the reserved epoch never changes.
  - **Three stages, each with what it allows.**
    - `staging`: the data directory's database is unchanged. The restore can be abandoned, and resuming it needs the
      backup.
    - `prepared`: the held copy is whole, and the replaced database may be partly moved aside. The restore can only be
      finished, without the backup.
    - `installed`: the data directory's database holds the restore, and only the record remains to be kept.
  - **The copy is checked while it is copied.**
    - The backup can change between its verification and its copy. The copy computes the size and SHA-256 digest of
      exactly the bytes it writes, and refuses unless they are the manifest's.
    - A file longer than the manifest states is refused before the excess is written.
    - The copy is created exclusively, owner-only, and synced before it is used.
  - **The copy is held before it is installed, whole in its own file.**
    - The copy is migrated and held under the recorded identity. Its one connection then closes, which checkpoints the
      log into the file. A log or shared memory left beside it is refused.
    - The rename therefore installs a self-contained file that already holds the restore.
  - **The replaced database moves aside as a set, its companions first.**
    - `-wal`, `-shm` and `-journal` move before the file, so no database ever lies beside another database's log.
    - A stopped writer's log moves with its database, which therefore stays whole.
  - **A held copy's empty log is tolerated at the install.**
    - A connection that only reads a WAL database leaves an empty log and shared memory beside it. An owner may take
      such a look at a held copy after a stop. Those files hold nothing of the copy, so they stay under its old name.
    - A log or rollback journal there that is not empty means something wrote to the copy after it was held, and is
      refused.
    - The empty files are not moved with the copy. In the live names, a resumed run would take them for the replaced
      database's companions.
    - This was found while writing the tests' third copy. The first draft refused any companion of the held copy,
      which would have stopped such a restore for good after a harmless look.
  - **Nothing is deleted, and no move replaces a file.**
    - As R1's `StoreRestore`, the replaced database, interrupted copies and records stay.
    - The finished record is kept as `core-restore-<id>.json`, and an abandoned one as `…abandoned.json`. The working
      note's "remove the intent" is replaced by keeping it under a name that no longer stops a host.
  - **The installed database is checked before the stage is recorded.** It must hold the restore with its reserved
    epoch and manifest digest, by the restore's identifier. A backup taken while Core was held carries the earlier
    restore's hold, which must not answer for this one.
  - **Resumption is from the record.**
    - While staging, a resumed run uses the backup the record names, or the same backup at another path, matched by
      the digest of the manifest's body. From `prepared` on, it needs no backup.
    - Another backup is refused.
    - A resumed run clears an abandonment time that an unfinished abandonment recorded.
  - **Abandonment is possible only while staging.** The record is kept as abandoned, with the time, and the staged
    files stay.
  - **A record refuses everything else in the data directory.** Every host, Core's inspections and backups, R1's
    restore and a restore of another backup refuse while the record exists, since the data directory may lie between
    two databases.
    - A record that cannot be read refuses too, so nothing guesses.
    - Each refusal names the restore and the next step.
  - **Failures.**
    - A refusal before the record is written changes nothing, and throws the refusal.
    - After it, the run throws `CoreRestoreStopped`, with the reason and the guidance for the stage the record left.
  - **The held host is in evidence-only mode until it stops.**
    - The host reads the hold once, when its Core opens, and then:
      - publishes no changed descriptor, which the hold would refuse;
      - starts no follow-up consumer;
      - builds no source job;
      - pauses its runtime: recovery and every cycle report why, and save nothing;
      - answers only v1's health check;
      - refuses imports and local installations.
    - Even v1's reads are closed, since reading a rundown or a brief may compute and store one.
    - A release (M3e3) takes effect when the host starts again. Changing mode in a running process would need every
      gate and job to re-evaluate. A restart reloads the holds before listeners or jobs open, as plan §6 requires.
  - **The v1 refusal on the owner listener comes after the locality check and before the credential.**
    - A local process therefore learns that Core is held without the owner's credential.
    - The hold is no secret on the machine: `/v2` reveals it to every device (R2-DEC-27).
    - Checking the credential first would show a local caller 401 instead of the reason.
    - Core's administration still checks the credential first.
  - **Follow-ups wait.** Follow-ups recorded before the cut stay in the ledger for the review. A host started after the
    release applies them.
- **Rejected.**
  - `--signer` for the restore, as `notes/m3e2-design.md` had it. The signer must be the configured key anyway, so
    another anchor could only refuse a backup that the configured key does not vouch for.
  - Copying the backup with SQLite's online backup from the backup file. Verification covers the file's bytes, and a
    byte copy with its digest checked installs exactly the verified bytes.
  - Restoring into a data directory that holds another dataset, R1 data or an unreadable database. The restore would
    have to decide what to do with data it cannot identify.
  - Deleting the replaced database, an interrupted copy or the record, or moving over a name that exists.
  - Abandoning after `prepared`: the replaced database may be partly moved aside.
  - Releasing a running host from evidence-only mode.
  - Keeping v1's reads open while held.
  - Refusing every companion of the held copy, which a harmless read leaves.
  - Moving the held copy's companions with it.
- **Recorded limitations.**
  - No production path releases a hold (M3e3). A restored Core stays in evidence-only mode until then. The tests
    release in SQL.
  - File and directory syncs are made, but only a lost power would show their effect, and none was tested.
  - Everything ran on Linux. The file operations use POSIX calls that Darwin also has, but no Apple platform built or
    ran them.
  - An abandoned restore leaves its staged files, and a finished one the replaced database. The owner removes them.
  - The held copy's empty companions stay under its old name.
- **Obligations on later milestones.**
  - M3e3:
    - release every restore's scopes with a recorded basis;
    - confirm the reserved epoch and reopen admission;
    - say that a running host must start again to leave evidence-only mode.
  - M3e5: the recovery routes are the device API's exceptions while Core is held.
  - M3h: harness cases and matrix rows for the restore and the held host.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data. The
  tests restored copies of real backups that the production ledger and `LisaHost.backupCore` wrote. The command line
  ran as its own process, the `lisa` executable of the repository's debug build. No Apple platform, physical device or
  external network took part.
  - The sources built without warnings (logs 1565, 1568), lint was clean after three long lines were wrapped (logs
    1566, 1567), and the R1 suite passed, 376 tests in 66 suites (log 1569).
  - `restore-tests-01/` (logs 1570–1571): 26 tests in 5 suites, built without warnings. Two tests failed, each by a
    fault of the test, not of the product:
    - the in-process device transport's health check was expected to answer 200 without a device credential, but
      R1's router answers it only for one;
    - the refusals of `lisa core restore` were compared from before the test's own host opened and wrote its log.
  - `restore-tests-02/` (logs 1573–1574) expects 401 `unauthenticated` there, and compares the data directory from the
    moment the host runs. 26 tests in 5 suites passed, built without warnings.
  - The held copy's companions were then changed, as above. The build was clean (log 1575), lint was clean (log 1576),
    and the R1 suite passed (log 1577).
  - `restore-tests-03/` (logs 1578–1579) adds seven tests written before the mutations for what the earlier copies
    left untested: 33 tests in 5 suites passed, built without warnings. They add:
    - a staging restore that stops at its install;
    - a restore resumed from a moved backup, clearing an unfinished abandonment;
    - a held copy read after the hold, and one with a log that is not empty;
    - a backup of a held Core;
    - a held host's follow-ups, with the released host draining them as the control;
    - `lisa core restore` finishing without its manifest.
  - Mutation checks: `mutations-34/`, 66 mutations, each run against `restore-tests-03/` (logs 1582–1649, driver log
    1583; log 1582 is the dry check that every mutation's text occurs once). They cover:
    - the copy and the hold (8);
    - the restore's steps, records and refusals (35);
    - the held host's gates, from the paused runtime to the refusals of imports, local installations and R1's
      restore (17);
    - the command line's text and exit codes, built into the `lisa` executable (6).

    To keep the volume from filling, each mutation ran only the tests that check the path it changed, by a
    `swift test --filter` whose form was checked first (log 1581). Had one survived, it would have run again against
    the whole suite; none did. All 66 failed a test that checks the path they changed, and every file was restored:
    the sources matched their digests from before the mutations (`notes/m3e2b-sources-before-mutations-34.sha256`).

    Left unmutated as equivalent:
    - the size check beside the digest check;
    - the comparison of the installed restore's epoch and manifest digest with its record's: holding a restore
      again with another cut or epoch is already refused;
    - the order in which the companions move.

    The syncs were not mutated either: only a lost power would show their effect.
  - The build output of the superseded copies `restore-tests-01/` and `-02/` was removed to keep room (logs 1572 and
    1580). Their sources, run artifacts and logs stay.
  - Rebuilt on the final source (logs 1651–1691, `regression-m3e2b/run.sh`, driver log 1650):
    - lint was clean (log 1651), the build had no warnings (log 1652), and the R1 suite passed, 376 tests in 66
      suites (log 1653);
    - the harness gave 28 PASS, with its case list unchanged (logs 1654–1655, `harness-21/`);
    - the latest copy of each M3 scratch suite built without warnings and passed: `restore-tests-03/` (33 tests),
      `held-tests-04/` (19), `host-core-tests-04/` (35), `core-backup-tests-06/` (45),
      `introduction-client-tests-06/` (34), `introduction-routes-tests-03/` (17), `introduction-tests-06/` (54),
      `enrollment-tests-07/` (29), `enrollment-client-tests-08/` (40), `core-invitations-tests-08/` (20),
      `enrollment-routes-tests-02/` (14), `ledger-tests-05/` (41), `router-tests-04/` (18), `authority-tests-08/`
      (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/`
      (35);
    - `Package.resolved` kept its digest.
- **Requirements:**
  - CORE-06 in part:
    - a verified backup is restored offline into held mode, its identity and progress recorded before any change and
      resumed only as the same restore;
    - the holds are reloaded before listeners or jobs open, on every start.

    The review and the confirmation follow in M3e3–M3e6.
  - R2-L29 in part: while held, the host suspends its outbound work, sources, deliveries, reminders, maintenance and
    Core's follow-ups, and closes v1 but for the health check. The new recovery epoch is reserved; M3e3 confirms it.

## R2-DEC-29 — M3e3a: the review that releases a restore, in the ledger

- **Origin.**
  - Plan §6 asks the review after a restore to:
    - "Inventory each startable copy with owner confirmation against known history";
    - "Require enforced local restart fence under lock with a signed final journal position and tail where possible,
      otherwise documented stop and restart prevention attested by the owner", and to "Bind proof to specific copy,
      fresh challenge, target key verified independently, restore ID and cut". "An attestation cannot prove journal
      completeness";
    - "Admit a late authenticated tail only through the same fencing, lineage and quarantine checks", and "Reject
      ambiguous forks and rollback";
    - release a scope only on "authenticated continuity through the relevant terminal or independent proof settling
      that particular eligibility". "A new epoch, signed recovery head, old-key possession, elapsed time, operator stop
      or absence of reports cannot establish missing facts";
    - "Confirm a signed head with increasing confirmation sequence, ancestors or explicit superseded heads, verified
      roster and finite replay manifest";
    - "Maintain §8 holds separately even after content clearance". §8 item 5 asks for "verified evidence or explicit
      informed settlement" of possible submissions.
  - Earlier decisions left M3e3 these obligations:
    - R2-DEC-26: compare the lineages through the source cut when a fenced tail is imported;
    - R2-DEC-27: release a scope only with a recorded basis, for every restore that holds one; confirm the reserved
      epoch in the release's transaction; reopen admission only after the release; extend each scope's last verified
      position as tails are verified; record terminal evidence, gaps and affected dependants;
    - R2-DEC-28: release, confirm and reopen admission, and say that a running host must start again.
  - `notes/m3e3-design.md` maps each clause and divides the step in two: M3e3a, the review in the ledger (this
    decision), and M3e3b, the owner's offline commands (R2-DEC-30). Its last section records what changed while M3e3a
    was implemented and tested.
  - These choices were made on 25 December 2026. None changes the architecture or a dependency.
    - Schema 12 adds `ledger_restore_copies` and `ledger_fences`, three columns on `ledger_restores` and
      `ledger_identity.installed_restore`.
    - `LisaCoreLedger` gains:
      - `CopyID`, `CoreFenceRequest` (owner text `lisa-fence:1:`), `CoreFenceStatementBody`,
        `SignedCoreFenceStatement` and `CoreFence`, which writes and reads statements;
      - `CoreTailImport` and `CoreTailVerification`;
      - the review's steps: `CoreLedger.addCopy`, `fenceRequest`, `attestCopy`, `confirmInventory`,
        `settleDeliveries`, `fence`, `holdTail`, `releaseRestore` and `setAdmission`, and the reads
        `recoveryReviews`, `recoveryReview(restore:)` and `fences()`, also on `CoreLedgerInspection`;
      - `CoreRecoveryReview`, `CoreRestoreCopy`, `CoreCopyState`, `CoreTailRelation`, `CoreDeliverySettlement`,
        `CoreCopyFence`, `CoreLedgerFence`, `CoreRecoveryRelease`, `CoreEpochConfirmation` and
        `CoreLedgerError.fenced`.
    - `LisaSyncProtocol` makes `OwnerTextValidation.decodeObject` and `encode` public, so that the ledger forms its
      owner text by the rules every owner text follows.
    - `LisaCoreAPI` answers a fenced ledger's refusal as it answers any other unavailability.
  - `docs/SYNC-PROTOCOL.md` ("The review that releases a restore (M3e3a)") states the rules.
- **Decided.**
  - **The review belongs to the restored database.**
    - Each restore's inventory, copy entries, settlement and release are rows of the database the restore holds, as
      its coverage is (R2-DEC-27). They survive a restart and travel with every copy of the file.
    - Each step is one transaction of that database, taken while no host runs it. M3e3b takes the data directory's
      lock. A step records all of its effect or nothing.
  - **An inventory for each restore.**
    - A backup taken while Core was held carries the earlier restore, with its own cut, inventory and holds. Each
      restore is therefore reviewed and released on its own.
    - The owner confirms the inventory complete. Adding a copy later withdraws the confirmation and the delivery
      settlement, which the owner gives again with the new copy in view: §6's "renewed inventory before further
      admission".
    - A copy's name is unique in its inventory under canonical equivalence. The transaction checks it with Swift's
      string equality, since a database constraint compares bytes and would let "Café" with a combining accent name a
      second copy.
    - At most 16 copies, names of 1–64 bytes and attestations of 1–1024 bytes, each on one line, bound what the owner
      reads and what a request carries.
    - The inventory's steps record no security event. The review shows them. The log records what changes Core's
      state: fences, tails, forks, releases, the confirmation and admission.
    - Every step refuses once its restore is released: the review is closed.
  - **An attestation releases nothing** (m3e-design decision 3). It records the owner's word that a copy is stopped
    and cannot start, so the review shows why a copy cannot be fenced. "An attestation cannot prove journal
    completeness", so the copy stays outstanding.
  - **The request binds the fence to one copy entry of one restore.**
    - The owner text `lisa-fence:1:` carries the dataset, the restore, the copy and its name, the entry's challenge,
      the restore's cut (source epoch, position and manifest digest) and the anchor's key ID.
    - The challenge is 32 random bytes drawn once, when the copy is added. Drawing the request again gives the same
      text, so a lost request can be shown again without invalidating a fence made from it.
  - **The anchor is the first signing key of the restored history, not Core's current key.**
    - Every copy of the history holds the first key. A copy that stopped before a rotation that came before the cut
      does not hold Core's current key: the fence, which refuses an anchor its ledger does not hold, and the tail's
      verification, which cannot verify a backup from a key later than its signer, would both refuse it.
    - The restore verified the restored history, the first key included, from Core's configured key (R2-DEC-28).
    - The tail verifies from the anchor through the continuity its manifest carries. Its statement must be signed by
      the tail's signer, the copy's current key, and the lineage comparison requires the key histories to agree. An
      extension can therefore only be signed by Core's current key or a key it vouched for.
    - The first draft anchored at the current key. The tests found it (`staleCopyBeforeRotation`).
  - **The fence lives in the copy's own ledger.**
    - It is recorded at the copy's head while no host runs the copy, so that head is the copy's final position.
    - A fenced database never opens as a writer. A ledger opened before the fence takes no position and publishes no
      roster or recovery head, and every step of a review refuses. Each refuses with `fenced`, naming the restore and
      the position.
    - The fence travels with the file, so a copy of a fenced volume stays fenced: §6's "even under a copied volume
      identity".
    - A fenced database can still be read, backed up, and fenced for another restore. A lost tail can therefore be
      written again, and another review can fence the copy too.
    - It refuses the copy that the request's restore installed. That copy is the one under review, and fencing it
      would end its own review.
    - It refuses a copy whose ledger lacks the anchor key, which does not share the history, and a key that is not
      the copy's current one, with `signerUnavailable`.
    - The same request again returns the fence. Another challenge for the same copy entry is refused, since the
      inventory holds one request per entry.
    - A restore of a fenced database consumes its fences, naming the restore: the restored copy is under review, not
      the copy that was fenced. An installed tail's fences are consumed the same way.
  - **The tail is the fenced copy's own signed backup** (m3e-design decision 4).
    - It is a Core backup of the fenced database (R2-DEC-26), written at the copy and signed with its current key.
    - The statement beside it binds the tail to the request. It echoes the request without the name, and adds the
      copy's epoch, position and roster version at the fence, the time, the digest of the tail's manifest body and its
      signer.
    - The statement is a signed message under its own purpose, and the restored Core records its domain-separated
      digest.
    - A statement is written once, owner-only, and read only as a regular file of at most 16 KiB named after its tail
      database.
  - **Verifying a tail checks everything again, and writes nothing but a fork's record.**
    - The statement must settle a copy that the inventory of a restore holding the database names: its dataset,
      restore, copy, challenge, cut and anchor, with the copy not yet settled.
    - The tail must verify as a backup from the anchor. The statement must be signed by the tail's signer and describe
      the tail. The tail must record the statement's fence, not consumed, at its head.
    - The lineages are compared through the shorter history's head (R2-DEC-26's obligation), by M3e1's bounded
      lineages of decisions and rosters and by the epochs and signing keys, each key closed where the shorter history
      closed it.
    - A tail that holds the restored history extends it, also when it holds it exactly. One that the restored
      history holds strictly is a prefix. Any other competes: it is refused, the security event `recovery_tail_forked`
      is recorded, and the restore keeps holding (§6's "Reject ambiguous forks").
  - **An equal history extends.** A copy that wrote nothing to the ledger after the cut can still hold newer state
    that the ledger does not record, such as R1's outbox and reminders. Its tail is installed like any extension, its
    fence consumed. Only a strictly shorter tail settles as a prefix.
  - **An extending tail is installed with the review carried over.**
    - The tail's database is copied as a restore copies a backup. The copy is held in one transaction, which checks
      the statement, the fence and the relation again against the restored database, since that may have changed
      after the verification.
    - The restored database's records are merged so that nothing the review established is lost:
      - a released scope stays released;
      - the later of two verified positions stands;
      - of two entries for one copy, the more settled stands; when both are as settled, the restored database's,
        where the owner reviews;
      - a consumed fence stays consumed, with the restore and time that consumed it;
      - an inventory that both record keeps the owner's confirmation only if it names exactly the copies that the
        confirming side named.
    - The restored database's security events are carried from the earliest event, in the log's order, of a restore
      the tail does not record. When the tail records them all, they start at the installing restore's event. When
      such an event has left the log, the whole log is carried. The log keeps its 10,000 events.
    - The copy is then closed for review as the restore closed the restored database. Credentials, open invitations
      and introductions, results and fences that the tail adds after the cut are retired, invalidated, dropped or
      consumed.
    - The held scopes of the statement's restore extend to the tail's head (R2-DEC-27's obligation). The delivery
      settlement of every restore that still holds is withdrawn, since the installed outbox and reminders are the
      tail's, which the owner has not settled. A released restore keeps its settlement.
    - The copy records the restored database's installing restore as its own, settles the copy entry and records
      `recovery_tail_installed` with the statement's and the tail's digests.
    - Holding the same copy again returns its review, so an interrupted import can repeat the step. M3e3b installs
      the held copy in place of the restored database.
  - **A prefix settles its copy and changes nothing else.** The tail's file is checked against its manifest again, by
    size and digest, and the statement, the fence and the relation are checked again. Coverage stays as it was, since
    a prefix holds nothing beyond the restored history, and `recovery_tail_settled` is recorded.
  - **The restore that installed a database is recorded**, as `ledger_identity.installed_restore`, not inferred. A
    backup of a held Core carries its restores, so the newest restore a database records need not be the one whose cut
    it holds. The cut a statement names and the epoch the last release confirms are the installing restore's.
  - **Restores are ordered as the database recorded them, never by their clocks.**
    - Restores run on machines whose clocks need not agree. A restore of a held database's backup, run on a machine
      whose clock is behind, has an earlier time than the restore its backup carries.
    - The events an install carries start at the smallest event ID among the `backup_restored` events of the
      restores the tail does not record. The log is append-only.
    - Schema 12 names, for a database restored before it, the restore it recorded last. A restore records itself after
      every restore its backup carried. Core's backups use SQLite's online backup, which copies pages and keeps rowids,
      and no Core path vacuums.
    - The newest restore is the one recorded last. The status shows it (R2-DEC-27's "newest restore" now means this),
      the review's listing starts with it, and an owner's step that names no restore acts on the newest that still
      holds the ledger.
    - The first draft took all of these from the restores' times. A review found the events and the backfill; the
      status, listing and default followed after mutations-35 (`clockSkew`, `installedBackfill`).
  - **Release only on a complete fenced chain** (m3e-design decision 3):
    - the owner confirmed the inventory, and it names at least one copy;
    - every copy is fenced and its tail imported;
    - the owner settled the restore's deliveries and reminders.

    A refusal lists what is outstanding. The release records, on every scope the restore still holds, when and on
    what basis: the number of copies, the history's head and the settlement. It records `recovery_released`. Every
    scope is released at once, since M3e holds each scope as a whole (m3e-design decision 2).
  - **What R2-DEC-27 left to M3e3 is recorded per copy.** The terminal evidence is each copy's statement digest, tail
    head and relation. A gap is a copy that no fenced tail settled, listed as outstanding. The affected dependants
    are the whole scope.
  - **Deliveries are settled apart from coverage** (plan §8 item 5, m3e-design decision 6).
    - Reminders and deliveries are not decided through the ledger. A copy can fire a reminder or send a delivery
      without leaving a position, and no lineage shows it, so a complete tail settles none of them.
    - The owner settles them for each restore. `cancel_open` cancels what is open; `resume_open` records the owner's
      statement that no copy the restore replaced could have sent it. The settlement's effect commits in the same
      transaction as its record. M3e3b applies it to R1's outbox and reminders.
    - The release requires the settlement, so a host never runs with released coverage and an unsettled delivery
      hold, and no runtime gate is needed.
    - The notes' first draft let a complete tail settle deliveries, which lineages cannot show.
  - **The last release confirms the installing restore's epoch in its own transaction.**
    - Once no restore holds the ledger, coverage becomes complete. The reserved epoch starts at a newly reserved
      position, the current roster is republished in it, and a recovery head is signed with Core's current key.
    - Every earlier epoch not superseded before is an ancestor, since the complete chain accounts for its whole
      history. m3e-design decision 4 foresaw marking an interim epoch superseded, but none can exist: while held,
      nothing is published, and the tail's later epochs belong to the history it extends.
    - The roster republished is the newest of the whole history, which the complete chain establishes, not the
      backup's as such: "Never publish a backup roster or old enrollment result as current authority" holds.
    - The head names the empty replay manifest: nothing remains to replay. The manifest's form has room for M3e5's
      entries.
    - A release whose confirmation needs a key the caller does not hold changes nothing. The other restores' reserved
      epochs are never confirmed.
  - **Admission stays closed after the release.** The owner opens it only once no restore holds the ledger and
    coverage is complete, and may close it at any time (R2-DEC-21). Each change records a security event.
  - **Identity review moves to M3e5.** Retired credentials can only be replaced through a device's recovery route,
    which M3e5 adds. Reviewing identities before that route exists would record decisions nothing can act on. A
    complete chain settles identity coverage itself.
- **Rejected.**
  - An anchor at Core's current key: a copy that stopped before a rotation could never be fenced or verified.
  - Releasing on anything short of a complete fenced chain: an attestation, an unconfirmed inventory, elapsed time
    or the restore's own state establishes no missing history.
  - Letting a complete tail, or the release itself, settle deliveries.
  - Ordering restores by their times.
  - Settling an equal tail as a prefix: the copy's state outside the ledger would be lost.
  - A database constraint for unique names.
  - Superseding earlier epochs at the confirmation. Their history is accounted for, and superseding them would make
    devices repeat lookups for decisions that stand (R2-DEC-10, R2-DEC-11).
  - Identity review in M3e3, as above.
- **Recorded limitations.**
  - No production path runs the review yet. The owner's commands, the staged install with its record, the delivery
    settlement's effect on R1's outbox and reminders and the host's guidance for a fenced copy are M3e3b's. The tests
    run every step at the ledger level, over real databases.
  - A restore with a copy that cannot be fenced stays held: an attested copy, a destroyed one, or a lost Core whose
    history after the cut no copy holds. The owner's disposition of a gap that can never close is not in M3e
    (m3e-design decision 5), and device-held evidence is M3e5's.
  - A competing tail leaves its copy outstanding, and so its restore held. Resolving a fork needs an owner's
    disposition, which M3e does not provide.
  - A copy that stopped before a rotation signs its statement with the key it held, which Core has since retired. Its
    prefix settlement is only as sound as that key: whoever holds the retired key and the request could settle the
    copy as a prefix. An extension needs Core's current key.
  - Credentials stay retired after the release until M3e5's recovery routes, so devices enroll again meanwhile.
  - Everything ran on Linux. No Apple platform built or ran the review, and `CoreFence`'s statement files, written
    and read through Foundation's file APIs, were tested only with Linux's Foundation.
- **Obligations on later milestones.**
  - M3e3b:
    - the owner's commands, `lisa core recovery`, `lisa core fence` and `lisa core admission`, run offline under the
      data directory's lock;
    - the staged install of a held tail with its record and resumption, reusing the restore's files;
    - the delivery settlement applied to R1's outbox and reminders;
    - the host's refusal of a fenced copy, with guidance;
    - saying that a running host must start again to leave evidence-only mode (R2-DEC-28).
  - M3e5: identity review, the devices' recovery routes, device-held evidence and the replay manifest's entries.
  - Later: the owner's disposition of gaps and forks that can never close.
  - M3h: harness cases and matrix rows for the review.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data. The
  tests ran every step of the review at the ledger level, over databases the production ledger wrote: Core worlds,
  their backups and the copies' tails, written by `CoreBackup`; restored copies held by `CoreLedger.holdRestored`
  (M3e2a); and requests and statements written by `CoreFence`. No production path runs the review yet (M3e3b). No
  Apple platform, physical device or external network took part.
  - Writing the tests found three faults of the first draft, fixed before the tests first built:
    - the anchor at Core's current key, with which no copy older than a rotation could be fenced
      (`staleCopyBeforeRotation`);
    - a ledger opened before its fence could still write: a position, a roster and a head now check the fence;
    - an install carried the security events from the installing restore's, losing an earlier restore's
      (`twoRestores`).
  - The sources built without warnings once a missing import was added (logs 1694, 1695), and lint was clean once
    four long lines were wrapped (logs 1696, 1697). The changes made while the tests were written each built without
    warnings (logs 1698, 1700, 1701, 1704, 1707), lint was clean (log 1702) and again once a line was broken (logs
    1705, 1706), and the R1 suite passed twice, 376 tests in 66 suites (logs 1699, 1703).
  - `review-tests-01/` did not build: its support called a throwing function inside a search without `try`
    (log 1708).
  - `review-tests-02/` (logs 1710–1711) reads the ledger's signer before the search: 27 tests in 5 suites, built
    without warnings. One failed by a fault of the test: `staleCopyBeforeRotation` read the member's policy from the
    rotated key, which the trust update's continuity does not start at.
  - `review-tests-03/` (logs 1713–1714) reads it from the first key: 27 tests in 5 suites passed, built without
    warnings.
  - A review then found that restores were ordered by their clocks. The events an install carries and schema 12's
    backfill now follow the order of record (builds 1716 and 1718 without warnings, lint clean in logs 1717 and
    1719). `review-tests-04/` (logs 1721–1722) adds `clockSkew`, `releasedScopeStays`, `checksAgainOnImport`, a
    fenced ledger's refusal of an admission and of a descriptor change, and the later position and the tied
    attestations of merged inventories: 30 tests in 5 suites passed, built without warnings.
  - Mutation checks: `mutations-35/`, 111 mutations against `review-tests-04/` (logs 1723–1833, driver log 1834).
    They cover:
    - what a review lists as outstanding, and the inventory (18);
    - the fence of a copy, and the fence checks of a writer's open, a position and a roster (13);
    - the statement's target and the tail's fence (7);
    - holding a tail (14) and settling a prefix (4);
    - the records (6) and the events (3) an install carries;
    - release and confirmation (9), admission (3), and the fence checks of the review's other steps (8);
    - what a restore of a fenced database records (2);
    - the statement's signature and what it describes, the tail's fence, a fork's record and a prefix's settlement
      (12);
    - the request's and the statement's fields and the statement's file (12).

    Each ran the tests that check the path it changed, and 100 failed one. The 11 that survived ran against the whole
    suite (`mutations-36/`, logs 1836–1846, driver log 1847, log 1835 the dry check) and survived it too. No test
    had:
    - fenced a restored database under review and then attested a copy, settled a prefix or held a tail;
    - kept a released restore's settlement through a later install, or carried a fence the restored side consumed;
    - lost a restore's event from the log;
    - forged a statement that names a signer other than the tail's, or written one for such a body;
    - changed a tail and kept its size;
    - given the request a 31- or 33-byte challenge.

    One, p03, is equivalent: a prefix's settlement checks the tail's fence again, but it reads the tail in
    rollback-journal mode, so SQLite reads exactly the file whose size and digest it checked first, and the fence
    there is the one the verification read.
  - The status, the listing and the default restore of the owner's steps were then ordered by record too (build
    1849 without warnings, lint clean in log 1850). `review-tests-05/` (logs 1851–1852) adds a test for each of the
    other ten, and changes `clockSkew`'s expectation of the newest restore for that intended change: 35 tests in 5
    suites passed, built without warnings. `review-tests-06/` (logs 1854–1855) adds `installedBackfill`, schema 12's
    backfill over a database taken back to schema 11, which no test had run: 36 tests in 5 suites passed, built
    without warnings.
  - `mutations-37/` ran the ten again, against the tests that now check them, and three of the order of restores:
    the newest restore that holds the ledger, the listing and schema 12's backfill (logs 1858–1870, driver log 1871,
    log 1857 the dry check). Twelve failed a test. t06, which drops the comparison of the statement's signer with the
    tail's, survived its tests and the whole of `review-tests-06/` (`mutations-38/`, log 1873, driver log 1874, log
    1872 the dry check). It is equivalent: the statement verifies only under the tail's last key, a signed message
    refuses a body that names another key, and a backup verifies only when its last key is its signer.
  - Each of the 136 mutation logs records its file restored with the digest it had before the run
    (`mutations-35/sources.txt`, `mutations-37/sources.txt`), and none reports a full disk. After the last run, every
    source matched its digest from before `mutations-37/`.

    Left unmutated as equivalent or unreachable:
    - the fence check of a head, which the roster's precedes on every path;
    - the hold's second check of the relation and of the tail's head, which the fence's position and the
      statement's already bind;
    - the tail fence's challenge, which the statement's target binds to the inventory;
    - the statement file's type and size checks, whose refusal a failed parse gives in the same kind;
    - the hold's log check, as with the restore's in mutations-34;
    - the epoch's start, moved into `startEpoch`, which M3e2's tests cover.
  - To keep room, the build output of superseded and completed copies was removed (logs 1709, 1712, 1715, 1720,
    1848, 1853, 1856), and the regression removed each suite's after its run (logs 1918 and 1932). Sources, run
    artifacts and logs stay.
  - Rebuilt on the final source (`regression-m3e3a/run.sh`, logs 1875–1918, driver log 1919):
    - lint was clean (log 1875), the build had no warnings (log 1876), and the R1 suite passed, 376 tests in 66
      suites (log 1877);
    - the harness gave 28 PASS, with its case list unchanged (logs 1878–1879, `harness-22/`);
    - thirteen of the latest copies of the M3 scratch suites built without warnings and passed: `review-tests-06/`
      (36 tests), `host-core-tests-04/` (35), `core-backup-tests-06/` (45), `introduction-client-tests-06/` (34),
      `introduction-routes-tests-03/` (17), `enrollment-client-tests-08/` (40), `core-invitations-tests-08/` (20),
      `enrollment-routes-tests-02/` (14), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33),
      `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/` (35);
    - six failed as M3e3a's intended changes make them:
      - four switch over every case of `CoreLedgerError`, which gains `fenced`, and no longer compiled:
        `introduction-tests-06/`, `enrollment-tests-07/`, `ledger-tests-05/` and `router-tests-04/` (logs 1894,
        1896, 1904 and 1906);
      - two expected schema 11 in their tests alone: `restore-tests-03/` for its restore of a backup that the M3e1
        build wrote at schema 10 (log 1883), and `held-tests-04/` for its hold of that backup and for the schema its
        hold's test names when it lists the tables a hold writes (log 1885);
    - the next copy of each of the six changes only that, as its `Package.swift` records, and all six built without
      warnings and passed (`regression-m3e3a/copies.sh`, logs 1920–1932, driver log 1933): `restore-tests-04/` (33
      tests), `held-tests-05/` (19), `introduction-tests-07/` (54), `enrollment-tests-08/` (29), `ledger-tests-06/`
      (41) and `router-tests-05/` (18);
    - `Package.resolved` had the same digest before and after each part.
- **Requirements:**
  - CORE-06 in part:
    - each restore's copies are inventoried by the owner and fenced in their own ledgers by a request bound to the
      copy, its fresh challenge, the restore, its cut and the history's first key;
    - a fenced copy's signed tail is verified against the restored history: installed with the review carried over
      when it extends it, settled when it is a prefix, refused and recorded when it competes;
    - a restore is released only on a complete fenced chain and the owner's settlement of its deliveries, and the
      last release confirms the reserved epoch with a signed recovery head; admission stays closed until the owner
      opens it.

    The owner's commands follow in M3e3b, and identity review and the devices' recovery routes in M3e5.
  - R2-L29 in part: the restore's new recovery epoch is confirmed in the last release's transaction, and deliveries
    and reminders stay held until the owner settles them for each restore. M3e3b applies the settlement to R1's
    outbox and reminders.

## R2-DEC-30 — M3e3b: the owner's offline review of a restore

- **Origin.**
  - R2-DEC-29 left M3e3b these obligations:
    - the owner's commands, `lisa core recovery`, `lisa core fence` and `lisa core admission`, run offline under the
      data directory's lock;
    - the staged install of a held tail with its record and resumption, reusing the restore's files;
    - the delivery settlement applied to R1's outbox and reminders;
    - the host's refusal of a fenced copy, with guidance;
    - saying that a running host must start again to leave evidence-only mode (R2-DEC-28).
  - Plan §6 asks for an "enforced local restart fence under lock", and §8 item 5 for "verified evidence or explicit
    informed settlement" of what a replaced copy may have submitted. `notes/m3e3b-design.md` sets out the commands,
    the install and the settlement's effect. Its last section records what changed while M3e3b was implemented and
    tested.
  - These choices were made on 25 December 2026. None changes the architecture, the schema or a dependency.
    - `LisaHost` gains `HostCoreRecovery.swift`:
      - the review's steps for the owner: `coreRecoveryListing`, `coreFenceRequest`, `addCoreRecoveryCopy`,
        `attestCoreRecoveryCopy`, `confirmCoreRecoveryInventory`, `settleCoreDeliveries`, `releaseCoreRestore`,
        `setCoreAdmission`, `fenceCoreCopy`, `importCoreTail` and `abandonCoreTailImport`;
      - their documents, from `CoreRecoveryListing` to `CoreTailAbandonment`, and `CoreTailImportStopped`.
    - `CoreRestoreFiles` (R2-DEC-28) reads and writes any record and installs any held copy, so the install of a tail
      reuses the restore's files. A restore refuses while the install of a tail has not finished, and every check for
      an unfinished restore also checks for an unfinished install.
    - `HostCore` answers a fenced ledger with guidance.
    - `LisaDelivery` gains `DeliveryOutbox.closeOpenForRecovery` and `DeliveryRecoveryClosure`, and `LisaAgenda`
      gains `ReminderService.suppressDueForRecovery`.
    - `LisaCLI` gains `lisa core recovery`, with `list`, `add-copy`, `request`, `attest`, `confirm-inventory`,
      `settle-deliveries`, `import-tail` and `release`, and `lisa core fence` and `lisa core admission`.
  - `docs/OPERATIONS.md` ("Reviewing a Core restore") describes the commands. `docs/SYNC-PROTOCOL.md` ("The owner's
    review of a restore (M3e3b)") states the rules.
- **Decided.**
  - **Every step runs offline, under the data directory's lock**, as the restore does (R2-DEC-28).
    - A step and a host never run at once. While `lisa serve` runs, every command exits 4 and changes nothing.
    - A step that changes the review opens the database as a host opens it and runs one transaction of the ledger
      (R2-DEC-29). The listing and a request drawn again read through a connection that cannot write.
    - Every step refuses while a restore or the install of a tail has not finished. It also refuses a data directory
      without a database or a Core dataset, which it reads without migrating.
    - The review needs no route on a running host. A held host is in evidence-only mode (R2-DEC-28), and an install
      replaces the database that a running host holds open.
  - **The fence runs at the copy, with the copy's own configuration.**
    - It signs the tail and the statement with the copy's configured key, which must be the copy's current key
      (R2-DEC-29).
    - The tail's directory must lie outside the copy's data directory, once symbolic links and `..` are resolved, so
      the tail is kept apart from the data it copies.
    - The fence is recorded in its own transaction, and its connection closes before the tail is written from a
      connection that cannot write. If the tail cannot be written, the fence stands, and the same request writes the
      tail again.
    - The owner carries the request to the copy, and the tail and its statement back. Nothing travels over a
      network, since the copy's machine may be offline or no longer trusted.
  - **A fenced copy never opens again, and says why.**
    - A host refuses it as unavailable, naming the fence and the restore. It tells the owner to keep the copy as
      evidence, and how to write a lost tail again. `lisa serve` exits 6.
    - Every step of a review at the copy refuses the same way, while the listing and the fence still run there
      (R2-DEC-29).
  - **An extending tail is installed as a restore installs a backup**, through `core-recovery-tail.json` and the same
    stages (R2-DEC-28):
    - `staging`: a copy that an earlier run left is moved aside. The tail's database is copied beside the database,
      checked against its manifest, and held (R2-DEC-29). The restored database is open only while the tail is
      verified and staged, so that it can then be moved aside.
    - `prepared`: the restored database is moved aside, never deleted, and the held copy is renamed into its place.
    - `installed`: the database must record the copy as settled by the statement, with its tail extending the
      restored history. The record is then kept under the copy's name.

    Every name holds the copy's identifier. A record must hold the copy, the restore and the digest as identifiers,
    so a record cannot name files outside the data directory.
  - **An install resumes from its record, and is abandoned only while it has replaced nothing.**
    - While staging, it resumes from the statement named or recorded, which must have the recorded digest.
    - From `prepared` on, the held copy is whole, so it needs neither the statement nor the tail. A statement named
      then must have the recorded digest, and its path is recorded.
    - The record is rewritten whenever a run differs from it, so the kept record names the statement as the last run
      named it.
    - `--abandon` abandons an install while staging. Its record is kept under a name that holds the time, since one
      copy's install may be abandoned more than once, and its staged files stay.
    - From `prepared` on, the restored database may be partly moved aside, so an install can only be finished.
    - A failure after the record exists reports why the import stopped, and what to do according to the record. So
      does a run that cannot go on with an install that an earlier run began. A failure before the record exists
      reports the refusal, with nothing changed but a recorded fork.
    - While the record exists, every host, inspection, backup, restore, fence and review step refuses with that
      guidance, and so does R1's `lisa restore`. A record that cannot be read refuses them all. The owner moves it
      aside only once the database is known to be whole.
  - **The deliveries and reminders are settled last** (plan §8 item 5, R2-DEC-29).
    - The settlement is refused until the inventory is confirmed and every copy in it is fenced and its tail
      imported. A copy may send or fire until its fence, and an installed tail brings its own outbox and reminders,
      withdrawing any settlement (R2-DEC-29). Only then does the restored Core hold every delivery and reminder that
      the settlement acts on.
    - `cancel_open` acts in the settlement's transaction:
      - It closes every delivery still open. One whose last attempt was submitting may have reached the provider, so
        it becomes outcome unknown and is never resent, as after an interrupted submission (D-26). Every other one is
        cancelled.
      - The attempt that a delivery in progress holds open is finished with the reason, and its lease is cleared, so
        no runtime treats it as in flight.
      - It suppresses every reminder due and not fired, scheduled or snoozed. One not yet due stays scheduled, since
        no copy could have fired it before its time.
      - Each change is audited as the local owner's, with a reason that names the restore and the settlement.
    - `resume_open` changes none of them, and R1's recovery after downtime (REM-04, D-26) handles them when the host
      starts. It records the owner's statement that no replaced copy could have sent them.
    - Either is audited as `core.recovery-settled`, with its counts.
  - **The release** signs the recovery head with the configured signing key. It says that the host serves again from
    its next start, and that admission stays closed until the owner opens it (R2-DEC-28's obligation).
  - **Inputs are checked before anything is read.**
    - A copy or restore ID is 22 base64url characters.
    - `request` and `attest` read the copy's ID as written, since one may begin with `-`, as `lisa core revoke` reads
      an installation's (R2-DEC-18).
    - A statement must lie outside the data directory.
    - `--abandon` with a statement is a usage error.
  - **The listing shows the fences of this copy's own ledger, consumed ones included.** An installed tail is the
    fenced copy's own database. A restored Core therefore lists the fence of each copy whose tail it installed,
    consumed by the restore that the tail settled. `recovery-tests-01` found this: its test expected no fence.
- **Rejected.**
  - Routes for the review on a running host: a held host is evidence-only (R2-DEC-28), and an install replaces the
    database it holds open.
  - Installing a tail without a record, or by copying over the restored database: a stop between the move and the
    rename would leave no database and no guidance.
  - Abandoning an install once its held copy is whole.
  - Deleting anything. The restored database, staged and interrupted copies and records are moved aside and kept.
  - Settling before every fence, or applying the settlement when the host starts. A copy may still send, and the
    release already requires the settlement, so no runtime gate is needed (R2-DEC-29).
  - Cancelling a delivery whose attempt was submitting: it may have been sent.
  - Moving requests, tails and statements over a network.
- **Recorded limitations.**
  - Every step needs the host stopped, admission included.
  - `LisaHost`'s step enforces the settlement's precondition: a confirmed inventory and every copy fenced. The
    ledger's `settleDeliveries` (R2-DEC-29) records a settlement whenever a restore holds, so another caller of the
    ledger could settle earlier. M3e3b's commands are its only production caller.
  - `resume_open` leaves every open delivery and every due reminder to R1's recovery after downtime, which may send
    or fire them when the host starts. Nothing verifies the owner's statement that no replaced copy sent them.
  - The owner decides which copies the inventory names. A copy the owner does not name is never fenced: §6's
    inventory is the owner's confirmation.
  - The tests resumed installs from records written as a stopped run leaves them, not by stopping a process during
    an install. Their crash safety rests on renames and directory syncs, as the restore's does (R2-DEC-28).
  - Everything ran on Linux, with synthetic data. No Apple platform built or ran the commands.
- **Obligations on later milestones.**
  - M3e5: identity review, the devices' recovery routes and the replay manifest's entries.
  - Later: the owner's disposition of gaps and forks that can never close (R2-DEC-29).
  - M3h: harness cases and matrix rows for the review and its commands.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, through
  the `lisa` executable of the debug build and the host functions beneath it, over data directories that the
  production host and restore wrote. The install's stopped runs are records that the tests wrote in the documented
  format. No Apple platform, physical device or external network took part.
  - The sources built without warnings (logs 1936, 1939, 1940), and lint was clean once three long lines and an
    indentation were fixed (logs 1937, 1938, 1941). Before the first test run, a review found that a run which could
    not go on with an install an earlier run began, for example because the recorded statement was gone, reported
    the failure without what to do next. It now reports why the import stopped and the record's guidance (build
    1940).
  - `recovery-tests-01/` (logs 1942–1943): 21 tests in 4 suites, built without warnings. Eighteen passed. Three
    failed by faults of the tests:
    - the restored Core lists the consumed fence of the copy whose tail it installed, which the end-to-end test
      expected to find no fence, and the settlement test read as the review's last line;
    - a host's open or a step that a fence refused closes a connection that changed nothing, and SQLite then removes
      the empty log and shared memory that an earlier reader left. The test's comparison of the data directory counted
      that as a change.
  - `recovery-tests-02/` expects the consumed fence, reads the outstanding line by its prefix and accepts an empty
    log and shared memory that go. It adds an install recorded as installed whose database does not hold it, and data
    directories without a Core dataset or a database. It did not build: a test that opens an R1 database lacked an
    import (log 1944).
  - Writing its next tests found that an install recorded as installed, and named with its statement at another
    path, kept the old path in its record. The record is now rewritten whenever a run differs from it (build 1945
    without warnings, lint clean in log 1946).
  - `recovery-tests-03/` (logs 1947–1948) adds the import and tests of:
    - an install recorded as prepared or installed and named with its statement at another path;
    - records of another format, or whose names are not identifiers;
    - an abandonment that stopped before it kept its record, then abandoned again or finished.

    26 tests in 4 suites passed, built without warnings.
  - Mutation checks: `mutations-39/`, 38 mutations against `recovery-tests-03/` (logs 1950–1987, driver output
    `logs/1950-1987-mutations-39-driver.txt`). Each built the `lisa` executable and the suite with its change and ran
    the whole suite. They cover:
    - the settlement's precondition, `resume_open` and its audit (4);
    - the staged install and its record (17): the move aside of an earlier staged copy, the check of the statement's
      digest, the guidance of a run that stopped, abandonment and its kept record, the check that the database holds
      the install, the reported resumption, a prefix's settlement, the install's check of the held copy, the
      record's format and identifiers, the statement named at another path, and the record's rewrite;
    - the refusals of a restore and of every check for an unfinished restore while an install has not finished, and a
      fenced copy's refusal in a host's open and in the review (4);
    - the steps' refusal of a path inside the data directory, the listing's fences and the check for a Core dataset
      (4);
    - what `cancel_open` does to R1's deliveries and reminders (7);
    - the command line's settlement and its exit code while a host runs (2).

    Every one failed a test of the path it changed. Each log records its file restored with the digest it had before
    the run, and none reports a full disk. After the run, every source matched its digest from before it
    (`mutations-39/sources.txt`).

    Left unmutated:
    - the directory syncs of the staged install, whose crash safety no test exercises by stopping a process (above);
    - the name's fallback to the copy's ID, which an import never takes: the verification refuses a statement that
      settles no copy of the review.
  - To keep room, the build output of `recovery-tests-01/` and `recovery-tests-02/` was removed (log 1949), and the
    regression removed each suite's after its run (log 2033). Sources, run artifacts and logs stay.
  - Rebuilt on the final source (`regression-m3e3b/run.sh`, logs 1988–2033, driver log 2034):
    - lint was clean (log 1988), the build had no warnings (log 1989), and the R1 suite passed, 376 tests in 66
      suites (log 1990);
    - the harness gave 28 PASS, with its case list unchanged (logs 1991–1992, `harness-23/`);
    - the latest copies of the twenty M3 scratch suites built without warnings and passed, 607 tests in all:
      `recovery-tests-03/` (26 tests), `review-tests-06/` (36), `restore-tests-04/` (33), `held-tests-05/` (19),
      `host-core-tests-04/` (35), `core-backup-tests-06/` (45), `introduction-client-tests-06/` (34),
      `introduction-routes-tests-03/` (17), `introduction-tests-07/` (54), `enrollment-tests-08/` (29),
      `enrollment-client-tests-08/` (40), `core-invitations-tests-08/` (20), `enrollment-routes-tests-02/` (14),
      `ledger-tests-06/` (41), `router-tests-05/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33),
      `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/` (35);
    - `Package.resolved` had the same digest before and after.
- **Requirements:**
  - CORE-06 in part: the owner runs the review offline. Each copy is fenced at that copy for good, and its tail is
    imported: installed through a staged install with its record, or settled. The restore is released with its epoch
    confirmed, and admission opens only on the owner's command. The devices' recovery routes follow in M3e5.
  - R2-L29 in part: the owner's settlement closes the deliveries and reminders that a replaced copy may have sent or
    fired, as outcome unknown where an attempt was submitting, or leaves them to R1's recovery on the owner's
    statement. A held host sends and fires nothing (R2-DEC-28), and the release requires the settlement.

## R2-DEC-31 — M3e4a: Core's evidence journal, kept off the data volume

- **Origin.**
  - Plan §6 asks Core to "maintain non-rewinding off-volume evidence of trust transitions, revocations, deletion
    guards, writer fences and submission history separately from ordinary backups", to "record its last verified cut
    and unknown tail", and to back up "a consistent SQLite cut ... and a signed manifest of ... related journal
    prefix". It also says that "a journal prefix or clean-shutdown marker cannot close a missing tail". R2-D12 asks
    that a restore never replay uncertain emails, calls or notification submissions blindly.
  - R2-DEC-26 left M3e4 the journal's last verified cut, "in a new manifest format where the manifest must carry it",
    and recorded that a backup's verification "cannot tell whether Core's history went further after the cut. That is
    the fence's and the journal's".
  - `notes/m3e4-design.md` sets out the journal and splits it in two: M3e4a, the journal itself (this decision), and
    M3e4b, the journal at restore (R2-DEC-32). Its last section records what changed while M3e4a was implemented and
    tested.
  - These choices were made on 25 and 26 December 2026. None changes the architecture or a dependency.
    - Schema 13 adds `ledger_journal`, the ledger's record of its journal.
    - `LisaCoreLedger` gains `CoreJournal.swift` (the format: `JournalID`, `CoreJournalCut`, `CoreJournalReference`,
      `CoreJournalStart`, `CoreJournalSubmission`, `CoreJournalEvent`, `CoreJournalEntryBody`,
      `SignedCoreJournalEntry`, `CoreJournalDirectory`, `CoreJournal.verify`, `CoreJournalError`) and
      `LedgerJournal.swift` (the ledger's record, open, append, containment, the offline append and the replacement).
      `CoreBackup` writes and reads format `lisa-core-backup-2`, which names the journal prefix.
    - `LisaPorts` gains `SubmissionWitness`, which `DeliveryOutbox` asks before it marks a live attempt submitting.
    - `LisaStorage.observeLedgerCommits` lets the host's keeper append after every commit of the ledger while the host
      serves.
    - `LisaConfig` reads `core.journalDirectory` and `core.journalOnDataVolume`.
    - `LisaHost` gains `HostCoreJournal.swift`: the placement check, the keeper, the held ledger's check,
      `verifyCoreJournal` and `startCoreJournal`. The fence and the last release append offline; backups, restores
      and status name the journal.
    - `LisaCLI` gains `lisa core journal verify` and `lisa core journal start --replacing`, and journal lines in
      `lisa core status`, `lisa core backup` and `lisa core verify-backup`.
  - `docs/OPERATIONS.md` ("Core's evidence journal") describes the configuration and commands.
    `docs/SYNC-PROTOCOL.md` ("Core's evidence journal (M3e4a)") states the format and the rules.
- **Decided.**
  - **The journal is evidence, never authority.** It records Core's facts as Core commits them, and releases nothing.
    The cut of its last entry is its last verified cut, and whatever Core committed after it is the journal's unknown
    tail: no entry closes it. M3e4a uses the journal to refuse; M3e4b uses it at a restore.
  - **It is kept apart from the data.**
    - The directory must lie outside the data directory, which must not lie inside it.
    - It must be a directory owned by the user Lisa runs as and writable by no other user.
    - It must lie on another file system than the data directory (`st_dev`), unless the owner sets
      `core.journalOnDataVolume`, and status says which.

    It is checked at every start, and by every owner step that appends. Before every append while a host runs, it
    must still be the directory Core started with, by device and inode, so the empty mount point of a volume no longer
    mounted is never written.
  - **It does not rewind.**
    - An entry is published by a hard link from a synced staged file, which fails when the name exists, so no crash or
      second writer replaces an entry.
    - Entries are chained by digest, and each is signed by Core's current key.
    - The ledger records the last entry it published, and Core does not start with a journal that does not end
      exactly there. A journal that lost entries, holds another journal, or went on without this database is
      refused, with what the owner can do.
  - **The facts are derived from the ledger's own tables**, after the last entry's cut: signing keys and epochs by
    count, recovery heads and fences by ordinal, roster versions by version, tombstones by position, and restores by
    count. Facts committed while no append ran, by an owner's step, before a crash or while the journal could not be
    written, are therefore appended later, and none can be missed by a writer of a fact that forgot to record it.
    - Signer events come first, so an entry carries the statement of the key that signs it.
    - An append that needs several entries gives all but the last the earlier cut, so one that stops halfway derives
      the same facts again. A fact may then appear twice, which is harmless.
    - Coverage is not journaled. Its rows change in place as scopes are verified and released, so no marker that
      only grows can follow them. A release is journaled by what it commits: the epoch it confirms, a roster and the
      recovery head.
  - **An entry is recorded before it is published.** It is recorded as pending, with its digest, in the transaction
    that signs it, while the record still ends where the append began and Core still signs with the key read. Before
    every append and at a start, a pending entry is settled. It is adopted, once the directory is synced, when the
    journal holds it. It is forgotten when the journal holds nothing under its sequence. It is another writer's when
    the journal holds another entry there.
  - **When Core appends.**
    - At a start, after the checks, and before Core publishes anything.
    - While the host runs: in every runtime cycle, at a clean stop and, while it serves its API, after every commit of
      the ledger, one append at a time.
    - An append without events publishes nothing, except at a clean stop, which appends the cut alone when it moved.
      The journal does not grow with every commit.
    - A failed append is reported in the cycle and in Core's status, and retried. A start refuses instead.
  - **Another writer's entry closes Core.** When a publication finds its sequence taken, Core closes admission and
    records the security event `journal_foreign_entry` in one transaction. It then appends and witnesses nothing more,
    so no live delivery is submitted, and the next start refuses, naming the entry.
  - **Every live delivery attempt is witnessed before it is submitted.** `DeliveryOutbox` asks the host's
    `SubmissionWitness` before it marks an attempt submitting.
    - One that cannot be witnessed waits 60 seconds, its attempt not counted, so nothing leaves unwitnessed.
    - Dry-run deliveries are not witnessed.
    - The event holds the delivery, the attempt, the channel and a digest of the payload key, never the content.
  - **The journal is optional until it begins.** Without a directory and without a record, Core keeps none. A host
    with a directory configured begins one at its first start, in a directory that holds no entry. From then on Core
    does not start without its directory.
  - **A held ledger writes nothing to its journal**, since how the journal goes on is for the review to settle.
    - A host checks the journal without writing, and status shows what would keep Core from starting with it.
    - `lisa core fence` appends the fence at the copy before its tail is written, so the tail's manifest names the
      entry that records the fence: the copy's signed final journal position.
    - The last `lisa core recovery release` appends what the review committed.
    - Neither step fails for the journal. What it could not append is reported and appended by the next start.
  - **The owner begins a new journal** with `lisa core journal start --replacing`, while no host runs, when the
    journal was lost or holds entries this Core did not write.
    - The configured directory must hold no entry.
    - In one transaction the ledger records a new journal, naming the old one with the last sequence and digest it
      published there, and the security event `journal_replaced`. The new journal's first entry, whose `start` names
      the old journal, is then published with Core's current key.
    - It is refused while a restore holds the ledger, at a fenced copy, and before Core keeps any journal.
    - The old journal is neither read nor changed, and stays evidence.
  - **Backups name the journal prefix** (R2-DEC-26's obligation). A ledger that keeps a journal writes manifest format
    `lisa-core-backup-2`, whose `journal` names the journal, the last sequence the ledger recorded publishing there,
    and above 0 that entry's digest and cut position. Without a record it writes format 1. Each format must have, or
    must lack, `journal`, and verification compares it with the backup database's record. A backup stays read-only
    and appends nothing.
  - **Verification starts from Core's signing-key history**, which the data directory's ledger holds. A key that a
    continuity statement in the journal introduces counts only when the statement verifies from a key already known.
    `lisa core journal verify` also compares the journal with the ledger's record, and exits 1 when Core would not
    start with it.
- **Rejected.**
  - An entry for every commit. The journal would grow with every task and operation; the cut alone is appended at a
    clean stop.
  - Recording each fact where the ledger commits it. An owner's offline step, a crash or a journal that could not be
    written would lose facts; derivation from the tables is complete by construction.
  - Renaming a staged entry into place, which replaces a name that exists. A link does not.
  - Adopting an entry this ledger did not publish, or starting on a journal that does not end where the ledger
    recorded.
  - Accepting a directory on the data directory's volume without the owner's explicit setting.
  - Writing to the journal while a restore holds Core.
  - Failing a fence or a release because the journal could not be appended. Each is recorded before the append, so a
    fence would stop before its tail is written, and a release that took effect would report a failure. The next
    start appends what is missing.
  - An actor for the keeper. The runtime cycle and the clean stop are synchronous and the witness is asynchronous; a
    lock held for each append serializes all three without suspending inside a transaction of the ledger.
  - Content in the journal: entries hold identifiers, positions and digests only.
- **Recorded limitations.**
  - Another writer's entry is found at Core's next publication, since an append without events publishes nothing.
    A copy that writes the journal while this Core has nothing to append is found at this Core's next fact or witness,
    or at its next start.
  - Until M3e4b, a restore does not read the journal. A released Core whose journal went on after the backup starts
    only when the review installed a tail that continues the journal; otherwise the owner begins a new journal, and
    nothing checks what the old journal witnessed after the backup against the installed history. Witnessed
    submissions do not change the settlement of a restore's deliveries yet.
  - The journal is never pruned.
  - Verification needs the data directory's key history; there is no verification from an independent anchor alone.
  - The tests put every journal directory on the data directory's volume, as every folder of this machine's checkout
    lies on one volume, and the hosts accept it in their configuration. A journal on another volume was not
    exercised. A volume no longer mounted was simulated by moving the directory away and leaving an empty one.
  - The durability of entries rests on syncing the staged file and the directory. No test stops a process or the
    machine during a publication.
  - The witness was exercised with live local notifications, through a recording notification center standing in for
    the platform's. Email and calls take the same path, but no live provider took part.
  - Everything ran on Linux, with synthetic data. No Apple platform built or ran the journal.
- **Obligations on later milestones.**
  - M3e4b (R2-DEC-32), the journal at restore:
    - the restore reads and verifies the configured journal, finds the backup's prefix in it and records the
      witnessed tail after the cut, then makes the restored ledger the journal's writer;
    - the release requires the installed history to hold every fact witnessed after the cut;
    - a witnessed submission settles as outcome unknown under either settlement;
    - the review's listing shows the witness.
  - M8: refusing regenerated deliveries whose payload a witness names (plan §8 item 5).
  - M3h: harness cases and matrix rows for the journal and its commands.
  - Later: pruning, and verification from an independent anchor.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, through
  the production ledger and host and the `lisa` executable of the debug build. Every journal directory lay on the data
  directory's volume, which the hosts accepted in their configuration. No Apple platform, physical device, live
  provider or external network took part.
  - The sources built (logs 2037–2042, 2045, 2047). The first build with the host's keeper warned of an `as` test that
    always held, which was fixed (logs 2038, 2039). Lint was clean once eight long lines and two line breaks were
    fixed (logs 2043, 2044). The R1 suite passed before the first scratch suite was built (log 2046).
  - `journal-tests-01/` did not build: a test called the asynchronous `createTasks` without `await` (log 2048).
  - `journal-tests-02/` (logs 2050–2051): 30 tests in 6 suites, built without warnings. 29 passed. One failed by a
    fault of the test: it expected the local delivery's payload to name the task's reminder, but a reminder fires a
    notification, and the delivery names that notification.
  - `journal-tests-03/` (logs 2053–2054) expects the notification's key. Its 30 tests in 6 suites passed, built
    without warnings.
  - Mutation checks: `mutations-40/`, 58 mutations against `journal-tests-03/` (logs 2055–2112, driver output
    `logs/2055-2112-mutations-40-driver.txt`). Each built the `lisa` executable and the suite with its change and ran
    the whole suite. They cover:
    - the entry's strict form, verification, and the directory's numbering and publication (10);
    - the facts derived since a cut (7), and the writer, the cut alone and entries split at 128 events (5);
    - the pending entry (2), the checks at a start and before an append (4), and the owner's new journal and
      containment (4);
    - the directory's placement and identity (6);
    - the keeper: another writer's entry, containment, the clean stop, a closed keeper, the witness's event, a held
      Core, an unconfigured directory, the cycle's append and the run loop (9);
    - the witness of live deliveries (3), backup format 2 (4), the appends of a fence and of the last release (2),
      and the command line's exits (2).

    55 failed a test of the path they changed. Three survived:
    - j07 admitted a continuity statement without checking the old key's signature (log 2061): no test forged a
      statement inside an entry that the new key signed;
    - j42 let a closed keeper append (log 2096): no test appended after a host closed;
    - j47 no longer ran the appender while the host serves (log 2101): no test waited for an append without a runtime
      cycle.

    Each log records its file restored with the digest it had before the run, and none reports a full disk. After the
    run, every source matched its digest from before it (`mutations-40/sources.txt`).
  - `journal-tests-04/` adds a test for each survivor. It did not build: the two host tests read a `dataset` that
    `CoreLedger` does not have (log 2114).
  - `journal-tests-05/` reads the dataset from the ledger's status. It built without warnings (log 2116). With the
    `lisa` executable rebuilt on the restored sources (log 2117), its 32 tests in 6 suites passed (log 2118).
  - `mutations-42/` ran the three survivors again, against `journal-tests-05/` (logs 2119–2121, driver output
    `logs/2119-2121-mutations-42-driver.txt`). Each failed the test added for it, and every source matched its digest
    afterwards. `mutations-41/`, written for `journal-tests-04/`, never ran.
  - To keep room, the build output of `journal-tests-01/` to `journal-tests-04/` was removed (logs 2049, 2052, 2113,
    2115), and the regression and its follow-ups removed each suite's after its run (logs 2169, 2179). Sources, run
    artifacts and logs stay.
  - Rebuilt on the final source (`regression-m3e4a/run.sh`, logs 2122–2169, driver log 2170):
    - lint was clean (log 2122), the build had no warnings (log 2123), and the R1 suite passed, 376 tests in 66
      suites (log 2124);
    - the harness gave 28 PASS, with its case list unchanged (logs 2125–2126, `harness-24/`);
    - seventeen of the twenty-one M3 scratch suites built without warnings and passed, 513 tests in all:
      `journal-tests-05/` (32 tests), `restore-tests-04/` (33), `host-core-tests-04/` (35),
      `introduction-client-tests-06/` (34), `introduction-routes-tests-03/` (17), `introduction-tests-07/` (54),
      `enrollment-tests-08/` (29), `enrollment-client-tests-08/` (40), `core-invitations-tests-08/` (20),
      `enrollment-routes-tests-02/` (14), `ledger-tests-06/` (41), `router-tests-05/` (18), `authority-tests-08/`
      (53), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `link-tests-10/` (19) and `core-admin-tests-08/`
      (35);
    - four built without warnings and failed in their tests' expectations alone. Three failed where M3e4a's intended
      changes, schema 13 and backup format 2, were expected to break them:
      - `review-tests-06/` (log 2132) failed `installedBackfill`: its copy of a database, taken back to schema 11 with
        only migration 12's additions dropped, still held migration 13's table, which migration 13 then could not
        create;
      - `held-tests-05/` (log 2136) failed its one expectation that schema 12 is the newest;
      - `core-backup-tests-06/` (log 2140) failed its two tests of a format this version does not read, which named
        `lisa-core-backup-2`.

      The fourth, `recovery-tests-03/` (log 2130), failed one test by a fault of its tests that M3e4a did not cause.
      The run's random restore ID began with `-` (`-lJWPioVBd6syeCJNLNQ7w`), and two tests pass the ID to
      `--restore` as a separate argument, which the command line reads as an option without its value (exit 64). The
      command's help says that such an ID is given as `--restore=-…`.
    - The new copies change only those expectations, and built without warnings and passed on the same source
      (`regression-m3e4a/followups.sh`, logs 2171–2178, removal log 2179, driver log 2180): `recovery-tests-04/` (26
      tests) gives every restore ID as `--restore=<id>`, `review-tests-07/` (36) also drops migration 13's table and
      index, `held-tests-06/` (19) expects schema 13, and `core-backup-tests-07/` (45) names `lisa-core-backup-3` and
      expects the refusal's new text. With them, the latest copies of the twenty-one suites passed 639 tests;
    - `Package.resolved` had the same digest before and after.
- **Requirements:**
  - CORE-06 in part: Core keeps non-rewinding evidence of its trust transitions, revocations, deletion guards, fences
    and restores off the data volume, records its last verified cut and refuses a journal it did not write to the
    end. Backups name the related journal prefix. Its use at a restore follows in M3e4b.
  - R2-L29 in part: every live submission is witnessed before it is made, and nothing is sent unwitnessed while Core
    keeps a journal. A restore's use of the witness follows in M3e4b.

## R2-DEC-32 — M3e4b: the evidence journal at a restore

- **Origin.**
  - Plan §6 asks a restore to "require authenticated continuity through the relevant terminal or independent proof
    settling that particular eligibility", says that "a new epoch, signed recovery head, old-key possession, elapsed
    time, operator stop or absence of reports cannot establish missing facts" and that "a journal prefix or
    clean-shutdown marker cannot close a missing tail", and asks for a separate review of outbound channels, "matching
    claims open at cut and possible later submissions". §8 item 5 asks to "preserve restore holds through regeneration
    and channel resume for prior possible submissions, incomplete journal tails". R2-D12 asks that a restore never
    replay uncertain emails, calls or notification submissions blindly.
  - R2-DEC-31 left M3e4b four obligations: the restore reads and verifies the configured journal, finds the backup's
    prefix in it, records the witnessed tail after the cut and makes the restored ledger the journal's writer; the
    release requires the installed history to hold every fact witnessed after the cut; a witnessed submission settles
    as outcome unknown under either settlement; and the review's listing shows the witness.
  - `notes/m3e4b-design.md` sets out the decisions. Its last section records what changed while they were implemented
    and tested.
  - These choices were made on 26 December 2026. None changes the architecture or a dependency.
    - Schema 14 adds `ledger_restore_witnesses` and `ledger_witnessed_events`, and `adopted_ms` to `ledger_journal`.
    - `LisaCoreLedger` gains `LedgerWitness.swift`: the witness, its reading before a restore holds anything, its
      record, the facts a history holds, the settlement's second reading, the release's check, the adoption at the last
      release and the replacement of a journal the restore did not read. `CoreRestore.swift` and `LedgerRestore.swift`
      record the witness with the hold. `LedgerReview.swift` lists what the history lacks, adds the witness to a
      release's basis, adopts or replaces in the last release's transaction and carries the witnesses into an installed
      tail. `LedgerJournal.swift` checks a held Core's journal against the witness, begins an adopted journal's next
      entry with a writer event, and replaces a journal that never began. `CoreJournal.swift` lets a verification
      visit each entry.
    - `LisaDelivery` gains the witnessed closure, `DeliveryOutbox.closeWitnessedForRecovery`.
    - `LisaHost`: the restore reads the journal before it records its intent, the settlement and the release read it
      again and the settlement closes the witnessed deliveries, and a held Core's journal problem has its own guidance.
    - `LisaCLI` gains `lisa core restore --unwitnessed`, and the witness's lines in `lisa core restore`,
      `lisa core recovery`, `settle-deliveries` and `release`.
  - `docs/OPERATIONS.md` ("Restoring with the evidence journal (R2)") describes the commands.
    `docs/SYNC-PROTOCOL.md` ("The evidence journal at a restore (M3e4b)") states the rules.
- **Decided.**
  - **The journal restricts and never releases.** What it witnessed after the backup's cut is evidence of what the
    dataset's writers committed and submitted then: identifiers and digests, never content. It cannot restore what it
    names. It shows what the restored history lacks, and what may have been sent.
  - **The restore reads the journal before it changes anything.** A backup of format 2 names its journal and prefix. A
    run that copies and holds the backup reads that journal in `core.journalDirectory` before it records its intent:
    - the directory is checked where it lies, as at a start;
    - every entry is verified from the backup's signing-key history, whose continuity statements in the journal
      introduce later keys, and must belong to the manifest's journal;
    - the journal must hold the prefix, the entry with its sequence and digest. Prefix 0 is read from the first entry.

    A directory that is not configured or cannot be used, holds no entry, ends before the prefix, holds another journal
    or another entry under the prefix refuses the restore, and nothing changes: no record, no database, no journal
    entry. Each refusal names `--unwitnessed`. A run that finishes a stopped restore does not read again.
  - **The witness is recorded with the hold**, in its own transaction, once the database's journal record is the
    manifest's prefix (schema 14):
    - its mode: `journal`, `unwitnessed` when the owner chose not to read, or `none` when the backup's ledger kept no
      journal, even with `--unwitnessed`;
    - the journal and the prefix; the head, the journal's last entry when the review last read it, with its digest,
      cut, time and writer incarnation; when it was read;
    - every event of the entries after the prefix, by entry and place, with its kind and canonical form.

    A restore that read the journal records the security event `journal_witnessed`. An installed tail carries the
    restored database's witnesses over with the rest of the review.
  - **The record stays at the prefix while held.** A backup of the held ledger then never names the witnessed tail as
    its own prefix, although the held history lacks its facts: a restore from that backup still asks for them.
  - **The history must hold every witnessed ledger fact before a release.** Facts are found by their fields: a roster
    version by version, epoch, position and digest; a revocation as that version records the member revoked from that
    position; a signing key by key ID from its position; a recovery head by ordinal, confirmation and digest; an epoch
    by ordinal, identifier, confirmation and start; a deletion by entity and tombstone operation and digest; a fence by
    the fenced copy's own record, or by the restore's record of the copy fenced with its tail at that position; a
    restore by identifier, manifest digest, source epoch and position, and reserved epoch. Starts, writers and
    submissions are not ledger facts. Each kind the history lacks gives one outstanding reason, naming the first and
    the count; the check runs while the restore holds scopes.
  - **The settlement reads the journal again.** It must be verified from the ledger's key history, be the journal the
    restore read and hold the head with its digest. The events after the head, which copies wrote until their fences,
    are recorded and the head moves, with `journal_witnessed`. Then, in the settlement's transaction, under either
    settlement and before `cancel_open` closes anything, every delivery the journal witnessed being submitted is
    settled:
    - one the database holds pending or in progress becomes outcome unknown and is never resent: the attempt it held
      open is finished with a reason naming the restore, its lease is cleared, and the change is audited as the local
      owner's;
    - one already closed stays as it is;
    - one the database does not hold, created after the backup, is counted.

    `resume_open` states that no copy could have sent the open deliveries; the journal's evidence overrides it for
    those it names.
  - **Once a settlement stands, the journal must not move.** Every copy in the inventory is fenced by then, so an entry
    after the head was written by a copy that the inventory does not name. The settlement and the release refuse it and
    record nothing, until the owner adds that copy, which withdraws the confirmation and the settlement.
  - **The release reads the journal again** and requires it to end at the head. When the ledger's record keeps that
    journal at or before the head, the journal must hold the record's entry with its digest. The basis adds "the
    history holding every fact the evidence journal witnessed after the cut, through entry N".
  - **The last release adopts the journal** when the installed record keeps it and ends before the head, in the
    release's transaction:
    - the record moves to the head, with its digest and writer, and keeps its cut, through which the journal holds the
      ledger's own facts. A ledger that published nothing there takes its genesis's cut, so that its next append
      journals every fact its tables hold;
    - `adopted_ms` notes the adoption and `journal_adopted` is recorded. The next entry begins with a writer event,
      even when the ledger's writer wrote the head, and that append clears the note.

    When the installed history published the head itself, a copy's tail installed after its fence, nothing is adopted
    and the release appends after it.
  - **An unwitnessed restore replaces the journal at the last release.** While held, the record stays as the restored
    history keeps it, or as an installed tail moves it, and the configured directory must hold no entry. The last
    release begins a new journal in place of the one the record keeps, naming it with the last sequence and digest the
    installed history published there, records `journal_replaced`, and appends the first entry in the configured
    directory. A new journal that could not begin there begins at the next start, in a directory that holds no entry.
    Replaced again before any entry, the newer journal names the journal the first one replaced.
  - **A held Core checks its journal without writing.** A journal its review read must hold the record's entry, with
    its digest, and end at the head; after an unwitnessed restore, the directory must hold no entry. Each problem comes
    with guidance for a held Core, since `--replacing` is refused while held.
  - **The commands show the witness.** `lisa core restore` prints the journal, the prefix and head, the events by kind,
    the witnessed submissions and a `not held:` line for each fact the history lacks; `lisa core recovery` lists the
    witness; `settle-deliveries` counts the witnessed deliveries; `release` names an adoption or a replacement.
- **Rejected.**
  - Adopting the journal's head at the restore. A backup of the held ledger would name the witnessed tail as its
    prefix, and a restore from it would never ask for the facts the held history lacks.
  - Replacing an unwitnessed restore's journal at the hold, as first implemented. An installed tail brings back the
    copy's record of the old journal, which lost the replacement, and the restored ledger would then continue a journal
    whose tail it never read.
  - Applying witnessed facts from the journal. It holds identifiers and digests, not content; a fenced copy's tail
    brings the facts.
  - Letting `resume_open` leave a witnessed submission open, or resending it.
  - Recording entries that follow the head once a settlement stands: they come from a copy outside the inventory.
  - Reading a journal that replaced the backup's: only the journal the manifest names is read.
  - A restore that silently goes on without a journal it cannot read. Restoring without it is the owner's explicit,
    recorded choice.
- **Recorded limitations.**
  - A witnessed fact that no fenced copy's tail brings keeps the restore held. The owner's disposition of gaps that
    can never close is not provided.
  - A witnessed submission whose delivery the restored database lacks is only counted. Refusing a regenerated delivery
    whose payload a witness names is M8's.
  - Only the backup's journal is read, never one that replaced it.
  - The tests put every journal directory on the data directory's volume, which the hosts accept in their
    configuration. Lost entries, another journal and a forked directory were made by copying entries and directories,
    and a volume no longer mounted by moving the directory away and leaving an empty one.
  - Witnessed submissions came from live local notifications through a recording notification center standing in for
    the platform's. No email, call or live provider took part.
  - Everything ran on Linux, with synthetic data. No Apple platform built or ran it.
  - The journal is still never pruned.
- **Obligations on later milestones.**
  - M3e5: devices' recovery routes and clients over the released restore.
  - M8: refusing regenerated deliveries whose payload a witness names (plan §8 item 5).
  - M3h: harness cases and matrix rows for the witness, `--unwitnessed`, the settlement's closure and the adoption.
  - Later: the owner's disposition of gaps that can never close, and pruning.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, through
  the production ledger, journal and host and the `lisa` executable of the debug build. Every journal directory lay on
  the data directory's volume, which the hosts accepted in their configuration. No Apple platform, physical device,
  live provider or external network took part.
  - The sources built without warnings (logs 2183, 2186, 2188, 2190, 2192, 2195). Lint found three line breaks in
    `LedgerWitness.swift` (log 2184) and one in `CoreRecoveryCommand.swift` (log 2193); each was fixed, and lint was
    clean after them (logs 2185, 2187, 2189, 2191, 2194).
  - `witness-tests-01/` (logs 2196–2197): 11 tests in 6 suites, built without warnings. Nine passed. Two failed by
    faults of the tests, each in its expectation of the entry a release appends after an installed tail:
    - a held host's start is a new writer incarnation, so that entry begins with its writer event;
    - a fence of an old Mac that journaled nothing, since the journal had moved past its record, is journaled by the
      release.
  - `witness-tests-02/` (logs 2199–2200) expects both. Its 11 tests in 6 suites passed, built without warnings.
  - Mutation checks: `mutations-43/`, 76 mutations against `witness-tests-02/` (driver log 2201, logs 2202–2277). Each
    built the suite and, where it drives the command line, the `lisa` executable with its change, and ran the tests
    named for it or the whole suite. They cover:
    - the restore's reading of the journal: its identity, anchor and prefix, an empty or lost journal, and the
      witnessed events (9);
    - what the history holds of each kind of fact: rosters, revocations, signers, heads, epochs, deletions, fences by
      either record, and restores (9);
    - the settlement's second reading (4), and the release's check, adoption and replacement (9);
    - a held Core's journal against the witness, the writer event after an adoption and a replacement that never
      began (9);
    - the review's outstanding facts, the release's basis, the adoption and replacement calls and the carried
      witnesses (8), the hold's record of the witness (1) and the verification's visit of each entry (1);
    - the witnessed closure of deliveries (7);
    - the host: the reading before the intent, `--unwitnessed`, the settlement's reading, closure and order, the
      release's reading and summary, and a held Core's guidance (11);
    - the command line's option and lines (8).

    50 failed a test. 26 survived: the reading's journal identity, anchor and anchor digest (w01, w02, w05); what the
    history holds of rosters, revocations, signers, heads, epochs, fences by either record, and restores (w13–w17,
    w19–w21); the release's record check (w29, j05); the adoption's cut, empty cut and time (w32–w34) and the writer
    event after it (j07); the witnessed closure's absent count, attempt in progress, lease and audit (d01, d03, d05,
    d06); the settlement's order (h07); and four lines of the command line (c05–c08). Each log records its file
    restored with the digest it had before the run.
  - Writing the command line's tests found a fault of the product: `lisa core restore` printed "witnessed
    submissions: 1 attempts of 1 deliveries". `CoreBackupText.witness` now uses the singular for one, and the
    sources built without warnings (log 2278).
  - `witness-tests-03/` adds six files of tests for the survivors (logs 2280–2281): 27 tests in 11 suites, built
    without warnings. 25 passed. Two failed by faults of the tests:
    - `facts` required an active member in a released roster, which names none, so none of its variants ran;
    - `emptyCut` created a task on a restored Core, which admission refuses after a restore until the owner opens it
      (R2-DEC-21). Its host's start also published a roster, since the restored Core's TLS leaf and export key
      differed from the original's, a fact the second restore's history would lack.
  - `witness-tests-04/` (logs 2282–2283) gives a copy of the released database one more roster version, signed by
    Core's key, with an active and a revoked member (`revocations`), and lets `emptyCut`'s restored Core present the
    original's TLS leaf and export key, only start and stop, and compare the release's entry with the facts the
    released tables hold. Its 28 tests in 11 suites passed, built without warnings.
  - `mutations-44/` ran the 26 survivors again, each against the tests written for it (driver log 2285, logs
    2286–2311): each failed them. A whole run of `witness-tests-04/` keeps about 108 MB of synthetic data, so the
    mutants ran the named tests. Afterwards every source matched its digest from before the run (log 2313), and `lisa`
    was rebuilt on the restored sources (log 2312).
  - To keep room, the build output of `witness-tests-01/` to `witness-tests-03/` was removed (logs 2198, 2279, 2284),
    and both regressions removed each suite's after its run (logs 2369, 2394). Sources, run artifacts and logs stay.
  - Rebuilt on the M3e4b source (`regression-m3e4b/run.sh`, logs 2314–2369, driver log 2370):
    - lint was clean (log 2314), the build had no warnings (log 2315), and the R1 suite passed, 376 tests in 66
      suites (log 2316);
    - the harness gave 28 PASS, with its case list unchanged (logs 2317–2318, `harness-25/`);
    - nineteen of the twenty-five suites built without warnings and passed: `witness-tests-04/` (28 tests),
      `host-core-tests-04/` (35), `core-backup-tests-07/` (45), `introduction-client-tests-06/` (34),
      `introduction-routes-tests-03/` (17), `introduction-tests-07/` (54), `enrollment-tests-08/` (29),
      `enrollment-client-tests-08/` (40), `core-invitations-tests-08/` (20), `enrollment-routes-tests-02/` (14),
      `ledger-tests-06/` (41), `router-tests-05/` (18), `authority-tests-08/` (53), `ledger-engine-tests-03/` (33),
      `tls-tests-02/` (6), `link-tests-10/` (19), `core-admin-tests-08/` (35), and the copies made before the run
      for M3e4b's intended changes, `journal-tests-06/` (32) and `held-tests-07/` (19);
    - three failed, as expected, in their expectations of those changes alone: `journal-tests-05/`'s `continues`
      (log 2322), `held-tests-06/`'s newest schema (log 2330) and `review-tests-07/`'s `installedBackfill`, which
      takes a database back to schema 11 (log 2326);
    - two failed in their expectations of the text alone, which M3e4b changes as intended: `lisa core recovery` lists
      the witness, and `lisa core restore` prints it ("evidence journal: the backup's ledger kept none, ..."),
      in `recovery-tests-04/`'s `endToEnd` (log 2324) and two tests of `restore-tests-04/` (log 2328);
    - one found a fault of the product: `review-tests-07/` and `review-tests-08/` failed `FenceTests`'s check that
      every step of the review refuses a fenced copy as fenced (logs 2326, 2368). The release read the review's
      witness before its transaction checked the fence, and so refused a fenced copy as held by no restore.
      `checkWitnessForRelease` now checks the fence first. The sources built without warnings and lint was clean
      (logs 2371, 2372).
  - Rebuilt on the final source (`regression-m3e4b-02/run.sh`, logs 2373–2394, driver log 2395): lint was clean,
    the build had no warnings, the R1 suite passed, 376 tests in 66 suites, and the harness gave 28 PASS with its case
    list unchanged (logs 2373–2377, `harness-26/`). The eight suites that restore, review, release or journal a Core
    built without warnings and passed, 254 tests: `witness-tests-04/` (28), `journal-tests-06/` (32),
    `recovery-tests-05/` (26), which expects the listing's line, `review-tests-08/` (36), `restore-tests-05/` (33),
    which expects the restore's line, `held-tests-07/` (19), `core-backup-tests-07/` (45) and `host-core-tests-04/`
    (35). The fourteen others never release a restore, the only step the fix changed; their passes stand from the first
    run. With them, the latest copies of the twenty-two suites passed 667 tests.
  - `Package.resolved` had the same digest before and after both runs.
- **Requirements:**
  - CORE-06 in part: a restore reads the off-volume evidence journal, holds Core until its history holds every fact the
    journal witnessed after the backup's cut, and continues the journal, or begins a new one naming it after a restore
    the owner chose to make without it.
  - R2-L29 in part: every delivery the journal witnessed being submitted after the cut is settled as outcome unknown
    and never resent, under either settlement.

## R2-DEC-33 — M3e5a: devices' recovery after a restore, in the ledger

- **Origin.**
  - Plan §6 asks a restore to "gather bounded signed device inventories, trust history, newer revocations, operations,
    assignments, prior receipts and fenced tails in quarantine", using "one-use challenges bound to purpose, epoch, run
    and body". It says that "unknown rotated keys require owner-mediated evidence and verified continuity" and asks to
    "reject ambiguous forks and rollback". It permits "protected evidence intake and authenticated recovery review
    while held", denies "inherited credential refresh, enrollment shortcuts and ordinary v1/v2 admission on uncertain
    authority", and says that "independent owner reauthorization establishes only the new identity rights granted".
    Authenticated history beyond every plausible fenced terminal "forces immediate transactional containment and
    renewed inventory before further admission". §10 F-03 has a device "challenge with the old key and attempt
    credential refresh" against a restored Core, and the owner "independently reauthorize an eligible identity".
  - R2-DEC-27 and R2-DEC-28 left M3e5 the recovery routes as the device API's exceptions while Core is held. R2-DEC-29
    left it the identity review, the devices' recovery routes, device-held evidence and the replay manifest's entries,
    and R2-DEC-32 the devices' recovery routes and clients over the released restore.
  - `notes/m3e5-design.md` sets out the decisions and splits M3e5 in three: M3e5a, the documents and the ledger,
    recorded here; M3e5b, the routes, the owner's command and the listing; M3e5c, the device's client. Its last two
    sections record what changed while M3e5a was implemented and tested.
  - These choices were made on 26 December 2026. None changes the architecture or a dependency.
    - `LisaSyncProtocol` gains `RecoveryTransport.swift`, with the six recovery documents, and four signing purposes.
      `RestoreKind` moves there from `LisaCoreLedger`, since devices name a recovery run by it; `RestoreID` stays the
      ledger's alias.
    - Schema 15 ("R2 device recovery") adds `ledger_recovery_challenges`, `ledger_device_evidence`,
      `ledger_device_facts`, `ledger_evidence_revocations`, `ledger_containments`, `ledger_reauthorizations`,
      `ledger_credential_replacements` and `ledger_retired_credentials`.
    - `LisaCoreLedger` gains `LedgerDeviceRecovery.swift`: challenges, evidence and its facts, containment, the
      identity review, reauthorization, the credential's replacement, and the evidence an installed tail carries.
      `LedgerReview.swift` adds the evidence to the review and its reasons, checks the installed run's evidence at
      every release and names it in the basis, carries it at an install, and refuses to open admission while Core is
      contained. `LedgerRestore.swift` drops the challenges when a review closes the ledger.
      `LedgerAuthentication.swift` refuses a replaced verifier as retired and an installation that a reported roster
      revoked, and keeps a retired verifier from being registered again. `CoreLedger.swift` adds the challenge's
      lifetime to the settings and `contained` to the status. `CoreLedgerInspection.swift` reads the evidence and the
      identity review.
  - `docs/SYNC-PROTOCOL.md` ("Devices' recovery after a restore (M3e5a)") states the rules.
- **Decided.**
  - **The recovery run is the restore that installed the database**, and its epoch is the one that restore reserved,
    which its release confirms. A Core that no restore installed has no recovery, and refuses every recovery request.
  - **A retired credential proves nothing.** A recovery request authenticates with the TLS client leaf that Core's
    current roster binds, unexpired, to an active installation, as a member's request does (M3c1). Evidence and
    credential requests are also signed with that installation's current roster signing key over a challenge.
  - **Challenges are one-use and bound, not signed.**
    - A challenge names its purpose, `evidence` or `credential`, the dataset, the installation, the run, the run's
      epoch and its expiry, two minutes by default. A request must name the same, and spends it with its own digest.
    - A held Core signs nothing, and the device reached it over TLS with Core's key pinned: the device's signature over
      the challenge's nonce binds the request.
    - At most four unused live challenges exist per installation and purpose. A `credential` challenge waits for the
      release.
    - Once released, a challenge carries Core's current trust update, which the device verifies before it replaces its
      credential. While held, the restored roster is no current authority, and none is served.
    - Expired challenges are forgotten one further lifetime later, so that a late request learns that its challenge
      expired. A review that closes the ledger, at a restore or an installed tail, drops them all.
  - **Evidence is quarantined.** A report holds the trust update the device verified last, at most 256 of Core's
    receipts and at most 256 operations the device may have submitted without one. Core keeps its exact bytes and the
    facts it verified, and changes nothing else, except revocations. An installation reports at most four times for a
    run; an identical report answers again from the record.
  - **Authenticity comes from Core's own key history.** A roster or a receipt counts when it is the dataset's and its
    signature verifies with a key valid at its position: a key the ledger's key history holds, or one that the
    report's continuity statements introduce from such a key, with both of a statement's signatures verified. A
    rotation that a statement records ends the old key's validity at its position. A roster's own key history must
    also name its signer at its position. Anything else is recorded unverified and blocks nothing: unknown rotated
    keys need owner-mediated evidence.
  - **What a fact says is read against the history installed.** A roster is held when the history holds its version
    with its digest, a fork when the history holds the version with another digest, and beyond when it lacks the
    version. A receipt is held when the history decided its operation with the identical receipt body, a fork when it
    decided it otherwise, and beyond when it did not decide it. The operations a device may have submitted are its own
    unsigned claim: they are counted against the history's decisions and never block.
  - **Revocations apply at once.** An authentic roster that shows an installation revoked, where the current roster
    does not, is recorded. From then on the recovery routes and member authentication refuse that installation as
    revoked, and the owner cannot reauthorize it.
  - **Every release needs the history to hold every verified fact of the run's evidence**, whichever restore it
    releases, since the run's epoch is the one confirmed.
    - A fact beyond the cut waits for a fenced copy's tail that holds it. A fork never holds.
    - Each installation and kind of fact the history does not hold gives one outstanding reason, naming the first in
      the order the reports gave them, and the count. A fact reported again counts once.
    - An installed tail carries the reports, their facts and their revocations, keeping what it already holds.
    - The basis adds "the history holding every verified fact of the evidence N device(s) reported".
  - **Evidence after the release contains Core** when it has a fact the history does not hold. In the report's
    transaction, coverage becomes incomplete, admission closes, and the containment and `recovery_contained` are
    recorded. While it stands, the status says so, admission does not open and no credential is replaced.
  - **The owner reauthorizes each returning installation**, offline, once the run is released: an installation active
    in the current roster, revoked by no reported roster, holding a credential that a restore retired. It grants only
    the right to replace that credential. Reauthorizing again returns the record.
  - **A credential is replaced only after the device's evidence and the owner's reauthorization.**
    - The request comes over a `credential` challenge, once released and not contained, with a verifier registered
      nowhere, current or retired.
    - The replaced verifier stays recorded as retired, so that presenting it answers that a restore retired it and no
      enrollment registers it again.
    - The same verifier again answers the same; another is refused. The credential keeps its enrollment time and first
      sighting.
  - **The identity review** lists every installation of the current roster with its status, whether its credential is
    still retired, its reports, its reauthorization, its replacement and whether a reported roster revoked it, with
    the run's state and whether Core is contained.
- **Rejected.**
  - Signing challenges: a held Core signs nothing, and TLS with Core's pinned key already tells the device whom it
    asked.
  - Judging a reported roster by the trust evaluator's ordering rules: an older roster would pass for one the history
    holds. Only the exact version and digest count.
  - Letting the operations a device may have submitted block a release: they are unsigned, and a forged claim would
    hold Core for good.
  - Refreshing every active member's credential at the release: the plan requires the owner's independent
    reauthorization, and a forgotten device would return silently.
  - Reauthorizing while held: nothing could use it before the release, and an installed tail would have to carry it.
  - Replacing a credential without the device's evidence: a late device's history must be checked before it returns.
  - Forgetting a replaced verifier: it would read as unknown rather than retired, and could be enrolled again.
  - Checking only the released restore's evidence: a release of another restore confirms the installed run's epoch.
- **Recorded limitations.**
  - A device whose signing key or TLS leaf changed after the backup's cut cannot authenticate to the restored roster.
    Owner-mediated evidence for rotated device keys is not provided, and no device rotates its key or renews its leaf
    yet.
  - A device that never reaches Core reports nothing. It acts on its last verified trust until it learns of the
    recovery (M3e5c).
  - Assignments are not part of the evidence until M8 issues them.
  - Forks and containment have no resolution: a fork keeps its restore held, and containment stands, until the owner's
    disposition, which is later work.
  - The replay manifest stays empty: every confirmation follows a complete fenced chain and leaves nothing to replay.
  - The routes, the owner's command and the device's client are M3e5b's and M3e5c's. Every test drove the ledger
    directly, as they will.
  - Everything ran on Linux, with synthetic data. No Apple platform built or ran it.
- **Obligations on later milestones.**
  - M3e5b: the three recovery routes as the held gate's only exceptions in `CoreDeviceAPI`; the host's offline
    `lisa core recovery reauthorize`; the review's listing of the evidence and the identity review; the operations
    guide.
  - M3e5c: the device's recovery client in `LisaCoreLink`, and an enrolled device's recovery over TLS end to end.
  - M3h: harness cases and matrix rows for F-03's challenge, evidence, reauthorization and credential refresh.
  - Later: the owner's disposition of forks and containment, and owner-mediated evidence for rotated device keys.
  - When the volume has room (D-1): the ten latest copies the regression below could not build run on M3e5a's source
    or a later one, `restore-tests-05/` and the host's, the routes' and the clients' suites.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, through
  the production ledger. No Apple platform, physical device, live provider or external network took part.
  - The sources built without warnings (logs 2398, 2401). Lint found one line too long in `RecoveryTransport.swift`
    (log 2399); it was fixed, and lint was clean (log 2400). The R1 suite passed, 376 tests in 66 suites (log 2402).
  - `device-recovery-tests-01/` (logs 2403–2404): 34 tests in 7 suites, built without warnings. 32 passed. Two failed
    by faults of the tests:
    - `reportCap` expected a reason to name the least operation; the review names the first fact in the order the
      reports gave them;
    - `replace` expected the identity review in the order of admission; it lists the roster's order, by installation.
  - `device-recovery-tests-02/` (logs 2405–2406) corrects both and adds tests for checks the first copy did not reach:
    each purpose's own challenges, a challenge whose recorded restore or epoch is not the run's, the facts each carried
    report keeps, and `KeyTests.swift` on signatures, rosters' own key histories and continuity statements. Of its 39
    tests in 8 suites, built without warnings, 38 passed. `statements` failed a precondition of its own: it compared
    the foreign statement's position with the roster's, which lies before it, where the receipts' positions matter.
  - `device-recovery-tests-03/` (logs 2408–2409) corrects that precondition and adds tests for the bounds a rotation
    sets on both keys, a rotation the restored history records, one reason per installation, the identity review while
    held, revocations carried once, and a basis that counts devices. Its 43 tests in 8 suites passed, built without
    warnings.
  - Mutation checks: `mutations-45/`, 149 mutations against `device-recovery-tests-03/` (logs 2411–2559). Each built
    the suite with its change, which compiles the repository's sources, and ran the tests named for it. They cover:
    - challenges: their throttle, lifetime, spending, binding and forgetting (18);
    - the evidence report's retry, cap, record, containment, signature and binding, and the binding check (18);
    - the leaf and roster check of a recovery request (5);
    - the facts Core records, the keys it verifies them with and a roster's authenticity (19);
    - what each fact says of the history and the order of reports and facts (11), the review's reasons (5) and the
      identity review (7);
    - the owner's reauthorization (8), the replacement of a retired credential (15) and the evidence a tail install
      carries (6);
    - the review's device evidence and reasons, the carrying at an install, the release's check and basis, and
      admission while contained (10); challenges dropped when a review closes the ledger (1); the status's
      containment and the challenge lifetime's default (2);
    - authentication: a replaced verifier still retired, an evidence revocation, and a stored verifier against the
      retired ones (3);
    - the documents' validations, the evidence digest and a purpose's label (15), and schema 15's constraints (6).

    138 failed a test. 11 survived the tests named for them:
    - five that no test reached: the replacement's forgetting of expired challenges (c18), the cap's count by run
      (e04), the start of a key the restored history records (k07), the reauthorization's check of a revocation a
      device's evidence shows (z06), and challenges dropped when a review closes the ledger (x01), which the named
      test reached only through a tail that never held one;
    - six whose named test, `credentialRefusals`, reaches none of their paths, where `replace` checks each: a retry
      with another verifier (r03), the reauthorization and the evidence a replacement needs (r05, r06), the new
      verifier against the retired and the current ones (r07, r08), and a stored verifier against the retired ones
      (a03).

    Each log records its file restored with the digest it had before the run.
  - `device-recovery-tests-04/` (logs 2561–2562) adds tests for the first five:
    - a credential request one further lifetime after its challenge expired meets an unknown challenge;
    - four reports for an earlier restore leave the cap room for the run's own;
    - a receipt the new key signs before the rotation that the restored history records is unverified;
    - a revocation that a report after the release shows refuses the owner's reauthorization;
    - a hold of a restored database's backup, and an install of its tail, forget the challenges that database issued.

    Its 46 tests in 8 suites passed, built without warnings.
  - `mutations-46/` ran the 11 survivors again against `device-recovery-tests-04/` (logs 2563–2573): the five against
    the tests written for them and the six against `replace`. Each failed them, so all 149 mutants fail a test. Every
    file the two runs changed was restored with the digest it had before them, and those digests were the same
    before and after `device-recovery-tests-04/` ran.
  - To keep room, the build output of `device-recovery-tests-01/` to `device-recovery-tests-04/` was removed (logs
    2407, 2410, 2560, 2574). Sources, run artifacts and logs stay.
  - Rebuilt on the M3e5a source (`regression-m3e5a/run.sh`, logs 2575–2629). Its product files had the same digests
    before and after the run (log 2575), those in `notes/m3e5a-sources-final.sha256`:
    - lint was clean (log 2576), the build had no warnings (log 2577), the R1 suite passed, 376 tests in 66 suites
      (log 2578), and the harness gave 28 PASS with its case list unchanged (logs 2579–2580, `harness-27/`);
    - twelve suites built without warnings and passed, 362 tests: `recovery-tests-05/` (26), `held-tests-08/` (19),
      `review-tests-09/` (36), `witness-tests-04/` (28), `link-tests-10/` (19), `ledger-tests-06/` (41),
      `enrollment-tests-08/` (29), `router-tests-05/` (18), `introduction-tests-07/` (54), `authority-tests-08/`
      (53), `ledger-engine-tests-03/` (33) and `tls-tests-02/` (6). The copies made before the run for schema 15
      expect it: `held-tests-08/` as the newest schema, of which a hold empties only the challenges, and
      `review-tests-09/` in `installedBackfill`, which drops migration 15's tables to take a database back to schema
      11;
    - `device-recovery-tests-04/` (46) was not built again. It ran on the same source: the two files no mutation
      changed were last written before it was built, and the other eight had the digests of log 2575 in every log of
      both mutation runs, before and after it ran. With it, thirteen suites passed 408 tests on M3e5a's source;
    - with the volume short of room (D-1), the script's guard built none of the other twelve suites (logs 2589–2590,
      2603–2612, 2617–2628): `restore-tests-05/` (33), `journal-tests-06/` (32), `core-backup-tests-07/` (45) and
      `host-core-tests-04/` (35), last run on M3e4b's final source (`regression-m3e4b-02/`); `core-admin-tests-08/`
      (35), `core-invitations-tests-08/` (20), `enrollment-routes-tests-02/` (14), `introduction-routes-tests-03/`
      (17), `enrollment-client-tests-08/` (40) and `introduction-client-tests-06/` (34), last run on M3e4b's source
      (`regression-m3e4b/`); and the superseded copies `held-tests-07/` and `review-tests-08/`. M3e5a's change
      reaches the ten latest copies through the store, the protocol and the ledger. Their 305 tests passed on M3e4b's
      source and did not run on M3e5a's, so M3e5a is not verified in those suites;
    - the script removed each suite's build output after its run (log 2629); 1037 MB stayed free.
  - `Package.resolved` had the same digest before and after the run.
- **Requirements:**
  - CORE-06 in part: devices' evidence enters quarantine over one-use challenges bound to purpose, epoch, run and body;
    every release needs the history to hold each verified fact of it; evidence after the release contains Core.
  - TRUST-03 in part: a revocation that an authentic reported roster shows applies at once.

## R2-DEC-34 — M3e5b: devices' recovery routes and the owner's reauthorization

- **Origin.**
  - R2-DEC-33 left M3e5b "the three recovery routes as the held gate's only exceptions in `CoreDeviceAPI`; the host's
    offline `lisa core recovery reauthorize`; the review's listing of the evidence and the identity review; the
    operations guide". R2-DEC-27 had left M3e5 the recovery routes as the device API's exceptions while Core is held.
  - R2-DEC-10 and R2-DEC-14 asked M3e5 to carry or retire the devices' credentials and checkpoints across the new
    epoch. R2-DEC-33 retires and replaces credentials; checkpoints are decided here.
  - `notes/m3e5-design.md` ("M3e5b design") sets out the decisions. These choices were made on 26 December 2026. None
    changes the architecture or a dependency.
    - `LisaCoreAPI` gains `RecoveryRequests.swift`, the three routes. `CoreDeviceAPI.swift` answers them before the
      held gate and counts them in its bounds. `MemberRequests.swift` shares the client leaf's checks
      (`transportLeafDigest`) and names the routes in the log. `CoreAdministration.swift` and `LisaAPIContract`'s
      `CoreStatusDTO` carry `contained`.
    - `LisaHost` gains `reauthorizeCoreInstallation` and the devices' part of `coreRecoveryListing`
      (`HostCoreRecovery.swift`). `LisaCLI` gains `lisa core recovery reauthorize` and the devices in the listing
      (`CoreRecoveryCommand.swift`), and the containment line of `lisa core status` (`CoreCommand.swift`).
  - `docs/SYNC-PROTOCOL.md` ("Recovery routes and the owner's reauthorization (M3e5b)"), `docs/API.md` and
    `docs/OPERATIONS.md` ("Returning devices") state the rules.
- **Decided.**
  - **The recovery routes are the held gate's only exceptions.** `POST /v2/recovery/challenges`, `/v2/recovery/evidence`
    and `/v2/recovery/credential` are answered before the gate. Every other route keeps it: a member's, a candidate's,
    and a path Core does not serve, even beside the recovery routes. Whether a credential waits for the release stays
    the ledger's rule: a `credential` challenge or a credential request while held answers `temporarily_unavailable`
    with the hold's detail, logged at debug level as the gate's refusals are.
  - **The client leaf is judged as a member's, and no bearer is read.** The checks, a leaf present, within its
    validity with the allowed skew and holding a P-256 key, are one function shared with member authentication, whose
    order is unchanged: a member's credential is read first. The ledger then checks that Core's current roster binds
    the leaf to the installation the body names, and the signature.
  - **Method, leaf, body bound, query, then the ledger.** Nothing of the body is read before the leaf is judged, and a
    refused request spends no challenge. The bounds are 1 KiB, Core's control bound, the batch bound, so that a report
    of 256 receipts with the trust the device verified last fits, and 4 KiB.
  - **Refusals map as for members.** No code or status is new: `invalid_value` for a Core no restore installed and for
    the ledger's other invalid requests, `temporarily_unavailable` for the hold, `unauthenticated`, `revoked`,
    `forbidden`, `limit_exceeded`, and the challenge's `binding_mismatch`, `replayed`, `expired` and `throttled`.
  - **Containment is in the status.** `CoreStatusDTO.contained` is optional, so that a client still reads a host that
    does not report it, and `lisa core status` adds a line while it stands.
  - **The owner's reauthorization is offline**, under the data directory's lock while no host runs, as the rest of the
    review is: `lisa core recovery reauthorize <installation>`, the ID read as written, as `lisa core revoke` reads it.
    The hold and a revocation are refused in the owner's words; a revoked installation's device must enroll again.
  - **The listing shows the devices** of the restore that installed the database, with the review: the identity
    review, in the roster's order, which is by installation ID; each report's facts by state; and whether Core is
    contained. A roster that holds no device is said to.
  - **A held Core serves devices only to take their evidence.** R2-DEC-27 recorded that a held Core serves no device,
    which was true until these routes. `lisa core status`, the operations guide and the comments of
    `CoreRecoveryDTO`, `CoreLedgerError.recoveryHeld` and `CoreLedger.isHeld` now say that it serves devices only to
    take their evidence. R2-DEC-27 stays as written, the record of M3e2a.
  - **Checkpoints are carried.** A restore leaves the devices' checkpoints as they were. Each names its epoch, a report
    in the new epoch replaces it, and `lisa core devices` reads only the current epoch's, so a returning device shows
    no checkpoint until it reports one.
- **Rejected.**
  - Reading the retired bearer on a recovery route, even as a hint: it proves nothing.
  - Refusing a `credential` challenge at the route while held: the ledger refuses it already, and one rule in one place
    holds for the routes and for a direct caller alike.
  - Retiring checkpoints at a restore: nothing reads an earlier epoch's, and the device replaces its own when it
    reports.
  - Reauthorizing through the owner's administration over HTTP: the review is offline, and reauthorization is part of
    it.
  - New error codes for the recovery routes: the members' codes already tell a device what to do next.
- **Recorded limitations.**
  - A held host serves the recovery routes on its device listener, but no device asks yet: the client is M3e5c's.
  - Containment has no disposition yet (R2-DEC-33).
  - Everything ran on Linux, with synthetic data. No Apple platform built or ran it.
- **Obligations on later milestones.**
  - M3e5c: the device's recovery client in `LisaCoreLink`, and an enrolled device's recovery over TLS end to end
    through these routes, on a held and then a released host.
  - M3h: harness cases and matrix rows for F-03.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, through
  the production ledger and API. No Apple platform, physical device, live provider or external network took part.
  - The sources built without warnings (logs 2633, 2636). Lint found one line too long in `CoreRecoveryCommand.swift`
    (log 2634); it was fixed, and lint was clean (log 2635). The R1 suite passed, 376 tests in 66 suites (log 2637).
    The owner harness passed its 28 cases with its case list unchanged (logs 2638–2639, `harness-28/`).
  - `recovery-routes-tests-01/` (logs 2640–2641; build output removed, log 2642): 3 tests in 1 suite, built without
    warnings, all passed, over real held and released databases:
    - while held, an evidence challenge without trust and a report recorded, then answered again from the record;
      the credential's challenge and request refused as held; eight other paths, members' and candidates' routes and
      paths Core does not serve, refused as held before anything was read; no warning and no secret in the log;
    - after the release, a challenge carrying Core's trust; the replacement forbidden until the owner reauthorized
      the installation, then answered, and answered the same again; the new credential authenticating `/v2/health`
      and the replaced one refused as retired; a report after the release recorded without containment;
    - each route's method, the client leaf (none, not yet valid beyond the skew and at its edge, expired and at its
      last second, a key not P-256, a leaf bound to no installation or to another, an installation not in the
      roster), the three body bounds and one byte over each, the query, the order of those checks, the throttle and
      its expiry, and the listener's bound;
    - a Core that no restore installed refusing both challenges, a report and a request, while serving its member.
  - `router-tests-05/` again (logs 2644–2645; build output removed, log 2646): its 18 tests in 4 suites, of the member
    routes and their authentication, passed on M3e5b's working tree, built without warnings, with the client leaf's
    checks now shared with the recovery routes (`transportLeafDigest`).
  - Once `.tmp/` had room again (D-1, answered by its alternative (b)), three changes were linted and built without
    warnings (logs 2650–2653): the listing says when no device is in Core's roster, a report's operations without a
    receipt take their plural, and the held wording (above). Every check below ran on these sources, whose digests
    `notes/m3e5b-working-tree-03.sha256` holds.
  - `recovery-tests-08/` (logs 2657–2658): 29 tests in 5 suites passed, built without warnings. Three new tests run
    through the `lisa` executable, the host's functions and a host served by its own network server, with curl as each
    device presenting its leaf over TLS:
    - a held host serves a device's recovery routes and refuses every other route; the owner's listing shows each
      installation and each report's facts; `reauthorize` is refused while held, recorded after the release and
      changes nothing again; the device then replaces its credential over TLS, the new credential authenticates it and
      the retired one is refused;
    - a report after the release that shows history Core lacks contains Core, which the status shows offline, as JSON
      and through the owner's transport, as the listing and admission's refusal do;
    - every refusal of `reauthorize`, with code 4 while a host runs.

    Its earlier copies did not pass: `recovery-tests-06/` did not build (log 2654: two array literals compared in an
    `#expect`), and `recovery-tests-07/` failed two new tests by a fault of theirs, which expected the members in the
    order of their admission where Core's roster orders them by installation ID (logs 2655–2656).
  - `recovery-routes-tests-01/` again (logs 2659–2660): its 3 tests passed on these sources.
  - Mutation checks. Each mutation ran against the tests named for it; one in `LisaHost` or `LisaCLI` built the `lisa`
    executable with it first. Every source was restored with its digest.
    - `mutations-47/` (logs 2661–2737): 75 mutations of the routes (16), the hold's exception (2), the route's name in
      the log (1), the status's containment (2), the host's listing and reauthorization (28) and the command line (26).
      66 failed their tests. The nine that survived reached paths no test reached: a roster a device reported beyond
      the history, receipts in conflict with it or unverified, and an installation that a reported roster revokes, in
      the host and in the listing's text (h11, h16, h19, h20, c04, c12, c13); the line of an installation revoked in
      Core's roster (c06); and the time a reauthorization records (h28). `lisa` was built again from the restored
      sources (log 2737). A run of the nine against the whole suite in the same folder was refused before it changed
      anything, since each one's copy of its source was still there (logs 2738, 2748).
    - `recovery-tests-10/` (logs 2751–2752) adds tests for them: 30 tests in 5 suites passed, built without warnings.
      In `evidenceStates` the original revokes a member after the backup; while Core is held, a device reports that
      roster, a receipt issued again with Core's key and one signed with a key Core never held; the listing, as text
      and as JSON, names the roster beyond the history, one receipt in conflict and one unverified, the review's
      reasons, and the member the reported roster revokes. `reauthorizeRefusals` also expects the line of the member
      revoked in Core's roster, and the time a reauthorization records between the times before and after it ran.
      `recovery-tests-09/` did not build (log 2749: it named `SoftwareP256SigningKey` without importing LisaCrypto),
      and log 2750 was not written.
    - `mutations-48/` (logs 2753–2772): the nine passed the whole of `recovery-tests-08/` (logs 2754–2762), and each
      failed the tests of `recovery-tests-10/` written for it, on those expectations (logs 2763–2771). So all 75
      mutations fail a test. `lisa` was built again from the restored sources (log 2772).
  - Rebuilt on these sources (`regression-m3e5b/run.sh`, logs 2773–2835). The 14 files had the same digests before and
    after the run, those of `notes/m3e5b-working-tree-03.sha256` (log 2773):
    - lint was clean (log 2774), the build had no warnings (log 2775), the R1 suite passed, 376 tests in 66 suites
      (log 2776), and the harness gave 28 PASS with its case list unchanged (logs 2777–2778, `harness-29/`);
    - 24 suites built without warnings and passed, 720 tests: `recovery-tests-10/` (30), `recovery-routes-tests-01/`
      (3), `router-tests-05/` (18), `held-tests-09/` (19), `device-recovery-tests-04/` (46), `host-core-tests-04/`
      (35), `core-admin-tests-08/` (35), `review-tests-09/` (36), `witness-tests-04/` (28), `restore-tests-05/` (33),
      `link-tests-10/` (19), `ledger-tests-06/` (41), `enrollment-tests-08/` (29), `introduction-tests-07/` (54),
      `authority-tests-08/` (53), `core-backup-tests-07/` (45), `journal-tests-06/` (32), `core-invitations-tests-08/`
      (20), `ledger-engine-tests-03/` (33), `tls-tests-02/` (6), `enrollment-routes-tests-02/` (14),
      `introduction-routes-tests-03/` (17), `enrollment-client-tests-08/` (40) and `introduction-client-tests-06/`
      (34). `held-tests-09/`, made before the run, expects the held wording;
    - among them the ten that M3e5a's regression could not build (R2-DEC-33), 305 tests, ran on this source, which
      holds M3e5a's: `restore-tests-05/`, `journal-tests-06/`, `core-backup-tests-07/`, `host-core-tests-04/`,
      `core-admin-tests-08/`, `core-invitations-tests-08/`, `enrollment-routes-tests-02/`,
      `introduction-routes-tests-03/`, `enrollment-client-tests-08/` and `introduction-client-tests-06/`;
    - four superseded copies built without warnings and failed in their intended expectations alone:
      `recovery-tests-05/`, 25 of 26, whose `endToEnd` counts the listing's lines without the devices' line (4
      issues); `held-tests-08/`, 18 of 19, which expects the held line to say that Core serves no device;
      `held-tests-07/`, 17 of 19, which expects that line and schema 14; and `review-tests-08/`, 35 of 36, whose
      `installedBackfill` takes a database back to schema 11 without dropping migration 15's tables, so that the
      migration to schema 15 then fails;
    - the script removed each suite's build output after its run (log 2835); 132,176 MB stayed free under `.tmp/`.
  - `Package.resolved` had the same digest before and after the run.
  - M3e5b is implemented and verified in its routes, the hold's exception, the host and the command line. No device
    client uses the routes yet: that is M3e5c's.
- **Requirements:**
  - CORE-06 in part: the recovery routes are the held gate's only exceptions, and a credential is replaced only after
    the release, the device's evidence and the owner's reauthorization.

## R2-DEC-35 — M3e5c: the device's recovery client

- **Origin.**
  - R2-DEC-33 and R2-DEC-34 left M3e5c "the device's recovery client in `LisaCoreLink`, and an enrolled device's
    recovery over TLS end to end through these routes, on a held and then a released host". R2-DEC-33 recorded that a
    device acts on its last verified trust until it learns of the recovery.
  - `notes/m3e5-design.md` ("M3e5c design", "M3e5c as implemented") sets out the decisions and what changed while
    they were implemented and tested. These choices were made on 26 December 2026. None changes the architecture or a
    dependency: `LisaCoreLink` already depended on `LisaSyncEngine`, `LisaTrust` and `LisaReplicaStore`.
    - `LisaCoreLink` gains `RecoveryRecords.swift` (`RecoveryVault`, `DeviceRecoveryRecord` and
      `EnrolledMembership.replacingCredential`), `RecoveryLink.swift` (`HTTPRecoveryLink`) and `DeviceRecovery.swift`
      (`DeviceRecovery`, `RecoveryPass`, `RecoveryProgress`, `RecoveryWait` and `DeviceRecoveryError`).
    - `LisaReplicaStore` gains two read queries in `ReplicaQueries.swift`, `newestReceipts(limit:)` and
      `possiblySubmitted(limit:)`.
  - `docs/SYNC-PROTOCOL.md` ("The device's recovery client (M3e5c)") states the rules, and `docs/OPERATIONS.md`
    ("Returning devices" and its step 8) what the owner does and sees.
- **Decided.**
  - **The client is an actor over the platform's parts,** as the enrollment client is (M3d4). The platform supplies
    the protected store, the transport, the engine and the roster signing key. Calls take turns, and a call while
    another runs is refused.
  - **Each step that must survive a crash is stored before the step that depends on it:** the exact report before it
    is first sent; the new credential before the first request that registers it; the membership with the new
    credential before the record marks the replacement. A new client over the same store continues where the last one
    stopped, and sends a stored report or credential again only unchanged.
  - **One store, two protocols.** `RecoveryVault` holds the membership, as `EnrollmentVault` does, and one recovery
    record. It is a protocol of its own, so that `EnrollmentVault`'s conformers are unchanged. Each call is one atomic
    step.
  - **The record keeps only what its stage needs:** the report until Core recorded it, then its digest; the credential
    until the membership holds it, then when Core replaced it. Its description and reflection show no secret.
  - **Every pass asks for an `evidence` challenge first,** even with a stored report: only the challenge says whether a
    restore holds Core, and names the run. A run that the record does not name starts a new record.
  - **The report** carries `lastTrust`, the exact update the engine acts under, the newest receipts the replica holds
    and the operations it sent without a decision, at most 256 of each. While it exceeds Core's control bound, the
    oldest eighth of the receipts is left out, then of the operations. `lastTrust` is checked against the engine's
    roster only when a report is built.
  - **Core's trust goes through the engine.** The released challenge's trust is installed only if the engine verifies
    it against the trust it holds. One that does not verify, or that leaves the engine on another epoch than the run's,
    ends the pass `untrusted` before a credential is stored. One that revokes the device ends the recovery, `revoked`.
    `RecoveryPass` carries the update the engine then acts under, for the caller to persist.
  - **Where a pass stops is a value:** `notRestored`, `held`, `awaitingOwner`, `recovered`, `revoked`, `waiting` (Core
    unreachable or its answer unusable, or Core busy, with its delay) or `refused` with Core's code. Errors are kept
    for inputs that do not belong: no membership, another installation's engine or key, stored records that do not
    belong together, a trust that does not verify, and Core's answers for another device, purpose, run, epoch or
    report.
  - **A finished record answers `recovered`** without a request.
  - **Core's TLS key across a restore.** A device accepts only a server key that the roster it holds pins, so a
    restored Core must present the key its backup's roster pins, or a next pin that roster carried. The operations
    guide says so.
- **Rejected.**
  - Checking `lastTrust` on every pass. A pass that installed Core's trust and then stopped, at a store that refused
    the credential or a lost answer, leaves the caller holding the older update, and every later pass would be
    refused. A later pass builds no report, since Core recorded one before any trust was installed.
  - Sending a stored report before any challenge: the device would not know whether Core is held, nor the run.
  - A separate error for a signer that is not the installation's current key: it is an input that does not belong, as
    another installation's engine is.
  - Extending `EnrollmentVault`: every conformer would have to change.
  - Keeping the oldest receipts when a report is trimmed: the newest say most about what Core lacks.
- **Recorded limitations.**
  - No path gives a returning device a new pin for Core's TLS key. A Core restored with another key reaches none of
    its devices.
  - While held, a device holding four unused challenges is told to come back later, for their two minutes
    (R2-DEC-33); the pass then waits with `coreBusy`.
  - Core decides a recovered device's operations only once the owner has opened admission after the release, the
    operations guide's seventh step. Until then Core refuses them as `temporarily_unavailable`, and they stay on the
    device without a decision.
  - The protected store on each platform, the scheduling of passes and the persistence of `RecoveryPass.trust` are the
    platform's (M5). The tests' store is in memory.
  - Everything ran on Linux, with synthetic data. No Apple platform built or ran it.
- **Obligations on later milestones.**
  - M3e6: a device whose signing key is lost signs no report or request; re-anchoring it is M3e6's.
  - M3h: harness cases and matrix rows for F-03.
  - M5: the Keychain store, the scheduling of passes, and persisting `RecoveryPass.trust`.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, through
  the production clients, ledger, host and API over real loopback TLS. No Apple platform, physical device, live
  provider or external network took part.
  - The sources built without warnings (log 2839), lint was clean (log 2840), the R1 suite passed, 376 tests in 66
    suites (log 2841), and the harness gave 28 PASS (logs 2842–2843, `harness-30/`). The four product files have the
    digests of `notes/m3e5c-working-tree-01.sha256`, unchanged since.
  - `recovery-client-tests-01/` to `-03/` did not build (logs 2844–2846): two tests named with a concatenation of
    literals, a missing import of `LisaCoreLedger`, and an expectation joining a throwing comparison with `&&`. Log
    2847 was not written.
  - `recovery-client-tests-04/` (logs 2848–2849) built without warnings; 8 of its 10 tests passed. Two failed by
    faults of their own: `endToEnd` synced after the release without the owner opening admission, and
    `credentialCrashPoints` read Core's trust through `/v2/trust` with the credential the restore had retired.
  - `recovery-client-tests-05/` (logs 2850–2851) opens admission after the release, as the owner does, and takes
    Core's trust from the recovery's challenge: its 10 tests in 3 suites passed, built without warnings.
  - Mutation checks. Each mutation ran against the whole suite, in `package` mode, since `lisa` links neither
    module. Every source was restored with its digest.
    - `mutations-49/` (logs 2852–2917): 64 mutations of `DeviceRecovery.swift` (40), `RecoveryRecords.swift` (12),
      `RecoveryLink.swift` (5) and `ReplicaQueries.swift` (7), against `recovery-client-tests-05/`. 46 failed a test.
      The 18 that survived reached paths no test reached: a challenge for another dataset, installation, purpose or
      epoch while held (d08, d10); a record of an earlier restore (d09); a released trust that revokes the device
      (d12) or is of another epoch (d40); a credential challenge or answer for another installation or run (d17,
      d18, d20); an answer that is not JSON (d27, l04) or whose status is not its code's (l03); refusals as expired
      (d28, d29); an answer naming another report (d30); and a replica holding several operations without an answer
      (d35, q05), one Core said waits (q03), or a decision without a receipt (q02).
    - `recovery-client-tests-06/` (logs 2918–2919) adds `AnswerTests.swift` and `QueryTests.swift` for them, and a
      world with as many unanswered tasks as a test asks: 17 tests in 5 suites passed, built without warnings.
    - `mutations-50/` (logs 2920–2939): the 18 ran again against the whole of `recovery-client-tests-06/`, and each
      failed the test written for it, and no other. So all 64 mutations fail a test.
  - Rebuilt on these sources (`regression-m3e5c/run.sh`, logs 2940–2997). The 7 files had the same digests before and
    after the run (log 2940), and the four product files' are those of `notes/m3e5c-working-tree-01.sha256`:
    - lint was clean (log 2941), the build had no warnings (log 2942), the R1 suite passed, 376 tests in 66 suites
      (log 2943), and the harness gave 28 PASS with its case list unchanged (logs 2944–2945, `harness-31/`);
    - 25 suites built without warnings and passed, 737 tests: `recovery-client-tests-06/` (17), `link-tests-10/`
      (19), `enrollment-client-tests-08/` (40), `introduction-client-tests-06/` (34), `ledger-engine-tests-03/` (33),
      `recovery-tests-10/` (30), `recovery-routes-tests-01/` (3), `device-recovery-tests-04/` (46),
      `router-tests-05/` (18), `held-tests-09/` (19), `host-core-tests-04/` (35), `core-admin-tests-08/` (35),
      `review-tests-09/` (36), `witness-tests-04/` (28), `restore-tests-05/` (33), `ledger-tests-06/` (41),
      `enrollment-tests-08/` (29), `introduction-tests-07/` (54), `authority-tests-08/` (53),
      `core-backup-tests-07/` (45), `journal-tests-06/` (32), `core-invitations-tests-08/` (20), `tls-tests-02/` (6),
      `enrollment-routes-tests-02/` (14) and `introduction-routes-tests-03/` (17);
    - the script removed each suite's build output after its run, and that of the superseded
      `recovery-client-tests-01/` to `-05/` (log 2996); 127,274 MB stayed free under `.tmp/`.
  - `Package.resolved` had the same digest before and after the run.
  - M3e5c is implemented and verified in its client, its records and the replica's queries, through the production
    ledger, host and API over loopback TLS, on Linux. The Keychain store, the scheduling of passes and the persisted
    trust are M5's.
- **Requirements:**
  - CORE-06 in part: a device reports its evidence while Core is held, once per run, and again byte for byte after a
    crash; its credential is replaced only after the release, Core's trust verified through its engine, and the
    owner's reauthorization.
  - TRUST-03 in part: Core's trust after a restore is installed only through the verified chain, and a roster that
    revokes the device ends its recovery.

## R2-DEC-36 — M3e6a: the re-anchor proof and a device's verification

- **Origin.**
  - Plan §6 "Lost signer": when Core's signing secret cannot be recovered, the owner re-anchors through a separate
    versioned `lisa-reanchor:2:` text. It names the target device, the dataset, the epoch, the new signing key and its
    full digest, the highest confirmed sequence, the exact confirmation digest, and the length and hash of a bounded
    signed continuity proof. The device verifies it offline against owner custody and its prior state before it
    installs it atomically. Pending edits and TLS checks are kept, no membership is granted and no leaf pin changes,
    and a new TLS key needs independent trusted TLS recovery. §4.5: "Signer loss follows §6, never a pairing bypass."
    §10 S-09/10: "Verify re-anchor refusal on wrong head, fingerprint or TLS key."
  - M1 fixed the text (`ReanchorStatement`, `OwnerText.swift`) without a consumer. `notes/m3e6-design.md` sets out
    M3e6's nine decisions and its three steps: M3e6a, the proof and a device's verification; M3e6b, the re-anchor at
    Core; M3e6c, the device's client. This record covers M3e6a, decided on 26 and 27 December 2026: the note's
    decisions 6 to 8. Decisions 1 to 5 and 9 are M3e6b's and are recorded with it.
  - R2-DEC-35 left M3e6 "a device whose signing key is lost signs no report or request; re-anchoring it is M3e6's".
    Plan §6's re-anchoring is for Core's lost signing key, which M3e6 implements. A device that lost its own signing key
    is a lost device under §4.5: the owner revokes it, and a reinstall enrolls with a new identity. No step of M3e6
    re-anchors a device's own key, and that obligation is read so.
  - No dependency or module changes. `LisaSyncProtocol` gains `Reanchor.swift` (`ReanchorBody`, `SignedReanchor`,
    `ReanchorProof` and `ReanchorStatement(device:proof:)`) and two purposes in `Purposes.swift`. `LisaTrust` gains
    `TrustReanchor.swift` (`TrustEvaluator.reanchor`). `SyncEngine.swift` gains `reanchorTrust(_:proof:)`, and
    `updateTrust` now installs through the same private step.
  - `docs/SYNC-PROTOCOL.md` ("Re-anchoring after a lost signing key (M3e6a)") states the rules, and `docs/SECURITY.md`
    ("Trust") the guarantee.
- **Decided.**
  - **The proof is Core's statement signed with the new key, with Core's trust at the re-anchor.** The statement
    (`ReanchorBody`, purpose `lisa-reanchor-v1`) names where the lost key's validity ends and the new key's begins, the
    epoch the old history ended in, the digests of the old history's last rosters, and the new key's first roster and
    the exact head of the confirmation. The trust update carries that roster and head, with the old history's newest
    eight continuity statements. A proof without the head, or whose parts disagree, is refused.
  - **The text's confirmation digest covers the head's exact signed bytes,** under a purpose of its own
    (`lisa-reanchor-confirmation-v1`). The owner's text thus pins the exact head, signature included.
  - **A proof names at most 1024 prior rosters,** as many as a device keeps under the standard policy. The largest
    proof decodes within a device's control bound. A device whose trust is older than the rosters named enrolls again
    (`staleTrust`).
  - **A device's prior state must lie inside the history the proof closes.** Its roster is no newer than the old
    history's last, and the proof names it. Every roster digest it verified that the proof names is the same. A device
    that verified a roster the re-anchored history lacks refuses, since that roster is a fork signed with the old key.
  - **The key history is the held one, closed and extended at one position.** The roster's last two keys close the
    lost key and open the text's key at the statement's position, without a gap, and it introduces no key without
    continuity. The lost key is one the device holds or reaches through the proof's continuity statements, which must
    be from the device's lineage.
  - **A re-anchor starts a new epoch.** Its head continues or supersedes the held epoch, and the new key signs the
    roster at a position within its validity.
  - **Origin, TLS pins and export key never change in a re-anchor.** A new TLS key needs independent trusted TLS
    recovery, which a re-anchor is not.
  - **Members and revocations follow `evaluate`'s rules.** A member disappears only when the device holds it revoked.
    No device identity changes, no key history is rewritten, and no revocation is undone.
  - **The text is per device and is checked first,** for the dataset and then the device. A device that already
    trusts the text's key answers `current`, so a text read again changes nothing.
  - **The engine re-anchors only an installation its held trust keeps active.** It installs at once, through the step
    `updateTrust` uses: the new trust, then the replica's revocation of each newly revoked origin. Pending local work
    stays, a refusal changes nothing, and the caller persists the trust, as for every update.
- **Rejected.**
  - A continuity statement signed by the new key alone. A device could not tell it from a key Core never held; the
    owner's text is the independent anchor.
  - Naming only the old history's last roster. A device that verified an earlier roster of a fork would not see it,
    so the proof names as many digests as a device keeps.
  - A digest of the head's body in the text. Two signatures over the same body would share it.
  - Accepting new TLS pins on the text's authority. The plan keeps TLS checks and requires independent TLS recovery.
  - Letting a revoked member re-anchor. Re-anchoring grants no membership, and a revoked device stays revoked.
- **Recorded limitations.**
  - M3e6a verifies and installs only. Nothing at Core signs a proof or issues a text yet (M3e6b), and no client
    fetches a proof (M3e6c). The tests build each re-anchor from a real ledger's rosters with a new software key, as
    M3e6b will sign it.
  - A key that was stolen rather than lost: the old key's statements before the closing position stay valid history
    on devices, and a thief could back-date some (`notes/m3e6-design.md`).
  - `requireContinuity`, which checks that every key of the history but the new one is trusted, cannot fail once the
    earlier checks hold (the mutation checks below). It stays as defence in depth, as in `evaluate`.
  - Everything ran on Linux with synthetic data. No Apple platform built or ran it.
- **Obligations on later milestones.**
  - M3e6b: Core's re-anchor run, release and confirmation. Core signs the proof with the new key as the tests build
    it: the old history's last rosters, at most 1024; the newest eight continuity statements; and the confirmation's
    roster and exact head. M3e6b also issues the per-device texts, serves the proof and keeps Core's current lineage.
  - M3e6c: the device's client: it fetches the proof a text names, calls `reanchorTrust`, persists the trust, then
    takes a new credential through the recovery routes (M3e5), end to end over TLS.
  - M3h: harness cases and matrix rows for S-09/10's re-anchor refusals.
  - M5: the platform's entry of the text and the persistence of the installed trust.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, over
  real Core ledgers, replicas and engines. No Apple platform, physical device, live provider or external network took
  part.
  - The sources built without warnings (log 3000), lint was clean (log 3001), the R1 suite passed, 376 tests in 66
    suites (log 3002), and the harness gave 28 PASS with its case list unchanged (logs 3003–3004, `harness-32/`). The
    four product files have the digests of `notes/m3e6a-working-tree-01.sha256`, unchanged since.
  - `reanchor-tests-01/` (logs 3005–3006): 15 tests in 3 suites passed, built without warnings.
  - Mutation checks, against the whole suite in `package` mode; every source was restored with its digest
    (`notes/m3e6a-mutations.md`):
    - `mutations-51/` (logs 3007–3085): 78 mutations of `Reanchor.swift` (30), `TrustReanchor.swift` (40),
      `SyncEngine.swift` (6) and `Purposes.swift` (2). 55 failed a test. The 23 that survived, all predicted, reached
      what no test of the first copy did:
      - the body's integer bounds and its decoder's element bound (p07, p08, p14);
      - a proof whose parts disagree in one binding only (p21–p24, p26);
      - the fixed labels (p27, u01, u02);
      - a proof for another dataset under a text for the held one (t07);
      - a text naming a key the old history closed (t15);
      - gaps around the new key (t17, t19);
      - the continuity of every listed key (t21) and the lineage of continuity statements (t26);
      - a revoked member leaving the roster and a member's key history (t31, t33), and the digest trim (t36);
      - the engine's membership check and its revocations (e01, e04, e06).
    - `reanchor-tests-02/` (logs 3086–3087) adds `SurvivorTests.swift`. It built without warnings, and 25 of 26 tests
      passed. The failure was the test's own: a Core that has only admitted devices reserves no position, so the
      genesis key could not close a position before the new key opens.
    - `reanchor-tests-03/` (logs 3088–3089) revokes a device first in that test: 26 tests in 6 suites passed, built
      without warnings.
    - `mutations-52/` (logs 3090–3113): the 23 ran again against the whole of `reanchor-tests-03/`. 22 failed the one
      test written for each, and no other. t21 survived, and is equivalent:
      - `requireExtension` makes the held keys the history's prefix;
      - `extendKeys` admits a key only from a statement whose trusted old key ends where the new key starts;
      - histories are ordered, unique and without empty or overlapping validities, so only key i-1 ends where key i
        starts;
      - the lost key, second to last, must be trusted, so every key before it is.

      So 77 of the 78 mutations fail a test, and the 78th cannot.
  - Rebuilt on these sources (`regression-m3e6a/run.sh`, logs 3114–3174). The 7 files had the same digests before and
    after the run (log 3114), and the four product files' are those of `notes/m3e6a-working-tree-01.sha256`:
    - lint was clean (log 3115), the build had no warnings (log 3116), the R1 suite passed, 376 tests in 66 suites
      (log 3117), and the harness gave 28 PASS with its case list unchanged (logs 3118–3119, `harness-33/`);
    - 27 suites built without warnings and passed, 795 tests: `reanchor-tests-03/` (26), M2's engine suite
      `.tmp/r2/20261224-m2/engine-tests-01/` (32), `ledger-engine-tests-03/` (33), `recovery-client-tests-06/` (17),
      `link-tests-10/` (19), `enrollment-client-tests-08/` (40), `introduction-client-tests-06/` (34),
      `recovery-tests-10/` (30), `recovery-routes-tests-01/` (3), `device-recovery-tests-04/` (46),
      `router-tests-05/` (18), `held-tests-09/` (19), `host-core-tests-04/` (35), `core-admin-tests-08/` (35),
      `review-tests-09/` (36), `witness-tests-04/` (28), `restore-tests-05/` (33), `ledger-tests-06/` (41),
      `enrollment-tests-08/` (29), `introduction-tests-07/` (54), `authority-tests-08/` (53),
      `core-backup-tests-07/` (45), `journal-tests-06/` (32), `core-invitations-tests-08/` (20), `tls-tests-02/` (6),
      `enrollment-routes-tests-02/` (14) and `introduction-routes-tests-03/` (17);
    - the script removed each suite's build output after its run, and that of the superseded `reanchor-tests-01/`
      and `-02/` (log 3174); 124,293 MB stayed free under `.tmp/`.
  - `Package.resolved` had the same digest before and after the run.
- **Requirements:**
  - TRUST-03 in part: after Core's signing key is lost, a device installs Core's trust only through the owner's text
    and a proof checked against the roster versions, key history, lineage, members and revocations it holds.
  - CORE-06 in part: the re-anchor's new epoch continues or supersedes the device's own, as after a restore.

## R2-DEC-37 — M3e6b1: Core's re-anchor run, in the ledger

- **Origin.**
  - Plan §6 "Lost signer": when Core's signing secret cannot be recovered, the owner re-anchors through the
    `lisa-reanchor:2:` text and a bounded signed continuity proof, which no pairing bypasses (§4.5). Plan §6 also
    requires a recovery to stop normal admission, quarantine inherited identities and evidence, and explicitly verify
    or retire inherited membership.
  - R2-DEC-36 recorded M3e6a, the proof and a device's verification: decisions 6 to 8 of `notes/m3e6-design.md`. This
    record covers M3e6b1, decided on 27 December 2026: the note's decisions 1 to 5 and 9, in the ledger. M3e6b2 adds
    the host's commands and the route that serves the proof; M3e6c the device's client.
  - Found while reading the journal for it: the journal matched the key of ordinal k to continuity statement k - 1,
    and its start needed a statement for every key after the first. After a re-anchor, whose key no statement
    introduces, every later pass would have failed. M3e6b1 therefore also changes the journal (below).
  - No dependency or module changes. `LisaStore` gains schema 16 (`Migrations.swift`). `LisaCoreLedger` gains
    `LedgerReanchor.swift` (`CoreReanchor`, the run's witness and hold, its record, the confirmation, the texts and
    the lineage) and changes `CoreJournal.swift` (the `reanchor` event), `LedgerJournal.swift` (keys matched by key
    ID, the start from the lineage), `LedgerWitness.swift` (the run's witness, the re-anchor as a witnessed fact),
    `LedgerReview.swift` (the run's review, release and confirmation; it now imports `LisaTrust`, already a
    dependency of the module), `LedgerTrust.swift` (the served lineage), `CoreLedger.swift` (opening the held ledger
    with the run's new key) and `CoreLedgerInspection.swift` (`reanchors()`).
  - `docs/SYNC-PROTOCOL.md` ("Re-anchoring at Core (M3e6b1)", and the journal's events, start and appends in "Core's
    evidence journal (M3e4a)") states the rules, and `docs/SECURITY.md` ("Trust") the guarantee.
- **Decided.**
  - **A re-anchor is a run made in place.** No copy of Core can sign anything once the key is lost, so no copy can
    have extended the signed history since: the database the owner re-anchors is the history. The run holds it at its
    own head as a restore holds a restored database (R2-DEC-28), as a row of `ledger_restores` whose cut is the head,
    whose cut's signer is the lost key, whose anchor is the new key and whose manifest digest is the digest of the
    run's record (`lisa-reanchor-run-v1`). So the hold, the coverage, the review, the devices' evidence and the
    recovery routes work unchanged on its identifier. `ledger_reanchors` records the lost key and the new key and,
    once confirmed, where the new key starts, the proof's exact bytes and when.
  - **Only Core's current key is re-anchored, and only by a key new to the history.** The hold runs offline and is
    refused while a restore or another run holds the ledger, when a fence keeps the copy from writing, when a device's
    evidence after a release contained Core, when the named key is not Core's current key, when the new key is in the
    history, when the history holds the most keys a roster carries, and when the reserved epoch is one of the
    ledger's epochs or a restore's reserved epoch, confirmed or not. Holding the same run again with the same keys
    and epoch changes nothing, so that an interrupted re-anchor resumes; another key or epoch under its identifier is
    refused.
  - **The evidence journal witnesses the run as it witnesses a restore,** from the ledger's own record of its last
    entry instead of a backup's prefix (R2-DEC-32): every ledger fact the journal holds after that entry must be in
    the history before the release. The owner may re-anchor without reading it, and the release then begins a new
    journal that names the old one. A reading that the ledger's record moved past is refused, to be read again.
  - **The run's review is the restore's, with two differences.** Its inventory may be confirmed empty, since no
    restore rewound the history. A copy in it is settled by its fence or by the owner's attestation that it stopped,
    which settles nothing for a restore (R2-DEC-29): a copy that holds only the lost key cannot extend the signed
    history. Deliveries, the witness and the devices' evidence settle as for a restore.
  - **The confirmation re-anchors.** The last release needs the new key's private part, and changes nothing without
    it. In its transaction it reserves a position, closes the lost key's validity there and opens the new key from it
    without a continuity statement, starts the run's epoch at the next position with a roster and a head the new key
    signs, and signs the proof with the new key: the last rosters the lost key signed, at most 1024, the old lineage's
    newest eight continuity statements, and the confirmation's roster and exact head. Core verifies the proof from the
    trust it held before the re-anchor, through `TrustEvaluator.reanchor`, before it stores it: a proof Core itself
    could not verify is never served.
  - **Core serves its current lineage.** From the confirmation on, its keys start at the newest re-anchor's key. A
    trust update serves only the statements after it, and one from an anchor before it is refused with a message that
    sends the device to the owner's text; Core's own trust, its fence requests and so its tails anchor at that key.
    The lost key signs no backup, and a backup verifies from the new lineage and from no key before it, unchanged.
  - **The journal records a re-anchor as its own event,** `reanchor` (the run, the lost key ID, the new key and the
    position), with the run's `restore` event, signed by the new key. Keys are matched to their statements by key ID,
    and a key no statement introduces must be a confirmed re-anchor's. A reader admits no key from the event, since
    the new key signs the entry that would vouch for it. A journal that begins after a re-anchor starts from the
    current lineage, and a restore's witness checks a witnessed re-anchor against `ledger_reanchors`.
  - **The texts come from the stored proof.** `reanchorText(storage:device:)` gives the newest confirmed re-anchor's
    text for an active member of the current roster, and is refused before the confirmation. Core keeps every run's
    proof and serves only the newest: a device that missed an earlier re-anchor enrolls again.
- **Rejected.**
  - Re-anchoring by a continuity statement: the lost key cannot sign one, and one the new key signed would vouch for
    itself.
  - Admitting the new key to a journal reader from the `reanchor` event, which the new key itself signs.
  - Serving the statements from before the re-anchor: they lead to the lost key, which vouches for nothing after it.
  - A chain of proofs, one per re-anchor, for a device that missed several: the proof stays bounded, and such a device
    enrolls again.
  - Re-anchoring a held, fenced or contained ledger: the owner settles the restore, the fence or the device's
    evidence first.
  - A separate review and release for a run: the restore's review already holds, settles and confirms, and the two
    differences above are the only ones a run needs.
- **Recorded limitations.**
  - M3e6b1 is the ledger alone. No host command, owner command or route re-anchors, gives a text or serves the proof
    yet (M3e6b2), and no device fetches one (M3e6c). The tests hold and release runs through the ledger's offline
    functions, as the host will.
  - A restore whose backup's signer is lost is not re-anchored: the restore anchors at Core's configured key
    (R2-DEC-28) and its copies could not be fenced, so its review could not release.
  - A journal entry the new key signed verifies only from a signing-key history that holds the new key: Core's after
    the release, or a later backup's.
  - A device that missed an earlier re-anchor enrolls again.
  - A run's refusals name it as a restore ("restore X cannot be released yet: ..."), from the review the two share,
    and so would the owner's listing of reviews (`lisa core recovery`) until M3e6b2 words a run as a re-anchor.
  - A key that was stolen rather than lost, as R2-DEC-36 records.
  - Two checks no input reaches failing (the mutation checks below): the guard that the release holds the new key,
    since signing the epoch's roster fails the same way and rolls back; and the trust cache's clear when the new key
    opens, since the cache is keyed by roster version and nothing reads trust before the version moves. Both stay as
    defence in depth.
  - Everything ran on Linux with synthetic data. No Apple platform built or ran it.
- **Obligations on later milestones.**
  - M3e6b2: `lisa core reanchor --lost-key`, offline, with the configured key as the new key, absent from the
    history; `lisa core reanchor-text --device`; the release through `lisa core release`; a recovery route that serves
    the newest proof to a TLS leaf the roster binds to the installation named, with no bearer credential; and the
    host's and the owner's wording for a run, which names it a re-anchor and reports its witness after the ledger's
    last entry.
  - M3e6c: the device's client, end to end over TLS with the recovery client.
  - M3h: harness cases and matrix rows for S-09/10's re-anchor refusals and Core's re-anchor run.
  - M5: the platform's entry of the text and the persistence of the installed trust.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, over
  real Core databases and journals that the production ledger writes. No Apple platform, physical device, live
  provider or external network took part.
  - On the first sources, `notes/m3e6b1-working-tree-01.sha256`: they built without warnings (log 3187), lint was
    clean (log 3188), the R1 suite passed, 376 tests in 66 suites (log 3191), and the harness gave 28 PASS with its
    case list unchanged (logs 3192–3193, `harness-35/`). `reanchor-core-tests-01/` (logs 3189–3190) passed 26 tests in
    5 suites, built without warnings.
  - Mutation checks on those sources, against the whole suite in `package` mode; every source was restored with its
    digest (`notes/m3e6b1-mutations.md`):
    - `mutations-53/` (logs 3194–3263): 69 mutations of the nine files. 59 failed a test. The 10 that survived reached
      what no test of the first copy did: a reserved epoch that only a restore names (a12); the event's own checks
      when an entry is read (j02, j03); a re-anchor witnessed after a backup's cut, its description, its plural and
      the history's check of it (w01–w04); a second re-anchor's statements after a rotation before the first (r11);
      and the two checks above (a17, a20).
    - `reanchor-core-tests-02/` (logs 3264–3265) adds `SurvivorTests.swift`: 31 tests in 6 suites passed on the first
      run, built without warnings.
    - `mutations-54/` (logs 3266–3276): the 10 ran again against the whole of `reanchor-core-tests-02/`. 8 failed
      the tests written for them. a17 and a20 survived, and are equivalent (above). Without the reserved-epoch check
      the hold failed on the unique reserved epoch of `ledger_restores`, with a database error instead of the owner's
      message. So 67 of the 69 mutations fail a test, and the other two cannot.
  - The first regression (`regression-m3e6b1/run.sh`, logs 3277–3343, from about 02:01Z to 02:32:34Z), on the same
    sources: the twelve files had the same digests before and after (log 3277); lint (log 3278), the build with 0
    warnings (log 3279), the R1 suite of 376 tests in 66 suites (log 3280) and the harness, 28 PASS with its case list
    unchanged (logs 3281–3282, `harness-36/`). 26 suites built without warnings and passed 762 tests, among them
    `held-tests-10/` and `device-recovery-tests-05/`, which expect schema 16; `held-tests-09/` and
    `device-recovery-tests-04/` failed only their expectations of schema 15 (logs 3298, 3302). It found two faults:
    - One of the product. `witness-tests-04/` no longer built (log 3289): the compiler could not type-check, in
      reasonable time, an `#expect` that compares `witness.outstanding` with eight reasons, since the internal method
      `outstanding(after:)` that M3e6b1 added made `outstanding` an overloaded name for a module that imports
      `LisaCoreLedger` with `@testable`. `typecheck-01/` reproduced it with that test alone (log 3344), and the same
      expression over a local constant, which no overload reaches, built without warnings (log 3345). The method is
      now `unheldReasons(after:)` (log 3346), the one change from `-01` to `notes/m3e6b1-working-tree-02.sha256`.
    - One of a test copy. `review-tests-09/` failed one test of 36 (log 3288): its database, taken back to schema 11,
      kept schema 16's table, so migration 16 was rolled back. `review-tests-10/` drops that table too.
  - On the sources M3e6b1 commits, `-02`: they built without warnings (log 3347) and lint was clean (log 3348);
    `reanchor-core-tests-02/` built without warnings and passed 31 tests in 6 suites (logs 3349–3350); and
    `typecheck-01/`'s first package, the unchanged test, built without warnings (log 3351). `mutations-55/` (logs
    3352–3421) ran the 69 mutations again against the whole of `reanchor-core-tests-02/`, with r12's anchor naming
    the renamed method: 67 failed a test, a17 and a20 survived, and every source was restored with its digest.
  - The second regression (`regression-m3e6b1-02/run.sh`, logs 3422–3490, from 02:49:32Z to 03:19:37Z), on `-02`:
    the twelve files had the same digests before and after (log 3422); lint (log 3423), the build with 0 warnings
    (log 3424), the R1 suite of 376 tests in 66 suites (log 3425) and the harness, 28 PASS with its case list
    unchanged (logs 3426–3427, `harness-37/`). 28 suites built without warnings and passed 826 tests:
    `reanchor-core-tests-02/` (31), `reanchor-tests-03/` (26), `review-tests-10/` (36), `witness-tests-04/` (28),
    `journal-tests-06/` (32), `restore-tests-05/` (33), `held-tests-10/` (19), `device-recovery-tests-05/` (46),
    `recovery-tests-10/` (30), `recovery-routes-tests-01/` (3), `recovery-client-tests-06/` (17), `ledger-tests-06/`
    (41), `core-backup-tests-07/` (45), M2's `engine-tests-01/` (32), `ledger-engine-tests-03/` (33),
    `link-tests-10/` (19), `enrollment-client-tests-08/` (40), `introduction-client-tests-06/` (34),
    `router-tests-05/` (18), `host-core-tests-04/` (35), `core-admin-tests-08/` (35), `enrollment-tests-08/` (29),
    `introduction-tests-07/` (54), `authority-tests-08/` (53), `core-invitations-tests-08/` (20), `tls-tests-02/`
    (6), `enrollment-routes-tests-02/` (14) and `introduction-routes-tests-03/` (17). The three copies they replace
    failed one test each and nothing else: `review-tests-09/` its schema-11 database, `held-tests-09/` and
    `device-recovery-tests-04/` their pins of schema 15 (logs 3435, 3445, 3449). Each suite's build output was
    removed after its run, and that of `typecheck-01/` at the end (log 3490); 115,210 MB stayed free under `.tmp/`.
  - `Package.resolved` had the same digest before and after each run.
- **Requirements:**
  - TRUST-03 in part: after Core's signing key is lost, Core serves only its current lineage, issues each device's
    text from a proof it verified itself, and refuses an anchor from before the re-anchor.
  - CORE-06 in part: the re-anchor confirms a new epoch at Core, with admission closed and members' credentials
    retired until the owner reauthorizes each device, as after a restore.

## R2-DEC-38 — M3e6b2: re-anchoring Core at the host

- **Origin.**
  - R2-DEC-37 recorded M3e6b1, Core's re-anchor run in the ledger, and left the host's commands, the route that serves
    the proof and the owner's wording for a run to M3e6b2. This record covers M3e6b2, decided on 27 December 2026: the
    owner's offline commands and the run's wording. The route moves to M3e6c (below).
  - Found while building it:
    - The host's settlement of the deliveries and reminders (`settleCoreDeliveries`) checked that every copy in the
      inventory was fenced before it asked the ledger, so a run with a copy the owner attested stopped could never be
      settled, and so never released, although the ledger settles such a copy for a run (R2-DEC-37).
    - A tail installed while a run held Core dropped the run. The install carries the review into the installed tail
      (R2-DEC-30), and carried every table of it but `ledger_reanchors`, which schema 16 added after it. The installed
      history then held the review as a restore's, so the ledger no longer opened with the run's new key and no later
      step of the review could run: the run could never be released.
  - No dependency or module changes. `LisaCoreLedger` changes `LedgerRestore.swift` (`CoreRecoveryHold.isReanchorRun`),
    `LedgerWitness.swift` (`CoreRestoreWitness.isReanchorRun`, and the witness's reasons and refusals for a run),
    `LedgerReview.swift` (`runName`, the run's reasons and refusals, and the carry of the run into a tail) and
    `LedgerReanchor.swift` (`carryReanchors`). `LisaAPIContract` gains `CoreRecoveryDTO.reanchorRun`
    (`CoreAdministrationDTOs.swift`), which `LisaCoreAPI` reports (`CoreAdministration.swift`). `LisaHost` gains
    `HostCoreReanchor.swift` (the run, the texts and their summaries) and changes `HostCoreRestore.swift` (the witness
    summary's flag), `HostCoreRecovery.swift` (the run's wording and flags, the settlement of attested copies, the
    release's key, and the refusals that name what holds Core) and `HostCore.swift` (the start's guidance). `LisaCLI`
    gains `CoreReanchorCommand.swift` (`lisa core reanchor`, `lisa core reanchor-text`) and changes `CoreCommand.swift`
    (the subcommands and the status line), `CoreBackupCommand.swift` (the witness's lines) and
    `CoreRecoveryCommand.swift` (the texts of `lisa core recovery` for a run).
  - `docs/OPERATIONS.md` ("Re-anchoring Core after a lost signing key (R2)") gives the owner's procedure,
    `docs/SYNC-PROTOCOL.md` ("Re-anchoring at the host (M3e6b2)") the rules, `docs/API.md` the status's flag, and
    `docs/SECURITY.md` ("Trust") the guarantee. `docs/OPERATIONS.md` also says now that, after a restore's release as
    after a run's, Core decides no change while admission is closed, the owner's own included.
- **Decided.**
  - **The owner re-anchors offline, with the new key configured and the lost key named.** `lisa core reanchor
    --lost-key <key ID>` runs while no host runs, under the data directory's lock, as the review's steps do. The
    configured signing key is the new key: the held ledger opens with it (R2-DEC-37), and the owner keeps one key file
    in the configuration rather than two. The lost key is named, never inferred, so that a configuration that names the
    wrong key re-anchors nothing: a name that is not 64 lower-case hexadecimal digits, the configured key named as lost
    and a key that is not Core's current key are refused, and nothing changes.
  - **The run reads the journal as a restore does,** in the configured directory, placed as Core checks it at its
    start. A journal the ledger keeps that cannot be read refuses the run and names `--unwitnessed`, which records the
    owner's choice; the release then begins a new journal that names the old one (R2-DEC-37).
  - **The text is the installation's.** `lisa core reanchor-text <installation>` names the installation, as every owner
    command names a device, and gives the text of the device the current roster binds to it; R2-DEC-37's obligation
    named the device. It reads the ledger through a connection that cannot write, while no host runs, and reads the ID
    as `lisa core revoke` does.
  - **The review's own commands review and release a run.** `lisa core recovery release` releases it, as it releases a
    restore; R2-DEC-37's obligation named a `lisa core release`, which does not exist.
  - **A run is named as a run.** The ledger's review names itself (`runName`: "restore X" or "re-anchor run X"), and
    the ledger's reasons and refusals, the host's messages and recorded reasons and the owner's texts take it from
    there; a run's witness reports its facts after the ledger's last entry. Each summary says whether its review is a
    run (`reanchorRun`), and so does `GET /admin/core/status`'s `recovery`, optional so that an earlier host's answer
    still decodes. A restore's texts are unchanged, byte for byte: the earlier suites pin them. The owner must not take
    a run for a restore: no backup is involved, its inventory may be empty, an attestation settles its copies, and its
    release changes Core's key.
  - **An attested copy settles a run at the host too** (above). For a restore an attestation still settles nothing.
  - **Only the run's new key releases it.** The host compares the configured key with the run's new key before the
    release reads anything else, and its refusal names the lost key, the new key and what to configure; nothing
    changes. The ledger's own check that the release holds the new key stays, as defence in depth (R2-DEC-37).
  - **A tail installed during a run keeps the run** (`CoreLedger.carryReanchors`, called by the carry of the review):
    every row of `ledger_reanchors` is carried into the installed tail, keeping any the tail records itself.
  - **The host names the command.** A host whose configured key is not Core's says that a key whose private part is
    lost for good is replaced only by re-anchoring Core, and names `lisa core reanchor --lost-key <key ID>`.
  - **The route that serves the proof moves to M3e6c,** with the device's client, its only consumer, so that the two
    are verified together over TLS.
- **Rejected.**
  - The new key as an option of the command: the held ledger opens with the configured key, so a run whose new key was
    not configured could be neither reviewed nor released, and the owner would keep two keys in step.
  - Inferring the lost key from the configured key's mismatch with Core's current key: a configuration that names the
    wrong key by mistake would then re-anchor.
  - One wording for restores and runs: the restore's texts are pinned and known, and a run's differences are what the
    owner must see.
  - Printing a text from a running host: the run, its review and its release are offline, and a text is needed only
    after the release.
- **Recorded limitations.**
  - `lisa core reanchor-text` runs only while no host runs.
  - Some texts name a restore while a run holds Core: the answers to devices (the `/v2` refusals' detail, "Core is held
    for review after a restore", and a retired credential's, "a restore of Core retired this device credential"), the
    v1 API's refusal, the owner administration's refusal of a revocation or a delegation, the review steps' refusal of
    a held ledger ("a restore holds Lisa Core for review"), `lisa core fence` at a copy and the import of its tail, the
    fences this copy lists, and the line of a contained Core ("the release of a restore").
  - The release's basis counts copies without agreement ("all 1 copies").
  - The refusals of a witness that changed while the journal was read are reached only by a race, and no test reaches
    them.
  - `lisa core reanchor-text`'s help describes the device's side, which M3e6c delivers.
  - No command abandons a run. A run whose new key is lost before its release can be neither released nor replaced by
    another run, and a restore needs the key that signed its backup: the owner keeps the new key from the start
    (`docs/OPERATIONS.md`).
  - Admission stays closed after a run's release, as after a restore's, and Core decides no change until the owner
    opens it.
  - No device installs a text yet, and no route serves the proof (M3e6c).
  - Everything ran on Linux with synthetic data. No Apple platform built or ran it.
- **Obligations on later milestones.**
  - M3e6c: a recovery route that serves the newest proof to a TLS leaf the roster binds to the installation named,
    with no bearer credential, and the device's client, end to end over TLS with the recovery client.
  - M3h: harness cases and matrix rows for Core's re-anchor through the owner's commands, with R2-DEC-37's.
  - M5: the platform's entry of the text.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys, data and
  certificates, over real data directories, databases and journals that the production host and ledger write. No Apple
  platform, physical device, live provider or external network took part.
  - On the sources `notes/m3e6b2-working-tree-01.sha256`: they built without warnings (log 3499) and lint was clean
    (log 3500).
  - `reanchor-host-tests-04/` built without warnings (log 3506) and passed 27 tests in 8 suites (log 3507), through the
    host's functions and the `lisa` executable. Its three earlier copies failed by faults of the tests, each recorded
    in its package's header: `-01/` and `-02/` did not build (logs 3501, 3502), a missing import and a comparison of
    entity references with a delivery's ID, and a type-check of every file of `-02/` together found no other error
    (log 3503); `-03/` built (log 3504) and failed 3 of its 27 tests (log 3505): a task written while admission was
    closed after the release, a mount point whose fixed name an earlier mount had taken, and a copy that presented a
    TLS leaf and an export key of its own, whose start published a roster version the original lacks.
  - `reanchor-core-tests-03/` built without warnings (log 3508) and passed 31 tests in 6 suites (log 3509):
    `reanchor-core-tests-02/`'s tests with the four expectations of a run's wording that M3e6b1 had pinned as a
    restore's (R2-DEC-37's limitations) changed to a run's.
  - Mutation checks on the fourteen sources, against the whole of `reanchor-host-tests-04/`; every source was restored
    with its digest (`notes/m3e6b2-mutations.md`):
    - `mutations-56/` (logs 3510–3581): 71 mutations, the 45 of the ledger, Core's administration and the host in
      `package` mode, then the 26 of the command line in `product` mode. 68 failed a test. The 3 that survived (h08,
      h09, k04) change what only the command line shows in the suite, whose `lisa` stays unmutated in `package` mode.
      The `lisa` they left was rebuilt from the restored sources (log 3582).
    - `mutations-57/` (logs 3583–3586): the 3 again in `product` mode, which builds `lisa` from the mutated source:
      all 3 failed a test. So all 71 mutations fail a test.
  - The regression (`regression-m3e6b2/run.sh`, logs 3587–3651, from 04:49:34Z to 05:18:43Z), on the same sources: the
    fourteen sources and the three documents it records had the same digests before and after (log 3587); lint (log
    3588), the build with 0 warnings (log 3589), the R1 suite of 376 tests in 66 suites (log 3590) and the harness, 28
    PASS with its case list unchanged (logs 3591–3592, `harness-38/`). 29 suites built without warnings and passed 853
    tests: `reanchor-host-tests-04/` (27), `reanchor-core-tests-03/` (31), `reanchor-tests-03/` (26),
    `review-tests-10/` (36), `witness-tests-04/` (28), `journal-tests-06/` (32), `restore-tests-05/` (33),
    `held-tests-10/` (19), `device-recovery-tests-05/` (46), `recovery-tests-10/` (30), `recovery-routes-tests-01/`
    (3), `recovery-client-tests-06/` (17), `ledger-tests-06/` (41), `core-backup-tests-07/` (45), M2's
    `engine-tests-01/` (32), `ledger-engine-tests-03/` (33), `link-tests-10/` (19), `enrollment-client-tests-08/`
    (40), `introduction-client-tests-06/` (34), `router-tests-05/` (18), `host-core-tests-04/` (35),
    `core-admin-tests-08/` (35), `enrollment-tests-08/` (29), `introduction-tests-07/` (54), `authority-tests-08/`
    (53), `core-invitations-tests-08/` (20), `tls-tests-02/` (6), `enrollment-routes-tests-02/` (14) and
    `introduction-routes-tests-03/` (17). The 28 suites that passed M3e6b1's second regression ran again, each
    unchanged but `reanchor-core-tests-02/`, which `-03/` replaces (above), so the restore's texts that they pin are
    unchanged. Each suite's build output was removed after its run, and that of the superseded
    `reanchor-host-tests-01/` to `-03/` at the end (log 3651); 110,967 MB stayed free under `.tmp/`.
  - `Package.resolved` had the same digest before and after the regression.
- **Requirements:**
  - TRUST-03 in part: the owner re-anchors Core through its commands, releases the run only with its new key, and
    gives each active device the text of the proof Core verified.
  - CORE-06 in part: a run's release confirms a new epoch through the owner's review, with admission closed and
    credentials retired until the owner reauthorizes each device, as after a restore.

## R2-DEC-39 — M3e6c: re-anchoring at the device

- **Origin.**
  - R2-DEC-36 left M3e6c the device's client: it fetches the proof a text names, calls `reanchorTrust`, persists the
    trust, then takes a new credential through the recovery routes (M3e5), end to end over TLS. R2-DEC-38 moved here
    the recovery route that serves the newest proof to a TLS leaf the roster binds to the installation named, with no
    bearer credential. This record covers M3e6c, decided on 27 December 2026 (`notes/m3e6-design.md`, "M3e6c plan").
  - No dependency or module changes. `LisaSyncProtocol` gains `ReanchorProofRequest` (`RecoveryTransport.swift`),
    `LisaCoreLedger` gains `CoreLedger.servedReanchorProof` (`LedgerReanchor.swift`), `LisaCoreAPI` gains the route
    (`RecoveryRequests.swift`), and `LisaCoreLink` gains `HTTPRecoveryLink.reanchorProof` (`RecoveryLink.swift`) and
    the pass's re-anchor step with `RecoveryPass.reanchorProof` (`DeviceRecovery.swift`).
  - `docs/SYNC-PROTOCOL.md` ("Re-anchoring at the device (M3e6c)") states the rules, `docs/API.md` the route,
    `docs/OPERATIONS.md` (the sixth step of "Re-anchoring Core after a lost signing key (R2)") what the owner's text
    does on the device, and `docs/SECURITY.md` ("Trust") the guarantee.
- **Decided.**
  - **A recovery route serves the proof.** `POST /v2/recovery/reanchor` reads no bearer credential: the run retired
    every credential, and a device needs the proof before it can replace its own. Its body names the installation, in
    at most 1 KiB, and the connection's TLS client leaf must be one that Core's current roster binds, unexpired, to
    that installation, which must be active and revoked in no roster a device reported, as for a recovery challenge.
    It is answered before the held gate, and judges the method, the leaf, the body's bound and the query before the
    body is read, as the other recovery routes do.
  - **The leaf is judged before Core's state,** so that a caller Core does not authenticate learns neither whether a
    run holds Core nor whether Core was re-anchored.
  - **Nothing is served while a restore or a run holds Core:** a run's proof exists only once its release confirmed
    it. A Core never re-anchored answers `invalid_value`.
  - **The newest proof, as stored.** Every member is served the same bytes, the newest confirmed proof as its release
    stored it: the proof names no device, and each device's text binds it to one. Nothing is decoded or written, and
    no challenge is spent.
  - **The link decodes nothing.** It returns the answer's exact bytes once the answer is 200, JSON and within the
    control bound. The engine checks them against the text's length and SHA-256 before it reads them, so the check is
    made once, where the trust is decided.
  - **The text is an input of a pass.** `recover(engine:signer:lastTrust:transport:reanchor:)` takes the text as the
    platform parsed it, and refuses one for another dataset or device before any request.
  - **The re-anchor comes after the evidence and before Core's trust.** The step runs once the challenge says that
    the run was released. Before it, the report carries the trust the device verified last, from the old lineage,
    which is what Core's review compares; after it, Core's current trust, signed by the new key, can verify.
  - **A key held already asks for nothing.** When the engine's trust holds the text's key, no proof is fetched: the
    pass after the owner's reauthorization needs none, nor does a device that enrolled after the re-anchor.
  - **Failures end the pass as for the other requests.** A refused or failed fetch ends it as M3e5c maps refusals and
    failures, with nothing installed. A proof that does not verify ends it with `untrusted`, as any trust that does
    not verify, before any credential is stored.
  - **The pass gives the proof it installed** (`RecoveryPass.reanchorProof`), with every result after the step, an
    end as `revoked` included, for the caller to keep with the text: a re-anchored trust is vouched for by the text
    and the proof, never by the key that the device's enrollment named.
- **Rejected.**
  - A member route behind the device's credential: the run retired it, and the device needs the proof first.
  - Serving the newest confirmed proof while a run or a restore holds Core: the run's own proof does not exist before
    its release, and while held Core answers a device only with what the review needs, its evidence (R2-DEC-34).
  - A proof per device: the proof names no device, and the text already binds it to one.
  - Checking the proof in the link: the engine checks it against the text before it reads it.
  - Re-anchoring before the evidence: the report would carry a trust the device did not hold when the key was lost.
  - Fetching the proof on every pass with a text: a held key needs none, and every pass would send one request more.
- **Recorded limitations.**
  - The device learns of the re-anchor from the owner. Without its text, a pass after the release ends `untrusted`,
    as for any trust that does not verify, and asks for no credential.
  - A device that missed an earlier re-anchor cannot verify a later one, since Core serves only the newest proof: it
    enrolls again (R2-DEC-37).
  - Only the pass that installed the re-anchor gives the proof. A pass that installed it and then failed, as when the
    store refused the credential, gives no pass, and a later pass with the same text finds the key held and fetches
    nothing; the platform can ask the route for the proof again.
  - The membership keeps the Core key that the device's enrollment named. Persisting the re-anchored trust with the
    text and the proof that vouched for it, so that it is established again after a restart, and the entry of the
    text are the platform's (M5); the tests keep them in memory.
  - Device-facing details still say "restore" during and after a run (R2-DEC-38): "Core is held for review after a
    restore" and "a restore of Core retired this device credential". Devices act on the codes.
  - Core's limit of four unused challenges per installation and purpose, for two minutes (R2-DEC-33), applies to
    passes with a text: a device that retries at once, as after a lost proof, waits with `coreBusy`.
  - The route's refusal while a restore, rather than a run, holds Core goes through the same check as a run's and is
    not exercised on its own.
  - Everything ran on Linux with synthetic data. No Apple platform built or ran it.
- **Obligations on later milestones.**
  - M3h: harness cases and matrix rows for the device's re-anchor, with those of R2-DEC-36 to R2-DEC-38.
  - M5: the platform's entry of the text, and persisting the re-anchored trust with the text and the proof.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys, data and
  certificates, through the production host, ledger, API and clients over real loopback TLS. No Apple platform,
  physical device, live provider or external network took part.
  - On the sources `notes/m3e6c-working-tree-01.sha256`: they built without warnings (log 3654) and lint was clean
    (log 3655).
  - `reanchor-client-tests-03/` built without warnings (log 3660) and passed 8 tests in 3 suites (log 3661). Its two
    earlier copies failed by faults of the tests, each recorded in its package's header: `-01/` did not build (log
    3656), comparing log positions with integers, and a type-check of every file together found no other error (log
    3657); `-02/` built (log 3658) and failed 2 of its 8 tests (log 3659), making more passes at one time of Core's
    clock than its limit on unused challenges answers.
  - Mutation checks on the five sources, each mutation alone, in `package` mode, since only the test process runs the
    code they change; every source was restored with its digest (`notes/m3e6c-mutations.md`):
    - `mutations-58/` (logs 3662–3694): 32 mutations against `reanchor-client-tests-03/`. 31 failed a test. The one
      that survived, d13, drops the proof from a pass that ends `revoked` after its re-anchor, a path no test reached,
      since Core refuses a revoked installation's challenge.
    - `reanchor-client-tests-04/` adds a test that reaches it, with a released challenge that carries Core's trust
      after the owner revoked the phone, and the proof the ledger stored: built without warnings (log 3695), it passed
      9 tests in 4 suites (log 3696).
    - `mutations-59/` (logs 3697–3698): d13 again, against `reanchor-client-tests-04/`, failed the test written for it
      and no other. So all 32 mutations fail a test.
  - The regression (`regression-m3e6c/run-02.sh`, logs 3699–3765, from 06:09:40Z to 06:39:37Z), on the same sources:
    the five sources and the three documents it records had the same digests before and after (log 3699); lint (log
    3700), the build with 0 warnings (log 3701), the R1 suite of 376 tests in 66 suites (log 3702) and the harness, 28
    PASS with its case list unchanged (logs 3703–3704, `harness-39/`). 30 suites built without warnings and passed 862
    tests: `reanchor-client-tests-04/` (9) and the 29 suites of M3e6b2's regression, each unchanged and passing as
    many tests as there (853). Each suite's build output was removed after its run, and that of the superseded
    `reanchor-client-tests-01/` to `-03/` at the end (log 3765); 108,899 MB stayed free under `.tmp/`. The script's
    first copy, `run.sh`, was only checked for syntax: its header named another regression, which `run-02.sh` corrects.
  - `Package.resolved` had the same digest before and after the regression.
- **Requirements:**
  - TRUST-03 in part: a device installs Core's new key only from the owner's text and the proof Core serves, verified
    against the trust it holds, end to end over TLS; a text or a proof that does not verify installs nothing.
  - CORE-06 in part: after a re-anchor run's release, a device recovers as after a restore: its evidence carries the
    trust it verified before the loss, and its credential is replaced only after the owner's reauthorization.

## R2-DEC-40 — M3f1: legacy children in the protocol and the ledger

- **Origin.**
  - Plan §5.2 (O-4) has one converter turn frozen v1 requests into ledger work, so that no v1 mutation bypasses
    admission (R2-API-01), with deterministic children that a conversion repeated after a restore gives again
    (MIG-03). `notes/m3f-design.md` splits M3f into four steps; this record covers the first, decided on 27 December
    2026: the format of legacy children and their decisions, and the ledger that decides them. The route families
    (M3f2, M3f3) and v1 for legacy devices (M3f4) follow; until then devices' v1 stays closed (R2-DEC-17), and the
    owner's v1 keeps Core's own writer (R2-DEC-12).
  - No dependency or module changes. `LisaSyncProtocol` gains `LegacyConversion.swift` (`LegacyParentKey`,
    `LegacyDerivation`, `LegacyChildBody`, `LegacyResolution`, `LegacyDecisionBody`) and seven purpose labels
    (`Purposes.swift`); `LisaMerge` gains `MergeOperation(legacyChild:resolution:)`; `LisaStore` gains migration 17;
    `LisaCoreLedger` gains `LedgerLegacy.swift` (`legacyWrite`, `LegacyWriteContext`, `legacyParent`,
    `legacyOrigin`) and changes `LedgerDecision.swift` (`LedgerActor`, the actor forms of `CoreDomainEffects`, the
    decision of a subject, the directory, the clearing of answers), `LedgerLookup.swift`, `LedgerDeviceRecovery.swift`
    and `LedgerCoreWrites.swift`; `LisaCoreDomain` takes a principal instead of an origin in its projection.
  - Found while building it: R1's replay records (`IdempotencyRecord`), which the owner's v1 keeps in Core mode as in
    R1, hold each response's body for the retention days, also after a deletion of an item the body shows. It predates
    R2 and is recorded below.
  - `docs/SYNC-PROTOCOL.md` ("Legacy children at Core (M3f1)" and the purpose tables) states the rules and
    `docs/SECURITY.md` ("Legacy v1 requests (M3f1)") the guarantees. Nothing changes for the owner or the API yet.
- **Decided.**
  - **A child is a deterministic document, not a signed operation.** Its identity comes from the parent (the caller's
    scope and request ID), the route and its ordinal, under a legacy origin per dataset and an incarnation per parent,
    and its body carries only what the request determines, with the frozen policy and the audit sentinel. No random
    identity, observed versions, time, key or recovery head enters it, so the same request gives the same bytes under
    the same identity in every copy of the dataset, and a member never sees one identity with two contents.
  - **What the present state determines is the resolution, which Core's decision binds.** The versions a child
    supersedes, a reopen's terminals, a tag removal's additions and a capture's saved time are resolved at the
    decision and signed in Core's legacy decision with the child's digest, the position, the time and Core's key. A
    type resolves only members that hold no owner content, so a decision that outlives a deleted item holds none.
  - **One decision path.** The ledger decides a child with the code that decides members' work, through a small
    internal subject (identity, digest, dot, merge view, actor, resolution): the reducers, the directory, the domain
    effects, the change log and the decision's position. The signed record is a receipt for an operation and a legacy
    decision for a child, under its own purpose, so neither verifies as the other.
  - **The legacy origin is derived, never stored, and never a member.** A child's row is told apart by its origin;
    no column is added to `ledger_operations`. A member's operation under the legacy origin does not verify, and one
    made to hold a child's derived identity makes the child an identity conflict.
  - **A v1 client never sees a conflict.** A child observes the one current version of each field it sets, and a
    conflicted field refuses it, as does an outcome other than `accepted`.
  - **A refused child keeps nothing.** Every refusal ends the transaction, and the context throws it again on every
    later call and when the body returns, so a converter that catches a refusal cannot commit part of a child. To keep
    the children before a refused one ("stop at the first refusal and keep the prefix"), the converter converts them
    again in a new transaction, where they take the same identities and bytes. Added after review: without it, a
    caught refusal committed a rejected child under the parent's next ordinal, or an applied child with a conflict.
  - **Progress, decision and effect commit together.** Each child's decision records the parent's progress (the
    count and the last child, which the next names as predecessor), and a parent left `converting` continues in a
    later transaction. A parent is begun once with its fingerprint and route, finished, and answered once with v1's
    status and body.
  - **Answers know what they show.** A stored answer lists the items its body shows. A committed deletion, and the
    owner's removal of a synced preference, clear the body of every answer that shows the item, keeping the status,
    so a retry is answered without converting again; an answer that would show a deleted item keeps no body.
  - **Domain effects take an actor.** `CoreDomainEffects` gains forms that take `LedgerActor`, whose defaults forward
    a member's change and refuse a legacy device's, so a conformer written before legacy devices refuses them rather
    than misattributing them. The domain projection applies the same rules to both and attributes a legacy device's
    work to the identifier v1 gave it.
  - **A legacy child has no receipt.** A member's lookup of one answers `unknown`, and device evidence claiming a
    receipt for one is a `conflict`.
- **Rejected.**
  - Signing children with a key of Core's: a signature would carry the key and time of the first conversion, and a
    conversion repeated with another key after a restore would give other bytes.
  - Children observing every version or naming present state in their bodies: a conversion repeated on another state
    would give another identity's content.
  - A `kind` column in `ledger_operations` (as `notes/m3f-design.md` first planned): the derived origin tells a child
    apart without a migration of existing rows.
  - Savepoints to keep a prefix inside one transaction: the store has none, and converting the prefix again gives the
    same result deterministically.
  - Attributing a legacy device's work to the owner: Core's audit would misattribute it.
- **Recorded limitations.**
  - The converter's route families, their answers and the `426` cases are M3f2's and M3f3's; until then nothing calls
    `legacyWrite` outside the tests, and devices' v1 stays closed.
  - A child decided under one state and converted again after a restore lost it is the same document only if the
    converter derives the same children from the request: the request's precondition fixes the state its children
    were derived from (M3f2).
  - R1's replay records for the owner's v1 keep response bodies until they expire, also after a deletion of an item a
    body shows (found above; it predates R2). Legacy devices' answers are cleared; the owner's are left to M3g or M4's
    retention.
  - Everything ran on Linux with synthetic data. No Apple platform built or ran it.
- **Obligations on later milestones.**
  - M3f2–M3f4: the route families, the converter's answers and replay, and v1 for legacy devices end to end.
  - M3g or M4: R1's replay records after a deletion, for the owner's v1 in Core mode.
  - M3h: harness cases and matrix rows (API-01, MIG-03) for legacy conversion.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, over
  real Core databases through the production ledger and domain projection. No Apple platform, physical device, live
  provider or external network took part.
  - On the sources `notes/m3f1-working-tree-01.sha256`: lint was clean (log 3778) and they built without warnings
    (log 3779). Before review added the refusal guard ("A refused child keeps nothing" above), they had built without
    warnings too (log 3768), and lint had found one missing line break (log 3769), corrected before any suite ran.
  - The derivations' known answers were computed apart from the Swift sources, from `docs/SYNC-PROTOCOL.md` alone,
    by `notes/m3f1-legacy-kat-01.py` (log 3841).
  - `legacy-ledger-tests-07/` built without warnings (log 3922) and passed 25 tests in 4 suites (log 3923), and
    `device-recovery-tests-07/` built without warnings (log 3924) and passed 47 tests in 9 suites (log 3925), on the
    dependency versions the repository pins. Their earlier copies, each recorded in its package's header:
    `legacy-ledger-tests-01/` did not build (log 3770, a parenthesis too many); `-02/` built (log 3771) and failed 1
    of its 21 tests (log 3772), whose capture named a kind and a source schema 1 refuses; `-03/` passed 21 tests in
    2 suites (logs 3773–3774), before the guard; `-04/` added the guard's tests and did not build (log 3775, an
    import missing); `-05/` passed 22 tests in 3 suites (logs 3776–3777); `-06/` added the tests for mutations-60's
    survivors and passed 25 tests in 4 suites (logs 3842–3843); and `device-recovery-tests-06/`, M3e6b1's
    `device-recovery-tests-05/` with the test for the survivor r01, passed 47 tests in 9 suites (logs 3844–3845).
  - Those copies were built without the repository's `Package.resolved`, so SwiftPM resolved swift-collections 1.7.8,
    swift-asn1 1.8.1 and swift-system 1.9.1 where the repository pins 1.7.6, 1.7.4 and 1.9.0. The copies 07 carry the
    file byte for byte, and the checks below were repeated on them.
  - Mutation checks on the eleven sources, each mutation alone, in `package` mode; every source was restored with its
    digest (`notes/m3f1-mutations.md`):
    - `mutations-60/` (logs 3780–3840): 60 mutations against `legacy-ledger-tests-05/`. 55 failed a test. Of the five
      that survived, s05, u01 and u02 derive an identity under another label, which tests of the derivations'
      determinism and distinctness do not see; l22 accepts a decision with a conflict kept, which no child reached,
      since the suite's conflicted field held two versions and is refused before the decision; and r01 reads a legacy
      child's decision as a receipt in device evidence, which no test reached.
    - `mutations-61/` (logs 3846–3851): the five again, against the copies 06: each failed the tests written for it
      and no other.
    - `mutations-62/` (logs 3933–3993, from 08:31:40Z to 08:40:20Z): the 60 again, on the pinned versions, against
      `legacy-ledger-tests-07/` and, for r01, `device-recovery-tests-07/`. All 60 failed a test, the five survivors of
      `mutations-60/` among them, each failing the tests written for it; the eleven sources matched the note after
      the run (log 3993).
  - The regression (`regression-m3f1/run.sh`, logs 3852–3920, from 07:58:22Z to 08:27:01Z), on the same sources: the
    eleven sources and the three documents it records had the same digests before and after (log 3852); lint (log 3853),
    the build with 0 warnings (log 3854), the R1 suite of 376 tests in 66 suites (log 3855) and the harness, 28 PASS
    (logs 3856–3857, `harness-40/`). 28 suites built without warnings and passed 802 tests: the 26 of M3e6c's regression
    that M3f1 leaves unchanged, each passing as many tests as there (730), and the copies 06 above (72), on the unpinned
    versions. Three did not build (logs 3864, 3868, 3876): `reanchor-core-tests-04/`, `review-tests-11/` and
    `held-tests-11/`, made for schema 17, an intended change of the product, from the `-03/`, `-10/` and `-10/` that
    M3e6c's regression ran: a test that pinned schema 16 as the newest expects 16 among the migrations, a database taken
    back to schema 11 drops migration 17's tables too, and the hold's test expects 17 (each package's header says so).
    They were made without the `Package.resolved` that the build's `--force-resolved-versions` requires. The script's
    list of product files was rewrapped twice after syntax checks, before its only run; each suite's build output was
    removed after its run, and that of the copies it supersedes at the end (log 3920).
  - Its second part (`regression-m3f1/run-02.sh`, logs 3921–3932, from 08:27:32Z to 08:31:23Z), on the same sources
    with the same digests before and after, and with each suite's `Package.resolved` the repository's (log 3921): the
    copies 07, `reanchor-core-tests-05/`, `held-tests-12/` and `review-tests-12/`, which carry it and are otherwise
    the copies they replace, built without warnings and passed 158 tests (logs 3922–3931), each as many as its
    predecessor. With the 26 unchanged suites, which carry it too, the current 31 suites passed 888 tests on the
    pinned versions. Each build output was removed after its run, and that of the copies they supersede at the end
    (log 3932); 105,611 MB stayed free under `.tmp/`.
  - `Package.resolved` had the same digest before and after both parts.
- **Requirements:**
  - API-01 in part: a frozen v1 change reaches Core's records only through the ledger's decision, with admission.
  - MIG-03 in part: a request's children and their identities are deterministic, so converting it again gives the same
    bytes; a refused child keeps nothing.

## R2-DEC-41 — M3f2: v1 route families through Core's converter

- **Origin.**
  - Plan §5.2 (O-4) has one converter turn frozen v1 requests into ledger work, so that no v1 mutation bypasses
    admission (R2-API-01). M3f1 gave the children and the ledger that decides them (R2-DEC-40). This record covers the
    second step of `notes/m3f-design.md` (§9), decided on 27 December 2026: the route families for tasks, ideas,
    captures and preferences, the converter's answers and replay, and the router's use of it for paired devices in
    Core mode. M3f3 adds the agenda families and notification actions, and M3f4 opens v1 to legacy devices on the
    device listener, which answers them `426` until then (R2-DEC-17).
  - No third-party dependency changes. `LisaAPI` gains `LegacyConverter.swift` and `LegacyRoutes.swift` and now
    depends on the package's `LisaCoreLedger`, `LisaCoreDomain`, `LisaSyncProtocol` and `LisaMerge`; `LisaCoreDomain`
    gains `LegacyChildren.swift`; `LisaCoreLedger` gains `LegacyWriteContext.followUp(_:)`; v1's error body
    (`LisaAPIContract`) gains the optional `lisaCode`; `LisaOwnerData` shares R1's checks of titles, minutes,
    summaries, tags, capture inputs and preference values with the converter, at `package` visibility and unchanged;
    `APIRouter` takes the converter; `LisaHost` builds it in Core mode.
  - `docs/SYNC-PROTOCOL.md` ("Legacy route families at Core (M3f2)"), `docs/SECURITY.md` ("Legacy v1 changes
    (M3f2)") and `docs/API.md` (errors, Core mode) state the rules.
- **Decided.**
  - **The converter decides; R1's services never apply a device's change in Core mode.** A paired device's mutation
    on a route that R1 records for replay goes to the converter. The owner's v1 keeps R1's replay records and Core's
    own writer (R2-DEC-12). The parent is the device's scope and request ID with R1's fingerprint, so a retry replays
    and another request under the same ID is `422`, as in R1.
  - **R1's validation, order and answers are kept.** Each route converts in the steps R1's own transactions took (a
    task's correction, then its transition; an idea's edit, then its lifecycle; each preference change), with R1's
    checks in R1's order, its statuses and messages, its audit records (by the device), and its answer, rendered
    from Core's records after the follow-ups.
  - **A step stops before it decides anything, or decides.** A step's refusal comes before any of its children, and
    the steps before it stay, as R1's earlier transactions stayed committed. A child Core refuses ends the
    transaction (R2-DEC-40): the request is converted again with the steps before the refusing one, which take the
    same identities and bytes, and the refusal's answer is recorded with them. The loop ends: each pass runs fewer
    steps.
  - **Children are what Core's own writes make for the same change,** with `CoreRecordRouter`'s field rules, bounds
    and display texts, built from what the request sets rather than from a change of records. What the present state
    determines (a reopen's terminals, a tag removal's additions) and the decision time (a capture's time) go to the
    resolution.
  - **What schema 1 cannot carry stays at Core, written in the same step:** a whole title or summary over the
    display bound, a task's confirmation with R1's mark, change sequence and follow-up (recorded with the transaction,
    so it is not lost if the host stops before applying it), a capture's request key, an idea capture's whole text as
    the idea's summary, and R1's audit records.
  - **Core's refusals become v1 answers.** `item_deleted` is `404` "the <item> was deleted"; a preference's
    `invalid_value` is `403`, Core's delivery-channel rule; integrity failures (`identity_conflict`, `oversized`,
    `invalid_operation`) are `500`, recorded nowhere; `conflicted` and every other refusal are `426` with `forbidden`
    and `lisaCode` `upgrade_required`, since a v1 client can neither see nor resolve a conflict.
  - **`lisaCode` is additive.** It is omitted when absent, so R1 clients decode every body, and an updated app tells
    `upgrade_required` from other refusals with `forbidden`.
  - **Answers are rendered after the follow-ups and recorded with what they show.** A second transaction renders the
    answer once Core's follow-up work ran, so it shows the record as stored after replanning, as R1's did, and records
    it with the items it shows, so a committed deletion clears it (R2-DEC-40). A preferences answer keeps no body: it
    shows Core-administered values, which no deletion tracks, so a retry renders the current list.
  - **A retry after a deletion answers the deletion,** except a capture's, which shows the capture while it exists:
    an idea capture's idea can be deleted alone. The capture shown is the request's own or, when R1's deduplication
    answered (`200`), R1's earlier capture under the request's key. Added after testing: such a retry looked for the
    request's own capture, which R1's deduplication never makes, and answered `404` while R1's capture existed.
  - **Routes not converted yet answer `426`, recorded nowhere,** until M3f3 or M3f4 converts them, so a v1 app keeps
    the change for the owner to resolve instead of losing it.
  - **One request per device and request ID at a time,** as in R1: a second concurrent one is `503` with
    `retryAfterSeconds` 1. While Core takes no changes (admission closed, a hold, no signer), a change is `503` with
    `retryAfterSeconds` 5, recorded nowhere.
- **Deliberate differences from R1** (stated in `docs/SYNC-PROTOCOL.md` and `docs/API.md`):
  - A device's change lands in Core's records as a member's does (`DomainProjection`): a title change counts as
    material, a deadline the request repeats unchanged is not marked owner-corrected, and an edit that changes nothing
    does not raise the record's revision.
  - A device can no longer confirm an inferred preference (`403`), which R1 allowed: an inferred value never
    replicates in R2, and confirming one is the owner's administration at Core. Removing a preference was already the
    owner's in R1 (`403`), with another message.
  - Content over schema 1's bounds that R1 accepted is `400`, as on the owner's path (R2-DEC-12).
  - A change to a field whose versions conflict is `426`, and a value that would turn on a delivery channel the host
    turned off is `403`: neither exists in R1.
- **Rejected.**
  - Applying a device's change with R1's services in Core mode, with Core's writer deciding its operations: the change
    would be Core's own, decided without the device's admission and attributed to Core in the ledger.
  - Recording the answer in the conversion's transaction: it must show the record after the follow-ups, which run
    after that transaction.
  - Keeping a preferences answer's body: it would keep Core-administered values that no deletion clears.
  - Answering `conflicted` with `409`: a v1 client reloads and retries on `409`, and would retry the same refused
    change indefinitely.
- **Recorded limitations.**
  - Only in-process callers reach the converter until M3f4: the device listener answers v1 with `426` (R2-DEC-17).
  - The agenda, notification, push-registration and device routes answer `426` until M3f3 and M3f4.
  - R1's deduplication of a capture by its request key can answer only for a capture saved before Core took over: a
    retry of a converted capture finds its parent first. R1's replay records at the cutover are M9's.
  - A follow-up that fails before the answer stays pending, and the runtime's next cycle applies it, as for members'
    changes; the answer is then rendered from the record before replanning.
  - Everything ran on Linux with synthetic data and an R1 device paired in process. No Apple platform, R1 app or
    physical device took part.
- **Obligations on later milestones.**
  - M3f3: the agenda families, notification actions, the brief's regeneration and captured page retrieval.
  - M3f4: v1 for legacy devices on the device listener, legacy pairing, the device routes, `lisaCode` on the
    listener's `426`, and R1's `LisaClient` end to end.
  - M9: R1's replay records and pre-cutover captures at the cutover.
  - M3h: harness cases and matrix rows (API-01, MIG-03) for the converter.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, over
  real Core databases through the production host, converter, ledger and domain projection, with a v1 device paired
  in process by R1's own pairing. No Apple platform, R1 app, physical device, live provider or external network took
  part.
  - The first sources did not build (log 3997): `LegacyChildren.swift` lacked an import. That build also warned of an
    unused result in `LegacyWriteContext.followUp(_:)`, which the next builds did not compile again (logs 3998,
    4000); it was seen in the first suite's build (log 4002) and corrected, and the build was then without warnings
    (log 4003). Lint found four long lines and a missing line break (log 3999), corrected before any suite ran (log
    4001), and was clean on the corrected sources (log 4009): `notes/m3f2-working-tree-01.sha256`.
  - `legacy-routes-tests-03/` passed 20 tests in 4 suites (logs 4006–4008) through the production host, after two
    copies recorded in their packages' headers: `-01/` did not build (log 4002, a `#require` within another), and
    `-02/` built (log 4004) and failed 1 test (log 4005), whose expectation was wrong: R1's deletion of an idea
    deletes the capture it came from.
  - Mutation checks of the twelve files, each mutation alone, in `package` mode; every source was restored with its
    digest (`notes/m3f2-mutations.md`):
    - `mutations-63/` (logs 4010–4104, from 09:47:43Z to 10:03:49Z): 94 mutations against `legacy-routes-tests-03/`.
      60 failed a test and 34 survived, since no test reached what they change. Writing their tests found the defect
      corrected above ("A retry after a deletion"); on the corrected sources (`notes/m3f2-working-tree-02.sha256`) the
      build had no warnings (log 4105) and lint was clean (log 4106). `legacy-routes-tests-04/` adds tests for 33 of
      the survivors and for the correction, and passed 41 tests in 6 suites twice (logs 4107–4109). The 34th, h10, is
      equivalent: a conflicted register has no value, so the unchanged status's check gives the same answer without
      its test of the conflict.
    - `mutations-64/` (logs 4110–4207): the 94 again, f24 moved to the lookup the correction made shared, and three of
      the correction, against `legacy-routes-tests-04/`. 96 failed a test and h10 survived again (summary in log 4207).
      Each of the 33 former survivors failed the tests written for it, and the three of the correction failed tests of a
      capture's replay. `run-all.py` stopped after c17 (from 10:18:53Z to 10:22:03Z), at reading that mutation's log,
      which held a crash report cut inside a UTF-8 sequence: c17 had failed five expectations and then crashed the test
      process at an index of an empty list. Its source was restored. `run-all-02.py` ran the other 80 with the same
      numbers and read every log with invalid bytes replaced (from 10:23:21Z to 10:38:35Z).
  - The regression (`regression-m3f2/run.sh`, logs 4208–4278, from 10:39:36Z to 11:12:43Z), on the sources of
    `notes/m3f2-working-tree-02.sha256`: the twelve sources and the four documents it records had the same digests
    before and after (log 4208); lint (log 4209), the build with 0 warnings (log 4210), the R1 suite of 376 tests in 66
    suites (log 4211) and the harness, 28 PASS (logs 4212–4213, `harness-41/`). 32 suites built without warnings and
    passed 929 tests: `legacy-routes-tests-04/` (41) and the 31 of M3f1's regression, each passing as many tests as
    there (888). The build output of each suite was removed after its run, and that of the superseded
    `legacy-routes-tests-01/` to `-03/` (log 4278).
  - `Package.resolved` had the same digest before and after.
- **Requirements:**
  - API-01 in part: a paired device's v1 change to tasks, ideas, captures and preferences reaches Core's records only
    through the ledger's decision, with admission and the domain projection's rules.
  - MIG-03 in part: a v1 request converts deterministically; a refused child keeps nothing, and the steps before it
    convert again to the same identities and bytes.

## R2-DEC-42 — M3f3a: agenda actions and notification receipts through Core's converter

- **Origin.**
  - Plan §5.2 (O-4) lists plan blocks, event proposals, reminders, notification actions and receipts among the frozen
    v1 requests that Core's converter turns into ledger work. M3f2 converted tasks, ideas, captures and preferences
    (R2-DEC-41). This record covers the first part of the third step of `notes/m3f-design.md` (§10, §11), decided on
    27 December 2026: a paired device's actions on plan blocks, reminders, notifications and event proposals, and its
    notification receipts. M3f3b adds the brief's regeneration and captured-page retrieval as guarded Core jobs, and
    M3f4 opens v1 to legacy devices on the device listener, which answers them `426` until then (R2-DEC-17).
  - No third-party dependency changes. `LisaSyncProtocol` gains the purpose `lisa-legacy-plan-review-v1`, its digest
    `AgendaDigests.legacyPlanReview(plan:revision:)` and the resolvable members of the agenda types; `LisaCoreLedger`
    reads a planning child's register; `LisaCoreDomain` gains the agenda children's builders and shares
    `DomainProjection.suggestionFacts`, taken unchanged out of the rejection's rule; `LisaAPI` gains the five
    families and the converter's owner settings, and now depends on the package's `LisaPlanning` (R1's move rules)
    and `LisaDelivery` (R1's receipts); `LisaHost` gives the converter its configured owner settings.
  - `docs/SYNC-PROTOCOL.md` ("Legacy agenda families at Core (M3f3a)" and the table of digests), `docs/SECURITY.md`
    ("Legacy agenda actions (M3f3a)") and `docs/API.md` (Core mode) state the rules.
- **Decided.**
  - **A v1 agenda action is schema 1's agenda verb, and Core's projection makes its effects.** A planning action, a
    reminder occurrence's action and a proposal decision are the verbs enrolled devices use (M3b2, R2-DEC-13), so
    Core replans, schedules reminders, settles disputes and audits by the device as it does for them. The converter
    writes only what schema 1 cannot carry.
  - **Every fact the action reviews is Core's at the decision.** A v1 request names its record and what to do, never
    what it saw. The plan, its revision and the plan review digest, the work and its record's revision, the
    suggestion fingerprint of the work's agreed planning facts, the register's candidates and the block's state, the
    reminder's occurrence and a snooze's end, and the proposal's review digest are in the decision's resolution
    (R2-DEC-40). Only the verb, a move's `change` and a proposal decision's `revision` come from the request; the
    agenda types' resolvable members say so in the protocol.
  - **The plan review digest is over the plan's identifier and revision** (`lisa-legacy-plan-review-v1`): a v1
    device reviewed Core's stored plan at the revision it named and nothing more, and Core made that plan (`producer`
    `core`). The child's precondition holds the request to that revision.
  - **One block is one part of its work's register.** A planning child's segment is the block alone: its identifier
    as the lineage and its whole minutes, 1 to 1440. An action on one part of a split task never releases another
    through the register's supersession.
  - **The register is read where the reducer keeps it.** The ledger reads a planning child's register on its work, at
    the key that a first merge view of the child gives (`MergeRouting`), and observes all its candidates as `intent`.
    More than one is a dispute that waits for the owner (M3b2), not a conflict record, and the child is refused
    `conflicted` (`426`): a v1 app cannot see the dispute. The builder lists at most 32 candidates, so a larger
    register is still refused as `conflicted` rather than failing the payload's schema.
  - **R1's checks, their order and R1's texts are kept,** through R1's own error values and move rules over Core's
    plan, calendar and effective settings: a block's body rules, the plan, its revision, the block, a calendar event,
    then a move's rules, the owner's zone before a past day; a reminder, its revision, a finished reminder; the
    notification; at most 200 receipts; a match's occurrence identifier, the proposal, its revision, the occurrence,
    R1's transition rules.
  - **The owner's effective settings are the host's configured ones with Core's preferences over them,** read in the
    conversion's transaction (`EffectiveSettings.overlay`), as `DomainProjection` reads them. The host gives the
    converter its configured settings.
  - **What schema 1 cannot carry stays at Core, in the same step:** a completed reminder's R1 state (audited
    `reminder.complete`), a confirmed match with its occurrence (`proposal.reviewed`; calendar occurrences never leave
    Core), the device's receipt, recorded before a notification's action and kept when the action is refused, another
    subject's acknowledgement with R1's resolution and audit, and a batch of receipts in one transaction.
  - **A completed reminder completes its task in a second step** while the task is active, with R1's transition rule
    first; a refusal keeps the reminder's action, as R1's separate transaction did.
  - **A block of deleted work is `404` "the task was deleted" (or idea),** before any child: Core holds no work to act
    on. A block, reminder or proposal whose identifiers schema 1 cannot carry, an occurrence key over 128 bytes and a
    correction of an event proposal, which schema 1 lacks, are `426`.
  - **Agenda answers are not recorded.** A plan shows calendar events, and a reminder, a notification result or a
    proposal shows an event's or a proposal's title; their deletions at Core are local and clear no recorded answer.
    A retry renders the current plan, reminder, notification result or proposal, or `404` once the record is gone.
    Refusals keep their bodies, which hold only R1's texts. A batch of receipts answers `204` again; added after
    review, its retry renders that answer rather than replaying a recorded empty body, which only Foundation's
    handling of an empty value kept from reading as a cleared body and answering a deletion's `404`.
- **Deliberate differences from R1** (stated in `docs/SYNC-PROTOCOL.md` and `docs/API.md`):
  - A block action on today's or a later plan plans the day again at once, as Core does for enrolled devices
    (R2-DEC-13): a rejected block leaves the plan and a deferred one returns as a suggestion, as R1's next computation
    would have done.
  - A rejection is remembered only when no planning fact of the work is in conflict, as for enrolled devices.
  - A completed reminder's occurrence is closed canonically as acknowledged, and Core's record keeps R1's `completed`
    state: two audits.
  - A confirmed match is an acceptance canonically, then R1's match at Core: the proposal's revision advances by two,
    with two audits. Dismissing a dismissed proposal, or confirming the same match again, changes nothing at Core.
  - A snooze ends at the latest end that any of the owner's devices chose, by the merge rule.
  - A correction of an event proposal and an action on a disputed block are `426`; an action on a block of deleted
    work is `404`.
- **Rejected.**
  - A plan review digest over the plan's content: a v1 device saw only the rundown, which carries no digest, and its
    request names the plan's identifier and revision, which the precondition holds.
  - Taking reviewed facts from the request: a v1 request carries none, and a device must not bind a fact it did not
    see.
  - The work's whole register for the date, without a segment: accepting a second part of a split task would release
    the first.
  - Recording agenda answers with the items they show: they show calendar events and event proposals, whose
    deletions are local to Core and clear nothing.
  - Answering a disputed block `409`: a v1 client reloads and retries on `409`, and would retry indefinitely.
- **Recorded limitations.**
  - Only in-process callers reach the converter until M3f4: the device listener answers v1 with `426` (R2-DEC-17).
  - Brief regeneration and captured-page retrieval answer `426` until M3f3b, and the device's push, status,
    preference and removal routes until M3f4.
  - Snooze minutes come only from the host's configuration, as in R1: no preference sets them.
  - Everything ran on Linux with synthetic data and an R1 device paired in process. No Apple platform, R1 app or
    physical device took part.
- **Obligations on later milestones.**
  - M3f3b: the brief's regeneration and captured-page retrieval as guarded Core jobs.
  - M3f4: v1 for legacy devices on the device listener, the device's push, status, preference and removal routes, and
    R1's `LisaClient` end to end.
  - M3h: harness cases and matrix rows (API-01, MIG-03) for the agenda families.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, over
  real Core databases through the production host, converter, ledger and domain projection, with a v1 device paired
  in process by R1's own pairing. No Apple platform, R1 app, physical device, live provider or external network took
  part.
  - The four agenda families built without warnings (log 4281); lint found one long line (log 4282), wrapped before
    anything ran (log 4283). The receipts family, which the design's steps place in M3f3 and its first split had left
    out, then built without warnings (log 4284), with lint clean (log 4285). After review, a retry of a batch of
    receipts renders its `204` again ("Agenda answers are not recorded" above): built without warnings (log 4286),
    with lint clean (log 4287), on the sources of `notes/m3f3a-working-tree-01.sha256`.
  - `legacy-agenda-tests-01/` built with one warning of its own (log 4288) and failed 1 of its 30 tests in both runs
    (logs 4289, 4290), whose expectation was wrong: Core records planning intents that disagree as a dispute that
    waits for the owner, never as a conflict record, so a member's operation concurrent with the device's earlier one
    is accepted. `legacy-agenda-tests-02/` expects that and checks the dispute, its audit and the block returned to a
    suggestion; it built without warnings (log 4291) and passed 30 tests in 5 suites twice (logs 4292, 4293).
  - Mutation checks of the ten files, each mutation alone, in `package` mode; every source was restored with its
    digest (`notes/m3f3a-mutations.md`):
    - `mutations-65/` (logs 4294–4395, from 12:10:35Z to 12:29:36Z): 102 mutations against `legacy-agenda-tests-02/`.
      94 failed a test and 8 survived, since no test reached what they change (summary in log 4396). `-03/` adds a
      test for each and did not build (log 4397): a test compared a proposal's match state with a case that carries
      the time of the report. `legacy-agenda-tests-04/` compares the state's name; it built without warnings (log
      4398) and passed 36 tests in 6 suites twice (logs 4399, 4400). Its tests of the plan review digest compare it
      with `notes/m3f3a-plan-review-vectors.txt`, computed with Python's hashlib apart from the Swift code.
    - `mutations-66/` (logs 4401–4408, from 12:34:23Z to 12:36:01Z): the eight survivors against
      `legacy-agenda-tests-04/`. Each failed the test written for it (summary in log 4409), so all 102 fail a test.
  - The regression (`regression-m3f3a/run.sh`, logs 4410–4482, from 12:36:21Z to 13:11:04Z), on the sources of
    `notes/m3f3a-working-tree-01.sha256`: the ten sources and the four documents it records had the same digests
    before and after (log 4410); lint (log 4411), the build with 0 warnings (log 4412), the R1 suite of 376 tests in
    66 suites (log 4413) and the harness, 28 PASS (logs 4414–4415, `harness-42/`). 33 suites built without warnings
    and passed 965 tests: `legacy-agenda-tests-04/` (36), `legacy-routes-tests-05/` (41), which is `-04/` with its
    one converter given the host's configured owner settings, and the other 31 of M3f2's regression, each passing as
    many tests as there (888). By the owner's instruction of 27 December 2026 nothing was removed: each suite's build
    output was kept, and the free space of both volumes after each suite is in log 4482; 62,230 MB stayed free under
    `.tmp/`, and 909 MB on the repository's volume.
  - `Package.resolved` had the same digest before and after.
- **Requirements:**
  - API-01 in part: a paired device's agenda actions reach Core's records only through the ledger's decision, with
    admission and the domain projection's rules; its receipts only through R1's delivery rules, for its own
    deliveries.
  - MIG-03 in part: a v1 agenda action converts deterministically, with every reviewed fact Core's at the decision; a
    refused child keeps nothing, and the steps before it convert again to the same identities and bytes.

## R2-DEC-43 — M3f3b: brief regeneration and captured-page retrieval as Core's guarded jobs

- **Origin.**
  - Plan §5.2 (O-4) lists brief regeneration and captured page retrieval among the frozen v1 requests: "Guarded Core
    jobs with replay identity and send uncertainty. One daily identity." The plan's rules for possible sends apply:
    a restart after a possible send is uncertain, with no blind retry, and an explicit new request is the new
    attempt. This record covers the second part of the third step of `notes/m3f-design.md` (§13, §14), decided on 27
    December 2026. M3f4 opens v1 to legacy devices on the device listener, which answers them `426` until then
    (R2-DEC-17).
  - No third-party dependency changes and no schema change. `LisaAPI` gains `LegacyJobs.swift` and the two families;
    `LisaAgenda`'s `BriefService` and `LisaApplication`'s `CapturedPageService` give their parts to Core's converter
    as package API, through which R1's own paths now run unchanged; `LisaCoreLedger` gains
    `LegacyWriteContext.abandon()`; `LisaHost` gives the converter its page service.
  - `docs/SYNC-PROTOCOL.md` ("Legacy jobs at Core (M3f3b)"), `docs/SECURITY.md` ("Legacy jobs (M3f3b)") and
    `docs/API.md` (Core mode) state the rules.
- **Decided.**
  - **Both are Core's jobs: parents without children.** Neither writes a record that replicates: briefs, news items,
    evidence, raw pages and audit records are Core's own, so schema 1 carries nothing of them. Each request is a
    parent of the device's scope, request ID and R1's fingerprint (M3f2), run by R1's rules at Core with the device
    as principal, and audited by the device.
  - **A regeneration composes in the conversion's transaction,** with the owner's effective settings (R2-DEC-42) and
    R1's template composer, as the next version of the day's one brief, one per local date and zone. It sends
    nothing, so the brief commits with its request and its answer. `BriefService.compose(_:owner:now:in:)` is R1's
    composition in the caller's transaction, and R1's own regeneration calls it.
  - **R1's date and body rules:** a `date` that is not a local date is `400`, recorded; a body that does not decode is
    ignored, as R1 ignores it, and the day is the owner's local date.
  - **A regeneration records its brief's identifier, not its body.** A brief shows emails, events and news, whose
    deletions at Core clear no recorded answer. A retry renders the brief its request composed, as Core holds it
    then, or `404` "the brief was deleted".
  - **A composition that fails** keeps nothing of the conversion's transaction. R1's failure is recorded on the day's
    brief after it (`BriefService.recordFailure(_:zone:reason:now:in:)`, its last good content kept), and the failure
    is answered as R1 answers it (`500` for a record that cannot be read), recorded nowhere, so a retry composes
    again.
  - **A retrieval runs R1's checks in R1's order, then records its attempt before the page is read.** One transaction
    checks the body's size, a host without a reader, the capture, a link that is never read, the item and the page
    service's claim, which the owner's reads share, then commits the parent `converting`, without children. Its
    refusals are recorded as their answers, except the `503`s of a host without a reader and of a read in progress,
    which R1 never records.
  - **The page is read outside any transaction, under the claim,** by the host's reader for connectors. One
    transaction then keeps it by R1's rules (`CapturedPageService.record`, which checks again that the page was not
    read meanwhile) and records the answer, so a kept page and its answer commit together. The raw page is written
    first and removed when that transaction fails or R1's check refuses the page.
  - **A lasting failure is R1's outcome,** recorded: `200` with the failure, and the item unread. **A temporary one**
    (R1's retryable classes) withdraws the attempt (`abandon()`: only a `converting` parent without children is
    removed) and answers R1's `503`, so a retry reads again. Both keep R1's audit by the device. The site's wait is
    counted from the clock's time of the failure, not from the ledger's milliseconds, which are floored from it and
    can fall one short.
  - **A retrieval records its outcome's facts, not the page:** the characters kept, whether the text was cut, and a
    failure's class and summary. A retry renders them over the capture and its item as Core holds them then, or
    `404` "the capture was deleted" or "the news item was deleted".
  - **Send uncertainty.** A retrieval found `converting` with no attempt reading for it may have asked the site
    already: Core stopped, or could not keep what it read, between the attempt's record and its answer. Core never
    reads the page again for that request. It records and answers `409` `conflict` from a template, marked
    `Lisa-Replayed`, as the earlier attempt's outcome. Asking again, under a new request ID, is the explicit new
    attempt.
  - **Neither job is left converted.** Each records its answer with its last transaction, so a parent of either found
    `converted` answers `500` and stays as it is.
- **Deliberate differences from R1** (stated in `docs/SYNC-PROTOCOL.md` and `docs/API.md`):
  - A regeneration's and a retrieval's `200` are rendered again from Core's records on a retry, where R1 replays the
    recorded body: the brief as it is then, the outcome over the capture and item as they are then, or their
    deletion's `404`.
  - A retry of an attempt that was recorded and never answered is `409`, recorded, without reading the site again. A
    new request ID is the new attempt.
  - A conflict in a composition is its failure: Core composes in the conversion's write transaction, where no other
    write intervenes, so R1's one retry after a conflict is not taken.
  - A composition's failure is never recorded, whatever its answer, where R1 records one it answers `404` or `409`. A
    composition reads by query, never by identifier, and updates only the brief it read in the same transaction, so
    neither answer is expected.
  - A failure to record a composition's failure is logged, and the answer is still the composition's.
- **Rejected.**
  - Recording the jobs' whole answers: a brief shows emails, events and news, and a retrieval the item's title and
    address, whose deletions at Core clear no recorded answer.
  - Rendering a regeneration's retry from its day in the owner's current zone, with the parent's creation time for a
    request without a date (design §13): a retry after the owner changed the zone answered `404`. Found while writing
    the suite; the recorded identifier needs no creation time, so the ledger gains only `abandon()`.
  - Reading the page inside a transaction: the ledger would be held over the site's answer, and an interrupted read
    would leave no record that the site may have been asked.
  - Reading again on a retry of an interrupted attempt: the site may have been asked already, and the plan forbids a
    blind retry.
  - Recording a temporary failure: R1 never records its `503`, and a retry must read again.
  - Counting the site's wait from the ledger's millisecond time: the wait could grow by a second.
- **Recorded limitations.**
  - Only in-process callers reach the converter until M3f4: the device listener answers v1 with `426` (R2-DEC-17).
  - The device's push, status, preference and removal routes answer `426` until M3f4.
  - The site was an HTTP client scripted in process. No external network, live site or provider took part.
  - Everything ran on Linux with synthetic data and an R1 device paired in process. No Apple platform, R1 app or
    physical device took part.
- **Obligations on later milestones.**
  - M3f4: v1 for legacy devices on the device listener, the device's push, status, preference and removal routes, and
    R1's `LisaClient` end to end.
  - M3h: harness cases and matrix rows (API-01, MIG-03) for the jobs.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys and data, over
  real Core databases through the production host, converter, ledger, brief composer and page service, with a v1
  device paired in process by R1's own pairing, and the host's page reader asking a site scripted in process at the
  HTTP client. No Apple platform, R1 app, physical device, live provider, live site or external network took part.
  - The sources (log 4485) built without warnings (log 4486); lint found one long line (log 4487), and two lines of
    `CapturedPageService.swift` were wrapped before anything ran: lint clean (log 4488), built without warnings (log
    4489). While the suite was written, a retry rendered from its day in the owner's current zone answered `404` once
    the owner changed the zone (Rejected above), and reading showed that the ledger's milliseconds, floored from the
    clock's time, can fall one short of it. So a regeneration records its brief's identifier, and the site's wait is
    counted from the clock's time (log 4490): built without warnings (log 4491), with lint clean (log 4492).
  - `legacy-jobs-tests-01/` built without warnings (log 4493) and passed 26 tests in 2 suites, one for each job,
    twice (logs 4494, 4495).
  - Mutation checks of the seven files, each mutation alone, in `package` mode; every source was restored with its
    digest (`notes/m3f3b-mutations.md`):
    - `mutations-67/` (logs 4496–4564, from 13:55:25Z to 14:09:40Z): 69 mutations against `legacy-jobs-tests-01/`.
      60 failed a test and 9 survived, since no test reached what they change (summary in log 4565). k18, which
      counts the site's wait from the ledger's milliseconds, survived because the suite's clock keeps whole
      milliseconds and its failure came at a whole second, whose floor is exact. The comment above the failure's
      time, which called it "unrounded", was then corrected to say why it is kept (log 4566, lint clean in log 4567),
      giving `notes/m3f3b-working-tree-02.sha256`. `legacy-jobs-tests-02/` adds a test for each survivor, among them
      the site's wait at an instant whose floored milliseconds fall one short, `120` for the device as for R1. It
      built without warnings (log 4568) and passed 32 tests in 3 suites twice (logs 4569, 4570).
    - `mutations-68/` (logs 4571–4579, from 14:12:57Z to 14:14:54Z): the nine survivors against
      `legacy-jobs-tests-02/`. Eight failed the test written for them. j08, which removes R1's date shape check before
      `LocalDate`'s, survived (summary in log 4580): it is equivalent, since both read the same digits and `LocalDate`
      takes no date the shape check refuses, which `legacy-jobs-tests-02/` checks for every year from 1 to 9999,
      every month and the days that bound each month. So 68 of the 69 fail a test, and j08 changes no answer.
  - The regression (`regression-m3f3b/run.sh`, logs 4581–4655, from 14:15:14Z to 14:26:20Z), on the sources of
    `notes/m3f3b-working-tree-02.sha256`: the seven sources and the four documents it records had the same digests
    before and after (log 4581); lint (log 4582), the build with 0 warnings (log 4583), the R1 suite of 376 tests in
    66 suites (log 4584) and the harness, 28 PASS (logs 4585–4586, `harness-43/`). 34 suites built without warnings
    and passed 997 tests: `legacy-jobs-tests-02/` (32) and the 33 of M3f3a's regression, each passing as many tests
    as there (965). By the owner's instruction of 27 December 2026 nothing was removed: each suite's build output was
    kept, and the free space of both volumes after each suite is in log 4655; 55,681 MB stayed free under `.tmp/`,
    and 897 MB on the repository's volume.
  - `Package.resolved` had the same digest before and after.
- **Requirements:**
  - API-01 in part: a paired device's brief regeneration and page retrieval reach Core's records only through the
    converter, with admission, R1's principal rule and R1's checks; a page is read under the claim the owner's reads
    share.
  - MIG-03 in part: a v1 job keeps its replay identity, and an attempt that may have asked a site is never repeated
    for the same request.

## R2-DEC-44 — M3f4: v1 for legacy devices on the device listener

- **Origin.**
  - Plan §5.2 (O-4): "No v1 request bypasses R2 admission"; for the device's push, status, preferences and removal,
    "Scope to authenticated legacy device. Revoke through owner authority or self-unpair. Upgraded devices use v2 for
    registration/reporting"; and "Exercise actual frozen queue behavior including pending 401/503, terminal failures
    and conflicts." R2-DEC-17 kept v1 closed to devices until the converter exists, and R2-DEC-41 to -43 left M3f4
    v1 for legacy devices on the device listener, legacy pairing, the device's routes, `lisaCode` on the listener's
    `426` and R1's `LisaClient` end to end. This record covers the fourth step of `notes/m3f-design.md` (§15, §16),
    decided on 27 December 2026.
  - No third-party dependency changes and no schema change. `LisaDevices`' `DeviceService` gives its push, status,
    preference and revocation steps to Core's converter as package API, through which R1's own paths now run
    unchanged; `LisaAPI` gains the four device families, the converter's push policy and admission check, and the
    pairing's wait; `LisaHost` opens the listener and gives the converter the host's push policy.
  - `docs/SYNC-PROTOCOL.md` ("v1 for legacy devices (M3f4)"), `docs/SECURITY.md` ("Legacy devices on v1 (M3f4)"),
    `docs/API.md` (Core mode), `docs/SETUP-LINUX.md` (its development note) and `config.example.json5` (Core mode)
    state the rules.
- **Decided.**
  - **v1 opens to legacy devices, always, in Core mode.** The listener for devices answers `/v2` with Core's member
    API and every other request with v1's router, as an R1 host does, after the held gate. The host builds Core's API
    with `legacy: "open"`; no setting closes it, since the plan names no owner switch and R2-DEC-17 tied the opening
    to the converter. `CoreDeviceAPISettings`' own default stays `closed`. R2-DEC-41's `lisaCode` on the listener's
    `426` is discharged: the listener no longer answers v1 with a `426` of its own, and every `426` a v1 app gets is
    the converter's, with `lisaCode`.
  - **Authority stays apart.** v1 authenticates only R1's device credentials and `/v2` only members, so a member's
    credential is `401` on v1, a client certificate grants nothing there, and a v1 credential is `401` on `/v2`.
    Pairing makes an R1 registration only: no roster entry, transport leaf, member credential or capability.
  - **A pairing waits while admission is closed.** Core's ledger checks admission only for its decisions on the
    routed types; a device registration is one of Core's own records, which are written while admission is closed.
    So R1's pairing handler asks the converter first (`LegacyConverter.requireAdmission()`), before the code is
    checked: `503` `unavailable` with `retryAfterSeconds` 5, and the code is kept for a pairing once admission opens.
    On an R1 host nothing changes.
  - **Reads are served while admission is closed,** as the owner's are and as `/v2` serves them (R2-DEC-15). A
    rundown or a brief may plan or compose the day at Core, which writes only Core's own records. A held host still
    answers every v1 request but health with `503`, now on both listeners.
  - **The device's own registration: four families, parents without children.** `v1_push_registration`,
    `v1_notification_status`, `v1_device_preferences` and `v1_device_remove`, noun `device`. A registration, its
    deliveries and R1's audit records are Core's own, which schema 1 does not carry. Each family is one step in the
    conversion's transaction, made of R1's own steps (`DeviceService.pushToken`, `registerPushToken`,
    `reportNotificationStatus`, `updatePreferences` and `revoke`, which take the transaction and the time; R1's
    services call them in their own transactions), in R1's order of checks.
  - **R1's refusals, recorded as R1 records them.** `400`, `403`, `404` and `409` are recorded; any other failure,
    such as a device removed meanwhile (`401`) or storage, keeps nothing and is recorded nowhere.
  - **A device removes only itself:** another is `403` with R1's text, before anything is read. The revocation and
    the cancellation of its pending deliveries are one transaction, and its credential stops at once.
  - **Answers are R1's, rendered from Core's records after the follow-ups** (the device, `200`, `isCurrent` true, or
    its preferences, `200`), and recorded with their body: R1 replays its body, and a device's registration is no
    canonical item that a deletion clears. A replay without a body (none in M3) renders the current registration for
    a success and is `500` otherwise, never an empty success.
  - **The converter takes the host's push policy** (`notifications.apns`), by default none, as R1's application does.
  - **The device's own changes wait while admission is closed,** as every converted change does: `503` with 5
    seconds, from one constant (`LegacyConverter.closed`) that the pairing's wait shares.
- **Deliberate differences from R1** (stated in `docs/SYNC-PROTOCOL.md` and `docs/API.md`):
  - Two `403` refusals come from templates, where R1 repeats the app identifier sent: "the app identifier is not
    configured for notifications" and "the app identifier is not the identifier of the paired app". An unknown
    category is "unknown notification category", without the name R1 repeats.
  - A removal revokes the device and cancels its deliveries in one transaction, where R1 uses two, the revocation
    first.
  - A pairing while admission is closed is `503` and keeps its code.
  - The device's own changes wait (`503`) while admission is closed.
  - The device listener answers `/admin/core` as v1's unknown route, where it answered `426`.
- **Rejected.**
  - An owner setting that keeps v1 closed: the plan names none, and R2-DEC-17 tied the opening to the converter.
  - Relying on Core's admission check at the pairing's write (design §15): Core's own records are written while
    admission is closed, so the pairing would have gone through. Found while reading for the suite.
  - Refusing a legacy device's reads while admission is closed (design §15): `/v2` serves reads then (R2-DEC-15), and
    the owner's v1 reads are served too.
  - Keeping R1's two transactions for a removal: a failure between them would leave a removed device with pending
    deliveries, and the converter records a request with its effects in one transaction.
- **Recorded limitations.**
  - An updated app does not move to `/v2` yet: "Upgraded devices use v2 for registration/reporting" needs the legacy
    link (M9). In M3 no legacy device is a member.
  - R2-DEC-24's M3f obligation, that names the converter carries into the roster keep to one line, passes to M9:
    only the legacy link carries a name into the roster.
  - R1's `LisaClient` ran on Linux over a curl transport, the tests' substitute for URLSession, which refuses custom
    trust on Linux. No Apple platform, R1 app or physical device took part.
- **Obligations on later milestones.**
  - M3h: harness cases and matrix rows (API-01, MIG-03) for v1 on the device listener and the device's routes.
  - M9: the legacy link: an updated app's move to `/v2` for registration and reporting, and R2-DEC-24's one-line
    names.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic keys, certificates and
  data, over real Core databases through the production host, network server, converter, ledger and device service,
  with v1 devices paired by R1's own pairing in process and over loopback TLS, an R1 host opened beside Core's to
  compare answers, and R1's frozen client (`LisaAPIClient` and `OfflineQueue`, unchanged) over curl (OpenSSL), the
  tests' substitute for URLSession, which on Linux refuses a custom server trust evaluation. No Apple platform, R1 app,
  physical device, APNs, live provider or external network took part.
  - The sources (log 4660) built without warnings (log 4661), with lint clean (log 4662). R1's two refusals of a push
    registration name the app identifier that the app sent, and Core's answers never repeat what an app sent, so both
    became templates (`routes-02.py`, log 4663): built without warnings (log 4664), lint clean (log 4665). Reading for
    the suite showed that closed admission does not by itself refuse a pairing, which writes only Core's own records,
    so the pairing asks the converter first, before its code is checked (`converter-02.py` and `handlers-01.py`, log
    4666): built without warnings (log 4667), lint clean (log 4668). These are the sources of
    `notes/m3f4-working-tree-01.sha256`.
  - `legacy-device-tests-01/` built without warnings (log 4669) and passed 17 tests in 3 suites (log 4670): the
    device's routes in process, with R1's answers compared with an R1 host's; v1 on the listener for devices over
    loopback TLS with curl pinned to Core's key; and R1's client end to end over the same TLS.
  - Mutation checks of the seven files, each mutation alone, in `package` mode; every source was restored with its
    digest (`notes/m3f4-mutations.md`). `mutations-69/` (logs 4671–4730, from 15:31:18Z to 15:42:29Z): 60 mutations
    against `legacy-device-tests-01/`, every one of which failed a test (summary in log 4731), so no survivor needed a
    test. The note says what was not mutated and why: refusals that an authenticated device cannot reach through the
    router, guards on raw values that decoding already ensures, and the pairing gate's place before the body is
    decoded, which no test or document states.
  - Five suites expected what M3f4 changes on purpose, so each has a copy saying why, with nothing else changed
    (`copies-01.py`, log 4732; `copies-02.py`, log 4741): `host-core-tests-05/` (the capability `open`, and v1 on the
    listener for devices answering as v1 does, `401` without a device's credential and `404` for no route),
    `core-admin-tests-09/` and `core-invitations-tests-09/` (Core's administration on that listener is v1's unknown
    route, `404`, where it was `426`), `legacy-routes-tests-06/` (every change that R1 records for replay has a family,
    and a push registration of an app identifier that the host does not allow is R1's `403`, recorded and replayed,
    where it was `426`) and `restore-tests-06/` (over TLS on the listener for devices too, which M3f4 routes through the
    hold, a held host's v1 lets only its health check through, to `401` without a credential, and answers every other
    v1 request, pairing and an administration route among them, with the hold's `503`). Each built without warnings
    and passed: 35, 35, 20 and 41 tests (logs 4733–4740) and 33 tests (logs 4742–4743).
  - `config.example.json5`'s comment was applied before the regression, since the R1 suite's configuration tests read
    the file (log 4744), giving `notes/m3f4-working-tree-02.sha256`.
  - The regression (`regression-m3f4/run.sh`, logs 4745–4821, from 16:03:03Z to 16:12:02Z), on the sources of
    `notes/m3f4-working-tree-02.sha256`: the seven sources, the configuration and the five documents it records had
    the same digests before and after (log 4745); lint (log 4746), the build with 0 warnings (log 4747), the R1 suite
    of 376 tests in 66 suites (log 4748) and the harness, 28 PASS (logs 4749–4750, `harness-44/`). 35 suites built
    without warnings and passed 1,014 tests: `legacy-device-tests-01/` (17) and the 34 of M3f3b's regression, with
    the five copies in place of those they follow, each passing as many tests as there (997;
    `notes/m3f4-cmp-m3f3b.txt` and `notes/m3f4-cmp-m3f4.txt` hold the two counts). By the owner's instruction of 27
    December 2026 nothing was removed: each suite's build output was kept, and the free space of both volumes after
    each suite is in log 4821; 45,953 MB stayed free under `.tmp/` (47,767 MB before the suites), and 894 MB on the
    repository's volume.
  - `Package.resolved` had the same digest before and after.
- **Requirements:**
  - API-01 in part: in Core mode every v1 request on the device listener is v1's, with R1's credential and checks,
    and a paired device's change reaches Core's records only through the converter, with admission.
  - MIG-03 in part: R1's frozen client pairs, reads and flushes its queue against Core, with conflicts, terminal
    failures and pending `401` and `503`.

## R2-DEC-45 — M3g: raw cleanup after a committed deletion

- **Origin.**
  - Plan §3.4: "Bound physical cleanup, use secure deletion and WAL checkpoint/truncation with reader monitoring.
    Distinguish logical suppression, raw cleanup and storage outside Lisa's control", with recoverable edits retained
    separately "before retiring dependent payloads including entire signed envelopes that cannot be redacted in
    place", and "Do not promise retroactive erasure of inaccessible copies."
  - R2-DEC-10's M3 obligation: a replica keeps a deleted item's signed envelopes and its search index keeps the
    item's terms; M3 must retire the envelopes, keeping the owner's recoverable edits separately with minimal decision
    metadata, purge the index terms (FTS5 `secure-delete`, else a bounded `optimize`), and schedule truncating
    checkpoints with reader monitoring. R2-DEC-11's: "M3g and maintenance. Schedule truncating checkpoints after
    deletions." R2-DEC-40 left R1's replay records of the owner's v1 in Core mode, which keep response bodies after a
    deletion of an item a body shows, to "M3g or M4".
  - This record covers M3g, as `notes/m3g-design.md` planned it from a read-only survey and a probe of SQLite 3.46.1
    (log 4827), decided on 27 December 2026. It discharges those three obligations and decides R2-DEC-40's open item:
    M3g.
  - No third-party dependency changes. The replica's schema moves to 2, by an append-only migration from 1; Core's
    schema does not change. `LisaSQLite` gains a bounded truncating checkpoint (`SQLiteCheckpoint.swift`);
    `LisaReplicaStore` raw cleanup (`ReplicaCleanup.swift`) and the changes to schema, installation, storage,
    projection and queries it needs; `LisaSyncEngine` the cleanup passes; `LisaCoreLedger` Core's cleanup marks,
    deleted identifiers and log truncation (`LedgerMaintenance.swift`); `LisaAPI` the owner's replay guard and rewrite
    (`OwnerReplays.swift`, `APIRouter.swift`); and `LisaHost` the cycle's cleanup (`HostCore.swift`).
  - `docs/SYNC-PROTOCOL.md` ("Raw cleanup after a committed deletion (M3g)"), `docs/REPLICA.md`, `docs/SECURITY.md`
    ("Raw cleanup after a deletion (M3g)"), `docs/OPERATIONS.md` and `docs/API.md` (Core mode) state the rules.
- **Decided.**
  - **Three stages, kept apart.** Logical suppression stays first and unchanged: a verified tombstone hides the item
    at once and for good (M2). Raw cleanup removes the item's content from the database and its write-ahead log, in
    bounded steps. Storage outside Lisa's control (backups taken before the deletion, devices not yet synchronized,
    exports, and what the file system or the storage device keeps of freed pages) is beyond it, and the documents say
    so; no retroactive erasure is promised.
  - **A retired envelope keeps its row.** Retiring empties the signed bytes and sets `retired_ms`; identity, digest,
    dependencies, ranges and decision stay, so replay identity holds: a copy delivered again stays a duplicate instead
    of bringing its bytes back. `signed` stays NOT NULL, so a retired row holds an empty blob, which no signed
    envelope can be. A delete keeps its envelope: it carries no content, and holds and relay need it.
  - **Bounded passes in the engine.** `cleanUpDeletions` retires at most `maximumOperations` envelopes per
    transaction (256 by default; at least one), with as many bases, and reports whether work remains. The engine runs
    it after installing and releasing, at most `cleanupPasses` (4) passes of `cleanupBatch` (256) per reconciliation,
    yielding between passes; passes left over set `remainingWork`. Every step is durable on its own, so a restart
    resumes where it stopped.
  - **Recoverable edits, apart and local.** An envelope that holds the owner's edit left without effect is copied to
    `recoverable_edits` in the transaction that retires it: local work, other than a delete, that Core never decided,
    rejected, or decided only after the deletion took the item. It keeps the entity, the verb, the payload as signed,
    the deletion and the times saved and kept: the minimal decision metadata R2-DEC-10 asked for. Received work is not
    kept, since its origin keeps its own, and work that took effect went with the item. Recoverable edits are never
    indexed, projected or sent, and stay until the owner discards one.
  - **Nothing a tombstone covers is stored again.** Installing a tombstone removes the item's base from every
    generation, a staging one included, where it removed only the installing generation's; a state of the item that
    arrives later, such as one on a snapshot page cut before the deletion, is skipped; and work received for the item
    after its deletion is stored already retired, without its content. Retired rows are never read: the view, the
    references it follows, `signedOperation`, travel to peers and submission to Core all skip them.
  - **Index terms leave at the deletion.** The replica uses FTS5 `secure-delete` where the library has it. It does
    not rely on a version number: it asks for the option at creation, at migration and at every open while the
    library has refused it, and records the outcome. A refusal is SQLite's generic error (code 1); any other failure
    propagates. Without the option, each deletion that removes index rows makes an `optimize` due, and a migrated
    replica has one due for rows deleted under schema 1.
  - **The index's first secure delete commits with the option.** `raw-cleanup-tests-01` found, and probes confirmed
    (below), that on SQLite 3.46.1 a first secure delete in a transaction that rolls back leaves the index's format
    version at 4 in the database while the connection keeps 5 in memory, so its later deletes write secure-delete's
    layout under version 4, which SQLite's integrity check reports as a malformed index. The transaction that turns
    the option on therefore adds and deletes a throwaway row, so the first secure delete commits with it, at creation,
    at migration and when a later open takes the option. The mechanism is as observed, not read from SQLite's source.
  - **Truncating checkpoints that a reader delays but cannot cancel.** Every step that removes content marks a
    truncating checkpoint due. The storage step runs a due `optimize`, then `PRAGMA wal_checkpoint(TRUNCATE)` with the
    connection's busy timeout lowered to the step's bound (100 ms by default) and restored after. A blocked checkpoint
    stays due, and the replica keeps when readers first blocked it and how many steps they have, which its status
    reports; the engine's report says that readers blocked it, and a later step tries again.
  - **Deletion states.** `held`, `suppressed` and `cleaned` say where a deletion stands on a replica. `cleaned` is
    reported only when no envelope, base, view, index row or due step of the item remains, so it covers the replica's
    files and nothing outside them.
  - **Core truncates its log after its deletions.** Core's deciding transaction already clears the item from the
    ledger's tables (M3a), and `secure_delete` zeroes the pages it frees once they reach the database file. The host
    truncates Core's write-ahead log after every cycle in which the ledger changed since its last truncation, waiting
    at most 100 ms for readers; a blocked truncation is the cycle's problem, logged without content, and the next
    cycle tries again. Truncating after every cycle in which the ledger changed, not only after deletions, also covers
    a preference's removed values and late work decided on a deleted item, which the ledger clears too; a cycle in
    which nothing changed tries nothing, so a reader then delays nothing.
  - **The owner's v1 answers after a deletion (R2-DEC-40: M3g).** §3.4 names nested replay replies, and an owner's
    v1 creation otherwise keeps the item's text in Core's database for the retention days after its deletion, where
    M2's and M3g's canaries would find it. In Core mode an answer that shows an item Core holds as deleted is never
    replayed: a retry is answered as the converter answers a change to a deleted item, `404` "the item was deleted",
    marked `Lisa-Replayed`, never with an empty success. In the first cycle after a start and after each newer
    deletion, the host rewrites such records to that answer, 256 per transaction, keeping the key, fingerprint and
    expiry, so a retry is still not applied again. An answer shows an item when it is a success whose body names the
    item's identifier whole; R1's identifiers are lower-case UUIDs, and every entity type is checked. R1 and the
    converter give every item they create such an identifier, as does `EntityReference.random()`; one of another
    shape is not looked for (below). R1 mode is unchanged.
- **Rejected.**
  - Always purging terms with `optimize` instead of `secure-delete`: it rewrites the whole index after every deletion.
    It stays the path where the library lacks the option, and committing the first secure delete removes the defect
    that made it tempting.
  - Deleting a retired operation's row: replay identity, dependencies, ranges and decisions use it, and a copy
    delivered again would be stored with its bytes.
  - Rebuilding `operations` to let `signed` be NULL: one unbounded transaction rewriting every row.
  - Storing received work for a deleted item with its bytes until a pass retires them: its content would reach the
    files first.
  - Waiting the connection's busy timeout (5 seconds) for readers at each checkpoint.
  - For the owner's answers: an index of the items each recorded answer shows, written with it (a store migration and
    changes to R1's router for a rare event); deleting the records (a retry of a creation would create the item
    again); keeping the bodies until they expire; looking up a body's JSON string values instead of scanning it for
    whole identifiers (one inside a longer string would be missed, and a value that merely equals an identifier of
    any shape, such as a title, would answer an unrelated retry as deleted).
- **Recorded limitations.**
  - Storage outside the replica and Core: backups taken before a deletion, devices not yet synchronized, exports, and
    what the file system or the storage device keeps of freed pages. No retroactive erasure is promised.
  - The refusal of `secure-delete` by a library without it is not exercised: SQLite 3.46.1, the library here, takes
    the option. Apple platforms use the system SQLite, whose FTS5 was not checked for the option or for the first
    secure delete's behaviour (platform-dependent, unverified; M5).
  - A recorded answer that changed after the rewrite read it, or that a request racing the deletion recorded after the
    rewrite, keeps its body until the next deletion or start of the host, or until it expires. It is never replayed
    meanwhile: the guard reads Core's deletions at each retry.
  - An item that another client created over `/v2` under an identifier that is not a lower-case UUID is not looked
    for in the owner's recorded answers: an answer showing it keeps its body until it expires (30 days by default),
    and a retry replays it. Only tasks, ideas and captures can be deleted, and R1, the converter and
    `EntityReference.random()` give them lower-case UUIDs.
  - Retired work never goes to Core, not even where another item's undecided work depends on it. Lisa's engine
    signs such a dependency only when an intent names one, which no caller does today, but a crafted or foreign
    peer may: that work then waits at Core as on any dependency Core lacks.
  - Recoverable edits have no screen and no retention period yet; both are M5's.
  - A replica's cleanup runs when its engine reconciles; how often an app reconciles is M5's.
  - Everything ran on Linux with synthetic data. No Apple platform, physical device or R1 app took part.
- **Obligations on later milestones.**
  - M3h: harness cases and matrix rows (SYNC-07; S-19 and F-01, the replica's and Core's raw cleanup).
  - M5: the recoverable edits' screen and retention; FTS5 `secure-delete` and the first secure delete on Apple's
    SQLite; excluding the replica's file from device backups; scheduling reconciliation, and with it cleanup, on
    devices.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with SQLite 3.46.1, the library Swift
  links here, and synthetic identities and data, over real SQLite files: members' replicas through the production store
  and engine against Core's durable ledger, and Core through the production host, router and ledger. No Apple platform,
  R1 app, physical device or external network took part.
  - The design's probe of the library (`probe-fts-01/`, log 4827) and the M2 replica used as a fixture (log 4835)
    are in `notes/m3g-design.md`.
  - `raw-cleanup-tests-01/` (build 4836, run 4837) found a defect of the uncommitted sources: `cleanUpDeletions`
    read Core's decision without joining it; fixed, built (log 4838), lint clean (log 4839). Its second run (build
    4840, run 4841) found the first secure delete's behaviour above, traced with SQLite's integrity check of the
    failing replica (log 4842), a replay on Python's own connections that did not reproduce it (`probe-fts-02/`,
    log 4843), the index's terms and records (logs 4844, 4847), a comparison of a failing and a passing file (log
    4848), and two probes through the product (`probe-fts-03/`, logs 4845–4846; `probe-fts-04/`, logs
    4849–4850).
  - The sources (`notes/m3g-working-tree-01.sha256`) built without warnings (log 4851), with lint clean (log
    4852).
  - `raw-cleanup-tests-02/` built without warnings (log 4853) and passed 14 tests in 2 suites (log 4854): the
    store's schema 2 and the migration of a real schema-1 replica written by M2, staged and restored snapshots,
    both ways of purging the index, deletion states, restarts, recoverable edits, the bounded checkpoint and
    travel; and cleanup through the engine against Core's ledger, with canaries looked for in every table and
    file. `core-cleanup-tests-03/` built without warnings (log 4859) and passed 5 tests (log 4860): Core's marks
    and deleted identifiers, the owner's answers before and after the cycle's rewrite, which answers show a
    deleted item, R1 mode, and Core's truncation with a reader. Its copies 01 and 02 (logs 4855–4858) failed on
    mistakes of the tests only, which each copy's `Package.swift` states.
  - Mutation checks of the thirteen files, each mutation alone, in `package` mode; every source was restored with
    its digest (`notes/m3g-mutations.md`, which also says what was not mutated and why).
    - `mutations-70/` (logs 4861–4953, from 18:15:59Z to 18:44:33Z; summary 4954): 93 mutations, 72 failed a test
      and 21 survived. No replica that M2's runs kept (5,297 files) holds a deleted item's base (log 4955), so the
      test of such bases puts them back by hand. Copies with tests for 17 of the survivors, nothing else changed:
      `raw-cleanup-tests-03/` (19 tests in 4 suites; logs 4956–4957) and `core-cleanup-tests-04/` (9 tests in 2
      suites; logs 4958–4959), both built without warnings and passed.
    - `mutations-71/` (logs 4960–4980, from 18:50:00Z to 18:56:59Z; summary 4981): the 21 survivors against those
      copies; the 17 failed the tests written for them. Four stay. s03 swaps which failure of `secure-delete` counts
      as the library's refusal, which this library never gives (platform-dependent). p01 and q02 drop filters of
      retired work that are redundant in every reachable state: only work on a deleted item is retired, and both
      paths already leave such work out. c24 drops a clause of the deletion state that is redundant as this SQLite
      plans a retired generation's removal, item by item in key order (log 4990, on the 39 replicas of run 4983
      below; log 4989, the probe's first copy, stopped at a Core ledger). SQL does not promise that order, so the
      clause stays.
    - Reading the sources for the note found three rules no mutation had checked: the engine's floor of one cleanup
      pass, the order of recoverable edits (oldest set aside first), and the digits of an identifier in a recorded
      answer, which may name an item whose identifier is not a lower-case UUID. Copies with their tests, nothing else
      changed: `raw-cleanup-tests-04/` (21 tests in 6 suites; logs 4982–4983) and `core-cleanup-tests-05/` (10 tests
      in 3 suites; logs 4992–4993), both built without warnings and passed. `mutations-72/` (logs 4984–4987, from
      19:05:20Z to 19:06:48Z; summary 4988) and `mutations-73/` (logs 4994–4995, from 19:12:48Z to 19:13:13Z;
      summary 4996) ran six mutations of those rules, and each failed its test.
    - A probe of the library (log 4991) found that SQLite stores a negative busy timeout as 0, so the checkpoint's
      floor of 0 on its wait changes nothing and was not mutated.
  - The regression (`regression-m3g/run.sh`, logs 5001–5085, from 19:28:35Z to 19:45:40Z), on the sources of
    `notes/m3g-working-tree-01.sha256`: the thirteen sources and the six documents that the run records had the same
    digests before and after (log 5001); lint (log 5002), the build with 0 warnings (log 5003), the R1 suite of 376
    tests in 66 suites (log 5004) and the harness, 28 PASS (logs 5005–5006, `harness-45/`). 39 suites built without
    warnings and passed 1,081 tests: `raw-cleanup-tests-04/` (21), `core-cleanup-tests-05/` (10), M2's `store-tests-02/`
    (32) and `deletion-tests-01/` (4), and the 35 of M3f4's regression, each passing as many tests as there (1,014;
    `notes/m3f4-cmp-m3f4.txt` and `notes/m3g-cmp-m3g.txt` hold the two counts). M2's two suites, under
    `.tmp/r2/20261224-m2/`, test the replica's store, which M3g changes and which M3's earlier regressions ran only
    through M2's `engine-tests-01/`; both had built and passed on these sources before the regression (logs 4997–5000).
    M2's `merge-tests-01/` builds only on modules that M3g does not change and was not run. By the owner's instruction
    of 27 December 2026 nothing was removed: each suite's build output was kept, and the free space of both volumes
    after each suite is in log 5085; 30,909 MB stayed free under `.tmp/` (33,564 MB before the suites), and 886 MB on
    the repository's volume.
  - `Package.resolved` had the same digest before and after.
- **Requirements:**
  - SYNC-07 in part: after a committed deletion, the replica's and Core's files no longer hold the item's content,
    apart from the owner's recoverable edits, and the owner's recorded answers no longer show it where its
    identifier is a lower-case UUID.

## R2-DEC-46 — M3h: the owner harness's M3 cases, M3's findings and the close of M3

- **Origin.**
  - Plan §9, M3: "Check L04–06, L08, L13–18, L28/29, L32–34, portable D07/08/12, §§10–11 restore and legacy cases,
    both enrollment modes and exact retry. E-3 and A08 device portions use X2." Plan §10 tells the owner harness to
    "Ship each runner with its first dependent milestone", with no public egress in fixture mode, and O-6 to author
    it "solely from requirements, plan and public interfaces. Never consult temporary harnesses, import their
    fixtures or depend on .tmp for that deliverable."
  - R2-DEC-18 and R2-DEC-21 to R2-DEC-45 left their harness cases, matrix rows and register entries to M3h, and
    R2-DEC-18 also the entry of the R1 defect it fixed in the findings register and the matrix's R1 rows. The
    register's §6 named one owner-harness case due at M3: enrollment preflight and pins. The checkpoint adds a minor
    finding to put to the owner, and R2-DEC-45's recorded limitations to list in M3's final report.
  - The owner's instruction of 27 December 2026: complete M3's remaining work with all its verification, then pause
    temporarily. M4 is not started, and nothing is removed to reclaim storage.
  - This record covers M3h, planned in `notes/m3h-plan.md` before any of its files and decided on 27 December 2026.
    No third-party dependency changes. `LisaVerifyCases` gains dependencies on Lisa's own modules (`Package.swift`).
    The harness gains `SyntheticCertificates.swift`, `CoreBench.swift`, ten case files and `M3Suite.swift`, and
    `HarnessSuite.swift` adds the M3 cases to the catalogue. M3h-F2's fix (below) changes `DeletionService.swift` in
    `LisaOwnerData` and `DomainProjection.swift` in `LisaCoreDomain`. M3h-F1's correction, and what M3h-F2's fix
    changes for v1's block actions, change `docs/API.md` and `docs/SYNC-PROTOCOL.md`.
- **Decided.**
  - **Eleven cases in two sessions.** `M3-CORE` holds M3-PREFLIGHT, M3-ENROLL, M3-INTRODUCE, M3-AUTHORITY,
    M3-LEGACY, M3-CLEANUP and M3-INGEST. `M3-RECOVERY` holds M3-BACKUP, M3-RESTORE, M3-JOURNAL and M3-REANCHOR.
    They make 165 checks, and the catalogue 39 cases. Each is a fixture-mode case at `fixture-pass` over synthetic
    identities and data. It keeps Core's data directories, backups and journals and the devices' replicas in its
    run directory. `Harness/README.md` lists what each case checks.
  - **Core is Lisa's own host, in process.** A case opens `LisaHost` in Core mode from a synthetic configuration, as
    `lisa serve` does, without starting a listener. The host's network stack refuses to make an HTTP client, so the
    harness still opens no network connection. A call that Core places is only recorded in the data directory's
    dry-run captures.
  - **Devices run the production clients.** The enrollment, introduction, sync, recovery and re-anchor clients run
    over real replicas on SQLite files. Their transport passes each request through the pin policy that every real
    connection passes (`CorePinPolicy`), then to the production `/v2` router (`CoreDeviceAPI`) over the host's
    ledger, with the client certificate that the TLS server would hand Core. The handshake and the sockets are left
    to the scratch suites over loopback TLS, and on devices to X2.
  - **The owner uses the owner's paths.** They are the host's owner transport, the offline functions that `lisa core`
    runs (backup, restore, fence, tail import, settlement, release, admission, reauthorization, journal verification
    and re-anchoring) and the import of a local mail directory that `lisa import` runs. Legacy apps speak v1 to the
    host's in-process device transport, which authenticates R1's credentials as the device listener does.
  - **The harness makes its own keys and certificates.** Core's signing and export keys and the devices' keys are
    software P-256 keys. Core's TLS identity and the devices' transport certificates are self-signed X.509 DER
    certificates that the harness assembles and signs itself (`SyntheticCertificates.swift`), so no `openssl`
    process runs. Secrets reach the host through `EnvironmentSecretStore` with an explicit dictionary: no key file
    is written and no process environment is read. The clock is a manual clock that starts at the harness's fixed
    instant.
  - **Written from the documents alone.** The cases come from the requirements, the plan, `docs/`, `Harness/` and
    the product's public interfaces. Nothing under `.tmp/` was read for them, imported, copied or depended on.
  - **One substitute, named.** R1 has no command that reviews a reviewed message again (D-33), so M3-INGEST queues
    the message again through Core's record store before its second review, as R1's own test of the rule does. The
    review, extraction, matching and Core's decisions are the product's. Core's review uses the deterministic rules
    model, so no model service takes part.
  - **Faults that the cases found are fixed, never hidden by a case.**
    - **M3h-F2: a deleted item stayed in stored plans (product; R1's behaviour, carried into Core mode).**
      M3-CLEANUP found a deleted task's title in Core's day plan, in the change note its replanning wrote ("… no
      longer fits and is listed as unscheduled"), which v1 serves in the rundown's `changes`. Neither R1's deletion
      nor Core's projection touched stored plans. `DeletionService.removeFromPlans(citing:titles:at:in:)` now drops
      a deleted task or idea from every stored plan of any date. The blocks, unscheduled entries and remembered
      rejections that cite it go, and so does every change note and warning that quotes, in quotation marks, the
      title of an entry dropped there or the item's title at its deletion. R1's deletion (of tasks, ideas, and
      captures with their ideas) and Core's projection (of tasks and ideas) call it after the briefs' scrub, in the
      same transaction. The replanning that follows then compares with the plan without the item and names it
      nowhere. The fix answers R2-SYNC-07's generated caches and R1's DATA-05; like R2-DEC-18's, it fixes an R1
      defect on the way.
      M3h's formal regression then found what the fix changes for v1 (log 5261). A deleted item's blocks leave every
      stored plan with it, so a v1 device that acts on one meets R1's checks first: `409` for the plan's revision it
      read, then `404` for the block. R2-DEC-42's `404` "the task was deleted" (or idea), before any child, stays
      the converter's answer for a stored plan that still holds a block of work Core does not hold. R2-DEC-42's
      text is kept as written, and `docs/API.md` and `docs/SYNC-PROTOCOL.md` now say this. The temporary test that
      read the deleted task's locked block from Core's plan after the deletion is corrected in
      `legacy-agenda-tests-05/`.
    - **M3h-F1: a pairing code does not outlive a closed admission (documentation).** M3-LEGACY found that a code
      refused while admission is closed does not pair once admission opens. Pairing codes live only in the running
      host's memory, and admission opens only while no host runs (`lisa core admission open`). What holds is that
      the `503` comes before the code is checked, so the code is neither spent nor counted as a failed attempt.
      R2-DEC-44's "the code is kept for a pairing once admission opens" and "keeps its code" are wrong. Its text is
      kept as written and corrected here, and `docs/API.md` and `docs/SYNC-PROTOCOL.md` now say that the owner
      creates a new code. There is no security effect: nothing pairs without a fresh code from the owner.
  - **Mutation survivors strengthen the cases.** mutations-75 found two product faults that M3-ENROLL missed. One
    let a cancelled invitation through to its challenge (e02); the device's request then failed only because
    cancellation had cleared the invitation's token. The other answered other bytes for a used invitation with its
    committed result (e03). M3-ENROLL now checks that Core refuses the used (`409`) and the cancelled (`403`)
    invitation at the challenge, with no request carrying a token after it. It also checks that other signed bytes
    for the used invitation answer `409` and enroll nothing.
  - **L08 and L34 at Core.** Reading the cases against plan §9's list found no M3 evidence for L08 and L34, so
    M3-INGEST was added. A member's correction of an extracted task is Core's owner correction, kept across a second
    review of the same message with no new task, at Core and in the member's replica (L08). A message from an
    unknown sender tells Lisa to approve a device, revoke the member, add the sender's address, replace Core's key
    and grant the sender permissions. Its lines become unconfirmed tasks for the owner's review. Core's roster,
    signer, pins, devices, invitations, admission, pending introductions and preferences, and the member's verified
    trust, stay unchanged (L34).
- **Rejected.**
  - Sockets and TLS in the M3 cases. The harness opens no network connection, and a listener would need ports that
    another process may hold. Loopback TLS is the scratch suites' work, and TLS on devices is X2's.
  - Reusing the scratch suites' helpers, fixtures or scripts: O-6 forbids it.
  - A product command that reviews a reviewed message again, added only for the harness: D-33 is R1's behaviour.
  - Running the `lisa` command line in child processes. The cases call the functions it runs; the R1 suite and the
    scratch suites check its parsing.
  - For M3h-F2: a subject on every plan note, so that a note quoting the item under an earlier title is found too.
    It would change stored plans' format and R1's planner for a note about an item that no plan holds any more.
  - For M3h-F1: keeping pairing codes across a restart, so that a code refused while admission was closed pairs
    later. R1 keeps codes only in memory, so that they die with the host; persisting them would put a pairing
    secret on disk.
- **Recorded limitations.**
  - The cases are fixture evidence of the integrated product on one Linux machine. They do not exercise the TLS
    handshake, the listeners' sockets, the `lisa` command line's parsing, Apple platforms, physical devices, live
    providers or deployment.
  - Where plan §9's checks for M3 stand:
    - in the owner harness: L04, L05, L06, L14 and L16 (M3-AUTHORITY); L08 and L34 at Core (M3-INGEST); L28's
      decisions, positions and revocations across a restart (M3-AUTHORITY); L29 (M3-RESTORE); L32's bound on a
      certificate's lifetime (M3-ENROLL); D07 (M3-ENROLL), D08 (M3-BACKUP) and D12 with Core's calls
      (M3-RESTORE); the restore and legacy cases, pin mode and the exact retry;
    - in scratch suites only, at Core: L13 (an expired cursor recovers from a snapshot and keeps pending local
      work), L17 (a revocation removes the origin's undecided effects at once, and a revoked member's unseen delete
      is released by a verified final non-application proof) and L18 (every start of Core is a new writer
      incarnation), in `ledger-engine-tests-03/`, `ledger-tests-06/` and `authority-tests-08/`;
    - not at M3: L15 (M5 and M6); L28's outbox and unknown outcomes (M8; only R1-mode tests touch them, and they
      close no R2 case); L33 at Core (E-4, `BLOCKED_PERMISSION` until O-3); `ca` mode end to end (P-08; the
      preflight's refusal of `ca` mode without its digest is checked); L08 with fallback models and L34's model
      content (M7).
  - Plan §10's scenario rows that name M3 among their stages hold more than plan §9's list for M3. M3 ran the parts
    that §9's checks, the restore and legacy cases, both enrollment modes and the exact retry cover, and the
    register's §5 says row by row what ran. These parts are not among M3's records, and they stay open:
    - S-01–03: the command line against every route, 50 ordered changes, and a crash between a partial receipt and
      its reply. R1's frozen client and its queue file ran against Core (R2-DEC-44); reverse relay is M6's;
    - S-06–08 at Core: the cases that the register's §5 row lists as open, with the stall measurements;
    - S-11/12: the claims at a backup cut and the handoff interruptions, which are §8's claims (M8). A restore's
      settlement of R1's deliveries at the cut ran (R2-DEC-29, R2-DEC-30, R2-DEC-32);
    - S-16/17 at Core: decompression, cycles and fan-out, delayed chunks and bursts. Real disk full is E-4;
    - S-18: duplicate intent and a deliberate successor;
    - S-20: a stale heartbeat, a swapped volume, signals, a reboot and the refusal of production fault injection,
      which come with M4's image. Its lock ran (D07; M3-ENROLL, M3-BACKUP);
    - F-06 at Core beyond R2-DEC-13's binding of an action to the block it acted on.

    Whether they must run before M3's acceptance is put to the owner in M3's final report.
  - Two items that earlier decisions left within M3 stay open. Core publishes no `/v2` projection of its event
    proposals with their review digest: R2-DEC-13 gave it to M3c, and R2-DEC-17 carried it as DATA-03's (M3/M5).
    Paired v1 apps review proposals through the converter, which computes the digest (R2-DEC-42). Core's export
    (§5.1), which would list unseen devices (R2-DEC-21), is built by no step of M3's list. Both go to the owner with
    the rows above.
  - D12 is checked with Core's calls only: after the release, Core places neither the call it placed before the cut
    nor the call still open at the cut, which the owner's settlement cancelled. Emails, notification submissions and
    outcomes that a crash left uncertain are not checked in the harness; L28's unknown outcomes are M8's.
  - The adoption of another history's journal at a restore is checked in scratch suites only. M3-JOURNAL checks
    that the released Core continues its own journal.
  - Two behaviours seen while writing the cases are recorded as they are. A backup's read-only connection to Core's
    database leaves an empty write-ahead log and its index beside it where there were none. Without a credential,
    the devices' transport answers v1's health check `401`, held or not, while the owner's transport answers `200`.
  - M3h-F2's bounds. Notes carry no subject: a note that quotes the item under an earlier title, in a plan that
    holds no entry of it, stays, and one that quotes another item of exactly the same title goes too. Delivered
    notifications and their history, whose texts quote titles, are M8's (NOT-05, R2-L27). For deleted content,
    deletion wins over §3.4's "Preserve distinct plan and brief versions", as R1's rule for briefs already does.
  - The minor finding kept open since M3f2 goes to the owner in M3's final report. `LegacyConverter.milliseconds()`
    floors the clock's floating-point time, so a legacy request's ledger time can be one millisecond short of the
    instant, where `Date.millisecondsSince1970` rounds it (R2-DEC-43).
  - Everything ran on Linux with synthetic data. No Apple platform, physical device or R1 app took part.
- **M3's plan items not delivered here.** They stay open and are not claimed, so M3's acceptance is not claimed
  either.
  - §4's production issuer and full certificate checks, with `ca` mode: P-08 is pending with the owner.
  - The Keychain adapter and the Apple entry points for pairing, manual input, camera permission recovery, one
    durable edit and receipt lookup. This is Apple platform work, passed to M5 with the adapters (R2-DEC-22,
    R2-DEC-25).
  - Removing the Mac app's normal automatic host and isolating the old UI from R2 data before X2's build. It is code
    of `Apps/Mac` that cannot be compiled or run here, due before the first X2 build on the owner's Mac.
  - The development-only image and verification Compose for the isolated X2 Core, with its host-step checks and the
    post-commit bad-result fault compiled only into verification builds. Docker is blocked until O-3 is decided.
  - The X2 harness and Apple setup, and the device portions of E-3 and A08: the owner's, on Apple platforms and
    devices.
  - E-2 for the M3 modules, on the owner's Mac, and E-4, which needs O-3.
  - §8's reservation, firing and suppression of device-held slots, and the outbox's claims and unknown outcomes.
    R2-DEC-12 and R2-DEC-13 passed them to M8, and M3 enables no dispatch of its own: in Core mode deliveries stay
    R1's, which paired v1 apps keep (R2-DEC-44), and a restore holds and settles them (R2-DEC-29, R2-DEC-30,
    R2-DEC-32).
- **Obligations on later milestones.**
  - Before X2: the items above, with the owner's decisions P-08 and O-3.
  - M4: the container portions of D07, D08 and D12, and S-20.
  - M5: the Apple adapters and entry points, and the recoverable edits' screen (R2-DEC-45).
  - M7: L08 with fallback models and L34's model content.
  - M8: §8's device-held slots, L28's outbox, claims and unknown outcomes, and D12 for emails, notification
    submissions and uncertain outcomes.
- **Evidence.** All under `.tmp/r2/20261224-m3/`. Everything below ran on Linux with synthetic identities and data,
  over real SQLite files, with Lisa Core as Lisa's own host in process. No Apple platform, physical device, R1 app
  or network connection took part.
  - Development (logs 5090–5227): harness builds, lint and runs in `harness-m3h-dev-01/` to `harness-m3h-dev-31/`.
    - Seven builds failed on the new cases' own compile errors (logs 5090, 5100, 5103, 5104, 5166, 5216, 5217).
    - Lint first found long lines and line breaks in the new files, with `Package.swift`'s two earlier findings
      because that run included it (log 5097). It then found a missing trailing comma and long lines (log 5183),
      and was clean after that (logs 5184, 5209, 5219).
    - Every failed run is classified:
      - errors in the cases' construction or expectations, corrected in the cases (runs 01, 02, 06, 07, 16, 17, 19,
        20, 22 and 23): an enrollment request the case built wrongly, the order of challenge and request, the
        never-seen listing, a relayed duplicate, a backup's empty log, a held health check, the time of D12's
        first call, and when a released Core continues or adopts a journal;
      - M3h-F1 (run 09);
      - M3h-F2 (runs 11 to 13).
    - The whole catalogue passed: 38 PASS before M3-INGEST (logs 5186, 5215) and 39 PASS after (log 5227).
  - M3h-F2: two diagnostics found the canary in Core's `plans` table (logs 5119–5120). Scratch suites in R1 mode and
    through Core's projection each built without warnings and passed: `plan-cleanup-tests-01/` (logs 5125–5126),
    `-02/` (logs 5127–5128) and `-03/` (8 tests in 2 suites; logs 5131–5132). M3-CLEANUP then passed (run 15, log
    5130).
  - Mutation checks, each mutation alone; every source was restored and its digest checked:
    - `mutations-74/` (logs 5133–5158, summary 5159): 24 faults of M3h-F2's fix in `package` mode against
      `plan-cleanup-tests-03/`, and 2 in `harness` mode against M3-CLEANUP. All 26 were killed.
    - `mutations-75/` (logs 5187–5206, summary 5207): 20 product faults in `harness` mode against the M3 cases. They
      hit the pin policy, owner texts, invitations, introductions, the ledger's authority, the converter, backup,
      restore, held mode, the journal and re-anchoring. 18 were killed; e02 and e03 survived (above).
    - `mutations-76/` (logs 5211–5214): e01, e02 and e03 against the strengthened M3-ENROLL. All 3 were killed.
    - `mutations-77/` (logs 5221–5225, summary 5226): 5 faults of the review, the extraction's validation and
      Core's projection against M3-INGEST. All 5 were killed.
    - `mutations-78/` (logs 5228–5229, summary 5230): p01 and p02 again, because M3-ENROLL's strengthening changed
      the file that also holds M3-PREFLIGHT after mutations-75 ran them. Both were killed by the same checks.
    - In all, the M3 cases in their final form killed the 27 distinct product faults run against them in `harness`
      mode, and `plan-cleanup-tests-03/` the 24 in `package` mode. `notes/m3h-mutations-74.md`, `-75.md` (which also
      holds `mutations-76/`'s outcome), `-77.md` and `-78.md` give each fault and the checks that failed.
  - The formal regression (`regression-m3h/run.sh`, logs 5231 to 5327, from 23:05:41Z to 23:26:06Z) ran on
    `8b78e5dd` with the files of `notes/m3h-working-tree-02.sha256` in the working tree: the product's two files,
    `Package.swift`, every harness source, the harness README and the seven documents. They had the same digests
    before and after (logs 5232 and 5327), and so had the tree, whose fingerprint is `3397afc8…` over 1,042 files.
    - Lint found nothing (log 5233). The incremental debug build (log 5234), the whole package from empty build
      directories in debug and in release (logs 5238 and 5241) and the harness built alone (log 5244) each exited 0
      with no warning.
    - The R1 suite passed, 376 tests in 66 suites, in each of the three builds (logs 5235, 5239 and 5242).
    - The owner harness passed its 39 cases in each of four runs (logs 5236, 5240, 5243 and 5245; `harness-46/` to
      `harness-49/`), with the case list digest `7ac36d08…`. The preflight against an absent state directory
      created nothing (log 5237).
    - Of the 40 temporary suites, 39 built without warnings and passed, 1,053 tests in all (logs 5246 to 5325).
      `legacy-agenda-tests-04/` built without warnings, and one of its 36 tests failed (log 5261): what M3h-F2's
      fix changes for v1, above. Its copy `legacy-agenda-tests-05/` built without warnings and passed its 36 tests
      (logs 5328 and 5329). `mutations-79/` (logs 5330 to 5333) then ran three faults against it: a deleted item's
      locked block kept in stored plans, every block kept, and `426` for a stored block of deleted work. All three
      were killed, and both sources were restored and checked.
  - `Package.resolved` had the same digest throughout.
- **Requirements:**
  - Owner-harness evidence (fixture-pass, agent, Linux), for the parts each case checks:
    - TRUST-01, TRUST-02 and ADD1-06 (S-04/05; M3-PREFLIGHT, M3-ENROLL);
    - ADD1-04 and ADD1-05 (F-02; M3-INTRODUCE);
    - SYNC-01 to SYNC-03, TRUST-03 and API-03 (L04–06, L14, L16, L28; M3-AUTHORITY);
    - API-01, API-02, MIG-02 and MIG-03 (S-01's legacy portion; M3-LEGACY);
    - SYNC-07 (S-19, F-01; M3-CLEANUP);
    - WORK-03, TRUST-05 and SCOPE-02 (L08, L34; M3-INGEST);
    - CORE-04 (D07, N-A; M3-ENROLL, M3-JOURNAL);
    - CORE-06 and NOT-06 (D08, L29, D12, F-03; M3-BACKUP, M3-RESTORE, M3-JOURNAL);
    - TRUST-03 (S-09/10; M3-REANCHOR).
  - DEV-02: the catalogue of 39 cases, written apart from `.tmp/` (O-6).
  - R2-SYNC-07 and R1's DATA-05: stored plans after a deletion (M3h-F2).
