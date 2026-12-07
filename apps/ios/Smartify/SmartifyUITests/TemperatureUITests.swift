import XCTest
final class TemperatureUITests: XCTestCase {
    @MainActor private func revealSensorControl(_ control: XCUIElement, in app: XCUIApplication, towardTop: Bool = false) {
        let top = app.navigationBars["Sensor temperature"].frame.maxY
        let bottom = app.buttons["temperature-save"].frame.minY
        let list = app.collectionViews.containing(.textField, identifier: "temperature-value").firstMatch
        let upper = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let lower = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        for _ in 0..<6 {
            let frame = control.exists ? control.frame : nil
            if let frame, frame.minY >= top, frame.maxY <= bottom, control.isHittable { return }
            if frame.map({ $0.midY < top }) ?? towardTop {
                upper.press(forDuration: 0.1, thenDragTo: lower)
            } else {
                lower.press(forDuration: 0.1, thenDragTo: upper)
            }
        }
        XCTFail("Could not reveal \(control.identifier) at \(control.frame) between \(top) and \(bottom). \(app.debugDescription)")
    }
    @MainActor private func home(_ fixture:String)->XCUIApplication {
        continueAfterFailure=false
        let app=XCUIApplication();app.launchArguments=["--temperature-fixture",fixture];app.launch()
        if app.buttons["welcome-start"].waitForExistence(timeout:2) { app.buttons["welcome-start"].tap() }
        return app
    }
    @MainActor func testHeatAlertVisibleOnHomeAndSettings() {
        let app=home("heat")
        XCTAssertTrue(app.descendants(matching:.any)["temperature-alert-banner"].waitForExistence(timeout:5))
        let home=XCTAttachment(screenshot:app.screenshot());home.name="Heat alert — test data — Home";home.lifetime = .keepAlways;add(home)
        app.buttons["temperature-alert-banner"].tap()
        XCTAssertTrue(app.navigationBars["Sensor temperature"].waitForExistence(timeout:3))
        app.navigationBars["Sensor temperature"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
        app.buttons["temperature-alert-banner"].tap()
        XCTAssertTrue(app.navigationBars["Sensor temperature"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching:.any)["temperature-alert-banner"].waitForExistence(timeout:3))
        let settings=XCTAttachment(screenshot:app.screenshot());settings.name="Heat alert — test data — Settings";settings.lifetime = .keepAlways;add(settings)
        let preset = app.buttons["temperature-preset-handle"]
        revealSensorControl(preset, in: app)
        preset.tap()
        XCTAssertTrue(app.descendants(matching:.any)["temperature-alert-banner"].exists,"Draft changes cannot dismiss a sensor alert")
    }
    @MainActor func testActiveHeatBypassesWelcomeOnReturnAndBannerOpensFromHistory() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--temperature-fixture", "heat"]
        app.launch()
        let banner = app.buttons["temperature-alert-banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["welcome-start"].exists)
        app.buttons["event-history"].tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 3))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertFalse(app.buttons["welcome-start"].exists)
        let accessible=XCTNSPredicateExpectation(predicate:NSPredicate(format:"hittable == true"),object:banner)
        XCTAssertEqual(XCTWaiter.wait(for:[accessible],timeout:2),.completed)
        banner.tap()
        XCTAssertTrue(app.navigationBars["Sensor temperature"].waitForExistence(timeout: 3))
    }
    @MainActor func testHeatAlertClearsOnSensorClear() {
        let app=home("heat-clears")
        let alert=app.descendants(matching:.any)["temperature-alert-banner"]
        XCTAssertTrue(alert.waitForExistence(timeout:5))
        XCTAssertTrue(alert.waitForNonExistence(timeout:15))
        XCTAssertFalse(app.descendants(matching:.any)["temperature-signal-lost"].exists)
    }
    @MainActor func testLostHeatSignalShowsUncertainty() {
        let app=home("heat-lost")
        XCTAssertTrue(app.descendants(matching:.any)["temperature-alert-banner"].waitForExistence(timeout:5))
        let lost = app.buttons["temperature-signal-lost"]
        XCTAssertTrue(lost.waitForExistence(timeout:15))
        XCTAssertFalse(app.descendants(matching:.any)["temperature-alert-banner"].exists)
        lost.tap()
        XCTAssertTrue(app.navigationBars["Sensor temperature"].waitForExistence(timeout: 3))
    }
    @MainActor func testHeatNotificationOpensTemperature() {
        let app=home("heat")
        app.buttons["settings"].tap();XCTAssertTrue(app.buttons["notification-settings"].waitForExistence(timeout:5));app.buttons["notification-settings"].tap()
        let toggle=app.switches["temperature-notifications"]
        XCTAssertTrue(toggle.waitForExistence(timeout:3))
        toggle.switches.firstMatch.tap()
        let springboard=XCUIApplication(bundleIdentifier:"com.apple.springboard")
        if springboard.alerts.buttons["Allow"].waitForExistence(timeout:2) { springboard.alerts.buttons["Allow"].tap() }
        XCTAssertEqual(toggle.value as? String,"1")
        let banner=springboard.staticTexts["Test · Heat alert"]
        XCTAssertTrue(banner.waitForExistence(timeout:8))
        let notification=XCTAttachment(screenshot:app.screenshot());notification.name="Heat notification — test data";notification.lifetime = .keepAlways;add(notification)
        banner.tap()
        XCTAssertTrue(app.navigationBars["Sensor temperature"].waitForExistence(timeout:5))
        XCTAssertTrue(app.descendants(matching:.any)["temperature-alert-banner"].exists)
        app.navigationBars["Sensor temperature"].buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["notification-settings"].waitForExistence(timeout:3))
        XCTAssertFalse(app.navigationBars["Sensor temperature"].exists,"Back must stay on Settings")
    }
    @MainActor func open(_ fixture:String?="ready") -> XCUIApplication {
        continueAfterFailure=false
        let app=XCUIApplication()
        if let fixture { app.launchArguments=["--temperature-fixture",fixture] }
        app.launch()
        if app.buttons["welcome-start"].waitForExistence(timeout:2) { app.buttons["welcome-start"].tap() }
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout:5));app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["temperature-settings"].waitForExistence(timeout:3));app.buttons["temperature-settings"].tap()
        return app
    }
    @MainActor func testLiveCoolingClearsHeatWithoutTappingRefresh() {
        let app=open("temperature-stream")
        let reading=app.descendants(matching:.any)["temperature-reading"].firstMatch
        let banner=app.buttons["temperature-alert-banner"].firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout:2))
        XCTAssertTrue(reading.label.contains("61.0"))
        let cooled=NSPredicate(format:"label CONTAINS %@", "59.9")
        let updated=XCTNSPredicateExpectation(predicate:cooled,object:reading)
        XCTAssertEqual(XCTWaiter.wait(for:[updated],timeout:7),.completed)
        XCTAssertFalse(banner.exists)
    }
    @MainActor func testPresetSaveAndFahrenheit() {
        let app=open()
        XCTAssertTrue(app.staticTexts["Test data — no sensor connected"].exists)
        for id in ["handle","surface","kettle","iron"] { XCTAssertTrue(app.buttons["temperature-preset-"+id].exists) }
        let preset = app.buttons["temperature-preset-handle"]
        revealSensorControl(preset, in: app)
        preset.tap()
        XCTAssertEqual(app.textFields["temperature-value"].value as? String, "45.0")
        let fahrenheit = app.segmentedControls["temperature-unit"].buttons["°F"]
        revealSensorControl(fahrenheit, in: app, towardTop: true)
        fahrenheit.tap()
        XCTAssertEqual(app.textFields["temperature-value"].value as? String,"113.0")
        app.buttons["temperature-save"].tap()
        let status = app.staticTexts["temperature-status"]
        revealSensorControl(status, in: app, towardTop: true)
        XCTAssertEqual(status.label, "Test data — saved")
        let attachment=XCTAttachment(screenshot:app.screenshot());attachment.name="Temperature presets on iPhone 16";attachment.lifetime = .keepAlways;add(attachment)
    }
    @MainActor private func replaceThreshold(_ value: String, in app: XCUIApplication) {
        let field = app.textFields["temperature-value"]
        let characters = (field.value as? String)?.count ?? 0
        // Tap at the trailing edge of this right-aligned field to place the cursor after the number.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: characters) + value)
        XCTAssertEqual(field.value as? String, value)
    }

    @MainActor func testDemoThresholdsAndMaximumInFahrenheit() {
        let app = open("normal")
        let unit = app.segmentedControls["temperature-unit"].buttons["°F"]
        revealSensorControl(unit, in: app, towardTop: true)
        unit.tap()
        let save = app.buttons["temperature-save"]
        for degrees in ["300", "700", "716"] {
            if degrees == "716" {
                replaceThreshold("7161", in: app)
                XCTAssertFalse(save.isEnabled)
            }
            replaceThreshold(degrees, in: app)
            XCTAssertTrue(save.isEnabled)
            app.toolbars.buttons["Done"].tap()
            save.tap()
            let applied = app.staticTexts["temperature-applied"]
            revealSensorControl(applied, in: app, towardTop: true)
            let confirmed = NSPredicate(format: "label BEGINSWITH %@", "Saved: " + degrees + ".0")
            wait(for: [XCTNSPredicateExpectation(predicate: confirmed, object: applied)], timeout: 5)
        }
    }
    @MainActor func testFailureDoesNotConfirmSave() {
        let app=open("failure")
        let preset = app.buttons["temperature-preset-handle"]
        revealSensorControl(preset, in: app)
        preset.tap()
        app.buttons["temperature-save"].tap()
        let status = app.staticTexts["temperature-status"]
        revealSensorControl(status, in: app, towardTop: true)
        XCTAssertEqual(status.label, "Couldn’t check the save. Tap refresh.")
        XCTAssertFalse(app.staticTexts["Saved"].exists)
    }
    @MainActor func testNormalLaunchDoesNotInventHardware() {
        let app=open(nil)
        XCTAssertFalse(app.staticTexts["Test data — no sensor connected"].exists)
        XCTAssertFalse(app.buttons["temperature-save"].isEnabled)
        XCTAssertTrue(app.buttons["temperature-scan"].exists)
    }
}
