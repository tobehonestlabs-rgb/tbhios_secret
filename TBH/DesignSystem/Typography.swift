import SwiftUI

public enum TBHFontWeight {
    case regular
    case medium
    case semiBold
    case bold
    case extraBold
    case black
}

extension Font {
    public static func outfit(size: CGFloat, weight: TBHFontWeight = .regular) -> Font {
        let name: String
        let systemWeight: Font.Weight
        
        switch weight {
        case .regular:
            name = "Outfit-Regular"
            systemWeight = .regular
        case .medium:
            name = "Outfit-Medium"
            systemWeight = .medium
        case .semiBold:
            name = "Outfit-SemiBold"
            systemWeight = .semibold
        case .bold:
            name = "Outfit-Bold"
            systemWeight = .bold
        case .extraBold:
            name = "Outfit-ExtraBold"
            systemWeight = .heavy
        case .black:
            name = "Outfit-ExtraBold"
            systemWeight = .black
        }
        
        if UIFont(name: name, size: size) != nil {
            return Font.custom(name, size: size)
        }
        return Font.system(size: size, weight: systemWeight, design: .rounded)
    }
    
    public static func inter(size: CGFloat, weight: TBHFontWeight = .regular) -> Font {
        let name: String
        let systemWeight: Font.Weight
        
        switch weight {
        case .regular:
            name = "Inter18pt-Regular"
            systemWeight = .regular
        case .medium:
            name = "Inter18pt-Medium"
            systemWeight = .medium
        case .semiBold:
            name = "Inter18pt-SemiBold"
            systemWeight = .semibold
        case .bold, .extraBold, .black:
            name = "Inter18pt-Bold"
            systemWeight = .bold
        }
        
        if UIFont(name: name, size: size) != nil {
            return Font.custom(name, size: size)
        }
        return Font.system(size: size, weight: systemWeight, design: .default)
    }
}
