import SwiftUI
import TranslateCore

// MARK: - Favorite ("common") languages

/// Which languages appear directly in the speech and translation menus. Everything else lives in
/// the "More Languages…" sheet. Persisted in UserDefaults; defaults to the original quick lists.
@MainActor
final class FavoriteLanguages: ObservableObject {
    static let shared = FavoriteLanguages()

    @Published var speech: [String] { didSet { save("favoriteSpeechLocales", speech) } }
    @Published var target: [String] { didSet { save("favoriteTargetLanguages", target) } }

    private init() {
        let d = UserDefaults.standard
        speech = (d.array(forKey: "favoriteSpeechLocales") as? [String])
            ?? LanguageCatalog.speechLocales.map(\.code).filter { $0 != "auto" }
        target = (d.array(forKey: "favoriteTargetLanguages") as? [String])
            ?? LanguageCatalog.targetLanguages.map(\.code)
    }

    private func save(_ key: String, _ value: [String]) {
        UserDefaults.standard.set(value, forKey: key)
    }

    static func toggle(_ code: String, in list: inout [String]) {
        if let idx = list.firstIndex(of: code) { list.remove(at: idx) } else { list.append(code) }
    }
}

/// Every language the system can name, as speech-hint codes (for Nemotron, which isn't limited to
/// Apple's on-device list).
enum AllLanguages {
    static let codes: [String] = {
        let english = Locale(identifier: "en")
        return Locale.LanguageCode.isoLanguageCodes
            .map(\.identifier)
            .filter { $0.count == 2 && english.localizedString(forLanguageCode: $0) != nil }
    }()

    static func sorted(_ codes: [String], titled title: (String) -> String) -> [String] {
        var seen = Set<String>()
        return codes.filter { seen.insert($0).inserted }
            .sorted { title($0).localizedCaseInsensitiveCompare(title($1)) == .orderedAscending }
    }
}

// MARK: - Speech language row

/// Speech-language menu: favorites, then "More Languages…" (Apple Speech: Apple's on-device list;
/// Nemotron: auto-detect + every language).
struct SpeechLanguageFormRow: View {
    let title: String
    @Binding var selection: String
    /// Only languages this engine transcribes are offered (favorites may hold any language).
    let engine: ASREngine
    let lang: AppLanguage
    @ObservedObject private var favorites = FavoriteLanguages.shared
    @ObservedObject private var appleList = SpeechLanguageList.shared
    @State private var showMore = false

    private var menuCodes: [String] {
        let apple = Set(appleList.codes)
        // Apple Speech: its own on-device locales; local models: the languages they transcribe.
        return favorites.speech.filter { engine == .apple ? apple.contains($0) : engine.supportsSpeechLocale($0) }
    }

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 8)
            StableMenu(key: [selection, engine.rawValue, lang.rawValue] + menuCodes) {
                if engine.offersAutoLanguage {
                    menuButton("auto")
                    Divider()
                }
                if selection != "auto", !menuCodes.contains(selection) {
                    menuButton(selection)
                    Divider()
                }
                ForEach(menuCodes, id: \.self) { code in menuButton(code) }
                Divider()
                Button {
                    showMore = true
                } label: {
                    Label(tr("更多语言…", en: "More Languages...", in: lang), systemImage: "globe")
                }
            } label: {
                HStack(spacing: 4) {
                    Text(LanguageCatalog.speechTitle(selection, in: lang))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .foregroundStyle(Color.jade)
            }
            .equatable()
        }
        .sheet(isPresented: $showMore) {
            SpeechLanguageMoreSheet(selection: $selection, engine: engine, lang: lang)
        }
    }

    private func menuButton(_ code: String) -> some View {
        Button {
            selection = code
        } label: {
            if code == selection {
                Label(LanguageCatalog.speechTitle(code, in: lang), systemImage: "checkmark")
            } else {
                Text(LanguageCatalog.speechTitle(code, in: lang))
            }
        }
    }
}

/// Searchable list of every usable speech language: favorites first, then all others.
struct SpeechLanguageMoreSheet: View {
    @Binding var selection: String
    let engine: ASREngine
    let lang: AppLanguage
    @ObservedObject private var favorites = FavoriteLanguages.shared
    @ObservedObject private var appleList = SpeechLanguageList.shared
    @State private var query = ""

    private func offered(_ code: String) -> Bool {
        engine == .apple ? appleList.codes.contains(code) : engine.supportsSpeechLocale(code)
    }
    @Environment(\.dismiss) private var dismiss

    private func title(_ code: String) -> String { LanguageCatalog.speechTitle(code, in: lang) }

    private var allCodes: [String] {
        let apple = appleList.codes.filter { $0 != "auto" }
        let base = engine == .apple ? apple : Array(Set(apple + AllLanguages.codes)).filter { $0 != "auto" && offered($0) }
        return AllLanguages.sorted(base, titled: title)
    }

    private func matches(_ code: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        let english = LanguageCatalog.speechTitle(code, in: .en)
        return title(code).localizedCaseInsensitiveContains(q) || english.localizedCaseInsensitiveContains(q)
            || code.localizedCaseInsensitiveContains(q)
    }

    var body: some View {
        NavigationStack {
            List {
                if engine.offersAutoLanguage, matches("auto") {
                    Section { row("auto") }
                }
                let favs = favorites.speech.filter { offered($0) && matches($0) }
                if !favs.isEmpty {
                    Section(tr("常用语言", en: "Common Languages", in: lang)) {
                        ForEach(favs, id: \.self) { row($0) }
                    }
                }
                Section {
                    ForEach(allCodes.filter { !favorites.speech.contains($0) && matches($0) }, id: \.self) { row($0) }
                } header: {
                    Text(tr("所有语言", en: "All Languages", in: lang))
                } footer: {
                    Text(engine == .apple
                         ? tr("这里是 Apple 设备端语音识别支持的语言。其他语言请改用 Nemotron。", en: "These are the languages Apple's on-device recognition supports. For others, use Nemotron.", in: lang)
                         : trf("这里只列出 {0} 支持的语言；指定语言可以提高识别准确度。", en: "Only the languages {0} supports; choosing one improves accuracy.", engine.title(in: lang), in: lang))
                }
            }
            .searchable(text: $query, prompt: tr("搜索语言", en: "Search language", in: lang))
            .navigationTitle(tr("转录语言", en: "Speech Language", in: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("关闭", en: "Close", in: lang)) { dismiss() }
                }
            }
        }
        .tint(Color.jade)
    }

    private func row(_ code: String) -> some View {
        Button {
            selection = code
            dismiss()
        } label: {
            HStack {
                Text(title(code)).foregroundStyle(.primary)
                Spacer()
                if code == selection {
                    Image(systemName: "checkmark").foregroundStyle(Color.jade)
                }
            }
        }
    }
}

// MARK: - Settings → Common Languages

struct FavoriteLanguagesSettingsView: View {
    let lang: AppLanguage
    @ObservedObject private var favorites = FavoriteLanguages.shared

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    FavoriteLanguagePicker(kind: .speech, lang: lang)
                } label: {
                    HStack {
                        Label(tr("转录菜单中的语言", en: "Speech Language Menu", in: lang), systemImage: "waveform")
                        Spacer()
                        Text("\(favorites.speech.count)").foregroundStyle(.secondary)
                    }
                }
                NavigationLink {
                    FavoriteLanguagePicker(kind: .target, lang: lang)
                } label: {
                    HStack {
                        Label(tr("翻译菜单中的语言", en: "Translation Language Menu", in: lang), systemImage: "translate")
                        Spacer()
                        Text("\(favorites.target.count)").foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text(tr("选中的语言会直接显示在转录和翻译的语言菜单里，方便日常切换；其余语言放在菜单底部的「更多语言…」中。",
                        en: "Chosen languages appear directly in the speech and translation menus for quick switching; the rest are under “More Languages…”.",
                        in: lang))
            }
        }
        .tint(Color.jade)
        .auroraBackground(intensity: 0.5)
        .navigationTitle(tr("常用语言", en: "Common Languages", in: lang))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Searchable checklist; chosen languages listed first.
struct FavoriteLanguagePicker: View {
    enum Kind { case speech, target }
    let kind: Kind
    let lang: AppLanguage
    @ObservedObject private var favorites = FavoriteLanguages.shared
    @ObservedObject private var appleSpeech = SpeechLanguageList.shared
    @ObservedObject private var appleTarget = TranslationLanguageList.shared
    @State private var query = ""

    private func title(_ code: String) -> String {
        kind == .speech ? LanguageCatalog.speechTitle(code, in: lang) : LanguageCatalog.targetTitle(code, in: lang)
    }

    private var selected: [String] { kind == .speech ? favorites.speech : favorites.target }

    private var all: [String] {
        switch kind {
        case .speech: return AllLanguages.sorted(appleSpeech.codes.filter { $0 != "auto" } + AllLanguages.codes, titled: title)
        case .target: return AllLanguages.sorted(appleTarget.codes + AllLanguages.codes, titled: title)
        }
    }

    private func matches(_ code: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || title(code).localizedCaseInsensitiveContains(q) || code.localizedCaseInsensitiveContains(q)
    }

    var body: some View {
        List {
            Section(tr("已选", en: "Selected", in: lang)) {
                ForEach(selected.filter(matches), id: \.self) { row($0, on: true) }
                    .onMove(perform: query.isEmpty ? move : nil)
            }
            Section(tr("其他语言", en: "Other Languages", in: lang)) {
                ForEach(all.filter { !selected.contains($0) && matches($0) }, id: \.self) { row($0, on: false) }
            }
        }
        .searchable(text: $query, prompt: tr("搜索语言", en: "Search language", in: lang))
        .toolbar { EditButton() }
        .tint(Color.jade)
        .navigationTitle(kind == .speech
                         ? tr("转录菜单中的语言", en: "Speech Language Menu", in: lang)
                         : tr("翻译菜单中的语言", en: "Translation Language Menu", in: lang))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ code: String, on: Bool) -> some View {
        Button {
            if kind == .speech { FavoriteLanguages.toggle(code, in: &favorites.speech) }
            else { FavoriteLanguages.toggle(code, in: &favorites.target) }
        } label: {
            HStack {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? Color.jade : Color.secondary.opacity(0.5))
                Text(title(code)).foregroundStyle(.primary)
            }
        }
    }

    private func move(_ from: IndexSet, _ to: Int) {
        if kind == .speech { favorites.speech.move(fromOffsets: from, toOffset: to) }
        else { favorites.target.move(fromOffsets: from, toOffset: to) }
    }
}
