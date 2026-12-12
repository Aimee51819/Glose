import SwiftUI
import TranslateCore

/// Clean frosted floating bottom dock for Captions mode.
struct LiveControlBar: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject private var meter: LiveMeterState
    let compact: Bool
    let onStartRequested: () -> Void
    let onOpenSettings: () -> Void

    init(
        session: TranslateSession,
        compact: Bool,
        onStartRequested: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.session = session
        self._meter = ObservedObject(wrappedValue: session.meter)
        self.compact = compact
        self.onStartRequested = onStartRequested
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        let l = session.lang
        HStack(spacing: compact ? 10 : 12) {
            // Font size quick adjust (glass segmented pair)
            HStack(spacing: 0) {
                Button {
                    session.settings.captionsFontSize = max(16, session.settings.captionsFontSize - 2)
                } label: {
                    Text(verbatim: "A")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("A-")

                Rectangle()
                    .fill(Color.primary.opacity(0.10))
                    .frame(width: 1, height: 16)

                Button {
                    session.settings.captionsFontSize = min(40, session.settings.captionsFontSize + 2)
                } label: {
                    Text(verbatim: "A")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("A+")
            }
            .foregroundStyle(.secondary)
            .background(Color.primary.opacity(0.06), in: Capsule())

            Spacer(minLength: 4)

            // Primary Start / Stop luminous pill
            Button(action: onStartRequested) {
                HStack(spacing: 9) {
                    if session.isStartingOrStopping {
                        ProgressView()
                            .tint(.white)
                            .controlSize(.small)
                        if session.loadingStatus != nil {
                            Text(tr("加载中…", en: "Loading...", in: l))
                                .font(.subheadline.weight(.semibold))
                        }
                    } else if session.isRecording {
                        LiveWaveformBars(level: meter.micLevel, isActive: true, tint: .white)
                        Text(clockText(meter.elapsedSeconds))
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                        Image(systemName: "stop.fill")
                            .font(.caption.weight(.bold))
                    } else {
                        Image(systemName: session.settings.audioSource.symbolName)
                            .font(.body.weight(.semibold))
                        Text(session.settings.translatorEngine == .off
                             ? tr("开始转录", en: "Transcribe", in: l)
                             : tr("开始转译", en: "Start Live", in: l))
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            .buttonStyle(AuroraPrimaryButtonStyle(isRecording: session.isRecording, compact: compact))
            .disabled(session.isStartingOrStopping || session.isImporting)

            Spacer(minLength: 4)

            // Right utility button: Voice Isolation while mic-recording, or Live settings otherwise
            if session.isRecording && session.settings.audioSource == .microphone {
                GlassIconButton(
                    systemName: session.micIsolation == .voiceIsolation ? "mic.badge.plus" : "waveform.badge.mic",
                    tint: session.micIsolation == .voiceIsolation ? .jade : .primary,
                    size: 38
                ) {
                    session.promptVoiceIsolation()
                }
            } else {
                GlassIconButton(systemName: "slider.horizontal.3", tint: .secondary, size: 38, action: onOpenSettings)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .glassCapsule(interactive: false)
        .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
        .frame(maxWidth: 560)
    }
}
