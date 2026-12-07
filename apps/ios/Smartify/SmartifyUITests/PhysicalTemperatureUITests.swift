import XCTest

// Run explicitly on the connected development iPhone. Never heats an object.
final class PhysicalTemperatureUITests:XCTestCase {
    @MainActor private func sensor() throws -> XCUIApplication {
        #if targetEnvironment(simulator)
        throw XCTSkip("Requires sensor FF0E0E13 and a physical iPhone")
        #else
        guard ProcessInfo.processInfo.environment["SMARTIFY_REAL_SENSOR_QA"]=="1" else { throw XCTSkip("Set TEST_RUNNER_SMARTIFY_REAL_SENSOR_QA=1 for the explicit hardware test") }
        continueAfterFailure=false
        let app=XCUIApplication()
        app.launchArguments=[]
        addUIInterruptionMonitor(withDescription:"Smartify Bluetooth pairing") { alert in
            if alert.buttons["Pair"].exists { alert.buttons["Pair"].tap();return true }
            if alert.buttons["Allow"].exists { alert.buttons["Allow"].tap();return true }
            return false
        }
        app.launch()
        if app.buttons["welcome-start"].waitForExistence(timeout:2) { app.buttons["welcome-start"].tap() }
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout:5));app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["temperature-settings"].waitForExistence(timeout:5))
        app.buttons["temperature-settings"].tap()
        XCTAssertTrue(app.buttons["temperature-scan"].waitForExistence(timeout:10))
        app.buttons["temperature-scan"].tap()
        let sensor=app.buttons["Sensor FF0E0E13"]
        XCTAssertTrue(sensor.waitForExistence(timeout:15))
        let enabled=XCTNSPredicateExpectation(predicate:NSPredicate(format:"enabled == true"),object:sensor)
        XCTAssertEqual(XCTWaiter.wait(for:[enabled],timeout:12),.completed)
        sensor.tap()
        let system=XCUIApplication(bundleIdentifier:"com.apple.springboard")
        if system.alerts.buttons["Pair"].waitForExistence(timeout:3) { system.alerts.buttons["Pair"].tap() }
        app.tap() // lets XCTest handle a pending system interruption
        XCTAssertTrue(app.staticTexts["temperature-applied"].waitForExistence(timeout:60))
        XCTAssertFalse(app.staticTexts["Test data — no sensor connected"].exists)
        return app
        #endif
    }
    @MainActor private func save(_ app:XCUIApplication,value:String) {
        app.swipeUp()
        let field=app.textFields["temperature-value"]
        XCTAssertTrue(field.waitForExistence(timeout:3));field.tap()
        field.press(forDuration:1.2)
        let selectAll=app.menuItems["Select All"]
        if selectAll.waitForExistence(timeout:2) { selectAll.tap() }
        else if app.buttons["Select All"].exists { app.buttons["Select All"].tap() }
        else { XCTFail("Could not select the whole threshold");return }
        field.typeText(value)
        XCTAssertEqual(field.value as? String,value)
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        XCTAssertTrue(app.buttons["temperature-save"].isEnabled)
        app.buttons["temperature-save"].tap();app.swipeDown()
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout:20))
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Real sensor saved on iPhone 16";shot.lifetime = .keepAlways;add(shot)
    }
    @MainActor func testSave65OnRealSensor() throws { let app=try sensor();save(app,value:"65.0") }
    @MainActor func testRead65AfterSensorRestartAndRestore60() throws {
        let app=try sensor();XCTAssertTrue(app.staticTexts["temperature-applied"].label.contains("65.0"));save(app,value:"60.0")
    }
    @MainActor func testTriggerRoomTemperatureAlertAt20() throws {
        guard ProcessInfo.processInfo.environment["SMARTIFY_REAL_ALERT_QA"]=="1" else { throw XCTSkip("Requires an observer and the separate real-alert test opt-in") }
        let app=try sensor()
        XCTAssertTrue(app.staticTexts["temperature-applied"].label.contains("60.0"))
        save(app,value:"20.0")
    }
    @MainActor func testRestore60AfterRoomTemperatureAlert() throws {
        guard ProcessInfo.processInfo.environment["SMARTIFY_REAL_ALERT_QA"]=="1" else { throw XCTSkip("Run after the explicit real-alert test") }
        let app=try sensor();save(app,value:"60.0")
    }
}
