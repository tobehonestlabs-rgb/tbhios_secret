import SwiftUI
import AuthenticationServices
import CryptoKit

/// Sign-in state (Android AuthViewModel in SignInPage.kt).
@MainActor
final class AuthViewModel: ObservableObject {
    @Published var email = ""
    @Published var isLoading = false
    @Published var googleLoading = false
    @Published var appleLoading = false
    private(set) var appleNonce = ""
    @Published var verifying = false
    @Published var errorMessage: String?
    @Published var otpError = false

    private var s: StringTable { LanguageManager.shared.texts.strings }

    func continueWithEmail() {
        let clean = email.trimmingCharacters(in: .whitespacesAndNewlines)
        isLoading = true; errorMessage = nil
        Task {
            do {
                try await Backend.checkEmailAndSendOtp(clean)
                self.email = clean
            } catch {
                self.errorMessage = s.failedToSendOtp
                ToastCenter.shared.show(s.failedToSendOtp, error: true)
            }
            self.isLoading = false
        }
    }

    func resend() {
        Task { _ = try? await Backend.checkEmailAndSendOtp(email) }
        Haptics.tap()
    }

    /// The session observer in AppRouter moves on to sign-up or home once this succeeds.
    func verify(_ code: String) {
        guard !verifying else { return }
        verifying = true; otpError = false
        Task {
            do {
                _ = try await Backend.verifyEmailOtp(email: email, token: code)
                Haptics.success()
            } catch {
                self.otpError = true
                Haptics.error()
                ToastCenter.shared.show(s.invalidOtpCode, error: true)
            }
            self.verifying = false
        }
    }

    /// Sign in with Apple (App Store rule 4.8: an Apple option next to Google).
    /// The raw nonce goes to Supabase, its SHA-256 to Apple, so the token can't be replayed.
    func prepareApple(_ request: ASAuthorizationAppleIDRequest) {
        let raw = (0..<32).map { _ in "0123456789abcdefghijklmnopqrstuvwxyz".randomElement()! }
        appleNonce = String(raw)
        request.requestedScopes = [.email, .fullName]
        request.nonce = SHA256.hash(data: Data(appleNonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func finishApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled {
                ToastCenter.shared.show("Apple sign-in failed", error: true)
            }
        case .success(let auth):
            guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                  let data = cred.identityToken, let token = String(data: data, encoding: .utf8) else {
                ToastCenter.shared.show("Apple sign-in failed", error: true); return
            }
            appleLoading = true
            let nonce = appleNonce
            Task {
                do {
                    try await Backend.signInWithApple(idToken: token, nonce: nonce)
                    Haptics.success()
                } catch {
                    print("[Auth] apple: \(error)")
                    ToastCenter.shared.show("Apple sign-in failed", error: true)
                }
                self.appleLoading = false
            }
        }
    }

    func google() {
        guard !googleLoading else { return }
        googleLoading = true
        Task {
            do {
                try await Backend.signInWithGoogle()
                Haptics.success()
            } catch {
                // Closing the Google sheet is not an error worth showing.
                let ns = error as NSError
                if !(ns.domain == "com.apple.AuthenticationServices.WebAuthenticationSession" && ns.code == 1) {
                    ToastCenter.shared.show("Google sign-in failed", error: true)
                }
            }
            self.googleLoading = false
        }
    }
}

private enum AuthPage: Int { case landing, email, otp }

/// Landing → email → code, sliding sideways like Android's AnimatedContent (320 ms),
/// with an iOS spring instead of a linear tween.
struct AuthScreen: View {
    @StateObject private var vm = AuthViewModel()
    @ObservedObject private var L = LanguageManager.shared
    @State private var page: AuthPage = .landing
    @State private var forward = true
    @State private var showInvalidEmail = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                switch page {
                case .landing:
                    LandingPage(vm: vm, onEmail: { go(.email) })
                        .transition(slide(geo.size.width))
                case .email:
                    EmailPage(vm: vm, onBack: { go(.landing) }, onContinue: submitEmail)
                        .transition(slide(geo.size.width))
                case .otp:
                    OtpPage(vm: vm, onBack: { go(.email) })
                        .transition(slide(geo.size.width))
                }
                TbhDialog(isPresented: $showInvalidEmail) {
                    VStack(spacing: 18) {
                        Text(L.texts.strings.invalidEmailMessage)
                            .font(.inter(size: 14)).multilineTextAlignment(.center)
                            .foregroundColor(Color.primary.opacity(0.7))
                        TbhPrimaryButton(L.texts.strings.ok, height: 44, font: .inter(size: 16, weight: .semiBold)) {
                            showInvalidEmail = false
                        }
                    }
                }
            }
        }
    }

    private func slide(_ w: CGFloat) -> AnyTransition {
        forward
            ? .asymmetric(insertion: .move(edge: .trailing), removal: .offset(x: -w / 3).combined(with: .opacity))
            : .asymmetric(insertion: .offset(x: -w / 3).combined(with: .opacity), removal: .move(edge: .trailing))
    }

    private func go(_ p: AuthPage) {
        forward = p.rawValue > page.rawValue
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { page = p }
        }
    }

    private func submitEmail() {
        let clean = vm.email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.contains("@"), clean.contains(".") else {
            Haptics.warning()
            showInvalidEmail = true
            return
        }
        hideKeyboard()
        vm.continueWithEmail()
        go(.otp)
    }
}

// MARK: - Landing

private struct LandingPage: View {
    @ObservedObject var vm: AuthViewModel
    let onEmail: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @State private var visible = false
    @State private var sheetHeight: CGFloat = 400

    var body: some View {
        let s = L.texts.strings
        ZStack(alignment: .bottom) {
            LightBandBackground(bold: true)
            VStack {
                Spacer()
                Image("tbh_anything")
                    .renderingMode(.template)
                    .resizable().scaledToFit()
                    .foregroundColor(.white)
                    .frame(maxWidth: 260)
                    .scaleEffect(visible ? 1 : 0.9)
                    .opacity(visible ? 1 : 0)
                    .blur(radius: visible ? 0 : 8)
                Spacer()
            }
            .padding(.bottom, sheetHeight * 0.85)

            VStack(spacing: 0) {
                Capsule().fill(Color.white.opacity(0.25)).frame(width: 40, height: 4)
                Spacer().frame(height: 24)
                SignInWithAppleButton(.continue, onRequest: { vm.prepareApple($0) }, onCompletion: { vm.finishApple($0) })
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 54)
                    .clipShape(Capsule())
                    .opacity(vm.appleLoading ? 0.6 : 1)
                    .disabled(vm.appleLoading)
                Spacer().frame(height: 12)
                Button(action: { Haptics.medium(); vm.google() }) {
                    HStack(spacing: 10) {
                        Image("google_ic").resizable().frame(width: 24, height: 24)
                        Text(vm.googleLoading ? s.openingGoogle : s.continueWithGoogle)
                            .font(.inter(size: 20, weight: .semiBold))
                            .foregroundColor(Color(hex: 0x0D0D0D))
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(Capsule().fill(Color.white))
                    .loadingShimmer(vm.googleLoading, highlight: Color(hex: 0x8C92A0))
                    .clipShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .disabled(vm.googleLoading)
                Spacer().frame(height: 12)
                OrDivider(onDark: true)
                Spacer().frame(height: 12)
                Button(action: onEmail) {
                    Text(s.continueWithEmail)
                        .font(.inter(size: 20, weight: .semiBold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity).frame(height: 54)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.55), lineWidth: 1))
                }
                .buttonStyle(PressableStyle())
                Spacer().frame(height: 16)
                TermsText(onDark: true)
            }
            .padding(.horizontal, 28)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .background(
                GeometryReader { g in
                    RoundedCorners(radius: 32, corners: [.topLeft, .topRight])
                        .fill(Color(hex: 0x111114))
                        .overlay(RoundedCorners(radius: 32, corners: [.topLeft, .topRight]).stroke(Color.white.opacity(0.08), lineWidth: 1))
                        .onAppear { sheetHeight = g.size.height }
                }
                .ignoresSafeArea(edges: .bottom)
            )
            .offset(y: visible ? 0 : sheetHeight + 60)
        }
        .forceInterfaceStyle(.dark)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(.spring(response: 0.75, dampingFraction: 0.82)) { visible = true }
            }
        }
    }
}

// MARK: - Email

private struct EmailPage: View {
    @ObservedObject var vm: AuthViewModel
    let onBack: () -> Void
    let onContinue: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @FocusState private var focused: Bool

    var body: some View {
        let s = L.texts.strings
        VStack(spacing: 0) {
            ZStack {
                Text(s.logInOrRegister).font(.inter(size: 20, weight: .semiBold)).foregroundColor(c.textPrimary)
                HStack { TbhBackButton(action: onBack); Spacer() }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)

            VStack(spacing: 0) {
                Spacer().frame(height: 60)
                TextField("", text: $vm.email)
                    .placeholder(when: vm.email.isEmpty) {
                        Text(s.emailAddress).font(.inter(size: 20)).foregroundColor(c.textTertiary)
                    }
                    .font(.inter(size: 16))
                    .foregroundColor(c.textPrimary)
                    .accentColor(TbhPalette.red)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .submitLabel(.continue)
                    .focused($focused)
                    .onSubmit(onContinue)
                    .padding(.horizontal, 16)
                    .frame(height: 60)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(c.surfaceVariant))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(focused ? c.textPrimary.opacity(0.25) : .clear, lineWidth: 1.5))
                    .animation(.easeOut(duration: 0.2), value: focused)
                Spacer()
                TbhPrimaryButton(s.signUpSignIn, height: 72, enabled: !vm.googleLoading, loading: vm.isLoading, action: onContinue)
                Spacer().frame(height: 16)
                if !focused {
                    VStack(spacing: 16) {
                        OrDivider()
                        SignInWithAppleButton(.continue, onRequest: { vm.prepareApple($0) }, onCompletion: { vm.finishApple($0) })
                            .signInWithAppleButtonStyle(c.isDark ? .white : .black)
                            .frame(height: 54)
                            .clipShape(Capsule())
                            .id(c.isDark)
                            .disabled(vm.appleLoading)
                        Button(action: { Haptics.medium(); vm.google() }) {
                            HStack(spacing: 10) {
                                Image("google_ic").resizable().frame(width: 24, height: 24)
                                Text(vm.googleLoading ? s.openingGoogle : s.continueWithGoogle)
                                    .font(.inter(size: 20, weight: .semiBold))
                                    .foregroundColor(c.onPrimaryButton)
                                    .lineLimit(1).minimumScaleFactor(0.75)
                            }
                            .frame(maxWidth: .infinity).frame(height: 54)
                            .background(Capsule().fill(c.primaryButton))
                            .loadingShimmer(vm.googleLoading, highlight: c.onPrimaryButton)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(PressableStyle())
                        TermsText()
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 24)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: focused)
        .background(c.background.ignoresSafeArea())
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { focused = true } }
    }
}

// MARK: - OTP

private struct OtpPage: View {
    @ObservedObject var vm: AuthViewModel
    let onBack: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var otp = ""
    @State private var cooldown = 30
    @State private var showBack = false
    @State private var shake: CGFloat = 0

    var body: some View {
        let s = L.texts.strings
        ZStack {
            VStack(spacing: 0) {
                ZStack {
                    Text(s.checkYourEmail).font(.inter(size: 20, weight: .semiBold)).foregroundColor(c.textPrimary)
                    HStack { TbhBackButton { showBack = true }; Spacer() }
                }
                .padding(.horizontal, 16).padding(.vertical, 6)

                VStack(spacing: 0) {
                    Spacer().frame(height: 48)
                    Text(s.enterTheCode).font(.inter(size: 28, weight: .bold)).foregroundColor(c.textPrimary)
                    Spacer().frame(height: 8)
                    Text(s.weSentCodeTo).font(.inter(size: 15)).foregroundColor(c.textTertiary)
                    Text(vm.email).font(.inter(size: 15, weight: .semiBold)).foregroundColor(c.textPrimary)
                    Spacer().frame(height: 36)
                    OtpCellInput(code: $otp, error: vm.otpError)
                        .modifier(ShakeEffect(animatableData: shake))
                    Spacer().frame(height: 20)
                    HStack(spacing: 0) {
                        if cooldown <= 0 {
                            Text(s.didntGetIt).font(.inter(size: 14)).foregroundColor(c.textTertiary)
                            Button {
                                vm.resend(); cooldown = 30
                            } label: {
                                Text(s.resendCode).font(.inter(size: 14, weight: .semiBold)).underline()
                                    .foregroundColor(c.textPrimary)
                            }
                        } else {
                            Text(fmt(s.resendCodeIn, cooldown)).font(.inter(size: 14)).foregroundColor(c.textTertiary)
                                .monospacedDigit()
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: cooldown <= 0)
                    Spacer()
                    TbhPrimaryButton(s.verify, height: 64, enabled: otp.count == 6, loading: vm.verifying) { vm.verify(otp) }
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 28)
            }
            .background(c.background.ignoresSafeArea())

            TbhDialog(isPresented: $showBack) {
                VStack(spacing: 18) {
                    Text(fmt(s.cancelVerificationMessage, vm.email))
                        .font(.inter(size: 14)).foregroundColor(c.textSecondary).multilineTextAlignment(.center)
                    HStack(spacing: 10) {
                        Button { showBack = false } label: {
                            Text(s.keepGoing).font(.inter(size: 14, weight: .semiBold)).foregroundColor(c.textSecondary)
                                .frame(maxWidth: .infinity).frame(height: 44)
                        }
                        .buttonStyle(PressableStyle())
                        Button { showBack = false; onBack() } label: {
                            Text(s.stop).font(.inter(size: 14, weight: .semiBold)).foregroundColor(.white)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 12).fill(TbhPalette.red))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
        .onChange(of: otp) { v in
            if v.count == 6 { hideKeyboard(); vm.verify(v) }
        }
        .onChange(of: vm.otpError) { err in
            guard err else { return }
            withAnimation(.linear(duration: 0.45)) { shake += 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { otp = "" }
        }
        .task {
            while cooldown > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                cooldown -= 1
            }
        }
        .onChange(of: cooldown) { v in
            if v == 30 {
                Task {
                    while cooldown > 0 && !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 1_000_000_000)
                        cooldown -= 1
                    }
                }
            }
        }
    }
}

/// Six code cells over a hidden text field. The current cell is highlighted; digits pop in.
struct OtpCellInput: View {
    @Binding var code: String
    var error: Bool = false
    var count = 6
    @Environment(\.tbh) private var c
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            TextField("", text: Binding(
                get: { code },
                set: { code = String($0.filter(\.isNumber).prefix(count)) }))
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focused)
                .foregroundColor(.clear)
                .accentColor(.clear)
                .frame(width: 1, height: 1)
                .opacity(0.02)
            HStack(spacing: 8) {
                ForEach(0..<count, id: \.self) { i in
                    let chars = Array(code)
                    let current = i == chars.count && chars.count < count && focused
                    let filled = i < chars.count
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(current ? c.surfaceStrong : c.surfaceVariant)
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(error ? TbhPalette.red : (current ? c.textPrimary : (filled ? c.border : .clear)),
                                    lineWidth: current ? 2 : 1)
                        if filled {
                            Text(String(chars[i]))
                                .font(.inter(size: 22, weight: .bold))
                                .foregroundColor(c.textPrimary)
                                .transition(.scale(scale: 0.4).combined(with: .opacity))
                        }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .scaleEffect(current ? 1.05 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: code)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: focused)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
        }
        .onChange(of: code) { _ in Haptics.select() }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { focused = true } }
    }
}

struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 6), y: 0))
    }
}

// MARK: - Terms

struct TermsText: View {
    var onDark = false
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @Environment(\.openURL) private var openURL

    var body: some View {
        let s = L.texts.strings
        let muted = onDark ? Color.white.opacity(0.6) : c.textTertiary
        let link = onDark ? Color.white : c.textSecondary
        (Text(s.byContinuing).foregroundColor(muted)
         + Text(s.termsOfService).fontWeight(.semibold).underline().foregroundColor(link)
         + Text(s.and).foregroundColor(muted)
         + Text(s.privacyPolicy).fontWeight(.semibold).underline().foregroundColor(link)
         + Text(".").foregroundColor(muted))
            .font(.inter(size: 12))
            .multilineTextAlignment(.center)
            .onTapGesture { if let u = URL(string: "https://tbht.link/legal") { openURL(u) } }
    }
}

// MARK: - Helpers

extension View {
    func placeholder<P: View>(when show: Bool, alignment: Alignment = .leading, @ViewBuilder _ p: () -> P) -> some View {
        ZStack(alignment: alignment) {
            p().opacity(show ? 1 : 0).allowsHitTesting(false)
            self
        }
    }
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
