import SwiftUI

struct WelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var arrived = false
    var automatic = false
    let continueToApp: () -> Void

    private let ink = Color.black
    private let ivory = Color(red: 244/255, green: 241/255, blue: 232/255)

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    Button(action: continueToApp) {
                        Image("WelcomeMascotBlack")
                            .resizable().scaledToFit()
                            .frame(maxWidth: min(geometry.size.width - 48, 330))
                            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Continue")
                    .accessibilityHint("Open Smartify")
                    .accessibilityIdentifier("welcome-start")
                    VStack(spacing: 5) {
                        ForEach(["Ken Su", "Raul Ng Tang", "Tianji Li"], id: \.self) { name in
                            Text(name).font(.subheadline.weight(.medium))
                        }
                    }.multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 24).padding(.vertical, 24)
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height)
                .opacity(arrived || reduceMotion ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: arrived)
            }
        }
        .background(ink.ignoresSafeArea()).foregroundStyle(ivory)
        .task { arrived = true }
        .contentShape(Rectangle())
        .onTapGesture { if automatic && !voiceOverEnabled { continueToApp() } }
        .interactiveDismissDisabled()
    }
}
