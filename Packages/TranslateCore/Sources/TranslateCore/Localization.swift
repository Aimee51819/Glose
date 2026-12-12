import Foundation

/// Glose UI languages (83, + automatic System detection). Mirrors `Scripts/l10n/languages.py`.
/// Raw values of the original 11 cases are persisted in user settings and must never change.
public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case en
    case zh
    case zhHant
    case ja
    case ko
    case fr
    case de
    case es
    case it
    case pt
    case ptPT = "pt-PT"
    case ar
    case ru
    case uk
    case pl
    case nl
    case sv
    case da
    case nb
    case fi
    case `is`
    case cs
    case sk
    case sl
    case hr
    case sr
    case bs
    case bg
    case ro
    case hu
    case el
    case turkish = "tr"
    case he
    case fa
    case ur
    case hi
    case bn
    case pa
    case gu
    case mr
    case ta
    case te
    case kn
    case ml
    case or
    case si
    case ne
    case th
    case vi
    case indonesian = "id"
    case ms
    case fil
    case km
    case lo
    case my
    case mn
    case kk
    case uz
    case az
    case ka
    case hy
    case et
    case lv
    case lt
    case sq
    case mk
    case ca
    case eu
    case gl
    case cy
    case ga
    case af
    case sw
    case am
    case zu
    case yo
    case so
    case ps
    case be
    case mt
    case ky
    case bo
    case ug

    public var id: String { rawValue }

    /// (resource / locale code, native display name, right-to-left)
    private var info: (code: String, native: String, rtl: Bool) {
        switch self {
        case .system: return AppLanguage.detectSystem().info
        case .en: return ("en", "English", false)
        case .zh: return ("zh-Hans", "简体中文", false)
        case .zhHant: return ("zh-Hant", "繁體中文", false)
        case .ja: return ("ja", "日本語", false)
        case .ko: return ("ko", "한국어", false)
        case .fr: return ("fr", "Français", false)
        case .de: return ("de", "Deutsch", false)
        case .es: return ("es", "Español", false)
        case .it: return ("it", "Italiano", false)
        case .pt: return ("pt", "Português (Brasil)", false)
        case .ptPT: return ("pt-PT", "Português (Portugal)", false)
        case .ar: return ("ar", "العربية", true)
        case .ru: return ("ru", "Русский", false)
        case .uk: return ("uk", "Українська", false)
        case .pl: return ("pl", "Polski", false)
        case .nl: return ("nl", "Nederlands", false)
        case .sv: return ("sv", "Svenska", false)
        case .da: return ("da", "Dansk", false)
        case .nb: return ("nb", "Norsk bokmål", false)
        case .fi: return ("fi", "Suomi", false)
        case .`is`: return ("is", "Íslenska", false)
        case .cs: return ("cs", "Čeština", false)
        case .sk: return ("sk", "Slovenčina", false)
        case .sl: return ("sl", "Slovenščina", false)
        case .hr: return ("hr", "Hrvatski", false)
        case .sr: return ("sr", "Српски", false)
        case .bs: return ("bs", "Bosanski", false)
        case .bg: return ("bg", "Български", false)
        case .ro: return ("ro", "Română", false)
        case .hu: return ("hu", "Magyar", false)
        case .el: return ("el", "Ελληνικά", false)
        case .turkish: return ("tr", "Türkçe", false)
        case .he: return ("he", "עברית", true)
        case .fa: return ("fa", "فارسی", true)
        case .ur: return ("ur", "اردو", true)
        case .hi: return ("hi", "हिन्दी", false)
        case .bn: return ("bn", "বাংলা", false)
        case .pa: return ("pa", "ਪੰਜਾਬੀ", false)
        case .gu: return ("gu", "ગુજરાતી", false)
        case .mr: return ("mr", "मराठी", false)
        case .ta: return ("ta", "தமிழ்", false)
        case .te: return ("te", "తెలుగు", false)
        case .kn: return ("kn", "ಕನ್ನಡ", false)
        case .ml: return ("ml", "മലയാളം", false)
        case .or: return ("or", "ଓଡ଼ିଆ", false)
        case .si: return ("si", "සිංහල", false)
        case .ne: return ("ne", "नेपाली", false)
        case .th: return ("th", "ไทย", false)
        case .vi: return ("vi", "Tiếng Việt", false)
        case .indonesian: return ("id", "Bahasa Indonesia", false)
        case .ms: return ("ms", "Bahasa Melayu", false)
        case .fil: return ("fil", "Filipino", false)
        case .km: return ("km", "ខ្មែរ", false)
        case .lo: return ("lo", "ລາວ", false)
        case .my: return ("my", "မြန်မာ", false)
        case .mn: return ("mn", "Монгол", false)
        case .kk: return ("kk", "Қазақ тілі", false)
        case .uz: return ("uz", "Oʻzbekcha", false)
        case .az: return ("az", "Azərbaycan", false)
        case .ka: return ("ka", "ქართული", false)
        case .hy: return ("hy", "Հայերեն", false)
        case .et: return ("et", "Eesti", false)
        case .lv: return ("lv", "Latviešu", false)
        case .lt: return ("lt", "Lietuvių", false)
        case .sq: return ("sq", "Shqip", false)
        case .mk: return ("mk", "Македонски", false)
        case .ca: return ("ca", "Català", false)
        case .eu: return ("eu", "Euskara", false)
        case .gl: return ("gl", "Galego", false)
        case .cy: return ("cy", "Cymraeg", false)
        case .ga: return ("ga", "Gaeilge", false)
        case .af: return ("af", "Afrikaans", false)
        case .sw: return ("sw", "Kiswahili", false)
        case .am: return ("am", "አማርኛ", false)
        case .zu: return ("zu", "isiZulu", false)
        case .yo: return ("yo", "Yorùbá", false)
        case .so: return ("so", "Soomaali", false)
        case .ps: return ("ps", "پښتو", true)
        case .be: return ("be", "Беларуская", false)
        case .mt: return ("mt", "Malti", false)
        case .ky: return ("ky", "Кыргызча", false)
        case .bo: return ("bo", "བོད་ཡིག", false)
        case .ug: return ("ug", "ئۇيغۇرچە", true)
        }
    }

    public var isRTL: Bool { resolved.info.rtl }

    public var resolved: AppLanguage {
        self == .system ? AppLanguage.detectSystem() : self
    }

    /// Picks the first of the user's preferred languages that Glose supports (falls back to English).
    public static func detectSystem(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        for raw in preferred {
            if let match = match(raw) { return match }
        }
        return .en
    }

    static func match(_ identifier: String) -> AppLanguage? {
        let id = identifier.replacingOccurrences(of: "_", with: "-").lowercased()
        let parts = id.split(separator: "-").map(String.init)
        guard let base = parts.first else { return nil }
        switch base {
        case "zh":
            let traditional = parts.contains("hant") || parts.contains("tw") || parts.contains("hk") || parts.contains("mo")
            return traditional ? .zhHant : .zh
        case "pt":
            // pt-PT and other non-Brazilian regions use European Portuguese.
            let region = parts.count > 1 ? parts[parts.count - 1] : "br"
            return region == "br" ? .pt : .ptPT
        case "no", "nn", "nb": return .nb
        case "tl", "fil": return .fil
        case "iw": return .he
        case "in": return .indonesian
        case "sh": return .hr
        default:
            return allCases.first { $0 != .system && $0.info.code.lowercased() == base }
        }
    }

    /// Native name of the (resolved) language, e.g. "Deutsch".
    public var nativeName: String { resolved.info.native }

    /// BCP-47 identifier used for `Locale`, the JSON table name and App Store folders.
    public var localeIdentifier: String { resolved.info.code }

    /// Picker title: native names (never translated); "System" is localized.
    public func title(in lang: AppLanguage) -> String {
        if self == .system {
            return tr("跟随系统", en: "System", fr: "Système", es: "Sistema", in: lang)
        }
        return info.native
    }

    /// Selectable languages sorted for the picker: System first, then English, Chinese, then by native name.
    public static var pickerOrder: [AppLanguage] {
        let pinned: [AppLanguage] = [.system, .en, .zh, .zhHant]
        let rest = allCases.filter { !pinned.contains($0) }
            .sorted { $0.info.native.localizedStandardCompare($1.info.native) == .orderedAscending }
        return pinned + rest
    }
}

public enum L10n {
    nonisolated(unsafe) public static var current: AppLanguage = .system

    private static let lock = NSLock()
    nonisolated(unsafe) private static var tables: [String: [String: String]] = [:]

    /// Lazily loads `L10n/<code>.json` ({zh key: translation}) for one language and caches it.
    static func table(for lang: AppLanguage) -> [String: String] {
        let code = lang.localeIdentifier
        lock.lock()
        defer { lock.unlock() }
        if let cached = tables[code] { return cached }
        var loaded: [String: String] = [:]
        if let url = Bundle.module.url(forResource: code, withExtension: "json", subdirectory: "L10n")
            ?? Bundle.module.url(forResource: code, withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let dict = try? JSONDecoder().decode([String: String].self, from: data) {
            loaded = dict
        }
        tables[code] = loaded
        return loaded
    }

    public static func translate(
        _ zh: String,
        en: String,
        fr: String? = nil,
        es: String? = nil,
        in lang: AppLanguage
    ) -> String {
        let resolved = lang.resolved
        switch resolved {
        case .zh: return zh
        case .en, .system: return en
        default:
            if let hit = table(for: resolved)[zh] { return hit }
            if resolved == .fr, let fr { return fr }
            if resolved == .es, let es { return es }
            return en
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

// MARK: - Model descriptions (separate copy list)

extension L10n {
    private static let modelLock = NSLock()
    nonisolated(unsafe) private static var modelTables: [String: [String: String]] = [:]

    /// `L10n/models/<code>.json` ({copy key: text}). Kept apart from UI strings so adding a new model
    /// only means adding keys to `Scripts/l10n/models_catalog.json`.
    static func modelTable(for lang: AppLanguage) -> [String: String] {
        let code = lang.localeIdentifier
        modelLock.lock()
        defer { modelLock.unlock() }
        if let cached = modelTables[code] { return cached }
        var loaded: [String: String] = [:]
        if let url = Bundle.module.url(forResource: code, withExtension: "json", subdirectory: "L10n/models"),
           let data = try? Data(contentsOf: url),
           let dict = try? JSONDecoder().decode([String: String].self, from: data) {
            loaded = dict
        }
        modelTables[code] = loaded
        return loaded
    }
}

/// Localized description of an ASR / translation / LLM model, looked up by a stable key.
public func modelText(_ key: String, zh: String, en: String, in lang: AppLanguage = L10n.current) -> String {
    switch lang.resolved {
    case .zh: return zh
    case .en, .system: return en
    case let other: return L10n.modelTable(for: other)[key] ?? en
    }
}

/// License / legal copy: shown in Chinese or English only, never machine-translated.
public func trLegal(_ zh: String, en: String, in lang: AppLanguage = L10n.current) -> String {
    switch lang.resolved {
    case .zh: return zh
    case .zhHant: return zh.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? zh
    default: return en
    }
}
