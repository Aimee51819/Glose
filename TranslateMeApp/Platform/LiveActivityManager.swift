import ActivityKit
import Foundation

/// Manages the iOS Dynamic Island & Lock Screen Live Activity during live transcription/translation.
/// - Automatically starts when live transcription begins so backgrounding immediately shows Dynamic Island.
/// - Displays live translation when translation is active, or live speech transcription when translation is off.
/// - Throttles rapid partial updates to keep ActivityKit responsive and battery-friendly.
@MainActor
final class LiveActivityManager {
    private var currentActivity: Activity<GloseLiveActivityAttributes>?
    private var lastUpdateAt: Date = .distantPast
    private var lastSentState: GloseLiveActivityAttributes.ContentState?
    private var pendingUpdateTask: Task<Void, Never>?

    init() {
        cleanupOrphanedActivities()
    }

    func cleanupOrphanedActivities() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        for activity in Activity<GloseLiveActivityAttributes>.activities {
            Task {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func handleUpdate(
        isActive: Bool,
        primaryText: String,
        secondaryText: String,
        isTranslating: Bool,
        engineBadge: String,
        isBackgroundApple: Bool,
        startedAt: Date
    ) {
        guard isActive else {
            endActivity()
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let trimmedPrimary = Self.rollingTailSnippet(primaryText, maxVisualUnits: 92)
        let trimmedSecondary = Self.rollingTailSnippet(secondaryText, maxVisualUnits: 56)
        let state = GloseLiveActivityAttributes.ContentState(
            primaryText: trimmedPrimary,
            secondaryText: trimmedSecondary,
            isTranslating: isTranslating,
            engineBadge: engineBadge,
            isBackgroundApple: isBackgroundApple,
            startedAt: startedAt
        )

        if currentActivity == nil || currentActivity?.activityState != .active {
            startActivity(initialState: state)
            return
        }

        if state == lastSentState {
            return
        }

        let now = Date()
        let elapsed = now.timeIntervalSince(lastUpdateAt)
        let modeChanged = (lastSentState?.isTranslating != state.isTranslating)
            || (lastSentState?.engineBadge != state.engineBadge)
            || (lastSentState?.isBackgroundApple != state.isBackgroundApple)

        if modeChanged || elapsed >= 0.45 {
            pushNow(state)
        } else {
            pendingUpdateTask?.cancel()
            let delay = max(0.08, 0.45 - elapsed)
            pendingUpdateTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard let self, !Task.isCancelled else { return }
                self.pushNow(state)
            }
        }
    }

    private func startActivity(initialState: GloseLiveActivityAttributes.ContentState) {
        pendingUpdateTask?.cancel()
        pendingUpdateTask = nil
        let attributes = GloseLiveActivityAttributes(sessionID: UUID().uuidString)
        let content = ActivityContent(state: initialState, staleDate: nil)
        do {
            let activity = try Activity<GloseLiveActivityAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            currentActivity = activity
            lastSentState = initialState
            lastUpdateAt = Date()
        } catch {
            // Silently ignore if Dynamic Island / Live Activities are disabled by user or unsupported on device.
        }
    }

    private func pushNow(_ state: GloseLiveActivityAttributes.ContentState) {
        pendingUpdateTask?.cancel()
        pendingUpdateTask = nil
        guard let activity = currentActivity, activity.activityState == .active else { return }
        lastSentState = state
        lastUpdateAt = Date()
        let content = ActivityContent(state: state, staleDate: nil)
        Task {
            await activity.update(content)
        }
    }

    func endActivity() {
        pendingUpdateTask?.cancel()
        pendingUpdateTask = nil
        lastSentState = nil
        guard let activity = currentActivity else { return }
        currentActivity = nil
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Keeps a tight rolling tail sized by visual width (CJK/fullwidth = 2 units, Latin = 1 unit)
    /// so text fills the fixed-height Dynamic Island box and rolls forward smoothly instead of jumping or clipping new words.
    private static func rollingTailSnippet(_ raw: String, maxVisualUnits: Int) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "" }

        let totalUnits = cleaned.reduce(0) { $0 + visualUnitWidth($1) }
        guard totalUnits > maxVisualUnits else { return cleaned }

        // Walk backward from the end collecting up to (maxVisualUnits - 2) units (leaving room for leading "…")
        let budget = max(12, maxVisualUnits - 2)
        var used = 0
        var startIdx = cleaned.endIndex
        var idx = cleaned.endIndex
        while idx > cleaned.startIndex {
            let prev = cleaned.index(before: idx)
            let w = visualUnitWidth(cleaned[prev])
            if used + w > budget {
                break
            }
            used += w
            startIdx = prev
            idx = prev
        }

        var tail = String(cleaned[startIdx...])
        // For space-delimited Latin languages, snap forward past a partial leading word if near the start
        if let firstSpace = tail.firstIndex(of: " ") {
            let prefixUnits = tail[..<firstSpace].reduce(0) { $0 + visualUnitWidth($1) }
            if prefixUnits > 0 && prefixUnits <= 14 {
                tail = String(tail[tail.index(after: firstSpace)...])
            }
        }
        return "…" + tail.trimmingCharacters(in: .whitespaces)
    }

    private static func visualUnitWidth(_ ch: Character) -> Int {
        for scalar in ch.unicodeScalars {
            let v = scalar.value
            if (0x1100...0x11FF).contains(v)
                || (0x2E80...0x9FFF).contains(v)
                || (0xAC00...0xD7AF).contains(v)
                || (0xF900...0xFAFF).contains(v)
                || (0xFE10...0xFE6F).contains(v)
                || (0xFF00...0xFF60).contains(v)
                || (0x20000...0x2FA1F).contains(v) {
                return 2
            }
        }
        return 1
    }
}
