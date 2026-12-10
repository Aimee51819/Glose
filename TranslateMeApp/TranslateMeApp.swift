import SwiftUI
import TranslateCore
import Translation
import UIKit

@main
struct TranslateMeApp: App {
    @UIApplicationDelegateAdaptor(TranslateMeAppDelegate.self) private var appDelegate
    @StateObject private var session: TranslateSession
    @ObservedObject private var orientation = AppOrientationController.shared
    @State private var selectedTab: AppTab = .live
    @State private var backgroundDownloadTaskID: UIBackgroundTaskIdentifier = .invalid
    private let microphone = IOSMicrophoneCapture()
    private let systemAudio = IOSSystemAudioCapture()
    private let liveActivity = LiveActivityManager()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        if ScreenshotCaptureRunner.isEnabled {
            let demoRoot = FileManager.default.temporaryDirectory.appendingPathComponent("ScreenshotDemoStore", isDirectory: true)
            let s = TranslateSession(store: TranslateStore(rootURL: demoRoot), isScreenshotDemoMode: true)
            _session = StateObject(wrappedValue: s)
            return
        }
        #endif
        let s = TranslateSession()
        _session = StateObject(wrappedValue: s)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                // Hidden ReplayKit picker host enables 1-tap system broadcast sheet on iOS/iPadOS 18-26.
                HiddenBroadcastPickerHost(capture: systemAudio)
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
                    .opacity(0.001)

                RootNavigationView(session: session, selectedTab: $selectedTab)
                    .id(session.lang.isRTL)

                if !session.isCinemaModePresented {
                    AppleTranslationBridgeHostView(bridge: session.appleTranslationBridge)
                }
            }
            .tint(.jade)
            .environment(\.locale, Locale(identifier: session.lang.localeIdentifier))
            .environment(\.layoutDirection, session.lang.isRTL ? .rightToLeft : .leftToRight)
            .onAppear {
                applyLayoutDirection(isRTL: session.lang.isRTL)
                session.microphone = microphone
                session.systemAudio = systemAudio
                session.onLiveActivityUpdate = { [liveActivity] isActive, primary, secondary, isTranslating, badge, isBgApple, startedAt in
                    liveActivity.handleUpdate(
                        isActive: isActive,
                        primaryText: primary,
                        secondaryText: secondary,
                        isTranslating: isTranslating,
                        engineBadge: badge,
                        isBackgroundApple: isBgApple,
                        startedAt: startedAt
                    )
                }
                configureStageManagerWindowLimits()
                updateIdleTimer()
                DispatchQueue.main.async {
                    WindowKeyboardDismissController.shared.installOnAllWindows()
                }
                #if DEBUG
                ScreenshotCaptureRunner.runIfEnabled(session: session, setTab: { selectedTab = $0 })
                #endif
            }
            .onOpenURL { url in
                session.stageIncomingAudioFile(url)
            }
            .onChange(of: session.lang.isRTL) { _, isRTL in
                applyLayoutDirection(isRTL: isRTL)
                DispatchQueue.main.async {
                    applyLayoutDirection(isRTL: isRTL)
                    WindowKeyboardDismissController.shared.installOnAllWindows()
                }
            }
            .onChange(of: session.shouldPreventScreenSleep) { _, _ in
                updateIdleTimer()
            }
            .onChange(of: orientation.isCinemaModeActive) { _, _ in
                updateIdleTimer()
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background:
                    if session.nemotronDownloading || session.hyMTDownloading {
                        beginDownloadBackgroundTask()
                    }
                    session.handleDidEnterBackground()
                    UIApplication.shared.isIdleTimerDisabled = false
                case .active:
                    endDownloadBackgroundTask()
                    session.handleDidBecomeActive()
                    updateIdleTimer()
                    applyLayoutDirection(isRTL: session.lang.isRTL)
                    WindowKeyboardDismissController.shared.installOnAllWindows()
                case .inactive:
                    break
                @unknown default:
                    break
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                session.handleMemoryWarning()
            }
        }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = session.shouldPreventScreenSleep || orientation.isCinemaModeActive
    }

    /// Synchronizes UIKit semanticContentAttribute on windows & root views so switching
    /// between Arabic (RTL) and LTR languages immediately restores non-mirrored text and layout.
    private func applyLayoutDirection(isRTL: Bool) {
        let attr: UISemanticContentAttribute = isRTL ? .forceRightToLeft : .forceLeftToRight
        UIView.appearance().semanticContentAttribute = attr
        UINavigationBar.appearance().semanticContentAttribute = attr
        UITabBar.appearance().semanticContentAttribute = attr
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.semanticContentAttribute = attr
                window.rootViewController?.view.semanticContentAttribute = attr
                window.setNeedsLayout()
                window.layoutIfNeeded()
            }
        }
    }

    private func beginDownloadBackgroundTask() {
        endDownloadBackgroundTask()
        backgroundDownloadTaskID = UIApplication.shared.beginBackgroundTask(withName: "GloseModelDownload") {
            endDownloadBackgroundTask()
        }
    }

    private func endDownloadBackgroundTask() {
        guard backgroundDownloadTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundDownloadTaskID)
        backgroundDownloadTaskID = .invalid
    }

    private func configureStageManagerWindowLimits() {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene {
                windowScene.sizeRestrictions?.minimumSize = CGSize(width: 320, height: 220)
            }
        }
    }
}

/// Directly observes `AppleTranslationHostBridge` so SwiftUI reliably fires `.translationTask`
/// and presents Apple's native offline language-pack download sheet when `configuration` changes.
struct AppleTranslationBridgeHostView: View {
    @ObservedObject var bridge: AppleTranslationHostBridge

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .translationTask(bridge.configuration) { translationSession in
                await bridge.handleSession(translationSession)
            }
    }
}
