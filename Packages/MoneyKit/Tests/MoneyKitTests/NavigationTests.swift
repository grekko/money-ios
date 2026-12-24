import Foundation
import MoneyKit
import Testing

@Suite("Links and the widget's taps (DW-10)")
struct NavigationTests {
    let base = URL(string: "https://money.grekko.de")!

    @Test func linkPolicy() {
        func destination(_ s: String) -> LinkPolicy.Destination { LinkPolicy.destination(of: URL(string: s)!, base: base) }
        #expect(destination("https://money.grekko.de/contracts/3") == .app)
        #expect(destination("http://money.grekko.de/") == .external)
        #expect(destination("https://example.com/") == .external)
        #expect(LinkPolicy.opensOutside(URL(string: "https://example.com")!))
        #expect(!LinkPolicy.opensOutside(URL(string: "javascript:alert(1)")!))
    }

    @Test func widgetLinksCarryARelativePath() {
        let link = AppLink.url(path: "/contracts/12")
        #expect(link.absoluteString == "money-ios://open?path=/contracts/12")
        #expect(AppLink.path(of: link) == "/contracts/12")
        #expect(AppLink.path(of: URL(string: "money-ios://open")!) == "/")
    }

    @Test func theAccessMissingTapOpensWidgetAccess() {
        // DW-5: not a page of Money, so it never reaches the tab router as a path.
        #expect(AppLink.opensWidgetAccess(AppLink.widgetAccess))
        #expect(AppLink.path(of: AppLink.widgetAccess) == nil)
        #expect(!AppLink.opensWidgetAccess(AppLink.url(path: "/")))
        #expect(!AppLink.opensWidgetAccess(URL(string: "https://widget-access/")!))
    }

    @Test func aBadPathFallsBackToDueSoon() {
        for bad in ["//evil.example/x", "https://evil.example/", "contracts", "/a b", "/a\\b", "/x\n"] {
            var parts = URLComponents(string: "money-ios://open")!
            parts.queryItems = [URLQueryItem(name: "path", value: bad)]
            #expect(AppLink.path(of: parts.url!) == "/", "\(bad)")
        }
        #expect(AppLink.path(of: URL(string: "https://money.grekko.de/?path=/gaps")!) == nil)
    }
}

private let base = URL(string: "https://money.grekko.de")!
private let tabs = MoneyTab.initial
private let transactions = tabs[0], dueSoon = tabs[1], contracts = tabs[2], spending = tabs[3]

@Suite("Which tab a page is: its path, any query (SB-4, SB-10)")
struct MoneyTabTests {
    func tab(_ s: String) -> MoneyTab? { tabs.tab(for: URL(string: s)!, base: base) }

    /// A fresh install, before any page: Money's five, with its own titles, so its first page changes nothing.
    @Test func theInitialTabs() {
        #expect(tabs.map(\.title) == ["Transactions", "Due soon", "Contracts", "Spending", "Accounts"])
        #expect(tabs.map { $0.url(base: base).absoluteString }
                == ["https://money.grekko.de/transactions", "https://money.grekko.de/",
                    "https://money.grekko.de/contracts", "https://money.grekko.de/spending",
                    "https://money.grekko.de/accounts"])
    }

    /// A path read back from UserDefaults is unchecked: its address is Money's own, never another host.
    @Test(arguments: ["//evil.example", "/\\evil.example"])
    func aHostilePathStaysOnMoney(path: String) {
        #expect(MoneyTab(path: path, title: "Bad").url(base: base) == base)
    }

    @Test func theTopPagesHaveATab() {
        #expect(tab("https://money.grekko.de/") == dueSoon)
        #expect(tab("https://money.grekko.de") == dueSoon)
        #expect(tab("https://money.grekko.de/contracts?sort=amount") == contracts)
        #expect(tab("https://money.grekko.de/contracts/") == contracts)
        #expect(tab("https://money.grekko.de/transactions#top") == transactions)
        #expect(tab("https://money.grekko.de/spending") == spending)
    }

    @Test(arguments: ["/contracts/12", "/costs/3/edit", "/session/new", "/transactionsx", "/contracts/gaps", "/gaps", "/refresh_historical_location"])
    func otherPagesHaveNoTab(path: String) {
        #expect(tab("https://money.grekko.de\(path)") == nil)
    }

    @Test func anotherOriginHasNoTab() {
        #expect(tab("https://example.com/") == nil)
        #expect(tab("http://money.grekko.de/contracts") == nil)
    }

    /// A widget tap (DW-10): a tab's page in its tab, a page below one in that tab, anything else in the first.
    @Test func theTabAPageFromOutsideOpensIn() {
        #expect(tabs.home(of: "/") == dueSoon)
        #expect(tabs.home(of: "/contracts/12") == contracts)
        #expect(tabs.home(of: "/contracts?sort=amount") == contracts)
        #expect(tabs.home(of: "/transactions/") == transactions)
        #expect(tabs.home(of: "/contracts/gaps") == contracts)
        #expect(tabs.home(of: "/transactionsx") == dueSoon)
        #expect(tabs.home(of: "/gaps") == dueSoon)
        #expect(tabs.home(of: "/costs/3/edit") == dueSoon)
        #expect(tabs.home(of: "/session/new") == dueSoon)
        // Without a tab `/`, the first tab.
        #expect([transactions, contracts].home(of: "/costs/3/edit") == transactions)
    }

    @Test func theLoginIsNoSignedInPage() {
        #expect(!MoneyTab.signedIn(path: "/session/new"))
        #expect(!MoneyTab.signedIn(path: "/session"))
        #expect(MoneyTab.signedIn(path: "/"))
        #expect(MoneyTab.signedIn(path: "/contracts/12"))
    }
}

@Suite("The tabs read from Money's top navigation (SB-10, SB-11)")
struct MoneyTabListTests {
    func link(_ title: String, _ href: String) -> [String: Any] { ["title": title, "href": href] }
    func list(_ links: [Any]) -> [MoneyTab]? { MoneyTab.list(message: ["tabs": links], base: base) }

    @Test func readsTheLinksInMoneysOrder() {
        let message = [link("\n  Due soon ", "https://money.grekko.de/"),
                       link("Budget", "https://money.grekko.de/budget?year=2026"),
                       link("Contracts", "https://money.grekko.de/contracts")]
        #expect(list(message) == [MoneyTab(path: "/", title: "Due soon"), MoneyTab(path: "/budget", title: "Budget"),
                                  MoneyTab(path: "/contracts", title: "Contracts")])
    }

    /// Only Money's own pages, each once: another host, a relative or broken href, a path that would resolve to
    /// another host, a blank title and a second link to the same page are dropped.
    @Test func dropsWhatIsNoTab() {
        let message: [Any] = [link("Other", "https://example.com/"), link("Relative", "/transactions"), link("Broken", ""),
                              link("Double slash", "https://money.grekko.de//example.com"),
                              link("  ", "https://money.grekko.de/spending"), ["title": "No href"], "no object",
                              link("Transactions", "https://money.grekko.de/transactions"),
                              link("Transactions again", "https://money.grekko.de/transactions?x=1")]
        #expect(list(message) == [MoneyTab(path: "/transactions", title: "Transactions")])
    }

    /// A page without `nav.main` (the Login, an older Money), or a broken message, says nothing about the tabs.
    @Test func noLinksNoList() {
        let bodies: [Any] = [NSNull(), "x", ["tabs": [Any]()], ["other": [Any]()], ["tabs": "x"]]
        for body in bodies { #expect(MoneyTab.list(message: body, base: base) == nil) }
    }

    @Test func theStoredListSurvivesARelaunch() throws {
        let defaults = try #require(UserDefaults(suiteName: "MoneyTabListTests"))
        defaults.removePersistentDomain(forName: "MoneyTabListTests")
        defer { defaults.removePersistentDomain(forName: "MoneyTabListTests") }
        #expect(MoneyTab.stored(in: defaults) == MoneyTab.initial)
        let three = [dueSoon, contracts, MoneyTab(path: "/budget", title: "Budget")]
        MoneyTab.store(three, in: defaults)
        #expect(MoneyTab.stored(in: defaults) == three)
        MoneyTab.store([], in: defaults)
        #expect(MoneyTab.stored(in: defaults) == MoneyTab.initial)
    }
}

@Suite("Preloading the other tabs one at a time after sign-in (SB-12)")
struct TabPreloaderTests {
    let first = "/transactions"

    /// Before any signed-in page has rendered, nothing preloads (the first page may be the Login).
    @Test func waitsUntilASignedInPageHasRendered() {
        var preloader = TabPreloader()
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first]) == nil)
        preloader.visitFailed(in: first)
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first]) == nil)
    }

    @Test func preloadsTheOtherTabsOneAtATime() {
        var preloader = TabPreloader()
        preloader.pageRendered(in: first)
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first]) == "/")
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first, "/"]) == nil)
        // Another tab rendering (Transactions pulled to refresh) does not clear "/".
        preloader.pageRendered(in: first)
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first, "/"]) == nil)
        preloader.pageRendered(in: "/")
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first, "/"]) == "/contracts")
        preloader.pageRendered(in: "/contracts")
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first, "/", "/contracts"]) == "/spending")
        preloader.pageRendered(in: "/spending")
        #expect(preloader.next(tabs: tabs, selected: first, loaded: Set(tabs.map(\.path))) == nil)
    }

    /// A tab that already has a page (selected, opened by a widget tap, or tapped early) keeps it and is skipped.
    @Test func skipsTabsThatAlreadyHaveAPage() {
        var preloader = TabPreloader()
        preloader.pageRendered(in: "/contracts")
        #expect(preloader.next(tabs: tabs, selected: "/contracts", loaded: ["/contracts"]) == first)
        preloader.pageRendered(in: first)
        #expect(preloader.next(tabs: tabs, selected: "/contracts", loaded: [first, "/", "/contracts"]) == "/spending")
    }

    /// Only the selected tab's page lets preloading go on: a page rendering behind a tab still loading starts nothing.
    @Test func waitsForTheSelectedTabToRender() {
        var preloader = TabPreloader()
        preloader.pageRendered(in: first)
        #expect(preloader.next(tabs: tabs, selected: "/contracts", loaded: [first, "/contracts"]) == nil)
        preloader.pageRendered(in: "/contracts")
        #expect(preloader.next(tabs: tabs, selected: "/contracts", loaded: [first, "/contracts"]) == "/")
    }

    /// A failed preload doesn't stall the rest or retry the failed tab in a loop.
    @Test func aFailedPreloadGoesOnToTheNext() {
        var preloader = TabPreloader()
        preloader.pageRendered(in: first)
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first]) == "/")
        preloader.visitFailed(in: "/")
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first]) == "/contracts")
    }

    /// A failed selected tab isn't loading any more, but a retry holds the preloads back until it renders or fails.
    @Test func aRetryHoldsThePreloadsBack() {
        var preloader = TabPreloader()
        preloader.pageRendered(in: "/contracts")
        preloader.visitFailed(in: first)
        preloader.visitStarted(in: first)
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first, "/contracts"]) == nil)
        preloader.visitFailed(in: first)
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first, "/contracts"]) == "/")
    }

    /// A new list after a page: a new tab preloads, a renamed one isn't loaded again, a dropped in-flight one unblocks.
    @Test func handlesListChanges() {
        var preloader = TabPreloader()
        preloader.pageRendered(in: first)
        #expect(preloader.next(tabs: tabs, selected: first, loaded: [first]) == "/")
        let withoutDueSoon = [transactions, contracts]
        #expect(preloader.next(tabs: withoutDueSoon, selected: first, loaded: [first]) == "/contracts")
        preloader.pageRendered(in: "/contracts")
        let renamed = [transactions, MoneyTab(path: "/contracts", title: "Missing")]
        #expect(preloader.next(tabs: renamed, selected: first, loaded: [first, "/contracts"]) == nil)
        let added = [transactions, contracts, MoneyTab(path: "/budget", title: "Budget")]
        #expect(preloader.next(tabs: added, selected: first, loaded: [first, "/contracts"]) == "/budget")
    }
}

@Suite("Where a proposed visit goes (SB-5, SB-13)")
struct ProposalRouteTests {
    func route(_ path: String, from: String?, modal: Bool = false, refresh: Bool = false,
               tops: [String: URL] = [:]) -> ProposalRoute {
        ProposalRoute(url: URL(string: "https://money.grekko.de\(path)")!, from: from, modal: modal, refresh: refresh,
                      tabs: tabs, tops: tops, base: base)
    }

    @Test func anotherTabsPageSwitchesThere() {
        #expect(route("/contracts", from: "/spending") == .showInTab("/contracts"))
        #expect(route("/", from: "/transactions") == .showInTab("/"))
    }

    /// SB-14: tapping the selected tab brings its page back only when the tab shows another page.
    @Test(arguments: [("/contracts/12", true), ("/spending", true), ("/contracts", false),
                      ("/contracts?sort=amount", false)])
    func aTabThatLeftItsPage(top: String, expected: Bool) {
        #expect(tabs.retapReplaces("/contracts", top: URL(string: "https://money.grekko.de\(top)"), failed: false,
                                    base: base) == expected)
    }

    /// DW-10, PR-3: a widget or reminder tap to Due soon (`/`) while that tab shows a Contract brings its page back.
    @Test(arguments: [("/contracts/12", true), ("/contracts", true), ("/", false), ("/?month=2026-12", false)])
    func theDueSoonTabThatLeftItsPage(top: String, expected: Bool) {
        #expect(tabs.retapReplaces("/", top: URL(string: "https://money.grekko.de\(top)"), failed: false,
                                    base: base) == expected)
    }

    @Test func aTabWithoutAPageIsLeftAlone() {
        #expect(!tabs.retapReplaces("/contracts", top: nil, failed: false, base: base))
    }

    /// SB-14: "Can't reach Money" on a tab's own path (a filter that failed): retapping loads the tab's page.
    @Test func aFailedPageIsReplacedEvenOnTheTabsOwnPath() {
        let top = URL(string: "https://money.grekko.de/contracts?fail=1")
        #expect(tabs.retapReplaces("/contracts", top: top, failed: true, base: base))
    }

    @Test func theTabsOwnPageWithAQueryIsAccepted() {
        #expect(route("/contracts?sort=amount", from: "/contracts") == .accept)
    }

    @Test func aPageThatIsNoTabsIsPushedHere() {
        #expect(route("/contracts/12", from: "/spending") == .accept)
        #expect(route("/costs/new", from: "/spending") == .accept)
    }

    @Test func aModalIsAccepted() {
        #expect(route("/contracts", from: "/spending", modal: true) == .accept)
    }

    @Test func aRefreshIsAccepted() {
        #expect(route("/spending", from: "/contracts", refresh: true) == .accept)
    }

    /// The target tab shows exactly that URL already: only select it, keeping its page and scroll position. A link
    /// with a fragment routes again, so the page scrolls to it.
    @Test func aTabOnThatPageIsOnlySelected() {
        let tops = ["/contracts": URL(string: "https://money.grekko.de/contracts")!]
        #expect(route("/contracts", from: "/spending", tops: tops) == .selectTab("/contracts"))
        #expect(route("/contracts#12", from: "/spending", tops: tops) == .showInTab("/contracts"))
        #expect(route("/contracts?sort=amount", from: "/spending", tops: tops) == .showInTab("/contracts"))
    }

    /// A proposal from a navigator that is no tab's (a tab bar that has just been replaced) is left to Hotwire.
    @Test func fromNoTabIsAccepted() {
        #expect(route("/contracts", from: nil) == .accept)
    }
}

struct PageSwapTests {
    func url(_ path: String) -> URL { URL(string: "https://money.grekko.de\(path)")! }

    /// ADR 0002: only a replace visit on the main stack keeps the old page.
    @Test(arguments: [(true, false, "/contracts", true), (false, false, "/contracts", false),
                      (true, true, "/spending", false)])
    func keepsTheOldPage(replace: Bool, modal: Bool, previous: String, expected: Bool) {
        #expect(PageSwap.keepsOldPage(replace: replace, modal: modal, previous: url(previous)) == expected)
    }

    @Test func nothingToKeepWithoutAPreviousPage() {
        #expect(!PageSwap.keepsOldPage(replace: true, modal: false, previous: nil))
    }

    @Test func keepsTheOffsetOnlyOnTheSamePath() {
        #expect(PageSwap.keepsOffset(from: url("/contracts"), to: url("/contracts?sort=amount")))
        #expect(!PageSwap.keepsOffset(from: url("/contracts"), to: url("/contracts/12")))
    }

    /// The offset runs from -top (the top of the page) to content + bottom - viewport.
    @Test(arguments: [
        (900.0, 500.0, 366.0),  // shorter than the old offset: the bottom-most
        (900.0, 50.0, -58.0),  // shorter than the viewport: the top
        (300.0, 2000.0, 300.0),  // in range: unchanged
        (-58.0, 2000.0, -58.0),  // the top stays the top
    ])
    func clampsTheOffset(old: Double, content: Double, expected: Double) {
        #expect(PageSwap.clamped(old, content: content, viewport: 134, top: 58, bottom: 0) == expected)
    }
}

/// The bundled path configuration (`App/path-configuration.json`; Money serves the same once its Proposal #2126
/// lands, and its copy replaces this one at launch): a link to a tab's own page (a sort, a month, "‹ Contracts")
/// matches its `replace_root` rule, query aside, and UIKit animates that swap as a push unless the rule says
/// `animated: false` (ADR 0002).
@Test func tabRootsReplaceWithoutAPush() throws {
    let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../App/path-configuration.json")
    let rules = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])["rules"] as? [[String: Any]]
    let roots = try #require(rules?.first { ($0["patterns"] as? [String])?.contains("^/contracts$") == true }?["properties"] as? [String: Any])
    #expect(roots["presentation"] as? String == "replace_root")
    #expect(roots["animated"] as? Bool == false)
}
