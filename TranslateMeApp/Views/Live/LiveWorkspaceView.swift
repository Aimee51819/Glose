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
    @State private var isOnboardingQuickConfig = false
    @State private var showFirstSystemAudioTip = false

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

                    if let nemoState = session.nemotronLoadState {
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
                        .background(Color.jade.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                        .background(Color.jade.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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

                    CaptionsStageView(session: session, isTeleprompter: isLandscapeTeleprompter)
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
        .background(Color.appBackground)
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
                                .background(active ? Color.jade : Color.clear, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(mode.title(in: l))
                    }
                }
                .padding(3)
                .background(Color.cardBackground, in: Capsule())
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
        .alert(
            tr("如何使用系统声音转录", en: "How System Audio Capture Works", in: l),
            isPresented: $showFirstSystemAudioTip
        ) {
            Button(tr("开始系统收音", en: "Continue", in: l)) {
                hasShownSystemAudioGuide = true
                Task { await session.startRecording() }
            }
            Button(tr("取消", en: "Cancel", in: l), role: .cancel) {
                session.settings.audioSource = .microphone
            }
        } message: {
            Text(tr(
                "点击继续后将立即弹出系统录屏/共享窗口，选择「Glose Audio」或要共享的屏幕即可实时采集其他 App 的声音；停止转录后系统录屏会自动结束。（此提示仅显示一次）",
                en: "The system broadcast / screen-sharing sheet will open immediately. Choose Glose Audio or the screen to capture other apps' audio. Recording stops automatically when you finish. (Shown once)",
                in: l
            ))
        }
        .aiLagCheckAlert(session: session, isActiveHost: !session.isCinemaModePresented)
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
        if session.settings.audioSource == .microphone {
            session.settings.audioSource = .systemAudio
            if !hasShownSystemAudioGuide {
                showFirstSystemAudioTip = true
            } else {
                Task { await session.startRecording() }
            }
        } else {
            session.settings.audioSource = .microphone
        }
    }

    private func topBar(lang l: AppLanguage) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // Audio source pill (works on BOTH iPhone and iPad)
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
                    .background(
                        session.settings.audioSource == .systemAudio ? Color.jade : Color.cardBackground,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .disabled(session.isRecording || session.isStartingOrStopping)

                // Compact Translation Engine & Target Language pill (ASR is shown in the fixed top-left status pill)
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
                    .background(Color.cardBackground, in: Capsule())
                }
                .buttonStyle(.plain)

                // Cinema Subtitle Mode entry: light surface when NOT in Cinema Mode, dark-filled only when active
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
                        .background(
                            session.isCinemaModePresented ? Color.jade : Color.cardBackground,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))
                }

                // Icon-only quick Translate ON/OFF toggle pill (next to Cinema in Captions)
                QuickTranslateIconToggle(isOn: session.settings.translatorEngine != .off) {
                    withAnimation(.snappy(duration: 0.18)) {
                        session.toggleTranslationEnabled()
                    }
                }

                // Icon-only Original visibility toggle (no text label)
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
                            .background(
                                session.settings.showOriginalInCaptions ? Color.jade.opacity(0.14) : Color.cardBackground,
                                in: Capsule()
                            )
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

                // Quick Save Audio toggle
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
                    .background(
                        session.settings.saveLiveAudio ? Color.jade.opacity(0.12) : Color.cardBackground,
                        in: Capsule()
                    )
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
                        .background(
                            session.micIsolation == .voiceIsolation ? Color.jade.opacity(0.14) : Color.cardBackground,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }

                CompactMemoryTag(snapshot: session.memory, hyMTLoaded: session.hyMTLoaded)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .animation(.snappy(duration: 0.2), value: session.isRecording)
        }
    }
}

/// Compact 1-tap sheet for switching Audio Source, ASR, Apple / AI Translation, and Captions options.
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
                        ForEach(ASREngine.allCases) { engine in
                            Text(engine.title(in: l)).tag(engine)
                        }
                    }
                    .disabled(session.isRecording)

                    Picker(tr("语音语言", en: "Speech Language", in: l), selection: $session.settings.speechLocale) {
                        ForEach(LanguageCatalog.speechLocales, id: \.code) { item in
                            if item.code != "auto" || session.settings.asrEngine == .nemotron {
                                Text(LanguageCatalog.speechTitle(item.code, in: l)).tag(item.code)
                            }
                        }
                    }
                    .disabled(session.isRecording)
                }

                Section(tr("实时翻译", en: "Live Translation", in: l)) {
                    Picker(tr("翻译方式", en: "Translator", in: l), selection: $session.settings.translatorCategory) {
                        ForEach(TranslatorCategory.allCases) { cat in
                            Text(cat.title(in: l)).tag(cat)
                        }
                    }

                    if session.settings.translatorCategory == .ai {
                        Picker(tr("AI 翻译引擎", en: "AI Backend", in: l), selection: $session.settings.effectiveAIBackend) {
                            ForEach(AITranslationBackend.allCases) { backend in
                                Text(backend.title(in: l)).tag(backend)
                            }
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

                        Toggle(
                            tr("AI 翻译断句后再请求", en: "AI Translate After Sentence Break", in: l),
                            isOn: $session.settings.aiTranslateCommittedOnly
                        )
                        if session.settings.aiTranslateCommittedOnly {
                            Toggle(
                                tr("译文区浅色预览待翻译内容", en: "Muted Preview for Pending Speech", in: l),
                                isOn: $session.settings.showUntranslatedPreviewInTranslation
                            )
                        }
                    }
                }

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
