import Foundation
public struct TemperatureCapabilities: Equatable, Sendable {
    public let source: UInt32
    public let maximumTenths: Int
    public init?(data: Data) {
        let b=Array(data)
        guard b.count==20, b[0]==1, b[1]==4, little(b,2)>0,
              little(b,6,2)==0, [1500, UInt32(TemperatureDraft.maximumTenths)].contains(little(b,8,2)), little(b,10,2)==1,
              little(b,12,2)==20, b[14]==7, b[15]==1, b[16...19].allSatisfy({$0==0}) else { return nil }
        source=little(b,2)
        maximumTenths=Int(little(b,8,2))
    }
}
public struct TemperatureConfiguration: Equatable, Sendable {
    public let result: UInt8
    public let requestID, revision: UInt32
    public let thresholdTenths: Int
    public let enabled, persisted: Bool
    public init?(data: Data) {
        let b=Array(data)
        guard b.count==20,b[0]==1,b[1]<=4,little(b,10,2)<=UInt32(TemperatureDraft.maximumTenths),b[12]<=1,b[13]<=1,
              b[14...19].allSatisfy({$0==0}), (b[13]==0 ? little(b,6)==0 : little(b,6)>0) else { return nil }
        result=b[1];requestID=little(b,2);revision=little(b,6);thresholdTenths=Int(little(b,10,2));enabled=b[12]==1;persisted=b[13]==1
    }
    public var draft: TemperatureDraft { TemperatureDraft(thresholdTenths: thresholdTenths,enabled: enabled)! }
}
public struct TemperatureTelemetry: Equatable, Sendable {
    public let centiC: Int32
    public let sequence, ageMS, revision: UInt32
    public let valid, hot, fault: Bool
    public let eventCode: UInt8
    public init?(data: Data) {
        let b=Array(data)
        guard b.count==20,b[0]==1,b[1]&0xf8==0,b[18]<=3,b[19]==0,
              b[1]&5 != 5 else { return nil }
        centiC=Int32(bitPattern:little(b,2));sequence=little(b,6);ageMS=little(b,10);revision=little(b,14)
        valid=b[1]&1 != 0 && ageMS<=3000 && (-7000...38000).contains(centiC)
        hot=b[1]&2 != 0;fault=b[1]&4 != 0 || !valid;eventCode=b[18]
    }
}
public struct TemperatureDraft: Equatable, Sendable {
    public static let maximumTenths = 3800
    public let thresholdTenths: Int
    public let enabled: Bool
    public init?(thresholdTenths: Int, enabled: Bool) {
        guard (0...Self.maximumTenths).contains(thresholdTenths) else { return nil }
        self.thresholdTenths=thresholdTenths;self.enabled=enabled
    }
    public init?(value: Double, fahrenheit: Bool, enabled: Bool, maximumTenths: Int = Self.maximumTenths) {
        guard value.isFinite else { return nil }
        let c=fahrenheit ? (value-32)*5/9 : value
        guard c>=0,c<=Double(maximumTenths)/10,maximumTenths<=Self.maximumTenths else { return nil }
        self.init(thresholdTenths:Int((c*10).rounded()),enabled:enabled)
    }
    public func value(fahrenheit: Bool) -> Double {
        let c=Double(thresholdTenths)/10;return fahrenheit ? c*9/5+32 : c
    }
    public func command(requestID: UInt32,revision: UInt32) -> Data? {
        guard requestID>0,revision<UInt32.max else { return nil }
        var b=[UInt8](repeating:0,count:20);b[0]=1;b[1]=1
        put(&b,2,requestID);put(&b,6,revision);put(&b,10,UInt32(thresholdTenths),2);b[12]=enabled ? 1:0;return Data(b)
    }
}
public struct TemperatureObservation: Equatable, Sendable {
    public let telemetry:TemperatureTelemetry
    public let receivedUptime:TimeInterval
    public init(telemetry:TemperatureTelemetry,receivedUptime:TimeInterval) { self.telemetry=telemetry;self.receivedUptime=receivedUptime }
    public var measuredUptime:TimeInterval { receivedUptime - Double(telemetry.ageMS)/1000 }
    public func age(now:TimeInterval) -> TimeInterval { Double(telemetry.ageMS)/1000+max(0,now-receivedUptime) }
    public func isCurrent(now:TimeInterval) -> Bool { telemetry.valid && !telemetry.fault && age(now:now)<=3 }
}

public enum TemperatureAlertState: Equatable, Sendable {
    case none, heat, alarm, unavailable
}

public struct TemperatureSignal: Equatable, Sendable {
    public let source:UInt32
    public let code:UInt8
    public let receivedUptime:TimeInterval
    public let rearmsHeat:Bool
    public init?(disabledBy configuration:TemperatureConfiguration, source:UInt32, now:TimeInterval) {
        guard source>0, !configuration.enabled, configuration.persisted, configuration.result==0 else { return nil }
        self.source=source;receivedUptime=now;code=0;rearmsHeat=true
    }
    public init?(localName:String,receivedUptime:TimeInterval) {
        let parts=localName.split(separator:"-",omittingEmptySubsequences:false)
        guard parts.count==3,parts[0]=="SMARTIFY",parts[1].count==8,
              parts[1].allSatisfy({$0.isASCII && $0.isHexDigit}),
              let source=UInt32(parts[1],radix:16),source>0,
              ["000","001","002","003"].contains(String(parts[2])),
              let code=UInt8(parts[2]),receivedUptime.isFinite else { return nil }
        self.source=source;self.code=code;self.receivedUptime=receivedUptime
        rearmsHeat = code < 2
    }
    public init?(source: UInt32, configuration: TemperatureConfiguration, observation: TemperatureObservation, now: TimeInterval) {
        let sample = observation.telemetry
        guard source > 0, configuration.revision == sample.revision,
              observation.isCurrent(now: now) else { return nil }
        self.source = source
        let threshold = Int32(configuration.thresholdTenths) * 10
        let aboveThreshold = configuration.enabled && sample.centiC >= threshold
        code = sample.eventCode == 3 ? 3 : (aboveThreshold ? 2 : 0)
        rearmsHeat = !configuration.enabled || sample.centiC <= threshold - 200
        receivedUptime = observation.measuredUptime
    }
    public func state(now:TimeInterval)->TemperatureAlertState {
        guard code==2 || code==3 else { return .none }
        guard now>=receivedUptime,now-receivedUptime<=10 else { return .unavailable }
        return code==2 ? .heat:.alarm
    }
}

/// Keep one notification per heat episode across reconnects and small temperature fluctuations.
public struct TemperatureNotificationGate: Codable, Sendable {
    private var notified=Set<UInt32>()
    private var pending=Set<UInt32>()
    private var retryAfter:[UInt32:TimeInterval]=[:]
    private enum CodingKeys:String,CodingKey { case notified }
    public init() {}
    public mutating func receive(_ signal:TemperatureSignal)->Bool {
        if signal.code<2 {
            if signal.rearmsHeat { notified.remove(signal.source) }
            pending.remove(signal.source);retryAfter[signal.source]=nil;return false
        }
        guard signal.code==2,!notified.contains(signal.source),!pending.contains(signal.source),
              signal.receivedUptime >= (retryAfter[signal.source] ?? 0) else { return false }
        pending.insert(signal.source);return true
    }
    public mutating func delivered(source:UInt32) {
        if pending.remove(source) != nil { notified.insert(source);retryAfter[source]=nil }
    }
    public mutating func failed(source:UInt32,now:TimeInterval) {
        if pending.remove(source) != nil { retryAfter[source]=now+5 }
    }
}
private func little(_ b:[UInt8],_ offset:Int,_ count:Int=4) -> UInt32 {
    (0..<count).reduce(0) { $0 | UInt32(b[offset+$1]) << (8*$1) }
}
private func put(_ b:inout [UInt8],_ offset:Int,_ value:UInt32,_ count:Int=4) {
    for i in 0..<count { b[offset+i]=UInt8(truncatingIfNeeded:value>>(8*i)) }
}
