import XCTest
@testable import SmartifyCore

final class BraceletAlertSettingsTests: XCTestCase {
    func testStatusAndRecordRejectMalformedBytes() throws {
        let status = try AlertSettingsStatus.decode(statusPacket())
        XCTAssertTrue(status.callsAllowed)
        XCTAssertEqual(status.catalogCount, 0)
        for index in [0, 7, 8, 9, 18] {
            var invalid = statusPacket(); invalid[index] = 255
            XCTAssertThrowsError(try AlertSettingsStatus.decode(invalid))
        }
        let record = try AlertAppRecord.decode(recordPacket("com.example.chat", name: "Chat", allowed: false))
        XCTAssertEqual(record.identifier, "com.example.chat")
        XCTAssertFalse(record.allowed)
        XCTAssertThrowsError(try AlertAppRecord.decode(Data([1,0,0,0,1,0])))
        XCTAssertThrowsError(try AlertAppRecord.decode(Data([1,0,0,0,1,255])))
    }

    func testCallSettingWaitsForWriteAndPersistedStatus() throws {
        var transaction = AlertSettingsTransaction()
        let initial = try AlertSettingsStatus.decode(statusPacket())
        let action = try transaction.begin(.setCalls(false), status: initial, now: 0)
        guard case .write(let command) = action else { return XCTFail("Expected a control write") }
        XCTAssertEqual(command, Data([1,4,1,0,0,0,0] + Array(repeating:0,count:13)))
        XCTAssertEqual(try transaction.receiveStatus(statusPacket(operation:4,id:1,result:7),now:0.1), .none)
        XCTAssertEqual(try transaction.acknowledged(now:0.2), .readStatus)
        XCTAssertEqual(try transaction.receiveStatus(statusPacket(operation:4,id:1,result:7),now:0.3), .none)
        guard case .completed(let output) = try transaction.receiveStatus(statusPacket(operation:4,id:1,calls:false),now:0.4) else { return XCTFail("Expected persisted result") }
        XCTAssertFalse(output.status.callsAllowed)
        XCTAssertFalse(transaction.active)
    }

    func testLateOrMismatchedResultCannotCompleteAnEdit() throws {
        var transaction = AlertSettingsTransaction()
        let initial = try AlertSettingsStatus.decode(statusPacket())
        _ = try transaction.begin(.setCalls(false),status:initial,now:0)
        XCTAssertEqual(try transaction.receiveStatus(statusPacket(operation:4,id:2,calls:false),now:1), .none)
        XCTAssertThrowsError(try transaction.acknowledged(now:20))
        XCTAssertFalse(transaction.active)
    }

    func testAppEditUsesContiguousChunksBeforeSave() throws {
        var transaction = AlertSettingsTransaction()
        let initial = try AlertSettingsStatus.decode(statusPacket())
        var action = try transaction.begin(.setApp("com.example.chat",false),status:initial,now:0)
        var commands:[Data] = []
        while case .write(let bytes) = action {
            commands.append(bytes)
            XCTAssertEqual(try transaction.acknowledged(now:1),.readStatus)
            let id = UInt32(bytes[2]) | UInt32(bytes[3])<<8 | UInt32(bytes[4])<<16 | UInt32(bytes[5])<<24
            action = try transaction.receiveStatus(statusPacket(operation:bytes[1],id:id),now:1)
        }
        XCTAssertEqual(commands.map { $0[1] }, [5,6,6,7])
        XCTAssertEqual(commands[0][7],16)
        XCTAssertEqual(commands[1][6],0)
        XCTAssertEqual(commands[2][6],12)
        XCTAssertEqual(Array(commands[1][8...]),Array("com.example.".utf8))
        XCTAssertEqual(Array(commands[2][8..<12]),Array("chat".utf8))
        guard case .completed = action else { return XCTFail("Expected saved app rule") }
    }

    func testOfflineChoicesRemainBoundToBraceletAndConfirmedValue() throws {
        var preferences = AlertPreferences()
        preferences.merge(callsAllowed:true, blocked:[], apps:[.init(identifier:"app.chat",name:"Chat",allowed:true)])
        preferences.setApp("app.chat",allowed:false)
        preferences.merge(callsAllowed:true,blocked:[],apps:[])
        XCTAssertFalse(preferences.allowed("app.chat"))
        XCTAssertTrue(preferences.pendingApps.contains("app.chat"))
        preferences.setApp("app.chat",allowed:true)
        preferences.confirm(.setApp("app.chat",false))
        XCTAssertTrue(preferences.pendingApps.contains("app.chat"))
        preferences.confirm(.setApp("app.chat",true))
        XCTAssertFalse(preferences.pendingApps.contains("app.chat"))
        var archive=AlertPreferencesArchive()
        archive.devices["12345678"]=preferences
        let restored=try JSONDecoder().decode(AlertPreferencesArchive.self,from:JSONEncoder().encode(archive))
        XCTAssertNil(restored.devices["87654321"])
        XCTAssertEqual(restored.devices["12345678"]?.apps["app.chat"],"Chat")
    }

    func testFirmwareFixtureAndPagedCatalog() throws {
        let url=try XCTUnwrap(Bundle.module.url(forResource:"bracelet-alert-settings-v1",withExtension:"json",subdirectory:"Fixtures"))
        let fixture=try XCTUnwrap(JSONSerialization.jsonObject(with:Data(contentsOf:url)) as? [String:Any])
        func hex(_ text:String) -> Data {
            let bytes=Array(text.utf8)
            return Data(stride(from:0,to:bytes.count,by:2).map { UInt8(String(bytes:bytes[$0..<$0+2],encoding:.utf8)!,radix:16)! })
        }
        let item=try AlertAppRecord.decode(hex(fixture["recordHex"] as! String))
        XCTAssertEqual(item.name,"Messages")
        XCTAssertEqual(item.identifier,"com.apple.MobileSMS")
        var transaction=AlertSettingsTransaction()
        let initial=try AlertSettingsStatus.decode(hex(fixture["statusHex"] as! String))
        var action=try transaction.begin(.snapshot,status:initial,now:0)
        let pages=fixture["pages"] as! [[String:Any]]
        for (index,page) in pages.enumerated() {
            guard case .write(let command)=action else { return XCTFail("Expected catalog request") }
            XCTAssertEqual(command[1],index==0 ? 1:3)
            XCTAssertEqual(command[6],UInt8(index*12))
            _=try transaction.acknowledged(now:1)
            var status=hex(fixture["statusHex"] as! String)
            status[1]=command[1]; status.replaceSubrange(2...5,with:command[2...5])
            XCTAssertEqual(try transaction.receiveStatus(status,now:1),.readData)
            var data=hex(page["dataHex"] as! String)
            data.replaceSubrange(2...5,with:command[2...5])
            action=try transaction.receiveData(data,now:1)
        }
        guard case .completed(let output)=action else { return XCTFail("Expected full catalog") }
        XCTAssertEqual(output.apps,[item]); XCTAssertFalse(output.needsRefresh)
        XCTAssertEqual(try AlertSettingsStatus.decode(hex(fixture["setCallsPendingStatusHex"] as! String)).result,7)
        XCTAssertFalse(try AlertSettingsStatus.decode(hex(fixture["setCallsSavedStatusHex"] as! String)).callsAllowed)
    }

    func testWrongSavedCallValueAndStorageFailureKeepPendingChoice() throws {
        var transaction=AlertSettingsTransaction()
        _=try transaction.begin(.setCalls(false),status:try .decode(statusPacket()),now:0)
        _=try transaction.acknowledged(now:1)
        XCTAssertThrowsError(try transaction.receiveStatus(statusPacket(operation:4,id:1,calls:true),now:1))
        XCTAssertFalse(transaction.active)
        _=try transaction.begin(.setCalls(false),status:try .decode(statusPacket()),now:2)
        _=try transaction.acknowledged(now:3)
        XCTAssertThrowsError(try transaction.receiveStatus(statusPacket(operation:4,id:2,result:3),now:3))
        XCTAssertFalse(transaction.active)
    }

    func testCatalogReorderingRestartsOnceBeforeMissingRecordValidation() throws {
        var initial=statusPacket(); initial[8]=2
        var transaction=AlertSettingsTransaction()
        _=try transaction.begin(.snapshot,status:try .decode(initial),now:0)
        _=try transaction.acknowledged(now:1)
        var moved=statusPacket(operation:1,id:1,result:6); moved[8]=2; moved[10]=1
        guard case .write(let restarted)=try transaction.receiveStatus(moved,now:1) else { return XCTFail("Expected bounded restart") }
        XCTAssertEqual(restarted[1],1); XCTAssertEqual(restarted[6],0); XCTAssertEqual(restarted[2],2)
        _=try transaction.acknowledged(now:2)
        moved=statusPacket(operation:1,id:2); moved[8]=2; moved[10]=2
        guard case .completed(let output)=try transaction.receiveStatus(moved,now:2) else { return XCTFail("Expected deferred refresh") }
        XCTAssertTrue(output.needsRefresh); XCTAssertFalse(transaction.active)
    }

    func testCatalogRefreshWaitsForQueuedEditsAndSurvivesCanceledTimer() {
        var refresh=AlertSettingsRefreshQueue(); refresh.pending=true
        for _ in 0..<2 {
            XCTAssertFalse(refresh.canSchedule(transactionActive:true,alreadyScheduled:false))
            XCTAssertEqual(refresh.retryBudget,1)
        }
        XCTAssertTrue(refresh.canSchedule(transactionActive:false,alreadyScheduled:false))
        XCTAssertFalse(refresh.canSchedule(transactionActive:false,alreadyScheduled:true))
        XCTAssertFalse(refresh.beginRetry(channelIdle:false,transactionActive:true))
        XCTAssertTrue(refresh.pending); XCTAssertEqual(refresh.retryBudget,1)
        XCTAssertTrue(refresh.beginRetry(channelIdle:true,transactionActive:false))
        XCTAssertEqual(refresh.retryBudget,0)
        XCTAssertFalse(refresh.canSchedule(transactionActive:false,alreadyScheduled:false))
        refresh.pending=false
        refresh.beginUserEdit()
        refresh.pending=true
        XCTAssertFalse(refresh.canSchedule(transactionActive:true,alreadyScheduled:false))
        XCTAssertTrue(refresh.canSchedule(transactionActive:false,alreadyScheduled:false))
    }

    func testArchiveRoundTripAndUnreadableFileAreDistinct() throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:directory) }
        let file=AlertPreferencesFile(url:directory.appendingPathComponent("settings.json"))
        XCTAssertEqual(try file.load(),AlertPreferencesArchive())
        var archive=AlertPreferencesArchive(); archive.selectedSource="12345678"
        var prefs=AlertPreferences(); prefs.setCalls(false)
        archive.devices["12345678"]=prefs
        try file.save(archive)
        XCTAssertEqual(try file.load(),archive)
        try Data("broken".utf8).write(to:file.url)
        XCTAssertThrowsError(try file.load())
    }

    func testSourceSwitchesWaitForPersistedMaskAndStayIndependent() throws {
        var prefs=AlertPreferences()
        prefs.setSource(.fire,allowed:false); prefs.setSource(.alarm,allowed:false)
        XCTAssertEqual(prefs.sourceMask,3)
        XCTAssertTrue(prefs.callsAllowed); XCTAssertTrue(prefs.allowed("com.apple.MobileSMS"))
        prefs.merge(callsAllowed:true,sourceMask:15,blocked:[],apps:[])
        XCTAssertEqual(prefs.sourceMask,3)
        var transaction=AlertSettingsTransaction()
        guard case .write(let packet)=try transaction.begin(.setSources(3),status:try .decode(statusPacket()),now:0) else { return XCTFail() }
        XCTAssertEqual(packet[1],8); XCTAssertEqual(packet[6],3)
        _=try transaction.acknowledged(now:1)
        XCTAssertEqual(try transaction.receiveStatus(statusPacket(operation:8,id:1,result:7),now:1),.none)
        var saved=statusPacket(operation:8,id:1); saved[18]=3
        guard case .completed(let output)=try transaction.receiveStatus(saved,now:2) else { return XCTFail() }
        prefs.confirm(output.request); XCTAssertFalse(prefs.pendingSources)
        prefs.setSource(.alarm,allowed:true)
        prefs.confirm(.setSources(3)); XCTAssertTrue(prefs.pendingSources)
        XCTAssertThrowsError(try transaction.begin(.setSources(16),status:try .decode(saved),now:3))
    }
    func testOldPreferencesKeepAllNewSourcesEnabled() throws {
        let old=Data("{\"callsAllowed\":false,\"apps\":{},\"muted\":[],\"pendingCalls\":false,\"pendingApps\":[]}".utf8)
        let preferences=try JSONDecoder().decode(AlertPreferences.self,from:old)
        XCTAssertEqual(preferences.sourceMask,15); XCTAssertFalse(preferences.pendingSources)
        XCTAssertFalse(preferences.callsAllowed)
    }
    func testAlarmPreviewHasItsOwnCommandAndMatchingResult() throws {
        let device=try DeviceInfo.decode(Data([1,3,1,0,0,0,1,0,0,0,0,0,0,0,6,0,2,4,0,0]))
        var transaction=PreviewTransaction()
        let command=try transaction.begin(requestID:1,device:device,now:0,alarm:true)
        XCTAssertEqual(command[1],7)
        var reply=Data([1,4,1,0,0,0]+Array(repeating:UInt8(0),count:14))
        XCTAssertFalse(transaction.receive(try .decode(reply),now:1))
        reply[1]=7
        XCTAssertTrue(transaction.receive(try .decode(reply),now:1))
        XCTAssertEqual(transaction.outcome,.accepted)
        XCTAssertEqual(try transaction.begin(requestID:2,device:device,now:2)[1],4)
    }

    private func statusPacket(operation:UInt8=0,id:UInt32=0,result:UInt8=0,calls:Bool=true)->Data {
        var bytes=Array(repeating:UInt8(0),count:20)
        bytes[0]=1; bytes[1]=operation; bytes[6]=result; bytes[7]=calls ? 1:0; bytes[18]=15
        for i in 0..<4 { bytes[2+i]=UInt8(truncatingIfNeeded:id>>(8*i)) }
        return Data(bytes)
    }
    private func recordPacket(_ id:String,name:String,allowed:Bool)->Data {
        Data([UInt8(id.utf8.count),0,UInt8(name.utf8.count),0,allowed ? 1:0] + id.utf8 + name.utf8)
    }
}
