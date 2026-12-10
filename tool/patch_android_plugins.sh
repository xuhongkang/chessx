#!/usr/bin/env bash
# Some plugins' Android builds predate Android Gradle Plugin 9 / Gradle 9.
# Patch the resolved copies in place; run after `flutter pub get` (safe to
# rerun):
#  - flutter_inappwebview_android 1.1.x: getDefaultProguardFile('proguard-android.txt')
#    is rejected; use the optimizing default.
#  - stockfish 1.8.x: jcenter() and lintOptions {} no longer exist.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="$ROOT/.dart_tool/package_config.json"

package_dir() {
  python3 - "$CONFIG" "$1" <<'PY'
import json, sys
from urllib.parse import urlparse, unquote
for p in json.load(open(sys.argv[1]))["packages"]:
    if p["name"] == sys.argv[2]:
        print(unquote(urlparse(p["rootUri"]).path))
PY
}

patch() {
  local package="$1"; shift
  local gradle
  gradle="$(package_dir "$package")/android/build.gradle"
  if [[ ! -f "$gradle" ]]; then
    echo "$package not found; skipped"
    return
  fi
  for expr in "$@"; do
    sed -i.bak -E "$expr" "$gradle"
  done
  rm -f "$gradle.bak"
  echo "patched $gradle"
}

patch flutter_inappwebview_android \
  "s/'proguard-android\.txt'/'proguard-android-optimize.txt'/g"

patch stockfish \
  "s/jcenter\(\)/mavenCentral()/g" \
  "s/^([[:space:]]*)lintOptions[[:space:]]*\{/\1lint {/"
