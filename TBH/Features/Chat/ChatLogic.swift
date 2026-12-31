import Foundation

// Pure chat rules (Android chat/ChatLogic.kt): no UI, no network.

extension ChatMessageModel {
    var instant: Date { ISODate.parse(created_at) ?? Date(timeIntervalSince1970: 0) }
}

/// True when `new` is a copy fetched before the edit or deletion that `old` already shows.
private func isOlderVersion(_ old: ChatMessageModel, _ new: ChatMessageModel) -> Bool {
    if old.isDeleted { return !new.isDeleted }
    if new.isDeleted { return false }
    guard let shown = ISODate.parse(old.edited_at) else { return false }
    return ISODate.parse(new.edited_at).map { $0 < shown } ?? true
}

/// The only way messages enter a list: dedupe by id (incoming wins, unless it is older than an
/// edit or deletion already shown), never un-read a read message, time order.
func mergeMessages(_ existing: [ChatMessageModel], _ incoming: [ChatMessageModel]) -> [ChatMessageModel] {
    if incoming.isEmpty { return existing }
    var byId: [String: ChatMessageModel] = [:]
    for m in existing { byId[m.id] = m }
    for m in incoming {
        let old = byId[m.id]
        var latest = m
        if let old, isOlderVersion(old, m) { latest = old }
        if old?.is_read == true || m.is_read { latest.is_read = true }
        byId[m.id] = latest
    }
    return byId.values.sorted { a, b in
        let ta = a.instant, tb = b.instant
        return ta == tb ? a.id < b.id : ta < tb
    }
}

/// Applies a fresh newest page and drops messages deleted on the server, but only ids known before
/// the request that fall inside the page's time range.
func reconcileLatestPage(_ existing: [ChatMessageModel], page: [ChatMessageModel], knownBefore: Set<String>,
                         wholeHistory: Bool) -> [ChatMessageModel] {
    let pageIds = Set(page.map(\.id))
    let oldest = page.map(\.instant).min()
    let kept = existing.filter { m in
        let inRange = wholeHistory || (oldest.map { m.instant > $0 } ?? false)
        return pageIds.contains(m.id) || !knownBefore.contains(m.id) || !inRange
    }
    return mergeMessages(kept, page)
}

/// Where the safety-net poll starts: newest message, or my oldest unread sent one, minus 5 minutes.
func incrementalCursor(_ messages: [ChatMessageModel], myId: String) -> Date? {
    guard let newest = messages.map(\.instant).max() else { return nil }
    let oldestUnread = messages.filter { $0.sender_id == myId && !$0.is_read }.map(\.instant).min()
    let start = (oldestUnread.map { $0 < newest } ?? false) ? oldestUnread! : newest
    return start.addingTimeInterval(-300)
}

// MARK: Edit and delete

/// My own text, for 15 minutes after sending. The server checks the same rules.
func canEdit(_ m: ChatMessageModel, myId: String, now: Date = Date()) -> Bool {
    guard m.sender_id == myId, !m.isDeleted, let sent = ISODate.parse(m.created_at),
          !(m.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
    return now.timeIntervalSince(sent) < 15 * 60
}

/// My own message, at any time.
func canDelete(_ m: ChatMessageModel, myId: String) -> Bool { m.sender_id == myId && !m.isDeleted }

/// Replies carry a copy of the text they quote: keep it in step with an edited or deleted message.
func updateQuotes(_ messages: [ChatMessageModel], of source: ChatMessageModel) -> [ChatMessageModel] {
    messages.map { m in
        guard m.reply_to_id == source.id else { return m }
        var m = m
        if source.isDeleted {
            m.reply_to_id = nil; m.reply_to_content = nil
        } else if source.edited_at != nil {
            m.reply_to_content = source.content
        }
        return m
    }
}

/// English and French, like the web; other languages use English.
struct MessageActionStrings {
    let edit, editing, edited, deleted, deleteTitle, deleteMessage, editWindowExpired, gone: String

    static func get(_ lang: AppLanguage) -> MessageActionStrings {
        switch lang {
        case .french: return .init(
            edit: "Modifier", editing: "Modification du message", edited: "modifié", deleted: "Message supprimé",
            deleteTitle: "Supprimer ce message ?",
            deleteMessage: "Il sera supprimé pour vous deux. Cette action est définitive.",
            editWindowExpired: "Un message peut être modifié pendant 15 minutes après l'envoi.",
            gone: "Ce message n'existe plus.")
        default: return .init(
            edit: "Edit", editing: "Editing message", edited: "edited", deleted: "Message deleted",
            deleteTitle: "Delete this message?",
            deleteMessage: "It will be removed for both of you. This cannot be undone.",
            editWindowExpired: "A message can only be edited for 15 minutes after it is sent.",
            gone: "This message no longer exists.")
        }
    }
}

enum ChatRow: Identifiable, Equatable {
    case day(Date)
    case bubble(ChatMessageModel, day: Date?, joinsPrevious: Bool, joinsNext: Bool)

    var id: String {
        switch self {
        case .day(let d): return "day-\(Int(d.timeIntervalSince1970))"
        case .bubble(let m, _, _, _): return m.id
        }
    }
}

/// Oldest first. Same sender, same day, under 10 minutes apart: bubbles join.
func buildChatRows(_ messages: [ChatMessageModel]) -> [ChatRow] {
    let cal = Calendar.current
    let times = messages.map { ISODate.parse($0.created_at) }
    let days = times.map { $0.map { cal.startOfDay(for: $0) } }
    func joins(_ a: Int, _ b: Int) -> Bool {
        guard a >= 0, b < messages.count else { return false }
        guard messages[a].sender_id == messages[b].sender_id, days[a] == days[b] else { return false }
        guard let s = times[a], let e = times[b] else { return true }
        return e.timeIntervalSince(s) < 600
    }
    var rows: [ChatRow] = []
    var lastDay: Date?
    for (i, m) in messages.enumerated() {
        if let d = days[i], d != lastDay { rows.append(.day(d)); lastDay = d }
        rows.append(.bubble(m, day: days[i], joinsPrevious: joins(i - 1, i), joinsNext: joins(i, i + 1)))
    }
    return rows
}

// MARK: GIF URLs

func giphyId(_ url: String) -> String? {
    let patterns = [#"^https?://(?:media\d*|i)\.giphy\.com/media/(?:v1\.[^/]+/)?([A-Za-z0-9]+)/[^/?#]+(?:[?#].*)?$"#,
                    #"^https?://i\.giphy\.com/([A-Za-z0-9]+)\.(?:gif|webp|mp4)(?:[?#].*)?$"#]
    for p in patterns {
        guard let re = try? NSRegularExpression(pattern: p),
              let m = re.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)),
              let r = Range(m.range(at: 1), in: url) else { continue }
        return String(url[r])
    }
    return nil
}

/// Light versions first (animated GIF decodes everywhere on iOS), then what was stored.
func gifDisplayUrls(_ url: String) -> [String] {
    guard let id = giphyId(url) else { return [url] }
    let base = "https://media.giphy.com/media/\(id)"
    var seen = Set<String>()
    return ["\(base)/200w.gif", "\(base)/200w.webp", url].filter { seen.insert($0).inserted }
}

// MARK: Previews

enum PreviewKind { case text, photo, gif, sticker, voice }

func stripPreviewIcon(_ text: String?) -> String {
    (text ?? "").replacingOccurrences(of: #"^(?:📷|🎬|🔙|↪)️?\s*"#, with: "", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

func previewKind(_ text: String?) -> PreviewKind {
    switch stripPreviewIcon(text) {
    case "Photo": return .photo
    case "GIF": return .gif
    case "Sticker": return .sticker
    case "Voice message": return .voice
    default: return .text
    }
}

func messagePreview(_ m: ChatMessageModel) -> String {
    if let c = m.content, !c.trimmingCharacters(in: .whitespaces).isEmpty { return c }
    if m.sticker_id != nil { return "Sticker" }
    if !(m.image_url ?? "").isEmpty { return "Photo" }
    if !(m.gif_url ?? "").isEmpty { return "GIF" }
    if !(m.audio_path ?? "").isEmpty { return "Voice message" }
    return "Message"
}

// MARK: Time labels

func formatMessageTime(_ iso: String?) -> String {
    guard let d = ISODate.parse(iso) else { return "" }
    let f = DateFormatter(); f.dateFormat = "HH:mm"
    return f.string(from: d)
}

func formatDay(_ day: Date) -> String {
    let cal = Calendar.current
    let s = LanguageManager.current.strings
    if cal.isDateInToday(day) { return s.today }
    if cal.isDateInYesterday(day) { return s.yesterday }
    let f = DateFormatter()
    f.locale = appLocale()
    f.dateFormat = cal.component(.year, from: day) == cal.component(.year, from: Date()) ? "EEEE d MMMM" : "d MMMM yyyy"
    let out = f.string(from: day)
    return out.prefix(1).uppercased() + out.dropFirst()
}

func formatTimeAgo(_ iso: String?) -> String {
    guard let d = ISODate.parse(iso) else { return "" }
    let t = LanguageManager.current
    let mins = Int(Date().timeIntervalSince(d) / 60)
    if mins < 1 { return t.strings.now }
    if mins < 60 { return "\(mins)m" }
    let hours = mins / 60
    if hours < 24 { return "\(hours)h" }
    let days = hours / 24
    if days < 7 { return "\(days)\(t.chat.dayShort)" }
    return "\(days / 7)\(t.chat.weekShort)"
}
