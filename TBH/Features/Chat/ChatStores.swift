import SwiftUI
import Combine
import Supabase

// Android chat/ChatViewModels.kt: realtime for speed, polling as the safety net.

/// Conversation list: realtime on both participant columns, refresh every 30 s otherwise.
@MainActor
final class ConversationListStore: ObservableObject {
    static let shared = ConversationListStore()
    @Published private(set) var conversations: [ConversationModel] = []
    @Published private(set) var loading = true
    @Published private(set) var failed = false

    private var syncTask: Task<Void, Never>?
    private var channel: RealtimeChannelV2?
    private var wake: (() -> Void)?

    var userId: String { ChatApi.currentUserId }

    func start() {
        guard syncTask == nil else { kick(); return }
        let me = userId
        guard !me.isEmpty else { loading = false; return }
        let ch = SB.client.channel("conversations-\(me)-\(UUID().uuidString)")
        let a = ch.postgresChange(AnyAction.self, schema: "public", table: SupabaseKeys.conversationsTable, filter: .eq("participant_1", value: me))
        let b = ch.postgresChange(AnyAction.self, schema: "public", table: SupabaseKeys.conversationsTable, filter: .eq("participant_2", value: me))
        channel = ch
        syncTask = Task { [weak self] in
            let listeners = [a, b].map { stream in Task { [weak self] in for await _ in stream { self?.kick() } } }
            Task { try? await ch.subscribeWithError() }
            defer { listeners.forEach { $0.cancel() } }
            while !Task.isCancelled {
                await self?.refresh(me)
                await self?.waitForWake(seconds: 30)
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
    }

    func stop() {
        syncTask?.cancel(); syncTask = nil
        if let ch = channel { channel = nil; Task { await SB.client.removeChannel(ch) } }
    }

    func reset() { stop(); conversations = []; loading = true; failed = false }

    func retry() {
        loading = conversations.isEmpty; failed = false
        kick()
    }

    /// Pull to refresh: fetches now and returns when done, so the spinner stays until the list is fresh.
    func refreshNow() async {
        let me = userId
        guard !me.isEmpty else { return }
        failed = false
        await refresh(me)
        Haptics.soft()
    }

    /// The server already hides a blocked conversation; this only spares the wait for the next refresh.
    func removeBlocked(_ id: String) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { conversations.removeAll { $0.id == id } }
        kick()
    }

    func delete(_ id: String) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { conversations.removeAll { $0.id == id } }
        Task {
            if !(await Backend.deleteConversation(id)) {
                ToastCenter.shared.show(LanguageManager.shared.texts.chat.actionFailed, error: true)
            }
            kick()
        }
    }

    private func kick() { wake?(); wake = nil }

    private func waitForWake(seconds: Double) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var done = false
            let finish = { if !done { done = true; cont.resume() } }
            wake = finish
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { finish() }
        }
    }

    private func refresh(_ me: String) async {
        do {
            let fresh = try await ChatApi.conversations(me)
            if fresh != conversations {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { conversations = fresh }
            }
            loading = false; failed = false
        } catch {
            loading = false; failed = true
        }
    }
}

/// One conversation: realtime inserts/updates and typing, plus a 15 s poll; merges the outbox on top.
@MainActor
final class ChatThreadStore: ObservableObject {
    let conversationId: String
    let userId = ChatApi.currentUserId

    @Published private(set) var conversation: ConversationModel?
    @Published private(set) var serverMessages: [ChatMessageModel] = []
    @Published private(set) var loading = true
    @Published private(set) var failed = false
    @Published private(set) var hasOlder = false
    @Published private(set) var loadingOlder = false
    @Published private(set) var otherTyping = false

    private var syncTask: Task<Void, Never>?
    private var events: RealtimeChannelV2?
    private var typing: RealtimeChannelV2?
    private var wake: (() -> Void)?
    private var wokeUp = false
    private var typingExpiry: Task<Void, Never>?
    private var lastTypingSent = Date.distantPast
    private var outboxWatch: AnyCancellable?
    private(set) var knownPhotos: [String: String] = [:]
    private(set) var knownVoices: [String: String] = [:]

    init(conversationId: String) {
        self.conversationId = conversationId
        outboxWatch = ChatOutbox.shared.$items.sink { [weak self] items in
            Task { @MainActor in self?.outboxChanged(items) }
        }
    }

    // MARK: Derived state (server list + my pending sends)

    private var mine: [OutboxItem] {
        ChatOutbox.shared.items.filter { $0.message.conversation_id == conversationId && $0.message.sender_id == userId }
    }
    var messages: [ChatMessageModel] {
        let onServer = Set(serverMessages.map(\.id))
        return mergeMessages(mine.filter { !onServer.contains($0.message.id) }.map(\.message), serverMessages)
    }
    var sendStates: [String: SendState] {
        let onServer = Set(serverMessages.map(\.id))
        return Dictionary(mine.filter { !onServer.contains($0.message.id) }.map { ($0.message.id, $0.state) }, uniquingKeysWith: { a, _ in a })
    }

    private func outboxChanged(_ items: [OutboxItem]) {
        for i in items where i.message.conversation_id == conversationId {
            if let p = i.localPhoto { knownPhotos[i.message.id] = p }
            if let v = i.localVoice { knownVoices[i.message.id] = v }
        }
        let sent = items.filter { $0.state == .sent && $0.message.conversation_id == conversationId }.map(\.message)
        if !sent.isEmpty { Task { await absorb(sent) } }
        objectWillChange.send()
    }

    // MARK: Sync

    func start() {
        guard syncTask == nil else { return }
        if UITestHooks.chatHarness {
            // UI tests: a full local conversation, no network.
            let now = Date()
            serverMessages = (0..<30).map { i in
                ChatMessageModel(id: "t\(i)", conversation_id: conversationId, sender_id: i % 3 == 0 ? userId : "other",
                                 content: i % 4 == 0 ? "ok" : "Message de test numéro \(i), un peu plus long pour remplir la bulle",
                                 is_read: true,
                                 created_at: ISO8601DateFormatter().string(from: now.addingTimeInterval(Double(i - 30) * 60)))
            }
            loading = false; failed = false
            return
        }
        let client = SB.client
        let ev = client.channel("chat-\(conversationId)-\(UUID().uuidString)")
        let ty = client.channel("chat-typing-\(conversationId)")
        let changes = ev.postgresChange(AnyAction.self, schema: "public", table: SupabaseKeys.conversationMessagesTable,
                                        filter: .eq("conversation_id", value: conversationId))
        let typingEvents = ty.broadcastStream(event: "typing")
        events = ev; typing = ty
        syncTask = Task { [weak self] in
            let listeners = [
                Task { [weak self] in
                    for await action in changes {
                        switch action {
                        case .insert(let a):
                            if let m = try? a.decodeRecord(as: ChatMessageModel.self, decoder: JSONDecoder()) { await self?.onIncoming(m) } else { self?.kick() }
                        case .update(let a):
                            if let m = try? a.decodeRecord(as: ChatMessageModel.self, decoder: JSONDecoder()) { await self?.onIncoming(m) } else { self?.kick() }
                        default: self?.kick()
                        }
                    }
                },
                Task { [weak self] in for await _ in typingEvents { self?.showTyping() } },
                Task { [weak self] in for await s in ev.statusChange where s == .subscribed { self?.kick() } },
            ]
            Task { try? await ev.subscribeWithError() }
            Task { try? await ty.subscribeWithError() }
            defer { listeners.forEach { $0.cancel() } }
            Task { [weak self] in await self?.loadConversation() }
            var full = true
            while !Task.isCancelled {
                guard let self else { return }
                if full { await self.loadLatest() } else { await self.pollNew() }
                full = await self.waitForWake(seconds: 15) || self.failed
            }
        }
    }

    func stop() {
        syncTask?.cancel(); syncTask = nil
        otherTyping = false
        for ch in [events, typing].compactMap({ $0 }) { Task { await SB.client.removeChannel(ch) } }
        events = nil; typing = nil
    }

    func retryLoad() {
        failed = false; loading = serverMessages.isEmpty
        kick()
        Task { await loadConversation() }
    }

    private func kick() { wokeUp = true; wake?(); wake = nil }

    /// True when woken by an event, false on timeout.
    private func waitForWake(seconds: Double) async -> Bool {
        wokeUp = false
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var done = false
            let finish = { if !done { done = true; cont.resume() } }
            wake = finish
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { finish() }
        }
        return wokeUp
    }

    private func loadConversation() async {
        guard conversation == nil else { return }
        do {
            let found = try await ChatApi.conversation(conversationId, userId: userId)
            withAnimation(.easeOut(duration: 0.2)) {
                conversation = found ?? ConversationModel(id: conversationId, participant_1: userId)
            }
        } catch {
            failed = true; loading = false
        }
    }

    private func loadLatest() async {
        do {
            let before = Set(serverMessages.map(\.id))
            let page = try await ChatApi.page(conversationId)
            let whole = page.count < ChatApi.pageSize
            let merged = reconcileLatestPage(serverMessages, page: page, knownBefore: before, wholeHistory: whole)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { serverMessages = merged }
            loading = false
            if before.isEmpty || whole { hasOlder = !whole }
            await absorb(page)
            if conversation != nil { failed = false }
        } catch {
            loading = false; failed = true
        }
        if conversation == nil && failed { await loadConversation() }
    }

    private func pollNew() async {
        guard let cursor = incrementalCursor(serverMessages, myId: userId) else { return await loadLatest() }
        if let fresh = try? await ChatApi.since(conversationId, from: cursor) { await absorb(fresh) }
    }

    /// True when an older page was added.
    @discardableResult
    func loadOlder() async -> Bool {
        guard hasOlder, !loadingOlder, let oldest = serverMessages.compactMap({ ISODate.parse($0.created_at) }).first else { return false }
        loadingOlder = true
        defer { loadingOlder = false }
        guard let page = try? await ChatApi.page(conversationId, before: oldest) else { return false }
        let merged = mergeMessages(serverMessages, page)
        let grew = merged.count > serverMessages.count
        serverMessages = merged
        hasOlder = page.count == ChatApi.pageSize && grew
        return grew
    }

    private func onIncoming(_ m: ChatMessageModel) async {
        guard m.conversation_id == conversationId else { return }
        if m.sender_id != userId && !serverMessages.contains(where: { $0.id == m.id }) {
            typingExpiry?.cancel()
            otherTyping = false
            Haptics.soft()
        }
        await absorb([m])
    }

    /// Single entry point for server messages. Read receipts only while the screen is open.
    private func absorb(_ incoming: [ChatMessageModel]) async {
        guard !incoming.isEmpty else { return }
        let merged = mergeMessages(serverMessages, incoming)
        if merged != serverMessages {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { serverMessages = merged }
        }
        ChatOutbox.shared.confirm(Set(incoming.map(\.id)))
        if syncTask != nil && incoming.contains(where: { $0.sender_id != userId && !$0.is_read }) {
            await ChatApi.markRead(conversationId, userId: userId)
        }
    }

    // MARK: Edit and delete

    /// Both return nil on success, otherwise the server's error code.
    func editMessage(_ m: ChatMessageModel, text: String) async -> String? {
        await change { try await ChatApi.editMessage(m, text: text) }
    }

    func deleteMessage(_ m: ChatMessageModel) async -> String? {
        await change { try await ChatApi.deleteMessage(m) }
    }

    private func change(_ request: () async throws -> ChatMessageModel) async -> String? {
        do {
            let saved = try await request()
            await absorb([saved])
            serverMessages = updateQuotes(serverMessages, of: saved)
            return nil
        } catch let e as ChatApi.MessageActionError {
            return e.code
        } catch {
            return "network"
        }
    }

    // MARK: Typing (the event carries no data)

    func onTyping() {
        guard let ch = typing, Date().timeIntervalSince(lastTypingSent) >= 2, ch.status == .subscribed else { return }
        lastTypingSent = Date()
        let empty: JSONObject = [:]
        Task { await ch.broadcast(event: "typing", message: empty) }
    }

    private func showTyping() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { otherTyping = true }
        typingExpiry?.cancel()
        typingExpiry = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { self?.otherTyping = false }
        }
    }

    // MARK: Sending

    func draft(text: String? = nil, gifUrl: String? = nil, replyTo: ChatMessageModel? = nil, stickerId: String? = nil) -> ChatMessageModel {
        var message = ChatMessageModel(conversation_id: conversationId, sender_id: userId, content: text, gif_url: gifUrl,
                                       reply_to_id: replyTo?.id, reply_to_content: replyTo.map(messagePreview))
        message.sticker_id = stickerId
        return message
    }
}
