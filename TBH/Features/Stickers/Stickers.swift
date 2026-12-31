import Foundation
import Supabase

/// One sticker of my collection. Nothing here says who made it, and the server never does either.
struct Sticker: Codable, Identifiable, Equatable {
    let id: String
    let url: String
}

/// `code` is the server's error code: too_many_stickers, invalid_image, sticker_not_found…
struct StickerError: Error {
    let code: String
    var isFull: Bool { code == "too_many_stickers" }
}

/// Sticker calls to the web API (Android StickerApi). They throw on failure.
enum StickerApi {
    private struct List: Decodable { let stickers: [Sticker] }
    private struct One: Decodable { let sticker: Sticker }
    private struct Failure: Decodable { let error: String? }

    static func list() async throws -> [Sticker] {
        try JSONDecoder().decode(List.self, from: try await call("GET")).stickers
    }

    static func create(png: Data) async throws -> Sticker {
        let boundary = "tbh-\(UUID().uuidString)"
        var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"sticker.png\"\r\nContent-Type: image/png\r\n\r\n".utf8)
        body.append(png)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        let data = try await call("POST", body: body, contentType: "multipart/form-data; boundary=\(boundary)")
        return try JSONDecoder().decode(One.self, from: data).sticker
    }

    /// Adds a sticker someone sent me.
    static func add(_ id: String) async throws -> Sticker {
        try JSONDecoder().decode(One.self, from: try await call("POST", path: "/\(id)")).sticker
    }

    static func remove(_ id: String) async throws {
        _ = try await call("DELETE", path: "/\(id)")
    }

    private static func call(_ method: String, path: String = "", body: Data? = nil, contentType: String? = nil) async throws -> Data {
        let token = try await SB.client.auth.session.accessToken
        var req = URLRequest(url: SupabaseKeys.apiBaseURL.appendingPathComponent("api/stickers\(path)"))
        req.httpMethod = method
        req.timeoutInterval = 30
        // The collection changes under the same address.
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        req.httpBody = body
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw StickerError(code: (try? JSONDecoder().decode(Failure.self, from: data))?.error ?? "HTTP \(status)")
        }
        return data
    }
}

/// My collection, newest first. Kept in memory so the picker opens at once the next time.
@MainActor
final class StickerStore: ObservableObject {
    static let shared = StickerStore()
    /// Nil until the first load.
    @Published private(set) var stickers: [Sticker]?
    private var owner: String?

    private init() {}

    func refresh() async throws {
        let me = ChatApi.currentUserId
        if owner != me {
            // Another account signed in on this phone.
            owner = me
            stickers = nil
        }
        let fresh = try await StickerApi.list()
        if owner == me { stickers = fresh }
    }

    func create(png: Data) async throws { putFirst(try await StickerApi.create(png: png)) }

    func add(_ id: String) async throws { putFirst(try await StickerApi.add(id)) }

    func remove(_ id: String) async throws {
        try await StickerApi.remove(id)
        stickers?.removeAll { $0.id == id }
    }

    private func putFirst(_ sticker: Sticker) {
        // Before the first load the list stays nil: the picker then loads the whole collection.
        guard let list = stickers else { return }
        stickers = [sticker] + list.filter { $0.id != sticker.id }
    }
}
