import Foundation

public struct GlossaryEntry: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id = UUID()
    public var zh: String
    public var en: String
    public var aliases: [String]
    public var type: String?

    public init(id: UUID = UUID(), zh: String, en: String, aliases: [String] = [], type: String? = nil) {
        self.id = id
        self.zh = zh
        self.en = en
        self.aliases = aliases
        self.type = type
    }

    private enum CodingKeys: String, CodingKey { case zh, en, aliases, type }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        zh = try c.decode(String.self, forKey: .zh)
        en = try c.decode(String.self, forKey: .en)
        aliases = try c.decodeIfPresent([String].self, forKey: .aliases) ?? []
        type = try c.decodeIfPresent(String.self, forKey: .type)
    }

    public var surfaces: [String] { [zh] + aliases }

    public var usesPlaceholder: Bool {
        !["phrase", "expression", "verb", "adjective"].contains((type ?? "").lowercased())
    }

    public static func == (a: GlossaryEntry, b: GlossaryEntry) -> Bool {
        a.zh == b.zh && a.en == b.en && a.aliases == b.aliases && a.type == b.type
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(zh)
        hasher.combine(en)
    }
}

public struct GlossaryProfile: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var entries: [GlossaryEntry]

    public init(id: UUID = UUID(), name: String, entries: [GlossaryEntry] = []) {
        self.id = id
        self.name = name
        self.entries = entries
    }
}

public struct GlossaryIssue: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        case missingField
        case duplicate
        case conflictingTerm
        case singleCharacter
        case reservedCharacters
    }

    public let kind: Kind
    public let position: Int
    public let term: String
    public var id: String { "\(position)-\(kind)-\(term)" }

    public func message(in lang: AppLanguage) -> String {
        let n = String(position)
        switch kind {
        case .missingField:
            return trf("第 {0} 条缺少中文或英文，已跳过。", en: "Entry {0} has no Chinese or no English text. Skipped.", n, in: lang)
        case .duplicate:
            return trf("第 {0} 条「{1}」重复，已跳过。", en: "Entry {0} (“{1}”) is a duplicate. Skipped.", n, term, in: lang)
        case .conflictingTerm:
            return trf("第 {0} 条的「{1}」已对应另一个译名，保留先出现的。", en: "“{1}” in entry {0} already has another translation. The first one is kept.", n, term, in: lang)
        case .singleCharacter:
            return trf("第 {0} 条「{1}」只有一个字，可能误匹配其他词。", en: "“{1}” in entry {0} is a single character and may match inside other words.", n, term, in: lang)
        case .reservedCharacters:
            return trf("第 {0} 条「{1}」含有保留符号 ⟦ ⟧，已跳过。", en: "Entry {0} (“{1}”) contains the reserved symbols ⟦ ⟧. Skipped.", n, term, in: lang)
        }
    }
}

public enum GlossaryCodec {
    public static let maxBytes = 2_000_000

    public static func parse(_ data: Data) throws -> (entries: [GlossaryEntry], issues: [GlossaryIssue]) {
        guard data.count <= maxBytes else {
            throw Failure(tr("词汇表文件过大（上限 2 MB）。", en: "This glossary file is too large (2 MB limit)."))
        }
        guard let rows = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else {
            throw Failure(tr("不是有效的词汇表：需要一个 JSON 数组，每项包含 zh 和 en。", en: "Not a valid glossary: expected a JSON array of objects with “zh” and “en”."))
        }
        let entries = rows.map { row -> GlossaryEntry in
            let object = row as? [String: Any] ?? [:]
            return GlossaryEntry(
                zh: object["zh"] as? String ?? "",
                en: object["en"] as? String ?? "",
                aliases: object["aliases"] as? [String] ?? [],
                type: object["type"] as? String
            )
        }
        return validate(entries)
    }

    public static func validate(_ entries: [GlossaryEntry]) -> (entries: [GlossaryEntry], issues: [GlossaryIssue]) {
        var issues = [GlossaryIssue]()
        var cleaned = [(position: Int, entry: GlossaryEntry)]()
        for (index, raw) in entries.enumerated() {
            var entry = raw
            entry.zh = raw.zh.clean
            entry.en = raw.en.clean
            entry.type = raw.type?.clean.nonEmpty
            let position = index + 1
            guard !entry.zh.isEmpty, !entry.en.isEmpty else {
                issues.append(GlossaryIssue(kind: .missingField, position: position, term: entry.zh.nonEmpty ?? entry.en))
                continue
            }
            guard !(entry.surfaces + [entry.en]).contains(where: { $0.contains("⟦") || $0.contains("⟧") }) else {
                issues.append(GlossaryIssue(kind: .reservedCharacters, position: position, term: entry.zh))
                continue
            }
            cleaned.append((position, entry))
        }

        var owner = [String: String]()
        var kept = [(position: Int, entry: GlossaryEntry)]()
        for item in cleaned {
            let key = GlossaryMatcher.fold(item.entry.zh)
            if let existing = owner[key] {
                let same = existing.caseInsensitiveCompare(item.entry.en) == .orderedSame
                issues.append(GlossaryIssue(kind: same ? .duplicate : .conflictingTerm, position: item.position, term: item.entry.zh))
                continue
            }
            owner[key] = item.entry.en
            kept.append(item)
        }
        let result = kept.map { item -> GlossaryEntry in
            var entry = item.entry
            var aliases = [String]()
            for alias in entry.aliases.map(\.clean) where !alias.isEmpty {
                let key = GlossaryMatcher.fold(alias)
                if let existing = owner[key] {
                    if existing.caseInsensitiveCompare(entry.en) != .orderedSame {
                        issues.append(GlossaryIssue(kind: .conflictingTerm, position: item.position, term: alias))
                    }
                    continue
                }
                owner[key] = entry.en
                aliases.append(alias)
            }
            entry.aliases = aliases
            for surface in entry.surfaces where surface.count == 1 {
                issues.append(GlossaryIssue(kind: .singleCharacter, position: item.position, term: surface))
            }
            return entry
        }
        return (result, issues.sorted { $0.position < $1.position })
    }

    public static func export(_ entries: [GlossaryEntry]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(entries)
    }
}

extension String {
    public var nonEmpty: String? { isEmpty ? nil : self }
}

public extension TranslateStore {
    var glossariesFileURL: URL { settingsDirectory.appendingPathComponent("glossaries.json") }

    func loadGlossaries() -> [GlossaryProfile] {
        (try? load([GlossaryProfile].self, from: glossariesFileURL)) ?? []
    }

    func saveGlossaries(_ profiles: [GlossaryProfile]) throws {
        try save(profiles, to: glossariesFileURL)
    }
}
