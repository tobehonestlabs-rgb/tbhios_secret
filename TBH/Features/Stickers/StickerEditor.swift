import SwiftUI

/// Turns the picked photo into a sticker of my collection: cut-out, framing, outline and text.
struct StickerEditor: View {
    let photoData: Data
    let onDone: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var original: UIImage?
    @State private var cutout: StickerCutout?
    @State private var cutting = false
    @State private var removeBackground = true
    @State private var outline = true
    @State private var caption = ""
    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    // Where the running gesture started.
    @State private var zoomStart: CGFloat?
    @State private var offsetStart: CGSize?
    @State private var saving = false
    // Toasts are drawn under a full-screen cover, so the editor shows its own messages.
    @State private var notice: String?

    private var design: StickerDesign? {
        let cut = removeBackground ? cutout : nil
        guard let image = cut?.image ?? original else { return nil }
        return StickerDesign(image: image, silhouette: cut?.silhouette, zoom: zoom, offset: offset, outline: outline, text: caption)
    }

    var body: some View {
        let t = StickerText.current
        let canSave = design != nil && !cutting && !saving
        ZStack {
            c.background.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    HStack {
                        Button(action: onDone) {
                            Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).foregroundColor(c.primaryButton).frame(width: 44, height: 44)
                        }
                        .disabled(saving)
                        .accessibilityLabel(L.texts.chat.close)
                        Spacer()
                        Button(action: save) {
                            ZStack {
                                Text(t.save).font(.outfit(size: 14, weight: .bold)).opacity(saving ? 0 : 1)
                                if saving { ProgressView().tint(c.onPrimaryButton) }
                            }
                            .foregroundColor(canSave ? c.onPrimaryButton : c.muted)
                            .padding(.horizontal, 20).padding(.vertical, 11)
                            .background(Capsule().fill(canSave || saving ? c.primaryButton : c.mist))
                        }
                        .buttonStyle(PressableStyle())
                        .disabled(!canSave)
                    }
                    preview
                    Text(t.moveHint).font(.outfit(size: 12)).foregroundColor(c.muted)
                    if let notice {
                        Text(notice).font(.outfit(size: 13, weight: .medium)).foregroundColor(c.danger).multilineTextAlignment(.center)
                    }
                    Toggle(isOn: $removeBackground) { optionLabel(t.removeBackground) }.disabled(cutting || saving)
                    Toggle(isOn: $outline) { optionLabel(t.outline) }.disabled(saving)
                    ZStack(alignment: .leading) {
                        if caption.isEmpty { Text(t.textHint).font(.outfit(size: 15)).foregroundColor(c.muted).allowsHitTesting(false) }
                        TextField("", text: $caption).font(.outfit(size: 15)).foregroundColor(c.primaryButton).disabled(saving)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.mist))
                }
                .padding(.horizontal, 20).padding(.vertical, 8)
            }
        }
        .onChange(of: caption) { value in
            if value.count > StickerMaker.textMax { caption = String(value.prefix(StickerMaker.textMax)) }
        }
        .task {
            let data = photoData
            let loaded = await Task.detached(priority: .userInitiated) { StickerMaker.loadPhoto(data) }.value
            if let loaded { original = loaded } else { notice = L.texts.chat.actionFailed }
        }
        // Runs once the photo is ready, and again each time the switch is turned back on.
        .task(id: "\(original != nil)-\(removeBackground)") { await cutOut(t) }
    }

    private var preview: some View {
        GeometryReader { geo in
            let side = geo.size.width
            ZStack {
                // Checkerboard: what stays visible here is transparent in the sticker.
                Canvas { context, size in
                    let cell = size.width / 16
                    for row in 0..<16 {
                        for column in 0..<16 where (row + column) % 2 == 0 {
                            context.fill(Path(CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)), with: .color(c.surfaceStrong))
                        }
                    }
                }
                if let design {
                    // Smaller and simpler than the saved file, so it follows the fingers.
                    Image(uiImage: StickerMaker.render(design, side: 384, outlineSteps: 12)).resizable()
                }
                if design == nil && notice == nil || cutting { ProgressView().scaleEffect(1.4).tint(c.primaryButton) }
            }
            .contentShape(Rectangle())
            .gesture(drag(side).simultaneously(with: pinch))
        }
        .aspectRatio(1, contentMode: .fit)
        .background(c.mist)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func drag(_ side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                let start = offsetStart ?? offset
                offsetStart = start
                offset = CGSize(width: min(0.6, max(-0.6, start.width + value.translation.width / side)),
                                height: min(0.6, max(-0.6, start.height + value.translation.height / side)))
            }
            .onEnded { _ in offsetStart = nil }
    }

    private var pinch: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                let start = zoomStart ?? zoom
                zoomStart = start
                zoom = min(4, max(0.4, start * value))
            }
            .onEnded { _ in zoomStart = nil }
    }

    private func optionLabel(_ text: String) -> some View {
        Text(text).font(.outfit(size: 15, weight: .medium)).foregroundColor(c.primaryButton)
    }

    private func cutOut(_ t: StickerText) async {
        guard let original, removeBackground, cutout == nil, !cutting else { return }
        cutting = true
        notice = nil
        let found = await Task.detached(priority: .userInitiated) { () -> StickerCutout? in
            do { return try StickerMaker.cutOut(original) } catch {
                print("[StickerEditor] background removal failed: \(error)")
                return nil
            }
        }.value
        cutting = false
        cutout = found
        if found == nil {
            removeBackground = false
            notice = t.cutoutFailed
        }
    }

    private func save() {
        guard let design else { return }
        saving = true
        notice = nil
        Task {
            do {
                guard let png = await Task.detached(priority: .userInitiated, operation: { StickerMaker.png(design) }).value else {
                    throw StickerError(code: "render_failed")
                }
                try await StickerStore.shared.create(png: png)
                Haptics.success()
                onDone()
            } catch {
                Haptics.error()
                notice = (error as? StickerError)?.isFull == true ? StickerText.current.limitReached : L.texts.chat.actionFailed
                saving = false
            }
        }
    }
}
