import XCTest
@testable import SmartifyCore

final class WelcomeEntryTests: XCTestCase {
    func testNotificationReceivedBeforeActivationBypassesOnlyThatEntry() {
        var entry = WelcomeEntryState()
        entry.transition(to: .inactive, notificationRequest: 1)
        entry.transition(to: .background, notificationRequest: 1)
        entry.transition(to: .active, notificationRequest: 1)
        XCTAssertFalse(entry.isVisible)
        entry.transition(to: .background, notificationRequest: 1)
        entry.transition(to: .active, notificationRequest: 1)
        XCTAssertTrue(entry.isVisible)
    }

    func testAlertDuringWelcomeInvalidatesTimerAndBypassesReturnWhileRinging() throws {
        var entry = WelcomeEntryState()
        entry.transition(to: .active)
        let token = try XCTUnwrap(entry.dismissalToken)
        entry.transition(to: .active, urgentAlert: true)
        entry.timerFinished(token: token)
        XCTAssertFalse(entry.isVisible)
        entry.transition(to: .background, urgentAlert: true)
        entry.transition(to: .active, urgentAlert: true)
        XCTAssertFalse(entry.isVisible)
        entry.transition(to: .background, urgentAlert: true)
        entry.transition(to: .active)
        XCTAssertTrue(entry.isVisible)
    }
    func testColdLaunchShowsWelcomeAndTimerDismissesIt() throws {
        var entry = WelcomeEntryState()
        entry.transition(to: .active)
        XCTAssertTrue(entry.isVisible)
        let timer = try XCTUnwrap(entry.dismissalToken)
        entry.timerFinished(token: timer)
        XCTAssertFalse(entry.isVisible)
        XCTAssertNil(entry.dismissalToken)
    }

    func testEachBackgroundReturnShowsWelcomeAgain() {
        var entry = WelcomeEntryState()
        entry.transition(to: .active)
        entry.dismiss()
        for _ in 0..<2 {
            entry.transition(to: .inactive)
            entry.transition(to: .background)
            XCTAssertFalse(entry.isVisible)
            entry.transition(to: .inactive)
            XCTAssertFalse(entry.isVisible)
            entry.transition(to: .active)
            XCTAssertTrue(entry.isVisible)
            entry.dismiss()
        }
    }

    func testRepeatedActiveUpdatesDoNotRestartTimerOrReplayWelcome() throws {
        var entry = WelcomeEntryState()
        entry.transition(to: .active)
        let timer = try XCTUnwrap(entry.dismissalToken)
        entry.transition(to: .active)
        XCTAssertEqual(entry.dismissalToken, timer)
        entry.dismiss()
        entry.transition(to: .active)
        XCTAssertFalse(entry.isVisible)
    }

    func testPermissionAndControlCenterInactiveTransitionsDoNotReplay() {
        var entry = WelcomeEntryState()
        entry.transition(to: .active)
        entry.dismiss()
        entry.transition(to: .inactive)
        entry.transition(to: .active)
        XCTAssertFalse(entry.isVisible)
        XCTAssertNil(entry.dismissalToken)
    }

    func testOldTimerCannotDismissANewerEntry() throws {
        var entry = WelcomeEntryState()
        entry.transition(to: .active)
        let oldTimer = try XCTUnwrap(entry.dismissalToken)
        entry.transition(to: .background)
        entry.transition(to: .active)
        entry.timerFinished(token: oldTimer)
        XCTAssertTrue(entry.isVisible)
        entry.timerFinished(token: try XCTUnwrap(entry.dismissalToken))
        XCTAssertFalse(entry.isVisible)
    }

    func testInactiveCancelsTimerAndResumesSameWelcome() throws {
        var entry = WelcomeEntryState()
        entry.transition(to: .active)
        let oldTimer = try XCTUnwrap(entry.dismissalToken)
        entry.transition(to: .inactive)
        XCTAssertNil(entry.dismissalToken)
        entry.timerFinished(token: oldTimer)
        XCTAssertTrue(entry.isVisible)
        entry.transition(to: .active)
        XCTAssertTrue(entry.isVisible)
        XCTAssertNotEqual(entry.dismissalToken, oldTimer)
    }

    func testImmediateSkipInvalidatesPendingTimer() throws {
        var entry = WelcomeEntryState()
        entry.transition(to: .active)
        let timer = try XCTUnwrap(entry.dismissalToken)
        entry.dismiss()
        XCTAssertFalse(entry.isVisible)
        XCTAssertNil(entry.dismissalToken)
        entry.timerFinished(token: timer)
        XCTAssertFalse(entry.isVisible)
    }

    func testVoiceOverWaitsForExplicitContinue() {
        var entry = WelcomeEntryState()
        entry.setVoiceOverEnabled(true)
        entry.transition(to: .active)
        XCTAssertTrue(entry.isVisible)
        XCTAssertNil(entry.dismissalToken)
        entry.dismiss()
        XCTAssertFalse(entry.isVisible)
    }

    func testEnablingVoiceOverInvalidatesAnExistingTimer() throws {
        var entry = WelcomeEntryState()
        entry.transition(to: .active)
        let timer = try XCTUnwrap(entry.dismissalToken)
        entry.setVoiceOverEnabled(true)
        entry.timerFinished(token: timer)
        XCTAssertTrue(entry.isVisible)
        XCTAssertNil(entry.dismissalToken)
        entry.setVoiceOverEnabled(false)
        XCTAssertNotNil(entry.dismissalToken)
    }
}
