import ActivityKit
import SwiftUI
import WidgetKit

@main
struct GloseLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        GloseLiveActivityWidget()
    }
}

struct GloseLiveActivityWidget: Widget {
    private let jadeAccent = Color(red: 0.17, green: 0.80, blue: 0.63)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GloseLiveActivityAttributes.self) { context in
            // Lock Screen / Banner Live Activity
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: context.state.isTranslating ? "translate" : "waveform")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(jadeAccent)
                    Text("Glose")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                    Text(context.state.engineBadge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(jadeAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(jadeAccent.opacity(0.18), in: Capsule())
                    Spacer()
                    Text(context.state.startedAt, style: .timer)
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(minWidth: 42, alignment: .trailing)
                }

                Text(displayText(for: context.state))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(context.state.primaryText.isEmpty ? .white.opacity(0.55) : .white)
                    .lineSpacing(2)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 58, maxHeight: 58, alignment: .topLeading)
                    .clipped()
                    .contentTransition(.identity)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .animation(nil, value: context.state.primaryText)
            .activityBackgroundTint(Color(red: 0.05, green: 0.12, blue: 0.11).opacity(0.92))
            .activitySystemActionForegroundColor(jadeAccent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 5) {
                        Image(systemName: context.state.isTranslating ? "translate" : "waveform")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(jadeAccent)
                        Text("Glose")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 5) {
                        if !context.state.engineBadge.isEmpty {
                            Text(context.state.engineBadge)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(jadeAccent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(jadeAccent.opacity(0.18), in: Capsule())
                        }
                        Text(context.state.startedAt, style: .timer)
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: 40, alignment: .trailing)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    Text(displayText(for: context.state))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(context.state.primaryText.isEmpty ? .white.opacity(0.55) : .white)
                        .lineSpacing(3)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 62, maxHeight: 62, alignment: .topLeading)
                        .clipped()
                        .contentTransition(.identity)
                        .padding(.horizontal, 8)
                        .padding(.top, 4)
                        .padding(.bottom, 6)
                        .animation(nil, value: context.state.primaryText)
                }
            } compactLeading: {
                Image(systemName: context.state.isTranslating ? "translate" : "waveform")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(jadeAccent)
                    .padding(.leading, 2)
            } compactTrailing: {
                Text(context.state.startedAt, style: .timer)
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(jadeAccent)
                    .frame(width: 42, alignment: .trailing)
            } minimal: {
                Image(systemName: context.state.isTranslating ? "translate" : "waveform")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(jadeAccent)
            }
            .keylineTint(jadeAccent)
        }
    }

    private func displayText(for state: GloseLiveActivityAttributes.ContentState) -> String {
        if !state.primaryText.isEmpty {
            return state.primaryText
        }
        return state.isTranslating ? "Listening & Translating…" : "Listening…"
    }
}
