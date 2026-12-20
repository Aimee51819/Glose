import SwiftUI
import TranslateCore
import UIKit

extension Color {
    /// Solid accent of the active theme (historically "jade"; follows Settings → Theme).
    static var jade: Color { ThemeStore.palette.tint }
    static var jadeBright: Color { ThemeStore.palette.tintBright }

    static let appBackground = Color(uiColor: .systemGroupedBackground)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
    static let elevatedSurface = Color(uiColor: .tertiarySystemGroupedBackground)
}

enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case live
    case assistant
    case history
    case settings

    var id: String { rawValue }

    func title(in lang: AppLanguage) -> String {
        switch self {
        case .live: return tr("实时", en: "Live", fr: "Direct", es: "En vivo", in: lang)
        case .assistant: return tr("AI 助手", en: "AI", fr: "IA", es: "IA", in: lang)
        case .history: return tr("档案", en: "Library", fr: "Archives", es: "Archivo", in: lang)
        case .settings: return tr("设置", en: "Settings", fr: "Réglages", es: "Ajustes", in: lang)
        }
    }

    var icon: String {
        switch self {
        case .live: return "waveform"
        case .assistant: return "sparkles"
        case .history: return "tray.full"
        case .settings: return "slider.horizontal.3"
        }
    }
}

/// Organic 5-bar real-time audio level waveform pulse.
struct LiveWaveformBars: View {
    let level: Double
    let isActive: Bool
    var tint: Color = .white

    private let weights: [Double] = [0.45, 0.85, 1.0, 0.78, 0.5]

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<weights.count, id: \.self) { i in
                let h = isActive ? max(4, min(20, 4 + level * 18 * weights[i])) : 4
                Capsule()
                    .fill(tint)
                    .frame(width: 2.8, height: h)
                    .animation(.easeOut(duration: 0.09), value: level)
            }
        }
        .frame(height: 20)
    }
}

/// Ultra-lightweight inline memory tag (never placed inside NavigationBar so it never clips into a circle).
struct CompactMemoryTag: View {
    let snapshot: MemorySnapshot
    let hyMTLoaded: Bool

    private var dotColor: Color {
        switch snapshot.pressure {
        case .normal: return .jadeBright
        case .elevated: return .orange
        case .critical: return .red
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(dotColor)
                .frame(width: 5.5, height: 5.5)
            Text("\(snapshot.footprintMB)M")
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
            if hyMTLoaded {
                Text("AI")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.jade)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(Color.elevatedSurface.opacity(0.85), in: Capsule())
    }
}

/// Actionable inline card rendered directly inside the translation box when Apple offline language pack is missing.
struct AppleMissingPackInlineCard: View {
    let pack: AppleTranslationMissingPack
    let isDownloading: Bool
    let lang: AppLanguage
    let onDownload: () -> Void
    let onSwitchAI: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("缺少 Apple 离线翻译语言包", en: "Apple Offline Pack Missing", in: lang))
                        .font(.subheadline.weight(.semibold))
                    Text(pack.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 8) {
                Button {
                    onDownload()
                } label: {
                    HStack(spacing: 5) {
                        if isDownloading {
                            ProgressView().tint(.white).controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.down.to.line")
                                .font(.caption.weight(.bold))
                        }
                        Text(isDownloading
                             ? tr("正在请求下载…", en: "Downloading...", in: lang)
                             : tr("立即下载语言包", en: "Download Pack", in: lang))
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.jade, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isDownloading)

                Button {
                    onSwitchAI()
                } label: {
                    Text(tr("切换 AI 翻译", en: "Use AI", in: lang))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.jade)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .chipSurface(active: true)
                }
                .buttonStyle(.plain)
            }

            if isDownloading {
                Text(tr(
                    "由于苹果官方服务器限制，下载可能需要 1–2 分钟。",
                    en: "Due to Apple server limits, download may take 1–2 minutes.",
                    in: lang
                ))
                .font(.caption2)
                .foregroundStyle(.secondary)
            } else {
                Text(tr(
                    "也可手动前往：系统设置 → App → 翻译 → 已下载的语言",
                    en: "Or install manually in iOS Settings → Apps → Translate → Downloaded Languages",
                    in: lang
                ))
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.orange.opacity(0.28), lineWidth: 1)
        )
    }
}

typealias NemotronLoadingCard = ModelLoadingCard

/// Reusable speech-model loading card (Nemotron, Cohere, …): remembered duration estimate, overtime alert,
/// first-compile wording, and a 1-tap switch to Apple Speech.
struct ModelLoadingCard: View {
    let state: NemotronLoadState
    let lang: AppLanguage
    let onSwitchAppleSpeech: () -> Void

    var body: some View {
        let elapsedStr = String(format: "%.1f", state.elapsedSeconds)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .tint(state.isOvertime ? .orange : .jade)

                VStack(alignment: .leading, spacing: 2) {
                    if let est = state.estimatedSeconds {
                        let estInt = max(1, Int(est.rounded()))
                        if state.isOvertime {
                            Text(trf(
                                "{0} 加载已超出上次预估（约 {1} 秒）",
                                en: "{0} load exceeded last estimate (~{1}s)",
                                state.modelName, "\(estInt)",
                                in: lang
                            ))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                            Text(trf(
                                "已耗时 {0} 秒，正在继续准备 Core ML 引擎…",
                                en: "Elapsed {0}s — still preparing Core ML engine...",
                                elapsedStr,
                                in: lang
                            ))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        } else {
                            Text(state.isFirstCompile
                                 ? trf("首次为本设备编译 {0} · 预计约 {1} 秒", en: "Compiling {0} for this device · Est. ~{1}s",
                                       state.modelName, "\(estInt)", in: lang)
                                 : trf("正在加载 {0} · 预计约 {1} 秒", en: "Loading {0} · Est. ~{1}s",
                                       state.modelName, "\(estInt)", in: lang))
                            .font(.caption.weight(.semibold))
                            Text(trf(
                                "已用 {0} 秒",
                                en: "Elapsed {0}s",
                                elapsedStr,
                                in: lang
                            ))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    } else {
                        Text(state.isFirstCompile
                             ? trf("首次为本设备编译 {0}…", en: "Compiling {0} for this device...", state.modelName, in: lang)
                             : trf("正在加载 {0}…", en: "Loading {0}...", state.modelName, in: lang))
                            .font(.caption.weight(.semibold))
                        Text(trf(
                            "首次启动需要一点时间（已用 {0} 秒）",
                            en: "First launch takes a moment ({0}s)",
                            elapsedStr,
                            in: lang
                        ))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            if state.estimatedSeconds != nil {
                ProgressView(value: state.isOvertime ? 1.0 : state.progressFraction)
                    .tint(state.isOvertime ? .orange : .jade)
            }

            Button {
                onSwitchAppleSpeech()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.fill")
                        .font(.caption2)
                    Text(tr("着急不想等？一键切到 Apple 语音", en: "In a hurry? Switch to Apple Speech", in: lang))
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.jade, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(
            (state.isOvertime ? Color.orange.opacity(0.11) : Color.jade.opacity(0.10)),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke((state.isOvertime ? Color.orange : Color.jade).opacity(0.25), lineWidth: 1)
        )
    }
}

struct NoticeBannerView: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
                .lineLimit(4)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }
}

extension View {
    /// Confirmation before transcription / voice input starts with a GPU (high-performance) speech model.
    func gpuStartConfirmationAlert(session: TranslateSession, isActiveHost: Bool) -> some View {
        alert(
            trf("使用 {0}？", en: "Use {0}?", session.settings.asrEngine.title(in: session.lang), in: session.lang),
            isPresented: Binding(
                get: { isActiveHost && session.gpuStartConfirmation != nil },
                set: { if !$0 { session.cancelGPUStart() } }
            )
        ) {
            Button(tr("取消", en: "Cancel", in: session.lang), role: .cancel) { session.cancelGPUStart() }
            Button(tr("开始", en: "Start", in: session.lang)) { session.confirmGPUStart() }
        } message: {
            Text(session.gpuStartConfirmationMessage)
        }
    }

    func aiLagCheckAlert(session: TranslateSession, isActiveHost: Bool) -> some View {
        alert(
            tr("AI 翻译是否流畅？", en: "Is AI Translation Running Smoothly?", in: session.lang),
            isPresented: Binding(
                get: { isActiveHost && session.showAILagCheckPrompt },
                set: { if !$0 && session.showAILagCheckPrompt { session.dismissAILagCheckPrompt(enableCommittedOnly: false) } }
            )
        ) {
            Button(tr("有些卡顿，开启断句后翻译", en: "Lagging — Wait for Sentence Break", in: session.lang)) {
                session.dismissAILagCheckPrompt(enableCommittedOnly: true)
            }
            Button(tr("很流畅，保持实时翻译", en: "Smooth — Keep Real-Time", in: session.lang), role: .cancel) {
                session.dismissAILagCheckPrompt(enableCommittedOnly: false)
            }
        } message: {
            Text(tr(
                "如感到画面卡顿或发烫，可开启「断句后再翻译」降低负载；之后也可随时在转译设置中调整。",
                en: "If you notice lag or device warmth, switch to translating after sentence breaks to reduce load. You can change this anytime in Live Settings.",
                in: session.lang
            ))
        }
    }
}

/// Non-blocking reminder banner when Nemotron produces no transcript within 10s for a fixed speech language.
struct NemotronLanguageCheckBanner: View {
    let expectedLanguage: String
    let lang: AppLanguage
    let onSwitchAuto: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "waveform.badge.exclamationmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 6) {
                Text(trf(
                    "目前转录未识别到「{0}」，请确认正确选择了转录语言或设为自动。",
                    en: "No {0} speech detected yet. Check your speech language or switch to Auto.",
                    expectedLanguage,
                    in: lang
                ))
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

                Button {
                    onSwitchAuto()
                } label: {
                    Text(tr("设为自动", en: "Switch to Auto", in: lang))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.jade, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 4)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(4)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.orange.opacity(0.28), lineWidth: 1)
        )
    }
}

/// A Menu whose content is rebuilt only when `key` changes. Views watching the session re-render
/// often (live captions, memory readings); rebuilding an open Menu's content scrolls it back to the
/// top. Put everything the content depends on into `key`, and apply `.equatable()`.
struct StableMenu<Content: View, MenuLabel: View>: View, Equatable {
    let key: [String]
    @ViewBuilder let content: () -> Content
    @ViewBuilder let label: () -> MenuLabel

    static func == (a: Self, b: Self) -> Bool { a.key == b.key }

    var body: some View {
        Menu(content: content, label: label)
    }
}

/// Reusable Form row for Target Language with quick menu + "More Languages..." expanding
/// ALL Apple-supported translation languages and custom free-text language entry for AI translation!
struct TargetLanguageFormRow: View {
    @Binding var selection: String
    let allowCustom: Bool
    let lang: AppLanguage
    @State private var showMoreSheet = false

    @ObservedObject private var favorites = FavoriteLanguages.shared

    private var isCustomOrExtended: Bool {
        !favorites.target.contains(selection)
    }

    var body: some View {
        HStack {
            Text(tr("目标语言", en: "Target Language", in: lang))
                .foregroundStyle(.primary)
            Spacer()
            StableMenu(key: [selection, lang.rawValue] + favorites.target) {
                if isCustomOrExtended {
                    Button {
                        // already selected
                    } label: {
                        HStack {
                            Text(LanguageCatalog.targetTitle(selection, in: lang))
                            Image(systemName: "checkmark")
                        }
                    }
                    Divider()
                }
                ForEach(favorites.target, id: \.self) { code in
                    Button {
                        selection = code
                    } label: {
                        HStack {
                            Text(LanguageCatalog.targetTitle(code, in: lang))
                            if selection == code {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                Divider()
                Button {
                    showMoreSheet = true
                } label: {
                    Label(tr("更多语言…", en: "More Languages...", in: lang), systemImage: "globe")
                }
            } label: {
                HStack(spacing: 4) {
                    Text(LanguageCatalog.targetTitle(selection, in: lang))
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .equatable()
        }
        .sheet(isPresented: $showMoreSheet) {
            TargetLanguageMoreSheet(selection: $selection, allowCustom: allowCustom, lang: lang)
        }
    }
}

/// Searchable sheet showing ALL Apple Translation supported languages + optional Custom Language input for AI engines.
struct TargetLanguageMoreSheet: View {
    @Binding var selection: String
    let allowCustom: Bool
    let lang: AppLanguage
    @Environment(\.dismiss) private var dismiss

    @State private var appleCodes: [String] = []
    @State private var loading = true
    @State private var searchText = ""
    @State private var customInput = ""

    /// The user's common languages (Settings → Common Languages) — always listed first.
    private var pinnedCodes: [String] { FavoriteLanguages.shared.target }

    /// Everything else: Apple Translation's languages, plus (for AI translation, which handles any
    /// language) every language Glose's UI supports. Sorted by localized name, pinned ones removed.
    private var otherCodes: [String] {
        var codes = appleCodes
        if allowCustom {
            codes += AppLanguage.allCases.filter { $0 != .system }.map(\.localeIdentifier)
            // Every language the system can name (AI translation handles any language).
            let english = Locale(identifier: "en")
            codes += Locale.LanguageCode.isoLanguageCodes
                .map(\.identifier)
                .filter { $0.count == 2 && english.localizedString(forLanguageCode: $0) != nil }
        }
        let pinnedTitles = Set(pinnedCodes.map { LanguageCatalog.targetTitle($0, in: lang) })
        var seenTitles = Set<String>()
        return codes
            .filter { !pinnedCodes.contains($0) }
            .filter { code in
                let title = LanguageCatalog.targetTitle(code, in: lang)
                return !pinnedTitles.contains(title) && seenTitles.insert(title).inserted
            }
            .sorted {
                LanguageCatalog.targetTitle($0, in: lang)
                    .localizedCaseInsensitiveCompare(LanguageCatalog.targetTitle($1, in: lang)) == .orderedAscending
            }
    }

    private func matches(_ code: String) -> Bool {
        let q = searchText.clean.lowercased()
        guard !q.isEmpty else { return true }
        let title = LanguageCatalog.targetTitle(code, in: lang).lowercased()
        let enTitle = LanguageCatalog.targetTitle(code, in: .en).lowercased()
        return title.contains(q) || enTitle.contains(q) || code.lowercased().contains(q)
    }

    var body: some View {
        NavigationStack {
            List {
                if allowCustom {
                    Section(tr("自定义目标语言", en: "Custom Target Language", in: lang)) {
                        HStack(spacing: 8) {
                            TextField(
                                tr("输入任意语言（如：粤语、泰语、文言文…）", en: "Any language (e.g. Cantonese, Thai, Latin...)", in: lang),
                                text: $customInput
                            )
                            .submitLabel(.done)
                            .onSubmit { applyCustom() }

                            // Borderless so the tap reaches the button, not the row's text field.
                            Button {
                                applyCustom()
                            } label: {
                                Text(tr("应用", en: "Apply", in: lang))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .background(Color.jade.opacity(customInput.clean.isEmpty ? 0.35 : 1), in: Capsule())
                            }
                            .buttonStyle(.borderless)
                            .disabled(customInput.clean.isEmpty)
                        }
                    }
                }

                let pinned = pinnedCodes.filter(matches)
                if !pinned.isEmpty {
                    Section(tr("常用语言", en: "Common Languages", in: lang)) {
                        ForEach(pinned, id: \.self) { code in languageRow(code) }
                    }
                }

                Section(tr("所有支持语言", en: "All Supported Languages", in: lang)) {
                    if loading && appleCodes.isEmpty && !allowCustom {
                        HStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text(tr("正在加载语言列表…", en: "Loading languages...", in: lang))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    ForEach(otherCodes.filter(matches), id: \.self) { code in languageRow(code) }
                }
            }
            .searchable(text: $searchText, prompt: tr("搜索语言", en: "Search language", in: lang))
            .navigationTitle(tr("选择目标语言", en: "Target Language", in: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("关闭", en: "Close", in: lang)) { dismiss() }
                }
            }
            .task {
                let loaded = await AppleTranslationEngine.allSupportedLanguageCodes()
                appleCodes = loaded.sorted {
                    LanguageCatalog.targetTitle($0, in: lang)
                        .localizedCaseInsensitiveCompare(LanguageCatalog.targetTitle($1, in: lang)) == .orderedAscending
                }
                loading = false
            }
        }
    }

    private func languageRow(_ code: String) -> some View {
        Button {
            selection = code
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LanguageCatalog.targetTitle(code, in: lang))
                        .foregroundStyle(.primary)
                    Text(code)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                if selection == code {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.jade)
                }
            }
        }
    }

    private func applyCustom() {
        let trimmed = customInput.clean
        guard !trimmed.isEmpty else { return }
        // Keep custom languages as menu options (Settings → Common Languages) so they aren't lost.
        if !FavoriteLanguages.shared.target.contains(trimmed) {
            FavoriteLanguages.shared.target.append(trimmed)
        }
        selection = trimmed
        dismiss()
    }
}

/// Compact icon-only toggle pill for quickly turning Live Translation ON/OFF without verbose labels.
struct QuickTranslateIconToggle: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Image(systemName: "translate")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isOn ? Color.jade : Color.secondary.opacity(0.65))
                if !isOn {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.75))
                        .frame(width: 17, height: 1.5)
                        .rotationEffect(.degrees(-42))
                }
            }
            .frame(width: 30, height: 26)
            .chipSurface(active: isOn)
            .overlay(
                Capsule().stroke(isOn ? Color.jade.opacity(0.32) : Color.primary.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

/// Fixed top-left oval status pill for the active ASR model (Live & AI Assistant):
/// - Apple Speech is always green.
/// - Nemotron is red while not yet loaded / preloading in background, and turns green once loaded.
/// - Tapping opens a focused ASR-only settings sheet.
struct ASRModelStatusPill: View {
    @ObservedObject var session: TranslateSession
    @State private var showASRSheet = false
    @State private var pulse = false

    private var isReady: Bool {
        session.isASRReadyForInstantStart
    }

    /// Ready = the active theme color (green / blue / gold); not loaded yet = always red.
    private var statusColor: Color {
        isReady ? .jade : .red
    }

    private var modelLabel: String {
        switch session.settings.asrEngine {
        case .apple: return "Apple"
        case .nemotron: return "Nemotron"
        default:
            let name = session.settings.asrEngine.nonStreamingModel?.info.displayName ?? ""
            return session.settings.hybridEnabled ? "Hyper " + name : name
        }
    }

    var body: some View {
        Button {
            showASRSheet = true
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                    .opacity((!isReady && session.isNemotronPreloading && pulse) ? 0.35 : 1.0)
                Text(modelLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .fixedSize(horizontal: true, vertical: true)
            .background(statusColor.opacity(0.13), in: Capsule())
            .overlay(
                Capsule().stroke(statusColor.opacity(0.34), lineWidth: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: true)
        .onAppear {
            updatePulseAnimation()
        }
        .onChange(of: session.isNemotronPreloading) { _, _ in
            updatePulseAnimation()
        }
        .onChange(of: isReady) { _, _ in
            updatePulseAnimation()
        }
        .sheet(isPresented: $showASRSheet) {
            ASRSettingsSheet(session: session)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    private func updatePulseAnimation() {
        if !isReady && session.isNemotronPreloading {
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {
                pulse = true
            }
        } else {
            withAnimation(.default) {
                pulse = false
            }
        }
    }
}

/// Dedicated Speech Recognition-only settings sheet opened from the top-left ASR status pill.
struct ASRSettingsSheet: View {
    @ObservedObject var session: TranslateSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let l = session.lang
        NavigationStack {
            Form {
                Section(tr("语音识别引擎", en: "Speech Recognition Engine", in: l)) {
                    Picker(tr("识别模型", en: "ASR Model", in: l), selection: $session.settings.asrEngine) {
                        ForEach(ASREngine.selectableCases) { engine in
                            Text(engine.title(in: l)).tag(engine)
                        }
                    }
                    .disabled(session.isRecording)
                    HybridModeToggle(session: session, lang: l)
                    .task { await session.refreshHybridAvailability() }
                    if session.settings.liveNonStreamingEngine?.supportsCleanTranscript == true {
                        CleanTranscriptToggle(isOn: $session.settings.cleanTranscript, lang: l)
                    }

                    // Live readiness status
                    if session.settings.asrEngine.isNonStreaming {
                        NonStreamingReadinessRow(session: session, engine: session.settings.asrEngine, lang: l)
                    } else if session.settings.asrEngine == .nemotron && session.nemotronInstalled && !session.nemotronLoaded {
                        ModelLoadStatusRow(
                            state: session.nemotronLoadState ?? session.backgroundNemotronLoadState
                                ?? ModelLoadState(modelName: "Nemotron 3.5", estimatedSeconds: session.nemotronEstimatedLoadSeconds),
                            lang: l)
                    } else {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(session.isASRReadyForInstantStart ? Color.jade : Color.red)
                                .frame(width: 8, height: 8)

                            if session.settings.asrEngine == .apple {
                                Text(tr("已就绪", en: "Ready", in: l))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            } else if !session.nemotronInstalled && session.nemotronDownloading {
                                DownloadProgressView(fraction: session.nemotronProgress, status: session.nemotronStage)
                            } else if !session.nemotronInstalled {
                                Text(tr("未下载", en: "Not Downloaded", in: l))
                                    .font(.subheadline)
                                    .foregroundStyle(.red)
                                Spacer()
                                if session.nemotronDownloading {
                                    EmptyView()
                                } else {
                                    Button(session.nemotronIncompleteBytes > 0
                                           ? tr("继续下载", en: "Resume", in: l)
                                           : tr("下载", en: "Download", in: l)) {
                                        DownloadGate.shared.confirm(spec: ASREngine.nemotron.spec) { session.downloadNemotron() }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.jade)
                                    .controlSize(.small)
                                }
                            } else {
                                Text(tr("已加载就绪", en: "Loaded & Ready", in: l))
                                    .font(.subheadline)
                                    .foregroundStyle(Color.jade)
                            }
                        }
                    }
                }

                Section(tr("语音语言", en: "Speech Language", in: l)) {
                    SpeechLanguageFormRow(title: tr("识别语言", en: "Language", in: l), selection: $session.settings.speechLocale, engine: session.settings.asrEngine, lang: l)
                    .disabled(session.isRecording)

                    if session.settings.asrEngine == .apple {
                        ApplePackStatusRow(kind: .speech(session.settings.speechLocale), session: session, lang: l)
                    }
                    if let model = session.settings.asrEngine.nonStreamingModel, !model.supports(languageCode: session.settings.speechLocale) {
                        Label(trf("{0} 不支持这种语言，请换一种语言或使用 Nemotron。", en: "{0} doesn't support this language. Pick another language or use Nemotron.", model.info.displayName, in: l),
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }

                if session.settings.asrEngine.isNonStreaming {
                    NonStreamingASRSection(session: session, lang: l)
                }
            }
            .navigationTitle(tr("语音识别设置", en: "Speech Settings", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("完成", en: "Done", in: l)) { dismiss() }
                }
            }
            .onAppear {
                if session.settings.asrEngine == .nemotron && session.nemotronInstalled && !session.nemotronLoaded {
                    session.startNemotronBackgroundPreloadIfNeeded()
                }
                session.startNonStreamingPreloadIfNeeded()
            }
        }
    }
}


/// Reusable load progress row (any model): first-compile vs normal load, estimate, elapsed time, overtime.
struct ModelLoadStatusRow: View {
    let state: ModelLoadState
    let lang: AppLanguage

    var body: some View {
        let l = lang
        let estInt = state.estimatedSeconds.map { max(1, Int($0.rounded())) }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(state.isOvertime ? Color.orange : Color.red)
                    .frame(width: 8, height: 8)
                Group {
                    if state.isOvertime, let estInt {
                        Text(trf("{0} 加载已超出上次预估（约 {1} 秒）", en: "{0} load exceeded last estimate (~{1}s)",
                                 state.modelName, "\(estInt)", in: l))
                            .foregroundStyle(.orange)
                    } else if state.isFirstCompile {
                        Text(estInt.map { trf("首次为本设备编译 {0} · 预计约 {1} 秒", en: "Compiling {0} for this device · Est. ~{1}s", state.modelName, "\($0)", in: l) }
                             ?? trf("首次为本设备编译 {0}…", en: "Compiling {0} for this device...", state.modelName, in: l))
                    } else {
                        Text(estInt.map { trf("正在加载 {0} · 预计约 {1} 秒", en: "Loading {0} · Est. ~{1}s", state.modelName, "\($0)", in: l) }
                             ?? trf("正在加载 {0}…", en: "Loading {0}...", state.modelName, in: l))
                    }
                }
                .font(.subheadline.weight(.medium))
                Spacer()
                Text(trf("已用 {0} 秒", en: "Elapsed {0}s", String(format: "%.1f", state.elapsedSeconds), in: l))
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(state.isOvertime ? .orange : .secondary)
            }
            if state.estimatedSeconds != nil {
                ProgressView(value: state.isOvertime ? 1.0 : state.progressFraction)
                    .tint(state.isOvertime ? .orange : .jade)
            } else {
                ProgressView().progressViewStyle(.linear).tint(.jade)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Status of a non-streaming model in the speech sheet: download, load (shared timer row), ready.
struct NonStreamingReadinessRow: View {
    @ObservedObject var session: TranslateSession
    let engine: ASREngine
    let lang: AppLanguage

    var body: some View {
        let l = lang
        let status = session.status(of: engine)
        let model = engine.nonStreamingModel
        if status.installed && !status.loaded, let state = session.nonStreamingLoadState {
            ModelLoadStatusRow(state: state, lang: l)
        } else if !status.installed && status.downloading {
            DownloadProgressView(fraction: status.progress, status: status.stage)
        } else {
            HStack(spacing: 8) {
                Circle()
                    .fill(status.loaded ? Color.jade : Color.red)
                    .frame(width: 8, height: 8)
                if !status.installed {
                    Text(tr("未下载", en: "Not Downloaded", in: l))
                        .font(.subheadline)
                        .foregroundStyle(.red)
                    Spacer()
                    if status.downloading {
                        ProgressView(value: status.progress)
                            .frame(width: 72)
                            .tint(.jade)
                    } else {
                        Button(status.incompleteBytes > 0
                               ? tr("继续下载", en: "Resume", in: l)
                               : tr("下载", en: "Download", in: l)) {
                            DownloadGate.shared.confirm(spec: engine.spec) {
                                session.downloadNonStreamingModel(engine)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.jade)
                        .controlSize(.small)
                    }
                } else if status.loaded {
                    Text(tr("已加载就绪", en: "Loaded & Ready", in: l))
                        .font(.subheadline)
                        .foregroundStyle(Color.jade)
                } else {
                    Text(trf("正在加载 {0}…", en: "Loading {0}...", model?.info.displayName ?? "", in: l))
                        .font(.subheadline)
                    Spacer()
                    ProgressView().controlSize(.small)
                }
            }
        }
    }
}

/// Meeting Me 3.0 settings for whole-utterance ASR: Silero voice activity detection and the segment cap.
struct NonStreamingASRSection: View {
    @ObservedObject var session: TranslateSession
    let lang: AppLanguage

    var body: some View {
        let l = lang
        Section {
            Toggle(tr("人声检测（Silero VAD）", en: "Voice Activity Detection (Silero VAD)", in: l),
                   isOn: $session.settings.nonStreamingVAD)
                .disabled(session.isRecording)
            Stepper(value: $session.settings.nonStreamingSegmentSeconds, in: 5...30, step: 1) {
                HStack {
                    Text(tr("最长分段", en: "Max Segment", in: l))
                    Spacer()
                    Text(trf("{0} 秒", en: "{0} s", "\(session.settings.nonStreamingSegmentSeconds)", in: l))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(session.isRecording)
        } header: {
            Text(tr("准流式识别", en: "Near-Streaming Recognition", in: l))
        } footer: {
            Text(tr("这是整句识别模型：说话时反复重新识别当前句子，停顿后确认并翻译；设备发热时会自动放慢重新识别的频率。开启人声检测可更准确地判断停顿；最长分段决定连续说话多久后强制断句。",
                    en: "A whole-utterance model: while you speak it re-recognizes the current sentence, then confirms and translates it at a pause; it slows down automatically when the device gets hot. Voice activity detection finds pauses more reliably; the segment cap forces a break after continuous speech.",
                    in: l))
        }
    }
}


// MARK: - Temperature status and advanced monitor

/// The device's thermal state and Low Power Mode, updated by the system's notifications.
@MainActor
final class ThermalMonitor: ObservableObject {
    static let shared = ThermalMonitor()
    @Published private(set) var state = ProcessInfo.processInfo.thermalState
    @Published private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private init() {
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in ThermalMonitor.shared.state = ProcessInfo.processInfo.thermalState }
        }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            Task { @MainActor in ThermalMonitor.shared.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        }
    }

    /// Nominal gray, fair orange, serious red, critical deep red.
    static func color(_ state: ProcessInfo.ThermalState) -> Color {
        switch state {
        case .nominal: return .secondary
        case .fair: return .orange
        case .serious: return .red
        case .critical: return Color(red: 0.6, green: 0.0, blue: 0.1)
        @unknown default: return .secondary
        }
    }

    static func symbol(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "thermometer.low"
        case .fair: return "thermometer.medium"
        default: return "thermometer.high"
        }
    }
}

/// Small temperature icon beside the memory tag; tapping opens the system monitor.
struct ThermalStatusIcon: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject private var thermal = ThermalMonitor.shared
    @State private var showMonitor = false

    var body: some View {
        let icon = Image(systemName: ThermalMonitor.symbol(thermal.state))
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(ThermalMonitor.color(thermal.state))
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .background(Color.elevatedSurface.opacity(0.85), in: Capsule())
            .accessibilityLabel(PerfRecord.thermalTitle(thermal.state.rawValue, in: session.lang))
        Button { showMonitor = true } label: { icon }
            .buttonStyle(.plain)
            .sheet(isPresented: $showMonitor) {
            SystemMonitorSheet(session: session)
                .presentationDetents([.medium, .large])
        }
    }
}

/// Advanced monitor: live system status and the running transcription's recognition stats.
struct SystemMonitorSheet: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject private var thermal = ThermalMonitor.shared
    @Environment(\.dismiss) private var dismiss

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value).monospacedDigit().multilineTextAlignment(.trailing)
        }
        .font(.callout)
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        let l = session.lang
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let memory = MemoryGuard.snapshot()
                let live = PerfLog.shared.liveRecord()
                List {
                    Section(tr("系统状态", en: "System", in: l)) {
                        HStack {
                            Text(tr("温度", en: "Thermal state", in: l)).foregroundStyle(.secondary)
                            Spacer()
                            Image(systemName: ThermalMonitor.symbol(thermal.state))
                                .foregroundStyle(ThermalMonitor.color(thermal.state))
                            Text(PerfRecord.thermalTitle(thermal.state.rawValue, in: l))
                        }
                        .font(.callout)
                        row(tr("低电量模式", en: "Low Power Mode", in: l), thermal.lowPower ? tr("开", en: "On", in: l) : tr("关", en: "Off", in: l))
                        row(tr("应用内存", en: "App memory", in: l), "\(memory.footprintMB) MB")
                        row(tr("可用内存", en: "Available memory", in: l), "\(memory.availableMB) MB")
                        row(tr("设备内存", en: "Device memory", in: l), "\(MemoryGuard.physicalMemoryGB) GB")
                        row(tr("识别模型", en: "Speech model", in: l), session.settings.liveEngineTitle(in: l))
                    }
                    if let r = live {
                        Section(tr("当前转录", en: "This transcription", in: l)) {
                            row(tr("时长", en: "Duration", in: l), clock(r.durationSeconds))
                            row(tr("识别次数", en: "Recognition passes", in: l), "\(r.passes)")
                            if let avg = r.passAvgMS {
                                row(tr("单次耗时（平均 / P95 / 最长）", en: "Pass time (avg / p95 / max)", in: l),
                                    String(format: "%.0f / %.0f / %.0f ms", avg, r.passP95MS ?? 0, r.passMaxMS ?? 0))
                            }
                            if let window = r.avgWindowSeconds {
                                row(tr("平均识别窗口", en: "Avg window", in: l), String(format: "%.1f s", window))
                            }
                            if let rtf = r.avgRealTimeFactor {
                                row(tr("实时系数（耗时 / 音频）", en: "Real-time factor", in: l), String(format: "%.2f", rtf))
                            }
                            row(tr("实时计算占用", en: "Compute share", in: l), String(format: "%.0f%%", r.computePerSecond * 100))
                            row(tr("翻译次数", en: "Translations", in: l), "\(r.translationCalls)")
                            if r.translationCalls > 0 {
                                row(tr("平均翻译耗时", en: "Avg translation", in: l),
                                    String(format: "%.0f ms", r.translationSeconds * 1000 / Double(r.translationCalls)))
                            }
                            if let load = r.loadSeconds { row(tr("模型加载", en: "Model load", in: l), String(format: "%.1f s", load)) }
                            if let first = r.firstTextSeconds { row(tr("首次出字", en: "First text", in: l), String(format: "%.1f s", first)) }
                            if let peak = r.peakMemoryMB { row(tr("峰值内存", en: "Peak memory", in: l), "\(peak) MB") }
                            if let secs = r.thermalSeconds {
                                row(tr("各温度时长", en: "Time per thermal state", in: l),
                                    (0..<4).filter { secs[$0] >= 1 }.map { PerfRecord.thermalTitle($0, in: l) + " " + clock(secs[$0]) }.joined(separator: " · "))
                            }
                            NavigationLink(tr("完整记录（含每分钟变化）", en: "Full record (per minute)", in: l)) {
                                PerfRecordDetailView(record: r, lang: l)
                            }
                        }
                        if let events = r.events, !events.isEmpty {
                            Section(tr("事件", en: "Events", in: l)) {
                                ForEach(events.suffix(10), id: \.self) { Text($0).font(.caption) }
                            }
                        }
                    } else {
                        Section {
                            Text(tr("开始转录后，这里显示识别次数、耗时和实时计算占用。", en: "Start a transcription to see recognition passes, timing and compute.", in: l))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(tr("系统监控", en: "System Monitor", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("完成", en: "Done", in: l)) { dismiss() }
                }
            }
        }
    }
}
