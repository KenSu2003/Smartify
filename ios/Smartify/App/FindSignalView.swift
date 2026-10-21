import SwiftUI

private enum SignalScenario: String, CaseIterable, Identifiable {
    case approach = "Approach", away = "Move away", interruption = "Signal loss"
    var id: Self { self }
    func reading(at progress: Double) -> Int? {
        switch self {
        case .approach: return Int((-86 + progress * 42).rounded())
        case .away: return Int((-44 - progress * 42).rounded())
        case .interruption:
            if (0.35..<0.72).contains(progress) { return nil }
            return progress < 0.35 ? -64 : -60
        }
    }
    func trend(at progress: Double) -> String {
        guard reading(at: progress) != nil else { return "Signal lost" }
        switch self {
        case .approach: return "Signal stronger"
        case .away: return "Signal weaker"
        case .interruption: return progress < 0.35 ? "Steady signal" : "Signal restored"
        }
    }
}

private enum SignalSource: String, CaseIterable, Identifiable {
    case doorbell = "Doorbell", sound = "Sound alert", fire = "Fire alarm"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .doorbell: "bell"
        case .sound: "waveform"
        case .fire: "smoke"
        }
    }
}

struct FindSignalView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var source: SignalSource = .doorbell
    @State private var scenario: SignalScenario = .approach
    @State private var progress = 0.0
    @State private var playing = true
    private var reading: Int? { scenario.reading(at: progress) }
    private var strength: Double { reading.map { min(1, max(0, Double($0 + 90) / 50)) } ?? 0 }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    Label("Simulated signal", systemImage: "testtube.2")
                        .font(.subheadline.weight(.medium)).foregroundStyle(SmartifyStyle.silver)
                    Picker("Source", selection: $source) {
                        ForEach(SignalSource.allCases) { item in Text(item.rawValue).tag(item) }
                    }.pickerStyle(.menu).accessibilityIdentifier("signal-source").frame(minHeight: 44)
                }
                VStack(spacing: 18) {
                    SignalDial(strength: strength, symbol: source.symbol, lost: reading == nil)
                        .frame(width: typeSize.isAccessibilitySize ? 170 : 210, height: typeSize.isAccessibilitySize ? 170 : 210)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: reading)
                        .accessibilityHidden(true)
                    Text(scenario.trend(at: progress)).font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center).accessibilityIdentifier("signal-trend")
                    Text(reading.map { "\($0) dBm" } ?? "—")
                        .font(.title3).monospacedDigit().foregroundStyle(SmartifyStyle.silver)
                        .accessibilityIdentifier("signal-reading")
                }
                VStack(alignment: .leading, spacing: 16) {
                    Text("Scenario").font(.headline)
                    if typeSize.isAccessibilitySize {
                        scenarioPicker.pickerStyle(.menu)
                    } else {
                        scenarioPicker.pickerStyle(.segmented)
                    }
                    Slider(value: $progress, in: 0...1) { editing in
                        if editing { playing = false }
                    }.accessibilityLabel("Playback position").accessibilityIdentifier("signal-timeline")
                    Button {
                        if progress >= 1 { progress = 0 }
                        playing.toggle()
                    } label: {
                        Label(playing ? "Pause" : (progress >= 1 ? "Play again" : "Play"),
                              systemImage: playing ? "pause.fill" : "play.fill")
                            .font(.body.weight(.medium)).frame(minWidth:140,minHeight:48).contentShape(Rectangle())
                    }.buttonStyle(TextAction()).frame(maxWidth:.infinity).accessibilityIdentifier("signal-playback")
                        .accessibilityValue(playing ? "Playing" : "Paused")
                }
                Text("Sample data. Playback controls the signal.")
                    .font(.footnote).foregroundStyle(SmartifyStyle.silver).multilineTextAlignment(.center)
            }.padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 28)
        }.background { Atmosphere() }.foregroundStyle(SmartifyStyle.text)
            .navigationTitle("Find signal").navigationBarTitleDisplayMode(.inline)
            .onChange(of: scenario) { _, _ in restart() }
            .onChange(of: source) { _, _ in restart() }
            .onChange(of: scenePhase) { _, phase in if phase != .active { playing = false } }
            .onDisappear { playing = false }
            .task(id: playing) {
                guard playing else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                    guard !Task.isCancelled, playing, scenePhase == .active else { return }
                    progress = min(1, progress + 0.008)
                    if progress >= 1 { playing = false; return }
                }
            }
    }
    private var scenarioPicker: some View {
        Picker("Scenario", selection: $scenario) {
            ForEach(SignalScenario.allCases) { item in Text(item.rawValue).tag(item) }
        }.accessibilityIdentifier("signal-scenario").frame(minHeight: 44)
    }
    private func restart() {
        progress = 0
        playing = true
    }
}

private struct SignalDial: View {
    let strength: Double
    let symbol: String
    let lost: Bool
    var body: some View {
        GeometryReader { geometry in
            let radius = geometry.size.width / 2
            ZStack {
                Circle().stroke(SmartifyStyle.silver.opacity(0.12), lineWidth: 1).padding(18)
                ForEach(0..<48, id: \.self) { tick in
                    Capsule()
                        .fill(tick < Int(strength * 48) ? SmartifyStyle.moon : SmartifyStyle.silver.opacity(0.18))
                        .frame(width: 3, height: tick.isMultiple(of: 4) ? 14 : 8)
                        .offset(y: -radius + 10)
                        .rotationEffect(.degrees(Double(tick) * 7.5))
                }
                Image(systemName: lost ? "antenna.radiowaves.left.and.right.slash" : symbol)
                    .font(.largeTitle.weight(.light)).foregroundStyle(SmartifyStyle.moon)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
