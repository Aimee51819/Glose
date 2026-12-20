import SwiftUI
import TranslateCore
import UIKit

/// Immersive full-screen Movie / External Subtitle Display Mode:
/// - Defaults to Translation-only (with full pending live text); Original can be toggled ON anytime.
/// - When Original is ON: Original & Translation share the EXACT same adjustable font size, and
///   pending live speech in the translation half condenses to the latest 3 words + `...`.
/// - All HUD controls (including A-/A+, Start/Stop, Theme, Original toggle, iPhone manual landscape, Close)
///   sit in a single compact top-right bar so iPadOS top-left window controls are never overlapped
///   and zero bottom screen height is wasted.
/// - On iPhone: follows system gyroscope automatically when Rotation Lock is OFF, plus manual Landscape button!
struct CinemaSubtitleView: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject private var orientation = AppOrientationController.shared
    let onStartRequested: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var showHUD = true
    @State private var hudHideTask: Task<Void, Never>?
    @State private var subtitleContentMinHeight: CGFloat = 0
    @State private var originalContentMinHeight: CGFloat = 0

    private var isDark: Bool { session.settings.cinemaDarkTheme }
    private var showOriginal: Bool { session.settings.cinemaShowOriginal }
    private var hasTranslation: Bool { session.settings.translatorEngine != .off }
    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private var bgColor: Color { isDark ? .black : .white }
    private var fgColor: Color { isDark ? .white : .black }
    private var secondaryFg: Color { isDark ? Color.white.opacity(0.68) : Color.black.opacity(0.64) }
    private var mutedFg: Color { isDark ? Color.white.opacity(0.42) : Color.black.opacity(0.40) }
    private var hudSurface: Color { isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.08) }

    var body: some View {
        let l = session.lang
        ZStack(alignment: .top) {
            bgColor.ignoresSafeArea()
            AppleTranslationBridgeHostView(bridge: session.appleTranslationBridge)

            VStack(spacing: 0) {
                if let nemoState = session.speechLoadingCardState {
                    cinemaNemotronBanner(state: nemoState, lang: l)
                        .padding(.horizontal, 20)
                        .padding(.top, showHUD ? 56 : 12)
                }

                if let expectedLang = session.nemotronNoSpeechLanguageWarning {
                    NemotronLanguageCheckBanner(
                        expectedLanguage: expectedLang,
                        lang: l,
                        onSwitchAuto: { session.switchNemotronToAutoLanguage() },
                        onDismiss: { session.nemotronNoSpeechLanguageWarning = nil }
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, showHUD ? 56 : 10)
                }

                if let pack = session.missingAppleLanguagePack, session.settings.translatorEngine == .apple {
                    AppleMissingPackInlineCard(
                        pack: pack,
                        isDownloading: session.isDownloadingApplePack,
                        lang: l,
                        onDownload: { session.requestAppleLanguagePackDownload() },
                        onSwitchAI: { session.settings.translatorCategory = .ai }
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                }

                GeometryReader { geo in
                    let topPad: CGFloat = showHUD ? 58 : 12
                    let hPad: CGFloat = geo.size.width > 500 ? 32 : 18
                    let hasOrigSplit = showOriginal && hasTranslation
                    let usableH = max(120, geo.size.height - topPad - 12)

                    VStack(alignment: .leading, spacing: hasOrigSplit ? 12 : 0) {
                        if hasOrigSplit {
                            let halfH = max(60, (usableH - 13) / 2)
                            originalArea(lang: l)
                                .frame(maxWidth: .infinity)
                                .frame(height: halfH)
                            Divider()
                                .overlay(fgColor.opacity(0.14))
                            subtitleArea(lang: l)
                                .frame(maxWidth: .infinity)
                                .frame(height: halfH)
                        } else if hasTranslation {
                            subtitleArea(lang: l)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            originalArea(lang: l)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, topPad)
                    .padding(.bottom, 12)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showHUD.toggle()
                }
                if showHUD { scheduleAutoHideHUD() }
            }

            if showHUD {
                topRightHUD(lang: l)
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .transition(.opacity)
            }
        }
        .statusBarHidden(!showHUD)
        .persistentSystemOverlays(showHUD ? .automatic : .hidden)
        .preferredColorScheme(isDark ? .dark : .light)
        .onAppear {
            orientation.enterCinemaMode()
            scheduleAutoHideHUD()
        }
        .onDisappear {
            hudHideTask?.cancel()
            orientation.exitCinemaMode()
        }
        .aiLagCheckAlert(session: session, isActiveHost: session.isCinemaModePresented)
        .gpuStartConfirmationAlert(session: session, isActiveHost: session.isCinemaModePresented)
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            orientation.refreshCurrentOrientation()
        }
        .onChange(of: session.isRecording) { _, recording in
            if recording && session.translations.isEmpty && session.lines.isEmpty {
                subtitleContentMinHeight = 0
                originalContentMinHeight = 0
            }
        }
        .onChange(of: session.settings.cinemaShowOriginal) { _, _ in
            subtitleContentMinHeight = 0
            originalContentMinHeight = 0
        }
        .onChange(of: orientation.isCurrentlyLandscape) { _, _ in
            subtitleContentMinHeight = 0
            originalContentMinHeight = 0
        }
    }

    // MARK: - Original Area (EXACT SAME adjustable font size as Translation!)

    private func originalArea(lang l: AppLanguage) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        if session.lines.isEmpty && session.livePartialLine == nil {
                            Text(session.isRecording
                                 ? tr("正在聆听语音…", en: "Listening...", in: l)
                                 : tr("轻点屏幕显示控制栏", en: "Tap anywhere for controls", in: l))
                                .font(.system(size: session.settings.cinemaFontSize, weight: .medium))
                                .foregroundStyle(mutedFg)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            if !session.lines.isEmpty {
                                Text(session.lines.map(\.text).joined(separator: "\n"))
                                    .font(.system(size: session.settings.cinemaFontSize, weight: hasTranslation ? .medium : .bold))
                                    .foregroundStyle(hasTranslation ? secondaryFg : fgColor)
                                    .lineSpacing(7)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if let partial = session.livePartialLine, !partial.text.isEmpty {
                                liveLineText(partial.text, confirmed: session.livePartialConfirmedLength,
                                             final: hasTranslation ? secondaryFg : fgColor,
                                             pending: hasTranslation ? mutedFg : secondaryFg)
                                    .font(.system(size: session.settings.cinemaFontSize, weight: .medium))
                                    .lineSpacing(7)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { naturalH in
                        if naturalH > originalContentMinHeight + 0.5 {
                            originalContentMinHeight = naturalH
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: originalContentMinHeight, alignment: .topLeading)

                    Color.clear.frame(height: 1).id("cinema-orig-bottom")
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .onChange(of: originalContentMinHeight) { oldH, newH in
                if newH > oldH {
                    proxy.scrollTo("cinema-orig-bottom", anchor: .bottom)
                }
            }
        }
    }

    // MARK: - Translation Area (Zero-Drop High-Water Container + Bottom Anchor Outside Reserved Box)

    private func subtitleArea(lang l: AppLanguage) -> some View {
        let showMutedPending: Bool = {
            switch session.settings.translatorEngine {
            case .hyMT, .appleIntelligence, .openAICompatible:
                return session.settings.aiTranslateCommittedOnly && session.settings.showUntranslatedPreviewInTranslation
            case .apple, .off:
                return false
            }
        }()
        let rawPending = showMutedPending ? session.pendingUntranslatedText : ""
        // Before first translation returns OR when Original is OFF -> show FULL pending text; otherwise latest 3 words + "..."
        let showFullPending = !showOriginal || session.translations.isEmpty
        let formattedPending = TranslationPreviewFormatter.formatPending(rawPending, showFull: showFullPending)
        let previewText = session.livePartialTranslation?.text ?? ""
        let liveSlot = !previewText.isEmpty ? previewText : formattedPending
        let liveSlotIsMuted = previewText.isEmpty && !formattedPending.isEmpty

        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        if session.translations.isEmpty && liveSlot.isEmpty {
                            Text(session.isRecording
                                 ? tr("实时译文将在此稳定呈现…", en: "Live subtitles will appear here...", in: l)
                                 : tr("电影字幕模式已就绪", en: "Cinema Subtitle Mode Ready", in: l))
                                .font(.system(size: session.settings.cinemaFontSize * 0.78, weight: .medium))
                                .foregroundStyle(mutedFg)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else if !session.settings.translationLineBreaks {
                            let finals = session.translations.map(\.text).joined(separator: "    ")
                            let combined: Text = {
                                let base = Text(finals).foregroundStyle(fgColor)
                                if !liveSlot.isEmpty {
                                    let sep = finals.isEmpty ? "" : "    "
                                    return base + Text(sep + liveSlot).foregroundStyle(liveSlotIsMuted ? mutedFg : fgColor.opacity(0.86))
                                }
                                return base
                            }()
                            combined
                                .font(.system(size: session.settings.cinemaFontSize, weight: .bold))
                                .lineSpacing(8)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                        } else {
                            if !session.translations.isEmpty {
                                Text(session.translations.map(\.text).joined(separator: "\n"))
                                    .font(.system(size: session.settings.cinemaFontSize, weight: .bold))
                                    .foregroundStyle(fgColor)
                                    .lineSpacing(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if !liveSlot.isEmpty {
                                Text(liveSlot)
                                    .font(.system(size: session.settings.cinemaFontSize, weight: liveSlotIsMuted ? .medium : .bold))
                                    .foregroundStyle(liveSlotIsMuted ? mutedFg : fgColor.opacity(0.86))
                                    .lineSpacing(8)
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                            }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { naturalH in
                        if naturalH > subtitleContentMinHeight + 0.5 {
                            subtitleContentMinHeight = naturalH
                        }
                    }
                    // Anchor sits strictly BELOW the high-water box so finalized subtitles NEVER drop down!
                    .frame(maxWidth: .infinity, minHeight: subtitleContentMinHeight, alignment: .topLeading)

                    Color.clear.frame(height: 1).id("cinema-sub-bottom")
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .onChange(of: subtitleContentMinHeight) { oldH, newH in
                if newH > oldH {
                    proxy.scrollTo("cinema-sub-bottom", anchor: .bottom)
                }
            }
        }
    }

    // MARK: - Single Top-Right HUD (Zero Overlap with iPadOS Top-Left Controls & Zero Bottom Space Used)

    private func topRightHUD(lang l: AppLanguage) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: (!isPhone && horizontalSizeClass == .regular) ? 72 : 4)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    // Font size A- / A+ right in the top bar (scales BOTH Original & Translation identically!)
                    HStack(spacing: 2) {
                        Button {
                            scheduleAutoHideHUD()
                            session.settings.cinemaFontSize = max(20, session.settings.cinemaFontSize - 3)
                            subtitleContentMinHeight = 0
                            originalContentMinHeight = 0
                        } label: {
                            Text("A-")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(fgColor)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)

                        Text("\(Int(session.settings.cinemaFontSize))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(secondaryFg)

                        Button {
                            scheduleAutoHideHUD()
                            session.settings.cinemaFontSize = min(64, session.settings.cinemaFontSize + 3)
                        } label: {
                            Text("A+")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(fgColor)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 5)
                    .background(hudSurface, in: Capsule())

                    // Black / White theme switch
                    Button {
                        scheduleAutoHideHUD()
                        withAnimation(.easeInOut(duration: 0.2)) {
                            session.settings.cinemaDarkTheme.toggle()
                        }
                    } label: {
                        Image(systemName: isDark ? "moon.fill" : "sun.max.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(fgColor)
                            .frame(width: 30, height: 28)
                            .background(hudSurface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isDark ? tr("黑底白字", en: "Dark", in: l) : tr("白底黑字", en: "Light", in: l))

                    // Original visibility toggle (defaults OFF)
                    if hasTranslation {
                        Button {
                            scheduleAutoHideHUD()
                            withAnimation(.snappy(duration: 0.2)) {
                                session.settings.cinemaShowOriginal.toggle()
                            }
                        } label: {
                            Label(
                                showOriginal ? tr("原文", en: "Orig", in: l) : tr("译文", en: "Sub", in: l),
                                systemImage: showOriginal ? "rectangle.split.1x2.fill" : "captions.bubble.fill"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(fgColor)
                            .padding(.horizontal, 9)
                            .frame(height: 28)
                            .background(hudSurface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    // iPhone manual Landscape / Portrait toggle (gyroscope also auto-rotates when unlocked!)
                    if isPhone {
                        Button {
                            scheduleAutoHideHUD()
                            orientation.toggleManualPhoneLandscape()
                        } label: {
                            Image(systemName: orientation.isCurrentlyLandscape ? "iphone" : "iphone.landscape")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(fgColor)
                                .frame(width: 32, height: 28)
                                .background(hudSurface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("手动切换横竖屏", en: "Rotate Screen", in: l))
                    }

                    // Start / Stop pill moved to right side (never collides with iPadOS top-left window controls!)
                    Button {
                        scheduleAutoHideHUD()
                        onStartRequested()
                    } label: {
                        HStack(spacing: 5) {
                            if session.isStartingOrStopping {
                                ProgressView().tint(.white).controlSize(.mini)
                            } else {
                                Circle()
                                    .fill(session.isRecording ? Color.white : Color.jadeBright)
                                    .frame(width: 6, height: 6)
                            }
                            Text(session.isRecording ? clockText(session.elapsedSeconds) : tr("开始", en: "Start", in: l))
                                .font(.caption.weight(.bold).monospacedDigit())
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(session.isRecording ? Color.red : Color.jade, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(session.isStartingOrStopping)

                    // Close Cinema Mode
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(fgColor)
                            .frame(width: 28, height: 28)
                            .background(hudSurface, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func cinemaNemotronBanner(state: NemotronLoadState, lang l: AppLanguage) -> some View {
        HStack(spacing: 10) {
            ProgressView().tint(state.isOvertime ? .orange : .jadeBright).controlSize(.small)
            let elapsedStr = String(format: "%.1f", state.elapsedSeconds)
            Text(state.isOvertime
                 ? trf("Nemotron 加载超出预估（{0}s）", en: "Nemotron overtime ({0}s)", elapsedStr, in: l)
                 : trf("正在加载 Nemotron（{0}s）", en: "Loading Nemotron ({0}s)", elapsedStr, in: l))
                .font(.caption.weight(.medium))
                .foregroundStyle(fgColor)
            Spacer()
            Button {
                session.switchToAppleSpeechImmediately()
            } label: {
                Text(tr("切到 Apple 语音", en: "Apple Speech", in: l))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.jade, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(hudSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func scheduleAutoHideHUD() {
        hudHideTask?.cancel()
        hudHideTask = Task {
            try? await Task.sleep(for: .seconds(4.5))
            guard !Task.isCancelled else { return }
            if session.isRecording {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showHUD = false
                }
            }
        }
    }
}
