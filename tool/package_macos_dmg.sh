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
# Volume names with spaces break some CI attach/osascript paths.
VOLNAME="${3:-ChessX}"
VOLNAME="${VOLNAME// /}"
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
RW_DMG="${STAGE}.rw.dmg"
MOUNTPOINT="$(mktemp -d "${TMPDIR:-/tmp}/chessx-mnt.XXXXXX")"
MOUNTED=0
cleanup() {
  if [[ "$MOUNTED" -eq 1 ]]; then
    hdiutil detach "$MOUNTPOINT" -quiet || hdiutil detach "$MOUNTPOINT" -force -quiet || true
  fi
  rm -rf "$STAGE" "$MOUNTPOINT"
  rm -f "$RW_DMG"
}
trap cleanup EXIT

mkdir -p "$STAGE/.background"
ditto "$APP" "$STAGE/ChessX.app"
ln -s /Applications "$STAGE/Applications"
cp "$BG" "$STAGE/.background/background.png"

SIZE_MB="$(du -sm "$STAGE" | awk '{print int($1) + 50}')"

# Empty writable image, then copy in — more reliable on GitHub runners than
# create-from-srcfolder + remount.
hdiutil create \
  -volname "$VOLNAME" \
  -fs HFS+ \
  -fsargs "-c c=64,a=16,e=16" \
  -size "${SIZE_MB}m" \
  -ov \
  "$RW_DMG" >/dev/null

hdiutil attach "$RW_DMG" -readwrite -noverify -noautoopen -nobrowse \
  -mountpoint "$MOUNTPOINT" >/dev/null
MOUNTED=1

ditto "$STAGE/ChessX.app" "$MOUNTPOINT/ChessX.app"
cp -a "$STAGE/Applications" "$MOUNTPOINT/Applications"
mkdir -p "$MOUNTPOINT/.background"
cp "$BG" "$MOUNTPOINT/.background/background.png"
chflags hidden "$MOUNTPOINT/.background" || true
[[ -d "$MOUNTPOINT/.fseventsd" ]] && chflags hidden "$MOUNTPOINT/.fseventsd" || true

# Classic drag-to-install layout. Skip quietly if Finder automation is unavailable (CI).
if osascript <<EOF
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
  end tell
end tell
EOF
then
  echo "Applied Finder drag-to-install layout"
else
  echo "Finder layout skipped (osascript unavailable); DMG still has app + Applications link"
fi

sync
hdiutil detach "$MOUNTPOINT" -quiet
MOUNTED=0

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUT" >/dev/null
echo "Wrote $OUT"
