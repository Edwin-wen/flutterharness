#!/usr/bin/env bash
# Prepare the OHOS side of the app before building in DevEco Studio.
#
# Why this exists: the two Flutter SDKs share one project directory, and
# `flutter pub get` with the official SDK rewrites `.flutter-plugins-dependencies`
# without an `ohos` key. The OHOS hvigor plugin calls `plugins.ohos.filter(...)`
# unguarded, so a DevEco build right after an iOS/Android build fails with
# "TypeError: Cannot read properties of undefined (reading 'filter')".
#
# `app/ohos/hvigorconfig.ts` repairs an empty list so the IDE keeps working, but
# only a real OHOS `pub get` writes the *actual* plugin set. Run this after
# switching pipelines.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
source "$repo_root/tool/env.sh"
use_ohos >/dev/null

cd "$repo_root/app"
flutter pub get

python3 - <<'PY'
import json, pathlib, sys
path = pathlib.Path('.flutter-plugins-dependencies')
doc = json.loads(path.read_text())
plugins = doc.get('plugins', {})
if 'ohos' not in plugins:
    sys.exit('ohos key still missing after pub get; check the OHOS SDK is selected')
print(f"ohos plugins: {len(plugins['ohos'])}")
PY
