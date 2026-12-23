# Journey: Sign in and browse Money

Persona: the Main Operator. Screens: the live pages of `money.grekko.de` (Transactions, Due soon, Contracts, a Contract, Gaps under Contracts, Spending, Accounts, an account, the Login page) inside Money iOS.

## Behaviour

- **Sign-in, once** (ADR 0005). The first launch opens `https://money.grekko.de/` in the selected tab; Money sends it to its Login, which then fills the screen as the Login screen, without the tab bar (email and password, on Money's own page in a plain web view). One sign-in serves every tab, sheet and native request: they share one cookie store. Money's session cookie is permanent, so the Login screen comes back only when the session ends (a sign-out, an expired cookie). A page that lands on Money's Login at any time brings it back; a tab never shows it. *Since 2026-12-16 `money.grekko.de` is no longer behind Cloudflare Access; the app has no Access login and no Access cookie handling.* The app never stores a password.
- **Native tabs read from Money's top navigation** (ADR 0001): one tab per direct link of `nav.main` (today Transactions `/transactions`, Due soon `/`, Contracts `/contracts`, Spending `/spending`, Accounts `/accounts`), in Money's order, with Money's titles and the app's symbols, each with its own navigation stack. Money hides its nav in the app (the `Money-App native-nav/` token), so the tab bar is the only navigation. A new top page in Money becomes a tab with no new build; the last list is stored, so the bar is complete before the first page. No fixed tab of the app's own.
- **Every link replaces** the tab's page (ADR 0003): nothing is pushed and there is no back button; the page has a "‹" link back. A link to another tab's page switches to that tab, and tapping the selected tab brings its own page back. Forms open as sheets. Pull to refresh reloads the page.
- **Titles** come from each page's `<title>` (Money sets "Due soon", a provider's name, …).
- **Look** follows the web: light or dark with the iPhone's setting; the native bars use the system colours.
- **Offline or a server error** shows a native screen "Can't reach Money" with "Try again", never a blank page.
- **Links off `money.grekko.de`** open in Safari. Money has none today.
- Source documents (`/sources/:id`, Money's step 6) are not built yet; when they are, they open in a native preview (Quick Look), as depot-ios does with PDFs. That is a later change of this spec.

## Acceptance criteria

- **SB-1** Given a fresh install, when the Main Operator opens the app, then Money's Login shows as the Login screen with no tab bar; after it, Transactions (the first tab), with the tab bar showing Transactions, Due soon, Contracts, Spending and Accounts. A page that belongs to no tab, from a widget or a push, opens in Due soon (the tab `/`), else in the first tab.
- **SB-2** Given the Main Operator is signed in, when they relaunch the app, then Due soon shows without any login.
- **SB-3** Removed 2026-12-16 with Cloudflare Access.
- **SB-4** Given any page in the app, then Money's web `<nav>` is not shown, and the selected tab is the one the page was opened in.
- **SB-5** When the Main Operator taps a row on Due soon or Contracts, then the Contract page replaces the list in that tab, at its top, with the provider as its title and no back button; its "‹ Contracts" shows Contracts in the Contracts tab. A visit to the same page (a sort, another month) keeps its scroll position. The old page stays visible until the next has rendered.
- **SB-6** Given the iPhone is offline, when a page loads, then "Can't reach Money" and "Try again" show; "Try again" reloads once the iPhone is online.
- **SB-7** Given dark mode on the iPhone, then the pages and the native bars are dark.
- **SB-8** Given a Login with a wrong password, then Money's own error shows on the Login screen, and no other screen.
- **SB-9** Given a sign-in on the Login screen, then every tab opens signed in with no Login, and so does a sheet. Given a session that ends during use (a sign-out, an expired cookie), when a page lands on Money's Login (a tab's, a link's, a form in a sheet), then the Login screen is the window's root again with no tab bar, never a Login page in a tab; after the sign-in the tab bar is new, all five tabs sign in once, and a page a push or widget tap asked for opens first.
- **SB-10** Given a signed-in page, then the tab bar has one tab per direct link of Money's `nav.main`, in its order and with its titles; a path the app has no symbol for gets the neutral one.
- **SB-11** Given Money's nav gains, loses or renames a link, when the next page renders, then the tab bar follows; a tab that stays keeps its page and its selection; after a relaunch the bar shows the new list before the first page.
- **SB-12** Given a launch or a sign-in, then only the selected tab loads until a page other than the Login has rendered; then the other tabs load one at a time, so switching to one shows its page at once.
- **SB-13** When the Main Operator taps a link to another tab's page (Spending › "Contracts"), then that tab is selected with that page; a link to any other page (a Contract) replaces the current tab's page. A saved Cost closes its sheet and refreshes the page behind it (Spending, or a Contract).
- **SB-14** When the Main Operator taps the selected tab while it shows another page (a Contract), then the tab's own page shows; on its own page (also sorted, or another month) it stays, unless that page shows "Can't reach Money" (a filter that failed): then the tab's page loads.

## Checked on the simulator

Checked 2026-12-22 on an iPad Pro 13-inch (M5) and an iPhone Duo, iOS 27.3, against `bin/stub-server` (ADR 0005): SB-1 (the Login screen, no tab bar), SB-8, SB-9 (one sign-in opens all five tabs and a sheet; a session ended with `__logout` and met by a link, by a form in a sheet and by a cold widget link brings the Login screen back as the root, the widget's page after the sign-in; one `POST /session` each time; the preload starts again), SB-12 after each sign-in, SB-6 on the Login screen. Earlier checks of SB-9 (reload of tabs showing the Login) no longer apply. Checked the same day on an iPhone Duo after QA's findings: a return URL that answers 404 or 500 still ends in Due soon after one `POST /session`; a 502 on `POST /session` and the stub stopped before "go" show "Can't reach Money" with "Try again" on the Login screen.

Against `bin/stub-server`: SB-1, SB-2, SB-4 to SB-14. On the iPhone, with the live server: SB-1 (`docs/simulator-checks.md`).

Checked 2026-12-17 on iPhone Duo, iOS 27.3, against `bin/stub-server`: the Accounts tab with `building.columns`; signed in on that tab, the list with no back button; an account replaces the list; "‹ Accounts" brings it back. The bundled path configuration equals the served one (parsed JSON, live `money.grekko.de`).

Checked 2026-12-17 on iPhone Duo, iOS 27.3, against a Money dev server on its ADR 0006 branch: SB-5 (a Contract from Due soon and from a scrolled Contracts list opens at the top; "‹ Contracts" selects Contracts; the sort and the Spending month switch keep the scroll position), SB-13's forms (a save from Spending and from a Contract in Due soon closes the sheet and refreshes that page), SB-14 (Due soon and Contracts bring their page back; another Spending month stays), a cold widget link to a Contract (it replaces Contracts' page; retapping brings the list back). Against `bin/stub-server` the same day: SB-9 (cold, signed out, `money-ios://open?path=/contracts/12`, sign in on it, then Due soon and Gaps signed in).

Checked 2026-12-17 on iPhone Duo, iOS 27.3, against `bin/stub-server`: SB-13's forms (Add cost, the cost's edit and amount-change form open as sheets; each save closes the sheet and refreshes Spending) and its fragment link (`/contracts#c12` routes once, then only selects). QA checked SB-1, SB-9 to SB-12 and the rest of SB-13 on 2026-12-16.

Checked 2026-12-16 on iPhone Duo, iOS 27.3, against `bin/stub-server`: SB-9 (`money-ios://open?path=/contracts/12` cold and signed out, Gaps, back to Contracts, sign in: that Contract, then Due soon and Gaps signed in), SB-1 (a fresh install; no request for Contracts or Gaps).

Checked 2026-12-16 (QA) on iPhone Duo, iOS 27.1, against `bin/stub-server`: SB-1 without Access (a fresh install opens Money's Login, then Due soon with the three tabs). Checks before 2026-12-16 went through a fake Access login and are not repeated. Checked 2026-12-13 on iPhone 17, iOS 27.0, against `bin/stub-server`: SB-1 (fake Access, then Money's Login, then Due soon with the three tabs), SB-2 (terminate and launch: Due soon, no login; the Access cookie is kept with its JWT's expiry), SB-4, SB-5, SB-6, SB-7, SB-8. Checked 2026-12-14: SB-3 (Access ended through the stub's `/__access_logout` while on Contracts; a tap on a contract, the fake Access login, then that Contract in Contracts, no Money Login). Not yet on the iPhone.
