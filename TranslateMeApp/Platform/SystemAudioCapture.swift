import AVFoundation
import CoreFoundation
import CoreMedia
import Darwin
import Foundation
import ReplayKit
import SwiftUI
import TranslateCore
import UIKit

enum SharedAudioIPC {
    static let appGroupID = "group.com.zonghangfu.translateme.shared"
    static let broadcastBundleID = "com.zonghangfu.translateme.broadcast"
    static let stopBroadcastNotification: CFString = "com.zonghangfu.translateme.stopBroadcast" as CFString

    static var socketPath: String? {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            return nil
        }
        return url.appendingPathComponent("audio.sock").path
    }

    static func postStopBroadcastNotification() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(stopBroadcastNotification),
            nil,
            nil,
            true
        )
    }
}

/// Captures system audio reliably in both foreground AND background on iPhone and iPad:
/// - Uses ReplayKit Broadcast Upload Extension (`Glose Audio`) streaming 16 kHz mono PCM over an App Group Unix socket.
/// - Runs a silent `.playback` (`.mixWithOthers`) `AVAudioEngine` keepalive while capturing so iOS honors
///   `UIBackgroundModes: audio` and never suspends the app when the user switches to another app!
/// - Self-heals the listening Unix socket if iOS ever reclaims file descriptors across background/interruption transitions.
@MainActor
final class IOSSystemAudioCapture: NSObject, LiveSystemAudioProvider {
    private var continuation: AsyncStream<AudioFrame>.Continuation?
    private var levelCallback: (@MainActor (Double) -> Void)?
    private var stateCallback: (@MainActor (Bool) -> Void)?
    private var capturedSamples: Int64 = 0
    private var isCapturing = false

    // ReplayKit Unix socket state (guarded by lock so stop/rebind unblocks accept/read instantly!)
    private let fdLock = NSLock()
    private var listenFD: Int32 = -1
    private var activeClientFD: Int32 = -1
    private var acceptTask: Task<Void, Never>?
    private(set) var isReceivingExternalBroadcast = false

    // Silent background audio keepalive so iPhone/iPad never suspends Glose while transcribing system audio.
    private var keepaliveEngine: AVAudioEngine?
    private var keepalivePlayer: AVAudioPlayerNode?
    private var sessionObservers = [NSObjectProtocol]()

    // Hidden RPSystemBroadcastPickerView reference for 1-tap programmatic presentation.
    weak var hiddenBroadcastPicker: RPSystemBroadcastPickerView?

    var supportsNativeInProcessPicker: Bool { false }

    func triggerBroadcastPickerImmediately() {
        ensureActiveIfCapturing()
        guard let picker = hiddenBroadcastPicker else { return }
        for subview in picker.subviews {
            if let button = subview as? UIButton {
                button.sendActions(for: .touchUpInside)
                return
            }
        }
    }

    func ensureActiveIfCapturing() {
        guard isCapturing else { return }
        startSilentBackgroundKeepalive()
        fdLock.lock()
        let needsSocket = (listenFD < 0)
        fdLock.unlock()
        if needsSocket || acceptTask == nil {
            try? startUnixSocketReceiver()
        }
    }

    func startSystemAudioCapture(
        onLevel: @escaping @MainActor (Double) -> Void,
        onStateChanged: @escaping @MainActor (Bool) -> Void
    ) async throws -> AsyncStream<AudioFrame> {
        stopSystemAudioCapture()

        isCapturing = true
        levelCallback = onLevel
        stateCallback = onStateChanged
        capturedSamples = 0
        isReceivingExternalBroadcast = false

        let (stream, cont) = AsyncStream<AudioFrame>.makeStream(bufferingPolicy: .bufferingNewest(64))
        continuation = cont

        startSilentBackgroundKeepalive()
        installKeepaliveObservers()
        try startUnixSocketReceiver()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.triggerBroadcastPickerImmediately()
        }
        return stream
    }

    func stopSystemAudioCapture() {
        isCapturing = false

        // 1. Tell ReplayKit extension to stop the system screen recording pill IMMEDIATELY.
        SharedAudioIPC.postStopBroadcastNotification()

        // 2. Stop silent background audio keepalive & observers.
        stopKeepaliveObservers()
        stopSilentBackgroundKeepalive()

        // 3. Shutdown & close both client and listen sockets so any blocking accept()/read() wakes immediately.
        acceptTask?.cancel()
        acceptTask = nil
        closeSockets(unlinkPath: true)

        isReceivingExternalBroadcast = false
        continuation?.finish()
        continuation = nil
        levelCallback = nil
        stateCallback = nil
    }

    // MARK: - Silent Background Audio Keepalive (.playback + .mixWithOthers)

    private func startSilentBackgroundKeepalive() {
        if let eng = keepaliveEngine, eng.isRunning { return }
        stopSilentBackgroundKeepalive()

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return
        }

        let eng = AVAudioEngine()
        let player = AVAudioPlayerNode()
        eng.attach(player)

        let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
        eng.connect(player, to: eng.mainMixerNode, format: format)
        eng.mainMixerNode.outputVolume = 0.0

        guard let silentBuf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_000) else { return }
        silentBuf.frameLength = 16_000
        if let ch = silentBuf.floatChannelData?[0] {
            memset(ch, 0, 16_000 * MemoryLayout<Float>.size)
        }

        do {
            eng.prepare()
            try eng.start()
            player.scheduleBuffer(silentBuf, at: nil, options: .loops)
            player.play()
            keepaliveEngine = eng
            keepalivePlayer = player
        } catch {
            eng.stop()
        }
    }

    private func stopSilentBackgroundKeepalive() {
        keepalivePlayer?.stop()
        keepaliveEngine?.stop()
        keepalivePlayer = nil
        keepaliveEngine = nil
    }

    private func installKeepaliveObservers() {
        stopKeepaliveObservers()
        let nc = NotificationCenter.default
        let inter = nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeRaw),
                  type == .ended
            else { return }
            Task { @MainActor [weak self] in
                self?.ensureActiveIfCapturing()
            }
        }
        let mediaReset = nc.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.ensureActiveIfCapturing()
            }
        }
        sessionObservers = [inter, mediaReset]
    }

    private func stopKeepaliveObservers() {
        for obs in sessionObservers {
            NotificationCenter.default.removeObserver(obs)
        }
        sessionObservers.removeAll()
    }

    // MARK: - Self-Healing App Group Unix Socket Receiver

    private func emitPCM16(_ pcm: Data) {
        guard !pcm.isEmpty else { return }
        capturedSamples += Int64(pcm.count / 2)
        let endSec = Double(capturedSamples) / 16_000.0
        continuation?.yield(AudioFrame(data: pcm, end: endSec))
        levelCallback?(pcm.pcm16Level)
    }

    private func setActiveClientFD(_ fd: Int32) {
        fdLock.lock()
        activeClientFD = fd
        fdLock.unlock()
    }

    private func closeSockets(unlinkPath: Bool) {
        fdLock.lock()
        let cfd = activeClientFD
        activeClientFD = -1
        let lfd = listenFD
        listenFD = -1
        fdLock.unlock()

        if cfd >= 0 {
            Darwin.shutdown(cfd, SHUT_RDWR)
            Darwin.close(cfd)
        }
        if lfd >= 0 {
            Darwin.shutdown(lfd, SHUT_RDWR)
            Darwin.close(lfd)
        }
        if unlinkPath, let path = SharedAudioIPC.socketPath {
            unlink(path)
        }
    }

    private nonisolated static func bindListeningSocket(at socketPath: String) -> Int32 {
        unlink(socketPath)
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return -1 }

        var nosig: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &nosig, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard pathBytes.count < maxLen else {
            Darwin.close(fd)
            return -1
        }
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: UInt8.self, capacity: maxLen) { dst in
                for (i, b) in pathBytes.enumerated() { dst[i] = b }
                dst[pathBytes.count] = 0
            }
        }

        let bindOK = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindOK == 0, Darwin.listen(fd, 4) == 0 else {
            Darwin.close(fd)
            return -1
        }
        return fd
    }

    private func startUnixSocketReceiver() throws {
        guard let socketPath = SharedAudioIPC.socketPath else {
            throw Failure(tr(
                "未配置 App Group（group.com.zonghangfu.translateme.shared），请在 Xcode Signing & Capabilities 中启用。",
                en: "App Group (group.com.zonghangfu.translateme.shared) is not configured in Signing & Capabilities."
            ))
        }

        acceptTask?.cancel()
        acceptTask = nil
        closeSockets(unlinkPath: false)

        let initialFD = Self.bindListeningSocket(at: socketPath)
        guard initialFD >= 0 else {
            throw Failure("Failed to bind/listen on system audio IPC socket.")
        }

        fdLock.lock()
        listenFD = initialFD
        fdLock.unlock()

        acceptTask = Task.detached(priority: .userInitiated) { [weak self] in
            var currentListenFD = initialFD
            var buf = [UInt8](repeating: 0, count: 8192)

            while !Task.isCancelled {
                let clientFD = Darwin.accept(currentListenFD, nil, nil)
                if clientFD < 0 {
                    if Task.isCancelled { break }
                    if errno == EINTR { continue }

                    // iOS can reclaim listening sockets after background transitions (TN2277).
                    // Automatically rebind the Unix socket if capture is still active!
                    let stillCapturing = await MainActor.run { [weak self] in
                        self?.isCapturing ?? false
                    }
                    guard stillCapturing, !Task.isCancelled else { break }

                    Darwin.close(currentListenFD)
                    try? await Task.sleep(for: .milliseconds(200))
                    guard !Task.isCancelled else { break }

                    let rebound = Self.bindListeningSocket(at: socketPath)
                    guard rebound >= 0 else {
                        try? await Task.sleep(for: .milliseconds(400))
                        continue
                    }
                    currentListenFD = rebound
                    await MainActor.run { [weak self] in
                        guard let self, self.isCapturing else {
                            Darwin.close(rebound)
                            return
                        }
                        self.fdLock.lock()
                        self.listenFD = rebound
                        self.fdLock.unlock()
                    }
                    continue
                }

                await MainActor.run { [weak self] in
                    self?.setActiveClientFD(clientFD)
                    self?.isReceivingExternalBroadcast = true
                    self?.stateCallback?(true)
                }

                while !Task.isCancelled {
                    let n = Darwin.read(clientFD, &buf, buf.count)
                    if n > 0 {
                        let chunk = Data(bytes: buf, count: n)
                        await MainActor.run { [weak self] in
                            self?.emitPCM16(chunk)
                        }
                    } else if n < 0 && errno == EINTR {
                        continue
                    } else {
                        break
                    }
                }

                await MainActor.run { [weak self] in
                    self?.setActiveClientFD(-1)
                    self?.isReceivingExternalBroadcast = false
                    self?.stateCallback?(false)
                }
                Darwin.close(clientFD)
            }
        }
    }
}

/// Mounts an invisible `RPSystemBroadcastPickerView` so `IOSSystemAudioCapture` can present the
/// system broadcast sheet in 1 tap without requiring a separate manual button press.
struct HiddenBroadcastPickerHost: UIViewRepresentable {
    let capture: IOSSystemAudioCapture

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        picker.preferredExtension = SharedAudioIPC.broadcastBundleID
        picker.showsMicrophoneButton = false
        picker.isHidden = true
        capture.hiddenBroadcastPicker = picker
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        capture.hiddenBroadcastPicker = uiView
    }
}

/// Manual fallback button if the user dismissed the system broadcast sheet and wants to reopen it.
struct ReplayKitBroadcastButton: UIViewRepresentable {
    var onWillOpen: (() -> Void)? = nil

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 38, height: 38))
        picker.preferredExtension = SharedAudioIPC.broadcastBundleID
        picker.showsMicrophoneButton = false
        for subview in picker.subviews {
            if let btn = subview as? UIButton {
                btn.imageView?.tintColor = UIColor(Color.jade)
            }
        }
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        onWillOpen?()
    }
}
