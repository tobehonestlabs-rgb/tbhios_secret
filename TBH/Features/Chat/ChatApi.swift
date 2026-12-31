import Foundation
import Supabase

/// Chat network calls (Android chat/ChatApi.kt). They throw, so callers can tell empty from failed.
enum ChatApi {
    static let pageSize = 100
    static let voiceBucket = "chat_voice"
    private static var db: SupabaseClient { SB.client }

    static var currentUserId: String { SB.currentUserId ?? "" }

    // MARK: Conversations

    static func conversations(_ userId: String) async throws -> [ConversationModel] {
        let rows: [ConversationModel] = try await db.from(SupabaseKeys.conversationsTable).select()
            .or("participant_1.eq.\(userId),participant_2.eq.\(userId)").execute().value
        return await enrich(rows, userId).sorted { ($0.last_message_at ?? $0.created_at ?? "") > ($1.last_message_at ?? $1.created_at ?? "") }
    }

    static func conversation(_ id: String, userId: String) async throws -> ConversationModel? {
        let rows: [ConversationModel] = try await db.from(SupabaseKeys.conversationsTable).select().eq("id", value: id).limit(1).execute().value
        guard let found = rows.first else { return nil }
        return await enrich([found], userId).first
    }

    /// Adds the original message text and the other person's profile, in two batched queries.
    private static func enrich(_ convs: [ConversationModel], _ userId: String) async -> [ConversationModel] {
        func other(_ c: ConversationModel) -> String? { c.participant_1 == userId ? c.participant_2 : c.participant_1 }
        let messageIds = Array(Set(convs.filter { ($0.original_message_content ?? "").isEmpty }
            .compactMap { $0.original_message_id }.filter { !$0.isEmpty }))
        var originals: [String: String] = [:]
        for chunk in messageIds.chunked(50) {
            let rows: [Message] = (try? await db.from(SupabaseKeys.messageTable).select()
                .in("message_id", values: chunk).execute().value) ?? []
            for m in rows { if let id = m.message_id, let c = m.content { originals[id] = c } }
        }
        let otherIds = Array(Set(convs.compactMap(other).filter { !$0.isEmpty && $0 != userId }))
        var profiles: [String: UserProfile] = [:]
        for chunk in otherIds.chunked(50) {
            let rows: [UserProfile] = (try? await db.from(SupabaseKeys.userTable).select(SupabaseKeys.publicProfileColumns)
                .in("user_id", values: chunk).execute().value) ?? []
            for p in rows { profiles[p.user_id] = p }
        }
        return convs.map { c in
            var c = c
            if (c.original_message_content ?? "").isEmpty, let id = c.original_message_id { c.original_message_content = originals[id] }
            if let o = other(c), let p = profiles[o] { c.interlocutor_username = p.username; c.interlocutor_pfp = p.pfp }
            return c
        }
    }

    // MARK: Messages

    static func page(_ conversationId: String, before: Date? = nil) async throws -> [ChatMessageModel] {
        var q = db.from(SupabaseKeys.conversationMessagesTable).select().eq("conversation_id", value: conversationId)
        if let before { q = q.lte("created_at", value: iso(before)) }
        return try await q.order("created_at", ascending: false).limit(pageSize).execute().value
    }

    /// Messages sent, edited or deleted since `from`.
    static func since(_ conversationId: String, from: Date) async throws -> [ChatMessageModel] {
        try await db.from(SupabaseKeys.conversationMessagesTable).select()
            .eq("conversation_id", value: conversationId)
            .or("created_at.gte.\(iso(from)),edited_at.gte.\(iso(from)),deleted_at.gte.\(iso(from))")
            .order("created_at", ascending: false).limit(pageSize).execute().value
    }

    /// Inserts with the client-made id; if the insert errors but the row exists, that row wins.
    static func send(_ message: ChatMessageModel) async throws -> ChatMessageModel {
        let saved: ChatMessageModel
        do {
            saved = try await db.from(SupabaseKeys.conversationMessagesTable).insert(message).select().single().execute().value
        } catch {
            let rows: [ChatMessageModel]? = try? await db.from(SupabaseKeys.conversationMessagesTable).select()
                .eq("id", value: message.id).limit(1).execute().value
            guard let row = rows?.first else { throw error }
            saved = row
        }
        let update: [String: AnyJSON] = [
            "last_message": .string(messagePreview(saved)),
            "last_message_at": .string(ISODate.now()),
            "last_sender_id": .string(saved.sender_id),
        ]
        _ = try? await db.from(SupabaseKeys.conversationsTable).update(update).eq("id", value: saved.conversation_id).execute()
        return saved
    }

    /// Only unread rows from the other person, so history isn't re-announced over realtime.
    static func markRead(_ conversationId: String, userId: String) async {
        _ = try? await db.from(SupabaseKeys.conversationMessagesTable).update(["is_read": true])
            .eq("conversation_id", value: conversationId).neq("sender_id", value: userId).eq("is_read", value: false).execute()
    }

    /// `code` is the server's error code: edit_window_expired, message_not_found, conversation_blocked…
    struct MessageActionError: Error { let code: String }

    /// Changes the text of my message. The server refuses it 15 minutes after sending.
    static func editMessage(_ m: ChatMessageModel, text: String) async throws -> ChatMessageModel {
        try await messageAction(m, method: "PATCH", json: ["content": text])
    }

    /// Removes my message for both people. The web API also deletes its photo or voice file.
    static func deleteMessage(_ m: ChatMessageModel) async throws -> ChatMessageModel {
        try await messageAction(m, method: "DELETE", json: nil)
    }

    private static func messageAction(_ m: ChatMessageModel, method: String, json: [String: Any]?) async throws -> ChatMessageModel {
        struct Reply: Decodable { let message: ChatMessageModel?; let error: String? }
        let (data, status) = try await WebAPI.request("api/conversations/\(m.conversation_id)/messages/\(m.id)", method: method, json: json)
        let reply = try? JSONDecoder().decode(Reply.self, from: data)
        guard (200...299).contains(status), let saved = reply?.message, saved.id == m.id else {
            throw MessageActionError(code: reply?.error ?? "HTTP \(status)")
        }
        return saved
    }

    /// One object per message id, however often it's retried.
    static func uploadPhoto(messageId: String, jpeg: Data) async throws -> String {
        let bucket = db.storage.from(SupabaseKeys.photosBucket)
        let path = "chat_\(messageId).jpg"
        do {
            try await bucket.upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg", upsert: false))
        } catch {
            if (try? await bucket.exists(path: path)) != true { throw error }
        }
        return try bucket.getPublicURL(path: path).absoluteString
    }

    /// Voice notes go through the web API, which checks the caller owns the conversation.
    static func uploadVoice(conversationId: String, file: URL) async throws -> String {
        let token = try await db.auth.session.accessToken
        let boundary = "tbh-\(Int(Date().timeIntervalSince1970 * 1000))"
        var req = URLRequest(url: SupabaseKeys.apiBaseURL.appendingPathComponent("api/upload-voice"))
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        func line(_ s: String) { body.append(Data((s + "\r\n").utf8)) }
        line("--\(boundary)")
        line("Content-Disposition: form-data; name=\"conversation_id\"")
        line("")
        line(conversationId)
        line("--\(boundary)")
        line("Content-Disposition: form-data; name=\"file\"; filename=\"voice.m4a\"")
        line("Content-Type: audio/mp4")
        line("")
        body.append(try Data(contentsOf: file))
        line("")
        line("--\(boundary)--")
        let (data, resp) = try await URLSession.shared.upload(for: req, from: body)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let path = json["path"] as? String, !path.isEmpty else {
            throw NSError(domain: "ChatApi", code: code, userInfo: [NSLocalizedDescriptionKey: "Voice upload failed: HTTP \(code)"])
        }
        return path
    }

    static func signedVoiceURL(_ path: String) async throws -> URL {
        try await db.storage.from(voiceBucket).createSignedURL(path: path, expiresIn: 3600)
    }

    private static func iso(_ d: Date) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: d)
    }
}

extension Array {
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
