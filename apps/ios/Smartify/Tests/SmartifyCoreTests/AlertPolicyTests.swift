import XCTest
@testable import SmartifyCore

final class AlertPolicyTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    func testNextWeekdaySkipsWeekendAndPastTime() throws {
        let friday = Date(timeIntervalSince1970: 1792767600) // Friday, October 23, 2026 at 15:00 UTC.
        let alarm = AlarmRecord(hour: 7, minute: 30, repeatRule: .weekdays)
        let next = try XCTUnwrap(alarm.nextDate(after: friday, calendar: calendar))
        XCTAssertEqual(calendar.component(.weekday, from: next), 2)
        XCTAssertEqual(calendar.component(.hour, from: next), 7)
        XCTAssertEqual(calendar.component(.minute, from: next), 30)
        XCTAssertGreaterThan(next.timeIntervalSince(friday), 48 * 3600)
    }
    func testAlarmValidationAndRoundTrip() throws {
        var alarm = AlarmRecord(hour: 7, minute: 30, label: "Morning", repeatRule: .daily)
        XCTAssertTrue(alarm.isValid)
        XCTAssertEqual(try JSONDecoder().decode(AlarmRecord.self, from: JSONEncoder().encode(alarm)), alarm)
        alarm.hour = 24
        XCTAssertFalse(alarm.isValid)
        alarm.hour = 7; alarm.minute = -1
        XCTAssertFalse(alarm.isValid)
    }
    func testAlarmVibrationOnlyOnFreshActiveTransition() {
        var gate = AlarmVibrationGate()
        let id = UUID()
        XCTAssertFalse(gate.shouldVibrate(id: id, alerting: true, active: true))
        XCTAssertFalse(gate.shouldVibrate(id: id, alerting: false, active: true))
        XCTAssertTrue(gate.shouldVibrate(id: id, alerting: true, active: true))
        XCTAssertFalse(gate.shouldVibrate(id: id, alerting: true, active: true))
        _ = gate.shouldVibrate(id: id, alerting: false, active: true)
        XCTAssertFalse(gate.shouldVibrate(id: id, alerting: true, active: false))
        XCTAssertFalse(gate.shouldVibrate(id: id, alerting: true, active: true))
    }
    func testInterruptedAlarmEditRestoresOriginalUntilCommitted() throws {
        let previous = AlarmRecord(hour: 7, minute: 0)
        var proposed = previous; proposed.hour = 8
        let change = AlarmChange(previous: previous, proposed: proposed)
        let decoded = try JSONDecoder().decode(AlarmChange.self, from: JSONEncoder().encode(change))
        XCTAssertFalse(decoded.isCommitted(in: [previous]))
        XCTAssertTrue(decoded.isCommitted(in: [proposed]))
        XCTAssertEqual(decoded.previous?.hour, 7)
        XCTAssertEqual(decoded.proposed.hour, 8)
        XCTAssertFalse(AlarmChange(previous: nil, proposed: proposed).isCommitted(in: []))
    }
    func testOnlyNewRecentEventsNotify() {
        let now = Date()
        func event(_ sequence: UInt32, _ age: Double) -> SavedEvent {
            SavedEvent(boot: 1, sequence: sequence, source: 7, sourceEventID: sequence,
                       kind: .doorbell, outcome: .vibrationStarted, occurredAt: now.addingTimeInterval(-age))
        }
        let old = event(1, 5), fresh = event(2, 10), stale = event(3, 60), future = event(4, -10)
        XCTAssertEqual(EventNotificationPolicy.newEvents(previous: [old], current: [old, fresh, stale, future], now: now), [fresh])
        XCTAssertTrue(EventNotificationPolicy.newEvents(previous: [fresh], current: [fresh], now: now).isEmpty)
    }
}
