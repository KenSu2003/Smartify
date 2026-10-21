#if DEBUG
import Foundation
import SmartifyCore

/// Local simulated transport for Debug builds.
@MainActor final class MockBraceletTransport: BraceletTransport {
    var onEvent: ((TransportEvent) -> Void)?
    private let id = UUID()
    private var work: Task<Void, Never>?
    private var connected = false
    private var syncCount = 0
    private var phoneEnabled = false
    var keepsBackgroundConnection: Bool { connected && phoneEnabled }
    private let scenario: String
    init(scenario: String = "normal") { self.scenario = scenario }
    func scan() {
        connected = false
        if scenario == "radio-off" { onEvent?(.status(.unavailable, "Bluetooth is off. Turn it on in Settings, then scan again.")); return }
        onEvent?(.status(.scanning, "Looking for your bracelet…"))
        later {
            self.onEvent?(.found(.init(id: self.id, name: "Smartify Bracelet", signal: -42)))
            self.onEvent?(.status(.idle, "Choose your bracelet below."))
        }
    }
    func connect(_ id: UUID) {
        guard id == self.id else { return }
        onEvent?(.status(.connecting, "Connecting to your bracelet…"))
        later {
            if self.scenario == "incompatible" {
                self.onEvent?(.status(.firmwareUpdate, "Update your bracelet to connect to Smartify."))
                return
            }
            if self.scenario == "prototype" {
                self.connected=true
                self.onEvent?(.prototypeReady("Smartify Bracelet",Data([0])))
                return
            }
            self.connected = true; self.publishInfo()
        }
    }
    private func publishInfo() {
        let bytes: [UInt8] = [1,3,0x78,0x56,0x34,0x12,1,2,3,4,5,6,7,8,scenario == "legacy" ? 2 : 6,0,scenario == "legacy" ? 1 : 2,phoneEnabled ? 4 : 2,0,0]
        publishPhoneStatus()
        do { onEvent?(.ready(try DeviceInfo.decode(Data(bytes)), "Smartify Bracelet", scenario != "legacy")) }
        catch { onEvent?(.status(.idle, error.localizedDescription)) }
    }
    private func publishPhoneStatus() {
        guard scenario != "legacy" else { return }
        let bytes: [UInt8] = [1,phoneEnabled ? 3 : 0,phoneEnabled ? 1 : 0,phoneEnabled ? 1 : 0] + [UInt8](repeating:0,count:16)
        if let status = try? PhoneNotificationStatus.decode(Data(bytes)) { onEvent?(.phoneNotifications(status)) }
    }
    func setPhoneNotifications(_ enabled: Bool) {
        guard connected, scenario != "legacy" else { return }
        onEvent?(.phoneNotificationRequest(true, "Updating phone alerts…"))
        later {
            self.phoneEnabled = enabled
            self.publishInfo()
            self.onEvent?(.phoneNotificationRequest(false, nil))
        }
    }
    func sync() {
        guard connected, scenario != "legacy" else { return }
        syncCount += 1
        let round = syncCount
        onEvent?(.syncing)
        later {
            if self.scenario == "sync-failure" { self.disconnect(); return }
            do {
                let hasEvents = true
                let header: [UInt8] = [1,hasEvents ? 2 : 0,7,0,0,0,1,2,3,4,5,6,7,8,hasEvents ? 3 : 0,0,hasEvents ? 3 : 0,0,0,0]
                let snapshot=try SyncSnapshot.decode(Data(header),requestID:7,boot:0x0807060504030201)
                var events: [BraceletEvent]=[]
                if hasEvents {
                    for sequence: UInt8 in 1...3 {
                        let kind: UInt8 = self.scenario == "conflicting-events" && round > 1 && sequence == 3 ? 2 : (sequence == 3 ? 1 : 3)
                        let bytes: [UInt8] = [1,kind,1,0,sequence,0,0,0,0x34,0x12,0,0,(4-sequence)*30,0,0,0,sequence,0,0,0]
                        events.append(try BraceletEvent.decode(Data(bytes)))
                    }
                }
                self.onEvent?(.synchronized(snapshot,events,Date()))
            } catch { self.onEvent?(.status(.idle,error.localizedDescription)) }
        }
    }
    func refresh() { if connected { publishInfo() } }
    func write(_ data: Data) {
        if scenario == "prototype" {
            guard connected, data == Data([2]) else { return }
            later { self.onEvent?(.writeAcknowledged) }
            return
        }
        guard connected else { return }
        onEvent?(.writeAcknowledged)
        if scenario == "timeout" { return }
        later {
            var result = [UInt8](repeating: 0, count: 20)
            result[0] = 1; result[1] = 4
            result.replaceSubrange(2...5, with: data[2...5])
            if self.scenario == "busy" { result[6] = 3 }
            self.onEvent?(.result(Data(result)))
        }
    }
    func disconnect() {
        work?.cancel(); connected = false
        onEvent?(.status(.idle, "Connect to sync events and try a vibration."))
    }
    private func later(_ action: @escaping @MainActor () -> Void) {
        work?.cancel()
        work = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
            guard !Task.isCancelled else { return }; action()
        }
    }
}
#endif
