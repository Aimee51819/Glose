import Foundation

public struct TimedWord: Equatable, Sendable {
    public let text: String
    public let start: Double
    public let end: Double
    public init(text: String, start: Double, end: Double) {
        self.text = text
        self.start = start
        self.end = end
    }
}

public typealias TranscriptTiming = @Sendable (_ words: [TimedWord], _ start: Double, _ end: Double) async -> Void

struct TimedLine: Sendable {
    fileprivate enum Time: Sendable {
        case exact(Double, Double)
        case fraction(Double, Double, of: ClosedRange<Double>)
    }

    fileprivate let tokens: [(text: String, time: Time)]
    let start: Double
    let end: Double
    let exact: Bool

    func resolved(on timeline: SpeakerTimeline) -> [TimedToken] {
        tokens.map { token in
            switch token.time {
            case .exact(let start, let end):
                return TimedToken(text: token.text, start: start, end: end)
            case .fraction(let from, let to, let span):
                return TimedToken(
                    text: token.text,
                    start: timeline.speechTime(fraction: from, start: span.lowerBound, end: span.upperBound),
                    end: timeline.speechTime(fraction: to, start: span.lowerBound, end: span.upperBound)
                )
            }
        }
    }
}

struct TranscriptAligner {
    private struct Letter {
        let character: Character
        let time: TimedLine.Time
    }

    private var letters = [Letter]()
    private var lastEnd = 0.0

    mutating func add(text: String, start: Double, end: Double, words: [TimedWord] = []) {
        let end = max(end, start + 0.05)
        if words.isEmpty {
            let characters = Self.letters(text)
            let span = start...end
            for (i, c) in characters.enumerated() {
                let n = Double(characters.count)
                letters.append(Letter(character: c, time: .fraction(Double(i) / n, Double(i + 1) / n, of: span)))
            }
        } else {
            for word in words {
                let characters = Self.letters(word.text)
                let step = (word.end - word.start) / Double(max(1, characters.count))
                for (i, c) in characters.enumerated() {
                    letters.append(Letter(character: c, time: .exact(word.start + step * Double(i), word.start + step * Double(i + 1))))
                }
            }
        }
        lastEnd = max(lastEnd, end)
    }

    mutating func align(_ line: Line, fallbackEnd: Double) -> TimedLine {
        let texts = Self.tokenize(line.text)
        var cursor = 0
        var matched = 0
        var wanted = 0
        var times = [TimedLine.Time?]()
        for text in texts {
            var first: TimedLine.Time?
            var last: TimedLine.Time?
            for character in Self.letters(text) {
                wanted += 1
                guard let hit = letters[cursor...].prefix(12).firstIndex(where: { $0.character == character }) else { continue }
                matched += 1
                first = first ?? letters[hit].time
                last = letters[hit].time
                cursor = hit + 1
            }
            times.append(Self.span(first, last))
        }

        guard wanted > 0, Double(matched) >= Double(wanted) * 0.6 else {
            letters.removeAll()
            let end = max(line.time + 0.05, min(lastEnd > line.time ? lastEnd : fallbackEnd, fallbackEnd))
            let n = Double(max(1, texts.count))
            let tokens = texts.enumerated().map { i, text in
                (text: text, time: TimedLine.Time.fraction(Double(i) / n, Double(i + 1) / n, of: line.time...end))
            }
            return TimedLine(tokens: tokens, start: line.time, end: end, exact: false)
        }

        letters.removeFirst(cursor)
        var previous = times.compactMap { $0 }.first!
        var exact = true
        let tokens = zip(texts, times).map { text, time in
            previous = time ?? previous
            if case .fraction = previous { exact = false }
            return (text: text, time: previous)
        }
        let bounds = tokens.map { Self.bounds($0.time) }
        return TimedLine(tokens: tokens, start: bounds.map(\.0).min()!, end: bounds.map(\.1).max()!, exact: exact)
    }

    private static func span(_ a: TimedLine.Time?, _ b: TimedLine.Time?) -> TimedLine.Time? {
        guard let a, let b else { return nil }
        switch (a, b) {
        case (.exact(let start, _), .exact(_, let end)):
            return .exact(start, max(start, end))
        case (.fraction(let from, _, let one), .fraction(_, let to, let two)) where one == two:
            return .fraction(from, max(from, to), of: one)
        default:
            return a
        }
    }

    private static func bounds(_ time: TimedLine.Time) -> (Double, Double) {
        switch time {
        case .exact(let start, let end): return (start, end)
        case .fraction(_, _, let span): return (span.lowerBound, span.upperBound)
        }
    }

    static func letters(_ text: String) -> [Character] {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func tokenize(_ text: String) -> [String] {
        var tokens = [String]()
        var inWord = false
        for character in text {
            let cjk = character.unicodeScalars.first.map { (0x2E80...0x9FFF).contains($0.value) || $0.value >= 0x20000 } ?? false
            let isWord = character.isLetter || character.isNumber
            if isWord, cjk || !inWord {
                if tokens.count == 1, letters(tokens[0]).isEmpty { tokens[0].append(character) }
                else { tokens.append(String(character)) }
                inWord = !cjk
            } else if tokens.isEmpty {
                tokens.append(String(character))
            } else {
                tokens[tokens.count - 1].append(character)
                if !isWord, character != "'", character != "’", character != "-" { inWord = false }
            }
        }
        return tokens
    }
}
