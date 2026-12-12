import Foundation
import SwiftUI

/// The app languages, same list and codes as Android (`AppLanguage` in LanguageManager.kt).
public enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case english = "en", french = "fr", spanish = "es", german = "de", chinese = "zh"
    case japanese = "ja", portuguese = "pt", russian = "ru", taiwanese = "tw", polish = "pl"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .english: return "English"
        case .french: return "French"
        case .spanish: return "Spanish"
        case .german: return "German"
        case .chinese: return "Chinese"
        case .japanese: return "Japanese"
        case .portuguese: return "Portuguese"
        case .russian: return "Russian"
        case .taiwanese: return "Taiwanese"
        case .polish: return "Polish"
        }
    }

    public var nativeName: String {
        switch self {
        case .english: return "English"
        case .french: return "Français"
        case .spanish: return "Español"
        case .german: return "Deutsch"
        case .chinese: return "中文"
        case .japanese: return "日本語"
        case .portuguese: return "Português"
        case .russian: return "Русский"
        case .taiwanese: return "繁體中文"
        case .polish: return "Polski"
        }
    }

    public var flag: String {
        switch self {
        case .english: return "🇬🇧"
        case .french: return "🇫🇷"
        case .spanish: return "🇪🇸"
        case .german: return "🇩🇪"
        case .chinese: return "🇨🇳"
        case .japanese: return "🇯🇵"
        case .portuguese: return "🇧🇷"
        case .russian: return "🇷🇺"
        case .taiwanese: return "🇹🇼"
        case .polish: return "🇵🇱"
        }
    }

    public static func from(code: String) -> AppLanguage {
        AppLanguage(rawValue: code.lowercased()) ?? .english
    }

    /// Phone language, like Android's `fromSystemLocale` (zh-Hant maps to Taiwanese).
    public static var system: AppLanguage {
        let pref = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if pref.hasPrefix("zh-hant") || pref.hasPrefix("zh-tw") || pref.hasPrefix("zh-hk") { return .taiwanese }
        return AppLanguage(rawValue: String(pref.prefix(2))) ?? .english
    }
}

/// All texts for one language. Mirrors Android: `strings.x`, `strings.chat.x`, `uiText.x`, `paywallText.x`.
public struct Texts {
    public let strings: StringTable
    public let ui: UiText
    public let paywall: PaywallText
    public var chat: ChatStrings { strings.chat }
    public var tutorial: ShareTutorialStrings { strings.shareTutorial }

    private static var cache: [AppLanguage: Texts] = [:]
    private static let all: [String: [String: [String: String]]] = {
        guard let url = Bundle.main.url(forResource: "tbh_strings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: [String: [String: String]]] else {
            assertionFailure("tbh_strings.json missing")
            return [:]
        }
        return json
    }()

    public static func forLanguage(_ lang: AppLanguage) -> Texts {
        if let cached = cache[lang] { return cached }
        let code = all[lang.rawValue] != nil ? lang.rawValue : "en"
        let t = all[code] ?? [:]
        let texts = Texts(
            strings: StringTable(t["StringTable"] ?? [:], lang: code, all: all),
            ui: UiText(t["UiText"] ?? [:], lang: code, all: all),
            paywall: PaywallText(t["PaywallText"] ?? [:], lang: code, all: all)
        )
        cache[lang] = texts
        return texts
    }

    /// Default card prompts in every language: a saved prompt equal to one of these follows the app language.
    public static let allDefaultPrompts: Set<String> = {
        var set: Set<String> = [
            "Text moi annonymement, on cause mais tu es annonyme",
            "envoyez-moi des messages anonymes !",
            "envoie-moi des messages anonymes !",
            "send me anonymous messages!",
        ]
        for lang in AppLanguage.allCases { set.insert(forLanguage(lang).strings.cardPromptDefault) }
        return set
    }()
}

/// Selected app language, persisted; defaults to the phone language.
@MainActor
public final class LanguageManager: ObservableObject {
    public static let shared = LanguageManager()
    private let key = "tbh_selected_language"

    @Published public private(set) var language: AppLanguage
    @Published public private(set) var texts: Texts

    public var isSet: Bool { UserDefaults.standard.string(forKey: key) != nil }

    private init() {
        let lang = UserDefaults.standard.string(forKey: key).map(AppLanguage.from(code:)) ?? AppLanguage.system
        language = lang
        texts = Texts.forLanguage(lang)
    }

    public func setLanguage(_ lang: AppLanguage) {
        UserDefaults.standard.set(lang.rawValue, forKey: key)
        withAnimation(.easeInOut(duration: 0.25)) {
            language = lang
            texts = Texts.forLanguage(lang)
        }
    }

    /// For code outside views (notifications, errors).
    nonisolated public static var current: Texts {
        let code = UserDefaults.standard.string(forKey: "tbh_selected_language")
        return Texts.forLanguage(code.map(AppLanguage.from(code:)) ?? AppLanguage.system)
    }
}

/// `String(format:)` that accepts Android-style `%s`/`%d` placeholders (already converted to `%@`).
public func fmt(_ template: String, _ args: CVarArg...) -> String {
    String(format: template, arguments: args)
}
