import Foundation

public enum PreviewOutcome: Equatable, Sendable {
    case idle, waiting, accepted, rejected(ResultStatus), unconfirmed
    public var message: String {
        switch self {
        case .idle: "Try the doorbell vibration pattern."
        case .waiting: "Waiting for confirmation…"
        case .accepted: "Request accepted. Feel your bracelet for the vibration."
        case .rejected(let status): status.message
        case .unconfirmed: "No confirmation received. Check your bracelet before trying again."
        }
    }
}

public struct PreviewTransaction: Sendable {
    public private(set) var outcome: PreviewOutcome = .idle
    public private(set) var pendingID: UInt32?
    private var deadline: TimeInterval = 0
    private var lastID: UInt32 = 0
    public var isPending: Bool { pendingID != nil }
    public init() {}

    public mutating func begin(requestID: UInt32, device: DeviceInfo, now: TimeInterval) throws -> Data {
        guard !isPending else { throw ProtocolError.busy }
        guard device.canPreview else { throw ProtocolError.previewUnavailable }
        guard requestID > lastID else { throw ProtocolError.invalidRequestID }
        lastID = requestID; pendingID = requestID; deadline = now + 3; outcome = .waiting
        var bytes = [UInt8](repeating: 0, count: 20)
        bytes[0] = 1; bytes[1] = 4; bytes[10] = 2
        for i in 0..<4 { bytes[2 + i] = UInt8(truncatingIfNeeded: requestID >> (i * 8)) }
        return Data(bytes)
    }

    // GATT acknowledgement confirms transport only; application Result is authoritative.
    public mutating func writeAcknowledged() {}

    @discardableResult public mutating func receive(_ result: CommandResult, now: TimeInterval) -> Bool {
        if expire(now: now) { return false }
        guard let id = pendingID, id == result.requestID, result.operation == 4 else { return false }
        pendingID = nil
        outcome = result.status == .ok ? .accepted : .rejected(result.status)
        return true
    }

    @discardableResult public mutating func expire(now: TimeInterval) -> Bool {
        guard isPending, now >= deadline else { return false }
        pendingID = nil; outcome = .unconfirmed; return true
    }

    public mutating func disconnect() {
        if isPending { outcome = .unconfirmed }
        pendingID = nil
    }
}
