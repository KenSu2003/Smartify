import SwiftUI

struct WelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var arrived = false
    var automatic = false
    let continueToApp: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 28) {
                    ZStack {
                        ForEach(0..<3) { ring in
                            Ellipse()
                                .stroke(SmartifyStyle.silver.opacity(0.22 - Double(ring) * 0.05), lineWidth: 1)
                                .frame(width: 190 + CGFloat(ring) * 36, height: 70 + CGFloat(ring) * 24)
                                .rotationEffect(.degrees(-26))
                                .scaleEffect(arrived || reduceMotion ? 1 : 0.82)
                                .offset(y: 54)
                        }
                        Image("BraceletHero").resizable().scaledToFit()
                            .frame(width: 240, height: 230)
                            .offset(y: arrived || reduceMotion ? 0 : 12)
                    }.frame(height: 240).accessibilityHidden(true)
                    VStack(spacing: 12) {
                        Text("Smartify").font(.largeTitle.weight(.bold))
                        Text("Every alert, within reach.")
                            .font(.title3).foregroundStyle(SmartifyStyle.silver)
                            .multilineTextAlignment(.center)
                    }
                    VStack(spacing: 8) {
                        Text("Developed by").font(.caption).foregroundStyle(SmartifyStyle.silver)
                        Text("Ken · Raul · Tianji").font(.subheadline.weight(.medium))
                            .multilineTextAlignment(.center)
                    }.padding(.top, 12)
                }.padding(.horizontal, 24).padding(.vertical, 28)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height)
            }
        }.background { Atmosphere() }.foregroundStyle(SmartifyStyle.text)
            .safeAreaInset(edge: .bottom) {
                Button(action: continueToApp) {
                    HStack(spacing: 12) {
                        Text(automatic || voiceOverEnabled ? "Continue" : "Get started")
                        Image(systemName: "arrow.right").accessibilityHidden(true)
                    }
                    .font(.body.weight(.medium))
                    .foregroundStyle(SmartifyStyle.moon)
                    .frame(minWidth: 140, minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TextAction()).accessibilityIdentifier("welcome-start")
                .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 16)
            }
            .task {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 1.2)) { arrived = true }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if automatic && !voiceOverEnabled { continueToApp() }
            }
            .interactiveDismissDisabled()
    }
}
