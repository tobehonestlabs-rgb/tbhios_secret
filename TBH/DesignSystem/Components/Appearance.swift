import SwiftUI
import UIKit

/// Light / dark for the whole window, including the status bar.
/// Android colours a few screens the same way in both themes (the dark sign-in landing, the
/// light question pages); those screens force a style while they are on screen.
@MainActor
public final class Appearance: ObservableObject {
    public static let shared = Appearance()
    private var forcedStack: [(id: UUID, style: UIUserInterfaceStyle)] = []

    public func apply() {
        let style: UIUserInterfaceStyle = forcedStack.last?.style ?? {
            switch ThemeStore.shared.mode {
            case .light: return .light
            case .dark: return .dark
            case .system: return .unspecified
            }
        }()
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for w in ws.windows where w.overrideUserInterfaceStyle != style {
                UIView.transition(with: w, duration: 0.25, options: [.transitionCrossDissolve, .allowAnimatedContent]) {
                    w.overrideUserInterfaceStyle = style
                }
            }
        }
    }

    func push(_ id: UUID, _ style: UIUserInterfaceStyle) {
        forcedStack.removeAll { $0.id == id }
        forcedStack.append((id, style))
        apply()
    }

    func pop(_ id: UUID) {
        forcedStack.removeAll { $0.id == id }
        apply()
    }
}

private struct ForcedStyle: ViewModifier {
    let style: UIUserInterfaceStyle
    @State private var id = UUID()
    func body(content: Content) -> some View {
        content
            .onAppear { Appearance.shared.push(id, style) }
            .onDisappear { Appearance.shared.pop(id) }
    }
}

public extension View {
    /// Keeps the window (and status bar) in this style while the view is shown.
    func forceInterfaceStyle(_ style: UIUserInterfaceStyle) -> some View { modifier(ForcedStyle(style: style)) }
}
