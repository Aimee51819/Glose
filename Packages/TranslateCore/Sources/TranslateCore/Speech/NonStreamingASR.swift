import Foundation

// Ported from Meeting Me 3.0 (macOS sister project, same author): NonStreamingASR.swift.
// Logic unchanged; types adapted to Glose (AudioFrame, TranscriptEmit, async callbacks).

/// A whole-utterance model may punctuate every preview, even mid-word.
/// Only advance the audio cursor at a pause or a verified word boundary.
public enum NonStreamingASR {
    public static let defaultSeconds = 20
    static let segmentRange = 5...30
    static func clampedSeconds(_ value: Int) -> Int {
        min(segmentRange.upperBound, max(segmentRange.lowerBound, value))
    }

    /// Opt in per backend. Existing chunked and native streaming backends keep their own policies.
    public struct Profile: Sendable {
        public let firstMS: Int
        public let intervalMS: Int
        public let cooldownMS: Int
        public let wordTimestamps: Bool
        public var useVAD = false
        public var segmentSeconds = NonStreamingASR.defaultSeconds
        /// Glose: heat-aware pacing (Settings.adaptivePerformance). Off = Meeting Me timings exactly.
        public var adaptive = false
        /// Glose: ease off at critical heat even when `adaptive` is off (Settings.forceEaseOffWhenCritical).
        public var forceWhenCritical = false

        public init(firstMS: Int, intervalMS: Int, cooldownMS: Int, wordTimestamps: Bool,
                    useVAD: Bool = false, segmentSeconds: Int = NonStreamingASR.defaultSeconds,
                    adaptive: Bool = false, forceWhenCritical: Bool = false) {
            self.firstMS = firstMS; self.intervalMS = intervalMS; self.cooldownMS = cooldownMS
            self.wordTimestamps = wordTimestamps; self.useVAD = useVAD; self.segmentSeconds = segmentSeconds
            self.adaptive = adaptive; self.forceWhenCritical = forceWhenCritical
        }
    }

    /// Recording imports decode each chunk once, with no previews or live alignment.
    public static func transcribeFile(_ frames: AsyncStream<AudioFrame>, emit: @escaping TranscriptEmit,
                               commit: @escaping Commit, infer: Infer) async throws {
        var pcm = Data(), quiet = 0, start = 0.0, active = false
        // Glose: a chunk whose decode was cut short (output budget, repetition) is split at its quietest
        // point and the halves decoded again (up to two levels), so dense speech doesn't lose its tail.
        func decodeChunk(_ audio: Data, depth: Int = 0) async throws -> String {
            let result = try await infer(audio, false)
            guard result.truncated, depth < 2, audio.count > 6 * rate else { return result.text.clean }
            let cut = Self.quietestCut(audio)
            guard cut > rate, cut < audio.count - rate else { return result.text.clean }
            let head = try await decodeChunk(Data(audio.prefix(cut)), depth: depth + 1)
            let tail = try await decodeChunk(Data(audio.suffix(from: audio.startIndex + cut)), depth: depth + 1)
            return TranslationSentenceStitcher.join(head, tail)
        }
        func flush(_ end: Double) async throws {
            let text = try await decodeChunk(pcm)
            try Task.checkCancellation()
            await emit(text, start, true)
            await commit(end, false)
            pcm.removeAll(keepingCapacity: true)
            active = false
            quiet = 0
        }
        for await frame in frames {
            try Task.checkCancellation()
            let voiced = frame.data.pcm16Level > 0.002
            if !active && !voiced {
                pcm.append(frame.data)
                pcm = Data(pcm.suffix(9600))
                continue
            }
            if !active {
                active = true
                start = max(0, frame.start - Double(pcm.count) / Double(rate))
            }
            pcm.append(frame.data)
            quiet = voiced ? 0 : quiet + frame.data.count
            if quiet >= 19200 || pcm.count >= 800000 { try await flush(frame.end) }
        }
        try Task.checkCancellation()
        if active { try await flush(start + Double(pcm.count) / Double(rate)) }
    }

    public struct Result: Decodable, Sendable {
        public struct Word: Decodable, Sendable {
            public let word: String
            public let start: Double
            public let end: Double
        }
        public let text: String
        public var words: [Word] = []
        /// The decode hit the model's output budget (or started repeating) before the end: `text` is partial.
        public var truncated = false

        public init(text: String, words: [Word] = [], truncated: Bool = false) {
            self.text = text; self.words = words; self.truncated = truncated
        }

        enum CodingKeys: String, CodingKey { case text, words }
    }
    public typealias Infer = (Data, Bool) async throws -> Result
    /// Where the confirmed text ends (audio time) and whether it ends at a sentence confirmed by word times
    /// (true) — not at a pause (speech end) or a forced length cut (false).
    public typealias Commit = @Sendable (Double, Bool) async -> Void
    public typealias Notice = @Sendable (String) async -> Void
    /// Bytes per second of 16 kHz mono PCM16.
    static let rate = 32000

    static func complete(_ text: String) -> Bool {
        guard TranslationSentenceStitcher.isCompleteSentence(text) else { return false }
        let tokens = text.lowercased().split(whereSeparator: { $0.isWhitespace })
        guard let last = tokens.last else { return false }
        // Titles, initials and trailing connectives are particularly common in EN/FR meetings.
        if last.hasSuffix(".") {
            if ["etc.", "ex.", "janv.", "févr.", "avr.", "juil.", "sept.", "oct.", "nov.", "déc.",
                "mlle.", "p.", "pp.", "vol.", "a.m.", "p.m.", "u.s.", "u.k."].contains(last) { return false }
            if last.count == 2, last.first?.isASCII == true, last.first?.isLetter == true { return false }
            if tokens.count > 1 && ["the.", "a.", "and.", "or.", "but.", "to.", "of.", "for.", "with.",
                "le.", "la.", "les.", "de.", "du.", "des.", "et.", "ou.", "que.", "pour.", "avec.", "mais."].contains(last) { return false }
        }
        return true
    }

    /// Byte offset (sample-aligned) of the quietest 200 ms in the last 4 s of a segment, ignoring its final 0.3 s.
    static func quietestCut(_ pcm: Data) -> Int {
        let sampleCount = pcm.count / 2
        let window = 3200, hop = 320                     // 200 ms windows, 20 ms hops (16 kHz)
        let end = sampleCount - 4800                     // keep the last 0.3 s with the next segment
        let begin = max(0, end - 64000)                  // search the last 4 s
        guard end - begin > window else { return pcm.count }
        return pcm.withUnsafeBytes { raw -> Int in
            let samples = raw.bindMemory(to: Int16.self)
            var best = Double.greatestFiniteMagnitude, bestAt = end
            var offset = begin
            while offset + window <= end {
                var energy = 0.0
                var i = offset
                while i < offset + window { let v = Double(samples[i]); energy += v * v; i += 4 }
                if energy < best { best = energy; bestAt = offset + window / 2 }
                offset += hop
            }
            return bestAt * 2
        }
    }

    static func firstSentence(_ text: String) -> String? {
        let segments = TranslationSentenceStitcher.splitSentences(text, minSegmentChars: 1)
        guard segments.count > 1, let first = segments.first, complete(first),
              text.hasPrefix(first), segments[1].count >= 2 else { return nil }
        return first
    }

    /// Shortest silence (s) between two words that may separate sentences in a mid-speech cut.
    static let minSentenceGap = 0.9

    static func cut(_ result: Result, previous: String, duration: Double) -> (String, Int)? {
        // Local agreement with right context on both passes. Reject uncertain alignments.
        guard let head = firstSentence(previous), head == firstSentence(result.text) else { return nil }
        func key(_ value: String) -> [Character] { Array(value.lowercased().filter { $0.isLetter || $0.isNumber }) }
        let target = key(head).count
        let text = key(result.text)
        guard target > 0, result.words.count > 1 else { return nil }
        // Glose: walk the timed words through the text in order. Word-timestamp heads may leave out a few
        // pieces (FluidAudio's Chinese timings skip some characters), so a word may start a little after the
        // previous one ended; a boundary that falls inside a missing piece is rejected.
        var position = 0
        for i in 0..<(result.words.count - 1) {
            let piece = key(result.words[i].word)
            if piece.isEmpty { continue }
            var found: Int?
            var at = position
            while at <= min(position + 3, text.count - piece.count) {
                if Array(text[at..<(at + piece.count)]) == piece { found = at; break }
                at += 1
            }
            guard let start = found else { return nil }
            if start > target { return nil }
            position = start + piece.count
            if position < target { continue }
            if position > target { return nil }   // the sentence end falls inside this word
            let word = result.words[i], next = result.words[i + 1]
            guard word.end > 0.25, next.start >= word.end, next.start < duration - 0.32 else { return nil }
            // Glose: the model also puts a period at a short hesitation (0.4–0.8 s mid-sentence). Only a real
            // pause (the silence between the words, as the VAD would measure it) confirms a sentence break.
            guard next.start - word.end >= minSentenceGap else { return nil }
            let boundary = (word.end + next.start) / 2
            return (head, Int(boundary * 16000) * 2)
        }
        return nil
    }

    public static func run(_ frames: AsyncStream<AudioFrame>, profile: Profile?, automatic: Bool,
                    emit: @escaping TranscriptEmit, commit: @escaping Commit,
                    warn: @escaping Notice = { _ in }, infer: Infer) async throws {
        guard let profile else {
            return try await transcribeFile(frames, emit: emit, commit: commit, infer: infer)
        }
        var detector: SpeechActivity?
        func fallBackToLevel() async {
            detector = nil
            await warn(tr("人声检测不可用，已改用音量判断停顿。", en: "VAD unavailable. Using audio levels for pauses."))
        }
        if profile.useVAD {
            do { detector = try SpeechActivity() } catch { await fallBackToLevel() }
        }
        let maxBytes = clampedSeconds(profile.segmentSeconds) * rate
        // Previous audio also counts against the 35 s encoder window.
        let contextLimit = min(6 * rate, 34 * rate - maxBytes)
        let first = (automatic ? 1200 : profile.firstMS) * rate / 1000
        let step = profile.intervalMS * rate / 1000
        var pcm = Data(), quiet = 0, start = 0.0, active = false
        enum Pause { case listening, needsConfirmation, stable, revised }
        var next = first, previous = "", pause = Pause.listening
        func words(_ text: String) -> String {
            text.lowercased().filter { $0.isLetter || $0.isNumber }
        }
        var resume = ContinuousClock.now
        var lastText = "", lastVoicedSize = -1
        // Keep one short confirmed sentence as acoustic context for names and liaison.
        // Never re-emit its text. If the prefix changes, retry with uncommitted audio alone.
        var context = Data(), confirmed = ""
        // Glose: adaptive pacing (decode latency + device heat) on top of the Meeting Me timings.
        var pacing = NonStreamingPacing(adaptive: profile.adaptive, forceWhenCritical: profile.forceWhenCritical)
        func decode(_ aligned: Bool = false) async throws -> Result {
            try Task.checkCancellation()
            let began = ContinuousClock.now
            defer { pacing.record(ContinuousClock.now - began) }
            let result: Result
            if !context.isEmpty {
                let full = try await infer(context + pcm, aligned)
                let tail = String(full.text.dropFirst(confirmed.count)).clean
                if full.text.hasPrefix(confirmed), !tail.isEmpty {
                    let offset = Double(context.count) / Double(rate)
                    let words = full.words.filter { $0.start >= offset - 0.04 }.map {
                        Result.Word(word: $0.word, start: $0.start - offset, end: $0.end - offset)
                    }
                    result = Result(text: tail, words: words)
                } else {
                    context = Data()
                    try Task.checkCancellation()
                    result = try await infer(pcm, aligned)
                }
            } else {
                result = try await infer(pcm, aligned)
            }
            try Task.checkCancellation()
            lastVoicedSize = pcm.count - quiet
            lastText = result.text.clean
            return result
        }
        func finish(_ end: Double) async throws {
            guard active else { return }
            if lastVoicedSize != pcm.count - quiet || lastText.isEmpty { _ = try await decode() }
            await emit(lastText, start, true)
            // Glose: report where speech ended (VAD / level), not the end of the trailing silence, so the
            // caller can measure the real pause before speech resumes.
            await commit(max(start, end - Double(quiet) / Double(rate)), false)
            context = Data(); confirmed = ""
            pcm.removeAll(keepingCapacity: true)
            quiet = 0; active = false; pause = .listening
            previous = ""; lastText = ""; lastVoicedSize = -1; next = first
        }
        // Glose: a segment that hits the length cap during continuous speech is cut at its quietest moment
        // in the last few seconds (a breath, a word gap), not mid-word at the cap. The audio after the cut
        // starts the next segment, so no word is lost or recognized twice.
        func finishAtQuietestPoint() async throws {
            let cut = Self.quietestCut(pcm)
            guard cut > rate / 2, cut < pcm.count - rate / 4 else { return try await finish(start + Double(pcm.count) / Double(rate)) }
            let tail = Data(pcm.suffix(from: pcm.startIndex + cut))
            pcm = Data(pcm.prefix(cut))
            quiet = 0
            _ = try await decode()
            let cutTime = start + Double(cut) / Double(rate)
            #if DEBUG
            print(String(format: "NONSTREAMING_CUT quiet at %.2fs of %.2fs: %@", Double(cut) / Double(rate),
                         Double(cut + tail.count) / Double(rate), lastText))
            #endif
            await emit(lastText, start, true)
            await commit(cutTime, false)
            context = Data(); confirmed = ""
            pcm = tail
            start = cutTime
            quiet = 0; pause = .listening
            previous = ""; lastText = ""; lastVoicedSize = -1
            next = min(first, pcm.count + step)
        }
        func consume(_ frame: AudioFrame, voiced: Bool) async throws {
            if !active && !voiced {
                pcm.append(frame.data)
                pcm = Data(pcm.suffix(9600))
                return
            }
            if !active {
                active = true
                start = max(0, frame.start - Double(pcm.count) / Double(rate))
            }
            pcm.append(frame.data)
            quiet = voiced ? 0 : quiet + frame.data.count
            if voiced { pause = .listening }
            // The legacy level-only path also prefers a pause after 12 seconds.
            if quiet >= 48000 || (detector == nil && pcm.count >= 384000 && quiet >= 25600) {
                try await finish(frame.end)
                return
            }
            if pcm.count >= pacing.maxBytes(maxBytes) {
                try await finishAtQuietestPoint()
                return
            }
            if quiet >= 11200 && pause == .listening {
                _ = try await decode()
                // Ignore changes in case or punctuation. New words at the pause
                // deserve a second pass before committing a translation.
                pause = detector != nil && words(lastText) != words(previous) ? .needsConfirmation : .stable
                // A hesitation can produce identical false punctuation on consecutive passes.
                if lastText != previous { await emit(lastText, start, false) }
                previous = lastText
            }
            if quiet >= 25600 && pause == .needsConfirmation {
                _ = try await decode()
                pause = words(lastText) == words(previous) ? .stable : .revised
                if lastText != previous { await emit(lastText, start, false) }
                previous = lastText
            }
            // Glose: 1.0 s (Meeting Me: 0.8 s) — the model ends every pause with a period, and a breath is often
            // longer than 0.8 s; keeping the window open a little longer keeps the sentence in one decode.
            if quiet >= 32000 && pause == .stable && complete(lastText) {
                try await finish(frame.end)
                return
            }
            guard voiced, pcm.count >= next, ContinuousClock.now >= resume, pacing.allowsPreview else { return }
            let align = profile.wordTimestamps && pcm.count >= 96000 && firstSentence(previous) != nil
            let result = try await decode(align)
            if align, let (head, bytes) = cut(result, previous: previous, duration: Double(pcm.count) / Double(rate)) {
                let headStart = start
                start += Double(bytes) / Double(rate)
                let tailStart = start
                let tail = String(result.text.dropFirst(head.count)).clean
                #if DEBUG
                print(String(format: "NONSTREAMING_CUT sentence at %.2fs: %@", Double(bytes) / Double(rate), head))
                #endif
                // Publish the confirmed head, then the tail preview, back to back.
                await emit(head, headStart, true)
                await commit(tailStart, true)
                if !tail.isEmpty { await emit(tail, tailStart, false) }
                context = bytes <= contextLimit ? Data(pcm.prefix(bytes)) : Data()
                confirmed = head
                pcm = Data(pcm.dropFirst(bytes))
                lastText = tail
                lastVoicedSize = -1
                previous = tail
            }
            if lastText != previous { await emit(lastText, start, false) }
            previous = lastText
            next = pcm.count + pacing.step(step)
            // After slow inference, drain buffered audio before another preview.
            resume = .now.advanced(by: pacing.cooldown(profile.cooldownMS))
        }
        for await frame in frames {
            try Task.checkCancellation()
            var voiced: Bool
            do {
                voiced = try detector?.containsSpeech(frame.data) ?? (frame.data.pcm16Level > 0.002)
            } catch {
                await fallBackToLevel()
                voiced = frame.data.pcm16Level > 0.002
            }
            if pcm.count + frame.data.count <= maxBytes {
                try await consume(frame, voiced: voiced)
                continue
            }
            // Split a capture callback crossing the cap without losing its remainder.
            var remaining = frame.data
            while !remaining.isEmpty {
                let length = min(remaining.count, maxBytes - pcm.count)
                let end = frame.end - Double(remaining.count - length) / Double(rate)
                try await consume(AudioFrame(data: Data(remaining.prefix(length)), end: end), voiced: voiced)
                remaining.removeFirst(length)
            }
        }
        try Task.checkCancellation()
        try await finish(start + Double(pcm.count) / Double(rate))
    }
}
