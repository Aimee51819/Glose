import FluidAudio
import Foundation

public actor NemotronASREngine {
    public static let shared = NemotronASREngine()

    private struct InstalledMarker: Codable {
        let relativePath: String
    }

    private static let requiredCompiledModels = ["preprocessor", "decoder", "joint"]
    private static let encoderVariants = ["encoder_v2", "encoder"]
    private static let requiredPlainFiles = ["metadata.json", "tokenizer.json"]

    public let store: TranslateStore
    private var sharedLoadingTask: Task<SharedNemotronMultilingualModels, Error>?
    private var loadedModels: SharedNemotronMultilingualModels?

    public init(store: TranslateStore = .shared) {
        self.store = store
    }

    public nonisolated var markerURL: URL {
        store.nemotronModelsDirectory.appendingPathComponent("installed_dir.json")
    }

    private nonisolated static func isValidModelDirectory(_ dir: URL) -> Bool {
        let fm = FileManager.default
        guard requiredPlainFiles.allSatisfy({ fm.fileExists(atPath: dir.appendingPathComponent($0).path) }) else {
            return false
        }
        guard requiredCompiledModels.allSatisfy({
            isCompleteCompiledModel(dir.appendingPathComponent("\($0).mlmodelc", isDirectory: true))
        }) else { return false }
        guard encoderVariants.contains(where: {
            isCompleteCompiledModel(dir.appendingPathComponent("\($0).mlmodelc", isDirectory: true))
        }) else { return false }
        let items = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
        for name in items {
            if name.hasSuffix(".partial") || name.hasSuffix(".etag") { return false }
            if name.hasSuffix(".mlmodelc"), !isCompleteCompiledModel(dir.appendingPathComponent(name, isDirectory: true)) {
                return false
            }
        }
        return true
    }

    private nonisolated static func isCompleteCompiledModel(_ modelc: URL) -> Bool {
        let fm = FileManager.default
        for part in ["coremldata.bin", "model.mil", "weights/weight.bin"] {
            let url = modelc.appendingPathComponent(part)
            guard fm.fileExists(atPath: url.path) else { return false }
            let size = (try? fm.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
            if size <= 0 { return false }
        }
        if let e = fm.enumerator(atPath: modelc.path) {
            for case let p as String in e where p.hasSuffix(".partial") { return false }
        }
        return true
    }

    private nonisolated func prepareIncompleteVariantsForResume() {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: store.nemotronModelsDirectory, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in e where url.lastPathComponent == "metadata.json" {
            let dir = url.deletingLastPathComponent()
            if !Self.isValidModelDirectory(dir) {
                try? fm.removeItem(at: url)
            }
        }
    }

    private nonisolated func relativePath(of dir: URL) -> String? {
        let root = store.nemotronModelsDirectory.standardizedFileURL.path
        let target = dir.standardizedFileURL.path
        guard target.hasPrefix(root) else { return nil }
        let suffix = String(target.dropFirst(root.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return suffix
    }

    public nonisolated var installedModelDirectory: URL? {
        let baseDir = store.nemotronModelsDirectory

        if let marker = try? store.load(InstalledMarker.self, from: markerURL) {
            let candidate = marker.relativePath.isEmpty
                ? baseDir
                : baseDir.appendingPathComponent(marker.relativePath, isDirectory: true)
            if Self.isValidModelDirectory(candidate) {
                return candidate
            }
        }

        if let legacyDir = try? store.load(URL.self, from: markerURL), Self.isValidModelDirectory(legacyDir) {
            if let rel = relativePath(of: legacyDir) {
                try? store.save(InstalledMarker(relativePath: rel), to: markerURL)
            }
            return legacyDir
        }

        let fm = FileManager.default
        guard fm.fileExists(atPath: baseDir.path) else { return nil }
        if Self.isValidModelDirectory(baseDir) {
            try? store.save(InstalledMarker(relativePath: ""), to: markerURL)
            return baseDir
        }
        if let enumerator = fm.enumerator(
            at: baseDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let url as URL in enumerator {
                if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                   Self.isValidModelDirectory(url) {
                    if let rel = relativePath(of: url) {
                        try? store.save(InstalledMarker(relativePath: rel), to: markerURL)
                    }
                    return url
                }
            }
        }
        return nil
    }

    public nonisolated var isInstalled: Bool {
        installedModelDirectory != nil
    }

    public nonisolated var installedSizeBytes: Int64 {
        guard let dir = installedModelDirectory else { return 0 }
        return Self.directorySizeBytes(dir)
    }

    public nonisolated var incompleteDownloadBytes: Int64 {
        guard !isInstalled else { return 0 }
        let bytes = Self.directorySizeBytes(store.nemotronModelsDirectory)
        return bytes > 10_000 ? bytes : 0
    }

    public nonisolated var hasIncompleteDownload: Bool {
        incompleteDownloadBytes > 0
    }

    private nonisolated static func directorySizeBytes(_ dir: URL) -> Int64 {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir.path),
              let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey])
        else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    public var isLoaded: Bool {
        loadedModels != nil
    }

    public func download(
        source: ModelDownloadSource = .auto,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        try store.prepareDirectory(store.nemotronModelsDirectory, excludeFromBackup: true)
        if isInstalled {
            onProgress(1.0, tr("Nemotron 3.5 已安装", en: "Nemotron 3.5 installed"))
            return
        }
        prepareIncompleteVariantsForResume()
        let bases = await ModelDownloadEndpoint.candidateBaseURLs(for: source)
        for (idx, baseURL) in bases.enumerated() {
            do {
                try await download(baseURL: baseURL, onProgress: onProgress)
                return
            } catch {
                let isLast = idx == bases.count - 1
                if isLast || ModelDownloadEndpoint.isUserCancellation(error) { throw error }
                onProgress(0.02, tr("无法连接 Hugging Face，正在切换到中国大陆镜像…", en: "Hugging Face unreachable — switching to the China mirror..."))
            }
        }
    }

    static let approximateDownloadBytes: Int64 = 620_000_000

    private func download(
        baseURL: String,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        let useMirror = baseURL == ModelDownloadEndpoint.chinaMirrorBaseURL
        ModelRegistry.baseURL = baseURL
        onProgress(
            0.02,
            useMirror
                ? tr("正在从中国大陆镜像 (HF-Mirror) 下载 Nemotron 3.5…", en: "Downloading Nemotron 3.5 from China Mirror (HF-Mirror)...")
                : tr("正在从 Hugging Face 下载 Nemotron 3.5…", en: "Downloading Nemotron 3.5 from Hugging Face...")
        )
        let meter = DownloadMeter()
        let dir = try await StreamingNemotronMultilingualAsrManager.downloadVariant(
            languageCode: "auto",
            chunkMs: 1120,
            to: store.nemotronModelsDirectory,
            progressHandler: { progress in
                let frac = min(0.99, max(0, progress.fractionCompleted))
                onProgress(frac, meter.status("Nemotron 3.5", fraction: frac, totalBytes: Self.approximateDownloadBytes))
            }
        )
        guard Self.isValidModelDirectory(dir) else {
            throw Failure(tr("Nemotron 3.5 下载不完整，请重试。", en: "The Nemotron 3.5 download is incomplete. Please try again."))
        }
        if let rel = relativePath(of: dir) {
            try store.save(InstalledMarker(relativePath: rel), to: markerURL)
        } else {
            try store.save(dir, to: markerURL)
        }
        onProgress(1.0, tr("Nemotron 3.5 已安装就绪", en: "Nemotron 3.5 installed and ready"))
    }

    public func removeModel() throws {
        release()
        let fm = FileManager.default
        if let dir = installedModelDirectory, fm.fileExists(atPath: dir.path) {
            try fm.removeItem(at: dir)
        }
        if fm.fileExists(atPath: store.nemotronModelsDirectory.path) {
            let items = (try? fm.contentsOfDirectory(at: store.nemotronModelsDirectory, includingPropertiesForKeys: nil)) ?? []
            for item in items { try? fm.removeItem(at: item) }
        }
    }

    public func preload() async throws -> SharedNemotronMultilingualModels {
        if let loadedModels { return loadedModels }
        if let existing = sharedLoadingTask { return try await existing.value }

        guard let dir = installedModelDirectory else {
            throw Failure(tr("请先在「设置 → 本地模型」下载 Nemotron 3.5 模型。", en: "Download Nemotron 3.5 in Settings → Local Models first."))
        }
        if !MemoryGuard.canSafelyLoadNemotron() {
            let availMB = MemoryGuard.snapshot().availableMB
            throw Failure(trf(
                "当前可用内存偏低（剩余 {0} MB），无法安全加载 Nemotron 3.5。请切换到 Apple 语音或释放内存后重试。",
                en: "Available memory is low ({0} MB) to load Nemotron 3.5. Switch to Apple Speech or free memory.",
                "\(availMB)"
            ))
        }

        let task = Task {
            try await StreamingNemotronMultilingualAsrManager.preloadShared(from: dir)
        }
        sharedLoadingTask = task
        do {
            let models = try await task.value
            loadedModels = models
            sharedLoadingTask = nil
            return models
        } catch {
            sharedLoadingTask = nil
            throw error
        }
    }

    public func release() {
        sharedLoadingTask?.cancel()
        sharedLoadingTask = nil
        loadedModels = nil
    }

    public func run(
        frames: AsyncStream<AudioFrame>,
        language: String,
        idleFinalizeSeconds: Double = 5.0,
        timing: TranscriptTiming? = nil,
        emit: @escaping TranscriptEmit
    ) async throws {
        let models = try await preload()
        let manager = StreamingNemotronMultilingualAsrManager()
        try await manager.loadFromShared(models)
        let langCode: String? = (language == "auto" || language.clean.isEmpty) ? nil : language.baseLanguage
        await manager.setLanguage(langCode)

        let idleLimit = max(1.5, min(20.0, idleFinalizeSeconds))
        var start: Double?
        var quietBytes = 0
        var lastPartial = ""
        var lastWordChangeTime: Double = 0

        for await frame in frames {
            try Task.checkCancellation()
            let voiced = frame.data.pcm16Level > 0.002
            if start == nil && voiced {
                start = frame.start
                lastWordChangeTime = frame.start
            }
            guard let segmentStart = start else { continue }
            quietBytes = voiced ? 0 : quietBytes + frame.data.count

            let samples = frame.data.pcm16Floats
            _ = try await manager.process(samples: samples)

            let partial = (await manager.getPartialTranscript()).clean
            if !partial.isEmpty && partial != lastPartial {
                await emit(partial, segmentStart, false)
                lastPartial = partial
                lastWordChangeTime = frame.end
            }

            let noNewWordsTimeout = !lastPartial.isEmpty && (frame.end - lastWordChangeTime >= idleLimit)
            if quietBytes >= 25_600 || frame.end - segmentStart >= 25.0 || noNewWordsTimeout {
                let finalText = (try await manager.finish()).clean
                if !finalText.isEmpty {
                    await timing?([], segmentStart, frame.end - Double(quietBytes) / 32_000)
                    await emit(finalText, segmentStart, true)
                }
                await manager.reset()
                await manager.setLanguage(langCode)
                start = nil
                quietBytes = 0
                lastPartial = ""
                lastWordChangeTime = 0
            }
        }

        if let segmentStart = start {
            let finalText = (try await manager.finish()).clean
            if !finalText.isEmpty {
                await emit(finalText, segmentStart, true)
            }
        }
    }
}
