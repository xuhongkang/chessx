#!/usr/bin/env bash
# Android Gradle Plugin 9 refuses getDefaultProguardFile('proguard-android.txt'),
# which flutter_inappwebview_android 1.1.x still uses. Point the resolved copy
# at the optimizing default instead. Run after `flutter pub get`; safe to rerun.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="$ROOT/.dart_tool/package_config.json"

dir="$(python3 - "$CONFIG" <<'PY'
import json, sys
from urllib.parse import urlparse, unquote
for p in json.load(open(sys.argv[1]))["packages"]:
    if p["name"] == "flutter_inappwebview_android":
        print(unquote(urlparse(p["rootUri"]).path))
PY
)"

gradle="$dir/android/build.gradle"
if [[ ! -f "$gradle" ]]; then
  echo "flutter_inappwebview_android not found; nothing to patch"
  exit 0
fi
sed -i.bak "s/'proguard-android.txt'/'proguard-android-optimize.txt'/g" "$gradle"
rm -f "$gradle.bak"
echo "patched $gradle"
