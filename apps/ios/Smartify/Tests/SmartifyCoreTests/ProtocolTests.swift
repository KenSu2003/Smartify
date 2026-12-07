import Foundation
import Testing
@testable import SmartifyCore

private let infoBytes: [UInt8] = [1,3,0x78,0x56,0x34,0x12, 1,2,3,4,5,6,7,8, 2,0,1,2,0,0]
private func info() throws -> DeviceInfo { try DeviceInfo.decode(Data(infoBytes)) }
private func result(_ id: UInt32 = 42, status: UInt8 = 0, operation: UInt8 = 4) throws -> CommandResult {
    try CommandResult.decode(Data([1,operation,UInt8(id & 255),UInt8((id >> 8) & 255),0,0,status,0,0,0,0,0,0,0,0,0,0,0,0,0]))
}

@Test func deviceInfoUsesTheDocumentedLittleEndianLayout() throws {
    let d=try info()
    #expect(d.sourceID == 0x12345678)
    #expect(d.bootSession == 0x0807060504030201)
    #expect(d.patternVersion == 1)
    #expect(d.canPreview)
    #expect(d.sourceLabel == "12345678")
}

@Test func malformedAndNonBraceletDevicesCannotBecomeReady() {
    for index in [0,1,16,17,18,19] {
        var bytes=infoBytes;bytes[index]=255
        #expect(throws: ProtocolError.self) { try DeviceInfo.decode(Data(bytes)) }
    }
    for n in [0,1,19,21] { #expect(throws: ProtocolError.self) { try DeviceInfo.decode(Data(repeating:0,count:n)) } }
    var bytes=infoBytes;bytes[2...5]=[0,0,0,0]
    #expect(throws: ProtocolError.self) { try DeviceInfo.decode(Data(bytes)) }
}

@Test func defaultPreviewUsesValueTwoWithoutChangingConfiguration() throws {
    var t=PreviewTransaction()
    let bytes=try t.begin(requestID:42,device:info(),now:10)
    #expect(Array(bytes) == [1,4,42,0,0,0,0,0,0,0,2,0,0,0,0,0,0,0,0,0])
    #expect(throws: ProtocolError.self) { try t.begin(requestID:43,device:info(),now:10) }
    t.writeAcknowledged()
    #expect(t.isPending)
    #expect(t.outcome == .waiting)
}

@Test func versionTwoEncodesAllThreePatterns() throws {
    var bytes = infoBytes; bytes[16] = 2
    let device = try DeviceInfo.decode(Data(bytes))
    #expect(device.patternVersion == 2)
    for pattern in VibrationPattern.allCases {
        var transaction = PreviewTransaction()
        let packet = try transaction.begin(requestID: 42, device: device, now: 0, pattern: pattern)
        #expect(packet.count == 20)
        #expect(packet[10] == pattern.rawValue)
        #expect(packet[11...19].allSatisfy { $0 == 0 })
    }
}

@Test func versionThreeEncodesDistinctAlertPreviewsWithoutChangingTheWireLayout() throws {
    var bytes = infoBytes; bytes[16] = 3
    let device = try DeviceInfo.decode(Data(bytes))
    #expect(device.patternVersion == 3)
    for (pattern, value) in [(VibrationPattern.slow, UInt8(1)), (.medium, 2), (.fast, 3)] {
        var transaction = PreviewTransaction()
        let packet = try transaction.begin(requestID: 42, device: device, now: 0, pattern: pattern)
        #expect(Array(packet) == [1,4,42,0,0,0,0,0,0,0,value,0,0,0,0,0,0,0,0,0])
        let accepted = transaction.receive(try result(), now: 0.1)
        #expect(accepted)
        #expect(transaction.outcome == .accepted)
    }
}

@Test func versionThreeWakePreviewUsesTheAlarmCommand() throws {
    var bytes = infoBytes; bytes[16] = 3
    var transaction = PreviewTransaction()
    let packet = try transaction.begin(requestID: 42, device: DeviceInfo.decode(Data(bytes)), now: 0, alarm: true)
    #expect(Array(packet) == [1,7,42,0,0,0,0,0,0,0,2,0,0,0,0,0,0,0,0,0])
    let unrelatedPreview = transaction.receive(try result(), now: 0.1)
    #expect(!unrelatedPreview)
    let accepted = transaction.receive(try result(operation: 7), now: 0.2)
    #expect(accepted)
    #expect(transaction.outcome == .accepted)
}

@Test(arguments: [UInt8(0), 4, 255])
func unknownPatternVersionsCannotBecomeReady(version: UInt8) {
    var bytes = infoBytes; bytes[16] = version
    #expect(throws: ProtocolError.unsupportedPattern) { try DeviceInfo.decode(Data(bytes)) }
}

@Test func legacyFirmwareOnlyAcceptsTheOriginalPreviewValue() throws {
    var transaction = PreviewTransaction()
    for pattern in [VibrationPattern.slow, .fast] {
        #expect(throws: ProtocolError.unsupportedPattern) {
            try transaction.begin(requestID: 42, device: info(), now: 0, pattern: pattern)
        }
        #expect(!transaction.isPending)
    }
    let packet = try transaction.begin(requestID: 42, device: info(), now: 0)
    #expect(packet[10] == 2)
}

@Test func resultMustMatchThePendingRequestAndMustArriveBeforeDeadline() throws {
    var t=PreviewTransaction();_ = try t.begin(requestID:42,device:info(),now:10)
    let wrongID = t.receive(try result(43),now:11); #expect(!wrongID)
    let wrongOperation = t.receive(try result(42,operation:2),now:11); #expect(!wrongOperation)
    let accepted = t.receive(try result(),now:12); #expect(accepted)
    #expect(t.outcome == .accepted)
    let duplicate = t.receive(try result(),now:12.1); #expect(!duplicate)
    _ = try t.begin(requestID:44,device:info(),now:20)
    let late = t.receive(try result(44),now:23); #expect(!late)
    #expect(t.outcome == .unconfirmed)
}

@Test func disconnectionAndTimeoutNeverReplayOrConfirmAnOldCommand() throws {
    var t=PreviewTransaction();_ = try t.begin(requestID:42,device:info(),now:0)
    t.disconnect();#expect(t.outcome == .unconfirmed)
    let stale = t.receive(try result(),now:1); #expect(!stale)
    _ = try t.begin(requestID:43,device:info(),now:5)
    let early = t.expire(now:7.9); #expect(!early)
    let expired = t.expire(now:8); #expect(expired); #expect(!t.isPending)
}

@Test func busyAndUnsupportedCapabilitiesStayExplicit() throws {
    var t=PreviewTransaction();_ = try t.begin(requestID:42,device:info(),now:0)
    let rejected = t.receive(try result(status:3),now:1); #expect(rejected); #expect(t.outcome == .rejected(.busy))
    var bytes=infoBytes;bytes[14]=0
    #expect(throws: ProtocolError.self) { try t.begin(requestID:43,device:DeviceInfo.decode(Data(bytes)),now:2) }
    bytes=infoBytes;bytes[17]=1
    #expect(throws: ProtocolError.self) { try t.begin(requestID:43,device:DeviceInfo.decode(Data(bytes)),now:2) }
}

@Test func invalidResultsCannotBeAccepted() {
    for bytes in [[UInt8](repeating:0,count:19), [1,4,42,0,0,0,255,0,0,0,0,0,0,0,0,0,0,0,0,0], [1,4,42,0,0,0,0,2,0,0,0,0,0,0,0,0,0,0,0,0]] {
        #expect(throws: ProtocolError.self) { try CommandResult.decode(Data(bytes)) }
    }
}
