import SwiftUI
import SmartifyCore
import UIKit

@main struct SmartifyApp: App {
    @StateObject private var bracelet = BraceletStore()
    @StateObject private var alarms = AlarmStore()
    @StateObject private var notifications = NotificationStore()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            SmartifyRoot().environmentObject(bracelet)
                .environmentObject(alarms).environmentObject(notifications)
                .preferredColorScheme(.dark).tint(SmartifyStyle.moon)
                .environment(\.locale, Locale(identifier: "en_US"))
                .onAppear {
                    let braceletStore = bracelet
                    let alarmStore = alarms
                    let notificationStore = notifications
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
                }
                .onChange(of: scenePhase) { _, value in
                    alarms.setActive(value != .background)
                    if value == .background { bracelet.background() }
                    if value == .active { Task { await notifications.refresh() } }
                }
        }
    }
}

struct SmartifyRoot: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @EnvironmentObject private var notifications: NotificationStore
    @State private var tab = 0
    @State private var braceletPath: [BraceletDestination] = []
    @Environment(\.scenePhase) private var scenePhase
    @State private var handledHistoryRequest = 0
    var body: some View {
        VStack(spacing: 0) {
        TabView(selection: $tab) {
            NavigationStack {
                HomeView(showDevices: {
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
            .onChange(of: notifications.historyRequest) { _, _ in routeNotification() }
            .onAppear { routeNotification() }
            .background(WelcomeEntryOverlay(phase: scenePhase))
    }
    private func routeNotification() {
        guard notifications.historyRequest > handledHistoryRequest else { return }
        handledHistoryRequest = notifications.historyRequest
        tab = 1
    }
}

// A scene window keeps the current navigation and presented sheets mounted.
private struct WelcomeEntryOverlay: UIViewRepresentable {
    let phase: ScenePhase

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
        context.coordinator.transition(to: phase)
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

        func transition(to phase: ScenePhase) {
            switch phase {
            case .active: entry.transition(to: .active)
            case .background: entry.transition(to: .background)
            default: entry.transition(to: .inactive)
            }
            render()
        }

        @objc private func voiceOverChanged() {
            entry.setVoiceOverEnabled(UIAccessibility.isVoiceOverRunning)
            render()
        }

        private func dismiss() {
            entry.dismiss()
            render()
        }

        private func render() {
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
                // Keep the app's key window so permissions, keyboard and alarms retain focus.
                window.isHidden = false
                UIAccessibility.post(notification: .screenChanged, argument: nil)
            } else if !entry.isVisible && overlay != nil {
                let outgoing = overlay
                overlay = nil
                UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.25, animations: {
                    outgoing?.alpha = 0
                }, completion: { _ in
                    outgoing?.isHidden = true
                    UIAccessibility.post(notification: .screenChanged, argument: nil)
                })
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
