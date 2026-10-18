import Foundation
import Testing
@testable import SmartifyCore

// The C++ emitter executes PhoneLink, and check_protocol.py verifies this fixture
// has not drifted. This exercises the actual firmware and phone wire boundaries.
@Test func phoneInteroperatesWithRealFirmwareCodec() throws {
    let url = try #require(Bundle.module.url(forResource: "phone-link-v1", withExtension: "json", subdirectory: "Fixtures"))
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
    let disconnected = try DeviceInfo.decode(bytes("afterDisconnect"))
    #expect(disconnected.mode == .recovering)
    #expect(!disconnected.canPreview)
}
