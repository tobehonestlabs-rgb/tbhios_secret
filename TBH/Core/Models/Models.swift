import Foundation

/// Row of `users_table` (Android data/supabase_functions.kt UserProfile).
public struct UserProfile: Codable, Equatable, Identifiable {
    public var user_id: String = ""
    public var username: String? = nil
    public var slug: String? = nil
    public var pfp: String? = nil
    public var birthdate: Int64? = 2007
    public var email: String? = nil
    public var active_subscription: Bool? = false
    public var is_sharing: Bool? = false
    public var created_at: String? = nil
    public var numbers_of_chats: Int? = 0
    public var user_ip_address: String? = nil
    public var is_profile_complete: Bool? = true

    public var id: String { user_id }
    public var cleanSlug: String { sanitizeSlug(slug) }
    public var isPremium: Bool { active_subscription == true }

    public init(user_id: String = "", username: String? = nil, slug: String? = nil, pfp: String? = nil,
                birthdate: Int64? = 2007, email: String? = nil, active_subscription: Bool? = false,
                numbers_of_chats: Int? = 0) {
        self.user_id = user_id; self.username = username; self.slug = slug; self.pfp = pfp
        self.birthdate = birthdate; self.email = email; self.active_subscription = active_subscription
        self.numbers_of_chats = numbers_of_chats
    }

    // Lenient decoding: the table has more columns than the app uses and some are nullable.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        user_id = (try? c.decode(String.self, forKey: .user_id)) ?? ""
        username = try? c.decodeIfPresent(String.self, forKey: .username)
        slug = try? c.decodeIfPresent(String.self, forKey: .slug)
        pfp = try? c.decodeIfPresent(String.self, forKey: .pfp)
        birthdate = (try? c.decodeIfPresent(Int64.self, forKey: .birthdate)) ?? 2007
        email = try? c.decodeIfPresent(String.self, forKey: .email)
        active_subscription = (try? c.decodeIfPresent(Bool.self, forKey: .active_subscription)) ?? false
        is_sharing = (try? c.decodeIfPresent(Bool.self, forKey: .is_sharing)) ?? false
        created_at = try? c.decodeIfPresent(String.self, forKey: .created_at)
        numbers_of_chats = (try? c.decodeIfPresent(Int.self, forKey: .numbers_of_chats)) ?? 0
        user_ip_address = try? c.decodeIfPresent(String.self, forKey: .user_ip_address)
        is_profile_complete = (try? c.decodeIfPresent(Bool.self, forKey: .is_profile_complete)) ?? true
    }
}

/// Anonymous message row of `messages` (Android screens/MessageListPage.kt Message).
public struct Message: Codable, Equatable, Identifiable, Hashable {
    public var id: String? = nil
    public var to_user: String? = nil
    public var type: String? = "text_message"
    public var from_user: String? = nil
    public var content: String? = nil
    public var media_url: String? = nil
    public var message_id: String? = nil
    public var isOpened: Bool? = false
    public var created_at: String? = nil
    public var contains_media: Bool? = false
    public var ip_address: String? = nil
    public var sender_language: String? = nil
    public var country: String? = nil
    public var city: String? = nil
    public var region: String? = nil
    public var latitude: String? = nil
    public var longitude: String? = nil
    public var browser_name: String? = nil
    public var device_fingerprint: String? = nil
    public var phone_type: String? = nil
    public var photos: String? = nil

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func str(_ k: CodingKeys) -> String? {
            if let s = try? c.decodeIfPresent(String.self, forKey: k) { return s }
            if let d = try? c.decodeIfPresent(Double.self, forKey: k) { return String(d) }
            if let i = try? c.decodeIfPresent(Int64.self, forKey: k) { return String(i) }
            return nil
        }
        id = str(.id); to_user = str(.to_user); type = str(.type) ?? "text_message"; from_user = str(.from_user)
        content = str(.content); media_url = str(.media_url); message_id = str(.message_id)
        isOpened = (try? c.decodeIfPresent(Bool.self, forKey: .isOpened)) ?? false
        created_at = str(.created_at)
        contains_media = (try? c.decodeIfPresent(Bool.self, forKey: .contains_media)) ?? false
        ip_address = str(.ip_address); sender_language = str(.sender_language); country = str(.country)
        city = str(.city); region = str(.region); latitude = str(.latitude); longitude = str(.longitude)
        browser_name = str(.browser_name); device_fingerprint = str(.device_fingerprint)
        phone_type = str(.phone_type)
        if let p = str(.photos) { photos = p }
        else if let arr = try? c.decodeIfPresent([String].self, forKey: .photos) { photos = arr.first }
    }

    public init(id: String? = nil, content: String? = nil) { self.id = id; self.content = content }

    public var isRead: Bool { isOpened == true }
    public var effectiveMessageId: String { message_id ?? id ?? "" }
    public var safeContent: String { content ?? "" }
    public var isImage: Bool {
        contains_media == true || type == "image" || !(resolvedImageUrl ?? "").isEmpty
            || (content?.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("[IMAGE](") ?? false)
    }

    public var resolvedImageUrl: String? {
        if let d = media_url, !d.trimmingCharacters(in: .whitespaces).isEmpty { return d }
        if let p = photos?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            if p.hasPrefix("["), p.hasSuffix("]"),
               let data = p.data(using: .utf8),
               let arr = try? JSONSerialization.jsonObject(with: data) as? [String],
               let first = arr.first, !first.isEmpty { return first }
            return p
        }
        if let c = content?.trimmingCharacters(in: .whitespacesAndNewlines), c.hasPrefix("[IMAGE](") {
            let after = c.dropFirst("[IMAGE](".count)
            if let end = after.firstIndex(of: ")") {
                let url = String(after[..<end])
                if !url.isEmpty { return url }
            }
        }
        return nil
    }

    public var cleanTextContent: String {
        let c = content?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard c.hasPrefix("[IMAGE](") else { return c }
        if let r = c.range(of: ")\n") {
            let after = c[r.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if !after.isEmpty { return after }
        }
        if let r = c.range(of: ")") { return c[r.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines) }
        return ""
    }

    public var createdDate: Date? { ISODate.parse(created_at) }
}

/// `conversations` row.
public struct ConversationModel: Codable, Equatable, Identifiable, Hashable {
    public var id: String = UUID().uuidString.lowercased()
    public var created_at: String? = nil
    public var last_message_at: String? = nil
    public var last_message: String? = nil
    public var original_message_id: String? = nil
    public var original_message_content: String? = nil
    public var participant_1: String? = nil
    public var participant_2: String? = nil
    public var last_sender_id: String? = nil
    /// Filled in by the app (not a column).
    public var interlocutor_username: String? = nil
    public var interlocutor_pfp: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, created_at, last_message_at, last_message, original_message_id, original_message_content,
             participant_1, participant_2, last_sender_id
    }

    public init(id: String = UUID().uuidString.lowercased(), created_at: String? = nil, last_message_at: String? = nil,
                last_message: String? = nil, original_message_id: String? = nil, original_message_content: String? = nil,
                participant_1: String? = nil, participant_2: String? = nil, last_sender_id: String? = nil) {
        self.id = id; self.created_at = created_at; self.last_message_at = last_message_at
        self.last_message = last_message; self.original_message_id = original_message_id
        self.original_message_content = original_message_content
        self.participant_1 = participant_1; self.participant_2 = participant_2; self.last_sender_id = last_sender_id
    }
}

/// `conversation_messages` row.
public struct ChatMessageModel: Codable, Equatable, Identifiable, Hashable {
    public var id: String = UUID().uuidString.lowercased()
    public var conversation_id: String
    public var sender_id: String
    public var content: String? = nil
    public var image_url: String? = nil
    public var gif_url: String? = nil
    public var is_read: Bool = false
    public var created_at: String? = nil
    public var reply_to_id: String? = nil
    public var reply_to_content: String? = nil
    // Voice note fields: only sent when set, so plain inserts work with or without the voice columns.
    public var audio_path: String? = nil
    public var audio_duration_ms: Int64? = nil
    public var audio_mime: String? = nil
    // Set by the server when the sender edits or deletes the message. Never sent on insert.
    public var edited_at: String? = nil
    public var deleted_at: String? = nil

    /// Set on stickers. The server puts the image in gif_url, so older versions show it too.
    public var sticker_id: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, conversation_id, sender_id, content, image_url, gif_url, is_read, created_at,
             reply_to_id, reply_to_content, audio_path, audio_duration_ms, audio_mime, edited_at, deleted_at, sticker_id
    }

    public init(id: String = UUID().uuidString.lowercased(), conversation_id: String, sender_id: String,
                content: String? = nil, image_url: String? = nil, gif_url: String? = nil, is_read: Bool = false,
                created_at: String? = nil, reply_to_id: String? = nil, reply_to_content: String? = nil) {
        self.id = id; self.conversation_id = conversation_id; self.sender_id = sender_id; self.content = content
        self.image_url = image_url; self.gif_url = gif_url; self.is_read = is_read; self.created_at = created_at
        self.reply_to_id = reply_to_id; self.reply_to_content = reply_to_content
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString.lowercased()
        conversation_id = (try? c.decode(String.self, forKey: .conversation_id)) ?? ""
        sender_id = (try? c.decode(String.self, forKey: .sender_id)) ?? ""
        content = try? c.decodeIfPresent(String.self, forKey: .content)
        image_url = try? c.decodeIfPresent(String.self, forKey: .image_url)
        gif_url = try? c.decodeIfPresent(String.self, forKey: .gif_url)
        is_read = (try? c.decodeIfPresent(Bool.self, forKey: .is_read)) ?? false
        created_at = try? c.decodeIfPresent(String.self, forKey: .created_at)
        reply_to_id = try? c.decodeIfPresent(String.self, forKey: .reply_to_id)
        reply_to_content = try? c.decodeIfPresent(String.self, forKey: .reply_to_content)
        audio_path = try? c.decodeIfPresent(String.self, forKey: .audio_path)
        audio_duration_ms = try? c.decodeIfPresent(Int64.self, forKey: .audio_duration_ms)
        audio_mime = try? c.decodeIfPresent(String.self, forKey: .audio_mime)
        edited_at = try? c.decodeIfPresent(String.self, forKey: .edited_at)
        deleted_at = try? c.decodeIfPresent(String.self, forKey: .deleted_at)
        sticker_id = try? c.decodeIfPresent(String.self, forKey: .sticker_id)
    }

    /// Insert payload: nil fields are left out (Android EncodeDefault.NEVER).
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(conversation_id, forKey: .conversation_id)
        try c.encode(sender_id, forKey: .sender_id)
        try c.encodeIfPresent(content, forKey: .content)
        try c.encodeIfPresent(image_url, forKey: .image_url)
        try c.encodeIfPresent(gif_url, forKey: .gif_url)
        try c.encode(is_read, forKey: .is_read)
        try c.encodeIfPresent(created_at, forKey: .created_at)
        try c.encodeIfPresent(reply_to_id, forKey: .reply_to_id)
        try c.encodeIfPresent(reply_to_content, forKey: .reply_to_content)
        try c.encodeIfPresent(audio_path, forKey: .audio_path)
        try c.encodeIfPresent(audio_duration_ms, forKey: .audio_duration_ms)
        try c.encodeIfPresent(audio_mime, forKey: .audio_mime)
        try c.encodeIfPresent(sticker_id, forKey: .sticker_id)
    }

    public var isDeleted: Bool { deleted_at != nil }
    public var isSticker: Bool { sticker_id != nil && !(gif_url ?? "").isEmpty }
    public var isVoice: Bool { !(audio_path ?? "").isEmpty }
    public var createdDate: Date? { ISODate.parse(created_at) }
}

/// Who sent an anonymous message, from the `get_message_sender` RPC (TBH Plus insight).
public struct SenderInsightUser: Codable, Equatable {
    public var user_id: String
    public var username: String?
    public var pfp: String?
    public var slug: String?
}

/// ISO-8601 parsing for Supabase timestamps (with or without fractional seconds / zone).
public enum ISODate {
    private static let frac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    public static func now() -> String { plain.string(from: Date()) }
    public static func parse(_ s: String?) -> Date? {
        guard var s = s?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if s.contains(" ") && !s.contains("T") { s = s.replacingOccurrences(of: " ", with: "T") }
        // Postgres sends "+00:00" or no zone; microseconds have 6 digits which ISO8601DateFormatter rejects.
        if !(s.hasSuffix("Z") || s.range(of: #"[+-]\d{2}:?\d{2}$"#, options: .regularExpression) != nil) { s += "Z" }
        if let d = frac.date(from: s) ?? plain.date(from: s) { return d }
        if let r = s.range(of: #"\.\d+"#, options: .regularExpression) {
            let digits = s[r].dropFirst()
            let ms = String(digits.prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0)
            let fixed = s.replacingCharacters(in: r, with: "." + ms)
            return frac.date(from: fixed)
        }
        return nil
    }
}

/// Removes link prefixes from a slug (Android data/LocalUserStore.kt sanitizeSlug).
public func sanitizeSlug(_ raw: String?) -> String {
    guard var s = raw, !s.trimmingCharacters(in: .whitespaces).isEmpty else { return "" }
    for p in ["https://", "http://", "tbhonest.net/send/", "tbhonest.net/", "tbhonest.net",
              "tbht.link/send/", "tbht.link/", "tbht.link"] {
        s = s.replacingOccurrences(of: p, with: "")
    }
    return s.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
}
