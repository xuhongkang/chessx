#!/usr/bin/env bash
# flutter_inappwebview_linux 0.1.0-beta.1 calls webkit_web_view_get_theme_color,
# which WPE WebKit 2.48 (Debian 13) lacks. Guard it by version in the resolved
# copy; run after `flutter pub get` (safe to rerun).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="$ROOT/.dart_tool/package_config.json"

python3 - "$CONFIG" <<'PY'
import json, sys
from pathlib import Path
from urllib.parse import urlparse, unquote

root = next((unquote(urlparse(p["rootUri"]).path)
             for p in json.load(open(sys.argv[1]))["packages"]
             if p["name"] == "flutter_inappwebview_linux"), None)
if root is None:
    print("flutter_inappwebview_linux not found; skipped")
    sys.exit(0)
source = Path(root, "linux/in_app_webview/in_app_webview.cc")
text = source.read_text()
call = "  gboolean hasColor = webkit_web_view_get_theme_color(webview_, &color);\n"
guarded = ("#if WEBKIT_CHECK_VERSION(2, 50, 0)\n" + call +
           "#else\n  gboolean hasColor = FALSE;\n#endif\n")
if guarded in text:
    print(f"already patched {source}")
elif call in text:
    source.write_text(text.replace(call, guarded))
    print(f"patched {source}")
else:
    sys.exit(f"theme color call not found in {source}")
PY
