import SwiftUI

private let newConversationMarker = "Nouvelle conversation" // stored by the server side

extension ConversationModel {
    fileprivate var lastMessageOrNil: String? {
        guard let l = last_message, !l.trimmingCharacters(in: .whitespaces).isEmpty, l != newConversationMarker else { return nil }
        return l
    }
    /// Row and sheet title: in Secret mode the person's @username, otherwise the nickname or the original message.
    func chatTitle(isSecret: Bool, customName: String?, fallback: String) -> String {
        let base = (original_message_content?.isEmpty == false ? original_message_content : nil) ?? lastMessageOrNil ?? fallback
        if isSecret { return interlocutor_username.flatMap { $0.isEmpty ? nil : "@\($0)" } ?? base }
        return customName ?? base
    }
    fileprivate func subtitle(isSecret: Bool) -> String? {
        if let l = lastMessageOrNil, l != original_message_content { return l }
        if isSecret, let o = original_message_content, !o.isEmpty { return o }
        return nil
    }
    /// Secret: I wrote first (I know who they are). Inbox: I received the anonymous message.
    func isSecret(for me: String) -> Bool { participant_2 == me && participant_1 != me }
}

/// Chat tab: Inbox / Secret pill, conversation rows, long-press options (Android ChatPage.kt).
struct ChatPage: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var store = ConversationListStore.shared
    @ObservedObject private var profile = ProfileStore.shared
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var secretMode = false
    @State private var prefsVersion = 0
    @State private var optionsFor: ConversationModel?
    @State private var renaming: ConversationModel?
    @State private var safetyFor: String?
    @State private var safetyAction: ChatSafetyAction?
    @State private var showPlus = false

    private var shown: [ConversationModel] {
        _ = prefsVersion
        let me = store.userId
        let fav = ChatPreferences.favorites
        return store.conversations.filter { $0.isSecret(for: me) == secretMode }.sorted { a, b in
            let fa = fav.contains(a.id), fb = fav.contains(b.id)
            if fa != fb { return fa }
            return (a.last_message_at ?? a.created_at ?? "") > (b.last_message_at ?? b.created_at ?? "")
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                if store.loading && store.conversations.isEmpty {
                    ConversationListShimmer().padding(.top, 60)
                } else if store.failed && store.conversations.isEmpty {
                    ChatLoadError { store.retry() }.frame(maxHeight: .infinity)
                } else if shown.isEmpty {
                    empty.frame(maxHeight: .infinity).transition(.opacity)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(shown.enumerated()), id: \.element.id) { i, conv in
                                ConversationRow(conversation: conv, me: store.userId, secret: secretMode, index: i,
                                                prefsVersion: prefsVersion) {
                                    router.push(.chat(conversationId: conv.id))
                                } onLongPress: {
                                    Haptics.medium(); optionsFor = conv
                                }
                                .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .top)),
                                                        removal: .opacity.combined(with: .scale(scale: 0.92))))
                            }
                        }
                        .padding(.top, 64).padding(.bottom, 100)
                    }
                    .refreshable { await store.refreshNow() }
                    .id(secretMode)
                    .transition(.asymmetric(insertion: .move(edge: secretMode ? .trailing : .leading).combined(with: .opacity),
                                            removal: .opacity))
                }
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.86), value: secretMode)

            ModePill(secret: $secretMode).padding(.top, 10)

            if AppFeatures.proEnabled && !profile.isPremium {
                VStack { Spacer(); ShimmeringWhoSentButton { showPlus = true }.padding(.bottom, 12) }
            }

            TbhBottomSheet(isPresented: Binding(get: { optionsFor != nil }, set: { if !$0 { optionsFor = nil } })) {
                if let conv = optionsFor { options(conv) }
            }
            TbhDialog(isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                if let conv = renaming {
                    RenameConversation(conversation: conv) { name, avatar in
                        ChatPreferences.setCustomName(conv.id, name)
                        if let avatar { ChatPreferences.setAvatar(conv.id, avatar) }
                        prefsVersion += 1
                        renaming = nil
                    } onCancel: { renaming = nil }
                }
            }
            ChatSafetyDialog(conversationId: safetyFor ?? "", action: $safetyAction)
        }
        .sheet(isPresented: $showPlus) { TBHPlusSheet() }
        .onAppear { store.start() }
        .onChange(of: secretMode) { _ in Haptics.select() }
        .animation(.spring(response: 0.45, dampingFraction: 0.86), value: shown.map(\.id))
    }

    private var empty: some View {
        let s = L.texts.strings
        return VStack(spacing: 0) {
            ZStack {
                Circle().fill(c.mist)
                Image(systemName: secretMode ? "lock" : "bubble.left").font(.system(size: 24)).foregroundColor(c.primaryButton)
            }
            .frame(width: 64, height: 64)
            Text(s.noConversationsYet).font(.outfit(size: 18, weight: .bold)).foregroundColor(c.primaryButton).padding(.top, 16)
            Text(s.openAMessage).font(.outfit(size: 13)).foregroundColor(c.textTertiary).multilineTextAlignment(.center).padding(.top, 6)
        }
        .padding(.horizontal, 32)
    }

    @ViewBuilder private func options(_ conv: ConversationModel) -> some View {
        let s = L.texts.strings
        let fav = ChatPreferences.favorites.contains(conv.id)
        VStack(alignment: .leading, spacing: 0) {
            Text(conv.chatTitle(isSecret: secretMode, customName: ChatPreferences.customName(conv.id), fallback: s.newMessage))
                .font(.outfit(size: 18, weight: .bold)).foregroundColor(c.primaryButton).lineLimit(1)
                .padding(.bottom, 16)
            if !secretMode {
                Text(s.chooseAvatar).font(.outfit(size: 13, weight: .semiBold)).foregroundColor(c.muted).padding(.bottom, 10)
                AvatarPicker(selected: ChatPreferences.avatar(conv.id), size: 54) { key in
                    ChatPreferences.setAvatar(conv.id, key); prefsVersion += 1; Haptics.select()
                }
                Rectangle().fill(c.divider).frame(height: 0.8).padding(.top, 16).padding(.bottom, 6)
            }
            SheetAction(icon: fav ? "heart.fill" : "heart", label: fav ? s.removeFromFavorites : s.addToFavorites) {
                ChatPreferences.toggleFavorite(conv.id); prefsVersion += 1; optionsFor = nil; Haptics.success()
            }
            if !secretMode {
                SheetAction(icon: "pencil", label: s.renameConversation) {
                    optionsFor = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { renaming = conv }
                }
            }
            Rectangle().fill(c.divider).frame(height: 0.8).padding(.vertical, 6)
            SheetAction(icon: "flag", label: ChatSafetyStrings.current.report, tint: c.danger) { askSafety(.report, conv.id) }
            SheetAction(icon: "nosign", label: ChatSafetyStrings.current.block, tint: c.danger) { askSafety(.block, conv.id) }
            SheetAction(icon: "trash", label: s.deleteConversation, tint: c.danger) {
                optionsFor = nil; Haptics.warning(); store.delete(conv.id)
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 32)
        .id(prefsVersion)
    }

    private func askSafety(_ action: ChatSafetyAction, _ id: String) {
        optionsFor = nil
        safetyFor = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { safetyAction = action }
    }
}

/// Inbox / Secret switch with a sliding thumb; turns dark in Secret mode.
private struct ModePill: View {
    @Binding var secret: Bool
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @Namespace private var ns

    var body: some View {
        let s = L.texts.strings
        HStack(spacing: 0) {
            option(s.chatModeInbox, selected: !secret, light: false) { secret = false }
            option(s.chatModeSecret, selected: secret, light: true) { secret = true }
        }
        .padding(3)
        .frame(width: 208, height: 42)
        .background(Capsule().fill(secret ? Color(hex: 0x1C1C20) : c.surfaceStrong))
        .overlay(Capsule().stroke(secret ? Color(hex: 0x2C2C32) : c.border, lineWidth: 1))
        .shadow(color: .black.opacity(0.13), radius: 6, y: 2)
        .animation(.spring(response: 0.38, dampingFraction: 0.78), value: secret)
    }

    private func option(_ title: String, selected: Bool, light: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                if selected {
                    Capsule().fill(secret ? Color(hex: 0x0D0D0D) : c.surface)
                        .shadow(color: .black.opacity(secret ? 0.3 : 0.12), radius: secret ? 4 : 2, y: 1)
                        .matchedGeometryEffect(id: "thumb", in: ns)
                }
                Text(title).font(.outfit(size: 13.5, weight: selected ? .bold : .medium))
                    .foregroundColor(selected ? (light ? .white : c.textPrimary) : c.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct ConversationRow: View {
    let conversation: ConversationModel
    let me: String
    let secret: Bool
    let index: Int
    let prefsVersion: Int
    let onTap: () -> Void
    let onLongPress: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var appeared = false

    var body: some View {
        let s = L.texts.strings
        let unread = conversation.last_sender_id != nil && conversation.last_sender_id != me
        let fav = ChatPreferences.favorites.contains(conversation.id)
        let avatar = ChatPreferences.avatar(conversation.id)
        Button(action: onTap) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(c.mist)
                    if secret, let pfp = conversation.interlocutor_pfp, !pfp.isEmpty {
                        ChatImage(sources: [pfp], showRetry: false)
                    } else if !secret, let avatar {
                        Image(avatar).resizable().scaledToFill()
                    } else {
                        Image("message_read__1").resizable().scaledToFit().frame(width: 24, height: 24)
                    }
                }
                .frame(width: 44, height: 44).clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        PreviewText(text: conversation.chatTitle(isSecret: secret, customName: ChatPreferences.customName(conversation.id), fallback: s.newMessage),
                                    color: c.primaryButton, size: 15, weight: unread ? .bold : .semiBold)
                        if fav { Image(systemName: "heart.fill").font(.system(size: 11)).foregroundColor(c.primaryButton) }
                    }
                    PreviewText(text: conversation.subtitle(isSecret: secret) ?? s.noMessagesYet,
                                color: unread ? c.textSecondary : c.textTertiary, size: 12, weight: unread ? .medium : .regular)
                }
                Spacer(minLength: 10)
                VStack(alignment: .trailing, spacing: 6) {
                    Text(formatTimeAgo(conversation.last_message_at ?? conversation.created_at))
                        .font(.outfit(size: 11, weight: unread ? .semiBold : .regular))
                        .foregroundColor(unread ? c.danger : c.textTertiary)
                    if unread { Circle().fill(c.danger).frame(width: 8, height: 8).transition(.scale) }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in onLongPress() })
        .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 12)
        .onAppear {
            guard !appeared else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.82).delay(min(Double(index), 8) * 0.035)) { appeared = true }
        }
    }
}

struct AvatarPicker: View {
    let selected: String?
    let size: CGFloat
    let onSelect: (String) -> Void
    @Environment(\.tbh) private var c
    var body: some View {
        HStack {
            ForEach(ChatPreferences.avatars, id: \.self) { key in
                let on = selected == key
                Button { onSelect(key) } label: {
                    Image(key).resizable().scaledToFill()
                        .frame(width: size - (on ? 6 : 0), height: size - (on ? 6 : 0))
                        .clipShape(Circle())
                        .frame(width: size, height: size)
                        .overlay(Circle().stroke(on ? c.primaryButton : c.border, lineWidth: on ? 2.5 : 1))
                        .scaleEffect(on ? 1.06 : 1)
                        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: on)
                }
                .buttonStyle(PressableStyle(scale: 0.9))
                if key != ChatPreferences.avatars.last { Spacer(minLength: 0) }
            }
        }
    }
}

private struct RenameConversation: View {
    let conversation: ConversationModel
    let onSave: (String, String?) -> Void
    let onCancel: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var name = ""
    @State private var avatar: String?

    var body: some View {
        let s = L.texts.strings
        VStack(alignment: .leading, spacing: 0) {
            Text(s.renameConversation).font(.outfit(size: 17, weight: .bold)).foregroundColor(c.textPrimary)
            Text(s.chooseAvatar).font(.outfit(size: 13)).foregroundColor(c.textTertiary).padding(.top, 14).padding(.bottom, 10)
            AvatarPicker(selected: avatar, size: 46) { avatar = $0; Haptics.select() }
            Text(s.enterAName).font(.outfit(size: 13)).foregroundColor(c.textTertiary).padding(.top, 16).padding(.bottom, 8)
            TextField(L.texts.chat.namePlaceholder, text: $name)
                .font(.outfit(size: 16)).foregroundColor(c.textPrimary)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(c.border, lineWidth: 1))
            HStack {
                Spacer()
                Button(s.cancel, action: onCancel).font(.outfit(size: 15)).foregroundColor(c.textTertiary).padding(10)
                Button(s.save) { Haptics.success(); onSave(name.trimmingCharacters(in: .whitespaces), avatar) }
                    .font(.outfit(size: 15, weight: .bold)).foregroundColor(c.textPrimary).padding(10)
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 8)
        }
        .onAppear {
            name = ChatPreferences.customName(conversation.id) ?? conversation.original_message_content ?? ""
            avatar = ChatPreferences.avatar(conversation.id)
        }
    }
}
