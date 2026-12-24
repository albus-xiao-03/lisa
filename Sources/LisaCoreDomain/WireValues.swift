// R1 values in schema-1 operations and canonical states (R2 plan §3.2, §3.3): the exact wire spellings and bounds,
// and the way back into Core's domain records.

import Foundation
import LisaDomain
import LisaSyncProtocol
import LisaTime

/// Conversions between Core's domain values and their wire form.
enum WireValues {
    static let titleBytes = 512
    static let notesBytes = 16_384
    static let originalTextBytes = 49_152
    static let captureTextBytes = 49_152
    static let urlBytes = 2048
    static let tagBytes = 64
    static let maximumTags = 32
    static let minutes: ClosedRange<Int> = 1...10_080

    // MARK: Instants

    /// Whole UTC milliseconds, rounded down.
    static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded(.down)) }

    static func date(_ milliseconds: Int64) -> Date { Date(timeIntervalSince1970: Double(milliseconds) / 1000) }

    /// An instant a schema-1 field can carry: UTC milliseconds from 1970.
    static func instant(_ date: Date, field: String) throws -> CanonicalValue {
        let value = milliseconds(date)
        guard value >= 0, value <= CanonicalValue.maximumIntegerMagnitude else {
            throw DomainError.invalidValue(field: field, reason: "is outside the range Lisa can sync")
        }
        return .integer(value)
    }

    // MARK: Text

    /// A display text within `maximumBytes`: the text itself, or its longest prefix of whole characters that fits.
    /// Only titles and summaries are rendered this way; Core keeps the full text in its own record.
    static func display(_ text: String, maximumBytes: Int) -> String {
        guard text.utf8.count > maximumBytes else { return text }
        var result = ""
        var bytes = 0
        for character in text {
            let size = character.utf8.count
            guard bytes + size <= maximumBytes else { break }
            result.append(character)
            bytes += size
        }
        return result
    }

    /// Owner content that must travel whole: refused rather than cut when it exceeds the wire bound.
    static func whole(_ text: String, field: String, maximumBytes: Int) throws -> String {
        guard text.utf8.count <= maximumBytes else {
            throw DomainError.invalidValue(
                field: field, reason: "is too long to sync to paired devices (at most \(maximumBytes) bytes)")
        }
        return text
    }

    // MARK: Deadlines

    static func deadline(_ deadline: Deadline, field: String = "deadline") throws -> CanonicalValue {
        switch deadline {
        case .onDate(let date):
            return .object(["date": .string(date.description)])
        case .at(let instant, let zone):
            var fields: [String: CanonicalValue] = ["at_ms": try self.instant(instant, field: field)]
            if let zone { fields["zone"] = .string(zone.identifier) }
            return .object(fields)
        }
    }

    static func deadline(_ value: CanonicalValue) -> Deadline? {
        guard case .object(let fields) = value else { return nil }
        if case .string(let text)? = fields["date"] {
            return LocalDate(iso: text).map(Deadline.onDate)
        }
        guard case .integer(let milliseconds)? = fields["at_ms"] else { return nil }
        var zone: TimeZoneID?
        if case .string(let identifier)? = fields["zone"] {
            guard let known = TimeZoneID(identifier) else { return nil }
            zone = known
        }
        return .at(instant: date(milliseconds), zone: zone)
    }

    // MARK: Choices

    static func priority(_ value: CanonicalValue) -> TaskPriority? {
        guard case .string(let text) = value else { return nil }
        return TaskPriority(rawValue: text)
    }

    /// The `status` register value of an active task.
    static func status(_ status: TaskStatus) -> String? {
        switch status {
        case .open: "open"
        case .inProgress: "in_progress"
        case .blocked: "blocked"
        case .completed, .cancelled: nil
        }
    }

    static func taskStatus(_ value: CanonicalValue) -> TaskStatus? {
        guard case .string(let text) = value else { return nil }
        switch text {
        case "open": return .open
        case "in_progress": return .inProgress
        case "blocked": return .blocked
        default: return nil
        }
    }

    static func lifecycle(_ lifecycle: IdeaLifecycle) -> String {
        switch lifecycle {
        case .inbox: "inbox"
        case .availableForPlanning: "available_for_planning"
        case .scheduled: "scheduled"
        case .explored: "explored"
        case .archived: "archived"
        }
    }

    static func ideaLifecycle(_ value: CanonicalValue) -> IdeaLifecycle? {
        guard case .string(let text) = value else { return nil }
        return IdeaLifecycle.allCases.first { lifecycle($0) == text }
    }

    static func kind(_ kind: CaptureKind) -> String {
        switch kind {
        case .idea: "idea"
        case .text: "text"
        case .link: "link"
        case .sharedAppleNews: "shared_apple_news"
        }
    }

    static func captureKind(_ value: CanonicalValue) -> CaptureKind? {
        guard case .string(let text) = value else { return nil }
        return [CaptureKind.idea, .text, .link, .sharedAppleNews].first { kind($0) == text }
    }

    static func source(_ channel: CaptureChannel) -> String {
        switch channel {
        case .commandLine: "command_line"
        case .api: "api"
        case .nativeApp: "native_app"
        case .siri: "siri"
        case .demonstration: "demonstration"
        case .localImport: "local_import"
        }
    }

    static func captureChannel(_ value: CanonicalValue) -> CaptureChannel? {
        guard case .string(let text) = value else { return nil }
        return [CaptureChannel.commandLine, .api, .nativeApp, .siri, .demonstration, .localImport].first {
            source($0) == text
        }
    }

    // MARK: Preferences

    static func preference(_ value: PreferenceValue, key: PreferenceKey) throws -> CanonicalValue {
        let wire: PreferenceWireValue
        switch value {
        case .text(let text):
            wire = .text(text)
        case .number(let number):
            guard number.isFinite else {
                throw DomainError.invalidValue(field: key.rawValue, reason: "is not a finite number")
            }
            wire = .number(number)
        case .flag(let flag):
            wire = .flag(flag)
        case .list(let items):
            wire = .list(items)
        }
        // The wire codec is the single authority on the bounds a device will accept.
        do {
            return try PreferenceWireValue(canonical: wire.canonical).canonical
        } catch {
            throw DomainError.invalidValue(
                field: key.rawValue, reason: "is too long to sync to paired devices")
        }
    }

    static func preferenceValue(_ value: CanonicalValue) -> PreferenceValue? {
        guard let wire = try? PreferenceWireValue(canonical: value) else { return nil }
        switch wire {
        case .text(let text): return .text(text)
        case .number(let number): return .number(number)
        case .flag(let flag): return .flag(flag)
        case .list(let items): return .list(items)
        }
    }
}
