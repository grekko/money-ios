/// Which tabs show Money's Login (SB-9). Each tab loads on its own, so one that rendered the Login keeps it after a
/// sign-in in another tab.
public struct LoginTabs: Sendable {
    private var showingLogin: Set<String> = []

    public init() {}

    /// The tab `tab` (its path) rendered the page at `path`. When that tab leaves the Login (a sign-in): the other
    /// tabs to load again.
    public mutating func rendered(_ path: String, in tab: String) -> Set<String> {
        if !MoneyTab.signedIn(path: path) {
            showingLogin.insert(tab)
            return []
        }
        guard showingLogin.remove(tab) != nil else { return [] }
        defer { showingLogin = [] }
        return showingLogin
    }
}
