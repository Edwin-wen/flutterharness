#!/usr/bin/env bash
# Environment for this project's Flutter toolchains.
#
# Two SDKs are required and must stay on the SAME upstream version; see
# docs/adr/0002-flutter-version-strategy.md. The `+ohos` suffix is SemVer build
# metadata, so 3.44.9+ohos-1.0.0 carries Framework 3.44.9 exactly.
#
# Source this file; do not execute it:
#   source tool/env.sh
#   use_official     # Android + iOS shell
#   use_ohos         # HarmonyOS shell

export FLUTTER_SDK_ROOT="${FLUTTER_SDK_ROOT:-$HOME/ENV/flutter-sdk}"
export FLUTTER_OFFICIAL="$FLUTTER_SDK_ROOT/flutter_official"
export FLUTTER_OHOS="$FLUTTER_SDK_ROOT/flutter_ohos"

# The public mirror is ~20x faster than the default here; keep both mirrors
# paired so the pub solver and the artifact downloader agree.
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"

export ANDROID_HOME="${ANDROID_HOME:-$HOME/ENV/AndroidSdk}"
export JAVA_HOME="${JAVA_HOME:-$HOME/ENV/jdk17/Contents/Home}"

# DevEco ships its own ohpm/hvigor; Flutter's HarmonyOS toolchain looks for
# both on PATH and reports them missing otherwise.
export DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-$DEVECO_HOME/sdk}"
export PATH="$DEVECO_HOME/tools/ohpm/bin:$DEVECO_HOME/tools/hvigor/bin:$PATH"
export PATH="$DEVECO_HOME/sdk/default/openharmony/toolchains:$PATH"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"

# Pick the official SDK for Android/iOS builds.
use_official() {
  _use_sdk "$FLUTTER_OFFICIAL"
  echo "flutter -> official $(cat "$FLUTTER_OFFICIAL/version" 2>/dev/null || echo 3.44.9)"
}

# Pick the HarmonyOS fork for HAP builds.
use_ohos() {
  _use_sdk "$FLUTTER_OHOS"
  echo "flutter -> ohos 3.44.9+ohos-1.0.0"
}

_use_sdk() {
  local sdk="$1"
  if [ ! -d "$sdk" ]; then
    echo "missing SDK: $sdk" >&2
    return 1
  fi
  # Strip any previously selected SDK, keeping our own tool dirs behind it.
  PATH=$(printf '%s' "$PATH" | tr ':' '\n' | grep -v "$FLUTTER_SDK_ROOT" | paste -sd: -)
  export PATH="$sdk/bin:$PATH"
}

# Report what a build would actually use, so a wrong-shell mistake is obvious.
flutter_env() {
  echo "flutter: $(command -v flutter)"
  flutter --version 2>/dev/null | head -2
  echo "hdc    : $(command -v hdc || echo MISSING)"
  echo "ohpm   : $(command -v ohpm || echo MISSING)"
  echo "hvigorw: $(command -v hvigorw || echo MISSING)"
  echo "adb    : $(command -v adb || echo MISSING)"
}
