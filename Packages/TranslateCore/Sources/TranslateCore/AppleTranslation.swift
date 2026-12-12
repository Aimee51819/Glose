import Foundation
import NaturalLanguage
import Translation

/// Structured error raised when Apple's offline language pack is not yet downloaded.
/// Allows the UI to show an inline prompt directly inside the translation box with 1-tap download / Settings jump!
public struct AppleTranslationMissingPackError: LocalizedError, Sendable {
    public let sourceCode: String
    public let targetCode: String
    public let message: String

    public init(sourceCode: String, targetCode: String, message: String) {
        self.sourceCode = sourceCode
        self.targetCode = targetCode
        self.message = message
    }

    public var errorDescription: String? { message }

    public var packInfo: AppleTranslationMissingPack {
        AppleTranslationMissingPack(sourceCode: sourceCode, targetCode: targetCode, message: message)
    }
}

/// Cross-OS Apple on-device Translation engine.
/// - On iOS 26+ / macOS 26+: uses headless `TranslationSession(installedSource:target:)` directly.
/// - On iOS 18-25 / macOS 15: delegates through `AppleTranslationHostBridge` wired to SwiftUI `.translationTask`.
public actor AppleTranslationEngine {
    public static let shared = AppleTranslationEngine()

    private var headlessSessions = [String: TranslationSession]()
    private weak var hostBridge: AppleTranslationHostBridge?

    public init() {}

    public func attachHostBridge(_ bridge: AppleTranslationHostBridge) {
        self.hostBridge = bridge
    }

    public func clearCache() {
        headlessSessions.removeAll()
    }

    public static func languageStatuses(target: String) async -> [(code: String, installed: Bool)] {
        let availability = makeAvailability()
        let to = Locale.Language(identifier: target)
        var list = [(String, Bool)]()
        for lang in await availability.supportedLanguages {
            let status = await availability.status(from: lang, to: to)
            list.append((lang.minimalIdentifier, status == .installed))
        }
        return list.sorted { $0.0 < $1.0 }
    }

    private static func makeAvailability() -> LanguageAvailability {
        if #available(iOS 26.4, macOS 26.4, *) {
            return LanguageAvailability(preferredStrategy: .lowLatency)
        }
        return LanguageAvailability()
    }

    public static func allSupportedLanguageCodes() async -> [String] {
        let availability = LanguageAvailability()
        let languages = await availability.supportedLanguages
        var seen = Set<String>()
        var codes = [String]()
        for lang in languages {
            let id = lang.minimalIdentifier
            if seen.insert(id).inserted {
                codes.append(id)
            }
        }
        return codes.sorted()
    }

    /// Apple Translation pack status for a language pair (base languages; regions ignored).
    public static func packState(source: String, target: String) async -> AppleSpeechASR.PackState {
        if await isPackInstalled(source: source, target: target) { return .installed }
        let availability = LanguageAvailability()
        let from = Locale.Language(identifier: source)
        let to = Locale.Language(identifier: target)
        let status = await availability.status(from: from, to: to)
        return status == .unsupported ? .unsupported : .downloadable
    }

    public static func isPackInstalled(source: String, target: String) async -> Bool {
        let to = Locale.Language(identifier: target)
        let checks: [LanguageAvailability] = {
            if #available(iOS 26.4, macOS 26.4, *) {
                return [LanguageAvailability(preferredStrategy: .lowLatency), LanguageAvailability()]
            }
            return [LanguageAvailability()]
        }()
        for availability in checks {
            let languages = await availability.supportedLanguages
            let candidates =
                [Locale.Language(identifier: source)]
                + languages.filter { $0.minimalIdentifier.baseLanguage == source.baseLanguage }
            for candidate in candidates {
                if await availability.status(from: candidate, to: to) == .installed {
                    return true
                }
            }
        }
        return false
    }

    public func translate(
        _ text: String,
        sourceHint: String,
        speechLocale: String,
        target: String,
        uiLang: AppLanguage = L10n.current
    ) async throws -> String {
        let trimmed = text.clean
        guard !trimmed.isEmpty else { return "" }

        let detectedCode: String
        if sourceHint == "auto" {
            detectedCode = NLLanguageRecognizer.dominantLanguage(for: trimmed)?.rawValue
                ?? (speechLocale == "auto" ? "en" : speechLocale)
        } else {
            detectedCode = sourceHint
        }

        if detectedCode == target || (detectedCode.baseLanguage == target.baseLanguage && detectedCode.baseLanguage != "zh") {
            return trimmed
        }
        if detectedCode.baseLanguage == "zh" && target == "zh-Hans" {
            return trimmed.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? trimmed
        }

        if #available(iOS 26.0, macOS 26.0, *) {
            let key = detectedCode + ">" + target
            if headlessSessions[key] == nil {
                let to = Locale.Language(identifier: target)

                // Try preferred low-latency strategy first (iOS 26.4+), then seamlessly fall back to
                // standard installed packs so already-downloaded Apple packs NEVER trigger a false missing-pack prompt!
                var createdSession: TranslationSession?
                var sourceCodesToTry = [detectedCode]
                if sourceHint == "auto", speechLocale != "auto", !speechLocale.clean.isEmpty,
                   speechLocale.baseLanguage != detectedCode.baseLanguage {
                    sourceCodesToTry.append(speechLocale)
                }

                if #available(iOS 26.4, macOS 26.4, *) {
                    let lowLatAvail = LanguageAvailability(preferredStrategy: .lowLatency)
                    let lowLatLangs = await lowLatAvail.supportedLanguages
                    outerLow: for code in sourceCodesToTry {
                        let candidates = [Locale.Language(identifier: code)]
                            + lowLatLangs.filter { $0.minimalIdentifier.baseLanguage == code.baseLanguage }
                        for cand in candidates {
                            if await lowLatAvail.status(from: cand, to: to) == .installed {
                                createdSession = TranslationSession(installedSource: cand, target: to, preferredStrategy: .lowLatency)
                                break outerLow
                            }
                        }
                    }
                }

                if createdSession == nil {
                    let stdAvail = LanguageAvailability()
                    let stdLangs = await stdAvail.supportedLanguages
                    outerStd: for code in sourceCodesToTry {
                        let candidates = [Locale.Language(identifier: code)]
                            + stdLangs.filter { $0.minimalIdentifier.baseLanguage == code.baseLanguage }
                        for cand in candidates {
                            if await stdAvail.status(from: cand, to: to) == .installed {
                                createdSession = TranslationSession(installedSource: cand, target: to)
                                break outerStd
                            }
                        }
                    }
                }

                guard let ready = createdSession else {
                    let srcName = LanguageCatalog.targetTitle(detectedCode, in: uiLang)
                    let dstName = LanguageCatalog.targetTitle(target, in: uiLang)
                    let msg = trf(
                        "尚未下载 Apple 离线翻译语言包（{0} → {1}），点击下方立即下载。",
                        en: "Apple offline pack ({0} → {1}) is not downloaded yet. Tap below to download.",
                        srcName, dstName,
                        in: uiLang
                    )
                    throw AppleTranslationMissingPackError(sourceCode: detectedCode, targetCode: target, message: msg)
                }
                headlessSessions[key] = ready
            }
            guard let session = headlessSessions[key] else {
                throw Failure(tr("无法初始化 Apple 翻译会话。", en: "Failed to initialize Apple Translation session.", in: uiLang))
            }
            let response = try await session.translate(trimmed)
            return response.targetText.clean
        }

        // iOS 18-25 / macOS 15 fallback through SwiftUI `.translationTask` bridge.
        guard let bridge = hostBridge else {
            throw Failure(tr("Apple 翻译桥接未就绪。", en: "Apple Translation host bridge not attached.", in: uiLang))
        }
        return try await bridge.translate(text: trimmed, source: detectedCode, target: target)
    }
}

/// Bridges SwiftUI's `.translationTask(configuration)` into:
/// 1) async translation calls on iOS 18-25 / macOS 15, AND
/// 2) official in-app system language-pack download prompts via `prepareTranslation()` on iOS 18-27!
@MainActor
public final class AppleTranslationHostBridge: ObservableObject {
    @Published public var configuration: TranslationSession.Configuration?

    private struct PendingRequest {
        let text: String
        let continuation: CheckedContinuation<String, Error>
    }

    private var activePair: String = ""
    private var activeSourceCode: String = ""
    private var activeTargetCode: String = ""
    private var activeSession: TranslationSession?
    private var queue = [PendingRequest]()
    private var pendingPrepareCompletion: (@MainActor (Error?) -> Void)?

    public init() {}

    /// Triggers Apple's native iOS system sheet to download a missing offline language pack.
    public func requestLanguagePackDownload(
        source: String,
        target: String,
        completion: @escaping @MainActor (Error?) -> Void
    ) {
        if let prev = pendingPrepareCompletion {
            pendingPrepareCompletion = nil
            prev(CancellationError())
        }
        pendingPrepareCompletion = completion
        activePair = source + ">" + target
        activeSourceCode = source
        activeTargetCode = target
        activeSession = nil

        Task { @MainActor [weak self] in
            guard let self else { return }
            let availability = LanguageAvailability()
            let supported = await availability.supportedLanguages
            let srcLang = supported.first(where: { $0.minimalIdentifier == source })
                ?? supported.first(where: { $0.minimalIdentifier.baseLanguage == source.baseLanguage })
                ?? Locale.Language(identifier: source)
            let dstLang = supported.first(where: { $0.minimalIdentifier == target })
                ?? supported.first(where: { $0.minimalIdentifier.baseLanguage == target.baseLanguage })
                ?? Locale.Language(identifier: target)

            // Verify pack status first: if unsupported by Apple, report clearly instead of silently closing.
            let status = await availability.status(from: srcLang, to: dstLang)
            if status == .unsupported {
                if let cb = self.pendingPrepareCompletion {
                    self.pendingPrepareCompletion = nil
                    cb(Failure(tr("Apple 翻译暂不支持该语言组合，请切换 AI 翻译。", en: "Apple Translate does not support this language pair. Switch to AI Translate.")))
                }
                return
            }

            let nextConfig = TranslationSession.Configuration(source: srcLang, target: dstLang)
            if self.configuration != nil {
                self.configuration = nil
                try? await Task.sleep(for: .milliseconds(80))
            }
            self.configuration = nextConfig
        }
    }

    /// Abandons a pack download whose system sheet / prepare task went away (e.g. the user left
    /// mid-download), so the app isn't left waiting forever and a new download can start.
    public func cancelPendingDownload() {
        if let cb = pendingPrepareCompletion {
            pendingPrepareCompletion = nil
            cb(CancellationError())
        }
        configuration = nil
    }

    public func translate(text: String, source: String, target: String) async throws -> String {
        let pair = source + ">" + target
        if let session = activeSession, activePair == pair {
            let result = try await session.translate(text)
            return result.targetText.clean
        }
        return try await withCheckedThrowingContinuation { cont in
            queue.append(PendingRequest(text: text, continuation: cont))
            let nextConfig = TranslationSession.Configuration(
                source: Locale.Language(identifier: source),
                target: Locale.Language(identifier: target)
            )
            activePair = pair
            activeSession = nil
            if configuration == nil {
                configuration = nextConfig
            } else {
                configuration = nextConfig
                configuration?.invalidate()
            }
        }
    }

    public func handleSession(_ session: TranslationSession) async {
        activeSession = session

        if let prepareCompletion = pendingPrepareCompletion {
            pendingPrepareCompletion = nil
            let src = activeSourceCode
            let dst = activeTargetCode
            do {
                try await session.prepareTranslation()
                // Confirm the pack is actually installed before clearing the missing-pack card!
                let installed = await AppleTranslationEngine.isPackInstalled(source: src, target: dst)
                if installed {
                    prepareCompletion(nil)
                } else {
                    prepareCompletion(CancellationError())
                }
            } catch {
                prepareCompletion(error)
            }
        }

        let pending = queue
        queue.removeAll()
        for item in pending {
            do {
                let res = try await session.translate(item.text)
                item.continuation.resume(returning: res.targetText.clean)
            } catch {
                item.continuation.resume(throwing: error)
            }
        }
    }
}
