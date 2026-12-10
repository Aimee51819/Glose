import Foundation
import Security

public final class TranslateStore: Sendable {
    public static let shared = TranslateStore()

    public let rootURL: URL
    private let usesCustomRoot: Bool

    public init(rootURL: URL? = nil) {
        if let rootURL {
            self.rootURL = rootURL
            self.usesCustomRoot = true
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            self.rootURL = docs
            self.usesCustomRoot = false
            Self.migrateLegacyDocumentsLayout(docsURL: docs, privateBaseURL: Self.privateSupportBaseURL(fallback: docs))
        }
    }

    private static func privateSupportBaseURL(fallback: URL) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fallback
        return appSupport.appendingPathComponent("TranslateMe", isDirectory: true)
    }

    /// Moves private `Settings/` out of user-visible `Documents/` into `Library/Application Support/TranslateMe/Settings/`
    /// and promotes `Documents/TranslateMe/Records/` -> `Documents/Records/` so the iOS Files app ONLY exposes `Records/`.
    public static func migrateLegacyDocumentsLayout(docsURL: URL, privateBaseURL: URL) {
        let fm = FileManager.default
        let legacyRoot = docsURL.appendingPathComponent("TranslateMe", isDirectory: true)
        let newSettingsDir = privateBaseURL.appendingPathComponent("Settings", isDirectory: true)
        let newRecordsDir = docsURL.appendingPathComponent("Records", isDirectory: true)

        // Ensure Documents/Records exists so Files app cleanly displays Records/ right away
        try? fm.createDirectory(at: newRecordsDir, withIntermediateDirectories: true)

        // 1. Migrate Settings out of Documents (both legacy Documents/TranslateMe/Settings and Documents/Settings)
        for legacySettingsDir in [
            legacyRoot.appendingPathComponent("Settings", isDirectory: true),
            docsURL.appendingPathComponent("Settings", isDirectory: true),
        ] {
            if fm.fileExists(atPath: legacySettingsDir.path) {
                try? fm.createDirectory(at: newSettingsDir, withIntermediateDirectories: true)
                if let items = try? fm.contentsOfDirectory(at: legacySettingsDir, includingPropertiesForKeys: nil) {
                    for src in items {
                        let dst = newSettingsDir.appendingPathComponent(src.lastPathComponent)
                        if !fm.fileExists(atPath: dst.path) {
                            try? fm.moveItem(at: src, to: dst)
                        } else {
                            try? fm.removeItem(at: src)
                        }
                    }
                }
                try? fm.removeItem(at: legacySettingsDir)
            }
        }

        // 2. Migrate legacy Documents/TranslateMe/Records -> Documents/Records
        let legacyRecordsDir = legacyRoot.appendingPathComponent("Records", isDirectory: true)
        if fm.fileExists(atPath: legacyRecordsDir.path) {
            try? fm.createDirectory(at: newRecordsDir, withIntermediateDirectories: true)
            if let items = try? fm.contentsOfDirectory(at: legacyRecordsDir, includingPropertiesForKeys: nil) {
                for src in items {
                    let dst = newRecordsDir.appendingPathComponent(src.lastPathComponent)
                    if !fm.fileExists(atPath: dst.path) {
                        try? fm.moveItem(at: src, to: dst)
                    }
                }
            }
            if ((try? fm.contentsOfDirectory(atPath: legacyRecordsDir.path)) ?? []).isEmpty {
                try? fm.removeItem(at: legacyRecordsDir)
            }
        }

        // 3. Remove empty legacy Documents/TranslateMe wrapper folder
        if fm.fileExists(atPath: legacyRoot.path),
           ((try? fm.contentsOfDirectory(atPath: legacyRoot.path)) ?? []).isEmpty {
            try? fm.removeItem(at: legacyRoot)
        }
    }

    public var settingsDirectory: URL {
        if usesCustomRoot || rootURL.path.contains(NSTemporaryDirectory()) {
            return rootURL.appendingPathComponent("Settings", isDirectory: true)
        }
        return Self.privateSupportBaseURL(fallback: rootURL).appendingPathComponent("Settings", isDirectory: true)
    }

    public var recordsDirectory: URL { rootURL.appendingPathComponent("Records", isDirectory: true) }

    public var modelsDirectory: URL {
        // Store large downloadable models in Application Support (excluded from iCloud backup!)
        // so users don't blow their iCloud quota with 2 GB of weights.
        if usesCustomRoot || rootURL.path.contains(NSTemporaryDirectory()) {
            return rootURL.appendingPathComponent("Models", isDirectory: true)
        }
        return Self.privateSupportBaseURL(fallback: rootURL).appendingPathComponent("Models", isDirectory: true)
    }

    public var nemotronModelsDirectory: URL { modelsDirectory.appendingPathComponent("Nemotron", isDirectory: true) }
    public var hyMTModelsDirectory: URL { modelsDirectory.appendingPathComponent("HyMT", isDirectory: true) }
    public var settingsFileURL: URL { settingsDirectory.appendingPathComponent("settings.json") }
    public var textHistoryFileURL: URL { settingsDirectory.appendingPathComponent("text_translations.json") }

    public func prepareDirectory(_ url: URL, excludeFromBackup: Bool = false) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        if excludeFromBackup {
            var mutable = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? mutable.setResourceValues(values)
        }
    }

    public func save<T: Encodable>(_ value: T, to url: URL) throws {
        try prepareDirectory(url.deletingLastPathComponent())
        let data = try JSONEncoder().encode(value)
        try data.write(to: url, options: .atomic)
    }

    public func load<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }

    /// Loads `Settings` while merging over fresh defaults so future fields never break upgrades.
    public func loadSettings() throws -> Settings {
        guard FileManager.default.fileExists(atPath: settingsFileURL.path) else {
            return Settings()
        }
        let defaultData = try JSONEncoder().encode(Settings())
        let savedData = try Data(contentsOf: settingsFileURL)
        guard var defaults = try JSONSerialization.jsonObject(with: defaultData) as? [String: Any],
              let saved = try JSONSerialization.jsonObject(with: savedData) as? [String: Any]
        else {
            return try JSONDecoder().decode(Settings.self, from: savedData)
        }
        defaults.merge(saved) { _, value in value }
        let merged = try JSONSerialization.data(withJSONObject: defaults)
        return try JSONDecoder().decode(Settings.self, from: merged)
    }

    public func saveSettings(_ settings: Settings) throws {
        try save(settings, to: settingsFileURL)
    }

    public func loadTextHistory() -> [TextTranslationEntry] {
        (try? load([TextTranslationEntry].self, from: textHistoryFileURL)) ?? []
    }

    public func saveTextHistory(_ entries: [TextTranslationEntry]) throws {
        try save(Array(entries.prefix(50)), to: textHistoryFileURL)
    }

    // MARK: - Records

    public func folder(for record: Record) -> URL {
        recordsDirectory.appendingPathComponent(record.directory, isDirectory: true)
    }

    public func audioURL(for record: Record) -> URL {
        folder(for: record).appendingPathComponent("audio.wav")
    }

    public func createRecord(_ record: Record) throws {
        let dir = folder(for: record)
        try prepareDirectory(dir)
        try save(record, to: dir.appendingPathComponent("record.json"))
    }

    public func saveRecord(_ record: Record) throws {
        let dir = folder(for: record)
        try prepareDirectory(dir)
        try save(record, to: dir.appendingPathComponent("record.json"))
    }

    public func listRecords() throws -> [Record] {
        try prepareDirectory(recordsDirectory)
        let dirs = try FileManager.default.contentsOfDirectory(
            at: recordsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        return dirs
            .compactMap { try? load(Record.self, from: $0.appendingPathComponent("record.json")) }
            .sorted { $0.start > $1.start }
    }

    public func deleteRecord(_ record: Record) throws {
        let dir = folder(for: record).standardizedFileURL
        let parent = recordsDirectory.standardizedFileURL
        guard dir.deletingLastPathComponent().path == parent.path else {
            throw Failure("Refusing to delete path outside records directory.")
        }
        if FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.removeItem(at: dir)
        }
    }

    public func appendRow<T: Encodable>(_ value: T, name: String, to record: Record) throws {
        let url = folder(for: record).appendingPathComponent(name + ".jsonl")
        try prepareDirectory(url.deletingLastPathComponent())
        var data = try JSONEncoder().encode(value)
        data.append(10)
        if !FileManager.default.fileExists(atPath: url.path) {
            try data.write(to: url, options: .atomic)
            return
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    public func readRows<T: Decodable>(_ type: T.Type, name: String, from record: Record) -> [T] {
        let url = folder(for: record).appendingPathComponent(name + ".jsonl")
        guard let data = try? Data(contentsOf: url) else { return [] }
        return data.split(separator: 10).compactMap { try? JSONDecoder().decode(type, from: $0) }
    }

    public func replaceRows<T: Encodable>(_ values: [T], name: String, in record: Record) throws {
        let url = folder(for: record).appendingPathComponent(name + ".jsonl")
        try prepareDirectory(url.deletingLastPathComponent())
        if values.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            return
        }
        var combined = Data()
        let encoder = JSONEncoder()
        for value in values {
            combined.append(try encoder.encode(value))
            combined.append(10)
        }
        try combined.write(to: url, options: .atomic)
    }

    // MARK: - Exports

    public static func exportPlainText(record: Record, lines: [Line], translations: [Line]) -> String {
        var parts = ["# \(record.displayTitle)", ""]
        let sortedLines = ordered(lines)
        if !sortedLines.isEmpty {
            parts.append("## Transcript")
            for line in sortedLines {
                parts.append("[\(clockText(line.time))] \(line.text)")
            }
            parts.append("")
        }
        let sortedTrans = ordered(translations)
        if !sortedTrans.isEmpty {
            parts.append("## Translation")
            for line in sortedTrans {
                parts.append("[\(clockText(line.time))] \(line.text)")
            }
            parts.append("")
        }
        return parts.joined(separator: "\n")
    }

    public static func exportSRT(lines: [Line]) -> String {
        let sorted = ordered(lines)
        guard !sorted.isEmpty else { return "" }
        var blocks = [String]()
        for (i, line) in sorted.enumerated() {
            let start = line.time
            let nextStart = i + 1 < sorted.count ? sorted[i + 1].time : start + 3.0
            let end = max(start + 0.8, min(nextStart, start + 8.0))
            blocks.append("\(i + 1)\n\(srtTimestamp(start)) --> \(srtTimestamp(end))\n\(line.text)")
        }
        return blocks.joined(separator: "\n\n") + "\n"
    }
}

/// Cross-platform Keychain secret storage (iOS / iPadOS / macOS).
public enum KeychainVault {
    public static let service = "local.translateme.secrets"

    public static func read(_ key: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data,
              let value = String(data: data, encoding: .utf8)
        else { return "" }
        return value.clean
    }

    public static func write(_ value: String, for key: String) throws {
        let trimmed = value.clean
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(baseQuery as CFDictionary)
        guard !trimmed.isEmpty else { return }
        var insert = baseQuery
        insert[kSecValueData as String] = Data(trimmed.utf8)
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(insert as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw Failure("Keychain save failed (OSStatus \(status)).")
        }
    }

    public static func hasKey(for provider: LLMProvider) -> Bool {
        !read(provider.rawValue).isEmpty
    }
}
