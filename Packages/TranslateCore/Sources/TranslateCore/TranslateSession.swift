import Foundation
#if canImport(UIKit)
import UIKit
#endif

public enum MicIsolationState: String, Sendable, Equatable {
    case unavailable
    case standard
    case voiceIsolation
    case wideSpectrum
    case automatic

    public func label(in lang: AppLanguage) -> String {
        switch self {
        case .voiceIsolation: return tr("语音突显已开启", en: "Voice Isolation On", fr: "Isolement voix actif", es: "Aislamiento de voz activo", in: lang)
        case .automatic: return tr("麦克风：自动", en: "Mic: Auto", fr: "Micro : Auto", es: "Mic: Auto", in: lang)
        case .wideSpectrum: return tr("麦克风：宽谱", en: "Mic: Wide", fr: "Micro : Large", es: "Mic: Amplio", in: lang)
        case .standard: return tr("开启语音突显", en: "Voice Isolation", fr: "Isolement voix", es: "Aislamiento voz", in: lang)
        case .unavailable: return tr("标准降噪", en: "Voice DSP", fr: "DSP Voix", es: "DSP Voz", in: lang)
        }
    }
}

/// Platform microphone abstraction (implemented with AVAudioSession + Voice Isolation on iOS/iPadOS).
@MainActor
public protocol LiveMicrophoneProvider: AnyObject {
    var isolationState: MicIsolationState { get }
    func startCapture(
        enableVoiceProcessing: Bool,
        onLevel: @escaping @MainActor (Double) -> Void,
        onIsolationChanged: @escaping @MainActor (MicIsolationState) -> Void
    ) async throws -> AsyncStream<AudioFrame>
    func stopCapture()
    func promptVoiceIsolationPicker()
}

/// Platform system-audio capture abstraction (iOS/iPadOS 27+ ScreenCaptureKit / 18-26 ReplayKit IPC).
@MainActor
public protocol LiveSystemAudioProvider: AnyObject {
    var supportsNativeInProcessPicker: Bool { get }
    var isReceivingExternalBroadcast: Bool { get }
    func startSystemAudioCapture(
        onLevel: @escaping @MainActor (Double) -> Void,
        onStateChanged: @escaping @MainActor (Bool) -> Void
    ) async throws -> AsyncStream<AudioFrame>
    func stopSystemAudioCapture()
    func ensureActiveIfCapturing()
    func triggerBroadcastPickerImmediately()
}

/// High-frequency live meter state decoupled from `TranslateSession` so 10–30 Hz waveform/clock ticks
/// NEVER trigger full view/toolbar re-renders in `LiveWorkspaceView` or block mode switching!
@MainActor
public final class LiveMeterState: ObservableObject {
    @Published public var elapsedSeconds: Double = 0
    @Published public var micLevel: Double = 0
    private var lastLevelAt: CFAbsoluteTime = 0

    public init() {}

    public func updateLevel(_ level: Double) {
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastLevelAt >= 0.09 || abs(level - micLevel) > 0.15 {
            lastLevelAt = now
            micLevel = level
        }
    }

    public func reset() {
        elapsedSeconds = 0
        micLevel = 0
        lastLevelAt = 0
    }
}

/// Unified @MainActor session driving Live Captions, Cinema Subtitle Mode, Live Assistant,
/// File Import, Re-Transcription, Text-Only Translation, History, Model Downloads, and iOS Memory Safety.
@MainActor
public final class TranslateSession: ObservableObject {
    private static let nemotronLoadDurationKey = "tm.nemotron.lastLoadSeconds"
    private static let aiLagCheckPromptShownKey = "tm.aiLagCheckPromptShown"

    public let store: TranslateStore
    public let hyMT: HyMTLocalEngine
    public let nemotron: NemotronASREngine
    public let appleTranslation: AppleTranslationEngine
    public let appleTranslationBridge = AppleTranslationHostBridge()
    public let meter = LiveMeterState()

    public weak var microphone: LiveMicrophoneProvider?
    public weak var systemAudio: LiveSystemAudioProvider?
    /// Callback bridging live transcript/translation state into iOS Dynamic Island & Lock Screen Live Activity.
    public var onLiveActivityUpdate: (@MainActor (
        _ isActive: Bool,
        _ primaryText: String,
        _ secondaryText: String,
        _ isTranslating: Bool,
        _ engineBadge: String,
        _ isBackgroundApple: Bool,
        _ startedAt: Date
    ) -> Void)?

    @Published public private(set) var waitingForBroadcastExtension = false
    @Published public private(set) var isBackgroundAppleTranslationActive = false

    @Published public var settings: Settings {
        didSet {
            applyAutoLanguageRules(oldValue)
            enforceGPUSpeechExclusivity(oldValue)
            if settings.savePerfRecords != oldValue.savePerfRecords { PerfLog.shared.enabled = settings.savePerfRecords }
            if settings.perfRetentionDays != oldValue.perfRetentionDays { PerfLog.shared.retentionDays = settings.perfRetentionDays }
            // Choosing a model again gives it another chance after repeated load failures.
            if settings.asrEngine != oldValue.asrEngine { ModelLoadFailures.reset(Self.loadKey(settings.asrEngine)) }
            if settings.localTranslationModel != oldValue.localTranslationModel { ModelLoadFailures.reset(settings.localTranslationModel.rawValue) }
            if settings.localQAModel != oldValue.localQAModel { ModelLoadFailures.reset(settings.localQAModel.rawValue) }
            if settings.asrEngine != oldValue.asrEngine || settings.speechLocale != oldValue.speechLocale {
                Task { await self.refreshHybridAvailability() }
            }
            try? store.saveSettings(settings)
            L10n.current = settings.resolvedLanguage
            if isInBackground && isRecording && isBackgroundAppleTranslationActive && settings.translatorEngine == .hyMT {
                var bgSettings = settings
                bgSettings.translatorEngine = .apple
                coordinator?.updateSettings(bgSettings)
            } else {
                coordinator?.updateSettings(settings)
            }
            if oldValue.translatorEngine != settings.translatorEngine || oldValue.targetLanguage != settings.targetLanguage {
                missingAppleLanguagePack = nil
                appleTranslationFirstSuccessAt = nil
                appleMissingPackSlipCount = 0
                if isRecording {
                    pushLiveActivityUpdate()
                }
            }
            if settings.translatorEngine != .off {
                lastActiveTranslatorEngine = settings.translatorEngine
            }
            if !activeQAModelSupportsVision && pendingImageData != nil {
                pendingImageData = nil
            }
            if let tvCoord = textVoiceCoordinator {
                var tvSettings = settings
                tvSettings.translatorEngine = textVoiceActiveEngine
                tvCoord.updateSettings(tvSettings)
            }
            if settings.translatorEngine != .hyMT && !isTextTranslating && !isTextVoiceRecording && !isAskingLLM {
                Task {
                    await hyMT.unload()
                    await refreshLoadedFlags()
                }
            }
            if settings.asrEngine != oldValue.asrEngine, settings.asrEngine != .apple,
               !settings.asrEngine.supportsSpeechLocale(settings.speechLocale) {
                // The new engine can't transcribe the chosen language: let it detect the language.
                settings.speechLocale = "auto"
            }
            if settings.liveNonStreamingEngine != oldValue.liveNonStreamingEngine {
                // Keep only the selected whole-utterance model (engine or hybrid refiner) in memory; load it now
                // (saves the cold start).
                if !isRecording && !isTextVoiceRecording && !isAssistantVoiceRecording && !isImporting && !isReTranscribing {
                    releaseNonStreamingModels(except: settings.liveNonStreamingEngine)
                }
                startNonStreamingPreloadIfNeeded()
            }
            if settings.asrEngine == .nemotron {
                startNemotronBackgroundPreloadIfNeeded()
            } else {
                cancelNemotronBackgroundPreload()
                if !isRecording && !isTextVoiceRecording && !isAssistantVoiceRecording && !isImporting && !isReTranscribing {
                    Task {
                        await nemotron.release()
                        await refreshLoadedFlags()
                    }
                }
            }
        }
    }

    // MARK: - Live Recording / Transcription / Translation State
    @Published public private(set) var isRecording = false
    @Published public private(set) var isStartingOrStopping = false
    @Published public private(set) var loadingStatus: String?
    @Published public private(set) var nemotronLoadState: NemotronLoadState?
    @Published public private(set) var backgroundNemotronLoadState: NemotronLoadState?
    public var isScreenshotDemoMode: Bool = false
    public var elapsedSeconds: Double { meter.elapsedSeconds }
    public var micLevel: Double { meter.micLevel }
    @Published public private(set) var micIsolation: MicIsolationState = .standard
    @Published public private(set) var activeRecord: Record?
    @Published public private(set) var lines = [Line]()
    @Published public private(set) var livePartialLine: Line? {
        didSet { if livePartialConfirmedLength != 0 { livePartialConfirmedLength = 0 } }
    }
    /// Characters at the start of `livePartialLine` that are confirmed and won't change (whole-utterance models:
    /// held sentences and words confirmed by local agreement); shown in the final style, the rest as pending.
    @Published public private(set) var livePartialConfirmedLength = 0
    /// A model just failed to load twice in a row (ModelLoadFailures): shown as an alert.
    @Published public var modelLoadBlockedAlert: String?
    @Published public private(set) var translations = [Line]()
    @Published public private(set) var livePartialTranslation: Line?
    @Published public private(set) var pendingUntranslatedText = ""
    @Published public var missingAppleLanguagePack: AppleTranslationMissingPack?
    @Published public private(set) var isDownloadingApplePack = false
    @Published public var pendingExternalImportURL: URL?
    @Published public var isCinemaModePresented = false
    @Published public var showAILagCheckPrompt = false
    @Published public var nemotronNoSpeechLanguageWarning: String? = nil

    // MARK: - Assistant LLM Q&A State
    @Published public var replies = [Reply]()
    @Published public var questionInput = ""
    @Published public var pendingImageData: Data? = nil
    @Published public private(set) var isAskingLLM = false
    @Published public private(set) var isAssistantVoiceRecording = false
    @Published public private(set) var streamingAnswer = ""
    @Published public private(set) var streamingQuestion = ""

    // MARK: - Standalone Text-Only Translation State
    @Published public var textInput = ""
    @Published public private(set) var textOutput = ""
    @Published public private(set) var isTextTranslating = false
    @Published public private(set) var isTextVoiceRecording = false
    @Published public private(set) var textHistory = [TextTranslationEntry]()

    // MARK: - History, File Import & Re-Transcription State
    @Published public private(set) var records = [Record]()
    @Published public private(set) var isImporting = false
    @Published public private(set) var importProgress: Double = 0
    @Published public private(set) var importStage = ""
    @Published public private(set) var isReTranscribing = false
    @Published public private(set) var reTranscribeProgress: Double = 0
    @Published public private(set) var reTranscribeStage = ""
    @Published public private(set) var reTranscribeRevision = 0

    // MARK: - Local Models & Memory State
    @Published public private(set) var nemotronInstalled = false
    @Published public private(set) var nemotronSizeBytes: Int64 = 0
    @Published public private(set) var nemotronIncompleteBytes: Int64 = 0
    @Published public private(set) var nemotronDownloading = false
    @Published public private(set) var nemotronProgress: Double = 0
    @Published public private(set) var nemotronStage = ""
    @Published public private(set) var nemotronLoaded = false
    // Whole-utterance (non-streaming) speech models: Cohere Transcribe 2.0 and any later model (NonStreamingModels).
    private var heldNonStreamingFinal: Line?
    private var heldFinalFlushTask: Task<Void, Never>?
    @Published public private(set) var nonStreamingStatus: [ASREngine: NonStreamingModelStatus] = [:]
    /// Load of the selected non-streaming model (background preload or waiting to record), for status rows / cards.
    @Published public private(set) var nonStreamingLoadState: ModelLoadState?
    private var nonStreamingDownloadTasks: [ASREngine: Task<Void, Never>] = [:]
    private var nonStreamingPreloadTask: (engine: ASREngine, task: Task<Void, Never>)?
    @Published public private(set) var isNemotronPreloading = false

    @Published public private(set) var installedLocalModels: Set<LocalAIModelID> = []
    @Published public private(set) var installedLocalVisionModels: Set<LocalAIModelID> = []
    @Published public private(set) var localModelSizes: [LocalAIModelID: Int64] = [:]
    @Published public private(set) var incompleteLocalModels: [LocalAIModelID: PartialDownloadProgress] = [:]
    @Published public private(set) var downloadingLocalModel: LocalAIModelID? = nil
    @Published public private(set) var loadedLocalModel: LocalAIModelID? = nil

    @Published public private(set) var hyMTInstalled = false
    @Published public private(set) var hyMTSizeBytes: Int64 = 0
    @Published public private(set) var hyMTDownloading = false
    @Published public private(set) var hyMTProgress: Double = 0
    @Published public private(set) var hyMTStage = ""
    @Published public private(set) var hyMTLoaded = false

    @Published public private(set) var memory = MemoryGuard.snapshot()
    @Published public var noticeMessage: String?

    private var startGeneration: Int = 0
    private var textVoiceGeneration: Int = 0
    private var assistantVoiceGeneration: Int = 0
    /// Starts from the real application state: iOS may launch the app in the background (prewarming, a
    /// background download finishing), where GPU work is refused; GPU models must not preload then.
    private var isInBackground: Bool = {
        #if canImport(UIKit)
        return UIApplication.shared.applicationState == .background
        #else
        return false
        #endif
    }()
    private var liveSessionStartedAt: Date = Date()
    private var aiLiveActiveSeconds: Double = 0
    private var hasShownNemotronNoSpeechThisSession = false
    private var appleTranslationFirstSuccessAt: Date?
    private var appleMissingPackSlipCount: Int = 0
    private var lastActiveTranslatorEngine: TranslatorEngine = .apple
    private var nemotronPreloadStartedAt: Date?
    private var nemotronBackgroundPreloadTask: Task<Void, Never>?
    private var nemotronBackgroundTimerTask: Task<Void, Never>?
    private var nemotronWaitContinuation: CheckedContinuation<Result<Void, Error>, Never>?
    private var nemotronLoadTimerTask: Task<Void, Never>?
    private var liveTask: Task<Void, Never>?
    private var feedTask: Task<Void, Never>?
    private var asrContinuation: AsyncStream<AudioFrame>.Continuation?
    private var timerTask: Task<Void, Never>?
    private var memoryTimerTask: Task<Void, Never>?
    private var askTask: Task<Void, Never>?
    private var textTranslateTask: Task<Void, Never>?
    private var textVoiceTask: Task<Void, Never>?
    private var textVoiceFeedTask: Task<Void, Never>?
    private var textVoiceASRContinuation: AsyncStream<AudioFrame>.Continuation?
    private var textVoiceCoordinator: TranslationCoordinator?
    private var textVoiceFinalLines = [String]()
    private var textVoiceFinalTranslations = [String]()
    private var textVoiceActiveEngine: TranslatorEngine = .apple
    private var assistantVoiceTask: Task<Void, Never>?
    private var assistantVoiceFeedTask: Task<Void, Never>?
    private var assistantVoiceASRContinuation: AsyncStream<AudioFrame>.Continuation?
    private var assistantVoicePrefixText = ""
    private var assistantVoiceFinalChunks = [String]()
    private var importTask: Task<Void, Never>?
    private var reTranscribeTask: Task<Void, Never>?
    private var nemotronDownloadTask: Task<Void, Never>?
    private var hyMTDownloadTask: Task<Void, Never>?
    private var modelStateRefreshTask: Task<Void, Never>?
    private var recordsRefreshTask: Task<Void, Never>?
    private var coordinator: TranslationCoordinator?
    private var wavWriter: WAVTrackWriter?

    public var lang: AppLanguage { settings.resolvedLanguage }
    public var shouldPreventScreenSleep: Bool {
        (isRecording || isTextVoiceRecording || isAssistantVoiceRecording || isImporting || isReTranscribing) && settings.keepScreenAwakeDuringSession
    }

    public var orderedInstalledLocalModels: [LocalAIModelID] {
        LocalAIModelID.allCases.filter { installedLocalModels.contains($0) }
    }

    public var resolvedLocalTranslationModel: LocalAIModelID {
        if installedLocalModels.contains(settings.localTranslationModel) || hyMT.isInstalled(settings.localTranslationModel) {
            return settings.localTranslationModel
        }
        return orderedInstalledLocalModels.first ?? hyMT.installedModels.first ?? settings.localTranslationModel
    }

    /// True whenever live transcription is actively using Local AI translation.
    /// During this window, AI Assistant's local model is automatically locked to the translating local model.
    public var isLiveLocalTranslationLockActive: Bool {
        isRecording && settings.translatorEngine == .hyMT
    }

    public var effectiveLocalQAModel: LocalAIModelID {
        if isLiveLocalTranslationLockActive {
            return resolvedLocalTranslationModel
        }
        if installedLocalModels.contains(settings.localQAModel) || hyMT.isInstalled(settings.localQAModel) {
            return settings.localQAModel
        }
        return orderedInstalledLocalModels.first ?? hyMT.installedModels.first ?? settings.localQAModel
    }

    /// Loading card while a recording waits for its speech model (Nemotron or a non-streaming model).
    public var speechLoadingCardState: ModelLoadState? {
        if let nemotronLoadState { return nemotronLoadState }
        guard settings.asrEngine.isNonStreaming, isRecording || isStartingOrStopping || isTextVoiceRecording
                || isAssistantVoiceRecording else { return nil }
        return nonStreamingLoadState
    }

    public var isASRReadyForInstantStart: Bool {
        switch settings.asrEngine {
        case .apple: return true
        case .nemotron: return nemotronLoaded
        default: return status(of: settings.asrEngine).loaded
        }
    }

    /// True ONLY when the currently active AI Q&A model supports image vision inputs
    /// (Qwen3.5-2B / Qwen3.5-0.8B with companion mmproj installed, OR a vision-capable online model).
    public var activeQAModelSupportsVision: Bool {
        if isUsingAppleIntelligenceForQA {
            return AppleIntelligenceEngine.supportsImages
        }
        if isUsingLocalAIForQA {
            return installedLocalVisionModels.contains(effectiveLocalQAModel)
        }
        guard let profile = settings.activeLLMProfile else { return false }
        return LLMModelCapabilities.supportsVision(provider: profile.provider, model: profile.model)
    }

    public func pushLiveActivityUpdate() {
        guard let callback = onLiveActivityUpdate else { return }
        guard isRecording else {
            callback(false, "", "", false, "", false, liveSessionStartedAt)
            return
        }
        let isTranslating = settings.translatorEngine != .off
        // In the background iOS budgets Live Activity updates (it silently drops them past the budget): show
        // finished sentences only there, so each update carries a whole sentence and there are far fewer.
        let finalsOnly = isInBackground
        let latestTrans = (livePartialTranslation?.text.clean ?? "").isEmpty || (finalsOnly && !translations.isEmpty)
            ? (translations.last?.text.clean ?? "")
            : (livePartialTranslation?.text.clean ?? "")
        let latestOrig = (livePartialLine?.text.clean ?? "").isEmpty || (finalsOnly && !lines.isEmpty)
            ? (lines.last?.text.clean ?? "")
            : (livePartialLine?.text.clean ?? "")

        let primaryText: String
        let secondaryText: String
        if isTranslating {
            primaryText = !latestTrans.isEmpty ? latestTrans : latestOrig
            secondaryText = latestOrig
        } else {
            primaryText = latestOrig
            secondaryText = ""
        }

        if liveRecognitionPaused, let chosen = liveSnapshot?.asrEngine {
            callback(true,
                     trf("{0} 不支持后台运行", en: "{0} can't run in the background", chosen.title(in: lang)),
                     tr("录音继续 · 回到前台后继续转录", en: "Still recording · transcription resumes when you return"),
                     false, chosen.title(in: lang), false, liveSessionStartedAt)
            return
        }

        let badge: String
        if !isTranslating {
            badge = settings.asrEngine == .apple ? "Apple" : (settings.asrEngine == .nemotron ? "Nemotron" : settings.asrEngine.title(in: lang))
        } else if isBackgroundAppleTranslationActive || settings.translatorEngine == .apple {
            badge = "Apple"
        } else {
            badge = "AI"
        }

        callback(
            true,
            primaryText,
            secondaryText,
            isTranslating,
            badge,
            isBackgroundAppleTranslationActive,
            liveSessionStartedAt
        )
    }

    public init(
        store: TranslateStore = .shared,
        hyMT: HyMTLocalEngine = .shared,
        nemotron: NemotronASREngine = .shared,
        appleTranslation: AppleTranslationEngine = .shared,
        isScreenshotDemoMode: Bool = false
    ) {
        // Loads the app didn't survive last time (killed meanwhile, e.g. out of memory) count as failures.
        ModelLoadFailures.recoverInterruptedLoads()
        self.store = store
        self.hyMT = hyMT
        self.nemotron = nemotron
        self.appleTranslation = appleTranslation
        self.isScreenshotDemoMode = isScreenshotDemoMode
        self.settings = isScreenshotDemoMode ? Settings() : ((try? store.loadSettings()) ?? Settings())
        if self.settings.translatorEngine != .off {
            self.lastActiveTranslatorEngine = self.settings.translatorEngine
        }
        L10n.current = self.settings.resolvedLanguage
        ModelLoadFailures.onBlocked = { [weak self] message in self?.modelLoadBlockedAlert = message }
        PerfLog.shared.enabled = self.settings.savePerfRecords
        PerfLog.shared.retentionDays = self.settings.perfRetentionDays

        if !isScreenshotDemoMode {
            Task {
                await appleTranslation.attachHostBridge(appleTranslationBridge)
            }
            Task { await self.refreshHybridAvailability() }
            let storeRef = self.store
            Task { [weak self] in
                let history = await Task.detached(priority: .userInitiated) {
                    storeRef.loadTextHistory()
                }.value
                guard let self, self.textHistory.isEmpty else { return }
                self.textHistory = history
            }
            refreshModelStates()
            refreshRecords()
            startMemoryMonitor()
        }
    }

    public func toggleTranslationEnabled() {
        if settings.translatorEngine != .off {
            lastActiveTranslatorEngine = settings.translatorEngine
            settings.translatorEngine = .off
        } else {
            let preferred: TranslatorEngine
            if lastActiveTranslatorEngine != .off {
                preferred = lastActiveTranslatorEngine
            } else {
                preferred = hyMTInstalled ? .hyMT : .apple
            }
            if preferred == .hyMT && !hyMT.isInstalled {
                settings.translatorEngine = .apple
            } else {
                settings.translatorEngine = preferred
            }
        }
    }

    public func dismissAILagCheckPrompt(enableCommittedOnly: Bool) {
        UserDefaults.standard.set(true, forKey: Self.aiLagCheckPromptShownKey)
        if enableCommittedOnly {
            settings.aiTranslateCommittedOnly = true
        }
        showAILagCheckPrompt = false
    }

    // MARK: - Apple Translation Missing Language Pack Recovery

    /// Presents Apple's download sheet for a specific language pair (used by settings screens).
    public func downloadAppleTranslationPack(source: String, target: String, completion: @escaping (Bool) -> Void) {
        guard !isDownloadingApplePack else { return }
        isDownloadingApplePack = true
        appleTranslationBridge.requestLanguagePackDownload(source: source, target: target) { [weak self] error in
            guard let self else { return }
            self.isDownloadingApplePack = false
            if error == nil {
                self.missingAppleLanguagePack = nil
                Task { await self.appleTranslation.clearCache() }
            }
            completion(error == nil)
        }
    }

    /// Clears a stuck Apple pack download (see `AppleTranslationHostBridge.cancelPendingDownload`).
    public func cancelAppleTranslationPackDownload() {
        appleTranslationBridge.cancelPendingDownload()
        isDownloadingApplePack = false
    }

    public func requestAppleLanguagePackDownload(retranslateTextAfter: Bool = false) {
        guard let pack = missingAppleLanguagePack, !isDownloadingApplePack else { return }
        isDownloadingApplePack = true
        appleTranslationBridge.requestLanguagePackDownload(
            source: pack.sourceCode,
            target: pack.targetCode
        ) { [weak self] error in
            guard let self else { return }
            self.isDownloadingApplePack = false
            if let error {
                if !(error is CancellationError) && (error as NSError).code != NSUserCancelledError {
                    self.noticeMessage = error.localizedDescription
                }
            } else {
                self.missingAppleLanguagePack = nil
                Task {
                    await self.appleTranslation.clearCache()
                    if retranslateTextAfter && !self.textInput.clean.isEmpty {
                        self.translateTextNow(engineOverride: .apple)
                    }
                }
            }
        }
    }

    // MARK: - Lifecycle (iOS Background Safety, Apple Translation Fallback & Memory Guard)

    public func handleDidEnterBackground() {
        isInBackground = true
        if isRecording, let active = activeLiveASREngine, active.usesGPU {
            // iOS refuses GPU work in the background: Apple Speech (or a loaded engine) takes over, else pause.
            suspendGPURecognizerForBackground()
        }
        if isRecording {
            // Keep live audio capture & ASR running in background!
            // If using Local Metal AI translation, unload GPU weights immediately and seamlessly
            // switch live translation to Apple Translation so Dynamic Island keeps showing live translations!
            if settings.translatorEngine == .hyMT {
                isBackgroundAppleTranslationActive = true
                coordinator?.updateSettings(liveCoordinatorSettings())
                Task {
                    await hyMT.setBackgrounded(true, unloadImmediately: true)
                    await refreshLoadedFlags()
                }
            } else if hyMTLoaded {
                Task {
                    await hyMT.setBackgrounded(true, unloadImmediately: true)
                    await refreshLoadedFlags()
                }
            }
            pushLiveActivityUpdate()
            return
        }

        let usesMetalHyMT = settings.translatorEngine == .hyMT || hyMTLoaded
        guard usesMetalHyMT else { return }
        if settings.autoUnloadHyMTInBackground {
            if isTextTranslating {
                textTranslateTask?.cancel()
            }
            Task {
                await hyMT.setBackgrounded(true, unloadImmediately: true)
                await refreshLoadedFlags()
            }
        } else {
            Task { await hyMT.setBackgrounded(true, unloadImmediately: false) }
        }
    }

    public func handleDidBecomeActive() {
        isInBackground = false
        if isRecording, !criticalAppleASRActive, let chosen = liveSnapshot?.asrEngine, chosen.usesGPU,
           activeLiveASREngine != chosen, let snapshot = liveSnapshot {
            if pendingLiveInput != nil && activeLiveASREngine == nil {
                // Paused in the background: the GPU model catches up on the buffered audio.
                runLiveASR(chosen, snapshot: snapshot)
                coordinator?.updateSettings(liveCoordinatorSettings())
            } else {
                swapLiveASR(to: chosen)
            }
            noticeMessage = nil
        }
        if isRecording && settings.audioSource == .systemAudio {
            systemAudio?.ensureActiveIfCapturing()
        }
        let restoreLocalAI = isRecording && isBackgroundAppleTranslationActive
        isBackgroundAppleTranslationActive = false

        Task {
            await hyMT.setBackgrounded(false, unloadImmediately: false)
            if restoreLocalAI && settings.translatorEngine == .hyMT {
                let targetModel = resolvedLocalTranslationModel
                try? await hyMT.ensureLoaded(targetModel)
                coordinator?.updateSettings(settings)
            } else if isRecording {
                coordinator?.resumeFromForeground()
            }
            await refreshLoadedFlags()
            if settings.asrEngine == .nemotron && nemotronInstalled && !nemotronLoaded {
                startNemotronBackgroundPreloadIfNeeded()
            }
            startNonStreamingPreloadIfNeeded()
            if isRecording {
                pushLiveActivityUpdate()
            } else {
                refreshModelStates()
            }
        }
        refreshMemory()
    }

    public func reconnectSystemAudioBroadcast() {
        systemAudio?.ensureActiveIfCapturing()
        systemAudio?.triggerBroadcastPickerImmediately()
    }

    public func handleMemoryWarning() {
        refreshMemory()
        Task {
            if !isRecording && !isTextVoiceRecording && !isAssistantVoiceRecording {
                await hyMT.unload()
                cancelNemotronBackgroundPreload()
                await nemotron.release()
            } else if settings.translatorEngine != .hyMT {
                await hyMT.unload()
            } else if settings.asrEngine != .nemotron {
                cancelNemotronBackgroundPreload()
                await nemotron.release()
            }
            await refreshLoadedFlags()
            refreshMemory()
        }
        if memory.pressure == .critical {
            noticeMessage = tr(
                "系统内存紧张，已自动释放闲置本地模型以防止闪退。",
                en: "System memory is low; idle local models were unloaded to keep the app running.",
                in: lang)
        }
    }

    public func refreshMemory() {
        memory = MemoryGuard.snapshot()
    }

    private func refreshLoadedFlags() async {
        loadedLocalModel = await hyMT.loadedModelID
        hyMTLoaded = loadedLocalModel != nil
        nemotronLoaded = await nemotron.isLoaded
        for engine in ASREngine.nonStreamingCases {
            guard let model = engine.nonStreamingModel else { continue }
            let loaded = await model.isLoaded
            if nonStreamingStatus[engine]?.loaded != loaded { nonStreamingStatus[engine, default: .init()].loaded = loaded }
        }
        if nemotronLoaded {
            isNemotronPreloading = false
            nemotronPreloadStartedAt = nil
            backgroundNemotronLoadState = nil
            nemotronBackgroundTimerTask?.cancel()
            nemotronBackgroundTimerTask = nil
        }
    }

    private func startMemoryMonitor() {
        memoryTimerTask?.cancel()
        memoryTimerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                guard let self else { break }
                self.memory = MemoryGuard.snapshot()
                self.loadedLocalModel = await self.hyMT.loadedModelID
                self.hyMTLoaded = self.loadedLocalModel != nil
                self.nemotronLoaded = await self.nemotron.isLoaded
            }
        }
    }

    // MARK: - Nemotron Background Auto-Preload

    public var nemotronEstimatedLoadSeconds: Double {
        ModelLoadTimes.estimate(id: "nemotron-3.5-coreml", firstCompile: false,
                                fallback: UserDefaults.standard.object(forKey: Self.nemotronLoadDurationKey) as? Double)
    }

    public func startNemotronBackgroundPreloadIfNeeded() {
        guard !isScreenshotDemoMode else { return }
        guard settings.asrEngine == .nemotron else { return }
        guard nemotron.isInstalled else {
            nemotronLoaded = false
            isNemotronPreloading = false
            backgroundNemotronLoadState = nil
            nemotronBackgroundTimerTask?.cancel()
            nemotronBackgroundTimerTask = nil
            return
        }
        guard !nemotronLoaded, nemotronBackgroundPreloadTask == nil else { return }

        isNemotronPreloading = true
        let engine = nemotron
        // Shared load module: remembered estimate (normal vs first compile), live timer, first-compile card.
        nemotronBackgroundPreloadTask = Task { [weak self] in
            do {
                try await ModelLoadRun.perform(
                    id: "nemotron-3.5-coreml", name: "Nemotron 3.5", compileKind: "coreml.nemotron-3.5",
                    update: { [weak self] state in self?.backgroundNemotronLoadState = state }
                ) {
                    _ = try await engine.preload()
                }
                guard let self else { return }
                self.nemotronLoaded = true
            } catch {
                guard let self else { return }
                self.nemotronLoaded = await engine.isLoaded
            }
            guard let self else { return }
            self.isNemotronPreloading = false
            self.nemotronPreloadStartedAt = nil
            self.backgroundNemotronLoadState = nil
            self.nemotronBackgroundPreloadTask = nil
        }
    }

    private func cancelNemotronBackgroundPreload() {
        nemotronBackgroundPreloadTask?.cancel()
        nemotronBackgroundPreloadTask = nil
        nemotronBackgroundTimerTask?.cancel()
        nemotronBackgroundTimerTask = nil
        isNemotronPreloading = false
        nemotronPreloadStartedAt = nil
        backgroundNemotronLoadState = nil
    }

    // MARK: - Live Microphone & System Audio Recording, Transcription & Translation

    public func toggleRecording() {
        Task {
            if isRecording {
                await stopRecording()
            } else {
                await startRecording()
            }
        }
    }

    /// Apple Speech (and hybrid mode) can't detect the language. Choosing "auto" with it switches to the
    /// downloaded model that detects it with the lightest system load; choosing it while "auto" is set picks
    /// the device's language.
    private func applyAutoLanguageRules(_ old: Settings) {
        let needsDetector = !settings.asrEngine.supportsAutoLanguage
        guard settings.speechLocale == "auto", needsDetector else { return }
        if settings.speechLocale != old.speechLocale, let engine = ASREngine.installedAutoLanguageEngines.first {
            settings.asrEngine = engine
            noticeMessage = trf("自动识别语言：已改用 {0}（已下载的模型中系统压力最小）。",
                                en: "Auto-detect: switched to {0} (the downloaded model with the lightest system load).",
                                engine.title(in: lang), in: lang)
        } else if settings.asrEngine != old.asrEngine || ASREngine.installedAutoLanguageEngines.isEmpty {
            settings.speechLocale = LanguageCatalog.deviceSpeechLocale
        }
    }

    /// Urgent 1-tap escape hatch when Nemotron is taking too long to load:
    /// aborts waiting for Nemotron immediately, switches ASR to Apple Speech, and starts live recording right away!
    public func switchToAppleSpeechImmediately() {
        if settings.asrEngine.isNonStreaming {
            // Still loading a whole-utterance model while recording: restart with Apple Speech.
            Task {
                let wasRecording = isRecording
                if wasRecording { await stopRecording() }
                settings.asrEngine = .apple
                if settings.speechLocale == "auto" { settings.speechLocale = LanguageCatalog.deviceSpeechLocale }
                if wasRecording { await startRecording() }
            }
            return
        }
        cancelNemotronBackgroundPreload()
        guard nemotronLoadState != nil || isStartingOrStopping else {
            settings.asrEngine = .apple
            return
        }
        startGeneration += 1
        nemotronLoadTimerTask?.cancel()
        nemotronLoadTimerTask = nil
        nemotronLoadState = nil
        loadingStatus = nil
        if let cont = nemotronWaitContinuation {
            nemotronWaitContinuation = nil
            cont.resume(returning: .failure(CancellationError()))
        }
        cleanupFailedStart()
        isStartingOrStopping = false
        settings.asrEngine = .apple
        if settings.speechLocale == "auto" {
            settings.speechLocale = LanguageCatalog.deviceSpeechLocale
        }
        Task { @MainActor in
            await self.startRecording()
        }
    }

    public func startRecording() async {
        guard !isRecording, !isStartingOrStopping, !isImporting, !isReTranscribing else { return }
        if needsGPUStartConfirmation(.live) { return }
        if isTextVoiceRecording {
            await stopTextVoiceInput()
        }
        if isAssistantVoiceRecording {
            await stopAssistantVoiceInput()
        }
        let useSystemAudio = settings.audioSource == .systemAudio
        if useSystemAudio {
            guard systemAudio != nil else {
                noticeMessage = tr("当前设备不支持系统声音采集，请使用麦克风。", en: "System audio capture is unavailable on this device. Please use Microphone.", in: lang)
                return
            }
        } else if microphone == nil {
            noticeMessage = tr("麦克风模块未连接。", en: "Microphone capture is unavailable.", in: lang)
            return
        }

        if settings.speechLocale == "auto" && !settings.asrEngine.supportsAutoLanguage {
            // Apple Speech can't detect the language: the downloaded model that can, with the lightest load.
            guard let engine = ASREngine.installedAutoLanguageEngines.first else {
                noticeMessage = tr("自动识别语言需要先下载其他语音识别模型（Nemotron 3.5 或 Transcribe 2.0）。", en: "Auto-detect needs another speech model first (Nemotron 3.5 or Transcribe 2.0).", in: lang)
                return
            }
            settings.asrEngine = engine
        }
        if settings.asrEngine == .nemotron && ModelLoadFailures.isBlocked(Self.loadKey(.nemotron)) {
            modelLoadBlockedAlert = ModelLoadFailures.message("Nemotron 3.5")
            return
        }
        if settings.asrEngine == .nemotron && !nemotron.isInstalled {
            noticeMessage = tr("请先在「设置」中下载 Nemotron 3.5 模型，或切换为 Apple 语音。", en: "Download Nemotron 3.5 in Settings first, or switch to Apple Speech.", in: lang)
            return
        }
        if let problem = nonStreamingStartProblem(settings.asrEngine, locale: settings.speechLocale) {
            noticeMessage = problem
            return
        }
        if settings.asrEngine == .apple {
            // Never start (and silently download for minutes) without the on-device speech pack.
            switch await AppleSpeechASR.packState(for: settings.speechLocale) {
            case .installed:
                break
            case .downloadable:
                noticeMessage = tr("该语言的 Apple 语音识别包还没有下载。请在「语音识别设置」中下载后再开始。", en: "The Apple Speech pack for this language isn't downloaded yet. Download it in Speech Settings, then start again.", in: lang)
                return
            case .unsupported:
                noticeMessage = tr("Apple 语音不支持这种语言的设备端识别，请换一种语言或使用 Nemotron。", en: "Apple Speech can't recognize this language on-device. Pick another language or use Nemotron.", in: lang)
                return
            }
        }
        if settings.translatorEngine == .hyMT && !hyMT.isInstalled {
            noticeMessage = tr("请先在「设置 → 本地模型」下载本地 AI 翻译模型，或切换为 Apple 翻译 / 在线 AI。", en: "Download the local AI translation model in Settings first, or switch to Apple Translate / Online AI.", in: lang)
            return
        }
        if settings.translatorEngine == .appleIntelligence {
            let status = AppleIntelligenceEngine.status
            guard status.isAvailable else {
                noticeMessage = status.message(in: lang)
                return
            }
            guard AppleIntelligenceEngine.supports(languageCode: settings.targetLanguage) else {
                noticeMessage = trf("{0} 不支持当前的目标语言，请改用其他翻译方式。", en: "{0} doesn\'t support this target language. Choose another translator.", AppleIntelligenceEngine.name(in: lang), in: lang)
                return
            }
        }
        if settings.translatorEngine == .openAICompatible && settings.onlineTranslator.model.clean.isEmpty {
            noticeMessage = tr("请先在「设置 → AI 联网 / 局域网翻译」配置并验证模型。", en: "Configure and verify a model in Settings → Online / LAN AI Translation first.", in: lang)
            return
        }

        startGeneration += 1
        let myGen = startGeneration
        isStartingOrStopping = true
        defer {
            if myGen == startGeneration {
                isStartingOrStopping = false
                loadingStatus = nil
                nemotronLoadState = nil
                nemotronLoadTimerTask?.cancel()
                nemotronLoadTimerTask = nil
            }
        }

        noticeMessage = nil
        missingAppleLanguagePack = nil
        nemotronNoSpeechLanguageWarning = nil
        hasShownNemotronNoSpeechThisSession = false
        appleTranslationFirstSuccessAt = nil
        appleMissingPackSlipCount = 0
        lines = []
        livePartialLine = nil
        translations = []
        livePartialTranslation = nil
        pendingUntranslatedText = ""
        replies = []
        meter.reset()

        var snapshot = settings
        // Hybrid mode runs only with a refiner that's installed and transcribes this language.
        snapshot.hybridSpeech = await hybridReady(snapshot)
        let record = Record(
            title: "",
            start: Date(),
            origin: .live,
            audioSource: snapshot.audioSource,
            asrEngine: snapshot.asrEngine,
            translatorEngine: snapshot.translatorEngine,
            targetLanguage: snapshot.targetLanguage,
            hasAudio: snapshot.saveLiveHistory && snapshot.saveLiveAudio
        )

        if snapshot.saveLiveHistory {
            do {
                try store.createRecord(record)
                if snapshot.saveLiveAudio {
                    wavWriter = try WAVTrackWriter(url: store.audioURL(for: record))
                }
            } catch {
                noticeMessage = error.localizedDescription
                return
            }
        }
        activeRecord = record

        // Serial local model loading with estimated-time memory & instant Apple Speech escape hatch!
        do {
            if snapshot.asrEngine == .nemotron {
                let alreadyLoaded = await nemotron.isLoaded
                if alreadyLoaded {
                    nemotronLoaded = true
                } else {
                    let estimated = nemotronEstimatedLoadSeconds
                    let loadStart = nemotronPreloadStartedAt ?? Date()
                    nemotronPreloadStartedAt = loadStart
                    let initialElapsed = max(0, Date().timeIntervalSince(loadStart))
                    nemotronLoadState = NemotronLoadState(startedAt: loadStart, elapsedSeconds: initialElapsed, estimatedSeconds: estimated)
                    loadingStatus = tr("正在加载 Nemotron 3.5 模型…", en: "Loading Nemotron 3.5 model...", in: lang)

                    nemotronLoadTimerTask?.cancel()
                    nemotronLoadTimerTask = Task { [weak self] in
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .milliseconds(200))
                            guard let self, self.nemotronLoadState != nil else { break }
                            self.nemotronLoadState?.elapsedSeconds = Date().timeIntervalSince(loadStart)
                        }
                    }

                    let loadResult: Result<Void, Error> = await withCheckedContinuation { cont in
                        self.nemotronWaitContinuation = cont
                        let engine = self.nemotron
                        Task {
                            do {
                                _ = try await engine.preload()
                                let actualDuration = Date().timeIntervalSince(loadStart)
                                ModelLoadTimes.record(id: "nemotron-3.5-coreml", seconds: actualDuration, firstCompile: false)
                                await MainActor.run {
                                    self.nemotronLoaded = true
                                    self.isNemotronPreloading = false
                                    self.nemotronPreloadStartedAt = nil
                                    if let pending = self.nemotronWaitContinuation {
                                        self.nemotronWaitContinuation = nil
                                        pending.resume(returning: .success(()))
                                    }
                                }
                            } catch {
                                await MainActor.run {
                                    if let pending = self.nemotronWaitContinuation {
                                        self.nemotronWaitContinuation = nil
                                        pending.resume(returning: .failure(error))
                                    }
                                }
                            }
                        }
                    }

                    nemotronLoadTimerTask?.cancel()
                    nemotronLoadTimerTask = nil
                    nemotronLoadState = nil

                    guard myGen == startGeneration else { return }
                    try loadResult.get()
                }
            } else {
                cancelNemotronBackgroundPreload()
                await nemotron.release()
                nemotronLoaded = false
            }

            guard myGen == startGeneration else { return }
            if snapshot.translatorEngine == .hyMT {
                let targetModel = resolvedLocalTranslationModel
                loadingStatus = trf("正在加载 {0}…", en: "Loading {0}...", targetModel.displayName, in: lang)
                try await hyMT.ensureLoaded(targetModel)
                loadedLocalModel = targetModel
                hyMTLoaded = true
            } else {
                await hyMT.unload()
                loadedLocalModel = nil
                hyMTLoaded = false
            }
            guard myGen == startGeneration else { return }
            loadingStatus = nil
        } catch is CancellationError {
            return
        } catch {
            guard myGen == startGeneration else { return }
            loadingStatus = nil
            cleanupFailedStart()
            noticeMessage = error.localizedDescription
            return
        }

        let audioStream: AsyncStream<AudioFrame>
        do {
            if useSystemAudio, let systemAudio {
                waitingForBroadcastExtension = !systemAudio.supportsNativeInProcessPicker
                audioStream = try await systemAudio.startSystemAudioCapture(
                    onLevel: { [weak self] level in self?.meter.updateLevel(level) },
                    onStateChanged: { [weak self] receiving in
                        self?.waitingForBroadcastExtension = !receiving
                    }
                )
            } else if let microphone {
                waitingForBroadcastExtension = false
                audioStream = try await microphone.startCapture(
                    enableVoiceProcessing: snapshot.enableVoiceProcessing,
                    onLevel: { [weak self] level in self?.meter.updateLevel(level) },
                    onIsolationChanged: { [weak self] state in self?.micIsolation = state }
                )
                micIsolation = microphone.isolationState
            } else {
                throw Failure("Audio input unavailable.")
            }
        } catch is CancellationError {
            waitingForBroadcastExtension = false
            cleanupFailedStart()
            return
        } catch {
            waitingForBroadcastExtension = false
            cleanupFailedStart()
            noticeMessage = error.localizedDescription
            return
        }

        guard myGen == startGeneration else {
            microphone?.stopCapture()
            systemAudio?.stopSystemAudioCapture()
            return
        }

        isRecording = true
        isBackgroundAppleTranslationActive = false
        let startTime = Date()
        liveSessionStartedAt = startTime
        pushLiveActivityUpdate()
        var lastTick = startTime
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, self.isRecording else { break }
                let now = Date()
                let dt = now.timeIntervalSince(lastTick)
                lastTick = now
                self.meter.elapsedSeconds = now.timeIntervalSince(startTime)

                let isLiveAI = self.settings.translatorEngine == .hyMT
                    || self.settings.translatorEngine == .openAICompatible
                if isLiveAI
                    && !self.settings.aiTranslateCommittedOnly
                    && !self.showAILagCheckPrompt
                    && !UserDefaults.standard.bool(forKey: Self.aiLagCheckPromptShownKey)
                {
                    self.aiLiveActiveSeconds += dt
                    if self.aiLiveActiveSeconds >= 60.0 {
                        UserDefaults.standard.set(true, forKey: Self.aiLagCheckPromptShownKey)
                        self.showAILagCheckPrompt = true
                    }
                }

                if !self.hasShownNemotronNoSpeechThisSession
                    && self.settings.asrEngine == .nemotron
                    && self.settings.speechLocale != "auto"
                    && self.elapsedSeconds >= 10.0
                    && self.lines.isEmpty
                    && self.livePartialLine == nil
                {
                    self.hasShownNemotronNoSpeechThisSession = true
                    self.nemotronNoSpeechLanguageWarning = LanguageCatalog.speechTitle(self.settings.speechLocale, in: self.lang)
                }
            }
        }

        let coord = makeTranslationCoordinator(snapshot: snapshot, saveRecord: snapshot.saveLiveHistory ? record : nil)
        coordinator = coord

        let writer = wavWriter
        liveSnapshot = snapshot
        observeThermalState()
        let ft = Task { [weak self] in
            for await frame in audioStream {
                if Task.isCancelled { break }
                try? writer?.append(frame.data)
                // Always the current recognizer's input: the engine can be swapped mid-recording.
                self?.asrContinuation?.yield(frame)
            }
            self?.asrContinuation?.finish()
        }
        self.feedTask = ft
        startLiveASR(snapshot.asrEngine, snapshot: snapshot)
        PerfLog.shared.beginTranscription(.liveTranscription, model: snapshot.liveEngineTitle(in: lang),
                                          context: perfContext(snapshot, translate: true))
        handleThermalChange()     // already critically hot at the start
    }

    // MARK: Live recognizer (swappable)

    /// Settings of the running live session; `activeLiveASREngine` may differ from its `asrEngine` while a
    /// GPU model is swapped for a background-capable one.
    private var liveSnapshot: Settings?
    private var activeLiveASREngine: ASREngine?
    private var liveASRGeneration = 0

    /// Input of the next recognizer: frames buffer here until a recognizer consumes them.
    private var pendingLiveInput: AsyncStream<AudioFrame>?
    /// Recording continues with no recognizer (background, nothing can run there); the buffered audio is
    /// transcribed when the app returns.
    @Published public private(set) var liveRecognitionPaused = false

    private func makeLiveInput() -> AsyncStream<AudioFrame> {
        let (frames, continuation) = AsyncStream<AudioFrame>.makeStream()
        asrContinuation = continuation
        pendingLiveInput = frames
        return frames
    }

    /// Starts the live recognizer for `engine` on a fresh input stream (frames arriving meanwhile are buffered).
    private func startLiveASR(_ engine: ASREngine, snapshot: Settings) {
        _ = makeLiveInput()
        runLiveASR(engine, snapshot: snapshot)
    }

    /// Runs `engine` on the pending input (with everything buffered in it so far).
    private func runLiveASR(_ engine: ASREngine, snapshot: Settings) {
        guard let asrFrames = pendingLiveInput, let continuation = asrContinuation else { return }
        pendingLiveInput = nil
        liveRecognitionPaused = false
        activeLiveASREngine = engine
        liveHybridRefiner = engine.isHybridRefiner && snapshot.hybridSpeech ? engine : nil
        liveASRGeneration += 1
        let generation = liveASRGeneration
        var snapshot = snapshot
        snapshot.asrEngine = engine
        liveTask = Task { [weak self] in
            defer { continuation.finish() }
            guard let self else { return }
            let emit: TranscriptEmit = { text, time, isFinal in
                await self.handleLiveTranscript(text: text, time: time, isFinal: isFinal)
            }
            do {
                switch snapshot.asrEngine {
                case .apple:
                    try await AppleSpeechASR.run(frames: asrFrames, localeCode: snapshot.speechLocale, emit: emit)
                case .nemotron:
                    try await self.nemotron.run(
                        frames: asrFrames,
                        language: snapshot.speechLocale,
                        idleFinalizeSeconds: snapshot.clampedNemotronIdleSeconds,
                        emit: emit
                    )
                default:
                    guard let model = snapshot.asrEngine.nonStreamingModel else { break }
                    if let refiner = self.liveHybridRefiner {
                        // Hybrid: Apple Speech live; the model (loading meanwhile) re-transcribes each sentence.
                        try await self.runHybrid(frames: asrFrames, snapshot: snapshot, refiner: refiner, emit: emit)
                        break
                    }
                    try await self.loadNonStreamingModel(snapshot.asrEngine)
                    try await model.run(
                        frames: asrFrames,
                        language: snapshot.speechLocale,
                        profile: model.liveProfile(useVAD: snapshot.nonStreamingVAD,
                                                   segmentSeconds: snapshot.nonStreamingSegmentSeconds,
                                                   adaptive: snapshot.adaptivePerformance,
                                                   forceWhenCritical: snapshot.forceEaseOffWhenCritical),
                        warn: { [weak self] message in await MainActor.run { self?.noticeMessage = message } },
                        commit: { [weak self] end, sentence in
                            await MainActor.run { self?.lastSegmentCommit = (end, sentence) }
                        },
                        speech: { [weak self] time in await MainActor.run { self?.speechResumedAt = time } },
                        clean: snapshot.cleanTranscript && snapshot.asrEngine.supportsCleanTranscript,
                        emit: emit
                    )
                }
            } catch is CancellationError {
                // Normal stop, or swapped for another engine
            } catch {
                if self.liveASRGeneration == generation { self.noticeMessage = error.localizedDescription }
            }
            // A recognizer that ends on its own (error) stops the audio feed, as before; a swapped one doesn't.
            if self.liveASRGeneration == generation { self.feedTask?.cancel() }
        }
    }

    // MARK: Hybrid mode (Apple Speech live + whole-utterance refining)

    /// Hybrid mode can be offered for the selected model and language: it's hybrid-capable and Apple Speech's
    /// on-device pack for the language is installed. Refreshed when either changes.
    @Published public private(set) var hybridAvailable = false

    public func refreshHybridAvailability() async {
        let engine = settings.asrEngine, locale = settings.speechLocale
        var available = false
        if engine.isHybridRefiner, locale != "auto", case .installed = await AppleSpeechASR.packState(for: locale) {
            available = true
        }
        if settings.asrEngine == engine, settings.speechLocale == locale, hybridAvailable != available {
            hybridAvailable = available
        }
    }

    /// The refiner of the running hybrid recognizer (nil: not in hybrid mode).
    private var liveHybridRefiner: ASREngine?

    /// Hybrid mode can run with these settings: on for a hybrid-capable model, a concrete language, and Apple
    /// Speech's on-device pack for it installed (else the model runs alone).
    private func hybridReady(_ s: Settings) async -> Bool {
        guard s.hybridEnabled, s.speechLocale != "auto" else { return false }
        if case .installed = await AppleSpeechASR.packState(for: s.speechLocale) { return true }
        return false
    }

    /// Re-transcribing is skipped (Apple's text stays) for a GPU refiner in the background (no GPU work
    /// there) and at critical heat when the device eases off or falls back to Apple.
    private func hybridMayRefine(_ refiner: ASREngine) -> Bool {
        if refiner.usesGPU && isInBackground { return false }
        if ThermalPolicy.isCritical && (settings.forceEaseOffWhenCritical || settings.appleFallbackWhenCritical) { return false }
        return true
    }

    private func runHybrid(frames: AsyncStream<AudioFrame>, snapshot: Settings, refiner: ASREngine,
                           emit: @escaping TranscriptEmit) async throws {
        guard let model = refiner.nonStreamingModel else {
            return try await AppleSpeechASR.run(frames: frames, localeCode: snapshot.speechLocale, emit: emit)
        }
        // Load the refiner meanwhile; until it's ready, sentences keep Apple's text.
        startNonStreamingPreloadIfNeeded()
        let language = snapshot.speechLocale.baseLanguage.lowercased()
        let name = refiner.title(in: lang)
        let clean = snapshot.cleanTranscript && refiner.supportsCleanTranscript
        try await HybridSpeech.run(
            frames: frames,
            localeCode: snapshot.speechLocale,
            refine: { [weak self] samples in
                guard let self, await self.hybridMayRefine(refiner), await model.isLoaded else { return nil }
                let began = Date()
                guard let result = try? await model.transcribe(samples: samples, language: language, clean: clean) else { return nil }
                PerfCounters.shared.addPass(Date().timeIntervalSince(began), audioSeconds: Double(samples.count) / 16000)
                #if DEBUG
                print(String(format: "HYBRID_REFINE %@ audio=%.2fs took=%.0fms text=%@", name,
                             Double(samples.count) / 16000, Date().timeIntervalSince(began) * 1000, result.text))
                #endif
                return result.text
            },
            emit: emit,
            commit: { [weak self] end, sentence in
                await MainActor.run { self?.lastSegmentCommit = (end, sentence) }
            }
        )
    }

    /// The engine that takes over while a GPU speech model can't run (app in the background), for every GPU
    /// speech model: Apple Speech (nothing to load) when the advanced setting allows it and its on-device pack
    /// for the language is installed; otherwise nil: recognition pauses and the GPU model catches up on return.
    private func backgroundTakeover(for locale: String) async -> ASREngine? {
        guard settings.gpuSpeechBackgroundAppleTakeover, locale != "auto" else { return nil }
        if case .installed = await AppleSpeechASR.packState(for: locale) { return .apple }
        return nil
    }

    /// App went to the background while a GPU model was transcribing: stop it at once (no GPU work in the
    /// background), keep what it recognized, buffer the audio, then hand over to `backgroundTakeover`.
    private func suspendGPURecognizerForBackground() {
        guard isRecording, let snapshot = liveSnapshot, let gpuEngine = activeLiveASREngine, gpuEngine.usesGPU else { return }
        liveASRGeneration += 1
        liveTask?.cancel()
        asrContinuation?.finish()
        commitOpenLiveLine()
        _ = makeLiveInput()                // audio keeps recording into this buffer
        PerfLog.shared.noteEvent("进入后台：停止 \(gpuEngine.title(in: lang))")
        activeLiveASREngine = nil
        liveHybridRefiner = nil
        liveRecognitionPaused = true
        let generation = liveASRGeneration
        let name = gpuEngine.title(in: lang)
        Task { [weak self] in
            guard let self else { return }
            let takeover = await self.backgroundTakeover(for: snapshot.speechLocale)
            guard self.isRecording, self.isInBackground, self.liveASRGeneration == generation,
                  self.pendingLiveInput != nil else { return }
            PerfLog.shared.noteEvent(takeover.map { "后台由 \($0.title(in: self.lang)) 接手" } ?? "后台暂停识别，回到前台补录")
            if let takeover {
                self.runLiveASR(takeover, snapshot: snapshot)
                self.coordinator?.updateSettings(self.liveCoordinatorSettings())
                self.noticeMessage = trf("{0} 使用 GPU，后台无法运行，已临时改用 {1} 继续转录，回到前台后自动恢复。",
                                         en: "{0} uses the GPU and can't run in the background: continuing with {1}, restored when you return.",
                                         name, takeover.title(in: self.lang), in: self.lang)
            } else {
                self.noticeMessage = trf("{0} 不支持后台运行：录音继续，回到前台后自动补上转录。",
                                         en: "{0} can't run in the background: recording continues and is transcribed when you return.",
                                         name, in: self.lang)
            }
            self.pushLiveActivityUpdate()
        }
    }

    /// Commits the open live line (held or partial) as a final line.
    private func commitOpenLiveLine() {
        heldFinalFlushTask?.cancel()
        heldFinalFlushTask = nil
        heldNonStreamingFinal = nil
        heldIsProvisionalSentence = false
        if let partial = livePartialLine {
            livePartialLine = nil
            commitFinalTranscript(Line(id: partial.id, time: partial.time, text: partial.text, partial: false,
                                       createdAt: partial.createdAt ?? Date()))
        }
    }

    /// Swaps the live recognizer without stopping the recording. The old recognizer is cancelled at once (a GPU
    /// model can't decode in the background); what it had recognized of the open sentence is kept as a line.
    private func swapLiveASR(to engine: ASREngine) {
        guard isRecording, let snapshot = liveSnapshot, engine != activeLiveASREngine else { return }
        let oldEngine = activeLiveASREngine
        let oldTask = liveTask
        liveASRGeneration += 1        // the old task's ending must not stop the feed or post its errors
        asrContinuation?.finish()
        // A recognizer that can still run here (not a GPU model going to the background) first transcribes the
        // audio it already has (up to 10 s); new audio waits in the next recognizer's buffer meanwhile.
        if let oldEngine, !(oldEngine.usesGPU && isInBackground), let oldTask {
            let nextGeneration = liveASRGeneration
            Task { [weak self] in
                let finished = await withTaskGroup(of: Bool.self) { group in
                    group.addTask { await oldTask.value; return true }
                    group.addTask { try? await Task.sleep(for: .seconds(10)); return false }
                    let first = await group.next() ?? false
                    group.cancelAll()
                    return first
                }
                if !finished { oldTask.cancel() }
                guard let self, self.isRecording, self.liveASRGeneration == nextGeneration else { return }
                self.finishSwap(to: engine, snapshot: snapshot)
            }
            return
        }
        oldTask?.cancel()
        finishSwap(to: engine, snapshot: snapshot)
    }

    private func finishSwap(to engine: ASREngine, snapshot: Settings) {
        PerfLog.shared.noteEvent("切换识别引擎为 \(engine.title(in: lang))")
        commitOpenLiveLine()
        startLiveASR(engine, snapshot: snapshot)
        coordinator?.updateSettings(liveCoordinatorSettings())
        pushLiveActivityUpdate()
    }

    // MARK: Critical heat: Apple Speech / Apple Translate

    /// Live recognition / translation moved to Apple while the device is critically hot.
    @Published public private(set) var criticalAppleASRActive = false
    @Published public private(set) var criticalAppleTranslationActive = false
    private var thermalObserver: NSObjectProtocol?

    private func observeThermalState() {
        guard thermalObserver == nil else { return }
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleThermalChange() }
        }
    }

    /// Critical → switch to Apple where available; back to fair or cooler → restore (with notices).
    func handleThermalChange() {
        guard isRecording, let snapshot = liveSnapshot else { return }
        let state = ProcessInfo.processInfo.thermalState
        if state == .critical && settings.appleFallbackWhenCritical {
            guard !criticalAppleASRActive && !criticalAppleTranslationActive else { return }
            let locale = snapshot.speechLocale
            let source = locale == "auto" ? settings.appleSourceLanguage : locale
            let target = settings.targetLanguage
            let onDeviceAI = [.hyMT, .appleIntelligence].contains(settings.translatorEngine)
            Task { [weak self] in
                guard let self else { return }
                var speech = false, translation = false
                if self.activeLiveASREngine != .apple, locale != "auto",
                   case .installed = await AppleSpeechASR.packState(for: locale) { speech = true }
                if onDeviceAI, case .installed = await AppleTranslationEngine.packState(source: source, target: target) {
                    translation = true
                }
                guard self.isRecording, ProcessInfo.processInfo.thermalState == .critical, speech || translation else { return }
                PerfLog.shared.noteEvent("严重过热：切换为 Apple" + (speech ? " 语音" : "") + (translation ? " 翻译" : ""))
                if speech {
                    self.criticalAppleASRActive = true
                    self.swapLiveASR(to: .apple)
                }
                if translation {
                    self.criticalAppleTranslationActive = true
                    self.coordinator?.updateSettings(self.liveCoordinatorSettings())
                }
                let what = speech && translation
                    ? tr("Apple 语音和 Apple 翻译", en: "Apple Speech and Apple Translate", in: self.lang)
                    : (speech ? tr("Apple 语音", en: "Apple Speech", in: self.lang) : tr("Apple 翻译", en: "Apple Translate", in: self.lang))
                self.noticeMessage = trf("设备严重过热，已临时切换为 {0}，降温后自动恢复。",
                                         en: "The device is critically hot: switched to {0} for now, restored when it cools down.",
                                         what, in: self.lang)
            }
        } else if state.rawValue <= ProcessInfo.ThermalState.fair.rawValue,
                  criticalAppleASRActive || criticalAppleTranslationActive {
            let restoreSpeech = criticalAppleASRActive
            criticalAppleASRActive = false
            criticalAppleTranslationActive = false
            if restoreSpeech, !(snapshot.asrEngine.usesGPU && isInBackground) {
                swapLiveASR(to: snapshot.asrEngine)
            }
            coordinator?.updateSettings(liveCoordinatorSettings())
            PerfLog.shared.noteEvent("降温：恢复原模型")
            noticeMessage = tr("设备已降温，已恢复原来的识别和翻译模型。", en: "The device has cooled down: the original speech and translation models are back.", in: lang)
        }
    }

    /// What a transcription runs with, for the test-build performance log.
    private func perfContext(_ s: Settings, translate: Bool) -> PerfLog.Context {
        var translator: String?, translatorModel: String?
        if translate && s.translatorEngine != .off {
            translator = s.translatorEngine.rawValue
            switch s.translatorEngine {
            case .apple: translatorModel = "Apple 翻译"
            case .appleIntelligence: translatorModel = AppleIntelligenceEngine.name(in: lang)
            case .hyMT: translatorModel = s.localTranslationModel.displayName
            case .openAICompatible: translatorModel = s.onlineTranslator.model
            case .off: break
            }
        }
        func onOff(_ b: Bool) -> String { b ? "开" : "关" }
        var parts = ["识别 \(s.asrEngine.title(in: lang))"]
        if s.asrEngine.isNonStreaming {
            parts.append("人声检测 \(onOff(s.nonStreamingVAD))")
            parts.append("分段 \(s.nonStreamingSegmentSeconds) 秒")
        }
        parts.append("过热降载 \(onOff(s.adaptivePerformance))")
        parts.append("严重过热强制降载 \(onOff(s.forceEaseOffWhenCritical))")
        parts.append("严重过热切 Apple \(onOff(s.appleFallbackWhenCritical))")
        if s.asrEngine.usesGPU { parts.append("后台 Apple 接手 \(onOff(s.gpuSpeechBackgroundAppleTakeover))") }
        if translate && [.hyMT, .openAICompatible, .appleIntelligence].contains(s.translatorEngine) {
            parts.append("断句后翻译 \(onOff(s.aiTranslateCommittedOnly))")
        }
        return PerfLog.Context(translator: translator, translatorModel: translatorModel, speechLanguage: s.speechLocale,
                               audioSource: s.audioSource.rawValue, settingsSummary: parts.joined(separator: " · "))
    }

    // MARK: GPU speech model start confirmation

    /// What a confirmed start resumes.
    public enum GPUStartAction: Equatable, Sendable {
        case live
        case assistantVoice
        case textVoice(TranslatorEngine)
    }

    /// Set when a start with a GPU speech model waits for the user's confirmation (alert).
    @Published public private(set) var gpuStartConfirmation: GPUStartAction?
    private var gpuStartConfirmed: GPUStartAction?

    /// The alert text (every start with a GPU speech model).
    public var gpuStartConfirmationMessage: String {
        trf("{0} 是高性能模型，建议在音质不佳或环境噪声极大时使用；它对系统压力较大，可能卡顿、发热。收音环境良好时可以改用其他轻量模型。\n\n使用此模型时无法后台转录：切到后台会自动改用 Apple 语音，如不可用，回到前台后补上转录。\n\n运行时无法同时使用本地 AI 翻译和本地问答。",
            en: "{0} is a high-performance model, best for poor audio or heavy noise; it strains the system and may stutter or heat up. In a quiet room, a lighter model works well.\n\nIt can't transcribe in the background: Apple Speech takes over, or the gap is transcribed when you return.\n\nLocal AI translation and local Q&A are unavailable while it runs.",
            settings.asrEngine.title(in: lang), in: lang)
    }

    /// True when the start must wait for confirmation (the alert is then shown); consumes a confirmation.
    private func needsGPUStartConfirmation(_ action: GPUStartAction) -> Bool {
        guard settings.asrEngine.usesGPU else { return false }
        if gpuStartConfirmed == action {
            gpuStartConfirmed = nil
            return false
        }
        gpuStartConfirmation = action
        return true
    }

    public func confirmGPUStart() {
        guard let action = gpuStartConfirmation else { return }
        gpuStartConfirmation = nil
        gpuStartConfirmed = action
        Task {
            switch action {
            case .live: await startRecording()
            case .assistantVoice: await startAssistantVoiceInput()
            case .textVoice(let engine): await startTextVoiceInput(engine: engine)
            }
        }
    }

    public func cancelGPUStart() {
        gpuStartConfirmation = nil
    }

    /// Coordinator settings for the live session: background translation fallback and the active recognizer.
    private func liveCoordinatorSettings() -> Settings {
        var s = settings
        if isBackgroundAppleTranslationActive || criticalAppleTranslationActive { s.translatorEngine = .apple }
        s.asrEngine = activeLiveASREngine ?? settings.asrEngine
        s.hybridSpeech = liveHybridRefiner != nil
        return s
    }

    public func stopRecording() async {
        guard isRecording, !isStartingOrStopping else { return }
        isStartingOrStopping = true
        defer { isStartingOrStopping = false }

        microphone?.stopCapture()
        systemAudio?.stopSystemAudioCapture()
        waitingForBroadcastExtension = false
        timerTask?.cancel()
        timerTask = nil
        meter.micLevel = 0

        feedTask?.cancel()
        feedTask = nil
        asrContinuation?.finish()
        asrContinuation = nil

        if let task = liveTask {
            task.cancel()
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await task.value }
                group.addTask { try? await Task.sleep(for: .milliseconds(500)) }
                _ = await group.next()
                group.cancelAll()
            }
        }
        liveTask = nil

        heldFinalFlushTask?.cancel()
        heldFinalFlushTask = nil
        heldNonStreamingFinal = nil   // still shown in livePartialLine, committed just below
        heldIsProvisionalSentence = false
        if let partial = livePartialLine {
            let finalLine = Line(id: partial.id, time: partial.time, text: partial.text, partial: false, createdAt: partial.createdAt ?? Date())
            livePartialLine = nil
            commitFinalTranscript(finalLine)
        }

        if lines.isEmpty && translations.isEmpty {
            coordinator?.cancel()
        } else {
            await coordinator?.finish()
        }
        coordinator = nil
        PerfLog.shared.endTranscription(.liveTranscription, lines: lines.count, characters: lines.reduce(0) { $0 + $1.text.count })
        liveSnapshot = nil
        activeLiveASREngine = nil
        pendingLiveInput = nil
        liveRecognitionPaused = false
        criticalAppleASRActive = false
        lastSegmentCommit = nil
        speechResumedAt = nil
        liveHybridRefiner = nil
        criticalAppleTranslationActive = false
        livePartialTranslation = nil
        pendingUntranslatedText = ""

        try? wavWriter?.close()
        wavWriter = nil

        if var rec = activeRecord, settings.saveLiveHistory {
            rec.end = Date()
            rec.duration = elapsedSeconds
            rec.hasAudio = FileManager.default.fileExists(atPath: store.audioURL(for: rec).path)
            if lines.isEmpty && translations.isEmpty && !rec.hasAudio {
                try? store.deleteRecord(rec)
            } else {
                try? store.saveRecord(rec)
            }
        }
        activeRecord = nil
        isRecording = false
        isBackgroundAppleTranslationActive = false
        pushLiveActivityUpdate()
        nemotronNoSpeechLanguageWarning = nil
        appleTranslationFirstSuccessAt = nil
        appleMissingPackSlipCount = 0
        meter.micLevel = 0
        refreshRecords()

        await hyMT.unload()
        loadedLocalModel = nil
        hyMTLoaded = false
        refreshMemory()
    }

    public func promptVoiceIsolation() {
        microphone?.promptVoiceIsolationPicker()
    }

    private func cleanupFailedStart() {
        try? wavWriter?.close()
        wavWriter = nil
        if let rec = activeRecord {
            try? store.deleteRecord(rec)
        }
        activeRecord = nil
    }

    public func switchNemotronToAutoLanguage() {
        nemotronNoSpeechLanguageWarning = nil
        settings.speechLocale = "auto"
        if isRecording && settings.asrEngine == .nemotron {
            Task { [weak self] in
                guard let self else { return }
                await self.stopRecording()
                await self.startRecording()
            }
        }
    }

    private func handleLiveTranscript(text: String, time: Double, isFinal: Bool) {
        let cleaned = text.clean
        if !cleaned.isEmpty { PerfLog.shared.noteFirstText() }
        if (activeLiveASREngine ?? settings.asrEngine).isNonStreaming || liveHybridRefiner != nil {
            handleNonStreamingTranscript(cleaned, time: time, isFinal: isFinal)
            return
        }
        guard !cleaned.isEmpty else { return }
        if nemotronNoSpeechLanguageWarning != nil {
            nemotronNoSpeechLanguageWarning = nil
        }
        let now = Date()
        if isFinal {
            let line = Line(id: livePartialLine?.id ?? UUID(), time: time, text: cleaned, partial: false, createdAt: livePartialLine?.createdAt ?? now)
            livePartialLine = nil
            commitFinalTranscript(line)
        } else {
            let partial = Line(id: livePartialLine?.id ?? UUID(), time: time, text: cleaned, partial: true, createdAt: livePartialLine?.createdAt ?? now)
            livePartialLine = partial
            coordinator?.submit(partial)
        }
        pushLiveActivityUpdate()
    }

    // MARK: Whole-utterance stitching
    // A non-streaming model confirms text at every pause, often mid-sentence. Meeting Me 3.0 hides that by
    // laying consecutive pieces out inline; Glose shows one row per line, so the pieces are stitched here:
    // a confirmed piece that doesn't end a sentence is held (shown as the live line, with its preview
    // translation) and joined with the next pieces until the sentence ends, 3 s of silence pass, or it grows
    // past `heldFinalCharLimit`. Transcript rows and the translator then always get whole sentences.

    private static let heldFinalFlushSeconds = 3.0
    private static let heldFinalCharLimit = 160
    /// A held text with no sentence end inside is committed whole only past this length (CJK 200, else 400).
    static func heldFinalHardLimit(_ text: String) -> Int {
        let cjk = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) }
        return cjk ? 200 : 400
    }

    /// Splits after the last sentence end inside the text (not its final one): finished sentences, unfinished rest.
    static func splitAtLastSentence(_ text: String) -> (String, String)? {
        let segments = TranslationSentenceStitcher.splitSentences(text, minSegmentChars: 1)
        guard segments.count > 1, let last = segments.last, let range = text.range(of: last, options: .backwards) else { return nil }
        let head = String(text[..<range.lowerBound]).clean
        let rest = String(text[range.lowerBound...]).clean
        guard !head.isEmpty, !rest.isEmpty, TranslationSentenceStitcher.isCompleteSentence(head) else { return nil }
        return (head, rest)
    }
    /// A held piece that ends with the model's sentence punctuation (only provisional: the model punctuates
    /// at every pause) commits after this, or as soon as new speech shows it doesn't continue.
    private static let provisionalSentenceSeconds = 1.2
    /// A VAD-measured pause this long (s) after an unpunctuated piece ends the line.
    private static let lineBreakSilenceSeconds = 2.0

    /// The text with closing sentence punctuation (a line ended by a pause the model didn't punctuate).
    static func closingSentence(_ text: String) -> String {
        let t = text.clean
        guard let last = t.last, last.isLetter || last.isNumber else { return t }
        let cjk = last.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) }
        return t + (cjk ? "。" : ".")
    }
    private var heldIsProvisionalSentence = false
    /// Audio time the recognizer reported at its last confirmation: where speech ended (pause, VAD) or the
    /// boundary of a sentence it cut mid-speech (the next piece then starts exactly there).
    private var lastSegmentCommit: (time: Double, sentence: Bool)?
    /// Audio time the recognizer last heard speech start (VAD onset of a new segment).
    private var speechResumedAt: Double?
    /// Speech started again after the held piece ended: its first text decides whether the sentence goes on,
    /// so the held line isn't committed meanwhile.
    private var speechResumedAfterHeld: Bool {
        guard heldNonStreamingFinal != nil, let resumed = speechResumedAt, let commit = lastSegmentCommit else { return false }
        return resumed >= commit.time - 0.05
    }

    /// Connectives that continue the previous sentence when speech resumes after a pause.
    private static let continuationStarts: [String] = [
        "然后", "而且", "并且", "但是", "但", "可是", "所以", "因为", "或者", "还有", "以及", "而", "就", "也", "再",
        "的", "了", "和", "跟", "与", "同时", "以便", "如果", "那么",
        "and", "but", "so", "because", "or", "which", "that", "then", "to", "of", "with", "for", "as", "if", "when",
        "et", "mais", "donc", "parce", "ou", "qui", "que", "y", "pero", "porque", "und", "aber", "weil", "oder",
    ]

    /// Speech that resumes after a provisional sentence end continues it: the held piece is very short, or the
    /// new text starts with a connective or in lowercase.
    private static func continues(_ held: String, with next: String) -> Bool {
        let core = held.filter { !$0.isPunctuation && !$0.isWhitespace }
        let isCJK = core.unicodeScalars.contains { (0x3040...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }
        if isCJK ? core.count < 8 : held.split(whereSeparator: \.isWhitespace).count < 4 { return true }
        let start = next.drop { $0.isPunctuation || $0.isWhitespace }
        if let first = start.first, first.isLetter, first.isLowercase { return true }
        let lower = start.lowercased()
        return continuationStarts.contains { word in
            guard lower.hasPrefix(word) else { return false }
            // Latin connectives must be whole words.
            let rest = lower.dropFirst(word.count)
            return word.unicodeScalars.first.map { $0.value > 0x2E7F } == true || rest.first.map { !$0.isLetter } ?? true
        }
    }

    /// Joins a continuation onto a provisional sentence, turning its final period into a comma.
    private static func joinContinuing(_ held: String, _ next: String) -> String {
        var head = held.clean
        if let last = head.last {
            if last == "。" { head.removeLast(); head.append("，") }
            else if last == ".", !head.hasSuffix("..") { head.removeLast(); head.append(",") }
        }
        return TranslationSentenceStitcher.join(head, next)
    }

    private func handleNonStreamingTranscript(_ text: String, time: Double, isFinal: Bool) {
        heldFinalFlushTask?.cancel()
        heldFinalFlushTask = nil
        var held = heldNonStreamingFinal
        if text.isEmpty {
            // An empty pass withdraws the revisable window (and its preview translation); held text stays.
            if livePartialLine != nil, livePartialLine?.text != held?.text {
                if coordinator?.withdrawPreview() == true { livePartialTranslation = nil }
                livePartialLine = held.map { Line(id: $0.id, time: $0.time, text: $0.text, partial: true, createdAt: $0.createdAt) }
                livePartialConfirmedLength = held?.text.count ?? 0
                if let shown = livePartialLine { coordinator?.submit(shown) }
                pushLiveActivityUpdate()
            }
            if held != nil { scheduleHeldFinalFlush() }
            return
        }
        if nemotronNoSpeechLanguageWarning != nil { nemotronNoSpeechLanguageWarning = nil }
        var continuing = false
        // The VAD decides first: the real silence between the end of that speech and this new piece
        // (pieces start with up to 0.3 s of pre-roll).
        let silence = lastSegmentCommit.map { time + 0.3 - $0.time }
        let cutMidSpeech = lastSegmentCommit.map { abs(time - $0.time) < 0.001 } ?? false
        if let h = held, !heldIsProvisionalSentence, !cutMidSpeech, let silence, silence >= Self.lineBreakSilenceSeconds,
           h.text.filter({ $0.isLetter || $0.isNumber }).count >= 4, !Self.continues(h.text, with: text) {
            // A real pause after an unpunctuated piece (the model may leave the period off): it ends the line.
            heldNonStreamingFinal = nil
            livePartialLine = nil
            commitFinalTranscript(Line(id: h.id, time: h.time, text: Self.closingSentence(h.text), partial: false, createdAt: h.createdAt))
            held = nil
        }
        if let h = held, heldIsProvisionalSentence {
            let decision: Bool
            if cutMidSpeech {
                // A sentence confirmed by word times keeps its break; a forced length cut never ends a sentence.
                decision = !(lastSegmentCommit?.sentence ?? false)
            } else if let silence, silence < 1.2 {
                decision = true                        // a short pause: the same sentence goes on
            } else if let silence, silence >= 2.5 {
                decision = h.text.filter { !$0.isPunctuation && !$0.isWhitespace }.count < 4
            } else {
                decision = Self.continues(h.text, with: text)
            }
            if decision {
                continuing = true
            } else {
                // New speech starts a new sentence: the held one stands as its own line.
                heldNonStreamingFinal = nil
                heldIsProvisionalSentence = false
                livePartialLine = nil
                commitFinalTranscript(h)
                held = nil
            }
        }
        let joined = held.map { continuing ? Self.joinContinuing($0.text, text) : TranslationSentenceStitcher.join($0.text, text) } ?? text
        let id = held?.id ?? (continuing ? nil : livePartialLine?.id) ?? UUID()
        let start = held?.time ?? time
        let created = held?.createdAt ?? livePartialLine?.createdAt ?? Date()
        if isFinal && joined.count >= Self.heldFinalCharLimit,
           let (head, rest) = Self.splitAtLastSentence(joined) {
            // Long: the finished sentences become a line, the unfinished rest stays held (never cut mid-sentence).
            commitFinalTranscript(Line(id: id, time: start, text: head, partial: false, createdAt: created))
            let restLine = Line(id: UUID(), time: time, text: rest, partial: false, createdAt: Date())
            heldNonStreamingFinal = restLine
            heldIsProvisionalSentence = TranslationSentenceStitcher.isCompleteSentence(rest)
            scheduleHeldFinalFlush()
            livePartialLine = Line(id: restLine.id, time: time, text: rest, partial: true, createdAt: restLine.createdAt)
            livePartialConfirmedLength = rest.count
            coordinator?.submit(livePartialLine!)
        } else if isFinal && joined.count >= Self.heldFinalHardLimit(joined) {
            // A single very long sentence: commit it whole.
            heldNonStreamingFinal = nil
            heldIsProvisionalSentence = false
            livePartialLine = nil
            commitFinalTranscript(Line(id: id, time: start, text: joined, partial: false, createdAt: created))
        } else {
            if isFinal {
                heldNonStreamingFinal = Line(id: id, time: start, text: joined, partial: false, createdAt: created)
                // Sentence punctuation at a pause is provisional: commit soon unless speech continues it.
                heldIsProvisionalSentence = TranslationSentenceStitcher.isCompleteSentence(joined)
                scheduleHeldFinalFlush()
            }
            let partial = Line(id: id, time: start, text: joined, partial: true, createdAt: created)
            livePartialLine = partial
            livePartialConfirmedLength = isFinal ? joined.count : (held == nil ? 0 : max(0, joined.count - text.count))
            coordinator?.submit(partial)
        }
        pushLiveActivityUpdate()
    }

    private func scheduleHeldFinalFlush() {
        heldFinalFlushTask?.cancel()
        let delay = heldIsProvisionalSentence ? Self.provisionalSentenceSeconds : Self.heldFinalFlushSeconds
        heldFinalFlushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            // Speech already resumed (VAD): wait for its first text — it arrives up to a decode interval later,
            // longer on a hot device — instead of committing a sentence the speaker is continuing (at most 4 s).
            var waited = 0.0
            while !Task.isCancelled, waited < 4, self?.speechResumedAfterHeld == true {
                try? await Task.sleep(for: .milliseconds(250))
                waited += 0.25
            }
            guard !Task.isCancelled, let self else { return }
            self.flushHeldNonStreamingFinal()
        }
    }

    /// Commits a held (unfinished) sentence: after silence, or when recording stops.
    private func flushHeldNonStreamingFinal() {
        heldFinalFlushTask?.cancel()
        heldFinalFlushTask = nil
        guard let held = heldNonStreamingFinal else { return }
        heldNonStreamingFinal = nil
        heldIsProvisionalSentence = false
        // The live line may already show held text + a newer revisable window: keep only what was confirmed.
        livePartialLine = nil
        var line = held
        if isRecording { line.text = Self.closingSentence(held.text) }    // ended by silence
        commitFinalTranscript(line)
        pushLiveActivityUpdate()
    }

    private func commitFinalTranscript(_ line: Line) {
        lines.append(line)
        if let rec = activeRecord, settings.saveLiveHistory {
            try? store.appendRow(line, name: "transcript", to: rec)
        }
        coordinator?.submit(line)
    }

    private func makeTranslationCoordinator(snapshot: Settings, saveRecord: Record?) -> TranslationCoordinator {
        let hyMT = self.hyMT
        let apple = self.appleTranslation
        return TranslationCoordinator(
            settings: snapshot,
            translator: { text, s in
                switch s.translatorEngine {
                case .off:
                    return ""
                case .apple:
                    return try await apple.translate(
                        text,
                        sourceHint: s.appleSourceLanguage,
                        speechLocale: s.speechLocale,
                        target: s.targetLanguage,
                        uiLang: s.resolvedLanguage
                    )
                case .hyMT:
                    let localModel = hyMT.isInstalled(s.localTranslationModel)
                        ? s.localTranslationModel
                        : (hyMT.installedModels.first ?? s.localTranslationModel)
                    return try await hyMT.translate(text, targetLanguage: s.targetLanguage, model: localModel)
                case .appleIntelligence:
                    return try await AppleIntelligenceEngine.translate(text, sourceHint: s.appleSourceLanguage, target: s.targetLanguage)
                case .openAICompatible:
                    return try await OpenAICompatibleTranslator.translate(text, settings: s)
                }
            },
            onOutput: { [weak self] text, time, isFinal in
                guard let self else { return }
                if self.settings.translatorEngine == .apple && !text.clean.isEmpty {
                    if self.appleTranslationFirstSuccessAt == nil {
                        self.appleTranslationFirstSuccessAt = Date()
                    }
                    self.appleMissingPackSlipCount = 0
                }
                self.missingAppleLanguagePack = nil
                if isFinal {
                    let line = Line(time: time, text: text, partial: false, createdAt: Date())
                    self.livePartialTranslation = nil
                    self.translations.append(line)
                    if let saveRecord {
                        try? self.store.appendRow(line, name: "translations", to: saveRecord)
                    }
                } else {
                    self.livePartialTranslation = Line(time: time, text: text, partial: true, createdAt: Date())
                }
                self.pushLiveActivityUpdate()
            },
            onPendingUntranslated: { [weak self] pending in
                self?.pendingUntranslatedText = pending
            },
            onError: { [weak self] error in
                guard let self else { return }
                if let missing = error as? AppleTranslationMissingPackError {
                    if let firstOk = self.appleTranslationFirstSuccessAt,
                       Date().timeIntervalSince(firstOk) >= 15.0 {
                        self.appleMissingPackSlipCount += 1
                        if self.appleMissingPackSlipCount < 5 {
                            return
                        }
                    }
                    self.missingAppleLanguagePack = missing.packInfo
                } else {
                    self.noticeMessage = error.localizedDescription
                }
            }
        )
    }

    // MARK: - File Import & In-Place Re-Transcription

    public func stageIncomingAudioFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("TranslateMeImports", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let staged = tempDir.appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.removeItem(at: staged)
        do {
            try FileManager.default.copyItem(at: url, to: staged)
            pendingExternalImportURL = staged
        } catch {
            pendingExternalImportURL = url
        }
    }

    public func importAudioFile(
        url: URL,
        asrOverride: ASREngine? = nil,
        speechLocaleOverride: String? = nil,
        translatorOverride: TranslatorEngine? = nil,
        targetLanguageOverride: String? = nil,
        cleanOverride: Bool? = nil
    ) {
        guard !isRecording, !isImporting, !isReTranscribing else { return }
        var snapshot = settings
        if let asrOverride { snapshot.asrEngine = asrOverride }
        if let cleanOverride { snapshot.cleanTranscript = cleanOverride }
        if let speechLocaleOverride { snapshot.speechLocale = speechLocaleOverride }
        if let translatorOverride {
            snapshot.translatorEngine = translatorOverride
            snapshot.translateOnImport = (translatorOverride != .off)
        }
        if let targetLanguageOverride { snapshot.targetLanguage = targetLanguageOverride }

        if snapshot.asrEngine == .nemotron && !nemotron.isInstalled {
            noticeMessage = tr("请先在「设置 → 本地模型」下载 Nemotron 3.5 模型，或切换为 Apple 语音。", en: "Download Nemotron 3.5 in Settings first or switch to Apple Speech.", in: lang)
            return
        }

        if let problem = nonStreamingStartProblem(snapshot.asrEngine, locale: snapshot.speechLocale) {

            noticeMessage = problem

            return

        }
        if snapshot.translateOnImport && snapshot.translatorEngine == .hyMT && !hyMT.isInstalled {
            noticeMessage = tr("请先在「设置 → 本地模型」下载本地 AI 翻译模型，或切换翻译引擎。", en: "Download the local AI translation model first or choose another translator.", in: lang)
            return
        }

        isImporting = true
        importProgress = 0
        importStage = tr("正在准备导入音频…", en: "Preparing audio import...", in: lang)
        noticeMessage = nil
        PerfLog.shared.beginTranscription(.fileTranscription, model: settings.asrEngine.title(in: lang),
                                          context: perfContext(settings, translate: settings.translateOnImport))

        importTask = Task { [weak self] in
            guard let self else { return }
            defer {
                PerfLog.shared.endTranscription(.fileTranscription)
                self.isImporting = false
                self.importProgress = 0
                self.importStage = ""
                self.importTask = nil
                self.refreshRecords()
            }

            let needsSecurityScope = url.startAccessingSecurityScopedResource()
            defer { if needsSecurityScope { url.stopAccessingSecurityScopedResource() } }

            var record = Record(
                title: url.deletingPathExtension().lastPathComponent,
                start: Date(),
                origin: .imported,
                asrEngine: snapshot.asrEngine,
                translatorEngine: snapshot.translateOnImport ? snapshot.translatorEngine : .off,
                targetLanguage: snapshot.targetLanguage
            )

            do {
                try store.createRecord(record)
                let wavURL = store.audioURL(for: record)

                self.importStage = tr("正在转码音频…", en: "Decoding audio...", in: lang)
                let duration = try await AudioFileImporter.normalize(sourceURL: url, to: wavURL) { [weak self] p in
                    Task { @MainActor in self?.importProgress = p * 0.2 }
                }
                record.duration = duration

                let (transcribedLines, translatedLines) = try await self.runOfflineTranscriptionPipeline(
                    wavURL: wavURL,
                    snapshot: snapshot,
                    progressOffset: 0.2,
                    progressSpan: 0.8,
                    onProgress: { [weak self] p, stage in
                        self?.importProgress = p
                        self?.importStage = stage
                    }
                )
                try store.replaceRows(transcribedLines, name: "transcript", in: record)
                try store.replaceRows(translatedLines, name: "translations", in: record)
                record.end = Date()
                try store.saveRecord(record)
                self.importProgress = 1.0
            } catch is CancellationError {
                try? store.deleteRecord(record)
            } catch {
                try? store.deleteRecord(record)
                self.noticeMessage = error.localizedDescription
            }
        }
    }

    public func cancelImport() {
        guard let importTask else { return }
        importStage = tr("正在取消…", en: "Cancelling...", in: lang)
        importTask.cancel()
    }

    /// Re-transcribe (and optionally re-translate) an existing saved archive record in place with a different model!
    public func reTranscribeRecord(
        _ record: Record,
        asrEngine: ASREngine,
        speechLocale: String,
        translatorEngine: TranslatorEngine,
        localModel: LocalAIModelID? = nil,
        targetLanguage: String,
        clean: Bool? = nil
    ) {
        guard !isRecording, !isImporting, !isReTranscribing else { return }
        let wavURL = store.audioURL(for: record)
        guard FileManager.default.fileExists(atPath: wavURL.path) else {
            noticeMessage = tr("该档案未保存录音文件，无法重新转录。", en: "This record has no saved audio file to re-transcribe.", in: lang)
            return
        }
        if asrEngine == .nemotron && !nemotron.isInstalled {
            noticeMessage = tr("请先在「设置 → 本地模型」下载 Nemotron 3.5 模型。", en: "Download Nemotron 3.5 in Settings first.", in: lang)
            return
        }
        if let problem = nonStreamingStartProblem(asrEngine, locale: speechLocale) {
            noticeMessage = problem
            return
        }
        if translatorEngine == .hyMT && !hyMT.isInstalled {
            noticeMessage = tr("请先在「设置 → 本地模型」下载本地 AI 翻译模型。", en: "Download the local AI translation model in Settings first.", in: lang)
            return
        }

        var snapshot = settings
        snapshot.asrEngine = asrEngine
        snapshot.speechLocale = speechLocale
        snapshot.translatorEngine = translatorEngine
        if let localModel { snapshot.localTranslationModel = localModel }
        snapshot.translateOnImport = (translatorEngine != .off)
        snapshot.targetLanguage = targetLanguage
        if let clean { snapshot.cleanTranscript = clean }

        isReTranscribing = true
        reTranscribeProgress = 0
        reTranscribeStage = tr("正在准备重新转录…", en: "Preparing re-transcription...", in: lang)
        noticeMessage = nil

        reTranscribeTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isReTranscribing = false
                self.reTranscribeProgress = 0
                self.reTranscribeStage = ""
                self.reTranscribeTask = nil
                self.refreshRecords()
            }

            do {
                let (newLines, newTranslations) = try await self.runOfflineTranscriptionPipeline(
                    wavURL: wavURL,
                    snapshot: snapshot,
                    progressOffset: 0.0,
                    progressSpan: 1.0,
                    onProgress: { [weak self] p, stage in
                        self?.reTranscribeProgress = p
                        self?.reTranscribeStage = stage
                    }
                )
                try store.replaceRows(newLines, name: "transcript", in: record)
                try store.replaceRows(newTranslations, name: "translations", in: record)
                var updated = record
                updated.asrEngine = asrEngine
                updated.translatorEngine = translatorEngine
                updated.targetLanguage = targetLanguage
                try store.saveRecord(updated)
                self.reTranscribeRevision += 1
            } catch is CancellationError {
                // Keep existing record untouched on cancel
            } catch {
                self.noticeMessage = error.localizedDescription
            }
        }
    }

    /// Re-translate an existing saved archive record using any translation engine (Apple / Local AI / Online AI)
    /// without needing the audio file or re-running speech recognition!
    public func reTranslateRecord(
        _ record: Record,
        translatorEngine: TranslatorEngine,
        localModel: LocalAIModelID? = nil,
        targetLanguage: String
    ) {
        guard !isRecording, !isImporting, !isReTranscribing else { return }
        guard translatorEngine != .off else { return }

        let existingLines = loadLines(for: record)
        guard !existingLines.isEmpty else {
            noticeMessage = tr("该档案没有可翻译的原文内容。", en: "This record has no transcript text to translate.", in: lang)
            return
        }
        if translatorEngine == .hyMT {
            let chosen = localModel ?? resolvedLocalTranslationModel
            guard hyMT.isInstalled(chosen) || hyMT.isInstalled else {
                noticeMessage = tr("请先在「设置 → 本地模型」下载本地 AI 翻译模型。", en: "Download the local AI translation model in Settings first.", in: lang)
                return
            }
        }
        if translatorEngine == .openAICompatible && settings.onlineTranslator.model.clean.isEmpty {
            noticeMessage = tr("请先在「设置 → AI 联网 / 局域网翻译」配置并验证模型。", en: "Configure and verify a model in Settings → Online / LAN AI Translation first.", in: lang)
            return
        }

        var snapshot = settings
        snapshot.translatorEngine = translatorEngine
        if let localModel { snapshot.localTranslationModel = localModel }
        snapshot.targetLanguage = targetLanguage

        isReTranscribing = true
        reTranscribeProgress = 0
        reTranscribeStage = tr("正在准备重新翻译…", en: "Preparing re-translation...", in: lang)
        noticeMessage = nil

        reTranscribeTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isReTranscribing = false
                self.reTranscribeProgress = 0
                self.reTranscribeStage = ""
                self.reTranscribeTask = nil
                self.refreshRecords()
            }

            do {
                var stitcher = TranslationSentenceStitcher(softClauseLimit: snapshot.softClauseLimit(for: translatorEngine))
                var sentences = [Line]()
                for line in existingLines {
                    sentences.append(contentsOf: stitcher.ingest(line).filter { !$0.partial })
                }
                if let tail = stitcher.flush() { sentences.append(tail) }

                let targetLocalModel = hyMT.isInstalled(snapshot.localTranslationModel)
                    ? snapshot.localTranslationModel
                    : (hyMT.installedModels.first ?? snapshot.localTranslationModel)

                if translatorEngine == .hyMT && !MemoryGuard.canSafelyLoadHyMT() {
                    self.cancelNemotronBackgroundPreload()
                    await self.nemotron.release()
                    self.nemotronLoaded = false
                }

                var newTranslations = [Line]()
                for (idx, sent) in sentences.enumerated() {
                    try Task.checkCancellation()
                    let translated: String
                    switch translatorEngine {
                    case .apple:
                        translated = try await self.appleTranslation.translate(
                            sent.text,
                            sourceHint: "auto",
                            speechLocale: snapshot.speechLocale,
                            target: targetLanguage,
                            uiLang: snapshot.resolvedLanguage
                        )
                    case .hyMT:
                        translated = try await self.hyMT.translate(sent.text, targetLanguage: targetLanguage, model: targetLocalModel)
                    case .appleIntelligence:
                        translated = try await AppleIntelligenceEngine.translate(sent.text, sourceHint: "auto", target: targetLanguage)
                    case .openAICompatible:
                        translated = try await OpenAICompatibleTranslator.translate(sent.text, settings: snapshot)
                    case .off:
                        translated = ""
                    }
                    if !translated.clean.isEmpty {
                        newTranslations.append(Line(time: sent.time, text: translated.clean, partial: false))
                    }
                    self.reTranscribeProgress = Double(idx + 1) / Double(max(1, sentences.count))
                    self.reTranscribeStage = trf("正在翻译 ({0}/{1})…", en: "Translating ({0}/{1})...", "\(idx + 1)", "\(sentences.count)", in: self.lang)
                }

                if translatorEngine == .hyMT {
                    await self.hyMT.unload()
                    self.loadedLocalModel = nil
                    self.hyMTLoaded = false
                }

                try self.store.replaceRows(newTranslations, name: "translations", in: record)
                var updated = record
                updated.translatorEngine = translatorEngine
                updated.targetLanguage = targetLanguage
                try self.store.saveRecord(updated)
                self.reTranscribeRevision += 1
            } catch is CancellationError {
                // Keep existing translations untouched on cancel
            } catch {
                self.noticeMessage = error.localizedDescription
            }
        }
    }

    public func cancelReTranscribe() {
        reTranscribeTask?.cancel()
    }

    private func runOfflineTranscriptionPipeline(
        wavURL: URL,
        snapshot: Settings,
        progressOffset: Double,
        progressSpan: Double,
        onProgress: @escaping @MainActor (Double, String) -> Void
    ) async throws -> (lines: [Line], translations: [Line]) {
        await hyMT.unload()
        loadedLocalModel = nil
        hyMTLoaded = false
        let translateEnabled = snapshot.translateOnImport && snapshot.translatorEngine != .off
        let asrWeight = translateEnabled ? 0.70 : 1.0

        onProgress(progressOffset, trf("正在使用 {0} 转录…", en: "Transcribing with {0}...", snapshot.asrEngine.title(in: lang), in: lang))
        var transcribedLines = [Line]()
        let stream = try AudioFileImporter.makeFrameStream(wavURL: wavURL) { p in
            Task { @MainActor in
                onProgress(progressOffset + p * asrWeight * progressSpan, tr("正在本地转录…", en: "Transcribing locally...", in: self.lang))
            }
        }
        let emit: TranscriptEmit = { text, time, isFinal in
            guard isFinal else { return }
            let cleaned = text.clean
            guard !cleaned.isEmpty else { return }
            let line = Line(time: time, text: cleaned, partial: false)
            await MainActor.run { transcribedLines.append(line) }
        }
        switch snapshot.asrEngine {
        case .apple:
            try await AppleSpeechASR.run(frames: stream, localeCode: snapshot.speechLocale, emit: emit)
        case .nemotron:
            try await nemotron.run(
                frames: stream,
                language: snapshot.speechLocale,
                idleFinalizeSeconds: snapshot.clampedNemotronIdleSeconds,
                emit: emit
            )
            nemotronLoaded = await nemotron.isLoaded
        default:
            // Files: decoded directly, once per pause-delimited chunk (no live re-decoding).
            guard let model = snapshot.asrEngine.nonStreamingModel else { break }
            try await loadNonStreamingModel(snapshot.asrEngine)
            try await model.run(frames: stream, language: snapshot.speechLocale, profile: nil,
                                clean: snapshot.cleanTranscript && snapshot.asrEngine.supportsCleanTranscript, emit: emit)
        }

        var translatedLines = [Line]()
        if translateEnabled && !transcribedLines.isEmpty {
            if snapshot.translatorEngine == .hyMT && !MemoryGuard.canSafelyLoadHyMT() {
                cancelNemotronBackgroundPreload()
                await nemotron.release()
                nemotronLoaded = false
            }
            onProgress(progressOffset + asrWeight * progressSpan, tr("正在翻译转录结果…", en: "Translating transcript...", in: lang))
            var stitcher = TranslationSentenceStitcher(softClauseLimit: snapshot.clampedSoftClauseLimit)
            var sentences = [Line]()
            for line in transcribedLines {
                sentences.append(contentsOf: stitcher.ingest(line).filter { !$0.partial })
            }
            if let tail = stitcher.flush() { sentences.append(tail) }

            let targetLocalModel = hyMT.isInstalled(snapshot.localTranslationModel)
                ? snapshot.localTranslationModel
                : (hyMT.installedModels.first ?? snapshot.localTranslationModel)

            for (idx, sent) in sentences.enumerated() {
                try Task.checkCancellation()
                let translated: String
                switch snapshot.translatorEngine {
                case .apple:
                    translated = try await appleTranslation.translate(
                        sent.text,
                        sourceHint: snapshot.appleSourceLanguage,
                        speechLocale: snapshot.speechLocale,
                        target: snapshot.targetLanguage,
                        uiLang: snapshot.resolvedLanguage
                    )
                case .hyMT:
                    translated = try await hyMT.translate(sent.text, targetLanguage: snapshot.targetLanguage, model: targetLocalModel)
                case .appleIntelligence:
                    translated = try await AppleIntelligenceEngine.translate(sent.text, sourceHint: snapshot.appleSourceLanguage, target: snapshot.targetLanguage)
                case .openAICompatible:
                    translated = try await OpenAICompatibleTranslator.translate(sent.text, settings: snapshot)
                case .off:
                    translated = ""
                }
                if !translated.clean.isEmpty {
                    translatedLines.append(Line(time: sent.time, text: translated.clean, partial: false))
                }
                let transFrac = Double(idx + 1) / Double(max(1, sentences.count))
                onProgress(progressOffset + (asrWeight + (1 - asrWeight) * transFrac) * progressSpan, trf("正在翻译 ({0}/{1})…", en: "Translating ({0}/{1})...", "\(idx + 1)", "\(sentences.count)", in: lang))
            }
            await hyMT.unload()
            loadedLocalModel = nil
            hyMTLoaded = false
        }
        return (transcribedLines, translatedLines)
    }

    // MARK: - Assistant LLM Q&A (Local AI Default Fallback + Verified Online Model + Multi-Turn Context)

    /// AI Q&A runs on Apple's built-in on-device model: when chosen explicitly, or by default when no local
    /// GGUF model is downloaded and no online model is set up (works with zero downloads).
    public var isUsingAppleIntelligenceForQA: Bool {
        guard AppleIntelligenceEngine.isAvailable, !gpuSpeechBlocksOnDeviceAI else { return false }
        if settings.useAppleIntelligenceForQA { return true }
        return !settings.useLocalHyMTForQA && settings.activeLLMProfile == nil && !hyMTInstalled
    }

    public var isUsingLocalAIForQA: Bool {
        if isUsingAppleIntelligenceForQA { return false }
        // A GPU speech model (Cohere 2B) owns the GPU: no local AI (llama.cpp) Q&A meanwhile.
        if gpuSpeechBlocksOnDeviceAI { return false }
        if settings.useLocalHyMTForQA {
            return true
        }
        return settings.activeLLMProfile == nil && hyMTInstalled
    }

    public var hasActiveQAModel: Bool {
        if isUsingAppleIntelligenceForQA { return true }
        if isUsingLocalAIForQA {
            return hyMTInstalled
        }
        return settings.activeLLMProfile != nil
    }

    public var activeQAModelSummary: String? {
        if isUsingAppleIntelligenceForQA {
            return AppleIntelligenceEngine.name(in: lang)
        }
        if isUsingLocalAIForQA {
            return hyMTInstalled ? "\(tr("本地 AI", en: "Local AI", in: lang)) · \(effectiveLocalQAModel.displayName)" : nil
        }
        guard let active = settings.activeLLMProfile else { return nil }
        return "\(active.provider.displayName(in: lang)) · \(active.model)"
    }

    public var activeQAModelShortName: String? {
        if isUsingAppleIntelligenceForQA { return AppleIntelligenceEngine.name(in: lang) }
        if isUsingLocalAIForQA {
            return hyMTInstalled ? effectiveLocalQAModel.displayName : nil
        }
        return settings.activeLLMProfile?.model
    }

    /// Compact label displayed inside the AI Q&A composer bar ("AI" for Local AI, model name for Online LLM).
    public var qaChipLabel: String? {
        if isUsingAppleIntelligenceForQA {
            return AppleIntelligenceEngine.name(in: lang)
        }
        if isUsingLocalAIForQA {
            return hyMTInstalled ? "AI" : nil
        }
        return settings.activeLLMProfile?.model
    }

    public func clearReplies() {
        askTask?.cancel()
        askTask = nil
        isAskingLLM = false
        streamingAnswer = ""
        streamingQuestion = ""
        replies = []
    }

    public func askLLM(
        promptItem: QuickPrompt? = nil,
        customQuestion: String? = nil,
        imageData: Data? = nil,
        contextLines: [Line]? = nil,
        contextTranslations: [Line]? = nil,
        targetRecord: Record? = nil
    ) {
        guard !isAskingLLM else { return }
        if isAssistantVoiceRecording {
            stopAssistantVoiceInputSync()
        }
        let attachedImage = imageData ?? (customQuestion == nil ? pendingImageData : nil)
        var userText = (customQuestion ?? questionInput).clean
        let isCustom = (promptItem == nil)
        if isCustom && userText.isEmpty && attachedImage == nil { return }
        if isCustom && userText.isEmpty && attachedImage != nil {
            userText = tr("请描述并分析这张图片。", en: "Please describe and analyze this image.", in: lang)
        }
        if customQuestion == nil {
            questionInput = ""
            pendingImageData = nil
        }

        let displayQuestion: String
        let instruction: String
        if let promptItem {
            displayQuestion = userText.isEmpty ? promptItem.title : "\(promptItem.title) · \(userText)"
            instruction = promptItem.instruction
        } else {
            displayQuestion = attachedImage != nil
                ? "📷 \(userText)"
                : userText
            instruction = QuickAction.custom.instruction(in: lang, targetLanguage: settings.effectiveReplyLanguage)
        }

        let effectiveLines = contextLines ?? (isRecording ? (lines + (livePartialLine.map { [$0] } ?? [])) : [])
        let effectiveTranslations = contextTranslations ?? (isRecording ? translations : [])
        let attachments = attachedImage.map { [ChatImageAttachment(data: $0)] } ?? []
        let built = AssistantPrompt.build(
            promptInstruction: instruction,
            userQuestion: userText,
            isCustomQuestion: isCustom,
            lines: effectiveLines,
            translations: effectiveTranslations,
            priorReplies: replies,
            settings: settings,
            images: attachments
        )

        isAskingLLM = true
        streamingQuestion = displayQuestion
        streamingAnswer = ""
        noticeMessage = nil
        let perfStarted = Date()
        let perfThermal = ProcessInfo.processInfo.thermalState.rawValue
        let perfModel = activeQAModelShortName ?? "AI"
        let perfBattery = PerfLog.shared.currentBattery()
        let perfPrompt = displayQuestion.count
        let perfImage = !attachments.isEmpty

        let snapshot = settings
        let useAppleAI = isUsingAppleIntelligenceForQA
        let useLocalAI = !useAppleAI && (snapshot.useLocalHyMTForQA || (snapshot.activeLLMProfile == nil && hyMT.isInstalled))
        let selectedLocalModel = effectiveLocalQAModel
        let showTokens = !useLocalAI && !useAppleAI && (snapshot.activeLLMProfile?.showTokenUsage ?? true)
        let recordToSave = targetRecord ?? (settings.saveLiveHistory ? activeRecord : nil)

        askTask = Task { [weak self] in
            guard let self else { return }
            let pausedLiveHyMT = useLocalAI && self.isRecording && self.settings.translatorEngine == .hyMT
            if pausedLiveHyMT {
                self.coordinator?.pauseForBackground()
            }
            defer {
                PerfLog.shared.recordAICall(model: perfModel, started: perfStarted, thermalStart: perfThermal,
                                            batteryStart: perfBattery, promptCharacters: perfPrompt,
                                            answerCharacters: self.streamingAnswer.count, withImage: perfImage)
                if pausedLiveHyMT && self.isRecording {
                    self.coordinator?.resumeFromForeground()
                }
                self.isAskingLLM = false
                self.streamingAnswer = ""
                self.streamingQuestion = ""
                self.askTask = nil
            }
            do {
                let answerText: String
                let modelLabel: String
                let usage: TokenUsage?

                if useAppleAI {
                    let userPrompt = built.messages.map { turn in
                        turn.isAssistant ? "Assistant:\n\(turn.text)" : turn.text
                    }.joined(separator: "\n\n")
                    answerText = try await AppleIntelligenceEngine.generate(
                        systemPrompt: built.system,
                        userPrompt: userPrompt,
                        imageData: attachedImage,
                        maxTokens: 700,
                        onToken: { [weak self] delta in
                            Task { @MainActor [weak self] in
                                self?.streamingAnswer += delta
                            }
                        }
                    )
                    modelLabel = AppleIntelligenceEngine.displayName
                    usage = nil
                } else if useLocalAI {
                    guard self.hyMT.isInstalled(selectedLocalModel) else {
                        throw Failure(tr("本地 AI 模型尚未下载，请在设置中下载模型。", en: "Local AI model is not downloaded yet. Download it in Settings.", in: self.lang))
                    }
                    let userPrompt = built.messages.map { turn in
                        turn.isAssistant ? "Assistant:\n\(turn.text)" : turn.text
                    }.joined(separator: "\n\n")
                    let generated = try await self.hyMT.generateChat(
                        systemPrompt: built.system,
                        userPrompt: userPrompt,
                        model: selectedLocalModel,
                        imageData: attachedImage,
                        maxTokens: 512,
                        onToken: { [weak self] delta in
                            Task { @MainActor [weak self] in
                                self?.streamingAnswer += delta
                            }
                        }
                    )
                    self.loadedLocalModel = selectedLocalModel
                    self.hyMTLoaded = true
                    answerText = generated
                    modelLabel = selectedLocalModel.displayName
                    usage = nil
                } else {
                    let result = try await LLMClient.stream(prompt: built, settings: snapshot) { delta in
                        await MainActor.run {
                            self.streamingAnswer += delta
                        }
                    }
                    answerText = result.answer
                    modelLabel = result.modelLabel
                    usage = showTokens ? result.usage : nil
                }

                let reply = Reply(
                    question: displayQuestion,
                    answer: answerText,
                    model: modelLabel,
                    isSummary: promptItem?.isSummary ?? false,
                    usage: usage,
                    hasImageAttachment: attachedImage != nil
                )
                self.replies.append(reply)
                if let recordToSave {
                    try? self.store.appendRow(reply, name: "replies", to: recordToSave)
                }
            } catch is CancellationError {
                // User cancelled
            } catch {
                self.noticeMessage = error.localizedDescription
            }
        }
    }

    public func askLLM(
        action: QuickAction,
        customQuestion: String? = nil,
        contextLines: [Line]? = nil,
        contextTranslations: [Line]? = nil,
        targetRecord: Record? = nil
    ) {
        if action == .custom {
            askLLM(promptItem: nil, customQuestion: customQuestion, contextLines: contextLines, contextTranslations: contextTranslations, targetRecord: targetRecord)
        } else {
            let prompt = QuickPrompt(
                title: action.title(in: lang),
                symbolName: action.symbolName,
                instruction: action.instruction(in: lang, targetLanguage: settings.effectiveReplyLanguage),
                isSummary: action == .summarize
            )
            askLLM(promptItem: prompt, customQuestion: customQuestion, contextLines: contextLines, contextTranslations: contextTranslations, targetRecord: targetRecord)
        }
    }

    public func cancelAskLLM() {
        askTask?.cancel()
    }

    // MARK: - Single Active LLM Profile & Custom Quick Prompts Management

    public func saveVerifiedLLMProfile(_ profile: LLMProfile, activate: Bool = true) {
        var verified = profile
        verified.isVerified = true
        if let idx = settings.llmProfiles.firstIndex(where: { $0.id == verified.id }) {
            settings.llmProfiles[idx] = verified
        } else {
            settings.llmProfiles.append(verified)
        }
        if activate || settings.activeLLMProfileID == nil {
            settings.useLocalHyMTForQA = false
            settings.useAppleIntelligenceForQA = false
            settings.activeLLMProfileID = verified.id
        }
    }

    public func deleteLLMProfile(id: UUID) {
        settings.llmProfiles.removeAll { $0.id == id }
        if settings.activeLLMProfileID == id {
            settings.activeLLMProfileID = settings.llmProfiles.first?.id
        }
    }

    public func selectActiveLLMProfile(id: UUID) {
        if settings.llmProfiles.contains(where: { $0.id == id }) {
            settings.useLocalHyMTForQA = false
            settings.useAppleIntelligenceForQA = false
            settings.activeLLMProfileID = id
        }
    }

    public func selectLocalHyMTForQA() {
        guard hyMT.isInstalled else { return }
        settings.useAppleIntelligenceForQA = false
        settings.useLocalHyMTForQA = true
    }

    public func selectLocalQAModel(_ model: LocalAIModelID) {
        guard installedLocalModels.contains(model) || hyMT.isInstalled(model) else { return }
        if isLiveLocalTranslationLockActive && model != resolvedLocalTranslationModel {
            return
        }
        settings.localQAModel = model
        settings.useAppleIntelligenceForQA = false
        settings.useLocalHyMTForQA = true
    }

    /// Use Apple's built-in on-device model for AI Q&A / summaries.
    public func selectAppleIntelligenceForQA() {
        guard AppleIntelligenceEngine.isAvailable else { return }
        settings.useLocalHyMTForQA = false
        settings.useAppleIntelligenceForQA = true
    }

    public func resetQuickPromptsToDefault() {
        settings.customQuickPrompts = nil
    }

    // MARK: - AI Assistant Toggle Voice Input

    public func toggleAssistantVoiceInput() {
        if isAssistantVoiceRecording {
            Task { await stopAssistantVoiceInput() }
        } else {
            Task { await startAssistantVoiceInput() }
        }
    }

    public func startAssistantVoiceInput() async {
        guard !isAssistantVoiceRecording, !isStartingOrStopping else { return }
        if needsGPUStartConfirmation(.assistantVoice) { return }
        if isRecording && settings.audioSource == .microphone {
            noticeMessage = tr("麦克风正在用于实时转录，请先暂停实时转录再使用语音输入。", en: "Microphone is currently used by live transcription. Stop recording first to dictate.", in: lang)
            return
        }
        if isTextVoiceRecording {
            await stopTextVoiceInput()
        }
        guard let microphone else {
            noticeMessage = tr("麦克风模块未连接。", en: "Microphone unavailable.", in: lang)
            return
        }

        let snapshot = settings
        if snapshot.asrEngine == .nemotron && !nemotron.isInstalled {
            noticeMessage = tr("请先在「设置 → 本地模型」下载 Nemotron 3.5 模型，或切换为 Apple 语音。", en: "Download Nemotron 3.5 in Settings → Local Models, or switch to Apple Speech.", in: lang)
            return
        }
        if let problem = nonStreamingStartProblem(snapshot.asrEngine, locale: snapshot.speechLocale) {
            noticeMessage = problem
            return
        }

        assistantVoiceGeneration += 1
        let myGen = assistantVoiceGeneration
        noticeMessage = nil
        PerfLog.shared.beginTranscription(.voiceInput, model: snapshot.asrEngine.title(in: lang),
                                          context: perfContext(snapshot, translate: false))
        assistantVoicePrefixText = questionInput.clean
        assistantVoiceFinalChunks = []

        do {
            if snapshot.asrEngine == .nemotron {
                let alreadyLoaded = await nemotron.isLoaded
                if alreadyLoaded {
                    nemotronLoaded = true
                } else {
                    let estimated = nemotronEstimatedLoadSeconds
                    let loadStart = nemotronPreloadStartedAt ?? Date()
                    nemotronPreloadStartedAt = loadStart
                    let initialElapsed = max(0, Date().timeIntervalSince(loadStart))
                    nemotronLoadState = NemotronLoadState(startedAt: loadStart, elapsedSeconds: initialElapsed, estimatedSeconds: estimated)
                    loadingStatus = tr("正在加载 Nemotron 3.5 模型…", en: "Loading Nemotron 3.5 model...", in: lang)

                    nemotronLoadTimerTask?.cancel()
                    nemotronLoadTimerTask = Task { [weak self] in
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .milliseconds(200))
                            guard let self, self.nemotronLoadState != nil else { break }
                            self.nemotronLoadState?.elapsedSeconds = Date().timeIntervalSince(loadStart)
                        }
                    }

                    _ = try await nemotron.preload()
                    let actualDuration = Date().timeIntervalSince(loadStart)
                    ModelLoadTimes.record(id: "nemotron-3.5-coreml", seconds: actualDuration, firstCompile: false)
                    nemotronLoaded = true
                    isNemotronPreloading = false
                    nemotronPreloadStartedAt = nil
                    nemotronLoadTimerTask?.cancel()
                    nemotronLoadTimerTask = nil
                    nemotronLoadState = nil
                    loadingStatus = nil
                }
            }
        } catch is CancellationError {
            nemotronLoadTimerTask?.cancel()
            nemotronLoadTimerTask = nil
            nemotronLoadState = nil
            loadingStatus = nil
            return
        } catch {
            nemotronLoadTimerTask?.cancel()
            nemotronLoadTimerTask = nil
            nemotronLoadState = nil
            loadingStatus = nil
            noticeMessage = error.localizedDescription
            return
        }

        guard myGen == assistantVoiceGeneration else { return }

        let audioStream: AsyncStream<AudioFrame>
        do {
            audioStream = try await microphone.startCapture(
                enableVoiceProcessing: snapshot.enableVoiceProcessing,
                onLevel: { [weak self] level in self?.meter.updateLevel(level) },
                onIsolationChanged: { [weak self] state in self?.micIsolation = state }
            )
        } catch {
            noticeMessage = error.localizedDescription
            return
        }

        guard myGen == assistantVoiceGeneration else {
            microphone.stopCapture()
            if isRecording && settings.audioSource == .systemAudio {
                systemAudio?.ensureActiveIfCapturing()
            }
            return
        }

        isAssistantVoiceRecording = true
        let (asrFrames, continuation) = AsyncStream<AudioFrame>.makeStream()
        assistantVoiceASRContinuation = continuation

        assistantVoiceFeedTask = Task {
            for await frame in audioStream {
                if Task.isCancelled { break }
                continuation.yield(frame)
            }
            continuation.finish()
        }

        let asrEngine = snapshot.asrEngine
        let localeCode = snapshot.speechLocale
        let idleSec = snapshot.clampedNemotronIdleSeconds
        let vadOn = snapshot.nonStreamingVAD
        let segSec = snapshot.nonStreamingSegmentSeconds
        let nemotronRef = self.nemotron

        assistantVoiceTask = Task { [weak self] in
            let emit: TranscriptEmit = { [weak self] text, _, isFinal in
                await self?.handleAssistantVoiceTranscript(text: text, isFinal: isFinal)
            }
            do {
                switch asrEngine {
                case .apple:
                    try await AppleSpeechASR.run(frames: asrFrames, localeCode: localeCode, emit: emit)
                case .nemotron:
                    try await nemotronRef.run(frames: asrFrames, language: localeCode, idleFinalizeSeconds: idleSec, emit: emit)
                default:
                    guard let model = asrEngine.nonStreamingModel else { break }
                    try await self?.loadNonStreamingModel(asrEngine)
                    try await model.run(frames: asrFrames, language: localeCode,
                                        profile: model.liveProfile(useVAD: vadOn, segmentSeconds: segSec, adaptive: snapshot.adaptivePerformance, forceWhenCritical: snapshot.forceEaseOffWhenCritical),
                                        emit: emit)
                }
            } catch is CancellationError {
                // Normal stop
            } catch {
                self?.noticeMessage = error.localizedDescription
            }
        }
    }

    public func stopAssistantVoiceInput() async {
        stopAssistantVoiceInputSync()
    }

    private func stopAssistantVoiceInputSync() {
        assistantVoiceGeneration += 1
        PerfLog.shared.endTranscription(.voiceInput)
        nemotronLoadTimerTask?.cancel()
        nemotronLoadTimerTask = nil
        if !isStartingOrStopping {
            nemotronLoadState = nil
            loadingStatus = nil
        }
        guard isAssistantVoiceRecording else { return }
        microphone?.stopCapture()
        if isRecording && settings.audioSource == .systemAudio {
            systemAudio?.ensureActiveIfCapturing()
        }
        meter.micLevel = 0
        assistantVoiceFeedTask?.cancel()
        assistantVoiceFeedTask = nil
        assistantVoiceASRContinuation?.finish()
        assistantVoiceASRContinuation = nil
        assistantVoiceTask?.cancel()
        assistantVoiceTask = nil
        isAssistantVoiceRecording = false
    }

    private func handleAssistantVoiceTranscript(text: String, isFinal: Bool) {
        let cleaned = text.clean
        guard !cleaned.isEmpty else { return }
        if isFinal {
            assistantVoiceFinalChunks.append(cleaned)
            questionInput = Self.joinSpokenParts(prefix: assistantVoicePrefixText, chunks: assistantVoiceFinalChunks, partial: nil)
        } else {
            questionInput = Self.joinSpokenParts(prefix: assistantVoicePrefixText, chunks: assistantVoiceFinalChunks, partial: cleaned)
        }
    }

    private static func joinSpokenParts(prefix: String, chunks: [String], partial: String?) -> String {
        var all = [String]()
        if !prefix.isEmpty { all.append(prefix) }
        all.append(contentsOf: chunks)
        if let partial, !partial.isEmpty { all.append(partial) }
        return all.joined(separator: " ")
    }

    // MARK: - Standalone Text Translation & Press-and-Hold Real-Time Voice Input

    public func toggleTextVoiceInput(engine: TranslatorEngine) {
        if isTextVoiceRecording {
            Task { await stopTextVoiceInput() }
        } else {
            Task { await startTextVoiceInput(engine: engine) }
        }
    }

    public func updateTextVoiceEngine(_ engine: TranslatorEngine) {
        guard engine != .off else { return }
        textVoiceActiveEngine = engine
        if let coord = textVoiceCoordinator {
            var next = settings
            next.translatorEngine = engine
            coord.updateSettings(next)
        }
    }

    public func startTextVoiceInput(engine: TranslatorEngine) async {
        guard !isTextVoiceRecording, !isStartingOrStopping else { return }
        if needsGPUStartConfirmation(.textVoice(engine)) { return }
        if isAssistantVoiceRecording {
            stopAssistantVoiceInputSync()
        }
        if isRecording {
            await stopRecording()
        }
        guard let microphone else {
            noticeMessage = tr("麦克风模块未连接。", en: "Microphone unavailable.", in: lang)
            return
        }

        let effectiveEngine: TranslatorEngine = (engine == .off) ? (hyMT.isInstalled ? .hyMT : .apple) : engine
        let snapshot = settings
        if snapshot.asrEngine == .nemotron && !nemotron.isInstalled {
            noticeMessage = tr("请先在「设置 → 本地模型」下载 Nemotron 3.5 模型，或切换为 Apple 语音。", en: "Download Nemotron 3.5 in Settings → Local Models, or switch to Apple Speech.", in: lang)
            return
        }
        if let problem = nonStreamingStartProblem(snapshot.asrEngine, locale: snapshot.speechLocale) {
            noticeMessage = problem
            return
        }
        if effectiveEngine == .hyMT && !hyMT.isInstalled {
            noticeMessage = tr("本地 AI 翻译模型尚未下载，请前往设置下载，或选择 Apple 翻译 / 在线 AI。", en: "Local AI translation model is not downloaded. Download it in Settings or pick Apple Translate / Online AI.", in: lang)
            return
        }
        if effectiveEngine == .openAICompatible && snapshot.onlineTranslator.model.clean.isEmpty {
            noticeMessage = tr("请先在「设置 → AI 联网 / 局域网翻译」配置并验证模型。", en: "Configure and verify a model in Settings → Online / LAN AI Translate first.", in: lang)
            return
        }

        textVoiceGeneration += 1
        let myGen = textVoiceGeneration
        noticeMessage = nil
        PerfLog.shared.beginTranscription(.voiceInput, model: snapshot.asrEngine.title(in: lang),
                                          context: perfContext(snapshot, translate: false))
        missingAppleLanguagePack = nil
        textTranslateTask?.cancel()
        textVoiceActiveEngine = effectiveEngine
        textVoiceFinalLines = textInput.clean.isEmpty ? [] : [textInput.clean]
        textVoiceFinalTranslations = textOutput.clean.isEmpty ? [] : [textOutput.clean]
        let targetLocalModel = resolvedLocalTranslationModel

        do {
            if snapshot.asrEngine == .nemotron {
                let alreadyLoaded = await nemotron.isLoaded
                if alreadyLoaded {
                    nemotronLoaded = true
                } else {
                    let estimated = nemotronEstimatedLoadSeconds
                    let loadStart = nemotronPreloadStartedAt ?? Date()
                    nemotronPreloadStartedAt = loadStart
                    let initialElapsed = max(0, Date().timeIntervalSince(loadStart))
                    nemotronLoadState = NemotronLoadState(startedAt: loadStart, elapsedSeconds: initialElapsed, estimatedSeconds: estimated)
                    loadingStatus = tr("正在加载 Nemotron 3.5 模型…", en: "Loading Nemotron 3.5 model...", in: lang)

                    nemotronLoadTimerTask?.cancel()
                    nemotronLoadTimerTask = Task { [weak self] in
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .milliseconds(200))
                            guard let self, self.nemotronLoadState != nil else { break }
                            self.nemotronLoadState?.elapsedSeconds = Date().timeIntervalSince(loadStart)
                        }
                    }

                    _ = try await nemotron.preload()
                    let actualDuration = Date().timeIntervalSince(loadStart)
                    ModelLoadTimes.record(id: "nemotron-3.5-coreml", seconds: actualDuration, firstCompile: false)
                    nemotronLoaded = true
                    isNemotronPreloading = false
                    nemotronPreloadStartedAt = nil
                    nemotronLoadTimerTask?.cancel()
                    nemotronLoadTimerTask = nil
                    nemotronLoadState = nil
                    loadingStatus = nil
                }
            }
            guard myGen == textVoiceGeneration else { return }

            if effectiveEngine == .hyMT {
                loadingStatus = trf("正在加载 {0}…", en: "Loading {0}...", targetLocalModel.displayName, in: lang)
                try await hyMT.ensureLoaded(targetLocalModel)
                loadedLocalModel = targetLocalModel
                hyMTLoaded = true
                loadingStatus = nil
            }
        } catch is CancellationError {
            nemotronLoadTimerTask?.cancel()
            nemotronLoadTimerTask = nil
            nemotronLoadState = nil
            loadingStatus = nil
            return
        } catch {
            nemotronLoadTimerTask?.cancel()
            nemotronLoadTimerTask = nil
            nemotronLoadState = nil
            loadingStatus = nil
            if myGen == textVoiceGeneration {
                noticeMessage = error.localizedDescription
            }
            return
        }

        guard myGen == textVoiceGeneration else { return }

        let audioStream: AsyncStream<AudioFrame>
        do {
            audioStream = try await microphone.startCapture(
                enableVoiceProcessing: snapshot.enableVoiceProcessing,
                onLevel: { [weak self] level in self?.meter.updateLevel(level) },
                onIsolationChanged: { [weak self] state in self?.micIsolation = state }
            )
        } catch {
            if myGen == textVoiceGeneration {
                noticeMessage = error.localizedDescription
            }
            return
        }

        guard myGen == textVoiceGeneration else {
            microphone.stopCapture()
            return
        }

        var tvSettings = snapshot
        tvSettings.translatorEngine = effectiveEngine
        let hyMTRef = self.hyMT
        let appleRef = self.appleTranslation

        // Local AI translates in real time without waiting for sentence break; Online AI follows user's committed-only setting!
        let coord = TranslationCoordinator(
            settings: tvSettings,
            flushDelaySeconds: 2.0,
            forceLiveLocalAI: true,
            translator: { text, s in
                switch s.translatorEngine {
                case .off: return ""
                case .apple:
                    return try await appleRef.translate(
                        text,
                        sourceHint: s.appleSourceLanguage,
                        speechLocale: s.speechLocale,
                        target: s.targetLanguage,
                        uiLang: s.resolvedLanguage
                    )
                case .hyMT:
                    let model = hyMTRef.isInstalled(s.localTranslationModel)
                        ? s.localTranslationModel
                        : (hyMTRef.installedModels.first ?? s.localTranslationModel)
                    return try await hyMTRef.translate(text, targetLanguage: s.targetLanguage, model: model)
                case .appleIntelligence:
                    return try await AppleIntelligenceEngine.translate(text, sourceHint: s.appleSourceLanguage, target: s.targetLanguage)
                case .openAICompatible:
                    return try await OpenAICompatibleTranslator.translate(text, settings: s)
                }
            },
            onOutput: { [weak self] translated, _, isFinal in
                guard let self else { return }
                let cleaned = translated.clean
                guard !cleaned.isEmpty else { return }
                self.missingAppleLanguagePack = nil
                if isFinal {
                    self.textVoiceFinalTranslations.append(cleaned)
                    self.textOutput = self.textVoiceFinalTranslations.joined(separator: "\n")
                } else {
                    let parts = self.textVoiceFinalTranslations + [cleaned]
                    self.textOutput = parts.joined(separator: "\n")
                }
            },
            onError: { [weak self] error in
                guard let self else { return }
                if let missing = error as? AppleTranslationMissingPackError {
                    self.missingAppleLanguagePack = missing.packInfo
                } else {
                    self.noticeMessage = error.localizedDescription
                }
            }
        )
        textVoiceCoordinator = coord
        isTextVoiceRecording = true

        let (asrFrames, continuation) = AsyncStream<AudioFrame>.makeStream()
        textVoiceASRContinuation = continuation

        textVoiceFeedTask = Task {
            for await frame in audioStream {
                if Task.isCancelled { break }
                continuation.yield(frame)
            }
            continuation.finish()
        }

        let asrEngine = snapshot.asrEngine
        let localeCode = snapshot.speechLocale
        let idleSec = snapshot.clampedNemotronIdleSeconds
        let vadOn = snapshot.nonStreamingVAD
        let segSec = snapshot.nonStreamingSegmentSeconds
        let nemotronRef = self.nemotron

        textVoiceTask = Task { [weak self] in
            let emit: TranscriptEmit = { [weak self] text, time, isFinal in
                await self?.handleTextVoiceTranscript(text: text, time: time, isFinal: isFinal)
            }
            do {
                switch asrEngine {
                case .apple:
                    try await AppleSpeechASR.run(frames: asrFrames, localeCode: localeCode, emit: emit)
                case .nemotron:
                    try await nemotronRef.run(frames: asrFrames, language: localeCode, idleFinalizeSeconds: idleSec, emit: emit)
                default:
                    guard let model = asrEngine.nonStreamingModel else { break }
                    try await self?.loadNonStreamingModel(asrEngine)
                    try await model.run(frames: asrFrames, language: localeCode,
                                        profile: model.liveProfile(useVAD: vadOn, segmentSeconds: segSec, adaptive: snapshot.adaptivePerformance, forceWhenCritical: snapshot.forceEaseOffWhenCritical),
                                        emit: emit)
                }
            } catch is CancellationError {
                // Normal stop
            } catch {
                self?.noticeMessage = error.localizedDescription
            }
        }
    }

    public func stopTextVoiceInput() async {
        textVoiceGeneration += 1
        PerfLog.shared.endTranscription(.voiceInput)
        nemotronLoadTimerTask?.cancel()
        nemotronLoadTimerTask = nil
        if !isStartingOrStopping {
            nemotronLoadState = nil
            loadingStatus = nil
        }
        guard isTextVoiceRecording else { return }
        microphone?.stopCapture()
        meter.micLevel = 0
        textVoiceFeedTask?.cancel()
        textVoiceFeedTask = nil
        textVoiceASRContinuation?.finish()
        textVoiceASRContinuation = nil
        textVoiceTask?.cancel()
        textVoiceTask = nil
        await textVoiceCoordinator?.finish()
        textVoiceCoordinator = nil
        isTextVoiceRecording = false
    }

    private func handleTextVoiceTranscript(text: String, time: Double, isFinal: Bool) {
        let cleaned = text.clean
        guard !cleaned.isEmpty else { return }
        if isFinal {
            textVoiceFinalLines.append(cleaned)
            textInput = textVoiceFinalLines.joined(separator: "\n")
            textVoiceCoordinator?.submit(Line(time: time, text: cleaned, partial: false))
        } else {
            textInput = (textVoiceFinalLines + [cleaned]).joined(separator: "\n")
            textVoiceCoordinator?.submit(Line(time: time, text: cleaned, partial: true))
        }
    }

    public func translateTextNow(engineOverride: TranslatorEngine? = nil) {
        let input = textInput.clean
        guard !input.isEmpty else {
            textOutput = ""
            return
        }

        let engine: TranslatorEngine
        if let engineOverride, engineOverride != .off {
            engine = engineOverride
        } else if settings.translatorEngine != .off {
            engine = settings.translatorEngine
        } else {
            engine = hyMT.isInstalled ? .hyMT : .apple
        }

        if engine == .hyMT && !hyMT.isInstalled {
            noticeMessage = tr("本地 AI 翻译模型尚未下载，请前往设置下载，或选择 Apple 翻译 / 在线 AI。", en: "Local AI translation model is not downloaded. Download it in Settings or pick Apple Translate / Online AI.", in: lang)
            return
        }

        textTranslateTask?.cancel()
        isTextTranslating = true
        textOutput = ""
        noticeMessage = nil
        missingAppleLanguagePack = nil

        let snapshot = settings
        textTranslateTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isTextTranslating = false
                self.textTranslateTask = nil
            }
            do {
                if engine == .hyMT && !self.isRecording && !self.isTextVoiceRecording && !self.isAssistantVoiceRecording && !MemoryGuard.canSafelyLoadHyMT() {
                    self.cancelNemotronBackgroundPreload()
                    await self.nemotron.release()
                    self.nemotronLoaded = false
                }
                let translated: String
                switch engine {
                case .apple, .off:
                    translated = try await self.appleTranslation.translate(
                        input,
                        sourceHint: "auto",
                        speechLocale: snapshot.speechLocale,
                        target: snapshot.targetLanguage,
                        uiLang: snapshot.resolvedLanguage
                    )
                    self.textOutput = translated
                case .hyMT:
                    let targetLocalModel = self.resolvedLocalTranslationModel
                    let sentences = TranslationSentenceStitcher.splitSentences(input, softClauseLimit: snapshot.clampedSoftClauseLimit)
                    var results = [String]()
                    for sentence in sentences {
                        try Task.checkCancellation()
                        let basePrefix = results.isEmpty ? "" : results.joined(separator: " ") + " "
                        self.textOutput = basePrefix
                        let part = try await self.hyMT.translate(sentence, targetLanguage: snapshot.targetLanguage, model: targetLocalModel) { chunk in
                            Task { @MainActor in self.textOutput += chunk }
                        }
                        results.append(part)
                        self.textOutput = results.joined(separator: " ")
                    }
                    translated = results.joined(separator: " ")
                    self.textOutput = translated
                    await self.refreshLoadedFlags()
                case .appleIntelligence:
                    translated = try await AppleIntelligenceEngine.translate(input, sourceHint: "auto", target: snapshot.targetLanguage)
                    self.textOutput = translated
                case .openAICompatible:
                    let sentences = TranslationSentenceStitcher.splitSentences(input, softClauseLimit: snapshot.clampedSoftClauseLimit)
                    var results = [String]()
                    for sentence in sentences {
                        try Task.checkCancellation()
                        let part = try await OpenAICompatibleTranslator.translate(sentence, settings: snapshot)
                        results.append(part)
                        self.textOutput = results.joined(separator: " ")
                    }
                    translated = results.joined(separator: " ")
                    self.textOutput = translated
                }

                if !translated.clean.isEmpty {
                    let entry = TextTranslationEntry(
                        sourceText: input,
                        translatedText: translated.clean,
                        targetLanguage: snapshot.targetLanguage,
                        engine: engine
                    )
                    self.textHistory.insert(entry, at: 0)
                    if self.textHistory.count > 40 {
                        self.textHistory = Array(self.textHistory.prefix(40))
                    }
                    try? self.store.saveTextHistory(self.textHistory)
                }
            } catch is CancellationError {
                // Cancelled
            } catch let missing as AppleTranslationMissingPackError {
                self.missingAppleLanguagePack = missing.packInfo
            } catch {
                self.noticeMessage = error.localizedDescription
            }
        }
    }

    public func clearTextHistory() {
        textHistory.removeAll()
        try? store.saveTextHistory([])
    }

    // MARK: - History Records Management

    public func refreshRecords() {
        recordsRefreshTask?.cancel()
        let storeRef = store
        recordsRefreshTask = Task { [weak self] in
            let loaded = await Task.detached(priority: .userInitiated) {
                (try? storeRef.listRecords()) ?? []
            }.value
            guard let self, !Task.isCancelled else { return }
            self.records = loaded
        }
    }

    public func deleteRecord(_ record: Record) {
        try? store.deleteRecord(record)
        refreshRecords()
    }

    public func deleteRecords(ids: Set<UUID>) {
        for rec in records where ids.contains(rec.id) {
            try? store.deleteRecord(rec)
        }
        refreshRecords()
    }

    public func toggleFlag(for record: Record) {
        var updated = record
        updated.isFlagged.toggle()
        try? store.saveRecord(updated)
        refreshRecords()
    }

    public func hasAudioFile(for record: Record) -> Bool {
        FileManager.default.fileExists(atPath: store.audioURL(for: record).path)
    }

    public func renameRecord(_ record: Record, title: String) {
        var updated = record
        updated.title = title.clean
        try? store.saveRecord(updated)
        refreshRecords()
    }

    public func loadLines(for record: Record) -> [Line] {
        ordered(store.readRows(Line.self, name: "transcript", from: record))
    }

    public func loadTranslations(for record: Record) -> [Line] {
        ordered(store.readRows(Line.self, name: "translations", from: record))
    }

    public func loadReplies(for record: Record) -> [Reply] {
        store.readRows(Reply.self, name: "replies", from: record)
    }

    // MARK: - Local Model Downloads (Zero Bundled Weights)

    public func refreshModelStates() {
        guard !isScreenshotDemoMode else { return }
        modelStateRefreshTask?.cancel()
        SpeechActivity.preload()
        let nemotronRef = nemotron
        let hyMTRef = hyMT
        modelStateRefreshTask = Task { [weak self] in
            let modelsRoot = self?.store.modelsDirectory
            let state = await Task.detached(priority: .userInitiated) {
                // Free the space of removed models (e.g. the 4.3 GB Core ML Cohere 2B).
                if let modelsRoot {
                    for name in CohereCoreMLEngine.retiredModelFolders {
                        let folder = modelsRoot.appendingPathComponent(name, isDirectory: true)
                        if FileManager.default.fileExists(atPath: folder.path) { try? FileManager.default.removeItem(at: folder) }
                    }
                }
                let nInstalled = nemotronRef.isInstalled
                let nBytes: Int64 = nInstalled ? nemotronRef.installedSizeBytes : 0
                let nIncomplete: Int64 = nInstalled ? 0 : nemotronRef.incompleteDownloadBytes
                var nonStreaming = [ASREngine: (Bool, Int64, Int64)]()
                for engine in ASREngine.nonStreamingCases {
                    guard let model = engine.nonStreamingModel else { continue }
                    let installed = model.isInstalled
                    nonStreaming[engine] = (installed, installed ? model.installedSizeBytes : 0,
                                            installed ? 0 : model.incompleteDownloadBytes)
                }
                var installedSet = Set<LocalAIModelID>()
                var visionSet = Set<LocalAIModelID>()
                var sizes = [LocalAIModelID: Int64]()
                var incompleteMap = [LocalAIModelID: PartialDownloadProgress]()
                for m in LocalAIModelID.allCases {
                    if hyMTRef.isInstalled(m) {
                        installedSet.insert(m)
                        sizes[m] = hyMTRef.installedSizeBytes(m)
                        if hyMTRef.isVisionInstalled(m) {
                            visionSet.insert(m)
                        }
                    } else {
                        sizes[m] = 0
                    }
                    if let partial = hyMTRef.incompleteDownloadProgress(for: m) {
                        incompleteMap[m] = partial
                    }
                }
                let totalBytes = sizes.values.reduce(0, +)
                return (nInstalled, nBytes, nIncomplete, installedSet, visionSet, sizes, incompleteMap, totalBytes, nonStreaming)
            }.value
            guard let self, !Task.isCancelled else { return }
            self.nemotronInstalled = state.0
            self.nemotronSizeBytes = state.1
            self.nemotronIncompleteBytes = state.2
            self.installedLocalModels = state.3
            self.installedLocalVisionModels = state.4
            self.localModelSizes = state.5
            self.incompleteLocalModels = state.6
            self.hyMTInstalled = !state.3.isEmpty
            self.hyMTSizeBytes = state.7
            for (engine, value) in state.8 {
                var status = self.nonStreamingStatus[engine] ?? NonStreamingModelStatus()
                status.installed = value.0
                status.sizeBytes = value.1
                status.incompleteBytes = value.2
                if self.nonStreamingStatus[engine] != status { self.nonStreamingStatus[engine] = status }
            }
            await self.refreshLoadedFlags()
            // Selected models load in the background at launch, saving the cold start.
            self.startNonStreamingPreloadIfNeeded()

            // Auto-preload Nemotron in background on app launch / model refresh when selected!
            if self.settings.asrEngine == .nemotron && state.0 && !self.nemotronLoaded {
                self.startNemotronBackgroundPreloadIfNeeded()
            }
        }
    }

    public func downloadNemotron() {
        guard !nemotronDownloading else { return }
        ModelLoadFailures.reset(Self.loadKey(.nemotron))
        let resuming = nemotronIncompleteBytes > 0
        nemotronDownloading = true
        nemotronProgress = resuming ? min(0.95, Double(nemotronIncompleteBytes) / 600_000_000.0) : 0
        nemotronStage = resuming
            ? tr("继续下载 Nemotron 3.5…", en: "Resuming Nemotron 3.5 download...", in: lang)
            : tr("准备下载 Nemotron 3.5…", en: "Preparing Nemotron 3.5 download...", in: lang)
        noticeMessage = nil

        nemotronDownloadTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.nemotronDownloading = false
                self.nemotronDownloadTask = nil
                self.refreshModelStates()
            }
            do {
                let source = self.settings.modelDownloadSource
                try await self.nemotron.download(source: source, onProgress: DownloadProgressThrottle.wrap({ [weak self] frac, msg in
                    Task { @MainActor in
                        self?.nemotronProgress = frac
                        self?.nemotronStage = msg
                    }
                }))
            } catch is CancellationError {
                self.nemotronStage = tr("已暂停下载", en: "Download paused", in: self.lang)
            } catch {
                self.noticeMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Non-streaming speech models (Cohere Transcribe 2.0, …)

    /// A GPU speech model (Cohere 2B) is selected and the advanced setting keeps on-device AI off meanwhile:
    /// local AI (llama.cpp) and Apple Intelligence translation / Q&A are unavailable.
    public var gpuSpeechBlocksOnDeviceAI: Bool {
        settings.blockLocalAIWithGPUSpeech && settings.liveSpeechUsesGPU
    }

    /// AI translation backends that can be picked now.
    public var selectableAIBackends: [AITranslationBackend] {
        let all = AITranslationBackend.selectableCases
        return gpuSpeechBlocksOnDeviceAI ? all.filter { $0 == .openAICompatible } : all
    }

    /// GPU speech model selected: the speech engine is never changed; on-device AI translation (local AI or
    /// Apple Intelligence) switches to Apple Translate, with a notice.
    private func enforceGPUSpeechExclusivity(_ old: Settings) {
        guard gpuSpeechBlocksOnDeviceAI,
              settings.translatorEngine == .hyMT || settings.translatorEngine == .appleIntelligence else { return }
        if settings.asrEngine == old.asrEngine {
            // The user chose AI translation while a GPU model is selected: online AI is the AI backend left.
            settings.aiTranslationBackend = .openAICompatible
            settings.translatorEngine = .openAICompatible
            if settings.onlineTranslator.model.clean.isEmpty {
                noticeMessage = tr("请先在「设置 → AI 联网 / 局域网翻译」配置并验证模型。", en: "Configure and verify a model in Settings → Online / LAN AI Translation first.", in: lang)
            }
            return
        }
        settings.translatorCategory = .apple
        noticeMessage = trf("{0} 使用 GPU，不能同时使用本地 AI 和 Apple 智能，翻译已切换为 Apple 翻译。",
                            en: "{0} uses the GPU, so local AI and Apple Intelligence are off. Translation switched to Apple Translate.",
                            (settings.liveNonStreamingEngine ?? settings.asrEngine).title(in: lang), in: lang)
    }

    public func status(of engine: ASREngine) -> NonStreamingModelStatus {
        nonStreamingStatus[engine] ?? NonStreamingModelStatus()
    }

    /// Installed check for any engine (Apple Speech needs no download).
    public func isSpeechEngineInstalled(_ engine: ASREngine) -> Bool {
        switch engine {
        case .apple: return true
        case .nemotron: return nemotronInstalled
        default: return status(of: engine).installed
        }
    }

    /// Why a non-streaming engine can't start for this language right now (nil = fine, or not such an engine).
    /// Key of a speech model's load in ModelLoadRun / ModelLoadFailures.
    static func loadKey(_ engine: ASREngine) -> String {
        switch engine {
        case .nemotron: return "nemotron-3.5-coreml"
        default: return engine.nonStreamingModel?.info.id ?? engine.spec.id
        }
    }

    private func nonStreamingStartProblem(_ engine: ASREngine, locale: String) -> String? {
        guard let model = engine.nonStreamingModel else { return nil }
        let name = model.info.displayName
        if ModelLoadFailures.isBlocked(model.info.id) { return ModelLoadFailures.message(name) }
        if !model.isInstalled {
            return trf("请先在「设置」中下载 {0} 模型，或切换为其他识别引擎。", en: "Download {0} in Settings first, or switch engines.", name, in: lang)
        }
        if !model.supports(languageCode: locale) {
            return trf("{0} 不支持这种语言，请换一种语言或使用 Nemotron。", en: "{0} doesn't support this language. Pick another language or use Nemotron.", name, in: lang)
        }
        if model.info.usesGPU && isInBackground {
            return trf("{0} 使用 GPU，只能在前台运行。", en: "{0} uses the GPU and only runs in the foreground.", name, in: lang)
        }
        return nil
    }

    private func updateStatus(_ engine: ASREngine, _ change: (inout NonStreamingModelStatus) -> Void) {
        var status = self.status(of: engine)
        change(&status)
        if nonStreamingStatus[engine] != status { nonStreamingStatus[engine] = status }
    }

    public func downloadNonStreamingModel(_ engine: ASREngine) {
        guard let model = engine.nonStreamingModel, nonStreamingDownloadTasks[engine] == nil else { return }
        ModelLoadFailures.reset(model.info.id)
        let current = status(of: engine)
        let expected = Double(max(1, model.expectedSizeBytes))
        updateStatus(engine) {
            $0.downloading = true
            $0.progress = current.incompleteBytes > 0 ? min(0.95, Double(current.incompleteBytes) / expected) : 0
            $0.stage = trf("准备下载 {0}…", en: "Preparing {0} download...", model.info.displayName, in: lang)
        }
        noticeMessage = nil
        nonStreamingDownloadTasks[engine] = Task { [weak self] in
            guard let self else { return }
            defer {
                self.updateStatus(engine) { $0.downloading = false }
                self.nonStreamingDownloadTasks[engine] = nil
                self.refreshModelStates()
            }
            do {
                try await model.download(source: self.settings.modelDownloadSource, onProgress: DownloadProgressThrottle.wrap({ [weak self] frac, msg in
                    Task { @MainActor in
                        self?.updateStatus(engine) { $0.progress = frac; $0.stage = msg }
                    }
                }))
            } catch {
                if error is CancellationError || ModelDownloadEndpoint.isUserCancellation(error) {
                    self.updateStatus(engine) { $0.stage = tr("已暂停下载", en: "Download paused", in: self.lang) }
                } else {
                    self.noticeMessage = error.localizedDescription
                }
            }
        }
    }

    public func cancelNonStreamingDownload(_ engine: ASREngine) {
        nonStreamingDownloadTasks[engine]?.cancel()
    }

    public func deleteNonStreamingModel(_ engine: ASREngine) {
        guard let model = engine.nonStreamingModel, !isRecording, !isImporting, !isReTranscribing else { return }
        ModelLoadFailures.reset(model.info.id)
        let activeTask = nonStreamingDownloadTasks[engine]
        activeTask?.cancel()
        if nonStreamingPreloadTask?.engine == engine {
            nonStreamingPreloadTask?.task.cancel()
            nonStreamingPreloadTask = nil
            nonStreamingLoadState = nil
        }
        Task {
            _ = await activeTask?.value
            try? await model.removeModel()
            updateStatus(engine) { $0.loaded = false }
            refreshModelStates()
            refreshMemory()
        }
    }

    /// Loads the model with the shared load timer and first-compile card; concurrent callers share one load.
    private func loadNonStreamingModel(_ engine: ASREngine) async throws {
        guard let model = engine.nonStreamingModel else { return }
        if await model.isLoaded {
            updateStatus(engine) { $0.loaded = true }
            return
        }
        if let pending = nonStreamingPreloadTask, pending.engine == engine {
            await pending.task.value
            if await model.isLoaded {
                updateStatus(engine) { $0.loaded = true }
                return
            }
        }
        try await performNonStreamingLoad(engine, model)
    }

    private func performNonStreamingLoad(_ engine: ASREngine, _ model: any NonStreamingSpeechModel) async throws {
        let info = model.info
        let loadStarted = Date()
        let firstCompile = !FirstCompileMonitor.isWarm(info.compileKind)
        defer { PerfLog.shared.noteLoad(seconds: Date().timeIntervalSince(loadStarted), firstCompile: firstCompile) }
        try await ModelLoadRun.perform(
            id: info.id, name: info.displayName, compileKind: info.compileKind,
            update: { [weak self] state in self?.nonStreamingLoadState = state }
        ) {
            try await model.load()
        }
        updateStatus(engine) { $0.loaded = true }
        refreshMemory()
    }

    /// Loads the selected non-streaming model in the background (at launch and when selected).
    public func startNonStreamingPreloadIfNeeded() {
        guard let engine = settings.liveNonStreamingEngine else { return }
        guard !isScreenshotDemoMode, let model = engine.nonStreamingModel, model.isInstalled,
              !status(of: engine).loaded, nonStreamingPreloadTask == nil else { return }
        // GPU work is not allowed in the background.
        if model.info.usesGPU && isInBackground { return }
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                if await model.isLoaded {
                    self.updateStatus(engine) { $0.loaded = true }
                } else {
                    try await self.performNonStreamingLoad(engine, model)
                }
            } catch is CancellationError {
            } catch {
                // A GPU model interrupted by going to the background reloads on return; no error then.
                if !(model.info.usesGPU && self.isInBackground) { self.noticeMessage = error.localizedDescription }
            }
            self.nonStreamingPreloadTask = nil
        }
        nonStreamingPreloadTask = (engine, task)
    }

    private func releaseNonStreamingModels(except keep: ASREngine?) {
        if let pending = nonStreamingPreloadTask, pending.engine != keep {
            pending.task.cancel()
            nonStreamingPreloadTask = nil
            nonStreamingLoadState = nil
        }
        for engine in ASREngine.nonStreamingCases where engine != keep && status(of: engine).loaded {
            guard let model = engine.nonStreamingModel else { continue }
            Task {
                await model.release()
                updateStatus(engine) { $0.loaded = false }
                refreshMemory()
            }
        }
    }

    public func cancelNemotronDownload() {
        nemotronDownloadTask?.cancel()
    }

    public func deleteNemotron() {
        guard !isRecording, !isImporting, !isReTranscribing else { return }
        ModelLoadFailures.reset(Self.loadKey(.nemotron))
        let activeTask = nemotronDownloadTask
        activeTask?.cancel()
        cancelNemotronBackgroundPreload()
        Task {
            _ = await activeTask?.value
            try? await nemotron.removeModel()
            nemotronLoaded = false
            nemotronIncompleteBytes = 0
            refreshModelStates()
            refreshMemory()
        }
    }

    public func downloadLocalModel(_ model: LocalAIModelID) {
        guard downloadingLocalModel == nil else { return }
        ModelLoadFailures.reset(model.rawValue)
        let existingPartial = incompleteLocalModels[model]
        downloadingLocalModel = model
        hyMTDownloading = true
        hyMTProgress = existingPartial?.fraction ?? 0
        hyMTStage = existingPartial != nil
            ? trf("继续下载 {0}…", en: "Resuming {0} download...", model.displayName, in: lang)
            : trf("准备下载 {0}…", en: "Preparing {0} download...", model.displayName, in: lang)
        noticeMessage = nil

        hyMTDownloadTask = Task { [weak self] in
            guard let self else { return }
            var succeeded = false
            defer {
                // Settle the final state in one synchronous step before clearing `downloadingLocalModel`,
                // so views never see an in-between state where the model is neither downloading,
                // installed nor partial (the async refresh below only confirms it).
                if self.hyMT.isInstalled(model) {
                    self.installedLocalModels.insert(model)
                    self.incompleteLocalModels[model] = nil
                } else if let partial = self.hyMT.incompleteDownloadProgress(for: model) {
                    self.incompleteLocalModels[model] = partial
                }
                self.downloadingLocalModel = nil
                self.hyMTDownloading = false
                self.hyMTDownloadTask = nil
                if succeeded {
                    if !self.installedLocalModels.contains(self.settings.localTranslationModel) {
                        self.settings.localTranslationModel = model
                    }
                    if !self.installedLocalModels.contains(self.settings.localQAModel) {
                        self.settings.localQAModel = model
                    }
                }
                self.refreshModelStates()
            }
            do {
                let source = self.settings.modelDownloadSource
                try await self.hyMT.download(model, source: source, onProgress: DownloadProgressThrottle.wrap({ [weak self] frac, msg in
                    Task { @MainActor in
                        self?.hyMTProgress = frac
                        self?.hyMTStage = msg
                    }
                }))
                succeeded = true
            } catch is CancellationError {
                self.hyMTStage = tr("已暂停下载", en: "Download paused", in: self.lang)
            } catch {
                self.noticeMessage = error.localizedDescription
            }
        }
    }

    public func cancelLocalModelDownload() {
        hyMTDownloadTask?.cancel()
        Task { await hyMT.cancelDownload(discardPartial: false) }
    }

    public func deleteLocalModel(_ model: LocalAIModelID) {
        guard !isRecording, !isImporting, !isReTranscribing, !isTextTranslating, !isAskingLLM else { return }
        ModelLoadFailures.reset(model.rawValue)
        let wasDownloadingThis = (downloadingLocalModel == model)
        let activeTask = wasDownloadingThis ? hyMTDownloadTask : nil
        Task {
            if wasDownloadingThis {
                await hyMT.cancelDownload(discardPartial: true)
                activeTask?.cancel()
                _ = await activeTask?.value
            }
            try? await hyMT.removeModel(model)
            let remaining = hyMT.installedModels
            if settings.localTranslationModel == model {
                settings.localTranslationModel = remaining.first ?? .hyMT3
            }
            if settings.localQAModel == model {
                settings.localQAModel = remaining.first ?? .hyMT3
            }
            if remaining.isEmpty && settings.useLocalHyMTForQA {
                settings.useLocalHyMTForQA = false
            }
            refreshModelStates()
            refreshMemory()
        }
    }

    public func downloadHyMT() {
        downloadLocalModel(.hyMT3)
    }

    public func cancelHyMTDownload() {
        cancelLocalModelDownload()
    }

    public func deleteHyMT() {
        deleteLocalModel(.hyMT3)
    }

    public func unloadHyMTNow() {
        Task {
            await hyMT.unload()
            await refreshLoadedFlags()
            refreshMemory()
        }
    }
}

#if DEBUG
public struct ScreenshotDemoState {
    public var settings: Settings
    public var isRecording: Bool
    public var elapsedSeconds: Double
    public var nemotronInstalled: Bool
    public var nemotronLoaded: Bool
    public var installedLocalModels: Set<LocalAIModelID>
    public var installedLocalVisionModels: Set<LocalAIModelID>
    public var localModelSizes: [LocalAIModelID: Int64]
    public var loadedLocalModel: LocalAIModelID?
    public var lines: [Line]
    public var translations: [Line]
    public var replies: [Reply]
    public var pendingImageData: Data?
    public var records: [Record]
    public var detailRecordLines: [Line]
    public var detailRecordTranslations: [Line]
    public var detailRecordReplies: [Reply]

    public init(
        settings: Settings,
        isRecording: Bool = false,
        elapsedSeconds: Double = 0,
        nemotronInstalled: Bool = true,
        nemotronLoaded: Bool = true,
        installedLocalModels: Set<LocalAIModelID> = [.hyMT3, .qwen35_2b, .qwen35_08b],
        installedLocalVisionModels: Set<LocalAIModelID> = [.qwen35_2b, .qwen35_08b],
        localModelSizes: [LocalAIModelID: Int64] = [
            .hyMT3: 1_348_432_160,
            .qwen35_2b: 1_949_063_104,
            .qwen35_08b: 737_504_352,
        ],
        loadedLocalModel: LocalAIModelID? = .qwen35_2b,
        lines: [Line] = [],
        translations: [Line] = [],
        replies: [Reply] = [],
        pendingImageData: Data? = nil,
        records: [Record] = [],
        detailRecordLines: [Line] = [],
        detailRecordTranslations: [Line] = [],
        detailRecordReplies: [Reply] = []
    ) {
        self.settings = settings
        self.isRecording = isRecording
        self.elapsedSeconds = elapsedSeconds
        self.nemotronInstalled = nemotronInstalled
        self.nemotronLoaded = nemotronLoaded
        self.installedLocalModels = installedLocalModels
        self.installedLocalVisionModels = installedLocalVisionModels
        self.localModelSizes = localModelSizes
        self.loadedLocalModel = loadedLocalModel
        self.lines = lines
        self.translations = translations
        self.replies = replies
        self.pendingImageData = pendingImageData
        self.records = records
        self.detailRecordLines = detailRecordLines
        self.detailRecordTranslations = detailRecordTranslations
        self.detailRecordReplies = detailRecordReplies
    }
}

public extension TranslateSession {
    /// Screenshot/design-review only: fills the manual Translate tab.
    func applyScreenshotTextDemo(input: String, output: String) {
        guard isScreenshotDemoMode else { return }
        textInput = input
        textOutput = output
    }

    func applyScreenshotDemo(_ state: ScreenshotDemoState) {
        isScreenshotDemoMode = true
        modelStateRefreshTask?.cancel()
        recordsRefreshTask?.cancel()
        nemotronBackgroundTimerTask?.cancel()
        nemotronBackgroundPreloadTask?.cancel()

        settings = state.settings
        L10n.current = state.settings.resolvedLanguage

        isRecording = state.isRecording
        meter.elapsedSeconds = state.elapsedSeconds
        meter.micLevel = state.isRecording ? 0.52 : 0.0

        nemotronInstalled = state.nemotronInstalled
        nemotronSizeBytes = state.nemotronInstalled ? 612_400_000 : 0
        nemotronLoaded = state.nemotronLoaded
        isNemotronPreloading = false

        installedLocalModels = state.installedLocalModels
        installedLocalVisionModels = state.installedLocalVisionModels
        localModelSizes = state.localModelSizes
        loadedLocalModel = state.loadedLocalModel
        hyMTInstalled = !state.installedLocalModels.isEmpty
        hyMTSizeBytes = state.localModelSizes.values.reduce(0, +)
        hyMTLoaded = state.loadedLocalModel != nil

        lines = state.lines
        livePartialLine = nil
        translations = state.translations
        livePartialTranslation = nil
        pendingUntranslatedText = ""
        replies = state.replies
        pendingImageData = state.pendingImageData

        if let first = state.records.first {
            try? store.createRecord(first)
            if !state.detailRecordLines.isEmpty {
                try? store.replaceRows(state.detailRecordLines, name: "transcript", in: first)
            }
            if !state.detailRecordTranslations.isEmpty {
                try? store.replaceRows(state.detailRecordTranslations, name: "translations", in: first)
            }
            if !state.detailRecordReplies.isEmpty {
                try? store.replaceRows(state.detailRecordReplies, name: "replies", in: first)
            }
            for rec in state.records.dropFirst() {
                try? store.createRecord(rec)
            }
        }
        records = state.records
    }
}
#endif
