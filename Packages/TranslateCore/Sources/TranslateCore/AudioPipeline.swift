import AVFoundation
import Foundation

public struct AudioFrame: Sendable {
    public let data: Data // 16 kHz mono Int16 PCM (32,000 bytes/sec)
    public let end: Double
    public var start: Double { max(0, end - Double(data.count) / 32_000.0) }

    public init(data: Data, end: Double) {
        self.data = data
        self.end = end
    }
}

public typealias TranscriptEmit = @Sendable (_ text: String, _ time: Double, _ isFinal: Bool) async -> Void

public let pcm16kFormat = AVAudioFormat(
    commonFormat: .pcmFormatInt16,
    sampleRate: 16_000,
    channels: 1,
    interleaved: true
)!

public extension Data {
    /// Computes normalized RMS audio level (0.0 ... 1.0) from 16-bit PCM samples.
    var pcm16Level: Double {
        let count = self.count / 2
        guard count > 0 else { return 0 }
        let sumSquares: Double = withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            var acc = 0.0
            for i in 0..<count {
                let s = Double(samples[i]) / 32768.0
                acc += s * s
            }
            return acc
        }
        return Swift.min(1.0, sqrt(sumSquares / Double(count)) * 3.2)
    }

    var pcm16Floats: [Float] {
        let count = self.count / 2
        guard count > 0 else { return [] }
        return withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            return (0..<count).map { Float(samples[$0]) / 32768.0 }
        }
    }
}

/// Converts arbitrary hardware or file `AVAudioPCMBuffer` inputs to 16 kHz mono Int16 PCM.
public final class PCMResampler {
    private var converter: AVAudioConverter?
    private var sourceFormat: AVAudioFormat?

    public init() {}

    public func convert(_ input: AVAudioPCMBuffer, to target: AVAudioFormat = pcm16kFormat) throws -> AVAudioPCMBuffer {
        if converter == nil || sourceFormat != input.format {
            guard let c = AVAudioConverter(from: input.format, to: target) else {
                throw Failure("Unable to create audio resampler.")
            }
            converter = c
            sourceFormat = input.format
        }
        guard let converter else { throw Failure("Audio resampler unavailable.") }

        let ratio = target.sampleRate / max(1, input.format.sampleRate)
        let capacity = AVAudioFrameCount(max(64, ceil(Double(input.frameLength) * ratio) + 64))
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else {
            throw Failure("Unable to allocate PCM output buffer.")
        }

        var consumed = false
        var convError: NSError?
        converter.convert(to: output, error: &convError) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return input
        }
        if let convError { throw convError }
        return output
    }

    public func drain(to target: AVAudioFormat = pcm16kFormat) throws -> [AVAudioPCMBuffer] {
        guard let converter else { return [] }
        var tails = [AVAudioPCMBuffer]()
        while true {
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: 4096) else { break }
            var convError: NSError?
            let state = converter.convert(to: out, error: &convError) { _, status in
                status.pointee = .endOfStream
                return nil
            }
            if let convError { throw convError }
            if out.frameLength > 0 { tails.append(out) }
            if state == .endOfStream || out.frameLength == 0 { break }
        }
        return tails
    }
}

/// Streaming 16 kHz mono 16-bit WAV writer. Keeps disk I/O constant regardless of recording length.
public final class WAVTrackWriter {
    private let url: URL
    private let handle: FileHandle
    private var dataBytes: UInt32 = 0
    private var closed = false

    public init(url: URL) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: url.path, contents: Self.makeHeader(dataBytes: 0))
        self.handle = try FileHandle(forWritingTo: url)
        try self.handle.seekToEnd()
    }

    private var bytesSinceHeader: UInt32 = 0

    public func append(_ pcm16: Data) throws {
        guard !closed, !pcm16.isEmpty else { return }
        try handle.write(contentsOf: pcm16)
        dataBytes &+= UInt32(clamping: pcm16.count)
        bytesSinceHeader &+= UInt32(clamping: pcm16.count)
        // Keep the header current every ~5 s: if the app is killed mid-recording (force-quit in the background,
        // jetsam), the file stays a valid WAV missing at most the last few seconds.
        if bytesSinceHeader >= 160_000 {
            bytesSinceHeader = 0
            try handle.seek(toOffset: 0)
            try handle.write(contentsOf: Self.makeHeader(dataBytes: dataBytes))
            try handle.seekToEnd()
        }
    }

    public func close() throws {
        guard !closed else { return }
        closed = true
        try handle.seek(toOffset: 0)
        try handle.write(contentsOf: Self.makeHeader(dataBytes: dataBytes))
        try handle.close()
    }

    deinit {
        if !closed { try? close() }
    }

    private static func makeHeader(dataBytes: UInt32) -> Data {
        var header = Data(capacity: 44)
        func appendLE<T: FixedWidthInteger>(_ v: T) {
            var le = v.littleEndian
            Swift.withUnsafeBytes(of: &le) { header.append(contentsOf: $0) }
        }
        header.append(contentsOf: "RIFF".utf8)
        appendLE(dataBytes &+ 36)
        header.append(contentsOf: "WAVE".utf8)
        header.append(contentsOf: "fmt ".utf8)
        appendLE(UInt32(16))        // PCM chunk size
        appendLE(UInt16(1))         // PCM linear
        appendLE(UInt16(1))         // mono
        appendLE(UInt32(16_000))    // 16 kHz
        appendLE(UInt32(32_000))    // byte rate
        appendLE(UInt16(2))         // block align
        appendLE(UInt16(16))        // bits per sample
        header.append(contentsOf: "data".utf8)
        appendLE(dataBytes)
        return header
    }
}

/// Pull-based reader over normalized 16 kHz WAV files so offline ASR applies natural backpressure.
private actor WAVFrameReader {
    private let handle: FileHandle
    private let totalBytes: Int
    private var offset = 0
    private let onProgress: @Sendable (Double) -> Void

    init(wavURL: URL, onProgress: @escaping @Sendable (Double) -> Void) throws {
        let h = try FileHandle(forReadingFrom: wavURL)
        let size = Int(try h.seekToEnd())
        try h.seek(toOffset: min(44, UInt64(max(0, size))))
        self.handle = h
        self.totalBytes = max(1, size - 44)
        self.onProgress = onProgress
    }

    deinit {
        try? handle.close()
    }

    func next() -> AudioFrame? {
        guard !Task.isCancelled else { return nil }
        guard let data = try? handle.read(upToCount: 16_000), !data.isEmpty else { return nil }
        offset += data.count
        onProgress(min(1.0, Double(offset) / Double(totalBytes)))
        return AudioFrame(data: data, end: Double(offset) / 32_000.0)
    }
}

public enum AudioFileImporter {
    /// Decodes any audio or video file (`.m4a`, `.mp3`, `.wav`, `.mp4`, `.mov`, etc.) into a
    /// normalized 16 kHz mono Int16 WAV at `destinationURL` and returns its duration in seconds.
    public static func normalize(
        sourceURL: URL,
        to destinationURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Double {
        // Fast path via AVAudioFile for standard audio containers; fallback to AVAssetReader for video files.
        if let duration = try? normalizeWithAudioFile(sourceURL: sourceURL, to: destinationURL, onProgress: onProgress) {
            return duration
        }
        return try await normalizeWithAssetReader(sourceURL: sourceURL, to: destinationURL, onProgress: onProgress)
    }

    private static func normalizeWithAudioFile(
        sourceURL: URL,
        to destinationURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) throws -> Double {
        let input = try AVAudioFile(forReading: sourceURL)
        guard input.length > 0, input.processingFormat.sampleRate > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: 32_768)
        else { throw Failure("No decodable audio found.") }

        let writer = try WAVTrackWriter(url: destinationURL)
        let resampler = PCMResampler()
        var seconds = 0.0
        var lastPercent = -1

        while input.framePosition < input.length {
            try Task.checkCancellation()
            try input.read(into: buffer, frameCount: buffer.frameCapacity)
            if buffer.frameLength == 0 { break }
            let out = try resampler.convert(buffer)
            if let ch = out.int16ChannelData?[0], out.frameLength > 0 {
                let pcm = Data(bytes: ch, count: Int(out.frameLength) * 2)
                try writer.append(pcm)
                seconds += Double(out.frameLength) / 16_000.0
            }
            let pct = Int(Double(input.framePosition) / Double(max(1, input.length)) * 100)
            if pct != lastPercent {
                lastPercent = pct
                onProgress(Double(pct) / 100.0)
            }
        }
        for tail in try resampler.drain() {
            if let ch = tail.int16ChannelData?[0], tail.frameLength > 0 {
                try writer.append(Data(bytes: ch, count: Int(tail.frameLength) * 2))
                seconds += Double(tail.frameLength) / 16_000.0
            }
        }
        try writer.close()
        guard seconds > 0 else { throw Failure("Audio file is empty.") }
        onProgress(1.0)
        return seconds
    }

    private static func normalizeWithAssetReader(
        sourceURL: URL,
        to destinationURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Double {
        let asset = AVURLAsset(url: sourceURL)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = tracks.first else {
            throw Failure(tr("文件不包含音轨。", en: "File contains no audio track."))
        }
        let durationTime = try await asset.load(.duration)
        let totalSeconds = max(0.1, CMTimeGetSeconds(durationTime))

        let reader = try AVAssetReader(asset: asset)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            throw Failure(tr("无法解码该媒体文件的音频。", en: "Unable to decode audio track from media file."))
        }
        reader.add(output)
        guard reader.startReading() else {
            throw reader.error ?? Failure("AVAssetReader failed to start.")
        }

        let writer = try WAVTrackWriter(url: destinationURL)
        var writtenBytes = 0
        var lastPercent = -1

        while reader.status == .reading {
            try Task.checkCancellation()
            guard let sampleBuffer = output.copyNextSampleBuffer() else { break }
            guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
            var length = 0
            var pointer: UnsafeMutablePointer<Int8>?
            let status = CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer)
            if status == kCMBlockBufferNoErr, let pointer, length > 0 {
                try writer.append(Data(bytes: pointer, count: length))
                writtenBytes += length
                let curSec = Double(writtenBytes) / 32_000.0
                let pct = min(99, Int((curSec / totalSeconds) * 100))
                if pct != lastPercent {
                    lastPercent = pct
                    onProgress(Double(pct) / 100.0)
                }
            }
        }
        try writer.close()
        if reader.status == .failed {
            throw reader.error ?? Failure("Audio extraction failed.")
        }
        let finalSeconds = Double(writtenBytes) / 32_000.0
        guard finalSeconds > 0 else { throw Failure(tr("音频为空。", en: "Audio is empty.")) }
        onProgress(1.0)
        return finalSeconds
    }

    /// Streams a normalized 16 kHz WAV file into any ASR runner (`AppleSpeechASR` or `NemotronASR`).
    public static func makeFrameStream(
        wavURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) throws -> AsyncStream<AudioFrame> {
        let reader = try WAVFrameReader(wavURL: wavURL, onProgress: onProgress)
        return AsyncStream<AudioFrame> {
            await reader.next()
        }
    }
}
