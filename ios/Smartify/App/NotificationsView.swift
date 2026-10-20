import SwiftUI

struct NotificationsView: View {
    @EnvironmentObject private var notifications: NotificationStore
    var body: some View {
        List {
            Section {
                Toggle("Event alerts", isOn: Binding(get: { notifications.enabled }, set: { enabled in
                    Task { await notifications.setEnabled(enabled) }
                })).disabled(notifications.busy).accessibilityIdentifier("event-notifications")
                if notifications.authorization == .denied {
                    Button("Allow in iPhone Settings") { openAppSettings() }
                }
                Button("Send test notification") { Task { await notifications.test() } }
                    .disabled(notifications.busy).accessibilityIdentifier("test-notification")
            } header: { Text("On your iPhone") } footer: {
                Text("Get notifications for new doorbell, sound and smoke events when they sync. Open Smartify to sync your bracelet.")
            }.listRowBackground(SmartifyStyle.surface)
            Section {
                NavigationLink { PhoneNotificationsView() } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Calls & app notifications")
                        Text("Bracelet setup required").font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                    }.padding(.vertical, 4)
                }.accessibilityIdentifier("phone-notifications")
            } header: { Text("On your bracelet") }.listRowBackground(SmartifyStyle.surface)
            if let message = notifications.message {
                Section { Text(message).font(.subheadline).foregroundStyle(SmartifyStyle.silver) }
                    .listRowBackground(Color.clear)
            }
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .navigationTitle("Notifications").navigationBarTitleDisplayMode(.inline)
            .task { await notifications.refresh() }
    }
}

private struct PhoneNotificationsView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    var body: some View {
        List {
            Section {
                Label("Bracelet setup required", systemImage: "iphone.and.arrow.forward")
                    .font(.headline)
                Text("Calls, messages and other app notifications need paired bracelet firmware with Apple notification support.")
                    .foregroundStyle(SmartifyStyle.silver)
            }.listRowBackground(SmartifyStyle.surface)
            Section {
                Button(bracelet.simulated ? "Preview demo vibration" : "Preview bracelet vibration") { bracelet.preview() }
                    .disabled(!bracelet.canPreview).accessibilityIdentifier("notification-vibration")
                if bracelet.outcome != .idle { Text(bracelet.previewMessage).foregroundStyle(SmartifyStyle.silver) }
            } header: { Text("Try the vibration") } footer: {
                Text(bracelet.isReady
                     ? "Sends one vibration request. Phone notification forwarding is not connected yet."
                     : "Connect your bracelet from the Bracelet tab to try a vibration.")
            }.listRowBackground(SmartifyStyle.surface)
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .navigationTitle("Phone notifications").navigationBarTitleDisplayMode(.inline)
    }
}
