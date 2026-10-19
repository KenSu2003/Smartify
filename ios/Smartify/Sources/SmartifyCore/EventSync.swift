import Foundation

public enum SyncUUID {
    public static let control = "19B20004-E8F2-537E-4F6C-D104768A1214"
    public static let snapshot = "19B20005-E8F2-537E-4F6C-D104768A1214"
    public static let event = "19B20006-E8F2-537E-4F6C-D104768A1214"
}
public enum SyncError: Error, LocalizedError, Equatable {
    case invalidData, outOfOrder, timedOut, invalidHistory
    public var errorDescription: String? {
        switch self {
        case .invalidData: "The bracelet returned invalid sync data. Reconnect to try again."
        case .outOfOrder: "The sync response did not match the request. Reconnect to try again."
        case .timedOut: "Sync timed out. Your saved events are available. Reconnect to try again."
        case .invalidHistory: "Saved history could not be read."
        }
    }
}
public enum ReceiverState: UInt8, Codable, Sendable {
    case unavailable = 0, recovering = 1, ready = 2, offline = 3
    public var label: String {
        switch self {
        case .unavailable: "Sensor receiver unavailable"
        case .recovering: "Restoring sensor connection"
        case .ready: "Sensor receiver ready"
        case .offline: "Sensor connection lost"
        }
    }
}
public struct SyncSnapshot: Equatable, Sendable {
    public let receiver: ReceiverState
    public let requestID: UInt32
    public let boot: UInt64
    public let count: Int
    public let flags: UInt8
    public let newest: UInt32
    public var oldest: UInt32 { count == 0 ? 0 : newest - UInt32(count) + 1 }
    public static func decode(_ data: Data, requestID: UInt32, boot: UInt64) throws -> Self {
        let b=[UInt8](data)
        guard b.count == 20, b[0] == 1, let receiver=ReceiverState(rawValue:b[1]),
              requestID != 0, boot != 0, syncRead(b,2,4) == requestID, syncRead(b,6,8) == boot,
              b[14] <= 32, b[15] & ~3 == 0 else { throw SyncError.invalidData }
        let count=Int(b[14]), newest=UInt32(syncRead(b,16,4))
        guard count == 0 ? newest == 0 : newest >= count else { throw SyncError.invalidData }
        return Self(receiver:receiver,requestID:requestID,boot:boot,count:count,flags:b[15],newest:newest)
    }
}
public enum AlertKind: UInt8, Codable, Sendable { case doorbell=1, smoke=2, sound=3
    public var label: String { switch self { case .doorbell: "Doorbell"; case .smoke: "Smoke alert"; case .sound: "Sound detected" } }
    public var symbol: String { switch self { case .doorbell: "bell"; case .smoke: "smoke"; case .sound: "waveform" } }
}
public enum AlertOutcome: UInt8, Codable, Sendable { case received=0, vibrationStarted=1, interrupted=2
    public var label: String { switch self { case .received: "Received"; case .vibrationStarted: "Vibration requested"; case .interrupted: "Interrupted" } }
}
public struct BraceletEvent: Equatable, Sendable {
    public let sequence: UInt32
    public let source: UInt32
    public let sourceEventID: UInt32
    public let ageSeconds: UInt32
    public let kind: AlertKind
    public let outcome: AlertOutcome
    public static func decode(_ data: Data) throws -> Self {
        let b=[UInt8](data)
        guard b.count == 20, b[0] == 1, b[3] == 0, let kind=AlertKind(rawValue:b[1]), let outcome=AlertOutcome(rawValue:b[2]) else { throw SyncError.invalidData }
        let sequence=UInt32(syncRead(b,4,4)), source=UInt32(syncRead(b,8,4)), eventID=UInt32(syncRead(b,16,4))
        guard sequence != 0, source != 0, eventID != 0 else { throw SyncError.invalidData }
        return Self(sequence:sequence,source:source,sourceEventID:eventID,ageSeconds:UInt32(syncRead(b,12,4)),kind:kind,outcome:outcome)
    }
}
public enum SyncAction: Equatable {
    case write(Data), readSnapshot, readEvent, finished(SyncSnapshot,[BraceletEvent])
}
public struct SyncTransaction {
    private enum Step { case idle, beginWrite, header, selectWrite, event }
    private var step: Step = .idle
    private var started=0.0, operationStarted=0.0
    private var requestID: UInt32=0
    private var boot: UInt64=0
    private var snapshot: SyncSnapshot?
    private var events: [BraceletEvent]=[]
    public var active: Bool { step != .idle }
    public init() {}
    public mutating func begin(requestID:UInt32, boot:UInt64, now:Double) throws -> SyncAction {
        guard !active, requestID != 0, boot != 0 else { throw SyncError.outOfOrder }
        self.requestID=requestID; self.boot=boot; started=now; operationStarted=now
        events=[]; snapshot=nil; step = .beginWrite
        return .write(control(operation:1,sequence:0))
    }
    public func checkDeadline(now:Double) throws {
        guard active else { throw SyncError.outOfOrder }
        guard now-started < 20, now-operationStarted < 3 else { throw SyncError.timedOut }
    }
    public mutating func cancel() { step = .idle; events=[]; snapshot=nil }
    public mutating func acknowledged(now:Double) throws -> SyncAction {
        try checkDeadline(now:now)
        switch step {
        case .beginWrite: step = .header; operationStarted=now; return .readSnapshot
        case .selectWrite: step = .event; operationStarted=now; return .readEvent
        default: throw SyncError.outOfOrder
        }
    }
    public mutating func receiveSnapshot(_ data:Data, now:Double) throws -> SyncAction {
        try checkDeadline(now:now); guard step == .header else { throw SyncError.outOfOrder }
        snapshot=try SyncSnapshot.decode(data,requestID:requestID,boot:boot)
        return next(now:now)
    }
    public mutating func receiveEvent(_ data:Data, now:Double) throws -> SyncAction {
        try checkDeadline(now:now); guard step == .event, let snapshot else { throw SyncError.outOfOrder }
        let event=try BraceletEvent.decode(data)
        guard event.sequence == snapshot.oldest + UInt32(events.count) else { throw SyncError.outOfOrder }
        events.append(event); return next(now:now)
    }
    private mutating func next(now:Double) -> SyncAction {
        let s=snapshot!
        if events.count == s.count { step = .idle; return .finished(s,events) }
        step = .selectWrite; operationStarted=now
        return .write(control(operation:2,sequence:s.oldest+UInt32(events.count)))
    }
    private func control(operation:UInt8, sequence:UInt32) -> Data {
        var b=[UInt8](repeating:0,count:20); b[0]=1; b[1]=operation
        syncPut(&b,2,UInt64(requestID),4); syncPut(&b,6,boot,8); syncPut(&b,14,UInt64(sequence),4)
        return Data(b)
    }
}
private func syncRead(_ b:[UInt8],_ offset:Int,_ count:Int) -> UInt64 {
    (0..<count).reduce(0) { $0 | UInt64(b[offset+$1]) << (8*$1) }
}
private func syncPut(_ b:inout [UInt8],_ offset:Int,_ value:UInt64,_ count:Int) {
    for i in 0..<count { b[offset+i]=UInt8(truncatingIfNeeded:value >> (8*i)) }
}
