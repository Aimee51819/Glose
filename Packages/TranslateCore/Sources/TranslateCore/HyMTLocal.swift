import CryptoKit
import Foundation
@preconcurrency import LlamaBridge

extension TMLlamaBridge: @retroactive @unchecked Sendable {}

public struct HyMTSpec: Codable, Equatable, Sendable {
    public let id: String
    public let modelID: LocalAIModelID
    public let displayName: String
    public let fileName: String
    public let downloadURL: String
    public let expectedBytes: Int64
    public let sha256: String
    public let templateStyle: Int // 0 = Hy-MT3 Hunyuan, 1 = Qwen3.5 ChatML
    public let mmprojFileName: String?
    public let mmprojDownloadURL: String?
    public let mmprojExpectedBytes: Int64
    public let mmprojSHA256: String?

    public var hasVisionProjector: Bool { mmprojFileName != nil && mmprojDownloadURL != nil }

    public static let hyMT3Small = HyMTSpec(
        id: LocalAIModelID.hyMT3.rawValue,
        modelID: .hyMT3,
        displayName: "Hy-MT3 1.8B (Q4_K_M)",
        fileName: "Hy-MT3-1.8B-Q4_K_M.gguf",
        downloadURL: "https://huggingface.co/tencent/Hy-MT3-1.8B-GGUF/resolve/main/Hy-MT3-1.8B-Q4_K_M.gguf",
        expectedBytes: 1_348_432_160,
        sha256: "bae6e591103654ff43ef0de7d1492f6e6df1f955505f6bb2cc52e86fc399a942",
        templateStyle: 0,
        mmprojFileName: nil,
        mmprojDownloadURL: nil,
        mmprojExpectedBytes: 0,
        mmprojSHA256: nil
    )

    public static let qwen35_2B = HyMTSpec(
        id: LocalAIModelID.qwen35_2b.rawValue,
        modelID: .qwen35_2b,
        displayName: "Qwen3.5-2B (Q4_K_M)",
        fileName: "Qwen3.5-2B-Q4_K_M.gguf",
        downloadURL: "https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/main/Qwen3.5-2B-Q4_K_M.gguf",
        expectedBytes: 1_280_835_840,
        sha256: "aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223",
        templateStyle: 1,
        mmprojFileName: "Qwen3.5-2B-mmproj-F16.gguf",
        mmprojDownloadURL: "https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/main/mmproj-F16.gguf",
        mmprojExpectedBytes: 668_227_264,
        mmprojSHA256: "7035e9cb8d7c6a9681d07eef9a364783e86ea4cd73faab2eabb4f43a101830c7"
    )

    public static let qwen35_08B = HyMTSpec(
        id: LocalAIModelID.qwen35_08b.rawValue,
        modelID: .qwen35_08b,
        displayName: "Qwen3.5-0.8B (Q4_K_M)",
        fileName: "Qwen3.5-0.8B-Q4_K_M.gguf",
        downloadURL: "https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/resolve/main/Qwen3.5-0.8B-Q4_K_M.gguf",
        expectedBytes: 532_517_120,
        sha256: "bd258782e35f7f458f8aced1adc053e6e92e89bc735ba3be89d38a06121dc517",
        templateStyle: 1,
        mmprojFileName: "Qwen3.5-0.8B-mmproj-F16.gguf",
        mmprojDownloadURL: "https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/resolve/main/mmproj-F16.gguf",
        mmprojExpectedBytes: 204_987_232,
        mmprojSHA256: "56e4c6cfe73b0c82e3e82bc518d7591997e61d81f723fc41a586f4fa69ea2453"
    )

    public static func spec(for model: LocalAIModelID) -> HyMTSpec {
        switch model {
        case .hyMT3: return .hyMT3Small
        case .qwen35_2b: return .qwen35_2B
        case .qwen35_08b: return .qwen35_08B
        }
    }
}

/// Official Tencent Hy-MT3 102-language prompt routing & special-token sanitization.
public enum HyMTPrompts {
    public static func targetLanguageName(_ code: String) -> String {
        switch code {
        case "zh-Hans", "zh", "zh-CN": return "Chinese (Simplified)"
        case "zh-Hant", "zh-TW", "zh-HK": return "Chinese (Traditional)"
        case "en", "en-US", "en-GB": return "English"
        case "fr", "fr-FR": return "French"
        case "es", "es-ES": return "Spanish"
        case "ja", "ja-JP": return "Japanese"
        case "ko", "ko-KR": return "Korean"
        case "de", "de-DE": return "German"
        case "it", "it-IT": return "Italian"
        case "pt", "pt-BR", "pt-PT": return "Portuguese"
        case "ru", "ru-RU": return "Russian"
        case "ar", "ar-SA": return "Arabic"
        default:
            guard LanguageCatalog.looksLikeLanguageCode(code) else { return code }
            return Locale(identifier: "en").localizedString(forIdentifier: code)
                ?? Locale(identifier: "en").localizedString(forLanguageCode: code.baseLanguage)
                ?? code
        }
    }

    public static func chineseTargetLanguageName(_ code: String) -> String {
        switch code {
        case "zh-Hans", "zh", "zh-CN": return "简体中文"
        case "zh-Hant", "zh-TW", "zh-HK": return "繁体中文"
        case "en", "en-US", "en-GB": return "英语"
        case "fr", "fr-FR": return "法语"
        case "es", "es-ES": return "西班牙语"
        case "ja", "ja-JP": return "日语"
        case "ko", "ko-KR": return "韩语"
        case "de", "de-DE": return "德语"
        case "it", "it-IT": return "意大利语"
        case "pt", "pt-BR", "pt-PT": return "葡萄牙语"
        case "ru", "ru-RU": return "俄语"
        case "ar", "ar-SA": return "阿拉伯语"
        default:
            guard LanguageCatalog.looksLikeLanguageCode(code) else { return code }
            return Locale(identifier: "zh-Hans").localizedString(forIdentifier: code)
                ?? Locale(identifier: "zh-Hans").localizedString(forLanguageCode: code.baseLanguage)
                ?? targetLanguageName(code)
        }
    }

    public static func isLikelyChinese(_ text: String) -> Bool {
        var hasHan = false
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) { return false } // Kana -> Japanese
            if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) { hasHan = true }
        }
        return hasHan
    }

    public static func systemPrompt(for target: String, sourceText: String = "") -> String {
        switch target {
        case "zh-Hans", "zh", "zh-CN":
            return "将以下文本翻译为中国大陆的简体中文，注意只需要输出翻译后的结果，不要额外解释："
        case "zh-Hant", "zh-TW", "zh-HK":
            return "将以下文本翻译为繁体中文，注意只需要输出翻译后的结果，不要额外解释："
        default:
            if isLikelyChinese(sourceText) {
                return "将以下文本翻译为\(chineseTargetLanguageName(target))，注意只需要输出翻译后的结果，不要额外解释："
            }
            return "Translate the following segment into \(targetLanguageName(target)), without additional explanation."
        }
    }

    public static func cleanOutput(_ raw: String) -> String {
        var cleaned = raw
        // Strip any <think>...</think> blocks from Qwen3.5 if emitted.
        while let start = cleaned.range(of: "<think>"),
              let end = cleaned.range(of: "</think>", range: start.upperBound..<cleaned.endIndex) {
            cleaned.removeSubrange(start.lowerBound..<end.upperBound)
        }
        if let strayThink = cleaned.range(of: "<think>") {
            cleaned.removeSubrange(strayThink.lowerBound..<cleaned.endIndex)
        }
        for token in [
            "<｜hy_place▁holder▁no▁2｜>",
            "<｜hy_end▁of▁sentence｜>",
            "<｜hy_EOT｜>",
            "<|im_end|>",
            "<|endoftext|>",
            "</think>",
        ] {
            cleaned = cleaned.replacingOccurrences(of: token, with: "")
        }
        return cleaned.clean
    }
}

/// Persisted sidecar metadata for paused/interrupted model downloads so UI displays exact resumable progress.
public struct PartialDownloadProgress: Codable, Equatable, Sendable {
    public let writtenBytes: Int64
    public let expectedBytes: Int64

    public init(writtenBytes: Int64, expectedBytes: Int64) {
        self.writtenBytes = writtenBytes
        self.expectedBytes = expectedBytes
    }

    public var fraction: Double {
        guard expectedBytes > 0 else { return 0 }
        return min(0.99, max(0, Double(writtenBytes) / Double(expectedBytes)))
    }
}

/// Persistent iOS/macOS background URLSession hub enabling true background downloads & byte-exact pause/resume.
public final class BackgroundModelDownloadHub: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    public static let shared = BackgroundModelDownloadHub()
    public static let sessionIdentifier = "com.zonghangfu.translateme.modeldownloads"

    private struct ActiveTransfer {
        let destination: URL
        let resumeURL: URL
        let progressURL: URL
        let expectedBytes: Int64
        var onProgress: @Sendable (Double, Int64, Int64) -> Void
        var continuation: CheckedContinuation<URL, Error>?
        var discardOnCancel: Bool = false
        var isPausingWithResumeCallback: Bool = false
        var lastWrittenBytes: Int64 = 0
        var lastExpectedBytes: Int64 = 0
        var lastSavedProgressAt: CFAbsoluteTime = 0
    }

    private let lock = NSLock()
    private var transfers = [String: ActiveTransfer]() // key = taskDescription (destination filename)
    private var activeTasks = [String: URLSessionDownloadTask]()
    private var backgroundCompletionHandler: (() -> Void)?
    private lazy var urlSession: URLSession = {
        let config: URLSessionConfiguration
        #if os(iOS)
        config = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        #else
        config = URLSessionConfiguration.default
        #endif
        config.waitsForConnectivity = true
        config.timeoutIntervalForResource = 7200
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    private override init() {
        super.init()
    }

    public func handleBackgroundSessionEvents(identifier: String, completionHandler: @escaping () -> Void) {
        guard identifier == Self.sessionIdentifier else {
            completionHandler()
            return
        }
        lock.lock()
        backgroundCompletionHandler = completionHandler
        lock.unlock()
        _ = urlSession
    }

    public static func resumeDataURL(for destination: URL) -> URL {
        destination.appendingPathExtension("resume")
    }

    public static func progressMetaURL(for destination: URL) -> URL {
        destination.appendingPathExtension("dlmeta")
    }

    public static func loadPartialProgress(for destination: URL) -> PartialDownloadProgress? {
        let metaURL = progressMetaURL(for: destination)
        guard let data = try? Data(contentsOf: metaURL),
              let decoded = try? JSONDecoder().decode(PartialDownloadProgress.self, from: data),
              decoded.writtenBytes > 0
        else { return nil }
        let hasResume = FileManager.default.fileExists(atPath: resumeDataURL(for: destination).path)
        let hasPart = FileManager.default.fileExists(atPath: destination.appendingPathExtension("part").path)
        return (hasResume || hasPart) ? decoded : nil
    }

    public static func clearPartialFiles(for destination: URL) {
        let fm = FileManager.default
        for url in [
            resumeDataURL(for: destination),
            progressMetaURL(for: destination),
            destination.appendingPathExtension("part"),
        ] {
            if fm.fileExists(atPath: url.path) {
                try? fm.removeItem(at: url)
            }
        }
    }

    func downloadFile(
        url: URL,
        destination: URL,
        expectedBytes: Int64,
        onProgress: @escaping @Sendable (Double, Int64, Int64) -> Void
    ) async throws -> URL {
        let key = destination.lastPathComponent
        let resumeURL = Self.resumeDataURL(for: destination)
        let progressURL = Self.progressMetaURL(for: destination)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<URL, Error>) in
                let transfer = ActiveTransfer(
                    destination: destination,
                    resumeURL: resumeURL,
                    progressURL: progressURL,
                    expectedBytes: expectedBytes,
                    onProgress: onProgress,
                    continuation: cont
                )

                self.lock.lock()
                self.transfers[key] = transfer
                let existingTask = self.activeTasks[key]
                self.lock.unlock()

                if let existingTask, existingTask.state == .running || existingTask.state == .suspended {
                    existingTask.resume()
                    return
                }

                // Re-attach if background URLSession already has a live task from before app suspension.
                self.urlSession.getAllTasks { tasks in
                    if let liveTask = tasks.compactMap({ $0 as? URLSessionDownloadTask }).first(where: { $0.taskDescription == key && ($0.state == .running || $0.state == .suspended) }) {
                        self.lock.lock()
                        self.activeTasks[key] = liveTask
                        self.lock.unlock()
                        liveTask.resume()
                        return
                    }

                    let task: URLSessionDownloadTask
                    if let resumeData = try? Data(contentsOf: resumeURL), !resumeData.isEmpty {
                        try? FileManager.default.removeItem(at: resumeURL)
                        task = self.urlSession.downloadTask(withResumeData: resumeData)
                    } else {
                        task = self.urlSession.downloadTask(with: url)
                    }
                    task.taskDescription = key
                    self.lock.lock()
                    self.activeTasks[key] = task
                    self.lock.unlock()
                    task.resume()
                }
            }
        } onCancel: {
            self.pauseDownload(for: destination, discardData: false)
        }
    }

    func pauseDownload(for destination: URL, discardData: Bool) {
        let key = destination.lastPathComponent
        lock.lock()
        let task = activeTasks[key]
        var writtenSnapshot: Int64 = 0
        var expectedSnapshot: Int64 = 0
        var progressURLSnapshot = Self.progressMetaURL(for: destination)
        if var t = transfers[key] {
            t.discardOnCancel = discardData
            t.isPausingWithResumeCallback = !discardData && task != nil
            writtenSnapshot = t.lastWrittenBytes
            expectedSnapshot = t.lastExpectedBytes > 0 ? t.lastExpectedBytes : t.expectedBytes
            progressURLSnapshot = t.progressURL
            transfers[key] = t
        }
        lock.unlock()

        guard let task else {
            if discardData {
                Self.clearPartialFiles(for: destination)
            }
            finishTransfer(key: key, result: .failure(CancellationError()))
            return
        }

        if discardData {
            task.cancel()
            Self.clearPartialFiles(for: destination)
            finishTransfer(key: key, result: .failure(CancellationError()))
        } else {
            if writtenSnapshot > 0 {
                let meta = PartialDownloadProgress(writtenBytes: writtenSnapshot, expectedBytes: expectedSnapshot)
                if let data = try? JSONEncoder().encode(meta) {
                    try? FileManager.default.createDirectory(at: progressURLSnapshot.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? data.write(to: progressURLSnapshot, options: .atomic)
                }
            }
            task.cancel { [weak self] resumeData in
                if let resumeData, !resumeData.isEmpty {
                    let resumeURL = Self.resumeDataURL(for: destination)
                    try? FileManager.default.createDirectory(at: resumeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? resumeData.write(to: resumeURL, options: .atomic)
                }
                self?.finishTransfer(key: key, result: .failure(CancellationError()))
            }
        }
    }

    private func finishTransfer(key: String, result: Result<URL, Error>) {
        lock.lock()
        let cont = transfers[key]?.continuation
        transfers.removeValue(forKey: key)
        activeTasks.removeValue(forKey: key)
        lock.unlock()
        cont?.resume(with: result)
    }

    // MARK: - URLSessionDownloadDelegate

    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard let key = downloadTask.taskDescription else { return }
        lock.lock()
        guard var transfer = transfers[key] else {
            lock.unlock()
            return
        }
        let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : transfer.expectedBytes
        transfer.lastWrittenBytes = totalBytesWritten
        transfer.lastExpectedBytes = expected
        let now = CFAbsoluteTimeGetCurrent()
        let shouldPersist = transfer.lastSavedProgressAt == 0 || (now - transfer.lastSavedProgressAt) >= 1.0
        if shouldPersist {
            transfer.lastSavedProgressAt = now
        }
        transfers[key] = transfer
        let progressURL = transfer.progressURL
        let cb = transfer.onProgress
        lock.unlock()

        if shouldPersist {
            let meta = PartialDownloadProgress(writtenBytes: totalBytesWritten, expectedBytes: expected)
            if let data = try? JSONEncoder().encode(meta) {
                try? FileManager.default.createDirectory(at: progressURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: progressURL, options: .atomic)
            }
        }

        let frac = min(0.99, max(0, Double(totalBytesWritten) / Double(max(1, expected))))
        cb(frac, totalBytesWritten, expected)
    }

    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard let key = downloadTask.taskDescription else { return }
        lock.lock()
        let transfer = transfers[key]
        lock.unlock()

        // Even if the app was terminated and relaunched in background by iOS when the download completed,
        // move the completed file safely to `<Models/HyMT>/<key>.part` so it is never lost!
        let destination = transfer?.destination ?? TranslateStore.shared.hyMTModelsDirectory.appendingPathComponent(key)
        let resumeURL = transfer?.resumeURL ?? Self.resumeDataURL(for: destination)
        let progressURL = transfer?.progressURL ?? Self.progressMetaURL(for: destination)

        do {
            if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw Failure("HTTP \(http.statusCode)")
            }
            let partURL = destination.appendingPathExtension("part")
            try? FileManager.default.removeItem(at: partURL)
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: location, to: partURL)
            try? FileManager.default.removeItem(at: resumeURL)
            if transfer != nil {
                try? FileManager.default.removeItem(at: progressURL)
                finishTransfer(key: key, result: .success(partURL))
            } else {
                // Persist completed progress metadata so Settings shows ready-to-verify resume state on next open
                let sz = (try? partURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
                if sz > 0, let data = try? JSONEncoder().encode(PartialDownloadProgress(writtenBytes: sz, expectedBytes: sz)) {
                    try? data.write(to: progressURL, options: .atomic)
                }
            }
        } catch {
            if transfer != nil {
                finishTransfer(key: key, result: .failure(error))
            }
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let key = task.taskDescription, let error else { return }
        lock.lock()
        let transfer = transfers[key]
        lock.unlock()

        let ns = error as NSError
        // Persist resumeData on both explicit pause AND unexpected network interruption!
        if let transfer, !transfer.discardOnCancel,
           let resumeData = ns.userInfo[NSURLSessionDownloadTaskResumeData] as? Data,
           !resumeData.isEmpty {
            try? FileManager.default.createDirectory(at: transfer.resumeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? resumeData.write(to: transfer.resumeURL, options: .atomic)
            if transfer.lastWrittenBytes > 0 {
                let expected = transfer.lastExpectedBytes > 0 ? transfer.lastExpectedBytes : transfer.expectedBytes
                if let data = try? JSONEncoder().encode(PartialDownloadProgress(writtenBytes: transfer.lastWrittenBytes, expectedBytes: expected)) {
                    try? data.write(to: transfer.progressURL, options: .atomic)
                }
            }
        }

        // If `pauseDownload` is completing via `task.cancel(byProducingResumeData:)`, let that callback
        // flush `.resume` to disk before resuming the continuation so refreshModelStates sees it immediately.
        if let transfer, transfer.isPausingWithResumeCallback,
           ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled {
            return
        }

        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled {
            finishTransfer(key: key, result: .failure(CancellationError()))
        } else {
            finishTransfer(key: key, result: .failure(error))
        }
    }

    public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        lock.lock()
        let handler = backgroundCompletionHandler
        backgroundCompletionHandler = nil
        lock.unlock()
        if let handler {
            DispatchQueue.main.async {
                handler()
            }
        }
    }
}

/// Manages on-demand Hy-MT3 1.8B model lifecycle: download, verify, load on Metal,
/// single-sentence inference, and immediate background unload to keep iOS memory safe.
public actor HyMTLocalEngine {
    public static let shared = HyMTLocalEngine()

    public let store: TranslateStore
    public let spec: HyMTSpec
    private let bridge = TMLlamaBridge()
    private let inferenceQueue = DispatchQueue(label: "local.translateme.hymt.metal", qos: .userInitiated)
    private var activeDownloadDestination: URL?
    private var isBackgrounded = false

    public init(store: TranslateStore = .shared, spec: HyMTSpec = .hyMT3Small) {
        self.store = store
        self.spec = spec
    }

    public nonisolated func modelURL(for model: LocalAIModelID) -> URL {
        store.hyMTModelsDirectory.appendingPathComponent(HyMTSpec.spec(for: model).fileName)
    }

    public nonisolated func mmprojURL(for model: LocalAIModelID) -> URL? {
        guard let name = HyMTSpec.spec(for: model).mmprojFileName else { return nil }
        return store.hyMTModelsDirectory.appendingPathComponent(name)
    }

    public nonisolated var modelURL: URL {
        modelURL(for: .hyMT3)
    }

    public nonisolated func isInstalled(_ model: LocalAIModelID) -> Bool {
        let url = modelURL(for: model)
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        // Downloads are SHA-256-verified before being moved into place, so a complete file has exactly the
        // published size. Anything else (truncated / left by an older build) must never reach llama.cpp.
        return Self.sizeMatches(size, expected: HyMTSpec.spec(for: model).expectedBytes, floor: 100_000_000)
    }

    private nonisolated static func sizeMatches(_ size: Int64, expected: Int64, floor: Int64) -> Bool {
        expected > 0 ? size == expected : size >= floor
    }

    public nonisolated func isVisionInstalled(_ model: LocalAIModelID) -> Bool {
        guard isInstalled(model), let url = mmprojURL(for: model) else { return false }
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return Self.sizeMatches(size, expected: HyMTSpec.spec(for: model).mmprojExpectedBytes, floor: 50_000_000)
    }

    public nonisolated func incompleteDownloadProgress(for model: LocalAIModelID) -> PartialDownloadProgress? {
        let modelSpec = HyMTSpec.spec(for: model)
        let mainDest = modelURL(for: model)
        if !isInstalled(model) {
            if let mainProg = BackgroundModelDownloadHub.loadPartialProgress(for: mainDest) {
                return mainProg
            }
            return nil
        }
        // Main GGUF installed; check if companion vision projector download is incomplete.
        if modelSpec.hasVisionProjector, !isVisionInstalled(model), let vDest = mmprojURL(for: model) {
            return BackgroundModelDownloadHub.loadPartialProgress(for: vDest)
        }
        return nil
    }

    public nonisolated var isInstalled: Bool {
        anyInstalled
    }

    public nonisolated var anyInstalled: Bool {
        LocalAIModelID.allCases.contains(where: { isInstalled($0) })
    }

    public nonisolated var installedModels: [LocalAIModelID] {
        LocalAIModelID.allCases.filter { isInstalled($0) }
    }

    public nonisolated func installedSizeBytes(_ model: LocalAIModelID) -> Int64 {
        let mainBytes = (try? modelURL(for: model).resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        let visionBytes: Int64
        if let vURL = mmprojURL(for: model) {
            visionBytes = (try? vURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        } else {
            visionBytes = 0
        }
        return mainBytes + visionBytes
    }

    public nonisolated var installedSizeBytes: Int64 {
        LocalAIModelID.allCases.reduce(0) { $0 + installedSizeBytes($1) }
    }

    public var isLoaded: Bool {
        bridge.isLoaded
    }

    public var loadedModelID: LocalAIModelID? {
        guard bridge.isLoaded, let loadedPath = bridge.loadedModelPath else { return nil }
        return LocalAIModelID.allCases.first { modelURL(for: $0).path == loadedPath }
    }

    public func setBackgrounded(_ backgrounded: Bool, unloadImmediately: Bool) {
        isBackgrounded = backgrounded
        if backgrounded && unloadImmediately {
            unload()
        }
    }

    public func unload() {
        bridge.cancelActiveInference()
        bridge.unload()
    }

    public func cancelCurrentTranslation() {
        bridge.cancelInference(withTag: 1)
    }

    public func ensureLoaded(_ model: LocalAIModelID = .hyMT3, nCtx: UInt32 = 2048) async throws {
        guard !isBackgrounded else {
            throw Failure(tr("应用在后台时已暂停本地 Metal 翻译。", en: "Local Metal translation is paused in background."))
        }
        guard isInstalled(model) else {
            throw Failure(trf("{0} 尚未下载，请在设置中下载模型。", en: "{0} is not downloaded yet. Download it in Settings.", model.displayName))
        }
        let targetURL = modelURL(for: model)
        if bridge.isLoaded && bridge.loadedModelPath == targetURL.path {
            return
        }
        if model.recommends8GBRAM && !MemoryGuard.canSafelyLoadHyMT() {
            let availMB = MemoryGuard.snapshot().availableMB
            throw Failure(trf(
                "当前可用内存不足（剩余 {0} MB），无法安全加载 {1}。请切换为 Apple 翻译、轻量模型或关闭其他应用后重试。",
                en: "Available memory is too low ({0} MB) to safely load {1}. Switch to Apple Translate, Qwen3.5-0.8B, or close other apps.",
                "\(availMB)", model.displayName
            ))
        }
        try ModelLoadFailures.begin(model.rawValue, name: model.displayName)
        let path = targetURL.path
        let b = bridge
        let kind = FirstCompileMonitor.llamaKind
        let cold = !FirstCompileMonitor.isWarm(kind)
        if cold {
            await MainActor.run {
                FirstCompileMonitor.shared.begin(
                    kind: kind,
                    title: tr("首次启用 AI 模型", en: "Starting AI for the First Time"),
                    detail: tr("正在优化系统，大约需要 30–40 秒，请稍候。", en: "Optimizing for this device — about 30–40 seconds. Please wait."))
            }
        }
        do {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                inferenceQueue.async {
                    do {
                        try b.loadModel(atPath: path, nCtx: nCtx)
                        cont.resume()
                    } catch {
                        cont.resume(throwing: error)
                    }
                }
            }
        } catch {
            if cold { await MainActor.run { FirstCompileMonitor.shared.end(kind: kind, success: false) } }
            if error is CancellationError { ModelLoadFailures.cancelled(model.rawValue) }
            else { await ModelLoadFailures.failed(model.rawValue, name: model.displayName) }
            throw error
        }
        ModelLoadFailures.succeeded(model.rawValue)
        if cold { await MainActor.run { FirstCompileMonitor.shared.end(kind: kind, success: true) } }
    }

    public func translate(
        _ text: String,
        targetLanguage: String,
        model: LocalAIModelID = .hyMT3,
        maxTokens: Int32 = 384,
        onToken: (@Sendable (String) -> Void)? = nil
    ) async throws -> String {
        let trimmed = text.clean
        guard !trimmed.isEmpty else { return "" }
        try await ensureLoaded(model)
        let modelSpec = HyMTSpec.spec(for: model)
        let systemPrompt = HyMTPrompts.systemPrompt(for: targetLanguage, sourceText: trimmed)
        let b = bridge
        let raw = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
                inferenceQueue.async {
                    do {
                        let output = try b.translate(
                            withSystemPrompt: systemPrompt,
                            userText: trimmed,
                            maxTokens: maxTokens,
                            requestTag: 1,
                            templateStyle: modelSpec.templateStyle,
                            onToken: onToken
                        )
                        cont.resume(returning: output)
                    } catch {
                        let nsError = error as NSError
                        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                            cont.resume(throwing: CancellationError())
                        } else {
                            cont.resume(throwing: error)
                        }
                    }
                }
            }
        } onCancel: {
            b.cancelInference(withTag: 1)
        }
        let cleaned = HyMTPrompts.cleanOutput(raw)
        guard !cleaned.isEmpty else {
            throw Failure(tr("本地翻译返回为空。", en: "Local translation returned empty output."))
        }
        return cleaned
    }

    /// Runs general-purpose on-device AI Q&A streaming using the selected local GGUF model (with optional vision image for Qwen3.5).
    public func generateChat(
        systemPrompt: String,
        userPrompt: String,
        model: LocalAIModelID = .hyMT3,
        imageData: Data? = nil,
        maxTokens: Int32 = 512,
        onToken: (@Sendable (String) -> Void)? = nil
    ) async throws -> String {
        try await ensureLoaded(model, nCtx: 2048)
        let modelSpec = HyMTSpec.spec(for: model)
        let clippedSystem = systemPrompt.count > 480 ? String(systemPrompt.prefix(480)) : systemPrompt
        let clippedUser = userPrompt.count > 2200 ? String(userPrompt.suffix(2200)) : userPrompt
        let b = bridge
        let visionPath: String? = (imageData != nil && isVisionInstalled(model)) ? mmprojURL(for: model)?.path : nil
        let imgPayload = imageData
        let raw = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
                inferenceQueue.async {
                    do {
                        let output: String
                        if let imgPayload, let visionPath {
                            output = try b.generateVision(
                                withSystemPrompt: clippedSystem,
                                userText: clippedUser,
                                imageData: imgPayload,
                                mmprojPath: visionPath,
                                maxTokens: maxTokens,
                                requestTag: 2,
                                templateStyle: modelSpec.templateStyle,
                                onToken: onToken
                            )
                        } else {
                            output = try b.translate(
                                withSystemPrompt: clippedSystem,
                                userText: clippedUser,
                                maxTokens: maxTokens,
                                requestTag: 2,
                                templateStyle: modelSpec.templateStyle,
                                onToken: onToken
                            )
                        }
                        cont.resume(returning: output)
                    } catch {
                        let nsError = error as NSError
                        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                            cont.resume(throwing: CancellationError())
                        } else {
                            cont.resume(throwing: error)
                        }
                    }
                }
            }
        } onCancel: {
            b.cancelInference(withTag: 2)
        }
        let cleaned = HyMTPrompts.cleanOutput(raw)
        guard !cleaned.isEmpty else {
            throw Failure(tr("本地模型返回为空。", en: "Local model returned empty output."))
        }
        return cleaned
    }

    // MARK: - Background Resumable Download / Pause / Verify / Remove

    public func cancelDownload(discardPartial: Bool = false) {
        if let dest = activeDownloadDestination {
            BackgroundModelDownloadHub.shared.pauseDownload(for: dest, discardData: discardPartial)
            activeDownloadDestination = nil
        }
    }

    public func download(
        _ model: LocalAIModelID = .hyMT3,
        source: ModelDownloadSource = .auto,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        try store.prepareDirectory(store.hyMTModelsDirectory, excludeFromBackup: true)
        let bases = await ModelDownloadEndpoint.candidateBaseURLs(for: source)
        for (idx, baseURL) in bases.enumerated() {
            do {
                try await download(model, baseURL: baseURL, onProgress: onProgress)
                return
            } catch {
                let isLast = idx == bases.count - 1
                if isLast || ModelDownloadEndpoint.isUserCancellation(error) { throw error }
                onProgress(0, tr("无法连接 Hugging Face，正在切换到中国大陆镜像…", en: "Hugging Face unreachable — switching to the China mirror..."))
            }
        }
    }

    private func download(
        _ model: LocalAIModelID,
        baseURL: String,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        let targetSpec = HyMTSpec.spec(for: model)
        let useMirror = baseURL == ModelDownloadEndpoint.chinaMirrorBaseURL
        let modelName = model.displayName
        let needsMain = !isInstalled(model)
        let needsVision = targetSpec.hasVisionProjector && !isVisionInstalled(model)

        onProgress(
            0,
            useMirror
                ? tr("正在连接中国大陆镜像 (HF-Mirror)…", en: "Connecting to China Mirror (HF-Mirror)...")
                : tr("正在连接 Hugging Face…", en: "Connecting to Hugging Face...")
        )

        let totalExpected = (needsMain ? targetSpec.expectedBytes : 0) + (needsVision ? targetSpec.mmprojExpectedBytes : 0)
        var completedWeight: Double = 0

        if needsMain {
            let mainWeight = totalExpected > 0 ? Double(targetSpec.expectedBytes) / Double(totalExpected) : 1.0
            try await downloadAndVerifyFile(
                rawURL: targetSpec.downloadURL,
                baseURL: baseURL,
                destination: modelURL(for: model),
                expectedBytes: targetSpec.expectedBytes,
                expectedSHA256: targetSpec.sha256,
                displayLabel: modelName,
                progressStart: 0.0,
                progressSpan: mainWeight * 0.96,
                onProgress: onProgress
            )
            completedWeight = mainWeight * 0.96
        }

        if needsVision,
           let vRawURL = targetSpec.mmprojDownloadURL,
           let vSHA = targetSpec.mmprojSHA256,
           let vDest = mmprojURL(for: model) {
            let visionLabel = "\(modelName) Vision"
            let span = max(0.04, 0.99 - completedWeight)
            try await downloadAndVerifyFile(
                rawURL: vRawURL,
                baseURL: baseURL,
                destination: vDest,
                expectedBytes: targetSpec.mmprojExpectedBytes,
                expectedSHA256: vSHA,
                displayLabel: visionLabel,
                progressStart: completedWeight,
                progressSpan: span,
                onProgress: onProgress
            )
        }

        onProgress(1.0, trf("{0} 已安装就绪", en: "{0} installed and ready", modelName))
    }

    private func downloadAndVerifyFile(
        rawURL: String,
        baseURL: String,
        destination: URL,
        expectedBytes: Int64,
        expectedSHA256: String,
        displayLabel: String,
        progressStart: Double,
        progressSpan: Double,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        let resolvedURLString = ModelDownloadEndpoint.rewriteHuggingFaceURL(rawURL, baseURL: baseURL)
        guard let url = URL(string: resolvedURLString) else {
            throw Failure("Invalid local model download URL.")
        }

        // Reuse an already-downloaded `.part` file if present (e.g. finished in background before SHA verify).
        let existingPart = destination.appendingPathExtension("part")
        let existingPartSize = (try? existingPart.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        let partURL: URL
        if existingPartSize == expectedBytes {
            partURL = existingPart
        } else {
            activeDownloadDestination = destination
            defer { activeDownloadDestination = nil }
            let meter = DownloadMeter()
            partURL = try await BackgroundModelDownloadHub.shared.downloadFile(
                url: url,
                destination: destination,
                expectedBytes: expectedBytes
            ) { frac, written, expected in
                onProgress(progressStart + frac * progressSpan * 0.95, meter.status(displayLabel, written: written, total: expected))
            }
        }

        try Task.checkCancellation()

        onProgress(progressStart + progressSpan * 0.97, tr("正在校验 SHA-256 完整性…", en: "Verifying SHA-256 checksum..."))
        let actualSHA = try Self.sha256Streamed(fileURL: partURL)
        guard actualSHA.lowercased() == expectedSHA256.lowercased() else {
            BackgroundModelDownloadHub.clearPartialFiles(for: destination)
            throw Failure(tr("模型校验失败（SHA-256 不匹配），请重新下载。", en: "SHA-256 checksum mismatch. Please retry download."))
        }

        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: partURL, to: destination)
        BackgroundModelDownloadHub.clearPartialFiles(for: destination)
        var mutable = destination
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? mutable.setResourceValues(rv)
    }

    public func removeModel(_ model: LocalAIModelID = .hyMT3) throws {
        let targetURL = modelURL(for: model)
        if activeDownloadDestination == targetURL {
            cancelDownload(discardPartial: true)
        }
        if let vURL = mmprojURL(for: model), activeDownloadDestination == vURL {
            cancelDownload(discardPartial: true)
        }
        if loadedModelID == model {
            unload()
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: targetURL.path) {
            try fm.removeItem(at: targetURL)
        }
        BackgroundModelDownloadHub.clearPartialFiles(for: targetURL)
        if let vURL = mmprojURL(for: model) {
            if fm.fileExists(atPath: vURL.path) {
                try? fm.removeItem(at: vURL)
            }
            BackgroundModelDownloadHub.clearPartialFiles(for: vURL)
        }
    }

    /// Streams file in 1 MB slices so SHA-256 verification never spikes iOS memory.
    public static func sha256Streamed(fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
