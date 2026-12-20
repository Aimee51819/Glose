import Foundation

public struct Failure: LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var baseLanguage: String {
        let lower = lowercased()
        if let idx = lower.firstIndex(where: { $0 == "-" || $0 == "_" }) {
            return String(lower[..<idx])
        }
        return lower
    }
}

public func clockText(_ seconds: Double) -> String {
    let n = max(0, Int(seconds))
    let h = n / 3600
    let m = (n % 3600) / 60
    let s = n % 60
    if h > 0 {
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
    return String(format: "%02d:%02d", m, s)
}

public func wallClockText(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "HH:mm:ss"
    return f.string(from: date)
}

public func srtTimestamp(_ seconds: Double) -> String {
    let clamped = max(0, seconds)
    let totalMs = Int((clamped * 1000).rounded())
    let h = totalMs / 3_600_000
    let m = (totalMs % 3_600_000) / 60_000
    let s = (totalMs % 60_000) / 1000
    let ms = totalMs % 1000
    return String(format: "%02d:%02d:%02d,%03d", h, m, s, ms)
}

public enum LiveViewMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case captions
    case translate

    public var id: String { rawValue }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .captions: return tr("字幕", en: "Captions", fr: "Sous-titres", es: "Subtítulos", in: lang)
        case .translate: return tr("翻译", en: "Translate", fr: "Traduire", es: "Traducir", in: lang)
        }
    }

    public var symbolName: String {
        switch self {
        case .captions: return "captions.bubble"
        case .translate: return "translate"
        }
    }
}

public enum ASREngine: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Tolerant decoding: an engine a later or earlier build removed (e.g. the experimental "cohere2BCoreML")
    /// must not make the whole Settings or a saved Record undecodable.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if let engine = ASREngine(rawValue: raw) {
            self = engine
        } else {
            self = raw.lowercased().hasPrefix("cohere") ? .cohereNano : .apple
        }
    }

    case apple
    case nemotron
    case cohereNano
    /// Experiments (Cohere 2B on the GPU): MLX 6-bit and GGUF Q6_K.
    case cohere2BMLX
    case cohere2BGGUF

    public var id: String { rawValue }

    // Titles, intros, system load and capabilities come from the model's spec sheet (ModelSpecs/<model>.json).
    public func title(in lang: AppLanguage) -> String { spec.title.localized(lang) }

    /// Row title in Settings → Local Models (model + runtime).
    public var settingsTitle: String { spec.settingsName ?? spec.title.en }

    public func subtitle(in lang: AppLanguage) -> String {
        if let note = restrictionNote(in: lang) { return introduction(in: lang) + note }
        return introduction(in: lang)
    }

    /// What the model is for (onboarding, Settings, pickers).
    public func introduction(in lang: AppLanguage) -> String { spec.intro?.localized(lang) ?? "" }

    /// What running the model rules out (GPU models: local AI translation / Q&A), in deep red.
    public func restrictionNote(in lang: AppLanguage) -> String? { spec.restriction?.localized(lang) }
}

/// A live speech choice in the pickers: one engine, or hybrid mode (Apple Speech live, each finished sentence
/// re-transcribed by a whole-utterance model).
public enum LiveSpeechChoice: Hashable, Identifiable, Sendable {
    case engine(ASREngine)
    case hybrid(ASREngine)

    public var id: String {
        switch self {
        case .engine(let engine): return engine.rawValue
        case .hybrid(let refiner): return "hybrid." + refiner.rawValue
        }
    }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .engine(let engine): return engine.title(in: lang)
        case .hybrid(let refiner):
            return trf("复合模式 · Apple + {0}", en: "Hybrid · Apple + {0}", refiner.title(in: lang), in: lang)
        }
    }
}

public enum AudioInputSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case microphone
    case systemAudio

    public var id: String { rawValue }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .microphone: return tr("麦克风", en: "Microphone", fr: "Microphone", es: "Micrófono", in: lang)
        case .systemAudio: return tr("系统声音", en: "System Audio", fr: "Audio système", es: "Audio del sistema", in: lang)
        }
    }

    public var symbolName: String {
        switch self {
        case .microphone: return "mic.fill"
        case .systemAudio: return "speaker.wave.2.fill"
        }
    }
}

public enum LocalAIModelID: String, Codable, CaseIterable, Identifiable, Sendable {
    case hyMT3 = "hy-mt3-1.8b-q4"
    case qwen35_2b = "qwen3.5-2b-q4"
    case qwen35_08b = "qwen3.5-0.8b-q4"

    public var id: String { rawValue }

    // From the model's spec sheet (ModelSpecs/<model>.json).
    public var displayName: String { spec.title.en }

    public var approxSizeLabel: String { spec.download?.sizeLabel ?? "" }

    /// True if this local model natively supports multimodal vision input (via companion mmproj encoder).
    public var supportsVision: Bool { spec.llm?.vision ?? false }

    public func subtitle(in lang: AppLanguage) -> String { spec.intro?.localized(lang) ?? "" }

    /// Requires >= 8 GB RAM advisory on heavy models; 0.8B is lightweight enough for smaller devices.
    public var recommends8GBRAM: Bool { spec.llm?.recommends8GBRAM ?? false }
}

public enum AITranslationBackend: String, Codable, CaseIterable, Identifiable, Sendable {
    case localHyMT
    case appleIntelligence
    case openAICompatible

    public var id: String { rawValue }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .localHyMT: return tr("本地 AI", en: "Local AI", fr: "IA locale", es: "IA local", in: lang)
        case .appleIntelligence: return AppleIntelligenceEngine.name(in: lang)
        case .openAICompatible: return tr("在线 / 局域网 AI", en: "Online / LAN AI", fr: "IA en ligne / LAN", es: "IA en línea / LAN", in: lang)
        }
    }

    public func shortTitle(in lang: AppLanguage) -> String {
        switch self {
        case .localHyMT: return tr("本地 AI", en: "Local AI", fr: "IA locale", es: "IA local", in: lang)
        case .appleIntelligence: return AppleIntelligenceEngine.name(in: lang)
        case .openAICompatible: return tr("在线 AI", en: "Online AI", fr: "IA en ligne", es: "IA en línea", in: lang)
        }
    }
}

extension AITranslationBackend {
    /// The live translator engine this AI backend runs on.
    public var engine: TranslatorEngine {
        switch self {
        case .localHyMT: return .hyMT
        case .appleIntelligence: return .appleIntelligence
        case .openAICompatible: return .openAICompatible
        }
    }
}

public enum TranslatorCategory: String, CaseIterable, Identifiable, Sendable {
    case off
    case apple
    case ai

    public var id: String { rawValue }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .off: return tr("仅转录", en: "Off", fr: "Désactivée", es: "Desactivada", in: lang)
        case .apple: return tr("Apple 翻译", en: "Apple Translate", fr: "Apple Traduire", es: "Apple Traducir", in: lang)
        case .ai: return tr("AI 翻译", en: "AI Translate", fr: "Traduction IA", es: "Traducción IA", in: lang)
        }
    }
}

public enum TranslatorEngine: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case apple
    case hyMT
    case appleIntelligence
    case openAICompatible

    public var id: String { rawValue }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .off: return tr("仅转录", en: "Off", fr: "Désactivée", es: "Desactivada", in: lang)
        case .apple: return tr("Apple 翻译", en: "Apple Translate", fr: "Apple Traduire", es: "Apple Traducir", in: lang)
        case .hyMT: return tr("AI 翻译 · 本地", en: "AI Translate · Local", fr: "IA · Locale", es: "IA · Local", in: lang)
        case .appleIntelligence: return trf("AI 翻译 · {0}", en: "AI Translate · {0}", AppleIntelligenceEngine.name(in: lang), in: lang)
        case .openAICompatible: return tr("AI 翻译 · 在线", en: "AI Translate · Online", fr: "IA · En ligne", es: "IA · En línea", in: lang)
        }
    }

    public func subtitle(in lang: AppLanguage) -> String {
        switch self {
        case .off:
            return tr("仅录制与转录，不运行翻译引擎", en: "Transcribe only without translation", in: lang)
        case .apple:
            return tr("系统离线翻译，零 GPU 占用与极低内存", en: "System offline packs with near-zero RAM", in: lang)
        case .hyMT:
            return modelText("translator.hymt.subtitle", zh: "本地 AI 模型高精度翻译（Hy-MT3 1.8B，Metal GPU）", en: "Local AI high-accuracy translation (Hy-MT3 1.8B, Metal GPU)", in: lang)
        case .appleIntelligence:
            return trf("系统自带的 {0}，无需下载，支持语言较少", en: "Built-in {0} — no download, fewer languages", AppleIntelligenceEngine.name(in: lang), in: lang)
        case .openAICompatible:
            return tr("调用云端或局域网 AI 供应商进行翻译（共享 API Key，零手机显存占用）", en: "Use cloud or LAN AI providers for translation (shared API keys, 0 MB local GPU RAM)", in: lang)
        }
    }
}

// MARK: - Unified Multi-Provider AI Architecture (Q&A + Online AI Translation)

public enum LLMProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case openai = "OpenAI"
    case anthropic = "Anthropic"
    case gemini = "Gemini"
    case deepseek = "DeepSeek"
    case groq = "Groq"
    case openrouter = "OpenRouter"
    case ollama = "Ollama"
    case customOpenAI = "CustomOpenAI"

    public var id: String { rawValue }

    /// Providers offered for new models. In mainland China (device region CN) only those reachable there:
    /// DeepSeek, Ollama and custom OpenAI-compatible endpoints.
    public static var availableCases: [LLMProvider] {
        ModelDownloadEndpoint.isMainlandChinaRegion ? [.deepseek, .ollama, .customOpenAI] : allCases
    }

    /// Default provider for a new cloud model.
    public static var defaultCloudProvider: LLMProvider {
        ModelDownloadEndpoint.isMainlandChinaRegion ? .deepseek : .openai
    }

    /// Keychain account identifier shared between AI Q&A and AI Online Translation.
    public var keychainAccount: String { rawValue }

    public func displayName(in lang: AppLanguage) -> String {
        switch self {
        case .openai: return "OpenAI"
        case .anthropic: return "Anthropic (Claude)"
        case .gemini: return "Google Gemini"
        case .deepseek: return "DeepSeek"
        case .groq: return "Groq"
        case .openrouter: return "OpenRouter"
        case .ollama: return "Ollama"
        case .customOpenAI: return tr("自定义 OpenAI 兼容", en: "Custom OpenAI-Compatible", in: lang)
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .openai: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta"
        case .deepseek: return "https://api.deepseek.com/v1"
        case .groq: return "https://api.groq.com/openai/v1"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .ollama: return "http://127.0.0.1:11434"
        case .customOpenAI: return "https://api.openai.com/v1"
        }
    }

    /// Zero hardcoded preset models: user enters a model ID or taps Fetch to query live models.
    public var defaultModel: String { "" }

    public var suggestedModels: [String] { [] }

    public var requiresAPIKey: Bool {
        switch self {
        case .ollama, .customOpenAI: return false
        default: return true
        }
    }

    public var supportsCustomBaseURL: Bool {
        switch self {
        case .openai, .ollama, .customOpenAI, .anthropic, .openrouter, .deepseek, .groq, .gemini:
            return true
        }
    }

    public var showsBaseURLByDefault: Bool {
        self == .ollama || self == .customOpenAI
    }

    public var keyPlaceholder: String {
        switch self {
        case .openai, .customOpenAI: return "sk-..."
        case .anthropic: return "sk-ant-..."
        case .gemini: return "AIza..."
        case .deepseek: return "sk-..."
        case .groq: return "gsk_..."
        case .openrouter: return "sk-or-v1-..."
        case .ollama: return "Optional"
        }
    }
}

/// Accurate vision-capability detection for both local models and cloud/LAN LLM providers.
public enum LLMModelCapabilities {
    public static func supportsVision(provider: LLMProvider, model: String) -> Bool {
        let m = model.clean.lowercased()
        guard !m.isEmpty else { return false }

        // Never treat embedding/TTS/whisper/moderation models as vision chat models.
        if m.contains("embed") || m.contains("whisper") || m.contains("tts") || m.contains("moderation") {
            return false
        }

        switch provider {
        case .gemini:
            // All Gemini 1.5 / 2.0 / 2.5 / 3 chat models are natively multimodal vision models.
            return m.contains("gemini") && !m.contains("aqa")
        case .anthropic:
            // Claude 3 / 3.5 / 3.7 / 4 (Opus, Sonnet, Haiku) all support image vision inputs.
            return m.contains("claude-3") || m.contains("claude-4")
                || m.contains("claude-sonnet-4") || m.contains("claude-opus-4") || m.contains("claude-haiku-4")
        case .openai:
            if m.hasPrefix("o1-mini") || m.hasPrefix("o1-preview") || m.hasPrefix("o3-mini") {
                return false
            }
            return m.contains("gpt-4o") || m.contains("gpt-4.1") || m.contains("gpt-4.5")
                || m.contains("gpt-5") || m.contains("gpt-4-turbo") || m.contains("gpt-4-vision")
                || m.contains("chatgpt-4o") || m == "o1" || m.hasPrefix("o1-")
                || m == "o3" || m.hasPrefix("o3-") || m == "o4" || m.hasPrefix("o4-")
                || m.contains("vision")
        case .deepseek:
            // DeepSeek V3 / R1 API endpoints are text-only; only explicit VL/Janus endpoints support images.
            return m.contains("-vl") || m.contains("vl2") || m.contains("janus") || m.contains("vision")
        case .groq:
            return m.contains("llama-4") || m.contains("scout") || m.contains("maverick") || m.contains("vision")
        case .openrouter, .ollama, .customOpenAI:
            let visionMarkers = [
                "gpt-4o", "gpt-4.1", "gpt-4.5", "gpt-5", "gpt-4-turbo", "chatgpt-4o",
                "claude-3", "claude-4", "claude-sonnet-4", "claude-opus-4", "claude-haiku-4",
                "gemini", "qwen3.5", "qwen3-vl", "qwen2.5vl", "qwen2.5-vl", "qwen2-vl", "qwen-vl",
                "llava", "gemma3", "gemma-3", "llama-4", "llama4", "llama3.2-vision", "llama-3.2-vision",
                "pixtral", "mistral-small-3.1", "mistral-medium-3", "minicpm-v", "moondream",
                "internvl", "glm-4v", "glm-4.1v", "glm-4.5v", "kimi-vl", "phi-3.5-vision", "phi-4-multimodal",
                "vision", "-vl",
            ]
            if m.contains("o1-mini") || m.contains("o3-mini") { return false }
            return visionMarkers.contains(where: { m.contains($0) })
        }
    }
}

public enum LLMThinkingLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case low
    case medium
    case high

    public var id: String { rawValue }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .off: return tr("关闭", en: "Off", in: lang)
        case .low: return tr("轻度", en: "Low", in: lang)
        case .medium: return tr("适中", en: "Medium", in: lang)
        case .high: return tr("深度", en: "High", in: lang)
        }
    }

    public var anthropicBudgetTokens: Int {
        switch self {
        case .off: return 0
        case .low: return 1024
        case .medium: return 4096
        case .high: return 10240
        }
    }

    public var geminiBudgetTokens: Int {
        switch self {
        case .off: return 0
        case .low: return 1024
        case .medium: return 4096
        case .high: return 8192
        }
    }
}

public struct LLMAdvancedParams: Codable, Equatable, Hashable, Sendable {
    public var topP: Double?
    public var frequencyPenalty: Double?
    public var presencePenalty: Double?
    public var timeoutSeconds: Int
    public var customHeadersJSON: String
    public var extraBodyJSON: String

    public init(
        topP: Double? = nil,
        frequencyPenalty: Double? = nil,
        presencePenalty: Double? = nil,
        timeoutSeconds: Int = 60,
        customHeadersJSON: String = "",
        extraBodyJSON: String = ""
    ) {
        self.topP = topP
        self.frequencyPenalty = frequencyPenalty
        self.presencePenalty = presencePenalty
        self.timeoutSeconds = timeoutSeconds
        self.customHeadersJSON = customHeadersJSON
        self.extraBodyJSON = extraBodyJSON
    }

    public func parseCustomHeaders() throws -> [String: String] {
        let trimmed = customHeadersJSON.clean
        guard !trimmed.isEmpty else { return [:] }
        guard let data = trimmed.data(using: .utf8),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw Failure("Custom Headers JSON must be a valid JSON object (e.g. {\"X-Custom\": \"value\"}).")
        }
        var out = [String: String]()
        for (k, v) in obj {
            out[k] = "\(v)"
        }
        return out
    }

    public func parseExtraBody() throws -> [String: Any] {
        let trimmed = extraBodyJSON.clean
        guard !trimmed.isEmpty else { return [:] }
        guard let data = trimmed.data(using: .utf8),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw Failure("Extra Body JSON must be a valid JSON object (e.g. {\"seed\": 42}).")
        }
        return obj
    }
}

public struct TokenUsage: Codable, Equatable, Hashable, Sendable {
    public var promptTokens: Int
    public var completionTokens: Int
    public var totalTokens: Int
    public var estimated: Bool

    public init(promptTokens: Int, completionTokens: Int, totalTokens: Int? = nil, estimated: Bool = false) {
        self.promptTokens = max(0, promptTokens)
        self.completionTokens = max(0, completionTokens)
        self.totalTokens = max(0, totalTokens ?? (promptTokens + completionTokens))
        self.estimated = estimated
    }

    public var compactLabel: String {
        let prefix = estimated ? "~" : ""
        return "\(prefix)↑\(promptTokens) ↓\(completionTokens) · \(totalTokens) tok"
    }
}

/// Verified single-select LLM Q&A model profile (no priority list; starts empty until verified & added).
public struct LLMProfile: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var provider: LLMProvider
    public var baseURL: String
    public var model: String
    public var thinkingLevel: LLMThinkingLevel
    public var showTokenUsage: Bool
    public var maxTokens: Int
    public var temperature: Double
    public var advanced: LLMAdvancedParams
    public var isVerified: Bool

    public init(
        id: UUID = UUID(),
        name: String = "",
        provider: LLMProvider = .openai,
        baseURL: String? = nil,
        model: String? = nil,
        thinkingLevel: LLMThinkingLevel = .off,
        showTokenUsage: Bool = true,
        maxTokens: Int = 2048,
        temperature: Double = 0.4,
        advanced: LLMAdvancedParams = LLMAdvancedParams(),
        isVerified: Bool = false
    ) {
        self.id = id
        self.name = name
        self.provider = provider
        self.baseURL = baseURL ?? provider.defaultBaseURL
        self.model = model ?? provider.defaultModel
        self.thinkingLevel = thinkingLevel
        self.showTokenUsage = showTokenUsage
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.advanced = advanced
        self.isVerified = isVerified
    }

    public var effectiveBaseURL: String {
        let trimmed = baseURL.clean
        return trimmed.isEmpty ? provider.defaultBaseURL : trimmed
    }

    public var displayLabel: String {
        let n = name.clean
        return n.isEmpty ? "\(provider.rawValue) · \(model)" : n
    }
}

/// Configuration for Online / LAN AI Translation (supports all 8 providers, shares API keys per provider, fixed prompt!).
public struct OnlineTranslatorConfig: Codable, Equatable, Hashable, Sendable {
    public var provider: LLMProvider
    public var baseURL: String
    public var model: String
    public var temperature: Double
    public var advanced: LLMAdvancedParams
    public var isVerified: Bool

    public init(
        provider: LLMProvider = .ollama,
        baseURL: String? = nil,
        model: String = "",
        temperature: Double = 0.2,
        advanced: LLMAdvancedParams = LLMAdvancedParams(),
        isVerified: Bool = false
    ) {
        self.provider = provider
        self.baseURL = baseURL ?? provider.defaultBaseURL
        self.model = model
        self.temperature = temperature
        self.advanced = advanced
        self.isVerified = isVerified
    }

    public var effectiveBaseURL: String {
        let trimmed = baseURL.clean
        return trimmed.isEmpty ? provider.defaultBaseURL : trimmed
    }
}

/// Customizable AI Assistant quick prompt chip.
public struct QuickPrompt: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var symbolName: String
    public var instruction: String
    public var isSummary: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        symbolName: String = "sparkles",
        instruction: String,
        isSummary: Bool = false
    ) {
        self.id = id
        self.title = title
        self.symbolName = symbolName
        self.instruction = instruction
        self.isSummary = isSummary
    }

    public static func defaultPrompts(in lang: AppLanguage) -> [QuickPrompt] {
        [
            QuickPrompt(
                title: tr("总结要点", en: "Key Points", in: lang),
                symbolName: "text.badge.checkmark",
                instruction: tr(
                    "简明总结当前对话的核心要点与结论（分条列出）。",
                    en: "Concisely summarize the key points and conclusions of the conversation so far using bullet points.",
                    in: lang
                ),
                isSummary: true
            ),
            QuickPrompt(
                title: tr("怎么回复", en: "Suggest Reply", in: lang),
                symbolName: "bubble.left.and.text.bubble.right",
                instruction: tr(
                    "结合最近一段对话，给出 2-3 条自然得体、可直接说出口的回复建议。",
                    en: "Based on the latest part of the conversation, suggest 2-3 natural, ready-to-speak replies.",
                    in: lang
                )
            ),
            QuickPrompt(
                title: tr("解释概念", en: "Explain", in: lang),
                symbolName: "lightbulb",
                instruction: tr(
                    "通俗解释最近提到的专业术语、概念或背景逻辑。",
                    en: "Clearly explain the technical terms, concepts, or reasoning mentioned most recently.",
                    in: lang
                )
            ),
            QuickPrompt(
                title: tr("行动项", en: "Action Items", in: lang),
                symbolName: "checklist",
                instruction: tr(
                    "提取对话中提到的待办事项、负责人与时间节点。",
                    en: "Extract action items, owners, and deadlines mentioned in the conversation.",
                    in: lang
                )
            ),
        ]
    }
}

/// Legacy compatibility enum kept for quick actions / tests.
public enum QuickAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case summarize
    case reply
    case explain
    case actionItems
    case custom

    public var id: String { rawValue }
    public static let chips: [QuickAction] = [.summarize, .reply, .explain, .actionItems]

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .summarize: return tr("总结要点", en: "Key Points", in: lang)
        case .reply: return tr("怎么回复", en: "Suggest Reply", in: lang)
        case .explain: return tr("解释概念", en: "Explain", in: lang)
        case .actionItems: return tr("行动项", en: "Action Items", in: lang)
        case .custom: return tr("提问", en: "Ask", in: lang)
        }
    }

    public var symbolName: String {
        switch self {
        case .summarize: return "text.badge.checkmark"
        case .reply: return "bubble.left.and.text.bubble.right"
        case .explain: return "lightbulb"
        case .actionItems: return "checklist"
        case .custom: return "sparkles"
        }
    }

    public func instruction(in lang: AppLanguage, targetLanguage: String) -> String {
        switch self {
        case .summarize:
            return tr("用\(targetLanguage)简明总结当前对话的核心要点与结论（分条列出）。", en: "Concisely summarize the key points and conclusions in \(targetLanguage) using bullet points.", in: lang)
        case .reply:
            return tr("结合最近一段对话，用\(targetLanguage)给出 2-3 条自然得体、可直接说出口的回复建议。", en: "Suggest 2-3 natural, ready-to-speak replies in \(targetLanguage).", in: lang)
        case .explain:
            return tr("用\(targetLanguage)通俗解释最近提到的专业术语、概念或背景逻辑。", en: "Clearly explain the technical terms or concepts mentioned recently in \(targetLanguage).", in: lang)
        case .actionItems:
            return tr("用\(targetLanguage)提取对话中提到的待办事项、负责人与时间节点。", en: "Extract action items, owners, and deadlines in \(targetLanguage).", in: lang)
        case .custom:
            return tr("结合完整转录上下文，用\(targetLanguage)准确回答用户的问题。", en: "Answer the user's question accurately in \(targetLanguage) using the full transcript context.", in: lang)
        }
    }
}

public struct AppleTranslationMissingPack: Equatable, Sendable {
    public let sourceCode: String
    public let targetCode: String
    public let message: String

    public init(sourceCode: String, targetCode: String, message: String) {
        self.sourceCode = sourceCode
        self.targetCode = targetCode
        self.message = message
    }
}

/// Kept for existing call sites: Nemotron uses the shared model-load state.
public typealias NemotronLoadState = ModelLoadState

public enum RecordOrigin: String, Codable, Sendable {
    case live
    case imported
}

public struct Record: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var start: Date
    public var end: Date?
    public var duration: Double
    public var origin: RecordOrigin
    public var audioSource: AudioInputSource
    public var directory: String
    public var asrEngine: ASREngine
    public var translatorEngine: TranslatorEngine
    public var targetLanguage: String
    public var summary: String
    public var isFlagged: Bool
    public var hasAudio: Bool

    public init(
        id: UUID = UUID(),
        title: String = "",
        start: Date = Date(),
        end: Date? = nil,
        duration: Double = 0,
        origin: RecordOrigin = .live,
        audioSource: AudioInputSource = .microphone,
        directory: String? = nil,
        asrEngine: ASREngine = .apple,
        translatorEngine: TranslatorEngine = .apple,
        targetLanguage: String = "zh-Hans",
        summary: String = "",
        isFlagged: Bool = false,
        hasAudio: Bool = true
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.duration = duration
        self.origin = origin
        self.audioSource = audioSource
        self.directory = directory ?? Self.makeFolderName(start, id: id)
        self.asrEngine = asrEngine
        self.translatorEngine = translatorEngine
        self.targetLanguage = targetLanguage
        self.summary = summary
        self.isFlagged = isFlagged
        self.hasAudio = hasAudio
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decodeIfPresent(Date.self, forKey: .end)
        duration = try c.decodeIfPresent(Double.self, forKey: .duration) ?? 0
        origin = try c.decodeIfPresent(RecordOrigin.self, forKey: .origin) ?? .live
        audioSource = try c.decodeIfPresent(AudioInputSource.self, forKey: .audioSource) ?? .microphone
        directory = try c.decodeIfPresent(String.self, forKey: .directory) ?? Self.makeFolderName(start, id: id)
        asrEngine = try c.decodeIfPresent(ASREngine.self, forKey: .asrEngine) ?? .apple
        translatorEngine = try c.decodeIfPresent(TranslatorEngine.self, forKey: .translatorEngine) ?? .off
        targetLanguage = try c.decodeIfPresent(String.self, forKey: .targetLanguage) ?? "zh-Hans"
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        isFlagged = try c.decodeIfPresent(Bool.self, forKey: .isFlagged) ?? false
        hasAudio = try c.decodeIfPresent(Bool.self, forKey: .hasAudio) ?? true
    }

    public var displayTitle: String {
        let trimmed = title.clean
        if !trimmed.isEmpty { return trimmed }
        return Self.dateLabel(start)
    }

    public static func makeFolderName(_ date: Date, id: UUID) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return "\(f.string(from: date))_\(id.uuidString.prefix(6))"
    }

    public static func dateLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }
}

public struct Line: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var time: Double
    public var text: String
    public var partial: Bool
    public var createdAt: Date?

    public init(id: UUID = UUID(), time: Double, text: String, partial: Bool = false, createdAt: Date? = nil) {
        self.id = id
        self.time = time
        self.text = text
        self.partial = partial
        self.createdAt = createdAt
    }
}

public func ordered(_ lines: [Line]) -> [Line] {
    // Ties keep their saved (spoken) order: sentences split from one segment share its timestamp.
    lines.enumerated().sorted {
        if $0.element.time != $1.element.time { return $0.element.time < $1.element.time }
        return $0.offset < $1.offset
    }.map(\.element)
}

/// Several rows can share one timestamp: a long recognized segment is split into sentences for
/// translation, and every sentence keeps the segment's start time. For playback sync (highlight,
/// tap-to-seek, SRT) spread each tied run across the gap up to the next distinct timestamp, or up to
/// `totalDuration` for the last run, in proportion to text length. Ids and texts are unchanged.
public func spreadTiedTimes(_ lines: [Line], totalDuration: Double) -> [Line] {
    var out = ordered(lines)
    var i = 0
    while i < out.count {
        var j = i + 1
        // Rows within half a second of the run's first row belong to the same segment.
        while j < out.count && out[j].time - out[i].time < 0.5 { j += 1 }
        if j - i > 1 {
            let start = out[i].time
            var end = j < out.count ? out[j].time : totalDuration
            if end <= start { end = start + 3.0 * Double(j - i) }
            let weights = out[i..<j].map { Double(max(1, $0.text.count)) }
            let total = weights.reduce(0, +)
            var cumulative = 0.0
            for k in i..<j {
                out[k].time = start + (end - start) * cumulative / total
                cumulative += weights[k - i]
            }
        }
        i = j
    }
    return out
}

public struct Reply: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var question: String
    public var answer: String
    public var model: String
    public var createdAt: Date
    public var isSummary: Bool
    public var usage: TokenUsage?
    public var hasImageAttachment: Bool

    public init(
        id: UUID = UUID(),
        question: String,
        answer: String,
        model: String,
        createdAt: Date = Date(),
        isSummary: Bool = false,
        usage: TokenUsage? = nil,
        hasImageAttachment: Bool = false
    ) {
        self.id = id
        self.question = question
        self.answer = answer
        self.model = model
        self.createdAt = createdAt
        self.isSummary = isSummary
        self.usage = usage
        self.hasImageAttachment = hasImageAttachment
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        question = try c.decode(String.self, forKey: .question)
        answer = try c.decode(String.self, forKey: .answer)
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? ""
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        isSummary = try c.decodeIfPresent(Bool.self, forKey: .isSummary) ?? false
        usage = try c.decodeIfPresent(TokenUsage.self, forKey: .usage)
        hasImageAttachment = try c.decodeIfPresent(Bool.self, forKey: .hasImageAttachment) ?? false
    }
}

public struct TextTranslationEntry: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var sourceText: String
    public var translatedText: String
    public var targetLanguage: String
    public var engine: TranslatorEngine
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        sourceText: String,
        translatedText: String,
        targetLanguage: String,
        engine: TranslatorEngine,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.targetLanguage = targetLanguage
        self.engine = engine
        self.createdAt = createdAt
    }
}

public enum LanguageCatalog {
    public static let speechLocales: [(code: String, zh: String, en: String)] = [
        ("auto", "自动识别", "Auto Detect"),
        ("en-US", "英语（美国）", "English (US)"),
        ("en-GB", "英语（英国）", "English (UK)"),
        ("fr-FR", "法语（法国）", "French (France)"),
        ("zh-CN", "中文（普通话）", "Chinese (Mandarin)"),
        ("es-ES", "西班牙语", "Spanish"),
        ("de-DE", "德语", "German"),
        ("ja-JP", "日语", "Japanese"),
        ("ko-KR", "韩语", "Korean"),
        ("it-IT", "意大利语", "Italian"),
        ("pt-BR", "葡萄牙语", "Portuguese"),
    ]

    public static let targetLanguages: [(code: String, zh: String, en: String)] = [
        ("zh-Hans", "简体中文", "Chinese (Simplified)"),
        ("zh-Hant", "繁体中文", "Chinese (Traditional)"),
        ("en", "英语", "English"),
        ("fr", "法语", "French"),
        ("ja", "日语", "Japanese"),
        ("ko", "韩语", "Korean"),
        ("es", "西班牙语", "Spanish"),
        ("de", "德语", "German"),
        ("it", "意大利语", "Italian"),
        ("pt", "葡萄牙语", "Portuguese"),
        ("ru", "俄语", "Russian"),
        ("ar", "阿拉伯语", "Arabic"),
    ]

    public static func looksLikeLanguageCode(_ code: String) -> Bool {
        let trimmed = code.clean
        guard (2...12).contains(trimmed.count) else { return false }
        let parts = trimmed.split(whereSeparator: { $0 == "-" || $0 == "_" })
        guard let first = parts.first, (2...3).contains(first.count),
              first.allSatisfy({ $0.isASCII && $0.isLetter })
        else { return false }
        return parts.dropFirst().allSatisfy { part in
            (2...4).contains(part.count) && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
        }
    }

    public static func targetTitle(_ code: String, in lang: AppLanguage) -> String {
        if lang.resolved == .zh, let item = targetLanguages.first(where: { $0.code == code }) {
            return item.zh
        }
        if looksLikeLanguageCode(code),
           let localized = Locale(identifier: lang.localeIdentifier).localizedString(forIdentifier: code) {
            return localized.prefix(1).uppercased() + localized.dropFirst()
        }
        if let item = targetLanguages.first(where: { $0.code == code }) {
            return item.en
        }
        return code
    }

    /// The device's language as a speech locale ("zh-CN"), for engines without language detection.
    public static var deviceSpeechLocale: String {
        let language = Locale.current.language
        guard let code = language.languageCode?.identifier else { return "en-US" }
        if let region = language.region?.identifier { return "\(code)-\(region)" }
        return code
    }

    public static func speechTitle(_ code: String, in lang: AppLanguage) -> String {
        if code == "auto" {
            return tr("自动识别", en: "Auto Detect", in: lang)
        }
        if lang.resolved == .zh, let item = speechLocales.first(where: { $0.code == code }) {
            return item.zh
        }
        if let localized = Locale(identifier: lang.localeIdentifier).localizedString(forIdentifier: code) {
            return localized.prefix(1).uppercased() + localized.dropFirst()
        }
        if let item = speechLocales.first(where: { $0.code == code }) {
            return item.en
        }
        return code
    }
}

/// App-wide color theme. Drives every brand color in the UI and the matching alternate app icon.
public enum AppTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case green
    case blue
    case gold

    public var id: String { rawValue }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .green: return tr("绿色", en: "Green", in: lang)
        case .blue: return tr("蓝色", en: "Blue", in: lang)
        case .gold: return tr("金色", en: "Gold", in: lang)
        }
    }

    /// Alternate app icon name in the asset catalog (nil = primary green icon).
    public var alternateIconName: String? {
        switch self {
        case .green: return nil
        case .blue: return "AppIcon-Blue"
        case .gold: return "AppIcon-Gold"
        }
    }
}

public enum ModelDownloadSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto
    case chinaMirror
    case official

    public var id: String { rawValue }

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .auto: return tr("自动", en: "Auto", fr: "Auto", es: "Automático", in: lang)
        case .chinaMirror: return lang.resolved == .zh ? "中国大陆镜像" : "HF-Mirror"
        case .official: return "Hugging Face"
        }
    }
}

public enum ModelDownloadEndpoint {
    public static let officialBaseURL = "https://huggingface.co"
    public static let chinaMirrorBaseURL = "https://hf-mirror.com"

    public static var isMainlandChinaRegion: Bool {
        Locale.current.region?.identifier.uppercased() == "CN"
    }

    public static func usesChinaMirror(
        for source: ModelDownloadSource,
        isMainlandChina: Bool = isMainlandChinaRegion
    ) -> Bool {
        switch source {
        case .auto: return isMainlandChina
        case .chinaMirror: return true
        case .official: return false
        }
    }

    public static func resolveBaseURL(
        for source: ModelDownloadSource,
        isMainlandChina: Bool = isMainlandChinaRegion
    ) -> String {
        usesChinaMirror(for: source, isMainlandChina: isMainlandChina)
            ? chinaMirrorBaseURL
            : officialBaseURL
    }

    /// Simplified-Chinese UI on a mainland-China region device: the case where Hugging Face is
    /// often unreachable and the reachability probe decides the route.
    public static var prefersChinaRouting: Bool {
        L10n.current.resolved == .zh && isMainlandChinaRegion
    }

    private static let probeLock = NSLock()
    nonisolated(unsafe) private static var cachedProbe: (reachable: Bool, at: Date)?

    /// Quick reachability check of the global internet (x.com). Any HTTP response counts as reachable.
    /// Cached for 10 minutes so repeated downloads don't re-probe.
    public static func globalInternetReachable() async -> Bool {
        probeLock.lock()
        if let cached = cachedProbe, Date().timeIntervalSince(cached.at) < 600 {
            probeLock.unlock()
            return cached.reachable
        }
        probeLock.unlock()
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3
        config.timeoutIntervalForResource = 4
        config.waitsForConnectivity = false
        var request = URLRequest(url: URL(string: "https://x.com")!)
        request.httpMethod = "HEAD"
        let reachable: Bool
        do {
            let (_, response) = try await URLSession(configuration: config).data(for: request)
            reachable = response is HTTPURLResponse
        } catch {
            reachable = false
        }
        probeLock.lock()
        cachedProbe = (reachable, Date())
        probeLock.unlock()
        return reachable
    }

    /// Hosts to try, in order, for a download.
    /// - Auto, zh UI + CN region: x.com unreachable → mirror only; reachable → Hugging Face, then mirror.
    /// - Auto, otherwise: Hugging Face, then mirror as a fallback.
    /// - Manual choices are honored as-is.
    public static func candidateBaseURLs(for source: ModelDownloadSource) async -> [String] {
        switch source {
        case .official: return [officialBaseURL]
        case .chinaMirror: return [chinaMirrorBaseURL]
        case .auto:
            if prefersChinaRouting, !(await globalInternetReachable()) {
                return [chinaMirrorBaseURL]
            }
            return [officialBaseURL, chinaMirrorBaseURL]
        }
    }

    /// True for errors caused by the user pausing/cancelling (never a reason to switch hosts).
    public static func isUserCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        return false
    }

    public static func rewriteHuggingFaceURL(_ original: String, baseURL: String) -> String {
        let cleanBase = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        if original.hasPrefix(officialBaseURL) {
            return cleanBase + String(original.dropFirst(officialBaseURL.count))
        }
        return original
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var uiLanguage: AppLanguage = .system
    public var appTheme: AppTheme = .green
    /// Show the big "Enable Translation / Transcribe Only" switch on the idle Live screen.
    public var showHomeTranslationToggle: Bool = true
    public var modelDownloadSource: ModelDownloadSource = .auto
    public var audioSource: AudioInputSource = .microphone
    public var asrEngine: ASREngine = .apple
    public var translatorEngine: TranslatorEngine = .apple
    public var aiTranslationBackend: AITranslationBackend = .localHyMT
    public var localTranslationModel: LocalAIModelID = .hyMT3
    public var localQAModel: LocalAIModelID = .hyMT3
    public var speechLocale: String = "en-US"
    public var appleSourceLanguage: String = "auto"
    public var targetLanguage: String = "zh-Hans"

    // Unified AI translation latency/stability controls (default: live real-time; optional committed-only mode)
    public var aiTranslateCommittedOnly: Bool = false
    public var showUntranslatedPreviewInTranslation: Bool = true
    public var localTranslationSoftLimit: Int = 100
    public var onlineTranslationSoftLimit: Int = 180
    public var nemotronIdleFinalizeSeconds: Double = 5.0

    // Rich Online / LAN AI Translation config (supports all 8 providers, shared API key, fixed prompt)
    public var onlineTranslator: OnlineTranslatorConfig = OnlineTranslatorConfig()

    // Live UI & Cinema Subtitle Mode
    public var liveViewMode: LiveViewMode = .captions
    public var showOriginalInCaptions: Bool = true
    public var translationLineBreaks: Bool = true
    public var captionsFontSize: Double = 24
    public var assistantFontSize: Double = 16
    public var cinemaFontSize: Double = 36
    public var cinemaDarkTheme: Bool = true
    public var cinemaShowOriginal: Bool = false
    public var cinemaLandscapeOnPhone: Bool = false

    // Recording & Memory Protection
    public var saveLiveHistory: Bool = true
    public var saveLiveAudio: Bool = false
    public var translateOnImport: Bool = false
    public var autoUnloadHyMTInBackground: Bool = true
    public var keepScreenAwakeDuringSession: Bool = true
    public var enableVoiceProcessing: Bool = true

    // Single-Active LLM Assistant Profiles (supports optional local Hy-MT3 1.8B or verified online provider)
    public var replyLanguage: String = ""
    public var useLocalHyMTForQA: Bool = false
    /// AI Q&A / summaries with Apple's built-in on-device model (no download).
    public var useAppleIntelligenceForQA: Bool = false
    /// Whole-utterance ASR (Cohere): Silero voice activity detection for pauses. On by default on iOS
    /// (Meeting Me defaults to off): on iPhone it removed silence hallucinations ("嗯。") and split sentences cleanly.
    public var nonStreamingVAD: Bool = true
    /// Whole-utterance ASR (Cohere): longest segment before it is committed, 5–30 s (default 20).
    public var nonStreamingSegmentSeconds: Int = NonStreamingASR.defaultSeconds
    /// While a GPU speech model (Cohere 2B) is selected, local AI (llama.cpp) translation and Q&A are off.
    /// Advanced setting; on by default (both on the GPU is slow and memory-heavy).
    public var blockLocalAIWithGPUSpeech: Bool = true
    /// Advanced: slow on-device speech re-decoding and pause on-device preview translations as the device
    /// heats up. Off = Meeting Me 3.0 behavior exactly. Never affects online (LAN / cloud) LLM requests.
    public var adaptivePerformance: Bool = false
    /// Advanced: ease off anyway at critical heat (iOS `thermalState == .critical`), even with
    /// `adaptivePerformance` off. On by default.
    public var forceEaseOffWhenCritical: Bool = true
    /// Hybrid mode: Apple Speech transcribes live; each sentence it finishes is re-transcribed once by
    /// `hybridRefiner` (a whole-utterance model, see ModelSpecs `hybridRefiner`) and replaced.
    public var hybridSpeech: Bool = false
    public var hybridRefiner: ASREngine = .cohereNano
    /// Clean transcript (Transcribe 2.0's clean style): fillers, repetitions and false starts are dropped from
    /// what a whole-utterance model writes (hybrid refining, live and file transcription). Off = verbatim.
    public var cleanTranscript: Bool = false
    /// Advanced, for every speech model that runs on the GPU (iOS forbids GPU work in the background): in the
    /// background Apple Speech takes over when its on-device pack is installed. Off, or without the pack,
    /// recognition pauses while recording continues, and the GPU model transcribes the gap on return.
    public var gpuSpeechBackgroundAppleTakeover: Bool = true
    /// Advanced: at critical heat, live recognition switches to Apple Speech and on-device AI translation to
    /// Apple Translate when they're available for the languages (online AI is never touched); restored when
    /// the device cools down.
    public var appleFallbackWhenCritical: Bool = true

    /// Hybrid mode is selected (it runs on Apple Speech).
    public var hybridEnabled: Bool { hybridSpeech && asrEngine == .apple }
    /// The whole-utterance model live transcription uses: the engine itself, or the hybrid refiner.
    public var liveNonStreamingEngine: ASREngine? {
        hybridEnabled ? hybridRefiner : (asrEngine.isNonStreaming ? asrEngine : nil)
    }
    /// A GPU speech model runs during live transcription (as the engine, or as the hybrid refiner).
    public var liveSpeechUsesGPU: Bool { liveNonStreamingEngine?.usesGPU ?? false }
    /// Clean transcript applies: the setting is on and a model with the clean style writes the text.
    public var cleanTranscriptActive: Bool {
        cleanTranscript && (liveNonStreamingEngine?.supportsCleanTranscript ?? false)
    }
    /// Live text is revisable whole-utterance output (held pieces, previews of the open window).
    public var revisableLiveText: Bool { asrEngine.isNonStreaming || hybridEnabled }

    /// The live speech choice of the pickers: an engine, or hybrid mode with its refiner.
    public var liveSpeechChoice: LiveSpeechChoice {
        get { hybridEnabled ? .hybrid(hybridRefiner) : .engine(asrEngine) }
        set {
            switch newValue {
            case .engine(let engine):
                asrEngine = engine
                hybridSpeech = false
            case .hybrid(let refiner):
                asrEngine = .apple
                hybridSpeech = true
                hybridRefiner = refiner
            }
        }
    }

    /// Heat-aware easing is active right now.
    public var easesOffForHeat: Bool {
        (adaptivePerformance && ThermalPolicy.isHot) || (forceEaseOffWhenCritical && ThermalPolicy.isCritical)
    }
    public var llmProfiles: [LLMProfile] = []
    public var activeLLMProfileID: UUID? = nil
    public var customQuickPrompts: [QuickPrompt]? = nil

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case uiLanguage, appTheme, showHomeTranslationToggle, modelDownloadSource, audioSource, asrEngine, translatorEngine, aiTranslationBackend
        case localTranslationModel, localQAModel
        case speechLocale, appleSourceLanguage, targetLanguage
        case aiTranslateCommittedOnly, showUntranslatedPreviewInTranslation, localTranslationSoftLimit, onlineTranslationSoftLimit, nemotronIdleFinalizeSeconds
        case onlineTranslator
        case liveViewMode, showOriginalInCaptions, translationLineBreaks
        case captionsFontSize, assistantFontSize
        case cinemaFontSize, cinemaDarkTheme, cinemaShowOriginal, cinemaLandscapeOnPhone
        case saveLiveHistory, saveLiveAudio, translateOnImport
        case autoUnloadHyMTInBackground, keepScreenAwakeDuringSession, enableVoiceProcessing
        case replyLanguage, useLocalHyMTForQA, useAppleIntelligenceForQA, nonStreamingVAD, nonStreamingSegmentSeconds, blockLocalAIWithGPUSpeech, adaptivePerformance, forceEaseOffWhenCritical, hybridSpeech, hybridRefiner, cleanTranscript, gpuSpeechBackgroundAppleTakeover, appleFallbackWhenCritical, llmProfiles, activeLLMProfileID, customQuickPrompts
        // Legacy keys for smooth migration
        case translatorOpenAIBaseURL, translatorOpenAIModel
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        uiLanguage = try c.decodeIfPresent(AppLanguage.self, forKey: .uiLanguage) ?? .system
        appTheme = try c.decodeIfPresent(AppTheme.self, forKey: .appTheme) ?? .green
        showHomeTranslationToggle = try c.decodeIfPresent(Bool.self, forKey: .showHomeTranslationToggle) ?? true
        modelDownloadSource = try c.decodeIfPresent(ModelDownloadSource.self, forKey: .modelDownloadSource) ?? .auto
        audioSource = try c.decodeIfPresent(AudioInputSource.self, forKey: .audioSource) ?? .microphone
        asrEngine = try c.decodeIfPresent(ASREngine.self, forKey: .asrEngine) ?? .apple
        translatorEngine = try c.decodeIfPresent(TranslatorEngine.self, forKey: .translatorEngine) ?? .apple
        aiTranslationBackend = try c.decodeIfPresent(AITranslationBackend.self, forKey: .aiTranslationBackend) ?? .localHyMT
        localTranslationModel = (try? c.decodeIfPresent(LocalAIModelID.self, forKey: .localTranslationModel)) ?? .hyMT3
        localQAModel = (try? c.decodeIfPresent(LocalAIModelID.self, forKey: .localQAModel)) ?? .hyMT3
        speechLocale = try c.decodeIfPresent(String.self, forKey: .speechLocale) ?? "en-US"
        appleSourceLanguage = try c.decodeIfPresent(String.self, forKey: .appleSourceLanguage) ?? "auto"
        targetLanguage = try c.decodeIfPresent(String.self, forKey: .targetLanguage) ?? "zh-Hans"

        aiTranslateCommittedOnly = try c.decodeIfPresent(Bool.self, forKey: .aiTranslateCommittedOnly) ?? false
        showUntranslatedPreviewInTranslation = try c.decodeIfPresent(Bool.self, forKey: .showUntranslatedPreviewInTranslation) ?? true
        let rawSoftLimit = try c.decodeIfPresent(Int.self, forKey: .localTranslationSoftLimit) ?? 100
        localTranslationSoftLimit = rawSoftLimit == 280 ? 100 : min(max(rawSoftLimit, 80), 200)
        let rawOnlineLimit = try c.decodeIfPresent(Int.self, forKey: .onlineTranslationSoftLimit) ?? 180
        onlineTranslationSoftLimit = min(max(rawOnlineLimit, 80), 300)
        nemotronIdleFinalizeSeconds = try c.decodeIfPresent(Double.self, forKey: .nemotronIdleFinalizeSeconds) ?? 5.0

        if let cfg = try c.decodeIfPresent(OnlineTranslatorConfig.self, forKey: .onlineTranslator) {
            onlineTranslator = cfg
        } else {
            var migrated = OnlineTranslatorConfig()
            if let oldURL = try c.decodeIfPresent(String.self, forKey: .translatorOpenAIBaseURL), !oldURL.clean.isEmpty {
                migrated.baseURL = oldURL
                migrated.provider = oldURL.contains("11434") ? .ollama : .customOpenAI
            }
            if let oldModel = try c.decodeIfPresent(String.self, forKey: .translatorOpenAIModel), !oldModel.clean.isEmpty {
                migrated.model = oldModel
                migrated.isVerified = true
            }
            onlineTranslator = migrated
        }

        liveViewMode = (try? c.decodeIfPresent(LiveViewMode.self, forKey: .liveViewMode)) ?? .captions
        showOriginalInCaptions = try c.decodeIfPresent(Bool.self, forKey: .showOriginalInCaptions) ?? true
        translationLineBreaks = try c.decodeIfPresent(Bool.self, forKey: .translationLineBreaks) ?? true
        captionsFontSize = try c.decodeIfPresent(Double.self, forKey: .captionsFontSize) ?? 24
        assistantFontSize = try c.decodeIfPresent(Double.self, forKey: .assistantFontSize) ?? 16
        cinemaFontSize = try c.decodeIfPresent(Double.self, forKey: .cinemaFontSize) ?? 36
        cinemaDarkTheme = try c.decodeIfPresent(Bool.self, forKey: .cinemaDarkTheme) ?? true
        cinemaShowOriginal = try c.decodeIfPresent(Bool.self, forKey: .cinemaShowOriginal) ?? false
        cinemaLandscapeOnPhone = try c.decodeIfPresent(Bool.self, forKey: .cinemaLandscapeOnPhone) ?? false

        saveLiveHistory = try c.decodeIfPresent(Bool.self, forKey: .saveLiveHistory) ?? true
        saveLiveAudio = try c.decodeIfPresent(Bool.self, forKey: .saveLiveAudio) ?? false
        translateOnImport = try c.decodeIfPresent(Bool.self, forKey: .translateOnImport) ?? false
        autoUnloadHyMTInBackground = try c.decodeIfPresent(Bool.self, forKey: .autoUnloadHyMTInBackground) ?? true
        keepScreenAwakeDuringSession = try c.decodeIfPresent(Bool.self, forKey: .keepScreenAwakeDuringSession) ?? true
        enableVoiceProcessing = try c.decodeIfPresent(Bool.self, forKey: .enableVoiceProcessing) ?? true

        replyLanguage = try c.decodeIfPresent(String.self, forKey: .replyLanguage) ?? ""
        useLocalHyMTForQA = try c.decodeIfPresent(Bool.self, forKey: .useLocalHyMTForQA) ?? false
        useAppleIntelligenceForQA = try c.decodeIfPresent(Bool.self, forKey: .useAppleIntelligenceForQA) ?? false
        nonStreamingVAD = try c.decodeIfPresent(Bool.self, forKey: .nonStreamingVAD) ?? true
        nonStreamingSegmentSeconds = try c.decodeIfPresent(Int.self, forKey: .nonStreamingSegmentSeconds) ?? NonStreamingASR.defaultSeconds
        blockLocalAIWithGPUSpeech = try c.decodeIfPresent(Bool.self, forKey: .blockLocalAIWithGPUSpeech) ?? true
        adaptivePerformance = try c.decodeIfPresent(Bool.self, forKey: .adaptivePerformance) ?? false
        forceEaseOffWhenCritical = try c.decodeIfPresent(Bool.self, forKey: .forceEaseOffWhenCritical) ?? true
        hybridSpeech = try c.decodeIfPresent(Bool.self, forKey: .hybridSpeech) ?? false
        hybridRefiner = try c.decodeIfPresent(ASREngine.self, forKey: .hybridRefiner) ?? .cohereNano
        cleanTranscript = try c.decodeIfPresent(Bool.self, forKey: .cleanTranscript) ?? false
        gpuSpeechBackgroundAppleTakeover = try c.decodeIfPresent(Bool.self, forKey: .gpuSpeechBackgroundAppleTakeover) ?? true
        appleFallbackWhenCritical = try c.decodeIfPresent(Bool.self, forKey: .appleFallbackWhenCritical) ?? true
        llmProfiles = try c.decodeIfPresent([LLMProfile].self, forKey: .llmProfiles) ?? []
        activeLLMProfileID = try c.decodeIfPresent(UUID.self, forKey: .activeLLMProfileID)
        customQuickPrompts = try c.decodeIfPresent([QuickPrompt].self, forKey: .customQuickPrompts)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(uiLanguage, forKey: .uiLanguage)
        try c.encode(appTheme, forKey: .appTheme)
        try c.encode(showHomeTranslationToggle, forKey: .showHomeTranslationToggle)
        try c.encode(modelDownloadSource, forKey: .modelDownloadSource)
        try c.encode(audioSource, forKey: .audioSource)
        try c.encode(asrEngine, forKey: .asrEngine)
        try c.encode(translatorEngine, forKey: .translatorEngine)
        try c.encode(aiTranslationBackend, forKey: .aiTranslationBackend)
        try c.encode(localTranslationModel, forKey: .localTranslationModel)
        try c.encode(localQAModel, forKey: .localQAModel)
        try c.encode(speechLocale, forKey: .speechLocale)
        try c.encode(appleSourceLanguage, forKey: .appleSourceLanguage)
        try c.encode(targetLanguage, forKey: .targetLanguage)
        try c.encode(aiTranslateCommittedOnly, forKey: .aiTranslateCommittedOnly)
        try c.encode(showUntranslatedPreviewInTranslation, forKey: .showUntranslatedPreviewInTranslation)
        try c.encode(localTranslationSoftLimit, forKey: .localTranslationSoftLimit)
        try c.encode(onlineTranslationSoftLimit, forKey: .onlineTranslationSoftLimit)
        try c.encode(nemotronIdleFinalizeSeconds, forKey: .nemotronIdleFinalizeSeconds)
        try c.encode(onlineTranslator, forKey: .onlineTranslator)
        try c.encode(liveViewMode, forKey: .liveViewMode)
        try c.encode(showOriginalInCaptions, forKey: .showOriginalInCaptions)
        try c.encode(translationLineBreaks, forKey: .translationLineBreaks)
        try c.encode(captionsFontSize, forKey: .captionsFontSize)
        try c.encode(assistantFontSize, forKey: .assistantFontSize)
        try c.encode(cinemaFontSize, forKey: .cinemaFontSize)
        try c.encode(cinemaDarkTheme, forKey: .cinemaDarkTheme)
        try c.encode(cinemaShowOriginal, forKey: .cinemaShowOriginal)
        try c.encode(cinemaLandscapeOnPhone, forKey: .cinemaLandscapeOnPhone)
        try c.encode(saveLiveHistory, forKey: .saveLiveHistory)
        try c.encode(saveLiveAudio, forKey: .saveLiveAudio)
        try c.encode(translateOnImport, forKey: .translateOnImport)
        try c.encode(autoUnloadHyMTInBackground, forKey: .autoUnloadHyMTInBackground)
        try c.encode(keepScreenAwakeDuringSession, forKey: .keepScreenAwakeDuringSession)
        try c.encode(enableVoiceProcessing, forKey: .enableVoiceProcessing)
        try c.encode(replyLanguage, forKey: .replyLanguage)
        try c.encode(useLocalHyMTForQA, forKey: .useLocalHyMTForQA)
        try c.encode(useAppleIntelligenceForQA, forKey: .useAppleIntelligenceForQA)
        try c.encode(nonStreamingVAD, forKey: .nonStreamingVAD)
        try c.encode(nonStreamingSegmentSeconds, forKey: .nonStreamingSegmentSeconds)
        try c.encode(blockLocalAIWithGPUSpeech, forKey: .blockLocalAIWithGPUSpeech)
        try c.encode(adaptivePerformance, forKey: .adaptivePerformance)
        try c.encode(forceEaseOffWhenCritical, forKey: .forceEaseOffWhenCritical)
        try c.encode(hybridSpeech, forKey: .hybridSpeech)
        try c.encode(hybridRefiner, forKey: .hybridRefiner)
        try c.encode(cleanTranscript, forKey: .cleanTranscript)
        try c.encode(gpuSpeechBackgroundAppleTakeover, forKey: .gpuSpeechBackgroundAppleTakeover)
        try c.encode(appleFallbackWhenCritical, forKey: .appleFallbackWhenCritical)
        try c.encode(llmProfiles, forKey: .llmProfiles)
        try c.encodeIfPresent(activeLLMProfileID, forKey: .activeLLMProfileID)
        try c.encodeIfPresent(customQuickPrompts, forKey: .customQuickPrompts)
    }

    public var resolvedLanguage: AppLanguage { uiLanguage.resolved }
    public var clampedSoftClauseLimit: Int { min(max(localTranslationSoftLimit, 80), 200) }
    public var clampedOnlineSoftClauseLimit: Int { min(max(onlineTranslationSoftLimit, 80), 300) }
    public var clampedNemotronIdleSeconds: Double { min(max(nemotronIdleFinalizeSeconds, 2.0), 15.0) }

    public func softClauseLimit(for engine: TranslatorEngine) -> Int {
        switch engine {
        case .openAICompatible:
            return clampedOnlineSoftClauseLimit
        case .hyMT, .appleIntelligence, .apple, .off:
            return clampedSoftClauseLimit
        }
    }

    public var effectiveReplyLanguage: String {
        let custom = replyLanguage.clean
        return custom.isEmpty ? resolvedLanguage.nativeName : custom
    }

    public var effectiveQuickPrompts: [QuickPrompt] {
        if let customQuickPrompts, !customQuickPrompts.isEmpty {
            return customQuickPrompts
        }
        return QuickPrompt.defaultPrompts(in: resolvedLanguage)
    }

    public var translatorCategory: TranslatorCategory {
        get {
            switch translatorEngine {
            case .off: return .off
            case .apple: return .apple
            case .hyMT, .appleIntelligence, .openAICompatible: return .ai
            }
        }
        set {
            switch newValue {
            case .off: translatorEngine = .off
            case .apple: translatorEngine = .apple
            case .ai: translatorEngine = aiTranslationBackend.engine
            }
        }
    }

    public var effectiveAIBackend: AITranslationBackend {
        get {
            switch translatorEngine {
            case .hyMT: return .localHyMT
            case .appleIntelligence: return .appleIntelligence
            case .openAICompatible: return .openAICompatible
            default: return aiTranslationBackend
            }
        }
        set {
            aiTranslationBackend = newValue
            if translatorCategory == .ai {
                translatorEngine = newValue.engine
            }
        }
    }

    /// Single active verified LLM profile (no priority list; nil until user verifies and adds one).
    public var activeLLMProfile: LLMProfile? {
        if let id = activeLLMProfileID, let match = llmProfiles.first(where: { $0.id == id && $0.isVerified }) {
            return match
        }
        return llmProfiles.first(where: { $0.isVerified })
    }

    public var hasActiveLLMModel: Bool {
        activeLLMProfile != nil
    }
}
