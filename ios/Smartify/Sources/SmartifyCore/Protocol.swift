import Foundation

public enum BraceletUUID {
    public static let service = "19B20000-E8F2-537E-4F6C-D104768A1214"
    public static let deviceInfo = "19B20001-E8F2-537E-4F6C-D104768A1214"
    public static let command = "19B20002-E8F2-537E-4F6C-D104768A1214"
    public static let result = "19B20003-E8F2-537E-4F6C-D104768A1214"
}

public enum ProtocolError: Error, LocalizedError, Equatable, Sendable {
    case invalidPacket, unsupportedVersion, unsupportedDevice, unsupportedPattern, previewUnavailable, busy, invalidRequestID
    public var errorDescription: String? {
        switch self {
        case .invalidPacket: "The bracelet returned invalid data. Check the firmware interface."
        case .unsupportedVersion: "This firmware protocol is not supported."
        case .unsupportedDevice: "This device is not a supported Smartify bracelet."
        case .unsupportedPattern: "This vibration pattern version is not supported."
        case .previewUnavailable: "This bracelet firmware does not offer vibration testing in its current mode."
        case .busy: "Wait for the current request to finish."
        case .invalidRequestID: "The request identifier is invalid. Reconnect and try again."
        }
    }
}

public enum BraceletMode: UInt8, Sendable { case normal = 1, setup = 2, recovering = 3
    public var label: String { switch self { case .normal: "Normal"; case .setup: "Setup"; case .recovering: "Recovering" } }
}

public struct DeviceInfo: Equatable, Sendable {
    public let sourceID: UInt32
    public let bootSession: UInt64
    public let capabilities: UInt16
    public let patternVersion: UInt8
    public let mode: BraceletMode
    public var sourceLabel: String { String(format: "%08x", sourceID) }
    public var canPreview: Bool { capabilities & 2 != 0 && mode == .setup }
    public var concurrentAlerts: Bool { capabilities & 1 != 0 }
    public static func decode(_ data: Data) throws -> Self {
        let b = [UInt8](data)
        guard b.count == 20, b[18] == 0, b[19] == 0 else { throw ProtocolError.invalidPacket }
        guard b[0] == 1 else { throw ProtocolError.unsupportedVersion }
        guard b[1] == 3 else { throw ProtocolError.unsupportedDevice }
        guard b[16] == 1 else { throw ProtocolError.unsupportedPattern }
        guard let mode = BraceletMode(rawValue: b[17]) else { throw ProtocolError.invalidPacket }
        let source = UInt32(read(b, 2, 4)), boot = read(b, 6, 8), capabilities = UInt16(read(b, 14, 2))
        guard source != 0, boot != 0, capabilities & ~3 == 0 else { throw ProtocolError.invalidPacket }
        return Self(sourceID: source, bootSession: boot, capabilities: capabilities, patternVersion: b[16], mode: mode)
    }
}

public enum ResultStatus: UInt8, Equatable, Sendable {
    case ok = 0, invalid = 1, conflict = 2, busy = 3, clockInvalid = 4, storageError = 5, unsupported = 6
    public var message: String {
        switch self {
        case .ok: "Vibration request accepted."
        case .invalid: "The bracelet rejected this request."
        case .conflict: "The bracelet state changed. Reconnect to refresh it."
        case .busy: "The bracelet is handling an alert. Try again when it finishes."
        case .clockInvalid: "The bracelet clock is not synchronized."
        case .storageError: "The bracelet reported a storage error."
        case .unsupported: "The bracelet firmware does not support this request."
        }
    }
}

public struct CommandResult: Equatable, Sendable {
    public let operation: UInt8
    public let requestID: UInt32
    public let status: ResultStatus
    public static func decode(_ data: Data) throws -> Self {
        let b = [UInt8](data)
        guard b.count == 20, b[0] == 1, (1...6).contains(b[1]), b[7] <= 1,
              let status = ResultStatus(rawValue: b[6]) else { throw ProtocolError.invalidPacket }
        let id = UInt32(read(b, 2, 4))
        guard id != 0 else { throw ProtocolError.invalidPacket }
        return Self(operation: b[1], requestID: id, status: status)
    }
}

private func read(_ bytes: [UInt8], _ start: Int, _ count: Int) -> UInt64 {
    (0..<count).reduce(0) { $0 | UInt64(bytes[start + $1]) << (8 * $1) }
}
