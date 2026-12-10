# ChessX

Cross-platform Flutter client (macOS, Windows, Linux, Android, iOS) with a **bespoke chess board** driven by **hidden WebView DOM automation** against Lichess and Chess.com.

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

Windows requires the WebView2 runtime.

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

Builds are published from GitHub Actions: **Actions → Release → Run workflow**,
enter a version (e.g. `1.2.0`); tick "dry run" to only build. The workflow analyzes and tests, builds every
platform, and creates release `v1.2.0` with:

| Platform | File |
|---|---|
| macOS | `ChessX-<version>-macos.zip` |
| Windows x64 | `ChessX-<version>-windows-x64.zip` |
| Linux x64 | `ChessX-<version>-linux-x64.tar.gz` |
| Android (arm64) | `ChessX-<version>-android-arm64.apk` |

For a local Android build, run `tool/patch_android_plugins.sh` after
`flutter pub get` (the web view plugin still uses a ProGuard default that
Android Gradle Plugin 9 rejects). The desktop builds are not code-signed. Linux has no web view yet, so it
supports practice play only. The Android APK is signed with a debug key unless
these repository secrets are set: `ANDROID_KEYSTORE_BASE64` (base64 of a `.jks`),
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and optionally
`ANDROID_KEY_PASSWORD`. Keep one key for good so installed copies can update.
