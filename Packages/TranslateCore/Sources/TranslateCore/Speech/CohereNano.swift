import CoreML
import FluidAudio
import Foundation

// Ported from Meeting Me 3.0 (macOS sister project, same author): CohereSpeech.swift.
// Cohere Transcribe 2.0 Nano (450M, Apache-2.0) as Core ML via FluidAudio: INT8 encoder on the Neural
// Engine, decoder on the CPU. A NonStreamingSpeechModel: live use goes through NonStreamingASR.

/// Kept for call sites from the Nano-only version.
public typealias CohereNanoEngine = CohereCoreMLEngine

/// Cohere Transcribe 2.0 on Core ML via FluidAudio (encoder and word-timestamp heads on the Neural Engine).
///  • Nano: FluidInference/cohere-transcribe-2.0-nano-coreml q8 (INT8 encoder, ~510 MB).
///  • 2B: FluidInference/cohere-transcribe-2.0-coreml f16 (FP16 encoder only — INT8 destroys its output —
///    ~4.3 GB; needs the increased-memory-limit entitlement, which Glose has).
public actor CohereCoreMLEngine: NonStreamingSpeechModel {
    public static let shared = CohereCoreMLEngine(variant: .nano)
    public static let full2B = CohereCoreMLEngine(variant: .full2B)

    public enum Variant: Sendable {
        case nano, full2B
    }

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
                id: "cohere-2.0-nano-coreml", displayName: "Cohere Nano", languages: Self.languages,
                firstMS: 800, intervalMS: 700, cooldownMS: 150, downloadSizeLabel: "~510 MB",
                usesGPU: false, compileKind: "coreml.cohere-2.0-nano.align", wordTimestamps: true)
            files = ManifestModelStore(manifestName: "cohere-transcribe-2.0-nano-coreml",
                                       folder: store.modelsDirectory.appendingPathComponent("CohereNano", isDirectory: true),
                                       label: "Cohere Nano")
        case .full2B:
            // Meeting Me 3.0 profile for the Core ML 2B: first preview at 0.8 s, then every 1.5 s.
            info = NonStreamingModelInfo(
                id: "cohere-2.0-2b-coreml", displayName: "Cohere 2B · Core ML", languages: Self.languages,
                firstMS: 800, intervalMS: 1500, cooldownMS: 150, downloadSizeLabel: "~4.3 GB",
                usesGPU: false, compileKind: "coreml.cohere-2.0-2b.align", wordTimestamps: true)
            files = ManifestModelStore(manifestName: "cohere-transcribe-2.0-coreml",
                                       folder: store.modelsDirectory.appendingPathComponent("Cohere2B-CoreML", isDirectory: true),
                                       label: "Cohere 2B · Core ML")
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
        let model: CohereAsrConfig.Model = variant == .nano ? .transcribe2Nano : .transcribe2
        // Decoder: CPU, as on the Mac (on iPhone 15 Pro Max / iOS 27 the CPU step beat the ANE: 52 tokens in
        // ~1.0 s vs ~1.6 s). On iPadOS 26.5 (M2) the INT8 decoder on the CPU produced garbage (broken UTF-8
        // byte tokens, 251-token runaways) while the ANE and GPU were correct and fast, so below iOS 27 it runs
        // on the Neural Engine (never the GPU: Glose transcribes in the background, where Metal is not allowed).
        var decoderUnits: MLComputeUnits = .cpuOnly
        if #unavailable(iOS 27) { decoderUnits = .cpuAndNeuralEngine }
        // 2B: FP16 decoder (8 layers), the Neural Engine's native format; Meeting Me puts it on the GPU, which
        // iOS forbids in the background.
        if variant == .full2B { decoderUnits = .cpuAndNeuralEngine }
        var encoderUnits: MLComputeUnits = .cpuAndNeuralEngine
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--cohere-encoder-gpu") { encoderUnits = .cpuAndGPU }
        if ProcessInfo.processInfo.arguments.contains("--cohere-encoder-cpu") { encoderUnits = .cpuOnly }
        if ProcessInfo.processInfo.arguments.contains("--cohere-decoder-ane") { decoderUnits = .cpuAndNeuralEngine }
        if ProcessInfo.processInfo.arguments.contains("--cohere-decoder-gpu") { decoderUnits = .cpuAndGPU }
        #endif
        let task = Task.detached(priority: .userInitiated) { () throws -> CoherePipeline.LoadedModels in
            let models = try await CoherePipeline.loadModels(
                encoderDir: folder, decoderDir: folder, vocabDir: folder,
                model: model,
                encoderComputeUnits: encoderUnits,
                decoderComputeUnits: decoderUnits,
                wordTimestamps: true,
                // Word-timestamp heads on the ANE (never the GPU: background transcription).
                alignmentComputeUnits: .cpuAndNeuralEngine)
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
        print(String(format: "COHERE_STAGES %@ encoder=%.0fms decoder=%.0fms tokens=%d", info.displayName,
                     result.encoderSeconds * 1000, result.decoderSeconds * 1000, result.tokenIds.count))
        #endif
        let words = (result.wordTimings ?? []).map {
            NonStreamingASR.Result.Word(word: $0.word, start: $0.startTime, end: $0.endTime)
        }
        return NonStreamingASR.Result(text: result.text, words: words)
    }
}
