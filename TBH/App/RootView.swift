import SwiftUI

struct RootView: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.tbh) private var c

    var body: some View {
        ZStack {
            c.background.ignoresSafeArea()
            rootScreen
                .id(rootKey)
                // A pushed screen covers the root: stop its looping animations meanwhile.
                .environment(\.animationsPaused, !router.stack.isEmpty)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 1.04)),
                    removal: .opacity.combined(with: .scale(scale: 0.97))))
            PushStackView()
            ToastHost()
        }
    }

    private var rootKey: String {
        switch router.root {
        case .loading: return "loading"
        case .offline: return "offline"
        case .auth: return "auth"
        case .postSignup: return "postSignup"
        case .questions: return "questions"
        case .finale: return "finale"
        case .main: return "main"
        }
    }

    @ViewBuilder private var rootScreen: some View {
        switch router.root {
        case .loading: LogoPage()
        case .offline: OfflineScreen()
        case .auth: AuthScreen()
        case .postSignup: PostSignupFlow()
        case .questions: OnboardingQuestionsScreen()
        case .finale(let platform): OnboardingFinale(preferredPlatform: platform)
        case .main: MainScreen()
        }
    }
}

/// Screens pushed on top of the root, with the iOS push animation (new screen from the right,
/// the one below drifts left and dims) and an interactive swipe from the left edge to go back.
struct PushStackView: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.tbh) private var c
    @State private var dragX: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(Array(router.stack.enumerated()), id: \.element.id) { index, route in
                    let isTop = index == router.stack.count - 1
                    screen(for: route)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .background(c.background.ignoresSafeArea())
                        .offset(x: isTop ? dragX : (index == router.stack.count - 2 ? -geo.size.width / 3 * (1 - dragX / geo.size.width) : -geo.size.width / 3))
                        .shadow(color: .black.opacity(isTop ? 0.12 : 0), radius: 12, x: -4)
                        .transition(.move(edge: .trailing))
                        .zIndex(Double(index + 1))
                        .overlay(edgeSwipe(width: geo.size.width).opacity(isTop ? 1 : 0), alignment: .leading)
                }
            }
        }
        .ignoresSafeArea(.keyboard)
    }

    private func edgeSwipe(width: CGFloat) -> some View {
        Color.clear
            .frame(width: 22)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .global)
                    .onChanged { v in dragX = max(0, v.translation.width) }
                    .onEnded { v in
                        if v.translation.width > width / 3 || v.predictedEndTranslation.width > width / 2 {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.95)) { dragX = width }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                var t = Transaction(); t.disablesAnimations = true
                                withTransaction(t) { if !router.stack.isEmpty { router.stack.removeLast() }; dragX = 0 }
                            }
                        } else {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragX = 0 }
                        }
                    }
            )
    }

    @ViewBuilder private func screen(for route: PushRoute) -> some View {
        switch route {
        case .sender(let slug): SendMessageScreen(slug: slug)
        case .readMessage(let m): ReadMessageScreen(message: m)
        case .settings: SettingsScreen()
        case .inviteContacts(let original): InviteContactsScreen(originalContent: original)
        case .chat(let id): ChatThreadScreen(conversationId: id)
        }
    }
}

