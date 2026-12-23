import Foundation
import XCTest
@testable import TranslateCore

private func voice(_ axis: Int, noise: Float = 0, toward other: Int = 200) -> [Float] {
    var v = [Float](repeating: 0, count: 256)
    v[axis] = 1
    v[other] += noise
    return v
}

private func update(_ turns: [(slot: Int, from: Double, to: Double, voice: [Float]?)], through end: Double, from start: Double = 0) -> DiarizationUpdate {
    let count = Int((end / 0.04).rounded()), first = Int((start / 0.04).rounded())
    var masks = [UInt8](repeating: 0, count: count - first)
    for t in turns {
        for hop in Int((t.from / 0.04).rounded())..<Int((t.to / 0.04).rounded()) { masks[hop - first] |= 1 << t.slot }
    }
    let windows = turns.map { SpeakerWindow(slot: $0.slot, start: $0.from, end: $0.to, soloSeconds: $0.to - $0.from, continues: false, embedding: $0.voice) }
    return DiarizationUpdate(masks: masks, windows: windows, settledThrough: end)
}

private func words(_ text: String, from start: Double, each: Double = 0.2) -> [TimedWord] {
    text.enumerated().map { TimedWord(text: String($1), start: start + Double($0) * each, end: start + Double($0 + 1) * each) }
}

final class SpeakerRegistryTests: XCTestCase {
    func testIdentitySurvivesSlotChangesAndManyPeople() {
        var registry = SpeakerRegistry()
        let ids = (0..<4).map { registry.identify(slot: $0, embedding: voice($0), seconds: 3) }
        XCTAssertEqual(ids, ["S1", "S2", "S3", "S4"])
        XCTAssertEqual(registry.identify(slot: 0, embedding: voice(2, noise: 0.2), seconds: 2), "S3")
        XCTAssertEqual(registry.identify(slot: 3, embedding: voice(0), seconds: 2), "S1")
        XCTAssertEqual(registry.profiles.count, 4)
    }

    func testAmbiguousVoiceIsUnknown() {
        var registry = SpeakerRegistry()
        _ = registry.identify(slot: 0, embedding: voice(0), seconds: 3)
        _ = registry.identify(slot: 1, embedding: voice(1), seconds: 3)
        var between = voice(0)
        between[1] = 1
        XCTAssertNil(registry.identify(slot: 5, embedding: between, seconds: 3))
        XCTAssertNil(registry.identify(slot: 6, embedding: voice(9), seconds: 1.2), "too short to be a new person")
        XCTAssertNil(registry.identify(slot: 7, embedding: nil, seconds: 0.4))
        XCTAssertEqual(registry.profiles.count, 2)
    }

    func testExpectedCountLimitsVoicesAndKeepsUnknown() {
        var registry = SpeakerRegistry()
        registry.expectedSpeakers = 7
        for i in 0..<7 { registry.addManually(name: "Player \(i)") }
        let ids = (0..<7).map { registry.identify(slot: $0, embedding: voice($0), seconds: 3) }
        XCTAssertEqual(Set(ids.compactMap { $0 }).count, 7)
        XCTAssertNil(registry.identify(slot: 7, embedding: voice(7), seconds: 5), "an eighth voice is not forced onto anyone")
        XCTAssertEqual(registry.identify(slot: 7, embedding: voice(3, noise: 0.2), seconds: 3), ids[3])
        XCTAssertEqual(registry.profiles.count, 14)
        registry.merge(ids[0]!, into: "S1")
        XCTAssertEqual(registry.identify(slot: 0, embedding: voice(0), seconds: 3), "S1")
        XCTAssertNil(registry.identify(slot: 7, embedding: voice(7), seconds: 5))
        registry.merge(ids[1]!, into: ids[2]!)
        XCTAssertNotNil(registry.identify(slot: 7, embedding: voice(7), seconds: 5))
        XCTAssertNotNil(registry.enroll(name: "Guest", embedding: voice(8)))
        XCTAssertNil(registry.identify(slot: 6, embedding: voice(9), seconds: 5))
        registry.expectedSpeakers = 0
        XCTAssertNotNil(registry.identify(slot: 6, embedding: voice(9), seconds: 5))
    }

    @MainActor
    func testExpectedCountSettingReachesTheTracker() throws {
        XCTAssertEqual(Settings().expectedSpeakers, 7)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let session = TranslateSession(store: TranslateStore(rootURL: root), speakers: SpeakerTracker(engine: FakeDiarizer()))
        session.settings.expectedSpeakers = 5
        XCTAssertEqual(session.speakers.expectedSpeakers, 5)
        for (saved, loaded) in [(0, 0), (-3, 0), (1, 2), (7, 7), (99, 12)] {
            var settings = Settings()
            settings.expectedSpeakers = saved
            XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)).expectedSpeakers, loaded)
        }
    }

    func testEnrollmentNamesTheVoiceAndWarnsAboutLookalikes() throws {
        var registry = SpeakerRegistry()
        let first = try XCTUnwrap(registry.enroll(name: "Mei", embedding: voice(0).map { $0 * 4 }))
        XCTAssertNil(first.similarTo)
        XCTAssertEqual(registry.enroll(name: "Twin", embedding: voice(0, noise: 0.3))?.similarTo?.name, "Mei")
        XCTAssertEqual(registry.profile(first.id)?.isEnrolled, true)
    }

    func testRenameColorMergeAndErase() {
        var registry = SpeakerRegistry()
        _ = registry.identify(slot: 0, embedding: voice(0), seconds: 3)
        _ = registry.identify(slot: 1, embedding: voice(1), seconds: 3)
        registry.rename("S1", to: " Mei ")
        registry.setColor("S1", index: 7)
        registry.merge("S2", into: "S1")
        XCTAssertEqual(registry.profiles, [SpeakerProfile(id: "S1", name: "Mei", colorIndex: 7)])
        XCTAssertEqual(registry.resolve("S2"), "S1")
        XCTAssertTrue(registry.hasVoiceData)
        registry.eraseVoices()
        XCTAssertFalse(registry.hasVoiceData)
        XCTAssertEqual(registry.profiles.first?.name, "Mei")
    }

    func testProfileOnDiskHasNoVoiceData() throws {
        let json = String(decoding: try JSONEncoder().encode(SpeakerProfile(id: "S1", name: "Mei", colorIndex: 0)), as: UTF8.self)
        XCTAssertFalse(json.lowercased().contains("embedding"))
        XCTAssertLessThan(json.count, 120)
    }
}

final class SpeakerAlignmentTests: XCTestCase {
    private func timeline(_ u: DiarizationUpdate, _ names: [String?]) -> SpeakerTimeline {
        var t = SpeakerTimeline()
        for (w, n) in zip(u.windows, names) { t.append(w, speaker: n) }
        t.append(masks: u.masks, settledThrough: u.settledThrough)
        return t
    }

    private func split(_ text: String, words: [TimedWord], end: Double, on t: SpeakerTimeline) -> [SpeakerPiece] {
        var aligner = TranscriptAligner()
        aligner.add(text: text, start: 0, end: end, words: words)
        let line = aligner.align(Line(time: 0, text: text), fallbackEnd: end)
        return t.split(line.resolved(on: t), exact: line.exact)
    }

    func testSplitsAtTheSpeakerChange() {
        let t = timeline(update([(0, 0, 1, nil), (1, 1.2, 2.2, nil)], through: 3), ["S1", "S2"])
        let pieces = split("你在哪里？我在花园。", words: words("你在哪里", from: 0.1) + words("我在花园", from: 1.3), end: 2.2, on: t)
        XCTAssertEqual(pieces.map(\.text), ["你在哪里？", "我在花园。"])
        XCTAssertEqual(pieces.map(\.tag), [SpeakerTag(id: "S1"), SpeakerTag(id: "S2")])
        XCTAssertEqual(pieces[1].start, 1.3, accuracy: 0.01)
    }

    func testEstimatedTimesSnapToPunctuation() {
        let t = timeline(update([(0, 0, 1.5, nil), (1, 2.5, 4, nil)], through: 5), ["S1", "S2"])
        let pieces = split("今天晚上你在哪里？我一直都在花园。", words: [], end: 4, on: t)
        XCTAssertEqual(pieces.map(\.text), ["今天晚上你在哪里？", "我一直都在花园。"])
        XCTAssertEqual(pieces.map(\.tag.id), ["S1", "S2"])
    }

    func testOverlapAndUnidentifiedSpeechAreNotGuessed() {
        let both = timeline(update([(0, 0, 2, nil), (1, 0, 2, nil)], through: 3), ["S1", "S2"])
        XCTAssertEqual(split("大家一起说话", words: words("大家一起说话", from: 0.2), end: 1.8, on: both).map(\.tag), [SpeakerTag(id: nil, overlapping: true)])
        let unknown = timeline(update([(0, 0, 2, nil)], through: 3), [nil])
        XCTAssertEqual(split("谁在说话", words: words("谁在说话", from: 0.2), end: 1.8, on: unknown).map(\.tag), [SpeakerTag(id: nil)])
        XCTAssertEqual(split("没有声音", words: words("没有声音", from: 0.2), end: 1.8, on: SpeakerTimeline()).map(\.tag), [SpeakerTag(id: nil)])
    }

    func testOneWordBlipDoesNotSplit() {
        let t = timeline(update([(0, 0, 1, nil), (1, 1, 1.2, nil), (0, 1.2, 2.4, nil)], through: 3), ["S1", "S2", "S1"])
        XCTAssertEqual(split("这句话其实是一个人说的", words: words("这句话其实是一个人说的", from: 0.1), end: 2.3, on: t).map(\.tag.id), ["S1"])
    }

    func testLinesMatchResultsThatWereJoinedOrRevised() {
        var aligner = TranscriptAligner()
        aligner.add(text: "good evening", start: 1, end: 2, words: [TimedWord(text: "good", start: 1, end: 1.4), TimedWord(text: "evening", start: 1.5, end: 2)])
        aligner.add(text: "everyone", start: 2.1, end: 2.6, words: [TimedWord(text: "everyone", start: 2.1, end: 2.6)])
        let line = aligner.align(Line(time: 1, text: "Good evening, everyone."), fallbackEnd: 9)
        XCTAssertEqual(line.start, 1, accuracy: 0.001)
        XCTAssertEqual(line.end, 2.6, accuracy: 0.001)
        XCTAssertTrue(line.exact)
        let other = aligner.align(Line(time: 3, text: "完全不同"), fallbackEnd: 4)
        XCTAssertFalse(other.exact)
        XCTAssertEqual(other.end, 4, accuracy: 0.001)
    }

    func testSegmenterCutsLongTurnsAndEndsAtPauses() {
        var segmenter = TurnSegmenter()
        var windows = [SpeakerWindow]()
        for hop in 0..<200 { windows += segmenter.consume(hop < 125 ? 1 : 0) }
        XCTAssertEqual(windows.map(\.continues), [false, true])
        XCTAssertEqual(windows[0].end, 3.2, accuracy: 0.001)
        XCTAssertEqual(windows[1].end, 5, accuracy: 0.001)
        XCTAssertEqual(segmenter.settledThrough, 8, accuracy: 0.001)
    }

    func testTextAlwaysSurvivesSplitting() {
        let text = "“Well”，他说：don't go! 三个人…… OK？"
        XCTAssertEqual(TranscriptAligner.tokenize(text).joined(), text)
    }
}

private final class FakeDiarizer: SpeakerDiarizing, DiarizationStream, @unchecked Sendable {
    var updates: [DiarizationUpdate]
    var failure: Error?
    var delay: Duration = .zero
    init(_ updates: [DiarizationUpdate] = []) { self.updates = updates }
    func isInstalled() async -> Bool { true }
    func download(source: ModelDownloadSource, onProgress: @escaping @Sendable (Double, String) -> Void) async throws {}
    func makeStream() async throws -> any DiarizationStream {
        try await Task.sleep(for: delay)
        if let failure { throw failure }
        return self
    }
    func voiceEmbedding(_ samples: [Float]) async throws -> [Float] { voice(0) }
    func unload() async {}
    func removeModels() async throws {}
    func process(_ samples: [Float]) async throws -> DiarizationUpdate? { updates.isEmpty ? nil : updates.removeFirst() }
    func finish() async throws -> DiarizationUpdate? { nil }
}

@MainActor
final class SpeakerTrackerTests: XCTestCase {
    private let two = update([(0, 0, 1, voice(0)), (1, 1.2, 2.2, voice(1))], through: 3)
    private let intro = update([(0, 0, 3, voice(0)), (1, 3, 6, voice(1))], through: 6)

    func testLateLabelsArriveWithoutBlocking() throws {
        let tracker = SpeakerTracker(engine: FakeDiarizer())
        tracker.start()
        defer { tracker.stop() }
        var resolved = [(UUID, [SpeakerPiece])]()
        tracker.onResolved = { resolved.append(($0, $1)) }
        let line = Line(time: 0, text: "你在哪里？我在花园。")
        tracker.noteResult(text: line.text, start: 0, end: 5, words: words("你在哪里", from: 1) + words("我在花园", from: 4))
        XCTAssertNil(tracker.attribute(line))
        tracker.apply(intro)
        XCTAssertEqual(resolved.map(\.0), [line.id])
        XCTAssertEqual(resolved.first?.1.map(\.tag.id), ["S1", "S2"])
        XCTAssertEqual(tracker.speakers.map(\.id), ["S1", "S2"])
        XCTAssertEqual(tracker.currentSpeakerID, "S2")
    }

    func testModelFailureTurnsWaitingLinesUnknown() async throws {
        let engine = FakeDiarizer()
        engine.failure = Failure("no model")
        engine.delay = .milliseconds(50)
        let tracker = SpeakerTracker(engine: engine)
        tracker.start()
        var tags = [SpeakerTag]()
        tracker.onResolved = { tags += $1.map(\.tag) }
        XCTAssertNil(tracker.attribute(Line(time: 0, text: "你好")))
        for _ in 0..<100 where tags.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(tags, [SpeakerTag(id: nil)])
        XCTAssertEqual(tracker.attribute(Line(time: 1, text: "再见"))?.map(\.tag), [SpeakerTag(id: nil)])
        tracker.stop()
    }

    func testVoicesAreDeletedWhenTheSessionEnds() async throws {
        let tracker = SpeakerTracker(engine: FakeDiarizer())
        _ = try await tracker.enroll(name: "Mei", samples: [])
        tracker.start()
        XCTAssertEqual(tracker.speakers.map(\.name), ["Mei"], "registered before the session")
        tracker.stop()
        tracker.endSession()
        XCTAssertFalse(tracker.holdsVoiceData)
        XCTAssertEqual(tracker.speakers.count, 1, "the transcript on screen still needs the name")
        tracker.start()
        XCTAssertTrue(tracker.speakers.isEmpty)
        tracker.stop()
    }

    private func session(_ tracker: SpeakerTracker) -> (TranslateSession, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return (TranslateSession(store: TranslateStore(rootURL: root), speakers: tracker), root)
    }

    func testRegistrationRecordsSpeechAndReleasesTheMicrophone() async throws {
        let tracker = SpeakerTracker(engine: FakeDiarizer())
        let (session, root) = session(tracker)
        defer { try? FileManager.default.removeItem(at: root) }
        for (loud, expected) in [(false, 0), (true, 1)] {
            let microphone = ToneMicrophone(loud: loud)
            session.microphone = microphone
            session.enrollSpeaker(name: "Mei")
            for _ in 0..<200 where session.enrollmentTask != nil { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertNil(session.enrollmentTask)
            XCTAssertEqual(tracker.enrollment, .idle)
            XCTAssertTrue(microphone.stopped)
            XCTAssertEqual(tracker.speakers.count, expected)
            XCTAssertEqual(tracker.message == nil, loud, "silence is reported, not registered")
            tracker.message = nil
        }
        XCTAssertEqual(tracker.speakers.first?.isEnrolled, true)
    }

    func testReassignmentIsKeptAndMergeMovesLines() throws {
        let tracker = SpeakerTracker(engine: FakeDiarizer())
        let (session, root) = session(tracker)
        defer { try? FileManager.default.removeItem(at: root); tracker.stop() }
        tracker.start()
        let line = Line(time: 0, text: "你在哪里？我在花园。")
        tracker.noteResult(text: line.text, start: 0, end: 5, words: words("你在哪里", from: 1) + words("我在花园", from: 4))
        session.commitWithSpeakers(line)
        XCTAssertEqual(session.lines.map(\.text), [line.text], "shown at once")
        XCTAssertNil(session.lines[0].speaker)
        session.translations = [Line(time: 0, text: "Where are you? In the garden.", sourceID: line.id)]

        tracker.apply(intro)
        XCTAssertEqual(session.lines.map(\.text), ["你在哪里？", "我在花园。"])
        XCTAssertTrue(session.translations.isEmpty, "the joint translation belongs to nobody")

        let second = session.lines[1].id
        session.translations = [Line(time: 4, text: "In the garden.", speaker: session.lines[1].speaker, sourceID: second)]
        session.assignSpeaker("S1", toLine: second)
        XCTAssertEqual(session.lines[1].speaker, SpeakerTag(id: "S1", manual: true))
        XCTAssertEqual(session.translations[0].speaker?.id, "S1")
        session.applySpeakers([SpeakerPiece(text: "我在花园。", start: 4, end: 5, tag: SpeakerTag(id: "S2"))], to: second)
        XCTAssertEqual(session.lines[1].speaker?.id, "S1", "automatic labels don't undo a correction")

        tracker.merge("S1", into: "S2")
        XCTAssertEqual(session.lines.map(\.speaker?.id), ["S2", "S2"])
        XCTAssertEqual(session.translations[0].speaker?.id, "S2")
    }

    func testReplacedLineIsTranslatedInPartsWithSpeakers() async throws {
        var settings = Settings()
        settings.translatorEngine = .openAICompatible
        var out = [(String, String?)]()
        let coordinator = TranslationCoordinator(
            settings: settings, perLine: true,
            lineTranslator: { line, _ in try await Task.sleep(for: .milliseconds(60)); return "<\(line.text)>" },
            onLineOutput: { source, text, final in if final { out.append((text, source.speaker?.id)) } },
            onPendingUntranslated: { _ in }, onError: { XCTFail("\($0)") }
        )
        let line = Line(time: 0, text: "你在哪里？我在花园。")
        coordinator.submit(line)
        try await Task.sleep(for: .milliseconds(15))
        coordinator.replace(lineID: line.id, with: [Line(time: 0, text: "你在哪里？", speaker: SpeakerTag(id: "S1")),
                                                    Line(time: 1, text: "我在花园。", speaker: SpeakerTag(id: "S2"))])
        await coordinator.finish()
        XCTAssertEqual(out.map(\.0), ["<你在哪里？>", "<我在花园。>"])
        XCTAssertEqual(out.map(\.1), ["S1", "S2"])
    }

    func testFeaturesAreOffByDefaultAndOldDataStillLoads() throws {
        let settings = Settings()
        XCTAssertFalse(settings.speakerDiarization)
        XCTAssertFalse(settings.glossaryEnforcement)
        XCTAssertFalse(settings.usesSegmentTranslator)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any])
        for key in ["speakerDiarization", "expectedSpeakers", "keepVoicesBetweenSessions", "glossaryEnforcement", "translationContextTurns"] {
            XCTAssertNotNil(object.removeValue(forKey: key), key)
        }
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONSerialization.data(withJSONObject: object)), settings)

        let plain = String(decoding: try JSONEncoder().encode(Line(time: 1, text: "hi")), as: UTF8.self)
        XCTAssertFalse(plain.contains("speaker") || plain.contains("sourceID"), "records are unchanged without speakers")
        let old = #"{"id":"6F1C1B7E-7C2B-4C53-9B0E-0D6C1F0B7A11","time":1,"text":"hi","partial":false}"#
        XCTAssertNil(try JSONDecoder().decode(Line.self, from: Data(old.utf8)).speaker)
        XCTAssertNil(try JSONDecoder().decode(OnlineTranslatorConfig.self, from: JSONEncoder().encode(OnlineTranslatorConfig())).allowReasoning)
    }

    func testExportsAreUnchangedWithoutSpeakers() {
        let record = Record(title: "T", start: Date(timeIntervalSince1970: 0), origin: .live, audioSource: .microphone, asrEngine: .apple,
                            translatorEngine: .off, targetLanguage: "en", hasAudio: false)
        let people = [SpeakerProfile(id: "S1", name: "Mei", colorIndex: 0)]
        XCTAssertTrue(TranslateStore.exportPlainText(record: record, lines: [Line(time: 0, text: "hi")], translations: [], speakers: people).contains("] hi"))
        XCTAssertTrue(TranslateStore.exportPlainText(record: record, lines: [Line(time: 0, text: "hi", speaker: SpeakerTag(id: "S1"))],
                                                     translations: [], speakers: people).contains("] Mei: hi"))
    }

    func testEnrollmentCollectsSpeechOnly() {
        var audio = EnrollmentAudio()
        for _ in 0..<20 { audio.add([Float](repeating: 0.0005, count: 1_600)) }
        XCTAssertEqual(audio.speechSeconds, 0)
        for i in 0..<60 { audio.add((0..<1_600).map { sin(Float($0 + i * 1_600) * 0.08) * 0.2 }) }
        XCTAssertTrue(audio.isDone)
        XCTAssertEqual(audio.speechSeconds, 6, accuracy: 0.2)
    }
}

final class SpeakerModelTests: XCTestCase {
    func testRecordedConversation() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["GLOSE_DIARIZATION_WAV"], let cache = env["GLOSE_DIARIZATION_CACHE"] else { throw XCTSkip("set GLOSE_DIARIZATION_WAV") }
        let engine = SpeakerDiarizer(store: TranslateStore(rootURL: URL(fileURLWithPath: cache)))
        if await !engine.isInstalled() { try await engine.download(source: .auto) { _, _ in } }
        let samples = try Data(contentsOf: URL(fileURLWithPath: path)).dropFirst(44).withUnsafeBytes { raw in
            (0..<raw.count / 2).map { Float(raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self)) / 32_768 }
        }
        let stream = try await engine.makeStream()
        var registry = SpeakerRegistry()
        var seconds = 0.0, slowest = 0.0, windows = 0
        func report(_ update: DiarizationUpdate?) {
            for w in update?.windows ?? [] {
                windows += 1
                let who = registry.identify(slot: w.slot, embedding: w.embedding, seconds: w.soloSeconds, continues: w.continues)
                print(String(format: "SPK %6.2f-%6.2f slot %d %@", w.start, w.end, w.slot, who ?? "unknown"))
            }
        }
        for start in stride(from: 0, to: samples.count, by: 1_600) {
            let begin = Date()
            report(try await stream.process(Array(samples[start..<min(samples.count, start + 1_600)])))
            let took = Date().timeIntervalSince(begin)
            seconds += took
            slowest = max(slowest, took)
        }
        report(try await stream.finish())
        let length = Double(samples.count) / 16_000
        print(String(format: "SPK %.1f s audio, %.1fx real time, slowest step %.0f ms, %d people", length, length / seconds, slowest * 1000, registry.profiles.count))
        XCTAssertGreaterThan(windows, 0)
        XCTAssertGreaterThan(registry.profiles.count, 1)
    }

    @MainActor
    func testLiveSession() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["GLOSE_DIARIZATION_WAV"], let cache = env["GLOSE_DIARIZATION_CACHE"] else { throw XCTSkip("set GLOSE_DIARIZATION_WAV") }
        let locale = env["GLOSE_SPEECH_LOCALE"] ?? "zh-CN"
        guard case .installed = await AppleSpeechASR.packState(for: locale) else { throw XCTSkip("no speech pack for \(locale)") }
        let engine = SpeakerDiarizer(store: TranslateStore(rootURL: URL(fileURLWithPath: cache)))
        guard await engine.isInstalled() else { throw XCTSkip("run testRecordedConversation first") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let tracker = SpeakerTracker(engine: engine)
        await tracker.refreshInstalled()
        let session = TranslateSession(store: TranslateStore(rootURL: root), speakers: tracker)
        let microphone = FileMicrophone(path: path)
        session.microphone = microphone
        session.settings.asrEngine = .apple
        session.settings.speechLocale = locale
        session.settings.translatorEngine = .off
        session.settings.speakerDiarization = true
        await session.startRecording()
        XCTAssertTrue(session.isRecording, session.noticeMessage ?? "")
        let length = Double(try Data(contentsOf: URL(fileURLWithPath: path)).count) / 32_000
        try await Task.sleep(for: .seconds(length + 3))
        await session.stopRecording()
        for line in session.lines { print("LIVE", String(format: "%.1f", line.time), line.speaker?.id ?? "?", line.speaker?.overlapping == true ? "overlap" : "", line.text) }
        XCTAssertFalse(session.lines.isEmpty)
        XCTAssertTrue(session.lines.allSatisfy { $0.speaker != nil })
        XCTAssertFalse(tracker.holdsVoiceData)
        let record = try XCTUnwrap(TranslateStore(rootURL: root).listRecords().first)
        XCTAssertEqual(session.loadLines(for: record).map(\.speaker), session.lines.map(\.speaker))
        XCTAssertEqual(Set(session.loadSpeakers(for: record).map(\.id)), Set(session.lines.compactMap { $0.speaker?.id }))
    }
}

@MainActor
private final class ToneMicrophone: LiveMicrophoneProvider {
    let loud: Bool
    private(set) var stopped = false
    var isolationState: MicIsolationState { .standard }
    init(loud: Bool) { self.loud = loud }
    func startCapture(enableVoiceProcessing: Bool, onLevel: @escaping @MainActor (Double) -> Void,
                      onIsolationChanged: @escaping @MainActor (MicIsolationState) -> Void) async throws -> AsyncStream<AudioFrame> {
        AsyncStream { continuation in
            for i in 1...250 {
                let level = loud && i > 5 ? 8_000.0 : 10
                let samples = (0..<1_600).map { Int16(sin(Double($0) * 0.3) * level) }
                continuation.yield(AudioFrame(data: samples.withUnsafeBytes { Data($0) }, end: Double(i) / 10))
            }
            continuation.finish()
        }
    }
    func stopCapture() { stopped = true }
    func promptVoiceIsolationPicker() {}
}

@MainActor
private final class FileMicrophone: LiveMicrophoneProvider {
    let path: String
    var isolationState: MicIsolationState { .standard }
    private var task: Task<Void, Never>?
    init(path: String) { self.path = path }
    func startCapture(enableVoiceProcessing: Bool, onLevel: @escaping @MainActor (Double) -> Void,
                      onIsolationChanged: @escaping @MainActor (MicIsolationState) -> Void) async throws -> AsyncStream<AudioFrame> {
        let data = Data(try Data(contentsOf: URL(fileURLWithPath: path)).dropFirst(44))
        let (stream, continuation) = AsyncStream<AudioFrame>.makeStream()
        task = Task {
            let begin = ContinuousClock.now
            for (i, offset) in stride(from: 0, to: data.count, by: 3_200).enumerated() {
                let chunk = data[offset..<min(data.count, offset + 3_200)]
                continuation.yield(AudioFrame(data: Data(chunk), end: Double(offset + chunk.count) / 32_000))
                try? await Task.sleep(until: begin + .milliseconds(100 * (i + 1)))
                if Task.isCancelled { break }
            }
            continuation.finish()
        }
        return stream
    }
    func stopCapture() { task?.cancel() }
    func promptVoiceIsolationPicker() {}
}
