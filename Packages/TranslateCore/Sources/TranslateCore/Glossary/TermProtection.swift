import Foundation

public struct GlossaryMatch: Equatable, Sendable {
    public let entry: GlossaryEntry
    public let range: Range<Int>
}

public struct GlossaryMatcher: Sendable {
    private struct Surface: Sendable {
        let characters: [Character]
        let entry: GlossaryEntry
    }

    private let surfaces: [Character: [Surface]]
    public var isEmpty: Bool { surfaces.isEmpty }

    public init(entries: [GlossaryEntry]) {
        var index = [Character: [Surface]]()
        for entry in entries {
            for text in entry.surfaces {
                let characters = text.map(Self.fold)
                guard let first = characters.first else { continue }
                index[first, default: []].append(Surface(characters: characters, entry: entry))
            }
        }
        surfaces = index
    }

    public func matches(in text: String) -> [GlossaryMatch] {
        guard !surfaces.isEmpty else { return [] }
        let characters = text.map(Self.fold)
        var found = [GlossaryMatch]()
        for start in characters.indices {
            for surface in surfaces[characters[start]] ?? [] {
                let end = start + surface.characters.count
                guard end <= characters.count, characters[start..<end].elementsEqual(surface.characters),
                      Self.isWholeWord(characters, start..<end)
                else { continue }
                found.append(GlossaryMatch(entry: surface.entry, range: start..<end))
            }
        }
        found.sort {
            $0.range.count != $1.range.count ? $0.range.count > $1.range.count : $0.range.lowerBound < $1.range.lowerBound
        }
        var taken = [GlossaryMatch]()
        for match in found where !taken.contains(where: { $0.range.overlaps(match.range) }) {
            taken.append(match)
        }
        return taken.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func isWholeWord(_ text: [Character], _ range: Range<Int>) -> Bool {
        func latin(_ c: Character) -> Bool { c.isASCII && (c.isLetter || c.isNumber) }
        if range.lowerBound > 0, latin(text[range.lowerBound]), latin(text[range.lowerBound - 1]) { return false }
        if range.upperBound < text.count, latin(text[range.upperBound - 1]), latin(text[range.upperBound]) { return false }
        return true
    }

    static func fold(_ character: Character) -> Character {
        let folded = String(character).folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
        return folded.count == 1 ? folded.first! : character
    }

    static func fold(_ text: String) -> String { String(text.map(fold)) }
}

public struct ProtectedText: Equatable, Sendable {
    public struct Slot: Equatable, Sendable {
        public let placeholder: String
        public let entry: GlossaryEntry
    }

    public let original: String
    public let text: String
    public let slots: [Slot]
    public let guided: [GlossaryEntry]

    public var entries: [GlossaryEntry] { slots.map(\.entry) + guided }
}

public enum TermProtection {
    public enum RestoreError: Error, Equatable {
        case missing([String])
        case unknownPlaceholder
    }

    public static func protect(_ source: String, matches: [GlossaryMatch]) -> ProtectedText {
        let characters = Array(source)
        let canUsePlaceholders = !source.contains("⟦") && !source.contains("⟧")
        var out = ""
        var cursor = 0
        var slots = [ProtectedText.Slot]()
        var guided = [GlossaryEntry]()
        for match in matches {
            guard canUsePlaceholders, match.entry.usesPlaceholder else {
                if !guided.contains(match.entry) { guided.append(match.entry) }
                continue
            }
            let placeholder: String
            if let slot = slots.first(where: { $0.entry == match.entry }) {
                placeholder = slot.placeholder
            } else {
                placeholder = "⟦T\(slots.count + 1)⟧"
                slots.append(ProtectedText.Slot(placeholder: placeholder, entry: match.entry))
            }
            out += String(characters[cursor..<match.range.lowerBound]) + placeholder
            cursor = match.range.upperBound
        }
        out += String(characters[cursor...])
        return ProtectedText(original: source, text: out, slots: slots, guided: guided)
    }

    nonisolated(unsafe) private static let placeholderPattern = #/(?:⟦|\[{1,2}|【)\s*[Tt]\s*(\d+)\s*(?:⟧|\]{1,2}|】)/#

    public static func restore(_ output: String, for protected: ProtectedText) throws -> String {
        var result = ""
        var cursor = output.startIndex
        for match in output.matches(of: placeholderPattern) {
            guard let number = Int(match.output.1), protected.slots.indices.contains(number - 1) else {
                throw RestoreError.unknownPlaceholder
            }
            result += output[cursor..<match.range.lowerBound]
            cursor = match.range.upperBound
            append(protected.slots[number - 1].entry.en, to: &result, next: output[cursor...].first)
        }
        result += output[cursor...]
        guard !result.contains("⟦"), !result.contains("⟧") else { throw RestoreError.unknownPlaceholder }
        let missing = missingTerms(in: result, entries: protected.slots.map(\.entry))
        guard missing.isEmpty else { throw RestoreError.missing(missing.map(\.en)) }
        return result
    }

    private static func append(_ term: String, to result: inout String, next: Character?) {
        if let last = result.last, last.isLetter || last.isNumber || ",;:".contains(last) { result += " " }
        if term.lowercased().hasPrefix("the "), result.lowercased().hasSuffix("the "),
           result.dropLast(4).last.map({ !$0.isLetter }) ?? true {
            result.removeLast(4)
        }
        result += term
        if let next, next.isLetter || next.isNumber { result += " " }
    }

    public static func missingTerms(in text: String, entries: [GlossaryEntry]) -> [GlossaryEntry] {
        entries.filter { text.range(of: $0.en, options: [.caseInsensitive, .diacriticInsensitive]) == nil }
    }

    public static func replaceLeftovers(in text: String, entries: [GlossaryEntry]) -> String {
        let leftovers = GlossaryMatcher(entries: entries).matches(in: text).filter { match in
            match.entry.surfaces.contains { surface in
                surface.count == match.range.count && surface.unicodeScalars.contains { $0.value >= 0x2E80 }
            }
        }
        guard !leftovers.isEmpty else { return text }
        let characters = Array(text)
        var out = ""
        var cursor = 0
        for match in leftovers {
            out += String(characters[cursor..<match.range.lowerBound])
            cursor = match.range.upperBound
            append(match.entry.en, to: &out, next: cursor < characters.count ? characters[cursor] : nil)
        }
        return out + String(characters[cursor...])
    }
}
