import SwiftUI
import UIKit

// Chat share card (Android data/ChatSelectionCard.kt): blurred photo background, logo, the original
// anonymous message box, then the chosen bubbles (white = them, black = me), arrows at the bottom.
// ChatCardLayout does all the measuring, so the picker can ask "does this fit?" with the drawing's numbers.

private let W: CGFloat = 1080, H: CGFloat = 1920
private let side: CGFloat = 72, boxW: CGFloat = 936, logoTop: CGFloat = 150, logoW: CGFloat = 210
private let bandH: CGFloat = 88, bubbleMaxW: CGFloat = 760, padX: CGFloat = 38, padY: CGFloat = 26, gap: CGFloat = 22
private let arrowsW: CGFloat = 140
private let ink = UIColor(red: 13 / 255, green: 13 / 255, blue: 13 / 255, alpha: 1)

struct ChatCardLayout {
    struct Bubble { let isMe: Bool; let text: NSAttributedString; let textH: CGFloat; let w: CGFloat; let h: CGFloat }
    let original: NSAttributedString?
    let originalTextH: CGFloat
    let originalBoxH: CGFloat
    let bubbles: [Bubble]
    let bubblesTop: CGFloat
    let bottomLimit: CGFloat

    var bubblesHeight: CGFloat { bubbles.isEmpty ? 0 : bubbles.reduce(0) { $0 + $1.h } + CGFloat(bubbles.count - 1) * gap }
    var fits: Bool { bubblesTop + bubblesHeight <= bottomLimit }

    static func bubbleText(_ m: ChatMessageModel) -> String {
        if let c = m.content?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty, c.lowercased() != "[gif]" { return c }
        if m.sticker_id != nil { return "Sticker" }
        if !(m.gif_url ?? "").isEmpty || m.content?.lowercased() == "[gif]" { return "GIF" }
        if !(m.image_url ?? "").isEmpty { return "Photo" }
        if !(m.audio_path ?? "").isEmpty { return "🎤" }
        return " "
    }

    static func measure(original: String?, messages: [ChatMessageModel], myId: String) -> ChatCardLayout {
        let logoH = logoW * 152 / 314
        var y = logoTop + logoH + 64
        var orig: NSAttributedString?
        var origTextH: CGFloat = 0, origBoxH: CGFloat = 0
        if let o = original?.trimmingCharacters(in: .whitespacesAndNewlines), !o.isEmpty {
            let (s, h) = CardDraw.fitted(o, font: CardDraw.outfit(52, bold: true), width: boxW - 96, maxHeight: 260, minSize: 34, color: ink)
            orig = s; origTextH = h
            origBoxH = bandH + max(h + 80, 150)
            y += origBoxH + 56
        }
        let font = CardDraw.outfit(42, bold: false)
        let bubbles: [Bubble] = messages.map { m in
            let p = NSMutableParagraphStyle(); p.lineHeightMultiple = 1.15; p.lineBreakMode = .byWordWrapping
            let isMe = m.sender_id == myId
            var text = bubbleText(m)
            let maxTextW = bubbleMaxW - 2 * padX
            var s = NSAttributedString(string: text, attributes: [.font: font, .paragraphStyle: p, .foregroundColor: isMe ? UIColor.white : ink])
            var r = s.boundingRect(with: CGSize(width: maxTextW, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            let maxH = ceil(font.lineHeight * 1.15 * 4)
            while r.height > maxH + 1 && text.count > 4 {   // 4 lines max, ellipsised
                text = String(text.dropLast(max(1, text.count / 12))) .trimmingCharacters(in: .whitespaces)
                s = NSAttributedString(string: text + "…", attributes: [.font: font, .paragraphStyle: p, .foregroundColor: isMe ? UIColor.white : ink])
                r = s.boundingRect(with: CGSize(width: maxTextW, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            }
            let th = ceil(r.height)
            return Bubble(isMe: isMe, text: s, textH: th, w: min(bubbleMaxW, max(150, ceil(r.width) + 2 * padX)), h: th + 2 * padY)
        }
        let bottom = H - 110 - arrowsW * 0.7 - 56
        return ChatCardLayout(original: orig, originalTextH: origTextH, originalBoxH: origBoxH, bubbles: bubbles, bubblesTop: y, bottomLimit: bottom)
    }

    /// Default selection: the newest messages that fit, oldest → newest.
    static func fitRecent(original: String?, messages: [ChatMessageModel], myId: String) -> [String] {
        var picked: [ChatMessageModel] = []
        for m in messages.reversed() {
            picked.insert(m, at: 0)
            if !measure(original: original, messages: picked, myId: myId).fits { picked.removeFirst(); break }
        }
        return picked.map(\.id)
    }
}

extension ShareCards {
    static func chatSelectionCard(original: String?, messages: [ChatMessageModel], myId: String, gradient: [Color], userPfp: String?) async -> UIImage {
        let pfp = await CardDraw.loadImage(userPfp)
        var shown = messages
        var layout = ChatCardLayout.measure(original: original, messages: shown, myId: myId)
        while !layout.fits && shown.count > 1 {
            shown.removeFirst()
            layout = ChatCardLayout.measure(original: original, messages: shown, myId: myId)
        }
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: f).image { r in
            let ctx = r.cgContext
            CardDraw.background(ctx, pfp: pfp, size: CGSize(width: W, height: H), gradient: gradient.map { UIColor($0) })
            if let logo = UIImage(named: "tbh_white_color") {
                let lh = logoW * logo.size.height / logo.size.width
                logo.draw(in: CGRect(x: (W - logoW) / 2, y: logoTop, width: logoW, height: lh))
            }
            let left = (W - boxW) / 2
            if let o = layout.original {
                let top = layout.bubblesTop - 56 - layout.originalBoxH
                ink.setFill()
                UIBezierPath(roundedRect: CGRect(x: left, y: top, width: boxW, height: bandH), byRoundingCorners: [.topLeft, .topRight],
                             cornerRadii: CGSize(width: 44, height: 44)).fill()
                let p = NSMutableParagraphStyle(); p.alignment = .center
                let band = NSAttributedString(string: LanguageManager.current.strings.cardBandeauText,
                                              attributes: [.font: CardDraw.outfit(34, bold: true), .foregroundColor: UIColor.white, .paragraphStyle: p])
                let bh = band.boundingRect(with: CGSize(width: boxW - 40, height: 200), options: .usesLineFragmentOrigin, context: nil).height
                band.draw(in: CGRect(x: left + 20, y: top + (bandH - bh) / 2, width: boxW - 40, height: bh + 4))
                let whiteTop = top + bandH, whiteH = layout.originalBoxH - bandH
                UIColor.white.setFill()
                UIBezierPath(roundedRect: CGRect(x: left, y: whiteTop, width: boxW, height: whiteH), byRoundingCorners: [.bottomLeft, .bottomRight],
                             cornerRadii: CGSize(width: 44, height: 44)).fill()
                o.draw(with: CGRect(x: left + 48, y: whiteTop + (whiteH - layout.originalTextH) / 2, width: boxW - 96, height: layout.originalTextH + 4),
                       options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            }
            let space = layout.bottomLimit - layout.bubblesTop
            var lead = max(0, (space - layout.bubblesHeight) / 2)
            if layout.original != nil { lead *= 0.35 }
            var y = layout.bubblesTop + lead
            for b in layout.bubbles {
                let x = b.isMe ? W - side - b.w : side
                let rect = CGRect(x: x, y: y, width: b.w, height: b.h)
                let path = RoundedCorners2(tl: 40, tr: 40, br: b.isMe ? 10 : 40, bl: b.isMe ? 40 : 10).path(in: rect).cgPath
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 18, color: UIColor(white: 0, alpha: 90 / 255).cgColor)
                ctx.addPath(path); ctx.setFillColor((b.isMe ? ink : UIColor.white).cgColor); ctx.fillPath()
                ctx.restoreGState()
                if b.isMe {
                    ctx.addPath(path); ctx.setStrokeColor(UIColor(white: 1, alpha: 70 / 255).cgColor); ctx.setLineWidth(2.5); ctx.strokePath()
                }
                b.text.draw(with: CGRect(x: x + padX, y: y + padY, width: b.w - 2 * padX + 2, height: b.textH + 4),
                            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                y += b.h + gap
            }
            if let a = UIImage(named: "arrows") {
                let ah = a.size.height * arrowsW / a.size.width
                a.draw(in: CGRect(x: (W - arrowsW) / 2, y: H - 110 - ah, width: arrowsW, height: ah), blendMode: .normal, alpha: 220 / 255)
            }
        }
    }
}

/// Pick chat messages for the card, with a live preview (Android ChatShareSheet).
struct ChatShareSheet: View {
    let messages: [ChatMessageModel]
    let myId: String
    let originalMessage: String?
    let initialSelection: [String]?
    let onShare: (ShareTarget, UIImage) -> Void
    @ObservedObject private var L = LanguageManager.shared
    @ObservedObject private var profile = ProfileStore.shared
    @Environment(\.tbh) private var c
    @State private var selected: [String] = []
    @State private var hideMine = false
    @State private var fullHint = false
    @State private var preview: UIImage?
    @State private var rendering = false
    @State private var sharing: ShareTarget?

    private var candidates: [ChatMessageModel] { Array(messages.filter { $0.created_at != nil && !$0.isDeleted }.suffix(40)) }
    private var order: [String: Int] { Dictionary(uniqueKeysWithValues: candidates.enumerated().map { ($1.id, $0) }) }

    private func shown(_ ids: [String], _ hide: Bool) -> [ChatMessageModel] {
        let o = order
        return ids.sorted { (o[$0] ?? 0) < (o[$1] ?? 0) }
            .compactMap { id in candidates.first { $0.id == id } }
            .filter { !hide || $0.sender_id != myId }
    }

    private func toggle(_ id: String) {
        Haptics.select()
        if selected.contains(id) { selected.removeAll { $0 == id }; fullHint = false; return }
        let o = order
        var next = (selected + [id]).sorted { (o[$0] ?? 0) < (o[$1] ?? 0) }
        var dropped = false
        while next.count > 1 && !ChatCardLayout.measure(original: originalMessage, messages: shown(next, hideMine), myId: myId).fits {
            guard let victim = next.first(where: { $0 != id }) else { break }
            next.removeAll { $0 == victim }; dropped = true
        }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selected = next; fullHint = dropped }
        if dropped { Haptics.warning() }
    }

    var body: some View {
        let ui = ReplyUiStrings.get(L.language)
        let canShare = !shown(selected, hideMine).isEmpty || !(originalMessage ?? "").isEmpty
        VStack(spacing: 0) {
            Text(ui.shareChatTitle).font(.outfit(size: 18, weight: .bold)).foregroundColor(c.textPrimary)
            HStack(spacing: 14) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.surfaceVariant)
                    if let preview { Image(uiImage: preview).resizable().scaledToFill().transition(.opacity).id(preview) }
                    if rendering && preview != nil { ProgressView().tint(.white).scaleEffect(0.6).padding(8) }
                }
                .aspectRatio(9 / 16, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .loadingShimmer(preview == nil, highlight: c.textTertiary)
                .shadow(color: .black.opacity(0.2), radius: 10, y: 4)

                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 6) {
                            ForEach(candidates) { m in
                                pickRow(m).id(m.id)
                            }
                        }
                    }
                    .onAppear { if let id = candidates.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
                }
            }
            .frame(height: 250)
            .padding(.top, 12)

            HStack {
                Text(fullHint ? ui.cardFull : String(format: ui.selectedCount, shown(selected, hideMine).count))
                    .font(.outfit(size: 12)).foregroundColor(c.textTertiary).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(ui.hideMyMessages).font(.outfit(size: 13, weight: .semiBold)).foregroundColor(c.textPrimary)
                Toggle("", isOn: $hideMine).labelsHidden().tint(c.primaryButton)
            }
            .padding(.top, 10)

            HStack(spacing: 8) {
                target(.instagram, "instagram", "Instagram", primary: true, enabled: canShare)
                target(.snapchat, "snapchat", "Snapchat", enabled: canShare)
                target(.whatsapp, "whatsapp", "WhatsApp", enabled: canShare)
                target(.other, nil, ui.other, enabled: canShare)
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, 20).padding(.bottom, 24)
        .onAppear {
            let ids = Set(order.keys)
            selected = initialSelection?.filter { ids.contains($0) }
                ?? ChatCardLayout.fitRecent(original: originalMessage, messages: candidates, myId: myId)
        }
        .onChange(of: hideMine) { _ in fullHint = false }
        .task(id: "\(selected.joined(separator: ","))#\(hideMine)") {
            if preview != nil { try? await Task.sleep(nanoseconds: 300_000_000) }
            guard !Task.isCancelled else { return }
            rendering = true
            let img = await render()
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { preview = img }
            rendering = false
        }
    }

    private func render() async -> UIImage {
        await ShareCards.chatSelectionCard(original: originalMessage, messages: shown(selected, hideMine), myId: myId,
                                           gradient: TbhPalette.messages, userPfp: profile.profile?.pfp)
    }

    private func pickRow(_ m: ChatMessageModel) -> some View {
        let isMe = m.sender_id == myId
        let checked = selected.contains(m.id)
        let dimmed = hideMine && isMe
        return Button { toggle(m.id) } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle().stroke(checked ? c.primaryButton : c.border, lineWidth: 1.5)
                    if checked {
                        Circle().fill(c.primaryButton)
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundColor(c.onPrimaryButton)
                    }
                }
                .frame(width: 20, height: 20)
                .scaleEffect(checked ? 1.08 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.5), value: checked)
                Text(ChatCardLayout.bubbleText(m)).font(.outfit(size: 12))
                    .foregroundColor(isMe ? c.onPrimaryButton : c.textPrimary).lineLimit(2)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill((isMe ? c.primaryButton : c.surfaceVariant).opacity(dimmed ? 0.35 : 1)))
                    .frame(maxWidth: .infinity, alignment: isMe ? .trailing : .leading)
            }
            .padding(.vertical, 3).padding(.horizontal, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func target(_ t: ShareTarget, _ icon: String?, _ label: String, primary: Bool = false, enabled: Bool) -> some View {
        let fg = primary ? c.onPrimaryButton : c.textPrimary
        return Button {
            guard enabled, sharing == nil else { return }
            sharing = t
            Task { let img = await render(); sharing = nil; onShare(t, img) }
        } label: {
            VStack(spacing: 4) {
                if sharing == t { ProgressView().tint(fg).scaleEffect(0.8).frame(height: 20) }
                else if let icon { Image(icon).resizable().renderingMode(.template).scaledToFit().frame(width: 20, height: 20).foregroundColor(fg) }
                else { Image(systemName: "ellipsis").font(.system(size: 18, weight: .bold)).foregroundColor(fg).frame(height: 20) }
                Text(label).font(.outfit(size: 11, weight: .semiBold)).foregroundColor(fg).lineLimit(1)
            }
            .frame(maxWidth: .infinity).frame(height: 64)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(primary ? c.primaryButton : c.surfaceVariant))
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
    }
}
