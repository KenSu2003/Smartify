import SwiftUI

@main struct SmartifyApp: App {
    @StateObject private var bracelet = BraceletStore()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            SmartifyRoot().environmentObject(bracelet)
                .preferredColorScheme(.dark).tint(SmartifyStyle.moon)
                .environment(\.locale, Locale(identifier: "en_US"))
                .onChange(of: scenePhase) { _, value in if value == .background { bracelet.background() } }
        }
    }
}

struct SmartifyRoot: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @State private var tab = 0
    var body: some View {
        VStack(spacing: 0) {
        if bracelet.simulated { SimulationLabel().fixedSize(horizontal: false, vertical: true) }
        TabView(selection: $tab) {
            NavigationStack { HomeView(showDevices: { tab = 2 }) }
                .tabItem { Label("Home", systemImage: "house") }.tag(0)
            NavigationStack {
                ContentUnavailableView {
                    Label("Alarms", systemImage: "alarm")
                } description: {
                    Text("Alarm scheduling isn’t available yet.")
                }
                .background(SmartifyStyle.background).navigationTitle("Alarm")
            }.tabItem { Label("Alarm", systemImage: "alarm") }.tag(1)
            NavigationStack { DevicesView() }
                .tabItem { Label("Devices", systemImage: "applewatch") }.tag(2)
        }
        }.background(SmartifyStyle.background)
    }
}
