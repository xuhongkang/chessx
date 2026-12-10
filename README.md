# ChessX

**Play Lichess and Chess.com on your desktop and phone — macOS, Windows, Linux, Android and iOS.**

Cross-platform Flutter client with a **bespoke chess board** driven by **hidden WebView DOM automation** against Lichess and Chess.com.

## Platform support

| Platform | Practice vs. Stockfish | Online play (Lichess, Chess.com) | Download |
|---|:---:|:---:|---|
| macOS (Apple Silicon + Intel) | ✅ | ✅ | `ChessX-<version>-macos.dmg` |
| Windows 10/11 (x64) | ✅ | ✅ (WebView2) | `ChessX-<version>-windows-x64.zip` |
| Linux (x64) — beta | ✅ | ✅ (WPE WebKit) | `ChessX-<version>-linux-x64.tar.gz` |
| Android (arm64) | ✅ | ✅ | `ChessX-<version>-android-arm64.apk` |
| iOS | ✅ | ✅ | build from source |

Grab the latest build from [Releases](https://github.com/xuhongkang/chessx/releases).

- **macOS:** open the DMG and drag **ChessX** into **Applications**. Gatekeeper will warn on
  the first launch because releases are not Apple-notarized yet — right-click the app →
  **Open**, or run `xattr -dr com.apple.quarantine /Applications/ChessX.app`. There is no
  free way to silence that for downloads from the internet; it needs an [Apple Developer
  Program](https://developer.apple.com/programs/) membership (~$99/year), a **Developer ID
  Application** certificate, and notarization. Ad-hoc signing does not help for apps people
  download.
- **Windows** needs the WebView2 runtime (preinstalled on Windows 11 and current Windows 10).
- **Linux** uses the beta Linux web view of `flutter_inappwebview`, which renders with
  WPE WebKit. The release build targets Debian 13+, Fedora 42+ and Arch; install WPE WebKit
  before the first launch:
  - Debian: `sudo apt install libwpewebkit-2.0-1 libwpebackend-fdo-1.0-1`
  - Fedora: `sudo dnf install wpewebkit`
  - Arch: `sudo pacman -S wpewebkit`

  Ubuntu 24.04 no longer packages WPE WebKit, so the release build doesn't run there.
- **iOS** builds aren't published (they need an Apple signing identity); run it from Xcode or
  `flutter run` on a device.

## Features

- Platform picker → secure sign-in (OS keychain) → rating + time controls → seek with cancel
- Custom board: tap/drag moves, right-click highlights, right-drag arrows, clocks, live notation
- Local opening book (~3.8k named lines from [Lichess chess-openings](https://github.com/lichess-org/chess-openings)) with next-move cards, tags, and traps
- Objectives + soft quests harness (phase checklist, stance, open/closed, material strip)
- Minimalist UI with arcade-style motion
- Site integration via versioned selector JSON (`assets/selectors/`) — no Board API dependency

## Run

```bash
flutter pub get
flutter run -d macos
# or: flutter run -d windows / linux / an Android or iOS device
```

Building for Linux needs the WPE WebKit development packages (see the
`Linux build dependencies` step in `.github/workflows/release.yml`); with WPE WebKit
older than 2.50, run `tool/patch_linux_plugins.sh` after `flutter pub get`.

## Architecture

- `lib/automation/` — WebView bridge, selector packs, Lichess/Chess.com DOM adapters
- `lib/board/` — bespoke board UI
- `lib/openings/` — SQLite-backed opening book (`assets/openings/eco.json` + `tags_overlay.json`; regenerate eco with `tool/build_openings_json.py --download`)
- `lib/objectives/` — heuristics, composer, quest triggers, persisted store
- `lib/ui/` — screens and theme

Credentials are never committed. Sign in through the app; values are stored with `flutter_secure_storage`.

## Tests

```bash
flutter test --exclude-tags visual,manual
flutter test --tags visual test/visual   # renders screens to build/screens/
```

## Releases

Builds are published from GitHub Actions: **Actions → Release → Run workflow**.
The version is chosen for you from the latest GitHub release (patch bump by
default, e.g. `1.1.3` → `1.1.4`; tick **big release** for a minor bump,
e.g. `1.1.3` → `1.2.0`). The first release uses the version in `pubspec.yaml`.
Tick **dry run** to only build. The workflow analyzes and tests, builds every
platform, and creates the release with:

| Platform | File |
|---|---|
| macOS | `ChessX-<version>-macos.dmg` |
| Windows x64 | `ChessX-<version>-windows-x64.zip` |
| Linux x64 | `ChessX-<version>-linux-x64.tar.gz` |
| Android (arm64) | `ChessX-<version>-android-arm64.apk` |

A local macOS disk image (app + Applications shortcut) is
`tool/package_macos_dmg.sh` after `flutter build macos --release`. For a local Android
build, run `tool/patch_android_plugins.sh` after `flutter pub get` (the Stockfish plugin's
Gradle file predates Android Gradle Plugin 9). The desktop builds are not code-signed. The
Android APK is signed with a debug key unless these repository secrets are set:
`ANDROID_KEYSTORE_BASE64` (base64 of a `.jks`), `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, and optionally `ANDROID_KEY_PASSWORD`. Keep one key for good so
installed copies can update.
