import SwiftUI
import UIKit
import ImageIO

// Shared chat pieces (Android ChatWidgets.kt, ChatMedia.kt, ChatPage.kt ChatPreferences).

extension TbhColors {
    /// Light grey for their bubbles and controls.
    var mist: Color { isDark ? surfaceVariant : Color(hex: 0xF1F1F4) }
    var muted: Color { Color(hex: 0x8E8E93) }
    var danger: Color { Color(hex: 0xFF3B30) }
}

// MARK: - Per-conversation nickname, avatar and favourite (local only)

enum ChatPreferences {
    static let avatars = ["butterflies_character", "fire_character", "hat_character", "heart_character", "sakura_character"]
    private static let d = UserDefaults.standard
    static var favorites: Set<String> { Set(d.stringArray(forKey: "favorite_conversations") ?? []) }
    static func toggleFavorite(_ id: String) {
        var f = favorites
        if f.contains(id) { f.remove(id) } else { f.insert(id) }
        d.set(Array(f), forKey: "favorite_conversations")
    }
    static func customName(_ id: String) -> String? { d.string(forKey: "conv_name_\(id)").flatMap { $0.isEmpty ? nil : $0 } }
    static func setCustomName(_ id: String, _ name: String) { d.set(name.trimmingCharacters(in: .whitespaces), forKey: "conv_name_\(id)") }
    static func avatar(_ id: String) -> String? { d.string(forKey: "conv_pfp_\(id)").flatMap { avatars.contains($0) ? $0 : nil } }
    static func setAvatar(_ id: String, _ key: String) { d.set(key, forKey: "conv_pfp_\(id)") }
}

// MARK: - Animated / still remote image with fallbacks

/// Decodes GIF/WebP (animated) and still images; memory cache by URL.
@MainActor
final class AnimatedImageCache {
    static let shared = AnimatedImageCache()
    private let cache = NSCache<NSString, UIImage>()
    init() { cache.countLimit = 120 }

    func image(_ url: String) -> UIImage? { cache.object(forKey: url as NSString) }

    func load(_ source: String) async -> UIImage? {
        if let c = image(source) { return c }
        let data: Data?
        if source.hasPrefix("/") {
            data = FileManager.default.contents(atPath: source)
        } else if let u = URL(string: source) {
            var req = URLRequest(url: u, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
            req.setValue("image/*", forHTTPHeaderField: "Accept")
            let r = try? await URLSession.shared.data(for: req)
            data = (r?.1 as? HTTPURLResponse).map { (200...299).contains($0.statusCode) } == false ? nil : r?.0
        } else { data = nil }
        guard let data else { return nil }
        let img = await Task.detached(priority: .userInitiated) { Self.decode(data) }.value
        if let img { cache.setObject(img, forKey: source as NSString) }
        return img
    }

    nonisolated static func decode(_ data: Data) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return UIImage(data: data) }
        let count = CGImageSourceGetCount(src)
        guard count > 1 else { return UIImage(data: data)?.preparingForDisplay() ?? UIImage(data: data) }
        var frames: [UIImage] = []
        var total: Double = 0
        let maxFrames = min(count, 120)
        for i in 0..<maxFrames {
            guard let cg = CGImageSourceCreateImageAtIndex(src, i, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { continue }
            frames.append(UIImage(cgImage: cg))
            let props = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any]
            let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let webp = props?[kCGImagePropertyWebPDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double)
                ?? (webp?[kCGImagePropertyWebPUnclampedDelayTime] as? Double) ?? (webp?[kCGImagePropertyWebPDelayTime] as? Double) ?? 0.1
            total += delay < 0.02 ? 0.1 : delay
        }
        return frames.isEmpty ? nil : UIImage.animatedImage(with: frames, duration: total)
    }
}

/// UIImageView wrapper so animated images play in SwiftUI.
struct AnimatedImageView: UIViewRepresentable {
    let image: UIImage
    func makeUIView(context: Context) -> UIImageView {
        let v = UIImageView()
        v.contentMode = .scaleAspectFill
        v.clipsToBounds = true
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }
    func updateUIView(_ v: UIImageView, context: Context) {
        if v.image !== image { v.image = image; if image.images != nil { v.startAnimating() } }
    }
}

/// Fixed-size image: shimmer until decoded, tries each source in turn, retry button if all fail.
struct ChatImage: View {
    let sources: [String]
    var showRetry = true
    var onLoaded: ((CGSize) -> Void)? = nil
    @Environment(\.tbh) private var c
    @State private var image: UIImage?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        ZStack {
            if let image {
                AnimatedImageView(image: image).transition(.opacity)
            } else if failed {
                c.shimmerBase
                if showRetry {
                    Button { failed = false; attempt += 1 } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 20))
                            Text(LanguageManager.shared.texts.chat.couldNotLoad).font(.outfit(size: 12))
                        }
                        .foregroundColor(c.textTertiary)
                    }
                }
            } else {
                Rectangle().fill(c.shimmerBase).loadingShimmer(true)
            }
        }
        .task(id: "\(sources.joined())#\(attempt)") {
            if let cached = sources.lazy.compactMap({ AnimatedImageCache.shared.image($0) }).first {
                image = cached; onLoaded?(cached.size); return
            }
            for s in sources {
                if let img = await AnimatedImageCache.shared.load(s) {
                    onLoaded?(img.size)
                    withAnimation(.easeOut(duration: 0.2)) { image = img }
                    return
                }
            }
            failed = true
        }
    }
}

/// Photo or GIF bubble content sized to the media's real shape: up to `maxWidth` wide,
/// height from its aspect ratio (clamped), so a GIF never sits in a too-big frame with black bars.
struct ChatMediaImage: View {
    let sources: [String]
    var maxWidth: CGFloat = 230
    var minHeight: CGFloat = 110
    var maxHeight: CGFloat = 320
    var placeholderAspect: CGFloat = 4 / 3
    @State private var aspect: CGFloat?

    init(sources: [String], maxWidth: CGFloat = 230, minHeight: CGFloat = 110, maxHeight: CGFloat = 320, placeholderAspect: CGFloat = 4 / 3) {
        self.sources = sources; self.maxWidth = maxWidth; self.minHeight = minHeight
        self.maxHeight = maxHeight; self.placeholderAspect = placeholderAspect
        let cached = sources.lazy.compactMap { AnimatedImageCache.shared.image($0) }.first
        _aspect = State(initialValue: cached.flatMap { $0.size.height > 0 ? $0.size.width / $0.size.height : nil })
    }

    var body: some View {
        let a = aspect ?? placeholderAspect
        // Wide media: full width, shorter. Tall media: full height, narrower.
        let width = min(maxWidth, maxHeight * a)
        let height = min(maxHeight, max(minHeight, width / a))
        ChatImage(sources: sources, onLoaded: { size in
            guard size.height > 0 else { return }
            let new = size.width / size.height
            if aspect == nil || abs((aspect ?? 0) - new) > 0.01 {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { aspect = new }
            }
        })
        .frame(width: width, height: height)
        .clipped()
    }
}

// MARK: - Small pieces

/// Preview line with an icon for photos, GIFs and voice notes.
struct PreviewText: View {
    let text: String?
    let color: Color
    var size: CGFloat = 12
    var weight: TBHFontWeight = .regular
    var lines = 1
    @ObservedObject private var L = LanguageManager.shared

    var body: some View {
        let kind = previewKind(text)
        HStack(spacing: 4) {
            switch kind {
            case .photo: Image(systemName: "photo").font(.system(size: size))
            case .gif: Image(systemName: "sparkles.rectangle.stack").font(.system(size: size))
            case .sticker: Image(systemName: "face.smiling").font(.system(size: size))
            case .voice: Image(systemName: "mic").font(.system(size: size))
            case .text: EmptyView()
            }
            Text(label(kind))
                .font(.outfit(size: size, weight: weight))
                .lineLimit(lines)
        }
        .foregroundColor(color)
    }

    private func label(_ kind: PreviewKind) -> String {
        switch kind {
        case .photo: return L.texts.strings.photo
        case .voice: return L.texts.chat.voiceMessage
        case .sticker: return StickerText.current.sticker
        case .gif, .text: return stripPreviewIcon(text)
        }
    }
}

struct DayPill: View {
    let day: Date
    @Environment(\.tbh) private var c
    var body: some View {
        Text(formatDay(day)).font(.outfit(size: 11, weight: .semiBold)).foregroundColor(c.muted)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(c.surfaceVariant))
    }
}

struct ChatLoadError: View {
    let onRetry: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "icloud.slash").font(.system(size: 26)).foregroundColor(c.muted)
            Text(L.texts.chat.couldNotLoad).font(.outfit(size: 14)).foregroundColor(c.textTertiary)
            Button(L.texts.chat.retry, action: onRetry)
                .font(.outfit(size: 14, weight: .semiBold)).foregroundColor(c.onPrimaryButton)
                .padding(.horizontal, 20).padding(.vertical, 9)
                .background(Capsule().fill(c.primaryButton))
                .buttonStyle(PressableStyle())
        }
        .padding(24)
    }
}

struct Bone: View {
    let w: CGFloat, h: CGFloat
    var r: CGFloat = 6
    @Environment(\.tbh) private var c
    var body: some View {
        RoundedRectangle(cornerRadius: r, style: .continuous).fill(c.shimmerBase).frame(width: w, height: h)
    }
}

struct ConversationListShimmer: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                HStack(spacing: 14) {
                    Bone(w: 44, h: 44, r: 22)
                    VStack(alignment: .leading, spacing: 8) {
                        Bone(w: i % 2 == 0 ? 150 : 115, h: 15)
                        Bone(w: i % 3 == 0 ? 210 : 170, h: 12)
                    }
                    Spacer()
                    Bone(w: 32, h: 11)
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
            }
            Spacer()
        }
        .loadingShimmer(true)
    }
}

struct ThreadShimmer: View {
    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            HStack { Bone(w: 210, h: 44, r: 20); Spacer() }
            HStack { Spacer(); Bone(w: 170, h: 40, r: 20) }
            HStack { Bone(w: 250, h: 62, r: 20); Spacer() }
            HStack { Spacer(); Bone(w: 220, h: 190, r: 20) }
            HStack { Bone(w: 160, h: 40, r: 20); Spacer() }
        }
        .padding(16)
        .loadingShimmer(true)
    }
}

struct SheetAction: View {
    let icon: String
    let label: String
    var tint: Color?
    let action: () -> Void
    @Environment(\.tbh) private var c
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 18)).frame(width: 22)
                Text(label).font(.outfit(size: 15, weight: .semiBold))
                Spacer()
            }
            .foregroundColor(tint ?? c.textPrimary)
            .padding(.horizontal, 12).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
    }
}
