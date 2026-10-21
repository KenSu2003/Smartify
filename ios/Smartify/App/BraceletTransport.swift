import Foundation
import SmartifyCore

enum ConnectionPhase: Equatable { case idle, scanning, connecting, ready, unavailable, firmwareUpdate }
struct BraceletCandidate: Identifiable, Equatable {
    let id: UUID
    let name: String
    let signal: Int
}
enum TransportEvent {
    case status(ConnectionPhase, String)
    case found(BraceletCandidate)
    case ready(DeviceInfo, String, Bool)
    case prototypeReady(String, Data)
    case phoneNotifications(PhoneNotificationStatus)
    case phoneNotificationRequest(Bool, String?)
    case syncing
    case synchronized(SyncSnapshot, [BraceletEvent], Date)
    case result(Data)
    case writeAcknowledged
}

@MainActor protocol BraceletTransport: AnyObject {
    var onEvent: ((TransportEvent) -> Void)? { get set }
    var keepsBackgroundConnection: Bool { get }
    func setPhoneNotifications(_ enabled: Bool)
    func scan()
    func connect(_ id: UUID)
    func sync()
    func refresh()
    func write(_ data: Data)
    func disconnect()
}
