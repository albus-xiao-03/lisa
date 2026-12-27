// M3 backup case (R2 plan §6, §9 M3, §10 D08 portable portion; R2-DEC-26): the owner's offline Core backup, signed
// with Core's signing key, and its verification from an anchor the owner holds apart from it. Core is the real host
// in Core mode, in process (CoreBench.swift); the backup and its verification are the functions `lisa core backup`
// and `lisa core backup verify` call. Fixture evidence on a synthetic dataset: the restore of such a backup is
// M3-RESTORE's, and the rehearsal on a real host D08's.

import Foundation
import LisaAPIContract
import LisaCrypto
import LisaHost
import LisaRuntime
import LisaSQLite
import LisaSyncProtocol
import LisaVerifyKit

/// Opens the host of `core`, runs `body` and closes the host however `body` ends.
func withHost<Value>(
    _ core: CoreBench, _ settings: HostSettings? = nil, _ body: (LisaHost) async throws -> Value
) async throws -> Value {
    let host = try core.open(settings)
    do {
        let value = try await body(host)
        host.close()
        return value
    } catch {
        host.close()
        throw error
    }
}

/// The SHA-256 of each file directly in `directory` whose name begins with `prefix`, by name.
func digests(in directory: URL, prefix: String) throws -> [String: Data] {
    var found = [String: Data]()
    for name in try FileManager.default.contentsOfDirectory(atPath: directory.path) where name.hasPrefix(prefix) {
        found[name] = Digests.sha256(try Data(contentsOf: directory.appendingPathComponent(name)))
    }
    return found
}

/// A copy of the backup in `source` in a new directory `name` beside it, with `alter` applied to the file named.
func alteredBackup(
    _ source: URL, into name: String, file: String, _ alter: (inout Data) throws -> Void
) throws -> URL {
    let copy = source.deletingLastPathComponent().appendingPathComponent(name)
    try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: false)
    for item in try FileManager.default.contentsOfDirectory(atPath: source.path) {
        var data = try Data(contentsOf: source.appendingPathComponent(item))
        if item == file { try alter(&data) }
        try data.write(to: copy.appendingPathComponent(item))
    }
    return copy
}

struct BackupCase: VerificationCase {
    let descriptor = coreDescriptor(
        "M3-BACKUP", "Signed Core backup and its verification", session: "M3-RECOVERY", scenarios: ["D08"],
        requirements: ["CORE-06"],
        procedure: """
            Opens a synthetic Lisa Core in process and enrolls two members; one makes a change that Core decides, \
            and the owner revokes the other. While the host holds the \
            data directory, asks for a backup; then, with the host closed, asks for one inside the data directory \
            and one outside it. Verifies the backup with Core's configured key, with the key ID the owner names, with \
            another key's ID and with no anchor, while a host runs again on the data directory, and verifies copies \
            whose database or manifest was altered by one byte. Expects the backup refused while a host runs and \
            inside the data directory, with nothing written; a backup that names Core's dataset, epoch, position, \
            roster and decisions as the host reported them, whose database passes SQLite's integrity check, and that \
            holds no member's credential and no form of Core's private key; verification from either anchor naming \
            one active and one revoked member; refusals for another key, a missing anchor and each altered copy; and \
            the data directory's database files unchanged by the backup and by the verifications.
            """)

    func execute(_ context: CaseContext) async -> CaseOutcome {
        var checks = Checks()
        await benchRun(&checks, "backup") { checks in
            let clock = benchClock()
            let core = try CoreBench(in: context.scratch, name: "core", clock: clock)
            let backups = context.scratch.appendingPathComponent("backups")
            try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
            let data = core.settings.dataDirectory

            // Two members, a decided change from one, the other revoked; then a backup asked for while the host
            // holds the data directory.
            let macDirectory = context.scratch.appendingPathComponent("mac")
            try FileManager.default.createDirectory(at: macDirectory, withIntermediateDirectories: true)
            let (members, decided, status, refusedWhileServing) = try await withHost(core) { host in
                let transports = BenchTransports(core: core)
                transports.attach(try core.deviceAPI(host))
                var members = [BenchMember]()
                for (name, deviceClass) in [("Backup Mac", DeviceClass.mac), ("Backup iPhone", .iphone)] {
                    members.append(
                        try await CoreBench.enroll(
                            host, name: name, deviceClass: deviceClass, clock: clock, transports: transports))
                }
                let mac = try BenchReplica(
                    members[0], name: "replica", in: macDirectory, clock: clock, transports: transports)
                _ = try await mac.save(.create, "b1", benchTask("Backed up"))
                let decided = try await mac.reconcile().decided
                let revoked = try await CoreBench.owner(
                    host, .post, "/admin/core/devices/\(members[1].installation.text)/revoke")
                guard revoked.isSuccess else { throw BenchFailure("the revocation answered \(revoked.status)") }
                var refused = false
                do {
                    _ = try LisaHost.backupCore(
                        settings: core.settings, secrets: core.secrets, to: backups, now: clock.now())
                } catch RuntimeError.dataDirectoryInUse {
                    refused = true
                }
                return (members, decided, try await CoreBench.status(host), refused)
            }
            let writtenWhileServing = try FileManager.default.contentsOfDirectory(atPath: backups.path)
            checks.expect(
                refusedWhileServing && writtenWhileServing.isEmpty,
                "D08 a backup is refused while a host holds the data directory, and writes nothing")

            let inside = data.appendingPathComponent("backups")
            var refusedInside = false
            do {
                _ = try LisaHost.backupCore(
                    settings: core.settings, secrets: core.secrets, to: inside, now: clock.now())
            } catch HostError.refused {
                refusedInside = true
            }
            checks.expect(
                refusedInside && !FileManager.default.fileExists(atPath: inside.path),
                "D08 a backup inside the data directory it protects is refused")

            // The backup: one consistent cut, signed with Core's key, named as Core reported its state.
            let before = try digests(in: data, prefix: "lisa.sqlite")
            let summary = try LisaHost.backupCore(
                settings: core.settings, secrets: core.secrets, to: backups, now: clock.now())
            let database = URL(fileURLWithPath: summary.database)
            let manifest = URL(fileURLWithPath: summary.manifest)
            let integrity = try SQLiteDatabase(path: database.path, readOnly: true, create: false).perform {
                try $0.query("PRAGMA integrity_check").first?.first?.text
            }
            checks.expect(
                summary.dataset == status.dataset && summary.epoch == status.epoch
                    && summary.position == status.position && summary.rosterVersion == status.rosterVersion
                    && summary.decisions == Int64(status.decidedOperations)
                    && summary.signerKeyID == core.signingKey.publicKey.fingerprintHex
                    && database.deletingLastPathComponent().path == backups.path
                    && manifest.deletingLastPathComponent().path == backups.path && integrity == "ok",
                "D08 the backup names Core's dataset, epoch, position, roster and decisions, and its database is whole")
            let afterBackup = try digests(in: data, prefix: "lisa.sqlite")
            checks.expect(
                decided == 1 && summary.decisions >= 1, "D08 the backup holds the member's decided change")
            // A read-only connection to a database in write-ahead-log mode leaves the log and its index beside it when
            // they were not there (SQLite's behaviour): the log must then be empty.
            let walKept = afterBackup["lisa.sqlite-wal"] == before["lisa.sqlite-wal"]
            let walEmpty = before["lisa.sqlite-wal"] == nil && afterBackup["lisa.sqlite-wal"] == Digests.sha256(Data())
            checks.expect(
                before["lisa.sqlite"] != nil && before["lisa.sqlite"] == afterBackup["lisa.sqlite"]
                    && (walKept || walEmpty),
                "D08 the backup leaves the data directory's database unchanged and its log without frames")
            let pemLines = core.signingKey.pemRepresentation.split(separator: "\n").filter { !$0.hasPrefix("-----") }
            let keyLeft = try pemLines.flatMap { try files(under: backups, holdingText: String($0)) }
            let credentialsLeft = try members.flatMap { try files(under: backups, holding: $0.membership.credential) }
            checks.expect(
                !pemLines.isEmpty && keyLeft.isEmpty && credentialsLeft.isEmpty,
                "D08 the backup holds no member's credential and no form of Core's private key")

            // Verification from the anchor the owner holds, while a host runs on the data directory again.
            let (configured, named, otherRefused, unanchoredRefused) = try await withHost(core) { _ in
                let configured = try LisaHost.verifyCoreBackup(
                    manifest: manifest, signerKeyID: nil, settings: core.settings, secrets: core.secrets)
                let named = try LisaHost.verifyCoreBackup(
                    manifest: manifest, signerKeyID: summary.signerKeyID, settings: nil, secrets: core.secrets)
                var otherRefused = false
                do {
                    _ = try LisaHost.verifyCoreBackup(
                        manifest: manifest, signerKeyID: core.nextSigningKey.publicKey.fingerprintHex, settings: nil,
                        secrets: core.secrets)
                } catch {
                    otherRefused = true
                }
                var unanchoredRefused = false
                do {
                    _ = try LisaHost.verifyCoreBackup(
                        manifest: manifest, signerKeyID: nil, settings: nil, secrets: core.secrets)
                } catch HostError.refused {
                    unanchoredRefused = true
                }
                return (configured, named, otherRefused, unanchoredRefused)
            }
            checks.expect(
                configured.anchorKeyID == summary.signerKeyID && named.anchorKeyID == summary.signerKeyID
                    && configured.activeMembers == 1 && configured.revokedMembers == 1
                    && named.backup.digest == summary.digest && configured.backup.position == summary.position,
                "D08 the backup verifies from Core's configured key and from the key ID the owner names")
            checks.expect(
                otherRefused && unanchoredRefused,
                "D08 verification refuses another key's ID and a request that names no anchor")

            // One byte altered in the database, or in the manifest's signed body, is refused. Verification reads no
            // data directory, so its files stay as the host left them.
            let settled = try digests(in: data, prefix: "lisa.sqlite")
            let databaseName = database.lastPathComponent
            let alteredDatabase = try alteredBackup(backups, into: "altered-database", file: databaseName) { bytes in
                let middle = bytes.count / 2
                bytes[middle] ^= 0x01
            }
            let manifestName = manifest.lastPathComponent
            let alteredManifest = try alteredBackup(backups, into: "altered-manifest", file: manifestName) { bytes in
                guard let found = bytes.range(of: Data("lisa-verify".utf8)) else {
                    throw BenchFailure("the manifest does not name the application version")
                }
                bytes[found.upperBound - 1] = UInt8(ascii: "z")
            }
            var refusedAltered = [Bool]()
            for (copy, name) in [(alteredDatabase, manifestName), (alteredManifest, manifestName)] {
                do {
                    _ = try LisaHost.verifyCoreBackup(
                        manifest: copy.appendingPathComponent(name), signerKeyID: nil, settings: core.settings,
                        secrets: core.secrets)
                    refusedAltered.append(false)
                } catch {
                    refusedAltered.append(true)
                }
            }
            checks.expect(
                refusedAltered == [true, true],
                "D08 a copy whose database or manifest differs by one byte fails verification")

            let verified = try digests(in: data, prefix: "lisa.sqlite")
            checks.expect(
                settled["lisa.sqlite"] != nil && settled["lisa.sqlite"] == verified["lisa.sqlite"]
                    && settled["lisa.sqlite-wal"] == verified["lisa.sqlite-wal"],
                "D08 verification leaves the data directory's database files unchanged")
        }
        return checks.outcome(expected: "a signed offline backup that verifies only from its anchor", context: context)
    }
}
