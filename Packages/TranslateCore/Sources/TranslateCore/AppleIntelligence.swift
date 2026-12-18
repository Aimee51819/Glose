import Foundation
import ImageIO
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple's on-device foundation model (Apple Intelligence, FoundationModels framework, iOS 26+).
/// No download: the model ships with the OS on Apple Intelligence devices. Used for AI Q&A / summaries and
/// as an optional AI translator for the languages it supports.
public enum AppleIntelligenceEngine {

    public enum Status: Equatable, Sendable {
        case available
        case requiresNewerOS          // below iOS 26
        case deviceNotEligible        // no Apple Intelligence hardware
        case notEnabled               // Apple Intelligence turned off / not set up (iOS 26)
        case modelNotReady            // still downloading / preparing after an update
        case languageNotSupported     // device / Siri language isn't an Apple Intelligence language
        case unavailable              // other / unknown reason

        public var isAvailable: Bool { self == .available }

        /// The device has Apple Intelligence hardware and a new-enough OS, so it can be set up.
        public var isEligible: Bool {
            switch self {
            case .requiresNewerOS, .deviceNotEligible: return false
            default: return true
            }
        }

        public func message(in lang: AppLanguage) -> String {
            let name = AppleIntelligenceEngine.name(in: lang)
            switch self {
            case .available:
                return tr("已就绪，无需下载", en: "Ready — no download needed", in: lang)
            case .requiresNewerOS:
                return tr("需要 iOS 26 或更高版本", en: "Requires iOS 26 or later", in: lang)
            case .deviceNotEligible:
                return trf("此设备或所在地区不支持 {0}", en: "{0} isn't available on this device or in this region", name, in: lang)
            case .notEnabled:
                return trf("{0} 尚未开启", en: "{0} is turned off", name, in: lang)
            case .modelNotReady:
                return trf("{0} 正在下载模型，请保持联网，稍后再试", en: "{0} is still downloading its model. Stay online and try again later.", name, in: lang)
            case .languageNotSupported:
                return trf("当前设备语言暂不支持 {0}", en: "{0} doesn't support your device language yet", name, in: lang)
            case .unavailable:
                return trf("{0} 暂不可用", en: "{0} isn't available right now", name, in: lang)
            }
        }

        /// How to fix it in iOS Settings, when the user can.
        public func guide(in lang: AppLanguage) -> String? {
            let name = AppleIntelligenceEngine.name(in: lang)
            switch self {
            case .notEnabled:
                return trf("打开「设置」→「{0}与 Siri」，开启 {0}。", en: "Open Settings → {0} & Siri and turn on {0}.", name, in: lang)
            case .languageNotSupported:
                return trf("在「设置」→「通用」→「语言与地区」中，把设备语言和 Siri 语言设为 {0} 支持的语言（如简体中文、英语、日语）。", en: "In Settings → General → Language & Region, set the device and Siri language to one {0} supports (such as English, Chinese or Japanese).", name, in: lang)
            case .modelNotReady:
                return tr("连接 Wi-Fi 并接通电源，系统会自动完成下载。", en: "Connect to Wi-Fi and power; the download finishes automatically.", in: lang)
            default:
                return nil
            }
        }
    }

    /// Apple's own name for the feature: "Apple 智能" in Simplified Chinese, "Apple Intelligence" elsewhere.
    public static func name(in lang: AppLanguage) -> String {
        lang == .zh ? "Apple 智能" : "Apple Intelligence"
    }

    public static let displayName = "Apple Intelligence"

    /// Current availability (cheap; safe to call from views).
    public static var status: Status {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            let model = SystemLanguageModel.default
            switch model.availability {
            case .available:
                // Apple Intelligence needs the device / Siri language to be one it supports.
                return model.supportsLocale(Locale.current) ? .available : .languageNotSupported
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible: return .deviceNotEligible
                case .appleIntelligenceNotEnabled: return .notEnabled
                case .modelNotReady: return .modelNotReady
                @unknown default: return .unavailable
                }
            }
        }
        #endif
        return .requiresNewerOS
    }

    public static var isAvailable: Bool { status.isAvailable }

    /// Base language codes the model supports ("en", "zh", "ja" …); empty when unavailable.
    public static var supportedLanguageCodes: Set<String> {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), isAvailable {
            return Set(SystemLanguageModel.default.supportedLanguages.compactMap { $0.languageCode?.identifier })
        }
        #endif
        return []
    }

    /// Whether the model can read/write a language (matched on the base code, e.g. "pt" for "pt-BR").
    public static func supports(languageCode code: String) -> Bool {
        let base = Locale(identifier: code).language.languageCode?.identifier ?? code
        return supportedLanguageCodes.contains(base)
    }

    /// A translation pair is usable when the target is supported; an "auto" or unsupported source is passed
    /// through as text and the model still translates when it can read it.
    public static func supportsTranslation(to target: String) -> Bool {
        isAvailable && supports(languageCode: target)
    }

    // MARK: - Translation

    public static func translate(_ text: String, sourceHint: String, target: String) async throws -> String {
        let trimmed = text.clean
        guard !trimmed.isEmpty else { return "" }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            try ensureAvailable()
            let targetName = languageName(target)
            let sourceLine = (sourceHint == "auto" || sourceHint.isEmpty)
                ? ""
                : " The source language is \(languageName(sourceHint))."
            let instructions = """
            You are a professional translator. Translate the user's text into \(targetName).\(sourceLine) \
            Output only the translation — no quotes, notes, explanations or romanization. Keep names, numbers \
            and formatting. If the text is already in \(targetName), output it unchanged.
            """
            let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
            let session = LanguageModelSession(model: model, instructions: instructions)
            var options = GenerationOptions()
            options.temperature = 0.1
            options.maximumResponseTokens = max(128, min(1024, trimmed.count * 3))
            do {
                let response = try await session.respond(to: trimmed, options: options)
                return response.content.clean
            } catch {
                throw mapped(error)
            }
        }
        #endif
        throw Failure(Status.requiresNewerOS.message(in: L10n.current))
    }

    // MARK: - Q&A / summaries

    /// Streams an answer; `onToken` receives incremental text. Long prompts are trimmed from the start
    /// (oldest transcript first) to fit the model's context window.
    public static func generate(
        systemPrompt: String,
        userPrompt: String,
        imageData: Data? = nil,
        maxTokens: Int = 512,
        onToken: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            try ensureAvailable()
            let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
            // An image uses part of the context window; keep more room for it.
            let prompt = await fitted(userPrompt, system: systemPrompt, reserve: maxTokens + (imageData == nil ? 0 : 1024), model: model)
            let session = LanguageModelSession(model: model, instructions: systemPrompt)
            var options = GenerationOptions()
            options.temperature = 0.3
            options.maximumResponseTokens = maxTokens
            var emitted = ""
            do {
                let stream: LanguageModelSession.ResponseStream<String>
                if let imageData {
                    stream = try imageStream(session: session, prompt: prompt, imageData: imageData, options: options)
                } else {
                    stream = session.streamResponse(to: prompt, options: options)
                }
                for try await snapshot in stream {
                    try Task.checkCancellation()
                    let full = snapshot.content
                    if full.hasPrefix(emitted) {
                        let delta = String(full.dropFirst(emitted.count))
                        if !delta.isEmpty { onToken(delta) }
                    }
                    emitted = full
                    // The small model can fall into a loop repeating one line; stop as soon as it does.
                    if isLooping(full) { break }
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw mapped(error)
            }
            return collapsingRepeatedLines(emitted).clean
        }
        #endif
        throw Failure(Status.requiresNewerOS.message(in: L10n.current))
    }

    // MARK: - Images

    /// Whether this device's Apple model can read images (Apple Foundation Models 3, iOS 27+).
    public static var supportsImages: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 27.0, macOS 27.0, *), isAvailable {
            return SystemLanguageModel.default.capabilities.contains(.vision)
        }
        #endif
        return false
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, macOS 26.0, *)
    private static func imageStream(session: LanguageModelSession, prompt: String, imageData: Data,
                                    options: GenerationOptions) throws -> LanguageModelSession.ResponseStream<String> {
        guard #available(iOS 27.0, macOS 27.0, *), supportsImages,
              let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw Failure(trf("{0} 暂不支持图片，请改用支持视觉的模型（如 Qwen）。", en: "{0} can't read images here. Use a vision model such as Qwen.", name(in: L10n.current), in: L10n.current))
        }
        return session.streamResponse(options: options) {
            prompt
            Attachment(cgImage)
        }
    }
    #endif

    // MARK: - Helpers

    /// True when the last three complete lines are identical.
    static func isLooping(_ text: String) -> Bool {
        guard text.hasSuffix("\n") else { return false }
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.count >= 3 else { return false }
        return lines[lines.count - 1] == lines[lines.count - 2] && lines[lines.count - 2] == lines[lines.count - 3]
    }

    /// Drops lines that merely repeat the previous non-empty line.
    static func collapsingRepeatedLines(_ text: String) -> String {
        var out: [Substring] = []
        var last: String?
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let key = line.trimmingCharacters(in: .whitespaces)
            if !key.isEmpty, key == last { continue }
            if !key.isEmpty { last = key }
            out.append(line)
        }
        return out.joined(separator: "\n")
    }

    private static func ensureAvailable() throws {
        let s = status
        guard s.isAvailable else { throw Failure(s.message(in: L10n.current)) }
    }

    #if canImport(FoundationModels)
    /// Keeps the newest part of `prompt` so instructions + prompt + reply fit the context window.
    @available(iOS 26.0, macOS 26.0, *)
    private static func fitted(_ prompt: String, system: String, reserve: Int, model: SystemLanguageModel) async -> String {
        let budget = max(512, model.contextSize - reserve - 64)
        func tokens(_ text: String) async -> Int {
            if #available(iOS 26.4, macOS 26.4, *) {
                if let n = try? await model.tokenCount(for: Prompt(text)) { return n }
            }
            // Fallback estimate: ~1 token per CJK character, ~4 characters per token otherwise.
            let cjk = text.unicodeScalars.filter { $0.value >= 0x2E80 }.count
            return cjk + (text.count - cjk) / 4 + 1
        }
        let systemTokens = await tokens(system)
        var text = prompt
        var guardCount = 0
        while await tokens(text) + systemTokens > budget, text.count > 200, guardCount < 12 {
            text = "…" + String(text.suffix(Int(Double(text.count) * 0.75)))
            guardCount += 1
        }
        return text
    }

    @available(iOS 26.0, macOS 26.0, *)
    private static func mapped(_ error: Error) -> Error {
        let lang = L10n.current
        if let generation = error as? LanguageModelSession.GenerationError {
            switch generation {
            case .exceededContextWindowSize:
                return Failure(trf("内容太长，超出了 {0} 的处理范围。请缩短后再试。", en: "This is too long for {0}. Try a shorter selection.", name(in: lang), in: lang))
            case .guardrailViolation, .refusal:
                return Failure(trf("{0} 拒绝处理这段内容，可改用其他 AI 模型。", en: "{0} declined this content. Try another AI model.", name(in: lang), in: lang))
            case .unsupportedLanguageOrLocale:
                return Failure(trf("{0} 不支持这种语言。", en: "{0} doesn't support this language.", name(in: lang), in: lang))
            case .assetsUnavailable:
                return Failure(Status.modelNotReady.message(in: lang))
            default:
                return error
            }
        }
        return error
    }
    #endif

    /// English language name for prompts ("Simplified Chinese", "Japanese" …).
    static func languageName(_ code: String) -> String {
        let en = Locale(identifier: "en")
        if code.hasPrefix("zh") {
            let hant = code.contains("Hant") || code.hasSuffix("TW") || code.hasSuffix("HK") || code.hasSuffix("MO")
            return hant ? "Traditional Chinese" : "Simplified Chinese"
        }
        return en.localizedString(forIdentifier: code) ?? code
    }
}

extension AITranslationBackend {
    /// Backends to offer in pickers: Apple's on-device model only where Apple Intelligence is available.
    public static var selectableCases: [AITranslationBackend] {
        displayOrder.filter { $0 != .appleIntelligence || AppleIntelligenceEngine.isAvailable }
    }

    /// Apple Intelligence first, then local AI, then online / LAN AI.
    public static var displayOrder: [AITranslationBackend] {
        [.appleIntelligence, .localHyMT, .openAICompatible]
    }
}

#if DEBUG
extension AppleIntelligenceEngine {
    /// `--debug-apple-ai-probe`: availability, variant, languages, plus one translation and one summary with timings.
    public static func debugProbe(imageData: Data? = nil) async {
        print("AIPROBE status=\(status)")
        #if canImport(FoundationModels)
        if #available(iOS 27.0, macOS 27.0, *), isAvailable {
            let m = SystemLanguageModel.default
            print("AIPROBE variant=\(m.variant.displayName) context=\(m.contextSize)")
        }
        #endif
        print("AIPROBE languages=\(supportedLanguageCodes.sorted().joined(separator: ","))")
        guard isAvailable else { return }
        let samples: [(String, String)] = [
            ("Good morning everyone — let's lock the European flagship launch across Paris and Milan for November 18.", "zh-Hans"),
            ("我们已禁止常规教育暴力，并加强了针对性暴力的法律。", "en"),
            ("Les vitrines du Marais ont passé le contrôle et arrivent mardi matin.", "ja"),
        ]
        for (text, target) in samples {
            let t0 = Date()
            do {
                let out = try await translate(text, sourceHint: "auto", target: target)
                print("AIPROBE translate[\(target)] \(String(format: "%.2f", Date().timeIntervalSince(t0)))s: \(out)")
            } catch { print("AIPROBE translate[\(target)] error: \(error)") }
        }
        let transcript = """
        Good morning everyone — let's lock the European flagship launch across Paris and Milan for November 18.
        Display fixtures for our Le Marais pop-up cleared warehouse inspection overnight and arrive Tuesday morning.
        Lucas is reviewing final FSC-certified acoustic packaging proofs and will circulate samples by Friday noon.
        PR confirmed 42 Tier-1 design and tech editors for Thursday's private showroom acoustic preview.
        Please hold Q4 European pop-up fabrication strictly inside the €180,000 approved cap.
        For Milan deliveries, reserve a 48-hour customs clearance buffer ahead of retail staging.
        """
        var settings = Settings()
        settings.uiLanguage = .zh
        let lines = transcript.split(separator: "\n").enumerated().map { Line(time: Double($0.offset) * 20, text: String($0.element)) }
        let built = AssistantPrompt.build(action: .summarize, userQuestion: "", lines: lines, translations: [],
                                          priorReplies: [], settings: settings)
        let userPrompt = built.messages.map { $0.isAssistant ? "Assistant:\n\($0.text)" : $0.text }.joined(separator: "\n\n")
        let t0 = Date()
        var first: TimeInterval?
        do {
            let out = try await generate(systemPrompt: built.system, userPrompt: userPrompt, maxTokens: 700) { _ in
                if first == nil { first = Date().timeIntervalSince(t0) }
            }
            print("AIPROBE summary first-token=\(String(format: "%.2f", first ?? -1))s total=\(String(format: "%.2f", Date().timeIntervalSince(t0)))s:\n\(out)")
        } catch { print("AIPROBE summary error: \(error)") }
        print("AIPROBE supportsImages=\(supportsImages) status=\(status)")
        if let imageData, supportsImages {
            let t1 = Date()
            do {
                let out = try await generate(systemPrompt: "You read photos and answer briefly in Simplified Chinese.",
                                             userPrompt: "这张菜单上有哪些菜？翻译成中文并算出总价。", imageData: imageData, maxTokens: 300) { _ in }
                print("AIPROBE image \(String(format: "%.2f", Date().timeIntervalSince(t1)))s:\n\(out)")
            } catch { print("AIPROBE image error: \(error)") }
        }
        print("AIPROBE done")
    }
}
#endif
