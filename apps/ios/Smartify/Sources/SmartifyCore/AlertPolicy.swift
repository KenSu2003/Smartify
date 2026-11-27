import Foundation

public enum AlarmRepeat: String, Codable, CaseIterable, Sendable {
    case once, daily, weekdays
    public var label: String {
        switch self { case .once: "Once"; case .daily: "Every day"; case .weekdays: "Weekdays" }
    }
}

public struct AlarmRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var hour: Int
    public var minute: Int
    public var label: String
    public var repeatRule: AlarmRepeat
    public var enabled: Bool
    public var braceletVibration: Bool
    public var fixedDate: Date?
    public init(id: UUID = UUID(), hour: Int, minute: Int, label: String = "Alarm",
                repeatRule: AlarmRepeat = .once, enabled: Bool = true,
                braceletVibration: Bool = true, fixedDate: Date? = nil) {
        self.id = id; self.hour = hour; self.minute = minute; self.label = label
        self.repeatRule = repeatRule; self.enabled = enabled
        self.braceletVibration = braceletVibration; self.fixedDate = fixedDate
    }
    public var isValid: Bool {
        (0...23).contains(hour) && (0...59).contains(minute) && !label.isEmpty && label.count <= 40
            && (fixedDate == nil || (repeatRule == .once && fixedDate!.timeIntervalSince1970.isFinite))
    }
    public func nextDate(after now: Date, calendar: Calendar = .current) -> Date? {
        if let fixedDate { return fixedDate > now ? fixedDate : nil }
        var next = now
        for _ in 0..<8 {
            guard let date = calendar.nextDate(after: next, matching: DateComponents(hour: hour, minute: minute),
                                               matchingPolicy: .nextTime, repeatedTimePolicy: .first) else { return nil }
            if repeatRule != .weekdays || (2...6).contains(calendar.component(.weekday, from: date)) { return date }
            next = date
        }
        return nil
    }
}

/// Observe an armed alarm before sending a vibration. Reopening the app must not replay an old alert.
public struct AlarmVibrationGate {
    private var states: [UUID: Bool] = [:]
    public init() {}
    public mutating func shouldVibrate(id: UUID, alerting: Bool, active: Bool) -> Bool {
        let wasAlerting = states.updateValue(alerting, forKey: id)
        return active && alerting && wasAlerting == false
    }
    public mutating func reset() { states.removeAll() }
}

public struct AlarmChange: Codable, Sendable {
    public let previous: AlarmRecord?
    public let proposed: AlarmRecord
    public init(previous: AlarmRecord?, proposed: AlarmRecord) {
        self.previous = previous; self.proposed = proposed
    }
    public func isCommitted(in records: [AlarmRecord]) -> Bool {
        records.first { $0.id == proposed.id } == proposed
    }
}

public enum EventNotificationPolicy {
    public static func newEvents(previous: [SavedEvent], current: [SavedEvent], now: Date) -> [SavedEvent] {
        let known = Set(previous.map(\.id))
        return current.filter {
            let age = now.timeIntervalSince($0.occurredAt)
            return !known.contains($0.id) && age >= 0 && age <= 30
        }
    }
}
