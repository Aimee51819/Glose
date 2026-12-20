import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Records every transcription and AI call (Settings → Advanced → Save Performance Records; kept for a set number
/// of days) — device heat over time,
/// battery, memory, recognition passes and their timing, translation latency, events — so models can be
/// compared from everyday use. Off (and invisible) in App Store builds.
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

    // Detail (optional: older records decode without them)
    public var device: String?
    public var osVersion: String?
    public var appVersion: String?
    public var speechLanguage: String?
    public var audioSource: String?
    /// Translation model in use (online model name, local model, Apple…).
    public var translatorModel: String?
    /// Relevant settings, e.g. "VAD on · segment 20 s · ease-off off".
    public var settingsSummary: String?
    /// Seconds spent in each thermal state [nominal, fair, serious, critical].
    public var thermalSeconds: [Double]?
    public var batteryStart: Double?
    public var batteryEnd: Double?
    public var charging: Bool?
    public var peakMemoryMB: Int?
    public var minAvailableMemoryMB: Int?
    /// Recognition pass timing (ms) and the audio window each pass covered (s).
    public var passMinMS: Double?
    public var passAvgMS: Double?
    public var passP95MS: Double?
    public var passMaxMS: Double?
    public var avgWindowSeconds: Double?
    /// Pass time / audio window (real-time factor of one pass).
    public var avgRealTimeFactor: Double?
    public var translationMaxMS: Double?
    public var loadSeconds: Double?
    public var firstTextSeconds: Double?
    public var lines: Int?
    public var characters: Int?
    public var events: [String]?
    // AI questions
    public var promptCharacters: Int?
    public var answerCharacters: Int?
    public var withImage: Bool?
    /// One sample per minute: how heat, load and battery evolved over the session.
    public var timeline: [PerfMinute]?

    /// Compute seconds per second of audio / wall time.
    public var computePerSecond: Double { durationSeconds > 0 ? computeSeconds / durationSeconds : 0 }

    /// Battery used per hour (percentage points), when the device wasn't charging.
    public var batteryPerHour: Double? {
        guard let a = batteryStart, let b = batteryEnd, charging != true, durationSeconds >= 60, a >= b else { return nil }
        return (a - b) * 100 / (durationSeconds / 3600)
    }

    public static func thermalTitle(_ raw: Int, in lang: AppLanguage) -> String {
        switch raw {
        case 0: return tr("正常", en: "nominal", in: lang)
        case 1: return tr("偏热", en: "fair", in: lang)
        case 2: return tr("热", en: "serious", in: lang)
        default: return tr("严重过热", en: "critical", in: lang)
        }
    }
}

/// One minute of a transcription.
public struct PerfMinute: Codable, Equatable, Sendable {
    public var minute: Int
    /// Thermal state at the end of the minute (0 nominal … 3 critical) and the highest during it.
    public var thermal: Int
    public var thermalMax: Int
    public var passes: Int
    public var computeSeconds: Double
    public var avgPassMS: Double?
    public var translations: Int
    public var translationSeconds: Double
    public var battery: Double?
    public var memoryMB: Int
}

/// Thread-safe counters of the running transcription, fed from recognizer / translator threads.
final class PerfCounters: @unchecked Sendable {
    static let shared = PerfCounters()
    private let lock = NSLock()
    private var passTimes: [Double] = []         // seconds
    private var windows = 0.0
    private var rtfSum = 0.0
    private var translationTimes: [Double] = []
    private var thermalMax = 0

    private func sampleThermal() {
        thermalMax = max(thermalMax, ProcessInfo.processInfo.thermalState.rawValue)
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        passTimes = []; windows = 0; rtfSum = 0; translationTimes = []
        thermalMax = ProcessInfo.processInfo.thermalState.rawValue
    }

    func addPass(_ seconds: Double, audioSeconds: Double = 0) {
        lock.lock(); defer { lock.unlock() }
        passTimes.append(seconds)
        windows += audioSeconds
        if audioSeconds > 0 { rtfSum += seconds / audioSeconds }
        sampleThermal()
    }

    func addTranslation(_ seconds: Double) {
        lock.lock(); defer { lock.unlock() }
        translationTimes.append(seconds); sampleThermal()
    }

    struct Snapshot {
        var passTimes: [Double]
        var windows: Double
        var rtfSum: Double
        var translationTimes: [Double]
        var thermalMax: Int
    }

    func snapshot() -> Snapshot {
        lock.lock(); defer { lock.unlock() }
        sampleThermal()
        return Snapshot(passTimes: passTimes, windows: windows, rtfSum: rtfSum, translationTimes: translationTimes, thermalMax: thermalMax)
    }
}

@MainActor
public final class PerfLog: ObservableObject {
    public static let shared = PerfLog()

    /// Keep finished records (Settings.savePerfRecords). The running transcription is always tracked, for the
    /// live monitor: sampling every 5 s and a counter per recognition pass cost next to nothing.
    public var enabled = true
    @Published public private(set) var records: [PerfRecord] = []
    /// Records older than this many days are deleted (Settings.perfRetentionDays).
    public var retentionDays = 7 {
        didSet { if retentionDays != oldValue { prune() } }
    }
    private var tracking: Bool { true }

    private struct Session {
        var kind: PerfRecord.Kind
        var model: String
        var context: Context
        var started: Date
        var thermal: Int
        var battery: Double?
        var charging: Bool
        var thermalSeconds: [Double] = [0, 0, 0, 0]
        var lastSample: Date
        var peakMemory: UInt64 = 0
        var minAvailable: UInt64 = .max
        var loadSeconds: Double?
        var firstText: Double?
        var events: [String] = []
        var timeline: [PerfMinute] = []
        var minuteStarted: Date
        var minuteThermalMax: Int
        var minutePasses = 0
        var minuteCompute = 0.0
        var minuteTranslations = 0
        var minuteTranslationTime = 0.0
    }

    /// What a transcription ran with.
    public struct Context: Sendable {
        public var translator: String?
        public var translatorModel: String?
        public var speechLanguage: String?
        public var audioSource: String?
        public var settingsSummary: String?

        public init(translator: String? = nil, translatorModel: String? = nil, speechLanguage: String? = nil,
                    audioSource: String? = nil, settingsSummary: String? = nil) {
            self.translator = translator; self.translatorModel = translatorModel; self.speechLanguage = speechLanguage
            self.audioSource = audioSource; self.settingsSummary = settingsSummary
        }
    }

    private var current: Session?
    private var sampler: Task<Void, Never>?
    private static let limit = 500

    private var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("TranslateMe", isDirectory: true).appendingPathComponent("PerfLog.json")
    }

    private init() {
        if let data = try? Data(contentsOf: fileURL), let list = try? JSONDecoder().decode([PerfRecord].self, from: data) {
            records = list
        }
        #if canImport(UIKit)
        UIDevice.current.isBatteryMonitoringEnabled = true
        #endif
        prune()
    }

    /// Deletes records older than `retentionDays`.
    public func prune() {
        let cutoff = Date().addingTimeInterval(-Double(max(1, retentionDays)) * 86_400)
        let kept = records.filter { $0.startedAt >= cutoff }
        if kept.count != records.count {
            records = kept
            save()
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

    // MARK: Device

    private static let deviceModel: String = {
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        var machine = [CChar](repeating: 0, count: max(1, size))
        sysctlbyname("hw.machine", &machine, &size, nil, 0)
        return String(cString: machine)
    }()

    private static var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    private static var battery: (level: Double?, charging: Bool) {
        #if canImport(UIKit)
        let level = UIDevice.current.batteryLevel
        let state = UIDevice.current.batteryState
        return (level >= 0 ? Double(level) : nil, state == .charging || state == .full)
        #else
        return (nil, false)
        #endif
    }

    private func sample(final: Bool = false) {
        guard var s = current else { return }
        let now = Date()
        let state = min(3, max(0, ProcessInfo.processInfo.thermalState.rawValue))
        s.thermalSeconds[state] += now.timeIntervalSince(s.lastSample)
        s.lastSample = now
        s.minuteThermalMax = max(s.minuteThermalMax, state)
        let mem = MemoryGuard.snapshot()
        s.peakMemory = max(s.peakMemory, mem.footprintBytes)
        s.minAvailable = min(s.minAvailable, mem.availableBytes)
        if Self.battery.charging { s.charging = true }
        // Close a minute (or the last partial minute of at least 10 s) into the timeline.
        let inMinute = now.timeIntervalSince(s.minuteStarted)
        if inMinute >= 60 || (final && inMinute >= 10) {
            let k = PerfCounters.shared.snapshot()
            let passes = k.passTimes.count - s.minutePasses
            let compute = k.passTimes.reduce(0, +) - s.minuteCompute
            let translations = k.translationTimes.count - s.minuteTranslations
            let translationTime = k.translationTimes.reduce(0, +) - s.minuteTranslationTime
            s.timeline.append(PerfMinute(minute: s.timeline.count + 1, thermal: state, thermalMax: s.minuteThermalMax,
                                         passes: passes, computeSeconds: compute,
                                         avgPassMS: passes > 0 ? compute * 1000 / Double(passes) : nil,
                                         translations: translations, translationSeconds: translationTime,
                                         battery: Self.battery.level, memoryMB: Int(mem.footprintBytes / 1_048_576)))
            s.minutePasses = k.passTimes.count
            s.minuteCompute = k.passTimes.reduce(0, +)
            s.minuteTranslations = k.translationTimes.count
            s.minuteTranslationTime = k.translationTimes.reduce(0, +)
            s.minuteStarted = now
            s.minuteThermalMax = state
        }
        current = s
    }

    // MARK: Transcriptions

    /// Starts recording a transcription (live, file or voice input).
    func beginTranscription(_ kind: PerfRecord.Kind, model: String, context: Context = Context()) {
        guard tracking else { return }
        // Voice input during a live transcription stays part of that record.
        if current != nil && kind == .voiceInput { return }
        PerfCounters.shared.reset()
        let battery = Self.battery
        current = Session(kind: kind, model: model, context: context, started: Date(),
                          thermal: ProcessInfo.processInfo.thermalState.rawValue, battery: battery.level,
                          charging: battery.charging, lastSample: Date(), minuteStarted: Date(),
                          minuteThermalMax: ProcessInfo.processInfo.thermalState.rawValue)
        sample()
        sampler?.cancel()
        sampler = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                self?.sample()
            }
        }
    }

    /// A model load finished during the transcription.
    func noteLoad(seconds: Double, firstCompile: Bool) {
        guard tracking, current != nil else { return }
        current?.loadSeconds = seconds
        noteEvent(String(format: firstCompile ? "首次编译加载 %.1f 秒" : "加载模型 %.1f 秒", seconds))
    }

    /// First transcript text of the session.
    func noteFirstText() {
        guard tracking, let s = current, s.firstText == nil else { return }
        current?.firstText = Date().timeIntervalSince(s.started)
    }

    /// Something worth knowing happened (background takeover, critical-heat switch, …).
    func noteEvent(_ text: String) {
        guard tracking, let s = current else { return }
        current?.events.append(String(format: "+%.0fs ", Date().timeIntervalSince(s.started)) + text)
    }

    func endTranscription(_ kind: PerfRecord.Kind? = nil, lines: Int? = nil, characters: Int? = nil) {
        guard tracking, current != nil, kind == nil || current?.kind == kind else { return }
        sample(final: true)
        guard let c = current else { return }
        sampler?.cancel()
        sampler = nil
        current = nil
        guard enabled else { return }
        append(makeRecord(c, lines: lines, characters: characters))
    }

    /// The running transcription so far (live monitor); nil when none.
    public func liveRecord() -> PerfRecord? {
        sample()
        return current.map { makeRecord($0, lines: nil, characters: nil) }
    }

    private func makeRecord(_ c: Session, lines: Int?, characters: Int?) -> PerfRecord {
        let k = PerfCounters.shared.snapshot()
        let sorted = k.passTimes.sorted()
        func ms(_ v: Double?) -> Double? { v.map { $0 * 1000 } }
        let p95 = sorted.isEmpty ? nil : sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
        let battery = Self.battery
        var record = PerfRecord(
            kind: c.kind, model: c.model, translator: c.context.translator, startedAt: c.started,
            durationSeconds: Date().timeIntervalSince(c.started), thermalStart: c.thermal,
            thermalMax: max(c.thermal, k.thermalMax), thermalEnd: ProcessInfo.processInfo.thermalState.rawValue,
            passes: k.passTimes.count, computeSeconds: k.passTimes.reduce(0, +),
            translationCalls: k.translationTimes.count, translationSeconds: k.translationTimes.reduce(0, +))
        record.device = Self.deviceModel
        record.osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        record.appVersion = Self.appVersion
        record.speechLanguage = c.context.speechLanguage
        record.audioSource = c.context.audioSource
        record.translatorModel = c.context.translatorModel
        record.settingsSummary = c.context.settingsSummary
        record.thermalSeconds = c.thermalSeconds
        record.batteryStart = c.battery
        record.batteryEnd = battery.level
        record.charging = c.charging || battery.charging
        record.peakMemoryMB = c.peakMemory > 0 ? Int(c.peakMemory / 1_048_576) : nil
        record.minAvailableMemoryMB = c.minAvailable < .max ? Int(c.minAvailable / 1_048_576) : nil
        if !sorted.isEmpty {
            record.passMinMS = ms(sorted.first)
            record.passAvgMS = ms(record.computeSeconds / Double(sorted.count))
            record.passP95MS = ms(p95)
            record.passMaxMS = ms(sorted.last)
            record.avgWindowSeconds = k.windows / Double(sorted.count)
            record.avgRealTimeFactor = k.rtfSum / Double(sorted.count)
        }
        record.translationMaxMS = ms(k.translationTimes.max())
        record.loadSeconds = c.loadSeconds
        record.firstTextSeconds = c.firstText
        record.lines = lines
        record.characters = characters
        record.events = c.events.isEmpty ? nil : c.events
        record.timeline = c.timeline.isEmpty ? nil : c.timeline
        return record
    }

    // MARK: AI calls

    /// One AI question / summary.
    func recordAICall(model: String, started: Date, thermalStart: Int, batteryStart: Double?,
                      promptCharacters: Int, answerCharacters: Int, withImage: Bool) {
        guard enabled else { return }
        let duration = Date().timeIntervalSince(started)
        let end = ProcessInfo.processInfo.thermalState.rawValue
        var r = PerfRecord(kind: .aiQuestion, model: model, translator: nil, startedAt: started, durationSeconds: duration,
                           thermalStart: thermalStart, thermalMax: max(thermalStart, end), thermalEnd: end, passes: 0,
                           computeSeconds: duration, translationCalls: 0, translationSeconds: 0)
        r.device = Self.deviceModel
        r.osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        r.appVersion = Self.appVersion
        r.batteryStart = batteryStart
        r.batteryEnd = Self.battery.level
        r.charging = Self.battery.charging
        r.peakMemoryMB = Int(MemoryGuard.snapshot().footprintBytes / 1_048_576)
        r.promptCharacters = promptCharacters
        r.answerCharacters = answerCharacters
        r.withImage = withImage
        append(r)
    }

    /// Battery level now (for AI calls).
    func currentBattery() -> Double? { Self.battery.level }

    public func clear() {
        records = []
        save()
    }

    /// Per-minute timeline of every transcription as CSV.
    public func timelineCSV() -> String {
        let f = ISO8601DateFormatter()
        var lines = ["session_start,kind,model,minute,thermal,thermal_max,passes,compute_s,avg_pass_ms,translations,translation_s,battery,memory_mb"]
        for r in records {
            for m in r.timeline ?? [] {
                lines.append([f.string(from: r.startedAt), r.kind.rawValue, r.model, "\(m.minute)", "\(m.thermal)", "\(m.thermalMax)",
                              "\(m.passes)", String(format: "%.2f", m.computeSeconds), m.avgPassMS.map { String(format: "%.0f", $0) } ?? "",
                              "\(m.translations)", String(format: "%.2f", m.translationSeconds),
                              m.battery.map { String(format: "%.0f", $0 * 100) } ?? "", "\(m.memoryMB)"]
                    .map { $0.contains(",") ? "\"\($0)\"" : $0 }.joined(separator: ","))
            }
        }
        return lines.joined(separator: "\n")
    }

    /// CSV for sharing (all fields).
    public func csv() -> String {
        let f = ISO8601DateFormatter()
        func d(_ v: Double?, _ fmt: String = "%.2f") -> String { v.map { String(format: fmt, $0) } ?? "" }
        func i(_ v: Int?) -> String { v.map(String.init) ?? "" }
        var lines = ["time,kind,model,translator,translator_model,speech_language,audio_source,device,os,app,settings,duration_s,thermal_start,thermal_max,thermal_end,thermal_s_nominal,thermal_s_fair,thermal_s_serious,thermal_s_critical,battery_start,battery_end,charging,battery_per_hour,peak_memory_mb,min_available_mb,load_s,first_text_s,passes,compute_s,compute_per_s,pass_min_ms,pass_avg_ms,pass_p95_ms,pass_max_ms,avg_window_s,avg_rtf,translation_calls,translation_s,translation_avg_ms,translation_max_ms,lines,characters,prompt_chars,answer_chars,image,events"]
        for r in records {
            let t = r.thermalSeconds ?? []
            let row: [String] = [
                f.string(from: r.startedAt), r.kind.rawValue, r.model, r.translator ?? "", r.translatorModel ?? "",
                r.speechLanguage ?? "", r.audioSource ?? "", r.device ?? "", r.osVersion ?? "", r.appVersion ?? "",
                r.settingsSummary ?? "", d(r.durationSeconds, "%.1f"), "\(r.thermalStart)", "\(r.thermalMax)", "\(r.thermalEnd)",
                d(t.count > 0 ? t[0] : nil, "%.0f"), d(t.count > 1 ? t[1] : nil, "%.0f"), d(t.count > 2 ? t[2] : nil, "%.0f"),
                d(t.count > 3 ? t[3] : nil, "%.0f"), d(r.batteryStart.map { $0 * 100 }, "%.0f"), d(r.batteryEnd.map { $0 * 100 }, "%.0f"),
                r.charging.map { $0 ? "1" : "0" } ?? "", d(r.batteryPerHour, "%.1f"), i(r.peakMemoryMB), i(r.minAvailableMemoryMB),
                d(r.loadSeconds, "%.1f"), d(r.firstTextSeconds, "%.1f"), "\(r.passes)", d(r.computeSeconds), d(r.computePerSecond, "%.3f"),
                d(r.passMinMS, "%.0f"), d(r.passAvgMS, "%.0f"), d(r.passP95MS, "%.0f"), d(r.passMaxMS, "%.0f"), d(r.avgWindowSeconds),
                d(r.avgRealTimeFactor, "%.3f"), "\(r.translationCalls)", d(r.translationSeconds),
                d(r.translationCalls > 0 ? r.translationSeconds * 1000 / Double(r.translationCalls) : nil, "%.0f"),
                d(r.translationMaxMS, "%.0f"), i(r.lines), i(r.characters), i(r.promptCharacters), i(r.answerCharacters),
                r.withImage.map { $0 ? "1" : "0" } ?? "", (r.events ?? []).joined(separator: " | "),
            ]
            lines.append(row.map { $0.contains(",") || $0.contains("\"") ? "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : $0 }
                .joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }
}
