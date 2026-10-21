import Foundation
import Combine
import SmartifyCore

@MainActor final class BraceletStore: ObservableObject {
    @Published private(set) var phase: ConnectionPhase = .idle
    @Published private(set) var message = "Connect to sync events and try a vibration."
    @Published private(set) var candidates: [BraceletCandidate] = []
    @Published private(set) var device: DeviceInfo?
    @Published private(set) var deviceName = "Your bracelet"
    @Published private(set) var outcome: PreviewOutcome = .idle
    @Published private(set) var simulated = false
    @Published private(set) var isPrototype = false
    @Published private(set) var syncing = false
    @Published private(set) var syncAvailable = false
    @Published private(set) var syncedThisConnection = false
    @Published private(set) var syncFailure: String?
    @Published private(set) var syncMessage = "Connect to sync your bracelet."
    @Published private(set) var history = EventHistory()
    @Published private(set) var historySource: UInt32?
    @Published private(set) var storageMessage: String?
    @Published private(set) var phoneNotifications: PhoneNotificationStatus?
    @Published private(set) var phoneNotificationBusy = false
    @Published private(set) var phoneNotificationMessage: String?
    var canSetPhoneNotifications: Bool { isReady && device?.supportsPhoneNotifications == true && phoneNotifications != nil && (device?.canPreview == true || phoneNotifications?.enabled == true) && !pending && !syncing && !phoneNotificationBusy }
    func setPhoneNotifications(_ enabled: Bool) {
        guard canSetPhoneNotifications else { return }
        transport.setPhoneNotifications(enabled)
    }
    var onSyncedEvents: (([SavedEvent], [SavedEvent], UInt32, Bool) -> Void)?
    private var historyReadable = true
    private var historyFile: EventHistoryFile {
        let directory=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Smartify")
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
    var canPreview: Bool { isReady && (isPrototype || device?.canPreview == true) && !pending && !syncing && !phoneNotificationBusy }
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
        if simulated, outcome == .accepted { return "Demo complete" }
        return outcome.message
    }
    init() {
        transport = CoreBluetoothTransport()
        loadHistory(); bind()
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
    func refresh() { guard isReady, !pending, !syncing else { return }; transport.refresh() }
    func disconnect() { transport.disconnect() }
    func background() { if !transport.keepsBackgroundConnection && (isReady || working || !candidates.isEmpty) { disconnect() } }
    func preview() {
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
                    if self.outcome == .unconfirmed { self.transport.disconnect() }
                }
                transport.write(data)
            } catch { message=error.localizedDescription }
            return
        }
        guard canPreview, let device else { return }
        guard requestID < UInt32.max else { disconnect(); return }
        requestID += 1
        do {
            let data = try transaction.begin(requestID: requestID, device: device, now: ProcessInfo.processInfo.systemUptime)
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
    func requestAlarmVibration() -> String {
        guard isReady else { return "Bracelet not connected." }
        guard canPreview else { return "Bracelet busy. The iPhone alarm is active." }
        preview()
        return simulated ? "Demo vibration requested." : "Bracelet vibration requested."
    }
    private func receive(_ event: TransportEvent) {
        switch event {
        case .status(let phase, let message):
            self.phase = phase; self.message = message
            if phase != .ready {
                if isPrototype { prototype.disconnect(); outcome=prototype.outcome }
                isPrototype=false
                if syncing { syncMessage="Sync interrupted. Saved events are available."; syncFailure=syncMessage }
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
            do { try prototype.connect(state) }
            catch { transport.disconnect(); return }
            phase = .ready; isPrototype=true; device=nil; deviceName=name; candidates=[]
            message="Vibration tests are available on this prototype."; outcome = .idle
            syncAvailable=false; syncedThisConnection=false; syncFailure=nil
            syncMessage="Event history is unavailable on this prototype."
        case .ready(let info, let name, let supportsSync):
            isPrototype=false
            phase = .ready; device = info; deviceName = name; candidates = []
            message = ""
            historySource=info.sourceID; syncAvailable=supportsSync; syncedThisConnection=false; syncFailure=nil
            if supportsSync { transport.sync() }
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
                transport.disconnect()
                message=error.localizedDescription; syncMessage=message; syncFailure=message
                return
            }
            do {
                let previous = history.device(device.sourceID)?.events ?? []
                try historyFile.save(updated)
                history=updated; historySource=device.sourceID; storageMessage=nil; syncedThisConnection=true; syncFailure=nil
                syncMessage="Up to date"
                onSyncedEvents?(previous, updated.device(device.sourceID)?.events ?? [], device.sourceID, simulated)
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
            } catch { transport.disconnect(); message = error.localizedDescription }
        case .phoneNotifications(let status): phoneNotifications = status
        case .phoneNotificationRequest(let busy, let message): phoneNotificationBusy = busy; phoneNotificationMessage = message
        case .writeAcknowledged:
            if isPrototype {
                prototype.acknowledge(now:ProcessInfo.processInfo.systemUptime)
                outcome=prototype.outcome; expiry?.cancel()
                if outcome == .unconfirmed { transport.disconnect() }
            } else { transaction.writeAcknowledged() }
        }
    }
    #if DEBUG
    func setSimulation(_ enabled: Bool) {
        transport.disconnect(); transport.onEvent = nil; expiry?.cancel()
        transaction = PreviewTransaction(); outcome = .idle; requestID = 0
        simulated = enabled; syncing=false; syncAvailable=false; syncedThisConnection=false; syncFailure=nil; syncMessage="Connect to sync your bracelet."; loadHistory(); phase = .idle; device = nil; candidates = []
        let args = ProcessInfo.processInfo.arguments
        let scenario = args.firstIndex(of: "--scenario").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? "normal"
        transport = enabled ? MockBraceletTransport(scenario: scenario) : CoreBluetoothTransport()
        message = "Connect to sync events and try a vibration."; bind()
    }
    #endif
}
