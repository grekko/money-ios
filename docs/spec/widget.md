# Journey: The Due soon widget

Persona: the Main Operator. Screens: the iOS Home Screen with the Due soon widget (small, medium), the Lock Screen with its rectangular form, the app's Widget access screen, then Money iOS.

## Data

`GET https://money.grekko.de/api/v1/widget` with one header: `Authorization: Bearer <widget_api.token>`. The bearer token is its only guard (Money is no longer behind Cloudflare Access since 2026-12-16); no Access service token goes on the iPhone. The answer (contract: `README.md`, "Contract with Money"; fixture: `payloads/widget.json`, made up):

- `generated_at`: ISO 8601 with offset.
- `days`: the window, 90, as Due soon.
- `count`: how many deadlines Due soon shows in that window.
- `deadlines`: the first 5 of them, in Due soon's order (soonest first), each `date` (ISO 8601 day), `kind` (`cancel_by`, `special_cancellation_until`, `fixed_price_ends`, `ends`), `provider`, `contract_id`, `guess` (true when Due soon marks it "guess").

The days left are counted on the iPhone, from `date` and the device's today, so they stay right after midnight without a request. A `date` that isn't a real `YYYY-MM-DD` day makes the whole answer invalid: the widget keeps the last good answer with "not updated" (DW-7), and a broken date never reads as "today".

## Behaviour

- **Small**: the soonest deadline: its days left large ("today", "tomorrow", "in 12 days", the web's `days_left` words), its provider (up to 2 lines, cut with "…"), its short kind and date ("Cancel by · Mon 14 Dec"), and "+5 more" when `count` is more than 1.
- **Medium**: up to 4 deadlines, one line each: provider (cut with "…"), short kind, days left right-aligned with tabular digits. Footer: "6 due in 90 days" and the time of `generated_at`.
- **Lock Screen, rectangular**: no provider, since anyone holding the locked iPhone sees it: "Due soon", "Next: in 12 days" (the short kind after it when it fits), "6 in 90 days".
- **Short kinds** (from `kind`, in the Kit): `cancel_by` "Cancel by", `special_cancellation_until` "Special cancel ends", `fixed_price_ends` "Price guarantee ends", `ends` "Contract ends"; an unknown kind "Deadline". A `guess` deadline adds " · guess", as on Due soon.
- **Urgency**: a deadline today, tomorrow or within 7 days shows its days left in orange with an exclamation mark symbol before it; later ones are plain. Never green or red (the colour rule in `AGENTS.md`); the symbol and the words carry it without colour too.
- **Old Widget access items**: build 8 reached the Main Operator's iPhone through TestFlight with the three-token widget, so the app's launch-time deletion of the old `cf-access-client-*` items stays.
- **Locked iPhone**: the widget extension carries the entitlement `com.apple.developer.default-data-protection` = `NSFileProtectionComplete`, so a locked iPhone (Lock Screen, StandBy, Always On) shows the placeholder instead of the content, and the content comes back after unlock, like a notification preview set to "When Unlocked" (`rails-companion-ios/reference/native-api.md`, "Privacy"). The provider names on the Home Screen widget stay `privacySensitive` as a second layer, which on its own hides nothing by default: Apple ties it to Settings › Face ID & Passcode › Allow Access When Locked. The placeholder and the gallery draw made-up deadlines, never the cache. Unverified until the device test (`docs/simulator-checks.md`, "On the iPhone only").
- **Tap**: the small widget and the medium footer open Due soon in the app; a medium row opens its Contract (`/contracts/<contract_id>`), through the URL scheme `money-ios://` with a relative path, which the app checks like a push path (one leading `/`, no host). The Lock Screen widget opens Due soon.
- **Refresh**: one request per timeline, the next one asked for after 30 minutes (iOS decides the real interval); each timeline also holds an entry at the next local midnight, so the days left count down even without a request.
- **Answers** (classified in the Kit, `rails-companion-ios/reference/native-api.md`, "The widget pattern"): the call refuses redirects (`NoRedirects`), and only an answer from `https://money.grekko.de` (scheme, host and port) counts. 200 with a JSON Content-Type is new data, cached in the extension. 401 (wrong bearer token), 403 and any 3xx (not expected; never followed) show "Widget access missing". HTML, 429, 5xx, offline and another origin keep the last good answer with "not updated" after the time; without one, "Money not reachable".
- **Widget access** (native screen, opened from a key button in Due soon's navigation bar, and by `money-ios://widget-access`, the tap of the "Widget access missing" state): a short text, a `PasteButton` "Paste widget access", and a line saying whether the Widget token is on this device ("Widget access is on this device", "No widget access on this device yet"; since 2026-12-19, for the iPad). Pasting takes one non-empty line (trimmed, no spaces). The app writes the shared Keychain item, empties the clipboard, reloads the widgets and shows "Saved", never the value. Anything else shows "Copy the token from the Mac first" and writes nothing. If the Keychain refuses the write, it shows "Couldn't save the token. Try again." and leaves the clipboard as it is. At launch the app deletes the `cf-access-client-*` items an earlier build stored. How the value reaches the clipboard: `rails-companion-ios/reference/native-api.md`, "Putting the token on the iPhone".

## Acceptance criteria

- **DW-1** Given the fixture and today 2026-12-13, then the small widget shows "tomorrow" in orange with the symbol, "Musterversicherung AG", "Cancel by · Mon 14 Dec" and "+5 more".
- **DW-2** Given the fixture, then the medium widget shows the first 4 deadlines, the long fitness studio name cut with "…" and marked "guess", and the footer "6 due in 90 days · 21:40".
- **DW-3** Given the fixture, then the Lock Screen widget shows "Due soon", "Next: tomorrow" and "6 in 90 days", and no provider.
- **DW-4** Given a deadline 7 days away, then its days left are orange with the symbol; given one 8 days away, plain.
- **DW-5** Given no Widget token on the iPhone, then the widget sends no request and shows "Widget access missing" with "Open Money › key button"; when the Main Operator taps it, the app opens the Widget access screen.
- **DW-6** Given a 401, a 403 or a 3xx from Money's own host, then the widget shows "Widget access missing" and no deadlines.
- **DW-7** Given offline, HTML, 429 or 5xx after a good answer, then the widget keeps the last deadlines, with "<time> · not updated" in the footer (medium) or a line of its own (small); without an earlier answer, "Money not reachable".
- **DW-8** Given `count` 0, then the widget shows "Nothing due in 90 days".
- **DW-9** Given the last answer is from yesterday, then the time shows with its date ("13 Dec 21:40"), and the days left count from today (the midnight entry).
- **DW-10** When the Main Operator taps a medium row, then the app opens that Contract; tapping elsewhere opens Due soon. A page that belongs to no tab, from a widget or a push, opens in Due soon (the tab `/`), else in the first tab.
- **DW-11** Given one line on the clipboard, when the Main Operator taps "Paste widget access", then the Keychain item is written, the clipboard is empty, "Saved" shows and the widget reloads; given anything else (empty, two or more lines, a line with spaces), "Copy the token from the Mac first" shows and nothing is written; given one line the Keychain refuses to store, "Couldn't save the token. Try again." shows and the clipboard keeps the line.
- **DW-12** Given an answer from another origin (another host, or Money's host on another scheme or port), then it counts as "not updated", never as data; and given a 200 whose Content-Type isn't JSON, the same.

## Kit tests

`Packages/MoneyKit/Tests/MoneyKitTests/`: DW-1 to DW-4, DW-6 to DW-9, DW-12 against the fixture (days left, short kinds, urgency, the answer's classification: 3xx, the Content-Type check, other origins), the request without any `CF-Access-*` header, the paste parsing of DW-11 and the widget-access link of DW-5.

## Checked on the simulator

Against `bin/stub-server` (it serves the widget endpoint and the fixture): DW-1 to DW-10, small, medium and Lock Screen, light and dark. On the iPhone: DW-11 and live data from `money.grekko.de` (Brief's Done when).

Checked 2026-12-13 on iPhone 17, iOS 27.0, against `bin/stub-server`: DW-11 (three lines, "Saved", clipboard empty), DW-1 small, DW-2 and DW-4 medium (light), DW-7 medium (dark, stub stopped), DW-10 (a medium row opened its Contract in Contracts), DW-6 (one wrong line: "Widget access missing"), DW-5 (after `simctl keychain reset`: the same, and no request), DW-3 (the Lock Screen's rectangular widget, no provider). Not on the simulator: DW-8, DW-9, DW-12 (the Kit tests cover them). Not yet on the iPhone.

Re-checked 2026-12-14 on iPhone 17, iOS 27.0, against `bin/stub-server`, after the one-token change (the checks above predate it): DW-11 (one line saved, clipboard empty; two lines refused), DW-1 small with the bearer token alone, DW-6 with Access's 302 (`/__widget_bypass_off`: "Widget access missing"), DW-5's tap (the widget opened Widget access; `money-ios://widget-access` opened it on a warm and a cold launch). `URLSession.shared.data(for:delegate: NoRedirects())` hands back the 302 with the request's own URL (a macOS script against the stub); a plain session follows it. Not on the simulator: the entitlement's effect on a locked iPhone (the signed `.appex` carries `com.apple.developer.default-data-protection` in its `-Simulated.xcent`), the deletion of old `cf-access-client-*` items.

Checked 2026-12-16 on iPhone Duo, iOS 27.1, against `bin/stub-server`, without Access: DW-10 (`money-ios://open?path=/contracts/12`, the widget tap's URL, warm: that Contract in Contracts; cold and signed out: Money's Login, then that Contract through Money's own `return_to`), DW-5 (`money-ios://widget-access` cold and signed out: the sheet over Money's Login, after "Close" the Login, then Due soon with no sheet; opened twice: one sheet), DW-11 ("Saved", clipboard empty), DW-2 medium (the fixture's four rows and "6 due in 90 days"). The taps on the widget itself were not driven.

Checked 2026-12-24 on iPhone 17 (3 of 3 runs each), iPhone Duo and iPad Pro 13-inch (M5) (1 each), iOS 27.3, against `bin/stub-server`: DW-10's tab's own page (`path=/` and `path=/contracts` while the tab showed a Contract: that tab's list or Due soon, one request for it, none for `/contracts/12`; also under the Widget access sheet, and with a push without `path`). The tap on the widget itself was not driven.
