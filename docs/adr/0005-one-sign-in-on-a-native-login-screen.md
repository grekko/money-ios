# One sign-in on a native Login screen

*(Supersedes ADR 0001's `LoginTabs` reload and its "Login inside a sheet" edge; as depot-ios ADR 0011, `rails-companion-ios/reference/sign-in.md`.)*

Until now every tab loaded Money's Login on its own page: a tab tapped before the sign-in showed the Login again, and `LoginTabs` reloaded those tabs once another one signed in. A session that ended during use showed the Login inside whichever tab or sheet met it. The Main Operator saw a login in each tab.

The cookies were never the problem: every web view (each tab's, each sheet's, the Login's) and the native requests use `WKWebsiteDataStore.default()`; the app creates no other store. The Login page inside a tab was.

- **A page that lands on Money's Login makes the Login screen the window's root, with no tab bar** (`LoginViewController`, `AppRouter.showLogin`): a plain `WKWebView` on the default store that loads `/session/new`. Money's own page, so the app never sees the password, and a wrong password shows Money's own error on it (SB-8). `rendered` (a cold start, a session that ended, a form in a sheet) and `handle(proposal:)` (a Turbo redirect) both bring it; `LinkPolicy.isLogin` says what the Login is (`/session/new`, `/session`).
- **It is done at the first Money page that isn't the Login.** Turbo submits the form with a fetch and moves the URL itself, so the URL is watched, not only the navigations. Then a new `TabBarController` and a new `TabPreloader` start: only the selected tab loads (SB-12), the others after the first signed-in page. A tab never shows the Login, so `LoginTabs` is deleted.
- **A push's or widget's page survives the Login.** `pendingPath` holds it from `open(path:)` until a signed-in page has rendered; the Tab Bar after the sign-in shows it first. The sign-in's own landing page is ignored: it can be a sheet's or another tab's.
- **The Widget access sheet** comes back over the Login screen when the Login took over from under it (DW-5).
- A Login screen that can't load or whose submit fails (offline, a 502 behind the tunnel) shows "Can't reach Money" with "Try again", which loads the Login again (SB-6).

Rejected: the Hotwire blueprint's default of the Login in a tab with a swapped root. The notification prompt, the preload and the pending page would each need a "not the Login" exception, and each other tab its own reload after the sign-in. A screen before the tabs keeps those rules as they were.
No change to Money: it still answers a page without a session with a redirect to `/session/new` and `/native/*` with 401 (`docs/spec/README.md`, "Contract with Money"). Password AutoFill stays out (decision 6).
