import SwiftUI
import TranslateCore

/// Pre-transcription configuration sheet shown for both iOS Share Sheet ("Open In Translate Me")
/// external audio/video files and in-app file picker imports.
struct ImportTranscribeSheet: View {
    @ObservedObject var session: TranslateSession
    let fileURL: URL
    let onStart: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var chosenASR: ASREngine = .apple
    @State private var chosenClean = false
    @State private var chosenLocale: String = "en-US"
    @State private var chosenTranslatorCat: TranslatorCategory = .off
    @State private var chosenAIBackend: AITranslationBackend = .localHyMT
    @State private var chosenTarget: String = "zh-Hans"

    private var fileSizeLabel: String {
        let bytes = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        guard bytes > 0 else { return "" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private var resolvedTranslator: TranslatorEngine {
        switch chosenTranslatorCat {
        case .off: return .off
        case .apple: return .apple
        case .ai: return chosenAIBackend.engine
        }
    }

    var body: some View {
        let l = session.lang
        NavigationStack {
            Form {
                Section(tr("待转录文件", en: "Audio / Video File", in: l)) {
                    HStack(spacing: 12) {
                        Image(systemName: "waveform.badge.plus")
                            .font(.title2)
                            .foregroundStyle(Color.jade)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(fileURL.lastPathComponent)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(2)
                            if !fileSizeLabel.isEmpty {
                                Text(fileSizeLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section(tr("选择本地转录引擎", en: "Choose Transcription Engine", in: l)) {
                    Picker(tr("转录引擎", en: "Engine", in: l), selection: $chosenASR) {
                        ForEach(ASREngine.selectableCases) { engine in
                            Text(engine.title(in: l)).tag(engine)
                        }
                    }

                    if chosenASR.isNonStreaming && !session.isSpeechEngineInstalled(chosenASR) {
                        Label(
                            trf("{0} 尚未下载，请先在「设置 → 本地模型」下载。", en: "{0} is not downloaded yet. Download it in Settings first.", chosenASR.title(in: l), in: l),
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)
                    }
                    if chosenASR == .nemotron && !session.nemotronInstalled {
                        Label(
                            tr("Nemotron 3.5 尚未下载，请先在「设置 → 本地模型」下载，或使用 Apple 语音。", en: "Nemotron 3.5 is not downloaded yet. Download in Settings or use Apple Speech.", in: l),
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)
                    }

                    SpeechLanguageFormRow(title: tr("语音语言", en: "Speech Language", in: l), selection: $chosenLocale, engine: chosenASR, lang: l)

                    if chosenASR.supportsCleanTranscript {
                        CleanTranscriptToggle(isOn: $chosenClean, lang: l)
                    }
                }

                Section(tr("转录后自动翻译（可选）", en: "Auto-Translate After Transcription (Optional)", in: l)) {
                    Picker(tr("翻译方式", en: "Translator", in: l), selection: $chosenTranslatorCat) {
                        ForEach(TranslatorCategory.allCases) { cat in
                            Text(cat.title(in: l)).tag(cat)
                        }
                    }

                    if chosenTranslatorCat == .ai {
                        Picker(tr("AI 翻译引擎", en: "AI Backend", in: l), selection: $chosenAIBackend) {
                            ForEach(session.selectableAIBackends) { backend in
                                Text(backend.title(in: l)).tag(backend)
                            }
                        }
                    }

                    if chosenTranslatorCat != .off {
                        TargetLanguageFormRow(
                            selection: $chosenTarget,
                            allowCustom: chosenTranslatorCat == .ai,
                            lang: l
                        )
                    }
                }

                Section {
                    Button {
                        let url = fileURL
                        session.pendingExternalImportURL = nil
                        onStart()
                        dismiss()
                        session.importAudioFile(
                            url: url,
                            asrOverride: chosenASR,
                            speechLocaleOverride: chosenLocale,
                            translatorOverride: resolvedTranslator,
                            targetLanguageOverride: chosenTarget,
                            cleanOverride: chosenClean
                        )
                    } label: {
                        HStack {
                            Spacer()
                            Label(tr("开始本地转录", en: "Start Local Transcription", in: l), systemImage: "waveform")
                                .font(.headline)
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.jade)
                    .disabled((chosenASR == .nemotron && !session.nemotronInstalled) || (chosenASR.isNonStreaming && !session.isSpeechEngineInstalled(chosenASR)))
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            .navigationTitle(tr("导入文件转录", en: "Import & Transcribe", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("取消", en: "Cancel", in: l)) {
                        session.pendingExternalImportURL = nil
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            chosenASR = session.settings.asrEngine
            chosenLocale = session.settings.speechLocale
            chosenClean = session.settings.cleanTranscript
            chosenTarget = session.settings.targetLanguage
            chosenAIBackend = session.settings.aiTranslationBackend
            chosenTranslatorCat = session.settings.translateOnImport ? session.settings.translatorCategory : .off
        }
    }
}
