import CoreML
import FluidAudio
import Foundation

// Ported from Meeting Me 3.0 (macOS sister project, same author): CohereSpeech.swift.
// Cohere Transcribe 2.0 Nano (450M, Apache-2.0) as Core ML via FluidAudio: INT8 encoder on the Neural
// Engine, decoder on the CPU. A NonStreamingSpeechModel: live use goes through NonStreamingASR.

/// Kept for call sites from the Nano-only version.
public typealias CohereNanoEngine = CohereCoreMLEngine

/// Cohere Transcribe 2.0 Nano on Core ML via FluidAudio (FluidInference/cohere-transcribe-2.0-nano-coreml q8,
/// INT8 encoder, ~510 MB): encoder and word-timestamp heads on the Neural Engine.
/// The Core ML 2B (FP16 encoder, 4.3 GB) was tried and removed: on an iPad M2 its encoder fell back to the CPU
/// (~20 s per pass) and its Neural Engine compile blocked later Core ML compiles until a restart.
public actor CohereCoreMLEngine: NonStreamingSpeechModel {
    public static let shared = CohereCoreMLEngine(variant: .nano)

    public enum Variant: Sendable {
        case nano
    }

    /// Folders of removed models, deleted at launch.
    public static let retiredModelFolders = ["Cohere2B-CoreML"]

    private static let languages: Set<String> = ["en", "fr", "de", "es", "it", "pt", "nl", "pl", "el", "ar", "ja", "zh", "vi", "ko"]

    public nonisolated let variant: Variant
    public nonisolated let info: NonStreamingModelInfo
    public let store: TranslateStore
    private nonisolated let files: ManifestModelStore
    private var loaded: CoherePipeline.LoadedModels?
    private var loading: Task<CoherePipeline.LoadedModels, Error>?

    public init(variant: Variant, store: TranslateStore = .shared) {
        self.variant = variant
        self.store = store
        switch variant {
        case .nano:
            // Meeting Me 3.0 live profile for the Core ML Nano: first preview at 0.8 s, every 0.7 s, 150 ms cool-down.
            info = NonStreamingModelInfo(
                id: "cohere-2.0-nano-coreml", displayName: "Transcribe 2.0 Nano", languages: Self.languages,
                firstMS: 800, intervalMS: 700, cooldownMS: 150, downloadSizeLabel: "~510 MB",
                usesGPU: false, compileKind: "coreml.cohere-2.0-nano.align", wordTimestamps: true)
            files = ManifestModelStore(manifestName: "cohere-transcribe-2.0-nano-coreml",
                                       folder: store.modelsDirectory.appendingPathComponent("CohereNano", isDirectory: true),
                                       label: "Transcribe 2.0 Nano")
        }
    }

    public nonisolated var isInstalled: Bool { files.isInstalled }
    public nonisolated var installedSizeBytes: Int64 { files.installedSizeBytes }
    public nonisolated var expectedSizeBytes: Int64 { files.expectedSizeBytes }
    public nonisolated var incompleteDownloadBytes: Int64 { files.incompleteDownloadBytes }
    public var isLoaded: Bool { loaded != nil }

    public func download(source: ModelDownloadSource, onProgress: @escaping @Sendable (Double, String) -> Void) async throws {
        try await files.download(store: store, source: source, onProgress: onProgress)
    }

    public func removeModel() async throws {
        release()
        try files.remove()
    }

    /// Loads encoder + decoder and runs both once on a second of silence (the first Core ML compile happens here).
    public func load() async throws {
        _ = try await models()
    }

    private func models() async throws -> CoherePipeline.LoadedModels {
        if let loaded { return loaded }
        if let loading { return try await loading.value }
        guard isInstalled else {
            throw Failure(trf("请先在「设置 → 本地模型」下载 {0}。", en: "Download {0} in Settings → Local Models first.", info.displayName))
        }
        let folder = files.folder
        let model: CohereAsrConfig.Model = .transcribe2Nano
        // Decoder on the Neural Engine. Measured at normal temperature (iOS 27, same 4 sentences): iPad M2 4.1 ms
        // per token on the ANE vs 5.9 on the CPU, iPhone 15 Pro Max 4.9 vs 6.4 (an earlier CPU win on the iPhone
        // was measured on a hot device). On iPadOS 26 the CPU INT8 decoder also produced garbage.
        var decoderUnits: MLComputeUnits = .cpuAndNeuralEngine
        var encoderUnits: MLComputeUnits = .cpuAndNeuralEngine
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--cohere-encoder-gpu") { encoderUnits = .cpuAndGPU }
        if ProcessInfo.processInfo.arguments.contains("--cohere-encoder-cpu") { encoderUnits = .cpuOnly }
        if ProcessInfo.processInfo.arguments.contains("--cohere-decoder-cpu") { decoderUnits = .cpuOnly }
        if ProcessInfo.processInfo.arguments.contains("--cohere-decoder-gpu") { decoderUnits = .cpuAndGPU }
        #endif
        // Word-timestamp heads: measured the same on the CPU and the Neural Engine (30-34 ms per pass on iPad M2
        // and iPhone 15 Pro Max), so the more power-efficient ANE; never the GPU (background transcription).
        var alignmentUnits: MLComputeUnits = .cpuAndNeuralEngine
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--cohere-align-cpu") { alignmentUnits = .cpuOnly }
        #endif
        let task = Task.detached(priority: .userInitiated) { () throws -> CoherePipeline.LoadedModels in
            let models = try await CoherePipeline.loadModels(
                encoderDir: folder, decoderDir: folder, vocabDir: folder,
                model: model,
                encoderComputeUnits: encoderUnits,
                decoderComputeUnits: decoderUnits,
                wordTimestamps: true,
                alignmentComputeUnits: alignmentUnits)
            // Exercise both encoder and decoder before the first live frame.
            _ = try await CoherePipeline().transcribe(audio: [Float](repeating: 0, count: 16000),
                                                       models: models, language: .english, maxNewTokens: 4)
            return models
        }
        loading = task
        defer { loading = nil }
        let models = try await task.value
        loaded = models
        return models
    }

    public func release() {
        loading?.cancel()
        loading = nil
        loaded = nil
    }

    public func transcribe(samples: [Float], language: String?) async throws -> NonStreamingASR.Result {
        let models = try await models()
        let lang = language.flatMap { CohereAsrConfig.Language(rawValue: $0) }
        let result = try await CoherePipeline().transcribe(audio: samples, models: models, language: lang)
        #if DEBUG
        print(String(format: "COHERE_STAGES %@ encoder=%.0fms decoder=%.0fms align=%.0fms total=%.0fms tokens=%d", info.displayName,
                     result.encoderSeconds * 1000, result.decoderSeconds * 1000, result.alignmentSeconds * 1000,
                     result.totalSeconds * 1000, result.tokenIds.count))
        #endif
        let words = (result.wordTimings ?? []).map {
            NonStreamingASR.Result.Word(word: $0.word, start: $0.startTime, end: $0.endTime)
        }
        return NonStreamingASR.Result(text: result.text, words: words, truncated: result.cappedWindows > 0)
    }
}
