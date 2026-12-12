import SwiftUI

/// The "Play" tab: profile card with the 24 h ring, copy link, WhatsApp / Snapchat / Instagram cards
/// (Android MainScreen.kt ShareLinkPage).
struct ShareLinkPage: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var store = ProfileStore.shared
    @ObservedObject private var L = LanguageManager.shared
    @ObservedObject private var gradient = GradientStore.shared
    @StateObject private var tutorial = ShareTutorialGate()
    @Environment(\.tbh) private var c

    @State private var prompt = LocalUserStore.promptText
    @State private var editing = false
    @State private var editText = ""
    @State private var showOptions = false
    @State private var showPro = false
    @State private var generating: ShareTarget?
    @State private var copied = false
    @State private var copyPressed = false
    @State private var pulse = false
    @State private var shared: Set<ShareTarget> = []

    var body: some View {
        let s = L.texts.strings
        ZStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer().frame(height: 12)
                    profileCard
                    Spacer().frame(height: 16)
                    VStack(spacing: 10) {
                        HStack {
                            Text(s.shareOn).font(.outfit(size: 16, weight: .bold)).foregroundColor(c.textTertiary)
                            Spacer()
                            ShareHelpLink { tutorial.showHelp() }
                        }
                        .padding(.leading, 20).padding(.trailing, 10)
                        copyButton
                        SocialShareCard(icon: "whatsapp", wordmark: "whatsapp_text", iconOnLeft: false,
                                        done: shared.contains(.whatsapp), loading: generating == .whatsapp) { share(.whatsapp) }
                        SocialShareCard(icon: "snapchat", wordmark: "snapchat_text", iconOnLeft: true,
                                        done: shared.contains(.snapchat), loading: generating == .snapchat) {
                            tutorial.run(.snapchat) { share(.snapchat) }
                        }
                        SocialShareCard(icon: "instagram", wordmark: "insta", iconOnLeft: false,
                                        done: shared.contains(.instagram), loading: generating == .instagram) {
                            tutorial.run(.instagram) { share(.instagram) }
                        }
                    }
                    Spacer().frame(height: 40)
                }
            }
            .blur(radius: editing || showOptions ? 12 : 0)
            .animation(.easeInOut(duration: 0.25), value: editing || showOptions)

            ShareTutorialHost(gate: tutorial, link: store.link)

            TbhBottomSheet(isPresented: $showOptions, background: .black) {
                VStack(spacing: 14) {
                    Text(s.settings).font(.outfit(size: 24, weight: .bold)).foregroundColor(.white).padding(.bottom, 10)
                    Button {
                        showOptions = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { router.push(.settings) }
                    } label: {
                        Text(s.settings).font(.outfit(size: 18)).foregroundColor(.white)
                            .frame(maxWidth: .infinity).frame(height: 60)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: 0x2A2A2A)))
                    }
                    .buttonStyle(PressableStyle())
                    if AppFeatures.proEnabled {
                        TbhPlusButton { showOptions = false; showPro = true }
                    }
                }
                .padding(24)
            }

            TbhDialog(isPresented: $editing) {
                VStack(spacing: 12) {
                    Text(s.editYourMessage).font(.outfit(size: 13, weight: .medium)).foregroundColor(c.textTertiary)
                    TextField("", text: $editText)
                        .font(.outfit(size: 16)).foregroundColor(c.textPrimary).multilineTextAlignment(.center)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(c.surfaceVariant))
                    HStack(spacing: 8) {
                        Button { editing = false } label: {
                            Text(s.cancel).font(.outfit(size: 14)).foregroundColor(c.textTertiary)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(c.border, lineWidth: 1))
                        }
                        .buttonStyle(PressableStyle())
                        Button {
                            let t = editText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !t.isEmpty else { return }
                            prompt = t; LocalUserStore.setPromptText(t); editing = false; Haptics.success()
                        } label: {
                            Text(s.confirm).font(.outfit(size: 14, weight: .medium)).foregroundColor(c.onPrimaryButton)
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 10).fill(c.primaryButton))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
        .sheet(isPresented: $showPro) { TBHPlusSheet() }
        .onAppear {
            prompt = LocalUserStore.promptText
            refreshShared()
        }
        .loopWhileVisible { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true } } stop: { pulse = false }
        .onChange(of: L.language) { _ in prompt = LocalUserStore.promptText }
    }

    // MARK: Profile card

    private var profileCard: some View {
        Group {
            if let p = store.profile {
                Button { Haptics.tap(); showOptions = true } label: {
                    ZStack {
                        RemoteImage(url: p.pfp) { Color(hex: 0x222226) }
                            .blur(radius: 30)
                            .frame(height: 132).clipped()
                        Color.black.opacity(0.68)
                        HStack(spacing: 16) {
                            ZStack {
                                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                                    CircularTimer(progress: ShareProgressStore.timerProgress(now: ctx.date))
                                }
                                .frame(width: 96, height: 96)
                                Avatar(url: p.pfp, size: 80)
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                if let name = p.username {
                                    Text("@\(name)").font(.outfit(size: 18, weight: .bold)).foregroundColor(.white).lineLimit(1)
                                }
                                Button {
                                    Haptics.tap(); editText = prompt; editing = true
                                } label: {
                                    Text(prompt).font(.outfit(size: 13.5, weight: .medium)).foregroundColor(.white)
                                        .lineLimit(2).multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.16)))
                                }
                                .buttonStyle(PressableStyle(scale: 0.97))
                            }
                        }
                        .padding(.horizontal, 18)
                    }
                    .frame(height: 132)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                .buttonStyle(PressableStyle(scale: 0.98))
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.gray.opacity(0.3))
                    .frame(height: 124)
                    .loadingShimmer(true, highlight: .white)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: Copy link

    private var copyButton: some View {
        let s = L.texts.strings
        return Button {
            Backend.markSharing(source: "copy_link")
            SocialShare.copyLink(store.link, toast: false)
            Haptics.success()
            copyPressed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                copyPressed = false
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { copied = true }
                ShareProgressStore.resetTimer()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { copied = false }
            }
        } label: {
            HStack(spacing: 10) {
                if copied {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 19))
                        .transition(.scale.combined(with: .opacity))
                    Text(s.copied).font(.outfit(size: 16, weight: .bold))
                } else {
                    Image("link_angled").renderingMode(.template).resizable().scaledToFit().frame(width: 20, height: 20)
                    Text(s.copyMyLink).font(.outfit(size: 16, weight: .bold))
                }
            }
            .foregroundColor(c.onPrimaryButton)
            .frame(maxWidth: .infinity).frame(height: 58)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(c.primaryButton))
            .scaleEffect(copyPressed ? 0.93 : (pulse ? 1.04 : 1))
            .animation(.spring(response: 0.25, dampingFraction: 0.45), value: copyPressed)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
    }

    // MARK: Share

    private func share(_ target: ShareTarget) {
        guard generating == nil, let p = store.profile else { return }
        withAnimation { generating = target }
        Task {
            let img = await ShareCards.shareLinkCard(
                ShareLinkCardData(username: p.username ?? "", instructionText: prompt, profilePicUrl: p.pfp,
                                  link: store.link, isPro: p.isPremium),
                gradient: gradient.colors)
            withAnimation { generating = nil }
            SocialShare.share(img, link: store.link, to: target)
            ShareProgressStore.mark(target)
            ShareProgressStore.resetTimer()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { shared.insert(target) }
        }
    }

    private func refreshShared() {
        if ShareProgressStore.isExpired { ShareProgressStore.reset() }
        shared = Set([ShareTarget.instagram, .snapchat, .whatsapp].filter(ShareProgressStore.hasShared))
    }
}

/// White ring that empties over the 24 h after the last share.
struct CircularTimer: View {
    let progress: Double
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.35), lineWidth: 4.5)
            Circle().trim(from: 0, to: progress)
                .stroke(Color.white, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 1), value: progress)
        }
        .padding(2.25)
    }
}

/// 124pt platform card: big tilted logo peeking from one side, wordmark and arrow on the other.
struct SocialShareCard: View {
    let icon: String
    let wordmark: String
    let iconOnLeft: Bool
    let done: Bool
    let loading: Bool
    let action: () -> Void
    @Environment(\.tbh) private var c
    @State private var sweep: CGFloat = -1

    var body: some View {
        Button(action: { if !loading { action() } }) {
            ZStack(alignment: iconOnLeft ? .leading : .trailing) {
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(c.surfaceVariant)
                Image(icon).resizable().scaledToFit()
                    .colorInvert(c.isDark)
                    .frame(width: 150, height: 150)
                    .rotationEffect(.degrees(iconOnLeft ? 14 : -14))
                    .offset(x: iconOnLeft ? -34 : 34, y: 22)
                LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.04), .clear],
                               startPoint: iconOnLeft ? .topTrailing : .topLeading,
                               endPoint: iconOnLeft ? .bottomLeading : .bottomTrailing)
                HStack {
                    if iconOnLeft { Spacer() }
                    VStack(alignment: iconOnLeft ? .trailing : .leading, spacing: 14) {
                        Image(wordmark).resizable().scaledToFit()
                            .colorInvert(c.isDark)
                            .frame(width: 170, height: 24, alignment: iconOnLeft ? .trailing : .leading)
                        ArrowBadge(done: done, mirrored: iconOnLeft, loading: loading)
                    }
                    if !iconOnLeft { Spacer() }
                }
                .padding(.horizontal, 24)
                if loading {
                    GeometryReader { g in
                        LinearGradient(colors: [.clear, Color.white.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 250)
                            .rotationEffect(.degrees(20))
                            .offset(x: sweep * (g.size.width + 250))
                    }
                    .loopWhileVisible {
                        sweep = -0.5
                        withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { sweep = 1 }
                    } stop: { sweep = -0.5 }
                }
            }
            .frame(height: 124)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(c.border, lineWidth: 1))
        }
        .buttonStyle(PressableStyle(scale: 0.97))
        .padding(.horizontal, 20)
    }
}

private struct ArrowBadge: View {
    let done: Bool, mirrored: Bool, loading: Bool
    @Environment(\.tbh) private var c
    var body: some View {
        let arrow = mirrored ? "←" : "→"
        ZStack {
            if loading {
                ProgressView().scaleEffect(0.6).tint(c.textPrimary)
            } else {
                Text(done ? arrow + arrow : arrow)
                    .font(.outfit(size: 15, weight: .bold)).kerning(-2)
                    .foregroundColor(done ? c.onPrimaryButton : c.textPrimary)
            }
        }
        .padding(.horizontal, 14).frame(height: 30)
        .background(Capsule().fill(done ? c.primaryButton : c.surface))
        .overlay(Capsule().stroke(done ? c.primaryButton : c.border, lineWidth: 1))
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: done)
    }
}

/// The animated TBH Plus button of the options sheet.
struct TbhPlusButton: View {
    let action: () -> Void
    @State private var t: CGFloat = 0
    var body: some View {
        Button(action: { Haptics.medium(); action() }) {
            HStack(spacing: 10) {
                Image("crown").resizable().scaledToFit().frame(width: 26, height: 26)
                Text("TBH Plus").font(.outfit(size: 18, weight: .extraBold)).foregroundColor(.white)
            }
            .frame(maxWidth: .infinity).frame(height: 60)
            .background(
                LinearGradient(colors: [Color(hex: 0xFF2C37), Color(hex: 0xD72672), Color(hex: 0x5326D8), Color(hex: 0xFF2C37)],
                               startPoint: UnitPoint(x: t - 1, y: 0), endPoint: UnitPoint(x: t + 1, y: 1))
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .loopWhileVisible { withAnimation(.linear(duration: 4).repeatForever(autoreverses: true)) { t = 1 } } stop: { t = 0 }
    }
}
