import Foundation

@MainActor
extension TranslateSession {
    func connectSpeakersAndGlossary() {
        speakers.onResolved = { [weak self] id, pieces in self?.applySpeakers(pieces, to: id) }
        speakers.onSpeakerReplaced = { [weak self] old, new in self?.replaceSpeaker(old, with: new) }
        speakers.onProfilesChanged = { [weak self] in
            guard let self, self.lines.contains(where: { $0.speaker != nil }) else { return }
            self.scheduleRecordRewrite()
        }
        glossaries.onChange = { [weak self] in self?.applyGlossary() }
        applyGlossary()
    }

    func applyGlossary() {
        let entries = glossaries.profile(settings.activeGlossaryID)?.entries
        glossaryUpdate = Task { [segmentTranslator, previous = glossaryUpdate] in
            await previous?.value
            await segmentTranslator.setGlossary(entries)
        }
    }

    func translateOnline(_ text: String, settings: Settings) async throws -> String {
        guard settings.glossaryEnforcement, settings.activeGlossaryID != nil else {
            return try await OpenAICompatibleTranslator.translate(text, settings: settings)
        }
        await glossaryUpdate?.value
        return try await segmentTranslator.translate(text, settings: settings, speakerTag: nil, useContext: false)
    }

    func commitWithSpeakers(_ line: Line) {
        let rows = speakers.attribute(line).map { Self.split(line, into: $0) } ?? [line]
        speakerRecord = settings.saveLiveHistory ? activeRecord : nil
        for row in rows {
            lines.append(row)
            if let record = speakerRecord { try? store.appendRow(row, name: "transcript", to: record) }
            coordinator?.submit(row)
        }
    }

    static func split(_ line: Line, into pieces: [SpeakerPiece]) -> [Line] {
        guard pieces.count > 1 else {
            var line = line
            line.speaker = pieces.first?.tag
            return [line]
        }
        return pieces.map { piece in
            Line(time: max(line.time, piece.start), text: piece.text.clean, createdAt: line.createdAt, speaker: piece.tag)
        }
    }

    func applySpeakers(_ pieces: [SpeakerPiece], to id: UUID) {
        guard let index = lines.firstIndex(where: { $0.id == id }), lines[index].speaker?.manual != true else { return }
        let parts = Self.split(lines[index], into: pieces)
        lines.replaceSubrange(index...index, with: parts)
        if parts.count == 1, let tag = parts[0].speaker {
            setTranslationSpeaker(tag, of: id)
            coordinator?.setSpeaker(tag, lineID: id)
        } else {
            translations.removeAll { $0.sourceID == id }
            coordinator?.replace(lineID: id, with: parts)
        }
        scheduleRecordRewrite()
    }

    private func setTranslationSpeaker(_ tag: SpeakerTag, of id: UUID) {
        for i in translations.indices where translations[i].sourceID == id { translations[i].speaker = tag }
    }

    public func assignSpeaker(_ speakerID: String?, toLine id: UUID) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        let tag = SpeakerTag(id: speakerID, manual: true)
        lines[index].speaker = tag
        setTranslationSpeaker(tag, of: id)
        coordinator?.setSpeaker(tag, lineID: id)
        scheduleRecordRewrite()
    }

    func replaceSpeaker(_ old: String, with new: String?) {
        for i in lines.indices where lines[i].speaker?.id == old { lines[i].speaker?.id = new }
        for i in translations.indices where translations[i].speaker?.id == old { translations[i].speaker?.id = new }
        scheduleRecordRewrite()
    }

    func scheduleRecordRewrite() {
        guard speakerRecord != nil else { return }
        recordRewriteTask?.cancel()
        recordRewriteTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { self?.rewriteRecord() }
        }
    }

    func rewriteRecord() {
        recordRewriteTask?.cancel()
        recordRewriteTask = nil
        guard let record = speakerRecord,
              FileManager.default.fileExists(atPath: store.folder(for: record).appendingPathComponent("record.json").path) else { return }
        try? store.replaceRows(lines, name: "transcript", in: record)
        try? store.replaceRows(ordered(translations), name: "translations", in: record)
        let present = Set(lines.compactMap { $0.speaker?.id })
        try? store.replaceRows(speakers.speakers.filter { present.contains($0.id) }, name: "speakers", in: record)
    }

    func finishSpeakerRecord() {
        if speakerRecord != nil { rewriteRecord() }
        if !settings.keepVoicesBetweenSessions && !restartingRecording { speakers.endSession() }
    }

    public func enrollSpeaker(name: String) {
        guard !isRecording, enrollmentTask == nil, let microphone else { return }
        enrollmentGeneration += 1
        let run = enrollmentGeneration
        speakers.enrollment = .listening(speech: 0)
        enrollmentTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if run == self.enrollmentGeneration {
                    self.enrollmentTask = nil
                    self.speakers.enrollment = .idle
                }
            }
            do {
                let frames = try await microphone.startCapture(
                    enableVoiceProcessing: self.settings.enableVoiceProcessing,
                    onLevel: { [weak self] level in self?.meter.updateLevel(level) },
                    onIsolationChanged: { _ in }
                )
                defer { microphone.stopCapture() }
                try Task.checkCancellation()
                var collector = EnrollmentAudio()
                for await frame in frames {
                    try Task.checkCancellation()
                    collector.add(frame.data.pcm16Floats)
                    self.speakers.enrollment = .listening(speech: collector.speechSeconds)
                    if collector.isDone { break }
                }
                microphone.stopCapture()
                try Task.checkCancellation()
                guard collector.speechSeconds >= EnrollmentAudio.minimum else {
                    throw Failure(tr("没有听到足够的说话声，请靠近一些再试一次。", en: "Not enough speech was heard. Move closer and try again.", in: self.lang))
                }
                self.speakers.enrollment = .processing
                _ = try await self.speakers.enroll(name: name, samples: collector.speech)
            } catch is CancellationError {
            } catch {
                self.speakers.message = error.localizedDescription
            }
        }
    }

    public func cancelEnrollment() {
        enrollmentTask?.cancel()
        enrollmentTask = nil
        enrollmentGeneration += 1
        if speakers.enrollment != .idle { microphone?.stopCapture() }
        speakers.enrollment = .idle
    }
}

struct EnrollmentAudio {
    static let minimum = 3.0
    static let timeout = 20.0

    private(set) var speech = [Float]()
    private var heard = 0
    private var pending = [Float]()
    private var noiseFloor: Float = 0.01

    var speechSeconds: Double { Double(speech.count) / 16_000 }
    var isDone: Bool { speechSeconds >= SpeakerTracker.enrollmentSeconds || Double(heard) / 16_000 >= Self.timeout }

    mutating func add(_ samples: [Float]) {
        heard += samples.count
        pending += samples
        while pending.count >= 1_600 {
            let block = Array(pending.prefix(1_600))
            pending.removeFirst(1_600)
            let level = (block.reduce(0) { $0 + $1 * $1 } / Float(block.count)).squareRoot()
            noiseFloor = level < noiseFloor ? level : noiseFloor * 1.01
            if level > max(0.004, min(noiseFloor * 2.5, 0.03)) { speech += block }
        }
    }
}
