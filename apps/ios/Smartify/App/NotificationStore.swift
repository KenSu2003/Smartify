import SwiftUI
import UserNotifications
import SmartifyCore

@MainActor final class NotificationStore: NSObject, ObservableObject, @preconcurrency UNUserNotificationCenterDelegate {
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: "eventNotifications")
    @Published private(set) var busy = false
    @Published var message: String?
    @Published private(set) var historyRequest = 0
    @Published private(set) var temperatureRequest = 0
    @Published private(set) var temperatureEnabled = UserDefaults.standard.bool(forKey:"temperatureNotifications")
    private var temperatureGeneration=0
    private var temperatureEpisodes:[UInt32:UUID]=[:]
    private var temperatureTestData=false
    private var lastPersistedTemperatureGate:Data?
    private var temperatureGate=(UserDefaults.standard.data(forKey:"temperatureNotificationGate")
        .flatMap { try? JSONDecoder().decode(TemperatureNotificationGate.self,from:$0) }) ?? TemperatureNotificationGate()
    private let center = UNUserNotificationCenter.current()
    private var deliveryGeneration = 0
    var allowed: Bool { authorization == .authorized || authorization == .provisional || authorization == .ephemeral }
    override init() {
        super.init(); center.delegate = self
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--temperature-fixture") {
            temperatureTestData=true;temperatureEnabled=false;temperatureGate=TemperatureNotificationGate()
        }
        #endif
        Task { await refresh() }
    }
    func refresh() async { authorization = await center.notificationSettings().authorizationStatus }
    func openTemperature() { temperatureRequest += 1 }
    func setTemperatureEnabled(_ value:Bool) async {
        guard !busy else { return }
        busy=true;message=nil
        defer { busy=false }
        if value {
            do {
                let granted=try await center.requestAuthorization(options:[.alert,.sound,.badge])
                await refresh()
                guard granted else { message="Allow notifications in iPhone Settings.";return }
            } catch { message="Couldn’t request notification access. Try again.";return }
        }
        temperatureEnabled=value;temperatureGeneration+=1
        if !temperatureTestData { UserDefaults.standard.set(value,forKey:"temperatureNotifications") }
        if !value {
            let pending=await center.pendingNotificationRequests()
            center.removePendingNotificationRequests(withIdentifiers:pending.filter { $0.identifier.hasPrefix("temperature:") }.map(\.identifier))
            let delivered=await center.deliveredNotifications()
            center.removeDeliveredNotifications(withIdentifiers:delivered.filter { $0.request.identifier.hasPrefix("temperature:") }.map { $0.request.identifier })
        }
    }
    func receiveTemperature(_ signal:TemperatureSignal,simulated:Bool=false) {
        if signal.code<2 {
            temperatureEpisodes[signal.source]=nil
            _=temperatureGate.receive(signal);persistTemperatureGate(simulated:simulated)
            return
        }
        guard temperatureEnabled,allowed,temperatureGate.receive(signal) else { return }
        let episode=UUID();temperatureEpisodes[signal.source]=episode
        let id="temperature:\(simulated ? "test":"real"):\(signal.source):\(episode)"
        let generation=temperatureGeneration
        let content=UNMutableNotificationContent()
        content.title=(simulated ? "Test · ":"")+"Heat alert"
        content.sound = .default;content.threadIdentifier="smartify-temperature"
        content.userInfo=["destination":"temperature"]
        Task {
            guard temperatureEnabled,generation==temperatureGeneration,temperatureEpisodes[signal.source]==episode else {
                if temperatureEpisodes[signal.source]==episode { temperatureGate.failed(source:signal.source,now:ProcessInfo.processInfo.systemUptime) }
                return
            }
            do {
                try await center.add(UNNotificationRequest(identifier:id,content:content,trigger:nil))
                if !temperatureEnabled || generation != temperatureGeneration || temperatureEpisodes[signal.source] != episode {
                    center.removePendingNotificationRequests(withIdentifiers:[id]);center.removeDeliveredNotifications(withIdentifiers:[id])
                    if temperatureEpisodes[signal.source]==episode { temperatureGate.failed(source:signal.source,now:ProcessInfo.processInfo.systemUptime) }
                } else {
                    temperatureGate.delivered(source:signal.source);persistTemperatureGate(simulated:simulated)
                }
            } catch {
                if temperatureEpisodes[signal.source]==episode { temperatureGate.failed(source:signal.source,now:ProcessInfo.processInfo.systemUptime) }
                message="Couldn’t send the heat alert."
            }
        }
    }
    private func persistTemperatureGate(simulated:Bool) {
        guard !simulated,let data=try? JSONEncoder().encode(temperatureGate),data != lastPersistedTemperatureGate else { return }
        UserDefaults.standard.set(data,forKey:"temperatureNotificationGate");lastPersistedTemperatureGate=data
    }
    func setEnabled(_ value: Bool) async {
        guard !busy else { return }
        busy = true; message = nil
        defer { busy = false }
        if value {
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                await refresh()
                guard granted else { message = "Allow notifications in iPhone Settings."; return }
            } catch { message = "Couldn’t request notification access. Try again."; return }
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
        content.body = "Test notification"
        content.sound = .default
        content.userInfo = ["destination": "history"]
        do {
            try await center.add(UNNotificationRequest(identifier: "smartify-notification-test", content: content,
                                                       trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
            message = "Test notification in 5 seconds."
        } catch { message = "Couldn’t schedule notification. Try again." }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let destination=response.notification.request.content.userInfo["destination"] as? String
        Task { @MainActor in
            if destination=="history" { historyRequest += 1 }
            if destination=="temperature" { openTemperature() }
            completionHandler()
        }
    }
}
