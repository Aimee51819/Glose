import AVFoundation
import SwiftUI
import TranslateCore
import UIKit

/// Standalone Text-Only Translation Studio:
/// - Direct 50/50 full-screen split on BOTH iPad (left/right) AND iPhone (top/bottom).
/// - Inline Apple offline language-pack download & System Settings card right inside the output box.
/// - Clean keyboard dismiss on tapping output area or toolbar button.
struct TextTranslatorView: View {
    @ObservedObject var session: TranslateSession
    var embeddedInLive: Bool = false
    @FocusState private var inputFocused: Bool
    @State private var useAI = true
    @State private var aiBackend: AITranslationBackend = .localHyMT
    @State private var showRecentSheet = false
    @State private var showMoreLanguages = false
    @State private var copiedFeedback = false
    private let synthesizer = AVSpeechSynthesizer()

    private var deviceSymbol: String {
        UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
    }

    private var activeEngine: TranslatorEngine {
        if !useAI { return .apple }
        return aiBackend.engine
    }

    var body: some View {
        let l = session.lang
        VStack(spacing: 0) {
            compactControlsBar(lang: l)

            if let nemoState = session.speechLoadingCardState {
                NemotronLoadingCard(state: nemoState, lang: l) {
                    session.switchToAppleSpeechImmediately()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            } else if let loadingText = session.loadingStatus {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(.jade)
                    Text(loadingText)
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .glassCard(cornerRadius: 14)
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }

            GeometryReader { geo in
                let sideBySide = geo.size.width >= 680
                let pad: CGFloat = sideBySide ? 20 : 14
                let gap: CGFloat = sideBySide ? 14 : 12

                if sideBySide {
                    let cardW = max(120, (geo.size.width - pad * 2 - gap) / 2)
                    let cardH = max(160, geo.size.height - pad * 2)
                    HStack(spacing: gap) {
                        sourceCard(lang: l)
                            .frame(width: cardW, height: cardH)
                        targetCard(lang: l)
                            .frame(width: cardW, height: cardH)
                    }
                    .padding(pad)
                } else {
                    let cardW = max(120, geo.size.width - pad * 2)
                    let cardH = max(120, (geo.size.height - pad * 2 - gap) / 2)
                    VStack(spacing: gap) {
                        sourceCard(lang: l)
                            .frame(width: cardW, height: cardH)
                        targetCard(lang: l)
                            .frame(width: cardW, height: cardH)
                    }
                    .padding(pad)
                }
            }
        }
        .background(AuroraBackdrop())
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle(embeddedInLive ? "" : tr("文本翻译", en: "Translate", fr: "Traduire", es: "Traducir", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !embeddedInLive {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showRecentSheet = true
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .disabled(session.textHistory.isEmpty)
                }
            }
        }
        .sheet(isPresented: $showRecentSheet) {
            recentHistorySheet(lang: l)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showMoreLanguages) {
            TargetLanguageMoreSheet(
                selection: $session.settings.targetLanguage,
                allowCustom: useAI,
                lang: l
            )
        }
        .onAppear {
            switch session.settings.translatorEngine {
            case .apple:
                useAI = false
            case .hyMT:
                useAI = true
                aiBackend = .localHyMT
            case .appleIntelligence:
                useAI = true
                aiBackend = .appleIntelligence
            case .openAICompatible:
                useAI = true
                aiBackend = .openAICompatible
            case .off:
                useAI = session.hyMTInstalled || !session.settings.onlineTranslator.model.clean.isEmpty
                aiBackend = session.settings.aiTranslationBackend
            }
        }
        .onDisappear {
            if session.isTextVoiceRecording {
                Task { await session.stopTextVoiceInput() }
            }
        }
        .onChange(of: useAI) { _, _ in
            session.missingAppleLanguagePack = nil
            if session.isTextVoiceRecording {
                session.updateTextVoiceEngine(activeEngine)
            }
        }
        .onChange(of: aiBackend) { _, _ in
            if session.isTextVoiceRecording {
                session.updateTextVoiceEngine(activeEngine)
            }
        }
    }

    private func compactControlsBar(lang l: AppLanguage) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach([false, true], id: \.self) { ai in
                    let selected = useAI == ai
                    Button {
                        withAnimation(.snappy(duration: 0.18)) { useAI = ai }
                    } label: {
                        Text(ai ? tr("AI 翻译", en: "AI", in: l) : tr("Apple 翻译", en: "Apple", in: l))
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background {
                                if selected { Capsule().fill(Aurora.linear) }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .chipSurface()

            if useAI {
                // Single tap-to-toggle icon button: Local AI (device icon) <-> Online AI (globe icon)
                Button {
                    withAnimation(.snappy(duration: 0.16)) {
                        aiBackend = (aiBackend == .localHyMT) ? .openAICompatible : .localHyMT
                    }
                } label: {
                    Image(systemName: aiBackend == .localHyMT ? deviceSymbol : (aiBackend == .appleIntelligence ? "apple.intelligence" : "globe"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.jade)
                        .frame(width: 34, height: 34)
                        .background(Color.jade.opacity(0.13), in: Circle())
                        .overlay(Circle().strokeBorder(Color.jade.opacity(0.26), lineWidth: 1))
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(aiBackend.shortTitle(in: l))
            }

            Spacer(minLength: 4)

            if embeddedInLive && !session.textHistory.isEmpty {
                Button {
                    showRecentSheet = true
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .background(Color.auroraCard, in: Circle())
                        .overlay(Circle().strokeBorder(Color.glassStroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            StableMenu(key: [session.settings.targetLanguage, l.rawValue]) {
                if !LanguageCatalog.targetLanguages.contains(where: { $0.code == session.settings.targetLanguage }) {
                    Button {} label: {
                        HStack {
                            Text(LanguageCatalog.targetTitle(session.settings.targetLanguage, in: l))
                            Image(systemName: "checkmark")
                        }
                    }
                    Divider()
                }
                ForEach(LanguageCatalog.targetLanguages, id: \.code) { item in
                    Button {
                        session.settings.targetLanguage = item.code
                    } label: {
                        HStack {
                            Text(LanguageCatalog.targetTitle(item.code, in: l))
                            if session.settings.targetLanguage == item.code {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                Divider()
                Button {
                    showMoreLanguages = true
                } label: {
                    Label(tr("更多语言…", en: "More Languages...", in: l), systemImage: "globe")
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(LanguageCatalog.targetTitle(session.settings.targetLanguage, in: l))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.jade)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.jade)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .chipSurface()
            }
            .equatable()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func sourceCard(lang l: AppLanguage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(Color.secondary.opacity(0.5))
                    .frame(width: 6, height: 6)
                EyebrowLabel(text: tr("原文（自动识别）", en: "SOURCE (AUTO)", in: l))
                Spacer()
                if !session.textInput.isEmpty {
                    Button {
                        session.textInput = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    if let pasted = UIPasteboard.general.string {
                        session.textInput = pasted
                    }
                } label: {
                    Label(tr("粘贴", en: "Paste", in: l), systemImage: "doc.on.clipboard")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            ZStack(alignment: .topLeading) {
                if session.textInput.isEmpty {
                    Text(tr("输入或粘贴要翻译的文本…", en: "Enter or paste text to translate...", in: l))
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 4)
                }
                TextEditor(text: $session.textInput)
                    .font(.body)
                    .focused($inputFocused)
                    .scrollContentBackground(.hidden)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            HStack {
                Text("\(session.textInput.count)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
                Spacer()
                Button {
                    inputFocused = false
                    session.translateTextNow(engineOverride: activeEngine)
                } label: {
                    HStack(spacing: 6) {
                        if session.isTextTranslating {
                            ProgressView().tint(.white).controlSize(.mini)
                        } else {
                            Image(systemName: "translate")
                        }
                        Text(tr("翻译", en: "Translate", in: l))
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(AuroraPrimaryButtonStyle(compact: true))
                .opacity(session.textInput.clean.isEmpty ? 0.45 : 1)
                .disabled(session.textInput.clean.isEmpty || session.isTextTranslating)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 22)
    }

    private func targetCard(lang l: AppLanguage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(Color.secondary.opacity(0.5))
                    .frame(width: 6, height: 6)
                EyebrowLabel(text: "\(tr("译文", en: "TRANSLATION", in: l)) · \(LanguageCatalog.targetTitle(session.settings.targetLanguage, in: l).uppercased())")

                if useAI && aiBackend == .openAICompatible && !session.settings.onlineTranslator.model.clean.isEmpty {
                    Text("· \(session.settings.onlineTranslator.provider.rawValue)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                } else if useAI && aiBackend == .localHyMT && session.hyMTInstalled {
                    Text("· \(session.resolvedLocalTranslationModel.displayName)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Spacer()
                if !session.textOutput.isEmpty {
                    Button {
                        speak(session.textOutput, language: session.settings.targetLanguage)
                    } label: {
                        Image(systemName: "speaker.wave.2")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        UIPasteboard.general.string = session.textOutput
                        copiedFeedback = true
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            copiedFeedback = false
                        }
                    } label: {
                        Label(
                            copiedFeedback ? tr("已复制", en: "Copied", in: l) : tr("复制", en: "Copy", in: l),
                            systemImage: copiedFeedback ? "checkmark" : "doc.on.doc"
                        )
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Inline Apple Missing Language Pack prompt directly INSIDE the translation output box!
            if !useAI, let pack = session.missingAppleLanguagePack {
                AppleMissingPackInlineCard(
                    pack: pack,
                    isDownloading: session.isDownloadingApplePack,
                    lang: l,
                    onDownload: { session.requestAppleLanguagePackDownload(retranslateTextAfter: true) },
                    onSwitchAI: {
                        useAI = true
                        session.translateTextNow(engineOverride: activeEngine)
                    }
                )
            }

            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    if session.textOutput.isEmpty {
                        if session.missingAppleLanguagePack == nil || useAI {
                            Text(session.isTextVoiceRecording
                                 ? tr("正在聆听并实时翻译…", en: "Listening and translating live...", in: l)
                                 : (session.isTextTranslating
                                    ? tr("正在翻译…", en: "Translating...", in: l)
                                    : tr("译文将在此实时呈现", en: "Translation appears here", in: l)))
                                .font(.body)
                                .foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                                .padding(.top, 4)
                        }
                    } else {
                        Text(session.textOutput)
                            .font(.title3.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(.bottom, 52)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { inputFocused = false }

                // Tap-to-toggle animated voice input button in bottom-right corner of the target pane
                TextVoiceInputButton(
                    isRecording: session.isTextVoiceRecording,
                    meter: session.meter,
                    onToggle: {
                        inputFocused = false
                        session.toggleTextVoiceInput(engine: activeEngine)
                    }
                )
                .padding(.trailing, 4)
                .padding(.bottom, 4)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 22)
    }

    private func recentHistorySheet(lang l: AppLanguage) -> some View {
        NavigationStack {
            List {
                ForEach(session.textHistory) { item in
                    Button {
                        session.textInput = item.sourceText
                        showRecentSheet = false
                        session.translateTextNow(engineOverride: item.engine)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.sourceText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            Text(item.translatedText)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(3)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle(tr("最近翻译", en: "Recent Translations", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(tr("清空", en: "Clear", in: l), role: .destructive) {
                        session.clearTextHistory()
                        showRecentSheet = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("完成", en: "Done", in: l)) { showRecentSheet = false }
                }
            }
        }
    }

    private func speak(_ text: String, language: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language)
        synthesizer.speak(utterance)
    }
}

private struct TextVoiceInputButton: View {
    let isRecording: Bool
    @ObservedObject var meter: LiveMeterState
    let onToggle: () -> Void

    @State private var ripplePhase = false

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: isRecording ? .light : .medium).impactOccurred()
            onToggle()
        } label: {
            ZStack {
                if isRecording {
                    Circle()
                        .stroke(Color.red.opacity(ripplePhase ? 0.0 : 0.45), lineWidth: 2.2)
                        .frame(width: 52, height: 52)
                        .scaleEffect(ripplePhase ? 1.95 : 1.05)

                    Circle()
                        .fill(Color.red.opacity(0.20))
                        .frame(width: 50, height: 50)
                        .scaleEffect(1.12 + min(0.55, meter.micLevel * 0.85))
                        .animation(.easeOut(duration: 0.09), value: meter.micLevel)
                }

                ZStack {
                    Circle()
                        .fill(isRecording ? AnyShapeStyle(Aurora.recording) : AnyShapeStyle(Aurora.diagonal))
                        .shadow(color: (isRecording ? Color.red : Color.auroraJade).opacity(isRecording ? 0.42 : 0.28), radius: isRecording ? 12 : 8, y: isRecording ? 4 : 3)

                    if isRecording {
                        VStack(spacing: 2) {
                            LiveWaveformBars(level: meter.micLevel, isActive: true, tint: .white)
                                .scaleEffect(0.70)
                        }
                    } else {
                        Image(systemName: "mic.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 44, height: 44)
                .scaleEffect(isRecording ? 1.18 : 1.0)
                .animation(.spring(response: 0.24, dampingFraction: 0.65), value: isRecording)
            }
            .frame(width: 52, height: 52)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onAppear { updateRipple() }
        .onChange(of: isRecording) { _, _ in updateRipple() }
    }

    private func updateRipple() {
        if isRecording {
            ripplePhase = false
            withAnimation(.easeOut(duration: 1.05).repeatForever(autoreverses: false)) {
                ripplePhase = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.16)) {
                ripplePhase = false
            }
        }
    }
}
