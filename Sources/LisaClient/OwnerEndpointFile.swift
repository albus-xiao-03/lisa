// How the CLI in client mode reaches a host already running on this machine (ARCH-03): `lisa serve` writes the owner
// listener's port and this run's owner credential to an owner-only (0600) file inside the data directory, and client
// mode reads it. The credential is a secret and is never described, reflected or logged. For Lisa Core's
// administration (R2 plan §5.1) the file also names the listener's generation, the dataset and the data directory's
// identity on its volume, so a command can verify which host and dataset it reached before it trusts an answer.

import Foundation

/// The owner listener of one running host.
public struct OwnerEndpoint: Codable, Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible,
    CustomReflectable
{
    /// The owner listener's port on 127.0.0.1.
    public var port: Int
    /// The owner credential issued for this run. It is a secret.
    public var credential: String
    /// The serving process.
    public var processID: Int32
    public var issuedAt: Date
    /// A random value naming this start of the network server. Core's administration answers carry it.
    public var generation: String?
    /// The Core dataset the host serves, in Core mode.
    public var dataset: String?
    /// The data directory's identity on its volume, as the serving host saw it.
    public var dataDirectory: DirectoryIdentity?

    public init(
        port: Int, credential: String, processID: Int32, issuedAt: Date, generation: String? = nil,
        dataset: String? = nil, dataDirectory: DirectoryIdentity? = nil
    ) {
        self.port = port
        self.credential = credential
        self.processID = processID
        self.issuedAt = issuedAt
        self.generation = generation
        self.dataset = dataset
        self.dataDirectory = dataDirectory
    }

    public var description: String {
        "OwnerEndpoint(port: \(port), process: \(processID), generation: \(generation ?? "none"), "
            + "dataset: \(dataset ?? "none"), credential: <redacted>)"
    }

    public var debugDescription: String { description }

    /// Reflection, as used by `dump` and debuggers, shows the credential redacted.
    public var customMirror: Mirror {
        Mirror(
            self,
            children: [
                "port": port, "processID": processID, "issuedAt": issuedAt, "generation": generation as Any,
                "dataset": dataset as Any, "dataDirectory": dataDirectory as Any, "credential": "<redacted>",
            ],
            displayStyle: .struct)
    }
}

/// A directory's identity on its volume: the volume's device number and the directory's inode. Two paths name the
/// same directory exactly when both numbers match, whatever links or mounts lead to them.
public struct DirectoryIdentity: Codable, Hashable, Sendable {
    public var device: UInt64
    public var inode: UInt64

    public init(device: UInt64, inode: UInt64) {
        self.device = device
        self.inode = inode
    }

    /// The identity of the directory at `url`, following symbolic links: a data directory reached through a link is
    /// the directory it leads to.
    public static func of(_ url: URL) throws -> DirectoryIdentity {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.resolvingSymlinksInPath().path)
        guard attributes[.type] as? FileAttributeType == .typeDirectory,
            let device = (attributes[.systemNumber] as? NSNumber)?.uint64Value,
            let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        else { throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: url.path]) }
        return DirectoryIdentity(device: device, inode: inode)
    }
}

/// The owner endpoint file `<data directory>/run/owner-endpoint.json`.
public struct OwnerEndpointFile: Sendable {
    private static let format = "lisa-owner-endpoint"
    private static let currentVersion = 1
    private static let maxFileBytes = 4_096

    public let fileURL: URL

    public init(dataDirectory: URL) {
        fileURL = dataDirectory.appendingPathComponent("run", isDirectory: true)
            .appendingPathComponent("owner-endpoint.json")
    }

    /// Replaces the file atomically; its directory is created with mode 0700 when missing. Only the host that holds
    /// the data directory's lock writes the file, so the staging directories that an interrupted write left are
    /// removed here first.
    public func write(_ endpoint: OwnerEndpoint) throws {
        OwnerOnlyFile.removeLeftoverStaging(in: fileURL.deletingLastPathComponent(), for: fileURL.lastPathComponent)
        let document = Document(format: Self.format, version: Self.currentVersion, endpoint: endpoint)
        try file.write(try StorageCoding.encoder().encode(document))
    }

    /// The endpoint, or `nil` when no host has written one. A file that other users can access is refused, because
    /// its credential may have been exposed. Reading changes nothing: other processes read the file while the host
    /// may be writing it, and a staging directory may be that write in progress.
    public func read() throws -> OwnerEndpoint? {
        guard let data = try file.read(exposure: .refuse) else { return nil }
        return try StorageCoding.decodeDocument(
            Document.self, from: data, format: Self.format, version: Self.currentVersion, path: fileURL.path
        ).endpoint
    }

    /// Removes the file when the host stops serving.
    public func remove() throws {
        try file.remove()
    }

    private var file: OwnerOnlyFile {
        OwnerOnlyFile(url: fileURL, maxBytes: Self.maxFileBytes)
    }

    private struct Document: Codable {
        var format: String
        var version: Int
        var endpoint: OwnerEndpoint
    }
}
