import Foundation
import Testing
@testable import SmartifyCore

private let wakeEpoch: UInt32 = 1_793_822_400
private func wakeStatus(id: UInt32 = 0, op: UInt8 = 0, flags: UInt8 = 9, revision: UInt32 = 0, alarm: UInt32 = 0, result: UInt8 = 0) -> Data {
    var b = [UInt8](repeating: 0, count: 20)
    b[0] = 1; b[1] = result; b[2] = op; b[3] = flags
    for (at, value) in [(4,id),(8,revision),(12,flags & 1 != 0 ? wakeEpoch : 0),(16,alarm)] {
        for i in 0..<4 { b[at+i] = UInt8(truncatingIfNeeded: value >> (8*i)) }
    }
    return Data(b)
}
@Test func wakeAlarmPacketsAreStrictAndMatchFirmware() throws {
    let status = try WakeAlarmStatus.decode(wakeStatus())
    #expect(status.clockValid && !status.scheduled && status.allowed)
    var tx = WakeAlarmTransaction()
    let data = try tx.begin(.set(Date(timeIntervalSince1970: Double(wakeEpoch+60))), status: status, now: 1)
    #expect(Array(data) == [1,2,1,0,0,0,0,0,0,0,252,142,235,106,0,0,0,0,0,0])
    #expect(throws: WakeAlarmError.self) { try WakeAlarmStatus.decode(Data(repeating: 0, count: 19)) }
    var invalid = wakeStatus(); invalid[3] = 0x80
    #expect(throws: WakeAlarmError.self) { try WakeAlarmStatus.decode(invalid) }
    #expect(throws: WakeAlarmError.self) { try WakeAlarmStatus.decode(wakeStatus(flags: 11)) }
    #expect(throws: WakeAlarmError.self) { try WakeAlarmStatus.decode(wakeStatus(id: 2, op: 0)) }
}
@Test func wakeAlarmNeedsWriteAcknowledgementAndMatchingReadback() throws {
    let status = try WakeAlarmStatus.decode(wakeStatus())
    var tx = WakeAlarmTransaction()
    _ = try tx.begin(.set(Date(timeIntervalSince1970: Double(wakeEpoch+60))), status: status, now: 1)
    #expect(try tx.receive(wakeStatus(id: 99,op: 2,flags: 11,revision: 1,alarm: wakeEpoch+60), now: 2) == nil)
    #expect(try tx.receive(wakeStatus(id: 1,op: 2,flags: 11,revision: 1,alarm: wakeEpoch+60), now: 2) == nil)
    #expect(tx.active)
    let saved = try tx.acknowledged(now: 2)
    #expect(saved?.alarmUTC == wakeEpoch+60 && !tx.active)
    _ = try tx.begin(.cancel, status: saved!, now: 3)
    #expect(try tx.acknowledged(now: 3) == nil)
    #expect(try tx.receive(wakeStatus(id: 1,op: 2,flags: 11,revision: 1,alarm: wakeEpoch+60), now: 3) == nil)
    let canceled = try tx.receive(wakeStatus(id: 2,op: 3,revision: 2), now: 4)
    #expect(canceled?.scheduled == false && !tx.active)
}
@Test func wakeAlarmRejectsFalseConfirmationAndExpires() throws {
    let status = try WakeAlarmStatus.decode(wakeStatus())
    var tx = WakeAlarmTransaction()
    _ = try tx.begin(.set(Date(timeIntervalSince1970: Double(wakeEpoch+60))), status: status, now: 0)
    _ = try tx.acknowledged(now: 1)
    #expect(throws: WakeAlarmError.self) { try tx.receive(wakeStatus(id: 1,op: 2,flags: 11,revision: 1,alarm: wakeEpoch+30), now: 2) }
    tx.cancel()
    _ = try tx.begin(.cancel, status: status, now: 3)
    #expect(throws: WakeAlarmError.self) { try tx.acknowledged(now: 8) }
    tx.cancel()
    let invalidClock = try WakeAlarmStatus.decode(wakeStatus(flags: 8))
    #expect(throws: WakeAlarmError.self) { try tx.begin(.set(Date()), status: invalidClock, now: 9) }
    _ = try tx.begin(.sync(Date(timeIntervalSince1970: Double(wakeEpoch))), status: invalidClock, now: 9)
    _ = try tx.acknowledged(now: 10)
    #expect(throws: WakeAlarmError.self) { try tx.receive(wakeStatus(id: 3,op: 1,result: 5), now: 10) }
}
