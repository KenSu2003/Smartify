import Foundation

public enum WakeAlarmUUID {
    public static let control = "19B2000D-E8F2-537E-4F6C-D104768A1214"
    public static let status = "19B2000E-E8F2-537E-4F6C-D104768A1214"
}
public enum WakeAlarmError: Error, LocalizedError, Equatable {
    case invalid, busy, clockInvalid, timedOut, rejected(ResultStatus)
    public var errorDescription: String? {
        switch self {
        case .invalid: "Couldn’t confirm the bracelet alarm. Reconnect."
        case .busy: "Bracelet busy. Try again shortly."
        case .clockInvalid: "Sync bracelet time."
        case .timedOut: "Alarm not confirmed. Reconnect to check."
        case .rejected(let status): status.message
        }
    }
}
public struct WakeAlarmStatus: Equatable, Sendable {
    public let result: ResultStatus
    public let operation: UInt8
    public let flags: UInt8
    public let requestID: UInt32
    public let revision: UInt32
    public let currentUTC: UInt32
    public let alarmUTC: UInt32
    public var clockValid: Bool { flags & 1 != 0 }
    public var scheduled: Bool { flags & 2 != 0 }
    public var ringing: Bool { flags & 4 != 0 }
    public var allowed: Bool { flags & 8 != 0 }
    public var alarmDate: Date? { scheduled ? Date(timeIntervalSince1970: Double(alarmUTC)) : nil }
    public static func decode(_ data: Data) throws -> Self {
        let b = [UInt8](data)
        guard b.count == 20, b[0] == 1, let result = ResultStatus(rawValue: b[1]),
              b[2] <= 3, b[3] & 0xf0 == 0 else { throw WakeAlarmError.invalid }
        let id = wakeRead(b,4), utc = wakeRead(b,12), alarm = wakeRead(b,16)
        guard (b[2] == 0) == (id == 0), (b[3] & 1 != 0) == (utc != 0),
              (b[3] & 2 != 0) == (alarm != 0), b[3] & 6 != 6,
              alarm == 0 || (1_704_067_200..<4_102_444_800).contains(alarm) else { throw WakeAlarmError.invalid }
        return Self(result: result, operation: b[2], flags: b[3], requestID: id,
                    revision: wakeRead(b,8), currentUTC: utc, alarmUTC: alarm)
    }
}
public enum WakeAlarmRequest: Equatable, Sendable { case sync(Date), set(Date), cancel }
public struct WakeAlarmTransaction {
    private struct Pending {
        let id: UInt32, op: UInt8, value: UInt32, previous: WakeAlarmStatus, deadline: TimeInterval
        var acknowledged = false
        var reply: WakeAlarmStatus?
    }
    private var pending: Pending?
    private var nextID: UInt32 = 0
    public var active: Bool { pending != nil }
    public init() {}
    public mutating func cancel() { pending = nil }
    public mutating func begin(_ request: WakeAlarmRequest, status: WakeAlarmStatus, now: TimeInterval) throws -> Data {
        guard pending == nil else { throw WakeAlarmError.busy }
        guard nextID < .max else { throw WakeAlarmError.invalid }
        let op: UInt8, value: UInt32
        switch request {
        case .sync(let date): op = 1; value = try seconds(date)
        case .set(let date):
            guard status.clockValid else { throw WakeAlarmError.clockInvalid }
            op = 2; value = try seconds(date)
            guard value > status.currentUTC, value-status.currentUTC <= 604_800 else { throw WakeAlarmError.invalid }
        case .cancel: op = 3; value = 0
        }
        nextID += 1
        var b = [UInt8](repeating: 0, count: 20); b[0] = 1; b[1] = op
        wakePut(&b,2,nextID); wakePut(&b,6,op == 1 ? 0 : status.revision); wakePut(&b,10,value)
        pending = Pending(id: nextID,op: op,value: value,previous: status,deadline: now+5)
        return Data(b)
    }
    public mutating func acknowledged(now: TimeInterval) throws -> WakeAlarmStatus? {
        guard var p = pending else { return nil }
        guard now < p.deadline else { throw WakeAlarmError.timedOut }
        p.acknowledged = true; pending = p
        return try finish()
    }
    public mutating func receive(_ data: Data, now: TimeInterval) throws -> WakeAlarmStatus? {
        let status = try WakeAlarmStatus.decode(data)
        guard var p = pending else { return nil }
        guard now < p.deadline else { throw WakeAlarmError.timedOut }
        guard status.requestID == p.id, status.operation == p.op else { return nil }
        p.reply = status; pending = p
        return try finish()
    }
    private mutating func finish() throws -> WakeAlarmStatus? {
        guard let p = pending, p.acknowledged, let reply = p.reply else { return nil }
        guard reply.result == .ok else { throw WakeAlarmError.rejected(reply.result) }
        switch p.op {
        case 1:
            guard reply.clockValid, reply.currentUTC >= p.value, UInt64(reply.currentUTC) <= UInt64(p.value)+5 else { throw WakeAlarmError.invalid }
        case 2:
            guard reply.clockValid, reply.scheduled, reply.alarmUTC == p.value,
                  p.previous.revision < .max, reply.revision == p.previous.revision+1 else { throw WakeAlarmError.invalid }
        default:
            let expected = UInt64(p.previous.revision)+(p.previous.scheduled ? 1 : 0)
            guard !reply.scheduled, UInt64(reply.revision) == expected else { throw WakeAlarmError.invalid }
        }
        pending = nil
        return reply
    }
    private func seconds(_ date: Date) throws -> UInt32 {
        let value = date.timeIntervalSince1970
        guard value.isFinite, value >= 1_704_067_200, value < 4_102_444_800 else { throw WakeAlarmError.invalid }
        return UInt32(value.rounded(.down))
    }
}
private func wakeRead(_ b: [UInt8], _ at: Int) -> UInt32 {
    (0..<4).reduce(0) { $0 | UInt32(b[at+$1]) << (8*$1) }
}
private func wakePut(_ b: inout [UInt8], _ at: Int, _ value: UInt32) {
    for i in 0..<4 { b[at+i] = UInt8(truncatingIfNeeded: value >> (8*i)) }
}
