import SwiftUI
import TranslateCore
import UIKit

struct LiveWorkspaceView: View {
    @ObservedObject var session: TranslateSession
    var windowSize: CGSize = CGSize(width: 400, height: 800)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage("hasShownSystemAudioGuide") private var hasShownSystemAudioGuide = false
    @AppStorage("hasShownFirstTranscribeSetup") private var hasShownFirstTranscribeSetup = false
    @State private var showQuickConfig = false
    @State private var showSpeakers = false
    @State private var isOnboardingQuickConfig = false
    @State private var showFirstSystemAudioTip = false
    @AppStorage("hasShownCinemaHint") private var hasShownCinemaHint = false
    @AppStorage("hasAskedTranslationUsage") private var hasAskedTranslationUsage = false
    @State private var showCinemaHint = false
    @State private var showTranslationUsageAsk = false

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var isLandscapeTeleprompter: Bool {
        isPad
            && session.settings.liveViewMode == .captions
            && (verticalSizeClass == .compact || windowSize.height <= 380)
    }

    var body: some View {
        let l = session.lang
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                if session.settings.liveViewMode == .captions {
                    if !isLandscapeTeleprompter {
                        topBar(lang: l)
                    }

                    if let nemoState = session.speechLoadingCardState {
                        NemotronLoadingCard(state: nemoState, lang: l) {
                            session.switchToAppleSpeechImmediately()
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 8)
                    } else if let loadingText = session.loadingStatus {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.jade)
                            Text(loadingText)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .glassCard(cornerRadius: 14, highlighted: true)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 8)
                    } else if session.waitingForBroadcastExtension {
                        HStack(spacing: 10) {
                            ReplayKitBroadcastButton(onWillOpen: {
                                session.systemAudio?.ensureActiveIfCapturing()
                            })
                            .frame(width: 34, height: 34)
                            Button {
                                session.reconnectSystemAudioBroadcast()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tr("等待系统音频接入…", en: "Waiting for system audio broadcast...", in: l))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(tr("点击此处或左侧图标重新唤起系统录屏", en: "Tap here or the left icon to open the broadcast sheet.", in: l))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .glassCard(cornerRadius: 14, highlighted: true)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 6)
                    }

                    if let expectedLang = session.nemotronNoSpeechLanguageWarning {
                        NemotronLanguageCheckBanner(
                            expectedLanguage: expectedLang,
                            lang: l,
                            onSwitchAuto: { session.switchNemotronToAutoLanguage() },
                            onDismiss: { session.nemotronNoSpeechLanguageWarning = nil }
                        )
                        .padding(.horizontal, 14)
                        .padding(.bottom, 6)
                    }

                    CaptionsStageView(session: session, isTeleprompter: isLandscapeTeleprompter, onOpenSettings: {
                        isOnboardingQuickConfig = false
                        showQuickConfig = true
                    })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    TextTranslatorView(session: session, embeddedInLive: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            if session.settings.liveViewMode == .captions {
                LiveControlBar(
                    session: session,
                    compact: isLandscapeTeleprompter,
                    onStartRequested: { startOrPromptSystemAudio() },
                    onOpenSettings: {
                        isOnboardingQuickConfig = false
                        showQuickConfig = true
                    }
                )
                .padding(.horizontal, isLandscapeTeleprompter ? 24 : 16)
                .padding(.bottom, isLandscapeTeleprompter ? 8 : 12)
            }
        }
        .background(AuroraBackdrop())
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(isLandscapeTeleprompter ? .hidden : .visible, for: .navigationBar)
        .toolbar {
            if #available(iOS 26.0, *) {
                ToolbarItem(placement: .topBarLeading) {
                    ASRModelStatusPill(session: session)
                }
                .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    ASRModelStatusPill(session: session)
                }
            }
            ToolbarItem(placement: .principal) {
                HStack(spacing: 3) {
                    ForEach(LiveViewMode.allCases) { mode in
                        let active = session.settings.liveViewMode == mode
                        Button {
                            withAnimation(.snappy(duration: 0.18)) {
                                session.settings.liveViewMode = mode
                            }
                        } label: {
                            Image(systemName: mode.symbolName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(active ? .white : .primary)
                                .frame(width: 44, height: 28)
                                .background {
                                    if active { Capsule().fill(Aurora.linear) }
                                }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(mode.title(in: l))
                    }
                }
                .padding(3)
                .chipSurface()
                .overlay(
                    Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
        }
        .sheet(isPresented: $showQuickConfig, onDismiss: {
            isOnboardingQuickConfig = false
        }) {
            LiveQuickConfigSheet(
                session: session,
                onStartAfterSetup: isOnboardingQuickConfig ? {
                    isOnboardingQuickConfig = false
                    proceedToStartRecording()
                } : nil
            )
            .presentationDetents(isPad ? [.large] : [.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSpeakers) {
            NavigationStack {
                SpeakersView(session: session, speakers: session.speakers)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(tr("完成", en: "Done", in: l)) { showSpeakers = false }
                        }
                    }
            }
        }
        .alert(
            tr("如何使用系统声音转录", en: "How System Audio Capture Works", in: l),
            isPresented: $showFirstSystemAudioTip
        ) {
            Button(tr("开始系统收音", en: "Continue", in: l)) {
                hasShownSystemAudioGuide = true
                Task { await session.startRecording() }
            }
            Button(tr("取消", en: "Cancel", in: l), role: .cancel) {}
        } message: {
            Text(tr(
                "点击继续后将立即弹出系统录屏/共享窗口，选择「Glose Audio」或要共享的屏幕即可实时采集其他 App 的声音；停止转录后系统录屏会自动结束。\n\n由于 iOS 系统限制，无法获取电话、FaceTime 及会议软件的通话音频，开会时请改用麦克风转录。（此提示仅显示一次）",
                en: "The system broadcast / screen-sharing sheet will open immediately. Choose Glose Audio or the screen to capture other apps' audio. Recording stops automatically when you finish.\n\nDue to iOS restrictions, call audio from Phone, FaceTime and meeting apps can't be captured — use the microphone for meetings. (Shown once)",
                in: l
            ))
        }
        .aiLagCheckAlert(session: session, isActiveHost: !session.isCinemaModePresented)
        .overlayPreferenceValue(CinemaChipAnchorKey.self) { anchor in
            GeometryReader { geo in
                if showCinemaHint, let anchor {
                    CinemaHintBubble(chipFrame: geo[anchor], lang: l)
                        .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
                }
            }
            .allowsHitTesting(false)
        }
        .onChange(of: session.isRecording) { wasRecording, isRecording in
            if isRecording && !wasRecording { scheduleCinemaHintIfNeeded() }
            if wasRecording && !isRecording { askTranslationUsageIfNeeded() }
        }
        .alert(
            tr("你经常需要翻译吗？", en: "Do You Often Need Translation?", in: l),
            isPresented: $showTranslationUsageAsk
        ) {
            Button(tr("需要，保留翻译切换", en: "Yes, Keep It", in: l), role: .cancel) {}
            Button(tr("只需转录，隐藏它", en: "Transcribe Only — Hide It", in: l)) {
                session.settings.showHomeTranslationToggle = false
            }
        } message: {
            Text(tr(
                "如果平时只需要转录，可以隐藏首页中间的「开启实时翻译」按钮。转录过程中随时可以打开翻译，也可以在设置中重新显示。",
                en: "If you mostly just transcribe, you can hide the \"Enable Translation\" button on the home screen. You can still turn on translation anytime while transcribing, or show it again in Settings.",
                in: l
            ))
        }
    }

    private func scheduleCinemaHintIfNeeded() {
        guard !hasShownCinemaHint, session.settings.liveViewMode == .captions, !isLandscapeTeleprompter else { return }
        hasShownCinemaHint = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            guard session.isRecording else { return }
            withAnimation(.snappy(duration: 0.3)) { showCinemaHint = true }
            try? await Task.sleep(for: .seconds(6))
            withAnimation(.easeOut(duration: 0.4)) { showCinemaHint = false }
        }
    }

    private func askTranslationUsageIfNeeded() {
        guard !hasAskedTranslationUsage,
              session.settings.translatorEngine == .off,
              session.settings.showHomeTranslationToggle
        else { return }
        hasAskedTranslationUsage = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showTranslationUsageAsk = true }
    }

    private func startOrPromptSystemAudio() {
        if session.isRecording {
            Task { await session.stopRecording() }
            return
        }
        if !hasShownFirstTranscribeSetup {
            hasShownFirstTranscribeSetup = true
            isOnboardingQuickConfig = true
            showQuickConfig = true
            return
        }
        proceedToStartRecording()
    }

    private func proceedToStartRecording() {
        if session.settings.audioSource == .systemAudio && !hasShownSystemAudioGuide {
            showFirstSystemAudioTip = true
        } else {
            Task { await session.startRecording() }
        }
    }

    private func handleTapSystemAudioChip() {
        guard !session.isRecording && !session.isStartingOrStopping else { return }
        session.settings.audioSource = session.settings.audioSource == .microphone ? .systemAudio : .microphone
    }

    private func topBar(lang l: AppLanguage) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    handleTapSystemAudioChip()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: session.settings.audioSource.symbolName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(session.settings.audioSource == .systemAudio ? Color.white : Color.jade)
                        Text(session.settings.audioSource.title(in: l))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(session.settings.audioSource == .systemAudio ? Color.white : Color.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .chipSurface(active: session.settings.audioSource == .systemAudio, prominent: true)
                }
                .buttonStyle(.plain)
                .disabled(session.isRecording || session.isStartingOrStopping)

                Button {
                    isOnboardingQuickConfig = false
                    showQuickConfig = true
                } label: {
                    HStack(spacing: 5) {
                        switch session.settings.translatorEngine {
                        case .off:
                            Text(tr("仅转录", en: "Off", in: l))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        case .apple:
                            HStack(spacing: 3) {
                                Text(isPad ? "Apple" : "A")
                                    .font(.caption.weight(.bold))
                                Image(systemName: "translate")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(Color.jade)
                        case .appleIntelligence:
                            HStack(spacing: 3) {
                                Text("AI")
                                    .font(.caption.weight(.bold))
                                Image(systemName: "apple.intelligence")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(Color.jade)
                        case .hyMT:
                            HStack(spacing: 3) {
                                Text("AI")
                                    .font(.caption.weight(.bold))
                                Image(systemName: "cpu")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(Color.jade)
                        case .openAICompatible:
                            HStack(spacing: 3) {
                                Text("AI")
                                    .font(.caption.weight(.bold))
                                Image(systemName: "globe")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(Color.jade)
                        }

                        if session.settings.translatorEngine != .off {
                            Text("→ \(LanguageCatalog.targetTitle(session.settings.targetLanguage, in: l))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .chipSurface()
                }
                .buttonStyle(.plain)

                if session.isRecording && session.settings.liveViewMode == .captions {
                    Button {
                        AppOrientationController.shared.enterCinemaMode()
                        session.isCinemaModePresented = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "film")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(session.isCinemaModePresented ? Color.white : Color.jade)
                            Text(tr("电影字幕", en: "Cinema", in: l))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(session.isCinemaModePresented ? Color.white : Color.primary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .chipSurface(active: session.isCinemaModePresented, prominent: true)
                    }
                    .buttonStyle(.plain)
                    .anchorPreference(key: CinemaChipAnchorKey.self, value: .bounds) { $0 }
                    .transition(.scale.combined(with: .opacity))
                }

                if session.settings.speakerDiarization && session.settings.liveViewMode == .captions {
                    Button { showSpeakers = true } label: {
                        Label(tr("说话人", en: "Speakers", in: l), systemImage: "person.2.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.jade)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .chipSurface()
                    }
                    .buttonStyle(.plain)
                }

                QuickTranslateIconToggle(isOn: session.settings.translatorEngine != .off) {
                    withAnimation(.snappy(duration: 0.18)) {
                        session.toggleTranslationEnabled()
                    }
                }

                if session.settings.liveViewMode == .captions && session.settings.translatorEngine != .off {
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            session.settings.showOriginalInCaptions.toggle()
                        }
                    } label: {
                        Image(systemName: session.settings.showOriginalInCaptions ? "rectangle.split.1x2.fill" : "rectangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(session.settings.showOriginalInCaptions ? Color.jade : Color.secondary)
                            .frame(width: 30, height: 26)
                            .chipSurface(active: session.settings.showOriginalInCaptions)
                            .overlay(
                                Capsule().stroke(
                                    session.settings.showOriginalInCaptions ? Color.jade.opacity(0.32) : Color.primary.opacity(0.06),
                                    lineWidth: 1
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        session.settings.showOriginalInCaptions
                            ? tr("双栏原文", en: "Original On", in: l)
                            : tr("仅看译文", en: "Trans Only", in: l)
                    )
                }

                Button {
                    session.settings.saveLiveAudio.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: session.settings.saveLiveAudio ? "waveform.circle.fill" : "waveform.slash")
                            .font(.caption2)
                        Text(session.settings.saveLiveAudio
                             ? tr("存录音", en: "Save Audio", in: l)
                             : tr("不存录音", en: "No Audio", in: l))
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(session.settings.saveLiveAudio ? Color.jade : Color.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .chipSurface(active: session.settings.saveLiveAudio)
                }
                .buttonStyle(.plain)
                .disabled(session.isRecording)

                if session.isRecording && session.settings.audioSource == .microphone {
                    Button {
                        session.promptVoiceIsolation()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: session.micIsolation == .voiceIsolation ? "mic.badge.plus" : "mic")
                                .font(.caption2.weight(.semibold))
                            Text(session.micIsolation.label(in: l))
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(session.micIsolation == .voiceIsolation ? Color.jade : Color.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .chipSurface(active: session.micIsolation == .voiceIsolation)
                    }
                    .buttonStyle(.plain)
                }

                ThermalStatusIcon(session: session)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .animation(.snappy(duration: 0.2), value: session.isRecording)
        }
        .hideScrollEdgeShade()
    }
}

struct SpeakerGlossarySection: View {
    @ObservedObject var session: TranslateSession
    let lang: AppLanguage

    var body: some View {
        Section(tr("说话人与术语", en: "Speakers & Glossary", in: lang)) {
            link(tr("说话人", en: "Speakers", in: lang), symbol: "person.2", isOn: session.settings.speakerDiarization) {
                SpeakersView(session: session, speakers: session.speakers)
            }
            link(tr("术语表", en: "Glossary", in: lang), symbol: "character.book.closed", isOn: session.settings.glossaryEnforcement) {
                GlossaryView(session: session, library: session.glossaries)
            }
        }
    }

    private func link(_ title: String, symbol: String, isOn: Bool, @ViewBuilder destination: () -> some View) -> some View {
        NavigationLink(destination: destination) {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                Text(isOn ? tr("开", en: "On", in: lang) : tr("关", en: "Off", in: lang)).foregroundStyle(.secondary)
            }
        }
    }
}

struct LiveQuickConfigSheet: View {
    @ObservedObject var session: TranslateSession
    var onStartAfterSetup: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let l = session.lang
        NavigationStack {
            Form {
                Section(tr("声音源与本地转录", en: "Audio Source & Local ASR", in: l)) {
                    Picker(tr("声音源", en: "Audio Source", in: l), selection: $session.settings.audioSource) {
                        ForEach(AudioInputSource.allCases) { src in
                            Label(src.title(in: l), systemImage: src.symbolName).tag(src)
                        }
                    }
                    .disabled(session.isRecording)

                    Picker(tr("转录引擎", en: "Engine", in: l), selection: $session.settings.asrEngine) {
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

                    SpeechLanguageFormRow(title: tr("语音语言", en: "Speech Language", in: l), selection: $session.settings.speechLocale, engine: session.settings.asrEngine, lang: l)
                    .disabled(session.isRecording)

                    if session.settings.asrEngine == .apple {
                        ApplePackStatusRow(kind: .speech(session.settings.speechLocale), session: session, lang: l)
                    }
                }

                Section(tr("实时翻译", en: "Live Translation", in: l)) {
                    Picker(tr("翻译方式", en: "Translator", in: l), selection: $session.settings.translatorCategory) {
                        ForEach(TranslatorCategory.allCases) { cat in
                            Text(cat.title(in: l)).tag(cat)
                        }
                    }

                    if session.settings.translatorCategory == .ai {
                        Picker(tr("AI 翻译引擎", en: "AI Backend", in: l), selection: $session.settings.effectiveAIBackend) {
                            ForEach(session.selectableAIBackends) { backend in
                                Text(backend.title(in: l)).tag(backend)
                            }
                        }
                        if session.settings.effectiveAIBackend == .appleIntelligence
                            && !AppleIntelligenceEngine.supports(languageCode: session.settings.targetLanguage) {
                            Label(trf("{0} 不支持当前的目标语言，请改用其他翻译方式。", en: "{0} doesn\'t support this target language. Choose another translator.", AppleIntelligenceEngine.name(in: l), in: l), systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }

                        if session.settings.effectiveAIBackend == .localHyMT && !session.orderedInstalledLocalModels.isEmpty {
                            Picker(tr("本地翻译模型", en: "Local Model", in: l), selection: $session.settings.localTranslationModel) {
                                ForEach(session.orderedInstalledLocalModels) { model in
                                    Text(model.displayName).tag(model)
                                }
                            }
                            .disabled(session.isRecording)
                        }
                    }

                    if session.settings.translatorEngine != .off {
                        TargetLanguageFormRow(
                            selection: $session.settings.targetLanguage,
                            allowCustom: session.settings.translatorCategory == .ai,
                            lang: l
                        )

                        if session.settings.translatorEngine == .apple, session.settings.speechLocale != "auto" {
                            ApplePackStatusRow(
                                kind: .translation(
                                    source: TranslationLanguageList.languageOnlyCode(session.settings.speechLocale),
                                    target: session.settings.targetLanguage
                                ),
                                session: session,
                                lang: l
                            )
                        }

                        Toggle(isOn: $session.settings.aiTranslateCommittedOnly) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("AI 翻译断句后再请求", en: "AI Translate After Sentence Break", in: l))
                                Text(tr("减少翻译请求，降低卡顿与发热；译文会在一句话说完后出现。",
                                        en: "Fewer translation requests, so less lag and heat. Translations appear once each sentence ends.",
                                        in: l))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if session.settings.aiTranslateCommittedOnly {
                            Toggle(
                                tr("译文区浅色预览待翻译内容", en: "Muted Preview for Pending Speech", in: l),
                                isOn: $session.settings.showUntranslatedPreviewInTranslation
                            )
                        }
                    }
                }

                SpeakerGlossarySection(session: session, lang: l)

                Section(tr("显示与归档", en: "Display & Archive", in: l)) {
                    Toggle(tr("双栏显示原文", en: "Show Original Transcript", in: l), isOn: $session.settings.showOriginalInCaptions)
                    Toggle(tr("译文逐句换行", en: "Line Break Per Translated Sentence", in: l), isOn: $session.settings.translationLineBreaks)
                    Toggle(tr("自动归档历史记录", en: "Auto-Save to Library", in: l), isOn: $session.settings.saveLiveHistory)
                        .disabled(session.isRecording)
                    if session.settings.saveLiveHistory {
                        Toggle(tr("同时保存录音音频 (.wav)", en: "Also Save Audio Recording (.wav)", in: l), isOn: $session.settings.saveLiveAudio)
                            .disabled(session.isRecording)
                    }
                }
                if let onStartAfterSetup {
                    Section {
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                onStartAfterSetup()
                            }
                        } label: {
                            HStack {
                                Spacer()
                                Label(
                                    session.settings.translatorEngine == .off
                                        ? tr("开始转录", en: "Start Transcribing", in: l)
                                        : tr("开始转译", en: "Start Live", in: l),
                                    systemImage: session.settings.audioSource.symbolName
                                )
                                .font(.headline)
                                .foregroundStyle(.white)
                                Spacer()
                            }
                            .padding(.vertical, 6)
                        }
                        .listRowBackground(Color.jade)
                    }
                }
            }
            .navigationTitle(tr("转译设置", en: "Live Settings", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if let onStartAfterSetup {
                        Button(tr("开始", en: "Start", in: l)) {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                onStartAfterSetup()
                            }
                        }
                        .fontWeight(.semibold)
                    } else {
                        Button(tr("完成", en: "Done", in: l)) { dismiss() }
                    }
                }
            }
        }
    }
}


private struct CinemaChipAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

private struct CinemaHintBubble: View {
    let chipFrame: CGRect
    let lang: AppLanguage
    @State private var pulse = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Capsule()
                .strokeBorder(Aurora.linear, lineWidth: 2)
                .frame(width: chipFrame.width + 10, height: chipFrame.height + 10)
                .scaleEffect(pulse ? 1.12 : 1)
                .opacity(pulse ? 0.15 : 0.9)
                .position(x: chipFrame.midX, y: chipFrame.midY)

            VStack(spacing: 0) {
                Triangle()
                    .fill(Color.auroraDeep)
                    .frame(width: 14, height: 7)
                HStack(spacing: 8) {
                    Image(systemName: "film")
                        .font(.caption.weight(.bold))
                    Text(tr("点这里进入电影字幕模式，全屏显示大字幕", en: "Tap here for Cinema mode — full-screen large subtitles", in: lang))
                        .font(.caption.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    LinearGradient(colors: [Color.auroraDeep, Color.auroraJade], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .shadow(color: Color.auroraDeep.opacity(0.3), radius: 10, y: 4)
                .frame(maxWidth: 260)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 260)
            .position(x: min(max(chipFrame.midX, 140), UIScreen.main.bounds.width - 140), y: chipFrame.maxY + 40)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.1).repeatForever(autoreverses: false)) { pulse = true }
        }
        .accessibilityHidden(true)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
