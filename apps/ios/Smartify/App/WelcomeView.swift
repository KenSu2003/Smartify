import SwiftUI

struct WelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var arrived = false
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = 40
    var automatic = false
    let continueToApp: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 56) {
                    Text("Smartify")
                        .font(.system(size: titleSize, weight: .semibold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.vertical, 48)
                        .opacity(arrived || reduceMotion ? 1 : 0.5)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.9), value: arrived)
                    VStack(spacing: 8) {
                        Text("Developed by").font(.caption).foregroundStyle(SmartifyStyle.silver)
                        ForEach(["Tianji Li", "Ken Su", "Raul Ng Tang"], id: \.self) { name in
                            Text(name).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                        }
                    }
                    .opacity(arrived || reduceMotion ? 1 : 0.35)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.5).delay(0.35), value: arrived)
                }.padding(.horizontal, 24).padding(.vertical, 32)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height)
            }
        }.background { ZStack { Atmosphere(); WelcomeGalaxy() } }.foregroundStyle(SmartifyStyle.text)
            .safeAreaInset(edge: .bottom) {
                Button(action: continueToApp) {
                    HStack(spacing: 12) {
                        Text("Continue")
                        Image(systemName: "arrow.right").accessibilityHidden(true)
                    }.font(.body.weight(.medium))
                        .frame(minWidth: 140, minHeight: 48)
                        .contentShape(Rectangle())
                }.buttonStyle(TextAction()).accessibilityLabel("Continue")
                    .accessibilityIdentifier("welcome-start")
                    .padding(.bottom, 16)
            }
            .task { arrived = true }
            .contentShape(Rectangle())
            .onTapGesture { if automatic && !voiceOverEnabled { continueToApp() } }
            .interactiveDismissDisabled()
    }
}

private struct WelcomeGalaxy: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var started = Date()

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || scenePhase != .active)) { timeline in
            Canvas { context, size in
                let radius = min(size.width * 0.75, 380)
                context.translateBy(x: size.width * 0.5, y: size.height * 0.26)
                context.rotate(by: .degrees(-24))
                context.scaleBy(x: 1, y: 0.44)
                let elapsed = reduceMotion ? 0 : timeline.date.timeIntervalSince(started)
                context.rotate(by: .degrees(elapsed * 9))
                if let galaxy = context.resolveSymbol(id: "galaxy") {
                    context.scaleBy(x: radius / 300, y: radius / 300)
                    context.draw(galaxy, at: .zero)
                }
            } symbols: {
                Canvas { context, _ in
                    let core = Path(ellipseIn: CGRect(x: 20, y: 20, width: 560, height: 560))
                    context.fill(core, with: .radialGradient(
                        Gradient(stops: [
                            .init(color: SmartifyStyle.moon.opacity(0.38), location: 0),
                            .init(color: SmartifyStyle.silver.opacity(0.13), location: 0.22),
                            .init(color: .clear, location: 1)
                        ]), center: CGPoint(x: 300, y: 300), startRadius: 0, endRadius: 280))
                    for index in 0..<420 {
                        let n = (Double(index) + 0.5) / 420
                        let radius = sqrt(n) * 275
                        let angle = Double(index % 3) * .pi * 2 / 3 + n * 6 + sin(Double(index) * 13.37) * 0.28
                        let pointRadius = index % 11 == 0 ? 1.8 : 0.8
                        let point = CGRect(x: 300 + cos(angle) * radius - pointRadius,
                                           y: 300 + sin(angle) * radius - pointRadius,
                                           width: pointRadius * 2, height: pointRadius * 2)
                        context.fill(Path(ellipseIn: point), with: .color(SmartifyStyle.moon.opacity(0.14 + (1 - n) * 0.45)))
                    }
                }.frame(width: 600, height: 600).tag("galaxy")
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
