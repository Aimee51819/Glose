import Foundation
import Combine

/// The first time a local LLM is loaded after an install, app update or OS update, ggml compiles its Metal
/// shader library (≈30–40 s on device). The UI shows a small "optimizing" card with a timer meanwhile.
@MainActor
public final class LLMWarmupMonitor: ObservableObject {
    public static let shared = LLMWarmupMonitor()

    /// Set while the first (cold) model load is running.
    @Published public private(set) var startedAt: Date?

    private static let key = "gloseLLMWarmedFor"

    /// Compiled shaders are cached per app binary and OS version.
    nonisolated static var warmToken: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return build + "|" + ProcessInfo.processInfo.operatingSystemVersionString
    }

    nonisolated public static var isWarm: Bool {
        UserDefaults.standard.string(forKey: key) == warmToken
    }

    public func begin() {
        if startedAt == nil { startedAt = Date() }
    }

    public func end(success: Bool) {
        startedAt = nil
        if success { UserDefaults.standard.set(Self.warmToken, forKey: Self.key) }
    }
}
