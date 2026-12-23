import CoreML
import FluidAudio
import Foundation

public typealias CohereNanoEngine = CohereCoreMLEngine

public actor CohereCoreMLEngine: NonStreamingSpeechModel {
    public static let shared = CohereCoreMLEngine(variant: .nano)

    public enum Variant: Sendable {
        case nano
    }

    public static let retiredModelFolders = ["Cohere2B-CoreML"]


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
            info = NonStreamingModelInfo(spec: ASREngine.cohereNano.spec)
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
        var decoderUnits: MLComputeUnits = .cpuAndNeuralEngine
        var encoderUnits: MLComputeUnits = .cpuAndNeuralEngine
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--cohere-encoder-gpu") { encoderUnits = .cpuAndGPU }
        if ProcessInfo.processInfo.arguments.contains("--cohere-encoder-cpu") { encoderUnits = .cpuOnly }
        if ProcessInfo.processInfo.arguments.contains("--cohere-decoder-cpu") { decoderUnits = .cpuOnly }
        if ProcessInfo.processInfo.arguments.contains("--cohere-decoder-gpu") { decoderUnits = .cpuAndGPU }
        #endif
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

    public func transcribe(samples: [Float], language: String?, clean: Bool) async throws -> NonStreamingASR.Result {
        let models = try await models()
        let lang = language.flatMap { CohereAsrConfig.Language(rawValue: $0) }
        let result = try await CoherePipeline().transcribe(audio: samples, models: models, language: lang,
                                                           transcriptMode: clean ? .clean : .verbatim)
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
