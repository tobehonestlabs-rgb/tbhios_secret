import SwiftUI
import UIKit

/// Small in-memory + URLCache image loader (AsyncImage on iOS 15 reloads on every appearance).
@MainActor
final class ImageCache {
    static let shared = ImageCache()
    nonisolated(unsafe) private let cache = NSCache<NSString, UIImage>()
    private var tasks: [String: Task<UIImage?, Never>] = [:]
    init() { cache.countLimit = 200 }

    /// NSCache is thread-safe, so this can be read from a view initialiser.
    nonisolated func cachedSync(_ url: String) -> UIImage? { cache.object(forKey: url as NSString) }
    func cached(_ url: String) -> UIImage? { cachedSync(url) }

    func load(_ url: String) async -> UIImage? {
        if let img = cached(url) { return img }
        if let t = tasks[url] { return await t.value }
        let t = Task<UIImage?, Never> {
            guard let u = URL(string: url) else { return nil }
            var req = URLRequest(url: u, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
            req.setValue("image/*", forHTTPHeaderField: "Accept")
            guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
            return await Task.detached(priority: .userInitiated) { UIImage(data: data)?.preparingForDisplay() ?? UIImage(data: data) }.value
        }
        tasks[url] = t
        let img = await t.value
        tasks[url] = nil
        if let img { cache.setObject(img, forKey: url as NSString) }
        return img
    }
}

struct RemoteImage<Placeholder: View>: View {
    let url: String?
    var contentMode: ContentMode = .fill
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var image: UIImage?

    init(url: String?, contentMode: ContentMode = .fill, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.url = url; self.contentMode = contentMode; self.placeholder = placeholder
        _image = State(initialValue: url.flatMap { ImageCache.shared.cachedSync($0) })
    }

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url, !url.isEmpty else { image = nil; return }
            if let img = await ImageCache.shared.load(url) {
                withAnimation(.easeOut(duration: 0.25)) { image = img }
            }
        }
    }
}

/// Round avatar with a soft placeholder.
struct Avatar: View {
    let url: String?
    var size: CGFloat
    @Environment(\.tbh) private var c
    var body: some View {
        RemoteImage(url: url) {
            ZStack {
                Circle().fill(c.surfaceStrong)
                Image(systemName: "person.fill").font(.system(size: size * 0.42)).foregroundColor(c.textTertiary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}
