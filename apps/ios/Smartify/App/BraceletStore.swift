import Foundation
import Combine
import SmartifyCore

@MainActor final class BraceletStore: ObservableObject {
    @Published private(set) var phase: ConnectionPhase = .idle
    @Published private(set) var message = ""
    @Published private(set) var candidates: [BraceletCandidate] = []
    @Published private(set) var device: DeviceInfo?
    @Published private(set) var deviceName = "Your bracelet"
    @Published private(set) var outcome: PreviewOutcome = .idle
    @Published private(set) var simulated = false
    @Published private(set) var isPrototype = false
    @Published private(set) var refreshing = false
    @Published private(set) var savedAlarms = SavedBraceletAlarms()
    private let storageDirectory: URL
    private var syncQueue = EventSyncQueue()
    private var pollTask: Task<Void,Never>?
    private var foregroundActive = false
    private var waitingAlarms: [UUID] = []
    var isPhoneAlarmRinging: ((UUID) -> Bool)?
    @Published private(set) var phoneAlarmVibrationMessage: String?
    @Published private(set) var syncing = false
    @Published private(set) var syncAvailable = false
    @Published private(set) var syncedThisConnection = false
    @Published private(set) var syncFailure: String?
    @Published private(set) var syncMessage = "Connect to sync events."
    @Published private(set) var history = EventHistory()
    @Published private(set) var historySource: UInt32?
    @Published private(set) var storageMessage: String?
    @Published private(set) var phoneNotifications: PhoneNotificationStatus?
    @Published private(set) var phoneNotificationBusy = false
    @Published private(set) var phoneNotificationMessage: String?
    @Published private(set) var alertSettingsAvailable = false
    @Published private(set) var alertSettingsBusy = false
    @Published private(set) var alertPreferences = AlertPreferences()
    @Published private(set) var alertSettingsError: String?
    @Published private(set) var wakeAlarmAvailable = false
    @Published private(set) var wakeAlarmStatus: WakeAlarmStatus?
    @Published private(set) var wakeAlarmBusy = false
    @Published private(set) var wakeAlarmError: String?
    @Published private(set) var wakeAlarmMessage: String?
    @Published private(set) var wakeAlarmSaveCount = 0
    private var queuedWakeDate: Date?
    private var wakeAction: WakeAlarmRequest?
    var canEditWakeAlarm: Bool {
        isReady && wakeAlarmAvailable && wakeAlarmStatus != nil && !refreshing && !wakeAlarmBusy &&
        !syncing && !pending && !phoneNotificationBusy && !alertSettingsBusy
    }
    func readWakeAlarm() { if isReady { transport.readWakeAlarm() } }
    func saveWakeAlarm(_ date: Date) {
        guard canEditWakeAlarm else { return }
        guard date > Date(), date.timeIntervalSinceNow <= 604_800 else {
            wakeAlarmError="Choose a time within the next seven days."; return
        }
        queuedWakeDate=date
        startWakeAlarm(.sync(Date()))
    }
    func syncWakeTime() {
        guard canEditWakeAlarm else { return }
        queuedWakeDate=nil; startWakeAlarm(.sync(Date()))
    }
    func cancelWakeAlarm() {
        guard canEditWakeAlarm else { return }
        queuedWakeDate=nil; startWakeAlarm(.cancel)
    }
    private func startWakeAlarm(_ request: WakeAlarmRequest) {
        wakeAction=request; wakeAlarmBusy=true; wakeAlarmError=nil; wakeAlarmMessage=nil
        transport.setWakeAlarm(request)
    }
    private var alertArchive = AlertPreferencesArchive()
    private var alertArchiveReadable = true
    private var alertSettingsConfirmed = false
    private var alertSource: String? { alertArchive.selectedSource }
    private var alertPreferencesFile: AlertPreferencesFile {
        let directory=storageDirectory
        return .init(url:directory.appendingPathComponent(simulated ? "simulated-alert-settings.json" : "bracelet-alert-settings.json"))
    }
    var canEditAlertSettings: Bool {
        alertArchiveReadable && alertSource != nil && !isPrototype && (isReady ? alertSettingsAvailable && alertSettingsConfirmed : alertArchive.supportedSources.contains(alertSource!))
    }
    var alertSettingsLabel: String {
        if let alertSettingsError { return alertSettingsError }
        if isReady && !alertSettingsAvailable { return "Firmware update required" }
        if alertSettingsBusy { return alertSettingsConfirmed ? "Saving…" : "Loading settings…" }
        if !isReady, let source=alertSource, !alertArchive.supportedSources.contains(source) { return "Firmware update required" }
        if alertPreferences.pending { return "Waiting for bracelet" }
        if !isReady {
            guard let source=alertSource else { return "Connect your bracelet" }
            return alertArchive.supportedSources.contains(source) ? "Saved on iPhone" : "Firmware update required"
        }
        if !alertSettingsConfirmed { return "Pair your iPhone to manage bracelet alerts." }
        return "Saved"
    }
    private func loadAlertPreferences() {
        do {
            alertArchive=try alertPreferencesFile.load(); alertArchiveReadable=true
            alertPreferences=alertSource.flatMap { alertArchive.devices[$0] } ?? .init()
            alertSettingsError=nil
        } catch {
            alertArchiveReadable=false; alertPreferences = .init(); alertArchive = .init()
            alertSettingsError="Settings could not be opened. Restart Smartify to try again."
        }
    }
    @discardableResult private func saveAlertPreferences(_ preferences:AlertPreferences,confirmed:Bool=false) -> Bool {
        guard alertArchiveReadable, let source=alertSource else { return false }
        var archive=alertArchive; archive.devices[source]=preferences
        if confirmed { archive.supportedSources.insert(source) }
        do {
            try alertPreferencesFile.save(archive); alertArchive=archive; alertPreferences=preferences
            return true
        } catch { alertSettingsError="Couldn't save settings on your iPhone. Try again."; return false }
    }
    func setAlertSource(_ source:BraceletAlertSource,allowed:Bool) {
        guard canEditAlertSettings else { return }
        var preferences=alertPreferences; preferences.setSource(source,allowed:allowed)
        if saveAlertPreferences(preferences) {
            if source == .alarm && !allowed { clearWaitingAlarms("Bracelet alarm vibration is off.") }
            alertSettingsError=nil; flushAlertPreferences()
        }
    }
    func setIncomingCalls(_ allowed:Bool) {
        guard canEditAlertSettings else { return }
        var preferences=alertPreferences; preferences.setCalls(allowed)
        if saveAlertPreferences(preferences) { alertSettingsError=nil; flushAlertPreferences() }
    }
    func setAppAlert(_ identifier:String,allowed:Bool) {
        guard canEditAlertSettings, alertPreferences.apps[identifier] != nil else { return }
        var preferences=alertPreferences; preferences.setApp(identifier,allowed:allowed)
        if saveAlertPreferences(preferences) { alertSettingsError=nil; flushAlertPreferences() }
    }
    func retryAlertSettings() {
        guard canRefresh, alertSettingsAvailable else { return }
        alertSettingsError=nil; transport.setAlertSettings(.snapshot)
    }
    private func flushAlertPreferences() {
        guard canRefresh, alertSettingsAvailable, alertSettingsConfirmed, alertSettingsError == nil,
              let request=alertPreferences.nextEdit else { return }
        transport.setAlertSettings(request)
    }
    var canSetPhoneNotifications: Bool { isReady && device?.supportsPhoneNotifications == true && phoneNotifications != nil && (device?.canPreview == true || phoneNotifications?.enabled == true) && !pending && !syncing && !phoneNotificationBusy && !alertSettingsBusy && !refreshing && !wakeAlarmBusy }
    func setPhoneNotifications(_ enabled: Bool) {
        guard canSetPhoneNotifications else { return }
        transport.setPhoneNotifications(enabled)
    }
    var onSyncedEvents: (([SavedEvent], [SavedEvent], UInt32, Bool) -> Void)?
    private var historyReadable = true
    private var historyFile: EventHistoryFile {
        let directory=storageDirectory
        return EventHistoryFile(url:directory.appendingPathComponent(simulated ? "simulated-events.json" : "bracelet-events.json"))
    }
    var savedHistory: DeviceHistory? { isPrototype ? nil : historySource.flatMap { history.device($0) } }
    var receiverTitle: String {
        guard isReady, syncAvailable, syncedThisConnection else { return savedHistory == nil ? "Household alerts" : "Last known status" }
        guard let saved=savedHistory else { return "Household alerts" }
        return saved.receiver.label
    }
    private func loadHistory() {
        do {
            history=try historyFile.load(); historySource=history.devices.first?.source
            storageMessage=nil; historyReadable=true
        } catch {
            history=EventHistory(); historySource=nil; historyReadable=false
            storageMessage="History could not be opened. Restart Smartify to try again."
        }
    }
    private var transport: any BraceletTransport
    private var transaction = PreviewTransaction()
    private var prototype = PrototypeLink()
    private var expiry: Task<Void, Never>?
    private var requestID: UInt32 = 0
    var isReady: Bool { phase == .ready && (device != nil || isPrototype) }
    var pending: Bool { outcome == .waiting }
    var canPreview: Bool { isReady && (isPrototype || device?.canPreview == true) && !pending && !syncing && !phoneNotificationBusy && !alertSettingsBusy && !refreshing && !wakeAlarmBusy }
    var working: Bool { phase == .scanning || phase == .connecting }
    var statusTitle: String {
        switch phase {
        case .ready: "Connected"
        case .scanning: "Searching"
        case .connecting: "Connecting"
        case .unavailable: "Bluetooth unavailable"
        case .idle: "Not connected"
        case .firmwareUpdate: "Firmware update needed"
        }
    }
    var connectionTitle: String {
        isReady && device?.mode == .setup ? "Connected for setup" : statusTitle
    }
    var previewMessage: String {
        if simulated, outcome == .accepted { return "Demo request accepted" }
        return outcome.message
    }
    init(transport: (any BraceletTransport)? = nil, storageDirectory: URL? = nil) {
        var directory = storageDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Smartify")
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--simulate-bracelet"), let index = args.firstIndex(of: "--test-session"),
           args.indices.contains(index + 1), let session = UUID(uuidString: args[index + 1]) {
            directory = FileManager.default.temporaryDirectory.appendingPathComponent(session.uuidString)
        }
        #endif
        self.storageDirectory = directory
        self.transport = transport ?? CoreBluetoothTransport()
        loadHistory(); loadAlertPreferences(); loadSavedAlarms(); bind()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--simulate-bracelet") { setSimulation(true) }
        #endif
    }
    private func bind() { transport.onEvent = { [weak self] event in self?.receive(event) } }
    func scan() {
        guard !isReady, !working else { return }
        candidates = []; phase = .scanning; message = "Starting Bluetooth…"; transport.scan()
    }
    func connect(_ candidate: BraceletCandidate) {
        guard !isReady, phase != .connecting else { return }
        transaction = PreviewTransaction(); outcome = .idle; transport.connect(candidate.id)
    }
    var canRefresh: Bool { isReady && !pending && !syncing && !refreshing && !alertSettingsBusy && !phoneNotificationBusy && !wakeAlarmBusy }
    func refresh() { guard canRefresh else { return }; transport.refresh() }
    func foreground() {
        guard !foregroundActive else { return }
        foregroundActive = true
        transport.resume()
        if isReady {
            syncQueue.request()
            drainSync()
        }
        startFallbackPolling()
    }

    private func startFallbackPolling() {
        pollTask?.cancel()
        guard foregroundActive, isReady, syncAvailable, transport.needsEventPolling else { return }
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(8)) } catch { return }
                guard let self, self.foregroundActive, self.isReady, self.transport.needsEventPolling else { return }
                if self.canRefresh && self.transport.eventChannelAvailable {
                    self.syncQueue.request()
                    self.drainSync()
                }
            }
        }
    }

    private func drainSync() {
        if syncQueue.beginIfPossible(canRefresh && syncAvailable && transport.eventChannelAvailable) {
            transport.sync()
        }
    }

    private var savedAlarmsURL: URL {
        storageDirectory.appendingPathComponent(simulated ? "simulated-bracelet-alarms.json" : "bracelet-alarms.json")
    }
    var savedWakeAlarm: SavedBraceletAlarms.Entry? {
        guard !isPrototype, let source = device?.sourceID ?? savedAlarms.selectedSource else { return nil }
        return savedAlarms.devices[String(source)]
    }

    private func loadSavedAlarms() {
        savedAlarms = (try? JSONDecoder().decode(SavedBraceletAlarms.self, from: Data(contentsOf: savedAlarmsURL))) ?? .init()
    }

    private func cacheWakeAlarm(_ status: WakeAlarmStatus) {
        guard let source = device?.sourceID else { return }
        var cache = savedAlarms
        cache.confirm(source: source, alarmDate: status.alarmDate, at: Date())
        persistAlarmCache(cache)
    }

    private func selectAlarmSource(_ source: UInt32?) {
        guard savedAlarms.selectedSource != source else { return }
        var cache = savedAlarms
        cache.select(source)
        persistAlarmCache(cache)
    }

    private func persistAlarmCache(_ cache: SavedBraceletAlarms) {
        savedAlarms = cache
        do {
            try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(cache).write(to: savedAlarmsURL, options: .atomic)
        } catch { wakeAlarmError = "Couldn’t save the alarm on this iPhone." }
    }

    func disconnect() {
        clearWaitingAlarms("Bracelet not connected.")
        transport.disconnect()
    }

    func background() {
        clearWaitingAlarms()
        foregroundActive = false
        pollTask?.cancel()
        pollTask = nil
        transport.suspend()
    }
    func preview(alarm:Bool=false) {
        if isPrototype {
            guard canPreview else { return }
            do {
                let data=try prototype.begin(.medium,now:ProcessInfo.processInfo.systemUptime)
                outcome=prototype.outcome
                expiry?.cancel()
                expiry=Task { @MainActor [weak self] in
                    do { try await Task.sleep(for:.seconds(3)) } catch { return }
                    guard let self, !Task.isCancelled else { return }
                    self.prototype.expire(now:ProcessInfo.processInfo.systemUptime)
                    self.outcome=self.prototype.outcome
                    if self.outcome == .unconfirmed { self.transport.invalidateSession() }
                }
                transport.write(data)
            } catch { message=error.localizedDescription }
            return
        }
        guard canPreview, let device else { return }
        guard requestID < UInt32.max else { transport.invalidateSession(); return }
        requestID += 1
        do {
            let data = try transaction.begin(requestID: requestID, device: device, now: ProcessInfo.processInfo.systemUptime,alarm:alarm && alertSettingsAvailable)
            outcome = transaction.outcome
            expiry?.cancel()
            expiry = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.transaction.expire(now: ProcessInfo.processInfo.systemUptime)
                self.outcome = self.transaction.outcome
            }
            transport.write(data)
        } catch { message = error.localizedDescription }
    }
    func updatePhoneAlarms(ringing: Set<UUID>, started: [UUID]) {
        if !waitingAlarms.isEmpty {
            waitingAlarms.removeAll { !ringing.contains($0) }
            if waitingAlarms.isEmpty { phoneAlarmVibrationMessage = nil }
        }
        for id in started where ringing.contains(id) {
            guard isReady else { phoneAlarmVibrationMessage = "Bracelet not connected."; return }
            guard isPrototype || device?.canPreview == true else {
                phoneAlarmVibrationMessage = "Bracelet vibration unavailable."; return
            }
            guard isPrototype || alertPreferences.allowed(.alarm) else {
                phoneAlarmVibrationMessage = "Bracelet alarm vibration is off."; return
            }
            guard !waitingAlarms.contains(id) else { continue }
            waitingAlarms.append(id)
            phoneAlarmVibrationMessage = "Waiting to vibrate…"
        }
        drainWaitingAlarms(observedRinging: ringing)
    }

    private func clearWaitingAlarms(_ message: String? = nil) {
        guard !waitingAlarms.isEmpty else { return }
        waitingAlarms.removeAll()
        phoneAlarmVibrationMessage = message
    }

    private func drainWaitingAlarms(observedRinging: Set<UUID>? = nil) {
        guard !waitingAlarms.isEmpty else { return }
        guard isPrototype || alertPreferences.allowed(.alarm) else {
            clearWaitingAlarms("Bracelet alarm vibration is off."); return
        }
        guard canPreview, transport.eventChannelAvailable else { return }
        while !waitingAlarms.isEmpty {
            let alarm = waitingAlarms.removeFirst()
            let ringing = observedRinging?.contains(alarm) ?? (isPhoneAlarmRinging?(alarm) == true)
            guard ringing else { continue }
            phoneAlarmVibrationMessage = simulated ? "Demo vibration requested." : "Bracelet vibration requested."
            preview(alarm: true)
            return
        }
        phoneAlarmVibrationMessage = nil
    }
    private func receive(_ event: TransportEvent) {
        defer {
            drainWaitingAlarms()
            drainSync()
        }
        switch event {
        case .refreshing(let busy): refreshing=busy
        case .information(let info): device=info
        case .eventsChanged: syncQueue.request()
        case .pollingChanged: startFallbackPolling()
        case .syncFailed(let text): syncing=false; refreshing=false; syncFailure=text; syncMessage=text
        case .status(let phase, let message):
            self.phase = phase; self.message = message
            if phase != .ready {
                clearWaitingAlarms("Bracelet not connected.")
                refreshing=false; syncQueue.clear(); pollTask?.cancel()
                if isPrototype { prototype.disconnect(); outcome=prototype.outcome }
                isPrototype=false
                wakeAlarmAvailable=false; wakeAlarmStatus=nil; wakeAlarmBusy=false
                queuedWakeDate=nil; wakeAction=nil; wakeAlarmMessage=nil
                alertSettingsAvailable=false; alertSettingsBusy=false; alertSettingsConfirmed=false
                if syncing { syncMessage="Sync interrupted. Reconnect."; syncFailure=syncMessage }
                syncing=false; syncAvailable=false; syncedThisConnection=false
                device = nil; deviceName = "Your bracelet"
                phoneNotifications = nil; phoneNotificationBusy = false
                if transaction.isPending { transaction.disconnect(); outcome = transaction.outcome }
                expiry?.cancel()
            }
            if phase == .unavailable || phase == .firmwareUpdate || (phase == .idle && message != "Choose your bracelet below.") { candidates = [] }
        case .found(let candidate):
            if let index = candidates.firstIndex(where: { $0.id == candidate.id }) { candidates[index] = candidate }
            else { candidates.append(candidate) }
        case .prototypeReady(let name, let state):
            if !isPrototype { clearWaitingAlarms() }
            do { try prototype.connect(state) }
            catch { transport.invalidateSession(); return }
            selectAlarmSource(nil)
            phase = .ready; isPrototype=true; device=nil; deviceName=name; candidates=[]
            message="Prototype connected"; outcome = .idle
            syncAvailable=false; syncedThisConnection=false; syncFailure=nil
            syncMessage="Event sync unavailable."
        case .ready(let info, let name, let supportsSync):
            if device?.sourceID != info.sourceID || device?.bootSession != info.bootSession { clearWaitingAlarms() }
            isPrototype=false
            selectAlarmSource(info.sourceID)
            let source=String(info.sourceID)
            if alertSource != source {
                alertArchive.selectedSource=source
                alertPreferences=alertArchive.devices[source] ?? .init()
                alertSettingsConfirmed=false
            }
            if alertArchiveReadable { alertSettingsError=nil; saveAlertPreferences(alertPreferences) }
            phase = .ready; device = info; deviceName = name; candidates = []
            message = ""
            historySource=info.sourceID; syncAvailable=supportsSync; syncedThisConnection=false; syncFailure=nil
            if supportsSync { syncQueue.request(); startFallbackPolling() }
            else { syncMessage="Update bracelet firmware to sync events." }
        case .syncing:
            syncing=true; syncMessage="Syncing events…"
        case .synchronized(let snapshot, let events, let capturedAt):
            guard isReady, let device, snapshot.boot == device.bootSession else { return }
            syncing=false
            guard historyReadable else { syncMessage="History could not be opened. Restart Smartify to try again."; return }
            var updated=history
            do {
                try updated.merge(source:device.sourceID,snapshot:snapshot,events:events,capturedAt:capturedAt)
            } catch {
                transport.invalidateSession()
                message=error.localizedDescription; syncMessage=message; syncFailure=message
                return
            }
            do {
                let previous = history.device(device.sourceID)?.events ?? []
                try historyFile.save(updated)
                history=updated; historySource=device.sourceID; storageMessage=nil; syncedThisConnection=true; syncFailure=nil
                syncMessage="Up to date"
                onSyncedEvents?(previous, updated.device(device.sourceID)?.events ?? [], device.sourceID, simulated)
                flushAlertPreferences()
            } catch {
                syncMessage="Couldn’t save events. Tap Sync now to try again."
                syncFailure=syncMessage
            }
        case .result(let data):
            guard isReady else { return }
            do {
                let matched = transaction.receive(try CommandResult.decode(data), now: ProcessInfo.processInfo.systemUptime)
                outcome = transaction.outcome
                if matched || !transaction.isPending { expiry?.cancel() }
            } catch { transport.invalidateSession(); message = error.localizedDescription }
        case .phoneNotifications(let status): phoneNotifications = status
        case .phoneNotificationRequest(let busy, let message):
            phoneNotificationBusy = busy; phoneNotificationMessage = message
        case .writeAcknowledged:
            if isPrototype {
                prototype.acknowledge(now:ProcessInfo.processInfo.systemUptime)
                outcome=prototype.outcome; expiry?.cancel()
                if outcome == .unconfirmed { transport.invalidateSession() }
            } else { transaction.writeAcknowledged() }
        case .wakeAlarmAvailable(let available): wakeAlarmAvailable=available
        case .wakeAlarmStatus(let status): wakeAlarmStatus=status; cacheWakeAlarm(status)
        case .wakeAlarmRequest(let busy, let error):
            wakeAlarmBusy=busy; wakeAlarmError=error
            guard !busy else { return }
            if error != nil { queuedWakeDate=nil; wakeAction=nil; return }
            if let date=queuedWakeDate {
                queuedWakeDate=nil; startWakeAlarm(.set(date)); return
            }
            if let action=wakeAction {
                switch action {
                case .sync: wakeAlarmMessage="Time synced"
                case .set: wakeAlarmMessage="Saved on bracelet"; wakeAlarmSaveCount += 1
                case .cancel: wakeAlarmMessage="Alarm canceled"
                }
            }
            wakeAction=nil
        case .channelIdle: flushAlertPreferences()
        case .alertSettingsAvailable(let available):
            alertSettingsAvailable=available
            if !available, isReady, let source=alertSource, device != nil {
                alertArchive.supportedSources.remove(source)
                saveAlertPreferences(alertPreferences)
            }
        case .alertSettingsBusy(let busy): alertSettingsBusy=busy
        case .alertSettingsFailed(let message): alertSettingsBusy=false; alertSettingsError=message
        case .alertSettings(let output):
            guard isReady, let device, alertSource==String(device.sourceID) else { return }
            guard !output.needsRefresh else { return }
            var preferences=alertPreferences
            if output.request == .snapshot {
                preferences.merge(callsAllowed:output.status.callsAllowed,sourceMask:output.status.sourceMask,blocked:Set(output.blocked.map(\.identifier)),apps:output.apps)
            } else { preferences.confirm(output.request) }
            if saveAlertPreferences(preferences,confirmed:true) {
                alertSettingsConfirmed=true
                if alertSettingsError == nil { flushAlertPreferences() }
            }
        }
    }
    #if DEBUG
    func setSimulation(_ enabled: Bool) {
        clearWaitingAlarms()
        if simulated { transport.disconnect() } else { transport.suspend() }
        transport.onEvent = nil; expiry?.cancel(); syncQueue.clear()
        transaction = PreviewTransaction(); outcome = .idle; requestID = 0
        simulated = enabled; syncing=false; syncAvailable=false; syncedThisConnection=false; syncFailure=nil; syncMessage="Connect to sync events."; loadHistory(); loadAlertPreferences(); loadSavedAlarms(); alertSettingsConfirmed=false; alertSettingsAvailable=false; alertSettingsBusy=false; phase = .idle; device = nil; candidates = []
        let args = ProcessInfo.processInfo.arguments
        let scenario = args.firstIndex(of: "--scenario").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? "normal"
        transport = enabled ? MockBraceletTransport(scenario: scenario) : CoreBluetoothTransport()
        message = ""; bind()
    }
    #endif
}
