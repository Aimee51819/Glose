import Foundation

public struct SpeakerWindow: Equatable, Sendable {
    public let slot: Int
    public let start: Double
    public let end: Double
    public let soloSeconds: Double
    public let continues: Bool
    public var embedding: [Float]?
}

struct TurnSegmenter {
    static let pause = 0.36
    static let maxWindow = 3.2

    private struct Open {
        var start: Int
        var last: Int
        var solo: Int
        var continues: Bool
    }

    private var open = [Int: Open]()
    private var position = 0

    var settledThrough: Double {
        Double(open.values.map(\.start).min() ?? position) * SpeakerTimeline.hop
    }

    mutating func consume(_ mask: UInt8) -> [SpeakerWindow] {
        var closed = [SpeakerWindow]()
        for slot in 0..<8 {
            let active = mask & (1 << slot) != 0
            if active {
                var window = open[slot] ?? Open(start: position, last: position, solo: 0, continues: false)
                window.last = position
                if mask == 1 << slot { window.solo += 1 }
                if Double(position - window.start + 1) * SpeakerTimeline.hop >= Self.maxWindow {
                    closed.append(finish(slot, window))
                    open[slot] = nil
                    resumeAt[slot] = position + 1
                } else {
                    if open[slot] == nil, resumeAt[slot] == position { window.continues = true }
                    open[slot] = window
                }
            } else if let window = open[slot], Double(position - window.last) * SpeakerTimeline.hop >= Self.pause {
                closed.append(finish(slot, window))
                open[slot] = nil
            }
        }
        position += 1
        return closed
    }

    private var resumeAt = [Int: Int]()

    mutating func finish() -> [SpeakerWindow] {
        defer { open = [:] }
        return open.sorted { $0.key < $1.key }.map { finish($0.key, $0.value) }
    }

    private func finish(_ slot: Int, _ window: Open) -> SpeakerWindow {
        SpeakerWindow(slot: slot, start: Double(window.start) * SpeakerTimeline.hop,
                      end: Double(window.last + 1) * SpeakerTimeline.hop,
                      soloSeconds: Double(window.solo) * SpeakerTimeline.hop, continues: window.continues)
    }
}

struct ActivityBinarizer {
    static let onset: Float = 0.5
    static let offset: Float = 0.35
    private var carry = [Float]()
    private var previous: UInt8 = 0

    mutating func consume(_ probabilities: [Float], slots: Int) -> [UInt8] {
        carry += probabilities
        let perHop = 4 * slots
        var masks = [UInt8]()
        var cursor = 0
        while carry.count - cursor >= perHop {
            var mask: UInt8 = 0
            for slot in 0..<min(8, slots) {
                var sum: Float = 0
                for frame in 0..<4 { sum += carry[cursor + frame * slots + slot] }
                let was = previous & (1 << slot) != 0
                if sum / 4 >= (was ? Self.offset : Self.onset) { mask |= 1 << slot }
            }
            masks.append(mask)
            previous = mask
            cursor += perHop
        }
        carry.removeFirst(cursor)
        return masks
    }
}

struct TimedToken: Equatable, Sendable {
    var text: String
    var start: Double
    var end: Double
}

struct SpeakerPiece: Equatable, Sendable {
    var text: String
    var start: Double
    var end: Double
    var tag: SpeakerTag
}

struct SpeakerTimeline: Sendable {
    static let hop = 0.04

    private struct Span: Sendable {
        let start: Double
        let end: Double
        var speaker: String?
    }

    private var masks = [UInt8]()
    private var spans = [Int: [Span]]()
    private(set) var settledThrough = 0.0
    var processedThrough: Double { Double(masks.count) * Self.hop }

    mutating func append(masks new: [UInt8], settledThrough: Double) {
        masks += new
        self.settledThrough = max(self.settledThrough, settledThrough)
    }

    mutating func append(_ window: SpeakerWindow, speaker: String?) {
        spans[window.slot, default: []].append(Span(start: window.start, end: window.end, speaker: speaker))
    }

    mutating func replaceSpeaker(_ old: String, with new: String?) {
        for slot in spans.keys {
            for i in spans[slot]!.indices where spans[slot]![i].speaker == old { spans[slot]![i].speaker = new }
        }
    }

    func covers(_ end: Double) -> Bool {
        (!masks.isEmpty && settledThrough >= end - 0.1) || processedThrough >= end + TurnSegmenter.maxWindow + 1
    }

    var latestSpeaker: String? {
        guard let mask = masks.last(where: { $0 != 0 }), mask.nonzeroBitCount == 1 else { return nil }
        return spans[mask.trailingZeroBitCount]?.last?.speaker
    }

    private func hops(_ start: Double, _ end: Double) -> Range<Int> {
        let lower = min(masks.count, max(0, Int((start / Self.hop).rounded(.down))))
        let upper = min(masks.count, max(lower, Int((end / Self.hop).rounded(.up))))
        return lower..<upper
    }

    func speechTime(fraction: Double, start: Double, end: Double) -> Double {
        let active = hops(start, end).filter { masks[$0] != 0 }
        guard !active.isEmpty else { return start + (end - start) * fraction }
        let position = min(max(0, fraction), 1) * Double(active.count)
        let index = min(active.count - 1, Int(position))
        return (Double(active[index]) + position - Double(index)) * Self.hop
    }

    private enum Label: Equatable {
        case silent
        case overlap
        case voice(String?)
    }

    private func speaker(slot: Int, at time: Double) -> String? {
        spans[slot]?.last { time >= $0.start - Self.hop && time <= $0.end + Self.hop }?.speaker
    }

    private func tally(_ start: Double, _ end: Double) -> (solo: [String?: Int], overlap: Int) {
        var solo = [String?: Int]()
        var overlap = 0
        for hop in hops(start, end) where masks[hop] != 0 {
            let mask = masks[hop]
            let time = (Double(hop) + 0.5) * Self.hop
            let people = Set((0..<8).filter { mask & (1 << $0) != 0 }.map { speaker(slot: $0, at: time) })
            if mask.nonzeroBitCount == 1 || (people.count == 1 && people.first! != nil) {
                solo[people.first!, default: 0] += 1
            } else {
                overlap += 1
            }
        }
        return (solo, overlap)
    }

    private func label(_ start: Double, _ end: Double, after previous: Label? = nil) -> Label {
        let (solo, overlap) = tally(start, end)
        func rank(_ item: (key: String?, value: Int)) -> (Int, Int, String) {
            (item.value, previous == .voice(item.key) ? 1 : 0, item.key ?? "")
        }
        guard let best = solo.max(by: { rank($0) < rank($1) }) else { return overlap > 0 ? .overlap : .silent }
        return overlap > best.value ? .overlap : .voice(best.key)
    }

    func split(_ tokens: [TimedToken], exact: Bool) -> [SpeakerPiece] {
        guard let first = tokens.first, let last = tokens.last else { return [] }
        var labels = [Label]()
        for token in tokens {
            labels.append(label(token.start, max(token.end, token.start + Self.hop), after: labels.last { $0 != .silent }))
        }
        if !labels.contains(where: { $0 != .silent }) {
            labels = labels.map { _ in label(first.start - 0.4, last.end + 0.4) }
        }
        var current = labels.first { $0 != .silent } ?? .voice(nil)
        for i in labels.indices {
            if labels[i] == .silent { labels[i] = current } else { current = labels[i] }
        }

        struct Run { var label: Label; var range: Range<Int> }
        func runs() -> [Run] {
            var out = [Run]()
            for i in labels.indices {
                if out.last?.label == labels[i] { out[out.count - 1].range = out.last!.range.lowerBound..<(i + 1) }
                else { out.append(Run(label: labels[i], range: i..<(i + 1))) }
            }
            return out
        }
        func duration(_ run: Run) -> Double { tokens[run.range.upperBound - 1].end - tokens[run.range.lowerBound].start }

        while true {
            let all = runs()
            let candidates = all.indices.filter { duration(all[$0]) < (all[$0].label == .overlap ? 0.8 : (exact ? 0.3 : 0.6)) }
            guard all.count > 1, let i = candidates.min(by: { duration(all[$0]) < duration(all[$1]) }) else { break }
            let neighbor = i == 0 ? 1 : (i == all.count - 1 ? i - 1
                : (duration(all[i - 1]) >= duration(all[i + 1]) ? i - 1 : i + 1))
            for t in all[i].range { labels[t] = all[neighbor].label }
        }

        var boundaries = runs().map(\.range.lowerBound).dropFirst().map { $0 }
        let reach = exact ? 2 : 5
        for i in boundaries.indices {
            let low = i == 0 ? 1 : boundaries[i - 1] + 1
            let high = i == boundaries.count - 1 ? tokens.count - 1 : boundaries[i + 1] - 1
            let options = (boundaries[i] - reach...boundaries[i] + reach).filter {
                $0 >= low && $0 <= high && Self.endsClause(tokens[$0 - 1].text)
            }
            if let best = options.min(by: { abs($0 - boundaries[i]) < abs($1 - boundaries[i]) }) { boundaries[i] = best }
        }

        let finalLabels = runs().map(\.label)
        let edges = [0] + boundaries + [tokens.count]
        return finalLabels.indices.map { i in
            let part = tokens[edges[i]..<edges[i + 1]]
            let start = part.first!.start, end = part.last!.end
            return SpeakerPiece(text: part.map(\.text).joined(), start: start, end: end, tag: tag(finalLabels[i], start, end))
        }
    }

    private func tag(_ label: Label, _ start: Double, _ end: Double) -> SpeakerTag {
        guard case .voice(let id) = label, let id else { return SpeakerTag(id: nil, overlapping: label == .overlap) }
        let (solo, overlap) = tally(start, end)
        let total = solo.values.reduce(0, +) + overlap
        if total > 0, Double(solo[id] ?? 0) / Double(total) < 0.55 {
            return SpeakerTag(id: nil, overlapping: overlap * 3 > total)
        }
        return SpeakerTag(id: id)
    }

    private static func endsClause(_ text: String) -> Bool {
        text.clean.last.map { "，。！？；：、,.!?;:…”」".contains($0) } ?? false
    }
}
