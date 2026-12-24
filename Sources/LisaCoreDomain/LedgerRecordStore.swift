// The record store Core's services use in R2 (R2 plan §3.3 step 3): every write transaction is also a ledger
// transaction, and every change to a record that replicates becomes Core's own decided operation in that same
// transaction. A service cannot change canonical state around the ledger, and a refused change rolls back with
// everything else the service wrote.

import Foundation
import LisaCoreLedger
import LisaDomain
import LisaPorts
import LisaStore
import LisaTime

/// A ``RecordStore`` whose writes go through the Core ledger.
public final class LedgerRecordStore: RecordStore {
    let ledger: CoreLedger
    let storage: LisaStorage
    let clock: any WallClock

    /// `storage` must be the database the ledger lives in.
    public init(ledger: CoreLedger, storage: LisaStorage, clock: any WallClock) {
        self.ledger = ledger
        self.storage = storage
        self.clock = clock
    }

    @discardableResult
    public func read<T>(_ body: (any RecordReading) throws -> T) throws -> T {
        try storage.records.read(body)
    }

    @discardableResult
    public func write<T>(_ body: (any RecordWriting) throws -> T) throws -> T {
        do {
            return try ledger.coreWrite(nowMilliseconds: WireValues.milliseconds(clock.now())) { context in
                try body(RoutedRecords(context: context))
            }
        } catch CoreLedgerError.admissionClosed {
            throw StoreError.unavailable("Lisa Core is recovering and accepts no changes yet")
        } catch CoreLedgerError.signerUnavailable {
            throw StoreError.unavailable("Lisa Core cannot sign changes: its signing key is unavailable")
        } catch CoreLedgerError.coreWriteRefused(let code) {
            throw DomainError.invalidValue(field: "change", reason: "cannot be synced (\(code))")
        }
    }
}

/// Record writes inside a ledger transaction: replicating records are routed, everything else passes through.
struct RoutedRecords: RecordWriting {
    let context: CoreWriteContext

    var records: any RecordWriting { context.records }

    func get<E: StoredEntity>(_ type: E.Type, id: E.ID) throws -> E? { try records.get(type, id: id) }

    func find<E: StoredEntity>(_ type: E.Type, _ query: RecordQuery) throws -> [E] { try records.find(type, query) }

    func count<E: StoredEntity>(_ type: E.Type, _ query: RecordQuery) throws -> Int { try records.count(type, query) }

    @discardableResult
    func insert<E: StoredEntity>(_ entity: E) throws -> E {
        let saved = try records.insert(entity)
        if CoreRecordRouter.routes(E.self) { try CoreRecordRouter.route(old: nil as E?, new: saved, in: context) }
        return saved
    }

    @discardableResult
    func update<E: StoredEntity>(_ entity: E) throws -> E {
        guard CoreRecordRouter.routes(E.self) else { return try records.update(entity) }
        let old = try records.get(E.self, id: entity.id)
        let saved = try records.update(entity)
        try CoreRecordRouter.route(old: old, new: saved, in: context)
        return saved
    }

    func delete<E: StoredEntity>(_ type: E.Type, id: E.ID) throws {
        guard CoreRecordRouter.routes(type) else { return try records.delete(type, id: id) }
        let old = try records.get(type, id: id)
        try records.delete(type, id: id)
        if let old { try CoreRecordRouter.route(old: old, new: nil as E?, in: context) }
    }
}
