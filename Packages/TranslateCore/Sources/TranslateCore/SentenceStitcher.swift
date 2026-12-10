import Foundation
import NaturalLanguage

/// Stitches mid-sentence local ASR chunks into complete sentences before feeding local translators
/// (Apple Translate / Hy-MT3 1.8B), and splits multi-sentence streaming partials live so local
/// translators always receive exactly one sentence at a time with ultra-low latency.
public struct TranslationSentenceStitcher: Sendable {
    public static let defaultMinSegmentChars = 20
    public static let defaultSoftClauseLimit = 100

    private static let terminators: Set<Character> = [".", "!", "?", "。", "！", "？"]
    private static let clauseBreakers: Set<Character> = [",", "，", ";", "；"]
    private static let closingWrappers: Set<Character> = ["\"", "'", "”", "’", ")", "）", "]", "】", "»", "」", "』"]

    public let softClauseLimit: Int
    private var hardMaxOpenChars: Int { softClauseLimit * 2 }

    public init(softClauseLimit: Int = defaultSoftClauseLimit) {
        self.softClauseLimit = max(80, softClauseLimit)
    }

    /// Common English & French abbreviations that end with `.` but do not terminate a sentence.
    private static let nonTerminalAbbreviations: Set<String> = [
        // English
        "mr.", "mrs.", "ms.", "dr.", "prof.", "sr.", "jr.", "st.", "vs.",
        "e.g.", "i.e.", "fig.", "no.", "dept.", "inc.", "ltd.", "corp.", "approx.",
        // French
        "m.", "mme.", "mmes.", "mlle.", "mlles.", "mm.", "me.", "av.", "bd.",
        "cf.", "env.", "p.ex.", "c.-à-d.", "n°.",
    ]

    /// Incomplete sentence tail carried over from previously finalized ASR chunks.
    public private(set) var openText = ""
    public private(set) var openTime: Double?

    /// Tracks sentences already finalized during an active streaming (`partial == true`) ASR utterance.
    private var inPartialUtterance = false
    private var committedPartialCount = 0
    private var committedPartialChars = 0
    private var currentPartialTail = ""
    private var currentPartialTime: Double?
    private var lastEmittedTime: Double = 0

    public var hasOpenSentence: Bool { !inPartialUtterance && !openText.isEmpty }
    public var pendingUntranslatedText: String {
        (inPartialUtterance ? currentPartialTail : openText).clean
    }

    public mutating func reset() {
        resetOpenCarry()
        resetPartialState()
        lastEmittedTime = 0
    }

    private mutating func resetOpenCarry() {
        openText = ""
        openTime = nil
    }

    private mutating func resetPartialState() {
        inPartialUtterance = false
        committedPartialCount = 0
        committedPartialChars = 0
        currentPartialTail = ""
        currentPartialTime = nil
    }

    private mutating func commitTime(preferred: Double) -> Double {
        let t = (lastEmittedTime == 0 || preferred > lastEmittedTime) ? preferred : lastEmittedTime + 0.001
        lastEmittedTime = t
        return t
    }

    private func previewTime(preferred: Double) -> Double {
        (lastEmittedTime == 0 || preferred > lastEmittedTime) ? preferred : lastEmittedTime + 0.001
    }

    private static func isCJKCharacter(_ ch: Character) -> Bool {
        ch.unicodeScalars.allSatisfy {
            (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value)
                || (0x3000...0x303F).contains($0.value) || (0xFF00...0xFFEF).contains($0.value)
        }
    }

    private static func sliceTail(_ text: String, afterApproximateChars chars: Int) -> String {
        guard chars > 0 else { return text.clean }
        if chars >= text.count { return "" }
        var idx = text.index(text.startIndex, offsetBy: chars)
        let startedMidWord = idx > text.startIndex && !text[text.index(before: idx)].isWhitespace
        if startedMidWord {
            while idx < text.endIndex, !text[idx].isWhitespace, !isCJKCharacter(text[idx]) {
                idx = text.index(after: idx)
            }
        }
        return String(text[idx...]).clean
    }

    public static func join(_ lhs: String, _ rhs: String) -> String {
        let a = lhs.clean, b = rhs.clean
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        if let last = a.last, let first = b.first {
            let firstIsCJK = isCJKCharacter(first)
            let lastIsCJK = isCJKCharacter(last)
            let firstAttachesDirectly = ",.;:)]}»\"'’”".contains(first)
            let lastNeedsSpace = last.isLetter || last.isNumber || ",.;:!?)]}»\"'’”".contains(last)
            if !firstIsCJK && !lastIsCJK && lastNeedsSpace && !firstAttachesDirectly {
                return a + " " + b
            }
            if lastIsCJK && !firstIsCJK && (first.isLetter || first.isNumber) {
                return a + " " + b
            }
        }
        return a + b
    }

    private static func stripTrailingWrappers(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = s.last, closingWrappers.contains(last) {
            s.removeLast()
        }
        return s
    }

    private static func lastWordLowercased(_ text: String) -> String {
        let core = stripTrailingWrappers(text)
        guard let token = core.split(whereSeparator: { $0.isWhitespace }).last else { return "" }
        return token.trimmingCharacters(in: CharacterSet(charactersIn: "\"'([«“‘")).lowercased()
    }

    private static func endsWithEllipsis(_ text: String) -> Bool {
        let core = stripTrailingWrappers(text)
        return core.hasSuffix("...") || core.hasSuffix("……") || core.hasSuffix("…")
    }

    public static func isCompleteSentence(_ text: String) -> Bool {
        let core = stripTrailingWrappers(text)
        guard let last = core.last, terminators.contains(last) else { return false }
        if endsWithEllipsis(core) { return false }
        let word = lastWordLowercased(core)
        if nonTerminalAbbreviations.contains(word) { return false }
        return true
    }

    private static func isClauseBreaker(in text: String, at index: String.Index) -> Bool {
        let ch = text[index]
        guard clauseBreakers.contains(ch) else { return false }
        // Do not split inside decimal/grouped numbers like "12,9%" or "1,000".
        if ch == ",", index > text.startIndex {
            let prev = text[text.index(before: index)]
            let nextIdx = text.index(after: index)
            if nextIdx < text.endIndex, prev.isNumber, text[nextIdx].isNumber {
                return false
            }
        }
        return true
    }

    public static func splitLongClause(
        _ text: String,
        softLimit: Int = defaultSoftClauseLimit,
        minSegmentChars: Int = defaultMinSegmentChars
    ) -> [String] {
        let limit = max(minSegmentChars + 1, softLimit)
        var remaining = text.clean
        guard remaining.count >= limit else { return remaining.isEmpty ? [] : [remaining] }

        var parts = [String]()
        while remaining.count >= limit {
            let windowEnd = remaining.index(remaining.startIndex, offsetBy: limit)
            let minStart = remaining.index(remaining.startIndex, offsetBy: min(minSegmentChars, remaining.count))

            var splitIdx: String.Index?
            var cursor = windowEnd
            while cursor > minStart {
                cursor = remaining.index(before: cursor)
                if isClauseBreaker(in: remaining, at: cursor) {
                    splitIdx = cursor
                    break
                }
            }
            if splitIdx == nil {
                var forward = windowEnd
                while forward < remaining.endIndex {
                    if isClauseBreaker(in: remaining, at: forward) {
                        splitIdx = forward
                        break
                    }
                    forward = remaining.index(after: forward)
                }
            }

            guard let cut = splitIdx else { break }
            let afterCut = remaining.index(after: cut)
            let head = String(remaining[..<afterCut]).clean
            let tail = String(remaining[afterCut...]).clean
            if head.isEmpty || tail.isEmpty { break }
            parts.append(head)
            remaining = tail
        }
        if !remaining.isEmpty { parts.append(remaining) }
        return parts
    }

    public static func splitSentences(
        _ text: String,
        minSegmentChars: Int = defaultMinSegmentChars,
        softClauseLimit: Int = defaultSoftClauseLimit
    ) -> [String] {
        let trimmed = text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .clean
        guard !trimmed.isEmpty else { return [] }

        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = trimmed
        var raw = [String]()
        tokenizer.enumerateTokens(in: trimmed.startIndex..<trimmed.endIndex) { range, _ in
            let part = String(trimmed[range]).clean
            if !part.isEmpty { raw.append(part) }
            return true
        }
        if raw.isEmpty { return splitLongClause(trimmed, softLimit: softClauseLimit, minSegmentChars: minSegmentChars) }

        var merged = [String]()
        for seg in raw {
            guard let prev = merged.last else {
                merged.append(seg)
                continue
            }
            let prevWord = lastWordLowercased(prev)
            let startsLower = seg.first?.isLowercase == true
            let isNonTerminalEtc = (prevWord == "etc." && startsLower)
            let isTooShort = prev.count < minSegmentChars
            if !isCompleteSentence(prev) || isNonTerminalEtc || isTooShort {
                merged[merged.count - 1] = join(prev, seg)
            } else {
                merged.append(seg)
            }
        }
        var result = [String]()
        for seg in merged {
            if seg.count >= softClauseLimit {
                result.append(contentsOf: splitLongClause(seg, softLimit: softClauseLimit, minSegmentChars: minSegmentChars))
            } else {
                result.append(seg)
            }
        }
        return result
    }

    public mutating func ingest(_ line: Line) -> [Line] {
        let incoming = line.text.clean
        guard !incoming.isEmpty else { return [] }

        if line.partial {
            inPartialUtterance = true
            let combined = openText.isEmpty ? incoming : Self.join(openText, incoming)
            let segments = Self.splitSentences(combined, softClauseLimit: softClauseLimit)
            guard !segments.isEmpty else { return [] }

            var output = [Line]()
            if segments.count > committedPartialCount {
                let trailingNonSpace = segments.last!.filter { !$0.isWhitespace }.count
                let commitLimit = trailingNonSpace >= 2
                    ? segments.count - 1
                    : max(committedPartialCount, segments.count - 2)
                if commitLimit > committedPartialCount {
                    for idx in committedPartialCount..<commitLimit {
                        let seg = segments[idx]
                        let pref = (idx == 0 ? (openTime ?? line.time) : line.time)
                        let t = commitTime(preferred: pref)
                        output.append(Line(time: t, text: seg, partial: false))
                        committedPartialChars += seg.count
                    }
                    committedPartialCount = commitLimit
                }
                let remaining = segments[committedPartialCount...].reduce("") { Self.join($0, $1) }
                if !remaining.isEmpty {
                    let pref = (committedPartialCount == 0 ? (openTime ?? line.time) : line.time)
                    currentPartialTail = remaining
                    currentPartialTime = pref
                    let t = previewTime(preferred: pref)
                    output.append(Line(time: t, text: remaining, partial: true))
                }
            } else {
                let tail = Self.sliceTail(combined, afterApproximateChars: committedPartialChars)
                if !tail.isEmpty {
                    currentPartialTail = tail
                    currentPartialTime = line.time
                    let t = previewTime(preferred: line.time)
                    output.append(Line(time: t, text: tail, partial: true))
                }
            }
            return output
        }

        let prevCommittedCount = committedPartialCount
        let prevCommittedChars = committedPartialChars
        let prevOpenTime = openTime
        resetPartialState()

        let combined = openText.isEmpty ? incoming : Self.join(openText, incoming)
        let segments = Self.splitSentences(combined, softClauseLimit: softClauseLimit)
        guard !segments.isEmpty else {
            resetOpenCarry()
            return []
        }

        let remaining: [String]
        if segments.count > prevCommittedCount {
            remaining = Array(segments[prevCommittedCount...])
        } else {
            let tail = Self.sliceTail(combined, afterApproximateChars: prevCommittedChars)
            remaining = tail.isEmpty ? [] : Self.splitSentences(tail, softClauseLimit: softClauseLimit)
        }
        guard !remaining.isEmpty else {
            resetOpenCarry()
            return []
        }

        var output = [Line]()
        for (offset, seg) in remaining.dropLast().enumerated() {
            let isFirstOverall = (prevCommittedCount == 0 && offset == 0)
            let pref = isFirstOverall ? (prevOpenTime ?? line.time) : line.time
            let t = commitTime(preferred: pref)
            output.append(Line(time: t, text: seg, partial: false))
        }
        if let last = remaining.last {
            let isFirstOverall = (prevCommittedCount == 0 && remaining.count == 1)
            let pref = isFirstOverall ? (prevOpenTime ?? line.time) : line.time
            let endsAtClauseBreaker = last.last.map { Self.clauseBreakers.contains($0) } == true
            if Self.isCompleteSentence(last)
                || (endsAtClauseBreaker && last.count >= softClauseLimit)
                || last.count >= hardMaxOpenChars
            {
                let t = commitTime(preferred: pref)
                output.append(Line(time: t, text: last, partial: false))
                resetOpenCarry()
            } else {
                openText = last
                openTime = previewTime(preferred: pref)
                output.append(Line(time: openTime ?? line.time, text: last, partial: true))
            }
        }
        return output
    }

    public mutating func flush() -> Line? {
        if inPartialUtterance {
            let tail = currentPartialTail.clean
            let pref = currentPartialTime ?? openTime ?? 0
            resetOpenCarry()
            resetPartialState()
            guard !tail.isEmpty else { return nil }
            let t = commitTime(preferred: pref)
            return Line(time: t, text: tail, partial: false)
        }
        guard !openText.isEmpty else { return nil }
        let text = openText
        let pref = openTime ?? 0
        resetOpenCarry()
        let t = commitTime(preferred: pref)
        return Line(time: t, text: text, partial: false)
    }
}

/// Formats pending untranslated live speech shown in soft muted text inside the translation pane:
/// - When Original is hidden (`showFull == true`): shows the entire pending untranslated buffer.
/// - When Original is visible (`showFull == false`): shows only the latest 3 words followed by `...`
///   (or the latest ~6 CJK characters + `...` for spaceless scripts) to save vertical space.
public enum TranslationPreviewFormatter {
    public static func formatPending(_ text: String, showFull: Bool) -> String {
        let trimmed = text.clean
        guard !trimmed.isEmpty else { return "" }
        if showFull { return trimmed }

        let words = trimmed.split(whereSeparator: { $0.isWhitespace })
        if words.count > 1 {
            let tail = words.suffix(3).joined(separator: " ")
            return tail + "..."
        }
        // Single token (e.g., Chinese / Japanese / Korean without spaces, or 1 word)
        if trimmed.count > 6 {
            return String(trimmed.suffix(6)) + "..."
        }
        return trimmed + "..."
    }
}
