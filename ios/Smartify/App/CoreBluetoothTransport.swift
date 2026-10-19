import Foundation
@preconcurrency import CoreBluetooth
import SmartifyCore

/// Run delegates and timers on the main queue; start scanning from the Scan action.
@MainActor final class CoreBluetoothTransport: NSObject, BraceletTransport, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    var onEvent: ((TransportEvent) -> Void)?
    private var central: CBCentralManager?
    private var pendingScan = false
    private var scanning = false
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var retiring: Set<UUID> = []
    private var active: CBPeripheral?
    private var infoCharacteristic: CBCharacteristic?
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
        pendingScan = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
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
        central?.connect(p, options: nil)
    }

    func refresh() {
        guard ready, !syncTransaction.active, let p = active, let c = infoCharacteristic else { return }
        ready = false; info = nil
        onEvent?(.status(.connecting, "Reading bracelet information…"))
        handshakeTimeout(); p.readValue(for: c)
    }

    func sync() {
        guard ready, !syncTransaction.active, let info, syncControl != nil, syncSnapshot != nil, syncEvent != nil else { return }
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
        guard !syncTransaction.active else { return }
        guard ready, let p = active, p.state == .connected, let c = commandCharacteristic else {
            fail("The bracelet is no longer ready. Reconnect to try again."); return
        }
        p.writeValue(data, for: c, type: .withResponse)
    }

    func disconnect() { cleanup(); onEvent?(.status(.idle, "Connect when you want to check or test your bracelet.")) }

    private func cleanup() {
        syncTransaction.cancel(); syncDeadline?.cancel(); syncDeadline=nil
        syncControl=nil; syncSnapshot=nil; syncEvent=nil
        timer?.cancel(); timer = nil; pendingScan = false; scanning = false; central?.stopScan()
        if let p = active {
            retiring.insert(p.identifier)
            central?.cancelPeripheralConnection(p)
            p.delegate = nil
        }
        active = nil; info = nil; ready = false; subscribed = false
        infoCharacteristic = nil; commandCharacteristic = nil; resultCharacteristic = nil
        peripherals.removeAll()
    }
    private func fail(_ message: String) { cleanup(); onEvent?(.status(.idle, message)) }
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
        timer?.cancel(); ready = true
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
        if central.state == .poweredOn { if pendingScan { startScanIfPowered() } }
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
        p.discoverServices([serviceID])
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        retiring.remove(p.identifier)
        guard p === active else { return }
        // Clear the completed connection attempt before reporting its error.
        active = nil; fail("Could not connect. Keep the bracelet nearby and try again.")
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        retiring.remove(p.identifier)
        guard p === active else { return }
        active = nil; fail("Your bracelet disconnected. Reconnect when you are ready.")
    }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === active else { return }
        guard error == nil, let service = p.services?.first(where: { $0.uuid == serviceID }) else {
            fail("This bracelet does not expose the Smartify phone service."); return
        }
        p.discoverCharacteristics([CBUUID(string: BraceletUUID.deviceInfo), CBUUID(string: BraceletUUID.command), CBUUID(string: BraceletUUID.result), CBUUID(string: SyncUUID.control), CBUUID(string: SyncUUID.snapshot), CBUUID(string: SyncUUID.event)], for: service)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard p === active, service.uuid == serviceID else { return }
        let chars = service.characteristics ?? []
        guard error == nil,
              let i = chars.first(where: { $0.uuid == CBUUID(string: BraceletUUID.deviceInfo) }), i.properties.contains(.read),
              let c = chars.first(where: { $0.uuid == CBUUID(string: BraceletUUID.command) }), c.properties.contains(.write),
              let r = chars.first(where: { $0.uuid == CBUUID(string: BraceletUUID.result) }), r.properties.contains([.read, .notify]) else {
            fail("The bracelet firmware is missing a required phone interface."); return
        }
        let sc=chars.first { $0.uuid == CBUUID(string: SyncUUID.control) }
        let ss=chars.first { $0.uuid == CBUUID(string: SyncUUID.snapshot) }
        let se=chars.first { $0.uuid == CBUUID(string: SyncUUID.event) }
        let hasAny = sc != nil || ss != nil || se != nil
        if hasAny && !(sc?.properties.contains(.write) == true && ss?.properties.contains(.read) == true && se?.properties.contains(.read) == true) {
            fail("The bracelet event sync interface is incomplete. Update its firmware."); return
        }
        syncControl=sc; syncSnapshot=ss; syncEvent=se
        infoCharacteristic = i; commandCharacteristic = c; resultCharacteristic = r
        p.setNotifyValue(true, for: r); p.readValue(for: i)
    }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard p === active, c === resultCharacteristic else { return }
        guard error == nil, c.isNotifying else { fail("Could not enable bracelet confirmations. Reconnect to try again."); return }
        subscribed = true; becomeReady()
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p === active else { return }
        guard error == nil, let data = c.value else { fail("Could not read the bracelet. Reconnect to try again."); return }
        if c === infoCharacteristic {
            do { info = try DeviceInfo.decode(data); becomeReady() }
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
