import Foundation
import UIKit

enum SendState: String, Codable { case sending, failed, sent }

struct OutboxItem: Codable, Equatable {
    var message: ChatMessageModel
    var localPhoto: String?
    var localVoice: String?
    var state: SendState = .sending

    enum CodingKeys: String, CodingKey { case message, localPhoto, localVoice, state }

    init(message: ChatMessageModel, localPhoto: String? = nil, localVoice: String? = nil, state: SendState = .sending) {
        self.message = message; self.localPhoto = localPhoto; self.localVoice = localVoice; self.state = state
    }
    // ChatMessageModel's encoder leaves out nil fields only, so the round trip is lossless.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        message = try c.decode(ChatMessageModel.self, forKey: .message)
        localPhoto = try c.decodeIfPresent(String.self, forKey: .localPhoto)
        localVoice = try c.decodeIfPresent(String.self, forKey: .localVoice)
        state = (try? c.decode(SendState.self, forKey: .state)) ?? .failed
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(message, forKey: .message)
        try c.encodeIfPresent(localPhoto, forKey: .localPhoto)
        try c.encodeIfPresent(localVoice, forKey: .localVoice)
        try c.encode(state, forKey: .state)
    }
}

/// Messages on their way to the server (Android ChatOutbox). Outlives the screen, so leaving a chat
/// doesn't cancel a send; saved to disk so a killed app keeps the text.
@MainActor
final class ChatOutbox: ObservableObject {
    static let shared = ChatOutbox()
    @Published private(set) var items: [OutboxItem] = []
    private let key = "tbh_chat_outbox_items"
    private let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("chat_outbox")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([OutboxItem].self, from: data) {
            items = saved.map { var i = $0; i.state = .failed; return i }
        }
        let inUse = Set(items.flatMap { [$0.localPhoto, $0.localVoice].compactMap { $0 } })
        for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where !inUse.contains(f.path) {
            try? FileManager.default.removeItem(at: f)
        }
    }

    func send(_ message: ChatMessageModel) {
        var m = message; m.created_at = ISODate.now()
        items.append(OutboxItem(message: m))
        persist(); deliver(m.id)
    }

    func sendPhoto(_ data: Data, message: ChatMessageModel) -> Bool {
        let file = dir.appendingPathComponent("\(message.id).jpg")
        guard (try? data.write(to: file)) != nil else { return false }
        var m = message; m.created_at = ISODate.now()
        items.append(OutboxItem(message: m, localPhoto: file.path))
        persist(); deliver(m.id)
        return true
    }

    func sendVoice(_ recording: URL, durationMs: Int64, message: ChatMessageModel) -> Bool {
        let target = dir.appendingPathComponent("\(message.id).m4a")
        do {
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: recording, to: target)
        } catch { return false }
        var m = message; m.created_at = ISODate.now(); m.audio_duration_ms = durationMs
        items.append(OutboxItem(message: m, localVoice: target.path))
        persist(); deliver(m.id)
        return true
    }

    func retry(_ id: String) {
        guard let i = items.firstIndex(where: { $0.message.id == id }), items[i].state == .failed else { return }
        items[i].message.created_at = ISODate.now()
        items[i].state = .sending
        persist(); deliver(id)
    }

    func delete(_ id: String) {
        guard let item = items.first(where: { $0.message.id == id }), item.state == .failed else { return }
        items.removeAll { $0.message.id == id }
        [item.localPhoto, item.localVoice].compactMap { $0 }.forEach { try? FileManager.default.removeItem(atPath: $0) }
        persist()
    }

    /// The server copies are on screen now: drop ours.
    func confirm(_ ids: Set<String>) {
        guard items.contains(where: { ids.contains($0.message.id) }) else { return }
        items.removeAll { ids.contains($0.message.id) }
        persist()
    }

    private func deliver(_ id: String) {
        Task {
            do {
                guard var item = items.first(where: { $0.message.id == id }) else { return }
                if let p = item.localPhoto, item.message.image_url == nil {
                    let url = try await ChatApi.uploadPhoto(messageId: id, jpeg: try Data(contentsOf: URL(fileURLWithPath: p)))
                    replace(id) { $0.message.image_url = url }
                }
                if let v = item.localVoice, item.message.audio_path == nil {
                    let path = try await ChatApi.uploadVoice(conversationId: item.message.conversation_id, file: URL(fileURLWithPath: v))
                    replace(id) { $0.message.audio_path = path; $0.message.audio_mime = "audio/mp4" }
                }
                guard let current = items.first(where: { $0.message.id == id }) else { return }
                item = current
                let saved = try await ChatApi.send(item.message)
                replace(id) { $0.message = saved; $0.state = .sent }
            } catch {
                print("[ChatOutbox] send failed: \(error)")
                replace(id) { $0.state = .failed }
                Haptics.error()
            }
        }
    }

    private func replace(_ id: String, _ change: (inout OutboxItem) -> Void) {
        guard let i = items.firstIndex(where: { $0.message.id == id }) else { return }
        change(&items[i]); persist()
    }

    private func persist() {
        let open = items.filter { $0.state != .sent }
        UserDefaults.standard.set(try? JSONEncoder().encode(open), forKey: key)
    }
}
