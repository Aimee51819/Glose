import Foundation

@MainActor
public final class GlossaryLibrary: ObservableObject {
    @Published public private(set) var profiles = [GlossaryProfile]()
    private let store: TranslateStore
    var onChange: (() -> Void)?

    public init(store: TranslateStore = .shared) {
        self.store = store
        profiles = store.loadGlossaries()
    }

    public func profile(_ id: UUID?) -> GlossaryProfile? { id.flatMap { id in profiles.first { $0.id == id } } }

    @discardableResult
    public func save(_ profile: GlossaryProfile) throws -> [GlossaryIssue] {
        let checked = GlossaryCodec.validate(profile.entries)
        var profile = profile
        profile.entries = checked.entries
        var next = profiles
        if let index = next.firstIndex(where: { $0.id == profile.id }) { next[index] = profile } else { next.append(profile) }
        try commit(next)
        return checked.issues
    }

    public func delete(_ id: UUID) throws { try commit(profiles.filter { $0.id != id }) }

    public func importJSON(_ data: Data, name: String) throws -> (profile: GlossaryProfile, issues: [GlossaryIssue]) {
        let parsed = try GlossaryCodec.parse(data)
        let profile = GlossaryProfile(name: name.clean.nonEmpty ?? "Glossary", entries: parsed.entries)
        try commit(profiles + [profile])
        return (profile, parsed.issues)
    }

    private func commit(_ next: [GlossaryProfile]) throws {
        try store.saveGlossaries(next)
        profiles = next
        onChange?()
    }
}
