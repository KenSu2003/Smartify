import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @Environment(\.dismiss) private var dismiss
    @State private var welcome = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { BraceletAlertsView() } label: {
                        Label("Bracelet alerts",systemImage:"applewatch.radiowaves.left.and.right")
                    }.accessibilityIdentifier("bracelet-alert-settings")
                    NavigationLink { NotificationsView() } label: {
                        Label("Notifications", systemImage: "bell.badge")
                    }.accessibilityIdentifier("notification-settings")
                }.listRowBackground(SmartifyStyle.surface)
                #if DEBUG
                Section {
                    Toggle("Demo mode", isOn: Binding(get: { bracelet.simulated }, set: { bracelet.setSimulation($0) }))
                        .accessibilityIdentifier("simulation-toggle")
                } header: { Text("Try Smartify") } footer: {
                    Text("Switching modes disconnects your bracelet.")
                }.listRowBackground(SmartifyStyle.surface)
                #endif
                Section("Developed by") {
                    Text("Smartify team")
                }.listRowBackground(SmartifyStyle.surface)
                Section {
                    Button("Show welcome",systemImage:"sparkles") { welcome = true }.frame(minHeight:44).accessibilityIdentifier("replay-welcome")
                }.listRowBackground(SmartifyStyle.surface)
            }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
                .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .fullScreenCover(isPresented: $welcome) { WelcomeView { welcome = false } }
        }
    }
}
