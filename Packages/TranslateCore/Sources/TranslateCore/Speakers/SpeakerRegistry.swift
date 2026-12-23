import Foundation

public struct SpeakerProfile: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public var name: String
    public var colorIndex: Int
    public var isEnrolled: Bool

    public init(id: String, name: String = "", colorIndex: Int, isEnrolled: Bool = false) {
        self.id = id
        self.name = name
        self.colorIndex = colorIndex
        self.isEnrolled = isEnrolled
    }

    public func displayName(in lang: AppLanguage) -> String {
        if let custom = name.clean.nonEmpty { return custom }
        return trf("说话人 {0}", en: "Speaker {0}", String(id.dropFirst()), in: lang)
    }
}

public struct SpeakerTag: Codable, Equatable, Hashable, Sendable {
    public var id: String?
    public var overlapping: Bool
    public var manual: Bool

    public init(id: String?, overlapping: Bool = false, manual: Bool = false) {
        self.id = id
        self.overlapping = overlapping
        self.manual = manual
    }
}

public struct SpeakerRegistry: Sendable {
    public struct Thresholds: Sendable {
        public var match: Float = 0.50
        public var margin: Float = 0.08
        public var matchWithSlot: Float = 0.60
        public var newSpeaker: Float = 0.62
        public var newSpeakerSeconds = 2.0
        public var update: Float = 0.38
        public init() {}
    }

    public static let maxSpeakers = 12

    private struct Voice: Sendable {
        let anchor: [Float]
        var running: [Float]

        func distance(to other: [Float]) -> Float {
            min(SpeakerRegistry.distance(anchor, other), SpeakerRegistry.distance(running, other))
        }
    }

    public private(set) var profiles = [SpeakerProfile]()
    private var voices = [String: Voice]()
    private var slotHistory = [Int: [String?]]()
    private var merged = [String: String]()
    private var nextNumber = 1
    public var thresholds: Thresholds
    public var expectedSpeakers = 0
    private var voiceLimit: Int { expectedSpeakers > 0 ? min(expectedSpeakers, Self.maxSpeakers) : Self.maxSpeakers }

    public init(thresholds: Thresholds = Thresholds()) { self.thresholds = thresholds }

    public func hasVoice(_ id: String) -> Bool { voices[id] != nil }
    public var hasVoiceData: Bool { !voices.isEmpty }
    public func profile(_ id: String?) -> SpeakerProfile? { id.flatMap { id in profiles.first { $0.id == id } } }
    public func resolve(_ id: String) -> String {
        var current = id
        while let next = merged[current] { current = next }
        return current
    }

    public mutating func identify(slot: Int, embedding: [Float]?, seconds: Double, continues: Bool = false) -> String? {
        let id = decide(slot: slot, embedding: embedding.flatMap(Self.normalized), seconds: seconds, continues: continues)
        slotHistory[slot] = ((slotHistory[slot] ?? []) + [id]).suffix(3)
        return id
    }

    private mutating func decide(slot: Int, embedding: [Float]?, seconds: Double, continues: Bool) -> String? {
        let history = slotHistory[slot] ?? []
        let known = Set(history.compactMap { $0 })
        let slotSpeaker = known.count == 1 ? known.first.map(resolve) : nil
        guard let embedding else {
            return continues ? history.last.flatMap { $0 }.map(resolve) : slotSpeaker
        }

        let ranked = voices.map { (id: $0.key, distance: $0.value.distance(to: embedding)) }.sorted { $0.distance < $1.distance }
        if let best = ranked.first {
            let clear = ranked.count < 2 || ranked[1].distance - best.distance >= thresholds.margin
            let agrees = best.id == slotSpeaker
            if (best.distance <= thresholds.match && (clear || agrees)) || (agrees && best.distance <= thresholds.matchWithSlot) {
                if best.distance <= thresholds.update, clear, seconds >= 1.5 { refine(best.id, with: embedding) }
                return best.id
            }
            if best.distance < thresholds.newSpeaker { return nil }
        }
        guard seconds >= thresholds.newSpeakerSeconds, voices.count < voiceLimit else { return nil }
        return add(name: "", embedding: embedding, enrolled: false)
    }

    private mutating func refine(_ id: String, with embedding: [Float]) {
        guard var voice = voices[id] else { return }
        voice.running = Self.normalized(zip(voice.running, embedding).map { $0 * 0.85 + $1 * 0.15 }) ?? voice.running
        voices[id] = voice
    }

    @discardableResult
    private mutating func add(name: String, embedding: [Float]?, enrolled: Bool) -> String {
        let id = "S\(nextNumber)"
        profiles.append(SpeakerProfile(id: id, name: name, colorIndex: nextNumber - 1, isEnrolled: enrolled))
        nextNumber += 1
        if let embedding { voices[id] = Voice(anchor: embedding, running: embedding) }
        return id
    }

    @discardableResult
    public mutating func enroll(name: String, embedding: [Float]) -> (id: String, similarTo: SpeakerProfile?)? {
        guard voices.count < Self.maxSpeakers, let unit = Self.normalized(embedding) else { return nil }
        let similar = voices
            .map { (id: $0.key, distance: $0.value.distance(to: unit)) }
            .filter { $0.distance < 0.35 }
            .min { $0.distance < $1.distance }
        let id = add(name: name, embedding: unit, enrolled: true)
        return (id, profile(similar?.id))
    }

    @discardableResult
    public mutating func addManually(name: String) -> String { add(name: name, embedding: nil, enrolled: false) }

    public mutating func rename(_ id: String, to name: String) {
        if let i = profiles.firstIndex(where: { $0.id == id }) { profiles[i].name = name.clean }
    }

    public mutating func setColor(_ id: String, index: Int) {
        if let i = profiles.firstIndex(where: { $0.id == id }) { profiles[i].colorIndex = index }
    }

    public mutating func merge(_ source: String, into target: String) {
        guard source != target, profile(source) != nil, profile(target) != nil else { return }
        if voices[target] == nil { voices[target] = voices[source] }
        voices[source] = nil
        profiles.removeAll { $0.id == source }
        merged[source] = target
    }

    public mutating func remove(_ id: String) {
        profiles.removeAll { $0.id == id }
        voices[id] = nil
        slotHistory = slotHistory.mapValues { $0.map { $0 == id ? nil : $0 } }
    }

    public mutating func forgetSlots() { slotHistory = [:] }

    public mutating func eraseVoices() {
        voices = [:]
        slotHistory = [:]
    }

    static func normalized(_ v: [Float]) -> [Float]? {
        let norm = v.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard norm.isFinite, norm > 1e-6 else { return nil }
        return v.map { $0 / norm }
    }

    static func distance(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count else { return 2 }
        return 1 - zip(a, b).reduce(0) { $0 + $1.0 * $1.1 }
    }
}
