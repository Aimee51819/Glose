import AVFoundation
import Foundation
import Speech

public enum AppleSpeechASR {
    public static var supportsSpeechAnalyzer: Bool {
        if #available(iOS 26.0, macOS 26.0, *) { return true }
        return false
    }

    public static func installedLocaleIdentifiers() async -> [String] {
        if #available(iOS 26.0, macOS 26.0, *) {
            return await SpeechTranscriber.installedLocales.map { $0.identifier(.bcp47) }.sorted()
        }
        return SFSpeechRecognizer.supportedLocales()
            .filter { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }
            .map { $0.identifier(.bcp47) }
            .sorted()
    }

    public enum PackState: Equatable, Sendable {
        case installed
        case downloadable
        case unsupported
    }

    public static func bestMatch(for code: String, in supported: [Locale]) -> Locale? {
        let wanted = Locale(identifier: code)
        let lang = wanted.language
        let sameLanguage = supported.filter { $0.language.languageCode == lang.languageCode }
        guard !sameLanguage.isEmpty else { return nil }
        if let exact = sameLanguage.first(where: { $0.identifier(.bcp47) == wanted.identifier(.bcp47) }) { return exact }
        let likely = Locale.Language(languageCode: lang.languageCode, script: lang.script, region: nil).maximalIdentifier
        let likelyLanguage = Locale.Language(identifier: likely)
        let scriptOK: (Locale) -> Bool = { candidate in
            guard let want = likelyLanguage.script else { return true }
            let have = Locale.Language(identifier: candidate.identifier(.bcp47)).maximalIdentifier
            return Locale.Language(identifier: have).script == want
        }
        if let region = wanted.region,
           let sameRegion = sameLanguage.first(where: { $0.region == region && scriptOK($0) }) {
            return sameRegion
        }
        if let likelyRegion = likelyLanguage.region,
           let common = sameLanguage.first(where: { $0.region == likelyRegion }) {
            return common
        }
        return sameLanguage.first(where: scriptOK) ?? sameLanguage.first
    }

    public static func resolvedLocaleIdentifier(_ code: String) async -> String {
        guard code != "auto", !code.isEmpty else { return code }
        if #available(iOS 26.0, macOS 26.0, *) {
            let supported = await SpeechTranscriber.supportedLocales
            return bestMatch(for: code, in: Array(supported))?.identifier(.bcp47) ?? code
        }
        let supported = SFSpeechRecognizer.supportedLocales()
            .filter { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }
        return bestMatch(for: code, in: Array(supported))?.identifier(.bcp47) ?? code
    }

    public static func packState(for code: String) async -> PackState {
        guard code != "auto", !code.isEmpty else { return .installed }
        let wanted = Locale(identifier: await resolvedLocaleIdentifier(code))
        if #available(iOS 26.0, macOS 26.0, *) {
            let supported = await SpeechTranscriber.supportedLocales
            guard let match = bestMatch(for: code, in: Array(supported)) else { return .unsupported }
            let installed = await SpeechTranscriber.installedLocales
            return installed.contains { $0.identifier(.bcp47) == match.identifier(.bcp47) } ? .installed : .downloadable
        }
        return SFSpeechRecognizer(locale: wanted)?.supportsOnDeviceRecognition == true ? .installed : .unsupported
    }

    public static func downloadPack(_ code: String, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard #available(iOS 26.0, macOS 26.0, *) else { return }
        let resolved = await resolvedLocaleIdentifier(code)
        let transcriber = SpeechTranscriber(locale: Locale(identifier: resolved), preset: .progressiveTranscription)
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else {
            progress(1)
            return
        }
        let poll = Task {
            while !Task.isCancelled {
                progress(request.progress.fractionCompleted)
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
        defer { poll.cancel() }
        try await request.downloadAndInstall()
        progress(1)
    }

    public static func supportedLocaleIdentifiers() async -> [String] {
        if #available(iOS 26.0, macOS 26.0, *) {
            return await SpeechTranscriber.supportedLocales.map { $0.identifier(.bcp47) }
        }
        return SFSpeechRecognizer.supportedLocales()
            .filter { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }
            .map { $0.identifier(.bcp47) }
    }

    public static func supportsOnDevice(language code: String) async -> Bool {
        let base = Locale(identifier: code).language.languageCode?.identifier ?? code
        if #available(iOS 26.0, macOS 26.0, *) {
            let locales = await SpeechTranscriber.supportedLocales
            return locales.contains { $0.language.languageCode?.identifier == base }
        }
        return SFSpeechRecognizer.supportedLocales().contains { locale in
            locale.language.languageCode?.identifier == base
                && SFSpeechRecognizer(locale: locale)?.supportsOnDeviceRecognition == true
        }
    }

    public static func downloadLocalePack(_ localeCode: String) async throws {
        guard #available(iOS 26.0, macOS 26.0, *) else { return }
        let locale = Locale(identifier: await resolvedLocaleIdentifier(localeCode))
        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        if let req = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await req.downloadAndInstall()
        }
    }

    public typealias RangeEmit = @Sendable (_ text: String, _ start: Double, _ end: Double?, _ isFinal: Bool) async -> Void

    public static func run(
        frames: AsyncStream<AudioFrame>,
        localeCode: String,
        timing: TranscriptTiming? = nil,
        emit: @escaping TranscriptEmit
    ) async throws {
        try await run(frames: frames, localeCode: localeCode, timing: timing) { text, start, _, isFinal in
            await emit(text, start, isFinal)
        }
    }

    public static func run(
        frames: AsyncStream<AudioFrame>,
        localeCode: String,
        timing: TranscriptTiming? = nil,
        emitRange emit: @escaping RangeEmit
    ) async throws {
        let effectiveLocale = (localeCode == "auto" || localeCode.clean.isEmpty)
            ? "en-US"
            : await resolvedLocaleIdentifier(localeCode)
        if #available(iOS 26.0, macOS 26.0, *) {
            try await runSpeechAnalyzer(frames: frames, localeCode: effectiveLocale, timing: timing, emit: emit)
        } else {
            try await runLegacyOnDevice(frames: frames, localeCode: effectiveLocale, emit: emit)
        }
    }

    @available(iOS 26.0, macOS 26.0, *)
    private static func runSpeechAnalyzer(
        frames: AsyncStream<AudioFrame>,
        localeCode: String,
        timing: TranscriptTiming?,
        emit: @escaping RangeEmit
    ) async throws {
        let locale = Locale(identifier: localeCode)
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults, .fastResults],
            attributeOptions: [.audioTimeRange]
        )

        let installed = await SpeechTranscriber.installedLocales
        if !installed.contains(where: { $0.identifier(.bcp47).baseLanguage == localeCode.baseLanguage }) {
            if let req = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await req.downloadAndInstall()
            }
        }

        let targetFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) ?? pcm16kFormat
        let (inputStream, inputBuilder) = AsyncStream<AnalyzerInput>.makeStream()
        let options = SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .lingering)
        let analyzer = SpeechAnalyzer(modules: [transcriber], options: options)
        try? await analyzer.prepareToAnalyze(in: targetFormat)

        let origin = OriginBox()
        let consumer = Task {
            for try await result in transcriber.results {
                let text = String(result.text.characters).clean
                guard !text.isEmpty else { continue }
                let offset = origin.value
                let time = offset + (result.range.start.seconds.isFinite ? max(0, result.range.start.seconds) : 0)
                let end = offset + result.range.end.seconds
                if result.isFinal, let timing {
                    let words = result.text.runs.compactMap { run -> TimedWord? in
                        guard let range = run.audioTimeRange, range.start.isValid, range.end.isValid else { return nil }
                        return TimedWord(text: String(result.text[run.range].characters),
                                         start: offset + range.start.seconds, end: offset + range.end.seconds)
                    }
                    await timing(words, time, end.isFinite && end > time ? end : time)
                }
                await emit(text, time, end.isFinite && end > time ? end : nil, result.isFinal)
            }
        }

        try await analyzer.start(inputSequence: inputStream)

        let resampler = PCMResampler()
        do {
            for await frame in frames {
                try Task.checkCancellation()
                origin.setOnce(frame.start)
                let sampleCount = frame.data.count / 2
                guard sampleCount > 0,
                      let pcmBuffer = AVAudioPCMBuffer(pcmFormat: pcm16kFormat, frameCapacity: AVAudioFrameCount(sampleCount)),
                      let ch = pcmBuffer.int16ChannelData?[0]
                else { continue }
                pcmBuffer.frameLength = AVAudioFrameCount(sampleCount)
                frame.data.withUnsafeBytes { raw in
                    if let base = raw.baseAddress {
                        memcpy(ch, base, sampleCount * 2)
                    }
                }
                let finalBuffer: AVAudioPCMBuffer
                if targetFormat == pcm16kFormat {
                    finalBuffer = pcmBuffer
                } else {
                    finalBuffer = try resampler.convert(pcmBuffer, to: targetFormat)
                }
                inputBuilder.yield(AnalyzerInput(buffer: finalBuffer))
            }
            inputBuilder.finish()
            try await withTaskCancellationHandler {
                try await analyzer.finalizeAndFinishThroughEndOfInput()
                try await consumer.value
            } onCancel: {
                consumer.cancel()
                Task { await analyzer.cancelAndFinishNow() }
            }
            try Task.checkCancellation()
        } catch {
            inputBuilder.finish()
            consumer.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }

    private static func runLegacyOnDevice(
        frames: AsyncStream<AudioFrame>,
        localeCode: String,
        emit: @escaping RangeEmit
    ) async throws {
        let status = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard status == .authorized else {
            throw Failure(tr("请在系统设置中授予「语音识别」权限。", en: "Please grant Speech Recognition permission in Settings."))
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeCode)),
              recognizer.supportsOnDeviceRecognition
        else {
            throw Failure(tr("当前语言不支持设备端 Apple 语音识别，请切换语言或使用 Nemotron 3.5。", en: "On-device Apple Speech is unavailable for this language. Switch locale or use Nemotron 3.5."))
        }

        var currentRequest: SFSpeechAudioBufferRecognitionRequest?
        var currentTask: SFSpeechRecognitionTask?
        var segmentOrigin = 0.0
        var lastPartial = ""

        func startSegment(at origin: Double) {
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            req.requiresOnDeviceRecognition = true
            req.addsPunctuation = true
            req.taskHint = .dictation
            segmentOrigin = origin
            lastPartial = ""
            currentRequest = req
            currentTask = recognizer.recognitionTask(with: req) { result, _ in
                guard let result else { return }
                let text = result.bestTranscription.formattedString.clean
                guard !text.isEmpty else { return }
                let isFinal = result.isFinal
                Task { await emit(text, origin, nil, isFinal) }
                lastPartial = text
            }
        }

        func closeSegment() {
            currentRequest?.endAudio()
            currentTask?.finish()
            if !lastPartial.isEmpty {
                let text = lastPartial
                let origin = segmentOrigin
                Task { await emit(text, origin, nil, true) }
            }
            currentRequest = nil
            currentTask = nil
            lastPartial = ""
        }

        var started = false
        for await frame in frames {
            if Task.isCancelled {
                currentRequest?.endAudio()
                currentTask?.cancel()
                throw CancellationError()
            }
            if !started {
                started = true
                startSegment(at: frame.start)
            }
            if frame.end - segmentOrigin >= 50.0 {
                closeSegment()
                startSegment(at: frame.start)
            }
            let sampleCount = frame.data.count / 2
            guard sampleCount > 0,
                  let buf = AVAudioPCMBuffer(pcmFormat: pcm16kFormat, frameCapacity: AVAudioFrameCount(sampleCount)),
                  let ch = buf.int16ChannelData?[0]
            else { continue }
            buf.frameLength = AVAudioFrameCount(sampleCount)
            frame.data.withUnsafeBytes { raw in
                if let base = raw.baseAddress { memcpy(ch, base, sampleCount * 2) }
            }
            currentRequest?.append(buf)
        }
        closeSegment()
    }
}

private final class OriginBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Double?
    var value: Double { lock.withLock { stored ?? 0 } }
    func setOnce(_ time: Double) { lock.withLock { if stored == nil { stored = time } } }
}
