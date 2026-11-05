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
                        Button(action:showDevices) {
                            HStack(spacing:12) {
                                Image(systemName: "applewatch").accessibilityHidden(true)
                                Text(bracelet.isReady ? "Bracelet" : bracelet.phase == .firmwareUpdate ? "Update instructions" : "Connect bracelet")
                                    .font(.body.weight(.medium))
                                Spacer(minLength:12)
                                Image(systemName:"chevron.right").font(.footnote.weight(.semibold))
                            }.frame(minHeight:44).contentShape(Rectangle())
                        }.buttonStyle(TextAction()).foregroundStyle(SmartifyStyle.moon).accessibilityIdentifier("home-connect")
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
