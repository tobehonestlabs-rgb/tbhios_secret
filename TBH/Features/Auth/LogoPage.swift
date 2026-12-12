import SwiftUI

/// Splash shown while the session is restored (Android LogoPage + OfflineScreen).
struct LogoPage: View {
    @Environment(\.tbh) private var c
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 216)
            Image("black_app_logo")
                .renderingMode(.template)
                .resizable().scaledToFit()
                .foregroundColor(c.textPrimary)
                .frame(width: 150)
                .scaleEffect(shown ? 1 : 0.82)
                .opacity(shown ? 1 : 0)
            Spacer().frame(height: 200)
            Text("from")
                .font(.outfit(size: 16, weight: .semiBold))
                .foregroundColor(c.isDark ? Color(hex: 0x9A9AA2) : Color(hex: 0x525252))
                .opacity(shown ? 1 : 0)
            Spacer().frame(height: 25)
            Text("TBHLabs")
                .font(.outfit(size: 20, weight: .extraBold))
                .foregroundColor(c.textPrimary)
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(c.background.ignoresSafeArea())
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) { shown = true }
        }
    }
}

struct OfflineScreen: View {
    @ObservedObject private var L = LanguageManager.shared
    @State private var dots = ""
    @State private var pulse = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                Image("tbh_white_color").resizable().scaledToFit().frame(width: 140, height: 140)
                    .opacity(pulse ? 1 : 0.3)
                Spacer().frame(height: 24)
                Text(L.texts.ui.checkInternet)
                    .font(.outfit(size: 26, weight: .bold)).foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Spacer().frame(height: 8)
                Text("Waiting for network\(dots)")
                    .font(.inter(size: 14)).foregroundColor(Color(white: 0.8))
            }
            .padding(.horizontal, 24)
        }
        .forceInterfaceStyle(.dark)
        .onAppear {
            withAnimation(.linear(duration: 1.8).repeatForever(autoreverses: true)) { pulse = true }
        }
        .task {
            var i = 0
            while !Task.isCancelled {
                dots = String(repeating: ".", count: (i % 4))
                i += 1
                try? await Task.sleep(nanoseconds: 400_000_000)
            }
        }
    }
}
