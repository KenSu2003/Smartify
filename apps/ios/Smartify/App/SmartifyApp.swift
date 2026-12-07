import SwiftUI
import SmartifyCore
import UIKit

@main struct SmartifyApp: App {
    @StateObject private var bracelet = BraceletStore()
    @StateObject private var alarms = AlarmStore()
    @StateObject private var notifications = NotificationStore()
    @StateObject private var temperature = TemperatureStore()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            SmartifyRoot().environmentObject(bracelet)
                .environmentObject(alarms).environmentObject(notifications).environmentObject(temperature)
                .preferredColorScheme(.dark).tint(SmartifyStyle.moon)
                .environment(\.locale, Locale(identifier: "en_US"))
                .onAppear {
                    let braceletStore = bracelet
                    let alarmStore = alarms
                    let notificationStore = notifications
                    let temperatureStore=temperature
                    alarmStore.onBraceletAlarms = { [weak braceletStore] ringing, started in
                        braceletStore?.updatePhoneAlarms(ringing: ringing, started: started)
                    }
                    braceletStore.isPhoneAlarmRinging = { [weak alarmStore] id in
                        alarmStore?.isRingingForBracelet(id) == true
                    }
                    bracelet.onSyncedEvents = { [weak notificationStore] previous, current, source, simulated in
                        notificationStore?.receive(previous: previous, current: current, source: source, simulated: simulated)
                    }
                    alarms.setActive(scenePhase != .background)
                    if scenePhase == .active { bracelet.foreground() }
                    temperatureStore.onSignal={ [weak notificationStore,weak temperatureStore] signal in
                        notificationStore?.receiveTemperature(signal,simulated:temperatureStore?.isTestData ?? false)
                    }
                    temperature.resumeMonitoring()
                }
                .onChange(of: scenePhase) { _, value in
                    alarms.setActive(value != .background)
                    if value == .background { bracelet.background() }
                    if value == .active {
                        bracelet.foreground()
                        temperature.resumeMonitoring()
                        Task { await notifications.refresh() }
                    }
                    if value == .background { temperature.leave() }
                }
        }
    }
}

struct SmartifyRoot: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @EnvironmentObject private var alarms: AlarmStore
    @EnvironmentObject private var notifications: NotificationStore
    @EnvironmentObject private var temperature: TemperatureStore
    @State private var tab = 0
    @State private var braceletPath: [BraceletDestination] = []
    @Environment(\.scenePhase) private var scenePhase
    @State private var handledHistoryRequest = 0
    @State private var handledTemperatureRequest = 0
    @State private var settings = false
    @State private var settingsPath: [SettingsDestination] = []
    var body: some View {
        VStack(spacing: 0) {
        if !settings { TemperatureAlertBanner() }
        TabView(selection: $tab) {
            NavigationStack {
                HomeView(showSettings: {
                    settingsPath = []
                    settings = true
                }, showDevices: {
                    braceletPath.removeAll()
                    tab = 2
                }, showHistory: { tab = 1 })
            }
                .tabItem { Label("Home", systemImage: "house") }.tag(0)
            NavigationStack { EventHistoryView() }
                .tabItem { Label("History", systemImage: "clock") }.tag(1)
            NavigationStack { AlarmsView() }
                .tabItem { Label("Alarms", systemImage: "alarm") }.tag(3)
            NavigationStack(path: $braceletPath) { DevicesView() }
                .tabItem { Label("Bracelet", systemImage: "applewatch") }.tag(2)
        }
        }.background(SmartifyStyle.background)
            .animation(.smooth(duration: 0.25), value: tab)
            .sheet(isPresented: $settings) {
                SettingsView(path: $settingsPath, hasUrgentAlert: hasUrgentAlert)
            }
            .onChange(of: notifications.historyRequest, initial: true) { _, request in
                guard request > handledHistoryRequest else { return }
                handledHistoryRequest = request
                settings = false
                tab = 1
            }
            .onChange(of: notifications.temperatureRequest, initial: true) { _, request in
                guard request > handledTemperatureRequest else { return }
                handledTemperatureRequest = request
                tab = 0
                settingsPath = [.temperature]
                settings = true
            }
            .background(WelcomeEntryOverlay(phase: scenePhase,
                notificationRequest: notifications.historyRequest + notifications.temperatureRequest,
                urgentAlert: hasUrgentAlert))
    }
    private var hasUrgentAlert: Bool {
        let sensorAlert = temperature.alertState(now: ProcessInfo.processInfo.systemUptime)
        return !alarms.ringing.isEmpty || bracelet.wakeAlarmStatus?.ringing == true
            || sensorAlert == .heat || sensorAlert == .alarm
    }
}

private struct WelcomeEntryOverlay: UIViewRepresentable {
    let phase: ScenePhase
    let notificationRequest: Int
    let urgentAlert: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SceneProbe {
        let view = SceneProbe()
        view.isUserInteractionEnabled = false
        view.attached = { [weak coordinator = context.coordinator] scene in
            coordinator?.attach(to: scene)
        }
        return view
    }

    func updateUIView(_ uiView: SceneProbe, context: Context) {
        context.coordinator.transition(to: phase, notificationRequest: notificationRequest, urgentAlert: urgentAlert)
    }

    static func dismantleUIView(_ uiView: SceneProbe, coordinator: Coordinator) {
        uiView.attached = nil
        coordinator.stop()
    }

    final class SceneProbe: UIView {
        var attached: ((UIWindowScene) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let scene = window?.windowScene { attached?(scene) }
        }
    }

    @MainActor final class Coordinator: NSObject {
        private var entry = WelcomeEntryState()
        private weak var scene: UIWindowScene?
        private var overlay: UIWindow?
        private var timer: Task<Void, Never>?
        private var scheduledToken: UInt64?

        override init() {
            super.init()
            entry.setVoiceOverEnabled(UIAccessibility.isVoiceOverRunning)
            NotificationCenter.default.addObserver(self, selector: #selector(voiceOverChanged),
                name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
        }

        func attach(to scene: UIWindowScene) {
            self.scene = scene
            render()
        }

        func transition(to phase: ScenePhase, notificationRequest: Int, urgentAlert: Bool) {
            let entryPhase: WelcomeEntryState.Phase
            switch phase {
            case .active: entryPhase = .active
            case .background: entryPhase = .background
            default: entryPhase = .inactive
            }
            entry.transition(to: entryPhase, notificationRequest: notificationRequest, urgentAlert: urgentAlert)
            render(hideImmediately: true)
        }

        @objc private func voiceOverChanged() {
            entry.setVoiceOverEnabled(UIAccessibility.isVoiceOverRunning)
            render()
        }

        private func dismiss() {
            entry.dismiss()
            render()
        }

        private func render(hideImmediately: Bool = false) {
            guard let scene else { return }
            if entry.isVisible && overlay == nil {
                let window = UIWindow(windowScene: scene)
                window.frame = scene.coordinateSpace.bounds
                window.windowLevel = .normal + 1
                let content = WelcomeView(automatic: true) { [weak self] in self?.dismiss() }
                    .preferredColorScheme(.dark).tint(SmartifyStyle.moon)
                    .environment(\.locale, Locale(identifier: "en_US"))
                let host = UIHostingController(rootView: content)
                host.view.accessibilityViewIsModal = true
                window.rootViewController = host
                window.accessibilityViewIsModal = true
                overlay = window
                window.isHidden = false
                UIAccessibility.post(notification: .screenChanged, argument: nil)
            } else if !entry.isVisible && overlay != nil {
                let outgoing = overlay
                overlay = nil
                if hideImmediately {
                    outgoing?.isHidden = true
                } else {
                    UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.25, animations: {
                        outgoing?.alpha = 0
                    }, completion: { _ in
                        outgoing?.isHidden = true
                        UIAccessibility.post(notification: .screenChanged, argument: nil)
                    })
                }
            }
            let token = entry.dismissalToken
            guard token != scheduledToken else { return }
            timer?.cancel()
            scheduledToken = token
            guard let token else { timer = nil; return }
            timer = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(2500)) }
                catch { return }
                guard let self else { return }
                self.entry.timerFinished(token: token)
                self.render()
            }
        }

        func stop() {
            timer?.cancel()
            timer = nil
            overlay?.isHidden = true
            overlay = nil
            NotificationCenter.default.removeObserver(self)
        }
    }
}
