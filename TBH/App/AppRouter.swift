import SwiftUI
import Supabase

/// Android IntroPage.kt AuthState.
public enum AuthState: Equatable {
    case loading, notAuthenticated, noProfile, withProfile, offline
}

/// Full-screen roots (Android nav routes that clear the back stack).
public enum RootRoute: Equatable {
    case loading, offline, auth, postSignup, questions, finale(platform: String?), main
}

/// Screens pushed on top of a root (Android routes reached with navigate()).
public enum PushRoute: Equatable, Identifiable {
    case sender(slug: String)
    case readMessage(Message)
    case settings
    case inviteContacts(originalContent: String?)
    case chat(conversationId: String)

    public var id: String {
        switch self {
        case .sender(let s): return "sender/\(s)"
        case .readMessage(let m): return "read/\(m.effectiveMessageId)"
        case .settings: return "settings"
        case .inviteContacts: return "invite"
        case .chat(let id): return "chat/\(id)"
        }
    }
}

/// Port of Android `AuthWrapper`: watches the Supabase session, decides where the user belongs,
/// and keeps onboarding from being interrupted by token refreshes.
@MainActor
public final class AppRouter: ObservableObject {
    public static let shared = AppRouter()

    @Published public private(set) var root: RootRoute = .loading
    @Published public var stack: [PushRoute] = []
    @Published public private(set) var authState: AuthState = .loading
    /// Slug of a tapped tbht.link/send/<slug> link waiting to be opened.
    @Published public var pendingSendSlug: String?
    /// Main tab to open (from a notification tap): "inbox" or "chat".
    @Published public var pendingMainTab: String?

    private var lastAuthenticated: AuthState?
    private var watchTask: Task<Void, Never>?
    private var lastSession: Session?
    private var sawFirstEvent = false

    public func start() {
        guard watchTask == nil else { return }
        watchTask = Task { [weak self] in
            for await (event, session) in SB.client.auth.authStateChanges {
                guard let self else { return }
                await self.handle(event: event, session: session)
            }
        }
        Task { [weak self] in
            // Offline / online flips re-evaluate, like Android's isOnline key.
            for await online in NetworkMonitor.shared.$isConnected.removeDuplicates().dropFirst().values {
                guard let self, self.sawFirstEvent else { continue }
                if (online && self.authState == .offline) || (!online && self.authState == .loading) {
                    await self.handle(event: .tokenRefreshed, session: self.lastSession)
                }
            }
        }
    }

    private func handle(event: AuthChangeEvent, session: Session?) async {
        sawFirstEvent = true
        lastSession = session
        let online = NetworkMonitor.shared.isConnected
        let cached = LocalUserStore.cachedProfile
        let hasCached = !(cached?.username ?? "").isEmpty
        let new: AuthState

        if !online {
            new = hasCached ? .withProfile : (lastAuthenticated ?? .offline)
        } else if let session {
            let uid = session.user.id.uuidString.lowercased()
            let hasLocal = LocalUserStore.hasCompletedProfile(uid)
            var has: Bool
            do { has = try await Backend.hasProfile(uid) } catch { has = hasLocal || hasCached }
            // A cached profile from another account must not count.
            let cachedIsMine = cached?.user_id == uid && hasCached
            if has || hasLocal || cachedIsMine { new = .withProfile }
            else { new = NetworkMonitor.shared.isConnected ? .noProfile : .offline }
            lastAuthenticated = new
            Task.detached { await Backend.syncUserIpAddress(uid) }
            if let token = LocalUserStore.pushToken { Task.detached { await Backend.updatePushToken(token, userId: uid) } }
        } else {
            // supabase-swift only reports no session after a real sign-out or an invalid refresh
            // token (no blips during refresh like the Kotlin SDK), so go to sign-in.
            lastAuthenticated = nil
            new = .notAuthenticated
        }
        setAuthState(new)
    }

    private func setAuthState(_ s: AuthState) {
        authState = s
        let dest: RootRoute
        switch s {
        case .withProfile: dest = .main
        case .noProfile: dest = .postSignup
        case .notAuthenticated: dest = .auth
        case .offline: dest = .offline
        case .loading: dest = .loading
        }
        // App killed after the username step: resume at the photo step.
        if dest == .main, root == .loading, LocalUserStore.isOnboardingPending {
            go(.postSignup); return
        }
        let inOnboarding: Bool = {
            switch root { case .postSignup, .questions, .finale: return true; default: return false }
        }()
        if (dest == .main || dest == .offline) && inOnboarding { return }
        if dest != root { go(dest) }
        if s == .notAuthenticated { stack.removeAll { if case .sender = $0 { return false }; return true } }
        if s == .notAuthenticated { MessageStore.shared.reset(); ProfileStore.shared.reset(); ConversationListStore.shared.reset() }
        openPendingSendIfReady()
    }

    public func go(_ r: RootRoute) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) {
            root = r
            stack.removeAll { if case .sender = $0 { return false }; return true }
        }
    }

    public func push(_ r: PushRoute) {
        Haptics.soft()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) {
            // A second send link replaces the first send screen.
            if case .sender = r { stack.removeAll { if case .sender = $0 { return true }; return false } }
            stack.append(r)
        }
    }

    public func pop() {
        guard !stack.isEmpty else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.92)) { _ = stack.removeLast() }
    }

    /// Swaps the top screen for another (Android navigate with popUpTo inclusive).
    public func replaceTop(_ r: PushRoute) {
        Haptics.soft()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) {
            if !stack.isEmpty { stack.removeLast() }
            stack.append(r)
        }
    }

    public func popToRoot() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.92)) { stack.removeAll() }
    }

    // MARK: Deep links

    /// tbht.link / tbhonest.net /send/<slug>, or tbh-app://send/<slug> (the web page's "Open in app" button).
    public static func sendSlug(from url: URL) -> String? {
        if url.scheme?.lowercased() == "tbh-app", url.host?.lowercased() == "send" {
            let slug = sanitizeSlug(url.pathComponents.filter { $0 != "/" }.first ?? "")
            return slug.isEmpty ? nil : slug
        }
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased(),
              ["tbht.link", "www.tbht.link", "tbhonest.net", "www.tbhonest.net"].contains(host) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2, parts[0].lowercased() == "send" else { return nil }
        let slug = sanitizeSlug(parts[1])
        return slug.isEmpty ? nil : slug
    }

    public func handle(url: URL) {
        if url.scheme == "tbh-app", url.host?.lowercased() != "send" {
            SB.client.auth.handle(url)
            return
        }
        if let slug = Self.sendSlug(from: url) {
            pendingSendSlug = slug
            openPendingSendIfReady()
        }
    }

    private func openPendingSendIfReady() {
        guard let slug = pendingSendSlug, authState != .loading, authState != .offline else { return }
        pendingSendSlug = nil
        push(.sender(slug: slug))
    }
}
