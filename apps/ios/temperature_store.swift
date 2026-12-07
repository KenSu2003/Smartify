import Foundation
import SmartifyCore

@MainActor final class TestTemperatureTransport:TemperatureTransporting {
    var onEvent:((TemperatureTransport.Event)->Void)?
    var reads:[TemperatureCandidate]=[]
    var watches:[TemperatureCandidate]=[]
    var liveModes:[Bool]=[]
    func watch(_ candidate:TemperatureCandidate, liveReadings:Bool) { watches.append(candidate);liveModes.append(liveReadings) }
    func scan() {}
    func read(_ candidate:TemperatureCandidate) { reads.append(candidate) }
    func save(_ candidate:TemperatureCandidate,draft:TemperatureDraft,base:TemperatureConfiguration) {}
    func cancel() {}
}

@main struct TemperatureStoreTests {
    @MainActor static func main() {
        var window=TemperatureReadWindow()
        precondition(!window.shouldRead(code:0,live:false,now:1))
        precondition(window.shouldRead(code:2,live:false,now:1))
        window.disconnected(at:2)
        precondition(!window.shouldRead(code:2,live:true,now:7),"Let the five-second bracelet replay expire")
        precondition(window.shouldRead(code:2,live:false,now:7.25))
        window.disconnected(at:10)
        precondition(!window.shouldRead(code:0,live:true,now:10.5))
        precondition(window.shouldRead(code:0,live:true,now:11),"An idle sensor can resume its stream")
        window.failed(at:20)
        precondition(!window.shouldRead(code:0,live:true,now:21))
        precondition(window.shouldRead(code:2,live:false,now:26))
        let transport=TestTemperatureTransport()
        let defaults=UserDefaults(suiteName:"temperature-store-tests-\(UUID())")!
        let subject=TemperatureStore(transport:transport,defaults:defaults)
        let a=TemperatureCandidate(id:UUID(),name:"A",source:1),b=TemperatureCandidate(id:UUID(),name:"B",source:2)
        subject.scan();transport.onEvent?(.found(a));transport.onEvent?(.found(b));transport.onEvent?(.scanFinished)
        subject.select(a);subject.select(b)
        subject.resumeMonitoring()
        precondition(transport.watches.isEmpty,"Foreground lifecycle cannot replace an active read with a scan")
        precondition(subject.selected==a && transport.reads==[a],"A pending read must reject another selection without relabeling it")
        func capabilities(_ source:UInt8, legacy:Bool = false) -> TemperatureCapabilities {
            let limit = legacy ? 1500 : 3800
            return TemperatureCapabilities(data:Data([1,4,source,0,0,0,0,0,UInt8(limit & 255),UInt8(limit >> 8),1,0,20,0,7,1,0,0,0,0]))!
        }
        let config=TemperatureConfiguration(data:Data([1,0,0,0,0,0,0,0,0,0,0xc2,1,1,0,0,0,0,0,0,0]))!
        let sample=TemperatureTelemetry(data:Data([1,1,0xca,8,0,0,1,0,0,0,100,0,0,0,0,0,0,0,0,0]))!
        let observed=TemperatureObservation(telemetry:sample,receivedUptime:10)
        transport.onEvent?(.loaded(capabilities(1,legacy:true),config,observed))
        precondition(subject.configuration?.thresholdTenths==450 && subject.selected==a)
        precondition(subject.telemetry?.age(now:40)==30.1,"Pairing completion must preserve the original sample receipt time")
        subject.valueText="380.0";precondition(!subject.canSave, "Older firmware only accepts thresholds through 150°C")
        subject.select(b);transport.onEvent?(.loaded(capabilities(1,legacy:true),config,observed))
        precondition(subject.configuration==nil,"An obsolete result from A must never populate selected B")
        transport.onEvent?(.loaded(capabilities(2),config,observed));precondition(subject.configuration?.thresholdTenths==450 && subject.selected==b)
        precondition(transport.watches.last==b,"Verified sensor should be monitored without holding a connection")
        subject.setFahrenheit(true);subject.valueText="716";precondition(subject.canSave)
        subject.valueText="716.1";precondition(!subject.canSave);subject.setFahrenheit(false)
        subject.enterTemperature()
        precondition(transport.liveModes.last==true)
        subject.leave()
        precondition(transport.liveModes.last==false)
        let now=ProcessInfo.processInfo.systemUptime
        func signal(_ source:Int,_ code:Int,_ time:Double)->TemperatureSignal {
            TemperatureSignal(localName:String(format:"SMARTIFY-%08X-%03d",source,code),receivedUptime:time)!
        }
        func sampleAt(_ value:Int,_ seq:UInt8,_ time:Double, valid:Bool=true, revision:UInt8=0, ageMS:Int=0) -> TemperatureObservation {
            let packet=Data([1, valid ? 3:6,UInt8(value&255),UInt8(value>>8),0,0,seq,0,0,0,UInt8(ageMS&255),UInt8(ageMS>>8),0,0,revision,0,0,0,2,0])
            return .init(telemetry:TemperatureTelemetry(data:packet)!,receivedUptime:time)
        }
        var received:[TemperatureSignal]=[]
        subject.onSignal={ received.append($0) }
        let raw=signal(2,2,now-1)
        let above=sampleAt(4500,8,now-1)
        transport.onEvent?(.signal(b.id,raw))
        precondition(subject.signal==nil && received.isEmpty,"Held code alone cannot trigger heat")
        transport.onEvent?(.reading(a.id,capabilities(2),config,above))
        transport.onEvent?(.reading(b.id,capabilities(1),config,above))
        precondition(received.isEmpty,"The peripheral and source must both match")
        transport.onEvent?(.reading(b.id,capabilities(2),config,above))
        precondition(subject.alertState(now:now) == .heat && received.count==1)
        transport.onEvent?(.reading(b.id,capabilities(2),config,sampleAt(2200,7,now-0.9,ageMS:1500)))
        precondition(subject.telemetry==above && subject.alertState(now:now) == .heat,
                     "An older cool measurement must not replace the value used by the heat banner")
        precondition(subject.takeAlertTransition(now:now) == .heat)
        transport.onEvent?(.reading(b.id,capabilities(2),config,above))
        precondition(received.count==1 && subject.takeAlertTransition(now:now)==nil)
        precondition(subject.takeAlertTransition(now:now+11) == .unavailable)
        precondition(subject.takeAlertTransition(now:now+12)==nil)
        subject.enterTemperature();subject.choose(1500);subject.enabled=false
        let below=sampleAt(4499,9,now-0.8)
        transport.onEvent?(.reading(b.id,capabilities(2),config,below))
        precondition(subject.telemetry==below && subject.alertState(now:now) == .none)
        precondition(subject.draft?.thresholdTenths==1500 && !subject.enabled,"Live readings preserve edits")
        transport.onEvent?(.signal(b.id,raw))
        precondition(subject.alertState(now:now) == .none)
        transport.onEvent?(.reading(b.id,capabilities(2),config,sampleAt(5000,10,now-0.7,revision:1)))
        precondition(subject.telemetry==below && subject.alertState(now:now) == .none)
        transport.onEvent?(.reading(b.id,capabilities(2),config,sampleAt(5000,10,now-0.6)))
        precondition(subject.alertState(now:now) == .heat,"Use applied settings, even with an unsaved draft")
        transport.onEvent?(.reading(b.id,capabilities(2),config,sampleAt(5000,11,now-0.5,valid:false)))
        precondition(subject.telemetry?.telemetry.fault==true && subject.alertState(now:now) == .unavailable)
        transport.onEvent?(.signal(b.id,signal(2,3,now-0.4)))
        precondition(subject.alertState(now:now) == .alarm,"Microphone alarm remains independent")
        subject.leave()
        transport.onEvent?(.signal(b.id,signal(2,0,now-0.3)))
        precondition(subject.alertState(now:now) == .none)
        subject.scan();transport.onEvent?(.scanFinished)
        precondition(transport.watches.last==b)
        subject.select(a);transport.onEvent?(.failed("Unavailable"))
        precondition(transport.watches.last==b,"A failed search preserves the verified target")
        subject.select(b)
        let last=sampleAt(4600,12,now-0.1)
        transport.onEvent?(.reading(b.id,capabilities(2),config,last))
        precondition(subject.busy && subject.telemetry==last && subject.alertState(now:now) == .heat)
        let count=received.count
        transport.onEvent?(.loaded(capabilities(2),config,last))
        precondition(received.count==count,"Disconnect completion must not repeat the sample")
        let off=TemperatureConfiguration(data:Data([1,0,1,0,0,0,1,0,0,0,0xc2,1,0,1,0,0,0,0,0,0]))!
        transport.onEvent?(.saved(off))
        precondition(subject.signal?.code==0 && subject.configuration?.enabled==false)
        transport.onEvent?(.signal(b.id,raw))
        precondition(subject.signal?.code==0,"A held event cannot override confirmed disabled alerts")
        let restored=TemperatureStore(transport:TestTemperatureTransport(),defaults:defaults)
        precondition(restored.selected==b && restored.configuration==nil,"Restore verified identity, not an old setting or live state")
        print("Temperature store: selection, source correlation, passive monitoring, drafts, expiry and restore passed")
    }
}
