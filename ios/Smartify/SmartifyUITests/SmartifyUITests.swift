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
    @MainActor func testInsideModelDragKeepsPageInPlace() {
        continueAfterFailure = false
        let app = launch()
        app.buttons["Explore bracelet in 3D"].tap()
        let inside = app.webViews.switches["Inside"]
        XCTAssertTrue(inside.waitForExistence(timeout: 5), app.debugDescription)
        inside.tap()
        let canvas = app.webViews.images.containing(NSPredicate(format: "label BEGINSWITH %@", "Smoked-black concept bracelet")).firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let origin = canvas.frame.minY
        let originalModel = canvas.screenshot().pngRepresentation
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1.45))
        start.press(forDuration: 0.01, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(inside.isHittable, "Dragging the model must keep the explorer open.")
        XCTAssertEqual(canvas.frame.minY, origin, accuracy: 2, "Dragging the model must keep the page in place.")
        XCTAssertTrue(canvas.screenshot().pngRepresentation != originalModel, "Dragging must rotate the model.")
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).press(forDuration: 0.05, thenDragTo: start)
        XCTAssertEqual(canvas.frame.minY, origin, accuracy: 2)
        capture(app, "Inside after model drags")
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.88))
        outside.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.58)))
        XCTAssertLessThan(canvas.frame.minY, origin - 80, "A drag below the model must scroll the page.")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Explore bracelet in 3D"].isHittable)
    }

    @MainActor func testInsideZoomAndPhotoComparison() {
        continueAfterFailure = false
        let app = launch()
        app.buttons["Explore bracelet in 3D"].tap()
        XCTAssertTrue(app.webViews.switches["Inside"].waitForExistence(timeout: 5))
        app.webViews.switches["Inside"].tap()
        let canvas = app.webViews.images.containing(NSPredicate(format: "label BEGINSWITH %@", "Smoked-black concept bracelet")).firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let origin = canvas.frame
        // The Controller label is left of center in the initial exploded view.
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.35)).tap()
        XCTAssertTrue(app.webViews.buttons["Show all components"].waitForExistence(timeout: 3))
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.02)).tap()
        XCTAssertFalse(app.webViews.buttons["Show all components"].exists)
        XCTAssertTrue(app.webViews.buttons["100%"].waitForExistence(timeout: 3))
        canvas.pinch(withScale: 1.4, velocity: 1)
        XCTAssertFalse(app.webViews.buttons["100%"].exists, "Pinching must change the model zoom.")
        XCTAssertEqual(canvas.frame.minY, origin.minY, accuracy: 2)
        XCTAssertEqual(canvas.frame.width, origin.width, accuracy: 2, "Pinching must keep the page at its original scale.")
        app.webViews.switches["Prototype Photo"].tap()
        XCTAssertFalse(canvas.exists)
        app.webViews.switches["3D Model"].tap()
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        XCTAssertFalse(app.webViews.buttons["100%"].exists, "Photo comparison must retain the model zoom.")
        capture(app, "Inside after pinch and photo comparison")
        app.buttons["Done"].tap()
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
