import SwiftUI
import SmartifyCore

struct AlarmsView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @EnvironmentObject private var alarms: AlarmStore
    @EnvironmentObject private var notifications: NotificationStore
    @State private var editing: AlarmRecord?
    @State private var editingBracelet = false
    var body: some View {
        List {
            Section("Bracelet alarm") {
                if !bracelet.isReady {
                    if let saved=bracelet.savedWakeAlarm {
                        if let date=saved.alarmDate {
                            Text(date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                                .font(.title2).monospacedDigit().accessibilityIdentifier("saved-bracelet-alarm-time")
                            Text("Last saved on bracelet").foregroundStyle(SmartifyStyle.silver)
                        } else { Text("No saved alarm").foregroundStyle(SmartifyStyle.silver) }
                        Text("Connect to update").font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                    } else { Text("Connect your bracelet").foregroundStyle(SmartifyStyle.silver) }
                } else if !bracelet.wakeAlarmAvailable {
                    Text("Firmware update required").foregroundStyle(SmartifyStyle.silver)
                } else if let status=bracelet.wakeAlarmStatus {
                    if let date=status.alarmDate {
                        Text(date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                            .font(.title2).monospacedDigit().accessibilityIdentifier("bracelet-alarm-time")
                    }
                    if status.ringing { Text("Ringing").accessibilityIdentifier("bracelet-alarm-ringing") }
                    if !status.clockValid {
                        Button("Sync bracelet time", systemImage:"clock.arrow.circlepath") { bracelet.syncWakeTime() }
                            .disabled(!bracelet.canEditWakeAlarm).accessibilityIdentifier("sync-bracelet-time")
                    }
                    if !status.allowed { Text("Alarm vibration off").foregroundStyle(SmartifyStyle.silver) }
                    Button(status.scheduled ? "Edit bracelet alarm" : "Set bracelet alarm", systemImage:"alarm") {
                        editingBracelet=true
                    }.disabled(!bracelet.canEditWakeAlarm).accessibilityIdentifier("bracelet-alarm-edit")
                    if status.scheduled {
                        Button("Cancel bracelet alarm", systemImage: "xmark.circle", role:.destructive) { bracelet.cancelWakeAlarm() }
                            .disabled(!bracelet.canEditWakeAlarm).accessibilityIdentifier("cancel-bracelet-alarm")
                    }
                    if bracelet.wakeAlarmBusy { ProgressView("Saving…") }
                    if let message=bracelet.wakeAlarmError ?? bracelet.wakeAlarmMessage {
                        Text(message).font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                    }
                } else { ProgressView("Loading…") }
            }.listRowBackground(SmartifyStyle.surface)
            if !alarms.supported {
                Section {
                    Text("Alarms require iOS 26 or later.").foregroundStyle(SmartifyStyle.silver)
                }
            } else {
                if alarms.records.isEmpty {
                    Section {
                        ContentUnavailableView("No alarms", systemImage: "alarm")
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
                }.listRowBackground(SmartifyStyle.surface)
                if let message = bracelet.phoneAlarmVibrationMessage {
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
            .onAppear { alarms.refresh(); bracelet.readWakeAlarm() }
            .onChange(of: notifications.historyRequest + notifications.temperatureRequest) { _, _ in
                editing = nil
                editingBracelet = false
            }
            .sheet(item: $editing) { AlarmEditor(record: $0) }
            .sheet(isPresented:$editingBracelet) { BraceletAlarmEditor(date:bracelet.wakeAlarmStatus?.alarmDate) }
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

private struct BraceletAlarmEditor: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    init(date:Date?) {
        let next=Calendar.current.nextDate(after:Date(),matching:DateComponents(hour:7,minute:0),matchingPolicy:.nextTime) ?? Date().addingTimeInterval(3600)
        _date=State(initialValue:date ?? next)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Time",selection:$date,in:Date()...Date().addingTimeInterval(604_799),displayedComponents:[.date,.hourAndMinute])
                        .accessibilityIdentifier("bracelet-alarm-picker")
                } footer: { Text("One-time alarm · phone not required") }
                .listRowBackground(SmartifyStyle.surface)
                if let error=bracelet.wakeAlarmError {
                    Section { Text(error).foregroundStyle(SmartifyStyle.silver) }.listRowBackground(Color.clear)
                }
                if bracelet.wakeAlarmBusy { ProgressView("Saving…") }
            }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
                .navigationTitle("Bracelet alarm").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly).accessibilityLabel("Cancel").disabled(bracelet.wakeAlarmBusy) }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("Save", systemImage: "checkmark") { bracelet.saveWakeAlarm(date) }
                            .disabled(!bracelet.canEditWakeAlarm).labelStyle(.iconOnly).accessibilityLabel("Save").accessibilityIdentifier("save-bracelet-alarm")
                    }
                }.interactiveDismissDisabled(bracelet.wakeAlarmBusy)
                .onChange(of:bracelet.wakeAlarmSaveCount) { _,_ in dismiss() }
        }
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
                    TextField("Label", text: $record.label).accessibilityLabel("Alarm label").accessibilityIdentifier("alarm-label")
                        .onChange(of: record.label) { _, value in record.label = String(value.prefix(40)) }
                    Picker(selection: $record.repeatRule) {
                        ForEach(AlarmRepeat.allCases, id: \.self) { Text($0.label).tag($0) }
                    } label: { FeatureLabel("Repeat", systemImage: "repeat") }
                    Toggle(isOn: $record.braceletVibration) {
                        FeatureLabel("Bracelet vibration", systemImage: "applewatch")
                    }
                } footer: {
                    if record.braceletVibration { Text("Keep Smartify open and your bracelet connected.") }
                }.listRowBackground(SmartifyStyle.surface)
                if alarms.records.contains(where: { $0.id == record.id }) {
                    Section {
                        Button("Delete alarm", systemImage: "trash", role: .destructive) {
                            alarms.remove(record)
                            if alarms.error == nil { dismiss() }
                        }.accessibilityIdentifier("delete-alarm")
                    }.listRowBackground(SmartifyStyle.surface)
                }
            }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
                .navigationTitle("Alarm").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly).accessibilityLabel("Cancel") }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", systemImage: "checkmark") {
                            let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
                            record.hour = parts.hour!; record.minute = parts.minute!
                            record.label = record.label.trimmingCharacters(in: .whitespacesAndNewlines)
                            if record.label.isEmpty { record.label = "Alarm" }
                            record.fixedDate = nil; record.enabled = true
                            Task { if await alarms.save(record) { dismiss() } }
                        }.labelStyle(.iconOnly).accessibilityLabel("Save").accessibilityIdentifier("save-alarm")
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
