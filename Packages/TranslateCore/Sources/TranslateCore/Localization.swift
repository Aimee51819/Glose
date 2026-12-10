import Foundation

/// 11 full UI languages (+ automatic System detection), including RTL Arabic.
public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case zh
    case zhHant
    case en
    case fr
    case es
    case ja
    case ko
    case de
    case it
    case pt
    case ar

    public var id: String { rawValue }

    public var isRTL: Bool {
        resolved == .ar
    }

    public var resolved: AppLanguage {
        guard self == .system else { return self }
        let code = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if code.hasPrefix("zh-hant") || code.hasPrefix("zh-tw") || code.hasPrefix("zh-hk") || code.hasPrefix("zh-mo") {
            return .zhHant
        }
        if code.hasPrefix("zh") { return .zh }
        if code.hasPrefix("fr") { return .fr }
        if code.hasPrefix("es") { return .es }
        if code.hasPrefix("ja") { return .ja }
        if code.hasPrefix("ko") { return .ko }
        if code.hasPrefix("de") { return .de }
        if code.hasPrefix("it") { return .it }
        if code.hasPrefix("pt") { return .pt }
        if code.hasPrefix("ar") { return .ar }
        return .en
    }

    public var nativeName: String {
        switch resolved {
        case .zh: return "简体中文"
        case .zhHant: return "繁體中文"
        case .en, .system: return "English"
        case .fr: return "Français"
        case .es: return "Español"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .de: return "Deutsch"
        case .it: return "Italiano"
        case .pt: return "Português"
        case .ar: return "العربية"
        }
    }

    public var localeIdentifier: String {
        switch resolved {
        case .zh: return "zh-Hans"
        case .zhHant: return "zh-Hant"
        case .en, .system: return "en"
        case .fr: return "fr"
        case .es: return "es"
        case .ja: return "ja"
        case .ko: return "ko"
        case .de: return "de"
        case .it: return "it"
        case .pt: return "pt"
        case .ar: return "ar"
        }
    }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .system: return tr("跟随系统", en: "System", fr: "Système", es: "Sistema", in: lang)
        case .zh: return "简体中文"
        case .zhHant: return "繁體中文"
        case .en: return "English"
        case .fr: return "Français"
        case .es: return "Español"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .de: return "Deutsch"
        case .it: return "Italiano"
        case .pt: return "Português"
        case .ar: return "العربية"
        }
    }
}

public enum L10n {
    nonisolated(unsafe) public static var current: AppLanguage = .system

    public static func translate(
        _ zh: String,
        en: String,
        fr: String? = nil,
        es: String? = nil,
        in lang: AppLanguage
    ) -> String {
        let resolved = lang.resolved
        switch resolved {
        case .zh:
            return zh
        case .en, .system:
            return en
        case .zhHant:
            return lookup(zh)?.zhHant ?? en
        case .fr:
            return lookup(zh)?.fr ?? fr ?? en
        case .es:
            return lookup(zh)?.es ?? es ?? en
        case .ja:
            return lookup(zh)?.ja ?? en
        case .ko:
            return lookup(zh)?.ko ?? en
        case .de:
            return lookup(zh)?.de ?? en
        case .it:
            return lookup(zh)?.it ?? en
        case .pt:
            return lookup(zh)?.pt ?? en
        case .ar:
            return lookup(zh)?.ar ?? en
        }
    }

    public static func format(
        _ zhTemplate: String,
        en: String,
        args: [String],
        in lang: AppLanguage
    ) -> String {
        var result = translate(zhTemplate, en: en, in: lang)
        for (idx, val) in args.enumerated() {
            result = result.replacingOccurrences(of: "{\(idx)}", with: val)
        }
        return result
    }
}

public func tr(
    _ zh: String,
    en: String,
    fr: String? = nil,
    es: String? = nil,
    in lang: AppLanguage = L10n.current
) -> String {
    L10n.translate(zh, en: en, fr: fr, es: es, in: lang)
}

public func trf(
    _ zhTemplate: String,
    en: String,
    _ args: String...,
    in lang: AppLanguage = L10n.current
) -> String {
    L10n.format(zhTemplate, en: en, args: args, in: lang)
}
