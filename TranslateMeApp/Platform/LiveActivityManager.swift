import ActivityKit
import Foundation
import UIKit

/// Manages the iOS Dynamic Island & Lock Screen Live Activity during live transcription/translation.
/// - Automatically starts when live transcription begins so backgrounding immediately shows Dynamic Island.
/// - Displays live translation when translation is active, or live speech transcription when translation is off.
/// - Updates are serialized (one in flight, always the newest state, never a stale one landing last) and paced:
///   one per second in the foreground, every 5 s in the background, slower while the system stops applying them
///   (it silently drops background updates past its budget — the Dynamic Island froze).
/// - A watchdog recreates the activity when the system ended / dismissed it or marked it stale, or when an update
///   hangs, while recording continues.
@MainActor
final class LiveActivityManager {
    private var currentActivity: Activity<GloseLiveActivityAttributes>?
    private var lastUpdateAt: Date = .distantPast
    private var lastSentState: GloseLiveActivityAttributes.ContentState?
    private var pendingUpdateTask: Task<Void, Never>?
    /// Newest state not yet sent; the single sender always takes the latest.
    private var queuedState: GloseLiveActivityAttributes.ContentState?
    private var sending = false
    private var sendStartedAt: Date?
    private var stateObserver: Task<Void, Never>?
    private static let minimumInterval: TimeInterval = 1.0
    private static let hungUpdateSeconds: TimeInterval = 8
    /// Background: iOS budgets an app's Live Activity updates there (an hourly budget shared with high-priority
    /// ActivityKit pushes, across sessions). Past it `update` still returns at once but the system silently drops
    /// it — the Dynamic Island froze; foreground updates aren't budgeted. The session sends finished sentences
    /// only in the background; here at most one per 5 s, and without the system's acknowledgement
    /// (`contentUpdates`) for 3 updates the interval doubles (up to 60 s), speeding up again once applied.
    private static let backgroundInterval: TimeInterval = 5.0
    private static let maxInterval: TimeInterval = 60
    private var throttledInterval: TimeInterval = 0
    private var sentSinceAck = 0
    private var ackObserver: Task<Void, Never>?

    private var currentInterval: TimeInterval {
        let base = UIApplication.shared.applicationState == .background ? Self.backgroundInterval : Self.minimumInterval
        return max(base, throttledInterval)
    }

    private func noteAck() {
        sentSinceAck = 0
        if throttledInterval > 0 {
            throttledInterval /= 1.5
            if throttledInterval < Self.backgroundInterval { throttledInterval = 0 }
        }
    }

    private func noteSent() {
        sentSinceAck += 1
        if sentSinceAck >= 3 {
            throttledInterval = min(Self.maxInterval, max(Self.backgroundInterval, currentInterval) * 2)
            sentSinceAck = 0
            #if DEBUG
            Self.log(String(format: "no acknowledgement for 3 updates: interval %.1f s", throttledInterval))
            #endif
        }
    }
    #if DEBUG
    // Diagnostics: every update, the system's content acknowledgements and a heartbeat (LIVE_ACTIVITY …).
    private var updateCount = 0
    private var handleCount = 0
    private var ackCount = 0
    private var lastAckAt: Date?
    private var contentObserver: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private static func log(_ text: String) {
        let app = UIApplication.shared.applicationState == .background ? "bg" : "fg"
        print(String(format: "LIVE_ACTIVITY %.1f [%@] %@", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 100000), app, text))
    }
    #endif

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
        #if DEBUG
        handleCount += 1
        #endif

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

        // Watchdog: an update that never returns means ActivityKit stopped taking this activity's updates.
        if sending, let started = sendStartedAt, Date().timeIntervalSince(started) > Self.hungUpdateSeconds {
            #if DEBUG
            print("LIVE_ACTIVITY update hung for \(Int(Date().timeIntervalSince(started))) s: recreating the activity")
            #endif
            restartActivity(with: state)
            return
        }

        if currentActivity == nil || currentActivity?.activityState != .active {
            startActivity(initialState: state)
            return
        }

        if state == lastSentState && queuedState == nil {
            return
        }
        queuedState = state
        scheduleSend()
    }

    /// Sends the newest queued state when no update is in flight and the pacing interval has passed.
    private func scheduleSend() {
        guard !sending, queuedState != nil, pendingUpdateTask == nil else { return }
        let wait = currentInterval - Date().timeIntervalSince(lastUpdateAt)
        if wait > 0 {
            pendingUpdateTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                guard let self, !Task.isCancelled else { return }
                self.pendingUpdateTask = nil
                self.scheduleSend()
            }
            return
        }
        guard let state = queuedState, let activity = currentActivity, activity.activityState == .active else { return }
        queuedState = nil
        guard state != lastSentState else { return }
        sending = true
        sendStartedAt = Date()
        lastSentState = state
        lastUpdateAt = Date()
        noteSent()
        #if DEBUG
        updateCount += 1
        let number = updateCount
        #endif
        Task { [weak self] in
            await activity.update(ActivityContent(state: state, staleDate: nil))
            guard let self else { return }
            #if DEBUG
            let took = self.sendStartedAt.map { Date().timeIntervalSince($0) * 1000 } ?? -1
            Self.log(String(format: "update #%d took=%.0fms len=%d state=%@ text=%@", number, took,
                            state.primaryText.count, "\(activity.activityState)", String(state.primaryText.suffix(24))))
            #endif
            // Ignore completions from an activity that was replaced meanwhile.
            guard self.currentActivity?.id == activity.id else { return }
            self.sending = false
            self.sendStartedAt = nil
            self.scheduleSend()
        }
    }

    private func restartActivity(with state: GloseLiveActivityAttributes.ContentState) {
        let old = currentActivity
        currentActivity = nil
        sending = false
        sendStartedAt = nil
        queuedState = nil
        if let old { Task { await old.end(nil, dismissalPolicy: .immediate) } }
        startActivity(initialState: state)
    }

    /// Recreates the activity if the system ends, dismisses or stales it while recording.
    private func observe(_ activity: Activity<GloseLiveActivityAttributes>) {
        stateObserver?.cancel()
        stateObserver = Task { [weak self] in
            for await state in activity.activityStateUpdates {
                guard let self, !Task.isCancelled else { return }
                #if DEBUG
                Self.log("activity state -> \(state)")
                #endif
                guard self.currentActivity?.id == activity.id else { return }
                if state != .active, let last = self.queuedState ?? self.lastSentState {
                    #if DEBUG
                    print("LIVE_ACTIVITY state \(state): recreating the activity")
                    #endif
                    self.restartActivity(with: last)
                    return
                }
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
            observe(activity)
            sentSinceAck = 0
            ackObserver?.cancel()
            ackObserver = Task { [weak self] in
                for await _ in activity.contentUpdates {
                    guard let self, self.currentActivity?.id == activity.id else { return }
                    self.noteAck()
                }
            }
            #if DEBUG
            Self.log("started activity \(activity.id.prefix(8)) frequentPushes=\(ActivityAuthorizationInfo().frequentPushesEnabled)")
            contentObserver?.cancel()
            contentObserver = Task { [weak self] in
                for await _ in activity.contentUpdates {
                    guard let self else { return }
                    self.ackCount += 1
                    self.lastAckAt = Date()
                }
            }
            heartbeat?.cancel()
            heartbeat = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(15))
                    guard let self, let a = self.currentActivity else { return }
                    let ackAge = self.lastAckAt.map { String(format: "%.0fs", Date().timeIntervalSince($0)) } ?? "never"
                    Self.log("heartbeat activity=\(a.id.prefix(8)) state=\(a.activityState) handled=\(self.handleCount) sent=\(self.updateCount) acks=\(self.ackCount) lastAck=\(ackAge) sending=\(self.sending) queued=\(self.queuedState != nil) all=\(Activity<GloseLiveActivityAttributes>.activities.count)")
                }
            }
            #endif
        } catch {
            // Silently ignore if Dynamic Island / Live Activities are disabled by user or unsupported on device.
            #if DEBUG
            Self.log("request failed: \(error)")
            #endif
        }
    }

    func endActivity() {
        pendingUpdateTask?.cancel()
        pendingUpdateTask = nil
        ackObserver?.cancel()
        ackObserver = nil
        throttledInterval = 0
        sentSinceAck = 0
        stateObserver?.cancel()
        stateObserver = nil
        lastSentState = nil
        queuedState = nil
        sending = false
        sendStartedAt = nil
        currentActivity = nil
        // End every activity of ours, not only the tracked one: a recreated (watchdog) or orphaned activity
        // must not stay on the Lock Screen / Dynamic Island after transcription stops.
        for activity in Activity<GloseLiveActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// Ends leftovers when nothing is recording (app returned to the foreground).
    func endIfIdle(isRecording: Bool) {
        guard !isRecording, !Activity<GloseLiveActivityAttributes>.activities.isEmpty else { return }
        endActivity()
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
