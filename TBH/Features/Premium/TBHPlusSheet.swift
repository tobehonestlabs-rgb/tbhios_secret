import SwiftUI
import StoreKit

/// TBH Plus paywall (Android TBHProSheet): breathing light, holographic title, locked hint teaser,
/// three promises, live App Store price, shimmering unlock button. Close appears after 2 s.
struct TBHPlusSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = StoreKitManager.shared
    @ObservedObject private var L = LanguageManager.shared
    @State private var showClose = false
    @State private var appeared = false

    private var product: Product? { store.weeklyProduct ?? store.monthlyProduct ?? store.products.first }

    private var period: String {
        let s = L.texts.strings
        guard let unit = product?.subscription?.subscriptionPeriod.unit else { return "" }
        switch unit {
        case .week, .day: return s.pricePerWeek
        case .month: return s.pricePerMonth
        case .year: return s.pricePerYear
        @unknown default: return ""
        }
    }

    var body: some View {
        let t = L.texts.paywall
        let ui = L.texts.ui
        ZStack(alignment: .top) {
            GlowBackground().ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        Button { Haptics.soft(); dismiss() } label: {
                            Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundColor(.white.opacity(0.7))
                                .frame(width: 34, height: 34).background(Circle().fill(Color.white.opacity(0.1)))
                        }
                        .opacity(showClose ? 1 : 0)
                        .disabled(!showClose)
                        .animation(.easeOut(duration: 0.5), value: showClose)
                    }
                    .padding(.top, 12)

                    HolographicText(text: "TBH Plus", size: 46)
                        .scaleEffect(appeared ? 1 : 0.8).opacity(appeared ? 1 : 0)
                    Text(t.headline).font(.outfit(size: 24, weight: .extraBold)).foregroundColor(.white)
                        .multilineTextAlignment(.center).padding(.top, 10)
                        .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 12)

                    LockedHintTeaser(title: t.teaserTitle).padding(.top, 22)
                        .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 20)

                    VStack(spacing: 0) {
                        benefit(t.hintsTitle, 0); divider
                        benefit(t.chatsTitle, 1); divider
                        benefit(t.cardsTitle, 2)
                    }
                    .padding(.horizontal, 6).padding(.top, 26)

                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text(product?.displayPrice ?? "…").font(.outfit(size: 30, weight: .black)).foregroundColor(.white)
                        if !period.isEmpty { Text(period).font(.outfit(size: 15)).foregroundColor(.white.opacity(0.7)) }
                    }
                    .padding(.top, 24)
                    Text(t.cancelAnytime).font(.outfit(size: 12)).foregroundColor(.white.opacity(0.55)).multilineTextAlignment(.center)

                    ShimmerUnlockButton(label: store.isProActive ? ui.proActive : t.unlock, loading: store.isPurchasing) { buy() }
                        .padding(.top, 16)

                    Button(ui.havePromoCode) { Haptics.soft(); store.presentCodeRedemptionSheet() }
                        .font(.outfit(size: 14, weight: .semiBold)).foregroundColor(.white.opacity(0.8))
                        .frame(minHeight: 44)
                        .padding(.top, 8)

                    HStack(spacing: 0) {
                        Button(ui.restorePurchases) { restore() }
                        Text("  ·  ").foregroundColor(.white.opacity(0.3))
                        Button(L.texts.strings.termsOfService) {
                            if let u = URL(string: "https://tbht.link/legal") { UIApplication.shared.open(u) }
                        }
                    }
                    .font(.outfit(size: 12)).foregroundColor(.white.opacity(0.5))
                    .padding(.top, 4).padding(.bottom, 30)
                }
                .padding(.horizontal, 24)
            }
        }
        .preferredColorScheme(.dark)
        // A redeemed code turns Pro on outside of buy(): close the sheet then too.
        .onChange(of: store.isProActive) { active in
            guard active, !store.isPurchasing else { return }
            ProfileStore.shared.update { $0.active_subscription = true }
            ToastCenter.shared.show(ui.welcomePro)
            dismiss()
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.75).delay(0.05)) { appeared = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { showClose = true }
            if store.products.isEmpty { Task { await store.loadProducts() } }
        }
    }

    private var divider: some View { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }

    private func benefit(_ title: String, _ i: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundColor(.white)
                .frame(width: 24, height: 24).background(Circle().fill(Color.white.opacity(0.1)))
            Text(title).font(.outfit(size: 17, weight: .semiBold)).foregroundColor(.white)
            Spacer()
        }
        .padding(.vertical, 14)
        .opacity(appeared ? 1 : 0).offset(x: appeared ? 0 : -16)
        .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.15 + Double(i) * 0.07), value: appeared)
    }

    private func buy() {
        let ui = L.texts.ui
        if store.isProActive { ToastCenter.shared.show(ui.proAlreadyActive); return }
        guard let product else { ToastCenter.shared.show(ui.planNotFound, error: true); return }
        Haptics.medium()
        Task {
            do {
                if try await store.purchase(product: product) {
                    Haptics.success()
                    ProfileStore.shared.update { $0.active_subscription = true }
                    ToastCenter.shared.show(ui.welcomePro)
                    dismiss()
                }
            } catch {
                ToastCenter.shared.show(error.localizedDescription, error: true)
            }
        }
    }

    private func restore() {
        let ui = L.texts.ui
        ToastCenter.shared.show(ui.checkingSubscriptions)
        Task {
            await store.restorePurchases()
            if store.isProActive {
                ProfileStore.shared.update { $0.active_subscription = true }
                ToastCenter.shared.show(ui.subscriptionRestored); dismiss()
            } else {
                ToastCenter.shared.show(store.errorMessage ?? ui.noActiveSubscription, error: store.errorMessage != nil)
            }
        }
    }
}

/// One soft white glow drifting behind the title.
private struct GlowBackground: View {
    @State private var drift = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack {
                Color(hex: 0x060607)
                RadialGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.03), .clear],
                               center: .center, startRadius: 0, endRadius: w * (drift ? 0.95 : 0.85))
                    .frame(width: w * 2, height: w * 2)
                    .position(x: w * (drift ? 0.62 : 0.38), y: g.size.height * 0.06)
            }
        }
        .onAppear {
            if !UIAccessibility.isReduceMotionEnabled {
                withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
            }
        }
    }
}

/// Grey metallic text with an orange → white → blue foil sweep every 2.4 s.
struct HolographicText: View {
    let text: String
    let size: CGFloat
    @State private var sweep: CGFloat = -1

    var body: some View {
        let base = Color(hex: 0xD2D5DC)
        Text(text).font(.outfit(size: size, weight: .black)).kerning(-1)
            .foregroundColor(base)
            .overlay(
                LinearGradient(colors: [base, Color(hex: 0xFF8C27), Color(hex: 0xFF8C27), Color(hex: 0xFDFCFB),
                                        Color(hex: 0x6FBCFB), Color(hex: 0x171BFF), base],
                               startPoint: UnitPoint(x: sweep - 0.4, y: -0.3), endPoint: UnitPoint(x: sweep + 0.4, y: 1.3))
                    .mask(Text(text).font(.outfit(size: size, weight: .black)).kerning(-1))
            )
            .shadow(color: .black.opacity(0.5), radius: 3, y: 3)
            .onAppear { loop() }
    }

    private func loop() {
        sweep = -1
        withAnimation(.easeInOut(duration: 0.8)) { sweep = 2 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { loop() }
    }
}

/// What a free user is missing: real insight rows with the values blurred out.
private struct LockedHintTeaser: View {
    let title: String
    @ObservedObject private var L = LanguageManager.shared
    var body: some View {
        let s = L.texts.strings
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased()).font(.outfit(size: 11, weight: .bold)).kerning(1).foregroundColor(.white.opacity(0.5))
                .padding(.top, 10).padding(.bottom, 6)
            let rows = [(s.location, "Cocody, Abidjan"), (s.device, "iPhone 15 Pro"), (s.senderUsername, "M · K · R")]
            ForEach(rows.indices, id: \.self) { i in
                let (label, value) = rows[i]
                HStack {
                    Text(label).font(.outfit(size: 14)).foregroundColor(.white.opacity(0.55)).frame(width: 136, alignment: .leading)
                    Text(value).font(.outfit(size: 15, weight: .semiBold)).foregroundColor(.white).blur(radius: 6)
                    Spacer()
                    Image(systemName: "lock.fill").font(.system(size: 11)).foregroundColor(.white.opacity(0.4))
                }
                .padding(.vertical, 8)
            }
            Spacer().frame(height: 6)
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}

/// White pill with a specular sweep.
private struct ShimmerUnlockButton: View {
    let label: String
    let loading: Bool
    let action: () -> Void
    @State private var x: CGFloat = -1.5

    var body: some View {
        Button(action: action) {
            ZStack {
                Capsule().fill(Color.white)
                GeometryReader { g in
                    LinearGradient(colors: [.white.opacity(0), Color(hex: 0xE5E5EA).opacity(0.8), .white.opacity(0.98),
                                            Color(hex: 0xD1D1D6).opacity(0.8), .white.opacity(0)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                        .frame(width: g.size.width * 0.7)
                        .offset(x: x * g.size.width)
                }
                .clipShape(Capsule())
                if loading { ProgressView().tint(.black) }
                else { Text(label).font(.outfit(size: 17, weight: .bold)).foregroundColor(.black) }
            }
            .frame(height: 56)
        }
        .buttonStyle(PressableStyle(scale: 0.96))
        .disabled(loading)
        .onAppear { withAnimation(.linear(duration: 2).repeatForever(autoreverses: false)) { x = 2.5 } }
    }
}
