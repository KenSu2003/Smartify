import SwiftUI
import SmartifyCore

struct AlarmsView: View {
    @EnvironmentObject private var alarms: AlarmStore
    @EnvironmentObject private var notifications: NotificationStore
    @State private var editing: AlarmRecord?
    var body: some View {
        List {
            if !alarms.supported {
                Section {
                    Text("Alarms require iOS 26 or later.").foregroundStyle(SmartifyStyle.silver)
                }
            } else {
                if alarms.records.isEmpty {
                    Section {
                        ContentUnavailableView("Your time, your rhythm", systemImage: "alarm",
                                               description: Text("Add an alarm to get started."))
                    }.listRowBackground(Color.clear)
                }
                Section {
                    ForEach(alarms.records) { record in
                        HStack(spacing: 16) {
                            Button { editing = record } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(time(record)).font(.system(.largeTitle, design: .rounded, weight: .light))
                                        .monospacedDigit()
                                        .foregroundStyle(record.enabled ? SmartifyStyle.text : SmartifyStyle.silver)
                                    Text("\(record.label) · \(record.repeatRule.label)")
                                        .font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                                        .multilineTextAlignment(.leading)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain).accessibilityIdentifier("alarm-edit-\(record.id)")
                            Toggle("Enable \(record.label)", isOn: Binding(get: { record.enabled }, set: { enabled in
                                var changed = record; changed.enabled = enabled
                                if enabled, changed.fixedDate != nil { changed.fixedDate = nil }
                                Task { await alarms.save(changed) }
                            })).labelsHidden().fixedSize()
                                .accessibilityIdentifier("alarm-toggle-\(record.id)")
                        }.padding(.vertical, 10)
                            .swipeActions { Button("Delete", role: .destructive) { alarms.remove(record) } }
                        if alarms.ringing.contains(record.id) {
                            Button("Stop alarm", systemImage: "stop.fill") { alarms.stop(record.id) }
                        }
                    }
                }.listRowBackground(SmartifyStyle.surface)
                Section {
                    Button("Test alarm in 10 seconds", systemImage: "play.circle") {
                        Task { await alarms.testAlarm() }
                    }.frame(minHeight:44).accessibilityIdentifier("test-alarm")
                } footer: {
                    Text("Alarms ring on your iPhone. Bracelet vibration works while Smartify is open and connected.")
                }.listRowBackground(SmartifyStyle.surface)
                if let message = alarms.vibrationMessage {
                    Section { Text(message).font(.subheadline).foregroundStyle(SmartifyStyle.silver) }
                        .listRowBackground(Color.clear)
                }
            }
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .foregroundStyle(SmartifyStyle.text).navigationTitle("Alarms")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add alarm", systemImage: "plus") {
                        editing = AlarmRecord(hour: 7, minute: 0)
                    }.disabled(!alarms.supported || alarms.busy).accessibilityIdentifier("add-alarm")
                }
            }.disabled(alarms.busy)
            .onAppear { alarms.refresh() }
            .onChange(of: notifications.historyRequest) { _, _ in editing = nil }
            .sheet(item: $editing) { AlarmEditor(record: $0) }
            .alert("Alarm", isPresented: Binding(get: { alarms.error != nil && editing == nil }, set: { if !$0 { alarms.error = nil } })) {
                if alarms.accessDenied { Button("Open Settings") { openAppSettings() } }
                Button("OK") { alarms.error = nil }
            } message: { Text(alarms.error ?? "") }
    }
    private func time(_ record: AlarmRecord) -> String {
        let date = Calendar.current.date(from: DateComponents(hour: record.hour, minute: record.minute)) ?? Date()
        return date.formatted(.dateTime.hour().minute().locale(Locale(identifier: "en_US")))
    }
}

private struct AlarmEditor: View {
    @EnvironmentObject private var alarms: AlarmStore
    @Environment(\.dismiss) private var dismiss
    @State private var record: AlarmRecord
    @State private var time: Date
    init(record: AlarmRecord) {
        _record = State(initialValue: record)
        _time = State(initialValue: Calendar.current.date(from: DateComponents(hour: record.hour, minute: record.minute)) ?? Date())
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden().accessibilityLabel("Alarm time")
                }.listRowBackground(Color.clear)
                Section {
                    TextField("Label", text: $record.label).accessibilityIdentifier("alarm-label")
                        .onChange(of: record.label) { _, value in record.label = String(value.prefix(40)) }
                    Picker("Repeat", selection: $record.repeatRule) {
                        ForEach(AlarmRepeat.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Toggle("Bracelet vibration", isOn: $record.braceletVibration)
                } footer: {
                    Text("Keep Smartify open and your bracelet connected for vibration.")
                }.listRowBackground(SmartifyStyle.surface)
                if alarms.records.contains(where: { $0.id == record.id }) {
                    Section {
                        Button("Delete alarm", role: .destructive) {
                            alarms.remove(record)
                            if alarms.error == nil { dismiss() }
                        }.accessibilityIdentifier("delete-alarm")
                    }.listRowBackground(SmartifyStyle.surface)
                }
            }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
                .navigationTitle("Alarm").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                            record.hour = parts.hour!; record.minute = parts.minute!
                            record.label = record.label.trimmingCharacters(in: .whitespacesAndNewlines)
                            if record.label.isEmpty { record.label = "Alarm" }
                            record.fixedDate = nil; record.enabled = true
                            Task { if await alarms.save(record) { dismiss() } }
                        }.accessibilityIdentifier("save-alarm")
                    }
                }.disabled(alarms.busy).interactiveDismissDisabled(alarms.busy)
                .alert("Alarm", isPresented: Binding(get: { alarms.error != nil }, set: { if !$0 { alarms.error = nil } })) {
                    if alarms.accessDenied { Button("Open Settings") { openAppSettings() } }
                    Button("OK") { alarms.error = nil }
                } message: { Text(alarms.error ?? "") }
        }
    }
}

func openAppSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
}
