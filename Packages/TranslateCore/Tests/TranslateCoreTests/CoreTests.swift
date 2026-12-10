import Foundation
import XCTest
@testable import TranslateCore

final class TranslateCoreTests: XCTestCase {
    func testSentenceStitcherGluesMidSentenceChunksAndAbbreviations() {
        var stitcher = TranslationSentenceStitcher(softClauseLimit: 280)

        let first = stitcher.ingest(Line(time: 1.0, text: "Dr. Smith said we should", partial: false))
        XCTAssertEqual(first.count, 1)
        XCTAssertTrue(first[0].partial)
        XCTAssertTrue(stitcher.hasOpenSentence)
        XCTAssertEqual(stitcher.pendingUntranslatedText, "Dr. Smith said we should")

        let second = stitcher.ingest(Line(time: 2.0, text: "ship the iOS release today.", partial: false))
        XCTAssertEqual(second.count, 1)
        XCTAssertFalse(second[0].partial)
        XCTAssertEqual(second[0].text, "Dr. Smith said we should ship the iOS release today.")
        XCTAssertFalse(stitcher.hasOpenSentence)
        XCTAssertEqual(stitcher.pendingUntranslatedText, "")
    }

    func testSentenceStitcherGluesShortSegmentsUnder20Chars() {
        let parts = TranslationSentenceStitcher.splitSentences("OK. Let's review the memory budget carefully.")
        XCTAssertEqual(parts, ["OK. Let's review the memory budget carefully."])
    }

    func testSentenceStitcherSplitsLongUnpunctuatedClausesAtCommaAndPreservesDecimals() {
        let longText = "Nous avons observé une hausse de 12,9% sur le premier trimestre, "
            + "ce qui nous amène à revoir nos priorités techniques sur iOS, "
            + "notamment la gestion stricte de la mémoire pour éviter toute fermeture par le système, "
            + "tout en gardant une latence minimale pour la traduction locale en direct, et nous continuerons demain"
        let parts = TranslationSentenceStitcher.splitLongClause(longText, softLimit: 180)
        XCTAssertGreaterThanOrEqual(parts.count, 2)
        XCTAssertTrue(parts[0].contains("12,9%"))
    }

    func testSentenceStitcherCommitsCompletedSentenceInsideLivePartial() {
        var stitcher = TranslationSentenceStitcher()
        let out = stitcher.ingest(Line(
            time: 1.0,
            text: "This is the first complete sentence right here. And now the second one is",
            partial: true
        ))
        XCTAssertEqual(out.count, 2)
        XCTAssertFalse(out[0].partial)
        XCTAssertEqual(out[0].text, "This is the first complete sentence right here.")
        XCTAssertTrue(out[1].partial)
        XCTAssertEqual(out[1].text, "And now the second one is")
        XCTAssertEqual(stitcher.pendingUntranslatedText, "And now the second one is")

        let flushed = stitcher.flush()
        XCTAssertEqual(flushed?.text, "And now the second one is")
        XCTAssertEqual(flushed?.partial, false)
    }

    func testHyMTPromptsRoutingAndTokenSanitization() {
        XCTAssertTrue(HyMTPrompts.systemPrompt(for: "zh-Hans", sourceText: "Bonjour tout le monde").contains("简体中文"))
        XCTAssertTrue(HyMTPrompts.systemPrompt(for: "en", sourceText: "今天天气不错").contains("英语"))
        XCTAssertTrue(HyMTPrompts.systemPrompt(for: "fr", sourceText: "Hello world").contains("French"))
        XCTAssertFalse(HyMTPrompts.isLikelyChinese("こんにちは世界"))
        XCTAssertEqual(
            HyMTPrompts.cleanOutput("你好世界<｜hy_place▁holder▁no▁2｜><｜hy_EOT｜> "),
            "你好世界"
        )
    }

    func testMemoryGuardClassificationAndLoadPolicies() {
        XCTAssertEqual(MemoryGuard.classify(availableBytes: 2_000 * 1024 * 1024), .normal)
        XCTAssertEqual(MemoryGuard.classify(availableBytes: 700 * 1024 * 1024), .elevated)
        XCTAssertEqual(MemoryGuard.classify(availableBytes: 300 * 1024 * 1024), .critical)

        XCTAssertTrue(MemoryGuard.canSafelyLoadHyMT(availableBytes: 2_500 * 1024 * 1024))
        XCTAssertFalse(MemoryGuard.canSafelyLoadHyMT(availableBytes: 1_200 * 1024 * 1024))
        XCTAssertTrue(MemoryGuard.canSafelyLoadNemotron(availableBytes: 1_400 * 1024 * 1024))
        XCTAssertFalse(MemoryGuard.canSafelyLoadNemotron(availableBytes: 800 * 1024 * 1024))
    }

    func testStoreSettingsUpgradeMergeAndRecordPersistence() throws {
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tm-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = TranslateStore(rootURL: tmp)

        try store.prepareDirectory(store.settingsDirectory)
        let partialJSON = #"{"targetLanguage":"fr","captionsFontSize":28,"translatorOpenAIBaseURL":"http://192.168.1.9:11434/v1","translatorOpenAIModel":"qwen3:4b"}"#.data(using: .utf8)!
        try partialJSON.write(to: store.settingsFileURL)

        let loaded = try store.loadSettings()
        XCTAssertEqual(loaded.targetLanguage, "fr")
        XCTAssertEqual(loaded.captionsFontSize, 28)
        XCTAssertTrue(loaded.autoUnloadHyMTInBackground)
        XCTAssertTrue(loaded.keepScreenAwakeDuringSession)
        XCTAssertFalse(loaded.aiTranslateCommittedOnly)
        XCTAssertTrue(loaded.showUntranslatedPreviewInTranslation)
        XCTAssertTrue(loaded.llmProfiles.isEmpty)
        XCTAssertNil(loaded.activeLLMProfile)

        let rec = Record(title: "Paris Sync", origin: .live)
        try store.createRecord(rec)
        try store.appendRow(Line(time: 1.5, text: "Bonjour Paris."), name: "transcript", to: rec)
        try store.appendRow(Line(time: 1.5, text: "你好，巴黎。"), name: "translations", to: rec)

        // Verify replaceRows cleanly replaces existing rows (used by in-place re-transcribe)
        try store.replaceRows([Line(time: 1.5, text: "Bonjour Paris (Nemotron).")], name: "transcript", in: rec)
        let lines = store.readRows(Line.self, name: "transcript", from: rec)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines.first?.text, "Bonjour Paris (Nemotron).")

        let trans = store.readRows(Line.self, name: "translations", from: rec)
        let srt = TranslateStore.exportSRT(lines: trans)
        XCTAssertTrue(srt.contains("00:00:01,500 --> "))
        XCTAssertTrue(srt.contains("你好，巴黎。"))
    }

    func testMultiProviderEndpointsSSEUsageAndJSONValidation() throws {
        XCTAssertEqual(
            LLMClient.openAIChatEndpoint(baseURL: "https://my.proxy.dev/v1/"),
            "https://my.proxy.dev/v1/chat/completions"
        )
        XCTAssertEqual(
            LLMClient.anthropicMessagesEndpoint(baseURL: "https://api.anthropic.com"),
            "https://api.anthropic.com/v1/messages"
        )
        XCTAssertEqual(
            LLMClient.ollamaTagsEndpoint(baseURL: "http://192.168.1.5:11434/v1"),
            "http://192.168.1.5:11434/api/tags"
        )
        XCTAssertEqual(LLMProvider.allCases.count, 8)
        XCTAssertTrue(LLMProvider.allCases.contains(.anthropic))
        XCTAssertTrue(LLMProvider.allCases.contains(.openrouter))
        XCTAssertTrue(LLMProvider.allCases.contains(.ollama))

        // OpenAI SSE + usage
        let oaiChunk = LLMClient.parseOpenAISSEChunk(#"data: {"choices":[{"delta":{"content":"Hello"}}],"usage":{"prompt_tokens":12,"completion_tokens":4,"total_tokens":16}}"#)
        XCTAssertEqual(oaiChunk.text, "Hello")
        XCTAssertEqual(oaiChunk.usage?.totalTokens, 16)
        XCTAssertNil(LLMClient.parseOpenAISSELine("data: [DONE]"))

        // Anthropic SSE + usage
        let antStart = LLMClient.parseAnthropicSSEChunk(#"data: {"type":"message_start","message":{"usage":{"input_tokens":42}}}"#)
        XCTAssertEqual(antStart.inputTokens, 42)
        let antDelta = LLMClient.parseAnthropicSSEChunk(#"data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Salut"}}"#)
        XCTAssertEqual(antDelta.text, "Salut")
        let antEnd = LLMClient.parseAnthropicSSEChunk(#"data: {"type":"message_delta","usage":{"output_tokens":18}}"#)
        XCTAssertEqual(antEnd.outputTokens, 18)

        // Gemini SSE + usageMetadata
        let gemChunk = LLMClient.parseGeminiSSEChunk(#"data: {"candidates":[{"content":{"parts":[{"text":"Bonjour"}]}}],"usageMetadata":{"promptTokenCount":20,"candidatesTokenCount":9,"totalTokenCount":29}}"#)
        XCTAssertEqual(gemChunk.text, "Bonjour")
        XCTAssertEqual(gemChunk.usage?.totalTokens, 29)

        // Advanced JSON validation
        let validAdv = LLMAdvancedParams(customHeadersJSON: #"{"X-Test":"1"}"#, extraBodyJSON: #"{"seed":42}"#)
        XCTAssertEqual(try validAdv.parseCustomHeaders()["X-Test"], "1")
        XCTAssertEqual(try validAdv.parseExtraBody()["seed"] as? Int, 42)

        let badAdv = LLMAdvancedParams(extraBodyJSON: "[1, 2, 3]")
        XCTAssertThrowsError(try badAdv.parseExtraBody())
    }

    @MainActor
    func testTranslationCoordinatorReusesPreviewCacheForFinalSentence() async {
        var settings = Settings()
        settings.translatorEngine = .hyMT
        settings.aiTranslateCommittedOnly = false

        actor Counter {
            var calls = 0
            func inc() -> Int { calls += 1; return calls }
        }
        let counter = Counter()
        var outputs = [(String, Bool)]()

        let coord = TranslationCoordinator(
            settings: settings,
            flushDelaySeconds: 10,
            translator: { text, _ in
                _ = await counter.inc()
                return "译:\(text)"
            },
            onOutput: { text, _, isFinal in
                outputs.append((text, isFinal))
            },
            onError: { err in
                XCTFail("Unexpected error: \(err.localizedDescription)")
            }
        )

        coord.submit(Line(time: 1.0, text: "We are testing live preview caching.", partial: true))
        try? await Task.sleep(for: .milliseconds(60))
        coord.submit(Line(time: 1.0, text: "We are testing live preview caching.", partial: false))
        await coord.finish()

        let callCount = await counter.calls
        XCTAssertEqual(callCount, 1)
        XCTAssertEqual(outputs.last?.0, "译:We are testing live preview caching.")
        XCTAssertEqual(outputs.last?.1, true)
    }

    @MainActor
    func testTranslationCoordinatorCommittedOnlyModeSkipsPartialsAndEmitsPending() async {
        var settings = Settings()
        settings.translatorEngine = .hyMT
        settings.aiTranslateCommittedOnly = true

        actor Counter {
            var calls = 0
            func inc() -> Int { calls += 1; return calls }
        }
        let counter = Counter()
        var pendingUpdates = [String]()
        var outputs = [(String, Bool)]()

        let coord = TranslationCoordinator(
            settings: settings,
            flushDelaySeconds: 10,
            translator: { text, _ in
                _ = await counter.inc()
                return "译:\(text)"
            },
            onOutput: { text, _, isFinal in
                outputs.append((text, isFinal))
            },
            onPendingUntranslated: { pending in
                pendingUpdates.append(pending)
            },
            onError: { err in
                XCTFail("Unexpected error: \(err.localizedDescription)")
            }
        )

        // Rapid streaming partials before a period MUST NOT call local LLM, and MUST emit muted pending text!
        coord.submit(Line(time: 1.0, text: "Today we are", partial: true))
        coord.submit(Line(time: 1.0, text: "Today we are building a cinema mode", partial: true))
        try? await Task.sleep(for: .milliseconds(50))
        let midCalls = await counter.calls
        XCTAssertEqual(midCalls, 0)
        XCTAssertEqual(pendingUpdates.last, "Today we are building a cinema mode")

        // Sentence finishes with period -> translates exactly ONCE!
        coord.submit(Line(time: 1.0, text: "Today we are building a cinema mode.", partial: false))
        await coord.finish()

        let finalCalls = await counter.calls
        XCTAssertEqual(finalCalls, 1)
        XCTAssertEqual(outputs.count, 1)
        XCTAssertEqual(outputs.first?.0, "译:Today we are building a cinema mode.")
        XCTAssertEqual(outputs.first?.1, true)
        XCTAssertEqual(pendingUpdates.last, "")
    }

    func testTenLanguagesLocalizationAndCatalog() {
        // 11 explicit languages (incl. Arabic RTL) + .system = 12 cases
        XCTAssertEqual(AppLanguage.allCases.count, 12)
        XCTAssertTrue(AppLanguage.ar.isRTL)
        XCTAssertFalse(AppLanguage.en.isRTL)
        XCTAssertEqual(tr("设置", en: "Settings", in: .zh), "设置")
        XCTAssertEqual(tr("设置", en: "Settings", in: .zhHant), "設定")
        XCTAssertEqual(tr("设置", en: "Settings", in: .en), "Settings")
        XCTAssertEqual(tr("设置", en: "Settings", in: .fr), "Réglages")
        XCTAssertEqual(tr("设置", en: "Settings", in: .es), "Ajustes")
        XCTAssertEqual(tr("设置", en: "Settings", in: .ja), "設定")
        XCTAssertEqual(tr("设置", en: "Settings", in: .ko), "설정")
        XCTAssertEqual(tr("设置", en: "Settings", in: .de), "Einstellungen")
        XCTAssertEqual(tr("设置", en: "Settings", in: .it), "Impostazioni")
        XCTAssertEqual(tr("设置", en: "Settings", in: .pt), "Ajustes")
        XCTAssertEqual(tr("设置", en: "Settings", in: .ar), "الإعدادات")
    }

    func testOpenAICompatibleTranslatorOllamaURLAndThinkingSanitization() {
        XCTAssertEqual(
            OpenAICompatibleTranslator.chatEndpoint(baseURL: "http://192.168.1.25:11434"),
            "http://192.168.1.25:11434/v1/chat/completions"
        )
        XCTAssertEqual(
            OpenAICompatibleTranslator.chatEndpoint(baseURL: "http://192.168.1.25:11434/v1/"),
            "http://192.168.1.25:11434/v1/chat/completions"
        )
        XCTAssertEqual(
            OpenAICompatibleTranslator.modelsEndpoint(baseURL: "http://192.168.1.25:11434"),
            "http://192.168.1.25:11434/v1/models"
        )
        XCTAssertEqual(
            OpenAICompatibleTranslator.sanitizeOutput("<think>reasoning here</think>\n你好，世界！<｜hy_EOT｜>"),
            "你好，世界！"
        )
        XCTAssertEqual(
            OpenAICompatibleTranslator.buildUserPrompt(targetLanguage: "zh-Hans", sourceText: "Hello world"),
            "将以下文本翻译为 简体中文，注意只需要输出翻译后的结果，不要额外解释：\n\nHello world"
        )
        XCTAssertEqual(
            OpenAICompatibleTranslator.buildUserPrompt(targetLanguage: "fr", sourceText: "Hello world"),
            "Translate the following text into French. Note that you should only output the translated result without any additional explanation:\n\nHello world"
        )
    }

    func testSettingsTranslatorCategoryAndRecordDefaults() throws {
        var s = Settings()
        XCTAssertTrue(s.translationLineBreaks)
        XCTAssertFalse(s.saveLiveAudio)
        XCTAssertFalse(s.aiTranslateCommittedOnly)
        XCTAssertTrue(s.showUntranslatedPreviewInTranslation)
        XCTAssertFalse(s.useLocalHyMTForQA)
        XCTAssertEqual(s.localTranslationSoftLimit, 100)
        XCTAssertEqual(s.clampedSoftClauseLimit, 100)
        XCTAssertEqual(s.onlineTranslationSoftLimit, 180)
        XCTAssertEqual(s.clampedOnlineSoftClauseLimit, 180)
        XCTAssertEqual(s.softClauseLimit(for: .hyMT), 100)
        XCTAssertEqual(s.softClauseLimit(for: .openAICompatible), 180)
        XCTAssertEqual(s.nemotronIdleFinalizeSeconds, 5.0)
        XCTAssertFalse(s.cinemaShowOriginal)
        XCTAssertTrue(s.llmProfiles.isEmpty)
        XCTAssertNil(s.activeLLMProfile)
        // Zero hardcoded preset models across all 8 LLM providers
        XCTAssertTrue(LLMProvider.allCases.allSatisfy { $0.defaultModel.isEmpty && $0.suggestedModels.isEmpty })

        s.localTranslationSoftLimit = 50
        XCTAssertEqual(s.clampedSoftClauseLimit, 80)
        s.localTranslationSoftLimit = 300
        XCTAssertEqual(s.clampedSoftClauseLimit, 200)
        s.onlineTranslationSoftLimit = 50
        XCTAssertEqual(s.clampedOnlineSoftClauseLimit, 80)
        s.onlineTranslationSoftLimit = 400
        XCTAssertEqual(s.clampedOnlineSoftClauseLimit, 300)

        s.aiTranslationBackend = .localHyMT
        s.translatorCategory = .ai
        XCTAssertEqual(s.translatorEngine, .hyMT)
        s.effectiveAIBackend = .openAICompatible
        XCTAssertEqual(s.translatorEngine, .openAICompatible)
        XCTAssertEqual(s.translatorCategory, .ai)

        // Legacy Record JSON missing isFlagged/audioSource/hasAudio decodes cleanly.
        let legacyJSON = #"{"id":"B3EE1839-A1C9-489E-86D9-76C0C7DEF829","title":"Old","start":0,"duration":12,"origin":"live","directory":"d","asrEngine":"apple","translatorEngine":"apple","targetLanguage":"zh-Hans","summary":""}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(Record.self, from: legacyJSON)
        XCTAssertFalse(decoded.isFlagged)
        XCTAssertEqual(decoded.audioSource, .microphone)
        XCTAssertTrue(decoded.hasAudio)
    }

    func testPendingPreviewFormatterAndNemotronContainerResilience() throws {
        XCTAssertEqual(
            TranslationPreviewFormatter.formatPending("Today we are building cinema mode", showFull: false),
            "building cinema mode..."
        )
        XCTAssertEqual(
            TranslationPreviewFormatter.formatPending("Today we are building cinema mode", showFull: true),
            "Today we are building cinema mode"
        )
        XCTAssertEqual(
            TranslationPreviewFormatter.formatPending("今天我们要发布全新电影字幕模式", showFull: false),
            "电影字幕模式..."
        )

        // Simulate iOS container UUID rotation: stale absolute URL in installed_dir.json MUST self-heal!
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tm-nemo-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = TranslateStore(rootURL: tmp)
        let modelSubdir = store.nemotronModelsDirectory.appendingPathComponent("nemotron-0.6b-int8", isDirectory: true)
        try store.prepareDirectory(modelSubdir)
        for name in ["metadata.json", "tokenizer.json", "encoder.mlmodelc"] {
            try Data("ok".utf8).write(to: modelSubdir.appendingPathComponent(name))
        }
        let staleAbsolute = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/OLD-STALE-UUID/Nemotron")
        let engine = NemotronASREngine(store: store)
        try store.save(staleAbsolute, to: engine.markerURL)

        XCTAssertTrue(engine.isInstalled)
        XCTAssertEqual(engine.installedModelDirectory?.lastPathComponent, "nemotron-0.6b-int8")

        // Mainland China automatic mirror routing & URL rewriting
        XCTAssertEqual(ModelDownloadEndpoint.resolveBaseURL(for: .auto, isMainlandChina: true), "https://hf-mirror.com")
        XCTAssertEqual(ModelDownloadEndpoint.resolveBaseURL(for: .auto, isMainlandChina: false), "https://huggingface.co")
        XCTAssertEqual(ModelDownloadEndpoint.resolveBaseURL(for: .chinaMirror, isMainlandChina: false), "https://hf-mirror.com")
        XCTAssertEqual(ModelDownloadEndpoint.resolveBaseURL(for: .official, isMainlandChina: true), "https://huggingface.co")
        XCTAssertEqual(
            ModelDownloadEndpoint.rewriteHuggingFaceURL(HyMTSpec.hyMT3Small.downloadURL, baseURL: "https://hf-mirror.com"),
            "https://hf-mirror.com/tencent/Hy-MT3-1.8B-GGUF/resolve/main/Hy-MT3-1.8B-Q4_K_M.gguf"
        )
    }

    func testMultiLocalAIModelsSpecsSanitizationAndIndependentSelection() throws {
        XCTAssertEqual(LocalAIModelID.allCases, [.hyMT3, .qwen35_2b, .qwen35_08b])
        XCTAssertEqual(HyMTSpec.spec(for: .hyMT3).templateStyle, 0)
        XCTAssertEqual(HyMTSpec.spec(for: .qwen35_2b).templateStyle, 1)
        XCTAssertEqual(HyMTSpec.spec(for: .qwen35_08b).templateStyle, 1)
        XCTAssertFalse(LocalAIModelID.hyMT3.supportsVision)
        XCTAssertTrue(LocalAIModelID.qwen35_2b.supportsVision)
        XCTAssertTrue(LocalAIModelID.qwen35_08b.supportsVision)
        XCTAssertFalse(HyMTSpec.spec(for: .hyMT3).hasVisionProjector)
        XCTAssertTrue(HyMTSpec.spec(for: .qwen35_2b).hasVisionProjector)
        XCTAssertTrue(HyMTSpec.spec(for: .qwen35_08b).hasVisionProjector)
        XCTAssertTrue(LocalAIModelID.hyMT3.recommends8GBRAM)
        XCTAssertTrue(LocalAIModelID.qwen35_2b.recommends8GBRAM)
        XCTAssertFalse(LocalAIModelID.qwen35_08b.recommends8GBRAM)

        // Cloud / LAN vision capability detection
        XCTAssertTrue(LLMModelCapabilities.supportsVision(provider: .openai, model: "gpt-4o"))
        XCTAssertFalse(LLMModelCapabilities.supportsVision(provider: .openai, model: "o3-mini"))
        XCTAssertTrue(LLMModelCapabilities.supportsVision(provider: .anthropic, model: "claude-sonnet-4-20250514"))
        XCTAssertTrue(LLMModelCapabilities.supportsVision(provider: .gemini, model: "gemini-2.5-flash"))
        XCTAssertFalse(LLMModelCapabilities.supportsVision(provider: .deepseek, model: "deepseek-chat"))
        XCTAssertTrue(LLMModelCapabilities.supportsVision(provider: .ollama, model: "qwen3.5:2b"))
        XCTAssertFalse(LLMModelCapabilities.supportsVision(provider: .ollama, model: "llama3.1:8b"))

        // Verify Qwen3.5 <think> blocks and ChatML stop tokens are cleanly stripped
        XCTAssertEqual(
            HyMTPrompts.cleanOutput("<think>\ninternal reasoning\n</think>\n\nBonjour tout le monde!<|im_end|>"),
            "Bonjour tout le monde!"
        )
        XCTAssertEqual(
            HyMTPrompts.cleanOutput("你好世界<|endoftext|>"),
            "你好世界"
        )

        // Verify separate localTranslationModel & localQAModel persist cleanly in Settings JSON
        var s = Settings()
        XCTAssertEqual(s.localTranslationModel, .hyMT3)
        XCTAssertEqual(s.localQAModel, .hyMT3)
        s.localTranslationModel = .hyMT3
        s.localQAModel = .qwen35_2b
        let data = try JSONEncoder().encode(s)
        let decoded = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(decoded.localTranslationModel, .hyMT3)
        XCTAssertEqual(decoded.localQAModel, .qwen35_2b)
    }

    func testLegacyDocumentsIsolationMigrationAndPartialDownloadProgress() throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tm-mig-\(UUID().uuidString)")
        let docs = base.appendingPathComponent("Documents", isDirectory: true)
        let privateSupport = base.appendingPathComponent("AppSupport/TranslateMe", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }

        let fm = FileManager.default
        let legacySettings = docs.appendingPathComponent("TranslateMe/Settings", isDirectory: true)
        let legacyRecords = docs.appendingPathComponent("TranslateMe/Records/rec-1", isDirectory: true)
        try fm.createDirectory(at: legacySettings, withIntermediateDirectories: true)
        try fm.createDirectory(at: legacyRecords, withIntermediateDirectories: true)
        try Data("{\"targetLanguage\":\"fr\"}".utf8).write(to: legacySettings.appendingPathComponent("settings.json"))
        try Data("hello".utf8).write(to: legacyRecords.appendingPathComponent("record.json"))

        TranslateStore.migrateLegacyDocumentsLayout(docsURL: docs, privateBaseURL: privateSupport)

        // Settings moved strictly out of Documents into private Application Support
        XCTAssertTrue(fm.fileExists(atPath: privateSupport.appendingPathComponent("Settings/settings.json").path))
        XCTAssertFalse(fm.fileExists(atPath: docs.appendingPathComponent("Settings").path))
        XCTAssertFalse(fm.fileExists(atPath: docs.appendingPathComponent("TranslateMe").path))

        // Only Records/ remains visible inside Documents/
        let visibleInDocs = try fm.contentsOfDirectory(atPath: docs.path)
        XCTAssertEqual(visibleInDocs, ["Records"])
        XCTAssertTrue(fm.fileExists(atPath: docs.appendingPathComponent("Records/rec-1/record.json").path))

        // Resumable partial download sidecar metadata + cleanup
        let fakeModel = base.appendingPathComponent("Models/HyMT/test.gguf")
        try fm.createDirectory(at: fakeModel.deletingLastPathComponent(), withIntermediateDirectories: true)
        let partial = PartialDownloadProgress(writtenBytes: 250_000_000, expectedBytes: 1_000_000_000)
        XCTAssertEqual(partial.fraction, 0.25, accuracy: 0.001)
        try JSONEncoder().encode(partial).write(to: BackgroundModelDownloadHub.progressMetaURL(for: fakeModel))
        try Data("resume-blob".utf8).write(to: BackgroundModelDownloadHub.resumeDataURL(for: fakeModel))

        let loadedPartial = BackgroundModelDownloadHub.loadPartialProgress(for: fakeModel)
        XCTAssertEqual(loadedPartial, partial)

        BackgroundModelDownloadHub.clearPartialFiles(for: fakeModel)
        XCTAssertNil(BackgroundModelDownloadHub.loadPartialProgress(for: fakeModel))
    }
}
