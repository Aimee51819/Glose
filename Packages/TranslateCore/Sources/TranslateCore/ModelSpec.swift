import Foundation

public struct ModelSpec: Decodable, Sendable {
    public struct Text: Decodable, Sendable {
        public let zh: String
        public let en: String
        public let key: String?

        public func localized(_ lang: AppLanguage = L10n.current) -> String {
            if let key { return modelText(key, zh: zh, en: en, in: lang) }
            return tr(zh, en: en, in: lang)
        }
    }

    public enum Kind: String, Decodable, Sendable { case speech, llm }

    public enum Pressure: String, Decodable, Sendable, Comparable {
        case light, medium, high, veryHigh
        private var rank: Int { [.light: 0, .medium: 1, .high: 2, .veryHigh: 3][self] ?? 0 }
        public static func < (a: Pressure, b: Pressure) -> Bool { a.rank < b.rank }
    }

    public enum Compute: String, Decodable, Sendable { case system, ane, gpu, cpu }

    public struct Download: Decodable, Sendable {
        public let sizeLabel: String?
        public let manifest: String?
    }

    public struct Speech: Decodable, Sendable {
        public struct Live: Decodable, Sendable {
            public let firstMS: Int
            public let intervalMS: Int
            public let cooldownMS: Int
        }
        public let streaming: Bool
        public let languages: [String]?
        public let autoLanguage: Bool
        public let wordTimestamps: Bool
        public let background: Bool
        public let fileTranscription: Bool
        public let hybridRefiner: Bool
        public let cleanTranscript: Bool?
        public let live: Live?
    }

    public struct LLM: Decodable, Sendable {
        public let translation: Bool
        public let qa: Bool
        public let vision: Bool
        public let recommends8GBRAM: Bool
    }

    public struct Doc: Decodable, Sendable {
        public let role: String
        public let enable: String
        public let supports: String
        public let companions: [String]
    }

    public let id: String
    public let key: String
    public let kind: Kind
    public let title: Text
    public let settingsName: String?
    public let runtime: String
    public let compute: Compute
    public let pressure: Pressure?
    public let compileKind: String?
    public let minMemoryGB: Int?
    public let alternativeBuild: Bool?
    public let intro: Text?
    public let restriction: Text?
    public let download: Download?
    public let excludesWhileRunning: [String]?
    public let speech: Speech?
    public let llm: LLM?
    public let doc: Doc?

    public var usesGPU: Bool { compute == .gpu }
    public var isAlternativeBuild: Bool { alternativeBuild ?? false }
    public var languageSet: Set<String>? { speech?.languages.map(Set.init) }
}

public enum ModelSpecs {
    public static let all: [String: ModelSpec] = {
        let bundle = Bundle.module
        let urls = (bundle.urls(forResourcesWithExtension: "json", subdirectory: "ModelSpecs") ?? [])
        var specs: [String: ModelSpec] = [:]
        for url in urls {
            do {
                let spec = try JSONDecoder().decode(ModelSpec.self, from: Data(contentsOf: url))
                specs[spec.key] = spec
            } catch {
                fatalError("ModelSpecs/\(url.lastPathComponent): \(error)")
            }
        }
        return specs
    }()

    public static func spec(_ key: String) -> ModelSpec {
        guard let spec = all[key] else { fatalError("Missing ModelSpecs sheet for \(key)") }
        return spec
    }
}

extension ASREngine {
    public var spec: ModelSpec { ModelSpecs.spec(rawValue) }
}

extension LocalAIModelID {
    public var spec: ModelSpec { ModelSpecs.spec(rawValue) }
}

extension NonStreamingModelInfo {
    public init(spec: ModelSpec) {
        let live = spec.speech?.live
        self.init(id: spec.id, displayName: spec.title.en, languages: spec.languageSet ?? [],
                  firstMS: live?.firstMS ?? 800, intervalMS: live?.intervalMS ?? 1000, cooldownMS: live?.cooldownMS ?? 150,
                  downloadSizeLabel: spec.download?.sizeLabel ?? "", usesGPU: spec.usesGPU,
                  compileKind: spec.compileKind ?? spec.id, wordTimestamps: spec.speech?.wordTimestamps ?? false)
    }
}
