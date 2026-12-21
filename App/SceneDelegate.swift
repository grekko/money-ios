@preconcurrency import HotwireNative
import MoneyKit
import UIKit
import WebKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        Self.configureHotwire()
        let window = UIWindow(windowScene: windowScene)
        self.window = window
        // Visible first: a page routed while the window is hidden never appears.
        window.makeKeyAndVisible()
        AppRouter.shared.attach(window)
        // A widget tap that launched the app (DW-5, DW-10): the Tab Bar exists now.
        open(connectionOptions.urlContexts)
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) { open(contexts) }

    private func open(_ contexts: Set<UIOpenURLContext>) {
        if contexts.contains(where: { AppLink.opensWidgetAccess($0.url) }) { AppRouter.shared.showWidgetAccess() }
        if let path = contexts.lazy.compactMap({ AppLink.path(of: $0.url) }).first { AppRouter.shared.open(path: path) }
    }

    private static func configureHotwire() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        // Money hides its own nav only for the `native-nav` token, so an older build keeps its answer (ADR 0001).
        Hotwire.config.applicationUserAgentPrefix = "Money iOS; app-version: \(version); Money-App native-nav/1;"
        Hotwire.config.pathConfiguration.matchQueryStrings = false
        Hotwire.config.makeCustomWebView = { configuration in
            configuration.userContentController.addUserScript(NavScript.script)
            configuration.userContentController.add(NavMessages(), name: NavScript.handlerName)
            let webView = WKWebView(frame: .zero, configuration: configuration)
            #if DEBUG
            webView.isInspectable = true
            #endif
            return webView
        }
        Hotwire.config.defaultViewController = { url in MainActor.assumeIsolated { PageViewController(url: url) } }
        Hotwire.registerRouteDecisionHandlers([LinkPolicyRouteHandler()])
        // The bundled copy first, then Money's own (docs/spec/README.md, "Contract with Money").
        Hotwire.loadPathConfiguration(from: [
            .file(Bundle.main.url(forResource: "path-configuration", withExtension: "json")!),
            .server(AppConfig.base.appending(path: "native/path_configuration/ios_v1.json")),
        ])
    }
}
