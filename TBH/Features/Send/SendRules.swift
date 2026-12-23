import SwiftUI

/// The rules every sender accepts before the send page opens (App Store guideline 1.2,
/// child safety standards). Asked again after each app update and after a sign-out.
enum SendRules {
    static let standardsUrl = "https://tbht.link/safety"
    static let reportEmail = "tobehonestlabs@gmail.com"

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    static var isAccepted: Bool { LocalUserStore.acceptedRulesVersion == appVersion }
    static func accept() { LocalUserStore.acceptedRulesVersion = appVersion }

    @MainActor static func openStandards() {
        if let u = URL(string: standardsUrl) { UIApplication.shared.open(u) }
    }

    /// Opens a pre-filled report e-mail. Without a mail app, copies the address instead.
    @MainActor static func reportContent() {
        let t = SendRulesStrings.get(LanguageManager.shared.language)
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = reportEmail
        parts.queryItems = [URLQueryItem(name: "subject", value: t.reportSubject),
                            URLQueryItem(name: "body", value: t.reportBody)]
        guard let url = parts.url else { return }
        UIApplication.shared.open(url, options: [:]) { opened in
            guard !opened else { return }
            Task { @MainActor in
                UIPasteboard.general.string = reportEmail
                ToastCenter.shared.show(fmt(t.emailCopied, reportEmail), seconds: 4)
            }
        }
    }
}

/// Rules copy. Other languages fall back to English.
struct SendRulesStrings {
    let title, intro, childSafety, harassment, threats, nudity, sanction: String
    let standards, report, accept: String
    let reportSubject, reportBody, emailCopied: String

    static func get(_ lang: AppLanguage) -> SendRulesStrings {
        switch lang {
        case .french: return .init(
            title: "Avant d'envoyer",
            intro: "Anonyme ne veut pas dire sans règles. Tolérance zéro, c'est strictement interdit :",
            childSafety: "Tout contenu d'abus sexuel ou d'exploitation sexuelle de mineurs",
            harassment: "Le harcèlement et l'intimidation",
            threats: "Les menaces et l'incitation à la violence",
            nudity: "La nudité et le contenu sexuel",
            sanction: "Les comptes concernés sont supprimés et signalés.",
            standards: "Normes de sécurité des enfants",
            report: "Signaler un contenu",
            accept: "J'accepte et je continue",
            reportSubject: "URGENT : signalement de contenu TBH",
            reportBody: "Décris le contenu à signaler (pseudo ou lien concerné, date, ce qui s'est passé) :\n\n",
            emailCopied: "Adresse copiée : %@")
        default: return .init(
            title: "Before you send",
            intro: "Anonymous doesn't mean no rules. Zero tolerance, strictly forbidden:",
            childSafety: "Any child sexual abuse or exploitation content",
            harassment: "Harassment and bullying",
            threats: "Threats and incitement to violence",
            nudity: "Nudity and sexual content",
            sanction: "Accounts involved are deleted and reported.",
            standards: "Child safety standards",
            report: "Report content",
            accept: "I agree, continue",
            reportSubject: "URGENT: TBH content report",
            reportBody: "Describe the content to report (username or link involved, date, what happened):\n\n",
            emailCopied: "Address copied: %@")
        }
    }
}

/// Shows the rules first, then the send page once they are accepted.
struct SendGateScreen: View {
    let slug: String
    @EnvironmentObject private var router: AppRouter
    @State private var accepted = SendRules.isAccepted

    var body: some View {
        ZStack {
            if accepted {
                SendMessageScreen(slug: slug).transition(.opacity)
            } else {
                SendRulesScreen(
                    onAccept: {
                        SendRules.accept()
                        Haptics.success()
                        withAnimation(.easeInOut(duration: 0.3)) { accepted = true }
                    },
                    onCancel: { router.pop() })
                    .transition(.opacity)
            }
        }
    }
}

private struct SendRulesScreen: View {
    let onAccept: () -> Void
    let onCancel: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @State private var appeared = false

    private let gradient = TbhPalette.sending

    var body: some View {
        let t = SendRulesStrings.get(L.language)
        ZStack {
            LinearGradient(colors: gradient, startPoint: .topTrailing, endPoint: .bottomLeading)
                .blur(radius: 20).scaleEffect(1.1).ignoresSafeArea()
            Color.black.opacity(0.45).ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Image(systemName: "exclamationmark.shield.fill")
                            .font(.system(size: 30, weight: .semibold)).foregroundColor(.white)
                            .frame(width: 68, height: 68)
                            .background(Circle().fill(Color.white.opacity(0.15)))
                            .accessibilityHidden(true)

                        Text(t.title).font(.inter(size: 26, weight: .bold)).foregroundColor(.white)
                            .multilineTextAlignment(.center).padding(.top, 16)
                            .accessibilityAddTraits(.isHeader)
                        Text(t.intro).font(.inter(size: 15)).foregroundColor(.white.opacity(0.8))
                            .multilineTextAlignment(.center).lineSpacing(3).padding(.top, 8)

                        VStack(alignment: .leading, spacing: 16) {
                            rule("exclamationmark.shield.fill", t.childSafety, strong: true)
                            rule("hand.raised.fill", t.harassment)
                            rule("exclamationmark.triangle.fill", t.threats)
                            rule("eye.slash.fill", t.nudity)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white.opacity(0.10)))
                        .padding(.top, 20)

                        Text(t.sanction).font(.inter(size: 14, weight: .semiBold)).foregroundColor(.white)
                            .multilineTextAlignment(.center).lineSpacing(3).padding(.top, 18)

                        VStack(spacing: 2) {
                            link("doc.text", t.standards) { SendRules.openStandards() }
                            link("flag", t.report) { SendRules.reportContent() }
                        }
                        .padding(.top, 10)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 28).padding(.bottom, 16)
                }

                Button(action: onAccept) {
                    Text(t.accept).font(.inter(size: 17, weight: .bold)).foregroundColor(.black)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity).frame(height: 58)
                        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white))
                }
                .buttonStyle(PressableStyle())
                Button(action: onCancel) {
                    Text(L.texts.strings.cancel).font(.inter(size: 15)).foregroundColor(.white.opacity(0.7)).padding(8)
                }
                .padding(.top, 8).padding(.bottom, 16)
            }
            .padding(.horizontal, 24)
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 20)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82).delay(0.05)) { appeared = true }
        }
    }

    private func rule(_ icon: String, _ text: String, strong: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.14)))
                .accessibilityHidden(true)
            Text(text).font(.inter(size: 15, weight: strong ? .bold : .medium)).foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func link(_ icon: String, _ text: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                Text(text).font(.inter(size: 14, weight: .medium)).underline()
            }
            .foregroundColor(.white.opacity(0.85))
            .padding(.horizontal, 12).frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}
