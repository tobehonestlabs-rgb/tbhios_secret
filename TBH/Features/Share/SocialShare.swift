import UIKit
import SwiftUI

public enum ShareTarget: String { case instagram, snapchat, whatsapp, other }

/// iOS versions of Android shareToInstagramStory / shareToSnapchatStory / shareToWhatsApp.
///
/// Instagram's direct "add to story" URL needs a Facebook App ID (Meta made it mandatory in 2023).
/// When `FacebookAppID` is set in Info.plist we use it; until then the system share sheet opens,
/// where Instagram, Snapchat and WhatsApp offer their own Story / chat options.
@MainActor
public enum SocialShare {
    public static func share(_ image: UIImage, link: String, to target: ShareTarget) {
        let s = LanguageManager.shared.texts.strings
        Backend.markSharing(source: target.rawValue)
        switch target {
        case .instagram:
            copyLink(link)
            if openInstagramStory(image, link: link) { return }
            presentSheet(items: [image])
        case .snapchat:
            copyLink(link)
            presentSheet(items: [image])
        case .whatsapp, .other:
            presentSheet(items: [image, captionText(link: link, caption: s.shareCaption)])
        }
    }

    /// Link first, then the caption, so the link is the first thing people see
    /// and apps that cut long text off never hide it.
    static func captionText(link: String, caption: String) -> String {
        [link, caption].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    public static func copyLink(_ link: String, toast: Bool = true) {
        guard !link.isEmpty else { return }
        UIPasteboard.general.string = link
        if toast { ToastCenter.shared.show(LanguageManager.shared.texts.tutorial.linkCopied) }
    }

    private static func openInstagramStory(_ image: UIImage, link: String) -> Bool {
        guard let appId = Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String, !appId.isEmpty,
              let url = URL(string: "instagram-stories://share?source_application=\(appId)"),
              UIApplication.shared.canOpenURL(url),
              let png = image.pngData() else { return false }
        var item: [String: Any] = ["com.instagram.sharedSticker.backgroundImage": png]
        if !link.isEmpty { item["com.instagram.sharedSticker.contentURL"] = link }
        UIPasteboard.general.setItems([item], options: [.expirationDate: Date().addingTimeInterval(300)])
        UIApplication.shared.open(url)
        return true
    }

    public static func presentSheet(items: [Any]) {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        guard let top = topViewController() else { return }
        vc.popoverPresentationController?.sourceView = top.view
        top.present(vc, animated: true)
    }

    static func topViewController() -> UIViewController? {
        let root = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first { $0.isKeyWindow } }
            .first?.rootViewController
        var top = root
        while let p = top?.presentedViewController { top = p }
        return top
    }
}

/// Gradient chosen with the top-right dot (Android ThemeViewModel.currentGradientIndex), persisted.
@MainActor
public final class GradientStore: ObservableObject {
    public static let shared = GradientStore()
    @Published public private(set) var index: Int = UserDefaults.standard.integer(forKey: "gradient_index") % TbhPalette.gradients.count
    public var colors: [Color] { TbhPalette.gradients[index] }
    public func next() {
        index = (index + 1) % TbhPalette.gradients.count
        UserDefaults.standard.set(index, forKey: "gradient_index")
    }
}

/// Which platforms were shared to in the current 24 h window (Android ShareProgressStore + timer).
public enum ShareProgressStore {
    private static let d = UserDefaults.standard
    public static func hasShared(_ t: ShareTarget) -> Bool { d.bool(forKey: "shared_\(t.rawValue)") }
    public static func mark(_ t: ShareTarget) { d.set(true, forKey: "shared_\(t.rawValue)") }
    public static func reset() { for t in [ShareTarget.instagram, .snapchat, .whatsapp] { d.set(false, forKey: "shared_\(t.rawValue)") } }

    private static let expiryKey = "link_expiry_timestamp"
    public static let duration: TimeInterval = 24 * 3600
    public static var expiry: Date? {
        let t = d.double(forKey: expiryKey); return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }
    public static func resetTimer() { d.set(Date().addingTimeInterval(duration).timeIntervalSince1970, forKey: expiryKey) }
    /// 1 → 0 over the 24 h after the last share.
    public static func timerProgress(now: Date = Date()) -> Double {
        guard let e = expiry else { return 0 }
        return max(0, e.timeIntervalSince(now)) / duration
    }
    public static var isExpired: Bool { (expiry.map { Date() >= $0 }) ?? false }
}
