import SwiftUI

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
                    let notificationStore = notifications
                    alarms.onVibration = { [weak braceletStore] in braceletStore?.requestAlarmVibration() ?? "Bracelet not connected." }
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
    @AppStorage("welcomeSeen") private var welcomeSeen = false
    @State private var welcome = false
    @State private var handledHistoryRequest = 0
    var body: some View {
        VStack(spacing: 0) {
        if bracelet.simulated { SimulationLabel().fixedSize(horizontal: false, vertical: true) }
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
            .onChange(of: notifications.historyRequest) { _, _ in routeNotification() }
            .onAppear {
                routeNotification()
                if !welcomeSeen { welcome = true }
            }
            .fullScreenCover(isPresented: $welcome) {
                WelcomeView {
                    welcomeSeen = true
                    welcome = false
                }
            }
    }
    private func routeNotification() {
        guard notifications.historyRequest > handledHistoryRequest else { return }
        handledHistoryRequest = notifications.historyRequest
        tab = 1
    }
}
