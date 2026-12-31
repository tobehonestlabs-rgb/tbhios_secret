import Foundation
import Supabase
import AuthenticationServices

/// The one Supabase client (Android data/SupabaseManager.kt). Session is kept in the Keychain and
/// refreshed automatically. Only the publishable (anon) key ships in the app: every write goes
/// through row-level security or the tbht.link API with the user's own token.
public enum SB {
    public static let client: SupabaseClient = SupabaseClient(
        supabaseURL: SupabaseKeys.supabaseURL,
        supabaseKey: SupabaseKeys.anonKey,
        options: SupabaseClientOptions(
            auth: .init(
                redirectToURL: URL(string: "tbh-app://login-callback"),
                flowType: .pkce,
                emitLocalSessionAsInitialSession: true
            ),
            global: .init(session: {
                let cfg = URLSessionConfiguration.default
                cfg.timeoutIntervalForRequest = 30
                cfg.timeoutIntervalForResource = 60
                return URLSession(configuration: cfg)
            }())
        )
    )

    public static var currentUserId: String? { client.auth.currentUser?.id.uuidString.lowercased() }
    public static var currentEmail: String? { client.auth.currentUser?.email }
}

/// Free users may have at most this many conversations; TBH Plus removes the limit.
public let freeConversationLimit = 3
public let freeConversationLimitError = "free_conversation_limit"

public struct ConversationLimitError: LocalizedError {
    public var errorDescription: String? { freeConversationLimitError }
}

public enum BackendError: LocalizedError {
    case notSignedIn, notFound, message(String)
    public var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Not signed in"
        case .notFound: return "Not found"
        case .message(let m): return m
        }
    }
}

/// Swift port of Android `SupabaseFunctions` (data/supabase_functions.kt). Same tables, same rules.
public enum Backend {
    private static var db: SupabaseClient { SB.client }

    // MARK: - Auth

    /// Returns true when this email has no profile yet (new user).
    @discardableResult
    public static func checkEmailAndSendOtp(_ email: String) async throws -> Bool {
        let clean = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let exists: Bool = (try? await db.rpc("email_has_profile", params: ["p_email": clean]).execute().value) ?? false
        let isNew = !exists
        try await db.auth.signInWithOTP(email: clean, shouldCreateUser: isNew)
        return isNew
    }

    /// Verifies the 6-digit code. Magic-link type first (what signInWithOTP sends), then signup.
    public static func verifyEmailOtp(email: String, token: String) async throws -> String? {
        let clean = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        do {
            try await db.auth.verifyOTP(email: clean, token: token, type: .magiclink)
        } catch {
            do {
                try await db.auth.verifyOTP(email: clean, token: token, type: .signup)
            } catch {
                try await db.auth.verifyOTP(email: clean, token: token, type: .email)
            }
        }
        return SB.currentUserId
    }

    /// Google through Supabase OAuth in an in-app Safari sheet, back on tbh-app://login-callback.
    public static func signInWithGoogle() async throws {
        try await db.auth.signInWithOAuth(provider: .google, redirectTo: URL(string: "tbh-app://login-callback")) { session in
            session.prefersEphemeralWebBrowserSession = false
        }
    }

    /// Sign in with Apple through Supabase (provider "apple", client ID = the bundle ID).
    public static func signInWithApple(idToken: String, nonce: String) async throws {
        _ = try await db.auth.signInWithIdToken(credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: nonce))
    }

    public static func signOut() async {
        try? await db.auth.signOut()
        LocalUserStore.clear()
    }

    // MARK: - Profile

    public static func fetchProfile(_ userId: String) async throws -> UserProfile? {
        let rows: [UserProfile] = try await db.from(SupabaseKeys.userTable)
            .select(SupabaseKeys.ownProfileColumns).eq("user_id", value: userId).limit(1).execute().value
        return rows.first
    }

    /// Row exists, username not blank, not flagged incomplete. Caches locally when true.
    public static func hasProfile(_ userId: String?) async throws -> Bool {
        guard let uid = userId else { return false }
        if !NetworkMonitor.shared.isConnected && LocalUserStore.hasCompletedProfile(uid) { return true }
        do {
            let p = try await fetchProfile(uid)
            let complete = p != nil && !(p!.username ?? "").trimmingCharacters(in: .whitespaces).isEmpty
                && p!.is_profile_complete != false
            if complete, let p { LocalUserStore.setHasCompletedProfile(uid, true); LocalUserStore.save(p) }
            return complete
        } catch {
            if LocalUserStore.hasCompletedProfile(uid) || LocalUserStore.hasCachedProfileWithName { return true }
            throw error
        }
    }

    /// Creates (or completes) the users_table row and the share_links row after the username step.
    public static func finalizeUserProfile(username: String, birthYear: Int) async -> Bool {
        guard let uid = SB.currentUserId else { return false }
        do {
            let existing = try await fetchProfile(uid)
            let ip = await fetchDeviceIpAddress()
            if let e = existing, !(e.username ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                await syncUserIpAddress(uid, ip: ip)
                return true
            }
            let slug = await createUserUniqueName(userId: uid, username: username)
            let now = ISODate.now()
            if existing != nil {
                var patch: [String: AnyJSON] = [
                    "username": .string(username),
                    "birthdate": .integer(birthYear),
                    "slug": .string(slug),
                    "is_profile_complete": .bool(true),
                ]
                if let ip { patch["user_ip_address"] = .string(ip) }
                try await db.from(SupabaseKeys.userTable).update(patch).eq("user_id", value: uid).execute()
            } else {
                var row: [String: AnyJSON] = [
                    "user_id": .string(uid),
                    "username": .string(username),
                    "birthdate": .integer(birthYear),
                    "slug": .string(slug),
                    "created_at": .string(now),
                    "active_subscription": .bool(false),
                    "is_profile_complete": .bool(true),
                ]
                if let email = SB.currentEmail { row["email"] = .string(email) }
                if let ip { row["user_ip_address"] = .string(ip) }
                try await db.from(SupabaseKeys.userTable).insert(row).execute()
            }
            await syncUserIpAddress(uid, ip: ip)
            do {
                let link: [String: AnyJSON] = [
                    "user_id": .string(uid),
                    "dynamic_link": .string("tbht.link/send/\(sanitizeSlug(slug))"),
                    "created_at": .string(now),
                ]
                try await db.from(SupabaseKeys.linksTable).insert(link).execute()
            } catch {
                print("[Backend] share link insert failed: \(error)")
            }
            return true
        } catch {
            print("[Backend] finalizeUserProfile error: \(error)")
            return false
        }
    }

    /// Slug from the name typed: accents removed, lowercase, spaces → "_", only [a-z0-9_].
    /// Used as-is when free, otherwise a 2-digit or 5-char suffix is added.
    public static func createUserUniqueName(userId: String, username: String?) async -> String {
        let code = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(5))
        let raw = (username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = raw.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var s = normalized.lowercased().replacingOccurrences(of: #"\s+"#, with: "_", options: .regularExpression)
        s = s.replacingOccurrences(of: "[^a-z0-9_]", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "_+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let base = s.isEmpty ? "user" : s
        var candidates: [String] = []
        if base != "user" && base.count >= 3 { candidates.append(base) }
        for _ in 0..<3 { candidates.append(base + String(Int.random(in: 10...99))) }
        candidates.append(base + code)
        for c in candidates {
            do {
                let rows: [UserProfile] = try await db.from(SupabaseKeys.userTable)
                    .select("user_id").eq("slug", value: c).execute().value
                if !rows.contains(where: { $0.user_id != userId }) { return c }
            } catch { continue }
        }
        return base + code
    }

    public static func updateUsername(_ userId: String, _ name: String) async -> Bool {
        do {
            try await db.from(SupabaseKeys.userTable).update(["username": name]).eq("user_id", value: userId).execute()
            return true
        } catch { print("[Backend] updateUsername: \(error)"); return false }
    }

    public static func updateSlug(_ userId: String, _ newSlug: String) async -> Bool {
        let clean = sanitizeSlug(newSlug)
        do {
            try await db.from(SupabaseKeys.userTable).update(["slug": clean]).eq("user_id", value: userId).execute()
            try await db.from(SupabaseKeys.linksTable).update(["dynamic_link": "tbht.link/send/\(clean)"])
                .eq("user_id", value: userId).execute()
            return true
        } catch { print("[Backend] updateSlug: \(error)"); return false }
    }

    public static func isSlugAvailable(_ slug: String, currentUserId: String) async -> Bool {
        do {
            let rows: [UserProfile] = try await db.from(SupabaseKeys.userTable)
                .select("user_id").eq("slug", value: slug).execute().value
            return !rows.contains { $0.user_id != currentUserId }
        } catch { return false }
    }

    /// Uploads `<id>_<ms>_pfp.jpg` to the avatars bucket and saves the public URL in users_table.pfp.
    public static func uploadProfilePicture(userId: String, jpeg: Data) async -> String? {
        let safe = userId.replacingOccurrences(of: "[^a-zA-Z0-9_-]", with: "_", options: .regularExpression)
        let name = "\(safe)_\(Int(Date().timeIntervalSince1970 * 1000))_pfp.jpg"
        do {
            let bucket = db.storage.from(SupabaseKeys.profilePictureBucket)
            try await bucket.upload(name, data: jpeg, options: FileOptions(contentType: "image/jpeg", upsert: true))
            let url = try bucket.getPublicURL(path: name).absoluteString
            let rows: [UserProfile] = try await db.from(SupabaseKeys.userTable)
                .update(["pfp": url]).eq("user_id", value: userId).select("user_id,pfp").execute().value
            if rows.isEmpty { print("[Backend] pfp update matched 0 rows"); return nil }
            return url
        } catch {
            print("[Backend] uploadProfilePicture: \(error)")
            return nil
        }
    }

    public static func userId(forSlug slug: String) async -> String? {
        let rows: [UserProfile] = (try? await db.from(SupabaseKeys.userTable)
            .select(SupabaseKeys.publicProfileColumns).eq("slug", value: sanitizeSlug(slug)).limit(1).execute().value) ?? []
        return rows.first?.user_id
    }

    public static func profile(forSlug slug: String) async -> UserProfile? {
        let rows: [UserProfile] = (try? await db.from(SupabaseKeys.userTable)
            .select(SupabaseKeys.publicProfileColumns).eq("slug", value: sanitizeSlug(slug)).limit(1).execute().value) ?? []
        return rows.first
    }

    // MARK: - Sharing

    /// users_table.is_sharing = true, on every share path. Fire and forget with 3 tries.
    public static func markSharing(source: String = "share") {
        Task.detached(priority: .utility) {
            for attempt in 0..<3 {
                if let uid = SB.currentUserId ?? LocalUserStore.cachedProfile?.user_id, !uid.isEmpty {
                    do {
                        let rows: [UserProfile] = try await SB.client.from(SupabaseKeys.userTable)
                            .update(["is_sharing": true]).eq("user_id", value: uid).select("user_id").execute().value
                        if !rows.isEmpty { return }
                    } catch { print("[Backend] markSharing(\(source)) attempt \(attempt + 1): \(error)") }
                }
                try? await Task.sleep(nanoseconds: UInt64(2_000_000_000 * (attempt + 1)))
            }
        }
    }

    // MARK: - Messages

    public static func receivedMessages(_ userId: String) async throws -> [Message] {
        try await db.from(SupabaseKeys.messageTable).select().eq("to_user", value: userId).execute().value
    }

    /// The recipient's RLS policy lets them set isOpened.
    public static func markMessageOpened(messageId: String, uuid: String? = nil) async {
        let key = messageId.trimmingCharacters(in: .whitespaces)
        let uuidRe = #"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"#
        func isUUID(_ s: String?) -> Bool { s.map { $0.range(of: uuidRe, options: .regularExpression) != nil } ?? false }
        let valid: String? = isUUID(uuid) ? uuid : (isUUID(key) ? key : nil)
        guard !key.isEmpty || valid != nil else { return }
        do {
            var q = try db.from(SupabaseKeys.messageTable).update(["isOpened": true])
            if let v = valid, !key.isEmpty, key != v {
                q = q.or("id.eq.\(v),message_id.eq.\(key)")
            } else if let v = valid {
                q = q.eq("id", value: v)
            } else {
                q = q.eq("message_id", value: key)
            }
            try await q.execute()
        } catch { print("[Backend] markMessageOpened: \(error)") }
    }

    /// Who sent an anonymous message (TBH Plus). Answered by the DB only for the recipient.
    public static func messageSender(_ messageId: String?) async -> SenderInsightUser? {
        guard let id = messageId?.trimmingCharacters(in: .whitespaces), !id.isEmpty else { return nil }
        do {
            let rows: [SenderInsightUser] = try await db.rpc("get_message_sender", params: ["p_message_id": id]).execute().value
            return rows.first { !($0.username ?? "").isEmpty }
        } catch { print("[Backend] messageSender: \(error)"); return nil }
    }

    private static let uuidPattern = #"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"#
    private static func isUUID(_ s: String) -> Bool { s.range(of: uuidPattern, options: .regularExpression) != nil }

    /// One message by message_id (or id when it is a UUID).
    public static func fetchMessage(_ messageId: String) async -> Message? {
        let id = messageId.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { return nil }
        do {
            let q = db.from(SupabaseKeys.messageTable).select()
            let rows: [Message] = try await (isUUID(id) ? q.or("message_id.eq.\(id),id.eq.\(id)") : q.eq("message_id", value: id))
                .limit(1).execute().value
            return rows.first
        } catch { print("[Backend] fetchMessage: \(error)"); return nil }
    }

    /// How many messages this recipient got from the same IP address.
    public static func senderMessageCount(ip: String, toUser: String?) async -> Int {
        do {
            var q = db.from(SupabaseKeys.messageTable).select("id", head: true, count: .exact).eq("ip_address", value: ip)
            if let t = toUser, !t.isEmpty { q = q.eq("to_user", value: t) }
            return max(1, try await q.execute().count ?? 1)
        } catch { return 1 }
    }

    private struct IdRow: Decodable { let id: String }

    /// Sets reported = true on the message (the recipient's RLS policy allows it), which files a report.
    /// True only when the server saved it: a refused update changes no row and raises no error.
    public static func reportMessage(_ messageId: String) async -> Bool {
        let id = messageId.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else { return false }
        do {
            let q = try db.from(SupabaseKeys.messageTable).update(["reported": true])
            let rows: [IdRow] = try await (isUUID(id) ? q.or("message_id.eq.\(id),id.eq.\(id)") : q.eq("message_id", value: id))
                .select("id").execute().value
            return !rows.isEmpty
        } catch { print("[Backend] reportMessage: \(error)"); return false }
    }

    public enum BlockResult { case blocked, senderUnknown, failed }

    /// Blocks the anonymous sender of a received message. The database then drops everything
    /// that sender writes, so there is no message, no notification and no e-mail.
    public static func blockMessageSender(_ messageId: String) async -> BlockResult {
        do {
            try await db.rpc("block_message_sender", params: ["p_message_id": messageId]).execute()
            return .blocked
        } catch {
            print("[Backend] blockMessageSender: \(error)")
            return (error as? PostgrestError)?.message == "sender_unknown" ? .senderUnknown : .failed
        }
    }

    /// Blocks the other person of a chat: neither side can write in it any more.
    public static func blockConversation(_ id: String) async -> Bool {
        do {
            try await db.rpc("block_conversation", params: ["p_conversation_id": id]).execute()
            return true
        } catch { print("[Backend] blockConversation: \(error)"); return false }
    }

    /// Sends a copy of the latest messages of a chat to the moderation team.
    public static func reportConversation(_ id: String) async -> Bool {
        do {
            try await db.rpc("report_conversation", params: ["p_conversation_id": id]).execute()
            return true
        } catch { print("[Backend] reportConversation: \(error)"); return false }
    }

    // MARK: - Push token

    public static func updatePushToken(_ token: String, userId: String? = nil) async {
        guard let uid = userId ?? SB.currentUserId, !uid.isEmpty else { return }
        do {
            try await db.from(SupabaseKeys.fcmTokensTable).upsert(["user_id": uid, "token": token]).execute()
        } catch { print("[Backend] push token upsert: \(error)") }
    }

    // MARK: - Conversations

    public static func getOrCreateConversation(currentUserId: String, otherUserId: String? = nil,
                                               originalMessageId: String? = nil, originalContent: String? = nil,
                                               isPremium: Bool = false) async throws -> ConversationModel {
        if let mid = originalMessageId, !mid.isEmpty {
            let found: [ConversationModel] = (try? await db.from(SupabaseKeys.conversationsTable)
                .select().eq("original_message_id", value: mid).limit(1).execute().value) ?? []
            if var existing = found.first {
                if (existing.original_message_content ?? "").isEmpty, let oc = originalContent, !oc.isEmpty {
                    _ = try? await db.from(SupabaseKeys.conversationsTable)
                        .update(["original_message_content": oc]).eq("id", value: existing.id).execute()
                    existing.original_message_content = oc
                }
                return existing
            }
        }
        if let other = otherUserId, !other.isEmpty {
            let found: [ConversationModel] = (try? await db.from(SupabaseKeys.conversationsTable).select()
                .or("and(participant_1.eq.\(currentUserId),participant_2.eq.\(other)),and(participant_1.eq.\(other),participant_2.eq.\(currentUserId))")
                .limit(1).execute().value) ?? []
            if let f = found.first { return f }
        }
        if !isPremium {
            let premium = await isUserPremiumOnServer(currentUserId)
            if !premium, await countUserConversations(currentUserId) >= freeConversationLimit {
                throw ConversationLimitError()
            }
        }
        let now = ISODate.now()
        let conv = ConversationModel(
            created_at: now, last_message_at: now,
            last_message: originalContent.map { String($0.prefix(80)) } ?? "Nouvelle conversation",
            original_message_id: originalMessageId, original_message_content: originalContent,
            participant_1: currentUserId, participant_2: otherUserId, last_sender_id: otherUserId)
        do {
            try await db.from(SupabaseKeys.conversationsTable).insert(conv).execute()
        } catch {
            if isFreeConversationLimitError(error) { throw ConversationLimitError() }
            throw error
        }
        return conv
    }

    private static func countUserConversations(_ uid: String) async -> Int {
        let res = try? await db.from(SupabaseKeys.conversationsTable)
            .select("id", head: true, count: .exact)
            .eq("participant_1", value: uid)
            .not("original_message_id", operator: .is, value: "null")
            .execute()
        return res?.count ?? 0
    }

    public static func isUserPremiumOnServer(_ uid: String) async -> Bool {
        (try? await fetchProfile(uid))?.active_subscription == true
    }

    public static func isFreeConversationLimitError(_ e: Error) -> Bool {
        e is ConversationLimitError || "\(e)".contains(freeConversationLimitError)
    }

    public static func deleteConversation(_ id: String) async -> Bool {
        _ = try? await db.from(SupabaseKeys.conversationMessagesTable).delete().eq("conversation_id", value: id).execute()
        do {
            try await db.from(SupabaseKeys.conversationsTable).delete().eq("id", value: id).execute()
            return true
        } catch { return false }
    }

    /// Hands StoreKit's signed transaction to the website, which checks Apple's signature and turns
    /// Pro on. The database refuses subscription changes coming from the app itself.
    /// If it can't be reached now, this runs again at the next app start.
    public static func verifyAppStoreTransaction(_ signedTransaction: String) async -> Bool {
        guard let (data, code) = try? await WebAPI.request("/api/app-store/verify",
                                                           json: ["signedTransaction": signedTransaction]),
              code == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return json["active"] as? Bool == true
    }

    // MARK: - IP (sender insights match on it)

    public static func fetchDeviceIpAddress() async -> String? {
        for api in ["https://api4.ipify.org", "https://ipv4.icanhazip.com", "https://api.ipify.org"] {
            guard let url = URL(string: api) else { continue }
            var req = URLRequest(url: url); req.timeoutInterval = 3
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let ip = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               ip.contains("."), !ip.contains(":") {
                return ip
            }
        }
        return nil
    }

    public static func syncUserIpAddress(_ uid: String, ip: String? = nil) async {
        guard !uid.isEmpty else { return }
        _ = try? await db.rpc("sync_my_ip").execute()
        var clean = ip
        if clean == nil { clean = await fetchDeviceIpAddress() }
        guard let v = clean?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return }
        _ = try? await db.from(SupabaseKeys.userTable).update(["user_ip_address": v]).eq("user_id", value: uid).execute()
    }
}

/// Calls to the tbht.link web API with the user's bearer token (admin-side actions).
public enum WebAPI {
    public static func request(_ path: String, method: String = "POST", json: [String: Any]? = nil) async throws -> (Data, Int) {
        let token = try await SB.client.auth.session.accessToken
        var req = URLRequest(url: SupabaseKeys.apiBaseURL.appendingPathComponent(path))
        req.httpMethod = method
        req.timeoutInterval = 30
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        return (data, (resp as? HTTPURLResponse)?.statusCode ?? 0)
    }
}
