import SwiftUI

struct NotificationsView: View {
    @EnvironmentObject private var notifications: NotificationStore
    @EnvironmentObject private var bracelet: BraceletStore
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
                        Text(bracelet.phoneNotifications?.state.label ?? "Connect your bracelet").font(.subheadline).foregroundStyle(SmartifyStyle.silver)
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
    private var status: String {
        if !bracelet.isReady { return "Connect your bracelet" }
        if bracelet.device?.supportsPhoneNotifications != true { return "Firmware update required" }
        if bracelet.device?.canPreview != true { return "Vibration unavailable" }
        if bracelet.phoneNotificationBusy { return "Updating phone alerts…" }
        return bracelet.phoneNotifications?.state.label ?? "Reading phone alerts…"
    }
    private var guidance: String {
        if let message=bracelet.phoneNotificationMessage { return message }
        if !bracelet.isReady { return "Connect from the Bracelet tab to manage phone alerts." }
        if bracelet.device?.supportsPhoneNotifications != true { return "Install the phone-alert firmware to receive calls and app notifications." }
        if bracelet.device?.canPreview != true { return "Check the bracelet motor connection and restart the bracelet." }
        if bracelet.simulated { return "Demo mode. Calls and app notifications are simulated." }
        switch bracelet.phoneNotifications?.state {
        case .pairing,.discovering,.unavailable:
            return "Allow notification sharing on your iPhone. You can also enable Share System Notifications in Settings → Bluetooth → Smartify Bracelet."
        case .storageError: return "The bracelet could not save this setting. Try again."
        default: return "Incoming calls use medium pulses. Other shared notifications use short, slow pulses. iPhone notification and Focus settings apply."
        }
    }
    var body: some View {
        List {
            Section {
                Toggle("Phone alerts",isOn:Binding(get:{ bracelet.phoneNotifications?.enabled ?? false },set:{ bracelet.setPhoneNotifications($0) }))
                    .disabled(!bracelet.canSetPhoneNotifications).accessibilityIdentifier("phone-alerts-toggle")
                Text(status).foregroundStyle(SmartifyStyle.silver).accessibilityIdentifier("phone-alerts-status")
            } footer: { Text(guidance) }.listRowBackground(SmartifyStyle.surface)
            Section {
                Button(bracelet.simulated ? "Preview demo vibration" : "Preview bracelet vibration") { bracelet.preview() }
                    .disabled(!bracelet.canPreview).accessibilityIdentifier("notification-vibration")
                if bracelet.outcome != .idle { Text(bracelet.previewMessage).foregroundStyle(SmartifyStyle.silver) }
            } footer: { Text("Try the incoming-call vibration pattern.") }.listRowBackground(SmartifyStyle.surface)
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .navigationTitle("Phone notifications").navigationBarTitleDisplayMode(.inline)
    }
}
