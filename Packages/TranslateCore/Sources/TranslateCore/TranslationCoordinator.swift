import Foundation

/// Runs single-sentence stitched translation (Apple Translate, Local AI Hy-MT3 1.8B, or Online/LAN AI)
/// with optional committed-only mode for Local AI, muted live untranslated preview text,
/// preview cache reuse, silence auto-flush, and background pause/resume.
@MainActor
public final class TranslationCoordinator {
    public typealias TranslateBlock = @Sendable (_ text: String, _ settings: Settings) async throws -> String
    public typealias OutputBlock = @MainActor (_ text: String, _ time: Double, _ isFinal: Bool) -> Void
    public typealias PendingBlock = @MainActor (_ untranslatedText: String) -> Void
    public typealias ErrorBlock = @MainActor (_ error: Error) -> Void

    private var settings: Settings
    private let translator: TranslateBlock
    private let onOutput: OutputBlock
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
    private let forceLiveLocalAI: Bool

    private var isCommittedOnlyMode: Bool {
        switch settings.translatorEngine {
        case .hyMT:
            return forceLiveLocalAI ? false : settings.aiTranslateCommittedOnly
        case .openAICompatible, .appleIntelligence:
            return settings.aiTranslateCommittedOnly
        case .apple, .off:
            return false
        }
    }

    public init(
        settings: Settings,
        flushDelaySeconds: Double = 3.5,
        forceLiveLocalAI: Bool = false,
        translator: @escaping TranslateBlock,
        onOutput: @escaping OutputBlock,
        onPendingUntranslated: @escaping PendingBlock = { _ in },
        onError: @escaping ErrorBlock
    ) {
        self.settings = settings
        self.flushDelaySeconds = flushDelaySeconds
        self.forceLiveLocalAI = forceLiveLocalAI
        self.stitcher = TranslationSentenceStitcher(softClauseLimit: settings.softClauseLimit(for: settings.translatorEngine))
        self.translator = translator
        self.onOutput = onOutput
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
        workerTask?.cancel()
        workerTask = nil
        queue.removeAll()
        inFlightSource = nil
        latestPreview = nil
        lastPreviewResult = nil
        stitcher.reset()
        onPendingUntranslated("")
    }

    private func enqueueStitched(_ item: Line) {
        if item.partial {
            // In Local AI committed-only mode, NEVER spam the local LLM with unsegmented partials!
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
        let open = stitcher.pendingUntranslatedText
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

    private func pump() {
        guard !paused, workerTask == nil else { return }
        guard !queue.isEmpty || (!isCommittedOnlyMode && latestPreview != nil) else { return }

        workerTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.workerTask = nil
                self.inFlightSource = nil
                self.emitPendingUntranslated()
                if !self.paused && (!self.queue.isEmpty || (!self.isCommittedOnlyMode && self.latestPreview != nil)) {
                    self.pump()
                }
            }

            while !Task.isCancelled && !self.paused {
                let nextItem: Line
                let isFinal: Bool
                if !self.queue.isEmpty {
                    nextItem = self.queue.removeFirst()
                    isFinal = true
                    self.inFlightSource = nextItem.text.clean
                    self.emitPendingUntranslated()
                } else if !self.isCommittedOnlyMode, let preview = self.latestPreview {
                    self.latestPreview = nil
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

                // Reuse identical preview translation when the sentence finalizes without changes.
                if let cached = self.lastPreviewResult, cached.source == src {
                    if isFinal {
                        self.lastPreviewResult = nil
                        self.inFlightSource = nil
                        self.onOutput(cached.translated, nextItem.time, true)
                        self.emitPendingUntranslated()
                    } else {
                        self.onOutput(cached.translated, nextItem.time, false)
                    }
                    continue
                }

                let snapshot = self.settings
                do {
                    let translated = try await self.translator(src, snapshot)
                    guard !Task.isCancelled else { break }
                    let cleanOut = translated.clean
                    self.inFlightSource = nil
                    guard !cleanOut.isEmpty else {
                        self.emitPendingUntranslated()
                        continue
                    }
                    if isFinal {
                        self.lastPreviewResult = nil
                        self.onOutput(cleanOut, nextItem.time, true)
                        self.emitPendingUntranslated()
                    } else {
                        self.lastPreviewResult = (src, cleanOut)
                        self.onOutput(cleanOut, nextItem.time, false)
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
