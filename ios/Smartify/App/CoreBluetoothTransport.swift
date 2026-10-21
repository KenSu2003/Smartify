import Foundation
@preconcurrency import CoreBluetooth
import SmartifyCore

/// Run delegates and timers on the main queue; start scanning from the Scan action.
@MainActor final class CoreBluetoothTransport: NSObject, BraceletTransport, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    var onEvent: ((TransportEvent) -> Void)?
    private var central: CBCentralManager?
    private var phoneStatus: CBCharacteristic?
    private var phoneControl: CBCharacteristic?
    private var phoneSubscribed = false
    private var lastPhoneStatus: PhoneNotificationStatus?
    private var desiredPhoneSetting: Bool?
    private var phoneWriteAcknowledged = false
    private var phoneDeadline: Task<Void, Never>?
    private var reconnectForANCS = false
    private var ancsRequested = false
    private var manuallyPaused = false
    private let optInKey = "phone-alert-peripherals"
    private var optedIDs: Set<UUID> {
        get { Set((UserDefaults.standard.stringArray(forKey: optInKey) ?? []).compactMap(UUID.init(uuidString:))) }
        set { UserDefaults.standard.set(newValue.map(\.uuidString), forKey: optInKey) }
    }
    var keepsBackgroundConnection: Bool { active.map { optedIDs.contains($0.identifier) } ?? false }
    override init() {
        super.init()
        if !optedIDs.isEmpty { startCentral() }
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

    func scan() {
        guard active == nil else { return }
        pendingScan = true; manuallyPaused = false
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
            self.onEvent?(.status(.idle, self.peripherals.isEmpty ? "No bracelet found. Bring it closer and check that phone setup is enabled." : "Choose your bracelet below."))
        }
    }

    func connect(_ id: UUID) {
        guard central?.state == .poweredOn, active == nil, !retiring.contains(id), let p = peripherals[id] else { return }
        timer?.cancel(); central?.stopScan(); scanning = false; pendingScan = false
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
        guard ready, !syncTransaction.active, desiredPhoneSetting == nil,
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
        guard ready, desiredPhoneSetting == nil, !syncTransaction.active, let p = active, let c = infoCharacteristic else { return }
        ready = false; info = nil
        onEvent?(.status(.connecting, "Reading bracelet information…"))
        handshakeTimeout(); p.readValue(for: c)
    }

    func sync() {
        guard ready, desiredPhoneSetting == nil, !syncTransaction.active, let info, syncControl != nil, syncSnapshot != nil, syncEvent != nil else { return }
        guard syncID < UInt32.max else { fail("Reconnect to start another sync."); return }
        syncID += 1; syncCapturedAt = Date()
        do {
            let action = try syncTransaction.begin(requestID: syncID, boot: info.bootSession, now: ProcessInfo.processInfo.systemUptime)
            onEvent?(.syncing)
            syncDeadline?.cancel()
            syncDeadline = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                guard let self, !Task.isCancelled, self.syncTransaction.active else { return }
                self.fail(SyncError.timedOut.localizedDescription)
            }
            performSync(action)
        } catch { fail(error.localizedDescription) }
    }
    private func performSync(_ action: SyncAction) {
        guard let p = active else { return }
        if case .finished(let snapshot, let events) = action {
            timer?.cancel(); syncDeadline?.cancel()
            onEvent?(.synchronized(snapshot, events, syncCapturedAt)); return
        }
        setTimeout(seconds: 3) { [weak self] in self?.fail(SyncError.timedOut.localizedDescription) }
        switch action {
        case .write(let data): if let c=syncControl { p.writeValue(data, for:c, type:.withResponse) }
        case .readSnapshot: if let c=syncSnapshot { p.readValue(for:c) }
        case .readEvent: if let c=syncEvent { p.readValue(for:c) }
        case .finished: break
        }
    }
    func write(_ data: Data) {
        guard !syncTransaction.active, desiredPhoneSetting == nil else { return }
        if let c=prototypeCharacteristic, ready, let p=active, p.state == .connected {
            guard data.count == 1, let value=data.first, (1...3).contains(value), prototypeWrites.beginPreview() else { return }
            p.writeValue(data,for:c,type:.withResponse)
            return
        }
        guard ready, let p = active, p.state == .connected, let c = commandCharacteristic else {
            fail("The bracelet is no longer ready. Reconnect to try again."); return
        }
        p.writeValue(data, for: c, type: .withResponse)
    }

    func disconnect() {
        manuallyPaused=true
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
        cleanup(); onEvent?(.status(.idle,"Connect to sync events and try a vibration."))
    }

    private func clearConnectionState() {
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
    private func fail(_ message: String) { cleanup(); onEvent?(.status(.idle, message)) }
    private func requireFirmwareUpdate() {
        cleanup()
        onEvent?(.status(.firmwareUpdate, "Update your bracelet to connect to Smartify."))
    }
    private func handshakeTimeout() {
        setTimeout(seconds: 12) { [weak self] in self?.fail("The bracelet did not finish connecting. Check its firmware and try again.") }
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
        timer?.cancel(); ready = true
        if let lastPhoneStatus { onEvent?(.phoneNotifications(lastPhoneStatus)) }
        onEvent?(.ready(info, p.name ?? "Smartify Bracelet", syncControl != nil))
    }
    private func publishRadioState() {
        let message: String
        switch central?.state {
        case .poweredOff: message = "Bluetooth is off. Turn it on in Settings, then scan again."
        case .unauthorized: message = "Bluetooth access is off for Smartify. Allow it in Settings, then scan again."
        case .unsupported: message = "Bluetooth Low Energy is unavailable on this device."
        default: message = "Bluetooth is starting. Try scanning again in a moment."
        }
        onEvent?(.status(.unavailable, message))
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            if pendingScan { startScanIfPowered() }
            else if !manuallyPaused, active == nil, let id=optedIDs.first,
                    let p=central.retrievePeripherals(withIdentifiers:[id]).first {
                active=p; p.delegate=self
                onEvent?(.status(.connecting,"Reconnecting phone alerts…")); connectPeripheral(p)
            }
        }
        else if (central.state == .unknown || central.state == .resetting), pendingScan { return }
        else { cleanup(); retiring.removeAll(); publishRadioState() }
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
        // Clear the completed connection attempt before reporting its error.
        active = nil; fail("Could not connect. Keep the bracelet nearby and try again.")
    }
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored=dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        for p in restored {
            guard active == nil, optedIDs.contains(p.identifier), !manuallyPaused else { central.cancelPeripheralConnection(p); continue }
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
            active=nil; fail("Your bracelet disconnected. Reconnect when you are ready.")
        }
    }
    func peripheral(_ p: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard p === active, invalidatedServices.contains(where: { $0.uuid == serviceID }) else { return }
        clearConnectionState(); onEvent?(.status(.connecting,"Refreshing bracelet services…"))
        handshakeTimeout(); p.discoverServices([serviceID])
    }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === active else { return }
        guard error == nil else { fail("Couldn’t read your bracelet. Scan again to reconnect."); return }
        guard let service = p.services?.first(where: { $0.uuid == serviceID }) else {
            requireFirmwareUpdate(); return
        }
        p.discoverCharacteristics([CBUUID(string: BraceletUUID.deviceInfo), CBUUID(string: BraceletUUID.command), CBUUID(string: BraceletUUID.result), CBUUID(string: SyncUUID.control), CBUUID(string: SyncUUID.snapshot), CBUUID(string: SyncUUID.event), CBUUID(string: PhoneNotificationUUID.status), CBUUID(string: PhoneNotificationUUID.control)], for: service)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard p === active, service.uuid == serviceID else { return }
        guard error == nil else { fail("Couldn’t read your bracelet. Scan again to reconnect."); return }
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
        phoneStatus=ps; phoneControl=pc
        if let ps { p.setNotifyValue(true,for:ps); p.readValue(for:ps) }
        syncControl=sc; syncSnapshot=ss; syncEvent=se
        infoCharacteristic = i; commandCharacteristic = c; resultCharacteristic = r
        p.setNotifyValue(true, for: r); p.readValue(for: i)
    }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard p === active else { return }
        if c === phoneStatus {
            guard error == nil, c.isNotifying else { fail("Could not read phone alert status. Reconnect to try again."); return }
            phoneSubscribed=true; becomeReady(); return
        }
        guard c === resultCharacteristic else { return }
        guard error == nil, c.isNotifying else { fail("Could not enable bracelet confirmations. Reconnect to try again."); return }
        subscribed = true; becomeReady()
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p === active else { return }
        guard error == nil, let data = c.value else { fail("Could not read the bracelet. Reconnect to try again."); return }
        if c === prototypeCharacteristic {
            do {
                var link=PrototypeLink(); try link.connect(data)
                optedIDs.remove(p.identifier)
                timer?.cancel(); ready=true
                onEvent?(.prototypeReady(p.name ?? "Smartify Bracelet",data))
            } catch { requireFirmwareUpdate() }
        } else if c === phoneStatus {
            do {
                let status=try PhoneNotificationStatus.decode(data); lastPhoneStatus=status
                onEvent?(.phoneNotifications(status))
                if status.state == .storageError { finishPhoneRequest("The bracelet could not save phone alerts. Try again.") }
                else { completePhoneRequest() }
                becomeReady()
            } catch { fail(error.localizedDescription) }
        } else if c === infoCharacteristic {
            do { info = try DeviceInfo.decode(data); becomeReady() }
            catch ProtocolError.unsupportedVersion { requireFirmwareUpdate() }
            catch ProtocolError.unsupportedPattern { requireFirmwareUpdate() }
            catch { fail(error.localizedDescription) }
        } else if c === resultCharacteristic, ready { onEvent?(.result(data)) }
        else if ready, syncTransaction.active {
            do {
                if c === syncSnapshot { performSync(try syncTransaction.receiveSnapshot(data, now:ProcessInfo.processInfo.systemUptime)) }
                else if c === syncEvent { performSync(try syncTransaction.receiveEvent(data, now:ProcessInfo.processInfo.systemUptime)) }
            } catch { fail(error.localizedDescription) }
        }
    }
    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        guard p === active else { return }
        if c === prototypeCharacteristic {
            switch prototypeWrites.acknowledge() {
            case .sendStop: p.writeValue(Data([0]),for:c,type:.withResponse)
            case .stopped: finishDisconnect()
            case .preview:
                if error != nil { fail("The vibration command could not be sent. Reconnect to try again.") }
                else { onEvent?(.writeAcknowledged) }
            case .ignore: break
            }
            return
        }
        if c === phoneControl {
            guard error == nil else { finishPhoneRequest("Pairing was not completed. Reconnect and allow Bluetooth pairing."); return }
            phoneWriteAcknowledged=true; completePhoneRequest()
            if desiredPhoneSetting != nil, let status=phoneStatus { p.readValue(for:status) }
            return
        }
        if c === syncControl, syncTransaction.active {
            guard error == nil else { fail("Sync could not complete. Reconnect to try again."); return }
            do { performSync(try syncTransaction.acknowledged(now:ProcessInfo.processInfo.systemUptime)) }
            catch { fail(error.localizedDescription) }
            return
        }
        guard c === commandCharacteristic else { return }
        if error != nil { fail("The request could not be confirmed. Reconnect before trying again.") }
        else { onEvent?(.writeAcknowledged) }
    }
}
