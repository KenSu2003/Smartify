import Foundation
import Combine
import SmartifyCore

@MainActor final class TemperatureStore: ObservableObject {
    @Published var candidates:[TemperatureCandidate]=[]
    @Published var selected:TemperatureCandidate?
    @Published private(set) var maximumTenths = TemperatureDraft.maximumTenths
    @Published var configuration:TemperatureConfiguration?
    @Published var telemetry:TemperatureObservation?
    @Published var busy=false
    @Published var status="Find your sensor."
    @Published var valueText="60.0"
    @Published var enabled=true
    @Published var fahrenheit=false
    @Published var uncertain=false
    @Published private(set) var signal:TemperatureSignal?
    @Published private(set) var signalAvailable=false
    private var lastPresentedAlert: TemperatureAlertState = .none
    var onSignal:((TemperatureSignal)->Void)?
    private let transport:TemperatureTransporting
    private let defaults:UserDefaults
    private var verified:TemperatureCandidate?
    private var viewingTemperature = false
    private var fixture:String?
    #if DEBUG
    private var fixtureTask:Task<Void,Never>?
    #endif
    var isTestData:Bool { fixture != nil }
    var draft:TemperatureDraft? { Double(valueText.trimmingCharacters(in:.whitespacesAndNewlines)).flatMap { TemperatureDraft(value:$0,fahrenheit:fahrenheit,enabled:enabled,maximumTenths:maximumTenths) } }
    var canSave:Bool { !busy && !uncertain && selected != nil && configuration != nil && draft != nil }
    init(transport:TemperatureTransporting?=nil,defaults:UserDefaults = .standard) {
        self.transport=transport ?? TemperatureTransport()
        self.defaults=defaults
        self.transport.onEvent={ [weak self] event in self?.receive(event) }
        #if DEBUG
        let args=ProcessInfo.processInfo.arguments
        if let i=args.firstIndex(of:"--temperature-fixture"),args.indices.contains(i+1) {
            fixture=args[i+1];selected=TemperatureCandidate(id:UUID(),name:"Test sensor FF0E0E13",source:0xff0e0e13)
            apply(Self.fixtureConfiguration(threshold:600,revision:0,request:0),sample:nil)
            status="Ready";verified=selected
            if let fixture,fixture.hasPrefix("heat") {
                let start=ProcessInfo.processInfo.systemUptime
                fixtureTask=Task { [weak self] in
                    while !Task.isCancelled {
                        guard let self else { return }
                        let now=ProcessInfo.processInfo.systemUptime,elapsed=now-start
                        if fixture != "heat-lost" || elapsed<1 {
                            let code=fixture=="heat-clears" && elapsed>=10 ? "000":"002"
                            if let signal=TemperatureSignal(localName:"SMARTIFY-FF0E0E13-"+code,receivedUptime:now) { self.publish(signal) }
                        }
                        try? await Task.sleep(for:.milliseconds(500))
                    }
                }
            }
            return
        }
        #endif
        if let data=defaults.data(forKey:"temperatureVerifiedSensor"),
           let candidate=try? JSONDecoder().decode(TemperatureCandidate.self,from:data),candidate.source>0 {
            selected=candidate;verified=candidate;status="Waiting for sensor…"
        }
    }
    func alertState(now:TimeInterval)->TemperatureAlertState {
        guard let signal else { return .none }
        return signalAvailable ? signal.state(now:now) : (signal.code>=2 ? .unavailable:.none)
    }
    func takeAlertTransition(now: TimeInterval) -> TemperatureAlertState? {
        let state = alertState(now: now)
        guard state != lastPresentedAlert else { return nil }
        lastPresentedAlert = state
        return signal == nil ? nil : state
    }
    func resumeMonitoring() {
        guard !busy,!isTestData,let verified else { return }
        transport.watch(verified, liveReadings: viewingTemperature && selected?.id == verified.id)
    }
    func enterTemperature() {
        viewingTemperature=true
        #if DEBUG
        if fixture=="temperature-stream", let target=verified, let config=configuration {
            fixtureTask?.cancel()
            fixtureTask=Task { [weak self] in
                for (index,value) in [6100,5990].enumerated() {
                    if index>0 { try? await Task.sleep(for:.seconds(3)) }
                    guard !Task.isCancelled, let self else { return }
                    var bytes=[UInt8](repeating:0,count:20)
                    bytes[0]=1;bytes[1]=3;bytes[2]=UInt8(truncatingIfNeeded:value)
                    bytes[3]=UInt8(value>>8);bytes[6]=UInt8(index+1);bytes[18]=2
                    let sample=TemperatureTelemetry(data:Data(bytes))!
                    self.receiveReading(id:target.id,source:target.source,config:config,
                        sample:.init(telemetry:sample,receivedUptime:ProcessInfo.processInfo.systemUptime))
                }
            }
        }
        #endif
        resumeMonitoring()
    }
    func scan() { guard !busy else { return };busy=true;candidates=[];configuration=nil;selected=nil;telemetry=nil;uncertain=false;transport.scan() }
    func select(_ candidate:TemperatureCandidate) { guard !busy else { return };selected=candidate;configuration=nil;telemetry=nil;busy=true;uncertain=false;transport.read(candidate) }
    func refresh() {
        guard let selected,!busy else { return };busy=true
        #if DEBUG
        if fixture != nil { uncertain=false;busy=false;status="Test data — refreshed";return }
        #endif
        transport.read(selected)
    }
    func choose(_ threshold:Int) { let value=TemperatureDraft(thresholdTenths:threshold,enabled:enabled)!;valueText=String(format:"%.1f",value.value(fahrenheit:fahrenheit)) }
    func setFahrenheit(_ value:Bool) {
        guard value != fahrenheit else { return }
        let previous=draft;fahrenheit=value
        if let previous { valueText=String(format:"%.1f",previous.value(fahrenheit:value)) }
        else { valueText="" }
    }
    func save() {
        guard canSave,let selected,let configuration,let draft else { return }
        busy=true;status="Saving…"
        #if DEBUG
        if let fixture {
            var transaction=TemperatureSaveTransaction()
            _=transaction.begin(source:selected.source,base:configuration,draft:draft,requestID:7,now:0)
            if fixture=="failure" {
                transaction.tick(now:7)
                if case .failed(let message)=transaction.state { receive(.failed(message)) }
            } else {
                let saved=Self.fixtureConfiguration(threshold:draft.thresholdTenths,revision:configuration.revision+1,request:7,enabled:draft.enabled)
                transaction.receive(saved,source:selected.source,readback:false,now:1)
                transaction.receive(saved,source:selected.source,readback:true,now:2)
                if transaction.state == .confirmed { receive(.saved(saved)) }
            }
            return
        }
        #endif
        transport.save(selected,draft:draft,base:configuration)
    }
    func leave() {
        viewingTemperature=false
        #if DEBUG
        if fixture=="temperature-stream" { fixtureTask?.cancel() }
        #endif
        if busy { transport.cancel();busy=false;uncertain=configuration != nil;status="Disconnected. Tap refresh." }
        if configuration==nil { selected=verified }
        resumeMonitoring()
    }
    private func receive(_ event:TemperatureTransport.Event) {
        switch event {
        case .found(let candidate):
            if !candidates.contains(where:{$0.id==candidate.id}) { candidates.append(candidate) }
        case .status(let message):status=message
        case .scanFinished:busy=false;status=candidates.isEmpty ? "No sensor found. Check its power.":"Choose a sensor.";resumeMonitoring()
        case .loaded(let capabilities,let config,let sample):
            guard busy,let selected,capabilities.source==selected.source else { return }
            maximumTenths=capabilities.maximumTenths
            apply(config,sample:telemetry?.telemetry.revision==config.revision ? telemetry:nil);busy=false;uncertain=false
            status=config.persisted ? "Ready":"Not saved yet"
            rememberSensor()
            receiveReading(id:selected.id,source:capabilities.source,config:config,sample:sample)
            resumeMonitoring()
        case .reading(let id,let cap,let config,let sample):
            if !busy, !uncertain, selected?.id == id, verified?.id == id, verified?.source == cap.source,
               config.revision == sample.telemetry.revision, configuration != config {
                let keepDraft = configuration.map { draft != $0.draft } ?? false
                maximumTenths=cap.maximumTenths
                configuration=config
                if !keepDraft { enabled=config.enabled;choose(config.thresholdTenths) }
                status=config.persisted ? "Ready":"Not saved yet"
            }
            receiveReading(id:id,source:cap.source,config:config,sample:sample)
        case .saved(let config):
            apply(config,sample:telemetry?.telemetry.revision==config.revision ? telemetry:nil);busy=false;uncertain=false
            status=isTestData ? "Test data — saved":"Saved"
            rememberSensor()
            if let verified, let clear=TemperatureSignal(disabledBy:config,source:verified.source,now:ProcessInfo.processInfo.systemUptime) {
                if signal?.code==3 { onSignal?(clear) } else { publish(clear) }
            } else if telemetry==nil && signal?.code==2 { signalAvailable=false }
            resumeMonitoring()
        case .failed(let message):busy=false;uncertain=configuration != nil;status=message;resumeMonitoring()
        case .signal(let id,let received):
            guard id==verified?.id,received.source==verified?.source,received.code != 2 else { return }
            publish(received)
        case .monitorUnavailable:signalAvailable=false
        }
    }
    private func receiveReading(id: UUID, source: UInt32, config: TemperatureConfiguration, sample: TemperatureObservation) {
        guard verified?.id == id, verified?.source == source,
              sample.telemetry.revision == config.revision else { return }
        if sample.telemetry.valid, let signal, signal.code==2,
           sample.measuredUptime < signal.receivedUptime { return }
        if selected?.id == id {
            if let previous=telemetry {
                guard sample.receivedUptime >= previous.receivedUptime else { return }
                if previous.telemetry.valid && sample.telemetry.valid {
                    guard sample.measuredUptime >= previous.measuredUptime else { return }
                    if previous.telemetry == sample.telemetry && previous != sample { return }
                }
            }
            telemetry=sample
        }
        let now=ProcessInfo.processInfo.systemUptime
        guard sample.isCurrent(now:now) else {
            if signal.map({ sample.receivedUptime >= $0.receivedUptime }) ?? false { signalAvailable=false }
            return
        }
        guard signal.map({ sample.measuredUptime > $0.receivedUptime }) ?? true,
              let update=TemperatureSignal(source:source,configuration:config,observation:sample,now:now) else { return }
        publish(update)
    }
    private func publish(_ update:TemperatureSignal) {
        signal=update;signalAvailable=true;onSignal?(update)
    }
    private func rememberSensor() {
        guard !isTestData,let selected else { return }
        if verified != selected { signal=nil;signalAvailable=false }
        verified=selected
        if let data=try? JSONEncoder().encode(selected) { defaults.set(data,forKey:"temperatureVerifiedSensor") }
    }
    private func apply(_ config:TemperatureConfiguration,sample:TemperatureObservation?) {
        configuration=config;enabled=config.enabled;choose(config.thresholdTenths);telemetry=sample
    }
    #if DEBUG
    private static func fixtureConfiguration(threshold:Int,revision:UInt32,request:UInt32,enabled:Bool=true) -> TemperatureConfiguration {
        var b=[UInt8](repeating:0,count:20);b[0]=1
        for i in 0..<4 { b[2+i]=UInt8(truncatingIfNeeded:request>>(8*i));b[6+i]=UInt8(truncatingIfNeeded:revision>>(8*i)) }
        b[10]=UInt8(threshold&255);b[11]=UInt8(threshold>>8);b[12]=enabled ? 1:0;b[13]=revision>0 ? 1:0
        return TemperatureConfiguration(data:Data(b))!
    }
    #endif
}
