import SwiftUI

private struct FinaleStrings {
    let preparing, cardReady, cardReadySub, shareOn, otherApps, later, linkCopied: String
}

private func finaleStrings(_ l: AppLanguage) -> FinaleStrings {
    switch l {
    case .french: return .init(preparing: "On prépare ton lien…", cardReady: "Ta carte est prête ✨", cardReadySub: "Poste-la en story : tes amis vont t'écrire en anonyme", shareOn: "Partager sur", otherApps: "Autres apps", later: "Plus tard", linkCopied: "Lien copié !")
    case .spanish: return .init(preparing: "Preparando tu enlace…", cardReady: "Tu tarjeta está lista ✨", cardReadySub: "Publícala en tu historia: tus amigos te escribirán en anónimo", shareOn: "Compartir en", otherApps: "Otras apps", later: "Más tarde", linkCopied: "¡Enlace copiado!")
    case .portuguese: return .init(preparing: "Preparando seu link…", cardReady: "Seu card está pronto ✨", cardReadySub: "Poste no story: seus amigos vão te escrever anonimamente", shareOn: "Compartilhar no", otherApps: "Outros apps", later: "Mais tarde", linkCopied: "Link copiado!")
    case .german: return .init(preparing: "Dein Link wird vorbereitet…", cardReady: "Deine Karte ist fertig ✨", cardReadySub: "Poste sie in deiner Story: Freunde schreiben dir anonym", shareOn: "Teilen auf", otherApps: "Andere Apps", later: "Später", linkCopied: "Link kopiert!")
    case .polish: return .init(preparing: "Przygotowujemy twój link…", cardReady: "Twoja karta jest gotowa ✨", cardReadySub: "Wrzuć ją do relacji: znajomi napiszą do ciebie anonimowo", shareOn: "Udostępnij na", otherApps: "Inne aplikacje", later: "Później", linkCopied: "Link skopiowany!")
    case .russian: return .init(preparing: "Готовим твою ссылку…", cardReady: "Твоя карточка готова ✨", cardReadySub: "Выложи её в историю: друзья напишут тебе анонимно", shareOn: "Поделиться в", otherApps: "Другие приложения", later: "Позже", linkCopied: "Ссылка скопирована!")
    case .chinese: return .init(preparing: "正在生成你的链接…", cardReady: "你的卡片准备好了 ✨", cardReadySub: "发到快拍：朋友们会匿名给你发消息", shareOn: "分享到", otherApps: "其他应用", later: "稍后", linkCopied: "链接已复制！")
    case .taiwanese: return .init(preparing: "正在產生你的連結…", cardReady: "你的卡片準備好了 ✨", cardReadySub: "發到限動：朋友會匿名傳訊息給你", shareOn: "分享到", otherApps: "其他 App", later: "稍後", linkCopied: "連結已複製！")
    case .japanese: return .init(preparing: "リンクを準備中…", cardReady: "カードができました ✨", cardReadySub: "ストーリーに投稿しよう：友達が匿名でメッセージをくれるよ", shareOn: "シェア先", otherApps: "その他のアプリ", later: "あとで", linkCopied: "リンクをコピーしました！")
    default: return .init(preparing: "Preparing your link…", cardReady: "Your card is ready ✨", cardReadySub: "Post it to your story: your friends will message you anonymously", shareOn: "Share on", otherApps: "Other apps", later: "Later", linkCopied: "Link copied!")
    }
}

/// Card reveal + share, then TBH Plus, then home (Android OnboardingFinale.kt).
struct OnboardingFinale: View {
    let preferredPlatform: String?
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var L = LanguageManager.shared
    @ObservedObject private var gradient = GradientStore.shared
    @StateObject private var tutorial = ShareTutorialGate()
    @Environment(\.tbh) private var c

    @State private var card: UIImage?
    @State private var link: String?
    @State private var showLater = false
    @State private var didShare = false
    @State private var showPro = false

    private var primary: ShareTarget {
        switch preferredPlatform { case "snapchat": return .snapchat; case "whatsapp": return .whatsapp; default: return .instagram }
    }

    var body: some View {
        let s = finaleStrings(L.language)
        let ready = card != nil
        ZStack {
            VStack(spacing: 0) {
                Spacer().frame(height: 28)
                VStack(spacing: 6) {
                    Text(ready ? s.cardReady : s.preparing)
                        .font(.outfit(size: 28, weight: .extraBold)).foregroundColor(c.textPrimary)
                        .multilineTextAlignment(.center)
                        .id(ready)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    if ready {
                        Text(s.cardReadySub).font(.outfit(size: 14)).foregroundColor(c.textTertiary)
                            .multilineTextAlignment(.center)
                            .transition(.opacity)
                    }
                }
                Spacer().frame(height: 20)

                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).fill(c.surfaceVariant)
                    if let card {
                        Image(uiImage: card).resizable().scaledToFill()
                            .transition(.opacity)
                    }
                }
                .aspectRatio(9 / 16, contentMode: .fit)
                .loadingShimmer(!ready, highlight: c.textTertiary)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 24, y: 10)
                .scaleEffect(ready ? 1 : 0.92)
                .rotation3DEffect(.degrees(ready ? 0 : 8), axis: (x: 1, y: 0, z: 0))
                .frame(maxHeight: .infinity)

                Spacer().frame(height: 14)
                if let link {
                    Button {
                        SocialShare.copyLink(link, toast: false); Haptics.success()
                        ToastCenter.shared.show(s.linkCopied)
                    } label: {
                        HStack(spacing: 6) {
                            Text(link.replacingOccurrences(of: "https://", with: ""))
                                .font(.outfit(size: 13, weight: .semiBold)).foregroundColor(c.textPrimary)
                            Image(systemName: "doc.on.doc").font(.system(size: 12)).foregroundColor(c.textTertiary)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(c.surfaceVariant))
                    }
                    .buttonStyle(PressableStyle())
                    .transition(.opacity)
                }
                Spacer().frame(height: 16)

                Button { share(primary) } label: {
                    HStack(spacing: 10) {
                        Image(logo(primary)).resizable().scaledToFit().frame(width: 24, height: 24)
                            .colorInvert(!c.isDark)
                        Text("\(s.shareOn) \(name(primary))").font(.outfit(size: 18, weight: .extraBold))
                    }
                    .foregroundColor(ready ? c.onPrimaryButton : c.onDisabledButton)
                    .frame(maxWidth: .infinity).frame(height: 64)
                    .background(Capsule().fill(ready ? c.primaryButton : c.disabledButton))
                }
                .buttonStyle(PressableStyle())
                .disabled(!ready)

                Spacer().frame(height: 10)
                HStack(spacing: 8) {
                    ForEach([ShareTarget.instagram, .snapchat, .whatsapp, .other].filter { $0 != primary }, id: \.self) { t in
                        Button { share(t) } label: {
                            HStack(spacing: 6) {
                                if t != .other {
                                    Image(logo(t)).resizable().scaledToFit().frame(width: 18, height: 18).colorInvert(c.isDark)
                                } else {
                                    Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .semibold))
                                }
                                Text(t == .other ? s.otherApps : name(t)).font(.outfit(size: 12, weight: .bold)).lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .foregroundColor(c.textPrimary)
                            .frame(maxWidth: .infinity).frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.surfaceVariant))
                        }
                        .buttonStyle(PressableStyle())
                        .disabled(!ready)
                        .opacity(ready ? 1 : 0.5)
                    }
                }
                ZStack {
                    if showLater || didShare {
                        Button { Haptics.tap(); if AppFeatures.proEnabled { showPro = true } else { router.go(.main) } } label: {
                            Text(didShare ? L.texts.strings.next : s.later)
                                .font(.outfit(size: 14, weight: didShare ? .bold : .regular))
                                .foregroundColor(didShare ? c.textPrimary : c.textTertiary)
                                .padding(.horizontal, 20).frame(height: 44)
                        }
                        .transition(.opacity)
                    }
                }
                .frame(height: 52)
            }
            .padding(.horizontal, 24)
            .animation(.spring(response: 0.6, dampingFraction: 0.6), value: ready)
            .animation(.easeInOut(duration: 0.4), value: showLater)

            ShareTutorialHost(gate: tutorial, link: link ?? "")
        }
        .background(c.background.ignoresSafeArea())
        .sheet(isPresented: $showPro, onDismiss: { router.go(.main) }) { TBHPlusSheet() }
        .task { await buildCard() }
        .task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            showLater = true
        }
    }

    private func buildCard() async {
        guard let uid = SB.currentUserId, let p = try? await Backend.fetchProfile(uid) else { return }
        LocalUserStore.save(p)
        let l = "https://tbht.link/send/\(sanitizeSlug(p.slug ?? p.username ?? ""))"
        withAnimation { link = l }
        let start = Date()
        let img = await ShareCards.shareLinkCard(
            ShareLinkCardData(username: p.username ?? "", instructionText: LocalUserStore.promptText,
                              profilePicUrl: p.pfp, link: l, isPro: p.isPremium),
            gradient: gradient.colors)
        // Keep the "preparing" moment long enough to feel like a reveal.
        let wait = 1.4 - Date().timeIntervalSince(start)
        if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
        Haptics.success()
        card = img
    }

    private func share(_ t: ShareTarget) {
        guard let card, let link else { return }
        Haptics.tap()
        let go = {
            SocialShare.share(card, link: link, to: t)
            withAnimation { didShare = true }
        }
        switch t {
        case .instagram: tutorial.run(.instagram, go)
        case .snapchat: tutorial.run(.snapchat, go)
        default: go()
        }
    }

    private func logo(_ t: ShareTarget) -> String {
        switch t { case .snapchat: return "snapchat"; case .whatsapp: return "whatsapp"; default: return "instagram" }
    }
    private func name(_ t: ShareTarget) -> String {
        switch t { case .snapchat: return "Snapchat"; case .whatsapp: return "WhatsApp"; default: return "Instagram" }
    }
}
