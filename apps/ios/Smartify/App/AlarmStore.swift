import SwiftUI
import AlarmKit
import SmartifyCore

@available(iOS 26.0, *)
private struct SmartifyAlarmMetadata: AlarmMetadata {}

@MainActor final class AlarmStore: ObservableObject {
    @Published private(set) var records: [AlarmRecord] = []
    @Published private(set) var busy = false
    @Published var error: String?
    @Published private(set) var accessDenied = false
    @Published private(set) var ringing: Set<UUID> = []
    var onBraceletAlarms: ((_ ringing: Set<UUID>, _ started: [UUID]) -> Void)?
    private var updates: Task<Void, Never>?
    private var gate = AlarmVibrationGate()
    private var active = false
    private var readable = true
    private let file: URL
    private var changeFile: URL { file.deletingLastPathComponent().appendingPathComponent("alarm-change.json") }
    private var change: AlarmChange?
    var supported: Bool { if #available(iOS 26.0, *) { true } else { false } }

    init() {
        file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Smartify/alarms.json")
        do {
            if FileManager.default.fileExists(atPath: file.path) {
                records = try JSONDecoder().decode([AlarmRecord].self, from: Data(contentsOf: file))
                guard records.count <= 20, records.allSatisfy(\.isValid), Set(records.map(\.id)).count == records.count else {
                    throw CocoaError(.fileReadCorruptFile)
                }
            }
            if FileManager.default.fileExists(atPath: changeFile.path) {
                change = try JSONDecoder().decode(AlarmChange.self, from: Data(contentsOf: changeFile))
                guard let change, change.proposed.isValid, change.previous?.isValid != false else {
                    throw CocoaError(.fileReadCorruptFile)
                }
            }
        } catch {
            readable = false; records = []; self.error = "Alarms could not be opened. Restart Smartify to try again."
        }
        if #available(iOS 26.0, *) {
            busy = change != nil
            updates = Task { [weak self] in
                if let self, self.change != nil {
                    do { try await self.recoverChange() }
                    catch { self.readable = false; self.error = "An alarm edit could not be restored. Restart Smartify to try again." }
                    self.busy = false
                    self.refresh()
                }
                for await alarms in AlarmManager.shared.alarmUpdates {
                    guard let self, !Task.isCancelled else { return }
                    self.receive(alarms)
                }
            }
        }
    }
    func setActive(_ value: Bool) {
        if value != active { gate.reset() }
        active = value
        if !value { onBraceletAlarms?([], []) }
        if value { refresh() }
    }
    func isRingingForBracelet(_ id: UUID) -> Bool {
        guard active, #available(iOS 26.0, *),
              records.contains(where: { $0.id == id && $0.enabled && $0.braceletVibration }) else { return false }
        return (try? AlarmManager.shared.alarms.contains { $0.id == id && $0.state == .alerting }) == true
    }
    func refresh() {
        guard !busy else { return }
        if #available(iOS 26.0, *) {
            accessDenied = AlarmManager.shared.authorizationState == .denied
            do { receive(try AlarmManager.shared.alarms) }
            catch { self.error = "Alarm status could not be read. Open Alarms to try again." }
        }
    }
    @available(iOS 26.0, *)
    private func receive(_ alarms: [Alarm]) {
        guard !busy, readable else { return }
        let scheduled = Set(alarms.map(\.id))
        ringing = Set(alarms.filter { $0.state == .alerting }.map(\.id))
        let optedIn = records.filter { $0.enabled && $0.braceletVibration }.map(\.id)
        let eligible: Set<UUID> = active ? ringing.intersection(optedIn) : []
        let started = alarms.compactMap { alarm -> UUID? in
            let fresh = gate.shouldVibrate(id: alarm.id, alerting: alarm.state == .alerting, active: active)
            return fresh && eligible.contains(alarm.id) ? alarm.id : nil
        }
        onBraceletAlarms?(eligible, started)
        var updated = records
        for index in updated.indices { updated[index].enabled = scheduled.contains(updated[index].id) }
        if updated != records {
            do { try persist(updated) }
            catch { self.error = "Alarm status could not be saved. Restart Smartify to try again." }
        }
    }
    @discardableResult func save(_ input: AlarmRecord, testDelay: TimeInterval? = nil) async -> Bool {
        var record = input
        guard !busy, readable, record.isValid else { return false }
        guard records.contains(where: { $0.id == record.id }) || records.count < 20 else {
            error = "You can save up to 20 alarms."; return false
        }
        guard #available(iOS 26.0, *) else { error = "Alarms require iOS 26 or later."; return false }
        busy = true; error = nil
        defer { busy = false; refresh() }
        let original = records.first { $0.id == record.id }
        do {
            if record.enabled {
                let authorization = try await AlarmManager.shared.requestAuthorization()
                guard authorization == .authorized else {
                    accessDenied = true; error = "Allow alarms in iPhone Settings, then save again."; return false
                }
            }
            if let testDelay {
                let date = Date().addingTimeInterval(testDelay)
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                record.fixedDate = date; record.hour = parts.hour!; record.minute = parts.minute!
            }
            if original == record,
               try AlarmManager.shared.alarms.contains(where: { $0.id == record.id }) == record.enabled {
                return true
            }
            let proposedChange = AlarmChange(previous: original, proposed: record)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(proposedChange).write(to: changeFile, options: .atomic)
            change = proposedChange
            if record.enabled { try await schedule(record) }
            else if try AlarmManager.shared.alarms.contains(where: { $0.id == record.id }) {
                try AlarmManager.shared.cancel(id: record.id)
            }
            try persist(replacing(record))
            try clearChange()
            return true
        } catch {
            do {
                try await recoverChange()
            } catch {
                self.error = "The alarm changed, but saving failed. Check its status before trying again."
                return false
            }
            self.error = "The alarm could not be saved. Try again."
            return false
        }
    }
    func remove(_ record: AlarmRecord) {
        guard !busy, readable else { return }
        if #available(iOS 26.0, *) {
            do {
                if try AlarmManager.shared.alarms.contains(where: { $0.id == record.id }) {
                    try AlarmManager.shared.cancel(id: record.id)
                }
                try persist(records.filter { $0.id != record.id })
                error = nil
            } catch { self.error = "The alarm could not be deleted. Try again."; refresh() }
        }
    }
    func stop(_ id: UUID) {
        if #available(iOS 26.0, *) {
            do { try AlarmManager.shared.stop(id: id); refresh() }
            catch { self.error = "The alarm could not be stopped. Use the system alarm controls." }
        }
    }
    func testAlarm() async {
        _ = await save(AlarmRecord(hour: 0, minute: 0, label: "Test alarm"), testDelay: 10)
    }
    private func clearChange() throws {
        if FileManager.default.fileExists(atPath: changeFile.path) { try FileManager.default.removeItem(at: changeFile) }
        change = nil
    }
    @available(iOS 26.0, *)
    private func recoverChange() async throws {
        guard let change else { return }
        if !change.isCommitted(in: records) {
            if let previous = change.previous, previous.enabled {
                if previous.fixedDate.map({ $0 <= Date() }) == true {
                    if try AlarmManager.shared.alarms.contains(where: { $0.id == previous.id }) {
                        try AlarmManager.shared.cancel(id: previous.id)
                    }
                } else { try await schedule(previous) }
            } else if try AlarmManager.shared.alarms.contains(where: { $0.id == change.proposed.id }) {
                try AlarmManager.shared.cancel(id: change.proposed.id)
            }
        }
        try clearChange()
    }
    private func replacing(_ record: AlarmRecord) -> [AlarmRecord] {
        var updated = records.filter { $0.id != record.id }; updated.append(record)
        return updated.sorted { ($0.hour, $0.minute, $0.label) < ($1.hour, $1.minute, $1.label) }
    }
    private func persist(_ updated: [AlarmRecord]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(updated).write(to: file, options: .atomic)
        records = updated
    }
    @available(iOS 26.0, *)
    private func schedule(_ record: AlarmRecord) async throws {
        let repeatDays: [Locale.Weekday] = record.repeatRule == .daily
            ? [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
            : [.monday, .tuesday, .wednesday, .thursday, .friday]
        let schedule: Alarm.Schedule
        if let fixedDate = record.fixedDate {
            guard fixedDate > Date() else { throw CocoaError(.validationMissingMandatoryProperty) }
            schedule = .fixed(fixedDate)
        } else {
            schedule = .relative(.init(time: .init(hour: record.hour, minute: record.minute),
                                      repeats: record.repeatRule == .once ? .never : .weekly(repeatDays)))
        }
        let title = LocalizedStringResource(stringLiteral: record.label)
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) { alert = .init(title: title) }
        else { alert = .init(title: title, stopButton: .init(text: "Stop", textColor: .white, systemImageName: "stop.fill")) }
        let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert),
                                         metadata: SmartifyAlarmMetadata(), tintColor: SmartifyStyle.moon)
        // AlarmKit requires removing an existing ID before scheduling its replacement.
        // The edit journal retains the original record until the replacement is saved.
        if try AlarmManager.shared.alarms.contains(where: { $0.id == record.id }) {
            try AlarmManager.shared.cancel(id: record.id)
        }
        _ = try await AlarmManager.shared.schedule(id: record.id, configuration: .alarm(schedule: schedule, attributes: attributes))
    }
}
