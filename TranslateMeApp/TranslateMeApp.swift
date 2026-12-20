import SwiftUI
import TranslateCore
import Translation
import UIKit

@main
struct TranslateMeApp: App {
    @UIApplicationDelegateAdaptor(TranslateMeAppDelegate.self) private var appDelegate
    @StateObject private var session: TranslateSession
    @ObservedObject private var orientation = AppOrientationController.shared
    @State private var selectedTab: AppTab = .live
    @State private var backgroundDownloadTaskID: UIBackgroundTaskIdentifier = .invalid
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage("hasShownFirstTranscribeSetup") private var hasShownFirstTranscribeSetup = false
    @State private var showOnboarding = false
    @State private var showWhatsNew = false
    @AppStorage("whatsNewSeen") private var whatsNewSeen = ""
    private let microphone = IOSMicrophoneCapture()
    private let systemAudio = IOSSystemAudioCapture()
    private let liveActivity = LiveActivityManager()

    #if DEBUG
    /// `--debug-break-nemotron`: rename the encoder weights to `.partial`, i.e. the state an interrupted download
    /// leaves behind. `--debug-restore-nemotron` puts the file back.
    private static func debugSimulateInterruptedNemotronDownload() {
        let args = ProcessInfo.processInfo.arguments
        let breakIt = args.contains("--debug-break-nemotron"), restore = args.contains("--debug-restore-nemotron")
        guard breakIt || restore else { return }
        let fm = FileManager.default
        guard let e = fm.enumerator(at: TranslateStore.shared.nemotronModelsDirectory, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in e where url.path.contains("encoder.mlmodelc/weights/") {
            if breakIt, url.lastPathComponent == "weight.bin" {
                try? fm.moveItem(at: url, to: url.appendingPathExtension("partial"))
                print("DEBUG_NEMOTRON_BROKEN")
            } else if restore, url.lastPathComponent == "weight.bin.partial" {
                try? fm.moveItem(at: url, to: url.deletingPathExtension())
                print("DEBUG_NEMOTRON_RESTORED")
            }
        }
        let engine = NemotronASREngine.shared
        print("DEBUG_NEMOTRON_STATE installed=\(engine.isInstalled) incompleteBytes=\(engine.incompleteDownloadBytes)")
    }
    #endif
    @Environment(\.scenePhase) private var scenePhase

    init() {
        PerfLog.shared.enabled = AppEnvironment.isTestBuild
        #if DEBUG
        // `--debug-cold-metal-cache`: drop compiled Metal shader caches, as on a fresh install (launch-watchdog test).
        if ProcessInfo.processInfo.arguments.contains("--debug-cold-metal-cache"),
           let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            for sub in ["com.apple.metal", "com.apple.metalfe", (Bundle.main.bundleIdentifier ?? "") + "/com.apple.metal"] {
                try? FileManager.default.removeItem(at: caches.appendingPathComponent(sub))
            }
            print("DEBUG_COLD_METAL_CACHE")
        }
        Self.debugSimulateInterruptedNemotronDownload()
        if ProcessInfo.processInfo.arguments.contains("--debug-apple-ai-probe") {
            // A small rendered menu for the image test.
            let menu = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 360)).jpegData(withCompressionQuality: 0.9) { ctx in
                UIColor.white.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 600, height: 360))
                let text = "CAFÉ DU MARAIS\n\nSoupe à l'oignon ........ 9,00 €\nCroissant au beurre ..... 3,50 €\nTarte Tatin ................ 7,50 €\nCafé crème ................ 4,50 €"
                (text as NSString).draw(in: CGRect(x: 30, y: 30, width: 540, height: 300),
                                        withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 26, weight: .medium), .foregroundColor: UIColor.black])
            }
            Task.detached { await AppleIntelligenceEngine.debugProbe(imageData: menu) }
        }
        // `--debug-show-warmup-card`: keep the first-AI-load card on screen (UI check).
        if ProcessInfo.processInfo.arguments.contains("--debug-show-warmup-card") {
            Task { @MainActor in
                FirstCompileMonitor.shared.begin(kind: FirstCompileMonitor.llamaKind,
                                                 title: tr("首次启用 AI 模型", en: "Starting AI for the First Time"),
                                                 detail: tr("正在优化系统，大约需要 30–40 秒，请稍候。", en: "Optimizing for this device — about 30–40 seconds. Please wait."))
            }
        }
        if ScreenshotCaptureRunner.isEnabled && !ProcessInfo.processInfo.arguments.contains("--debug-record-playback") {
            let demoRoot = FileManager.default.temporaryDirectory.appendingPathComponent("ScreenshotDemoStore", isDirectory: true)
            let s = TranslateSession(store: TranslateStore(rootURL: demoRoot), isScreenshotDemoMode: true)
            _session = StateObject(wrappedValue: s)
            return
        }
        #endif
        let s = TranslateSession()
        _session = StateObject(wrappedValue: s)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--debug-cohere-live") {
            Task { @MainActor in await Self.debugCohereLive(s) }
        }
        #endif
    }

    #if DEBUG
    /// `--debug-cohere-live`: download + load Cohere Nano, then 90 s of live zh → en (Apple Translate) from the
    /// microphone, printing every transcript / translation change with a timestamp.
    @MainActor
    private static func debugCohereLive(_ s: TranslateSession) async {
        let t0 = Date()
        func log(_ m: String) { print(String(format: "COHERE_LIVE %6.2f ", Date().timeIntervalSince(t0)) + m) }
        try? await Task.sleep(for: .seconds(2))
        // `--locale <code>`: speech language (default Chinese).
        s.settings.speechLocale = ProcessInfo.processInfo.arguments.firstIndex(of: "--locale")
            .map { ProcessInfo.processInfo.arguments[$0 + 1] } ?? "zh-CN"
        s.settings.audioSource = .microphone
        // Apple Translate (the app default); `--ai-translate` tests Apple Intelligence translation instead.
        if ProcessInfo.processInfo.arguments.contains("--ai-translate") {
            s.settings.aiTranslationBackend = .appleIntelligence
            s.settings.translatorCategory = .ai
        } else {
            s.settings.translatorCategory = .apple
        }
        s.settings.targetLanguage = "en"
        s.settings.aiTranslateCommittedOnly = false
        s.settings.nonStreamingVAD = !ProcessInfo.processInfo.arguments.contains("--no-vad")
        s.settings.gpuSpeechBackgroundAppleTakeover = !ProcessInfo.processInfo.arguments.contains("--no-apple-takeover")
        if let i = ProcessInfo.processInfo.arguments.firstIndex(of: "--seg"), let n = Int(ProcessInfo.processInfo.arguments[i + 1]) {
            s.settings.nonStreamingSegmentSeconds = n
        } else {
            s.settings.nonStreamingSegmentSeconds = NonStreamingASR.defaultSeconds
        }
        log("vad=\(s.settings.nonStreamingVAD) seg=\(s.settings.nonStreamingSegmentSeconds) translator=\(s.settings.translatorEngine)")
        let engine = ProcessInfo.processInfo.arguments.firstIndex(of: "--engine").flatMap {
            ASREngine(rawValue: ProcessInfo.processInfo.arguments[$0 + 1]) } ?? .cohereNano
        // `--hybrid`: Apple Speech live with `engine` refining each sentence; `--clean`: clean transcript.
        s.settings.asrEngine = engine
        s.settings.hybridSpeech = ProcessInfo.processInfo.arguments.contains("--hybrid")
        s.settings.cleanTranscript = ProcessInfo.processInfo.arguments.contains("--clean")
        log("engine=\(engine.rawValue) hybrid=\(s.settings.hybridEnabled) clean=\(s.settings.cleanTranscript)")
        guard let model = engine.nonStreamingModel else { log("not a non-streaming engine"); return }
        log("engine=\(engine.rawValue) thermal=\(ProcessInfo.processInfo.thermalState.rawValue)")
        if ProcessInfo.processInfo.arguments.contains("--require-cool") && ProcessInfo.processInfo.thermalState != .nominal {
            log("TOO_WARM thermal=\(ProcessInfo.processInfo.thermalState.rawValue)")
            return
        }
        if ProcessInfo.processInfo.arguments.contains("--redownload") {
            try? await model.removeModel()
            log("removed model for a fresh download")
        }
        if ProcessInfo.processInfo.arguments.contains("--pause-test") && !model.isInstalled {
            s.downloadNonStreamingModel(engine)
            try? await Task.sleep(for: .seconds(8))
            log("pausing at " + s.status(of: engine).stage)
            s.cancelNonStreamingDownload(engine)
            try? await Task.sleep(for: .seconds(4))
            s.refreshModelStates()
            try? await Task.sleep(for: .seconds(1))
            log(String(format: "paused: resumable %.1f MB", Double(s.status(of: engine).incompleteBytes) / 1e6))
        }
        if !model.isInstalled {
            log("downloading")
            s.downloadNonStreamingModel(engine)
            while !model.isInstalled {
                try? await Task.sleep(for: .seconds(2))
                let st = s.status(of: engine)
                log(String(format: "download %.0f%% %@", st.progress * 100, st.stage))
                if !st.downloading && !model.isInstalled { log("download failed: \(s.noticeMessage ?? "")"); return }
            }
        }
        let loadStart = Date()
        do { try await model.load() } catch { log("load failed: \(error)"); return }
        log(String(format: "loaded in %.1fs, memory %@", Date().timeIntervalSince(loadStart), "\(MemoryGuard.snapshot())"))
        await s.startRecording()
        if s.gpuStartConfirmation != nil {      // the probe confirms the high-performance model alert itself
            s.confirmGPUStart()
            for _ in 0..<50 where !s.isRecording { try? await Task.sleep(for: .milliseconds(200)) }
        }
        guard s.isRecording else { log("not recording: \(s.noticeMessage ?? "")"); return }
        log("LISTENING")
        var last = ""
        let end = Date().addingTimeInterval(90)
        while Date() < end {
            try? await Task.sleep(for: .milliseconds(100))
            let state = "lines=\(s.lines.count) partial=[\(s.livePartialLine?.text ?? "")] tr=\(s.translations.count) trPartial=[\(s.livePartialTranslation?.text ?? "")]"
            if state != last {
                last = state
                log(state)
                if let n = s.noticeMessage { log("notice: \(n)") }
            }
        }
        await s.stopRecording()
        log("FINAL lines:")
        for l in s.lines { log("  [\(String(format: "%.1f", l.time))] \(l.text)") }
        log("FINAL translations:")
        for l in s.translations { log("  [\(String(format: "%.1f", l.time))] \(l.text)") }
        log(String(format: "memory %@", "\(MemoryGuard.snapshot())"))
    }
    #endif

    var body: some Scene {
        WindowGroup {
            // Apply the theme before any view reads a brand color.
            let theme = session.settings.appTheme
            let _ = { ThemeStore.current = theme }()
            ZStack {
                // Hidden ReplayKit picker host enables 1-tap system broadcast sheet on iOS/iPadOS 18-26.
                HiddenBroadcastPickerHost(capture: systemAudio)
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
                    .opacity(0.001)

                RootNavigationView(session: session, selectedTab: $selectedTab)
                    // Rebuild on RTL flips and theme changes so every view re-reads its colors.
                    .id("\(session.lang.isRTL)-\(theme.rawValue)")
                    // While onboarding is up, the app underneath must not react to touches or VoiceOver:
                    // taps used to reach the Live screen (transcription settings, Start) through the overlay.
                    .allowsHitTesting(!showOnboarding && !showWhatsNew)
                    .accessibilityHidden(showOnboarding || showWhatsNew)

                if !session.isCinemaModePresented {
                    AppleTranslationBridgeHostView(bridge: session.appleTranslationBridge)
                }

                // Onboarding lives above the root (which is re-identified on theme changes), so
                // previewing a theme color inside it never resets the flow.
                // First local-AI load after install/update: "optimizing" card with a timer (never blocks touches).
                VStack {
                    FirstCompileCard(lang: session.lang)
                    Spacer()
                }
                .padding(.top, 8)
                .allowsHitTesting(false)
                .zIndex(20)

                if showWhatsNew && !showOnboarding {
                    WhatsNewView(session: session) {
                        whatsNewSeen = WhatsNewView.id
                        withAnimation(.easeOut(duration: 0.35)) { showWhatsNew = false }
                    } onOpenSettings: {
                        whatsNewSeen = WhatsNewView.id
                        selectedTab = .settings
                        withAnimation(.easeOut(duration: 0.35)) { showWhatsNew = false }
                    }
                    .transition(.opacity)
                    .zIndex(11)
                }

                if showOnboarding {
                    OnboardingView(session: session) {
                        hasCompletedOnboarding = true
                        hasShownFirstTranscribeSetup = true
                        whatsNewSeen = WhatsNewView.id   // new users don't need the upgrade page
                        selectedTab = .live
                        withAnimation(.easeOut(duration: 0.35)) { showOnboarding = false }
                        applyAppIcon(for: session.settings.appTheme)
                    }
                    .transition(.opacity)
                    .zIndex(10)
                }
            }
            .tint(.jade)
            .downloadGateAlert(lang: session.lang)
            .gpuStartConfirmationAlert(session: session, isActiveHost: !session.isCinemaModePresented)
            .alert(
                tr("模型无法加载", en: "Model Can't Load", in: session.lang),
                isPresented: Binding(get: { session.modelLoadBlockedAlert != nil },
                                     set: { if !$0 { session.modelLoadBlockedAlert = nil } })
            ) {
                Button(tr("好", en: "OK", in: session.lang), role: .cancel) { session.modelLoadBlockedAlert = nil }
            } message: {
                Text(session.modelLoadBlockedAlert ?? "")
            }
            .environment(\.locale, Locale(identifier: session.lang.localeIdentifier))
            .environment(\.layoutDirection, session.lang.isRTL ? .rightToLeft : .leftToRight)
            .onAppear {
                applyLayoutDirection(isRTL: session.lang.isRTL)
                session.microphone = microphone
                session.systemAudio = systemAudio
                session.onLiveActivityUpdate = { [liveActivity] isActive, primary, secondary, isTranslating, badge, isBgApple, startedAt in
                    liveActivity.handleUpdate(
                        isActive: isActive,
                        primaryText: primary,
                        secondaryText: secondary,
                        isTranslating: isTranslating,
                        engineBadge: badge,
                        isBackgroundApple: isBgApple,
                        startedAt: startedAt
                    )
                }
                SpeechLanguageList.shared.loadIfNeeded()
                TranslationLanguageList.shared.loadIfNeeded()
                if shouldOfferOnboarding {
                    showOnboarding = true
                } else if (hasCompletedOnboarding || hasShownFirstTranscribeSetup) && whatsNewSeen != WhatsNewView.id {
                    // Upgraded from an earlier version: show what's new once.
                    showWhatsNew = true
                }
                configureStageManagerWindowLimits()
                updateIdleTimer()
                // Re-sync the Home Screen icon with the saved theme (reinstalls/updates reset it to green).
                applyAppIcon(for: session.settings.appTheme)
                DispatchQueue.main.async {
                    WindowKeyboardDismissController.shared.installOnAllWindows()
                }
                #if DEBUG
                ScreenshotCaptureRunner.runIfEnabled(session: session, setTab: { selectedTab = $0 })
                #endif
            }
            .onOpenURL { url in
                session.stageIncomingAudioFile(url)
            }
            .onChange(of: session.lang.isRTL) { _, isRTL in
                applyLayoutDirection(isRTL: isRTL)
                DispatchQueue.main.async {
                    applyLayoutDirection(isRTL: isRTL)
                    WindowKeyboardDismissController.shared.installOnAllWindows()
                }
            }
            .onChange(of: session.settings.appTheme) { _, newTheme in
                ThemeStore.current = newTheme
                applyLayoutDirection(isRTL: session.lang.isRTL)
                // While onboarding previews colors, wait: the icon is applied once it finishes.
                if !showOnboarding { applyAppIcon(for: newTheme) }
            }
            .onChange(of: session.shouldPreventScreenSleep) { _, _ in
                updateIdleTimer()
            }
            .onChange(of: orientation.isCinemaModeActive) { _, _ in
                updateIdleTimer()
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background:
                    if session.nemotronDownloading || session.hyMTDownloading
                        || session.nonStreamingStatus.values.contains(where: \.downloading) {
                        beginDownloadBackgroundTask()
                    }
                    session.handleDidEnterBackground()
                    UIApplication.shared.isIdleTimerDisabled = false
                case .active:
                    endDownloadBackgroundTask()
                    session.handleDidBecomeActive()
                    liveActivity.endIfIdle(isRecording: session.isRecording)
                    updateIdleTimer()
                    applyLayoutDirection(isRTL: session.lang.isRTL)
                    WindowKeyboardDismissController.shared.installOnAllWindows()
                case .inactive:
                    break
                @unknown default:
                    break
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .gloseReplayOnboarding)) { _ in
                withAnimation(.easeInOut(duration: 0.3)) { showOnboarding = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: .gloseReplayWhatsNew)) { _ in
                withAnimation(.easeInOut(duration: 0.3)) { showWhatsNew = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                session.handleMemoryWarning()
            }
        }
    }

    /// First launch only: people who already transcribed (pre-onboarding versions) never see it.
    private var shouldOfferOnboarding: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--show-onboarding") { return true }
        if ScreenshotCaptureRunner.isEnabled { return false }
        #endif
        return !hasCompletedOnboarding && !hasShownFirstTranscribeSetup
    }

    /// Switches the Home Screen icon to the theme's variant. iOS shows its own confirmation alert.
    private func applyAppIcon(for theme: AppTheme) {
        #if DEBUG
        if ScreenshotCaptureRunner.isEnabled { return }
        #endif
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.alternateIconName != theme.alternateIconName else { return }
        app.setAlternateIconName(theme.alternateIconName) { error in
            if let error { print("Alternate icon change failed: \(error)") }
        }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = session.shouldPreventScreenSleep || orientation.isCinemaModeActive
    }

    /// Synchronizes UIKit semanticContentAttribute on windows & root views so switching
    /// between Arabic (RTL) and LTR languages immediately restores non-mirrored text and layout.
    private func applyLayoutDirection(isRTL: Bool) {
        let attr: UISemanticContentAttribute = isRTL ? .forceRightToLeft : .forceLeftToRight
        UIView.appearance().semanticContentAttribute = attr
        UINavigationBar.appearance().semanticContentAttribute = attr
        UITabBar.appearance().semanticContentAttribute = attr
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                // UIKit-backed controls (nav bar buttons, pickers…) read the window tint, which
                // otherwise falls back to the green AccentColor asset after an RTL rebuild.
                window.tintColor = UIColor(ThemeStore.palette.tint)
                window.semanticContentAttribute = attr
                window.rootViewController?.view.semanticContentAttribute = attr
                window.setNeedsLayout()
                window.layoutIfNeeded()
            }
        }
    }

    private func beginDownloadBackgroundTask() {
        endDownloadBackgroundTask()
        backgroundDownloadTaskID = UIApplication.shared.beginBackgroundTask(withName: "GloseModelDownload") {
            endDownloadBackgroundTask()
        }
    }

    private func endDownloadBackgroundTask() {
        guard backgroundDownloadTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundDownloadTaskID)
        backgroundDownloadTaskID = .invalid
    }

    private func configureStageManagerWindowLimits() {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene {
                windowScene.sizeRestrictions?.minimumSize = CGSize(width: 320, height: 220)
            }
        }
    }
}

/// Directly observes `AppleTranslationHostBridge` so SwiftUI reliably fires `.translationTask`
/// and presents Apple's native offline language-pack download sheet when `configuration` changes.
struct AppleTranslationBridgeHostView: View {
    @ObservedObject var bridge: AppleTranslationHostBridge

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .translationTask(bridge.configuration) { translationSession in
                await bridge.handleSession(translationSession)
            }
    }
}
