#if DEBUG
import Foundation
import SmartifyCore

/// An explicit development tool. This type does not exist in Release builds.
@MainActor final class MockBraceletTransport: BraceletTransport {
    var onEvent: ((TransportEvent) -> Void)?
    private let id = UUID()
    private var work: Task<Void, Never>?
    private var connected = false
    private let scenario: String
    init(scenario: String = "normal") { self.scenario = scenario }
    func scan() {
        connected = false
        if scenario == "radio-off" { onEvent?(.status(.unavailable, "Bluetooth is off. Turn it on in Settings, then scan again.")); return }
        onEvent?(.status(.scanning, "Looking for your bracelet…"))
        later {
            self.onEvent?(.found(.init(id: self.id, name: "Smartify Bracelet", signal: -42)))
            self.onEvent?(.status(.idle, "Choose your bracelet below."))
        }
    }
    func connect(_ id: UUID) {
        guard id == self.id else { return }
        onEvent?(.status(.connecting, "Connecting to your bracelet…"))
        later { self.connected = true; self.publishInfo() }
    }
    private func publishInfo() {
        let bytes: [UInt8] = [1,3,0x78,0x56,0x34,0x12,1,2,3,4,5,6,7,8,2,0,1,2,0,0]
        do { onEvent?(.ready(try DeviceInfo.decode(Data(bytes)), "Smartify Bracelet")) }
        catch { onEvent?(.status(.idle, error.localizedDescription)) }
    }
    func refresh() { if connected { publishInfo() } }
    func write(_ data: Data) {
        guard connected else { return }
        onEvent?(.writeAcknowledged)
        if scenario == "timeout" { return }
        later {
            var result = [UInt8](repeating: 0, count: 20)
            result[0] = 1; result[1] = 4
            result.replaceSubrange(2...5, with: data[2...5])
            if self.scenario == "busy" { result[6] = 3 }
            self.onEvent?(.result(Data(result)))
        }
    }
    func disconnect() {
        work?.cancel(); connected = false
        onEvent?(.status(.idle, "Connect when you want to check or test your bracelet."))
    }
    private func later(_ action: @escaping @MainActor () -> Void) {
        work?.cancel()
        work = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
            guard !Task.isCancelled else { return }; action()
        }
    }
}
#endif
