import CoreML
import FluidAudio
import Foundation

public struct DiarizationUpdate: Sendable {
    let masks: [UInt8]
    let windows: [SpeakerWindow]
    let settledThrough: Double
}

public protocol DiarizationStream: Sendable {
    func process(_ samples: [Float]) async throws -> DiarizationUpdate?
    func finish() async throws -> DiarizationUpdate?
}

public protocol SpeakerDiarizing: Sendable {
    func isInstalled() async -> Bool
    func download(source: ModelDownloadSource, onProgress: @escaping @Sendable (Double, String) -> Void) async throws
    func makeStream() async throws -> any DiarizationStream
    func voiceEmbedding(_ samples: [Float]) async throws -> [Float]
    func unload() async
    func removeModels() async throws
}

public actor SpeakerDiarizer: SpeakerDiarizing {
    public static let shared = SpeakerDiarizer()

    static let preset = Nemotron3Config.fast
    public static let approximateBytes: Int64 = 233_000_000

    private struct Loaded {
        let diarizer: Nemotron3Models
        let voices: VoiceEmbedder
    }

    private let store: TranslateStore
    private var loaded: Loaded?
    private var loading: Task<Loaded, Error>?

    public init(store: TranslateStore = .shared) { self.store = store }

    private var directory: URL { store.modelsDirectory.appendingPathComponent("Speakers", isDirectory: true) }
    private var marker: URL { directory.appendingPathComponent("installed.json") }

    public func isInstalled() -> Bool { FileManager.default.fileExists(atPath: marker.path) }

    public func download(source: ModelDownloadSource, onProgress: @escaping @Sendable (Double, String) -> Void) async throws {
        try store.prepareDirectory(directory, excludeFromBackup: true)
        let bases = await ModelDownloadEndpoint.candidateBaseURLs(for: source)
        let meter = DownloadMeter()
        for (index, base) in bases.enumerated() {
            do {
                ModelRegistry.baseURL = base
                loaded = try await Self.load(from: directory) { fraction in
                    onProgress(fraction, meter.status("Nemotron 3 Diarization", fraction: fraction, totalBytes: Self.approximateBytes))
                }
                try store.save(["preset": Self.preset.modelFileName], to: marker)
                onProgress(1, "")
                return
            } catch {
                if index == bases.count - 1 || ModelDownloadEndpoint.isUserCancellation(error) { throw error }
            }
        }
    }

    private static func load(from directory: URL, onProgress: (@Sendable (Double) -> Void)? = nil) async throws -> Loaded {
        let diarizer = try await Nemotron3Models.loadFromHuggingFace(
            config: preset, cacheDirectory: directory, computeUnits: .cpuAndNeuralEngine,
            progressHandler: { onProgress?(min(0.85, $0.fractionCompleted * 0.85)) }
        )
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuAndNeuralEngine
        let voiceModels = try await DiarizerModels.download(
            to: directory.appendingPathComponent("speaker-diarization", isDirectory: true), configuration: configuration,
            progressHandler: { onProgress?(0.85 + min(0.14, $0.fractionCompleted * 0.14)) }
        )
        return Loaded(diarizer: diarizer, voices: VoiceEmbedder(models: voiceModels))
    }

    private func models() async throws -> Loaded {
        if let loaded { return loaded }
        if let loading { return try await loading.value }
        guard isInstalled() else {
            throw Failure(tr("请先下载说话人识别模型。", en: "Download the speaker models first."))
        }
        let directory = directory
        let task = Task { try await Self.load(from: directory) }
        loading = task
        defer { loading = nil }
        let result = try await task.value
        loaded = result
        return result
    }

    public func makeStream() async throws -> any DiarizationStream {
        let models = try await models()
        return LiveDiarizationStream(diarizer: Nemotron3Diarizer(config: Self.preset, models: models.diarizer), voices: models.voices)
    }

    public func voiceEmbedding(_ samples: [Float]) async throws -> [Float] {
        try await models().voices.embed(samples)
    }

    public func unload() { loaded = nil }

    public func removeModels() throws {
        loaded = nil
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }
}

actor VoiceEmbedder {
    private let manager = DiarizerManager()

    init(models: DiarizerModels) { manager.initialize(models: models) }

    func embed(_ samples: [Float]) throws -> [Float] {
        try autoreleasepool { try manager.extractSpeakerEmbedding(from: samples) }
    }
}

actor LiveDiarizationStream: DiarizationStream {
    static let minEmbeddingSeconds = 1.0
    private static let samplesPerHop = 640

    private let diarizer: Nemotron3Diarizer
    private let voices: VoiceEmbedder
    private var binarizer = ActivityBinarizer()
    private var segmenter = TurnSegmenter()
    private var audio = [Float]()
    private var audioStart = 0
    private var hopCount = 0
    private var solo = [Int: [Float]]()

    init(diarizer: Nemotron3Diarizer, voices: VoiceEmbedder) {
        self.diarizer = diarizer
        self.voices = voices
    }

    func process(_ samples: [Float]) async throws -> DiarizationUpdate? {
        audio += samples
        diarizer.appendAudio(samples)
        return try await digest(try diarizer.processBufferedAudio(), final: false)
    }

    func finish() async throws -> DiarizationUpdate? {
        try await digest(try diarizer.finishStream(), final: true)
    }

    private func digest(_ chunks: [Nemotron3ChunkResult], final: Bool) async throws -> DiarizationUpdate? {
        guard final || !chunks.isEmpty else { return nil }
        var masks = [UInt8]()
        var windows = [SpeakerWindow]()
        for chunk in chunks {
            for mask in binarizer.consume(chunk.probabilities, slots: chunk.numSpeakers) {
                masks.append(mask)
                if mask.nonzeroBitCount == 1 {
                    let from = hopCount * Self.samplesPerHop - audioStart
                    let to = min(audio.count, from + Self.samplesPerHop)
                    if from >= 0, to > from { solo[mask.trailingZeroBitCount, default: []] += audio[from..<to] }
                }
                hopCount += 1
                for window in segmenter.consume(mask) { windows.append(try await identified(window)) }
            }
        }
        if final { for window in segmenter.finish() { windows.append(try await identified(window)) } }
        let consumed = min(audio.count, hopCount * Self.samplesPerHop - audioStart)
        if consumed > 0 {
            audio.removeFirst(consumed)
            audioStart += consumed
        }
        return DiarizationUpdate(masks: masks, windows: windows,
                                 settledThrough: final ? .greatestFiniteMagnitude : segmenter.settledThrough)
    }

    private func identified(_ window: SpeakerWindow) async throws -> SpeakerWindow {
        let samples = solo.removeValue(forKey: window.slot) ?? []
        guard Double(samples.count) / 16_000 >= Self.minEmbeddingSeconds else { return window }
        var window = window
        window.embedding = try await voices.embed(samples)
        return window
    }
}
