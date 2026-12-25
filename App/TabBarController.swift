@preconcurrency import HotwireNative
import MoneyKit
import UIKit
import WebKit

/// The tab bar (spec SB-10, ADR 0001): one tab per link of Money's top navigation, each with its own Navigator, so a
/// tab keeps its page while another shows. Only the selected tab starts at launch, so a cold start meets Money's
/// Login once; the router preloads the others after the first signed-in page. Not Hotwire's `HotwireTabBarController`:
/// it fixes its tabs at creation, and these are rebuilt from the page, keeping each Navigator (depot-ios ADR 0007).
@MainActor
final class TabBarController: UITabBarController, UITabBarControllerDelegate {
    private(set) var moneyTabs: [MoneyTab] = []  // `tabs` is UIKit's
    private(set) var navigators: [String: Navigator] = [:]  // by the tab's path
    private unowned let navigatorDelegate: NavigatorDelegate

    init(_ moneyTabs: [MoneyTab], navigatorDelegate: NavigatorDelegate) {
        self.navigatorDelegate = navigatorDelegate
        super.init(nibName: nil, bundle: nil)
        mode = .tabBar  // no sidebar on iPad (ADR 0004)
        update(moneyTabs)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// A path that stays keeps its tab, Navigator and page, and stays selected if it was; when the selected one is gone
    /// the first tab is selected. The caller starts the selected tab (`startSelected`).
    /// ponytail: at most five tabs fit the iPhone before iOS's "More" list, which doesn't show a Navigator's page.
    /// Money has five; handle more when its nav gets a sixth link (ADR 0001).
    func update(_ new: [MoneyTab]) {
        let selected = selectedTab?.identifier
        // UIKit reports a selection while the tabs change: that must not start a tab before the router has routed.
        delegate = nil
        defer { delegate = self }
        moneyTabs = new
        navigators = Dictionary(uniqueKeysWithValues: new.map { tab in
            (tab.path, navigators[tab.path] ?? Navigator(
                configuration: .init(name: tab.path, startLocation: tab.url(base: AppConfig.base)),
                delegate: navigatorDelegate))
        })
        // Workaround for an iOS bug (27.3, iPhone Duo's side bar): a shown bar keeps the kept tabs' old places, so two tabs
        // are drawn on top of each other until a tap. `setTabs(_:animated:)` and `performBatchUpdates` do the same; a bar
        // hidden during the change is laid out anew. Only the side bar (taller than wide) needs it: hiding the bottom bar
        // on an ordinary iPhone moves a page scrolled to its end down by the bar's height, so its last row sits under the
        // bar until the next swipe.
        let sideBar = tabBar.bounds.height > tabBar.bounds.width
        isTabBarHidden = sideBar
        defer { isTabBarHidden = false }
        tabs = new.map { tab in
            let navigator = navigators[tab.path]!
            let item = tabs.first { $0.identifier == tab.path }
                ?? UITab(title: tab.title, image: UIImage(systemName: tab.symbol), identifier: tab.path) { _ in
                    navigator.rootViewController
                }
            item.title = tab.title
            return item
        }
        selectedTab = tabs.first { $0.identifier == selected } ?? tabs.first
    }

    /// The selected tab's path.
    var currentKey: String { selectedTab?.identifier ?? moneyTabs[0].path }
    var activeNavigator: Navigator { navigators[currentKey]! }

    /// The path of the tab `navigator` belongs to.
    func key(of navigator: Navigator) -> String? {
        navigators.first { $0.value === navigator }?.key
    }

    /// The path of the tab whose stack holds `controller`.
    func key(of controller: UIViewController) -> String? {
        navigators.first { $0.value.rootViewController === controller.navigationController }?.key
    }

    /// Whether `controller` belongs to this Tab Bar: in a tab's stack, or in a sheet over one. A page of a Tab Bar the
    /// Login screen has replaced doesn't.
    func owns(_ controller: UIViewController) -> Bool {
        var next: UIViewController? = controller.navigationController ?? controller
        while let current = next {
            if current === self || navigators.values.contains(where: { $0.rootViewController === current }) { return true }
            next = current.presentingViewController
        }
        return false
    }

    /// The path of the tab whose web view is `webView`.
    func key(of webView: WKWebView?) -> String? {
        navigators.first { $0.value.session.webView === webView }?.key
    }

    /// Tabs that already have a page (shown, routed or preloading).
    var loadedKeys: Set<String> {
        Set(navigators.filter { !$0.value.rootViewController.viewControllers.isEmpty }.keys)
    }

    func select(_ key: String) {
        selectedTab = tab(forIdentifier: key)
    }

    /// Tapping the selected tab brings its own page back (SB-14, ADR 0003): every visit replaces, so the web has no
    /// way back that keeps the tab. A replace visit, so nothing is pushed; the roots' `replace_root` rule still wins.
    func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        if tab == selectedTab, let moneyTab = moneyTabs.first(where: { $0.path == tab.identifier }),
           let navigator = navigators[moneyTab.path], leftItsPage(moneyTab, on: navigator) {
            navigator.route(moneyTab.url(base: AppConfig.base), options: VisitOptions(action: .replace))
        }
        return true
    }

    /// Whether `tab`'s stack shows another page than its own, or one that failed to load (`retapReplaces`, SB-14).
    /// A tab without a page has none on top: false.
    private func leftItsPage(_ tab: MoneyTab, on navigator: Navigator) -> Bool {
        let top = navigator.rootViewController.topViewController
        return moneyTabs.retapReplaces(tab.path, top: (top as? Visitable)?.currentVisitableURL,
                                       failed: top.map(ConnectionErrorView.shows(on:)) ?? false, base: AppConfig.base)
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
        startSelected()
    }

    /// Starts the tab `key` at its own page if it has none yet.
    func start(_ key: String) {
        guard let navigator = navigators[key], navigator.rootViewController.viewControllers.isEmpty else { return }
        navigator.start()
    }

    func startSelected() {
        start(currentKey)
    }

    /// A widget tap, link or reminder (DW-10, PR-3): its tab, then the page in place of the tab's. The tab's own page
    /// replaces another one the tab shows (a Contract that was opened there; a failed page) like a tap on the
    /// selected tab (`leftItsPage`, SB-14), with the requested query. On its own page, also with another query, the
    /// tab stays, and `clearAll` pops to it and reloads it (one request), which meets the Login if the session ended.
    func show(path: String) {
        let home = moneyTabs.home(of: path)
        select(home.path)
        let navigator = navigators[home.path]!
        let url = AppConfig.url(path: path)
        guard moneyTabs.tab(for: url, base: AppConfig.base) == home, !leftItsPage(home, on: navigator) else {
            navigator.route(url, options: VisitOptions(action: .replace))
            return
        }
        start(home.path)
        navigator.clearAll(animated: false)
    }
}

/// A tab's stack. Hotwire dismisses before every page it routes, and UIKit passes a tab's `dismiss` on to the Tab Bar:
/// a tab getting its first page in the background (the preload, SB-12) would close the sheet that is open there.
final class TabNavigationController: HotwireNavigationController {
    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        if viewControllers.isEmpty, let tabBarController, tabBarController.selectedViewController !== self {
            completion?()
            return
        }
        super.dismiss(animated: flag, completion: completion)
    }
}

extension MoneyTab {
    /// The page has no symbol: the app's own for Money's known tabs, one neutral symbol for any other (ADR 0001).
    var symbol: String {
        switch path {
        case "/": "calendar.badge.exclamationmark"
        case "/transactions": "list.bullet.rectangle"
        case "/contracts": "doc.text"
        case "/spending": "chart.pie"
        case "/accounts": "building.columns"
        default: "square.grid.2x2"
        }
    }
}

/// The page script that reads Money's top navigation (spec SB-10).
@MainActor
enum NavScript {
    static let handlerName = "moneyNav"

    /// Posts the direct links of `nav.main` to `moneyNav` after every Turbo render: `turbo:load` (a visit, also one the
    /// app starts) and `turbo:morph` (a same-page refresh). `textContent`, since Money hides `nav.main` in the app. A
    /// page without it (the Login) posts an empty list, which leaves the tabs alone.
    static let script = WKUserScript(source: """
        (() => {
          const post = () => {
            const nav = document.querySelector("nav.main")
            const tabs = nav ? [...nav.querySelectorAll(":scope > a")].map(a => ({ title: a.textContent, href: a.href })) : []
            window.webkit.messageHandlers.\(handlerName).postMessage({ tabs })
          }
          document.addEventListener("turbo:load", post)
          document.addEventListener("turbo:morph", post)
        })()
        """, injectionTime: .atDocumentStart, forMainFrameOnly: true)
}

/// The page script's messages, handed to the router with the web view they came from.
final class NavMessages: NSObject, WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame else { return }  // iOS also delivers messages from embedded frames of other sites
        MainActor.assumeIsolated { AppRouter.shared.navArrived(message.body, from: message.webView) }
    }
}
