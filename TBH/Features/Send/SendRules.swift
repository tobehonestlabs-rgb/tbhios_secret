import SwiftUI

/// The rules every sender accepts before the send page opens (App Store guideline 1.2,
/// child safety standards). Shown every time a send link is opened, like Android.
enum SendRules {
    static let standardsUrl = "https://tbht.link/safety"
    static let reportEmail = "tobehonestlabs@gmail.com"

    @MainActor static func openStandards() {
        if let u = URL(string: standardsUrl) { UIApplication.shared.open(u) }
    }

    /// Opens a pre-filled report e-mail. Without a mail app, copies the address instead.
    @MainActor static func reportContent() {
        let t = ReportEmailStrings.get(LanguageManager.shared.language)
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = reportEmail
        parts.queryItems = [URLQueryItem(name: "subject", value: t.subject),
                            URLQueryItem(name: "body", value: t.body)]
        guard let url = parts.url else { return }
        UIApplication.shared.open(url, options: [:]) { opened in
            guard !opened else { return }
            Task { @MainActor in
                UIPasteboard.general.string = reportEmail
                ToastCenter.shared.show(fmt(t.copied, reportEmail), seconds: 4)
            }
        }
    }
}

/// Rules copy, same texts as Android (SafetyRulesText.kt).
struct SendRulesStrings {
    let title, intro, childTitle, childBody, harassment, threats, nudity, consequence: String
    let accept, standards, report: String

    static func get(_ lang: AppLanguage) -> SendRulesStrings {
        switch lang {
        case .french: return .init(
            title: "Les limites à ne jamais franchir",
            intro: "Anonyme ne veut pas dire que tout est permis. En continuant, tu acceptes ces règles.",
            childTitle: "Tolérance zéro pour les abus sexuels sur des enfants",
            childBody: "Tout contenu ou comportement d'abus sexuel, d'exploitation sexuelle ou de mise en danger d'enfants (CSAE) est strictement interdit, y compris demander des messages ou des photos à caractère sexuel à un mineur.",
            harassment: "Pas de harcèlement, d'intimidation ni de haine",
            threats: "Pas de menaces, de chantage ni d'appel à la violence",
            nudity: "Pas de nudité ni de contenu sexuel",
            consequence: "Les comptes qui enfreignent ces règles sont supprimés et signalés. Les abus sexuels sur des enfants sont signalés aux autorités.",
            accept: "J'accepte et je continue",
            standards: "Normes de sécurité des enfants",
            report: "Signaler un contenu")
        case .spanish: return .init(
            title: "Límites que nunca se cruzan",
            intro: "Anónimo no significa que todo valga. Al continuar, aceptas estas reglas.",
            childTitle: "Tolerancia cero con el abuso sexual infantil",
            childBody: "Está estrictamente prohibido todo contenido o comportamiento de abuso sexual, explotación sexual o puesta en peligro de menores (CSAE), incluido pedir mensajes o fotos sexuales a un menor.",
            harassment: "Nada de acoso, intimidación ni odio",
            threats: "Nada de amenazas, chantaje ni incitación a la violencia",
            nudity: "Nada de desnudez ni contenido sexual",
            consequence: "Las cuentas que incumplen estas reglas se eliminan y se denuncian. El abuso sexual infantil se denuncia a las autoridades.",
            accept: "Acepto y continúo",
            standards: "Normas de seguridad infantil",
            report: "Denunciar contenido")
        case .portuguese: return .init(
            title: "Limites que nunca se cruzam",
            intro: "Anônimo não quer dizer que vale tudo. Ao continuar, você aceita estas regras.",
            childTitle: "Tolerância zero com o abuso sexual infantil",
            childBody: "É estritamente proibido qualquer conteúdo ou comportamento de abuso sexual, exploração sexual ou que coloque crianças em perigo (CSAE), inclusive pedir mensagens ou fotos sexuais a um menor.",
            harassment: "Nada de assédio, intimidação ou ódio",
            threats: "Nada de ameaças, chantagem ou incitação à violência",
            nudity: "Nada de nudez ou conteúdo sexual",
            consequence: "Contas que violam estas regras são excluídas e denunciadas. O abuso sexual infantil é denunciado às autoridades.",
            accept: "Aceito e continuo",
            standards: "Normas de segurança infantil",
            report: "Denunciar conteúdo")
        case .german: return .init(
            title: "Grenzen, die du nie überschreitest",
            intro: "Anonym heißt nicht, dass alles erlaubt ist. Wenn du fortfährst, akzeptierst du diese Regeln.",
            childTitle: "Null Toleranz bei sexuellem Kindesmissbrauch",
            childBody: "Inhalte oder Verhalten, die Kinder sexuell missbrauchen, ausbeuten oder gefährden (CSAE), sind streng verboten. Das gilt auch, wenn du Minderjährige um sexuelle Nachrichten oder Fotos bittest.",
            harassment: "Keine Belästigung, kein Mobbing, kein Hass",
            threats: "Keine Drohungen, keine Erpressung, kein Aufruf zu Gewalt",
            nudity: "Keine Nacktheit und keine sexuellen Inhalte",
            consequence: "Konten, die gegen diese Regeln verstoßen, werden gelöscht und gemeldet. Sexueller Kindesmissbrauch wird den Behörden gemeldet.",
            accept: "Akzeptieren und weiter",
            standards: "Standards zum Schutz von Kindern",
            report: "Inhalt melden")
        case .polish: return .init(
            title: "Granice, których nie przekraczasz",
            intro: "Anonimowo nie znaczy, że wszystko wolno. Kontynuując, akceptujesz te zasady.",
            childTitle: "Zero tolerancji dla seksualnego wykorzystywania dzieci",
            childBody: "Wszelkie treści lub zachowania związane z seksualnym wykorzystywaniem dzieci lub narażaniem ich na niebezpieczeństwo (CSAE) są surowo zabronione, także proszenie nieletnich o wiadomości lub zdjęcia o charakterze seksualnym.",
            harassment: "Żadnego nękania, zastraszania ani nienawiści",
            threats: "Żadnych gróźb, szantażu ani nawoływania do przemocy",
            nudity: "Żadnej nagości ani treści seksualnych",
            consequence: "Konta łamiące te zasady są usuwane i zgłaszane. Seksualne wykorzystywanie dzieci zgłaszamy organom ścigania.",
            accept: "Akceptuję i kontynuuję",
            standards: "Standardy bezpieczeństwa dzieci",
            report: "Zgłoś treść")
        case .russian: return .init(
            title: "Границы, которые нельзя переходить",
            intro: "Анонимно не значит, что можно всё. Продолжая, ты принимаешь эти правила.",
            childTitle: "Нулевая терпимость к сексуальному насилию над детьми",
            childBody: "Строго запрещены любые материалы и действия, связанные с сексуальным насилием над детьми, их сексуальной эксплуатацией или угрозой их безопасности (CSAE), в том числе просьбы к несовершеннолетним прислать сексуальные сообщения или фото.",
            harassment: "Никакой травли, оскорблений и ненависти",
            threats: "Никаких угроз, шантажа и призывов к насилию",
            nudity: "Никакой наготы и сексуального контента",
            consequence: "Аккаунты нарушителей удаляются, о них сообщается. О сексуальном насилии над детьми мы сообщаем властям.",
            accept: "Принимаю, продолжить",
            standards: "Стандарты безопасности детей",
            report: "Пожаловаться на контент")
        case .chinese: return .init(
            title: "绝不能越过的底线",
            intro: "匿名不代表可以为所欲为。继续即表示你同意以下规则。",
            childTitle: "对儿童性虐待零容忍",
            childBody: "严禁任何对儿童进行性虐待、性剥削或危害儿童安全（CSAE）的内容或行为，包括向未成年人索要色情信息或照片。",
            harassment: "禁止骚扰、霸凌和仇恨言论",
            threats: "禁止威胁、勒索和煽动暴力",
            nudity: "禁止裸露和色情内容",
            consequence: "违反规则的账号会被删除并举报。儿童性虐待行为会上报有关部门。",
            accept: "同意并继续",
            standards: "儿童安全标准",
            report: "举报内容")
        case .taiwanese: return .init(
            title: "絕不能越過的底線",
            intro: "匿名不代表可以為所欲為。繼續即表示你同意以下規則。",
            childTitle: "對兒童性虐待零容忍",
            childBody: "嚴禁任何對兒童進行性虐待、性剝削或危害兒童安全（CSAE）的內容或行為，包括向未成年人索取色情訊息或照片。",
            harassment: "禁止騷擾、霸凌和仇恨言論",
            threats: "禁止威脅、勒索和煽動暴力",
            nudity: "禁止裸露和色情內容",
            consequence: "違反規則的帳號會被刪除並檢舉。兒童性虐待行為會通報有關機關。",
            accept: "同意並繼續",
            standards: "兒童安全標準",
            report: "檢舉內容")
        case .japanese: return .init(
            title: "絶対に越えてはいけない一線",
            intro: "匿名でも、何をしてもいいわけではありません。続けると、次のルールに同意したことになります。",
            childTitle: "児童への性的虐待は一切許しません",
            childBody: "児童への性的虐待、性的搾取、児童を危険にさらす内容や行為（CSAE）は固く禁止されています。未成年者に性的なメッセージや写真を求めることも含まれます。",
            harassment: "嫌がらせ、いじめ、ヘイトは禁止",
            threats: "脅迫、恐喝、暴力の扇動は禁止",
            nudity: "ヌードや性的な内容は禁止",
            consequence: "ルールに違反したアカウントは削除され、通報されます。児童への性的虐待は当局に通報します。",
            accept: "同意して続ける",
            standards: "児童の安全に関する基準",
            report: "コンテンツを報告")
        default: return .init(
            title: "Lines you never cross",
            intro: "Anonymous doesn't mean anything goes. By continuing, you agree to these rules.",
            childTitle: "Zero tolerance for child sexual abuse",
            childBody: "Any content or behavior that sexually abuses, exploits or endangers children (CSAE) is strictly forbidden, including asking a minor for sexual messages or photos.",
            harassment: "No harassment, bullying or hate",
            threats: "No threats, blackmail or incitement to violence",
            nudity: "No nudity or sexual content",
            consequence: "Accounts that break these rules are deleted and reported. Child sexual abuse is reported to the authorities.",
            accept: "I agree, continue",
            standards: "Child safety standards",
            report: "Report content")
        }
    }
}

/// Pre-filled report e-mail. French, and English for every other language.
private struct ReportEmailStrings {
    let subject, body, copied: String

    static func get(_ lang: AppLanguage) -> ReportEmailStrings {
        switch lang {
        case .french: return .init(
            subject: "URGENT : signalement de contenu TBH",
            body: "Décris le contenu à signaler (pseudo ou lien concerné, date, ce qui s'est passé) :\n\n",
            copied: "Adresse copiée : %@")
        default: return .init(
            subject: "URGENT: TBH content report",
            body: "Describe the content to report (username or link involved, date, what happened):\n\n",
            copied: "Address copied: %@")
        }
    }
}

/// Shows the rules first, then the send page once they are accepted.
struct SendGateScreen: View {
    let slug: String
    @EnvironmentObject private var router: AppRouter
    @State private var accepted = false

    var body: some View {
        ZStack {
            if accepted {
                SendMessageScreen(slug: slug).transition(.opacity)
            } else {
                SendRulesScreen(
                    onAccept: {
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

                        VStack(alignment: .leading, spacing: 6) {
                            Text(t.childTitle).font(.inter(size: 16, weight: .bold))
                            Text(t.childBody).font(.inter(size: 14)).lineSpacing(3)
                        }
                        .foregroundColor(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(hex: 0xB3121D)))
                        .padding(.top, 20)

                        VStack(alignment: .leading, spacing: 14) {
                            rule("hand.raised.fill", t.harassment)
                            rule("exclamationmark.triangle.fill", t.threats)
                            rule("eye.slash.fill", t.nudity)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white.opacity(0.10)))
                        .padding(.top, 12)

                        Text(t.consequence).font(.inter(size: 14, weight: .semiBold)).foregroundColor(.white)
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

    private func rule(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.14)))
                .accessibilityHidden(true)
            Text(text).font(.inter(size: 15, weight: .medium)).foregroundColor(.white)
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
