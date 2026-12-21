# Money iOS

Personal iPhone and iPad companion app for the self-hosted [Money](https://money.grekko.de) Rails app: wraps the web UI (Due soon, Contracts, Gaps, Spending, Accounts) through [Hotwire Native](https://github.com/hotwired/hotwire-native-ios), adds native tabs read from the page's navigation, push deadline reminders, and the **Due soon** Home Screen and Lock Screen widget.

This is a single-operator personal app distributed via private TestFlight — there is no public App Store listing or public TestFlight link.

Stage: TestFlight (Implementation approved 2026-12-14)

## Layout

- `App/` — iOS/iPadOS Hotwire Native shell, tab bar, push registration, Widget access screen, and `#if DEBUG` hooks (`App/Debug/`)
- `DueSoon/` — WidgetKit extension (Home Screen small/medium and Lock Screen rectangular)
- `Shared/` — code shared between `Money` and `DueSoon` (Keychain helper, redirect policy)
- `Packages/MoneyKit/` — UIKit-free Swift package with unit tests runnable on macOS (`swift test`)
- `project.yml` — XcodeGen specification (`Money.xcodeproj` is generated and git-ignored)
- `bin/` — local check, stub server, git hooks, and TestFlight helpers
- `docs/` — [Specification](docs/spec/README.md), [ADRs](docs/adr/), and [simulator checks](docs/simulator-checks.md); domain terms in [GLOSSARY.md](GLOSSARY.md); agent rules in [AGENTS.md](AGENTS.md)

## Building and testing locally

You do not need access to `money.grekko.de` or Apple signing credentials to run tests or an unsigned simulator build.

**Requirements:** Xcode (with the iOS 26 SDK), Swift 6.2+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), and [gitleaks](https://github.com/gitleaks/gitleaks) (`brew install gitleaks`) for the pre-commit hook.

```bash
# Run MoneyKit unit tests on macOS
cd Packages/MoneyKit && swift test --scratch-path ../../build/kit

# Generate Money.xcodeproj and build unsigned for the iOS Simulator
xcodegen generate
xcodebuild -project Money.xcodeproj -scheme Money -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build -clonedSourcePackagesDirPath build/SourcePackages \
  CODE_SIGNING_ALLOWED=NO build
```

To try the app interactively against synthetic fixture data (`Muster…`, password `stub`, widget bearer token `stub`), start the local stub server and point a Debug build at it via `xcrun simctl`:

```bash
bin/stub-server
# Prints http://localhost:<port> on its first line; point the simulator at it:
xcrun simctl spawn <udid> defaults write de.grekko.money-ios baseURL http://localhost:<port>
```

See [docs/simulator-checks.md](docs/simulator-checks.md) for the full simulator flow. *(Note: `bin/simulator` and `bin/mcp.py` are optional internal automation shims; outside contributors can use `xcrun simctl` directly.)*

## License & Security

- Licensed under the [MIT License](LICENSE).
- To report a security issue, see [SECURITY.md](SECURITY.md).
