# Glossary

Terms of the Money iOS app. Terms of Money itself (Money, Contract Register, Cancel-by Date, Due soon, Gaps, Source, Login, Main Operator, Deadline reminder, Device, …) are defined in Money's `GLOSSARY.md` (in the Money repository) and mean the same here.

**Money iOS**:
The Main Operator's iPhone app for Money: the whole web UI through Hotwire Native, plus the Due soon widget. Used by the Main Operator alone, installed through TestFlight. Its display name on the iPhone is "Money".
_Avoid_: Money app (that can mean the Rails app), wrapper, client

**Tab**:
One tab of Money iOS's tab bar: a direct link of Money's top navigation (`nav.main > a`), read from the page, with its own navigation stack. Its path is its identity, its title Money's link text.
Code: `MoneyTab` in `MoneyKit`, `TabBarController`
_Avoid_: TabArea, section

**Due soon widget**:
The widget that shows the next deadlines of Due soon: on the Home Screen (small, medium) and the Lock Screen (rectangular). It reads Money's widget endpoint with the Widget token, never the app's cookies.
Code: `DueSoon/`, `WidgetAPI` and `DueSoonEntry` in `MoneyKit`
_Avoid_: Deadlines widget, Money widget

**Widget token**:
The one secret the Due soon widget sends: Money's read-only `widget_api.token` (bearer token). It lives in the iPhone's shared Keychain group, put there once on the Widget access screen. No Cloudflare Access service token goes on the iPhone; Money is no longer behind Access.
_Avoid_: API key, Schlüssel

**Widget access**:
The native screen of Money iOS where the Main Operator pastes the Widget token from the Mac's clipboard. It shows whether it is on this iPhone, never its value.

**Login screen**:
The native screen of Money iOS that is the window's root, without the tab bar, while there is no Money session: Money's own Login page in a plain web view. One sign-in there serves every Tab, sheet and native request, since they share one cookie store. A page that lands on Money's Login brings it back.
Code: `LoginViewController`, `AppRouter.showLogin`
_Avoid_: login tab, sign-in sheet
