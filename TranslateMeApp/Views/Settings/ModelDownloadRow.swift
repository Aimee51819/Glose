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
                                .foregroundStyle(.blue)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.blue.opacity(0.12), in: Capsule())
                                .accessibilityLabel(tr("视觉", en: "Vision", in: lang))
                        }
                        if isLoaded {
                            Text(tr("内存中", en: "Loaded", in: lang))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
                                .tint(.blue)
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
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progress)
                        .tint(.jade)
                    Text(stage)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else if let partial = incompleteProgress {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: partial.fraction)
                        .tint(.orange)
                    let doneStr = ByteCountFormatter.string(fromByteCount: partial.writtenBytes, countStyle: .file)
                    let totalStr = ByteCountFormatter.string(fromByteCount: partial.expectedBytes, countStyle: .file)
                    Text("\(doneStr) / \(totalStr)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
