@preconcurrency import HotwireNative
import MoneyKit
import SwiftUI
import UIKit
import WebKit

/// Owns the window's root: the Tab Bar (spec SB-1), its tabs as Money's top navigation reports them (SB-10, SB-11),
/// a link to a tab's page in that tab (SB-13), and the preload of the other tabs after sign-in (SB-12).
@MainActor
final class AppRouter: NSObject, @preconcurrency NavigatorDelegate {
    static let shared = AppRouter()

    private var window: UIWindow?
    private var tabBar: TabBarController?
    private var submitting: Visitable?
    /// A push's page that arrived before the Tab Bar existed (the tap that launched the app).
    private var pendingPath: String?
    private var preloader = TabPreloader()
    private var loginTabs = LoginTabs()

    func attach(_ window: UIWindow) {
        self.window = window
        startTabBar()
        if let path = pendingPath { pendingPath = nil; open(path: path) }
    }

    /// The "Widget access missing" tap (DW-5): the Widget access screen over whatever is showing, once.
    func showWidgetAccess() {
        // One turn later: a root view controller set a moment ago isn't in the window yet.
        DispatchQueue.main.async { [self] in
            guard var top = window?.rootViewController else { return }
            while let presented = top.presentedViewController {
                if presented is WidgetAccessController { return }
                top = presented
            }
            top.present(WidgetAccessController(rootView: WidgetAccessView()), animated: true)
        }
    }

    /// A widget tap's page, in the tab it belongs to.
    func open(path: String) {
        guard let tabBar else { return pendingPath = path }
        tabBar.show(path: path)
    }

    private func startTabBar() {
        let tabBar = TabBarController(MoneyTab.stored(in: .standard), navigatorDelegate: self)
        self.tabBar = tabBar
        window?.rootViewController = tabBar
        tabBar.startSelected()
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

    /// Every page a tab renders. A sign-in in one tab loads the others that showed the Login at their own page (SB-9;
    /// not `reload()`: their page is the Login's URL). A page other than the Login lets the preload go on (SB-12),
    /// which skips those tabs: they have a page.
    func rendered(_ page: UIViewController, path: String) {
        guard let tabBar, let key = tabBar.key(of: page) else { return }
        for stale in loginTabs.rendered(path, in: key) {
            if let tab = tabBar.moneyTabs.first(where: { $0.path == stale }) {
                tabBar.navigators[stale]?.route(tab.url(base: AppConfig.base))
            }
        }
        guard MoneyTab.signedIn(path: path) else { return }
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
        let tops = tabBar.navigators.compactMapValues {
            ($0.rootViewController.topViewController as? Visitable)?.currentVisitableURL
        }
        switch ProposalRoute(url: proposal.url, from: from, modal: proposal.context == .modal,
                             refresh: proposal.presentation == .refresh, tabs: tabBar.moneyTabs, tops: tops,
                             base: AppConfig.base) {
        case .accept:
            preloader.visitStarted(in: from)
            // A replace visit (every link in Money) shows the old page until the next has rendered, not Hotwire's
            // blank one with a spinner (ADR 0002). Never the Login's.
            let previous = navigator.rootViewController.topViewController as? Visitable
            guard PageSwap.keepsOldPage(replace: proposal.options.action == .replace, modal: proposal.context == .modal,
                                        previous: previous?.currentVisitableURL), let previous else { return .accept }
            return .acceptCustom(PageViewController(url: proposal.url, replacing: previous.visitableViewController))
        case let .showInTab(key):
            DispatchQueue.main.async { [weak tabBar] in
                tabBar?.navigators[key]?.route(proposal.url)  // the tab's own page replaces its stack (path configuration)
                tabBar?.select(key)  // after the route, so the tab's first show finds its page, not its own first
            }
            return .reject
        case let .selectTab(key):
            DispatchQueue.main.async { [weak tabBar] in tabBar?.select(key) }
            return .reject
        }
    }

    /// Turbo's progress bar is the browser's; in the app a submit (the Login) shows the native spinner.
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
