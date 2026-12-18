import SwiftUI
import TranslateCore

// MARK: - 1. Single-Active LLM Q&A Models Manager (Starts Empty, Verify Before Adding!)

struct LLMModelsSettingsView: View {
    @ObservedObject var session: TranslateSession
    @State private var editingProfile: LLMProfile?
    @State private var showAddSheet = false
    @State private var showThirdPartyNotice = false

    var body: some View {
        let l = session.lang
        List {
            // Local on-device AI models for AI Q&A (independent from translation model unless live local translation is active)
            Section {
                AppleIntelligenceQARow(session: session, lang: l)
                if session.orderedInstalledLocalModels.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "circle")
                            .font(.title3)
                            .foregroundStyle(Color.secondary.opacity(0.45))

                        VStack(alignment: .leading, spacing: 3) {
                            Text(tr("本地 AI", en: "Local AI", in: l))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(tr("尚未下载，请在「设置 → 本地模型」下载后启用", en: "Not downloaded yet. Download in Settings → Local Models.", in: l))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 3)
                } else {
                    ForEach(session.orderedInstalledLocalModels) { localModel in
                        let isLockedOther = session.isLiveLocalTranslationLockActive
                            && localModel != session.resolvedLocalTranslationModel
                        let isSelected = session.isUsingLocalAIForQA && session.effectiveLocalQAModel == localModel
                        Button {
                            session.selectLocalQAModel(localModel)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : (isLockedOther ? "lock.circle" : "circle"))
                                    .font(.title3)
                                    .foregroundStyle(isSelected ? Color.jade : Color.secondary.opacity(0.45))

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(localModel.displayName)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(isLockedOther ? .secondary : .primary)

                                        if session.isLiveLocalTranslationLockActive && localModel == session.resolvedLocalTranslationModel {
                                            HStack(spacing: 3) {
                                                Image(systemName: "lock.fill")
                                                    .font(.system(size: 9))
                                                Text(tr("实时翻译锁定", en: "Live Locked", in: l))
                                            }
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.orange)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.orange.opacity(0.14), in: Capsule())
                                        } else {
                                            Text(tr("本地离线", en: "On-Device", in: l))
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(Color.jade)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.jade.opacity(0.12), in: Capsule())
                                        }
                                    }
                                    Text(localModel.subtitle(in: l))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isLockedOther)
                        .padding(.vertical, 3)
                    }
                }
            } header: {
                Text(tr("本地模型", en: "Local Model", in: l))
            }

            if session.settings.llmProfiles.isEmpty {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.system(size: 36))
                            .foregroundStyle(Color.jade)
                        Text(tr("尚未添加 AI 回答模型", en: "No AI Q&A Model", in: l))
                            .font(.headline)

                        Button {
                            showThirdPartyNotice = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.circle.fill")
                                Text(tr("添加模型", en: "Add Model", in: l))
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                        .buttonStyle(AuroraPrimaryButtonStyle(compact: true))
                        .fixedSize()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
            } else {
                Section {
                    ForEach(session.settings.llmProfiles) { profile in
                        let isActive = !session.isUsingLocalAIForQA && !session.isUsingAppleIntelligenceForQA && session.settings.activeLLMProfile?.id == profile.id
                        HStack(spacing: 12) {
                            Button {
                                session.selectActiveLLMProfile(id: profile.id)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(isActive ? Color.jade : Color.secondary.opacity(0.5))

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(profile.displayLabel)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            if profile.isVerified {
                                                Image(systemName: "checkmark.seal.fill")
                                                    .font(.caption2)
                                                    .foregroundStyle(Color.jade)
                                            }
                                        }
                                        HStack(spacing: 6) {
                                            Text(profile.provider.displayName(in: l))
                                            Text("·")
                                            Text(profile.model)
                                                .font(.caption.monospaced())
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)

                                        HStack(spacing: 8) {
                                            if profile.thinkingLevel != .off {
                                                Text("\(tr("思考等级", en: "Thinking", in: l)): \(profile.thinkingLevel.title(in: l))")
                                            }
                                            if profile.showTokenUsage {
                                                Text("Token ✓")
                                            }
                                            Text("T \(String(format: "%.1f", profile.temperature))")
                                        }
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                editingProfile = profile
                            } label: {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .padding(6)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 3)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                session.deleteLLMProfile(id: profile.id)
                            } label: {
                                Label(tr("删除", en: "Delete", in: l), systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text(tr("模型", en: "Models", in: l))
                }
            }

            Section(tr("回答语言与预设", en: "Reply Language & Prompts", in: l)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("默认回答语言（留空则跟随界面语言）", en: "Default Reply Language (Blank = App Language)", in: l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField(session.settings.resolvedLanguage.nativeName, text: $session.settings.replyLanguage)
                }

                NavigationLink {
                    QuickPromptsSettingsView(session: session)
                } label: {
                    HStack {
                        Label(tr("自定义预设指令", en: "Custom Quick Prompts", in: l), systemImage: "text.badge.star")
                        Spacer()
                        Text("\(session.settings.effectiveQuickPrompts.count)")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .tint(Color.jade)
        .readableContentWidth(760)
        .auroraBackground(intensity: 0.6)
        .navigationTitle(tr("AI 回答模型", en: "AI Q&A Model", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showThirdPartyNotice = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .alert(
            tr("添加外部 AI 模型", en: "Add an External AI Model", in: l),
            isPresented: $showThirdPartyNotice
        ) {
            Button(tr("我已了解，继续添加", en: "I Understand, Continue", in: l)) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showAddSheet = true }
            }
            Button(tr("取消", en: "Cancel", in: l), role: .cancel) {}
        } message: {
            Text(tr("使用外部模型时，您的提问、转录与翻译内容（以及附带的图片）会发送给您配置的第三方服务（如 OpenAI、Anthropic、Gemini 或自建服务器），并受其隐私政策约束。本地模型则完全在设备上运行。",
                    en: "With an external model, your questions, transcripts, translations and attached images are sent to the third-party service you configure (e.g. OpenAI, Anthropic, Gemini or your own server) and are subject to its privacy policy. Local models run entirely on your device.",
                    in: l))
        }
        .sheet(isPresented: $showAddSheet) {
            LLMProfileEditorSheet(session: session, existing: nil)
        }
        .sheet(item: $editingProfile) { profile in
            LLMProfileEditorSheet(session: session, existing: profile)
        }
    }
}

// MARK: - 2. Add / Edit Verified LLM Model Profile Sheet (Verify Required Before Save!)

struct LLMProfileEditorSheet: View {
    @ObservedObject var session: TranslateSession
    let existing: LLMProfile?
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var provider: LLMProvider = .openai
    @State private var baseURL = LLMProvider.openai.defaultBaseURL
    @State private var apiKey = ""
    @State private var model = ""
    @State private var thinkingLevel: LLMThinkingLevel = .off
    @State private var showTokenUsage = true
    @State private var temperature: Double = 0.4
    @State private var maxTokens: Int = 2048

    // Advanced API Parameters & Custom JSON
    @State private var showAdvanced = false
    @State private var useTopP = false
    @State private var topP: Double = 0.9
    @State private var useFreqPenalty = false
    @State private var freqPenalty: Double = 0.0
    @State private var usePresPenalty = false
    @State private var presPenalty: Double = 0.0
    @State private var timeoutSeconds: Int = 60
    @State private var customHeadersJSON = ""
    @State private var extraBodyJSON = ""

    // Verification & Model Fetch State
    @State private var isVerified = false
    @State private var isVerifying = false
    @State private var verifySuccessMessage: String?
    @State private var verifyErrorMessage: String?
    @State private var fetchedModels = [String]()
    @State private var isFetchingModels = false
    @State private var suppressProviderChange = false

    private var builtAdvanced: LLMAdvancedParams {
        LLMAdvancedParams(
            topP: useTopP ? topP : nil,
            frequencyPenalty: useFreqPenalty ? freqPenalty : nil,
            presencePenalty: usePresPenalty ? presPenalty : nil,
            timeoutSeconds: timeoutSeconds,
            customHeadersJSON: customHeadersJSON,
            extraBodyJSON: extraBodyJSON
        )
    }

    private var jsonValidationError: String? {
        do {
            _ = try builtAdvanced.parseCustomHeaders()
            _ = try builtAdvanced.parseExtraBody()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    var body: some View {
        let l = session.lang
        NavigationStack {
            Form {
                Section(tr("供应商与连接", en: "Provider & Connection", in: l)) {
                    Picker(tr("供应商", en: "Provider", in: l), selection: $provider) {
                        ForEach(LLMProvider.allCases) { p in
                            Text(p.displayName(in: l)).tag(p)
                        }
                    }
                    .onChange(of: provider) { _, next in
                        guard !suppressProviderChange else { return }
                        baseURL = next.defaultBaseURL
                        model = ""
                        apiKey = KeychainVault.read(next.keychainAccount)
                        fetchedModels = []
                        invalidateVerification()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(provider.requiresAPIKey ? "API Key" : tr("API Key（可选）", en: "API Key (Optional)", in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        SecureField(provider.keyPlaceholder, text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .font(.footnote.monospaced())
                            .onChange(of: apiKey) { _, _ in invalidateVerification() }
                    }

                    if provider.showsBaseURLByDefault || baseURL != provider.defaultBaseURL {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tr("接口地址 (Base URL)", en: "Base URL", in: l))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextField(provider.defaultBaseURL, text: $baseURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .submitLabel(.done)
                                .font(.footnote.monospaced())
                                .onChange(of: baseURL) { _, _ in invalidateVerification() }
                        }
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tr("模型名称", en: "Model ID", in: l))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextField(tr("输入模型 ID 或点击右侧拉取", en: "Enter model ID or tap Fetch", in: l), text: $model)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .font(.subheadline.monospaced())
                                .onChange(of: model) { _, _ in invalidateVerification() }
                        }

                        if !fetchedModels.isEmpty {
                            Menu {
                                ForEach(fetchedModels.prefix(60), id: \.self) { m in
                                    Button(m) {
                                        model = m
                                        invalidateVerification()
                                    }
                                }
                            } label: {
                                Image(systemName: "list.bullet.circle")
                                    .font(.title3)
                                    .foregroundStyle(Color.jade)
                            }
                        }

                        Button {
                            fetchModels()
                        } label: {
                            if isFetchingModels {
                                ProgressView().controlSize(.mini)
                            } else {
                                Text(tr("拉取", en: "Fetch", in: l))
                                    .font(.caption.weight(.medium))
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    TextField(tr("显示名称（可选）", en: "Display Name (Optional)", in: l), text: $name)
                        .submitLabel(.done)
                }

                Section(tr("常用参数", en: "Common Settings", in: l)) {
                    Picker(tr("思考等级", en: "Thinking Level", in: l), selection: $thinkingLevel) {
                        ForEach(LLMThinkingLevel.allCases) { lvl in
                            Text(lvl.title(in: l)).tag(lvl)
                        }
                    }
                    .onChange(of: thinkingLevel) { _, _ in invalidateVerification() }

                    Toggle(tr("Token 计数器", en: "Token Counter", in: l), isOn: $showTokenUsage)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Temperature")
                            Spacer()
                            Text(String(format: "%.2f", temperature))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $temperature, in: 0...1.5, step: 0.05)
                            .onChange(of: temperature) { _, _ in invalidateVerification() }
                    }

                    Stepper(value: $maxTokens, in: 256...16384, step: 256) {
                        HStack {
                            Text("Max Tokens")
                            Spacer()
                            Text("\(maxTokens)")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onChange(of: maxTokens) { _, _ in invalidateVerification() }
                }

                Section {
                    DisclosureGroup(tr("高级参数与 JSON 配置", en: "Advanced API Params & JSON", in: l), isExpanded: $showAdvanced) {
                        if !provider.showsBaseURLByDefault {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tr("自定义接口地址 (Base URL)", en: "Custom Base URL", in: l))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                TextField(provider.defaultBaseURL, text: $baseURL)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .keyboardType(.URL)
                                    .font(.caption.monospaced())
                                    .onChange(of: baseURL) { _, _ in invalidateVerification() }
                            }
                        }

                        Toggle("Top P", isOn: $useTopP)
                            .onChange(of: useTopP) { _, _ in invalidateVerification() }
                        if useTopP {
                            HStack {
                                Slider(value: $topP, in: 0.05...1.0, step: 0.05)
                                Text(String(format: "%.2f", topP)).font(.caption.monospacedDigit())
                            }
                            .onChange(of: topP) { _, _ in invalidateVerification() }
                        }

                        Toggle("Frequency Penalty", isOn: $useFreqPenalty)
                            .onChange(of: useFreqPenalty) { _, _ in invalidateVerification() }
                        if useFreqPenalty {
                            HStack {
                                Slider(value: $freqPenalty, in: -2.0...2.0, step: 0.1)
                                Text(String(format: "%.1f", freqPenalty)).font(.caption.monospacedDigit())
                            }
                            .onChange(of: freqPenalty) { _, _ in invalidateVerification() }
                        }

                        Toggle("Presence Penalty", isOn: $usePresPenalty)
                            .onChange(of: usePresPenalty) { _, _ in invalidateVerification() }
                        if usePresPenalty {
                            HStack {
                                Slider(value: $presPenalty, in: -2.0...2.0, step: 0.1)
                                Text(String(format: "%.1f", presPenalty)).font(.caption.monospacedDigit())
                            }
                            .onChange(of: presPenalty) { _, _ in invalidateVerification() }
                        }

                        Stepper(value: $timeoutSeconds, in: 15...240, step: 15) {
                            HStack {
                                Text(tr("请求超时", en: "Timeout", in: l))
                                Spacer()
                                Text("\(timeoutSeconds)s").monospacedDigit().foregroundStyle(.secondary)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(tr("自定义 Headers (JSON 对象)", en: "Custom Headers (JSON Object)", in: l))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextEditor(text: $customHeadersJSON)
                                .font(.caption.monospaced())
                                .frame(minHeight: 54)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .onChange(of: customHeadersJSON) { _, _ in invalidateVerification() }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(tr("额外 Body 参数 (JSON 对象)", en: "Extra Body Parameters (JSON Object)", in: l))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextEditor(text: $extraBodyJSON)
                                .font(.caption.monospaced())
                                .frame(minHeight: 68)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .onChange(of: extraBodyJSON) { _, _ in invalidateVerification() }
                        }

                        if let err = jsonValidationError {
                            Label(err, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.red)
                        }
                    }
                } header: {
                    Text(tr("高级参数", en: "Advanced", in: l))
                }

                // Mandatory Verification Section
                Section {
                    Button {
                        runVerification()
                    } label: {
                        HStack {
                            Spacer()
                            if isVerifying {
                                ProgressView().controlSize(.small)
                                Text(tr("正在验证连接…", en: "Verifying...", in: l))
                            } else if isVerified {
                                Image(systemName: "checkmark.seal.fill")
                                Text(tr("验证通过", en: "Verified", in: l))
                            } else {
                                Image(systemName: "bolt.shield")
                                Text(tr("验证连接", en: "Verify Connection", in: l))
                            }
                            Spacer()
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isVerified ? .green : .jade)
                    .disabled(isVerifying || model.clean.isEmpty || jsonValidationError != nil || (provider.requiresAPIKey && apiKey.clean.isEmpty))

                    if let msg = verifySuccessMessage {
                        Label(msg, systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                    if let err = verifyErrorMessage {
                        Label(err, systemImage: "xmark.octagon.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(existing == nil
                             ? tr("添加 AI 回答模型", en: "Add AI Model", in: l)
                             : tr("编辑 AI 回答模型", en: "Edit AI Model", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("取消", en: "Cancel", in: l)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? tr("添加", en: "Add", in: l) : tr("保存", en: "Save", in: l)) {
                        saveProfile()
                    }
                    .disabled(!isVerified)
                }
            }
        }
        .onAppear {
            WindowKeyboardDismissController.shared.installOnAllWindows()
            if let existing {
                suppressProviderChange = true
                name = existing.name
                provider = existing.provider
                baseURL = existing.baseURL
                model = existing.model
                apiKey = KeychainVault.read(existing.provider.keychainAccount)
                thinkingLevel = existing.thinkingLevel
                showTokenUsage = existing.showTokenUsage
                temperature = existing.temperature
                maxTokens = existing.maxTokens
                if let p = existing.advanced.topP { useTopP = true; topP = p }
                if let f = existing.advanced.frequencyPenalty { useFreqPenalty = true; freqPenalty = f }
                if let pr = existing.advanced.presencePenalty { usePresPenalty = true; presPenalty = pr }
                timeoutSeconds = existing.advanced.timeoutSeconds
                customHeadersJSON = existing.advanced.customHeadersJSON
                extraBodyJSON = existing.advanced.extraBodyJSON
                isVerified = existing.isVerified
                DispatchQueue.main.async { suppressProviderChange = false }
            } else {
                apiKey = KeychainVault.read(provider.keychainAccount)
            }
        }
    }

    private func invalidateVerification() {
        isVerified = false
        verifySuccessMessage = nil
    }

    private func fetchModels() {
        isFetchingModels = true
        verifyErrorMessage = nil
        let p = provider
        let url = baseURL
        let key = apiKey
        Task {
            defer { isFetchingModels = false }
            do {
                let list = try await LLMClient.fetchModels(provider: p, baseURL: url, apiKey: key)
                fetchedModels = list
                if model.clean.isEmpty, let first = list.first {
                    model = first
                }
            } catch {
                verifyErrorMessage = error.localizedDescription
            }
        }
    }

    private func runVerification() {
        isVerifying = true
        verifyErrorMessage = nil
        verifySuccessMessage = nil
        let p = provider
        let url = baseURL
        let m = model
        let key = apiKey
        let temp = temperature
        let adv = builtAdvanced
        Task {
            defer { isVerifying = false }
            do {
                let res = try await LLMClient.verify(
                    provider: p,
                    baseURL: url,
                    model: m,
                    apiKey: key,
                    temperature: temp,
                    advanced: adv
                )
                isVerified = true
                verifySuccessMessage = trf(
                    "连接成功（{0} ms），可点击右上角保存。",
                    en: "Verified in {0} ms. Ready to save.",
                    "\(res.latencyMs)",
                    in: session.lang
                )
            } catch {
                isVerified = false
                verifyErrorMessage = error.localizedDescription
            }
        }
    }

    private func saveProfile() {
        guard isVerified else { return }
        if !apiKey.clean.isEmpty {
            try? KeychainVault.write(apiKey.clean, for: provider.keychainAccount)
        }
        let profile = LLMProfile(
            id: existing?.id ?? UUID(),
            name: name.clean,
            provider: provider,
            baseURL: baseURL.clean.isEmpty ? provider.defaultBaseURL : baseURL.clean,
            model: model.clean,
            thinkingLevel: thinkingLevel,
            showTokenUsage: showTokenUsage,
            maxTokens: maxTokens,
            temperature: temperature,
            advanced: builtAdvanced,
            isVerified: true
        )
        session.saveVerifiedLLMProfile(profile, activate: true)
        dismiss()
    }
}

// MARK: - 3. Multi-Provider Online / LAN AI Translation Settings (Shared API Keys, Fixed Prompt!)

struct OnlineTranslatorSettingsView: View {
    @ObservedObject var session: TranslateSession
    @Environment(\.dismiss) private var dismiss
    @State private var showThirdPartyNotice = false

    @State private var provider: LLMProvider = .ollama
    @State private var baseURL = LLMProvider.ollama.defaultBaseURL
    @State private var apiKey = ""
    @State private var model = ""
    @State private var temperature: Double = 0.2
    @State private var showAdvanced = false
    @State private var timeoutSeconds: Int = 30
    @State private var customHeadersJSON = ""
    @State private var extraBodyJSON = ""

    @State private var isVerified = false
    @State private var isVerifying = false
    @State private var verifySuccessMessage: String?
    @State private var verifyErrorMessage: String?
    @State private var fetchedModels = [String]()
    @State private var isFetchingModels = false
    @State private var suppressProviderChange = false

    private var builtAdvanced: LLMAdvancedParams {
        LLMAdvancedParams(
            timeoutSeconds: timeoutSeconds,
            customHeadersJSON: customHeadersJSON,
            extraBodyJSON: extraBodyJSON
        )
    }

    var body: some View {
        let l = session.lang
        Form {
            if !session.settings.llmProfiles.isEmpty {
                Section {
                    Menu {
                        ForEach(session.settings.llmProfiles) { profile in
                            Button("\(profile.provider.displayName(in: l)) · \(profile.model)") {
                                suppressProviderChange = true
                                provider = profile.provider
                                baseURL = profile.effectiveBaseURL
                                apiKey = KeychainVault.read(profile.provider.keychainAccount)
                                model = profile.model
                                isVerified = false
                                verifySuccessMessage = nil
                                DispatchQueue.main.async { suppressProviderChange = false }
                            }
                        }
                    } label: {
                        Label(tr("从已验证的 AI 回答模型一键同步", en: "Sync from a Verified AI Q&A Model", in: l), systemImage: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.medium))
                    }
                }
            }

            Section(tr("翻译供应商与模型", en: "Provider & Model", in: l)) {
                Picker(tr("供应商", en: "Provider", in: l), selection: $provider) {
                    ForEach(LLMProvider.allCases) { p in
                        Text(p.displayName(in: l)).tag(p)
                    }
                }
                .onChange(of: provider) { _, next in
                    guard !suppressProviderChange else { return }
                    baseURL = next.defaultBaseURL
                    apiKey = OpenAICompatibleTranslator.sharedAPIKey(for: next)
                    model = ""
                    fetchedModels = []
                    isVerified = false
                    verifySuccessMessage = nil
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(provider.requiresAPIKey ? "API Key" : tr("API Key（可选）", en: "API Key (Optional)", in: l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    SecureField(provider.keyPlaceholder, text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .font(.footnote.monospaced())
                        .onChange(of: apiKey) { _, _ in isVerified = false }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("接口地址 (Base URL)", en: "Base URL", in: l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField(provider.defaultBaseURL, text: $baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.done)
                        .font(.footnote.monospaced())
                        .onChange(of: baseURL) { _, _ in isVerified = false }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("翻译模型名称", en: "Translation Model", in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField(tr("输入模型 ID 或点击右侧拉取", en: "Enter model ID or tap Fetch", in: l), text: $model)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .font(.subheadline.monospaced())
                            .onChange(of: model) { _, _ in isVerified = false }
                    }

                    if !fetchedModels.isEmpty {
                        Menu {
                            ForEach(fetchedModels.prefix(60), id: \.self) { m in
                                Button(m) {
                                    model = m
                                    isVerified = false
                                }
                            }
                        } label: {
                            Image(systemName: "list.bullet.circle")
                                .font(.title3)
                                .foregroundStyle(Color.jade)
                        }
                    }

                    Button {
                        fetchModels()
                    } label: {
                        if isFetchingModels {
                            ProgressView().controlSize(.mini)
                        } else {
                            Text(tr("拉取", en: "Fetch", in: l))
                                .font(.caption.weight(.medium))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Section {
                DisclosureGroup(tr("高级参数与 JSON", en: "Advanced Params & JSON", in: l), isExpanded: $showAdvanced) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Temperature")
                            Spacer()
                            Text(String(format: "%.2f", temperature)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        Slider(value: $temperature, in: 0...1.0, step: 0.05)
                            .onChange(of: temperature) { _, _ in isVerified = false }
                    }

                    Stepper(value: $timeoutSeconds, in: 10...120, step: 5) {
                        HStack {
                            Text(tr("请求超时", en: "Timeout", in: l))
                            Spacer()
                            Text("\(timeoutSeconds)s").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("自定义 Headers (JSON)", en: "Custom Headers (JSON)", in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextEditor(text: $customHeadersJSON)
                            .font(.caption.monospaced())
                            .frame(minHeight: 48)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: customHeadersJSON) { _, _ in isVerified = false }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("额外 Body (JSON)", en: "Extra Body (JSON)", in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextEditor(text: $extraBodyJSON)
                            .font(.caption.monospaced())
                            .frame(minHeight: 56)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: extraBodyJSON) { _, _ in isVerified = false }
                    }
                }
            }

            Section {
                Button {
                    verifyAndSave()
                } label: {
                    HStack {
                        Spacer()
                        if isVerifying {
                            ProgressView().controlSize(.small)
                            Text(tr("正在验证连接…", en: "Verifying...", in: l))
                        } else if isVerified {
                            Image(systemName: "checkmark.seal.fill")
                            Text(tr("验证通过并已保存", en: "Verified & Saved", in: l))
                        } else {
                            Image(systemName: "bolt.shield")
                            Text(tr("验证连接并保存", en: "Verify & Save", in: l))
                        }
                        Spacer()
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(isVerified ? .green : .jade)
                .disabled(isVerifying || model.clean.isEmpty || (provider.requiresAPIKey && apiKey.clean.isEmpty))

                if let msg = verifySuccessMessage {
                    Label(msg, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
                if let err = verifyErrorMessage {
                    Label(err, systemImage: "xmark.octagon.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            // First setup only: explain that text leaves the device before anything is configured.
            if session.settings.onlineTranslator.model.clean.isEmpty { showThirdPartyNotice = true }
        }
        .alert(
            tr("使用外部 AI 翻译", en: "Use External AI Translation", in: l),
            isPresented: $showThirdPartyNotice
        ) {
            Button(tr("我已了解，继续设置", en: "I Understand, Continue", in: l)) {}
            Button(tr("取消", en: "Cancel", in: l), role: .cancel) { dismiss() }
        } message: {
            Text(tr("使用联网或局域网 AI 翻译时，您需要翻译的转录与文本内容会发送给您配置的第三方服务（如 OpenAI、Anthropic、Gemini 或自建服务器），并受其隐私政策约束。Apple 翻译与本地模型则完全在设备上运行。",
                    en: "With online or LAN AI translation, the transcripts and text you translate are sent to the third-party service you configure (e.g. OpenAI, Anthropic, Gemini or your own server) and are subject to its privacy policy. Apple Translate and local models run entirely on your device.",
                    in: l))
        }
        .navigationTitle(tr("AI 联网 / 局域网翻译", en: "Online / LAN AI Translate", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            WindowKeyboardDismissController.shared.installOnAllWindows()
            suppressProviderChange = true
            let cfg = session.settings.onlineTranslator
            provider = cfg.provider
            baseURL = cfg.effectiveBaseURL
            model = cfg.model
            temperature = cfg.temperature
            timeoutSeconds = cfg.advanced.timeoutSeconds
            customHeadersJSON = cfg.advanced.customHeadersJSON
            extraBodyJSON = cfg.advanced.extraBodyJSON
            isVerified = cfg.isVerified
            apiKey = OpenAICompatibleTranslator.sharedAPIKey(for: cfg.provider)
            DispatchQueue.main.async { suppressProviderChange = false }
        }
    }

    private func fetchModels() {
        isFetchingModels = true
        verifyErrorMessage = nil
        let p = provider
        let url = baseURL
        let key = apiKey
        Task {
            defer { isFetchingModels = false }
            do {
                let list = try await OpenAICompatibleTranslator.fetchModels(provider: p, baseURL: url, apiKey: key)
                fetchedModels = list
                if model.clean.isEmpty, let first = list.first {
                    model = first
                }
            } catch {
                verifyErrorMessage = error.localizedDescription
            }
        }
    }

    private func verifyAndSave() {
        isVerifying = true
        verifyErrorMessage = nil
        verifySuccessMessage = nil
        let cfg = OnlineTranslatorConfig(
            provider: provider,
            baseURL: baseURL.clean.isEmpty ? provider.defaultBaseURL : baseURL.clean,
            model: model.clean,
            temperature: temperature,
            advanced: builtAdvanced,
            isVerified: false
        )
        let key = apiKey.clean
        Task {
            defer { isVerifying = false }
            do {
                let res = try await OpenAICompatibleTranslator.verify(config: cfg, apiKey: key)
                if !key.isEmpty {
                    try? KeychainVault.write(key, for: cfg.provider.keychainAccount)
                }
                var saved = cfg
                saved.isVerified = true
                session.settings.onlineTranslator = saved
                isVerified = true
                verifySuccessMessage = trf("验证通过（{0} ms），已保存。", en: "Verified in {0} ms and saved.", "\(res.latencyMs)", in: session.lang)
            } catch {
                isVerified = false
                verifyErrorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - 4. Customizable AI Assistant Quick Prompts Editor

struct QuickPromptsSettingsView: View {
    @ObservedObject var session: TranslateSession
    @State private var editingPrompt: QuickPrompt?
    @State private var showAddPrompt = false

    private var prompts: [QuickPrompt] {
        session.settings.effectiveQuickPrompts
    }

    var body: some View {
        let l = session.lang
        List {
            Section {
                ForEach(prompts) { prompt in
                    Button {
                        editingPrompt = prompt
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: prompt.symbolName)
                                    .foregroundStyle(Color.jade)
                                Text(prompt.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                            }
                            Text(prompt.instruction)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        .padding(.vertical, 3)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    var current = prompts
                    current.remove(atOffsets: offsets)
                    session.settings.customQuickPrompts = current.isEmpty ? nil : current
                }
                .onMove { from, to in
                    var current = prompts
                    current.move(fromOffsets: from, toOffset: to)
                    session.settings.customQuickPrompts = current
                }
            } header: {
                Text(tr("快捷提问指令（点击编辑）", en: "Quick Prompts (Tap to Edit)", in: l))
            }

            Section {
                Button(role: .destructive) {
                    session.resetQuickPromptsToDefault()
                } label: {
                    Label(tr("恢复默认预设指令", en: "Reset to Default Prompts", in: l), systemImage: "arrow.counterclockwise")
                }
            }
        }
        .navigationTitle(tr("自定义预设指令", en: "Custom Quick Prompts", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                EditButton()
                Button {
                    showAddPrompt = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showAddPrompt) {
            QuickPromptEditorSheet(session: session, existing: nil)
        }
        .sheet(item: $editingPrompt) { item in
            QuickPromptEditorSheet(session: session, existing: item)
        }
    }
}

private struct QuickPromptEditorSheet: View {
    @ObservedObject var session: TranslateSession
    let existing: QuickPrompt?
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var symbolName = "sparkles"
    @State private var instruction = ""

    private let symbolOptions = [
        "sparkles", "text.badge.checkmark", "bubble.left.and.text.bubble.right",
        "lightbulb", "checklist", "doc.text.magnifyingglass", "questionmark.bubble",
        "wand.and.stars", "globe", "bolt"
    ]

    var body: some View {
        let l = session.lang
        NavigationStack {
            Form {
                Section(tr("按钮标题与图标", en: "Title & Icon", in: l)) {
                    TextField(tr("例如：提炼核心结论", en: "e.g., Extract Decisions", in: l), text: $title)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(symbolOptions, id: \.self) { sym in
                                Button {
                                    symbolName = sym
                                } label: {
                                    Image(systemName: sym)
                                        .font(.body)
                                        .frame(width: 34, height: 34)
                                        .background(symbolName == sym ? Color.jade.opacity(0.20) : Color.elevatedSurface, in: Circle())
                                        .foregroundStyle(symbolName == sym ? Color.jade : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section(tr("发送给 AI 的提示词内容", en: "Prompt Instruction", in: l)) {
                    TextEditor(text: $instruction)
                        .frame(minHeight: 120)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(existing == nil
                             ? tr("新增预设指令", en: "New Quick Prompt", in: l)
                             : tr("编辑预设指令", en: "Edit Quick Prompt", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("取消", en: "Cancel", in: l)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("保存", en: "Save", in: l)) {
                        var list = session.settings.effectiveQuickPrompts
                        let next = QuickPrompt(
                            id: existing?.id ?? UUID(),
                            title: title.clean,
                            symbolName: symbolName,
                            instruction: instruction.clean,
                            isSummary: existing?.isSummary ?? false
                        )
                        if let idx = list.firstIndex(where: { $0.id == next.id }) {
                            list[idx] = next
                        } else {
                            list.append(next)
                        }
                        session.settings.customQuickPrompts = list
                        dismiss()
                    }
                    .disabled(title.clean.isEmpty || instruction.clean.isEmpty)
                }
            }
        }
        .onAppear {
            WindowKeyboardDismissController.shared.installOnAllWindows()
            if let existing {
                title = existing.title
                symbolName = existing.symbolName
                instruction = existing.instruction
            }
        }
    }
}


/// "Apple On-Device Model" choice for AI Q&A: built into Apple Intelligence devices, no download.
/// Shows why it can't be used when the device / OS / setting doesn't allow it.
struct AppleIntelligenceQARow: View {
    @ObservedObject var session: TranslateSession
    let lang: AppLanguage

    var body: some View {
        let status = AppleIntelligenceEngine.status
        let isSelected = session.isUsingAppleIntelligenceForQA
        Button {
            session.selectAppleIntelligenceForQA()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.jade : Color.secondary.opacity(status.isAvailable ? 0.45 : 0.25))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(tr("Apple 本地模型", en: "Apple On-Device Model", in: lang))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(status.isAvailable ? .primary : .secondary)
                        Image(systemName: "apple.intelligence")
                            .font(.caption)
                            .foregroundStyle(Color.jade)
                    }
                    Text(status.isAvailable
                         ? tr("Apple 智能内置模型，无需下载，完全离线", en: "Built into Apple Intelligence — no download, fully offline", in: lang)
                         : status.message(in: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!status.isAvailable)
    }
}
