import UIKit

/// One place for haptics, so every tap feels the same across the app.
public enum Haptics {
    public static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    public static func soft() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    public static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    public static func rigid() { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
    public static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    public static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    public static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    public static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}
