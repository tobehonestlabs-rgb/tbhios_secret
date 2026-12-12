import SwiftUI

/// Home: Play (share link) · Messages · Chat, swiped sideways (Android MainScreen.kt).
struct MainScreen: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var L = LanguageManager.shared
    @ObservedObject private var gradient = GradientStore.shared
    @ObservedObject private var inbox = MessageStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.tbh) private var c
    @Environment(\.animationsPaused) private var covered
    @State private var page = 0
    @Namespace private var tabNS

    var body: some View {
        VStack(spacing: 0) {
            topBar
            TabView(selection: $page) {
                ShareLinkPage().tag(0)
                    .environment(\.animationsPaused, covered || page != 0)
                InboxPage(onShareLink: { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { page = 0 } }).tag(1)
                    .environment(\.animationsPaused, covered || page != 1)
                ChatPage().tag(2)
                    .environment(\.animationsPaused, covered || page != 2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea(edges: .bottom)
        }
        .background(
            LinearGradient(colors: c.isDark
                           ? [Color(hex: 0x0B0B0F), Color(hex: 0x111116), Color(hex: 0x17171C), Color(hex: 0x150F12)]
                           : [.white, Color(hex: 0xF6F6F6), Color(hex: 0xE0E0E0), Color(hex: 0xFFF3F3)],
                           startPoint: .bottomLeading, endPoint: .topTrailing)
            .ignoresSafeArea()
        )
        .onChange(of: page) { _ in Haptics.select() }
        .onChange(of: router.pendingMainTab) { tab in
            guard let tab else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.88)) { page = tab == "chat" ? 2 : 1 }
            router.pendingMainTab = nil
        }
        .onAppear { ProfileStore.shared.load(); inbox.start() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { inbox.start(); ConversationListStore.shared.start() }
            else if phase == .background { inbox.pause(); ConversationListStore.shared.stop() }
        }
    }

    private var topBar: some View {
        let s = L.texts.strings
        return HStack(spacing: 22) {
            tab(s.tabPlay, 0)
            tab(s.tabMessages, 1, dot: inbox.hasUnread)
            tab(s.tabChat, 2)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func tab(_ title: String, _ i: Int, dot: Bool = false) -> some View {
        Button {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { page = i }
        } label: {
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.outfit(size: 20, weight: page == i ? .bold : .medium))
                        .foregroundColor(c.textPrimary.opacity(page == i ? 1 : 0.4))
                    if dot { UnreadDot().transition(.scale.combined(with: .opacity)) }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.55), value: dot)
                ZStack {
                    if page == i {
                        Capsule().fill(c.textPrimary).frame(width: 18, height: 3)
                            .matchedGeometryEffect(id: "tab", in: tabNS)
                    } else {
                        Capsule().fill(.clear).frame(width: 18, height: 3)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Red dot next to "Messages" while something is unread, with a soft pulse.
private struct UnreadDot: View {
    @State private var pulse = false
    var body: some View {
        Circle().fill(TbhPalette.red).frame(width: 7, height: 7)
            .background(Circle().fill(TbhPalette.red.opacity(0.4)).scaleEffect(pulse ? 2.4 : 1).opacity(pulse ? 0 : 1))
            .loopWhileVisible { withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulse = true } } stop: { pulse = false }
    }
}
