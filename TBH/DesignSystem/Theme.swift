import SwiftUI

/// Semantic colours, same names and values as Android's `TbhColors` (ui/theme/Color.kt).
public struct TbhColors: Equatable {
    public let isDark: Bool
    public let background: Color
    public let backgroundGrouped: Color
    public let surface: Color
    public let surfaceVariant: Color
    public let surfaceStrong: Color
    public let textPrimary: Color
    public let textSecondary: Color
    public let textTertiary: Color
    public let divider: Color
    public let border: Color
    public let primaryButton: Color
    public let onPrimaryButton: Color
    public let disabledButton: Color
    public let onDisabledButton: Color
    public let scrim: Color
    public let shimmerBase: Color
    public let shimmerHighlight: Color
    public var accent: Color { TbhPalette.red }

    public static let light = TbhColors(
        isDark: false,
        background: .white, backgroundGrouped: Color(hex: 0xF8F8FA), surface: .white,
        surfaceVariant: Color(hex: 0xF5F5F5), surfaceStrong: Color(hex: 0xEEEEEE),
        textPrimary: Color(hex: 0x0D0D0D), textSecondary: Color(hex: 0x555555), textTertiary: Color(hex: 0x888888),
        divider: Color(hex: 0xE8E8E8), border: Color(hex: 0xDDDDDD),
        primaryButton: Color(hex: 0x0D0D0D), onPrimaryButton: .white,
        disabledButton: Color(hex: 0xD8D8D8), onDisabledButton: Color(hex: 0x8E8E8E),
        scrim: Color.black.opacity(0.4), shimmerBase: Color(hex: 0xE9E9EC), shimmerHighlight: Color(hex: 0xF7F7F9))

    public static let dark = TbhColors(
        isDark: true,
        background: Color(hex: 0x0B0B0F), backgroundGrouped: Color(hex: 0x0B0B0F), surface: Color(hex: 0x16161B),
        surfaceVariant: Color(hex: 0x1E1E24), surfaceStrong: Color(hex: 0x26262D),
        textPrimary: .white, textSecondary: Color(hex: 0xC2C2CA), textTertiary: Color(hex: 0x8A8A94),
        divider: Color(hex: 0x26262D), border: Color(hex: 0x34343C),
        primaryButton: .white, onPrimaryButton: Color(hex: 0x0D0D0D),
        disabledButton: Color(hex: 0x2A2A31), onDisabledButton: Color(hex: 0x6E6E78),
        scrim: Color.black.opacity(0.6), shimmerBase: Color(hex: 0x1C1C22), shimmerHighlight: Color(hex: 0x2A2A32))
}

public enum TbhPalette {
    public static let black = Color(hex: 0x1C1B1B)
    public static let white = Color(hex: 0xEFEFEF)
    public static let red = Color(hex: 0xFD2A1C)
    public static let night = Color(hex: 0x0B0B0F)

    /// Card / theme gradients (TbhGradients).
    public static let gradients: [[Color]] = [
        [Color(hex: 0xFF2C37), Color(hex: 0xD72672)],
        [Color(hex: 0x5326D8), Color(hex: 0x2C37FF)],
        [Color(hex: 0x26D8A6), Color(hex: 0x27ABC9)],
        [Color(hex: 0x737373), Color(hex: 0x221F1F)],
        [Color(hex: 0xEEA17B), Color(hex: 0xFF4D00)],
    ]
    /// TbhMessagesGradients[0]
    public static let messages: [Color] = [0xFF6F84, 0xFF5887, 0xFF479F, 0xFF2546, 0xFF1E42, 0xFF5542, 0xFF6352].map { Color(hex: $0) }
    /// SendingMessageScreenGradient
    public static let sending: [Color] = [0xFF6F84, 0xFF2727, 0xFF6C53, 0xFF2546, 0xFF1E42, 0xFF5542, 0xFF6352].map { Color(hex: $0) }
}

public enum ThemeMode: String, CaseIterable, Identifiable {
    case light = "Light", dark = "Dark", system = "System"
    public var id: String { rawValue }
}

/// Light / dark / system choice (Android ThemeViewModel), persisted.
@MainActor
public final class ThemeStore: ObservableObject {
    public static let shared = ThemeStore()
    @Published public private(set) var mode: ThemeMode

    private init() {
        mode = ThemeMode(rawValue: UserDefaults.standard.string(forKey: "theme_mode") ?? "") ?? .system
    }

    public func setMode(_ mode: ThemeMode) {
        UserDefaults.standard.set(mode.rawValue, forKey: "theme_mode")
        withAnimation(.easeInOut(duration: 0.3)) { self.mode = mode }
    }

    public var colorScheme: ColorScheme? {
        switch mode {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

private struct TbhColorsKey: EnvironmentKey { static let defaultValue = TbhColors.light }

public extension EnvironmentValues {
    var tbh: TbhColors {
        get { self[TbhColorsKey.self] }
        set { self[TbhColorsKey.self] = newValue }
    }
}

/// Puts the right TbhColors in the environment for the current colour scheme.
struct TbhThemeProvider: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.environment(\.tbh, scheme == .dark ? .dark : .light)
    }
}

public extension View {
    func tbhTheme() -> some View { modifier(TbhThemeProvider()) }
}
