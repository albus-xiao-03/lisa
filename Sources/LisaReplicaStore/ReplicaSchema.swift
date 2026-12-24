// The replica database: one SQLite file per installation, never replicated as a file (R2 plan §3.3, DATA-01).
// Canonical state, its effective view and its search index are kept per generation so a snapshot installs invisibly
// and switches in one transaction. Holds, dispositions, tombstones, decisions and held operations live outside the
// replaceable generations.

import Foundation
import LisaSQLite

enum ReplicaSchema {
    static let version = 1

    /// Connection settings applied on every open. WAL with full synchronization: a commit that returned is durable,
    /// so "Saved on this device" is only shown after it.
    static let pragmas = [
        "PRAGMA journal_mode = WAL",
        "PRAGMA synchronous = FULL",
        "PRAGMA foreign_keys = ON",
        "PRAGMA secure_delete = ON",
    ]

    static let statements = [
        // Identity of this replica and its installed position.
        "CREATE TABLE meta (key TEXT PRIMARY KEY, value ANY NOT NULL) STRICT",
        // Local writer incarnations: one per launch, each linked to its predecessor.
        """
        CREATE TABLE writers (
            incarnation BLOB PRIMARY KEY,
            predecessor BLOB,
            predecessor_last_sequence INTEGER,
            started_ms INTEGER NOT NULL,
            last_sequence INTEGER NOT NULL DEFAULT 0,
            link BLOB
        ) STRICT
        """,
        // Every operation this replica holds, local or received, with its exact signed bytes.
        """
        CREATE TABLE operations (
            operation_id BLOB PRIMARY KEY,
            digest BLOB NOT NULL,
            origin BLOB NOT NULL,
            incarnation BLOB NOT NULL,
            sequence INTEGER NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            verb TEXT NOT NULL,
            target_type TEXT,
            target_id TEXT,
            signed BLOB NOT NULL,
            source TEXT NOT NULL,
            progress TEXT NOT NULL,
            ready INTEGER NOT NULL,
            revoked INTEGER NOT NULL DEFAULT 0,
            review TEXT,
            received_ms INTEGER NOT NULL,
            local_order INTEGER NOT NULL,
            UNIQUE (origin, incarnation, sequence)
        ) STRICT
        """,
        "CREATE INDEX operations_target ON operations (target_type, target_id)",
        "CREATE INDEX operations_progress ON operations (source, progress)",
        "CREATE INDEX operations_waiting ON operations (operation_id) WHERE ready = 0",
        // The causal index: every operation an operation depends on or names, with the digest it names, so
        // descendants of a rejected, revoked or reviewed operation can be found and rebuilt.
        """
        CREATE TABLE causal_edges (
            operation_id BLOB NOT NULL,
            dependency BLOB NOT NULL,
            digest BLOB,
            PRIMARY KEY (operation_id, dependency)
        ) STRICT
        """,
        "CREATE INDEX causal_edges_dependency ON causal_edges (dependency)",
        // Verified writer links of other installations: a link names its predecessor's last sequence, so a missing
        // tail of the predecessor shows as a hole.
        """
        CREATE TABLE writer_links (
            origin BLOB NOT NULL,
            incarnation BLOB NOT NULL,
            predecessor BLOB,
            predecessor_last_sequence INTEGER,
            link BLOB NOT NULL,
            PRIMARY KEY (origin, incarnation)
        ) STRICT
        """,
        // Received writer ranges; a high sequence alone proves nothing about earlier ones.
        """
        CREATE TABLE received_ranges (
            origin BLOB NOT NULL,
            incarnation BLOB NOT NULL,
            first INTEGER NOT NULL,
            last INTEGER NOT NULL,
            PRIMARY KEY (origin, incarnation, first)
        ) STRICT
        """,
        // Gap requests with bounded retries.
        """
        CREATE TABLE gap_requests (
            origin BLOB NOT NULL,
            incarnation BLOB NOT NULL,
            first INTEGER NOT NULL,
            last INTEGER NOT NULL,
            attempts INTEGER NOT NULL,
            next_attempt_ms INTEGER NOT NULL,
            PRIMARY KEY (origin, incarnation, first)
        ) STRICT
        """,
        // Operations held until what they depend on is present.
        """
        CREATE TABLE dependency_waits (
            operation_id BLOB NOT NULL,
            missing BLOB NOT NULL,
            PRIMARY KEY (operation_id, missing)
        ) STRICT
        """,
        "CREATE INDEX dependency_waits_missing ON dependency_waits (missing)",
        // Arrivals whose waiting dependents are still to be released, in bounded passes.
        "CREATE TABLE release_queue (operation_id BLOB PRIMARY KEY, queued_order INTEGER NOT NULL) STRICT",
        // Blocked operations whose descendants are still to be blocked, in bounded passes.
        """
        CREATE TABLE blocked_queue (
            operation_id BLOB PRIMARY KEY,
            reason TEXT NOT NULL,
            queued_order INTEGER NOT NULL
        ) STRICT
        """,
        // Core decisions from verified receipts and change records. A decision is never overwritten.
        """
        CREATE TABLE decisions (
            operation_id BLOB PRIMARY KEY,
            digest BLOB NOT NULL,
            origin BLOB NOT NULL,
            incarnation BLOB NOT NULL,
            sequence INTEGER NOT NULL,
            epoch BLOB NOT NULL,
            position INTEGER NOT NULL,
            outcome TEXT NOT NULL,
            conflicts BLOB,
            receipt BLOB,
            UNIQUE (origin, incarnation, sequence)
        ) STRICT
        """,
        // Core's nonfinal "waiting for dependencies" reports.
        """
        CREATE TABLE core_waits (
            operation_id BLOB PRIMARY KEY,
            missing BLOB NOT NULL,
            observed_ms INTEGER NOT NULL
        ) STRICT
        """,
        // Redacted security events: identities and digests only, never content.
        """
        CREATE TABLE identity_events (
            sequence INTEGER PRIMARY KEY AUTOINCREMENT,
            kind TEXT NOT NULL,
            operation_id BLOB,
            origin BLOB,
            incarnation BLOB,
            dot_sequence INTEGER,
            recorded_digest BLOB,
            observed_digest BLOB,
            observed_ms INTEGER
        ) STRICT
        """,
        // Canonical bases installed from Core, per generation.
        """
        CREATE TABLE canonical_entities (
            generation INTEGER NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            position INTEGER NOT NULL,
            revision INTEGER NOT NULL,
            state BLOB NOT NULL,
            PRIMARY KEY (generation, entity_type, entity_id)
        ) STRICT
        """,
        // Snapshot pages being staged, the entities still to project for the staged generation, and the header of
        // each page so a repeated page is told from a different one.
        """
        CREATE TABLE staging (
            generation INTEGER PRIMARY KEY,
            epoch BLOB NOT NULL,
            scope TEXT NOT NULL,
            cut INTEGER NOT NULL,
            next_after INTEGER NOT NULL,
            pages INTEGER NOT NULL,
            overlay_mark INTEGER NOT NULL,
            projected INTEGER NOT NULL DEFAULT 0,
            started_ms INTEGER NOT NULL
        ) STRICT
        """,
        """
        CREATE TABLE staging_pages (
            generation INTEGER NOT NULL,
            after INTEGER NOT NULL,
            through INTEGER NOT NULL,
            header_digest BLOB NOT NULL,
            PRIMARY KEY (generation, after)
        ) STRICT
        """,
        """
        CREATE TABLE staging_work (
            generation INTEGER NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            done INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (generation, entity_type, entity_id)
        ) STRICT
        """,
        // Committed deletions: lifetime, never removed by a snapshot or a later rejection of another delete.
        """
        CREATE TABLE tombstones (
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            deletion BLOB NOT NULL,
            deletion_digest BLOB NOT NULL,
            position INTEGER NOT NULL,
            epoch BLOB NOT NULL,
            PRIMARY KEY (entity_type, entity_id)
        ) STRICT
        """,
        // Suppression holds for verified deletes, outside replaceable generations.
        """
        CREATE TABLE holds (
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            deletion BLOB NOT NULL,
            deletion_digest BLOB NOT NULL,
            state TEXT NOT NULL,
            created_ms INTEGER NOT NULL,
            PRIMARY KEY (entity_type, entity_id, deletion)
        ) STRICT
        """,
        // Verified dispositions of held deletes: a rejection or a final non-application proof, released only once
        // installed coverage reaches the position they need.
        """
        CREATE TABLE dispositions (
            deletion BLOB PRIMARY KEY,
            kind TEXT NOT NULL,
            epoch BLOB NOT NULL,
            required_position INTEGER NOT NULL,
            evidence BLOB NOT NULL,
            installed INTEGER NOT NULL DEFAULT 0
        ) STRICT
        """,
        // The effective view: canonical base plus residual provisional work, per generation.
        """
        CREATE TABLE projections (
            generation INTEGER NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            state BLOB NOT NULL,
            visible INTEGER NOT NULL,
            held INTEGER NOT NULL,
            tombstoned INTEGER NOT NULL,
            pending INTEGER NOT NULL,
            base_position INTEGER,
            base_revision INTEGER,
            PRIMARY KEY (generation, entity_type, entity_id)
        ) STRICT
        """,
        """
        CREATE TABLE conflicts (
            generation INTEGER NOT NULL,
            reference TEXT NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            field TEXT NOT NULL,
            PRIMARY KEY (generation, reference)
        ) STRICT
        """,
        "CREATE INDEX conflicts_entity ON conflicts (generation, entity_type, entity_id)",
        // The field each conflict reference names, kept for the replica's lifetime so a resolution can be routed
        // even when its candidates are known only through an installed base.
        """
        CREATE TABLE conflict_routes (
            reference TEXT PRIMARY KEY,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            field TEXT NOT NULL
        ) STRICT
        """,
        // Full-text search over visible items only, with the row of each entity per generation.
        """
        CREATE VIRTUAL TABLE search_index USING fts5(
            body, generation UNINDEXED, entity_type UNINDEXED, entity_id UNINDEXED, tokenize = 'unicode61'
        )
        """,
        """
        CREATE TABLE search_rows (
            generation INTEGER NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            row INTEGER NOT NULL,
            PRIMARY KEY (generation, entity_type, entity_id)
        ) STRICT
        """,
        // Entities changed by provisional work while a snapshot stages; the publication catches them up.
        """
        CREATE TABLE overlay_log (
            sequence INTEGER PRIMARY KEY AUTOINCREMENT,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL
        ) STRICT
        """,
        // Durable recomputation intents for plans, briefs and schedules.
        """
        CREATE TABLE follow_up (
            sequence INTEGER PRIMARY KEY AUTOINCREMENT,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            kinds INTEGER NOT NULL
        ) STRICT
        """,
        // Command identities, so UI re-entry never saves twice.
        """
        CREATE TABLE commands (
            command_id TEXT PRIMARY KEY,
            operation_id BLOB NOT NULL
        ) STRICT
        """,
        // Unsigned device drafts: never applied, never sent.
        """
        CREATE TABLE drafts (
            draft_id TEXT PRIMARY KEY,
            kind TEXT NOT NULL,
            content BLOB NOT NULL,
            created_ms INTEGER NOT NULL
        ) STRICT
        """,
        // Generations whose rows are retired in bounded steps.
        "CREATE TABLE retired_generations (generation INTEGER PRIMARY KEY) STRICT",
        // Verified epoch lineage: each staged epoch with the ancestors its verified recovery head names. A baseline
        // of the epoch accounts for its ancestors' decisions, so they are never re-applied there as provisional
        // work. Decisions of an earlier epoch outside the lineage stay overlay evidence.
        """
        CREATE TABLE epoch_lineage (
            epoch BLOB NOT NULL,
            prior BLOB NOT NULL,
            PRIMARY KEY (epoch, prior)
        ) STRICT
        """,
        // The installed position when each local operation was saved (R2-DEC-09): Core can only have decided the
        // operation after it, so an earlier receipt, which a retired Core key could sign, is refused.
        """
        CREATE TABLE statement_floors (
            operation_id BLOB PRIMARY KEY,
            epoch BLOB NOT NULL,
            position INTEGER NOT NULL
        ) STRICT
        """,
    ]

    /// Creates the schema in a new database, or checks an existing one.
    static func prepare(_ session: SQLiteSession) throws -> Bool {
        for pragma in pragmas { _ = try session.query(pragma) }
        let version = try session.userVersion()
        if version == Self.version { return false }
        guard version == 0 else { throw ReplicaError.unsupportedSchema(version) }
        try session.execute("BEGIN IMMEDIATE")
        do {
            for statement in statements { try session.execute(statement) }
            try session.setUserVersion(Self.version)
            try session.execute("COMMIT")
        } catch {
            try? session.execute("ROLLBACK")
            throw error
        }
        return true
    }

}
