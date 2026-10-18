import Foundation
import SmartifyCore

enum ConnectionPhase: Equatable { case idle, scanning, connecting, ready, unavailable }
struct BraceletCandidate: Identifiable, Equatable {
    let id: UUID
    let name: String
    let signal: Int
}
enum TransportEvent {
    case status(ConnectionPhase, String)
    case found(BraceletCandidate)
    case ready(DeviceInfo, String)
    case result(Data)
    case writeAcknowledged
}

@MainActor protocol BraceletTransport: AnyObject {
    var onEvent: ((TransportEvent) -> Void)? { get set }
    func scan()
    func connect(_ id: UUID)
    func refresh()
    func write(_ data: Data)
    func disconnect()
}
