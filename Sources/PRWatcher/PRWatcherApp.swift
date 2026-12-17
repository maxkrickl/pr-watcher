import AppKit
import SwiftUI
import UserNotifications

@main
struct PRWatcherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            OverlayView(store: appDelegate.store, ui: appDelegate.overlayState)
        } label: {
            MenuBarLabel(store: appDelegate.store)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let store = PRStore()
    let overlayState = OverlayState()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The bundle's LSUIElement hides the Dock icon; this covers `swift run`, which has no Info.plist.
        NSApp.setActivationPolicy(.accessory)
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().delegate = self
        }
        store.start()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let url = (info[Notifier.urlKey] as? String).flatMap(URL.init(string:))
        let pullRequestID = info[Notifier.pullRequestIDKey] as? String
        Task { @MainActor in
            if let url { NSWorkspace.shared.open(url) }
            if let pullRequestID { self.store.markSeen(pullRequestID: pullRequestID) }
        }
        completionHandler()
    }

    // Without this, banners are suppressed while the overlay is open, because the app is then frontmost.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}
