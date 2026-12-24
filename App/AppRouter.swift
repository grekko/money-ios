@preconcurrency import HotwireNative
import MoneyKit
import SwiftUI
import UIKit
import WebKit

/// Owns the window's root: the Tab Bar (spec SB-1), its tabs as Money's top navigation reports them (SB-10, SB-11),
/// a link to a tab's page in that tab (SB-13), and the preload of the other tabs after sign-in (SB-12); or the Login
/// screen in its place while there is no session (SB-9, ADR 0005).
@MainActor
final class AppRouter: NSObject, @preconcurrency NavigatorDelegate {
    static let shared = AppRouter()

    private var window: UIWindow?
    private var tabBar: TabBarController?
    private var submitting: Visitable?
    /// A push's or widget's page, until a signed-in page has rendered: a Login in between (a cold launch, a session
    /// that ended) keeps it for the Tab Bar after the sign-in (PR-4, DW-10).
    private var pendingPath: String?
    private var preloader = TabPreloader()

    /// `path`: the page of the widget or push tap that launched the app, so no other tab's page loads before it.
    func attach(_ window: UIWindow, opening path: String?) {
        self.window = window
        if let path { pendingPath = path }
        startTabBar()
    }

    /// The "Widget access missing" tap (DW-5): the Widget access screen over whatever is showing, once.
    func showWidgetAccess() {
        // One turn later: a root view controller set a moment ago isn't in the window yet.
        DispatchQueue.main.async { [self] in
            guard let top = topController(), !(top is WidgetAccessController) else { return }
            top.present(WidgetAccessController(rootView: WidgetAccessView()), animated: true)
        }
    }

    /// A push's or widget tap's page, in the tab it belongs to.
    func open(path: String) {
        pendingPath = path
        closeSheet { [weak self] tabBar in
            if !tabBar.show(path: path) { self?.pendingPath = nil }  // nothing will render to use it up
        }
    }

    /// Closes a sheet over the Tab Bar, then does `then`. A route waits for it to be gone: while it closes, Hotwire
    /// takes a route for one out of a modal, so it pushes the page over the tab's old one, and that one, appearing,
    /// loads itself again and cancels the new page's visit (`open(path:)`; `.showInTab` for a tab that isn't a
    /// `replace_root`). `.selectTab` routes nothing: without this the sheet would stay open over the selected tab.
    private func closeSheet(then: @escaping (TabBarController) -> Void) {
        guard let tabBar else { return }
        guard tabBar.presentedViewController != nil else { return then(tabBar) }
        tabBar.dismiss(animated: false) { then(tabBar) }
    }

    /// A new Tab Bar with a new preload, at launch and after each sign-in: only the selected tab starts (SB-12), at the
    /// pending page when there is one.
    private func startTabBar() {
        preloader = TabPreloader()
        let tabBar = TabBarController(MoneyTab.stored(in: .standard), navigatorDelegate: self)
        self.tabBar = tabBar
        window?.rootViewController = tabBar
        if let pendingPath { tabBar.show(path: pendingPath) }
        tabBar.startSelected()
    }

    /// The Login screen takes over the window: Money sent a page to its Login (no session at launch, or it ended).
    /// Once; a sheet over the Tab Bar goes with it, so the Widget access sheet comes back over the Login (DW-5).
    private func showLogin() {
        guard !(window?.rootViewController is LoginViewController) else { return }
        log.info("Login screen")
        let widgetAccess = topController() is WidgetAccessController
        tabBar?.dismiss(animated: false)
        tabBar = nil
        submitting = nil
        window?.rootViewController = LoginViewController { [weak self] in self?.startTabBar() }
        if widgetAccess { showWidgetAccess() }
    }

    private func topController() -> UIViewController? {
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    /// The page script's message from a tab's web view: a changed list is stored and rebuilds the tab bar (SB-11).
    func navArrived(_ body: Any, from webView: WKWebView?) {
        guard let tabBar, tabBar.key(of: webView) != nil,
              let tabs = MoneyTab.list(message: body, base: AppConfig.base), tabs != tabBar.moneyTabs else { return }
        log.info("Tabs: \(tabs.map(\.path).joined(separator: " "), privacy: .public)")
        MoneyTab.store(tabs, in: .standard)
        tabBar.update(tabs)
        tabBar.startSelected()
        preloadNext()
    }

    /// Every page a Tab Bar page renders, in a tab or a sheet. Money's Login brings the Login screen (SB-9): a cold
    /// start, a session that ended, a Turbo visit or a form in a sheet all end up there, so a tab never shows it. Any
    /// other page lets the preload go on (SB-12) and uses up the pending page.
    func rendered(_ page: UIViewController, path: String) {
        guard let tabBar, tabBar.owns(page) else { return }
        guard MoneyTab.signedIn(path: path) else { return showLogin() }
        pendingPath = nil
        guard let key = tabBar.key(of: page) else { return }
        Registrar.shared.signedInPageLoaded()
        preloader.pageRendered(in: key)
        preloadNext()
    }

    /// Starts the next tab without a page in the background, one at a time (SB-12).
    private func preloadNext() {
        guard let tabBar,
              let key = preloader.next(tabs: tabBar.moneyTabs, selected: tabBar.currentKey, loaded: tabBar.loadedKeys)
        else { return }
        log.info("Preloading tab \(key, privacy: .public)")
        tabBar.start(key)
    }

    // MARK: NavigatorDelegate

    /// A link to another tab's page selects that tab and shows the page there (SB-13); every other page stays in the
    /// tab it was opened from (SB-5). Why each route: `ProposalRoute` (MoneyKit).
    func handle(proposal: VisitProposal, from navigator: Navigator) -> ProposalResult {
        guard let tabBar else { return .accept }
        let from = tabBar.key(of: navigator)
        if from != nil, LinkPolicy.isLogin(proposal.url, base: AppConfig.base) {
            DispatchQueue.main.async { [weak self] in self?.showLogin() }
            return .reject
        }
        let tops = tabBar.navigators.compactMapValues {
            ($0.rootViewController.topViewController as? Visitable)?.currentVisitableURL
        }
        switch ProposalRoute(url: proposal.url, from: from, modal: proposal.context == .modal,
                             refresh: proposal.presentation == .refresh, tabs: tabBar.moneyTabs, tops: tops,
                             base: AppConfig.base) {
        case .accept:
            preloader.visitStarted(in: from)
            // A replace visit (every link in Money) shows the old page until the next has rendered, not Hotwire's
            // blank one with a spinner (ADR 0002).
            let previous = navigator.rootViewController.topViewController as? Visitable
            guard PageSwap.keepsOldPage(replace: proposal.options.action == .replace, modal: proposal.context == .modal,
                                        previous: previous?.currentVisitableURL), let previous else { return .accept }
            return .acceptCustom(PageViewController(url: proposal.url, replacing: previous.visitableViewController))
        case let .showInTab(key):
            DispatchQueue.main.async { [weak self] in
                self?.closeSheet { tabBar in  // a link in a sheet
                    tabBar.navigators[key]?.route(proposal.url)  // the tab's own page replaces its stack (path configuration)
                    tabBar.select(key)  // after the route, so the tab's first show finds its page, not its own first
                }
            }
            return .reject
        case let .selectTab(key):
            DispatchQueue.main.async { [weak self] in self?.closeSheet { $0.select(key) } }
            return .reject
        }
    }

    /// Turbo's progress bar is the browser's; in the app a submit shows the native spinner.
    func formSubmissionDidStart(to url: URL) {
        submitting = tabBar?.activeNavigator.activeNavigationController.topViewController as? Visitable
        submitting?.showVisitableActivityIndicator()
    }

    func formSubmissionDidFinish(at url: URL) {
        submitting?.hideVisitableActivityIndicator()
        submitting = nil
    }

    /// SB-6: "Can't reach Money" with "Try again", never a blank page.
    func visitableDidFailRequest(_ visitable: Visitable, error: HotwireNativeError, retryHandler: RetryBlock?) {
        log.info("Page failed: \(error.localizedDescription, privacy: .public)")
        let key = tabBar?.key(of: visitable.visitableViewController)
        preloader.visitFailed(in: key)
        ConnectionErrorView.present(on: visitable.visitableViewController, retry: retryHandler.map { retry in
            { [weak self] in
                self?.preloader.visitStarted(in: key)  // no preload next to the retry
                retry()
            }
        })
        preloadNext()
    }
}

/// The Widget access sheet; the presenter looks for this type to show only one.
final class WidgetAccessController: UIHostingController<WidgetAccessView> {}

/// Decides every route with MoneyKit's LinkPolicy. Hotwire already navigates every URL on Money's host; this adds:
/// other sites open in Safari rather than in the app, unsafe schemes stay put, and Money's host on another scheme or
/// port counts as external.
struct LinkPolicyRouteHandler: RouteDecisionHandler {
    let name = "link-policy"

    func matches(proposal: VisitProposal, configuration: Navigator.Configuration) -> Bool { true }

    func handle(proposal: VisitProposal, configuration: Navigator.Configuration, navigator: Navigating) -> Router.Decision {
        let url = proposal.url
        switch AppConfig.destination(of: url) {
        case .app:
            return .navigate
        case .external:
            if LinkPolicy.opensOutside(url) {
                MainActor.assumeIsolated { UIApplication.shared.open(url) }
            }
        }
        return .cancel
    }
}
