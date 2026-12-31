import SwiftUI

/// Signed-in user's profile, cached first then refreshed (Android ProfileViewModel).
@MainActor
final class ProfileStore: ObservableObject {
    static let shared = ProfileStore()
    @Published private(set) var profile: UserProfile? = LocalUserStore.cachedProfile
    @Published private(set) var loading = false

    var link: String { "https://tbht.link/send/\(profile?.cleanSlug ?? "")" }
    var isPremium: Bool { profile?.isPremium == true || LocalUserStore.isSubscriptionActive || StoreKitManager.shared.isProActive }

    func load() {
        guard let uid = SB.currentUserId else { return }
        if profile == nil || profile?.user_id != uid { profile = LocalUserStore.cachedProfile.flatMap { $0.user_id == uid ? $0 : nil } }
        loading = profile == nil
        Task {
            if let p = try? await Backend.fetchProfile(uid) {
                LocalUserStore.save(p)
                LocalUserStore.setHasCompletedProfile(uid, true)
                withAnimation(.easeOut(duration: 0.25)) { self.profile = p }
            }
            self.loading = false
        }
    }

    func update(_ change: (inout UserProfile) -> Void) {
        guard var p = profile else { return }
        change(&p); profile = p; LocalUserStore.save(p)
    }

    func reset() { profile = nil }
}
