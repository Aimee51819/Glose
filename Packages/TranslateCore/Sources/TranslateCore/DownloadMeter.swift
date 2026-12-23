import Foundation

public final class DownloadMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var lastBytes: Int64 = -1
    private var lastTime: CFAbsoluteTime = 0
    private var bytesPerSecond: Double = 0
    private var intervals = 0

    public init() {}

    public func text(written: Int64, total: Int64) -> String {
        lock.lock()
        let now = CFAbsoluteTimeGetCurrent()
        if lastBytes < 0 || written < lastBytes {
            lastBytes = written
            lastTime = now
        } else if now - lastTime >= 0.5 {
            if intervals > 0 {
                let instant = Double(written - lastBytes) / (now - lastTime)
                bytesPerSecond = bytesPerSecond == 0 ? instant : bytesPerSecond * 0.7 + instant * 0.3
            }
            intervals += 1
            lastBytes = written
            lastTime = now
        }
        let speed = bytesPerSecond
        lock.unlock()

        var parts = [Self.size(written) + " / " + Self.size(total)]
        if speed > 1024 {
            parts.append(Self.size(Int64(speed)) + "/s")
            let remaining = Double(max(0, total - written)) / speed
            parts.append(Self.eta(remaining))
        }
        return parts.joined(separator: " · ")
    }

    public func status(_ label: String, written: Int64, total: Int64) -> String {
        trf("正在下载 {0} · {1}", en: "Downloading {0} · {1}", label, text(written: written, total: total))
    }

    public func status(_ label: String, fraction: Double, totalBytes: Int64) -> String {
        status(label, written: Int64(Double(totalBytes) * min(1, max(0, fraction))), total: totalBytes)
    }

    static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func eta(_ seconds: Double) -> String {
        if seconds < 60 { return trf("剩余约 {0} 秒", en: "about {0} s left", "\(max(1, Int(seconds.rounded())))") }
        if seconds < 3600 { return trf("剩余约 {0} 分钟", en: "about {0} min left", "\(Int((seconds / 60).rounded()))") }
        return trf("剩余约 {0} 小时", en: "about {0} h left", String(format: "%.1f", seconds / 3600))
    }
}

public final class DownloadProgressThrottle: @unchecked Sendable {
    private let lock = NSLock()
    private var last: CFAbsoluteTime = 0
    private let interval: CFAbsoluteTime

    public init(interval: TimeInterval = 1.0) { self.interval = interval }

    public func shouldEmit(fraction: Double, status: String) -> Bool {
        let isByteProgress = status.contains(" / ")
        lock.lock(); defer { lock.unlock() }
        let now = CFAbsoluteTimeGetCurrent()
        if !isByteProgress || fraction >= 0.999 || now - last >= interval {
            last = now
            return true
        }
        return false
    }

    public static func wrap(_ callback: @escaping @Sendable (Double, String) -> Void,
                            interval: TimeInterval = 1.0) -> @Sendable (Double, String) -> Void {
        let throttle = DownloadProgressThrottle(interval: interval)
        return { fraction, status in
            if throttle.shouldEmit(fraction: fraction, status: status) { callback(fraction, status) }
        }
    }
}
