import XCTest
@testable import SmartifyCore
final class TemperatureTests: XCTestCase {
    func testHeatBroadcastsAreStrictAndExpireWithoutClaimingCool() throws {
        let hot=try XCTUnwrap(TemperatureSignal(localName:"SMARTIFY-FF0E0E13-002",receivedUptime:10))
        XCTAssertEqual(hot.source,0xff0e0e13)
        XCTAssertEqual(hot.state(now:11),.heat)
        XCTAssertEqual(hot.state(now:21),.unavailable)
        XCTAssertEqual(TemperatureSignal(localName:"SMARTIFY-FF0E0E13-000",receivedUptime:10)?.state(now:11),TemperatureAlertState.none)
        XCTAssertEqual(TemperatureSignal(localName:"SMARTIFY-FF0E0E13-003",receivedUptime:10)?.state(now:11),.alarm)
        for name in ["SMARTIFY-FF0E0E13-2","SMARTIFY-FF0E0E13-004","SMARTIFY-00000000-002","SMARTIFY-FF0E0E1-002","SMARTIFY-FF0E0E13-002-extra"] {
            XCTAssertNil(TemperatureSignal(localName:name,receivedUptime:10),name)
        }
    }
    func testHeatNotificationRearmsOnlyAfterFreshClearAndSurvivesRestart() throws {
        var gate=TemperatureNotificationGate()
        func signal(_ code:String,_ source:String="FF0E0E13") -> TemperatureSignal {
            TemperatureSignal(localName:"SMARTIFY-\(source)-\(code)",receivedUptime:10)!
        }
        XCTAssertTrue(gate.receive(signal("002")))
        XCTAssertFalse(gate.receive(signal("002")))
        gate.delivered(source:0xff0e0e13)
        gate=try JSONDecoder().decode(TemperatureNotificationGate.self,from:JSONEncoder().encode(gate))
        XCTAssertFalse(gate.receive(signal("002")),"Restart must not repeat the same alert")
        XCTAssertFalse(gate.receive(signal("003")),"A microphone alarm is not a heat notification or a clear")
        XCTAssertFalse(gate.receive(signal("002")))
        XCTAssertTrue(gate.receive(signal("002","00000001")),"Another verified sensor has its own episode")
        XCTAssertFalse(gate.receive(signal("000","00000001")))
        XCTAssertFalse(gate.receive(signal("002")),"Another sensor cannot clear this episode")
        XCTAssertFalse(gate.receive(signal("001")))
        XCTAssertTrue(gate.receive(signal("002")))
        XCTAssertFalse(gate.receive(signal("000")))
        XCTAssertTrue(gate.receive(signal("002")))
    }
    func testFailedNotificationCanRetryButDoesNotFloodDelivery() throws {
        var gate=TemperatureNotificationGate()
        func hot(_ now:Double)->TemperatureSignal { TemperatureSignal(localName:"SMARTIFY-FF0E0E13-002",receivedUptime:now)! }
        XCTAssertTrue(gate.receive(hot(10)))
        let restarted=try JSONDecoder().decode(TemperatureNotificationGate.self,from:JSONEncoder().encode(gate))
        gate.failed(source:0xff0e0e13,now:10)
        XCTAssertFalse(gate.receive(hot(11)))
        XCTAssertTrue(gate.receive(hot(16)))
        var retryAfterRestart=restarted
        XCTAssertTrue(retryAfterRestart.receive(hot(16)),"An unfinished delivery must not persist as delivered")
        gate.delivered(source:0xff0e0e13)
        XCTAssertFalse(gate.receive(hot(20)))
    }
    func testOnlyFreshVerifiedHeatRaisesAnAlertFromTelemetry() throws {
        let base = config()
        var packet = Data([1,3,0x70,0x17,0,0,1,0,0,0,100,0,0,0,0,0,0,0,2,0])
        func signal(_ now: Double = 10) throws -> TemperatureSignal? {
            let sample = try XCTUnwrap(TemperatureTelemetry(data:packet))
            return TemperatureSignal(source:42,configuration:base,observation:.init(telemetry:sample,receivedUptime:10),now:now)
        }
        XCTAssertEqual(try signal()?.state(now:10),.heat)
        XCTAssertEqual(try signal()?.receivedUptime,9.9)
        XCTAssertNil(try signal(14))
        packet[18]=3; XCTAssertEqual(try signal()?.state(now:10),.alarm)
        packet[14]=1; XCTAssertNil(try signal())
        packet[14]=0; packet[1]=6; XCTAssertNil(try signal())
        packet[1]=1; packet[18]=0
        XCTAssertEqual(try signal()?.state(now:10), .heat, "The first sample at the threshold is enough")
        packet[2]=255;packet[3]=255
        XCTAssertNil(try signal(), "A reading outside the sensor range cannot trigger heat")
    }
    func testHeldHeatCodeUsesTheMeasuredTemperatureAndAppliedThreshold() throws {
        func reading(_ centiC: Int, enabled: Bool = true, code: UInt8 = 2) throws -> TemperatureSignal {
            var base = Data([1,0,0,0,0,0,0,0,0,0,0x58,2,1,0,0,0,0,0,0,0])
            base[12] = enabled ? 1 : 0
            let configuration = try XCTUnwrap(TemperatureConfiguration(data:base))
            let packet = Data([1,3,UInt8(centiC & 255),UInt8(centiC >> 8),0,0,1,0,0,0,0,0,0,0,0,0,0,0,code,0])
            let sample = try XCTUnwrap(TemperatureTelemetry(data:packet))
            return try XCTUnwrap(TemperatureSignal(source:1,configuration:configuration,
                observation:.init(telemetry:sample,receivedUptime:10),now:10))
        }
        var gate = TemperatureNotificationGate()
        let atLimit = try reading(6000)
        XCTAssertEqual(atLimit.state(now:10), .heat)
        XCTAssertTrue(gate.receive(atLimit))
        gate.delivered(source:1)
        let justBelow = try reading(5999)
        XCTAssertEqual(justBelow.state(now:10), TemperatureAlertState.none)
        XCTAssertFalse(gate.receive(justBelow))
        XCTAssertFalse(gate.receive(atLimit), "Crossing back by 0.01°C is the same heat episode")
        XCTAssertFalse(gate.receive(try reading(5800)))
        XCTAssertTrue(gate.receive(atLimit))
        XCTAssertEqual(try reading(7000,enabled:false).state(now:10), TemperatureAlertState.none)
        XCTAssertEqual(try reading(2300,enabled:false,code:3).state(now:10), .alarm)
    }
    func testPairingDelayDoesNotResetSampleAge() {
        let telemetry=TemperatureTelemetry(data:Data([1,1,0xca,8,0,0,1,0,0,0,100,0,0,0,0,0,0,0,0,0]))!
        let observation=TemperatureObservation(telemetry:telemetry,receivedUptime:10)
        XCTAssertEqual(observation.age(now:40),30.1,accuracy:0.0001)
        XCTAssertFalse(observation.isCurrent(now:40))
        XCTAssertTrue(observation.isCurrent(now:11))
    }
    func testSharedFirmwareVectors() throws {
        let url=Bundle.module.url(forResource:"temperature-v1",withExtension:"json",subdirectory:"Fixtures")!
        let fixtures=try JSONDecoder().decode([String:String].self,from:Data(contentsOf:url))
        func bytes(_ key:String) -> Data {
            let text=Array(fixtures[key]!);return Data(stride(from:0,to:text.count,by:2).map { UInt8(String(text[$0...$0+1]),radix:16)! })
        }
        XCTAssertEqual(TemperatureCapabilities(data:bytes("capabilities"))?.source,0xff0e0e13)
        XCTAssertEqual(TemperatureConfiguration(data:bytes("default"))?.thresholdTenths,600)
        XCTAssertEqual(TemperatureDraft(thresholdTenths:450,enabled:true)?.command(requestID:7,revision:0),bytes("command"))
        XCTAssertEqual(TemperatureConfiguration(data:bytes("saved"))?.revision,1)
        XCTAssertEqual(TemperatureTelemetry(data:bytes("telemetry"))?.centiC,2250)
        for (fahrenheit, id, revision) in [(300, UInt32(8), UInt32(1)), (700, 9, 2)] {
            let draft = try XCTUnwrap(TemperatureDraft(value:Double(fahrenheit), fahrenheit:true, enabled:true))
            XCTAssertEqual(draft.command(requestID:id, revision:revision), bytes("command\(fahrenheit)F"))
            let saved = try XCTUnwrap(TemperatureConfiguration(data:bytes("saved\(fahrenheit)F")))
            XCTAssertTrue(saved.persisted)
            XCTAssertEqual(saved.revision, revision + 1)
            XCTAssertEqual(saved.thresholdTenths, draft.thresholdTenths)
            XCTAssertEqual(draft.value(fahrenheit:true), Double(fahrenheit), accuracy:0.05)
        }
        XCTAssertNotNil(TemperatureDraft(value:300, fahrenheit:true, enabled:true, maximumTenths:1500))
        XCTAssertNil(TemperatureDraft(value:700, fahrenheit:true, enabled:true, maximumTenths:1500))
    }
    private func config(id:UInt8=0,revision:UInt8=0,threshold:Int=600,persisted:Bool=false,result:UInt8=0) -> TemperatureConfiguration {
        TemperatureConfiguration(data:Data([1,result,id,0,0,0,revision,0,0,0,UInt8(threshold&255),UInt8(threshold>>8),1,persisted ? 1:0,0,0,0,0,0,0]))!
    }
    func testSaveRequiresMatchingPersistedResultAndReadback() {
        var t=TemperatureSaveTransaction();let draft=TemperatureDraft(thresholdTenths:450,enabled:true)!
        XCTAssertEqual(t.begin(source:42,base:config(),draft:draft,requestID:7,now:0),Data([1,1,7,0,0,0,0,0,0,0,0xc2,1,1,0,0,0,0,0,0,0]))
        XCTAssertEqual(t.state,.awaitingResult)
        t.receive(config(id:7,revision:1,threshold:450,persisted:true),source:99,readback:false,now:1)
        t.receive(config(id:6,revision:1,threshold:450,persisted:true),source:42,readback:false,now:1)
        XCTAssertEqual(t.state,.awaitingResult)
        t.receive(config(id:7,revision:1,threshold:450,persisted:true),source:42,readback:false,now:1)
        XCTAssertEqual(t.state,.awaitingReadback)
        t.receive(config(id:7,revision:1,threshold:450,persisted:true),source:42,readback:false,now:2)
        XCTAssertEqual(t.state,.awaitingReadback)
        t.receive(config(id:7,revision:1,threshold:450,persisted:true),source:42,readback:true,now:3)
        XCTAssertEqual(t.state,.confirmed)
    }
    func testInterruptedConflictingAndExpiredSavesAreNeverConfirmed() {
        let draft=TemperatureDraft(thresholdTenths:450,enabled:true)!
        for mode in 0...2 {
            var t=TemperatureSaveTransaction();_ = t.begin(source:42,base:config(),draft:draft,requestID:7,now:0)
            if mode==0 { t.disconnected() }
            if mode==1 { t.tick(now:6) }
            if mode==2 { t.receive(config(id:7,result:3),source:42,readback:false,now:1) }
            guard case .failed = t.state else { return XCTFail("Uncertain save must fail") }
        }
    }
    func testUnitsAndFaults() {
        XCTAssertEqual(TemperatureDraft(value:113,fahrenheit:true,enabled:true)?.thresholdTenths,450)
        XCTAssertEqual(TemperatureDraft(thresholdTenths:600,enabled:true)?.value(fahrenheit:true),140)
        XCTAssertNil(TemperatureDraft(value:.nan,fahrenheit:false,enabled:true))
        XCTAssertEqual(TemperatureDraft(value:716,fahrenheit:true,enabled:true)?.thresholdTenths,3800)
        XCTAssertEqual(TemperatureDraft(thresholdTenths:3800,enabled:true)?.value(fahrenheit:true),716)
        XCTAssertNil(TemperatureDraft(value:716.01,fahrenheit:true,enabled:true))
        XCTAssertNil(TemperatureDraft(value:380.01,fahrenheit:false,enabled:true))
        XCTAssertNil(TemperatureDraft(value:1000,fahrenheit:true,enabled:true))
        XCTAssertNil(TemperatureDraft(value:302.01,fahrenheit:true,enabled:true,maximumTenths:1500))
        let stale=Data([1,1,0xc4,9,0,0,1,0,0,0,0xb9,0x0b,0,0,0,0,0,0,0,0])
        XCTAssertFalse(TemperatureTelemetry(data:stale)!.valid)
        XCTAssertTrue(TemperatureTelemetry(data:stale)!.fault)
    }
    func testLiteralCapabilitiesAndStrictRejection() {
        let bytes: [UInt8] = [1,4,0x13,0x0e,0x0e,0xff,0,0,0xdc,5,1,0,20,0,7,1,0,0,0,0]
        XCTAssertEqual(TemperatureCapabilities(data: Data(bytes))?.source, 0xff0e0e13)
        XCTAssertNil(TemperatureCapabilities(data: Data(bytes.dropLast())))
        for index in [0,1,10,14,15,19] {
            var bad=bytes;bad[index]=255;XCTAssertNil(TemperatureCapabilities(data: Data(bad)))
        }
    }
}
