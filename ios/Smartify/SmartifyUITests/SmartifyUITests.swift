import XCTest

final class SmartifyUITests: XCTestCase {
    @MainActor private func launch(_ scenario: String = "normal", large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--simulate-bracelet", "--scenario", scenario]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch(); return app
    }
    @MainActor private func connect(_ app: XCUIApplication) {
        app.tabBars.buttons["Devices"].tap()
        app.buttons["scan-button"].tap()
        XCTAssertTrue(app.buttons["connect-candidate"].waitForExistence(timeout: 4))
        app.buttons["connect-candidate"].tap()
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 4))
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    @MainActor func testConnectionInformationVibrationAndReconnect() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["simulation-label"].exists)
        capture(app, "Home")
        connect(app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "12345678")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["alerts-availability"].isHittable)
        capture(app, "Device information")
        app.swipeUp()
        app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Demo complete"].waitForExistence(timeout: 4))
        app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Demo complete"].waitForExistence(timeout: 4))
        capture(app, "Vibration accepted")
        app.buttons["disconnect"].tap()
        XCTAssertTrue(app.staticTexts["Not connected"].exists)
        connect(app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "12345678")).firstMatch.exists)
    }
    @MainActor func testTimeoutIsUnconfirmedAndNeverAutomaticallyRetried() {
        let app = launch("timeout"); connect(app); app.swipeUp(); app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["No confirmation received. Check your bracelet before trying again."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["test-vibration"].isEnabled)
    }
    @MainActor func testBusyAndRadioOffAreActionable() {
        var app = launch("busy"); connect(app); app.swipeUp(); app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["The bracelet is handling an alert. Try again when it finishes."].waitForExistence(timeout: 4))
        app.terminate()
        app = launch("radio-off"); app.tabBars.buttons["Devices"].tap(); app.buttons["scan-button"].tap()
        XCTAssertTrue(app.staticTexts["Bluetooth unavailable"].exists)
        XCTAssertFalse(app.buttons["connect-candidate"].exists)
    }
    @MainActor func testLargeTextAndSimulationCannotLeakIntoRealMode() {
        let app = launch(large: true)
        capture(app, "Home accessibility text")
        app.buttons["settings"].tap()
        XCTAssertTrue(app.switches["simulation-toggle"].waitForExistence(timeout: 3))
        let toggle = app.switches["simulation-toggle"]
        XCTAssertEqual(toggle.value as? String, "1")
        capture(app, "Settings accessibility text")
        // SwiftUI exposes the entire labeled row as a Switch; target its trailing control.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["Done"].tap()
        XCTAssertFalse(app.staticTexts["simulation-label"].exists)
        app.tabBars.buttons["Devices"].tap()
        XCTAssertTrue(app.staticTexts["Not connected"].exists)
        XCTAssertFalse(app.buttons["test-vibration"].exists)
        capture(app, "Devices accessibility text")
    }
    @MainActor func testBackgroundingCancelsAnUnconfirmedRequest() {
        let app = launch("timeout"); connect(app); app.swipeUp(); app.buttons["test-vibration"].tap()
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["Not connected"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["No confirmation received. Check your bracelet before trying again."].exists)
        XCTAssertFalse(app.buttons["test-vibration"].exists)
    }
    @MainActor func testAutomaticEventSyncAndSavedHistoryAfterDisconnect() {
        let app=launch("events"); connect(app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Doorbell"].exists)
        app.buttons["event-history"].tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Sound detected"].exists)
        XCTAssertTrue(app.staticTexts["history-simulation-label"].isHittable)
        capture(app,"Synced event history")
        app.buttons["Done"].tap()
        app.tabBars.buttons["Devices"].tap(); app.swipeUp(); app.buttons["disconnect"].tap()
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["Doorbell"].exists)
        XCTAssertTrue(app.staticTexts["Last known status"].exists)
        capture(app,"Saved events offline")
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts["Last known status"].waitForExistence(timeout:4))
        XCTAssertTrue(app.staticTexts["Doorbell"].exists)
    }
    @MainActor func testOlderFirmwareKeepsConnectionAndExplainsSyncAvailability() {
        let app=launch("legacy"); connect(app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["Update bracelet firmware to sync events."].exists)
        app.tabBars.buttons["Devices"].tap(); app.swipeUp()
        XCTAssertTrue(app.buttons["test-vibration"].isEnabled)
    }

    @MainActor func testManualRefreshUpdatesSavedSyncTime() throws {
        continueAfterFailure = false
        let app = launch(); connect(app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout: 5))
        let original = try XCTUnwrap(app.staticTexts["last-sync"].value as? String)
        XCTAssertFalse(original.isEmpty)
        app.tabBars.buttons["Devices"].tap()
        app.buttons["sync-button"].tap()
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout: 5))
        let refreshed = try XCTUnwrap(app.staticTexts["last-sync"].value as? String)
        XCTAssertNotEqual(refreshed, original)
        app.buttons["event-history"].tap()
        XCTAssertEqual(app.cells.containing(.staticText, identifier: "Doorbell").count, 1)
        XCTAssertEqual(app.cells.containing(.staticText, identifier: "Sound detected").count, 2)
        app.buttons["Done"].tap()
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["last-sync"].value as? String, refreshed)
        capture(app, "Saved sync time after relaunch")
        app.tabBars.buttons["Alarm"].tap()
        capture(app, "Alarm availability")
    }

    @MainActor func testConflictingSavedIdentityDisconnectsAndPreservesHistory() {
        continueAfterFailure=false
        let app=launch("conflicting-events"); connect(app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout:5))
        let savedTime = app.staticTexts["last-sync"].value as? String
        app.tabBars.buttons["Devices"].tap()
        app.buttons["sync-button"].tap()
        XCTAssertTrue(app.staticTexts["Not connected"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["The bracelet returned invalid sync data. Reconnect to try again."].exists)
        app.tabBars.buttons["Home"].tap()
        XCTAssertEqual(app.staticTexts["last-sync"].value as? String, savedTime)
        XCTAssertTrue(app.staticTexts["Doorbell"].exists)
        XCTAssertFalse(app.staticTexts["Smoke alert"].exists)
    }

}
