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
    @State private var braceletPath: [BraceletDestination] = []
    @AppStorage("welcomeSeen") private var welcomeSeen = false
    @State private var welcome = false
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
            NavigationStack(path: $braceletPath) { DevicesView() }
                .tabItem { Label("Bracelet", systemImage: "applewatch") }.tag(2)
        }
        }.background(SmartifyStyle.background)
            .onAppear { if !welcomeSeen { welcome = true } }
            .fullScreenCover(isPresented: $welcome) {
                WelcomeView {
                    welcomeSeen = true
                    welcome = false
                }
            }
    }
}
