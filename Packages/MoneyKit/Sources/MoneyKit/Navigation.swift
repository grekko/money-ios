import Foundation

/// Where a link opens: Money inside the app, every other site outside it.
public enum LinkPolicy {
    public enum Destination: Equatable, Sendable {
        case app
        case external
    }

    public static func destination(of url: URL, base: URL) -> Destination {
        sameOrigin(url, base) ? .app : .external
    }

    /// The schemes an `.external` link may open in another app; anything else (`javascript:`, `file:`) stays put.
    public static func opensOutside(_ url: URL) -> Bool {
        ["https", "http", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "")
    }

    public static func sameOrigin(_ a: URL, _ b: URL) -> Bool {
        a.scheme == b.scheme && a.host() == b.host() && a.port == b.port
    }
}

/// A tab of the tab bar: one link of Money's top navigation (`nav.main > a`), each with its own Navigator (spec
/// SB-10, ADR 0001). Its path is its identity; the title is the web's text.
public struct MoneyTab: Hashable, Codable, Sendable {
    public let path: String
    public let title: String

    public init(path: String, title: String) {
        self.path = path
        self.title = title
    }

    /// The tabs before any page has been read: Money's five.
    public static let initial = [MoneyTab(path: "/", title: "Due soon"), MoneyTab(path: "/contracts", title: "Contracts"),
                                 MoneyTab(path: "/gaps", title: "Gaps"), MoneyTab(path: "/spending", title: "Spending"),
                                 MoneyTab(path: "/accounts", title: "Accounts")]

    /// Money's Login (and its failed submit) proves no sign-in; every other page that renders does.
    public static func signedIn(path: String) -> Bool {
        path != "/session/new" && path != "/session"
    }

    /// The page script's `tabs: [{title, href}]` in Money's order, one per path. Nil when none is left: a page
    /// without the nav (the Login, an older Money) leaves the tabs as they are.
    public static func list(message: Any, base: URL) -> [MoneyTab]? {
        guard let raw = (message as? [String: Any])?["tabs"] as? [Any] else { return nil }
        var seen: Set<String> = []
        let tabs = raw.compactMap { $0 as? [String: Any] }.compactMap { entry -> MoneyTab? in
            guard let title = (entry["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !title.isEmpty, let url = (entry["href"] as? String).flatMap(URL.init(string:)),
                  LinkPolicy.sameOrigin(url, base),
                  case let path = path(of: url), !path.hasPrefix("//"),  // `//…` would resolve to another host
                  seen.insert(path).inserted else { return nil }
            return MoneyTab(path: path, title: title)
        }
        return tabs.isEmpty ? nil : tabs
    }

    /// The list the last page had, so the tab bar is complete before the first page loads.
    public static func stored(in defaults: UserDefaults) -> [MoneyTab] {
        let tabs = defaults.data(forKey: "tabs").flatMap { try? JSONDecoder().decode([MoneyTab].self, from: $0) }
        return tabs.flatMap { $0.isEmpty ? nil : $0 } ?? initial
    }

    public static func store(_ tabs: [MoneyTab], in defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(tabs), forKey: "tabs")
    }

    public func url(base: URL) -> URL {
        LinkPolicy.url(path: path, base: base)
    }

    /// `""` is `/`; a trailing slash is the same page.
    static func path(of url: URL) -> String {
        var path = url.path()
        if path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path.isEmpty ? "/" : path
    }
}

extension [MoneyTab] {
    /// The tab whose page `url` is: same origin, the path (any query). Nil for every other page, also one below a
    /// tab's (`/contracts/12`), which stays in the tab it was opened from (spec SB-5, SB-13).
    public func tab(for url: URL, base: URL) -> MoneyTab? {
        guard LinkPolicy.sameOrigin(url, base) else { return nil }
        return first { $0.path == MoneyTab.path(of: url) }
    }

    /// Whether tapping the selected tab `path` loads its own page (SB-14): its stack shows another page, or one that
    /// `failed` to load. Not its own page with another query (a sort, a month), and not Money's Login, which a reload
    /// would empty.
    public func retapReplaces(_ path: String, top: URL?, failed: Bool, base: URL) -> Bool {
        guard let top else { return false }
        if failed { return true }
        guard MoneyTab.signedIn(path: MoneyTab.path(of: top)) else { return false }
        return tab(for: top, base: base)?.path != path
    }

    /// The tab a page from outside the app (a widget tap, DW-10) opens in: its own, else the tab it lies below
    /// (`/contracts/12` in Contracts), else the first.
    public func home(of path: String) -> MoneyTab {
        let bare = MoneyTab.path(of: URL(string: path) ?? URL(string: "/")!)
        return first { $0.path == bare }
            ?? first { $0.path != "/" && bare.hasPrefix($0.path + "/") }
            ?? self[0]
    }
}

/// What the app does with a visit Hotwire proposes (`handle(proposal:)`, spec SB-5, SB-13; as DepotKit's
/// `ProposalRoute`).
public enum ProposalRoute: Equatable, Sendable {
    /// Hotwire opens it here: a page that is no tab's (SB-5), the tab's own page, a modal or a refresh.
    case accept
    /// Another tab's page: show it in that tab (its path) and select the tab.
    case showInTab(String)
    /// Another tab's page that the tab shows already, the very URL: only select the tab.
    case selectTab(String)

    /// - Parameters:
    ///   - from: the path of the proposing navigator's tab; nil for none (a tab bar that has just gone).
    ///   - modal: the proposal's context is modal.
    ///   - refresh: its presentation is refresh (a saved form, `/refresh_historical_location`).
    ///   - tops: each tab's page on top of its stack, by the tab's path.
    public init(url: URL, from: String?, modal: Bool, refresh: Bool, tabs: [MoneyTab], tops: [String: URL],
                base: URL) {
        guard !modal, !refresh, let from, let tab = tabs.tab(for: url, base: base), tab.path != from else {
            self = .accept
            return
        }
        self = tops[tab.path] == url ? .selectTab(tab.path) : .showInTab(tab.path)
    }
}

/// A replace visit's swap of one page controller for the next (ADR 0002).
public enum PageSwap {
    /// Whether the new controller shows the page of `previous` until its own has rendered: a replace visit on the
    /// main stack, from any page but Money's Login.
    public static func keepsOldPage(replace: Bool, modal: Bool, previous: URL?) -> Bool {
        guard replace, !modal, let previous else { return false }
        return MoneyTab.signedIn(path: MoneyTab.path(of: previous))
    }

    /// A visit to the same path (a sort, a month) keeps the scroll position.
    public static func keepsOffset(from: URL, to: URL) -> Bool {
        MoneyTab.path(of: from) == MoneyTab.path(of: to)
    }

    /// `offset` within what the new page can scroll: from `-top` to the content's end at the viewport's bottom.
    public static func clamped(_ offset: Double, content: Double, viewport: Double, top: Double,
                               bottom: Double) -> Double {
        min(offset, max(-top, content - viewport + bottom))
    }
}

/// Preloads the other tabs' pages one at a time once a signed-in page has rendered and the selected tab's page has
/// rendered or failed (spec SB-12, ADR 0001; depot-ios ADR 0009). A tab that already has a page (the selected one,
/// one a widget tap or a tap started, or one already preloaded) is skipped.
public struct TabPreloader: Equatable, Sendable {
    /// Tabs whose page has rendered signed in.
    private var rendered: Set<String> = []
    /// Tabs whose last visit failed: not loading any more, but no proof of sign-in either.
    private var settled: Set<String> = []
    private var inFlight: String?
    private var attempted: Set<String> = []

    public init() {}

    /// A signed-in page rendered in the tab `key`; if it was the preload in flight, the next one may start.
    public mutating func pageRendered(in key: String?) {
        guard let key else { return }
        rendered.insert(key)
        if key == inFlight { inFlight = nil }
    }

    /// A visit in `key` failed: never proof of sign-in, but the tab no longer counts as loading, and a failed preload
    /// lets the next one start.
    public mutating func visitFailed(in key: String?) {
        guard let key else { return }
        settled.insert(key)
        if key == inFlight { inFlight = nil }
    }

    /// A tab loads again ("Try again", a link): it counts as loading until it renders or fails.
    public mutating func visitStarted(in key: String?) {
        guard let key else { return }
        settled.remove(key)
    }

    /// The next tab path to preload, in `tabs` order, or nil while no page has rendered signed in, the selected tab's
    /// page is still loading, a preload is running, or every tab has a page or was tried.
    public mutating func next(tabs: [MoneyTab], selected: String, loaded: Set<String>) -> String? {
        let paths = Set(tabs.map(\.path))
        attempted.formIntersection(paths)
        if let current = inFlight, !paths.contains(current) { inFlight = nil }
        guard !rendered.isEmpty, rendered.contains(selected) || settled.contains(selected), inFlight == nil,
              let tab = tabs.first(where: { !loaded.contains($0.path) && !attempted.contains($0.path) }) else {
            return nil
        }
        inFlight = tab.path
        attempted.insert(tab.path)
        return tab.path
    }
}

/// The widget's taps: `money-ios://open?path=<relative path>` (DW-10), checked like a push path, and
/// `money-ios://widget-access` (DW-5), which opens the Widget access screen.
public enum AppLink {
    public static let scheme = "money-ios"

    /// The "Widget access missing" state's tap.
    public static let widgetAccess = URL(string: "\(scheme)://widget-access")!

    public static func opensWidgetAccess(_ url: URL) -> Bool { url.scheme == scheme && url.host() == "widget-access" }

    public static func url(path: String) -> URL {
        var parts = URLComponents()
        parts.scheme = scheme
        parts.host = "open"
        parts.queryItems = [URLQueryItem(name: "path", value: path)]
        return parts.url!
    }

    /// The path to open, "/" for a missing or unsafe one, nil when the URL isn't the app's.
    public static func path(of url: URL) -> String? {
        guard url.scheme == scheme, !opensWidgetAccess(url) else { return nil }
        let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "path" }?.value
        return path.flatMap(safe) ?? "/"
    }

    /// One leading `/`, no `//`, no backslash or whitespace (rails-hotwire-native/reference/push.md, "Opening").
    static func safe(_ path: String) -> String? {
        guard path.hasPrefix("/"), !path.hasPrefix("//"),
              !path.contains("\\"), !path.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
        return path
    }
}
