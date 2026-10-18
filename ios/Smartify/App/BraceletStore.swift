import Foundation
import Combine
import SmartifyCore

@MainActor final class BraceletStore: ObservableObject {
    @Published private(set) var phase: ConnectionPhase = .idle
    @Published private(set) var message = "Connect when you want to check or test your bracelet."
    @Published private(set) var candidates: [BraceletCandidate] = []
    @Published private(set) var device: DeviceInfo?
    @Published private(set) var deviceName = "Your bracelet"
    @Published private(set) var outcome: PreviewOutcome = .idle
    @Published private(set) var simulated = false
    private var transport: any BraceletTransport
    private var transaction = PreviewTransaction()
    private var expiry: Task<Void, Never>?
    private var requestID: UInt32 = 0
    var isReady: Bool { phase == .ready && device != nil }
    var pending: Bool { outcome == .waiting }
    var canPreview: Bool { isReady && device?.canPreview == true && !pending }
    var working: Bool { phase == .scanning || phase == .connecting }
    var statusTitle: String {
        switch phase {
        case .ready: "Connected"
        case .scanning: "Looking for bracelet"
        case .connecting: "Connecting"
        case .unavailable: "Bluetooth unavailable"
        case .idle: "Not connected"
        }
    }
    var previewMessage: String {
        if simulated, outcome == .accepted { return "Simulated request accepted. No hardware was activated." }
        return outcome.message
    }
    init() {
        transport = CoreBluetoothTransport()
        bind()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--simulate-bracelet") { setSimulation(true) }
        #endif
    }
    private func bind() { transport.onEvent = { [weak self] event in self?.receive(event) } }
    func scan() {
        guard !isReady, !working else { return }
        candidates = []; phase = .scanning; message = "Starting Bluetooth…"; transport.scan()
    }
    func connect(_ candidate: BraceletCandidate) {
        guard !isReady, phase != .connecting else { return }
        transaction = PreviewTransaction(); outcome = .idle; transport.connect(candidate.id)
    }
    func refresh() { guard isReady, !pending else { return }; transport.refresh() }
    func disconnect() { transport.disconnect() }
    func background() { if phase != .idle || !candidates.isEmpty { disconnect() } }
    func preview() {
        guard canPreview, let device else { return }
        guard requestID < UInt32.max else { disconnect(); return }
        requestID += 1
        do {
            let data = try transaction.begin(requestID: requestID, device: device, now: ProcessInfo.processInfo.systemUptime)
            outcome = transaction.outcome
            expiry?.cancel()
            expiry = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.transaction.expire(now: ProcessInfo.processInfo.systemUptime)
                self.outcome = self.transaction.outcome
            }
            transport.write(data)
        } catch { message = error.localizedDescription }
    }
    private func receive(_ event: TransportEvent) {
        switch event {
        case .status(let phase, let message):
            self.phase = phase; self.message = message
            if phase != .ready {
                device = nil; deviceName = "Your bracelet"
                if transaction.isPending { transaction.disconnect(); outcome = transaction.outcome }
                expiry?.cancel()
            }
            if phase == .unavailable || (phase == .idle && message != "Choose your bracelet below.") { candidates = [] }
        case .found(let candidate):
            if let index = candidates.firstIndex(where: { $0.id == candidate.id }) { candidates[index] = candidate }
            else { candidates.append(candidate) }
        case .ready(let info, let name):
            phase = .ready; device = info; deviceName = name; candidates = []
            message = "Device information read successfully."
        case .result(let data):
            guard isReady else { return }
            do {
                let matched = transaction.receive(try CommandResult.decode(data), now: ProcessInfo.processInfo.systemUptime)
                outcome = transaction.outcome
                if matched || !transaction.isPending { expiry?.cancel() }
            } catch { transport.disconnect(); message = error.localizedDescription }
        case .writeAcknowledged: transaction.writeAcknowledged()
        }
    }
    #if DEBUG
    func setSimulation(_ enabled: Bool) {
        transport.disconnect(); transport.onEvent = nil; expiry?.cancel()
        transaction = PreviewTransaction(); outcome = .idle; requestID = 0
        simulated = enabled; phase = .idle; device = nil; candidates = []
        let args = ProcessInfo.processInfo.arguments
        let scenario = args.firstIndex(of: "--scenario").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? "normal"
        transport = enabled ? MockBraceletTransport(scenario: scenario) : CoreBluetoothTransport()
        message = "Connect when you want to check or test your bracelet."; bind()
    }
    #endif
}
