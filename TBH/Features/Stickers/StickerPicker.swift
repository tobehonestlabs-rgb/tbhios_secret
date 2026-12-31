import SwiftUI

/// My stickers, under the composer like the GIF picker. The first tile makes a new one.
struct StickerPicker: View {
    let onSelect: (Sticker) -> Void
    let onClose: () -> Void
    @ObservedObject private var store = StickerStore.shared
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var attempt = 0
    @State private var failed = false
    @State private var photo: PickedPhoto?
    @State private var removing: Sticker?

    private struct PickedPhoto: Identifiable {
        let id = UUID()
        let data: Data
    }

    var body: some View {
        let t = StickerText.current
        VStack(spacing: 0) {
            HStack {
                Text(t.myStickers).font(.outfit(size: 15, weight: .semiBold)).foregroundColor(c.textPrimary)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundColor(c.textPrimary).frame(width: 40, height: 40)
                }
                .accessibilityLabel(L.texts.chat.close)
            }
            .padding(.leading, 16).padding(.trailing, 12).padding(.top, 4)

            if store.stickers == nil && failed {
                ChatLoadError { attempt += 1 }.frame(maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        createTile(t)
                        if let stickers = store.stickers {
                            ForEach(stickers) { tile($0, t) }
                        } else {
                            ForEach(0..<7, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(c.shimmerBase)
                                    .aspectRatio(1, contentMode: .fit).loadingShimmer(true)
                            }
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    if store.stickers?.isEmpty == true {
                        Text(t.empty).font(.outfit(size: 13)).foregroundColor(c.muted).multilineTextAlignment(.center).padding(12)
                    }
                }
            }
        }
        .frame(height: 280)
        .background(c.surface)
        .task(id: attempt) {
            failed = false
            do { try await store.refresh() } catch { if !Task.isCancelled { failed = true } }
        }
        .fullScreenCover(item: $photo) { picked in
            StickerEditor(photoData: picked.data) { photo = nil }
        }
        .alert(t.removeTitle, isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { sticker in
            Button(t.remove, role: .destructive) { remove(sticker) }
            Button(L.texts.strings.cancel, role: .cancel) {}
        } message: { _ in Text(t.removeMessage) }
    }

    private func createTile(_ t: StickerText) -> some View {
        TBHPhotoPicker(maxDimension: 1024, onPick: { data in
            // The photo sheet has to be gone before the editor can open.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { photo = PickedPhoto(data: data) }
        }) {
            VStack(spacing: 2) {
                Image(systemName: "plus").font(.system(size: 22, weight: .semibold))
                Text(t.create).font(.outfit(size: 12, weight: .semiBold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundColor(c.primaryButton)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(c.mist))
        }
    }

    private func tile(_ sticker: Sticker, _ t: StickerText) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay(ChatImage(sources: [sticker.url], showRetry: false))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { Haptics.tap(); onSelect(sticker) }
            .onLongPressGesture(minimumDuration: 0.4) { Haptics.medium(); removing = sticker }
            .accessibilityLabel(t.sticker)
            .accessibilityAddTraits(.isButton)
    }

    private func remove(_ sticker: Sticker) {
        Task {
            do { try await store.remove(sticker.id) } catch {
                ToastCenter.shared.show(L.texts.chat.actionFailed, error: true)
            }
        }
    }
}
