import SwiftUI
import TranslateCore
import UIKit

/// Record detail view:
/// - Tap title directly to rename
/// - Re-transcribe existing audio file with any chosen ASR / Translation model!
/// - Flag / unflag right in toolbar
/// - Works smoothly with or without saved audio file
/// - Export Audio (`audio.wav`), Markdown/TXT, and `.srt` subtitles
/// - Unified single-block transcript & translation with tap/select copy-paste + follow-up AI Q&A (with keyboard dismiss!)
struct RecordDetailView: View {
    @ObservedObject var session: TranslateSession
    let record: Record

    private enum DetailSegment: String, CaseIterable, Identifiable {
        case transcript
        case translation
        case assistant
        var id: String { rawValue }
    }

    @StateObject private var player = AudioPlaybackController()
    @State private var segment: DetailSegment = .transcript
    @State private var lines = [Line]()
    @State private var translations = [Line]()
    @State private var savedReplies = [Reply]()
    @State private var followUpText = ""
    @FocusState private var followUpFocused: Bool
    @State private var showRename = false
    @State private var renameDraft = ""
    @State private var currentTitle = ""
    @State private var isFlagged = false
    @State private var audioFileURL: URL?
    @State private var showReTranscribeSheet = false
    @State private var showReTranslateSheet = false
    @State private var copiedLineID: UUID?
    @State private var lastManualScroll = Date.distantPast
    @State private var isSelecting = false
    @State private var selectedLineIDs = Set<UUID>()

    private var liveRecord: Record {
        session.records.first(where: { $0.id == record.id }) ?? record
    }

    var body: some View {
        let l = session.lang
        VStack(spacing: 10) {
            // Tappable header card for instant inline renaming
            Button {
                renameDraft = currentTitle
                showRename = true
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(currentTitle.isEmpty ? liveRecord.displayTitle : currentTitle)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Image(systemName: "pencil")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        HStack(spacing: 6) {
                            metaChip(liveRecord.asrEngine.title(in: l), symbol: "waveform")
                            if liveRecord.translatorEngine != .off {
                                metaChip(liveRecord.translatorEngine.title(in: l), symbol: "translate")
                            }
                            if liveRecord.duration > 0 {
                                metaChip(clockText(liveRecord.duration), symbol: "clock")
                            }
                        }
                    }
                    Spacer(minLength: 4)
                    if isFlagged {
                        Image(systemName: "star.fill")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 20)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.top, 6)

            if session.isReTranscribing {
                HStack(spacing: 10) {
                    ProgressView(value: session.reTranscribeProgress)
                        .tint(.jade)
                        .frame(maxWidth: 110)
                    Text(session.reTranscribeStage)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                    Spacer()
                    Button(tr("取消", en: "Cancel", in: l), role: .destructive) {
                        session.cancelReTranscribe()
                    }
                    .font(.caption)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .translationSurface(cornerRadius: 16)
                .padding(.horizontal, 16)
            }

            Picker("", selection: $segment) {
                Text(trf("原文 ({0})", en: "Original ({0})", "\(lines.count)", in: l)).tag(DetailSegment.transcript)
                Text(trf("译文 ({0})", en: "Translation ({0})", "\(translations.count)", in: l)).tag(DetailSegment.translation)
                Text(trf("AI 问答 ({0})", en: "AI Q&A ({0})", "\(savedReplies.count)", in: l)).tag(DetailSegment.assistant)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)

            Group {
                switch segment {
                case .transcript:
                    lyricsList(lines, emptyText: tr("无转录内容", en: "No transcript lines", in: l), isTranslation: false, lang: l)
                case .translation:
                    translationSegmentView(lang: l)
                case .assistant:
                    historyAssistantView(lang: l)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: UIDevice.current.userInterfaceIdiom == .pad ? 900 : .infinity)
        .frame(maxWidth: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isSelecting && segment != .assistant {
                selectionBar(lang: l)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .frame(maxWidth: 640)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if player.duration > 0 && segment != .assistant {
                audioDock(lang: l)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .frame(maxWidth: 640)
            }
        }
        .animation(.snappy(duration: 0.22), value: isSelecting)
        .onChange(of: segment) { _, _ in
            isSelecting = false
            selectedLineIDs.removeAll()
        }
        .overlay(alignment: .bottom) {
            if copiedLineID != nil {
                Label(tr("已复制", en: "Copied", in: l), systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.auroraDeep.opacity(0.92), in: Capsule())
                    .padding(.bottom, player.duration > 0 ? 110 : 40)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.2), value: copiedLineID)
        .background(AuroraBackdrop(intensity: 0.7))
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle(tr("档案详情", en: "Details", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !lines.isEmpty {
                    Button {
                        showReTranslateSheet = true
                    } label: {
                        Image(systemName: "translate")
                    }
                    .disabled(session.isRecording || session.isImporting || session.isReTranscribing)
                    .accessibilityLabel(tr("翻译", en: "Translate", in: l))
                }

                if audioFileURL != nil {
                    Button {
                        showReTranscribeSheet = true
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    .disabled(session.isRecording || session.isImporting || session.isReTranscribing)
                    .accessibilityLabel(tr("更换模型重新转录", en: "Re-transcribe", in: l))
                }

                Button {
                    session.toggleFlag(for: liveRecord)
                    isFlagged.toggle()
                } label: {
                    Image(systemName: isFlagged ? "star.fill" : "star")
                        .foregroundStyle(isFlagged ? .orange : .primary)
                }

                Menu {
                    if !lines.isEmpty {
                        Button {
                            showReTranslateSheet = true
                        } label: {
                            Label(tr("翻译", en: "Translate", in: l), systemImage: "translate")
                        }
                        .disabled(session.isRecording || session.isImporting || session.isReTranscribing)
                    }
                    if audioFileURL != nil {
                        Button {
                            showReTranscribeSheet = true
                        } label: {
                            Label(tr("更换模型重新转录", en: "Re-transcribe with Another Model", in: l), systemImage: "arrow.triangle.2.circlepath")
                        }
                        .disabled(session.isRecording || session.isImporting || session.isReTranscribing)
                    }
                    if let audioFileURL {
                        ShareLink(item: audioFileURL) {
                            Label(tr("导出录音音频 (.wav)", en: "Export Audio (.wav)", in: l), systemImage: "waveform.and.magnifyingglass")
                        }
                    }
                    ShareLink(item: TranslateStore.exportPlainText(record: liveRecord, lines: lines, translations: translations)) {
                        Label(tr("导出文本 / Markdown", en: "Export Markdown / Text", in: l), systemImage: "square.and.arrow.up")
                    }
                    if !translations.isEmpty || !lines.isEmpty {
                        ShareLink(item: TranslateStore.exportSRT(lines: translations.isEmpty ? lines : translations)) {
                            Label(tr("导出 SRT 字幕", en: "Export SRT Subtitles", in: l), systemImage: "captions.bubble")
                        }
                    }
                    Button {
                        UIPasteboard.general.string = TranslateStore.exportPlainText(record: liveRecord, lines: lines, translations: translations)
                    } label: {
                        Label(tr("复制全部内容", en: "Copy All", in: l), systemImage: "doc.on.doc")
                    }
                    Button {
                        renameDraft = currentTitle
                        showRename = true
                    } label: {
                        Label(tr("重命名", en: "Rename", in: l), systemImage: "pencil")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .sheet(isPresented: $showReTranscribeSheet) {
            ReTranscribeRecordSheet(session: session, record: liveRecord)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showReTranslateSheet) {
            ReTranslateRecordSheet(session: session, record: liveRecord)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .alert(tr("重命名档案", en: "Rename Record", in: l), isPresented: $showRename) {
            TextField(tr("标题", en: "Title", in: l), text: $renameDraft)
            Button(tr("取消", en: "Cancel", in: l), role: .cancel) {}
            Button(tr("保存", en: "Save", in: l)) {
                let next = renameDraft.clean
                if !next.isEmpty {
                    currentTitle = next
                    session.renameRecord(liveRecord, title: next)
                }
            }
        }
        .onAppear {
            currentTitle = liveRecord.displayTitle
            isFlagged = liveRecord.isFlagged
            reloadContent()
            let url = session.store.audioURL(for: record)
            if FileManager.default.fileExists(atPath: url.path) {
                audioFileURL = url
                player.load(url: url)
                #if DEBUG
                // `--debug-record-playback <seconds>`: open on Translation and play from there (sync check).
                let args = ProcessInfo.processInfo.arguments
                if let i = args.firstIndex(of: "--debug-record-playback"), i + 1 < args.count, let t = Double(args[i + 1]) {
                    segment = .translation
                    player.seek(to: t)
                    if !player.isPlaying { player.togglePlay() }
                }
                #endif
            } else {
                audioFileURL = nil
            }
        }
        .onDisappear {
            player.stop()
        }
        .onChange(of: session.replies.count) { _, _ in
            savedReplies = session.loadReplies(for: record)
        }
        .onChange(of: session.reTranscribeRevision) { _, _ in
            reloadContent()
        }
    }

    private func dismissKeyboard() {
        followUpFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func reloadContent() {
        // Spread rows that share a timestamp so each one highlights, follows playback and seeks on its own.
        lines = spreadTiedTimes(session.loadLines(for: record), totalDuration: liveRecord.duration)
        translations = spreadTiedTimes(session.loadTranslations(for: record), totalDuration: liveRecord.duration)
        savedReplies = session.loadReplies(for: record)
    }

    private func metaChip(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.05), in: Capsule())
    }

    /// Floating glass player dock (music-app style).
    private func audioDock(lang l: AppLanguage) -> some View {
        HStack(spacing: 12) {
            Button {
                player.togglePlay()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Aurora.diagonal, in: Circle())
                    .shadow(color: Color.auroraJade.opacity(0.35), radius: 8, y: 3)
            }
            .buttonStyle(.plain)

            VStack(spacing: 2) {
                Slider(
                    value: Binding(
                        get: { player.currentTime },
                        set: { player.seek(to: $0) }
                    ),
                    in: 0...max(0.1, player.duration)
                )
                .tint(.jade)

                HStack {
                    Text(clockText(player.currentTime))
                    Spacer()
                    Text(clockText(player.duration))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            }

            GlassIconButton(systemName: "arrow.triangle.2.circlepath", tint: .jade, size: 38) {
                showReTranscribeSheet = true
            }
            .disabled(session.isRecording || session.isImporting || session.isReTranscribing)
            .accessibilityLabel(tr("重新转录", en: "Re-run", in: l))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassCard(cornerRadius: 26)
    }

    /// Index of the segment the audio is currently in (last segment that started before the playhead).
    private func activeLineID(in items: [Line]) -> UUID? {
        guard player.duration > 0, player.isPlaying || player.currentTime > 0 else { return nil }
        let t = player.currentTime + 0.15
        return items.last(where: { $0.time <= t })?.id ?? items.first?.id
    }

    /// Bottom bar while multi-selecting segments (chat-app style).
    private func selectionBar(lang l: AppLanguage) -> some View {
        let items = segment == .translation ? translations : lines
        let allSelected = !items.isEmpty && selectedLineIDs.count == items.count
        return HStack(spacing: 10) {
            Button(tr("取消", en: "Cancel", in: l)) {
                isSelecting = false
                selectedLineIDs.removeAll()
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)

            Button(allSelected ? tr("取消全选", en: "Deselect All", in: l) : tr("全选", en: "Select All", in: l)) {
                selectedLineIDs = allSelected ? [] : Set(items.map(\.id))
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.jade)

            Spacer(minLength: 4)

            Button {
                let text = items.filter { selectedLineIDs.contains($0.id) }.map(\.text).joined(separator: "\n")
                UIPasteboard.general.string = text
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                copiedLineID = items.first(where: { selectedLineIDs.contains($0.id) })?.id
                isSelecting = false
                selectedLineIDs.removeAll()
                Task {
                    try? await Task.sleep(for: .seconds(1.2))
                    copiedLineID = nil
                }
            } label: {
                Label(trf("复制所选 ({0})", en: "Copy ({0})", "\(selectedLineIDs.count)", in: l), systemImage: "doc.on.doc")
                    .font(.subheadline.weight(.bold))
            }
            .buttonStyle(AuroraPrimaryButtonStyle(compact: true))
            .opacity(selectedLineIDs.isEmpty ? 0.45 : 1)
            .disabled(selectedLineIDs.isEmpty)
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .glassCard(cornerRadius: 26)
    }

    /// Transcript / translation as one card of segments (synced-lyrics feel):
    /// - the segment under the playhead is tinted and the view follows playback;
    /// - tap a segment to jump the audio there; long-press for Copy / Select / Play from Here;
    /// - multi-select mode toggles segments with a tap, then copies them together.
    private func lyricsList(_ items: [Line], emptyText: String, isTranslation: Bool, lang l: AppLanguage) -> some View {
        let activeID = isSelecting ? nil : activeLineID(in: items)
        let hasAudio = player.duration > 0
        return ScrollViewReader { proxy in
            ScrollView {
                if items.isEmpty {
                    Text(emptyText)
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(hasAudio
                             ? tr("长按段落可复制或多选 · 点击段落跳转播放", en: "Long-press a segment to copy or select · Tap to jump playback", in: l)
                             : tr("长按段落可复制或多选", en: "Long-press a segment to copy or select", in: l))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 6)

                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(items) { line in
                                LyricSegmentRow(
                                    timeLabel: formatTime(line),
                                    text: line.text,
                                    isActive: line.id == activeID,
                                    isDimmed: activeID != nil && line.id != activeID && player.isPlaying,
                                    isTranslation: isTranslation,
                                    justCopied: copiedLineID == line.id,
                                    selection: isSelecting ? selectedLineIDs.contains(line.id) : nil
                                )
                                .id(line.id)
                                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .onTapGesture {
                                    if isSelecting {
                                        if selectedLineIDs.contains(line.id) {
                                            selectedLineIDs.remove(line.id)
                                        } else {
                                            selectedLineIDs.insert(line.id)
                                        }
                                    } else if hasAudio {
                                        player.seek(to: line.time)
                                    }
                                }
                                .contextMenu {
                                    if !isSelecting {
                                        Button {
                                            copy(line)
                                        } label: {
                                            Label(tr("复制", en: "Copy", in: l), systemImage: "doc.on.doc")
                                        }
                                        Button {
                                            selectedLineIDs = [line.id]
                                            isSelecting = true
                                        } label: {
                                            Label(tr("多选", en: "Select", in: l), systemImage: "checkmark.circle")
                                        }
                                        if hasAudio {
                                            Button {
                                                player.seek(to: line.time)
                                                if !player.isPlaying { player.togglePlay() }
                                            } label: {
                                                Label(tr("从这里播放", en: "Play from Here", in: l), systemImage: "play.fill")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(8)
                        .glassCard(cornerRadius: 22)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            }
            .hideScrollEdgeShade()
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { _ in lastManualScroll = Date() })
            .onChange(of: activeID) { _, newID in
                // Follow playback like a lyrics view, unless the user scrolled in the last 3 seconds.
                guard let newID, player.isPlaying, Date().timeIntervalSince(lastManualScroll) > 3 else { return }
                withAnimation(.easeInOut(duration: 0.45)) {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }

    private func copy(_ line: Line) {
        UIPasteboard.general.string = line.text
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        copiedLineID = line.id
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if copiedLineID == line.id { copiedLineID = nil }
        }
    }

    private func formatTime(_ line: Line) -> String {
        if record.origin == .live {
            let dt = line.createdAt ?? record.start.addingTimeInterval(line.time)
            return wallClockText(dt)
        }
        return clockText(line.time)
    }

    private func translationSegmentView(lang l: AppLanguage) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                if !lines.isEmpty {
                    HStack {
                        if liveRecord.translatorEngine != .off {
                            Text("\(liveRecord.translatorEngine.title(in: l)) → \(LanguageCatalog.targetTitle(liveRecord.targetLanguage, in: l))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(tr("尚未翻译", en: "Not translated yet", in: l))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            showReTranslateSheet = true
                        } label: {
                            Label(
                                tr("翻译", en: "Translate", in: l),
                                systemImage: "translate"
                            )
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color.jade.opacity(0.13), in: Capsule())
                            .foregroundStyle(Color.jade)
                        }
                        .buttonStyle(.plain)
                        .disabled(session.isRecording || session.isImporting || session.isReTranscribing)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                }

                if translations.isEmpty {
                    VStack(spacing: 12) {
                        Text(tr("本次记录未开启翻译", en: "No translation recorded", in: l))
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 48)
                    Spacer()
                } else {
                    lyricsList(translations, emptyText: "", isTranslation: true, lang: l)
                }
            }
        }
    }

    private func historyAssistantView(lang l: AppLanguage) -> some View {
        let activeProfile = session.settings.activeLLMProfile
        let hasModel = session.hasActiveQAModel
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if !hasModel {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill").foregroundStyle(.orange)
                        Text(tr("尚未添加 AI 回答模型，请先在「设置 → AI 回答模型」启用本地 AI 或添加在线模型。", en: "Enable Local AI or add a model in Settings → AI Q&A Model first.", in: l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(12)
                    .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                ForEach(savedReplies) { reply in
                    ReplyBubbleCard(reply: reply, showTokenUsage: !session.isUsingLocalAIForQA && (activeProfile?.showTokenUsage ?? true))
                }
                if session.isAskingLLM {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(session.streamingQuestion)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.jade)
                            Spacer()
                            ProgressView().controlSize(.mini)
                        }
                        Text(session.streamingAnswer.isEmpty ? tr("思考中…", en: "Thinking...", in: l) : session.streamingAnswer)
                            .font(.callout)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(session.settings.effectiveQuickPrompts) { prompt in
                            Button {
                                dismissKeyboard()
                                session.askLLM(
                                    promptItem: prompt,
                                    customQuestion: "",
                                    contextLines: lines,
                                    contextTranslations: translations,
                                    targetRecord: liveRecord
                                )
                            } label: {
                                Label(prompt.title, systemImage: prompt.symbolName)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(Color.cardBackground, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(session.isAskingLLM || !hasModel)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }

                HStack(spacing: 10) {
                    TextField(tr("针对此档案向 AI 追问…", en: "Ask AI about this record...", in: l), text: $followUpText)
                        .focused($followUpFocused)
                        .submitLabel(.send)
                        .onSubmit {
                            let q = followUpText.clean
                            guard !q.isEmpty, hasModel, !session.isAskingLLM else {
                                dismissKeyboard()
                                return
                            }
                            followUpText = ""
                            dismissKeyboard()
                            session.askLLM(
                                promptItem: nil,
                                customQuestion: q,
                                contextLines: lines,
                                contextTranslations: translations,
                                targetRecord: liveRecord
                            )
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    Button {
                        let q = followUpText.clean
                        guard !q.isEmpty else { return }
                        followUpText = ""
                        dismissKeyboard()
                        session.askLLM(
                            promptItem: nil,
                            customQuestion: q,
                            contextLines: lines,
                            contextTranslations: translations,
                            targetRecord: liveRecord
                        )
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle((followUpText.clean.isEmpty || !hasModel) ? Color.secondary.opacity(0.4) : Color.jade)
                    }
                    .buttonStyle(.plain)
                    .disabled(followUpText.clean.isEmpty || session.isAskingLLM || !hasModel)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .background(AuroraBackdrop(intensity: 0.7))
        }
    }
}

/// Sheet to re-transcribe (and optionally re-translate) an existing saved archive record using a different model.
struct ReTranscribeRecordSheet: View {
    @ObservedObject var session: TranslateSession
    let record: Record
    @Environment(\.dismiss) private var dismiss

    @State private var chosenASR: ASREngine = .apple
    @State private var chosenClean = false
    @State private var chosenLocale: String = "en-US"
    @State private var chosenTranslatorCat: TranslatorCategory = .off
    @State private var chosenAIBackend: AITranslationBackend = .localHyMT
    @State private var chosenLocalModel: LocalAIModelID = .hyMT3
    @State private var chosenTarget: String = "zh-Hans"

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
                Section(tr("选择新的转录模型", en: "Choose New Transcription Engine", in: l)) {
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
                            tr("Nemotron 3.5 尚未下载，请先在「设置 → 本地模型」下载。", en: "Nemotron 3.5 is not downloaded yet. Download it in Settings first.", in: l),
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

                Section(tr("同步重新翻译（可选）", en: "Re-Translate Transcript (Optional)", in: l)) {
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
                        if chosenAIBackend == .localHyMT && !session.orderedInstalledLocalModels.isEmpty {
                            Picker(tr("本地翻译模型", en: "Local Model", in: l), selection: $chosenLocalModel) {
                                ForEach(session.orderedInstalledLocalModels) { model in
                                    Text(model.displayName).tag(model)
                                }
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
                    let reTranscribeDisabled = (chosenASR == .nemotron && !session.nemotronInstalled)
                        || (chosenASR.isNonStreaming && !session.isSpeechEngineInstalled(chosenASR))
                        || (resolvedTranslator == .hyMT && !session.hyMTInstalled)
                    Button {
                        dismiss()
                        session.reTranscribeRecord(
                            record,
                            asrEngine: chosenASR,
                            speechLocale: chosenLocale,
                            translatorEngine: resolvedTranslator,
                            localModel: resolvedTranslator == .hyMT ? chosenLocalModel : nil,
                            targetLanguage: chosenTarget,
                            clean: chosenClean
                        )
                    } label: {
                        HStack {
                            Spacer()
                            Label(tr("开始重新转录", en: "Start Re-Transcription", in: l), systemImage: "arrow.triangle.2.circlepath")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(reTranscribeDisabled)
                    .listRowBackground(reTranscribeDisabled ? Color.secondary.opacity(0.35) : Color.jade)
                } footer: {
                    Text(tr("重新转录将保留原录音文件与已有的 AI 问答记录，并替换原文与译文。", en: "Re-transcription keeps the original audio file and existing AI replies while replacing transcript and translation text.", in: l))
                }
            }
            .navigationTitle(tr("更换模型重新转录", en: "Re-transcribe", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("取消", en: "Cancel", in: l)) { dismiss() }
                }
            }
        }
        .onAppear {
            chosenASR = record.asrEngine == .apple && session.nemotronInstalled ? .nemotron : record.asrEngine
            chosenLocale = session.settings.speechLocale
            if chosenASR == .apple && chosenLocale == "auto" { chosenLocale = LanguageCatalog.deviceSpeechLocale }
            chosenClean = session.settings.cleanTranscript
            chosenTarget = record.targetLanguage
            chosenLocalModel = session.resolvedLocalTranslationModel
            switch record.translatorEngine {
            case .off: chosenTranslatorCat = .off
            case .apple: chosenTranslatorCat = .apple
            case .hyMT:
                chosenTranslatorCat = .ai
                chosenAIBackend = .localHyMT
            case .appleIntelligence:
                chosenTranslatorCat = .ai
                chosenAIBackend = .appleIntelligence
            case .openAICompatible:
                chosenTranslatorCat = .ai
                chosenAIBackend = .openAICompatible
            }
        }
    }
}

/// Sheet to re-translate an existing saved archive record using any translation engine (Apple / Local AI / Online AI)
/// directly from saved transcript text without re-running ASR or needing an audio file.
struct ReTranslateRecordSheet: View {
    @ObservedObject var session: TranslateSession
    let record: Record
    @Environment(\.dismiss) private var dismiss

    @State private var useAI = false
    @State private var chosenAIBackend: AITranslationBackend = .localHyMT
    @State private var chosenLocalModel: LocalAIModelID = .hyMT3
    @State private var chosenTarget: String = "zh-Hans"

    private var resolvedTranslator: TranslatorEngine {
        if !useAI { return .apple }
        return chosenAIBackend.engine
    }

    private var isEngineUnavailable: Bool {
        switch resolvedTranslator {
        case .hyMT: return !session.hyMTInstalled
        case .appleIntelligence: return !AppleIntelligenceEngine.isAvailable
        case .openAICompatible: return session.settings.onlineTranslator.model.clean.isEmpty
        case .apple, .off: return false
        }
    }

    var body: some View {
        let l = session.lang
        NavigationStack {
            Form {
                Section(tr("选择翻译引擎", en: "Choose Translation Engine", in: l)) {
                    Picker(tr("翻译方式", en: "Translator", in: l), selection: $useAI) {
                        Text(tr("Apple 翻译", en: "Apple Translate", in: l)).tag(false)
                        Text(tr("AI 翻译", en: "AI Translate", in: l)).tag(true)
                    }

                    if useAI {
                        Picker(tr("AI 翻译引擎", en: "AI Backend", in: l), selection: $chosenAIBackend) {
                            ForEach(session.selectableAIBackends) { backend in
                                Text(backend.title(in: l)).tag(backend)
                            }
                        }

                        if chosenAIBackend == .localHyMT {
                            if !session.orderedInstalledLocalModels.isEmpty {
                                Picker(tr("本地翻译模型", en: "Local Model", in: l), selection: $chosenLocalModel) {
                                    ForEach(session.orderedInstalledLocalModels) { model in
                                        Text(model.displayName).tag(model)
                                    }
                                }
                            } else {
                                Label(
                                    tr("请先在「设置 → 本地模型」下载本地 AI 翻译模型。", en: "Download a local AI model in Settings → Local Models first.", in: l),
                                    systemImage: "exclamationmark.triangle.fill"
                                )
                                .font(.caption)
                                .foregroundStyle(.orange)
                            }
                        } else if session.settings.onlineTranslator.model.clean.isEmpty {
                            Label(
                                tr("请先在「设置 → AI 联网 / 局域网翻译」配置并验证模型。", en: "Configure and verify a model in Settings → Online / LAN AI Translation first.", in: l),
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(.orange)
                        }
                    }

                    TargetLanguageFormRow(
                        selection: $chosenTarget,
                        allowCustom: useAI,
                        lang: l
                    )
                }

                Section {
                    Button {
                        dismiss()
                        session.reTranslateRecord(
                            record,
                            translatorEngine: resolvedTranslator,
                            localModel: resolvedTranslator == .hyMT ? chosenLocalModel : nil,
                            targetLanguage: chosenTarget
                        )
                    } label: {
                        HStack {
                            Spacer()
                            Label(tr("翻译", en: "Translate", in: l), systemImage: "translate")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isEngineUnavailable)
                    .listRowBackground(isEngineUnavailable ? Color.secondary.opacity(0.35) : Color.jade)
                } footer: {
                    Text(tr("基于现有原文翻译，保留原录音、原文与 AI 问答记录。", en: "Translates directly from the saved transcript while keeping the audio, original text, and AI replies intact.", in: l))
                }
            }
            .navigationTitle(tr("翻译", en: "Translate", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("取消", en: "Cancel", in: l)) { dismiss() }
                }
            }
        }
        .onAppear {
            chosenTarget = record.targetLanguage
            chosenLocalModel = session.resolvedLocalTranslationModel
            switch record.translatorEngine {
            case .hyMT:
                useAI = true
                chosenAIBackend = .localHyMT
            case .appleIntelligence:
                useAI = true
                chosenAIBackend = .appleIntelligence
            case .openAICompatible:
                useAI = true
                chosenAIBackend = .openAICompatible
            case .apple, .off:
                useAI = session.hyMTInstalled
                chosenAIBackend = session.settings.aiTranslationBackend
            }
        }
    }
}

/// One segment inside the record's transcript card. The segment under the playhead gets a soft
/// jade wash and a gradient marker; in multi-select mode a checkmark leads each row.
private struct LyricSegmentRow: View {
    let timeLabel: String
    let text: String
    let isActive: Bool
    let isDimmed: Bool
    let isTranslation: Bool
    let justCopied: Bool
    /// nil = not selecting; otherwise whether this row is selected.
    let selection: Bool?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HStack(alignment: .top, spacing: 10) {
            if let selected = selection {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(selected ? Color.jade : Color.secondary.opacity(0.5))
                    .padding(.top, 14)
                    .transition(.scale.combined(with: .opacity))
            }

            Capsule()
                .fill(isActive ? AnyShapeStyle(Aurora.diagonal) : AnyShapeStyle(Color.clear))
                .frame(width: 3)
                .padding(.vertical, 4)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(timeLabel)
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(isActive ? Color.jade : Color.secondary.opacity(0.8))
                    Spacer(minLength: 4)
                    if justCopied {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.jade)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Text(text)
                    .font(.system(size: 17, weight: isActive ? .semibold : (isTranslation ? .medium : .regular)))
                    .foregroundStyle(isDimmed ? Color.secondary : Color.primary)
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .background {
            if isActive {
                shape.fill(Color.jade.opacity(0.10))
            } else if selection == true {
                shape.fill(Color.jade.opacity(0.06))
            }
        }
        .animation(.easeInOut(duration: 0.28), value: isActive)
        .animation(.snappy(duration: 0.2), value: selection)
        .animation(.snappy(duration: 0.2), value: justCopied)
    }
}
