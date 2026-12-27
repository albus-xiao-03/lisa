<!-- Running Lisa's host: the single-writer rule, cycles, recovery, dry-run captures, retention, backups, logs and limits. -->
# Lisa — Operations

This document covers ARCH-03, OPS-01, OPS-02, DATA-05 and the operational parts of NOTIFY-07. The command-line interface is described by `lisa --help`, and in `docs/SETUP-LINUX.md` for Linux.

## The authoritative host

- **One host.** A single host owns Lisa's data directory. That host is the Mac app's embedded runtime, or `lisa serve` on a headless machine.
- **Single writer.** Exactly one runtime may write a data directory.
  - The runtime takes an exclusive lock on `<data directory>/lisa.lock`; the operating system releases it if the process ends.
  - A second command that needs to write fails clearly, naming the process that holds the lock. It never starts a competing scheduler.
  - While `lisa serve` is the host, commands that read or change owner data connect to it as clients instead (see below).
- **Commands.** With no host running, every command opens the data directory directly.
  - While `lisa serve` runs, `capture`, `plan`, `brief`, `status`, `export`, `device`, `task`, `reminder`, `proposal` and `preference` connect to it as clients.
  - `run-once`, `import`, `backup` and `restore` need the data directory itself. They exit with code 4 until the host stops.
  - `doctor` and `demo` never need the lock.
- **When the host is off.** While the host is stopped, asleep or disconnected:
  - nothing is ingested;
  - no reminder, notification, email or call is decided or sent.

  Notifications Apple has already accepted may still arrive.

## Cycles and schedules

Each cycle:
1. Synchronizes the sources that are due, a few at a time. One source's failure never stops the others.
2. Reviews new email.
3. Re-matches event proposals.
4. Plans today.
5. Syncs and fires reminders.
6. Dispatches the brief at its configured time.
7. Runs the delivery outbox.

Once a day, retention and request-ledger pruning also run.

In Core mode (R2), each cycle also applies, between steps 1 and 2, the follow-up work of devices' decided changes that is still pending: notifications, reminders and the plan. Once per maintenance interval it also compacts Core's expired history (`docs/SYNC-PROTOCOL.md`).

- **Cleanup after deletions (Core mode, M3g).** Last in Core's part of each cycle, the host cleans up after Core's deletions. In the first cycle after a start and after each newer deletion, it rewrites the owner's recorded v1 answers that show a deleted item to the answer for a deleted item, keeping each record's key, fingerprint and expiry. After every cycle in which Core's ledger changed, it truncates Core's write-ahead log, waiting at most 100 ms for readers, so neither the log nor the database file keeps what deletions freed. A reader on another connection, such as a long inspection of `lisa.sqlite`, can keep the log from being truncated: the cycle then reports "a reader keeps Core's write-ahead log from being truncated, so it may still hold what deletions freed; the next cycle tries again", and the next cycle after the reader closes truncates it. Nothing of a deleted item is logged.
- **Persisted schedules.** Schedules are kept in `runtime-state.json`, so a restart keeps each source's next run time and failure count.
- **Backoff.** A failing source backs off exponentially, with jitter, from 1 minute to 1 hour. It is never retried before a provider's retry-after time.
- **Shutdown.** `SIGINT` and `SIGTERM` stop the loop after the current cycle.

## Recovery after downtime (REM-04)

When the host opens, it reconciles before doing anything else:
- **Deliveries.** A delivery interrupted while it was being prepared is retried. One interrupted while it was being submitted is recorded as "outcome unknown" and is never resent automatically.
- **Missed reminders.**
  - An obsolete reminder is suppressed.
  - A reminder whose deadline passed is replaced by the single overdue reminder.
  - Missed low-priority reminders of the same kind are coalesced to the latest one.
- **Brief.** At most one catch-up brief is sent, within the configured catch-up window (4 hours by default). A later brief is recorded as skipped.
- **Audit.** Every skipped item is recorded in the audit log with its reason.

## Deliveries and dry runs

- **Dry run by default.** Every channel (email, calls, push) starts in dry-run mode.
  - Intended deliveries are captured, with recipient, subject and content, in `dry-run/captures.jsonl`.
  - Captures are owner-only and bounded to the most recent 2,000.
  - They never contain device tokens.
- **Live mode** is a deliberate, separate step for each channel, in this order (CFG-02):
  1. configure the adapter;
  2. verify access with `lisa doctor`;
  3. enable scheduled operation;
  4. switch that channel's mode to `live`.

  A live mode without an available adapter refuses to start.
- **The outbox.**
  - Every delivery is recorded before anything is sent, and recipients are enforced at send time.
  - Retries are bounded: 5 attempts by default, with exponential backoff, within the delivery's validity window.
  - Health reports pending, failed and uncertain deliveries.

## Network adapters (Phase 6)

- **Check first.** Run `lisa doctor` after configuring an adapter. It reports the network library (libcurl, with whether HTTP/2-only requests work), each source's configuration and secrets, the model endpoint, live delivery, and each APNs environment. It contacts no service and sends nothing.
- **Going live.** Set one channel's mode to `live` only after doctor reports its adapter ready. If a live channel's adapter is missing or unusable, the host refuses to start, naming the reason, rather than pretending to deliver.
- **Outcomes.** A delivery that may have reached a provider is recorded as `outcome unknown` and never resent automatically. Check the provider's own records, such as the mailbox's sent folder or Twilio's call log, before resending by hand.
- **Mail authentication.** libcurl chooses the SASL mechanism the server advertises, preferring GSSAPI, DIGEST-MD5, CRAM-MD5 and NTLM over PLAIN. It always does so inside verified TLS. A server that offers no AUTH receives the message without authentication.
- **Details per integration** are in `docs/INTEGRATIONS.md`.

## Serving the API (Phase 7)

- **Starting.** `lisa serve --config <file>` opens the data directory and runs the processing loop and the network API until SIGINT or SIGTERM. It reports its listeners on standard output (`--json` for machine-readable output) and logs to standard error and `<data directory>/logs`.
- **Listeners.**
  - The device listener is at `api.bindAddress` and `api.port`, by default `127.0.0.1:8765`.
  - The owner listener is on `127.0.0.1` with a free port. `lisa serve` writes that port and a credential issued for this run to `<data directory>/run/owner-endpoint.json` (mode 0600), and removes the file when it stops.
- **Client mode.** A command run while `lisa serve` owns the data directory reads that file and connects over loopback as the local owner. It refuses the file if other users can read it, or if it names a process other than the lock's owner. The credential is revoked when the host stops, so a leftover file is useless. Reading the file changes nothing; `lisa serve` removes the leftovers of an interrupted write when it writes the file.
- **Reaching the host from devices (NOTIFY-07).**
  - Loopback serves only this machine. For iPhone and iPad, bind to the address of the private route the device uses, such as the host's VPN or local-network address.
  - Off loopback, Lisa requires TLS: either `api.tls.mode: "native"` with `certificateSecret` and `privateKeySecret` (PEM files with mode 0600, unencrypted key), or `api.tls.mode: "reverseProxy"` with a proxy that terminates TLS and reaches Lisa on a loopback or private address.
  - The certificate must name the address or host name the devices use. Apple devices also need to trust its issuer (`docs/SETUP-APPLE.md`, Phase 8).
  - There is no relay, public endpoint or cloud service. Push notifications do not need this route; current data and notification actions do.
- **Core mode (R2).** With `core.enabled`, the device listener serves Core's member API under `/v2` and closes the v1 API to devices; the owner listener keeps v1 (`docs/API.md`). Setup is in `docs/SETUP-LINUX.md` §9, and `lisa core` is described under "Lisa Core administration" below.
- **Troubleshooting.**
  - Exit code 6 with "the network API could not be started": the address is in use (another process, or an earlier host still stopping), it is not an IP address, or the TLS identity is unusable. The message names which.
  - Exit code 6 with "Lisa Core could not be opened": the reason follows. Core mode starts only in a new data directory; its keys must be readable, unencrypted P-256 PEM files with mode 0600; and the signing key must be the one Core signs with. A host without Core mode refuses a Core data directory with the same exit code.
  - A device gets 401: its credential was revoked or the host's data was restored from elsewhere; pair it again.
  - Connections that send nothing for 20 seconds, or stall a body for 30 seconds, are closed by design.
- **Stopping.** SIGINT or SIGTERM stops accepting connections, lets requests in progress finish for up to 5 seconds, completes the current cycle, then releases the lock. While the host is stopped, devices show cached data and queue their actions.

## Lisa Core administration (R2)

- **Commands.** In Core mode, `lisa core` inspects Core, invites devices, decides on introduced devices and revokes devices. Each subcommand accepts `--config`, `--data-dir` and `--json`.
  - `lisa core status`, the default, reports Core's dataset, epoch and history positions, the roster version and signer, the origin devices use, and the published TLS pins. It also gives the device and operation counts, how many active devices Core has never seen since they enrolled, and how many introduced devices wait for your approval.
    - While a restore holds Core for review, it adds a line saying so. The line names the restore, when the backup was taken and at what position, the coverage still held (identity, content, submission), and the fresh recovery epoch the restore reserved.
    - A re-anchor run holds Core as a restore does. Its line names the run, the position it holds Core at and since when, the signing key recorded as lost and the key that replaces it once the review releases the run ("Re-anchoring Core after a lost signing key (R2)" under "Backups and restore").
    - Until the review releases the hold, Core publishes nothing and serves devices only to take their evidence. `revoke` and `delegate` are refused, naming the hold, and `invite` is refused because admission is closed.
    - The restore retired every device credential the backup carried. Each device reports its evidence and, once you reauthorize it after the release, replaces its credential ("Returning devices" under "Backups and restore" below).
    - After a release, while a device's evidence shows history Core lacks, it adds a line saying that Core is contained: admission stays closed and no device credential is replaced, and `lisa core recovery` lists the evidence.
    - `lisa core restore` restores a backup into this state, and `lisa core recovery` reviews the restore and releases
      the hold ("Backups and restore" below).
    - When Core keeps an evidence journal, it adds a line naming the journal and its directory, the last entry Core published there and the position through which it holds Core's facts, and whether it lies on the data directory's volume. A second line gives any problem: why Core would not start with the journal, or, from a running host, why it could not append ("Core's evidence journal (R2)" below).
  - `lisa core devices` lists every installation of the roster, active or revoked. For each one it shows how far the device reported installing Core's history, and how many positions it is behind. An active device that Core has never authenticated since it enrolled is marked "never seen since it enrolled", with the time it enrolled. A device you delegated introductions to is marked "introduces devices without your approval".
  - `lisa core revoke <installation>` revokes an installation for good. It can never act again, and its device must enroll anew. Revoking it again changes nothing and says so.
  - `lisa core invite --name <name> --class mac|iphone|ipad` creates a single-use invitation for one device and prints its owner text once, to standard output. The device enrolls by entering or pasting the text within ten minutes.
    - Lisa keeps only a hash of the text's token, so nothing can show the text again. If it is lost, cancel the invitation and create another.
    - Keep the text out of logs, tickets and chats: whoever holds it can enroll a device until it expires or is used.
    - The name is what the device will show: 1–64 bytes of UTF-8, without control characters or line breaks. A name that begins with `-` is given as `--name=-…`.
    - At most 10 invitations may be open at once. None can be created while Core's admission is closed.
  - `lisa core invitations` lists every invitation, newest first, with its state: open until its expiry (with any failed attempts), used by an installation, cancelled, expired, or invalidated after 5 failed attempts. It never shows an owner text.
  - `lisa core cancel-invitation <invitation>` cancels an open invitation, so that no device can enroll with it. An invitation that is no longer open stays as it is, and the command says so. For a used one it names the `lisa core revoke` command that removes the device it enrolled.
  - `lisa core introductions` lists the devices that enrolled members introduced through pairing, newest first. Each line names the introduction by its presenter's installation ID and its pairing session ID, then the device's name and class, the member that introduced it and its state: open, waiting for your approval until its expiry, used (by which installation, when, and whether with your approval or under its presenter's delegation), rejected, cancelled, expired or invalidated.
    - For a device that waits, three more lines give the comparison code both pairing screens showed, the installation and signing key it would enroll with, and the exact `lisa core approve-introduction` and `lisa core reject-introduction` commands for it.
  - `lisa core approve-introduction <presenter> <session> --request=<digest>` enrolls a device that waits for your approval. Approve only a device you recognize, whose comparison code both screens showed you. The digest names the request you reviewed: the command first checks that Core still holds that request waiting, and Core checks it again with every check of the introduction before the device enrolls. A full roster or closed admission leaves the device waiting; a check that no longer passes closes the introduction.
  - `lisa core reject-introduction <presenter> <session> --request=<digest>` refuses a device that waits: it cannot enroll with this introduction.
  - `lisa core delegate <installation>` lets an installation introduce devices that enroll as soon as both pairing screens confirm, without your separate approval. `lisa core delegate --withdraw <installation>` stops it. Each change publishes a new roster, and an introduction signed before it waits for your approval. A revoked installation never holds the delegation.
  - `lisa core recovery` reviews a restore, `lisa core fence` fences another copy of the dataset for that review, and `lisa core admission open|close` opens or closes the admission of new devices. They run only while no host runs ("Reviewing a Core restore" under "Backups and restore").
  - `lisa core journal verify` verifies Core's evidence journal, and `lisa core journal start --replacing` begins a new one in place of it. They run only while no host runs ("Core's evidence journal (R2)" below).
  - `lisa core reanchor --lost-key <key ID>` re-anchors Core once the private part of its signing key is lost for good, and `lisa core reanchor-text <installation>` prints a device's text once the review released the run. They run only while no host runs ("Re-anchoring Core after a lost signing key (R2)" under "Backups and restore").
  - An installation, invitation or pairing session ID is 22 base64url characters, as `lisa core devices`, `lisa core invitations` or `lisa core introductions` prints it, and may begin with `-`. `lisa core revoke`, `cancel-invitation`, `approve-introduction`, `reject-introduction`, `delegate` and `reanchor-text` read such an ID as written, and their only help option is `--help`, so `-h` is never read as help. After `--`, any ID is read: `lisa core revoke --config <file> -- <installation>`; give every option before `--`. Only an ID that begins with three dashes needs this; without `--` the parser refuses it (exit 64) and nothing changes.
- **Reviewing devices never seen.** Core records the first time it authenticates each installation on its listener for devices.
  - A device that enrolled but has not connected since, for example because someone else entered its owner text, is counted by `lisa core status` and marked by `lisa core devices`. If it is not your device, revoke it.
  - A device enrolled with an earlier version that had reported its progress counts as seen from its earliest report.
- **Invitation deadlines.** Every runtime cycle closes expired invitations, which drops their token hashes, and purges the signed answer of a used invitation 7 days after its use. Each enrollment request applies the same deadlines first.
- **While no host runs.**
  - `status`, `devices`, `invitations` and `introductions` take the data directory's lock and read the database through a connection that cannot write. Nothing is migrated, no writer starts and no roster is published; the database is left byte for byte as it was. An invitation or introduction past its expiry reads as expired, although nothing records it until the host runs.
  - `revoke`, `invite`, `cancel-invitation`, `approve-introduction`, `reject-introduction` and `delegate` open the host, as every changing command does. `revoke` signs the new roster and applies the agenda work that the revocation released before it exits.
  - A data directory without a Core dataset is refused, and nothing is created there.
- **While `lisa serve` runs.** Each subcommand asks the running host over its owner listener, with the credential of its run.
  - First it checks the owner endpoint file against the host. The file must name:
    - the process that holds the lock;
    - this data directory on the same volume, by device and inode, so a path through a symbolic link is the same directory;
    - the dataset the data directory holds.
  - Every answer must then carry the listener generation the file names, and be about that dataset.
  - A revocation, an invitation, a cancellation, a decision or a delegation is sent only after a status request has passed these checks. A mismatch exits 4, and nothing is used or sent.
- **Exit codes.**
  - 0: done.
  - 1: refused. Core is off, there is no Core dataset, `revoke`, `cancel-invitation` or `delegate` was given no ID or more than one, a decision was not given exactly a presenter and a session, an ID or digest is malformed or unknown, the invitation's name or class is unusable, 10 invitations are open, admission is closed, an introduction does not wait for your decision or Core holds another request for it than the digest names, Core refused the decision or the delegation, or the running host refused the credential.
  - 3: the configuration is invalid.
  - 4: the data directory cannot be used (its lock file cannot be opened), or it belongs to a host that `lisa core` cannot verify, or that serves no Core administration (no Core mode, or an earlier Lisa).
  - 6: the host refused to open.
  - 64: the command line could not be parsed.

## Core's evidence journal (R2)

- **What it is.** With `core.journalDirectory` set, Core keeps an evidence journal there. Its signed entries record, as Core commits them, every change of Core's signing keys, epochs, rosters and revocations, every recovery head, deletion, fence and restore, and every live delivery attempt before it is sent. They hold identifiers, positions and digests, never content. Core only appends, and never replaces an entry, so losing or rewinding the data directory's volume does not take the journal along.
- **Configuration.**
  - `core.journalDirectory` is an absolute path outside the data directory, and the data directory must not lie inside it. Put it on another volume, such as a second disk. Create it yourself, owned by the user Lisa runs as and writable by no other user (`chmod go-w`).
  - `core.journalOnDataVolume: true` accepts a directory on the data directory's own volume, which a loss of that volume takes along. Otherwise such a directory is refused.
  - Without `core.journalDirectory`, Core keeps no journal. Once Core keeps one, it does not start without its directory configured.
- **When the host starts**, it checks the directory, and does not start (`lisa serve` exits 6) when it cannot use it, saying why.
  - With a directory that holds no entry, the first start begins a journal. Its first entry records Core's signing-key history and the writer.
  - Every later start requires the journal to end at the entry the database recorded publishing last. Core does not start when the directory holds entries after it (another copy of the dataset wrote them, or this database was restored or rewound), another journal's entries, or none of Core's (it is not the journal's directory, or its volume is not mounted).
  - The message says what to do. Find out which copy of the dataset wrote the journal. To keep this database, configure an empty directory and run `lisa core journal start --replacing`. Keep the old journal as evidence.
- **While the host runs**, Core appends in every runtime cycle, after every change it commits while the host serves its API (as `lisa serve` and the Mac app do), and once more when it stops cleanly, recording where it stopped.
  - Every live delivery attempt is recorded before it is sent. When it cannot be, the delivery waits a minute and is tried again: nothing is sent unrecorded. Dry-run deliveries are not recorded.
  - When the directory is replaced or gone, for example because its volume was unmounted, or an append fails, the host reports the problem in its cycle and in `lisa core status`. It appends again once it can, and live deliveries wait until then.
  - When Core finds an entry it did not write under the number it appends, another copy of the dataset is writing the journal, or the database was rewound while Core ran. Core closes admission, records a security event, and from then on appends and sends nothing. Stop the host and find out which copy wrote the entry: the next start refuses, naming it.
- **Commands.** Both run only while no host runs, so while `lisa serve` runs they exit 4 and change nothing. Each accepts `--config`, `--data-dir` and `--json`.
  - `lisa core journal verify`, or `lisa core journal`, verifies every entry of the journal in the configured directory. The entries must be numbered from 1 without a gap, of this dataset and of one journal, each naming the digest of the one before it. Each must be signed by a key of Core's signing-key history, or by one that a continuity statement in the journal introduces from such a key.
    - It prints the journal and its last entry, with its digest, when it was appended and the position through which the journal holds Core's facts. It also prints the writers and signing keys, how many events of each kind the journal holds, the journal it replaced, and the entry Core recorded publishing last. It changes nothing.
    - It exits 1 when an entry does not verify, or when Core would not start with the journal, saying why.
  - `lisa core journal start --replacing` begins a new journal in the configured directory, which must hold no entry, in place of the one Core keeps. Use it when that journal was lost, or holds entries this Core did not write, once you know which copy wrote them.
    - Configure an empty directory first.
    - The new journal's first entry names the old journal and the last entry Core wrote there. It is signed with the configured signing key, which must be Core's current key.
    - Keep the old journal as evidence: it is neither read nor changed.
    - It is refused while a restore holds Core, and when Core keeps no journal yet: the host begins the first.
  - Exit codes:
    - 0: done;
    - 1: refused, or not verified, with the reason;
    - 3: the configuration is invalid;
    - 4: the data directory is in use;
    - 64: the command line could not be parsed, for example `start` without `--replacing`.
- **Status and backups.** `lisa core status` names the journal ("Lisa Core administration" above). The backup of a Core that keeps a journal names the journal and the last entry Core recorded publishing there, in a manifest of format `lisa-core-backup-2`. Whatever the journal holds after that entry happened after the backup. `lisa core backup` and `lisa core verify-backup` print it.
- **Restores.** A held Core writes nothing to its journal. A host checks the journal, and `lisa core status` shows what would keep Core from starting with it. The review appends:
  - `lisa core fence`, at a copy that keeps a journal, appends the fence before it writes the tail;
  - the last `lisa core recovery release` appends what the review committed.

  Each prints what it appended, or why it could not, and stands either way: the next start appends what is missing.
  - When the review installed the tail of the copy that went on writing the journal, the restored Core continues that journal.
  - When the restore read the journal and the history it installed published less of it than the review read, the last release adopts the journal at the last entry the review read, and the restored Core continues it from there.
  - After a restore made with `--unwitnessed`, the last release begins a new journal in place of the backup's ("Restoring with the evidence journal (R2)" under "Backups and restore").
- **Not provided.** The journal is never pruned, so plan for its growth: an entry is at most 64 KiB, and most are far smaller.

## Reading captured links (NEWS-01)

- `lisa capture --kind link --retrieve <url>` captures the link and reads its page once. It exits 1 when the page could not be read, printing the reason. Reading needs the network adapter: when libcurl is unavailable, `lisa doctor` and health list "reading captured links is unavailable".
- A rerun with the same `--request-id` replays the earlier answer; a second read of the same item is refused.

## Devices and connectivity

- **Pairing codes.** A pairing code lives only in the running host's memory for 10 minutes. Restarting the host invalidates pending codes; create a new one with `lisa device pair-code`.
- **Removing a device.** Removing a device revokes its credential and cancels its pending deliveries.
- **When a device can't reach the host.** The app shows the cached brief and rundown with their age, and queues captures and actions until it reconnects. Push notifications still arrive while the host is running and online, because they travel host → Apple → device.
- **Remote access.** The intended remote arrangement is an owner-configured private VPN route to the host's authenticated HTTPS API; see "Serving the API" above and `docs/SETUP-APPLE.md`.

## Retention (DATA-05)

| Data | Default | Setting |
|---|---|---|
| Raw source content | 90 days | `retention.rawContentDays` |
| Final delivery history | 180 days | `retention.deliveryHistoryDays` |
| Audit records | 365 days | `retention.auditDays` |
| Feed items never shared, rated or saved | 30 days | `retention.feedItemDays` |
| Request ledger (API idempotency) | 30 days | `api.idempotencyRetentionDays` |
| Logs | 3 files × 5 MB | `limits.logMaxBytes`, `limits.logKeepFiles` |

- **Never expire.** Records the owner created (tasks, ideas, captures, preferences) never expire. They are removed only by deleting them.
- **Deleted items in Core mode (M3g).** A recorded answer of the owner's v1 that shows an item Core holds as deleted is never replayed: a retry is answered `404` "the item was deleted", and the host rewrites the record to that answer, keeping its expiry. Devices' replicas remove a deleted item's content from their own files (`docs/REPLICA.md`). Backups taken before a deletion still hold the item, and so do exports and devices not yet synchronized.
- **Deleted items in stored plans (M3h).** Deleting a task, an idea, or a capture with its idea removes it from every stored day plan, past days included, with the change notes and warnings that quote its title, in R1 mode and Core mode alike, so no rundown names it. A note that quotes the item under an earlier title, in a plan that holds none of its entries, stays.
- **Disabling a source.** Disabling a source states whether imported records are kept. If they are not, they are deleted with their raw content.

## Backups and restore

- **Backup.** `lisa backup --output <directory>` writes a consistent copy of the database with a manifest. The manifest records the format, schema version, application version and record counts.
  - In Core mode (R2) it is refused before any host opens (exit 1), and the message names `lisa core backup`. Opening the host could start a writer and publish a roster, and its manifest would bind none of Core's history.
- **Core backup (R2).** `lisa core backup --output <directory>` writes a signed backup of Core's dataset, while no host runs. It holds the data directory's lock, so while `lisa serve` runs it exits 4 and writes nothing.
  - The output directory must lie outside the data directory, once symbolic links and `..` are resolved; one inside it is refused (exit 1). A missing output directory is created, owner-only.
  - It writes two owner-only files. `lisa-core-<dataset>-<time>.sqlite` is one consistent copy of the database, in rollback-journal mode, that passed SQLite's integrity check. `<that name>.manifest.json` is its manifest, in canonical JSON, signed with Core's signing key.
  - Both files are staged in a hidden directory inside the output directory, synced, and moved into place, the database first, so a manifest never stands beside an incomplete database. Nothing staged remains. A backup that would replace a file of the same name is refused.
  - The configured key must be Core's current signing key; another key is refused before anything is written.
  - It prints the dataset, position, epoch, roster version and schema, the database's size and SHA-256 digest, and the signing key's ID. Note that key ID and keep it apart from the backup: verification starts from it.
  - When Core keeps an evidence journal, the manifest is of format `lisa-core-backup-2` and names the journal with the last entry Core recorded publishing there, and the command prints them ("Core's evidence journal (R2)" above).
  - Exit codes: 0 written; 1 refused (Core is off, there is no Core dataset, the output lies inside the data directory or is not a directory, the key is not Core's current key, or a file is in the way); 3 the configuration is invalid; 4 the data directory is in use.
- **Verifying a Core backup.** `lisa core verify-backup <manifest> [--signer <key-id>]` reads only the backup and its anchor, and changes nothing. The anchor is the Core signing key named by `--signer` (64 hexadecimal digits, as `lisa core backup` and `lisa core status` print it); without `--signer`, it is the configured signing key. In order, it checks:
  - the manifest: a regular file of at most 1 MiB, in canonical form, of format `lisa-core-backup-1`, or `lisa-core-backup-2` when it names Core's evidence journal, named after the database it describes with `.manifest.json` appended;
  - the database beside it: a regular file, not a link, of the stated size and SHA-256 digest, that passes SQLite's integrity check, of a schema this build reads (10 to the newest);
  - what the database holds against what the manifest states: the dataset, epoch, recovery-head confirmation, positions, roster version and digest, the signing-key history, the configuration devices use, every table's rows and digest, the lineages of the decisions and the rosters, and the evidence journal it names;
  - the signature, by the backup's current signing key, which the manifest must name;
  - the backup's own trust, established from the anchor as a device establishes it. The anchor must be the key that signed the backup, or an earlier Core signing key that at most 8 of the backup's continuity statements chain to it; a key that replaced the signer after the backup cannot vouch for it. The roster that trust establishes, with Core's confirmed recovery head where there is one, must be the roster the manifest names.
  - It prints the members active and revoked in that roster, and the evidence journal the manifest names. Exit codes: 0 verified; 1 refused, with the reason; 3 the configuration is invalid.
- **Restoring a Core backup (R2).** `lisa core restore <manifest>` restores a Core backup into the data directory, held for review, while no host runs. It holds the data directory's lock, so while `lisa serve` runs it exits 4 and changes nothing.
  - The backup must lie outside the data directory, once symbolic links and `..` are resolved. It is verified as `lisa core verify-backup` verifies it, with the configured signing key as the anchor. That key must also be the key that signed the backup, since the restored Core signs with it: to restore a backup signed by an earlier key, configure that key. There is no `--signer` option.
  - A backup of format `lisa-core-backup-2` names Core's evidence journal. The restore reads that journal first, before it records anything, and is refused when it cannot; `--unwitnessed` restores without it ("Restoring with the evidence journal (R2)" below).
  - A new restore needs a data directory without a database, or with the database of the backup's dataset, which it replaces. It refuses, changing nothing:
    - a database it cannot read;
    - a database without a Core dataset, or with another dataset;
    - `lisa.sqlite-wal`, `lisa.sqlite-shm` or `lisa.sqlite-journal` without `lisa.sqlite`.

    Move such files aside first, a database with its `-wal` and `-shm` files. Reading the database may leave an empty `-wal` and `-shm` beside it.
  - Before it changes anything, the restore records its progress in `core-restore.json`, under an identifier and a fresh recovery epoch that it draws once. Then:
    - it copies the backup's database beside the data directory's own, as `lisa.sqlite.core-restore-<restore>`, and refuses a copy whose bytes are not the ones the manifest names;
    - it migrates the copy to the newest schema, keeping a copy at the backup's schema beside it as every migration does, and holds it for review under the reserved epoch;
    - it moves the database it replaces aside, its `-wal`, `-shm` and `-journal` files first, to `lisa.sqlite.before-core-restore-<restore>` with the same suffixes;
    - it renames the held copy to `lisa.sqlite`.

    Nothing is deleted, and no move replaces a file. Once installed, the record is kept as `core-restore-<restore>.json`.
  - It prints:
    - the dataset, and the backup's position, epoch and roster version;
    - the backup and the key that signed it;
    - the restore and its record;
    - where the replaced database went;
    - the scopes held, and the recovery epoch reserved for the review;
    - what Core's evidence journal witnessed after the backup was taken, or that nothing did.

    `--json` prints the same as one object.
  - **A restore that stopped** leaves `core-restore.json`, for example after a crash, a full volume or a name in the way. The message says why it stopped and what to do next.
    - While the file is there, no host opens the data directory, `lisa core` reads nothing, and neither `lisa core restore` of another backup nor `lisa restore` runs. Each refusal names the restore and what to do.
    - Run `lisa core restore` again to finish it: with the same backup, even at another path, or with no manifest, from the backup it recorded. Once its held copy is whole, it finishes without the backup.
    - While it has installed nothing, `lisa core restore --abandon` abandons it. Its record is kept as `core-restore-<restore>.abandoned.json`, and the files it staged stay beside the database, which it never changed.
    - Once its held copy is whole, the restore may have begun to move the database aside, so it can only be finished.
    - A record that cannot be read refuses all of these. Move it aside only once the data directory's database is known to be whole.
    - Looking at the held copy through a connection that only reads, for example `sqlite3 -readonly`, may leave an empty `-wal` and `-shm` beside it. They stay there, empty, when the copy is installed.
    - A `-wal` or `-journal` file beside the held copy that is not empty means something wrote to the copy after it was held, and the restore refuses to install it.
  - **Held for review.** Until a review releases the hold, a host on the data directory starts in evidence-only mode:
    - it publishes nothing and serves devices only to take their evidence through Core's recovery routes ("Returning devices" below);
    - it registers and runs no source, and runs no delivery, reminder, maintenance or Core follow-up;
    - it saves no schedule, and refuses imports and local installations;
    - its v1 API answers only `GET /v1/health`. Every other v1 request answers 503 `unavailable` naming the hold, after the owner listener's check that the caller is on this machine and before the owner's credential is checked;
    - Core's administration still answers the owner. `lisa core status` shows the hold, and `revoke` and `delegate` are refused;
    - it writes nothing to Core's evidence journal, which it checks as at a start ("Core's evidence journal (R2)" above).

    `lisa core recovery` reviews the restore and releases the hold, while no host runs (below). A host that was running stays in evidence-only mode until it stops, even once the hold is released: start it again afterwards.
  - Exit codes:
    - 0: restored, finished or abandoned;
    - 1: refused, or stopped, with the reason and what to do next;
    - 3: the configuration is invalid;
    - 4: the data directory is in use;
    - 64: `--abandon` was given a manifest or `--unwitnessed`.
- **Reviewing a Core restore (R2).** A restore holds Core until its review releases it. Any other copy of the dataset that could start may have written after the backup was taken, and could write again: the machine you restored from, a copy of its data directory, another restore of its backups. The review fences each such copy for good and imports its tail, so that the restored Core holds whatever any copy decided. It then settles the deliveries and reminders the restore holds, and releases it.
  - Every command below runs only while no host runs. It holds the data directory's lock, so while `lisa serve` runs it exits 4 and changes nothing. It is refused while a restore or the install of a tail has not finished there, with what to do next, and in a data directory without a Core dataset. Each accepts `--config`, `--data-dir` and `--json`.
  - `lisa core recovery`, or `lisa core recovery list`, lists every restore of the dataset, newest first. For one that holds Core it shows the scopes held, the backup's cut, the reserved epoch, the inventory and each copy in it, the settlement, what Core's evidence journal witnessed, and what keeps the release from taking effect. A released restore takes one line, with the basis of its release. Then it lists the fences that this copy's own ledger records. A fence that a restore consumed names that restore: a restored Core lists, consumed, the fence of a copy whose tail it installed.
  - **1. Name every copy.** `lisa core recovery add-copy --name <name>` adds a copy to the inventory of the newest restore that holds Core, or of `--restore <restore>`, and prints its fence request: owner text that begins `lisa-fence:1:`.
    - The name is 1–64 bytes without control characters or line breaks, and unique in the inventory. An inventory holds at most 16 copies.
    - `lisa core recovery request <copy>` prints the request again. It is the same request, so a fence already made from it stands.
    - Adding a copy withdraws the confirmation of the inventory and the settlement of the deliveries and reminders: give them again with the copy in view.
  - **2. Fence each copy, at the copy.** Stop the copy's host, then run `lisa core fence <request> --output <directory>` there, with that copy's configuration and signing key.
    - The fence is recorded in the copy's own ledger, at its head. From then on no host opens the copy, and `lisa serve` there exits 6 saying so. Do not start it again: keep it as evidence.
    - The tail, a Core backup of the fenced database signed with the copy's current key, and the statement beside it, named after the tail's database with `.fence.json` appended, go into the output directory. It must lie outside the copy's data directory.
    - A request for another dataset is refused, and so is the restored Core's own request: it is the copy under review. A signing key that is not the copy's current key is refused.
    - Running it again for the same request writes another tail and statement, should the first be lost. The fence stays as it was.
    - When the copy keeps an evidence journal, the fence is appended to it before the tail is written, and the command prints what it appended, or why it could not. The fence stands either way.
  - **3. Import each tail.** Carry the tail's database, its manifest and the statement to the restored Core's machine, outside its data directory, and run `lisa core recovery import-tail <statement>` there. The tail is verified against the restored history:
    - a tail that the restored history holds, from a copy that stopped before the backup, settles its copy, and nothing is installed;
    - a tail that holds the restored history, from a copy that went on after the backup or wrote nothing since, is installed in place of the restored database, with the review carried over. The restored database is moved aside to `lisa.sqlite.before-core-tail-<copy>`, never deleted, and the install's record is kept as `core-recovery-tail-<copy>.json`;
    - a tail that competes with the restored history, where neither holds the other, is refused and the fork recorded. Its copy stays outstanding, and the restore keeps holding Core.
  - **A copy that cannot be fenced**, because it was destroyed or lost: `lisa core recovery attest <copy> --attestation <text>` records your word that it is stopped and cannot start. An attestation settles nothing: the restore stays held while any copy in its inventory is not fenced.
  - **4. Confirm the inventory.** `lisa core recovery confirm-inventory` confirms that the inventory names every copy that could start.
  - **5. Settle the deliveries and reminders.** `lisa core recovery settle-deliveries cancel-open|resume-open` is the last step before the release. It is refused until the inventory is confirmed and every copy in it is fenced and its tail imported, since a copy may send or fire until its fence. The settlement and its effect are recorded in one transaction, audited as yours. When the restore read Core's evidence journal, the settlement reads it again first, and settles every delivery the journal witnessed being submitted ("Restoring with the evidence journal (R2)" below).
    - `cancel-open` closes every delivery still open and suppresses every reminder already due, with a reason that names the restore. A delivery whose attempt was submitting becomes outcome unknown and is never resent, as after an interrupted submission; any other open delivery is cancelled. A reminder not yet due stays scheduled. Choose it when a copy that the restore replaced may have sent or fired them.
    - `resume-open` changes none of them, and the host handles them as after any downtime when it starts. Choose it only when no copy that the restore replaced could have sent them.
    - Settling again replaces the settlement.
  - **6. Release.** `lisa core recovery release` releases the newest restore that holds Core, or `--restore <restore>`, once nothing is outstanding; otherwise it lists what is. The last release confirms Core's new recovery epoch with a recovery head signed by the configured signing key, which must be Core's current key. When Core keeps an evidence journal, the last release appends what the review committed, and prints what it appended, or why it could not. A release first reads again the journal its restore read; the last one adopts that journal, or begins a new one after a restore made with `--unwitnessed` (below). The host serves again from its next start.
  - **7. Open admission.** Admission stays closed after the release. `lisa core admission open` opens it once no restore holds Core and coverage is complete. `lisa core admission close` closes it at any time.
    - While admission is closed, Core decides no change, yours included: a change to a task, idea, capture or preference answers 503 `unavailable`, "the store is temporarily unavailable".
  - **Returning devices.** Restore Core with the TLS key its backup's roster pins, as a restore onto Core's own machine keeps it, or with a next pin that roster carried: a device accepts only a server key that the roster it holds pins, so no returning device reaches a Core served with any other key. The restore retired every device's credential. While the restore holds Core, each device that reaches it reports its evidence through Core's recovery routes: the roster it verified last, the receipts Core gave it and the operations it may have submitted without a receipt. The evidence grants nothing, and a roster in it that shows an installation revoked takes effect at once. `lisa core recovery` lists the devices with the review: each installation of the roster, in the roster's order, by installation ID, with its reports by what their facts say of the history and its reauthorization. A fact the history does not hold keeps the release from taking effect until a fenced copy's tail holds it; a fork never holds.
    - **8. Reauthorize each returning device.** After the release, `lisa core recovery reauthorize <installation>` reauthorizes a device that is yours and that you still use. The device then replaces its credential on its own, the next time it reaches Core, once it has reported its evidence and verified Core's trust after the release; nothing is entered on the device. A reauthorization grants nothing else, and reauthorizing again changes nothing and says so. It is refused while a restore holds Core, and for an installation revoked in Core's roster or in a roster a device reported: that device must enroll again as a new device. Revoke a device you do not recognize with `lisa core revoke` instead. The installation's ID is read as `lisa core revoke` reads it.
    - **Containment.** A report received after the release that shows history Core lacks contains Core at once: coverage becomes incomplete, admission closes and no credential is replaced. `lisa core status` says so, `lisa core recovery` lists the report, and opening admission is refused. No command settles containment yet: it stands until the owner's disposition, which is later work.
  - A copy or restore ID is 22 base64url characters, as `lisa core recovery` prints it, and may begin with `-`. `request` and `attest` read the copy's ID as written, as `lisa core revoke` reads an installation's, and their only help option is `--help`. A restore ID that begins with `-` is given as `--restore=-…`, and an attestation as `--attestation=-…`.
  - **An install that stopped** leaves `core-recovery-tail.json`, as a restore that stopped leaves `core-restore.json`. The message says why it stopped and what to do next.
    - While the file is there, no host opens the data directory, and neither the `lisa core` commands that read it nor `lisa restore` run there. Each refusal names the install and what to do.
    - Run `lisa core recovery import-tail` again to finish it: with the same statement, even at another path, or with none, from the statement it recorded. Once its held copy is whole, it finishes without the statement or the tail. Another tail is refused until it finishes.
    - While it has replaced nothing, `lisa core recovery import-tail --abandon` abandons it. Its record is kept as `core-recovery-tail-<copy>.abandoned-<milliseconds>.json`, and the copies it staged stay beside the database. A run that finds a staged copy left by an earlier run moves it aside as `lisa.sqlite.core-tail-<copy>.interrupted-<milliseconds>`.
    - Once its held copy is whole, the install may have begun to move the restored database aside, so it can only be finished.
    - A record that cannot be read refuses all of these. Move it aside only once the data directory's database is known to be whole.
    - A `-wal` or `-journal` file beside the held copy that is not empty means something wrote to the copy after it was held, and the install refuses it.
  - Exit codes:
    - 0: done;
    - 1: refused, or stopped, with the reason and what to do next;
    - 3: the configuration is invalid;
    - 4: the data directory is in use;
    - 64: the command line could not be parsed, for example `--abandon` given a statement.
- **Restoring with the evidence journal (R2).** The backup of a Core that keeps an evidence journal names the journal and the last entry its ledger published there, the backup's prefix. Whatever the journal holds after the prefix happened after the backup was taken. The restore reads it, and the review holds the restored Core to it: the journal can keep a restore from being released, and never releases one.
  - **At the restore.** Before it records anything, `lisa core restore` reads the journal in the configured `core.journalDirectory`, checked where it lies as at a start.
    - Every entry must verify from the backup's signing-key history, or from a key that a continuity statement in the journal introduces, and belong to the journal the manifest names. The journal must hold the prefix, with its digest. Prefix 0, a journal the backup's ledger had published nothing to, is read from its first entry.
    - The restore is refused, and nothing changes, when the directory is not configured or cannot be used, holds no entry, ends before the prefix, holds another journal, or holds another entry under the prefix: another copy of the journal's directory, or another writer, wrote it. Each refusal names `--unwitnessed`.
    - A run that finishes a stopped restore does not read the journal again: the hold recorded what was read.
  - **What it prints.** The restore names the journal, the prefix and the last entry it read, and counts by kind the events witnessed after the prefix.
    - When the journal witnessed delivery attempts after the prefix, a line counts them and their deliveries. The settlement makes those that the database holds open outcome unknown, never resent.
    - Each ledger fact the journal witnessed that the restored history does not hold gives a line that begins `not held:`.
    - `lisa core recovery` lists the same, without the `not held:` lines: it lists their reasons among what keeps the release from taking effect.
  - **What the history must hold.** Before a release, the history under review must hold every ledger fact the journal witnessed after the prefix: every signing key, epoch, roster version, revocation, recovery head, deletion, fence and restore. Writers, starts and delivery attempts are not ledger facts.
    - A missing fact usually comes from a copy that went on after the backup. Fence it and import its tail: the installed tail holds what it wrote.
    - Each kind of fact still missing is listed, naming the first and how many there are. The release is refused until the history holds them.
  - **Settling the deliveries.** `lisa core recovery settle-deliveries` reads the journal again first. It must still be the journal the restore read, and hold the last entry the review read, with its digest. Entries after that one, which copies wrote until their fences, are recorded, and the review reads through them. Then, under either settlement and before `cancel-open` closes anything, every delivery the journal witnessed being submitted is settled:
    - one the database holds open becomes outcome unknown and is never resent. Its attempt is finished with a reason that names the restore, and the change is audited as yours;
    - one already closed stays as it is;
    - one the database does not hold, created after the backup was taken, is counted.

    The command prints the three counts.
  - **Entries after the settlement.** While a settlement stands, every copy in the inventory is fenced. An entry after the last one the review read was therefore written by a copy that the inventory does not name, and the settlement and the release refuse it. Add that copy with `lisa core recovery add-copy`, which withdraws the confirmation and the settlement; fence it, import its tail, and confirm and settle again.
  - **The release** reads the journal again, which must end at the last entry the review read.
    - When the database records publishing an entry of that journal, the journal must hold that entry with its digest: a history that published another entry there is refused.
    - When the history installed published less of the journal than the review read, the last release adopts the journal at that entry, and prints "this Core continues the journal its restore read, from entry N". The restored Core continues the journal from there, and its next entry begins by naming its writer.
  - **Restoring without the journal.** `lisa core restore --unwitnessed <manifest>` restores without reading the journal. Choose it only when the journal is lost or cannot be read, and you accept that nothing witnesses what the dataset committed and submitted after the backup was taken. The restore says so.
    - While the restore holds Core, the configured directory must hold no entry: configure an empty one, and keep the old journal as evidence.
    - The last release begins a new journal in place of the backup's, which names it with the last entry the installed history published there, and appends its first entry in the configured directory. When it cannot begin there, Core begins it at the next start in a directory that holds no entry. The release prints the new journal and the one it replaces.
    - While that new journal has not begun, `lisa core journal start --replacing` replaces it again, once the review released the restore, with a journal that names the one the restore did not read.
  - **A backup without a journal**, of format `lisa-core-backup-1`, has nothing to read, even with `--unwitnessed`, and the restore says so.
  - **While the restore holds Core**, a host writes nothing to the journal and checks it without writing. The journal the review read must hold the entry the database recorded publishing, and end at the last entry the review read; after a restore made with `--unwitnessed`, the directory must hold no entry. Each problem is reported, as `lisa core status` shows it, with what you can do while the restore holds Core: `lisa core recovery` shows what the review still needs, and the journal stays evidence.
- **Re-anchoring Core after a lost signing key (R2).** Core signs its ledger, rosters and recovery heads with its signing key, and a device accepts Core's next key only through a continuity statement that the key before it signed. When the private part of Core's current key is lost for good, nothing can sign that statement, and no host starts with another key: `lisa serve` exits 6, saying that such a key is replaced only by re-anchoring Core. A re-anchor run holds Core at its own head for review, as a restore holds a restored database, and its release opens a new key where the lost key ends. Each device then takes the new key from a text you give it yourself.
  - Every command below runs only while no host runs. It holds the data directory's lock, so while `lisa serve` runs it exits 4 and changes nothing, saying that Core is re-anchored while no host runs. Each accepts `--config`, `--data-dir` and `--json`.
  - **1. Configure the new key.** Create a new P-256 key in a new file, as at setup ("Lisa Core" in `docs/SETUP-LINUX.md`), and point `core.signingKeySecret` at it. Keep a protected copy of it from the start: only that key releases the run.
  - **2. Hold the run.** `lisa core reanchor --lost-key <key ID>` names the lost key: Core's current signing key, as the 64 lower-case hexadecimal digits that `lisa core status` prints for Core's signer. In one transaction the run records the lost key and the configured key, holds Core for review at its head under a fresh recovery epoch, closes admission and retires every device credential, as a restore does. It signs nothing. It prints the run, the position, epoch and roster version it holds Core at, the two keys, the scopes held and the reserved epoch, and what Core's evidence journal witnessed.
    - When Core keeps an evidence journal, the run first reads it after the last entry the ledger recorded publishing there, as a restore reads it after its backup's prefix ("Restoring with the evidence journal (R2)" above): another copy of the dataset wrote any entry after that one. The run is refused when it cannot read the journal, saying why. `--unwitnessed` re-anchors without reading it; the release then begins a new journal in place of the old one, which it names. When Core keeps no journal, the run says that nothing witnessed whether the dataset committed or submitted more than this database holds.
    - It is refused, and nothing changes, when the key it names is not a key ID, is the configured key (Core still holds its private part, so there is nothing to re-anchor) or is not Core's current signing key; when the configured key is one of Core's keys already, or Core's history holds 16 keys; when a restore or another run holds Core, a fence keeps this copy from writing, or a device's evidence received after a release contained Core; and when the journal cannot be read and `--unwitnessed` was not given.
    - Until the release, a host on the data directory starts with the new key in evidence-only mode, as after a restore ("Held for review" above), and `lisa core status` names the run.
  - **3. Review the run** with `lisa core recovery`, as a restore is reviewed ("Reviewing a Core restore (R2)" above). The listing, the answers and refusals of its steps, the reasons that close deliveries and reminders, and the release name the run as a re-anchor run. Two steps differ:
    - **The inventory** names every other copy of the dataset that could start, as for a restore, but may be confirmed with no copy: the database the run holds is the history.
    - **A copy** is settled by its fence and tail, or by your attestation that it is stopped (`lisa core recovery attest`), which settles nothing for a restore: a copy that holds only the lost key cannot extend the history Core signs from the release on. Fence a copy that may have written after the run's head, such as one that kept the lost key: `lisa core recovery import-tail` installs its tail, with the run kept, and the history then holds what it wrote.
  - **4. Release** with `lisa core recovery release`, with the run's new key still configured. With any other key the release is refused, naming the key the run needs, and nothing changes. The release closes the lost key's validity at a position and opens the new key there, confirms the reserved epoch with a roster and a recovery head that the new key signs, keeping Core's origin, TLS pins, export key and members, and signs the proof that devices verify. It prints its basis, the confirmed epoch and the position from which the new key signs. When Core keeps an evidence journal, it appends the re-anchor, signed by the new key, or begins the new journal after `--unwitnessed`. From then on no host starts with the lost key's configuration.
  - **5. Open admission** with `lisa core admission open`, as after a restore. Until then Core decides no change, yours included.
  - **6. Give each device its text.** `lisa core reanchor-text <installation>` prints the `lisa-reanchor:2:` text of the newest released run for the device of an active installation of Core's roster, after a line that names the installation, its device, the run and the position from which the new key signs. Give it to that device only, yourself, out of band: the text is what vouches for the new key to that device. It grants nothing at Core.
    - The installation's ID is read as `lisa core revoke` reads it.
    - It is refused before the release, for an installation that is revoked or unknown (a revoked device enrolls again), and when Core was never re-anchored.
    - The device takes the text through its recovery. Once the run is released, it asks Core for the proof the text names, over its own client certificate, and installs Core's new key only if the proof verifies against the trust the device holds: the rosters and keys it verified, its members and its revocations. A text for another device or dataset is refused before anything is sent, and a text that differs from the one printed, or a proof changed on its way, installs nothing. Until the device has its text, it cannot verify Core after the release and asks for no new credential.
    - Entering the text on a device is the apps' later work: the device's side runs in a portable client, verified on Linux with synthetic devices, not yet in the iOS or macOS apps.
  - **7. Reauthorize each device** that is yours with `lisa core recovery reauthorize <installation>`, as after a restore. Once the device has installed its text and reported its evidence, it replaces the credential the run retired.
  - **Keep the new key until the release.** No command abandons a run. A run whose new key is lost before its release can be neither released, since only that key releases it, nor replaced, since no run starts while another holds Core; and a restore needs the key that signed its backup.
  - **A later loss.** When the new key is lost in turn, re-anchor again once the first run is released. Core gives only the newest run's texts, and a device that missed an earlier re-anchor enrolls again.
  - Exit codes:
    - 0: done;
    - 1: refused, with the reason;
    - 3: the configuration is invalid;
    - 4: the data directory is in use;
    - 64: the command line could not be parsed, for example `reanchor` without `--lost-key`.
- **Restore.** `lisa restore <backup file>` restores into a data directory that no host holds. The replaced database is kept beside it.
  - A backup from a newer schema is refused.
  - An older one is migrated forward after a pre-migration backup.
  - A backup that holds a Lisa Core dataset (R2) is refused, and so is replacing a database that holds one: restoring would rewind what devices have confirmed. Nothing is changed. Restore a Core backup with `lisa core restore`, which holds the restored Core for review under a new recovery epoch.
  - While a Core restore has not finished in the data directory, `lisa restore` is refused.
- **Export.** `lisa export` writes versioned JSON of all owner data, without credentials, verifiers or tokens.

## Logs and health

- **Logs.** Logs are structured and redacted (D-09). Private values appear only as short fingerprints; secrets never appear.
- **Health.** `lisa status` and `GET /v1/health` report:
  - the runtime status and the last cycle's outcome;
  - delivery modes and outbox counts;
  - each source's freshness and failure class;
  - devices that cannot receive notifications, with the reason.

## Resource bounds (OPS-02)

Every bound is set in the configuration file's `limits` section, with documented defaults. The bounds cover:
- message and feed sizes;
- items per synchronization pass;
- recurrence expansion;
- concurrent source synchronizations;
- model input, output and daily requests;
- delivery attempts;
- log size;
- raw-content size.

Model repair is limited to one attempt. No polling or expansion loop is unbounded.
