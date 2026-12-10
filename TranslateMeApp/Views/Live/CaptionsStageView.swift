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

    @State private var paneMode: CaptionsPaneMode = .split
    @State private var translationContentMinHeight: CGFloat = 0
    @State private var originalContentMinHeight: CGFloat = 0
    @State private var copiedToast = false

    private var hasTranslation: Bool {
        session.settings.translatorEngine != .off
    }

    private var showMutedPendingInTranslation: Bool {
        switch session.settings.translatorEngine {
        case .hyMT, .openAICompatible:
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

                    VStack(spacing: 10) {
                        if !hasTranslation || paneMode == .originalOnly {
                            unifiedOriginalPane(lang: l, fullHeight: availableH, isExpanded: true)
                        } else if paneMode == .translationOnly {
                            unifiedTranslationPane(lang: l, fullHeight: availableH)
                        } else {
                            let halfH = max(80, (availableH - 10) / 2)
                            unifiedOriginalPane(lang: l, fullHeight: halfH, isExpanded: false)
                            unifiedTranslationPane(lang: l, fullHeight: halfH)
                        }
                    }
                    .padding(.horizontal, isTeleprompter ? 20 : 14)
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
                Text("\(tr("原文", en: "ORIGINAL", fr: "ORIGINAL", es: "ORIGINAL", in: l)) · \(speechLangLabel)")
                    .font(.caption2.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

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
                                let fontSize = isExpanded
                                    ? session.settings.captionsFontSize
                                    : max(16, session.settings.captionsFontSize * 0.80)

                                if !session.lines.isEmpty {
                                    let joined = session.lines.map { line -> String in
                                        if !hasTranslation, let dt = line.createdAt {
                                            return "[\(wallClockText(dt))] \(line.text)"
                                        }
                                        return line.text
                                    }.joined(separator: "\n")

                                    Text(joined)
                                        .font(.system(size: fontSize, weight: isExpanded ? .medium : .regular))
                                        .foregroundStyle(isExpanded ? .primary : .secondary)
                                        .lineSpacing(5)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }

                                if let partial = session.livePartialLine, !partial.text.isEmpty {
                                    Text(partial.text)
                                        .font(.system(size: fontSize, weight: .medium))
                                        .foregroundStyle(.primary.opacity(0.85))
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
                .onChange(of: originalContentMinHeight) { oldH, newH in
                    if newH > oldH {
                        proxy.scrollTo("orig-bottom", anchor: .bottom)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .frame(height: fullHeight)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                Text(LanguageCatalog.targetTitle(session.settings.targetLanguage, in: l).uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Color.jade)

                if let lastTime = session.livePartialTranslation?.createdAt ?? session.translations.last?.createdAt {
                    Text(wallClockText(lastTime))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                Text(session.settings.translatorEngine.title(in: l))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)

                if !session.translations.isEmpty {
                    Button {
                        UIPasteboard.general.string = session.translations.map(\.text).joined(separator: "\n")
                        flashCopied()
                    } label: {
                        Image(systemName: copiedToast ? "checkmark" : "doc.on.doc")
                            .font(.caption2)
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
                                    .font(.system(size: session.settings.captionsFontSize, weight: .semibold))
                                    .lineSpacing(6)
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                                    .textSelection(.enabled)
                            } else {
                                if !allFinal.isEmpty {
                                    Text(allFinal.map(\.text).joined(separator: "\n"))
                                        .font(.system(size: session.settings.captionsFontSize, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineSpacing(7)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }
                                if !liveSlot.isEmpty {
                                    Text(liveSlot)
                                        .font(.system(size: session.settings.captionsFontSize, weight: liveSlotIsMuted ? .regular : .semibold))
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
                .onChange(of: translationContentMinHeight) { oldH, newH in
                    if newH > oldH {
                        proxy.scrollTo("trans-bottom", anchor: .bottom)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .frame(height: fullHeight)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.jade.opacity(0.22), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
        return VStack(spacing: 18) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Color.jade.opacity(0.12))
                    .frame(width: 80, height: 80)
                Image(systemName: hasTranslation ? "captions.bubble.fill" : (isSystem ? "speaker.wave.2.circle.fill" : "waveform.circle.fill"))
                    .font(.system(size: 36))
                    .foregroundStyle(Color.jade)
            }

            VStack(spacing: 6) {
                Text(hasTranslation
                     ? tr("本地实时双语字幕", en: "Local Real-Time Subtitles", in: l)
                     : tr("本地实时语音与系统声音转录", en: "Local Mic & System Audio Transcription", in: l))
                    .font(.title3.weight(.semibold))
                Text(hasTranslation
                     ? tr("支持麦克风与系统声音 · 上下双栏对照 · 电影外挂字幕模式", en: "Mic & System Audio · Split View · Cinema Subtitle Mode", in: l)
                     : tr("支持麦克风与系统声音 · 全程设备端识别并自动归档", en: "Mic & System Audio · On-Device ASR with Archiving", in: l))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }

            VStack(spacing: 12) {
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
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.cardBackground, in: Capsule())
                }
                .buttonStyle(.plain)

                // Direct Audio Source selector on main idle screen right below Transcribe/Translate toggle
                HStack(spacing: 6) {
                    ForEach(AudioInputSource.allCases) { src in
                        let selected = session.settings.audioSource == src
                        Button {
                            withAnimation(.snappy(duration: 0.18)) {
                                session.settings.audioSource = src
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: src.symbolName)
                                    .font(.caption.weight(.semibold))
                                Text(src.title(in: l))
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(selected ? .white : .secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selected ? Color.jade : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(Color.cardBackground, in: Capsule())
                .overlay(
                    Capsule().stroke(Color.primary.opacity(0.06), lineWidth: 1)
                )
            }
            Spacer()
            Spacer().frame(height: 84)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
