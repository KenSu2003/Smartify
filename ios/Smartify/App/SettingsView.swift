import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Smartify").font(.title2.weight(.semibold))
                    Text("A quieter way to stay aware.").foregroundStyle(SmartifyStyle.silver)
                }.listRowBackground(SmartifyStyle.surface)
                #if DEBUG
                Section {
                    Toggle("Simulated bracelet", isOn: Binding(get: { bracelet.simulated }, set: { bracelet.setSimulation($0) }))
                        .accessibilityIdentifier("simulation-toggle")
                } header: { Text("Development") } footer: {
                    Text("Try the connection flow without hardware. Switching modes disconnects the current session. Simulation never activates a real bracelet.")
                }.listRowBackground(SmartifyStyle.surface)
                #endif
                Section("Developed by") {
                    Text("Raul Ng Tang")
                    Text("Ken Su")
                    Text("Tianji Li")
                }.listRowBackground(SmartifyStyle.surface)
                Section {
                    Text("Text size and Reduce Motion follow your iPhone accessibility settings.")
                        .font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                }.listRowBackground(SmartifyStyle.surface)
            }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
                .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
