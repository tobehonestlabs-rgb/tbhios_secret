import UIKit
import SwiftUI

/// Message share and reply cards (Android PublicReply, GeneratePhotoReplyShareCard,
/// GenerateShareMessageCard, GenerateShareImageMessageCard). Same sizes and offsets.
extension ShareCards {
    private static let W: CGFloat = 1080, H: CGFloat = 1920
    private static let ink = UIColor(red: 13 / 255, green: 13 / 255, blue: 13 / 255, alpha: 1)

    private static func render(_ draw: (CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: f).image { draw($0.cgContext) }
    }

    private static func drawLogo(top: CGFloat) -> CGFloat {
        guard let logo = UIImage(named: "tbh_white_color") else { return 0 }
        let lw: CGFloat = 210, lh = logo.size.height * lw / logo.size.width
        logo.draw(in: CGRect(x: (W - lw) / 2, y: top, width: lw, height: lh))
        return lh
    }

    private static func logoHeight() -> CGFloat {
        guard let logo = UIImage(named: "tbh_white_color") else { return 88 }
        return logo.size.height * 210 / logo.size.width
    }

    private static func drawArrows(at y: CGFloat, limit: CGFloat) {
        guard let a = UIImage(named: "arrows") else { return }
        let aw: CGFloat = 140, ah = a.size.height * aw / a.size.width
        guard y + ah < H - limit else { return }
        a.draw(in: CGRect(x: (W - aw) / 2, y: y, width: aw, height: ah), blendMode: .normal, alpha: 200 / 255)
    }

    private static func topRounded(_ r: CGRect, _ radius: CGFloat) -> UIBezierPath {
        UIBezierPath(roundedRect: r, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: radius, height: radius))
    }
    private static func bottomRounded(_ r: CGRect, _ radius: CGFloat) -> UIBezierPath {
        UIBezierPath(roundedRect: r, byRoundingCorners: [.bottomLeft, .bottomRight], cornerRadii: CGSize(width: radius, height: radius))
    }

    /// Black "anonymous message" band + white box with the text. Returns the total height.
    @discardableResult
    private static func messageBox(top: CGFloat, text: String, bandH: CGFloat, bandFont: CGFloat, textSize: CGFloat,
                                   maxH: CGFloat, minSize: CGFloat, pad: CGFloat, extra: CGFloat, minWhite: CGFloat) -> CGFloat {
        let boxW: CGFloat = 936, left = (W - boxW) / 2
        let maxTextW = boxW - pad * 2
        let (layout, lh) = CardDraw.fitted(text.isEmpty ? " " : text, font: CardDraw.outfit(textSize, bold: true),
                                           width: maxTextW, maxHeight: maxH, minSize: minSize, color: ink)
        let whiteH = max(lh + extra, minWhite)
        ink.setFill(); topRounded(CGRect(x: left, y: top, width: boxW, height: bandH), 44).fill()
        let p = NSMutableParagraphStyle(); p.alignment = .center
        let band = NSAttributedString(string: LanguageManager.current.strings.cardBandeauText, attributes: [
            .font: CardDraw.outfit(bandFont, bold: true), .foregroundColor: UIColor.white, .paragraphStyle: p])
        let bh = band.boundingRect(with: CGSize(width: boxW - 40, height: 200), options: .usesLineFragmentOrigin, context: nil).height
        band.draw(in: CGRect(x: left + 20, y: top + (bandH - bh) / 2, width: boxW - 40, height: bh + 4))
        UIColor.white.setFill(); bottomRounded(CGRect(x: left, y: top + bandH, width: boxW, height: whiteH), 44).fill()
        layout.draw(with: CGRect(x: left + pad, y: top + bandH + (whiteH - lh) / 2, width: maxTextW, height: lh),
                    options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return bandH + whiteH
    }

    /// White "me: …" reply box. Returns its height.
    private static func replyBox(top: CGFloat, reply: String, textSize: CGFloat, maxH: CGFloat, minSize: CGFloat,
                                 pad: CGFloat, extra: CGFloat, minH: CGFloat) -> CGFloat {
        let boxW: CGFloat = 936, left = (W - boxW) / 2
        let t = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatted = t.lowercased().hasPrefix("me:") ? t : "me: \(t)"
        let (layout, lh) = CardDraw.fitted(formatted, font: CardDraw.outfit(textSize, bold: true), width: boxW - pad * 2,
                                           maxHeight: maxH, minSize: minSize, color: ink, align: .natural)
        let h = max(lh + extra, minH)
        UIColor.white.setFill()
        UIBezierPath(roundedRect: CGRect(x: left, y: top, width: boxW, height: h), cornerRadius: 36).fill()
        layout.draw(with: CGRect(x: left + pad, y: top + (h - lh) / 2, width: boxW - pad * 2, height: lh),
                    options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return h
    }

    private static func photo(_ url: String, blur: Bool) async -> UIImage {
        let img = await CardDraw.loadImage(url) ?? UIImage.solid(.darkGray, size: CGSize(width: 860, height: 860))
        if blur, let b = CardDraw.blurred(img, size: CGSize(width: 86, height: 86), radius: 8) { return b }
        return img
    }

    private static func drawRoundedPhoto(_ img: UIImage, in rect: CGRect, radius: CGFloat, ctx: CGContext) {
        ctx.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: radius).addClip()
        CardDraw.drawCenterCrop(img, in: rect)
        ctx.restoreGState()
    }

    // MARK: Public cards

    /// Story reply: anonymous message box + "me: reply".
    public static func publicReply(message: String, reply: String, gradient: [Color], userPfp: String?) async -> UIImage {
        let pfp = await CardDraw.loadImage(userPfp)
        return render { ctx in
            CardDraw.background(ctx, pfp: pfp, size: CGSize(width: W, height: H), gradient: gradient.map { UIColor($0) })
            _ = drawLogo(top: 180)
            let startY: CGFloat = 340
            let total = messageBox(top: startY, text: message, bandH: 88, bandFont: 34, textSize: 58, maxH: 440,
                                   minSize: 34, pad: 48, extra: 90, minWhite: 180)
            let replyTop = startY + total + 40
            let rh = replyBox(top: replyTop, reply: reply, textSize: 62, maxH: 520, minSize: 36, pad: 48, extra: 90, minH: 170)
            drawArrows(at: replyTop + rh + 60, limit: 40)
        }
    }

    /// Story reply to a photo message.
    public static func photoReply(imageUrl: String, senderText: String?, reply: String, gradient: [Color],
                                  blur: Bool, userPfp: String?) async -> UIImage {
        let pfp = await CardDraw.loadImage(userPfp)
        let img = await photo(imageUrl, blur: blur)
        return render { ctx in
            CardDraw.background(ctx, pfp: pfp, size: CGSize(width: W, height: H), gradient: gradient.map { UIColor($0) })
            _ = drawLogo(top: 180)
            let left = (W - 936) / 2
            drawRoundedPhoto(img, in: CGRect(x: left, y: 310, width: 936, height: 580), radius: 36, ctx: ctx)
            var y: CGFloat = 310 + 580 + 28
            if let t = senderText, !t.trimmingCharacters(in: .whitespaces).isEmpty {
                y += messageBox(top: y, text: t, bandH: 74, bandFont: 30, textSize: 50, maxH: 260, minSize: 32,
                                pad: 40, extra: 60, minWhite: 0) + 28
            }
            let rh = replyBox(top: y, reply: reply, textSize: 58, maxH: 400, minSize: 34, pad: 40, extra: 80, minH: 150)
            drawArrows(at: y + rh + 40, limit: 30)
        }
    }

    /// Share a text message without replying.
    public static func messageCard(_ message: String, gradient: [Color], userPfp: String?) async -> UIImage {
        let pfp = await CardDraw.loadImage(userPfp)
        return render { ctx in
            CardDraw.background(ctx, pfp: pfp, size: CGSize(width: W, height: H), gradient: gradient.map { UIColor($0) })
            _ = drawLogo(top: 220)
            // Height first so the box can be centred.
            let (_, lh) = CardDraw.fitted(message.isEmpty ? " " : message, font: CardDraw.outfit(62, bold: true),
                                          width: 936 - 96, maxHeight: 650, minSize: 36)
            let total = 92 + max(lh + 110, 240)
            let top = (H - total) / 2 - 40
            messageBox(top: top, text: message, bandH: 92, bandFont: 34, textSize: 62, maxH: 650, minSize: 36,
                       pad: 48, extra: 110, minWhite: 240)
            drawArrows(at: top + total + 80, limit: 60)
        }
    }

    /// Share a photo message without replying.
    public static func imageMessageCard(imageUrl: String, message: String, gradient: [Color], blur: Bool, userPfp: String?) async -> UIImage {
        let pfp = await CardDraw.loadImage(userPfp)
        let img = await photo(imageUrl, blur: blur)
        return render { ctx in
            CardDraw.background(ctx, pfp: pfp, size: CGSize(width: W, height: H), gradient: gradient.map { UIColor($0) })
            let s: CGFloat = 860, imgTop: CGFloat = 270
            let rect = CGRect(x: (W - s) / 2, y: imgTop, width: s, height: s)
            _ = drawLogo(top: imgTop - logoHeight() - 32)
            drawRoundedPhoto(img, in: rect, radius: 48, ctx: ctx)
            UIColor(white: 1, alpha: 30 / 255).setStroke()
            let border = UIBezierPath(roundedRect: rect, cornerRadius: 48); border.lineWidth = 3; border.stroke()
            let top = imgTop + s + 35
            let total = messageBox(top: top, text: message, bandH: 88, bandFont: 34, textSize: 56, maxH: 360, minSize: 34,
                                   pad: 48, extra: 90, minWhite: 180)
            drawArrows(at: top + total + 50, limit: 40)
        }
    }
}

extension UIImage {
    static func solid(_ color: UIColor, size: CGSize) -> UIImage {
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).image { ctx in color.setFill(); ctx.fill(CGRect(origin: .zero, size: size)) }
    }
}
