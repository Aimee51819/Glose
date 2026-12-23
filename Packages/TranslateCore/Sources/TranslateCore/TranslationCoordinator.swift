import Foundation

@MainActor
public final class TranslationCoordinator {
    public typealias TranslateBlock = @Sendable (_ text: String, _ settings: Settings) async throws -> String
    public typealias OutputBlock = @MainActor (_ text: String, _ time: Double, _ isFinal: Bool) -> Void
    public typealias LineTranslateBlock = @Sendable (_ line: Line, _ settings: Settings) async throws -> String
    public typealias LineOutputBlock = @MainActor (_ source: Line, _ text: String, _ isFinal: Bool) -> Void
    public typealias PendingBlock = @MainActor (_ untranslatedText: String) -> Void
    public typealias ErrorBlock = @MainActor (_ error: Error) -> Void

    private var settings: Settings
    private let translator: LineTranslateBlock
    private let onOutput: LineOutputBlock
    private let onPendingUntranslated: PendingBlock
    private let onError: ErrorBlock

    private var stitcher: TranslationSentenceStitcher
    private var flushDelaySeconds: Double
    private var flushTask: Task<Void, Never>?

    private var queue = [Line]()
    private var inFlightSource: String?
    private var latestPreview: Line?
    private var lastPreviewResult: (source: String, translated: String)?
    private var workerTask: Task<Void, Never>?
    private var paused = false
    private var closed = false
    private var revisableTail = ""
    private var previewGeneration = 0
    private var revisablePreview: Bool { settings.revisableLiveText }
    private let forceLiveLocalAI: Bool
    private let perLine: Bool
    private let previewInterval: TimeInterval
    private var nextPreviewAt = Date.distantPast
    private var previewTimer: Task<Void, Never>?
    private var replacedLineIDs = Set<UUID>()

    private var isCommittedOnlyMode: Bool {
        if settings.easesOffForHeat && [.hyMT, .appleIntelligence].contains(settings.translatorEngine) { return true }
        return isCommittedOnlyBySettings
    }

    private var isCommittedOnlyBySettings: Bool {
        switch settings.translatorEngine {
        case .hyMT:
            return forceLiveLocalAI ? false : settings.aiTranslateCommittedOnly
        case .openAICompatible, .appleIntelligence:
            return settings.aiTranslateCommittedOnly
        case .apple, .off:
            return false
        }
    }

    public convenience init(
        settings: Settings,
        flushDelaySeconds: Double = 3.5,
        forceLiveLocalAI: Bool = false,
        translator: @escaping TranslateBlock,
        onOutput: @escaping OutputBlock,
        onPendingUntranslated: @escaping PendingBlock = { _ in },
        onError: @escaping ErrorBlock
    ) {
        self.init(
            settings: settings,
            flushDelaySeconds: flushDelaySeconds,
            forceLiveLocalAI: forceLiveLocalAI,
            lineTranslator: { line, settings in try await translator(line.text.clean, settings) },
            onLineOutput: { source, text, isFinal in onOutput(text, source.time, isFinal) },
            onPendingUntranslated: onPendingUntranslated,
            onError: onError
        )
    }

    public init(
        settings: Settings,
        flushDelaySeconds: Double = 3.5,
        forceLiveLocalAI: Bool = false,
        perLine: Bool = false,
        previewInterval: TimeInterval = 0,
        lineTranslator: @escaping LineTranslateBlock,
        onLineOutput: @escaping LineOutputBlock,
        onPendingUntranslated: @escaping PendingBlock = { _ in },
        onError: @escaping ErrorBlock
    ) {
        self.settings = settings
        self.flushDelaySeconds = flushDelaySeconds
        self.forceLiveLocalAI = forceLiveLocalAI
        self.perLine = perLine
        self.previewInterval = previewInterval
        self.stitcher = TranslationSentenceStitcher(softClauseLimit: settings.softClauseLimit(for: settings.translatorEngine))
        self.translator = lineTranslator
        self.onOutput = onLineOutput
        self.onPendingUntranslated = onPendingUntranslated
        self.onError = onError
    }

    public func updateSettings(_ next: Settings) {
        let oldLimit = settings.softClauseLimit(for: settings.translatorEngine)
        let newLimit = next.softClauseLimit(for: next.translatorEngine)
        let limitChanged = newLimit != oldLimit
        let engineOrTargetChanged = next.translatorEngine != settings.translatorEngine
            || next.targetLanguage != settings.targetLanguage
            || next.appleSourceLanguage != settings.appleSourceLanguage
            || next.aiTranslateCommittedOnly != settings.aiTranslateCommittedOnly
        settings = next
        if engineOrTargetChanged {
            lastPreviewResult = nil
            if isCommittedOnlyMode {
                latestPreview = nil
            }
        }
        if limitChanged {
            var replacement = TranslationSentenceStitcher(softClauseLimit: newLimit)
            if let flushed = stitcher.flush() {
                enqueueStitched(flushed)
            }
            replacement.reset()
            stitcher = replacement
        }
        emitPendingUntranslated()
    }

    public func submit(_ line: Line) {
        guard !closed, settings.translatorEngine != .off else { return }
        flushTask?.cancel()
        flushTask = nil

        if revisablePreview || perLine {
            if line.partial {
                revisableTail = line.text.clean
                var tentative = line
                tentative.text = TranslationSentenceStitcher.join(stitcher.openText, line.text)
                tentative.time = stitcher.openTime ?? line.time
                if !isCommittedOnlyMode { latestPreview = tentative }
                emitPendingUntranslated()
                pump()
                return
            }
            revisableTail = ""
            latestPreview = nil
            let text = line.text.clean
            if !text.isEmpty {
                enqueueStitched(Line(id: line.id, time: line.time, text: text, partial: false, createdAt: line.createdAt, speaker: line.speaker))
            }
            emitPendingUntranslated()
            pump()
            return
        }

        let items = stitcher.ingest(line)
        for item in items {
            enqueueStitched(item)
        }
        if stitcher.hasOpenSentence {
            scheduleSilenceFlush()
        }
        emitPendingUntranslated()
        pump()
    }

    public func replace(lineID: UUID, with parts: [Line]) {
        guard settings.translatorEngine != .off, !closed || workerTask != nil else { return }
        if let index = queue.firstIndex(where: { $0.id == lineID }) {
            queue.replaceSubrange(index...index, with: parts)
        } else {
            if inFlightID == lineID { replacedLineIDs.insert(lineID) }
            queue.insert(contentsOf: parts, at: 0)
        }
        emitPendingUntranslated()
        pump()
    }

    private var inFlightID: UUID?

    public func setSpeaker(_ speaker: SpeakerTag, lineID: UUID) {
        if let index = queue.firstIndex(where: { $0.id == lineID }) { queue[index].speaker = speaker }
    }

    @discardableResult
    public func withdrawPreview() -> Bool {
        guard revisablePreview else { return false }
        previewGeneration += 1
        revisableTail = ""
        latestPreview = nil
        lastPreviewResult = nil
        if stitcher.hasOpenSentence { scheduleSilenceFlush() }
        emitPendingUntranslated()
        return true
    }

    public func pauseForBackground() {
        paused = true
        workerTask?.cancel()
        workerTask = nil
    }

    public func resumeFromForeground() {
        guard !closed else { return }
        paused = false
        pump()
    }

    public func finish() async {
        closed = true
        flushTask?.cancel()
        flushTask = nil
        if let tail = stitcher.flush() {
            enqueueStitched(tail)
        }
        latestPreview = nil
        emitPendingUntranslated()
        if !paused {
            pump()
            await workerTask?.value
        }
        inFlightSource = nil
        emitPendingUntranslated()
    }

    public func cancel() {
        closed = true
        flushTask?.cancel()
        flushTask = nil
        previewTimer?.cancel()
        previewTimer = nil
        workerTask?.cancel()
        workerTask = nil
        queue.removeAll()
        inFlightSource = nil
        latestPreview = nil
        lastPreviewResult = nil
        revisableTail = ""
        stitcher.reset()
        onPendingUntranslated("")
    }

    private func enqueueStitched(_ item: Line) {
        if item.partial {
            if !isCommittedOnlyMode {
                latestPreview = item
            }
        } else {
            if latestPreview?.text.clean == item.text.clean {
                latestPreview = nil
            }
            queue.append(item)
        }
    }

    private func emitPendingUntranslated() {
        guard isCommittedOnlyMode else {
            onPendingUntranslated("")
            return
        }
        var parts = [String]()
        if let active = inFlightSource?.clean, !active.isEmpty {
            parts.append(active)
        }
        for queued in queue {
            let t = queued.text.clean
            if !t.isEmpty { parts.append(t) }
        }
        let open = revisableTail.isEmpty
            ? stitcher.pendingUntranslatedText
            : TranslationSentenceStitcher.join(stitcher.openText, revisableTail)
        if !open.isEmpty {
            parts.append(open)
        }
        let combined = parts.reduce("") { TranslationSentenceStitcher.join($0, $1) }
        onPendingUntranslated(combined)
    }

    private func scheduleSilenceFlush() {
        let delay = flushDelaySeconds
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, !self.closed else { return }
            if let tail = self.stitcher.flush() {
                self.enqueueStitched(tail)
                self.emitPendingUntranslated()
                self.pump()
            }
        }
    }

    private var previewReady: Bool {
        !isCommittedOnlyMode && latestPreview != nil && Date() >= nextPreviewAt
    }

    private func schedulePreviewIfNeeded() {
        guard previewInterval > 0, !closed, !paused, !isCommittedOnlyMode, latestPreview != nil, previewTimer == nil else { return }
        let delay = max(0.02, nextPreviewAt.timeIntervalSinceNow)
        previewTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self else { return }
            self.previewTimer = nil
            if !Task.isCancelled { self.pump() }
        }
    }

    private func pump() {
        guard !paused, workerTask == nil else { return }
        guard !queue.isEmpty || previewReady else { return schedulePreviewIfNeeded() }

        workerTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.workerTask = nil
                self.inFlightSource = nil
                self.inFlightID = nil
                self.emitPendingUntranslated()
                if !self.paused { self.pump() }
            }

            while !Task.isCancelled && !self.paused {
                let nextItem: Line
                let isFinal: Bool
                if !self.queue.isEmpty {
                    nextItem = self.queue.removeFirst()
                    isFinal = true
                    self.inFlightSource = nextItem.text.clean
                    self.inFlightID = nextItem.id
                    self.emitPendingUntranslated()
                } else if self.previewReady, let preview = self.latestPreview {
                    self.latestPreview = nil
                    self.nextPreviewAt = Date().addingTimeInterval(self.previewInterval)
                    nextItem = preview
                    isFinal = false
                } else {
                    break
                }

                let src = nextItem.text.clean
                guard !src.isEmpty else {
                    self.inFlightSource = nil
                    continue
                }

                if let cached = self.lastPreviewResult, cached.source == src {
                    if isFinal {
                        self.lastPreviewResult = nil
                        self.inFlightSource = nil
                        self.onOutput(nextItem, cached.translated, true)
                        self.emitPendingUntranslated()
                    } else {
                        self.onOutput(nextItem, cached.translated, false)
                    }
                    continue
                }

                let snapshot = self.settings
                let generation = self.previewGeneration
                do {
                    let translateStarted = Date()
                    let translated = try await self.translator(nextItem, snapshot)
                    PerfCounters.shared.addTranslation(Date().timeIntervalSince(translateStarted))
                    guard !Task.isCancelled else { break }
                    if isFinal, self.replacedLineIDs.remove(nextItem.id) != nil {
                        self.inFlightSource = nil
                        continue
                    }
                    if !isFinal && (self.revisablePreview || self.perLine) {
                        if generation != self.previewGeneration { continue }
                        if let newer = self.latestPreview, newer.time != nextItem.time || !newer.text.clean.hasPrefix(src) { continue }
                    }
                    let cleanOut = translated.clean
                    self.inFlightSource = nil
                    guard !cleanOut.isEmpty else {
                        self.emitPendingUntranslated()
                        continue
                    }
                    if isFinal {
                        self.lastPreviewResult = nil
                        self.onOutput(nextItem, cleanOut, true)
                        self.emitPendingUntranslated()
                    } else {
                        self.lastPreviewResult = (src, cleanOut)
                        self.onOutput(nextItem, cleanOut, false)
                    }
                } catch is CancellationError {
                    self.inFlightSource = nil
                    if isFinal {
                        self.queue.insert(nextItem, at: 0)
                    }
                    self.emitPendingUntranslated()
                    break
                } catch {
                    self.inFlightSource = nil
                    if !self.paused {
                        self.onError(error)
                    } else if isFinal {
                        self.queue.insert(nextItem, at: 0)
                    }
                    self.emitPendingUntranslated()
                    break
                }
            }
        }
    }
}
