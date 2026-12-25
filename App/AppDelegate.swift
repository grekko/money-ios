@preconcurrency import HotwireNative
import MoneyKit
import OSLog
import UIKit
import UserNotifications

let log = Logger(subsystem: "de.grekko.money-ios", category: "app")

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    /// The tapped push that launched the app: the scene opens its page, and iOS then reports the same tap to `didReceive`.
    static var launchPush: String?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        #if DEBUG
        Hotwire.config.debugLoggingEnabled = true
        #endif
        DebugHooks.run()
        WidgetKeychain.removeRetiredItems()
        // Set before launch finishes, so the tap that launched the app reaches it (spec PR-3).
        UNUserNotificationCenter.current().delegate = self
        Registrar.shared.watchKeyboard()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Registrar.shared.didRegister(token: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        log.error("Push: APNs registration failed: \(error.localizedDescription, privacy: .public)")
    }
}

// Completion-handler variants: the async ones can't take UNNotification across into the main actor.
extension AppDelegate: @preconcurrency UNUserNotificationCenterDelegate {
    /// Reminders show while the app is open, too (PR-4).
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let launched = response.notification.request.identifier == Self.launchPush
        Self.launchPush = nil
        if let path = response.path {
            log.info("Push tapped: \(path, privacy: .public)\(launched ? ", opened at launch" : "", privacy: .public)")
            if !launched { AppRouter.shared.open(path: path) }
        }
        completionHandler()
    }
}

extension UNNotificationResponse {
    /// The page a tap on the push opens (PR-3); nil when it was dismissed.
    var path: String? {
        guard actionIdentifier == UNNotificationDefaultActionIdentifier else { return nil }
        return PushLink.path(userInfo: notification.request.content.userInfo)
    }
}
