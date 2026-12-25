import MoneyKit
import UIKit
import UserNotifications
import WebKit

/// Asks for notification permission after the sign-in and keeps Money's copy of this device's token current (spec
/// PR-1, PR-2). A registration that couldn't be sent waits for the next signed-in page load.
///
/// Each step logs as "Push: …" at `notice`, which the iPhone keeps (`info` is not), so a missing Device row can be
/// traced in Console.app. Never the token itself.
@MainActor
final class Registrar {
    static let shared = Registrar()

    private var state = DeviceRegistration()
    private var keyboardIsClosing = false
    private var keyboardClosed: CheckedContinuation<Void, Never>?

    #if DEBUG
    private let environment = NativeAPI.Environment.sandbox
    #else
    private let environment = NativeAPI.Environment.production
    #endif

    /// Call from launch, or the keyboard closing after the first sign-in is missed. Asking for notifications while it
    /// closes leaves its bar over the tab bar on an iPhone Duo (iOS 27.3). `DeviceRegistration` returns
    /// `.askPermission` once until `permissionFinished`, so at most one wait is pending.
    func watchKeyboard() {
        for (name, closing) in [(UIResponder.keyboardWillHideNotification, true), (UIResponder.keyboardDidHideNotification, false),
                                (UIResponder.keyboardWillShowNotification, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    self.keyboardIsClosing = closing
                    guard !closing else { return }
                    self.keyboardClosed?.resume()
                    self.keyboardClosed = nil
                }
            }
        }
    }

    /// A page rendered with a valid session: ask while undecided, register with APNs until a token arrives, or resend.
    func signedInPageLoaded() {
        Task {
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus
            let action = state.signedInPageLoaded(status.registration)
            log.notice("Push: signed-in page, authorization \(String(describing: status.registration), privacy: .public), \(action.name, privacy: .public)")
            switch action {
            case .none:
                break
            case .askPermission:
                if keyboardIsClosing { await withCheckedContinuation { keyboardClosed = $0 } }
                let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
                log.notice("Push: permission granted: \(granted)")
                if state.permissionFinished(granted: granted) { UIApplication.shared.registerForRemoteNotifications() }
            case .registerForAPNs:
                UIApplication.shared.registerForRemoteNotifications()
            case .send(let token):
                await send(token)
            }
        }
    }

    func didRegister(token: Data) {
        log.notice("Push: APNs token received, \(token.count) bytes")
        guard let token = state.didReceive(token: token) else { return }
        Task { await send(token) }
    }

    private func send(_ first: Data) async {
        var next: Data? = first
        while let token = next {
            let result = await post(AppConfig.api.registerDevice(token: token, environment: environment))
            next = state.sendFinished(token, result)
        }
    }

    /// With the web views' cookies (Money's permanent session cookie); redirects are not followed, so a missing
    /// session shows as a redirect, not as the Login's HTML.
    private func post(_ request: URLRequest) async -> NativeAPI.Result {
        var request = request
        guard let host = request.url?.host() else { return .retry(nil) }
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies().filter {
            let domain = $0.domain.hasPrefix(".") ? String($0.domain.dropFirst()) : $0.domain
            return host == domain || host.hasSuffix("." + domain)
        }
        HTTPCookie.requestHeaderFields(with: cookies).forEach { request.setValue($1, forHTTPHeaderField: $0) }
        request.httpShouldHandleCookies = false
        do {
            let (_, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects())
            let result = AppConfig.api.classify(response as? HTTPURLResponse)
            log.notice("Push: POST /native/devices → \(String(describing: result), privacy: .public)")
            return result
        } catch {
            log.error("Push: POST /native/devices failed: \(error.localizedDescription, privacy: .public)")
            return .retry(nil)
        }
    }
}

private extension DeviceRegistration.Action {
    /// For the log: `send` without its token.
    var name: String {
        switch self {
        case .none: "nothing to do"
        case .askPermission: "asking permission"
        case .registerForAPNs: "registering with APNs"
        case .send: "sending the token"
        }
    }
}

private extension UNAuthorizationStatus {
    var registration: DeviceRegistration.AuthorizationStatus {
        switch self {
        case .notDetermined: .notDetermined
        case .authorized: .authorized
        default: .other
        }
    }
}
