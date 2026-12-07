import XCTest

final class SmartifyUITests: XCTestCase {
    @MainActor func testBraceletAlarmSaveReconnectAndCancel() {
        continueAfterFailure=false
        let app=launch(); connect(app)
        app.tabBars.buttons["Alarms"].tap()
        let edit=app.buttons["bracelet-alarm-edit"]
        XCTAssertTrue(edit.waitForExistence(timeout:5))
        let enabled=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:edit)
        wait(for:[enabled],timeout:5)
        edit.tap(); app.buttons["save-bracelet-alarm"].tap()
        XCTAssertTrue(app.staticTexts["Saved on bracelet"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["bracelet-alarm-time"].exists)
        capture(app,"Bracelet alarm saved")
        app.tabBars.buttons["Bracelet"].tap(); app.buttons["disconnect"].tap()
        app.tabBars.buttons["Alarms"].tap()
        XCTAssertTrue(app.staticTexts["saved-bracelet-alarm-time"].exists)
        connect(app); app.tabBars.buttons["Alarms"].tap()
        XCTAssertTrue(app.staticTexts["bracelet-alarm-time"].waitForExistence(timeout:5))
        let cancel=app.buttons["cancel-bracelet-alarm"]
        wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:cancel)],timeout:5)
        cancel.tap()
        XCTAssertTrue(app.staticTexts["Alarm canceled"].waitForExistence(timeout:5))
        XCTAssertFalse(app.staticTexts["bracelet-alarm-time"].exists)
    }
    @MainActor func testBraceletAlarmStorageFailureStaysInEditor() {
        continueAfterFailure=false
        let app=launch("wake-storage"); connect(app)
        app.tabBars.buttons["Alarms"].tap()
        let edit=app.buttons["bracelet-alarm-edit"]
        wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:edit)],timeout:5)
        edit.tap(); app.buttons["save-bracelet-alarm"].tap()
        XCTAssertTrue(app.staticTexts["Couldn’t save the bracelet alarm. Try again."].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["save-bracelet-alarm"].exists)
        XCTAssertFalse(app.staticTexts["Saved on bracelet"].exists)
        capture(app,"Bracelet alarm storage error")
    }

    @MainActor func testPrototypeConnectsAndSendsVibrationWithoutEventSync() {
        continueAfterFailure=false
        let app=launch("prototype")
        connect(app)
        XCTAssertFalse(app.staticTexts["device-last-sync"].exists)
        XCTAssertFalse(app.buttons["sync-button"].exists)
        XCTAssertTrue(app.buttons["test-vibration"].isEnabled)
        app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Request sent"].waitForExistence(timeout:4))
        capture(app,"Prototype vibration sent")
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Event sync unavailable."].waitForExistence(timeout:3))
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
    @MainActor private func launch(_ scenario: String = "normal", large: Bool = false, developer: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--simulate-bracelet", "--scenario", scenario]
        if scenario == "live-events" { app.launchArguments += ["--test-session", UUID().uuidString] }
        if developer { app.launchArguments += ["--developer-tools"] }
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
    @MainActor private func createTestAlarm(_ app:XCUIApplication)->XCUIElement {
        let rows=app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","alarm-edit-"))
        let existing=Set(rows.allElementsBoundByIndex.map(\.identifier))
        reveal(app.buttons["test-alarm"],in:app)
        app.buttons["test-alarm"].tap(); allowSystemPermission()
        let added=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            rows.allElementsBoundByIndex.contains { !existing.contains($0.identifier) }
        },object:app)
        wait(for:[added],timeout:5)
        guard let row=rows.allElementsBoundByIndex.first(where:{ !existing.contains($0.identifier) }) else {
            XCTFail("The test alarm was not created.")
            return app.buttons["missing-test-alarm"]
        }
        return app.buttons[row.identifier]
    }
    @MainActor func testAlarmSaveDisablePersistAndDelete() {
        continueAfterFailure = false
        let app = launch()
        let testLabel = "QA " + UUID().uuidString.prefix(8)
        app.tabBars.buttons["Alarms"].tap()
        app.buttons["add-alarm"].tap()
        let label = app.textFields["alarm-label"]
        label.tap()
        label.press(forDuration: 1)
        if app.menuItems["Select All"].waitForExistence(timeout: 1) { app.menuItems["Select All"].tap() }
        label.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + testLabel)
        app.buttons["save-alarm"].tap()
        allowSystemPermission()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "alarm-edit-", testLabel)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        capture(app, "Alarms")
        row.tap()
        app.buttons["save-alarm"].tap()
        XCTAssertTrue(app.navigationBars["Alarms"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches.matching(NSPredicate(format: "label CONTAINS %@", testLabel)).firstMatch.value as? String, "1")
        row.tap()
        label.tap()
        label.press(forDuration:1)
        if app.menuItems["Select All"].waitForExistence(timeout:1) { app.menuItems["Select All"].tap() }
        label.typeText(String(repeating:XCUIKeyboardKey.delete.rawValue,count:40)+testLabel+" updated")
        app.buttons["save-alarm"].tap()
        let updated=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label CONTAINS %@",testLabel+" updated"),object:row)
        wait(for:[updated],timeout:5)
        let toggle = app.switches.matching(NSPredicate(format: "label CONTAINS %@", testLabel)).firstMatch
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.tap()
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"), object: toggle)
        wait(for: [disabled], timeout: 4)
        app.terminate(); app.launch()
        if app.buttons["welcome-start"].waitForExistence(timeout:1) { app.buttons["welcome-start"].tap() }
        app.tabBars.buttons["Alarms"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertTrue(row.label.contains(testLabel+" updated"))
        XCTAssertEqual(toggle.value as? String, "0")
        row.tap()
        app.swipeUp()
        app.buttons["delete-alarm"].tap()
        XCTAssertTrue(app.navigationBars["Alarms"].waitForExistence(timeout: 3))
        XCTAssertFalse(row.exists)
    }
    @MainActor func testPhoneAlarmWaitsForEventSync() {
        continueAfterFailure = false
        let app = launch("alarm-during-sync")
        connect(app)
        let sync = app.buttons["sync-button"]
        let available = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: sync)
        wait(for: [available], timeout: 6)
        sync.tap()
        XCTAssertEqual(sync.value as? String, "In progress")
        app.tabBars.buttons["Alarms"].tap()
        let row = createTestAlarm(app)
        XCTAssertTrue(app.staticTexts["Waiting to vibrate…"].waitForExistence(timeout: 14), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Demo vibration requested."].waitForExistence(timeout: 22), app.debugDescription)
        if app.buttons["Stop alarm"].exists { app.buttons["Stop alarm"].tap() }
        reveal(row, in: app)
        row.tap()
        app.swipeUp()
        app.buttons["delete-alarm"].tap()
        XCTAssertFalse(row.exists)
    }

    @MainActor func testScheduledAlarmRequestsVibrationAndStops() {
        continueAfterFailure = false
        let app = launch()
        connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Alarms"].tap()
        let row=createTestAlarm(app)
        reveal(app.staticTexts["Demo vibration requested."],in:app)
        XCTAssertTrue(app.staticTexts["Demo vibration requested."].waitForExistence(timeout: 15), app.debugDescription)
        capture(app, "Alarm vibration requested")
        if app.buttons["Stop alarm"].exists { app.buttons["Stop alarm"].tap() }
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        reveal(row,in:app); row.tap(); app.swipeUp(); app.buttons["delete-alarm"].tap()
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
        reveal(app.buttons["notification-vibration"],in:app)
        app.buttons["notification-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Demo request accepted"].waitForExistence(timeout: 5))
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
        if app.buttons["welcome-start"].waitForExistence(timeout:1) { app.buttons["welcome-start"].tap() }
        XCTAssertEqual(toggle.value as? String,"1")
        XCTAssertEqual(app.staticTexts["phone-alerts-status"].label,"Phone alerts ready")
        toggle.coordinate(withNormalizedOffset:CGVector(dx:0.93,dy:0.5)).tap()
        let off=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Off"),object:app.staticTexts["phone-alerts-status"])
        wait(for:[off],timeout:5)
        XCUIDevice.shared.press(.home); app.activate()
        if app.buttons["welcome-start"].waitForExistence(timeout:1) { app.buttons["welcome-start"].tap() }
        wait(for:[XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Off"),object:app.staticTexts["phone-alerts-status"])],timeout:5)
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
        for _ in 0..<8 {
            if app.buttons["notification-vibration"].isHittable { break }
            app.swipeUp()
        }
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
    @MainActor private func openBraceletSettings(_ app:XCUIApplication) {
        app.tabBars.buttons["Home"].tap(); app.buttons["settings"].tap()
        app.buttons["bracelet-alert-settings"].tap()
        XCTAssertTrue(app.navigationBars["Bracelet alerts"].waitForExistence(timeout:3))
    }
    @MainActor private func reveal(_ element:XCUIElement,in app:XCUIApplication) {
        for _ in 0..<16 {
            if !element.exists { app.swipeUp(); continue }
            let top=app.navigationBars.firstMatch.frame.maxY+12
            let status=app.staticTexts["alert-settings-status"]
            let bottom=status.exists ? status.frame.minY-12 : app.frame.maxY-80
            let frame=element.frame
            if element.isHittable, frame.minY >= top, frame.maxY <= bottom { return }
            if frame.minY < top { app.swipeDown() } else { app.swipeUp() }
        }
        XCTFail("The control did not scroll fully into view: \(element.identifier)")
    }
    @MainActor private func toggleSwitch(_ control:XCUIElement) {
        let expected=control.value as? String == "1" ? "0":"1"
        control.coordinate(withNormalizedOffset:CGVector(dx:0.93,dy:0.5)).tap()
        let changed=XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@",expected),object:control)
        wait(for:[changed],timeout:4)
    }
    @MainActor private func closeBraceletSettings(_ app:XCUIApplication) {
        app.navigationBars["Bracelet alerts"].buttons["Settings"].tap()
        app.buttons["Done"].tap()
    }
    @MainActor private func waitForSavedSettings(_ app:XCUIApplication) {
        let saved=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label == %@","Saved"),object:app.staticTexts["alert-settings-status"])
        wait(for:[saved],timeout:8)
    }
    @MainActor func testBraceletAppChoicesPersistAndSyncOfflineEdits() {
        continueAfterFailure=false
        let app=launch(); connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout:5))
        openBraceletSettings(app); waitForSavedSettings(app)
        let calls=app.switches["incoming-calls-toggle"]
        let messages=app.switches["app-alert-com.apple.MobileSMS"]
        XCTAssertTrue(calls.isEnabled)
        XCTAssertEqual(app.switches["phone-alerts-toggle"].value as? String,"0")
        if calls.value as? String == "1" { toggleSwitch(calls); waitForSavedSettings(app) }
        XCTAssertEqual(calls.value as? String,"0")
        reveal(messages,in:app)
        if messages.value as? String == "1" { toggleSwitch(messages); waitForSavedSettings(app) }
        XCTAssertEqual(messages.value as? String,"0")
        capture(app,"Bracelet app choices")
        closeBraceletSettings(app); app.tabBars.buttons["Bracelet"].tap(); app.buttons["disconnect"].tap()
        openBraceletSettings(app)
        toggleSwitch(calls)
        XCTAssertEqual(calls.value as? String,"1")
        XCTAssertEqual(app.staticTexts["alert-settings-status"].label,"Waiting for bracelet")
        app.terminate(); app.launch()
        if app.buttons["welcome-start"].waitForExistence(timeout:1) { app.buttons["welcome-start"].tap() }
        openBraceletSettings(app)
        XCTAssertEqual(calls.value as? String,"1")
        reveal(messages,in:app)
        XCTAssertEqual(messages.value as? String,"0")
        XCTAssertEqual(app.staticTexts["alert-settings-status"].label,"Waiting for bracelet")
        capture(app,"Offline bracelet choices")
        closeBraceletSettings(app); connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout:5))
        openBraceletSettings(app); waitForSavedSettings(app)
        XCTAssertEqual(calls.value as? String,"1")
        reveal(messages,in:app)
        XCTAssertEqual(messages.value as? String,"0")
        toggleSwitch(messages); waitForSavedSettings(app)
    }
    @MainActor func testBraceletSettingsPrototypeAndLargeText() {
        continueAfterFailure=false
        var app=launch("prototype"); connect(app); openBraceletSettings(app)
        XCTAssertFalse(app.switches["incoming-calls-toggle"].isEnabled)
        XCTAssertEqual(app.staticTexts["alert-settings-status"].label,"Firmware update required")
        capture(app,"Prototype notification settings")
        app.terminate(); app=launch(large:true); connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout:5))
        openBraceletSettings(app)
        capture(app,"Bracelet alerts large text")
        for _ in 0..<8 {
            if app.switches["app-alert-com.apple.MobileSMS"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.switches["app-alert-com.apple.MobileSMS"].isHittable)
        capture(app,"App choices large text")
    }
    @MainActor func testAllAlertSourcesPersistAndMutedAlarmSkipsBraceletVibration() {
        continueAfterFailure=false
        let app=launch(); connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout:5))
        openBraceletSettings(app); waitForSavedSettings(app)
        capture(app,"Bracelet alert controls")
        for id in ["source-alert-1","source-alert-2","source-alert-4","source-alert-8"] {
            let control=app.switches[id]; reveal(control,in:app)
            if control.value as? String == "1" { toggleSwitch(control); waitForSavedSettings(app) }
            XCTAssertEqual(control.value as? String,"0")
        }
        capture(app,"All bracelet source controls")
        closeBraceletSettings(app); app.tabBars.buttons["Bracelet"].tap(); app.buttons["disconnect"].tap()
        connect(app); openBraceletSettings(app); waitForSavedSettings(app)
        for id in ["source-alert-1","source-alert-2","source-alert-4","source-alert-8"] {
            let control=app.switches[id]; reveal(control,in:app); XCTAssertEqual(control.value as? String,"0")
        }
        closeBraceletSettings(app); app.tabBars.buttons["Alarms"].tap()
        let row=createTestAlarm(app)
        reveal(app.staticTexts["Bracelet alarm vibration is off."],in:app)
        XCTAssertTrue(app.staticTexts["Bracelet alarm vibration is off."].waitForExistence(timeout:15))
        capture(app,"Muted bracelet alarm")
        if app.buttons["Stop alarm"].exists { app.buttons["Stop alarm"].tap() }
        reveal(row,in:app); row.tap(); app.swipeUp(); app.buttons["delete-alarm"].tap()
        openBraceletSettings(app)
        for id in ["source-alert-1","source-alert-2","source-alert-4","source-alert-8"] {
            let control=app.switches[id]; reveal(control,in:app)
            toggleSwitch(control); waitForSavedSettings(app)
            XCTAssertEqual(control.value as? String,"1")
        }
    }

    @MainActor func testLegacyBraceletKeepsOfflineAlertControlsUnavailable() {
        continueAfterFailure=false
        let app=launch("legacy"); connect(app)
        app.buttons["disconnect"].tap(); openBraceletSettings(app)
        XCTAssertFalse(app.switches["incoming-calls-toggle"].isEnabled)
        XCTAssertEqual(app.staticTexts["alert-settings-status"].label,"Firmware update required")
    }

    @MainActor func testBraceletSettingsSaveFailureKeepsChoicePending() {
        continueAfterFailure=false
        let app=launch("settings-storage"); connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout:5))
        openBraceletSettings(app)
        let calls=app.switches["incoming-calls-toggle"]
        let enabled=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:calls)
        wait(for:[enabled],timeout:5)
        let desired=calls.value as? String == "1" ? "0":"1"
        toggleSwitch(calls)
        XCTAssertTrue(app.buttons["retry-alert-settings"].waitForExistence(timeout:5))
        XCTAssertEqual(calls.value as? String,desired)
        XCTAssertEqual(app.staticTexts["alert-settings-status"].label,"Couldn't save. Try again.")
        capture(app,"Bracelet settings save failure")
        closeBraceletSettings(app); app.tabBars.buttons["Bracelet"].tap()
        app.buttons["sync-button"].tap()
        openBraceletSettings(app)
        XCTAssertTrue(app.buttons["retry-alert-settings"].waitForExistence(timeout:5))
        XCTAssertTrue(calls.isEnabled)
    }

    @MainActor func testWelcomeCanBeReplayedWithoutResettingApp() {
        continueAfterFailure = false
        let app = launch()
        app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["replay-welcome"].waitForExistence(timeout: 3))
        app.buttons["replay-welcome"].tap()
        XCTAssertTrue(app.staticTexts["Ken Su"].waitForExistence(timeout: 3))
        capture(app, "Welcome")
        app.buttons["welcome-start"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["home-connect"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["welcome-start"].waitForNonExistence(timeout: 5))
    }

    @MainActor func testWelcomeAutomaticallyDismissesOnEveryColdLaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--simulate-bracelet", "-welcomeSeen", "NO"]
        for _ in 0..<2 {
            app.launch()
            XCTAssertTrue(app.buttons["home-connect"].waitForExistence(timeout: 4))
            XCTAssertTrue(app.buttons["welcome-start"].waitForNonExistence(timeout: 5))
            app.terminate()
        }
    }

    @MainActor func testWelcomeBackgroundReturnPreservesTabAndSettingsSheet() {
        continueAfterFailure = false
        let app = launch()
        app.tabBars.buttons["History"].tap()
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["welcome-start"].waitForExistence(timeout: 1))
        app.buttons["welcome-start"].tap()
        XCTAssertTrue(app.tabBars.buttons["History"].isSelected)
        app.tabBars.buttons["Home"].tap()
        app.buttons["settings"].tap()
        app.buttons["notification-settings"].tap()
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["welcome-start"].waitForExistence(timeout: 1))
        app.buttons["welcome-start"].tap()
        XCTAssertTrue(app.navigationBars["Notifications"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["test-notification"].isHittable)
    }

    @MainActor func testWelcomeDoesNotReplayAfterNotificationPermission() {
        continueAfterFailure = false
        let app = launch()
        app.buttons["settings"].tap()
        app.buttons["notification-settings"].tap()
        app.buttons["test-notification"].tap()
        allowSystemPermission()
        XCTAssertTrue(app.staticTexts["Test notification in 5 seconds."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["welcome-start"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Notifications"].exists)
    }

    @MainActor func testWelcomeNotificationTapFromBackgroundOpensHistory() {
        continueAfterFailure = false
        let app = launch()
        app.buttons["settings"].tap()
        app.buttons["notification-settings"].tap()
        app.buttons["test-notification"].tap()
        allowSystemPermission()
        XCTAssertTrue(app.staticTexts["Test notification in 5 seconds."].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard").staticTexts["Smartify · Test notification"]
        XCTAssertTrue(banner.waitForExistence(timeout: 8))
        banner.tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["History"].isSelected)
        XCTAssertFalse(app.navigationBars["Notifications"].exists)
        XCTAssertTrue(app.buttons["welcome-start"].waitForNonExistence(timeout: 5))
    }

    @MainActor func testWelcomePreservesAnOpenAlarmEditor() {
        continueAfterFailure = false
        let app = launch()
        app.tabBars.buttons["Alarms"].tap()
        app.buttons["add-alarm"].tap()
        let label = app.textFields["alarm-label"]
        let original = label.value as? String
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["welcome-start"].waitForExistence(timeout: 1))
        app.buttons["welcome-start"].tap()
        XCTAssertTrue(label.waitForExistence(timeout: 3))
        XCTAssertEqual(label.value as? String, original)
        XCTAssertTrue(app.buttons["save-alarm"].isHittable)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.tabBars.buttons["Alarms"].isSelected)
    }

    @MainActor func testSignalDemoLeavesEventsAndConnectionUnchanged() {
        continueAfterFailure = false
        let app = launch("events", developer: true)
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
        let app = launch(large: true, developer: true)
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
        let app = launch("events", developer: true)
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
    @MainActor func testVoiceControlNamesAcrossTheMainFlow() {
        let app = launch()
        app.buttons["settings"].tap()
        app.buttons["voice-control-settings"].tap()
        XCTAssertTrue(app.navigationBars["Voice control"].exists)
        XCTAssertTrue(app.links["Voice Control setup"].exists)
        app.navigationBars["Voice control"].buttons["Settings"].tap()
        app.navigationBars["Settings"].buttons["Done"].tap()
        connect(app)
        XCTAssertEqual(app.buttons["sync-button"].label, "Sync now")
        XCTAssertTrue(app.buttons["Test vibration"].exists)
        app.tabBars.buttons["Alarms"].tap()
        app.buttons["add-alarm"].tap()
        XCTAssertTrue(app.buttons["Save"].exists)
        XCTAssertTrue(app.buttons["Cancel"].exists)
        XCTAssertTrue(app.textFields["alarm-label"].exists)
        capture(app, "Alarm controls with spoken names")
        app.buttons["Cancel"].tap()
    }

    @MainActor func testEverydayNavigationHidesDeveloperModel() {
        let app = launch()
        app.tabBars.buttons["Bracelet"].tap()
        app.buttons["device-details"].tap()
        XCTAssertFalse(app.buttons["Explore bracelet in 3D"].exists)
        XCTAssertTrue(app.buttons["device-alert-settings"].exists)
        capture(app, "Device details without model")
        app.tabBars.buttons["Home"].tap()
        app.buttons["settings"].tap()
        XCTAssertFalse(app.buttons["developer-explorer"].exists)
        capture(app, "Settings icons")
        app.buttons["bracelet-alert-settings"].tap()
        XCTAssertTrue(app.switches["source-alert-1"].exists)
        capture(app, "Alert icons")
    }

    @MainActor func testNormalLaunchHidesSimulationControls() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        if app.buttons["welcome-start"].waitForExistence(timeout: 1) { app.buttons["welcome-start"].tap() }
        app.buttons["settings"].tap()
        XCTAssertFalse(app.switches["simulation-toggle"].exists)
        XCTAssertFalse(app.buttons["developer-explorer"].exists)
        app.buttons["Done"].tap()
        app.tabBars.buttons["Bracelet"].tap()
        XCTAssertFalse(app.buttons["find-signal"].exists)
        XCTAssertFalse(app.buttons["test-vibration"].exists)
        XCTAssertTrue(app.buttons["scan-button"].exists)
    }

    @MainActor func testInsideModelDragKeepsPageInPlace() {
        continueAfterFailure = false
        let app = launch(developer: true)
        app.buttons["settings"].tap()
        app.buttons["developer-explorer"].tap()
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
        app.navigationBars["Explore bracelet"].buttons["Done"].tap()
        XCTAssertTrue(app.buttons["developer-explorer"].isHittable)
    }

    @MainActor func testInsideZoomAndPhotoComparison() {
        continueAfterFailure = false
        let app = launch(developer: true)
        app.buttons["settings"].tap()
        app.buttons["developer-explorer"].tap()
        XCTAssertTrue(app.webViews.switches["Inside"].waitForExistence(timeout: 5))
        app.webViews.switches["Inside"].tap()
        let canvas = app.webViews.images.containing(NSPredicate(format: "label BEGINSWITH %@", "Smoked-black concept bracelet")).firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let origin = canvas.frame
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
        app.navigationBars["Explore bracelet"].buttons["Done"].tap()
    }

    @MainActor func testConnectionInformationVibrationAndReconnect() {
        let app = launch()
        XCTAssertFalse(app.staticTexts["simulation-label"].exists)
        capture(app, "Home")
        app.tabBars.buttons["Bracelet"].tap(); capture(app,"Bracelet scan")
        connect(app)
        XCTAssertTrue(app.staticTexts["device-last-sync"].waitForExistence(timeout: 5))
        capture(app, "Bracelet controls")
        app.buttons["device-details"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "12345678")).firstMatch.exists)
        capture(app, "Device details")
        app.navigationBars.buttons["Bracelet"].tap()
        app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Demo request accepted"].waitForExistence(timeout: 4))
        app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["Demo request accepted"].waitForExistence(timeout: 4))
        capture(app, "Vibration accepted")
        app.buttons["disconnect"].tap()
        XCTAssertTrue(app.staticTexts["Not connected"].exists)
        connect(app)
        app.buttons["device-details"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "12345678")).firstMatch.exists)
    }
    @MainActor func testTimeoutIsUnconfirmedAndNeverAutomaticallyRetried() {
        let app = launch("timeout"); connect(app); app.buttons["test-vibration"].tap()
        XCTAssertTrue(app.staticTexts["No response. Check your bracelet."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["test-vibration"].isEnabled)
    }
    @MainActor func testBusyAndRadioOffAreActionable() {
        var app = launch("busy")
        connect(app)
        let preview = app.buttons["test-vibration"]
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: preview)], timeout: 8)
        preview.tap()
        XCTAssertTrue(app.staticTexts["Bracelet busy. Try again shortly."].waitForExistence(timeout: 4))
        app.terminate()
        app = launch("radio-off"); app.tabBars.buttons["Bracelet"].tap(); app.buttons["scan-button"].tap()
        XCTAssertTrue(app.staticTexts["Bluetooth unavailable"].exists)
        XCTAssertFalse(app.buttons["connect-candidate"].exists)
    }
    @MainActor func testLargeTextAndSimulationCannotLeakIntoRealMode() {
        let app = launch(large: true, developer: true)
        capture(app, "Home accessibility text")
        app.buttons["settings"].tap()
        let toggle = app.switches["simulation-toggle"]
        reveal(toggle, in: app)
        XCTAssertTrue(toggle.isHittable)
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
        XCTAssertTrue(app.staticTexts["Ken Su"].isHittable)
        XCTAssertTrue(app.buttons["welcome-start"].isHittable)
        capture(app, "Welcome credits accessibility text")
        app.buttons["welcome-start"].tap()
        for _ in 0..<4 {
            if toggle.isHittable && toggle.frame.minY > app.navigationBars["Settings"].frame.maxY { break }
            app.swipeDown()
        }
        XCTAssertGreaterThan(toggle.frame.minY, app.navigationBars["Settings"].frame.maxY)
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
        XCTAssertTrue(app.buttons["test-vibration"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["No response. Check your bracelet."].exists)
    }
    @MainActor func testNewEventAppearsWithoutManualSync() {
        let app = launch("live-events")
        connect(app)
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Fire alarm"].waitForExistence(timeout: 7))
        XCTAssertEqual(app.cells.containing(.staticText, identifier: "Fire alarm").count, 1)
    }

    @MainActor func testAutomaticEventSyncAndSavedHistoryAfterDisconnect() {
        let app=launch("events"); connect(app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Doorbell"].exists)
        XCTAssertTrue(app.staticTexts["last-sync"].exists)
        app.buttons["event-history"].tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Sound detected"].exists)
        XCTAssertFalse(app.staticTexts["simulation-label"].exists)
        capture(app,"Synced event history")
        app.tabBars.buttons["Bracelet"].tap(); app.buttons["disconnect"].tap()
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["Doorbell"].exists)
        XCTAssertTrue(app.staticTexts["last-sync"].exists)
        capture(app,"Saved events offline")
        app.terminate(); app.launch()
        if app.buttons["welcome-start"].waitForExistence(timeout:1) { app.buttons["welcome-start"].tap() }
        XCTAssertTrue(app.staticTexts["last-sync"].waitForExistence(timeout:4))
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
        let app = launch(developer: true)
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
        if app.buttons["welcome-start"].waitForExistence(timeout:1) { app.buttons["welcome-start"].tap() }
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
        XCTAssertTrue(app.staticTexts["Couldn’t read events. Reconnect."].exists)
        app.tabBars.buttons["Home"].tap()
        XCTAssertEqual(app.staticTexts["last-sync"].value as? String, savedTime)
        XCTAssertTrue(app.staticTexts["Doorbell"].exists)
        XCTAssertFalse(app.staticTexts["Fire alarm"].exists)
    }

}
