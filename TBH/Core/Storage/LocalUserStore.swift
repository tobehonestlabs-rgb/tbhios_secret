import Foundation

/// Small local cache, same keys and behaviour as Android data/LocalUserStore.kt.
public enum LocalUserStore {
    private static let d = UserDefaults.standard
    private static let promptKey = "prompt_text"
    private static let cardTypeKey = "selected_card_type_id"
    private static let userIdKey = "cached_user_id"
    private static let usernameKey = "cached_username"
    private static let slugKey = "cached_slug"
    private static let pfpKey = "cached_pfp"
    private static let birthKey = "cached_birthdate"
    private static let emailKey = "cached_email"
    private static let subKey = "cached_active_subscription"
    private static let chatsKey = "cached_numbers_of_chats"
    private static let pushTokenKey = "cached_fcm_token"
    private static let messagesKey = "cached_messages_json"
    private static let blockedKey = "blocked_senders_set"
    private static let reportedKey = "reported_messages_set"
    private static let installKey = "install_id"
    private static let pendingKey = "onboarding_photo_pending"

    // MARK: Prompt & card
    public static var promptText: String {
        if let saved = d.string(forKey: promptKey), !saved.trimmingCharacters(in: .whitespaces).isEmpty,
           !Texts.allDefaultPrompts.contains(saved) { return saved }
        return LanguageManager.current.strings.cardPromptDefault
    }
    public static func setPromptText(_ t: String) { d.set(t, forKey: promptKey) }

    public static var selectedCardTypeId: String? {
        get { d.string(forKey: cardTypeKey) }
        set { d.set(newValue, forKey: cardTypeKey) }
    }

    // MARK: Profile
    public static func hasCompletedProfile(_ userId: String?) -> Bool {
        if let uid = userId, !uid.isEmpty, d.bool(forKey: "has_profile_\(uid)") { return true }
        if let name = d.string(forKey: usernameKey), !name.isEmpty {
            let cachedId = d.string(forKey: userIdKey)
            if userId == nil || userId!.isEmpty || cachedId == userId { return true }
        }
        return false
    }
    public static func setHasCompletedProfile(_ userId: String, _ done: Bool) { d.set(done, forKey: "has_profile_\(userId)") }

    public static func save(_ p: UserProfile) {
        d.set(p.user_id, forKey: userIdKey)
        d.set(p.username, forKey: usernameKey)
        d.set(sanitizeSlug(p.slug), forKey: slugKey)
        d.set(p.pfp, forKey: pfpKey)
        d.set(p.birthdate ?? 2007, forKey: birthKey)
        d.set(p.email, forKey: emailKey)
        d.set(p.active_subscription == true, forKey: subKey)
        d.set(p.numbers_of_chats ?? 0, forKey: chatsKey)
        d.set(true, forKey: "has_profile_\(p.user_id)")
    }

    public static var cachedProfile: UserProfile? {
        guard let uid = d.string(forKey: userIdKey) else { return nil }
        return UserProfile(
            user_id: uid,
            username: d.string(forKey: usernameKey) ?? "",
            slug: sanitizeSlug(d.string(forKey: slugKey)),
            pfp: d.string(forKey: pfpKey),
            birthdate: (d.object(forKey: birthKey) as? NSNumber)?.int64Value ?? 2007,
            email: d.string(forKey: emailKey),
            active_subscription: d.bool(forKey: subKey),
            numbers_of_chats: d.integer(forKey: chatsKey))
    }

    public static var hasCachedProfileWithName: Bool { !(cachedProfile?.username ?? "").isEmpty }

    public static func updateCachedPfp(_ url: String?) { d.set(url, forKey: pfpKey) }

    public static var isOnboardingPending: Bool {
        get { d.bool(forKey: pendingKey) }
        set { d.set(newValue, forKey: pendingKey) }
    }

    public static var numbersOfChats: Int {
        get { d.integer(forKey: chatsKey) }
        set { d.set(newValue, forKey: chatsKey) }
    }
    public static var isSubscriptionActive: Bool {
        get { d.bool(forKey: subKey) }
        set { d.set(newValue, forKey: subKey) }
    }

    // MARK: Messages cache
    public static var cachedMessagesRaw: Data? {
        get { d.data(forKey: messagesKey) }
        set { d.set(newValue, forKey: messagesKey) }
    }

    // MARK: Safety
    public static var blockedSenders: Set<String> { Set(d.stringArray(forKey: blockedKey) ?? []) }
    public static func blockSender(_ ids: [String]) {
        var s = blockedSenders
        ids.filter { !$0.isEmpty }.forEach { s.insert($0) }
        d.set(Array(s), forKey: blockedKey)
    }
    public static func isSenderBlocked(_ ids: String?...) -> Bool {
        let b = blockedSenders
        guard !b.isEmpty else { return false }
        return ids.compactMap { $0 }.contains { !$0.isEmpty && b.contains($0) }
    }
    public static var reportedMessages: Set<String> { Set(d.stringArray(forKey: reportedKey) ?? []) }
    public static func markMessageReported(_ id: String) {
        guard !id.isEmpty else { return }
        var s = reportedMessages; s.insert(id); d.set(Array(s), forKey: reportedKey)
    }
    public static func isMessageReported(_ id: String) -> Bool { !id.isEmpty && reportedMessages.contains(id) }

    /// Random id of this install, like the one the website sends with a message. It lets a receiver
    /// block this phone alone; without it a block falls back to the IP address, which many phones
    /// can share. Signing out keeps it, so that does not lift a block.
    public static var installId: String {
        if let saved = d.string(forKey: installKey) { return saved }
        let id = "app-" + UUID().uuidString.lowercased()
        d.set(id, forKey: installKey)
        return id
    }

    // MARK: Push
    public static var pushToken: String? {
        get { d.string(forKey: pushTokenKey) }
        set { if let v = newValue, !v.isEmpty { d.set(v, forKey: pushTokenKey) } }
    }

    /// Sign-out: forget everything about the user, keep app-level settings (theme, language).
    public static func clear() {
        let keep = ["theme_mode", "tbh_selected_language"]
        for key in d.dictionaryRepresentation().keys where !keep.contains(key) {
            if key.hasPrefix("cached_") || key.hasPrefix("has_profile_") || [promptKey, cardTypeKey, blockedKey, reportedKey, pendingKey].contains(key) {
                d.removeObject(forKey: key)
            }
        }
    }
}
