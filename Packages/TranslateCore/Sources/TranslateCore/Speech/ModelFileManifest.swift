import CryptoKit
import Foundation

/// Files of a downloadable model, pinned by revision with size + SHA-256 (bundled JSON: base URL + files).
/// Shared by every downloadable speech model (Meeting Me 3.0's CohereFiles, generalized).
public struct ModelFileManifest: Decodable, Sendable {
    struct Asset: Decodable, Sendable {
        let path: String
        let size: Int
        let sha256: String
    }
    let base: URL
    let files: [Asset]

    /// Loads `Speech/<name>.json` from the TranslateCore bundle.
    static func bundled(_ name: String) throws -> Self {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Speech")
                ?? Bundle.module.url(forResource: name, withExtension: "json")
        else { throw Failure("Missing \(name).json") }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    var totalBytes: Int64 { files.reduce(0) { $0 + Int64($1.size) } }

    func installed(at folder: URL) -> Bool {
        !files.isEmpty && files.allSatisfy {
            (try? folder.appendingPathComponent($0.path).resourceValues(forKeys: [.fileSizeKey]).fileSize) == $0.size
        }
    }

    func downloadedBytes(at folder: URL) -> Int64 {
        files.reduce(0) { sum, asset in
            let size = (try? folder.appendingPathComponent(asset.path).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + Int64(size == asset.size ? size : 0)
        }
    }

    /// Staging file for an asset (unique name: the background download hub keys transfers by file name).
    static func staging(_ asset: Asset, in folder: URL) -> URL {
        folder.appendingPathComponent(".downloads", isDirectory: true)
            .appendingPathComponent(asset.path.replacingOccurrences(of: "/", with: "__"))
    }

    /// Bytes of interrupted downloads that can be resumed.
    func partialBytes(at folder: URL) -> Int64 {
        files.reduce(0) { sum, asset in
            let done = (try? folder.appendingPathComponent(asset.path).resourceValues(forKeys: [.fileSizeKey]).fileSize) == asset.size
            if done { return sum }
            return sum + (BackgroundModelDownloadHub.loadPartialProgress(for: Self.staging(asset, in: folder))?.writtenBytes ?? 0)
        }
    }

    private static func verify(_ url: URL, _ asset: Asset) throws -> Bool {
        guard (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) == asset.size else { return false }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
            try Task.checkCancellation()
            hash.update(data: data)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined() == asset.sha256
    }

    /// Downloads every missing / mismatching file through the background download hub (byte progress, resume
    /// after pause / interruption / relaunch), verifies size + SHA-256, then moves it into place.
    func install(at folder: URL, label: String, baseOverride: URL?, progress: @escaping @Sendable (Double, String) -> Void) async throws {
        let fm = FileManager.default
        let total = max(1, totalBytes)
        let meter = DownloadMeter()
        var done: Int64 = 0
        for asset in files {
            try Task.checkCancellation()
            let destination = folder.appendingPathComponent(asset.path)
            if (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize) == asset.size {
                done += Int64(asset.size)
                continue
            }
            let base = done
            progress(Double(base) / Double(total), meter.status(label, written: base, total: total))
            let source = (baseOverride ?? self.base).appendingPathComponent(asset.path)
            let staging = Self.staging(asset, in: folder)
            try fm.createDirectory(at: staging.deletingLastPathComponent(), withIntermediateDirectories: true)
            let part = try await BackgroundModelDownloadHub.shared.downloadFile(
                url: source, destination: staging, expectedBytes: Int64(asset.size)
            ) { _, written, _ in
                let now = base + written
                progress(min(0.99, Double(now) / Double(total)), meter.status(label, written: now, total: total))
            }
            try Task.checkCancellation()
            if asset.size > 20_000_000 {
                progress(min(0.99, Double(base + Int64(asset.size)) / Double(total)),
                         tr("正在校验 SHA-256 完整性…", en: "Verifying SHA-256 checksum..."))
            }
            guard try Self.verify(part, asset) else {
                try? fm.removeItem(at: part)
                BackgroundModelDownloadHub.clearPartialFiles(for: staging)
                throw Failure("\(label) · SHA-256 · \(asset.path)")
            }
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            try fm.moveItem(at: part, to: destination)
            BackgroundModelDownloadHub.clearPartialFiles(for: staging)
            done += Int64(asset.size)
        }
        try? fm.removeItem(at: folder.appendingPathComponent(".downloads", isDirectory: true))
    }
}


/// Download / install bookkeeping shared by manifest-based models.
public struct ManifestModelStore: Sendable {
    public let manifestName: String
    public let folder: URL
    public let label: String

    public var manifest: ModelFileManifest? { try? ModelFileManifest.bundled(manifestName) }
    public var isInstalled: Bool { manifest?.installed(at: folder) ?? false }
    public var installedSizeBytes: Int64 { isInstalled ? (manifest?.totalBytes ?? 0) : 0 }
    public var expectedSizeBytes: Int64 { manifest?.totalBytes ?? 0 }
    public var incompleteDownloadBytes: Int64 {
        guard let m = manifest, !m.installed(at: folder) else { return 0 }
        return m.downloadedBytes(at: folder) + m.partialBytes(at: folder)
    }

    /// Hugging Face first, then the China mirror (as for every other Glose model).
    public func download(store: TranslateStore, source: ModelDownloadSource,
                         onProgress: @escaping @Sendable (Double, String) -> Void) async throws {
        try store.prepareDirectory(folder, excludeFromBackup: true)
        let manifest = try ModelFileManifest.bundled(manifestName)
        if manifest.installed(at: folder) {
            onProgress(1, trf("{0} 已安装", en: "{0} installed", label))
            return
        }
        let bases = await ModelDownloadEndpoint.candidateBaseURLs(for: source)
        for (idx, base) in bases.enumerated() {
            do {
                let rewritten = URL(string: ModelDownloadEndpoint.rewriteHuggingFaceURL(manifest.base.absoluteString, baseURL: base))
                try await manifest.install(at: folder, label: label, baseOverride: rewritten, progress: onProgress)
                onProgress(1, trf("{0} 已安装就绪", en: "{0} installed and ready", label))
                return
            } catch {
                if idx == bases.count - 1 || ModelDownloadEndpoint.isUserCancellation(error) || error is CancellationError { throw error }
                onProgress(0.02, tr("无法连接 Hugging Face，正在切换到中国大陆镜像…", en: "Hugging Face unreachable — switching to the China mirror..."))
            }
        }
    }

    public func remove() throws {
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
    }
}
