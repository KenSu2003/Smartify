import Foundation
import SmartifyCore

@MainActor class TestBraceletTransport: BraceletTransport {
    var onEvent: ((TransportEvent)->Void)?
    var keepsBackgroundConnection = false
    var syncs=0, refreshes=0, resumes=0, suspends=0
    func setPhoneNotifications(_ enabled:Bool) {}
    func setAlertSettings(_ request:AlertSettingsRequest) {}
    func readWakeAlarm() {}
    func setWakeAlarm(_ request:WakeAlarmRequest) {}
    func scan() {}
    func connect(_ id:UUID) {}
    func sync() { syncs += 1; onEvent?(.syncing) }
    func refresh() { refreshes += 1; onEvent?(.refreshing(true)) }
    private(set) var writes: [Data] = []
    func write(_ data: Data) { writes.append(data) }
    var invalidations = 0, manualDisconnects = 0
    func invalidateSession() { invalidations += 1; onEvent?(.status(.idle,"")) }
    func disconnect() { manualDisconnects += 1; onEvent?(.status(.idle,"")) }
    var needsEventPolling: Bool { false }
    var eventChannelAvailable = true
    func resume() { resumes += 1 }
    func suspend() {
        suspends += 1
        if !keepsBackgroundConnection { disconnect() }
    }
}
typealias CoreBluetoothTransport = TestBraceletTransport
@MainActor final class MockBraceletTransport: TestBraceletTransport { init(scenario:String) { super.init() } }

@main struct BraceletStoreChecks {
    @MainActor static func main() throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:directory) }
        let transport=TestBraceletTransport()
        let subject=BraceletStore(transport:transport,storageDirectory:directory)
        let info=try DeviceInfo.decode(Data([1,3,0x78,0x56,0x34,0x12,1,2,3,4,5,6,7,8,6,0,2,2,0,0]))
        transport.onEvent?(.ready(info,"Bracelet",true))
        precondition(transport.syncs==1)
        let header=Data([1,2,7,0,0,0,1,2,3,4,5,6,7,8,0,0,0,0,0,0])
        let snapshot=try SyncSnapshot.decode(header,requestID:7,boot:info.bootSession)
        transport.onEvent?(.synchronized(snapshot,[],Date()))
        transport.onEvent?(.alertSettingsBusy(true))
        transport.onEvent?(.eventsChanged);transport.onEvent?(.eventsChanged)
        precondition(transport.syncs==1 && !subject.canRefresh)
        transport.onEvent?(.alertSettingsBusy(false))
        precondition(transport.syncs==2,"Queued events must sync once after settings finish")
        transport.onEvent?(.synchronized(snapshot,[],Date()))
        subject.refresh()
        precondition(subject.isReady && subject.device==info && subject.refreshing)
        precondition(!subject.canRefresh)
        transport.onEvent?(.information(info));transport.onEvent?(.refreshing(false))
        precondition(subject.isReady)
        subject.foreground();subject.background()
        precondition(transport.resumes==1 && transport.suspends==1)
        transport.onEvent?(.ready(info,"Bracelet",false))
        let alarm=try WakeAlarmStatus.decode(Data([1,0,2,3,1,0,0,0,1,0,0,0,100,0,0,0,0,0,0,110]))
        transport.onEvent?(.wakeAlarmStatus(alarm))
        subject.disconnect()
        precondition(subject.savedWakeAlarm?.alarmDate==Date(timeIntervalSince1970:1845493760))
        let restored=BraceletStore(transport:TestBraceletTransport(),storageDirectory:directory)
        precondition(restored.savedWakeAlarm?.alarmDate==Date(timeIntervalSince1970:1845493760))
        transport.onEvent?(.ready(info,"Bracelet",false))
        let manualCount = transport.manualDisconnects
        transport.onEvent?(.result(Data([255])))
        precondition(transport.invalidations == 1 && transport.manualDisconnects == manualCount,
                     "Malformed results must not disable future automatic connections")
        try checkPhoneAlarmDuringSync(info: info, snapshot: snapshot, directory: directory)
        print("Bracelet store: queued sync, stable refresh, lifecycle and offline alarm passed")
    }

    @MainActor static func checkPhoneAlarmDuringSync(info: DeviceInfo, snapshot: SyncSnapshot, directory: URL) throws {
        let id = UUID()
        func connected() -> (BraceletStore, TestBraceletTransport) {
            let link = TestBraceletTransport()
            let store = BraceletStore(transport: link, storageDirectory: directory.appendingPathComponent(UUID().uuidString))
            store.isPhoneAlarmRinging = { $0 == id }
            link.onEvent?(.ready(info, "Bracelet", true))
            link.onEvent?(.alertSettingsAvailable(true))
            return (store, link)
        }
        let finished = TransportEvent.synchronized(snapshot, [], Date())
        let (store, link) = connected()
        var gate = AlarmVibrationGate()
        _ = gate.shouldVibrate(id: id, alerting: false, active: true)
        for _ in 0..<2 {
            let fresh = gate.shouldVibrate(id: id, alerting: true, active: true)
            store.updatePhoneAlarms(ringing: [id], started: fresh ? [id] : [])
        }
        link.onEvent?(.eventsChanged)
        precondition(link.writes.isEmpty && store.syncing, "Sync owns the channel until its snapshot finishes")
        link.eventChannelAvailable = false
        link.onEvent?(finished)
        precondition(link.writes.isEmpty, "Wait for the transport to release the channel")
        link.eventChannelAvailable = true
        link.onEvent?(.channelIdle)
        link.onEvent?(.channelIdle)
        precondition(link.writes.map { $0[1] } == [7] && link.syncs == 1, "Send one alarm before the next sync")
        var result = [UInt8](repeating: 0, count: 20)
        result.replaceSubrange(0..<6, with: link.writes[0].prefix(6))
        link.onEvent?(.result(Data(result)))
        link.onEvent?(.channelIdle)
        precondition(link.syncs == 2 && link.writes.count == 1, "Resume queued sync after the alarm result")

        let (refresh, refreshLink) = connected()
        refreshLink.onEvent?(finished)
        refresh.refresh()
        refresh.updatePhoneAlarms(ringing: [id], started: [id])
        precondition(refreshLink.writes.isEmpty)
        refreshLink.onEvent?(.refreshing(false))
        precondition(refreshLink.writes.map { $0[1] } == [7], "Manual refresh must release a waiting alarm")

        let cancellations: [(String, (BraceletStore, TestBraceletTransport) -> Void)] = [
            ("alarm stopped", { s, _ in s.updatePhoneAlarms(ringing: [], started: []) }),
            ("system stopped alarm before its next callback", { s, _ in s.isPhoneAlarmRinging = { _ in false } }),
            ("manual disconnect and reconnect", { s, t in s.disconnect(); t.onEvent?(.ready(info, "Bracelet", true)) }),
            ("radio loss and reconnect", { _, t in t.onEvent?(.status(.connecting, "")); t.onEvent?(.ready(info, "Bracelet", true)) }),
            ("background entry", { s, t in t.keepsBackgroundConnection = true; s.background() })
        ]
        for (reason, cancel) in cancellations {
            let (s, t) = connected()
            s.updatePhoneAlarms(ringing: [id], started: [id])
            cancel(s, t)
            t.onEvent?(finished)
            t.onEvent?(.channelIdle)
            precondition(t.writes.isEmpty, "Unexpected alarm after " + reason)
        }

        let (muted, mutedLink) = connected()
        var settings = [UInt8](repeating: 0, count: 20)
        settings[0] = 1; settings[18] = 15
        let status = try AlertSettingsStatus.decode(Data(settings))
        mutedLink.onEvent?(.alertSettings(.init(request: .snapshot, status: status)))
        muted.updatePhoneAlarms(ringing: [id], started: [id])
        muted.setAlertSource(.alarm, allowed: false)
        precondition(muted.phoneAlarmVibrationMessage == "Bracelet alarm vibration is off.")
        muted.setAlertSource(.alarm, allowed: true)
        mutedLink.onEvent?(finished)
        precondition(mutedLink.writes.isEmpty, "Re-enabling alerts must not replay a canceled vibration")

        let (pair, pairLink) = connected()
        let second = UUID()
        pair.isPhoneAlarmRinging = { $0 == id || $0 == second }
        pair.updatePhoneAlarms(ringing: [id, second], started: [id, second])
        pairLink.onEvent?(finished)
        precondition(pairLink.writes.count == 1)
        result.replaceSubrange(0..<6, with: pairLink.writes[0].prefix(6))
        pairLink.onEvent?(.result(Data(result)))
        precondition(pairLink.writes.map { $0[1] } == [7, 7] && pairLink.writes[0] != pairLink.writes[1],
                     "Each distinct ringing alarm gets its own request")
        result.replaceSubrange(0..<6, with: pairLink.writes[1].prefix(6))
        result[6] = 3
        pairLink.onEvent?(.result(Data(result)))
        pair.updatePhoneAlarms(ringing: [id, second], started: [])
        pairLink.onEvent?(.channelIdle)
        precondition(pairLink.writes.count == 2, "Do not replay an alarm after a busy firmware response")
        print("Phone alarm: sync and refresh overlap, separate alarms, cancellation and mute passed")
    }
}
