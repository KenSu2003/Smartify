import XCTest
@testable import SmartifyCore

final class ContinuityTests: XCTestCase {
    func testReconnectStopsAndResets() {
        var policy = ReconnectSchedule()
        XCTAssertEqual((0..<5).compactMap { _ in policy.nextDelay() }, [1,2,4,8,16])
        XCTAssertNil(policy.nextDelay())
        policy.reset()
        XCTAssertEqual(policy.nextDelay(),1)
        policy.stop()
        XCTAssertNil(policy.nextDelay())
    }
    func testDiscoveryAloneDoesNotRestartRetriesForASyncCapableBracelet() {
        var policy = ReconnectSchedule()
        for expected in [1.0, 2, 4, 8, 16] {
            policy.connected(requiresInitialSync: true)
            XCTAssertEqual(policy.nextDelay(), expected)
        }
        XCTAssertNil(policy.nextDelay())
        policy.connected(requiresInitialSync: false)
        XCTAssertEqual(policy.nextDelay(), 1)
    }
    func testBusySyncKeepsOnePendingRequest() {
        var queue = EventSyncQueue()
        queue.request(); queue.request()
        XCTAssertFalse(queue.beginIfPossible(false))
        XCTAssertTrue(queue.beginIfPossible(true))
        XCTAssertFalse(queue.beginIfPossible(true))
        queue.request()
        XCTAssertFalse(queue.beginIfPossible(false))
        XCTAssertTrue(queue.beginIfPossible(true))
        queue.request(); queue.clear()
        XCTAssertFalse(queue.beginIfPossible(true))
    }
    func testEventRevisionRejectsInvalidPackets() throws {
        var bytes = [UInt8](repeating:0,count:20)
        bytes[0]=1; bytes[1]=2; bytes[4]=7; bytes[12]=9
        let revision = try EventRevision.decode(Data(bytes))
        XCTAssertEqual(revision.boot,7); XCTAssertEqual(revision.newest,9)
        XCTAssertEqual(revision.receiver,.ready)
        bytes[16]=1
        XCTAssertThrowsError(try EventRevision.decode(Data(bytes)))
        bytes[16]=0; bytes[4]=0
        XCTAssertThrowsError(try EventRevision.decode(Data(bytes)))
        XCTAssertThrowsError(try EventRevision.decode(Data(bytes.dropLast())))
    }
    func testUrgentEntrySkipsWelcomeBeforeAndAfterActivation() {
        var entry = WelcomeEntryState()
        entry.transition(to:.background)
        entry.bypass()
        entry.transition(to:.active)
        XCTAssertFalse(entry.isVisible)
        entry.transition(to:.background); entry.transition(to:.active)
        XCTAssertTrue(entry.isVisible)
        let timer = entry.dismissalToken!
        entry.bypass(); entry.timerFinished(token:timer)
        XCTAssertFalse(entry.isVisible)
    }
    func testAlarmCacheRoundTripKeepsCancellation() throws {
        var cache = SavedBraceletAlarms()
        cache.confirm(source:7,alarmDate:Date(timeIntervalSince1970:5000),at:Date(timeIntervalSince1970:100))
        XCTAssertNotNil(cache.devices["7"]?.alarmDate)
        cache.confirm(source:7,alarmDate:nil,at:Date(timeIntervalSince1970:101))
        let restored = try JSONDecoder().decode(SavedBraceletAlarms.self,from:JSONEncoder().encode(cache))
        XCTAssertNil(restored.devices["7"]?.alarmDate)
        XCTAssertEqual(restored.devices["7"]?.confirmedAt,Date(timeIntervalSince1970:101))
        XCTAssertNil(restored.devices["8"])
    }
}
