# CLAUDE.md

## Project Overview

MusicRouter is a macOS menu-bar utility (Swift, no Xcode project, SPM only) that stops Music.app/iTunes launching unwantedly and routes media keys to a configured replacement app. A maintained, more functional replacement for [noTunes](https://github.com/tombonez/noTunes). See [docs/how-it-works.md](docs/how-it-works.md) for the full mechanism writeup (`MediaKeyTap` CGEventTap vs. `MusicLauncherGuard` force-terminate, `NowPlayingObserver`'s vendored mediaremote-adapter) before touching any of those files; it's detailed and not worth duplicating here.

## Build & Test

```bash
swift build              # or scripts/build-app.sh [version] for a signed .app bundle
swift test
```

CI (`swift build` + `swift test` on `macos-latest`) gates PRs; nothing else to run locally first.

## Conventions

- **Commits**: Conventional Commits (`feat:`, `fix:`, `docs:`, `chore(deps):`), no particular scope requirement; release-please reads them for version bump + `CHANGELOG.md`.
- **Branches & PRs**: branch, PR, squash-merge. release-please's own bump PRs auto-merge on patch only; minor/major need a human.

## Structure

- `Settings` (pure: keys, validation, text round trip), `Options` (command line parsing) and `Store` (CFPreferences under an explicit domain) are unit-tested. `Config` is the static facade the rest reads and writes. Precedence: flag, stored, default; a write never stores a flag's value.
- The UI is `SettingsWindow.swift` (five-tab SwiftUI `TabView`, fixed 460x440, no scrolling; keep it that way by trimming a tab, not growing the window), `AboutView.swift` (the About tab) and `StatusBarController.swift` (menu: Enabled, Settings…, permission warning, Quit). `GlassStyle`, `SystemIconStyle` and `MenuItemIcon` are shared byte for byte with aeroswipe-swift; diff before editing.
- State lives in an `ObservableObject` (`SettingsModel`, `@Published`), not `@State`: that macro needs Xcode's SwiftUI plugin and this builds with Command Line Tools only.
- `main.swift` runs the CLI commands (`settings`, `set`, `reset`, `login`) and exits, or starts the app after a single-instance check.
- Tests and development copies use their own preferences domain (`MUSICROUTER_DOMAIN`, see [docs/development.md](docs/development.md)). Never point a dev copy at the installed app's domain or bundle ID.

## Non-obvious pitfalls

- **Signing is load-bearing, not incidental.** `CGEventTap` permissions (Input Monitoring + Accessibility, aka "Device Control and Data Access" on macOS 27) are tied to code-signing identity. Re-signing with a different identity can silently break the tap with no error; see [docs/development.md](docs/development.md#signing) before changing anything in `scripts/build-app.sh` or the entitlements.
- **`MusicLauncherGuard`'s reliance on force-terminating Music.app after launch is a permanent limitation, not a bug**: there's no public veto hook for AirPlay/Handoff/Siri-triggered launches, so don't "fix" the flash-then-kill behavior for that path.
- **`NowPlayingObserver` runs the vendored `third_party/mediaremote-adapter` (perl script + framework built by `scripts/build-adapter.sh`) under `/usr/bin/perl`.** It only works from the built `.app` (bundle lookup); under `swift run` it's a no-op. Don't edit the vendored copy; bump it by replacing the directory from an upstream tag. Tests around it can't cover the real `CGEventTap`/TCC permission flow; that needs a signed app and a live key press, impractical in CI (this is why `Tests/` only covers pure logic: `MediaKeyTap.decode`, `Config`, `MusicLauncherGuard` bundle-ID matching).
- **Relaunching must `execv` the bundle's own path.** `Permissions.relaunch` uses `Bundle.main.executablePath`, never `argv[0]` (a bare name that `execv` won't search PATH for). Stop the adapter child first or it outlives the exec. A second launch of the same bundle ID hands over to the first and exits, so `open -n` is not a relaunch.
- **Release flow**: tag push → `release.yml` builds, ad-hoc signs, zips, attaches to the release release-please already created, then bumps the cask in `drumandbytes/homebrew-tap` (`Casks/music-router.rb`) via a `dnb-robot` app token; that last step is the only way the Homebrew tap install stays in sync, it isn't automatic from the GitHub release alone.
