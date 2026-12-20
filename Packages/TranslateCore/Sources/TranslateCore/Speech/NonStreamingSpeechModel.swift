import Foundation

/// Static description of a whole-utterance (non-streaming) speech model.
public struct NonStreamingModelInfo: Sendable {
    /// Stable key for persisted load times and first-compile state, e.g. "cohere-2.0-nano-coreml".
    public let id: String
    public let displayName: String
    /// Base language codes the model transcribes ("auto" is always accepted).
    public let languages: Set<String>
    /// Live pacing (Meeting Me 3.0 profiles): first preview, preview interval and cool-down, in ms.
    public let firstMS: Int
    public let intervalMS: Int
    public let cooldownMS: Int
    public let downloadSizeLabel: String
    /// Runs on the GPU (Metal). iOS forbids GPU work in the background, and the GPU is shared with the local
    /// AI (llama.cpp) models, so such a model is foreground-only and excludes local AI translation / Q&A.
    public let usesGPU: Bool
    /// Class of the first-load compile (see FirstCompileMonitor): each runtime caches its own compiled
    /// artifacts per app build and OS version.
    public let compileKind: String
    /// Returns word times: live transcription then commits a confirmed first sentence at a word boundary
    /// mid-utterance (Meeting Me 3.0's local agreement cut) instead of waiting for a pause or the length cap.
    public let wordTimestamps: Bool

    public init(id: String, displayName: String, languages: Set<String>, firstMS: Int, intervalMS: Int,
                cooldownMS: Int, downloadSizeLabel: String, usesGPU: Bool, compileKind: String,
                wordTimestamps: Bool = false) {
        self.id = id; self.displayName = displayName; self.languages = languages
        self.firstMS = firstMS; self.intervalMS = intervalMS; self.cooldownMS = cooldownMS
        self.downloadSizeLabel = downloadSizeLabel; self.usesGPU = usesGPU; self.compileKind = compileKind
        self.wordTimestamps = wordTimestamps
    }
}

/// A whole-utterance speech model. Live audio goes through NonStreamingASR (VAD, re-decode while speaking,
/// confirm at pauses, local agreement); files are decoded directly, once per pause-delimited chunk.
/// Every new non-streaming model only implements this protocol and registers in `NonStreamingModels`.
public protocol NonStreamingSpeechModel: Actor {
    nonisolated var info: NonStreamingModelInfo { get }
    nonisolated var isInstalled: Bool { get }
    nonisolated var installedSizeBytes: Int64 { get }
    nonisolated var expectedSizeBytes: Int64 { get }
    nonisolated var incompleteDownloadBytes: Int64 { get }
    var isLoaded: Bool { get }
    func download(source: ModelDownloadSource, onProgress: @escaping @Sendable (Double, String) -> Void) async throws
    func removeModel() async throws
    /// Loads and warms the model; concurrent calls share one load. The first load after an install,
    /// app update or OS update compiles for this device.
    func load() async throws
    func release() async
    /// One pass over at most ~35 s of 16 kHz mono audio. `language` nil = detect. `clean`: drop fillers,
    /// repetitions and false starts (Transcribe 2.0's clean transcript style); false = verbatim.
    func transcribe(samples: [Float], language: String?, clean: Bool) async throws -> NonStreamingASR.Result
}

extension NonStreamingSpeechModel {
    public func transcribe(samples: [Float], language: String?) async throws -> NonStreamingASR.Result {
        try await transcribe(samples: samples, language: language, clean: false)
    }

    public nonisolated func supports(languageCode code: String) -> Bool {
        code == "auto" || code.isEmpty || info.languages.contains(code.baseLanguage.lowercased())
    }

    public nonisolated func liveProfile(useVAD: Bool, segmentSeconds: Int, adaptive: Bool,
                                        forceWhenCritical: Bool) -> NonStreamingASR.Profile {
        NonStreamingASR.Profile(firstMS: info.firstMS, intervalMS: info.intervalMS, cooldownMS: info.cooldownMS,
                                wordTimestamps: info.wordTimestamps, useVAD: useVAD,
                                segmentSeconds: NonStreamingASR.clampedSeconds(segmentSeconds),
                                adaptive: adaptive, forceWhenCritical: forceWhenCritical)
    }

    /// Live transcription when `profile` is set; file transcription (no previews, no re-decoding) when nil.
    public nonisolated func run(frames: AsyncStream<AudioFrame>,
                                language: String,
                                profile: NonStreamingASR.Profile?,
                                warn: @escaping NonStreamingASR.Notice = { _ in },
                                commit: @escaping NonStreamingASR.Commit = { _, _ in },
                                speech: @escaping NonStreamingASR.Activity = { _ in },
                                clean: Bool = false,
                                emit: @escaping TranscriptEmit) async throws {
        let automatic = language == "auto" || language.isEmpty
        guard supports(languageCode: language) else {
            throw Failure(trf("{0} 不支持这种语言。", en: "{0} doesn't support this language.", info.displayName))
        }
        try await load()
        try Task.checkCancellation()
        let code: String? = automatic ? nil : language.baseLanguage.lowercased()
        let name = info.displayName
        try await NonStreamingASR.run(frames, profile: profile, automatic: automatic, emit: emit,
                                      commit: commit, warn: warn, speech: speech) { pcm, _ in
            let samples = pcm.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32768 } }
            let began = Date()
            let result = try await self.transcribe(samples: samples, language: code, clean: clean)
            PerfCounters.shared.addPass(Date().timeIntervalSince(began), audioSeconds: Double(samples.count) / 16000)
            #if DEBUG
            print(String(format: "NONSTREAMING_DECODE %@ audio=%.2fs took=%.0fms thermal=%d text=%@", name,
                         Double(samples.count) / 16000, Date().timeIntervalSince(began) * 1000,
                         ProcessInfo.processInfo.thermalState.rawValue, result.text))
            #endif
            return result
        }
    }
}

/// Registry: ASR engine → its non-streaming model. Add new whole-utterance models here.
public enum NonStreamingModels {
    public static func model(for engine: ASREngine) -> (any NonStreamingSpeechModel)? {
        switch engine {
        case .apple, .nemotron: return nil
        case .cohereNano: return CohereCoreMLEngine.shared
        case .cohere2BMLX: return Cohere2BMLXEngine.shared
        case .cohere2BGGUF: return Cohere2BGGUFEngine.shared
        }
    }
}

extension ASREngine {
    /// Whole-utterance model made live by re-decoding (NonStreamingASR); partial lines may be revised.
    public var isNonStreaming: Bool { NonStreamingModels.model(for: self) != nil }
    public var nonStreamingModel: (any NonStreamingSpeechModel)? { NonStreamingModels.model(for: self) }
    /// Runs on the GPU: foreground only, and local AI (llama.cpp) translation / Q&A is unavailable meanwhile.
    public var usesGPU: Bool { spec.usesGPU }
    public static var nonStreamingCases: [ASREngine] { allCases.filter(\.isNonStreaming) }

    /// Alternative builds of a model, listed under "Other models" in Settings (the MLX Transcribe 2.0).
    public var isAlternativeBuild: Bool { spec.isAlternativeBuild }

    /// Engines offered in pickers: alternative builds only once downloaded.
    public static var selectableCases: [ASREngine] {
        allCases.filter { !$0.isAlternativeBuild || ($0.nonStreamingModel?.isInstalled ?? false) }
    }

    /// Detects the language itself ("auto").
    public var supportsAutoLanguage: Bool { spec.speech?.autoLanguage ?? false }

    /// Base language codes the engine transcribes; nil = Apple Speech, whose on-device list is queried at runtime.
    public var speechLanguageBases: Set<String>? { spec.languageSet }

    /// System load while it runs (nil: Apple Speech, negligible).
    public var pressure: ModelSpec.Pressure? { spec.pressure }

    /// May keep running with the app in the background.
    public var runsInBackground: Bool { spec.speech?.background ?? false }

    /// Has a clean transcript style (drops fillers, repetitions, false starts).
    public var supportsCleanTranscript: Bool { spec.speech?.cleanTranscript == true }

    /// Can re-transcribe finished sentences in hybrid mode.
    public var isHybridRefiner: Bool { spec.speech?.hybridRefiner ?? false }

    /// Downloaded and usable (Apple Speech needs no download).
    public var isInstalledOnDevice: Bool {
        switch self {
        case .apple: return true
        case .nemotron: return NemotronASREngine.shared.isInstalled
        default: return nonStreamingModel?.isInstalled ?? false
        }
    }

    /// Downloaded engines that detect the spoken language, lightest system load first (preferred builds
    /// before alternative ones).
    public static var installedAutoLanguageEngines: [ASREngine] {
        allCases.filter { $0.supportsAutoLanguage && $0.isInstalledOnDevice }.sorted {
            let a = $0.pressure ?? .light, b = $1.pressure ?? .light
            if a != b { return a < b }
            return !$0.isAlternativeBuild && $1.isAlternativeBuild
        }
    }

    /// "Auto" language is offered: the engine detects the language itself, or (Apple Speech, hybrid mode) a
    /// downloaded model that does takes over — the one with the lightest system load.
    public var offersAutoLanguage: Bool { supportsAutoLanguage || !Self.installedAutoLanguageEngines.isEmpty }

    /// The engine can transcribe this speech locale ("zh-CN", "auto", …). Apple Speech: checked by the caller
    /// against the system list.
    public func supportsSpeechLocale(_ code: String) -> Bool {
        if code == "auto" { return supportsAutoLanguage }
        guard let bases = speechLanguageBases else { return true }
        let base = code.baseLanguage.lowercased()
        // Norwegian Bokmål is "nb" in Glose and "no" / "nb" in the model.
        return bases.contains(base) || (base == "no" && bases.contains("nb"))
    }
}

/// Device heat / power policy shared by the speech and translation pipelines.
public enum ThermalPolicy {
    /// Work multiplier: 1 when cool; longer intervals as the device heats up or in Low Power Mode.
    public static var heatFactor: Double {
        let thermal: Double
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: thermal = 1
        case .fair: thermal = 1.3
        case .serious: thermal = 2
        case .critical: thermal = 3
        @unknown default: thermal = 1
        }
        return thermal * (ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.5 : 1)
    }

    /// Hot enough that optional work (revisable previews, preview translations) should pause.
    public static var isHot: Bool {
        ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }

    public static var isCritical: Bool { ProcessInfo.processInfo.thermalState == .critical }
}

/// Heat-aware pacing for live re-decoding. Active with Settings.adaptivePerformance while the device is warm,
/// or at critical heat when Settings.forceEaseOffWhenCritical is on; inactive = Meeting Me timings exactly.
/// While active it stretches intervals with the heat level and keeps re-decoding to ~60 % of the audio's
/// duration (a pass that takes 0.6 s waits for 1 s of new audio), so a throttled device can cool down.
struct NonStreamingPacing {
    let adaptive: Bool
    let forceWhenCritical: Bool
    private(set) var decodeMS: Double = 0

    /// Checked on every pass: the thermal state changes during a recording.
    var active: Bool { (adaptive && ThermalPolicy.heatFactor > 1) || (forceWhenCritical && ThermalPolicy.isCritical) }

    mutating func record(_ elapsed: Duration) {
        let ms = Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15
        decodeMS = decodeMS == 0 ? ms : decodeMS * 0.6 + ms * 0.4
    }

    /// Bytes of new 16 kHz PCM16 audio before the next preview pass.
    func step(_ base: Int) -> Int {
        guard active else { return base }
        let byLatency = Int(decodeMS / 0.6 * 32)      // 32 bytes per ms of audio
        return max(Int(Double(base) * ThermalPolicy.heatFactor), byLatency)
    }

    func cooldown(_ baseMS: Int) -> Duration {
        guard active else { return .milliseconds(baseMS) }
        return .milliseconds(Int(Double(baseMS) * ThermalPolicy.heatFactor) + Int(decodeMS * 0.25))
    }

    /// At critical heat only pauses and segment ends decode; no previews while speaking.
    var allowsPreview: Bool { !(active && ThermalPolicy.isCritical) }

    /// Shorter segments when hot: the decoder cost grows with the transcript length of the window.
    func maxBytes(_ base: Int) -> Int { active && ThermalPolicy.isHot ? min(base, 12 * NonStreamingASR.rate) : base }
}

/// Download / load state of one non-streaming model, for settings rows and readiness.
public struct NonStreamingModelStatus: Equatable, Sendable {
    public var installed = false
    public var sizeBytes: Int64 = 0
    public var incompleteBytes: Int64 = 0
    public var downloading = false
    public var progress: Double = 0
    public var stage = ""
    public var loaded = false

    public init() {}
}
