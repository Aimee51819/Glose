import Combine
import Foundation

// Reusable model-loading modules (any speech or AI model):
//  • ModelLoadState / ModelLoadTimes — "Loading X · est. ~N s · elapsed M s", with separate remembered
//    durations for a normal load and for the first load after an install / app update / OS update.
//  • FirstCompileMonitor — that first load compiles for this device (Metal shaders, Core ML for the ANE)
//    and can take a minute; the UI shows a small card with a timer while any such compile runs.
//  • ModelLoadRun — runs one load with both of the above.

/// Progress of one model load, for status rows and loading cards.
public struct ModelLoadState: Equatable, Sendable {
    public let modelName: String
    public let startedAt: Date
    public var elapsedSeconds: Double
    public let estimatedSeconds: Double?
    /// First load after an install / update: the runtime compiles for this device.
    public let isFirstCompile: Bool

    public init(modelName: String = "Nemotron 3.5", startedAt: Date = Date(), elapsedSeconds: Double = 0,
                estimatedSeconds: Double?, isFirstCompile: Bool = false) {
        self.modelName = modelName
        self.startedAt = startedAt
        self.elapsedSeconds = elapsedSeconds
        self.estimatedSeconds = estimatedSeconds
        self.isFirstCompile = isFirstCompile
    }

    public var isOvertime: Bool {
        guard let est = estimatedSeconds else { return false }
        return elapsedSeconds > est
    }

    public var progressFraction: Double {
        guard let est = estimatedSeconds, est > 0.2 else { return 0 }
        return min(0.98, max(0.02, elapsedSeconds / est))
    }
}

/// Remembered load durations per model, kept apart for normal loads and first-compile loads.
/// Same rule as Nemotron always had: only loads of at least `minimumSeconds` are remembered (a cache hit
/// that finishes in a second never lowers the estimate), and the estimate is never below that minimum.
public enum ModelLoadTimes {
    public static let minimumSeconds = 15.0

    private static func key(_ id: String, _ firstCompile: Bool) -> String {
        "glose.load.\(id).\(firstCompile ? "compile" : "warm")"
    }

    /// Remembered duration, or `fallback` (e.g. a legacy key); never below `minimumSeconds`.
    public static func estimate(id: String, firstCompile: Bool, fallback: Double? = nil) -> Double {
        let value = UserDefaults.standard.double(forKey: key(id, firstCompile))
        let remembered = value > 0 ? value : fallback
        return max(minimumSeconds, remembered ?? minimumSeconds)
    }

    public static func record(id: String, seconds: Double, firstCompile: Bool) {
        guard seconds >= minimumSeconds else { return }
        UserDefaults.standard.set(seconds, forKey: key(id, firstCompile))
    }
}

/// First-load compile tracking. Compiled artifacts are cached per app build and OS version, so each
/// `kind` ("metal.llama", "coreml.cohere-2.0-nano", ...) is "warm" once it loaded under the current pair.
@MainActor
public final class FirstCompileMonitor: ObservableObject {
    public static let shared = FirstCompileMonitor()

    public struct Job: Identifiable, Equatable, Sendable {
        public let id: String          // compile kind
        public let title: String
        public let detail: String
        public let startedAt: Date
    }

    /// Compiles running now (the card shows the first one).
    @Published public private(set) var jobs: [Job] = []

    nonisolated static var warmToken: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return build + "|" + ProcessInfo.processInfo.operatingSystemVersionString
    }

    private nonisolated static func key(_ kind: String) -> String { "glose.compiled.\(kind)" }

    nonisolated public static func isWarm(_ kind: String) -> Bool {
        let defaults = UserDefaults.standard
        // Build 8 stored the llama.cpp state under its own key.
        if kind == llamaKind, defaults.string(forKey: "gloseLLMWarmedFor") == warmToken { return true }
        return defaults.string(forKey: key(kind)) == warmToken
    }

    public func begin(kind: String, title: String, detail: String) {
        guard !jobs.contains(where: { $0.id == kind }) else { return }
        jobs.append(Job(id: kind, title: title, detail: detail, startedAt: Date()))
        #if DEBUG
        print("FIRST_COMPILE begin \(kind) · \(title)")
        #endif
    }

    public func end(kind: String, success: Bool) {
        #if DEBUG
        if let job = jobs.first(where: { $0.id == kind }) {
            print(String(format: "FIRST_COMPILE end %@ success=%d after %.1fs", kind, success ? 1 : 0, Date().timeIntervalSince(job.startedAt)))
        }
        #endif
        jobs.removeAll { $0.id == kind }
        if success { UserDefaults.standard.set(Self.warmToken, forKey: Self.key(kind)) }
    }

    /// Local AI (llama.cpp): ggml compiles its Metal shader library on the first load (≈30–40 s).
    nonisolated public static let llamaKind = "metal.llama"
}

/// Every model (speech or AI): after two consecutive failed loads it isn't loaded again — the device likely
/// can't run it (e.g. not enough memory on a 6 GB iPhone, where a load can also get the app killed). A load the
/// app didn't survive counts as a failure at the next launch. Cleared by choosing the model again, or by
/// downloading / deleting it.
public enum ModelLoadFailures {
    public static let limit = 2
    private static func countKey(_ id: String) -> String { "tm.loadFailures.\(id)" }
    private static let inProgressKey = "tm.loadFailures.inProgress"
    /// Shown once when a model becomes blocked (set by the session: an alert).
    @MainActor public static var onBlocked: ((String) -> Void)?

    public static func isBlocked(_ id: String) -> Bool {
        UserDefaults.standard.integer(forKey: countKey(id)) >= limit
    }

    public static func message(_ name: String) -> String {
        trf("{0} 连续两次加载失败，这台设备的性能可能无法支持这个模型。请选择其他模型，或使用 Apple 系统服务（Apple 语音 / Apple 翻译）。",
            en: "{0} failed to load twice in a row. This device may not be able to run it. Choose another model, or use Apple's built-in services (Apple Speech / Apple Translate).",
            name)
    }

    public struct Blocked: LocalizedError {
        public let name: String
        public var errorDescription: String? { ModelLoadFailures.message(name) }
    }

    /// Throws `Blocked` for a blocked model, else marks the load as running.
    public static func begin(_ id: String, name: String) throws {
        if isBlocked(id) { throw Blocked(name: name) }
        var running = UserDefaults.standard.stringArray(forKey: inProgressKey) ?? []
        if !running.contains(id) { running.append(id) }
        UserDefaults.standard.set(running, forKey: inProgressKey)
    }

    public static func succeeded(_ id: String) {
        finish(id)
        UserDefaults.standard.removeObject(forKey: countKey(id))
    }

    /// A cancelled load (app sent to the background, model switched) isn't a failure.
    public static func cancelled(_ id: String) { finish(id) }

    @MainActor public static func failed(_ id: String, name: String) {
        finish(id)
        let count = UserDefaults.standard.integer(forKey: countKey(id)) + 1
        UserDefaults.standard.set(count, forKey: countKey(id))
        if count == limit { onBlocked?(message(name)) }
    }

    public static func reset(_ id: String) {
        UserDefaults.standard.removeObject(forKey: countKey(id))
    }

    /// At launch: loads still marked running didn't survive (the app was killed meanwhile) — failures.
    public static func recoverInterruptedLoads() {
        let running = UserDefaults.standard.stringArray(forKey: inProgressKey) ?? []
        for id in running {
            UserDefaults.standard.set(UserDefaults.standard.integer(forKey: countKey(id)) + 1, forKey: countKey(id))
        }
        UserDefaults.standard.removeObject(forKey: inProgressKey)
    }

    private static func finish(_ id: String) {
        let running = (UserDefaults.standard.stringArray(forKey: inProgressKey) ?? []).filter { $0 != id }
        UserDefaults.standard.set(running, forKey: inProgressKey)
    }
}

/// Runs one model load with the shared timer, remembered estimate and first-compile card.
public enum ModelLoadRun {
    /// - Parameters:
    ///   - id: model key for remembered durations.
    ///   - compileKind: first-compile class (nil = never shows the compile card).
    ///   - update: receives the live state (nil when finished), on the main actor.
    public static func perform<T: Sendable>(
        id: String,
        name: String,
        compileKind: String?,
        compileTitle: String? = nil,
        compileDetail: String? = nil,
        update: @escaping @MainActor (ModelLoadState?) -> Void,
        _ work: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try ModelLoadFailures.begin(id, name: name)
        let firstCompile = compileKind.map { !FirstCompileMonitor.isWarm($0) } ?? false
        let started = Date()
        let estimate: Double? = ModelLoadTimes.estimate(id: id, firstCompile: firstCompile)
        await MainActor.run {
            update(ModelLoadState(modelName: name, startedAt: started, estimatedSeconds: estimate, isFirstCompile: firstCompile))
            if firstCompile, let kind = compileKind {
                FirstCompileMonitor.shared.begin(
                    kind: kind,
                    title: compileTitle ?? trf("首次启用 {0}", en: "Starting {0} for the First Time", name),
                    detail: compileDetail ?? tr("正在为本设备优化模型，大约需要 1 分钟，请稍候。", en: "Optimizing the model for this device — about a minute. Please wait."))
            }
        }
        let ticker = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                if Task.isCancelled { break }
                update(ModelLoadState(modelName: name, startedAt: started, elapsedSeconds: Date().timeIntervalSince(started),
                                      estimatedSeconds: estimate, isFirstCompile: firstCompile))
            }
        }
        do {
            let value = try await work()
            ticker.cancel()
            ModelLoadFailures.succeeded(id)
            ModelLoadTimes.record(id: id, seconds: Date().timeIntervalSince(started), firstCompile: firstCompile)
            await MainActor.run {
                update(nil)
                if let kind = compileKind { FirstCompileMonitor.shared.end(kind: kind, success: true) }
            }
            return value
        } catch {
            ticker.cancel()
            if error is CancellationError || Task.isCancelled {
                ModelLoadFailures.cancelled(id)
            } else {
                await ModelLoadFailures.failed(id, name: name)
            }
            await MainActor.run {
                update(nil)
                if firstCompile, let kind = compileKind { FirstCompileMonitor.shared.end(kind: kind, success: false) }
            }
            throw error
        }
    }
}
