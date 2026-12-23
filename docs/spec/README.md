# Specification: Money iOS v1

The Specification Stage of the `ios-app-pipeline` Blueprint, as `rails-companion-ios` runs it: no Audit, Design System, Journeys or Mockups, because the app shows Money's existing web UI. The "screens" are live pages of `money.grekko.de`, the only Persona is the Main Operator, and there are no Mockup deltas.

## What the app adds to the web UI

| Addition | In v1 | Why |
|---|---|---|
| Native shell: Money's Login, native tabs read from Money's top navigation | yes | `sign-in-and-browse.md` |
| Due soon widget: Home Screen small and medium, Lock Screen rectangular | yes | Money's job is not missing a deadline; a glance at the Home Screen or Lock Screen is the cheapest reminder. `widget.md` |
| Push reminders (7 days and 1 day before each Due soon deadline) | yes (since 2026-12-16) | The Main Operator asked for them. Money's daily job sends them with its own APNs key; the text is generic ("A contract deadline is in 7 days"), no provider and no date, the detail behind the tap. `push.md` |
| Live Activity | no | Deadlines are days away, not minutes; a Live Activity ends after at most 8 hours on the Lock Screen. |
| Lock Screen action or control | no | Money is read-only today. "Mark cancelled" (step 6) could become one later. |
| iPad | yes (since 2026-12-19) | The Main Operator asked for the Depot-App's iPad layout: native on iPad, all orientations, tabs at the top with no sidebar, sheets as centred panels (ADR 0004). |

## Files

| Journey | File | Prefix |
|---|---|---|
| Sign in and browse Money | `sign-in-and-browse.md` | `SB` |
| The Due soon widget and Widget access | `widget.md` | `DW` |
| Deadline reminders as push notifications | `push.md` | `PR` |

Companion files: `approved-copy-2026-12-13.md` (approved native strings), `decisions.md` (the decisions of this Specification, each with its default), `payloads/widget.json` (made-up widget answer, for Kit tests and `bin/stub-server`). A spec nearing 50 KB (`bin/md-size` warns at 48 KB) splits at its headings into parts flat beside it.

## Contract with Money

What Project "Money" builds for this app, handed over as a Handoff (the iOS repo never edits the Money repository). Until it is live, the app is checked against `bin/stub-server`. Money's own API alignment may add its API first; the widget endpoint then joins it and follows Money's `docs/api.md`.

1. **Hotwire Native** (`rails-hotwire-native` SKILL.md, New app step 2, from its `files/rails/`). Turbo already loads in `<head>` with `data-turbo-track: reload`.
   - `native_test.rb` requests every page with the Hotwire Native user agent and passes.
   - The native variant (`request.variant = :native` when `hotwire_native_app?`) hides the layout's `<nav>` (SB-4). *Since 2026-12-16 (ADR 0001):* the layout's nav is `nav.main`, its top pages as its direct `a` children (the app's tabs, SB-10). It is rendered for a browser and for a user agent with `Money-App native-nav/` (matched without its number), left out for a Hotwire Native user agent without it (builds before ADR 0001, which have fixed tabs), and hidden under the token by a body class `native-nav` and `body.native-nav nav.main { display: none; }`, kept in the DOM for the app's script. `native_test.rb` covers all three.
   - The app's user agent starts `Money iOS; app-version: <x.y.z>; Money-App native-nav/1;`; Money logs nothing from it but may gate on it later.
   - `GET /native/path_configuration/ios_v1.json`, public (no Login: the app reads it before sign-in), from a YAML in Money:
     ```json
     {
       "settings": {},
       "rules": [
         { "patterns": [".*"], "properties": { "context": "default", "pull_to_refresh_enabled": true } },
         { "patterns": ["^/transactions$", "^/$", "^/contracts$", "^/spending$", "^/accounts$"], "properties": { "presentation": "replace_root", "animated": false } },
         { "patterns": ["/new(\\?|$)", "/edit(\\?|$)"], "properties": { "context": "modal", "pull_to_refresh_enabled": false } },
         { "patterns": ["^/session/new$", "^/session$"], "properties": { "context": "default", "presentation": "replace_root", "pull_to_refresh_enabled": false } }
       ]
     }
     ```
     The tab roots replace their stack without UIKit's push animation (a new top page in `nav.main` needs its rule here too, ADR 0001; `animated: false`, ADR 0002). After the Login, the first tab's page (Transactions) takes the Login page's place instead of being pushed on top of it (decision 9; since ADR 0005 the Login is the Login screen, not a tab's page, and the `/session` rule only mirrors Money's file). Money's forms (`/costs/new`, `/costs/<id>/edit` with its amount-change form) open as sheets, so their `refresh_or_redirect_to` closes the sheet and refreshes the page behind (SB-13). Money's pages make every link and form a `replace` visit and give a Contract "‹ Contracts" (ADR 0003, Money ADR 0006); the Login rule comes after them and sets `context: default`, since `/session/new` also matches `/new`. The app bundles the same file (`App/path-configuration.json`) as its fallback; a Rails test pins the JSON.
   - Besides the path configuration, only `/native/devices` (item 6).
2. **Widget endpoint**: `GET /api/v1/widget`, `Api::V1::WidgetController < Api::BaseController`, guarded by its own read-only token `widget_api.token` (128 hex characters, `expected_token`), rate-limited to 60/min on its own counter and before the token check (`rate_limit …, prepend: true`), 401 bare. The answer, made up (the same as `payloads/widget.json`):
   ```json
   {
     "generated_at": "2026-12-13T21:40:00+01:00",
     "days": 90,
     "count": 6,
     "deadlines": [
       { "date": "2026-12-14", "kind": "cancel_by", "provider": "Musterversicherung AG", "contract_id": 12, "guess": false }
     ]
   }
   ```
   `count` and `deadlines` are Due soon's rows for the same 90 days, in its order; `deadlines` holds the first 5. `guess` is `Deadline#guess?`. The response body is never logged; `provider` is on `SENTRY_PII_PARAMS` already.
3. **No Cloudflare Access**: since 2026-12-16 Money has none (Money's ADR 0003). The widget's bearer token is the only guard; there is no Access service token on the Mac or the iPhone.
4. **Keychain on the Mac**: `widget_api.token` stored in the Mac's Keychain, the source for the iPhone (`rails-companion-ios/reference/native-api.md`, "Putting the token on the iPhone"). Money's `docs/api.md` names it, never a value.
5. **Done when** Money reports it deployed and, from the Mac: `/api/v1/widget` answers 401 with no header or a wrong bearer token, and 200 with the fixture's shape with the widget token alone; `/native/path_configuration/ios_v1.json` answers 200. The earlier `/api/v1/ping` 403 and service-token clause and the "behind the Access login" clause are superseded by Money's ADR 0003 (`/api/v1/ping` answers 401 now).
6. **Push reminders** (`push.md`): `POST /native/devices` with the Login's session cookie and JSON `{ "apns_token": "<hex>", "environment": "sandbox" | "production" }`, answered 204; Money's daily job sends the reminders with its own APNs key (topic `de.grekko.money-ios`) with `path: "/contracts/<id>"`. Money's `docs/api.md`, "For Money iOS: push reminders", is the contract.

## Open questions

All answered by their defaults, approved 2026-12-13 (`decisions.md`).

1. Provider names on the Home Screen widget: shown, hidden when locked (decision 3, amended 2026-12-14).
2. Push reminders: later, with Money's step 6 (decision 5).
3. Password AutoFill for Money's Login (an `apple-app-site-association` on `money.grekko.de`): skipped, since the Login is typed once (decision 6).

## Copy awaiting approval

Needs the Main Operator's approval (2026-12-14, one-line paste; they replace the same-numbered lines of `approved-copy-2026-12-13.md` once approved):

- Widget access text: "Lets the Due soon widget read Money. Copy the token from the Mac, then paste it here." (was "…Copy the three lines from the Mac, then paste them here.")
- Refused paste: "Copy the token from the Mac first" (was "Copy one or three lines from the Mac first")

Other approved copy: `approved-copy-2026-12-13.md`.
