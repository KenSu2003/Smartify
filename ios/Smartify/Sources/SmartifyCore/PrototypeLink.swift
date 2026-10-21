import Foundation

public struct PrototypeWriteQueue: Sendable {
    public enum Acknowledgement: Equatable, Sendable { case preview, sendStop, stopped, ignore }
    private enum Pending: Sendable { case none, preview, stop }
    private var pending: Pending = .none
    public private(set) var stopping=false
    public init() {}
    public mutating func beginPreview() -> Bool {
        guard !stopping, pending == .none else { return false }
        pending = .preview; return true
    }
    public mutating func requestStop() -> Bool {
        guard !stopping else { return false }
        stopping=true
        if pending == .none { pending = .stop; return true }
        return false
    }
    public mutating func acknowledge() -> Acknowledgement {
        switch pending {
        case .preview:
            if stopping { pending = .stop; return .sendStop }
            pending = .none; return .preview
        case .stop: pending = .none; return .stopped
        case .none: return .ignore
        }
    }
}

/// The standalone prototype accepts a code and returns only a BLE write acknowledgement.
public struct PrototypeLink: Sendable {
    public private(set) var outcome: PreviewOutcome = .idle
    private var connected = false
    private var deadline: TimeInterval = 0
    public init() {}
    public mutating func connect(_ state: Data) throws {
        let bytes=Array(state)
        let code: Int?
        if !bytes.isEmpty, bytes.count <= 8, bytes.allSatisfy({ (48...57).contains($0) }) {
            code=Int(String(decoding:bytes,as:UTF8.self))
        } else if bytes.count == 1 { code=Int(bytes[0]) }
        else if bytes.count == 2, bytes[1] == 0 { code=Int(bytes[0]) }
        else { code=nil }
        guard let code, (0...3).contains(code) else { throw ProtocolError.invalidPacket }
        connected=true; outcome = .idle
    }
    public mutating func begin(_ pattern: VibrationPattern, now: TimeInterval) throws -> Data {
        guard connected else { throw ProtocolError.previewUnavailable }
        guard outcome != .waiting else { throw ProtocolError.busy }
        outcome = .waiting; deadline=now+3
        return Data([pattern.rawValue])
    }
    public mutating func acknowledge(now: TimeInterval) {
        expire(now:now)
        if connected, outcome == .waiting { outcome = .sent }
    }
    public mutating func expire(now: TimeInterval) {
        if outcome == .waiting, now >= deadline { outcome = .unconfirmed; connected=false }
    }
    public mutating func disconnect() {
        connected=false
        if outcome == .waiting { outcome = .unconfirmed }
    }
}
