import Foundation

public enum HybridSpeech {
    public typealias Refine = @Sendable ([Float]) async -> String?

    static let maxRefineSeconds = 28.0
    static let maxBacklog = 3

    public static func run(frames: AsyncStream<AudioFrame>, localeCode: String, refine: @escaping Refine,
                           emit: @escaping TranscriptEmit, commit: @escaping NonStreamingASR.Commit) async throws {
        let ring = AudioRing(seconds: 120)
        let (appleFrames, appleInput) = AsyncStream<AudioFrame>.makeStream()
        enum Event: Sendable {
            case partial(String, Double)
            case final(String, Double, Double?)
            case refined(Int, String?)
        }
        let (events, sink) = AsyncStream<Event>.makeStream()

        let tee = Task {
            for await frame in frames {
                ring.append(frame)
                appleInput.yield(frame)
            }
            appleInput.finish()
        }

        struct Job { let id: Int; let apple: String; let start: Double; let end: Double; var text: String?; var done = false }
        let loop = Task {
            var jobs: [Job] = [], nextID = 0, refining = false
            var partial = "", partialStart = 0.0, shown = ""
            func publish() async {
                let parts = jobs.map(\.apple) + (partial.isEmpty ? [] : [partial])
                let text = parts.reduce("") { TranslationSentenceStitcher.join($0, $1) }
                guard text != shown else { return }
                shown = text
                await emit(text, jobs.first?.start ?? partialStart, false)
            }
            func startRefine() {
                guard !refining else { return }
                while jobs.filter({ !$0.done }).count > maxBacklog, let i = jobs.firstIndex(where: { !$0.done }) {
                    jobs[i].done = true
                }
                guard let job = jobs.first(where: { !$0.done }) else { return }
                refining = true
                let samples = ring.samples(from: job.start - 0.25, to: job.end + 0.3)
                Task {
                    let seconds = Double(samples.count) / 16000
                    let text = seconds >= 0.3 && seconds <= maxRefineSeconds ? await refine(samples) : nil
                    sink.yield(.refined(job.id, text))
                }
            }
            for await event in events {
                switch event {
                case .partial(let text, let time):
                    partial = text
                    partialStart = ring.streamTime(appleTime: time)
                case .final(let text, let time, let end):
                    let start = ring.streamTime(appleTime: time)
                    let stop = end.map { ring.streamTime(appleTime: $0) } ?? ring.latestEnd
                    jobs.append(Job(id: nextID, apple: text, start: start, end: max(start, stop)))
                    nextID += 1
                    partial = ""
                    startRefine()
                case .refined(let id, let text):
                    refining = false
                    if let i = jobs.firstIndex(where: { $0.id == id }) {
                        jobs[i].text = text?.clean
                        jobs[i].done = true
                    }
                    startRefine()
                }
                while let first = jobs.first, first.done {
                    jobs.removeFirst()
                    let text = first.text.flatMap { $0.isEmpty ? nil : $0 } ?? first.apple
                    shown = ""
                    await emit(text, first.start, true)
                    await commit(first.end, false)
                }
                await publish()
            }
            for job in jobs {
                await emit(job.text.flatMap { $0.isEmpty ? nil : $0 } ?? job.apple, job.start, true)
                await commit(job.end, false)
            }
            if !partial.isEmpty { await emit(partial, partialStart, true) }
        }

        do {
            try await AppleSpeechASR.run(frames: appleFrames, localeCode: localeCode) { text, start, end, isFinal in
                sink.yield(isFinal ? .final(text, start, end) : .partial(text, start))
            }
        } catch {
            tee.cancel()
            sink.finish()
            loop.cancel()
            throw error
        }
        tee.cancel()
        sink.finish()
        await loop.value
    }
}

final class AudioRing: @unchecked Sendable {
    private let lock = NSLock()
    private let capacity: Int
    private var data = Data()
    private var dataStart = 0.0
    private var origin: Double?
    private var lastEnd = 0.0
    var latestEnd: Double { lock.lock(); defer { lock.unlock() }; return lastEnd }

    init(seconds: Int) { capacity = seconds * 32000 }

    func append(_ frame: AudioFrame) {
        lock.lock(); defer { lock.unlock() }
        if origin == nil { origin = frame.start; dataStart = frame.start }
        data.append(frame.data)
        lastEnd = frame.end
        if data.count > capacity {
            let drop = (data.count - capacity) & ~1
            data.removeFirst(drop)
            dataStart += Double(drop) / 32000
        }
        dataStart = lastEnd - Double(data.count) / 32000
    }

    func streamTime(appleTime: Double) -> Double {
        lock.lock(); defer { lock.unlock() }
        return appleTime + (origin ?? 0)
    }

    func samples(from: Double, to: Double) -> [Float] {
        lock.lock(); defer { lock.unlock() }
        let begin = max(0, Int((from - dataStart) * 16000)) * 2
        let end = min(data.count / 2, Int((to - dataStart) * 16000)) * 2
        guard end > begin else { return [] }
        return data.subdata(in: (data.startIndex + begin)..<(data.startIndex + end)).withUnsafeBytes {
            $0.bindMemory(to: Int16.self).map { Float($0) / 32768 }
        }
    }
}
