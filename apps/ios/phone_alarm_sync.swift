import Foundation
import SmartifyCore

@MainActor class TestBraceletTransport: BraceletTransport {
    var onEvent: ((TransportEvent)->Void)?
    var keepsBackgroundConnection = false
    var eventChannelAvailable = true
    private(set) var writes: [Data] = []
    func setPhoneNotifications(_ enabled: Bool) {}
    func setAlertSettings(_ request: AlertSettingsRequest) {}
    func readWakeAlarm() {}
    func setWakeAlarm(_ request: WakeAlarmRequest) {}
    func scan() {}
    func connect(_ id: UUID) {}
    func sync() { onEvent?(.syncing) }
    func refresh() { onEvent?(.refreshingInformation) }
    func write(_ data: Data) { writes.append(data) }
    func disconnect() { onEvent?(.status(.idle, "")) }
}
typealias CoreBluetoothTransport = TestBraceletTransport
@MainActor final class MockBraceletTransport: TestBraceletTransport {
    init(scenario: String) { super.init() }
}

@main struct PhoneAlarmChecks {
    @MainActor static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var infoBytes: [UInt8] = [1, 3, 0x78, 0x56, 0x34, 0x12, 1, 2, 3, 4, 5, 6, 7, 8, 6, 0, 2, 2, 0, 0]
        let info = try DeviceInfo.decode(Data(infoBytes))
        let header = Data([1, 2, 7, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 0, 0, 0, 0, 0, 0])
        let snapshot = try SyncSnapshot.decode(header, requestID: 7, boot: info.bootSession)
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
        precondition(link.writes.isEmpty && store.syncing, "Sync owns the channel until its snapshot finishes")
        link.eventChannelAvailable = false
        link.onEvent?(finished)
        precondition(link.writes.isEmpty, "Wait for the transport to release the channel")
        link.eventChannelAvailable = true
        link.onEvent?(.channelIdle)
        link.onEvent?(.channelIdle)
        precondition(link.writes.map { $0[1] } == [7], "Send exactly one alarm when the channel becomes available")
        var result = [UInt8](repeating: 0, count: 20)
        result.replaceSubrange(0..<6, with: link.writes[0].prefix(6))
        link.onEvent?(.result(Data(result)))
        link.onEvent?(.channelIdle)
        precondition(link.writes.count == 1, "Never resend a confirmed alarm")

        let (refresh, refreshLink) = connected()
        refreshLink.onEvent?(finished)
        refresh.refresh()
        refresh.updatePhoneAlarms(ringing: [id], started: [id])
        precondition(refreshLink.writes.isEmpty)
        refreshLink.onEvent?(.ready(info, "Bracelet", true))
        precondition(refreshLink.writes.isEmpty, "The refreshed connection must finish its event sync first")
        refreshLink.onEvent?(finished)
        precondition(refreshLink.writes.map { $0[1] } == [7], "Manual refresh must release a waiting alarm")

        let (changed, newLink) = connected()
        changed.updatePhoneAlarms(ringing: [id], started: [id])
        infoBytes[2] = 0x79
        newLink.onEvent?(.ready(try DeviceInfo.decode(Data(infoBytes)), "Second bracelet", true))
        newLink.onEvent?(finished)
        precondition(newLink.writes.isEmpty, "A second bracelet must not receive the pending alarm")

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
