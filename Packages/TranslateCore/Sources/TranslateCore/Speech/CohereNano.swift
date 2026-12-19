import CoreML
import FluidAudio
import Foundation

// Ported from Meeting Me 3.0 (macOS sister project, same author): CohereSpeech.swift.
// Cohere Transcribe 2.0 Nano (450M, Apache-2.0) as Core ML via FluidAudio: INT8 encoder on the Neural
// Engine, decoder on the CPU. A NonStreamingSpeechModel: live use goes through NonStreamingASR.

/// Cohere Transcribe 2.0 Nano (Core ML, FluidInference/cohere-transcribe-2.0-nano-coreml q8).
public actor CohereNanoEngine: NonStreamingSpeechModel {
    public static let shared = CohereNanoEngine()

    /// Meeting Me 3.0 live profile for the Core ML Nano: first preview at 0.8 s, every 0.7 s, 150 ms cool-down.
    public nonisolated let info = NonStreamingModelInfo(
        id: "cohere-2.0-nano-coreml", displayName: "Cohere Nano",
        languages: ["en", "fr", "de", "es", "it", "pt", "nl", "pl", "el", "ar", "ja", "zh", "vi", "ko"],
        firstMS: 800, intervalMS: 700, cooldownMS: 150, downloadSizeLabel: "~454 MB",
        usesGPU: false, compileKind: "coreml.cohere-2.0-nano.align", wordTimestamps: true)

    public let store: TranslateStore
    private nonisolated let files: ManifestModelStore
    private var loaded: CoherePipeline.LoadedModels?
    private var loading: Task<CoherePipeline.LoadedModels, Error>?

    public init(store: TranslateStore = .shared) {
        self.store = store
        files = ManifestModelStore(manifestName: "cohere-transcribe-2.0-nano-coreml",
                                   folder: store.modelsDirectory.appendingPathComponent("CohereNano", isDirectory: true),
                                   label: "Cohere Nano")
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
            throw Failure(tr("请先在「设置 → 本地模型」下载 Cohere Nano。", en: "Download Cohere Nano in Settings → Local Models first."))
        }
        let folder = files.folder
        // Decoder: CPU, as on the Mac (on iPhone 15 Pro Max / iOS 27 the CPU step beat the ANE: 52 tokens in
        // ~1.0 s vs ~1.6 s). On iPadOS 26.5 (M2) the INT8 decoder on the CPU produced garbage (broken UTF-8
        // byte tokens, 251-token runaways) while the ANE and GPU were correct and fast, so below iOS 27 it runs
        // on the Neural Engine (never the GPU: Glose transcribes in the background, where Metal is not allowed).
        var decoderUnits: MLComputeUnits = .cpuOnly
        if #unavailable(iOS 27) { decoderUnits = .cpuAndNeuralEngine }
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
                model: .transcribe2Nano,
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
        let words = (result.wordTimings ?? []).map {
            NonStreamingASR.Result.Word(word: $0.word, start: $0.startTime, end: $0.endTime)
        }
        return NonStreamingASR.Result(text: result.text, words: words)
    }
}
