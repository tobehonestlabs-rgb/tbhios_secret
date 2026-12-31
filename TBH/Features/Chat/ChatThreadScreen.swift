import SwiftUI

/// One conversation (Android ChatThreadScreen.kt): bubbles grouped by sender and day, swipe to reply,
/// photos, GIFs, voice notes (owner only), typing, read receipts, share card, sender hints.
struct ChatThreadScreen: View {
    let conversationId: String
    @EnvironmentObject private var router: AppRouter
    @StateObject private var store: ChatThreadStore
    @StateObject private var keyboard = KeyboardHeight()
    @StateObject private var tutorial = ShareTutorialGate()
    @ObservedObject private var outbox = ChatOutbox.shared
    @ObservedObject private var profile = ProfileStore.shared
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @Environment(\.scenePhase) private var scenePhase

    @State private var replyTo: ChatMessageModel?
    @State private var editing: ChatMessageModel?
    @State private var confirmDelete: ChatMessageModel?
    @State private var flashId: String?
    @State private var options: ChatMessageModel?
    @State private var fullScreen: String?
    @State private var showHints = false
    @State private var safetyAction: ChatSafetyAction?
    @State private var showPlus = false
    @State private var chatShare: [String]??  = nil
    @State private var shareImage: UIImage?
    @State private var showPicker = false
    @State private var generating = false
    @State private var scrolledUp = false
    @State private var lastSeenId: String?
    @State private var scrollTarget: String?

    init(conversationId: String) {
        self.conversationId = conversationId
        _store = StateObject(wrappedValue: ChatThreadStore(conversationId: conversationId))
    }

    private var me: String { store.userId }
    private var isSecret: Bool { store.conversation?.isSecret(for: me) ?? false }
    private var title: String {
        guard let conv = store.conversation else { return "" }
        return conv.chatTitle(isSecret: isSecret, customName: ChatPreferences.customName(conv.id), fallback: L.texts.strings.newMessage)
    }

    var body: some View {
        let messages = store.messages
        let rows = Array(buildChatRows(messages).reversed())
        let states = store.sendStates
        ZStack {
            c.background.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                ZStack(alignment: .bottomTrailing) {
                    if messages.isEmpty && store.failed {
                        ChatLoadError { store.retryLoad() }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if messages.isEmpty && store.loading {
                        ThreadShimmer()
                    } else {
                        list(rows: rows, states: states, messages: messages)
                        jumpButton(messages)
                    }
                }
                .frame(maxHeight: .infinity)
                ChatComposer(store: store, replyTo: $replyTo, editing: $editing, onSaveEdit: saveEdit,
                             canRecordVoice: store.conversation.map { $0.participant_1 == me } ?? false)
            }
            .padding(.bottom, keyboard.height)
            .animation(.spring(response: 0.35, dampingFraction: 0.9), value: keyboard.height)

            overlays
        }
        .sheet(isPresented: $showPlus) { TBHPlusSheet() }
        .fullScreenCover(item: Binding(get: { fullScreen.map(IdentifiedString.init) }, set: { fullScreen = $0?.value })) { s in
            FullScreenImageViewer(url: s.value, caption: "") { fullScreen = nil }
        }
        .onAppear { store.start() }
        .onDisappear { store.stop(); VoicePlayback.shared.stop() }
        .onChange(of: scenePhase) { p in if p == .active { store.start() } else if p == .background { store.stop() } }
    }

    // MARK: Top bar

    private var topBar: some View {
        let s = L.texts.strings
        let conv = store.conversation
        let avatar = conv.flatMap { ChatPreferences.avatar($0.id) }
        return HStack(spacing: 10) {
            TbhBackButton { router.pop() }
            if isSecret, let pfp = conv?.interlocutor_pfp, !pfp.isEmpty {
                ChatImage(sources: [pfp], showRetry: false).frame(width: 36, height: 36).clipShape(Circle())
            } else if !isSecret, let avatar {
                Image(avatar).resizable().scaledToFill().frame(width: 36, height: 36).clipShape(Circle())
            }
            ZStack(alignment: .leading) {
                if conv == nil {
                    Bone(w: 140, h: 18).loadingShimmer(true)
                } else {
                    Text(title).font(.outfit(size: 17, weight: .bold)).foregroundColor(c.primaryButton).lineLimit(1)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let oid = conv?.original_message_id, !oid.isEmpty, !isSecret, profile.isPremium || AppFeatures.proEnabled {
                roundButton { Text("👀").font(.system(size: 17)) } action: {
                    if profile.isPremium { showHints = true } else { showPlus = true }
                }
            }
            roundButton(busy: generating) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold)).foregroundColor(c.primaryButton)
            } action: { chatShare = .some(nil) }
            Menu {
                Button(role: .destructive) { safetyAction = .report } label: { Label(ChatSafetyStrings.current.report, systemImage: "flag") }
                Button(role: .destructive) { safetyAction = .block } label: { Label(ChatSafetyStrings.current.block, systemImage: "nosign") }
                Button(role: .destructive) { deleteConversation() } label: { Label(s.deleteConversation, systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold)).foregroundColor(c.primaryButton)
                    .frame(width: 40, height: 40).background(Circle().fill(c.mist))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(c.background)
    }

    private func roundButton<Content: View>(busy: Bool = false, @ViewBuilder _ content: () -> Content, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            content().frame(width: 40, height: 40)
                .background(Circle().fill(c.mist))
                .loadingShimmer(busy)
                .clipShape(Circle())
        }
        .buttonStyle(PressableStyle(scale: 0.88))
        .disabled(busy)
    }

    // MARK: List (flipped, so it sits at the bottom like a chat)

    private func list(rows: [ChatRow], states: [String: SendState], messages: [ChatMessageModel]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    Color.clear.frame(height: 1).id("bottom")
                        .background(GeometryReader { g in
                            Color.clear.preference(key: BottomOffsetKey.self, value: g.frame(in: .named("chat")).minY)
                        })
                    if store.otherTyping {
                        HStack { TypingIndicator(); Spacer() }.padding(.top, 8)
                            .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                            .flipped()
                    }
                    ForEach(rows) { row in
                        rowView(row, states: states, proxy: proxy).flipped().id(row.id)
                    }
                    if messages.isEmpty {
                        Text(L.texts.strings.noMessagesYetSayHello).font(.outfit(size: 14)).foregroundColor(c.muted)
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 40).flipped()
                    }
                    if store.loadingOlder {
                        HStack { Bone(w: 200, h: 44, r: 20).loadingShimmer(true); Spacer() }.padding(.top, 8).flipped()
                    }
                    if let original = store.conversation?.original_message_content, !original.isEmpty, !store.hasOlder {
                        OriginalMessageBanner(content: original, generating: generating) {
                            shareOriginal(original)
                        } onInvite: {
                            router.push(.inviteContacts(originalContent: original))
                        }
                        .flipped()
                    }
                    Color.clear.frame(height: 1)
                        .onAppear { if !rows.isEmpty { Task { await store.loadOlder() } } }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .animation(.spring(response: 0.4, dampingFraction: 0.75), value: store.otherTyping)
            }
            .flipped()
            .coordinateSpace(name: "chat")
            .onPreferenceChange(BottomOffsetKey.self) { y in
                let up = y < -160
                if up != scrolledUp { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { scrolledUp = up } }
                if !up { lastSeenId = messages.last?.id }
            }
            .onChange(of: messages.last?.id) { _ in
                guard let newest = messages.last else { return }
                let mineJustSent = newest.sender_id == me && states[newest.id] != nil
                if newest.sender_id != me && abs(newest.instant.timeIntervalSinceNow) < 30 { Haptics.soft() }
                if mineJustSent || !scrolledUp {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { proxy.scrollTo("bottom", anchor: .top) }
                    lastSeenId = newest.id
                }
            }
            .onChange(of: scrollTarget) { target in
                guard let target else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                    if target == "bottom" { proxy.scrollTo("bottom", anchor: .top) } else { proxy.scrollTo(target, anchor: .center) }
                }
                scrollTarget = nil
            }
        }
    }

    @ViewBuilder private func rowView(_ row: ChatRow, states: [String: SendState], proxy: ScrollViewProxy) -> some View {
        switch row {
        case .day(let d):
            DayPill(day: d).frame(maxWidth: .infinity).padding(.top, 14).padding(.bottom, 4)
        case .bubble(let m, _, let jp, let jn):
            ChatMessageRow(message: m, isMe: m.sender_id == me, joinsPrevious: jp, joinsNext: jn,
                           sendState: states[m.id], localPhoto: store.knownPhotos[m.id], localVoice: store.knownVoices[m.id],
                           highlighted: flashId == m.id,
                           onReply: { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { editing = nil; replyTo = m } },
                           onLongPress: { options = m },
                           onPhoto: { fullScreen = $0 },
                           onQuote: { id in jump(to: id) },
                           onRetry: { outbox.retry(m.id) },
                           onDelete: { outbox.delete(m.id) })
        }
    }

    private func jump(to id: String) {
        Task {
            var pages = 0
            while !store.messages.contains(where: { $0.id == id }) {
                guard pages < 5, await store.loadOlder() else { return }
                pages += 1
            }
            scrollTarget = id
            try? await Task.sleep(nanoseconds: 350_000_000)
            withAnimation(.easeOut(duration: 0.15)) { flashId = id }
            Haptics.select()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            withAnimation(.easeOut(duration: 0.7)) { if flashId == id { flashId = nil } }
        }
    }

    @ViewBuilder private func jumpButton(_ messages: [ChatMessageModel]) -> some View {
        let unseen: Int = {
            guard let last = lastSeenId, let i = messages.lastIndex(where: { $0.id == last }) else { return 0 }
            return messages[(i + 1)...].filter { $0.sender_id != me }.count
        }()
        if scrolledUp {
            Button {
                Haptics.tap(); scrollTarget = "bottom"
            } label: {
                HStack(spacing: 6) {
                    if unseen > 0 {
                        Text("\(L.texts.chat.newMessages) (\(unseen))").font(.outfit(size: 12, weight: .semiBold))
                    }
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(unseen > 0 ? c.onPrimaryButton : c.primaryButton)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(Capsule().fill(unseen > 0 ? c.primaryButton : c.surface))
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
            }
            .buttonStyle(PressableStyle())
            .padding(14)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
        }
    }

    // MARK: Sheets

    @ViewBuilder private var overlays: some View {
        let s = L.texts.strings
        TbhBottomSheet(isPresented: Binding(get: { options != nil }, set: { if !$0 { options = nil } })) {
            if let target = options {
                VStack(alignment: .leading, spacing: 0) {
                    PreviewText(text: messagePreview(target), color: c.textSecondary, size: 13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.mist))
                        .padding(.bottom, 10)
                    SheetAction(icon: "arrowshape.turn.up.left", label: s.reply) {
                        options = nil; withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { editing = nil; replyTo = target }
                    }
                    if target.created_at != nil {
                        SheetAction(icon: "square.and.arrow.up", label: s.share) {
                            options = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { chatShare = .some([target.id]) }
                        }
                    }
                    if target.isSticker, target.sender_id != me, let id = target.sticker_id {
                        SheetAction(icon: "plus", label: StickerText.current.addToMine) { options = nil; addSticker(id) }
                        SheetAction(icon: "flag", label: ChatSafetyStrings.current.report, tint: c.danger) {
                            options = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { safetyAction = .report }
                        }
                    }
                    if let text = target.content, !text.isEmpty {
                        SheetAction(icon: "doc.on.doc", label: s.copyText) {
                            options = nil; UIPasteboard.general.string = text; Haptics.success(); ToastCenter.shared.show(s.copied)
                        }
                    }
                    if canEdit(target, myId: me) {
                        SheetAction(icon: "pencil", label: MessageActionStrings.get(L.language).edit) {
                            options = nil
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { replyTo = nil; editing = target }
                        }
                    }
                    if canDelete(target, myId: me) {
                        SheetAction(icon: "trash", label: L.texts.chat.delete, tint: c.danger) {
                            options = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { confirmDelete = target }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 32)
            }
        }
        TbhDialog(isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } })) {
            if let target = confirmDelete { deleteDialog(target) }
        }
        TbhBottomSheet(isPresented: Binding(get: { chatShare != nil }, set: { if !$0 { chatShare = nil } }), cornerRadius: 28) {
            if let selection = chatShare {
                ChatShareSheet(messages: store.messages, myId: me, originalMessage: store.conversation?.original_message_content,
                               initialSelection: selection) { target, image in
                    chatShare = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { share(image, to: target) }
                }
            }
        }
        TbhBottomSheet(isPresented: $showPicker, cornerRadius: 24) {
            SharePlatformPicker { target in
                showPicker = false
                guard let img = shareImage else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { share(img, to: target) }
            }
        }
        TbhBottomSheet(isPresented: $showHints, cornerRadius: 28) {
            if let oid = store.conversation?.original_message_id {
                ChatSenderHints(originalMessageId: oid) { showHints = false }
            }
        }
        ChatSafetyDialog(conversationId: conversationId, action: $safetyAction) { router.pop() }
        ShareTutorialHost(gate: tutorial, link: profile.link)
    }

    private func deleteDialog(_ target: ChatMessageModel) -> some View {
        let t = MessageActionStrings.get(L.language)
        return VStack(alignment: .leading, spacing: 10) {
            Text(t.deleteTitle).font(.outfit(size: 18, weight: .bold)).foregroundColor(c.textPrimary)
            Text(t.deleteMessage).font(.outfit(size: 14)).foregroundColor(c.textSecondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                Spacer()
                Button(L.texts.strings.cancel) { confirmDelete = nil }
                    .font(.outfit(size: 15)).foregroundColor(c.textSecondary)
                Button {
                    confirmDelete = nil
                    deleteMessage(target)
                } label: {
                    Text(L.texts.chat.delete).font(.outfit(size: 15, weight: .semiBold)).foregroundColor(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.danger))
                }
                .buttonStyle(PressableStyle())
            }
            .padding(.top, 8)
        }
    }

    // MARK: Actions

    private func saveEdit(_ target: ChatMessageModel, _ text: String) {
        Task {
            if let code = await store.editMessage(target, text: text) {
                showActionError(code)
            } else if editing?.id == target.id {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { editing = nil }
            }
        }
    }

    private func deleteMessage(_ target: ChatMessageModel) {
        Haptics.warning()
        if editing?.id == target.id { editing = nil }
        if replyTo?.id == target.id { replyTo = nil }
        Task {
            if let code = await store.deleteMessage(target) { showActionError(code) }
        }
    }

    private func showActionError(_ code: String) {
        let t = MessageActionStrings.get(L.language)
        let text: String
        switch code {
        case "edit_window_expired": text = t.editWindowExpired
        case "message_deleted", "message_not_found": text = t.gone
        default: text = L.texts.chat.actionFailed
        }
        ToastCenter.shared.show(text, error: true)
    }

    private func deleteConversation() {
        Haptics.warning()
        Task {
            if await Backend.deleteConversation(conversationId) {
                ConversationListStore.shared.retry()
                router.pop()
            } else {
                ToastCenter.shared.show(L.texts.chat.actionFailed, error: true)
            }
        }
    }

    private func addSticker(_ id: String) {
        Task {
            do {
                try await StickerStore.shared.add(id)
                Haptics.success()
                ToastCenter.shared.show(StickerText.current.added)
            } catch {
                let full = (error as? StickerError)?.isFull == true
                ToastCenter.shared.show(full ? StickerText.current.limitReached : L.texts.chat.actionFailed, error: true)
            }
        }
    }

    private func shareOriginal(_ original: String) {
        guard !generating else { return }
        generating = true
        Task {
            shareImage = await ShareCards.messageCard(original, gradient: TbhPalette.messages, userPfp: profile.profile?.pfp)
            generating = false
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

struct IdentifiedString: Identifiable { let value: String; var id: String { value } }

private struct BottomOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

extension View {
    /// Upside-down, used twice to anchor a scroll view at the bottom.
    func flipped() -> some View { scaleEffect(x: 1, y: -1, anchor: .center) }
}

// MARK: - Message row

private func bubbleShape(isMe: Bool, joinsPrevious: Bool, joinsNext: Bool) -> RoundedCorners2 {
    let top: CGFloat = joinsPrevious ? 6 : 20, bottom: CGFloat = joinsNext ? 6 : 20
    return isMe ? RoundedCorners2(tl: 20, tr: top, br: bottom, bl: 20) : RoundedCorners2(tl: top, tr: 20, br: 20, bl: bottom)
}

/// Rounded rectangle with its own radius per corner.
struct RoundedCorners2: Shape {
    var tl: CGFloat, tr: CGFloat, br: CGFloat, bl: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + tl, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - tr, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - tr, y: r.minY + tr), radius: tr, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - br))
        p.addArc(center: CGPoint(x: r.maxX - br, y: r.maxY - br), radius: br, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + bl, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + bl, y: r.maxY - bl), radius: bl, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + tl))
        p.addArc(center: CGPoint(x: r.minX + tl, y: r.minY + tl), radius: tl, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct ChatMessageRow: View {
    let message: ChatMessageModel
    let isMe: Bool
    let joinsPrevious: Bool
    let joinsNext: Bool
    let sendState: SendState?
    let localPhoto: String?
    let localVoice: String?
    let highlighted: Bool
    let onReply: () -> Void
    let onLongPress: () -> Void
    let onPhoto: (String) -> Void
    let onQuote: (String) -> Void
    let onRetry: () -> Void
    let onDelete: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var drag: CGFloat = 0
    @State private var armed = false
    @State private var appeared: Bool

    init(message: ChatMessageModel, isMe: Bool, joinsPrevious: Bool, joinsNext: Bool, sendState: SendState?,
         localPhoto: String?, localVoice: String?, highlighted: Bool,
         onReply: @escaping () -> Void, onLongPress: @escaping () -> Void, onPhoto: @escaping (String) -> Void,
         onQuote: @escaping (String) -> Void, onRetry: @escaping () -> Void, onDelete: @escaping () -> Void) {
        self.message = message; self.isMe = isMe; self.joinsPrevious = joinsPrevious; self.joinsNext = joinsNext
        self.sendState = sendState; self.localPhoto = localPhoto; self.localVoice = localVoice; self.highlighted = highlighted
        self.onReply = onReply; self.onLongPress = onLongPress; self.onPhoto = onPhoto; self.onQuote = onQuote
        self.onRetry = onRetry; self.onDelete = onDelete
        // Only brand-new bubbles pop in; rows scrolled back into view just appear.
        let fresh = sendState == .sending || abs(message.instant.timeIntervalSinceNow) < 8
        _appeared = State(initialValue: !fresh)
    }

    private var onServer: Bool { sendState == nil || sendState == .sent }

    var body: some View {
        let s = L.texts.strings
        ZStack(alignment: .leading) {
            // Swipe-to-reply hint
            let p = min(1, drag / 44)
            Image(systemName: "arrowshape.turn.up.left.fill").font(.system(size: 12, weight: .bold))
                .foregroundColor(armed ? c.onPrimaryButton : c.textTertiary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(armed ? c.primaryButton : (c.isDark ? c.surfaceStrong : Color(hex: 0xE5E5EA))))
                .scaleEffect(p).opacity(Double(p))

            HStack(spacing: 0) {
            if isMe { Spacer(minLength: 64) }
            VStack(alignment: isMe ? .trailing : .leading, spacing: 0) {
                if let quote = message.reply_to_content, !quote.isEmpty {
                    Button { if let id = message.reply_to_id { onQuote(id) } } label: {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "arrowshape.turn.up.left").font(.system(size: 11)).padding(.top, 3)
                            PreviewText(text: quote, color: c.textTertiary, size: 13, lines: 2)
                        }
                        .foregroundColor(c.textTertiary)
                        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 12)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.mist.opacity(0.7)))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, message.isSticker ? 2 : -8)
                }
                if message.isDeleted {
                    deletedBubble
                } else {
                    Group { if message.isSticker { sticker } else { bubble } }
                        .zIndex(1)
                }
                meta(s)
            }
            if !isMe { Spacer(minLength: 64) }
            }
            .frame(maxWidth: .infinity, alignment: isMe ? .trailing : .leading)
            .offset(x: drag)
        }
        .padding(.top, joinsPrevious ? 2 : 8)
        .contentShape(Rectangle())
        .simultaneousGesture(onServer && !message.isDeleted ? swipe : nil)
        .scaleEffect(appeared ? 1 : 0.6, anchor: isMe ? .bottomTrailing : .bottomLeading)
        .offset(y: appeared ? 0 : 14)
        .opacity(appeared ? 1 : 0)
        .onAppear { if !appeared { withAnimation(.spring(response: 0.42, dampingFraction: 0.68)) { appeared = true } } }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { v in
                guard v.translation.width > 0, abs(v.translation.width) > abs(v.translation.height) * 2 else { return }
                drag = min(72, v.translation.width * 0.65)
                let now = drag >= 44
                if now != armed { armed = now; if now { Haptics.medium() } }
            }
            .onEnded { _ in
                if drag >= 44 { onReply() }
                armed = false
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { drag = 0 }
            }
    }

    /// What stays, on both sides, of a message its sender deleted.
    private var deletedBubble: some View {
        Text(MessageActionStrings.get(L.language).deleted).font(.outfit(size: 14)).italic()
            .foregroundColor(c.muted)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .overlay(bubbleShape(isMe: isMe, joinsPrevious: joinsPrevious, joinsNext: joinsNext).stroke(c.muted.opacity(0.4), lineWidth: 1))
    }

    /// A sticker stands alone, without a bubble.
    private var sticker: some View {
        ChatImage(sources: [message.gif_url ?? ""])
            .frame(width: 150, height: 150)
            .background(c.primaryButton.opacity(highlighted ? 0.12 : 0))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
            .scaleEffect(highlighted ? 1.03 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.55), value: highlighted)
            .accessibilityLabel(StickerText.current.sticker)
            .onLongPressGesture(minimumDuration: 0.4) { if onServer { Haptics.medium(); onLongPress() } }
    }

    private var bubble: some View {
        let shape = bubbleShape(isMe: isMe, joinsPrevious: joinsPrevious, joinsNext: joinsNext)
        let photo = localPhoto.map { "file://" + $0 } ?? message.image_url.flatMap { $0.isEmpty ? nil : $0 }
        let gif = message.gif_url.flatMap { $0.isEmpty ? nil : $0 }
        let text = message.content.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        let voicePath = message.audio_path.flatMap { $0.isEmpty ? nil : $0 }
        let voiceFile = localVoice.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
        return VStack(alignment: .leading, spacing: 0) {
            if let photo {
                ChatMediaImage(sources: [localPhoto ?? photo], maxWidth: 230, maxHeight: 320, placeholderAspect: 3 / 4)
                    .onTapGesture { onPhoto(photo) }
            }
            if let gif { ChatMediaImage(sources: gifDisplayUrls(gif), maxWidth: 230, maxHeight: 260) }
            if voicePath != nil || voiceFile != nil {
                VoiceNoteView(id: message.id, path: voicePath, durationMs: message.audio_duration_ms, isMe: isMe, localFile: voiceFile)
            }
            if let text {
                Text(text).font(.outfit(size: 15)).lineSpacing(3)
                    .foregroundColor(isMe ? c.onPrimaryButton : c.primaryButton)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .textSelection(.enabled)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(isMe ? c.primaryButton : c.mist)
        .clipShape(shape)
        .background(shape.inset(by: -3).fill(c.primaryButton.opacity(highlighted ? 0.25 : 0)))
        .scaleEffect(highlighted ? 1.03 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: highlighted)
        .onLongPressGesture(minimumDuration: 0.4) { if onServer { Haptics.medium(); onLongPress() } }
    }

    @ViewBuilder private func meta(_ s: StringTable) -> some View {
        switch sendState {
        case .failed:
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.circle").font(.system(size: 13)).foregroundColor(c.danger)
                Text(L.texts.chat.notSent).font(.outfit(size: 11)).foregroundColor(c.danger)
                Button(L.texts.chat.retry, action: onRetry).font(.outfit(size: 12, weight: .semiBold)).foregroundColor(c.primaryButton).padding(8)
                Button(L.texts.chat.delete, action: onDelete).font(.outfit(size: 12, weight: .semiBold)).foregroundColor(c.primaryButton).padding(8)
            }
            .buttonStyle(PressableStyle())
            .transition(.opacity)
        case .sending:
            metaLine(L.texts.chat.sending, icon: "clock")
        default:
            let mine = isMe && !message.isDeleted
            let edited = message.edited_at != nil && !message.isDeleted
            if !joinsNext || edited {
                metaLine(formatMessageTime(message.created_at)
                            + (edited ? "  " + MessageActionStrings.get(L.language).edited : "")
                            + (mine ? "  " + (message.is_read ? s.read : s.sent) : ""),
                         icon: mine ? (message.is_read ? "checkmark.circle.fill" : "checkmark") : nil)
            }
        }
    }

    private func metaLine(_ text: String, icon: String?) -> some View {
        HStack(spacing: 4) {
            Text(text).font(.outfit(size: 10))
            if let icon { Image(systemName: icon).font(.system(size: 10, weight: .semibold)).transition(.scale) }
        }
        .foregroundColor(c.muted)
        .padding(.horizontal, 4).padding(.vertical, 3)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: icon)
    }
}

extension RoundedCorners2: InsettableShape {
    func inset(by amount: CGFloat) -> InsetCorners {
        InsetCorners(base: self, amount: amount)
    }
}

struct InsetCorners: InsettableShape {
    let base: RoundedCorners2
    var amount: CGFloat
    func path(in rect: CGRect) -> Path { base.path(in: rect.insetBy(dx: amount, dy: amount)) }
    func inset(by a: CGFloat) -> InsetCorners { InsetCorners(base: base, amount: amount + a) }
}

struct TypingIndicator: View {
    @Environment(\.tbh) private var c
    @State private var on = false
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(c.muted).frame(width: 7, height: 7)
                    .opacity(on ? 1 : 0.25)
                    .offset(y: on ? -2 : 1)
                    .animation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true).delay(Double(i) * 0.15), value: on)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.mist))
        .onAppear { on = true }
        .accessibilityLabel(LanguageManager.shared.texts.chat.typing)
    }
}

/// The anonymous message the chat started from, with share and invite.
struct OriginalMessageBanner: View {
    let content: String
    let generating: Bool
    let onShare: () -> Void
    let onInvite: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    var body: some View {
        let s = L.texts.strings
        VStack(spacing: 0) {
            Text(s.originalMessage.uppercased()).font(.outfit(size: 10, weight: .bold)).foregroundColor(c.muted)
            Text("\"\(content)\"").font(.outfit(size: 15, weight: .semiBold)).foregroundColor(c.primaryButton)
                .multilineTextAlignment(.center).padding(.top, 6)
            Rectangle().fill(c.divider).frame(height: 0.8).padding(.vertical, 13)
            Text(s.inviteAuthorTitle).font(.outfit(size: 13, weight: .bold)).foregroundColor(c.primaryButton).multilineTextAlignment(.center)
            Text(s.inviteAuthorSub).font(.outfit(size: 12)).foregroundColor(c.textTertiary).multilineTextAlignment(.center).padding(.top, 4)
            HStack(spacing: 8) {
                bannerButton("square.and.arrow.up", s.shareCard, dark: true, busy: generating, onShare)
                bannerButton("person.fill", s.inviteContactsTitle, dark: false, busy: false, onInvite)
            }
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.surfaceVariant))
        .padding(.vertical, 10)
    }

    private func bannerButton(_ icon: String, _ label: String, dark: Bool, busy: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                Text(label).font(.outfit(size: 13, weight: .bold)).lineLimit(1)
            }
            .foregroundColor(dark ? c.onPrimaryButton : c.primaryButton)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Capsule().fill(dark ? c.primaryButton : c.surfaceStrong))
            .loadingShimmer(busy, highlight: Color(hex: 0x4A4A50))
            .clipShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .disabled(busy)
    }
}

/// "Who sent this?" hints from inside a chat: loads the original message and shows the insights.
struct ChatSenderHints: View {
    let originalMessageId: String
    let onClose: () -> Void
    @State private var message: Message?
    @State private var location: String?
    @State private var count = 1
    @State private var sender: SenderInsightUser?

    var body: some View {
        SenderInsightsContent(message: message, approxLocation: location ?? LanguageManager.shared.texts.ui.approxArea,
                              senderCount: count, senderUser: sender, onClose: onClose, onStartChat: { _ in onClose() })
            .task {
                guard let m = await Backend.fetchMessage(originalMessageId) else { return }
                message = m
                location = await approximateLocation(for: m)
                if let ip = m.ip_address, !ip.isEmpty {
                    count = await Backend.senderMessageCount(ip: ip, toUser: m.to_user)
                }
                sender = await Backend.messageSender(m.effectiveMessageId)
            }
    }
}

/// Reaches the UIScrollView behind a SwiftUI ScrollView: dragging the chat hides the keyboard
/// (iOS 15 has no scrollDismissesKeyboard), and the scroll stays smooth with no bounce delay on taps.
struct ScrollViewTuner: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: .zero)
        v.isUserInteractionEnabled = false
        DispatchQueue.main.async { Self.tune(from: v) }
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async { Self.tune(from: uiView) }
    }
    private static func tune(from v: UIView) {
        var p = v.superview
        while let cur = p, !(cur is UIScrollView) { p = cur.superview }
        guard let sv = p as? UIScrollView else { return }
        sv.keyboardDismissMode = .onDrag
        sv.delaysContentTouches = false
    }
}
