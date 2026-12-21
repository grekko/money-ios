# Checking on the simulator

How to run and check Money iOS on a simulator against `bin/stub-server`. Logic in `Packages/MoneyKit` is checked with `swift test` instead (`bin/check` runs both).

## Setup

1. Simulator: only through `bin/simulator` (sandbox off; usage and rules in its docstring): `udid=$(bin/simulator create "iPhone Duo")`, `bin/simulator boot $udid` (Bash timeout 600000 ms; exit 75: `AGENTS.md`, Simulators), `bin/simulator down` before `cc done`.
2. `bin/stub-server` with `run_in_background`, no port: it prints `http://localhost:<port>` on its first line (read the task's output once). Stop it with TaskStop. It plays Money with made-up data, Money's Login (any email, password `stub`) and the widget endpoint (bearer token `stub`); the rest is in its docstring.
3. Build signed for the simulator (the shared Keychain group needs the entitlements, so not `CODE_SIGNING_ALLOWED=NO`), with the widget pointed at the stub:
   ```
   xcodebuild -quiet -jobs 5 -project Money.xcodeproj -scheme Money -configuration Debug -destination "id=$udid" \
     -derivedDataPath build -clonedSourcePackagesDirPath build/SourcePackages -IDEPackageSupportDisableManifestSandbox=YES \
     'OTHER_SWIFT_FLAGS=$(inherited) -disable-sandbox' MONEY_BASE_URL=http://localhost:<port> build
   xcrun simctl install $udid build/Build/Products/Debug-iphonesimulator/Money.app
   xcrun simctl spawn $udid defaults write de.grekko.money-ios baseURL http://localhost:<port>
   xcrun simctl launch $udid de.grekko.money-ios
   ```
   Without signing (`CODE_SIGNING_ALLOWED=NO`) the shared Keychain group is missing and Widget access can't save.
4. Taps by name: `MCP_DEVICE=$udid python3 bin/mcp.py tap '{"label": "Contracts", "type": "Button"}'` (Bash timeout 600000 ms, no `timeout` wrapper). On a fresh simulator the first call only starts the agent and exits 4: relaunch the app and run it again; for an alert ("Open in Money?"), just run the tap again. Only the first `openurl` on a simulator asks, so tap "Open" only if iOS asks.
   A tab lists as `Button`: tap it with that `type`, since a page title or a link can share its label.
   After the first sign-in on a fresh install, iOS asks "“Money” Would Like to Send You Notifications", which hides the tab bar from the element list: tap "Allow" by name ("Don’t Allow" when the check doesn't need push).
   Never use `simctl pbcopy`/`pbpaste` for the clipboard: on iPhone Duo they don't reach the simulator, and `pbpaste` prints the Mac's own clipboard, which can hold a secret.
5. Screenshots: `xcrun simctl io $udid screenshot --display=1 f.png` (iPhone Duo has 2 displays).
6. Logs: `xcrun simctl spawn $udid log show --info --predicate 'subsystem == "de.grekko.money-ios"' --last 5m`. A Debug build logs `money-debug-hooks-compiled, base <url>` at launch.
7. Money's Login fields carry their placeholder as `value`, not as a label, so `mcp.py tap` can't find them by name: list the screen (`mobile_list_elements_on_screen`) and tap the field's position from that list. After typing the email, list the screen again before tapping the password field: the page scrolls. An alert above the form moves them down. With the keyboard up, "Sign in" names three elements: submit with `tap '{"label": "go"}'`.
8. Home Screen: `xcrun simctl terminate $udid de.grekko.money-ios` gets there (the HOME button press doesn't work on iPhone Duo); the Money icon may sit on the second page; swipe with `"y": 600` (a `y` below the screen does nothing), and stop before the App Library (one swipe too many), whose icon menu offers only "Delete App".
9. A fresh sign-in again: `curl http://localhost:<port>/__logout` (the web views' cookies can outlive `simctl uninstall`).

## Checks

| Criterion | Steps | Expect |
|---|---|---|
| SB-1 | Fresh install, launch | "Sign in" (Money's Login); `stub` as password; then Due soon with the tabs Due soon, Contracts, Gaps, Spending, Accounts |
| SB-2 | Relaunch (`simctl terminate`, `launch`) | Due soon, no login |
| SB-4 | Each tab | No web nav row at the top; the tab is selected |
| SB-5 | Tap "Musterversicherung AG" on Due soon; "‹ Contracts". Contracts: scroll down, "amount"; open the last card | Its Contract page at the top, titled with the provider, no back button, the old page visible until it renders; "‹ Contracts" selects Contracts with its list. The sort keeps the scroll position. The sort, Spending's "Next month ›" and "‹ Contracts" don't slide in like a push: the old page holds, then the new one is there in place. To tell them apart, run `xcrun simctl io $udid recordVideo --display=1 v.mov` around the tap, then `ffmpeg -i v.mov -fps_mode passthrough f%03d.png` and count the frames: about 40 for a push, 8–10 for an in-place swap. The stub serves the bundled path configuration; before calling the push fixed on a device, check that `curl -s https://money.grekko.de/native/path_configuration/ios_v1.json` has `"animated":false` in the tab roots' rule. Contracts: scroll to the end, "Only one": the one row shows, no blank screen |
| SB-6 | Gaps › "Broken" | "Can't reach Money" with "Try again"; "Try again" shows "Healed" |
| SB-7 | `xcrun simctl ui $udid appearance dark` | Pages and bars dark |
| SB-8 | `__logout`, relaunch, PIN, a wrong password | Money's "Try another email address or password." on its Login page |
| SB-9 | `__logout`, `simctl terminate`, cold `openurl 'money-ios://open?path=/contracts/12'`, "Open" if iOS asks; tap Gaps (Login; Due soon already loaded at launch: a tab that never loaded proves nothing), tap `{"label": "Contracts", "type": "Button"}`, sign in there; tap Due soon, tap Gaps | The Contract; then Due soon (with the key button) and Gaps show their pages, no "Sign in"; the stub logs `GET /` and `GET /gaps` right after `POST /session` |
| SB-10 | `curl "localhost:$port/__nav?l=Due%20soon:/&l=Contracts:/contracts&l=Budget:/budget"`, pull Due soon to refresh | Tabs Due soon, Contracts, Budget (neutral symbol); `curl localhost:$port/__nav` and another refresh bring Money's five back |
| SB-11 | Tap `{"label": "Contracts", "type": "Button"}`, open a Contract; `__nav` without Gaps, pull Due soon… (any page) to refresh; then `simctl terminate`, `launch` | Gaps is gone, Contracts still selected on its Contract; after the relaunch the bar has no Gaps before the first page (stub log: the first request comes after the bar shows) |
| SB-12 | `simctl terminate`, `launch`; read the stub's log | `GET /` first, then `/contracts`, `/gaps`, `/spending`, `/accounts`, each after the one before it answered; tapping Gaps shows its page with no request |
| SB-13 | Spending › `{"label": "Contracts", "type": "Link"}`; Spending › "Row 12" (`/contracts#c12`), twice; Spending › "Musterversicherung AG 3,65 €/month"; Spending tab again; Spending › "Add cost" › "Save"; Spending › "Musterstream 4,37 €/month" › "Save", and again › "Change amount"; Due soon › Contract 12 › "Musterstream" › "Save" | The Contracts tab selected with Contracts and no request; "Row 12" selects Contracts and routes `/contracts#c12` once (stub log), the second time only selects; the Contract replaces Spending, no back button; "New cost" and "Musterstream" open as sheets, each save closes its sheet and refreshes the page behind (Spending; the Contract in Due soon) (stub: `GET /refresh_historical_location`, then that page) |
| Accounts | Fresh install; on the Login tap `{"label": "Accounts", "type": "Button"}`, sign in there, "Don’t Allow"; tap `{"label": "Girokonto 1.234,56 € Musterbank", "type": "Link"}`, then `{"label": "‹ Accounts", "type": "Link"}` | The bank symbol on the tab; the account replaces the list, no back button; "‹ Accounts" shows the list; after the Login the list, no back button |
| SB-14 | Due soon › "Musterversicherung AG", tap Due soon; Spending › "Musterversicherung AG", tap Spending; tap `{"label": "Contracts", "type": "Button"}` › "amount", tap `{"label": "Contracts", "type": "Button"}`; Contracts, scroll to the end, "Failing filter", tap `{"label": "Contracts", "type": "Button"}` | The tab's own page again; the sorted list stays (no request in the stub log); from "Can't reach Money" the Contracts list loads |
| PR-1, PR-2 | Fresh install, sign in; "Allow" | No prompt on the Login, then "“Money” Would Like to Send You Notifications"; the stub prints `device sandbox <hex>` and `POST /native/devices` 204. No token on a simulator that just booted for the first time: shut it down, boot it again |
| PR-3, PR-4 | Only after "Allow": `xcrun simctl push $udid de.grekko.money-ios docs/spec/payloads/reminder.apns` on Gaps (`simctl push` must print `Notification sent`; check the banner shows, by screenshot, before tapping), then with the app terminated, then signed out (terminate, `curl http://localhost:<port>/__logout`); tap the banner about a second after the push, while it shows (it isn't in the element tree: tap its position, about x 200 y 57 on iPhone Duo) | A banner, then the Contract in the Contracts tab, in place of the list (no back button); signed out, the Login first and the Contract after it |
| DW-5 | `xcrun simctl keychain $udid reset` (Keychain items survive `uninstall`), reinstall, back to the Home Screen; tap the widget | "Widget access missing", "Open Money › key button"; the tap opens the Widget access screen (a cold launch too: `xcrun simctl openurl $udid money-ios://widget-access`, then tap "Open" if iOS asks with its "Open in Money?" alert). Signed out: fresh install, `curl localhost:$port/__logout`, `simctl terminate`, cold `openurl`, "Open" if iOS asks: the sheet shows over Money's Login; after "Close", the Login leads to Due soon with no sheet. With the key button's sheet already open: `openurl money-ios://widget-access`, "Open" if iOS asks: exactly one sheet (`mcp.py tap '{"label": "Close"}'` finds one element, also with no token stored: the status line is one Text, its icon inline) |
| DW-11 | `MCP_DEVICE=$udid python3 bin/mcp.py mobile_clipboard '{"action":"set","text":"stub"}'`; in the app, the key button on Due soon › "Paste widget access" | "Saved", "Widget access is on this device"; the clipboard ends empty: `mobile_clipboard '{"action":"get"}'` prints nothing |
| DW-1, DW-2 | Home Screen: add the Due soon widget, small and medium (quickest: a 1500 ms long-press on the Money icon › "Medium-sized widget"; or Edit › Add Widget) | The fixture's deadlines as the spec says, days counted from today |
| DW-3 | Lock Screen (swipe down from the top-left corner on the Home Screen), long-press it › Customize › Lock Screen › Add Widget › Money › "Money, Due soon" | "Due soon", "Next: …", "6 in 90 days", no provider |
| DW-6 | `MCP_DEVICE=$udid python3 bin/mcp.py mobile_clipboard '{"action":"set","text":"wrong"}'`, paste, back to the Home Screen | "Widget access missing" (401) |
| DW-7 | Stop the stub, reinstall the app to force a reload | The last deadlines with "· not updated" |
| DW-10 | Tap a medium row; tap the small widget | That Contract in the Contracts tab; Due soon |
| iPad (ADR 0004) | `bin/simulator create "iPad Pro 13-inch (M5)"` (any iPad), sign in; `xcrun simctl ui` can't rotate: rotate with Device › Rotate in Simulator or `mobile_set_orientation`, landscape and portrait | Fills the screen; the tabs Due soon, Contracts, Gaps, Spending, Accounts in a bar at the top, no sidebar, no sidebar button; the page title at the leading edge; "Add cost" and the key button's Widget access open as centred panels |

The widget doesn't refetch after a family switch or a new payload: reinstall the app (`xcrun simctl install`), launch it and go back to the Home Screen.

## On the iPhone only

- SB-1 with the live server.
- DW-11 with the real Widget token (`rails-companion-ios/reference/native-api.md`, "Putting the token on the iPhone"), then live data from `money.grekko.de`.
- The device test of `rails-companion-ios/reference/native-api.md`, "Device test, to be done once", widget rows (the simulator has no real passcode lock): the Due soon widget with Settings › Face ID & Passcode › Allow Access When Locked › Lock Screen Widgets on and off, checking Lock Screen accessory, StandBy, Always On, Today View, the first unlock after a long locked period, a locked reload whose fetch fails (stop the stub: does the cached answer come back?) and the Mac's widget gallery. Money's result goes to `learn`, which replaces that table.
