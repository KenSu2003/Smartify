import XCTest
@testable import SmartifyCore

final class EventSyncTests: XCTestCase {
    let header = Data([1,2,7,0,0,0,9,0,0,0,0,0,0,0,2,0,2,0,0,0])
    let first = Data([1,1,1,0,1,0,0,0,0x34,0x12,0,0,9,0,0,0,1,0,0,0])
    let second = Data([1,2,0,0,2,0,0,0,0x34,0x12,0,0,8,0,0,0,2,0,0,0])
    func testSnapshotValidatesIdentityAndSequenceRange() throws {
        let s = try SyncSnapshot.decode(header, requestID: 7, boot: 9)
        XCTAssertEqual(s.oldest, 1); XCTAssertEqual(s.newest, 2)
        XCTAssertThrowsError(try SyncSnapshot.decode(header, requestID: 8, boot: 9))
        XCTAssertThrowsError(try SyncSnapshot.decode(header, requestID: 7, boot: 10))
        for (index,value) in [(0,2),(1,4),(14,33),(15,4),(16,1)] {
            var bad=header; bad[index]=UInt8(value)
            XCTAssertThrowsError(try SyncSnapshot.decode(bad, requestID: 7, boot: 9))
        }
        XCTAssertThrowsError(try BraceletEvent.decode(Data(first.dropLast())))
        var bad=first; bad[3]=1; XCTAssertThrowsError(try BraceletEvent.decode(bad))
        bad=first; bad[8]=0; bad[9]=0; XCTAssertThrowsError(try BraceletEvent.decode(bad))
    }
    func testTransactionRequiresWriteAcknowledgementsAndOrderedCompleteSnapshot() throws {
        var t=SyncTransaction()
        let begin=try t.begin(requestID: 7, boot: 9, now: 0)
        XCTAssertEqual(begin, .write(Data([1,1,7,0,0,0,9,0,0,0,0,0,0,0,0,0,0,0,0,0])))
        XCTAssertThrowsError(try t.receiveSnapshot(header, now: 0.1))
        XCTAssertEqual(try t.acknowledged(now: 0.2), .readSnapshot)
        let select=try t.receiveSnapshot(header, now: 0.3)
        XCTAssertEqual(select, .write(Data([1,2,7,0,0,0,9,0,0,0,0,0,0,0,1,0,0,0,0,0])))
        XCTAssertEqual(try t.acknowledged(now: 0.4), .readEvent)
        XCTAssertThrowsError(try t.receiveEvent(second, now: 0.5))
        _ = try t.receiveEvent(first, now: 0.6)
        _ = try t.acknowledged(now: 0.7)
        guard case .finished(let snapshot,let events)=try t.receiveEvent(second, now: 0.8) else { return XCTFail("Expected a complete snapshot") }
        XCTAssertEqual(snapshot.count,2); XCTAssertEqual(events.map(\.sequence),[1,2]); XCTAssertFalse(t.active)
    }
    func testTimeoutAndCancellationNeverProduceACompleteBatch() throws {
        var t=SyncTransaction(); _ = try t.begin(requestID: 7, boot: 9, now: 0)
        XCTAssertThrowsError(try t.acknowledged(now: 3))
        t.cancel(); XCTAssertThrowsError(try t.acknowledged(now: 1))
        _ = try t.begin(requestID: 8, boot: 9, now: 10)
        XCTAssertThrowsError(try t.receiveSnapshot(header,now: 10.1))
        XCTAssertThrowsError(try t.checkDeadline(now:30))
    }
    func testHistoryMergeIsIdempotentAndKeepsDeviceAndBootIdentity() throws {
        let snapshot=try SyncSnapshot.decode(header,requestID:7,boot:9)
        let events=try [first,second].map(BraceletEvent.decode)
        let date=Date(timeIntervalSince1970:1_000)
        var h=EventHistory()
        try h.merge(source:123, snapshot:snapshot, events:events, capturedAt:date)
        try h.merge(source:123, snapshot:snapshot, events:events, capturedAt:date.addingTimeInterval(100))
        XCTAssertEqual(h.devices[0].events.count,2)
        XCTAssertEqual(h.devices[0].events.first?.occurredAt,Date(timeIntervalSince1970:992))
        XCTAssertEqual(h.device(123)?.syncedAt, Date(timeIntervalSince1970:1100))
        try h.merge(source:456,snapshot:snapshot,events:events,capturedAt:date)
        XCTAssertEqual(h.devices.count,2)
        var reboot=header; reboot[6]=10
        try h.merge(source:123,snapshot:SyncSnapshot.decode(reboot,requestID:7,boot:10),events:events,capturedAt:date.addingTimeInterval(200))
        XCTAssertEqual(h.device(123)?.events.count,4); XCTAssertEqual(h.device(123)?.historyGap,true)
        XCTAssertThrowsError(try h.merge(source:123,snapshot:snapshot,events:[events[0]],capturedAt:date))
    }
    func testAtomicStorageRoundTripAndFailures() throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:directory) }
        let file=EventHistoryFile(url:directory.appendingPathComponent("history.json"))
        XCTAssertEqual(try file.load(),EventHistory())
        var h=EventHistory()
        try h.merge(source:123,snapshot:SyncSnapshot.decode(header,requestID:7,boot:9),events:try [first,second].map(BraceletEvent.decode),capturedAt:Date(timeIntervalSince1970:1000))
        try file.save(h); XCTAssertEqual(try file.load(),h)
        try Data("corrupt".utf8).write(to:file.url)
        XCTAssertThrowsError(try file.load())
        let blocked=EventHistoryFile(url:file.url.appendingPathComponent("child.json"))
        XCTAssertThrowsError(try blocked.save(h))
        XCTAssertEqual(try Data(contentsOf:file.url),Data("corrupt".utf8))
    }
    func testRealFirmwareEventVectors() throws {
        struct Fixture: Decodable { let snapshot:[UInt8]; let events:[[UInt8]] }
        let url=try XCTUnwrap(Bundle.module.url(forResource:"event-sync-v1",withExtension:"json",subdirectory:"Fixtures"))
        let fixture=try JSONDecoder().decode(Fixture.self,from:Data(contentsOf:url))
        let snapshot=try SyncSnapshot.decode(Data(fixture.snapshot),requestID:7,boot:9)
        XCTAssertEqual(snapshot.receiver,.ready); XCTAssertEqual(snapshot.count,2)
        let events=try fixture.events.map { try BraceletEvent.decode(Data($0)) }
        XCTAssertEqual(events.map(\.ageSeconds),[9,8]); XCTAssertEqual(events.map(\.source),[0x1234,0x1234])
        XCTAssertEqual(events.map(\.kind),[.doorbell,.smoke])
    }

    func testConflictingDuplicateCannotReplaceOrHideSavedEvent() throws {
        let snapshot=try SyncSnapshot.decode(header,requestID:7,boot:9)
        var h=EventHistory()
        try h.merge(source:123,snapshot:snapshot,events:try [first,second].map(BraceletEvent.decode),capturedAt:Date())
        let original=h
        var changed=first; changed[1]=3
        XCTAssertThrowsError(try h.merge(source:123,snapshot:snapshot,events:try [changed,second].map(BraceletEvent.decode),capturedAt:Date()))
        XCTAssertEqual(h,original)
    }
    func testWholeSyncDeadlineAppliesEvenWithRegularResponses() throws {
        var t=SyncTransaction(); _ = try t.begin(requestID:7,boot:9,now:0)
        _ = try t.acknowledged(now:1)
        var many=header; many[14]=32; many[16]=32
        _ = try t.receiveSnapshot(many,now:2)
        for sequence in 1...8 {
            _ = try t.acknowledged(now:Double(2*sequence+1))
            var event=first; event[4]=UInt8(sequence)
            _ = try t.receiveEvent(event,now:Double(2*sequence+2))
        }
        _ = try t.acknowledged(now:19)
        var ninth=first; ninth[4]=9
        XCTAssertThrowsError(try t.receiveEvent(ninth,now:20))
    }
    func testPhoneRetentionAndReconnectGap() throws {
        var h=EventHistory()
        for sequence in 1...205 {
            var packet=header; packet[14]=1; packet[16]=UInt8(sequence)
            var event=first; event[4]=UInt8(sequence)
            try h.merge(source:123,snapshot:SyncSnapshot.decode(packet,requestID:7,boot:9),events:[BraceletEvent.decode(event)],capturedAt:Date())
        }
        XCTAssertEqual(h.device(123)?.events.count,200)
        XCTAssertEqual(h.device(123)?.events.first?.sequence,205)
        XCTAssertEqual(h.device(123)?.historyGap,false)
        var skipped=header; skipped[14]=1; skipped[16]=210
        var event=first; event[4]=210
        try h.merge(source:123,snapshot:SyncSnapshot.decode(skipped,requestID:7,boot:9),events:[BraceletEvent.decode(event)],capturedAt:Date())
        XCTAssertEqual(h.device(123)?.historyGap,true)
        for source: UInt32 in 1...9 {
            try h.merge(source:source,snapshot:SyncSnapshot.decode(header,requestID:7,boot:9),events:try [first,second].map(BraceletEvent.decode),capturedAt:Date())
        }
        XCTAssertEqual(h.devices.count,8); XCTAssertNil(h.device(123)); XCTAssertNil(h.device(1))
    }

}
