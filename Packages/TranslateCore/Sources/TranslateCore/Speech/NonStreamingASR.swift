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
    /// Speech (re)starts at this audio time: the VAD / level onset of a new segment.
    public typealias Activity = @Sendable (Double) async -> Void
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

    /// Shortest silence (s) between two words that may separate sentences in a mid-speech cut. The model also
    /// puts a period at a short hesitation (0.4–0.8 s mid-sentence); only a real pause confirms a sentence.
    static let minSentenceGap = 0.9
    /// Shortest gap (s) between two confirmed words where the window may be cut mid-sentence. Zero: fluent
    /// speech has no gaps (transcribe.cpp times touching words end to end), and the audio before a cut is
    /// decoded again as context, so the boundary word is never split for the model; words are told apart by
    /// their middles.
    static let minWordGap = 0.0
    /// Words ending this close (s) to the end of the window are still unstable and never confirmed.
    static let unstableTail = 0.6
    /// Acoustic context (s) decoded before the window after a mid-speech cut (its text is dropped again).
    static let contextSeconds = 4

    static func key(_ value: String) -> [Character] { Array(value.lowercased().filter { $0.isLetter || $0.isNumber }) }

    /// Timed words placed in their text: `letters` holds the index of every letter / digit of the text, `spans`
    /// each word's range among them. Words appear in order; up to 3 letters may be skipped between two
    /// (word-timestamp heads leave out a few pieces, e.g. some Chinese characters).
    struct Located {
        let letters: [String.Index]
        let spans: [Range<Int>]
    }

    static func locate(_ words: [Result.Word], in text: String) -> Located? {
        var letters: [String.Index] = [], keys: [String] = []
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            if c.isLetter || c.isNumber { letters.append(i); keys.append(String(c).lowercased()) }
            i = text.index(after: i)
        }
        var spans: [Range<Int>] = [], position = 0
        for word in words {
            let piece = key(word.word).map(String.init)
            guard !piece.isEmpty else { return nil }
            var found: Int?
            var at = position
            while at <= min(position + 3, keys.count - piece.count) {
                if Array(keys[at..<(at + piece.count)]) == piece { found = at; break }
                at += 1
            }
            guard let begin = found else { return nil }
            spans.append(begin..<(begin + piece.count))
            position = begin + piece.count
        }
        return Located(letters: letters, spans: spans)
    }

    /// End of the text after its first `end` letters, with the punctuation right after them ("，", "。", ",").
    static func pieceEnd(_ text: String, _ located: Located, letters end: Int) -> String.Index {
        guard end > 0 else { return text.startIndex }
        var i = text.index(after: located.letters[end - 1])
        while i < text.endIndex, !text[i].isLetter, !text[i].isNumber, !text[i].isWhitespace { i = text.index(after: i) }
        return i
    }

    /// The part of a decode of (context + window) that belongs to the window: the words whose middle falls
    /// after the context, and the text from the end of the last context word. nil when the words can't be
    /// placed in the text, or none fell in the context (it always holds speech: such a decode isn't trusted).
    static func stripContext(_ full: Result, contextSeconds offset: Double) -> Result? {
        let words = full.words.filter { !key($0.word).isEmpty }
        guard let located = locate(words, in: full.text) else { return nil }
        let first = words.firstIndex { ($0.start + $0.end) / 2 >= offset } ?? words.count
        guard first > 0 else { return nil }
        let from = pieceEnd(full.text, located, letters: located.spans[first - 1].upperBound)
        let kept = words[first...].map {
            Result.Word(word: $0.word, start: max(0, $0.start - offset), end: max(0, $0.end - offset))
        }
        return Result(text: String(full.text[from...]).clean, words: kept, truncated: full.truncated)
    }

    struct WordCut {
        let head: String
        let tail: String
        /// Byte offset of the cut in the window.
        let bytes: Int
        /// The head is a sentence that ends at a real pause.
        let sentence: Bool
        /// The tail's words, timed from the cut.
        let tailWords: [Result.Word]
    }

    /// Word-level local agreement (LocalAgreement-2, as in whisper_streaming / WhisperKit): the leading words
    /// two consecutive passes agree on (same letters, about the same time), short of the last `unstableTail`
    /// seconds, are confirmed and never change again. The window is cut after the first confirmed sentence
    /// that ends at a real pause (word gap or VAD silence >= minSentenceGap), else after the last confirmed
    /// word followed by a gap — never right after sentence punctuation at a short gap (a provisional period).
    /// `silence(from, to)` is the longest VAD non-speech run (s) between two window times.
    static func wordCut(_ result: Result, previous: [Result.Word], duration: Double,
                        silence: ((Double, Double) -> Double)?) -> WordCut? {
        let words = result.words.filter { !key($0.word).isEmpty }
        guard words.count > 1, !previous.isEmpty, let located = locate(words, in: result.text) else { return nil }
        var agreed = 0
        while agreed < min(words.count, previous.count), key(words[agreed].word) == key(previous[agreed].word),
              abs(words[agreed].start - previous[agreed].start) < 0.5 {
            agreed += 1
        }
        var best: WordCut?
        var k = 1
        while k <= agreed, k < words.count {
            defer { k += 1 }
            let word = words[k - 1], next = words[k]
            // A boundary inside letters the timing head left out is uncertain.
            guard word.end >= 0.6, word.end <= duration - unstableTail, next.start < duration - 0.32,
                  next.start >= word.end - 0.02, located.spans[k].lowerBound == located.spans[k - 1].upperBound
            else { continue }
            // VAD silence around the boundary (word times may be off by a few hundred ms).
            let vad = silence?(max(0, word.end - 0.3), min(duration, next.start + 0.3))
            let gap = max(0, next.start - word.end, vad ?? 0)
            guard gap >= minWordGap else { continue }
            let end = pieceEnd(result.text, located, letters: located.spans[k - 1].upperBound)
            let head = String(result.text[..<end]).clean
            guard key(head).count >= 2 else { continue }
            let boundary = max(word.end, (word.end + next.start) / 2)
            let isSentence = complete(head)
            // A sentence ends only at a pause the VAD measured (word-time gaps alone can be inflated: Chinese
            // timings skip characters); without VAD, the word gap.
            if isSentence && (vad ?? gap) < minSentenceGap { continue }
            let piece = WordCut(head: head, tail: String(result.text[end...]).clean, bytes: Int(boundary * 16000) * 2,
                                sentence: isSentence,
                                tailWords: words[k...].map {
                                    Result.Word(word: $0.word, start: $0.start - boundary, end: $0.end - boundary)
                                })
            if isSentence { return piece }
            best = piece
        }
        return best
    }

    /// Clause punctuation a fallback cut may follow.
    static let clauseMarks: Set<Character> = [",", "，", "、", ";", "；", ":", "："]

    /// LocalAgreement-1 fallback, for a window two passes keep disagreeing on: the latest pass alone decides.
    /// The cut goes after the last stable word (short of `unstableTail`) that ends a clause (comma, 、, ;, :) or a
    /// sentence; with `anyWord`, else after the last stable word. Never inside letters the timing head left out.
    static func singlePassCut(_ result: Result, duration: Double, anyWord: Bool,
                              silence: ((Double, Double) -> Double)?) -> WordCut? {
        let words = result.words.filter { !key($0.word).isEmpty }
        guard words.count > 1, let located = locate(words, in: result.text) else { return nil }
        var fallback: WordCut?
        var k = words.count - 1
        while k >= 1 {
            defer { k -= 1 }
            let word = words[k - 1], next = words[k]
            guard word.end >= 0.6, word.end <= duration - unstableTail, next.start < duration - 0.32,
                  next.start >= word.end - 0.02, located.spans[k].lowerBound == located.spans[k - 1].upperBound
            else { continue }
            let end = pieceEnd(result.text, located, letters: located.spans[k - 1].upperBound)
            let head = String(result.text[..<end]).clean
            guard key(head).count >= 2 else { continue }
            let boundary = max(word.end, (word.end + next.start) / 2)
            let vad = silence?(max(0, word.end - 0.3), min(duration, next.start + 0.3))
            let isSentence = complete(head) && (vad ?? max(0, next.start - word.end)) >= minSentenceGap
            let piece = WordCut(head: head, tail: String(result.text[end...]).clean, bytes: Int(boundary * 16000) * 2,
                                sentence: isSentence,
                                tailWords: words[k...].map {
                                    Result.Word(word: $0.word, start: $0.start - boundary, end: $0.end - boundary)
                                })
            if let last = head.last, clauseMarks.contains(last) || isSentence { return piece }
            if anyWord, fallback == nil, !TranslationSentenceStitcher.isCompleteSentence(head) { fallback = piece }
        }
        return fallback
    }

    public static func run(_ frames: AsyncStream<AudioFrame>, profile: Profile?, automatic: Bool,
                    emit: @escaping TranscriptEmit, commit: @escaping Commit,
                    warn: @escaping Notice = { _ in }, speech: @escaping Activity = { _ in },
                    infer: Infer) async throws {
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
        // Acoustic context for names and liaison; its text is never re-emitted.
        // Glose: kept after every mid-speech cut (word, sentence or length cut) when the model returns word times;
        // the decode of (context + window) is trimmed back to the window by word times.
        var context = Data()
        let contextBytes = min(contextSeconds * rate, contextLimit)
        // Word-level local agreement: the previous pass's words, timed from the window start.
        var previousWords: [Result.Word] = []
        var lastSpeechEnd = -Double.infinity
        // Glose: Silero speech probability per 512 samples of the stream, to measure real pauses.
        var fed = 0
        var probs: [Float] = [], probsBase = 0
        func origin() -> Int { fed - pcm.count / 2 }          // stream sample of pcm's first sample
        func silence(_ t0: Double, _ t1: Double) -> Double {
            guard !probs.isEmpty, t1 > t0 else { return 0 }
            let s0 = origin() + Int(t0 * 16000), s1 = origin() + Int(t1 * 16000)
            var run = 0, best = 0, k = max(probsBase, (s0 + 511) / 512)
            while (k + 1) * 512 <= s1, k - probsBase < probs.count {
                if probs[k - probsBase] < 0.35 { run += 1; best = max(best, run) } else { run = 0 }
                k += 1
            }
            return Double(best) * 0.032
        }
        // A length cut goes in the middle of the longest VAD pause in the last 4 s (refined to its quietest
        // 20 ms); without one (continuous speech, or no VAD) at the quietest 200 ms by level.
        func vadCut() -> Int {
            let fallback = Self.quietestCut(pcm)
            guard !probs.isEmpty else { return fallback }
            let samples = pcm.count / 2, end = samples - 4800, begin = max(0, end - 64000), o = origin()
            guard end - begin > 3200 else { return fallback }
            var bestRun = 0, bestEnd = 0, run = 0, k = max(probsBase, (o + begin + 511) / 512)
            while (k + 1) * 512 <= o + end, k - probsBase < probs.count {
                if probs[k - probsBase] < 0.35 {
                    run += 1
                    if run > bestRun { bestRun = run; bestEnd = k }
                } else { run = 0 }
                k += 1
            }
            guard bestRun >= 3 else { return fallback }
            let from = (bestEnd - bestRun + 1) * 512 - o, to = (bestEnd + 1) * 512 - o
            return pcm.withUnsafeBytes { raw -> Int in
                let v = raw.bindMemory(to: Int16.self)
                var lowest = Double.greatestFiniteMagnitude, at = (from + to) / 2
                var offset = max(0, from)
                while offset + 320 <= min(to, samples) {
                    var energy = 0.0
                    for i in stride(from: offset, to: offset + 320, by: 2) { let x = Double(v[i]); energy += x * x }
                    if energy < lowest { lowest = energy; at = offset + 160 }
                    offset += 160
                }
                return at * 2
            }
        }
        // Glose: adaptive pacing (decode latency + device heat) on top of the Meeting Me timings.
        var pacing = NonStreamingPacing(adaptive: profile.adaptive, forceWhenCritical: profile.forceWhenCritical)
        func decode(_ aligned: Bool = false) async throws -> Result {
            try Task.checkCancellation()
            let began = ContinuousClock.now
            defer { pacing.record(ContinuousClock.now - began) }
            let result: Result
            if !context.isEmpty {
                let full = try await infer(context + pcm, true)
                if let window = Self.stripContext(full, contextSeconds: Double(context.count) / Double(rate)) {
                    result = window
                } else {
                    // The context's words couldn't be told apart: decode the window alone.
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
            // Glose: a pass at the pause sometimes drops the closing period another pass of the same words had.
            if !complete(lastText), complete(previous), words(previous) == words(lastText) { lastText = previous }
            await emit(lastText, start, true)
            // Glose: report where speech ended (VAD / level), not the end of the trailing silence, so the
            // caller can measure the real pause before speech resumes.
            await commit(max(start, end - Double(quiet) / Double(rate)), false)
            // Glose: keep the speech as context for the next segment too (its first word otherwise has no left
            // context and the first passes may drop it); dropped if the pause runs past 3 s.
            context = profile.wordTimestamps ? Data((context + pcm.prefix(max(0, pcm.count - quiet) & ~1)).suffix(contextBytes)) : Data()
            lastSpeechEnd = max(start, end - Double(quiet) / Double(rate))
            previousWords = []
            pcm.removeAll(keepingCapacity: true)
            quiet = 0; active = false; pause = .listening
            previous = ""; lastText = ""; lastVoicedSize = -1; next = first
        }
        // Glose: a segment that hits the length cap during continuous speech is cut at its quietest moment
        // in the last few seconds (a breath, a word gap), not mid-word at the cap. The audio after the cut
        // starts the next segment, so no word is lost or recognized twice.
        func finishAtQuietestPoint() async throws {
            // Glose: at the cap, cut after the last stable comma (or word) of a fresh pass — the quietest-point
            // cut below is only for models without word times.
            if profile.wordTimestamps {
                let result = try await decode(true)
                let duration = Double(pcm.count) / Double(rate)
                let vad: ((Double, Double) -> Double)? = detector == nil ? nil : silence
                if let piece = Self.singlePassCut(result, duration: duration, anyWord: false, silence: vad)
                    ?? Self.singlePassCut(result, duration: duration, anyWord: true, silence: vad) {
                    await applyCut(piece, kind: "cap")
                    next = pcm.count + pacing.step(step)
                    return
                }
            }
            let cut = vadCut()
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
            // Glose: keep the audio before the cut as context, so the first words after it aren't decoded
            // without their left context (needs word times to trim it back off).
            context = profile.wordTimestamps ? Data((context + pcm).suffix(contextBytes)) : Data()
            previousWords = []
            pcm = tail
            start = cutTime
            quiet = 0; pause = .listening
            previous = ""; lastText = ""; lastVoicedSize = -1
            next = min(first, pcm.count + step)
        }
        /// Confirms the head of a cut (word / sentence agreement, comma fallback, cap) and slides the window.
        func applyCut(_ piece: WordCut, kind: String) async {
            let headStart = start
            let seconds = Double(piece.bytes) / Double(rate)
            start += seconds
            let tailStart = start
            #if DEBUG
            print(String(format: "NONSTREAMING_CUT %@ at %.2fs: %@", kind, seconds, piece.head))
            #endif
            // Publish the confirmed head, then the tail preview, back to back.
            await emit(piece.head, headStart, true)
            await commit(tailStart, piece.sentence)
            if !piece.tail.isEmpty { await emit(piece.tail, tailStart, false) }
            context = Data((context + pcm.prefix(piece.bytes)).suffix(contextBytes))
            pcm = Data(pcm.dropFirst(piece.bytes))
            quiet = 0
            lastText = piece.tail
            lastVoicedSize = -1
            previous = piece.tail
            previousWords = piece.tailWords
        }
        func consume(_ frame: AudioFrame, voiced: Bool) async throws {
            fed += frame.data.count / 2
            if !active && !voiced {
                pcm.append(frame.data)
                pcm = Data(pcm.suffix(9600))
                return
            }
            if !active {
                active = true
                start = max(0, frame.start - Double(pcm.count) / Double(rate))
                if frame.start - lastSpeechEnd > 3 { context = Data() }
                await speech(frame.start)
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
            let align = profile.wordTimestamps && pcm.count >= rate
            let result = try await decode(align)
            let duration = Double(pcm.count) / Double(rate)
            let vad: ((Double, Double) -> Double)? = detector == nil ? nil : silence
            if align, let piece = Self.wordCut(result, previous: previousWords, duration: duration, silence: vad) {
                await applyCut(piece, kind: piece.sentence ? "sentence" : "word")
            } else if align, pcm.count >= pacing.maxBytes(maxBytes) / 2,
                      let piece = Self.singlePassCut(result, duration: duration, anyWord: false, silence: vad) {
                // Passes keep disagreeing and the window is past half the cap: cut at the last stable comma.
                await applyCut(piece, kind: "comma")
            } else {
                previousWords = align ? result.words.filter { !Self.key($0.word).isEmpty } : []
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
                if let detector {
                    probs.append(contentsOf: detector.takeScores())
                    if probs.count > 1600 { let drop = probs.count - 1300; probs.removeFirst(drop); probsBase += drop }
                }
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
