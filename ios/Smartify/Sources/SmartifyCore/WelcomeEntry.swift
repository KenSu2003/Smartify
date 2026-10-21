/// Entry presentation state, independent of navigation and Bluetooth work.
public struct WelcomeEntryState: Sendable {
    public enum Phase: Sendable { case active, inactive, background }

    public private(set) var isVisible = false
    private var phase: Phase = .inactive
    private var needsEntry = true
    private var voiceOverEnabled = false
    private var generation: UInt64 = 0

    public init() {}

    public var dismissalToken: UInt64? {
        isVisible && phase == .active && !voiceOverEnabled ? generation : nil
    }

    public mutating func transition(to next: Phase) {
        guard next != phase else { return }
        generation &+= 1
        phase = next
        if next == .background {
            needsEntry = true
            isVisible = false
        } else if next == .active && needsEntry {
            needsEntry = false
            isVisible = true
        }
    }

    public mutating func setVoiceOverEnabled(_ enabled: Bool) {
        guard voiceOverEnabled != enabled else { return }
        voiceOverEnabled = enabled
        generation &+= 1
    }

    public mutating func dismiss() {
        generation &+= 1
        isVisible = false
    }

    public mutating func timerFinished(token: UInt64) {
        guard dismissalToken == token else { return }
        dismiss()
    }
}
