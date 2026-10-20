import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @EnvironmentObject private var notifications: NotificationStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var settings = false
    let showDevices: () -> Void
    let showHistory: () -> Void
    var body: some View {
        ZStack {
            Atmosphere()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 14) {
                        Group {
                            if typeSize.isAccessibilitySize {
                                Text(bracelet.connectionTitle)
                            } else {
                                Label(bracelet.connectionTitle, systemImage: bracelet.isReady ? "link" : "link.badge.plus")
                            }
                        }.font(.title3.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(bracelet.isReady
                             ? (bracelet.device?.concurrentAlerts == false
                                ? "Household alerts are unavailable during setup."
                                : "Your bracelet is connected.")
                             : "Connect to sync your latest events.")
                            .font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                            .fixedSize(horizontal: false, vertical: true)
                        if bracelet.isReady {
                            Button(action: showDevices) {
                                HStack {
                                    Text("Manage bracelet")
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.footnote)
                                }.frame(minHeight: 44)
                            }.accessibilityIdentifier("home-connect")
                        } else {
                            Button("Connect bracelet", action: showDevices)
                                .buttonStyle(PrimaryAction()).accessibilityIdentifier("home-connect")
                        }
                    }.padding(20).background(SmartifyStyle.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 20))
                    EventSummaryView(showHistory: showHistory)
                }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
            }
        }.foregroundStyle(SmartifyStyle.text).navigationTitle("Smartify")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "slider.horizontal.3") { settings = true }
                        .accessibilityIdentifier("settings")
                }
            }
            .sheet(isPresented: $settings) { SettingsView() }
            .onChange(of: notifications.historyRequest) { _, _ in settings = false }
    }
}
