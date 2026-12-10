import ActivityKit
import Foundation

/// Shared ActivityKit attributes compiled into both the main Glose app and the Dynamic Island Widget Extension.
struct GloseLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var primaryText: String
        var secondaryText: String
        var isTranslating: Bool
        var engineBadge: String
        var isBackgroundApple: Bool
        var startedAt: Date
    }

    var sessionID: String
}
