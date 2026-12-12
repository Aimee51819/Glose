import SwiftUI
import TranslateCore
import UIKit
import UniformTypeIdentifiers

/// Combined Records Library & Local File Import hub:
/// - Grouped cleanly by Date (Today / Yesterday / Calendar Date)
/// - Flag filter + swipe-to-flag
/// - Batch multi-select & batch delete via EditMode
/// - Clean icon-only badges (Mic / System Audio / File + optional Translate icon + Flag)
/// - Prominent local audio/video upload trigger -> opens pre-transcription Engine Picker sheet
struct HistoryListView: View {
    @ObservedObject var session: TranslateSession
    #if DEBUG
    @ObservedObject private var screenshotDriver = ScreenshotCaptureDriver.shared
    #endif
    @State private var searchText = ""
    @State private var flaggedOnly = false
    @State private var showFileImporter = false
    @State private var editMode: EditMode = .inactive
    @State private var selectedIDs = Set<UUID>()
    @State private var confirmBatchDelete = false

    private var filteredRecords: [Record] {
        let q = searchText.clean.lowercased()
        return session.records.filter { rec in
            if flaggedOnly && !rec.isFlagged { return false }
            if q.isEmpty { return true }
            return rec.displayTitle.lowercased().contains(q)
                || rec.asrEngine.rawValue.lowercased().contains(q)
        }
    }

    private struct DateGroup: Identifiable {
        let id: Date
        let title: String
        let items: [Record]
    }

    private var groupedRecords: [DateGroup] {
        let cal = Calendar.current
        let l = session.lang
        let grouped = Dictionary(grouping: filteredRecords) { cal.startOfDay(for: $0.start) }
        return grouped.keys.sorted(by: >).map { day in
            let title: String
            if cal.isDateInToday(day) {
                title = tr("今天", en: "Today", fr: "Aujourd'hui", es: "Hoy", in: l)
            } else if cal.isDateInYesterday(day) {
                title = tr("昨天", en: "Yesterday", fr: "Hier", es: "Ayer", in: l)
            } else {
                let df = DateFormatter()
                df.locale = Locale(identifier: l.localeIdentifier)
                df.dateStyle = .medium
                df.timeStyle = .none
                title = df.string(from: day)
            }
            let sorted = (grouped[day] ?? []).sorted { $0.start > $1.start }
            return DateGroup(id: day, title: title, items: sorted)
        }
    }

    var body: some View {
        let l = session.lang
        VStack(spacing: 0) {
            List(selection: $selectedIDs) {
                // Prominent local file upload CTA card
                if !editMode.isEditing {
                    Section {
                        Button {
                            showFileImporter = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "square.and.arrow.down.on.square.fill")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 40, height: 40)
                                    .background(Aurora.diagonal, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .shadow(color: Color.auroraJade.opacity(0.3), radius: 6, y: 2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tr("上传本地音视频转录", en: "Import Audio / Video File", in: l))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(tr("支持语音备忘录、MP3、M4A、WAV、MP4，也可从系统共享直接发来", en: "Supports Voice Memos, MP3, M4A, WAV, MP4, or iOS Share Sheet", in: l))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 2)
                        }
                        .disabled(session.isRecording || session.isImporting)
                    }
                }

                if session.isImporting {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label(session.importStage, systemImage: "waveform.badge.magnifyingglass")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Color.jade)
                                Spacer()
                                Text("\(Int(session.importProgress * 100))%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            ProgressView(value: session.importProgress)
                                .tint(.jade)
                            HStack {
                                Spacer()
                                Button(tr("取消导入", en: "Cancel", in: l), role: .destructive) {
                                    session.cancelImport()
                                }
                                .font(.caption)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }

                if groupedRecords.isEmpty && !session.isImporting {
                    ContentUnavailableView(
                        flaggedOnly
                            ? tr("暂无标星档案", en: "No Starred Records", in: l)
                            : tr("暂无转录档案", en: "No Records Yet", in: l),
                        systemImage: flaggedOnly ? "star" : "tray",
                        description: Text(tr(
                            "录制实时音频，或点击上方「上传本地音视频转录」开始。",
                            en: "Record live audio or import an audio/video file above.",
                            in: l))
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(groupedRecords) { group in
                        Section(group.title) {
                            ForEach(group.items) { record in
                                // Value-based link: the detail page is pushed onto the *owning* NavigationStack's
                                // path (RootNavigationView on iPad), so sidebar tab switches can pop it.
                                NavigationLink(value: record) {
                                    RecordRow(
                                        record: record,
                                        hasAudio: session.hasAudioFile(for: record),
                                        lang: l
                                    )
                                }
                                .tag(record.id)
                                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                    Button {
                                        session.toggleFlag(for: record)
                                    } label: {
                                        Label(
                                            record.isFlagged ? tr("取消标星", en: "Unstar", in: l) : tr("标星", en: "Star", in: l),
                                            systemImage: record.isFlagged ? "star.slash" : "star.fill"
                                        )
                                    }
                                    .tint(.orange)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        session.deleteRecord(record)
                                    } label: {
                                        Label(tr("删除", en: "Delete", in: l), systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .environment(\.editMode, $editMode)
            .readableContentWidth(880)
            .auroraBackground()

            if editMode.isEditing {
                HStack {
                    Button {
                        if selectedIDs.count == filteredRecords.count {
                            selectedIDs.removeAll()
                        } else {
                            selectedIDs = Set(filteredRecords.map(\.id))
                        }
                    } label: {
                        Text(selectedIDs.count == filteredRecords.count
                             ? tr("取消全选", en: "Deselect All", in: l)
                             : tr("全选", en: "Select All", in: l))
                            .font(.subheadline.weight(.medium))
                    }
                    Spacer()
                    Button(role: .destructive) {
                        confirmBatchDelete = true
                    } label: {
                        Label(
                            trf("删除选中 ({0})", en: "Delete ({0})", "\(selectedIDs.count)", in: l),
                            systemImage: "trash"
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                    .disabled(selectedIDs.isEmpty)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(.bar)
            }
        }
        .navigationDestination(for: Record.self) { record in
            RecordDetailView(session: session, record: record)
        }
        #if DEBUG
        .navigationDestination(item: $screenshotDriver.pushedRecord) { record in
            RecordDetailView(session: session, record: record)
        }
        #endif
        .searchable(text: $searchText, prompt: tr("搜索档案标题", en: "Search library", in: l))
        .navigationTitle(tr("档案与导入", en: "Library & Import", fr: "Archives & Import", es: "Archivo e Importar", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !editMode.isEditing {
                    Button {
                        withAnimation(.snappy(duration: 0.18)) { flaggedOnly.toggle() }
                    } label: {
                        Image(systemName: flaggedOnly ? "star.fill" : "star")
                            .foregroundStyle(flaggedOnly ? .orange : .primary)
                    }
                    .accessibilityLabel(tr("仅看标星", en: "Filter Starred", in: l))

                    Button {
                        showFileImporter = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(session.isRecording || session.isImporting)
                }

                if !session.records.isEmpty {
                    Button {
                        withAnimation {
                            if editMode.isEditing {
                                editMode = .inactive
                                selectedIDs.removeAll()
                            } else {
                                editMode = .active
                            }
                        }
                    } label: {
                        Text(editMode.isEditing ? tr("完成", en: "Done", in: l) : tr("管理", en: "Select", in: l))
                    }
                }
            }
        }
        .confirmationDialog(
            trf("确定要删除选中的 {0} 条档案吗？", en: "Delete {0} selected records?", "\(selectedIDs.count)", in: l),
            isPresented: $confirmBatchDelete,
            titleVisibility: .visible
        ) {
            Button(tr("永久删除", en: "Delete Permanently", in: l), role: .destructive) {
                session.deleteRecords(ids: selectedIDs)
                selectedIDs.removeAll()
                editMode = .inactive
            }
            Button(tr("取消", en: "Cancel", in: l), role: .cancel) {}
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.audio, .mpeg4Movie, .quickTimeMovie, .mp3, .wav, .mpeg4Audio],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                session.stageIncomingAudioFile(url)
            }
        }
    }
}

/// Clean icon-only badges: mic / system audio / file + optional translate icon + flag + time.
private struct RecordRow: View {
    let record: Record
    let hasAudio: Bool
    let lang: AppLanguage

    private var sourceIconName: String {
        if record.origin == .imported { return "doc.fill" }
        return record.audioSource == .systemAudio ? "speaker.wave.2.fill" : "mic.fill"
    }

    var body: some View {
        HStack(spacing: 12) {
            // Compact icon-only indicator (NO awkward text pill!)
            HStack(spacing: 4) {
                Image(systemName: sourceIconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.jade)
                if record.translatorEngine != .off {
                    Image(systemName: "translate")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.jadeBright)
                }
            }
            .frame(minWidth: 38, minHeight: 38)
            .padding(.horizontal, 6)
            .background(Color.jade.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.jade.opacity(0.14), lineWidth: 1))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(record.displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if record.isFlagged {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    Spacer(minLength: 4)
                    Text(wallClockText(record.start))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                HStack(spacing: 8) {
                    Text(record.asrEngine.title(in: lang))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if record.duration > 0 {
                        Text(clockText(record.duration))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if !hasAudio {
                        Image(systemName: "waveform.slash")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .padding(.vertical, 3)
    }
}
