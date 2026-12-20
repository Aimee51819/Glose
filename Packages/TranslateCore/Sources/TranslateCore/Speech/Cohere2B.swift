#if GLOSE_MLX
import CohereMLX
#endif
import Foundation
#if GLOSE_TRANSCRIBE_CPP
import CTranscribe
#endif

// Cohere Transcribe 2.0 (2B) on the GPU, two runtimes for comparison (same 6-bit class of quantization):
//  • MLX: mlx-community/cohere-transcribe-2.0-6bit (2.1 GB), the model Meeting Me 3.0 runs on the Mac.
//  • GGUF: handy-computer/cohere-transcribe-2.0-gguf Q6_K (1.84 GB) on ggml Metal via transcribe.cpp.
// Both are NonStreamingSpeechModels with `usesGPU`: foreground only, and they exclude local AI (llama.cpp).

private let cohereLanguages: Set<String> = ["en", "fr", "de", "es", "it", "pt", "nl", "pl", "el", "ar", "ja", "zh", "vi", "ko"]

/// Cohere Transcribe 2.0 (2B), 6-bit MLX on the GPU.
public actor Cohere2BMLXEngine: NonStreamingSpeechModel {
    public static let shared = Cohere2BMLXEngine()

    // 2B decodes ~3-4x slower than Nano: Meeting Me 3.0's 2B profile (first 0.8 s, then every 1.5 s).
    public nonisolated let info = NonStreamingModelInfo(
        id: "cohere-2.0-2b-mlx-6bit", displayName: "Transcribe 2.0 · MLX",
        languages: cohereLanguages, firstMS: 800, intervalMS: 1500, cooldownMS: 150,
        downloadSizeLabel: "~2.1 GB", usesGPU: true, compileKind: "metal.mlx.cohere-2.0")

    public let store: TranslateStore
    private nonisolated let files: ManifestModelStore
    #if GLOSE_MLX
    private var model: CohereTranscribeV2Model?
    private var loading: Task<CohereTranscribeV2Model, Error>?
    #endif

    public init(store: TranslateStore = .shared) {
        self.store = store
        files = ManifestModelStore(manifestName: "cohere-transcribe-2.0-mlx-6bit",
                                   folder: store.modelsDirectory.appendingPathComponent("Cohere2B-MLX-6bit", isDirectory: true),
                                   label: "Transcribe 2.0 · MLX")
    }

    public nonisolated var isInstalled: Bool { files.isInstalled }
    public nonisolated var installedSizeBytes: Int64 { files.installedSizeBytes }
    public nonisolated var expectedSizeBytes: Int64 { files.expectedSizeBytes }
    public nonisolated var incompleteDownloadBytes: Int64 { files.incompleteDownloadBytes }
    public func download(source: ModelDownloadSource, onProgress: @escaping @Sendable (Double, String) -> Void) async throws {
        try await files.download(store: store, source: source, onProgress: onProgress)
    }

    public func removeModel() async throws {
        await release()
        try files.remove()
    }

    #if GLOSE_MLX
    public var isLoaded: Bool { model != nil }

    public func load() async throws {
        _ = try await loaded()
    }

    private func loaded() async throws -> CohereTranscribeV2Model {
        if let model { return model }
        if let loading { return try await loading.value }
        guard isInstalled else { throw Failure(tr("请先下载 Transcribe 2.0 · MLX。", en: "Download Transcribe 2.0 · MLX first.")) }
        let folder = files.folder
        let task = Task.detached(priority: .userInitiated) { () throws -> CohereTranscribeV2Model in
            CohereMLXRuntime.limitCache(bytes: 256 * 1024 * 1024)
            let model = try await CohereTranscribeV2Model.fromDirectory(folder)
            // Warm the GPU kernels before the first live frame.
            _ = model.transcribe(audio: [Float](repeating: 0, count: 16000), sampleRate: 16000, language: "en",
                                 mode: .verbatim, maxTokens: 4)
            return model
        }
        loading = task
        defer { loading = nil }
        let model = try await task.value
        self.model = model
        return model
    }

    public func release() async {
        loading?.cancel()
        loading = nil
        model = nil
        CohereMLXRuntime.clearCache()
    }

    public func transcribe(samples: [Float], language: String?) async throws -> NonStreamingASR.Result {
        let model = try await loaded()
        try Task.checkCancellation()
        let text = model.transcribe(audio: samples, sampleRate: 16000, language: language, mode: .verbatim)
        return NonStreamingASR.Result(text: text)
    }
    #else
    public var isLoaded: Bool { false }
    public func load() async throws { throw Failure("MLX is not built (Vendor/NO_MLX)") }
    public func release() async {}
    public func transcribe(samples: [Float], language: String?) async throws -> NonStreamingASR.Result {
        throw Failure("MLX is not built (Vendor/NO_MLX)")
    }
    #endif
}

/// Cohere Transcribe 2.0 (2B), GGUF Q6_K on ggml Metal (transcribe.cpp).
public actor Cohere2BGGUFEngine: NonStreamingSpeechModel {
    public static let shared = Cohere2BGGUFEngine()

    public nonisolated let info = NonStreamingModelInfo(
        id: "cohere-2.0-2b-gguf-q6k", displayName: "Transcribe 2.0",
        languages: cohereLanguages, firstMS: 800, intervalMS: 1500, cooldownMS: 150,
        downloadSizeLabel: "~1.84 GB", usesGPU: true, compileKind: "metal.ggml.transcribe",
        // transcribe.cpp returns word times (Cohere 2.0's CTC / word-boundary heads): live transcription can
        // then commit a confirmed sentence at a word boundary instead of waiting for a pause or the cap.
        wordTimestamps: true)

    public let store: TranslateStore
    private nonisolated let files: ManifestModelStore
    #if GLOSE_TRANSCRIBE_CPP
    private var session: OpaquePointer?
    #endif

    public init(store: TranslateStore = .shared) {
        self.store = store
        files = ManifestModelStore(manifestName: "cohere-transcribe-2.0-gguf-q6k",
                                   folder: store.modelsDirectory.appendingPathComponent("Cohere2B-GGUF-Q6K", isDirectory: true),
                                   label: "Transcribe 2.0")
    }

    public nonisolated var isInstalled: Bool { files.isInstalled }
    public nonisolated var installedSizeBytes: Int64 { files.installedSizeBytes }
    public nonisolated var expectedSizeBytes: Int64 { files.expectedSizeBytes }
    public nonisolated var incompleteDownloadBytes: Int64 { files.incompleteDownloadBytes }

    public func download(source: ModelDownloadSource, onProgress: @escaping @Sendable (Double, String) -> Void) async throws {
        try await files.download(store: store, source: source, onProgress: onProgress)
    }

    public func removeModel() async throws {
        await release()
        try files.remove()
    }

    #if GLOSE_TRANSCRIBE_CPP
    public var isLoaded: Bool { session != nil }

    private static func check(_ status: transcribe_status, _ what: String) throws {
        guard status == TRANSCRIBE_OK else {
            throw Failure("transcribe.cpp · \(what) · " + String(cString: transcribe_status_string(Int32(status.rawValue))))
        }
    }

    public func load() async throws {
        if session != nil { return }
        guard isInstalled else { throw Failure(tr("请先下载 Transcribe 2.0。", en: "Download Transcribe 2.0 first.")) }
        let path = files.folder.appendingPathComponent("cohere-transcribe-2.0-Q6_K.gguf").path
        try Self.check(transcribe_init_backends_default(), "backends")
        var load = transcribe_model_load_params()
        transcribe_model_load_params_init(&load)
        load.backend = TRANSCRIBE_BACKEND_METAL
        var opened: OpaquePointer?
        try Self.check(transcribe_open(path, &load, nil, &opened), "open")
        session = opened
        // Warm the Metal pipelines before the first live frame. A failure (e.g. GPU work refused in the
        // background) must not leave a broken session behind: free it so the next use reloads.
        do {
            _ = try run([Float](repeating: 0, count: 16000), language: "en")
        } catch {
            await release()
            throw error
        }
    }

    public func release() async {
        if let session { transcribe_session_free(session) }
        session = nil
    }

    private func run(_ samples: [Float], language: String?, words: Bool = false) throws -> String {
        guard let session else { throw Failure("Transcribe 2.0 not loaded") }
        var params = transcribe_run_params()
        transcribe_run_params_init(&params)
        params.timestamps = words ? TRANSCRIBE_TIMESTAMPS_WORD : TRANSCRIBE_TIMESTAMPS_NONE
        let status: transcribe_status = (language ?? "").withCString { code in
            params.language = language == nil ? nil : code
            return samples.withUnsafeBufferPointer { transcribe_run(session, $0.baseAddress, Int32($0.count), &params) }
        }
        // Truncated / repeating output is result-bearing: keep the partial transcript instead of failing.
        lastRunTruncated = status == TRANSCRIBE_ERR_OUTPUT_TRUNCATED || status == TRANSCRIBE_ERR_OUTPUT_REPETITION
        if !lastRunTruncated { try Self.check(status, "run") }
        guard let text = transcribe_full_text(session) else { return "" }
        return String(cString: text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var lastRunTruncated = false

    public func transcribe(samples: [Float], language: String?) async throws -> NonStreamingASR.Result {
        try await load()
        try Task.checkCancellation()
        let text: String
        do {
            text = try run(samples, language: language, words: true)
        } catch {
            // transcribe.cpp: a backend error is recoverable by freeing the session and reloading (once).
            await release()
            try await load()
            text = try run(samples, language: language, words: true)
        }
        return NonStreamingASR.Result(text: text, words: readWords(), truncated: lastRunTruncated)
    }

    /// Word times of the last run (seconds from the start of the window).
    private func readWords() -> [NonStreamingASR.Result.Word] {
        guard let session else { return [] }
        let count = Int(transcribe_n_words(session))
        guard count > 0 else { return [] }
        var words: [NonStreamingASR.Result.Word] = []
        words.reserveCapacity(count)
        for i in 0..<count {
            var w = transcribe_word()
            transcribe_word_init(&w)
            guard transcribe_get_word(session, Int32(i), &w) == TRANSCRIBE_OK, let text = w.text else { continue }
            words.append(NonStreamingASR.Result.Word(word: String(cString: text),
                                                     start: Double(w.t0_ms) / 1000, end: Double(w.t1_ms) / 1000))
        }
        return words
    }
    #else
    public var isLoaded: Bool { false }
    public func load() async throws {
        throw Failure("transcribe.cpp is not built: run Scripts/build_transcribe_cpp.sh")
    }
    public func release() async {}
    public func transcribe(samples: [Float], language: String?) async throws -> NonStreamingASR.Result {
        throw Failure("transcribe.cpp is not built: run Scripts/build_transcribe_cpp.sh")
    }
    #endif
}
