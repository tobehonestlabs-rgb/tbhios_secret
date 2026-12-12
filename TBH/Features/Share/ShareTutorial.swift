import SwiftUI

public enum SharePlatform: String, CaseIterable { case instagram = "Instagram", snapchat = "Snapchat" }

/// Shows the how-to-share tutorial the first time the user shares to Instagram or Snapchat,
/// then runs the share (Android ShareTutorialGate). Place `ShareTutorialHost` once per screen.
@MainActor
final class ShareTutorialGate: ObservableObject {
    @Published var firstTime: SharePlatform?
    @Published var help: SharePlatform?
    private var pending: (() -> Void)?

    static func hasSeen(_ p: SharePlatform) -> Bool { UserDefaults.standard.bool(forKey: "seen_\(p.rawValue.lowercased())") }

    func run(_ p: SharePlatform, _ action: @escaping () -> Void) {
        if Self.hasSeen(p) { action() } else { pending = action; firstTime = p }
    }
    func showHelp(_ p: SharePlatform = .instagram) { help = p }

    func confirmFirstTime() {
        guard let p = firstTime else { return }
        UserDefaults.standard.set(true, forKey: "seen_\(p.rawValue.lowercased())")
        let a = pending; pending = nil; firstTime = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { a?() }
    }
    func cancel() { pending = nil; firstTime = nil; help = nil }
}

struct ShareTutorialHost: View {
    @ObservedObject var gate: ShareTutorialGate
    let link: String

    var body: some View {
        let shown = Binding<Bool>(
            get: { gate.firstTime != nil || gate.help != nil },
            set: { if !$0 { gate.cancel() } })
        TbhBottomSheet(isPresented: shown, cornerRadius: 28) {
            if let p = gate.firstTime ?? gate.help {
                ShareTutorialContent(initial: p, link: link, allowSwitch: gate.help != nil,
                                     launchesShare: gate.firstTime != nil) {
                    if gate.firstTime != nil { gate.confirmFirstTime() } else { gate.cancel() }
                }
            }
        }
    }
}

struct ShareHelpLink: View {
    let action: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "questionmark.circle").font(.system(size: 14))
                Text(L.texts.tutorial.helpLink).font(.outfit(size: 13, weight: .semiBold))
            }
            .foregroundColor(c.textTertiary)
            .padding(.horizontal, 10).padding(.vertical, 6)
        }
        .buttonStyle(PressableStyle())
    }
}

struct ShareTutorialContent: View {
    let initial: SharePlatform
    let link: String
    let allowSwitch: Bool
    let launchesShare: Bool
    let onConfirm: () -> Void
    @State private var platform: SharePlatform?
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c

    var body: some View {
        let t = L.texts.tutorial
        let p = platform ?? initial
        let ig = p == .instagram
        let steps: [(String, String, AnyView)] = [
            (t.step1Title, t.step1Body, AnyView(CopiedLinkArt(link: link))),
            (ig ? t.igStep2Title : t.snapStep2Title, ig ? t.igStep2Body : t.snapStep2Body, AnyView(PhoneCardArt(platform: p))),
            (ig ? t.igStep3Title : t.snapStep3Title, ig ? t.igStep3Body : t.snapStep3Body,
             ig ? AnyView(InstagramStickerArt()) : AnyView(SnapchatPaperclipArt())),
            (ig ? t.igStep4Title : t.snapStep4Title, ig ? t.igStep4Body : t.snapStep4Body, AnyView(PostStoryArt(platform: p))),
        ]
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                PlatformLogo(platform: p).frame(width: 44, height: 44).padding(.top, 8)
                Text(ig ? t.titleInstagram : t.titleSnapchat)
                    .font(.outfit(size: 22, weight: .extraBold)).foregroundColor(c.textPrimary)
                    .multilineTextAlignment(.center).padding(.top, 10)
                Text(t.subtitle).font(.outfit(size: 13)).foregroundColor(c.textTertiary)
                    .multilineTextAlignment(.center).padding(.top, 4)
                if allowSwitch {
                    HStack(spacing: 4) {
                        ForEach(SharePlatform.allCases, id: \.self) { q in
                            let sel = q == p
                            Button {
                                Haptics.select()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { platform = q }
                            } label: {
                                HStack(spacing: 6) {
                                    PlatformLogo(platform: q).frame(width: 18, height: 18)
                                    Text(q.rawValue).font(.outfit(size: 14, weight: sel ? .bold : .medium))
                                        .foregroundColor(sel ? c.textPrimary : c.textTertiary)
                                }
                                .frame(maxWidth: .infinity).frame(height: 40)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(sel ? c.surface : .clear))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(c.surfaceVariant))
                    .padding(.top, 16)
                }
                VStack(spacing: 12) {
                    ForEach(0..<steps.count, id: \.self) { i in
                        StepRow(index: i, title: steps[i].0, bodyText: steps[i].1, art: steps[i].2)
                            .id("\(p.rawValue)-\(i)")
                    }
                }
                .padding(.top, 18)
                TbhPrimaryButton(!launchesShare ? t.gotIt : (ig ? t.openInstagram : t.openSnapchat), height: 56,
                                 font: .outfit(size: 17, weight: .bold), action: onConfirm)
                    .padding(.top, 22)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
        }
        .frame(maxHeight: UIScreen.main.bounds.height * 0.82)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PlatformLogo: View {
    let platform: SharePlatform
    @Environment(\.tbh) private var c
    var body: some View {
        if platform == .instagram {
            Image("instagram").renderingMode(.template).resizable().scaledToFit().foregroundColor(c.textPrimary)
        } else {
            Image("snapchat").resizable().scaledToFit()
        }
    }
}

private struct StepRow: View {
    let index: Int
    let title: String
    let bodyText: String
    let art: AnyView
    @Environment(\.tbh) private var c
    @State private var shown = false
    var body: some View {
        HStack(spacing: 14) {
            ZStack(alignment: .topLeading) {
                art.frame(width: 92, height: 92).padding(.top, 10)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.surface))
                    .frame(width: 92, height: 92)
                Text("\(index + 1)").font(.outfit(size: 12, weight: .bold)).foregroundColor(c.onPrimaryButton)
                    .frame(width: 22, height: 22).background(Circle().fill(c.primaryButton)).padding(4)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.outfit(size: 16, weight: .bold)).foregroundColor(c.textPrimary)
                Text(bodyText).font(.outfit(size: 13)).foregroundColor(c.textSecondary).lineSpacing(3)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.surfaceVariant))
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 12)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85).delay(0.06 * Double(index))) { shown = true }
        }
    }
}

private struct Pill: View {
    let icon: String, text: String, maxWidth: CGFloat
    var accent = false
    @Environment(\.tbh) private var c
    var body: some View {
        let fg = accent ? Color(hex: 0x3B82F6) : c.textPrimary
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 9, weight: .bold))
            Text(text).font(.outfit(size: 9, weight: .bold)).lineLimit(1)
        }
        .foregroundColor(fg)
        .padding(.horizontal, 6).padding(.vertical, 4)
        .frame(maxWidth: maxWidth)
        .background(RoundedRectangle(cornerRadius: 8).fill(accent ? Color.white : c.surfaceStrong))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(accent ? c.border : .clear, lineWidth: 1))
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ToolIcon: View {
    let icon: String, highlighted: Bool
    @Environment(\.tbh) private var c
    var body: some View {
        Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            .foregroundColor(highlighted ? c.onPrimaryButton : c.textTertiary)
            .frame(width: 22, height: 22)
            .background(Circle().fill(highlighted ? c.primaryButton : c.surfaceStrong))
    }
}

private struct CopiedLinkArt: View {
    let link: String
    @Environment(\.tbh) private var c
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.on.doc").font(.system(size: 15, weight: .semibold)).foregroundColor(c.onPrimaryButton)
                .frame(width: 34, height: 34).background(Circle().fill(c.primaryButton))
            Pill(icon: "link", text: link.replacingOccurrences(of: "https://", with: "").isEmpty ? "tbht.link/…" : link.replacingOccurrences(of: "https://", with: ""), maxWidth: 80)
        }
    }
}

private struct PhoneCardArt: View {
    let platform: SharePlatform
    @Environment(\.tbh) private var c
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 10).stroke(c.textPrimary, lineWidth: 2).frame(width: 46, height: 78)
                .overlay(
                    Text("tbh").font(.outfit(size: 10, weight: .extraBold)).foregroundColor(.white)
                        .frame(width: 30, height: 40)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x0D0D0D)))
                )
            PlatformLogo(platform: platform).frame(width: 22, height: 22).offset(x: 14, y: 6)
        }
    }
}

private struct InstagramStickerArt: View {
    @Environment(\.tbh) private var c
    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                ToolIcon(icon: "textformat", highlighted: false)
                ToolIcon(icon: "face.smiling", highlighted: true)
                ToolIcon(icon: "music.note", highlighted: false)
            }
            Image(systemName: "arrow.down").font(.system(size: 11)).foregroundColor(c.textTertiary)
            Pill(icon: "link", text: "LINK", maxWidth: 80, accent: true)
        }
    }
}

private struct SnapchatPaperclipArt: View {
    @Environment(\.tbh) private var c
    var body: some View {
        HStack(spacing: 3) {
            VStack(spacing: 4) {
                ToolIcon(icon: "textformat", highlighted: false)
                ToolIcon(icon: "paperclip", highlighted: true)
                ToolIcon(icon: "music.note", highlighted: false)
            }
            Image(systemName: "arrow.right").font(.system(size: 10)).foregroundColor(c.textTertiary)
            Pill(icon: "link", text: "URL", maxWidth: 48, accent: true)
        }
    }
}

private struct PostStoryArt: View {
    let platform: SharePlatform
    @Environment(\.tbh) private var c
    var body: some View {
        VStack(spacing: 6) {
            Circle().fill(c.surfaceStrong).frame(width: 22, height: 22)
                .padding(4)
                .overlay(Circle().stroke(platform == .instagram ? Color(hex: 0xE1306C) : Color(hex: 0xFFC800), lineWidth: 2))
            HStack(spacing: 3) {
                Text(platform == .instagram ? "Story" : "My Story").font(.outfit(size: 10, weight: .bold))
                Image(systemName: "paperplane.fill").font(.system(size: 8))
            }
            .foregroundColor(c.onPrimaryButton)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(c.primaryButton))
        }
    }
}
