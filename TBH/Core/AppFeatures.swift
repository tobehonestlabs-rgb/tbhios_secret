import Foundation

/// Switches for features that are not ready on iOS yet.
public enum AppFeatures {
    /// TBH Pro needs its App Store subscriptions (tbh_pro_week, tbh_pro_month) and the
    /// Paid Applications agreement. Until then, every way into the purchase sheet is hidden.
    public static let proEnabled = false
}
