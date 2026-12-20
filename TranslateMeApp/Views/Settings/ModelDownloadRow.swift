import SwiftUI
import TranslateCore

struct ModelDownloadRow: View {
    let title: String
    let subtitle: String
    let installed: Bool
    let installedBytes: Int64
    let isDownloading: Bool
    let progress: Double
    let stage: String
    let isLoaded: Bool
    let lang: AppLanguage
    var visionReady: Bool = false
    var incompleteProgress: PartialDownloadProgress? = nil
    var extraActionTitle: String? = nil
    var onExtraAction: (() -> Void)? = nil
    let onDownload: () -> Void
    let onCancel: () -> Void
    var onUnload: (() -> Void)? = nil
    /// System load while the model runs (shared badge with onboarding).
    var pressure: SystemPressure? = nil

    var body: some View {
        let hasIncomplete = !isDownloading && incompleteProgress != nil
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                        if installed {
                            Text(tr("已安装", en: "Installed", in: lang))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.jade)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.jade.opacity(0.14), in: Capsule())
                        } else if hasIncomplete {
                            Text(tr("未完成", en: "Paused", in: lang))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                        if visionReady {
                            Image(systemName: "eye")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.jade)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.jade.opacity(0.12), in: Capsule())
                                .accessibilityLabel(tr("视觉", en: "Vision", in: lang))
                        }
                        if isLoaded {
                            Text(tr("内存中", en: "Loaded", in: lang))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.red.opacity(0.12), in: Capsule())
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let pressure {
                        SystemPressureBadge(level: pressure, lang: lang)
                    }
                    if installed && installedBytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: installedBytes, countStyle: .file))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }
                Spacer(minLength: 8)

                if isDownloading {
                    Button(tr("暂停", en: "Pause", in: lang), action: onCancel)
                        .buttonStyle(.bordered)
                        .tint(.orange)
                        .controlSize(.small)
                } else if installed {
                    HStack(spacing: 6) {
                        if let extraTitle = extraActionTitle, let onExtraAction {
                            Button(extraTitle, action: onExtraAction)
                                .buttonStyle(.bordered)
                                .tint(.jade)
                                .controlSize(.small)
                        }
                        if isLoaded, let onUnload {
                            Button(tr("释放内存", en: "Unload", in: lang), action: onUnload)
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                } else if hasIncomplete {
                    Button(tr("继续下载", en: "Resume", in: lang), action: onDownload)
                        .buttonStyle(.borderedProminent)
                        .tint(.jade)
                        .controlSize(.small)
                } else {
                    Button(tr("下载", en: "Download", in: lang), action: onDownload)
                        .buttonStyle(.borderedProminent)
                        .tint(.jade)
                        .controlSize(.small)
                }
            }

            if isDownloading {
                DownloadProgressView(fraction: progress, status: stage)
            } else if let partial = incompleteProgress {
                let doneStr = ByteCountFormatter.string(fromByteCount: partial.writtenBytes, countStyle: .file)
                let totalStr = ByteCountFormatter.string(fromByteCount: partial.expectedBytes, countStyle: .file)
                DownloadProgressView(fraction: partial.fraction,
                                     status: "\(doneStr) / \(totalStr) · " + tr("已暂停", en: "Paused", in: lang),
                                     paused: true)
            }
        }
        .padding(.vertical, 4)
    }
}


/// The one progress display for every model download (Settings, speech sheet, onboarding, assistant, packs):
/// a bar with a large percentage, and the shared status line from DownloadMeter
/// ("Downloading X · 1.2 GB / 2.1 GB · 8.5 MB/s · about 2 min left"). Paused downloads show in orange.
struct DownloadProgressView: View {
    let fraction: Double
    var status: String = ""
    var paused = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                ProgressView(value: min(1, max(0, fraction)))
                    .tint(paused ? .orange : .jade)
                Text(verbatim: "\(Int((min(1, max(0, fraction)) * 100).rounded(.down)))%")
                    .font(.footnote.monospacedDigit().weight(.semibold))
                    .foregroundStyle(paused ? Color.orange : Color.jade)
                    .frame(minWidth: 38, alignment: .trailing)
            }
            if !status.isEmpty {
                Text(status)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .animation(.linear(duration: 0.2), value: fraction)
    }
}
