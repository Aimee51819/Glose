import AVFoundation
import Foundation
import Speech

/// Native Apple on-device speech recognition.
/// - iOS 26+ / macOS 26+: `SpeechAnalyzer` + `SpeechTranscriber` (unlimited duration, system-managed RAM).
/// - iOS 18-25 / macOS 15: `SFSpeechRecognizer(requiresOnDeviceRecognition = true)` with 50s seamless rolling segments.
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

    public static func downloadLocalePack(_ localeCode: String) async throws {
        guard #available(iOS 26.0, macOS 26.0, *) else { return }
        let locale = Locale(identifier: localeCode)
        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        if let req = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await req.downloadAndInstall()
        }
    }

    public static func run(
        frames: AsyncStream<AudioFrame>,
        localeCode: String,
        emit: @escaping TranscriptEmit
    ) async throws {
        let effectiveLocale = (localeCode == "auto" || localeCode.clean.isEmpty) ? "en-US" : localeCode
        if #available(iOS 26.0, macOS 26.0, *) {
            try await runSpeechAnalyzer(frames: frames, localeCode: effectiveLocale, emit: emit)
        } else {
            try await runLegacyOnDevice(frames: frames, localeCode: effectiveLocale, emit: emit)
        }
    }

    @available(iOS 26.0, macOS 26.0, *)
    private static func runSpeechAnalyzer(
        frames: AsyncStream<AudioFrame>,
        localeCode: String,
        emit: @escaping TranscriptEmit
    ) async throws {
        let locale = Locale(identifier: localeCode)
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults, .fastResults],
            attributeOptions: [.audioTimeRange]
        )

        // Ensure offline asset is installed before streaming.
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

        let consumer = Task {
            for try await result in transcriber.results {
                let text = String(result.text.characters).clean
                guard !text.isEmpty else { continue }
                let time = result.range.start.seconds.isFinite ? max(0, result.range.start.seconds) : 0
                await emit(text, time, result.isFinal)
            }
        }

        try await analyzer.start(inputSequence: inputStream)

        let resampler = PCMResampler()
        do {
            for await frame in frames {
                try Task.checkCancellation()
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
            try await analyzer.finalizeAndFinishThroughEndOfInput()
            try await consumer.value
        } catch {
            inputBuilder.finish()
            consumer.cancel()
            throw error
        }
    }

    /// Fallback for iOS 18-25 / macOS 15: rolls `SFSpeechRecognizer` every 50 seconds so long sessions never hit the 60s limit.
    private static func runLegacyOnDevice(
        frames: AsyncStream<AudioFrame>,
        localeCode: String,
        emit: @escaping TranscriptEmit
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
                Task { await emit(text, origin, isFinal) }
                lastPartial = text
            }
        }

        func closeSegment() {
            currentRequest?.endAudio()
            currentTask?.finish()
            if !lastPartial.isEmpty {
                let text = lastPartial
                let origin = segmentOrigin
                Task { await emit(text, origin, true) }
            }
            currentRequest = nil
            currentTask = nil
            lastPartial = ""
        }

        var started = false
        for await frame in frames {
            try Task.checkCancellation()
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
