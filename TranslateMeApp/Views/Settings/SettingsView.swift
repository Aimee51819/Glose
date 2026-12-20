import SwiftUI
import UIKit
import TranslateCore

struct SettingsView: View {
    @ObservedObject var session: TranslateSession
    #if DEBUG
    @ObservedObject private var screenshotDriver = ScreenshotCaptureDriver.shared
    #endif
    @State private var showAdvanced = false
    @State private var selectedLocalModel: LocalAIModelID = .hyMT3

    var body: some View {
        let l = session.lang
        let nemotronPartial: PartialDownloadProgress? = (!session.nemotronInstalled && session.nemotronIncompleteBytes > 0)
            ? PartialDownloadProgress(writtenBytes: session.nemotronIncompleteBytes, expectedBytes: 620_000_000)
            : nil

        Form {
            // 1. Local Models (Zero bundled weights; installed & paused/incomplete models displayed directly, swipe-left to delete!)
            // 1a. Speech recognition models
            Section {
                ModelDownloadRow(
                    title: "Nemotron 3.5 · Core ML",
                    subtitle: ASREngine.nemotron.introduction(in: l) + tr("（下载约 600 MB）", en: " (~600 MB download)", in: l),
                    installed: session.nemotronInstalled,
                    installedBytes: session.nemotronSizeBytes,
                    isDownloading: session.nemotronDownloading,
                    progress: session.nemotronProgress,
                    stage: session.nemotronStage,
                    isLoaded: session.nemotronLoaded,
                    lang: l,
                    incompleteProgress: nemotronPartial,
                    onDownload: {
                        DownloadGate.shared.confirm(spec: ASREngine.nemotron.spec) { session.downloadNemotron() }
                    },
                    onCancel: { session.cancelNemotronDownload() },
                    pressure: SystemPressure.of(.nemotron)
                )
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if session.nemotronInstalled || session.nemotronIncompleteBytes > 0 || session.nemotronDownloading {
                        Button(role: .destructive) {
                            session.deleteNemotron()
                        } label: {
                            Label(tr("删除", en: "Delete", in: l), systemImage: "trash")
                        }
                    }
                }

                // One fixed row per non-streaming speech model (NonStreamingModels registry).
                ForEach(ASREngine.nonStreamingCases.filter { !$0.isAlternativeBuild }) { engine in
                    NonStreamingModelSettingsRow(session: session, engine: engine, lang: l)
                }
                // Other builds of the same models (folded by default).
                DisclosureGroup(tr("其他模型", en: "Other Models", in: l)) {
                    ForEach(ASREngine.nonStreamingCases.filter(\.isAlternativeBuild)) { engine in
                        NonStreamingModelSettingsRow(session: session, engine: engine, lang: l)
                    }
                }
            } header: {
                Text(tr("语音识别模型", en: "Speech Recognition Models", in: l))
            }

            // 1b. AI (LLM) models: translation and Q&A
            Section {
                if AppleIntelligenceEngine.status.isEligible {
                    AppleIntelligenceStatusRow(lang: l)
                }

                // One fixed row per local AI model, always in the same order. Rows never appear, disappear or
                // move while downloads start / finish / fail — List row-count changes racing with download state
                // updates crashed UICollectionView ("invalid number of items in section").
                ForEach(LocalAIModelID.allCases) { model in
                    let isInstalled = session.installedLocalModels.contains(model)
                    let hasVision = session.installedLocalVisionModels.contains(model)
                    let partial = session.incompleteLocalModels[model]
                    let isDownloading = session.downloadingLocalModel == model
                    let needsVisionUpgrade = isInstalled && model.supportsVision && !hasVision
                    let lowRAMWarning = !isInstalled && model.spec.minMemoryGB.map { MemoryGuard.isBelow(gigabytes: $0) } == true
                    let startDownload = { DownloadGate.shared.confirm(spec: model.spec) { session.downloadLocalModel(model) } }
                    VStack(alignment: .leading, spacing: 6) {
                        ModelDownloadRow(
                            title: model.displayName,
                            subtitle: model.subtitle(in: l),
                            installed: isInstalled,
                            installedBytes: session.localModelSizes[model] ?? 0,
                            isDownloading: isDownloading,
                            progress: isDownloading ? session.hyMTProgress : 0,
                            stage: isDownloading ? session.hyMTStage : "",
                            isLoaded: session.loadedLocalModel == model,
                            lang: l,
                            visionReady: isInstalled ? hasVision : model.supportsVision,
                            incompleteProgress: partial,
                            extraActionTitle: needsVisionUpgrade
                                ? (partial != nil ? tr("继续下载", en: "Resume", in: l) : tr("下载视觉", en: "Add Vision", in: l))
                                : nil,
                            onExtraAction: needsVisionUpgrade ? { DownloadGate.shared.confirm(spec: model.spec) { session.downloadLocalModel(model) } } : nil,
                            onDownload: startDownload,
                            onCancel: { session.cancelLocalModelDownload() },
                            onUnload: { session.unloadHyMTNow() },
                            pressure: SystemPressure.of(model)
                        )
                        if lowRAMWarning && partial == nil && !isDownloading {
                            Label(
                                trf(
                                    "当前设备系统内存小于 8 GB（约 {0} GB），不建议使用该本地 AI 模型（未经测试，可能无法正常工作）。",
                                    en: "This device has under 8 GB RAM (~{0} GB). This local AI model is untested here and may not work properly.",
                                    "\(MemoryGuard.physicalMemoryGB)",
                                    in: l
                                ),
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .font(.caption2)
                            .foregroundStyle(.orange)
                        }
                    }
                    .id(model)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if isInstalled || partial != nil || isDownloading {
                            Button(role: .destructive) {
                                session.deleteLocalModel(model)
                            } label: {
                                Label(tr("删除", en: "Delete", in: l), systemImage: "trash")
                            }
                        }
                    }
                }

                if !session.orderedInstalledLocalModels.isEmpty {
                    Picker(tr("本地翻译模型", en: "Local Translation Model", in: l), selection: $session.settings.localTranslationModel) {
                        ForEach(session.orderedInstalledLocalModels) { model in
                            Text(model.displayName).tag(model)
                        }
                    }
                    .disabled(session.isRecording)

                    HStack {
                        if session.isLiveLocalTranslationLockActive {
                            Text(tr("本地问答模型", en: "Local Q&A Model", in: l))
                            Spacer()
                            HStack(spacing: 4) {
                                Image(systemName: "lock.fill")
                                    .font(.caption2)
                                Text(session.effectiveLocalQAModel.displayName)
                                    .font(.subheadline)
                            }
                            .foregroundStyle(.secondary)
                        } else {
                            Picker(tr("本地问答模型", en: "Local Q&A Model", in: l), selection: $session.settings.localQAModel) {
                                ForEach(session.orderedInstalledLocalModels) { model in
                                    Text(model.displayName).tag(model)
                                }
                            }
                        }
                    }
                }

                if ModelDownloadEndpoint.isMainlandChinaRegion || session.lang == .zh {
                    Picker(tr("模型下载源", en: "Download Source", in: l), selection: $session.settings.modelDownloadSource) {
                        ForEach(ModelDownloadSource.allCases) { src in
                            Text(src.title(in: l)).tag(src)
                        }
                    }
                }
            } header: {
                Text(tr("AI 大模型", en: "AI Models", in: l))
            }

            // 2. Unified AI Translation & Transcription Settings
            Section {
                Picker(tr("默认声音源", en: "Default Audio Source", in: l), selection: $session.settings.audioSource) {
                    ForEach(AudioInputSource.allCases) { src in
                        Label(src.title(in: l), systemImage: src.symbolName).tag(src)
                    }
                }
                Picker(tr("默认转录引擎", en: "ASR Engine", in: l), selection: $session.settings.asrEngine) {
                    ForEach(ASREngine.selectableCases) { engine in
                        Text(engine.title(in: l)).tag(engine)
                    }
                }
                HybridModeToggle(session: session, lang: l)
                    .task { await session.refreshHybridAvailability() }
                if session.settings.liveNonStreamingEngine?.supportsCleanTranscript == true {
                    CleanTranscriptToggle(isOn: $session.settings.cleanTranscript, lang: l)
                }
                SpeechLanguageFormRow(title: tr("语音语言", en: "Speech Locale", in: l), selection: $session.settings.speechLocale, engine: session.settings.asrEngine, lang: l)
                Picker(tr("默认翻译方式", en: "Translator", in: l), selection: $session.settings.translatorCategory) {
                    ForEach(TranslatorCategory.allCases) { cat in
                        Text(cat.title(in: l)).tag(cat)
                    }
                }
                if session.settings.translatorCategory == .ai {
                    Picker(tr("AI 翻译引擎", en: "AI Translation Backend", in: l), selection: $session.settings.effectiveAIBackend) {
                        ForEach(session.selectableAIBackends) { backend in
                            Text(backend.title(in: l)).tag(backend)
                        }
                    }
                    if session.settings.effectiveAIBackend == .appleIntelligence
                        && !AppleIntelligenceEngine.supports(languageCode: session.settings.targetLanguage) {
                        Label(trf("{0} 不支持当前的目标语言，请改用其他翻译方式。", en: "{0} doesn\'t support this target language. Choose another translator.", AppleIntelligenceEngine.name(in: l), in: l), systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if session.settings.effectiveAIBackend == .localHyMT && !session.orderedInstalledLocalModels.isEmpty {
                        Picker(tr("本地翻译模型", en: "Local Translation Model", in: l), selection: $session.settings.localTranslationModel) {
                            ForEach(session.orderedInstalledLocalModels) { model in
                                Text(model.displayName).tag(model)
                            }
                        }
                        .disabled(session.isRecording)
                    }
                }
                if session.settings.translatorEngine != .off {
                    TargetLanguageFormRow(
                        selection: $session.settings.targetLanguage,
                        allowCustom: session.settings.translatorCategory == .ai,
                        lang: l
                    )
                }
                Toggle(tr("译文逐句换行", en: "Line Break Between Translated Sentences", in: l), isOn: $session.settings.translationLineBreaks)
                NavigationLink {
                    FavoriteLanguagesSettingsView(lang: l)
                } label: {
                    Label(tr("常用语言", en: "Common Languages", in: l), systemImage: "star.bubble")
                }
            } header: {
                Text(tr("转录与翻译", en: "Transcription & Translation", in: l))
            }

            // 3. AI Models (Q&A + Online/LAN AI Translation + Custom Prompts)
            Section {
                NavigationLink {
                    LLMModelsSettingsView(session: session)
                } label: {
                    HStack {
                        Label(tr("AI 回答模型", en: "AI Q&A Model", in: l), systemImage: "sparkles")
                        Spacer()
                        if let activeName = session.activeQAModelShortName {
                            Text(activeName)
                                .font(.caption.monospaced())
                                .foregroundStyle(Color.jade)
                                .lineLimit(1)
                        } else {
                            Text(tr("未添加", en: "Not Set", in: l))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                NavigationLink {
                    OnlineTranslatorSettingsView(session: session)
                } label: {
                    HStack {
                        Label(tr("AI 联网 / 局域网翻译", en: "Online / LAN AI Translate", in: l), systemImage: "globe.badge.chevron.backward")
                        Spacer()
                        let cfg = session.settings.onlineTranslator
                        if !cfg.model.clean.isEmpty {
                            Text("\(cfg.provider.rawValue) · \(cfg.model)")
                                .font(.caption)
                                .foregroundStyle(cfg.isVerified ? Color.jade : .secondary)
                                .lineLimit(1)
                        } else {
                            Text(tr("未配置", en: "Not Set", in: l))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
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
            } header: {
                Text(tr("AI 模型与在线翻译", en: "AI Models & Online Translation", in: l))
            }

            // 4. iOS Memory Protection & Audio Session
            Section {
                HStack {
                    Text(tr("当前应用内存占用", en: "Current App Memory", in: l))
                    Spacer()
                    Text("\(session.memory.footprintMB) MB")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(tr("系统可用内存余量", en: "Available Memory Headroom", in: l))
                    Spacer()
                    Text("\(session.memory.availableMB) MB")
                        .monospacedDigit()
                        .foregroundStyle(session.memory.pressure == .normal ? Color.jade : Color.orange)
                }
                Toggle(tr("切后台自动卸载本地 AI 翻译模型", en: "Unload Local AI Translator in Background", in: l), isOn: $session.settings.autoUnloadHyMTInBackground)
                Toggle(tr("转录/翻译期间不自动息屏", en: "Keep Screen Awake During Live Session", in: l), isOn: $session.settings.keepScreenAwakeDuringSession)
                Toggle(tr("启用硬件人声突出（Voice Processing）", en: "Enable Voice Processing DSP", in: l), isOn: $session.settings.enableVoiceProcessing)
            } header: {
                Text(tr("内存防杀与音频", en: "Memory & Audio Protection", in: l))
            }

            // 5. General (10 Languages), Collapsible Advanced Settings, About & Open-Source Licenses
            Section(tr("通用与关于", en: "General & About", in: l)) {
                ThemeSwatchRow(selection: $session.settings.appTheme, lang: l)

                Toggle(
                    tr("首页显示翻译切换按钮", en: "Show Translation Switch on Home", in: l),
                    isOn: $session.settings.showHomeTranslationToggle
                )

                NavigationLink {
                    AppLanguagePickerView(selection: $session.settings.uiLanguage, lang: l)
                } label: {
                    HStack {
                        Text(tr("界面语言", en: "App Language", in: l))
                        Spacer()
                        Text(session.settings.uiLanguage.title(in: l))
                            .foregroundStyle(.secondary)
                    }
                }

                #if DEBUG
                // Developer builds only: replay the first-launch experience for manual testing.
                Button {
                    for key in ["hasCompletedOnboarding", "hasShownFirstTranscribeSetup",
                                "hasShownCinemaHint", "hasAskedTranslationUsage",
                                "hasShownSystemAudioGuide"] {
                        UserDefaults.standard.removeObject(forKey: key)
                    }
                    session.settings.showHomeTranslationToggle = true
                    NotificationCenter.default.post(name: .gloseReplayOnboarding, object: nil)
                } label: {
                    Label("开发者：重新显示首次引导", systemImage: "arrow.counterclockwise.circle")
                        .foregroundStyle(.orange)
                }
                #endif

                #if DEBUG
                // Xcode debug builds only (TestFlight and App Review installs carry a sandbox receipt too).
                Button {
                    NotificationCenter.default.post(name: .gloseReplayWhatsNew, object: nil)
                } label: {
                    Label("开发者：重新显示升级欢迎页", systemImage: "sparkles")
                        .foregroundStyle(.orange)
                }
                #endif

                // Collapsed Advanced Settings inside General & About
                DisclosureGroup(tr("高级设置", en: "Advanced Settings", in: l), isExpanded: $showAdvanced) {
                    Label(
                        tr("请勿随意改动，改动容易影响性能与实时翻译体验。", en: "Do not change unless needed—modifying these parameters can impact performance.", in: l),
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.vertical, 2)

                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(tr("保存性能记录", en: "Save Performance Records", in: l),
                               isOn: $session.settings.savePerfRecords)
                            .font(.subheadline)
                        Text(tr("记录每次转录和 AI 调用的温度、内存、识别次数、耗时和实时计算占用，只保存在本机，对系统几乎没有负担。点击实时界面上的温度图标可以随时查看当前状态。",
                                en: "Records heat, memory, recognition passes, timing and compute for every transcription and AI call, on this device only, at almost no cost. Tap the temperature icon on the live screen for the current status anytime.",
                                in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if session.settings.savePerfRecords {
                        Picker(tr("记录保留时间", en: "Keep Records For", in: l), selection: $session.settings.perfRetentionDays) {
                            ForEach([1, 3, 7, 14, 30], id: \.self) { days in
                                Text(trf("{0} 天", en: "{0} days", "\(days)", in: l)).tag(days)
                            }
                        }
                        .font(.subheadline)
                    }
                    NavigationLink {
                        PerfLogView(lang: l)
                    } label: {
                        Label(tr("性能记录", en: "Performance Records", in: l), systemImage: "chart.bar.doc.horizontal")
                            .font(.subheadline)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(tr("过热时自动降载", en: "Ease Off When Hot", in: l),
                               isOn: $session.settings.adaptivePerformance)
                            .font(.subheadline)
                        Text(tr("设备发热时，整句识别模型放慢重新识别的频率，本地 AI 和 Apple 智能翻译只翻译已确认的句子。不影响 Apple 翻译和联网 AI。关闭时按原始节奏运行。",
                                en: "When the device gets hot, whole-utterance speech models re-recognize less often and local AI / Apple Intelligence translation only translates confirmed sentences. Apple Translate and online AI are not affected. Off: original pacing.",
                                in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(tr("严重过热时强制降载", en: "Always Ease Off When Critically Hot", in: l),
                               isOn: $session.settings.forceEaseOffWhenCritical)
                            .font(.subheadline)
                        Text(tr("系统报告严重过热时，即使关闭了上面的自动降载也会降载，避免卡顿或被系统降频。关闭后严重过热也不降载。",
                                en: "When the system reports critical heat, ease off even with the setting above off, to avoid stutters and throttling. Off: never ease off.",
                                in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(tr("严重过热时切换到 Apple 语音和翻译", en: "Switch to Apple When Critically Hot", in: l),
                               isOn: $session.settings.appleFallbackWhenCritical)
                            .font(.subheadline)
                        Text(tr("系统报告严重过热时，如 Apple 语音离线包和 Apple 翻译可用，实时转录和本地 AI 翻译会临时切换为 Apple 的方式（联网 AI 不受影响），降温后自动恢复，切换时会有提示。",
                                en: "When the system reports critical heat, live transcription and on-device AI translation switch to Apple Speech and Apple Translate if available (online AI is not affected), and switch back once the device cools down, with a notice each time.",
                                in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(tr("GPU 识别模型在后台时由 Apple 语音接手", en: "Apple Speech Takes Over GPU Models in the Background", in: l),
                               isOn: $session.settings.gpuSpeechBackgroundAppleTakeover)
                            .font(.subheadline)
                        Text(tr("iOS 不允许在后台使用 GPU。使用 GPU 的识别模型（如 Transcribe 2.0）切到后台时，如已下载 Apple 语音离线包，由 Apple 语音继续转录；否则暂停识别、继续录音，回到前台后自动补上转录。关闭后一律暂停并补录。",
                                en: "iOS doesn't allow GPU work in the background. When a GPU speech model (e.g. Transcribe 2.0) goes to the background, Apple Speech continues if its on-device pack is installed; otherwise recognition pauses while recording continues, and the gap is transcribed when you return. Off: always pause and catch up.",
                                in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(tr("GPU 识别时禁止本地 AI 和 Apple 智能", en: "No On-Device AI with GPU Speech Models", in: l),
                               isOn: $session.settings.blockLocalAIWithGPUSpeech)
                            .font(.subheadline)
                        Text(tr("使用 GPU 运行的识别模型（如 Transcribe 2.0）时，本地 AI 和 Apple 智能的翻译与问答不可选，翻译自动改用 Apple 翻译。关闭后它们会争用 GPU 和内存，可能变慢、发热或因内存不足被系统关闭。",
                                en: "While a GPU speech model (e.g. Transcribe 2.0) is selected, local AI and Apple Intelligence translation and Q&A are unavailable and translation uses Apple Translate. Turning this off makes them share the GPU and memory: slower, hotter, and the system may close the app when memory runs out.",
                                in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(tr("本地 LLM 推理切分阈值", en: "Local LLM Split Threshold", in: l))
                                .font(.subheadline)
                            Spacer()
                            Text("\(session.settings.clampedSoftClauseLimit) " + tr("字", en: "chars", in: l))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(session.settings.clampedSoftClauseLimit) },
                                set: { session.settings.localTranslationSoftLimit = Int($0.rounded()) }
                            ),
                            in: 80...200,
                            step: 10
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(tr("联网 LLM 推理切分阈值", en: "Online LLM Split Threshold", in: l))
                                .font(.subheadline)
                            Spacer()
                            Text("\(session.settings.clampedOnlineSoftClauseLimit) " + tr("字", en: "chars", in: l))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(session.settings.clampedOnlineSoftClauseLimit) },
                                set: { session.settings.onlineTranslationSoftLimit = Int($0.rounded()) }
                            ),
                            in: 80...300,
                            step: 10
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(tr("Nemotron 无新词自动断句", en: "Nemotron Idle Auto-Split", in: l))
                                .font(.subheadline)
                            Spacer()
                            Text("\(Int(session.settings.clampedNemotronIdleSeconds.rounded()))s")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { session.settings.clampedNemotronIdleSeconds },
                                set: { session.settings.nemotronIdleFinalizeSeconds = $0.rounded() }
                            ),
                            in: 2...15,
                            step: 1
                        )
                    }
                }

                LabeledContent("Glose", value: "v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")

                VStack(alignment: .leading, spacing: 5) {
                    Text("Zonghang FU · Made with love in Paris ❤️")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(openSourceTribute(in: l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                    Text(specialThanksTribute(in: l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                    Text("Stand with Jensen.")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.jade)

                    Divider()
                        .padding(.vertical, 3)

                    Text(markdownAttributed(openSourceRepoNotice(in: l)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                        .tint(.jade)

                    Text(markdownAttributed(sisterProjectNotice(in: l)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                        .tint(.jade)
                        .padding(.top, 4)

                    Text(trLegal("本软件采用 GPL-3.0 开源协议发布 · Copyright © 2026 Zonghang FU", en: "Released under the GPL-3.0 License · Copyright © 2026 Zonghang FU", in: l))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
                .padding(.vertical, 3)

                NavigationLink {
                    AboutLicensesView(lang: l)
                } label: {
                    Label(tr("开源许可与法律声明", en: "Open-Source Licenses & Legal Notices", in: l), systemImage: "doc.text")
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .tint(Color.jade)
        .readableContentWidth(760)
        .auroraBackground(intensity: 0.7)
        #if DEBUG
        .navigationDestination(isPresented: $screenshotDriver.showLLMSettings) {
            LLMModelsSettingsView(session: session)
        }
        #endif
        .navigationTitle(tr("设置", en: "Settings", fr: "Réglages", es: "Ajustes", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            selectedLocalModel = session.downloadingLocalModel ?? session.settings.localTranslationModel
            session.refreshModelStates()
            session.refreshMemory()
        }
    }
}

struct AboutLicensesView: View {
    let lang: AppLanguage

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Glose v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                        .font(.headline)
                    Text("Zonghang FU · Made with love in Paris ❤️")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.jade)
                    Text(openSourceTribute(in: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                    Text(specialThanksTribute(in: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                    Text(contributorsThanksTribute(in: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                    Text("Stand with Jensen.")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.jade)
                    Text("Copyright © 2026 Zonghang FU · GPL-3.0 License")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 4)
            }

            Section(trLegal("开源仓库与姐妹项目", en: "Open-Source Repositories", in: lang)) {
                Link(destination: URL(string: "https://github.com/Zonghang-FU/Glose")!) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label("Glose · GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                                .font(.caption)
                                .foregroundStyle(Color.jade)
                        }
                        Text("https://github.com/Zonghang-FU/Glose")
                            .font(.caption2.monospaced())
                            .foregroundStyle(Color.jade)
                        Text(trLegal(
                            "Glose 为完全开源项目，包含 iOS / iPadOS 客户端、端侧语音识别与翻译管线及本地模型管理代码。如果你喜欢本项目，欢迎点亮 Star 或分享给更多人；使用中遇到任何 Bug、兼容性问题或功能建议，欢迎直接在 GitHub Issues 中提交反馈或发起 Pull Request。",
                            en: "Glose is fully open source, including the iOS/iPadOS app, on-device speech & translation pipeline, and local model manager. If you enjoy Glose, please consider starring the repository; bug reports, questions, feature suggestions, and pull requests are always welcome on GitHub Issues.",
                            in: lang
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                    }
                    .padding(.vertical, 3)
                }

                Link(destination: URL(string: "https://github.com/Zonghang-FU/Meeting-Me")!) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label("Meeting Me · macOS", systemImage: "laptopcomputer")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                                .font(.caption)
                                .foregroundStyle(Color.jade)
                        }
                        Text("https://github.com/Zonghang-FU/Meeting-Me")
                            .font(.caption2.monospaced())
                            .foregroundStyle(Color.jade)
                        Text(trLegal(
                            "Glose 与 Meeting Me 为跨平台姐妹项目：Meeting Me 专注于 macOS 原生桌面会议辅助、系统音频实时转译与本地知识库，与 Glose 共享同样的端侧低延迟转译工程理念。",
                            en: "Glose is the iOS/iPadOS sister project to Meeting Me on macOS. Meeting Me brings native macOS desktop meeting assistance, system-audio live translation, and local RAG workflows built on the same local-first real-time translation philosophy.",
                            in: lang
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                    }
                    .padding(.vertical, 3)
                }
            }

            Section(trLegal("开源组件与模型许可", en: "Open-Source Components & Model Licenses", in: lang)) {
                licenseItem(
                    name: "Glose: Transcribe & Translate",
                    license: "GPL-3.0 License",
                    detail: trLegal(
                        "Copyright © 2026 Zonghang FU。\n许可说明：本应用本体源代码采用 GPL-3.0 开源协议发布（https://github.com/Zonghang-FU/Glose#GPL-3.0-1-ov-file）。可以自由使用、研究、修改与再分发；再分发本软件或其修改版时，须以相同的 GPL-3.0 协议公开源代码，并保留版权与许可声明。联系邮箱：infra-13paper@icloud.com。",
                        en: "Copyright © 2026 Zonghang FU.\nLicense terms: Glose application source code is released under the GPL-3.0 License (https://github.com/Zonghang-FU/Glose#GPL-3.0-1-ov-file). You may use, study, modify and redistribute it; anyone who redistributes Glose or a modified version must release the source under the same GPL-3.0 terms and keep the copyright and license notices. Contact: infra-13paper@icloud.com.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "NVIDIA Nemotron Speech Streaming (0.6B)",
                    license: "NVIDIA Open Model License",
                    detail: trLegal(
                        "来源：Hugging Face（NVIDIA / FluidInference Core ML 量化版本，约 600 MB，应用本体不包含任何模型权重，由用户在设备端按需下载）。\n许可说明：受 NVIDIA Open Model License Agreement 约束，允许在遵守许可条款的前提下用于个人、研究与商业用途；模型权重归 NVIDIA Corporation 所有，使用与再分发需保留原始许可声明与归属。",
                        en: "Source: Hugging Face (NVIDIA / FluidInference Core ML quantized build, ~600 MB; zero weights are bundled in the app and models are downloaded on demand by the user).\nLicense terms: Governed by the NVIDIA Open Model License Agreement. Permits personal, research, and commercial use subject to the license terms; weights remain the property of NVIDIA Corporation and require preserving attribution and license notices.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "Alibaba Qwen3.5 (0.8B / 2B GGUF & Vision)",
                    license: "Apache License 2.0",
                    detail: trLegal(
                        "来源：Alibaba Qwen 团队开源模型，经由 Hugging Face（unsloth/Qwen3.5-0.8B-GGUF、unsloth/Qwen3.5-2B-GGUF 及对应 mmproj-F16.gguf 视觉投影权重）按需下载并进行 SHA-256 完整性校验。\n许可说明：遵循 Apache License 2.0，允许自由使用、修改与分发，需保留原版权声明、许可副本及免责声明，不附带任何明示或默示担保。",
                        en: "Source: Open-source models by the Alibaba Qwen team, downloaded on demand from Hugging Face (unsloth/Qwen3.5-0.8B-GGUF, unsloth/Qwen3.5-2B-GGUF, and companion mmproj-F16.gguf vision projectors) with streamed SHA-256 verification.\nLicense terms: Licensed under the Apache License 2.0. Free to use, modify, and distribute with attribution, copyright notice, and standard AS-IS disclaimer.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "Tencent Hy-MT3 1.8B (GGUF)",
                    license: "Apache License 2.0",
                    detail: trLegal(
                        "来源：腾讯混元开源 102 语种专用翻译模型（Hugging Face: tencent/Hy-MT3-1.8B-GGUF，Q4_K_M 量化约 1.35 GB），由用户按需下载并进行 SHA-256 校验。\n许可说明：遵循 Apache License 2.0，允许自由使用与分发，需保留版权与许可声明，按「现状」提供。",
                        en: "Source: Tencent Hunyuan open-source 102-language translation model (Hugging Face: tencent/Hy-MT3-1.8B-GGUF, Q4_K_M ~1.35 GB), downloaded on demand with SHA-256 verification.\nLicense terms: Licensed under the Apache License 2.0; requires retaining copyright and license notices and is provided on an AS-IS basis.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "Cohere Transcribe 2.0 / 2.0 Nano",
                    license: "Apache License 2.0",
                    detail: trLegal(
                        "来源：Cohere 开源语音识别模型（Hugging Face: CohereLabs/cohere-transcribe-2.0、CohereLabs/cohere-transcribe-2.0-nano）。应用内按需下载其转换版本并进行 SHA-256 校验：Transcribe 2.0 Nano 使用 FluidInference/cohere-transcribe-2.0-nano-coreml（Core ML），Transcribe 2.0 使用 handy-computer/cohere-transcribe-2.0-gguf（GGUF），其 MLX 版本使用 mlx-community/cohere-transcribe-2.0-6bit。\n许可说明：遵循 Apache License 2.0，允许自由使用、修改与分发，需保留版权与许可声明，按「现状」提供。",
                        en: "Source: Cohere's open speech recognition models (Hugging Face: CohereLabs/cohere-transcribe-2.0, CohereLabs/cohere-transcribe-2.0-nano), downloaded on demand as converted builds with SHA-256 verification: Transcribe 2.0 Nano from FluidInference/cohere-transcribe-2.0-nano-coreml (Core ML), Transcribe 2.0 from handy-computer/cohere-transcribe-2.0-gguf (GGUF), and its MLX build from mlx-community/cohere-transcribe-2.0-6bit.\nLicense terms: Licensed under the Apache License 2.0; requires retaining copyright and license notices and is provided on an AS-IS basis.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "llama.cpp & libmtmd (ggml-org/llama.cpp)",
                    license: "MIT License",
                    detail: trLegal(
                        "来源：https://github.com/ggml-org/llama.cpp（Copyright © The ggml authors）。\n用途与许可：用于设备端进程内 Metal GPU GGUF 大模型推理与多模态图像视觉投影（mtmd）。遵循 MIT 开源许可，允许在保留原版权与许可声明的前提下自由使用、复制、修改、合并与发布，软件按「现状」提供。",
                        en: "Source: https://github.com/ggml-org/llama.cpp (Copyright © The ggml authors).\nUsage & terms: Powers in-process Metal GPU GGUF inference and multimodal vision projection (libmtmd). Licensed under the MIT License, permitting unrestricted use, modification, and redistribution provided the copyright and permission notice are included.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "FluidAudio (FluidInference/FluidAudio)",
                    license: "Apache License 2.0",
                    detail: trLegal(
                        "来源：https://github.com/FluidInference/FluidAudio。\n用途与许可：提供 Core ML / Apple Neural Engine (ANE) 流式音频识别 Swift SDK；遵循 Apache License 2.0。其传递依赖包含 fastcluster（BSD 2-Clause License）与 NemoTextProcessing（Apache License 2.0），均保留各自原始版权与许可声明。",
                        en: "Source: https://github.com/FluidInference/FluidAudio.\nUsage & terms: Core ML / Apple Neural Engine (ANE) streaming speech inference Swift SDK under Apache License 2.0. Transitive components include fastcluster (BSD 2-Clause License) and NemoTextProcessing (Apache License 2.0), each retaining its original copyright and license notices.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "transcribe.cpp (handy-computer/transcribe.cpp)",
                    license: "MIT License",
                    detail: trLegal(
                        "来源：https://github.com/handy-computer/transcribe.cpp（Copyright © The transcribe.cpp authors），内含 ggml（MIT）。\n用途与许可：用于 Transcribe 2.0 在设备端 Metal GPU 上的 GGUF 推理。遵循 MIT 开源许可。",
                        en: "Source: https://github.com/handy-computer/transcribe.cpp (Copyright © The transcribe.cpp authors), including ggml (MIT).\nUsage & terms: Runs Transcribe 2.0 (GGUF) on the device's Metal GPU. Licensed under the MIT License.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "MLX Swift (ml-explore/mlx-swift)",
                    license: "MIT License",
                    detail: trLegal(
                        "来源：https://github.com/ml-explore/mlx-swift（Copyright © Apple Inc.）。\n用途与许可：用于 Transcribe 2.0 MLX 版本的 GPU 推理。遵循 MIT 开源许可。",
                        en: "Source: https://github.com/ml-explore/mlx-swift (Copyright © Apple Inc.).\nUsage & terms: GPU inference for the MLX build of Transcribe 2.0. Licensed under the MIT License.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "speech-swift (soniqo/speech-swift)",
                    license: "Apache License 2.0",
                    detail: trLegal(
                        "来源：https://github.com/soniqo/speech-swift，部分代码改编自 mlx-audio-swift（MIT）。\n用途与许可：应用内包含其 Cohere Transcribe 2.0 MLX 实现（经修改）。遵循 Apache License 2.0，保留原版权与许可声明。",
                        en: "Source: https://github.com/soniqo/speech-swift, with portions adapted from mlx-audio-swift (MIT).\nUsage & terms: Includes its Cohere Transcribe 2.0 MLX implementation (modified). Licensed under the Apache License 2.0; original copyright and license notices retained.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "swift-transformers (huggingface/swift-transformers)",
                    license: "Apache License 2.0",
                    detail: trLegal(
                        "来源：https://github.com/huggingface/swift-transformers。\n用途与许可：为 MLX 版本提供分词器。遵循 Apache License 2.0。",
                        en: "Source: https://github.com/huggingface/swift-transformers.\nUsage & terms: Tokenizer for the MLX build. Licensed under the Apache License 2.0.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "Silero VAD (snakers4/silero-vad, FluidInference/silero-vad-coreml)",
                    license: "MIT License",
                    detail: trLegal(
                        "来源：Silero VAD 人声检测模型的 Core ML 转换版本（FluidInference/silero-vad-coreml），随应用内置。\n用途与许可：用于整句识别模型的停顿判断。遵循 MIT 开源许可。",
                        en: "Source: Core ML conversion of the Silero VAD voice activity model (FluidInference/silero-vad-coreml), bundled with the app.\nUsage & terms: Pause detection for whole-utterance speech models. Licensed under the MIT License.",
                        in: lang
                    )
                )
                licenseItem(
                    name: "Apple On-Device Frameworks",
                    license: "Apple SDK Terms",
                    detail: trLegal(
                        "使用 Apple 系统内置框架：Speech（语音识别）、Translation（离线设备端翻译）、NaturalLanguage（句界切分）、AVFoundation（音频采集与播放）、ReplayKit（系统声音广播采集）以及 ScreenCaptureKit，受 Apple 平台软件许可与 SDK 条款约束。",
                        en: "Built on Apple system frameworks including Speech, Translation, NaturalLanguage, AVFoundation, ReplayKit, and ScreenCaptureKit, governed by Apple Platform Software License & SDK Terms.",
                        in: lang
                    )
                )
            }

            Section(trLegal("隐私、合规与免责声明", en: "Privacy, Compliance & Disclaimers", in: lang)) {
                legalBlock(
                    title: trLegal("隐私与本地处理", en: "Privacy & Local Processing", in: lang),
                    body: trLegal("本应用默认完全在设备本地完成录音、转录与本地 AI 翻译，所有记录与密钥仅保存在你的本机与系统 Keychain 中，开发者不收集任何个人数据。仅当你主动下载 Hugging Face 模型权重或配置并调用外部 OpenAI / Anthropic / Gemini / DeepSeek / Groq / OpenRouter / Ollama 接口时，才会向对应服务发起网络请求。", en: "Recording, transcription, and local AI translation run entirely on-device by default. Records and API keys stay strictly on your device and in Apple Keychain; the developer collects no personal data. Network requests occur only when you download model weights from Hugging Face or invoke external APIs you configured.", in: lang)
                )
                legalBlock(
                    title: trLegal("录音与录制合规提示", en: "Recording Consent Notice", in: lang),
                    body: trLegal("在录制他人语音或采集系统声音前，请确认已遵守所在国家/地区的法律法规，并在必要时事先征得所有参与者的知情同意。受 DRM 版权保护的媒体内容可能被系统自动静音，本应用不提供任何绕过机制。", en: "Before recording speech or capturing system audio, ensure compliance with local laws and obtain consent from all participants where required. DRM-protected media may be muted by the OS.", in: lang)
                )
                legalBlock(
                    title: trLegal("AI 输出免责声明", en: "AI Output Disclaimer", in: lang),
                    body: trLegal("语音转录、实时翻译及 AI 问答结果均由机器学习模型自动生成，可能存在误差或遗漏，仅供参考，不构成专业法律、医疗、财务或官方翻译意见。本软件按「现状（AS IS）」提供，不附带任何明示或默示担保。", en: "Transcriptions, translations, and AI replies are generated automatically and may contain inaccuracies. They are provided for reference only and do not constitute legal, medical, financial, or certified translation advice. Provided \"AS IS\" without warranty of any kind.", in: lang)
                )
                legalBlock(
                    title: trLegal("第三方商标声明", en: "Trademarks", in: lang),
                    body: trLegal("Apple、iPhone、iPad、iOS、iPadOS、NVIDIA、Nemotron、Cohere、Alibaba Qwen、Tencent、OpenAI、Anthropic、Claude、Gemini、DeepSeek、Groq、OpenRouter、Ollama 等名称及标识均为各自权利人的注册商标，本应用与其无官方隶属或背书关系。", en: "Apple, iPhone, iPad, iOS, iPadOS, NVIDIA, Nemotron, Cohere, Alibaba Qwen, Tencent, OpenAI, Anthropic, Claude, Gemini, DeepSeek, Groq, OpenRouter, and Ollama are trademarks of their respective owners. This app is independent and unaffiliated with them.", in: lang)
                )
            }
        }
        .readableContentWidth(760)
        .auroraBackground(intensity: 0.5)
        .navigationTitle(tr("开源许可与声明", en: "Licenses & Legal", in: lang))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func licenseItem(name: String, license: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(license)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.jade)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.jade.opacity(0.12), in: Capsule())
            }
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineSpacing(2.5)
        }
        .padding(.vertical, 3)
    }

    private func legalBlock(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(body)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineSpacing(3)
        }
        .padding(.vertical, 3)
    }
}

private func openSourceTribute(in lang: AppLanguage) -> String {
    switch lang.resolved {
    case .zh:
        return "谨以此作致敬开源精神，感谢 NVIDIA、Hugging Face、Alibaba Qwen 团队以及腾讯混元开源团队提供的强大底层技术与模型生态。"
    case .zhHant:
        return "謹以此作致敬開源精神，感謝 NVIDIA、Hugging Face、Alibaba Qwen 團隊以及騰訊混元開源團隊提供的強大底層技術與模型生態。"
    default:
        return "Dedicated to the open-source spirit—heartfelt thanks to NVIDIA, Hugging Face, the Alibaba Qwen team, and the Tencent Hunyuan open-source team for their foundational technologies and model ecosystem."
    }
}

private func specialThanksTribute(in lang: AppLanguage) -> String {
    switch lang.resolved {
    case .zh:
        return "特别鸣谢 Xirui ZHANG：感谢她在我熬夜修 Bug 时没有拔掉电源。"
    case .zhHant:
        return "特別鳴謝 Xirui ZHANG：感謝她在我熬夜修 Bug 時沒有拔掉電源。"
    default:
        return "Special thanks to Xirui ZHANG: thank you for not unplugging the power while I stayed up late fixing bugs."
    }
}

private func contributorsThanksTribute(in lang: AppLanguage) -> String {
    switch lang.resolved {
    case .zh:
        return "感谢 Ziyu WANG 赞助了续命的 Token，感谢 Li FU 贡献了本地化需求。"
    case .zhHant:
        return "感謝 Ziyu WANG 贊助了續命的 Token，感謝 Li FU 貢獻了本地化需求。"
    default:
        return "Thanks to Ziyu WANG for sponsoring life-saving tokens, and to Li FU for contributing localization requirements."
    }
}

private func openSourceRepoNotice(in lang: AppLanguage) -> String {
    switch lang.resolved {
    case .zh:
        return "本项目为开源项目，完整代码公布在 [https://github.com/Zonghang-FU/Glose](https://github.com/Zonghang-FU/Glose)。如果你喜欢本项目，欢迎点亮 Star 支持；遇到问题或建议欢迎在 Issue 中反馈。"
    case .zhHant:
        return "本專案為開源專案，完整程式碼公布於 [https://github.com/Zonghang-FU/Glose](https://github.com/Zonghang-FU/Glose)。如果你喜歡本專案，歡迎點亮 Star 支持；遇到問題或建議歡迎在 Issue 中回報。"
    default:
        return "Glose is an open-source project hosted at [https://github.com/Zonghang-FU/Glose](https://github.com/Zonghang-FU/Glose). If you enjoy using it, please consider starring the repo to support the project—bug reports and ideas are welcome in GitHub Issues."
    }
}

private func sisterProjectNotice(in lang: AppLanguage) -> String {
    switch lang.resolved {
    case .zh:
        return "本项目与 [https://github.com/Zonghang-FU/Meeting-Me](https://github.com/Zonghang-FU/Meeting-Me)（Meeting Me）为 macOS 端姐妹项目。"
    case .zhHant:
        return "本專案與 [https://github.com/Zonghang-FU/Meeting-Me](https://github.com/Zonghang-FU/Meeting-Me)（Meeting Me）為 macOS 端姊妹專案。"
    default:
        return "Glose is the mobile sister project to [https://github.com/Zonghang-FU/Meeting-Me](https://github.com/Zonghang-FU/Meeting-Me) (Meeting Me) for macOS."
    }
}

private func markdownAttributed(_ markdown: String) -> AttributedString {
    (try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(markdown)
}


/// Theme picker row: one gradient swatch per theme (matching its app icon); tap to apply.
private struct ThemeSwatchRow: View {
    @Binding var selection: AppTheme
    let lang: AppLanguage

    var body: some View {
        HStack(spacing: 12) {
            Text(tr("主题色调", en: "Theme Color", in: lang))
            Spacer(minLength: 8)
            ForEach(AppTheme.allCases) { theme in
                let p = ThemePalette.of(theme)
                let selected = selection == theme
                Button {
                    ThemeStore.current = theme
                    selection = theme
                } label: {
                    VStack(spacing: 4) {
                        Circle()
                            .fill(LinearGradient(colors: [p.deep, p.mid, p.light], startPoint: .bottomLeading, endPoint: .topTrailing))
                            .frame(width: 30, height: 30)
                            .overlay(
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                                    .opacity(selected ? 1 : 0)
                            )
                            .padding(3)
                            .overlay(Circle().strokeBorder(selected ? p.tint : Color.clear, lineWidth: 2))
                        Text(theme.title(in: lang))
                            .font(.caption2.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? p.tint : Color.secondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(theme.title(in: lang))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.vertical, 2)
    }
}


/// Searchable list of all UI languages. Matches native names, English names and the names in the
/// current UI language, so "German", "Deutsch" and "德语" all find Deutsch.
struct AppLanguagePickerView: View {
    @Binding var selection: AppLanguage
    let lang: AppLanguage
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private func searchKeys(for item: AppLanguage) -> [String] {
        guard item != .system else { return [item.title(in: lang), "system"] }
        let code = item.localeIdentifier
        let english = Locale(identifier: "en").localizedString(forIdentifier: code) ?? ""
        let local = Locale(identifier: lang.localeIdentifier).localizedString(forIdentifier: code) ?? ""
        return [item.title(in: lang), english, local, code]
    }

    private var filtered: [AppLanguage] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return AppLanguage.pickerOrder }
        return AppLanguage.pickerOrder.filter { item in
            searchKeys(for: item).contains { $0.localizedCaseInsensitiveContains(q) }
        }
    }

    var body: some View {
        List(filtered) { item in
            Button {
                selection = item
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title(in: lang))
                            .foregroundStyle(.primary)
                        if item != .system,
                           let local = Locale(identifier: lang.localeIdentifier).localizedString(forIdentifier: item.localeIdentifier),
                           local != item.title(in: lang) {
                            Text(local)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if item == selection {
                        Image(systemName: "checkmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.jade)
                    }
                }
            }
        }
        .searchable(text: $query, prompt: tr("搜索语言", en: "Search language", in: lang))
        .tint(Color.jade)
        .auroraBackground(intensity: 0.5)
        .navigationTitle(tr("界面语言", en: "App Language", in: lang))
        .navigationBarTitleDisplayMode(.inline)
    }
}


extension Notification.Name {
    /// Debug: reset first-run flags and present onboarding again.
    static let gloseReplayOnboarding = Notification.Name("GloseReplayOnboarding")
    /// Test builds: present the upgrade "what's new" page again.
    static let gloseReplayWhatsNew = Notification.Name("GloseReplayWhatsNew")
}


/// Download row for a non-streaming speech model (swipe left to delete).
struct NonStreamingModelSettingsRow: View {
    @ObservedObject var session: TranslateSession
    let engine: ASREngine
    let lang: AppLanguage

    var body: some View {
        let l = lang
        let status = session.status(of: engine)
        let model = engine.nonStreamingModel
        let partial: PartialDownloadProgress? = (!status.installed && status.incompleteBytes > 0)
            ? PartialDownloadProgress(writtenBytes: status.incompleteBytes, expectedBytes: model?.expectedSizeBytes ?? 0)
            : nil
        ModelDownloadRow(
            title: engine.settingsTitle,
            subtitle: engine.subtitle(in: l) + trf("（下载约 {0}）", en: " ({0} download)", (model?.info.downloadSizeLabel ?? "").replacingOccurrences(of: "~", with: ""), in: l),
            installed: status.installed,
            installedBytes: status.sizeBytes,
            isDownloading: status.downloading,
            progress: status.progress,
            stage: status.stage,
            isLoaded: status.loaded,
            lang: l,
            incompleteProgress: partial,
            onDownload: {
                DownloadGate.shared.confirm(spec: engine.spec) { session.downloadNonStreamingModel(engine) }
            },
            onCancel: { session.cancelNonStreamingDownload(engine) },
            pressure: SystemPressure.of(engine)
        )
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if status.installed || status.incompleteBytes > 0 || status.downloading {
                Button(role: .destructive) {
                    session.deleteNonStreamingModel(engine)
                } label: {
                    Label(tr("删除", en: "Delete", in: l), systemImage: "trash")
                }
            }
        }
    }
}


/// Test builds: every transcription and AI call, filterable by model, with per-model averages and details.
struct PerfLogView: View {
    @ObservedObject var log: PerfLog = .shared
    let lang: AppLanguage
    @State private var confirmClear = false
    @State private var modelFilter: String?

    private var models: [String] { Array(Set(log.records.map(\.model))).sorted() }
    private var filtered: [PerfRecord] { log.records.filter { modelFilter == nil || $0.model == modelFilter } }

    var body: some View {
        let l = lang
        List {
            if log.records.isEmpty {
                Text(tr("还没有记录。每次实时转录、文件转录、语音输入和 AI 问答都会自动记录在这里。", en: "No records yet. Every live transcription, file transcription, voice input and AI question is logged here automatically.", in: l))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Section(tr("按模型汇总", en: "Summary by Model", in: l)) {
                    ForEach(models.filter { modelFilter == nil || $0 == modelFilter }, id: \.self) { model in
                        PerfModelSummaryRow(model: model, records: log.records.filter { $0.model == model }, lang: l)
                    }
                }
                Section(trf("记录（{0}）", en: "Records ({0})", String(filtered.count), in: l)) {
                    ForEach(filtered) { r in
                        NavigationLink {
                            PerfRecordDetailView(record: r, lang: l)
                        } label: {
                            PerfRecordRow(record: r, lang: l)
                        }
                    }
                }
            }
        }
        .navigationTitle(tr("性能记录", en: "Performance Log", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Button { modelFilter = nil } label: {
                        Label(tr("全部模型", en: "All Models", in: l), systemImage: modelFilter == nil ? "checkmark" : "")
                    }
                    ForEach(models, id: \.self) { m in
                        Button { modelFilter = m } label: { Label(m, systemImage: modelFilter == m ? "checkmark" : "") }
                    }
                } label: {
                    Image(systemName: modelFilter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                Menu {
                    ShareLink(item: log.csv(), preview: SharePreview(tr("Glose 性能记录.csv", en: "Glose Performance Log.csv", in: l))) {
                        Label(tr("导出记录（CSV）", en: "Export Records (CSV)", in: l), systemImage: "tablecells")
                    }
                    ShareLink(item: log.timelineCSV(), preview: SharePreview(tr("Glose 每分钟明细.csv", en: "Glose Per-Minute Details.csv", in: l))) {
                        Label(tr("导出每分钟明细（CSV）", en: "Export Per-Minute Details (CSV)", in: l), systemImage: "chart.xyaxis.line")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .disabled(log.records.isEmpty)
                Button(role: .destructive) { confirmClear = true } label: { Image(systemName: "trash") }
                    .disabled(log.records.isEmpty)
            }
        }
        .confirmationDialog(tr("清空全部性能记录？", en: "Clear all performance records?", in: l), isPresented: $confirmClear, titleVisibility: .visible) {
            Button(tr("清空", en: "Clear", in: l), role: .destructive) { log.clear() }
        }
    }
}

private func perfMinutes(_ seconds: Double, in lang: AppLanguage = L10n.current) -> String {
    seconds >= 60 ? String(format: tr("%.1f 分钟", en: "%.1f min", in: lang), seconds / 60) : String(format: tr("%.0f 秒", en: "%.0f s", in: lang), seconds)
}

/// Averages of one model over all its records.
struct PerfModelSummaryRow: View {
    let model: String
    let records: [PerfRecord]
    let lang: AppLanguage

    var body: some View {
        let l = lang
        let transcriptions = records.filter { $0.kind != .aiQuestion }
        let ai = records.filter { $0.kind == .aiQuestion }
        let totalTime = transcriptions.reduce(0) { $0 + $1.durationSeconds }
        let compute = transcriptions.reduce(0) { $0 + $1.computeSeconds }
        let passes = transcriptions.reduce(0) { $0 + $1.passes }
        let rtfs = transcriptions.compactMap(\.avgRealTimeFactor)
        let thermal = (0..<4).map { i in transcriptions.reduce(0.0) { $0 + (($1.thermalSeconds ?? []).count > i ? $1.thermalSeconds![i] : 0) } }
        let thermalTotal = max(1, thermal.reduce(0, +))
        let battery = transcriptions.compactMap(\.batteryPerHour)
        let translations = transcriptions.reduce(0) { $0 + $1.translationCalls }
        let translationTime = transcriptions.reduce(0) { $0 + $1.translationSeconds }
        VStack(alignment: .leading, spacing: 4) {
            Text(model).font(.subheadline.weight(.semibold))
            if !transcriptions.isEmpty {
                Text(trf("{0} 次转录 · 共 {1}", en: "{0} transcriptions · {1} total", String(transcriptions.count), perfMinutes(totalTime, in: l), in: l))
                    .font(.caption)
                if passes > 0 {
                    Text(String(format: tr("每秒计算 %.2f 秒 · 每次识别 %.0f ms", en: "%.2f s compute per second · %.0f ms per pass", in: l), totalTime > 0 ? compute / totalTime : 0, compute * 1000 / Double(passes))
                         + (rtfs.isEmpty ? "" : String(format: tr(" · 实时系数 %.2f", en: " · real-time factor %.2f", in: l), rtfs.reduce(0, +) / Double(rtfs.count))))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Text(String(format: tr("温度：正常 %.0f%% · 偏热 %.0f%% · 热 %.0f%% · 严重 %.0f%%", en: "Thermal: nominal %.0f%% · fair %.0f%% · serious %.0f%% · critical %.0f%%", in: l),
                            thermal[0] * 100 / thermalTotal, thermal[1] * 100 / thermalTotal,
                            thermal[2] * 100 / thermalTotal, thermal[3] * 100 / thermalTotal))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                if !battery.isEmpty || translations > 0 {
                    Text((battery.isEmpty ? "" : String(format: tr("耗电 %.0f%%/小时", en: "Battery %.0f%%/h", in: l), battery.reduce(0, +) / Double(battery.count)))
                         + (battery.isEmpty || translations == 0 ? "" : " · ")
                         + (translations > 0 ? String(format: tr("翻译平均 %.0f ms", en: "Translation avg %.0f ms", in: l), translationTime * 1000 / Double(translations)) : ""))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            if !ai.isEmpty {
                let avg = ai.reduce(0) { $0 + $1.durationSeconds } / Double(ai.count)
                Text(String(format: tr("%d 次 AI 问答 · 平均 %.1f 秒", en: "%d AI questions · avg %.1f s", in: l), ai.count, avg))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct PerfRecordRow: View {
    let record: PerfRecord
    let lang: AppLanguage

    var body: some View {
        let r = record
        let l = lang
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(r.kind.title(in: lang) + " · " + r.model)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(r.startedAt, format: .dateTime.month().day().hour().minute())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(trf("{0} · 温度 {1} → 最高 {2}", en: "{0} · thermal {1} → peak {2}", perfMinutes(r.durationSeconds, in: l), PerfRecord.thermalTitle(r.thermalStart, in: l), PerfRecord.thermalTitle(r.thermalMax, in: l), in: l)
                 + (r.batteryPerHour.map { String(format: tr(" · 耗电 %.0f%%/小时", en: " · battery %.0f%%/h", in: l), $0) } ?? ""))
                .font(.caption)
            if r.kind != .aiQuestion && r.passes > 0 {
                Text(String(format: tr("识别 %d 次 · 每次 %.0f ms · 每秒计算 %.2f 秒", en: "%d passes · %.0f ms each · %.2f s compute per second", in: l), r.passes, r.passAvgMS ?? 0, r.computePerSecond))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Everything recorded for one session.
struct PerfRecordDetailView: View {
    let record: PerfRecord
    let lang: AppLanguage

    private func row(_ title: String, _ value: String?) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value ?? "—").multilineTextAlignment(.trailing)
        }
        .font(.callout)
    }

    private func f(_ v: Double?, _ fmt: String) -> String? { v.map { String(format: fmt, $0) } }

    var body: some View {
        let r = record
        let l = lang
        List {
            Section(tr("概况", en: "Overview", in: l)) {
                row(tr("类型", en: "Type", in: l), r.kind.title(in: l))
                row(tr("模型", en: "Model", in: l), r.model)
                row(tr("开始", en: "Started", in: l), r.startedAt.formatted(date: .abbreviated, time: .standard))
                row(tr("耗时", en: "Duration", in: l), perfMinutes(r.durationSeconds, in: l))
                if r.kind != .aiQuestion {
                    row(tr("识别语言", en: "Recognition Language", in: l), r.speechLanguage)
                    row(tr("音频来源", en: "Audio Source", in: l), r.audioSource)
                    row(tr("翻译", en: "Translation", in: l), r.translatorModel ?? r.translator ?? tr("关闭", en: "Off", in: l))
                }
            }
            Section(tr("设备与配置", en: "Device & Settings", in: l)) {
                row(tr("设备", en: "Device", in: l), r.device)
                row(tr("系统", en: "System", in: l), r.osVersion)
                row(tr("App 版本", en: "App Version", in: l), r.appVersion)
                if let settings = r.settingsSummary { Text(settings).font(.caption).foregroundStyle(.secondary) }
            }
            Section(tr("温度", en: "Thermal", in: l)) {
                row(tr("开始 → 最高 → 结束", en: "Start → Peak → End", in: l), "\(PerfRecord.thermalTitle(r.thermalStart, in: l)) → \(PerfRecord.thermalTitle(r.thermalMax, in: l)) → \(PerfRecord.thermalTitle(r.thermalEnd, in: l))")
                if let t = r.thermalSeconds, t.count == 4 {
                    row(tr("各状态时长", en: "Time in Each State", in: l), (0..<4).map { "\(PerfRecord.thermalTitle($0, in: l)) \(perfMinutes(t[$0], in: l))" }.joined(separator: "\n"))
                }
            }
            Section(tr("电量与内存", en: "Battery & Memory", in: l)) {
                row(tr("电量", en: "Battery", in: l), r.batteryStart.map { s in String(format: "%.0f%% → %.0f%%", s * 100, (r.batteryEnd ?? s) * 100) })
                row(tr("充电中", en: "Charging", in: l), r.charging.map { $0 ? tr("是", en: "Yes", in: l) : tr("否", en: "No", in: l) })
                row(tr("每小时耗电", en: "Battery Drain per Hour", in: l), f(r.batteryPerHour, "%.1f%%"))
                row(tr("内存峰值", en: "Peak Memory", in: l), r.peakMemoryMB.map { "\($0) MB" })
                row(tr("最低可用内存", en: "Lowest Available Memory", in: l), r.minAvailableMemoryMB.map { "\($0) MB" })
            }
            if r.kind == .aiQuestion {
                Section(tr("AI 问答", en: "AI Question", in: l)) {
                    row(tr("问题字数", en: "Question Length", in: l), r.promptCharacters.map(String.init))
                    row(tr("回答字数", en: "Answer Length", in: l), r.answerCharacters.map(String.init))
                    row(tr("回答速度", en: "Answer Speed", in: l), r.answerCharacters.map { String(format: tr("%.1f 字/秒", en: "%.1f chars/s", in: l), Double($0) / max(0.1, r.durationSeconds)) })
                    row(tr("带图片", en: "With Image", in: l), r.withImage.map { $0 ? tr("是", en: "Yes", in: l) : tr("否", en: "No", in: l) })
                }
            } else {
                Section(tr("识别", en: "Recognition", in: l)) {
                    row(tr("加载模型", en: "Model Load Time", in: l), f(r.loadSeconds, tr("%.1f 秒", en: "%.1f s", in: l)))
                    row(tr("首句出现", en: "Time to First Text", in: l), f(r.firstTextSeconds, tr("%.1f 秒", en: "%.1f s", in: l)))
                    row(tr("识别次数", en: "Recognition Passes", in: l), "\(r.passes)")
                    row(tr("总计算时间", en: "Total Compute Time", in: l), String(format: tr("%.1f 秒", en: "%.1f s", in: l), r.computeSeconds))
                    row(tr("每秒计算", en: "Compute per Second", in: l), String(format: tr("%.3f 秒", en: "%.3f s", in: l), r.computePerSecond))
                    row(tr("每次耗时（最短 / 平均 / P95 / 最长）", en: "Time per Pass (min / avg / P95 / max)", in: l),
                        r.passAvgMS.map { _ in String(format: "%.0f / %.0f / %.0f / %.0f ms", r.passMinMS ?? 0, r.passAvgMS ?? 0, r.passP95MS ?? 0, r.passMaxMS ?? 0) })
                    row(tr("平均窗口", en: "Average Window", in: l), f(r.avgWindowSeconds, tr("%.1f 秒", en: "%.1f s", in: l)))
                    row(tr("实时系数", en: "Real-Time Factor", in: l), f(r.avgRealTimeFactor, "%.3f"))
                    row(tr("转录行数 / 字数", en: "Lines / Characters", in: l), r.lines.map { "\($0) / \(r.characters ?? 0)" })
                }
                Section(tr("翻译", en: "Translation", in: l)) {
                    row(tr("翻译次数", en: "Translation Calls", in: l), "\(r.translationCalls)")
                    row(tr("翻译总耗时", en: "Total Translation Time", in: l), String(format: tr("%.1f 秒", en: "%.1f s", in: l), r.translationSeconds))
                    row(tr("平均 / 最长", en: "Average / Max", in: l), r.translationCalls > 0
                        ? String(format: "%.0f / %.0f ms", r.translationSeconds * 1000 / Double(r.translationCalls), r.translationMaxMS ?? 0) : nil)
                }
                if let events = r.events, !events.isEmpty {
                    Section(tr("事件", en: "Events", in: l)) {
                        ForEach(events, id: \.self) { Text($0).font(.caption) }
                    }
                }
                if let timeline = r.timeline, !timeline.isEmpty {
                    Section(tr("每分钟", en: "Per Minute", in: l)) {
                        ForEach(timeline, id: \.minute) { m in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(trf("第 {0} 分钟 · 温度 {1}", en: "Minute {0} · thermal {1}", String(m.minute), PerfRecord.thermalTitle(m.thermal, in: l), in: l)
                                     + (m.thermalMax != m.thermal ? trf("（最高 {0}）", en: " (peak {0})", PerfRecord.thermalTitle(m.thermalMax, in: l), in: l) : ""))
                                    .font(.caption.weight(.semibold))
                                Text(String(format: tr("识别 %d 次 · 计算 %.1f 秒", en: "%d passes · compute %.1f s", in: l), m.passes, m.computeSeconds)
                                     + (m.avgPassMS.map { String(format: tr(" · 每次 %.0f ms", en: " · %.0f ms each", in: l), $0) } ?? "")
                                     + (m.translations > 0 ? String(format: tr(" · 翻译 %d 次 %.1f 秒", en: " · %d translations, %.1f s", in: l), m.translations, m.translationSeconds) : "")
                                     + (m.battery.map { String(format: tr(" · 电量 %.0f%%", en: " · battery %.0f%%", in: l), $0 * 100) } ?? "")
                                     + trf(" · 内存 {0} MB", en: " · memory {0} MB", String(m.memoryMB), in: l))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(r.model)
        .navigationBarTitleDisplayMode(.inline)
    }
}
