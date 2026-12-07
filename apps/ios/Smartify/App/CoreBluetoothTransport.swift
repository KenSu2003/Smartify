import Foundation
@preconcurrency import CoreBluetooth
import SmartifyCore

@MainActor final class CoreBluetoothTransport: NSObject, BraceletTransport, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    var onEvent: ((TransportEvent) -> Void)?
    private var central: CBCentralManager?
    private var wakeControl: CBCharacteristic?
    private var wakeStatus: CBCharacteristic?
    private var lastWakeStatus: WakeAlarmStatus?
    private var wakeTransaction = WakeAlarmTransaction()
    private var wakeDeadline: Task<Void, Never>?
    private var phoneStatus: CBCharacteristic?
    private var phoneControl: CBCharacteristic?
    private var phoneSubscribed = false
    private var lastPhoneStatus: PhoneNotificationStatus?
    private var desiredPhoneSetting: Bool?
    private var phoneWriteAcknowledged = false
    private var phoneDeadline: Task<Void, Never>?
    private var settingsControl: CBCharacteristic?
    private var settingsStatus: CBCharacteristic?
    private var settingsData: CBCharacteristic?
    private var settingsBootstrapPending = false
    private var settingsSubscribed = false
    private var settingsSubscriptionRequested = false
    private var lastSettingsStatus: AlertSettingsStatus?
    private var settingsTransaction = AlertSettingsTransaction()
    private var settingsDeadline: Task<Void, Never>?
    private var settingsRefreshTask: Task<Void, Never>?
    private var settingsRefresh = AlertSettingsRefreshQueue()
    private var settingsFailed = false
    private var eventSyncCompleted = false
    private var vibrationDeadline: Task<Void, Never>?
    private var vibrationOperation:UInt8=4
    private var vibrationRequestID: UInt32?
    private var vibrationAcknowledged = false
    private var vibrationResultReceived = false
    private var reconnectForANCS = false
    private var ancsRequested = false
    private let rememberedKey = "smartify.lastBracelet"
    private let pauseKey = "smartify.connectionPaused"
    private var manuallyPaused = UserDefaults.standard.bool(forKey: "smartify.connectionPaused")
    private var rememberedID: UUID? {
        UserDefaults.standard.string(forKey: rememberedKey).flatMap(UUID.init(uuidString:))
    }
    private var recoveryID: UUID? { rememberedID ?? optedIDs.first }
    private var foregroundActive = false
    private var recovering = false
    private var retrySchedule = ReconnectSchedule()
    private var retryTask: Task<Void, Never>?
    private var revisionCharacteristic: CBCharacteristic?
    private var previousRevision: EventRevision?
    private var readingInfo = false
    var needsEventPolling: Bool { revisionCharacteristic?.isNotifying != true }
    private let optInKey = "phone-alert-peripherals"
    private var optedIDs: Set<UUID> {
        get { Set((UserDefaults.standard.stringArray(forKey: optInKey) ?? []).compactMap(UUID.init(uuidString:))) }
        set { UserDefaults.standard.set(newValue.map(\.uuidString), forKey: optInKey) }
    }
    var keepsBackgroundConnection: Bool { active.map { optedIDs.contains($0.identifier) } ?? false }
    override init() {
        super.init()
        if !manuallyPaused, let id = recoveryID, optedIDs.contains(id) { startCentral() }
    }
    private func startCentral() {
        central = CBCentralManager(delegate:self,queue:.main,options:[CBCentralManagerOptionRestoreIdentifierKey:"Smartify.phone-alerts"])
    }
    private var pendingScan = false
    private var scanning = false
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var retiring: Set<UUID> = []
    private var active: CBPeripheral?
    private var infoCharacteristic: CBCharacteristic?
    private var prototypeCharacteristic: CBCharacteristic?
    private var prototypeWrites = PrototypeWriteQueue()
    private var commandCharacteristic: CBCharacteristic?
    private var resultCharacteristic: CBCharacteristic?
    private var syncControl: CBCharacteristic?
    private var syncSnapshot: CBCharacteristic?
    private var syncEvent: CBCharacteristic?
    private var syncTransaction = SyncTransaction()
    private var syncID: UInt32 = 0
    private var syncCapturedAt = Date()
    private var syncDeadline: Task<Void, Never>?
    private var info: DeviceInfo?
    private var subscribed = false
    private var ready = false
    private var timer: Task<Void, Never>?
    private let serviceID = CBUUID(string: BraceletUUID.service)

    private var hasSettingsCharacteristics: Bool { settingsControl != nil && settingsStatus != nil && settingsData != nil }
    private var settingsChannelIdle: Bool {
        ready && !readingInfo && !wakeTransaction.active && !syncTransaction.active && desiredPhoneSetting == nil && vibrationRequestID == nil
    }
    private func completeVibrationRequest() {
        guard vibrationAcknowledged, vibrationResultReceived else { return }
        vibrationRequestID=nil; vibrationAcknowledged=false; vibrationResultReceived=false
        vibrationDeadline?.cancel(); vibrationDeadline=nil
        onEvent?(.channelIdle)
        startSettingsIfPossible()
    }
    func setAlertSettings(_ request: AlertSettingsRequest) {
        guard hasSettingsCharacteristics, lastPhoneStatus?.encrypted == true,
              settingsChannelIdle, !settingsTransaction.active, !settingsBootstrapPending else {
            onEvent?(.alertSettingsFailed(AlertSettingsError.busy.localizedDescription)); return
        }
        settingsRefreshTask?.cancel(); settingsRefreshTask=nil
        settingsFailed=false
        if request != .snapshot { settingsRefresh.beginUserEdit() }
        guard settingsSubscribed, let status=lastSettingsStatus else {
            guard request == .snapshot else { onEvent?(.alertSettingsFailed(AlertSettingsError.busy.localizedDescription)); return }
            settingsRefresh.pending=true; settingsSubscriptionRequested=false
            startSettingsIfPossible(); return
        }
        if request == .snapshot { settingsRefresh.pending=false }
        do {
            let action=try settingsTransaction.begin(request,status:status,now:ProcessInfo.processInfo.systemUptime)
            onEvent?(.alertSettingsBusy(true))
            settingsDeadline?.cancel()
            settingsDeadline=Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.seconds(20)) } catch { return }
                guard let self, !Task.isCancelled, self.settingsTransaction.active else { return }
                self.failSettings(AlertSettingsError.timedOut.localizedDescription)
            }
            performSettings(action)
        } catch { failSettings(error.localizedDescription) }
    }
    private func startSettingsIfPossible() {
        guard settingsChannelIdle, hasSettingsCharacteristics, lastPhoneStatus?.encrypted == true,
              !settingsTransaction.active, !settingsBootstrapPending, !settingsFailed, settingsRefreshTask == nil, let p=active, let status=settingsStatus else { return }
        if !settingsSubscriptionRequested {
            settingsSubscriptionRequested=true; settingsBootstrapPending=true
            onEvent?(.alertSettingsBusy(true))
            settingsDeadline=Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.seconds(20)) } catch { return }
                guard let self, !Task.isCancelled, self.settingsBootstrapPending else { return }
                self.failSettings(AlertSettingsError.timedOut.localizedDescription)
            }
            p.setNotifyValue(true,for:status); return
        }
        guard settingsSubscribed, eventSyncCompleted, settingsRefresh.pending, settingsRefresh.retryBudget > 0 else { return }
        guard lastSettingsStatus != nil else { return }
        setAlertSettings(.snapshot)
    }
    private func performSettings(_ action: AlertSettingsAction) {
        guard let p=active else { return }
        switch action {
        case .none: break
        case .write(let packet): if let c=settingsControl { p.writeValue(packet,for:c,type:.withResponse) }
        case .readStatus: if let c=settingsStatus { p.readValue(for:c) }
        case .readData: if let c=settingsData { p.readValue(for:c) }
        case .completed(let output):
            settingsDeadline?.cancel(); settingsDeadline=nil
            lastSettingsStatus=output.status
            if output.needsRefresh { settingsRefresh.pending=true }
            onEvent?(.alertSettingsBusy(false))
            onEvent?(.alertSettings(output))
            if settingsRefresh.canSchedule(transactionActive:settingsTransaction.active,alreadyScheduled:settingsRefreshTask != nil) {
                settingsRefreshTask=Task { @MainActor [weak self] in
                    do { try await Task.sleep(for:.seconds(1)) } catch { return }
                    guard let self, !Task.isCancelled else { return }
                    self.settingsRefreshTask=nil
                    let idle=self.settingsChannelIdle && !self.settingsBootstrapPending && !self.settingsFailed
                    guard self.settingsRefresh.beginRetry(channelIdle:idle,transactionActive:self.settingsTransaction.active) else { return }
                    self.setAlertSettings(.snapshot)
                }
            }
        }
    }
    private func failSettings(_ message: String) {
        settingsTransaction.cancel(); settingsDeadline?.cancel(); settingsDeadline=nil
        settingsRefreshTask?.cancel(); settingsRefreshTask=nil
        settingsRefresh.pending=false; settingsFailed=true; settingsBootstrapPending=false
        onEvent?(.alertSettingsBusy(false)); onEvent?(.alertSettingsFailed(message))
    }

    func readWakeAlarm() {
        guard ready, !wakeTransaction.active, let p=active, let status=wakeStatus else { return }
        p.readValue(for:status)
    }
    func setWakeAlarm(_ request: WakeAlarmRequest) {
        guard settingsChannelIdle, !settingsTransaction.active, !settingsBootstrapPending,
              let p=active, let control=wakeControl, let status=lastWakeStatus else {
            onEvent?(.wakeAlarmRequest(false,"Bracelet busy. Try again shortly.")); return
        }
        do {
            let data=try wakeTransaction.begin(request,status:status,now:ProcessInfo.processInfo.systemUptime)
            onEvent?(.wakeAlarmRequest(true,nil))
            wakeDeadline?.cancel()
            wakeDeadline=Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.seconds(5)) } catch { return }
                guard let self, !Task.isCancelled, self.wakeTransaction.active else { return }
                self.failWakeAlarm(WakeAlarmError.timedOut.localizedDescription, transient: true)
            }
            p.writeValue(data,for:control,type:.withResponse)
        } catch { onEvent?(.wakeAlarmRequest(false,error.localizedDescription)) }
    }
    private func finishWakeAlarm(_ status: WakeAlarmStatus?) {
        guard let status else { return }
        wakeDeadline?.cancel(); wakeDeadline=nil; lastWakeStatus=status
        onEvent?(.wakeAlarmStatus(status))
        onEvent?(.wakeAlarmRequest(false,nil))
        onEvent?(.channelIdle); startSettingsIfPossible()
    }
    private func failWakeAlarm(_ message: String, transient: Bool = false) {
        wakeTransaction.cancel(); wakeDeadline?.cancel(); wakeDeadline=nil
        onEvent?(.wakeAlarmRequest(false,message))
        fail(message, transient: transient)
    }

    func resume() {
        foregroundActive = true
        guard !manuallyPaused, recoveryID != nil else { return }
        if active == nil && retryTask == nil {
            retrySchedule.reset()
            if central == nil { startCentral() } else { recoverRemembered() }
        }
    }

    func suspend() {
        foregroundActive = false
        guard !keepsBackgroundConnection else { return }
        retryTask?.cancel()
        retryTask = nil
        recovering = false
        if active != nil || scanning || pendingScan { closeConnection() }
    }

    private func recoverRemembered() {
        guard !manuallyPaused, !scanning, !pendingScan, active == nil,
              let id = recoveryID, foregroundActive || optedIDs.contains(id),
              let central, central.state == .poweredOn else { return }
        guard !retiring.contains(id),
              let peripheral = central.retrievePeripherals(withIdentifiers: [id]).first else {
            scheduleRecovery()
            return
        }
        recovering = true
        active = peripheral
        peripheral.delegate = self
        onEvent?(.status(.connecting, "Reconnecting to your bracelet…"))
        handshakeTimeout()
        connectPeripheral(peripheral)
    }

    private func scheduleRecovery() {
        guard !manuallyPaused, let id = recoveryID, foregroundActive || optedIDs.contains(id),
              central?.state == .poweredOn, retryTask == nil else { return }
        guard let delay = retrySchedule.nextDelay() else {
            recovering = false
            onEvent?(.status(.idle, "Bracelet out of reach. Scan to reconnect."))
            return
        }
        onEvent?(.status(.connecting, "Reconnecting to your bracelet…"))
        retryTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            self?.retryTask = nil
            self?.recoverRemembered()
        }
    }

    private func remember(_ peripheral: CBPeripheral) {
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: rememberedKey)
        UserDefaults.standard.set(false, forKey: pauseKey)
        manuallyPaused = false
        retrySchedule.connected(requiresInitialSync: syncControl != nil)
        recovering = false
    }

    func scan() {
        guard active == nil else { return }
        retryTask?.cancel()
        retryTask = nil
        recovering = false
        pendingScan = true
        if central == nil {
            startCentral()
        } else { startScanIfPowered() }
    }

    private func startScanIfPowered() {
        guard let central else { return }
        guard central.state == .poweredOn else {
            if central.state != .unknown && central.state != .resetting { pendingScan = false; publishRadioState() }
            return
        }
        pendingScan = false; scanning = true; peripherals.removeAll()
        onEvent?(.status(.scanning, "Looking for your bracelet…"))
        central.scanForPeripherals(withServices: [serviceID], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        setTimeout(seconds: 10) { [weak self] in
            guard let self else { return }
            self.central?.stopScan(); self.scanning = false
            self.onEvent?(.status(.idle, self.peripherals.isEmpty ? "No bracelet found. Check power and try again." : "Choose your bracelet below."))
        }
    }

    func connect(_ id: UUID) {
        guard central?.state == .poweredOn, active == nil, !retiring.contains(id), let p = peripherals[id] else { return }
        timer?.cancel(); central?.stopScan(); scanning = false; pendingScan = false
        manuallyPaused = false; retrySchedule.reset()
        active = p; p.delegate = self
        onEvent?(.status(.connecting, "Connecting to your bracelet…"))
        handshakeTimeout()
        connectPeripheral(p)
    }

    private func connectPeripheral(_ p: CBPeripheral) {
        ancsRequested = optedIDs.contains(p.identifier)
        let options: [String: Any]? = ancsRequested ? [CBConnectPeripheralOptionRequiresANCS:true,CBConnectPeripheralOptionEnableAutoReconnect:true] : nil
        central?.connect(p,options:options)
    }
    func setPhoneNotifications(_ enabled: Bool) {
        guard ready, !wakeTransaction.active && !syncTransaction.active, !settingsTransaction.active, !settingsBootstrapPending, vibrationRequestID == nil, desiredPhoneSetting == nil,
              let p=active, let control=phoneControl, phoneSubscribed else { return }
        desiredPhoneSetting=enabled; phoneWriteAcknowledged=false
        onEvent?(.phoneNotificationRequest(true,"Confirm pairing and notification sharing on your iPhone."))
        phoneDeadline?.cancel()
        phoneDeadline=Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.seconds(60)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.finishPhoneRequest("Phone alerts were not confirmed. Reconnect and try again.")
        }
        p.writeValue(PhoneNotificationStatus.control(enabled),for:control,type:.withResponse)
    }
    private func finishPhoneRequest(_ message: String? = nil) {
        desiredPhoneSetting=nil; phoneWriteAcknowledged=false; phoneDeadline?.cancel(); phoneDeadline=nil
        onEvent?(.phoneNotificationRequest(false,message))
        if message != nil { onEvent?(.channelIdle) }
    }
    private func completePhoneRequest() {
        guard let desired=desiredPhoneSetting, phoneWriteAcknowledged,
              lastPhoneStatus?.enabled == desired, let p=active else { return }
        if desired { optedIDs.insert(p.identifier) } else { optedIDs.remove(p.identifier) }
        finishPhoneRequest()
        if desired && !ancsRequested {
            reconnectForANCS=true
            onEvent?(.status(.connecting,"Connecting phone alerts…"))
            central?.cancelPeripheralConnection(p)
        } else { refresh() }
    }
    func refresh() {
        guard ready, desiredPhoneSetting == nil, !wakeTransaction.active && !syncTransaction.active, !settingsTransaction.active, !settingsBootstrapPending, vibrationRequestID == nil, let p = active, let c = infoCharacteristic else { return }
        settingsFailed=false; settingsRefresh.pending=true; settingsRefresh.retryBudget=1
        if !settingsSubscribed || lastSettingsStatus == nil { settingsSubscriptionRequested=false }
        readingInfo = true
        onEvent?(.refreshing(true))
        setTimeout(seconds: 4) { [weak self] in self?.endInfoRead(error: "Refresh timed out. Try again.") }
        p.readValue(for: c)
    }

    private func endInfoRead(error: String? = nil) {
        timer?.cancel()
        readingInfo = false
        if let error { onEvent?(.syncFailed(error)) }
        else {
            if syncControl != nil { onEvent?(.eventsChanged) }
            onEvent?(.refreshing(false))
        }
        startSettingsIfPossible()
    }

    var eventChannelAvailable: Bool {
        settingsChannelIdle && !settingsTransaction.active && !settingsBootstrapPending
    }

    func sync() {
        guard ready, desiredPhoneSetting == nil, !wakeTransaction.active && !syncTransaction.active, !settingsTransaction.active, !settingsBootstrapPending, vibrationRequestID == nil, let info, syncControl != nil, syncSnapshot != nil, syncEvent != nil else { return }
        guard syncID < UInt32.max else { fail("Reconnect to start another sync."); return }
        syncID += 1; syncCapturedAt = Date()
        do {
            let action = try syncTransaction.begin(requestID: syncID, boot: info.bootSession, now: ProcessInfo.processInfo.systemUptime)
            onEvent?(.syncing)
            syncDeadline?.cancel()
            syncDeadline = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                guard let self, !Task.isCancelled, self.syncTransaction.active else { return }
                self.fail(SyncError.timedOut.localizedDescription, transient: true)
            }
            performSync(action)
        } catch { fail(error.localizedDescription) }
    }
    private func performSync(_ action: SyncAction) {
        guard let p = active else { return }
        if case .finished(let snapshot, let events) = action {
            timer?.cancel(); syncDeadline?.cancel()
            if !eventSyncCompleted {
                retrySchedule.reset()
                settingsRefresh.pending = true
                settingsRefresh.retryBudget = 1
            }
            eventSyncCompleted = true
            onEvent?(.synchronized(snapshot, events, syncCapturedAt))
            startSettingsIfPossible(); return
        }
        setTimeout(seconds: 3) { [weak self] in self?.fail(SyncError.timedOut.localizedDescription, transient: true) }
        switch action {
        case .write(let data): if let c=syncControl { p.writeValue(data, for:c, type:.withResponse) }
        case .readSnapshot: if let c=syncSnapshot { p.readValue(for:c) }
        case .readEvent: if let c=syncEvent { p.readValue(for:c) }
        case .finished: break
        }
    }
    func write(_ data: Data) {
        guard !wakeTransaction.active && !syncTransaction.active, !settingsTransaction.active, !settingsBootstrapPending, vibrationRequestID == nil, desiredPhoneSetting == nil else { return }
        if let c=prototypeCharacteristic, ready, let p=active, p.state == .connected {
            guard data.count == 1, let value=data.first, (1...3).contains(value), prototypeWrites.beginPreview() else { return }
            p.writeValue(data,for:c,type:.withResponse)
            return
        }
        guard ready, let p = active, p.state == .connected, let c = commandCharacteristic else {
            fail("The bracelet is no longer ready. Reconnect to try again.", transient: true); return
        }
        if data.count == 20 {
            vibrationOperation=data[1]
            vibrationRequestID = (0..<4).reduce(UInt32(0)) { $0 | UInt32(data[2+$1]) << ($1*8) }
            vibrationAcknowledged = false; vibrationResultReceived = false
            vibrationDeadline?.cancel()
            vibrationDeadline=Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.seconds(3)) } catch { return }
                guard let self, !Task.isCancelled, self.vibrationRequestID != nil else { return }
                self.fail("The vibration was not confirmed. Reconnect to try again.", transient: true)
            }
        }
        p.writeValue(data, for: c, type: .withResponse)
    }

    func invalidateSession() {
        retryTask?.cancel()
        retryTask = nil
        recovering = false
        closeConnection()
    }

    func disconnect() {
        manuallyPaused = true
        UserDefaults.standard.set(true, forKey: pauseKey)
        retryTask?.cancel()
        retryTask = nil
        recovering = false
        retrySchedule.stop()
        closeConnection()
    }

    private func closeConnection() {
        if prototypeWrites.stopping { return }
        if ready, let c=prototypeCharacteristic, let p=active, p.state == .connected {
            ready=false
            let sendStop=prototypeWrites.requestStop()
            onEvent?(.status(.connecting,"Disconnecting…"))
            if sendStop { p.writeValue(Data([0]),for:c,type:.withResponse) }
            setTimeout(seconds:1) { [weak self] in self?.finishDisconnect() }
        } else { finishDisconnect() }
    }
    private func finishDisconnect() {
        cleanup(); onEvent?(.status(.idle,""))
    }

    private func clearConnectionState() {
        ready = false
        readingInfo = false
        revisionCharacteristic = nil
        previousRevision = nil
        wakeDeadline?.cancel(); wakeDeadline=nil; wakeTransaction=WakeAlarmTransaction()
        wakeControl=nil; wakeStatus=nil; lastWakeStatus=nil
        onEvent?(.wakeAlarmAvailable(false))

        settingsDeadline?.cancel(); settingsDeadline=nil
        settingsRefreshTask?.cancel(); settingsRefreshTask=nil
        settingsTransaction = AlertSettingsTransaction()
        settingsControl=nil; settingsStatus=nil; settingsData=nil; lastSettingsStatus=nil
        settingsSubscribed=false; settingsSubscriptionRequested=false; settingsBootstrapPending=false
        settingsRefresh.pending=false; settingsRefresh.retryBudget=1; settingsFailed=false; eventSyncCompleted=false
        vibrationRequestID=nil; vibrationAcknowledged=false; vibrationResultReceived=false
        vibrationDeadline?.cancel(); vibrationDeadline=nil
        onEvent?(.alertSettingsBusy(false))
        phoneStatus=nil; phoneControl=nil; phoneSubscribed=false; lastPhoneStatus=nil
        finishPhoneRequest()
        syncTransaction.cancel(); syncDeadline?.cancel(); syncDeadline=nil
        syncControl=nil; syncSnapshot=nil; syncEvent=nil
        timer?.cancel(); timer=nil
        info=nil; ready=false; subscribed=false
        infoCharacteristic=nil; commandCharacteristic=nil; resultCharacteristic=nil
        prototypeCharacteristic=nil; prototypeWrites=PrototypeWriteQueue()
    }
    private func cleanup() {
        reconnectForANCS=false; clearConnectionState()
        pendingScan=false; scanning=false; central?.stopScan()
        if let p=active {
            retiring.insert(p.identifier)
            central?.cancelPeripheralConnection(p)
            p.delegate=nil
        }
        active=nil; peripherals.removeAll()
    }
    private func fail(_ message: String, transient: Bool = false) {
        let retry = transient && (recovering || (active != nil && active?.identifier == recoveryID))
        recovering = false
        cleanup()
        if retry { scheduleRecovery() } else { onEvent?(.status(.idle, message)) }
    }
    private func requireFirmwareUpdate() {
        cleanup()
        onEvent?(.status(.firmwareUpdate, "Update your bracelet to connect to Smartify."))
    }
    private func handshakeTimeout() {
        setTimeout(seconds: 12) { [weak self] in self?.fail("Connection timed out. Scan again.", transient: true) }
    }
    private func setTimeout(seconds: Double, action: @escaping @MainActor () -> Void) {
        timer?.cancel()
        timer = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard !Task.isCancelled else { return }; action()
        }
    }
    private func becomeReady() {
        guard !ready, let info, subscribed, let p = active, commandCharacteristic != nil else { return }
        guard info.supportsPhoneNotifications == (phoneStatus != nil && phoneControl != nil) else {
            requireFirmwareUpdate(); return
        }
        if info.supportsPhoneNotifications && (!phoneSubscribed || lastPhoneStatus == nil) { return }
        timer?.cancel(); ready = true; remember(p)
        if let lastPhoneStatus { onEvent?(.phoneNotifications(lastPhoneStatus)) }
        onEvent?(.ready(info, p.name ?? "Smartify Bracelet", syncControl != nil))
        onEvent?(.alertSettingsAvailable(hasSettingsCharacteristics))
        onEvent?(.wakeAlarmAvailable(wakeControl != nil && wakeStatus != nil))
        if let lastWakeStatus { onEvent?(.wakeAlarmStatus(lastWakeStatus)) }

        if syncControl == nil { eventSyncCompleted = true; settingsRefresh.pending = true }
        startSettingsIfPossible()
    }
    private func publishRadioState() {
        let message: String
        switch central?.state {
        case .poweredOff: message = "Turn on Bluetooth, then scan again."
        case .unauthorized: message = "Allow Bluetooth in iPhone Settings."
        case .unsupported: message = "Bluetooth unavailable on this device."
        default: message = "Bluetooth starting. Try again shortly."
        }
        onEvent?(.status(.unavailable, message))
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            if pendingScan { startScanIfPowered() }
            else { recoverRemembered() }
        }
        else if (central.state == .unknown || central.state == .resetting), pendingScan { return }
        else { retryTask?.cancel(); retryTask=nil; cleanup(); retiring.removeAll(); publishRadioState() }
    }
    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard scanning, active == nil, !retiring.contains(p.identifier) else { return }
        peripherals[p.identifier] = p
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? p.name ?? "Smartify Bracelet"
        onEvent?(.found(.init(id: p.identifier, name: name, signal: RSSI.intValue)))
    }
    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        guard p === active else { central.cancelPeripheralConnection(p); return }
        handshakeTimeout(); p.discoverServices([serviceID])
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        retiring.remove(p.identifier)
        guard p === active else { return }
        if p.identifier == recoveryID { recovering = true }
        active = nil; fail("Could not connect. Keep the bracelet nearby and try again.", transient: true)
    }
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored=dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        for p in restored {
            guard active == nil, recoveryID == p.identifier, optedIDs.contains(p.identifier), !manuallyPaused else { central.cancelPeripheralConnection(p); continue }
            active=p; p.delegate=self; ancsRequested=true
            onEvent?(.status(.connecting,"Restoring phone alerts…"))
            if p.state == .connected { handshakeTimeout(); p.discoverServices([serviceID]) }
        }
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        disconnected(p,isReconnecting:false)
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, timestamp: CFAbsoluteTime, isReconnecting: Bool, error: Error?) {
        disconnected(p,isReconnecting:isReconnecting)
    }
    private func disconnected(_ p: CBPeripheral, isReconnecting: Bool) {
        retiring.remove(p.identifier)
        guard p === active else { return }
        let reconnect=reconnectForANCS || (!manuallyPaused && optedIDs.contains(p.identifier))
        reconnectForANCS=false; clearConnectionState()
        if reconnect {
            onEvent?(.status(.connecting,"Reconnecting phone alerts…"))
            if !isReconnecting { connectPeripheral(p) }
        } else {
            if isReconnecting { central?.cancelPeripheralConnection(p) }
            active = nil
            if !manuallyPaused && p.identifier == recoveryID { scheduleRecovery() }
            else { onEvent?(.status(.idle, "Bracelet disconnected.")) }
        }
    }
    func peripheral(_ p: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard p === active, invalidatedServices.contains(where: { $0.uuid == serviceID }) else { return }
        clearConnectionState(); onEvent?(.status(.connecting,"Refreshing bracelet services…"))
        handshakeTimeout(); p.discoverServices([serviceID])
    }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === active else { return }
        guard error == nil else { fail("Couldn’t read your bracelet. Scan again to reconnect.", transient: true); return }
        guard let service = p.services?.first(where: { $0.uuid == serviceID }) else {
            requireFirmwareUpdate(); return
        }
        p.discoverCharacteristics([CBUUID(string: BraceletUUID.deviceInfo), CBUUID(string: BraceletUUID.command), CBUUID(string: BraceletUUID.result), CBUUID(string: SyncUUID.control), CBUUID(string: SyncUUID.snapshot), CBUUID(string: SyncUUID.event), CBUUID(string: EventRevision.uuid), CBUUID(string: PhoneNotificationUUID.status), CBUUID(string: PhoneNotificationUUID.control), CBUUID(string: AlertSettingsUUID.control), CBUUID(string: AlertSettingsUUID.status), CBUUID(string: AlertSettingsUUID.data), CBUUID(string: WakeAlarmUUID.control), CBUUID(string: WakeAlarmUUID.status)], for: service)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard p === active, service.uuid == serviceID else { return }
        guard error == nil else { fail("Couldn’t read your bracelet. Scan again to reconnect.", transient: true); return }
        let chars = service.characteristics ?? []
        if chars.count == 1, let c=chars.first,
           c.uuid == CBUUID(string:BraceletUUID.deviceInfo), c.properties.contains([.read,.write]) {
            prototypeCharacteristic=c
            p.readValue(for:c)
            return
        }
        guard let i = chars.first(where: { $0.uuid == CBUUID(string: BraceletUUID.deviceInfo) }), i.properties.contains(.read),
              let c = chars.first(where: { $0.uuid == CBUUID(string: BraceletUUID.command) }), c.properties.contains(.write),
              let r = chars.first(where: { $0.uuid == CBUUID(string: BraceletUUID.result) }), r.properties.contains([.read, .notify]) else {
            requireFirmwareUpdate(); return
        }
        let sc=chars.first { $0.uuid == CBUUID(string: SyncUUID.control) }
        let ss=chars.first { $0.uuid == CBUUID(string: SyncUUID.snapshot) }
        let se=chars.first { $0.uuid == CBUUID(string: SyncUUID.event) }
        let hasAny = sc != nil || ss != nil || se != nil
        if hasAny && !(sc?.properties.contains(.write) == true && ss?.properties.contains(.read) == true && se?.properties.contains(.read) == true) {
            requireFirmwareUpdate(); return
        }
        let ps=chars.first { $0.uuid == CBUUID(string:PhoneNotificationUUID.status) }
        let pc=chars.first { $0.uuid == CBUUID(string:PhoneNotificationUUID.control) }
        if (ps != nil || pc != nil) && !(ps?.properties.contains([.read,.notify]) == true && pc?.properties.contains(.write) == true) {
            requireFirmwareUpdate(); return
        }
        let ac=chars.first { $0.uuid == CBUUID(string:AlertSettingsUUID.control) }
        let ast=chars.first { $0.uuid == CBUUID(string:AlertSettingsUUID.status) }
        let ad=chars.first { $0.uuid == CBUUID(string:AlertSettingsUUID.data) }
        if ac?.properties.contains(.write) == true, ast?.properties.contains([.read,.notify]) == true,
           ad?.properties.contains(.read) == true {
            settingsControl=ac; settingsStatus=ast; settingsData=ad
        }
        let wc=chars.first { $0.uuid == CBUUID(string:WakeAlarmUUID.control) }
        let ws=chars.first { $0.uuid == CBUUID(string:WakeAlarmUUID.status) }
        if wc?.properties.contains(.write) == true, ws?.properties.contains([.read,.notify]) == true {
            wakeControl=wc; wakeStatus=ws
            if let ws { p.setNotifyValue(true,for:ws) }
        }
        phoneStatus=ps; phoneControl=pc
        if let ps { p.setNotifyValue(true,for:ps); p.readValue(for:ps) }
        syncControl=sc; syncSnapshot=ss; syncEvent=se
        if sc != nil, let revision=chars.first(where: { $0.uuid == CBUUID(string:EventRevision.uuid) && $0.properties.contains(.notify) }) {
            revisionCharacteristic=revision
            p.setNotifyValue(true,for:revision)
        }
        infoCharacteristic = i; commandCharacteristic = c; resultCharacteristic = r
        p.setNotifyValue(true, for: r); p.readValue(for: i)
    }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard p === active else { return }
        if c === revisionCharacteristic {
            if error != nil || !c.isNotifying { revisionCharacteristic=nil; onEvent?(.pollingChanged) }
            else if ready { onEvent?(.eventsChanged) }
            return
        }
        if c === wakeStatus {
            guard error == nil, c.isNotifying else {
                wakeControl=nil; wakeStatus=nil; onEvent?(.wakeAlarmAvailable(false)); return
            }
            p.readValue(for:c); return
        }
        if c === settingsStatus {
            guard error == nil, c.isNotifying else { failSettings("Could not read bracelet alert settings. Reconnect to try again."); return }
            settingsSubscribed=true
            if let status=settingsStatus, lastPhoneStatus?.encrypted == true { p.readValue(for:status) }
            return
        }
        if c === phoneStatus {
            guard error == nil, c.isNotifying else { fail("Could not read phone alert status. Reconnect to try again.", transient: true); return }
            phoneSubscribed=true; becomeReady(); return
        }
        guard c === resultCharacteristic else { return }
        guard error == nil, c.isNotifying else { fail("Could not enable bracelet confirmations. Reconnect to try again.", transient: true); return }
        subscribed = true; becomeReady()
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p === active else { return }
        if c === revisionCharacteristic {
            guard error == nil, let data=c.value, let revision=try? EventRevision.decode(data),
                  revision.boot == info?.bootSession else { return }
            if previousRevision != revision {
                previousRevision=revision
                if ready { onEvent?(.eventsChanged) }
            }
            return
        }
        if c === infoCharacteristic, ready {
            guard readingInfo else { return }
            guard error == nil, let data=c.value, let updated=try? DeviceInfo.decode(data) else {
                endInfoRead(error:"Couldn’t refresh. Try again.")
                return
            }
            guard updated.sourceID == info?.sourceID, updated.bootSession == info?.bootSession else {
                recovering = true
                fail("Bracelet restarted.", transient: true)
                return
            }
            info=updated
            onEvent?(.information(updated))
            endInfoRead()
            return
        }
        if c === wakeStatus {
            guard error == nil, let data=c.value else { failWakeAlarm("Couldn’t read the bracelet alarm. Reconnect."); return }
            do {
                let status=try WakeAlarmStatus.decode(data)
                if wakeTransaction.active { finishWakeAlarm(try wakeTransaction.receive(data,now:ProcessInfo.processInfo.systemUptime)) }
                else { lastWakeStatus=status; if ready { onEvent?(.wakeAlarmStatus(status)) } }
            } catch { failWakeAlarm(error.localizedDescription) }
            return
        }
        if c === settingsStatus || c === settingsData {
            guard error == nil, let data=c.value else { failSettings("Could not read bracelet alert settings. Reconnect to try again."); return }
            do {
                if c === settingsStatus {
                    let status=try AlertSettingsStatus.decode(data)
                    if let previous=lastSettingsStatus, previous.catalogRevision != status.catalogRevision {
                        settingsRefresh.pending=true
                        if !settingsTransaction.active { settingsFailed=false; settingsRefresh.retryBudget=1 }
                    }
                    lastSettingsStatus=status
                    if settingsBootstrapPending {
                        settingsBootstrapPending=false; settingsDeadline?.cancel(); settingsDeadline=nil
                        onEvent?(.alertSettingsBusy(false))
                    }
                    if settingsTransaction.active { performSettings(try settingsTransaction.receiveStatus(data,now:ProcessInfo.processInfo.systemUptime)) }
                    else { startSettingsIfPossible() }
                } else if settingsTransaction.active {
                    performSettings(try settingsTransaction.receiveData(data,now:ProcessInfo.processInfo.systemUptime))
                }
            } catch { failSettings(error.localizedDescription) }
            return
        }
        guard error == nil, let data = c.value else { fail("Could not read the bracelet. Reconnect to try again.", transient: true); return }
        if c === prototypeCharacteristic {
            do {
                var link=PrototypeLink(); try link.connect(data)
                optedIDs.remove(p.identifier)
                timer?.cancel(); ready=true; remember(p)
                onEvent?(.prototypeReady(p.name ?? "Smartify Bracelet",data))
            } catch { requireFirmwareUpdate() }
        } else if c === phoneStatus {
            do {
                let status=try PhoneNotificationStatus.decode(data); lastPhoneStatus=status
                onEvent?(.phoneNotifications(status))
                if status.state == .storageError { finishPhoneRequest("The bracelet could not save phone alerts. Try again.") }
                else { completePhoneRequest() }
                becomeReady(); startSettingsIfPossible()
            } catch { fail(error.localizedDescription) }
        } else if c === infoCharacteristic {
            do { info = try DeviceInfo.decode(data); becomeReady() }
            catch ProtocolError.unsupportedVersion { requireFirmwareUpdate() }
            catch ProtocolError.unsupportedPattern { requireFirmwareUpdate() }
            catch { fail(error.localizedDescription) }
        } else if c === resultCharacteristic, ready {
            if let result=try? CommandResult.decode(data), result.requestID == vibrationRequestID, result.operation == vibrationOperation {
                vibrationResultReceived=true
            }
            onEvent?(.result(data)); completeVibrationRequest()
        }
        else if ready, syncTransaction.active {
            do {
                if c === syncSnapshot { performSync(try syncTransaction.receiveSnapshot(data, now:ProcessInfo.processInfo.systemUptime)) }
                else if c === syncEvent { performSync(try syncTransaction.receiveEvent(data, now:ProcessInfo.processInfo.systemUptime)) }
            } catch { fail(error.localizedDescription) }
        }
    }
    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        guard p === active else { return }
        if c === wakeControl {
            guard error == nil else { failWakeAlarm("Alarm not confirmed. Reconnect to check.", transient: true); return }
            do {
                finishWakeAlarm(try wakeTransaction.acknowledged(now:ProcessInfo.processInfo.systemUptime))
                if wakeTransaction.active, let status=wakeStatus { p.readValue(for:status) }
            } catch { failWakeAlarm(error.localizedDescription) }
            return
        }
        if c === prototypeCharacteristic {
            switch prototypeWrites.acknowledge() {
            case .sendStop: p.writeValue(Data([0]),for:c,type:.withResponse)
            case .stopped: finishDisconnect()
            case .preview:
                if error != nil { fail("The vibration command could not be sent. Reconnect to try again.", transient: true) }
                else { onEvent?(.writeAcknowledged) }
            case .ignore: break
            }
            return
        }
        if c === settingsControl {
            guard settingsTransaction.active else { return }
            guard error == nil else { failSettings("Couldn’t save bracelet alert settings. Try again."); return }
            do { performSettings(try settingsTransaction.acknowledged(now:ProcessInfo.processInfo.systemUptime)) }
            catch { failSettings(error.localizedDescription) }
            return
        }
        if c === phoneControl {
            guard error == nil else { finishPhoneRequest("Pairing was not completed. Reconnect and allow Bluetooth pairing."); return }
            phoneWriteAcknowledged=true; completePhoneRequest()
            if desiredPhoneSetting != nil, let status=phoneStatus { p.readValue(for:status) }
            return
        }
        if c === syncControl, syncTransaction.active {
            guard error == nil else { fail("Sync could not complete. Reconnect to try again.", transient: true); return }
            do { performSync(try syncTransaction.acknowledged(now:ProcessInfo.processInfo.systemUptime)) }
            catch { fail(error.localizedDescription) }
            return
        }
        guard c === commandCharacteristic else { return }
        if error != nil { fail("The request could not be confirmed. Reconnect before trying again.", transient: true) }
        else { vibrationAcknowledged=true; onEvent?(.writeAcknowledged); completeVibrationRequest() }
    }
}
