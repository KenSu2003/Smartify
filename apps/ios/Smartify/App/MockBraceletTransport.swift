#if DEBUG
import Foundation
import SmartifyCore

@MainActor final class MockBraceletTransport: BraceletTransport {
    var onEvent: ((TransportEvent) -> Void)?
    private let id = UUID()
    private var work: Task<Void, Never>?
    private var wakeWork: Task<Void, Never>?
    private var wakeBusy = false
    private var wakeClockValid = false
    private var wakeUTC: UInt32 = 0
    private var wakeRevision: UInt32 = 0
    private var wakeID: UInt32 = 0
    private var wakeOperation: UInt8 = 0
    private var settingsWork: Task<Void, Never>?
    private var settingsBusy = false
    private var settingsFailed = false
    private var syncBusy = false
    private var masterBusy = false
    private var vibrationBusy = false
    private var synced = false
    private var settingsSnapshotPending = false
    private var callsAllowed = true
    private var sourceMask:UInt8=15
    private var mutedApps: Set<String> = []
    private var policyRevision: UInt32 = 1
    private var settingsRequestID: UInt32 = 0
    private let catalog: [(String,String)] = [
        ("com.apple.MobileSMS","Messages"),
        ("net.whatsapp.WhatsApp","WhatsApp"),
        ("com.apple.mobilemail","Mail")
    ]
    private var connected = false
    private var syncCount = 0
    private var phoneEnabled = false
    var keepsBackgroundConnection: Bool { connected && phoneEnabled }
    private let scenario: String
    private struct StoredPolicy: Codable {
        let callsAllowed: Bool
        let sourceMask: UInt8?
        let mutedApps: Set<String>
        let revision: UInt32
    }
    private var policyKey: String { "smartify-simulated-alert-policy-" + scenario }
    init(scenario: String = "normal") {
        self.scenario = scenario
        if let data=UserDefaults.standard.data(forKey:policyKey),
           let policy=try? JSONDecoder().decode(StoredPolicy.self,from:data) {
            callsAllowed=policy.callsAllowed; sourceMask=policy.sourceMask ?? 15; mutedApps=policy.mutedApps; policyRevision=policy.revision
        }
    }
    private func savePolicy() {
        let policy=StoredPolicy(callsAllowed:callsAllowed,sourceMask:sourceMask,mutedApps:mutedApps,revision:policyRevision)
        if let data=try? JSONEncoder().encode(policy) { UserDefaults.standard.set(data,forKey:policyKey) }
    }
    var needsEventPolling: Bool { false }
    var eventChannelAvailable: Bool { connected && !syncBusy && !settingsBusy && !masterBusy && !vibrationBusy && !wakeBusy }
    private var resumeAfterBackground = false
    private var liveEventArrived = false
    private var eventWork: Task<Void,Never>?
    func resume() {
        if resumeAfterBackground {
            resumeAfterBackground = false
            connect(id)
        }
    }
    func suspend() {
        if !keepsBackgroundConnection {
            let shouldResume = connected
            disconnect()
            resumeAfterBackground = shouldResume
        }
    }
    func scan() {
        connected = false; cancelSettings()
        if scenario == "radio-off" { onEvent?(.status(.unavailable, "Turn on Bluetooth, then scan again.")); return }
        onEvent?(.status(.scanning, "Looking for your bracelet…"))
        later {
            self.onEvent?(.found(.init(id: self.id, name: "Smartify Bracelet", signal: -42)))
            self.onEvent?(.status(.idle, "Choose your bracelet below."))
        }
    }
    func connect(_ id: UUID) {
        guard id == self.id else { return }
        synced=false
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
        let bytes: [UInt8] = [1,3,scenario == "live-events" ? 0x79 : 0x78,0x56,0x34,0x12,1,2,3,4,5,6,7,8,scenario == "legacy" ? 2 : 6,0,scenario == "legacy" ? 1 : 2,phoneEnabled ? 4 : 2,0,0]
        publishPhoneStatus()
        do { onEvent?(.ready(try DeviceInfo.decode(Data(bytes)), "Smartify Bracelet", scenario != "legacy")) }
        catch { onEvent?(.status(.idle, error.localizedDescription)) }
        onEvent?(.alertSettingsAvailable(supportsSettings))
        onEvent?(.wakeAlarmAvailable(supportsSettings))
        if supportsSettings { readWakeAlarm() }
    }
    private func publishPhoneStatus() {
        guard scenario != "legacy" else { return }
        let bytes: [UInt8] = [1,phoneEnabled ? 3 : 0,phoneEnabled ? 1 : 0,1] + [UInt8](repeating:0,count:16)
        if let status = try? PhoneNotificationStatus.decode(Data(bytes)) { onEvent?(.phoneNotifications(status)) }
    }
    func setPhoneNotifications(_ enabled: Bool) {
        guard connected, supportsSettings, !settingsBusy, !syncBusy, !masterBusy, !vibrationBusy, !wakeBusy else { return }
        masterBusy=true
        onEvent?(.phoneNotificationRequest(true, "Updating phone alerts…"))
        later {
            self.phoneEnabled = enabled
            self.masterBusy=false
            self.onEvent?(.phoneNotificationRequest(false, nil))
            self.publishInfo()
            self.settingsSnapshotPending=true; self.startSettingsSnapshot()
        }
    }
    func sync() {
        guard connected, supportsSettings, !settingsBusy, !syncBusy, !masterBusy, !vibrationBusy, !wakeBusy else { return }
        syncBusy=true
        syncCount += 1
        let round = syncCount
        onEvent?(.syncing)
        let duration: Duration = scenario == "alarm-during-sync" && round == 2 ? .seconds(24) : .milliseconds(450)
        later(after: duration) {
            if self.scenario == "sync-failure" { self.disconnect(); return }
            do {
                let count: UInt8 = self.liveEventArrived ? 4 : 3
                let header: [UInt8] = [1,2,7,0,0,0,1,2,3,4,5,6,7,8,count,0,count,0,0,0]
                let snapshot=try SyncSnapshot.decode(Data(header),requestID:7,boot:0x0807060504030201)
                var events: [BraceletEvent]=[]
                do {
                    for sequence: UInt8 in 1...count {
                        let kind: UInt8 = self.scenario == "conflicting-events" && round > 1 && sequence == 3 ? 2 : (sequence == 4 ? 2 : sequence == 3 ? 1 : 3)
                        let bytes: [UInt8] = [1,kind,1,0,sequence,0,0,0,0x34,0x12,0,0,(4-sequence)*30,0,0,0,sequence,0,0,0]
                        events.append(try BraceletEvent.decode(Data(bytes)))
                    }
                }
                self.syncBusy=false; self.synced=true
                self.onEvent?(.synchronized(snapshot,events,Date()))
                self.settingsSnapshotPending=true; self.startSettingsSnapshot()
                if self.scenario == "live-events" && !self.liveEventArrived && self.eventWork == nil {
                    self.eventWork=Task { @MainActor [weak self] in
                        do { try await Task.sleep(for:.seconds(2)) } catch { return }
                        guard let self, self.connected else { return }
                        self.liveEventArrived=true
                        self.onEvent?(.eventsChanged)
                    }
                }
            } catch { self.onEvent?(.status(.idle,error.localizedDescription)) }
        }
    }
    func refresh() {
        guard connected, !settingsBusy, !syncBusy, !masterBusy, !vibrationBusy, !wakeBusy else { return }
        settingsFailed=false; settingsSnapshotPending=true
        onEvent?(.refreshing(true))
        later {
            self.onEvent?(.eventsChanged)
            self.onEvent?(.refreshing(false))
        }
    }
    func write(_ data: Data) {
        if scenario == "prototype" {
            guard connected, data == Data([2]) else { return }
            later { self.onEvent?(.writeAcknowledged) }
            return
        }
        guard connected, !settingsBusy, !syncBusy, !masterBusy, !vibrationBusy, !wakeBusy else { return }
        vibrationBusy=true
        onEvent?(.writeAcknowledged)
        if scenario == "timeout" {
            work=Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.milliseconds(3200)) } catch { return }
                guard let self, !Task.isCancelled, self.connected else { return }
                self.vibrationBusy=false; self.onEvent?(.channelIdle); self.startSettingsSnapshot()
            }
            return
        }
        later {
            var result = [UInt8](repeating: 0, count: 20)
            result[0] = 1; result[1] = data[1]
            result.replaceSubrange(2...5, with: data[2...5])
            if self.scenario == "busy" { result[6] = 3 }
            if data[1]==7 && self.sourceMask & 8==0 { result[6]=6 }
            self.vibrationBusy=false
            self.onEvent?(.result(Data(result)))
            self.onEvent?(.channelIdle)
            self.startSettingsSnapshot()
        }
    }
    func readWakeAlarm() {
        guard connected, supportsSettings else { return }
        var b=[UInt8](repeating:0,count:20)
        b[0]=1; b[2]=wakeOperation
        b[3]=(wakeClockValid ? 1:0) | (wakeUTC != 0 ? 2:0) | (sourceMask & 8)
        let values:[(Int,UInt32)]=[(4,wakeID),(8,wakeRevision),(12,wakeClockValid ? UInt32(Date().timeIntervalSince1970):0),(16,wakeUTC)]
        for (offset,value) in values { for i in 0..<4 { b[offset+i]=UInt8(truncatingIfNeeded:value>>(8*i)) } }
        if let status=try? WakeAlarmStatus.decode(Data(b)) { onEvent?(.wakeAlarmStatus(status)) }
    }
    func setWakeAlarm(_ request: WakeAlarmRequest) {
        guard connected, supportsSettings, !settingsBusy, !syncBusy, !masterBusy, !vibrationBusy, !wakeBusy else {
            onEvent?(.wakeAlarmRequest(false,WakeAlarmError.busy.localizedDescription)); return
        }
        wakeBusy=true; onEvent?(.wakeAlarmRequest(true,nil))
        wakeWork=Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.milliseconds(250)) } catch { return }
            guard let self, !Task.isCancelled, self.connected else { return }
            if self.scenario == "wake-storage" {
                self.wakeBusy=false
                self.onEvent?(.wakeAlarmRequest(false,"Couldn’t save the bracelet alarm. Try again.")); return
            }
            self.wakeID += 1
            switch request {
            case .sync:
                self.wakeOperation=1; self.wakeClockValid=true
                if self.wakeUTC != 0 && self.wakeUTC <= UInt32(Date().timeIntervalSince1970) {
                    self.wakeUTC=0; self.wakeRevision += 1
                }
            case .set(let date):
                self.wakeOperation=2; self.wakeUTC=UInt32(date.timeIntervalSince1970); self.wakeRevision += 1
            case .cancel:
                self.wakeOperation=3
                if self.wakeUTC != 0 { self.wakeRevision += 1; self.wakeUTC=0 }
            }
            self.wakeBusy=false; self.readWakeAlarm()
            self.onEvent?(.wakeAlarmRequest(false,nil)); self.onEvent?(.channelIdle)
            self.startSettingsSnapshot()
        }
    }
    func invalidateSession() { disconnect() }
    func disconnect() {
        eventWork?.cancel(); eventWork=nil; resumeAfterBackground=false
        wakeWork?.cancel(); wakeBusy=false

        work?.cancel(); connected = false; cancelSettings()
        syncBusy=false; masterBusy=false; vibrationBusy=false; synced=false
        onEvent?(.status(.idle, ""))
    }
    private var supportsSettings: Bool { !["legacy","prototype","incompatible"].contains(scenario) }
    private func cancelSettings() {
        settingsWork?.cancel(); settingsWork=nil; settingsBusy=false; settingsSnapshotPending=false; settingsFailed=false
        onEvent?(.alertSettingsBusy(false));
    }
    private func startSettingsSnapshot() {
        guard settingsSnapshotPending, synced, connected, supportsSettings,
              !settingsBusy, !settingsFailed, !syncBusy, !masterBusy, !vibrationBusy, !wakeBusy else { return }
        settingsSnapshotPending=false
        setAlertSettings(.snapshot)
    }
    func setAlertSettings(_ request: AlertSettingsRequest) {
        guard connected, supportsSettings, !settingsBusy, !syncBusy, !masterBusy, !vibrationBusy, !wakeBusy else {
            onEvent?(.alertSettingsFailed(AlertSettingsError.busy.localizedDescription)); return
        }
        if request == .snapshot { settingsSnapshotPending=false }
        settingsFailed=false; settingsBusy=true; onEvent?(.alertSettingsBusy(true))
        settingsWork=Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.milliseconds(250)) } catch { return }
            guard let self, !Task.isCancelled, self.connected else { return }
            do {
                if ["settings-storage","settings-storage-error"].contains(self.scenario), request != .snapshot { throw AlertSettingsError.storage }
                let operation: UInt8
                switch request {
                case .snapshot: operation=1
                case .setSources(let mask):
                    guard mask&0xf0==0 else { throw AlertSettingsError.invalid }
                    operation=8; self.sourceMask=mask; self.policyRevision &+= 1
                case .setCalls(let allowed):
                    operation=4; self.callsAllowed=allowed; self.policyRevision &+= 1
                case .setApp(let identifier,let allowed):
                    guard (1...255).contains(identifier.utf8.count), !identifier.utf8.contains(0) else { throw AlertSettingsError.invalid }
                    operation=7
                    if allowed { self.mutedApps.remove(identifier) }
                    else {
                        if self.scenario == "settings-full" { throw AlertSettingsError.full }
                        guard self.mutedApps.contains(identifier) || self.mutedApps.count < 16 else { throw AlertSettingsError.full }
                        self.mutedApps.insert(identifier)
                    }
                    self.policyRevision &+= 1
                }
                if request != .snapshot { self.savePolicy() }
                self.settingsRequestID &+= 1
                var bytes=[UInt8](repeating:0,count:20)
                bytes[0]=1; bytes[1]=operation; bytes[7]=self.callsAllowed ? 1:0; bytes[18]=self.sourceMask
                bytes[8]=UInt8(self.catalog.count); bytes[9]=UInt8(self.mutedApps.count); bytes[10]=1
                for i in 0..<4 {
                    bytes[2+i]=UInt8(truncatingIfNeeded:self.settingsRequestID>>(8*i))
                    bytes[14+i]=UInt8(truncatingIfNeeded:self.policyRevision>>(8*i))
                }
                let status=try AlertSettingsStatus.decode(Data(bytes))
                let apps=self.catalog.map { AlertAppRecord(identifier:$0.0,name:$0.1,allowed:!self.mutedApps.contains($0.0)) }
                let blocked=self.mutedApps.sorted().map { AlertAppRecord(identifier:$0,name:"",allowed:false) }
                self.settingsBusy=false; self.settingsWork=nil
                self.onEvent?(.alertSettingsBusy(false))
                self.onEvent?(.alertSettings(.init(request:request,status:status,apps:apps,blocked:blocked)))
                self.startSettingsSnapshot()
            } catch {
                self.settingsBusy=false; self.settingsFailed=true; self.settingsWork=nil; self.settingsSnapshotPending=false
                self.onEvent?(.alertSettingsBusy(false)); self.onEvent?(.alertSettingsFailed(error.localizedDescription))
            }
        }
    }
    private func later(after delay: Duration = .milliseconds(450), _ action: @escaping @MainActor () -> Void) {
        work?.cancel()
        work = Task { @MainActor in
            do { try await Task.sleep(for: delay) } catch { return }
            guard !Task.isCancelled else { return }; action()
        }
    }
}
#endif
