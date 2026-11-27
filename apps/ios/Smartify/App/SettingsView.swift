import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @Environment(\.dismiss) private var dismiss
    @State private var welcome = false
    @State private var explorer = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { BraceletAlertsView() } label: {
                        FeatureLabel("Bracelet alerts", systemImage: "applewatch.radiowaves.left.and.right")
                    }.accessibilityIdentifier("bracelet-alert-settings")
                    NavigationLink { NotificationsView() } label: {
                        FeatureLabel("Notifications", systemImage: "bell.badge.fill")
                    }.accessibilityIdentifier("notification-settings")
                }.listRowBackground(SmartifyStyle.surface)
                Section {
                    NavigationLink { VoiceControlHelpView() } label: {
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
                Text("Tap Scan for bracelet")
                Text("Tap Fire alarm")
                Text("Scroll down")
                Text("Show names")
            }.listRowBackground(SmartifyStyle.surface)
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .navigationTitle("Voice control").navigationBarTitleDisplayMode(.inline)
    }
}
