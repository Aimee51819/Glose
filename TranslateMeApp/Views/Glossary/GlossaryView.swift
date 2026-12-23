import SwiftUI
import TranslateCore
import UniformTypeIdentifiers

struct GlossaryView: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject var library: GlossaryLibrary
    @State private var importing = false
    @State private var report: String?

    var body: some View {
        let l = session.lang
        Form {
            Section {
                Toggle(tr("使用术语表", en: "Use Glossary", in: l), isOn: $session.settings.glossaryEnforcement)
                    .tint(.jade)
                Picker(tr("当前术语表", en: "Active Glossary", in: l), selection: $session.settings.activeGlossaryID) {
                    Text(tr("无", en: "None", in: l)).tag(UUID?.none)
                    ForEach(library.profiles) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                if session.settings.glossaryEnforcement, let problem = problem(in: l) {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                }
                Stepper(value: $session.settings.translationContextTurns, in: 0...10) {
                    HStack {
                        Text(tr("上下文句数", en: "Context Sentences", in: l))
                        Spacer()
                        Text("\(session.settings.translationContextTurns)").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text(tr("只有句子里出现的词条和最近几句对话会发送给翻译服务，整份术语表不会上传。",
                        en: "Only the entries found in a sentence and the last few sentences are sent to the translation service, never the whole glossary.", in: l))
            }

            Section(tr("术语表", en: "Glossaries", in: l)) {
                ForEach(library.profiles) { profile in
                    NavigationLink {
                        GlossaryEditorView(session: session, library: library, id: profile.id)
                    } label: {
                        HStack {
                            Text(profile.name)
                            Spacer()
                            Text("\(profile.entries.count)").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
                .onDelete { offsets in offsets.map { library.profiles[$0].id }.forEach(delete) }
                Button { importing = true } label: { Label(tr("导入 JSON", en: "Import JSON", in: l), systemImage: "square.and.arrow.down") }
                Button {
                    let profile = GlossaryProfile(name: tr("新术语表", en: "New Glossary", in: l))
                    attempt { try library.save(profile) }
                    if session.settings.activeGlossaryID == nil { session.settings.activeGlossaryID = profile.id }
                } label: { Label(tr("新建", en: "New Glossary", in: l), systemImage: "plus") }
            }
        }
        .navigationTitle(tr("术语表", en: "Glossary", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText]) { result in
            attempt { try load(result.get()) }
        }
        .alert(tr("术语表", en: "Glossary", in: l), isPresented: Binding(get: { report != nil }, set: { if !$0 { report = nil } })) {
            Button(tr("好", en: "OK", in: l)) {}
        } message: { Text(report ?? "") }
    }

    private func problem(in l: AppLanguage) -> String? {
        if session.settings.translatorEngine != .openAICompatible {
            return tr("术语表只用于 AI 联网翻译（如 DeepSeek）。", en: "The glossary only works with online AI translation, such as DeepSeek.", in: l)
        }
        if session.settings.targetLanguage.baseLanguage != "en" {
            return tr("术语表只用于译成英语。", en: "The glossary only works when translating into English.", in: l)
        }
        if session.settings.activeGlossaryID == nil { return tr("请选择一份术语表。", en: "Choose a glossary.", in: l) }
        return nil
    }

    private func load(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let l = session.lang
        if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > GlossaryCodec.maxBytes {
            throw Failure(tr("文件过大。", en: "The file is too large.", in: l))
        }
        let result = try library.importJSON(Data(contentsOf: url), name: url.deletingPathExtension().lastPathComponent)
        session.settings.activeGlossaryID = result.profile.id
        report = GlossaryView.summary(imported: result.profile.entries.count, issues: result.issues, lang: l)
    }

    static func summary(imported: Int, issues: [GlossaryIssue], lang: AppLanguage) -> String {
        let head = trf("已导入 {0} 条。", en: "Imported {0} entries.", "\(imported)", in: lang)
        let shown = issues.prefix(6).map { $0.message(in: lang) }
        let more = issues.count > 6 ? [trf("另有 {0} 条提示。", en: "{0} more notes.", "\(issues.count - 6)", in: lang)] : []
        return ([head] + shown + more).joined(separator: "\n")
    }

    private func delete(_ id: UUID) {
        attempt { try library.delete(id) }
        if session.settings.activeGlossaryID == id { session.settings.activeGlossaryID = nil }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { if (error as? CocoaError)?.code != .userCancelled { report = error.localizedDescription } }
    }
}

struct GlossaryEditorView: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject var library: GlossaryLibrary
    let id: UUID
    @State private var name = ""
    @State private var search = ""
    @State private var editing: GlossaryEntry?
    @State private var exporting = false
    @State private var exportFile: GlossaryFile?
    @State private var report: String?

    private var profile: GlossaryProfile { library.profile(id) ?? GlossaryProfile(id: id, name: name) }

    private var shown: [GlossaryEntry] {
        let q = search.clean
        guard !q.isEmpty else { return profile.entries }
        return profile.entries.filter { e in (e.surfaces + [e.en]).contains { $0.localizedCaseInsensitiveContains(q) } }
    }

    var body: some View {
        let l = session.lang
        List {
            Section {
                TextField(tr("名称", en: "Name", in: l), text: $name)
                    .submitLabel(.done)
                    .onSubmit(rename)
            }
            Section {
                Button { editing = GlossaryEntry(zh: "", en: "") } label: { Label(tr("添加词条", en: "Add Entry", in: l), systemImage: "plus") }
                ForEach(shown) { entry in
                    Button { editing = entry } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(entry.zh).font(.body.weight(.medium))
                                Spacer()
                                Text(entry.en).foregroundStyle(.secondary)
                            }
                            let details = [entry.type].compactMap { $0 } + entry.aliases
                            if !details.isEmpty {
                                Text(details.joined(separator: " · ")).font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    let gone = Set(offsets.map { shown[$0].id })
                    update { $0.entries.removeAll { gone.contains($0.id) } }
                }
            } header: { Text(trf("词条（{0}）", en: "Entries ({0})", "\(profile.entries.count)", in: l)) }
        }
        .searchable(text: $search)
        .navigationTitle(profile.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button {
                do {
                    exportFile = GlossaryFile(data: try GlossaryCodec.export(profile.entries))
                    exporting = true
                } catch { report = error.localizedDescription }
            } label: { Label(tr("导出 JSON", en: "Export JSON", in: l), systemImage: "square.and.arrow.up") }
        }
        .onAppear { name = profile.name }
        .onDisappear(perform: rename)
        .fileExporter(isPresented: $exporting, document: exportFile, contentType: .json, defaultFilename: profile.name) { result in
            if case .failure(let error) = result { report = error.localizedDescription }
        }
        .sheet(item: $editing) { entry in
            GlossaryEntrySheet(entry: entry, lang: l) { saved in
                update { profile in
                    if let i = profile.entries.firstIndex(where: { $0.id == saved.id }) { profile.entries[i] = saved } else { profile.entries.insert(saved, at: 0) }
                }
            }
        }
        .alert(tr("术语表", en: "Glossary", in: l), isPresented: Binding(get: { report != nil }, set: { if !$0 { report = nil } })) {
            Button(tr("好", en: "OK", in: l)) {}
        } message: { Text(report ?? "") }
    }

    private func rename() {
        guard let current = library.profile(id), let new = name.clean.nonEmpty, new != current.name else { return }
        update { $0.name = new }
    }

    private func update(_ change: (inout GlossaryProfile) -> Void) {
        var next = profile
        change(&next)
        do {
            let issues = try library.save(next).filter { $0.kind != .singleCharacter }
            if !issues.isEmpty { report = issues.prefix(6).map { $0.message(in: session.lang) }.joined(separator: "\n") }
        } catch { report = error.localizedDescription }
    }
}

struct GlossaryEntrySheet: View {
    @State var entry: GlossaryEntry
    let lang: AppLanguage
    let onSave: (GlossaryEntry) -> Void
    @State private var aliases = ""
    @State private var type = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField(tr("中文", en: "Chinese", in: lang), text: $entry.zh)
                TextField(tr("英文", en: "English", in: lang), text: $entry.en).autocorrectionDisabled()
                TextField(tr("别名（用逗号分隔）", en: "Aliases, separated by commas", in: lang), text: $aliases)
                TextField(tr("类型，如 character、place、item", en: "Type, such as character, place, item", in: lang), text: $type)
                    .textInputAutocapitalization(.never)
            }
            .navigationTitle(tr("词条", en: "Entry", in: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("取消", en: "Cancel", in: lang)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("保存", en: "Save", in: lang)) {
                        entry.aliases = aliases.split(whereSeparator: { ",，、\n".contains($0) }).map { String($0).clean }.filter { !$0.isEmpty }
                        entry.type = type.clean.nonEmpty
                        onSave(entry)
                        dismiss()
                    }
                    .disabled(entry.zh.clean.isEmpty || entry.en.clean.isEmpty)
                }
            }
        }
        .onAppear {
            aliases = entry.aliases.joined(separator: "，")
            type = entry.type ?? ""
        }
        .presentationDetents([.medium, .large])
    }
}

struct GlossaryFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
