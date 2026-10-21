import SwiftUI
import SmartifyCore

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
                    Button("Allow in iPhone Settings",systemImage:"gear") { openAppSettings() }
                }
                Button("Send test notification",systemImage:"bell.badge") { Task { await notifications.test() } }
                    .frame(minHeight:44).disabled(notifications.busy).accessibilityIdentifier("test-notification")
            } header: { Text("On your iPhone") } footer: {
                Text("Get notifications for new doorbell, sound and smoke events when they sync. Open Smartify to sync your bracelet.")
            }.listRowBackground(SmartifyStyle.surface)
            Section {
                NavigationLink { BraceletAlertsView() } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Bracelet alerts")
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

struct BraceletAlertsView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @State private var search = ""
    private var apps: [(id:String,name:String)] {
        bracelet.alertPreferences.apps.map { (id:$0.key,name:$0.value) }
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    private var status: String {
        if !bracelet.isReady { return "Connect your bracelet" }
        if bracelet.device?.supportsPhoneNotifications != true { return "Firmware update required" }
        if bracelet.phoneNotificationBusy { return "Updating phone alerts…" }
        return bracelet.phoneNotifications?.state.label ?? "Reading phone alerts…"
    }
    private var guidance: String {
        if let message=bracelet.phoneNotificationMessage { return message }
        if bracelet.isReady && !bracelet.alertSettingsAvailable { return "Update bracelet firmware to choose which notifications it receives." }
        if bracelet.simulated { return "Demo mode. Calls and app notifications are simulated." }
        switch bracelet.phoneNotifications?.state {
        case .pairing,.discovering,.unavailable:
            return "Allow Share System Notifications in Settings → Bluetooth → Smartify Bracelet."
        case .storageError: return "Couldn't save phone alerts. Try again."
        default: return "iPhone notification and Focus settings apply."
        }
    }
    private func sourceToggle(_ source:BraceletAlertSource)->some View {
        Toggle(source.title,isOn:Binding(get:{ bracelet.alertPreferences.allowed(source) },set:{ bracelet.setAlertSource(source,allowed:$0) }))
            .disabled(!bracelet.canEditAlertSettings).accessibilityIdentifier("source-alert-"+String(source.rawValue))
    }
    var body: some View {
        List {
            Section {
                Toggle("Phone alerts",isOn:Binding(get:{ bracelet.phoneNotifications?.enabled ?? false },set:{ bracelet.setPhoneNotifications($0) }))
                    .disabled(!bracelet.canSetPhoneNotifications).accessibilityIdentifier("phone-alerts-toggle")
                Text(status).foregroundStyle(SmartifyStyle.silver).accessibilityIdentifier("phone-alerts-status")
            } footer: { Text(guidance) }.listRowBackground(SmartifyStyle.surface)
            Section {
                Toggle("Incoming calls",isOn:Binding(get:{ bracelet.alertPreferences.callsAllowed },set:{ bracelet.setIncomingCalls($0) }))
                    .disabled(!bracelet.canEditAlertSettings).accessibilityIdentifier("incoming-calls-toggle")
            }.listRowBackground(SmartifyStyle.surface)
            Section("Home alerts") {
                sourceToggle(.doorbell)
                sourceToggle(.sound)
                sourceToggle(.fire)
            }.listRowBackground(SmartifyStyle.surface)
            Section {
                sourceToggle(.alarm)
            } header: { Text("Alarms") } footer: { Text("Controls bracelet vibration for Smartify alarms.") }
                .listRowBackground(SmartifyStyle.surface)
            Section {
                if bracelet.alertPreferences.apps.isEmpty {
                    Text("Apps appear when they send a notification.").foregroundStyle(SmartifyStyle.silver)
                } else if apps.isEmpty {
                    Text("No matching apps").foregroundStyle(SmartifyStyle.silver)
                } else {
                    ForEach(apps,id:\.id) { app in
                        Toggle(app.name,isOn:Binding(get:{ bracelet.alertPreferences.allowed(app.id) },set:{ bracelet.setAppAlert(app.id,allowed:$0) }))
                            .disabled(!bracelet.canEditAlertSettings).accessibilityIdentifier("app-alert-"+app.id)
                    }
                }
            } header: { Text("Apps") }.listRowBackground(SmartifyStyle.surface)
            Section {
                Button(bracelet.simulated ? "Preview demo vibration" : "Preview bracelet vibration",systemImage:"waveform.path") { bracelet.preview() }
                    .frame(minHeight:44).disabled(!bracelet.canPreview).accessibilityIdentifier("notification-vibration")
                if bracelet.outcome != .idle { Text(bracelet.previewMessage).foregroundStyle(SmartifyStyle.silver) }
            }.listRowBackground(SmartifyStyle.surface)
        }.modifier(AppSearch(enabled:bracelet.alertPreferences.apps.count>8,text:$search))
            .scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .navigationTitle("Bracelet alerts").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge:.bottom) {
                HStack(alignment:.firstTextBaseline,spacing:16) {
                    Text(bracelet.alertSettingsLabel).font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                        .frame(maxWidth:.infinity,alignment:.leading).accessibilityIdentifier("alert-settings-status")
                    if bracelet.alertSettingsError != nil {
                        Button("Retry") { bracelet.retryAlertSettings() }
                            .frame(minHeight:44).disabled(!bracelet.isReady || !bracelet.alertSettingsAvailable || bracelet.alertSettingsBusy)
                            .accessibilityIdentifier("retry-alert-settings")
                    }
                }.padding(.horizontal,20).padding(.vertical,12).background(SmartifyStyle.background)
            }
    }
}

private struct AppSearch: ViewModifier {
    let enabled:Bool
    @Binding var text:String
    @ViewBuilder func body(content:Content) -> some View {
        if enabled { content.searchable(text:$text,prompt:"Search apps") }
        else { content }
    }
}
