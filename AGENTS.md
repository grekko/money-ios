# AGENTS.md

This repo builds the iPhone and iPad App Money iOS (display name "Money"): the Money app's Companion App for the Main Operator, bundle `de.grekko.money-ios`, team `G42DG8HWAK`. It wraps the Money web app (the Money repository, Project "Money").

The App follows the `ios-app-pipeline` skill with only these Stages: Specification, Implementation, TestFlight. Audit, Design System, Journeys and Mockups are skipped because it shows the existing web UI. The current Stage is the `Stage:` line in `README.md`. Each Stage ends when the user approves its output; update the `Stage:` line in the same commit as the approval. Built from blueprint `rails-companion-ios`.

- The server side (Turbo on its pages, `/native/*` endpoints, the widget endpoint, path configuration, sending pushes) belongs to the Project "Money"; never edit the Money repository from here. Hand each change over as a Handoff to "Money"; the contract: the "Contract with Money" section of `docs/spec/README.md`.

## Layout

`docs/spec/` (Specification; push payloads in `docs/spec/payloads/`), `docs/adr/`, `docs/simulator-checks.md`, `bin/` (helpers), `Packages/MoneyKit`, `App/`, `DueSoon/` (the widget extension), `Shared/` (code in the app and the extension), `project.yml`.

- A Markdown file over about 50 KB comes back cut short from a plain Read: split it at its headings into parts that lie flat beside it, the core listing its parts at the end (a spec: the file table in `docs/spec/README.md`). `bin/md-size` refuses one on every commit; a finished file that is only grepped can be exempted in `bin/md-size-exempt.txt`.
- `Money.xcodeproj` is git-ignored and generated from `project.yml`. `bin/git-hooks/` regenerates it after every merge, commit and checkout (setup: the header of `bin/git-hooks/xcodegen`). Without the hooks, run `xcodegen generate` yourself.

## Where code goes

- Logic without UIKit, WebKit, WidgetKit or ActivityKit goes in `Packages/MoneyKit`, test-first: `cd Packages/MoneyKit && swift test --disable-sandbox --scratch-path ../../build/kit` (`--disable-sandbox`: SwiftPM's manifest sandbox can't start inside a sandboxed Session, which macOS refuses to nest; `bin/check` passes the same to `xcodebuild` as `'OTHER_SWIFT_FLAGS=$(inherited) -disable-sandbox'` and `-IDEPackageSupportDisableManifestSandbox=YES`).
- `App/` is glue only. Debug-only hooks live in `App/Debug/` (files named `Debug*.swift`, excluded from Release) behind `#if DEBUG`; `App/ReleaseHooks.swift` holds their empty Release counterparts. A new Debug-only hook needs a line in `bin/release-gate-list.txt` in the same commit.
- Build with `-derivedDataPath build -clonedSourcePackagesDirPath build/SourcePackages`.
- Release builds always use `https://money.grekko.de`; Debug builds take `xcrun simctl spawn <udid> defaults write de.grekko.money-ios baseURL http://localhost:<port>` (never a launch argument).

## Simulators

- Create, boot and shut down simulators only with `bin/simulator` (skill `ios-app-pipeline`, `reference/devices.md`): `create "<device>"`, `boot <udid>` (returns once booted; at the Mac-wide cap it waits itself for a slot, up to 540 s, naming the holders; exit 75 after that: run it again, never write your own retry loop, and on a second exit 75 in a row follow its message (Needs you entry; a holder goes only through the Command Center's `bin/cc simulator shutdown` after the Main Operator's Go with); run it with a Bash timeout of 600000 ms or in the background: the wait plus the boot can pass 10 minutes, and a killed call leaves the simulator booting, so run `boot` again), `down` before the Command Center's `bin/cc done`. Drive them through `bin/mcp.py` (tap by name with its `tap`, and name elements, never positions, in check docs), with a Bash timeout of 600000 ms and no `timeout` wrapper: it caps every answer and the whole run (540 s; split long tool lists across calls), waits for an `agent install` an earlier call left running, checks the agent's port before every call and stops on a shared one; when it stops, follow its message.
- Run, stub and drive the App: `docs/simulator-checks.md`. Read the App's output with `xcrun simctl spawn <udid> log show`; `simctl launch --console` panicked this Mac's kernel, so it is never used.

## TestFlight

`bin/deploy` (the Project's deploy command) uploads a build when app code changed and waits until it is in the internal group. By hand: `bin/testflight` from a clean checkout; it runs `bin/release-gate` on the archive and stops before the upload if a check fails. After an upload, write the build's notes to a file (a bullet list, one line per user-visible change since the previous build, in plain words) and run `bin/testflight-wait --build <number> --notes <file>` in the background; omit `--attach` for this TestFlight-only app.

## Ground rules

Coding agents write all code here. The glossary and the ADRs are how a human steers.

### Domain language: `GLOSSARY.md`

- Read it before naming anything. Terms of Money itself mean what its own `GLOSSARY.md` says.
- Add a new term in the same change that introduces the concept. Keep the glossary to definitions only.

### Language

- Native strings are in English, like the Money app's UI, in a String Catalog. Repo docs are English.

### Colour

- The Main Operator has a red/green colour deficiency. In any native UI, show gain/loss and good/bad as cyan/orange (or blue/yellow), never green/red, with a sign, word or icon as the second signal, on a high-contrast background.

### Decisions: `docs/adr/`

- Read the ADRs that touch the area you are changing.
- Write a new ADR when a decision is hard to reverse, surprising without context, and the result of a real trade-off. Name it `NNNN-slug.md`, one past the highest number.
- Changing what an ADR decides, or what a glossary term means, needs the user's approval.

### Secrets and public-repo hygiene

This repository is public. Never commit anything secret or private:

- Never commit keys, certificates, provisioning profiles, tokens, passwords, Basic Auth credentials, `.env` files, personal/financial data, screenshots of live data, private hostnames/IPs, or local `/Users/<name>` paths.
- Secrets stay outside the repository:
  - App Store Connect API keys (`AuthKey_<ASC_KEY_ID>.p8`), signing certificates, signing keychains, and `config` live in `~/.appstoreconnect/` (or environment variables).
  - The Money `Widget token` lives in the Mac's Keychain and in the iPhone/iPad shared Keychain group (`WidgetKeychain`), never in code, fixtures, or logs.
  - Debug stubs and tests use obvious dummy values only (`stub`, `@example.com`, `Muster…`).
- `bin/git-hooks/pre-commit` runs `gitleaks` on staged changes (alongside `bin/md-size`) and refuses commits containing suspected secrets. Never bypass it with `--no-verify`.
- For a gitleaks false positive, put the fingerprint the hook prints into `.gitleaksignore` or add a `gitleaks:allow` comment, as `docs/blueprint-rules.md` describes.
- If a secret is ever committed and pushed: assume it is compromised immediately. Stop, notify the Main Operator to **rotate/revoke the credential first**, then scrub it from git history (`git filter-repo`) and request GitHub cache purge if it appeared in a PR.

### Git

- Run `bin/check` (tests, Debug and Release builds, no Debug code in Release) before handing back; it must pass. It can run past the Bash tool's 600 s limit: run it with `run_in_background`.
- Workers commit on their worktree branch and push it with `~/scm/grekko.command-center/bin/cc push-branch`; they open no pull request. The Orchestrator reviews and merges it into `main` with `~/scm/grekko.command-center/bin/cc merge`, then runs the deploy.
