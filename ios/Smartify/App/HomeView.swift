import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var settings = false
    @State private var explorer = false
    let showDevices: () -> Void
    var body: some View {
        ZStack {
            Atmosphere()
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your bracelet").font(.title2.weight(.medium))
                        Button { explorer = true } label: {
                            VStack(spacing: 0) {
                                Image("BraceletHero").resizable().scaledToFit()
                                    .frame(maxWidth: .infinity).frame(height: typeSize.isAccessibilitySize ? 170 : 240)
                                    .accessibilityHidden(true)
                                Label("Explore in 3D", systemImage: "arrow.up.right")
                                    .font(.subheadline).foregroundStyle(SmartifyStyle.silver).frame(minHeight: 44)
                            }
                        }.buttonStyle(.plain).accessibilityLabel("Explore bracelet in 3D")
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        if typeSize.isAccessibilitySize {
                            Text(bracelet.statusTitle).font(.headline)
                        } else {
                            Label(bracelet.statusTitle, systemImage: bracelet.isReady ? "checkmark.circle" : "link")
                                .font(.title3.weight(.medium))
                        }
                        Text(bracelet.isReady ? (bracelet.device?.concurrentAlerts == false ? "Household alerts are unavailable during phone setup. Disconnect when finished." : "Your bracelet is ready for a connection check and vibration test.") : "A quiet connection, whenever you need it.")
                            .font(.body).foregroundStyle(SmartifyStyle.silver).fixedSize(horizontal: false, vertical: true)
                        Button(bracelet.isReady ? "View bracelet" : "Connect bracelet", action: showDevices)
                            .buttonStyle(PrimaryAction()).accessibilityIdentifier("home-connect")
                    }.padding(22).background(SmartifyStyle.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 24))
                    Text("Household alerts will appear here once device status is available.")
                        .font(.footnote).foregroundStyle(SmartifyStyle.silver)
                        .padding(.horizontal, 4).fixedSize(horizontal: false, vertical: true)
                }.padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 30)
            }
        }.foregroundStyle(SmartifyStyle.text).navigationTitle("Smartify")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "slider.horizontal.3") { settings = true }
                        .accessibilityIdentifier("settings")
                }
            }
            .sheet(isPresented: $settings) { SettingsView() }
            .sheet(isPresented: $explorer) { ExplorerView() }
    }
}
