import Combine
import Network
import SwiftUI
import TranslateCore

// MARK: - Language lists (loaded once from Apple's frameworks)

/// Speech languages for every transcription picker: "auto" (Nemotron / "Other") first, then all
/// locales Apple's on-device recognizer supports. Falls back to the built-in short list until loaded.
@MainActor
final class SpeechLanguageList: ObservableObject {
    static let shared = SpeechLanguageList()
    @Published private(set) var codes: [String] = LanguageCatalog.speechLocales.map(\.code)
    private var loaded = false

    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        Task {
            let apple = await AppleSpeechASR.supportedLocaleIdentifiers()
            guard !apple.isEmpty else { return }
            let ui = L10n.current
            var seen = Set<String>()
            let sorted = apple
                .filter { seen.insert($0).inserted }
                .sorted {
                    LanguageCatalog.speechTitle($0, in: ui)
                        .localizedCaseInsensitiveCompare(LanguageCatalog.speechTitle($1, in: ui)) == .orderedAscending
                }
            codes = ["auto"] + sorted
        }
    }

    struct Item: Hashable { let code: String }
    /// Picker rows (same shape as the old `LanguageCatalog.speechLocales`, keyed by `code`).
    var items: [Item] { codes.map(Item.init) }

    /// Codes for a picker, guaranteeing the current selection is present.
    func pickerCodes(including current: String) -> [String] {
        codes.contains(current) ? codes : [current] + codes
    }
}

/// Apple Translation's languages collapsed to one entry per language (no country variants),
/// keeping Simplified / Traditional Chinese apart.
@MainActor
final class TranslationLanguageList: ObservableObject {
    static let shared = TranslationLanguageList()
    @Published private(set) var codes: [String] = LanguageCatalog.targetLanguages.map(\.code)
    private var loaded = false

    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        Task {
            let apple = await AppleTranslationEngine.allSupportedLanguageCodes()
            guard !apple.isEmpty else { return }
            var seen = Set<String>()
            var result = [String]()
            for raw in apple {
                let code = Self.languageOnlyCode(raw)
                if seen.insert(code).inserted { result.append(code) }
            }
            let ui = L10n.current
            codes = result.sorted {
                LanguageCatalog.targetTitle($0, in: ui)
                    .localizedCaseInsensitiveCompare(LanguageCatalog.targetTitle($1, in: ui)) == .orderedAscending
            }
        }
    }

    /// "en-GB" → "en", "pt-BR" → "pt", "zh-TW"/"zh-Hant" → "zh-Hant", "zh"/"zh-CN" → "zh-Hans".
    nonisolated static func languageOnlyCode(_ raw: String) -> String {
        let language = Locale.Language(identifier: raw)
        let base = language.languageCode?.identifier ?? raw
        if base == "zh" {
            let script = language.script?.identifier
            let region = language.region?.identifier
            let traditional = script == "Hant" || ["TW", "HK", "MO"].contains(region ?? "")
            return traditional ? "zh-Hant" : "zh-Hans"
        }
        return base
    }

    /// The phone's own language as a target code (e.g. "zh-Hans", "ja", "fr").
    nonisolated static var systemLanguageCode: String {
        languageOnlyCode(Locale.preferredLanguages.first ?? "en")
    }
}

// MARK: - Cellular-aware download gate

/// Every model download goes through here: on cellular data the user is asked first, since the
/// models are hundreds of MB to ~2 GB.
@MainActor
final class DownloadGate: ObservableObject {
    static let shared = DownloadGate()

    struct Pending: Identifiable {
        let id = UUID()
        let sizeLabel: String
        let action: () -> Void
        let onDecline: (() -> Void)?
    }

    @Published var pending: Pending?

    /// A model whose recommended memory (ModelSpecs `minMemoryGB`) is above this device's.
    struct LowMemory: Identifiable {
        let id = UUID()
        let name: String
        let minGB: Int
        let proceed: () -> Void
    }
    @Published var lowMemory: LowMemory?
    @Published private(set) var isCellular = false
    private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let cellular = path.status == .satisfied
                && path.usesInterfaceType(.cellular)
                && !path.usesInterfaceType(.wifi)
                && !path.usesInterfaceType(.wiredEthernet)
            Task { @MainActor in self?.isCellular = cellular }
        }
        monitor.start(queue: DispatchQueue(label: "glose.network.monitor"))
    }

    /// Every model download: warns first when the device has less memory than the model's spec recommends
    /// (`minMemoryGB`), then the cellular-data check.
    func confirm(spec: ModelSpec, onDecline: (() -> Void)? = nil, _ action: @escaping () -> Void) {
        let proceed = { self.confirm(sizeLabel: spec.download?.sizeLabel ?? "", onDecline: onDecline, action) }
        if let minGB = spec.minMemoryGB, MemoryGuard.isBelow(gigabytes: minGB) {
            lowMemory = LowMemory(name: spec.title.localized(), minGB: minGB, proceed: proceed)
        } else {
            proceed()
        }
    }

    /// Runs `action` right away on Wi-Fi; on cellular asks for confirmation first.
    /// `onDecline` runs if the user chooses to wait for Wi-Fi.
    func confirm(sizeLabel: String, onDecline: (() -> Void)? = nil, _ action: @escaping () -> Void) {
        guard isCellular else {
            action()
            return
        }
        // Let any alert that triggered this (e.g. the low-RAM warning) dismiss first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            self.pending = Pending(sizeLabel: sizeLabel, action: action, onDecline: onDecline)
        }
    }
}

extension View {
    /// Attach once near the root: shows the cellular-data confirmation for model downloads.
    func downloadGateAlert(lang: AppLanguage) -> some View {
        modifier(DownloadGateAlertModifier(lang: lang))
    }
}

private struct DownloadGateAlertModifier: ViewModifier {
    @ObservedObject private var gate = DownloadGate.shared
    let lang: AppLanguage

    func body(content: Content) -> some View {
        content
            .background(EmptyView().alert(
                tr("设备内存低于建议配置", en: "Below Recommended Memory", in: lang),
                isPresented: Binding(get: { gate.lowMemory != nil }, set: { if !$0 { gate.lowMemory = nil } }),
                presenting: gate.lowMemory
            ) { low in
                Button(tr("仍要下载", en: "Download Anyway", in: lang), role: .destructive) {
                    gate.lowMemory = nil
                    low.proceed()
                }
                Button(tr("取消", en: "Cancel", in: lang), role: .cancel) { gate.lowMemory = nil }
            } message: { low in
                Text(trf("{0} 建议设备内存至少 {1} GB，这台设备约 {2} GB。这种配置未经测试，运行时可能卡顿、闪退或无法加载。建议使用 Apple 语音 / Apple 翻译或在线 AI。",
                         en: "{0} recommends at least {1} GB of memory; this device has about {2} GB. This hasn't been tested and may stutter, crash or fail to load. Apple Speech / Apple Translate or online AI is recommended.",
                         low.name, "\(low.minGB)", "\(MemoryGuard.physicalMemoryGB)", in: lang))
            })
            .alert(
            tr("正在使用蜂窝数据", en: "You're on Cellular Data", in: lang),
            isPresented: Binding(get: { gate.pending != nil }, set: { if !$0 { gate.pending = nil } }),
            presenting: gate.pending
        ) { pending in
            Button(tr("仍要下载", en: "Download Anyway", in: lang)) {
                pending.action()
                gate.pending = nil
            }
            Button(tr("稍后用 Wi-Fi 下载", en: "Wait for Wi-Fi", in: lang), role: .cancel) {
                pending.onDecline?()
                gate.pending = nil
            }
        } message: { pending in
            Text(trf("这个模型约 {0}，会占用较多流量和存储空间。确定现在下载吗？",
                     en: "This model is about {0} and uses a lot of data and storage. Download now?",
                     pending.sizeLabel, in: lang))
        }
    }
}
