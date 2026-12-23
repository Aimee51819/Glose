import SwiftUI
import TranslateCore
import UIKit

struct SpeakerCaptionsView: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject var speakers: SpeakerTracker
    var fontSize: CGFloat
    var showOriginal: Bool
    var allowsCorrection = true

    @State private var following = true
    @State private var correcting: Line?

    private var hasTranslation: Bool { session.settings.translatorEngine != .off }

    var body: some View {
        let l = session.lang
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    FinishedRows(
                        lines: session.lines, translations: session.translations, profiles: speakers.speakers,
                        fontSize: fontSize, showOriginal: showOriginal || !hasTranslation, hasTranslation: hasTranslation,
                        lang: l, onTap: { if allowsCorrection { correcting = $0 } }
                    )
                    .equatable()
                    liveRow(lang: l)
                    Color.clear.frame(height: 1).id("speaker-bottom")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
                    if following { proxy.scrollTo("speaker-bottom", anchor: .bottom) }
                }
            }
            .hideScrollEdgeShade()
            .onScrollPhaseChange { _, phase, context in
                if phase == .interacting {
                    following = false
                } else if phase == .idle {
                    let g = context.geometry
                    if g.contentOffset.y + g.containerSize.height >= g.contentSize.height + g.contentInsets.bottom - 60 { following = true }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !following {
                    Button {
                        following = true
                        withAnimation(.snappy(duration: 0.2)) { proxy.scrollTo("speaker-bottom", anchor: .bottom) }
                    } label: {
                        Label(tr("最新", en: "Latest", in: l), systemImage: "arrow.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Aurora.linear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                }
            }
        }
        .onChange(of: session.isRecording) { _, recording in if recording { following = true } }
        .sheet(item: $correcting) { line in
            SpeakerCorrectionSheet(session: session, speakers: speakers, line: line)
                .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder
    private func liveRow(lang l: AppLanguage) -> some View {
        let original = session.livePartialLine?.text ?? ""
        let preview = session.livePartialTranslation?.text ?? ""
        if !original.isEmpty || !preview.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                if let current = speakers.profile(speakers.currentSpeakerID) {
                    SpeakerLabel(tag: SpeakerTag(id: current.id), profile: current, lang: l).opacity(0.7)
                } else {
                    SpeakerLabel(tag: nil, profile: nil, lang: l)
                }
                if !original.isEmpty, showOriginal || !hasTranslation || preview.isEmpty {
                    liveLineText(original, confirmed: session.livePartialConfirmedLength,
                                 final: .secondary, pending: Color.secondary.opacity(0.75))
                        .font(.system(size: hasTranslation ? fontSize * 0.8 : fontSize))
                }
                if !preview.isEmpty {
                    Text(preview)
                        .font(.system(size: fontSize, weight: .medium))
                        .foregroundStyle(Color.jade)
                }
            }
            .lineSpacing(4)
            .padding(.vertical, 8)
            .padding(.leading, 13)
        } else if session.lines.isEmpty {
            Text(session.isRecording ? tr("正在聆听语音…", en: "Listening...", in: l) : "")
                .font(.callout)
                .foregroundStyle(.tertiary)
        }
    }
}

private struct FinishedRows: View, Equatable {
    let lines: [Line]
    let translations: [Line]
    let profiles: [SpeakerProfile]
    let fontSize: CGFloat
    let showOriginal: Bool
    let hasTranslation: Bool
    let lang: AppLanguage
    let onTap: (Line) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.lines == b.lines && a.translations == b.translations && a.profiles == b.profiles && a.fontSize == b.fontSize
            && a.showOriginal == b.showOriginal && a.hasTranslation == b.hasTranslation && a.lang == b.lang
    }

    var body: some View {
        let translated = Dictionary(translations.compactMap { t in t.sourceID.map { ($0, t.text) } }, uniquingKeysWith: { $1 })
        let people = Dictionary(profiles.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        LazyVStack(alignment: .leading, spacing: 4) {
            ForEach(lines) { line in
                row(line, translation: translated[line.id], profile: line.speaker?.id.flatMap { people[$0] })
            }
        }
    }

    private func row(_ line: Line, translation: String?, profile: SpeakerProfile?) -> some View {
        Button { onTap(line) } label: {
            HStack(alignment: .top, spacing: 10) {
                Capsule()
                    .fill(SpeakerPalette.color(profile).opacity(profile == nil ? 0.3 : 0.9))
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        SpeakerLabel(tag: line.speaker, profile: profile, lang: lang)
                        if let time = line.createdAt {
                            Text(wallClockText(time)).font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                        }
                    }
                    if showOriginal {
                        Text(line.text)
                            .font(.system(size: hasTranslation ? fontSize * 0.8 : fontSize, weight: hasTranslation ? .regular : .medium))
                            .foregroundStyle(hasTranslation ? .secondary : .primary)
                    }
                    if let translation {
                        Text(translation)
                            .font(.system(size: fontSize, weight: .medium))
                            .foregroundStyle(.primary)
                    } else if hasTranslation, !showOriginal {
                        Text(line.text)
                            .font(.system(size: fontSize * 0.8))
                            .foregroundStyle(.tertiary)
                    }
                }
                .multilineTextAlignment(.leading)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                UIPasteboard.general.string = [line.text, translation].compactMap { $0 }.joined(separator: "\n")
            } label: { Label(tr("复制", en: "Copy", in: lang), systemImage: "doc.on.doc") }
        }
        .accessibilityHint(tr("更正说话人", en: "Correct the speaker", in: lang))
    }
}

struct SpeakerCorrectionSheet: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject var speakers: SpeakerTracker
    let line: Line
    @State private var newName = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let l = session.lang
        NavigationStack {
            List {
                Section { Text(line.text).font(.subheadline).foregroundStyle(.secondary) }
                Section(tr("这句话是谁说的？", en: "Who said this?", in: l)) {
                    ForEach(speakers.speakers) { person in
                        choice(person.id) { SpeakerLabel(tag: SpeakerTag(id: person.id), profile: person, lang: l) }
                    }
                    choice(nil) { SpeakerLabel(tag: SpeakerTag(id: nil), profile: nil, lang: l) }
                    HStack {
                        TextField(tr("新的说话人", en: "Someone new", in: l), text: $newName)
                            .submitLabel(.done)
                            .onSubmit(addNew)
                        Button(tr("添加", en: "Add", in: l), action: addNew).disabled(newName.clean.isEmpty)
                    }
                }
            }
            .navigationTitle(tr("更正说话人", en: "Correct Speaker", in: l))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("取消", en: "Cancel", in: l)) { dismiss() } } }
        }
    }

    private func choice(_ id: String?, @ViewBuilder label: () -> some View) -> some View {
        Button {
            session.assignSpeaker(id, toLine: line.id)
            dismiss()
        } label: {
            HStack {
                label()
                Spacer()
                if line.speaker != nil, line.speaker?.id == id { Image(systemName: "checkmark").foregroundStyle(Color.jade) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func addNew() {
        guard !newName.clean.isEmpty else { return }
        session.assignSpeaker(speakers.addSpeaker(name: newName), toLine: line.id)
        dismiss()
    }
}
