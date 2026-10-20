import SwiftUI
import UserNotifications
import SmartifyCore

@MainActor final class NotificationStore: NSObject, ObservableObject, @preconcurrency UNUserNotificationCenterDelegate {
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: "eventNotifications")
    @Published private(set) var busy = false
    @Published var message: String?
    @Published private(set) var historyRequest = 0
    private let center = UNUserNotificationCenter.current()
    private var deliveryGeneration = 0
    var allowed: Bool { authorization == .authorized || authorization == .provisional || authorization == .ephemeral }
    override init() {
        super.init(); center.delegate = self
        Task { await refresh() }
    }
    func refresh() async { authorization = await center.notificationSettings().authorizationStatus }
    func setEnabled(_ value: Bool) async {
        guard !busy else { return }
        busy = true; message = nil
        defer { busy = false }
        if value {
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                await refresh()
                guard granted else { message = "Allow notifications in iPhone Settings."; return }
            } catch { message = "Notification access could not be requested. Try again."; return }
        }
        enabled = value; deliveryGeneration += 1
        UserDefaults.standard.set(value, forKey: "eventNotifications")
        if !value {
            let pending = await center.pendingNotificationRequests()
            center.removePendingNotificationRequests(withIdentifiers: pending.filter {
                $0.identifier.hasPrefix("event:") || $0.identifier == "smartify-notification-test"
            }.map(\.identifier))
        }
    }
    func receive(previous: [SavedEvent], current: [SavedEvent], source: UInt32, simulated: Bool) {
        guard enabled else { return }
        let generation = deliveryGeneration
        let fresh = EventNotificationPolicy.newEvents(previous: previous, current: current, now: Date())
        Task {
            await refresh()
            guard allowed, enabled else { return }
            for event in fresh {
                guard enabled, generation == deliveryGeneration else { return }
                let content = UNMutableNotificationContent()
                content.title = (simulated ? "Demo · " : "") + event.kind.label
                content.body = "Your bracelet received an alert."
                content.sound = .default; content.threadIdentifier = "smartify-events"
                content.userInfo = ["destination": "history"]
                let id = "event:\(simulated ? "demo" : "real"):\(source):\(event.id)"
                do {
                    try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
                    if !enabled || generation != deliveryGeneration {
                        center.removePendingNotificationRequests(withIdentifiers: [id])
                        center.removeDeliveredNotifications(withIdentifiers: [id])
                        return
                    }
                }
                catch { message = "An event notification could not be delivered." }
            }
        }
    }
    func test() async {
        await setEnabled(true)
        guard allowed, enabled else { return }
        let content = UNMutableNotificationContent()
        content.title = "Smartify · Test notification"
        content.body = "Your iPhone notifications are ready."
        content.sound = .default
        content.userInfo = ["destination": "history"]
        do {
            try await center.add(UNNotificationRequest(identifier: "smartify-notification-test", content: content,
                                                       trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
            message = "Test notification in 5 seconds."
        } catch { message = "The test notification could not be scheduled. Try again." }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let showHistory = response.notification.request.content.userInfo["destination"] as? String == "history"
        Task { @MainActor in
            if showHistory { historyRequest += 1 }
            completionHandler()
        }
    }
}
