#!/usr/bin/env bash
# Optional: pre-download Stockfish into third_party/ for local experiments.
# The shipping product path is the in-app install prompt (Practice → Install).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/third_party/stockfish"
BASE="https://github.com/official-stockfish/Stockfish/releases/download/sf_17.1"
mkdir -p "$DEST"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

download() {
  local name="$1" out="$2"
  if [[ -f "$out" && $(stat -f%z "$out" 2>/dev/null || stat -c%s "$out") -gt 1000000 ]]; then
    echo "keep $out"
    return
  fi
  echo "fetch $name"
  curl -fsSL --retry 3 -o "$TMP/$name" "$BASE/$name"
  if [[ "$name" == *.zip ]]; then
    unzip -qo "$TMP/$name" -d "$TMP/x"
  else
    tar -xf "$TMP/$name" -C "$TMP"
  fi
  local bin
  bin="$(find "$TMP" -type f -iname '*stockfish*' ! -name '*.md' ! -name '*.txt' ! -name '*.tar' ! -name '*.zip' | sort | tail -1)"
  cp -f "$bin" "$out"
  chmod +x "$out" 2>/dev/null || true
}

download stockfish-macos-m1-apple-silicon.tar "$DEST/stockfish_macos_arm64"
download stockfish-macos-x86-64-sse41-popcnt.tar "$DEST/stockfish_macos_x64"
download stockfish-windows-x86-64-sse41-popcnt.zip "$DEST/stockfish_windows_x64.exe"
download stockfish-ubuntu-x86-64-sse41-popcnt.tar "$DEST/stockfish_linux_x64"

echo "Cached under $DEST (not required for the app — use Practice → Install)."
