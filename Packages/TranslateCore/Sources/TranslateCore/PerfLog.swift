import Foundation

/// Test builds (Xcode debug, TestFlight): records every transcription and AI call — device heat, duration,
/// recognition passes, compute time — for everyday testing. Off (and invisible) in App Store builds.
public struct PerfRecord: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case liveTranscription, fileTranscription, voiceInput, aiQuestion

        public func title(in lang: AppLanguage) -> String {
            switch self {
            case .liveTranscription: return tr("实时转录", en: "Live transcription", in: lang)
            case .fileTranscription: return tr("文件转录", en: "File transcription", in: lang)
            case .voiceInput: return tr("语音输入", en: "Voice input", in: lang)
            case .aiQuestion: return tr("AI 问答", en: "AI question", in: lang)
            }
        }
    }

    public var id = UUID()
    public var kind: Kind
    /// Speech engine, or the AI model for a question.
    public var model: String
    public var translator: String?
    public var startedAt: Date
    public var durationSeconds: Double
    /// ProcessInfo.ThermalState raw values: 0 nominal, 1 fair, 2 serious, 3 critical.
    public var thermalStart: Int
    public var thermalMax: Int
    public var thermalEnd: Int
    /// Recognition passes of a whole-utterance model (0 for streaming engines, which report none).
    public var passes: Int
    public var computeSeconds: Double
    public var translationCalls: Int
    public var translationSeconds: Double

    /// Compute seconds per second of audio / wall time.
    public var computePerSecond: Double { durationSeconds > 0 ? computeSeconds / durationSeconds : 0 }

    public static func thermalTitle(_ raw: Int, in lang: AppLanguage) -> String {
        switch raw {
        case 0: return tr("正常", en: "nominal", in: lang)
        case 1: return tr("偏热", en: "fair", in: lang)
        case 2: return tr("热", en: "serious", in: lang)
        default: return tr("严重过热", en: "critical", in: lang)
        }
    }
}

/// Thread-safe counters of the running transcription, fed from recognizer / translator threads.
final class PerfCounters: @unchecked Sendable {
    static let shared = PerfCounters()
    private let lock = NSLock()
    private var passes = 0
    private var compute = 0.0
    private var translations = 0
    private var translationTime = 0.0
    private var thermalMax = 0

    private func sampleThermal() {
        thermalMax = max(thermalMax, ProcessInfo.processInfo.thermalState.rawValue)
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        passes = 0; compute = 0; translations = 0; translationTime = 0
        thermalMax = ProcessInfo.processInfo.thermalState.rawValue
    }

    func addPass(_ seconds: Double) {
        lock.lock(); defer { lock.unlock() }
        passes += 1; compute += seconds; sampleThermal()
    }

    func addTranslation(_ seconds: Double) {
        lock.lock(); defer { lock.unlock() }
        translations += 1; translationTime += seconds; sampleThermal()
    }

    func snapshot() -> (passes: Int, compute: Double, translations: Int, translationTime: Double, thermalMax: Int) {
        lock.lock(); defer { lock.unlock() }
        sampleThermal()
        return (passes, compute, translations, translationTime, thermalMax)
    }
}

@MainActor
public final class PerfLog: ObservableObject {
    public static let shared = PerfLog()

    /// Set by the app at launch for test builds only.
    public var enabled = false
    @Published public private(set) var records: [PerfRecord] = []

    private var current: (kind: PerfRecord.Kind, model: String, translator: String?, started: Date, thermal: Int)?
    private static let limit = 500

    private var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("TranslateMe", isDirectory: true).appendingPathComponent("PerfLog.json")
    }

    private init() {
        if let data = try? Data(contentsOf: fileURL), let list = try? JSONDecoder().decode([PerfRecord].self, from: data) {
            records = list
        }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(records) { try? data.write(to: fileURL, options: .atomic) }
    }

    private func append(_ record: PerfRecord) {
        records.insert(record, at: 0)
        if records.count > Self.limit { records.removeLast(records.count - Self.limit) }
        save()
    }

    /// Starts recording a transcription (live, file or voice input).
    func beginTranscription(_ kind: PerfRecord.Kind, model: String, translator: String?) {
        guard enabled else { return }
        // Voice input during a live transcription stays part of that record.
        if current != nil && kind == .voiceInput { return }
        PerfCounters.shared.reset()
        current = (kind, model, translator, Date(), ProcessInfo.processInfo.thermalState.rawValue)
    }

    func endTranscription(_ kind: PerfRecord.Kind? = nil) {
        guard enabled, let c = current, kind == nil || c.kind == kind else { return }
        current = nil
        let counters = PerfCounters.shared.snapshot()
        append(PerfRecord(kind: c.kind, model: c.model, translator: c.translator, startedAt: c.started,
                          durationSeconds: Date().timeIntervalSince(c.started), thermalStart: c.thermal,
                          thermalMax: max(c.thermal, counters.thermalMax),
                          thermalEnd: ProcessInfo.processInfo.thermalState.rawValue, passes: counters.passes,
                          computeSeconds: counters.compute, translationCalls: counters.translations,
                          translationSeconds: counters.translationTime))
    }

    /// One AI question / summary.
    func recordAICall(model: String, started: Date, thermalStart: Int) {
        guard enabled else { return }
        let duration = Date().timeIntervalSince(started)
        let end = ProcessInfo.processInfo.thermalState.rawValue
        append(PerfRecord(kind: .aiQuestion, model: model, translator: nil, startedAt: started, durationSeconds: duration,
                          thermalStart: thermalStart, thermalMax: max(thermalStart, end), thermalEnd: end, passes: 0,
                          computeSeconds: duration, translationCalls: 0, translationSeconds: 0))
    }

    public func clear() {
        records = []
        save()
    }

    /// CSV for sharing.
    public func csv() -> String {
        let f = ISO8601DateFormatter()
        var lines = ["time,kind,model,translator,duration_s,thermal_start,thermal_max,thermal_end,passes,compute_s,compute_per_s,translation_calls,translation_s"]
        for r in records {
            lines.append([f.string(from: r.startedAt), r.kind.rawValue, r.model, r.translator ?? "",
                          String(format: "%.1f", r.durationSeconds), "\(r.thermalStart)", "\(r.thermalMax)", "\(r.thermalEnd)",
                          "\(r.passes)", String(format: "%.2f", r.computeSeconds), String(format: "%.3f", r.computePerSecond),
                          "\(r.translationCalls)", String(format: "%.2f", r.translationSeconds)]
                .map { $0.contains(",") ? "\"\($0)\"" : $0 }.joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }
}
