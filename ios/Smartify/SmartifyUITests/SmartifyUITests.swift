import XCTest

final class SmartifyUITests: XCTestCase {
    @MainActor func testPrototypeConnectsAndSendsVibrationWithoutEventSync() {
        continueAfterFailure=false
        let app=launch("prototype")
        connect(app)
        XCTAssertFalse(app.staticTexts["device-last-sync"].exists)
        XCTAssertFalse(app.buttons["sync-button"].exists)
        XCTAssertTrue(app.buttons["test-vibration"].isEnabled)
        app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Command sent. Check your bracelet for vibration."].waitForExistence(timeout:4))
        capture(app,"Prototype vibration sent")
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Event history is unavailable on this prototype."].waitForExistence(timeout:3))
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["disconnect"].tap()
        XCTAssertTrue(app.staticTexts["Not connected"].waitForExistence(timeout:3))
    }
    @MainActor func testPrototypeFirmwareOffersUpdateAndRescan() {
        continueAfterFailure = false
        let app=launch("incompatible", large:true)
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["scan-button"].tap()
        XCTAssertTrue(app.buttons["connect-candidate"].waitForExistence(timeout:4))
        app.buttons["connect-candidate"].tap()
        XCTAssertTrue(app.buttons["firmware-help"].waitForExistence(timeout:4))
        XCTAssertEqual(app.staticTexts["connection-status"].label,"Firmware update needed")
        XCTAssertFalse(app.buttons["test-vibration"].exists)
        XCTAssertFalse(app.buttons["connect-candidate"].exists)
        capture(app,"Firmware update needed")
        app.buttons["firmware-help"].tap()
        XCTAssertTrue(app.navigationBars["Update bracelet"].waitForExistence(timeout:3))
        for _ in 0..<5 {
            if app.buttons["firmware-rescan"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.buttons["firmware-rescan"].isHittable,app.debugDescription)
        capture(app,"Firmware update instructions")
        app.buttons["firmware-rescan"].tap()
        XCTAssertTrue(app.buttons["connect-candidate"].waitForExistence(timeout:4))
        XCTAssertFalse(app.buttons["firmware-help"].exists)
    }
    @MainActor private func launch(_ scenario: String = "normal", large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--simulate-bracelet", "--scenario", scenario]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        if app.buttons["welcome-start"].waitForExistence(timeout: 1) { app.buttons["welcome-start"].tap() }
        return app
    }
    @MainActor private func connect(_ app: XCUIApplication) {
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["scan-button"].tap()
        XCTAssertTrue(app.buttons["connect-candidate"].waitForExistence(timeout: 4))
        app.buttons["connect-candidate"].tap()
        let connected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label BEGINSWITH %@", "Connected"),
            object: app.staticTexts["connection-status"])
        wait(for: [connected], timeout: 4)
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    @MainActor private func allowSystemPermission() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
    }
    @MainActor func testAlarmSaveDisablePersistAndDelete() {
        continueAfterFailure = false
        let app = launch()
        app.tabBars.buttons["Alarms"].tap()
        app.buttons["add-alarm"].tap()
        let label = app.textFields["alarm-label"]
        label.tap()
        label.press(forDuration: 1)
        if app.menuItems["Select All"].waitForExistence(timeout: 1) { app.menuItems["Select All"].tap() }
        label.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "QA morning")
        app.buttons["save-alarm"].tap()
        allowSystemPermission()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "alarm-edit-", "QA morning")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        capture(app, "Alarms")
        let toggle = app.switches.matching(NSPredicate(format: "label CONTAINS %@", "QA morning")).firstMatch
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.tap()
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"), object: toggle)
        wait(for: [disabled], timeout: 4)
        app.terminate(); app.launch()
        app.tabBars.buttons["Alarms"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertEqual(toggle.value as? String, "0")
        row.tap()
        app.swipeUp()
        app.buttons["delete-alarm"].tap()
        XCTAssertTrue(app.navigationBars["Alarms"].waitForExistence(timeout: 3))
        XCTAssertFalse(row.exists)
    }
    @MainActor func testScheduledAlarmRequestsVibrationAndStops() {
        continueAfterFailure = false
        let app = launch()
        connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Alarms"].tap()
        app.buttons["test-alarm"].tap()
        allowSystemPermission()
        XCTAssertTrue(app.staticTexts["Demo vibration requested."].waitForExistence(timeout: 15), app.debugDescription)
        capture(app, "Alarm vibration requested")
        if app.buttons["Stop alarm"].exists { app.buttons["Stop alarm"].tap() }
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "alarm-edit-", "Test alarm")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        row.tap(); app.swipeUp(); app.buttons["delete-alarm"].tap()
        XCTAssertFalse(row.exists)
    }
    @MainActor func testNotificationPermissionAndVibrationPreview() {
        continueAfterFailure = false
        let app = launch()
        connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Home"].tap()
        app.buttons["settings"].tap()
        app.buttons["notification-settings"].tap()
        app.buttons["test-notification"].tap()
        allowSystemPermission()
        XCTAssertTrue(app.staticTexts["Test notification in 5 seconds."].waitForExistence(timeout: 5))
        capture(app, "Notifications")
        app.buttons["phone-notifications"].tap()
        XCTAssertTrue(app.staticTexts["phone-alerts-status"].waitForExistence(timeout: 3))
        app.buttons["notification-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Demo complete"].waitForExistence(timeout: 5))
        capture(app, "Phone notification preview")
    }
    @MainActor private func openPhoneAlerts(_ app: XCUIApplication) {
        app.tabBars.buttons["Home"].tap()
        app.buttons["settings"].tap(); app.buttons["notification-settings"].tap()
        app.buttons["phone-notifications"].tap()
        XCTAssertTrue(app.switches["phone-alerts-toggle"].waitForExistence(timeout: 3))
    }
    @MainActor func testPhoneAlertsOptInBackgroundAndDisable() {
        continueAfterFailure = false
        let app=launch(); connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout:5))
        openPhoneAlerts(app)
        let toggle=app.switches["phone-alerts-toggle"]
        XCTAssertEqual(toggle.value as? String,"0")
        XCTAssertTrue(toggle.isEnabled)
        toggle.coordinate(withNormalizedOffset:CGVector(dx:0.93,dy:0.5)).tap()
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Phone alerts ready"),object:app.staticTexts["phone-alerts-status"])
        wait(for:[ready],timeout:5)
        capture(app,"Phone alerts enabled")
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertEqual(toggle.value as? String,"1")
        XCTAssertEqual(app.staticTexts["phone-alerts-status"].label,"Phone alerts ready")
        toggle.coordinate(withNormalizedOffset:CGVector(dx:0.93,dy:0.5)).tap()
        let off=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Off"),object:app.staticTexts["phone-alerts-status"])
        wait(for:[off],timeout:5)
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertEqual(app.staticTexts["phone-alerts-status"].label,"Connect your bracelet")
    }
    @MainActor func testPhoneAlertsLegacyAndLargeText() {
        continueAfterFailure = false
        var app=launch("legacy"); connect(app); openPhoneAlerts(app)
        XCTAssertEqual(app.staticTexts["phone-alerts-status"].label,"Firmware update required")
        XCTAssertFalse(app.switches["phone-alerts-toggle"].isEnabled)
        app.terminate()
        app=launch(large:true); connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout:5))
        app.tabBars.buttons["Home"].tap(); app.buttons["settings"].tap(); app.buttons["notification-settings"].tap()
        app.swipeUp(); app.buttons["phone-notifications"].tap()
        XCTAssertTrue(app.switches["phone-alerts-toggle"].isHittable)
        capture(app,"Phone alerts large text")
        app.swipeUp()
        XCTAssertTrue(app.buttons["notification-vibration"].isHittable)
    }
    @MainActor func testNotificationTapOpensHistoryFromSettings() {
        continueAfterFailure = false
        let app = launch()
        app.buttons["settings"].tap(); app.buttons["notification-settings"].tap()
        app.buttons["test-notification"].tap()
        allowSystemPermission()
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard").staticTexts["Smartify · Test notification"]
        XCTAssertTrue(banner.waitForExistence(timeout: 8))
        banner.tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["History"].isSelected)
        XCTAssertFalse(app.navigationBars["Notifications"].exists)
    }
    @MainActor func testAlarmAndNotificationsLargeText() {
        continueAfterFailure = false
        let app = launch(large: true)
        app.tabBars.buttons["Alarms"].tap()
        app.buttons["add-alarm"].tap()
        capture(app, "Alarm editor large text")
        app.swipeUp()
        XCTAssertTrue(app.switches["Bracelet vibration"].isHittable)
        app.buttons["Cancel"].tap()
        app.tabBars.buttons["Home"].tap()
        app.buttons["settings"].tap()
        app.buttons["notification-settings"].tap()
        capture(app, "Notifications large text")
        app.swipeUp()
        XCTAssertTrue(app.buttons["phone-notifications"].isHittable)
    }
    @MainActor func testWelcomeCanBeReplayedWithoutResettingApp() {
        continueAfterFailure = false
        let app = launch()
        app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["replay-welcome"].waitForExistence(timeout: 3))
        app.buttons["replay-welcome"].tap()
        XCTAssertTrue(app.staticTexts["Ken · Raul · Tianji"].waitForExistence(timeout: 3))
        capture(app, "Welcome")
        app.buttons["welcome-start"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["home-connect"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["welcome-start"].exists)
    }

    @MainActor func testSignalDemoLeavesEventsAndConnectionUnchanged() {
        continueAfterFailure = false
        let app = launch("events")
        connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout: 5))
        app.tabBars.buttons["History"].tap()
        XCTAssertEqual(app.cells.containing(.staticText, identifier: "Doorbell").count, 1)
        XCTAssertEqual(app.cells.containing(.staticText, identifier: "Sound detected").count, 2)
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["find-signal"].tap()
        app.buttons["signal-source"].tap()
        XCTAssertTrue(app.buttons["Fire alarm"].waitForExistence(timeout: 3))
        app.buttons["Fire alarm"].tap()
        XCTAssertTrue(app.buttons["signal-source"].label.contains("Fire alarm"))
        capture(app, "Find signal")
        app.navigationBars.buttons["Bracelet"].tap()
        XCTAssertTrue(app.staticTexts["connection-status"].label.hasPrefix("Connected"))
        app.tabBars.buttons["History"].tap()
        XCTAssertEqual(app.cells.containing(.staticText, identifier: "Doorbell").count, 1)
        XCTAssertEqual(app.cells.containing(.staticText, identifier: "Sound detected").count, 2)
        XCTAssertFalse(app.staticTexts["Fire alarm"].exists)
    }

    @MainActor func testSignalControlsRemainReachableWithLargeText() {
        continueAfterFailure = false
        let app = launch(large: true)
        app.tabBars.buttons["Bracelet"].tap()
        app.swipeUp()
        app.buttons["find-signal"].tap()
        XCTAssertTrue(app.staticTexts["Simulated signal"].waitForExistence(timeout: 3))
        capture(app, "Find signal large text")
        app.swipeUp()
        XCTAssertTrue(app.buttons["signal-playback"].isHittable)
        XCTAssertTrue(app.sliders["signal-timeline"].isHittable)
        app.buttons["signal-playback"].tap()
        capture(app, "Signal controls large text")
    }
    @MainActor func testSignalPlaybackPausesAndClearsLostReading() {
        continueAfterFailure = false
        let app = launch("events")
        XCTAssertTrue(app.tabBars.buttons["Bracelet"].waitForExistence(timeout: 3))
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["find-signal"].tap()
        XCTAssertTrue(app.staticTexts["Simulated signal"].waitForExistence(timeout: 3))
        let playback = app.buttons["signal-playback"]
        playback.tap()
        app.sliders["signal-timeline"].adjust(toNormalizedSliderPosition: 0.25)
        let reading = app.staticTexts["signal-reading"]
        let pausedReading = reading.label
        let changesWhilePaused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", pausedReading), object: reading)
        changesWhilePaused.isInverted = true
        wait(for: [changesWhilePaused], timeout: 1.2)
        XCTAssertTrue(app.staticTexts["Signal stronger"].exists)
        capture(app, "Find signal paused")
        playback.tap()
        let advances = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", pausedReading), object: reading)
        wait(for: [advances], timeout: 4)
        app.buttons["Signal loss"].tap()
        playback.tap()
        app.sliders["signal-timeline"].adjust(toNormalizedSliderPosition: 0.55)
        XCTAssertTrue(app.staticTexts["Signal lost"].exists)
        XCTAssertEqual(reading.label, "—")
        capture(app, "Signal loss simulation")
        app.navigationBars.buttons["Bracelet"].tap()
        XCTAssertTrue(app.staticTexts["Not connected"].exists)
    }
    @MainActor func testInsideModelDragKeepsPageInPlace() {
        continueAfterFailure = false
        let app = launch()
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["device-details"].tap()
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
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["device-details"].tap()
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
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout: 5))
        capture(app, "Bracelet controls")
        app.buttons["device-details"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "12345678")).firstMatch.exists)
        capture(app, "Device details")
        app.navigationBars.buttons["Bracelet"].tap()
        app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Demo complete"].waitForExistence(timeout: 4))
        app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Demo complete"].waitForExistence(timeout: 4))
        capture(app, "Vibration accepted")
        app.buttons["disconnect"].tap()
        XCTAssertTrue(app.staticTexts["Not connected"].exists)
        connect(app)
        app.buttons["device-details"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "12345678")).firstMatch.exists)
    }
    @MainActor func testTimeoutIsUnconfirmedAndNeverAutomaticallyRetried() {
        let app = launch("timeout"); connect(app); app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["No confirmation received. Check your bracelet before trying again."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["test-vibration"].isEnabled)
    }
    @MainActor func testBusyAndRadioOffAreActionable() {
        var app = launch("busy"); connect(app); app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["The bracelet is vibrating. Try again when it finishes."].waitForExistence(timeout: 4))
        app.terminate()
        app = launch("radio-off"); app.tabBars.buttons["Bracelet"].tap(); app.buttons["scan-button"].tap()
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
        for _ in 0..<4 {
            if app.buttons["replay-welcome"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["replay-welcome"].tap()
        XCTAssertTrue(app.buttons["welcome-start"].waitForExistence(timeout: 3))
        capture(app, "Welcome accessibility text")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Ken · Raul · Tianji"].isHittable)
        XCTAssertTrue(app.buttons["welcome-start"].isHittable)
        capture(app, "Welcome credits accessibility text")
        app.buttons["welcome-start"].tap()
        for _ in 0..<4 {
            if toggle.isHittable && toggle.frame.minY > app.navigationBars["Settings"].frame.maxY { break }
            app.swipeDown()
        }
        XCTAssertGreaterThan(toggle.frame.minY, app.navigationBars["Settings"].frame.maxY)
        // SwiftUI exposes the entire labeled row as a Switch; target its trailing control.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["Done"].tap()
        XCTAssertFalse(app.staticTexts["simulation-label"].exists)
        app.tabBars.buttons["Bracelet"].tap()
        XCTAssertTrue(app.staticTexts["Not connected"].exists)
        XCTAssertFalse(app.buttons["test-vibration"].exists)
        capture(app, "Devices accessibility text")
    }
    @MainActor func testBackgroundingCancelsAnUnconfirmedRequest() {
        let app = launch("timeout"); connect(app); app.buttons["test-vibration"].tap()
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
        XCTAssertTrue(app.staticTexts["Listening for alerts"].exists)
        app.buttons["event-history"].tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Sound detected"].exists)
        XCTAssertTrue(app.staticTexts["simulation-label"].isHittable)
        capture(app,"Synced event history")
        app.tabBars.buttons["Bracelet"].tap(); app.buttons["disconnect"].tap()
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
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Update bracelet firmware to sync events."].exists)
        app.tabBars.buttons["Bracelet"].tap()
        XCTAssertTrue(app.buttons["test-vibration"].isEnabled)
    }

    @MainActor func testHomeConnectionShortcutReturnsToBraceletControls() {
        continueAfterFailure = false
        let app = launch()
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["device-details"].tap()
        XCTAssertTrue(app.navigationBars["Device details"].waitForExistence(timeout: 3))
        app.tabBars.buttons["Home"].tap()
        app.buttons["home-connect"].tap()
        XCTAssertTrue(app.buttons["scan-button"].waitForExistence(timeout: 3))
        app.buttons["find-signal"].tap()
        XCTAssertTrue(app.navigationBars["Find signal"].waitForExistence(timeout: 3))
        app.tabBars.buttons["Home"].tap()
        app.buttons["home-connect"].tap()
        XCTAssertTrue(app.buttons["scan-button"].waitForExistence(timeout: 3))
    }

    @MainActor func testManualRefreshUpdatesSavedSyncTime() throws {
        continueAfterFailure = false
        let app = launch(); connect(app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout: 5))
        let original = try XCTUnwrap(app.staticTexts["last-sync"].value as? String)
        XCTAssertFalse(original.isEmpty)
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["sync-button"].tap()
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout: 5))
        let refreshed = try XCTUnwrap(app.staticTexts["last-sync"].value as? String)
        XCTAssertNotEqual(refreshed, original)
        app.buttons["event-history"].tap()
        XCTAssertEqual(app.cells.containing(.staticText, identifier: "Doorbell").count, 1)
        XCTAssertEqual(app.cells.containing(.staticText, identifier: "Sound detected").count, 2)
        app.tabBars.buttons["Home"].tap()
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["last-sync"].value as? String, refreshed)
        capture(app, "Saved sync time after relaunch")
        app.tabBars.buttons["History"].tap()
        capture(app, "History tab")
    }

    @MainActor func testConflictingSavedIdentityDisconnectsAndPreservesHistory() {
        continueAfterFailure=false
        let app=launch("conflicting-events"); connect(app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout:5))
        let savedTime = app.staticTexts["last-sync"].value as? String
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["sync-button"].tap()
        XCTAssertTrue(app.staticTexts["Not connected"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["The bracelet returned invalid sync data. Reconnect to try again."].exists)
        app.tabBars.buttons["Home"].tap()
        XCTAssertEqual(app.staticTexts["last-sync"].value as? String, savedTime)
        XCTAssertTrue(app.staticTexts["Doorbell"].exists)
        XCTAssertFalse(app.staticTexts["Fire alarm"].exists)
    }

}
