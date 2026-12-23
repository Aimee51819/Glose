import CryptoKit
import Foundation

@MainActor
public extension TranslateSession {
    private static var presetIDKey: String { "presetGlossaryID" }
    private static var presetHashKey: String { "presetGlossaryHash" }

    @discardableResult
    func installPreset(from folder: URL?, defaults: UserDefaults = .standard) -> Bool {
        guard let folder,
              let file = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?
                  .filter({ $0.pathExtension.lowercased() == "json" }).min(by: { $0.path < $1.path }),
              let data = try? Data(contentsOf: file) else { return false }
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard defaults.string(forKey: Self.presetHashKey) != hash else { return false }
        let known = defaults.string(forKey: Self.presetIDKey).flatMap(UUID.init(uuidString:))
        do {
            let entries = try GlossaryCodec.parse(data).entries
            let profile = GlossaryProfile(id: known ?? UUID(), name: file.deletingPathExtension().lastPathComponent, entries: entries)
            try glossaries.save(profile)
            defaults.set(profile.id.uuidString, forKey: Self.presetIDKey)
            defaults.set(hash, forKey: Self.presetHashKey)
            guard known == nil else { return false }
            var next = settings
            next.activeGlossaryID = profile.id
            next.glossaryEnforcement = true
            next.asrEngine = .apple
            next.speechLocale = "zh-CN"
            next.targetLanguage = "en"
            next.aiTranslationBackend = .openAICompatible
            next.translatorEngine = .openAICompatible
            if next.onlineTranslator.model.clean.isEmpty { next.onlineTranslator = OnlineTranslatorConfig(provider: .deepseek) }
            settings = next
            return true
        } catch {
            noticeMessage = error.localizedDescription
            return false
        }
    }
}
