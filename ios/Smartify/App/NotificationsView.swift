import SwiftUI
import SmartifyCore

struct NotificationsView: View {
    @EnvironmentObject private var notifications: NotificationStore
    @EnvironmentObject private var bracelet: BraceletStore
    var body: some View {
        List {
            Section {
                Toggle(isOn: Binding(get: { notifications.enabled }, set: { enabled in
                    Task { await notifications.setEnabled(enabled) }
                })) { FeatureLabel("Bracelet events", systemImage: "bell.badge.fill") }.disabled(notifications.busy).accessibilityIdentifier("event-notifications")
                if notifications.authorization == .denied {
                    Button("Allow in iPhone Settings",systemImage:"gear") { openAppSettings() }
                }
                Button("Test notification",systemImage:"bell.badge") { Task { await notifications.test() } }
                    .frame(minHeight:44).disabled(notifications.busy).accessibilityIdentifier("test-notification")
            } header: { Text("On iPhone") }.listRowBackground(SmartifyStyle.surface)
            Section {
                NavigationLink { BraceletAlertsView() } label: {
                    FeatureLabel("Bracelet alerts", systemImage: "applewatch.radiowaves.left.and.right")
                }.accessibilityIdentifier("phone-notifications")
            } header: { Text("On bracelet") }.listRowBackground(SmartifyStyle.surface)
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
    private var guidance: String? {
        if let message=bracelet.phoneNotificationMessage { return message }
        if bracelet.isReady && !bracelet.alertSettingsAvailable { return nil }
        if bracelet.simulated { return nil }
        switch bracelet.phoneNotifications?.state {
        case .pairing,.discovering,.unavailable:
            return "Allow Share System Notifications in Settings → Bluetooth → Smartify Bracelet."
        case .storageError: return "Couldn't save phone alerts. Try again."
        default: return nil
        }
    }
    private func sourceToggle(_ source:BraceletAlertSource)->some View {
        Toggle(isOn:Binding(get:{ bracelet.alertPreferences.allowed(source) },set:{ bracelet.setAlertSource(source,allowed:$0) })) {
            FeatureLabel(source.title, systemImage: sourceIcon(source))
        }
            .disabled(!bracelet.canEditAlertSettings).accessibilityIdentifier("source-alert-"+String(source.rawValue))
    }
    private func sourceIcon(_ source: BraceletAlertSource) -> String {
        switch source {
        case .doorbell: "door.left.hand.closed"
        case .sound: "waveform"
        case .fire: "flame.fill"
        case .alarm: "alarm.fill"
        }
    }
    private func appIcon(_ id: String) -> String {
        if id == "com.apple.MobileSMS" || id.lowercased().contains("whatsapp") { return "message.fill" }
        if id.lowercased().contains("mail") { return "envelope.fill" }
        return "app.fill"
    }
    var body: some View {
        List {
            Section {
                Toggle(isOn:Binding(get:{ bracelet.phoneNotifications?.enabled ?? false },set:{ bracelet.setPhoneNotifications($0) })) { FeatureLabel("Phone alerts", systemImage: "iphone.radiowaves.left.and.right") }
                    .disabled(!bracelet.canSetPhoneNotifications).accessibilityIdentifier("phone-alerts-toggle")
                Text(status).foregroundStyle(SmartifyStyle.silver).accessibilityIdentifier("phone-alerts-status")
            } footer: { if let guidance { Text(guidance) } }.listRowBackground(SmartifyStyle.surface)
            Section {
                Toggle(isOn:Binding(get:{ bracelet.alertPreferences.callsAllowed },set:{ bracelet.setIncomingCalls($0) })) { FeatureLabel("Incoming calls", systemImage: "phone.fill") }
                    .disabled(!bracelet.canEditAlertSettings).accessibilityIdentifier("incoming-calls-toggle")
            }.listRowBackground(SmartifyStyle.surface)
            Section("Home alerts") {
                sourceToggle(.doorbell)
                sourceToggle(.sound)
                sourceToggle(.fire)
            }.listRowBackground(SmartifyStyle.surface)
            Section {
                sourceToggle(.alarm)
            } header: { Text("Alarms") }
                .listRowBackground(SmartifyStyle.surface)
            Section {
                if bracelet.alertPreferences.apps.isEmpty {
                    Text("Apps appear after their first notification.").foregroundStyle(SmartifyStyle.silver)
                } else if apps.isEmpty {
                    Text("No matching apps").foregroundStyle(SmartifyStyle.silver)
                } else {
                    ForEach(apps,id:\.id) { app in
                        Toggle(isOn:Binding(get:{ bracelet.alertPreferences.allowed(app.id) },set:{ bracelet.setAppAlert(app.id,allowed:$0) })) { FeatureLabel(app.name, systemImage: appIcon(app.id)) }
                            .disabled(!bracelet.canEditAlertSettings).accessibilityIdentifier("app-alert-"+app.id)
                    }
                }
            } header: { Text("Apps") }.listRowBackground(SmartifyStyle.surface)
            Section {
                Button("Test vibration",systemImage:"waveform.path") { bracelet.preview() }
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
