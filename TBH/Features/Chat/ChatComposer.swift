import SwiftUI

/// Message bar (Android Composer): reply banner, photo, GIF, growing text field, send or mic.
struct ChatComposer: View {
    @ObservedObject var store: ChatThreadStore
    @Binding var replyTo: ChatMessageModel?
    @Binding var editing: ChatMessageModel?
    let onSaveEdit: (ChatMessageModel, String) -> Void
    let canRecordVoice: Bool
    @StateObject private var voice = VoiceRecorder()
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var input = ""
    /// What was being typed before an edit; it comes back afterwards.
    @State private var draft: String?
    @State private var gifsOpen = false
    @State private var stickersOpen = false
    @FocusState private var focused: Bool
    @State private var focus15 = false
    @State private var sendBump = false

    var body: some View {
        let canSend = !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        VStack(spacing: 0) {
            if let r = replyTo {
                ReplyBanner(message: r, isMine: r.sender_id == store.userId) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { replyTo = nil }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let e = editing {
                ComposerBanner(icon: "pencil", title: MessageActionStrings.get(L.language).editing, message: e) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { editing = nil }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if voice.phase != .idle {
                VoiceComposerRow(recorder: voice) { file, ms in
                    if !ChatOutbox.shared.sendVoice(file, durationMs: ms, message: store.draft(replyTo: replyTo)) {
                        ToastCenter.shared.show(L.texts.chat.actionFailed, error: true)
                    }
                    clearReply()
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    HStack(alignment: .center, spacing: 2) {
                        if editing == nil {
                            TBHPhotoPicker(onPick: { data in
                                if !ChatOutbox.shared.sendPhoto(data, message: store.draft(replyTo: replyTo)) {
                                    ToastCenter.shared.show(L.texts.chat.actionFailed, error: true)
                                } else { Haptics.success() }
                                clearReply()
                            }) {
                                Image(systemName: "photo").font(.system(size: 19)).foregroundColor(c.textTertiary).frame(width: 40, height: 44)
                            }
                            Button {
                                Haptics.tap()
                                if !gifsOpen { setFocus(false) }
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { stickersOpen = false; gifsOpen.toggle() }
                            } label: {
                                Text("GIF").font(.outfit(size: 11, weight: .bold))
                                    .foregroundColor(gifsOpen ? c.onPrimaryButton : c.textSecondary)
                                    .padding(.horizontal, 8).padding(.vertical, 5)
                                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(gifsOpen ? c.primaryButton : c.surfaceStrong))
                            }
                            .buttonStyle(PressableStyle(scale: 0.9))
                        }
                        if editing == nil {
                            Button {
                                Haptics.tap()
                                if !stickersOpen { setFocus(false) }
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { gifsOpen = false; stickersOpen.toggle() }
                            } label: {
                                Image(systemName: stickersOpen ? "face.smiling.fill" : "face.smiling").font(.system(size: 19))
                                    .foregroundColor(stickersOpen ? c.primaryButton : c.textTertiary).frame(width: 36, height: 44)
                            }
                            .buttonStyle(PressableStyle(scale: 0.9))
                            .accessibilityLabel(StickerText.current.myStickers)
                        }
                        field
                    }
                    .padding(.horizontal, 4)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(c.mist))

                    if canRecordVoice && !canSend && editing == nil {
                        MicButton(recorder: voice) { setFocus(false); gifsOpen = false; stickersOpen = false }
                    } else {
                        Button {
                            guard canSend else { return }
                            Haptics.medium()
                            if let e = editing {
                                let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
                                if text == e.content?.trimmingCharacters(in: .whitespacesAndNewlines) {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { editing = nil }
                                } else {
                                    onSaveEdit(e, text)
                                }
                                return
                            }
                            withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { sendBump = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { sendBump = false }
                            }
                            ChatOutbox.shared.send(store.draft(text: input.trimmingCharacters(in: .whitespacesAndNewlines), replyTo: replyTo))
                            input = ""
                            clearReply()
                        } label: {
                            Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold))
                                .foregroundColor(canSend ? c.onPrimaryButton : c.muted)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(canSend ? c.primaryButton : c.mist))
                                .scaleEffect(canSend ? 1 : 0.92)
                                .rotationEffect(.degrees(sendBump ? -12 : 0))
                                .offset(y: sendBump ? -3 : 0)
                        }
                        .buttonStyle(PressableStyle(scale: 0.85))
                        .accessibilityIdentifier("chatSend")
                        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: canSend)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .animation(.spring(response: 0.3, dampingFraction: 0.75), value: canSend)
            }
            if gifsOpen {
                GifPicker(onSelect: { url in
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { gifsOpen = false }
                    ChatOutbox.shared.send(store.draft(gifUrl: url, replyTo: replyTo))
                    clearReply()
                }, onClose: { withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { gifsOpen = false } })
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if stickersOpen {
                StickerPicker(onSelect: { sticker in
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { stickersOpen = false }
                    ChatOutbox.shared.send(store.draft(gifUrl: sticker.url, replyTo: replyTo, stickerId: sticker.id))
                    clearReply()
                }, onClose: { withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { stickersOpen = false } })
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(c.background)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: replyTo?.id)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: voice.phase)
        .onChange(of: focused) { if $0 { withAnimation { gifsOpen = false; stickersOpen = false } } }
        .onChange(of: focus15) { if $0 { withAnimation { gifsOpen = false; stickersOpen = false } } }
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: editing?.id)
        .onChange(of: editing?.id) { id in
            if id != nil {
                if draft == nil { draft = input }
                input = editing?.content ?? ""
                gifsOpen = false; stickersOpen = false
                setFocus(true)
            } else {
                input = draft ?? input
                draft = nil
            }
        }
        .onChange(of: replyTo?.id) { id in if id != nil { setFocus(true) } }
        .onDisappear { voice.discard() }
    }

    @ViewBuilder private var field: some View {
        let placeholder = L.texts.strings.messagePlaceholder
        ZStack(alignment: .leading) {
            if input.isEmpty {
                Text(placeholder).font(.outfit(size: 15)).foregroundColor(c.muted).allowsHitTesting(false)
            }
            if #available(iOS 16.0, *), !UITestHooks.legacyField {
                TextField("", text: $input, axis: .vertical)
                    .lineLimit(1...5)
                    .font(.outfit(size: 15)).foregroundColor(c.primaryButton)
                    .focused($focused)
                    .accessibilityIdentifier("chatInput")
            } else {
                // iOS 15: plain one-line field. The UITextView-based box lost the keyboard on real devices.
                TextField("", text: $input)
                    .font(.outfit(size: 15)).foregroundColor(c.primaryButton)
                    .focused($focused)
                    .accessibilityIdentifier("chatInput")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 12)
        .onChange(of: input) { if !$0.trimmingCharacters(in: .whitespaces).isEmpty { store.onTyping() } }
    }

    private func setFocus(_ on: Bool) {
        focused = on
    }

    private func clearReply() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { replyTo = nil }
    }
}

private struct ReplyBanner: View {
    let message: ChatMessageModel
    let isMine: Bool
    let onCancel: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    var body: some View {
        ComposerBanner(icon: "arrowshape.turn.up.left", title: isMine ? L.texts.chat.replyToSelf : L.texts.chat.replyToThem,
                       message: message, onCancel: onCancel)
    }
}

/// Shared by the reply and edit previews.
private struct ComposerBanner: View {
    let icon: String
    let title: String
    let message: ChatMessageModel
    let onCancel: () -> Void
    @Environment(\.tbh) private var c
    var body: some View {
        HStack(spacing: 10) {
            Capsule().fill(c.primaryButton).frame(width: 3)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: icon).font(.system(size: 11))
                    Text(title).font(.outfit(size: 12, weight: .semiBold)).lineLimit(1)
                }
                .foregroundColor(c.primaryButton)
                PreviewText(text: messagePreview(message), color: c.textTertiary, size: 13)
            }
            Spacer()
            Button(action: onCancel) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundColor(c.muted).frame(width: 40, height: 40)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.isDark ? c.surfaceVariant : Color(hex: 0xF6F6F8)))
        .padding(.horizontal, 12).padding(.top, 8)
    }
}

/// iOS 15 multi-line message box (iOS 16 uses TextField(axis: .vertical)).
/// A UITextView that always takes the width it is given, wraps, grows from 1 to `maxLines`
/// lines, then scrolls. Focus is only pushed into UIKit when SwiftUI asks for a change, so a
/// re-render while the keyboard opens can never close it again.
struct GrowingTextView: View {
    @Binding var text: String
    @Binding var isFocused: Bool
    var maxLines: Int = 5
    let font: UIFont
    let color: UIColor
    @State private var height: CGFloat = 0

    var body: some View {
        Representable(text: $text, isFocused: $isFocused, height: $height, maxLines: maxLines, font: font, color: color)
            .frame(maxWidth: .infinity)
            .frame(height: max(height, ceil(font.lineHeight)))
    }

    final class SizingTextView: UITextView {
        var onWidthChange: ((UITextView) -> Void)?
        private var lastWidth: CGFloat = 0
        override func layoutSubviews() {
            super.layoutSubviews()
            if abs(bounds.width - lastWidth) > 0.5 { lastWidth = bounds.width; onWidthChange?(self) }
        }
    }

    private struct Representable: UIViewRepresentable {
        @Binding var text: String
        @Binding var isFocused: Bool
        @Binding var height: CGFloat
        let maxLines: Int
        let font: UIFont
        let color: UIColor

        func makeUIView(context: Context) -> SizingTextView {
            let tv = SizingTextView()
            tv.backgroundColor = .clear
            tv.font = font
            tv.textColor = color
            tv.tintColor = color
            tv.textContainerInset = .zero
            tv.textContainer.lineFragmentPadding = 0
            tv.textContainer.lineBreakMode = .byWordWrapping
            // Scrolling stays on so UIKit never sizes the view to one long line.
            tv.isScrollEnabled = true
            tv.showsVerticalScrollIndicator = false
            tv.alwaysBounceVertical = false
            tv.keyboardDismissMode = .none
            tv.delegate = context.coordinator
            tv.accessibilityIdentifier = "chatInput"
            tv.setContentHuggingPriority(.defaultLow, for: .horizontal)
            tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            tv.onWidthChange = { [weak coord = context.coordinator] v in coord?.recalc(v) }
            tv.text = text
            return tv
        }

        func updateUIView(_ tv: SizingTextView, context: Context) {
            let coord = context.coordinator
            coord.parent = self
            if tv.text != text { tv.text = text; coord.recalc(tv) }
            if tv.textColor != color { tv.textColor = color; tv.tintColor = color }
            if coord.appliedFocus != isFocused {
                coord.appliedFocus = isFocused
                let want = isFocused
                DispatchQueue.main.async {
                    if want && !tv.isFirstResponder { tv.becomeFirstResponder() }
                    if !want && tv.isFirstResponder { tv.resignFirstResponder() }
                }
            }
        }

        func makeCoordinator() -> Coordinator { Coordinator(self) }

        final class Coordinator: NSObject, UITextViewDelegate {
            var parent: Representable
            var appliedFocus = false
            init(_ p: Representable) { parent = p }

            func recalc(_ tv: UITextView) {
                guard tv.bounds.width > 0 else { return }
                let fit = tv.text.isEmpty ? parent.font.lineHeight
                    : tv.sizeThatFits(CGSize(width: tv.bounds.width, height: .greatestFiniteMagnitude)).height
                let maxH = ceil(parent.font.lineHeight * CGFloat(parent.maxLines))
                let h = ceil(min(max(fit, parent.font.lineHeight), maxH))
                if fit <= maxH, tv.contentOffset.y != 0 { tv.setContentOffset(.zero, animated: false) }
                if abs(h - parent.height) > 0.5 {
                    DispatchQueue.main.async {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) { self.parent.height = h }
                    }
                }
            }

            func textViewDidChange(_ tv: UITextView) {
                if parent.text != tv.text { parent.text = tv.text }
                recalc(tv)
                if tv.bounds.height < tv.contentSize.height { tv.scrollRangeToVisible(tv.selectedRange) }
            }
            func textViewDidBeginEditing(_ tv: UITextView) {
                appliedFocus = true
                if !parent.isFocused { parent.isFocused = true }
            }
            func textViewDidEndEditing(_ tv: UITextView) {
                appliedFocus = false
                if parent.isFocused { parent.isFocused = false }
            }
        }
    }
}
