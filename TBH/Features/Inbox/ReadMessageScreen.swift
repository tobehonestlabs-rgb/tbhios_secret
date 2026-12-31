import SwiftUI
import StoreKit

/// One anonymous message (Android ReadMessageScreen): the card, "Who sent this?",
/// reply in story / chat anonymously / share, safety (report, block), insights for TBH Plus.
struct ReadMessageScreen: View {
    let initial: Message
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var store = MessageStore.shared
    @ObservedObject private var profile = ProfileStore.shared
    @ObservedObject private var L = LanguageManager.shared
    @StateObject private var tutorial = ShareTutorialGate()
    @Environment(\.tbh) private var c

    @State private var message: Message
    @State private var approxLocation: String?
    @State private var senderCount: Int?
    @State private var senderUser: SenderInsightUser?
    @State private var blurPhoto = false
    @State private var isGenerating = false
    @State private var startingChat = false
    @State private var pendingShare: UIImage?

    @State private var showReply = false
    @State private var showInsights = false
    @State private var showPicker = false
    @State private var showSafety = false
    @State private var showReport = false
    @State private var showBlock = false
    @State private var showImage = false
    @State private var showPlus = false
    @State private var appeared = false

    init(message: Message) {
        initial = message
        _message = State(initialValue: message)
    }

    private var text: String { message.cleanTextContent }
    private var imageUrl: String? { message.resolvedImageUrl.flatMap { $0.isEmpty ? nil : $0 } }
    private var isImage: Bool { imageUrl != nil }
    private var anySheet: Bool { showReply || showInsights || showPicker || showSafety }

    var body: some View {
        let ui = ReplyUiStrings.get(L.language)
        ZStack {
            c.backgroundGrouped.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0).frame(maxHeight: 60)
                card
                    .scaleEffect(appeared ? 1 : 0.9)
                    .opacity(appeared ? 1 : 0)
                    .rotation3DEffect(.degrees(appeared ? 0 : 12), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
                Text(timeAgo(message.created_at))
                    .font(.outfit(size: 11)).foregroundColor(c.textTertiary)
                    .padding(.top, 10)
                    .opacity(appeared ? 1 : 0)
                Spacer(minLength: 16)
                choices(ui)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 40)
            }
            .blur(radius: anySheet ? 10 : 0)
            .animation(.easeInOut(duration: 0.25), value: anySheet)

            sheets(ui)
            ShareTutorialHost(gate: tutorial, link: profile.link)
            confirmDialogs
        }
        .sheet(isPresented: $showPlus) { TBHPlusSheet() }
        .fullScreenCover(isPresented: $showImage) {
            if let url = imageUrl { FullScreenImageViewer(url: url, caption: text) { showImage = false } }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.78).delay(0.05)) { appeared = true }
        }
        .task { await loadDetails() }
        .task { await askForReviewOnce() }
    }

    // MARK: Pieces

    private var topBar: some View {
        HStack {
            TbhBackButton { router.pop() }
            Spacer()
            Button { Haptics.tap(); showSafety = true } label: {
                Image(systemName: "shield").font(.system(size: 16, weight: .semibold))
                    .foregroundColor(c.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(c.surfaceVariant))
            }
            .buttonStyle(PressableStyle(scale: 0.88))
            .accessibilityLabel(L.texts.strings.safety)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    private var card: some View {
        let s = L.texts.strings
        return VStack(spacing: 0) {
            Text(s.anonymousMessageBanner)
                .font(.outfit(size: 14, weight: .bold)).foregroundColor(.white)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.vertical, 14)
                .background(Color(hex: 0x111111))
            VStack(spacing: 0) {
                if let url = imageUrl {
                    photoThumb(url)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.blurPhotoWhenSharing).font(.outfit(size: 13, weight: .semiBold)).foregroundColor(c.textPrimary)
                            Text(s.blurPhotoSub).font(.outfit(size: 11)).foregroundColor(c.textTertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $blurPhoto.animation(.spring())).labelsHidden()
                            .tint(c.primaryButton)
                            .onChange(of: blurPhoto) { _ in Haptics.select() }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.surfaceVariant))
                    .padding(.top, 10)
                    if !text.isEmpty {
                        Rectangle().fill(c.divider).frame(height: 1).padding(.vertical, 14)
                    }
                }
                if !text.isEmpty {
                    Text(text)
                        .font(.outfit(size: 44, weight: .semiBold))
                        .minimumScaleFactor(16 / 44)
                        .lineLimit(9)
                        .multilineTextAlignment(.center)
                        .foregroundColor(c.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 220)
                        .textSelection(.enabled)
                }
                if profile.isPremium || AppFeatures.proEnabled {
                    WhoSentThisPill {
                        if profile.isPremium { showInsights = true } else { showPlus = true }
                    }
                    .padding(.top, 16)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 22)
        }
        .background(c.surface)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 16, y: 6)
        .padding(.horizontal, 20)
    }

    private func photoThumb(_ url: String) -> some View {
        let s = L.texts.strings
        return Button { Haptics.tap(); showImage = true } label: {
            HStack(spacing: 14) {
                ZStack {
                    RemoteImage(url: url) { c.surfaceStrong }.frame(width: 52, height: 52).blur(radius: 10)
                    Color.black.opacity(0.22)
                    Image(systemName: "eye").font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                }
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.photo).font(.outfit(size: 14.5, weight: .semiBold)).foregroundColor(c.textPrimary)
                    Text(s.photoTapFullscreen).font(.outfit(size: 12)).foregroundColor(c.textTertiary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(c.textTertiary)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.surfaceVariant))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(c.border, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
    }

    private func choices(_ ui: ReplyUiStrings) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ui.howDoYouReply.uppercased())
                .font(.outfit(size: 11, weight: .bold)).kerning(0.6).foregroundColor(c.textTertiary)
                .padding(.leading, 4).padding(.bottom, 2)
            ReplyChoiceRow(icon: "plus.circle", title: ui.replyInStory, subtitle: ui.replyInStorySub, primary: true) {
                showReply = true
            }
            ReplyChoiceRow(icon: "lock", title: ui.chatAnonymously, subtitle: ui.chatAnonymouslySub, primary: false,
                           loading: startingChat) {
                startChat(nil)
            }
            Button { shareOnly() } label: {
                HStack(spacing: 6) {
                    if isGenerating { ProgressView().scaleEffect(0.7) }
                    else { Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold)) }
                    Text(ui.shareWithoutReplying).font(.outfit(size: 14, weight: .semiBold))
                }
                .foregroundColor(c.textSecondary)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .disabled(isGenerating)
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    @ViewBuilder private func sheets(_ ui: ReplyUiStrings) -> some View {
        TbhBottomSheet(isPresented: $showReply, cornerRadius: 28) {
            ReplySheetContent(ui: ui, render: { reply in await renderReply(reply) }) { target, image in
                showReply = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { share(image, to: target) }
            }
        }
        TbhBottomSheet(isPresented: $showInsights, cornerRadius: 28) {
            SenderInsightsContent(
                message: message,
                approxLocation: approxLocation ?? ([message.city, message.country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")).nonEmpty ?? L.texts.strings.location,
                senderCount: senderCount ?? 1,
                senderUser: senderUser,
                onClose: { showInsights = false },
                onStartChat: { uid in showInsights = false; startChat(uid) })
        }
        TbhBottomSheet(isPresented: $showPicker, cornerRadius: 24) {
            SharePlatformPicker { target in
                showPicker = false
                guard let img = pendingShare else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { share(img, to: target) }
            }
        }
        TbhBottomSheet(isPresented: $showSafety, cornerRadius: 28) {
            SafetyOptions(
                onReport: { showSafety = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showReport = true } },
                onBlock: { showSafety = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showBlock = true } },
                onCancel: { showSafety = false })
        }
    }

    private var confirmDialogs: some View {
        let s = L.texts.strings
        return ZStack {
            TbhDialog(isPresented: $showReport) {
                ConfirmBody(title: s.reportConfirmTitle, message: s.reportConfirmSub, confirm: s.reportMessage, cancel: s.cancel,
                            onCancel: { showReport = false }) {
                    showReport = false
                    Task {
                        if await store.report(message) {
                            Haptics.success()
                            ToastCenter.shared.show(s.reportSuccess)
                        } else {
                            ToastCenter.shared.show(L.texts.chat.actionFailed, error: true)
                        }
                    }
                }
            }
            TbhDialog(isPresented: $showBlock) {
                ConfirmBody(title: s.blockConfirmTitle, message: s.blockConfirmSub, confirm: s.blockSender, cancel: s.cancel,
                            onCancel: { showBlock = false }) {
                    showBlock = false
                    Task {
                        switch await store.block(message) {
                        case .blocked:
                            Haptics.success()
                            ToastCenter.shared.show(s.blockSuccess)
                            router.pop()
                        case .senderUnknown:
                            ToastCenter.shared.show(ChatSafetyStrings.current.senderUnknown, error: true, seconds: 4)
                        case .failed:
                            ToastCenter.shared.show(L.texts.chat.actionFailed, error: true)
                        }
                    }
                }
            }
        }
    }

    // MARK: Actions

    private func loadDetails() async {
        if approxLocation == nil { approxLocation = await approximateLocation(for: message) }
        let id = message.effectiveMessageId
        guard !id.isEmpty else { return }
        await Backend.markMessageOpened(messageId: id, uuid: message.id)
        if let fresh = await Backend.fetchMessage(id) {
            message = fresh
            approxLocation = await approximateLocation(for: fresh)
        }
        if let ip = message.ip_address, !ip.isEmpty {
            senderCount = await Backend.senderMessageCount(ip: ip, toUser: message.to_user)
        }
        senderUser = await Backend.messageSender(message.effectiveMessageId)
    }

    /// Ask for an App Store rating once, a few seconds into the first message read (Android AppReview).
    private func askForReviewOnce() async {
        let key = "review_asked_after_first_message"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        try? await Task.sleep(nanoseconds: 4_000_000_000)
        guard !Task.isCancelled, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        if let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene {
            SKStoreReviewController.requestReview(in: scene)
        }
    }

    private func startChat(_ resolved: String?) {
        guard !startingChat else { return }
        let target = [resolved, message.from_user, senderUser?.user_id].compactMap { $0 }.first { !$0.isEmpty }
        guard let other = target else {
            router.push(.inviteContacts(originalContent: text))
            return
        }
        guard let me = SB.currentUserId ?? profile.profile?.user_id, !me.isEmpty else { return }
        startingChat = true
        Task {
            defer { startingChat = false }
            do {
                let conv = try await Backend.getOrCreateConversation(
                    currentUserId: me, otherUserId: other, originalMessageId: message.effectiveMessageId,
                    originalContent: text, isPremium: profile.isPremium)
                router.replaceTop(.chat(conversationId: conv.id))
            } catch {
                if Backend.isFreeConversationLimitError(error) {
                    if AppFeatures.proEnabled { showPlus = true }
                    else {
                        let fr = LanguageManager.shared.language == .french
                        ToastCenter.shared.show(fr ? "Tu as atteint la limite de conversations gratuites." : "You've reached the free conversation limit.", error: true)
                    }
                }
                else { ToastCenter.shared.show(L.texts.ui.genericError, error: true) }
            }
        }
    }

    private func renderReply(_ reply: String) async -> UIImage {
        let pfp = profile.profile?.pfp
        if let url = imageUrl {
            return await ShareCards.photoReply(imageUrl: url, senderText: text, reply: reply, gradient: TbhPalette.messages,
                                               blur: blurPhoto, userPfp: pfp)
        }
        return await ShareCards.publicReply(message: text, reply: reply, gradient: TbhPalette.messages, userPfp: pfp)
    }

    private func shareOnly() {
        guard !isGenerating else { return }
        isGenerating = true
        Task {
            let pfp = profile.profile?.pfp
            let img: UIImage
            if let url = imageUrl {
                img = await ShareCards.imageMessageCard(imageUrl: url, message: text, gradient: TbhPalette.messages, blur: blurPhoto, userPfp: pfp)
            } else {
                img = await ShareCards.messageCard(text, gradient: TbhPalette.messages, userPfp: pfp)
            }
            pendingShare = img
            isGenerating = false
            showPicker = true
        }
    }

    private func share(_ image: UIImage, to target: ShareTarget) {
        let link = profile.link
        switch target {
        case .instagram: tutorial.run(.instagram) { SocialShare.share(image, link: link, to: .instagram) }
        case .snapchat: tutorial.run(.snapchat) { SocialShare.share(image, link: link, to: .snapchat) }
        default: SocialShare.share(image, link: link, to: target)
        }
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

// MARK: - Small views

struct WhoSentThisPill: View {
    let action: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var wiggle = false
    var body: some View {
        Button { Haptics.medium(); action() } label: {
            HStack(spacing: 6) {
                Text("👀").font(.system(size: 15))
                    .rotationEffect(.degrees(wiggle ? -10 : 10))
                Text(L.texts.strings.whoSentThis).font(.outfit(size: 13, weight: .bold)).foregroundColor(c.onPrimaryButton)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Capsule().fill(c.primaryButton))
        }
        .buttonStyle(PressableStyle())
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { wiggle = true } }
    }
}

struct ReplyChoiceRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let primary: Bool
    var loading = false
    let action: () -> Void
    @Environment(\.tbh) private var c

    var body: some View {
        let fg = primary ? c.onPrimaryButton : c.textPrimary
        Button { Haptics.tap(); action() } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(primary ? c.onPrimaryButton.opacity(0.12) : c.surfaceVariant)
                    if loading { ProgressView().tint(fg) }
                    else { Image(systemName: icon).font(.system(size: 19, weight: .medium)).foregroundColor(fg) }
                }
                .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.outfit(size: 16, weight: .bold)).foregroundColor(fg)
                    Text(subtitle).font(.outfit(size: 12)).foregroundColor(primary ? c.onPrimaryButton.opacity(0.65) : c.textTertiary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundColor(fg)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(primary ? c.primaryButton : c.surface))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(primary ? Color.clear : c.border, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.97))
    }
}

struct ConfirmBody: View {
    let title: String
    let message: String
    let confirm: String
    let cancel: String
    let onCancel: () -> Void
    let onConfirm: () -> Void
    @Environment(\.tbh) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.outfit(size: 18, weight: .bold)).foregroundColor(c.textPrimary)
            Text(message).font(.outfit(size: 14)).foregroundColor(c.textSecondary)
            HStack {
                Spacer()
                Button(cancel, action: onCancel).font(.outfit(size: 15)).foregroundColor(c.textSecondary).padding(10)
                Button(confirm) { Haptics.warning(); onConfirm() }
                    .font(.outfit(size: 15, weight: .bold)).foregroundColor(Color(hex: 0xE53935)).padding(10)
            }
            .buttonStyle(PressableStyle())
        }
    }
}

struct SafetyOptions: View {
    let onReport: () -> Void
    let onBlock: () -> Void
    let onCancel: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    var body: some View {
        let s = L.texts.strings
        VStack(alignment: .leading, spacing: 10) {
            Text(s.safety).font(.outfit(size: 20, weight: .extraBold)).foregroundColor(c.textPrimary).padding(.bottom, 6)
            row("flag", s.reportMessage, s.reportConfirmSub, red: false, onReport)
            row("nosign", s.blockSender, s.blockConfirmSub, red: true, onBlock)
            Button(action: onCancel) {
                Text(s.cancel).font(.outfit(size: 14, weight: .semiBold)).foregroundColor(c.textSecondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(c.surfaceStrong))
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 6)
        }
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 36)
    }

    private func row(_ icon: String, _ title: String, _ sub: String, red: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundColor(Color(hex: 0xE53935))
                    .frame(width: 38, height: 38).background(Circle().fill(Color(hex: 0xFFEEEE)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.outfit(size: 15, weight: .bold)).foregroundColor(red ? Color(hex: 0xE53935) : c.textPrimary)
                    Text(sub).font(.outfit(size: 12)).foregroundColor(c.textTertiary).lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.surfaceVariant))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.97))
    }
}

struct SharePlatformPicker: View {
    let onPick: (ShareTarget) -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var shown = false
    var body: some View {
        let ui = ReplyUiStrings.get(L.language)
        VStack(spacing: 20) {
            Text(L.texts.strings.shareOn).font(.outfit(size: 17, weight: .bold)).foregroundColor(c.textPrimary)
            HStack {
                ForEach(Array(items(ui.other).enumerated()), id: \.offset) { i, item in
                    Button { Haptics.tap(); onPick(item.0) } label: {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle().fill(c.surfaceVariant)
                                if item.1.isEmpty {
                                    Image(systemName: "ellipsis").font(.system(size: 22, weight: .bold)).foregroundColor(c.textPrimary)
                                } else {
                                    Image(item.1).resizable().renderingMode(.template).scaledToFit().frame(width: 28, height: 28)
                                        .foregroundColor(c.textPrimary)
                                }
                            }
                            .frame(width: 56, height: 56)
                            Text(item.2).font(.outfit(size: 12, weight: .medium)).foregroundColor(c.textSecondary)
                        }
                    }
                    .buttonStyle(PressableStyle(scale: 0.9))
                    .frame(maxWidth: .infinity)
                    .scaleEffect(shown ? 1 : 0.5).opacity(shown ? 1 : 0)
                    .animation(.spring(response: 0.42, dampingFraction: 0.6).delay(Double(i) * 0.05), value: shown)
                }
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 32)
        .onAppear { shown = true }
    }

    private func items(_ other: String) -> [(ShareTarget, String, String)] {
        [(.instagram, "instagram", "Instagram"), (.snapchat, "snapchat", "Snapchat"), (.whatsapp, "whatsapp", "WhatsApp"), (.other, "", other)]
    }
}

// MARK: - Reply sheet

/// Public story reply with a live preview of the real card (Android ReplySheet).
struct ReplySheetContent: View {
    let ui: ReplyUiStrings
    let render: (String) async -> UIImage
    let onShare: (ShareTarget, UIImage) -> Void
    @ObservedObject private var L = LanguageManager.shared
    @StateObject private var keyboard = KeyboardHeight()
    @Environment(\.tbh) private var c
    @State private var reply = ""
    @State private var preview: UIImage?
    @State private var rendering = false
    @State private var sharing: ShareTarget?
    @FocusState private var focused: Bool

    var body: some View {
        let open = keyboard.height > 0
        VStack(spacing: 0) {
            Text(ui.replyInStory).font(.outfit(size: 18, weight: .bold)).foregroundColor(c.textPrimary)
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 11))
                Text(ui.storyPublicNote).font(.outfit(size: 12))
            }
            .foregroundColor(c.textTertiary)
            .padding(.top, 4).padding(.bottom, 16)

            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.surfaceVariant)
                if let preview {
                    Image(uiImage: preview).resizable().scaledToFill()
                        .transition(.opacity)
                        .id(preview)
                }
                if rendering && preview != nil {
                    ProgressView().tint(.white).scaleEffect(0.7).padding(10)
                }
            }
            .frame(height: open ? 190 : 340)
            .aspectRatio(9 / 16, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .loadingShimmer(preview == nil, highlight: c.textTertiary)
            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: open)

            ZStack(alignment: .topLeading) {
                if reply.isEmpty {
                    Text(L.texts.strings.yourReplyPlaceholder).font(.outfit(size: 16)).foregroundColor(c.textTertiary)
                        .padding(.horizontal, 16).padding(.vertical, 16)
                        .allowsHitTesting(false)
                }
                TextField("", text: $reply)
                    .font(.outfit(size: 16)).foregroundColor(c.textPrimary)
                    .focused($focused)
                    .submitLabel(.done)
                    .padding(.horizontal, 16).padding(.vertical, 16)
                    .onChange(of: reply) { if $0.count > 280 { reply = String($0.prefix(280)) } }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.surfaceVariant))
            .padding(.top, 16)

            HStack(spacing: 8) {
                target(.instagram, "instagram", "Instagram", primary: true)
                target(.snapchat, "snapchat", "Snapchat")
                target(.whatsapp, "whatsapp", "WhatsApp")
                target(.other, nil, ui.other)
            }
            .padding(.top, 16)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24 + keyboard.height)
        .animation(.spring(response: 0.35, dampingFraction: 0.9), value: keyboard.height)
        .task(id: reply) {
            if preview != nil { try? await Task.sleep(nanoseconds: 350_000_000) }
            guard !Task.isCancelled else { return }
            rendering = true
            let img = await render(reply.trimmingCharacters(in: .whitespaces).isEmpty ? "…" : reply)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { preview = img }
            rendering = false
        }
    }

    private func target(_ t: ShareTarget, _ icon: String?, _ label: String, primary: Bool = false) -> some View {
        let enabled = !reply.trimmingCharacters(in: .whitespaces).isEmpty
        let fg = primary ? c.onPrimaryButton : c.textPrimary
        return Button {
            guard enabled, sharing == nil else { return }
            focused = false
            sharing = t
            Task {
                let img = await render(reply.trimmingCharacters(in: .whitespacesAndNewlines))
                sharing = nil
                onShare(t, img)
            }
        } label: {
            VStack(spacing: 4) {
                if sharing == t { ProgressView().tint(fg).scaleEffect(0.8).frame(height: 20) }
                else if let icon {
                    Image(icon).resizable().renderingMode(.template).scaledToFit().frame(width: 20, height: 20).foregroundColor(fg)
                } else {
                    Image(systemName: "ellipsis").font(.system(size: 18, weight: .bold)).foregroundColor(fg).frame(height: 20)
                }
                Text(label).font(.outfit(size: 11, weight: .semiBold)).foregroundColor(fg).lineLimit(1)
            }
            .frame(maxWidth: .infinity).frame(height: 64)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(primary ? c.primaryButton : c.surfaceVariant))
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .animation(.easeInOut(duration: 0.2), value: enabled)
    }
}

/// Keyboard height, for views drawn over the window (our own bottom sheets).
final class KeyboardHeight: ObservableObject {
    @Published var height: CGFloat = 0
    private var tokens: [NSObjectProtocol] = []
    init() {
        let nc = NotificationCenter.default
        tokens.append(nc.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] n in
            guard let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let screen = UIScreen.main.bounds.height
            let bottomInset = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first?.safeAreaInsets.bottom }.first ?? 0
            self?.height = max(0, screen - f.minY - bottomInset)
        })
        tokens.append(nc.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            self?.height = 0
        })
    }
    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }
}

// MARK: - Full screen photo

/// Photo viewer: pinch to zoom, double-tap, drag down to close, logo on top, caption at the bottom.
struct FullScreenImageViewer: View {
    let url: String
    let caption: String
    let onClose: () -> Void
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var dismissDrag: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.opacity(1 - min(0.6, Double(abs(dismissDrag)) / 500)).ignoresSafeArea()
            RemoteImage(url: url, contentMode: .fit) { ProgressView().tint(.white) }
                .scaleEffect(scale)
                .offset(x: offset.width, y: offset.height + dismissDrag)
                .gesture(MagnificationGesture()
                    .onChanged { v in scale = min(6, max(1, lastScale * v)) }
                    .onEnded { _ in
                        lastScale = scale
                        if scale <= 1 { withAnimation(.spring()) { offset = .zero; lastOffset = .zero } }
                    })
                .simultaneousGesture(DragGesture()
                    .onChanged { v in
                        if scale > 1 { offset = CGSize(width: lastOffset.width + v.translation.width, height: lastOffset.height + v.translation.height) }
                        else { dismissDrag = v.translation.height }
                    }
                    .onEnded { v in
                        if scale > 1 { lastOffset = offset; return }
                        if abs(v.translation.height) > 140 || abs(v.predictedEndTranslation.height) > 400 { Haptics.soft(); onClose() }
                        else { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { dismissDrag = 0 } }
                    })
                .onTapGesture(count: 2) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        if scale > 1 { scale = 1; offset = .zero } else { scale = 2.5 }
                        lastScale = scale; lastOffset = offset
                    }
                }
            VStack {
                ZStack {
                    Image("tbh_white_color").resizable().scaledToFit().frame(height: 28)
                    HStack {
                        Button { Haptics.tap(); onClose() } label: {
                            Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundColor(.white)
                                .frame(width: 40, height: 40).background(Circle().fill(Color.white.opacity(0.15)))
                        }
                        .buttonStyle(PressableStyle(scale: 0.88))
                        Spacer()
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8)
                Spacer()
                if !caption.isEmpty {
                    Text(caption).font(.outfit(size: 16, weight: .medium)).foregroundColor(.white).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 20).padding(.vertical, 16)
                        .background(.ultraThinMaterial)
                        .background(Color.black.opacity(0.4))
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .padding(.horizontal, 20).padding(.bottom, 24)
                }
            }
            .opacity(dismissDrag == 0 ? 1 : 0.4)
        }
        .preferredColorScheme(.dark)
    }
}
