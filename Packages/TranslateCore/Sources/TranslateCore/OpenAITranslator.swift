import Foundation

public enum OpenAICompatibleTranslator {
    public static let legacyKeychainAccount = "TranslatorOpenAI"

    public static func chatEndpoint(baseURL: String) -> String {
        LLMClient.openAIChatEndpoint(baseURL: baseURL, provider: .ollama)
    }

    public static func modelsEndpoint(baseURL: String) -> String {
        LLMClient.openAIModelsEndpoint(baseURL: baseURL, provider: .ollama)
    }

    public static func buildUserPrompt(targetLanguage: String, sourceText: String) -> String {
        let isChineseTarget = targetLanguage.baseLanguage == "zh"
        if isChineseTarget || HyMTPrompts.isLikelyChinese(sourceText) {
            let targetName = HyMTPrompts.chineseTargetLanguageName(targetLanguage)
            return "将以下文本翻译为 \(targetName)，注意只需要输出翻译后的结果，不要额外解释：\n\n\(sourceText)"
        }
        let targetName = HyMTPrompts.targetLanguageName(targetLanguage)
        return "Translate the following text into \(targetName). Note that you should only output the translated result without any additional explanation:\n\n\(sourceText)"
    }

    public static func sanitizeOutput(_ raw: String) -> String {
        var text = raw
        while let open = text.range(of: "<think>"),
              let close = text.range(of: "</think>", range: open.upperBound..<text.endIndex)
        {
            text.removeSubrange(open.lowerBound..<close.upperBound)
        }
        if let strayOpen = text.range(of: "<think>") {
            text.removeSubrange(strayOpen.lowerBound..<text.endIndex)
        }
        return HyMTPrompts.cleanOutput(text)
    }

    public static func sharedAPIKey(for provider: LLMProvider) -> String {
        let primary = KeychainVault.read(provider.keychainAccount)
        if !primary.isEmpty { return primary }
        if provider == .ollama || provider == .customOpenAI {
            return KeychainVault.read(legacyKeychainAccount)
        }
        return ""
    }

    public static func translate(
        _ text: String,
        settings: Settings,
        apiKeyOverride: String? = nil
    ) async throws -> String {
        let trimmed = text.clean
        guard !trimmed.isEmpty else { return "" }

        let cfg = settings.onlineTranslator
        let model = cfg.model.clean
        guard !model.isEmpty else {
            throw Failure(tr(
                "尚未配置在线 / 局域网 AI 翻译模型，请前往「设置 → AI 联网 / 局域网翻译」配置并验证。",
                en: "No Online / LAN AI translation model configured. Configure and verify one in Settings → Online AI Translate.",
                in: settings.resolvedLanguage))
        }

        let apiKey = apiKeyOverride ?? sharedAPIKey(for: cfg.provider)
        let userPrompt = buildUserPrompt(targetLanguage: settings.targetLanguage, sourceText: trimmed)

        let raw = try await LLMClient.completeSingle(
            provider: cfg.provider,
            baseURL: cfg.effectiveBaseURL,
            model: model,
            apiKey: apiKey,
            userMessage: userPrompt,
            allowReasoning: cfg.allowReasoning ?? false,
            temperature: cfg.temperature,
            maxTokens: 1024,
            advanced: cfg.advanced
        )
        let cleaned = sanitizeOutput(raw)
        guard !cleaned.isEmpty else {
            throw Failure(tr("翻译返回内容为空。", en: "Translation endpoint returned empty content.", in: settings.resolvedLanguage))
        }
        return cleaned
    }

    static func complete(system: String, user: String, settings: Settings) async throws -> String {
        let cfg = settings.onlineTranslator
        guard !cfg.model.clean.isEmpty else {
            throw Failure(tr(
                "尚未配置在线 / 局域网 AI 翻译模型，请前往「设置 → AI 联网 / 局域网翻译」配置并验证。",
                en: "No Online / LAN AI translation model configured. Configure and verify one in Settings → Online AI Translate.",
                in: settings.resolvedLanguage))
        }
        return try await LLMClient.completeSingle(
            provider: cfg.provider,
            baseURL: cfg.effectiveBaseURL,
            model: cfg.model.clean,
            apiKey: sharedAPIKey(for: cfg.provider),
            userMessage: user,
            systemMessage: system,
            allowReasoning: cfg.allowReasoning ?? false,
            temperature: cfg.temperature,
            maxTokens: 1024,
            advanced: cfg.advanced
        )
    }

    public static func verify(config: OnlineTranslatorConfig, apiKey: String) async throws -> LLMVerificationResult {
        try await LLMClient.verify(
            provider: config.provider,
            baseURL: config.effectiveBaseURL,
            model: config.model,
            apiKey: apiKey,
            temperature: config.temperature,
            advanced: config.advanced
        )
    }

    public static func fetchModels(provider: LLMProvider, baseURL: String, apiKey: String) async throws -> [String] {
        try await LLMClient.fetchModels(provider: provider, baseURL: baseURL, apiKey: apiKey)
    }
}
