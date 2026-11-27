import XCTest
@testable import SmartifyCore

final class PhoneNotificationTests: XCTestCase {
    func testStatusAndControl() throws {
        var bytes: [UInt8] = [1,3,1,1,2,0,0,0,7,0,0,0,0,0,0,0,0,0,0,0]
        let status = try PhoneNotificationStatus.decode(Data(bytes))
        XCTAssertTrue(status.enabled)
        XCTAssertEqual(status.state, .ready)
        XCTAssertEqual(status.accepted, 2)
        XCTAssertEqual(status.suppressed, 7)
        XCTAssertEqual(PhoneNotificationStatus.control(true), Data([1,1] + [UInt8](repeating:0,count:18)))
        bytes[12] = 1
        XCTAssertThrowsError(try PhoneNotificationStatus.decode(Data(bytes)))
        bytes[12] = 0; bytes[3] = 0
        XCTAssertThrowsError(try PhoneNotificationStatus.decode(Data(bytes)))
        bytes[3] = 1; bytes[2] = 0
        XCTAssertThrowsError(try PhoneNotificationStatus.decode(Data(bytes)))
        XCTAssertThrowsError(try PhoneNotificationStatus.decode(Data(bytes.dropLast())))
    }
    func testPhoneModeCapabilities() throws {
        let bytes: [UInt8] = [1,3,1,0,0,0,1,0,0,0,0,0,0,0,6,0,2,4,0,0]
        let info = try DeviceInfo.decode(Data(bytes))
        XCTAssertTrue(info.canPreview)
        XCTAssertTrue(info.supportsPhoneNotifications)
        XCTAssertFalse(info.concurrentAlerts)
    }
}
