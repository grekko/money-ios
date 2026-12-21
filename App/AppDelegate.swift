@preconcurrency import HotwireNative
import MoneyKit
import OSLog
import UIKit
import UserNotifications

let log = Logger(subsystem: "de.grekko.money-ios", category: "app")

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        #if DEBUG
        Hotwire.config.debugLoggingEnabled = true
        #endif
        DebugHooks.run()
        WidgetKeychain.removeRetiredItems()
        // Set before launch finishes, so the tap that launched the app reaches it (spec PR-3).
        UNUserNotificationCenter.current().delegate = self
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
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            let path = PushLink.path(userInfo: response.notification.request.content.userInfo)
            log.info("Push tapped: \(path, privacy: .public)")
            AppRouter.shared.open(path: path)
        }
        completionHandler()
    }
}
