import SwiftUI
import TranslateCore

struct SpeakersView: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject var speakers: SpeakerTracker
    @State private var newName = ""

    var body: some View {
        let l = session.lang
        Form {
            Section {
                Toggle(tr("区分说话人", en: "Detect Speakers", in: l), isOn: $session.settings.speakerDiarization)
                    .tint(.jade)
                    .disabled(session.isRecording)
                ModelDownloadRow(
                    title: tr("说话人识别模型", en: "Speaker Models", in: l),
                    subtitle: tr("Nemotron 3 Diarization 与 WeSpeaker，全部在设备上运行（下载约 230 MB）", en: "Nemotron 3 Diarization and WeSpeaker, on-device only (~230 MB download)", in: l),
                    installed: speakers.isInstalled,
                    installedBytes: 0,
                    isDownloading: speakers.downloadProgress != nil,
                    progress: speakers.downloadProgress ?? 0,
                    stage: speakers.downloadStage,
                    isLoaded: speakers.isActive,
                    lang: l,
                    onDownload: { speakers.download(source: session.settings.modelDownloadSource) },
                    onCancel: { speakers.cancelDownload() }
                )
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if speakers.isInstalled, !speakers.isActive {
                        Button(role: .destructive) { speakers.deleteModels() } label: {
                            Label(tr("删除", en: "Delete", in: l), systemImage: "trash")
                        }
                    }
                }
                statusRow(lang: l)
            } footer: {
                Text(session.isRecording
                     ? tr("开关在下次开始时生效。", en: "The switch applies from the next recording.", in: l)
                     : tr("说话人标签会比字幕晚一两秒出现；听不准时显示「未知」。", en: "Speaker names appear a second or two after the captions. When it isn't sure, a line shows Unknown.", in: l))
            }

            Section {
                Picker(tr("预计人数", en: "Expected Speakers", in: l), selection: $session.settings.expectedSpeakers) {
                    Text(tr("自动", en: "Automatic", in: l)).tag(0)
                    ForEach(Settings.expectedSpeakersRange, id: \.self) { Text("\($0)").tag($0) }
                }
            } footer: {
                Text(tr("识别出的声音不会超过这个人数，其他声音显示为「未知」。如果同一个人被分成两个，合并后会空出名额。",
                        en: "No more voices than this are told apart. Any other voice shows Unknown. If one person appears twice, merging them frees a place.", in: l))
            }

            if speakers.isInstalled { enrollmentSection(lang: l) }

            Section {
                if speakers.speakers.isEmpty {
                    Text(tr("还没有说话人。开始转译后会自动出现。", en: "No one yet. People appear here once they speak.", in: l))
                        .foregroundStyle(.secondary)
                }
                ForEach(speakers.speakers) { person in
                    NavigationLink {
                        SpeakerDetailView(session: session, speakers: speakers, id: person.id)
                    } label: {
                        HStack {
                            SpeakerLabel(tag: SpeakerTag(id: person.id), profile: person, lang: l)
                            Spacer()
                            if person.isEnrolled {
                                Image(systemName: "waveform.badge.checkmark")
                                    .foregroundStyle(Color.jade)
                                    .accessibilityLabel(tr("已登记声音", en: "Voice registered", in: l))
                            }
                        }
                    }
                }
                .onDelete { offsets in offsets.map { speakers.speakers[$0].id }.forEach(speakers.remove) }
            } header: {
                Text(tr("说话人", en: "People", in: l))
            }

            Section {
                Toggle(tr("保留声音到下次转译", en: "Keep Voices for the Next Session", in: l), isOn: $session.settings.keepVoicesBetweenSessions)
                    .tint(.jade)
                if speakers.holdsVoiceData, !session.isRecording {
                    Button(tr("立即删除声音数据", en: "Delete Voice Data Now", in: l), role: .destructive) { speakers.endSession() }
                }
            } footer: {
                Text(tr("声音特征只在内存中，从不保存或上传。默认在每次转译结束时删除；打开此选项后保留到关闭应用。",
                        en: "Voice data stays in memory and is never saved or uploaded. It is deleted when a session ends. With this on, it is kept until the app closes.", in: l))
            }
        }
        .navigationTitle(tr("说话人", en: "Speakers", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .task { await speakers.refreshInstalled() }
        .onDisappear { session.cancelEnrollment() }
        .alert(tr("说话人", en: "Speakers", in: l), isPresented: Binding(get: { speakers.message != nil }, set: { if !$0 { speakers.message = nil } })) {
            Button(tr("好", en: "OK", in: l)) {}
        } message: { Text(speakers.message ?? "") }
    }

    @ViewBuilder
    private func statusRow(lang l: AppLanguage) -> some View {
        switch speakers.status {
        case .loading:
            HStack { ProgressView().controlSize(.small); Text(tr("正在加载…", en: "Loading…", in: l)).foregroundStyle(.secondary) }
        case .failed(let text):
            Label(text, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
        case .suspended:
            Label(tr("因设备过热暂停", en: "Stopped because the device is too hot", in: l), systemImage: "thermometer.high").font(.caption).foregroundStyle(.orange)
        case .idle, .running:
            EmptyView()
        }
    }

    private func enrollmentSection(lang l: AppLanguage) -> some View {
        Section {
            switch speakers.enrollment {
            case .idle:
                TextField(tr("姓名或角色名", en: "Name or character", in: l), text: $newName).submitLabel(.done)
                Button {
                    session.enrollSpeaker(name: newName)
                } label: {
                    Label(tr("录制声音", en: "Record Voice", in: l), systemImage: "mic.badge.plus")
                }
                .disabled(session.isRecording || newName.clean.isEmpty)
                Button {
                    speakers.addSpeaker(name: newName)
                    newName = ""
                } label: {
                    Label(tr("仅添加名字", en: "Add Name Only", in: l), systemImage: "person.badge.plus")
                }
                .disabled(newName.clean.isEmpty)
            case .listening(let speech):
                VStack(alignment: .leading, spacing: 8) {
                    Text(trf("请 {0} 用平常的声音说几句话…", en: "Ask {0} to talk normally for a few seconds…", newName, in: l))
                    ProgressView(value: min(1, speech / SpeakerTracker.enrollmentSeconds)).tint(.jade)
                    Button(tr("取消", en: "Cancel", in: l), role: .cancel) { session.cancelEnrollment() }
                }
            case .processing:
                HStack { ProgressView().controlSize(.small); Text(tr("正在处理…", en: "Processing…", in: l)) }
            }
        } header: {
            Text(tr("登记参与者（可选）", en: "Register Participants (Optional)", in: l))
        } footer: {
            Text(tr("开始前每人录约 6 秒，识别更准。跳过也可以，之后再改名。", en: "About 6 seconds per person before you start makes names more accurate. You can skip this and rename people later.", in: l))
        }
        .onChange(of: speakers.enrollment) { old, new in
            if old == .processing, new == .idle, speakers.speakers.last?.name == newName.clean { newName = "" }
        }
    }
}

struct SpeakerDetailView: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject var speakers: SpeakerTracker
    let id: String
    @State private var name = ""
    @State private var merging: SpeakerProfile?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let l = session.lang
        let person = speakers.profile(id)
        Form {
            Section(tr("名字", en: "Name", in: l)) {
                TextField(tr("姓名或角色名", en: "Name or character", in: l), text: $name)
                    .submitLabel(.done)
                    .onChange(of: name) { _, new in speakers.rename(id, to: new) }
            }
            Section(tr("颜色", en: "Color", in: l)) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 10) {
                    ForEach(SpeakerPalette.colors.indices, id: \.self) { index in
                        let selected = (person?.colorIndex ?? -1) % SpeakerPalette.colors.count == index
                        Button { speakers.setColor(id, index: index) } label: {
                            Circle()
                                .fill(SpeakerPalette.colors[index])
                                .frame(width: 32, height: 32)
                                .overlay { if selected { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } }
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(trf("颜色 {0}", en: "Color {0}", "\(index + 1)", in: l))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            let others = speakers.speakers.filter { $0.id != id }
            if !others.isEmpty {
                Section {
                    ForEach(others) { other in
                        Button { merging = other } label: { SpeakerLabel(tag: SpeakerTag(id: other.id), profile: other, lang: l) }
                    }
                } header: {
                    Text(tr("和谁是同一个人？", en: "Same person as…", in: l))
                } footer: {
                    Text(tr("所有台词都会改到选中的人名下。", en: "All lines move to the person you choose.", in: l))
                }
            }
            Section {
                Button(tr("移除", en: "Remove", in: l), role: .destructive) {
                    speakers.remove(id)
                    dismiss()
                }
            }
        }
        .navigationTitle(person?.displayName(in: l) ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { name = person?.name ?? "" }
        .confirmationDialog(tr("合并说话人？", en: "Merge speakers?", in: l), isPresented: Binding(get: { merging != nil }, set: { if !$0 { merging = nil } }),
                            titleVisibility: .visible, presenting: merging) { target in
            Button(trf("合并到 {0}", en: "Merge into {0}", target.displayName(in: l), in: l)) {
                speakers.merge(id, into: target.id)
                dismiss()
            }
        }
    }
}
