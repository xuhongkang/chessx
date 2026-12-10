#!/usr/bin/env bash
# Build a Finder-friendly ChessX .dmg: app on the left, Applications
# shortcut on the right, so people can drag to install.
#
# Usage:
#   tool/package_macos_dmg.sh [path/to/chessx.app] [output.dmg] [volume name]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$ROOT/build/macos/Build/Products/Release/chessx.app}"
OUT="${2:-$ROOT/ChessX.dmg}"
VOLNAME="${3:-ChessX}"
BG="$ROOT/assets/branding/dmg_background.png"

if [[ ! -d "$APP" ]]; then
  echo "App not found: $APP" >&2
  exit 1
fi
if [[ ! -f "$BG" ]]; then
  echo "Background missing: $BG" >&2
  exit 1
fi

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/chessx-dmg.XXXXXX")"
RW_DMG="$(mktemp "${TMPDIR:-/tmp}/chessx-rw.XXXXXX").dmg"
MOUNT=""
cleanup() {
  if [[ -n "$MOUNT" && -d "$MOUNT" ]]; then
    hdiutil detach "$MOUNT" -quiet || hdiutil detach "$MOUNT" -force -quiet || true
  fi
  rm -rf "$STAGE"
  rm -f "$RW_DMG"
}
trap cleanup EXIT

mkdir -p "$STAGE/.background"
ditto "$APP" "$STAGE/ChessX.app"
ln -s /Applications "$STAGE/Applications"
cp "$BG" "$STAGE/.background/background.png"

SIZE_MB="$(du -sm "$STAGE" | awk '{print int($1) + 40}')"

hdiutil create \
  -volname "$VOLNAME" \
  -srcfolder "$STAGE" \
  -ov -fs HFS+ -format UDRW \
  -size "${SIZE_MB}m" \
  "$RW_DMG" >/dev/null

MOUNT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG" \
  | awk '/\/Volumes\//{print $NF; exit}')"
if [[ -z "$MOUNT" || ! -d "$MOUNT" ]]; then
  echo "Failed to mount temporary DMG" >&2
  exit 1
fi

# Hide Finder clutter that would otherwise show in the window.
[[ -d "$MOUNT/.fseventsd" ]] && chflags hidden "$MOUNT/.fseventsd" || true
[[ -d "$MOUNT/.background" ]] && chflags hidden "$MOUNT/.background" || true
[[ -e "$MOUNT/.DS_Store" ]] && chflags hidden "$MOUNT/.DS_Store" || true

# Classic drag-to-install layout: app left, Applications right, arrow background.
osascript <<EOF
tell application "Finder"
  tell disk "$VOLNAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 760, 480}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 128
    set background picture of viewOptions to file ".background:background.png"
    set position of item "ChessX.app" of container window to {140, 170}
    set position of item "Applications" of container window to {420, 170}
    update without registering applications
    delay 1
    close
    open
    delay 1
    set the bounds of container window to {200, 120, 760, 480}
    close
  end tell
end tell
EOF

sync
# Blessing the volume helps Finder remember the view settings.
if command -v bless >/dev/null 2>&1; then
  bless --folder "$MOUNT" --openfolder "$MOUNT" 2>/dev/null || true
fi
hdiutil detach "$MOUNT" -quiet
MOUNT=""

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUT" >/dev/null
echo "Wrote $OUT"
