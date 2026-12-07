import Foundation

public struct ReconnectSchedule: Sendable {
    private var attempt = 0
    private var stopped = false
    public init() {}
    public mutating func nextDelay() -> Double? {
        guard !stopped, attempt < 5 else { return nil }
        defer { attempt += 1 }
        return Double(1 << attempt)
    }
    public mutating func reset() {
        attempt = 0
        stopped = false
    }
    public mutating func connected(requiresInitialSync: Bool) {
        if !requiresInitialSync { reset() }
    }
    public mutating func stop() { stopped = true }
}

public struct EventSyncQueue: Sendable {
    private var pending = false
    public init() {}
    public mutating func request() { pending = true }
    public mutating func clear() { pending = false }
    public mutating func beginIfPossible(_ available: Bool) -> Bool {
        guard pending, available else { return false }
        pending = false
        return true
    }
}

public struct EventRevision: Equatable, Sendable {
    public static let uuid = "19B2000F-E8F2-537E-4F6C-D104768A1214"
    public let boot: UInt64
    public let newest: UInt32
    public let receiver: ReceiverState
    public static func decode(_ data: Data) throws -> Self {
        let bytes = [UInt8](data)
        guard bytes.count == 20, bytes[0] == 1, let receiver = ReceiverState(rawValue: bytes[1]),
              bytes[2] == 0, bytes[3] == 0, bytes[16...19].allSatisfy({ $0 == 0 }) else { throw SyncError.invalidData }
        let boot = syncRead(bytes, 4, 8)
        let newest = UInt32(syncRead(bytes, 12, 4))
        guard boot != 0 else { throw SyncError.invalidData }
        return Self(boot: boot, newest: newest, receiver: receiver)
    }
}

public struct SavedBraceletAlarms: Codable, Sendable {
    public struct Entry: Codable, Sendable {
        public let alarmDate: Date?
        public let confirmedAt: Date
    }
    public private(set) var selectedSource: UInt32?
    public private(set) var devices: [String: Entry] = [:]
    public init() {}
    public mutating func select(_ source: UInt32?) { selectedSource = source }
    public mutating func confirm(source: UInt32, alarmDate: Date?, at date: Date) {
        selectedSource = source
        devices[String(source)] = Entry(alarmDate: alarmDate, confirmedAt: date)
    }
}
