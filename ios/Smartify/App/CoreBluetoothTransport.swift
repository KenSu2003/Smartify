import Foundation
@preconcurrency import CoreBluetooth
import SmartifyCore

/// All delegates and timers run on the main queue. No scan starts before user intent.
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
        guard ready, let p = active, let c = infoCharacteristic else { return }
        ready = false; info = nil
        onEvent?(.status(.connecting, "Reading bracelet information…"))
        handshakeTimeout(); p.readValue(for: c)
    }

    func write(_ data: Data) {
        guard ready, let p = active, p.state == .connected, let c = commandCharacteristic else {
            fail("The bracelet is no longer ready. Reconnect to try again."); return
        }
        p.writeValue(data, for: c, type: .withResponse)
    }

    func disconnect() { cleanup(); onEvent?(.status(.idle, "Connect when you want to check or test your bracelet.")) }

    private func cleanup() {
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
        onEvent?(.ready(info, p.name ?? "Smartify Bracelet"))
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
        // This callback already ends the connection attempt; no cancellation is pending.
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
        p.discoverCharacteristics([CBUUID(string: BraceletUUID.deviceInfo), CBUUID(string: BraceletUUID.command), CBUUID(string: BraceletUUID.result)], for: service)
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
    }
    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        guard p === active, c === commandCharacteristic else { return }
        if error != nil { fail("The request could not be confirmed. Reconnect before trying again.") }
        else { onEvent?(.writeAcknowledged) }
    }
}
