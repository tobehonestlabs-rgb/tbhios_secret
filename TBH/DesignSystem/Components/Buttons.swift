import SwiftUI

/// Press feedback used by every tappable surface: a quick spring squash plus a light haptic.
public struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    var haptic: Bool = true
    public init(scale: CGFloat = 0.96, haptic: Bool = true) { self.scale = scale; self.haptic = haptic }
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(.spring(response: 0.28, dampingFraction: 0.62), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { pressed in
                if pressed && haptic { Haptics.tap() }
            }
    }
}

/// The big filled pill button (Android: Button with RoundedCornerShape(32-34dp)).
public struct TbhPrimaryButton: View {
    @Environment(\.tbh) private var c
    let title: String
    var height: CGFloat = 64
    var enabled: Bool = true
    var loading: Bool = false
    var fill: Color? = nil
    var textColor: Color? = nil
    var font: Font = .inter(size: 20, weight: .semiBold)
    let action: () -> Void

    public init(_ title: String, height: CGFloat = 64, enabled: Bool = true, loading: Bool = false,
                fill: Color? = nil, textColor: Color? = nil, font: Font = .inter(size: 20, weight: .semiBold),
                action: @escaping () -> Void) {
        self.title = title; self.height = height; self.enabled = enabled; self.loading = loading
        self.fill = fill; self.textColor = textColor; self.font = font; self.action = action
    }

    public var body: some View {
        Button(action: { if enabled && !loading { action() } }) {
            Text(title)
                .font(font)
                .foregroundColor(enabled ? (textColor ?? c.onPrimaryButton) : c.onDisabledButton)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(
                    Capsule().fill(enabled ? (fill ?? c.primaryButton) : c.disabledButton)
                )
                .loadingShimmer(loading, highlight: textColor ?? c.onPrimaryButton)
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .animation(.easeInOut(duration: 0.2), value: enabled)
    }
}

/// The app's one back button: 40pt surface circle with a chevron (Android TbhBackButton).
public struct TbhBackButton: View {
    @Environment(\.tbh) private var c
    let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }
    public var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(c.textPrimary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(c.surface))
                .shadow(color: .black.opacity(c.isDark ? 0.4 : 0.12), radius: 2, y: 1)
        }
        .buttonStyle(PressableStyle(scale: 0.88))
        .accessibilityLabel("Back")
    }
}

/// "—— Or ——"
public struct OrDivider: View {
    @Environment(\.tbh) private var c
    var onDark = false
    public init(onDark: Bool = false) { self.onDark = onDark }
    public var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(onDark ? Color.white.opacity(0.22) : c.divider).frame(height: onDark ? 1 : 2)
            Text("  Or  ").font(.inter(size: 18)).foregroundColor(onDark ? Color.white.opacity(0.6) : c.textTertiary)
            Rectangle().fill(onDark ? Color.white.opacity(0.22) : c.divider).frame(height: onDark ? 1 : 2)
        }
    }
}
