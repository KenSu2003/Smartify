import Foundation
import Testing
@testable import SmartifyCore

// check_protocol.py compares version 2 with the current firmware's output.
// Version 1 retains the previous firmware's packets for compatibility.
@Test(arguments: ["phone-link-v1", "phone-link-v2"])
func phoneInteroperatesWithFirmwareCodecs(fixtureName: String) throws {
    let url = try #require(Bundle.module.url(forResource: fixtureName, withExtension: "json", subdirectory: "Fixtures"))
    let fixture = try JSONDecoder().decode([String:String].self, from: Data(contentsOf: url))
    func bytes(_ key: String) throws -> Data {
        let text = try #require(fixture[key])
        #expect(text.count == 40)
        var data = Data()
        var index = text.startIndex
        while index < text.endIndex {
            let end = text.index(index, offsetBy: 2)
            data.append(try #require(UInt8(text[index..<end], radix: 16)))
            index = end
        }
        return data
    }
    let device = try DeviceInfo.decode(bytes("deviceInfo"))
    #expect(device.canPreview)
    #expect(!device.concurrentAlerts)
    var transaction = PreviewTransaction()
    let outgoing = try transaction.begin(requestID: 42, device: device, now: 0)
    #expect(outgoing == (try bytes("command")))
    let accepted = transaction.receive(try CommandResult.decode(bytes("accepted")), now: 0.1)
    #expect(accepted)
    #expect(transaction.outcome == .accepted)
    let duplicate = transaction.receive(try CommandResult.decode(bytes("duplicate")), now: 0.2)
    #expect(!duplicate)
    _ = try transaction.begin(requestID: 43, device: device, now: 0.2)
    let busy = transaction.receive(try CommandResult.decode(bytes("busy")), now: 0.3)
    #expect(busy)
    #expect(transaction.outcome == .rejected(.busy))
    if device.patternVersion == 2 {
        for (pattern, id, key) in [(VibrationPattern.slow, UInt32(44), "slow"), (.fast, 45, "fast")] {
            let command = try transaction.begin(requestID: id, device: device, now: 1, pattern: pattern)
            #expect(command == (try bytes(key + "Command")))
            let matched = transaction.receive(try CommandResult.decode(bytes(key + "Accepted")), now: 1.1)
            #expect(matched)
            #expect(transaction.outcome == .accepted)
        }
    }
    let disconnected = try DeviceInfo.decode(bytes("afterDisconnect"))
    #expect(disconnected.mode == .recovering)
    #expect(!disconnected.canPreview)
}
