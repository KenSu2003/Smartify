import Foundation
@preconcurrency import CoreBluetooth
import SmartifyCore

struct TemperatureCandidate: Identifiable, Equatable, Codable {
    let id:UUID
    let name:String
    let source:UInt32
}

struct TemperatureReadWindow {
    private var nextSession:TimeInterval=0
    private var replayEnds:TimeInterval=0

    mutating func disconnected(at now:TimeInterval) {
        nextSession=now+1
        // Reconnecting during a five-second replay can extend the same bracelet event.
        replayEnds=now+5.25
    }

    mutating func failed(at now:TimeInterval) { nextSession=now+6 }

    mutating func shouldRead(code:UInt8, live:Bool, now:TimeInterval) -> Bool {
        if code==0 { replayEnds=0 }
        return (live || code==2) && now>=nextSession && now>=replayEnds
    }
}

@MainActor protocol TemperatureTransporting: AnyObject {
    var onEvent:((TemperatureTransport.Event)->Void)? { get set }
    func scan()
    func watch(_ candidate:TemperatureCandidate, liveReadings:Bool)
    func read(_ candidate:TemperatureCandidate)
    func save(_ candidate:TemperatureCandidate,draft:TemperatureDraft,base:TemperatureConfiguration)
    func cancel()
}

@MainActor final class TemperatureTransport: NSObject, TemperatureTransporting, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    enum Event {
        case found(TemperatureCandidate), status(String), scanFinished
        case loaded(TemperatureCapabilities,TemperatureConfiguration,TemperatureObservation)
        case reading(UUID,TemperatureCapabilities,TemperatureConfiguration,TemperatureObservation)
        case saved(TemperatureConfiguration)
        case failed(String)
        case signal(UUID,TemperatureSignal), monitorUnavailable
    }
    var onEvent:((Event)->Void)?
    private let service=CBUUID(string:"19B10000-E8F2-537E-4F6C-D104768A1214")
    private func uuid(_ number:Int) -> CBUUID { CBUUID(string:String(format:"19B100%02X-E8F2-537E-4F6C-D104768A1214",number)) }
    private var central:CBCentralManager?
    private var peripherals:[UUID:CBPeripheral]=[:]
    private var active:CBPeripheral?
    private var characteristics:[CBUUID:CBCharacteristic]=[:]
    private var capabilities:TemperatureCapabilities?
    private var configuration:TemperatureConfiguration?
    private var telemetry:TemperatureObservation?
    private var retiring=Set<UUID>()
    private var expectedSource:UInt32=0
    private var requestedDraft:TemperatureDraft?
    private var expectedBase:TemperatureConfiguration?
    private var transaction=TemperatureSaveTransaction()
    private var requestID:UInt32=0
    private var generation=0,encryptedReadRetries=0
    private var pendingScan=false,subscribing=false,writeAcknowledged=false,readbackPending=false,closing=false
    private var discovering=false
    private var monitored:TemperatureCandidate?
    private var sampling:TemperatureCandidate?
    private var liveReadings=false
    private var readWindow=TemperatureReadWindow()
    private var completion:(()->Void)?
    private var deadline:Task<Void,Never>?
    private var now:TimeInterval { ProcessInfo.processInfo.systemUptime }

    func watch(_ candidate:TemperatureCandidate, liveReadings:Bool) {
        let leavingLiveView=self.liveReadings && !liveReadings
        self.liveReadings=liveReadings
        if sampling==candidate {
            if leavingLiveView && !closing { finishSampling() }
            return
        }
        guard active==nil else { return }
        if monitored==candidate,central?.isScanning==true { return }
        cancel();monitored=candidate
        if central==nil { central=CBCentralManager(delegate:self,queue:.main) }
        else { beginWatch() }
    }
    private func beginWatch() {
        guard monitored != nil,active==nil,let central else { return }
        guard central.state == .poweredOn else { onEvent?(.monitorUnavailable);return }
        if !central.isScanning {
            central.scanForPeripherals(withServices:[service],options:[CBCentralManagerScanOptionAllowDuplicatesKey:true])
        }
    }

    func scan() {
        cancel();pendingScan=true
        if central==nil { central=CBCentralManager(delegate:self,queue:.main) }
        else { beginScan() }
    }
    private func beginScan() {
        guard let central else { return }
        guard central.state == .poweredOn else {
            if central.state != .unknown && central.state != .resetting { pendingScan=false;fail(bluetoothMessage(central.state)) }
            return
        }
        pendingScan=false;discovering=true;peripherals.removeAll();onEvent?(.status("Searching…"))
        central.scanForPeripherals(withServices:[service],options:[CBCentralManagerScanOptionAllowDuplicatesKey:true])
        deadline=Task { [weak self] in
            try? await Task.sleep(for:.seconds(8));guard !Task.isCancelled else { return }
            self?.central?.stopScan();self?.discovering=false;self?.onEvent?(.scanFinished)
        }
    }
    func read(_ candidate:TemperatureCandidate) { userConnect(candidate,draft:nil,base:nil) }
    func save(_ candidate:TemperatureCandidate,draft:TemperatureDraft,base:TemperatureConfiguration) { userConnect(candidate,draft:draft,base:base) }
    private func userConnect(_ candidate:TemperatureCandidate,draft:TemperatureDraft?,base:TemperatureConfiguration?) {
        if sampling != nil, active != nil {
            sampling=nil
            finish { [weak self] in self?.connect(candidate,draft:draft,base:base) }
        } else { connect(candidate,draft:draft,base:base) }
    }
    private func connect(_ candidate:TemperatureCandidate,draft:TemperatureDraft?,base:TemperatureConfiguration?) {
        guard active==nil,!retiring.contains(candidate.id),central?.state == .poweredOn,
              let p=peripherals[candidate.id] ?? central?.retrievePeripherals(withIdentifiers:[candidate.id]).first else { onEvent?(.failed("Find the sensor again."));return }
        central?.stopScan();deadline?.cancel();pendingScan=false;discovering=false;monitored=nil
        active=p;p.delegate=self;characteristics=[:];capabilities=nil;configuration=nil;telemetry=nil
        generation+=1;encryptedReadRetries=0
        expectedSource=candidate.source;requestedDraft=draft;expectedBase=base;transaction=TemperatureSaveTransaction()
        subscribing=false;writeAcknowledged=false;readbackPending=false;closing=false;completion=nil
        if sampling == nil { onEvent?(.status("Connecting… Tap Pair if asked.")) }
        armTimeout(sampling == nil ? 80 : 8);central?.connect(p)
    }
    func cancel() {
        generation+=1
        deadline?.cancel();central?.stopScan();pendingScan=false;discovering=false;monitored=nil;completion=nil
        transaction.disconnected()
        if let p=active, p.state != .disconnected {
            retiring.insert(p.identifier);central?.cancelPeripheralConnection(p)
        }
        active=nil;closing=false;sampling=nil
    }
    private func fail(_ message:String) {
        let target=sampling
        cancel()
        if let target {
            readWindow.failed(at:now)
            onEvent?(.monitorUnavailable)
            watch(target,liveReadings:liveReadings)
        } else { onEvent?(.failed(message)) }
    }
    private func finishSampling() {
        guard let target=sampling else { return }
        finish { [weak self] in
            guard let self else { return }
            self.sampling=nil
            self.readWindow.disconnected(at:self.now)
            self.watch(target,liveReadings:self.liveReadings)
        }
    }
    private func armTimeout(_ seconds:Double) {
        deadline?.cancel();deadline=Task { [weak self] in
            try? await Task.sleep(for:.seconds(seconds));guard !Task.isCancelled,let self else { return }
            self.fail(self.requestedDraft==nil ? "No response. Check power and try again." : "Couldn’t check the save. Tap refresh.")
        }
    }
    private func finish(_ action:@escaping ()->Void) {
        completion=action;closing=true;armTimeout(4)
        if let p=active { central?.cancelPeripheralConnection(p) }
    }
    func centralManagerDidUpdateState(_ central:CBCentralManager) {
        if pendingScan { beginScan() }
        else if monitored != nil { beginWatch() }
        else if central.state != .poweredOn { fail(bluetoothMessage(central.state)) }
    }
    private func bluetoothMessage(_ state:CBManagerState) -> String {
        switch state {
        case .unauthorized: return "Allow Bluetooth for Smartify in iPhone Settings."
        case .poweredOff: return "Turn on Bluetooth."
        case .unsupported: return "Bluetooth unavailable. Use your iPhone."
        default:return "Bluetooth isn’t ready. Try again."
        }
    }
    func centralManager(_ central:CBCentralManager,didDiscover peripheral:CBPeripheral,advertisementData:[String:Any],rssi RSSI:NSNumber) {
        // peripheral.name may cache a previous alert. Only this packet's name is current.
        guard let name=advertisementData[CBAdvertisementDataLocalNameKey] as? String,
              let signal=TemperatureSignal(localName:name,receivedUptime:now) else { return }
        if let monitored {
            guard peripheral.identifier==monitored.id,signal.source==monitored.source else { return }
            peripherals[peripheral.identifier]=peripheral
            onEvent?(.signal(peripheral.identifier,signal))
            if readWindow.shouldRead(code:signal.code,live:liveReadings,now:now),
               active==nil, !retiring.contains(peripheral.identifier) {
                sampling=monitored
                connect(monitored,draft:nil,base:nil)
            }
            return
        }
        guard discovering else { return }
        peripherals[peripheral.identifier]=peripheral
        onEvent?(.signal(peripheral.identifier,signal))
        onEvent?(.found(.init(id:peripheral.identifier,name:String(format:"Sensor %08X",signal.source),source:signal.source)))
    }
    func centralManager(_ central:CBCentralManager,didConnect p:CBPeripheral) {
        guard p==active,!closing else { return }
        if sampling != nil {
            deadline?.cancel()
            deadline=Task { [weak self] in
                try? await Task.sleep(for:.seconds(6))
                guard !Task.isCancelled else { return }
                self?.finishSampling()
            }
        }
        p.discoverServices([service])
    }
    func centralManager(_ central:CBCentralManager,didFailToConnect p:CBPeripheral,error:Error?) {
        connectionEnded(p,message:"Can’t connect. Check power and try again.")
    }
    func centralManager(_ central:CBCentralManager,didDisconnectPeripheral p:CBPeripheral,error:Error?) {
        connectionEnded(p,message:requestedDraft==nil ? "Disconnected. Tap refresh." : "Disconnected. Tap refresh to check the save.")
    }
    private func connectionEnded(_ p:CBPeripheral,message:String) {
        retiring.remove(p.identifier)
        guard p==active else { return }
        if closing { let done=completion;completion=nil;active=nil;closing=false;deadline?.cancel();done?() }
        else { fail(message) }
    }
    func peripheral(_ p:CBPeripheral,didDiscoverServices error:Error?) {
        guard p==active,!closing else { return }
        guard error==nil,let s=p.services?.first(where:{$0.uuid==service}) else { fail("Can’t read this sensor. Try again.");return }
        p.discoverCharacteristics([uuid(2),uuid(3),uuid(4),uuid(5)],for:s)
    }
    func peripheral(_ p:CBPeripheral,didDiscoverCharacteristicsFor service:CBService,error:Error?) {
        guard p==active,!closing else { return }
        guard error==nil else { fail("Can’t read this sensor. Try again.");return }
        for c in service.characteristics ?? [] { characteristics[c.uuid]=c }
        guard let cap=characteristics[uuid(2)],let config=characteristics[uuid(3)],let command=characteristics[uuid(4)],let sample=characteristics[uuid(5)],
              cap.properties.contains(.read),config.properties.contains(.read),config.properties.contains(.notify),command.properties.contains(.write),sample.properties.contains(.read) else {
            fail("Update the sensor to change its settings.");return
        }
        p.readValue(for:cap)
    }
    func peripheral(_ p:CBPeripheral,didUpdateValueFor c:CBCharacteristic,error:Error?) {
        guard p==active,!closing else { return }
        guard error==nil,let data=c.value else {
            NSLog("Temperature read %@: %@",c.uuid.uuidString,String(describing:error))
            if let error=error as NSError?,error.domain==CBATTErrorDomain,[5,15].contains(error.code),
               c.uuid==uuid(3),!transaction.active,encryptedReadRetries<25 {
                encryptedReadRetries+=1
                if sampling == nil { onEvent?(.status("Tap Pair if asked.")) }
                let token=generation
                Task { [weak self] in
                    try? await Task.sleep(for:.seconds(2))
                    guard let self,self.generation==token,self.active==p,!self.closing else { return }
                    p.readValue(for:c)
                }
                return
            }
            fail("Can’t read the sensor. Reconnect and try again.");return
        }
        if c.uuid==uuid(2) {
            guard let cap=TemperatureCapabilities(data:data),cap.source==expectedSource else { fail("Wrong sensor. Search again.");return }
            capabilities=cap
            let sample = characteristics[uuid(5)]!
            p.readValue(for:characteristics[uuid(3)]!)
            p.readValue(for:sample)
            if (requestedDraft != nil || sampling != nil) && sample.properties.contains(.notify) {
                p.setNotifyValue(true,for:sample)
            }
        } else if c.uuid==uuid(3) {
            guard let config=TemperatureConfiguration(data:data) else { fail("Can’t read the settings. Tap refresh.");return }
            guard let cap=capabilities, config.thresholdTenths<=cap.maximumTenths else {
                fail("Sensor settings are outside its supported range.");return
            }
            if transaction.active {
                transaction.receive(config,source:expectedSource,readback:readbackPending,now:now)
                switch transaction.state {
                case .confirmed:
                    if let sample=telemetry { onEvent?(.reading(p.identifier,cap,config,sample)) }
                    finish { [weak self] in self?.onEvent?(.saved(config)) }
                case .failed(let message):fail(message)
                case .awaitingReadback:requestReadbackIfReady()
                default:break
                }
                return
            }
            guard config.result==0 else { fail("Can’t read the settings. Tap refresh.");return }
            configuration=config
        } else if c.uuid==uuid(5) {
            guard let sample=TemperatureTelemetry(data:data) else { fail("Can’t read temperature. Tap refresh.");return }
            if let last=telemetry?.telemetry, last.sequence==sample.sequence, last.revision==sample.revision,
               last.valid==sample.valid, last.eventCode==sample.eventCode { return }
            telemetry=TemperatureObservation(telemetry:sample,receivedUptime:now)
        }
        readyIfComplete()
    }
    private func readyIfComplete() {
        guard let p=active,let cap=capabilities,let config=configuration,let sample=telemetry else { return }
        onEvent?(.reading(p.identifier,cap,config,sample))
        if sampling != nil {
            if !liveReadings && sample.telemetry.revision==config.revision && sample.isCurrent(now:now) {
                finishSampling()
            }
            return
        }
        guard !subscribing else { return }
        guard let draft=requestedDraft else {
            finish { [weak self] in self?.onEvent?(.loaded(cap,config,sample)) };return
        }
        guard draft.thresholdTenths<=cap.maximumTenths else { fail("Threshold exceeds this sensor’s range.");return }
        guard let base=expectedBase,base.revision==config.revision,base.draft==config.draft else { fail("Settings changed. Tap refresh.");return }
        requestedDraft=draft;subscribing=true;armTimeout(8)
        p.setNotifyValue(true,for:characteristics[uuid(3)]!)
    }
    func peripheral(_ p:CBPeripheral,didUpdateNotificationStateFor c:CBCharacteristic,error:Error?) {
        guard p==active,c.uuid==uuid(3),!closing else { return }
        guard error==nil else { fail("Can’t check the save. Tap refresh.");return }
        if c.isNotifying,let config=configuration,let draft=requestedDraft {
            requestID=requestID==UInt32.max ? 1:requestID+1
            guard let packet=transaction.begin(source:expectedSource,base:config,draft:draft,requestID:requestID,now:now) else { fail("Can’t save. Tap refresh.");return }
            onEvent?(.status("Saving…"));p.writeValue(packet,for:characteristics[uuid(4)]!,type:.withResponse)
        } else if !c.isNotifying,transaction.state == .awaitingReadback {
            readbackPending=true;onEvent?(.status("Checking…"));p.readValue(for:c)
        }
    }
    func peripheral(_ p:CBPeripheral,didWriteValueFor c:CBCharacteristic,error:Error?) {
        guard p==active,c.uuid==uuid(4),!closing else { return }
        guard error==nil else { fail("Couldn’t check the save. Tap refresh.");return }
        writeAcknowledged=true;requestReadbackIfReady()
    }
    private func requestReadbackIfReady() {
        guard writeAcknowledged,transaction.state == .awaitingReadback,!readbackPending,let p=active,let c=characteristics[uuid(3)],c.isNotifying else { return }
        p.setNotifyValue(false,for:c)
    }
}
