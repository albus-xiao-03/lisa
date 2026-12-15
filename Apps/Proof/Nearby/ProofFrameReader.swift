// PROOF ONLY — Validate the header before requesting a single payload byte.
import LisaSyncProtocol

enum ProofFrameReader {
    static func receive(read: (Int) async throws -> [UInt8]) async throws -> ProofFrame {
        let bytes = try await read(NearbyFrameHeader.length)
        let header: NearbyFrameHeader
        do { header = try NearbyFrameHeader.parse(bytes) } catch { throw ProofFrameError.header(error) }
        _ = try ProofFrame.kind(of: header)
        return try ProofFrame.received(header, payload: try await read(header.payloadLength))
    }
}
