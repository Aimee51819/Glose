import Foundation

@MainActor
public final class SpeakerTracker: ObservableObject {
    public enum Status: Equatable, Sendable {
        case idle
        case loading
        case running
        case failed(String)
        case suspended
    }

    public enum Enrollment: Equatable, Sendable {
        case idle
        case listening(speech: Double)
        case processing
    }

    public static let enrollmentSeconds = 6.0

    @Published public private(set) var speakers = [SpeakerProfile]()
    @Published public private(set) var status: Status = .idle
    @Published public internal(set) var enrollment: Enrollment = .idle
    @Published public private(set) var currentSpeakerID: String?
    @Published public private(set) var isInstalled = false
    @Published public private(set) var downloadProgress: Double?
    @Published public private(set) var downloadStage = ""
    @Published public var message: String?
    public private(set) var holdsVoiceData = false

    var onResolved: ((_ lineID: UUID, _ pieces: [SpeakerPiece]) -> Void)?
    var onSpeakerReplaced: ((_ old: String, _ new: String?) -> Void)?

    var onProfilesChanged: (() -> Void)?
    private var pastIDs = Set<String>()

    let engine: any SpeakerDiarizing
    private var registry: SpeakerRegistry { didSet { publish() } }
    private var timeline = SpeakerTimeline()
    private var aligner = TranscriptAligner()
    private var waiting = [(id: UUID, line: TimedLine)]()
    private var input: AsyncStream<AudioFrame>.Continuation?
    private var task: Task<Void, Never>?
    private var downloadTask: Task<Void, Never>?
    private var generation = 0
    private(set) var audioTime = 0.0

    public init(engine: any SpeakerDiarizing = SpeakerDiarizer.shared, registry: SpeakerRegistry = SpeakerRegistry()) {
        self.engine = engine
        self.registry = registry
        Task { await refreshInstalled() }
    }

    private func publish() {
        holdsVoiceData = registry.hasVoiceData
        if speakers != registry.profiles {
            speakers = registry.profiles
            onProfilesChanged?()
        }
    }

    public func profile(_ id: String?) -> SpeakerProfile? { registry.profile(id) }

    public func refreshInstalled() async { isInstalled = await engine.isInstalled() }

    public func download(source: ModelDownloadSource) {
        guard downloadTask == nil else { return }
        downloadProgress = 0
        downloadTask = Task { [weak self, engine] in
            do {
                try await engine.download(source: source) { fraction, stage in
                    Task { @MainActor in
                        guard let self, self.downloadProgress != nil else { return }
                        self.downloadProgress = fraction
                        self.downloadStage = stage
                    }
                }
            } catch {
                if !ModelDownloadEndpoint.isUserCancellation(error) { self?.message = error.localizedDescription }
            }
            self?.downloadTask = nil
            self?.downloadProgress = nil
            await self?.refreshInstalled()
        }
    }

    public func cancelDownload() { downloadTask?.cancel() }

    public func deleteModels() {
        guard !isActive else { return }
        Task { [weak self, engine] in
            do { try await engine.removeModels() } catch { self?.message = error.localizedDescription }
            await self?.refreshInstalled()
        }
    }

    var expectedSpeakers: Int {
        get { registry.expectedSpeakers }
        set { if newValue != registry.expectedSpeakers { registry.expectedSpeakers = newValue } }
    }

    public var isActive: Bool { input != nil }

    func start() {
        stop()
        generation += 1
        let run = generation
        timeline = SpeakerTimeline()
        aligner = TranscriptAligner()
        waiting = []
        audioTime = 0
        currentSpeakerID = nil
        var next = registry
        next.forgetSlots()
        for id in pastIDs where !next.hasVoice(id) { next.remove(id) }
        pastIDs = []
        registry = next
        status = .loading
        let (frames, continuation) = AsyncStream<AudioFrame>.makeStream()
        input = continuation
        task = Task.detached(priority: .utility) { [weak self, engine] in
            do {
                let stream = try await engine.makeStream()
                await self?.setStatus(.running, run: run)
                var expected = 0.0
                for await frame in frames {
                    try Task.checkCancellation()
                    let gap = frame.start - expected
                    let padding = gap > 0.05 ? [Float](repeating: 0, count: Int(min(gap, 60) * 16_000)) : []
                    expected = frame.end
                    if let update = try await stream.process(padding + frame.data.pcm16Floats) {
                        await self?.apply(update, run: run)
                    }
                }
                if let update = try await stream.finish() { await self?.apply(update, run: run) }
            } catch is CancellationError {
            } catch {
                await self?.setStatus(.failed(error.localizedDescription), run: run)
            }
        }
    }

    func feed(_ frame: AudioFrame) {
        audioTime = frame.end
        input?.yield(frame)
    }

    func finish(timeout: Double = 3) async {
        guard let running = task else { return stop() }
        input?.finish()
        input = nil
        let watchdog = Task { try? await Task.sleep(for: .seconds(timeout)); running.cancel() }
        await running.value
        watchdog.cancel()
        resolveWaiting(force: true)
        stop()
    }

    func stop() {
        generation += 1
        input?.finish()
        input = nil
        task?.cancel()
        task = nil
        waiting = []
        currentSpeakerID = nil
        status = .idle
    }

    func suspend() {
        generation += 1
        task?.cancel()
        input?.finish()
        status = .suspended
        currentSpeakerID = nil
        resolveWaiting(force: true)
    }

    private func setStatus(_ new: Status, run: Int) {
        guard run == generation else { return }
        status = new
        if case .failed(let text) = new {
            message = text
            input?.finish()
            resolveWaiting(force: true)
        }
    }

    func apply(_ update: DiarizationUpdate, run: Int? = nil) {
        guard run == nil || run == generation else { return }
        var next = registry
        for window in update.windows {
            let speaker = next.identify(slot: window.slot, embedding: window.embedding,
                                        seconds: window.soloSeconds, continues: window.continues)
            timeline.append(window, speaker: speaker)
        }
        if !update.windows.isEmpty { registry = next }
        timeline.append(masks: update.masks, settledThrough: update.settledThrough)
        let current = timeline.latestSpeaker
        if current != currentSpeakerID { currentSpeakerID = current }
        resolveWaiting(force: false)
    }

    func noteResult(text: String, start: Double, end: Double, words: [TimedWord] = []) {
        aligner.add(text: text, start: start, end: end, words: words)
    }

    func attribute(_ line: Line) -> [SpeakerPiece]? {
        let timed = aligner.align(line, fallbackEnd: max(audioTime, line.time + 0.05))
        let stopped = if case .failed = status { true } else { status == .suspended }
        if stopped { return [SpeakerPiece(text: line.text, start: timed.start, end: timed.end, tag: SpeakerTag(id: nil))] }
        guard timeline.covers(timed.end) else {
            waiting.append((line.id, timed))
            return nil
        }
        return pieces(timed)
    }

    private func pieces(_ line: TimedLine) -> [SpeakerPiece] {
        timeline.split(line.resolved(on: timeline), exact: line.exact)
    }

    private func resolveWaiting(force: Bool) {
        let ready = waiting.filter { force || timeline.covers($0.line.end) }
        guard !ready.isEmpty else { return }
        waiting.removeAll { item in ready.contains { $0.id == item.id } }
        for item in ready { onResolved?(item.id, pieces(item.line)) }
    }

    public func rename(_ id: String, to name: String) { registry.rename(id, to: name) }
    public func setColor(_ id: String, index: Int) { registry.setColor(id, index: index) }

    @discardableResult
    public func addSpeaker(name: String) -> String { registry.addManually(name: name) }

    public func merge(_ source: String, into target: String) {
        guard source != target else { return }
        registry.merge(source, into: target)
        timeline.replaceSpeaker(source, with: target)
        if currentSpeakerID == source { currentSpeakerID = target }
        onSpeakerReplaced?(source, target)
    }

    public func remove(_ id: String) {
        registry.remove(id)
        timeline.replaceSpeaker(id, with: nil)
        if currentSpeakerID == id { currentSpeakerID = nil }
        onSpeakerReplaced?(id, nil)
    }

    func enroll(name: String, samples: [Float]) async throws -> SpeakerProfile {
        let embedding = try await engine.voiceEmbedding(samples)
        guard let result = registry.enroll(name: name, embedding: embedding), let added = registry.profile(result.id) else {
            throw Failure(tr("无法登记更多说话人。", en: "No more speakers can be registered."))
        }
        if let similar = result.similarTo {
            message = trf("这个声音和「{0}」很接近，识别时可能显示为未知。", en: "This voice is very close to {0}. Lines may show as Unknown.",
                          similar.displayName(in: L10n.current))
        }
        return added
    }

    public func endSession() {
        registry.eraseVoices()
        pastIDs = Set(registry.profiles.map(\.id))
        Task { [engine] in await engine.unload() }
    }

}
