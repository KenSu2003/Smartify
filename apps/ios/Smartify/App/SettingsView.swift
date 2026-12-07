import SwiftUI

enum SettingsDestination: Hashable {
    case temperature, braceletAlerts, notifications, voiceControl
}

struct SettingsView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @EnvironmentObject private var notifications:NotificationStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var welcome = false
    @State private var explorer = false
    @Binding var path: [SettingsDestination]
    let hasUrgentAlert: Bool
    var body: some View {
        VStack(spacing:0) {
        TemperatureAlertBanner()
        NavigationStack(path: $path) {
            List {
                Section {
                    NavigationLink(value: SettingsDestination.temperature) {
                        FeatureLabel("Sensor temperature", systemImage: "thermometer.medium")
                    }.accessibilityIdentifier("temperature-settings")
                    NavigationLink(value: SettingsDestination.braceletAlerts) {
                        FeatureLabel("Bracelet alerts", systemImage: "applewatch.radiowaves.left.and.right")
                    }.accessibilityIdentifier("bracelet-alert-settings")
                    NavigationLink(value: SettingsDestination.notifications) {
                        FeatureLabel("Notifications", systemImage: "bell.badge.fill")
                    }.accessibilityIdentifier("notification-settings")
                }.listRowBackground(SmartifyStyle.surface)
                Section {
                    NavigationLink(value: SettingsDestination.voiceControl) {
                        FeatureLabel("Voice control", systemImage: "waveform.and.mic")
                    }.accessibilityIdentifier("voice-control-settings")
                }.listRowBackground(SmartifyStyle.surface)
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--developer-tools") {
                    Section("Developer tools") {
                        Toggle(isOn: Binding(get: { bracelet.simulated }, set: { bracelet.setSimulation($0) })) {
                            FeatureLabel("Demo mode", systemImage: "testtube.2")
                        }.accessibilityIdentifier("simulation-toggle")
                        Button { explorer = true } label: {
                            FeatureLabel("Bracelet model", systemImage: "cube.transparent")
                        }.accessibilityIdentifier("developer-explorer")
                    }.listRowBackground(SmartifyStyle.surface)
                }
                #endif
                Section("Developed by") {
                    Text("Smartify team")
                }.listRowBackground(SmartifyStyle.surface)
                Section {
                    Button { welcome = true } label: { FeatureLabel("Show welcome", systemImage: "sparkles") }.frame(minHeight:44).accessibilityIdentifier("replay-welcome")
                }.listRowBackground(SmartifyStyle.surface)
            }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
                .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() }.labelStyle(.iconOnly).accessibilityLabel("Done") } }
                .sheet(isPresented: $explorer) { ExplorerView() }
                .fullScreenCover(isPresented: $welcome) { WelcomeView { welcome = false } }
                .navigationDestination(for: SettingsDestination.self) { destination in
                    switch destination {
                    case .temperature: TemperatureView()
                    case .braceletAlerts: BraceletAlertsView()
                    case .notifications: NotificationsView()
                    case .voiceControl: VoiceControlHelpView()
                    }
                }
                .onChange(of: notifications.temperatureRequest) { _, _ in
                    welcome = false
                    explorer = false
                }
                .onChange(of: scenePhase == .active && hasUrgentAlert) { _, urgent in
                    if urgent { welcome = false }
                }
        }
        }
    }
}

private struct VoiceControlHelpView: View {
    var body: some View {
        List {
            Section("Setup") {
                Text("iPhone Settings → Accessibility → Voice Control")
                Link(destination: URL(string: "https://support.apple.com/guide/iphone/use-voice-control-iph2c21a3c88/ios")!) {
                    Label("Voice Control setup", systemImage: "arrow.up.right")
                }
            }.listRowBackground(SmartifyStyle.surface)
            Section("Try saying") {
                Text("Tap Sensor temperature")
                Text("Tap Find sensor")
                Text("Tap Alert temperature")
                Text("Tap Save temperature")
                Text("Tap Scan for bracelet")
                Text("Tap Fire alarm")
                Text("Scroll down")
                Text("Show names")
            }.listRowBackground(SmartifyStyle.surface)
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .navigationTitle("Voice control").navigationBarTitleDisplayMode(.inline)
    }
}
