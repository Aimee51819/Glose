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
            // Font size quick adjust
            HStack(spacing: 4) {
                Button {
                    session.settings.captionsFontSize = max(16, session.settings.captionsFontSize - 2)
                } label: {
                    Text("A-")
                        .font(.caption.weight(.semibold))
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)

                Button {
                    session.settings.captionsFontSize = min(40, session.settings.captionsFontSize + 2)
                } label: {
                    Text("A+")
                        .font(.caption.weight(.semibold))
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 4)

            // Primary Start / Stop tactile pill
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
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 18 : 22)
                .padding(.vertical, compact ? 10 : 12)
                .background(session.isRecording ? Color.red : Color.jade, in: Capsule())
                .shadow(color: (session.isRecording ? Color.red : Color.jade).opacity(0.30), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .disabled(session.isStartingOrStopping || session.isImporting)

            Spacer(minLength: 4)

            // Right utility button: Voice Isolation while mic-recording, or clear Settings button otherwise
            if session.isRecording && session.settings.audioSource == .microphone {
                Button {
                    session.promptVoiceIsolation()
                } label: {
                    Image(systemName: session.micIsolation == .voiceIsolation ? "mic.badge.plus" : "waveform.badge.mic")
                        .font(.body.weight(.medium))
                        .foregroundStyle(session.micIsolation == .voiceIsolation ? Color.jade : Color.primary)
                        .frame(width: 36, height: 36)
                        .background(
                            session.micIsolation == .voiceIsolation ? Color.jade.opacity(0.16) : Color.primary.opacity(0.06),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
            } else {
                Button(action: onOpenSettings) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 36)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
    }
}
