// The versioned schema: explicit, append-only migrations. Never edit a released migration; add a new one.

import Foundation

/// One schema migration, applied in its own transaction together with the `user_version` update.
public struct Migration: Hashable, Sendable {
    public let version: Int
    public let summary: String
    public let statements: [String]

    public init(version: Int, summary: String, statements: [String]) {
        self.version = version
        self.summary = summary
        self.statements = statements
    }
}

/// Lisa's migrations, oldest first.
public enum Migrations {
    public static let all: [Migration] = [
        version1, version2, version3, version4, version5, version6, version7, version8, version9, version10,
        version11, version12, version13, version14, version15, version16, version17,
    ]

    /// The newest schema version this build understands.
    public static var latestVersion: Int { all.map(\.version).max() ?? 0 }

    /// Statements creating a record table with indexed columns.
    static func table(_ name: String, _ columns: [(String, String, Bool)]) -> [String] {
        let extra = columns.map { ", \($0.0) \($0.1)" }.joined()
        var statements = [
            "CREATE TABLE \(name) (id TEXT PRIMARY KEY, revision INTEGER NOT NULL, updated_at INTEGER NOT NULL, body TEXT NOT NULL\(extra))"
        ]
        for (column, _, unique) in columns {
            statements.append("CREATE \(unique ? "UNIQUE " : "")INDEX \(name)_\(column) ON \(name)(\(column))")
        }
        statements.append("CREATE INDEX \(name)_updated_at ON \(name)(updated_at)")
        return statements
    }

    static let version1 = Migration(
        version: 1, summary: "core collections",
        statements:
            table(
                "sources",
                [("kind", "TEXT", false), ("configuration_key", "TEXT", true), ("enabled", "INTEGER", false)])
            + table(
                "evidence", [("source_id", "TEXT", false), ("external_id", "TEXT", false), ("kind", "TEXT", false)])
            + table(
                "emails",
                [
                    ("source_id", "TEXT", false), ("dedup_key", "TEXT", true), ("message_id", "TEXT", false),
                    ("received_at", "INTEGER", false), ("extraction", "TEXT", false),
                ])
            + table(
                "occurrences",
                [
                    ("source_id", "TEXT", false), ("natural_key", "TEXT", true), ("uid", "TEXT", false),
                    ("start_at", "INTEGER", false), ("end_at", "INTEGER", false), ("status", "TEXT", false),
                ])
            + table(
                "tasks",
                [
                    ("status", "TEXT", false), ("confirmation", "TEXT", false), ("deadline_at", "INTEGER", false),
                    ("origin", "TEXT", false),
                ])
            + table("proposals", [("match_state", "TEXT", false), ("created_at", "INTEGER", false)])
            + table("ideas", [("lifecycle", "TEXT", false), ("created_at", "INTEGER", false)])
            + table(
                "captures",
                [("request_id", "TEXT", true), ("captured_at", "INTEGER", false), ("processing", "TEXT", false)])
            + table("preferences", [("key", "TEXT", true)])
            + table(
                "news",
                [
                    ("source_id", "TEXT", false), ("dedup_key", "TEXT", true), ("published_at", "INTEGER", false),
                    ("retrieved_at", "INTEGER", false),
                ])
            + table("plans", [("natural_key", "TEXT", true), ("local_date", "TEXT", false)])
            + table("briefs", [("natural_key", "TEXT", true), ("local_date", "TEXT", false), ("state", "TEXT", false)])
            + table(
                "reminders",
                [
                    ("occurrence_key", "TEXT", true), ("state", "TEXT", false), ("due_at", "INTEGER", false),
                    ("subject_key", "TEXT", false), ("rule", "TEXT", false),
                ])
            + table(
                "deliveries",
                [
                    ("idempotency_key", "TEXT", true), ("state", "TEXT", false), ("next_attempt_at", "INTEGER", false),
                    ("lease_expires_at", "INTEGER", false), ("channel", "TEXT", false),
                    ("recipient_key", "TEXT", false),
                ])
            + table("audit", [("at", "INTEGER", false), ("action", "TEXT", false)])
            + [
                "CREATE TABLE raw_content (id TEXT PRIMARY KEY, kind TEXT NOT NULL, stored_at INTEGER NOT NULL, size INTEGER NOT NULL, data BLOB NOT NULL)",
                "CREATE INDEX raw_content_stored_at ON raw_content(stored_at)",
            ])

    static let version2 = Migration(
        version: 2, summary: "paired devices and notification occurrences",
        statements:
            table(
                "devices",
                [("installation_id", "TEXT", true), ("credential_verifier", "TEXT", true), ("state", "TEXT", false)])
            + table(
                "notifications",
                [
                    ("occurrence_key", "TEXT", true), ("subject_key", "TEXT", false), ("category", "TEXT", false),
                    ("state", "TEXT", false), ("created_at", "INTEGER", false),
                ]))

    static let version3 = Migration(
        version: 3, summary: "API idempotency records; delivery payload keys backfilled from stored records",
        statements:
            table("idempotency", [("scoped_key", "TEXT", true), ("expires_at", "INTEGER", false)]) + [
                "ALTER TABLE deliveries ADD COLUMN payload_key TEXT",
                """
                UPDATE deliveries SET payload_key = COALESCE(
                    'reminder:' || json_extract(body, '$.payload.reminder._0'),
                    'brief:' || json_extract(body, '$.payload.brief._0'),
                    'notification:' || json_extract(body, '$.payload.notification._0'))
                """,
                "CREATE INDEX deliveries_payload_key ON deliveries(payload_key)",
            ])

    /// A request ID identifies a capture only together with its caller (D-35), so two devices may use the same ID.
    /// The unique `request_id` column now holds `Capture.requestKey`, `<principal>:<request ID>`, derived here from
    /// each stored record exactly as `Principal.description` spells the caller.
    static let version4 = Migration(
        version: 4, summary: "capture request keys name the caller as well as the request ID",
        statements: [
            """
            UPDATE captures SET request_id = (CASE
                WHEN json_type(body, '$.principal.pairedDevice') IS NOT NULL
                    THEN 'device:' || json_extract(body, '$.principal.pairedDevice._0')
                WHEN json_type(body, '$.principal.localOwner') IS NOT NULL THEN 'local-owner'
                WHEN json_type(body, '$.principal.runtime') IS NOT NULL THEN 'runtime'
                WHEN json_type(body, '$.principal.model') IS NOT NULL THEN 'model'
                WHEN json_type(body, '$.principal.demonstration') IS NOT NULL THEN 'demonstration'
                END) || ':' || json_extract(body, '$.requestID')
            WHERE json_extract(body, '$.requestID') IS NOT NULL
            """
        ])

    /// The R2 Core ledger (R2 plan §3.2–§3.4, §4.5): Core's identity and epochs, its signing-key history and signer
    /// continuity, signed rosters and recovery heads, writer links, every operation identity with its decision and
    /// signed receipt, dependency waits, canonical entity states and the change log, plus redacted security events.
    /// Positions increase across epochs; each epoch records where it starts. Secrets never enter these tables.
    static let version5 = Migration(
        version: 5, summary: "R2 Core ledger",
        statements: [
            """
            CREATE TABLE ledger_identity (
                singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
                dataset BLOB NOT NULL,
                epoch BLOB NOT NULL,
                head_confirmation INTEGER NOT NULL CHECK (head_confirmation >= 0),
                position INTEGER NOT NULL CHECK (position >= 0),
                epoch_start INTEGER NOT NULL CHECK (epoch_start >= 0),
                compacted_through INTEGER NOT NULL CHECK (compacted_through >= 0),
                roster_version INTEGER NOT NULL CHECK (roster_version >= 0),
                policy_version INTEGER NOT NULL CHECK (policy_version >= 0),
                origin TEXT NOT NULL,
                tls_pins BLOB NOT NULL,
                export_key BLOB NOT NULL,
                roster_max_age_s INTEGER NOT NULL,
                coverage_complete INTEGER NOT NULL CHECK (coverage_complete IN (0, 1)),
                admission_open INTEGER NOT NULL CHECK (admission_open IN (0, 1)),
                created_ms INTEGER NOT NULL
            ) STRICT
            """,
            """
            CREATE TABLE ledger_epochs (
                epoch BLOB PRIMARY KEY,
                ordinal INTEGER NOT NULL UNIQUE,
                confirmation INTEGER NOT NULL,
                start_position INTEGER NOT NULL,
                superseded INTEGER NOT NULL CHECK (superseded IN (0, 1)),
                started_ms INTEGER NOT NULL
            ) STRICT
            """,
            "CREATE TABLE ledger_heads (ordinal INTEGER PRIMARY KEY, confirmation INTEGER NOT NULL, head BLOB NOT NULL) STRICT",
            """
            CREATE TABLE ledger_signing_keys (
                ordinal INTEGER PRIMARY KEY,
                key_id TEXT NOT NULL UNIQUE,
                public_key BLOB NOT NULL,
                from_position INTEGER NOT NULL,
                until_position INTEGER CHECK (until_position IS NULL OR until_position > from_position)
            ) STRICT
            """,
            "CREATE TABLE ledger_continuity (ordinal INTEGER PRIMARY KEY, statement BLOB NOT NULL) STRICT",
            """
            CREATE TABLE ledger_rosters (
                version INTEGER PRIMARY KEY,
                epoch BLOB NOT NULL,
                position INTEGER NOT NULL,
                digest BLOB NOT NULL,
                roster BLOB NOT NULL,
                issued_ms INTEGER NOT NULL
            ) STRICT
            """,
            """
            CREATE TABLE ledger_writer_links (
                origin BLOB NOT NULL,
                incarnation BLOB NOT NULL,
                predecessor BLOB,
                predecessor_last_sequence INTEGER,
                link BLOB NOT NULL,
                received_ms INTEGER NOT NULL,
                PRIMARY KEY (origin, incarnation),
                CHECK ((predecessor IS NULL) = (predecessor_last_sequence IS NULL))
            ) STRICT
            """,
            "CREATE INDEX ledger_writer_links_predecessor ON ledger_writer_links (origin, predecessor)",
            """
            CREATE TABLE ledger_operations (
                operation_id BLOB PRIMARY KEY,
                digest BLOB NOT NULL,
                origin BLOB NOT NULL,
                incarnation BLOB NOT NULL,
                sequence INTEGER NOT NULL CHECK (sequence >= 1),
                signer_key_id TEXT NOT NULL,
                entity_type TEXT NOT NULL,
                entity_id TEXT NOT NULL,
                verb TEXT NOT NULL,
                target_type TEXT,
                target_id TEXT,
                envelope BLOB,
                state TEXT NOT NULL CHECK (state IN ('waiting', 'ready', 'decided')),
                outcome TEXT CHECK (outcome IN ('accepted', 'accepted_with_conflict', 'rejected')),
                reason TEXT,
                epoch BLOB,
                position INTEGER,
                receipt BLOB,
                received_ms INTEGER NOT NULL,
                decided_ms INTEGER,
                UNIQUE (origin, incarnation, sequence),
                CHECK ((state = 'decided') = (outcome IS NOT NULL AND position IS NOT NULL AND receipt IS NOT NULL))
            ) STRICT
            """,
            "CREATE INDEX ledger_operations_pending ON ledger_operations (state, received_ms) WHERE state != 'decided'",
            "CREATE INDEX ledger_operations_target ON ledger_operations (target_type, target_id) WHERE target_type IS NOT NULL",
            """
            CREATE TABLE ledger_waits (
                operation_id BLOB NOT NULL REFERENCES ledger_operations (operation_id),
                dependency BLOB NOT NULL,
                digest BLOB,
                PRIMARY KEY (operation_id, dependency)
            ) STRICT
            """,
            "CREATE INDEX ledger_waits_dependency ON ledger_waits (dependency)",
            """
            CREATE TABLE ledger_entities (
                entity_type TEXT NOT NULL,
                entity_id TEXT NOT NULL,
                revision INTEGER NOT NULL CHECK (revision >= 0),
                state BLOB,
                tombstone_operation BLOB,
                tombstone_digest BLOB,
                position INTEGER NOT NULL,
                PRIMARY KEY (entity_type, entity_id),
                CHECK ((tombstone_operation IS NULL) = (tombstone_digest IS NULL)),
                CHECK (tombstone_operation IS NULL OR state IS NULL)
            ) STRICT
            """,
            """
            CREATE TABLE ledger_changes (
                position INTEGER PRIMARY KEY,
                epoch BLOB NOT NULL,
                kind TEXT NOT NULL CHECK (kind IN ('entity', 'tombstone', 'removal', 'decision')),
                entity_type TEXT,
                entity_id TEXT,
                record BLOB NOT NULL,
                committed_ms INTEGER NOT NULL
            ) STRICT
            """,
            "CREATE INDEX ledger_changes_entity ON ledger_changes (entity_type, entity_id, position) WHERE entity_type IS NOT NULL",
            """
            CREATE TABLE ledger_security_events (
                id INTEGER PRIMARY KEY,
                at_ms INTEGER NOT NULL,
                kind TEXT NOT NULL,
                principal BLOB,
                operation_id BLOB,
                recorded_digest BLOB,
                observed_digest BLOB
            ) STRICT
            """,
        ])

    /// Core's own writer and its durable follow-ups (R2 plan §3.2, §3.3): Core writes its own changes as signed
    /// operations under a Core origin that is never a roster member, with a new writer incarnation at every start so
    /// no dot is reused after a restore. Follow-ups are the recomputation work a decision leaves for the application,
    /// recorded in the deciding transaction.
    static let version6 = Migration(
        version: 6, summary: "R2 Core writer and follow-ups",
        statements: [
            """
            CREATE TABLE ledger_core_writer (
                singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
                origin BLOB NOT NULL,
                incarnation BLOB NOT NULL,
                sequence INTEGER NOT NULL CHECK (sequence >= 0),
                predecessor BLOB,
                predecessor_last_sequence INTEGER,
                started_ms INTEGER NOT NULL,
                CHECK ((predecessor IS NULL) = (predecessor_last_sequence IS NULL))
            ) STRICT
            """,
            """
            CREATE TABLE ledger_followups (
                id INTEGER PRIMARY KEY,
                payload BLOB NOT NULL,
                created_ms INTEGER NOT NULL
            ) STRICT
            """,
        ])

    /// Member authentication and replication acknowledgements on Core's device listener (R2 plan §4.1, §5.1): the
    /// SHA-256 verifier of each installation's 256-bit device credential, never the credential, and the latest
    /// installed position each installation reported for a scope. A report is evidence about the device; Core never
    /// advances it on its own.
    static let version7 = Migration(
        version: 7, summary: "R2 member credentials and replication checkpoints",
        statements: [
            """
            CREATE TABLE ledger_member_credentials (
                installation BLOB PRIMARY KEY,
                verifier BLOB NOT NULL UNIQUE CHECK (length(verifier) = 32),
                issued_ms INTEGER NOT NULL
            ) STRICT
            """,
            """
            CREATE TABLE ledger_checkpoints (
                installation BLOB NOT NULL,
                scope TEXT NOT NULL,
                epoch BLOB NOT NULL,
                position INTEGER NOT NULL CHECK (position >= 0),
                reported_ms INTEGER NOT NULL,
                PRIMARY KEY (installation, scope)
            ) STRICT
            """,
        ])

    /// First-bootstrap enrollment (R2 plan §4.2, §4.4): each owner invitation with the domain-separated hash of its
    /// token while it is open and never the token, its failed attempts and state, and once consumed the exact request
    /// digest, the candidate's key and identities and the signed result, which a purge later drops. Core's token-free
    /// challenges are single-use and bound to one invitation.
    static let version8 = Migration(
        version: 8, summary: "R2 first-bootstrap enrollment",
        statements: [
            """
            CREATE TABLE ledger_enrollments (
                enrollment_id BLOB PRIMARY KEY CHECK (length(enrollment_id) = 16),
                name TEXT NOT NULL,
                class TEXT NOT NULL,
                issuer_key_id TEXT NOT NULL,
                mode TEXT NOT NULL CHECK (mode IN ('pin', 'ca')),
                leaf_pin BLOB NOT NULL CHECK (length(leaf_pin) = 32),
                created_ms INTEGER NOT NULL,
                expires_ms INTEGER NOT NULL,
                token_hash BLOB CHECK (token_hash IS NULL OR length(token_hash) = 32),
                failures INTEGER NOT NULL CHECK (failures >= 0),
                state TEXT NOT NULL CHECK (state IN ('open', 'consumed', 'cancelled', 'invalidated', 'expired')),
                closed_ms INTEGER,
                request_digest BLOB CHECK (request_digest IS NULL OR length(request_digest) = 32),
                candidate_key BLOB,
                installation BLOB,
                device BLOB,
                incarnation BLOB,
                result BLOB,
                consumed_ms INTEGER,
                CHECK ((state = 'open') = (token_hash IS NOT NULL)),
                CHECK ((state = 'open') = (closed_ms IS NULL)),
                CHECK ((state = 'consumed') = (request_digest IS NOT NULL)),
                CHECK ((state = 'consumed') = (consumed_ms IS NOT NULL)),
                CHECK (result IS NULL OR state = 'consumed')
            ) STRICT
            """,
            """
            CREATE TABLE ledger_enrollment_challenges (
                challenge BLOB PRIMARY KEY CHECK (length(challenge) = 16),
                enrollment_id BLOB NOT NULL,
                purpose TEXT NOT NULL CHECK (purpose IN ('bootstrap', 'query')),
                nonce BLOB NOT NULL UNIQUE CHECK (length(nonce) = 32),
                issued_ms INTEGER NOT NULL,
                expires_ms INTEGER NOT NULL,
                used_digest BLOB CHECK (used_digest IS NULL OR length(used_digest) = 32)
            ) STRICT
            """,
            "CREATE INDEX ledger_enrollment_challenges_enrollment ON ledger_enrollment_challenges (enrollment_id, purpose)",
        ])

    /// When Core first authenticated each member on its device listener (R2 plan §4.2), so that the owner can review
    /// an installation that enrolled but was never seen since. An installation that reported a checkpoint before this
    /// version had authenticated by then, so its earliest report stands in for its first authentication.
    static let version9 = Migration(
        version: 9, summary: "R2 first authentication of members",
        statements: [
            "ALTER TABLE ledger_member_credentials ADD COLUMN first_seen_ms INTEGER",
            """
            UPDATE ledger_member_credentials SET first_seen_ms = (
                SELECT MIN(reported_ms) FROM ledger_checkpoints
                WHERE ledger_checkpoints.installation = ledger_member_credentials.installation)
            """,
        ])

    /// Introduction redemption (R2 plan §4.3, §4.4): one row per introduction attempt, named by its presenter and
    /// pairing session. A row appears at the first submission of an authentic introduction, or at its presenter's
    /// withdrawal. While the attempt waits for the owner it holds the exact request (public keys, signatures and the
    /// pairing transcript, no bearer secret), Core's signed pending answer and the end of the submitting connection's
    /// certificate, all dropped when the attempt ends; once consumed, the device's identities and the signed result,
    /// which a purge later drops.
    static let version10 = Migration(
        version: 10, summary: "R2 introductions and pending owner decisions",
        statements: [
            """
            CREATE TABLE ledger_introductions (
                presenter BLOB NOT NULL CHECK (length(presenter) = 16),
                session BLOB NOT NULL CHECK (length(session) = 16),
                state TEXT NOT NULL CHECK (state IN ('open', 'pending', 'consumed', 'rejected', 'cancelled', 'expired',
                    'invalidated')),
                failures INTEGER NOT NULL CHECK (failures >= 0),
                deadline_ms INTEGER NOT NULL,
                delegated INTEGER NOT NULL CHECK (delegated IN (0, 1)),
                created_ms INTEGER NOT NULL,
                closed_ms INTEGER,
                name TEXT,
                class TEXT,
                request_digest BLOB CHECK (request_digest IS NULL OR length(request_digest) = 32),
                candidate_key BLOB,
                request BLOB,
                pending BLOB,
                leaf_not_after_ms INTEGER,
                installation BLOB,
                device BLOB,
                incarnation BLOB,
                result BLOB,
                consumed_ms INTEGER,
                PRIMARY KEY (presenter, session),
                CHECK ((state IN ('open', 'pending')) = (closed_ms IS NULL)),
                CHECK ((state = 'pending') = (request IS NOT NULL)),
                CHECK ((state = 'pending') = (pending IS NOT NULL)),
                CHECK ((state = 'pending') = (leaf_not_after_ms IS NOT NULL)),
                CHECK ((state = 'consumed') = (consumed_ms IS NOT NULL)),
                CHECK (state NOT IN ('pending', 'consumed') OR request_digest IS NOT NULL),
                CHECK (state <> 'open' OR request_digest IS NULL),
                CHECK ((request_digest IS NULL) = (candidate_key IS NULL)),
                CHECK (result IS NULL OR state = 'consumed')
            ) STRICT
            """,
            "CREATE INDEX ledger_introductions_session ON ledger_introductions (session)",
        ])

    /// Core restores held for review (R2 plan §6): one row per restore with the backup's cut it installed, the
    /// manifest it verified and the fresh epoch it reserved, and per restore the coverage of three scopes, each held
    /// until a later step records why it may be released. A restore retires every member credential it carried over.
    static let version11 = Migration(
        version: 11, summary: "R2 Core restores and coverage",
        statements: [
            """
            CREATE TABLE ledger_restores (
                restore_id BLOB PRIMARY KEY CHECK (length(restore_id) = 16),
                manifest_digest BLOB NOT NULL CHECK (length(manifest_digest) = 32),
                source_epoch BLOB NOT NULL CHECK (length(source_epoch) = 16),
                source_confirmation INTEGER NOT NULL CHECK (source_confirmation >= 0),
                source_position INTEGER NOT NULL CHECK (source_position >= 0),
                source_roster_version INTEGER NOT NULL CHECK (source_roster_version >= 1),
                source_roster_digest BLOB NOT NULL CHECK (length(source_roster_digest) = 32),
                source_created_ms INTEGER NOT NULL,
                signer_key_id TEXT NOT NULL,
                anchor_key_id TEXT NOT NULL,
                reserved_epoch BLOB NOT NULL UNIQUE CHECK (length(reserved_epoch) = 16),
                restored_ms INTEGER NOT NULL
            ) STRICT
            """,
            """
            CREATE TABLE ledger_coverage (
                restore_id BLOB NOT NULL,
                scope TEXT NOT NULL CHECK (scope IN ('identity', 'content', 'submission')),
                verified_through INTEGER NOT NULL CHECK (verified_through >= 0),
                released_ms INTEGER,
                basis TEXT,
                PRIMARY KEY (restore_id, scope),
                CHECK ((released_ms IS NULL) = (basis IS NULL))
            ) STRICT
            """,
            "ALTER TABLE ledger_member_credentials ADD COLUMN retired_ms INTEGER",
        ])

    /// The review that releases a restore's hold (R2 plan §6, §8): the owner's inventory of the other copies of the
    /// dataset, each with the fresh challenge its fence must answer, and what settled it; the fences recorded in a
    /// copy's own ledger, which keep that copy from ever writing again; whether the owner confirmed the inventory
    /// complete; the owner's settlement of the deliveries and reminders a restore holds apart from its coverage; and
    /// the restore that installed the database, whose reserved epoch its review confirms. A database restored before
    /// this version names the restore it recorded last, which installed it: a restore records itself after every
    /// restore its backup carried, whatever the clocks of the machines that ran them read.
    static let version12 = Migration(
        version: 12, summary: "R2 Core recovery review",
        statements: [
            """
            CREATE TABLE ledger_restore_copies (
                copy_id BLOB PRIMARY KEY CHECK (length(copy_id) = 16),
                restore_id BLOB NOT NULL CHECK (length(restore_id) = 16),
                name TEXT NOT NULL,
                challenge BLOB NOT NULL UNIQUE CHECK (length(challenge) = 32),
                added_ms INTEGER NOT NULL,
                state TEXT NOT NULL CHECK (state IN ('open', 'attested', 'fenced')),
                attestation TEXT,
                attested_ms INTEGER,
                statement_digest BLOB CHECK (statement_digest IS NULL OR length(statement_digest) = 32),
                tail_position INTEGER CHECK (tail_position IS NULL OR tail_position >= 0),
                tail_relation TEXT CHECK (tail_relation IS NULL OR tail_relation IN ('extends', 'prefix')),
                settled_ms INTEGER,
                CHECK ((attestation IS NULL) = (attested_ms IS NULL)),
                CHECK (state != 'attested' OR attestation IS NOT NULL),
                CHECK ((state = 'fenced') = (statement_digest IS NOT NULL)),
                CHECK ((statement_digest IS NULL) = (tail_position IS NULL)),
                CHECK ((statement_digest IS NULL) = (tail_relation IS NULL)),
                CHECK ((statement_digest IS NULL) = (settled_ms IS NULL))
            ) STRICT
            """,
            """
            CREATE TABLE ledger_fences (
                ordinal INTEGER PRIMARY KEY,
                restore_id BLOB NOT NULL CHECK (length(restore_id) = 16),
                copy_id BLOB NOT NULL CHECK (length(copy_id) = 16),
                challenge BLOB NOT NULL CHECK (length(challenge) = 32),
                position INTEGER NOT NULL CHECK (position >= 0),
                fenced_ms INTEGER NOT NULL,
                consumed_ms INTEGER,
                consumed_by BLOB CHECK (consumed_by IS NULL OR length(consumed_by) = 16),
                UNIQUE (restore_id, copy_id),
                CHECK ((consumed_ms IS NULL) = (consumed_by IS NULL))
            ) STRICT
            """,
            "ALTER TABLE ledger_restores ADD COLUMN inventory_confirmed_ms INTEGER",
            "ALTER TABLE ledger_restores ADD COLUMN delivery_settled_ms INTEGER",
            """
            ALTER TABLE ledger_restores ADD COLUMN delivery_settlement TEXT
                CHECK (delivery_settlement IS NULL OR delivery_settlement IN ('cancel_open', 'resume_open'))
            """,
            """
            ALTER TABLE ledger_identity ADD COLUMN installed_restore BLOB
                CHECK (installed_restore IS NULL OR length(installed_restore) = 16)
            """,
            """
            UPDATE ledger_identity SET installed_restore = (
                SELECT restore_id FROM ledger_restores ORDER BY rowid DESC LIMIT 1)
            """,
        ])

    /// Core's evidence journal (R2 plan §6): the ledger's record of the journal it keeps on another volume. It names
    /// the journal, the last entry this ledger published there with its digest, the cut that entry carried and the
    /// writer incarnation that appended it, an entry the ledger began to publish and has not recorded since, which the
    /// next append or start resolves, and the journal this one replaced when the owner started it in its place.
    /// Tombstones are read by position, for the journal's deletion guards.
    static let version13 = Migration(
        version: 13, summary: "R2 Core evidence journal",
        statements: [
            """
            CREATE TABLE ledger_journal (
                singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
                journal BLOB NOT NULL CHECK (length(journal) = 16),
                sequence INTEGER NOT NULL CHECK (sequence >= 0),
                digest BLOB CHECK (digest IS NULL OR length(digest) = 32),
                cut BLOB,
                incarnation BLOB CHECK (incarnation IS NULL OR length(incarnation) = 16),
                pending_sequence INTEGER CHECK (pending_sequence IS NULL OR pending_sequence = sequence + 1),
                pending_digest BLOB CHECK (pending_digest IS NULL OR length(pending_digest) = 32),
                replaced_journal BLOB CHECK (replaced_journal IS NULL OR length(replaced_journal) = 16),
                replaced_sequence INTEGER CHECK (replaced_sequence IS NULL OR replaced_sequence >= 0),
                replaced_digest BLOB CHECK (replaced_digest IS NULL OR length(replaced_digest) = 32),
                recorded_ms INTEGER NOT NULL,
                CHECK ((sequence = 0) = (digest IS NULL)),
                CHECK ((sequence = 0) = (cut IS NULL)),
                CHECK ((sequence = 0) = (incarnation IS NULL)),
                CHECK ((pending_sequence IS NULL) = (pending_digest IS NULL)),
                CHECK ((replaced_journal IS NULL) = (replaced_sequence IS NULL)),
                CHECK (replaced_journal IS NOT NULL OR replaced_digest IS NULL),
                CHECK (replaced_journal IS NULL OR (replaced_sequence = 0) = (replaced_digest IS NULL))
            ) STRICT
            """,
            "CREATE INDEX ledger_entities_tombstones ON ledger_entities (position) WHERE tombstone_operation IS NOT NULL",
        ])

    /// What Core's evidence journal witnessed of a restore's backup (R2 plan §6): per restore, whether the restore read
    /// the journal its backup names, restored without it at the owner's choice, or had none to read; the journal and
    /// the backup's prefix in it; the journal's last entry when the review last read it, with its digest, cut, time and
    /// writer; and every event of the entries after the prefix, which the review checks the restored history against
    /// and the settlement of the restore's deliveries reads. The journal record notes when the ledger adopted entries
    /// it did not publish, as the last release of a restore does.
    static let version14 = Migration(
        version: 14, summary: "R2 Core restore witness",
        statements: [
            """
            CREATE TABLE ledger_restore_witnesses (
                restore_id BLOB PRIMARY KEY CHECK (length(restore_id) = 16),
                mode TEXT NOT NULL CHECK (mode IN ('journal', 'unwitnessed', 'none')),
                journal BLOB CHECK (journal IS NULL OR length(journal) = 16),
                prefix_sequence INTEGER CHECK (prefix_sequence IS NULL OR prefix_sequence >= 0),
                prefix_digest BLOB CHECK (prefix_digest IS NULL OR length(prefix_digest) = 32),
                head_sequence INTEGER,
                head_digest BLOB CHECK (head_digest IS NULL OR length(head_digest) = 32),
                head_cut BLOB,
                head_recorded_ms INTEGER,
                head_incarnation BLOB CHECK (head_incarnation IS NULL OR length(head_incarnation) = 16),
                read_ms INTEGER,
                recorded_ms INTEGER NOT NULL,
                CHECK ((mode = 'none') = (journal IS NULL)),
                CHECK ((journal IS NULL) = (prefix_sequence IS NULL)),
                CHECK ((prefix_sequence IS NULL OR prefix_sequence = 0) = (prefix_digest IS NULL)),
                CHECK ((mode = 'journal') = (head_sequence IS NOT NULL)),
                CHECK (head_sequence IS NULL OR head_sequence >= prefix_sequence),
                CHECK ((head_sequence IS NULL) = (read_ms IS NULL)),
                CHECK ((head_sequence IS NULL OR head_sequence = 0) = (head_digest IS NULL)),
                CHECK ((head_digest IS NULL) = (head_cut IS NULL)),
                CHECK ((head_digest IS NULL) = (head_recorded_ms IS NULL)),
                CHECK ((head_digest IS NULL) = (head_incarnation IS NULL))
            ) STRICT
            """,
            """
            CREATE TABLE ledger_witnessed_events (
                restore_id BLOB NOT NULL CHECK (length(restore_id) = 16),
                sequence INTEGER NOT NULL CHECK (sequence >= 1),
                item INTEGER NOT NULL CHECK (item >= 0),
                kind TEXT NOT NULL,
                event BLOB NOT NULL,
                PRIMARY KEY (restore_id, sequence, item)
            ) STRICT
            """,
            "ALTER TABLE ledger_journal ADD COLUMN adopted_ms INTEGER",
        ])

    /// Devices' recovery after a restore (R2 plan §6, §10 F-03): one-use recovery challenges bound to an
    /// installation, a purpose, the restore that installed the database and its reserved epoch; each device's evidence
    /// report, kept as the exact signed bytes with the facts Core verified in it, the revocations an authentic roster
    /// in it shows, and the containment a report after the release forced; the owner's reauthorization of an
    /// installation for a restore; and the credentials devices replaced after a release, with every replaced verifier
    /// kept as retired.
    static let version15 = Migration(
        version: 15, summary: "R2 device recovery",
        statements: [
            """
            CREATE TABLE ledger_recovery_challenges (
                nonce BLOB PRIMARY KEY CHECK (length(nonce) = 32),
                installation BLOB NOT NULL CHECK (length(installation) = 16),
                purpose TEXT NOT NULL CHECK (purpose IN ('evidence', 'credential')),
                restore_id BLOB NOT NULL CHECK (length(restore_id) = 16),
                epoch BLOB NOT NULL CHECK (length(epoch) = 16),
                issued_ms INTEGER NOT NULL,
                expires_ms INTEGER NOT NULL CHECK (expires_ms > issued_ms),
                used_digest BLOB CHECK (used_digest IS NULL OR length(used_digest) = 32)
            ) STRICT
            """,
            "CREATE INDEX ledger_recovery_challenges_installation ON ledger_recovery_challenges (installation, purpose)",
            """
            CREATE TABLE ledger_device_evidence (
                digest BLOB PRIMARY KEY CHECK (length(digest) = 32),
                restore_id BLOB NOT NULL CHECK (length(restore_id) = 16),
                installation BLOB NOT NULL CHECK (length(installation) = 16),
                evidence BLOB NOT NULL,
                received_ms INTEGER NOT NULL,
                after_release INTEGER NOT NULL CHECK (after_release IN (0, 1))
            ) STRICT
            """,
            "CREATE INDEX ledger_device_evidence_run ON ledger_device_evidence (restore_id, installation)",
            """
            CREATE TABLE ledger_device_facts (
                evidence BLOB NOT NULL CHECK (length(evidence) = 32),
                item INTEGER NOT NULL CHECK (item >= 0),
                kind TEXT NOT NULL CHECK (kind IN ('roster', 'receipt', 'pending')),
                verified INTEGER NOT NULL CHECK (verified IN (0, 1)),
                version INTEGER CHECK (version IS NULL OR version >= 1),
                digest BLOB CHECK (digest IS NULL OR length(digest) = 32),
                operation_id BLOB CHECK (operation_id IS NULL OR length(operation_id) = 16),
                statement BLOB,
                PRIMARY KEY (evidence, item),
                CHECK ((kind = 'roster') = (version IS NOT NULL)),
                CHECK ((kind = 'roster') = (digest IS NOT NULL)),
                CHECK ((kind = 'roster') = (operation_id IS NULL)),
                CHECK ((kind = 'receipt') = (statement IS NOT NULL)),
                CHECK (kind != 'pending' OR verified = 0)
            ) STRICT
            """,
            """
            CREATE TABLE ledger_evidence_revocations (
                installation BLOB NOT NULL CHECK (length(installation) = 16),
                evidence BLOB NOT NULL CHECK (length(evidence) = 32),
                position INTEGER NOT NULL CHECK (position >= 0),
                roster_version INTEGER NOT NULL CHECK (roster_version >= 1),
                recorded_ms INTEGER NOT NULL,
                PRIMARY KEY (installation, evidence)
            ) STRICT
            """,
            """
            CREATE TABLE ledger_containments (
                evidence BLOB PRIMARY KEY CHECK (length(evidence) = 32),
                restore_id BLOB NOT NULL CHECK (length(restore_id) = 16),
                installation BLOB NOT NULL CHECK (length(installation) = 16),
                contained_ms INTEGER NOT NULL
            ) STRICT
            """,
            """
            CREATE TABLE ledger_reauthorizations (
                installation BLOB NOT NULL CHECK (length(installation) = 16),
                restore_id BLOB NOT NULL CHECK (length(restore_id) = 16),
                reauthorized_ms INTEGER NOT NULL,
                PRIMARY KEY (installation, restore_id)
            ) STRICT
            """,
            """
            CREATE TABLE ledger_credential_replacements (
                installation BLOB NOT NULL CHECK (length(installation) = 16),
                restore_id BLOB NOT NULL CHECK (length(restore_id) = 16),
                verifier BLOB NOT NULL CHECK (length(verifier) = 32),
                replaced_ms INTEGER NOT NULL,
                PRIMARY KEY (installation, restore_id)
            ) STRICT
            """,
            """
            CREATE TABLE ledger_retired_credentials (
                verifier BLOB PRIMARY KEY CHECK (length(verifier) = 32),
                installation BLOB NOT NULL CHECK (length(installation) = 16),
                retired_ms INTEGER NOT NULL,
                replaced_ms INTEGER NOT NULL
            ) STRICT
            """,
        ])

    /// Core's re-anchoring after the loss of its signing key (R2 plan §6 "Lost signer"): one row per re-anchor run,
    /// which `ledger_restores` records as it records a restore, with the ledger's own head as the run's cut, the lost
    /// key as the cut's signer, the new key as its anchor and the digest of the run's record in place of a backup
    /// manifest's. The row names the lost key and the new key, and, from the release that confirms the run's epoch,
    /// the position where the new key starts and the exact bytes of the proof that devices verify.
    static let version16 = Migration(
        version: 16, summary: "R2 Core re-anchoring",
        statements: [
            """
            CREATE TABLE ledger_reanchors (
                restore_id BLOB PRIMARY KEY CHECK (length(restore_id) = 16),
                lost_key_id TEXT NOT NULL,
                new_key BLOB NOT NULL,
                new_key_id TEXT NOT NULL UNIQUE,
                held_ms INTEGER NOT NULL,
                effective_position INTEGER CHECK (effective_position IS NULL OR effective_position >= 1),
                proof BLOB,
                confirmed_ms INTEGER,
                CHECK (lost_key_id <> new_key_id),
                CHECK ((effective_position IS NULL) = (proof IS NULL)),
                CHECK ((proof IS NULL) = (confirmed_ms IS NULL))
            ) STRICT
            """
        ])

    /// Core's converter of frozen v1 requests (R2 plan §5.2): one row per request, its parent, keyed by the digest of
    /// its dataset, caller scope and request ID. The row keeps the request's frozen fingerprint and route, how many
    /// of its children are decided and the last of them, which the next one names, and once answered the v1 status
    /// and body. The children themselves are rows of `ledger_operations` under the dataset's derived legacy origin.
    /// The items a stored answer shows are listed, so that a committed deletion clears the answers that show the
    /// item; the status stays, so a retry is still answered without converting the request again.
    static let version17 = Migration(
        version: 17, summary: "R2 legacy v1 conversion",
        statements: [
            """
            CREATE TABLE ledger_legacy_parents (
                parent BLOB PRIMARY KEY CHECK (length(parent) = 32),
                scope TEXT NOT NULL,
                request_id TEXT NOT NULL,
                fingerprint TEXT NOT NULL,
                route TEXT NOT NULL,
                state TEXT NOT NULL CHECK (state IN ('converting', 'converted', 'answered')),
                children INTEGER NOT NULL CHECK (children >= 0),
                last_operation BLOB CHECK (last_operation IS NULL OR length(last_operation) = 16),
                last_digest BLOB CHECK (last_digest IS NULL OR length(last_digest) = 32),
                status INTEGER CHECK (status IS NULL OR status BETWEEN 100 AND 599),
                response BLOB,
                created_ms INTEGER NOT NULL,
                updated_ms INTEGER NOT NULL,
                UNIQUE (scope, request_id),
                CHECK ((children = 0) = (last_operation IS NULL)),
                CHECK ((last_operation IS NULL) = (last_digest IS NULL)),
                CHECK ((state = 'answered') = (status IS NOT NULL)),
                CHECK (response IS NULL OR status IS NOT NULL)
            ) STRICT
            """,
            """
            CREATE TABLE ledger_legacy_replies (
                parent BLOB NOT NULL REFERENCES ledger_legacy_parents (parent),
                entity_type TEXT NOT NULL,
                entity_id TEXT NOT NULL,
                PRIMARY KEY (parent, entity_type, entity_id)
            ) STRICT
            """,
            "CREATE INDEX ledger_legacy_replies_entity ON ledger_legacy_replies (entity_type, entity_id)",
        ])
}
