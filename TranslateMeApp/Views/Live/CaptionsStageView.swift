import SwiftUI
import TranslateCore
import UIKit

/// Clean 50/50 Split Bilingual Captions & Unified Single-Block Transcript Stage:
/// - Double-tap Original to expand Original full-screen (closing Translation); double-tap again to restore split!
/// - Double-tap Translation to expand Translation full-screen (closing Original); double-tap again to restore split!
/// - Displays spoken language in Original header matching Translation's target language header.
/// - Zero-Drop Monotonic Layout & Smart Pending Preview (3 words + `...` vs full buffer).
struct CaptionsStageView: View {
    private enum CaptionsPaneMode: Equatable {
        case split
        case originalOnly
        case translationOnly
    }

    @ObservedObject var session: TranslateSession
    let isTeleprompter: Bool
    var onOpenSettings: (() -> Void)? = nil

    @State private var paneMode: CaptionsPaneMode = .split
    @State private var translationContentMinHeight: CGFloat = 0
    @State private var originalContentMinHeight: CGFloat = 0
    @State private var copiedToast = false

    private var hasTranslation: Bool {
        session.settings.translatorEngine != .off
    }

    private var showMutedPendingInTranslation: Bool {
        switch session.settings.translatorEngine {
        case .hyMT, .appleIntelligence, .openAICompatible:
            return session.settings.aiTranslateCommittedOnly && session.settings.showUntranslatedPreviewInTranslation
        case .apple, .off:
            return false
        }
    }

    private var hasAnyContent: Bool {
        !session.lines.isEmpty || session.livePartialLine != nil
            || !session.translations.isEmpty || session.livePartialTranslation != nil
            || !session.pendingUntranslatedText.isEmpty
            || session.missingAppleLanguagePack != nil
    }

    private var dockClearance: CGFloat {
        isTeleprompter ? 68 : 88
    }

    var body: some View {
        let l = session.lang
        Group {
            if !hasAnyContent && !session.isRecording {
                emptyHero(lang: l)
            } else {
                GeometryReader { geo in
                    let availableH = max(160, geo.size.height - dockClearance - (isTeleprompter ? 12 : 16))
                    // Wide iPad canvases read best as two columns: source on the leading side, translation trailing.
                    let sideBySide = !isTeleprompter && geo.size.width >= 820

                    Group {
                        if !hasTranslation || paneMode == .originalOnly {
                            unifiedOriginalPane(lang: l, fullHeight: availableH, isExpanded: true)
                        } else if paneMode == .translationOnly {
                            unifiedTranslationPane(lang: l, fullHeight: availableH)
                        } else if sideBySide {
                            HStack(spacing: 14) {
                                unifiedOriginalPane(lang: l, fullHeight: availableH, isExpanded: false)
                                unifiedTranslationPane(lang: l, fullHeight: availableH)
                            }
                        } else {
                            let halfH = max(80, (availableH - 12) / 2)
                            VStack(spacing: 12) {
                                unifiedOriginalPane(lang: l, fullHeight: halfH, isExpanded: false)
                                unifiedTranslationPane(lang: l, fullHeight: halfH)
                            }
                        }
                    }
                    .padding(.horizontal, isTeleprompter ? 20 : (sideBySide ? 24 : 14))
                    .padding(.top, 4)
                }
            }
        }
        .onAppear {
            paneMode = session.settings.showOriginalInCaptions ? .split : .translationOnly
        }
        .onChange(of: session.isRecording) { _, recording in
            if recording && session.translations.isEmpty && session.lines.isEmpty {
                translationContentMinHeight = 0
                originalContentMinHeight = 0
            }
        }
        .onChange(of: session.settings.captionsFontSize) { oldVal, newVal in
            if newVal < oldVal {
                translationContentMinHeight = 0
                originalContentMinHeight = 0
            }
        }
        .onChange(of: session.settings.showOriginalInCaptions) { _, showOrig in
            if !showOrig && paneMode != .translationOnly {
                paneMode = .translationOnly
            } else if showOrig && paneMode == .translationOnly {
                paneMode = .split
            }
            translationContentMinHeight = 0
            originalContentMinHeight = 0
        }
        .onChange(of: paneMode) { _, _ in
            translationContentMinHeight = 0
            originalContentMinHeight = 0
        }
    }

    // MARK: - Unified Original Transcript Block (Double-Tap to Expand Full-Screen / Restore Split)

    private func unifiedOriginalPane(lang l: AppLanguage, fullHeight: CGFloat, isExpanded: Bool) -> some View {
        let speechLangLabel = LanguageCatalog.speechTitle(session.settings.speechLocale, in: l).uppercased()
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(session.isRecording ? Color.red : Color.secondary.opacity(0.5))
                    .frame(width: 6, height: 6)
                EyebrowLabel(text: "\(tr("原文", en: "ORIGINAL", fr: "ORIGINAL", es: "ORIGINAL", in: l)) · \(speechLangLabel)")

                if let lastTime = session.livePartialLine?.createdAt ?? session.lines.last?.createdAt {
                    Text(wallClockText(lastTime))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                if !session.lines.isEmpty {
                    Button {
                        UIPasteboard.general.string = session.lines.map(\.text).joined(separator: "\n")
                        flashCopied()
                    } label: {
                        Label(copiedToast ? tr("已复制", en: "Copied", in: l) : tr("复制", en: "Copy", in: l), systemImage: copiedToast ? "checkmark" : "doc.on.doc")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 8) {
                            if session.lines.isEmpty && session.livePartialLine == nil {
                                Text(tr("正在聆听语音…", en: "Listening...", fr: "Écoute en cours…", es: "Escuchando…", in: l))
                                    .font(.callout)
                                    .foregroundStyle(.tertiary)
                            } else {
                                // Same type scale as the translation card so both panes read as one system.
                                let fontSize = session.settings.captionsFontSize

                                if !session.lines.isEmpty {
                                    let joined = session.lines.map { line -> String in
                                        if !hasTranslation, let dt = line.createdAt {
                                            return "[\(wallClockText(dt))] \(line.text)"
                                        }
                                        return line.text
                                    }.joined(separator: "\n")

                                    Text(joined)
                                        .font(.system(size: fontSize, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineSpacing(5)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }

                                if let partial = session.livePartialLine, !partial.text.isEmpty {
                                    liveLineText(partial.text, confirmed: session.livePartialConfirmedLength,
                                                 final: .primary, pending: .primary.opacity(0.85))
                                        .font(.system(size: fontSize, weight: .medium))
                                        .lineSpacing(5)
                                        .frame(maxWidth: .infinity, alignment: .topLeading)
                                }
                            }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { naturalH in
                            if naturalH > originalContentMinHeight + 0.5 {
                                originalContentMinHeight = naturalH
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: originalContentMinHeight, alignment: .topLeading)

                        // Anchor strictly BELOW the high-water reserved container so content never drops!
                        Color.clear.frame(height: 1).id("orig-bottom")
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .hideScrollEdgeShade()
                .onChange(of: originalContentMinHeight) { oldH, newH in
                    if newH > oldH {
                        proxy.scrollTo("orig-bottom", anchor: .bottom)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: fullHeight)
        .glassCard(cornerRadius: 22)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture(count: 2) {
            guard hasTranslation else { return }
            withAnimation(.snappy(duration: 0.22)) {
                if paneMode == .originalOnly {
                    paneMode = .split
                } else {
                    paneMode = .originalOnly
                    session.settings.showOriginalInCaptions = true
                }
            }
        }
    }

    // MARK: - Unified Translation Block (Double-Tap to Expand Full-Screen / Restore Split)

    private func unifiedTranslationPane(lang l: AppLanguage, fullHeight: CGFloat) -> some View {
        let rawPending = showMutedPendingInTranslation ? session.pendingUntranslatedText : ""
        // Before the first translation returns: show ALL pending text; afterwards follow Original ON (3 words + "...") vs OFF (all)!
        let showFullPending = paneMode == .translationOnly || session.translations.isEmpty
        let formattedPending = TranslationPreviewFormatter.formatPending(rawPending, showFull: showFullPending)
        let previewText = session.livePartialTranslation?.text ?? ""
        let liveSlot = !previewText.isEmpty ? previewText : formattedPending
        let liveSlotIsMuted = previewText.isEmpty && !formattedPending.isEmpty

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(session.isRecording ? Color.red : Color.secondary.opacity(0.5))
                    .frame(width: 6, height: 6)
                EyebrowLabel(text: "\(tr("译文", en: "TRANSLATION", in: l)) · \(LanguageCatalog.targetTitle(session.settings.targetLanguage, in: l).uppercased())")

                if let lastTime = session.livePartialTranslation?.createdAt ?? session.translations.last?.createdAt {
                    Text(wallClockText(lastTime))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                Text(session.settings.translatorEngine.title(in: l))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.05), in: Capsule())
                    .lineLimit(1)

                if !session.translations.isEmpty {
                    Button {
                        UIPasteboard.general.string = session.translations.map(\.text).joined(separator: "\n")
                        flashCopied()
                    } label: {
                        Label(copiedToast ? tr("已复制", en: "Copied", in: l) : tr("复制", en: "Copy", in: l), systemImage: copiedToast ? "checkmark" : "doc.on.doc")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)

            if let pack = session.missingAppleLanguagePack, session.settings.translatorEngine == .apple {
                AppleMissingPackInlineCard(
                    pack: pack,
                    isDownloading: session.isDownloadingApplePack,
                    lang: l,
                    onDownload: { session.requestAppleLanguagePackDownload() },
                    onSwitchAI: { session.settings.translatorCategory = .ai }
                )
            }

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 8) {
                            let allFinal = session.translations

                            if allFinal.isEmpty && liveSlot.isEmpty {
                                if session.missingAppleLanguagePack == nil {
                                    Text(tr("实时译文将在此稳定呈现…", en: "Live translation will appear here...", in: l))
                                        .font(.system(size: max(18, session.settings.captionsFontSize * 0.85)))
                                        .foregroundStyle(.tertiary)
                                        .padding(.top, 4)
                                }
                            } else if !session.settings.translationLineBreaks {
                                let joinedFinals = allFinal.map(\.text).joined(separator: "    ")
                                let combined: Text = {
                                    let base = Text(joinedFinals).foregroundStyle(.primary)
                                    if !liveSlot.isEmpty {
                                        let sep = joinedFinals.isEmpty ? "" : "    "
                                        return base + Text(sep + liveSlot).foregroundStyle(liveSlotIsMuted ? Color.secondary.opacity(0.62) : Color.jade)
                                    }
                                    return base
                                }()
                                combined
                                    .font(.system(size: session.settings.captionsFontSize, weight: .medium))
                                    .lineSpacing(6)
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                                    .textSelection(.enabled)
                            } else {
                                if !allFinal.isEmpty {
                                    Text(allFinal.map(\.text).joined(separator: "\n"))
                                        .font(.system(size: session.settings.captionsFontSize, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineSpacing(7)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }
                                if !liveSlot.isEmpty {
                                    Text(liveSlot)
                                        .font(.system(size: session.settings.captionsFontSize, weight: liveSlotIsMuted ? .regular : .medium))
                                        .foregroundStyle(liveSlotIsMuted ? Color.secondary.opacity(0.65) : Color.jade)
                                        .lineSpacing(7)
                                        .frame(maxWidth: .infinity, alignment: .topLeading)
                                }
                            }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { naturalH in
                            if naturalH > translationContentMinHeight + 0.5 {
                                translationContentMinHeight = naturalH
                            }
                        }
                        // High-water container wraps the text ABOVE the scroll anchor:
                        // when a shorter translation finishes, the reserved empty space stays BELOW the new line
                        // and the anchor stays pinned at the exact same y coordinate -> 0.0pt downward drop!
                        .frame(maxWidth: .infinity, minHeight: translationContentMinHeight, alignment: .topLeading)

                        Color.clear.frame(height: 1).id("trans-bottom")
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .hideScrollEdgeShade()
                .onChange(of: translationContentMinHeight) { oldH, newH in
                    if newH > oldH {
                        proxy.scrollTo("trans-bottom", anchor: .bottom)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: fullHeight)
        .glassCard(cornerRadius: 22)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture(count: 2) {
            withAnimation(.snappy(duration: 0.22)) {
                if paneMode == .translationOnly {
                    paneMode = .split
                    session.settings.showOriginalInCaptions = true
                } else {
                    paneMode = .translationOnly
                    session.settings.showOriginalInCaptions = false
                }
            }
        }
    }

    private func flashCopied() {
        copiedToast = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            copiedToast = false
        }
    }

    private func emptyHero(lang l: AppLanguage) -> some View {
        let isSystem = session.settings.audioSource == .systemAudio
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        // Centered vertically in the space above the floating control dock; scrolls if it doesn't fit.
        return GeometryReader { geo in
        ScrollView {
            VStack(spacing: isPad ? 28 : 22) {
                AuroraOrb(
                    symbol: hasTranslation ? "captions.bubble.fill" : (isSystem ? "speaker.wave.2.fill" : "waveform"),
                    size: isPad ? 168 : 136
                )

                VStack(spacing: 8) {
                    Text(hasTranslation
                         ? tr("实时双语字幕", en: "Live Bilingual Subtitles", in: l)
                         : (isSystem
                            ? tr("系统声音转录", en: "System Audio Transcription", in: l)
                            : tr("实时语音转录", en: "Live Speech Transcription", in: l)))
                        .font(isPad ? .largeTitle.weight(.bold) : .title2.weight(.bold))
                        .multilineTextAlignment(.center)
                    if isSystem {
                        Text(tr("转录播放器中正在播放的音频", en: "Transcribes audio playing in video players", in: l))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 28)

                languageRouteCard(lang: l)
                    .padding(.horizontal, 20)

                // Audio source: segmented glass control
                HStack(spacing: 4) {
                    ForEach(AudioInputSource.allCases) { src in
                        let selected = session.settings.audioSource == src
                        Button {
                            withAnimation(.snappy(duration: 0.18)) {
                                session.settings.audioSource = src
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: src.symbolName)
                                    .font(.subheadline.weight(.semibold))
                                Text(src.title(in: l))
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity)
                            .background {
                                if selected {
                                    Capsule().fill(Aurora.linear)
                                        .shadow(color: Color.auroraJade.opacity(0.3), radius: 8, y: 3)
                                }
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .glassCard(cornerRadius: 30)
                .frame(maxWidth: 420)
                .padding(.horizontal, 20)

                if session.settings.showHomeTranslationToggle {
                Button {
                    if hasTranslation {
                        session.settings.translatorCategory = .off
                    } else {
                        session.settings.translatorCategory = session.hyMTInstalled ? .ai : .apple
                    }
                } label: {
                    Label(
                        hasTranslation
                            ? tr("切为仅转录", en: "Transcribe Only", in: l)
                            : tr("开启实时翻译", en: "Enable Translation", in: l),
                        systemImage: hasTranslation ? "waveform" : "translate"
                    )
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.05), in: Capsule())
                }
                .buttonStyle(.plain)
                }

            }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .frame(minHeight: max(0, geo.size.height - dockClearance), alignment: .center)
            .padding(.bottom, dockClearance)
        }
        .scrollIndicators(.hidden)
        .hideScrollEdgeShade()
        }
    }

    /// "English → 中文 · AI" route summary. Tapping opens Live settings.
    private func languageRouteCard(lang l: AppLanguage) -> some View {
        let speech = LanguageCatalog.speechTitle(session.settings.speechLocale, in: l)
        return Button {
            onOpenSettings?()
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    EyebrowLabel(text: tr("原文", en: "ORIGINAL", in: l))
                    Text(speech)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: hasTranslation ? "arrow.right" : "text.alignleft")
                    .font(.headline.weight(.bold))
                    .auroraForeground()
                    .frame(width: 36, height: 36)
                    .background(Color.primary.opacity(0.05), in: Circle())
                    .flipsForRightToLeftLayoutDirection(true)

                VStack(alignment: .trailing, spacing: 4) {
                    EyebrowLabel(text: hasTranslation
                                 ? tr("译文", en: "TRANSLATION", in: l)
                                 : tr("仅转录", en: "Off", in: l))
                    Text(hasTranslation
                         ? LanguageCatalog.targetTitle(session.settings.targetLanguage, in: l)
                         : session.settings.liveEngineTitle(in: l))
                        .font(.headline)
                        .auroraForeground()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .glassCard(cornerRadius: 22, highlighted: hasTranslation)
            .frame(maxWidth: 520)
        }
        .buttonStyle(.plain)
        .disabled(onOpenSettings == nil)
    }
}

/// The live line: its confirmed start (whole-utterance models: held sentences and words confirmed by local
/// agreement — they won't change) in the final style, the part that may still change in the pending style.
func liveLineText(_ text: String, confirmed: Int, final: some ShapeStyle, pending: some ShapeStyle) -> Text {
    let count = min(max(0, confirmed), text.count)
    guard count > 0 else { return Text(verbatim: text).foregroundStyle(pending) }
    let split = text.index(text.startIndex, offsetBy: count)
    let head = Text(verbatim: String(text[..<split])).foregroundStyle(final)
    let tail = Text(verbatim: String(text[split...])).foregroundStyle(pending)
    return Text("\(head)\(tail)")
}

/// Clean transcript (Transcribe 2.0's clean style) for whole-utterance models and hybrid mode.
struct CleanTranscriptToggle: View {
    @Binding var isOn: Bool
    let lang: AppLanguage

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("清洁转录", en: "Clean Transcript", in: lang))
                Text(tr("去掉「嗯、啊」等语气词、重复和说错重来的部分。", en: "Drops fillers like “um” and “uh”, repetitions and false starts.", in: lang))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .tint(.jade)
    }
}

/// Hybrid mode of the selected whole-utterance model (Transcribe 2.0 Nano / 2.0): offered when Apple Speech can
/// transcribe the speech language on-device (its pack installed).
struct HybridModeToggle: View {
    @ObservedObject var session: TranslateSession
    let lang: AppLanguage
    @State private var appleReady = false

    var body: some View {
        let engine = session.settings.asrEngine
        let locale = session.settings.speechLocale
        Group {
            if engine.isHybridRefiner && appleReady {
                Toggle(isOn: $session.settings.hybridSpeech) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("复合模式", en: "Hybrid Mode", in: lang))
                        Text(tr("复合模式：Apple 语音实时转录，每句说完后用所选模型重新识别并替换这一句。", en: "Hybrid: Apple Speech transcribes live; each finished sentence is re-transcribed by the chosen model and replaced.", in: lang))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(.jade)
                .disabled(session.isRecording)
            }
        }
        .task(id: "\(engine.rawValue)|\(locale)") {
            guard engine.isHybridRefiner, locale != "auto" else { appleReady = false; return }
            if case .installed = await AppleSpeechASR.packState(for: locale) { appleReady = true } else { appleReady = false }
        }
    }
}
