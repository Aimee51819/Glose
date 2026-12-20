import Foundation

/// One model's spec sheet (`ModelSpecs/<model>.json`): what it is for, how it is enabled, what it supports and
/// which companion features it needs. Capabilities the app acts on (languages, auto language, word times, GPU,
/// background, system load, live pacing, hybrid refining, titles and intros) are read from here, not from code
/// enumerations: a new model is a new sheet plus its engine implementation. See ModelSpecs/README.md.
public struct ModelSpec: Decodable, Sendable {
    /// UI text. `zh` is the localization key (`tr`); `key` instead selects the model-description table
    /// (`modelText`) for strings translated there.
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

    /// System load while the model runs (Settings / onboarding badges; "auto" picks the lowest).
    public enum Pressure: String, Decodable, Sendable, Comparable {
        case light, medium, high, veryHigh
        private var rank: Int { [.light: 0, .medium: 1, .high: 2, .veryHigh: 3][self] ?? 0 }
        public static func < (a: Pressure, b: Pressure) -> Bool { a.rank < b.rank }
    }

    public enum Compute: String, Decodable, Sendable { case system, ane, gpu, cpu }

    public struct Download: Decodable, Sendable {
        public let sizeLabel: String?
        /// File manifest (Speech/<name>.json) for manifest-based downloads.
        public let manifest: String?
    }

    public struct Speech: Decodable, Sendable {
        public struct Live: Decodable, Sendable {
            public let firstMS: Int
            public let intervalMS: Int
            public let cooldownMS: Int
        }
        /// Streams text as audio arrives (Apple, Nemotron); false = whole-utterance model run by NonStreamingASR.
        public let streaming: Bool
        /// Base language codes; nil = the system's list (Apple Speech, queried at runtime).
        public let languages: [String]?
        /// Detects the spoken language itself ("auto").
        public let autoLanguage: Bool
        /// Returns word times (word-level confirmation in live transcription).
        public let wordTimestamps: Bool
        /// May keep running while the app is in the background (GPU work is forbidden there).
        public let background: Bool
        public let fileTranscription: Bool
        /// Can re-transcribe each finished sentence in hybrid mode (Apple Speech live + this model).
        public let hybridRefiner: Bool
        /// Has a clean transcript style (fillers, repetitions and false starts dropped).
        public let cleanTranscript: Bool?
        public let live: Live?
    }

    public struct LLM: Decodable, Sendable {
        public let translation: Bool
        public let qa: Bool
        public let vision: Bool
        public let recommends8GBRAM: Bool
    }

    /// Developer documentation (Chinese), not shown in the app.
    public struct Doc: Decodable, Sendable {
        public let role: String
        public let enable: String
        public let supports: String
        public let companions: [String]
    }

    /// Stable id: persisted load times and first-compile state are keyed by it.
    public let id: String
    /// The `ASREngine` / `LocalAIModelID` raw value this sheet describes.
    public let key: String
    public let kind: Kind
    public let title: Text
    public let settingsName: String?
    public let runtime: String
    public let compute: Compute
    public let pressure: Pressure?
    public let compileKind: String?
    /// Recommended minimum device memory (GB): downloading on a device with less asks for confirmation first.
    public let minMemoryGB: Int?
    /// An alternative build of another model (listed under "Other models", offered once installed).
    public let alternativeBuild: Bool?
    public let intro: Text?
    /// Shown in deep red under the intro (e.g. what a GPU model rules out).
    public let restriction: Text?
    public let download: Download?
    /// Features unavailable while the model runs: "local-ai", "apple-intelligence".
    public let excludesWhileRunning: [String]?
    public let speech: Speech?
    public let llm: LLM?
    public let doc: Doc?

    public var usesGPU: Bool { compute == .gpu }
    public var isAlternativeBuild: Bool { alternativeBuild ?? false }
    public var languageSet: Set<String>? { speech?.languages.map(Set.init) }
}

public enum ModelSpecs {
    /// Every bundled sheet, keyed by `key`.
    public static let all: [String: ModelSpec] = {
        let bundle = Bundle.module
        let urls = (bundle.urls(forResourcesWithExtension: "json", subdirectory: "ModelSpecs") ?? [])
        var specs: [String: ModelSpec] = [:]
        for url in urls {
            do {
                let spec = try JSONDecoder().decode(ModelSpec.self, from: Data(contentsOf: url))
                specs[spec.key] = spec
            } catch {
                // A bundled sheet that doesn't decode is a build defect: fail loudly in every build.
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
    /// Info of a whole-utterance model from its spec sheet.
    public init(spec: ModelSpec) {
        let live = spec.speech?.live
        self.init(id: spec.id, displayName: spec.title.en, languages: spec.languageSet ?? [],
                  firstMS: live?.firstMS ?? 800, intervalMS: live?.intervalMS ?? 1000, cooldownMS: live?.cooldownMS ?? 150,
                  downloadSizeLabel: spec.download?.sizeLabel ?? "", usesGPU: spec.usesGPU,
                  compileKind: spec.compileKind ?? spec.id, wordTimestamps: spec.speech?.wordTimestamps ?? false)
    }
}
