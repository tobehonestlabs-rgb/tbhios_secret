import SwiftUI
import Supabase

/// Received anonymous messages (Android MessageViewModel): cached list first, then the server,
/// realtime inserts/updates, an 8-second refresh while the app is open, block and report.
@MainActor
final class MessageStore: ObservableObject {
    static let shared = MessageStore()

    @Published private(set) var messages: [Message] = []
    @Published private(set) var loadedOnce = false

    private var userId = ""
    private var channel: RealtimeChannelV2?
    private var realtimeTasks: [Task<Void, Never>] = []
    private var pollTask: Task<Void, Never>?

    var hasUnread: Bool { messages.contains { !$0.isRead } }
    /// The automatic "Welcome to TBH" message isn't a real anonymous message.
    var hasRealMessage: Bool { messages.contains { !($0.content ?? "").hasPrefix(welcomeMessagePrefix) } }

    private init() {
        if let raw = LocalUserStore.cachedMessagesRaw,
           let cached = try? JSONDecoder().decode([Message].self, from: raw) {
            messages = sorted(filterBlocked(cached))
        }
    }

    // MARK: Loading

    func start() {
        guard let uid = SB.currentUserId, !uid.isEmpty else { return }
        if uid != userId {
            if !userId.isEmpty { messages = [] }
            userId = uid
        }
        Task { await refresh(retries: 0) }
        subscribe()
        startPolling()
    }

    /// App went to the background: stop realtime and polling (Android ON_STOP).
    func pause() {
        pollTask?.cancel(); pollTask = nil
        stopRealtime()
    }

    func reset() {
        pause()
        messages = []; userId = ""; loadedOnce = false
        LocalUserStore.cachedMessagesRaw = nil
    }

    func refresh(retries: Int = 2) async {
        guard !userId.isEmpty else { return }
        var attempt = 0
        while attempt <= retries {
            do {
                let fetched = try await Backend.receivedMessages(userId)
                apply(sorted(filterBlocked(fetched)))
                loadedOnce = true
                await finishLocalBlocks(fetched)
                return
            } catch {
                attempt += 1
                if attempt <= retries { try? await Task.sleep(nanoseconds: UInt64(600_000_000 * attempt)) }
            }
        }
        loadedOnce = true
    }

    private func apply(_ new: [Message]) {
        if new != messages {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { messages = new }
            save()
        }
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard !Task.isCancelled else { return }
                await self?.refresh(retries: 0)
            }
        }
    }

    // MARK: Realtime

    private func subscribe() {
        stopRealtime()
        let uid = userId
        let ch = SB.client.channel("messages-realtime-\(uid)-\(Int(Date().timeIntervalSince1970))")
        let inserts = ch.postgresChange(InsertAction.self, schema: "public", table: SupabaseKeys.messageTable,
                                        filter: .eq("to_user", value: uid))
        let updates = ch.postgresChange(UpdateAction.self, schema: "public", table: SupabaseKeys.messageTable,
                                        filter: .eq("to_user", value: uid))
        channel = ch
        realtimeTasks = [
            Task { [weak self] in
                for await action in inserts {
                    guard let msg = try? action.decodeRecord(as: Message.self, decoder: JSONDecoder()) else { continue }
                    self?.received(msg)
                }
            },
            Task { [weak self] in
                for await action in updates {
                    guard let msg = try? action.decodeRecord(as: Message.self, decoder: JSONDecoder()) else { continue }
                    self?.updated(msg)
                }
            },
            Task { try? await ch.subscribeWithError() },
        ]
    }

    private func stopRealtime() {
        realtimeTasks.forEach { $0.cancel() }
        realtimeTasks = []
        if let ch = channel {
            channel = nil
            Task { await SB.client.removeChannel(ch) }
        }
    }

    private func received(_ msg: Message) {
        guard msg.to_user == userId, !isBlocked(msg) else { return }
        if !messages.contains(where: { same($0, msg) }) {
            Haptics.success()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { messages.insert(msg, at: 0) }
            save()
        }
        Task { await refresh(retries: 2) }
    }

    private func updated(_ msg: Message) {
        if let i = messages.firstIndex(where: { same($0, msg) }) {
            messages[i] = msg
        } else if msg.to_user == userId, !isBlocked(msg) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { messages.insert(msg, at: 0) }
        }
        save()
    }

    // MARK: Actions

    func message(withId id: String) -> Message? {
        messages.first { $0.effectiveMessageId == id || $0.id == id }
    }

    func markAsRead(_ msg: Message) {
        if let i = messages.firstIndex(where: { same($0, msg) }), !messages[i].isRead {
            messages[i].isOpened = true
            save()
        }
        Task { await Backend.markMessageOpened(messageId: msg.effectiveMessageId, uuid: msg.id) }
    }

    func report(_ msg: Message) async -> Bool {
        let ok = await Backend.reportMessage(msg.effectiveMessageId)
        if ok { LocalUserStore.markMessageReported(msg.effectiveMessageId) }
        return ok
    }

    /// Blocks on the server first; the messages only disappear once that worked.
    func block(_ msg: Message) async -> Backend.BlockResult {
        let result = await Backend.blockMessageSender(msg.effectiveMessageId)
        guard result == .blocked else { return result }
        // The IP address only counts without a device id: phones on one mobile network share it.
        let device = clean(msg.device_fingerprint) ?? clean(msg.ip_address)
        LocalUserStore.blockSender([clean(msg.from_user), device, clean(msg.effectiveMessageId)].compactMap { $0 })
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { messages = filterBlocked(messages) }
        save()
        return result
    }

    /// Earlier versions only blocked on the phone. The server hides the messages of a blocked
    /// sender, so one that still arrives although it was blocked here needs a real block.
    private func finishLocalBlocks(_ fetched: [Message]) async {
        for msg in fetched where LocalUserStore.isSenderBlocked(msg.effectiveMessageId)
            && (clean(msg.device_fingerprint) ?? clean(msg.ip_address)) != nil {
            _ = await Backend.blockMessageSender(msg.effectiveMessageId)
        }
    }

    private func clean(_ value: String?) -> String? {
        guard let v = value?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
        return v
    }

    // MARK: Helpers

    private func same(_ a: Message, _ b: Message) -> Bool {
        a.effectiveMessageId == b.effectiveMessageId || (a.id != nil && a.id == b.id)
    }
    private func isBlocked(_ m: Message) -> Bool {
        LocalUserStore.isSenderBlocked(m.from_user, m.device_fingerprint, m.ip_address, m.effectiveMessageId)
    }
    private func filterBlocked(_ list: [Message]) -> [Message] { list.filter { !isBlocked($0) } }
    private func sorted(_ list: [Message]) -> [Message] {
        list.sorted { ($0.createdDate ?? .distantPast) > ($1.createdDate ?? .distantPast) }
    }
    private func save() {
        LocalUserStore.cachedMessagesRaw = try? JSONEncoder().encode(messages)
    }
}
