import SwiftUI
import TranslateCore
import UIKit

/// First-launch flow.
/// 1. Required basic setup (can go back between its two steps):
///    · Step 1 — speech language (all Apple Speech locales, plus "Other" = Nemotron) and target
///      language (defaults to the phone's language; Apple Translation languages, no country variants).
///    · Step 2 — Apple on-device support for those choices decides which models are required
///      vs optional; downloads run in the background (cellular-checked).
/// 2. Intro pages you can swipe between or tap to advance (welcome with fireworks · Cinema ·
///    Meeting AI) — never swiping back into setup.
/// 3. Theme color picker with live preview and the matching icon.
struct OnboardingView: View {
    enum Step: Int, CaseIterable {
        case languages, models, welcome, cinema, meeting, theme
        var isSetup: Bool { self == .languages || self == .models }
        var introIndex: Int? { isSetup ? nil : rawValue - Step.welcome.rawValue }
    }

    @ObservedObject var session: TranslateSession
    @ObservedObject private var speechList = SpeechLanguageList.shared
    @ObservedObject private var targetList = TranslationLanguageList.shared
    /// Called when the flow ends (basic setup is always completed by then).
    let onFinish: () -> Void
    var initialStep: Step = .languages

    @State private var step: Step = .languages
    @State private var goingBack = false
    @State private var support: LanguageSupport?
    /// Use Apple Intelligence (built in, no download) for AI Q&A — and translation when it supports the language.
    @State private var useAppleAI = true
    @State private var didApplyDefaults = false
    @State private var showFireworks = false
    /// Speech picker selection: an Apple locale code, "other", or "system:<code>" (the phone's own
    /// language when Apple can't transcribe it — handled like "Other" by Nemotron).
    @State private var speechChoice = ""
    @State private var showMoreTargets = false
    /// The user chose "Wait for Wi-Fi" for a model download.
    @State private var deferredToWiFi = false

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private static let introSteps: [Step] = [.welcome, .cinema, .meeting, .theme]

    var body: some View {
        let l = session.lang
        ZStack {
            AuroraBackdrop(intensity: 1.2)

            VStack(spacing: 0) {
                topBar(lang: l)

                Group {
                    if step.isSetup {
                        Group {
                            if step == .languages { languagesPage(lang: l) } else { modelsPage(lang: l) }
                        }
                        .frame(maxWidth: isPad ? 620 : .infinity, maxHeight: .infinity)
                        .transition(.asymmetric(
                            insertion: .move(edge: goingBack ? .leading : .trailing).combined(with: .opacity),
                            removal: .move(edge: goingBack ? .trailing : .leading).combined(with: .opacity)))
                        .id(step)
                    } else {
                        introPager(lang: l)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                bottomBar(lang: l)
                    .frame(maxWidth: isPad ? 520 : .infinity)
            }
            .frame(maxWidth: .infinity)
            // Fresh render for each previewed theme (page/step state lives on this view, so it's kept).
            .id(session.settings.appTheme)

            if showFireworks {
                FireworksView()
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
            }
        }
        .onAppear {
            step = initialStep
            applyDefaultsIfNeeded()
        }
        .task { await applySpeechDefaultIfNeeded() }
        .sheet(isPresented: $showMoreTargets) {
            TargetLanguageMoreSheet(selection: $session.settings.targetLanguage, allowCustom: true, lang: l)
        }
        .task(id: supportKey) {
            guard step == .models else { return }
            support = nil
            support = await LanguageSupport.evaluate(
                speech: session.settings.speechLocale,
                target: session.settings.targetLanguage,
                translationOn: session.settings.translatorCategory != .off
            )
        }
    }

    /// Re-evaluates Apple support whenever the step or the chosen languages change.
    private var supportKey: String {
        "\(step.rawValue)|\(session.settings.speechLocale)|\(session.settings.targetLanguage)|\(session.settings.translatorCategory.rawValue)"
    }

    private static var systemLanguageIdentifier: String { Locale.preferredLanguages.first ?? "en" }

    /// Speech language defaults to the phone's language: the best-matching Apple locale, or — if
    /// Apple can't transcribe it — the phone's language as an "Other" entry.
    private func applySpeechDefaultIfNeeded() async {
        guard speechChoice.isEmpty else { return }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--onboarding-unsupported-system-language") {
            speechChoice = "system:th"
            session.settings.speechLocale = "auto"
            session.settings.targetLanguage = "th"
            return
        }
        #endif
        let apple = await AppleSpeechASR.supportedLocaleIdentifiers()
        // Same language in another region still counts: e.g. Simplified Chinese (Canada) uses zh-CN,
        // English (India) on a list without it uses en-US — the language's most common region.
        let systemTag = Self.systemLanguageIdentifier.contains("-") || Locale.current.region == nil
            ? Self.systemLanguageIdentifier
            : Self.systemLanguageIdentifier + "-" + (Locale.current.region?.identifier ?? "")
        let best = AppleSpeechASR.bestMatch(for: systemTag, in: apple.map { Locale(identifier: $0) })?
            .identifier(.bcp47)
        if let best {
            speechChoice = best
            session.settings.speechLocale = best
        } else {
            speechChoice = "system:" + Self.systemLanguageIdentifier
            session.settings.speechLocale = "auto"
        }
    }

    private func applyDefaultsIfNeeded() {
        guard !didApplyDefaults else { return }
        didApplyDefaults = true
        // Target language defaults to the phone's own language.
        session.settings.targetLanguage = TranslationLanguageList.systemLanguageCode
    }

    // MARK: - Chrome

    private func topBar(lang l: AppLanguage) -> some View {
        HStack {
            if step == .models {
                Button {
                    goingBack = true
                    withAnimation(.snappy(duration: 0.35)) { step = .languages }
                } label: {
                    Label(tr("上一步", en: "Back", in: l), systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Color.jade)
            }
            if step.isSetup {
                Text(step == .languages
                     ? tr("第 1 步，共 2 步", en: "Step 1 of 2", in: l)
                     : tr("第 2 步，共 2 步", en: "Step 2 of 2", in: l))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, step == .models ? 8 : 0)
                Spacer()
            } else {
                Spacer()
                if step != .theme {
                    Button(tr("跳过", en: "Skip", in: l)) {
                        withAnimation(.snappy) { step = .theme }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 22)
    }

    private func bottomBar(lang l: AppLanguage) -> some View {
        VStack(spacing: 14) {
            if let idx = step.introIndex {
                HStack(spacing: 7) {
                    ForEach(0..<Self.introSteps.count, id: \.self) { i in
                        Capsule()
                            .fill(i == idx ? AnyShapeStyle(Aurora.linear) : AnyShapeStyle(Color.primary.opacity(0.15)))
                            .frame(width: i == idx ? 22 : 7, height: 7)
                    }
                }
                .animation(.snappy, value: step)
            }

            if step == .models, showBackgroundHint {
                BackgroundDownloadHint(lang: l, waitingForWiFi: deferredToWiFi && !(session.nemotronDownloading || session.downloadingLocalModel != nil))
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            switch step {
            case .languages, .models:
                primaryButton(tr("下一步", en: "Next", in: l)) { advance() }
            case .welcome, .cinema, .meeting:
                primaryButton(tr("继续", en: "Continue", in: l)) { advance() }
            case .theme:
                primaryButton(tr("开始使用", en: "Get Started", in: l)) { onFinish() }
            }
        }
        .animation(.snappy, value: showBackgroundHint)
        .padding(.horizontal, 24)
        .padding(.bottom, 18)
        .padding(.top, 8)
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(AuroraPrimaryButtonStyle())
    }

    /// Points the engines at what this setup concluded: a language Apple can't transcribe uses Nemotron,
    /// a pair Apple can't translate (or auto-detected speech) uses the local AI translator. Without this,
    /// Apple Speech could be started with the "auto" language and fail with an unsupported configuration.
    private func applyEngineChoices() {
        let speech = session.settings.speechLocale
        let needsSpeechModel = support?.needsSpeechModel ?? (speech == "auto")
        session.settings.asrEngine = needsSpeechModel ? .nemotron : .apple
        session.settings.useAppleIntelligenceForQA = appleAIOn
        guard session.settings.translatorCategory != .off else { return }
        let needsTranslationModel = support?.needsTranslationModel ?? (speech == "auto")
        if needsTranslationModel {
            session.settings.translatorCategory = .ai
            let apple = support.map(appleAICoversTranslation) ?? false
            session.settings.effectiveAIBackend = apple ? .appleIntelligence : .localHyMT
        } else {
            session.settings.translatorCategory = .apple
        }
    }

    private func advance() {
        guard let next = Step(rawValue: step.rawValue + 1) else { return }
        goingBack = false
        if step == .models {
            applyEngineChoices()
            // Setup finished: celebrate on the first welcome page.
            showFireworks = !UIAccessibility.isReduceMotionEnabled
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { showFireworks = false }
        }
        withAnimation(.snappy(duration: 0.35)) { step = next }
    }

    // MARK: - Intro pager (swipe between intro pages only; tap anywhere to continue)

    private func introPager(lang l: AppLanguage) -> some View {
        TabView(selection: Binding(get: { step }, set: { step = $0 })) {
            introPage { welcomePage(lang: l) }.tag(Step.welcome)
            introPage {
                featurePage(
                    eyebrow: tr("电影字幕模式", en: "Cinema Subtitles", in: l),
                    title: tr("把屏幕变成双语字幕板", en: "Turn Any Screen Into a Subtitle Board", in: l),
                    body: tr("横放 iPhone 或把 iPad 立在电视前，实时显示大字号双语字幕，看视频、听讲座都不错过。",
                             en: "Stand your iPhone sideways or put your iPad in front of the TV for large, live bilingual subtitles.",
                             in: l),
                    image: "OnboardCinema",
                    landscape: true)
            }
            .tag(Step.cinema)
            introPage {
                featurePage(
                    eyebrow: tr("会议 AI 问答", en: "Meeting AI Q&A", in: l),
                    title: tr("边听边问，本地 AI 即时回答", en: "Ask While You Listen", in: l),
                    body: tr("基于实时转录一键总结要点、提取待办、建议回复，全部在设备上完成，无需联网。",
                             en: "Summarize, extract action items and draft replies from the live transcript — fully on-device, no internet needed.",
                             in: l),
                    image: "OnboardMeeting",
                    landscape: isPad)
            }
            .tag(Step.meeting)
            themePage(lang: l)
                .frame(maxWidth: isPad ? 620 : .infinity)
                .tag(Step.theme)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    /// Intro page wrapper: full-area tap target that advances to the next page.
    private func introPage<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: isPad ? 820 : .infinity, maxHeight: .infinity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { advance() }
    }

    private func welcomePage(lang l: AppLanguage) -> some View {
        VStack(spacing: 28) {
            Spacer()
            AuroraOrb(symbol: "waveform", size: isPad ? 190 : 160)
            Text(tr("欢迎使用 Glose", en: "Welcome to Glose", in: l))
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Spacer()
            Spacer()
        }
    }

    private func featurePage(eyebrow: String, title: String, body: String, image: String, landscape: Bool) -> some View {
        VStack(spacing: 22) {
            Spacer(minLength: 8)
            ScreenshotCard(imageName: image, landscape: landscape, isPad: isPad)
                .padding(.horizontal, landscape ? 18 : 56)
            VStack(spacing: 10) {
                EyebrowLabel(text: eyebrow, tint: .jade)
                Text(title)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                Text(body)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            Spacer(minLength: 8)
        }
    }

    private func themePage(lang l: AppLanguage) -> some View {
        let current = session.settings.appTheme
        return VStack(spacing: 26) {
            Spacer(minLength: 8)
            Image(themeIconName(current))
                .resizable()
                .scaledToFit()
                .frame(width: isPad ? 150 : 128, height: isPad ? 150 : 128)
                .clipShape(RoundedRectangle(cornerRadius: (isPad ? 150 : 128) * 0.225, style: .continuous))
                .shadow(color: Color.auroraDeep.opacity(0.35), radius: 22, y: 10)
                .id(current)
                .transition(.scale(scale: 0.85).combined(with: .opacity))
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text(tr("选择主题色调", en: "Pick Your Theme Color", in: l))
                    .font(.title.weight(.bold))
                    .multilineTextAlignment(.center)
                Text(tr("点一下即可预览，界面和 App 图标都会换成对应颜色。之后可以在设置中随时更改。",
                        en: "Tap to preview — the app and its icon switch to that color. You can change it anytime in Settings.",
                        in: l))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            .padding(.horizontal, 28)

            HStack(spacing: 18) {
                ForEach(AppTheme.allCases) { theme in
                    let p = ThemePalette.of(theme)
                    let selected = theme == current
                    Button {
                        // Apply the palette first, then rebuild the whole screen in one pass so
                        // every element (incl. the bottom button and page dots) switches together.
                        ThemeStore.current = theme
                        var noAnimation = Transaction()
                        noAnimation.disablesAnimations = true
                        withTransaction(noAnimation) { session.settings.appTheme = theme }
                    } label: {
                        VStack(spacing: 8) {
                            Image(themeIconName(theme))
                                .resizable()
                                .scaledToFit()
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                .padding(4)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                                        .strokeBorder(selected ? p.tint : Color.clear, lineWidth: 2.5)
                                )
                            Text(theme.title(in: l))
                                .font(.subheadline.weight(selected ? .bold : .regular))
                                .foregroundStyle(selected ? p.tint : Color.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Spacer(minLength: 8)
        }
    }

    private func themeIconName(_ theme: AppTheme) -> String {
        switch theme {
        case .green: return "ThemeIconGreen"
        case .blue: return "ThemeIconBlue"
        case .gold: return "ThemeIconGold"
        }
    }

    // MARK: - Step 1: languages

    private func speechTitle(_ code: String, lang l: AppLanguage) -> String {
        if code == "auto" {
            if speechChoice.hasPrefix("system:") { return choiceTitle(speechChoice, lang: l) }
            return tr("其他", en: "Other", in: l)
        }
        return LanguageCatalog.speechTitle(code, in: l)
    }

    private func choiceTitle(_ choice: String, lang l: AppLanguage) -> String {
        if choice == "other" { return tr("其他", en: "Other", in: l) }
        if choice.hasPrefix("system:") {
            let code = String(choice.dropFirst("system:".count))
            return Locale(identifier: l.localeIdentifier).localizedString(forIdentifier: code)
                ?? Locale(identifier: l.localeIdentifier).localizedString(forLanguageCode: code)
                ?? code
        }
        return LanguageCatalog.speechTitle(choice, in: l)
    }

    /// "Other" first, then the phone's language if Apple can't transcribe it, then Apple's locales.
    private var speechOptions: [String] {
        var options = ["other"]
        if speechChoice.hasPrefix("system:") { options.append(speechChoice) }
        options += speechList.codes.filter { $0 != "auto" }
        return options
    }

    private func selectSpeech(_ choice: String) {
        speechChoice = choice
        session.settings.speechLocale = (choice == "other" || choice.hasPrefix("system:")) ? "auto" : choice
    }

    private func languagesPage(lang l: AppLanguage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("选择语言", en: "Choose Languages", in: l))
                        .font(.largeTitle.weight(.bold))
                    Text(tr("先完成基础设置：告诉 Glose 你要听的是什么语言，以及要翻译成什么语言。之后随时可以在转译设置中更改。",
                            en: "First, the basics: which language you'll be listening to, and what to translate it into. You can change this anytime.",
                            in: l))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 0) {
                    settingRow(icon: "waveform", title: tr("转录语言", en: "Speech Language", in: l)) {
                        StableChoiceMenu(
                            items: speechOptions.map { .init(id: $0, title: choiceTitle($0, lang: l)) },
                            selected: speechChoice,
                            label: speechChoice.isEmpty ? speechTitle(session.settings.speechLocale, lang: l) : choiceTitle(speechChoice, lang: l),
                            moreTitle: nil,
                            onSelect: { selectSpeech($0) },
                            onMore: {}
                        )
                        .equatable()
                    }
                    Divider().padding(.leading, 52)
                    settingRow(icon: "translate", title: tr("实时翻译", en: "Live Translation", in: l)) {
                        Toggle("", isOn: Binding(
                            get: { session.settings.translatorCategory != .off },
                            set: { on in
                                session.settings.translatorCategory = on ? (session.hyMTInstalled ? .ai : .apple) : .off
                            }
                        ))
                        .labelsHidden()
                    }
                    if session.settings.translatorCategory != .off {
                        Divider().padding(.leading, 52)
                        settingRow(icon: "character.bubble", title: tr("目标语言", en: "Target Language", in: l)) {
                            StableChoiceMenu(
                                items: targetPickerCodes.map { .init(id: $0, title: LanguageCatalog.targetTitle($0, in: l)) },
                                selected: session.settings.targetLanguage,
                                label: LanguageCatalog.targetTitle(session.settings.targetLanguage, in: l),
                                moreTitle: tr("更多语言…", en: "More Languages...", in: l),
                                onSelect: { session.settings.targetLanguage = $0 },
                                onMore: { showMoreTargets = true }
                            )
                            .equatable()
                        }
                    }
                }
                .glassCard(cornerRadius: 22)
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
        }
        .scrollIndicators(.hidden)
    }

    private var targetPickerCodes: [String] {
        let current = session.settings.targetLanguage
        return targetList.codes.contains(current) ? targetList.codes : [current] + targetList.codes
    }

    // MARK: - Step 2: models

    /// When to show the "you can continue, it keeps downloading" arrow:
    /// - nothing required: whenever the user started any download;
    /// - something required: once every required model is downloading (or installed), or the
    ///   user chose "Wait for Wi-Fi" on cellular.
    private var showBackgroundHint: Bool {
        guard let support else { return false }
        let anyDownloading = session.nemotronDownloading || session.downloadingLocalModel != nil
        let required = requiredModels(support)
        if required.isEmpty { return anyDownloading }
        if deferredToWiFi { return true }
        let allHandled = required.allSatisfy { model in
            switch model {
            case .nemotron:
                return session.nemotronInstalled || session.nemotronDownloading
            case .hyMT3:
                return session.installedLocalModels.contains(.hyMT3) || session.downloadingLocalModel == .hyMT3
            }
        }
        return allHandled && anyDownloading
    }

    private func modelsPage(lang l: AppLanguage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("本地模型", en: "Local Models", in: l))
                        .font(.largeTitle.weight(.bold))
                    Text(tr("根据上一步的选择，检查 Apple 原生的设备端识别与翻译是否支持；不支持的部分需要下载本地 AI 模型。",
                            en: "Based on your choices, we check whether Apple's on-device speech and translation support them. Anything unsupported needs a local AI model.",
                            in: l))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if let support {
                    supportSummary(support, lang: l)

                    let required = requiredModels(support)
                    // Speech recognition models
                    Text(tr("语音识别模型", en: "Speech Recognition Models", in: l))
                        .font(.headline)
                        .padding(.top, 4)
                    VStack(spacing: 0) {
                        nemotronRow(lang: l, required: required.contains(.nemotron))
                        Divider().padding(.leading, 16)
                        nonStreamingRow(.cohereNano, lang: l)
                        Divider().padding(.leading, 16)
                        nonStreamingRow(.cohere2BGGUF, lang: l)
                    }
                    .glassCard(cornerRadius: 22, highlighted: required.contains(.nemotron))

                    // Translation & AI (LLM) models
                    Text(tr("翻译与 AI 大模型", en: "Translation & AI Models", in: l))
                        .font(.headline)
                        .padding(.top, 4)
                    appleIntelligenceCard(lang: l)
                    VStack(spacing: 0) {
                        hyMTRow(lang: l, required: required.contains(.hyMT3))
                    }
                    .glassCard(cornerRadius: 22, highlighted: required.contains(.hyMT3))

                    Label(tr("下载会在后台进行。之后也可以在「设置 → 本地模型」中下载或删除。",
                             en: "Downloads continue in the background. You can manage models anytime in Settings → Local Models.",
                             in: l),
                          systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(tr("正在检查 Apple 对你的语言的支持…", en: "Checking Apple support for your languages...", in: l))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(cornerRadius: 18)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
        }
        .scrollIndicators(.hidden)
    }

    private enum ModelChoice: CaseIterable { case nemotron, hyMT3 }

    private func requiredModels(_ s: LanguageSupport) -> [ModelChoice] {
        var list = [ModelChoice]()
        if s.needsSpeechModel { list.append(.nemotron) }
        if s.needsTranslationModel && !appleAICoversTranslation(s) { list.append(.hyMT3) }
        return list
    }

    private var appleAIOn: Bool { useAppleAI && AppleIntelligenceEngine.isAvailable }

    /// Apple Intelligence can do the AI translation this setup needs (target language supported).
    private func appleAICoversTranslation(_ s: LanguageSupport) -> Bool {
        appleAIOn && s.translationOn && AppleIntelligenceEngine.supports(languageCode: s.targetCode)
    }

    /// Apple Intelligence: on → offered as translation and local AI; otherwise says it's unsupported or off.
    private func appleIntelligenceCard(lang l: AppLanguage) -> some View {
        let status = AppleIntelligenceEngine.status
        let name = AppleIntelligenceEngine.name(in: l)
        return VStack(alignment: .leading, spacing: 10) {
            if status.isAvailable {
                AppleIntelligenceStatusRow(lang: l)
                Toggle(trf("使用 {0} 翻译和问答", en: "Use {0} for translation and Q&A", name, in: l), isOn: $useAppleAI)
                    .font(.subheadline.weight(.semibold))
                    .tint(Color.jade)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "apple.intelligence")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(trf("{0}不支持或尚未开启", en: "{0} is unsupported or turned off", name, in: l))
                            .font(.subheadline.weight(.semibold))
                        Text(status.message(in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let guide = status.guide(in: l) {
                            Text(guide)
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22, highlighted: status.isAvailable)
    }

    /// Download row for a non-streaming speech model (Transcribe 2.0 / Nano) with its system-pressure level.
    private func nonStreamingRow(_ engine: ASREngine, lang l: AppLanguage) -> some View {
        let status = session.status(of: engine)
        let model = engine.nonStreamingModel
        let isFull = engine.usesGPU
        return modelRow(
            title: engine.title(in: l),
            subtitle: engine.introduction(in: l),
            required: false,
            installed: status.installed,
            downloading: status.downloading,
            progress: status.progress,
            stage: status.stage,
            lang: l,
            pressure: SystemPressure.of(engine),
            note: engine.restrictionNote(in: l),
            onDownload: {
                DownloadGate.shared.confirm(spec: engine.spec, onDecline: { deferredToWiFi = true }) {
                    session.downloadNonStreamingModel(engine)
                }
            },
            onCancel: { session.cancelNonStreamingDownload(engine) }
        )
    }

    private func modelCard(_ models: [ModelChoice], required: Bool, lang l: AppLanguage) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(models.enumerated()), id: \.offset) { idx, model in
                if idx > 0 { Divider().padding(.leading, 16) }
                switch model {
                case .nemotron: nemotronRow(lang: l, required: required)
                case .hyMT3: hyMTRow(lang: l, required: required)
                }
            }
        }
        .glassCard(cornerRadius: 22, highlighted: required)
    }

    private func supportSummary(_ s: LanguageSupport, lang l: AppLanguage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            supportLine(ok: s.speechSupported,
                        title: trf("{0} · 转录", en: "{0} · Transcription", speechTitle(s.speechCode, lang: l), in: l),
                        detail: s.speechSupported
                            ? tr("Apple 原生支持，可以直接使用", en: "Supported by Apple on-device", in: l)
                            : tr("Apple 原生不支持，需要下载 Nemotron", en: "Not supported by Apple — download Nemotron", in: l))
            if s.translationOn && s.needsTranslationModel && appleAICoversTranslation(s) {
                supportLine(ok: true,
                            title: trf("{0} · 翻译", en: "{0} · Translation", LanguageCatalog.targetTitle(s.targetCode, in: l), in: l),
                            detail: trf("将由 {0} 翻译，无需下载", en: "{0} will translate — no download needed", AppleIntelligenceEngine.name(in: l), in: l))
            } else if s.translationOn {
                supportLine(ok: s.translationSupported,
                            title: trf("{0} · 翻译", en: "{0} · Translation", LanguageCatalog.targetTitle(s.targetCode, in: l), in: l),
                            detail: s.speechCode == "auto"
                                ? tr("源语言由 Nemotron 自动识别，需要 Hy-MT3 来翻译", en: "Source language is auto-detected — Hy-MT3 is needed to translate", in: l)
                                : (s.translationSupported
                                   ? tr("Apple 原生支持，可以直接使用", en: "Supported by Apple on-device", in: l)
                                   : tr("Apple 原生不支持，需要下载 Hy-MT3", en: "Not supported by Apple — download Hy-MT3", in: l)))
            }
            if !requiredModels(s).isEmpty {
                Text(tr("不下载对应模型的话，Glose 将无法处理这种语言。", en: "Without these models, Glose can't handle this language.", in: l))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.orange)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22)
    }

    private func supportLine(ok: Bool, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(ok ? Color.jade : Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func nemotronRow(lang l: AppLanguage, required: Bool) -> some View {
        modelRow(
            title: "NVIDIA Nemotron 3.5",
            subtitle: ASREngine.nemotron.introduction(in: l),
            required: required,
            installed: session.nemotronInstalled,
            downloading: session.nemotronDownloading,
            progress: session.nemotronProgress,
            stage: session.nemotronStage,
            lang: l,
            pressure: .medium,
            onDownload: { DownloadGate.shared.confirm(spec: ASREngine.nemotron.spec, onDecline: { deferredToWiFi = true }) { session.downloadNemotron() } },
            onCancel: { session.cancelNemotronDownload() }
        )
    }

    private func hyMTRow(lang l: AppLanguage, required: Bool) -> some View {
        let model = LocalAIModelID.hyMT3
        let installed = session.installedLocalModels.contains(model)
        let downloading = session.downloadingLocalModel == model
        return modelRow(
            title: model.displayName,
            subtitle: model.subtitle(in: l) + "\n" + tr("同时支持 AI 问答与翻译", en: "Also powers AI Q&A", in: l),
            required: required,
            installed: installed,
            downloading: downloading,
            progress: downloading ? session.hyMTProgress : 0,
            stage: downloading ? session.hyMTStage : "",
            lang: l,
            pressure: SystemPressure.of(model),
            onDownload: { DownloadGate.shared.confirm(spec: model.spec, onDecline: { deferredToWiFi = true }) { session.downloadLocalModel(model) } },
            onCancel: { session.cancelLocalModelDownload() }
        )
    }

    private func modelRow(title: String, subtitle: String, required: Bool, installed: Bool, downloading: Bool,
                          progress: Double, stage: String, lang l: AppLanguage,
                          pressure: SystemPressure? = nil, note: String? = nil,
                          onDownload: @escaping () -> Void, onCancel: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(title).font(.subheadline.weight(.semibold))
                        if required && !installed {
                            Text(tr("需要", en: "Required", in: l))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Aurora.linear, in: Capsule())
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let pressure {
                        SystemPressureBadge(level: pressure, lang: l)
                    }
                    if let note {
                        Text(note)
                            .font(.caption2)
                            .foregroundStyle(SystemPressure.veryHigh.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if installed {
                    Label(tr("已安装", en: "Installed", in: l), systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.jade)
                } else if downloading {
                    Button(tr("暂停", en: "Pause", in: l), action: onCancel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else {
                    Button(action: onDownload) {
                        Text(tr("下载", en: "Download", in: l))
                            .font(.caption.weight(.bold))
                    }
                    .buttonStyle(AuroraPrimaryButtonStyle(compact: true))
                }
            }
            if downloading {
                DownloadProgressView(fraction: progress, status: stage)
            }
        }
        .padding(16)
    }

    private func settingRow<Trailing: View>(icon: String, title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            iconTile(icon)
            Text(title)
                .font(.body)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
    }

    /// Compact menu trigger: long language names truncate instead of breaking the row.
    private func menuLabel(_ title: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .lineLimit(1)
                .truncationMode(.tail)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2.weight(.semibold))
        }
        .font(.body)
        .foregroundStyle(Color.jade)
    }

    private func iconTile(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(Aurora.diagonal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// "You can go on — it keeps downloading" hint with a gently bouncing arrow toward the Next button.
private struct BackgroundDownloadHint: View {
    let lang: AppLanguage
    var waitingForWiFi = false
    @State private var bounce = false

    var body: some View {
        HStack(spacing: 8) {
            Text(waitingForWiFi
                 ? tr("可以先进入下一步，连上 Wi-Fi 后再到设置中下载", en: "You can continue now and download later on Wi-Fi in Settings", in: lang)
                 : tr("模型会在后台继续下载，可以进入下一步", en: "It keeps downloading in the background — you can continue", in: lang))
                .multilineTextAlignment(.center)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.jade)
            Image(systemName: "arrow.down")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.jade)
                .offset(y: bounce ? 4 : -2)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { bounce = true }
        }
    }
}

/// Small celebratory fireworks in the theme colors, shown once when setup completes.
private struct FireworksView: View {
    private struct Burst {
        let center: CGPoint      // unit coordinates
        let delay: Double
        let colorIndex: Int
    }

    private let bursts: [Burst] = [
        Burst(center: CGPoint(x: 0.25, y: 0.22), delay: 0.0, colorIndex: 0),
        Burst(center: CGPoint(x: 0.75, y: 0.18), delay: 0.35, colorIndex: 1),
        Burst(center: CGPoint(x: 0.52, y: 0.32), delay: 0.7, colorIndex: 2),
        Burst(center: CGPoint(x: 0.18, y: 0.40), delay: 1.1, colorIndex: 1),
        Burst(center: CGPoint(x: 0.82, y: 0.38), delay: 1.4, colorIndex: 0),
    ]
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSince(start)
                let colors = Aurora.colors + [Color.white]
                for burst in bursts {
                    let local = t - burst.delay
                    guard local > 0, local < 1.6 else { continue }
                    let progress = local / 1.6
                    let origin = CGPoint(x: burst.center.x * size.width, y: burst.center.y * size.height)
                    let radius = min(size.width, size.height) * 0.16 * (1 - pow(1 - progress, 3))
                    let alpha = 1 - progress
                    for i in 0..<18 {
                        let angle = Double(i) / 18 * 2 * .pi
                        let gravity = 40 * progress * progress
                        let p = CGPoint(x: origin.x + cos(angle) * radius,
                                        y: origin.y + sin(angle) * radius + gravity)
                        let dot = CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)
                        let color = colors[(burst.colorIndex + i) % colors.count]
                        ctx.fill(Path(ellipseIn: dot), with: .color(color.opacity(alpha)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Real screenshot inside a device frame drawn to real proportions:
/// iPhone — screen corner radius ≈ 12.8% of the short side, thin black bezel, Dynamic Island;
/// iPad — corner radius ≈ 4.5% of the short side, no island.
private struct ScreenshotCard: View {
    let imageName: String
    let landscape: Bool
    var isPad = false

    private var screenRatio: CGFloat { isPad ? 0.045 : 0.128 }
    private var bezel: CGFloat { isPad ? 9 : 7 }

    var body: some View {
        Image(imageName)
            .resizable()
            .scaledToFit()
            .overlay {
                if !isPad {
                    GeometryReader { g in
                        let short = min(g.size.width, g.size.height)
                        Capsule()
                            .fill(Color.black)
                            .frame(width: short * 0.29, height: short * 0.085)
                            .rotationEffect(.degrees(landscape ? 90 : 0))
                            .position(
                                x: landscape ? short * 0.07 : g.size.width / 2,
                                y: landscape ? g.size.height / 2 : short * 0.07
                            )
                    }
                }
            }
            .clipShape(ProportionalRoundedRect(ratio: screenRatio))
            .padding(bezel)
            .background(
                ProportionalRoundedRect(ratio: screenRatio, extra: bezel)
                    .fill(Color(white: 0.08))
            )
            .overlay(
                ProportionalRoundedRect(ratio: screenRatio, extra: bezel)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: Color.auroraDeep.opacity(0.25), radius: 24, y: 12)
            .frame(maxHeight: isPad ? 520 : (landscape ? 300 : 480))
            .accessibilityHidden(true)
    }
}

/// Rounded rect whose corner radius scales with the short side (plus an optional bezel offset),
/// so screenshots keep the real device's corner shape at any display size.
private struct ProportionalRoundedRect: InsettableShape {
    let ratio: CGFloat
    var extra: CGFloat = 0
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let short = min(r.width, r.height) - extra * 2
        let radius = max(0, short * ratio + extra - inset)
        return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: r)
    }

    func inset(by amount: CGFloat) -> ProportionalRoundedRect {
        var copy = self
        copy.inset += amount
        return copy
    }
}

/// Apple on-device support for the languages chosen in step 1 (country/region ignored).
struct LanguageSupport: Equatable {
    let speechCode: String
    let targetCode: String
    let speechSupported: Bool
    let translationSupported: Bool
    let translationOn: Bool

    /// "Other" speech, or a language Apple can't transcribe.
    var needsSpeechModel: Bool { !speechSupported }
    /// Translation Apple can't do — or "Other" speech, which always needs the AI translator.
    var needsTranslationModel: Bool {
        (translationOn && !translationSupported) || speechCode == "auto"
    }

    static func evaluate(speech: String, target: String, translationOn: Bool) async -> LanguageSupport {
        let base: (String) -> String = { TranslationLanguageList.languageOnlyCode($0) }
        if speech == "auto" {
            return LanguageSupport(speechCode: speech, targetCode: target, speechSupported: false,
                                   translationSupported: false, translationOn: translationOn)
        }
        let speechOK = await AppleSpeechASR.supportsOnDevice(language: speech)
        let appleCodes = Set(await AppleTranslationEngine.allSupportedLanguageCodes().map(base))
        let translationOK = appleCodes.contains(base(target)) && appleCodes.contains(base(speech))
        return LanguageSupport(speechCode: speech, targetCode: target, speechSupported: speechOK,
                               translationSupported: translationOK, translationOn: translationOn)
    }
}


/// System pressure of a speech model while it runs (onboarding): Nemotron orange, Transcribe 2.0 Nano red,
/// Transcribe 2.0 deep red.
enum SystemPressure {
    case light, medium, high, veryHigh

    var color: Color {
        switch self {
        case .light: return .green
        case .medium: return .orange
        case .high: return .red
        case .veryHigh: return Color(red: 0.6, green: 0.0, blue: 0.1)
        }
    }

    var bars: Int {
        switch self {
        case .light: return 1
        case .medium: return 2
        case .high: return 3
        case .veryHigh: return 4
        }
    }

    func title(in lang: AppLanguage) -> String {
        switch self {
        case .light: return tr("系统压力：轻度", en: "System load: light", in: lang)
        case .medium: return tr("系统压力：中等", en: "System load: moderate", in: lang)
        case .high: return tr("系统压力：较大", en: "System load: high", in: lang)
        case .veryHigh: return tr("系统压力：极大", en: "System load: very high", in: lang)
        }
    }
}

extension SystemPressure {
    init(_ level: ModelSpec.Pressure) {
        switch level {
        case .light: self = .light
        case .medium: self = .medium
        case .high: self = .high
        case .veryHigh: self = .veryHigh
        }
    }

    /// From the model's spec sheet (ModelSpecs/<model>.json); nil for Apple Speech.
    static func of(_ engine: ASREngine) -> SystemPressure? { engine.spec.pressure.map(SystemPressure.init) }

    static func of(_ model: LocalAIModelID) -> SystemPressure { SystemPressure(model.spec.pressure ?? .light) }
}

struct SystemPressureBadge: View {
    let level: SystemPressure
    let lang: AppLanguage

    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(i < level.bars ? level.color : Color.secondary.opacity(0.25))
                        .frame(width: 4, height: CGFloat(5 + i * 2))
                }
            }
            .frame(height: 11, alignment: .bottom)
            Text(level.title(in: lang))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(level.color)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(level.color.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// Debug / TestFlight-only tools are compiled into every build and shown only in Xcode debug builds and
/// TestFlight installs (sandbox receipt); App Store users never see them.
enum AppEnvironment {
    static let isTestBuild: Bool = {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }()
}

/// One page for people upgrading from an earlier version (first launch after the update only):
/// Apple Intelligence support and the two Cohere Transcribe 2.0 models. Same look as onboarding.
struct WhatsNewView: View {
    @ObservedObject var session: TranslateSession
    let onFinish: () -> Void
    let onOpenSettings: () -> Void

    /// Bump for the next "what's new" page.
    static let id = "2.1-apple-intelligence-transcribe2"

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        let l = session.lang
        ZStack {
            AuroraBackdrop(intensity: 1.2)
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 22) {
                        AuroraOrb(symbol: "sparkles", size: isPad ? 150 : 120)
                            .padding(.top, 36)
                        VStack(spacing: 8) {
                            EyebrowLabel(text: tr("新功能", en: "What's New", in: l), tint: .jade)
                            Text(tr("Glose 更新了", en: "Glose Has Been Updated", in: l))
                                .font(.largeTitle.weight(.bold))
                                .multilineTextAlignment(.center)
                        }
                        VStack(spacing: 12) {
                            feature(icon: "apple.intelligence",
                                    title: trf("支持 {0}", en: "{0} Support", AppleIntelligenceEngine.name(in: l), in: l),
                                    detail: AppleIntelligenceEngine.status.isAvailable
                                        ? trf("这台设备已开启 {0}，可直接用于 AI 翻译、问答和总结，无需下载模型。", en: "{0} is on for this device: use it for AI translation, Q&A and summaries with no download.", AppleIntelligenceEngine.name(in: l), in: l)
                                        : trf("在支持的设备上开启 {0} 后，可直接用于 AI 翻译、问答和总结，无需下载模型。", en: "On supported devices with {0} turned on, use it for AI translation, Q&A and summaries with no download.", AppleIntelligenceEngine.name(in: l), in: l))
                            transcribeModelsFeature(lang: l)
                            feature(icon: "rectangle.stack.badge.play",
                                    title: tr("新增混合模式（Hyper）", en: "New: Hybrid Mode (Hyper)", in: l),
                                    detail: tr("为了让 Cohere Transcribe 2.0 运行得更加流畅，我们创新性地加入了混合模式：Apple 语音负责实时转录，每句话说完后由 Transcribe 2.0 重新识别并替换。在保持实时转录相对准确的前提下，大幅降低系统压力，最终的转录结果和单独使用相同。选择 Transcribe 2.0 或 Nano 后，可以在转录设置中打开。",
                                               en: "To make Cohere Transcribe 2.0 run more smoothly, we added Hybrid Mode: Apple Speech transcribes live, and each finished sentence is re-recognized by Transcribe 2.0 and replaced. Live text stays fairly accurate while the system load drops sharply, and the final transcript is the same as using the model alone. Turn it on in transcription settings after choosing Transcribe 2.0 or Nano.", in: l))
                        }
                        .frame(maxWidth: isPad ? 620 : .infinity)
                        .padding(.horizontal, 22)
                    }
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)

                VStack(spacing: 12) {
                    Button(action: onFinish) {
                        Text(tr("开始使用", en: "Get Started", in: l))
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AuroraPrimaryButtonStyle())
                    Button(tr("前往设置下载模型", en: "Download Models in Settings", in: l), action: onOpenSettings)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.jade)
                }
                .frame(maxWidth: isPad ? 520 : .infinity)
                .padding(.horizontal, 24)
                .padding(.bottom, 18)
                .padding(.top, 8)
            }
        }
    }

    /// The two Cohere models, each name set in its own type (rounded, bold, accent) with its system load.
    private func transcribeModelsFeature(lang l: AppLanguage) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "waveform.badge.mic")
                .font(.title2)
                .foregroundStyle(Color.jade)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("新增 Cohere Transcribe 2.0 转录模型", en: "New: Cohere Transcribe 2.0 Speech Models", in: l))
                    .font(.headline)
                ForEach([ASREngine.cohereNano, .cohere2BGGUF], id: \.self) { engine in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(engine.title(in: l))
                                .font(.system(.title3, design: .rounded).weight(.heavy))
                                .foregroundStyle(Aurora.linear)
                            if let pressure = SystemPressure.of(engine) {
                                SystemPressureBadge(level: pressure, lang: l)
                            }
                        }
                        Text(engine.introduction(in: l))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let note = engine.restrictionNote(in: l) {
                            Text(note)
                                .font(.caption)
                                .foregroundStyle(SystemPressure.veryHigh.color)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Text(tr("可以在「设置 → 语音识别模型」中下载。", en: "Download them in Settings → Speech Recognition Models.", in: l))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22)
    }

    private func feature(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Color.jade)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22)
    }
}


/// A language menu that only re-renders when its items or selection change. The session republishes
/// every few seconds (memory readings); rebuilding an open Menu's content resets its scroll to the top.
private struct StableChoiceMenu: View, Equatable {
    struct Item: Equatable { let id: String; let title: String }
    let items: [Item]
    let selected: String
    let label: String
    let moreTitle: String?
    let onSelect: (String) -> Void
    let onMore: () -> Void

    static func == (a: Self, b: Self) -> Bool {
        a.items == b.items && a.selected == b.selected && a.label == b.label && a.moreTitle == b.moreTitle
    }

    var body: some View {
        Menu {
            ForEach(items, id: \.id) { item in
                Button { onSelect(item.id) } label: {
                    if item.id == selected { Label(item.title, systemImage: "checkmark") } else { Text(item.title) }
                }
            }
            if let moreTitle {
                Divider()
                Button { onMore() } label: { Label(moreTitle, systemImage: "globe") }
            }
        } label: {
            HStack(spacing: 4) {
                Text(label).lineLimit(1).truncationMode(.tail)
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
            }
            .font(.body)
            .foregroundStyle(Color.jade)
        }
    }
}
