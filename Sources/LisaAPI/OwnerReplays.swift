// The owner's v1 answers recorded for replay, after Core's deletions (R2 plan §3.4, R2-DEC-40, R2-DEC-45). In Core mode
// R1's router still records the owner's answers to v1 changes, and an answer that shows an item keeps the item's
// content for the retention days. Once Core holds the item as deleted such an answer is not replayed: a retry is
// answered as the converter answers a change to a deleted item, `404` "the item was deleted", still marked as a replay,
// never with an empty success. After each deletion Core's host rewrites the recorded answers to that one, keeping each
// record's key, fingerprint and expiry, so a retry is still answered without being applied again. R1's identifiers are
// lower-case UUIDs, so an answer shows an item when its body names the item's identifier.

import Foundation
import LisaAPIContract
import LisaCoreLedger
import LisaPorts

/// The owner's recorded v1 answers against Core's deletions.
public enum OwnerReplays {
    /// The status of the answer that replaces one showing a deleted item.
    public static let deletedStatus = 404
    /// The body of that answer.
    public static let deletedBody = LegacyAnswer.deleted("item").body

    /// Whether a recorded answer shows an item Core holds as deleted: a success whose body names one. An error's body
    /// comes from a template and shows no item.
    public static func showsDeletedItem(status: Int, body: Data, ledger: CoreLedger) throws -> Bool {
        guard (200..<300).contains(status) else { return false }
        let identifiers = identifiers(in: body)
        guard !identifiers.isEmpty else { return false }
        return try !ledger.deletedItems(among: identifiers).isEmpty
    }

    /// Rewrites every recorded answer that shows an item Core holds as deleted to the deleted answer, `batch` records
    /// per transaction in identifier order. A record keeps its key, fingerprint and expiry; one that changed since it
    /// was read is left to the next pass. Returns how many it rewrote.
    public static func rewrite(
        in records: any RecordStore, ledger: CoreLedger, now: Date, batch: Int = 256
    ) throws -> Int {
        let size = max(batch, 1)
        var after: String?
        var rewritten = 0
        while true {
            var query = RecordQuery.all.sorted(by: "id").limited(to: size)
            if let after { query = query.filter("id", .greaterThan, .text(after)) }
            let page = try records.read { try $0.find(IdempotencyRecord.self, query) }
            guard let last = page.last else { return rewritten }
            after = last.id.rawValue
            let showing = try page.filter {
                try showsDeletedItem(status: $0.statusCode, body: $0.responseBody, ledger: ledger)
            }
            if !showing.isEmpty {
                rewritten += try records.write { writing in
                    var count = 0
                    for record in showing {
                        guard var current = try writing.get(IdempotencyRecord.self, id: record.id),
                            current.revision == record.revision
                        else { continue }
                        current.statusCode = deletedStatus
                        current.responseBody = deletedBody
                        current.updatedAt = now
                        try writing.update(current)
                        count += 1
                    }
                    return count
                }
            }
            if page.count < size { return rewritten }
        }
    }

    /// The identifiers a body names: every run of 36 bytes shaped like a lower-case UUID that no other letter, digit
    /// or hyphen adjoins.
    static func identifiers(in body: Data) -> Set<String> {
        let bytes = [UInt8](body)
        var found = Set<String>()
        var start = 0
        while start + 36 <= bytes.count {
            let bounded =
                (start == 0 || !adjoins(bytes[start - 1]))
                && (start + 36 == bytes.count || !adjoins(bytes[start + 36]))
            if bounded, isIdentifier(bytes[start..<start + 36]) {
                found.insert(String(decoding: bytes[start..<start + 36], as: UTF8.self))
                start += 36
            } else {
                start += 1
            }
        }
        return found
    }

    /// Whether 36 bytes spell a lower-case UUID: hexadecimal digits in groups of 8, 4, 4, 4 and 12 between hyphens.
    static func isIdentifier(_ bytes: ArraySlice<UInt8>) -> Bool {
        for (offset, byte) in bytes.enumerated() {
            if [8, 13, 18, 23].contains(offset) {
                guard byte == UInt8(ascii: "-") else { return false }
            } else {
                guard isLowerHex(byte) else { return false }
            }
        }
        return true
    }

    static func isLowerHex(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains(byte)
    }

    /// Whether a byte next to a run would make the run part of a longer word.
    static func adjoins(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
            || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte) || byte == UInt8(ascii: "-")
    }
}
