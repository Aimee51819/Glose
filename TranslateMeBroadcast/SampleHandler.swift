import CoreFoundation
import CoreMedia
import Darwin
import Foundation
import ReplayKit

private let kStopBroadcastNotification: CFString = "com.zonghangfu.translateme.stopBroadcast" as CFString

private func handleDarwinStopNotification(
    _ center: CFNotificationCenter?,
    _ observer: UnsafeMutableRawPointer?,
    _ name: CFNotificationName?,
    _ object: UnsafeRawPointer?,
    _ userInfo: CFDictionary?
) {
    guard let observer else { return }
    let handler = Unmanaged<SampleHandler>.fromOpaque(observer).takeUnretainedValue()
    handler.stopFromMainApp()
}

/// Ultra-lightweight audio-only ReplayKit Broadcast Upload Extension (< 6 MB RAM).
/// Completely ignores video buffers, converts `.audioApp` PCM to 16 kHz mono Int16,
/// streams non-blocking over an App Group Unix domain socket, and auto-terminates
/// the system broadcast immediately when Translate Me stops transcription.
final class SampleHandler: RPBroadcastSampleHandler {
    private static let appGroupID = "group.com.zonghangfu.translateme.shared"
    private var sockFD: Int32 = -1
    private var hadConnected = false
    private var disconnectedSince: CFAbsoluteTime = 0
    private var lastConnectAttempt: CFAbsoluteTime = 0
    private var finished = false
    private var outScratch = [Int16]()

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        finished = false
        hadConnected = false
        disconnectedSince = 0
        lastConnectAttempt = 0
        registerStopObserver()
        connectSocketIfNeeded()
    }

    override func broadcastFinished() {
        unregisterStopObserver()
        closeSocket()
    }

    func stopFromMainApp() {
        guard !finished else { return }
        finished = true
        unregisterStopObserver()
        closeSocket()
        let isZh = Locale.preferredLanguages.first?.hasPrefix("zh") == true
        finishBroadcastWithError(NSError(
            domain: "com.zonghangfu.translateme.broadcast",
            code: 0,
            userInfo: [NSLocalizedFailureReasonErrorKey: isZh ? "Glose 已结束系统声音转录。" : "Glose stopped system audio capture."]
        ))
    }

    private func registerStopObserver() {
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            observer,
            handleDarwinStopNotification,
            kStopBroadcastNotification,
            nil,
            .deliverImmediately
        )
    }

    private func unregisterStopObserver() {
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterRemoveObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            observer,
            CFNotificationName(kStopBroadcastNotification),
            nil
        )
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard !finished, sampleBufferType == .audioApp else { return }
        if sockFD < 0 {
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastConnectAttempt >= 0.25 {
                lastConnectAttempt = now
                connectSocketIfNeeded()
            }
            if sockFD < 0 {
                // Only auto-terminate without explicit stop notification if Glose appears force-killed (>12s unreachable).
                if hadConnected && disconnectedSince > 0 && (now - disconnectedSince) > 12.0 {
                    stopFromMainApp()
                }
                return
            }
        }
        guard sockFD >= 0 else { return }

        guard let desc = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPtr = CMAudioFormatDescriptionGetStreamBasicDescription(desc)
        else { return }
        let asbd = asbdPtr.pointee
        let channels = max(1, Int(asbd.mChannelsPerFrame))
        let inRate = asbd.mSampleRate > 0 ? asbd.mSampleRate : 44_100
        let frameCount = CMSampleBufferGetNumSamples(sampleBuffer)
        guard frameCount > 0 else { return }

        var blockBuffer: CMBlockBuffer?
        var abl = AudioBufferList()
        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: &abl,
            bufferListSize: MemoryLayout<AudioBufferList>.size,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard status == noErr, let mData = abl.mBuffers.mData else { return }

        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        let isBigEndian = (asbd.mFormatFlags & kAudioFormatFlagIsBigEndian) != 0
        let isNonInterleaved = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
        let step = inRate / 16_000.0
        let outFrames = max(1, Int(Double(frameCount) / step))
        outScratch.removeAll(keepingCapacity: true)
        outScratch.reserveCapacity(outFrames)

        if isFloat && asbd.mBitsPerChannel == 32 {
            let samples = mData.bindMemory(to: Float.self, capacity: Int(abl.mBuffers.mDataByteSize) / 4)
            let stride = isNonInterleaved ? 1 : channels
            for i in 0..<outFrames {
                let srcIdx = min(frameCount - 1, Int(Double(i) * step))
                var mono: Float = 0
                if isNonInterleaved {
                    mono = samples[srcIdx]
                } else {
                    for c in 0..<channels { mono += samples[srcIdx * stride + c] }
                    mono /= Float(channels)
                }
                let clamped = max(-1.0, min(1.0, mono))
                outScratch.append(Int16(clamped * 32767.0))
            }
        } else if asbd.mBitsPerChannel == 16 {
            let samples = mData.bindMemory(to: Int16.self, capacity: Int(abl.mBuffers.mDataByteSize) / 2)
            let stride = isNonInterleaved ? 1 : channels
            for i in 0..<outFrames {
                let srcIdx = min(frameCount - 1, Int(Double(i) * step))
                var acc: Int32 = 0
                if isNonInterleaved {
                    let raw = samples[srcIdx]
                    acc = Int32(isBigEndian ? Int16(bigEndian: raw) : raw)
                } else {
                    for c in 0..<channels {
                        let raw = samples[srcIdx * stride + c]
                        acc += Int32(isBigEndian ? Int16(bigEndian: raw) : raw)
                    }
                    acc /= Int32(channels)
                }
                outScratch.append(Int16(max(-32768, min(32767, acc))))
            }
        } else {
            return
        }

        outScratch.withUnsafeBytes { raw in
            guard let base = raw.baseAddress, raw.count > 0 else { return }
            let sent = Darwin.send(sockFD, base, raw.count, MSG_DONTWAIT)
            if sent < 0 && errno != EAGAIN && errno != EWOULDBLOCK {
                // Socket disconnected transiently; close and allow seamless reconnect on next frame.
                closeSocket()
                if disconnectedSince == 0 {
                    disconnectedSince = CFAbsoluteTimeGetCurrent()
                }
            }
        }
    }

    private func connectSocketIfNeeded() {
        guard sockFD < 0,
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID)
        else { return }
        let path = container.appendingPathComponent("audio.sock").path
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }

        var nosig: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &nosig, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard bytes.count < maxLen else {
            Darwin.close(fd)
            return
        }
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: UInt8.self, capacity: maxLen) { dst in
                for (i, b) in bytes.enumerated() { dst[i] = b }
                dst[bytes.count] = 0
            }
        }
        let ok = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.connect(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if ok == 0 {
            sockFD = fd
            hadConnected = true
            disconnectedSince = 0
        } else {
            Darwin.close(fd)
        }
    }

    private func closeSocket() {
        if sockFD >= 0 {
            Darwin.shutdown(sockFD, SHUT_RDWR)
            Darwin.close(sockFD)
            sockFD = -1
        }
    }
}
