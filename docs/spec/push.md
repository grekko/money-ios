# Journey: Deadline reminders as push notifications

Persona: the Main Operator. Screens: the iOS notification prompt, the Lock Screen and Notification Centre, then the page the reminder names.

Money (the server) sends each Due soon deadline's Deadline reminder twice, 7 days and 1 day before it, from its daily job with its own APNs key. The app only asks for permission, tells Money its device token and opens the target. The text is generic (decision 5): no provider, no date; the detail is behind the tap. Contract with Money: `README.md`, "Contract with Money", item 6.

## Payload

`payloads/reminder.apns` (made-up, shaped as Money's `docs/api.md`, "The push"): the body is "A contract deadline is in <n> days", "… is tomorrow" or "… is today"; `path` is the contract's page. The app takes any value that isn't a relative page as Due soon.

## Acceptance criteria

- **PR-1** Given the Main Operator signed in (a page other than Money's Login rendered) and iOS has not asked yet, then the app asks for notification permission once (alert, sound), not at launch and not while the Login screen shows. A refusal is final until they turn it on in iOS Settings; the next signed-in page load or the app becoming active then registers. The question comes only with a signed-in page, never at launch or when the app becomes active.
- **PR-2** Given permission (read from the iOS status, not from what the question answered: a late "Allow" after the app ended while it was open can answer `false`, and no page loads then), then the app registers with APNs when it is allowed and no token has arrived in this launch, on every signed-in page load and whenever the app becomes active (which includes launch and the question closing), and sends `POST /native/devices` (`apns_token` as lowercase hex, `environment` `sandbox` for Debug, `production` for Release) with the web view's session cookie. A failure that may pass (offline, 5xx, 401, 403, a redirect to the Login) is retried on the next signed-in page load, never in a tight loop; any other refusal (404, 422, another 4xx) is logged and that token is not sent again until the next launch; an acknowledged token is not sent again; a new token (APNs rotates it) is sent once.
- **PR-3** Given a reminder with `path`, when the Main Operator taps it (app closed, in background or open), then the app opens that page in its tab (as a widget tap, DW-10); when the tap launches the app, that page loads first. A `path` that is not relative (no leading `/`, starts with `//`, a backslash, whitespace) or none opens Due soon. A reminder never loads a foreign site. Signed out, the Login shows first and the page after it (SB-9).
- **PR-4** Given the app is open, when a reminder arrives, then it shows as a banner with sound.

## Kit tests

`PushLink.path` (PR-3), `NativeAPI.registerDevice` and `classify` (PR-2: which answers retry, which stop), `DeviceRegistration` (PR-1, PR-2): `PushTests.swift`.

## Checked on the simulator

2026-12-17 on iPhone Duo, iOS 27.3, merged app, against `bin/stub-server` and `simctl push`: PR-1 (no prompt on the Login, the prompt right after sign-in), PR-2 (`POST /native/devices` answered 204, again on the next launch), PR-3 (banner tapped from Gaps, with the app terminated and signed out: Contract 12 in Contracts, in place of the list, no back button; signed out after the Login; a tap with the app in the background was checked by QA), PR-4. Live check, 2026-12-17, against the production server: one Device row (environment `production`) got a test Deadline reminder (topic `de.grekko.money-ios`, pointing to a contract page) sent through production APNs, which accepted it; the tap on the iPhone opened that contract in Contracts with no back button (PR-3). The live server answered `POST /native/devices` with 204 on builds 41 and 47 (PR-2). PR-1 and PR-4 were not part of the live check.
