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

    /// Downloads every missing / mismatching file, verifying size and SHA-256 before moving it into place.
    func install(at folder: URL, label: String, baseOverride: URL?, progress: @escaping @Sendable (Double, String) -> Void) async throws {
        let fm = FileManager.default
        let total = Double(max(1, totalBytes))
        var done = Double(downloadedBytes(at: folder))
        for (index, asset) in files.enumerated() {
            try Task.checkCancellation()
            let destination = folder.appendingPathComponent(asset.path)
            func verify(_ url: URL) throws -> Bool {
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
            if try verify(destination) { continue }
            progress(done / total, "\(label) · \(index + 1)/\(files.count) · \(asset.size / 1_000_000) MB")
            let source = (baseOverride ?? base).appendingPathComponent(asset.path)
            let (temp, response) = try await URLSession.shared.download(from: source)
            defer { try? fm.removeItem(at: temp) }
            guard (response as? HTTPURLResponse)?.statusCode == 200, try verify(temp) else {
                throw Failure("\(label) · SHA-256 · \(asset.path)")
            }
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path) { _ = try fm.replaceItemAt(destination, withItemAt: temp) }
            else { try fm.moveItem(at: temp, to: destination) }
            done += Double(asset.size)
            progress(min(0.99, done / total), "\(label) · \(index + 1)/\(files.count)")
        }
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
        return m.downloadedBytes(at: folder)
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
