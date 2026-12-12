import SwiftUI

/// GIPHY search under the composer (Android chat/GifPicker.kt). Same public client key as Android.
private let giphyKey = "cjjKeMDrTNqAVwnlTOHuu8UIUYY5GZe9"

private struct GiphyItem: Identifiable, Equatable {
    let id: String
    let preview: [String]
    let sendUrl: String
}

private func fetchGifs(_ query: String) async throws -> [GiphyItem] {
    let q = query.trimmingCharacters(in: .whitespaces)
    var comps = URLComponents(string: "https://api.giphy.com/v1/gifs/\(q.isEmpty ? "trending" : "search")")!
    comps.queryItems = (q.isEmpty ? [] : [URLQueryItem(name: "q", value: q)]) +
        [URLQueryItem(name: "api_key", value: giphyKey), URLQueryItem(name: "limit", value: "30"), URLQueryItem(name: "rating", value: "g")]
    var req = URLRequest(url: comps.url!); req.timeoutInterval = 8
    let (data, resp) = try await URLSession.shared.data(for: req)
    guard (resp as? HTTPURLResponse)?.statusCode == 200,
          let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let items = json["data"] as? [[String: Any]] else { throw URLError(.badServerResponse) }
    var seen = Set<String>()
    return items.compactMap { item in
        let images = item["images"] as? [String: Any]
        func url(_ n: String) -> String? { ((images?[n] as? [String: Any])?["url"] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        guard let id = item["id"] as? String, seen.insert(id).inserted,
              let send = url("downsized_medium") ?? url("fixed_height") ?? url("downsized") ?? url("original") else { return nil }
        let small = url("fixed_width_small") ?? url("fixed_height_small")
        return GiphyItem(id: id, preview: [small].compactMap { $0 } + gifDisplayUrls(send), sendUrl: send)
    }
}

struct GifPicker: View {
    let onSelect: (String) -> Void
    let onClose: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var query = ""
    @State private var attempt = 0
    @State private var results: [GiphyItem]?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 14)).foregroundColor(c.muted)
                    ZStack(alignment: .leading) {
                        if query.isEmpty { Text(L.texts.strings.searchGifs).font(.outfit(size: 14)).foregroundColor(c.muted) }
                        TextField("", text: $query).font(.outfit(size: 14)).foregroundColor(c.textPrimary)
                            .disableAutocorrection(true)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(c.mist))
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundColor(c.textPrimary).frame(width: 40, height: 40)
                }
            }
            .padding(.horizontal, 12).padding(.top, 8)

            ZStack {
                if failed {
                    ChatLoadError { attempt += 1 }
                } else if let r = results, r.isEmpty {
                    Text(L.texts.strings.noGifsFound).font(.outfit(size: 13)).foregroundColor(c.muted)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                            if let r = results {
                                ForEach(r) { gif in
                                    Button { Haptics.tap(); onSelect(gif.sendUrl) } label: {
                                        ChatImage(sources: gif.preview, showRetry: false)
                                            .frame(height: 110).frame(maxWidth: .infinity)
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(PressableStyle(scale: 0.94))
                                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
                                }
                            } else {
                                ForEach(0..<6, id: \.self) { _ in
                                    RoundedRectangle(cornerRadius: 12).fill(c.shimmerBase).frame(height: 110).loadingShimmer(true)
                                }
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                    }
                }
            }
            .frame(maxHeight: .infinity)
            Text("Powered by GIPHY").font(.outfit(size: 10)).foregroundColor(c.muted).padding(.vertical, 4)
        }
        .frame(height: 280)
        .background(c.surface)
        .task(id: "\(query)#\(attempt)") {
            if !query.isEmpty { try? await Task.sleep(nanoseconds: 400_000_000) }
            guard !Task.isCancelled else { return }
            failed = false
            do {
                let r = try await fetchGifs(query)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) { results = r }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}
