public struct WelcomeEntryState: Sendable {
    public enum Phase: Sendable { case active, inactive, background }

    public private(set) var isVisible = false
    private var phase: Phase = .inactive
    private var needsEntry = true
    private var voiceOverEnabled = false
    private var generation: UInt64 = 0
    private var lastNotificationRequest = 0
    private var pendingNotificationEntry = false

    public init() {}

    public var dismissalToken: UInt64? {
        isVisible && phase == .active && !voiceOverEnabled ? generation : nil
    }

    public mutating func transition(to next: Phase, notificationRequest: Int = 0, urgentAlert: Bool = false) {
        if notificationRequest != lastNotificationRequest {
            lastNotificationRequest = notificationRequest
            pendingNotificationEntry = true
        }
        if next != phase {
            generation &+= 1
            phase = next
            if next == .background {
                needsEntry = true
                isVisible = false
            }
        }
        if pendingNotificationEntry || (urgentAlert && (phase == .active || isVisible)) {
            bypass()
            if phase == .active { pendingNotificationEntry = false }
        } else if phase == .active && needsEntry {
            needsEntry = false
            isVisible = true
        }
    }

    public mutating func setVoiceOverEnabled(_ enabled: Bool) {
        guard voiceOverEnabled != enabled else { return }
        voiceOverEnabled = enabled
        generation &+= 1
    }

    public mutating func bypass() {
        guard needsEntry || isVisible else { return }
        needsEntry = false
        dismiss()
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
