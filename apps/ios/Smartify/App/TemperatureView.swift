import SwiftUI
import UIKit
import SmartifyCore

struct TemperatureView: View {
    @EnvironmentObject private var store:TemperatureStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var textSize
    @FocusState private var editing:Bool
    private let scenarios:[(id:String,title:String,caption:String?,value:Int,icon:String)]=[
        ("handle","Pan handle",nil,450,"frying.pan"),
        ("surface","Hot surface",nil,600,"hand.raised.slash"),
        ("kettle","Kettle","Kettle",600,"mug.fill"),
        ("iron","Iron","Iron",600,"tshirt.fill")
    ]
    var body:some View {
        List {
            if store.isTestData {
                Section { Label("Test data — no sensor connected",systemImage:"testtube.2").foregroundStyle(.orange) }
                    .listRowBackground(SmartifyStyle.surface)
            }
            Section {
                HStack {
                    Label(store.selected?.name ?? "Sensor",systemImage:"thermometer.medium").font(.subheadline)
                    Spacer()
                    Button { editing=false;store.scan() } label: {
                        Image(systemName:"magnifyingglass").frame(minWidth:44,minHeight:44)
                    }.buttonStyle(.plain).accessibilityLabel("Find sensor")
                        .accessibilityIdentifier("temperature-scan").disabled(store.busy)
                    if store.selected != nil {
                        Button { editing=false;store.refresh() } label: {
                            Image(systemName:"arrow.clockwise").frame(minWidth:44,minHeight:44)
                        }.buttonStyle(.plain).accessibilityLabel("Refresh sensor").disabled(store.busy)
                    }
                }
                if store.configuration==nil {
                    ForEach(store.candidates) { candidate in
                        Button { editing=false;store.select(candidate) } label: {
                            Label(candidate.name,systemImage:"thermometer.medium")
                        }.disabled(store.busy)
                    }
                }
                HStack {
                    if store.busy { ProgressView() }
                    Text(store.status).font(.subheadline).accessibilityIdentifier("temperature-status")
                    Spacer()
                    if let config=store.configuration {
                        HStack(spacing:4) {
                            Image(systemName:config.enabled ? "bell.fill":"bell.slash.fill").accessibilityHidden(true)
                            Text(temperature(Double(config.thresholdTenths)/10))
                                .accessibilityIdentifier("temperature-applied")
                                .accessibilityLabel("\(config.persisted ? "Saved":"Current"): \(temperature(Double(config.thresholdTenths)/10)), alerts \(config.enabled ? "on":"off")")
                        }.font(.caption)
                    }
                }.foregroundStyle(SmartifyStyle.silver)
                reading
            }.listRowBackground(SmartifyStyle.surface)
            Section("Alert at") {
                HStack {
                    Image(systemName:"thermometer.medium").foregroundStyle(SmartifyStyle.silver).accessibilityHidden(true)
                    TextField("60",text:$store.valueText).keyboardType(.decimalPad)
                        .font(.largeTitle.weight(.medium)).multilineTextAlignment(.trailing)
                        .focused($editing).accessibilityLabel("Alert temperature")
                        .accessibilityIdentifier("temperature-value").disabled(store.busy)
                    Text(store.fahrenheit ? "°F":"°C").foregroundStyle(SmartifyStyle.silver)
                }.padding(.vertical,4).listRowSeparator(.hidden)
                HStack(spacing:24) {
                    Picker("Temperature unit",selection:Binding(get:{store.fahrenheit},set:{store.setFahrenheit($0)})) {
                        Text("°C").tag(false);Text("°F").tag(true)
                    }.pickerStyle(.segmented).accessibilityIdentifier("temperature-unit").disabled(store.busy)
                    Toggle(isOn:$store.enabled) {
                        Image(systemName:store.enabled ? "bell.fill":"bell.slash.fill").foregroundStyle(SmartifyStyle.silver)
                    }.fixedSize().accessibilityLabel("Temperature alerts").disabled(store.busy)
                }
                if store.draft==nil {
                    Text(store.fahrenheit ? "Choose 32–\(store.maximumTenths * 9 / 50 + 32)°F.":"Choose 0–\(store.maximumTenths / 10)°C.").foregroundStyle(.orange)
                }
            }.listRowBackground(SmartifyStyle.surface)
            Section {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:textSize.isAccessibilitySize ? 2:4),spacing:12) {
                    ForEach(scenarios,id:\.id) { scenario in
                        Button { editing=false;store.choose(scenario.value) } label: {
                            VStack(spacing:8) {
                                Image(systemName:scenario.icon).font(.title2).accessibilityHidden(true)
                                Text(scenario.caption ?? " ").font(.caption).accessibilityHidden(true)
                                Text(temperature(Double(scenario.value)/10,decimals:false)).font(.caption).foregroundStyle(SmartifyStyle.silver)
                            }.frame(maxWidth:.infinity,minHeight:84).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(scenario.title)
                            .accessibilityValue(temperature(Double(scenario.value)/10))
                            .accessibilityIdentifier("temperature-preset-"+scenario.id).disabled(store.busy)
                    }
                }
            } header:{Text("Examples")}
                .listRowBackground(SmartifyStyle.surface)
            Section {
                TemperatureNotificationToggle()
            } footer: { Text("Keep Smartify open for live alerts.") }
                .listRowBackground(SmartifyStyle.surface)
            Section {
                DisclosureGroup {
                    Label("Point the sensor at the object.",systemImage:"scope")
                    Label("Shiny metal can read too low.",systemImage:"exclamationmark.triangle")
                    Label("Examples don’t mean it’s safe to touch.",systemImage:"hand.raised")
                    Label("Keep a working smoke alarm.",systemImage:"flame")
                } label: { Label("Tips",systemImage:"info.circle") }
            }.font(.footnote).foregroundStyle(SmartifyStyle.silver).listRowBackground(SmartifyStyle.surface)
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .navigationTitle("Sensor temperature").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge:.bottom) {
                Button { editing=false;store.save() } label: {
                    Image(systemName:"checkmark").font(.title2.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44)
                }.buttonStyle(.borderedProminent).tint(SmartifyStyle.moon).foregroundStyle(SmartifyStyle.background)
                    .accessibilityLabel("Save temperature").accessibilityIdentifier("temperature-save").disabled(!store.canSave)
                    .padding(.horizontal,20).padding(.vertical,10).background(SmartifyStyle.background)
            }
            .toolbar { ToolbarItemGroup(placement:.keyboard) { Spacer();Button("Done") { editing=false } } }
            .onAppear { if scenePhase == .active { store.enterTemperature() } }
            .onDisappear { store.leave() }
            .onChange(of:scenePhase) { _,phase in
                if phase == .active { store.enterTemperature() }
                else if phase == .background { store.leave() }
            }
    }
    private func temperature(_ celsius:Double,decimals:Bool=true)->String {
        let value=store.fahrenheit ? celsius*9/5+32:celsius
        return String(format:decimals ? "%.1f %@":"%.0f %@",value,store.fahrenheit ? "°F":"°C")
    }
    @ViewBuilder private var reading:some View {
        if let observation=store.telemetry {
            TimelineView(.periodic(from:.now,by:1)) { _ in
                let sample=observation.telemetry
                let age=observation.age(now:ProcessInfo.processInfo.systemUptime)
                if !sample.valid || sample.fault {
                    Label("Can’t read temperature",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                } else {
                    HStack {
                        Label(temperature(Double(sample.centiC)/100),systemImage:"scope")
                        Spacer()
                        Label(age < 1 ? "Just now":"\(Int(age))s ago",systemImage:"clock")
                    }.font(.caption).foregroundStyle(SmartifyStyle.silver)
                        .accessibilityElement(children:.ignore)
                        .accessibilityLabel("Last reading: \(temperature(Double(sample.centiC)/100)), \(Int(age)) seconds ago")
                        .accessibilityIdentifier("temperature-reading")
                }
            }
        }
    }
}

struct TemperatureAlertBanner: View {
    @EnvironmentObject private var temperature: TemperatureStore
    @EnvironmentObject private var notifications: NotificationStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let state = temperature.alertState(now: ProcessInfo.processInfo.systemUptime)
            VStack(spacing: 0) {
                if state != .none {
                    Button(action: notifications.openTemperature) {
                        HStack(spacing: 12) {
                            Image(systemName: state.symbol).font(.title2.weight(.semibold))
                            Text(state.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            if temperature.isTestData {
                                Text("Test data").font(.caption).fixedSize(horizontal: false, vertical: true)
                            }
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20).padding(.vertical, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(state == .unavailable ? Color(red: 0.42, green: 0.26, blue: 0.03) : Color(red: 0.72, green: 0.08, blue: 0.12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label(for: state))
                    .accessibilityHint("Opens sensor temperature settings.")
                    .accessibilityIdentifier(state == .unavailable ? "temperature-signal-lost" : "temperature-alert-banner")
                }
            }
            .onChange(of: scenePhase == .active ? state : nil, initial: true) { _, activeState in
                guard activeState != nil,
                      let transition = temperature.takeAlertTransition(now: ProcessInfo.processInfo.systemUptime),
                      UIAccessibility.isVoiceOverRunning else { return }
                UIAccessibility.post(notification: .announcement, argument: label(for: transition))
            }
        }
    }

    private func label(for state: TemperatureAlertState) -> String {
        temperature.isTestData ? "Test data. \(state.title)" : state.title
    }
}

private extension TemperatureAlertState {
    var title: String {
        switch self {
        case .none: "Sensor alert cleared"
        case .heat: "Heat alert"
        case .alarm: "Sound alarm"
        case .unavailable: "Check sensor"
        }
    }

    var symbol: String {
        switch self {
        case .heat: "thermometer.high"
        case .alarm: "exclamationmark.triangle.fill"
        case .unavailable: "antenna.radiowaves.left.and.right.slash"
        case .none: "thermometer.medium"
        }
    }
}

struct TemperatureNotificationToggle:View {
    @EnvironmentObject private var notifications:NotificationStore
    var body:some View {
        Toggle(isOn:Binding(get:{notifications.temperatureEnabled},set:{ enabled in
            Task { await notifications.setTemperatureEnabled(enabled) }
        })) { Label("Heat alerts",systemImage:"iphone.radiowaves.left.and.right") }
            .disabled(notifications.busy).accessibilityLabel("Heat notifications on iPhone")
            .accessibilityIdentifier("temperature-notifications")
        if notifications.authorization == .denied {
            Button("Allow in iPhone Settings",systemImage:"gear") { openAppSettings() }
        }
    }
}
