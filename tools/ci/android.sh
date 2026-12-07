#!/usr/bin/env bash
# Builds the Android APK (unsigned) on a Linux runner: the mobile target,
# its QML module and the core library compile, and androiddeployqt
# packages the app. Needs go on PATH (the workflow pins it with
# actions/setup-go) and an Android SDK at ANDROID_HOME with the SDK
# manager, as the GitHub runners carry.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
QT_VERSION="${QT_VERSION:-6.12.1}"
QT_ROOT="${QT_ROOT:-$HOME/Qt-mobile}"
API=28   # Qt 6.12's Android minimum

: "${ANDROID_HOME:?ANDROID_HOME must point at the Android SDK}"

echo ">>> aqt (Qt installer)"
# Ubuntu's system python is externally managed: a venv, as linux.sh uses
python3 -m venv "$HOME/.local/aqt-venv"
AQT="$HOME/.local/aqt-venv/bin"
"$AQT/pip" install -q aqtinstall

echo ">>> Qt $QT_VERSION: Linux host + Android arm64"
"$AQT/aqt" install-qt linux desktop "$QT_VERSION" gcc_64 --outputdir "$QT_ROOT"
# Read the list whole before picking from it: a "| grep | head -1" pipeline
# can die of SIGPIPE under pipefail once head has its line
ARCHES="$("$AQT/aqt" list-qt linux android --arch "$QT_VERSION")"
AARCH="$(grep -m1 -E 'arm64_v8a' <<<"$ARCHES" || true)"
if [ -z "$AARCH" ]; then
    echo "no arm64 architecture listed for Qt $QT_VERSION:" >&2
    "$AQT/aqt" list-qt linux android --arch "$QT_VERSION" >&2
    exit 1
fi
echo ">>> android kit: $AARCH"
"$AQT/aqt" install-qt linux android "$QT_VERSION" "$AARCH" --outputdir "$QT_ROOT"

echo ">>> NDK"
SDKMANAGER="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
if [ ! -x "$SDKMANAGER" ]; then
    SDKMANAGER="$(ls "$ANDROID_HOME"/cmdline-tools/*/bin/sdkmanager 2>/dev/null | head -1)"
fi
if [ -z "$SDKMANAGER" ] || [ ! -x "$SDKMANAGER" ]; then
    echo "sdkmanager not found under $ANDROID_HOME" >&2
    exit 1
fi
yes | "$SDKMANAGER" --licenses >/dev/null 2>&1 || true
# The newest NDK the SDK lists; docs/MOBILE.md verified the app with r29
NDK_PKG="$("$SDKMANAGER" --list 2>/dev/null | grep -oE 'ndk;[0-9]+\.[0-9]+\.[0-9]+' | sort -uV | tail -1)"
if [ -z "$NDK_PKG" ]; then
    echo "no NDK listed by the SDK manager" >&2
    exit 1
fi
echo ">>> ndk package: $NDK_PKG"
"$SDKMANAGER" "$NDK_PKG" >/dev/null
ANDROID_NDK_HOME="$ANDROID_HOME/ndk/${NDK_PKG#ndk;}"
export ANDROID_NDK_HOME

echo ">>> core library (Android arm64)"
(cd "$ROOT/clash" && python3 build_clash.py --android arm64)

echo ">>> configure"
cmake -S "$ROOT/src/mobile" -B "$ROOT/build-android-ci" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI=arm64-v8a \
    -DANDROID_PLATFORM="android-$API" \
    -DANDROID_SDK_ROOT="$ANDROID_HOME" \
    -DQT_HOST_PATH="$QT_ROOT/$QT_VERSION/gcc_64" \
    -DCMAKE_PREFIX_PATH="$QT_ROOT/$QT_VERSION/$AARCH" \
    -DCMAKE_FIND_ROOT_PATH="$QT_ROOT/$QT_VERSION/$AARCH" \
    -DCMAKE_BUILD_TYPE=Release \
    -DKLASH_CORE_LIB="$ROOT/clash/libclash-android-arm64.so"

echo ">>> build the APK"
cmake --build "$ROOT/build-android-ci"
