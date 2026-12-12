import UIKit
import CoreImage
import SwiftUI

/// Card types (Android screens/CardTypePickerSheet.kt AllCardTypes).
public struct CardType: Identifiable, Equatable {
    public let id: String
    public let emoji: String
    public let title: String
    public let subtitle: String
    public let description: String
    public let promptOverride: String?

    public static let all: [CardType] = [
        .init(id: "blow_me_up", emoji: "💣", title: "BLOW ME UP", subtitle: "Send me an anonymous photo or message", description: "Photos & messages anonymes", promptOverride: nil),
        .init(id: "confession", emoji: "🤫", title: "CONFESS TO ME", subtitle: "Tell me something you've never dared say", description: "Confessions anonymes", promptOverride: "Tell me something you've never dared say 🤫"),
        .init(id: "qa", emoji: "❓", title: "ASK ME\nANYTHING", subtitle: "Ask me anything — I will answer honestly", description: "Questions & Réponses", promptOverride: "Ask me anything, I dare you ❓"),
        .init(id: "make_laugh", emoji: "😂", title: "MAKE ME LAUGH", subtitle: "Send memes, jokes or something hilarious", description: "Mèmes et humour", promptOverride: "Make me laugh 😂 send a meme or funny message"),
        .init(id: "confess_chat", emoji: "💬", title: "CONFESS & CHAT", subtitle: "Confess something and start a conversation", description: "Confession & discussion", promptOverride: "Confess something to me 💬"),
        .init(id: "be_honest", emoji: "👀", title: "BE HONEST", subtitle: "Be honest with me, even if it hurts", description: "Sois honnête avec moi", promptOverride: "Be honest with me 👀 Tell me what you really think"),
        .init(id: "dare_me", emoji: "🎯", title: "DARE ME", subtitle: "Dare me to do something wild", description: "Défis & Action", promptOverride: "Dare me to do something 🎯"),
        .init(id: "birthday", emoji: "🎊", title: "IT'S MY\nBIRTHDAY", subtitle: "Wish me or tell me something sincere", description: "C'est mon anniversaire !", promptOverride: "It's my birthday 🎊 Send me a message!"),
    ]

    public static var selected: CardType {
        all.first { $0.id == LocalUserStore.selectedCardTypeId } ?? all[0]
    }
}

/// Drawing helpers shared by every share card (Android data/GenerateShareCards.kt).
enum CardDraw {
    static let ci = CIContext(options: [.useSoftwareRenderer: false])

    static func outfit(_ size: CGFloat, bold: Bool) -> UIFont {
        UIFont(name: bold ? "Outfit-Bold" : "Outfit-Medium", size: size)
            ?? .systemFont(ofSize: size, weight: bold ? .bold : .medium)
    }

    static func loadImage(_ url: String?) async -> UIImage? {
        guard let s = url, !s.isEmpty, let u = URL(string: s) else { return nil }
        var req = URLRequest(url: u); req.timeoutInterval = 10
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
        return UIImage(data: data)
    }

    /// Centre-crop to the target aspect, then a strong gaussian blur (like Android fastBlurBitmap).
    static func blurred(_ img: UIImage, size: CGSize, radius: CGFloat) -> UIImage? {
        let cropped = centerCrop(img, aspect: size.width / size.height, maxSide: 540)
        guard let input = CIImage(image: cropped) else { return nil }
        let out = input.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
            .cropped(to: input.extent)
        guard let cg = ci.createCGImage(out, from: input.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func centerCrop(_ img: UIImage, aspect: CGFloat, maxSide: CGFloat) -> UIImage {
        let w = img.size.width, h = img.size.height
        let src: CGRect = (w / h > aspect)
            ? CGRect(x: (w - h * aspect) / 2, y: 0, width: h * aspect, height: h)
            : CGRect(x: 0, y: (h - w / aspect) / 2, width: w, height: w / aspect)
        let scale = min(1, maxSide / max(src.width, src.height))
        let out = CGSize(width: src.width * scale, height: src.height * scale)
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1
        return UIGraphicsImageRenderer(size: out, format: f).image { _ in
            img.draw(in: CGRect(x: -src.minX * scale, y: -src.minY * scale, width: w * scale, height: h * scale))
        }
    }

    static func drawCenterCrop(_ img: UIImage, in rect: CGRect) {
        let w = img.size.width, h = img.size.height
        let s = max(rect.width / w, rect.height / h)
        img.draw(in: CGRect(x: rect.midX - w * s / 2, y: rect.midY - h * s / 2, width: w * s, height: h * s))
    }

    /// Blurred profile photo + dark veil + vignette, or the theme gradient when there is no photo.
    static func background(_ ctx: CGContext, pfp: UIImage?, size: CGSize, gradient: [UIColor]) {
        let rect = CGRect(origin: .zero, size: size)
        if let pfp, let b = blurred(pfp, size: CGSize(width: 270, height: 480), radius: 22) {
            b.draw(in: rect)
            UIColor(white: 0, alpha: 125 / 255).setFill(); ctx.fill(rect)
        } else if !gradient.isEmpty {
            let cs = CGColorSpaceCreateDeviceRGB()
            if let g = CGGradient(colorsSpace: cs, colors: gradient.map(\.cgColor) as CFArray, locations: nil) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: size.width / 2, y: size.height / 2), startRadius: 0,
                                       endCenter: CGPoint(x: size.width / 2, y: size.height / 2),
                                       endRadius: hypot(size.width, size.height) / 2, options: .drawsAfterEndLocation)
            }
            UIColor(white: 0, alpha: 120 / 255).setFill(); ctx.fill(rect)
        } else {
            UIColor(red: 15 / 255, green: 15 / 255, blue: 18 / 255, alpha: 1).setFill(); ctx.fill(rect)
        }
        vignette(ctx, size: size)
    }

    static func vignette(_ ctx: CGContext, size: CGSize) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors = [UIColor.clear.cgColor, UIColor(white: 0, alpha: 165 / 255).cgColor] as CFArray
        if let g = CGGradient(colorsSpace: cs, colors: colors, locations: [0.35, 1]) {
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: size.height * 0.75,
                                   options: .drawsAfterEndLocation)
        }
    }

    /// Wraps centred text into `width`, shrinking the font until it fits `maxHeight`.
    static func fitted(_ text: String, font: UIFont, width: CGFloat, maxHeight: CGFloat, minSize: CGFloat,
                       color: UIColor = .white, align: NSTextAlignment = .center, shadow: NSShadow? = nil) -> (NSAttributedString, CGFloat) {
        var size = font.pointSize
        while true {
            let p = NSMutableParagraphStyle(); p.alignment = align; p.lineHeightMultiple = 1.2
            var attrs: [NSAttributedString.Key: Any] = [.font: font.withSize(size), .foregroundColor: color, .paragraphStyle: p]
            if let shadow { attrs[.shadow] = shadow }
            let s = NSAttributedString(string: text, attributes: attrs)
            let h = ceil(s.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                        options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
            if h <= maxHeight || size <= minSize { return (s, h) }
            size -= 2
        }
    }

    static func shadow(_ blur: CGFloat, y: CGFloat, alpha: CGFloat) -> NSShadow {
        let s = NSShadow(); s.shadowBlurRadius = blur; s.shadowOffset = CGSize(width: 0, height: y)
        s.shadowColor = UIColor(white: 0, alpha: alpha); return s
    }
}

public struct ShareLinkCardData {
    public var username: String
    public var instructionText: String?
    public var profilePicUrl: String?
    public var link: String
    public var isPro: Bool
}

public enum ShareCards {
    /// 1080×1920 story card with blurred photo, ring + photo, @username, prompt, arrows and logo.
    /// Same layout and numbers as Android generateShareLinkCard.
    public static func shareLinkCard(_ data: ShareLinkCardData, gradient: [Color], cardType: CardType = .selected) async -> UIImage {
        let pfp = await CardDraw.loadImage(data.profilePicUrl) ?? UIImage(named: "group_2")
        let W: CGFloat = 1080, H: CGFloat = 1920
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1; f.opaque = true
        let uiGradient = gradient.map { UIColor($0) }
        return UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: f).image { r in
            let ctx = r.cgContext
            CardDraw.background(ctx, pfp: pfp, size: CGSize(width: W, height: H), gradient: uiGradient)

            // Ring + photo
            let ringC = CGPoint(x: W / 2, y: 560), ringR: CGFloat = 210
            ctx.setStrokeColor(UIColor.white.cgColor); ctx.setLineWidth(14)
            ctx.strokeEllipse(in: CGRect(x: ringC.x - ringR, y: ringC.y - ringR, width: ringR * 2, height: ringR * 2))
            if let pfp {
                let inner = ringR - 12
                let circle = CGRect(x: ringC.x - inner, y: ringC.y - inner, width: inner * 2, height: inner * 2)
                ctx.saveGState()
                ctx.addEllipse(in: circle); ctx.clip()
                CardDraw.drawCenterCrop(pfp, in: circle)
                ctx.restoreGState()
            }

            // TBH Plus crown
            if data.isPro, let crown = UIImage(named: "crown") {
                let cw: CGFloat = 180, ch = cw * crown.size.height / crown.size.width
                ctx.saveGState()
                ctx.translateBy(x: W / 2 - ringR * 0.52, y: ringC.y - ringR + 10)
                ctx.rotate(by: -18 * .pi / 180)
                ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 16, color: UIColor(white: 0, alpha: 0.45).cgColor)
                crown.draw(in: CGRect(x: -cw / 2, y: -ch / 2, width: cw, height: ch))
                ctx.restoreGState()
            }

            // @username (baseline at ringC.y + ringR + 85, like drawText)
            let nameFont = CardDraw.outfit(76, bold: true)
            let p = NSMutableParagraphStyle(); p.alignment = .center
            let name = NSAttributedString(string: "@\(data.username)", attributes: [
                .font: nameFont, .foregroundColor: UIColor.white, .paragraphStyle: p,
                .shadow: CardDraw.shadow(12, y: 6, alpha: 1)])
            let baseline = ringC.y + ringR + 85
            name.draw(in: CGRect(x: 40, y: baseline - nameFont.ascender, width: W - 80, height: nameFont.lineHeight + 20))

            // Prompt in a frosted pill
            let promptTop = ringC.y + ringR + 140
            let promptText = (data.instructionText?.isEmpty == false ? data.instructionText : cardType.promptOverride) ?? ""
            let maxW = W * 0.82
            let (prompt, ph) = CardDraw.fitted(promptText, font: CardDraw.outfit(52, bold: false), width: maxW, maxHeight: 280,
                                               minSize: 34, shadow: CardDraw.shadow(8, y: 3, alpha: 160 / 255))
            let padH: CGFloat = 34, padV: CGFloat = 22
            let pill = CGRect(x: (W - (maxW + padH * 2)) / 2, y: promptTop, width: maxW + padH * 2, height: ph + padV * 2)
            let pillPath = UIBezierPath(roundedRect: pill, cornerRadius: 28)
            ctx.saveGState()
            pillPath.addClip()
            if let pfp, let extra = CardDraw.blurred(pfp, size: CGSize(width: 180, height: 320), radius: 40) {
                extra.draw(in: CGRect(x: 0, y: 0, width: W, height: H))
                UIColor(white: 0, alpha: 120 / 255).setFill(); ctx.fill(pill)
            } else {
                UIColor(red: 20 / 255, green: 20 / 255, blue: 24 / 255, alpha: 160 / 255).setFill(); ctx.fill(pill)
            }
            ctx.restoreGState()
            UIColor(white: 1, alpha: 75 / 255).setStroke(); pillPath.lineWidth = 3; pillPath.stroke()
            prompt.draw(with: CGRect(x: pill.minX + padH, y: pill.minY + padV, width: maxW, height: ph),
                        options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)

            // Arrows, then the TBH logo
            var arrowBottom = pill.maxY + 65
            if let arrows = UIImage(named: "arrows") {
                let aw: CGFloat = 160, ah = arrows.size.height * aw / arrows.size.width
                arrows.draw(in: CGRect(x: (W - aw) / 2, y: pill.maxY + 65, width: aw, height: ah), blendMode: .normal, alpha: 200 / 255)
                arrowBottom += ah
            }
            if let logo = UIImage(named: "tbh_white_color") {
                let lw: CGFloat = 190, lh = logo.size.height * lw / logo.size.width
                logo.draw(in: CGRect(x: (W - lw) / 2, y: arrowBottom + 300, width: lw, height: lh))
            }
        }
    }

    /// Writes a PNG to the caches folder for sharing.
    public static func write(_ image: UIImage, name: String) -> URL? {
        guard let data = image.pngData() else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }
}
