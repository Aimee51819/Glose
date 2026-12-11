import AVFoundation
import Foundation
import TranslateCore

/// iOS / iPadOS microphone capture engine with Voice Processing DSP,
/// system Voice Isolation mode inspection & one-tap picker, and interruption recovery.
@MainActor
final class IOSMicrophoneCapture: NSObject, LiveMicrophoneProvider {
    private var engine: AVAudioEngine?
    private var continuation: AsyncStream<AudioFrame>.Continuation?
    private var resampler = PCMResampler()
    private var capturedSamples: Int64 = 0
    private var levelCallback: (@MainActor (Double) -> Void)?
    private var isolationCallback: (@MainActor (MicIsolationState) -> Void)?
    private var observers = [NSObjectProtocol]()
    private var modePoller: Task<Void, Never>?
    private var currentVoiceProcessing = true

    var isolationState: MicIsolationState {
        Self.readSystemIsolationState()
    }

    private static func readSystemIsolationState() -> MicIsolationState {
        #if targetEnvironment(simulator)
        return .unavailable
        #else
        switch AVCaptureDevice.preferredMicrophoneMode {
        case .voiceIsolation: return .voiceIsolation
        case .wideSpectrum: return .wideSpectrum
        case .standard: return .standard
        default:
            if #available(iOS 18.0, *) {
                return .automatic
            }
            return .standard
        }
        #endif
    }

    func startCapture(
        enableVoiceProcessing: Bool,
        onLevel: @escaping @MainActor (Double) -> Void,
        onIsolationChanged: @escaping @MainActor (MicIsolationState) -> Void
    ) async throws -> AsyncStream<AudioFrame> {
        stopCapture()

        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else {
            throw Failure(tr("请在系统「设置 → 隐私与安全性 → 麦克风」中允许 Glose 访问麦克风。", en: "Please allow microphone access in iOS Settings → Privacy & Security → Microphone."))
        }

        currentVoiceProcessing = enableVoiceProcessing
        levelCallback = onLevel
        isolationCallback = onIsolationChanged
        capturedSamples = 0
        resampler = PCMResampler()

        let (stream, cont) = AsyncStream<AudioFrame>.makeStream(bufferingPolicy: .bufferingNewest(64))
        continuation = cont

        try configureAudioSession(voiceProcessing: enableVoiceProcessing)
        try startEngine(voiceProcessing: enableVoiceProcessing)
        installSessionObservers()
        startIsolationPoller()
        onIsolationChanged(isolationState)

        return stream
    }

    func stopCapture() {
        modePoller?.cancel()
        modePoller = nil
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
        observers.removeAll()

        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        continuation?.finish()
        continuation = nil
        levelCallback = nil
        isolationCallback = nil

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func promptVoiceIsolationPicker() {
        #if !targetEnvironment(simulator)
        // Must be called while the audio session / microphone is active.
        AVCaptureDevice.showSystemUserInterface(.microphoneModes)
        #endif
    }

    private func configureAudioSession(voiceProcessing: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        let mode: AVAudioSession.Mode = voiceProcessing ? .voiceChat : .measurement
        try session.setCategory(
            .playAndRecord,
            mode: mode,
            options: [.allowBluetoothHFP, .defaultToSpeaker, .mixWithOthers]
        )
        try? session.setPreferredSampleRate(16_000)
        try? session.setPreferredIOBufferDuration(0.02)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
    }

    private func startEngine(voiceProcessing: Bool) throws {
        let eng = AVAudioEngine()
        let input = eng.inputNode
        if voiceProcessing {
            #if !targetEnvironment(simulator)
            try? input.setVoiceProcessingEnabled(true)
            #endif
        }
        let hwFormat = input.outputFormat(forBus: 0)
        guard hwFormat.sampleRate > 0, hwFormat.channelCount > 0 else {
            throw Failure(tr("未检测到可用麦克风输入格式。", en: "No valid microphone input format available."))
        }

        let localResampler = PCMResampler()
        let cont = continuation
        let levelHandler = levelCallback

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: hwFormat) { [weak self] buffer, _ in
            guard let out = try? localResampler.convert(buffer, to: pcm16kFormat),
                  out.frameLength > 0,
                  let ch = out.int16ChannelData?[0]
            else { return }
            let byteCount = Int(out.frameLength) * 2
            let pcm = Data(bytes: ch, count: byteCount)
            let level = pcm.pcm16Level

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.capturedSamples += Int64(out.frameLength)
                let endSec = Double(self.capturedSamples) / 16_000.0
                cont?.yield(AudioFrame(data: pcm, end: endSec))
                levelHandler?(level)
            }
        }

        eng.prepare()
        try eng.start()
        engine = eng
    }

    private func installSessionObservers() {
        let nc = NotificationCenter.default
        let inter = nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeRaw)
            else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if type == .ended {
                    try? self.configureAudioSession(voiceProcessing: self.currentVoiceProcessing)
                    try? self.startEngine(voiceProcessing: self.currentVoiceProcessing)
                }
            }
        }
        let route = nc.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard let reasonRaw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw),
                  reason == .newDeviceAvailable || reason == .oldDeviceUnavailable
            else { return }
            Task { @MainActor [weak self] in
                guard let self, self.engine != nil else { return }
                self.engine?.inputNode.removeTap(onBus: 0)
                self.engine?.stop()
                try? self.startEngine(voiceProcessing: self.currentVoiceProcessing)
            }
        }
        observers = [inter, route]
    }

    private func startIsolationPoller() {
        modePoller?.cancel()
        modePoller = Task { [weak self] in
            var last = Self.readSystemIsolationState()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { break }
                let next = Self.readSystemIsolationState()
                if next != last {
                    last = next
                    self.isolationCallback?(next)
                }
            }
        }
    }
}
