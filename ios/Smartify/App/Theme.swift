import SwiftUI

enum SmartifyStyle {
    static let background = Color(red: 12/255, green: 14/255, blue: 18/255)
    static let surface = Color(red: 27/255, green: 30/255, blue: 36/255)
    static let text = Color(red: 240/255, green: 243/255, blue: 250/255)
    static let silver = Color(red: 183/255, green: 191/255, blue: 205/255)
    static let moon = Color(red: 223/255, green: 232/255, blue: 247/255)
}

struct Atmosphere: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        TimelineView(.animation(minimumInterval: 1/12, paused: reduceMotion || scenePhase != .active)) { context in
            GeometryReader { proxy in
                let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                let drift = sin(t / 12) * 24
                let hour = Calendar.current.component(.hour, from: context.date)
                ZStack {
                    SmartifyStyle.background
                    Ellipse().fill(SmartifyStyle.silver.opacity(hour < 7 || hour > 19 ? 0.07 : 0.12))
                        .frame(width: proxy.size.width * 1.8, height: 240).blur(radius: 65)
                        .rotationEffect(.degrees(-35)).offset(x: -105 + drift, y: -155)
                    Ellipse().stroke(SmartifyStyle.moon.opacity(0.075), lineWidth: 30)
                        .frame(width: proxy.size.width * 1.8, height: 380).blur(radius: 36)
                        .rotationEffect(.degrees(-28)).offset(x: 130 - drift, y: 150)
                }
            }
        }.ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct TextAction: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(SmartifyStyle.moon)
            .opacity(enabled ? (configuration.isPressed ? 0.55 : 1) : 0.35)
    }
}

struct SimulationLabel: View {
    var body: some View {
        Label("Demo mode", systemImage: "testtube.2")
            .font(.caption.weight(.medium)).foregroundStyle(SmartifyStyle.silver)
            .padding(.vertical, 6).frame(maxWidth: .infinity)
            .background(SmartifyStyle.background)
            .accessibilityIdentifier("simulation-label")
    }
}

struct FeatureLabel: View {
    let title: String
    let systemImage: String
    init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(SmartifyStyle.moon)
                .frame(width: 30, height: 30)
                .background(SmartifyStyle.silver.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
            Text(title).fixedSize(horizontal: false, vertical: true)
        }.padding(.vertical, 3)
    }
}
