import Foundation

public struct NonStreamingModelInfo: Sendable {
    public let id: String
    public let displayName: String
    public let languages: Set<String>
    public let firstMS: Int
    public let intervalMS: Int
    public let cooldownMS: Int
    public let downloadSizeLabel: String
    public let usesGPU: Bool
    public let compileKind: String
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

public protocol NonStreamingSpeechModel: Actor {
    nonisolated var info: NonStreamingModelInfo { get }
    nonisolated var isInstalled: Bool { get }
    nonisolated var installedSizeBytes: Int64 { get }
    nonisolated var expectedSizeBytes: Int64 { get }
    nonisolated var incompleteDownloadBytes: Int64 { get }
    var isLoaded: Bool { get }
    func download(source: ModelDownloadSource, onProgress: @escaping @Sendable (Double, String) -> Void) async throws
    func removeModel() async throws
    func load() async throws
    func release() async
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
    public var isNonStreaming: Bool { NonStreamingModels.model(for: self) != nil }
    public var nonStreamingModel: (any NonStreamingSpeechModel)? { NonStreamingModels.model(for: self) }
    public var usesGPU: Bool { spec.usesGPU }
    public static var nonStreamingCases: [ASREngine] { allCases.filter(\.isNonStreaming) }

    public var isAlternativeBuild: Bool { spec.isAlternativeBuild }

    public static var selectableCases: [ASREngine] {
        allCases.filter { !$0.isAlternativeBuild || ($0.nonStreamingModel?.isInstalled ?? false) }
    }

    public var supportsAutoLanguage: Bool { spec.speech?.autoLanguage ?? false }

    public var speechLanguageBases: Set<String>? { spec.languageSet }

    public var pressure: ModelSpec.Pressure? { spec.pressure }

    public var runsInBackground: Bool { spec.speech?.background ?? false }

    public var supportsCleanTranscript: Bool { spec.speech?.cleanTranscript == true }

    public var isHybridRefiner: Bool { spec.speech?.hybridRefiner ?? false }

    public var isInstalledOnDevice: Bool {
        switch self {
        case .apple: return true
        case .nemotron: return NemotronASREngine.shared.isInstalled
        default: return nonStreamingModel?.isInstalled ?? false
        }
    }

    public static var installedAutoLanguageEngines: [ASREngine] {
        allCases.filter { $0.supportsAutoLanguage && $0.isInstalledOnDevice }.sorted {
            let a = $0.pressure ?? .light, b = $1.pressure ?? .light
            if a != b { return a < b }
            return !$0.isAlternativeBuild && $1.isAlternativeBuild
        }
    }

    public var offersAutoLanguage: Bool { supportsAutoLanguage || !Self.installedAutoLanguageEngines.isEmpty }

    public func supportsSpeechLocale(_ code: String) -> Bool {
        if code == "auto" { return supportsAutoLanguage }
        guard let bases = speechLanguageBases else { return true }
        let base = code.baseLanguage.lowercased()
        return bases.contains(base) || (base == "no" && bases.contains("nb"))
    }
}

public enum ThermalPolicy {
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

    public static var isHot: Bool {
        ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }

    public static var isCritical: Bool { ProcessInfo.processInfo.thermalState == .critical }
}

struct NonStreamingPacing {
    let adaptive: Bool
    let forceWhenCritical: Bool
    private(set) var decodeMS: Double = 0

    var active: Bool { (adaptive && ThermalPolicy.heatFactor > 1) || (forceWhenCritical && ThermalPolicy.isCritical) }

    mutating func record(_ elapsed: Duration) {
        let ms = Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15
        decodeMS = decodeMS == 0 ? ms : decodeMS * 0.6 + ms * 0.4
    }

    func step(_ base: Int) -> Int {
        guard active else { return base }
        let byLatency = Int(decodeMS / 0.6 * 32)
        return max(Int(Double(base) * ThermalPolicy.heatFactor), byLatency)
    }

    func cooldown(_ baseMS: Int) -> Duration {
        guard active else { return .milliseconds(baseMS) }
        return .milliseconds(Int(Double(baseMS) * ThermalPolicy.heatFactor) + Int(decodeMS * 0.25))
    }

    var allowsPreview: Bool { !(active && ThermalPolicy.isCritical) }

    func maxBytes(_ base: Int) -> Int { active && ThermalPolicy.isHot ? min(base, 12 * NonStreamingASR.rate) : base }
}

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
