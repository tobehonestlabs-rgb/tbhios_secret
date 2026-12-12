import SwiftUI

/// Messages tab (Android MessageListScreen).
struct InboxPage: View {
    var onShareLink: () -> Void
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var store = MessageStore.shared
    @ObservedObject private var profile = ProfileStore.shared
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var showPlus = false

    var body: some View {
        ZStack(alignment: .bottom) {
            if store.messages.isEmpty {
                if store.loadedOnce {
                    InboxSharePrompt(link: profile.link, onShareLink: onShareLink, fillScreen: true)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else {
                    skeleton.transition(.opacity)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        if !store.hasRealMessage {
                            InboxSharePrompt(link: profile.link, onShareLink: onShareLink, fillScreen: false)
                        }
                        ForEach(Array(store.messages.enumerated()), id: \.element.effectiveMessageId) { i, msg in
                            MessageRow(message: msg, index: i) {
                                router.push(.readMessage(msg))
                                if !msg.isRead { store.markAsRead(msg) }
                            }
                            .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                    removal: .opacity.combined(with: .scale(scale: 0.9))))
                            Rectangle().fill(c.divider).frame(height: 0.8).padding(.horizontal, 20)
                        }
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 100)
                }
                .refreshable { await store.refresh() }
            }

            if AppFeatures.proEnabled && !profile.isPremium && store.hasRealMessage {
                ShimmeringWhoSentButton { showPlus = true }
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $showPlus) { TBHPlusSheet() }
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: store.messages.isEmpty)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: store.hasRealMessage)
    }

    private var skeleton: some View {
        VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { _ in
                HStack(spacing: 14) {
                    Circle().fill(c.shimmerBase).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 6) {
                        RoundedRectangle(cornerRadius: 5).fill(c.shimmerBase).frame(width: 150, height: 14)
                        RoundedRectangle(cornerRadius: 5).fill(c.shimmerBase).frame(width: 80, height: 10)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
            }
            Spacer()
        }
        .loadingShimmer(true)
    }
}

/// Rows that already slid in once this launch; scrolling back to them shows them at once.
@MainActor private var animatedInboxRows = Set<String>()

/// One inbox row (Android MessageCard): monkey icon, preview, locked blurred thumbnail for unread photos.
struct MessageRow: View {
    let message: Message
    var index: Int = 0
    let onTap: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var appeared = false
    @MainActor private var shown: Bool { appeared || animatedInboxRows.contains(message.effectiveMessageId) }

    var body: some View {
        let s = L.texts.strings
        let unread = !message.isRead
        Button(action: onTap) {
            HStack(spacing: 0) {
                Image(unread ? "monkey_blind" : "monkey_see")
                    .resizable().scaledToFit().frame(width: 44, height: 44)
                    .scaleEffect(unread ? 1 : 0.94)
                    .animation(.spring(response: 0.4, dampingFraction: 0.5), value: unread)
                    .padding(.trailing, 14)
                VStack(alignment: .leading, spacing: 1) {
                    if unread {
                        Text(s.newMessage).font(.outfit(size: 16, weight: .bold)).foregroundColor(Color(hex: 0xFA6184))
                        Text(s.tapToRead).font(.outfit(size: 12)).foregroundColor(c.textTertiary)
                    } else {
                        Text(message.cleanTextContent.isEmpty ? s.newMessage : message.cleanTextContent)
                            .font(.outfit(size: 15, weight: .medium)).foregroundColor(c.textPrimary).lineLimit(1)
                        Text(timeAgo(message.created_at)).font(.outfit(size: 11)).foregroundColor(c.textTertiary)
                    }
                }
                Spacer(minLength: 10)
                if message.isImage, let url = message.resolvedImageUrl, !url.isEmpty {
                    ZStack {
                        RemoteImage(url: url) { c.surfaceStrong }
                            .frame(width: 52, height: 52)
                            .blur(radius: unread ? 8 : 0)
                        if unread {
                            Color.black.opacity(0.28)
                            Image(systemName: "lock.fill").font(.system(size: 14, weight: .semibold)).foregroundColor(.white)
                        }
                    }
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(c.border)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 14)
        .onAppear {
            guard !shown else { appeared = true; return }
            animatedInboxRows.insert(message.effectiveMessageId)
            withAnimation(.spring(response: 0.5, dampingFraction: 0.82).delay(min(Double(index), 8) * 0.035)) { appeared = true }
        }
    }
}

/// Row press: highlight plus a small squash, like Android's 0.96 spring.
struct RowPressStyle: ButtonStyle {
    @Environment(\.tbh) private var c
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? c.surfaceStrong : Color.clear)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { if $0 { Haptics.tap() } }
    }
}

/// Floating "Who sent this?" button with a sweeping shine (Android ShimmeringWhoSentButton).
struct ShimmeringWhoSentButton: View {
    let action: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var sweep = false

    var body: some View {
        Button(action: { Haptics.medium(); action() }) {
            HStack(spacing: 8) {
                Text("👀").font(.system(size: 18))
                Text(L.texts.strings.whoSentThis).font(.outfit(size: 16, weight: .bold)).foregroundColor(c.onPrimaryButton)
            }
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(
                GeometryReader { g in
                    ZStack {
                        Capsule().fill(c.primaryButton)
                        LinearGradient(colors: [.clear, c.onPrimaryButton.opacity(0.3), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 140)
                            .rotationEffect(.degrees(18))
                            .offset(x: sweep ? g.size.width : -g.size.width)
                    }
                    .clipShape(Capsule())
                }
            )
            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 24)
        .loopWhileVisible {
            withAnimation(.linear(duration: 1.8).repeatForever(autoreverses: false)) { sweep = true }
        } stop: { sweep = false }
    }
}

/// Empty-inbox prompt shown until the first real anonymous message (Android InboxSharePrompt).
struct InboxSharePrompt: View {
    let link: String?
    let onShareLink: (() -> Void)?
    let fillScreen: Bool
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var copied = false
    @State private var float = false

    var body: some View {
        let s = InboxShareStrings.get(L.language)
        VStack(spacing: 0) {
            if fillScreen { Spacer() }
            if fillScreen {
                Image("monkey_blind").resizable().scaledToFit().frame(width: 76, height: 76)
                    .offset(y: float ? -6 : 4)
                    .rotationEffect(.degrees(float ? -4 : 4))
                    .padding(.bottom, 14)
                    .loopWhileVisible { withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { float = true } } stop: { float = false }
            }
            Text(s.title).font(.outfit(size: 20, weight: .bold)).foregroundColor(c.textPrimary).multilineTextAlignment(.center)
            Text(s.body).font(.outfit(size: 14)).foregroundColor(c.textTertiary).multilineTextAlignment(.center).padding(.top, 6)
            Spacer().frame(height: 20)
            if let onShareLink {
                Button(action: onShareLink) {
                    Text(s.shareButton).font(.outfit(size: 16, weight: .bold)).foregroundColor(c.onPrimaryButton)
                        .frame(maxWidth: .infinity).frame(height: 54)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(c.primaryButton))
                }
                .buttonStyle(PressableStyle())
            }
            if let link, !link.isEmpty {
                Button {
                    Backend.markSharing(source: "copy_link_inbox")
                    UIPasteboard.general.string = link
                    Haptics.success()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { copied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { copied = false } }
                } label: {
                    HStack(spacing: 6) {
                        if copied { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).transition(.scale.combined(with: .opacity)) }
                        Text(copied ? s.copied : s.copyLink).font(.outfit(size: 15, weight: .medium))
                    }
                    .foregroundColor(c.textPrimary)
                    .frame(maxWidth: .infinity).frame(height: 50)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(c.divider, lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 10)
            }
            if fillScreen { Spacer(); Spacer() }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, fillScreen ? 0 : 20)
    }
}
