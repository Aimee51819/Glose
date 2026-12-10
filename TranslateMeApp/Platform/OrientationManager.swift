import SwiftUI
import TranslateCore
import UIKit

/// Crash-free orientation controller:
/// - iPad: always supports `.all` (Portrait, Landscape, Stage Manager).
/// - iPhone outside Cinema Mode: strictly locked to `.portrait`.
/// - iPhone inside Cinema Subtitle Mode: unlocks `.allButUpsideDown` (Portrait + Landscape Left/Right),
///   supporting automatic gyroscope rotation when iOS Rotation Lock is OFF, plus manual 1-tap Landscape rotation!
@MainActor
final class AppOrientationController: ObservableObject {
    static let shared = AppOrientationController()

    nonisolated(unsafe) fileprivate static var phoneMaskStorage: UIInterfaceOrientationMask = .portrait

    @Published private(set) var isCinemaModeActive = false
    @Published private(set) var isCurrentlyLandscape = false

    private init() {}

    func enterCinemaMode() {
        isCinemaModeActive = true
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        Self.phoneMaskStorage = .allButUpsideDown
        notifySupportedOrientationsChanged()
        refreshCurrentOrientation()
        // Re-notify once the fullScreenCover hosting controller finishes mounting into the window hierarchy.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard self.isCinemaModeActive else { return }
            self.notifySupportedOrientationsChanged()
            self.refreshCurrentOrientation()
        }
    }

    func toggleManualPhoneLandscape() {
        guard UIDevice.current.userInterfaceIdiom == .phone, isCinemaModeActive else { return }
        Self.phoneMaskStorage = .allButUpsideDown
        refreshCurrentOrientation()
        let nextLandscape = !isCurrentlyLandscape
        let target: UIInterfaceOrientationMask = nextLandscape ? .landscapeRight : .portrait
        isCurrentlyLandscape = nextLandscape
        notifySupportedOrientationsChanged()
        DispatchQueue.main.async {
            self.requestGeometry(target)
        }
    }

    func refreshCurrentOrientation() {
        guard let scene = activeWindowScene else { return }
        isCurrentlyLandscape = scene.interfaceOrientation.isLandscape
    }

    func exitCinemaMode() {
        isCinemaModeActive = false
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        Self.phoneMaskStorage = .portrait
        isCurrentlyLandscape = false
        notifySupportedOrientationsChanged()
        DispatchQueue.main.async {
            self.requestGeometry(.portrait)
        }
    }

    private var activeWindowScene: UIWindowScene? {
        UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
            ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
    }

    private func notifySupportedOrientationsChanged() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
                var presented = window.rootViewController?.presentedViewController
                while let vc = presented {
                    vc.setNeedsUpdateOfSupportedInterfaceOrientations()
                    presented = vc.presentedViewController
                }
            }
        }
    }

    private func requestGeometry(_ target: UIInterfaceOrientationMask) {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            let prefs = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: target)
            windowScene.requestGeometryUpdate(prefs) { _ in }
        }
    }
}

/// Global non-intrusive UIKit tap-outside keyboard dismisser installed on active windows.
/// Tapping any non-text-input area (empty space, labels, cards, form rows, transcript, chat bubbles)
/// immediately dismisses the keyboard across all screens and sheets without blocking buttons or text selection menus.
@MainActor
final class WindowKeyboardDismissController: NSObject, UIGestureRecognizerDelegate {
    static let shared = WindowKeyboardDismissController()
    private var installedWindows = NSHashTable<UIWindow>.weakObjects()

    func installOnAllWindows() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                guard !installedWindows.contains(window) else { continue }
                let tap = UITapGestureRecognizer(target: self, action: #selector(handleWindowTap(_:)))
                tap.cancelsTouchesInView = false
                tap.delegate = self
                window.addGestureRecognizer(tap)
                installedWindows.add(window)
            }
        }
    }

    @objc private func handleWindowTap(_ recognizer: UITapGestureRecognizer) {
        recognizer.view?.endEditing(true)
    }

    nonisolated func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    nonisolated func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        MainActor.assumeIsolated {
            var current: UIView? = touch.view
            while let view = current {
                if view is UITextField || view is UITextView || view is UISearchBar {
                    return false
                }
                let className = NSStringFromClass(type(of: view))
                if className.contains("TextField")
                    || className.contains("TextEditor")
                    || className.contains("EditMenu")
                    || className.contains("Callout")
                    || className.contains("Keyboard")
                {
                    return false
                }
                current = view.superview
            }
            return true
        }
    }
}

final class TranslateMeAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad {
            return .all
        }
        return AppOrientationController.phoneMaskStorage
    }

    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        BackgroundModelDownloadHub.shared.handleBackgroundSessionEvents(
            identifier: identifier,
            completionHandler: completionHandler
        )
    }
}
