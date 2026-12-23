import Foundation

public enum NonStreamingASR {
    public static let defaultSeconds = 20
    static let segmentRange = 5...30
    static func clampedSeconds(_ value: Int) -> Int {
        min(segmentRange.upperBound, max(segmentRange.lowerBound, value))
    }

    public struct Profile: Sendable {
        public let firstMS: Int
        public let intervalMS: Int
        public let cooldownMS: Int
        public let wordTimestamps: Bool
        public var useVAD = false
        public var segmentSeconds = NonStreamingASR.defaultSeconds
        public var adaptive = false
        public var forceWhenCritical = false

        public init(firstMS: Int, intervalMS: Int, cooldownMS: Int, wordTimestamps: Bool,
                    useVAD: Bool = false, segmentSeconds: Int = NonStreamingASR.defaultSeconds,
                    adaptive: Bool = false, forceWhenCritical: Bool = false) {
            self.firstMS = firstMS; self.intervalMS = intervalMS; self.cooldownMS = cooldownMS
            self.wordTimestamps = wordTimestamps; self.useVAD = useVAD; self.segmentSeconds = segmentSeconds
            self.adaptive = adaptive; self.forceWhenCritical = forceWhenCritical
        }
    }

    public static func transcribeFile(_ frames: AsyncStream<AudioFrame>, emit: @escaping TranscriptEmit,
                               commit: @escaping Commit, infer: Infer) async throws {
        var pcm = Data(), quiet = 0, start = 0.0, active = false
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
        public var truncated = false

        public init(text: String, words: [Word] = [], truncated: Bool = false) {
            self.text = text; self.words = words; self.truncated = truncated
        }

        enum CodingKeys: String, CodingKey { case text, words }
    }
    public typealias Infer = (Data, Bool) async throws -> Result
    public typealias Commit = @Sendable (Double, Bool) async -> Void
    public typealias Notice = @Sendable (String) async -> Void
    public typealias Activity = @Sendable (Double) async -> Void
    static let rate = 32000

    static func complete(_ text: String) -> Bool {
        guard TranslationSentenceStitcher.isCompleteSentence(text) else { return false }
        let tokens = text.lowercased().split(whereSeparator: { $0.isWhitespace })
        guard let last = tokens.last else { return false }
        if last.hasSuffix(".") {
            if ["etc.", "ex.", "janv.", "févr.", "avr.", "juil.", "sept.", "oct.", "nov.", "déc.",
                "mlle.", "p.", "pp.", "vol.", "a.m.", "p.m.", "u.s.", "u.k."].contains(last) { return false }
            if last.count == 2, last.first?.isASCII == true, last.first?.isLetter == true { return false }
            if tokens.count > 1 && ["the.", "a.", "and.", "or.", "but.", "to.", "of.", "for.", "with.",
                "le.", "la.", "les.", "de.", "du.", "des.", "et.", "ou.", "que.", "pour.", "avec.", "mais."].contains(last) { return false }
        }
        return true
    }

    static func quietestCut(_ pcm: Data) -> Int {
        let sampleCount = pcm.count / 2
        let window = 3200, hop = 320
        let end = sampleCount - 4800
        let begin = max(0, end - 64000)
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

    static let minSentenceGap = 0.9
    static let minWordGap = 0.0
    static let unstableTail = 0.6
    static let contextSeconds = 4

    static func key(_ value: String) -> [Character] { Array(value.lowercased().filter { $0.isLetter || $0.isNumber }) }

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

    static func pieceEnd(_ text: String, _ located: Located, letters end: Int) -> String.Index {
        guard end > 0 else { return text.startIndex }
        var i = text.index(after: located.letters[end - 1])
        while i < text.endIndex, !text[i].isLetter, !text[i].isNumber, !text[i].isWhitespace { i = text.index(after: i) }
        return i
    }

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
        let bytes: Int
        let sentence: Bool
        let tailWords: [Result.Word]
    }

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
            guard word.end >= 0.6, word.end <= duration - unstableTail, next.start < duration - 0.32,
                  next.start >= word.end - 0.02, located.spans[k].lowerBound == located.spans[k - 1].upperBound
            else { continue }
            let vad = silence?(max(0, word.end - 0.3), min(duration, next.start + 0.3))
            let gap = max(0, next.start - word.end, vad ?? 0)
            guard gap >= minWordGap else { continue }
            let end = pieceEnd(result.text, located, letters: located.spans[k - 1].upperBound)
            let head = String(result.text[..<end]).clean
            guard key(head).count >= 2 else { continue }
            let boundary = max(word.end, (word.end + next.start) / 2)
            let isSentence = complete(head)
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

    static let clauseMarks: Set<Character> = [",", "，", "、", ";", "；", ":", "："]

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
        var context = Data()
        let contextBytes = min(contextSeconds * rate, contextLimit)
        var previousWords: [Result.Word] = []
        var lastSpeechEnd = -Double.infinity
        var fed = 0
        var probs: [Float] = [], probsBase = 0
        func origin() -> Int { fed - pcm.count / 2 }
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
            if !complete(lastText), complete(previous), words(previous) == words(lastText) { lastText = previous }
            await emit(lastText, start, true)
            await commit(max(start, end - Double(quiet) / Double(rate)), false)
            context = profile.wordTimestamps ? Data((context + pcm.prefix(max(0, pcm.count - quiet) & ~1)).suffix(contextBytes)) : Data()
            lastSpeechEnd = max(start, end - Double(quiet) / Double(rate))
            previousWords = []
            pcm.removeAll(keepingCapacity: true)
            quiet = 0; active = false; pause = .listening
            previous = ""; lastText = ""; lastVoicedSize = -1; next = first
        }
        func finishAtQuietestPoint() async throws {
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
            context = profile.wordTimestamps ? Data((context + pcm).suffix(contextBytes)) : Data()
            previousWords = []
            pcm = tail
            start = cutTime
            quiet = 0; pause = .listening
            previous = ""; lastText = ""; lastVoicedSize = -1
            next = min(first, pcm.count + step)
        }
        func applyCut(_ piece: WordCut, kind: String) async {
            let headStart = start
            let seconds = Double(piece.bytes) / Double(rate)
            start += seconds
            let tailStart = start
            #if DEBUG
            print(String(format: "NONSTREAMING_CUT %@ at %.2fs: %@", kind, seconds, piece.head))
            #endif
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
                pause = detector != nil && words(lastText) != words(previous) ? .needsConfirmation : .stable
                if lastText != previous { await emit(lastText, start, false) }
                previous = lastText
            }
            if quiet >= 25600 && pause == .needsConfirmation {
                _ = try await decode()
                pause = words(lastText) == words(previous) ? .stable : .revised
                if lastText != previous { await emit(lastText, start, false) }
                previous = lastText
            }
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
                await applyCut(piece, kind: "comma")
            } else {
                previousWords = align ? result.words.filter { !Self.key($0.word).isEmpty } : []
            }
            if lastText != previous { await emit(lastText, start, false) }
            previous = lastText
            next = pcm.count + pacing.step(step)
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
